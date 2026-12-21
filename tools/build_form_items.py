#!/usr/bin/env python3
"""
Build the Bag icons of the form-change items (data/form_changes.lua `items`): one strip,
assets/items/forms.png, a 24x24 cell per item, left to right.

CELLS is append-only: an item's `icon` in data/form_changes.lua is its position here.
Icons come from the third-party pokesprite pack (not shipped; --icons points at a local checkout).

Usage:
    python tools/build_form_items.py --icons <pokesprite>/items
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_items import ICON_SIZE, find_icon, fit_cell  # noqa: E402

# Append-only (the slug's cell number is in data/form_changes.lua).
CELLS = ["gracidea", "reveal-glass", "zygarde-cube", "prison-bottle", "red-nectar", "yellow-nectar",
         "pink-nectar", "purple-nectar", "rotom-catalog", "dna-splicers", "n-solarizer", "n-lunarizer",
         "reins-of-unity", "grooming-clippers", "ability-patch", "ashs-cap", "space-meteorite", "costume-trunk",
         "cap-case"]
# an item the icon packs have no picture of: the pack icon it borrows. (The Grooming Clippers,
# Ash's Cap, the Costume Trunk and the Cap Case have pictures of their own, by Wooble, kept in the
# icons folder as grooming-clippers.png / ashs-cap.png / costume-trunk.png / cap-case.png.)
ALIAS: dict[str, str] = {"space-meteorite": "meteorite"}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--icons", type=Path, required=True,
                    help="root of a local pokesprite-style item icon pack (searched recursively)")
    ap.add_argument("--out", type=Path, default=ROOT)
    args = ap.parse_args()

    sheet = Image.new("RGBA", (len(CELLS) * ICON_SIZE, ICON_SIZE), (0, 0, 0, 0))
    missing = []
    for i, slug in enumerate(CELLS):
        # (a picture under the item's own name wins over the one it borrows)
        own = args.icons / f"{slug}.png"
        hit = own if own.exists() else find_icon(args.icons, ALIAS.get(slug, slug))
        if not hit:
            missing.append(slug)
            continue
        with Image.open(hit) as im:
            sheet.paste(fit_cell(im.convert("RGBA")), (i * ICON_SIZE, 0))
    out = args.out / "assets" / "items" / "forms.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, optimize=True, compress_level=9)
    print(f"form item icons: {len(CELLS) - len(missing)}/{len(CELLS)} -> {out}")
    if missing:
        sys.exit("no icon for: " + ", ".join(missing))


if __name__ == "__main__":
    main()
