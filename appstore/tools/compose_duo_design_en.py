#!/usr/bin/env python3
"""Turn the 10 iPhone Duo design captures into App Store ready EN screenshots.

Input : ~/Documents/项目/拼图故事/iPhone Duo/英文/*.png
        (6 portrait 1398x2034, 4 landscape 2853x2007, no marketing copy)
Copy  : appstore/metadata/shot-list.json -> en-US headline / subline (no invented claims)
Output: AppStore-EN/<WxH>/…png, plus app-preview poster frames at 886x1920 / 1920x886.

Every image is composed at an exact App Store accepted pixel size:
  App screenshots : 2034x1398, 1398x2034, 2853x2007, 2007x2853
  App preview     : 1920x886, 886x1920 (poster frames for the video preview)
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SRC = Path("/Users/yansongbai/Documents/项目/拼图故事/iPhone Duo/英文")
OUT = SRC / "AppStore-EN"
SHOTS = json.loads(
    Path("/Users/yansongbai/Projects/PuzzleTales/appstore/metadata/shot-list.json").read_text()
)["shots"]
COPY = {s["id"]: s["en-US"] for s in SHOTS}

SFNS = "/System/Library/Fonts/SFNS.ttf"
CREAM_TOP = (255, 252, 246)
CREAM_BOTTOM = (255, 237, 218)
DEEP = (43, 32, 40)
MUTED = (126, 108, 110)
ROSE = (255, 92, 133)
LINE = (238, 228, 218)

PORTRAIT = [
    ("16.13.17", 1, "01-story-detail-cozy-stories"),
    ("16.15.25", 3, "02-puzzle-swap-the-pieces"),
    ("16.13.24", 4, "03-puzzle-a-new-story-a-new-palette"),
    ("16.13.32", 5, "04-puzzle-no-rush"),
    ("16.13.06", 7, "05-complete-picture-comes-alive"),
    ("16.13.02", 9, "06-complete-finish-a-page-read-a-page"),
]
LANDSCAPE = [
    ("16.08.07", 1, "01-library-cozy-stories"),
    ("16.08.21", 6, "02-puzzle-gentle-hint"),
    ("16.10.25", 7, "03-complete-picture-comes-alive"),
    ("16.10.19", 8, "04-complete-worth-keeping"),
]
SIZES = {
    "portrait": [(1398, 2034), (2007, 2853)],
    "landscape": [(2853, 2007), (2034, 1398)],
}


def source(stamp: str) -> Path:
    hits = list(SRC.glob(f"*{stamp}*.png"))
    assert len(hits) == 1, (stamp, hits)
    return hits[0]


def sf(size: int, weight: str = "Regular") -> ImageFont.FreeTypeFont:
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


def fit_headline(d, headline, max_w, start, max_lines=2):
    size = start
    while size > 16:
        f = sf(size, "Bold")
        lines = wrap(d, headline, f, max_w)
        if len(lines) <= max_lines:
            return f, lines
        size -= 2
    return sf(16, "Bold"), wrap(d, headline, sf(16, "Bold"), max_w)


def eyebrow(d, cx, y, scale):
    """Small tracked brand line above the headline."""
    f = sf(30 * scale, "Bold")
    s = "PUZZLE TALES"
    pad = 18 * scale
    tw = d.textlength(s, font=f)
    box = (cx - tw / 2 - pad, y, cx + tw / 2 + pad, y + 62 * scale)
    d.rounded_rectangle(box, 31 * scale, fill=(255, 226, 234))
    d.text((cx, y + 31 * scale), s, font=f, fill=ROSE, anchor="mm")


def paste_inset(canvas, shot_png: Path, box, radius):
    """Scale uniformly, round the corners, drop a soft shadow, paste into box."""
    x, y, w, h = box
    src = Image.open(shot_png).convert("RGB")
    k = min(w / src.width, h / src.height)
    sz = (round(src.width * k), round(src.height * k))
    im = src.resize(sz, Image.LANCZOS)
    # centre inside the allotted box
    ix, iy = round(x + (w - sz[0]) / 2), round(y + (h - sz[1]) / 2)
    mask = Image.new("L", sz, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sz[0] - 1, sz[1] - 1), radius, fill=255)
    shadow = Image.new("L", sz, 0)
    ImageDraw.Draw(shadow).rounded_rectangle((0, 0, sz[0] - 1, sz[1] - 1), radius, fill=135)
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius * .9))
    sh = Image.new("RGBA", sz, (150, 116, 96, 0))
    sh.putalpha(shadow)
    canvas.paste(sh, (ix, iy + round(radius * .55)), sh)
    canvas.paste(im, (ix, iy), mask)
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle((ix, iy, ix + sz[0] - 1, iy + sz[1] - 1), radius, outline=(255, 255, 255), width=max(2, round(radius * .18)))
    return (ix, iy, sz)


def compose(size, shot_png: Path, copy) -> Image.Image:
    w, h = size
    portrait = h > w
    scale = min(w, h) / 1398 if portrait else h / 2007
    scale = max(.62, min(1.55, scale))
    canvas = gradient(size).convert("RGBA")
    d = ImageDraw.Draw(canvas)

    band = round(h * (.165 if portrait else .15))
    pad = round(w * .06)
    max_w = w - 2 * pad
    eyebrow_h = round(62 * scale)
    gap1, gap2 = round(26 * scale), round(20 * scale)
    allowance = band - round(40 * scale)
    head_size, sub_size = round(90 * scale), round(38 * scale)
    while True:
        head_f = sf(head_size, "Bold")
        lines = wrap(d, copy["headline"], head_f, max_w)
        sub_f = sf(sub_size, "Medium")
        sub_lines = wrap(d, copy["subline"], sub_f, max_w)[:2]
        lh = round(head_f.size * 1.12)
        sh = round(sub_f.size * 1.28)
        total = eyebrow_h + gap1 + lh * len(lines) + gap2 + sh * len(sub_lines)
        if (total <= allowance and len(lines) <= 2) or head_size <= 18:
            break
        head_size -= 2
        sub_size = max(16, round(head_size * .42))
    y = round((band - total) / 2)

    eyebrow(d, w // 2, y, scale)
    y += eyebrow_h + gap1
    for ln in lines:
        d.text((w // 2, y + lh / 2), ln, font=head_f, fill=DEEP, anchor="mm")
        y += lh
    y += gap2
    for ln in sub_lines[:2]:
        d.text((w // 2, y + sh / 2), ln, font=sub_f, fill=MUTED, anchor="mm")
        y += sh

    # thin rose rule separates copy band from the capture
    rw = round(88 * scale)
    d.rounded_rectangle((w // 2 - rw, band + round(8 * scale), w // 2 + rw, band + round(13 * scale)),
                        round(3 * scale), fill=ROSE)

    side = round(w * (.055 if portrait else .04))
    top = band + round(34 * scale)
    bottom = round(h * .035)
    box = (side, top, w - 2 * side, h - bottom - top)
    paste_inset(canvas, shot_png, box, round(34 * scale))
    return canvas.convert("RGB")


def poster_portrait(size=(886, 1920), shot_png=None):
    """App preview poster frame, 886 x 1920."""
    w, h = size
    canvas = gradient(size).convert("RGBA")
    d = ImageDraw.Draw(canvas)
    s = h / 2034
    eyebrow(d, w // 2, round(70 * s), .72)
    head = "Piece a picture.\nRead a story. Repeat."
    f = sf(round(70 * s), "Bold")
    y = round(170 * s)
    for ln in head.split("\n"):
        d.text((w // 2, y), ln, font=f, fill=DEEP, anchor="ma")
        y += round(f.size * 1.15)
    sub = sf(round(30 * s), "Medium")
    d.text((w // 2, y + round(18 * s)), "A cozy jigsaw storybook", font=sub, fill=MUTED, anchor="ma")
    band = y + round(80 * s)

    side, top, bottom = round(w * .045), band, round(h * .16)
    box = (side, top, w - 2 * side, h - bottom - top)
    ix, iy, sz = paste_inset(canvas, shot_png, box, round(24 * s))
    d = ImageDraw.Draw(canvas)
    fy = iy + sz[1] + round(74 * s)
    d.text((w // 2, fy), "PUZZLE TALES: COZY JIGSAW", font=sf(round(30 * s), "Bold"), fill=DEEP, anchor="mm")
    d.text((w // 2, fy + round(48 * s)), "Offline · No ads · No sign-in", font=sf(round(24 * s), "Medium"), fill=MUTED, anchor="mm")
    return canvas.convert("RGB")


def poster_landscape(size=(1920, 886), shot_png=None):
    """App preview poster frame, 1920 x 886 (left copy / right capture)."""
    w, h = size
    canvas = gradient(size).convert("RGBA")
    d = ImageDraw.Draw(canvas)
    s = h / 886
    lx, tw = round(96 * s), round(700 * s)
    eyebrow(d, lx + round(110 * s), round(180 * s), .8)
    f, lines = fit_headline(d, "Swap the pieces, restore the art", tw, round(78 * s))
    y = round(290 * s)
    for ln in lines:
        d.text((lx, y), ln, font=f, fill=DEEP, anchor="la")
        y += round(f.size * 1.14)
    sub = sf(round(32 * s), "Medium")
    for ln in wrap(d, "Auto-saved. Pick up right where you left off", sub, tw)[:2]:
        d.text((lx, y + round(20 * s)), ln, font=sub, fill=MUTED, anchor="la")
        y += round(sub.size * 1.35)
    d.rounded_rectangle((lx, y + round(60 * s), lx + round(96 * s), y + round(68 * s)), 4, fill=ROSE)
    d.text((lx, h - round(90 * s)), "PUZZLE TALES: COZY JIGSAW", font=sf(round(27 * s), "Bold"), fill=DEEP, anchor="la")
    d.text((lx, h - round(52 * s)), "Offline · No ads · No sign-in", font=sf(round(23 * s), "Medium"), fill=MUTED, anchor="la")

    box = (round(880 * s), round(66 * s), w - round(60 * s) - round(880 * s), h - round(132 * s))
    paste_inset(canvas, shot_png, box, round(26 * s))
    return canvas.convert("RGB")


def contact_sheet(paths):
    thumbs = []
    for p in paths:
        im = Image.open(p).convert("RGB")
        im.thumbnail((280, 400))
        thumbs.append((p.name, im))
    cw, ch, pad = 300, 440, 24
    cols = 5
    rows = (len(thumbs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + pad, rows * ch + pad), (250, 247, 242))
    d = ImageDraw.Draw(sheet)
    f = sf(15, "Medium")
    for i, (name, im) in enumerate(thumbs):
        c, r = i % cols, i // cols
        x, y = pad + c * cw, pad + r * ch
        sheet.paste(im, (x + (cw - 20 - im.width) // 2, y))
        d.text((x + 10, y + 405), name[:38], font=f, fill=MUTED)
    return sheet


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    made = []
    for orient, sizes in SIZES.items():
        items = PORTRAIT if orient == "portrait" else LANDSCAPE
        for size in sizes:
            folder = OUT / f"{size[0]}x{size[1]}"
            folder.mkdir(parents=True, exist_ok=True)
            for stamp, shot, name in items:
                im = compose(size, source(stamp), COPY[shot])
                out = folder / f"{name}.png"
                im.save(out, "PNG", optimize=True)
                made.append(out)
                print(out.relative_to(OUT))

    preview = OUT / "app-preview-poster"
    preview.mkdir(parents=True, exist_ok=True)
    p1 = preview / "886x1920-poster-frame.png"
    poster_portrait(shot_png=source("16.15.25")).save(p1, "PNG", optimize=True)
    p2 = preview / "1920x886-poster-frame.png"
    poster_landscape(shot_png=source("16.08.21")).save(p2, "PNG", optimize=True)
    made += [p1, p2]
    print(p1.relative_to(OUT), p2.relative_to(OUT), sep="\n")

    native = sorted((OUT / "1398x2034").glob("*.png")) + sorted((OUT / "2853x2007").glob("*.png"))
    contact_sheet(native).save(OUT / "contact-sheet.jpg", "JPEG", quality=88)
    print(f"Generated {len(made)} images + contact sheet")


if __name__ == "__main__":
    main()
