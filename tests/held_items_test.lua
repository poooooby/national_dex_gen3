-- Standalone: luajit mods/national_dex_gen3/tests/held_items_test.lua [game] (from the gen1recomp
-- root; needs that cart imported, FireRed by default).
--
-- The newer held items on the Gen 3 games (src/held/gen3.lua, src/held/effects.lua): registered at
-- their fixed numbers where the game lacks them, and what a few do through the battle's seams.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
local Moves = require("src.core.game3.battle.moves")
data.gen3Moves = Moves
local ItemsData = require("src.core.game3.items_data")
data.gen3Items = ItemsData
-- the hit itself stands in: 40 damage (what comes before and after it is under test)
local Hit = require("src.core.game3.battle.effects.hit")
Hit.run = function(M)
  M.targetDamaged, M.hpDealt = true, 40
  M.adapter:applyHpLoss(M.target, 40)
end

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
run.loader.events:emit("game.ready", {})
local api = run.loader.exports and run.loader.exports.national_dex_gen3 or (run.mods and run.mods[1] and run.mods[1].exports)
local held = api and api._held
T.check(held ~= nil, "the held items are installed")
local rows = dofile("mods/national_dex_gen3/data/held_items.lua")
local byId = {}
for _, r in ipairs(rows) do byId[r.id] = r end

-- registration
local items = run.loader.content and run.loader.content.items
local state = held and held.state or { byId = {}, byIndex = {} }
T.check(state.byId.LIFE_ORB and state.byId.CHOICE_SCARF and state.byId.FAIRY_GEM, "Gen 4-9 items are registered")
T.check(state.byId.CHOICE_BAND == nil and state.byId.LEFTOVERS == nil, "the game's own (Choice Band) stay its own")
local evoIndex = {}
for _, r in ipairs(dofile("mods/national_dex_gen3/data/items.lua")) do evoIndex[r.id] = r.index end
local function holdOf(id) local i = ItemsData.info(evoIndex[id]); return i and i.holdEffect end
T.eq(holdOf("RAZOR_CLAW"), 41, "Razor Claw (this mod's evolution item) raises critical hits as the Scope Lens does")
T.eq(holdOf("RAZOR_FANG"), 30, "Razor Fang flinches as the King's Rock does")
T.eq(ItemsData.info(byId.LUCK_INCENSE.index).holdEffect, 32, "Luck Incense doubles prize money as the Amulet Coin does")
T.eq(ItemsData.info(byId.PURE_INCENSE.index).holdEffect, 33, "Pure Incense keeps wild Pokemon away as the Cleanse Tag does")
T.eq(ItemsData.info(byId.LIFE_ORB.index) and ItemsData.info(byId.LIFE_ORB.index).name, "LIFE ORB", "Life Orb at its number")
T.eq(ItemsData.info(byId.CHOICE_SCARF.index) and ItemsData.info(byId.CHOICE_SCARF.index).holdEffect, 29,
  "Choice Scarf carries the Choice Band's lock")

local Adapter = require("src.core.game3.battle.adapter")
local State = require("src.core.game3.battle.state")
local Battle = require("src.core.game3.battle")
local Runtime = require("src.mods.Runtime")
Adapter.textSink = function(id) return id end
local function mon(extra)
  local m = { species = 25, level = 50, hp = 150, maxHp = 150, moves = { 33 }, pp = { 35 },
              attack = 100, defense = 100, spAtk = 100, spDef = 100, speed = 100, personality = 0 }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end
local function battle()
  local st = State.new({ wild = true, playerParty = { mon() }, foeMon = mon({ species = 25 }) })
  st.turn = 3
  local ad = Adapter.new(st, function() end)
  ad.roll = function(_, lo) return lo end
  Battle._adapter = ad
  return st, ad
end
local function damage(st, user, target, base, moveNum)
  return Runtime.call("battle.damage", function() return base, { effectiveness = 1, critical = false } end,
    { battle = st, user = user, target = target, move = Moves.get(moveNum or 33), moveNum = moveNum or 33 })
end
local function ctx(n, st, ad, user, target)
  return { mnum = n, moveId = n, slot = 1, adapter = ad, st = st, user = user, target = target,
           move = Moves.get(n), anim = {}, opts = {}, isMoveContext = true,
           attackString = function() end, ppReduce = function() end, tryFaintUser = function() end,
           attackAnimation = function() end, accuracyCheck = function() return true end }
end

