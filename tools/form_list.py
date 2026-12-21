"""
The alternate forms this mod registers as species of their own.

APPEND-ONLY. A form's engine slot is its position here (FIRST_FORM_SLOT +
index) and is stored in player saves, so an entry is never reordered, removed
or renumbered. New forms go at the end.

Each row: (id, base species id, form name, PokéAPI variety slug).
  * id follows the original national_dex mod's convention (<BASE>_<FORM>), so
    the sprite pack's lookup table (data/dbk_data.lua of g9-battle-sprites) and
    anything else keyed to national_dex links up with no mapping.
  * the dex number a player sees is the base species' (baseDex).

Megas, the Primals, Ultra Necrozma and the Terastal forms are LATE_FORMS (below), in a second
range past the Generation X starters. Left out on purpose: Gigantamax (Max Raids), cosmetic
and in-battle forms (totems, Minior colours, Cramorant, Aegislash Blade,
Darmanitan Zen, Palafin Hero, ...), Arceus/Silvally type forms, and gender
forms (Meowstic/Basculegion/Indeedee/Oinkologne Female), which are the same
species with a different sheet.
"""

FIRST_FORM_SLOT = 1090
SLOT_CAP = 1300          # headroom above the last form

FORMS = [
    # regional
    ("DARUMAKA_GALAR", "DARUMAKA", "GALAR", "darumaka-galar"),
    ("DARMANITAN_GALAR_STANDARD", "DARMANITAN", "GALAR_STANDARD", "darmanitan-galar-standard"),
    ("YAMASK_GALAR", "YAMASK", "GALAR", "yamask-galar"),
    ("STUNFISK_GALAR", "STUNFISK", "GALAR", "stunfisk-galar"),
    ("ZORUA_HISUI", "ZORUA", "HISUI", "zorua-hisui"),
    ("ZOROARK_HISUI", "ZOROARK", "HISUI", "zoroark-hisui"),
    ("SAMUROTT_HISUI", "SAMUROTT", "HISUI", "samurott-hisui"),
    ("LILLIGANT_HISUI", "LILLIGANT", "HISUI", "lilligant-hisui"),
    ("BRAVIARY_HISUI", "BRAVIARY", "HISUI", "braviary-hisui"),
    ("SLIGGOO_HISUI", "SLIGGOO", "HISUI", "sliggoo-hisui"),
    ("GOODRA_HISUI", "GOODRA", "HISUI", "goodra-hisui"),
    ("AVALUGG_HISUI", "AVALUGG", "HISUI", "avalugg-hisui"),
    ("DECIDUEYE_HISUI", "DECIDUEYE", "HISUI", "decidueye-hisui"),
    # permanent forms with their own stats or typing
    ("WORMADAM_SANDY", "WORMADAM", "SANDY", "wormadam-sandy"),
    ("WORMADAM_TRASH", "WORMADAM", "TRASH", "wormadam-trash"),
    ("ROTOM_HEAT", "ROTOM", "HEAT", "rotom-heat"),
    ("ROTOM_WASH", "ROTOM", "WASH", "rotom-wash"),
    ("ROTOM_FROST", "ROTOM", "FROST", "rotom-frost"),
    ("ROTOM_FAN", "ROTOM", "FAN", "rotom-fan"),
    ("ROTOM_MOW", "ROTOM", "MOW", "rotom-mow"),
    ("ORICORIO_PAU", "ORICORIO", "PAU", "oricorio-pau"),
    ("ORICORIO_POM_POM", "ORICORIO", "POM_POM", "oricorio-pom-pom"),
    ("ORICORIO_SENSU", "ORICORIO", "SENSU", "oricorio-sensu"),
    ("PUMPKABOO_SMALL", "PUMPKABOO", "SMALL", "pumpkaboo-small"),
    ("PUMPKABOO_LARGE", "PUMPKABOO", "LARGE", "pumpkaboo-large"),
    ("PUMPKABOO_SUPER", "PUMPKABOO", "SUPER", "pumpkaboo-super"),
    ("GOURGEIST_SMALL", "GOURGEIST", "SMALL", "gourgeist-small"),
    ("GOURGEIST_LARGE", "GOURGEIST", "LARGE", "gourgeist-large"),
    ("GOURGEIST_SUPER", "GOURGEIST", "SUPER", "gourgeist-super"),
    ("LYCANROC_MIDNIGHT", "LYCANROC", "MIDNIGHT", "lycanroc-midnight"),
    ("LYCANROC_DUSK", "LYCANROC", "DUSK", "lycanroc-dusk"),
    ("URSHIFU_RAPID_STRIKE", "URSHIFU", "RAPID_STRIKE", "urshifu-rapid-strike"),
    # legendary item / fusion forms (not reachable in Gen 3 except by editing a save)
    ("GIRATINA_ORIGIN", "GIRATINA", "ORIGIN", "giratina-origin"),
    ("DIALGA_ORIGIN", "DIALGA", "ORIGIN", "dialga-origin"),
    ("PALKIA_ORIGIN", "PALKIA", "ORIGIN", "palkia-origin"),
    ("SHAYMIN_SKY", "SHAYMIN", "SKY", "shaymin-sky"),
    ("TORNADUS_THERIAN", "TORNADUS", "THERIAN", "tornadus-therian"),
    ("THUNDURUS_THERIAN", "THUNDURUS", "THERIAN", "thundurus-therian"),
    ("LANDORUS_THERIAN", "LANDORUS", "THERIAN", "landorus-therian"),
    ("ENAMORUS_THERIAN", "ENAMORUS", "THERIAN", "enamorus-therian"),
    ("KYUREM_BLACK", "KYUREM", "BLACK", "kyurem-black"),
    ("KYUREM_WHITE", "KYUREM", "WHITE", "kyurem-white"),
    ("HOOPA_UNBOUND", "HOOPA", "UNBOUND", "hoopa-unbound"),
    ("NECROZMA_DUSK", "NECROZMA", "DUSK", "necrozma-dusk"),
    ("NECROZMA_DAWN", "NECROZMA", "DAWN", "necrozma-dawn"),
    ("CALYREX_ICE", "CALYREX", "ICE", "calyrex-ice"),
    ("CALYREX_SHADOW", "CALYREX", "SHADOW", "calyrex-shadow"),
    ("ZACIAN_CROWNED", "ZACIAN", "CROWNED", "zacian-crowned"),
    ("ZAMAZENTA_CROWNED", "ZAMAZENTA", "CROWNED", "zamazenta-crowned"),
    ("OGERPON_WELLSPRING_MASK", "OGERPON", "WELLSPRING_MASK", "ogerpon-wellspring-mask"),
    ("OGERPON_HEARTHFLAME_MASK", "OGERPON", "HEARTHFLAME_MASK", "ogerpon-hearthflame-mask"),
    ("OGERPON_CORNERSTONE_MASK", "OGERPON", "CORNERSTONE_MASK", "ogerpon-cornerstone-mask"),
    ("URSALUNA_BLOODMOON", "URSALUNA", "BLOODMOON", "ursaluna-bloodmoon"),
    ("ZYGARDE_10", "ZYGARDE", "10", "zygarde-10"),
    ("ZYGARDE_COMPLETE", "ZYGARDE", "COMPLETE", "zygarde-complete"),
    ("FLOETTE_ETERNAL", "FLOETTE", "ETERNAL", "floette-eternal"),
    # Alcremie's creams (the base ALCREMIE is Vanilla Cream); PokeAPI has no variety for
    # them, so each takes the base's data. Reached by evolving Milcery, see below.
    ("ALCREMIE_RUBY_CREAM", "ALCREMIE", "RUBY_CREAM", "alcremie"),
    ("ALCREMIE_MATCHA_CREAM", "ALCREMIE", "MATCHA_CREAM", "alcremie"),
    ("ALCREMIE_MINT_CREAM", "ALCREMIE", "MINT_CREAM", "alcremie"),
    ("ALCREMIE_LEMON_CREAM", "ALCREMIE", "LEMON_CREAM", "alcremie"),
    ("ALCREMIE_SALTED_CREAM", "ALCREMIE", "SALTED_CREAM", "alcremie"),
    ("ALCREMIE_RUBY_SWIRL", "ALCREMIE", "RUBY_SWIRL", "alcremie"),
    ("ALCREMIE_CARAMEL_SWIRL", "ALCREMIE", "CARAMEL_SWIRL", "alcremie"),
    ("ALCREMIE_RAINBOW_SWIRL", "ALCREMIE", "RAINBOW_SWIRL", "alcremie"),
    # Looks that PokeAPI keeps as forms, not varieties, so each takes the base's data:
    # the east-sea Shellos / Gastrodon and Flabebe's four other flower colours through
    # Floette and Florges (the base is the red one / the west sea).
    ("SHELLOS_EAST", "SHELLOS", "EAST", "shellos"),
    ("GASTRODON_EAST", "GASTRODON", "EAST", "gastrodon"),
    ("FLABEBE_YELLOW", "FLABEBE", "YELLOW", "flabebe"),
    ("FLABEBE_ORANGE", "FLABEBE", "ORANGE", "flabebe"),
    ("FLABEBE_BLUE", "FLABEBE", "BLUE", "flabebe"),
    ("FLABEBE_WHITE", "FLABEBE", "WHITE", "flabebe"),
    ("FLOETTE_YELLOW", "FLOETTE", "YELLOW", "floette"),
    ("FLOETTE_ORANGE", "FLOETTE", "ORANGE", "floette"),
    ("FLOETTE_BLUE", "FLOETTE", "BLUE", "floette"),
    ("FLOETTE_WHITE", "FLOETTE", "WHITE", "floette"),
    ("FLORGES_YELLOW", "FLORGES", "YELLOW", "florges"),
    ("FLORGES_ORANGE", "FLORGES", "ORANGE", "florges"),
    ("FLORGES_BLUE", "FLORGES", "BLUE", "florges"),
    ("FLORGES_WHITE", "FLORGES", "WHITE", "florges"),
    # Basculin's Hisuian look evolves into Basculegion (Basculin itself is the red-striped one);
    # the female Basculegion has her own stats
    ("BASCULIN_WHITE_STRIPED", "BASCULIN", "WHITE_STRIPED", "basculin-white-striped"),
    ("BASCULEGION_FEMALE", "BASCULEGION", "FEMALE", "basculegion-female"),
    # The tea set looks: Cracked Pot / Unremarkable Teacup evolve the base look (phony /
    # counterfeit / unremarkable), Chipped Pot / Masterpiece Teacup the other (antique /
    # artisan / masterpiece), each into the same look, as in the real games.
    ("SINISTEA_ANTIQUE", "SINISTEA", "ANTIQUE", "sinistea"),
    ("POLTEAGEIST_ANTIQUE", "POLTEAGEIST", "ANTIQUE", "polteageist"),
    ("POLTCHAGEIST_ARTISAN", "POLTCHAGEIST", "ARTISAN", "poltchageist"),
    ("SINISTCHA_MASTERPIECE", "SINISTCHA", "MASTERPIECE", "sinistcha"),
    # Qwilfish's Hisuian look is the one that evolves (into Overqwil); the normal one never does
    ("QWILFISH_HISUI", "QWILFISH", "HISUI", "qwilfish-hisui"),
    # regional forms of the cart's own species (#1-386): Alola, Galar, Hisui, Paldea
    ("RATTATA_ALOLA", "RATTATA", "ALOLA", "rattata-alola"),
    ("RATICATE_ALOLA", "RATICATE", "ALOLA", "raticate-alola"),
    ("RAICHU_ALOLA", "RAICHU", "ALOLA", "raichu-alola"),
    ("SANDSHREW_ALOLA", "SANDSHREW", "ALOLA", "sandshrew-alola"),
    ("SANDSLASH_ALOLA", "SANDSLASH", "ALOLA", "sandslash-alola"),
    ("VULPIX_ALOLA", "VULPIX", "ALOLA", "vulpix-alola"),
    ("NINETALES_ALOLA", "NINETALES", "ALOLA", "ninetales-alola"),
    ("DIGLETT_ALOLA", "DIGLETT", "ALOLA", "diglett-alola"),
    ("DUGTRIO_ALOLA", "DUGTRIO", "ALOLA", "dugtrio-alola"),
    ("MEOWTH_ALOLA", "MEOWTH", "ALOLA", "meowth-alola"),
    ("PERSIAN_ALOLA", "PERSIAN", "ALOLA", "persian-alola"),
    ("GEODUDE_ALOLA", "GEODUDE", "ALOLA", "geodude-alola"),
    ("GRAVELER_ALOLA", "GRAVELER", "ALOLA", "graveler-alola"),
    ("GOLEM_ALOLA", "GOLEM", "ALOLA", "golem-alola"),
    ("GRIMER_ALOLA", "GRIMER", "ALOLA", "grimer-alola"),
    ("MUK_ALOLA", "MUK", "ALOLA", "muk-alola"),
    ("EXEGGUTOR_ALOLA", "EXEGGUTOR", "ALOLA", "exeggutor-alola"),
    ("MAROWAK_ALOLA", "MAROWAK", "ALOLA", "marowak-alola"),
    ("MEOWTH_GALAR", "MEOWTH", "GALAR", "meowth-galar"),
    ("PONYTA_GALAR", "PONYTA", "GALAR", "ponyta-galar"),
    ("RAPIDASH_GALAR", "RAPIDASH", "GALAR", "rapidash-galar"),
    ("SLOWPOKE_GALAR", "SLOWPOKE", "GALAR", "slowpoke-galar"),
    ("SLOWBRO_GALAR", "SLOWBRO", "GALAR", "slowbro-galar"),
    ("SLOWKING_GALAR", "SLOWKING", "GALAR", "slowking-galar"),
    ("FARFETCHD_GALAR", "FARFETCHD", "GALAR", "farfetchd-galar"),
    ("WEEZING_GALAR", "WEEZING", "GALAR", "weezing-galar"),
    ("MR_MIME_GALAR", "MR_MIME", "GALAR", "mr-mime-galar"),
    ("ARTICUNO_GALAR", "ARTICUNO", "GALAR", "articuno-galar"),
    ("ZAPDOS_GALAR", "ZAPDOS", "GALAR", "zapdos-galar"),
    ("MOLTRES_GALAR", "MOLTRES", "GALAR", "moltres-galar"),
    ("CORSOLA_GALAR", "CORSOLA", "GALAR", "corsola-galar"),
    ("ZIGZAGOON_GALAR", "ZIGZAGOON", "GALAR", "zigzagoon-galar"),
    ("LINOONE_GALAR", "LINOONE", "GALAR", "linoone-galar"),
    ("GROWLITHE_HISUI", "GROWLITHE", "HISUI", "growlithe-hisui"),
    ("ARCANINE_HISUI", "ARCANINE", "HISUI", "arcanine-hisui"),
    ("VOLTORB_HISUI", "VOLTORB", "HISUI", "voltorb-hisui"),
    ("ELECTRODE_HISUI", "ELECTRODE", "HISUI", "electrode-hisui"),
    ("TYPHLOSION_HISUI", "TYPHLOSION", "HISUI", "typhlosion-hisui"),
    ("SNEASEL_HISUI", "SNEASEL", "HISUI", "sneasel-hisui"),
    ("WOOPER_PALDEA", "WOOPER", "PALDEA", "wooper-paldea"),
    ("TAUROS_PALDEA_COMBAT_BREED", "TAUROS", "PALDEA_COMBAT_BREED", "tauros-paldea-combat-breed"),
    ("TAUROS_PALDEA_BLAZE_BREED", "TAUROS", "PALDEA_BLAZE_BREED", "tauros-paldea-blaze-breed"),
    ("TAUROS_PALDEA_AQUA_BREED", "TAUROS", "PALDEA_AQUA_BREED", "tauros-paldea-aqua-breed"),
]

