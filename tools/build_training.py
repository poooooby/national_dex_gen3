#!/usr/bin/env python3
"""
Build the pictures of the Balls, training items and Charms (data/training.lua):

  assets/items/training.png  the Bag icons, 24x24 cells, 16 a row; an item's `icon` is its cell
  assets/items/balls.png     the Balls as the battle throws them (FireRed to Emerald) and the
                             summaries show them: 16x16, a column per Ball (`ball`), rows closed,
                             opening, open, as the cart's own sheet
  assets/shop/GEARvendor2.png  the machine that sells them: the held item machine, in green, with a
                             Poke Ball in its window

Third-party art, not shipped as it is: the icons from pokesprite (--pokesprite, its `items`
folder; copied into the one icons folder with --to, as <slug>.png, and read from there with
--icons), the thrown Balls from Pokemon Essentials and the Gen 9 Pack (Graphics/Battle animations).

    python tools/build_training.py --pokesprite <pokesprite>/items --to "<WoobleDex Item Icons>"
        --balls "<Essentials>/Graphics/Battle animations" --gen9 "<Gen 9 Pack>/Graphics/Battle animations"
"""
from __future__ import annotations

import argparse
import re
import shutil
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_items import ICON_SIZE, fit_cell  # noqa: E402
from build_vending_fronts import draw as draw_front  # noqa: E402

COLS = 16
BALLS = ["HEALBALL", "DUSKBALL", "QUICKBALL", "DREAMBALL", "BEASTBALL"]   # append-only, as `ball`
DARK = (63, 63, 66, 255)
NATURE_PICTURE = ["attack", "defense", "speed", "special-attack", "special-defense"]
# the held machine's colours -> this one's
MACHINE = {(232, 122, 64): (92, 178, 108), (186, 82, 52): (52, 128, 98), (214, 98, 56): (74, 154, 92),
           (250, 222, 110): (246, 168, 150), (238, 196, 64): (232, 92, 84), (200, 156, 48): (184, 52, 66),
           (255, 244, 196): (255, 226, 220), (188, 150, 130): (146, 168, 148)}


def rows() -> list[dict]:
    text = (ROOT / "data" / "training.lua").read_text(encoding="utf-8")
    out = []
    for m in re.finditer(r'\{ slug = "([^"]+)".*?icon = (\d+),\s*kind = "([^"]+)"(.*?)gen2Description', text, re.S):
        nature = re.search(r"nature = (\d+)", m[4])
        out.append({"slug": m[1], "icon": int(m[2]), "kind": m[3], "nature": nature and int(nature[1])})
    return out


def source(root: Path, r: dict) -> Path:
    slug, kind = r["slug"], r["kind"]
    if kind == "ball":
        return root / "ball" / f"{slug[:-5]}.png"
    if kind == "mint":
        up, down = divmod(r["nature"], 5)
        return root / "mint" / ("neutral.png" if up == down else NATURE_PICTURE[up] + ".png")
    if kind == "feather":
        return root / "medicine" / (slug.replace("-feather", "-wing") + ".png")
    if kind == "charm":
        return root / "key-item" / f"{slug}.png"
    return root / ("medicine" if kind == "capsule" else "other-item") / f"{slug}.png"


def ball_frames(closed: Image.Image, opened: Image.Image) -> list[Image.Image]:
    """The pack's 32 x 64 cells are its 16 x 32 art doubled: halved, the closed Ball (the first
    cell) and the open one, whose lid and base are brought together to fit the cart's 16 rows."""
    def half(im: Image.Image) -> Image.Image:
        im = im.convert("RGBA").crop((0, 0, 32, 64))
        im = im.resize((16, 32), Image.NEAREST)
        return im.crop(im.getchannel("A").getbbox())
    c, o = half(closed), half(opened)
    w, h = c.size
    x, y = (16 - w) // 2, (16 - h) // 2
    shut = Image.new("RGBA", (16, 16))
    shut.paste(c, (x, y))
    opening = shut.copy()
    mid = y + h // 2
    for py in range(mid - 1, mid + 2):
        for px in range(x + 1, x + w - 1):
            opening.putpixel((px, py), DARK)
    wide = Image.new("RGBA", (16, 16))
    cut = o.height // 2
    lid, base = o.crop((0, 0, o.width, cut)), o.crop((0, cut, o.width, o.height))
    ox = (16 - o.width) // 2
    wide.alpha_composite(lid, (ox, 0))
    wide.alpha_composite(base, (ox, 16 - base.height))
    return [shut, opening, wide]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--pokesprite", type=Path, help="pokesprite's items folder (fills --to)")
    ap.add_argument("--to", "--icons", dest="icons", type=Path, required=True, help="the one icons folder")
    ap.add_argument("--balls", type=Path, required=True)
    ap.add_argument("--gen9", type=Path, required=True)
    ap.add_argument("--out", type=Path, default=ROOT)
    args = ap.parse_args()

    items = rows()
    if [r["icon"] for r in items] != list(range(len(items))):
        sys.exit("the `icon` numbers are not 0, 1, 2 ... in order")
    sheet = Image.new("RGBA", (COLS * ICON_SIZE, -(-len(items) // COLS) * ICON_SIZE))
    for r in items:
        own = args.icons / f"{r['slug']}.png"
        if args.pokesprite and not own.exists():
            shutil.copyfile(source(args.pokesprite, r), own)
        with Image.open(own) as im:
            sheet.paste(fit_cell(im.convert("RGBA")), ((r["icon"] % COLS) * ICON_SIZE, r["icon"] // COLS * ICON_SIZE))
    sheet.save(args.out / "assets/items/training.png", optimize=True)

    balls = Image.new("RGBA", (len(BALLS) * 16, 48))
    for i, name in enumerate(BALLS):
        root = args.gen9 if (args.gen9 / f"ball_{name}.png").exists() else args.balls
        with Image.open(root / f"ball_{name}.png") as c, Image.open(root / f"ball_{name}_open.png") as o:
            for f, im in enumerate(ball_frames(c, o)):
                balls.paste(im, (i * 16, f * 16))
    balls.save(args.out / "assets/items/balls.png", optimize=True)

    with Image.open(ROOT / "assets/shop/HELDvendor2.png") as im:
        m = im.convert("RGBA")
    m.putdata([(*MACHINE.get(p[:3], p[:3]), p[3]) for p in m.getdata()])
    draw_front("GEAR", m)                  # a Poke Ball in its window (tools/build_vending_fronts.py)
    m.save(args.out / "assets/shop/GEARvendor2.png", optimize=True)
    print(f"{len(items)} icons, {len(BALLS)} Balls, the machine")


if __name__ == "__main__":
    main()
