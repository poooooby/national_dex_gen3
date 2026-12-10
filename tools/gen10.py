"""The Generation X starters (#1026-1034), written by hand.

They are not in PokeAPI: only the three first stages have been shown, and every number here
(stats, moves, sizes, Pokedex text) is made up for WoobleDex. This file is their one source.
build_species.API serves them as if PokeAPI had them (`serve`) and adds them where a list of
PokeAPI's names them (`amend`: /type/fairy), so every builder (build_species, build_gen12,
build_tms, build_abilities, build_types, build_cries) takes them through its usual path.

Slots: #1-1025 are dex + 64 (451..1089), but 1090 on belongs to the alternate forms
(tools/form_list.py, capped below 1300), so these nine sit at FIRST_SLOT + (dex - FIRST_DEX).
Append-only, like every slot: it is in player saves.

Cries: there are none, so each one plays another Pokemon's (`cry`, a National number whose cry
is in assets/cries/cries.pak); tools/build_cries.py points the slot at that cry.
"""

from __future__ import annotations

import copy
import re
import threading
from typing import Any

FIRST_DEX, LAST_DEX = 1026, 1034
FIRST_SLOT = 1301
BASE = "https://pokeapi.co/api/v2"
# a made-up evolution chain id per line, far past PokeAPI's
CHAIN_BASE = 90001
# the species whose PokeAPI records lend the fields not set here (Sprigatito's line)
TEMPLATE = (906, 907, 908)


def slot_of(dex: int) -> int:
    return FIRST_SLOT + (dex - FIRST_DEX)


# ------------------------------------------------------------------------------- the data

# stats: hp, attack, defense, special-attack, special-defense, speed. height in decimetres,
# weight in hectograms (PokeAPI's units). level: (level, move slug). evolves: (dex, level).
GRASS_TM = [
    "take-down", "protect", "facade", "substitute", "rest", "sleep-talk", "endure", "swift",
    "helping-hand", "sunny-day", "grass-knot", "magical-leaf", "bullet-seed", "seed-bomb",
    "energy-ball", "giga-drain", "solar-beam", "trailblaze", "grassy-glide", "grassy-terrain",
    "aerial-ace", "acrobatics", "u-turn", "roost", "swords-dance", "feather-dance", "agility",
    "mud-slap", "mud-shot", "dig", "bulldoze",
]
GRASS_TM_EVO = ["earthquake", "stomping-tantrum", "rock-slide", "rock-tomb", "drill-run",
                "brave-bird", "solar-blade", "scorching-sands"]
GRASS_TM_FINAL = ["hyper-beam", "giga-impact", "leaf-storm", "high-horsepower", "earth-power"]

FIRE_TM = [
    "take-down", "protect", "facade", "substitute", "rest", "sleep-talk", "endure",
    "helping-hand", "sunny-day", "flame-charge", "fire-fang", "flamethrower", "fire-blast",
    "will-o-wisp", "temper-flare", "overheat", "snarl", "play-rough", "psychic-fangs",
    "thunder-fang", "bulk-up", "crunch", "dig", "charm", "roar",
]
FIRE_TM_EVO = ["draining-kiss", "dazzling-gleam", "misty-terrain", "moonblast", "mystical-fire",
               "iron-head", "body-slam", "light-screen", "reflect"]
FIRE_TM_FINAL = ["hyper-beam", "giga-impact", "flare-blitz", "heat-wave", "iron-defense"]

WATER_TM = [
    "take-down", "protect", "facade", "substitute", "rest", "sleep-talk", "endure", "swift",
    "rain-dance", "water-pulse", "chilling-water", "surf", "waterfall", "liquidation",
    "hydro-pump", "flip-turn", "mud-shot", "icy-wind", "ice-beam", "acid-spray", "shadow-ball",
    "nasty-plot", "taunt", "bounce", "aqua-tail",
]
WATER_TM_EVO = ["psychic", "psyshock", "calm-mind", "light-screen", "reflect", "zen-headbutt",
                "future-sight", "trick", "blizzard", "brick-break"]