local st, ad = battle()
st.player.item = byId.LIFE_ORB.index
T.eq(damage(st, st.player, st.enemy, 100), 130, "Life Orb: 1.3x")
st, ad = battle()
st.player.item = byId.CHOICE_SPECS.index
T.eq(damage(st, st.player, st.enemy, 100, 85), 150, "Choice Specs: 1.5x a special move (Thunderbolt)")
T.eq(damage(st, st.player, st.enemy, 100, 33), 100, "... not a physical one")
st, ad = battle()
st.enemy.item = byId.FOCUS_SASH.index
T.eq(damage(st, st.player, st.enemy, 999), 149, "Focus Sash: a full-HP holder keeps 1 HP")
T.eq(st.enemy.item, 0, "... and the sash is used up")
st, ad = battle()
st.enemy.item = byId.AIR_BALLOON.index
T.eq(damage(st, st.player, st.enemy, 100, 89), 0, "Air Balloon: Earthquake misses")
st, ad = battle()
st.enemy.item = byId.ROCKY_HELMET.index
Hit.run(ctx(33, st, ad, st.player, st.enemy))
T.eq(st.player.mon.hp, 150 - 25, "Rocky Helmet: a Tackle costs the attacker 1/6")
st, ad = battle()
st.enemy.item = byId.WEAKNESS_POLICY.index
st.enemy.type1, st.enemy.type2 = 10, 10                 -- Fire, so Water Gun is super effective
Hit.run(ctx(55, st, ad, st.player, st.enemy))
T.eq(st.enemy.stages.attack, 2, "Weakness Policy: +2 Attack after a super-effective hit")
st, ad = battle()
st.player.item = byId.CHOICE_SCARF.index
st, ad = battle()
st.player.item = byId.BLACK_SLUDGE.index
held.module._core:fire("endTurn", held.module.adapter(ad, held.module._env))
T.eq(st.player.mon.hp, 150 - math.floor(150 / 8), "Black Sludge hurts a holder that is not Poison")

