-- Standalone: luajit mods/national_dex_gen3/tests/training_test.lua [game] (from the gen1recomp
-- root; FireRed by default, needs that cart imported).
--
-- The newer Balls, Mints, Bottle Caps, Ability Capsule, feathers and Charms on a Gen 3 game
-- (src/training/, src/balls.lua, src/charms.lua), the wild held items (src/wild_items.lua) and the
-- Bottle Cap from Pickup.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
data.gen3Items = require("src.core.game3.items_data")

local hour = 12
local Rtc = require("src.core.game3.rtc")
Rtc.enabled = function() return false end
Rtc.hostInfo = function() return { hour = hour, year = 26, month = 12, day = 14 } end

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
local Bag = require("src.core.game3.bag")
local Dex = require("src.core.game3.dex")
local session = { version = GAME, party = {}, trainerId = 12345, secretId = 54321, name = "RED" }
local Runtime = require("src.core.game3.runtime")
Runtime.getSession = function() return session end
local ItemsData = require("src.core.game3.items_data")
local Pokemon = require("src.core.game3.pokemon")
local ItemUse = require("src.core.game3.item_use")
local Catching = require("src.core.game3.battle.catching")
ItemsData.applyProfile(GAME)
session.bag = Bag.new()
session.dex = Dex.new()
run.loader.events:emit("game.ready", {})
ItemsData.applyProfile(GAME)

