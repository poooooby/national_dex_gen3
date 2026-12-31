-- Standalone: luajit mods/national_dex_gen3/tests/gen4_dynamax_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- What Max Raids gives on HeartGold / SoulSilver: a Pokémon's Dynamax marks and the items that change
-- them, and the Exp. Candies, both used through the party menu's own code.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart = game.cart
local Inventory, Roster = require("src.core.game4.Inventory"), require("src.core.game4.battle.Roster")
local Treat = require("src.core.game4.field.Treat")
local names = require("src.mods.gen4.Ids").of(cart)
local api = game.mods.exports.national_dex_gen3
local Dx, slotOf = api.dynamax, api.slotOf
local function item(id) return assert(names:id("item", id), id) end
local DYNAMAX = { DYNAMAX_CANDY = 955, MAX_MUSHROOMS = 956, MAX_HONEY = 957, DYNAMAX_CRYSTAL = 958 }
local CANDIES = { EXP_CANDY_XS = 950, EXP_CANDY_S = 951, EXP_CANDY_M = 952, EXP_CANDY_L = 953, EXP_CANDY_XL = 954 }

local pid = 1000
local function mon(species, level, extra)
  pid = pid + 1
  local record = { species = species, level = level, moves = { 33 }, pid = pid, ivs = { 20, 20, 20, 20, 20, 20 },
    ot = "Ethan", otId = 12345 }
  for k, v in pairs(extra or {}) do record[k] = v end
  Roster.store(record, Roster.mon(cart, record))
  return record
end
local p = { name = "Ethan", trainerId = 12345, sprite = 0, map = 402, money = 1000, party = {}, box = {}, seen = {},
  caught = {}, flags = {}, vars = {}, settings = { 1, 1, 1 }, inventory = {}, badges = 0, badgeSet = {} }
game.player = p

-- ------- the items
do
  local font = require("src.core.game4.Font").new(cart, 1)
  local wide, numbers = nil, true
  for _, list in ipairs({ DYNAMAX, CANDIES }) do
    for id, index in pairs(list) do
      numbers = numbers and item(id) == index
      if font:width(Inventory.name(cart, index)) > 72 then wide = Inventory.name(cart, index) end
      local text = game.mods.content.items:get(id).description
      local _, breaks = text:gsub("\n", "")
      if breaks > 2 then wide = id .. "'s text" end
    end
  end
  T.check(numbers, "the items have the numbers of the other games")
  T.eq(wide, nil, "names and texts fit")
  for id, index in pairs(DYNAMAX) do T.eq(Dx.ids[id], index, "exports.dynamax.ids." .. id) end
  for id, index in pairs(CANDIES) do T.eq(api.expCandies[id], index, "exports.expCandies." .. id) end
  local function sells(clerk, id)
    for _, n in ipairs(require("src.core.game4.Mart").stock({ badges = 0 }, clerk)) do if n == item(id) then return true end end
    return false
  end
  for _, clerk in ipairs({ 6, 23 }) do
    T.check(sells(clerk, "DYNAMAX_CANDY") and sells(clerk, "MAX_MUSHROOMS") and sells(clerk, "MAX_HONEY"), "sold by the vitamins")
    T.check(not sells(clerk, "DYNAMAX_CRYSTAL") and not sells(clerk, "EXP_CANDY_XS"), "a raid's prizes are not")
  end
end

-- ------- the marks
do
  local a, b = mon(143, 50), mon(143, 50)
  T.eq(Dx.level(a), 0, "none to begin with")
  T.eq(Dx.hasFactor(a), false, "no factor either")
  T.eq(Dx.setLevel(a, 7), 7, "a level")
  Dx.setFactor(a, true)
  T.eq(Dx.level(b), 0, "each its own")
  T.eq(Dx.level(Roster.mon(cart, a)), 7, "a battle's copy has it")
  T.eq(Dx.hasFactor({ personality = a.pid, species = 143 }), true, "a raid's too")
  T.eq(Dx.canGigantamax(a), true, "Snorlax Gigantamaxes")
  T.eq(Dx.setLevel(a, 99), 10, "ten at the most")
  T.eq(Dx.setLevel({ personality = 0, species = 143 }, 3) or nil, nil, "nothing for one without a personality")
  a.species = 446
  T.eq(Dx.level(a), 10, "it stays when the species changes")
  a.species = 143
  Dx.setLevel(a, 0) Dx.setFactor(a, false)
  T.eq(Dx.level(a), 0, "and goes")
  T.eq(Dx.gmaxMoveOf(52), "GOLD_RUSH", "Meowth")
  T.eq(Dx.gmaxMoveOf(slotOf("MEOWTH_GALAR")), nil, "not a regional one")
  T.eq(Dx.gmaxMoveOf(slotOf("CORVIKNIGHT")), "WIND_RAGE", "a newer species")
  T.eq(Dx.canDynamax(slotOf("ZACIAN")), false, "never Zacian")
  T.eq(Dx.canDynamax(slotOf("CORVIKNIGHT")), true, "Corviknight does")
end