# The evolutions between FORMS that Gen 3 can express (level, item or trade).
# (from id, to id, method, level or item slug)
FORM_EVOLUTIONS = [
    ("DARUMAKA_GALAR", "DARMANITAN_GALAR_STANDARD", "EVO_ITEM", "ice-stone"),
    ("ZORUA_HISUI", "ZOROARK_HISUI", "EVO_LEVEL", 30),
    ("PUMPKABOO_SMALL", "GOURGEIST_SMALL", "EVO_TRADE", None),
    ("PUMPKABOO_LARGE", "GOURGEIST_LARGE", "EVO_TRADE", None),
    ("PUMPKABOO_SUPER", "GOURGEIST_SUPER", "EVO_TRADE", None),
    ("SHELLOS_EAST", "GASTRODON_EAST", "EVO_LEVEL", 30),
    ("SINISTEA_ANTIQUE", "POLTEAGEIST_ANTIQUE", "EVO_ITEM", "chipped-pot"),
    ("POLTCHAGEIST_ARTISAN", "SINISTCHA_MASTERPIECE", "EVO_ITEM", "masterpiece-teacup"),
    # a regional form evolves into the same region's form of its evolution
    ("SANDSHREW_ALOLA", "SANDSLASH_ALOLA", "EVO_ITEM", "ice-stone"),
    ("VULPIX_ALOLA", "NINETALES_ALOLA", "EVO_ITEM", "ice-stone"),
    ("DIGLETT_ALOLA", "DUGTRIO_ALOLA", "EVO_LEVEL", 26),
    ("MEOWTH_ALOLA", "PERSIAN_ALOLA", "EVO_FRIENDSHIP", None),
    ("GEODUDE_ALOLA", "GRAVELER_ALOLA", "EVO_LEVEL", 25),
    ("GRAVELER_ALOLA", "GOLEM_ALOLA", "EVO_TRADE", None),
    ("GRIMER_ALOLA", "MUK_ALOLA", "EVO_LEVEL", 38),
    ("PONYTA_GALAR", "RAPIDASH_GALAR", "EVO_LEVEL", 40),
    ("SLOWPOKE_GALAR", "SLOWBRO_GALAR", "EVO_ITEM", "galarica-cuff"),
    ("SLOWPOKE_GALAR", "SLOWKING_GALAR", "EVO_ITEM", "galarica-wreath"),
    ("ZIGZAGOON_GALAR", "LINOONE_GALAR", "EVO_LEVEL", 20),
    ("GROWLITHE_HISUI", "ARCANINE_HISUI", "EVO_ITEM", "fire-stone"),
    ("VOLTORB_HISUI", "ELECTRODE_HISUI", "EVO_ITEM", "leaf-stone"),
] + [
    # a Deerling evolves into the Sawsbuck of the season it is in
    (f"DEERLING_{s}", f"SAWSBUCK_{s}", "EVO_LEVEL", 34) for s in ("SUMMER", "AUTUMN", "WINTER")
] + [
    (f"FLABEBE_{c}", f"FLOETTE_{c}", "EVO_LEVEL", 19) for c in ("YELLOW", "ORANGE", "BLUE", "WHITE")
] + [
    (f"FLOETTE_{c}", f"FLORGES_{c}", "EVO_ITEM", "shiny-stone") for c in ("YELLOW", "ORANGE", "BLUE", "WHITE")
]