WATER_TM_FINAL = ["hyper-beam", "giga-impact", "focus-blast", "aura-sphere", "expanding-force"]

SPECIES: list[dict[str, Any]] = [
    # ---- Browt's line: Grass, then Grass / Ground
    {"dex": 1026, "slug": "browt", "name": "Browt", "genus": "Bean Chick Pokémon",
     "types": ["grass"], "stats": (50, 64, 50, 46, 45, 55), "height": 3, "weight": 35,
     "baseExp": 62, "shape": "wings", "color": "brown", "eggGroups": ["flying", "plant"],
     "abilities": ["overgrow"], "hidden": "chlorophyll", "cry": 722,
     "text": "It pecks at the soil all day long. The bean on its head sprouts a little more "
             "each time it basks in the sun.",
     "level": [(1, "tackle"), (1, "leer"), (1, "leafage"), (6, "quick-attack"), (9, "peck"),
               (12, "razor-leaf"), (15, "growth"), (19, "wing-attack"), (23, "seed-bomb"),
               (27, "agility"), (31, "energy-ball"), (35, "leaf-blade")],
     "machine": GRASS_TM, "egg": ["synthesis", "worry-seed", "endeavor", "dual-wingbeat"],
     "evolves": (1027, 16)},
    {"dex": 1027, "slug": "brumpeak", "name": "Brumpeak", "genus": "Sprout Fowl Pokémon",
     "types": ["grass", "ground"], "stats": (65, 82, 66, 56, 58, 78), "height": 8, "weight": 185,
     "baseExp": 144, "shape": "wings", "color": "brown", "eggGroups": ["flying", "plant"],
     "abilities": ["overgrow"], "hidden": "chlorophyll", "cry": 723,
     "text": "It digs burrows into hillsides and naps with only its leafy crest poking out. "
             "Its sharp beak can crack stone.",
     "level": [(1, "tackle"), (1, "leer"), (1, "leafage"), (6, "quick-attack"), (9, "peck"),
               (12, "razor-leaf"), (15, "growth"), (16, "mud-slap"), (20, "wing-attack"),
               (24, "seed-bomb"), (28, "bulldoze"), (32, "agility"), (36, "energy-ball"),
               (40, "leaf-blade"), (44, "dig")],
     "machine": GRASS_TM + GRASS_TM_EVO, "evolves": (1028, 36)},
    {"dex": 1028, "slug": "bushawk", "name": "Bushawk", "genus": "Thicket Hawk Pokémon",
     "types": ["grass", "ground"], "stats": (80, 112, 80, 70, 78, 110), "height": 16,
     "weight": 520, "baseExp": 265, "shape": "wings", "color": "brown",
     "eggGroups": ["flying", "plant"], "abilities": ["overgrow"], "hidden": "chlorophyll",
     "cry": 724,
     "text": "It hides in thickets and dives on prey from above. Its rooted talons grip the "
             "ground like anchors.",
     "level": [(1, "tackle"), (1, "leer"), (1, "leafage"), (6, "quick-attack"), (9, "peck"),
               (12, "razor-leaf"), (15, "growth"), (16, "mud-slap"), (20, "wing-attack"),
               (24, "seed-bomb"), (28, "bulldoze"), (32, "agility"), (36, "high-horsepower"),
               (38, "energy-ball"), (42, "leaf-blade"), (47, "brave-bird"), (52, "earthquake"),
               (58, "wood-hammer")],
     "machine": GRASS_TM + GRASS_TM_EVO + GRASS_TM_FINAL},
    # ---- Pombon's line: Fire, then Fire / Fairy
    {"dex": 1029, "slug": "pombon", "name": "Pombon", "genus": "Puppy Pokémon",
     "types": ["fire"], "stats": (58, 52, 55, 62, 48, 35), "height": 4, "weight": 67,
     "baseExp": 62, "shape": "quadruped", "color": "red", "eggGroups": ["ground", "fairy"],
     "abilities": ["blaze"], "hidden": "guard-dog", "cry": 926,
     "text": "It wags its fluffy tail to fan the embers on its back. When it is happy, little "
             "sparks pop out like confetti.",
     "level": [(1, "tackle"), (1, "tail-whip"), (1, "ember"), (6, "howl"), (9, "bite"),
               (12, "flame-charge"), (15, "roar"), (19, "fire-fang"), (23, "take-down"),
               (27, "flamethrower"), (31, "crunch"), (35, "flare-blitz")],
     "machine": FIRE_TM, "egg": ["yawn", "morning-sun", "burn-up", "raging-fury"],
     "evolves": (1030, 16)},
    {"dex": 1030, "slug": "bonshin", "name": "Bonshin", "genus": "Hearth Dog Pokémon",
     "types": ["fire", "fairy"], "stats": (75, 66, 72, 80, 65, 47), "height": 9, "weight": 320,
     "baseExp": 144, "shape": "quadruped", "color": "red", "eggGroups": ["ground", "fairy"],
     "abilities": ["blaze"], "hidden": "guard-dog", "cry": 927,
     "text": "The warm glow of its fur soothes anyone feeling down. It guards children like "
             "its own pups.",
     "level": [(1, "tackle"), (1, "tail-whip"), (1, "ember"), (6, "howl"), (9, "bite"),
               (12, "flame-charge"), (15, "roar"), (16, "fairy-wind"), (20, "fire-fang"),
               (24, "draining-kiss"), (28, "take-down"), (32, "flamethrower"), (36, "crunch"),
               (40, "play-rough"), (44, "flare-blitz")],
     "machine": FIRE_TM + FIRE_TM_EVO, "evolves": (1031, 36)},
    {"dex": 1031, "slug": "baronguard", "name": "Baronguard", "genus": "Noble Guard Pokémon",
     "types": ["fire", "fairy"], "stats": (95, 82, 100, 108, 90, 55), "height": 17,
     "weight": 1180, "baseExp": 265, "shape": "quadruped", "color": "red",
     "eggGroups": ["ground", "fairy"], "abilities": ["blaze"], "hidden": "guard-dog", "cry": 836,
     "text": "It stands watch over its home with noble pride. Its flames burn hottest when it "
             "protects the ones it loves.",
     "level": [(1, "tackle"), (1, "tail-whip"), (1, "ember"), (6, "howl"), (9, "bite"),
               (12, "flame-charge"), (15, "roar"), (16, "fairy-wind"), (20, "fire-fang"),
               (24, "draining-kiss"), (28, "take-down"), (32, "flamethrower"),
               (36, "dazzling-gleam"), (38, "crunch"), (42, "play-rough"), (47, "moonblast"),
               (52, "flare-blitz"), (58, "overheat")],
     "machine": FIRE_TM + FIRE_TM_EVO + FIRE_TM_FINAL},
    # ---- Gecqua's line: Water, then Water / Psychic
    {"dex": 1032, "slug": "gecqua", "name": "Gecqua", "genus": "Water Gecko Pokémon",
     "types": ["water"], "stats": (44, 45, 42, 66, 45, 68), "height": 3, "weight": 43,
     "baseExp": 62, "shape": "quadruped", "color": "blue", "eggGroups": ["water1", "ground"],
     "abilities": ["torrent"], "hidden": "prankster", "cry": 816,
     "text": "It clings to wet rocks by the shore. It shoots jets of water from its mouth to "
             "knock bugs off the leaves.",
     "level": [(1, "pound"), (1, "growl"), (1, "water-gun"), (6, "quick-attack"),
               (9, "water-pulse"), (12, "confuse-ray"), (15, "aqua-jet"), (19, "chilling-water"),
               (23, "swift"), (27, "bounce"), (31, "surf"), (35, "hydro-pump")],
     "machine": WATER_TM, "egg": ["aqua-ring", "haze", "mist", "life-dew"],
     "evolves": (1033, 16)},
    {"dex": 1033, "slug": "tailash", "name": "Tailash", "genus": "Lash Gecko Pokémon",
     "types": ["water", "psychic"], "stats": (58, 58, 54, 86, 58, 91), "height": 9,
     "weight": 196, "baseExp": 144, "shape": "upright", "color": "blue",
     "eggGroups": ["water1", "ground"], "abilities": ["torrent"], "hidden": "prankster",
     "cry": 817,
     "text": "It reads its foes' moves with psychic power, then strikes with its long, "
             "whiplike tail.",
     "level": [(1, "pound"), (1, "growl"), (1, "water-gun"), (6, "quick-attack"),
               (9, "water-pulse"), (12, "confuse-ray"), (15, "aqua-jet"), (16, "confusion"),
               (20, "chilling-water"), (24, "psybeam"), (28, "swift"), (32, "bounce"),
               (36, "surf"), (40, "psychic"), (44, "hydro-pump")],
     "machine": WATER_TM + WATER_TM_EVO, "evolves": (1034, 36)},
    {"dex": 1034, "slug": "shengong", "name": "Shengong", "genus": "Tide Sage Pokémon",
     "types": ["water", "psychic"], "stats": (74, 80, 68, 112, 80, 116), "height": 15,
     "weight": 465, "baseExp": 265, "shape": "humanoid", "color": "blue",
     "eggGroups": ["water1", "ground"], "abilities": ["torrent"], "hidden": "prankster",
     "cry": 818,
     "text": "It hones its inner energy by meditating under waterfalls. A wave of its hand "
             "bends a river's flow.",
     "level": [(1, "pound"), (1, "growl"), (1, "water-gun"), (6, "quick-attack"),
               (9, "water-pulse"), (12, "confuse-ray"), (15, "aqua-jet"), (16, "confusion"),
               (20, "chilling-water"), (24, "psybeam"), (28, "swift"), (32, "bounce"),
               (36, "psyshock"), (38, "surf"), (42, "calm-mind"), (47, "psychic"),
               (52, "hydro-pump"), (58, "future-sight")],
     "machine": WATER_TM + WATER_TM_EVO + WATER_TM_FINAL},
]

