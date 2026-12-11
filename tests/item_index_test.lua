-- Standalone: luajit mods/national_dex_gen3/tests/item_index_test.lua [game] (from the gen1recomp
-- root; needs the game imported, FireRed by default).
--
-- Item lookups by slug (src/species.lua Species.itemIndex) once the registries are frozen
-- (mods.loaded): one table built from one scan, giving exactly the answers the live scan gives
-- (an exact id first, else the first display name), so a party screen with a stone selected or
-- a vending machine opening no longer scans the whole registry per item. Also the stone check's
-- item names (src/conditional_evos.lua): the same answers, and no registry walk per frame.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local game = arg[1] or "firered"

local data = H.gen3Data(game)
local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, game .. ": loads clean (" .. tostring(run.errors[1]) .. ")")
run.loader.events:emit("game.ready", {})

local Species = dofile("mods/national_dex_gen3/src/species.lua")
local items = run.loader.content.items
T.check(items ~= nil and items.frozen == true, game .. ": the item registry is frozen once mods have loaded")

-- the real registry behind a counting facade
local walks = 0
local facade = {
  each = function() walks = walks + 1; return items:each() end,
  get = function(_, id) return items:get(id) end,
}
local live = Species.itemIndex({ content = { items = facade } })
local frozenMod = { content = { items = facade } }
local memo = Species.itemIndex(frozenMod)
Species.freeze(frozenMod)

local slugs = { "linking-cord", "dawn-stone", "fire-stone", "thunder-stone", "kings-rock",
  "king's rock", "oval-stone", "protector", "metal-coat", "rare-candy", "master-ball",
  "no-such-item", "", "POTION", "potion", "exp-candy-xs", "honey", "destiny-knot" }
-- every registered id and display name too
local every = {}
for id in (function() local r = items:each(); if type(r) == "function" then return r end
  local i = 0; return function() i = i + 1; return r[i] end end)() do every[#every + 1] = id end
for _, id in ipairs(every) do
  slugs[#slugs + 1] = id
  local r = items:get(id)
  if type(r) == "table" and r.name then slugs[#slugs + 1] = tostring(r.name) end
end

local mismatches, first = 0, nil
for _, slug in ipairs(slugs) do
  local a, b = live(slug), memo(slug)
  if a ~= b then
    mismatches = mismatches + 1
    first = first or (tostring(slug) .. ": live " .. tostring(a) .. ", frozen " .. tostring(b))
  end
end
T.eq(mismatches, 0, game .. ": every slug, id and name answers the same frozen as live (" .. tostring(first) .. ")")

walks = 0
for _ = 1, 50 do for _, slug in ipairs({ "linking-cord", "dawn-stone", "fire-stone", "no-such-item" }) do memo(slug) end end
T.eq(walks, 0, game .. ": frozen, 200 lookups walk the registry no more (the table is built once)")
walks = 0
live("linking-cord")
T.eq(walks, 1, game .. ": before the freeze, every lookup is a fresh scan")
T.check(#every > 300, game .. ": checked against " .. #every .. " registered items")

-- the party screen's stone check (Evolution.itemCheck, every slot, every frame): Magneton with a
-- Fire Stone selected asks its Thunder Stone row's item name (src/conditional_evos.lua sameItem)
do
  local Evolution = require("src.core.game3.evolution")
  local Pokemon = require("src.core.game3.pokemon")
  local api = run.loader.exports.national_dex_gen3
  local mt = getmetatable(items)
  local real = mt and mt.__index and mt.__index.each
  local regWalks = 0
  rawset(items, "each", function(self, ...) regWalks = regWalks + 1; return real(self, ...) end)
  local magneton = { species = Pokemon.speciesFromName("MAGNETON"), level = 30, personality = 0 }
  local thunder, fire = live("thunder-stone"), live("fire-stone")
  T.eq(Evolution.itemCheck(magneton, thunder), api.slotOf("MAGNEZONE"), game .. ": Magneton evolves with a Thunder Stone")
  T.eq(Evolution.itemCheck(magneton, fire), nil, game .. ": and not with a Fire Stone")
  regWalks = 0
  for _ = 1, 60 do Evolution.itemCheck(magneton, fire) end
  rawset(items, "each", nil)
  T.check(regWalks <= 1, game .. ": 60 stone checks walk the item registry at most once (" .. regWalks .. ")")
end

T.finish("national_dex_gen3 item lookups (" .. game .. ")")
