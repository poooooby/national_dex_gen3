#!/usr/bin/env python3
"""
Build data/gimmicks.lua and assets/items/gimmicks.png: what Mega Evolution, Primal Reversion,
Z-Moves (with Ultra Burst) and Terastallization need, for every game (2026-12-16).

  items    the key items (Mega Ring, Z-Ring, Tera Orb), the Mega Stones, the Red and Blue Orbs,
           the Z-Crystals and the Tera Shards. `index` is the same on Gold to Crystal and on
           FireRed to Emerald and is in players' Bags: APPEND-ONLY. An index already in the
           output is kept (as tools/build_abilities.py keeps ability ids); a new item takes the
           next free number of its range (RANGES).
  megas    each Mega form (tools/form_list.py LATE_FORMS): its base, the stone, and what else
           it needs (a form of the base, a gender, a move: Mega Rayquaza's Dragon Ascent)
  primals  Kyogre and Groudon: the orb
  ultra    Ultra Necrozma: from Dusk Mane or Dawn Wings, with Ultranecrozium Z
  zmoves   the Z-Moves, by National move number: the type ones (a crystal of the move's type
           turns any damaging move of that type into it) and the signature ones (crystal +
           species + base move)
  zpower   a damaging move's Z-Move power, by National move number
  zstatus  a status move's Z-Power effect, by National move number (boost or effect)
  tera     the Tera Shards' types, the forced Tera types, the Terastal forms

Sources (data, not shipped): Pokemon Showdown's items.ts / moves.ts at the commit build_api.py
pins (MIT), for the stones, the crystals, the Z-Move powers and the status Z-effects; the Gen 9
Pack's and Essentials' PBS for nothing but cross-checks; the icons from the Gen 9 Pack
(Graphics/Items) and Lucidious89's [DBK] Terastallization and [DBK] Z-Power plugins, copied
into the one icons folder (--to) and read from it (--icons) as <slug>.png.

    python tools/build_gimmicks.py --gen9 "<Gen 9 Pack>/Graphics/Items" \
        --tera "<1Research>/Terastallization.zip" --zpower "<1Research>/Z-Power.zip" \
        --to "../../1SpriteReferences/WoobleDex Item Icons"
    python tools/build_gimmicks.py      # data + atlas from the icons folder only
"""
from __future__ import annotations

import argparse
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from typing import Any

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_api as ba  # noqa: E402
import form_list  # noqa: E402
from build_items import ICON_SIZE, fit_cell  # noqa: E402

REF = ROOT.parent.parent / "1SpriteReferences"
RESEARCH = ROOT.parent.parent / "1Research"
ICONS_DIR = REF / "WoobleDex Item Icons"
OUT = ROOT / "data" / "gimmicks.lua"
ATLAS = ROOT / "assets" / "items" / "gimmicks.png"
COLS = 16

# index ranges, by kind (Gen 3's item cap is 65535; Gold's numbers follow these)
RANGES = {"key": (1700, 1709), "orb": (1710, 1719), "megaStone": (1720, 1849),
          "zCrystal": (1850, 1899), "teraShard": (1900, 1929)}

TYPES = ["NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL",
         "FIRE", "WATER", "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK", "FAIRY"]

