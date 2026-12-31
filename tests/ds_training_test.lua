-- Standalone: luajit mods/national_dex_gen3/tests/ds_training_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Mints, Bottle Caps, feathers, the Ability Capsule and Patch and Ash's Cap on the DS games: what each does to
-- the stats and the Ability, in the party, in a battle and after a save.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local use = require("src.mods.DSMechanics").useItem
local number = FIVE and function(kind, id) return (require("src.world.game5.Records").number(game, kind, id)) end
  or function(kind, id) return require("src.mods.gen4.Ids").of(game.cart):id(kind, id) end
local function item(id) return assert(number("item", id), id) end
local PID = 75000                         -- its first Ability, and Hardy

local p, mon, stat, ability, named
if FIVE then
  local Identity, Gear = require("src.core.game5.Identity"), require("src.core.game5.battle.Gear")
  local data = game.battle.data
  p = H.player(game)
  require("src.core.game5.Lifecycle").enter(game, true)
  p = game.player
  function mon(id, level)
    local m = Identity.wild(game.battle, p, number("species", id), level, nil, { lead = {} })
    PID = PID + 0x20000
    m.pid, m.nature, m.ability, m.abilitySlot, m.ivs, m.iv, m.evs = PID, 0, nil, 1, { 5, 5, 5, 5, 5, 5 }, 5, nil
    m.maxHp = data:stat(m, 1)
    m.hp = m.maxHp
    return m
  end
  function stat(m, i) return data:stat(m, i) end
  function ability(m) return Gear.ability(game.battle, m) end
  function named(n) return game.text:get(182, n) end
else
  local Roster = require("src.core.game4.battle.Roster")
  p = { name = "Ethan", trainerId = 12345, sprite = 0, map = 402, money = 1000, party = {}, box = {}, seen = {},
    caught = {}, flags = {}, vars = {}, settings = { 1, 1, 1 }, inventory = {}, badges = 0, badgeSet = {} }
  game.player = p
  function mon(id, level)
    PID = PID + 100
    local m = { species = number("species", id), level = level, moves = { 33 }, pid = PID, ivs = { 5, 5, 5, 5, 5, 5 },
      ot = "Ethan", otId = 12345 }
    Roster.store(m, Roster.mon(game.cart, m))
    return m
  end
  local KEYS = { "maxHp", "attack", "defense", "speed", "specialAttack", "specialDefense" }
  function stat(m, i) return Roster.mon(game.cart, m)[KEYS[i]] end
  function ability(m) return Roster.mon(game.cart, m).ability end
  function named(n) return require("src.core.game4.battle.Rules").message(game.cart, 720, n) end
end
p.party = {}
local function give(m, id)
  local result, texts = use(item(id), { target = m, slot = 1 })
  return result or "failed", table.concat(texts or {}, " ")
end

-- ------- the items
do
  local font = FIVE and require("src.core.game5.Font").new(game.cart) or require("src.core.game4.Font").new(game.cart, 1)
  local wide
  for _, row in ipairs(dofile("mods/national_dex_gen3/data/training.lua").items) do
    if row.kind ~= "ball" and row.kind ~= "charm" and not (FIVE and row.kind == "feather") then
      if item(row.id) ~= row.index then wide = row.id .. " has another number" end
      local name = FIVE and game.text:get(54, row.index) or require("src.core.game4.Inventory").name(game.cart, row.index)
      if font:width(name) > 72 then wide = name end
      local _, breaks = game.mods.content.items:get(row.id).description:gsub("\n", "")
      if breaks > 2 then wide = row.id .. "'s text" end
    end
  end
  T.eq(wide, nil, "names, texts and numbers")
  local clerk = FIVE and 13 or 6
  local function sells(badges)
    local set = {}
    p.badges = FIVE and {} or badges
    if FIVE then for i = 1, badges do p.badges[i] = true end end
    local list = FIVE and require("src.core.game5.script.Shops").offer(game, clerk).items or require("src.core.game4.Mart").stock(p, clerk)
    for _, id in ipairs(list) do set[id] = true end
    return set
  end
  local few, all = sells(5), sells(8)
  T.check(not few[item("ADAMANT_MINT")] and all[item("ADAMANT_MINT")], "Mints with six Badges")
  T.check(not few[item("GOLD_BOTTLE_CAP")] and all[item("GOLD_BOTTLE_CAP")], "the Gold Bottle Cap with all")
end

-- ------- Mints
do
  local m = mon("PIDGEOT", 50)
  local attack, special, defense = stat(m, 2), stat(m, 5), stat(m, 3)
  local result, text = give(m, "ADAMANT_MINT")
  T.eq(result, "consumed", "a Mint: " .. text)
  T.check(text:find("like an Adamant one's", 1, true) ~= nil, text)
  T.eq(stat(m, 2), math.floor(attack * 1.1), "Attack grows more")
  T.eq(stat(m, 5), math.floor(special * 0.9), "Sp. Atk less")
  T.eq(stat(m, 3), defense, "Defense as before")
  T.eq(give(m, "ADAMANT_MINT"), "failed", "the same once more: nothing")
  if FIVE then T.eq(m.nature, 0, "its own nature stays") end
  T.eq(give(m, "SERIOUS_MINT"), "consumed", "and back")
  T.eq(stat(m, 2), attack, "as it was")
  T.eq(stat(mon("PIDGEOT", 50), 2), attack, "nobody else")
