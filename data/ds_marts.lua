-- The Mega Stones, Z-Crystals and Tera Shards the Marts of the DS games sell (src/gen4/marts.lua), as data/gimmick_marts.lua
-- has it for the others: each town by its theme once its Gym is beaten, the League what no town sells, each item no
-- sooner than its own Badge count. The Department Stores' and Driftveil Market's counters keep selling every one.
-- HeartGold and SoulSilver have the towns of Johto and Kanto from that file; Unova is here. Hand-written.
--
-- where[platform][store]: `map` of the Mart whose first clerk sells them, or `clerk`, the number of a counter.
return {
  platforms = {
    heartgold = { "heartgold", "johto", "kanto" }, soulsilver = { "heartgold", "johto", "kanto" },
    black = { "black", "unova" }, white = { "black", "unova" },
  },
  regions = {
    unova = {
      league = "league",
      stores = {
        -- the Gym of three: Cilan's Grass, Chili's Fire, Cress's Water
        { key = "striaton", badge = 1, items = { "venusaurite", "victreebelite", "sceptilite", "meganiumite",
          "chesnaughtite", "abomasite", "grassium-z", "decidium-z", "grass-shard", "charizardite-x", "charizardite-y",
          "blazikenite", "delphoxite", "emboarite", "pyroarite", "scovillainite", "firium-z", "incinium-z",
          "fire-shard", "blastoisinite", "swampertite", "greninjite", "feraligite", "starminite", "primarium-z",
          "waterium-z", "water-shard" } },
        -- Lenora's Normal, and the fossils of her Museum
        { key = "nacrene", badge = 2, items = { "kangaskhanite", "lopunnite", "audinite", "drampanite", "eevium-z",
          "snorlium-z", "normalium-z", "normal-shard", "aerodactylite", "tyranitarite", "barbaracite", "glimmoranite",
          "diancite", "lycanium-z", "rockium-z", "rock-shard" } },
        -- Burgh's Bug
        { key = "castelia", badge = 3, items = { "beedrillite", "scizorite", "heracronite", "pinsirite", "scolipite",
          "golisopite", "buginium-z", "bug-shard" } },
        -- Elesa's Electric, and the Musical Theater's Fairy
        { key = "nimbasa", badge = 4, items = { "ampharosite", "manectite", "raichunite-x", "raichunite-y",
          "eelektrossite", "zeraorite", "electrium-z", "aloraichium-z", "pikanium-z", "electric-shard", "clefablite",
          "floettite", "gardevoirite", "mawilite", "fairium-z", "fairy-shard" } },
        -- Clay's Ground (his Excadrill), and the Steel of Chargestone Cave next door
        { key = "driftveil", badge = 5, items = { "excadrite", "garchompite", "garchompite-z", "cameruptite",
          "groundium-z", "ground-shard", "steelixite", "skarmorite", "aggronite", "metagrossite", "magearnite",
          "steelium-z", "steel-shard" } },
        -- Skyla's Flying, and Celestial Tower's Ghosts (its Chandelure)
        { key = "mistralton", badge = 6, items = { "altarianite", "pidgeotite", "staraptite", "flyinium-z",
          "flying-shard", "gengarite", "banettite", "chandelurite", "golurkite", "sablenite", "ghostium-z",
          "mimikium-z", "marshadium-z", "ghost-shard" } },
        -- Brycen's Ice
        { key = "icirrus", badge = 7, items = { "glalitite", "froslassite", "crabominite", "icium-z", "ice-shard" } },
        -- Drayden's and Iris's Dragon
        { key = "opelucid", badge = 8, items = { "dragoninite", "salamencite", "latiasite", "latiosite", "dragalgite",
          "tatsugirinite", "baxcalibrite", "dragonium-z", "dragon-shard" } },
        -- the sea before Undella (no Gym)
        { key = "undella", items = { "gyaradosite", "sharpedonite", "slowbronite", "red-orb", "blue-orb" } },
      },
    },
  },
  where = {
    heartgold = {
      violet = { map = 157 }, azalea = { map = 165 }, goldenrod = { clerk = 5 }, ecruteak = { map = 79 }, olivine = { map = 227 },
      cianwood = { clerk = 11 }, mahogany = { clerk = 29 }, blackthorn = { map = 292 },
      viridian = { map = 500 }, pewter = { map = 474 }, cerulean = { map = 426 }, vermilion = { map = 360 },
      lavender = { map = 433 }, celadon = { clerk = 22 }, fuchsia = { map = 478 }, saffron = { map = 409 },
      indigo = { clerk = 13 },
    },
    black = {
      striaton = { map = "zone:8" }, nacrene = { map = "zone:20" }, castelia = { map = "zone:41" }, nimbasa = { map = "zone:65" },
      driftveil = { map = "zone:99" }, mistralton = { map = "zone:109" }, icirrus = { map = "zone:115" },
      opelucid = { map = "zone:122" }, undella = { map = "zone:413" }, league = { map = "zone:146" },
    },
  },
}
