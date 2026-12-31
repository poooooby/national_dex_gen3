-- Standalone: luajit mods/national_dex_gen3/tests/ds_settings_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Modern Rules (src/gen4/modern_rules.lua), Move Updates, National Dex and the WOOBLEDEX row (src/gen4/settings.lua) on
-- the DS games: each off by default, what it changes while on, and that the game is itself again once it is off.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
local loader = game.mods

local function set(key, value)
  loader.modOptions.national_dex_gen3 = loader.modOptions.national_dex_gen3 or {}
  loader.modOptions.national_dex_gen3[key] = value
  loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = key, value = value })
end
local Rules = require(FIVE and "src.core.game5.battle.Rules" or "src.core.game4.battle.Rules")
local TACKLE, SPLASH, TWAVE, SPORE, WILL, TOXIC, WRAP, CONFUSE, SURF = 33, 150, 86, 147, 261, 92, 35, 109, 57
local SNORLAX, PIKACHU, VENUSAUR, GENGAR, GOLBAT = 143, 25, 3, 94, 42
local function duel(mine, theirs, opts)
  for _, rows in ipairs({ mine, theirs }) do for _, row in ipairs(rows) do row.item = row.item or 0 end end
  return H.duel(FIVE and game or game.cart, mine, theirs, opts)
end
local function mine(b) return FIVE and b.hero or b.ally end
local BURN, PARALYSIS, SLEEP = FIVE and 4 or "burn", FIVE and 1 or "paralyze", FIVE and 2 or "sleep"

-- ------- Modern Rules
local function burned()
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon = mine(b)
  mon.status = BURN
  local hp = mon.hp
  H.turn(b, 1, 1)
  return hp - mon.hp, mon.maxHp
end
local function status(move, foe)
  local b = duel({ { SNORLAX, 50, { move } } }, { { foe, 50, { SPLASH } } })
  if FIVE then b.foe.ability = 1 else b.foe.ability = 0 end
  H.turn(b, 1, 1)
  return b.foe.status, table.concat(b.said, " | "), b
end
local function speed()
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon = mine(b)
  local function now()
    if FIVE then return Rules.stat(b, mon, 4) end
    return require("src.core.game4.battle.Order").speed(b, mon)
  end
  local full = now()
  mon.status = PARALYSIS
  return now(), full
