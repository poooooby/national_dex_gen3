-- Standalone: luajit mods/national_dex_gen3/tests/rules_today_test.lua [game] (from the gen1recomp
-- root; needs that cart imported, FireRed by default).
--
-- The newer moves and abilities by the rules of the latest games they are in, through the battle
-- engine's own functions: whole moves through Engine.resolveMove, every roll at its low end unless a
-- case says otherwise (moves hit, added effects happen, no critical hits, the damage roll at 100).
-- Battler ids in a double battle: 0 the player's left, 1 the foe's left, 2 the player's right, 3 the
-- foe's right.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"
local ROOT = H.modRoot()

local data = H.gen3Data(GAME)
H.useCart(GAME)
local Moves = require("src.core.game3.battle.moves")
data.gen3Moves = Moves
local ItemsData = require("src.core.game3.items_data")
data.gen3Items = ItemsData

local run = T.sdk.loadMods({ ROOT }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
run.loader.events:emit("game.ready", {})

local Adapter = require("src.core.game3.battle.adapter")
local Ab = require("src.core.game3.battle.abilities")
local State = require("src.core.game3.battle.state")
local Engine = require("src.core.game3.battle.engine")
local Battle = require("src.core.game3.battle")
local Damage = require("src.core.game3.battle.damage")
local Residuals = require("src.core.game3.battle.residuals")
local Commands = require("src.core.game3.battle.commands")
local Hazards = require("src.core.game3.battle.effects.hazards")
local Pokemon = require("src.core.game3.pokemon")
Adapter.textSink = function(id) return id end

local index, slotOf, held = {}, {}, {}
for _, r in ipairs(dofile(ROOT .. "/data/moves.lua")) do index[r.id] = r.index end
for _, r in ipairs(dofile(ROOT .. "/data/held_items.lua")) do held[r.id] = r.index end
for _, r in ipairs(dofile(ROOT .. "/data/species/forms.lua")) do slotOf[r.id] = r.slot end
local function num(id) return type(id) == "number" and id or (assert(index[id], "no move " .. tostring(id))) end
local function item(id) return (assert(held[id], "no item " .. tostring(id))) end
-- a newer species' slot is its National number + 64
local function dex(n) return n + 64 end

local TACKLE, GROWL, THUNDERBOLT, SWORDS_DANCE, TOXIC, FLAMETHROWER, THUNDER_WAVE = 33, 45, 85, 14, 92, 53, 86
local PIKACHU, PIDGEY, RATTATA, BULBASAUR, GASTLY, MAGIKARP, CHANSEY = 25, 16, 19, 1, 92, 129, 113

local function mon(species, extra)
  local m = { species = species or PIKACHU, level = 50, hp = 400, maxHp = 400, moves = { TACKLE }, pp = { 35 },
              attack = 100, defense = 100, spAtk = 100, spDef = 100, speed = 100, personality = 0 }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end

local function wire(st)
  st.turn = 3
  st.rng = function(lo, hi) if lo == 85 or lo == 0 then return hi end return lo end
  local said = {}
  local ad = Adapter.new(st, function() end)
  ad.roll = function(_, lo) return lo end
  local say = ad.say
  ad.say = function(self, text, ...) said[#said + 1] = tostring(text) return say(self, text, ...) end
  Battle._adapter = ad
  return ad, said
end
-- a single battle: state, adapter, mine, the foe, the lines said
local function battle(me, foe, opts)
  opts = opts or {}
  local st = State.new({ wild = opts.wild == true, playerParty = opts.party or { me or mon(), mon(MAGIKARP) },
                         foeMon = foe or mon(CHANSEY), foeParty = opts.foeParty or { foe or mon(CHANSEY), mon(MAGIKARP) } })
  local ad, said = wire(st)
  return st, ad, st.player, st.enemy, said
end
-- a double battle: state, adapter, mine, my partner, the foe's left, the foe's right, the lines said
local function doubles(me, ally, foe, foe2)
  local st = State.new({ wild = false, double = true, playerParty = { me or mon(), ally or mon() },
                         foeParty = { foe or mon(CHANSEY), foe2 or mon(CHANSEY) } })
  local ad, said = wire(st)
  local b = st.battlers
  return st, ad, b[0], b[2], b[1], b[3], said
end
local function use(st, ad, user, target, id)
  return Engine.resolveMove(user, target, num(id), 1, ad, st, {})
end
-- the HP `target` loses to one use of the move
local function hurt(st, ad, user, target, id)
  local before = ad:hp(target)
  use(st, ad, user, target, id)
  return before - ad:hp(target)
end
-- accuracy rolls come up `n` from now on (1-100; a move hits when that is no more than its accuracy)
local function accuracyRolls(st, n)
  local rng = st.rng
  st.rng = function(lo, hi) if lo == 1 and hi == 100 then return n end return rng(lo, hi) end
end
local function heard(said, pattern)
  for _, s in ipairs(said) do if s:gsub("\n", " "):find(pattern) then return true end end
  return false
end
local function field(st) st.__ndxField = st.__ndxField or {} return st.__ndxField end
local function terrain(st, kind) local f = field(st) f.terrain, f.terrainTurns = kind, 5 end
local function side(ad, b) local s = ad:ownSide(b) s.__ndx = s.__ndx or {} return s.__ndx end
local function endTurn(st, ad) Residuals.runTurn(ad) st.turn = st.turn + 1 end
-- a case of its own: an error in it is one failed check
local function case(label, fn)
  local ok, err = pcall(fn)
  if not ok then T.check(false, label .. ": " .. tostring(err)) end
end

-- ================================================================== Z-Moves
case("Guardian of Alola", function()
  local st, ad, me, foe = battle(mon(dex(785)))
  T.eq(hurt(st, ad, me, foe, "GUARDIAN_OF_ALOLA"), 300, "Guardian of Alola takes three quarters of the HP left")
end)
case("Extreme Evoboost", function()
  local st, ad, me, foe = battle(mon(133))
  use(st, ad, me, foe, "EXTREME_EVOBOOST")
  local s = me.stages
  T.check(s.attack == 2 and s.defense == 2 and s.spAtk == 2 and s.spDef == 2 and s.speed == 2,
    "Extreme Evoboost raises five stats two stages")
end)
case("Genesis Supernova", function()
  local st, ad, me, foe = battle()
  use(st, ad, me, foe, "GENESIS_SUPERNOVA")
  T.eq(field(st).terrain, "PSYCHIC", "Genesis Supernova lays Psychic Terrain")
end)
case("Splintered Stormshards", function()
  local st, ad, me, foe = battle()
  terrain(st, "GRASSY")
  use(st, ad, me, foe, "SPLINTERED_STORMSHARDS")
  T.eq(field(st).terrain, nil, "Splintered Stormshards ends the terrain")
end)
case("the Z-Moves that ignore abilities", function()
  for _, id in ipairs({ "LIGHT_THAT_BURNS_THE_SKY", "SEARING_SUNRAZE_SMASH" }) do
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { hp = 900, maxHp = 900 }))
    local plain = hurt(st, ad, me, foe, id)
    local st2, ad2, me2, foe2 = battle(nil, mon(CHANSEY, { hp = 900, maxHp = 900, ability = "MULTISCALE" }))
    T.eq(hurt(st2, ad2, me2, foe2, id), plain, id .. " ignores Multiscale")
  end
end)
case("the Z-Moves that make contact", function()
  for _, id in ipairs({ "CATASTROPIKA", "MALICIOUS_MOONSAULT", "SOUL_STEALING_7_STAR_STRIKE", "PULVERIZING_PANCAKE",
    "SEARING_SUNRAZE_SMASH", "LETS_SNUGGLE_FOREVER" }) do
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { hp = 2000, maxHp = 2000, ability = "ROUGH_SKIN" }))
    if id == "SOUL_STEALING_7_STAR_STRIKE" then foe.type1, foe.type2 = 11, 11 end
    use(st, ad, me, foe, id)
    T.check(ad:hp(me) < 400, id .. " makes contact (Rough Skin)")
  end
end)

