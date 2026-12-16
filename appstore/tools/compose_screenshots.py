#!/usr/bin/env python3
"""Compose an App Store screenshot from a REAL simulator/device screenshot.

Apple (Review Guidelines 2.3.3/2.3.4) requires screenshots to show the actual
app UI. This script only frames a real capture and adds a short localized
headline; it never fabricates UI.

1) Capture a real screen (example with the iPhone 18 Pro simulator):
     xcrun simctl boot 39326A4C-49D9-42B6-AC19-EA2625602A01
     xcrun simctl install booted <path-to-PuzzleTales.app>
     xcrun simctl launch booted com.woodystudio.PuzzleTales
     xcrun simctl io booted screenshot appstore/assets/screenshots/raw/01.png

2) Compose to an exact App Store Connect size:
     python3 tools/compose_screenshots.py \
       --input assets/screenshots/raw/01.png --shot 1 --locale zh-Hans \
       --size 1206x2622

Use --size 2064x2752 for the mandatory iPad 13-inch set,
     2007x2853 for the optional iPhone Duo inner display, etc.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
SHOTS = json.loads((ROOT / "metadata" / "shot-list.json").read_text())["shots"]
PINGFANG = Path(
    "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/"
    "86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc"
)
SFNS = Path("/System/Library/Fonts/SFNS.ttf")

CREAM = (255, 243, 226)
CREAM_LIGHT = (255, 251, 245)
ROSE = (255, 107, 143)
DEEP = (43, 32, 40)
MUTED = (122, 105, 108)


def font(size: int, cjk: bool, heavy: bool):
    if cjk:
        return ImageFont.truetype(str(PINGFANG), size, index=3 if heavy else 2)
    return ImageFont.truetype(str(SFNS), size)


def fit(draw, text, max_w, start, cjk, heavy):
    s = start
    while s > 12:
        f = font(s, cjk, heavy)
        if draw.textbbox((0, 0), text, font=f)[2] <= max_w:
            return f
        s -= 2
    return font(12, cjk, heavy)


def compose(input_path: Path, shot_id: int, locale: str, size: tuple[int, int]) -> Path:
    shot = next(s for s in SHOTS if s["id"] == shot_id)
    copy = shot[locale]
    cjk = locale != "en-US"
    w, h = size

    im = Image.new("RGB", size, CREAM_LIGHT)
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / max(h - 1, 1)
        d.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(CREAM_LIGHT, CREAM)))

    pad = round(w * 0.075)
    head = fit(d, copy["headline"], w - 2 * pad, round(w * 0.072), cjk, True)
    sub = fit(d, copy["subline"], w - 2 * pad, round(w * 0.036), cjk, False)
    head_h = d.textbbox((0, 0), copy["headline"], font=head)[3]
    sub_h = d.textbbox((0, 0), copy["subline"], font=sub)[3]
    top = round(h * 0.055)
    d.text((w // 2, top + head_h // 2), copy["headline"], font=head, fill=DEEP, anchor="mm")
    d.text((w // 2, top + head_h + round(h * 0.012) + sub_h // 2), copy["subline"], font=sub, fill=MUTED, anchor="mm")

    text_bottom = top + head_h + round(h * 0.012) + sub_h
    frame_top = text_bottom + round(h * 0.035)
    frame_bottom = h - round(h * 0.055)
    frame_h = frame_bottom - frame_top

    src = Image.open(input_path).convert("RGB")
    # Fit the real capture inside the frame, preserving its aspect ratio.
    max_w = w - 2 * pad
    scale = min(max_w / src.width, frame_h / src.height)
    tw, th = round(src.width * scale), round(src.height * scale)
    shot_img = src.resize((tw, th), Image.LANCZOS)
    radius = round(tw * 0.055)
    mask = Image.new("L", (tw, th), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, tw - 1, th - 1), radius, fill=255)
    x = (w - tw) // 2
    y = frame_top + (frame_h - th) // 2

    shadow = Image.new("RGBA", (tw + 60, th + 60), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((30, 36, tw + 30, th + 36), radius, fill=(91, 62, 63, 60))
    shadow = shadow.filter(ImageFilter.GaussianBlur(round(tw * 0.03)))
    im.paste(shadow, (x - 30, y - 30), shadow.getchannel("A"))
    im.paste(shot_img, (x, y), mask)
    d.rounded_rectangle((x, y, x + tw, y + th), radius, outline=(255, 255, 255), width=max(3, round(w * 0.004)))

    # Small brand dot under the frame.
    r = round(w * 0.006)
    d.ellipse((w // 2 - r, frame_bottom + r, w // 2 + r, frame_bottom + 3 * r), fill=ROSE)

    out = ROOT / "assets" / "screenshots" / locale / f"{shot_id:02d}-{size[0]}x{size[1]}.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    im.convert("RGB").save(out, "PNG", optimize=True)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", required=True, type=Path)
    ap.add_argument("--shot", required=True, type=int, choices=range(1, 9))
    ap.add_argument("--locale", default="zh-Hans", choices=["zh-Hans", "zh-Hant", "en-US"])
    ap.add_argument("--size", default="1206x2622")
    args = ap.parse_args()
    w, h = (int(v) for v in args.size.lower().split("x"))
    p = compose(args.input, args.shot, args.locale, (w, h))
    print(p.relative_to(ROOT))


if __name__ == "__main__":
    main()
