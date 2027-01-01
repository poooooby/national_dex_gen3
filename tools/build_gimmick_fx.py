#!/usr/bin/env python3
"""Pack the pictures and sounds of the Mega Evolution, Primal Reversion, Z-Move, Ultra Burst and
Terastallization scenes (src/gimmicks/scene.lua) into atlas pages and one sound file.

From Lucidious89's Deluxe Battle Kit (Mega, Primal, the shared burst / shine / pulse / particle /
skip button), its [DBK] Z-Power plugin (the Z-Move titles, particle, Ultra Burst icon and strobes,
the Z-Move / Ultra Burst buttons, Z-Move Title.ogg) and [DBK] Terastallization plugin (crystals,
pulse, icon, rainbow shine, the 19 type patterns, the Tera button and type icons); the Mega button
and Primal icons of Pokemon Essentials v21.1; the Anim sounds the scenes play, from the Gen 9 Move
Animation Project (all credited in README, CREDITS.md and LICENSE).

    python tools/build_gimmick_fx.py
        [--dbk <Deluxe Battle Kit v21.1>] [--essentials <Pokemon Essentials v21.1 ...>]
        [--tera <Terastallization.zip>] [--zpower <Z-Power.zip>] [--anims <Gen 9 Move Animation Project>]

Writes assets/gimmicks/{fx,ui,titles,patterns}_N.png (pages <= 1024 a side, 256 colours,
tools/ess_quant.py) and full_1.png (the burst, full colour), assets/gimmicks/sounds.ogg (whole oggs end to end, mono 22 kHz, the
EssAnims sound format) and data/gimmick_fx.lua (every picture's place, and where its cut sits in
the full Essentials picture, in Essentials pixels; every sound's bytes).

The solid black fade and letterbox bars are not pictures: the scene draws them as rectangles.
"""
from __future__ import annotations

import argparse
import io
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_ess_anims as EA  # noqa: E402  (pack_pages, convert_sound)

ROOT = Path(__file__).resolve().parent.parent
REF = ROOT.parent.parent / "1SpriteReferences"
RESEARCH = ROOT.parent.parent / "1Research"
DBK_PATH = "Graphics/Plugins/Deluxe Battle Kit/"
PAGE = 1024

# (name, source, file, scale, crop). source: dbk | essentials | tera | zpower. scale: atlas pixels
# per Essentials pixel (soft shapes drawn big keep half). crop False keeps the whole picture: the
# scenes cut it in quarters (setSrc) or need its full box.
FX = [
    ("mega_orb1", "dbk", DBK_PATH + "Mega/orb_1.png", 0.5, True),
    ("mega_orb2", "dbk", DBK_PATH + "Mega/orb_2.png", 0.5, True),
    ("mega_shine", "dbk", DBK_PATH + "Mega/shine.png", 0.5, True),
    ("mega_icon", "dbk", DBK_PATH + "Mega/icon.png", 1.0, True),
    ("primal_orb_GROUDON", "dbk", DBK_PATH + "Primal/orb_GROUDON.png", 0.5, True),
    ("primal_orb_KYOGRE", "dbk", DBK_PATH + "Primal/orb_KYOGRE.png", 0.5, True),
    ("primal_icon_GROUDON", "dbk", DBK_PATH + "Primal/icon_GROUDON.png", 0.5, True),
    ("primal_icon_KYOGRE", "dbk", DBK_PATH + "Primal/icon_KYOGRE.png", 0.5, True),
    ("shine", "dbk", DBK_PATH + "shine.png", 0.5, True),
    ("pulse", "dbk", DBK_PATH + "pulse.png", 1.0, False),
    ("particle", "dbk", DBK_PATH + "particle.png", 1.0, False),
    ("skip_button", "dbk", DBK_PATH + "skip_button.png", 1.0, False),
    ("z_particle", "zpower", DBK_PATH + "Z-Power/particle.png", 1.0, False),
    ("ultra_icon", "zpower", DBK_PATH + "Z-Power/ultra_icon.png", 0.5, True),
    ("ultra_strobes", "zpower", DBK_PATH + "Z-Power/ultra_strobes.png", 1.0, False),
    ("tera_crystal_1", "tera", DBK_PATH + "Tera/crystal_1.png", 0.5, True),
    ("tera_crystal_2", "tera", DBK_PATH + "Tera/crystal_2.png", 0.5, True),
    ("tera_crystal_3", "tera", DBK_PATH + "Tera/crystal_3.png", 0.5, True),
    ("tera_crystal_4", "tera", DBK_PATH + "Tera/crystal_4.png", 0.5, False),
    ("tera_icon", "tera", DBK_PATH + "Tera/icon.png", 0.5, True),
    ("tera_pulse", "tera", DBK_PATH + "Tera/pulse.png", 1.0, False),
    ("tera_shine", "tera", DBK_PATH + "Tera/shine.png", 0.5, True),
]
UI = [
    ("cursor_mega", "essentials", "Graphics/UI/Battle/cursor_mega.png", 1.0, False),
    ("cursor_zmove", "zpower", "Graphics/Plugins/Z-Power/cursor_zmove.png", 1.0, False),
    ("cursor_ultra", "zpower", "Graphics/Plugins/Z-Power/cursor_ultra.png", 1.0, False),
    ("cursor_tera", "tera", "Graphics/Plugins/Terastallization/cursor_tera.png", 1.0, False),
    ("icon_mega", "dbk", "Graphics/UI/Battle/icon_mega.png", 1.0, False),
    ("icon_primal_GROUDON", "essentials", "Graphics/UI/Battle/icon_primal_Groudon.png", 1.0, False),
    ("icon_primal_KYOGRE", "essentials", "Graphics/UI/Battle/icon_primal_Kyogre.png", 1.0, False),
    ("icon_ultra", "zpower", "Graphics/Plugins/Z-Power/icon_ultra.png", 1.0, False),
    ("icon_zcrystal", "zpower", "Graphics/UI/Party/icon_zcrystal.png", 1.0, False),
    ("tera_types", "tera", "Graphics/Plugins/Terastallization/tera_types.png", 1.0, False),
]
# a smooth full-screen gradient: 256 colours band it, so its page keeps full colour
FULL = [("burst", "dbk", DBK_PATH + "burst.png", 0.5, False)]
# the Z-Move titles: file stem -> data/gimmicks.lua's Z-Move id (stem = id without underscores)
TITLES_DIR = DBK_PATH + "Z-Power/Z-Titles/"
# the type patterns over a Terastallized Pokemon: 600x600, kept at a third
PATTERNS_DIR = "Graphics/Plugins/Terastallization/Patterns/"
PATTERN_SCALE = 1 / 3

