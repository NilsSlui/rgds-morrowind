#!/usr/bin/env python3
"""Render port/app/missing-data.bmp: the screen the launcher shows when the
game's Data Files are not installed. Needs Pillow >= 10.1 (scalable default
font, so no font file is involved). The BMP is committed; rerun this only
when the text changes.

Usage: python3 port/scripts/make-missing-data-image.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

W, H = 1024, 768
OUT = Path(__file__).resolve().parents[1] / "app" / "missing-data.bmp"

TITLE = "Morrowind game files not found"
LINES = [
    "This package contains the OpenMW engine only.",
    "The game itself comes from your own copy of",
    "The Elder Scrolls III: Morrowind (GOTY edition, e.g. from GOG).",
    "",
    "Copy the contents of the game's \"Data Files\" folder",
    "(Morrowind.esm, Tribunal.esm, Bloodmoon.esm, the .bsa files",
    "and the folders next to them) to the SD card at:",
    "",
    "Ports/morrowind/game/Data Files/",
    "",
    "See INSTALL.txt in the package for details.",
]
FOOTER = "Press any button to return to the menu."

img = Image.new("RGB", (W, H), (18, 14, 10))
d = ImageDraw.Draw(img)
gold = (214, 178, 102)
text = (226, 220, 206)
dim = (150, 140, 120)

title_font = ImageFont.load_default(size=46)
body_font = ImageFont.load_default(size=28)
path_font = ImageFont.load_default(size=32)


def centered(y, s, font, fill):
    w = d.textlength(s, font=font)
    d.text(((W - w) / 2, y), s, font=font, fill=fill)


d.rectangle([24, 24, W - 25, H - 25], outline=(110, 84, 40), width=3)
centered(70, TITLE, title_font, gold)
y = 170
for line in LINES:
    if line.startswith("Ports/"):
        centered(y, line, path_font, gold)
        y += 44
    else:
        centered(y, line, body_font, text)
        y += 38
centered(H - 100, FOOTER, body_font, dim)

# 8-bit palette BMP (SDL_LoadBMP reads it): a third of the 24-bit size.
img.quantize(colors=256, dither=Image.Dither.NONE).save(OUT, format="BMP")
print(f"wrote {OUT}")
