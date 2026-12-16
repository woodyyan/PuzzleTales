#!/usr/bin/env python3
"""Compose real iPhone (Dynamic Island) EN captures into 1206x2622 App Store shots.

Input : ~/Documents/项目/拼图故事/iPhone/英文/IMG_*.PNG  (1179x2556 real device captures)
Copy  : appstore/metadata/shot-list.json -> en-US headline / subline
Output: AppStore-1206x2622/01-…png … 10-…png  (exact 1206 x 2622, RGB)

Same visual language as the zh-Hans iPhone set: warm cream gradient, "PUZZLE TALES"
eyebrow pill, SF bold headline + medium subline, rose rule, rounded inset of the
untouched real capture (uniform scale, white hairline, soft shadow).
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SRC = Path("/Users/yansongbai/Documents/项目/拼图故事/iPhone/英文")
OUT = SRC / "AppStore-1206x2622"
SHOTS = json.loads(
    Path("/Users/yansongbai/Projects/PuzzleTales/appstore/metadata/shot-list.json").read_text()
)["shots"]
COPY = {s["id"]: s["en-US"] for s in SHOTS}

SIZE = (1206, 2622)
SFNS = "/System/Library/Fonts/SFNS.ttf"
CREAM_TOP = (255, 252, 246)
CREAM_BOTTOM = (255, 236, 216)
DEEP = (43, 32, 40)
MUTED = (126, 108, 110)
ROSE = (255, 92, 133)

# Real capture -> official en-US storyboard slot, in ASC display order.
SEQ = [
    ("IMG_4567", 1, "01-library-cozy-stories"),
    ("IMG_4569", 2, "02-story-path-puzzle-your-way"),
    ("IMG_4571", 3, "03-puzzle-swap-the-pieces"),
    ("IMG_4574", 4, "04-puzzle-a-new-palette"),
    ("IMG_4575", 5, "05-story-detail-no-rush"),
    ("IMG_4576", 6, "06-puzzle-gentle-hint"),
    ("IMG_4573", 7, "07-complete-picture-comes-alive"),
    ("IMG_4570", 8, "08-complete-worth-keeping"),
    ("IMG_4578", 9, "09-complete-finish-a-page-read-a-page"),
    ("IMG_4568", 10, "10-reader-turn-pictures-into-story"),
]


def sf(size: int, weight: str = "Bold") -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(SFNS, max(8, round(size)))
    f.set_variation_by_name(weight)
    return f


def gradient(size):
    w, h = size
    im = Image.new("RGB", size)
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / max(h - 1, 1)
        d.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(CREAM_TOP, CREAM_BOTTOM)))
    return im


def wrap(d, s, f, max_w):
    lines, cur = [], ""
    for word in s.split(" "):
        trial = (cur + " " + word).strip()
        if cur and d.textlength(trial, font=f) > max_w:
            lines.append(cur)
            cur = word
        else:
            cur = trial
    if cur:
        lines.append(cur)
    return lines


def fit_band(d, copy, max_w, start, band):
    eyebrow_h, gap1, gap2 = 66, 28, 20
    hsize = start
    while hsize > 28:
        hf = sf(hsize, "Bold")
        hl = wrap(d, copy["headline"], hf, max_w)
        ssize = max(24, round(hsize * .40))
        sfn = sf(ssize, "Medium")
        sl = wrap(d, copy["subline"], sfn, max_w)[:2]
        lh, sh = round(hsize * 1.16), round(ssize * 1.34)
        total = eyebrow_h + gap1 + lh * len(hl) + gap2 + sh * len(sl)
        if len(hl) <= 2 and len(sl) <= 2 and total <= band - 40:
            return hf, hl, sfn, sl, lh, sh, total
        hsize -= 2
    hf, sfn = sf(28, "Bold"), sf(24, "Medium")
    return hf, wrap(d, copy["headline"], hf, max_w)[:2], sfn, wrap(d, copy["subline"], sfn, max_w)[:2], 33, 32, 0


def eyebrow(d, cx, y):
    f = sf(30, "Bold")
    s = "PUZZLE TALES"
    tw = d.textlength(s, font=f)
    d.rounded_rectangle((cx - tw / 2 - 26, y, cx + tw / 2 + 26, y + 66), 33, fill=(255, 226, 234))
    d.text((cx, y + 33), s, font=f, fill=ROSE, anchor="mm")


def paste_inset(canvas, path: Path, box, radius=40):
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
                                            radius, outline=(255, 255, 255), width=6)


def compose(stem: str, shot: int) -> Image.Image:
    w, h = SIZE
    canvas = gradient(SIZE).convert("RGBA")
    d = ImageDraw.Draw(canvas)
    band = round(h * .168)
    pad = round(w * .06)
    max_w = w - 2 * pad
    hf, hl, sfn, sl, lh, sh, total = fit_band(d, COPY[shot], max_w, 96, band)
    y = round((band - total) / 2)
    eyebrow(d, w // 2, y)
    y += 66 + 28
    for ln in hl:
        d.text((w // 2, y + lh / 2), ln, font=hf, fill=DEEP, anchor="mm")
        y += lh
    y += 20
    for ln in sl:
        d.text((w // 2, y + sh / 2), ln, font=sfn, fill=MUTED, anchor="mm")
        y += sh
    d.rounded_rectangle((w // 2 - 46, band + 10, w // 2 + 46, band + 16), 3, fill=ROSE)
    side = round(w * .042)
    top = band + 44
    bottom = round(h * .028)
    paste_inset(canvas, SRC / f"{stem}.PNG", (side, top, w - 2 * side, h - bottom - top))
    return canvas.convert("RGB")


def contact_sheet(paths):
    cw, ch, pad, cols = 260, 600, 24, 5
    rows = (len(paths) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + pad, rows * ch + pad), (250, 247, 242))
    d = ImageDraw.Draw(sheet)
    f = sf(14, "Medium")
    for i, p in enumerate(paths):
        im = Image.open(p).convert("RGB")
        im.thumbnail((230, 560))
        x, y = pad + (i % cols) * cw, pad + (i // cols) * ch
        sheet.paste(im, (x + (230 - im.width) // 2, y))
        label = p.name[:2] + "  " + COPY[SEQ[i][1]]["headline"][:26]
        d.text((x + 8, y + 566), label, font=f, fill=(90, 78, 80))
    return sheet


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    made = []
    for stem, shot, name in SEQ:
        out = OUT / f"{name}.png"
        compose(stem, shot).save(out, "PNG", optimize=True)
        made.append(out)
        print(out.relative_to(OUT))
    contact_sheet(made).save(OUT / "contact-sheet.jpg", "JPEG", quality=90)
    print(f"Generated {len(made)} shots + contact sheet")


if __name__ == "__main__":
    main()