# id -> (source, file, volume, pitch). "DX Power Up" is in no pack: the scenes play DX Action.
SOUNDS = {
    "DX Action": ("dbk", "Audio/SE/DX Action.ogg", 100, 100),
    "DX Action Button": ("dbk", "Audio/SE/DX Action Button.ogg", 100, 100),
    "Battle item": ("dbk", "Audio/SE/Battle item.ogg", 100, 100),
    "Z-Move Title": ("zpower", "Audio/SE/Z-Move Title.ogg", 100, 100),
    "Anim/Psych Up": ("anims", "Psych Up", 100, 100),
    "Anim/fog2": ("anims", "fog2", 100, 100),
    "Anim/Scary Face": ("anims", "Scary Face", 100, 100),
    "Anim/Wring Out@60": ("anims", "Wring Out", 100, 60),
    "Anim/Explosion": ("anims", "Explosion", 100, 100),
    "Anim/Saint7@90": ("anims", "Saint7", 100, 90),
    "Anim/Sword2@80": ("anims", "Sword2", 100, 80),
    "Anim/Earth1@80": ("anims", "Earth1", 100, 80),
    "Anim/Ice5@80": ("anims", "Ice5", 100, 80),
    "Anim/Crash@80": ("anims", "Crash", 100, 80),
}

# Essentials' pbGetTypeColors (DBK Animation Utilities): outline, background
TYPE_COLORS = {
    "NORMAL": ((216, 216, 192), (168, 168, 120)), "FIGHTING": ((240, 128, 48), (192, 48, 40)),
    "FLYING": ((200, 192, 248), (168, 144, 240)), "POISON": ((216, 128, 184), (160, 64, 160)),
    "GROUND": ((248, 248, 120), (224, 192, 104)), "ROCK": ((224, 192, 104), (184, 160, 56)),
    "BUG": ((216, 224, 48), (168, 184, 32)), "GHOST": ((168, 144, 240), (112, 88, 152)),
    "STEEL": ((216, 216, 192), (184, 184, 208)), "FIRE": ((248, 208, 48), (240, 128, 48)),
    "WATER": ((152, 216, 216), (104, 144, 240)), "GRASS": ((192, 248, 96), (120, 200, 80)),
    "ELECTRIC": ((248, 248, 120), (248, 208, 48)), "PSYCHIC": ((248, 192, 176), (248, 88, 136)),
    "ICE": ((208, 248, 232), (152, 216, 216)), "DRAGON": ((184, 160, 248), (112, 56, 248)),
    "DARK": ((168, 168, 120), (112, 88, 72)), "FAIRY": ((248, 216, 224), (240, 168, 176)),
    "STELLAR": ((255, 255, 255), (200, 200, 200)),
}