BY_DEX = {s["dex"]: s for s in SPECIES}
for _s in SPECIES:
    assert FIRST_DEX <= _s["dex"] <= LAST_DEX
    assert len(_s["stats"]) == 6
    _levels = [lv for lv, _ in _s["level"]]
    assert _levels == sorted(_levels), _s["slug"]
FAIRY_DEX = [s["dex"] for s in SPECIES if "fairy" in s["types"]]


def lines() -> list[list[int]]:
    """Each evolution line, first stage first."""
    out, seen = [], set()
    for s in SPECIES:
        if s["dex"] in seen:
            continue
        line, d = [], s["dex"]
        while d:
            line.append(d)
            seen.add(d)
            d = (BY_DEX[d].get("evolves") or (None,))[0]
        out.append(line)
    return out


# ---------------------------------------------------------------- PokeAPI-shaped records

TYPE_IDS = {"normal": 1, "fighting": 2, "flying": 3, "poison": 4, "ground": 5, "rock": 6,
            "bug": 7, "ghost": 8, "steel": 9, "fire": 10, "water": 11, "grass": 12,
            "electric": 13, "psychic": 14, "ice": 15, "dragon": 16, "dark": 17, "fairy": 18}
STAT_NAMES = ("hp", "attack", "defense", "special-attack", "special-defense", "speed")
VG = {"name": "scarlet-violet", "url": f"{BASE}/version-group/25/"}
EN = {"name": "en", "url": f"{BASE}/language/9/"}

