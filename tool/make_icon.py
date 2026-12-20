#!/usr/bin/env python3
"""Draws Lyr's launcher icon assets (requires Pillow).

    python tool/make_icon.py

Outputs:
  assets/icon/app_icon.png             1024x1024 full-bleed icon (Android legacy, web)
  assets/icon/app_icon_foreground.png  1024x1024 transparent foreground (adaptive icon)
"""

from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 1024
TOP = (124, 92, 255)      # violet
BOTTOM = (43, 21, 128)    # deep indigo
ROOT = Path(__file__).resolve().parent.parent


def lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def gradient_background():
    image = Image.new("RGB", (SIZE, SIZE), TOP)
    pixels = image.load()
    for y in range(SIZE):
        for x in range(SIZE):
            t = (x * 0.35 + y * 0.65) / (SIZE - 1)
            pixels[x, y] = lerp(TOP, BOTTOM, min(1.0, max(0.0, t)))
    return image.convert("RGBA")


def draw_bars(image, scale=1.0):
    """Five rounded equalizer bars centred on the canvas."""
    draw = ImageDraw.Draw(image, "RGBA")
    heights = [300, 470, 630, 420, 260]
    bar_width = 86
    gap = 52
    total = len(heights) * bar_width + (len(heights) - 1) * gap
    start_x = (SIZE - total) / 2
    centre_y = SIZE / 2

    for index, raw_height in enumerate(heights):
        height = raw_height * scale
        width = bar_width * (0.72 + 0.28 * scale) if scale != 1.0 else bar_width
        left = start_x + index * (bar_width + gap) + (bar_width - width) / 2
        top = centre_y - height / 2
        box = [left, top, left + width, top + height]
        draw.rounded_rectangle(box, radius=width / 2, fill=(255, 255, 255, 255))
    return image


def main():
    out_dir = ROOT / "assets" / "icon"
    out_dir.mkdir(parents=True, exist_ok=True)

    icon = draw_bars(gradient_background())
    icon.save(out_dir / "app_icon.png")

    # Adaptive icon foreground: safe zone is the central ~66% of the canvas.
    foreground = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw_bars(foreground, scale=0.62)
    foreground.save(out_dir / "app_icon_foreground.png")
    print("Wrote", out_dir / "app_icon.png")
    print("Wrote", out_dir / "app_icon_foreground.png")


if __name__ == "__main__":
    main()