# Showdown species names -> this mod's ids, where the plain rule (upper case, - -> _) is wrong
SPECIES_IDS = {
    "Necrozma-Dusk-Mane": "NECROZMA_DUSK", "Necrozma-Dawn-Wings": "NECROZMA_DAWN",
    "Meowstic": "MEOWSTIC", "Meowstic-F": "MEOWSTIC", "Tatsugiri": "TATSUGIRI",
    "Raichu-Alola": "RAICHU_ALOLA", "Mimikyu-Busted": "MIMIKYU_BUSTED", "Mimikyu": "MIMIKYU",
    "Floette-Eternal": "FLOETTE_ETERNAL", "Zygarde-Complete": "ZYGARDE_COMPLETE",
    "Magearna-Original": "MAGEARNA_ORIGINAL",
}
# a Mega's form id when Showdown's name does not give it by the plain rule
MEGA_IDS = {"Meowstic-M-Mega": "MEOWSTIC_MALE_MEGA", "Meowstic-F-Mega": "MEOWSTIC_FEMALE_MEGA"}
# what a Mega needs beside its stone, by form id
MEGA_NEEDS = {
    "MEOWSTIC_MALE_MEGA": {"gender": "M"}, "MEOWSTIC_FEMALE_MEGA": {"gender": "F"},
    "FLOETTE_MEGA": {"needForm": "FLOETTE_ETERNAL"}, "ZYGARDE_MEGA": {"needForm": "ZYGARDE_COMPLETE"},
    "MAGEARNA_MEGA": {"notForm": "MAGEARNA_ORIGINAL"}, "MAGEARNA_ORIGINAL_MEGA": {"needForm": "MAGEARNA_ORIGINAL"},
    "TATSUGIRI_CURLY_MEGA": {"notForm": ["TATSUGIRI_DROOPY", "TATSUGIRI_STRETCHY"]},
    "TATSUGIRI_DROOPY_MEGA": {"needForm": "TATSUGIRI_DROOPY"},
    "TATSUGIRI_STRETCHY_MEGA": {"needForm": "TATSUGIRI_STRETCHY"},
}
# the Megas that keep the Ability the Pokemon has (Legends: Z-A's data gives Mega Starmie Starmie's three)
KEEPS_ABILITY = {"STARMIE_MEGA"}
# a name longer than an item name may be (Gen 3: 14; Red to Crystal: 12)
NAMES = {"ULTRANECROZIUM_Z": "ULTRANECROZ Z"}
GEN2_NAMES = {
    "CHARIZARDITE_X": "CHARIZRDTE X", "CHARIZARDITE_Y": "CHARIZRDTE Y", "BLASTOISINITE": "BLASTOISNITE",
    "AERODACTYLITE": "AERODACTYLTE", "KANGASKHANITE": "KANGASKHANTE", "HOUNDOOMINITE": "HOUNDOOMNITE",
    "EELEKTROSSITE": "EELEKTROSSTE", "CHESNAUGHTITE": "CHESNAUGHTTE", "SCOVILLAINITE": "SCOVILLAINTE",
    "TATSUGIRINITE": "TATSUGIRINTE", "MEWTWONITE_X": "MEWTWONITE X", "MEWTWONITE_Y": "MEWTWONITE Y",
    "GARCHOMPITE_Z": "GARCHMPITE Z", "LUCARIONITE_Z": "LUCARIONTE Z", "VICTREEBELITE": "VICTREEBELTE",
    "RAICHUNITE_X": "RAICHUNITE X", "RAICHUNITE_Y": "RAICHUNITE Y", "ULTRANECROZIUM_Z": "ULTRANECRO Z",
    "FIGHTINIUM_Z": "FIGHTINIUM Z", "MARSHADIUM_Z": "MARSHADIUM Z", "ALORAICHIUM_Z": "ALORAICHUM Z",
    "FIGHTING_SHARD": "FIGHT. SHARD", "ELECTRIC_SHARD": "ELECTR.SHARD", "PSYCHIC_SHARD": "PSYCH. SHARD",
    "STELLAR_SHARD": "STELLR SHARD", "GROUND_SHARD": "GROUND SHARD", "POISON_SHARD": "POISON SHARD",
    "DRAGON_SHARD": "DRAGON SHARD",
}
# Z-Move names as the game shows them (Gen 3's move names fit 12 letters)
ZMOVE_NAMES = {
    "BREAKNECK_BLITZ": "BRKNCK BLITZ", "ALL_OUT_PUMMELING": "ALLOUTPUMMEL", "SUPERSONIC_SKYSTRIKE": "SUPRSNC SKY",
    "ACID_DOWNPOUR": "ACIDDOWNPOUR", "TECTONIC_RAGE": "TECTONICRAGE", "CONTINENTAL_CRUSH": "CONTNTLCRUSH",
    "SAVAGE_SPIN_OUT": "SAVAGESPINOT", "NEVER_ENDING_NIGHTMARE": "ENDLSNIGHTMR", "CORKSCREW_CRASH": "CORKSCRWCRSH",
    "INFERNO_OVERDRIVE": "INFERNO DRV", "HYDRO_VORTEX": "HYDRO VORTEX", "BLOOM_DOOM": "BLOOM DOOM",
    "GIGAVOLT_HAVOC": "GIGAVLTHAVOC", "SHATTERED_PSYCHE": "SHATTERPSYCH", "SUBZERO_SLAMMER": "SUBZERO SLAM",
    "DEVASTATING_DRAKE": "DEVASTDRAKE", "BLACK_HOLE_ECLIPSE": "BLKHOLECLPSE", "TWINKLE_TACKLE": "TWINKLETACKL",
    "CATASTROPIKA": "CATASTROPIKA", "SINISTER_ARROW_RAID": "SINISTR ARRW", "MALICIOUS_MOONSAULT": "MALICS MOON",
    "OCEANIC_OPERETTA": "OCEANIC OPRA", "GUARDIAN_OF_ALOLA": "GUARDIANALOL", "SOUL_STEALING_7_STAR_STRIKE": "7-STAR STRKE",
    "STOKED_SPARKSURFER": "SPARKSURFER", "PULVERIZING_PANCAKE": "PULVRZPNCAKE", "EXTREME_EVOBOOST": "EXTRMEVOBOST",
    "GENESIS_SUPERNOVA": "GENESISSUPNV", "LIGHT_THAT_BURNS_THE_SKY": "LIGHTBRNSSKY",
    "SEARING_SUNRAZE_SMASH": "SUNRAZESMASH", "MENACING_MOONRAZE_MAELSTROM": "MOONRAZEMLST",
    "LETS_SNUGGLE_FOREVER": "SNUGGLEFORVR", "SPLINTERED_STORMSHARDS": "STORMSHARDS",
    "CLANGOROUS_SOULBLAZE": "CLANGSOULBLZ", "10000000_VOLT_THUNDERBOLT": "10MVOLTTHBLT",
}
# left out on purpose: Pikashunium Z (10,000,000 Volt Thunderbolt) is for the cap Pikachu, which
# these games do not have, and the animation pack has no animation for it
SKIP_CRYSTALS = {"pikashuniumz"}
SKIP_ZMOVES = {"10000000voltthunderbolt"}

