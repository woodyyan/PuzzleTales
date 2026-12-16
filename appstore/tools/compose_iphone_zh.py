#!/usr/bin/env python3
"""Compose real iPhone (Dynamic Island) captures into 1206x2622 App Store shots, zh-Hans.

Input : ~/Documents/项目/拼图故事/iPhone/中文/IMG_*.PNG  (1179x2556 real device captures)
Copy  : appstore/metadata/shot-list.json -> zh-Hans headline / subline
Output: AppStore-1206x2622/01-…png … 10-…png  (exact 1206 x 2622, RGB)

Design: warm cream gradient, "拼图故事" eyebrow pill, large PingFang SC Semibold
headline + Medium subline, rose rule, rounded inset of the untouched real capture
(uniform scale, white hairline, soft shadow). Chinese line breaks are balanced and
prefer punctuation so the copy reads like a designed store page.
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SRC = Path("/Users/yansongbai/Documents/项目/拼图故事/iPhone/中文")
OUT = SRC / "AppStore-1206x2622"
SHOTS = json.loads(
    Path("/Users/yansongbai/Projects/PuzzleTales/appstore/metadata/shot-list.json").read_text()
)["shots"]
COPY = {s["id"]: s["zh-Hans"] for s in SHOTS}

SIZE = (1206, 2622)
PINGFANG = "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc"
SFNS = "/System/Library/Fonts/SFNS.ttf"
CREAM_TOP = (255, 252, 246)
CREAM_BOTTOM = (255, 236, 216)
DEEP = (43, 32, 40)
MUTED = (126, 108, 110)
ROSE = (255, 92, 133)

# Real capture -> official zh-Hans storyboard slot, in the order ASC displays them.
SEQ = [
    ("IMG_4557", 1, "01-书库-温柔故事"),
    ("IMG_4558", 2, "02-故事路线-一路读到结局"),
    ("IMG_4555", 3, "03-拼图-拖动碎片"),
    ("IMG_4563", 4, "04-拼图-换个故事换个天空"),
    ("IMG_4562", 5, "05-拼图-不必赶时间"),
    ("IMG_4553", 6, "06-拼图-看一眼原图"),
    ("IMG_4559", 7, "07-完成-故事亮起来"),
    ("IMG_4561", 8, "08-完成-值得收藏"),
    ("IMG_4550", 9, "09-完成-读一页故事"),
    ("IMG_4548", 10, "10-阅读-读成故事"),
]


def cn(size: int, weight: str = "Semibold") -> ImageFont.FreeTypeFont:
    idx = {"Regular": 3, "Medium": 7, "Semibold": 11}[weight]
    return ImageFont.truetype(PINGFANG, max(8, round(size)), index=idx)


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


def chunks(s):
    """Word chunks for mixed copy, character chunks for pure Chinese."""
    return s.split(" ") if " " in s else list(s)


def greedy(d, s, f, max_w):
    parts = chunks(s)
    sep = " " if " " in s else ""
    lines, cur = [], ""
    for ch in parts:
        trial = (cur + sep + ch).strip() if sep else cur + ch
        if cur and d.textlength(trial, font=f) > max_w:
            lines.append(cur)
            cur = ch
        else:
            cur = trial
    if cur:
        lines.append(cur)
    return lines


PUNCT = "，、：；。！？·"


def balanced(d, s, f, max_w):
    """Greedy wrap, balanced into two lines with a punctuation-friendly split."""
    lines = greedy(d, s, f, max_w)
    if len(lines) != 2 or " " in s:
        return lines
    ideal = len(s) / 2
    best, best_score = None, 1e9
    for i in range(1, len(s)):
        a, b = s[:i], s[i:]
        if d.textlength(a, font=f) > max_w or d.textlength(b, font=f) > max_w:
            continue
        score = abs(i - ideal) - (1.2 if s[i - 1] in PUNCT else 0)
        if score < best_score:
            best, best_score = (a, b), score
    return list(best) if best else lines


def fit_copy(d, s, max_w, start, weight, allowance, line_h, max_lines=2):
    size = start
    while size > 40:
        f = cn(size, weight)
        lines = balanced(d, s, f, max_w)
        if len(lines) <= max_lines and len(lines) * line_h(size) <= allowance:
            return f, lines
        size -= 2
    return cn(40, weight), greedy(d, s, cn(40, weight), max_w)[:max_lines]


def eyebrow(d, cx, y):
    f = cn(32, "Semibold")
    s = "拼图故事"
    tw = d.textlength(s, font=f)
    pad = 26
    d.rounded_rectangle((cx - tw / 2 - pad, y, cx + tw / 2 + pad, y + 66), 33, fill=(255, 226, 234))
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
    return sz


def compose(stem: str, shot: int) -> Image.Image:
    w, h = SIZE
    canvas = gradient(SIZE).convert("RGBA")
    d = ImageDraw.Draw(canvas)
    band = round(h * .168)
    pad = round(w * .06)
    max_w = w - 2 * pad
    eyebrow_h, gap1, gap2 = 66, 28, 20
    allowance = band - 70

    head_f, lines = fit_copy(d, COPY[shot]["headline"], max_w, 96, "Semibold",
                             allowance - eyebrow_h - gap1 - gap2 - 50, lambda s: round(s * 1.22))
    sub_f, sub_lines = fit_copy(d, COPY[shot]["subline"], max_w, 38, "Medium",
                                allowance - eyebrow_h - gap1 - gap2 - round(head_f.size * 1.22) * len(lines),
                                lambda s: round(s * 1.35))
    lh, sh = round(head_f.size * 1.22), round(sub_f.size * 1.35)
    total = eyebrow_h + gap1 + lh * len(lines) + gap2 + sh * len(sub_lines)
    y = round((band - total) / 2)

    eyebrow(d, w // 2, y)
    y += eyebrow_h + gap1
    for ln in lines:
        d.text((w // 2, y + lh / 2), ln, font=head_f, fill=DEEP, anchor="mm")
        y += lh
    y += gap2
    for ln in sub_lines:
        d.text((w // 2, y + sh / 2), ln, font=sub_f, fill=MUTED, anchor="mm")
        y += sh

    d.rounded_rectangle((w // 2 - 44, band + 10, w // 2 + 44, band + 16), 3, fill=ROSE)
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
    f = cn(17, "Medium")
    for i, p in enumerate(paths):
        im = Image.open(p).convert("RGB")
        im.thumbnail((230, 560))
        x, y = pad + (i % cols) * cw, pad + (i // cols) * ch
        sheet.paste(im, (x + (230 - im.width) // 2, y))
        d.text((x + 8, y + 566), p.name[:34], font=f, fill=(90, 78, 80))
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
