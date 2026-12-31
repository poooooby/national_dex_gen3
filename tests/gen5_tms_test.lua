-- Standalone: luajit mods/national_dex_gen3/tests/gen5_tms_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The TMs of the newer moves on Black / White: the list, who learns them, teaching, the Bag and its
-- screens, the counters, and a save with them.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local Inventory, Shops = require("src.core.game5.Inventory"), require("src.core.game5.script.Shops")
local Records, Identity = require("src.world.game5.Records"), require("src.core.game5.Identity")
local Shop = require("src.core.game5.menu.Shop")

local vanilla = H.cart()
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "the mod loads (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local content, exports = game.mods.content, game.mods.exports.national_dex_gen3
local data, text, cart = game.battle.data, game.text, game.cart
local function item(id) return Records.number(game, "item", id) end
local function move(id) return (assert(Records.number(game, "move", id), id)) end
local function slotOf(id) return exports.slotOf(id) or Records.number(game, "species", id) end

-- ------- the list
local taught, ours, byMove, last = {}, {}, {}, 95
for n = 328, 425 do taught[Inventory.info(cart, n).machine] = n end
for n = 618, 620 do taught[Inventory.info(cart, n).machine] = n end
do
  local font, wrong = require("src.core.game5.Font").new(cart), nil
  for _, row in ipairs(dofile("mods/national_dex_gen3/data/tms.lua")) do
    local n = Records.number(game, "move", row.move)
    if n and not taught[n] then
      last = last + 1
      local id = "TM" .. last
      local record, info = content.items:get(id), Inventory.info(cart, row.index)
      if not record or record.index ~= row.index or item(id) ~= row.index or record.price ~= row.price
        or not info or info.machine ~= n or info.pocket ~= 2 or info.price ~= row.price
        or not record.machine or record.machine.number ~= last or record.machine.move ~= row.move
        or Shop.number(row.index) ~= last or text:get(54, row.index) ~= id then wrong = wrong or id end
      local lines = 0
      for line in ((record and record.description or "") .. "\n"):gmatch("(.-)\n") do
        lines = lines + 1
        if font:width(line) > 212 then wrong = wrong or id .. " is wide" end
      end
      if lines > 3 or not record or #record.description < 5 then wrong = wrong or id .. " text" end
      ours[#ours + 1], byMove[row.move] = row, row.index
    end
  end
  T.eq(#ours, 82, "82 TMs for the moves its own don't teach")
  T.eq(wrong, nil, "each with its number, move, price and a text that fits")
  T.eq(item("TM96"), 1100, "TM96 is the first, Fire Fang")
  T.eq(last, 177, "TM177 the last")
  T.eq(Shop.number(328) .. " " .. Shop.number(620), "1 95", "the cartridge's own keep their numbers")
  T.eq(content.items:get("TM01").machine.number, 1, "and are listed as they were")
end

-- ------- who can learn them
do
  local wrong
  for _, row in ipairs(ours) do
    local species = {}
    for _, dex in ipairs(row.dex) do species[dex] = true end
    for dex = 1, 649 do
      if Inventory.learns(cart, dex, row.index) ~= (species[dex] == true) then wrong = wrong or row.id .. " " .. dex end
    end
    for _, dex in ipairs(row.dex) do
      local slot = dex > 1025 and 1301 + dex - 1026 or dex + 64
      if dex > 649 and not Inventory.learns(cart, slot, row.index) then wrong = wrong or row.id .. " slot " .. slot end
    end
    for _, id in ipairs(row.forms or {}) do
      local slot = exports.slotOf(id)
      if slot and not Inventory.learns(cart, slot, row.index) then wrong = wrong or row.id .. " " .. id end
    end
  end
  T.eq(wrong, nil, "everyone data/tms.lua names, and nobody else")
  T.eq(Inventory.learns(cart, 143, 328), Inventory.learns(vanilla, 143, 328), "the cartridge's own go by its records")
end

-- ------- teaching
local p = H.player(game)
local function wild(id, level) return Identity.wild(game.battle, p, slotOf(id), level, nil, { lead = {} }) end
local FANG, PRESS = byMove.FIRE_FANG, byMove.BODY_PRESS
do
  local growlithe, magikarp, snorlax = wild("GROWLITHE", 5), wild("MAGIKARP", 5), wild("SNORLAX", 60)
  p.party = { growlithe, magikarp, snorlax }
  growlithe.moves = { growlithe.moves[1] }
  T.eq(Inventory.add(p, FANG, 2), false, "one of each at most")
  T.eq(Inventory.add(p, FANG), true, "one goes in the Bag")
  T.eq(Inventory.add(p, FANG), false, "a second one doesn't")
  T.check(Inventory.usable(cart, FANG), "it is used on a Pokemon")
  local function knows(mon, n) for i, m in ipairs(mon.moves) do if m.id == n then return i end end end
  local ok, words = Inventory.use(data, p, FANG, 1)
  T.check(ok and knows(growlithe, move("FIRE_FANG")), "Growlithe learns Fire Fang (" .. tostring(words):gsub("\n", " ") .. ")")
  T.eq(Inventory.count(p, FANG), 1, "and the TM stays, as the cartridge's own")
  T.eq((Inventory.use(data, p, FANG, 1)), false, "it knows it already")
  T.eq((Inventory.use(data, p, FANG, 2)), false, "Magikarp can't")
  Inventory.add(p, PRESS)
  T.eq(#snorlax.moves, 4, "Snorlax knows four moves")
  ok = Inventory.use(data, p, PRESS, 3, 2)
  T.check(ok and snorlax.moves[2].id == move("BODY_PRESS"), "and forgets one for Body Press, a move the cartridge lacks")
  T.eq(Inventory.hold(cart, p, 1, FANG), false, "nobody holds a TM")
  T.eq((Inventory.sell(cart, p, FANG, 1)), false, "nor sells one")
end

-- ------- an Egg has what the father learned from one, if its kind learns it
do
  local Breeding = require("src.core.game5.Breeding")
  local body = move("BODY_PRESS")
  local function egg(id, moves)
    local mother, father = wild(id, 40), wild(id, 40)
    mother.gender, father.gender, mother.moves, father.moves = 1, 0, { { id = 33, pp = 5 } }, {}
    for i, n in ipairs(moves) do father.moves[i] = { id = n, pp = 5 } end
    local out = {}
    for _, slot in ipairs(Breeding.create(data, mother, father, p).moves) do out[slot.id] = true end
    return out
  end
  T.check(egg("SNORLAX", { body, 33 })[body], "a Snorlax's Egg has Body Press")
  T.check(not egg("SNORLAX", { 33 })[body], "not of its own accord")
  T.check(not egg("GROWLITHE", { body, 53 })[body], "Growlithe's kind doesn't learn it")
  T.check(egg("GROWLITHE", { body, 53 })[53], "Flamethrower is a TM of the cartridge's, as before")
  T.eq(Inventory.info(cart, 626).machine, Inventory.info(vanilla, 626).machine, "and nothing else became a machine")
end

-- ------- the Bag and its screens
do
  Inventory.add(p, 80, 1); Inventory.add(p, 620, 1); Inventory.add(p, 328, 1); Inventory.add(p, 420, 1)
  local seen = {}
  for _, id in ipairs(Inventory.list(cart, p)) do if Inventory.info(cart, id).pocket == 2 then seen[#seen + 1] = id end end
  T.eq(table.concat(seen, " "), "328 620 420 " .. FANG .. " " .. PRESS, "behind the cartridge's, by number")
  -- the line over the picture has its number: what the Bag's draw asks for while ours is chosen
  local Bag, before, drawn = require("src.core.game5.Bag"), text:get(3, 69), {}
  local any = setmetatable({}, { __index = function() return 1 end })
  local function shows(id)
    drawn = {}
    pcall(Bag.draw, setmetatable({ items = { id }, cursor = 1, bagList = { upper = 1, panels = any, items = any },
      font = { draw = function(_, line) drawn[#drawn + 1] = line end } }, { __index = game }), 1)
    return drawn[1]
  end
  T.eq(shows(PRESS), "No. " .. Shop.number(PRESS) .. "  Body Press", "the line over its picture")
  T.eq(shows(FANG), "No. 96  Fire Fang", "with two digits too")
  T.eq(shows(620), "No. 95  Snarl", "as the cartridge's")
  T.eq(text:get(3, 69), before, "and the words are the cartridge's again")
end

-- ------- the counters
do
  local function sold(shop, badges)
    p.badges = {}
    for i = 1, badges do p.badges[i] = true end
    local n, list = 0, Shops.offer(game, shop).items
    for _, id in ipairs(list) do if id >= 1100 and id < 1300 then n = n + 1 end end
    return n, list[1]
  end
  T.eq(sold(17, 8), 82, "Shopping Mall Nine sells every one with all Badges")
  T.check(sold(4, 0) > 0 and sold(4, 3) > sold(4, 0) and sold(4, 3) < 82, sold(4, 0) .. " in Nimbasa without one, " .. sold(4, 3) .. " with three")
  T.eq(select(2, sold(17, 8)), 342, "after the store's own")
  T.eq(sold(13, 8) + sold(15, 8) + sold(19, 8) + sold(6, 8), 0, "at no other counter")
  p.badges, p.money = {}, 100000
  Inventory.remove(p, FANG)
  T.eq((Inventory.buy(cart, p, FANG, 1)), true, "one bought")
  T.eq(p.money, 97000, "for its price")
  T.eq((Inventory.buy(cart, p, FANG, 1)), false, "and no second")
end

-- ------- a save: written without them, and back when it is read
do
  local List = dofile("mods/national_dex_gen3/src/gen5/items.lua")
  local hub = require("src.mods.gen5.Content").items.__ndxItems
  local had = table.concat(Inventory.list(cart, p), " ")
  local back = List.park(hub, p)
  T.eq(p.inventory[FANG], nil, "none is written into the game's own Bag")
  back()
  T.eq(table.concat(Inventory.list(cart, p), " "), had, "and playing on they are all there")
  List.park(hub, p)
  List.unpark(hub, p)
  T.eq(table.concat(Inventory.list(cart, p), " "), had, "as they are in that save read again")
  T.eq(Inventory.count(p, FANG), 1, "one of each")
end

H.close(game)
T.eq(Shop.number(1100), 575, "without a session nothing is left")
T.finish("national_dex_gen3 TMs " .. GAME)