# prices (the main games sell none of these)
PRICE = {"key": 0, "orb": 30000, "megaStone": 10000, "legendStone": 30000, "zCrystal": 10000,
         "zSignature": 20000, "teraShard": 500}
LEGEND_STONES = {"MEWTWONITE_X", "MEWTWONITE_Y", "LATIASITE", "LATIOSITE", "DIANCITE", "HEATRANITE",
                 "DARKRANITE", "ZYGARDITE", "MAGEARNITE", "ZERAORITE"}


def ident(name: str) -> str:
    """'Charizardite X' -> 'CHARIZARDITE_X', "Let's Snuggle Forever" -> 'LETS_SNUGGLE_FOREVER'."""
    s = name.replace("'", "").replace("’", "").replace(",", "").replace(".", "")
    return re.sub(r"[^A-Z0-9]+", "_", s.upper()).strip("_")


def species_id(name: str) -> str:
    return SPECIES_IDS.get(name) or ident(name)


def lines_ok(text: str, width: int, rows: int) -> bool:
    parts = text.split("\n")
    return len(parts) <= rows and all(len(p) <= width for p in parts)


def wrap(words: str, width: int) -> list[str]:
    out, cur = [], ""
    for w in words.split():
        if cur and len(cur) + 1 + len(w) > width:
            out.append(cur)
            cur = w
        else:
            cur = (cur + " " + w) if cur else w
    if cur:
        out.append(cur)
    return out


def gen3_desc(words: str) -> str:
    out = wrap(words, 18)
    assert len(out) <= 3, (words, out)
    return "\n".join(out)


def gen2_desc(words: str) -> str:
    out = wrap(words.replace("POKeMON", "POKéMON"), 18)
    assert len(out) <= 2, (words, out)
    return "<NEXT>".join(out)


# ------------------------------------------------------------------------------- Showdown

def showdown(cache: Path) -> tuple[dict, dict]:
    items = ba.showdown_blocks(ba.showdown_file(cache, "items"))
    moves = ba.showdown_blocks(ba.showdown_file(cache, "moves"))
    return items, moves


def field(lines: list[str], key: str) -> Any:
    got = ba.block_fields(lines, {key})
    return got.get(key)


def raw_field(lines: list[str], key: str) -> str | None:
    """A field's text as written (an object over one or several lines)."""
    text = "\n".join(lines)
    m = re.search(r"^\t\t" + key + r": (\{.*?\}|[^\n]*),?$", text, re.M | re.S)
    return m.group(1) if m else None


