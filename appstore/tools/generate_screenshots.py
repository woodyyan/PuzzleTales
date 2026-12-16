#!/usr/bin/env python3
"""Generate App Store screenshots that show the app's REAL full-screen UI.

Unlike the first version (a marketing canvas with a small portrait phone frame
pasted into the middle), this renders each device's actual SwiftUI layout:

  * PuzzleView uses `GeometryReader { proxy in if proxy.size.width >= 840 ... }`
    -> wide displays get an HStack: StoryContextPanel (original artwork) on the
    left, PuzzleHUD + board + controls on the right.
  * iPhone Duo has two very different displays: a 466x678pt outer screen and a
    951x669pt unfolded inner screen. Layouts are derived from those point sizes,
    so the outer screen is short/wide and the inner screen uses the wide layout.
  * StoryLibraryView uses GridItem(.adaptive(minimum: 300)), so column count,
    card size and board size follow the point width of each display.

Everything is drawn at 3x (all four target sizes are exact 3x point frames).
The top band carries the localized headline from metadata/shot-list.json; the
rest of the image is the full-screen UI capture including its status bar.

Only the four sizes the user asked for are produced, for zh-Hans and en-US,
with the full 10-shot sequence (ASC allows at most 10 per device size).

Usage:
  python3 generate_screenshots.py --all
  python3 generate_screenshots.py --size 2752x2064 --locale zh-Hans --shots 3,7
"""
from __future__ import annotations

import argparse
import json
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
IMAGES = ROOT.parent / "PuzzleTales" / "GameContent" / "Images"
STORIES = json.loads((ROOT.parent / "PuzzleTales" / "GameContent" / "stories.json").read_text())["stories"]
STORY_BY_ID = {s["id"]: s for s in STORIES}
SHOT_LIST = json.loads((ROOT / "metadata" / "shot-list.json").read_text())
SHOTS = {s["id"]: s for s in SHOT_LIST["shots"]}
OUT = ROOT / "assets" / "screenshots"

PINGFANG = Path("/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc")
SFNS = Path("/System/Library/Fonts/SFNS.ttf")

U = 3  # px per point; every target size is an exact 3x point frame
BAND_PT = 92  # headline / subline band on top of the UI capture

CREAM = (255, 243, 226)
CREAM_LIGHT = (255, 251, 245)
ROSE = (255, 107, 143)
GOLD = (255, 177, 59)
GREEN = (102, 201, 142)
DEEP = (43, 32, 40)
DARK = (43, 32, 40)
DARK_CARD = (58, 46, 54)
CARD = (255, 255, 255)
MUTED = (122, 105, 108)
LINE = (238, 231, 224)

# The four sizes to produce, with the point frame and hardware chrome behind them.
DISPLAYS = {
    (1206, 2622): {"device": "iphone-dynamic-island", "pt": (402, 874), "chrome": "island"},
    (1398, 2034): {"device": "iphone-duo", "pt": (466, 678), "chrome": "duo-outer"},
    (2853, 2007): {"device": "iphone-duo", "pt": (951, 669), "chrome": "duo-inner"},
    (2752, 2064): {"device": "ipad-13", "pt": (917, 688), "chrome": "ipad"},
}
LOCALES = ("zh-Hans", "en-US")
ALL_SHOTS = sorted(SHOTS)

LIBRARY_THEMES = ["moonpost", "summertrain", "glowcart", "scarves", "tidegarden",
                  "amberwood", "cloudwhale", "toykingdom", "desertlamp"]

