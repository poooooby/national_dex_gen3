-- Standalone: luajit mods/national_dex_gen3/tests/gen5_dynamax_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- What Max Raids gives on Black / White: a Pokémon's Dynamax marks and the items that change them, and the
-- Exp. Candies, all used through the menu's own code, and a save with them.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local Inventory, Progression = require("src.core.game5.Inventory"), require("src.core.game5.Progression")
local Identity, Records = require("src.core.game5.Identity"), require("src.world.game5.Records")
local Evolution, Apps = require("src.core.game5.Evolution"), require("src.core.game5.Apps")
local Persistence, Party = require("src.core.game5.Persistence"), require("src.core.game5.Party")
local api, data = game.mods.exports.national_dex_gen3, game.battle.data
local Dx, slotOf = api.dynamax, api.slotOf
local function item(id) return (assert(Records.number(game, "item", id), id)) end
local DYNAMAX = { DYNAMAX_CANDY = 955, MAX_MUSHROOMS = 956, MAX_HONEY = 957, DYNAMAX_CRYSTAL = 958 }
local CANDIES = { EXP_CANDY_XS = 950, EXP_CANDY_S = 951, EXP_CANDY_M = 952, EXP_CANDY_L = 953, EXP_CANDY_XL = 954 }
local p = H.player(game)
local function mon(species, level, moves)
  local m = Identity.wild(game.battle, p, species, level, nil, { lead = {} })
  if moves then
    m.moves = {}
    for i, id in ipairs(moves) do m.moves[i] = { id = id, pp = data:move(id).pp } end
  end
  return m
end

local Lifecycle = require("src.core.game5.Lifecycle")
Lifecycle.enter(game, true)   -- a new adventure, whose save has the mods' data

-- ------- the items
do
  local font, wide, numbers = require("src.core.game5.Font").new(game.cart), nil, true
  for _, list in ipairs({ DYNAMAX, CANDIES }) do
    for id, index in pairs(list) do
      numbers = numbers and item(id) == index
      if font:width(game.text:get(54, index)) > 72 then wide = game.text:get(54, index) end
      local _, breaks = game.text:get(53, index):gsub("\n", "")
      if breaks > 2 then wide = id .. "'s text" end
    end
  end
  T.check(numbers, "the items have the numbers of the other games")
  T.eq(wide, nil, "names and texts fit")
  for id, index in pairs(DYNAMAX) do T.eq(Dx.ids[id], index, "exports.dynamax.ids." .. id) end
  for id, index in pairs(CANDIES) do T.eq(api.expCandies[id], index, "exports.expCandies." .. id) end
  local sold = {}
  for _, id in ipairs(require("src.core.game5.script.Shops").offer(game, 13).items) do sold[id] = true end
  T.check(sold[955] and sold[956] and sold[957], "sold by the X Attack")
  T.check(not (sold[958] or sold[950] or sold[954]), "a raid's prizes are not")
end

-- ------- the marks
do
  local a, b = mon(143, 50), mon(143, 50)
  T.eq(Dx.level(a) .. tostring(Dx.hasFactor(a)), "0false", "none to begin with")
  T.eq(Dx.setLevel(a, 7), 7, "a level")
  Dx.setFactor(a, true)
  T.eq(Dx.level(b), 0, "each its own")
  T.eq(Dx.hasFactor({ personality = a.pid, species = 143 }), true, "a raid's copy has it too")
  T.eq(Dx.canGigantamax(a), true, "Snorlax Gigantamaxes")
  T.eq(Dx.setLevel(a, 99), 10, "ten at the most")
  a.id = 19
  T.eq(Dx.level(a), 10, "it stays when the species changes")
  T.eq(Dx.gmaxMoveOf(52), "GOLD_RUSH", "Meowth")
  T.eq(Dx.gmaxMoveOf(slotOf("MEOWTH_GALAR")), nil, "not a regional one")
  T.eq(Dx.gmaxMoveOf(slotOf("CORVIKNIGHT")), "WIND_RAGE", "a newer species")
  T.eq(Dx.canDynamax(slotOf("ZACIAN")), false, "never Zacian")
end