class Sources:
    def __init__(self, args):
        self.dirs = {"dbk": args.dbk, "essentials": args.essentials, "anims": args.anims}
        self.zips = {"tera": zipfile.ZipFile(args.tera), "zpower": zipfile.ZipFile(args.zpower)}

    def bytes(self, source: str, rel: str) -> bytes:
        if source in self.zips:
            z = self.zips[source]
            for name in z.namelist():
                if name.replace("\\", "/").endswith(rel):
                    return z.read(name)
            raise FileNotFoundError(f"{rel} in {source}")
        return (self.dirs[source] / rel).read_bytes()

    def image(self, source: str, rel: str) -> Image.Image:
        return Image.open(io.BytesIO(self.bytes(source, rel))).convert("RGBA")

    def names(self, source: str, folder: str) -> list[str]:
        z = self.zips[source]
        return sorted(n for n in z.namelist() if folder in n.replace("\\", "/") and n.lower().endswith(".png"))


def cell(name, im: Image.Image, scale: float, crop: bool):
    """-> (name, cut image, geometry): fw/fh the full picture and cx/cy the cut's top left in it,
    both in Essentials pixels; scale = atlas pixels per Essentials pixel."""
    fw, fh = im.size
    box = (im.getchannel("A").getbbox() if crop else None) or (0, 0, fw, fh)
    cut = im.crop(box)
    if scale != 1:
        cut = cut.resize((max(1, round(cut.width * scale)), max(1, round(cut.height * scale))), Image.LANCZOS)
    geo = {"fw": fw, "fh": fh, "cx": box[0], "cy": box[1], "cw": box[2] - box[0], "ch": box[3] - box[1],
           "scale": scale}
    return name, cut, geo


def zmove_ids() -> dict[str, str]:
    src = (ROOT / "data" / "gimmicks.lua").read_text(encoding="utf-8")
    ids = re.findall(r'\bid = "([A-Z0-9_]+)", full = ', src)
    return {i.replace("_", ""): i for i in ids}