_lock = threading.Lock()
_ids: dict[tuple[str, str], int] = {}


def _id(api: Any, kind: str, slug: str) -> int:
    """PokeAPI's id of a move / ability by its slug (cached by the API client)."""
    key = (kind, slug)
    with _lock:
        if key in _ids:
            return _ids[key]
    found = int(api.get(f"/{kind}/{slug}")["id"])
    with _lock:
        _ids[key] = found
    return found


def _ref(kind: str, slug: str, num: int) -> dict[str, str]:
    return {"name": slug, "url": f"{BASE}/{kind}/{num}/"}


def _line_of(dex: int) -> tuple[int, list[int]]:
    for n, line in enumerate(lines()):
        if dex in line:
            return n, line
    raise KeyError(dex)


def _stage(dex: int) -> int:
    return _line_of(dex)[1].index(dex)


def species_json(api: Any, dex: int) -> dict[str, Any]:
    s = BY_DEX[dex]
    data = copy.deepcopy(api.get(f"/pokemon-species/{TEMPLATE[_stage(dex)]}"))
    n, line = _line_of(dex)
    before = line[line.index(dex) - 1] if line.index(dex) else None
    data.update({
        "id": dex, "name": s["slug"], "order": dex,
        "names": [{"name": s["name"], "language": EN}],
        "genera": [{"genus": s["genus"], "language": EN}],
        "flavor_text_entries": [{"flavor_text": s["text"], "language": EN,
                                 "version": {"name": "scarlet", "url": f"{BASE}/version/40/"}}],
        "form_descriptions": [], "pal_park_encounters": [],
        "generation": {"name": "generation-x", "url": f"{BASE}/generation/10/"},
        "evolution_chain": {"url": f"{BASE}/evolution-chain/{CHAIN_BASE + n}/"},
        "evolves_from_species": _ref("pokemon-species", BY_DEX[before]["slug"], before) if before else None,
        "varieties": [{"is_default": True, "pokemon": _ref("pokemon", s["slug"], dex)}],
        "capture_rate": 45, "base_happiness": 50, "gender_rate": 1, "hatch_counter": 20,
        "growth_rate": {"name": "medium-slow", "url": f"{BASE}/growth-rate/4/"},
        "egg_groups": [{"name": g, "url": f"{BASE}/egg-group/{g}/"} for g in s["eggGroups"]],
        "is_legendary": False, "is_mythical": False, "is_baby": False,
        "has_gender_differences": False, "forms_switchable": False,
        "shape": {"name": s["shape"], "url": f"{BASE}/pokemon-shape/{s['shape']}/"},
        "color": {"name": s["color"], "url": f"{BASE}/pokemon-color/{s['color']}/"},
        "pokedex_numbers": [{"entry_number": dex,
                             "pokedex": {"name": "national", "url": f"{BASE}/pokedex/1/"}}],
    })
    return data


