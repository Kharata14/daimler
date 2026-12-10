#!/usr/bin/env python3
"""Settings › Atlas: turn Atlas and his voice on/off, and keep his Gemini API key.

    atlasctl.py status            JSON {installed, enabled, voice, wake, key: "saved"|"old"|"none", running, dir}
    atlasctl.py set-key           reads the key from stdin (never from the command line) and saves it to
                                  ~/.config/atlas/key (only you can read it). An old key in the project's
                                  .env is taken out, so there's one place for it, outside the code
    atlasctl.py forget-key        deletes the saved key
    atlasctl.py test              asks Google whether the key works: JSON {ok, why}
    atlasctl.py enable on|off     Atlas at all (off: stopped, not started at login, gone from the dock)
    atlasctl.py voice on|off      the spoken conversation (Gemini Live). Off: typing still works

The key itself is never printed.
"""
import json, os, re, subprocess, sys, urllib.error, urllib.request

HOME = os.path.expanduser("~")
CONF = os.path.join(HOME, ".config/atlas")
KEY = os.path.join(CONF, "key")
OFF = os.path.join(CONF, "off")
VOICE_OFF = os.path.join(CONF, "voice-off")
WAKE_OFF = os.path.join(CONF, "wake-off")
LAUNCHER = os.path.join(HOME, ".local/bin/atlas")


def atlas_dir():
    try:
        m = re.search(r'ATLAS_DIR="\$\{ATLAS_DIR:-([^}]*)\}"', open(LAUNCHER).read())
        return m.group(1) if m else ""
    except OSError:
        return ""


def env_key_line(path):
    try:
        return any(re.match(r"\s*(export\s+)?(GEMINI|GOOGLE)_API_KEY\s*=\s*\S", l) for l in open(path))
    except OSError:
        return False


def read_key():
    try:
        k = open(KEY).read().strip()
        if k:
            return k
    except OSError:
        pass
    d = atlas_dir()
    try:
        for l in open(os.path.join(d, ".env")):
            m = re.match(r"\s*(?:export\s+)?(?:GEMINI|GOOGLE)_API_KEY\s*=\s*['\"]?([^'\"\s#]+)", l)
            if m:
                return m.group(1)
    except OSError:
        pass
    return ""


def running():
    try:
        pid = open(os.path.join((os.environ.get("XDG_RUNTIME_DIR") or "/tmp"), "atlas.pid")).read().strip()
        return "assistant.py" in open(f"/proc/{pid}/cmdline").read()
    except (OSError, ValueError):
        return False


def status():
    d = atlas_dir()
    installed = bool(d) and os.path.exists(os.path.join(d, ".venv/bin/python"))
    has_file = os.path.exists(KEY) and os.path.getsize(KEY) > 0
    key = "saved" if has_file else "old" if d and env_key_line(os.path.join(d, ".env")) else "none"
    return {"installed": installed, "enabled": not os.path.exists(OFF), "voice": not os.path.exists(VOICE_OFF),
            "wake": not os.path.exists(WAKE_OFF), "key": key, "running": running(), "dir": d if installed else ""}


def flag(path, on):
    os.makedirs(CONF, exist_ok=True)
    if on:
        open(path, "a").close()
    elif os.path.exists(path):
        os.remove(path)


def restart(quiet=True):
    """Atlas reads his settings when he starts: restart him without the greeting."""
    if not os.path.exists(LAUNCHER):
        return
    subprocess.run([LAUNCHER, "--stop"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
    env = dict(os.environ, ATLAS_BOOT_BRIEF="0")
    subprocess.Popen(["setsid", LAUNCHER, "--background"], env=env, stdin=subprocess.DEVNULL,
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def set_key(k):
    k = k.strip()
    if not re.fullmatch(r"[A-Za-z0-9_.\-]{20,200}", k):   # old keys: AIza…; newer ones have dots
        print(json.dumps({"ok": False, "why": "That doesn't look like a key"}))
        return 1
    os.makedirs(CONF, mode=0o700, exist_ok=True)
    old = os.umask(0o077)
    try:
        tmp = KEY + ".new"
        with open(tmp, "w") as f:
            f.write(k + "\n")
        os.chmod(tmp, 0o600)
        os.replace(tmp, KEY)
    finally:
        os.umask(old)
    # one place for the key: take the old one out of the project's .env (it's also safer outside the code)
    d = atlas_dir()
    env = os.path.join(d, ".env") if d else ""
    if env and env_key_line(env):
        lines = open(env).read().splitlines(True)
        keep = [l for l in lines if not re.match(r"\s*(export\s+)?(GEMINI|GOOGLE)_API_KEY\s*=", l)]
        with open(env, "w") as f:
            f.writelines(keep)
    print(json.dumps({"ok": True}))
    return 0


def test():
    k = read_key()
    if not k:
        return {"ok": False, "why": "No key yet"}
    req = urllib.request.Request("https://generativelanguage.googleapis.com/v1beta/models?pageSize=1",
                                 headers={"x-goog-api-key": k})
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            return {"ok": r.status == 200, "why": ""}
    except urllib.error.HTTPError as e:
        if e.code not in (400, 401, 403):
            return {"ok": False, "why": f"Google answered {e.code}"}
        if not (os.path.exists(KEY) and os.path.getsize(KEY) > 0):   # tested the one in Atlas's folder (.env)
            return {"ok": False, "why": "The key in Atlas's folder isn't valid (deleted?). Paste the new one above and press Save"}
        return {"ok": False, "why": "Google says the key isn't valid. Paste a new one above and press Save"}
    except Exception:
        return {"ok": False, "why": "Couldn't reach Google (internet?)"}


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["status"]:
        print(json.dumps(status()))
    elif a[:1] == ["set-key"]:
        rc = set_key(sys.stdin.readline())
        if rc == 0 and status()["enabled"]:
            restart()
        sys.exit(rc)
    elif a[:1] == ["forget-key"]:
        if os.path.exists(KEY):
            os.remove(KEY)
        subprocess.run([LAUNCHER, "--stop"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
        print(json.dumps({"ok": True}))
    elif a[:1] == ["test"]:
        print(json.dumps(test()))
    elif a[:1] == ["enable"] and a[1:] in (["on"], ["off"]):
        flag(OFF, a[1] == "off")
        if a[1] == "off":
            subprocess.run([LAUNCHER, "--stop"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
        else:
            restart()
        print(json.dumps(status()))
    elif a[:1] == ["voice"] and a[1:] in (["on"], ["off"]):
        flag(VOICE_OFF, a[1] == "off")
        if status()["enabled"]:
            restart()
        print(json.dumps(status()))
    else:
        sys.exit(2)
