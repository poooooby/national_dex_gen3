-- Standalone: luajit mods/national_dex_gen3/tests/gen12_form_marks_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
--
-- src/gen12/dex.lua: a form's Pokedex mark lives in the mod's save data, not in save.pokedex,
-- so Red and Gold's own counts (they walk those tables) count a form once, through its base. While
-- a battle runs the marks are back (the battle asks whether a Pokemon was caught before), and
-- move out again when it ends. Red's `false` entries are dropped. An old save's marks move on load.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

local function count(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

local function run(version)
  local gen = H.GENERATION[version]
  local r = H.load(version)
  T.eq(#r.errors, 0, version .. ": loads clean (" .. tostring(r.errors[1]) .. ")")
  local own = gen == 1 and "owned" or "caught"
  -- an old save: an Alolan Vulpix caught (its own mark only), Pikachu, and a false entry (Red)
  local save = { version = version, pokedex = { seen = {}, owned = {}, caught = {} }, party = {}, modData = {} }
  local p = save.pokedex
  p.seen.VULPIX_ALOLA, p[own].VULPIX_ALOLA = true, true
  p.seen.PIKACHU, p[own].PIKACHU = true, true
  p[own].MEW = false
  local game = { data = r.data, save = save }
  r.loader.game = game
  r.loader.events:emit("game.ready", { game = game })
  r.loader.events:emit("save.loaded", { save = save })
  local marks = save.modData.national_dex_gen3 and save.modData.national_dex_gen3.formDex
  T.check(marks and marks.caught.VULPIX_ALOLA and marks.seen.VULPIX_ALOLA, version .. ": an old save's form marks move to the mod data on load")
  T.eq(p[own].VULPIX_ALOLA, nil, version .. ": and leave the Pokedex")
  T.eq(p[own].VULPIX, true, version .. ": its base counts as caught")
  T.eq(p[own].MEW, nil, version .. ": a false entry is dropped")
  T.eq(count(p[own]), 2, version .. ": the game's own count sees two Pokemon (Pikachu, Vulpix)")
  T.eq(count(p.seen), 2, version .. ": and two seen")
  if gen == 2 then
    T.eq(require("src.core.gen2.Save").summary(save).caught, 2, version .. ": Gold's continue screen counts 2")
  end

  -- a battle: the marks are back while it runs (the battle asks if this form was caught before)
  r.loader.events:emit("battle.started", {})
  T.eq(p[own].VULPIX_ALOLA, true, version .. ": during a battle the form's mark is back")
  p.seen.SANDSHREW_ALOLA, p[own].SANDSHREW_ALOLA = true, true          -- caught in this battle
  r.loader.events:emit("pokemon.caught", {})
  T.eq(p[own].SANDSHREW_ALOLA, true, version .. ": a catch mid-battle leaves the marks where they are")
  r.loader.events:emit("battle.ended", {})
  T.eq(p[own].VULPIX_ALOLA, nil, version .. ": the battle over, the marks move out again")
  T.eq(p[own].SANDSHREW_ALOLA, nil, version .. ": the new one too")
  T.check(marks.caught.SANDSHREW_ALOLA, version .. ": kept in the mod data")
  T.eq(p[own].SANDSHREW, true, version .. ": its base is caught")
  T.eq(count(p[own]), 3, version .. ": three Pokemon caught")

  -- outside a battle: an evolution, a hatch, a trade, a save or a map change move a fresh mark
  p.seen.RATTATA_ALOLA, p[own].RATTATA_ALOLA = true, true
  r.loader.events:emit("save.writing", {})
  T.eq(p[own].RATTATA_ALOLA, nil, version .. ": saving moves a fresh mark out first")
  T.check(marks.caught.RATTATA_ALOLA, version .. ": into the mod data")
  p.seen.MEOWTH_ALOLA = true
  r.loader.events:emit("map.entered", {})
  T.eq(p.seen.MEOWTH_ALOLA, nil, version .. ": a map change moves a seen form")
  T.check(marks.seen.MEOWTH_ALOLA and not marks.caught.MEOWTH_ALOLA, version .. ": seen, not caught")

  -- the achievements read a form's mark from the mod data
  local Dex = H.module("src/gen12/dex.lua")
  T.check(Dex.formCaught(save, gen, "VULPIX_ALOLA"), version .. ": formCaught finds a moved mark")
  T.check(not Dex.formCaught(save, gen, "MEOWTH_ALOLA"), version .. ": and not a form only seen")
  r.release()
end

local versions = H.versions()
for _, v in ipairs(versions) do run(v) end
T.finish("national_dex_gen3 Gen 1/2 form marks")
