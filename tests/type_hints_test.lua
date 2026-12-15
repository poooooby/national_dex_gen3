-- Standalone: luajit mods/national_dex_gen3/tests/type_hints_test.lua [game] (from the gen1recomp
-- root; needs that cart imported, FireRed by default).
--
-- Type Hints on FireRed to Emerald (src/effect_hint.lua): the number for a move against a foe (its
-- types as the battle has them, the type the move will have, this mod's own matchups), what says
-- nothing (status moves, fixed damage), no dice rolled and nothing given away; when the chip shows
-- (while a move or its target is picked), each foe its own in a double battle, the chip at the head
-- of the foe's Stat Hints, and OmniUI's foe cards and move cards through a stand-in of its API.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
local Moves = require("src.core.game3.battle.moves")
data.gen3Moves = Moves

-- a stand-in for the engine's HP boxes (they need a window), placed as it places them
local Healthbox = require("src.core.game3.battle.healthbox")
local Chrome = require("src.ui.game3.battle_chrome")
Chrome.drawDoublesBox = function() end
Chrome.drawEnemyBox = function() end
Chrome.drawPlayerBox = function() end
Healthbox.draw = function(side, battler)
  if not battler then return end
  if type(side) == "number" then
    local c = Healthbox.CENTERS[true][side]
    return Chrome.drawDoublesBox(side % 2 == 0, c.x - 32, c.y - 16)
  end
  local c = side == "player" and Healthbox.PLAYER_CENTER or Healthbox.ENEMY_CENTER
  if side == "player" then Chrome.drawPlayerBox(c.x - 32, c.y - 16) else Chrome.drawEnemyBox(c.x - 32, c.y - 16) end
end

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
run.loader.modOptions.national_dex_gen3 = {}
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
run.loader.events:emit("game.ready", {})

local EH = dofile("mods/national_dex_gen3/src/effect_hint.lua")
local SH = dofile("mods/national_dex_gen3/src/stat_hints.lua")
local Adapter = require("src.core.game3.battle.adapter")
local State = require("src.core.game3.battle.state")
local Battle = require("src.core.game3.battle")
local Ui = require("src.core.game3.battle.ui")
local Types = require("src.core.game3.battle.types")
local ID = Types.ID
local state = run.loader.exports and run.loader.exports.national_dex_gen3
  and run.loader.exports.national_dex_gen3._typeHints
if not state then
  for _, m in ipairs(run.loader.loaded or run.loader.mods or {}) do
    if type(m) == "table" and m.id == "national_dex_gen3" and m.exports then state = m.exports._typeHints end
  end
end
T.check(type(state) == "table" and type(state.forFoe) == "function", "Type Hints installed")

-- ------- the words
T.eq(table.concat({ EH.words(2), EH.words(4), EH.words(0.5), EH.words(0.25), EH.words(0) }, ","),
  "SUPER 2x,SUPER 4x,NOT VERY 0.5x,NOT VERY 0.25x,NO EFFECT", "the words")
T.eq(EH.words(1), nil, "an ordinary hit: no words")
T.eq(EH.words(nil), nil, "unknown: no words")
T.eq(select(2, EH.words(2)), true, "more: green"); T.eq(select(2, EH.words(0.5)), false, "less: red")
T.eq(select(2, EH.words(0)), nil, "none: grey")
T.eq(EH.tag(2), "2x", "a card's number"); T.eq(EH.tag(1), nil, "1x alone says nothing")
T.eq(EH.tag(2, 0.5), "2x / 0.5x", "two foes"); T.eq(EH.tag(2, 2), "2x", "both alike"); T.eq(EH.tag(1, 1), nil, "both 1x")
T.eq(EH.tag(nil, 0), "0x", "only the second foe standing"); T.eq(EH.tag(1, 0), "1x / 0x", "one it cannot hit")
for _, n in ipairs({ { 0, 0 }, { 1, 0.125 }, { 2, 0.25 }, { 5, 0.5 }, { 8, 1 }, { 10, 1 }, { 20, 2 }, { 40, 4 }, { 80, 8 } }) do
  T.eq(EH.fromTens(n[1]), n[2], "x10 " .. n[1])
end
local missing = {}
for _, w in pairs(EH.WORDS) do
  for i = 1, #w do if not SH.GLYPH[w:sub(i, i)] then missing[#missing + 1] = w:sub(i, i) end end
end
T.eq(table.concat(missing), "", "every letter has a glyph")
local widest = 0
for _, w in pairs(EH.WORDS) do widest = math.max(widest, SH.width(w)) end
T.check(widest <= 80, "the longest fits Red's row (" .. widest .. " px)")

-- ------- a battle
local function mon(species, moves, extra)
  local m = { species = species, level = 50, hp = 160, maxHp = 160, moves = moves or { 33 }, pp = { 35, 35, 35, 35 },
    attack = 100, defense = 100, spAtk = 100, spDef = 100, speed = 100, personality = 0,
    ivs = { hp = 31, attack = 31, defense = 31, speed = 31, spAtk = 31, spDef = 31 } }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end
local rolls = 0
local function battle(p, f)
  local st = State.new({ wild = true, playerParty = { p }, foeMon = f })
  st.turn = 1
  st.rng = function(lo) rolls = rolls + 1; return lo end
  local ad = Adapter.new(st, function() end)
  Battle._st, Battle._adapter = st, ad
  Ui._st, Ui._mode, Ui._swap, Ui._active, Ui._moveIndex, Ui._target = st, "moves", nil, 0, 1, nil
  return st, ad
end
local num = {}
for _, r in ipairs(dofile("mods/national_dex_gen3/data/moves.lua").moves or dofile("mods/national_dex_gen3/data/moves.lua")) do num[r.id] = r.index end
local GYARADOS, GASTLY, PIKACHU, GEODUDE, PIDGEY, MEWTWO = 130, 92, 25, 74, 16, 150
local TACKLE, THUNDERBOLT, GROWL, SURF, SEISMIC_TOSS, EARTHQUAKE, HIDDEN_POWER, FISSURE, THUNDER_WAVE, STRUGGLE, FUTURE_SIGHT =
  33, 85, 45, 57, 69, 89, 237, 90, 86, 165, 248
local function ask(move, foeSpecies, change, attacker)
  local st = battle(mon(attacker or MEWTWO, { move }), mon(foeSpecies))
  if change then change(st, st.player, st.enemy) end
  return (state.forFoe(st.enemy)), st
end
T.eq(ask(THUNDERBOLT, GYARADOS), "SUPER 4x", "Thunderbolt on Gyarados")
T.eq(ask(THUNDERBOLT, PIKACHU), "NOT VERY 0.5x", "Thunderbolt on Pikachu")
T.eq(ask(THUNDERBOLT, GEODUDE), "NO EFFECT", "Thunderbolt on Geodude")
T.eq(ask(SURF, GEODUDE), "SUPER 4x", "Surf on Geodude")
T.eq(ask(TACKLE, PIKACHU), nil, "Tackle on Pikachu: an ordinary hit")
T.eq(ask(TACKLE, GASTLY), "NO EFFECT", "Tackle on Gastly")
T.eq(ask(GROWL, GASTLY), nil, "a status move says nothing")
T.eq(ask(THUNDER_WAVE, GEODUDE), nil, "nor does Thunder Wave")
T.eq(ask(SEISMIC_TOSS, PIDGEY), nil, "fixed damage: no number")
T.eq(ask(SEISMIC_TOSS, GASTLY), "NO EFFECT", "but a type it cannot hit")
T.eq(ask(FISSURE, PIDGEY), "NO EFFECT", "a one-hit KO that cannot hit")
T.eq(ask(FISSURE, PIKACHU), nil, "and one that can")
T.eq(ask(STRUGGLE, GEODUDE), nil, "Struggle")
T.eq(ask(FUTURE_SIGHT, PIKACHU), nil, "Future Sight asks no types")
-- Levitate is not given away (Gastly: Ghost / Poison, Ground x2)
T.eq(ask(EARTHQUAKE, GASTLY), "SUPER 2x", "Levitate is not given away")
-- the types as the battle has them
T.eq(ask(THUNDERBOLT, GEODUDE, function(_, _, e) e.type1, e.type2 = ID.WATER, ID.WATER end), "SUPER 2x", "soaked: Water")
T.eq(ask(SURF, PIKACHU, function(_, _, e) e.__ndxType3 = ID.GRASS end), "NOT VERY 0.5x", "a third type counts")
T.eq(ask(TACKLE, GASTLY, function(_, _, e) e.expIdentified = true end), nil, "identified: Normal hits a Ghost")
-- the type the move will have
T.eq(ask(HIDDEN_POWER, MEWTWO), "SUPER 2x", "Hidden Power by its own type: Dark (all 31) on Mewtwo")
if num.FREEZE_DRY then T.eq(ask(num.FREEZE_DRY, GYARADOS), "SUPER 4x", "Freeze-Dry on Water / Flying") end
if num.FLYING_PRESS then T.eq(ask(num.FLYING_PRESS, PIKACHU), "NOT VERY 0.5x", "Flying Press counts Flying") end
T.eq(ask(TACKLE, GEODUDE, function(_, p) p.__ndxElectrified = 1 end), "NO EFFECT", "electrified: Tackle is Electric")
-- no dice, nothing left behind
T.eq(rolls, 0, "the battle's dice are never rolled")
do
  local _, st = ask(THUNDERBOLT, GYARADOS)
  T.eq(rawget(Battle._adapter, "roll") ~= nil, rawget(Adapter.new(st, function() end), "roll") ~= nil, "the adapter's own dice are back")
  T.eq(st.enemy.mon.hp, 160, "the foe is untouched")
end
if num.FICKLE_BEAM then ask(num.FICKLE_BEAM, PIKACHU); T.eq(rolls, 0, "nor for Fickle Beam") end

-- asked once, then kept; again when the foe's types change
do
  local _, st = ask(THUNDERBOLT, GYARADOS)
  local Damage = require("src.core.game3.battle.damage")
  local calc, n = Damage.calc, 0
  Damage.calc = function(...) n = n + 1; return calc(...) end
  for _ = 1, 10 do state.forFoe(st.enemy) end
  T.eq(n, 0, "kept from frame to frame")
  st.enemy.type1, st.enemy.type2 = ID.GROUND, ID.GROUND
  T.eq((state.forFoe(st.enemy)), "NO EFFECT", "the foe's new type")
  T.eq(n, 1, "worked out once")
  state.forget(); state.forFoe(st.enemy)
  T.eq(n, 2, "an option's change asks again")
  Damage.calc = calc
end

-- ------- when it shows
do
  local _, st = ask(THUNDERBOLT, GYARADOS)
  for _, m in ipairs({ "none", "menu", "bag", "party", "selmsg" }) do
    Ui._mode = m
    T.eq(state.forFoe(st.enemy), nil, "not in mode " .. m)
  end
  Ui._mode = "moves"; Ui._swap = { cursor = 0 }
  T.eq(state.forFoe(st.enemy), nil, "not while moves are being swapped"); Ui._swap = nil
  T.eq(state.forFoe(st.player), nil, "not on your own Pokemon")
  st.player.mon.moves = { GROWL, THUNDERBOLT, 0, 0 }
  Ui._moveIndex = 2
  T.eq((state.forFoe(st.enemy)), "SUPER 4x", "by the cursor")
  Ui._moveIndex = 4
  T.eq(state.forFoe(st.enemy), nil, "an empty slot")
  T.eq(state.card(1), nil, "a card: the status move"); T.eq(state.card(2), "4x", "a card: the attack"); T.eq(state.card(3), nil, "a card: no move")
  Ui._moveIndex = 2
  st.enemy.mon.hp = 0
  T.eq(state.forFoe(st.enemy), nil, "not on a fainted foe"); st.enemy.mon.hp = 160

  -- doubles: each foe its own, while the target is picked too
  local foe2 = { mon = mon(GEODUDE), side = "enemy", type1 = ID.ROCK, type2 = ID.GROUND, stages = {} }
  local ally = { mon = mon(PIKACHU, { SURF }), side = "player", type1 = ID.ELECTRIC, type2 = ID.ELECTRIC, stages = {} }
  st.double = true
  st.battlers = { [0] = st.player, [1] = st.enemy, [2] = ally, [3] = foe2 }
  T.eq((state.forFoe(st.enemy)), "SUPER 4x", "doubles: the first foe"); T.eq((state.forFoe(foe2)), "NO EFFECT", "and the second")
  T.eq(state.card(2), "4x / 0x", "doubles: a card's two numbers")
  T.eq(state.forFoe(ally), nil, "nothing on your partner")
  Ui._mode, Ui._target = "target", { slot = 2, cursor = 3 }
  T.eq((state.forFoe(foe2)), "NO EFFECT", "while its target is picked")
  Ui._mode, Ui._target, Ui._active, Ui._moveIndex = "moves", nil, 2, 1
  T.eq((state.forFoe(foe2)), "SUPER 4x", "your partner's turn to pick")
  foe2.mon.hp = 0
  T.eq(state.card(1), "0.5x", "one foe left: one number")
end

-- ------- the chip by the box
local hints = Healthbox.__ndxStatHints
hints.hiWanted = function() return false end
local got
hints.drawChip = function(text, up, x, y, w, h, solid) got[#got + 1] = { text = text, up = up, x = x, y = y, solid = solid } end
local function draw(side, b) got = {}; Healthbox.draw(side, b); return got end
local function line(l) local o = {} for _, c in ipairs(l) do o[#o + 1] = c.text end return table.concat(o, ", ") end
do
  local _, st = ask(THUNDERBOLT, GYARADOS, function(_, p, e) e.stages, p.stages = { attack = 2 }, { speed = 1 } end)
  local d = draw("enemy", st.enemy)
  T.eq(line(d), "SUPER 4x, ATK 2x", "the foe's chips: the hint first")
  T.check(d[1].solid == true and d[1].up == true and not d[2].solid, "the hint is filled, the stat outlined")
  T.eq(line(draw("player", st.player)), "SPE 1.5x", "yours: no hint")
  Ui._mode = "menu"
  T.eq(line(draw("enemy", st.enemy)), "ATK 2x", "gone with the move list")
  Ui._mode = "moves"
  local on = hints.enabled
  hints.enabled = function() return false end
  T.eq(line(draw("enemy", st.enemy)), "SUPER 4x", "Stat Hints off: the hint alone")
  T.eq(line(draw("player", st.player)), "", "and nothing by yours")
  hints.enabled = on
  run.loader.modOptions.national_dex_gen3.type_hints = false
  run.loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "type_hints", value = false })
  T.eq(line(draw("enemy", st.enemy)), "ATK 2x", "Type Hints off: the stats alone")
  T.eq(state.card(1), nil, "and nothing on the cards")
  run.loader.modOptions.national_dex_gen3.type_hints = nil
  run.loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "type_hints" })
  T.eq(line(draw("enemy", st.enemy)), "SUPER 4x, ATK 2x", "on again (the default)")
  -- nothing made per frame
  draw("enemy", st.enemy)
  hints.drawChip = function() end
  for _ = 1, 50 do Healthbox.draw("enemy", st.enemy) end
  collectgarbage(); collectgarbage("stop")
  local before = collectgarbage("count")
  for _ = 1, 1000 do state.forFoe(st.enemy); state.card(1) end
  local after = collectgarbage("count")
  collectgarbage("restart")
  T.check(after - before < 32, ("no garbage (%.2f KB in 1000 frames)"):format(after - before))
