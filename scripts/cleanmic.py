#!/usr/bin/env python3
"""Cleaner microphone: removes keyboard clicks, fan noise and background sound from your mic.

    cleanmic.py status     JSON {installed, on, mic}
    cleanmic.py on         start the filter and make "Clean microphone" the default mic
    cleanmic.py off        put the previous mic back and stop the filter
    cleanmic.py install    install the filter (noise-suppression-for-voice, ~21 MB); asks for your
                           password through the desktop's own prompt (pkexec)

The filter (RNNoise, a small neural network, runs on the CPU) sits between your real microphone
and apps as its own PipeWire program (a user unit, daimler-clean-mic), so turning it on or off
never restarts your sound. It's tied to the mic that was the default when it was turned on.
"""
import json
import os
import shutil
import subprocess
import sys
import time

PLUGINS = ["/usr/lib/ladspa/librnnoise_ladspa.so", "/usr/lib64/ladspa/librnnoise_ladspa.so"]
UNIT = "daimler-clean-mic"
NODE = "daimler_clean_mic"
RUN = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
CONF = os.path.join(RUN, "daimler-clean-mic.conf")
PREV = os.path.expanduser("~/.local/state/daimler/clean-mic-previous")


def run(*cmd, timeout=10):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return subprocess.CompletedProcess(cmd, 1, "", "")


def plugin():
    return next((p for p in PLUGINS if os.path.exists(p)), "")


def active():
    return run("systemctl", "--user", "is-active", UNIT).stdout.strip() == "active"


def default_source():
    return run("pactl", "get-default-source").stdout.strip()


def describe(name):
    out = run("pactl", "-f", "json", "list", "sources").stdout
    try:
        for s in json.loads(out):
            if s.get("name") == name:
                return s.get("description") or name
    except ValueError:
        pass
    return name


def status():
    on = active()
    mic = ""
    if on:
        try:
            mic = describe(open(PREV).read().strip())
        except OSError:
            pass
    return {"installed": bool(plugin()), "on": on, "mic": mic}


def conf(target):
    q = json.dumps   # PipeWire's config accepts JSON strings
    return f"""context.properties = {{ log.level = 0 }}
context.spa-libs = {{
    audio.convert.* = audioconvert/libspa-audioconvert
    support.*       = support/libspa-support
}}
context.modules = [
    {{ name = libpipewire-module-rt args = {{ }} flags = [ ifexists nofail ] }}
    {{ name = libpipewire-module-protocol-native }}
    {{ name = libpipewire-module-client-node }}
    {{ name = libpipewire-module-adapter }}
    {{ name = libpipewire-module-filter-chain
        args = {{
            node.description = "Clean microphone"
            media.name = "Clean microphone"
            filter.graph = {{
                nodes = [
                    {{ type = ladspa name = rnnoise plugin = {q(plugin())} label = noise_suppressor_mono
                       control = {{ "VAD Threshold (%)" = 50.0 "VAD Grace Period (ms)" = 200 "Retroactive VAD Grace (ms)" = 0 }} }}
                ]
            }}
            capture.props = {{
                node.name = "capture.{NODE}"
                node.passive = true
                audio.rate = 48000
                target.object = {q(target)}
                node.dont-reconnect = true
            }}
            playback.props = {{
                node.name = "{NODE}"
                media.class = Audio/Source
                audio.rate = 48000
            }}
        }}
    }}
]
"""


def on():
    if not plugin():
        return {"ok": False, "error": "not installed"}
    if active():
        return {"ok": True}
    cur = default_source()
    if not cur or cur == NODE:
        return {"ok": False, "error": "No microphone found"}
    os.makedirs(os.path.dirname(PREV), exist_ok=True)
    with open(PREV, "w") as f:
        f.write(cur)
    with open(CONF, "w") as f:
        f.write(conf(cur))
    run("systemctl", "--user", "reset-failed", UNIT)
    r = run("systemd-run", "--user", "--quiet", f"--unit={UNIT}", "--collect", "pipewire", "-c", CONF)
    if r.returncode:
        return {"ok": False, "error": (r.stderr.strip() or "Couldn't start the filter")[:200]}
    for _ in range(30):                     # until the new mic shows up
        if NODE in run("pactl", "list", "short", "sources").stdout:
            run("pactl", "set-default-source", NODE)
            return {"ok": True}
        time.sleep(0.1)
    run("systemctl", "--user", "stop", UNIT)
    return {"ok": False, "error": "The filter didn't start"}


def off():
    try:
        prev = open(PREV).read().strip()
    except OSError:
        prev = ""
    if default_source() == NODE and prev:
        run("pactl", "set-default-source", prev)
    run("systemctl", "--user", "stop", UNIT)
    return {"ok": True}


def install():
    if not shutil.which("pkexec"):
        return {"ok": False, "error": "pkexec is missing"}
    p = subprocess.run(["pkexec", "pacman", "-S", "--needed", "--noconfirm", "noise-suppression-for-voice"],
                       capture_output=True, text=True)
    if p.returncode in (126, 127):
        return {"ok": False, "error": "cancelled"}
    if p.returncode:
        return {"ok": False, "error": (p.stderr.strip().splitlines() or ["It didn't install"])[-1][:200]}
    return {"ok": True}


if __name__ == "__main__":
    a = sys.argv[1:2]
    fn = {"status": status, "on": on, "off": off, "install": install}.get(a[0] if a else "")
    if not fn:
        print(__doc__.strip())
        sys.exit(2)
    try:
        print(json.dumps(fn()))
    except Exception as e:   # noqa: BLE001
        print(json.dumps({"ok": False, "error": str(e)}))