-- ================================================================== past a Substitute, or not
case("sound through a Substitute", function()
  for _, id in ipairs({ "BOOMBURST", "DISARMING_VOICE", "CLANGING_SCALES", "OVERDRIVE", "SPARKLING_ARIA", "EERIE_SPELL",
    "TORCH_SONG", "CLANGOROUS_SOULBLAZE", "BUG_BUZZ", "SNARL", "CHATTER", "ECHOED_VOICE", "ROUND", "RELIC_SONG" }) do
    local st, ad, me, foe = battle()
    foe.substituteHP = 100
    local lost = hurt(st, ad, me, foe, id)
    T.check(lost > 0 and foe.substituteHP == 100, id .. " goes through a Substitute")
  end
  local st, ad, me, foe = battle()
  foe.substituteHP = 100
  T.eq(hurt(st, ad, me, foe, 304), 0, "(the cart's own Hyper Voice still doesn't)")
end)
case("the other moves through a Substitute", function()
  for _, id in ipairs({ "HYPERSPACE_HOLE", "HYPERSPACE_FURY", "SPECTRAL_THIEF" }) do
    local st, ad, me, foe = battle(mon(id == "HYPERSPACE_FURY" and slotOf.HOOPA_UNBOUND or PIKACHU), mon(MAGIKARP))
    foe.substituteHP, foe.stages.attack = 100, 2
    local lost = hurt(st, ad, me, foe, id)
    T.check(lost > 0 and foe.substituteHP == 100, id .. " goes through a Substitute")
    if id == "SPECTRAL_THIEF" then T.eq(me.stages.attack, 2, "and Spectral Thief steals through it") end
  end
  for id, stat in pairs({ NOBLE_ROAR = "attack", CONFIDE = "spAtk", PLAY_NICE = "attack" }) do
    local st, ad, me, foe = battle()
    foe.substituteHP = 100
    use(st, ad, me, foe, id)
    T.check(foe.stages[stat] == -1 and foe.substituteHP == 100, id .. " works through a Substitute")
  end
  local st, ad, me, foe = battle()
  foe.substituteHP = 100
  use(st, ad, me, foe, "PARTING_SHOT")
  T.check(foe.stages.attack == -1 and st.player.partyIndex == 2, "Parting Shot works through a Substitute and switches")
  T.eq(foe.substituteHP, 100, "and the Substitute is still there")
end)
case("what a Substitute stops", function()
  local checks = {
    TRICK_OR_TREAT = function(foe) return foe.__ndxType3 == nil end,
    FORESTS_CURSE = function(foe) return foe.__ndxType3 == nil end,
    MAGIC_POWDER = function(foe) return foe.type1 ~= 14 end,
    ELECTRIFY = function(foe) return foe.__ndxElectrified == nil end,
    TOPSY_TURVY = function(foe) return foe.stages.attack == 2 end,
    TAR_SHOT = function(foe) return foe.__ndxTarShot == nil and foe.stages.speed == 0 end,
    STRENGTH_SAP = function(foe) return foe.stages.attack == 2 end,
    VENOM_DRENCH = function(foe) return foe.stages.attack == 2 end,
    PURIFY = function(foe, ad) return ad:status(foe) ~= nil end,
    SOAK = function(foe) return foe.type1 == 0 end,
    HEAL_BLOCK = function(foe) return foe.__ndxHealBlock == nil end,
    GASTRO_ACID = function(foe, ad) return ad:abilityOf(foe) == "GUTS" end,
    WORRY_SEED = function(foe, ad) return ad:abilityOf(foe) == "GUTS" end,
    SIMPLE_BEAM = function(foe, ad) return ad:abilityOf(foe) == "GUTS" end,
    ENTRAINMENT = function(foe, ad) return ad:abilityOf(foe) == "GUTS" end,
    CAPTIVATE = function(foe) return foe.stages.spAtk == 0 end,
    HEAL_PULSE = function(foe, ad) return ad:hp(foe) == 200 end,
    PSYCHO_SHIFT = function(foe, ad) return ad:status(foe) == nil end,
    POWER_SPLIT = function(foe) return foe.__ndxStat == nil end,
    GUARD_SPLIT = function(foe) return foe.__ndxStat == nil end,
  }
  local function with(id, sub)
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = "OVERGROW", attack = 200, defense = 200, gender = "M" }),
      mon(CHANSEY, { ability = "GUTS", hp = 200, gender = "F",
        status = (id == "PURIFY" or id == "VENOM_DRENCH") and "PSN" or nil }))
    foe.stages.attack = 2
    if sub then foe.substituteHP = 100 end
    if id == "PSYCHO_SHIFT" then me.mon.status = "PAR" end
    use(st, ad, me, foe, id)
    return checks[id](foe, ad)
  end
  for id in pairs(checks) do
    T.check(with(id, true), id .. " is stopped by a Substitute")
    if id ~= "CAPTIVATE" then T.check(not with(id, false), "(and works without one: " .. id .. ")") end
  end
  local st, ad, me, foe = battle()
  foe.substituteHP = 100
  side(ad, me).stealthRock = true
  use(st, ad, me, foe, "DEFOG")
  T.check(foe.stages.evasion == 0 and not side(ad, me).stealthRock,
    "Defog clears the hazards but lowers no evasion behind a Substitute")
end)
case("hazards and a Substitute", function()
  local st, ad, me, foe = battle()
  foe.substituteHP = 100
  use(st, ad, me, foe, "STONE_AXE")
  T.check(side(ad, foe).stealthRock, "Stone Axe lays Stealth Rock though a Substitute took the hit")
  foe.substituteHP = 100
  use(st, ad, me, foe, "CEASELESS_EDGE")
  T.eq(Hazards.layers(ad:ownSide(foe)), 1, "Ceaseless Edge its Spikes")
  side(ad, me).stealthRock = true
  foe.substituteHP = 100
  use(st, ad, me, foe, "MORTAL_SPIN")
  T.check(not side(ad, me).stealthRock and ad:status(foe) == nil, "Mortal Spin sweeps, without the poison")
  foe.substituteHP = 300
  use(st, ad, me, foe, "U_TURN")
  T.eq(st.player.partyIndex, 2, "U-turn switches after hitting a Substitute")
end)