-- ------- used from the Bag: the menu's own steps. "Forget a move?" no, "give up on it?" yes
local asked = 0
local function use(m, id, count)
  asked = 0
  p.party, p.inventory, p.bagOrder = { m }, {}, nil
  assert(Inventory.add(p, item(id), count or 1))
  local said, scene = {}, nil
  local run, Scenes = Evolution.run, require("src.core.game5.Scenes")
  local cover, reveal = Scenes.cover, Scenes.reveal
  Evolution.run = function(_, _, found) scene = found.id end
  Scenes.cover, Scenes.reveal = function() end, function() end
  game.say = function(_, text) said[#said + 1] = text:gsub("%s+", " ") end
  game.ask = function(_, text) said[#said + 1] = text:gsub("%s+", " ") 
    asked = asked + 1
    if asked > 100 then error("it never stops asking: " .. text) end
    return asked % 2 == 0
  end
  game.scene, game.audio = function() end, setmetatable({}, { __index = function() return function() end end })
  local ok, err = pcall(Apps.useItem, game, item(id), function() end, 1)
  game.say, game.ask, game.scene = nil, nil, nil
  Evolution.run, Scenes.cover, Scenes.reveal = run, cover, reveal
  if not ok then error(err, 0) end
  return table.concat(said, " | "), scene
end
local function has(said, words, what) T.check(said:gsub("’", "'"):find(words, 1, true) ~= nil, what .. " (" .. said .. ")") end
do
  local snorlax = mon(143, 50)
  has(use(snorlax, "DYNAMAX_CANDY"), "Dynamax Level rose to 1!", "a Dynamax Candy")
  T.eq(Dx.level(snorlax) .. "/" .. Inventory.count(p, 955), "1/0", "a level, and it is eaten")
  Dx.setLevel(snorlax, 10)
  has(use(snorlax, "DYNAMAX_CANDY"), "any effect", "none at ten")
  T.eq(Inventory.count(p, 955), 1, "and it is kept")
  has(use(snorlax, "MAX_MUSHROOMS", 2), "takes 3 Max", "a soup takes three")
  T.eq(Inventory.count(p, 956), 2, "none gone")
  has(use(snorlax, "MAX_MUSHROOMS", 4), "now Gigantamax", "the soup")
  T.eq(Inventory.count(p, 956) .. tostring(Dx.hasFactor(snorlax)), "1true", "three gone, the factor")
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
  local big = mon(143, 50, { 33 })
  local before = big.exp
  local said = use(big, "EXP_CANDY_XS")
  T.eq(said, data:personal(143).name .. " gained 100 Exp. Points!", "an XS says so and nothing else")
  T.eq(big.exp .. "/" .. big.level .. "/" .. #levels, (before + 100) .. "/50/0", "a hundred points, no level, no news of one")
  T.eq(#big.moves, 1, "and no move")
  T.eq(Inventory.count(p, 950), 0, "it is eaten")
  T.check(data:valid(big), "a Pokémon the engine takes")

  local small = mon(495, 5, { 33, 43 })   -- Snivy
  small.hp = small.maxHp - 3
  local start, total, want = small.exp, small.maxHp, {}
  said = use(small, "EXP_CANDY_S")
  T.eq(small.exp, start + 800, "S: eight hundred")
  T.check(small.level > 8, "several levels")
  T.eq(#levels, small.level - 5, "each one told")
  has(said, "gained 800 Exp. Points!", "says how much")
  has(said, tostring(small.level), "and the level")
  T.check(small.hp == small.maxHp - 3 and small.maxHp > total, "HP grew with it")
  for _, row in ipairs(data:personal(495).learn) do
    if row.level > 5 and row.level <= small.level and #want < 2 then want[#want + 1] = row.id end
  end
  T.eq(small.moves[3].id .. "/" .. small.moves[4].id, want[1] .. "/" .. want[2], "the moves of the levels between are learned")
  T.check(data:valid(small), "and the engine takes it")
  T.eq(rawget(data, "personal"), nil, "the game's tables are its own again")

  local full = mon(495, 5, { 1, 2, 3, 4 })
  said = use(full, "EXP_CANDY_S")
  T.check(asked >= 4, "four moves: it asks for each new one (" .. asked .. ")")
  T.eq(full.moves[1].id, 1, "and keeps the old ones on a no")

  local _, scene = use(mon(495, 15), "EXP_CANDY_M")
  T.eq(scene, 496, "Snivy evolves")
  -- a point less than a level brings no evolution that was waiting
  local held = mon(133, 60)
  held.friendship = 255
  _, scene = use(held, "EXP_CANDY_XS")
  T.eq(scene, nil, "a hundred points alone evolve nobody")
  local fresh = mon(slotOf("ROOKIDEE"), 17)
  _, scene = use(fresh, "EXP_CANDY_M")
  T.eq(scene, slotOf("CORVISQUIRE"), "a newer species evolves too")

  local near = mon(143, 99)
  use(near, "EXP_CANDY_XL")
  local top = data:personal(143).exp[100]
  T.check(near.level == 99 and near.exp < top or near.level == 100 and near.exp == top, "never past the end")
  has(use(mon(143, 100), "EXP_CANDY_XL"), "any effect", "nothing at level 100")
  T.eq(Inventory.count(p, 954), 1, "kept")
  local down = mon(143, 50)
  down.hp = 0
  has(use(down, "EXP_CANDY_XL"), "any effect", "nothing for one that has fainted")
  local rare = mon(143, 50)
  use(rare, "RARE_CANDY")
  T.eq(rare.level, 51, "a Rare Candy is still one level")
end

-- ------- a save
do
  p.party, p.inventory, p.bagOrder = {}, {}, nil
  local a = mon(143, 50)
  p.party[1] = a
  Party.register(p, a)
  Dx.setLevel(a, 6) Dx.setFactor(a, true)
  Inventory.add(p, 954, 3) Inventory.add(p, 955, 2)
  local ok, why = Lifecycle.write(game)
  T.eq(ok, true, "it saves (" .. tostring(why) .. ")")
  T.eq(Inventory.count(p, 954) .. Inventory.count(p, 955), "32", "the Bag is as it was")
  local q = Persistence.read(game)
  local own = q.modData.national_dex_gen3
  T.eq(own.dynamaxMarks[tostring(a.pid)].level, 6, "the marks are in it")
  T.eq(own.bag and own.bag.count["954"], 3, "and the candies")
  game.player, game.battle.p = q, q
  Lifecycle.enter(game, false)
  local back = game.player.party[1]
  T.eq(Dx.level(back) .. tostring(Dx.hasFactor(back)), "6true", "read again, the Pokémon has them")
  T.eq(Inventory.count(game.player, 954), 3, "and the Bag the candies")
end

H.close(game)
T.eq(Inventory.__ndxCandies.byNumber, nil, "the session's end puts the candies away")
T.eq(require("src.core.game5.menu.SummaryView").__ndxDynamax.draw, nil, "and the marks")
T.eq(Progression.target(data, p, mon(143, 5), { level = true }), nil, "and the engine still answers")
T.finish("national_dex_gen3 " .. GAME .. " Dynamax marks and Exp. Candies")
