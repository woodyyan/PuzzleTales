#!/usr/bin/env python3
"""Generate App Store Connect "creative assets" (iOS 27 / iPadOS 27+).

Placements produced for each locale:
  universal-5244x2950.png  Universal 16:9 (usable as header AND search result), PNG only
  header-3840x1646.png     Product page header 21:9
  search-3840x2560.png     Search results 3:2 (max)
  search-1920x1280.png     Search results 3:2 (min)

Apple rules respected:
  - Opaque RGB, no alpha channel.
  - All key art + copy inside each placement's Art Safe Area.
  - Auxiliary art area only carries soft, blurred background illustration.
  - No prices, URLs, (c) symbols, other-platform marks, or award claims.

Usage:
  python3 generate_creative_assets.py                # all locales
  python3 generate_creative_assets.py --locale zh-Hans --debug-safe-area
"""
from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
IMAGES = ROOT.parent / "PuzzleTales" / "GameContent" / "Images"
OUT = ROOT / "assets" / "creative"

PINGFANG = Path(
    "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/"
    "86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc"
)
AVENIR = Path("/System/Library/Fonts/Avenir Next.ttc")
SFNS = Path("/System/Library/Fonts/SFNS.ttf")

CREAM = (255, 243, 226)
CREAM_LIGHT = (255, 251, 245)
ROSE = (255, 107, 143)
GOLD = (255, 177, 59)
DEEP = (43, 32, 40)
MUTED = (122, 105, 108)

# Cover illustrations: the three newest, most representative stories.
COVERS = [
    IMAGES / "moonpost" / "p01.webp",
    IMAGES / "summertrain" / "p01.webp",
    IMAGES / "glowcart" / "p01.webp",
]

LOCALES = {
    "zh-Hans": {
        "headline": "拼好一幅画，读完一个故事",
        "subline": "温柔绘本 · 治愈拼图",
        "brand": "Puzzle Tales · 拼图故事",
        "cjk": True,
    },
    "zh-Hant": {
        "headline": "拼好一幅畫，讀完一個故事",
        "subline": "溫柔繪本 · 療癒拼圖",
        "brand": "Puzzle Tales · 拼圖故事",
        "cjk": True,
    },
    "en-US": {
        "headline": "Piece the picture. Keep the story.",
        "subline": "A cozy jigsaw storybook",
        "brand": "Puzzle Tales",
        "cjk": False,
    },
}

# (filename, canvas, art safe area (x, y, w, h))
PLACEMENTS = [
    ("universal-5244x2950.png", (5244, 2950), (1921, 660, 1402, 962)),
    ("header-3840x1646.png", (3840, 1646), (1097, 493, 1646, 661)),
    ("search-3840x2560.png", (3840, 2560), (836, 765, 2168, 1030)),
    ("search-1920x1280.png", (1920, 1280), (418, 382, 1084, 515)),
]


def font(size: int, *, cjk: bool, heavy: bool = False):
    if cjk:
        if not PINGFANG.exists():
            raise SystemExit("PingFang.ttc not found")
        return ImageFont.truetype(str(PINGFANG), size, index=3 if heavy else 2)
    if heavy and AVENIR.exists():
        return ImageFont.truetype(str(AVENIR), size, index=5)  # Avenir Next Demi Bold
    return ImageFont.truetype(str(SFNS if SFNS.exists() else AVENIR), size)


def fit_font(draw: ImageDraw.ImageDraw, text: str, max_w: int, start: int, *, cjk: bool, heavy: bool):
    """Shrink a single-line string until it fits max_w."""
    size = start
    while size > 12:
        f = font(size, cjk=cjk, heavy=heavy)
        if draw.textbbox((0, 0), text, font=f)[2] <= max_w:
            return f
        size -= 2
    return font(12, cjk=cjk, heavy=heavy)


def rounded_card(im: Image.Image, radius: int) -> Image.Image:
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, im.width - 1, im.height - 1), radius, fill=255)
    out = Image.new("RGB", im.size, CREAM_LIGHT)
    out.paste(im, (0, 0), mask)
    return out


def cover(path: Path, size: tuple[int, int]) -> Image.Image:
    src = Image.open(path).convert("RGB")
    tw, th = size
    scale = max(tw / src.width, th / src.height)
    src = src.resize((round(src.width * scale), round(src.height * scale)), Image.LANCZOS)
    left = (src.width - tw) // 2
    top = (src.height - th) // 2
    return src.crop((left, top, left + tw, top + th))


