-- Standalone: luajit mods/national_dex_gen3/tests/gen12_omni_test.lua (from the gen1recomp root).
--
-- OmniUI on Red / Gold (src/gen12/omni.lua), through a stand-in of OmniUI's public API: each battle
-- card gets its types as pills (Red's BIRD / Gold's CURSE as the badges have them) and the Stat
-- Hints chips from src/gen12/stat_hints.lua's state (live while nothing plays, the hold while a
-- turn plays back), under a foe's card and above yours; the options turn each part off; a second
-- install registers nothing twice; a Gen 3 game draws nothing; a damaging move's class follows the
-- Move Split option, else this game's way by type; a status move is left to OmniUI.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local function module(path) return dofile("mods/national_dex_gen3/" .. path) end
local Omni12 = module("src/gen12/omni.lua")
local Layout = module("src/omni.lua")
local Badges = module("src/gen12/type_badges.lua")
local Glyphs = module("src/type_badges.lua")
local HintCore = module("src/stat_hints.lua")
local Hints = module("src/gen12/stat_hints.lua")

local GV = require("src.core.GameVersion")
local realGen = GV.generation
local running = 1
GV.generation = function() return running end

love.graphics.getDimensions = function() return 1024, 768 end
local THEME = { colors = { hpGreen = { 0, 1, 0, 1 }, hpRed = { 1, 0, 0, 1 }, surfaceHigh = { 0.2, 0.2, 0.2, 1 } } }