# Evolutions of a BASE species the PokeAPI data can't give us: one level step per
# outcome, all at the same level, and src/conditional_evos.lua lets exactly one
# through. A step's `when` holds its conditions, all of which must hold:
#   hold        item slug, or a list (any of them): the mon must be holding it
#   time        "night" (20:00-04:00), "dusk" (19:00-20:00) or "day" (every hour but
#               night, so dusk counts), on the clock the player chose (src/clock.lua)
#   friendship  at least this much
#   pick        [i, n]: the mon's personality falls in bucket i of n, a stable
#               "1 in n" that does not change between checks
#   gender      "F" or "M": the Pokemon's gender (from its personality)
#   recoil      the recoil damage the Pokemon has taken in battle, in total (src/counters.lua)
#   knows       a list of move ids: the Pokemon knows any one of them
#   party       { species = "REMORAID" } or { type = "DARK" }: another Pokemon in the party
#   weather     "rain": the overworld weather (rain, thunderstorm, downpour)
#   uses        { move = [677], count = 20 }: it has used those moves (Gen 3 move indices;
#               this mod's own from 355) that many times in battle, all of them together
#   steps       steps walked while it was first in the party
#   coins       Coin Case coins needed (and spent on evolving)
#   crits       critical hits it landed in its current (or last) battle (src/counters.lua)
#   hpLost      HP it is down (max HP - current HP) when it levels up
#   terrain     "plant", "sandy" or "trash": where its last battle was fought, see
#               src/conditional_evos.lua (grass and water, sand / mountain / cave, buildings)
#   priority    the highest-priority step whose conditions hold wins (default 0)
# A step with no `when` always holds (at priority 0).   dex -> steps
SWEETS = ["strawberry-sweet", "berry-sweet", "love-sweet", "star-sweet",
          "clover-sweet", "flower-sweet", "ribbon-sweet"]


def _cream(bucket: int, time: str) -> dict:
    return {"hold": SWEETS, "time": time, "pick": [bucket, 4], "priority": 1}


def _when(level: int, target: int | str, **conditions) -> dict:
    """A level-up step with conditions (see the list above)."""
    step: dict = {"method": "EVO_LEVEL", "level": level}
    step["targetForm" if isinstance(target, str) else "target"] = target
    step["when"] = conditions
    return step


def _plain(level: int, target: int | str, gender: str | None = None, terrain: str | None = None) -> dict:
    """A level-up step; target is a dex number, or a form id."""
    step: dict = {"method": "EVO_LEVEL", "level": level}
    step["targetForm" if isinstance(target, str) else "target"] = target
    when = {k: v for k, v in (("gender", gender), ("terrain", terrain)) if v}
    if when:
        step["when"] = when
    return step


