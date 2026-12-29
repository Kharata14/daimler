#!/usr/bin/env python3
"""For programmers (services/Dev.qml, search, Settings › Developer). Everything runs on this computer;
only `prs` asks GitHub, through your own `gh` login.

    dev.py projects [refresh]        JSON [{name, path, kind, git}] of your projects (looked for again after 30 s)
    dev.py roots                     JSON: the folders searched for projects (yours first)
    dev.py open PATH editor|terminal|folder [EDITOR]   open a project
    dev.py editors                   JSON: the code editors you have {id: name}
    dev.py ctx PID CLASS TITLE       the git project of the window you're in: {name, root, branch, dirty, ahead, behind}
    dev.py ports                     JSON [{port, addr, proc, pid, dev}] what your programs serve on this computer
    dev.py stop PID                  stop one of them (yours only)
    dev.py clip                      (the copied text on stdin) JSON: a hint for it, or {}
    dev.py goto FILE LINE            open a file of yours at that line in your editor
    dev.py tool TEXT                 JSON: a quick answer for search (uuid, sha256 x, base64 x, ts 1700000000 …) or {}
    dev.py editor ID|auto            the editor projects open in
    dev.py addroot [PATH]            look for projects in this folder too (no PATH: choose it in a dialog)
    dev.py delroot PATH              stop looking there
    dev.py prs                       JSON {ok, prs: [{id, num, title, repo, url, state}], reviews: [{…, by}]}: your open
                                     pull requests' checks, and the ones waiting for your review
"""
import json, os, re, subprocess, sys, time
import shutil   # (the rest is imported where it is used: each command starts faster)

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "daimler/projects.json")
CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "daimler/dev.json")   # {roots: [...], editor: id}
ROOTS = ["projects", "RiderProjects", "code", "Code", "src", "dev", "Dev", "git", "repos", "work", "Projects",
         "Documents/GitHub", "Documents/Projects", "Documents/code", "go/src", "IdeaProjects", "PycharmProjects",
         "WebstormProjects", "CLionProjects", "AndroidStudioProjects", "Godot", "godot"]
MARKS = [("project.godot", "godot"), ("*.sln", "dotnet"), ("*.slnx", "dotnet"), ("*.csproj", "dotnet"), ("Cargo.toml", "rust"),
         ("package.json", "node"), ("pyproject.toml", "python"), ("go.mod", "go"), ("pom.xml", "java"),
         ("build.gradle*", "java"), ("CMakeLists.txt", "c"), ("Makefile", "make"), ("requirements.txt", "python")]
SKIP = {"node_modules", ".git", "bin", "obj", "target", "build", "dist", ".venv", "venv", "__pycache__", ".godot",
        ".idea", ".vs", "vendor", "Library", "Temp", ".cache"}
EDITORS = [("rider", "Rider", ["rider", "jetbrains-rider"]), ("code", "VS Code", ["code", "codium", "code-oss", "vscodium"]),
           ("zed", "Zed", ["zed", "zeditor"]), ("idea", "IntelliJ IDEA", ["idea", "intellij-idea-ultimate-edition", "idea.sh"]),
           ("pycharm", "PyCharm", ["pycharm", "pycharm-professional"]), ("clion", "CLion", ["clion"]),
           ("webstorm", "WebStorm", ["webstorm"]), ("godot", "Godot", ["godot", "godot-mono"]),
           ("sublime", "Sublime Text", ["subl"]), ("kate", "Kate", ["kate"]), ("nvim", "Neovim", ["nvim"])]
TERMINALS = [("foot", ["foot", "-D", "{d}"]), ("kitty", ["kitty", "-1", "--directory", "{d}"]),
             ("alacritty", ["alacritty", "--working-directory", "{d}"]), ("wezterm", ["wezterm", "start", "--cwd", "{d}"]),
             ("konsole", ["konsole", "--workdir", "{d}"]), ("kgx", ["kgx", "--working-directory={d}"]),
             ("gnome-terminal", ["gnome-terminal", "--working-directory={d}"])]


# looking at a project never holds git's lock, so it can't get in the way of a commit of yours
ENV = dict(os.environ, GIT_OPTIONAL_LOCKS="0")
ROOT_NOTE = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "daimler-dev-root")   # the project you're in


def run(cmd, timeout=4, cwd=None, inp=None):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=cwd, input=inp, env=ENV)
        return r.returncode, r.stdout
    except (OSError, subprocess.SubprocessError):
        return 1, ""


