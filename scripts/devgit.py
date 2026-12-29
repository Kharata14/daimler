#!/usr/bin/env python3
"""Git jobs for programmers (services/Dev.qml). Your own projects are only looked at, never changed.

    devgit.py unpushed           JSON {items: [{name, path, changed, commits}], older: n}: projects with changes that
                                 aren't committed, or commits that aren't pushed (worked on in the last 14 days; older: how many more)
    devgit.py reviews            JSON [{id, dir, title}]: pull requests you're trying (their folders)
    devgit.py try OWNER/REPO N TITLE    get pull request N into its own folder: a git worktree of your copy of the
                                 repository if you have one, else a clone. Through your own `gh` sign-in. JSON {ok, dir, error}
    devgit.py done OWNER/REPO N  remove that folder. Refused while it holds changes or commits of yours
"""
import json, os, re, shutil, subprocess, sys, time

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "daimler/projects.json")
BASE = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share"), "daimler/reviews")
STATE = os.path.join(BASE, "reviews.json")
ENV = dict(os.environ, GIT_OPTIONAL_LOCKS="0", GIT_TERMINAL_PROMPT="0")
# github.com through `gh`'s sign-in, whatever the repository's own remote uses
AUTH = ["-c", "credential.helper=", "-c", "credential.helper=!gh auth git-credential"]


def git(d, *a, timeout=4):
    try:
        r = subprocess.run(["git"] + (["-C", d] if d else []) + list(a), capture_output=True, text=True, timeout=timeout, env=ENV)
        return r.returncode, r.stdout, r.stderr
    except (OSError, subprocess.SubprocessError) as e:
        return 1, "", str(e)


def projects():
    try:
        return json.load(open(CACHE))
    except (OSError, ValueError):
        r = subprocess.run([sys.executable, "-I", os.path.join(os.path.dirname(os.path.abspath(__file__)), "dev.py"), "projects"], capture_output=True, text=True)
        try:
            return json.loads(r.stdout)
        except ValueError:
            return []


def look(p):
    d = p["path"]
    code, st, _ = git(d, "status", "--porcelain", "-z", "--ignore-submodules=dirty")
    if code != 0:
        return None
    files, skip = [], False
    for e in st.split("\0"):
        if skip or not e:
            skip = False
            continue
        files.append(e[3:])
        skip = e[0] in "RC"                    # a rename: its old name comes next
    commits, when = 0, 0
    if git(d, "remote")[1].strip():
        out = git(d, "log", "--branches", "--not", "--remotes", "--format=%ct")[1].split()
        commits = len(out)
        when = max(map(int, out), default=0)
    if not files and not commits:
        return None
    for f in files[:60]:
        try:
            when = max(when, int(os.lstat(os.path.join(d, f)).st_mtime))
        except OSError:                        # deleted: the folder it was in knows when
            try:
                when = max(when, int(os.stat(os.path.dirname(os.path.join(d, f))).st_mtime))
            except OSError:
                pass
    return {"name": p["name"], "path": d, "changed": len(files), "commits": commits, "when": when}


def unpushed():
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(8) as ex:
        found = [x for x in ex.map(look, [p for p in projects() if p.get("git") and os.path.isdir(p["path"])]) if x]
    found.sort(key=lambda x: -x["when"])
    new = [x for x in found if x["when"] > time.time() - 14 * 86400]
    return {"items": new, "older": len(found) - len(new)}


# ------------------------------------------------------------------ pull requests to try
def load():
    try:
        return json.load(open(STATE))
    except (OSError, ValueError):
        return {}


def save(s):
    os.makedirs(BASE, exist_ok=True)
    tmp = STATE + ".new"
    json.dump(s, open(tmp, "w"), indent=1)
    os.replace(tmp, STATE)


def reviews():
    return [{"id": k, "dir": v["dir"], "title": v.get("title", "")} for k, v in load().items() if os.path.isdir(v["dir"])]


def local_copy(repo):
    rx = re.compile(r"github\.com[:/]" + re.escape(repo) + r"(\.git)?/?$", re.I)
    for p in projects():
        if p.get("git") and os.path.isdir(os.path.join(p["path"], ".git")):
            for line in git(p["path"], "remote", "-v")[1].splitlines():
                if len(line.split()) > 1 and rx.search(line.split()[1]):
                    return p["path"]
    return None


def mine(v):
    """Something of yours in that folder? '' if not."""
    code, st, _ = git(v["dir"], "status", "--porcelain")
    if code != 0:
        return "Couldn't look at it"
    if st.strip():
        return "It has changes of yours"
    if git(v["dir"], "rev-parse", "HEAD")[1].strip() != v["sha"]:
        return "It has commits of yours"
    return ""


