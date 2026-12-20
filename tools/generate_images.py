#!/usr/bin/env python3
"""Generate WALL TACTICS artwork (splash + launcher icons) with Pillow.

Replicates the game's visual identity: blue gradient board, white wall bar,
red vs. blue pawns, "WALL TACTICS / QUORIDOR STRATEGY" wordmark.

Usage: python3 generate_images.py <output_dir> [bold_font_path]
Outputs: splash.png, icon_192.png, icon_adaptive_fg.png, icon_adaptive_bg.png
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

OUT_SIZE = {
    "splash.png": (720, 1280),
    "icon_192.png": (192, 192),
    "icon_adaptive_fg.png": (432, 432),
    "icon_adaptive_bg.png": (432, 432),
}

GRAD_TOP = (92, 139, 242)
GRAD_BOTTOM = (61, 94, 214)

RED_BODY = (217, 83, 79)
RED_BASE = (176, 58, 52)
RED_HI = (238, 130, 126)

BLUE_BODY = (126, 179, 245)
BLUE_BASE = (79, 134, 232)
BLUE_HI = (207, 230, 255)

WHITE = (245, 246, 248, 255)
GRID_ALPHA = 96


def vgrad(w, h):
    g = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / (h - 1)
        g.putpixel((0, y), tuple(int(GRAD_TOP[i] + (GRAD_BOTTOM[i] - GRAD_TOP[i]) * t) for i in range(3)))
    return g.resize((w, h), Image.BILINEAR)


def pawn(img, cx, cy, r, body, base, hi):
    d = ImageDraw.Draw(img)
    bw = r * 2.5
    bh = r * 0.85
    d.ellipse([cx - bw / 2, cy + r * 0.35, cx + bw / 2, cy + r * 0.35 + bh], fill=base)
    d.ellipse([cx - r, cy - r * 1.08, cx + r, cy + r * 0.92], fill=body)
    hr = r * 0.30
    hx, hy = cx - r * 0.42, cy - r * 0.52
    d.ellipse([hx - hr, hy - hr, hx + hr, hy + hr], fill=hi)


def grid(img, xs, ys, alpha=GRID_ALPHA, width=2):
    overlay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    for x in xs:
        d.line([(x, ys[0]), (x, ys[-1])], fill=(255, 255, 255, alpha), width=width)
    for y in ys:
        d.line([(xs[0], y), (xs[-1], y)], fill=(255, 255, 255, alpha), width=width)
    img.alpha_composite(overlay)


def tracked_text(d, cx, y, text, font, fill, tracking):
    widths = [d.textlength(ch, font=font) for ch in text]
    total = sum(widths) + tracking * (len(text) - 1)
    x = cx - total / 2
    for ch, w in zip(text, widths):
        d.text((x, y), ch, font=font, fill=fill)
        x += w + tracking


def load_font(path, size):
    for cand in (path, "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
        if cand and os.path.exists(cand):
            return ImageFont.truetype(cand, size)
    return ImageFont.load_default()


def splash(path, font_path):
    w, h = OUT_SIZE["splash.png"]
    img = vgrad(w, h).convert("RGBA")
    xs = [78 + i * 85 for i in range(7)]
    ys = [230 + j * 107 for j in range(5)]
    grid(img, xs, ys, alpha=110)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([130, 440, 590, 505], radius=8, fill=WHITE)
    pawn(img, 275, 566, 44, RED_BODY, RED_BASE, RED_HI)
    pawn(img, 445, 566, 44, BLUE_BODY, BLUE_BASE, BLUE_HI)
    title = load_font(font_path, 62)
    sub = load_font(font_path, 30)
    tracked_text(d, w / 2, 800, "WALL TACTICS", title, (255, 255, 255, 255), 5)
    tracked_text(d, w / 2, 890, "QUORIDOR STRATEGY", sub, (159, 184, 245, 255), 4)
    img.convert("RGB").save(path, "PNG", optimize=True)


def icon_192(path, font_path):
    w, h = OUT_SIZE["icon_192.png"]
    img = vgrad(w, h).convert("RGBA")
    xs = [28, 76, 124, 172]
    ys = [28, 76, 124, 172]
    grid(img, xs, ys, alpha=125, width=1)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([36, 26, 156, 62], radius=6, fill=WHITE)
    pawn(img, 62, 112, 17, RED_BODY, RED_BASE, RED_HI)
    pawn(img, 120, 106, 16, BLUE_BODY, BLUE_BASE, BLUE_HI)
    d.ellipse([50, 92, 126, 168], outline=(255, 255, 255, 185), width=2)
    img.save(path, "PNG", optimize=True)


def icon_adaptive_fg(path, font_path):
    w, h = OUT_SIZE["icon_adaptive_fg.png"]
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([96, 138, 336, 182], radius=18, fill=WHITE)
    pawn(img, 137, 278, 42, RED_BODY, RED_BASE, RED_HI)
    pawn(img, 295, 272, 40, BLUE_BODY, BLUE_BASE, BLUE_HI)
    img.save(path, "PNG", optimize=True)


def icon_adaptive_bg(path, font_path):
    w, h = OUT_SIZE["icon_adaptive_bg.png"]
    img = vgrad(w, h).convert("RGBA")
    xs = [104, 216, 328]
    ys = [104, 216, 328]
    grid(img, xs, ys, alpha=140, width=2)
    img.save(path, "PNG", optimize=True)


def main(out_dir, font_path=None):
    os.makedirs(out_dir, exist_ok=True)
    splash(os.path.join(out_dir, "splash.png"), font_path)
    icon_192(os.path.join(out_dir, "icon_192.png"), font_path)
    icon_adaptive_fg(os.path.join(out_dir, "icon_adaptive_fg.png"), font_path)
    icon_adaptive_bg(os.path.join(out_dir, "icon_adaptive_bg.png"), font_path)
    print("generated 4 images in", out_dir)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