-- ================================================================== single moves
case("Thousand Arrows", function()
  local st, ad, me, foe = battle(nil, mon(GASTLY, { ability = "LEVITATE" }))
  T.check(hurt(st, ad, me, foe, "THOUSAND_ARROWS") > 0, "Thousand Arrows hits a Levitate Pokemon")
  T.check(foe.__ndxGrounded, "and brings it down")
  T.check(hurt(st, ad, me, foe, 89) > 0, "(Earthquake reaches it from then on)")
  local st2, ad2, me2, foe2 = battle()
  foe2.semiInvulnerable = "ON_AIR"
  T.check(hurt(st2, ad2, me2, foe2, "THOUSAND_ARROWS") > 0 and foe2.semiInvulnerable == nil,
    "it knocks a Pokemon out of Fly")
  for _, id in ipairs({ "SMACK_DOWN", "HURRICANE" }) do
    local st3, ad3, me3, foe3 = battle()
    foe3.semiInvulnerable = "ON_AIR"
    T.check(hurt(st3, ad3, me3, foe3, id) > 0, id .. " hits a Pokemon using Fly")
  end
  local st4, ad4, me4, foe4 = battle(nil, mon(CHANSEY, { item = item("AIR_BALLOON") }))
  T.eq(hurt(st4, ad4, me4, foe4, 89), 0, "(Earthquake misses an Air Balloon)")
  T.check(hurt(st4, ad4, me4, foe4, "THOUSAND_ARROWS") > 0, "Thousand Arrows hits an Air Balloon's holder")
end)
case("Spectral Thief", function()
  local st, ad, me, foe = battle(nil, mon(MAGIKARP))
  foe.stages.attack, foe.expProtected = 2, true
  use(st, ad, me, foe, "SPECTRAL_THIEF")
  T.check(me.stages.attack == 0 and foe.stages.attack == 2, "Spectral Thief steals nothing from a protected target")
  foe.expProtected = nil
  local st2, ad2, me2, foe2 = battle(nil, mon(CHANSEY))
  foe2.stages.attack = 2
  use(st2, ad2, me2, foe2, "SPECTRAL_THIEF")
  T.check(me2.stages.attack == 0 and foe2.stages.attack == 2, "nor from a Normal type")
end)
case("Spectral Thief's boost", function()
  local st, ad, me, foe = battle(nil, mon(MAGIKARP))
  local plain = hurt(st, ad, me, foe, "SPECTRAL_THIEF")
  local st2, ad2, me2, foe2 = battle(nil, mon(MAGIKARP))
  foe2.stages.attack, foe2.stages.spAtk = 2, 2
  local more = hurt(st2, ad2, me2, foe2, "SPECTRAL_THIEF")
  T.check(more > plain and me2.stages.attack == 2, "the stolen stats count for the hit itself")
end)
case("Chloroblast", function()
  local st, ad, me, foe = battle()
  foe.expProtected = true
  use(st, ad, me, foe, "CHLOROBLAST")
  T.eq(ad:hp(me), 400, "Chloroblast costs nothing when Protect stops it")
  local st2, ad2, me2, foe2 = battle(nil, mon(CHANSEY, { ability = "SAP_SIPPER" }))
  use(st2, ad2, me2, foe2, "CHLOROBLAST")
  T.eq(ad2:hp(me2), 400, "nor into Sap Sipper")
  local st3, ad3, me3, foe3 = battle(nil, mon(CHANSEY, { ability = "DAMP" }))
  T.check(hurt(st3, ad3, me3, foe3, "CHLOROBLAST") > 0 and ad3:hp(me3) == 200, "Damp lets it through, for half the HP")
end)
case("the shields", function()
  local st, ad, me, foe = battle()
  use(st, ad, foe, me, "BURNING_BULWARK")
  use(st, ad, me, foe, GROWL)
  T.eq(foe.stages.attack, -1, "Burning Bulwark lets status moves through")
  local st2, ad2, me2, foe2 = battle()
  local odds = {}
  ad2.roll = function(_, lo, hi) if lo == 0 then odds[#odds + 1] = hi end return lo end
  for _ = 1, 4 do
    me2.expProtected = nil
    use(st2, ad2, me2, foe2, "SPIKY_SHIELD")
    st2.turn = st2.turn + 1
  end
  T.eq(table.concat(odds, " "), "2 8 26", "a shield in a row works one time in 3, then 9, then 27")
end)
case("Stuff Cheeks", function()
  local st, ad, me, foe = battle(mon(CHANSEY, { item = 139, hp = 100 }))
  use(st, ad, me, foe, "STUFF_CHEEKS")
  T.check(ad:hp(me) == 110 and me.stages.defense == 2, "Stuff Cheeks: the Oran Berry heals as well")
end)
case("Syrup Bomb", function()
  local st, ad, me, foe = battle()
  use(st, ad, me, foe, "SYRUP_BOMB")
  T.eq(foe.stages.speed, 0, "Syrup Bomb lowers nothing at the hit")
  local seen = {}
  for i = 1, 4 do endTurn(st, ad) seen[i] = foe.stages.speed end
  T.eq(table.concat(seen, " "), "-1 -2 -3 -3", "then Speed at the end of three turns")
end)
case("Electro Shot", function()
  local function shot(before)
    local st, ad, me, foe = battle(mon(PIKACHU, { moves = { num("ELECTRO_SHOT") }, pp = { 10 } }), mon(CHANSEY, { hp = 900, maxHp = 900 }))
    if before then before(st, me) end
    use(st, ad, me, foe, "ELECTRO_SHOT")
    return st, ad, me, foe
  end
  local st, ad, me, foe = shot()
  T.check(me.stages.spAtk == 1 and ad:hp(foe) == 900, "Electro Shot raises Sp. Atk while it charges")
  st.turn = st.turn + 1
  local lost = hurt(st, ad, me, foe, "ELECTRO_SHOT")
  T.eq(me.stages.spAtk, 1, "once")
  local st2, ad2, me2, foe2 = shot(function(s) s.weather = "RAIN" end)
  T.check(900 - ad2:hp(foe2) == lost and me2.stages.spAtk == 1, "in rain the raise counts for the hit too")
end)
case("Tidy Up", function()
  local st, ad, me, foe = battle()
  side(ad, me).stealthRock, side(ad, foe).stickyWeb = true, true
  Hazards.set(ad:ownSide(me), 2)
  me.substituteHP, foe.substituteHP = 50, 50
  use(st, ad, me, foe, "TIDY_UP")
  T.check(not side(ad, me).stealthRock and not side(ad, foe).stickyWeb and Hazards.layers(ad:ownSide(me)) == 0,
    "Tidy Up clears the hazards of both sides")
  T.check(me.substituteHP == 0 and foe.substituteHP == 0, "and every Substitute")
  T.check(me.stages.attack == 1 and me.stages.speed == 1, "and raises Attack and Speed")
end)
case("power by the field", function()
  local st, ad, me, foe = battle()
  local plain = hurt(st, ad, me, foe, "PSYBLADE")
  terrain(st, "ELECTRIC")
  local more = hurt(st, ad, me, foe, "PSYBLADE")
  T.check(math.abs(more / plain - 1.5) < 0.05, "Psyblade is 1.5x on Electric Terrain")
  field(st).terrain = nil
  plain = hurt(st, ad, me, foe, "GRAV_APPLE")
  field(st).gravity = 5
  foe.hp = 400
  more = hurt(st, ad, me, foe, "GRAV_APPLE")
  T.check(math.abs(more / plain - 1.5) < 0.05, "Grav Apple is 1.5x under Gravity")
end)
case("Shell Side Arm", function()
  local function arm(atk, spa)
    local st, ad, me, foe = battle(mon(PIKACHU, { attack = atk, spAtk = spa }), mon(CHANSEY, { ability = "ROUGH_SKIN" }))
    return hurt(st, ad, me, foe, "SHELL_SIDE_ARM"), 400 - ad:hp(me)
  end
  local a, touchA = arm(200, 60)
  local s, touchS = arm(60, 200)
  T.check(a == s and a > 0, "Shell Side Arm hits by the better of Attack and Sp. Atk (" .. a .. ", " .. s .. ")")
  T.check(touchA > 0 and touchS == 0, "and makes contact when it is Attack")
end)
case("the moves of one Pokemon", function()
  for id, n in pairs({ DARK_VOID = 491, AURA_WHEEL = 877 }) do
    local st, ad, me, foe = battle()
    use(st, ad, me, foe, id)
    T.check(ad:hp(foe) == 400 and ad:status(foe) == nil, id .. " fails for anyone else")
    local st2, ad2, me2, foe2 = battle(mon(dex(n)))
    use(st2, ad2, me2, foe2, id)
    T.check(ad2:hp(foe2) < 400 or ad2:status(foe2) ~= nil, id .. " works for its own Pokemon")
  end
end)
case("Terastallized moves", function()
  local st, ad, me, foe = battle(nil, mon(GASTLY))
  me.__ndxTera = "STELLAR"
  T.check(hurt(st, ad, me, foe, "TERA_BLAST") > 0, "Stellar Tera Blast hits a Ghost")
  local st2, ad2, me2, foe2 = battle(mon(slotOf.TERAPAGOS_STELLAR), mon(GASTLY))
  T.check(hurt(st2, ad2, me2, foe2, "TERA_STARSTORM") > 0, "Tera Starstorm from the Stellar Form hits a Ghost")
  local st3, ad3, me3, foe3 = battle(nil, mon(GASTLY))
  T.eq(hurt(st3, ad3, me3, foe3, "TERA_STARSTORM"), 0, "from anyone else it is a Normal move")
  local function storm(atk, spa)
    local s, a, u, t = battle(mon(slotOf.TERAPAGOS_STELLAR, { attack = atk, spAtk = spa }), mon(74))
    return hurt(s, a, u, t, "TERA_STARSTORM")
  end
  T.eq(storm(200, 60), storm(60, 200), "it uses the better of Attack and Sp. Atk, and Rock resists neither")
  local s6, a6, m6, f6 = battle(mon(slotOf.TERAPAGOS_STELLAR, { attack = 60, spAtk = 200 }), mon(74))
  m6.__ndxTera = "STELLAR"
  T.eq(hurt(s6, a6, m6, f6, "TERA_STARSTORM"), storm(60, 200), "Terastallized or not, it has Stellar's 1.2")
  local s4, a4, m4, _, f4, g4 = doubles(mon(slotOf.TERAPAGOS_STELLAR))
  use(s4, a4, m4, f4, "TERA_STARSTORM")
  T.check(a4:hp(f4) < 400 and a4:hp(g4) < 400, "and hits both foes")
  local s5, a5, m5, _, f5, g5 = doubles()
  use(s5, a5, m5, f5, "TERA_STARSTORM")
  T.check(a5:hp(f5) < 400 and a5:hp(g5) == 400, "one foe from anyone else")
end)
case("binding moves", function()
  for _, id in ipairs({ "INFESTATION", "SNAP_TRAP", "THUNDER_CAGE", "MAGMA_STORM" }) do
    local function turns(high)
      local st, ad, me, foe = battle(nil, mon(CHANSEY, { hp = 2000, maxHp = 2000 }))
      if high then ad.roll = function(_, lo, hi) return lo == 5 and hi or lo end end
      use(st, ad, me, foe, id)
      local n = 0
      while (foe.expTrapTurns or 0) > 0 and n < 10 do
        local hp = ad:hp(foe)
        endTurn(st, ad)
        if ad:hp(foe) < hp then n = n + 1 end
      end
      return n
    end
    T.eq(turns(false) .. " " .. turns(true), "4 5", id .. " binds for 4 or 5 turns")
  end
end)
case("Shield Dust and the Covert Cloak", function()
  local checks = {
    SALT_CURE = function(foe) return not foe.__ndxSaltCure end,
    THROAT_CHOP = function(foe) return not foe.__ndxThroatChop end,
    ANCHOR_SHOT = function(foe) return not foe.expTrapped end,
    SPIRIT_SHACKLE = function(foe) return not foe.expTrapped end,
    EERIE_SPELL = function(foe) return foe.mon.pp[1] == 35 end,
    MORTAL_SPIN = function(foe, ad) return ad:status(foe) == nil end,
    SYRUP_BOMB = function(foe) return not foe.__ndxSyrup end,
  }
  for id, spared in pairs(checks) do
    for _, how in ipairs({ { ability = "SHIELD_DUST" }, { item = item("COVERT_CLOAK") }, {} }) do
      local st, ad, me, foe = battle(nil, mon(MAGIKARP, how))
      foe.lastMoveId = TACKLE
      foe.__ndxLastMove = TACKLE
      use(st, ad, me, foe, id)
      local name = how.ability or (how.item and "Covert Cloak")
      if name then T.check(spared(foe, ad), id .. ": no added effect on " .. name)
      else T.check(not spared(foe, ad), "(and one on anyone else: " .. id .. ")") end
    end
  end
end)
case("the user's own change, in a double battle", function()
  local st, ad, me, _, foe = doubles()
  use(st, ad, me, foe, "CLANGING_SCALES")
  T.eq(me.stages.defense, -1, "Clanging Scales lowers Defense once")
  use(st, ad, me, foe, "MAKE_IT_RAIN")
  T.eq(me.stages.spAtk, -1, "Make It Rain Sp. Atk once")
  local st2, ad2, me2, _, foe2 = doubles()
  use(st2, ad2, me2, foe2, "DIAMOND_STORM")
  T.eq(me2.stages.defense, 2, "Diamond Storm raises Defense once")
  use(st2, ad2, me2, foe2, "CLANGOROUS_SOULBLAZE")
  T.eq(me2.stages.attack, 1, "Clangorous Soulblaze every stat once")
end)
case("Revival Blessing", function()
  local party = { mon(), mon(MAGIKARP, { hp = 0 }), mon(CHANSEY, { hp = 0 }) }
  local st, ad, me, foe = battle(nil, nil, { party = party })
  local offered
  st.batonPassChooser = function(_, list) offered = table.concat(list, " ") return 3 end
  use(st, ad, me, foe, "REVIVAL_BLESSING")
  T.check(offered == "2 3" and party[3].hp == 200 and party[2].hp == 0, "Revival Blessing brings back the Pokemon chosen")
  st.__ndxRevive = true
  party[3].hp = 0
  T.check(Commands.switchError(st, 3, true) == nil and Commands.switchError(st, 1, true) ~= nil,
    "the party menu takes a fainted Pokemon and no other")
  st.__ndxRevive = nil
  -- (Ruby's and Sapphire's text for it isn't in the test's cache: an error is a refusal too)
  local ok, why = pcall(Commands.switchError, st, 3, true)
  T.check(not ok or why ~= nil, "(and never at any other time)")
  -- the player's turn: the choice is asked for
  local st2, ad2, me2, foe2 = battle(nil, nil, { party = { mon(), mon(MAGIKARP, { hp = 0 }), mon(CHANSEY, { hp = 0 }) } })
  st2.interactiveChoices = true
  local out = use(st2, ad2, me2, foe2, "REVIVAL_BLESSING")
  local asked = out.pendingChoice and table.concat(out.pendingChoice.candidates, " ")
  Engine.resumeChoice(st2, ad2, 3)
  T.check(asked == "2 3" and st2.playerParty[3].hp == 200 and not st2.__ndxRevive, "the player is asked")
end)
case("healing others", function()
  local st, ad, me, foe = battle(nil, mon(CHANSEY, { hp = 30, maxHp = 300 }))
  terrain(st, "GRASSY")
  use(st, ad, me, foe, "FLORAL_HEALING")
  T.eq(ad:hp(foe), 230, "Floral Healing gives back two thirds on Grassy Terrain")
  local st2, ad2, me2, foe2 = battle(mon(PIKACHU, { ability = "MEGA_LAUNCHER" }), mon(CHANSEY, { hp = 30 }))
  use(st2, ad2, me2, foe2, "HEAL_PULSE")
  T.eq(ad2:hp(foe2), 330, "Mega Launcher: Heal Pulse gives back three quarters")
  local st3, ad3, me3, foe3 = battle(nil, mon(CHANSEY, { hp = 30 }))
  foe3.expProtected = true
  use(st3, ad3, me3, foe3, "HEAL_PULSE")
  T.eq(ad3:hp(foe3), 30, "Protect stops Heal Pulse")
end)
case("Aurora Veil", function()
  for _, id in ipairs({ "PSYCHIC_FANGS", "RAGING_BULL", 280 }) do
    local st, ad, me, foe = battle(nil, mon(MAGIKARP, { hp = 900, maxHp = 900 }))
    local plain = hurt(st, ad, me, foe, id)
    side(ad, foe).auroraVeil = 5
    T.eq(hurt(st, ad, me, foe, id), plain, tostring(id) .. " breaks Aurora Veil before it hits")
    T.eq(side(ad, foe).auroraVeil, nil, "and it is gone")
  end
end)
case("thawing", function()
  for _, id in ipairs({ "SCALD", "STEAM_ERUPTION", "MATCHA_GOTCHA", "HYDRO_STEAM" }) do
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { status = "FRZ" }))
    use(st, ad, me, foe, id)
    T.check(ad:status(foe) ~= "FRZ", id .. " thaws its target")
  end
  local st, ad, me, foe = battle(mon(PIKACHU, { status = "FRZ" }))
  T.check(hurt(st, ad, me, foe, "HYDRO_STEAM") > 0 and ad:status(me) == nil, "Hydro Steam thaws its user")
