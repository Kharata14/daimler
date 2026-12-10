#!/usr/bin/env python3
"""Daimler's own wallpapers, drawn with maths: every one comes in a dark and a light version
(name-dark.jpg / name-light.jpg; Daimler swaps them when you switch light/dark).

    render.py                       all of them at 7680x4320 into ./daimler/
    render.py --size 1920x1080 --out preview  [name ...]

GPL-3.0-or-later, like Daimler; the pictures it makes are CC0 (use them for anything).
"""
import argparse, os, sys
import numpy as np
from PIL import Image

# ---------------------------------------------------------------- colour helpers (OKLab: smooth, even blends)

def hexrgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)

def to_lin(c): return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)

M1 = np.array([[0.4122214708, 0.5363325363, 0.0514459929], [0.2119034982, 0.6806995451, 0.1073969566],
               [0.0883024619, 0.2817188376, 0.6299787005]], np.float32)
M2 = np.array([[0.2104542553, 0.7936177850, -0.0040720468], [1.9779984951, -2.4285922050, 0.4505937099],
               [0.0259040371, 0.7827717662, -0.8086757660]], np.float32)
def oklab(rgb): return np.cbrt(to_lin(rgb) @ M1.T) @ M2.T
def from_oklab(lab):
    lms = (lab @ np.linalg.inv(M2).T) ** 3
    return to_srgb(lms @ np.linalg.inv(M1).T)

def lab(h): return oklab(hexrgb(h))

def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)

def blobs(x, y, spec):
    """Soft colour fields: [(cx, cy, radius, colour)], blended in OKLab by gaussian weights."""
    acc = np.zeros(x.shape + (3,), np.float32); wsum = np.zeros(x.shape, np.float32)
    for cx, cy, r, col in spec:
        w = np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / (2 * r * r)).astype(np.float32) + 1e-6
        acc += w[..., None] * lab(col); wsum += w
    return acc / wsum[..., None]

def fbm(x, y, seed, octaves=4, scale=3.0):
    """Cheap smooth value noise (sums of rotated sines): gives shapes a hand-made wobble."""
    rng = np.random.default_rng(seed); v = np.zeros_like(x); amp = 1.0
    for o in range(octaves):
        a = rng.uniform(0, np.pi); f = scale * (2 ** o); ph = rng.uniform(0, 6.3, 2)
        u = x * np.cos(a) + y * np.sin(a); w = -x * np.sin(a) + y * np.cos(a)
        v += amp * np.sin(u * f + ph[0]) * np.cos(w * f * 0.7 + ph[1]); amp *= 0.5
    return v

# ---------------------------------------------------------------- the wallpapers
# each takes x in [-aspect, aspect], y in [-1, 1] (y up) and the mode, and returns OKLab

def aurora(x, y, dark):
    # the light version is dusk: aurora needs a sky dark enough to show
    sky = blobs(x, y, [(-1.2, 1.1, 1.2, "#081028" if dark else "#34488f"), (1.3, 1.0, 1.1, "#120b2a" if dark else "#5d4f9e"),
                       (0.0, -1.0, 1.0, "#04060d" if dark else "#c9a9d6")])
    out = sky.copy()
    if dark:   # stars
        rng = np.random.default_rng(11); n = rng.random(x.shape, np.float32)
        out[..., 0] += (n > 0.9996) * rng.uniform(0.2, 0.7, x.shape).astype(np.float32) * smooth(-0.3, 0.4, y)
    for i, (col, amp, off, seed) in enumerate([("#36f1c8", 0.16, 0.05, 1), ("#8a7dff", 0.13, 0.22, 2), ("#ff7ac0", 0.09, 0.36, 3)]):
        path = off + amp * np.sin(x * 1.1 + i * 1.9) + 0.05 * np.sin(x * 2.7 + i) + 0.03 * fbm(x, y * 0, seed, 3, 1.5)
        d = y - path
        # a sharp lower edge, light fading upward in fine vertical streaks (like real aurora curtains)
        body = np.where(d < 0, np.exp(-(d / 0.06) ** 2), np.exp(-d / (0.26 - i * 0.05)))
        warp = x + 0.08 * fbm(x, y, seed + 5, 3, 2.5)                          # curtains sway, so streaks aren't straight
        streak = (0.78 + 0.12 * np.sin(warp * 23 + i) + 0.07 * np.sin(warp * 57 + 2 * i) + 0.03 * np.sin(warp * 131))
        streak *= 0.75 + 0.25 * np.sin(x * 2.3 + seed)                        # brighter and fainter stretches
        k = np.clip(body * streak, 0, 1)[..., None] * ((0.9 - i * 0.15) if dark else (0.75 - i * 0.12))
        c = lab(col)
        out = out * (1 - k) + c * k
    # a low mountain ridge in front
    ridge = -0.62 + 0.09 * np.sin(x * 1.7 + 0.4) + 0.04 * np.sin(x * 4.3) + 0.012 * fbm(x, y * 0, 30, 4, 6)
    m = smooth(0.003, -0.003, y - ridge)[..., None]
    out = out * (1 - m) + lab("#03050b" if dark else "#1d2147") * m
    return out