def move_table(moves: dict) -> dict[str, dict]:
    """Showdown move id -> num, name, type, category, basePower, zMove (power or effect), isZ."""
    out = {}
    for mid, lines in moves.items():
        f = ba.block_fields(lines, {"num", "name", "type", "category", "basePower", "isZ", "isNonstandard"})
        if "num" not in f:
            continue
        z = raw_field(lines, "zMove")
        zinfo: dict[str, Any] = {}
        if z:
            bp = re.search(r"basePower: (\d+)", z)
            ef = re.search(r"effect: '(\w+)'", z)
            bo = re.search(r"boost: \{([^}]*)\}", z)
            if bp:
                zinfo["power"] = int(bp.group(1))
            if ef:
                zinfo["effect"] = ef.group(1)
            if bo:
                zinfo["boost"] = {k: int(v) for k, v in re.findall(r"(\w+): (-?\d+)", bo.group(1))}
        out[mid] = {**f, "z": zinfo}
    return out


def z_power(base: int) -> int:
    """The Z-Move power for a base power (the table every Z-Move follows unless it names one)."""
    for top, power in ((55, 100), (65, 120), (75, 140), (85, 160), (95, 175), (100, 180),
                       (110, 185), (125, 190), (130, 195)):
        if base <= top:
            return power
    return 200


# ------------------------------------------------------------------------------- the data

def existing_indices(path: Path) -> dict[str, int]:
    if not path.exists():
        return {}
    text = path.read_text(encoding="utf-8")
    return {m.group(1): int(m.group(2)) for m in re.finditer(r'id = "([A-Z0-9_]+)", [^\n]*?index = (\d+)', text)}


