#!/usr/bin/env python3
"""The last two texts you copied, side by side (modules/Compare.qml; "compare" in search). From the clipboard
history (cliphist); nothing is written anywhere.

    devcompare.py            JSON {ok, error, note, same, added, removed, rows: [{k, a, at, b, bt}]}
                             k: same | change | del | add | skip (at: how many equal lines are left out);
                             a / b: line numbers, at / bt: the text, with <b> around what changed in the line
    devcompare.py patch      the same as a unified diff, on stdout
"""
import difflib, html, json, re, subprocess, sys

MAX = 4000        # lines of each


def copies():
    try:
        ls = subprocess.run(["cliphist", "list"], capture_output=True, timeout=6).stdout.decode(errors="replace").splitlines()
    except (OSError, subprocess.SubprocessError):
        return []
    out = []
    for line in ls[:60]:
        cid, _, prev = line.partition("\t")
        if not cid.isdigit() or prev.startswith("[[ binary"):
            continue
        t = subprocess.run(["cliphist", "decode", cid], capture_output=True, timeout=6).stdout[:2_000_000].decode(errors="replace")
        t = t.replace("\r\n", "\n")
        if t.strip():
            out.append(t)
        if len(out) == 2:
            break
    return out[::-1]                           # older first


def tidy(a, b):
    """Both JSON: laid out the same way first, so only what differs shows."""
    if a.lstrip()[:1] in ("{", "[") and b.lstrip()[:1] in ("{", "["):
        try:
            x, y = json.loads(a), json.loads(b)
            return json.dumps(x, indent=2, ensure_ascii=False), json.dumps(y, indent=2, ensure_ascii=False), True
        except ValueError:
            pass
    return a, b, False


def esc(s):
    s = html.escape(s.replace("\t", "    "), quote=False)
    return re.sub(r"^ | (?= )| $", "&nbsp;", s)


def words(a, b):
    """What changed inside a line, in bold (only when the lines are alike)."""
    ta, tb = re.findall(r"\w+|\s+|[^\w\s]", a), re.findall(r"\w+|\s+|[^\w\s]", b)
    if len(ta) > 400 or len(tb) > 400:
        return esc(a), esc(b)
    m = difflib.SequenceMatcher(None, ta, tb, autojunk=False)
    if m.ratio() < 0.35:
        return esc(a), esc(b)
    oa = ob = ""
    for op, i, j, k, n in m.get_opcodes():
        x, y = esc("".join(ta[i:j])), esc("".join(tb[k:n]))
        oa += x if op == "equal" or not x else "<b>" + x + "</b>"
        ob += y if op == "equal" or not y else "<b>" + y + "</b>"
    return oa, ob


def rows(a, b):
    out, add, rem = [], 0, 0
    ops = difflib.SequenceMatcher(None, a, b).get_opcodes()
    for n, (op, i, j, k, l) in enumerate(ops):
        if op == "equal":
            head, tail = (0 if n == 0 else 3), (0 if n == len(ops) - 1 else 3)
            fold = j - i > head + tail + 4
            for x in range(j - i):
                if fold and head <= x < j - i - tail:
                    if x == head:
                        out.append({"k": "skip", "a": 0, "at": str(j - i - head - tail), "b": 0, "bt": ""})
                    continue
                t = esc(a[i + x])
                out.append({"k": "same", "a": i + x + 1, "at": t, "b": k + x + 1, "bt": t})
            continue
        rem += j - i
        add += l - k
        for x in range(max(j - i, l - k)):
            la, lb = i + x < j, k + x < l
            if la and lb:
                at, bt = words(a[i + x], b[k + x])
                out.append({"k": "change", "a": i + x + 1, "at": at, "b": k + x + 1, "bt": bt})
            elif la:
                out.append({"k": "del", "a": i + x + 1, "at": esc(a[i + x]), "b": 0, "bt": ""})
            else:
                out.append({"k": "add", "a": 0, "at": "", "b": k + x + 1, "bt": esc(b[k + x])})
    return out, add, rem


def main():
    c = copies()
    if len(c) < 2:
        return {"ok": False, "error": "Copy two texts first, then compare them"}
    a, b, js = tidy(*c)
    a, b = a.rstrip("\n").split("\n"), b.rstrip("\n").split("\n")
    note = "JSON, laid out the same way first" if js else ""
    if len(a) > MAX or len(b) > MAX:
        note = f"The first {MAX} lines of each"
        a, b = a[:MAX], b[:MAX]
    a, b = [x[:2000] for x in a], [x[:2000] for x in b]
    if a == b:
        return {"ok": True, "same": True, "note": note, "added": 0, "removed": 0, "rows": []}
    r, add, rem = rows(a, b)
    return {"ok": True, "same": False, "note": note, "added": add, "removed": rem, "rows": r}


if __name__ == "__main__":
    if sys.argv[1:] == ["patch"]:
        c = copies()
        if len(c) == 2:
            a, b, _ = tidy(*c)
            sys.stdout.write("\n".join(difflib.unified_diff(a.split("\n"), b.split("\n"), "copied first", "copied last", lineterm="")) + "\n")
    else:
        print(json.dumps(main(), ensure_ascii=False))
