#!/usr/bin/env python3
"""Generate the Linelet app icon.

Renders the stacked-lines "L" lettermark on a dark squircle, resizes it into
the standard .iconset sizes with `sips`, and packs `assets/icon.icns` with
`iconutil`. Also writes `assets/icon.png` for previews. The vector master lives
in `assets/icon.svg`; keep the artwork in sync when changing geometry or colors.
"""

import math
import os
import shutil
import struct
import subprocess
import tempfile
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "assets")
ICNS = os.path.join(ASSETS, "icon.icns")
PNG = os.path.join(ASSETS, "icon.png")

BASE = 1024
SS = 2  # supersample factor for edge smoothing

# Container (macOS squircle) --------------------------------------------------
BOX0 = 64
BOX1 = 960
RADIUS = 204
BG_TOP = (39, 39, 42)       # #27272A
BG_BOTTOM = (9, 9, 11)      # #09090B
GLOW = (16, 185, 129)       # #10B981
GLOW_CX = 570.0
GLOW_CY = 700.0
GLOW_R = 520.0
GLOW_STRENGTH = 0.16

# Lettermark "L": two stacked input lines plus one joined accent line ---------
BAR_X0, BAR_X1 = 276, 428
SEG1_Y0, SEG1_Y1 = 196, 352
SEG2_Y0, SEG2_Y1 = 388, 544
L_Y0, L_Y1 = 580, 838
FOOT_Y0, FOOT_Y1 = 686, 838
FOOT_X1 = 748
EDGE_R = 36

FG_TOP = (250, 250, 250)    # #FAFAFA
FG_BOTTOM = (180, 180, 190) # #B4B4BE
FG_Y0, FG_Y1 = 196, 544

ACC_TOP = (110, 231, 183)   # #6EE7B7
ACC_BOTTOM = (16, 185, 129) # #10B981
ACC_Y0, ACC_Y1 = 580, 838

SHADOW = (0, 0, 0)


def write_png(path, width, height, rgba):
    def chunk(kind, data):
        payload = kind + data
        crc = zlib.crc32(payload) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + payload + struct.pack(">I", crc)

    rows = bytearray()
    stride = width * 4
    for y in range(height):
        rows.append(0)
        rows += rgba[y * stride : (y + 1) * stride]

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", zlib.compress(bytes(rows), 9)))
        f.write(chunk(b"IEND", b""))


def _clamp01(v):
    return 0.0 if v < 0.0 else 1.0 if v > 1.0 else v


def _in_rounded_rect(x, y, x0, y0, x1, y1, r):
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    cx = x0 + r if x < x0 + r else (x1 - r if x > x1 - r else x)
    cy = y0 + r if y < y0 + r else (y1 - r if y > y1 - r else y)
    dx = x - cx
    dy = y - cy
    return dx * dx + dy * dy <= r * r


def _in_stroke(x, y):
    """Returns 0 for background, 1 for light input bars, 2 for the accent L."""
    if _in_rounded_rect(x, y, BAR_X0, SEG1_Y0, BAR_X1, SEG1_Y1, EDGE_R):
        return 1
    if _in_rounded_rect(x, y, BAR_X0, SEG2_Y0, BAR_X1, SEG2_Y1, EDGE_R):
        return 1
    if _in_rounded_rect(x, y, BAR_X0, L_Y0, BAR_X1, L_Y1, EDGE_R):
        return 2
    if _in_rounded_rect(x, y, BAR_X0, FOOT_Y0, FOOT_X1, FOOT_Y1, EDGE_R):
        return 2
    return 0


def _lerp(a, b, t):
    return a + (b - a) * t


def _bg_color(x, y):
    t = _clamp01((y - BOX0) / float(BOX1 - BOX0))
    r = _lerp(BG_TOP[0], BG_BOTTOM[0], t)
    g = _lerp(BG_TOP[1], BG_BOTTOM[1], t)
    b = _lerp(BG_TOP[2], BG_BOTTOM[2], t)
    dx = x - GLOW_CX
    dy = y - GLOW_CY
    d = math.sqrt(dx * dx + dy * dy)
    if d < GLOW_R:
        glow = (1.0 - d / GLOW_R)
        glow = glow * glow * GLOW_STRENGTH
        r = _lerp(r, GLOW[0], glow)
        g = _lerp(g, GLOW[1], glow)
        b = _lerp(b, GLOW[2], glow)
    return r, g, b


