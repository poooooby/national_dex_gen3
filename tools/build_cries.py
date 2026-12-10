#!/usr/bin/env python3
"""
Pack the cries for National Dex species #387-1025 into one file.

Input: a folder of one <STEM>.ogg per species/form (the Gen 9 pack's
Audio/SE/Cries). Output:
  assets/cries/cries.pak   every cry's Ogg bytes, back to back
  data/cries.lua           slot -> { offset, length } in that file

One file instead of 639: src/cry_art.lua reads cries.pak once and slices a
cry out when it plays. Ogg bytes are copied untouched. Output is
deterministic (species order, no timestamps).

A species' file is looked up as its sprite stem (--stems: data/dbk_data.lua's
`species` map, e.g. MIME_JR -> MIMEJR), then its own id, then the stem
without a form suffix (BASCULIN_2 -> BASCULIN). One with none is reported
and simply has no cry.

Usage:
    python tools/build_cries.py --cries <pack>/Audio/SE/Cries \
        --stems <g9-battle-sprites>/data/dbk_data.lua
"""

from __future__ import annotations

import argparse
import glob
import re
from pathlib import Path

import gen10

ROOT = Path(__file__).resolve().parent.parent
FIRST_DEX, LAST_DEX = 387, gen10.LAST_DEX   # #1026-1034: tools/gen10.py, each borrowing a cry
SLOT_OFFSET = 64
GEN12_FIRST, GEN12_LAST = 152, 386


def species_ids(payload: Path, first: int = FIRST_DEX, last: int = LAST_DEX) -> list[tuple[int, str]]:
    recs = []
    for path in sorted(glob.glob(str(payload / "[0-9]*.lua"))):
        text = Path(path).read_text(encoding="utf-8")
        for block in re.split(r"\n  \{", text):
            i = re.search(r'\bid = "([^"]+)"', block)
            d = re.search(r"\bdex = (\d+)", block)
            if i and d and first <= int(d.group(1)) <= last and "baseSpecies" not in block:
                recs.append((int(d.group(1)), i.group(1)))
    recs.sort()
    return recs


def stem_map(path: Path | None) -> dict[str, str]:
    if not path or not path.exists():
        return {}
    text = path.read_text(encoding="utf-8")
    section = re.search(r"species\s*=\s*\{(.*?)\n  \}", text, re.S)
    return dict(re.findall(r'\["([^"]+)"\]\s*=\s*"([^"]+)"', section.group(1) if section else text))


def form_rows(payload: Path) -> list[tuple[int, str, str]]:
    """(slot, id, base species id) for each alternate form in data/species/forms.lua."""
    path = payload / "forms.lua"
    if not path.exists():
        return []
    text = path.read_text(encoding="utf-8")
    rows = []
    for block in re.split(r"\n  \{", text):
        i = re.search(r'id = "([^"]+)"', block)
        sl = re.search(r"slot = (\d+)", block)
        b = re.search(r'baseSpecies = "([^"]+)"', block)
        if i and sl and b:
            rows.append((int(sl.group(1)), i.group(1), b.group(1)))
    return sorted(rows)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--cries", type=Path, required=True)
    ap.add_argument("--stems", type=Path, default=None)
    ap.add_argument("--payload", type=Path, default=ROOT / "data" / "species")
    ap.add_argument("--out", type=Path, default=ROOT)
    ap.add_argument("--gen12", action="store_true",
                    help="pack #152-386 for Red to Crystal (assets/cries/gen12.pak, data/gen12/cries.lua)")
    args = ap.parse_args()

    stems = stem_map(args.stems)
    have = {p.stem for p in args.cries.glob("*.ogg")}
    if args.gen12:
        payload = ROOT / "data" / "gen12" / "species" if args.payload == ROOT / "data" / "species" else args.payload
        species = species_ids(payload, GEN12_FIRST, GEN12_LAST)
        forms = []
        pak_name, index_rel = "gen12.pak", Path("data") / "gen12" / "cries.lua"
    else:
        species = species_ids(args.payload)
        forms = form_rows(args.payload)
        pak_name, index_rel = "cries.pak", Path("data") / "cries.lua"
    base_of = {sid: sid for _, sid in species}
    id_of = {dex: sid for dex, sid in species}

    blob = bytearray()
    placed: dict[str, tuple[int, int]] = {}      # file -> (offset, length): shared cries are stored once
    rows, missing = [], []
    # (the Generation X starters have no cry of their own: each plays the one tools/gen10.py names,
    # through the fallback a form takes to its base's; a real <ID>.ogg in the pack would win)
    wanted = [(gen10.slot_of(dex), sid, id_of[gen10.BY_DEX[dex]["cry"]]) if dex in gen10.BY_DEX
              else (dex + SLOT_OFFSET, sid, sid) for dex, sid in species]
    wanted += [(slot, fid, base) for slot, fid, base in forms]
    for slot, sid, base in wanted:
        stem = stems.get(sid)
        base_stem = stems.get(base)
        candidates = [stem, sid, re.sub(r"_\d+$", "", stem) if stem else None,
                      base_stem, base,                    # a form falls back to its base's cry
                      sid.replace("_", "")]               # HO_OH -> HOOH without --stems
        pick = next((c for c in candidates if c and c in have), None)
        if not pick:
            missing.append(sid)
            continue
        if pick not in placed:
            data = (args.cries / f"{pick}.ogg").read_bytes()
            placed[pick] = (len(blob), len(data))
            blob += data
        rows.append((slot, placed[pick][0], placed[pick][1], sid))

    pak = args.out / "assets" / "cries" / pak_name
    pak.parent.mkdir(parents=True, exist_ok=True)
    pak.write_bytes(bytes(blob))
    lines = [
        "-- Generated by tools/build_cries.py. Do not edit by hand; rerun the tool instead.",
        f"-- species slot (dex + 64{'' if args.gen12 else '; forms 1090+'}) -> {{ offset, length }} of its Ogg in assets/cries/{pak_name}.",
        "return {",
    ]
    lines += [f"  [{slot}] = {{ {off}, {ln} }}, -- {sid}" for slot, off, ln, sid in rows]
    lines += ["}", ""]
    (args.out / index_rel).write_text("\n".join(lines), encoding="utf-8")
    print(f"cries: {len(rows)}/{len(species) + len(forms)} ({len(forms)} forms), {len(blob)} bytes")
    if missing:
        print("no cry for: " + ", ".join(missing))


if __name__ == "__main__":
    main()
