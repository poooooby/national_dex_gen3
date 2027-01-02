"""Where PokeAPI differs from the newest game a species is in (Scarlet / Violet; Legends: Z-A for its Megas).

build_species.API passes every answer through `amend`, so each builder (build_species, build_gen12,
build_api, build_modern_learnsets) works from the corrected record. Checked against the games' own
tables. Only what the games hold belongs here; what this mod changes on purpose stays in the builders.
"""

from __future__ import annotations

import copy
import re
from typing import Any, Callable

BASE = "https://pokeapi.co/api/v2"
NEWEST = "scarlet-violet"

# dex: fields of /pokemon-species
SPECIES: dict[int, dict[str, Any]] = {
    384: {"capture_rate": 3},      # Rayquaza
    550: {"capture_rate": 190},    # Basculin
    789: {"capture_rate": 3},      # Cosmog
    790: {"capture_rate": 3},      # Cosmoem
    791: {"capture_rate": 3},      # Solgaleo
    792: {"capture_rate": 3},      # Lunala
    800: {"capture_rate": 3},      # Necrozma
    899: {"capture_rate": 45},     # Wyrdeer
    900: {"capture_rate": 15},     # Kleavor
    901: {"capture_rate": 20},     # Ursaluna
    902: {"capture_rate": 45},     # Basculegion
    903: {"capture_rate": 20},     # Sneasler
    904: {"capture_rate": 45},     # Overqwil
    1011: {"growth_rate": "slow-then-very-fast"},                  # Dipplin
    1012: {"growth_rate": "medium", "hatch_counter": 20},          # Poltchageist
    1013: {"growth_rate": "medium", "hatch_counter": 20},          # Sinistcha
}

# /pokemon id: level-up moves its newest list lacks, (level, move slug, move id)
LEVEL_UP: dict[int, list[tuple[int, str, int]]] = {
    164: [(15, "defog", 432)],       # Noctowl
    692: [(5, "vice-grip", 11)],     # Clauncher
    693: [(1, "vice-grip", 11)],     # Clawitzer
    739: [(1, "vice-grip", 11)],     # Crabrawler
    895: [(1, "vice-grip", 11)],     # Regidrago
    950: [(1, "vice-grip", 11)],     # Klawf
}

# /pokemon id: level-up moves its newest list has and the game doesn't, (level, move id)
NOT_LEVEL_UP: dict[int, list[tuple[int, int]]] = {
    10238: [(28, 180)],              # Hisuian Zorua: Spite
}

# /pokemon id: base stats
STATS: dict[int, dict[str, int]] = {
    10280: {"attack": 140},         # Mega Starmie: Legends: Z-A's (PokeAPI has Pokemon Champions' 100)
}

# /pokemon id: the /pokemon id whose Abilities it has
ABILITIES_OF: dict[int, int] = {
    10280: 121,         # Mega Starmie: Starmie's, as in Legends: Z-A's data (PokeAPI has Champions' Huge Power)
}


def _level_up(detail: dict[str, Any]) -> bool:
    return detail["move_learn_method"]["name"] == "level-up" and detail["version_group"]["name"] == NEWEST


def amend(url: str, data: dict[str, Any], get: Callable[[str], dict[str, Any]]) -> dict[str, Any]:
    """PokeAPI's answer to `url`, corrected ; `get(url)` fetches another record."""
    m = re.search(r"/pokemon-species/(\d+)/?$", url)
    if m and int(m.group(1)) in SPECIES:
        data = copy.deepcopy(data)
        for key, value in SPECIES[int(m.group(1))].items():
            if key == "growth_rate":
                data[key] = {"name": value, "url": f"{BASE}/growth-rate/{value}/"}
            else:
                data[key] = value
        return data
    # (a record is asked for by number or by name)
    which = data.get("id", 0) if re.search(r"/pokemon/[\w-]+/?$", url) else 0
    if which in LEVEL_UP or which in NOT_LEVEL_UP or which in STATS or which in ABILITIES_OF:
        data = copy.deepcopy(data)
        if which in ABILITIES_OF:
            data["abilities"] = copy.deepcopy(get(f"{BASE}/pokemon/{ABILITIES_OF[which]}/")["abilities"])
        for row in data["stats"]:
            row["base_stat"] = STATS.get(which, {}).get(row["stat"]["name"], row["base_stat"])
        for level, move in NOT_LEVEL_UP.get(which, []):
            for entry in data["moves"]:
                if entry["move"]["url"].rstrip("/").endswith(f"/{move}"):
                    entry["version_group_details"] = [
                        d for d in entry["version_group_details"]
                        if not (_level_up(d) and d["level_learned_at"] == level)]
            data["moves"] = [e for e in data["moves"] if e["version_group_details"]]
        for level, slug, move in LEVEL_UP.get(which, []):
            detail = {"level_learned_at": level, "order": None,
                      "move_learn_method": {"name": "level-up", "url": f"{BASE}/move-learn-method/1/"},
                      "version_group": {"name": NEWEST, "url": f"{BASE}/version-group/25/"}}
            entry = next((e for e in data["moves"] if e["move"]["name"] == slug), None)
            if entry is None:
                entry = {"move": {"name": slug, "url": f"{BASE}/move/{move}/"}, "version_group_details": []}
                data["moves"].append(entry)
            if not any(_level_up(d) and d["level_learned_at"] == level for d in entry["version_group_details"]):
                entry["version_group_details"].append(detail)
    return data