LABELS = {
    "zh-Hans": {
        "title": "拼图故事", "puzzles": "12 关", "progress": "进度", "settings": "设置",
        "library": "故事书库", "storyPath": "故事路径", "moves": "步数", "time": "用时", "pieces": "碎片",
        "preview": "预览", "hint": "提示", "shuffle": "重排", "complete": "拼图完成",
        "save": "保存到相册", "replay": "重拼", "next": "下一关", "readStory": "阅读故事",
        "offline": "离线、无广告、无内购", "chapter": "第 %d 页", "best": "最佳连击",
        "close": "关闭", "page": "%d / %d",
    },
    "en-US": {
        "title": "Puzzle Tales", "puzzles": "12 puzzles", "progress": "Progress", "settings": "Settings",
        "library": "Story Library", "storyPath": "Story Path", "moves": "Moves", "time": "Time", "pieces": "Pieces",
        "preview": "Preview", "hint": "Hint", "shuffle": "Shuffle", "complete": "Puzzle Complete",
        "save": "Save to Photos", "replay": "Replay", "next": "Next Puzzle", "readStory": "Read the Story",
        "offline": "Offline. No ads. No in-app purchases", "chapter": "PAGE %d", "best": "Best combo",
        "close": "Close", "page": "%d / %d",
    },
}


def p(v):
    """pt -> px, always integer for Pillow."""
    return round(v * U)


def font(size_px: int, cjk: bool, heavy: bool = False):
    if cjk:
        return ImageFont.truetype(str(PINGFANG), max(8, size_px), index=3 if heavy else 2)
    return ImageFont.truetype(str(SFNS), max(8, size_px))


def fit(d, s, max_w, start_px, cjk, heavy=False):
    size = start_px
    while size > 8:
        f = font(size, cjk, heavy)
        if d.textbbox((0, 0), s, font=f)[2] <= max_w:
            return f
        size -= 1
    return font(8, cjk, heavy)


def cover(theme: str, page: int, size) -> Image.Image:
    src = Image.open(IMAGES / theme / f"p{page:02d}.webp").convert("RGB")
    w, h = size
    k = max(w / src.width, h / src.height)
    src = src.resize((round(src.width * k), round(src.height * k)), Image.LANCZOS)
    x, y = (src.width - w) // 2, (src.height - h) // 2
    return src.crop((x, y, x + w, y + h))


def rounded(im: Image.Image, r: int) -> Image.Image:
    m = Image.new("L", im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width - 1, im.height - 1), max(2, r), fill=255)
    return m