def _move(api: Any, slug: str, method: str, level: int, order: int | None) -> dict[str, Any]:
    return {"move": _ref("move", slug, _id(api, "move", slug)),
            "version_group_details": [{
                "level_learned_at": level, "version_group": VG, "order": order,
                "move_learn_method": {"name": method, "url": f"{BASE}/move-learn-method/0/"}}]}


def pokemon_json(api: Any, dex: int) -> dict[str, Any]:
    s = BY_DEX[dex]
    data = copy.deepcopy(api.get(f"/pokemon/{TEMPLATE[_stage(dex)]}"))
    abilities = [{"is_hidden": False, "slot": i + 1,
                  "ability": _ref("ability", a, _id(api, "ability", a))}
                 for i, a in enumerate(s["abilities"])]
    abilities.append({"is_hidden": True, "slot": 3,
                      "ability": _ref("ability", s["hidden"], _id(api, "ability", s["hidden"]))})
    # one entry per move, its ways of learning it together (PokeAPI's shape)
    moves: dict[str, dict[str, Any]] = {}
    for order, (lv, slug) in enumerate(s["level"], 1):
        m = moves.setdefault(slug, {"move": _ref("move", slug, _id(api, "move", slug)),
                                    "version_group_details": []})
        m["version_group_details"].append(_move(api, slug, "level-up", lv, order)["version_group_details"][0])
    # (egg moves: the whole line has them in PokeAPI; the first stage is the one bred)
    first = BY_DEX[_line_of(dex)[1][0]]
    for method, slugs in (("machine", s.get("machine", [])), ("egg", first.get("egg", []))):
        for slug in slugs:
            m = moves.setdefault(slug, {"move": _ref("move", slug, _id(api, "move", slug)),
                                        "version_group_details": []})
            m["version_group_details"].append(_move(api, slug, method, 0, None)["version_group_details"][0])
    data.update({
        "id": dex, "name": s["slug"], "order": dex, "is_default": True,
        "species": _ref("pokemon-species", s["slug"], dex),
        "forms": [_ref("pokemon-form", s["slug"], dex)],
        "abilities": abilities, "past_abilities": [], "past_types": [], "past_stats": [],
        "types": [{"slot": i + 1, "type": _ref("type", t, TYPE_IDS[t])} for i, t in enumerate(s["types"])],
        "stats": [{"base_stat": v, "effort": 0, "stat": {"name": k, "url": f"{BASE}/stat/{i + 1}/"}}
                  for i, (k, v) in enumerate(zip(STAT_NAMES, s["stats"]))],
        "moves": list(moves.values()),
        "height": s["height"], "weight": s["weight"], "base_experience": s["baseExp"],
        "game_indices": [], "held_items": [], "location_area_encounters": "",
        "sprites": {}, "cries": {},
    })
    return data


