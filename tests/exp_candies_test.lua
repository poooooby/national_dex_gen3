-- Standalone: luajit mods/national_dex_gen3/tests/exp_candies_test.lua [game] (from the gen1recomp
-- root; needs that cart imported, FireRed by default).
--
-- Exp. Candies (src/exp_candies.lua): the five items 950-954 and their item effect, used from the
-- Bag through the engine's own field-use path (ItemUse.useField -> the mod's item_effects record):
-- the Exp. given, the level and stats following the growth curve, HP rising with the max, the cap
-- at Lv 100, "failed" (and the candy kept) at Lv 100 or fainted, one pokemon.level_up per level, and
-- the Party menu's waiting steps (the module's local `pending`, seen through the PartyMenu.showMessage
-- wrap it installs: its levels reach LearnMove.beginQueue, its stats PartyMenu.showStatGrowth).
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
local ItemsData = require("src.core.game3.items_data")
data.gen3Items = ItemsData

-- the Party menu's calls the candy's steps make, stood in before game.ready so the module's
-- PartyMenu.showMessage wrap (ExpCandies.installMenu) wraps our stand-in
local PM = require("src.ui.game3.party_menu")
local LearnMove = require("src.core.game3.battle.learn_move")
local Evolution = require("src.core.game3.evolution")
local shown = {}             -- texts PartyMenu.showMessage was given (after the wrap)
local dismissers = {}        -- their onDismiss, as the wrap handed them on
local growth = nil           -- what PartyMenu.showStatGrowth was given
local queued = nil           -- what LearnMove.beginQueue was given
local finished = false       -- the steps reached the menu's own onDismiss
PM.showMessage = function(text, onDismiss)
  shown[#shown + 1] = text
  dismissers[#dismissers + 1] = onDismiss
end
PM.showStatGrowth = function(mon, oldStats, newStats, onDone)
  growth = { mon = mon, old = oldStats, new = newStats }
  if onDone then onDone() end
end
LearnMove.beginQueue = function(mon, levels, opts)
  queued = { mon = mon, levels = levels }
  return false                      -- nothing to learn: on to the evolution check
end
Evolution.levelTarget = function() return nil end

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
run.loader.events:emit("game.ready", {})

local levelUps = {}
run.loader.events:on("pokemon.level_up", function(ev) levelUps[#levelUps + 1] = ev end, 0, "test")

-- the items
local api = run.loader.exports and run.loader.exports.national_dex_gen3
local ids = api and api.expCandies or {}
local EXPECT = { EXP_CANDY_XS = 950, EXP_CANDY_S = 951, EXP_CANDY_M = 952, EXP_CANDY_L = 953, EXP_CANDY_XL = 954 }
for id, index in pairs(EXPECT) do
  T.eq(ids[id], index, "exports.expCandies." .. id)
  local info = ItemsData.info(index)
  T.check(info ~= nil and info.modEffect == id, id .. " is in this game's items with its effect ("
    .. tostring(info and info.modEffect) .. ")")
end
local ItemUse = require("src.core.game3.item_use")
T.check(ItemUse.modEffect(950) ~= nil, "the engine finds the XS candy's item effect")
T.eq(ItemUse.needsPartyTarget(950), true, "a candy asks for a Pokemon")
T.eq(PM._ndxCandy, true, "the Party menu wrap is installed")

-- a Pokemon, as the game keeps one
local Pokemon = require("src.core.game3.pokemon")
local SD = require("src.core.game3.summary_data")
local SPECIES = 1                                     -- Bulbasaur on every Gen 3 cart
local rate = Pokemon.growthRate(SPECIES)
local function expFor(level) return SD.expForLevel(rate, level) end
local function mon(level, extra)
  local m = { species = SPECIES, level = level, exp = expFor(level), personality = 0,
              ivs = { hp = 15, atk = 15, def = 15, spe = 15, spa = 15, spd = 15 },
              evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 }, item = 0, heldItem = 0 }
  Pokemon.applyStats(m)
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end
local function levelOf(exp)
  local lv = 1
  while lv < 100 and expFor(lv + 1) <= exp do lv = lv + 1 end
  return lv
end
local function statsMatch(m)
  local st = Pokemon.calcStats(SPECIES, m.level, m.ivs, m.evs, m.personality)
  return st.maxHp == m.maxHp and st.attack == m.attack and st.defense == m.defense
    and st.speed == m.speed and st.spAtk == m.spAtk and st.spDef == m.spDef
end

local Bag = require("src.core.game3.bag")
local function use(m, index)
  local bag = Bag.new()
  Bag.add(bag, index, 5)
  local session = { party = { m }, bag = bag }
  local ok, kind, text = ItemUse.useField(session, bag, index, 1)
  return ok, kind, text, Bag.get(bag, index)
end
local function reset()
  for i = #levelUps, 1, -1 do levelUps[i] = nil end
  for i = #shown, 1, -1 do shown[i] = nil; dismissers[i] = nil end
  growth, queued, finished = nil, nil, false
end
-- the Party menu shows the candy's words, then they are dismissed: the waiting steps run
local function dismissCandyWords()
  PM.showMessage("(the candy's words)", function() finished = true end)
  local d = dismissers[#dismissers]
  if d then d() end
end

-- XS on Lv 5: exactly +100 Exp., the level and stats from the growth curve
reset()
local a = mon(5)
local before = a.exp
local ok, kind, text, left = use(a, 950)
T.eq(ok, true, "XS on Lv 5: used")
T.eq(kind, "mod", "through the mod's effect")
T.eq(left, 4, "XS: one candy taken")
T.eq(a.exp, before + 100, "XS: +100 Exp. (" .. tostring(a.exp - before) .. ")")
T.check(text and text:find("100 Exp. Points!", 1, true) ~= nil, "XS: says 100 Exp. Points (" .. tostring(text) .. ")")
T.eq(a.level, levelOf(a.exp), "XS: the level the curve gives for " .. a.exp .. " Exp.")
T.check(statsMatch(a), "XS: stats are the new level's")
if a.level > 5 then
  T.eq(#levelUps, a.level - 5, "XS: one pokemon.level_up per level gained")
else
  T.eq(#levelUps, 0, "XS: no level gained, no pokemon.level_up")
end
dismissCandyWords()
T.eq(finished, true, "XS: the menu goes on after the words")

-- XL on Lv 99 (5,000 short of Lv 100): stops at Lv 100, the Exp. capped there
reset()
local b = mon(99)
b.exp = expFor(100) - 5000
T.eq(levelOf(b.exp), 99, "(5,000 short of Lv 100 is still Lv 99)")
ok, kind, text, left = use(b, 954)
T.eq(ok, true, "XL on Lv 99: used")
T.eq(b.level, 100, "XL: Lv 100")
T.eq(b.exp, expFor(100), "XL: Exp. capped at Lv 100's")
T.check(text and text:find("5000 Exp. Points!", 1, true) ~= nil, "XL: says only the 5000 given (" .. tostring(text) .. ")")
T.eq(left, 4, "XL: one candy taken")
T.eq(#levelUps, 1, "XL: one pokemon.level_up (to 100)")
T.eq(levelUps[1] and levelUps[1].level, 100, "XL: at Lv 100")
T.check(statsMatch(b), "XL: stats are Lv 100's")
dismissCandyWords()

-- Lv 100: "failed", nothing changed, the candy kept
reset()
local c = mon(100)
local cExp = c.exp
ok, kind, text, left = use(c, 954)
T.eq(ok, false, "Lv 100: no effect")
T.eq(kind, "noeffect", "Lv 100: the effect answers failed")
T.eq(left, 5, "Lv 100: the candy is kept")
T.eq(c.exp, cExp, "Lv 100: Exp. unchanged")
T.eq(c.level, 100, "Lv 100: level unchanged")
T.check(text and text:find("won't have any effect", 1, true) ~= nil, "Lv 100: says so (" .. tostring(text) .. ")")

-- fainted: "failed", nothing changed, the candy kept
reset()
local d = mon(30, { hp = 0 })
local dExp = d.exp
ok, kind, text, left = use(d, 950)
T.eq(ok, false, "fainted: no effect")
T.eq(left, 5, "fainted: the candy is kept")
T.eq(d.exp, dExp, "fainted: Exp. unchanged")
T.eq(d.level, 30, "fainted: level unchanged")
T.eq(d.hp, 0, "fainted: still fainted")
T.eq(#levelUps, 0, "fainted: no pokemon.level_up")

-- the menu wrap holds nothing after a failed use: words go straight to the menu
dismissCandyWords()
T.eq(growth, nil, "no steps wait after a failed use")
T.eq(finished, true, "the words dismiss as usual")

-- six levels from one candy, with its Exp. inside its level as the game keeps it. (No Gen 3 growth
-- curve lets one candy take a Lv 14 to exactly Lv 20 that way: Bulbasaur's Medium Slow gets an M
-- from Lv 13, at 1,575 of Lv 13's 1,261..1,611, to Lv 19's 4,575 .. Lv 20's 5,460)
reset()
local FROM, TO = 13, 19
local e = mon(FROM)
e.exp = math.max(expFor(FROM), expFor(TO) - 3000)
T.check(e.exp < expFor(FROM + 1), "(" .. e.exp .. " Exp. is still Lv " .. FROM .. ")")
e.hp = e.maxHp - 3                                   -- hurt: HP rises with the max
local oldHp, oldMax = e.hp, e.maxHp
local oldAtk = e.attack
ok, kind, text, left = use(e, 952)
T.eq(ok, true, "M on Lv 13: used")
T.eq(e.level, TO, "M: Lv 13 -> 19")
T.eq(e.exp, expFor(TO), "M: +3,000 Exp.")
T.eq(#levelUps, 6, "M: six pokemon.level_up")
local seq, via = {}, true
for i, ev in ipairs(levelUps) do
  seq[i] = tostring(ev.level)
  via = via and ev.via == "item" and ev.mon == e and ev.prevLevel == ev.level - 1
end
T.eq(table.concat(seq, ","), "14,15,16,17,18,19", "M: one per level, in order")
T.check(via, "M: each from an item, for this Pokemon")
T.check(e.maxHp > oldMax, "M: max HP rose (" .. oldMax .. " -> " .. e.maxHp .. ")")
T.eq(e.hp, oldHp + (e.maxHp - oldMax), "M: HP rose with the max")
T.check(e.attack > oldAtk and statsMatch(e), "M: stats are Lv 19's")
-- the waiting steps (the module's `pending`): run when the candy's words are dismissed
dismissCandyWords()
T.check(growth ~= nil and growth.mon == e, "M: the stat growth window for this Pokemon")
T.eq(growth and growth.old.maxHp, oldMax, "M: growth from the old max HP")
T.eq(growth and growth.new.maxHp, e.maxHp, "M: to the new max HP")
T.eq(queued and #queued.levels, 6, "M: pending.levels holds six levels")
T.eq(queued and table.concat(queued.levels, ","), "14,15,16,17,18,19", "M: the levels gained, for their moves")
T.eq(finished, true, "M: then the menu's own step")
-- taken once: the next words are plain
growth = nil
dismissCandyWords()
T.eq(growth, nil, "M: the steps run once")

-- a Lv 14 whose stored Exp. is already past its level (the effect counts from the larger of the
-- two): M takes it to Lv 20, six levels
reset()
local g = mon(14)
g.exp = expFor(20) - 3000
ok = use(g, 952)
T.check(ok and g.level == 20 and g.exp == expFor(20), "Exp. ahead of its level: Lv 14 -> 20 (" .. g.level .. ")")
T.eq(#levelUps, 6, "Lv 14 -> 20: six pokemon.level_up")
dismissCandyWords()
T.eq(queued and #queued.levels, 6, "Lv 14 -> 20: pending.levels holds six levels")

-- a full-HP Pokemon stays at full HP
reset()
local f = mon(14)
ok = use(f, 952)
T.check(ok and f.level > 14 and f.hp == f.maxHp, "full HP stays full (" .. f.hp .. "/" .. f.maxHp .. ")")
dismissCandyWords()

T.finish("national_dex_gen3 Exp. Candies (" .. GAME .. ")")
