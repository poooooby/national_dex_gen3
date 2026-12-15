#!/usr/bin/env python3
"""Copy every item picture this mod's icon sheets are built from into ONE folder, each as
<slug>.png, so the three icon builders can all be pointed at the same place:

    python tools/collect_item_icons.py --pokesprite <pokesprite>/icons \
        --gen9 "<Gen 9 Pack>/Graphics/Items" --to <folder>

    python tools/build_items.py      --icons <folder>
    python tools/build_form_items.py --icons <folder>
    python tools/build_held.py       --icons <folder>
    python tools/build_training.py   --icons <folder> (with --balls / --gen9 for the thrown Balls)

Each picture is found exactly as its builder finds it (the builders' own lookups), so a sheet
built from the folder is the sheet built from the packs. A picture the packs do not have (Wooble's own: the
Grooming Clippers, Ash's Cap) is already in the folder and is left as it is.
The folder is third-party art: keep it outside the mod (it is never shipped).
"""
from __future__ import annotations

import argparse
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_form_items as bf  # noqa: E402
import build_held as bh  # noqa: E402
import build_items as bi  # noqa: E402
import build_training as bt  # noqa: E402


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--pokesprite", type=Path, required=True, help="pokesprite's icons folder")
    ap.add_argument("--gen9", type=Path, required=True, help="the Gen 9 Pack's Graphics/Items folder")
    ap.add_argument("--to", type=Path, required=True, help="the one folder to fill")
    args = ap.parse_args()

    items = args.pokesprite.parent / "items"
    want: dict[str, tuple[Path, str]] = {}
    missing: list[str] = []
    kept: list[str] = []

    def take(slug: str, hit: Path | None, kind: str) -> None:
        if not hit and (args.to / f"{slug}.png").exists():
            kept.append(slug)       # drawn for this mod: no pack has it
            return
        if not hit:
            missing.append(f"{slug} ({kind})")
            return
        old = want.get(slug)
        if old and old[0].read_bytes() != hit.read_bytes():
            sys.exit(f"{slug}: {old[1]} uses {old[0]} but {kind} uses {hit}")
        want[slug] = (hit, kind)

    for slug in bi.ORDER:
        hit = bi.find_icon(args.pokesprite, slug)
        if not hit and slug in bi.EXTRA_ICON_FILES:
            p = args.gen9 / (bi.EXTRA_ICON_FILES[slug] + ".png")
            hit = p if p.exists() else None
        take(slug, hit, "evolution")
    for slug in bf.CELLS:
        name = bf.ALIAS.get(slug, slug)
        # (the form items' sheet is built from pokesprite's `items` folder, which has the
        # Reins of Unity and the Ability Patch; `icons` has neither)
        take(slug, bi.find_icon(items, name) or bi.find_icon(args.pokesprite, name), "form")
    for slug, _ in bh.HELD:
        take(slug, bh.find_icon(args.pokesprite, args.gen9, slug), "held")
    # the Balls, training items and Charms (data/training.lua), from pokesprite's `items` folder
    for r in bt.rows():
        hit = bt.source(items, r)
        take(r["slug"], hit if hit.exists() else None, "training")

    args.to.mkdir(parents=True, exist_ok=True)
    for slug, (src, _) in sorted(want.items()):
        shutil.copyfile(src, args.to / f"{slug}.png")
    print(f"{len(want)} pictures -> {args.to}" + (f"; kept as they are: {', '.join(kept)}" if kept else ""))
    if missing:
        print("no picture: " + ", ".join(missing))


if __name__ == "__main__":
    main()
