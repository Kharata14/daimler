#!/usr/bin/env python3
"""Unit and currency conversion for the app library ("100 usd to gel", "5 km in miles").
    convert.py "<query>"  -> JSON {"result": "...", "copy": "..."} or nothing (exit 3) if it isn't one.
Uses qalc (currency rates are refreshed by qalc itself)."""
import json
import os
import re
import subprocess
import sys

ENV = dict(os.environ, LC_ALL="C")
TEMP = {"c": "°C", "f": "°F", "k": "K", "celsius": "°C", "fahrenheit": "°F",
        "kb": "KB", "mb": "MB", "gb": "GB", "tb": "TB", "kib": "KiB", "mib": "MiB", "gib": "GiB", "tib": "TiB"}


def qalc(expr):
    r = subprocess.run(["qalc", "-t", expr], capture_output=True, text=True, env=ENV, timeout=6)
    out = r.stdout.strip().splitlines()
    return out[-1].strip() if out else ""


def main(q):
    m = re.match(r"^\s*([\d.,]+)\s*([^\d\s][^\s]*(?:\s[a-zA-Z]+)?)\s+(?:to|in|into|=)\s+(\S+(?:\s\S+)?)\s*$", q, re.I)
    if not m:
        sys.exit(3)
    num, a, b = m.group(1).replace(",", "."), m.group(2), m.group(3)
    a, b = TEMP.get(a.lower(), a), TEMP.get(b.lower(), b)
    res = qalc(f"{num} {a} to {b}")
    if not res or "error" in res.lower() or "Unrecognized" in res:
        sys.exit(3)
    if " + " in res:   # "3 mi + 188 yd + …": one number in the unit you asked for instead
        n = qalc(f"({num} {a}) / (1 {b})")
        try:
            res = f"{float(n):.6g} {b}"
        except ValueError:
            pass
    # nonsense guesses (unknown words read as units) look like "6.5E-26 B²·h²": skip those
    if re.search(r"[²³]|·|E[−-]\d{2}", res):
        sys.exit(3)
    num_only = re.sub(r"[^\d.,−-]", "", res.replace("−", "-"))
    print(json.dumps({"result": res, "copy": num_only or res}))


if __name__ == "__main__":
    main(" ".join(sys.argv[1:]))