end)
case("Powder", function()
  local st, ad, me, foe = battle()
  use(st, ad, foe, me, "POWDER")
  use(st, ad, me, foe, 261)
  T.check(ad:hp(me) == 300 and ad:status(foe) == nil, "Powder blows up Will-O-Wisp too")
end)
case("Dire Claw", function()
  local Rules = require("src.core.game3.battle.rules")
  local st, ad, me, foe = battle()
  local function stage(id) return Rules.crit.stage(me, Moves.get(num(id))) end
  T.eq(stage("DIRE_CLAW"), stage(TACKLE), "Dire Claw has the usual critical-hit rate")
  T.check(stage("SNIPE_SHOT") > stage(TACKLE), "(Snipe Shot a high one)")
  local function claw(ability)
    local s, a, u, t = battle(mon(PIKACHU, { ability = ability }))
    a.roll = function(_, lo, hi) return hi == 100 and 80 or lo end
    use(s, a, u, t, "DIRE_CLAW")
    return a:status(t)
  end
  T.check(claw(nil) == nil and claw("SERENE_GRACE") ~= nil, "and Serene Grace doubles its 50%")
end)
case("Tar Shot", function()
  local st, ad, me, foe = battle()
  use(st, ad, me, foe, "TAR_SHOT")
  use(st, ad, me, foe, "TAR_SHOT")
  T.eq(foe.stages.speed, -2, "Tar Shot used again still lowers Speed")
end)
case("Minimize", function()
  for _, id in ipairs({ "FLYING_PRESS", "DRAGON_RUSH", "HEAVY_SLAM", "HEAT_CRASH", "MALICIOUS_MOONSAULT" }) do
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { hp = 3000, maxHp = 3000 }))
    local plain = hurt(st, ad, me, foe, id)
    accuracyRolls(st, 100)
    foe.stages.evasion = 6
    T.eq(hurt(st, ad, me, foe, id), id == "MALICIOUS_MOONSAULT" and plain or 0, "(" .. id .. " at accuracy roll 100)")
    foe.minimized = true
    local twice = hurt(st, ad, me, foe, id)
    T.check(plain > 0 and math.abs(twice / plain - 2) < 0.05, id .. " never misses a Minimized target and does double")
  end
end)
case("Incinerate", function()
  for _, id in ipairs({ "FIRE_GEM", "OCCA_BERRY" }) do
    if held[id] then
      local st, ad, me, foe = battle(nil, mon(CHANSEY, { item = item(id) }))
      use(st, ad, me, foe, "INCINERATE")
      T.eq(tonumber(foe.item) or 0, 0, "Incinerate burns up " .. id)
    end
  end
end)
case("Rototiller", function()
  local st, ad, me, ally = doubles(mon(BULBASAUR), mon(187))
  use(st, ad, me, me, "ROTOTILLER")
  T.check(me.stages.attack == 1 and ally.stages.attack == 0, "Rototiller only helps Grass types on the ground")
end)
case("Power Herb", function()
  for _, id in ipairs({ "PHANTOM_FORCE", "SHADOW_FORCE" }) do
    local st, ad, me, foe = battle(mon(PIKACHU, { item = item("POWER_HERB") }), mon(MAGIKARP))
    foe.expProtected = true
    T.check(hurt(st, ad, me, foe, id) > 0 and (tonumber(me.item) or 0) == 0, id .. " strikes at once with a Power Herb")
  end
  local st, ad, me, foe = battle(mon(PIKACHU, { item = item("POWER_HERB") }))
  use(st, ad, me, foe, "GEOMANCY")
  T.check(me.stages.spAtk == 2 and (tonumber(me.item) or 0) == 0, "Geomancy works at once with a Power Herb")
end)
case("Octolock", function()
  local st, ad, me, foe = battle(nil, mon(GASTLY))
  use(st, ad, me, foe, "OCTOLOCK")
  T.check(not foe.expTrapped and not foe.__ndxOctolock, "Octolock fails on a Ghost")
end)
case("Strength Sap", function()
  local st, ad, me, foe = battle(mon(PIKACHU, { hp = 200 }), mon(CHANSEY, { ability = "LIQUID_OOZE" }))
  use(st, ad, me, foe, "STRENGTH_SAP")
  T.check(ad:hp(me) == 100 and foe.stages.attack == -1, "Strength Sap hurts its user on Liquid Ooze")
end)
case("moves that can't be chosen", function()
  for _, id in ipairs({ "GIGATON_HAMMER", "BLOOD_MOON" }) do
    local st, ad, me, foe = battle(mon(PIKACHU, { moves = { num(id), TACKLE }, pp = { 5, 35 } }), mon(CHANSEY, { hp = 2000, maxHp = 2000 }))
    T.eq(Commands.selectionError(st, 1, 0), nil, id .. " can be chosen")
    use(st, ad, me, foe, id)
    T.check(Commands.selectionError(st, 1, 0) ~= nil and Engine.moveLimitations(me, ad)[1], "not straight after itself")
    use(st, ad, me, foe, TACKLE)
    T.eq(Commands.selectionError(st, 1, 0), nil, "and again after another move")
  end
  local st, ad, me = battle(mon(PIKACHU, { moves = { 19, num("FLYING_PRESS") }, pp = { 15, 10 } }))
  field(st).gravity = 5
  T.check(Commands.selectionError(st, 1, 0) and Commands.selectionError(st, 2, 0), "Gravity: Fly and Flying Press can't be chosen")
end)

-- ================================================================== guards and priority
case("Quick Guard and Psychic Terrain", function()
  local function guarded(ability, id, setup)
    local st, ad, me, foe = battle(mon(PIDGEY, { ability = ability }), mon(CHANSEY))
    setup(st, side(ad, foe))
    use(st, ad, me, foe, id)
    return ad:hp(foe) == 400 and foe.stages.attack == 0 and ad:status(foe) == nil
  end
  local function quick(st, d) d.quickGuard = st.turn end
  local function psychic(st) terrain(st, "PSYCHIC") end
  T.check(guarded(nil, "BABY_DOLL_EYES", quick), "Quick Guard stops Baby-Doll Eyes")
  T.check(guarded("PRANKSTER", GROWL, quick), "a Prankster's Growl")
  T.check(guarded("GALE_WINGS", 17, quick), "a Gale Wings Wing Attack")
  T.check(guarded("TRIAGE", "DRAINING_KISS", quick), "a Triage Draining Kiss")
  T.check(not guarded(nil, GROWL, quick) and not guarded(nil, TACKLE, quick), "and nothing of ordinary speed")
  T.check(guarded("GALE_WINGS", 17, psychic), "Psychic Terrain stops a Gale Wings Wing Attack")
  T.check(guarded("TRIAGE", "DRAINING_KISS", psychic), "and a Triage Draining Kiss")
  local function wide(st, d) d.wideGuard = st.turn end
  T.check(guarded(nil, GROWL, wide), "Wide Guard stops Growl")
end)
case("the side guards, used last", function()
  for _, id in ipairs({ "WIDE_GUARD", "QUICK_GUARD" }) do
    local st, ad, me, foe = battle()
    me.expTurnOrder = 2
    use(st, ad, me, foe, id)
    local d = side(ad, me)
    T.check(not d.wideGuard and not d.quickGuard, id .. " fails for the last to move")
    me.expTurnOrder = 1
    use(st, ad, me, foe, id)
    T.check(d.wideGuard or d.quickGuard, "and works before that")
    use(st, ad, foe, me, "FEINT")
    T.check(not d.wideGuard and not d.quickGuard, "Feint lifts it")
  end
end)

-- ================================================================== double battles
case("Follow Me and Rage Powder", function()
  local st, ad, me, _, foe, foe2 = doubles()
  use(st, ad, foe2, foe2, 266)
  use(st, ad, me, foe, "SNIPE_SHOT")
  T.check(ad:hp(foe) < 400 and ad:hp(foe2) == 400, "Snipe Shot passes Follow Me by")
  local st2, ad2, me2, ally2, foe3, foe4 = doubles(mon(BULBASAUR), mon(PIKACHU))
  use(st2, ad2, foe4, foe4, "RAGE_POWDER")
  use(st2, ad2, me2, foe3, TACKLE)
  T.check(ad2:hp(foe3) < 400 and ad2:hp(foe4) == 400, "Rage Powder draws no Grass type")
  use(st2, ad2, ally2, foe3, TACKLE)
  T.check(ad2:hp(foe4) < 400, "and anyone else")
end)
case("Dragon Darts", function()
  local st, ad, me, _, foe, foe2 = doubles()
  use(st, ad, me, foe, "DRAGON_DARTS")
  local a, b = 400 - ad:hp(foe), 400 - ad:hp(foe2)
  T.check(a > 0 and a == b, "Dragon Darts hits each foe once (" .. a .. ", " .. b .. ")")
  local st2, ad2, me2, _, foe3, foe4 = doubles()
  foe3.expProtected = true
  use(st2, ad2, me2, foe3, "DRAGON_DARTS")
  T.check(ad2:hp(foe3) == 400 and math.abs((400 - ad2:hp(foe4)) - 2 * a) <= 2, "both at the other when one is protected")
  local st3, ad3, me3, foe5 = battle()
  T.check(math.abs(hurt(st3, ad3, me3, foe5, "DRAGON_DARTS") - 2 * a) <= 2, "and twice in a single battle")
end)
case("Order Up", function()
  local st, ad, me, ally, foe = doubles(mon(dex(978), { ability = "COMMANDER" }), mon(dex(977)))
  Ab.switchIn(ad, me)
  local before = ally.stages.attack
  use(st, ad, ally, foe, "ORDER_UP")
  T.eq(ally.stages.attack - before, 1, "Order Up raises Attack with a Curly Tatsugiri in the mouth")
  T.eq((Engine.canSwitch(st, ad, ally)), false, "and Dondozo can't be switched out")
end)
case("Flame Burst and Round", function()
  local st, ad, me, ally, foe, foe2 = doubles()
  use(st, ad, me, foe, "FLAME_BURST")
  T.eq(400 - ad:hp(foe2), 25, "Flame Burst costs the other foe a sixteenth")
  local st2, ad2, me2, ally2, foe3 = doubles(nil, nil, mon(CHANSEY, { hp = 2000, maxHp = 2000 }))
  local first = hurt(st2, ad2, me2, foe3, "ROUND")
  local second = hurt(st2, ad2, ally2, foe3, "ROUND")
  T.check(math.abs(second / first - 2) < 0.1, "a second Round straight after does double")
end)

