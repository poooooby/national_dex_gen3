-- Standalone: luajit mods/national_dex_gen3/tests/gen12_dex_targets_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
--
-- src/gen12/dex_targets.lua: a check of a COMPLETE Pokedex counts the game's own species only
-- (#1-151 on Red / Blue / Yellow, #1-251 on Gold / Silver / Crystal), so 150 of any kinds no
-- longer earns the diploma; counts that only show a number keep counting every kind; four-digit
-- counts move a column left on the panels that leave room for three.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

local function count(t)
  local n = 0
  for _, v in pairs(t) do if v then n = n + 1 end end
  return n
end

-- `n` of the mod's own species (National number past the cart's)
local function ours(data, max, n)
  local ids = {}
  for id, def in pairs(data.pokemon) do
    local dex = type(def) == "table" and tonumber(def.dex)
    if dex and dex > max and dex < 2000 then ids[#ids + 1] = id end
  end
  table.sort(ids)
  local out = {}
  for i = 1, math.min(n, #ids) do out[i] = ids[i] end
  return out
end

local function run(version)
  local gen = H.GENERATION[version]
  local r = H.load(version)
  T.eq(#r.errors, 0, version .. ": loads clean (" .. tostring(r.errors[1]) .. ")")
  local Targets = H.module("src/gen12/dex_targets.lua")
  local max = Targets.CART[gen]
  local own = gen == 1 and "owned" or "caught"
  local save = { version = version, pokedex = { seen = {}, owned = {}, caught = {} }, party = {}, modData = {} }
  local p = save.pokedex
  local mine = ours(r.data, max, 300)
  T.eq(#mine, 300, version .. ": 300 of the mod's species to mark")
  for _, id in ipairs(mine) do p.seen[id], p[own][id] = true, true end
  p.seen.PIKACHU, p[own].PIKACHU = true, true
  local game = { data = r.data, save = save }
  r.loader.game = game
  r.loader.events:emit("game.ready", { game = game })

  T.eq(count(p[own]), 301, version .. ": every kind is still in the Pokedex (301)")
  local seen, caught = Targets.counts(r.data, save, gen)
  T.eq(caught, 1, version .. ": the game's own Pokedex holds one (Pikachu)")
  T.eq(seen, 1, version .. ": and one seen")

  -- withOriginals: a count inside sees the game's own species, the tables come back whole
  local inside
  Targets.withOriginals(r.data, save, gen, function() inside = count(save.pokedex[own]) end)
  T.eq(inside, 1, version .. ": a completion check counts the game's own species")
  T.eq(count(p[own]), 301, version .. ": and the Pokedex is whole again after")
  T.check(save.pokedex[own] == p[own], version .. ": the same table, not a copy")
  local okE = pcall(Targets.withOriginals, r.data, save, gen, function() error("boom") end)
  T.check(not okE and save.pokedex[own] == p[own], version .. ": an error puts the tables back too")

  if gen == 1 then
    local OW = require("src.world.OverworldController")
    T.check(OW.__ndxDexTargets, version .. ": Prof. Oak's rating is wrapped")
    local HoF = require("src.ui.HallOfFame")
    local s, o = HoF.dexSeenOwned({ game = game })
    T.eq(o, 1, version .. ": the Hall of Fame tally counts the game's own Pokedex")
    T.eq(s, 1, version .. ": seen too")
    T.check(require("src.ui.Diploma").__ndxDexTargets, version .. ": the printed diploma is wrapped")

    -- the game designer: 300 of the mod's species is not a complete Pokedex
    -- (headless, the map_scripts chain is on the dataset the mod was handed)
    local chain = r.data.map_scripts and r.data.map_scripts.CELADON_MANSION_3F
    local entry = chain and chain[1]
    local designer = entry and entry.talk and entry.talk.TEXT_CELADONMANSION3F_GAME_DESIGNER
    T.check(entry and type(entry.talk.TEXT_CELADONMANSION3F_GRAPHIC_ARTIST) == "function",
      version .. ": so does the graphic artist")
    T.check(type(designer) == "function", version .. ": the game designer talks")
    local base = require("data.scripts.flavor.celadon_mansion_3f").CELADON_MANSION_3F.talk
    T.check(designer ~= base.TEXT_CELADONMANSION3F_GAME_DESIGNER, version .. ": through our script")
    local shown = {}
    local realTB = package.loaded["src.render.TextBox"]
    package.loaded["src.render.TextBox"] = { new = function(_, text) return { text = text } end }
    game.stack = { push = function(_, s2) shown[#shown + 1] = s2 end }
    local t = r.data.text
    pcall(designer, game, nil, nil, function() end)
    T.check(shown[1] and shown[1].text == t._CeladonMansion3FGameDesignerText,
      version .. ": 300 new species earn no diploma")
    -- all 151 of the game's own: the diploma
    for id, def in pairs(r.data.pokemon) do
      local dex = type(def) == "table" and tonumber(def.dex)
      if dex and dex >= 1 and dex <= max then p.seen[id], p.owned[id] = true, true end
    end
    shown = {}
    pcall(designer, game, nil, nil, function() end)
    T.check(shown[1] and shown[1].text == t._CeladonMansion3FGameDesignerCompletedDexText,
      version .. ": the game's own 151 earn it")
    package.loaded["src.render.TextBox"] = realTB
    T.eq(count(p.owned), 300 + max, version .. ": the Pokedex untouched after the talk")

    -- Red's panels: a four-digit count moves a column left, three digits stay
    local Font = require("src.render.Font")
    local realCode, firstX = Font.drawCode, nil
    Font.drawCode = function(_, x) firstX = firstX or x end
    Font.draw("1000", 128, 104)
    T.eq(firstX, 120, version .. ": continue panel: 1000 starts a column left")
    firstX = nil
    Font.draw("1000", 128, 48)
    T.eq(firstX, 120, version .. ": save panel: 1000 starts a column left")
    firstX = nil
    Font.draw(" 99", 128, 48)
    T.eq(firstX, 128, version .. ": three digits stay")
    firstX = nil
    Font.draw("1000", 128, 56)
    T.eq(firstX, 128, version .. ": other rows stay")
    Font.drawCode = realCode
  else
    local World = require("src.world.gen2.World")
    T.eq(World.readVar({ game = game, scriptVars = {} }, 0x05), 1,
      version .. ": VAR_DEXCAUGHT (the game designer) counts the game's own Pokedex")
    local Specials = require("src.script.gen2.Specials")
    local s, c = Specials.dexCounts(save)
    T.eq(c, 1, version .. ": Prof. Oak's PC rating counts the game's own Pokedex")
    T.eq(s, 1, version .. ": seen too")
    T.check(Specials.ALL.ProfOaksPCBoot == Specials.HANDLERS.ProfOaksPCBoot,
      version .. ": the lab's rating special is the wrapped one")
    -- the boot special counts inside the swap
    local okB = pcall(Specials.ALL.ProfOaksPCBoot, { hooks = {
      save = function() return save end, data = function() return r.data end } })
    T.eq(count(p.caught), 301, version .. ": the Pokedex whole after the rating (" .. tostring(okB) .. ")")
    -- the full 251: VAR_DEXCAUGHT reaches the designer's 249
    for id, def in pairs(r.data.pokemon) do
      local dex = type(def) == "table" and tonumber(def.dex)
      if dex and dex >= 1 and dex <= max then p.seen[id], p.caught[id] = true, true end
    end
    T.eq(World.readVar({ game = game, scriptVars = {} }, 0x05), max, version .. ": all 251 of the game's own")

    -- Gold's panels: four digits a column left while a count panel draws
    local Chrome = require("src.ui.gen2.Chrome")
    local hub = require("src.core.GameVersion").__ndxDexTargets
    local realPrint, atX = Chrome.print, nil
    Chrome.print = function(_, tx) atX = tx end
    hub.panel = 1
    Chrome.printThrough("1000", 16, 6, nil)
    T.eq(atX, 15, version .. ": 1000 starts a column left on a count panel")
    atX = nil
    Chrome.printThrough("251", 16, 6, nil)
    T.eq(atX, 16, version .. ": three digits stay")
    hub.panel = 0
    atX = nil
    Chrome.printThrough("1000", 16, 6, nil)
    T.eq(atX, 16, version .. ": other screens stay")
    Chrome.print = realPrint
    local MainMenu = require("src.ui.gen2.MainMenu")
    local SaveMenu = require("src.ui.gen2.SaveMenu")
    local Card = require("src.ui.gen2.TrainerCard")
    T.check(MainMenu.drawSavePanel and SaveMenu.drawPanel and Card.drawCard, version .. ": the count panels exist")
  end
  r.release()
end

local versions = H.versions()
for _, v in ipairs(versions) do run(v) end
T.finish("national_dex_gen3 Gen 1/2 Pokedex targets")
