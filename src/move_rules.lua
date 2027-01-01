-- Move rules: newer attacks whose power, stats or outcome depend on the battle
-- (data/moves.lua `rule`, set by hand in tools/build_moves.py MANUAL). Every one is a plain
-- hit (effect 0, or a cart effect) to the engine; these wraps make it the real move:
--
--   * Damage.calc (the battle and the AI's damage estimate both call it): the power (Hex,
--     Brine, Stored Power, Heavy Slam, Gyro Ball ...), whose stats are used (Foul Play, Body
--     Press, Psyshock), ignored stat stages (Sacred Sword), always a critical hit (Wicked Blow),
--     damage equal to the user's HP (Final Gambit), and 1.33x when super effective (Collision
--     Course). The battler's own fields are swapped for the call and put back after, so every
--     identity lookup inside the engine still sees the real battler
--   * Hit.run: moves that fail (Sucker Punch, First Impression, Last Resort) and what follows
--     the hit (Clear Smog, Fell Stinger, Final Gambit, Mind Blown, Sparkling Aria, Wake-Up Slap)
--   * battle.move_used / battle.damage_dealt: who moved and who fainted this turn
-- Every step runs protected: an error leaves the move as the plain hit.

local MoveRules = {}

MoveRules._rules = {}                             -- move number -> rule name (install fills it)
-- fn(ad, user, target, how) -> true when an ability move must fail (src/abilities_more.lua sets it)
MoveRules.abilityGuard = nil
-- src/abilities.lua's module (foesOf / partnerOf): install's opts.abilities, else
-- src/abilities_more.lua hands it over
MoveRules.abilities = nil
MoveRules._hits = {}                             -- move number -> hit count (true: 2-5)
MoveRules._formWeight = {}                        -- form slot -> hectograms
MoveRules._formIds = {}                           -- form slot -> its id (TAUROS_PALDEA_AQUA_BREED)
MoveRules._neverMiss = {}                         -- move number -> true: a move that never misses (accuracy 0)
MoveRules._weather = {}                           -- move number -> its id, for the weather rules below
local ALWAYS_HIT = 17                             -- the cart's EFFECT_ALWAYS_HIT (Swift, Aerial Ace)
-- rules a move's row doesn't carry (a gap found later, 2026-11-16): id -> rule
local BY_ID_RULE = { FREEZE_DRY = "FREEZE_DRY", JUDGMENT = "JUDGMENT", RAGING_BULL = "RAGING_BULL",
  IVY_CUDGEL = "IVY_CUDGEL",
  BLOOD_MOON = "GIGATON_HAMMER",                  -- not twice in a row, as Gigaton Hammer
  PHOTON_GEYSER = "PHOTON_GEYSER", AVALANCHE = "AVALANCHE",
  MULTI_ATTACK = "MULTI_ATTACK", TECHNO_BLAST = "TECHNO_BLAST",
  -- only Hoopa Unbound can use it
  HYPERSPACE_FURY = "HYPERSPACE_FURY",
  -- a Crowned Zacian's / Zamazenta's Iron Head is Behemoth Blade / Behemoth Bash (the two moves
  -- are not in the move list: Iron Head hits with their power, 100)
  IRON_HEAD = "BEHEMOTH",
  -- Ash-Greninja's Water Shuriken: power 20 (15), and always three hits
  WATER_SHURIKEN = "WATER_SHURIKEN",
  PSYBLADE = "PSYBLADE", GRAV_APPLE = "GRAV_APPLE", SHELL_SIDE_ARM = "SHELL_SIDE_ARM", ROUND = "ROUND",
  FLAME_BURST = "FLAME_BURST", AUTOTOMIZE = "AUTOTOMIZE",
  DARK_VOID = "DARK_VOID", AURA_WHEEL = "AURA_WHEEL", TERA_STARSTORM = "TERA_STARSTORM" }
-- the moves only one Pokemon can use, by its National number (Darkrai, Morpeko)
local ONLY = { DARK_VOID = 491, AURA_WHEEL = 877 }
-- newer moves that never miss a Minimized target and do double damage to it
local STOMPS = { DRAGON_RUSH = true, HEAVY_SLAM = true, HEAT_CRASH = true, FLYING_PRESS = true,
  SUPERCELL_SLAM = true, MALICIOUS_MOONSAULT = true }
