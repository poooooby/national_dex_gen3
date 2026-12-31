-- Standalone: luajit mods/national_dex_gen3/tests/gen4_evolutions_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- HeartGold / SoulSilver: the Fairy type, the evolution items, and the evolutions that need them or
-- have a condition of their own.
package.path = "./?.lua;./?/init.lua;mods/national_dex_gen3/tests/?.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = require("_gen4")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local content, cart = game.mods.content, game.cart
local Evolution = require("src.core.game4.Evolution")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Types = require("src.core.game4.battle.Types")
local Inventory = require("src.core.game4.Inventory")
local Mart = require("src.core.game4.Mart")
local Runtime = require("src.mods.Runtime")
local ids = require("src.mods.gen4.Ids").of(cart)
local HOUR = 12
local date = os.date
os.date = function(format, at)
  local out = date(format, at)
  if format == "*t" and not at then out.hour = HOUR end
  return out
end

Evolution.__ndx.hour = function() return HOUR end

local function species(id) return assert(ids:id("species", id), id) end
local function item(id) return assert(ids:id("item", id), id) end
local function name(n) return n and ids:name("species", n) or "nothing" end
local function player(record)
  local p = { name = "Ethan", trainerId = 1, sprite = 0, map = 402, money = 99999, party = { record }, box = {},
    seen = {}, caught = {}, flags = {}, vars = {}, settings = { 1, 1, 1 }, inventory = {}, badges = 0, badgeSet = {} }
  Roster.prepare(cart, p)
  game.player = p
  return p
end
local function mon(id, level, extra)
  local record = { species = species(id), level = level, moves = { 33 }, pid = 0, ability = 0, ot = "Ethan", otId = 1,
    ivs = { 20, 20, 20, 20, 20, 20 } }
  for key, value in pairs(extra or {}) do record[key] = value end
  return record