local rows = H.module("data/training.lua").items
local Core = H.module("src/training/core.lua")
local Training = run.loader.exports.national_dex_gen3
local G = Training._training
T.check(type(G) == "table", "the module is there")
T.eq(#G.items, #rows, "every item is registered")
for _, it in ipairs(rows) do
  T.eq(ItemsData.toNumericId(it.id), it.index, it.id .. " keeps its number")
  T.check(#it.name <= 14, it.id .. "'s name fits (" .. #it.name .. ")")
  T.check(#(it.gen2Name or it.name) <= 12, it.id .. "'s name fits on Red to Crystal")
end

-- ------------------------------------------------------------------ the training items
local function make(species, extra)
  local m = { species = species, speciesId = species, level = 60, personality = 3, otId = 1, nickname = "",
    ivs = { hp = 5, atk = 5, def = 5, spe = 5, spa = 5, spd = 5 },
    evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 }, moves = { 33 }, pp = { 35 }, maxPp = { 35 } }
  for k, v in pairs(extra or {}) do m[k] = v end
  Pokemon.applyStats(m)
  m.hp = m.hp or m.maxHp
  return m
end
local byId = G.byId
local function use(id, mon)
  return ItemUse.runModEffect(session, session.bag, byId[id].index, mon, 1)
end
local KADABRA = 64
T.eq(Pokemon.name(KADABRA), "KADABRA", "a Kadabra")
local m = make(KADABRA)
T.eq(Pokemon.natureId(m.personality), 3, "an Adamant one")
local plain = make(KADABRA)
do
  local base = m.spAtk
  local ivs = m.ivs
  local done, line = G.T.use(m, byId.TIMID_MINT)
  T.check(done, "a Timid Mint works: " .. tostring(line))
  T.check(m.spAtk > base, "Sp. Atk is no longer lowered")
  T.check(m.speed > plain.speed, "Speed grows more")
  T.check(m.attack < plain.attack, "Attack grows less")
  T.eq(Pokemon.natureId(m.personality), 3, "its own nature stays")
  T.eq(G.note(m), "TIMID MINT", "the summary's line")
  T.check(not G.T.usable(m, byId.TIMID_MINT), "a second Timid Mint does nothing")
  T.check((G.T.use(m, byId.ADAMANT_MINT)), "back to its own")
  T.eq(Core.mint(m), nil, "which is no mark at all")
  T.eq(m.spAtk, base, "and its own stats")
  T.check(m.ivs == ivs, "its IV table is the same one")
end
do
  local low = make(KADABRA, { level = 49 })
  local done, line = G.T.use(low, byId.BOTTLE_CAP, "attack")
  T.check(not done and line:find("50", 1, true) ~= nil, "a Bottle Cap wants Lv. 50")
  local c = make(KADABRA)
  local perfect = make(KADABRA, { ivs = { hp = 5, atk = 5, def = 5, spe = 31, spa = 5, spd = 5 } })
  T.check((G.T.use(c, byId.BOTTLE_CAP, "speed")), "trains Speed")
  T.eq(c.speed, perfect.speed, "Speed is that of a perfect IV")
  T.eq(c.attack, perfect.attack, "Attack is as it was")
  T.eq(c.ivs.spe, 5, "the IV itself is not written")
  T.check(not (G.T.use(c, byId.BOTTLE_CAP, "speed")), "not twice")
  c.hp = c.hp - 10
  local hp, max = c.hp, c.maxHp
  T.check((G.T.use(c, byId.GOLD_BOTTLE_CAP)), "the gold one trains the rest")
  local best = make(KADABRA, { ivs = { hp = 31, atk = 31, def = 31, spe = 31, spa = 31, spd = 31 } })
  for _, k in ipairs({ "maxHp", "attack", "defense", "spAtk", "spDef", "speed" }) do T.eq(c[k], best[k], "gold: " .. k) end
  T.eq(c.hp, hp + c.maxHp - max, "HP rises with the maximum")
  T.check(not G.T.usable(c, byId.GOLD_BOTTLE_CAP), "nothing left to train")
  -- the box summary on Ruby and Sapphire works the stats out itself from the same tables
  local st = Pokemon.calcStats(KADABRA, 60, c.ivs, c.evs, c.personality)
  T.eq(st.speed or st.spe, best.speed, "calcStats with its tables answers the same")
  local other = make(KADABRA)
  T.eq(other.speed, plain.speed, "another Kadabra is not touched")
  -- through a save: the marks and the IVs are plain data
  local copy = {}
  for k, v in pairs(c) do
    if type(v) == "table" then local t = {}; for a, b in pairs(v) do t[a] = b end; copy[k] = t else copy[k] = v end
  end
  session.party = { copy }
  copy.speed, copy.maxHp = 1, 1
  G.refreshAll()
  T.eq(copy.speed, best.speed, "worked out again on a load")
  session.party = {}
end
do
  local pair = Pokemon.abilities(KADABRA)
  local a = make(KADABRA)
  a.abilityNum, a.ability, a.abilityId = 0, pair[1], pair[1]
  T.check(pair[2] ~= 0 and pair[1] ~= pair[2], "Kadabra has two abilities")
  T.check((G.T.use(a, byId.ABILITY_CAPSULE)), "the Ability Capsule")
  T.eq(a.ability, pair[2], "the other one")
  T.eq(a.abilityNum, 1, "and its slot")
  T.check((G.T.use(a, byId.ABILITY_CAPSULE)), "and back")
  T.eq(a.ability, pair[1], "its own")
  T.check(not G.T.usable(make(25), byId.ABILITY_CAPSULE), "a species with one ability has no other")
end
do
  local f, flat = make(KADABRA, { level = 100 }), make(KADABRA, { level = 100 })
  T.check((G.T.use(f, byId.SWIFT_FEATHER)), "a Swift Feather")
  T.eq(f.evs.spe, 4, "four EVs")
  T.eq(f.speed, flat.speed + 1, "a point of Speed at Lv. 100")
  f.evs.spe = 254
  T.check((G.T.use(f, byId.SWIFT_FEATHER)), "one left")
  T.eq(f.evs.spe, 255, "never past 255")
  T.check(not G.T.usable(f, byId.SWIFT_FEATHER), "full")
end
T.check(not G.T.usable(make(KADABRA, { isEgg = true }), byId.ADAMANT_MINT), "not on an Egg")
-- through the game's own item use
do
  local p = make(KADABRA)
  session.party = { p }
  Bag.add(session.bag, byId.TIMID_MINT.index, 1)
  local ok, kind = use("TIMID_MINT", p)
  T.eq(Core.mint(p), 10, "used from the Bag (" .. tostring(ok) .. ", " .. tostring(kind) .. ")")
  T.check(not Bag.has(session.bag, byId.TIMID_MINT.index, 1), "and used up")
  session.party = {}
end
T.eq(G.ableWith(byId.TIMID_MINT.index, make(KADABRA)), true, "ABLE")
T.eq(G.ableWith(byId.BOTTLE_CAP.index, make(KADABRA, { level = 10 })), false, "NOT ABLE")
T.eq(G.ableWith(byId.HEAL_BALL.index, m), nil, "a Ball is none of the party screen's")

-- ------------------------------------------------------------------ the Balls
local function foe(species, extra)
  local b = { species = species, mon = { species = species, level = 20, hp = 40, maxHp = 40 } }
  for k, v in pairs(extra or {}) do b[k] = v end
  return b
end
local function mult(id, b, st) return Catching.ballMultiplier(byId[id].index, b or foe(19), st or { turn = 3 }, session) end
for _, it in ipairs(rows) do
  if it.kind == "ball" then
    T.check(Catching.isBall(it.index), it.id .. " is a Ball")
    T.eq(ItemsData.pocketOf(it.index), "POKE_BALLS", it.id .. " is in the Balls pocket")
  end
end
hour = 12
T.eq(mult("HEAL_BALL"), 10, "Heal Ball x1")
T.eq(mult("DUSK_BALL"), 10, "Dusk Ball x1 by day")
T.eq(mult("DUSK_BALL", nil, { turn = 3, terrain = "cave" }), 30, "x3 in a cave")
hour = 23
T.eq(mult("DUSK_BALL"), 30, "x3 at night")
hour = 12
T.eq(mult("QUICK_BALL"), 10, "Quick Ball x1 later on")
T.eq(mult("QUICK_BALL", nil, { turn = 1 }), 50, "x5 on the first turn")
T.eq(mult("DREAM_BALL"), 10, "Dream Ball x1")
T.eq(mult("DREAM_BALL", foe(19, { status = "SLP" })), 40, "x4 on a sleeping one")
T.eq(mult("BEAST_BALL"), 1, "Beast Ball x0.1")
T.eq(mult("BEAST_BALL", foe(Pokemon.speciesFromNational(793))), 50, "x5 on Nihilego")
T.eq(Catching.ballMultiplier(2, foe(19), { turn = 1 }, session), 20, "an Ultra Ball is untouched")
do
  local caught = { mon = make(19, { hp = 3, status = "PSN", pp = { 1 } }), ballId = byId.HEAL_BALL.index }
  run.loader.events:emit("pokemon.caught", caught)
  T.eq(caught.mon.hp, caught.mon.maxHp, "a Heal Ball heals")
  T.eq(caught.mon.status, nil, "its status")
  T.eq(caught.mon.pp[1], 35, "its PP")
  local BallOpen = require("src.core.game3.battle.ball_open")
  T.eq(BallOpen.ballIdForItem(4), 0, "a Poke Ball's picture is the cart's")
  local okS = pcall(BallOpen.start, "enemy", 100, 50, byId.BEAST_BALL.index)
  T.check(okS, "it opens with a burst")
  for _, t in ipairs(BallOpen._tasks) do T.check((t.ballId or 0) <= 11, "the burst is one of the cart's") end
  BallOpen.reset()
end

-- ------------------------------------------------------------------ the Charms
local C = G.charms
local Charms = H.module("src/charms.lua")
T.eq(C.count(), 0, "nothing caught yet")
T.check(not C.has("EXP_CHARM"), "no Charm yet")
local function catch(n)
  for d = 1, n do local s = Pokemon.speciesFromNational(d); if s then Dex.setCaught(session.dex, s) end end
end
catch(150)
T.eq(C.count(), 150, "150 caught")
local Message = require("src.ui.game3.message")
local Field = require("src.core.game3.field")
Field.locked = false
local shown
local realShow = Message.show
Message.show = function(text) shown = text return Message end
C.markDirty()
local got = C.tell()
T.eq(got and got.id, "EXP_CHARM", "the Exp. Charm at 150")
T.check(shown and shown:find("EXP. CHARM", 1, true) ~= nil, "with a line: " .. tostring(shown))
T.check(C.has("EXP_CHARM"), "it is in the Bag")
T.eq(C.tell(), nil, "once")
catch(1025)
C.markDirty()
local order = {}
for _ = 1, 4 do local it = C.tell(); order[#order + 1] = it and it.id end
T.eq(table.concat(order, " "), "CATCHING_CHARM OVAL_CHARM SHINY_CHARM", "the others, one a step")
Message.show = realShow
T.eq(Catching.ballMultiplier(4, foe(19), { turn = 3 }, session), 12, "Catching Charm x1.2")
T.eq(Catching.ballMultiplier(1, foe(19), { turn = 3 }, session), 255, "a Master Ball stays one")
T.eq(require("src.mods.Runtime").call("exp.gain", function() return 100 end, {}), 150, "Exp. Charm x1.5")
local function compat(v) return require("src.mods.Runtime").call("breeding.compatibility", function() return v end, {}) end
T.eq(compat(51), 128, "Oval Charm: one step up")
T.eq(compat(0), 0, "a pair that cannot breed still cannot")
do
  local bit = require("bit")
  local function bxor(a, b) return bit.bxor(a, b) % 65536 end
  local n = 0
  for i = 1, 200 do
    local p = (i * 2654435761) % 4294967296
    local q = Charms.shinyPersonality(p, 12345, 54321, bxor, function() return 1 + i % 8 end)
    T.check(Pokemon.isShiny({ personality = q, otId = 12345, otSecretId = 54321 }) and q % 65536 == p % 65536, "shiny, same low half")
    if q % 25 == p % 25 then n = n + 1 end
  end
  T.check(n > 30, "the nature is kept where it can be (" .. n .. " of 200)")
  -- a wild battle: the Pokemon handed to Battle.start
  local Battle = require("src.core.game3.battle")
  local hub = rawget(Battle, "__ndxCharms")
  local realLuck = C.luck
  local foeRow = { species = 19, level = 3, personality = 1000 }
  local o = { wild = true, foe = foeRow, session = session }
  for _ = 1, 60000 do hub.wild(o); if o.foe ~= foeRow then break end end
  T.check(o.foe ~= foeRow, "sooner or later the Shiny Charm finds one")
  T.eq(foeRow.personality, 1000, "the caller's table is not written")
  T.check(Pokemon.isShiny({ personality = o.foe.personality, otId = 12345, otSecretId = 54321 }), "and it is shiny")
  local roamer = { wild = true, session = session, foe = { species = 19, level = 3, personality = 1000, roamer = true } }
  local before = roamer.foe
  for _ = 1, 20000 do hub.wild(roamer) end
  T.check(roamer.foe == before, "a roamer is left alone")
  T.check(realLuck ~= nil, "")
  -- a mod that rolls its own as it shows one
  local tries = run.loader.exports.national_dex_gen3.shinyTries
  T.eq(tries(), 2, "two more tries with the Charm")
  local rolled = { wild = true, session = session, foe = { species = 19, level = 3, personality = 1000, shinyRolled = true } }
  before = rolled.foe
  for _ = 1, 60000 do hub.wild(rolled) end
  T.check(rolled.foe == before, "then none at the battle's start")
end

-- ------------------------------------------------------------------ wild items, Pickup
T.check(G.wild > 120, "newer species hold items in the wild (" .. tostring(G.wild) .. ")")
do
  local meta = Pokemon.speciesMeta(Pokemon.speciesFromNational(415))
  T.eq(meta.itemCommon, 1505, "Combee: Honey")
  local munch = Pokemon.speciesMeta(Pokemon.speciesFromNational(446))
  T.eq(munch.itemCommon, munch.itemRare, "Munchlax always")
  T.eq(ItemsData.toNumericId("LEFTOVERS"), munch.itemCommon, "Leftovers")
  local Prize = require("src.core.game3.battle.prize")
  local p = make(52, { level = 60 })
  p.abilityId, p.ability = Prize.ABILITY_PICKUP, Prize.ABILITY_PICKUP
  local calls = 0
  -- (the cart's own find fails on its first roll; then ours lands)
  Prize.pickup({ p }, function() calls = calls + 1; return calls == 1 and 1 or 100 end, {})
  T.eq(p.item, byId.BOTTLE_CAP.index, "Pickup finds a Bottle Cap")
end
T.finish("national_dex_gen3 training items (" .. GAME .. ")")
