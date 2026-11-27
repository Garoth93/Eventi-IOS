#!/usr/bin/env python3
"""Generates the app icon: a calendar page with "42" on a race-orange
gradient, checkered strip on top. No transparency (App Store).
   python3 scripts/make-icon.py apps/Eventi/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 4
W = 1024 * S
icon = Image.new("RGB", (W, W))
top, bottom = (255, 138, 61), (214, 52, 18)
px = icon.load()
for y in range(W):
    for x in range(0, W):
        t = (x / W * 0.35 + y / W * 0.65)
        px[x, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))

# Calendar page with soft shadow.
x0, y0, x1, y1 = 212 * S, 200 * S, 812 * S, 840 * S
r = 110 * S
shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
ImageDraw.Draw(shadow).rounded_rectangle([x0, y0 + 26 * S, x1, y1 + 26 * S], radius=r, fill=(90, 20, 0, 120))
shadow = shadow.filter(ImageFilter.GaussianBlur(28 * S))
icon.paste(shadow, (0, 0), shadow)

page = Image.new("RGBA", (W, W), (0, 0, 0, 0))
d = ImageDraw.Draw(page)
d.rounded_rectangle([x0, y0, x1, y1], radius=r, fill=(255, 250, 245, 255))
# Header band (dark) with a checkered finish strip.
hb = y0 + 200 * S
header = Image.new("RGBA", (W, W), (0, 0, 0, 0))
hd = ImageDraw.Draw(header)
hd.rounded_rectangle([x0, y0, x1, y1], radius=r, fill=(38, 30, 34, 255))
mask = Image.new("L", (W, W), 0)
ImageDraw.Draw(mask).rectangle([x0, y0, x1, hb], fill=255)
page.paste(header, (0, 0), Image.composite(header.split()[3], Image.new("L", (W, W), 0), mask))
d = ImageDraw.Draw(page)
sq = 50 * S
for row in range(2):
    for i in range((x1 - x0) // sq + 1):
        if (i + row) % 2 == 0:
            cx = x0 + i * sq
            cy = hb - 2 * sq + row * sq
            d.rectangle([cx, cy, min(cx + sq, x1), cy + sq], fill=(255, 250, 245, 255))
# Re-round the top corners after the checkers.
corner = Image.new("L", (W, W), 0)
ImageDraw.Draw(corner).rounded_rectangle([x0, y0, x1, y1], radius=r, fill=255)
page.putalpha(Image.composite(page.split()[3], Image.new("L", (W, W), 0), corner))
# Rings.
for cx in (x0 + 170 * S, x1 - 170 * S):
    d.rounded_rectangle([cx - 26 * S, y0 - 60 * S, cx + 26 * S, y0 + 70 * S], radius=26 * S, fill=(255, 250, 245, 255))
    d.rounded_rectangle([cx - 14 * S, y0 - 48 * S, cx + 14 * S, y0 + 58 * S], radius=14 * S, fill=(38, 30, 34, 255))

font = None
for path in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf"]:
    try:
        font = ImageFont.truetype(path, 330 * S)
        break
    except OSError:
        pass
if font is None:
    font = ImageFont.load_default()
text = "42"
bbox = d.textbbox((0, 0), text, font=font)
tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
tx = (x0 + x1) // 2 - tw // 2 - bbox[0]
ty = (hb + y1) // 2 - th // 2 - bbox[1] - 10 * S
d.text((tx, ty), text, font=font, fill=(226, 74, 20, 255))
icon.paste(page, (0, 0), page)
icon = icon.resize((1024, 1024), Image.LANCZOS)
icon.save(sys.argv[1])
print("ok", icon.size, icon.mode)
