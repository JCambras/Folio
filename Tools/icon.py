#!/usr/bin/env python3
"""Draw Folio's app icon: a sheet on yellow paper, folded in half three times.

Run from the project root with Pillow installed:
    python3 Tools/icon.py
It writes Assets/Folio.icns and the README picture. The colors and proportions
match Stock.canary and TimeSheet.regions in Sources/Fold.swift.
"""
import io
import struct
from pathlib import Path

from PIL import Image, ImageDraw

PAPER = "#FFD63F"
# Five, ten, twenty and forty minutes, on a design grid 190 units wide.
SHEET = [((28, 48, 61.5, 95), "#3A1140"), ((61.5, 48, 95, 95), "#5B2C62"),
         ((28, 95, 95, 142), "#7D4F82"), ((95, 48, 162, 142), "#A47CA6")]
SIZES = [16, 32, 128, 256, 512]
TYPES = ["icp4", "ic11", "icp5", "ic12", "ic07", "ic13", "ic08", "ic14", "ic09", "ic10"]


def shell(offset, side):
    """Continuous corners, sampled as a polygon."""
    corner, points = side * 0.338, []
    curves = [((1, 0), (0.56, 0), (0.329, 0), (0.166, 0.166)), ((0.166, 0.166), (0, 0.329), (0, 0.56), (0, 1))]
    for turn in range(4):
        for curve in curves:
            for step in range(33):
                t = step / 32
                weights = ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3)
                a = sum(w * p[0] for w, p in zip(weights, curve))
                b = sum(w * p[1] for w, p in zip(weights, curve))
                x, y = side - a * corner, b * corner
                for _ in range(turn):
                    x, y = side - y, x
                points.append((offset + x, offset + y))
    return points


def draw(size):
    # Small icons fill more of their box, or the sheet inside becomes a smudge.
    margin = size * (0.073 if size <= 32 else 0.0992)
    side = size - 2 * margin
    over = 8
    mask = Image.new("L", (size * over, size * over), 0)
    ImageDraw.Draw(mask).polygon([(x * over, y * over) for x, y in shell(margin, side)], fill=255)
    icon = Image.new("RGBA", (size, size), PAPER)
    pen = ImageDraw.Draw(icon)
    # Whole pixels keep every fold sharp.
    for (left, top, right, bottom), ink in SHEET:
        x0, y0, x1, y1 = (round(margin + value / 190 * side) for value in (left, top, right, bottom))
        pen.rectangle((x0, y0, x1 - 1, y1 - 1), fill=ink)
    icon.putalpha(mask.resize((size, size), Image.LANCZOS))
    return icon


def main():
    pieces = b""
    for index, (points, scale) in enumerate((p, s) for p in SIZES for s in (1, 2)):
        data = io.BytesIO()
        draw(points * scale).save(data, "PNG")
        pieces += TYPES[index].encode() + struct.pack(">I", len(data.getvalue()) + 8) + data.getvalue()
    Path("Assets/Folio.icns").write_bytes(b"icns" + struct.pack(">I", len(pieces) + 8) + pieces)
    draw(512).save("Design/Folio.png")


if __name__ == "__main__":
    main()