def build(cache: Path) -> dict[str, Any]:
    items_sd, moves_sd = showdown(cache)
    moves = move_table(moves_sd)
    by_name = {m["name"]: m for m in moves.values()}
    late = {f[0] for f in form_list.LATE_FORMS}
    names = species_names()

    items: list[dict[str, Any]] = []

    def item(kind: str, iid: str, name: str, words: str, gen2words: str, **extra) -> dict[str, Any]:
        n = NAMES.get(iid, name.upper())
        assert len(n) <= 14, (iid, n)
        g2 = GEN2_NAMES.get(iid) or (n if len(n) <= 12 else None)
        assert g2 and len(g2) <= 12, (iid, n, g2)
        price_kind = "legendStone" if iid in LEGEND_STONES else extra.pop("priceKind", kind)
        it = {"id": iid, "slug": iid.lower().replace("_", "-"), "name": n, "gen2Name": g2, "kind": kind,
              "price": PRICE[price_kind], "description": gen3_desc(words), "gen2Description": gen2_desc(gen2words)}
        it.update(extra)
        items.append(it)
        return it

    # key items
    item("key", "MEGA_RING", "Mega Ring", "Lets a POKeMON holding a MEGA STONE MEGA EVOLVE.",
         "Lets a POKéMON Mega Evolve.", icon_src=("gen9", "MEGARING"))
    item("key", "Z_RING", "Z-Ring", "Unlocks the Z-POWER of a held Z-CRYSTAL.",
         "Lets a POKéMON use Z-POWER.", icon_src=("zpower", "ZRING"))
    item("key", "TERA_ORB", "Tera Orb", "Lets a POKeMON TERASTALLIZE once in a battle.",
         "Lets a POKéMON Terastallize.", icon_src=("tera", "TERAORB"))
    # Primal orbs
    primals = []
    for orb, species, form in (("RED_ORB", "GROUDON", "GROUDON_PRIMAL"), ("BLUE_ORB", "KYOGRE", "KYOGRE_PRIMAL")):
        nm = "Red Orb" if orb == "RED_ORB" else "Blue Orb"
        item("orb", orb, nm, f"{species} holds it to return to its PRIMAL form.",
             f"{species} holds it to revert.", icon_src=("gen9", orb.replace("_", "")))
        primals.append({"form": form, "base": species, "orb": orb})

    # Mega Stones (Showdown's megaStone maps), in the order of the forms they give
    megas = []
    stone_items: dict[str, dict] = {}
    for sid, lines in items_sd.items():
        f = ba.block_fields(lines, {"name", "num"})
        ms = raw_field(lines, "megaStone")
        if not ms or "name" not in f:
            continue
        pairs = re.findall(r'"([^"]+)": "([^"]+)"', ms)
        for base_name, mega_name in pairs:
            fid = MEGA_IDS.get(mega_name) or ident(mega_name)
            if fid not in late:
                continue
            iid = ident(f["name"])
            base = species_id(base_name).split("_")[0] if fid not in MEGA_NEEDS else fid.split("_")[0]
            row = {"form": fid, "base": base, "stone": iid}
            row.update(MEGA_NEEDS.get(fid, {}))
            if fid in KEEPS_ABILITY:
                row["keepsAbility"] = True
            megas.append(row)
            if iid not in stone_items:
                stone_items[iid] = {"name": f["name"], "base": base}
    order = {f[0]: i for i, f in enumerate(form_list.LATE_FORMS)}
    megas.sort(key=lambda r: order[r["form"]])
    megas.append({"form": "RAYQUAZA_MEGA", "base": "RAYQUAZA", "move": moves["dragonascent"]["num"], "message": "wish"})
    megas.sort(key=lambda r: order[r["form"]])
    missing = [f[0] for f in form_list.LATE_FORMS if "_MEGA" in f[0] and f[0] not in {m["form"] for m in megas}]
    assert not missing, missing
    seen = set()
    for m in megas:
        iid = m.get("stone")
        if not iid or iid in seen:
            continue
        seen.add(iid)
        base = stone_items[iid]["base"]
        shown = names.get(base, base)
        item("megaStone", iid, stone_items[iid]["name"], f"{shown} holds it to MEGA EVOLVE in battle.",
             f"Lets {shown} Mega Evolve.", icon_src=("gen9", iid.replace("_", "")))

    # Z-Crystals and the Z-Moves
    zmoves, crystals = [], []
    for sid, lines in items_sd.items():
        if sid in SKIP_CRYSTALS:
            continue
        f = ba.block_fields(lines, {"name", "zMove", "zMoveType", "zMoveFrom", "itemUser"})
        if "zMove" not in f:
            continue
        iid = ident(f["name"])
        crystals.append((iid, f))
    crystals.sort(key=lambda c: (c[1].get("zMove") is not True, TYPES.index(c[1]["zMoveType"].upper())
                                 if c[1].get("zMoveType") else 99, c[0]))
    type_zmove = {}
    for mid, m in moves.items():
        if m.get("isZ") and m.get("category") != "Status" and mid not in SKIP_ZMOVES:
            pass
    for mid, m in moves.items():
        isz = m.get("isZ")
        if not isz or mid in SKIP_ZMOVES:
            continue
        zmoves.append({"num": m["num"], "id": ident(m["name"]), "full": m["name"], "type": m["type"].upper(),
                       "category": m["category"].lower(), "crystal": ident(items_sd[isz] and ba.block_fields(items_sd[isz], {"name"})["name"]),
                       "power": m.get("basePower") or 0})
    for z in zmoves:
        z["name"] = ZMOVE_NAMES[z["id"]]
        assert len(z["name"]) <= 12, z
    zmoves.sort(key=lambda z: z["num"])
    for iid, f in crystals:
        if f.get("zMove") is True:
            t = f["zMoveType"].upper()
            z = next(z for z in zmoves if z["crystal"] == iid)
            type_zmove[t] = z["num"]
            item("zCrystal", iid, f["name"], f"Held, it makes {t} moves Z-MOVES.",
                 f"Makes {t} moves Z-MOVES.", type=t, zmove=z["num"],
                 icon_src=("zpower", iid.replace("_", "")))
        else:
            target = by_name[f["zMove"]]
            base_move = by_name[f["zMoveFrom"]]
            users = [species_id(u) for u in f.get("itemUser", [])]
            shown = names.get(users[0].split("_")[0], users[0].split("_")[0]) if users else "a POKeMON"
            item("zCrystal", iid, f["name"], f"{shown} holds it to make {base_move['name'].upper()} a Z-MOVE.",
                 f"{shown}'s own Z-MOVE crystal.", priceKind="zSignature", zmove=target["num"],
                 move=base_move["num"], users=users, icon_src=("zpower", iid.replace("_", "")))

    # Ultra Burst
    ultra = {"form": "NECROZMA_ULTRA", "from": ["NECROZMA_DUSK", "NECROZMA_DAWN"], "item": "ULTRANECROZIUM_Z"}

    # Z-Move power and the status Z-effects, by National move number
    zpower, zstatus = {}, {}
    for mid, m in moves.items():
        if m.get("isZ") or "num" not in m or m["num"] <= 0 or m["num"] > 1000:
            continue
        if m.get("category") == "Status":
            z = m["z"]
            if z.get("boost") or z.get("effect"):
                zstatus[m["num"]] = {k: v for k, v in z.items() if k in ("boost", "effect")}
        else:
            zpower[m["num"]] = m["z"].get("power") or z_power(m.get("basePower") or 0)

    # Tera Shards (the Terastallization plugin's items: Showdown has none)
    tera_types = TYPES + ["STELLAR"]
    for t in tera_types:
        iid = f"{t}_SHARD"
        nm = f"{t.capitalize()} Shard"
        item("teraShard", iid, nm, f"50 make {t} a POKeMON's TERA TYPE.",
             f"50 make {t} a TERA TYPE.",
             type=t, icon_src=("tera", f"{t}TERASHARD"))

    tera = {
        "shardsNeeded": 50,
        "types": tera_types,
        # a species whose Tera Type is always one (no shards change it)
        "forced": {"OGERPON": "GRASS", "OGERPON_WELLSPRING_MASK": "WATER", "OGERPON_HEARTHFLAME_MASK": "FIRE",
                   "OGERPON_CORNERSTONE_MASK": "ROCK", "TERAPAGOS": "STELLAR", "TERAPAGOS_TERASTAL": "STELLAR"},
        # what Terastallizing turns a form into
        "forms": {"OGERPON": "OGERPON_TERA", "OGERPON_WELLSPRING_MASK": "OGERPON_WELLSPRING_MASK_TERA",
                  "OGERPON_HEARTHFLAME_MASK": "OGERPON_HEARTHFLAME_MASK_TERA",
                  "OGERPON_CORNERSTONE_MASK": "OGERPON_CORNERSTONE_MASK_TERA",
                  "TERAPAGOS_TERASTAL": "TERAPAGOS_STELLAR", "TERAPAGOS": "TERAPAGOS_STELLAR"},
        # Embody Aspect's stat, by Terastal form
        "aspect": {"OGERPON_TERA": "speed", "OGERPON_WELLSPRING_MASK_TERA": "spDef",
                   "OGERPON_HEARTHFLAME_MASK_TERA": "attack", "OGERPON_CORNERSTONE_MASK_TERA": "defense"},
        "teraBlast": moves["terablast"]["num"],
    }

    # indices: kept, else the next free in the kind's range
    keep = existing_indices(OUT)
    used = set(keep.values())
    for it in items:
        lo, hi = RANGES[it["kind"]]
        if it["id"] in keep:
            it["index"] = keep[it["id"]]
            continue
        n = lo
        while n in used:
            n += 1
        assert n <= hi, (it["id"], "range full")
        it["index"] = n
        used.add(n)
    items.sort(key=lambda it: it["index"])
    for cell, it in enumerate(items):
        it["icon"] = cell
    return {"items": items, "megas": megas, "primals": primals, "ultra": ultra,
            "zmoves": zmoves, "typeZMoves": type_zmove, "zpower": zpower, "zstatus": zstatus,
            "tera": tera, "moves": {"dragonAscent": moves["dragonascent"]["num"],
                                    "photonGeyser": moves["photongeyser"]["num"]}}


