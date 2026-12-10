#!/usr/bin/env python3
"""Draws the sample course's attached image: a made-up set-menu board from an invented Mexican eatery.

    python3 -m pip install Pillow     # only this script needs it; the checker and the app do not
    python3 tools/make_sample_image.py

Writes sample-course/spanish-a2/answers/images/2026-12-05/cap-20261205-2010-b7c8-1.jpg, the image the fictional
learner attached to a "Drill this" note on day 5. Everything on the board was written for this repository:
"Fonda Ejemplo" is not a real place, the dishes are generic and the price is invented. No photo is used; the
board is drawn with a font already on the machine (Chalkboard on macOS, DejaVu Sans on Linux); no font
file is copied into the repository. CC BY 4.0, like the rest of sample-course/.
"""
import pathlib
import random

from PIL import Image, ImageDraw, ImageFont

OUT = (pathlib.Path(__file__).resolve().parent.parent / "sample-course" / "spanish-a2" / "answers" / "images"
       / "2026-12-05" / "cap-20261205-2010-b7c8-1.jpg")
W, H = 900, 1200
BOARD = (28, 38, 34)
CHALK = (238, 236, 226)
YELLOW = (250, 218, 94)
PINK = (244, 150, 170)

FONT_CANDIDATES = [
    "/System/Library/Fonts/Supplemental/Chalkboard.ttc",
    "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/TTF/DejaVuSans.ttf",
]


def font(size):
    for f in FONT_CANDIDATES:
        if pathlib.Path(f).exists():
            return ImageFont.truetype(f, size)
    raise SystemExit("No font with Spanish accents found; add one to FONT_CANDIDATES.")


LINES = [
    ("FONDA EJEMPLO", 64, YELLOW, 40),
    ("Menú del día  ·  $145", 46, CHALK, 50),
    ("Primer tiempo", 40, PINK, 18),
    ("sopa de tortilla  o  ensalada de nopales", 32, CHALK, 34),
    ("Plato fuerte", 40, PINK, 18),
    ("pollo con mole  o  enchiladas verdes", 32, CHALK, 34),
    ("Postre", 40, PINK, 18),
    ("flan de cajeta", 32, CHALK, 34),
    ("Bebida", 40, PINK, 18),
    ("agua fresca de jamaica  o  café de olla", 32, CHALK, 50),
    ("¡Pida el pan dulce del día!", 40, YELLOW, 22),
    ("Pregunte por las opciones sin carne.", 34, YELLOW, 50),
    ("Abierto de lunes a sábado, de 13:00 a 17:00 h", 28, CHALK, 0),
]


def main():
    rng = random.Random(7)
    img = Image.new("RGB", (W, H), (120, 84, 52))
    d = ImageDraw.Draw(img)
    d.rectangle([30, 30, W - 30, H - 30], fill=BOARD)
    for _ in range(2500):  # chalk dust
        x, y = rng.randrange(40, W - 40), rng.randrange(40, H - 40)
        g = rng.randrange(45, 70)
        d.point((x, y), fill=(g, g + 8, g + 4))
    y = 90
    for text, size, color, gap in LINES:
        f = font(size)
        w = d.textlength(text, font=f)
        d.text(((W - w) / 2, y), text, font=f, fill=color)
        y += size + gap
        if text.startswith("Menú"):
            d.line([(150, y - 24), (W - 150, y - 24)], fill=CHALK, width=2)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    img.save(OUT, "JPEG", quality=80, optimize=True)
    print(f"wrote {OUT.relative_to(OUT.parents[5])} ({OUT.stat().st_size} bytes, {W}x{H})")


if __name__ == "__main__":
    main()
