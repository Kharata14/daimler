#!/usr/bin/env python3
"""Files you forgot (Settings › Storage): identical copies, and big files nothing has changed in a year.

    forgotten.py scan      progress lines, then JSON {copies: [{size, files: [{path, t, extra}]}], old: [{path, size, t}], opened}
    forgotten.py trash     {"paths": [...], "copies": [[path, ...], ...], "seen": {path: [size, time]}} on stdin -> {moved, bytes, kept}

Looks only at your own folders: nothing hidden, no code projects, no game libraries (copies are normal
there). Two files count as copies only when every byte is the same. Trash means the Trash: nothing is
deleted here, and of identical files one always stays.
"""
import hashlib, json, os, re, shutil, subprocess, sys, time

HOME = os.path.expanduser("~")
COPY_MIN, OLD_MIN, YEAR = 1 << 20, 100 << 20, 365 * 86400
SKIP = {"node_modules", "steamapps", "SteamLibrary", "__pycache__", "venv", "site-packages", "lost+found", "Games", "bin", "obj", "target", "build", "dist"}
PROJECT = {".git", ".hg", ".svn", "package.json", "Cargo.toml", "go.mod", "pyproject.toml", "project.godot", "CMakeLists.txt", "Makefile", "pom.xml", "build.gradle", "ProjectSettings"}
NAMED_COPY = re.compile(r"\(\d+\)(\.\w+)*$|[ _-]cop(y|ie)\b|\bcopy of\b", re.I)


def say(text):
    print(json.dumps({"doing": text}), flush=True)


def opened_known():
    """does this disk note when a file was opened?"""
    o = subprocess.run(["findmnt", "-no", "OPTIONS", "--target", HOME], capture_output=True, text=True).stdout.strip().split(",")
    return "noatime" not in o


def walk(top=HOME):
    dev = os.lstat(top).st_dev
    for d, dirs, names in os.walk(top, onerror=lambda e: None):
        if d != top and (PROJECT.intersection(names) or PROJECT.intersection(dirs) or any(n.endswith((".sln", ".csproj")) for n in names)):
            dirs[:] = []
            continue
        dirs[:] = [x for x in dirs if x[0] != "." and x not in SKIP and not os.path.islink(os.path.join(d, x)) and os.lstat(os.path.join(d, x)).st_dev == dev]
        for n in names:
            if n[0] == ".":
                continue
            p = os.path.join(d, n)
            try:
                st = os.lstat(p)
            except OSError:
                continue
            if os.path.isfile(p) and not os.path.islink(p) and st.st_size >= COPY_MIN:
                yield p, st


def digest(p, size, full):
    h = hashlib.blake2b(digest_size=20)
    with open(p, "rb", buffering=0) as f:
        if full:
            while b := f.read(4 << 20):
                h.update(b)
        else:
            h.update(f.read(65536))
            f.seek(max(0, size - 65536))
            h.update(f.read(65536))
    return h.digest()


def split(files, size, full):
    out = {}
    for f in files:
        try:
            out.setdefault(digest(f[0], size, full), []).append(f)
        except OSError:
            pass
    return [g for g in out.values() if len(g) > 1]


def keep_first(p, st):
    """the copy most worth keeping sorts first: not named "(1)", not in Downloads, the oldest"""
    return (bool(NAMED_COPY.search(os.path.basename(p))), "/Downloads/" in p, st.st_mtime, len(p))


def scan(top=HOME, now=None):
    now, opened = now or time.time(), opened_known()
    say("Looking through your folders…")
    files = list(walk(top))
    touched = lambda st: max(st.st_mtime, st.st_ctime, st.st_atime if opened else 0)       # (moved or copied here counts too)
    old = [{"path": p, "size": st.st_size, "t": int(touched(st))} for p, st in files if st.st_size >= OLD_MIN and now - touched(st) > YEAR]
    sizes, seen = {}, set()
    for p, st in files:
        if (st.st_dev, st.st_ino) not in seen:            # two names of one file take no extra space
            seen.add((st.st_dev, st.st_ino))
            sizes.setdefault(st.st_size, []).append((p, st))
    maybe = [(s, g) for s, fs in sizes.items() if len(fs) > 1 for g in split(fs, s, False)]
    maybe.sort(key=lambda x: -x[0] * (len(x[1]) - 1))
    groups, left = [], sum(s * len(g) for s, g in maybe)
    for s, g in maybe:
        if left > 1 << 30:
            say(f"Comparing files, {left / 2**30:.0f} GB to go…")
        left -= s * len(g)
        for same in ([g] if s <= 131072 else split(g, s, True)):
            same.sort(key=lambda f: keep_first(*f))
            groups.append({"size": s, "files": [{"path": p, "t": int(st.st_mtime), "m": st.st_mtime_ns // 1000000, "extra": i > 0} for i, (p, st) in enumerate(same)]})
    groups.sort(key=lambda g: -g["size"] * (len(g["files"]) - 1))
    old.sort(key=lambda f: -f["size"])
    for f in old:
        f["m"] = os.lstat(f["path"]).st_mtime_ns // 1000000
    return {"copies": groups[:60], "old": old[:60], "opened": opened, "more": max(0, len(groups) - 60) + max(0, len(old) - 60)}


def same_as_seen(p, seen):
    try:
        st = os.lstat(p)
    except OSError:
        return False
    return p in seen and os.path.isfile(p) and not os.path.islink(p) and [st.st_size, st.st_mtime_ns // 1000000] == seen[p]


def trash(req):
    paths, seen, moved, freed, kept = list(dict.fromkeys(req["paths"])), req["seen"], [], 0, 0
    drop = set(paths)
    for g in req["copies"]:                # one of the identical files always stays, and is really still there
        mine = [p for p in g if p in drop]
        if mine and not any(p not in drop and same_as_seen(p, seen) for p in g):
            stay = next((p for p in mine if same_as_seen(p, seen)), None)
            drop.difference_update([stay] if stay else mine); kept += 1
    for p in paths:
        if p not in drop:
            continue
        real = os.path.realpath(p)
        if not real.startswith(os.path.realpath(HOME) + "/") or not same_as_seen(p, seen):
            kept += 1                      # changed since it was looked at
            continue
        size = os.lstat(p).st_size
        if subprocess.run(["gio", "trash", "--", p], capture_output=True).returncode == 0:
            moved.append(p); freed += size
        else:
            kept += 1
    return {"moved": moved, "bytes": freed, "kept": kept}


if __name__ == "__main__":
    if sys.argv[1:] == ["scan"]:
        os.nice(15)
        if shutil.which("ionice"):
            subprocess.run(["ionice", "-c3", "-p", str(os.getpid())], capture_output=True)
        print(json.dumps(scan()))
    elif sys.argv[1:] == ["trash"]:
        print(json.dumps(trash(json.load(sys.stdin))))
    else:
        sys.exit(__doc__)