def species_names() -> dict[str, str]:
    """Species id -> its name in the game (ours from data/species, the cart's as their ids)."""
    out = {}
    for p in (ROOT / "data" / "species").glob("*.lua"):
        for m in re.finditer(r'\{ id = "([A-Z0-9_]+)", name = "([^"]+)"', p.read_text(encoding="utf-8")):
            out.setdefault(m.group(1), m.group(2))
    return out


# ------------------------------------------------------------------------------- output

def lua(v: Any) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, (list, tuple)):
        return "{ " + ", ".join(lua(x) for x in v) + " }"
    if isinstance(v, dict):
        parts = []
        for k, x in v.items():
            key = k if isinstance(k, str) and re.match(r"^[A-Za-z_]\w*$", k) else f"[{lua(k)}]"
            parts.append(f"{key} = {lua(x)}")
        return "{ " + ", ".join(parts) + " }"
    raise TypeError(type(v))


def write(data: dict[str, Any], path: Path) -> None:
    out = [
        "-- Generated by tools/build_gimmicks.py. Do not edit by hand.",
        "-- Mega Evolution, Primal Reversion, Z-Moves (Ultra Burst) and Terastallization, on every game.",
        "-- items: index is in players' Bags (append-only; the same on Gold to Crystal); icon = its cell",
        "-- in assets/items/gimmicks.png (24 x 24, 16 a row). Moves are by National number throughout.",
        "return {",
        "  items = {",
    ]
    for it in data["items"]:
        row = {k: v for k, v in it.items() if k != "icon_src"}
        out.append("    " + lua(row) + ",")
    out.append("  },")
    for key in ("megas", "primals", "zmoves"):
        out.append(f"  {key} = {{")
        for r in data[key]:
            out.append("    " + lua(r) + ",")
        out.append("  },")
    out.append("  ultra = " + lua(data["ultra"]) + ",")
    out.append("  typeZMoves = " + lua(data["typeZMoves"]) + ",")
    out.append("  moves = " + lua(data["moves"]) + ",")
    out.append("  tera = " + lua(data["tera"]) + ",")
    for key in ("zpower", "zstatus"):
        out.append(f"  {key} = {{")
        rows = sorted(data[key].items())
        for n in range(0, len(rows), 8):
            out.append("    " + " ".join(f"[{k}] = {lua(v)}," for k, v in rows[n:n + 8]))
        out.append("  },")
    out.append("}")
    path.write_text("\n".join(out) + "\n", encoding="utf-8")