CONDITIONAL_EVOLUTIONS = {
    # Gender decides who evolves, or into what (PokeAPI marks these; the plain level-up
    # path would let both genders through). Espurr and Lechonk reach the same species
    # either way: the female sprite sheets are not separate species here.
    # Burmy -> Wormadam (the cloak follows the terrain of its last battle) / Mothim
    412: [_plain(20, 413, "F", "plant"), _plain(20, "WORMADAM_SANDY", "F", "sandy"),
          _plain(20, "WORMADAM_TRASH", "F", "trash"), _plain(20, 414, "M")],
    415: [_plain(21, 416, "F")],                          # Combee -> Vespiquen (female only)
    757: [_plain(33, 758, "F")],                          # Salandit -> Salazzle (female only)
    677: [_plain(25, 678)],                               # Espurr -> Meowstic
    915: [_plain(18, 916)],                               # Lechonk -> Oinkologne
    # Evolutions whose real condition Gen 3 cannot check; src/conditional_evos.lua adds it.
    # Level 1 steps are "level up while X"; a higher level is a floor (a move a TM teaches,
    # or one the species already knows at level 1, would otherwise evolve it at once).
    438: [_when(1, 185, knows=[102])],                    # Bonsly -> Sudowoodo, knowing Mimic
    439: [_when(1, 122, knows=[102])],                    # Mime Jr. -> Mr. Mime, knowing Mimic
    762: [_when(1, 763, knows=[23])],                     # Steenee -> Tsareena, knowing Stomp
    852: [_when(1, 853, knows=[269])],                    # Clobbopus -> Grapploct, knowing Taunt
    803: [_when(40, 804, knows=[363])],                   # Poipole -> Naganadel, knowing Dragon Pulse (a new move, 363; it knows it from level 1, so 40 is the floor)
    1011: [_when(35, 1019, knows=[225])],                 # Dipplin -> Hydrapple (Dragonbreath stands in for Dragon Cheer)
    458: [_when(1, 226, party={"species": "REMORAID"})],  # Mantyke -> Mantine, Remoraid in the party
    674: [_when(32, 675, party={"type": "DARK"})],        # Pancham -> Pangoro, a Dark-type in the party
    705: [_when(50, 706, weather="rain")],                # Sliggoo -> Goodra in the rain
    922: [_when(1, 923, steps=1000)],                     # Pawmo -> Pawmot
    946: [_when(1, 947, steps=1000)],                     # Bramblin -> Brambleghast
    953: [_when(1, 954, steps=1000)],                     # Rellor -> Rabsca
    999: [_when(1, 1000, coins=999)],                     # Gimmighoul -> Gholdengo, 999 coins
    808: [_plain(40, 809)],                               # Meltan -> Melmetal
    440: [_when(1, 113, hold="oval-stone", time="day")],  # Happiny -> Chansey
    625: [_when(1, 983, hold="leaders-crest")],           # Bisharp -> Kingambit
    891: [{"method": "EVO_ITEM", "item": "scroll-of-darkness", "target": 892},          # Kubfu -> Urshifu
          {"method": "EVO_ITEM", "item": "scroll-of-waters", "targetForm": "URSHIFU_RAPID_STRIKE"}],
    588: [_plain(37, 589)],                               # Karrablast -> Escavalier
    616: [_plain(37, 617)],                               # Shelmet -> Accelgor
    848: [_plain(30, 849)],                               # Toxel -> Toxtricity
    924: [_plain(25, 925)],                               # Tandemaus -> Maushold
    686: [_plain(30, 687)],                               # Inkay -> Malamar
    963: [_plain(38, 964)],                               # Finizen -> Palafin
    # The spring Sawsbuck, the base Spewpa / Vivillon: the other looks are not modelled
    585: [_plain(34, 586)],                               # Deerling -> Sawsbuck
    664: [_plain(9, 665)],                                # Scatterbug -> Spewpa
    665: [_plain(12, 666)],                               # Spewpa -> Vivillon
    422: [_plain(30, 423)],                               # Shellos (west) -> Gastrodon (west)
    669: [_plain(19, 670)],                               # Flabebe (red) -> Floette (red)
    710: [{"method": "EVO_TRADE", "target": 711}],        # Pumpkaboo (average) -> Gourgeist
    # the base looks take their own item (the other look is a form, above)
    854: [{"method": "EVO_ITEM", "item": "cracked-pot", "target": 855}],              # Sinistea
    1012: [{"method": "EVO_ITEM", "item": "unremarkable-teacup", "target": 1013}],   # Poltchageist
    744: [   # Rockruff -> Lycanroc: Midday, Midnight (night), Dusk (the hour before night)
        {"method": "EVO_LEVEL", "level": 25, "target": 745},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "LYCANROC_MIDNIGHT",
         "when": {"time": "night", "priority": 1}},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "LYCANROC_DUSK",
         "when": {"time": "dusk", "priority": 2}},
    ],
    868: [   # Milcery -> Alcremie, holding a sweet: one of four creams by day or
             # night, or Rainbow Swirl at dusk
        {"method": "EVO_LEVEL", "level": 25, "target": 869, "when": _cream(0, "day")},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "ALCREMIE_RUBY_CREAM", "when": _cream(1, "day")},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "ALCREMIE_MATCHA_CREAM", "when": _cream(2, "day")},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "ALCREMIE_MINT_CREAM", "when": _cream(3, "day")},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "ALCREMIE_LEMON_CREAM", "when": _cream(0, "night")},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "ALCREMIE_SALTED_CREAM", "when": _cream(1, "night")},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "ALCREMIE_RUBY_SWIRL", "when": _cream(2, "night")},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "ALCREMIE_CARAMEL_SWIRL", "when": _cream(3, "night")},
        {"method": "EVO_LEVEL", "level": 25, "targetForm": "ALCREMIE_RAINBOW_SWIRL",
         "when": {"hold": SWEETS, "time": "dusk", "priority": 2}},
    ],
}

# Evolutions of a FORM with conditions, like CONDITIONAL_EVOLUTIONS but keyed by form id.
# Basculin (white-striped) -> Basculegion after 294 recoil damage, by gender. The engine
# needs a level to evolve at, so it is level 1: the recoil total is the real condition.
FORM_CONDITIONAL_EVOLUTIONS = {
    # a Burmy in a cloak evolves into the Wormadam of that cloak (female) or Mothim (male)
    "BURMY_SANDY": [_plain(20, "WORMADAM_SANDY", "F"), _plain(20, 414, "M")],
    "BURMY_TRASH": [_plain(20, "WORMADAM_TRASH", "F"), _plain(20, 414, "M")],
    "QWILFISH_HISUI": [{"method": "EVO_LEVEL", "level": 28, "target": 904}],     # -> Overqwil
    # regional forms into a new species, or with a condition Gen 3 cannot check
    "RATTATA_ALOLA": [{"method": "EVO_LEVEL", "level": 20, "targetForm": "RATICATE_ALOLA",
                       "when": {"time": "night"}}],
    "MEOWTH_GALAR": [{"method": "EVO_LEVEL", "level": 28, "target": 863}],      # -> Perrserker
    "FARFETCHD_GALAR": [{"method": "EVO_LEVEL", "level": 1, "target": 865,      # -> Sirfetch'd
                         "when": {"crits": 3}}],           # 3 critical hits in one battle
    "MR_MIME_GALAR": [{"method": "EVO_LEVEL", "level": 42, "target": 866}],     # -> Mr. Rime
    "CORSOLA_GALAR": [{"method": "EVO_LEVEL", "level": 38, "target": 864}],     # -> Cursola
    "LINOONE_GALAR": [{"method": "EVO_LEVEL", "level": 35, "target": 862,       # -> Obstagoon
                       "when": {"time": "night"}}],
    "YAMASK_GALAR": [{"method": "EVO_LEVEL", "level": 1, "target": 867,         # -> Runerigus
                      "when": {"hpLost": 49}}],            # 49+ HP down when it levels up
    "SNEASEL_HISUI": [{"method": "EVO_LEVEL", "level": 1, "target": 903,        # -> Sneasler
                       "when": {"hold": "razor-claw", "time": "day"}}],
    "WOOPER_PALDEA": [{"method": "EVO_LEVEL", "level": 20, "target": 980}],     # -> Clodsire
    "BASCULIN_WHITE_STRIPED": [
        {"method": "EVO_LEVEL", "level": 1, "target": 902,
         "when": {"gender": "M", "recoil": 294}},
        {"method": "EVO_LEVEL", "level": 1, "targetForm": "BASCULEGION_FEMALE",
         "when": {"gender": "F", "recoil": 294}},
    ],
    # the Roaming Form evolves as the Chest Form does
    "GIMMIGHOUL_ROAMING": [_when(1, 1000, coins=999)],                   # -> Gholdengo, 999 coins
}