-- a double battle: a fainted foe is never one of a holder's foes (src/abilities.lua's foesOf,
-- shared with the abilities): one down, the other alone; both down, none at all
do
  local function doubles()
    local st2 = State.new({ wild = false, double = true, playerParty = { mon(), mon() }, foeParty = { mon(), mon() } })
    st2.turn = 3
    local ad2 = Adapter.new(st2, function() end)
    ad2.roll = function(_, lo) return lo end
    Battle._adapter = ad2
    return st2, ad2, st2.battlers
  end
  local st2, ad2, b = doubles()
  local A = held.module.adapter(ad2, held.module._env)
  b[1].mon.hp = 0
  local foes = A:foes(b[0])
  T.check(#foes == 1 and foes[1] == b[3], "doubles: a fainted foe is not among a holder's foes")
  b[3].mon.hp = 0
  T.eq(#A:foes(b[0]), 0, "doubles: both foes fainted, no foe (not the fainted one)")
  -- what acts on the foes skips the fainted one: Mirror Herb on the fainted foe copies nothing,
  -- the standing one's does
  st2, ad2, b = doubles()
  b[1].item, b[1].mon.item = byId.MIRROR_HERB.index, byId.MIRROR_HERB.index
  b[3].item, b[3].mon.item = byId.MIRROR_HERB.index, byId.MIRROR_HERB.index
  b[1].mon.hp = 0
  require("src.core.game3.battle.engine").resolveMove(b[0], b[0], 14, 1, ad2, st2, {})     -- SWORDS DANCE
  T.check((b[1].stages.attack or 0) == 0 and b[1].item == byId.MIRROR_HERB.index,
    "doubles: the fainted foe's Mirror Herb copies nothing")
  T.eq(b[3].stages.attack, 2, "doubles: the standing foe's Mirror Herb copies the boost")
  -- the end of the turn passes over the fainted foe: its Black Sludge does nothing
  st2, ad2, b = doubles()
  b[1].item, b[1].mon.item = byId.BLACK_SLUDGE.index, byId.BLACK_SLUDGE.index
  b[3].item, b[3].mon.item = byId.BLACK_SLUDGE.index, byId.BLACK_SLUDGE.index
  b[1].mon.hp = 0
  held.module._core:fire("endTurn", held.module.adapter(ad2, held.module._env))
  T.check(b[1].mon.hp == 0 and b[3].mon.hp == 150 - math.floor(150 / 8),
    "doubles: the end of the turn skips the fainted foe (" .. b[1].mon.hp .. ", " .. b[3].mon.hp .. ")")
end

-- Booster Energy: Quark Drive on without Electric Terrain, the item used up
st, ad = battle()
st.player.item = byId.BOOSTER_ENERGY.index
ad.abilityOf = function(_, b) return b == st.player and "QUARK_DRIVE" or nil end
require("src.core.game3.battle.engine").switchInEffects(st, ad, st.player, { spikes = true })
T.check(st.player.__ndxBooster == true and st.player.item == 0, "Booster Energy activates Quark Drive")
-- Grip Claw: a bind lasts 7 turns
st, ad = battle()
st.player.item = byId.GRIP_CLAW.index
st.enemy.expTrapTurns = 3
Hit.run(ctx(328, st, ad, st.player, st.enemy))
T.eq(st.enemy.expTrapTurns, 7, "Grip Claw: the bind lasts 7 turns")
-- Binding Band: the bind's chip each turn 4/3 (Gen 3's 1/16 -> 1/12), through the cart's own
-- end-of-turn residuals (our phases around partial_trap_chip say whose bind it is)
do
  local Rules = require("src.core.game3.battle.rules")
  local Residuals = require("src.core.game3.battle.residuals")
  local order = table.concat(Rules.BATTLER_PHASES_ORDER, " ")
  T.check(order:find("ndx_bind_on partial_trap_chip ndx_bind_off", 1, true) ~= nil,
    "Binding Band: our phases sit around the trap chip")
  local function bindChip(item)
    local st2, ad2 = battle()
    st2.player.item = item and byId[item].index or 0
    st2.enemy.mon.maxHp, st2.enemy.mon.hp = 240, 240
    st2.enemy.expTrapTurns, st2.enemy.expTrapSource, st2.enemy.expTrapMove = 4, st2.player, 35
    pcall(Residuals.collectEvents, ad2)
    return 240 - ad2:hp(st2.enemy)
  end
  local plain, banded = bindChip(nil), bindChip("BINDING_BAND")
  T.eq(plain, 15, "Binding Band: without it, the cart's 1/16")
  T.eq(banded, 20, "Binding Band: with it, 4/3 of that (1/12)")
  T.eq(Rules.partialTrap.chipAmount(160), 10, "Binding Band: asked outside the phase, the cart's own")
end

-- the Power items: +8 effort points in their stat for each Pokemon beaten, the beaten one's own
-- yield as it is (no Macho Brace doubling)
do
  local Pokemon = require("src.core.game3.pokemon")
  local y = Pokemon.evYield(25)
  local m = mon({ item = byId.POWER_BRACER.index, evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 } })
  local gained = Pokemon.gainEVs(m, 25)
  T.eq(m.evs.atk, (y.atk or 0) + 8, "Power Bracer: +8 Attack effort")
  T.eq(m.evs.spe, y.spe or 0, "Power Bracer: the beaten Pokemon's yield, not doubled")
  T.eq(m.item, byId.POWER_BRACER.index, "Power Bracer: still held")
  local sum = 0
  for _, v in pairs(y) do sum = sum + v end
  T.eq(gained, sum + 8, "Power Bracer: the gain counted")
  m = mon({ item = byId.POWER_ANKLET.index, evs = { hp = 0, atk = 0, def = 0, spe = 252, spa = 0, spd = 0 } })
  Pokemon.gainEVs(m, 25)
  T.eq(m.evs.spe, 255, "Power Anklet: never past 255 in a stat")
  m = mon({ item = 0, evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 } })
  Pokemon.gainEVs(m, 25)
  T.eq(m.evs.spe, y.spe or 0, "no item: the cart's own gain")
end

-- the Destiny Knot in the Day Care: five IVs from the parents, not three
do
  local B = require("src.core.game3.breeding")
  local function ivs(v) return { hp = v, atk = v, def = v, spe = v, spa = v, spd = v } end
  local function count(egg)
    local n = 0
    for _, v in pairs(egg.ivs or {}) do if v == 31 or v == 30 then n = n + 1 end end
    return n
  end
  for _ = 1, 20 do
    local egg = {}
    B.inheritIVs(egg, { { species = 25, ivs = ivs(31), item = byId.DESTINY_KNOT.index }, { species = 25, ivs = ivs(30) } }, nil)
    T.eq(count(egg), 5, "Destiny Knot: five IVs passed on")
  end
  local egg = {}
  B.inheritIVs(egg, { { species = 25, ivs = ivs(31) }, { species = 25, ivs = ivs(30) } }, nil)
  T.eq(count(egg), 3, "no Destiny Knot: the cart's three")
end

Battle._adapter = nil
run.release()
T.finish("national_dex_gen3 held items (" .. GAME .. ")")