MoveRules._stomps = {}                            -- move number -> true
MoveRules.field = nil                             -- src/move_field.lua (src/abilities_more.lua hands it over)
-- a signature move's type by its user's form (Raging Bull: the Paldean Tauros breeds; Ivy Cudgel:
-- Ogerpon's masks); Judgment's by its Plate (MoveRules.plateTypeOf, src/abilities_more.lua)
local FORM_TYPE = {
  RAGING_BULL = { TAUROS_PALDEA_COMBAT_BREED = 1, TAUROS_PALDEA_BLAZE_BREED = 10, TAUROS_PALDEA_AQUA_BREED = 11 },
  IVY_CUDGEL = { OGERPON_WELLSPRING_MASK = 11, OGERPON_HEARTHFLAME_MASK = 10, OGERPON_CORNERSTONE_MASK = 5 },
  -- Silvally's Memory and Genesect's Drive are its form (src/forms/): Multi-Attack and Techno Blast
  MULTI_ATTACK = { SILVALLY_FIGHTING = 1, SILVALLY_FLYING = 2, SILVALLY_POISON = 3, SILVALLY_GROUND = 4,
    SILVALLY_ROCK = 5, SILVALLY_BUG = 6, SILVALLY_GHOST = 7, SILVALLY_STEEL = 8, SILVALLY_FIRE = 10,
    SILVALLY_WATER = 11, SILVALLY_GRASS = 12, SILVALLY_ELECTRIC = 13, SILVALLY_PSYCHIC = 14,
    SILVALLY_ICE = 15, SILVALLY_DRAGON = 16, SILVALLY_DARK = 17, SILVALLY_FAIRY = 18 },
  TECHNO_BLAST = { GENESECT_SHOCK = 13, GENESECT_BURN = 10, GENESECT_CHILL = 15, GENESECT_DOUSE = 11 },
}
MoveRules.plateTypeOf = nil                       -- fn(adapter, battler) -> type id | nil

-- Newer moves the weather changes (the Gen 3 engine knows only its own: Thunder, Solar Beam...):
--   accuracy  never miss in rain; Hurricane's accuracy is 50 in sun
--   charge    no charging turn in that weather
--   damage    Hydro Steam x1.5 in sun (worked out without the weather, which would halve a
--             Water move there); Solar Blade halved in rain, sand and hail, as Solar Beam is
local WEATHER_ACCURACY = { HURRICANE = { RAIN = true, SUN = 50 }, BLEAKWIND_STORM = { RAIN = true },
                           WILDBOLT_STORM = { RAIN = true }, SANDSEAR_STORM = { RAIN = true } }
local WEATHER_CHARGE = { SOLAR_BLADE = "SUN", ELECTRO_SHOT = "RAIN" }
local WEATHER_DAMAGE = { HYDRO_STEAM = { SUN = 1.5 }, SOLAR_BLADE = { RAIN = 0.5, SAND = 0.5, HAIL = 0.5 } }
-- the weather that must not apply its own type factor first (the engine halves Water in sun)
local WEATHER_BYPASS = { HYDRO_STEAM = "SUN" }
MoveRules.WEATHER_ACCURACY, MoveRules.WEATHER_CHARGE, MoveRules.WEATHER_DAMAGE =
  WEATHER_ACCURACY, WEATHER_CHARGE, WEATHER_DAMAGE

-- whether b is Terapagos in its Stellar Form (Tera Starstorm)
function MoveRules.stellarForm(b)
  return MoveRules._formIds[tonumber(b and b.species) or -1] == "TERAPAGOS_STELLAR"
end

-- The battle's weather as the engine decides it: its own names normalized (SNOWY is hail), and
-- none while a Cloud Nine or Air Lock Pokemon is out
function MoveRules.weatherOf(st, ad)
  local okR, Rules = pcall(require, "src.core.game3.battle.rules")
  if not (okR and Rules.weather and Rules.weather.effective) then return nil end
  local ok, w = pcall(Rules.weather.effective, st, ad)
  return ok and w or nil
end

-- Fling: power by the item's name, letters only; a Berry is 10, what is in neither list 30
local FLING = {}
for power, names in pairs({
  [10] = "BRIGHTPOWDER WHITEHERB SOOTHEBELL MENTALHERB CHOICEBAND SILVERPOWDER FOCUSBAND LEFTOVERS SOFTSAND "
    .. "SILKSCARF METALPOWDER REDSCARF BLUESCARF PINKSCARF GREENSCARF YELLOWSCARF CHOICESCARF CHOICESPECS "
    .. "EXPERTBELT MUSCLEBAND WISEGLASSES FOCUSSASH LAGGINGTAIL SHEDSHELL BIGROOT SMOOTHROCK POWERHERB "
    .. "ZOOMLENS WIDELENS QUICKPOWDER DESTINYKNOT AIRBALLOON REDCARD RINGTARGET ELECTRICSEED GRASSYSEED "
    .. "MISTYSEED PSYCHICSEED FAIRYFEATHER REAPERCLOTH",
  [40] = "LUCKYPUNCH ICYROCK EVIOLITE",
  [50] = "SHARPBEAK EJECTPACK DUBIOUSDISC",
  [60] = "MACHOBRACE STICK DAMPROCK HEATROCK ADAMANTORB LUSTROUSORB GRISEOUSORB ROCKYHELMET TERRAINEXTENDER "
    .. "UTILITYUMBRELLA ADAMANTCRYSTAL LUSTROUSGLOBE GRISEOUSCORE",
  [70] = "POISONBARB DRAGONFANG POWERWEIGHT POWERBRACER POWERBELT POWERLENS POWERBAND POWERANKLET",
  [80] = "QUICKCLAW STICKYBARB RAZORCLAW ASSAULTVEST SAFETYGOGGLES WEAKNESSPOLICY HEAVYDUTYBOOTS BLUNDERPOLICY "
    .. "DAWNSTONE DUSKSTONE OVALSTONE ELECTIRIZER MAGMARIZER PROTECTOR SACHET WHIPPEDDREAM CRACKEDPOT CHIPPEDPOT",
  [90] = "DEEPSEATOOTH THICKCLUB GRIPCLAW",
  [100] = "HARDSTONE ROOMSERVICE ROOTFOSSIL CLAWFOSSIL OLDAMBER HELIXFOSSIL DOMEFOSSIL",
  [130] = "IRONBALL",
}) do
  for name in names:gmatch("%S+") do FLING[name] = power end
end
-- the sets, by how their names end (0: can't be flung; ITE: a Mega Stone, Z: a Z-Crystal)
local FLING_LIKE = { { "INCENSE$", 10 }, { "SWEET$", 10 }, { "MEMORY$", 50 }, { "DRIVE$", 70 }, { "CUP$", 80 },
  { "PLATE$", 90 }, { "GEM$", 0 }, { "MASK$", 0 }, { "ITE[XYZ]?$", 80 }, { "Z$", 0 } }
-- and what a flung item does to whoever it hits (a Berry is eaten)
local FLING_EFFECT = { FLAMEORB = "BURN", TOXICORB = "TOXIC", LIGHTBALL = "PARALYSIS", POISONBARB = "POISON",
  KINGSROCK = "FLINCH", RAZORFANG = "FLINCH" }
-- Natural Gift: the 43 Gen 3 berries in order (ItemsData.berryNumber), type and power (Gen 6+)
local GIFT_TYPE = { 10, 11, 13, 12, 15, 1, 3, 4, 2, 14, 6, 5, 7, 16, 17, 8,
                    10, 11, 13, 12, 15, 1, 3, 4, 2, 14, 6, 5, 7, 16, 17, 8,
                    10, 11, 13, 12, 15, 1, 3, 4, 2, 14, 6 }
local GIFT_POWER = { 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80, 80,
                     90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90, 90,
                     100, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100 }
-- and the newer ones, by id
local GIFT_NEW = { OCCA_BERRY = { 10, 80 }, PASSHO_BERRY = { 11, 80 }, WACAN_BERRY = { 13, 80 },
  RINDO_BERRY = { 12, 80 }, YACHE_BERRY = { 15, 80 }, CHOPLE_BERRY = { 1, 80 }, KEBIA_BERRY = { 3, 80 },
  SHUCA_BERRY = { 4, 80 }, COBA_BERRY = { 2, 80 }, PAYAPA_BERRY = { 14, 80 }, TANGA_BERRY = { 6, 80 },
  CHARTI_BERRY = { 5, 80 }, KASIB_BERRY = { 7, 80 }, HABAN_BERRY = { 16, 80 }, COLBUR_BERRY = { 17, 80 },
  BABIRI_BERRY = { 8, 80 }, CHILAN_BERRY = { 0, 80 }, ROSELI_BERRY = { 18, 80 }, MICLE_BERRY = { 5, 100 },
  CUSTAP_BERRY = { 7, 100 }, JABOCA_BERRY = { 16, 100 }, ROWAP_BERRY = { 17, 100 }, KEE_BERRY = { 18, 100 },
  MARANGA_BERRY = { 17, 100 } }

local ALWAYS_CRIT = { FROST_BREATH = true, STORM_THROW = true, WICKED_BLOW = true, FLOWER_TRICK = true,
                      SURGING_STRIKES = true }

local Battle
local function adapter()
  if not Battle then
    local ok, B = pcall(require, "src.core.game3.battle")
    Battle = ok and B or nil
  end
  return Battle and Battle._adapter
end

local function abilityOf(ad, b)
  if not (ad and b) then return nil end
  local ok, name = pcall(ad.abilityOf, ad, b)
  return ok and name or nil
end

local function monOf(b) return b and (b.mon or b) or {} end
local function hpOf(b) return tonumber(monOf(b).hp) or 0 end
local function maxHpOf(b) return math.max(1, tonumber(monOf(b).maxHp) or 1) end
local function stageOf(b, k) return tonumber(b and b.stages and b.stages[k]) or 0 end
local function statusOf(b)
  local s = b and (b.status or (b.mon and b.mon.status))
  if s == 0 then return nil end
  return s
end

local STAGES = { "attack", "defense", "spAtk", "spDef", "speed", "accuracy", "evasion" }

local function boosts(b)
  local n = 0
  for _, k in ipairs(STAGES) do
    local s = stageOf(b, k)
    if s > 0 then n = n + s end
  end
  return n
end

-- hectograms: the Pokedex entry's, or data/species/forms.lua's for a form (which has no entry);
-- each Autotomize took 100 kg off
local function weightOf(b)
  local sp = tonumber(b and (b.species or (b.mon and b.mon.species)))
  local w = sp and MoveRules._formWeight[sp]
  if not w then
    local ok, Pokemon = pcall(require, "src.core.game3.pokemon")
    local entry = ok and sp and Pokemon.dexEntry and Pokemon.dexEntry(sp)
    w = entry and tonumber(entry.weight)
  end
  -- Light Metal / Heavy Metal (src/abilities_more.lua sets the scale)
  if w and w > 0 and MoveRules.weightScale then
    local ok, k = pcall(MoveRules.weightScale, b)
    if ok and tonumber(k) and k ~= 1 then w = math.max(1, math.floor(w * k)) end
  end
  if w and b and b.__ndxLighter then w = math.max(1, w - 1000 * b.__ndxLighter) end
  return (w and w > 0) and w or nil
end

local function speedOf(b)
  local ok, Damage = pcall(require, "src.core.game3.battle.damage")
  local s = tonumber(monOf(b).speed) or 1
  if ok and Damage.applyStage then s = Damage.applyStage(s, stageOf(b, "speed")) end
  if statusOf(b) == "PAR" then s = math.floor(s / 4) end
  return math.max(1, s)
end

-- a Pokemon's Speed as the turn order has it (Gyro Ball, Electro Ball): items, abilities, weather,
-- Tailwind; a Quick Claw that came up is not Speed
local function finalSpeed(ad, b)
  local RA = MoveRules.abilities
  if ad and RA and RA.effectiveSpeed then
    local ok, s = pcall(RA.effectiveSpeed, ad, b)
    s = ok and tonumber(s)
    if s and s > 0 and s < 0xFFFFFF then return s end
  end
  return speedOf(b)
end

local function itemOf(b)
  local ok, HeldItems = pcall(require, "src.core.game3.battle.held_items")
  if ok and HeldItems.itemOf then return tonumber(HeldItems.itemOf(b)) or 0 end
  return tonumber(b and b.item) or 0
end

-- a newer held item's row (data/held_items.lua), by its index
local function heldRow(item)
  local okH, HeldItems = pcall(require, "src.core.game3.battle.held_items")
  local hub = okH and type(HeldItems) == "table" and rawget(HeldItems, "__ndxHeldHub")
  local row = hub and hub.env and hub.env.byIndex and hub.env.byIndex[item]
  return type(row) == "table" and row or nil
end

-- the cart's Berries and the newer ones
local function isBerry(item)
  local ok, ItemsData = pcall(require, "src.core.game3.items_data")
  if ok and ItemsData.isBerry and ItemsData.isBerry(item) then return true end
  local row = heldRow(item)
  return row ~= nil and tostring(row.id):find("BERRY", 1, true) ~= nil
end
MoveRules.isBerry = isBerry

local function berryNumber(item)
  local ok, ItemsData = pcall(require, "src.core.game3.items_data")
  return ok and ItemsData.berryNumber and ItemsData.berryNumber(item) or nil
end

local function itemName(item)
  local ok, ItemsData = pcall(require, "src.core.game3.items_data")
  local okN, n = pcall(function() return ok and ItemsData.displayName and ItemsData.displayName(item) end)
  return okN and n and tostring(n):upper() or "ITEM"
end

-- a held item's power when flung, 0 for one that can't be (a Poke Ball, Mail, a TM, a Gem...)
local function flingPower(item)
  if item <= 12 or (item >= 121 and item <= 132) or item == 175 or (item >= 289 and item <= 346) then return 0 end
  if isBerry(item) then return 10 end
  local row = heldRow(item)
  local key = tostring(row and row.id or itemName(item)):gsub("[^%w]", "")
  if FLING[key] then return FLING[key] end
  for _, s in ipairs(FLING_LIKE) do if key:find(s[1]) then return s[2] end end
  return 30
end

-- Klutz and Magic Room: what b holds can't be used
local function itemQuiet(ad, b)
  local f = ad and ad._st and ad._st.__ndxField
  return abilityOf(ad, b) == "KLUTZ" or (f ~= nil and (f.magicRoom or 0) > 0)
end

local function consume(ad, b)
  local ok, HeldItems = pcall(require, "src.core.game3.battle.held_items")
  if ok and HeldItems.consume then HeldItems.consume(ad, b) end
end

local function setAbility(b, name)
  b.expTracedAbility = name
  b.expAbilitySuppressed = nil
  b.ability = name
end

local function battleOf(o)
  local ad = (o and o.adapter) or adapter()
  return ad and ad._st, ad
end

-- Whether b still has its move to make this turn: not once it moved (or lost its move), came in this
-- turn, or does something else with it (an item, a switch)
function MoveRules.willMove(st, b)
  local turn = st and st.turn
  if not (b and turn) or b.__ndxMovedTurn == turn or b.__ndxTurnDone == turn or b.__ndxAbEntered == turn then
    return false
  end
  local acts = st.turnActions
  if type(acts) ~= "table" or #acts == 0 then return true end
  local okS, State = pcall(require, "src.core.game3.battle.state")
  local id = okS and State.idOf(b)
  for _, a in ipairs(acts) do
    if a.kind == "move" and a.battler == id then return true end
  end
  return false
end

-- Comatose counts as asleep for the moves that ask (Hex, Wake-Up Slap)
local function asleep(ad, b) return statusOf(b) == "SLP" or abilityOf(ad, b) == "COMATOSE" end

-- PP left in the move's slot (Trump Card), after this use's PP came off
local function ppLeft(b, num)
  local mon = monOf(b)
  for i, m in ipairs(mon.moves or {}) do
    if tonumber(m) == num then return tonumber(mon.pp and mon.pp[i]) end
  end
  return nil
end

-- The power, swaps and options a rule's hit is calculated with.
-- set(tbl, key, value) changes a battler field for the one call.
local function prepare(rule, A, D, move, o, set, num)
  local st, ad = battleOf(o)
  local turn = st and st.turn
  -- the signature moves that take their user's type
  if FORM_TYPE[rule] then
    local slot = tonumber(A.species) or tonumber(A.mon and A.mon.species)
    local form = slot and MoveRules._formIds[slot]
    local t = form and FORM_TYPE[rule][form]
    if t then o.moveType = t end
  elseif rule == "JUDGMENT" and MoveRules.plateTypeOf then
    local okT, t = pcall(MoveRules.plateTypeOf, ad, A)
    if okT and tonumber(t) then o.moveType = t end
  end
  local base = tonumber(o.power) or tonumber(move.power) or 0
  local power
  if rule == "WATER_SHURIKEN" then
    if MoveRules._formIds[tonumber(A.species) or -1] == "GRENINJA_ASH" then power = 20 end
  elseif rule == "BEHEMOTH" then
    local form = MoveRules._formIds[tonumber(A.species) or -1]
    if form == "ZACIAN_CROWNED" or form == "ZAMAZENTA_CROWNED" then power = 100 end
  elseif rule == "HEX" then
    if statusOf(D) or asleep(ad, D) then power = base * 2 end
  elseif rule == "VENOSHOCK" then
    local s = statusOf(D)
    if s == "PSN" or s == "TOX" then power = base * 2 end
  elseif rule == "BRINE" then
    if hpOf(D) * 2 <= maxHpOf(D) then power = base * 2 end
  elseif rule == "ACROBATICS" then
    if (tonumber(A.item) or 0) == 0 then power = base * 2 end
  elseif rule == "ASSURANCE" then
    if (tonumber(D.damageTakenThisTurn) or 0) > 0 then power = base * 2 end
  elseif rule == "AVALANCHE" then
    -- double when its target hurt the user this turn (the cart's Revenge effect never doubled it)
    if turn and A.__ndxHurtBy and A.__ndxHurtBy[D] == turn then power = base * 2 end
  elseif rule == "PAYBACK" then
    -- double when the target had its turn (an item counts), not when it just came in
    if turn and D.__ndxAbEntered ~= turn and not MoveRules.willMove(st, D) then power = base * 2 end
  elseif rule == "BOLT_BEAK" or rule == "FISHIOUS_REND" then
    if turn and (D.__ndxAbEntered == turn or MoveRules.willMove(st, D)) then power = base * 2 end
  elseif rule == "PSYBLADE" then
    local f = st and st.__ndxField
    if f and f.terrain == "ELECTRIC" and (f.terrainTurns or 0) > 0 then power = base * 1.5 end
  elseif rule == "GRAV_APPLE" then
    local f = st and st.__ndxField
    if f and (f.gravity or 0) > 0 then power = base * 1.5 end
  elseif rule == "ROUND" then
    -- another Round was sung this turn
    local r = st and st.__ndxRound
    if r and turn and r.turn == turn and r.by ~= A then power = base * 2 end
  elseif rule == "RETALIATE" then
    local f = st and st.__ndxFainted
    if turn and f and f[A.side] == turn - 1 then power = base * 2 end
  elseif rule == "WAKE_UP_SLAP" then
    if asleep(ad, D) then power = base * 2 end
  elseif rule == "STORED_POWER" or rule == "POWER_TRIP" then
    power = 20 + 20 * boosts(A)
  elseif rule == "PUNISHMENT" then
    power = math.min(200, 60 + 20 * boosts(D))
  elseif rule == "HEAVY_SLAM" or rule == "HEAT_CRASH" then
    local wa, wd = weightOf(A), weightOf(D)
    local r = (wa and wd) and wa / wd or 1
    power = r >= 5 and 120 or r >= 4 and 100 or r >= 3 and 80 or r >= 2 and 60 or 40
  elseif rule == "GYRO_BALL" then
    power = math.min(150, math.floor(25 * finalSpeed(ad, D) / finalSpeed(ad, A)) + 1)
  elseif rule == "ELECTRO_BALL" then
    local r = finalSpeed(ad, A) / finalSpeed(ad, D)
    power = r >= 4 and 150 or r >= 3 and 120 or r >= 2 and 80 or r >= 1 and 60 or 40
  elseif rule == "WRING_OUT" or rule == "CRUSH_GRIP" then
    power = math.max(1, math.floor(120 * hpOf(D) / maxHpOf(D)))
  elseif rule == "TRUMP_CARD" then
    local pp = ppLeft(A, num)
    power = pp == 0 and 200 or pp == 1 and 80 or pp == 2 and 60 or pp == 3 and 50 or 40
  elseif rule == "ECHOED_VOICE" then
    local e = st and st.__ndxEcho
    power = math.min(200, base * ((e and e.count) or 1))
  elseif rule == "STOMPING_TANTRUM" then
    if A.__ndxLastMoveFailed then power = base * 2 end
  elseif rule == "RAGE_FIST" then
    local hits = st and st.__ndxHits and st.__ndxHits[monOf(A)] or 0
    power = math.min(350, 50 + 50 * hits)
  elseif rule == "LAST_RESPECTS" then
    local n = st and st.__ndxFaintCount and st.__ndxFaintCount[A.side] or 0
    power = 50 + 50 * n
  elseif rule == "FUSION_FLARE" or rule == "FUSION_BOLT" then
    local f = st and st.__ndxFusion
    if f and turn and f.turn == turn and f.rule ~= rule then power = base * 2 end
  elseif rule == "FICKLE_BEAM" then
    if ad and ad:roll(1, 100) <= 30 then power = base * 2 end
  end
  if power then o.power = math.max(1, math.floor(power)) end

  if rule == "REVELATION_DANCE" and tonumber(A.type1) then o.moveType = tonumber(A.type1) end
  if rule == "FLING" then
    o.power = math.max(1, flingPower(itemOf(A)))
  elseif rule == "NATURAL_GIFT" then
    local n, row = berryNumber(itemOf(A)), heldRow(itemOf(A))
    local new = row and GIFT_NEW[row.id]
    if new then o.moveType, o.power = new[1], new[2]
    elseif n and GIFT_POWER[n] then o.power, o.moveType = GIFT_POWER[n], GIFT_TYPE[n] end
  end
  -- what the field did to the move's type: Electrify, Ion Deluge (Normal moves)
  if turn ~= nil and A.__ndxElectrified == turn then o.moveType = 13
  elseif turn ~= nil and st and st.__ndxIonDeluge == turn and (tonumber(o.moveType) or tonumber(move.type) or 0) == 0 then o.moveType = 13 end

  -- whose stats: Gen 3 splits physical and special by type, so the real move's stat goes into
  -- whichever one the move's type reads (Foul Play is Dark, so the foe's ATTACK stands in
  -- for the user's SP. ATK)
  local aMon, dMon = monOf(A), monOf(D)
  -- Power Split, Guard Split, Power Trick: the battler's stats as the moves left them (never
  -- written to the mon, which is the saved party entry)
  for _, pair in ipairs({ { A, aMon }, { D, dMon } }) do
    local over = pair[1].__ndxStat
    if over then
      for _, k in ipairs({ "attack", "defense", "spAtk", "spDef" }) do
        if over[k] then set(pair[2], k, over[k]) end
      end
    end
  end
  -- Miracle Eye: a Dark type takes Psychic hits
  if D.__ndxMiracleEye and (tonumber(o.moveType) or tonumber(move.type)) == 14 then
    if D.type1 == 17 then set(D, "type1", 9) end
    if D.type2 == 17 then set(D, "type2", 9) end
  end
  local okT, Types = pcall(require, "src.core.game3.battle.types")
  local physical = okT and Types.isPhysical and Types.isPhysical(tonumber(o.moveType) or tonumber(move.type) or 0)
  local offense = physical and "attack" or "spAtk"
  local defense = physical and "defense" or "spDef"
  local function use(b, mon, into, value, stage)
    set(mon, into, value)
    if b.expTransform and b.expTransform[into] then set(b.expTransform, into, value) end
    if b.stages then set(b.stages, into, stage) end
  end
  if rule == "FOUL_PLAY" then
    use(A, aMon, offense, tonumber(dMon.attack) or tonumber(aMon[offense]), stageOf(D, "attack"))
  elseif rule == "BODY_PRESS" then
    use(A, aMon, offense, tonumber(aMon.defense) or tonumber(aMon[offense]), stageOf(A, "defense"))
  elseif rule == "PHOTON_GEYSER" then
    -- the higher of Attack and Sp. Atk, stages in
    local function eff(v, s) s = tonumber(s) or 0; return (tonumber(v) or 0) * (s >= 0 and (2 + s) / 2 or 2 / (2 - s)) end
    local atk, spa = eff(aMon.attack, stageOf(A, "attack")), eff(aMon.spAtk, stageOf(A, "spAtk"))
    if atk > spa then use(A, aMon, offense, tonumber(aMon.attack) or tonumber(aMon[offense]), stageOf(A, "attack"))
    else use(A, aMon, offense, tonumber(aMon.spAtk) or tonumber(aMon[offense]), stageOf(A, "spAtk")) end
  elseif rule == "TERA_BLAST" then
    -- Stellar: a Ghost is hit as anyone else
    if A.__ndxTera == "STELLAR" then o.foresight = true end
  elseif rule == "TERA_STARSTORM" and MoveRules.stellarForm(A) then
    -- its type is out of the chart (adjust, below), its class the one of the higher attacking stat
    o.foresight = true
    local function now(k)
      local v, s = tonumber(aMon[k]) or 0, stageOf(A, k)
      return v * (s >= 0 and (2 + s) / 2 or 2 / (2 - s))
    end
    local a, d = "spAtk", "spDef"
    if now("attack") > now("spAtk") then a, d = "attack", "defense" end
    use(A, aMon, offense, tonumber(aMon[a]) or tonumber(aMon[offense]), stageOf(A, a))
    use(D, dMon, defense, tonumber(dMon[d]) or tonumber(dMon[defense]), stageOf(D, d))
  elseif rule == "SHELL_SIDE_ARM" then
    -- Attack against Defense or Sp. Atk against Sp. Def, whichever does more (MoveRules.sideArm)
    local a, d = "attack", "defense"
    if not MoveRules.sideArm(A, D) then a, d = "spAtk", "spDef" end
    use(A, aMon, offense, tonumber(aMon[a]) or tonumber(aMon[offense]), stageOf(A, a))
    use(D, dMon, defense, tonumber(dMon[d]) or tonumber(dMon[defense]), stageOf(D, d))
  elseif rule == "SECRET_SWORD" then
    use(A, aMon, offense, tonumber(aMon.spAtk) or tonumber(aMon[offense]), stageOf(A, "spAtk"))
  elseif rule == "PSYSHOCK" then
    use(D, dMon, defense, tonumber(dMon.defense) or tonumber(dMon[defense]), stageOf(D, "defense"))
  elseif rule == "SACRED_SWORD" or rule == "DARKEST_LARIAT" or rule == "CHIP_AWAY" then
    if D.stages then
      set(D.stages, "defense", 0)
      set(D.stages, "spDef", 0)
    end
  end

  -- Laser Focus: the user's next move (the turn after) is a critical hit
  local focused = A.__ndxLaserFocus and turn and A.__ndxLaserFocus + 1 == turn
  if ALWAYS_CRIT[rule] or focused then
    local ab = abilityOf(ad, D)
    if ab ~= "BATTLE_ARMOR" and ab ~= "SHELL_ARMOR" then o.forceCrit = true end
  elseif rule == "FINAL_GAMBIT" then
    o.fixedDamage = math.max(1, hpOf(A))
  elseif rule == "GUARDIAN_OF_ALOLA" then
    o.fixedDamage = math.max(1, math.floor(hpOf(D) * 3 / 4))
  elseif rule == "METAL_BURST" then
    -- the last hit a foe landed this turn
    local hit = A.__ndxLastHit
    local taken = hit and hit.turn == turn and hit.damage
      or math.max(tonumber(A.lastPhysicalDamageTaken) or 0, tonumber(A.lastSpecialDamageTaken) or 0)
    o.fixedDamage = math.max(1, math.floor(taken * 3 / 2))
  end
  return rule == "ELECTRO_DRIFT" or rule == "COLLISION_COURSE"
end

-- Shell Side Arm: true when A does more to D by Attack and Defense than by Sp. Atk and Sp. Def,
-- their stat changes counted
function MoveRules.sideArm(A, D)
  local okD, Damage = pcall(require, "src.core.game3.battle.damage")
  local function now(b, k)
    local v = tonumber(b.__ndxStat and b.__ndxStat[k]) or tonumber(monOf(b)[k]) or 1
    return math.max(1, okD and Damage.applyStage and Damage.applyStage(v, stageOf(b, k)) or v)
  end
  return now(A, "attack") * now(D, "spDef") >= now(A, "spAtk") * now(D, "defense")
end

-- after the engine's number: Flying Press's second type, Glaive Rush's double damage taken, the
-- moves that do double to a Minimized target
local function adjust(rule, A, D, dmg, info, num)
  if (tonumber(dmg) or 0) <= 0 or type(info) ~= "table" then return dmg, info end
  if D.minimized and num and MoveRules._stomps[num] and not info.fixed then dmg = dmg * 2 end
  if rule == "FLYING_PRESS" then
    local okT, Types = pcall(require, "src.core.game3.battle.types")
    if okT and Types.typeCalc then
      local _, _, eff = Types.typeCalc(2, D.type1, D.type2, nil, D.expIdentified)   -- FLYING
      eff = tonumber(eff) or 1
      info.effectiveness = (tonumber(info.effectiveness) or 1) * eff
      if eff == 0 then
        info.typeFlags = info.typeFlags or {}
        info.typeFlags.immune = true
      end
      dmg = math.floor(dmg * eff)
    end
  end
  -- Tera Starstorm from the Stellar Form: a type of its own, neutral on every type but double on a
  -- Terastallized target, with Stellar's 1.2 in place of the Normal type's bonus
  if rule == "TERA_STARSTORM" and MoveRules.stellarForm(A) then
    local eff, stab = tonumber(info.effectiveness) or 1, tonumber(info.stab) or 1
    local on = D.__ndxTera and 2 or 1
    if eff > 0 then
      dmg = math.max(1, math.floor(dmg / eff / (stab > 0 and stab or 1) * 1.2 * on))
      info.effectiveness, info.stab, info.teraStab, info.moveType = on, 1.2, true, nil
      info.typeFlags = { super = on == 2 }
    end
  end
  -- Freeze-Dry: super effective on Water (the cart's chart halves it: x4 after)
  if rule == "FREEZE_DRY" and (D.type1 == 11 or D.type2 == 11) then
    info.effectiveness = (tonumber(info.effectiveness) or 1) * 4
    if info.typeFlags then info.typeFlags.notVery = (tonumber(info.effectiveness) or 1) < 1 or nil end
    if (tonumber(info.effectiveness) or 1) > 1 and info.typeFlags then info.typeFlags.super = true end
    dmg = dmg * 4
  end
  if D.__ndxGlaiveRush then dmg = dmg * 2 end
  local mtype = tonumber(info.moveType)
  if D.__ndxType3 and mtype then
    local okT, Types = pcall(require, "src.core.game3.battle.types")
    if okT and Types.typeCalc then
      local _, _, eff = Types.typeCalc(mtype, D.__ndxType3, nil, nil, D.expIdentified)
      eff = tonumber(eff) or 1
      info.effectiveness = (tonumber(info.effectiveness) or 1) * eff
      if eff == 0 then
        info.typeFlags = info.typeFlags or {}
        info.typeFlags.immune = true
      end
      dmg = math.floor(dmg * eff)
    end
  end
  if D.__ndxTarShot and mtype == 10 then dmg = dmg * 2 end
  return dmg, info
end

local function moveNum(moveId)
  if type(moveId) == "table" then
    local n = tonumber(moveId.numId) or tonumber(moveId.id)
    if n then return n end
    moveId = moveId.id
  end
  if tonumber(moveId) then return tonumber(moveId) end
  if type(moveId) == "string" then
    local ok, Moves = pcall(require, "src.core.game3.battle.moves")
    return ok and Moves.numForName and Moves.numForName(moveId) or nil
  end
  return nil
end

-- has the battler chosen an attack it has not used yet this turn (Sucker Punch)
local function aboutToAttack(st, b)
  if not (st and b) or b.__ndxMovedTurn == st.turn then return false end
  local okS, State = pcall(require, "src.core.game3.battle.state")
  local act = okS and st.chosen and st.chosen[State.idOf(b)]
  if not act or (act.kind and act.kind ~= "move") then return false end
  local ref = act.move
  if ref == nil and act.slot then ref = monOf(b).moves and monOf(b).moves[act.slot] end
  local okM, Moves = pcall(require, "src.core.game3.battle.moves")
  local okG, m = pcall(Moves.get, ref)
  return okM and okG and m and (tonumber(m.power) or 0) > 0 or false
end

-- Last Resort: the user knows another move and has used every one since it came in
local function usedAllOthers(b, num)
  local mon, n = monOf(b), 0
  local used = b.__ndxUsed and b.__ndxUsed.mon == mon and b.__ndxUsed.moves or {}
  for _, m in ipairs(mon.moves or {}) do
    m = tonumber(m) or 0
    if m > 0 and m ~= num then
      n = n + 1
      if not used[m] then return false end
    end
  end
  return n > 0
end

-- a battler's species by National number, a transformed one's as it looks
local function dexOf(b)
  local okP, P = pcall(require, "src.core.game3.pokemon")
  local sp = tonumber(b and b.expTransform and b.expTransform.species) or tonumber(monOf(b).species)
  if not (okP and sp and P.national) then return nil end
  local ok, n = pcall(P.national, sp)
  return ok and tonumber(n) or nil
end

-- true (and a message id + fill) when the move fails before it is used
local function preFails(rule, M)
  if rule == "SUCKER_PUNCH" then return not aboutToAttack(M.st, M.target) end
  if rule == "FIRST_IMPRESSION" then return (tonumber(M.user.isFirstTurn) or 0) <= 0 end
  if rule == "LAST_RESORT" then return not usedAllOthers(M.user, tonumber(M.mnum)) end
  if rule == "HYPERSPACE_FURY" then
    local slot = tonumber(M.user.species)
    return (slot and MoveRules._formIds[slot]) ~= "HOOPA_UNBOUND"
  end
  if rule == "AURA_WHEEL" then return dexOf(M.user) ~= ONLY.AURA_WHEEL end
  if rule == "MIND_BLOWN" then
    local ad = M.adapter
    for _, b in ipairs(ad:activeBattlers()) do
      if abilityOf(ad, b) == "DAMP" then
        local okH, H = pcall(require, "src.core.game3.battle.effects._helpers")
        return true, "STRINGID_PKMNPREVENTSUSAGE", { def = b, atk = M.user, currentMove = M.mnum,
          defAbility = okH and H.abilityId and H.abilityId("DAMP") or nil }
      end
    end
  elseif rule == "METAL_BURST" then
    -- strikes back at the foe that hit the user last this turn
    local user = M.user
    local hit = user.__ndxLastHit
    local src = hit and M.st and hit.turn == M.st.turn and hit.by or nil
    if not src then
      local phys, spec = tonumber(user.lastPhysicalDamageTaken) or 0, tonumber(user.lastSpecialDamageTaken) or 0
      if phys <= 0 and spec <= 0 then return true end
      local id = phys >= spec and user.lastPhysicalById or user.lastSpecialById
      local okS, State = pcall(require, "src.core.game3.battle.state")
      src = okS and id ~= nil and State.battler(M.st, id) or nil
    end
    if src and src ~= user and M.adapter:hp(src) > 0 then
      M.target, M.tname = src, M.adapter:displayName(src)
    end
    if M.adapter:hp(M.target) <= 0 then return true end
  elseif rule == "BURN_UP" then
    return not M.adapter:hasType(M.user, 10)                                     -- FIRE
  elseif rule == "DOUBLE_SHOCK" then
    return not M.adapter:hasType(M.user, 13)                                     -- ELECTRIC
  elseif rule == "SYNCHRONOISE" then
    local u, t = M.user, M.target
    local shared = false
    for _, ty in ipairs({ u.type1, u.type2 }) do
      if ty and (ty == t.type1 or ty == t.type2) then shared = true end
    end
    return not shared
  elseif rule == "GIGATON_HAMMER" then
    return M.user.__ndxLastMove == tonumber(M.mnum)
  elseif rule == "FLING" then
    local item = itemOf(M.user)
    return item == 0 or itemQuiet(M.adapter, M.user) or flingPower(item) == 0
      or MoveRules.formBound(item, M.user, M.user)
  elseif rule == "NATURAL_GIFT" then
    return not isBerry(itemOf(M.user)) or itemQuiet(M.adapter, M.user)
  elseif rule == "BELCH" then
    return not (M.user.__ndxAteBerry or isBerry(tonumber(M.user.expUsedHeldItem) or 0))
  end
  return false
end

local function prefixed(ad, b)
  local ok, State = pcall(require, "src.core.game3.battle.state")
  if ok and State.prefixedName then
    local okN, n = pcall(State.prefixedName, ad._st, b)
    if okN and n then return n end
  end
  return ad:displayName(b)
end

-- the rules that are a move's added effect: none under Sheer Force (src/abilities_more.lua)
local ADDED = { SPARKLING_ARIA = true, DIRE_CLAW = true, EERIE_SPELL = true }

local function after(rule, M)
  local ad, user, target = M.adapter, M.user, M.target
  if not (ad and user and target) or M.failed then return end
  local landed = M.targetDamaged and not M.noEffect
  local targetUp = ad:hp(target) > 0
  local RA = MoveRules.abilities
  if ADDED[rule] and user.__ndxAbSheer == true then return end
  -- Shield Dust, Covert Cloak
  local function spared() return RA ~= nil and RA.sparedAdded ~= nil and RA.sparedAdded(ad, target) end
  if rule == "CLEAR_SMOG" and landed and targetUp and not M.hitSubstitute and target.stages then
    local any = false
    for _, k in ipairs(STAGES) do
      if stageOf(target, k) ~= 0 then target.stages[k] = 0; any = true end
    end
    if any then ad:say(prefixed(ad, target) .. "'s stat changes\nwere removed!") end
  elseif rule == "FELL_STINGER" and landed and not targetUp and ad:hp(user) > 0 then
    local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
    if okS then Secondary.changeStat(ad, user, "attack", 3, { user = true, certain = true }) end
  elseif rule == "FINAL_GAMBIT" and landed and ad:hp(user) > 0 then
    ad:applyHpLoss(user, ad:hp(user))
    if M.tryFaintUser then M:tryFaintUser() end
  elseif (rule == "MIND_BLOWN" or (rule == "CHLOROBLAST" and (M.hitsLanded or 0) > 0 and not M.noEffect))
      and ad:hp(user) > 0 and abilityOf(ad, user) ~= "MAGIC_GUARD" and not M.__ndxHalfPaid then
    -- once a move: Mind Blown hits everyone around it in a double battle, the cost is still half.
    -- It is paid on a miss too, Chloroblast's only for a hit
    M.__ndxHalfPaid = true
    ad:applyHpLoss(user, math.ceil(ad:maxHp(user) / 2))
    ad:say(prefixed(ad, user) .. " lost half\nof its HP!")
    if M.tryFaintUser then M:tryFaintUser() end
  elseif rule == "SPARKLING_ARIA" and landed and targetUp and ad:status(target) == "BRN" then
    ad:clearStatus(target)
    ad:say(prefixed(ad, target) .. "'s burn\nwas healed!")
  elseif rule == "WAKE_UP_SLAP" and landed and targetUp and not M.hitSubstitute
      and ad:status(target) == "SLP" then
    ad:clearStatus(target)
    ad:sayText("STRINGID_PKMNWOKEUP", { atk = target })
  elseif (rule == "BURN_UP" or rule == "DOUBLE_SHOCK") and landed then
    -- the user loses the type; a single-typed one is left typeless (MYSTERY)
    local t = rule == "BURN_UP" and 10 or 13
    if user.type2 == t then user.type2 = nil
    elseif user.type1 == t then user.type1, user.type2 = user.type2 or 9, nil end
    if user.expTransform then
      if user.expTransform.type2 == t then user.expTransform.type2 = nil
      elseif user.expTransform.type1 == t then user.expTransform.type1, user.expTransform.type2 = user.expTransform.type2 or 9, nil end
    end
    ad:say(prefixed(ad, user) .. (rule == "BURN_UP" and " burned itself out!" or " used up all\nof its electricity!"))
  elseif rule == "GLAIVE_RUSH" and landed then
    user.__ndxGlaiveRush = true
  elseif rule == "ROUND" and landed and M.st then
    M.st.__ndxRound = { turn = M.st.turn, by = user }
  elseif rule == "FLAME_BURST" and (M.hitsLanded or 0) > 0 and not M.noEffect then
    -- the flames reach the target's partner too: 1/16 of its HP
    local p = RA and RA.partnerOf(ad, target)
    if p and p ~= user and p.semiInvulnerable == nil and abilityOf(ad, p) ~= "MAGIC_GUARD" then
      ad:applyHpLoss(p, math.max(1, math.floor(ad:maxHp(p) / 16)))
      ad:say("The bursting flame hit\n" .. prefixed(ad, p) .. "!")
      if M.faintMessage then M:faintMessage(p, 0) end
    end
  elseif rule == "DIRE_CLAW" and landed and targetUp and not M.hitSubstitute and not spared()
      and ad:roll(1, 100) <= (abilityOf(ad, user) == "SERENE_GRACE" and 100 or 50) then
    local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
    if okS then Secondary.set(M, ({ "POISON", "PARALYSIS", "SLEEP" })[ad:roll(1, 3)], false, false, false) end
  elseif rule == "FLING" or rule == "NATURAL_GIFT" then
    local item = itemOf(user)
    if rule == "FLING" then ad:say(prefixed(ad, user) .. " flung its\n" .. itemName(item) .. "!") end
    consume(ad, user)
    if rule == "FLING" and landed and targetUp and not M.hitSubstitute then MoveRules.flung(M, item, spared()) end
  elseif (rule == "BUG_BITE" or rule == "PLUCK" or rule == "INCINERATE") and landed and not M.hitSubstitute
      and (targetUp or rule ~= "INCINERATE") then
    local item = itemOf(target)
    local row = heldRow(item)
    local burns = rule == "INCINERATE" and row ~= nil and tostring(row.id):find("_GEM$") ~= nil
    -- Sticky Hold keeps it, while its holder stands
    if (isBerry(item) or burns) and not (targetUp and abilityOf(ad, target) == "STICKY_HOLD") then
      local name = itemName(item)
      target.item = 0
      local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
      if okS and Secondary.persistItem then Secondary.persistItem(target, 0) end
      if rule == "INCINERATE" then
        ad:say(prefixed(ad, target) .. "'s " .. name .. "\nwas burned up!")
      else
        -- its eater has the Berry's effect
        local line = prefixed(ad, user) .. " stole and ate\n" .. prefixed(ad, target) .. "'s " .. name .. "!"
        if ad:hp(user) > 0 then MoveRules.eatBerry(ad, user, item, line) else ad:say(line) end
      end
    end
  elseif rule == "CORE_ENFORCER" and landed and targetUp and not M.hitSubstitute
      and M.st and target.__ndxMovedTurn == M.st.turn and abilityOf(ad, target)
      and not (MoveRules.abilityGuard and MoveRules.abilityGuard(ad, user, target, "suppress")) then
    target.expTracedAbility, target.expAbilitySuppressed = nil, true
    ad:say(prefixed(ad, target) .. "'s ability\nwas suppressed!")
  elseif rule == "PLASMA_FISTS" and landed and M.st then
    M.st.__ndxIonDeluge = M.st.turn
    ad:say("A deluge of ions showers\nthe battlefield!")
  elseif rule == "EERIE_SPELL" and landed and targetUp and not M.hitSubstitute and not spared() then
    local mon = monOf(target)
    local last = tonumber(target.lastMoveId or target.lastMove) or target.__ndxLastMove
    for i, m in ipairs(mon.moves or {}) do
      if tonumber(m) == last and mon.pp and (tonumber(mon.pp[i]) or 0) > 0 then
        local before = mon.pp[i]
        mon.pp[i] = math.max(0, mon.pp[i] - 3)
        local okMo, Moves = pcall(require, "src.core.game3.battle.moves")
        local name = okMo and Moves.displayName and Moves.displayName(last) or "its move"
        ad:say(prefixed(ad, target) .. "'s " .. tostring(name) .. "\nlost " .. (before - mon.pp[i]) .. " PP!")
        break
      end
    end
  end
end

local STATS5 = { "attack", "defense", "spAtk", "spDef", "speed" }

local function changeStats(ad, b, list, delta, flags)
  local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
  if not okS then return false end
  local any = false
  for _, stat in ipairs(list) do
    if Secondary.changeStat(ad, b, stat, delta, flags) == "worked" then any = true end
  end
  return any
end

local function statOf(b, k)
  local over = b.__ndxStat
  return tonumber(over and over[k]) or tonumber(monOf(b)[k]) or 0
end

-- b's standing partner (nil in a single battle): src/abilities.lua's (MoveRules.abilities, set
-- by install's opts.abilities or src/abilities_more.lua)
local function partnerOf(ad, b)
  local RA = MoveRules.abilities
  return RA and RA.partnerOf(ad, b) or nil
end

local function genderOf(b)
  local g = monOf(b).gender
  if g == "M" or g == "F" then return g end
  return nil
end

-- a Berry eaten whatever its holder's HP (Teatime, Stuff Cheeks, Cud Chew): its effect, then it is
-- gone. The cart only eats one at its trigger (HeldItems.normal); a Berry with nothing to do here (a
-- resist Berry, Leppa with every move's PP full) is simply eaten. `item`: someone else's Berry (Bug
-- Bite, Fling), what b holds itself stays; `line`: what is said instead of "ate its ..."
local BERRY_STATS = { "attack", "defense", "speed", "spAtk", "spDef" }
local function eatBerry(ad, b, item, line)
  local okH, HeldItems = pcall(require, "src.core.game3.battle.held_items")
  local given, own = item ~= nil, b.item
  item = item or itemOf(b)
  if not (okH and item ~= 0) then return end
  if given then b.item = item end
  local H = HeldItems.HOLD
  -- the move makes it eat: Unnerve does not stop it (src/abilities_more.lua's HeldItems.of wrap
  -- asks MoveRules._forceEat); Klutz and Magic Room still keep the Berry's effect quiet
  MoveRules._forceEat = true
  local okOf, he, param = pcall(HeldItems.of, b, "residual", ad._st)
  MoveRules._forceEat = nil
  if given then b.item = own end
  he, param = okOf and tonumber(he) or 0, okOf and tonumber(param) or 0
  ad:say(line or (prefixed(ad, b) .. " ate its\n" .. itemName(item) .. "!"))
  if not given then consume(ad, b) end
  b.__ndxAteBerry = true                           -- Belch
  local row = heldRow(item)
  local kind = row and row.effect and row.effect.kind
  if kind == "berryMicle" then
    b.__ndxHeldVol = b.__ndxHeldVol or {}
    b.__ndxHeldVol.micle = true
  elseif kind and type(row.effect.stats) == "table" then
    -- Kee, Maranga
    local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
    for stat, n in pairs(row.effect.stats) do
      if okS then Secondary.changeStat(ad, b, stat, n, { certain = true }) end
    end
  end
  local maxHp, hp = ad:maxHp(b), ad:hp(b)
  if he == H.RESTORE_HP then
    if hp < maxHp then ad:heal(b, math.min(param, maxHp - hp)) end
  elseif he >= H.CONFUSE_SPICY and he <= H.CONFUSE_SOUR then
    if hp < maxHp then ad:heal(b, math.min(math.max(1, math.floor(maxHp / math.max(1, param))), maxHp - hp)) end
    local mon = b.mon or {}
    if HeldItems.flavorRelation(mon.personality, he - H.CONFUSE_SPICY) < 0 and abilityOf(ad, b) ~= "OWN_TEMPO"
        and (b.confusionTurns or 0) <= 0 then
      b.confusionTurns = ad:roll(0, 3) % 4 + 2
      ad:sayText("STRINGID_PKMNWASCONFUSED", { eff = b })
    end
  elseif he >= H.ATTACK_UP and he <= H.SP_DEFENSE_UP then
    local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
    if okS then Secondary.changeStat(ad, b, BERRY_STATS[he - H.ATTACK_UP + 1], 1, { certain = true }) end
  elseif he == H.RANDOM_STAT_UP then
    local open = {}
    for _, k in ipairs(BERRY_STATS) do if (b.stages[k] or 0) < 6 then open[#open + 1] = k end end
    local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
    if okS and #open > 0 then Secondary.changeStat(ad, b, open[ad:roll(1, #open)], 2, { certain = true }) end
  elseif he == H.CRITICAL_UP then
    if not (b.focusEnergy or b.expFocusEnergy) then
      b.focusEnergy, b.expFocusEnergy = true, true
      ad:sayText("STRINGID_PKMNGETTINGPUMPED", { atk = b })
    end
  elseif he == H.RESTORE_PP then
    -- the first move without PP left, else the first that used some
    local mon = b.mon or {}
    local okM, Moves = pcall(require, "src.core.game3.battle.moves")
    local pick
    for pass = 1, 2 do
      for i, m in ipairs(mon.moves or {}) do
        local pp = tonumber(mon.pp and mon.pp[i])
        local rec = okM and (tonumber(m) or 0) > 0 and Moves.get(m) or nil
        if not pick and pp and rec and (pass == 1 and pp == 0 or pass == 2 and pp < (tonumber(rec.pp) or 0)) then
          pick = i
          mon.pp[i] = math.min(math.max(tonumber(rec.pp) or 0, pp), pp + math.max(1, param))
        end
      end
    end
  elseif he >= H.CURE_PAR and he <= H.CURE_FRZ then
    local want = ({ [H.CURE_PAR] = "PAR", [H.CURE_SLP] = "SLP", [H.CURE_PSN] = "PSN", [H.CURE_BRN] = "BRN",
      [H.CURE_FRZ] = "FRZ" })[he]
    local s = ad:status(b)
    if s and (s == want or (want == "PSN" and s == "TOX")) then
      if s == "SLP" then b.expNightmare = nil end
      ad:clearStatus(b)
      ad:say(prefixed(ad, b) .. "'s status\nreturned to normal!")
    end
  elseif he == H.CURE_STATUS or he == H.CURE_CONFUSION then
    local any = false
    if he == H.CURE_STATUS and ad:status(b) then ad:clearStatus(b); b.expNightmare = nil; any = true end
    if (b.confusionTurns or 0) > 0 then b.confusionTurns = nil; any = true end
    if any then ad:say(prefixed(ad, b) .. "'s status\nreturned to normal!") end
  end
end
MoveRules.eatBerry = eatBerry

-- what a flung item does to the Pokemon it hit: a Berry is eaten, a White or Mental Herb works on it,
-- some hurt it (an added effect: `spared` by Shield Dust or a Covert Cloak)
function MoveRules.flung(M, item, spared)
  local ad, target = M.adapter, M.target
  if isBerry(item) then return eatBerry(ad, target, item, prefixed(ad, target) .. " ate the\n" .. itemName(item) .. "!") end
  local row = heldRow(item)
  local key = tostring(row and row.id or itemName(item)):gsub("[^%w]", "")
  if key == "WHITEHERB" then
    local any = false
    for _, k in ipairs(STAGES) do if stageOf(target, k) < 0 then target.stages[k], any = 0, true end end
    if any then ad:say(prefixed(ad, target) .. "'s lowered stats\nwere restored!") end
  elseif key == "MENTALHERB" then
    if target.expInfatuated then
      target.expInfatuated, target.expInfatuatedWith, target.expInfatuatedBy = nil, nil, nil
      ad:say(prefixed(ad, target) .. " got over\nits infatuation!")
    end
  elseif FLING_EFFECT[key] and not spared then
    local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
    if okS then Secondary.set(M, FLING_EFFECT[key], false, false, false) end
  end
end

-- An item that decides its holder's form (data/form_changes.lua's `held` changes) never changes
-- hands with a Pokemon of that species, as in the games: Bestow fails. By the item's slug -> the
-- species' National number; the sets by their slug's ending
local FORM_ITEM = { ["griseous-orb"] = 487, ["griseous-core"] = 487, ["adamant-crystal"] = 483,
  ["lustrous-globe"] = 484, ["rusted-sword"] = 888, ["rusted-shield"] = 889 }
local FORM_ITEM_SET = { { "%-plate$", 493 }, { "%-drive$", 649 }, { "%-memory$", 773 }, { "%-mask$", 1017 } }
local function formItemDex(item)
  local row = heldRow(item)
  local slug = row and row.slug
  if type(slug) ~= "string" then return nil end
  if FORM_ITEM[slug] then return FORM_ITEM[slug] end
  for _, s in ipairs(FORM_ITEM_SET) do if slug:find(s[1]) then return s[2] end end
  return nil
end
local function nationalOf(b)
  local okP, P = pcall(require, "src.core.game3.pokemon")
  local sp = tonumber(monOf(b).species)
  if not (okP and sp and P.national) then return nil end
  local ok, n = pcall(P.national, sp)
  return ok and tonumber(n) or nil
end
-- true when `item` can't go from `a` to `b` (either is the species the item decides the form of)
local function formBound(item, a, b)
  local dex = formItemDex(item)
  if dex ~= nil then return nationalOf(a) == dex or nationalOf(b) == dex end
  return MoveRules.gimmickItem ~= nil and MoveRules.gimmickItem(item, a, b) or false
end
MoveRules.formBound = formBound
-- fn(item, a, b) -> whether it is a Z-Crystal, or the Mega Stone or orb of a's or b's species
-- (src/abilities_more.lua sets it)
MoveRules.gimmickItem = nil

-- the status moves with a rule of their own (effect byte 250)
local function statusRule(rule, ad, user, target, M)
  local st = ad._st
  if rule == "LASER_FOCUS" then
    if M and M.attackAnimation then M:attackAnimation() end
    user.__ndxLaserFocus = st and st.turn or 0
    ad:say(prefixed(ad, user) .. " concentrated\nintensely!")
  elseif rule == "TAKE_HEART" then
    if ad:status(user) then
      ad:clearStatus(user)
      ad:say(prefixed(ad, user) .. "'s status\nreturned to normal!")
    end
  else
    local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
    local function anim() if M and M.attackAnimation then M:attackAnimation() end end
    local function fail() if M then M.failed = true end ad:sayFail() end
    local function accuracy(mode)
      if M and M.accuracyCheck then return M:accuracyCheck(mode or "normal", true) end
      return true
    end
    local foe = target and target ~= user and target or nil
    local turn = st and st.turn
    if rule == "WORRY_SEED" or rule == "ENTRAINMENT" or rule == "SIMPLE_BEAM" or rule == "GASTRO_ACID" then
      if not foe or not accuracy("lockon") then return true end
      local cur = abilityOf(ad, foe)
      if rule == "GASTRO_ACID" and foe.expAbilitySuppressed then return fail() end
      -- an ability that can't be suppressed, overwritten or given, or an Ability Shield
      -- (src/abilities_more.lua)
      local guard = MoveRules.abilityGuard
      local how = rule == "GASTRO_ACID" and "suppress" or rule == "ENTRAINMENT" and "entrain" or "replace"
      if guard and guard(ad, user, foe, how) then return fail() end
      anim()
      if rule == "GASTRO_ACID" then
        foe.expTracedAbility, foe.expAbilitySuppressed = nil, true
        ad:say(prefixed(ad, foe) .. "'s ability\nwas suppressed!")
      else
        local name = rule == "WORRY_SEED" and "INSOMNIA" or rule == "SIMPLE_BEAM" and "SIMPLE" or abilityOf(ad, user)
        if not name or name == cur then return fail() end
        setAbility(foe, name)
        ad:say(prefixed(ad, foe) .. " acquired\n" .. tostring(name):gsub("_", " ") .. "!")
      end
    elseif rule == "DOODLE" then
      if not foe or not accuracy("lockon") then return true end
      local name = abilityOf(ad, foe)
      if not name or name == "WONDER_GUARD" then return fail() end
      if MoveRules.abilityGuard and MoveRules.abilityGuard(ad, user, foe, "copy") then return fail() end
      anim()
      for _, b in ipairs({ user, partnerOf(ad, user) }) do if b then setAbility(b, name) end end
      ad:say(prefixed(ad, user) .. " acquired\n" .. tostring(name):gsub("_", " ") .. "!")
    elseif rule == "SOAK" or rule == "MAGIC_POWDER" then
      if not foe or not accuracy() then return true end
      local t = rule == "SOAK" and 11 or 14
      if foe.type1 == t and (foe.type2 == nil or foe.type2 == t) then return fail() end
      anim()
      foe.type1, foe.type2, foe.__ndxType3 = t, nil, nil
      if foe.expTransform then foe.expTransform.type1, foe.expTransform.type2 = t, nil end
      ad:say(prefixed(ad, foe) .. " transformed into\nthe " .. (t == 11 and "WATER" or "PSYCHIC") .. " type!")
    elseif rule == "REFLECT_TYPE" then
      if not foe or (foe.type1 == 9 and foe.type2 == nil) then return fail() end
      if not accuracy() then return true end                         -- Protect, a vanished foe
      anim()
      user.type1, user.type2, user.__ndxType3 = foe.type1, foe.type2, foe.__ndxType3
      if user.expTransform then user.expTransform.type1, user.expTransform.type2 = foe.type1, foe.type2 end
      ad:say(prefixed(ad, user) .. "'s type became\nthe same as " .. prefixed(ad, foe) .. "'s!")
    elseif rule == "TRICK_OR_TREAT" or rule == "FORESTS_CURSE" then
      if not foe or not accuracy() then return true end
      local t = rule == "TRICK_OR_TREAT" and 7 or 12
      if foe.type1 == t or foe.type2 == t or foe.__ndxType3 == t then return fail() end
      anim()
      foe.__ndxType3 = t
      ad:say((t == 7 and "GHOST" or "GRASS") .. " type was added\nto " .. prefixed(ad, foe) .. "!")
    elseif rule == "TAR_SHOT" then
      -- used again it still lowers Speed
      if not foe or not accuracy() then return true end
      local already = foe.__ndxTarShot
      anim()
      foe.__ndxTarShot = true
      changeStats(ad, foe, { "speed" }, -1, { allowPtr = true })
      if not already then ad:say(prefixed(ad, foe) .. " became weaker\nto fire!") end
    elseif rule == "ELECTRIFY" then
      if not foe or foe.__ndxMovedTurn == turn then return fail() end
      if not accuracy() then return true end
      anim()
      foe.__ndxElectrified = turn
      ad:say(prefixed(ad, foe) .. "'s moves have been\nelectrified!")
    elseif rule == "ION_DELUGE" then
      anim()
      st.__ndxIonDeluge = turn
      ad:say("A deluge of ions showers\nthe battlefield!")
    elseif rule == "POWER_SPLIT" or rule == "GUARD_SPLIT" then
      if not foe then return fail() end
      if not accuracy() then return true end
      anim()
      local keys = rule == "POWER_SPLIT" and { "attack", "spAtk" } or { "defense", "spDef" }
      for _, b in ipairs({ user, foe }) do b.__ndxStat = b.__ndxStat or {} end
      local avg = {}
      for _, k in ipairs(keys) do avg[k] = math.floor((statOf(user, k) + statOf(foe, k)) / 2) end
      for _, k in ipairs(keys) do user.__ndxStat[k], foe.__ndxStat[k] = avg[k], avg[k] end
      ad:say(prefixed(ad, user) .. " shared its\n" .. (rule == "POWER_SPLIT" and "power" or "guard") .. " with the target!")
    elseif rule == "POWER_SWAP" or rule == "GUARD_SWAP" or rule == "HEART_SWAP" then
      if not foe then return fail() end
      if not accuracy() then return true end
      anim()
      local keys = rule == "POWER_SWAP" and { "attack", "spAtk" } or rule == "GUARD_SWAP" and { "defense", "spDef" }
        or { "attack", "defense", "spAtk", "spDef", "speed", "accuracy", "evasion" }
      for _, k in ipairs(keys) do
        user.stages[k], foe.stages[k] = foe.stages[k] or 0, user.stages[k] or 0
      end
      ad:say(prefixed(ad, user) .. " switched stat changes\nwith the target!")
    elseif rule == "SPEED_SWAP" then
      if not foe then return fail() end
      if not accuracy() then return true end
      anim()
      local a, b = statOf(user, "speed"), statOf(foe, "speed")
      user.__ndxStat, foe.__ndxStat = user.__ndxStat or {}, foe.__ndxStat or {}
      user.__ndxStat.speed, foe.__ndxStat.speed = b, a
      ad:say(prefixed(ad, user) .. " switched SPEED\nwith the target!")
    elseif rule == "POWER_TRICK" then
      anim()
      local a, d = statOf(user, "attack"), statOf(user, "defense")
      user.__ndxStat = user.__ndxStat or {}
      user.__ndxStat.attack, user.__ndxStat.defense = d, a
      ad:say(prefixed(ad, user) .. " switched its\nATTACK and DEFENSE!")
    elseif rule == "TOPSY_TURVY" then
      if not foe or not accuracy() then return true end
      local any = false
      for k, v in pairs(foe.stages) do if (tonumber(v) or 0) ~= 0 then foe.stages[k] = -v any = true end end
      if not any then return fail() end
      anim()
      ad:say(prefixed(ad, foe) .. "'s stat changes\nwere all reversed!")
    elseif rule == "STRENGTH_SAP" then
      if not foe or not accuracy() then return true end
      if (foe.stages.attack or 0) <= -6 then return fail() end
      anim()
      local okD, Damage = pcall(require, "src.core.game3.battle.damage")
      local amount = statOf(foe, "attack")
      if okD and Damage.applyStage then amount = Damage.applyStage(amount, foe.stages.attack or 0) end
      changeStats(ad, foe, { "attack" }, -1, { allowPtr = true })
      if abilityOf(ad, foe) == "LIQUID_OOZE" then
        -- what it drains hurts
        if abilityOf(ad, user) ~= "MAGIC_GUARD" then
          ad:applyHpLoss(user, math.max(1, math.floor(amount)))
          ad:sayText("STRINGID_ITSUCKEDLIQUIDOOZE", { atk = user })
          if M and M.tryFaintUser then M:tryFaintUser() end
        end
      elseif ad:hp(user) < ad:maxHp(user) and (user.__ndxHealBlock or 0) <= 0 then
        ad:heal(user, math.max(1, math.floor(amount)))
        ad:sayText("STRINGID_PKMNREGAINEDHEALTH", { def = user })
      end
    elseif rule == "VENOM_DRENCH" then
      local status = foe and ad:status(foe)
      if not (status == "PSN" or status == "TOX") or not accuracy() then
        if foe and accuracy() then return fail() end
        return true
      end
      anim()
      changeStats(ad, foe, { "attack", "spAtk", "speed" }, -1, { allowPtr = true })
    elseif rule == "CAPTIVATE" then
      if not foe or not accuracy() then return true end
      local g1, g2 = genderOf(user), genderOf(foe)
      if not (g1 and g2 and g1 ~= g2) or abilityOf(ad, foe) == "OBLIVIOUS" then return fail() end
      anim()
      changeStats(ad, foe, { "spAtk" }, -2, { allowPtr = true })
    elseif rule == "ACUPRESSURE" then
      local who = (foe and foe.side == user.side) and foe or user
      local open = {}
      for _, k in ipairs({ "attack", "defense", "spAtk", "spDef", "speed", "accuracy", "evasion" }) do
        if (who.stages[k] or 0) < 6 then open[#open + 1] = k end
      end
      if #open == 0 then return fail() end
      anim()
      changeStats(ad, who, { open[ad:roll(1, #open)] }, 2, { user = who == user, certain = true })
    elseif rule == "CLANGOROUS_SOUL" or rule == "FILLET_AWAY" then
      local cost = rule == "CLANGOROUS_SOUL" and math.floor(ad:maxHp(user) / 3) or math.floor(ad:maxHp(user) / 2)
      local list = rule == "CLANGOROUS_SOUL" and STATS5 or { "attack", "spAtk", "speed" }
      local room = false
      for _, k in ipairs(list) do if (user.stages[k] or 0) < 6 then room = true end end
      if ad:hp(user) <= cost or not room then return fail() end
      anim()
      ad:applyHpLoss(user, cost)
      changeStats(ad, user, list, rule == "CLANGOROUS_SOUL" and 1 or 2, { user = true, certain = true })
    elseif rule == "NO_RETREAT" then
      local room = false
      for _, k in ipairs(STATS5) do if (user.stages[k] or 0) < 6 then room = true end end
      if not room or user.__ndxNoRetreat then return fail() end
      anim()
      changeStats(ad, user, STATS5, 1, { user = true, certain = true })
      if not (user.expTrapped or user.escapePrevention) then
        user.expTrapped, user.escapePrevention, user.__ndxNoRetreat = true, true, true
        ad:say(prefixed(ad, user) .. " can no longer escape\nbecause it used NO RETREAT!")
      end
    elseif rule == "GEAR_UP" or rule == "MAGNETIC_FLUX" then
      local list = rule == "GEAR_UP" and { "attack", "spAtk" } or { "defense", "spDef" }
      local any = false
      for _, b in ipairs({ user, partnerOf(ad, user) }) do
        local ab = b and abilityOf(ad, b)
        if ab == "PLUS" or ab == "MINUS" then
          if not any then anim() end
          if changeStats(ad, b, list, 1, { user = b == user, certain = true }) then any = true end
        end
      end
      if not any then return fail() end
    elseif rule == "ROTOTILLER" or rule == "FLOWER_SHIELD" then
      local any = false
      for _, b in ipairs(ad:activeBattlers()) do
        -- Rototiller: only those on the ground
        local field = MoveRules.field
        if ad:hasType(b, 12) and (rule == "FLOWER_SHIELD" or (b.semiInvulnerable == nil
            and not (field and field.grounded and not field.grounded(ad, b)))) then
          if not any then anim() end
          local list = rule == "ROTOTILLER" and { "attack", "spAtk" } or { "defense" }
          if changeStats(ad, b, list, 1, { user = b == user, certain = b == user, allowPtr = b ~= user }) then any = true end
        end
      end
      if not any then return fail() end
    elseif rule == "DECORATE" or rule == "AROMATIC_MIST" then
      local ally = partnerOf(ad, user)
      if not ally then return fail() end
      anim()
      if rule == "DECORATE" then changeStats(ad, ally, { "attack", "spAtk" }, 2, { certain = true })
      else changeStats(ad, ally, { "spDef" }, 1, { certain = true }) end
    elseif rule == "STUFF_CHEEKS" then
      local item = itemOf(user)
      if not isBerry(item) or (user.stages.defense or 0) >= 6 then return fail() end
      anim()
      eatBerry(ad, user)
      changeStats(ad, user, { "defense" }, 2, { user = true, certain = true })
    elseif rule == "BESTOW" then
      -- the user's item goes to a foe holding none (not Mail, the Enigma Berry, an item that
      -- decides the user's or the foe's form, through a substitute or a knocked-off user). A foe's
      -- gift to your Pokemon lasts the battle only: the cart keeps the battler's item on its party
      -- Pokemon (Secondary.persistItem) only for one of yours that gives, or a foe that takes
      local item = tonumber(user.item) or 0
      local mail = okS and Secondary.isMail and Secondary.isMail(item)
      if not foe or item == 0 or item == 175 or mail or (tonumber(foe.item) or 0) ~= 0
          or (foe.substituteHP or 0) > 0 or user.expKnockedOff or formBound(item, user, foe) then
        return fail()
      end
      anim()
      user.item, foe.item = 0, item
      if okS and Secondary.persistItem then
        Secondary.persistItem(user, 0)
        if foe.side ~= "player" then Secondary.persistItem(foe, item) end
      end
      ad:say(prefixed(ad, foe) .. " received " .. itemName(item) .. "\nfrom " .. prefixed(ad, user) .. "!")
    elseif rule == "TEATIME" then
      local eaters = {}
      for _, b in ipairs(ad:activeBattlers()) do
        if ad:hp(b) > 0 and b.semiInvulnerable == nil and isBerry(itemOf(b)) then eaters[#eaters + 1] = b end
      end
      if #eaters == 0 then return fail() end
      anim()
      ad:say("It's teatime! Everyone dug in\nto their Berries!")
      for _, b in ipairs(eaters) do eatBerry(ad, b) end
    elseif rule == "POWDER" then
      if not foe or not accuracy() then return true end
      anim()
      foe.__ndxPowder = turn
      ad:say(prefixed(ad, foe) .. " is covered\nin powder!")
    elseif rule == "PSYCHO_SHIFT" then
      local status = ad:status(user)
      if not foe or not status or ad:status(foe) or not accuracy() then
        if foe and not (status and not ad:status(foe)) then return fail() end
        return true
      end
      if not ad:applyStatus(foe, status, user) then return fail() end
      anim()
      ad:clearStatus(user)
      ad:say(prefixed(ad, user) .. " transferred its\nstatus to " .. prefixed(ad, foe) .. "!")
    elseif rule == "MIRACLE_EYE" then
      if not foe or foe.__ndxMiracleEye or not accuracy() then
        if foe and foe.__ndxMiracleEye then return fail() end
        return true
      end
      -- (Psychic moves hit a Dark type, prepare above; its evasion no longer counts,
      -- src/abilities_more.lua's accuracy check)
      anim()
      foe.__ndxMiracleEye = true
      ad:sayText("STRINGID_PKMNIDENTIFIED", { atk = user, def = foe })
    else
      return false
    end
  end
  return true
end

-- Events have to be subscribed when the mod loads; they act once install() has filled _rules.
function MoveRules.hooks(mod)
  mod.events:on("battle.move_used", function(ev)
    local st, user = ev and ev.battle, ev and ev.user
    if type(st) ~= "table" or type(user) ~= "table" then return end
    user.__ndxMovedTurn = st.turn
    user.__ndxGlaiveRush = nil                     -- Glaive Rush lasts until the user moves again
    local num = tonumber(ev.moveNum)
    st.__ndxMoveNow = num                          -- the move being used (its charge line asks)
    -- the last move anyone used (Copycat copies it; not Copycat itself)
    if num and num ~= MoveRules._copycat then st.__ndxLastUsed = num end
    if not num then return end
    user.__ndxLastMove = num
    local rule = MoveRules._rules[num]
    if rule == "FUSION_FLARE" or rule == "FUSION_BOLT" then st.__ndxFusion = { turn = st.turn, rule = rule } end
    local mon = monOf(user)
    if not (user.__ndxUsed and user.__ndxUsed.mon == mon) then user.__ndxUsed = { mon = mon, moves = {} } end
    user.__ndxUsed.moves[num] = true
    if MoveRules._rules[num] == "ECHOED_VOICE" and not ev.isCalled then
      local e = st.__ndxEcho
      if e and e.turn == st.turn then
        -- a second use the same turn keeps the count
      elseif e and st.turn and e.turn == st.turn - 1 then
        e.turn, e.count = st.turn, math.min(5, e.count + 1)
      else
        st.__ndxEcho = { turn = st.turn, count = 1 }
      end
    end
  end)
  mod.events:on("battle.fainted", function(ev)
    local st, b = ev and ev.battle, ev and ev.battler
    if type(st) ~= "table" or type(b) ~= "table" or not b.side then return end
    st.__ndxFainted = st.__ndxFainted or {}
    st.__ndxFainted[b.side] = st.turn                                -- Retaliate
    st.__ndxFaintCount = st.__ndxFaintCount or {}
    st.__ndxFaintCount[b.side] = (st.__ndxFaintCount[b.side] or 0) + 1   -- Last Respects
  end)
  -- Rage Fist: how often the Pokemon was hit this battle (kept across switches, never saved)
  mod.events:on("battle.damage_dealt", function(ev)
    local st, target = ev and ev.battle, ev and ev.target
    if type(st) ~= "table" or type(target) ~= "table" or ev.substitute or (tonumber(ev.damage) or 0) <= 0 then return end
    -- who hurt it this turn (Avalanche), and the last hit of a foe's (Metal Burst)
    local user = ev.user
    if type(user) == "table" and user ~= target then
      target.__ndxHurtBy = target.__ndxHurtBy or {}
      target.__ndxHurtBy[user] = st.turn
      if user.side ~= target.side then
        target.__ndxLastHit = { turn = st.turn, by = user, damage = tonumber(ev.damage) }
      end
    end
    st.__ndxHits = st.__ndxHits or setmetatable({}, { __mode = "k" })
    local mon = monOf(target)
    st.__ndxHits[mon] = (st.__ndxHits[mon] or 0) + 1
  end)
  -- Glaive Rush: the user can't dodge until it moves again. A newer damaging move that never
  -- misses (PokeAPI accuracy none -> 0 here: Flower Trick, Clear Smog, Hyperspace Hole...) and
  -- whose effect isn't the cart's ALWAYS_HIT: the engine reads its accuracy 0 as a 0% chance,
  -- so it hits here instead (still not a Pokemon mid-Fly or Dig, as Swift: checked before this)
  mod.hooks:wrap("battle.accuracy", function(nextFn, c)
    if type(c) == "table" and tonumber(c.accuracy) then
      local num = tonumber(c.moveNum) or -1
      local byWeather = WEATHER_ACCURACY[MoveRules._weather[num] or ""]
      local w = byWeather and MoveRules.weatherOf(c.battle, adapter())
      if (c.target and (c.target.__ndxGlaiveRush or (c.target.minimized and MoveRules._stomps[num])))
          or MoveRules._neverMiss[num] or (w and byWeather[w] == true) then
        c.accuracy = 100
      elseif w and tonumber(byWeather[w]) then
        -- Hurricane in sun: its 70 becomes 50, the stage changes already worked in
        c.accuracy = math.floor(c.accuracy * byWeather[w] / 70)
      end
    end
    return nextFn(c)
  end)
  -- Solar Blade in sun, Electro Shot in rain: no charging turn
  mod.hooks:wrap("battle.charge_required", function(nextFn, c)
    local move = type(c) == "table" and c.move
    local id = type(move) == "table" and (MoveRules._weather[tonumber(move.num or move.index) or -1] or move.id)
    local need = id and WEATHER_CHARGE[id]
    if need and MoveRules.weatherOf(c.battle, adapter()) == need then return false end
    -- Fly / Bounce under Gravity: no flying up first (src/move_field.lua then stops the move)
    local num = type(move) == "table" and tonumber(move.num or move.index or move.numId)
    local st = type(c) == "table" and type(c.battle) == "table" and c.battle or nil
    local f = st and st.__ndxField
    if (num == 19 or num == 340) and f and (f.gravity or 0) > 0 then return false end
    return nextFn(c)
  end)
end

-- opts: { moves = src/moves.lua's registered rows, require, log, abilities = RealAbilities (optional) }
function MoveRules.install(opts)
  local require, log = opts.require, opts.log
  if type(opts.abilities) == "table" then MoveRules.abilities = opts.abilities end
  local rules, hits, neverMiss, weather, stomps = {}, {}, {}, {}, {}
  for _, r in ipairs(opts.moves or {}) do
    if tonumber(r.index) and (WEATHER_ACCURACY[r.id] or WEATHER_CHARGE[r.id] or WEATHER_DAMAGE[r.id]) then
      weather[tonumber(r.index)] = r.id
    end
    if type(r.rule) == "string" and tonumber(r.index) then rules[tonumber(r.index)] = r.rule end
    -- moves whose only rule is here (their row has none)
    if BY_ID_RULE[r.id] and not r.rule and tonumber(r.index) then rules[tonumber(r.index)] = BY_ID_RULE[r.id] end
    if STOMPS[r.id] and tonumber(r.index) then stomps[tonumber(r.index)] = true end
    if r.hits and tonumber(r.index) then hits[tonumber(r.index)] = r.hits end
    -- accuracy 0 is "can't miss" (Play Nice, Defog, Topsy-Turvy, the Splits...): the engine
    -- would read it as a 0% chance; Protect and a vanished target still stop them
    if tonumber(r.index) and (tonumber(r.accuracy) or 0) == 0 and tonumber(r.effect) ~= ALWAYS_HIT then
      neverMiss[tonumber(r.index)] = true
    end
  end
  MoveRules._rules = rules                        -- a later install replaces what the wraps read
  MoveRules._hits = hits
  MoveRules._neverMiss = neverMiss
  MoveRules._stomps = stomps
  MoveRules._weather = weather
  MoveRules._formWeight = opts.formWeight or {}
  MoveRules._formIds = opts.formIds or {}
  for _, r in ipairs(opts.moves or {}) do
    if r.id == "COPYCAT" and tonumber(r.index) then MoveRules._copycat = tonumber(r.index) end
  end
  -- critical-hit ratio by move, past the cart's effect table: false (the borrowed Sky Attack's
  -- high ratio off: Freeze Shock, Ice Burn, Electro Shot), true (Snipe Shot)
  local CRIT = { FREEZE_SHOCK = false, ICE_BURN = false, ELECTRO_SHOT = false, SNIPE_SHOT = true }
  MoveRules._critBy = {}
  for _, r in ipairs(opts.moves or {}) do
    if CRIT[r.id] ~= nil and tonumber(r.index) then MoveRules._critBy[tonumber(r.index)] = CRIT[r.id] end
  end
  local okRu, Rules = pcall(require, "src.core.game3.battle.rules")
  if okRu and type(Rules.crit) == "table" and type(Rules.crit.stage) == "function" and not Rules.crit.__ndxCrit then
    Rules.crit.__ndxCrit = true
    local stage = Rules.crit.stage
    Rules.crit.stage = function(attacker, moveOrId, highCrit, ...)
      if highCrit == nil then
        local num = type(moveOrId) == "table" and tonumber(moveOrId.numId or moveOrId.id or moveOrId.index)
          or tonumber(moveOrId)
        local by = num and MoveRules._critBy[num]
        if by ~= nil then highCrit = by end
      end
      return stage(attacker, moveOrId, highCrit, ...)
    end
  end

  local okD, Damage = pcall(require, "src.core.game3.battle.damage")
  local okH, Hit = pcall(require, "src.core.game3.battle.effects.hit")
  local okE, Effects = pcall(require, "src.core.game3.battle.effects")
  if not (okD and okH and type(Damage.calc) == "function" and type(Hit.run) == "function") then
    if log then log:warn("move rules are off: the battle engine's damage functions were not found") end
    return false
  end

  if not Damage.__nationalDexMoveRules then
    Damage.__nationalDexMoveRules = true
    local calc = Damage.calc
    Damage.calc = function(attacker, defender, moveId, o, ...)
      local num = moveNum(moveId)
      local rule = num and MoveRules._rules[num]
      local st = o and o.adapter and o.adapter._st
      local general = type(attacker) == "table" and type(defender) == "table"
        and (attacker.__ndxLaserFocus or defender.__ndxGlaiveRush or attacker.__ndxStat or defender.__ndxStat
             or defender.__ndxType3 or defender.__ndxTarShot or defender.__ndxMiracleEye
             or (defender.minimized and MoveRules._stomps[num or -1])
             or (attacker.__ndxElectrified and st and attacker.__ndxElectrified == st.turn)
             or (st and st.turn ~= nil and st.__ndxIonDeluge == st.turn))
      if not ((rule or general) and type(attacker) == "table" and type(defender) == "table") then
        return calc(attacker, defender, moveId, o, ...)
      end
      local o2 = {}
      for k, v in pairs(o or {}) do o2[k] = v end
      local saved = {}
      local function set(tbl, key, value)
        saved[#saved + 1] = { tbl, key, tbl[key] }
        tbl[key] = value
      end
      local move = type(moveId) == "table" and moveId or {}
      if move.power == nil then
        local okM, Moves = pcall(require, "src.core.game3.battle.moves")
        local okG, m = pcall(Moves.get, num)
        if okM and okG and m then move = m end
      end
      local okP, boost = pcall(prepare, rule, attacker, defender, move, o2, set, num)
      local function restore()
        for i = #saved, 1, -1 do
          local s = saved[i]
          s[1][s[2]] = s[3]
        end
      end
      if not okP then
        restore()
        return calc(attacker, defender, moveId, o, ...)
      end
      local res = { pcall(calc, attacker, defender, moveId, o2, ...) }
      restore()
      if not res[1] then error(res[2], 0) end
      local dmg, info = res[2], res[3]
      if boost and (tonumber(dmg) or 0) > 0 and type(info) == "table"
          and (tonumber(info.effectiveness) or 1) > 1 then
        dmg = math.floor(dmg * 5461 / 4096)
      end
      local okA, d2, i2 = pcall(adjust, rule, attacker, defender, dmg, info, num)
      if okA then dmg, info = d2, i2 end
      return dmg, info
    end
  end

  -- Hydro Steam in sun, Solar Blade in rain / sand / hail (WEATHER_DAMAGE): on the engine's
  -- result, which has already applied the weather's own Water / Fire factor
  if not Damage.__nationalDexWeatherMoves then
    Damage.__nationalDexWeatherMoves = true
    local calcW = Damage.calc
    Damage.calc = function(attacker, defender, moveId, o, ...)
      local num = moveNum(moveId)
      local id = num and MoveRules._weather[num]
      local byWeather = id and WEATHER_DAMAGE[id]
      if not (byWeather and type(o) == "table") then return calcW(attacker, defender, moveId, o, ...) end
      -- the weather this very calculation is given (the hit passes its effective weather, Cloud
      -- Nine already worked in), so the factors never disagree
      local w = o.weatherKind
      if w == nil and o.weather ~= nil then
        local okR, Rules = pcall(require, "src.core.game3.battle.rules")
        w = okR and Rules.weather.kind(o.weather) or nil
      end
      local factor = byWeather[w or ""]
      if not factor then return calcW(attacker, defender, moveId, o, ...) end
      local o2 = o
      if WEATHER_BYPASS[id] == w then
        o2 = {}
        for k, v in pairs(o) do o2[k] = v end
        o2.weather, o2.weatherKind = nil, nil
      end
      local dmg, info = calcW(attacker, defender, moveId, o2, ...)
      if (tonumber(dmg) or 0) > 0 then dmg = math.max(1, math.floor(dmg * factor)) end
      return dmg, info
    end
  end

  -- the status moves with a rule (Laser Focus, Take Heart); every status move's outcome is
  -- stamped for Stomping Tantrum
  if okE and type(Effects.run) == "function" and not Effects.__nationalDexMoveRules then
    Effects.__nationalDexMoveRules = true
    local run = Effects.run
    Effects.run = function(id, ad, user, target, move, moveId, moveCtx, ...)
      local M = type(moveCtx) == "table" and moveCtx.isMoveContext and moveCtx or nil
      -- Dark Void: only Darkrai's (one that is sent back works for anyone)
      if MoveRules._rules[tonumber(M and M.mnum) or tonumber(moveId) or -1] == "DARK_VOID" and type(user) == "table"
          and not (M and M.opts and M.opts.bounced) and dexOf(user) ~= ONLY.DARK_VOID then
        if M then M.failed = true end
        if not (M and M.__ndxNotItsMove) then ad:sayFail() end
        if M then M.__ndxNotItsMove = true end
        user.__ndxLastMoveFailed = true
        return true
      end
      local fast0 = type(user) == "table" and stageOf(user, "speed") or 0
      local r = run(id, ad, user, target, move, moveId, moveCtx, ...)
      if id == "NATIONAL_DEX_GEN3_MOVE_EFFECT" then
        local num = tonumber(M and M.mnum) or tonumber(moveId)
        local rule = num and MoveRules._rules[num]
        if rule and type(user) == "table" then
          local ok, handled = pcall(statusRule, rule, ad, user, target, M)
          if ok and handled then r = true end
          -- Autotomize: 100 kg lighter each time it raises Speed
          if rule == "AUTOTOMIZE" and stageOf(user, "speed") > fast0 then
            user.__ndxLighter = (user.__ndxLighter or 0) + 1
            ad:say(prefixed(ad, user) .. " became\nnimble!")
          end
        end
      end
      if M and type(user) == "table" then user.__ndxLastMoveFailed = (M.failed or not r) and true or false end
      return r
    end
  end

  -- Low Kick / Grass Knot against a form: its weight is in forms.lua, not a Pokedex entry; and
  -- against one that Autotomize made lighter
  if type(Damage.lowKickPower) == "function" and not Damage.__nationalDexLowKick then
    Damage.__nationalDexLowKick = true
    local lowKick = Damage.lowKickPower
    Damage.lowKickPower = function(dMon, defender, ...)
      local sp = tonumber(defender and defender.species or (dMon and dMon.species))
      local w = tonumber(dMon and dMon.weight) or (sp and MoveRules._formWeight[sp])
      if type(defender) == "table" and defender.__ndxLighter then
        if not w then
          local okP, Pokemon = pcall(require, "src.core.game3.pokemon")
          local entry = okP and sp and Pokemon.dexEntry and Pokemon.dexEntry(sp)
          w = entry and tonumber(entry.weight)
        end
        if w then return lowKick({ weight = math.max(1, w - 1000 * defender.__ndxLighter) }, defender, ...) end
      end
      if w and not (dMon and dMon.weight) then return lowKick({ weight = w }, defender, ...) end
      return lowKick(dMon, defender, ...)
    end
  end

  if not Hit.__nationalDexMoveRules then
    Hit.__nationalDexMoveRules = true
    local hitRun = Hit.run
    Hit.run = function(M, ...)
      if type(M) ~= "table" or not M.user then return hitRun(M, ...) end
      local num = tonumber(M.mnum) or -1
      local rule, nHits = MoveRules._rules[num], MoveRules._hits[num]
      -- 2 to 5 hits: 35%, 35%, 15%, 15% (M.__ndxHits: Skill Link's, Loaded Dice's). Tail Slap has the
      -- cart's own effect for them, rolled here as well
      local okI, EffectIds = pcall(require, "src.core.game3.battle.effect_ids")
      local multi = okI and num > 354 and EffectIds.MULTI_HIT ~= nil and tonumber(M.effect) == EffectIds.MULTI_HIT
      local effect0 = M.effect
      if multi then M.effect, nHits = EffectIds.HIT or 0, true end
      if nHits and type(M.move) == "table" then
        local copy = {}
        for k, v in pairs(M.move) do copy[k] = v end
        M.move = copy
        -- (M.__ndxDarts: Dragon Darts, one at each foe)
        local n = M.__ndxDarts or tonumber(nHits) or M.__ndxHits
        if not n then
          local r = M.adapter:roll(1, 20)
          n = r <= 7 and 2 or r <= 14 and 3 or r <= 17 and 4 or 5
        end
        M.move.hits = n
      end
      if rule == "WATER_SHURIKEN" and type(M.move) == "table" and type(M.user) == "table"
          and MoveRules._formIds[tonumber(M.user.species) or -1] == "GRENINJA_ASH" then
        M.move.hits = 3
      end
      if not rule then
        local r = hitRun(M, ...)
        if multi then M.effect = effect0 end
        M.user.__ndxLastMoveFailed = (M.failed or M.missReason ~= nil) and true or false
        return r
      end
      local okF, fails, msgId, fill = pcall(preFails, rule, M)
      if okF and fails then
        M.user.__ndxLastMoveFailed = true
        M:attackString()
        M:ppReduce()
        M.failed = true
        if M.anim then M.anim.missed = true end
        if msgId then M.adapter:sayText(msgId, fill) else M.adapter:sayFail() end
        return
      end
      -- Sacred Sword & co. ignore evasion too: the stage is hidden for the accuracy check
      local evasion
      if (rule == "SACRED_SWORD" or rule == "DARKEST_LARIAT" or rule == "CHIP_AWAY")
          and M.target and M.target.stages then
        evasion = M.target.stages.evasion
        M.target.stages.evasion = 0
      end
      local res = { pcall(hitRun, M, ...) }
      if evasion and M.target and M.target.stages then M.target.stages.evasion = evasion end
      if not res[1] then error(res[2], 0) end
      pcall(after, rule, M)
      M.user.__ndxLastMoveFailed = (M.failed or M.missReason ~= nil) and true or false
      return res[2]
    end
  end

  local n = 0
  for _ in pairs(rules) do n = n + 1 end
  if log then log:info("move rules: %d moves", n) end
  return true
end

return MoveRules
