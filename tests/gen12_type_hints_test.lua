-- Standalone: luajit mods/national_dex_gen3/tests/gen12_type_hints_test.lua [versions] (from the
-- gen1recomp root; every imported Gen 1 / Gen 2 cart by default).
--
-- Type Hints on Red to Crystal (src/gen12/effect_hint.lua): a move against the foe by this game's
-- chart with this mod's types, the type it will really have, what says nothing; when it shows; the
-- chip at the head of the foe's Stat Hints, and OmniUI's cards through a stand-in of its API. Also
-- Freeze-Dry's four times the damage on Water.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")
local Words = dofile("mods/national_dex_gen3/src/effect_hint.lua")
local SH = dofile("mods/national_dex_gen3/src/stat_hints.lua")

for _, version in ipairs(H.versions()) do
  local sim = H.sim(version)
  local gen, data = sim.gen, sim.data
  local state = sim.api and sim.api._typeHints
  local function eq(a, b, l) T.eq(a, b, version .. ": " .. l) end
  T.check(type(state) == "table" and type(state.forFoe) == "function", version .. ": Type Hints installed")
  local opts = sim.run.loader.modOptions
  opts.national_dex_gen3 = opts.national_dex_gen3 or {}

  -- the battle screen: Red's is the battle itself, Gold's holds it
  local function screenOf(w, moves)
    local list = {}
    for i, id in ipairs(moves) do list[i] = { id = id, pp = 5 } end
    if gen == 1 then
      w.battle.player.curMoves = list
      w.battle.phase, w.battle.moveIndex = "moveSelect", 1
      return w.battle
    end
    return { battle = w.battle, phase = "moves", moveIndex = 1, playerMoves = function() return list end }
  end
  local last
  local function ask(move, foe, change, mine)
    local w = sim.fresh({ mine = mine or "SNORLAX", foe = foe, level = 50 })
    if change then change(w) end
    local s = screenOf(w, { move })
    last = { w = w, s = s }
    return (state.forFoe(s))
  end

  eq(ask("THUNDERBOLT", "GYARADOS"), "SUPER 4x", "Thunderbolt on Gyarados")
  eq(ask("THUNDERBOLT", "PIKACHU"), "NOT VERY 0.5x", "Thunderbolt on Pikachu")
  eq(ask("THUNDERBOLT", "DIGLETT"), "NO EFFECT", "Thunderbolt on Diglett")
  eq(ask("RAZOR_LEAF", "CHARIZARD"), "NOT VERY 0.25x", "Razor Leaf on Charizard")
  eq(ask("TACKLE", "PIKACHU"), nil, "an ordinary hit says nothing")
  eq(ask("GROWL", "GASTLY"), nil, "nor does a status move")
  eq(ask("TACKLE", "GASTLY"), "NO EFFECT", "Tackle on Gastly")
  eq(ask("EARTHQUAKE", "GASTLY"), "SUPER 2x", "Levitate is not given away")
  -- Red's fixed damage never asks the types; Gold's fails on a type it cannot hit
  eq(ask("SEISMIC_TOSS", "GASTLY"), gen == 2 and "NO EFFECT" or nil, "Seismic Toss on Gastly")
  eq(ask("SEISMIC_TOSS", "PIDGEY"), nil, "Seismic Toss on Pidgey")
  eq(ask("FISSURE", "PIDGEY"), "NO EFFECT", "a one-hit KO that cannot hit")
  eq(ask("FISSURE", "PIKACHU"), nil, "and one that can")
  eq(ask("COUNTER", "PIDGEY"), nil, "Counter")
  -- this mod's types and moves
  eq(ask("MOONBLAST", "DRATINI"), "SUPER 2x", "Moonblast on Dratini")
  eq(ask("DRAGON_CLAW", "CLEFABLE"), "NO EFFECT", "Dragon Claw on Clefable (Fairy)")
  eq(ask("FLYING_PRESS", "PIKACHU"), "NOT VERY 0.5x", "Flying Press counts Flying")
  eq(ask("FREEZE_DRY", "GYARADOS"), "SUPER 4x", "Freeze-Dry on Water / Flying")
  eq(ask("FREEZE_DRY", "SQUIRTLE"), "SUPER 2x", "Freeze-Dry on Water")
  eq(ask("FREEZE_DRY", "TENTACOOL"), "SUPER 2x", "Freeze-Dry on Water / Poison")
  eq(ask("ICE_BEAM", "SQUIRTLE"), "NOT VERY 0.5x", "Ice Beam on Water is still halved")
  -- as the battle has it
  eq(ask("THUNDERBOLT", "DIGLETT", function(w) w.A:setTypes(w.battler("enemy"), { "WATER" }) end), "SUPER 2x", "soaked: Water")
  eq(ask("TACKLE", "DIGLETT", function(w)
    w.A:vol(w.battler("player")).electrify = w.A:turn()
  end), "NO EFFECT", "electrified: Tackle is Electric")
  eq(ask("EARTHQUAKE", "PIKACHU", function(w) w.A:vol(w.battler("enemy")).magnetRise = w.A:turn() + 5 end), "NO EFFECT", "Magnet Rise")
  eq(ask("EARTHQUAKE", "PIDGEY", function(w) w.A:vol(w.battler("enemy")).smackedDown = true end), nil, "brought down: Ground hits")
  if gen == 2 then
    local function dvs(w)
      local m = w.battler("player")
      m.dvs = { attack = 15, defense = 15, speed = 15, special = 15, hp = 15 }
    end
    eq(ask("HIDDEN_POWER", "MEWTWO", dvs), "SUPER 2x", "Hidden Power by its own type (all 15: Dark)")
  end

  -- Freeze-Dry really hits that hard, and the battle says so
  do
    local function dealt(foe, move)
      local w = sim.fresh({ mine = "SNORLAX", foe = foe, level = 50 })
      local A, t = w.A, w.battler("enemy")
      local spec = sim.mech.specs[move]
      return spec and spec.mult and spec.mult(A, w.battler("player"), t, data.moves[move], {}) or 1, spec
    end
    local k, spec = dealt("SQUIRTLE", "FREEZE_DRY")
    eq(k, 4, "Freeze-Dry: x4 over the chart's half on Water")
    T.check(spec and spec.typed and spec.secondary ~= nil, version .. ": it is a matchup, and it still may freeze")
    eq((dealt("PIKACHU", "FREEZE_DRY")), 1, "and nothing on anything else")
  end

  -- ------- when it shows
  ask("THUNDERBOLT", "GYARADOS")
  local s = last.s
  for _, p in ipairs({ "menu", "messages", "resolving", "party" }) do
    s.phase = p
    eq(state.forFoe(s), nil, "not in phase " .. p)
  end
  s.phase = gen == 1 and "moveSelect" or "moves"
  eq((state.forFoe(s)), "SUPER 4x", "while the move list is open")
  eq(state.card(s, 1), "4x", "a card's number"); eq(state.card(s, 2), nil, "an empty card")
  eq(state.forFoe(nil), nil, "no battle: nothing")

  -- ------- the chip at the head of the foe's
  do
    local Hints = dofile("mods/national_dex_gen3/src/gen12/stat_hints.lua")
    local got = {}
    local on = true
    local BS = require(gen == 1 and "src.battle.BattleState" or "src.ui.gen2.BattleState")
    local ownHub, ownDraw = BS.__ndxStatHints, nil
    local st = Hints.install({ require = require, generation = gen, core = SH, enabled = function() return on end,
      stage = function(_, b, key) return key == "attack" and 2 or 0 end })
    st.drawChip = function(text, up, x, y, solid) got[#got + 1] = { text = text, x = x, y = y, solid = solid } end
    st.hint = state.forFoe
    local function frame()
      got = {}
      if gen == 1 then
        st.classicWithBoxes = false
        local b = setmetatable({}, { __index = function(_, k) return s[k] end })
        for k, v in pairs({ statusHUDVisible = function() return true end, growInScale = function() return false end,
          drawHUDs = function() end, wideLayout = function() return false end, introSlide = 0, fieldCleared = false,
          phase = s.phase, queue = {}, data = s.data, enemy = s.enemy, player = s.player }) do b[k] = v end
        b.turnCount, b.moveIndex = s.turnCount, s.moveIndex
        st.overlay(b)
      else
        local b = { battle = s.battle, phase = s.phase, moveIndex = 1, playerMoves = s.playerMoves, data = s.battle.data,
          showEnemyHud = true, showPlayerHud = true, statusHUDVisible = function() return true end,
          hudCleared = function() return false end,
          activeMon = function(_, side) return s.battle[side] end }
        BS.__ndxStatHints.after(b, "enemy")
        BS.__ndxStatHints.after(b, "player")
      end
      local o = {}
      for _, c in ipairs(got) do o[#o + 1] = c.text end
      return table.concat(o, ", ")
    end
    eq(frame(), "SUPER 4x, ATK 2x, ATK 2x", "the hint heads the foe's chips; yours have none")
    T.check(got[1].solid == true and got[1].x == 8 and got[1].y == 33 and not got[2].solid, version .. ": filled, under the foe's HUD")
    on = false
    eq(frame(), "SUPER 4x", "Stat Hints off: the hint alone")
    on = true
    s.phase = "menu"
    eq(frame(), "ATK 2x, ATK 2x", "no move list: no hint")
    s.phase = gen == 1 and "moveSelect" or "moves"
    BS.__ndxStatHints = ownHub
  end

  -- ------- OmniUI
  do
    local Omni = dofile("mods/national_dex_gen3/src/omni.lua")
    local Omni12 = dofile("mods/national_dex_gen3/src/gen12/omni.lua")
    local GV = require("src.core.GameVersion")
    local realGen, realHub = GV.generation, GV.__ndxOmni12
    GV.generation, GV.__ndxOmni12 = function() return gen end, nil
    local badges, widgets, drawn = {}, {}, {}
    local api = { registerBattlerBadge = function(d) badges[#badges + 1] = d end,
      registerBattleWidget = function(d) widgets[#widgets + 1] = d end,
      Layout = { textWidth = function(t) return #t * 7 end, getContext = function() return {} end,
        drawBadge = function(x, y, text, o) drawn[#drawn + 1] = { x = x, y = y, text = text, fill = o.color } end } }
    local screen = s
    if gen == 2 then
      local GS = require("src.ui.gen2.BattleState")
      screen = { battle = s.battle, phase = "moves", moveIndex = 1, playerMoves = s.playerMoves, activeMon = GS.activeMon }
    else
      screen.isBattleState = true
    end
    local game = { stack = { states = { screen } }, data = data }
    local function install()
      return Omni12.install(api, { require = require, generation = gen, layout = Omni, chips = SH, hint = state,
        badges = dofile("mods/national_dex_gen3/src/gen12/type_badges.lua"),
        colors = dofile("mods/national_dex_gen3/src/type_badges.lua").COLORS,
        option = function(k) return k == "type_badges" end, game = function() return game end })
    end
    T.check(install(), version .. ": OmniUI installs"); install()
    eq(#widgets, 1, "one widget, however often it installs")
    local function text() local o = {} for _, c in ipairs(drawn) do o[#o + 1] = c.text end return table.concat(o, ", ") end
    for _, b in ipairs(badges) do if b.side == "enemy" then b.render({ active = true, types = { "WATER", "FLYING" } }, 12, 10, {}, 260, 62) end end
    eq(text(), "SUPER 4x, WATER, FLYING", "the foe's card: the hint, then its types")
    drawn = {}
    widgets[1].render({}, { moveRects = { { x = 100, y = 500, w = 200, h = 60 }, { x = 310, y = 500, w = 200, h = 60 } } })
    eq(text(), "4x", "the move card's number")
    GV.generation = function() return 3 end
    drawn = {}
    widgets[1].render({}, { moveRects = { { x = 100, y = 500, w = 200, h = 60 } } })
    eq(#drawn, 0, "on Gen 3 it draws nothing")
    GV.generation, GV.__ndxOmni12 = realGen, realHub
  end

  opts.national_dex_gen3.type_hints = false
  sim.run.loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "type_hints", value = false })
  eq(state.forFoe(s), nil, "the option off: nothing")
  opts.national_dex_gen3.type_hints = nil
  sim.run.loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "type_hints" })
  eq((state.forFoe(s)), "SUPER 4x", "on by default")
end
T.finish("national_dex_gen3 type hints on Gen 1 / Gen 2")
