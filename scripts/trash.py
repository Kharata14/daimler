#!/usr/bin/env python3
"""Undo for files just moved to the Trash (services/Trash.qml).

    trash.py about    names of *.trashinfo files on stdin, one per line -> {"count", "name", "names"}
    trash.py undo     the same names on stdin: puts them back where they were -> {"back", "taken", "lost"}
Nothing is ever replaced: if something with that name is there again, the file stays in the Trash.
"""
import json, os, shutil, sys
from urllib.parse import unquote

T = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "Trash")


def origin(info):
    if "/" in info or not info.endswith(".trashinfo"):
        return None
    try:
        with open(os.path.join(T, "info", info), encoding="utf-8", errors="surrogateescape") as f:
            for l in f:
                if l.startswith("Path="):
                    p = unquote(l[5:].rstrip("\n"), errors="surrogateescape")
                    return p if os.path.isabs(p) else None
    except OSError:
        pass
    return None


def undo(names):
    back = taken = lost = 0
    where = set()
    for i in names:
        dst, src = origin(i), os.path.join(T, "files", i[:-10])
        if not dst or not os.path.lexists(src):
            lost += 1
            continue
        if os.path.lexists(dst):
            taken += 1
            continue
        try:
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.move(src, dst)
            os.remove(os.path.join(T, "info", i))
            back += 1
            where.add(os.path.dirname(dst))
        except OSError:
            lost += 1
    return {"back": back, "taken": taken, "lost": lost, "where": os.path.basename(where.pop()) if len(where) == 1 else ""}


if __name__ == "__main__":
    names = [l for l in sys.stdin.read().split("\n") if l]
    if sys.argv[1:] == ["about"]:
        ok = [n for n in names if origin(n)]
        print(json.dumps({"count": len(ok), "name": os.path.basename(origin(ok[0]).rstrip("/")) if ok else "", "names": ok}))
    elif sys.argv[1:] == ["undo"]:
        print(json.dumps(undo(names)))
    else:
        sys.exit(__doc__)
