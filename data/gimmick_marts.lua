-- The Mega Stones, Z-Crystals and Tera Shards the Marts sell (src/gimmick_marts.lua), on top of the
-- POWER EXPRESS machine (data/vending.lua), which keeps selling every one. Hand-written: each
-- placement is a design choice (owner, 2026-12-21: themed by the town and its Gym; what fits no
-- town goes to the League's Mart; a town's items appear once its Gym is beaten).
--
-- regions[name].stores: a store `key`, the Gym `badge` that opens it (the badge's number in its
-- region's own order: Kanto 1 Boulder .. 8 Earth, Johto 1 Zephyr .. 8 Rising, Hoenn 1 Stone ..
-- 8 Rain; none = only the item's own gate), and its `items` (slugs). Every item also waits for
-- the badge count the machine asks for it (data/vending.lua `power` badges: a stone after the
-- Mega Ring, a crystal after the Z-Ring, a shard after the Tera Orb, the legendaries' at 8).
-- The region's `league` store sells every gimmick item none of its stores sell; an `extra` store
-- (Four Island) does not take its items away from the League.
--
-- where[platform][store key]: how each game's Mart is found.
--   gen3 (FireRed/LeafGreen share their lists, so do Ruby/Sapphire/Emerald): the store's
--        original stock, in order, as tests/gimmick_marts_test.lua checks against every cart;
--        a store with two lists (one grows in the story) has both.
--   gen1: the clerk's map label, and an item its stock holds where a map has two clerks.
--   gen2: the start of the store's stock (the Gold/Silver/Crystal marts registry), long enough
--        to be one list only.
-- platforms[game] = { platform, regions in order (the first one's League is the game's) }.
return {
  platforms = {
    firered = { "gen3", "kanto" }, leafgreen = { "gen3", "kanto" },
    ruby = { "gen3", "hoenn" }, sapphire = { "gen3", "hoenn" }, emerald = { "gen3", "hoenn" },
    red = { "gen1", "kanto" }, blue = { "gen1", "kanto" }, yellow = { "gen1", "kanto" },
    gold = { "gen2", "johto", "kanto" }, silver = { "gen2", "johto", "kanto" },
    crystal = { "gen2", "johto", "kanto" },
  },

  regions = {
    kanto = {
      league = "indigo",
      stores = {
        -- Brock's Rock, the Museum's fossils, his Onix's Steelix
        { key = "pewter", badge = 1, items = { "aerodactylite", "tyranitarite", "barbaracite",
          "glimmoranite", "steelixite", "diancite", "lycanium-z", "rockium-z", "rock-shard" } },
        -- Misty's Water (her Starmie), and Cerulean Cave's Mewtwo
        { key = "cerulean", badge = 2, items = { "blastoisinite", "gyaradosite", "starminite",
          "slowbronite", "swampertite", "sharpedonite", "greninjite", "feraligite", "tatsugirinite",
          "mewtwonite-x", "mewtwonite-y", "primarium-z", "waterium-z", "water-shard" } },
        -- Lt. Surge's Electric (his Raichu)
        { key = "vermilion", badge = 3, items = { "ampharosite", "manectite", "raichunite-x",
          "raichunite-y", "eelektrossite", "zeraorite", "electrium-z", "aloraichium-z", "pikanium-z",
          "electric-shard" } },
        -- Erika's Grass (her Victreebel), the Celadon Mansion's Eevee, Route 16's Snorlax
        { key = "celadon", badge = 4, items = { "venusaurite", "victreebelite", "sceptilite",
          "meganiumite", "chesnaughtite", "abomasite", "grassium-z", "decidium-z", "eevium-z",
          "snorlium-z", "grass-shard" } },
        -- Koga's Poison, and the Safari Zone's Bugs and Kangaskhan
        { key = "fuchsia", badge = 5, items = { "beedrillite", "scolipite", "dragalgite",
          "kangaskhanite", "pinsirite", "scizorite", "heracronite", "golisopite", "poisonium-z",
          "buginium-z", "poison-shard", "bug-shard" } },
        -- Sabrina's Psychic, the Fighting Dojo next door, Silph Co.'s man-made Magearna
        { key = "saffron", badge = 6, items = { "alakazite", "gardevoirite", "galladite",
          "medichamite", "meowsticite", "malamarite", "chimechite", "metagrossite", "lucarionite",
          "lucarionite-z", "hawluchanite", "scraftinite", "falinksite", "magearnite", "psychium-z",
          "fightinium-z", "kommonium-z", "psychic-shard", "fighting-shard" } },
        -- Blaine's Fire, and the Pokemon Mansion's journals on Mew
        { key = "cinnabar", badge = 7, items = { "charizardite-x", "charizardite-y", "blazikenite",
          "houndoominite", "cameruptite", "delphoxite", "emboarite", "pyroarite", "scovillainite",
          "heatranite", "firium-z", "incinium-z", "mewnium-z", "fire-shard" } },
        -- Giovanni's Ground
        { key = "viridian", badge = 8, items = { "excadrite", "garchompite", "garchompite-z",
          "groundium-z", "ground-shard" } },
        -- Pokemon Tower's Ghosts (no Gym in Lavender)
        { key = "lavender", items = { "gengarite", "banettite", "chandelurite", "golurkite",
          "sablenite", "ghostium-z", "mimikium-z", "marshadium-z", "ghost-shard" } },
        -- Lorelei's home and Icefall Cave (FireRed / LeafGreen); her Ice is at the League too
        { key = "four-island", extra = true, items = { "glalitite", "froslassite", "crabominite",
          "icium-z", "ice-shard" } },
      },
    },

    johto = {
      league = "indigo",
      stores = {
        -- Falkner's Flying, Sprout Tower's Bellsprout, the Ruins of Alph's fossil puzzles
        { key = "violet", badge = 1, items = { "pidgeotite", "staraptite", "victreebelite",
          "flyinium-z", "flying-shard", "aerodactylite", "tyranitarite", "barbaracite",
          "glimmoranite", "diancite", "lycanium-z", "rockium-z", "rock-shard" } },
        -- Bugsy's Bug (his Scizor), the Slowpoke Well, Ilex Forest's Grass
        { key = "azalea", badge = 2, items = { "scizorite", "heracronite", "pinsirite",
          "beedrillite", "scolipite", "golisopite", "slowbronite", "buginium-z", "bug-shard",
          "venusaurite", "sceptilite", "meganiumite", "chesnaughtite", "grassium-z", "decidium-z",
          "grass-shard" } },
        -- Whitney's Normal, Bill's Eevee, the Radio Tower's Electric (Dept. Store 3F)
        { key = "goldenrod", badge = 3, items = { "kangaskhanite", "lopunnite", "audinite",
          "drampanite", "eevium-z", "snorlium-z", "normalium-z", "normal-shard", "manectite",
          "raichunite-x", "raichunite-y", "eelektrossite", "zeraorite", "electrium-z",
          "aloraichium-z", "pikanium-z", "electric-shard" } },
        -- Morty's Ghost (his Gengar), and the Burned Tower's Fire
        { key = "ecruteak", badge = 4, items = { "gengarite", "banettite", "chandelurite",
          "golurkite", "sablenite", "ghostium-z", "mimikium-z", "marshadium-z", "ghost-shard",
          "charizardite-x", "charizardite-y", "blazikenite", "houndoominite", "cameruptite",
          "delphoxite", "emboarite", "pyroarite", "scovillainite", "heatranite", "firium-z",
          "incinium-z", "fire-shard" } },
        -- Jasmine's Steel (her Steelix), and the Lighthouse's Ampharos
        { key = "olivine", badge = 5, items = { "steelixite", "skarmorite", "mawilite",
          "aggronite", "metagrossite", "magearnite", "ampharosite", "steelium-z", "steel-shard" } },
        -- Chuck's Fighting, and the sea round the island
        { key = "cianwood", badge = 6, items = { "medichamite", "galladite", "lucarionite",
          "lucarionite-z", "hawluchanite", "scraftinite", "falinksite", "kommonium-z",
          "fightinium-z", "fighting-shard", "blastoisinite", "starminite", "swampertite",
          "sharpedonite", "greninjite", "feraligite", "primarium-z", "waterium-z", "water-shard" } },
        -- Pryce's Ice, and the Lake of Rage's red Gyarados
        { key = "mahogany", badge = 7, items = { "glalitite", "froslassite", "abomasite",
          "crabominite", "gyaradosite", "icium-z", "ice-shard" } },
        -- Clair's Dragon, and the Dragon's Den
        { key = "blackthorn", badge = 8, items = { "dragoninite", "salamencite", "altarianite",
          "garchompite", "garchompite-z", "latiasite", "latiosite", "dragalgite", "tatsugirinite",
          "baxcalibrite", "dragonium-z", "dragon-shard" } },
      },
    },

    hoenn = {
      league = "ever-grande",
      stores = {
        -- Roxanne's Rock, Devon Corp.'s Magearna, Petalburg Woods' Bugs
        { key = "rustboro", badge = 1, items = { "aerodactylite", "tyranitarite", "barbaracite",
          "glimmoranite", "aggronite", "diancite", "magearnite", "lycanium-z", "rockium-z",
          "rock-shard", "beedrillite", "scizorite", "heracronite", "pinsirite", "scolipite",
          "golisopite", "buginium-z", "bug-shard" } },
        -- Brawly's Fighting (Dewford has no Mart; Slateport is the next one)
        { key = "slateport", badge = 2, items = { "medichamite", "lucarionite", "lucarionite-z",
          "hawluchanite", "scraftinite", "falinksite", "kommonium-z", "fightinium-z",
          "fighting-shard" } },
        -- Wattson's Electric (his Manectric)
        { key = "mauville", badge = 3, items = { "ampharosite", "manectite", "raichunite-x",
          "raichunite-y", "eelektrossite", "zeraorite", "electrium-z", "aloraichium-z", "pikanium-z",
          "electric-shard" } },
        -- Flannery's Fire, and Mt. Chimney's Ground
        { key = "lavaridge", badge = 4, items = { "charizardite-x", "charizardite-y", "blazikenite",
          "houndoominite", "cameruptite", "delphoxite", "emboarite", "pyroarite", "scovillainite",
          "heatranite", "firium-z", "incinium-z", "fire-shard", "excadrite", "groundium-z",
          "ground-shard" } },
        -- the Herb Shop's Grass
        { key = "lavaridge-herbs", items = { "venusaurite", "victreebelite", "sceptilite",
          "meganiumite", "chesnaughtite", "grassium-z", "decidium-z", "grass-shard" } },
        -- Norman's Normal
        { key = "petalburg", badge = 5, items = { "kangaskhanite", "lopunnite", "audinite",
          "drampanite", "eevium-z", "snorlium-z", "normalium-z", "normal-shard" } },
        -- Winona's Flying (her Altaria and Skarmory)
        { key = "fortree", badge = 6, items = { "altarianite", "skarmorite", "pidgeotite",
          "staraptite", "flyinium-z", "flying-shard" } },
        -- Tate and Liza's Psychic, Steven's Metagross, the Space Center's crystals
        { key = "mossdeep", badge = 7, items = { "alakazite", "metagrossite", "meowsticite",
          "malamarite", "chimechite", "slowbronite", "psychium-z", "psychic-shard", "lunalium-z",
          "solganium-z", "ultranecrozium-z" } },
        -- Juan / Wallace's Water, and the Cave of Origin's Orbs
        { key = "sootopolis", badge = 8, items = { "blastoisinite", "gyaradosite", "starminite",
          "swampertite", "sharpedonite", "greninjite", "feraligite", "primarium-z", "waterium-z",
          "water-shard", "red-orb", "blue-orb" } },
        -- Wally's Gardevoir and Gallade: Fairy (no Gym in Verdanturf)
        { key = "verdanturf", items = { "clefablite", "floettite", "gardevoirite", "galladite",
          "mawilite", "fairium-z", "fairy-shard" } },
        -- Meteor Falls' Bagon: Dragon (no Gym in Fallarbor)
        { key = "fallarbor", items = { "salamencite", "dragoninite", "garchompite",
          "garchompite-z", "latiasite", "latiosite", "dragalgite", "baxcalibrite", "tatsugirinite",
          "dragonium-z", "dragon-shard" } },
      },
    },
  },

  where = {
    gen3 = {
      -- FireRed / LeafGreen
      viridian = { { 4, 13, 14, 18 } },
      pewter = { { 4, 13, 14, 18, 17, 15, 85, 86 } },
      cerulean = { { 4, 22, 13, 14, 18, 17, 15, 85, 86 } },
      vermilion = { { 4, 22, 14, 18, 17, 16, 86 } },
      lavender = { { 3, 22, 24, 14, 18, 15, 16, 85, 83 } },
      celadon = { { 75, 76, 77, 79, 78, 73, 74 } },           -- Dept. Store 5F, the X items
      fuchsia = { { 2, 3, 22, 24, 23, 84 } },
      saffron = { { 3, 21, 24, 23, 85, 84 } },
      cinnabar = { { 2, 3, 21, 24, 23, 85, 84 } },
      ["four-island"] = { { 2, 19, 20, 24, 16, 23, 85, 84 } },
      indigo = { { 2, 3, 19, 20, 24, 23, 84 } },
      -- Ruby / Sapphire / Emerald
      rustboro = { { 4, 13, 22, 14, 18, 85, 86, 77, 75, 76 }, { 4, 10, 9, 13, 22, 14, 18, 85, 86, 77, 75, 76 } },
      slateport = { { 4, 3, 13, 22, 14, 18, 85, 86, 122 } },
      mauville = { { 4, 3, 22, 14, 18, 17, 77, 75, 76, 73, 74, 78 } },
      lavaridge = { { 3, 22, 14, 18, 17, 15, 24, 83, 77 } },
      ["lavaridge-herbs"] = { { 30, 31, 32, 33 } },
      petalburg = { { 4, 13, 14, 18, 17, 85, 86, 77, 75, 76, 121 }, { 4, 3, 13, 22, 14, 18, 17, 85, 86, 77, 75, 76, 121 } },
      fortree = { { 3, 2, 22, 21, 14, 18, 17, 24, 83, 125 } },
      mossdeep = { { 2, 6, 7, 21, 23, 24, 84, 75, 76 } },
      sootopolis = { { 2, 21, 20, 23, 24, 84, 75, 76, 128 } },
      verdanturf = { { 3, 8, 22, 14, 18, 17, 15, 16, 86, 79, 81 } },
      fallarbor = { { 3, 22, 14, 18, 85, 83, 79, 77, 75, 76, 74, 73 } },
      ["ever-grande"] = { { 2, 21, 20, 19, 23, 24, 84 } },
    },
    gen1 = {
      viridian = { map = "ViridianMart" },
      pewter = { map = "PewterMart" },
      cerulean = { map = "CeruleanMart" },
      vermilion = { map = "VermilionMart" },
      lavender = { map = "LavenderMart" },
      celadon = { map = "CeladonMart5F", has = "X_ATTACK" },
      fuchsia = { map = "FuchsiaMart" },
      saffron = { map = "SaffronMart" },
      cinnabar = { map = "CinnabarMart" },
      indigo = { map = "IndigoPlateauLobby" },
    },
    gen2 = {
      violet = { "POKE_BALL", "POTION", "ESCAPE_ROPE", "ANTIDOTE" },
      azalea = { "CHARCOAL", "POKE_BALL" },
      goldenrod = { "X_SPEED", "X_SPECIAL", "X_DEFEND" },        -- Dept. Store 3F
      ecruteak = { "POKE_BALL", "GREAT_BALL", "POTION", "SUPER_POTION" },
      olivine = { "GREAT_BALL", "SUPER_POTION", "HYPER_POTION", "ANTIDOTE" },
      cianwood = { "POTION", "SUPER_POTION", "HYPER_POTION", "FULL_HEAL" },
      mahogany = { "RAGECANDYBAR" },                              -- after the Rockets leave
      blackthorn = { "GREAT_BALL", "ULTRA_BALL", "HYPER_POTION", "MAX_POTION", "FULL_HEAL", "REVIVE" },
      viridian = { "ULTRA_BALL", "HYPER_POTION", "FULL_HEAL" },
      pewter = { "GREAT_BALL", "SUPER_POTION", "SUPER_REPEL" },
      cerulean = { "GREAT_BALL", "ULTRA_BALL", "SUPER_POTION", "SUPER_REPEL" },
      lavender = { "GREAT_BALL", "POTION", "SUPER_POTION", "MAX_REPEL" },
      vermilion = { "ULTRA_BALL", "SUPER_POTION", "HYPER_POTION" },
      celadon = { "X_ACCURACY", "GUARD_SPEC" },                  -- Dept. Store 5F, the X items
      fuchsia = { "GREAT_BALL", "ULTRA_BALL", "SUPER_POTION", "HYPER_POTION" },
      saffron = { "GREAT_BALL", "ULTRA_BALL", "HYPER_POTION", "MAX_POTION", "FULL_HEAL", "X_ATTACK" },
      indigo = { "ULTRA_BALL", "MAX_REPEL" },
    },
  },
}
