-- Standalone: luajit mods/national_dex_gen3/tests/modern_rules_test.lua [game] (from the gen1recomp
-- root; needs that cart imported, FireRed by default).
--
-- The Modern Rules option on FireRed to Emerald (src/modern_rules.lua): every rule is asked three
-- times through the battle engine's own functions: off (the game's rule), on (today's), and on in a
-- link battle (the game's again).
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
local Moves = require("src.core.game3.battle.moves")
data.gen3Moves = Moves
local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
run.loader.modOptions.national_dex_gen3 = {}
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
run.loader.events:emit("game.ready", {})

local Adapter = require("src.core.game3.battle.adapter")
local Ab = require("src.core.game3.battle.abilities")
local State = require("src.core.game3.battle.state")
local Engine = require("src.core.game3.battle.engine")
local Battle = require("src.core.game3.battle")
local Rules = require("src.core.game3.battle.rules")
local Damage = require("src.core.game3.battle.damage")
local Residuals = require("src.core.game3.battle.residuals")
local RealAbilities = Ab.__ndxMoreHub and Ab.__ndxMoreHub.C and Ab.__ndxMoreHub.C.RA
local said = {}
Adapter.textSink = function(id) said[#said + 1] = id return id end
local function heard(id)
  for _, s in ipairs(said) do if s == id then return true end end
  return false
end

local function setOption(on)
  run.loader.modOptions.national_dex_gen3.modern_rules = on
  run.loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "modern_rules", value = on })
end

local PIKACHU, PIDGEY, GASTLY, GEODUDE, ODDISH, MEWTWO, EKANS = 25, 16, 92, 74, 43, 150, 23
local TACKLE, THUNDER_WAVE, SLEEP_POWDER, TOXIC, EXPLOSION, WATER_GUN, BODY_SLAM, MEAN_LOOK = 33, 86, 79, 92, 153, 55, 34, 212
local Pokemon = require("src.core.game3.pokemon")
local function mon(species, extra)
  local m = { species = species, level = 50, hp = 160, maxHp = 160, moves = { 33 }, pp = { 35 },
              attack = 100, defense = 100, spAtk = 100, spDef = 100, speed = 100, personality = 0 }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end
local LINK = false
-- every roll answers through `pick(lo, hi)` (nil: the low end)
local function battle(p, f, pick, extra)
  local opts = { wild = true, playerParty = { p or mon(MEWTWO) }, foeMon = f or mon(PIDGEY) }
  local st = State.new(opts)
  st.turn = 2
  if LINK then st.link = true end
  for k, v in pairs(extra or {}) do st[k] = v end
  st.rng = function(lo, hi) return pick and pick(lo, hi) or lo end
  local ad = Adapter.new(st, function() end)
  Battle._adapter = ad
  said = {}
  return st, ad
end
local function use(st, ad, id, user, target)
  return Engine.resolveMove(user or st.player, target or st.enemy, id, 1, ad, st, {})
end

-- may it leave? (Ruby and Sapphire's refusals need text a headless run hasn't loaded: a refusal too)
local function may(name, st, ad)
  local ok, can = pcall(Engine[name], st, ad, st.player)
  if ok then return can end
  if tostring(can):find("ROM text", 1, true) then return false end
  error(can, 0)
end

-- one question, three answers
local function rule(label, ask, game, today)
  setOption(false); LINK = false
  local off = ask()
  setOption(true)
  local on = ask()
  LINK = true
  local link = ask()
  LINK = false
  if type(game) == "function" then
    T.check(game(off), label .. ": the game's rule when off (" .. tostring(off) .. ")")
    T.check(today(on, off), label .. ": today's when on (" .. tostring(off) .. " -> " .. tostring(on) .. ")")
  else
    T.eq(off, game, label .. ": the game's rule when off")
    T.eq(on, today, label .. ": today's when on")
  end
  T.eq(link, off, label .. ": the game's in a link battle")
end

T.eq(run.loader.modOptions.national_dex_gen3.modern_rules, nil, "the option is off until it is turned on")

-- ------- critical hits: how many answers are possible, and what one is worth
for stage, want in pairs({ [0] = { 16, 24 }, [1] = { 8, 8 }, [2] = { 4, 2 } }) do
  rule("critical hits at stage " .. stage, function()
    local st, ad = battle()
    local top = 0
    Rules.crit.roll({ focusEnergy = stage == 2 or nil }, { effect = 0 }, stage == 1, function(_, hi) top = hi return 0 end, st)
    return top + 1
  end, want[1], want[2])
end
do
  local st = State.new({ wild = true, playerParty = { mon(MEWTWO) }, foeMon = mon(PIDGEY) })
  setOption(true)
  T.eq(Rules.crit.roll({ focusEnergy = true }, { effect = 0 }, true, function(_, hi) return hi end, st), true,
    "three stages always crit today")
end
local function dmg(num, p, f, o, extra)
  local st, ad = battle(p, f, nil, extra)
  local q = { adapter = ad, st = st, noRandom = true, forceCrit = false }
  for k, v in pairs(o or {}) do q[k] = v end
  return (Damage.calc(st.player, st.enemy, Moves.get(num), q))
end
setOption(false)
local plain = dmg(TACKLE)
rule("a critical hit's damage", function() return dmg(TACKLE, nil, nil, { forceCrit = true }) end,
  plain * 2, math.floor(plain * 3 / 2))
for _, n in ipairs({ TACKLE, WATER_GUN, EXPLOSION }) do
  setOption(true)
  local d = dmg(n, nil, nil, { forceCrit = true })
  T.eq(d, math.floor(d), "damage is a whole number (" .. n .. ")")
end

-- ------- the rest of the damage formula
rule("Explosion", function() return dmg(EXPLOSION) end, function(v) return v > 0 end,
  function(on, off) return math.abs(on * 2 - off) <= 6 and on < off end)
rule("Water Gun on a Rock type in a sandstorm",
  function() return dmg(WATER_GUN, nil, mon(GEODUDE), { weather = "SAND" }) end,
  function(v) return v > 0 end, function(on, off) return on < off and on > off / 2 end)
rule("Water Gun on a Rock type in clear weather", function() return dmg(WATER_GUN, nil, mon(GEODUDE)) end,
  function(v) return v > 0 end, function(on, off) return on == off end)
rule("Tackle on a Rock type in a sandstorm (physical)",
  function() return dmg(TACKLE, nil, mon(GEODUDE), { weather = "SAND" }) end,
  function(v) return v > 0 end, function(on, off) return on == off end)
rule("a spread move", function() return dmg(TACKLE, nil, nil, { spread = true }) end,
  function(v) return v < plain and v >= math.floor(plain / 2) end,
  function(on, off) return on > off and on < plain and math.abs(on - plain * 3 / 4) <= 2 end)

-- ------- status problems
rule("burn", function()
  local st, ad = battle(mon(MEWTWO, { status = "BRN" }))
  st.player.status = "BRN"
  Residuals.runTurn(ad)
  return 160 - ad:hp(st.player)
end, 20, 10)
rule("poison (the same on every game)", function()
  local st, ad = battle(mon(MEWTWO, { status = "PSN" }))
  st.player.status = "PSN"
  Residuals.runTurn(ad)
  return 160 - ad:hp(st.player)
end, 20, 20)
if RealAbilities and RealAbilities.effectiveSpeed then
  rule("paralysis and Speed", function()
    local st, ad = battle(mon(MEWTWO, { status = "PAR" }))
    st.player.status = "PAR"
    return math.floor((RealAbilities.effectiveSpeed(ad, st.player)))
  end, 25, 50)
end
rule("Thunder Wave on an Electric type", function()
  local st, ad = battle(nil, mon(PIKACHU, { ability = 0 }))
  use(st, ad, THUNDER_WAVE)
  return tostring(ad:status(st.enemy)) .. "/" .. tostring(heard("STRINGID_ITDOESNTAFFECT"))
end, "PAR/false", "nil/true")
rule("Body Slam's paralysis on an Electric type", function()
  local st, ad = battle(nil, mon(PIKACHU, { ability = 0 }))
  use(st, ad, BODY_SLAM)
  return tostring(ad:status(st.enemy))
end, "PAR", "nil")
rule("Thunder Wave on a Flying type (the same)", function()
  local st, ad = battle()
  use(st, ad, THUNDER_WAVE)
  return tostring(ad:status(st.enemy))
end, "PAR", "PAR")
rule("Static on an Electric type", function()
  local st, ad = battle(mon(PIKACHU), mon(PIKACHU))
  return tostring(Ab.applyStatus(ad, st.enemy, st.player, "PAR", false) and ad:status(st.player) or nil)
end, "PAR", "nil")
rule("Sleep Powder on a Grass type", function()
  local st, ad = battle(nil, mon(ODDISH, { ability = 0 }))
  use(st, ad, SLEEP_POWDER)
  return tostring(ad:status(st.enemy)) .. "/" .. tostring(heard("STRINGID_ITDOESNTAFFECT"))
end, "SLP/false", "nil/true")
rule("Sleep Powder on anything else (the same)", function()
  local st, ad = battle()
  use(st, ad, SLEEP_POWDER)
  return tostring(ad:status(st.enemy))
end, "SLP", "SLP")
rule("the longest sleep (the counter: one more than the turns)", function()
  local _, ad = battle(nil, nil, function(_, hi) return hi end)
  return ad:rollSleepTurns()
end, 5, 4)
rule("the shortest sleep", function()
  local _, ad = battle()
  return ad:rollSleepTurns()
end, 2, 2)
-- confusion: the range its roll is asked over, and only that one
local function confused(value)
  return function()
    local asked
    local st, ad = battle(nil, nil, function(lo, hi)
      if lo == 0 and (hi == 1 or hi == 2) and not asked then asked = hi return math.min(value, hi) end
      return hi
    end)
    st.player.confusionTurns = 4
    use(st, ad, TACKLE)
    return tostring(asked) .. "/" .. tostring(ad:hp(st.player) < 160)
  end
end
rule("confusion, the roll at 0: it hits itself", confused(0), "1/true", "2/true")
rule("confusion, the roll at its top: it attacks", confused(2), "1/false", "2/false")
do
  setOption(true)
  local st, ad = battle()
  local tops = {}
  st.rng = function(_, hi) tops[#tops + 1] = hi return 0 end
  ad:playAnim("status", "CONFUSION", st.enemy, st.enemy)      -- how a Pokemon becomes confused
  ad:rng()(0, 1)
  T.eq(tops[1], 1, "becoming confused leaves the next roll alone")
end

-- ------- Toxic, Ghost types, binding moves
rule("Toxic from a Poison type with the worst roll", function()
  local st, ad = battle(mon(EKANS), nil, function(lo, hi) if lo == 1 and hi == 100 then return 100 end return lo end)
  use(st, ad, TOXIC)
  return tostring(ad:status(st.enemy))
end, "nil", "TOX")
rule("Toxic from anything else (the same)", function()
  local st, ad = battle(nil, nil, function(lo, hi) if lo == 1 and hi == 100 then return 100 end return lo end)
  use(st, ad, TOXIC)
  return tostring(ad:status(st.enemy))
end, "nil", "nil")
for _, trap in ipairs({ "expTrapped", "escapePrevention", "expIngrain" }) do
  rule("a Ghost held by " .. trap, function()
    local st, ad = battle(mon(GASTLY))
    st.player[trap] = true
    local can = may("canSwitch", st, ad)
    T.eq(st.player[trap], true, "the trap is still there afterwards")
    return can
  end, false, true)
end
rule("a Ghost and Shadow Tag", function()
  local st, ad = battle(mon(GASTLY, { ability = 0 }), mon(PIDGEY, { ability = "SHADOW_TAG" }))
  st.enemy.ability = "SHADOW_TAG"
  return may("canSwitch", st, ad)
end, false, true)
rule("anything else and Shadow Tag (the same)", function()
  local st, ad = battle(nil, mon(PIDGEY, { ability = "SHADOW_TAG" }))
  st.enemy.ability = "SHADOW_TAG"
  return may("canSwitch", st, ad)
end, false, false)
setOption(false)
do
  setOption(true)
  local st, ad = battle(mon(GASTLY))
  st.player.expTrapped = true
  T.eq(may("canRun", st, ad), true, "a held Ghost may run from a wild battle")
  st.wild = false
  T.eq(may("canRun", st, ad), false, "but not from a trainer's")
  local st2, ad2 = battle(mon(GASTLY, { speed = 1 }), mon(PIDGEY, { speed = 500 }))
  T.eq((Engine.tryFlee(st2, ad2, st2.player)), true, "and always gets away")
  setOption(false)
  local st3, ad3 = battle(mon(GASTLY, { speed = 1 }), mon(PIDGEY, { speed = 500 }), function(_, hi) return hi end)
  T.eq((Engine.tryFlee(st3, ad3, st3.player)), false, "(a slow one doesn't by the game's rule)")
end
rule("Wrap's damage a turn", function()
  local st, ad = battle()
  st.enemy.expTrapTurns, st.enemy.expTrapMove, st.enemy.expTrapSource = 4, 35, st.player
  Residuals.runTurn(ad)
  return 160 - ad:hp(st.enemy)
end, 10, 20)

-- ------- weather from an ability
for _, w in ipairs({ { "DRIZZLE", "RAIN" }, { "SAND_STREAM", "SAND" }, { "DROUGHT", "SUN" }, { "SNOW_WARNING", "HAIL" } }) do
  rule(w[1], function()
    local st, ad = battle(mon(MEWTWO, { ability = w[1] }))
    Ab.switchIn(ad, st.player)
    return tostring(st.weather) .. "/" .. tostring(st.weatherTurns)
  end, w[2] .. "/0", w[2] .. "/5")
end
rule("DRIZZLE with a Damp Rock", function()
  local rows = run.loader.exports.national_dex_gen3._held.state
  local index
  for _, r in pairs(rows.rows or rows.registered or {}) do
    if type(r) == "table" and (r.id == "DAMP_ROCK" or r.slug == "damp-rock") then index = r.index end
  end
  local st, ad = battle(mon(MEWTWO, { ability = "DRIZZLE", item = index, heldItem = index }))
  if not index then return "no item" end
  st.player.item = index
  Ab.switchIn(ad, st.player)
  return tostring(st.weather) .. "/" .. tostring(st.weatherTurns)
end, "RAIN/0", "RAIN/8")
do
  setOption(true)
  local st, ad = battle(mon(MEWTWO, { ability = "DRIZZLE" }))
  Ab.switchIn(ad, st.player)
  st.weatherTurns = 2
  said = {}
  Ab.switchIn(ad, st.player)
  T.eq(st.weatherTurns, 2, "Drizzle in the rain starts nothing over")
  T.eq(#said, 0, "and says nothing")
  for _ = 1, 2 do Residuals.runTurn(ad) end
  T.eq(st.weather, nil, "the rain stops when its turns are up")
end

T.finish("modern rules, " .. GAME)