# Evolutions OF the cart's own species (#1-386) into the new ones that Gen 3 cannot check
# on its own. They go into data/species/crossgen.lua, and no cart species is otherwise
# changed: where Gen 3 gives a species no way to learn the real move, a move its TMs
# already teach stands in for it (Rock Tomb for Rollout / Ancient Power, Giga Drain for
# Tangela's, Aerial Ace for Yanma's); Fury Swipes, Psybeam and Take Down are learned by
# level-up. source dex -> step (the step's `target` is the new species' dex).
CONDITIONAL_CROSSGEN = [
    dict(_when(30, 463, knows=[317]), source=108),        # Lickitung -> Lickilicky (Rock Tomb)
    dict(_when(34, 473, knows=[317]), source=221),        # Piloswine -> Mamoswine (Rock Tomb)
    dict(_when(34, 465, knows=[202]), source=114),        # Tangela -> Tangrowth (Giga Drain)
    dict(_when(33, 469, knows=[332]), source=193),        # Yanma -> Yanmega (Aerial Ace)
    dict(_when(32, 424, knows=[154]), source=190),        # Aipom -> Ambipom (Fury Swipes)
    dict(_when(32, 981, knows=[60]), source=203),         # Girafarig -> Farigiraf (Psybeam)
    dict(_when(32, 982, knows=[36]), source=206),         # Dunsparce -> Dudunsparce (Take Down)
    # Primeape -> Annihilape: Rage Fist (677, this mod's) 20 times; Rage does not count.
    dict(_when(35, 979, uses={"move": [677], "count": 20}), source=57),
    {"method": "EVO_FRIENDSHIP", "target": 700, "source": 133,         # Eevee -> Sylveon
     "when": {"knows": [204, 186]}},                                    # (Charm or Sweet Kiss)
    dict(_when(1, 461, hold="razor-claw", time="night"), source=215),  # Sneasel -> Weavile
    dict(_when(1, 472, hold="razor-fang", time="night"), source=207),  # Gligar -> Gliscor
    {"method": "EVO_LEVEL", "level": 31, "target": 899, "source": 234},  # Stantler -> Wyrdeer
]

# ---- forms a Pokemon changes into and out of (src/forms/, data/form_changes.lua), added
# 2026-12-07 at the owner's call. The slots above are the first 128; these follow.
#
# Arceus's Plates and Silvally's Memories: the base's data with one type (the order is the
# Plates' own, the sprite pack's _1.._18 less the ??? type).
TYPE_FORMS = ["FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL", "FIRE",
              "WATER", "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK", "FAIRY"]
FORMS += [(f"ARCEUS_{t}", "ARCEUS", t, "arceus") for t in TYPE_FORMS]
FORMS += [(f"SILVALLY_{t}", "SILVALLY", t, "silvally") for t in TYPE_FORMS]
FORMS += [
    # held-item and known-move forms that last outside a battle
    ("KELDEO_RESOLUTE", "KELDEO", "RESOLUTE", "keldeo-resolute"),
    ("GENESECT_SHOCK", "GENESECT", "SHOCK", "genesect"),
    ("GENESECT_BURN", "GENESECT", "BURN", "genesect"),
    ("GENESECT_CHILL", "GENESECT", "CHILL", "genesect"),
    ("GENESECT_DOUSE", "GENESECT", "DOUSE", "genesect"),
    # forms that only exist during a battle (BATTLE_ONLY, below)
    ("AEGISLASH_BLADE", "AEGISLASH", "BLADE", "aegislash-blade"),
    ("WISHIWASHI_SCHOOL", "WISHIWASHI", "SCHOOL", "wishiwashi-school"),
    ("MINIOR_RED", "MINIOR", "RED", "minior-red"),                    # the Core
    ("PALAFIN_HERO", "PALAFIN", "HERO", "palafin-hero"),
    ("EISCUE_NOICE", "EISCUE", "NOICE", "eiscue-noice"),
    ("MIMIKYU_BUSTED", "MIMIKYU", "BUSTED", "mimikyu-busted"),
    ("DARMANITAN_ZEN", "DARMANITAN", "ZEN", "darmanitan-zen"),
    ("DARMANITAN_GALAR_ZEN", "DARMANITAN", "GALAR_ZEN", "darmanitan-galar-zen"),
    ("MORPEKO_HANGRY", "MORPEKO", "HANGRY", "morpeko-hangry"),
    ("CRAMORANT_GULPING", "CRAMORANT", "GULPING", "cramorant-gulping"),
    ("CRAMORANT_GORGING", "CRAMORANT", "GORGING", "cramorant-gorging"),
    ("CHERRIM_SUNSHINE", "CHERRIM", "SUNSHINE", "cherrim"),
    ("MELOETTA_PIROUETTE", "MELOETTA", "PIROUETTE", "meloetta-pirouette"),
]
# Forms that follow the world (2026-12-08): Burmy's cloak (the ground of its last battle),
# Deerling's and Sawsbuck's season, Furfrou's trims. PokeAPI has no variety for them: the base's
# data. data/form_changes.lua has the rules.
SEASONS = ["SUMMER", "AUTUMN", "WINTER"]                      # (the base is Spring)
TRIMS = ["HEART", "STAR", "DIAMOND", "DEBUTANTE", "MATRON", "DANDY", "LA_REINE", "KABUKI", "PHARAOH"]
FORMS += [("BURMY_SANDY", "BURMY", "SANDY", "burmy"), ("BURMY_TRASH", "BURMY", "TRASH", "burmy")]
FORMS += [(f"DEERLING_{s}", "DEERLING", s, "deerling") for s in SEASONS]
FORMS += [(f"SAWSBUCK_{s}", "SAWSBUCK", s, "sawsbuck") for s in SEASONS]
FORMS += [(f"FURFROU_{s}", "FURFROU", s, "furfrou") for s in TRIMS]
# Ash-Greninja: a Greninja with Battle Bond after it knocks a foe out (BATTLE_ONLY). Battle Bond
# is no species' ability: Ash's Cap (data/form_changes.lua) puts it on one Greninja.
FORMS += [("GRENINJA_ASH", "GRENINJA", "ASH", "greninja-ash")]
# Terapagos' Terastal Form (BATTLE_ONLY, 2026-12-10): Tera Shift turns it into this as it comes in.
# Only the ability's form: Terastallization itself (and the Stellar Form) is not in these games.
FORMS += [("TERAPAGOS_TERASTAL", "TERAPAGOS", "TERASTAL", "terapagos-terastal")]

# A form's one type when PokeAPI has no variety for it (lower case, PokeAPI's spelling).
FORM_TYPES = {f"{base}_{t}": [t.lower()] for base in ("ARCEUS", "SILVALLY") for t in TYPE_FORMS}
# Forms no saved Pokemon is ever in: a battle shows them and ends them. Kept out of the
# "every form" counts and the Pokedex's FORMS page.
BATTLE_ONLY = {"AEGISLASH_BLADE", "WISHIWASHI_SCHOOL", "MINIOR_RED", "PALAFIN_HERO", "EISCUE_NOICE",
               "MIMIKYU_BUSTED", "DARMANITAN_ZEN", "DARMANITAN_GALAR_ZEN", "MORPEKO_HANGRY",
               "CRAMORANT_GULPING", "CRAMORANT_GORGING", "CHERRIM_SUNSHINE", "MELOETTA_PIROUETTE",
               "GRENINJA_ASH", "TERAPAGOS_TERASTAL"}

assert len(FORMS) == 128 + 34 + 5 + 13 + 2 + 6 + 9 + 1 + 1, len(FORMS)
assert len({f[0] for f in FORMS}) == len(FORMS), "duplicate form id"
assert FIRST_FORM_SLOT + len(FORMS) - 1 < SLOT_CAP

# ------------------------------------------------------------------------------- late forms
# The battle-gimmick forms (2026-12-16, branch battle-gimmicks): Mega Evolution, Primal Reversion,
# Ultra Burst and Terastallization. Slots 1090..1299 are full (SLOT_CAP) and 1301..1309 are the
# Generation X starters (tools/gen10.py), so these sit at FIRST_LATE_SLOT + index. APPEND-ONLY like
# FORMS: a slot is in player saves (a battle-only form never is, but keep the rule).
# Ids follow the sprite pack's map (dbk_data.lua). Every one is BATTLE_ONLY.
FIRST_LATE_SLOT = 1310
LATE_SLOT_CAP = 1600

