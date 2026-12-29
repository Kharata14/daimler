#!/usr/bin/env python3
"""Cutting a screen recording and making it small enough to send (services/Trim.qml).

    trimrec.py info FILE                         length, size, sound and ten small pictures from it
    trimrec.py save FILE START END video|gif     prints progress lines, then {"ok", "path", "size"}
The recording itself is never changed: the short one is a new file beside it.
"""
import json, os, re, shutil, subprocess, sys, tempfile

LIMIT = 9_500_000            # what most chats still take (10 MB)
Q = ["ffmpeg", "-v", "error", "-nostdin", "-y"]


def probe(f):
    r = json.loads(subprocess.run(["ffprobe", "-v", "error", "-of", "json", "-show_format", "-show_streams", "file:" + f], capture_output=True, text=True, timeout=20).stdout or "{}")
    v = next((s for s in r.get("streams", []) if s.get("codec_type") == "video"), None)
    if not v:
        raise ValueError
    return {"length": float(r["format"]["duration"]), "w": v["width"], "h": v["height"], "size": os.path.getsize(f),
            "sound": any(s.get("codec_type") == "audio" for s in r["streams"])}


def info(f):
    r = probe(f)
    d = os.path.join(os.path.expanduser("~/.cache/daimler"), "trim")
    shutil.rmtree(d, ignore_errors=True)          # (only ever the last recording's)
    os.makedirs(d, mode=0o700)
    n = 10
    subprocess.run(Q + ["-i", "file:" + f, "-vf", f"fps={n / max(r['length'], 0.2):.6f},scale=-2:96", "-frames:v", str(n), "-q:v", "5", d + "/%02d.jpg"], timeout=60)
    r["pics"] = [os.path.join(d, p) for p in sorted(os.listdir(d))]
    return r


def run(args, length, base, share):
    """ffmpeg with progress: base..base+share of the bar"""
    p = subprocess.Popen(["nice", "-n", "10"] + Q[:-1] + ["-y", "-progress", "pipe:1"] + args, stdout=subprocess.PIPE, text=True)
    for l in p.stdout:
        m = re.match(r"out_time_us=(\d+)", l)
        if m:
            print(json.dumps({"progress": round(base + share * min(1, int(m[1]) / 1e6 / max(0.1, length)), 3)}), flush=True)
    return p.wait() == 0


def free(f, ext):
    stem = os.path.splitext(f)[0] + "-short"
    k, out = 1, stem + ext
    while os.path.lexists(out):
        k += 1
        out = f"{stem}-{k}{ext}"
    return out


def save(f, a, b, kind):
    i = probe(f)
    a, b = max(0.0, a), min(i["length"], b)
    if b - a < 0.2:
        return {"error": "Nothing left to save"}
    n = b - a
    cut = ["-ss", f"{a:.3f}", "-t", f"{n:.3f}", "-i", "file:" + f]
    ext = ".gif" if kind == "gif" else ".mp4"
    fd, tmp = tempfile.mkstemp(prefix=".daimler-", suffix=ext, dir=os.path.dirname(f))
    os.close(fd)
    try:
        if kind == "gif":
            for fps, w in ((15, 800), (10, 560), (8, 400)):
                vf = f"fps={fps},scale='min({w},iw)':-2:flags=lanczos,split[x][y];[x]palettegen=stats_mode=diff[p];[y][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle"
                if not run(cut + ["-filter_complex", vf, "-an", "file:" + tmp], n, 0, 1):
                    return {"error": "The GIF couldn't be made"}
                if os.path.getsize(tmp) <= LIMIT:
                    break
        else:
            size = "scale='trunc(min(1,1600/iw)*iw/2)*2':-2"
            sound = ["-c:a", "aac", "-b:a", "96k"] if i["sound"] else ["-an"]
            x = ["-c:v", "libx264", "-preset", "medium", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
            if not run(cut + ["-vf", size + ",fps=30"] + x + ["-crf", "26"] + sound + ["file:" + tmp], n, 0, 1):
                return {"error": "The video couldn't be made"}
            if os.path.getsize(tmp) > LIMIT:              # too big: aim for the size instead
                rate = int(LIMIT * 0.93 * 8 / n / 1000) - (96 if i["sound"] else 0)
                if rate >= 150:
                    rx = ["-b:v", f"{rate}k", "-maxrate", f"{int(rate * 1.4)}k", "-bufsize", f"{rate * 2}k"]
                    small = size.replace("1600", "1280" if rate > 900 else "854")
                    if not run(cut + ["-vf", small + ",fps=" + ("30" if rate > 900 else "20")] + x + rx + sound + ["file:" + tmp], n, 0, 1):
                        return {"error": "The video couldn't be made"}
        out = free(f, ext)
        os.link(tmp, out)                       # never replaces a file
        os.chmod(out, 0o644)
        return {"ok": True, "path": out, "size": os.path.getsize(out), "fits": os.path.getsize(out) <= 10_000_000}
    finally:
        os.unlink(tmp)


if __name__ == "__main__":
    a = sys.argv[1:]
    try:
        if a[:1] == ["info"] and len(a) == 2:
            print(json.dumps(info(a[1])))
        elif a[:1] == ["save"] and len(a) == 5 and a[4] in ("video", "gif"):
            print(json.dumps(save(a[1], float(a[2]), float(a[3]), a[4])))
        else:
            sys.exit(__doc__)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        print(json.dumps({"error": "This recording can't be read"}))