def why(err):
    e = err.strip().splitlines()
    e = next((x for x in reversed(e) if x.startswith(("fatal:", "error:"))), e[-1] if e else "")
    if re.search(r"Authentication|could not read|not found|403|terminal prompts", e, re.I):
        return "GitHub didn't let your sign-in read it"
    if re.search(r"resolve host|connect|timed out", e, re.I):
        return "Couldn't reach GitHub"
    return re.sub(r"^(fatal|error): ", "", e)[:120] or "Couldn't get it"


def try_(repo, num, title):
    key, st = f"{repo}#{num}", load()
    url, ref, branch = f"https://github.com/{repo}.git", f"pull/{num}/head", f"review/pr-{num}"
    v = st.get(key)
    if v and os.path.isdir(v["dir"]):
        # there already: take what's new in it, unless you changed something
        if not mine(v) and git(v["dir"], *AUTH, "fetch", "--no-tags", url, ref, timeout=300)[0] == 0:
            new = git(v["dir"], "rev-parse", "FETCH_HEAD")[1].strip()
            if new and new != v["sha"] and git(v["dir"], "reset", "--hard", new, timeout=60)[0] == 0:
                v["sha"] = new
                save(st)
        return {"ok": True, "dir": v["dir"]}
    os.makedirs(BASE, exist_ok=True)
    d = os.path.join(BASE, f"{repo.split('/')[1]}-pr-{num}")
    if os.path.exists(d):
        d = os.path.join(BASE, f"{repo.replace('/', '-')}-pr-{num}")
        if os.path.exists(d):
            return {"ok": False, "error": "Its folder is already there: " + d.replace(HOME, "~", 1)}
    src = local_copy(repo)
    if src:
        code, _, err = git(src, *AUTH, "fetch", "--no-tags", url, ref, timeout=300)
        if code != 0:
            return {"ok": False, "error": why(err)}
        sha = git(src, "rev-parse", "FETCH_HEAD")[1].strip()
        git(src, "worktree", "prune")          # (a folder deleted by hand)
        if git(src, "rev-parse", "--verify", "-q", "refs/heads/" + branch)[0] == 0:
            return {"ok": False, "error": f"You already have a branch called {branch}"}
        code, _, err = git(src, "worktree", "add", "-b", branch, d, sha, timeout=120)
        if code != 0:
            return {"ok": False, "error": why(err)}
    else:
        code, _, err = git(None, *AUTH, "clone", "--no-tags", url, d, timeout=900)
        if code == 0:
            code, _, err = git(d, *AUTH, "fetch", "--no-tags", url, ref, timeout=300)
        if code == 0:
            code, _, err = git(d, "checkout", "-b", branch, "FETCH_HEAD", timeout=120)
        if code != 0:
            shutil.rmtree(d, ignore_errors=True)   # (made just now, by us)
            return {"ok": False, "error": why(err)}
        sha = git(d, "rev-parse", "HEAD")[1].strip()
    st[key] = {"dir": d, "src": src or "", "branch": branch, "sha": sha, "title": title}
    save(st)
    return {"ok": True, "dir": d}


def done(repo, num):
    st = load()
    v = st.get(f"{repo}#{num}")
    if not v:
        return {"ok": False, "error": "Not there"}
    if os.path.isdir(v["dir"]):
        w = mine(v)
        if w:
            return {"ok": False, "error": w + ", so it stays"}
        if v["src"]:
            code, _, err = git(v["src"], "worktree", "remove", v["dir"], timeout=60)      # (git refuses if anything would be lost)
            if code != 0:
                return {"ok": False, "error": why(err)}
        elif os.path.dirname(os.path.realpath(v["dir"])) == os.path.realpath(BASE):
            if git(v["dir"], "log", "--branches", "--not", "--remotes", v["sha"], "--format=%h")[1].strip() or git(v["dir"], "stash", "list")[1].strip():
                return {"ok": False, "error": "It has commits of yours, so it stays"}
            shutil.rmtree(v["dir"], ignore_errors=True)
    if v["src"] and git(v["src"], "rev-parse", "refs/heads/" + v["branch"])[1].strip() == v["sha"]:
        git(v["src"], "branch", "-D", v["branch"])                                       # the branch made for it, unchanged
    del st[f"{repo}#{num}"]
    save(st)
    return {"ok": True}


if __name__ == "__main__":
    a = sys.argv[1:]
    good = len(a) >= 3 and re.fullmatch(r"[A-Za-z0-9][\w.\-]*/[A-Za-z0-9._][\w.\-]*", a[1]) and ".." not in a[1] and a[2].isdigit()
    if a[:1] == ["unpushed"]:
        out = unpushed()
    elif a[:1] == ["reviews"]:
        out = reviews()
    elif a[:1] == ["try"] and good:
        out = try_(a[1], a[2], a[3] if len(a) > 3 else "")
    elif a[:1] == ["done"] and good:
        out = done(a[1], a[2])
    else:
        sys.exit(2)
    print(json.dumps(out, ensure_ascii=False))