LATE_FORMS = [
    # Mega Evolution: X / Y and ORAS, Legends Z-A and Mega Dimension (National Dex order)
    ("VENUSAUR_MEGA", "VENUSAUR", "MEGA", "venusaur-mega"),
    ("CHARIZARD_MEGA_X", "CHARIZARD", "MEGA_X", "charizard-mega-x"),
    ("CHARIZARD_MEGA_Y", "CHARIZARD", "MEGA_Y", "charizard-mega-y"),
    ("BLASTOISE_MEGA", "BLASTOISE", "MEGA", "blastoise-mega"),
    ("BEEDRILL_MEGA", "BEEDRILL", "MEGA", "beedrill-mega"),
    ("PIDGEOT_MEGA", "PIDGEOT", "MEGA", "pidgeot-mega"),
    ("RAICHU_MEGA_X", "RAICHU", "MEGA_X", "raichu-mega-x"),
    ("RAICHU_MEGA_Y", "RAICHU", "MEGA_Y", "raichu-mega-y"),
    ("CLEFABLE_MEGA", "CLEFABLE", "MEGA", "clefable-mega"),
    ("ALAKAZAM_MEGA", "ALAKAZAM", "MEGA", "alakazam-mega"),
    ("VICTREEBEL_MEGA", "VICTREEBEL", "MEGA", "victreebel-mega"),
    ("SLOWBRO_MEGA", "SLOWBRO", "MEGA", "slowbro-mega"),
    ("GENGAR_MEGA", "GENGAR", "MEGA", "gengar-mega"),
    ("KANGASKHAN_MEGA", "KANGASKHAN", "MEGA", "kangaskhan-mega"),
    ("STARMIE_MEGA", "STARMIE", "MEGA", "starmie-mega"),
    ("PINSIR_MEGA", "PINSIR", "MEGA", "pinsir-mega"),
    ("GYARADOS_MEGA", "GYARADOS", "MEGA", "gyarados-mega"),
    ("AERODACTYL_MEGA", "AERODACTYL", "MEGA", "aerodactyl-mega"),
    ("DRAGONITE_MEGA", "DRAGONITE", "MEGA", "dragonite-mega"),
    ("MEWTWO_MEGA_X", "MEWTWO", "MEGA_X", "mewtwo-mega-x"),
    ("MEWTWO_MEGA_Y", "MEWTWO", "MEGA_Y", "mewtwo-mega-y"),
    ("MEGANIUM_MEGA", "MEGANIUM", "MEGA", "meganium-mega"),
    ("FERALIGATR_MEGA", "FERALIGATR", "MEGA", "feraligatr-mega"),
    ("AMPHAROS_MEGA", "AMPHAROS", "MEGA", "ampharos-mega"),
    ("STEELIX_MEGA", "STEELIX", "MEGA", "steelix-mega"),
    ("SCIZOR_MEGA", "SCIZOR", "MEGA", "scizor-mega"),
    ("HERACROSS_MEGA", "HERACROSS", "MEGA", "heracross-mega"),
    ("SKARMORY_MEGA", "SKARMORY", "MEGA", "skarmory-mega"),
    ("HOUNDOOM_MEGA", "HOUNDOOM", "MEGA", "houndoom-mega"),
    ("TYRANITAR_MEGA", "TYRANITAR", "MEGA", "tyranitar-mega"),
    ("SCEPTILE_MEGA", "SCEPTILE", "MEGA", "sceptile-mega"),
    ("BLAZIKEN_MEGA", "BLAZIKEN", "MEGA", "blaziken-mega"),
    ("SWAMPERT_MEGA", "SWAMPERT", "MEGA", "swampert-mega"),
    ("GARDEVOIR_MEGA", "GARDEVOIR", "MEGA", "gardevoir-mega"),
    ("SABLEYE_MEGA", "SABLEYE", "MEGA", "sableye-mega"),
    ("MAWILE_MEGA", "MAWILE", "MEGA", "mawile-mega"),
    ("AGGRON_MEGA", "AGGRON", "MEGA", "aggron-mega"),
    ("MEDICHAM_MEGA", "MEDICHAM", "MEGA", "medicham-mega"),
    ("MANECTRIC_MEGA", "MANECTRIC", "MEGA", "manectric-mega"),
    ("SHARPEDO_MEGA", "SHARPEDO", "MEGA", "sharpedo-mega"),
    ("CAMERUPT_MEGA", "CAMERUPT", "MEGA", "camerupt-mega"),
    ("ALTARIA_MEGA", "ALTARIA", "MEGA", "altaria-mega"),
    ("BANETTE_MEGA", "BANETTE", "MEGA", "banette-mega"),
    ("CHIMECHO_MEGA", "CHIMECHO", "MEGA", "chimecho-mega"),
    ("ABSOL_MEGA", "ABSOL", "MEGA", "absol-mega"),
    ("ABSOL_MEGA_Z", "ABSOL", "MEGA_Z", "absol-mega-z"),
    ("GLALIE_MEGA", "GLALIE", "MEGA", "glalie-mega"),
    ("SALAMENCE_MEGA", "SALAMENCE", "MEGA", "salamence-mega"),
    ("METAGROSS_MEGA", "METAGROSS", "MEGA", "metagross-mega"),
    ("LATIAS_MEGA", "LATIAS", "MEGA", "latias-mega"),
    ("LATIOS_MEGA", "LATIOS", "MEGA", "latios-mega"),
    ("RAYQUAZA_MEGA", "RAYQUAZA", "MEGA", "rayquaza-mega"),
    ("STARAPTOR_MEGA", "STARAPTOR", "MEGA", "staraptor-mega"),
    ("LOPUNNY_MEGA", "LOPUNNY", "MEGA", "lopunny-mega"),
    ("GARCHOMP_MEGA", "GARCHOMP", "MEGA", "garchomp-mega"),
    ("GARCHOMP_MEGA_Z", "GARCHOMP", "MEGA_Z", "garchomp-mega-z"),
    ("LUCARIO_MEGA", "LUCARIO", "MEGA", "lucario-mega"),
    ("LUCARIO_MEGA_Z", "LUCARIO", "MEGA_Z", "lucario-mega-z"),
    ("ABOMASNOW_MEGA", "ABOMASNOW", "MEGA", "abomasnow-mega"),
    ("GALLADE_MEGA", "GALLADE", "MEGA", "gallade-mega"),
    ("FROSLASS_MEGA", "FROSLASS", "MEGA", "froslass-mega"),
    ("HEATRAN_MEGA", "HEATRAN", "MEGA", "heatran-mega"),
    ("DARKRAI_MEGA", "DARKRAI", "MEGA", "darkrai-mega"),
    ("EMBOAR_MEGA", "EMBOAR", "MEGA", "emboar-mega"),
    ("EXCADRILL_MEGA", "EXCADRILL", "MEGA", "excadrill-mega"),
    ("AUDINO_MEGA", "AUDINO", "MEGA", "audino-mega"),
    ("SCOLIPEDE_MEGA", "SCOLIPEDE", "MEGA", "scolipede-mega"),
    ("SCRAFTY_MEGA", "SCRAFTY", "MEGA", "scrafty-mega"),
    ("EELEKTROSS_MEGA", "EELEKTROSS", "MEGA", "eelektross-mega"),
    ("CHANDELURE_MEGA", "CHANDELURE", "MEGA", "chandelure-mega"),
    ("GOLURK_MEGA", "GOLURK", "MEGA", "golurk-mega"),
    ("CHESNAUGHT_MEGA", "CHESNAUGHT", "MEGA", "chesnaught-mega"),
    ("DELPHOX_MEGA", "DELPHOX", "MEGA", "delphox-mega"),
    ("GRENINJA_MEGA", "GRENINJA", "MEGA", "greninja-mega"),
    ("PYROAR_MEGA", "PYROAR", "MEGA", "pyroar-mega"),
    ("FLOETTE_MEGA", "FLOETTE", "MEGA", "floette-mega"),
    ("MEOWSTIC_FEMALE_MEGA", "MEOWSTIC", "FEMALE_MEGA", "meowstic-female-mega"),
    ("MEOWSTIC_MALE_MEGA", "MEOWSTIC", "MALE_MEGA", "meowstic-male-mega"),
    ("MALAMAR_MEGA", "MALAMAR", "MEGA", "malamar-mega"),
    ("BARBARACLE_MEGA", "BARBARACLE", "MEGA", "barbaracle-mega"),
    ("DRAGALGE_MEGA", "DRAGALGE", "MEGA", "dragalge-mega"),
    ("HAWLUCHA_MEGA", "HAWLUCHA", "MEGA", "hawlucha-mega"),
    ("ZYGARDE_MEGA", "ZYGARDE", "MEGA", "zygarde-mega"),
    ("DIANCIE_MEGA", "DIANCIE", "MEGA", "diancie-mega"),
    ("CRABOMINABLE_MEGA", "CRABOMINABLE", "MEGA", "crabominable-mega"),
    ("GOLISOPOD_MEGA", "GOLISOPOD", "MEGA", "golisopod-mega"),
    ("DRAMPA_MEGA", "DRAMPA", "MEGA", "drampa-mega"),
    ("MAGEARNA_MEGA", "MAGEARNA", "MEGA", "magearna-mega"),
    ("MAGEARNA_ORIGINAL_MEGA", "MAGEARNA", "ORIGINAL_MEGA", "magearna-original-mega"),
    ("ZERAORA_MEGA", "ZERAORA", "MEGA", "zeraora-mega"),
    ("FALINKS_MEGA", "FALINKS", "MEGA", "falinks-mega"),
    ("SCOVILLAIN_MEGA", "SCOVILLAIN", "MEGA", "scovillain-mega"),
    ("GLIMMORA_MEGA", "GLIMMORA", "MEGA", "glimmora-mega"),
    ("TATSUGIRI_CURLY_MEGA", "TATSUGIRI", "CURLY_MEGA", "tatsugiri-curly-mega"),
    ("TATSUGIRI_DROOPY_MEGA", "TATSUGIRI", "DROOPY_MEGA", "tatsugiri-droopy-mega"),
    ("TATSUGIRI_STRETCHY_MEGA", "TATSUGIRI", "STRETCHY_MEGA", "tatsugiri-stretchy-mega"),
    ("BAXCALIBUR_MEGA", "BAXCALIBUR", "MEGA", "baxcalibur-mega"),
    # Primal Reversion (the Red Orb and the Blue Orb)
    ("KYOGRE_PRIMAL", "KYOGRE", "PRIMAL", "kyogre-primal"),
    ("GROUDON_PRIMAL", "GROUDON", "PRIMAL", "groudon-primal"),
    # Ultra Burst (Ultranecrozium Z, from Dusk Mane or Dawn Wings Necrozma)
    ("NECROZMA_ULTRA", "NECROZMA", "ULTRA", "necrozma-ultra"),
    # Terastallization: Terapagos's Stellar Form, Ogerpon's four Terastal masks (PokeAPI has no
    # variety for these four: the mask's own, with Embody Aspect, FORM_ABILITIES)
    ("TERAPAGOS_STELLAR", "TERAPAGOS", "STELLAR", "terapagos-stellar"),
    ("OGERPON_TERA", "OGERPON", "TERA", "ogerpon"),
    ("OGERPON_WELLSPRING_MASK_TERA", "OGERPON", "WELLSPRING_MASK_TERA", "ogerpon-wellspring-mask"),
    ("OGERPON_HEARTHFLAME_MASK_TERA", "OGERPON", "HEARTHFLAME_MASK_TERA", "ogerpon-hearthflame-mask"),
    ("OGERPON_CORNERSTONE_MASK_TERA", "OGERPON", "CORNERSTONE_MASK_TERA", "ogerpon-cornerstone-mask"),
]
# A form's abilities when its variety is borrowed (PokeAPI slugs, in slot order).
FORM_ABILITIES = {fid: ["embody-aspect"] for fid in ("OGERPON_TERA", "OGERPON_WELLSPRING_MASK_TERA",
                                                     "OGERPON_HEARTHFLAME_MASK_TERA",
                                                     "OGERPON_CORNERSTONE_MASK_TERA")}