def conf():
    try:
        return json.load(open(CONF))
    except (OSError, ValueError):
        return {}


def conf_save(c):
    os.makedirs(os.path.dirname(CONF), exist_ok=True)
    tmp = CONF + ".new"
    json.dump(c, open(tmp, "w"), indent=1)
    os.replace(tmp, CONF)


def set_editor(eid):
    c = conf()
    if eid == "auto":
        c.pop("editor", None)
    else:
        c["editor"] = eid
    conf_save(c)
    return {"ok": True}


def addroot(path=None):
    if not path:
        for cmd in (["kdialog", "--getexistingdirectory", HOME, "--title", "Where your projects are"],
                    ["zenity", "--file-selection", "--directory", "--title=Where your projects are"]):
            if shutil.which(cmd[0]):
                code, out = run(cmd, 600)
                path = out.strip() if code == 0 else ""
                break
    if not path or not os.path.isdir(path):
        return {"ok": False}
    c = conf()
    r = c.setdefault("roots", [])
    p = path.replace(HOME, "~", 1) if path.startswith(HOME + "/") else path
    if p not in r:
        r.append(p)
    conf_save(c)
    projects(True)
    return {"ok": True}


def delroot(path):
    c = conf()
    real = os.path.realpath(os.path.expanduser(path))
    c["roots"] = [r for r in c.get("roots", []) if os.path.realpath(os.path.expanduser(r)) != real]
    hidden = c.setdefault("hidden", [])               # one Daimler found by itself: don't look there
    p = real.replace(HOME, "~", 1)
    if p not in hidden:
        hidden.append(p)
    conf_save(c)
    projects(True)
    return {"ok": True}


# ------------------------------------------------------------------ projects
def roots():
    mine = [os.path.expanduser(r) for r in conf().get("roots", []) if isinstance(r, str)]
    hidden = {os.path.realpath(os.path.expanduser(h)) for h in conf().get("hidden", [])}
    found = [os.path.join(HOME, r) for r in ROOTS if os.path.isdir(os.path.join(HOME, r)) and os.path.realpath(os.path.join(HOME, r)) not in hidden]
    out = []
    for r in mine + found:
        r = os.path.realpath(r)
        if r not in out and os.path.isdir(r) and r != HOME:
            out.append(r)
    return out


def kind_of(path, names):
    import fnmatch
    for pat, kind in MARKS:
        if any(fnmatch.fnmatch(n, pat) for n in names):
            return kind
    return ""


def scan():
    out, seen = [], set()
    for root in roots():
        for dirpath, dirs, files in os.walk(root):
            depth = dirpath[len(root):].count(os.sep)
            names = set(files) | set(dirs)
            is_git = ".git" in names
            kind = kind_of(dirpath, names)
            if is_git and not kind:            # the project itself one folder down (repo/Game/project.godot)
                for d in sorted(dirs):
                    if d not in SKIP and not d.startswith("."):
                        try:
                            kind = kind_of(os.path.join(dirpath, d), set(os.listdir(os.path.join(dirpath, d))))
                        except OSError:
                            pass
                        if kind:
                            break
            if dirpath != root and (is_git or kind):
                real = os.path.realpath(dirpath)
                if real not in seen:
                    seen.add(real)
                    out.append({"name": os.path.basename(dirpath), "path": dirpath, "kind": kind or "git", "git": is_git,
                                "mtime": int(os.path.getmtime(dirpath))})
                dirs[:] = []                    # a project's own folders aren't projects
                continue
            if depth >= 2:
                dirs[:] = []
            dirs[:] = [d for d in dirs if d not in SKIP and not d.startswith(".")]
    out.sort(key=lambda p: -p["mtime"])
    return out


def projects(refresh=False):
    try:
        if not refresh and time.time() - os.path.getmtime(CACHE) < 30:
            return json.load(open(CACHE))
    except (OSError, ValueError):
        pass
    p = scan()
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    tmp = CACHE + ".new"
    json.dump(p, open(tmp, "w"))
    os.replace(tmp, CACHE)
    return p


def editors():
    import glob
    out = {}
    for eid, name, bins in EDITORS:
        for b in bins:
            if shutil.which(b):
                out[eid] = name
                break
    # JetBrains Toolbox installs: no command on PATH, but a desktop entry
    for f in glob.glob(os.path.join(HOME, ".local/share/applications/jetbrains-*.desktop")) + glob.glob("/usr/share/applications/*rider*.desktop"):
        n = os.path.basename(f)
        if "rider" in n and "rider" not in out:
            out["rider"] = "Rider"
    return out


