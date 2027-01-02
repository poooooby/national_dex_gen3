-- Option access and generator tuning.
--
-- Player-facing options (options.lua is the schema; one reader each below):
--   enabled         "on" | "off"       MODERN SPAWNS ("off": the game's own tables)
--   max_generation  "1" .. "9"         GENERATIONS (Gen 1 only .. Gen 1-9)
--                   "custom"           the gen_1 .. gen_9 toggles (Config.generations)
--   gen_x           true | false       GENERATION X (adds generation 10, Config.genX)
--   spawn_mode, time_of_day, legendaries, shiny_chain, seed, reroll_seed
--
-- SpawnConfig holds every tuning number the generator uses, so balancing is
-- one table rather than magic numbers spread through generator.lua. These are
-- starting points, not constants the rest of the code relies on.

local Config = {}

Config.MOD_ID = "modern_spawns"
Config.DEFAULT_ENABLED = "on"
Config.DEFAULT_MAX_GENERATION = "9"
Config.MAX_GENERATION = 9

-- National dex number that closes each generation. The tenth is Generation X,
-- WoobleDex's fan-made starters (#1026-1034): not a GENERATIONS choice, only
-- the GENERATION X toggle (Config.genX) lets them in.
Config.GENERATION_DEX_END = { 151, 251, 386, 493, 649, 721, 809, 905, 1025, 1034 }
Config.GEN_X = 10

function Config.generationOfDex(dex)
  dex = tonumber(dex)
  if not dex then return nil end
  for gen, last in ipairs(Config.GENERATION_DEX_END) do
    if dex <= last then return gen end
  end
  return nil
end

Config.SpawnConfig = {
  -- how many preceding maps (in the game's own map order) count as "recent"
  history_window_maps = 3,
  -- a candidate this far outside a slot's level window drops out of the
  -- first (strict) candidate tier
  strict_level_distance = 10,
  -- only the best N scorers of a role are drawn from, weighted by score
  top_candidates = 8,
  -- how a role's winner is drawn, per SPAWN MODE: the best `top` scorers,
  -- weighted by (score above the worst of them + 1) ^ `power`. SEEDED favors
  -- the best fit; the modes that redraw spread wider so redraws differ.
  -- LEGENDARIES ON: a hosted legendary replaces 1 in `chance` encounters on
  -- its home maps (mythicals 1 in `mythical_chance`, Ultra Beasts 1 in
  -- `ultra_beast_chance`). Each species gets its
  -- best `homes_per_species` maps whose levels are within `level_tolerance`
  -- of its own and whose habitat or theme fits it. Once owned, it stops.
  legendary = {
    chance = 1024,
    mythical_chance = 2048,
    ultra_beast_chance = 1024,
    homes_per_species = 2,
    level_tolerance = 10,
    -- a host map's table must reach this level: no legendary on early routes
    min_level = 30,
    -- species per map table, so homes spread out instead of every
    -- legendary crowding into the last high-level cave
    max_per_map = 3,
    -- extra score for a map whose theme matches a type (Electric in the
    -- Power Plant, Ice in Seafoam): the strongest "belongs here" signal
    theme_bonus = 40,
  },
  -- A first-stage species whose base stats total at most `max_bst` counts as
  -- available from `floor_level` on an early slot even when its observed wild
  -- levels start later (most modern species are met at higher levels by game
  -- design, not because they are strong). `penalty` keeps species with
  -- observed data ahead in a close call. See generator.lua effectiveLo.
  plausible_basic = { max_bst = 340, floor_level = 2, penalty = -4 },
  -- `top` caps the shortlist, `window` drops anything more than that many
  -- score points below the best fit, and weight = exp((score - best) /
  -- temperature): a higher temperature spreads the draw wider. SEEDED
  -- (LIMITED) is the classic mode: the tightest draw, and `resemble` adds
  -- that much per type a replacement shares with the species it replaces,
  -- so a table keeps its original character. COMPLETE keeps the wider draw
  -- its coverage needs, and the modes that redraw spread widest.
  selection = {
    seeded = { top = 12, window = 20, temperature = 10, resemble = 8 },
    map = { top = 32, window = 40, temperature = 14 },
    random = { top = 48, window = 50, temperature = 16 },
    -- COMPLETE: `stage_penalty` per evolution stage past the first (plus
    -- `mid_stage_penalty` for one that evolves further, so a final second
    -- stage wins over a middle one) and
    -- `repeat_penalty` per seat a species already holds elsewhere, so the
    -- primaries are mostly first stages and spread over more species; a role
    -- under `complete.min_share` takes a first stage only
    -- (`small_role_first_stage`)
    complete = { top = 24, window = 30, temperature = 12, stage_penalty = -15, mid_stage_penalty = -15,
                 small_role_first_stage = true, repeat_penalty = -10 },
    -- RANDOM: nothing is scored; any species may live anywhere (generator.lua
    -- dealDeck, and `choose` for the tables without pools). Once every species
    -- has a home, more are dealt until `fill` of all the rooms are taken, so
    -- a route is about as varied as COMPLETE's.
    randomized = { anywhere = true, fill = 0.4 },
  },
  -- COMPLETE DEX's coverage pass (generator.lua buildAtlas): each species
  -- not already a primary goes to one role, drawn like `selection` among the
  -- best `top` within `window`; `pool_penalty` per species a role already
  -- holds spreads the extras across the game instead of piling them up.
  -- A role holds as many species as keep `min_share` percent of the table's
  -- encounters each (at most `max_pool`), and with `evolved_by_evolving` a
  -- species that evolves from a catchable one gets no seat of its own. The
  -- cart's own species go back into at most `original_homes` of the roles
  -- they held (their biggest), so none ends up on every route.
  complete = { top = 16, window = 25, temperature = 8, pool_penalty = -12, max_pool = 8,
               min_share = 5, evolved_by_evolving = true, original_homes = 3 },
  -- a slot this many levels below a species' evolve level is implausible
  evolve_tolerance = 3,

  scoring = {
    level_overlap = 30,
    level_distance = -2,      -- per level outside the window
    typical_distance = -0.5,  -- per level between typical level and slot mid
    underleveled = -60,       -- slot is below the species' evolve level
    overleveled = -10,        -- slot is far above a base form's evolve level
    terrain_match = 20,
    terrain_partial = 8,      -- cave table, grass-only species
    habitat_match = 20,
    habitat_extra = 4,        -- per additional shared habitat
    habitat_generic = 4,      -- only a "route"/"general" tag in common
    type_match = 12,          -- per type shared with the replaced species
    map_type = 20,            -- type the map favors (GHOST in a tower...)
    rarity_match = 5,
    rarity_mismatch = -15,    -- two or more rarity steps apart
    new_species = 10,
    new_generation = 8,
    same_area = 15,           -- species already on another floor of this place
    -- an estimated profile (no PokéAPI wild data) is a guess; observed data
    -- should win a close call
    estimated_profile = -12,
    -- Gen 2 only: a night-only role given a species the game only shows by
    -- day (or the reverse), and a night role given a night species
    time_mismatch = -30,
    time_match = 12,
    -- TIME OF DAY SPAWNS (PREFER / STRICT; never read while OFF): a day or night
    -- roster given a species that keeps to that time, or to the other one, and
    -- the night roster keeping the day roster's species for a role when that
    -- species is not a day one (Rattata stays out, Pidgey goes to bed)
    tod_match = 6,
    tod_mismatch = -8,
    tod_keep = 15,

    same_species_current = -80,
    same_family_current = -40,
    same_species_previous = -100,
    same_species_recent = -70,
    same_family_recent = -45,
    generation_overrepresented = -10,
  },
  -- TIME OF DAY SPAWNS: COMPLETE draws a slot's species from its pool with
  -- weight `off_hours` for a species of the current time (or of none) and 1
  -- for one of the other time; STRICT gives a species that only comes out at
  -- the other time 0.
  time_of_day = { off_hours = 3 },
}

-- TRAINER TEAMS (src/trainers.lua): how a trainer's families are re-picked
-- and when a replacement evolves. Never read by the wild generator.
Config.TrainerConfig = {
  -- a trainer's replacement family is drawn among the best `top` scorers,
  -- weighted exp((score - best) / temperature)
  top = 8, temperature = 6,
  -- score: per type shared with the family it replaces, per point of base
  -- stat total apart (mean over the trainer's appearances), and a starter
  -- line replacing a starter line
  type_weight = 10, bst_per_point = -0.1, starter = 15,
  -- gym leaders and the Elite Four (a typed boss) aim this many points of
  -- base stat total above each Pokemon they replace: stronger, same tier
  gym_bst_lift = 60,
  -- a gym keeping one of its own families (only when too few others have its
  -- type): far behind any real replacement
  keep_penalty = -40,
  -- an evolution not by level (stone, trade, friendship) happens from this
  -- level for a second stage and a third
  stage2_level = 25, stage3_level = 35,
  -- facilities (one-to-one species maps): type, base stats, and a fully
  -- evolved species replacing a fully evolved one
  facility = { top = 8, temperature = 6, type_weight = 10, bst_per_point = -0.2, final = 10 },
  -- ON + ITEMS: who holds what scales with how far into the game a battle
  -- is, by its ace's level (its highest): "early" below mid_level (the first
  -- Gyms), "mid" below late_level, "late" from there. Items a Pokemon
  -- already held in the original game are kept and count.
  --   ordinary  items per ordinary trainer's team: a fraction is a chance of
  --             one more (0.5: none or one; 1.5: one or two). Its strongest
  --             Pokemon first; a Berry or its type booster only.
  --   others    a major battle (Gym Leader, the rival, a team boss): its ace
  --             always holds something (early a Berry or its type booster,
  --             mid also Leftovers / Black Sludge, late competitive items
  --             such as Life Orb or Choice Band); each of its other Pokemon
  --             with this chance.
  -- The Elite Four, champions and the rival's final battle: every Pokemon,
  -- any item. The rival's first battle: nothing.
  items = {
    mid_level = 20, late_level = 35,
    ordinary = { early = 0, mid = 0.5, late = 1.5 },
    others = { early = 0, mid = 0.4, late = 0.7 },
  },
  -- BOSS POWER-UPS (src/trainer_power.lua): the chance a battle's ace gets one, by tier. The
  -- Elite Four, the champion, the rival's and a villain leader's last battle: always (when one
  -- fits). Gym Leaders, the rival, villain leaders: boss_chance. Villain admins (Tabitha,
  -- Courtney, Matt, Shelly, Rocket Admins and Executives): admin_chance, and only a Mega
  -- Evolution or Terastallization.
  power = { boss_chance = 0.75, admin_chance = 0.5 },
  -- TRAINER LEVELS (src/trainer_runtime.lua levelsFor): a story trainer's team is raised (never
  -- lowered) so its average level meets the player's party average, plus, under TOUGH, `boss`
  -- for a Gym Leader, the rival, a villain leader or another story boss and `elite` for the
  -- Elite Four, the Champion and the rival's last battle. No level goes past `max_level`.
  levels = { tough = { boss = 2, elite = 4 }, max_level = 100 },
}

-- TRAINER TEAMS (default OFF): trainers, gym leaders, the Elite Four, the
-- rival and the end-game facilities field themed Gen 1-9 teams.
--   "off"    the game's own teams
--   "on"     themed replacements, the game's own held items kept
--   "items"  the same, plus fitting held items (Gen 2 and 3)
Config.TRAINER_TEAM_MODES = { off = true, on = true, items = true }
Config.DEFAULT_TRAINER_TEAMS = "off"

-- TRAINER LEVELS (default OFF), independent of MODERN TRAINERS:
--   "off"    the game's own levels
--   "match"  each story trainer's team averages the player's party (raised only)
--   "tough"  the same, bosses a little above (TrainerConfig.levels.tough)
Config.TRAINER_LEVEL_MODES = { off = true, match = true, tough = true }
Config.DEFAULT_TRAINER_LEVELS = "off"

-- ------------------------------------------------------------- option reads

local function get(mod, key, default)
  local ok, value = pcall(function() return mod.options:get(key) end)
  if not ok or value == nil then return default end
  return value
end

function Config.enabled(mod)
  local value = get(mod, "enabled", Config.DEFAULT_ENABLED)
  -- tolerate a boolean left behind by a hand-edited options file
  return value == "on" or value == true
end

-- SPAWN MODE:
--   "seeded"  one roster per map for the whole playthrough
--   "map"     a new roster each time a map is entered (EVERY MAP)
--   "random"  a new species on every encounter (CHAOS)
-- All three draw from the same per-save seed, so switching modes never
-- changes it; only REROLL SEED or typing a seed does.
--   "complete" every species under the cap is catchable somewhere: each role
--              holds a pool, drawn from after the engine rolls the slot
--   "randomized" the same pools, but any species may live anywhere (RANDOM)
Config.SPAWN_MODES = { "seeded", "map", "randomized", "random", "complete" }
-- The names players see. The stored values are older than some of them and
-- stay, so existing settings and other mods' reads keep working: "random" is
-- CHAOS, and RANDOM is "randomized".
Config.SPAWN_MODE_LABELS = { seeded = "LIMITED", map = "EVERY MAP", randomized = "RANDOM", random = "CHAOS",
                             complete = "COMPLETE" }
Config.DEFAULT_SPAWN_MODE = "complete"
-- the modes whose slots hold pools (Generator.buildAtlas), and those with one
-- fixed world per seed
Config.POOLED_MODES = { complete = true, randomized = true }
Config.FIXED_MODES = { seeded = true, complete = true, randomized = true }

function Config.spawnMode(mod)
  local value = get(mod, "spawn_mode", Config.DEFAULT_SPAWN_MODE)
  if Config.SPAWN_MODE_LABELS[value] then return value end
  return Config.DEFAULT_SPAWN_MODE
end

function Config.pooled(mod) return Config.POOLED_MODES[Config.spawnMode(mod)] == true end
function Config.fixed(mod) return Config.FIXED_MODES[Config.spawnMode(mod)] == true end

-- Seeds are short letter codes: the Gen 1 naming screen has no digits, and a
-- word is easier to share than a number. Any string works (it is hashed);
-- a numeric seed from an older version still reads as its digits.
Config.SEED_MAX_LEN = 10
Config.SEED_LENGTH = 8
local SEED_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ" -- no I/O: they read as 1/0

function Config.normalizeSeed(value)
  if value == nil then return nil end
  local text = tostring(value):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return nil end
  return text
end

-- A fresh random seed code. `random(lo, hi)` is an integer source.
function Config.newSeed(random)
  local out = {}
  for i = 1, Config.SEED_LENGTH do
    local k = random(1, #SEED_ALPHABET)
    out[i] = SEED_ALPHABET:sub(k, k)
  end
  return table.concat(out)
end

-- LEGENDARIES (default OFF): rare hosted legendary/mythical/Ultra Beast encounters.
function Config.legendaries(mod)
  local value = get(mod, "legendaries", "off")
  return value == "on" or value == true
end

-- The kept-out categories (data/spawn_profiles.lua `special`), in the order
-- LEGENDARIES rolls them, and each one's odds (1 in n) on a home map.
Config.LEGENDARY_CATEGORIES = { "legendary", "mythical", "ultra_beast" }
function Config.legendaryOdds(category)
  local rules = Config.SpawnConfig.legendary
  if category == "mythical" then return rules.mythical_chance end
  if category == "ultra_beast" then return rules.ultra_beast_chance end
  return rules.chance
end

-- TIME OF DAY SPAWNS (default OFF), following WoobleDex's clock (src/clock.lua):
--   "off"     the same Pokemon day and night (every table exactly as before)
--   "prefer"  a day and a night roster; day and night Pokemon weighted
--   "strict"  species that only come out by day or at night keep to it
Config.TIME_OF_DAY_MODES = { off = true, prefer = true, strict = true }
Config.DEFAULT_TIME_OF_DAY = "off"

function Config.timeOfDay(mod)
  local value = get(mod, "time_of_day", Config.DEFAULT_TIME_OF_DAY)
  if Config.TIME_OF_DAY_MODES[value] then return value end
  return Config.DEFAULT_TIME_OF_DAY
end

-- TRAINER TEAMS: "off" | "on" | "items" (Config.TRAINER_TEAM_MODES above).
function Config.trainerTeams(mod)
  local value = get(mod, "trainer_teams", Config.DEFAULT_TRAINER_TEAMS)
  if Config.TRAINER_TEAM_MODES[value] then return value end
  return Config.DEFAULT_TRAINER_TEAMS
end

-- TRAINER LEVELS: "off" | "match" | "tough" (Config.TRAINER_LEVEL_MODES above).
function Config.trainerLevels(mod)
  local value = get(mod, "trainer_levels", Config.DEFAULT_TRAINER_LEVELS)
  if Config.TRAINER_LEVEL_MODES[value] then return value end
  return Config.DEFAULT_TRAINER_LEVELS
end

-- BOSS POWER-UPS: on by default (needs TRAINER TEAMS and WoobleDex).
function Config.bossPowerUps(mod)
  local value = get(mod, "boss_power", "on")
  return value == "on" or value == true
end

-- STARTER CHOICE (src/starter_choice/): on by default. Each starter ball cycles its type's
-- starter from every region GENERATIONS (and GENERATION X) allows.
function Config.starterChoice(mod)
  local value = get(mod, "starter_choice", "on")
  return value == "on" or value == true
end

-- RIVAL STARTER: where the rival's starter line comes from.
--   "same"      the region of the player's STARTER CHOICE pick (none: the game's own)
--   "original"  the game's own region, whatever the player picked
--   "random"    one region per save, drawn from its seed among the generations allowed
--   "1".."10"   that region (Kanto .. Paldea, Generation X), where its starters exist
Config.RIVAL_STARTER_MODES = { same = true, original = true, random = true }
for g = 1, 10 do Config.RIVAL_STARTER_MODES[tostring(g)] = true end
Config.DEFAULT_RIVAL_STARTER = "same"
function Config.rivalStarter(mod)
  local value = tostring(get(mod, "starter_rival", Config.DEFAULT_RIVAL_STARTER))
  if Config.RIVAL_STARTER_MODES[value] then return value end
  return Config.DEFAULT_RIVAL_STARTER
end

-- SHINY CHAINS (src/chain.lua): on by default.
function Config.shinyChain(mod)
  local value = get(mod, "shiny_chain", "on")
  return value == "on" or value == true
end

-- GENERATIONS: "1".."9" (Gen 1 through N) or "custom" (the GEN 1..GEN 9
-- toggles, keys gen_1..gen_9, default ON).
local function numericCap(value)
  value = tonumber(value)
  if not value then return tonumber(Config.DEFAULT_MAX_GENERATION) end
  value = math.floor(value)
  if value < 1 then return 1 end
  if value > Config.MAX_GENERATION then return Config.MAX_GENERATION end
  return value
end

-- The generations the player picked, as a set { [gen] = true } (may be
-- empty under CUSTOM with every toggle off).
function Config.generations(mod)
  local value = get(mod, "max_generation", Config.DEFAULT_MAX_GENERATION)
  local set = {}
  if value == "custom" then
    for g = 1, Config.MAX_GENERATION do
      local on = get(mod, "gen_" .. g, true)
      if on == true or on == "on" then set[g] = true end
    end
  else
    for g = 1, numericCap(value) do set[g] = true end
  end
  if Config.genX(mod) then set[Config.GEN_X] = true end
  return set
end

-- GENERATION X (default OFF): WoobleDex's fan-made #1026-1034, on top of
-- whatever GENERATIONS picks.
function Config.genX(mod)
  local value = get(mod, "gen_x", false)
  return value == true or value == "on"
end

-- The highest generation picked (1 when none is).
function Config.maxGeneration(mod)
  local best = 1
  for g in pairs(Config.generations(mod)) do
    if g > best then best = g end
  end
  return best
end

-- A generation set in the shape the rest of the mod uses:
--   has  { [gen] = true }      list  the gens, ascending
--   max  the highest (nil when empty)
--   key  what enters RNG hashes and cache keys: "N" for Gen 1-N (exactly as
--        the old single cap did, so those settings never drift), else the
--        list joined with commas ("1,3,6"), which no number can collide with
-- nil when the set is empty.
function Config.genSet(set)
  local list = {}
  for g in pairs(set or {}) do list[#list + 1] = g end
  if #list == 0 then return nil end
  table.sort(list)
  local has, contiguous = {}, true
  for i, g in ipairs(list) do
    has[g] = true
    if g ~= i then contiguous = false end
  end
  local max = list[#list]
  return { has = has, list = list, max = max,
           key = contiguous and tostring(max) or table.concat(list, ",") }
end

-- ------------------------------------------------------------ option writes

-- The mod API has mod.options:define/get but no :set. The Mod Manager
-- (src/mods/ManagerState.lua setOption) writes save.options.modOptions and
-- the loader's modOptions (game.mods), then persists; an in-game row mirrors
-- those same buckets. mod.options_changed cannot be emitted by a mod, so the
-- caller runs its own change handler afterwards.
-- `key` may be a table of them, { [key] = value }, written to disk once.
function Config.write(mod, game, key, value)
  local id = mod.id or Config.MOD_ID
  local values = type(key) == "table" and key or { [key] = value }
  local wrote = false
  local function into(bucket)
    if type(bucket) ~= "table" then return end
    bucket[id] = bucket[id] or {}
    for k, v in pairs(values) do bucket[id][k] = v end
    wrote = true
  end
  -- (on the DS games `save` is the method that saves, and the options are the game's own: Black
  -- keeps them in `host`, its `options` is the screen)
  if game and (type(game.save) == "function" or type(game.host) == "table") then
    local file = type(game.host) == "table" and game.host or game.options
    if type(file) == "table" then
      file.modOptions = file.modOptions or {}
      into(file.modOptions)
    end
  elseif game and game.save then
    game.save.options = game.save.options or {}
    game.save.options.modOptions = game.save.options.modOptions or {}
    into(game.save.options.modOptions)
  end
  local loader = game and game.mods
  if loader then
    loader.modOptions = loader.modOptions or {}
    into(loader.modOptions)
  end
  -- persist the way the running game does: Gen 1's Game:writeOptions,
  -- Gold's Game2:persistOptions
  if game and type(game.writeOptions) == "function" then
    pcall(game.writeOptions, game)
  elseif game and type(game.persistOptions) == "function" then
    pcall(game.persistOptions, game)
  end
  return wrote
end

return Config
