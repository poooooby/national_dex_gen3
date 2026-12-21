-- Standalone: luajit mods/national_dex_gen3/tests/gimmick_marts_test.lua
-- (from the gen1recomp root; reads every imported cart's Mart lists).
--
-- data/gimmick_marts.lua puts the Mega Stones, Z-Crystals and Tera Shards in the Marts, each town
-- by its Gym, the League's Mart the rest. This proves the data is whole (every slug is one the
-- POWER EXPRESS machine sells; every machine item has a store in every region; no item in two
-- town stores of one region), that every store is found in every imported cart (Gen 3 by its
-- exact stock, Red by its clerk's map, Gold by the start of its stock: one store, not none, not
-- several), and that src/gimmick_marts.lua opens a town's shelf with its Gym badge and each item
-- at the machine's badge count, restocks a Gen 3 list in place (nothing twice, the list's own
-- items kept) and hands Red / Gold a copy.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local root = (arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/.."
local data = dofile(root .. "/data/gimmick_marts.lua")
local machines = dofile(root .. "/data/vending.lua")
local gimmicks = dofile(root .. "/data/gimmicks.lua")
local M = dofile(root .. "/src/gimmick_marts.lua")

local all, gates = M.fromMachine(machines)
T.check(#all > 140, "the machine's items are read (" .. #all .. ")")
local onMachine = {}
for _, slug in ipairs(all) do onMachine[slug] = true end
local index = {}
for _, r in ipairs(gimmicks.items) do index[r.slug] = r.index end

-- ------------------------------------------------------------------------------ the data

for regionName, region in pairs(data.regions) do
  local seen = {}
  for _, s in ipairs(region.stores) do
    for _, slug in ipairs(s.items) do
      T.check(onMachine[slug], ("%s %s: %s is on the machine"):format(regionName, s.key, slug))
      if not s.extra then
        T.check(not seen[slug], ("%s: %s is in one town store only (%s, %s)"):format(regionName, slug,
          tostring(seen[slug]), s.key))
        seen[slug] = s.key
      end
    end
    T.check(s.badge == nil or (s.badge >= 1 and s.badge <= 8), regionName .. " " .. s.key .. ": a badge 1-8")
  end
end

-- every machine item is sold somewhere in every game
for game in pairs(data.platforms) do
  local plan = M.plan(data, game, all)
  local sold = {}
  for _, key in ipairs(plan.order) do
    for _, slug in ipairs(plan.stores[key].items) do sold[slug] = true end
  end
  local missing = {}
  for _, slug in ipairs(all) do if not sold[slug] then missing[#missing + 1] = slug end end
  T.eq(#missing, 0, game .. ": every item has a Mart (" .. table.concat(missing, ", ") .. ")")
  local league = data.regions[data.platforms[game][2]].league
  T.check(plan.stores[league] and plan.stores[league].league, game .. ": its League sells the rest")
end

-- the League takes what no town of its region sells; Four Island does not take Lorelei's Ice away
local fr = M.plan(data, "firered", all)
local function sells(plan, key, slug)
  for _, s in ipairs(plan.stores[key] and plan.stores[key].items or {}) do if s == slug then return true end end
  return false
end
T.check(sells(fr, "indigo", "glalitite") and sells(fr, "four-island", "glalitite"),
  "FireRed: Glalitite at the Indigo Plateau and Four Island")
T.check(not sells(fr, "indigo", "venusaurite") and sells(fr, "celadon", "venusaurite"),
  "FireRed: Venusaurite at Celadon only")
T.check(sells(fr, "indigo", "stellar-shard"), "FireRed: the Stellar Shard at the League")
local red = M.plan(data, "red", all)
T.check(red.stores["four-island"] == nil and sells(red, "indigo", "icium-z"), "Red: no Four Island; Icium Z at the League")
local gold = M.plan(data, "gold", all)
T.check(sells(gold, "ecruteak", "firium-z") and not sells(gold, "indigo", "firium-z"),
  "Gold: Fire at Ecruteak (the Burned Tower), not the League")
T.check(sells(gold, "indigo", "psychium-z") and sells(gold, "saffron", "psychium-z"),
  "Gold: Psychic at the League (no Johto town) and at Saffron in Kanto")
T.check(gold.stores.cinnabar == nil, "Gold: no Cinnabar Mart")
local em = M.plan(data, "emerald", all)
T.check(sells(em, "sootopolis", "blue-orb") and sells(em, "ever-grande", "ghostium-z"),
  "Emerald: the Orbs at Sootopolis, Ghost at Ever Grande")

-- ------------------------------------------------------------------------------ the carts

local function gen3Stores(game)
  local path = game .. "/data/generated/gba/scripts/marts.lua"
  local f = io.open(path)
  if not f then return nil end
  f:close()
  local pack = dofile(path)
  local out, seen = {}, {}
  for _, e in pairs(pack.marts or pack) do
    if type(e) == "table" and e.items and e.ptr and not seen[e.ptr] then
      seen[e.ptr] = true
      out[#out + 1] = e
    end
  end
  return out
end
local function same(list, want)
  if #list ~= #want then return false end
  for i = 1, #list do if tonumber(list[i]) ~= want[i] then return false end end
  return true
end

local carts = {}
for _, game in ipairs({ "firered", "leafgreen", "ruby", "sapphire", "emerald" }) do
  local stores = gen3Stores(game)
  carts[game] = stores
  if stores then
    local plan = M.plan(data, game, all)
    for _, key in ipairs(plan.order) do
      for _, stock in ipairs(data.where.gen3[key]) do
        local hits = 0
        for _, e in ipairs(stores) do if same(e.items, stock) then hits = hits + 1 end end
        T.eq(hits, 1, game .. " " .. key .. ": its stock is exactly one store")
      end
    end
    print(game .. ": " .. #plan.order .. " Marts found")
  else
    print(game .. " not imported: its stores are not checked")
  end
end

for _, game in ipairs({ "red", "blue", "yellow" }) do
  local path = game .. "/data/generated/text_pointers.lua"
  local f = io.open(path)
  if f then
    f:close()
    local pointers = dofile(path)
    for key, w in pairs(data.where.gen1) do
      local hits = 0
      for _, e in pairs(pointers[w.map] or {}) do
        if type(e) == "table" and e.mart then
          local has = not w.has
          for _, id in ipairs(e.mart) do if id == w.has then has = true end end
          if has then hits = hits + 1 end
        end
      end
      T.eq(hits, 1, game .. " " .. key .. ": one clerk on " .. w.map)
    end
    print(game .. ": its clerks found")
  else
    print(game .. " not imported: its stores are not checked")
  end
end

for _, game in ipairs({ "gold", "silver", "crystal" }) do
  local path = game .. "/data/generated/marts.lua"
  local f = io.open(path)
  if f then
    f:close()
    local marts = dofile(path)
    for key, prefix in pairs(data.where.gen2) do
      local hits = 0
      for _, list in ipairs(marts.lists) do
        local ok = #list >= #prefix
        for i = 1, #prefix do if list[i] ~= prefix[i] then ok = false end end
        if ok then hits = hits + 1 end
      end
      T.eq(hits, 1, game .. " " .. key .. ": its stock starts one store only")
    end
    print(game .. ": its stores found")
  else
    print(game .. " not imported: its stores are not checked")
  end
end

-- ------------------------------------------------------------------------------ the shelf

local badges = {}
local function has(region, n) return badges[region .. n] == true end
local function count()
  local n = 0
  for _ in pairs(badges) do n = n + 1 end
  return n
end
local function give(region, ...)
  for _, n in ipairs({ ... }) do badges[region .. n] = true end
end

T.eq(#M.shelf(fr, "pewter", has, count, gates), 0, "Pewter: nothing before the Boulder Badge")
give("kanto", 1)
T.eq(#M.shelf(fr, "pewter", has, count, gates), 0, "Pewter: nothing with 1 badge (the Mega Ring comes at 2)")
give("kanto", 2)
local pewter = M.shelf(fr, "pewter", has, count, gates)
local function listHas(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end
T.check(listHas(pewter, "aerodactylite") and not listHas(pewter, "rockium-z"),
  "Pewter at 2 badges: Aerodactylite, not yet Rockium Z (the Z-Ring comes at 4)")
T.check(not listHas(pewter, "diancite"), "and not Diancite (a legendary's: 8 badges)")
T.eq(#M.shelf(fr, "vermilion", has, count, gates), 0, "Vermilion waits for the Thunder Badge")
give("kanto", 3, 4, 5, 6)
pewter = M.shelf(fr, "pewter", has, count, gates)
T.check(listHas(pewter, "rockium-z") and listHas(pewter, "rock-shard"), "Pewter at 6 badges: Rockium Z and the Rock Shard")
T.check(#M.shelf(fr, "lavender", has, count, gates) > 0, "Lavender (no Gym) opens on the badge count alone")
give("kanto", 7, 8)
T.check(listHas(M.shelf(fr, "pewter", has, count, gates), "diancite"), "Diancite at 8 badges")
T.check(listHas(M.shelf(fr, "indigo", has, count, gates), "red-orb"), "the Red Orb at the League")

-- ------------------------------------------------------------------------------ the wraps

local idOf = function(slug) return index[slug] end

-- Gen 3: FireRed's real stores through a stand-in Marts module
if carts.firered then
  local byKey = {}
  for _, e in ipairs(carts.firered) do
    local copy = {}
    for i, v in ipairs(e.items) do copy[i] = v end
    byKey[e.key] = copy
  end
  local fake = { itemsFor = function(key) return byKey[key], { key = key } end }
  local loaded = { ["src.core.game3.marts"] = fake,
    ["src.core.game3.scripting.flags"] = {
      countBadges = function() return count() end,
      getBadgesMask = function()
        local m = 0
        for n = 1, 8 do if badges["kanto" .. n] then m = m + 2 ^ (n - 1) end end
        return m
      end },
    ["src.core.game3.scripting.space"] = { store = {} } }
  local req = function(name) return assert(loaded[name], name) end
  badges = {}
  T.check(M.installGen3({ require = req, plan = fr, where = data.where.gen3, gates = gates, idOf = idOf }),
    "Gen 3: installs over Marts.itemsFor")
  local before = fake.itemsFor
  M.installGen3({ require = req, plan = fr, where = data.where.gen3, gates = gates, idOf = idOf })
  T.check(fake.itemsFor == before, "and wraps it once")
  local function keyOf(stock)
    for k, items in pairs(byKey) do if same(items, stock) then return k end end
  end
  local cer = keyOf({ 4, 22, 13, 14, 18, 17, 15, 85, 86 })
  local list = fake.itemsFor(cer)
  T.eq(#list, 9, "Cerulean before the Cascade Badge: its own 9")
  give("kanto", 1, 2)
  local same1 = fake.itemsFor(cer)
  T.check(same1 == list, "the list keeps its identity")
  T.check(listHas(list, index["blastoisinite"]) and listHas(list, 4), "the Cascade Badge: Blastoisinite on sale, the Poke Ball kept")
  local n = #list
  fake.itemsFor(cer)
  T.eq(#list, n, "asking again adds nothing twice")
  give("kanto", 3, 4)
  fake.itemsFor(cer)
  T.check(listHas(list, index["waterium-z"]) and #list > n, "a badge later: Waterium Z joins")
  local vir = keyOf({ 4, 13, 14, 18 })
  T.eq(#fake.itemsFor(vir), 4, "Viridian waits for the Earth Badge")
else
  print("firered not imported: the Gen 3 wrap is not checked")
end

-- Red: a stand-in ShopMenu, by the clerk's map
do
  badges = {}
  local made
  local ShopMenu = { new = function(game, stock) made = stock; return {} end }
  local inventory = {}
  local Badges = { list = function() return { { id = "BOULDERBADGE" }, { id = "CASCADEBADGE" }, { id = "THUNDERBADGE" },
      { id = "RAINBOWBADGE" }, { id = "SOULBADGE" }, { id = "MARSHBADGE" }, { id = "VOLCANOBADGE" }, { id = "EARTHBADGE" } } end,
    itemFor = function(e) return e.id end,
    count = function() local n = 0 for _ in pairs(inventory) do n = n + 1 end return n end }
  local game = { save = { inventory = inventory }, data = {}, overworld = { map = { def = { label = "CeladonMart5F" } } } }
  local loaded = { ["src.ui.ShopMenu"] = ShopMenu, ["src.inventory.Badges"] = Badges }
  local req = function(name) return assert(loaded[name], name) end
  local nameOf = function(slug) return slug:upper():gsub("%-", "_") end
  T.check(M.installGen12({ require = req, generation = 1, plan = red, where = data.where.gen1, gates = gates,
    idOf = nameOf, game = function() return game end }), "Red: installs over ShopMenu.new")
  local xItems = { "X_ACCURACY", "GUARD_SPEC", "DIRE_HIT", "X_ATTACK", "X_DEFEND", "X_SPEED", "X_SPECIAL" }
  ShopMenu.new(game, xItems)
  T.eq(#made, 7, "Celadon 5F before the Rainbow Badge: its own 7")
  for _, b in ipairs({ "BOULDERBADGE", "CASCADEBADGE", "THUNDERBADGE", "RAINBOWBADGE" }) do inventory[b] = true end
  ShopMenu.new(game, xItems)
  T.check(listHas(made, "VENUSAURITE") and #xItems == 7, "the Rainbow Badge: Venusaurite, on a copy")
  local vitamins = { "HP_UP", "PROTEIN", "IRON", "CARBOS", "CALCIUM" }
  ShopMenu.new(game, vitamins)
  T.eq(#made, 5, "the other clerk on 5F (the vitamins) is left alone")
end

-- Gold: a stand-in MartMenu, by the start of its stock
do
  badges = {}
  local player = { badges = {}, kantoBadges = {} }
  local game = { save = { player = player } }
  local MartMenu = {}
  local lists = { { "CHARCOAL", "POKE_BALL", "POTION" } }
  MartMenu.inventory = function(_, martId) return lists[martId + 1] end
  local loaded = { ["src.ui.gen2.MartMenu"] = MartMenu, ["src.world.gen2.FieldMoves"] = {
    JOHTO_BADGES = { "ZEPHYR", "HIVE", "PLAIN", "FOG", "MINERAL", "STORM", "GLACIER", "RISING" },
    KANTO_BADGES = { "BOULDER", "CASCADE", "THUNDER", "RAINBOW", "SOUL", "MARSH", "VOLCANO", "EARTH" } } }
  local req = function(name) return assert(loaded[name], name) end
  local nameOf = function(slug) return slug:upper():gsub("%-", "_") end
  T.check(M.installGen12({ require = req, generation = 2, plan = gold, where = data.where.gen2, gates = gates,
    idOf = nameOf, game = function() return game end }), "Gold: installs over MartMenu.inventory")
  T.eq(#MartMenu.inventory(nil, 0), 3, "Azalea before the Hive Badge: its own 3")
  player.badges.ZEPHYR, player.badges.HIVE = true, true
  local got = MartMenu.inventory(nil, 0)
  T.check(listHas(got, "SCIZORITE") and #lists[1] == 3, "the Hive Badge (kept by name): Scizorite, on a copy")
  T.check(not listHas(got, "BUGINIUM_Z"), "Buginium Z waits for the Z-Ring's 4 badges")
  player.kantoBadges.BOULDER, player.kantoBadges.CASCADE = true, true
  T.check(listHas(MartMenu.inventory(nil, 0), "BUGINIUM_Z"), "Kanto's badges count toward the 4")
end

-- the real mod on Red and Gold: the wrap is made on the engine's own screens, and a shelf comes
-- back in the game's own item ids once the badges are won
if not _G.love then _G.love = require("tests.love_stub") end
local H = dofile(root .. "/tests/_gen12.lua")
for _, version in ipairs({ "red", "gold" }) do
  local okL, run = pcall(H.load, version)
  if okL and run then
    local gen = H.GENERATION[version]
    local save = gen == 1 and { inventory = {} } or { player = { badges = {}, kantoBadges = {} } }
    local game = { data = run.data, save = save,
      overworld = { map = { def = { label = "CeladonMart5F" } } } }
    require("src.mods.Runtime").emit("game.ready", { game = game })
    if gen == 1 then
      local ShopMenu = require("src.ui.ShopMenu")
      local hub = ShopMenu.__ndxGimmickMarts
      T.check(hub and hub.state, "red: the mod wraps the engine's ShopMenu.new")
      for _, b in ipairs({ "BOULDERBADGE", "CASCADEBADGE", "THUNDERBADGE", "RAINBOWBADGE" }) do save.inventory[b] = true end
      local ids = hub and hub.state.ids("celadon") or {}
      T.check(#ids > 0 and run.data.items[ids[1]] ~= nil,
        "red: Celadon sells a registered item once the Rainbow Badge is won (" .. tostring(ids[1]) .. ")")
    else
      local MartMenu = require("src.ui.gen2.MartMenu")
      T.check(MartMenu.__ndxGimmickMarts and MartMenu.__ndxGimmickMarts.state, "gold: the mod wraps MartMenu.inventory")
      local marts = run.data.gen2Marts
      if marts then
        local before = #MartMenu.inventory(marts, 3)
        save.player.badges.ZEPHYR, save.player.badges.HIVE = true, true
        local after = MartMenu.inventory(marts, 3)
        T.check(#after > before and run.data.items[after[#after]] ~= nil,
          "gold: Azalea (mart 3) sells more after the Hive Badge, in registered items (" .. tostring(after[#after]) .. ")")
      else
        print("gold: no gen2Marts in the test data; the shelf is not read")
      end
    end
    run.release()
  else
    print(version .. " not loaded: " .. tostring(run))
  end
end

T.finish("national_dex_gen3 gimmick marts")