def background(canvas: tuple[int, int]) -> Image.Image:
    """Opaque cream gradient + seamless blurred auxiliary art, with a clean centre."""
    w, h = canvas
    base = Image.new("RGB", canvas)
    d = ImageDraw.Draw(base)
    for y in range(h):
        t = y / max(h - 1, 1)
        d.line(
            [(0, y), (w, y)],
            fill=tuple(round(a + (b - a) * t) for a, b in zip(CREAM_LIGHT, CREAM)),
        )
    # Auxiliary Art Area: three covers fill the whole canvas as a soft collage,
    # so there are no hard rectangle edges after cropping.
    collage = Image.new("RGB", canvas)
    band = round(w / 3)
    for i, path in enumerate(COVERS):
        x0 = i * band
        x1 = w if i == 2 else (i + 1) * band
        collage.paste(cover(path, (x1 - x0, h)), (x0, 0))
    collage = collage.filter(ImageFilter.GaussianBlur(round(w / 55)))
    base = Image.blend(base, collage, 0.52)
    # Radial cream glow keeps the Art Safe Area calm and readable.
    mask = Image.new("L", canvas, 0)
    md = ImageDraw.Draw(mask)
    md.ellipse((-w * 0.02, -h * 0.35, w * 1.02, h * 1.35), fill=205)
    mask = mask.filter(ImageFilter.GaussianBlur(round(w / 28)))
    return Image.composite(Image.new("RGB", canvas, CREAM_LIGHT), base, mask)


def render(placement, locale: str, debug: bool = False) -> Path:
    name, canvas, safe = placement
    cfg = LOCALES[locale]
    cjk = cfg["cjk"]
    im = background(canvas)
    d = ImageDraw.Draw(im)
    sx, sy, sw, sh = safe

    # --- Text block (top of the safe area) -----------------------------------
    pad = round(sw * 0.06)
    brand_f = fit_font(d, cfg["brand"], sw - 2 * pad, round(sh * 0.060), cjk=cjk, heavy=True)
    head_f = fit_font(d, cfg["headline"], sw - 2 * pad, round(sh * 0.160), cjk=cjk, heavy=True)
    sub_f = fit_font(d, cfg["subline"], sw - 2 * pad, round(sh * 0.070), cjk=cjk, heavy=False)

    brand_h = d.textbbox((0, 0), cfg["brand"], font=brand_f)[3]
    head_h = d.textbbox((0, 0), cfg["headline"], font=head_f)[3]
    sub_h = d.textbbox((0, 0), cfg["subline"], font=sub_f)[3]
    gap = round(sh * 0.020)
    text_h = brand_h + gap + head_h + gap + sub_h
    ty = sy + round(sh * 0.025)

    cx = sx + sw // 2
    d.text((cx, ty + brand_h // 2), cfg["brand"], font=brand_f, fill=ROSE, anchor="mm")
    d.text((cx, ty + brand_h + gap + head_h // 2), cfg["headline"], font=head_f, fill=DEEP, anchor="mm")
    d.text((cx, ty + brand_h + gap + head_h + gap + sub_h // 2), cfg["subline"], font=sub_f, fill=MUTED, anchor="mm")

    # --- Three cover cards (bottom of the safe area) --------------------------
    cards_top = ty + text_h + round(sh * 0.045)
    cards_h_available = sy + sh - cards_top - round(sh * 0.025)
    spacing = round(sw * 0.040)
    ch_by_width = round((sw * 0.72 - 2 * spacing) / 3 * 3 / 2)  # 2:3 portrait cards
    ch = max(round(min(sh * 0.62, cards_h_available, ch_by_width)), 40)
    cw = round(ch * 2 / 3)
    total_w = 3 * cw + 2 * spacing
    if total_w > sw - 2 * pad:
        factor = (sw - 2 * pad) / total_w
        cw, ch, spacing = round(cw * factor), round(ch * factor), round(spacing * factor)
        total_w = 3 * cw + 2 * spacing
    start_x = sx + (sw - total_w) // 2

    for i, path in enumerate(COVERS):
        lift = round(sh * 0.045) if i == 1 else 0
        x = start_x + i * (cw + spacing)
        y = cards_top + round(sh * 0.03) - lift
        card = rounded_card(cover(path, (cw, ch)), round(cw * 0.075))
        # soft drop shadow
        shadow = Image.new("RGBA", (cw + 40, ch + 40), (0, 0, 0, 0))
        sd = ImageDraw.Draw(shadow)
        sd.rounded_rectangle((20, 24, cw + 20, ch + 24), round(cw * 0.075), fill=(91, 62, 63, 55))
        shadow = shadow.filter(ImageFilter.GaussianBlur(round(cw * 0.035)))
        im.paste(shadow, (x - 20, y - 20), shadow.getchannel("A"))
        im.paste(card, (x, y))
        d = ImageDraw.Draw(im)
        d.rounded_rectangle((x, y, x + cw, y + ch), round(cw * 0.075), outline=(255, 255, 255), width=max(2, round(cw * 0.012)))

    if debug:
        d.rectangle((sx, sy, sx + sw, sy + sh), outline=ROSE, width=6)

    out_dir = OUT / locale
    out_dir.mkdir(parents=True, exist_ok=True)
    out = out_dir / name
    im.convert("RGB").save(out, "PNG", optimize=True)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--locale", choices=list(LOCALES), help="only generate this locale")
    ap.add_argument("--debug-safe-area", action="store_true")
    args = ap.parse_args()
    locales = [args.locale] if args.locale else list(LOCALES)
    for loc in locales:
        for placement in PLACEMENTS:
            p = render(placement, loc, args.debug_safe_area)
            with Image.open(p) as im:
                print(f"{p.relative_to(ROOT)}  {im.size[0]}x{im.size[1]} {im.mode}  {p.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
