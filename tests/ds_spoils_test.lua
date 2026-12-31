-- Standalone: luajit mods/national_dex_gen3/tests/ds_spoils_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- src/gen4/spoils.lua: the Destiny Knot and the Power items as on the other games, Black's Pickup and Honey Gather, and
-- Rayquaza's Dragon Ascent among its moves of today.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local Spoils = dofile("mods/national_dex_gen3/src/gen4/spoils.lua")
local KNOT, BRACER, WEIGHT = 280, 289, 294

-- ------- the rule
local function from(item, v) return { item = item, ivs = function() return v end } end
do
  local worst, best, sure, both = 6, 0, true, { false, false }
  for _ = 1, 400 do
    local ivs, own = Spoils.knot(from(KNOT, 40), from(BRACER, 50), math.random), 0
    for i = 1, 6 do
      if ivs[i] < 32 then own = own + 1 elseif ivs[i] == 40 then both[1] = true else both[2] = true end
    end
    worst, best = math.min(worst, own), math.max(best, own)
    if ivs[2] ~= 50 then sure = false end
  end
  T.eq(worst .. best, "11", "five of the six come from the parents")
  T.check(both[1] and both[2], "from either")
  T.check(sure, "a Power item's is certain")
end

local p
if FIVE then p = H.player(game)
else
  p = H.duel(game.cart, { { 155, 20, { 33 } } }, { { 16, 5, { 33 } } }).player
  game.player = p
end
local Hooks = require("src.mods.DSHooks")

-- ------- an Egg
local function parents(item)
  local a, b = { item = item, ivs = {} }, { item = 0, ivs = {} }
  for i = 1, 6 do a.ivs[i], b.ivs[i] = 30, 31 end
  return a, b
end
local function egg()
  local e
  if FIVE then
    e = game.battle.data:mon(504, 1, nil, nil, 77)
    e.egg = true
  else
    e = { species = 16, level = 1, egg = true, moves = { 33 }, pp = {}, pid = 77, ability = 0, ot = "Ethan", otId = 1 }
    p.party[2] = e
  end
  e.ivs = { 0, 0, 0, 0, 0, 0 }
  return e
end
local function passed(e) local n = 0 for i = 1, 6 do if e.ivs[i] >= 30 then n = n + 1 end end return n end
do
  local least = 6
  for _ = 1, 40 do
    local e = egg()
    Hooks.eggCreated(p, e, parents(KNOT))
    least = math.min(least, passed(e))
    if FIVE then T.eq(e.maxHp, game.battle.data:stat(e, 1), "its HP go with them") end
  end
  T.check(least >= 5, "five IVs of its parents (" .. least .. ")")
  local e = egg()
  Hooks.eggCreated(p, e, parents(0))
  T.eq(passed(e), 0, "the game's own way without it")
  Hooks.eggCreated(p, e)
  T.eq(passed(e), 0, "a gift has no parents")
end
if not FIVE then p.party[2] = nil end

-- ------- effort
if FIVE then
  local Rewards = require("src.core.game5.battle.Rewards")
  local function train(item, start, pokerus)
    local m = game.battle.data:mon(504, 50, nil, nil, 5)
    m.hp, m.item, m.evs, m.pokerus = m.maxHp, item, start, pokerus
    local was = m.maxHp
    local gained = Rewards.effort({ data = game.battle.data }, m, { id = 504 })
    return m, gained, m.maxHp - was
  end
  local plain = train(nil, nil)
  local m, gained = train(BRACER, nil)
  T.eq(m.evs[2] - (plain.evs and plain.evs[2] or 0), 8, "a Power Bracer adds 8")
  local sum = 0
  for i = 1, 6 do sum = sum + m.evs[i] end
  T.eq(gained, sum, "and says how much")
  T.eq(train(BRACER, { 0, 250, 0, 0, 0, 0 }).evs[2], 255, "255 is the most")
  local full = train(BRACER, { 252, 0, 252, 0, 0, 0 }).evs
  T.check(full[1] + full[2] + full[3] + full[4] + full[5] + full[6] <= 510, "510 for all")
  local w = train(WEIGHT, nil)
  T.eq(w.maxHp, game.battle.data:stat(w, 1), "the HP grow at once")
  T.eq(w.hp, w.maxHp, "and are there")