BATTLE_ONLY |= {f[0] for f in LATE_FORMS}
assert len(LATE_FORMS) == 97 + 2 + 1 + 5, len(LATE_FORMS)

# The forms the sprite pack already had art for (2026-12-20, branch more-forms, owner: items for the
# caps and Cosplay Pikachu, the other event looks rare in the wild, Vivillon random per Pokemon,
# wild looks picked as the Pokemon appears, Deoxys by a Meteorite). Slots 1415+, after the
# battle-gimmick forms; NOT battle-only unless listed below. Ids follow the sprite pack's map
# (dbk_data.lua) where it names one; Pichu's, Xerneas's, Vivillon's and Alcremie's are ours.
VIVILLON_PATTERNS = ["ICY_SNOW", "POLAR", "TUNDRA", "CONTINENTAL", "GARDEN", "ELEGANT", "MODERN",
                     "MARINE", "ARCHIPELAGO", "HIGH_PLAINS", "SANDSTORM", "RIVER", "MONSOON",
                     "SAVANNA", "SUN", "OCEAN", "JUNGLE", "FANCY", "POKE_BALL"]   # (the base is Meadow)
# Alcremie: the cream (the base and the eight cream forms above) times the sweet it held as Milcery
# evolved. The forms above are the Strawberry Sweet; these are the six other sweets.
ALCREMIE_CREAMS = ["VANILLA_CREAM", "RUBY_CREAM", "MATCHA_CREAM", "MINT_CREAM", "LEMON_CREAM",
                   "SALTED_CREAM", "RUBY_SWIRL", "CARAMEL_SWIRL", "RAINBOW_SWIRL"]
ALCREMIE_SWEETS = ["BERRY_SWEET", "LOVE_SWEET", "STAR_SWEET", "CLOVER_SWEET", "FLOWER_SWEET",
                   "RIBBON_SWEET"]


def alcremie_id(cream: str, sweet: str) -> str:
    """The form id of Alcremie in this cream with this sweet ("STRAWBERRY_SWEET" is the plain
    cream form, or ALCREMIE itself for Vanilla Cream)."""
    if sweet == "STRAWBERRY_SWEET":
        return "ALCREMIE" if cream == "VANILLA_CREAM" else f"ALCREMIE_{cream}"
    return f"ALCREMIE_{sweet}" if cream == "VANILLA_CREAM" else f"ALCREMIE_{cream}_{sweet}"


