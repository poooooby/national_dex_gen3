-- Standalone: luajit mods/national_dex_gen3/tests/gen4_tms_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The TMs of the newer moves on HeartGold / SoulSilver: the list, who learns them, teaching, the counters.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart, content = game.cart, game.mods.content
local Inventory, Machines = require("src.core.game4.Inventory"), require("src.core.game4.Machines")
local ItemList, Mart = require("src.core.game4.ItemList"), require("src.core.game4.Mart")
local Identity = require("src.core.game4.Identity")
local names = require("src.mods.gen4.Ids").of(cart)
local slotOf = game.mods.exports.national_dex_gen3.slotOf
local function item(id) return names:id("item", id) end
local function move(id) return (assert(names:id("move", id), id)) end
T.eq(#game.mods.errors, 0, "the mod loads (" .. tostring(game.mods.errors[1]) .. ")")

-- ------- the list
local rows, ours, byMove, last = dofile("mods/national_dex_gen3/data/tms.lua"), {}, {}, 92
local taught = {}
for i, n in ipairs(Machines) do taught[n] = i end
do
  local font, wrong = require("src.core.game4.Font").new(cart, 1), nil
  for _, row in ipairs(rows) do
    local n = names:id("move", row.move)
    if n and not taught[n] then
      last = last + 1
      local id = "TM" .. last
      local record = content.items:get(id)
      if not record or record.index ~= row.index or item(id) ~= row.index or record.price ~= row.price
        or Inventory.move(row.index) ~= n or Inventory.pocket(row.index) ~= 4 or Inventory.price(cart, row.index) ~= row.price
        or not record.machine or record.machine.number ~= last or record.machine.move ~= row.move then wrong = wrong or id end
      -- the picture and pocket of a TM of its type
      local base = ItemList.base(row.index)
      local like = content.moves:get(names:name("move", Machines[base - 327])).type
      local type = content.moves:get(row.move).type
      if base < 328 or base > 419 or like ~= type and type ~= "FAIRY" then wrong = wrong or id .. " looks like " .. like end
      local lines = 0
      for line in ((record and record.description or "") .. "\n"):gmatch("(.-)\n") do
        lines = lines + 1
        if font:width(line) > 212 then wrong = wrong or id .. " is wide" end
      end
      if lines > 3 or not record or #record.description < 5 then wrong = wrong or id .. " text" end
      ours[#ours + 1], byMove[row.move] = row, row.index
    end
  end
  T.eq(#ours, 93, "93 TMs for the moves its own don't teach")
  T.eq(wrong, nil, "each with its number, move, price, look and a text that fits")
  T.eq(names:id("item", "TM93"), 1100, "TM93 is the first, Fire Fang")
  T.eq(last, 185, "TM185 the last")
  T.eq(Inventory.move(328), Machines[1], "the cartridge's own teach what they did")
  T.eq(content.items:get("TM01").machine.number, 1, "and are listed as they were")
end

-- ------- who can learn them
local function mon(species, moves)
  local r = { species = species, level = 40, moves = moves or { 33 }, pp = {}, pid = 7, ability = 0,
    ivs = { 20, 20, 20, 20, 20, 20 }, ot = "Ethan", otId = 12345 }
  for _, n in ipairs(r.moves) do r.pp[tostring(n)] = 5 end
  Identity.prepare(cart, r)
  return r
end
local function able(id, species) return (Inventory.canTeach(cart, byMove[id], mon(species))) end
do
  local wrong
  for _, row in ipairs(ours) do
    local species = {}
    for _, dex in ipairs(row.dex) do species[dex] = true end
    for dex = 1, 493 do
      local ok = Inventory.canTeach(cart, row.index, { species = dex, moves = {} })
      if ok ~= (species[dex] == true) then wrong = wrong or row.id .. " " .. dex end
    end
    for _, dex in ipairs(row.dex) do
      if dex > 493 and slotOf(content.pokemon:get(names:name("species", dex > 1025 and 1301 + dex - 1026 or dex + 64)).id) ~= nil then
        local slot = dex > 1025 and 1301 + dex - 1026 or dex + 64
        if not Inventory.canTeach(cart, row.index, { species = slot, moves = {} }) then wrong = wrong or row.id .. " slot " .. slot end
      end
    end
    for _, id in ipairs(row.forms or {}) do
      local slot = slotOf(id)
      if slot and slot > 493 and not Inventory.canTeach(cart, row.index, { species = slot, moves = {} }) then wrong = wrong or row.id .. " " .. id end
    end
  end
  T.eq(wrong, nil, "everyone data/tms.lua names, and nobody else")
  T.check(able("FIRE_FANG", 58) and not able("FIRE_FANG", 129), "Growlithe learns Fire Fang, Magikarp doesn't")
  T.check(able("PLAY_ROUGH", slotOf("NINETALES_ALOLA")) and not able("PLAY_ROUGH", 6), "Alolan Ninetales Play Rough")
  local _, why = Inventory.canTeach(cart, byMove.FIRE_FANG, { species = 58, moves = {}, egg = true })
  T.eq(why, 120, "an Egg learns nothing")
  _, why = Inventory.canTeach(cart, byMove.FIRE_FANG, mon(129))
  T.eq(why, 63, "Magikarp can't")
end

-- ------- the Bag, and teaching
local p = { inventory = {}, party = { mon(58), mon(58, { 33, 45, 39, 43 }) } }
p.inventory = {}
do
  local FANG = byMove.FIRE_FANG
  T.eq(Inventory.add(p, FANG, 99), true, "99 at most, as its own")
  T.eq(Inventory.add(p, FANG, 1), false, "and no more")
  Inventory.remove(p, FANG, 96)
  Inventory.add(p, 420, 1); Inventory.add(p, 328, 1)
  T.eq(table.concat(Inventory.list(p, 4), " "), "328 420 " .. FANG, "in the pocket of the TMs, by number")
  local one = p.party[1]
  T.eq(Inventory.use(p, FANG, one, cart), true, "used on Growlithe")
  T.eq(one.moves[2], move("FIRE_FANG"), "it knows Fire Fang")
  T.check((one.pp[tostring(move("FIRE_FANG"))] or 0) > 0, "with PP")
  T.eq(Inventory.count(p, FANG), 2, "for one TM")
  T.eq(Inventory.use(p, FANG, one, cart), false, "not twice")
  local four = p.party[2]
  T.eq(Inventory.use(p, FANG, four, cart, 45), true, "in place of a move")
  T.eq(four.moves[2], move("FIRE_FANG"), "in its place")
  T.eq(Inventory.count(p, FANG), 1, "one TM left")
  T.check(not Inventory.hidden(FANG) and not Inventory.kept(cart, FANG) and not Inventory.disposable(cart, FANG),
    "sold like the others, never thrown away")
  local NEW = byMove.BODY_PRESS
  Inventory.add(p, NEW, 1)
  local snorlax = mon(143)
  T.eq(Inventory.use(p, NEW, snorlax, cart), true, "a move the cartridge lacks too")
  T.eq(snorlax.moves[2], move("BODY_PRESS"), "Snorlax knows Body Press")
end

-- ------- an Egg has what the father learned from one, if its kind learns it
do
  local DayCare = require("src.core.game4.field.DayCare")
  local PRESS = move("BODY_PRESS")
  local function egg(father, moves, species)
    local mother, dad = mon(species or 143), mon(father or 143, moves)
    mother.gender, dad.gender, mother.moves, mother.pp = 1, 0, { 33 }, { ["33"] = 5 }
    local q = { party = {}, trainerId = 1, secretId = 2, name = "Ethan", contacts = {}, flags = {}, inventory = {},
      daycare = { mons = { mother, dad }, egg = 12345 } }
    local made = DayCare.give(cart, q, function(low) return low end)
    local out = {}
    for _, id in ipairs(made.moves) do out[id] = true end
    return out, made
  end
  local before = #Machines
  local got, made = egg(143, { PRESS, 33 })
  T.eq(made.species, 143, "Snorlax lays a Snorlax")
  T.check(got[PRESS], "with Body Press")
  T.check(not egg(143, { 33 })[PRESS], "not of its own accord")
  T.check(not egg(58, { PRESS, 53 }, 58)[PRESS], "Growlithe's kind doesn't learn it")
  T.check(egg(58, { PRESS, 53 }, 58)[53], "Flamethrower is a TM of the cartridge's, as before")
  T.check(not egg(58, { move("PLAY_ROUGH"), 57 }, 58)[57], "Surf isn't for it")
  T.eq(#Machines, before, "and the cartridge's list is whole again")
end

-- ------- the counters
do
  local function sold(clerk, badges)
    local n, first = 0, nil
    for _, id in ipairs(Mart.stock({ badges = badges }, clerk)) do
      first = first or id
      if id >= 1100 and id <= 1300 then n = n + 1 end
    end
    return n, first
  end
  T.eq(sold(7, 16), 93, "Goldenrod sells every one with all Badges")
  T.eq(sold(20, 8), 93, "Celadon too")
  local none, first = sold(7, 0)
  T.check(none > 0 and none < sold(7, 4) and sold(7, 4) < 93, none .. " without one, " .. sold(7, 4) .. " with four")
  T.eq(first, 397, "after the store's own")
  T.eq(sold(5, 8) + sold(6, 8) + sold("late", 8), 0, "at no other counter")
end

-- ------- the end of the session
H.close(game)
T.eq(Inventory.move(1100), nil, "without a session none is left")
T.eq(Inventory.move(328), Machines[1], "and its own work")
T.finish("national_dex_gen3 TMs HeartGold")