end

-- ------- Bottle Caps
do
  local low = mon("SNORLAX", 49)
  local result, text = give(low, "BOTTLE_CAP")
  T.check(result == "failed" and text:find("Lv. 50", 1, true) ~= nil, "too young: " .. text)
  local m = mon("SNORLAX", 100)
  local hp, attack = stat(m, 1), stat(m, 2)
  m.hp = m.hp - 10
  T.eq(give(m, "BOTTLE_CAP"), "consumed", "a Bottle Cap (the first stat, where no list can be shown)")
  T.eq(stat(m, 1), hp + 26, "its HP are at their best")
  T.eq(m.maxHp - m.hp, 10, "and it isn't hurt more by it")
  T.eq(stat(m, 2), attack, "Attack isn't")
  T.eq(give(m, "GOLD_BOTTLE_CAP"), "consumed", "a Gold one")
  T.eq(stat(m, 2), attack + 26, "Attack too")
  T.eq(give(m, "GOLD_BOTTLE_CAP"), "failed", "nothing left to train")
  T.eq(m.ivs[2], 5, "what it was born with stays")
end

-- ------- feathers
if not FIVE then
  local m = mon("PIDGEOT", 100)
  local speed = stat(m, 4)
  local result, text = give(m, "SWIFT_FEATHER")
  T.eq(result, "consumed", "a feather: " .. text)
  T.eq(stat(m, 4), speed + 1, "a point of Speed")
  m.evs = { 255, 0, 255, 0, 0, 0 }
  T.eq(give(m, "SWIFT_FEATHER"), "failed", "no more than 510")
end

-- ------- the Ability Capsule and Patch
do
  local m = mon("PIDGEOT", 50)
  local first = ability(m)
  T.eq(named(first):lower(), "keen eye", "its first Ability")
  local result, text = give(m, "ABILITY_CAPSULE")
  T.eq(result, "consumed", text)
  T.eq(named(ability(m)):lower(), "tangled feet", "its second: " .. text)
  T.eq(give(m, "ABILITY_PATCH"), "consumed", "a Patch")
  T.eq(named(ability(m)):lower(), "big pecks", "its hidden one")
  T.eq(give(m, "ABILITY_CAPSULE"), "failed", "no Capsule over that")
  T.eq(give(m, "ABILITY_PATCH"), "consumed", "a second Patch")
  T.check(ability(m) == first or named(ability(m)):lower() == "tangled feet", "its own again")
  local newer = mon("TALONFLAME", 50)
  T.eq(named(ability(newer)):lower(), "flame body", "one of ours")
  T.eq(give(newer, "ABILITY_PATCH"), "consumed", "a Patch")
  T.eq(named(ability(newer)):lower(), "gale wings", "Gale Wings")
  T.eq(give(mon("SNORLAX", 5), "ASHS_CAP"), "failed", "Ash's Cap is a Greninja's")
  local g = mon("GRENINJA", 50)
  T.eq(give(g, "ASHS_CAP"), "consumed", "and it wears it")
  T.eq(named(ability(g)):lower(), "battle bond", "Battle Bond")
  T.eq(give(g, "ASHS_CAP"), "failed", "once")
  T.eq(give(g, "ABILITY_PATCH"), "consumed", "a Patch takes it off")
  T.eq(named(ability(g)):lower(), "torrent", "Torrent")
  T.eq(give(g, "ABILITY_PATCH"), "consumed", "and on")
  T.eq(named(ability(g)):lower(), "battle bond", "Battle Bond again")
end

-- ------- in a battle
do
  local slot = number("species", "TALONFLAME")
  local b = H.duel(FIVE and game or game.cart, { { slot, 50, { 33 }, item = 0 } }, { { 143, 50, { 150 }, item = 0 } })
  local m = FIVE and b.p.party[1] or b.player.party[1]
  PID = PID + 0x20000
  m.pid = PID
  if FIVE then m.abilitySlot, m.ability = 1, nil end
  T.eq(give(m, "ABILITY_PATCH"), "consumed", "patched")
  local n = FIVE and require("src.core.game5.battle.Rules").ability(b, b.hero) or require("src.core.game4.battle.Roster").mon(game.cart, m).ability
  T.eq(named(n):lower(), "gale wings", "the battle knows")
  H.over(b, game)
end

-- ------- a save read before the marks are known
do
  local m = mon("SNORLAX", 100)
  give(m, "GOLD_BOTTLE_CAP")
  local best = m.maxHp
  p.party = { m }
  game.player = p
  m.hp, m.maxHp = best - 26, best - 26
  game.mods.events:emit("save.loaded", { save = p })
  T.eq(m.maxHp .. " " .. m.hp, best .. " " .. best, "put right once the save is loaded")
end
H.close(game)
T.finish("national_dex_gen3 " .. GAME .. " training items")