-- ------- used in the party menu: its own script, with A pressed at every stop
local function use(record, id, count)
  p.party, p.inventory = { record }, {}
  assert(Inventory.add(p, item(id), count or 1))
  local party = { player = p, cart = cart, game = game, mons = {}, panels = {}, cursor = 1, refresh = function() end }
  local said, over, scene = {}, false, nil
  local Evolution = require("src.core.game4.Evolution")
  local play = Evolution.play
  Evolution.play = function(_, _, _, _, species, _, _, done) scene = species done(false) end
  game.audio = game.audio or { play = function() end }
  local oldType, oldWait, oldAsk = Treat.type, Treat.wait, Treat.ask
  Treat.type = function(_, text) said[#said + 1] = text:gsub("%s+", " ") end
  Treat.wait = function() end
  local asked = 0   -- "forget a move?" no; "give up on it?" yes
  Treat.ask = function() asked = asked + 1 return asked % 2 == 0 end
  local ok, err = pcall(function()
    Treat.start(party, item(id), function() end, function() over = true end)
    for _ = 1, 600 do
      if over or scene or not party.errand then break end
      party.errand.key = "z"
      party.errand.script()
    end
  end)
  Treat.type, Treat.wait, Treat.ask, Evolution.play = oldType, oldWait, oldAsk, play
  if not ok then error(err, 0) end
  return table.concat(said, " | "), scene
end
local function has(said, words, what) T.check(said:find(words, 1, true) ~= nil, what .. " (" .. said .. ")") end

do
  local snorlax = mon(143, 50)
  has(use(snorlax, "DYNAMAX_CANDY"), "Dynamax Level rose to 1!", "a Dynamax Candy")
  T.eq(Dx.level(snorlax), 1, "a level")
  T.eq(Inventory.count(p, 955), 0, "it is eaten")
  Dx.setLevel(snorlax, 10)
  has(use(snorlax, "DYNAMAX_CANDY"), "any effect", "none at ten")
  T.eq(Inventory.count(p, 955), 1, "and it is kept")
  has(use(snorlax, "MAX_MUSHROOMS", 2), "takes 3 Max", "a soup takes three")
  T.eq(Inventory.count(p, 956), 2, "none gone")
  has(use(snorlax, "MAX_MUSHROOMS", 4), "now Gigantamax", "the soup")
  T.eq(Inventory.count(p, 956), 1, "three gone")
  T.eq(Dx.hasFactor(snorlax), true, "the factor")
  has(use(snorlax, "MAX_MUSHROOMS", 3), "lost", "another takes it away")
  T.eq(Dx.hasFactor(snorlax), false, "no factor")
  has(use(mon(19, 5), "MAX_MUSHROOMS", 3), "any effect", "nothing for Rattata")
  has(use(mon(slotOf("URSHIFU"), 50), "MAX_MUSHROOMS", 3), "Max Honey", "Urshifu wants honey")
  has(use(mon(slotOf("ZACIAN"), 50), "DYNAMAX_CANDY"), "any effect", "nothing for Zacian")
end

-- ------- the Exp. Candies
do
  local levels = {}
  game.mods.events:on("pokemon.level_up", function(ev) levels[#levels + 1] = ev.level end)
  local big = mon(143, 50)
  local before = big.experience
  local said = use(big, "EXP_CANDY_XS")
  has(said, "gained 100 Exp. Points!", "an XS")
  T.eq(big.experience, before + 100, "a hundred points")
  T.eq(big.level, 50, "no level")
  T.eq(#levels, 0, "and no news of one")
  T.eq(Inventory.count(p, 950), 0, "it is eaten")

  local small = mon(152, 5, { moves = { 33, 45 } })   -- Chikorita
  small.hp = small.maxHp - 3
  local start, total = small.experience, small.maxHp
  said, before = use(small, "EXP_CANDY_S")
  T.eq(small.experience, start + 800, "S: eight hundred")
  T.check(small.level > 8, "several levels")
  T.eq(#levels, small.level - 5, "each one told")
  has(said, "gained 800 Exp. Points!", "says how much")
  has(said, tostring(small.level), "and the level")
  T.eq(small.hp, small.maxHp - 3, "HP grew with it")
  T.check(small.maxHp > total, "more of it")
  local knows = {}
  for _, id in ipairs(small.moves) do knows[id] = true end
  T.check(knows[75], "Razor Leaf, a level below the last, is learned")
  T.eq(Roster.mon(cart, small).experience, small.experience, "the points stay when it is built again")

  local evolving = mon(152, 15, { moves = { 33, 45, 75, 77 } })
  local _, scene = use(evolving, "EXP_CANDY_M")
  T.check(evolving.level >= 16, "past its evolution")
  T.eq(scene, 153, "it evolves")

  local near = mon(143, 99)
  use(near, "EXP_CANDY_XL", 1)
  local top = Roster.mon(cart, near).growth.u32(400)
  T.check(near.level == 99 and near.experience < top or near.level == 100 and near.experience == top, "never past the end")
  local full = mon(143, 100)
  has(use(full, "EXP_CANDY_XL"), "any effect", "nothing at level 100")
  T.eq(Inventory.count(p, 954), 1, "kept")
  local down = mon(143, 50)
  down.hp = 0
  has(use(down, "EXP_CANDY_XL"), "any effect", "nothing for one that has fainted")
  -- the engine's own candy is as it was
  local rare = mon(143, 50)
  use(rare, "RARE_CANDY")
  T.eq(rare.level, 51, "a Rare Candy is still one level")
  T.eq(Roster.newMoves(cart, rare) and Inventory.__ndxCandies.moves, nil, "nothing is left waiting")
end

H.close(game)
local hub = Inventory.__ndxCandies
T.eq(hub.byNumber, nil, "the session's end puts the candies away")
T.eq(require("src.core.game4.summary.Page").__ndxDynamax.draw, nil, "and the marks")
T.finish("national_dex_gen3 Gen 4 Dynamax marks and Exp. Candies")