end
-- what it becomes at a level-up, or with an item used on it
local function becomes(id, level, extra, used)
  local record = mon(id, level, extra)
  local p = player(record)
  for _, other in ipairs(extra and extra.with or {}) do p.party[#p.party + 1] = other end
  record.with = nil
  return name((Evolution.target(cart, p, record, used and item(used))))
end

-- ------- Fairy
local function multiplier(kind, id)
  local target = Rules.mon(cart, species(id), 50, nil, { 33 }, 20)
  return Types.multiplier(kind, target)
end
T.eq(table.concat(content.pokemon:get("CLEFAIRY").types, "/"), "FAIRY", "Clefairy is Fairy")
T.eq(table.concat(content.pokemon:get("TOGEKISS").types, "/"), "FAIRY/FLYING", "Togekiss is Fairy and Flying")
T.eq(table.concat(content.pokemon:get("SYLVEON").types, "/"), "FAIRY", "Sylveon is Fairy")
T.eq(content.moves:get("CHARM").type, "FAIRY", "Charm is Fairy")
T.eq(content.moves:get("MOONBLAST").type, "FAIRY", "so is Moonblast")
T.eq(multiplier(16, "SYLVEON"), 0, "a Dragon move does nothing to Sylveon")
T.eq(multiplier(18, "DRAGONITE"), 2, "Fairy is good against Dragonite")
T.eq(multiplier(8, "CLEFAIRY"), 2, "Steel is good against Clefairy")
T.eq(multiplier(18, "STEELIX"), 0.5, "and resists it")
T.eq(multiplier(7, "STEELIX"), 1, "Steel no longer resists Ghost")
T.eq(multiplier(17, "SYLVEON"), 0.5, "Fairy resists Dark")

-- ------- items
local register = 0
for _, row in ipairs(dofile("mods/national_dex_gen3/data/items.lua")) do
  local id = ids:id("item", row.id)
  if id == row.index then
    register = register + 1
    local record = content.items:get(row.id)
    if not (record and record.price == row.price and Inventory.pocket(id) == 1 and Inventory.holdable(cart, id)
        and not Inventory.kept(cart, id)) then
      T.check(false, row.id .. " is an item to buy and to hold")
    end
  end
end
T.check(register >= 25, register .. " items of ours, at their own numbers")
T.eq(ids:id("item", "DUSK_STONE") and ids:id("item", "DUSK_STONE") < 537, true, "the game's own Dusk Stone stays its own")
local font = require("src.core.game4.Font").new(cart, 1)
local text = require("src.core.game4.Dialogue").new(cart)
local wide, lines, cartWide, cartLines, longest, cartLongest = 0, 0, 0, 0, 0, 0
for number = 1, 1000 do
  if ids:name("item", number) then
    local about = tostring(text:message(221, number, nil, true) or "")
    local count, most = 0, 0
    for line in (about .. "\n"):gmatch("(.-)\n") do count, most = count + 1, math.max(most, font:width(line)) end
    local title = font:width(tostring(text:message(222, number) or ""))
    if number > 536 then wide, lines, longest = math.max(wide, most), math.max(lines, count), math.max(longest, title)
    else cartWide, cartLines, cartLongest = math.max(cartWide, most), math.max(cartLines, count), math.max(cartLongest, title) end
  end
end
T.check(wide <= cartWide and lines <= cartLines, ("descriptions fit: %d of %d wide, %d of %d lines"):format(wide, cartWide, lines, cartLines))
T.check(longest <= cartLongest, ("names fit: %d of %d"):format(longest, cartLongest))

local p = player(mon("CHIKORITA", 5))
local function sells(clerk, id)
  for _, n in ipairs(Mart.stock(p, clerk)) do if n == item(id) then return true end end
  return false
end
T.check(sells(5, "TART_APPLE") == false and not sells(5, "METAL_ALLOY"), "without a Badge most wait")
p.badges = 8
T.check(sells(5, "TART_APPLE") and sells(22, "METAL_ALLOY") and sells(5, "LINKING_CORD"), "with eight all are sold")
T.check(not sells(6, "TART_APPLE") and not sells("normal", "TART_APPLE"), "only at that counter")
T.eq(#Mart.stock(p, 5), #Mart.stock(p, 5), "asking twice adds nothing")
T.check(Inventory.add(p, item("ICE_STONE"), 2) and Inventory.count(p, item("ICE_STONE")) == 2, "the Bag takes one")

-- ------- evolutions by an item
T.eq(becomes("VULPIX_ALOLA", 10, nil, "ICE_STONE"), "NINETALES_ALOLA", "Ice Stone")
T.eq(becomes("SCYTHER", 10, nil, "BLACK_AUGURITE"), "KLEAVOR", "a new evolution of the cartridge's Scyther")
T.eq(becomes("URSARING", 40, nil, "PEAT_BLOCK"), "URSALUNA", "and of Ursaring")
T.eq(becomes("APPLIN", 10, nil, "SYRUPY_APPLE"), "DIPPLIN", "Applin by its apple")
T.eq(becomes("APPLIN", 10, nil, "SUN_STONE"), "nothing", "not by what the apple is based on")
T.eq(becomes("GLOOM", 30, nil, "ICE_STONE"), "nothing", "nor Gloom by one of ours")
T.eq(becomes("GLOOM", 30, nil, "SUN_STONE"), "BELLOSSOM", "the Sun Stone still works")
T.eq(becomes("MACHOKE", 30, nil, "LINKING_CORD"), "MACHAMP", "the Linking Cord trades")
T.eq(becomes("ONIX", 30, nil, "LINKING_CORD"), "nothing", "Onix needs its Metal Coat")
T.eq(becomes("ONIX", 30, { item = item("METAL_COAT") }, "LINKING_CORD"), "STEELIX", "and evolves with it")
do
  local record = mon("ONIX", 30, { item = item("METAL_COAT") })
  local own = player(record)
  Inventory.add(own, item("LINKING_CORD"), 1)
  T.check(Inventory.use(own, item("LINKING_CORD"), record, cart), "the cord is used from the Bag")
  T.eq(name(record.species) .. " " .. tostring(record.item) .. " " .. Inventory.count(own, item("LINKING_CORD")),
    "STEELIX nil 0", "the coat and the cord are gone")
end

-- ------- by a condition
T.eq(becomes("GIRAFARIG", 32), "nothing", "Girafarig without Twin Beam")
T.eq(becomes("GIRAFARIG", 32, { moves = { 888 } }), "FARIGIRAF", "and with it")
T.eq(becomes("DUNSPARCE", 32, { moves = { 887 }, pid = 0 }), "DUDUNSPARCE", "Dunsparce")
T.eq(becomes("DUNSPARCE", 32, { moves = { 887 }, pid = 99 * 65536 }), "DUDUNSPARCE_THREE_SEGMENT", "one in a hundred")
T.eq(becomes("EEVEE", 20, { friendship = 255 }), "ESPEON", "a friendly Eevee by day")
T.eq(becomes("EEVEE", 20, { friendship = 255, moves = { 204 } }), "SYLVEON", "with Charm it is Sylveon")
T.eq(becomes("EEVEE", 20, { friendship = 100, moves = { 204 } }), "nothing", "not without friendship")
T.eq(becomes("EEVEE", 20, { friendship = 255, moves = { 204 }, item = item("EVERSTONE") }), "nothing", "an Everstone holds it back")
T.eq(becomes("ROCKRUFF", 25), "LYCANROC", "Rockruff by day")
HOUR = 22 T.eq(becomes("ROCKRUFF", 25), "LYCANROC_MIDNIGHT", "by night")
HOUR = 19 T.eq(becomes("ROCKRUFF", 25), "LYCANROC_DUSK", "at dusk")
HOUR = 12
T.eq(becomes("SALANDIT", 40, { gender = 0 }), "nothing", "a male Salandit stays")
T.eq(becomes("SALANDIT", 40, { gender = 1 }), "SALAZZLE", "a female evolves")
T.eq(becomes("BISHARP", 60, { item = item("LEADERS_CREST") }), "KINGAMBIT", "Bisharp with the Crest")
T.eq(becomes("PANCHAM", 32), "nothing", "Pancham alone")
T.eq(becomes("PANCHAM", 32, { with = { mon("UMBREON", 10) } }), "PANGORO", "with a Dark one")
T.eq(becomes("TOXEL", 30, { pid = 0 }) .. " " .. becomes("TOXEL", 30, { pid = 1 }), "TOXTRICITY TOXTRICITY_LOW_KEY",
  "Toxel by its nature")
do
  local patterns, all = {}, 0
  for i = 0, 19 do
    local out = becomes("SPEWPA", 12, { pid = i * 65536 })
    if not patterns[out] and out:find("^VIVILLON") then patterns[out], all = true, all + 1 end
  end
  T.eq(all, 20, "Spewpa has twenty patterns, one for each")
  local creams, count = {}, 0
  for _, sweet in ipairs({ "STRAWBERRY", "BERRY", "LOVE", "STAR", "CLOVER", "FLOWER", "RIBBON" }) do
    for _, hour in ipairs({ 12, 19, 22 }) do
      HOUR = hour
      for i = 0, 3 do
        local out = becomes("MILCERY", 25, { pid = i * 65536, item = item(sweet .. "_SWEET") })
        if not creams[out] and out:find("^ALCREMIE") then creams[out], count = true, count + 1 end
      end
    end
  end
  HOUR = 12
  T.eq(count, 63, "Milcery has 63 looks")
  T.eq(becomes("MILCERY", 25), "nothing", "and none without a sweet")
end
for _, row in ipairs({ { "VIVILLON_POKE_BALL", "SCATTERBUG" }, { "SYLVEON", "EEVEE" }, { "ALCREMIE_RAINBOW_SWIRL_RIBBON_SWEET", "MILCERY" },
    { "FARIGIRAF", "GIRAFARIG" }, { "KLEAVOR", "SCYTHER" }, { "NINETALES_ALOLA", "VULPIX_ALOLA" } }) do
  T.eq(name(cart:baby(species(row[1]))), row[2], row[1] .. "'s Egg")
end

-- ------- by what it has done
do
  local lead = mon("PAWMO", 20)
  player(lead)
  for _ = 1, 999 do Runtime.emit("world.stepped", {}) end
  T.eq(name((Evolution.target(cart, game.player, lead))), "nothing", "Pawmo after 999 steps")
  Runtime.emit("world.stepped", {})
  T.eq(name((Evolution.target(cart, game.player, lead))), "PAWMOT", "after 1000")
  Evolution.play(nil, cart, game.player, lead, species("PAWMOT"), 4, {}, function() end)
  T.eq(name(lead.species) .. " " .. tostring(lead.ndx), "PAWMOT nil", "and the count goes")
  local rich = mon("GIMMIGHOUL", 20)
  player(rich).coins = 1200
  T.eq(name((Evolution.target(cart, game.player, rich))), "GHOLDENGO", "Gimmighoul with 1200 coins")
  Evolution.play(nil, cart, game.player, rich, species("GHOLDENGO"), 4, {}, function() end)
  T.eq(game.player.coins, 201, "999 of them are spent")
  T.eq(becomes("YAMASK_GALAR", 30, { hp = 1 }), "RUNERIGUS", "Galarian Yamask, badly hurt")
  T.eq(becomes("PRIMEAPE", 40, { ndx = { uses = { [889] = 20 } } }), "ANNIHILAPE", "Primeape after 20 Rage Fists")
  T.eq(becomes("FARFETCHD_GALAR", 40, { ndx = { crits = 3 } }), "SIRFETCHD", "Farfetch'd after 3 critical hits")
  T.eq(becomes("BASCULIN_WHITE_STRIPED", 40, { gender = 1, ndx = { recoil = 294 } }), "BASCULEGION_FEMALE", "Basculin after its recoil")
end
do -- in a real battle
  local b = H.duel(cart, { { species("PRIMEAPE"), 60, { 889 } } }, { { species("SNORLAX"), 60, { 150 } } })
  game.player, game.battle = b.player, b
  local before = b.player.party[1].ndx
  local ok, err = pcall(Runtime.emit, "battle.move_used", { battle = b, userId = 0, user = { partyIndex = 1 }, moveNum = 889 })
  T.check(ok and not before and b.player.party[1].ndx.uses[889] == 1, "a Rage Fist counts " .. tostring(err or ""))
end

do -- recoil and critical hits, too
  local b = H.duel(cart, { { species("BASCULIN_WHITE_STRIPED"), 60, { 36 } } }, { { species("SNORLAX"), 60, { 150 } } })
  game.player, game.battle, b.game = b.player, b, game
  H.turn(b, 1, 1)
  local done = b.player.party[1].ndx
  T.check(done and (done.recoil or 0) > 0, "Take Down's recoil counts (" .. tostring(done and done.recoil) .. ")")
  b = H.duel(cart, { { species("FARFETCHD_GALAR"), 60, { 163 } } }, { { species("SNORLAX"), 90, { 150 } } },
    { random = function() return 1 end })
  game.player, game.battle, b.game = b.player, b, game
  H.turn(b, 1, 1)
  done = b.player.party[1].ndx
  T.eq(done and done.crits, 1, "and a critical hit")
end

-- ------- all of them have somewhere to go
do
  local lost = {}
  for number = 1, 1600 do
    local id = ids:name("species", number)
    for _, row in ipairs(id and content.pokemon:get(id).evolutions or {}) do
      if not ids:id("species", row.species) then lost[#lost + 1] = id end
    end
  end
  T.eq(table.concat(lost, " "), "", "every evolution leads to a species")
end
local api = game.mods.exports and game.mods.exports.national_dex_gen3
T.check(api ~= nil, "the exports are there")
if api then T.eq(api.evolutionsOf("SYLVEON").evolvesFrom.id, "EEVEE", "the API knows Sylveon's family") end

-- ------- the settings, changed in the game
do
  local MoveList = require("src.core.game4.MoveList")
  local function learns(move)
    for _, row in ipairs(MoveList.learned(cart, species("PIKACHU"))) do
      if row.move == move or row[2] == move or row.id == move then return true end
    end
    return false
  end
  local play = ids:id("move", "NUZZLE")
  T.check(learns(play), "Pikachu learns Nuzzle")
  game.mods.modOptions = game.mods.modOptions or {}
  local bucket = game.mods.modOptions.national_dex_gen3 or {}
  game.mods.modOptions.national_dex_gen3 = bucket
  local function set(value)
    bucket.modern_moves = value
    Runtime.emit("mod.options_changed", { mod = "national_dex_gen3", key = "modern_moves", value = value })
  end
  set(false) T.check(not learns(play), "not with Modern Moves off")
  set(true) T.check(learns(play), "and again with it on")
end

H.close(game)
T.eq(Evolution.target(cart, player(mon("MACHOKE", 30)), mon("MACHOKE", 30), 938), nil, "nothing of it is left after the session")
os.date = date
T.finish("national_dex_gen3 Gen 4 evolutions")
