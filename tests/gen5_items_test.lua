-- Standalone: luajit mods/national_dex_gen3/tests/gen5_items_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The evolution items this mod adds to Black and White, where the engine takes no new ones: the
-- registry, Bag, counters, evolutions, pictures, and saves that open with and without the mod.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)

local Inventory = require("src.core.game5.Inventory")
local Records = require("src.world.game5.Records")
local Progression = require("src.core.game5.Progression")
local Persistence = require("src.core.game5.Persistence")
local Profile = require("src.core.game5.Profile")
local Lifecycle = require("src.core.game5.Lifecycle")
local Shops = require("src.core.game5.script.Shops")
local Identity = require("src.core.game5.Identity")
local Codec = require("src.mods.gen5.Content").items

local vanilla = H.cart()
local plain = { items = Inventory.list(vanilla, setmetatable({ gender = "girl", stage = 0, balls = 0, potions = 0,
  inventory = { [80] = 1, [50] = 2, [149] = 3 } }, {})) }
local game = H.session(true)
local record = game.mods and game.mods.mods.national_dex_gen3
T.check(record and record.state == "loaded", "the mod loads (" .. tostring(record and (record.error or record.state)) .. ")")
T.eq(game.mods and #game.mods.errors or -1, 0, "with no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
if not (record and record.state == "loaded") then T.finish("national_dex_gen3 items " .. GAME) return end
local content, exports = game.mods.content, game.mods.exports.national_dex_gen3
local data, text, cart = game.battle.data, game.text, game.cart
local function number(id) return Records.number(game, "item", id) end

-- ------- the registry
local rows, ours = dofile("mods/national_dex_gen3/data/items.lua"), {}
for _, row in ipairs(rows) do
  if number(row.id) == row.index then ours[#ours + 1] = row end
end
T.eq(#ours, 28, "the 28 it lacks, at the numbers of the other games")
T.check(number("DUSK_STONE") and number("DUSK_STONE") <= 626 and number("PROTECTOR") <= 626, "it keeps its own")
do
  local font, bad, tall = require("src.core.game5.Font").new(cart), nil, nil
  for _, row in ipairs(ours) do
    local item = content.items:get(row.id)
    if not item or item.index ~= row.index or item.price ~= row.price then bad = bad or row.id end
    if Records.name(game, "item", row.index) ~= row.id then bad = bad or row.id end
    if text:get(54, row.index) ~= item.name or text:get(280, row.index):sub(1, #item.name) ~= item.name then bad = bad or row.id end
    local lines = 0
    for line in (text:get(53, row.index) .. "\n"):gmatch("(.-)\n") do
      lines = lines + 1
      if font:width(line) > 212 then tall = tall or row.id end
    end
    if lines > 3 or font:width(item.name) > 72 then tall = tall or row.id end
  end
  T.eq(bad, nil, "each reads back with its number, name and price")
  T.eq(tall, nil, "in the space the Bag has")
end
do
  local seen, count = {}, 0
  for id in content.items:each() do seen[id], count = true, count + 1 end
  T.check(seen.ICE_STONE and seen.SUN_STONE, count .. " items in the list, old and new")
  local item = game.mods.content.items
  T.eq(pcall(item.register, item, "X_ONE", { base = "TM01", index = 3000, name = "X", price = 10 }), false, "a machine can't be a base")
  T.eq(pcall(item.register, item, "X_TWO", { base = "SUN_STONE", index = 80, name = "X", price = 10 }), false, "nor a number of the cartridge's")
  T.eq(number("X_ONE") or number("X_TWO"), nil, "and neither is left behind")
end
do
  local wrong
  for n = 1, 626 do
    if cart:member("a/0/2/4", n) ~= vanilla:member("a/0/2/4", n) then wrong = wrong or n end
  end
  T.eq(wrong, nil, "the cartridge's items are untouched")
end

-- ------- the Bag
local p = H.player(game)
local ICE, SACHET, TART, CORD = number("ICE_STONE"), number("SACHET"), number("TART_APPLE"), number("LINKING_CORD")
T.eq(Inventory.count(p, ICE), 0, "none at first")
Inventory.add(p, 80, 2); Inventory.add(p, ICE, 3); Inventory.add(p, 50, 1); Inventory.add(p, 81, 1)
T.eq(table.concat(Inventory.list(cart, p), " "), "50 80 " .. ICE .. " 81 626", "in the order they came, by pocket")
T.eq(table.concat(Inventory.list(cart, { inventory = { [80] = 1, [50] = 2, [149] = 3 }, gender = "girl", stage = 0, balls = 0, potions = 0 }), " "),
  table.concat(plain.items, " "), "a Bag without them is listed as ever")
T.eq(Inventory.add(p, ICE, 997), false, "999 at most")
T.eq(Inventory.remove(p, ICE, 4), false, "never more than there are")
T.eq(Inventory.remove(p, ICE, 2) and Inventory.count(p, ICE), 1, "two thrown away")
p.money = 5000
local price = content.items:get("ICE_STONE").price
T.eq(Inventory.buy(cart, p, ICE, 1), true, "one bought")
T.eq(p.money, 5000 - price, "for its price")
T.eq(Inventory.sell(cart, p, ICE, 1) and p.money, 5000 - price / 2, "one sold for half")
T.check(Inventory.usable(cart, ICE), "a stone is used on a Pokemon")

-- ------- the counters
do
  local function sold(shop, badges)
    p.badges = {}
    for i = 1, badges do p.badges[i] = true end
    local list, seen = Shops.offer(game, shop).items, {}
    for _, id in ipairs(list) do if id > 626 then seen[#seen + 1] = id end end
    return #seen, list
  end
  local four, list = sold(15, 4)
  local eight = sold(15, 8)
  T.eq(list[1], 314, "Driftveil's incenses come first")
  T.check(four > 0 and four < eight, four .. " of ours with 4 Badges, " .. eight .. " with all")
  T.eq(eight, 44, "which is every one, the 14 that change a form, the Ability Patch and Ash's Cap")
  T.eq((sold(19, 8)), 44, "at Shopping Mall Nine too")
  T.eq((sold(255, 8)) + (sold(3, 8)) + (sold(18, 8)), 0, "and nowhere else")
  -- the Mega Stones (gen5_gimmicks_test.lua): the Market's herbs and that Mall's medicine
  local evolves, stray = {}, nil
  for _, row in ipairs(rows) do evolves[row.index] = true end
  local stones, herbs = sold(14, 8)
  for _, id in ipairs(herbs) do if evolves[id] then stray = id end end
  T.eq(stray, nil, "no evolution item among the Market's herbs")
  T.eq((sold(16, 8)), stones, "which have the same Mega Stones as the Mall's medicine")
  p.badges = {}
end

-- ------- evolutions
local function slotOf(id) return exports.slotOf(id) or Records.number(game, "species", id) end
local function wild(id, level) return Identity.wild(game.battle, p, slotOf(id), level, nil, { lead = {} }) end
local function becomes(mon, item, held)
  mon.item = held
  local found = Progression.target(data, p, mon, { item = item })
  return found and Records.name(game, "species", found.id) or nil
end
T.eq(becomes(wild("APPLIN", 20), TART), "FLAPPLE", "Applin by a Tart Apple")
T.eq(becomes(wild("APPLIN", 20), number("SWEET_APPLE")), "APPLETUN", "or a Sweet Apple")
T.eq(becomes(wild("APPLIN", 20), ICE), nil, "not by an Ice Stone")
T.eq(becomes(wild("VULPIX_ALOLA", 20), ICE), "NINETALES_ALOLA", "that is for Alolan Vulpix")
T.eq(becomes(wild("SCYTHER", 20), number("BLACK_AUGURITE")), "KLEAVOR", "Scyther by Black Augurite")
T.eq(becomes(wild("CHARCADET", 20), number("MALICIOUS_ARMOR")), "CERULEDGE", "Charcadet by its armor")
T.eq(becomes(wild("HAUNTER", 30), CORD), "GENGAR", "the Linking Cord is a trade")
T.eq(becomes(wild("ONIX", 30), CORD), nil, "Onix has nothing to trade with")
T.eq(becomes(wild("ONIX", 30), CORD, 233), "STEELIX", "but with a Metal Coat")
T.eq(becomes(wild("SPRITZEE", 30), CORD, SACHET), "AROMATISSE", "Spritzee with a Sachet")
T.eq(becomes(wild("CHANSEY", 30), CORD), nil, "the cord is nothing to Chansey")
do
  -- as the Bag does it: the item goes, the Pokemon changes
  local vulpix = wild("VULPIX_ALOLA", 20)
  p.party = { vulpix }
  Inventory.add(p, ICE, 1)
  local had = Inventory.count(p, ICE)
  local ok, _, found = Inventory.use(data, p, ICE, 1, nil, true)
  T.check(ok and found, "used on Alolan Vulpix")
  Progression.transform(data, p, vulpix, found)
  T.eq(vulpix.id, slotOf("NINETALES_ALOLA"), "it evolves")
  T.eq(Inventory.count(p, ICE), had - 1, "for one stone")
  local spritzee = wild("SPRITZEE", 30)
  p.party = { spritzee }
  Inventory.add(p, CORD, 1); Inventory.add(p, SACHET, 1)
  T.eq(Inventory.hold(cart, p, 1, SACHET), true, "Spritzee holds a Sachet")
  T.eq(Inventory.count(p, SACHET), 0, "from the Bag")
  ok, _, found = Inventory.use(data, p, CORD, 1, nil, true)
  if ok then Progression.transform(data, p, spritzee, found) end
  T.eq(spritzee.id, slotOf("AROMATISSE"), "and evolves by the cord")
  T.eq(spritzee.item, nil, "with the Sachet spent")
end
-- Gimmighoul's 999 Coins, where there is no Coin Case: what they cost at a Game Corner
do
  local mon, had = wild("GIMMIGHOUL", 20), p.money
  p.party = { mon }
  p.money = 19979
  T.eq(Progression.target(data, p, mon, { level = true }), nil, "Gimmighoul waits for 19,980")
  p.money = 20000
  local found = Progression.target(data, p, mon, { level = true })
  T.check(found, "and has them")
  if found then Progression.transform(data, p, mon, found) end
  T.eq(mon.id .. " " .. p.money, slotOf("GHOLDENGO") .. " 20", "it is Gholdengo, and they are spent")
  p.money = had
end
-- a Milcery with a sweet, by friendship or level
do
  local held, evolved = {}, 0
  for _, row in ipairs(ours) do held[#held + 1] = row.index end
  for _, item in ipairs(held) do
    local any
    for _, id in ipairs({ "MILCERY", "CLOBBOPUS", "URSARING", "BISHARP", "SLOWPOKE_GALAR", "SINISTEA", "POLTCHAGEIST",
      "KUBFU", "APPLIN", "DURALUDON", "SCYTHER", "CHARCADET", "SPRITZEE", "SWIRLIX", "VULPIX_ALOLA", "HAUNTER" }) do
      local mon = wild(id, 60)
      mon.friendship, p.party = 255, { mon }
      if becomes(mon, item) or becomes(mon, CORD, item) then any = true end
      mon.item = item
      if Progression.target(data, p, mon, { level = true }) then any = true end
    end
    if any then evolved = evolved + 1 end
  end
  T.check(evolved >= 26, evolved .. " of the 28 make somebody evolve")
end

-- ------- in a battle
do
  local holder = wild("SPRITZEE", 40)
  holder.item, p.party = SACHET, { holder }
  T.eq(data:valid(holder), true, "a holder may battle")
  T.eq(holder.item, SACHET, "and keeps what it holds")
  T.eq(game.battle:begin(p, "wild", { species = 143, level = 5 }), true, "it does")
  T.check(pcall(require("src.core.game5.battle.Gear").item, game.battle, holder), "what it holds does nothing")
  game.battle.state = nil
end

-- ------- the pictures: files as the game's own
do
  local picture = { getDimensions = function() return 32, 32 end, getPixel = function(_, x, y)
    if x < 4 then return 0, 0, 0, 0 end
    return x / 31, y / 31, 0, 1
  end }
  local List = assert(loadfile("mods/national_dex_gen3/src/gen5/items.lua"))()
  local tiles, palette = List.encode(picture)
  local Graphics = require("src.import.gen5.Graphics")
  local image, colours = Graphics.ncgr(tiles), Graphics.nclr(palette).colors
  T.eq(image.tileCount .. " " .. image.bpp, "16 8", "16 tiles of 256 colours")
  local wrong
  for y = 0, 31 do
    for x = 0, 31 do
      local n = image:getPixel(math.floor(y / 8) * 4 + math.floor(x / 8), x % 8, y % 8)
      if (n == 0) ~= (x < 4) then wrong = x .. "," .. y end
      if n > 0 and n < 255 and math.abs(colours[n + 1].r - x / 31 * 255) > 1 then wrong = x .. "," .. y end
    end
  end
  T.eq(wrong, nil, "each dot in its place and colour")
end

-- ------- the save
p = H.player(game)
p.modData = nil
local function bag(q) return Inventory.count(q, ICE) .. " " .. Inventory.count(q, SACHET) .. " " .. Inventory.count(q, 80) end
local holder, boxed, cared = wild("SPRITZEE", 40), wild("EEVEE", 20), wild("SNIVY", 10)
p.party = { wild("SNIVY", 50), holder }
p.boxes = { [2] = { [5] = boxed } }
holder.item, boxed.item = SACHET, TART
for _, mon in ipairs({ p.party[1], holder, boxed, cared }) do require("src.core.game5.Party").register(p, mon) end
Inventory.add(p, 80, 1); Inventory.add(p, ICE, 7); Inventory.add(p, 81, 1); Inventory.add(p, SACHET, 2)
local order = table.concat(Inventory.list(cart, p), " ")
p.modData = { national_dex_gen3 = { kept = 5 } }
T.eq(Profile.valid(p, game.field, game.battle), true, "the engine finds nothing wrong with the player")
local ok, why = Persistence.write(game)
T.eq(ok, true, "it saves (" .. tostring(why) .. ")")
T.eq(bag(p) .. " " .. tostring(holder.item) .. " " .. tostring(boxed.item) .. " " .. tostring(holder.ndxItem),
  "7 2 1 " .. SACHET .. " " .. TART .. " nil", "and play goes on with everything in place")
T.eq(table.concat(Inventory.list(cart, p), " "), order, "in the same order")
T.eq(p.modData.national_dex_gen3.bag, nil, "with nothing twice")

local function each(q, visit)
  for _, mon in ipairs(q.party) do visit(mon) end
  for _, box in pairs(q.boxes) do for _, mon in pairs(box) do visit(mon) end end
end
local function clean(q)
  for id in pairs(q.inventory) do if id > 626 then return false end end
  for _, id in ipairs(q.bagOrder or {}) do if id > 626 then return false end end
  local fine = true
  each(q, function(mon) if (mon.item or 0) > 626 then fine = false end end)
  return fine
end
local q = Persistence.read(game)
T.check(q and clean(q), "no number of ours is in the engine's own fields")
-- a save that fails leaves the player as they were
do
  local fs = require("src.core.SaveData").persistenceFs()
  local keep = fs.write
  fs.write = function() error("disk") end
  T.eq((Persistence.write(game)), false, "a save that fails says so")
  fs.write = keep
  T.eq(bag(p) .. " " .. tostring(holder.item), "7 2 1 " .. SACHET, "and takes nothing")
end
H.close(game)
T.eq(Codec.add == nil and Records.name(game, "item", ICE), nil, "a session that ends takes the items with it")

-- without the mod
game = H.session(false)
local err
q, _, _, err = Persistence.read(game)
T.check(q, "the save opens without the mod (" .. tostring(err) .. ")")
T.eq(q and Inventory.count(q, 80), 1, "with the cartridge's items")
T.eq(table.concat(Inventory.list(game.cart, q), " "), "80 81 626", "and only those")
game.player = q
local eevee = q.boxes[2][5]
T.eq(eevee.item, nil, "Eevee's hand is empty")
eevee.item = 229
T.eq(Persistence.write(game), true, "it saves again, Eevee with an Everstone")

-- and with it once more, the way CONTINUE does it
game = H.session(true)
q = Persistence.read(game)
game.player = q
Lifecycle.enter(game, false)
T.eq(game.player, q, "CONTINUE")
T.eq(bag(q), "7 2 1", "the Bag has them back")
eevee = q.boxes[2][5]
T.eq(eevee.item, 229, "Eevee keeps its Everstone")
T.eq(Inventory.count(q, TART), 1, "and its Tart Apple is in the Bag")
local spritzee
each(q, function(mon) if mon.item == SACHET then spritzee = mon end end)
if not spritzee then for _, mon in ipairs(q.orphaned and q.orphaned.mons or {}) do if mon.item == SACHET then spritzee = mon end end end
T.check(spritzee, "Spritzee holds its Sachet")
T.eq(q.modData.national_dex_gen3.kept, 5, "the rest of the mod's data is as it was")
ok, why = Lifecycle.write(game)
T.eq(ok, true, "and it saves as the game does (" .. tostring(why) .. ")")
T.eq(bag(q), "7 2 1", "nothing doubled")
q = Persistence.read(game)
game.player, game.adopted = q, nil
Lifecycle.enter(game, false)
T.eq(bag(q) .. " " .. Inventory.count(q, TART), "7 2 1 1", "nor after another CONTINUE")
H.close(game)
T.finish("national_dex_gen3 items " .. GAME)