-- ================================================================== abilities
local MURKROW = 198
case("Prankster", function()
  for _, id in ipairs({ THUNDER_WAVE, GROWL, TOXIC, 73, "TAR_SHOT", "NOBLE_ROAR" }) do
    local function works(ability)
      local st, ad, me, foe = battle(mon(PIKACHU, { ability = ability }), mon(MURKROW))
      use(st, ad, me, foe, id)
      return ad:status(foe) ~= nil or foe.stages.attack < 0 or foe.stages.speed < 0 or foe.expSeeded ~= nil
    end
    T.check(works(nil) and not works("PRANKSTER"), "a Prankster's status move fails on a Dark type: " .. tostring(id))
  end
end)
case("Infiltrator", function()
  local function infiltrate(ability)
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = ability }))
    foe.substituteHP = 100
    use(st, ad, me, foe, THUNDER_WAVE)
    local sub = ad:status(foe)
    local st2, ad2, me2, foe2 = battle(mon(PIKACHU, { ability = ability }))
    ad2:ownSide(foe2).expSafeguardTurns, ad2:ownSide(foe2).expMistTurns = 5, 5
    use(st2, ad2, me2, foe2, THUNDER_WAVE)
    use(st2, ad2, me2, foe2, GROWL)
    return sub ~= nil, ad2:status(foe2) ~= nil, foe2.stages.attack == -1, ad2:ownSide(foe2).expSafeguardTurns
  end
  local sub, safe, mist, left = infiltrate("INFILTRATOR")
  T.check(sub, "Infiltrator: Thunder Wave goes through a Substitute")
  T.check(safe and left == 5, "through Safeguard, which stays up")
  T.check(mist, "and Growl through Mist")
  sub, safe, mist = infiltrate(nil)
  T.check(not sub and not safe and not mist, "(nobody else's)")
end)
-- two hits that make contact: Double Kick
local DOUBLE_KICK = 24
case("every hit of a multi-hit move", function()
  local function kicked(ability)
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { hp = 2000, maxHp = 2000, ability = ability }))
    use(st, ad, me, foe, DOUBLE_KICK)
    return me, foe, ad
  end
  local me, foe, ad = kicked("STAMINA")
  T.eq(foe.stages.defense, 2, "Stamina: once a hit")
  me, foe = kicked("WEAK_ARMOR")
  T.check(foe.stages.defense == -2 and foe.stages.speed == 4, "Weak Armor too")
  for _, k in ipairs({ "GOOEY", "TANGLING_HAIR", "COTTON_DOWN" }) do
    me = kicked(k)
    T.eq(me.stages.speed, -2, k .. " too")
  end
  me, foe, ad = kicked("TOXIC_DEBRIS")
  T.eq(side(ad, me).toxicSpikes, 2, "Toxic Debris too")
  me, foe, ad = kicked("IRON_BARBS")
  T.eq(ad:hp(me), 300, "Iron Barbs too")
  local st, a, u, t = battle(nil, mon(CHANSEY, { hp = 2000, maxHp = 2000, ability = "WATER_COMPACTION" }))
  use(st, a, u, t, "SURGING_STRIKES")
  T.eq(t.stages.defense, 6, "Water Compaction on each of Surging Strikes")
  local st2, a2, u2, t2 = battle(mon(PIKACHU, { ability = "PARENTAL_BOND" }), mon(CHANSEY, { ability = "JUSTIFIED" }))
  use(st2, a2, u2, t2, 44)
  T.eq(t2.stages.attack, 2, "Justified on both bites of Parental Bond")
end)
case("the last hit's abilities", function()
  local function felled(ability, id)
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = "STATIC" }), mon(CHANSEY, { hp = 1, ability = ability }))
    use(st, ad, me, foe, id or TACKLE)
    T.eq(ad:hp(foe), 0, "(" .. ability .. "'s holder is down)")
    return st, ad, me, foe
  end
  for _, k in ipairs({ "GOOEY", "TANGLING_HAIR", "COTTON_DOWN" }) do
    local _, _, me = felled(k)
    T.eq(me.stages.speed, -1, k .. " works though the hit knocked its holder out")
  end
  local st = felled("SAND_SPIT")
  T.check(tostring(st.weather):find("SAND") ~= nil, "Sand Spit too")
  st = felled("SEED_SOWER")
  T.eq(field(st).terrain, "GRASSY", "Seed Sower too")
  local _, ad, me = felled("TOXIC_DEBRIS")
  T.eq(side(ad, me).toxicSpikes, 1, "Toxic Debris too")
  for _, k in ipairs({ "LINGERING_AROMA", "WANDERING_SPIRIT", "MUMMY" }) do
    _, ad, me = felled(k)
    T.eq(ad:abilityOf(me), k, k .. " too")
  end
  _, ad, me = felled("CURSED_BODY")
  T.eq(me.expDisabledMove, TACKLE, "Cursed Body too")
end)
case("Comatose", function()
  local function asleep(id, foe)
    local st, ad, me, t = battle(mon(PIKACHU, { ability = "COMATOSE", moves = { 214, TACKLE }, pp = { 10, 35 } }), foe)
    use(st, ad, me, t, id)
    return 400 - ad:hp(t)
  end
  T.check(asleep(214) > 0, "Comatose: Sleep Talk works")
  T.check(asleep(173) > 0, "Snore too")
  for _, id in ipairs({ "HEX", "INFERNAL_PARADE" }) do
    local function onto(ability)
      local st, ad, me, foe = battle(nil, mon(MAGIKARP, { ability = ability }))
      return hurt(st, ad, me, foe, id)
    end
    T.check(math.abs(onto("COMATOSE") / onto(nil) - 2) < 0.1, id .. " does double to a Comatose Pokemon")
  end
  local st, ad, me, foe = battle(nil, mon(MAGIKARP, { ability = "COMATOSE" }))
  T.check(hurt(st, ad, me, foe, 138) > 0, "and Dream Eater works on it")
end)
case("items that stay with their holder", function()
  local stones = {}
  for _, r in ipairs(dofile(ROOT .. "/data/gimmicks.lua").items) do stones[r.id] = r.index end
  local zcrystal
  for _, r in ipairs(dofile(ROOT .. "/data/gimmicks.lua").items) do if r.kind == "zCrystal" then zcrystal = r.index break end end
  local function taken(ability, target)
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = ability }), target)
    if ability == "MAGICIAN" then use(st, ad, me, foe, TACKLE) else use(st, ad, foe, me, TACKLE) end
    return (tonumber(me.item) or 0) ~= 0
  end
  for _, k in ipairs({ "MAGICIAN", "PICKPOCKET" }) do
    T.check(taken(k, mon(CHANSEY, { item = 139 })), k .. " takes an Oran Berry")
    T.check(not taken(k, mon(CHANSEY, { item = 139, ability = "STICKY_HOLD" })), "not past Sticky Hold")
    T.check(not taken(k, mon(CHANSEY, { item = 121 })), "not Mail")
    T.check(not taken(k, mon(3, { item = stones.VENUSAURITE })), "not a Mega Stone from its Pokemon")
    T.check(taken(k, mon(CHANSEY, { item = stones.VENUSAURITE })), "(from anyone else it does)")
    T.check(not taken(k, mon(CHANSEY, { item = zcrystal })), "not a Z-Crystal")
    if held.GRISEOUS_ORB then
      T.check(not taken(k, mon(dex(487), { item = held.GRISEOUS_ORB })), "not Giratina's Griseous Orb")
    end
    if held.FLAME_PLATE then
      T.check(not taken(k, mon(dex(493), { item = held.FLAME_PLATE })), "not Arceus's Plate")
    end
  end
end)
case("Protosynthesis and Quark Drive", function()
  local function bolt(ability, setup)
    local st, ad, me, foe = battle(mon(PIKACHU, { attack = 110, ability = ability }), mon(CHANSEY, { hp = 2000, maxHp = 2000 }))
    me.stages.spAtk = 4
    setup(st)
    return hurt(st, ad, me, foe, THUNDERBOLT)
  end
  local function sun(st) st.weather = "SUN" end
  T.check(math.abs(bolt("PROTOSYNTHESIS", sun) / bolt(nil, sun) - 1.3) < 0.05, "Protosynthesis picks the best stat with its stages")
  local function electric(st) terrain(st, "ELECTRIC") end
  T.check(math.abs(bolt("QUARK_DRIVE", electric) / bolt(nil, electric) - 1.3) < 0.05, "Quark Drive too")
end)
case("Poison Puppeteer", function()
  local st, ad, me, foe = battle(mon(PIKACHU, { ability = "POISON_PUPPETEER" }))
  use(st, ad, me, foe, TOXIC)
  T.check(ad:status(foe) == "TOX" and (foe.confusionTurns or 0) > 0, "Poison Puppeteer: Toxic confuses as well")
end)
case("Sheer Force", function()
  -- what each leaves behind without Sheer Force (nil: a raise it keeps)
  local checks = {
    SALT_CURE = function(foe) return foe.__ndxSaltCure end,
    THROAT_CHOP = function(foe) return foe.__ndxThroatChop end,
    ANCHOR_SHOT = function(foe) return foe.expTrapped end,
    SPIRIT_SHACKLE = function(foe) return foe.expTrapped end,
    EERIE_SPELL = function(foe) return foe.mon.pp[1] < 35 end,
    MORTAL_SPIN = function(foe, ad) return ad:status(foe) end,
    DIRE_CLAW = function(foe, ad) return ad:status(foe) end,
    SPARKLING_ARIA = function(foe, ad) return ad:status(foe) ~= "BRN" end,
    STONE_AXE = function(foe, ad) return side(ad, foe).stealthRock end,
    CEASELESS_EDGE = function(foe, ad) return Hazards.layers(ad:ownSide(foe)) > 0 end,
    GENESIS_SUPERNOVA = function(_, ad) return field(ad._st).terrain end,
    SYRUP_BOMB = function(foe) return foe.__ndxSyrup end,
    ORDER_UP = false, ELECTRO_SHOT = false, [252] = function(foe) return foe.expFlinched or foe.flinched end,
    [290] = function(foe, ad) return ad:status(foe) end,
  }
  for id, effect in pairs(checks) do
    local function go(ability)
      local st, ad, me, foe = battle(mon(PIKACHU, { ability = ability }),
        mon(MAGIKARP, { hp = 3000, maxHp = 3000, status = id == "SPARKLING_ARIA" and "BRN" or nil }))
      foe.lastMoveId, foe.__ndxLastMove = TACKLE, TACKLE
      if id == "ELECTRO_SHOT" then st.weather = "RAIN" end
      local lost = hurt(st, ad, me, foe, id)
      return lost, effect and effect(foe, ad) and true or false
    end
    local plain, left = go(nil)
    local more, still = go("SHEER_FORCE")
    T.check(math.abs(more / plain - 1.3) < 0.06, "Sheer Force: " .. tostring(id) .. " hits 1.3x (" .. plain .. ", " .. more .. ")")
    if effect and id ~= 252 then T.check(left and not still, "and its effect is gone: " .. tostring(id)) end
  end
end)
case("Electromorphosis and Wind Power", function()
  local function bolts(ability, id, wait)
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = ability }), mon(CHANSEY, { hp = 3000, maxHp = 3000 }))
    if id then use(st, ad, foe, me, id) end
    for _ = 1, wait or 0 do endTurn(st, ad) end
    return hurt(st, ad, me, foe, THUNDERBOLT), hurt(st, ad, me, foe, THUNDERBOLT)
  end
  local plain = bolts(nil)
  local a, b = bolts("ELECTROMORPHOSIS", TACKLE, 4)
  T.check(math.abs(a / plain - 2) < 0.1 and b == plain, "Electromorphosis: the charge waits for the next Electric move, and goes with it")
  a, b = bolts("WIND_POWER", "TAILWIND", 0)
  local st, ad, me = battle(mon(PIKACHU, { ability = "WIND_POWER" }))
  use(st, ad, me, me, "TAILWIND")
  for _ = 1, 3 do endTurn(st, ad) end
  T.check((me.expCharged or 0) > 0, "Wind Power keeps Tailwind's charge too")