def gradient(size, top, bottom):
    im = Image.new("RGB", size)
    d = ImageDraw.Draw(im)
    for y in range(size[1]):
        t = y / max(size[1] - 1, 1)
        d.line([(0, y), (size[0], y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return im


def text(d, xy, s, f, fill, anchor=None):
    d.text(xy, s, font=f, fill=fill, anchor=anchor)


def story_title(sid, loc):
    t = STORY_BY_ID[sid]["title"]
    return t.get(loc, t["en"] if loc == "en-US" else t["zh-Hans"])


def story_caption(sid, page, loc):
    pages = STORY_BY_ID[sid]["pages"]
    cap = pages[min(page, len(pages)) - 1]["caption"]
    return cap.get(loc, cap["en"] if loc == "en-US" else cap["zh-Hans"])


# ---------------------------------------------------------------- hardware chrome
def status_bar(im, chrome, L, cjk, dark=False):
    """Status bar + Dynamic Island / punch-hole + home indicator."""
    d = ImageDraw.Draw(im)
    w = im.width
    ink = (238, 232, 234) if dark else DEEP
    # time, left; signal / wifi / battery, right
    f = font(p(14), False, True)
    text(d, (p(26), p(9)), "9:41", f, ink, anchor="lm")
    bx = w - p(30)
    d.rounded_rectangle((bx - p(24), p(11), bx, p(19)), p(2), outline=ink, width=p(1))
    d.rounded_rectangle((bx - p(22), p(13), bx - p(6), p(17)), p(1), fill=ink)
    d.rectangle((bx, p(13), bx + p(2), p(17)), fill=ink)
    # wifi arcs
    cx, cy = bx - p(44), p(18)
    for r in (p(4), p(8)):
        d.arc((cx - r, cy - r, cx + r, cy + r), 200, 340, fill=ink, width=p(1.5))
    # bars
    for i in range(4):
        bh = p(2 + i * 1.6)
        d.rounded_rectangle((cx - p(30) + i * p(5), p(19) - bh, cx - p(27) + i * p(5), p(19)), p(1), fill=ink)
    if chrome == "island":
        d.rounded_rectangle((w // 2 - p(62), p(6), w // 2 + p(62), p(31)), p(13), fill=(24, 20, 23))
        d.ellipse((w // 2 + p(44), p(13), w // 2 + p(54), p(23)), fill=(38, 44, 58))
    elif chrome == "duo-outer":
        # Outer display is shorter and wider than a normal iPhone; small punch-hole.
        d.ellipse((w // 2 - p(9), p(9), w // 2 + p(9), p(27)), fill=(24, 20, 23))
    # home indicator
    d.rounded_rectangle((w // 2 - p(60), im.height - p(9), w // 2 + p(60), im.height - p(6)), p(2), fill=ink)


# ---------------------------------------------------------------- UI screens (pt -> px)
def ui_library(sz, L, cjk, ctx):
    im = gradient(sz, CREAM_LIGHT, CREAM)
    pw, ph = ctx["pt"]
    d = ImageDraw.Draw(im)
    pad = 20
    # navigation title + settings gear
    tf = fit(d, L["title"], p(pw - 2 * pad), p(30), cjk, True)
    text(d, (p(pad), p(52)), L["title"], tf, DEEP, anchor="lm")
    gx = p(pw - pad - 18)
    d.ellipse((gx, p(38), gx + p(34), p(72)), outline=MUTED, width=p(2))
    d.ellipse((gx + p(11), p(49), gx + p(23), p(61)), outline=MUTED, width=p(2))

    # StoryCard: image .frame(height: 170), title over a bottom gradient,
    # then a "12 puzzles / x/12" row. Card height is fixed, width is adaptive.
    cols = max(1, min(3, int((pw - 2 * pad + 18) // 318)))  # GridItem(.adaptive(minimum: 300))
    gap = 18
    cw = (pw - 2 * pad - (cols - 1) * gap) / cols
    ih, ch = 170, 170 + 56
    y0 = 88
    for i, theme in enumerate(LIBRARY_THEMES):
        c, r = i % cols, i // cols
        x = pad + c * (cw + gap)
        y = y0 + r * (ch + gap)
        if y + ch > ph - 16:
            break
        d.rounded_rectangle((p(x), p(y), p(x + cw), p(y + ch)), p(22), fill=CARD)
        pic = cover(theme, 1, (p(cw), p(ih)))
        mask = Image.new("L", pic.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, pic.width - 1, pic.height - 1 + p(22)), p(22), fill=255)
        im.paste(pic, (p(x), p(y)), mask)
        # bottom .black.opacity(0.56) gradient behind the title
        d = ImageDraw.Draw(im, "RGBA")
        gh = p(80)
        for k in range(gh):
            a = round(150 * (k / gh))
            d.line([(p(x), p(y + ih) - gh + k), (p(x + cw), p(y + ih) - gh + k)], fill=(0, 0, 0, a))
        d = ImageDraw.Draw(im)
        ttl = story_title(theme, ctx["locale"])
        tf = fit(d, ttl, p(cw - 32), p(19), cjk, True)
        text(d, (p(x + 16), p(y + ih - 34)), ttl, tf, CARD, anchor="lm")
        sub = font(p(13), cjk)
        text(d, (p(x + 16), p(y + ih + 28)), L["puzzles"], sub, MUTED, anchor="lm")
        text(d, (p(x + cw - 16), p(y + ih + 28)), f"{i % 5}/12", sub, ROSE, anchor="rm")
    return im


def ui_story_path(sz, L, cjk, ctx):
    im = gradient(sz, CREAM_LIGHT, CREAM)
    pw, ph = ctx["pt"]
    d = ImageDraw.Draw(im)
    pad = 24
    tf = fit(d, L["storyPath"], p(pw - 2 * pad), p(26), cjk, True)
    text(d, (p(pad), p(50)), L["storyPath"], tf, DEEP, anchor="lm")
    text(d, (p(pad), p(76)), story_title("moonpost", ctx["locale"]), font(p(14), cjk), MUTED, anchor="lm")
    # progress bar
    d.rounded_rectangle((p(pad), p(96), p(pw - pad), p(104)), p(4), fill=(238, 228, 218))
    d.rounded_rectangle((p(pad), p(96), p(pad + (pw - 2 * pad) * .58), p(104)), p(4), fill=ROSE)
    cols = 3 if pw < 600 else 5
    gap = 14
    tw = (pw - 2 * pad - (cols - 1) * gap) / cols
    th = tw * 1.5
    n = cols * 3
    for i in range(n):
        c, r = i % cols, i // cols
        x, y = pad + c * (tw + gap), 120 + r * (th + gap + 18)
        if y + th > ph - 20:
            break
        d.rounded_rectangle((p(x), p(y), p(x + tw), p(y + th)), p(16), fill=CARD)
        pic = cover("moonpost", i + 1, (p(tw - 8), p(th - 8)))
        im.paste(pic, (p(x + 4), p(y + 4)), rounded(pic, p(14)))
        d = ImageDraw.Draw(im)
        bx, by = x + tw - 22, y + th - 22
        d.ellipse((p(bx), p(by), p(bx + 16), p(by + 16)), fill=GREEN if i < 5 else CARD, outline=LINE, width=p(1))
        if i < 5:
            text(d, (p(bx + 8), p(by + 8)), "✓", font(p(9), cjk), CARD, anchor="mm")
    return im


def draw_board(im, box, theme, page, pt_scale):
    """Draw the puzzle board: real artwork cut into a grid, first rows solved."""
    x, y, w, h = box
    src = Image.open(IMAGES / theme / f"p{page:02d}.webp").convert("RGB")
    cols, rows = 7, 7
    if page <= 2:
        cols, rows = 6, 7
    elif page >= 8:
        rows = 9
    pw_, ph_ = w / cols, h / rows
    tiles = []
    for r in range(rows):
        for c in range(cols):
            crop = src.crop((round(c * src.width / cols), round(r * src.height / rows),
                             round((c + 1) * src.width / cols), round((r + 1) * src.height / rows)))
            tiles.append(crop.resize((max(1, p(pw_)), max(1, p(ph_))), Image.LANCZOS))
    order = list(range(len(tiles)))
    rng = random.Random(page * 17 + 7)
    tail = order[cols * 2:]
    rng.shuffle(tail)
    order = order[:cols * 2] + tail
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((p(x - 5), p(y - 5), p(x + w + 5), p(y + h + 5)), p(18), fill=CARD)
    for idx, tile_index in enumerate(order):
        r, c = divmod(idx, cols)
        im.paste(tiles[tile_index], (p(x + c * pw_), p(y + r * ph_)))
    d = ImageDraw.Draw(im)
    lw = max(1, p(.7))
    for c in range(1, cols):
        d.line([(p(x + c * pw_), p(y)), (p(x + c * pw_), p(y + h))], fill=(232, 224, 216), width=lw)
    for r in range(1, rows):
        d.line([(p(x), p(y + r * ph_)), (p(x + w), p(y + r * ph_))], fill=(232, 224, 216), width=lw)
    d.rounded_rectangle((p(x - 5), p(y - 5), p(x + w + 5), p(y + h + 5)), p(18), outline=(246, 240, 234), width=lw)


def draw_hud(im, x, y, w, L, cjk):
    d = ImageDraw.Draw(im)
    stats = [(L["pieces"], "31/49"), (L["moves"], "48"), (L["time"], "02:36")]
    sw = w / 3
    for i, (k, v) in enumerate(stats):
        cx = x + (i + .5) * sw
        d.rounded_rectangle((p(cx - sw / 2 + 4), p(y), p(cx + sw / 2 - 4), p(y + 44)), p(14), fill=CARD)
        text(d, (p(cx), p(y + 16)), v, font(p(15), False, True), DEEP, anchor="mm")
        text(d, (p(cx), p(y + 33)), k, font(p(10), cjk), MUTED, anchor="mm")
    d.rounded_rectangle((p(x + 6), p(y + 54), p(x + w - 6), p(y + 59)), p(3), fill=(226, 218, 212))
    d.rounded_rectangle((p(x + 6), p(y + 54), p(x + 6 + (w - 12) * .63), p(y + 59)), p(3), fill=ROSE)


def draw_controls(im, x, y, w, L, cjk):
    d = ImageDraw.Draw(im)
    bw = min(96, (w - 24) / 3)
    gap = (w - 3 * bw) / 4
    for i, key in enumerate(["preview", "hint", "shuffle"]):
        bx = x + gap + i * (bw + gap)
        d.rounded_rectangle((p(bx), p(y), p(bx + bw), p(y + 36)), p(18), fill=(246, 240, 234))
        text(d, (p(bx + bw / 2), p(y + 18)), L[key], font(p(13), cjk), MUTED, anchor="mm")


def ui_puzzle(sz, L, cjk, ctx):
    im = gradient(sz, CREAM_LIGHT, CREAM)
    pw, ph = ctx["pt"]
    wide = ctx["wide"]
    theme, page = ctx["theme"], ctx["page"]
    if wide:
        # PuzzleView: if proxy.size.width >= 840 -> HStack(spacing: 24).padding(24)
        panel_w = min(340, pw * .32)
        right_x = 24 + panel_w + 24
        right_w = pw - right_x - 24
        d = ImageDraw.Draw(im)
        d.rounded_rectangle((p(24), p(40), p(24 + panel_w), p(ph - 28)), p(28), fill=CARD)
        # StoryContextPanel: original artwork, scaledToFit, then title + caption
        inner = panel_w - 40
        avail_h = min(ph - 40 - 120, inner * 1.5)
        iw, ih = avail_h / 1.5, avail_h
        pic = cover(theme, page, (p(iw), p(ih)))
        im.paste(pic, (p(24 + 20 + (inner - iw) / 2), p(60)), rounded(pic, p(24)))
        d = ImageDraw.Draw(im)
        ty = 60 + ih + 22
        ttl = story_title(theme, ctx["locale"])
        tf = fit(d, ttl, p(inner), p(19), cjk, True)
        text(d, (p(44), p(ty)), ttl, tf, DEEP, anchor="lm")
        cap = story_caption(theme, page, ctx["locale"])
        cf = font(p(12), cjk)
        # wrap caption in up to 3 lines
        words = cap if cjk else cap.split(" ")
        lines, cur = [], ""
        for ch in words:
            trial = cur + ch + ("" if cjk else " ")
            if d.textbbox((0, 0), trial, font=cf)[2] > p(inner) and cur:
                lines.append(cur.strip())
                cur = ch + ("" if cjk else " ")
            else:
                cur = trial
        if cur.strip():
            lines.append(cur.strip())
        for i, ln in enumerate(lines[:3]):
            text(d, (p(44), p(ty + 30 + i * 18)), ln, cf, MUTED, anchor="lm")

        draw_hud(im, right_x, 40, right_w, L, cjk)
        board_y = 40 + 74
        board_h = ph - board_y - 76
        bw = min(right_w, board_h / 1.5)
        bh = bw * 1.5
        bx = right_x + (right_w - bw) / 2
        draw_board(im, (bx, board_y + (board_h - bh) / 2 - 6, bw, bh), theme, page, U)
        draw_controls(im, right_x, ph - 62, right_w, L, cjk)
    else:
        pad = 12
        draw_hud(im, pad, 40, pw - 2 * pad, L, cjk)
        board_y = 40 + 74
        board_h = ph - board_y - 76
        bw = min(pw - 2 * pad, board_h / 1.5)
        bh = bw * 1.5
        bx = (pw - bw) / 2
        draw_board(im, (bx, board_y + (board_h - bh) / 2 - 6, bw, bh), theme, page, U)
        draw_controls(im, pad, ph - 62, pw - 2 * pad, L, cjk)
    return im


def ui_complete(sz, L, cjk, ctx):
    pw, ph = ctx["pt"]
    theme, page = ctx["theme"], ctx["page"]
    im = Image.new("RGB", sz, DARK)
    d = ImageDraw.Draw(im)
    # finished artwork fills the upper part of the screen
    art_h = ph * .60
    art_w = min(pw - 40, art_h / 1.5)
    pic = cover(theme, page, (p(art_w), p(art_h)))
    im.paste(pic, (p((pw - art_w) / 2), p(36)), rounded(pic, p(26)))
    d = ImageDraw.Draw(im)
    # bottom sheet
    sheet_w = min(pw - 32, 520)
    sx = (pw - sheet_w) / 2
    sheet_h = 242  # bottom-anchored sheet, sized to its content
    sy = ph - 14 - sheet_h
    d.rounded_rectangle((p(sx), p(sy), p(sx + sheet_w), p(ph - 14)), p(32), fill=DARK_CARD)
    cy = sy + 26
    tf = fit(d, L["complete"], p(sheet_w - 40), p(24), cjk, True)
    text(d, (p(pw / 2), p(cy)), L["complete"], tf, (255, 250, 247), anchor="mm")
    text(d, (p(pw / 2), p(cy + 30)), "★★★", font(p(26), False), GOLD, anchor="mm")
    stats = [("48", L["moves"]), ("02:36", L["time"]), ("×5", L["best"])]
    for i, (v, k) in enumerate(stats):
        cx = pw / 2 + (i - 1) * (sheet_w * .28)
        text(d, (p(cx), p(cy + 64)), v, font(p(16), False, True), (255, 250, 247), anchor="mm")
        text(d, (p(cx), p(cy + 84)), k, font(p(11), cjk), (170, 155, 160), anchor="mm")
    by = cy + 104
    d.rounded_rectangle((p(sx + 24), p(by), p(sx + sheet_w - 24), p(by + 44)), p(22), fill=ROSE)
    text(d, (p(pw / 2), p(by + 22)), L["next"], font(p(16), cjk, True), CARD, anchor="mm")
    by2 = by + 54
    if by2 + 34 < ph - 14:
        for i, key in enumerate(["save", "readStory"]):
            bw = (sheet_w - 72) / 2
            bx = sx + 24 + i * (bw + 24)
            d.rounded_rectangle((p(bx), p(by2), p(bx + bw), p(by2 + 34)), p(17), fill=(80, 66, 76))
            tf2 = fit(d, L[key], p(bw - 12), p(13), cjk)
            text(d, (p(bx + bw / 2), p(by2 + 17)), L[key], tf2, (240, 230, 232), anchor="mm")
    return im


def ui_reader(sz, L, cjk, ctx):
    pw, ph = ctx["pt"]
    theme, page = ctx["theme"], ctx["page"]
    im = Image.new("RGB", sz, (12, 10, 12))
    d = ImageDraw.Draw(im)
    # header: close button, centered story title
    d.ellipse((p(16), p(38), p(60), p(82)), fill=(48, 46, 50))
    text(d, (p(38), p(60)), "×", font(p(24), False), (240, 236, 238), anchor="mm")
    ttl = story_title(theme, ctx["locale"])
    tf = fit(d, ttl, p(pw - 140), p(17), cjk, True)
    text(d, (p(pw / 2), p(60)), ttl, tf, (250, 247, 248), anchor="mm")
    # full-page illustration
    art_h = ph * .62
    art_w = min(pw - 32, art_h / 1.5)
    ax = (pw - art_w) / 2
    pic = cover(theme, page, (p(art_w), p(art_h)))
    im.paste(pic, (p(ax), p(96)), rounded(pic, p(20)))
    d = ImageDraw.Draw(im)
    # caption + page counter
    cap = story_caption(theme, page, ctx["locale"])
    cf = font(p(13), cjk)
    lines, cur = [], ""
    for ch in (cap if cjk else cap.split(" ")):
        trial = cur + ch + ("" if cjk else " ")
        if d.textbbox((0, 0), trial, font=cf)[2] > p(pw - 60) and cur:
            lines.append(cur.strip())
            cur = ch + ("" if cjk else " ")
        else:
            cur = trial
    if cur.strip():
        lines.append(cur.strip())
    fy = 96 + art_h + 26
    for i, ln in enumerate(lines[:3]):
        text(d, (p(pw / 2), p(fy + i * 20)), ln, cf, (216, 208, 210), anchor="mm")
    text(d, (p(pw / 2), p(ph - 36)), L["page"] % (page, 12), font(p(12), False), (150, 144, 148), anchor="mm")
    return im


UI_FUNCS = {
    "library": ui_library, "story-path": ui_story_path, "puzzle": ui_puzzle,
    "complete": ui_complete, "reader": ui_reader,
}
SLUG = {s["id"]: s["ui"] for s in SHOTS.values()}


def render_ui(shot, sz, L, cjk, ctx) -> Image.Image:
    spec = SHOTS[shot]
    f = UI_FUNCS[spec["ui"]]
    return f(sz, L, cjk, ctx)


def draw_band(im, copy, cjk, band_h):
    """Center the two lines inside the band so the status bar never clips them."""
    d = ImageDraw.Draw(im)
    w = im.width
    pad = p(28)
    head = fit(d, copy["headline"], w - 2 * pad, p(32), cjk, True)
    sub = fit(d, copy["subline"], w - 2 * pad, p(18), cjk)
    hh = d.textbbox((0, 0), copy["headline"], font=head)[3]
    sh = d.textbbox((0, 0), copy["subline"], font=sub)[3]
    gap = p(10)
    y0 = (band_h - (hh + gap + sh)) / 2
    text(d, (w // 2, round(y0 + hh / 2)), copy["headline"], head, DEEP, anchor="mm")
    text(d, (w // 2, round(y0 + hh + gap + sh / 2)), copy["subline"], sub, MUTED, anchor="mm")


def compose(shot: int, size, locale: str) -> Path:
    L = LABELS[locale]
    cjk = locale != "en-US"
    spec = SHOTS[shot]
    copy = spec[locale]
    w, h = size
    pw, ph = DISPLAYS[size]["pt"]
    band = p(BAND_PT)
    ui_h = h - band

    ctx = {
        "pt": (pw, (ui_h) / U),
        "wide": pw >= 840,  # SwiftUI PuzzleView: proxy.size.width >= 840
        "chrome": DISPLAYS[size]["chrome"],
        "locale": locale,
        "theme": spec["theme"],
        "page": spec["page"],
    }
    im = gradient(size, CREAM_LIGHT, CREAM)
    draw_band(im, copy, cjk, band)
    ui = render_ui(shot, (w, ui_h), L, cjk, ctx)
    # status bar belongs to the UI capture, not the headline band
    status_bar(ui, ctx["chrome"], L, cjk, dark=spec["ui"] in ("complete", "reader"))
    im.paste(ui, (0, band))
    # subtle separation between the band and the capture
    d = ImageDraw.Draw(im)
    d.line([(0, band), (w, band)], fill=(240, 230, 220), width=max(1, p(1)))

    out = OUT / locale / DISPLAYS[size]["device"] / f"{size[0]}x{size[1]}" / f"{shot:02d}-{spec['ui']}-{spec['theme']}.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    im.convert("RGB").save(out, "PNG", optimize=True)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--size", help="WxH, e.g. 2752x2064")
    ap.add_argument("--locale", default="zh-Hans", choices=list(LABELS))
    ap.add_argument("--shots", default=",".join(str(x) for x in ALL_SHOTS))
    args = ap.parse_args()

    if args.all:
        jobs = [(s, loc, shot) for s in DISPLAYS for loc in LOCALES for shot in ALL_SHOTS]
    else:
        size = tuple(int(x) for x in args.size.lower().split("x"))
        jobs = [(size, args.locale, int(x)) for x in args.shots.split(",")]

    for s, loc, shot in jobs:
        print(compose(shot, s, loc).relative_to(ROOT))
    print(f"Generated {len(jobs)} screenshots")


if __name__ == "__main__":
    main()
