"""Renders the original FounderMatch AI mark (two interlocking links + AI spark) to PNGs
used by flutter_launcher_icons. Geometry mirrors lib/core/widgets/logo.dart.

Usage: python scripts/generate_icons.py   (requires Pillow)
"""

import math
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "mobile" / "assets" / "branding"
S = 1024
SS = 4  # supersampling factor


def gradient(size: int) -> Image.Image:
    a, b = (0x69, 0x55, 0xF5), (0x92, 0x77, 0xFF)
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * size)
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))
    return img


def draw_mark(size: int, color=(255, 255, 255, 255), spark=(251, 191, 36, 255), scale=0.62) -> Image.Image:
    big = size * SS
    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    s = big * scale
    off = (big - s) / 2
    stroke = int(s * 0.075)

    def link(cx, cy):
        w, h, r = s * 0.30, s * 0.56, s * 0.15
        tmp = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        d = ImageDraw.Draw(tmp)
        box = [big / 2 - w / 2, big / 2 - h / 2, big / 2 + w / 2, big / 2 + h / 2]
        d.rounded_rectangle(box, radius=r, outline=color, width=stroke)
        tmp = tmp.rotate(45, resample=Image.BICUBIC, center=(big / 2, big / 2))
        layer.alpha_composite(tmp, (int(off + cx - big / 2), int(off + cy - big / 2)))

    link(s * 0.36, s * 0.56)
    link(s * 0.62, s * 0.44)
    d = ImageDraw.Draw(layer)
    cx, cy = off + s * 0.84, off + s * 0.16
    pts = []
    for i in range(8):
        r = s * (0.11 if i % 2 == 0 else 0.035)
        a = i * math.pi / 4 - math.pi / 2
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    d.polygon(pts, fill=spark)
    return layer.resize((size, size), Image.LANCZOS)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    bg = gradient(S).convert("RGBA")
    bg.alpha_composite(draw_mark(S))
    bg.convert("RGB").save(OUT / "app_icon.png")
    # Adaptive icon foreground: mark only, inside the 66% safe zone.
    draw_mark(S, scale=0.5).save(OUT / "app_icon_foreground.png")
    # Transparent purple mark for splash/branding use.
    draw_mark(512, color=(105, 85, 245, 255), scale=0.9).save(OUT / "logo_mark.png")
    print("Icons written to", OUT)


if __name__ == "__main__":
    main()