def silk(x, y, dark, px=1.0):
    h = (0.55 * np.sin(1.3 * x + 0.9 * y + 0.7 * np.sin(1.8 * y)) + 0.35 * np.sin(2.0 * x - 1.1 * y + 1.3)
         + 0.18 * np.sin(3.2 * x + 0.5 + 0.9 * np.sin(1.4 * x)))
    gx = np.gradient(h, axis=1) / px; gy = -np.gradient(h, axis=0) / px      # per unit of x/y: the same at any size
    n = np.stack([-gx * 1.4, -gy * 1.4, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    L = np.array([-0.5, 0.6, 0.62], np.float32); L /= np.linalg.norm(L)
    light = np.clip(n @ L, 0, 1)
    spec = np.clip(n @ (L + np.array([0, 0, 1], np.float32)) / np.linalg.norm(L + np.array([0, 0, 1], np.float32)), 0, 1) ** 40
    t = smooth(-1.0, 1.0, h)[..., None]
    a, b = (lab("#2b1d66"), lab("#7a2357")) if dark else (lab("#c6c0ff"), lab("#ffc3d9"))
    out = a * (1 - t) + b * t
    out = out.copy()
    out[..., 0] *= (0.35 + 0.85 * light) if dark else (0.8 + 0.24 * light)
    out[..., 0] += spec * (0.22 if dark else 0.06)
    return out

def mesh(x, y, dark):
    pal = (["#0f1b4d", "#5b2a86", "#b23a6f", "#0a6f8f", "#1d0f2e", "#ff8a5c"] if dark
           else ["#a7c7ff", "#d9b8ff", "#ffb3c7", "#9fe3e0", "#fff1e0", "#ffcf9e"])
    w = 0.12 * fbm(x, y, 7, 3, 1.2)
    return blobs(x + w, y - w, [(-1.3, 0.7, 0.75, pal[0]), (-0.2, 0.9, 0.7, pal[1]), (1.2, 0.6, 0.7, pal[2]),
                                (-1.0, -0.7, 0.7, pal[3]), (0.3, -0.6, 0.65, pal[4]), (1.4, -0.8, 0.6, pal[5])])

def dunes(x, y, dark):
    sky_top, sky_low, sun = (("#0d1026", "#3a2a55", "#ffb48a") if dark else ("#8fb8ff", "#ffe1c4", "#fff3d6"))
    t = smooth(-0.3, 1.0, y)
    out = lab(sky_low) * (1 - t[..., None]) + lab(sky_top) * t[..., None]
    sd = np.sqrt((x - 0.55) ** 2 + (y - 0.05) ** 2)
    glow = np.exp(-sd / 0.35)[..., None] * (0.55 if dark else 0.6)
    out = out * (1 - glow) + lab(sun) * glow
    layers = ([("#2b2347", 0.05), ("#211b38", -0.18), ("#18142a", -0.38), ("#0f0d1c", -0.58)] if dark
              else [("#e8b9a6", 0.05), ("#d79a8c", -0.18), ("#b97d82", -0.38), ("#8f6478", -0.58)])
    for i, (col, base) in enumerate(layers):
        ridge = base + 0.12 * np.sin(x * (1.1 + i * 0.35) + i * 2.1) + 0.05 * np.sin(x * (3.1 + i) + i) + 0.015 * fbm(x, y * 0, 20 + i, 3, 4)
        m = smooth(0.004, -0.004, y - ridge)[..., None]
        shade = lab(col) * np.array([1 + 0.25 * (1 - i / 3) * (0 if dark else 0), 1, 1], np.float32)
        haze = (0.35 - i * 0.09)
        c = shade * (1 - haze) + out * haze
        c = c.copy(); c[..., 0] += 0.04 * np.clip(y - ridge + 0.25, 0, 0.25)   # light catching the crest
        out = out * (1 - m) + c * m
    return out

def glass(x, y, dark):
    bg = blobs(x, y, [(-1.3, 0.8, 1.0, "#0a0f24" if dark else "#e9eefc"), (1.4, -0.7, 1.0, "#1a0e2a" if dark else "#f6ecf8"),
                      (0.0, 0.0, 1.2, "#0d1631" if dark else "#eef3ff")])
    out = bg.copy()
    panes = [(-0.75, 0.25, 0.62, 0.42, -0.18, "#4f7bff"), (0.35, -0.05, 0.7, 0.46, 0.12, "#b35cff"),
             (1.05, 0.42, 0.42, 0.3, -0.05, "#ff6f9f"), (-0.15, -0.55, 0.5, 0.26, 0.2, "#22c7c7")]
    for cx, cy, hw, hh, rot, col in panes:
        u = (x - cx) * np.cos(rot) + (y - cy) * np.sin(rot); v = -(x - cx) * np.sin(rot) + (y - cy) * np.cos(rot)
        r = 0.09
        q = np.stack([np.abs(u) - hw + r, np.abs(v) - hh + r], -1)
        sdf = np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(np.max(q, -1), 0) - r
        inside = smooth(0.004, -0.004, sdf)[..., None]
        rim = np.exp(-np.abs(sdf) / 0.006)[..., None]
        tint = lab(col).copy()
        if not dark: tint = tint * np.array([1.0, 0.6, 0.6], np.float32) + np.array([0.12, 0, 0], np.float32)
        body = out * 0.55 + tint * 0.45
        body[..., 0] += (0.06 * smooth(0.0, -hh * 2, v) if dark else 0.02)          # brighter at the top edge
        shadow = np.exp(-np.maximum(sdf - 0.02, 0) / 0.08)[..., None] * (1 - inside) * (0.25 if dark else 0.12)
        out = out.copy(); out[..., 0:1] -= shadow * 0.25
        out = out * (1 - inside) + body * inside
        out[..., 0:1] += rim * (0.22 if dark else 0.12)
    return out

def horizon(x, y, dark):
    R = 2.6; cy = -R - 0.35                                          # a huge planet just below the screen
    d = np.sqrt(x ** 2 + (y - cy) ** 2) - R
    space = blobs(x, y, [(0, 1.2, 1.6, "#03040a" if dark else "#dfe6f5"), (0, -0.2, 1.0, "#0a1030" if dark else "#f3efe9")])
    limb = np.exp(-np.abs(d) / 0.012)[..., None]
    atm = np.exp(-np.maximum(d, 0) / 0.16)[..., None] * smooth(-0.01, 0.0, d)[..., None]
    sunx = np.exp(-((x - 0.0) ** 2) / 0.5)[..., None]
    planet = lab("#05060c" if dark else "#c8cfdd") * np.ones_like(space)
    planet[..., 0:1] += np.exp(d / 0.25)[..., None] * (0.06 if dark else 0.05) * sunx
    out = np.where((d < 0)[..., None], planet, space)
    glowc = lab("#5fb6ff" if dark else "#7aa8ff")
    out = out * (1 - atm * 0.7 * sunx) + glowc * atm * 0.7 * sunx
    out = out * (1 - limb * sunx) + lab("#e8f4ff" if dark else "#ffffff") * limb * sunx
    if dark:   # a few stars
        rng = np.random.default_rng(5); n = rng.random(x.shape, np.float32)
        stars = (n > 0.99965).astype(np.float32)[..., None] * (d > 0.05)[..., None] * rng.uniform(0.3, 1, x.shape)[..., None].astype(np.float32)
        out[..., 0:1] += stars * 0.6
    return out

ALL = {"aurora": aurora, "silk": silk, "mesh": mesh, "dunes": dunes, "glass": glass, "horizon": horizon}

# ---------------------------------------------------------------- rendering

def render(fn, w, h, dark, rows=360):
    img = np.empty((h, w, 3), np.uint8); a = w / h
    xs = np.linspace(-a, a, w, dtype=np.float32)
    rng = np.random.default_rng(1)
    pad = 8                                                          # rows of overlap so gradients don't seam
    for top in range(0, h, rows):
        lo, hi = max(0, top - pad), min(h, top + rows + pad)
        ys = np.linspace(1, -1, h, dtype=np.float32)[lo:hi]
        x, y = np.meshgrid(xs, ys)
        extra = {"px": 2 / h} if fn is silk else {}
        rgb = from_oklab(fn(x, y, dark, **extra).astype(np.float32))
        rgb = rgb[top - lo: top - lo + min(rows, h - top)]
        rgb += rng.normal(0, 0.9 / 255, rgb.shape).astype(np.float32)   # fine grain: no colour banding
        img[top: top + rgb.shape[0]] = np.clip(rgb * 255 + 0.5, 0, 255).astype(np.uint8)
    return Image.fromarray(img)

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--size", default="7680x4320"); p.add_argument("--out", default="daimler"); p.add_argument("names", nargs="*")
    a = p.parse_args()
    w, h = map(int, a.size.split("x")); os.makedirs(a.out, exist_ok=True)
    for name in a.names or ALL:
        for mode in ("dark", "light"):
            path = os.path.join(a.out, f"{name}-{mode}.jpg")
            render(ALL[name], w, h, mode == "dark").save(path, quality=93, subsampling=0, optimize=True)
            print(path, os.path.getsize(path) // 1024, "KB", flush=True)

if __name__ == "__main__":
    main()