def chain_json(api: Any, n: int) -> dict[str, Any]:
    template = api.get(f"/evolution-chain/478")      # Sprigatito's, for its fields
    detail = copy.deepcopy(template["chain"]["evolves_to"][0]["evolution_details"][0])
    line = lines()[n]

    def node(i: int) -> dict[str, Any]:
        dex = line[i]
        here: dict[str, Any] = {"is_baby": False,
                                "species": _ref("pokemon-species", BY_DEX[dex]["slug"], dex),
                                "evolution_details": [], "evolves_to": []}
        if i:
            d = copy.deepcopy(detail)
            d["min_level"] = BY_DEX[line[i - 1]]["evolves"][1]
            here["evolution_details"] = [d]
        if i + 1 < len(line):
            here["evolves_to"] = [node(i + 1)]
        return here

    return {"id": CHAIN_BASE + n, "baby_trigger_item": None, "chain": node(0)}


# ------------------------------------------------------------------- the API client's hooks

_PATH = re.compile(r"/(pokemon-species|pokemon|evolution-chain)/(\d+)/?$")


def serve(api: Any, url: str) -> dict[str, Any] | None:
    """A record of ours for this PokeAPI URL, or None (ask PokeAPI)."""
    m = _PATH.search(url)
    if not m:
        return None
    kind, num = m.group(1), int(m.group(2))
    if kind == "evolution-chain":
        n = num - CHAIN_BASE
        return chain_json(api, n) if 0 <= n < len(lines()) else None
    if num not in BY_DEX:
        return None
    return species_json(api, num) if kind == "pokemon-species" else pokemon_json(api, num)


def amend(url: str, data: dict[str, Any]) -> dict[str, Any]:
    """PokeAPI's answer with ours added where it lists Pokemon: /type/fairy's."""
    if re.search(r"/type/(fairy|18)/?$", url) and isinstance(data.get("pokemon"), list):
        data = copy.deepcopy(data)
        have = {p["pokemon"]["url"] for p in data["pokemon"]}
        for dex in FAIRY_DEX:
            ref = _ref("pokemon", BY_DEX[dex]["slug"], dex)
            if ref["url"] not in have:
                data["pokemon"].append({"slot": BY_DEX[dex]["types"].index("fairy") + 1, "pokemon": ref})
    return data
