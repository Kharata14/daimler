#!/usr/bin/env python3
"""Voice typing (Super+H): turns a recording into text with Gemini, using Atlas's key.

    dictate.py <file.wav> [--lang auto|ka|en] [--tidy]     JSON {"text"} or {"error"}

The recording goes to Google's Gemini API (the same as Atlas) and nowhere else; the file is deleted
afterwards. The key is read from ~/.config/atlas/key (or Atlas's .env) and sent in a header, never
in the address. --tidy drops "um" / "uh" and fixes punctuation; without it the words are kept as said.
"""
import base64
import json
import os
import re
import sys
import urllib.error
import urllib.request

HOME = os.path.expanduser("~")
MODELS = ["gemini-3.5-flash-lite", "gemini-3.8-flash", "gemini-3.1-flash-lite", "gemini-2.5-flash"]   # the light one first: 2-3x faster for this


def key():
    try:
        k = open(os.path.join(HOME, ".config/atlas/key")).read().strip()
        if k:
            return k
    except OSError:
        pass
    try:
        m = re.search(r'ATLAS_DIR="\$\{ATLAS_DIR:-([^}]*)\}"', open(os.path.join(HOME, ".local/bin/atlas")).read())
        for l in open(os.path.join(m.group(1) if m else "", ".env")):
            m = re.match(r"\s*(?:export\s+)?(?:GEMINI|GOOGLE)_API_KEY\s*=\s*['\"]?([^'\"\s#]+)", l)
            if m:
                return m.group(1)
    except (OSError, AttributeError):
        pass
    return ""


def main():
    a = sys.argv[1:]
    if not a:
        sys.exit(2)
    path = a[0]
    lang = a[a.index("--lang") + 1] if "--lang" in a else "auto"
    tidy = "--tidy" in a
    k = key()
    try:
        audio = open(path, "rb").read()
    except OSError:
        print(json.dumps({"error": "Nothing was recorded"}))
        return
    finally:
        try:
            os.remove(path)
        except OSError:
            pass
    if not k:
        print(json.dumps({"error": "Voice typing needs a Gemini key: Settings › Atlas"}))
        return
    if len(audio) < 8000:            # well under half a second
        print(json.dumps({"text": ""}))
        return
    said = {"ka": "The speech is in Georgian; write it in Georgian script.",
            "en": "The speech is in English."}.get(lang, "Write each language in its own script (Georgian in Georgian script).")
    how = ("Leave out filler words (um, uh, ეეე) and false starts, and add punctuation." if tidy
           else "Keep the words exactly as said; add only punctuation.")
    prompt = ("Transcribe this recording for typing into a text field. " + said + " " + how +
              " Reply with the text only: no quotes, no comments. If nothing is said, reply with nothing.")
    body = json.dumps({"contents": [{"parts": [{"text": prompt},
                                               {"inline_data": {"mime_type": "audio/wav", "data": base64.b64encode(audio).decode()}}]}],
                       "generationConfig": {"temperature": 0}}).encode()
    last = "Couldn't reach Gemini"
    for model in MODELS:
        req = urllib.request.Request(f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent", data=body,
                                     headers={"Content-Type": "application/json", "x-goog-api-key": k})
        try:
            with urllib.request.urlopen(req, timeout=40) as r:
                d = json.load(r)
            parts = d.get("candidates", [{}])[0].get("content", {}).get("parts", [])
            text = "".join(p.get("text", "") for p in parts).strip()
            print(json.dumps({"text": text}, ensure_ascii=False))
            return
        except urllib.error.HTTPError as e:
            last = {400: "Gemini didn't take the recording", 401: "The Gemini key doesn't work: Settings › Atlas",
                    403: "The Gemini key doesn't work: Settings › Atlas", 429: "Gemini is busy (too many requests); try again in a minute"}.get(e.code, f"Gemini answered {e.code}")
            if e.code in (401, 403):
                break
        except Exception:
            last = "Couldn't reach Gemini (offline?)"
    print(json.dumps({"error": last}))


if __name__ == "__main__":
    main()