def lua_str(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--dbk", type=Path, default=REF / "Deluxe Battle Kit v21.1")
    p.add_argument("--essentials", type=Path, default=REF / "Pokemon Essentials v21.1 2023-07-30")
    p.add_argument("--tera", type=Path, default=RESEARCH / "Terastallization.zip")
    p.add_argument("--zpower", type=Path, default=RESEARCH / "Z-Power.zip")
    p.add_argument("--anims", type=Path, default=REF / "Gen 9 Move Animation Project" / "Audio" / "SE" / "Anim")
    p.add_argument("--out", type=Path, default=ROOT / "assets" / "gimmicks")
    p.add_argument("--lua", type=Path, default=ROOT / "data" / "gimmick_fx.lua")
    args = p.parse_args()
    src = Sources(args)
    args.out.mkdir(parents=True, exist_ok=True)

    groups: dict[str, list] = {"fx": [], "ui": [], "titles": [], "patterns": [], "full": []}
    for name, s, rel, scale, crop in FX:
        groups["fx"].append(cell(name, src.image(s, rel), scale, crop))
    for name, s, rel, scale, crop in FULL:
        groups["full"].append(cell(name, src.image(s, rel), scale, crop))
    for name, s, rel, scale, crop in UI:
        groups["ui"].append(cell(name, src.image(s, rel), scale, crop))
    ids = zmove_ids()
    titles = {}
    for n in src.names("zpower", TITLES_DIR):
        stem = Path(n).stem
        zid = ids.get(stem)
        if not zid:
            print("title without a Z-Move here (skipped):", stem)
            continue
        titles[zid] = "title_" + zid
        groups["titles"].append(cell("title_" + zid, Image.open(io.BytesIO(src.zips["zpower"].read(n))).convert("RGBA"), 1.0, True))
    missing = sorted(set(ids.values()) - set(titles))
    if missing:
        print("Z-Moves without a title:", missing)
    for n in src.names("tera", PATTERNS_DIR):
        stem = Path(n).stem      # tera_pattern or tera_pattern_<TYPE>
        t = stem[len("tera_pattern_"):] if stem != "tera_pattern" else "PLAIN"
        im = Image.open(io.BytesIO(src.zips["tera"].read(n))).convert("RGBA")
        groups["patterns"].append(cell("pattern_" + t, im, PATTERN_SCALE, False))

    pages_out, cells_out = [], {}
    for group, items in groups.items():
        items.sort(key=lambda c: (-c[1].height, -c[1].width, c[0]))    # tallest first: tighter shelves
        sizes, places = EA.pack_pages([(k, im) for k, im, _ in items], PAGE)
        import ess_quant
        for n, (w, h) in enumerate(sizes):
            page = Image.new("RGBA", (max(1, w), max(1, h)), (0, 0, 0, 0))
            for k, im, _ in items:
                pg, x, y = places[k]
                if pg == n:
                    page.paste(im, (x, y))
            fname = f"{group}_{n + 1}.png"
            (page if group == "full" else ess_quant.quantize(page, 256)).save(args.out / fname, optimize=True)
            pages_out.append({"file": "assets/gimmicks/" + fname, "w": page.width, "h": page.height})
            for k, im, geo in items:
                pg, x, y = places[k]
                if pg == n:
                    cells_out[k] = dict(page=len(pages_out), x=x, y=y, w=im.width, h=im.height, **geo)

    # sounds: one file of whole oggs end to end
    blob = bytearray()
    sounds = {}
    with tempfile.TemporaryDirectory() as tmp:
        for sid, (s, rel, vol, pitch) in SOUNDS.items():
            if s == "anims":
                path = next((args.anims / (rel + ext) for ext in (".ogg", ".wav", ".mp3")
                             if (args.anims / (rel + ext)).exists()), None)
                if not path:
                    raise FileNotFoundError(rel)
            else:
                path = Path(tmp) / ("in_" + re.sub(r"\W", "_", sid) + ".ogg")
                path.write_bytes(src.bytes(s, rel))
            out = Path(tmp) / (re.sub(r"\W", "_", sid) + ".ogg")
            EA.convert_sound(path, out, vol, pitch)
            data = out.read_bytes()
            sounds[sid] = (len(blob), len(data))
            blob += data
    (args.out / "sounds.ogg").write_bytes(bytes(blob))

    L = [
        "-- Generated by tools/build_gimmick_fx.py from Lucidious89's Deluxe Battle Kit and its [DBK]",
        "-- Z-Power and [DBK] Terastallization plugins, Pokemon Essentials v21.1 and the Gen 9 Move",
        "-- Animation Project's sounds. Do not edit by hand.",
        "--",
        "-- cells: page (index into pages), x, y, w, h in the atlas; fw, fh the full Essentials picture",
        "-- and cx, cy, cw, ch the cut of it the atlas holds, in Essentials pixels; scale = atlas pixels",
        "-- per Essentials pixel. The fade and the letterbox bars are drawn as rectangles.",
        "return {",
        "  pages = {",
    ]
    for pg in pages_out:
        L.append(f'    {{ file = {lua_str(pg["file"])}, w = {pg["w"]}, h = {pg["h"]} }},')
    L.append("  },")
    L.append("  cells = {")
    for k in sorted(cells_out):
        c = cells_out[k]
        sc = ("%.6g" % c["scale"])
        L.append(f'    {k} = {{ page = {c["page"]}, x = {c["x"]}, y = {c["y"]}, w = {c["w"]}, h = {c["h"]}, '
                 f'fw = {c["fw"]}, fh = {c["fh"]}, cx = {c["cx"]}, cy = {c["cy"]}, cw = {c["cw"]}, ch = {c["ch"]}, scale = {sc} }},')
    L.append("  },")
    L.append("  -- Z-Move id -> its title card cell; the three drawn at the top of the screen")
    L.append("  titles = {")
    for zid in sorted(titles):
        L.append(f"    {zid} = {lua_str(titles[zid])},")
    L.append("  },")
    L.append("  upperTitles = { CATASTROPIKA = true, LETS_SNUGGLE_FOREVER = true },")
    L.append("  -- type -> { outline, background } (Essentials' pbGetTypeColors)")
    L.append("  typeColors = {")
    for t, (o, b) in TYPE_COLORS.items():
        L.append(f"    {t} = {{ {{ {o[0]}, {o[1]}, {o[2]} }}, {{ {b[0]}, {b[1]}, {b[2]} }} }},")
    L.append("  },")
    L.append('  soundFile = "assets/gimmicks/sounds.ogg",')
    L.append("  -- id -> { byte offset, length } in soundFile (an id's @N is the pitch it was recorded at)")
    L.append("  sounds = {")
    for sid in sorted(sounds):
        o, n = sounds[sid]
        L.append(f"    [{lua_str(sid)}] = {{ {o}, {n} }},")
    L.append("  },")
    L.append("}")
    args.lua.write_text("\n".join(L) + "\n", encoding="utf-8", newline="\n")
    total = sum(pg["w"] * pg["h"] for pg in pages_out)
    print(f"{len(cells_out)} pictures on {len(pages_out)} pages ({total} pixels), {len(sounds)} sounds "
          f"({len(blob)} bytes) -> {args.lua}")


if __name__ == "__main__":
    main()