# ------------------------------------------------------------------------------- icons

def source_image(src: tuple[str, str], args) -> Image.Image | None:
    where, stem = src
    if where == "gen9":
        p = args.gen9 / f"{stem}.png"
        return Image.open(p).convert("RGBA") if p.exists() else None
    zpath = args.tera if where == "tera" else args.zpower
    with zipfile.ZipFile(zpath) as z:
        name = f"Graphics/Items/{stem}.png"
        if name not in z.namelist():
            return None
        return Image.open(io.BytesIO(z.read(name))).convert("RGBA")


def icons(data: dict[str, Any], args) -> None:
    missing = []
    if args.to:
        args.to.mkdir(parents=True, exist_ok=True)
        for it in data["items"]:
            img = source_image(it["icon_src"], args)
            if img is None:
                missing.append(it["id"])
                continue
            img.save(args.to / f"{it['slug']}.png")
    rows = (len(data["items"]) + COLS - 1) // COLS
    sheet = Image.new("RGBA", (COLS * ICON_SIZE, rows * ICON_SIZE), (0, 0, 0, 0))
    for it in data["items"]:
        p = args.icons / f"{it['slug']}.png"
        if not p.exists():
            missing.append(it["id"])
            continue
        cell = fit_cell(Image.open(p).convert("RGBA"))
        sheet.paste(cell, ((it["icon"] % COLS) * ICON_SIZE, (it["icon"] // COLS) * ICON_SIZE))
    ATLAS.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(ATLAS, optimize=True)
    if missing:
        print("no icon:", ", ".join(sorted(set(missing))))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--cache", type=Path, default=ROOT / "tools" / ".cache")
    ap.add_argument("--gen9", type=Path, default=REF / "Gen 9 Pack" / "Graphics" / "Items")
    ap.add_argument("--tera", type=Path, default=RESEARCH / "Terastallization.zip")
    ap.add_argument("--zpower", type=Path, default=RESEARCH / "Z-Power.zip")
    ap.add_argument("--to", type=Path, default=None, help="copy the source icons into this folder first")
    ap.add_argument("--icons", type=Path, default=ICONS_DIR)
    args = ap.parse_args()
    data = build(args.cache)
    write(data, OUT)
    icons(data, args)
    kinds: dict[str, int] = {}
    for it in data["items"]:
        kinds[it["kind"]] = kinds.get(it["kind"], 0) + 1
    print(f"{len(data['items'])} items {kinds}, {len(data['megas'])} Megas, {len(data['zmoves'])} Z-Moves, "
          f"{len(data['zpower'])} Z powers, {len(data['zstatus'])} status Z-effects -> {OUT}")


if __name__ == "__main__":
    main()