end)
case("Reckless and Triage", function()
  for _, id in ipairs({ "AXE_KICK", "LIGHT_OF_RUIN" }) do
    local function kick(ability)
      local st, ad, me, foe = battle(mon(PIKACHU, { ability = ability }), mon(CHANSEY, { hp = 3000, maxHp = 3000 }))
      return hurt(st, ad, me, foe, id)
    end
    T.check(math.abs(kick("RECKLESS") / kick(nil) - 1.2) < 0.05, "Reckless: 1.2x for " .. id)
  end
  local RA = Ab.__ndxMoreHub.C.RA
  local _, ad, me = battle(mon(PIKACHU, { ability = "TRIAGE" }))
  T.eq(RA.priorityOf(ad, me, Moves.get(num("REVIVAL_BLESSING"))), 3, "Triage speeds up Revival Blessing")
end)
local function traced(k)
  local _, ad, me = battle(mon(PIKACHU, { ability = "TRACE" }), mon(CHANSEY, { ability = k }))
  Ab.switchIn(ad, me)
  Ab.runTrace(ad)
  return ad:abilityOf(me)
end
case("abilities that can't be passed on", function()
  for _, k in ipairs({ "POISON_PUPPETEER", "TERAFORM_ZERO", "BATTLE_BOND", "RECEIVER", "POWER_OF_ALCHEMY", "FLOWER_GIFT", "ZEN_MODE" }) do
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = "STATIC" }), mon(CHANSEY, { ability = k }))
    use(st, ad, me, foe, 272)
    T.eq(ad:abilityOf(me), "STATIC", "Role Play doesn't copy " .. k)
    T.eq(traced(k), "TRACE", "nor Trace " .. k)
  end
  T.eq(traced("STATIC"), "STATIC", "(Trace copies others)")
  for _, k in ipairs({ "TERAFORM_ZERO", "BATTLE_BOND" }) do
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = "STATIC" }), mon(CHANSEY, { ability = k }))
    use(st, ad, me, foe, 285)
    T.eq(ad:abilityOf(me), "STATIC", "Skill Swap fails on " .. k)
  end
  local st, ad, me, foe = battle(nil, mon(CHANSEY, { ability = "BATTLE_BOND" }))
  use(st, ad, me, foe, "GASTRO_ACID")
  T.eq(ad:abilityOf(foe), "BATTLE_BOND", "Gastro Acid fails on Battle Bond")
  for _, k in ipairs({ "TRACE", "WONDER_GUARD", "FORECAST", "ILLUSION", "IMPOSTER", "HUNGER_SWITCH" }) do
    for _, by in ipairs({ "LINGERING_AROMA", "MUMMY" }) do
      local st2, ad2, me2, foe2 = battle(mon(PIKACHU, { ability = k }), mon(CHANSEY, { ability = by }))
      use(st2, ad2, me2, foe2, TACKLE)
      T.eq(ad2:abilityOf(me2), by, by .. " replaces " .. k)
    end
  end
  for _, id in ipairs({ "GASTRO_ACID", "WORRY_SEED", "SIMPLE_BEAM", "ENTRAINMENT" }) do
    local st3, ad3, me3, foe3 = battle(mon(PIKACHU, { ability = "STATIC" }), mon(CHANSEY, { ability = "WONDER_GUARD" }))
    use(st3, ad3, me3, foe3, id)
    T.check(ad3:abilityOf(foe3) ~= "WONDER_GUARD", id .. " works on Wonder Guard")
  end
  for _, k in ipairs({ "FLOWER_GIFT", "ZEN_MODE" }) do
    local st4, ad4, me4, foe4 = battle(mon(PIKACHU, { ability = k }), mon(CHANSEY, { ability = "STATIC" }))
    use(st4, ad4, me4, foe4, "ENTRAINMENT")
    T.eq(ad4:abilityOf(foe4), "STATIC", "Entrainment can't give " .. k)
  end
end)
case("Neutralizing Gas", function()
  local st, ad, me, _, foe, foe2 = doubles(mon(PIKACHU, { ability = "INTIMIDATE" }), nil,
    mon(CHANSEY, { ability = "NEUTRALIZING_GAS" }))
  st.foeParty[3] = mon(MAGIKARP)
  Ab.switchIn(ad, foe)
  T.eq(ad:abilityOf(me), nil, "(Neutralizing Gas is up)")
  Engine.performSwitch(st, ad, 1, 3, { reason = "switch" })
  T.eq(foe2.stages.attack, -1, "Neutralizing Gas gone: Intimidate works at once")
end)
case("the forms that wait for the end of the turn", function()
  local st, ad, me, foe = battle(nil, mon(dex(746), { ability = "SCHOOLING", hp = 120 }))
  Ab.switchIn(ad, foe)
  T.check(foe.__ndxStat ~= nil, "(a school)")
  foe.mon.hp = 101
  use(st, ad, me, foe, TACKLE)
  T.check(ad:hp(foe) < 100 and foe.__ndxStat ~= nil, "Schooling: still a school right after the hit")
  endTurn(st, ad)
  T.eq(foe.__ndxStat, nil, "and alone at the end of the turn")
  local st2, ad2, me2, foe2 = battle(nil, mon(dex(774), { ability = "SHIELDS_DOWN", hp = 205 }))
  Ab.switchIn(ad2, foe2)
  use(st2, ad2, me2, foe2, TACKLE)
  T.check(ad2:hp(foe2) < 200 and not foe2.__ndxAbCore, "Shields Down: the shell is still on right after the hit")
  endTurn(st2, ad2)
  T.eq(foe2.__ndxAbCore, true, "and off at the end of the turn")
end)
case("the abilities that follow the field at once", function()
  local st, ad, me, foe = battle(nil, mon(dex(875), { ability = "ICE_FACE" }))
  use(st, ad, me, foe, TACKLE)
  T.eq(ad:hp(foe), 400, "(Ice Face takes the first hit)")
  T.check(hurt(st, ad, me, foe, TACKLE) > 0, "(and is gone)")
  use(st, ad, me, foe, 258)
  T.eq(hurt(st, ad, me, foe, TACKLE), 0, "Ice Face is back as soon as it hails")
  local st2, ad2, me2, foe2 = battle(mon(PIKACHU, { ability = "MIMICRY" }))
  use(st2, ad2, foe2, me2, "GRASSY_TERRAIN")
  T.eq(me2.type1, 12, "Mimicry changes the type as the terrain comes")
end)
case("Cud Chew", function()
  local st, ad, me = battle(mon(PIKACHU, { ability = "CUD_CHEW", hp = 190, item = 142 }))
  local HI = require("src.core.game3.battle.held_items")
  HI.normal(ad, me)
  local after = ad:hp(me)
  T.check(after > 190, "(the Sitrus Berry is eaten)")
  me.item, me.mon.item = 217, 217                        -- a Silk Scarf
  me.mon.hp = 100
  endTurn(st, ad)
  T.eq(ad:hp(me), 100, "Cud Chew: not in the same turn")
  endTurn(st, ad)
  T.check(ad:hp(me) > 100 and tonumber(me.item) == 217, "again at the end of the next, whatever is held then")
end)
case("weather and the abilities at home in it", function()
  local function chip(weather, ability)
    local st, ad, me = battle(mon(PIKACHU, { ability = ability, hp = 300 }))
    st.weather, st.weatherTurns = weather, 5
    endTurn(st, ad)
    return ad:hp(me) - 300
  end
  T.check(chip("HAIL", nil) < 0 and chip("SAND", nil) < 0, "(the weather hurts anyone else)")
  T.eq(chip("HAIL", "SNOW_CLOAK"), 0, "hail spares Snow Cloak")
  T.eq(chip("HAIL", "ICE_BODY"), 25, "Ice Body only heals in it")
  T.eq(chip("SAND", "SAND_RUSH"), 0, "a sandstorm spares Sand Rush")
  T.eq(chip("SAND", "SAND_FORCE"), 0, "and Sand Force")
  local function burn(ability)
    local st, ad, me = battle(mon(PIKACHU, { ability = ability, status = "BRN" }))
    endTurn(st, ad)
    return 400 - ad:hp(me)
  end
  T.eq(burn("HEATPROOF") * 2, burn(nil), "Heatproof halves the burn's damage")
end)
case("small ability rules", function()
  -- Download
  local function download(d, s, ds)
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = "DOWNLOAD" }), mon(CHANSEY, { defense = d, spDef = s }))
    foe.stages.defense = ds or 0
    Ab.switchIn(ad, me)
    return me.stages.attack == 1 and "attack" or me.stages.spAtk == 1 and "spAtk"
  end
  T.eq(download(100, 100), "spAtk", "Download: a tie raises Sp. Atk")
  T.eq(download(100, 120, 2), "spAtk", "and the stages count")
  -- Aftermath and Damp
  local st, ad, me, foe = battle(mon(PIKACHU, { ability = "DAMP" }), mon(CHANSEY, { ability = "AFTERMATH", hp = 1 }))
  use(st, ad, me, foe, TACKLE)
  T.eq(ad:hp(me), 400, "Damp stops Aftermath")
  -- Anticipation
  local st2, ad2, me2, _, said2 = battle(mon(PIKACHU, { ability = "ANTICIPATION" }), mon(CHANSEY, { moves = { 32 }, pp = { 5 } }))
  Ab.switchIn(ad2, me2)
  T.check(heard(said2, "shuddered"), "Anticipation shudders at a one-hit KO move")
  -- Forewarn
  local st3, ad3, me3, _, said3 = battle(mon(PIKACHU, { ability = "FOREWARN" }),
    mon(CHANSEY, { moves = { THUNDERBOLT, 32 }, pp = { 5, 5 } }))
  Ab.switchIn(ad3, me3)
  T.check(heard(said3, "HORN DRILL"), "Forewarn counts a one-hit KO move as 150")
  -- Defiant: the partner's doing
  local st4, ad4, me4, ally4, foe4 = doubles(mon(PIKACHU), mon(PIKACHU, { ability = "DEFIANT" }))
  use(st4, ad4, me4, ally4, GROWL)
  T.eq(ally4.stages.attack, -1, "Defiant doesn't answer its partner")
  use(st4, ad4, foe4, ally4, 39)
  T.eq(ally4.stages.attack, 1, "(but a foe)")
  -- Cursed Body and Struggle
  local st5, ad5, me5, foe5 = battle(nil, mon(CHANSEY, { ability = "CURSED_BODY" }))
  use(st5, ad5, me5, foe5, 165)
  T.eq(me5.expDisabledMove, nil, "Cursed Body doesn't disable Struggle")
  -- Poison Touch and Shield Dust
  local st6, ad6, me6, foe6 = battle(mon(PIKACHU, { ability = "POISON_TOUCH" }), mon(CHANSEY, { ability = "SHIELD_DUST" }))
  use(st6, ad6, me6, foe6, TACKLE)
  T.eq(ad6:status(foe6), nil, "Shield Dust stops Poison Touch")
  -- Anger Point and a Substitute
  local st7, ad7, me7, foe7 = battle(nil, mon(CHANSEY, { ability = "ANGER_POINT" }))
  foe7.substituteHP = 30
  use(st7, ad7, me7, foe7, "WICKED_BLOW")
  foe7.substituteHP = 0
  use(st7, ad7, me7, foe7, TACKLE)
  T.eq(foe7.stages.attack, 0, "Anger Point forgets a critical hit its Substitute took")
  -- Slow Start gained in battle
  local function start(gained)
    local s, a, u, t = battle(mon(PIKACHU, { ability = gained and "SLOW_START" or nil }))
    return hurt(s, a, u, t, TACKLE)
  end
  T.check(math.abs(start(true) / start(false) - 0.5) < 0.05, "Slow Start holds back a Pokemon that got it in battle")
  -- Victory Star for the partner
  local st8, ad8, me8, _, foe8 = doubles(mon(PIKACHU), mon(PIKACHU, { ability = "VICTORY_STAR" }))
  accuracyRolls(st8, 81)
  T.check(hurt(st8, ad8, me8, foe8, 231) > 0, "Victory Star helps its partner's accuracy")
  accuracyRolls(st8, 92)
  T.eq(hurt(st8, ad8, me8, foe8, 231), 0, "(Iron Tail's 75 to 82)")
  -- Super Luck on a high critical-hit move
  local Rules = require("src.core.game3.battle.rules")
  local _, _, me9 = battle(mon(PIKACHU, { ability = "SUPER_LUCK" }))
  T.eq(Rules.crit.stage(me9, Moves.get(num("SNIPE_SHOT"))), 2, "Super Luck adds to a high critical-hit rate")