end
local function held()
  local b = duel({ { GENGAR, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon = mine(b)
  if FIVE then b.stages[mon].trapper = b.foe return Rules.trapped(b, mon) and true or false end
  mon.volatile.trapped = true
  return (Rules.trappedBy(mon, b.foe, false))
end
local function weather()
  local b = duel({ { SNORLAX, 50, { SPLASH } }, { 382, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  if not FIVE then b.player.party[2].ability = 2 end
  H.swap(b, 2)
  return b.weather, FIVE and b.weatherTurns or not FIVE and b.field.weatherTurns or nil
end
local function wrapped()
  local b = duel({ { SNORLAX, 50, { WRAP } } }, { { SNORLAX, 50, { SPLASH } } })
  local hp = b.foe.hp
  local at
  if FIVE then b.stages[b.foe].boundBy, b.stages[b.foe].bind, at = b.hero, 4, hp
  else b.foe.volatile.wrap, b.foe.volatile.wrapMove, b.foe.volatile.wrapper, at = 4, WRAP, b.ally, hp end
  mine(b).moves[1] = FIVE and { id = SPLASH, pp = 5 } or b.foe.moves[1]
  if not FIVE then b.moves = b.ally.moves; b.ally.pp[b.foe.moves[1].key] = 5 end
  H.turn(b, 1, 1)
  return at - b.foe.hp, b.foe.maxHp
end
-- how often, in a thousand tries
local function confusion()
  local b, hits, seed = nil, 0, 7
  local function roll(low, high)
    seed = seed * 48271 % 2147483647
    return low + seed % (high - low + 1)
  end
  b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } },
    { roll = roll, random = function(n) return roll(1, n) end })
  local mon = mine(b)
  for _ = 1, 1000 do
    mon.hp = mon.maxHp
    if FIVE then
      b.stages[mon].confused = 3
      local co = coroutine.create(function() return Rules.canAct(b, mon) end)
      while coroutine.status(co) ~= "dead" do assert(coroutine.resume(co)) end
    else
      mon.volatile.confused = 3
      Rules.statusCheck(mon, b.random, mon.moves[1], {}, b)
    end
    if mon.hp < mon.maxHp then hits = hits + 1 end
  end
  return hits
end
local function criticals()
  local seed, hits = 11, 0
  local function roll(low, high)
    seed = seed * 48271 % 2147483647
    return low + seed % (high - low + 1)
  end
  local b = duel({ { SNORLAX, 50, { TACKLE } } }, { { SNORLAX, 50, { SPLASH } } },
    { roll = roll, random = function(n) return roll(1, n) end })
  local Hooks = require("src.mods.DSHooks")
  local Damage = not FIVE and require("src.core.game4.battle.Damage")
  for _ = 1, 4800 do
    local hit
    if FIVE then
      hit = Hooks.crit(b, b.hero, b:move(TACKLE), false, function() return roll(1, 16) == 1 end)
      Rules.baseDamage(b, b.hero, b.foe, b:move(TACKLE), 1)
    else
      hit = Damage.critical({ user = b.ally, target = b.foe, move = b.ally.moves[1], random = b.random, battle = b, opts = { cart = b.cart } })
    end
    if hit then hits = hits + 1 end
  end
  return hits
end
local function near(n, want, by, what) T.check(math.abs(n - want) <= by, what .. " (" .. n .. ", about " .. want .. ")") end

local lost, full = burned()
T.eq(lost, math.floor(full / 8), "off: a burn takes an eighth")
T.eq(status(TWAVE, PIKACHU), PARALYSIS, "off: Thunder Wave paralyzes a Pikachu")
T.eq(status(SPORE, VENUSAUR), SLEEP, "off: Spore puts a Venusaur to sleep")
local slow, own = speed()
T.eq(slow, math.floor(own / 4), "off: paralysis quarters Speed")
T.eq(held(), true, "off: a Gengar is trapped")
local sky, turns = weather()
T.eq(tostring(sky) .. "/" .. tostring(turns), "rain/nil", "off: Drizzle's rain stays")
lost, full = wrapped()
T.eq(lost, math.floor(full / 16), "off: Wrap takes a sixteenth")
near(confusion(), 500, 60, "off: a confused one hurts itself half the time")
near(criticals(), 300, 60, "off: a critical hit is 1 in 16")

set("modern_rules", true)
lost, full = burned()
T.eq(lost, math.floor(full / 16), "on: a burn takes a sixteenth")
local ail, said = status(TWAVE, PIKACHU)
T.eq(ail, nil, "on: Thunder Wave does nothing to a Pikachu (" .. said .. ")")
T.eq(status(TWAVE, SNORLAX), PARALYSIS, "on: but to a Snorlax")
ail, said = status(SPORE, VENUSAUR)
T.eq(ail, nil, "on: Spore does nothing to a Venusaur (" .. said .. ")")
T.eq(status(SPORE, SNORLAX), SLEEP, "on: but to a Snorlax")
slow, own = speed()
T.eq(slow, math.floor(own / 2), "on: paralysis halves Speed")
T.eq(held(), false, "on: a Gengar can't be trapped")
sky, turns = weather()
T.eq(tostring(sky) .. "/" .. tostring((turns or 0) > 0 and turns <= 5), "rain/true", "on: Drizzle's rain ends (" .. tostring(turns) .. ")")
lost, full = wrapped()
T.eq(lost, FIVE and math.floor(full / 16) + math.floor(full / 8) - math.floor(full / 16) or math.floor(full / 8), "on: Wrap takes an eighth")
near(confusion(), 333, 60, "on: a confused one hurts itself a third of the time")
near(criticals(), 200, 50, "on: a critical hit is 1 in 24")
do -- a battle with another player keeps the game's
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon = mine(b)
  mon.status = PARALYSIS
  local function now() if FIVE then return Rules.stat(b, mon, 4) end return require("src.core.game4.battle.Order").speed(b, mon) end
  local half = now()
  b.duel = {}
  T.check(now() < half, "not in a battle with another player")
  b.duel = nil
end
set("modern_rules", false)
lost, full = burned()
T.eq(lost, math.floor(full / 8), "off again: an eighth")

-- ------- Move Updates
local function row(n)
  if FIVE then
    local m = game.battle.data:move(n)
    return m.power .. "/" .. m.accuracy .. "/" .. m.pp
  end
  local m = require("src.core.game4.battle.Data").move(game.cart, n, {})
  local kept = require("src.core.game4.battle.Estimate").move(game.cart, n)
  T.eq(kept.power, m.power, "the computer's record agrees")
  return m.power .. "/" .. m.accuracy .. "/" .. m.maxPP
end
local LEECH_LIFE, SURFS = 141, "95/100/15"
T.eq(row(SURF), SURFS, "off: Surf as the game has it")
local leech, one = row(LEECH_LIFE), row(12)
set("move_updates", true)
T.eq(row(SURF), "90/100/15", "on: Surf 90")
T.eq(row(LEECH_LIFE), "80/100/10", "on: Leech Life 80")
T.eq(row(TACKLE), "40/100/35", "on: Tackle 40")
T.eq(row(12), one, "on: Guillotine as it was")
T.eq(row(370), "120/100/5", "a later move with the same numbers stays")
set("move_updates", false)
T.eq(row(SURF), SURFS, "off again: Surf as the game has it")
T.eq(row(LEECH_LIFE), leech, "and Leech Life")

-- ------- National Dex
local Serializer = require("src.core.SaveSerializer")
local p = game.player or (FIVE and require("src.core.game5.Profile").new(GAME))
  or require("src.core.game4.Profile").new(0, "GOLD", GAME)
game.player = p
p.nationalDex = nil
loader.events:emit("map.entered", {})
local before = Serializer.encode(p)
T.eq(p.nationalDex, nil, "off: no National Pokedex")
set("unlock_national", true)
loader.events:emit("map.entered", {})
T.eq(p.nationalDex, true, "on: there it is")
T.eq(Serializer.encode(p), before, "and the save says nothing of it")
do -- the story asks for itself
  local answer
  if FIVE then
    require("src.core.game5.script.Commands")[0x01d1]({ g = game, word = function() return 1 end, write = function(_, _, v) answer = v == 1 end })
  else
    require("src.core.game4.field.ops.Common").ops[477].run({ p = p, set = function(_, _, v) answer = v and true or false end }, 2, 1)
  end
  T.eq(answer, false, "the story knows it hasn't given one yet")
end
set("unlock_national", false)
T.eq(p.nationalDex, nil, "off again: none")

-- ------- the row
do
  local Screens = require("src.mods.DSScreens")
  local pushed
  local host = { options = {}, stack = { push = function(_, page) pushed = page end } }
  local out = Screens.optionRows(game, { require("src.core.ds.ModSettings").row(game) })
  T.eq(#out, 2, "one row more in OPTIONS")
  T.eq(out[2].label .. " " .. out[2].value(host):gsub("%d+", "N"), "WOOBLEDEX N OPTIONS", "after MODS")
  out[2].activate(host)
  local seen = {}
  for _, r in ipairs(pushed and pushed.view or {}) do seen[tostring(r.id)] = true end
  T.check(seen["option:modern_rules"] and seen["option:type_hints"], "it opens our own page")
end

H.close(game)
T.eq(rawget(game.cart, "member"), nil, "and nothing is left on the cartridge")
T.eq(Rules.__ndxModern.on, nil, "nor in its battles")
T.finish("national_dex_gen3 " .. GAME .. " settings")
