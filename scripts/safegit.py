"""Reading a git project without running anything it brings along.

A project's own .git/config can name programs that git starts by itself, even for "git status"
(core.fsmonitor, filters, hooks, a signature checker). In a folder that came from somewhere else
(a zip, a USB stick) that would run someone else's program just because Daimler looked at the branch.
So everything Daimler does by itself goes through here: those are switched off, and only filters set
in your own (global or system) git settings still count, git-lfs for example.
"""
import os
import re
import subprocess

ENV = dict(os.environ, GIT_OPTIONAL_LOCKS="0", GIT_TERMINAL_PROMPT="0", GIT_NO_LAZY_FETCH="1")
OFF = ["-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "log.showSignature=false", "-c", "protocol.ext.allow=never"]
LFS = {"clean": "git-lfs clean -- %f", "smudge": "git-lfs smudge -- %f", "process": "git-lfs filter-process"}


def flags(d):
    """The -c options for the project in d (its own filters switched off, yours put back)."""
    out = list(OFF)
    if not d:
        return out
    try:
        r = subprocess.run(["git", "-C", d, "config", "--includes", "--show-scope", "-z", "--get-regexp",
                            r"^(filter\..*\.(clean|smudge|process|required)|core\.sshcommand)$"], capture_output=True, text=True,
                           errors="replace", timeout=3, env=ENV)
    except (OSError, subprocess.SubprocessError):
        return out
    mine, theirs = {}, {}
    parts = r.stdout.split("\0")
    for scope, kv in zip(parts[::2], parts[1::2]):
        k, _, v = kv.partition("\n")
        (mine if scope in ("system", "global") else theirs)[k] = v
    for k, v in theirs.items():
        if k == "core.sshcommand":
            out += ["-c", "core.sshCommand=" + mine.get(k, "ssh")]
            continue
        name, what = re.match(r"filter\.(.*)\.(\w+)$", k, re.S).groups()
        if mine.get(k) == v or (name == "lfs" and LFS.get(what) == v) or what == "required":
            continue
        if "=" in k:                     # (-c can't name it: nothing with a name like that is read)
            raise ValueError("unusual git settings")
        out += ["-c", f"{k}={mine.get(k, '')}"]
        if f"filter.{name}.required" not in mine:
            out += ["-c", f"filter.{name}.required=false"]
    return out


def git(d, *a, timeout=4, fetch=False):
    """(exit code, stdout, stderr); fetch: something you asked for, which may download what it needs"""
    env = {k: v for k, v in ENV.items() if k != "GIT_NO_LAZY_FETCH"} if fetch else ENV
    try:
        r = subprocess.run(["git", *flags(d), *(["-C", d] if d else []), *a], capture_output=True, text=True,
                           errors="replace", timeout=timeout, env=env)
        return r.returncode, r.stdout, r.stderr
    except (OSError, subprocess.SubprocessError, ValueError) as e:
        return 1, "", str(e)
