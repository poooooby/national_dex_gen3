-- Standalone: luajit mods/national_dex_gen3/tests/gen12_summary_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
-- The summary screens' additions (src/gen12/summary.lua) through each game's own screen module:
--   Red   A / B on the moves page goes on to the third page; that page prints NATURE, ABILITY, ITEM
--         (held), SP.DEF and the gender sign where they belong, and the form's line under them;
--         the first page's SPECIAL reads SP.ATK; the battle boxes show the gender sign
--   Gold  the stats page prints the nature and ability under OT (a long ability name on two
--         lines), moved up one row when the form's line takes the last one; nothing for an Egg
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")
local Runtime = require("src.mods.Runtime")
local Font = require("src.render.Font")

-- what the screen prints: Font.draw recorded as "text@x,y"
local printed
local realDraw = Font.draw
local function record() printed = {} end
Font.draw = function(text, x, y)
  if printed then printed[#printed + 1] = tostring(text) .. "@" .. x .. "," .. y end
  return 0
end
local function at(x, y)
  for _, p in ipairs(printed or {}) do
    local text, px, py = p:match("^(.*)@(%-?%d+),(%-?%d+)$")
    if tonumber(px) == x and tonumber(py) == y then return text end
  end
  return nil
end

local function input(key)
  local i = {}
  function i:wasPressed(k) return k == key end
  return i
end

for _, version in ipairs(H.versions()) do
  local gen = H.GENERATION[version]
  local run, api = H.load(version)
  T.eq(#run.errors, 0, version .. ": loads clean")
  local data = run.data
  Runtime.emit("game.ready", { game = { data = data } })
  local core = api and api._mech and api._mech.core
  T.check(core ~= nil and type(api.traitsOf) == "function", version .. ": the mechanics and traitsOf are here")
  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  -- a Pokemon with a gender (the sign is drawn): the first of these that has one
  local mon, traits
  for _, id in ipairs({ "LUCARIO", "GARCHOMP", "ZORUA", "PIKACHU" }) do
    local m = Mon.new(data, id, 30)
    local t = m and api.traitsOf(m, data)
    if t and t.gender and t.nature and t.ability then mon, traits = m, t; break end
  end
  T.check(mon ~= nil, version .. ": a Pokemon to show")
  local abilityName = core.abilityName(traits.ability)

  if gen == 1 then
    local SummaryMenu = require("src.ui.SummaryMenu")
    local hub = SummaryMenu.__ndxInfo
    T.check(hub and hub.on and hub.drawInfo and hub.relabel, version .. ": the summary is wrapped")

    -- A or B on the moves page: on to the third page
    for _, key in ipairs({ "a", "b" }) do
      local screen = setmetatable({ game = { input = input(key) }, page = 2 }, { __index = SummaryMenu })
      SummaryMenu.update(screen, 0)
      T.eq(screen.page, 3, version .. ": " .. key:upper() .. " on the moves page goes on to the third")
    end

    -- the third page
    local held = data.items.LIFE_ORB and "LIFE_ORB" or next(data.items)
    mon.extra = { national_dex_gen3 = { item = held } }
    local own = hub.note
    hub.note = nil
    local screen = { mon = mon, game = { data = data } }
    record(); hub.drawInfo(screen)
    T.eq(at(72, 72), traits.nature, version .. ": the nature")
    T.eq(at(24, 92), abilityName, version .. ": the ability")
    T.eq(at(24, 112), data.items[held].name, version .. ": the held item")
    T.eq(at(144, 72), traits.gender == "F" and "♀" or "♂", version .. ": the gender sign")
    if traits.spDef then
      T.eq(at(72, 124), ("%3d"):format(traits.spDef), version .. ": the Sp. Def")
    end
    T.eq(at(8, 136), nil, version .. ": no form's line without one")
    mon.extra = nil
    record(); hub.drawInfo(screen)
    T.check(at(24, 112) ~= nil and at(24, 112) ~= data.items[held].name, version .. ": no held item: NONE")
    -- the form's line (src/forms/core.lua F.noteText), asked in full
    local asked
    hub.note = function(m, short) asked = { m, short }; return "5 DAYS LEFT" end
    record(); hub.drawInfo(screen)
    T.eq(at(8, 136), "5 DAYS LEFT", version .. ": the form's line under the rest")
    T.check(asked and asked[1] == mon and not asked[2], version .. ": asked for this Pokemon, in full")
    hub.note = function() error("broken") end
    record()
    T.check(pcall(hub.drawInfo, screen) and at(72, 72) == traits.nature and at(8, 136) == nil,
      version .. ": a failing form's line is left out, the page still drawn")
    hub.note = own
    -- the first page: SP.ATK for SPECIAL
    record(); hub.relabel({ mon = mon })
    if core.spDefOf then T.eq(at(8, 120), "SP.ATK", version .. ": SPECIAL reads SP.ATK") end

    -- the battle boxes: the gender sign after the level
    local bHub = require("src.battle.BattleState").__ndxGender
    T.check(bHub and bHub.draw, version .. ": the battle boxes are wrapped")
    local yes = function() return true end
    local fight = { data = data, statusHUDVisible = yes, enemy = { mon = mon }, player = { mon = mon } }
    record(); bHub.draw(fight)
    local sign = traits.gender == "F" and "♀" or "♂"
    local digits = #tostring(mon.level)
    T.eq(at(40 + 8 * digits, 8), sign, version .. ": the foe's sign after its level")
    T.eq(at(120 + 8 * digits, 64), sign, version .. ": yours after your level")
    fight.enemy.fainted = true
    record(); bHub.draw(fight)
    T.eq(at(40 + 8 * digits, 8), nil, version .. ": none for a fainted foe")
  else
    local SummaryMenu = require("src.ui.gen2.SummaryMenu")
    local hub = SummaryMenu.__ndxInfo
    T.check(hub and hub.on and hub.drawInfo, version .. ": the stats page is wrapped")
    local own, ownName = hub.note, core.abilityName
    hub.note = nil
    local screen = { mon = mon, game = { data = data } }
    record(); hub.drawInfo(screen)
    T.eq(at(0, 120), traits.nature, version .. ": the nature under OT")
    -- a long ability name on two lines, cut at a space
    core.abilityName = function() return "PURIFYING SALT" end
    record(); hub.drawInfo(screen)
    T.eq(at(0, 128), "PURIFYING", version .. ": a long ability name: its first word(s)")
    T.eq(at(8, 136), "SALT", version .. ": and the rest on the last row")
    record(); hub.drawInfo(screen)
    T.eq(at(0, 128), "PURIFYING", version .. ": the same next frame")
    core.abilityName = function() return "BLAZE" end
    record(); hub.drawInfo(screen)
    T.check(at(0, 128) == "BLAZE" and at(8, 136) == nil, version .. ": a short one on one line")
    -- the form's line takes the last row: the nature and ability move up one
    local asked
    hub.note = function(m, short) asked = { m, short }; return "WITH RESHIRAM" end
    record(); hub.drawInfo(screen)
    T.check(at(0, 112) == traits.nature and at(0, 120) == "BLAZE" and at(0, 136) == "WITH RESHIRAM",
      version .. ": with a form's line, the rest moves up a row")
    T.check(asked and asked[1] == mon and asked[2] == true, version .. ": asked short, for this Pokemon")
    hub.note = function() error("broken") end
    record()
    T.check(pcall(hub.drawInfo, screen) and at(0, 120) == traits.nature, version .. ": a failing form's line is left out")
    hub.note, core.abilityName = own, ownName
    -- an Egg: nothing
    local egg = Mon.new(data, "TOGEPI", 5)
    egg.isEgg = true
    record(); hub.drawInfo({ mon = egg, game = { data = data } })
    T.eq(#printed, 0, version .. ": nothing for an Egg")
    -- the party's own when the screen names only an index
    record(); hub.drawInfo({ party = { mon }, index = 1, game = { data = data } })
    T.eq(at(0, 120), traits.nature, version .. ": the Pokemon from the party list")
    local first = abilityName
    if #abilityName > 9 then
      local cut = abilityName:sub(1, 10):match("^.*() ")
      if cut and cut > 1 then first = abilityName:sub(1, cut - 1) end
    end
    T.eq(at(0, 128), first, version .. ": its own ability")
  end
  printed = nil
  run.release()
end

Font.draw = realDraw
T.finish("national_dex_gen3 Gen 1/2 summary")
