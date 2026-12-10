#!/usr/bin/env python3
"""Clear out Daimler's background helpers left behind by an earlier run (Daimler reloads/restarts used to
orphan them: extra gesture readers, file watchers, and "Keep awake" locks that stopped the laptop
from sleeping). Run by Daimler when it starts.

Only these known helpers are touched, and only when no running Quickshell is among their ancestors
(so the running Daimler, and the test desktop, keep theirs). Apps Daimler opened for you are never matched.

    reap.py          end the leftovers, print what was ended (JSON)
    reap.py --dry    only list them
"""
import json, os, re, signal, sys

HELPERS = [
    re.compile(r"/quickshell/(daimler|glass)(-dev)?/scripts/(touchgest|phonewatch|activities)\.py\b"),
    re.compile(r"^(/usr/bin/)?sh /\S+/quickshell/(daimler|glass)(-dev)?/scripts/(dlwatch|snapwatch|camwatch)\.sh"),
    re.compile(r"^(/usr/bin/)?systemd-inhibit --what=idle:sleep --who=(Daimler|Glass) "),
    re.compile(r"^(setpriv --pdeathsig \S+ )?nmcli monitor$"),
    re.compile(r"^(setpriv --pdeathsig \S+ )?inotifywait -mq -e close_write,moved_to --format %w%f "),
    re.compile(r"^(setpriv --pdeathsig \S+ )?inotifywait -mq -e open,close_write,close_nowrite /dev/video"),
    re.compile(r"^(setpriv --pdeathsig \S+ )?inotifywait -m -q -e create,moved_to,moved_from,delete,close_write --format %e "),
    re.compile(r"^(setpriv --pdeathsig \S+ )?wl-paste --type image --watch sh -c\s+f=\"\$1/clip-"),
    re.compile(r"^(setpriv --pdeathsig \S+ )?hyprsunset -t 4300$"),
]


def info(pid):
    try:
        with open(f"/proc/{pid}/stat") as f:
            st = f.read()
        ppid = int(st[st.rindex(")") + 2:].split()[1])
        comm = st[st.index("(") + 1:st.rindex(")")]
        cmd = open(f"/proc/{pid}/cmdline").read().replace("\0", " ").strip()
        return ppid, comm, cmd
    except (OSError, ValueError):
        return None


def owned_by_quickshell(pid, procs):
    seen = 0
    while pid > 1 and seen < 64:
        p = procs.get(pid)
        if not p:
            return False
        if p[1] in ("qs", "quickshell", ".quickshell-wra"):
            return True
        pid = p[0]
        seen += 1
    return False


def main():
    dry = "--dry" in sys.argv
    me = os.getpid()
    procs = {}
    for d in os.listdir("/proc"):
        if d.isdigit():
            i = info(int(d))
            if i:
                procs[int(d)] = i
    ended = []
    for pid, (ppid, comm, cmd) in procs.items():
        if pid == me or not any(h.search(cmd) for h in HELPERS):
            continue
        if owned_by_quickshell(ppid, procs):
            continue
        ended.append({"pid": pid, "cmd": cmd[:90]})
        if not dry:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass
    print(json.dumps({"ended" if not dry else "would_end": ended}))


if __name__ == "__main__":
    main()
