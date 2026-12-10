#!/usr/bin/env python3
"""4-finger vertical swipes for the Daimler desktop, with live progress so a panel can follow the
fingers. Reads the touchpad's evdev device directly (you're in the `input` group; nothing is
grabbed, Hyprland keeps getting every event). Prints one line per change:

    begin up|down          4 fingers started moving vertically
    move <progress>        0 = where they started, 1 = a full swipe (~35% of the pad's height)
    end <progress> <vel>   fingers lifted; vel = progress per second over the last ~60 ms

Horizontal 4-finger swipes (Hyprland's workspace swipe) are ignored. Stdlib only, ~0% CPU:
it blocks on read() until the pad reports something.
"""
import fcntl
import os
import struct
import sys

EV_SYN, EV_KEY, EV_ABS = 0, 1, 3
BTN_TOOL = {0x145: 1, 0x14d: 2, 0x14e: 3, 0x14f: 4, 0x148: 5}
ABS_MT_SLOT, ABS_MT_X, ABS_MT_Y, ABS_MT_ID = 0x2f, 0x35, 0x36, 0x39
FULL = 0.35          # a full swipe, as a fraction of the pad's height
LOCK = 0.035         # how far before the direction is decided
EVENT = struct.Struct("llHHi")


def find_touchpad() -> str | None:
    blocks = open("/proc/bus/input/devices").read().split("\n\n")
    for b in blocks:
        if "Touchpad" in b or "touchpad" in b:
            for line in b.splitlines():
                if line.startswith("H: Handlers="):
                    for h in line.split("=", 1)[1].split():
                        if h.startswith("event"):
                            return "/dev/input/" + h
    return None


def abs_range(fd: int, code: int) -> tuple[int, int]:
    buf = bytearray(24)
    fcntl.ioctl(fd, 0x80184540 + code, buf)          # EVIOCGABS(code)
    _, lo, hi, *_ = struct.unpack("6i", buf)
    return lo, max(hi, lo + 1)


def say(*parts) -> None:
    sys.stdout.write(" ".join(str(p) for p in parts) + "\n")
    sys.stdout.flush()


def main() -> None:
    path = sys.argv[1] if len(sys.argv) > 1 else find_touchpad()
    if not path:
        sys.exit("no touchpad")
    fd = os.open(path, os.O_RDONLY)
    xlo, xhi = abs_range(fd, ABS_MT_X)
    ylo, yhi = abs_range(fd, ABS_MT_Y)
    w, h = xhi - xlo, yhi - ylo

    slot = 0
    pos: dict[int, list[float]] = {}      # slot -> [x, y] for fingers down
    fingers = 0
    start = None                           # (x, y) average when 4 fingers landed
    state = "idle"                         # idle | wait | vert | horiz
    direction = ""
    progress = 0.0
    hist: list[tuple[float, float]] = []   # (time, progress) for the release velocity

    while True:
        data = os.read(fd, EVENT.size * 64)
        for i in range(0, len(data) - EVENT.size + 1, EVENT.size):
            sec, usec, typ, code, val = EVENT.unpack_from(data, i)
            if typ == EV_ABS:
                if code == ABS_MT_SLOT:
                    slot = val
                elif code == ABS_MT_ID:
                    if val < 0:
                        pos.pop(slot, None)
                    else:
                        pos.setdefault(slot, [0.0, 0.0])
                elif code == ABS_MT_X and slot in pos:
                    pos[slot][0] = (val - xlo) / w
                elif code == ABS_MT_Y and slot in pos:
                    pos[slot][1] = (val - ylo) / h
            elif typ == EV_KEY and code in BTN_TOOL:
                if val:
                    fingers = BTN_TOOL[code]
                elif fingers == BTN_TOOL[code]:
                    fingers = 0
            elif typ == EV_SYN and code == 0:
                pts = list(pos.values())
                avg = (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)) if pts else None
                if fingers == 4 and avg:
                    if state == "idle":
                        state, start, hist = "wait", avg, []
                    elif state == "wait":
                        dx, dy = avg[0] - start[0], avg[1] - start[1]
                        if abs(dy) > LOCK and abs(dy) > 1.4 * abs(dx):
                            state, direction = "vert", ("up" if dy < 0 else "down")
                            start = avg
                            say("begin", direction)
                        elif abs(dx) > LOCK:
                            state = "horiz"            # workspace swipe: Hyprland's
                    elif state == "vert":
                        dy = avg[1] - start[1]
                        progress = max(-0.2, min(1.4, (-dy if direction == "up" else dy) / FULL))
                        now = sec + usec / 1e6       # the kernel's timestamp: batching doesn't skew speed
                        hist.append((now, progress))
                        hist = [p for p in hist if now - p[0] < 0.08]
                        say("move", round(progress, 4))
                elif state != "idle" and fingers != 4:
                    if state == "vert":
                        vel = 0.0
                        if len(hist) >= 2 and hist[-1][0] > hist[0][0]:
                            vel = (hist[-1][1] - hist[0][1]) / (hist[-1][0] - hist[0][0])
                        say("end", round(progress, 4), round(vel, 3))
                    state, progress = "idle", 0.0


if __name__ == "__main__":
    # end with Daimler (PR_SET_PDEATHSIG), and don't start at all if Daimler is already gone
    try:
        import ctypes, signal as _sig
        ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, _sig.SIGTERM)
    except Exception:
        pass
    if os.getppid() == 1:
        sys.exit(0)
    try:
        main()
    except KeyboardInterrupt:
        pass