MORE_FORMS = [
    # Deoxys's Formes (the Meteorite steps through them)
    ("DEOXYS_ATTACK", "DEOXYS", "ATTACK", "deoxys-attack"),
    ("DEOXYS_DEFENSE", "DEOXYS", "DEFENSE", "deoxys-defense"),
    ("DEOXYS_SPEED", "DEOXYS", "SPEED", "deoxys-speed"),
    # Xerneas's Active Mode: in battle (PokeAPI keeps it as a form: the base's data)
    ("XERNEAS_ACTIVE", "XERNEAS", "ACTIVE", "xerneas"),
    # the female Indeedee: her own stats and moves
    ("INDEEDEE_FEMALE", "INDEEDEE", "FEMALE", "indeedee-female"),
    # Cosplay Pikachu and its costumes (the Costume Trunk)
    ("PIKACHU_COSPLAY", "PIKACHU", "COSPLAY", "pikachu-cosplay"),
    ("PIKACHU_ROCK_STAR", "PIKACHU", "ROCK_STAR", "pikachu-rock-star"),
    ("PIKACHU_BELLE", "PIKACHU", "BELLE", "pikachu-belle"),
    ("PIKACHU_POP_STAR", "PIKACHU", "POP_STAR", "pikachu-pop-star"),
    ("PIKACHU_PHD", "PIKACHU", "PHD", "pikachu-phd"),
    ("PIKACHU_LIBRE", "PIKACHU", "LIBRE", "pikachu-libre"),
] + [
    # Ash's caps (the Cap Case)
    (f"PIKACHU_{c}_CAP", "PIKACHU", f"{c}_CAP", f"pikachu-{c.lower()}-cap")
    for c in ("ORIGINAL", "HOENN", "SINNOH", "UNOVA", "KALOS", "ALOLA", "PARTNER", "WORLD")
] + [
    # Spiky-eared Pichu: a rare wild look (a form, not a variety: the base's data)
    ("PICHU_SPIKY_EARED", "PICHU", "SPIKY_EARED", "pichu"),
] + [
    # Minior's other six Cores (MINIOR_RED is above): the personality picks one, in battle
    (f"MINIOR_{c}", "MINIOR", c, f"minior-{c.lower()}")
    for c in ("ORANGE", "YELLOW", "GREEN", "BLUE", "INDIGO", "VIOLET")
] + [
    (f"VIVILLON_{p}", "VIVILLON", p, "vivillon") for p in VIVILLON_PATTERNS
] + [
    (alcremie_id(c, s), "ALCREMIE", alcremie_id(c, s)[len("ALCREMIE_"):], "alcremie")
    for c in ALCREMIE_CREAMS for s in ALCREMIE_SWEETS
] + [
    # wild looks of one species, picked as it appears
    ("SQUAWKABILLY_BLUE_PLUMAGE", "SQUAWKABILLY", "BLUE_PLUMAGE", "squawkabilly-blue-plumage"),
    ("SQUAWKABILLY_YELLOW_PLUMAGE", "SQUAWKABILLY", "YELLOW_PLUMAGE", "squawkabilly-yellow-plumage"),
    ("SQUAWKABILLY_WHITE_PLUMAGE", "SQUAWKABILLY", "WHITE_PLUMAGE", "squawkabilly-white-plumage"),
    ("TATSUGIRI_DROOPY", "TATSUGIRI", "DROOPY", "tatsugiri-droopy"),
    ("TATSUGIRI_STRETCHY", "TATSUGIRI", "STRETCHY", "tatsugiri-stretchy"),
    # evolution decides: the nature (Toxtricity), 1 in 100 (Dudunsparce, Maushold)
    ("TOXTRICITY_LOW_KEY", "TOXTRICITY", "LOW_KEY", "toxtricity-low-key"),
    ("DUDUNSPARCE_THREE_SEGMENT", "DUDUNSPARCE", "THREE_SEGMENT", "dudunsparce-three-segment"),
    ("MAUSHOLD_FAMILY_OF_THREE", "MAUSHOLD", "FAMILY_OF_THREE", "maushold-family-of-three"),
    # event looks, rare in the wild
    ("GIMMIGHOUL_ROAMING", "GIMMIGHOUL", "ROAMING", "gimmighoul-roaming"),
    ("MAGEARNA_ORIGINAL", "MAGEARNA", "ORIGINAL", "magearna-original"),
    ("ZARUDE_DADA", "ZARUDE", "DADA", "zarude-dada"),
]
LATE_FORMS += MORE_FORMS
BATTLE_ONLY |= {"XERNEAS_ACTIVE"} | {f"MINIOR_{c}" for c in ("ORANGE", "YELLOW", "GREEN", "BLUE",
                                                               "INDIGO", "VIOLET")}
# A form's gender ratio when it is not its base's (Gen 3's scale: 254 = always female).
FORM_GENDER = {"INDEEDEE_FEMALE": 254}
# A base species' gender ratio when a form takes one gender (the female Indeedee is her own form,
# so the base is always male). src/forms/looks.lua moves a saved Indeedee that was female across.
SPECIES_GENDER = {"INDEEDEE": 0}

# Milcery -> Alcremie: the cream as before (day / night, the personality; Rainbow Swirl at dusk),
# and now the sweet it holds decides the sweet on top.
_CREAM_TIMES = [("VANILLA_CREAM", "day", 0), ("RUBY_CREAM", "day", 1), ("MATCHA_CREAM", "day", 2),
                ("MINT_CREAM", "day", 3), ("LEMON_CREAM", "night", 0), ("SALTED_CREAM", "night", 1),
                ("RUBY_SWIRL", "night", 2), ("CARAMEL_SWIRL", "night", 3)]


def _alcremie_step(cream: str, sweet: str, when: dict) -> dict:
    fid = alcremie_id(cream, sweet)
    step: dict = {"method": "EVO_LEVEL", "level": 25}
    if fid == "ALCREMIE":
        step["target"] = 869
    else:
        step["targetForm"] = fid
    step["when"] = when
    return step


CONDITIONAL_EVOLUTIONS[868] = [
    _alcremie_step(cream, sweet, {"hold": sweet.lower().replace("_", "-"), "time": time,
                                  "pick": [bucket, 4], "priority": 1})
    for sweet in ["STRAWBERRY_SWEET"] + ALCREMIE_SWEETS for cream, time, bucket in _CREAM_TIMES
] + [
    _alcremie_step("RAINBOW_SWIRL", sweet, {"hold": sweet.lower().replace("_", "-"), "time": "dusk",
                                            "priority": 2})
    for sweet in ["STRAWBERRY_SWEET"] + ALCREMIE_SWEETS
]
# Spewpa -> Vivillon: one of the 20 patterns, by the personality (the owner: random per Pokemon)
CONDITIONAL_EVOLUTIONS[665] = [_plain(12, 666)] + [
    _when(12, f"VIVILLON_{p}", pick=[i + 1, 20], priority=1) for i, p in enumerate(VIVILLON_PATTERNS)
]
# Toxel -> Toxtricity: Low Key by nature (Lonely, Bold, Relaxed, Timid, Serious, Modest, Mild, Quiet,
# Bashful, Calm, Gentle, Careful), Amped by every other
LOW_KEY_NATURES = [1, 5, 7, 10, 12, 15, 16, 17, 18, 20, 21, 23]
CONDITIONAL_EVOLUTIONS[848] = [_plain(30, 849),
                               _when(30, "TOXTRICITY_LOW_KEY", nature=LOW_KEY_NATURES, priority=1)]
# Tandemaus -> Maushold, Dunsparce -> Dudunsparce: the rarer look 1 in 100 (the LAST bucket, so a
# personality of 0 -- most test and scripted Pokemon -- gets the usual look)
CONDITIONAL_EVOLUTIONS[924] = [_plain(25, 925),
                               _when(25, "MAUSHOLD_FAMILY_OF_THREE", pick=[99, 100], priority=1)]
CONDITIONAL_CROSSGEN.append(dict(_when(32, "DUDUNSPARCE_THREE_SEGMENT", knows=[36], pick=[99, 100],
                                       priority=1), source=206))

assert len(MORE_FORMS) == 3 + 1 + 1 + 6 + 8 + 1 + 6 + 19 + 54 + 3 + 2 + 1 + 1 + 1 + 3, len(MORE_FORMS)
assert FIRST_LATE_SLOT + len(LATE_FORMS) - 1 < LATE_SLOT_CAP
# Every form, in slot order, and each one's slot: what the builders walk.
ALL_FORMS = FORMS + LATE_FORMS
assert len({f[0] for f in ALL_FORMS}) == len(ALL_FORMS), "duplicate form id"


def slot_of(index: int) -> int:
    """The engine slot of ALL_FORMS[index]."""
    if index < len(FORMS):
        return FIRST_FORM_SLOT + index
    return FIRST_LATE_SLOT + (index - len(FORMS))
