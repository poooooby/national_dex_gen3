-- The vending machines (src/vending.lua, src/vending_screen.lua): stationary NPCs this mod places
-- on a map that open a touch-screen shop of their own. Hand-written, like data/shops.lua.
--
-- places where the machine stands, one per group of carts: `games`, `map` (the map's name
--        WITHOUT the game prefix: EM_ / RU_ / SA_ / FR_ / LG_ are added for the running game),
--        `x`, `y` its tile, `store` the name tools/build_docs.lua lists it under
-- sprite the machine's 16 x 32 overworld picture (one frame; its bottom half stands on the tile)
-- bezel  the screen's frame colours, taken from that picture so the two match: body (the top
--        half), lower (the lower body), trim (the shaded edge), outline, screen (the glass) and
--        accent (the picture on the glass)
-- tabs   what it sells, by tab (item slugs, as data/shops.lua spells them); an ALL tab comes
--        first. typeTabs: one more tab per move type the stock's TMs teach
-- badges how many Gym Badges the player needs before the machine sells an item (by slug, or for
--        a TM by its move); unlisted items need none. Taken from where each item turns up in its
--        newest game with badges (Scarlet / Violet, else Sword / Shield, else Legends: Arceus,
--        by area and gym order); post-game and DLC finds need all 8. An item only in a DLC there
--        takes its tier from the game before (the trade items, the Sweets, Razor Fang, Black
--        Augurite); Metal Alloy has no game before, so it needs 8
local tms = {}
for n = 51, 164 do tms[#tms + 1] = "tm" .. n end

local HOENN = { "ruby", "sapphire", "emerald" }
local KANTO = { "firered", "leafgreen" }

-- { [badges] = { names } } -> { [name] = badges }
local function byBadges(tiers)
  local out = {}
  for n, names in pairs(tiers) do
    for _, name in ipairs(names) do out[name] = n end
  end
  return out
end

return {
  { id = "evo",
    places = {
      { games = HOENN, map = "LILYCOVE_CITY_DEPARTMENT_STORE_2F", x = 5, y = 2,
        store = "Lilycove Dept. Store 2F (evolution item machine)" },
      { games = KANTO, map = "CELADON_CITY_DEPARTMENT_STORE_4F", x = 9, y = 5,
        store = "Celadon Dept. Store 4F (evolution item machine)" },
    },
    title = "EVO EXPRESS",
    sprite = "assets/shop/EVOvendor2.png",
    bezel = { body = { 193, 99, 221 }, lower = { 114, 88, 191 }, trim = { 160, 99, 221 },
              outline = { 82, 82, 106 }, screen = { 211, 234, 234 }, accent = { 24, 180, 164 } },
    tabs = {
      { label = "STONES", add = { "dawn-stone", "dusk-stone", "shiny-stone", "ice-stone",
                                  "black-augurite", "peat-block" } },
      { label = "TRADE", add = { "linking-cord", "protector", "electirizer", "magmarizer",
                                 "dubious-disc", "reaper-cloth", "sachet", "whipped-dream" } },
      { label = "HELD", add = { "razor-claw", "razor-fang", "oval-stone", "leaders-crest",
                                "strawberry-sweet", "berry-sweet", "love-sweet", "star-sweet",
                                "clover-sweet", "flower-sweet", "ribbon-sweet" } },
      { label = "SPECIAL", add = { "tart-apple", "sweet-apple", "syrupy-apple",
                                   "cracked-pot", "chipped-pot", "unremarkable-teacup", "masterpiece-teacup",
                                   "auspicious-armor", "malicious-armor", "metal-alloy",
                                   "scroll-of-darkness", "scroll-of-waters",
                                   "galarica-cuff", "galarica-wreath" } },
      -- what changes a Pokemon's form without evolving it (data/form_changes.lua)
      { label = "FORMS", add = { "gracidea", "reveal-glass", "zygarde-cube", "prison-bottle", "rotom-catalog",
          "red-nectar", "yellow-nectar", "pink-nectar", "purple-nectar",
          "dna-splicers", "n-solarizer", "n-lunarizer", "reins-of-unity", "grooming-clippers", "ability-patch", "ashs-cap",
          "space-meteorite", "costume-trunk", "cap-case" } },
    },
    badges = byBadges({
      [1] = { "sachet", "whipped-dream", "cracked-pot" },
      [2] = { "dusk-stone", "linking-cord", "razor-fang", "strawberry-sweet", "berry-sweet", "love-sweet",
              "star-sweet", "clover-sweet", "flower-sweet", "ribbon-sweet" },
      [3] = { "dawn-stone", "shiny-stone", "oval-stone", "peat-block", "black-augurite", "tart-apple",
              "sweet-apple", "chipped-pot", "scroll-of-darkness", "scroll-of-waters", "protector",
              "electirizer", "magmarizer", "dubious-disc", "reaper-cloth" },
      [4] = { "ice-stone", "razor-claw", "auspicious-armor", "malicious-armor" },
      [5] = { "leaders-crest", "syrupy-apple", "unremarkable-teacup", "galarica-cuff", "galarica-wreath" },
      [7] = { "masterpiece-teacup" },
      [8] = { "metal-alloy" },
    }) },
  { id = "held",
    places = {
      { games = HOENN, map = "LILYCOVE_CITY_DEPARTMENT_STORE_2F", x = 6, y = 2,
        store = "Lilycove Dept. Store 2F (held item machine)" },
      { games = KANTO, map = "CELADON_CITY_DEPARTMENT_STORE_4F", x = 8, y = 5,
        store = "Celadon Dept. Store 4F (held item machine)" },
    },
    title = "HELD EXPRESS",
    sprite = "assets/shop/HELDvendor2.png",
    bezel = { body = { 232, 122, 64 }, lower = { 186, 82, 52 }, trim = { 214, 98, 56 },
              outline = { 82, 82, 106 }, screen = { 211, 234, 234 }, accent = { 200, 156, 48 } },
    -- what a game already has sells too (Emerald's own Choice Band, Gold's Leftovers); one it has
    -- no item for is left off
    tabs = {
      { label = "POWER", add = { "choice-band", "choice-specs", "choice-scarf", "life-orb", "expert-belt",
          "muscle-band", "wise-glasses", "metronome", "punching-glove", "loaded-dice", "throat-spray",
          "silk-scarf", "black-belt", "black-glasses", "charcoal", "dragon-fang", "hard-stone", "magnet",
          "metal-coat", "miracle-seed", "mystic-water", "never-melt-ice", "poison-barb", "sharp-beak",
          "silver-powder", "soft-sand", "spell-tag", "twisted-spoon", "fairy-feather",
          "sea-incense", "wave-incense", "odd-incense", "rock-incense", "rose-incense",
          "flame-plate", "splash-plate", "zap-plate", "meadow-plate", "icicle-plate", "fist-plate",
          "toxic-plate", "earth-plate", "sky-plate", "mind-plate", "insect-plate", "stone-plate",
          "spooky-plate", "draco-plate", "dread-plate", "iron-plate", "pixie-plate",
          "normal-gem", "fire-gem", "water-gem", "electric-gem", "grass-gem", "ice-gem", "fighting-gem",
          "poison-gem", "ground-gem", "flying-gem", "psychic-gem", "bug-gem", "rock-gem", "ghost-gem",
          "dragon-gem", "dark-gem", "steel-gem", "fairy-gem",
          "scope-lens", "kings-rock", "wide-lens", "zoom-lens", "quick-claw",
          "light-ball", "thick-club", "lucky-punch", "stick", "deep-sea-tooth", "deep-sea-scale",
          "metal-powder", "quick-powder", "soul-dew", "adamant-orb", "lustrous-orb", "griseous-orb" } },
      { label = "GUARD", add = { "focus-sash", "focus-band", "assault-vest", "eviolite", "rocky-helmet",
          "air-balloon", "weakness-policy", "blunder-policy", "covert-cloak", "clear-amulet", "ability-shield",
          "safety-goggles", "protective-pads", "heavy-duty-boots", "utility-umbrella", "bright-powder",
          "lax-incense", "white-herb", "mental-herb", "power-herb", "mirror-herb", "shell-bell", "leftovers",
          "black-sludge", "big-root", "shed-shell", "eject-button", "eject-pack", "red-card",
          "absorb-bulb", "cell-battery", "luminous-moss", "snowball", "adrenaline-orb", "booster-energy",
          "room-service" } },
      { label = "FIELD", add = { "light-clay", "damp-rock", "heat-rock", "smooth-rock", "icy-rock",
          "terrain-extender", "electric-seed", "grassy-seed", "misty-seed", "psychic-seed", "grip-claw",
          "binding-band", "toxic-orb", "flame-orb", "sticky-barb", "iron-ball", "lagging-tail", "full-incense",
          "ring-target", "float-stone" } },
      { label = "BERRIES", add = { "cheri-berry", "chesto-berry", "pecha-berry", "rawst-berry", "aspear-berry",
          "leppa-berry", "oran-berry", "persim-berry", "lum-berry", "sitrus-berry", "figy-berry", "wiki-berry",
          "mago-berry", "aguav-berry", "iapapa-berry", "liechi-berry", "ganlon-berry", "salac-berry",
          "petaya-berry", "apicot-berry", "lansat-berry", "starf-berry", "enigma-berry", "micle-berry",
          "custap-berry", "jaboca-berry", "rowap-berry", "kee-berry", "maranga-berry",
          "occa-berry", "passho-berry", "wacan-berry", "rindo-berry", "yache-berry", "chople-berry",
          "kebia-berry", "shuca-berry", "coba-berry", "payapa-berry", "tanga-berry", "charti-berry",
          "kasib-berry", "haban-berry", "colbur-berry", "babiri-berry", "chilan-berry", "roseli-berry" } },
      { label = "GROWTH", add = { "macho-brace", "power-weight", "power-bracer", "power-belt", "power-lens",
          "power-band", "power-anklet", "exp-share", "lucky-egg", "soothe-bell", "amulet-coin", "luck-incense",
          "cleanse-tag", "pure-incense", "smoke-ball", "everstone", "destiny-knot" } },
      -- what a Pokemon holds to change its form (data/form_changes.lua); the Plates are in POWER
      { label = "FORMS", add = { "griseous-core", "adamant-crystal", "lustrous-globe",
          "wellspring-mask", "hearthflame-mask", "cornerstone-mask", "rusted-sword", "rusted-shield",
          "shock-drive", "burn-drive", "chill-drive", "douse-drive",
          "fighting-memory", "flying-memory", "poison-memory", "ground-memory", "rock-memory",
          "bug-memory", "ghost-memory", "steel-memory", "fire-memory", "water-memory", "grass-memory",
          "electric-memory", "psychic-memory", "ice-memory", "dragon-memory", "dark-memory",
          "fairy-memory" } },
    },
    -- the strongest ones once the player has shown they can battle
    badges = byBadges({
      [2] = { "expert-belt", "muscle-band", "wise-glasses", "metronome", "wide-lens", "zoom-lens",
              "white-herb", "mental-herb", "power-herb", "shell-bell", "big-root", "shed-shell" },
      [3] = { "rocky-helmet", "air-balloon", "eject-button", "red-card", "eject-pack", "blunder-policy",
              "throat-spray", "light-clay", "damp-rock", "heat-rock", "smooth-rock", "icy-rock",
              "terrain-extender", "toxic-orb", "flame-orb" },
      [4] = { "focus-sash", "eviolite", "weakness-policy", "covert-cloak", "clear-amulet", "heavy-duty-boots",
              "safety-goggles", "protective-pads", "utility-umbrella", "mirror-herb", "loaded-dice",
              "punching-glove", "booster-energy", "ability-shield" },
      [5] = { "choice-band", "choice-specs", "choice-scarf", "life-orb", "assault-vest", "leftovers" },
    }) },
  { id = "tm",
    places = {
      { games = HOENN, map = "LILYCOVE_CITY_DEPARTMENT_STORE_4F", x = 8, y = 2,
        store = "Lilycove Dept. Store 4F (TM machine)" },
      { games = KANTO, map = "CELADON_CITY_DEPARTMENT_STORE_2F", x = 9, y = 5,
        store = "Celadon Dept. Store 2F (TM machine)" },
    },
    title = "TM EXPRESS",
    sprite = "assets/shop/TMvendor2.png",
    bezel = { body = { 88, 116, 232 }, lower = { 79, 165, 200 }, trim = { 88, 155, 232 },
              outline = { 82, 82, 106 }, screen = { 211, 234, 234 }, accent = { 224, 152, 73 } },
    tabs = { { label = "ALL", add = tms } },
    typeTabs = true,
    -- (by move; the rest need none: Ice Fang, Stealth Rock, Tailwind, Nasty Plot, Play Rough...)
    badges = byBadges({
      [1] = { "THUNDER_FANG", "ACROBATICS", "SNARL", "FLING", "DRAIN_PUNCH", "BODY_PRESS", "FLASH_CANNON",
              "POWER_GEM", "LIQUIDATION", "AURA_SPHERE", "HEAVY_SLAM", "ELECTRIC_TERRAIN", "PSYCHIC_TERRAIN",
              "MISTY_TERRAIN", "BUG_BUZZ", "BRAVE_BIRD", "RETALIATE" },
      [2] = { "FIRE_FANG", "CHARGE_BEAM", "BULLDOZE", "HEX", "LOW_SWEEP", "DRAGON_TAIL", "SNOWSCAPE", "U_TURN",
              "SHADOW_CLAW", "FOUL_PLAY", "PSYCHIC_FANGS", "SEED_BOMB", "STOMPING_TANTRUM", "IRON_HEAD",
              "X_SCISSOR", "ENERGY_BALL", "FOCUS_BLAST", "TRICK_ROOM" },
      [3] = { "FLAME_CHARGE", "AVALANCHE", "VOLT_SWITCH", "SMART_STRIKE", "PSYSHOCK", "TOXIC_SPIKES",
              "DARK_PULSE", "EARTH_POWER", "PHANTOM_FORCE", "BRINE" },
      [4] = { "ZEN_HEADBUTT", "POISON_JAB", "GUNK_SHOT", "POLLEN_PUFF", "GIGA_IMPACT", "HURRICANE" },
      [5] = { "DRAGON_PULSE" },
      [6] = { "FLARE_BLITZ", "ASSURANCE" },
      [7] = { "WILD_CHARGE", "STONE_EDGE", "LEAF_STORM" },
      [8] = { "DAZZLING_GLEAM", "ICE_SPINNER", "CLOSE_COMBAT",
              -- (Scarlet / Violet's DLC)
              "GRAVITY", "SMACK_DOWN", "GYRO_BALL", "BUG_BITE", "VACUUM_WAVE", "LUNGE", "HIGH_HORSEPOWER", "SCALD",
              "HEAT_CRASH", "SOLAR_BLADE", "FLIP_TURN", "DUAL_WINGBEAT", "SCALE_SHOT", "PETAL_BLIZZARD",
              "ELECTROWEB", "SLUDGE_WAVE", "EXPANDING_FORCE", "SKITTER_SMACK", "THROAT_CHOP", "BREAKING_SWIPE",
              -- (Sword / Shield's Wyndon and Battle Tower)
              "POWER_SWAP", "GUARD_SWAP", "SPEED_SWAP", "WONDER_ROOM", "MAGIC_ROOM", "RAZOR_SHELL",
              "MYSTICAL_FIRE" },
    }) },
  { id = "gear",
    places = {
      { games = HOENN, map = "LILYCOVE_CITY_DEPARTMENT_STORE_2F", x = 7, y = 2,
        store = "Lilycove Dept. Store 2F (Ball and training machine)" },
      { games = KANTO, map = "CELADON_CITY_DEPARTMENT_STORE_2F", x = 8, y = 5,
        store = "Celadon Dept. Store 2F (Ball and training machine)" },
    },
    title = "TRAINER EXPRESS",
    sprite = "assets/shop/GEARvendor2.png",
    bezel = { body = { 92, 178, 108 }, lower = { 52, 128, 98 }, trim = { 74, 154, 92 },
              outline = { 82, 82, 106 }, screen = { 211, 234, 234 }, accent = { 184, 52, 66 } },
    -- (data/training.lua; the Charms are given for the Pokedex, never sold)
    tabs = {
      { label = "BALLS", add = { "heal-ball", "dusk-ball", "quick-ball", "dream-ball", "beast-ball" } },
      { label = "TRAIN", add = { "health-feather", "muscle-feather", "resist-feather", "genius-feather",
          "clever-feather", "swift-feather", "bottle-cap", "gold-bottle-cap", "ability-capsule" } },
      { label = "MINTS", add = { "lonely-mint", "brave-mint", "adamant-mint", "naughty-mint", "bold-mint", "relaxed-mint",
          "impish-mint", "lax-mint", "timid-mint", "hasty-mint", "serious-mint", "jolly-mint", "naive-mint",
          "modest-mint", "mild-mint", "quiet-mint", "rash-mint", "calm-mint", "gentle-mint", "sassy-mint",
          "careful-mint" } },
    },
    badges = byBadges({
      [2] = { "health-feather", "muscle-feather", "resist-feather", "genius-feather", "clever-feather",
              "swift-feather" },
      [3] = { "dusk-ball", "quick-ball" },
      [5] = { "dream-ball" },
      [6] = { "ability-capsule", "lonely-mint", "brave-mint", "adamant-mint", "naughty-mint", "bold-mint", "relaxed-mint",
              "impish-mint", "lax-mint", "timid-mint", "hasty-mint", "serious-mint", "jolly-mint",
              "naive-mint", "modest-mint", "mild-mint", "quiet-mint", "rash-mint", "calm-mint", "gentle-mint",
              "sassy-mint", "careful-mint" },
      [7] = { "bottle-cap", "beast-ball" },
      [8] = { "gold-bottle-cap" },
    }) },
  { id = "power",
    places = {
      { games = HOENN, map = "LILYCOVE_CITY_DEPARTMENT_STORE_4F", x = 9, y = 2,
        store = "Lilycove Dept. Store 4F (Mega Stone, Z-Crystal and Tera Shard machine)" },
      { games = KANTO, map = "CELADON_CITY_DEPARTMENT_STORE_ROOF", x = 8, y = 3,
        store = "Celadon Dept. Store Rooftop (Mega Stone, Z-Crystal and Tera Shard machine)" },
    },
    title = "POWER EXPRESS",
    sprite = "assets/shop/POWERvendor2.png",
    bezel = { body = { 236, 184, 48 }, lower = { 184, 124, 28 }, trim = { 214, 156, 40 },
              outline = { 82, 82, 106 }, screen = { 211, 234, 234 }, accent = { 240, 120, 200 } },
    -- (data/gimmicks.lua; the Mega Ring, the Z-Ring and the Tera Orb come with Gym Badges, never sold)
    tabs = {
      { label = "MEGA", add = {
          "venusaurite", "charizardite-x", "charizardite-y", "blastoisinite", "beedrillite",
          "pidgeotite", "raichunite-x", "raichunite-y", "clefablite", "alakazite", "victreebelite",
          "slowbronite", "gengarite", "kangaskhanite", "starminite", "pinsirite", "gyaradosite",
          "aerodactylite", "dragoninite", "mewtwonite-x", "mewtwonite-y", "meganiumite", "feraligite",
          "ampharosite", "steelixite", "scizorite", "heracronite", "skarmorite", "houndoominite",
          "tyranitarite", "sceptilite", "blazikenite", "swampertite", "gardevoirite", "sablenite",
          "mawilite", "aggronite", "medichamite", "manectite", "sharpedonite", "cameruptite",
          "altarianite", "banettite", "chimechite", "absolite", "absolite-z", "glalitite",
          "salamencite", "metagrossite", "latiasite", "latiosite", "staraptite", "lopunnite",
          "garchompite", "garchompite-z", "lucarionite", "lucarionite-z", "abomasite", "galladite",
          "froslassite", "heatranite", "darkranite", "emboarite", "excadrite", "audinite", "scolipite",
          "scraftinite", "eelektrossite", "chandelurite", "golurkite", "chesnaughtite", "delphoxite",
          "greninjite", "pyroarite", "floettite", "meowsticite", "malamarite", "barbaracite",
          "dragalgite", "hawluchanite", "zygardite", "diancite", "crabominite", "golisopite",
          "drampanite", "magearnite", "zeraorite", "falinksite", "scovillainite", "glimmoranite",
          "tatsugirinite", "baxcalibrite", "red-orb", "blue-orb" } },
      { label = "Z-POWER", add = {
          "normalium-z", "fightinium-z", "flyinium-z", "poisonium-z", "groundium-z", "rockium-z",
          "buginium-z", "ghostium-z", "steelium-z", "firium-z", "waterium-z", "grassium-z",
          "electrium-z", "psychium-z", "icium-z", "dragonium-z", "darkinium-z", "fairium-z",
          "aloraichium-z", "decidium-z", "eevium-z", "incinium-z", "kommonium-z", "lunalium-z",
          "lycanium-z", "marshadium-z", "mewnium-z", "mimikium-z", "pikanium-z", "primarium-z",
          "snorlium-z", "solganium-z", "tapunium-z", "ultranecrozium-z" } },
      { label = "TERA", add = {
          "normal-shard", "fighting-shard", "flying-shard", "poison-shard", "ground-shard",
          "rock-shard", "bug-shard", "ghost-shard", "steel-shard", "fire-shard", "water-shard",
          "grass-shard", "electric-shard", "psychic-shard", "ice-shard", "dragon-shard", "dark-shard",
          "fairy-shard", "stellar-shard" } },
    },
    -- (a stone after the Mega Ring, a crystal after the Z-Ring, a shard after the Tera Orb; the
    -- legendaries' and the orbs with all 8)
    badges = byBadges({
      [2] = {
        "venusaurite", "charizardite-x", "charizardite-y", "blastoisinite", "beedrillite",
        "pidgeotite", "raichunite-x", "raichunite-y", "clefablite", "alakazite", "victreebelite",
        "slowbronite", "gengarite", "kangaskhanite", "starminite", "pinsirite", "gyaradosite",
        "aerodactylite", "dragoninite", "meganiumite", "feraligite", "ampharosite", "steelixite",
        "scizorite", "heracronite", "skarmorite", "houndoominite", "tyranitarite", "sceptilite",
        "blazikenite", "swampertite", "gardevoirite", "sablenite", "mawilite", "aggronite",
        "medichamite", "manectite", "sharpedonite", "cameruptite", "altarianite", "banettite",
        "chimechite", "absolite", "absolite-z", "glalitite", "salamencite", "metagrossite",
        "staraptite", "lopunnite", "garchompite", "garchompite-z", "lucarionite", "lucarionite-z",
        "abomasite", "galladite", "froslassite", "emboarite", "excadrite", "audinite", "scolipite",
        "scraftinite", "eelektrossite", "chandelurite", "golurkite", "chesnaughtite", "delphoxite",
        "greninjite", "pyroarite", "floettite", "meowsticite", "malamarite", "barbaracite",
        "dragalgite", "hawluchanite", "crabominite", "golisopite", "drampanite", "falinksite",
        "scovillainite", "glimmoranite", "tatsugirinite", "baxcalibrite" },
      [4] = { "normalium-z", "fightinium-z", "flyinium-z", "poisonium-z", "groundium-z", "rockium-z", "buginium-z",
"ghostium-z", "steelium-z", "firium-z", "waterium-z", "grassium-z", "electrium-z", "psychium-z",
"icium-z", "dragonium-z", "darkinium-z", "fairium-z" },
      [5] = { "aloraichium-z", "decidium-z", "eevium-z", "incinium-z", "kommonium-z", "lycanium-z", "mimikium-z",
"pikanium-z", "primarium-z", "snorlium-z" },
      [6] = { "normal-shard", "fighting-shard", "flying-shard", "poison-shard", "ground-shard", "rock-shard",
"bug-shard", "ghost-shard", "steel-shard", "fire-shard", "water-shard", "grass-shard",
"electric-shard", "psychic-shard", "ice-shard", "dragon-shard", "dark-shard", "fairy-shard" },
      [8] = { "darkranite", "diancite", "heatranite", "latiasite", "latiosite", "magearnite", "mewtwonite-x",
"mewtwonite-y", "zeraorite", "zygardite", "red-orb", "blue-orb", "lunalium-z", "marshadium-z",
"mewnium-z", "solganium-z", "tapunium-z", "ultranecrozium-z", "stellar-shard" },
    }) },
}