def render(size):
    inv = 1.0 / (SS * SS)
    out = bytearray(size * size * 4)
    mask = [0.0] * (size * size)

    for oy in range(size):
        row = oy * size
        for ox in range(size):
            cont = 0
            light = 0
            accent = 0
            for sy in range(SS):
                y = oy + (sy + 0.5) / SS
                if y < BOX0 or y > BOX1:
                    continue
                for sx in range(SS):
                    x = ox + (sx + 0.5) / SS
                    if not _in_rounded_rect(x, y, BOX0, BOX0, BOX1, BOX1, RADIUS):
                        continue
                    cont += 1
                    kind = _in_stroke(x, y)
                    if kind == 1:
                        light += 1
                    elif kind == 2:
                        accent += 1

            idx = row + ox
            mask[idx] = cont * inv
            if cont == 0:
                continue

            px = ox + 0.5
            py = oy + 0.5
            bg_r, bg_g, bg_b = _bg_color(px, py)

            lt = _clamp01((py - FG_Y0) / float(FG_Y1 - FG_Y0))
            fg_r = _lerp(FG_TOP[0], FG_BOTTOM[0], lt)
            fg_g = _lerp(FG_TOP[1], FG_BOTTOM[1], lt)
            fg_b = _lerp(FG_TOP[2], FG_BOTTOM[2], lt)

            at = _clamp01((py - ACC_Y0) / float(ACC_Y1 - ACC_Y0))
            acc_r = _lerp(ACC_TOP[0], ACC_BOTTOM[0], at)
            acc_g = _lerp(ACC_TOP[1], ACC_BOTTOM[1], at)
            acc_b = _lerp(ACC_TOP[2], ACC_BOTTOM[2], at)

            bg_n = cont - light - accent
            r = (bg_r * bg_n + fg_r * light + acc_r * accent) / cont
            g = (bg_g * bg_n + fg_g * light + acc_g * accent) / cont
            b = (bg_b * bg_n + fg_b * light + acc_b * accent) / cont

            i = idx * 4
            out[i] = int(r + 0.5)
            out[i + 1] = int(g + 0.5)
            out[i + 2] = int(b + 0.5)
            out[i + 3] = int(cont * 255 * inv + 0.5)
    return out, mask


def _box_h(src, size, r):
    dst = [0.0] * (size * size)
    w = 2 * r + 1
    for y in range(size):
        base = y * size
        acc = 0.0
        for x in range(-r, r + 1):
            if 0 <= x < size:
                acc += src[base + x]
        for x in range(size):
            dst[base + x] = acc / w
            out_x = x - r
            in_x = x + r + 1
            if out_x >= 0:
                acc -= src[base + out_x]
            if in_x < size:
                acc += src[base + in_x]
    return dst


def _box_v(src, size, r):
    dst = [0.0] * (size * size)
    w = 2 * r + 1
    for x in range(size):
        acc = 0.0
        for y in range(-r, r + 1):
            if 0 <= y < size:
                acc += src[y * size + x]
        for y in range(size):
            dst[y * size + x] = acc / w
            out_y = y - r
            in_y = y + r + 1
            if out_y >= 0:
                acc -= src[out_y * size + x]
            if in_y < size:
                acc += src[in_y * size + x]
    return dst


def apply_shadow(out, mask, size):
    r = max(1, round(size * 0.0123))
    blur = _box_h(_box_v(_box_h(_box_v(_box_h(_box_v(mask, size, r), size, r), size, r), size, r), size, r), size, r)
    dy = max(1, round(size * 0.0156))
    strength = 0.35
    for oy in range(size):
        sy = oy - dy
        if sy < 0:
            continue
        sbase = sy * size
        for ox in range(size):
            sa = blur[sbase + ox] * strength
            if sa <= 0.0:
                continue
            i = (oy * size + ox) * 4
            oa = out[i + 3] / 255.0
            na = oa + sa * (1.0 - oa)
            if na <= 0.0:
                continue
            for c in range(3):
                out[i + c] = int((out[i + c] * oa + SHADOW[c] * sa * (1.0 - oa)) / na + 0.5)
            out[i + 3] = int(na * 255.0 + 0.5)


def main():
    if shutil.which("iconutil") is None or shutil.which("sips") is None:
        raise SystemExit("make-icon.py needs macOS `sips` and `iconutil`")

    os.makedirs(ASSETS, exist_ok=True)
    work = tempfile.mkdtemp()
    try:
        base = os.path.join(work, "base.png")
        rgba, mask = render(BASE)
        apply_shadow(rgba, mask, BASE)
        write_png(base, BASE, BASE, rgba)

        iconset = os.path.join(work, "AppIcon.iconset")
        os.makedirs(iconset)
        sizes = [
            (16, "16x16"),
            (32, "16x16@2x"),
            (32, "32x32"),
            (64, "32x32@2x"),
            (128, "128x128"),
            (256, "128x128@2x"),
            (256, "256x256"),
            (512, "256x256@2x"),
            (512, "512x512"),
            (1024, "512x512@2x"),
        ]
        for px, name in sizes:
            subprocess.run(
                ["sips", "-z", str(px), str(px), base, "--out", os.path.join(iconset, f"icon_{name}.png")],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )

        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", ICNS], check=True)

        subprocess.run(
            ["sips", "-z", "512", "512", base, "--out", PNG],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

        print(f"Wrote {ICNS}")
        print(f"Wrote {PNG}")
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