end

-- ------- OmniUI
do
  local Omni = dofile("mods/national_dex_gen3/src/omni.lua")
  local TB = dofile("mods/national_dex_gen3/src/type_badges.lua")
  local badges, widgets, drawn = {}, {}, {}
  local api = { registerBattlerBadge = function(d) badges[#badges + 1] = d end,
    registerBattleWidget = function(d) widgets[#widgets + 1] = d end,
    Layout = { textWidth = function(t) return #t * 7 end, getContext = function() return {} end,
      drawBadge = function(x, y, text, o) drawn[#drawn + 1] = { x = x, y = y, text = text, fill = o.color, w = o.width } end } }
  love.graphics.getDimensions = function() return 1024, 768 end
  require("src.core.GameVersion").set(GAME)
  require("src.core.GameVersion").__ndxOmni3 = nil
  local function install() return Omni.install(api, { require = require, colors = TB.COLORS, chips = SH, hint = state }) end
  T.check(install(), "OmniUI: installs"); install()
  T.eq(#widgets, 1, "one widget, however often it installs")
  local _, st = ask(THUNDERBOLT, GYARADOS)
  st.player.mon.moves = { THUNDERBOLT, GROWL, TACKLE, SURF }
  for _, b in ipairs(badges) do if b.side == "enemy" then b.render({ active = true }, 12, 10, {}, 260, 62, st.enemy) end end
  T.eq(line(drawn), "SUPER 4x, WATER, FLYING", "the foe's card: the hint, then its types")
  T.eq(drawn[1].fill, SH.UP, "filled green")
  drawn = {}
  for _, b in ipairs(badges) do if b.side == "player" then b.render({ active = true }, 700, 500, {}, 260, 76, st.player) end end
  T.eq(line(drawn), "PSYCHIC", "your card: no hint")
  drawn = {}
  local rects = {}
  for i = 1, 4 do rects[i] = { x = i % 2 == 1 and 100 or 310, y = i <= 2 and 500 or 570, w = 200, h = 60 } end
  widgets[1].render({}, { moveRects = rects })
  T.eq(line(drawn), "4x, 0.5x", "the move cards: the two that differ")
  T.check(drawn[1].x + drawn[1].w == 100 + 200 - Omni.TAG_INSET and drawn[1].y == 500 - Omni.TAG_H / 2, "on the card's top right corner")
  T.check(drawn[2].x > 310 and drawn[2].y > 540, "the fourth on its own")
  drawn = {}
  widgets[1].render({}, { moveRects = {} }); widgets[1].render({}, nil); widgets[1].render({}, {})
  T.eq(#drawn, 0, "no cards: nothing")
end
Battle._st, Battle._adapter, Ui._mode = nil, nil, "none"
T.finish("national_dex_gen3 type hints (" .. GAME .. ")")
