#!/usr/bin/env python3
"""Compose the Chinese iPhone Duo design captures into App Store shots.

Input : ~/Documents/项目/拼图故事/iPhone Duo/中文/  (8x 1398x2034, 3x 2853x2007)
Copy  : appstore/metadata/shot-list.json -> zh-Hans headline / subline
Output: AppStore-中文/1398x2034/… (8), AppStore-中文/2853x2007/… (3), contact-sheet.jpg

Exact accepted App Store sizes, RGB PNG. Warm cream gradient + "拼图故事" eyebrow
pill + PingFang SC Semibold headline / Medium subline + rose rule + rounded inset
of the untouched capture (uniform scale, white hairline, soft shadow). Chinese
line breaks prefer punctuation and stay balanced.
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SRC = Path("/Users/yansongbai/Documents/项目/拼图故事/iPhone Duo/中文")
OUT = SRC / "AppStore-中文"
SHOTS = json.loads(
    Path("/Users/yansongbai/Projects/PuzzleTales/appstore/metadata/shot-list.json").read_text()
)["shots"]
COPY = {s["id"]: s["zh-Hans"] for s in SHOTS}

PINGFANG = "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc"
CREAM_TOP = (255, 252, 246)
CREAM_BOTTOM = (255, 236, 216)
DEEP = (43, 32, 40)
MUTED = (126, 108, 110)
ROSE = (255, 92, 133)

PORTRAIT = [
    ("20.55.10", 1, "01-书库-温柔故事"),
    ("20.54.56", 2, "02-深色书库-一路读到结局"),
    ("20.55.54", 3, "03-拼图-拖动碎片"),
    ("20.56.30", 6, "04-拼图-看一眼原图"),
    ("20.55.32", 4, "05-完成-换个故事换个天空"),
    ("20.56.03", 7, "06-完成-故事亮起来"),
    ("20.55.41", 8, "07-完成-值得收藏"),
    ("20.55.27", 10, "08-故事详情-读成故事"),
]
LANDSCAPE = [
    ("20.57.33", 1, "01-书库-温柔故事"),
    ("20.57.48", 6, "02-分栏拼图-看一眼原图"),
    ("20.58.11", 4, "03-分栏拼图-换个故事换个天空"),
]
SIZES = {"portrait": (1398, 2034), "landscape": (2853, 2007)}
PUNCT = "，、：；。！？·"


def source(stamp: str) -> Path:
    hits = list(SRC.glob(f"*{stamp}*.png"))
    assert len(hits) == 1, (stamp, hits)
    return hits[0]


def cn(size: int, weight: str = "Semibold") -> ImageFont.FreeTypeFont:
    idx = {"Regular": 3, "Medium": 7, "Semibold": 11}[weight]
    return ImageFont.truetype(PINGFANG, max(8, round(size)), index=idx)


def gradient(size):
    w, h = size
    im = Image.new("RGB", size)
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / max(h - 1, 1)
        d.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(CREAM_TOP, CREAM_BOTTOM)))
    return im


def greedy(d, s, f, max_w):
    words = s.split(" ") if " " in s else list(s)
    sep = " " if " " in s else ""
    lines, cur = [], ""
    for ch in words:
        trial = (cur + sep + ch).strip() if sep else cur + ch
        if cur and d.textlength(trial, font=f) > max_w:
            lines.append(cur)
            cur = ch
        else:
            cur = trial
    if cur:
        lines.append(cur)
    return lines


def balanced(d, s, f, max_w):
    lines = greedy(d, s, f, max_w)
    if len(lines) != 2 or " " in s:
        return lines
    ideal = len(s) / 2
    best, best_score = None, 1e9
    for i in range(1, len(s)):
        a, b = s[:i], s[i:]
        if d.textlength(a, font=f) > max_w or d.textlength(b, font=f) > max_w:
            continue
        score = abs(i - ideal) - (3.0 if s[i - 1] in PUNCT else 0)
        if score < best_score:
            best, best_score = (a, b), score
    return list(best) if best else lines


def fit_band(d, copy, max_w, start, band):
    """Jointly shrink headline + subline until the copy block fits its band."""
    eyebrow_h, gap1, gap2 = 66, 28, 20
    hsize = start
    while hsize > 40:
        hf = cn(hsize, "Semibold")
        hl = balanced(d, copy["headline"], hf, max_w)
        ssize = max(28, round(hsize * .38))
        sf = cn(ssize, "Medium")
        sl = greedy(d, copy["subline"], sf, max_w)[:2]
        lh, sh = round(hsize * 1.22), round(ssize * 1.35)
        total = eyebrow_h + gap1 + lh * len(hl) + gap2 + sh * len(sl)
        fits = all(d.textlength(x, font=hf) <= max_w for x in hl) and all(d.textlength(x, font=sf) <= max_w for x in sl)
        if fits and len(hl) <= 2 and len(sl) <= 2 and total <= band - 40:
            return hf, hl, sf, sl, lh, sh, total
        hsize -= 2
    hf, sf = cn(40, "Semibold"), cn(28, "Medium")
    return hf, greedy(d, copy["headline"], hf, max_w)[:2], sf, greedy(d, copy["subline"], sf, max_w)[:2], 49, 38, 0


def eyebrow(d, cx, y):
    f = cn(32, "Semibold")
    s = "拼图故事"
    tw = d.textlength(s, font=f)
    d.rounded_rectangle((cx - tw / 2 - 26, y, cx + tw / 2 + 26, y + 66), 33, fill=(255, 226, 234))
    d.text((cx, y + 33), s, font=f, fill=ROSE, anchor="mm")


def paste_inset(canvas, path: Path, box, radius):
    x, y, w, h = box
    src = Image.open(path).convert("RGB")
    k = min(w / src.width, h / src.height)
    sz = (round(src.width * k), round(src.height * k))
    im = src.resize(sz, Image.LANCZOS)
    ix, iy = round(x + (w - sz[0]) / 2), round(y + (h - sz[1]) / 2)
    mask = Image.new("L", sz, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sz[0] - 1, sz[1] - 1), radius, fill=255)
    shadow = Image.new("L", sz, 0)
    ImageDraw.Draw(shadow).rounded_rectangle((0, 0, sz[0] - 1, sz[1] - 1), radius, fill=130)
    sh = Image.new("RGBA", sz, (150, 116, 96, 0))
    sh.putalpha(shadow.filter(ImageFilter.GaussianBlur(radius * .85)))
    canvas.paste(sh, (ix, iy + round(radius * .5)), sh)
    canvas.paste(im, (ix, iy), mask)
    ImageDraw.Draw(canvas).rounded_rectangle((ix, iy, ix + sz[0] - 1, iy + sz[1] - 1),
                                            radius, outline=(255, 255, 255), width=max(3, round(radius * .16)))


def compose(size, path: Path, copy) -> Image.Image:
    w, h = size
    portrait = h > w
    canvas = gradient(size).convert("RGBA")
    d = ImageDraw.Draw(canvas)
    band = round(h * (.168 if portrait else .15))
    pad = round(w * .06 if portrait else .05)
    max_w = w - 2 * pad
    hf, hl, sf, sl, lh, sh, total = fit_band(d, copy, max_w, 112 if portrait else 134, band)
    y = round((band - total) / 2)
    eyebrow(d, w // 2, y)
    y += 66 + 28
    for ln in hl:
        d.text((w // 2, y + lh / 2), ln, font=hf, fill=DEEP, anchor="mm")
        y += lh
    y += 20
    for ln in sl:
        d.text((w // 2, y + sh / 2), ln, font=sf, fill=MUTED, anchor="mm")
        y += sh
    d.rounded_rectangle((w // 2 - 46, band + 10, w // 2 + 46, band + 16), 3, fill=ROSE)

    side = round(w * (.055 if portrait else .04))
    top = band + 44
    bottom = round(h * .03)
    paste_inset(canvas, path, (side, top, w - 2 * side, h - bottom - top), round(36 if portrait else 48))
    return canvas.convert("RGB")


def contact_sheet(paths):
    cw, ch, pad, cols = 300, 560, 24, 4
    rows = (len(paths) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + pad, rows * ch + pad), (250, 247, 242))
    d = ImageDraw.Draw(sheet)
    f = cn(18, "Medium")
    for i, p in enumerate(paths):
        im = Image.open(p).convert("RGB")
        im.thumbnail((280, 510))
        x, y = pad + (i % cols) * cw, pad + (i // cols) * ch
        sheet.paste(im, (x + (280 - im.width) // 2, y))
        d.text((x + 8, y + 518), p.name[:30], font=f, fill=(90, 78, 80))
    return sheet


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    made = []
    for orient, items in (("portrait", PORTRAIT), ("landscape", LANDSCAPE)):
        size = SIZES[orient]
        folder = OUT / f"{size[0]}x{size[1]}"
        folder.mkdir(parents=True, exist_ok=True)
        for stamp, shot, name in items:
            out = folder / f"{name}.png"
            compose(size, source(stamp), COPY[shot]).save(out, "PNG", optimize=True)
            made.append(out)
            print(out.relative_to(OUT))
    contact_sheet(made).save(OUT / "contact-sheet.jpg", "JPEG", quality=90)
    print(f"Generated {len(made)} shots + contact sheet")


if __name__ == "__main__":
    main()
