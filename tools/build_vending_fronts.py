#!/usr/bin/env python3
"""Draw what each vending machine shows in its front window (assets/shop/<NAME>vendor2.png, a
10 x 10 picture at (3, 11) of the 16 x 32 sprite), so a machine looks like what it sells:

  EVO      a Fire Stone      (evolution items)
  HELD     Leftovers         (held items)
  GEAR     a Poke Ball       (TRAINER EXPRESS: Balls and training items)

TM EXPRESS keeps its disc. The window's own background and outline colours are read from the
sprite, so a recoloured machine keeps them (tools/build_training.py draws GEAR's after recolouring
HELD's). Drawn for this mod.

    python tools/build_vending_fronts.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
# '.' the window, 'h' its outline (both the sprite's own), the rest the picture's colours
ART = {
  "EVO": ([  # a Fire Stone
    "...hhhh...",
    ".hhOOOOhh.",
    ".hOOOyOOh.",
    "hOOOyYOOOh",
    "hOOyYYyOOh",
    "hOyYYrYyOh",
    "hOyYrrYyDh",
    ".hOyrryDh.",
    ".hhDDDDhh.",
    "...hhhh...",
  ], {"O": (240, 136, 56), "y": (255, 200, 72), "Y": (255, 240, 150), "r": (232, 80, 40), "D": (192, 88, 40)}),
  "HELD": ([  # Leftovers: an apple eaten to the core
    "....bL....",
    "..hhbhhh..",
    ".hRrRRRRh.",
    ".hRRRRRDh.",
    "..hCCCCh..",
    "...hCsh...",
    "..hCCCCh..",
    ".hRRRRRDh.",
    ".hRRRDDDh.",
    "..hhhhhh..",
  ], {"R": (220, 64, 64), "r": (255, 150, 140), "D": (164, 36, 52), "C": (250, 236, 200),
      "s": (110, 70, 40), "b": (120, 80, 40), "L": (96, 176, 72)}),
  "GEAR": ([  # a Poke Ball
    "...hhhh...",
    ".hhRrRRhh.",
    ".hRrRRRDh.",
    "hRRRkkRRDh",
    "kkkkwwkkkk",
    "hWWkwwkWWh",
    "hWWWkkWWSh",
    ".hWWWWWSh.",
    ".hhWWSShh.",
    "...hhhh...",
  ], {"R": (228, 64, 60), "r": (255, 156, 148), "D": (170, 36, 48), "W": (248, 248, 248),
      "w": (255, 255, 255), "S": (196, 204, 214),
      "k": (58, 58, 74)}),
}


def draw(name: str, im: Image.Image) -> Image.Image:
    """Draw `name`'s picture into a machine sprite (RGBA, changed in place) and return it."""
    rows, pal = ART[name]
    bg, edge = im.getpixel((2, 12)), im.getpixel((6, 11))
    for y in range(10):
        for x in range(10):
            ch = rows[y][x]
            c = bg if ch == "." else edge if ch == "h" else pal[ch] + (255,)
            im.putpixel((3 + x, 11 + y), c)
    return im


def main() -> None:
    for name in ART:
        path = ROOT / "assets" / "shop" / f"{name}vendor2.png"
        with Image.open(path) as im:
            m = im.convert("RGBA")
        draw(name, m).save(path, optimize=True)
    print(f"{len(ART)} machine fronts drawn")


if __name__ == "__main__":
    main()