def editor_cmd(eid, path):
    import glob
    for e, name, bins in EDITORS:
        if e != eid:
            continue
        for b in bins:
            if shutil.which(b):
                if eid == "godot":
                    return [b, "-e", "--path", path]
                if eid == "nvim":
                    return terminal_cmd(path, ["nvim", "."])
                return [b, path]
    if eid == "rider":   # Toolbox: its desktop entry's Exec
        for f in glob.glob(os.path.join(HOME, ".local/share/applications/jetbrains-rider*.desktop")) + glob.glob("/usr/share/applications/*rider*.desktop"):
            m = re.search(r"^Exec=(.*)$", open(f).read(), re.M)
            if m:
                exe = re.sub(r"\s%[fFuU]", "", m.group(1)).strip().strip('"')
                return [exe, path]
    return None


def best_editor(p, have):
    want = conf().get("editor")
    if want in have:
        return want
    k = p.get("kind")
    if k == "godot" and p.get("cs"):           # a C# Godot game: its code in Rider (Godot itself for scenes)
        k = "dotnet"
    for eid in ({"godot": ["godot", "rider", "code"], "dotnet": ["rider", "code"], "java": ["idea", "code"],
                 "python": ["pycharm", "code", "zed"], "c": ["clion", "code"], "node": ["code", "webstorm", "zed"]}.get(k, [])
                + ["code", "zed", "rider", "sublime", "kate", "nvim"]):
        if eid in have:
            return eid
    return None


def terminal_cmd(path, extra=None):
    for name, cmd in TERMINALS:
        if shutil.which(name):
            c = [x.replace("{d}", path) for x in cmd]
            if extra:
                c += (["-e"] if name not in ("kitty", "foot", "wezterm") else []) + extra
            return c
    return None