end)
case("Unburden and Harvest", function()
  local st, ad, me, foe = battle(mon(PIKACHU, { ability = "UNBURDEN", speed = 100 }), mon(CHANSEY, { speed = 150 }))
  me.item, me.mon.item = 139, 139                        -- an item received in battle
  me.mon.hp = 100
  local HI = require("src.core.game3.battle.held_items")
  HI.normal(ad, me)
  T.eq(tonumber(me.item) or 0, 0, "(the Oran Berry is eaten)")
  local fast = hurt(st, ad, me, foe, "ELECTRO_BALL")
  local st0, ad0, me0, foe0 = battle(mon(PIKACHU, { speed = 100 }), mon(CHANSEY, { speed = 150 }))
  T.check(fast > hurt(st0, ad0, me0, foe0, "ELECTRO_BALL"), "Unburden: its loss doubles Speed (Electro Ball)")
  local st2, ad2, me2 = battle(mon(PIKACHU, { ability = "HARVEST", hp = 300 }))
  st2.weather, st2.weatherTurns = "SUN", 5
  me2.item, me2.mon.item = item("OCCA_BERRY"), item("OCCA_BERRY")
  use(st2, ad2, st2.enemy, me2, FLAMETHROWER)
  me2.type1, me2.type2 = 12, 12
  use(st2, ad2, st2.enemy, me2, FLAMETHROWER)
  T.eq(tonumber(me2.item) or 0, 0, "(the Occa Berry is used up)")
  endTurn(st2, ad2)
  T.eq(tonumber(me2.item), item("OCCA_BERRY"), "Harvest brings back a newer Berry")
end)
case("Analytic", function()
  local RA = Ab.__ndxMoreHub.C.RA
  local function analytic(id, setup)
    local function go(ability)
      local st, ad, me, _, foe, foe2 = doubles(mon(PIKACHU, { ability = ability, attack = 600 }), mon(CHANSEY, { hp = 0 }),
        mon(CHANSEY, { hp = 2000, maxHp = 2000 }))
      setup(st, ad, me, foe, foe2)
      return hurt(st, ad, me, foe, id)
    end
    return go("ANALYTIC") / go(nil)
  end
  local function choose(st, ...)
    st.chosen = {}
    for _, b in ipairs({ ... }) do st.chosen[b.id] = { kind = "move", slot = 1, move = TACKLE } end
  end
  local both = analytic(TACKLE, function(st, ad, me, foe, foe2)
    choose(st, me, foe, foe2)
    use(st, ad, foe, me, GROWL)
    foe2.mon.status, foe2.mon.sleepTurns = "SLP", 3
    use(st, ad, foe2, me, GROWL)
  end)
  T.check(math.abs(both - 1.3) < 0.05, "Analytic: 1.3x after everyone else's turn, one of them asleep (" .. both .. ")")
  local one = analytic(TACKLE, function(st, ad, me, foe, foe2)
    choose(st, me, foe, foe2)
    use(st, ad, foe, me, GROWL)
  end)
  T.eq(one, 1, "not while someone is still to move")
end)
case("absorbing abilities, bounced moves, Pressure", function()
  for k, id in pairs({ SAP_SIPPER = 73, MOTOR_DRIVE = THUNDER_WAVE, STORM_DRAIN = "SOAK" }) do
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { ability = k }))
    use(st, ad, me, foe, id)
    local s = foe.stages
    T.check(s.attack + s.spAtk + s.speed == 1 and ad:status(foe) == nil and not foe.expSeeded and foe.type1 == 0,
      k .. " takes in a status move of its type")
  end
  do
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { ability = "MAGIC_BOUNCE" }))
    use(st, ad, me, foe, 269)
    T.check((me.expTauntedTurns or 0) > 0 and (foe.expTauntedTurns or 0) == 0, "Magic Bounce sends back Taunt")
    T.eq(math.floor(Moves.get(191).flags / 4) % 2, 0, "and Magic Coat itself still lets Spikes through")
  end
  for _, id in ipairs({ "STEALTH_ROCK", "TOXIC_SPIKES", "STICKY_WEB", 191 }) do
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { ability = "MAGIC_BOUNCE" }))
    use(st, ad, me, foe, id)
    local mine, theirs = side(ad, me), side(ad, foe)
    T.check((mine.stealthRock or mine.toxicSpikes or mine.stickyWeb or Hazards.layers(ad:ownSide(me)) > 0)
      and not (theirs.stealthRock or theirs.toxicSpikes or theirs.stickyWeb or Hazards.layers(ad:ownSide(foe)) > 0),
      "Magic Bounce sends back " .. tostring(id))
  end
  local function cost(id)
    local st, ad, me, foe = battle(mon(PIKACHU, { moves = { num(id) }, pp = { 20 } }), mon(CHANSEY, { ability = "PRESSURE" }))
    use(st, ad, me, foe, id)
    return 20 - me.mon.pp[1]
  end
  T.eq(cost("STEALTH_ROCK") .. " " .. cost("STICKY_WEB"), "2 1", "Pressure: Stealth Rock costs 2 PP, Sticky Web 1")
end)
case("Mold Breaker", function()
  local function earthquake(ability)
    local st, ad, me, ally, foe = doubles(mon(PIKACHU, { ability = ability }), mon(CHANSEY, { ability = "LEVITATE" }))
    use(st, ad, me, foe, 89)
    return 400 - ad:hp(ally)
  end
  T.check(earthquake(nil) == 0 and earthquake("MOLD_BREAKER") > 0, "Mold Breaker sets the partner's Levitate aside too")
  local function pp(ability, mover)
    local st, ad, me, foe = battle(mon(PIKACHU, { ability = mover, moves = { TACKLE }, pp = { 35 } }), mon(CHANSEY, { ability = ability }))
    use(st, ad, me, foe, TACKLE)
    return me.mon.pp[1]
  end
  T.eq(pp("PRESSURE", "MOLD_BREAKER"), pp("PRESSURE", nil), "but not Pressure")
  local st, ad, me, foe = battle(mon(PIKACHU, { ability = "TERAVOLT" }), mon(CHANSEY, { ability = "WONDER_GUARD" }))
  T.check(hurt(st, ad, me, foe, TACKLE) > 0, "Teravolt goes past Wonder Guard")
end)

