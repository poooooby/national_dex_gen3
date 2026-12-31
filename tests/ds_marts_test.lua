-- Standalone: luajit mods/national_dex_gen3/tests/ds_marts_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The themed Marts on the DS games (src/gen4/marts.lua, data/ds_marts.lua): each store is one the cartridge has, a town's
-- shelf opens with its Badge, the League has the rest, and nothing else on a shelf changes.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local root = "mods/national_dex_gen3/"
local rule, data = dofile(root .. "src/gimmick_marts.lua"), dofile(root .. "data/ds_marts.lua")
local all, gates = rule.fromMachine(dofile(root .. "data/vending.lua"))
local onSale = {}
for _, slug in ipairs(all) do onSale[slug] = true end

-- ------- the data
for name, region in pairs(data.regions) do
  local seen = {}
  for _, store in ipairs(region.stores) do
    for _, slug in ipairs(store.items) do
      T.check(onSale[slug], name .. ": the machine sells " .. slug)
      T.check(not seen[slug], name .. ": once only: " .. slug)
      seen[slug] = true
    end
  end
end

local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local p
if FIVE then p = H.player(game)
else
  p = H.duel(game.cart, { { 155, 20, { 33 } } }, { { 16, 5, { 33 } } }).player
  game.player = p
  p.eggReturned = true
end
local module = require(FIVE and "src.core.game5.script.Shops" or "src.core.game4.Mart")
local hub = module.__ndxTowns
T.check(hub and hub.on, "the towns are open")
local plan = hub.on.plan

local function badges(n, one)
  p.badges, p.badgeSet = FIVE and {} or 0, {}
  if FIVE then for i = 1, n do p.badges[i] = true end
  else
    for i = 0, n - 1 do p.badgeSet[tostring(i)] = true end
    if one then p.badgeSet[tostring(one)] = true end
    p.badges = n + (one and 1 or 0)
  end
end
local where = data.where[data.platforms[GAME][1]]
local function shelf(key)
  local at = where[key]
  p.map = at.map or 1
  if FIVE then return module.offer(game, 0xff).items end
  return module.stock(p, at.clerk or "normal")
end
local function has(list, id) for _, one in ipairs(list) do if one == id then return true end end return false end

-- every store is a real one, of its town
if FIVE then
  local names = { striaton = "Striaton City", nacrene = "Nacrene City", castelia = "Castelia City", nimbasa = "Nimbasa City",
    driftveil = "Driftveil City", mistralton = "Mistralton City", icirrus = "Icirrus City", opelucid = "Opelucid City",
    undella = "Undella Town", league = "Pokémon League" }
  local ReturnPoints = require("src.core.game5.field.ReturnPoints")
  local headers = game.cart:member("a/0/1/2", 0)
  for key, at in pairs(where) do
    local zone = tonumber(at.map:match("%d+"))
    T.check(ReturnPoints.forZone(zone), key .. " is a Pokémon Center")
    T.eq(game.battle.data.text:get(89, headers:byte(zone * 48 + 27)), names[key], key .. "'s own")
  end
else
  local Maps = require("src.core.game4.Maps")
  local rows = Maps.all or Maps
  for key, at in pairs(where) do
    if at.map then T.check(tostring(rows[at.map].name):find("Mart"), key .. " is a Mart: " .. tostring(rows[at.map].name)) end
  end
end

badges(0)
local plain = {}
for key in pairs(where) do plain[key] = #shelf(key) end
badges(FIVE and 8 or 16)
local sold = {}
for key in pairs(where) do
  local list, twice = shelf(key), {}
  T.check(#list > plain[key], key .. " has more at the end")
  for _, id in ipairs(list) do
    T.check(not twice[id], key .. " has " .. id .. " once")
    twice[id], sold[id] = true, true
  end
end
for _, key in ipairs(plan.order) do T.check(where[key], key .. " stands somewhere") end
do
  local missing = 0
  for _, id in ipairs(hub.on.ids(FIVE and "league" or "indigo")) do if not sold[id] then missing = missing + 1 end end
  T.eq(missing, 0, "the League's are on its counter")
  -- all of the machine's are somewhere in the first region
  local slugs = {}
  for _, key in ipairs(plan.order) do
    if plan.stores[key].region ~= "kanto" then for _, slug in ipairs(plan.stores[key].items) do slugs[slug] = true end end
  end
  for _, slug in ipairs(all) do T.check(slugs[slug], slug .. " is sold in a town or at the League") end
end

-- a town waits for its Gym, an item for its own Badges
local town, badge = FIVE and "nimbasa" or "ecruteak", 4
badges(3)
local before = shelf(town)
badges(4)
local after = shelf(town)
T.check(#after > #before + 1, "the shelf opens with the Badge (" .. #before .. " -> " .. #after .. ")")
badges(8)
T.check(#shelf(town) >= #after, "and fills with more of them")
if not FIVE then
  badges(4)
  T.eq(#hub.on.ids("vermilion"), 0, "Vermilion's waits")
  badges(8, 10)
  T.check(#hub.on.ids("vermilion") > 0, "for the Thunder Badge")
  T.eq(#hub.on.ids("pewter"), 0, "whichever came first in Kanto")
  p.map = 68
  T.eq(#module.stock(p, "normal") < 30, true, "Cherrygrove has no Gym")
else
  p.map = "zone:398"
  local n = #module.offer(game, 0xff).items
  hub.on, plan = nil, hub.on
  T.eq(#module.offer(game, 0xff).items, n, "Accumula has no Gym")
  hub.on = plan
end
H.close(game)
T.check(not hub.on, "gone with the session")
T.finish("national_dex_gen3 DS Marts")