for _, gen in ipairs({ 1, 2 }) do
  running = gen
  GV.__ndxOmni12 = nil
  local badges, categories, drawn = {}, {}, {}
  local api = {
    registerBattlerBadge = function(def) badges[#badges + 1] = def end,
    registerMoveCategoryProvider = function(fn) categories[#categories + 1] = fn end,
    Layout = {
      textWidth = function(t) return #t * 7 end,
      getContext = function() return { isUltraCompact = false } end,
      drawBadge = function(x, y, text, o) drawn[#drawn + 1] = { x = x, y = y, text = text, o = o } end,
    },
  }
  local opts = { badges = true, hints = true, split = false }
  local stages = {}
  local hints = Hints.install({ require = require, generation = gen, core = HintCore,
    stage = function(_, battler, key) return stages[battler] and stages[battler][key] or 0 end })
  T.check(hints and hints.chipsFor, gen .. ": the Stat Hints state answers for a card")

  -- the battle on the stack
  local foe, mine = { name = "foe" }, { name = "mine" }
  local state
  if gen == 1 then
    state = setmetatable({ enemy = foe, player = mine, queue = {}, current = nil, animPlaying = false },
      { __index = require("src.battle.BattleState") })
  else
    local GS = require("src.ui.gen2.BattleState")
    state = setmetatable({ battle = { enemy = foe, player = mine, events = {} }, phase = "menu", queue = {} },
      { __index = GS })
    state.activeMon = function(_, side) return side == "enemy" and foe or mine end
    GS.activeMon = state.activeMon
  end
  local game = { stack = { states = { {}, state } }, data = {
    moves = {
      SURF = { id = "SURF", type = "WATER", power = 90 },
      DAZZLINGLEAM = { id = "DAZZLINGLEAM", type = "FAIRY", power = 80 },
      PLAY_ROUGH = { id = "PLAY_ROUGH", type = "FAIRY", power = 90 },
      GROWL = { id = "GROWL", type = "NORMAL", power = 0 },
    },
    type_chart = { types = { WATER = { category = "special" }, FAIRY = { category = "special" },
      NORMAL = { category = "physical" } } } } }
  local split = { PLAY_ROUGH = "physical", DAZZLINGLEAM = "special" }
  local mech = { core = { moveCategory = function(m) return opts.split and split[m.id] or nil end } }

  local function install()
    return Omni12.install(api, { require = require, generation = gen, layout = Layout, badges = Badges,
      colors = Glyphs.COLORS, chips = HintCore, hints = function() return hints end,
      option = function(k) if k == "type_badges" then return opts.badges elseif k == "stat_hints" then return opts.hints end end,
      game = function() return game end, mech = function() return mech end })
  end
  T.check(install(), gen .. ": installs")
  T.eq(#badges, 2, gen .. ": a badge for each side")
  T.eq(#categories, 1, gen .. ": a move class provider")

  local function render(side, slot, x, y, w, h)
    drawn = {}
    for _, b in ipairs(badges) do if b.side == side then b.render(slot, x, y, THEME, w, h, slot) end end
    local out = {}
    for _, c in ipairs(drawn) do out[#out + 1] = c.text end
    return table.concat(out, ", ")
  end

  stages[foe] = { attack = 2 }
  stages[mine] = { speed = -1 }
  local foeTypes = gen == 1 and { "WATER", "BIRD" } or { "STEEL", "FAIRY" }
  T.eq(render("enemy", { active = true, types = foeTypes }, 12, 10, 260, 62),
    gen == 1 and "WATER, FLYING, ATK 2x" or "STEEL, FAIRY, ATK 2x", gen .. ": a foe's card: types, then chips")
  T.check(drawn[1] and drawn[1].x == 12 and drawn[1].y == 10 + 62 + Layout.MARGIN, gen .. ": under the foe's card")
  T.eq(render("player", { active = true, types = { "FIRE" } }, 700, 500, 260, 76), "FIRE, SPE 0.67x",
    gen .. ": your card")
  T.check(drawn[1] and drawn[1].y == 500 - Layout.MARGIN - Layout.H, gen .. ": above your card")
  T.eq(render("player", { active = true, types = { "CURSE" } }, 700, 500, 260, 76), "???, SPE 0.67x",
    gen .. ": ??? alone")
  T.eq(render("player", { active = false, types = { "FIRE" } }, 700, 500, 260, 76), "", gen .. ": an empty card: nothing")

  -- cause, then effect: while a turn plays, the hold (taken when it last caught up)
  if gen == 1 then state.queue = { {} } else state.phase = "resolving" end
  stages[foe] = { attack = 1 }
  T.eq(render("enemy", { active = true, types = { "WATER" } }, 12, 10, 260, 62), "WATER, ATK 2x",
    gen .. ": while a turn plays: the change waits")
  if gen == 1 then state.queue = {} else state.phase = "menu" end
  T.eq(render("enemy", { active = true, types = { "WATER" } }, 12, 10, 260, 62), "WATER, ATK 1.5x",
    gen .. ": played out: the change shows")

  opts.badges = false
  T.eq(render("enemy", { active = true, types = { "WATER" } }, 12, 10, 260, 62), "ATK 1.5x", gen .. ": badges off")
  opts.badges, opts.hints = true, false
  T.eq(render("enemy", { active = true, types = { "WATER" } }, 12, 10, 260, 62), "WATER", gen .. ": hints off")
  opts.hints = true

  -- the move classes
  local cat = categories[1]
  T.eq(cat("SURF", nil, game), "SPECIAL", gen .. ": Surf by its type: special")
  T.eq(cat("GROWL", nil, game), nil, gen .. ": a status move is left to OmniUI")
  T.eq(cat("NOPE", nil, game), nil, gen .. ": an unknown move is left to OmniUI")
  opts.split = true
  T.eq(cat("PLAY_ROUGH", nil, game), "PHYSICAL", gen .. ": Move Split on: Play Rough is physical")
  T.eq(cat("DAZZLINGLEAM", nil, game), "SPECIAL", gen .. ": ... Dazzling Gleam special")
  opts.split = false

  -- a second install registers nothing twice; Gen 3 draws nothing
  install()
  T.eq(#badges, 2, gen .. ": a second install registers no more badges")
  T.eq(#categories, 1, gen .. ": ... nor providers")
  running = 3
  T.eq(render("enemy", { active = true, types = { "WATER" } }, 12, 10, 260, 62), "", gen .. ": on Gen 3: nothing")
  T.eq(cat("SURF", nil, game), nil, gen .. ": ... and no move classes")
  running = gen
end

GV.generation = realGen
GV.__ndxOmni12 = nil
T.finish("national_dex_gen3 OmniUI on Gen 1 / Gen 2")