-- ================================================================== the rest of the moves
case("Gravity", function()
  local st, ad, me, foe = battle()
  foe.__ndxMagnetRise = 5
  use(st, ad, me, foe, "GRAVITY")
  T.check(foe.__ndxMagnetRise == nil and hurt(st, ad, me, foe, 89) > 0, "Gravity ends Magnet Rise")
  local st2, ad2, me2, foe2 = battle()
  me2.__ndxGrounded = true
  use(st2, ad2, me2, foe2, "MAGNET_RISE")
  T.eq(me2.__ndxMagnetRise, nil, "Magnet Rise fails for a Pokemon Smack Down brought down")
end)
case("Miracle Eye", function()
  local st, ad, me, foe = battle(nil, mon(GASTLY))
  use(st, ad, me, foe, "MIRACLE_EYE")
  T.eq(hurt(st, ad, me, foe, TACKLE), 0, "Miracle Eye doesn't let Normal moves hit a Ghost")
  local st2, ad2, me2, foe2 = battle(nil, mon(MURKROW))
  use(st2, ad2, me2, foe2, "MIRACLE_EYE")
  T.check(hurt(st2, ad2, me2, foe2, 94) > 0, "but Psychic ones a Dark type")
end)
case("the final Speed", function()
  local function ball(id, setup)
    local st, ad, me, foe = battle(mon(PIKACHU, { speed = 100 }), mon(CHANSEY, { speed = 100, hp = 2000, maxHp = 2000 }))
    if setup then setup(ad, me, foe) end
    return hurt(st, ad, me, foe, id)
  end
  local function wind(b) return function(ad, me, foe) side(ad, b == 1 and me or foe).tailwind = 4 end end
  T.check(ball("ELECTRO_BALL", wind(1)) > ball("ELECTRO_BALL"), "Electro Ball counts Tailwind")
  T.check(ball("GYRO_BALL", wind(2)) > ball("GYRO_BALL"), "Gyro Ball too")
end)
case("Berries eaten, burned and thrown", function()
  for _, id in ipairs({ "PLUCK", "BUG_BITE" }) do
    local st, ad, me, foe = battle(mon(PIKACHU, { hp = 100 }), mon(CHANSEY, { item = 139 }))
    use(st, ad, me, foe, id)
    T.check(ad:hp(me) == 110 and (tonumber(foe.item) or 0) == 0, id .. " eats the Berry with its effect")
    local st2, ad2, me2, foe2 = battle(mon(PIKACHU), mon(CHANSEY, { item = item("OCCA_BERRY") }))
    use(st2, ad2, me2, foe2, id)
    T.eq(tonumber(foe2.item) or 0, 0, id .. " takes a newer Berry")
  end
  local function gift(extra, room)
    local st, ad, me, foe = battle(mon(PIKACHU, extra))
    if room then field(st).magicRoom = 5 end
    return hurt(st, ad, me, foe, "NATURAL_GIFT")
  end
  T.check(gift({ item = item("OCCA_BERRY") }) > 0, "Natural Gift knows the newer Berries")
  T.eq(gift({ item = 139, ability = "KLUTZ" }), 0, "and fails under Klutz")
  T.eq(gift({ item = 139 }, true), 0, "and in Magic Room")
end)
case("Fling", function()
  local function fling(id, extra, room)
    local me0 = { item = id }
    for k, v in pairs(extra or {}) do me0[k] = v end
    local st, ad, me, foe = battle(mon(PIKACHU, me0), mon(CHANSEY, { hp = 900, maxHp = 900 }))
    if room then field(st).magicRoom = 5 end
    return hurt(st, ad, me, foe, "FLING"), foe, ad, me
  end
  local thirty = fling(199)                                -- Metal Coat
  local silk = fling(217)                                  -- Silk Scarf: 10
  T.check(thirty > 0 and silk > 0 and silk < thirty, "Fling: a Silk Scarf has less power than a Metal Coat")
  T.check(fling(item("OCCA_BERRY")) < thirty, "a newer Berry 10 as well")
  T.eq(fling(4), 0, "a Poke Ball can't be thrown")
  T.eq(fling(139, { ability = "KLUTZ" }), 0, "nor anything under Klutz")
  T.eq(fling(139, nil, true), 0, "or in Magic Room")
  local _, foe, ad = fling(item("FLAME_ORB"))
  T.eq(ad:status(foe), "BRN", "a Flame Orb burns")
  _, foe, ad = fling(item("TOXIC_ORB"))
  T.eq(ad:status(foe), "TOX", "a Toxic Orb poisons badly")
end)
case("Payback and Avalanche", function()
  local function payback(setup)
    local st, ad, me, foe = battle(nil, mon(MAGIKARP))
    if setup then setup(st, ad, me, foe) end
    return hurt(st, ad, me, foe, "PAYBACK")
  end
  local plain = payback()
  T.check(payback(function(st, ad, me, foe) use(st, ad, foe, me, GROWL) end) > plain, "Payback: double once the target had its turn")
  T.check(payback(function(st, ad, me, foe) foe.mon.status = "SLP" foe.mon.sleepTurns = 3 use(st, ad, foe, me, GROWL) end) > plain,
    "also when it could not move")
  local function avalanche(from)
    local st, ad, me, _, foe, foe2 = doubles()
    use(st, ad, from == 1 and foe or foe2, me, TACKLE)
    return hurt(st, ad, me, foe, "AVALANCHE")
  end
  T.check(math.abs(avalanche(1) / avalanche(2) - 2) < 0.1, "Avalanche: double only if its own target hurt the user")
end)
case("Metal Burst", function()
  local st, ad, me, _, foe, foe2 = doubles(mon(PIKACHU), nil, mon(CHANSEY, { spAtk = 300 }))
  use(st, ad, foe, me, THUNDERBOLT)
  local big = 400 - ad:hp(me)
  local hp = ad:hp(me)
  use(st, ad, foe2, me, TACKLE)
  local small = hp - ad:hp(me)
  T.check(small < big and hurt(st, ad, me, foe2, "METAL_BURST") == math.floor(small * 3 / 2), "Metal Burst returns the last hit")
end)
case("Autotomize", function()
  local st, ad, me, foe = battle(nil, mon(208, { hp = 2000, maxHp = 2000 }))          -- Steelix, 400 kg
  local before = hurt(st, ad, me, foe, "HEAVY_SLAM")
  local st2, ad2, me2, foe2 = battle(nil, mon(208, { hp = 2000, maxHp = 2000 }))
  local knot = hurt(st2, ad2, me2, foe2, 67)
  local st3, ad3, me3, foe3 = battle(nil, mon(208, { hp = 2000, maxHp = 2000 }))
  for _ = 1, 4 do use(st3, ad3, foe3, me3, "AUTOTOMIZE") end
  T.check(before > 0 and hurt(st3, ad3, me3, foe3, 67) < knot, "Autotomize makes its user lighter (Low Kick)")
end)
case("Circle Throw and Dragon Tail in the wild", function()
  for _, id in ipairs({ "CIRCLE_THROW", "DRAGON_TAIL" }) do
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { level = 60 }), { wild = true })
    use(st, ad, me, foe, id)
    T.check(not st.over and ad:hp(foe) < 400, id .. " doesn't end a wild battle against a higher level")
    local st2, ad2, me2, foe2 = battle(nil, mon(CHANSEY, { level = 50 }), { wild = true })
    use(st2, ad2, me2, foe2, id)
    T.check(st2.over, "(it does against a lower or equal one)")
  end
end)
case("Me First, Copycat and Assist", function()
  local st, ad, me, foe = battle()
  st.__ndxLastUsed = num("DRAGON_TAIL")
  use(st, ad, me, foe, "COPYCAT")
  T.eq(ad:hp(foe), 400, "Copycat doesn't copy Dragon Tail")
  st.__ndxLastUsed = num("X_SCISSOR")
  use(st, ad, me, foe, "COPYCAT")
  T.check(ad:hp(foe) < 400, "(but X-Scissor)")
  local st2, ad2, me2, foe2 = battle(nil, nil, { party = { mon(), mon(MAGIKARP, { moves = { num("DRAGON_TAIL") }, pp = { 10 } }) } })
  use(st2, ad2, me2, foe2, 274)
  T.eq(ad2:hp(foe2), 400, "Assist doesn't call Dragon Tail")
  st2.playerParty[2].moves = { num("X_SCISSOR") }
  use(st2, ad2, me2, foe2, 274)
  T.check(ad2:hp(foe2) < 400, "(but X-Scissor)")
  local st3, ad3, me3, foe3 = battle(nil, mon(CHANSEY, { moves = { num("METAL_BURST"), 264 }, pp = { 10, 20 } }))
  st3.chosen = { [1] = { kind = "move", slot = 2, move = 264 } }
  use(st3, ad3, me3, foe3, "ME_FIRST")
  T.eq(ad3:hp(foe3), 400, "Me First doesn't take Focus Punch")
end)
case("Relic Song", function()
  local function sing(foe)
    local st, ad, me, t = battle(mon(dex(648)), foe)
    use(st, ad, me, t, "RELIC_SONG")
    return tonumber(me.species) ~= dex(648) or me.__ndxStat ~= nil or me.__ndxAbForm ~= nil
  end
  T.check(sing(mon(CHANSEY)), "Relic Song changes Meloetta's form when it hits")
  T.check(not sing(mon(GASTLY)), "not when its target is immune")
end)
case("Tail Slap's hits", function()
  local function slaps(r)
    local st, ad, me, foe = battle(nil, mon(CHANSEY, { hp = 9000, maxHp = 9000 }))
    ad.roll = function(_, lo, hi) if lo == 1 and hi == 20 then return r end return lo end
    local out = use(st, ad, me, foe, "TAIL_SLAP")
    return out._anim and out._anim.hits and #out._anim.hits
  end
  T.eq(slaps(7) .. slaps(14) .. slaps(17) .. slaps(20), "2345", "Tail Slap: 2 or 3 hits at 35%, 4 or 5 at 15%")
end)

case("Wind Rider: in during a Tailwind", function()
  for _, blows in ipairs({ true, false }) do
    local st, ad, me = battle(mon(nil, { ability = "WIND_RIDER" }))
    if blows then side(ad, me).tailwind = 3 end
    Ab.switchIn(ad, me)
    T.eq(me.stages.attack, blows and 1 or 0, "Wind Rider: Attack as it comes in, Tailwind " .. tostring(blows))
  end
end)

T.finish("national_dex_gen3 rules of today (" .. GAME .. ")")
