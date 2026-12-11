-- Standalone: luajit mods/national_dex_gen3/tests/honey_test.lua [game] (from the gen1recomp root;
-- needs that cart imported, FireRed by default).
--
-- Honey (src/honey.lua): registered with the newer held items, Honey Gather after a won battle
-- (through the engine's Pickup step), and used from the Bag: the "on the field" path whose
-- callback spreads a sweet scent.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
local ItemsData = require("src.core.game3.items_data")
data.gen3Items = ItemsData

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
run.loader.events:emit("game.ready", {})

-- the item
local rows = dofile("mods/national_dex_gen3/data/held_items.lua")
local row
for _, r in ipairs(rows) do if r.id == "HONEY" then row = r end end
T.check(row ~= nil and row.index == 1505, "HONEY is held item 1505")
local info = ItemsData.info(1505)
T.check(info ~= nil and tostring(info.name or ""):upper() == "HONEY", "and in this game's items (" .. tostring(info and info.name) .. ")")
T.eq(row and row.price, 300, "for 300")

-- Honey Gather: the chance by level
local api = run.loader.exports and run.loader.exports.national_dex_gen3
local Honey = dofile("mods/national_dex_gen3/src/honey.lua")
T.eq(Honey.chance(1), 5, "5% at level 1")
T.eq(Honey.chance(10), 5, "5% at level 10")
T.eq(Honey.chance(11), 10, "10% at level 11")
T.eq(Honey.chance(100), 50, "50% at level 100")

-- through the Pickup step, as a won battle runs it
local Prize = require("src.core.game3.battle.prize")
local combee = api.slotOf("COMBEE")
local function mon(species, extra)
  local m = { species = species, level = 100, hp = 10, maxHp = 10, personality = 0, item = 0, heldItem = 0 }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end
local always = function() return 0 end            -- (0 % 100 < every chance)
local never = function() return 99 end
local party = { mon(combee), mon(combee, { item = 13, heldItem = 13 }), mon(25), mon(combee, { hp = 0 }) }
Prize.pickup(party, always, {})
T.eq(party[1].heldItem, 1505, "a Combee (Honey Gather) holding nothing found Honey")
T.eq(party[2].heldItem, 13, "one holding an item kept it")
T.eq(tonumber(party[3].heldItem) or 0, 0, "a Pikachu found nothing")
T.eq(party[4].heldItem, 1505, "a fainted one finds it too")
local p2 = { mon(combee) }
Prize.pickup(p2, never, {})
T.eq(p2[1].heldItem, 0, "not on a missed roll")
local p3 = { mon(combee) }
Prize.pickup(p3, always, { noPickup = true })
T.eq(p3[1].heldItem, 0, "not where Pickup is off (the Battle Pike)")

-- from the Bag: the item.use hook answers "on_field", takes one, and its callback is set
local ItemUse = require("src.core.game3.item_use")
local Bag = require("src.core.game3.bag")
local BagMenu = require("src.ui.game3.bag_menu")
local isOpen = BagMenu.isOpen
BagMenu.isOpen = function() return true end
local bag = Bag.new and Bag.new() or { pockets = {} }
pcall(Bag.add, bag, 1505, 2)
local session = { party = {}, bag = bag }
local ok, kind = ItemUse.useField(session, bag, 1505, nil)
T.eq(ok, true, "Honey is used from the Bag")
T.eq(kind, "on_field", "the Bag closes for it (on_field)")
T.check(ItemUse._onFieldCB ~= nil, "with the sweet scent to follow")
local okC, count = pcall(Bag.count, bag, 1505)
if okC then T.eq(count, 1, "one Honey is used up") end
ItemUse._onFieldCB = nil
BagMenu.isOpen = isOpen
-- (with no party the cart's own path says "There is no Pokemon"; a headless Emerald / Ruby has no
-- ROM text cache for that line, so reaching that error is the cart's path too)
local okU, ok2, kind2 = pcall(ItemUse.useField, session, bag, 13, nil)
local cartPath = okU and kind2 ~= "on_field"
  or (not okU and tostring(ok2):find("not in the script cache", 1, true) ~= nil)
T.check(cartPath, "another item goes on as before (" .. tostring(okU and kind2 or ok2) .. ")")

T.finish("national_dex_gen3 Honey (" .. GAME .. ")")
