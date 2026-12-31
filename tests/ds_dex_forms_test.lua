-- Standalone: luajit mods/national_dex_gen3/tests/ds_dex_forms_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Our forms on the FORMS page of the DS games' Pokédex (src/gen4/dex_forms.lua): the list, the names and hints, which
-- species is drawn, and that the save never keeps one of them as the form it shows.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
local VULPIX, CHARIZARD, SNORLAX = 37, 6, 143
local slotOf
if FIVE then slotOf = function(id) return assert(require("src.world.game5.Records").number(game, "species", id), id) end
else slotOf = function(id) return require("src.mods.gen4.Ids").of(game.cart):id("species", id) end end

if FIVE then
  local Forms, Info = require("src.core.game5.menu.DexForms"), require("src.core.game5.menu.DexInfo")
  local p = { seen = {}, caught = {}, dexShown = {}, seenForms = {}, seenLooks = {} }
  local g = setmetatable({ player = p, time = 0 }, { __index = game })
  local function names(id)
    local out = {}
    for _, e in ipairs((Forms.entries(g, id))) do
      if e.form >= 100000 then out[#out + 1] = g.text:get(244, Info.metric(g, id, e.form)) end
    end
    return table.concat(out, ", "), Forms.entries(g, id)
  end
  local said, list = names(VULPIX)
  T.eq(said, "Alolan", "Vulpix has its Alolan form")
  local mon = Info.mon(g, VULPIX, list[#list].form, 1)
  T.eq(mon.id .. "/" .. tostring(mon.form), slotOf("VULPIX_ALOLA") .. "/0", "which is drawn as itself")
  T.eq((names(CHARIZARD)), "Mega X, Mega Y", "Charizard its two Megas")
  T.eq(#(Forms.entries(g, SNORLAX)), 1, "Snorlax is alone")
  local s = { list = { VULPIX }, index = 1 }
  Forms.enter(g, s, true)
  for _ = 1, #s.forms - 1 do
    s.motion = { kind = "next", by = 1, at = -10 }
    Forms.update(g, s)
  end
  T.check(s.forms[s.first].form >= 100000, "the page stops at the Alolan one")
  T.check((p.dexShown["37"] or { form = 0 }).form < 100000, "and the save doesn't keep it")
else
  local Data, Dex = require("src.core.game4.dex.Data"), require("src.core.game4.Dex")
  local Kit = require("src.core.game4.dex.Kit")
  local p = { seen = {}, caught = {}, nationalDex = true }
  local data = Data.new(game.cart, p)
  local function names(species)
    local out = {}
    for _, e in ipairs(data:forms(species)) do
      if e.form >= 100000 then out[#out + 1] = Dex.message({ cart = game.cart }, e.name, { "X" }) end
    end
    return table.concat(out, ", ")
  end
  T.eq(names(VULPIX), "Alolan", "Vulpix has its Alolan form")
  T.eq(names(CHARIZARD), "Mega X, Mega Y", "Charizard its two Megas")
  T.eq(names(SNORLAX), "", "Snorlax none")
  local list = data:forms(VULPIX)
  local asked
  local Portrait = require("src.core.game4.battle.Portrait")
  local get = Portrait.get
  Portrait.get = function(_, species) asked = species return {} end
  Kit.picture({ cart = game.cart }, VULPIX, list[#list].form, false, false)
  Portrait.get = get
  T.eq(asked, slotOf("VULPIX_ALOLA"), "which is drawn as itself")
  local charizard = data:forms(CHARIZARD)
  T.eq(charizard[#charizard].name.hint, "Hold Charizardite Y", "with how it is reached")
end
H.close(game)
T.finish("national_dex_gen3 " .. GAME .. " forms page")