else
  local Roster = require("src.core.game4.battle.Roster")
  local function train(item, evs)
    local r = { species = 155, level = 50, item = item, evs = evs, moves = { 33 }, pid = 9 }
    Roster.train(game.cart, r, 16)
    return r.evs or { 0, 0, 0, 0, 0, 0 }
  end
  T.eq(train(BRACER)[2] - train(nil)[2], 8, "a Power Bracer adds 8")
  T.eq(train(WEIGHT)[1] - train(nil)[1], 8, "a Power Weight too")
  T.eq(train(BRACER, { 0, 250, 0, 0, 0, 0 })[2], 255, "255 is the most")
  local full = train(BRACER, { 252, 0, 252, 0, 0, 0 })
  T.check(full[1] + full[2] + full[3] + full[4] + full[5] + full[6] <= 510, "510 for all")
end

-- ------- what is found
if FIVE then
  local rolls
  local function dice() return table.remove(rolls, 1) end
  local function find(level, a, b) rolls = { a, b } return Spoils.found(level, dice) end
  T.eq(find(1, 2), nil, "most of the time nothing")
  T.eq(find(1, 1, 0), 17, "a Potion")
  T.eq(find(100, 1, 0), 28, "a Revive at Lv. 100")
  T.eq(find(100, 1, 97), 41, "a Max Elixir")
  T.eq(find(100, 1, 98), 537, "a Prism Scale")
  T.eq(find(100, 1, 99), 234, "Leftovers")
  T.eq(find(1, 1, 98), 92, "a Nugget early")
  T.eq(find(1, 1, 99), 77, "a Max Repel")
  local function mon(ability)
    local m = game.battle.data:mon(504, 100, nil, nil, 3)
    m.hp, m.ability, m.item = m.maxHp, ability, nil
    return m
  end
  local honey, picked, other, wrong = 0, 0, 0, 0
  for _ = 1, 200 do
    local a, b, c, d = mon(118), mon(53), mon(51), mon(53)
    d.egg = true
    p.party = { a, b, c, d }
    game.mods.events:emit("battle.ended", { battle = {}, result = "win" })
    if a.item == 94 then honey = honey + 1 elseif a.item then wrong = wrong + 1 end
    if b.item then picked = picked + 1 end
    if c.item or d.item then other = other + 1 end
  end
  T.check(honey > 60 and honey < 140, "half of the time at Lv. 100: " .. honey)
  T.check(picked > 4 and picked < 50, "one in ten: " .. picked)
  T.eq(other + wrong, 0, "and nobody else")
  local a = mon(118)
  a.item = 1
  p.party = { a }
  for _ = 1, 20 do game.mods.events:emit("battle.ended", { battle = {}, result = "win" }) end
  T.eq(a.item, 1, "what is held stays")
  a.item = nil
  for _ = 1, 20 do game.mods.events:emit("battle.ended", { battle = {}, result = "loss" }) end
  T.eq(a.item, nil, "only after a win")
  -- Cutiefly's own
  local X = game.mods.exports.national_dex_gen3
  local id
  for _, row in ipairs(X.listSpecies()) do if row.id == "CUTIEFLY" then id = row.slot or row.gen3Species or row.index end end
  T.check(id, "Cutiefly is there")
  local got = false
  for n = 1, 200 do
    local c = game.battle.data:mon(id, 100, nil, nil, n * 65536)
    p.party = { c }
    game.mods.events:emit("battle.ended", { battle = {}, result = "win" })
    if c.item == 94 then got = true end
  end
  T.check(got, "a Cutiefly finds Honey")
end

-- ------- Rayquaza
do
  local level
  if FIVE then
    local n = require("src.world.game5.Records").number(game, "move", "DRAGON_ASCENT")
    for _, row in ipairs(game.battle.data:personal(384).learn) do if row.id == n then level = row.level end end
  else
    for _, row in ipairs(require("src.core.game4.MoveList").learned(game.cart, 384)) do if row[2] == 620 then level = row[1] end end
  end
  T.eq(level, 1, "Rayquaza learns Dragon Ascent at once")
end
H.close(game)
T.finish("national_dex_gen3 DS spoils")