def open_project(path, how, eid=None):
    path = os.path.realpath(os.path.expanduser(path))
    if not os.path.isdir(path):
        return {"ok": False, "error": "That folder is gone"}
    if how == "terminal":
        cmd = terminal_cmd(path)
    elif how == "folder":
        cmd = ["xdg-open", path]
    else:
        have = editors()
        target, names = path, set(os.listdir(path))
        if not kind_of(path, names):           # repo/game/project.godot: the project is one folder down
            for d in sorted(names):
                sub = os.path.join(path, d)
                if d not in SKIP and not d.startswith(".") and os.path.isdir(sub):
                    sn = set(os.listdir(sub))
                    if kind_of(sub, sn):
                        target, names = sub, sn
                        break
        eid = eid if eid in have else best_editor({"kind": kind_of(target, names), "cs": any(n.endswith((".csproj", ".sln", ".slnx")) for n in names)}, have)
        sln = sorted(n for n in names if n.endswith((".sln", ".slnx")))
        cmd = editor_cmd(eid, os.path.join(target, sln[0]) if eid == "rider" and sln else target) if eid else None
        if not cmd:
            cmd = ["xdg-open", path]
    if not cmd:
        return {"ok": False, "error": "No terminal found"}
    subprocess.Popen(cmd, cwd=path, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    return {"ok": True}


# ------------------------------------------------------------------ git
def git_info(d):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    sys.dont_write_bytecode = True
    from safegit import git      # (never runs what a project's own git settings name)
    code, top, _ = git(d, "rev-parse", "--show-toplevel", timeout=2)
    if code != 0:
        return {}
    top = top.strip()
    _, st, _ = git(top, "status", "--porcelain=v2", "--branch", "--untracked-files=normal", "--ignore-submodules=dirty", timeout=3)
    branch, ahead, behind, dirty = "", 0, 0, 0
    for line in st.splitlines():
        if line.startswith("# branch.head "):
            branch = line.split(" ", 2)[2]
        elif line.startswith("# branch.oid ") and branch == "(detached)":
            branch = line.split(" ", 2)[2][:7]
        elif line.startswith("# branch.ab "):
            m = re.match(r"# branch.ab \+(\d+) -(\d+)", line)
            if m:
                ahead, behind = int(m.group(1)), int(m.group(2))
        elif line and not line.startswith("#"):
            dirty += 1
    return {"name": os.path.basename(top), "root": top, "branch": branch, "dirty": dirty, "ahead": ahead, "behind": behind}


def deepest_cwd(pid):
    """A terminal's shell, or what runs in it: the newest descendant's folder."""
    try:
        kids = {}
        for p in os.listdir("/proc"):
            if p.isdigit():
                try:
                    ppid = int(open(f"/proc/{p}/stat").read().rsplit(")", 1)[1].split()[1])
                    kids.setdefault(ppid, []).append(int(p))
                except (OSError, ValueError, IndexError):
                    pass
        cur = int(pid)
        for _ in range(8):
            ch = kids.get(cur)
            if not ch:
                break
            cur = max(ch)
        return os.readlink(f"/proc/{cur}/cwd")
    except (OSError, ValueError):
        return ""


TERM_CLASSES = re.compile(r"foot|kitty|alacritty|wezterm|konsole|terminal|kgx|ghostty|xterm|tilix|terminator", re.I)


def ctx(pid, cls, title):
    d = ""
    if TERM_CLASSES.search(cls or ""):
        d = deepest_cwd(pid)
    if not d:
        # editors put the project in the title: "file.cs – Project", "file - folder - Visual Studio Code"
        t = title or ""
        try:
            ps = projects()
        except Exception:
            ps = []
        best = None
        for p in ps:
            n = p["name"]
            if len(n) >= 2 and re.search(r"(^|[\s\[\(–—\-|:/])" + re.escape(n) + r"($|[\s\]\)–—\-|:/])", t):
                if not best or len(n) > len(best["name"]):
                    best = p
        if best:
            d = best["path"]
    if not d or not os.path.isdir(d) or os.path.realpath(d) == HOME:
        return {}
    g = git_info(d)
    if not g:                                  # a project without git: its name is enough
        real = os.path.realpath(d) + "/"
        for p in projects():
            if real.startswith(os.path.realpath(p["path"]) + "/"):
                g = {"name": p["name"], "root": p["path"], "branch": "", "dirty": 0, "ahead": 0, "behind": 0}
                break
    if g:
        try:
            if not os.path.exists(ROOT_NOTE) or open(ROOT_NOTE).read() != g["root"]:
                with open(os.open(ROOT_NOTE, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
                    f.write(g["root"])
        except OSError:
            pass
    return g


# ------------------------------------------------------------------ ports
DEV_PROCS = re.compile(r"^(node|bun|deno|npm|npx|pnpm|yarn|vite|next-server|python\d*(\.\d+)?|uvicorn|gunicorn|flask|"
                       r"ruby|rails|puma|php|java|dotnet|.*\.dll|go|air|cargo|hugo|jekyll|godot.*|caddy|nginx|"
                       r"http-server|live-server|esbuild|webpack|jupyter.*|streamlit|gradio|mkdocs)$", re.I)
QUIET = re.compile(r"^(kdeconnect.*|qs|quickshell|steam.*|spotify|discord|code|electron|chrome|chromium|brave|firefox|"
                   r"rider|jetbrains.*|syncthing|ollama|kdeinit.*|plasma.*|kwin.*|xdg-.*|pipewire.*|wireplumber|"
                   r"claude|cupsd|systemd.*|dbus.*|gsd-.*|ssh|sshd|atlas|.*assistant)$", re.I)


def ports():
    code, out = run(["ss", "-ltnpH"], 3)
    res, seen = [], set()
    for line in out.splitlines():
        parts = line.split()
        if len(parts) < 4:
            continue
        local = parts[3]
        m = re.match(r"^(.*):(\d+)$", local)
        if not m:
            continue
        addr, port = m.group(1).strip("[]"), int(m.group(2))
        pm = re.search(r'users:\(\("([^"]+)",pid=(\d+)', line)
        if not pm:            # not yours (the system's)
            continue
        proc, pid = pm.group(1), int(pm.group(2))
        if port < 1024 or QUIET.match(proc) or (port, pid) in seen:
            continue
        seen.add((port, pid))
        cmd = ""
        try:
            cmd = open(f"/proc/{pid}/cmdline").read().replace("\0", " ").strip()
        except OSError:
            pass
        if "/scripts/devshare.py" in cmd:      # Daimler's own link for a phone
            continue
        label = proc
        cm = re.search(r"(vite|next|nuxt|astro|webpack|react-scripts|remix|svelte-kit|angular|parcel|esbuild|"
                       r"uvicorn|gunicorn|flask|django|manage\.py|streamlit|jupyter|hugo|jekyll|rails|mkdocs|"
                       r"http\.server|live-server|http-server)", cmd)
        if cm:
            label = cm.group(1).replace("manage.py", "django").replace("http.server", "python http.server")
        res.append({"port": port, "addr": addr, "proc": proc, "label": label, "pid": pid,
                    "dev": bool(DEV_PROCS.match(proc) or cm), "local": addr in ("127.0.0.1", "::1", "localhost")})
    res.sort(key=lambda p: (not p["dev"], p["port"]))
    return res


def stop(pid):
    import signal
    try:
        pid = int(pid)
        if os.stat(f"/proc/{pid}").st_uid != os.getuid():
            return {"ok": False, "error": "Not yours"}
        os.kill(pid, signal.SIGTERM)
        return {"ok": True}
    except (OSError, ValueError) as e:
        return {"ok": False, "error": str(e)[:120]}


# ------------------------------------------------------------------ clipboard and quick tools
def b64(s):
    import base64
    s = s.strip()
    if len(s) < 16 or len(s) > 200000 or not re.fullmatch(r"[A-Za-z0-9+/=_\-\s]+", s) or not re.search(r"[A-Za-z]", s) or not re.search(r"\d|[+/=_\-]", s):
        return None
    try:
        raw = base64.b64decode(s.replace("-", "+").replace("_", "/") + "=" * (-len(s) % 4), validate=False)
        txt = raw.decode("utf-8")
    except (ValueError, UnicodeDecodeError):
        return None
    if not txt or sum(c.isprintable() or c in "\n\r\t" for c in txt) < 0.95 * len(txt):
        return None
    return txt


def when(ts):
    import datetime
    d = datetime.datetime.fromtimestamp(ts)
    return d.strftime("%a %-d %b %Y, %H:%M:%S")


# ---- a copied error: the line of your code it talks about
CODE = set("cs fs vb gd gdshader tscn razor cshtml xaml js mjs cjs jsx ts mts tsx vue svelte astro py pyx rb php java kt kts "
           "scala go rs c h cc cpp cxx hpp hh m mm swift dart lua sh bash zsh fish ps1 sql html css scss less json yaml yml "
           "toml xml csproj proto ex exs erl hs ml qml zig nim glsl hlsl shader".split())
FRAMES = [re.compile(r"\bin (.+?\.\w{1,8}):line (\d+)"),                                   # .NET
          re.compile(r'File "(.+?)", line (\d+)'),                                          # Python
          re.compile(r"^(?:\s*\d+>)?\s*(.+?\.\w{1,8})\((\d+)(?:,\d+)*\)\s*:", re.M),       # MSBuild, tsc
          re.compile(r"((?:res://|file://|webpack:///)?[\w@.+\-/~\\]*[\w\-]\.[A-Za-z]\w{0,7}):(\d+)")]   # the rest
NOT_YOURS = re.compile(r"/(node_modules|site-packages|dist-packages|\.nuget|\.cargo|\.rustup|\.dotnet|\.venv|venv|\.godot|obj|\.npm)/|^/(usr|opt|nix|lib)/")


def lines_in(path):
    try:
        with open(path, "rb") as f:
            return f.read(8_000_000).count(b"\n") + 1
    except OSError:
        return 0


def find_file(name, places):
    """Where NAME from an error is, in your projects: as written, else the file whose path ends most like it."""
    from urllib.parse import unquote
    n = name
    if n.startswith("file://"):
        n = unquote(n[7:])
    res = n.startswith("res://")
    n = n[6:] if res else re.sub(r"^webpack:///", "", n)
    n = os.path.expanduser(n.replace("\\", "/"))
    if n.startswith("/") and not res:
        if os.path.isfile(n):
            return None if NOT_YOURS.search(n) else os.path.realpath(n)
        if NOT_YOURS.search(n):
            return None
    parts = [x for x in n.split("/") if x not in ("", ".", "..")]
    if not parts or "node_modules" in parts:
        return None
    end = time.time() + 0.8
    for root in places:
        direct = os.path.join(root, *parts)
        if os.path.isfile(direct):
            return os.path.realpath(direct)
        best, top = None, 0
        for dp, dirs, files in os.walk(root):
            dirs[:] = [d for d in dirs if d not in SKIP and not d.startswith(".")]
            if parts[-1] in files:
                have = os.path.join(dp, parts[-1]).split("/")
                k = 0
                while k < min(len(parts), len(have)) and parts[-1 - k] == have[-1 - k]:
                    k += 1
                if k > top:
                    best, top = os.path.join(dp, parts[-1]), k
            if time.time() > end:
                break
        if best:
            return os.path.realpath(best)
        if time.time() > end:
            break
    return None


def error_hint(t):
    t = t[:20000]
    hits = []
    for rx in FRAMES:
        for m in rx.finditer(t):
            f = m.group(1).strip()
            if f.rsplit(".", 1)[-1].lower() in CODE and "\n" not in f:
                hits.append((m.start(1), f, int(m.group(2))))
    if not hits:
        return {}
    hits.sort(key=lambda h: h[0])
    if "Traceback (most recent call last)" in t:      # Python puts the newest call last
        hits.reverse()
    places = []
    try:
        places.append(open(ROOT_NOTE).read())
    except OSError:
        pass
    places += [p["path"] for p in projects() if p["path"] not in places]
    places = [p for p in places if os.path.isdir(p)]
    seen = set()
    for _, f, line in hits:
        if (f, line) in seen or len(seen) > 12:
            continue
        seen.add((f, line))
        path = find_file(f, places)
        if not path or not 1 <= line <= lines_in(path):
            continue
        what = [x.strip() for x in t.splitlines() if re.search(r"(exception|error)\b|\bpanic", x, re.I)]
        msg = ""
        if what:
            msg = what[-1] if hits[0][0] > hits[-1][0] else what[0]
            msg = re.sub(r"^(.*?\(\d+(,\d+)*\)|\S+:\d+(:\d+)?)\s*[:\-]\s*", "", msg)            # the file again
            msg = re.sub(r"^Unhandled exception\.\s*", "", msg)
            msg = re.sub(r"\s*\[/[^\]]*\]$", "", msg)[:70]
        proj = next((p for p in places if (path + "/").startswith(os.path.realpath(p) + "/")), "")
        return {"kind": "error", "title": f"Open {os.path.basename(path)}, line {line}", "file": path, "line": line,
                "sub": msg or os.path.basename(proj) or "Click to open"}
    return {}


def goto(path, line):
    path = os.path.realpath(os.path.expanduser(path))
    line = int(line)
    if not os.path.isfile(path):
        return {"ok": False, "error": "That file is gone"}
    root, names, d = "", set(), os.path.dirname(path)
    while d not in ("/", HOME):                       # the project it's in: the nearest one, up to the repo
        n = set(os.listdir(d))
        if kind_of(d, n) and (not root or any(x.endswith((".sln", ".slnx")) for x in n)):
            root, names = d, n
        if ".git" in n:
            root, names = root or d, names or n
            break
        d = os.path.dirname(d)
    root = root or os.path.dirname(path)
    have = {k: v for k, v in editors().items() if k != "godot"}      # Godot can't be told a line
    kind = {"cs": "dotnet", "razor": "dotnet", "cshtml": "dotnet", "gd": "dotnet", "py": "python", "java": "java", "kt": "java",
            "c": "c", "cpp": "c", "h": "c", "hpp": "c", "cc": "c", "js": "node", "ts": "node", "tsx": "node", "jsx": "node"
            }.get(path.rsplit(".", 1)[-1].lower(), kind_of(root, names))
    eid = best_editor({"kind": kind}, have)
    sln = sorted(n for n in names if n.endswith((".sln", ".slnx")))
    at = f"{path}:{line}"
    if eid in ("rider", "idea", "pycharm", "clion", "webstorm"):
        base = editor_cmd(eid, os.path.join(root, sln[0]) if eid == "rider" and sln else root)
        cmd = base + ["--line", str(line), path] if base else None
    elif eid == "code":
        cmd = editor_cmd(eid, root) + ["-g", at]
    elif eid in ("zed", "sublime"):
        cmd = editor_cmd(eid, root) + [at]
    elif eid == "kate":
        cmd = ["kate", "-l", str(line), path]
    elif eid == "nvim":
        cmd = terminal_cmd(root, ["nvim", f"+{line}", path])
    else:
        cmd = ["xdg-open", path]
    if os.environ.get("DAIMLER_TEST") == "1":         # the test desktop only says what it would run
        return {"ok": True, "cmd": cmd}
    subprocess.Popen(cmd, cwd=root, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    return {"ok": True}


def clip(text):
    import urllib.parse
    t = text.strip()
    if not t or len(t) > 500000:
        return {}
    # a JSON web token: three parts, the first a JSON header
    if re.fullmatch(r"[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]*", t):
        try:
            parts = [json.loads(b64(x) or "null") for x in t.split(".")[:2]]
        except ValueError:
            parts = [None, None]
        if isinstance(parts[0], dict) and "alg" in parts[0]:
            pay = parts[1] if isinstance(parts[1], dict) else {}
            exp = pay.get("exp")
            sub = ("expires " + when(exp) if isinstance(exp, (int, float)) and exp > time.time()
                   else "expired " + when(exp) if isinstance(exp, (int, float)) else parts[0].get("alg", ""))
            return {"kind": "jwt", "title": "Copied a token (JWT)", "sub": sub, "act": "Decode",
                    "copy": json.dumps({"header": parts[0], "payload": pay}, indent=2, ensure_ascii=False)}
    # JSON, squeezed onto one line (or messy): offer to tidy it
    if t[:1] in "{[" and len(t) >= 20:
        try:
            v = json.loads(t)
            pretty = json.dumps(v, indent=2, ensure_ascii=False)
            if pretty != t:
                n = len(v) if isinstance(v, (list, dict)) else 0
                return {"kind": "json", "title": "Copied JSON", "sub": f"{n} {'items' if isinstance(v, list) else 'keys'} · click to format it",
                        "act": "Format", "copy": pretty}
        except ValueError:
            pass
    # a Unix time
    if re.fullmatch(r"\d{10}(\d{3})?", t):
        ts = int(t) / (1000 if len(t) == 13 else 1)
        if 946684800 <= ts <= 4102444800:
            s = when(ts)
            return {"kind": "time", "title": t + " → " + s.split(",")[0], "sub": s.split(", ")[1] + " · click to copy the date", "act": "Copy", "copy": s}
    # an error, a stack trace, or just "Player.cs:42"
    err = error_hint(t)
    if err:
        return err
    # base64 that is text inside
    dec = b64(t) if " " not in t else None
    if dec and len(t) >= 24:
        return {"kind": "base64", "title": "Copied base64", "sub": "“" + dec[:40].replace("\n", " ") + ("…" if len(dec) > 40 else "") + "” · click to decode",
                "act": "Decode", "copy": dec}
    # a URL full of %xx
    if re.match(r"https?://", t) and t.count("%") >= 3:
        d = urllib.parse.unquote(t)
        if d != t:
            return {"kind": "url", "title": "Copied an encoded link", "sub": d[:60] + " · click to decode", "act": "Decode", "copy": d}
    return {}


def tool(q):
    import base64, hashlib, urllib.parse, uuid
    s = q.strip()
    m = re.match(r"^(\w+)(?:\s+(.*))?$", s, re.S)
    if not m:
        return {}
    w, rest = m.group(1).lower(), (m.group(2) or "")
    if w in ("uuid", "guid") and not rest:
        u = str(uuid.uuid4())
        return {"name": u, "sub": "A new UUID · Enter copies it", "icon": "fingerprint", "copy": u}
    if w in ("md5", "sha1", "sha256", "sha512") and rest:
        h = getattr(hashlib, w)(rest.encode()).hexdigest()
        return {"name": h[:48] + ("…" if len(h) > 48 else ""), "sub": w.upper() + " of “" + rest[:30] + "” · Enter copies it", "icon": "tag", "copy": h}
    if w == "base64" and rest:
        e = base64.b64encode(rest.encode()).decode()
        return {"name": e[:60], "sub": "base64 · Enter copies it", "icon": "code", "copy": e}
    if w in ("unbase64", "b64d", "base64d") and rest:
        d = b64(rest)
        return {"name": (d or "That isn't base64")[:60], "sub": "decoded · Enter copies it" if d else "", "icon": "code", "copy": d or ""} if d else {}
    if w in ("urlencode", "urlenc") and rest:
        e = urllib.parse.quote(rest, safe="")
        return {"name": e[:60], "sub": "URL-encoded · Enter copies it", "icon": "link", "copy": e}
    if w in ("urldecode", "urldec") and rest:
        d = urllib.parse.unquote(rest)
        return {"name": d[:60], "sub": "URL-decoded · Enter copies it", "icon": "link", "copy": d}
    if w in ("ts", "unix", "epoch", "timestamp"):
        if not rest or rest.strip() == "now":
            n = str(int(time.time()))
            return {"name": n, "sub": "Unix time now · Enter copies it", "icon": "schedule", "copy": n}
        r = rest.strip()
        if re.fullmatch(r"\d{9,13}", r):
            ts = int(r) / (1000 if len(r) == 13 else 1)
            s = when(ts)
            return {"name": s, "sub": r + " · Enter copies the date", "icon": "schedule", "copy": s}
    if w == "jwt" and rest:
        c = clip(rest)
        if c.get("kind") == "jwt":
            return {"name": "Decode this token", "sub": c["sub"] + " · Enter copies it as JSON", "icon": "key", "copy": c["copy"]}
    if w in ("json", "pretty") and rest:
        try:
            p = json.dumps(json.loads(rest), indent=2, ensure_ascii=False)
            return {"name": "Formatted JSON", "sub": "Enter copies it", "icon": "data_object", "copy": p}
        except ValueError:
            return {}
    return {}


# ------------------------------------------------------------------ pull requests (gh)
def prs():
    if not shutil.which("gh"):
        return {"ok": False, "why": "nogh", "prs": []}
    qry = ("query{viewer{pullRequests(states:OPEN,first:20,orderBy:{field:UPDATED_AT,direction:DESC}){nodes{"
           "number title url repository{nameWithOwner} commits(last:1){nodes{commit{statusCheckRollup{state}}}}}}}"
           'reviews:search(query:"is:pr is:open archived:false review-requested:@me sort:updated-desc",type:ISSUE,first:20){nodes{'
           "... on PullRequest{number title url author{login} repository{nameWithOwner}}}}}")
    code, out = run(["gh", "api", "graphql", "-f", "query=" + qry], 20)
    if code != 0:                       # why: not signed in, or offline / GitHub down
        c2, _ = run(["gh", "auth", "status"], 8)
        return {"ok": False, "why": "nologin" if c2 != 0 else "error", "prs": []}
    try:
        data = json.loads(out)["data"]
        nodes = data["viewer"]["pullRequests"]["nodes"]
    except (ValueError, KeyError, TypeError):
        return {"ok": False, "why": "error", "prs": []}
    res = []
    for n in nodes:
        roll = (((n.get("commits") or {}).get("nodes") or [{}])[-1].get("commit") or {}).get("statusCheckRollup") or {}
        res.append({"id": n["repository"]["nameWithOwner"] + "#" + str(n["number"]), "num": n["number"], "title": n["title"],
                    "repo": n["repository"]["nameWithOwner"], "url": n["url"], "state": roll.get("state") or "NONE"})
    rev = [{"id": n["repository"]["nameWithOwner"] + "#" + str(n["number"]), "num": n["number"], "title": n["title"],
            "repo": n["repository"]["nameWithOwner"], "url": n["url"], "by": (n.get("author") or {}).get("login") or "Someone"}
           for n in ((data.get("reviews") or {}).get("nodes") or []) if n.get("number")]
    return {"ok": True, "prs": res, "reviews": rev}


if __name__ == "__main__":
    a = sys.argv[1:]
    out = None
    if a[:1] == ["projects"]:
        out = projects(a[1:2] == ["refresh"])
    elif a[:1] == ["roots"]:
        out = roots()
    elif a[:1] == ["editors"]:
        out = editors()
    elif a[:1] == ["open"] and len(a) >= 3:
        out = open_project(a[1], a[2], a[3] if len(a) > 3 else None)
    elif a[:1] == ["ctx"] and len(a) == 4:
        out = ctx(a[1], a[2], a[3])
    elif a[:1] == ["ports"]:
        out = ports()
    elif a[:1] == ["stop"] and len(a) == 2:
        out = stop(a[1])
    elif a[:1] == ["clip"]:
        out = clip(sys.stdin.read(500001))
    elif a[:1] == ["goto"] and len(a) == 3 and a[2].isdigit():
        out = goto(a[1], a[2])
    elif a[:1] == ["tool"] and len(a) == 2:
        out = tool(a[1])
    elif a[:1] == ["editor"] and len(a) == 2:
        out = set_editor(a[1])
    elif a[:1] == ["addroot"]:
        out = addroot(a[1] if len(a) > 1 else None)
    elif a[:1] == ["delroot"] and len(a) == 2:
        out = delroot(a[1])
    elif a[:1] == ["prs"]:
        out = prs()
    else:
        sys.exit(2)
    print(json.dumps(out, ensure_ascii=False))
