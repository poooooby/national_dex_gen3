-- Standalone: luajit mods/national_dex_gen3/tests/ds_charms_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The Dream Ball, the Beast Ball, the four Charms and Register Owned on the DS games: what they are, when
-- the Charms come and what each does.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local Runtime = require("src.mods.Runtime")
local Bag = require(FIVE and "src.core.game5.Inventory" or "src.core.game4.Inventory")
local Species = require(FIVE and "src.core.game5.Species" or "src.core.game4.Species")
local number = FIVE and function(kind, id) return (require("src.world.game5.Records").number(game, kind, id)) end
  or function(kind, id) return require("src.mods.gen4.Ids").of(game.cart):id(kind, id) end
local function item(id) return number("item", id) end

local p
if FIVE then
  p = H.player(game)
  require("src.core.game5.Lifecycle").enter(game, true)
  p = game.player
else
  p = { name = "Ethan", trainerId = 12345, secretId = 54321, sprite = 0, map = 402, money = 1000, party = {}, box = {}, seen = {},
    caught = {}, flags = {}, vars = {}, settings = { 1, 1, 1 }, inventory = {}, badges = 8, badgeSet = {} }
  game.player = p
end

-- ------- the items
do
  local font = FIVE and require("src.core.game5.Font").new(game.cart) or require("src.core.game4.Font").new(game.cart, 1)
  local wide
  for id, index in pairs({ BEAST_BALL = 1604, EXP_CHARM = 1660, CATCHING_CHARM = 1661, OVAL_CHARM = 1662, SHINY_CHARM = 1663 }) do
    T.eq(item(id), index, id)
    local name = FIVE and game.text:get(54, index) or Bag.name(game.cart, index)
    if font:width(name) > 72 then wide = name end
  end
  T.eq(wide, nil, "their names fit the Bag")
  T.eq(item("DREAM_BALL"), FIVE and 576 or 1603, "the Dream Ball")
  local offered
  if FIVE then
    local Shops = require("src.core.game5.script.Shops")
    offered = function(badges)
      p.badges = {}
      for i = 1, badges do p.badges[i] = true end
      local set = {}
      for _, shop in ipairs({ 15, 16, 17, 18, 19, 20 }) do
        local ok, list = pcall(Shops.offer, game, shop)
        for _, id in ipairs(ok and list.items or {}) do set[id] = true end
      end
      return set
    end
  else
    offered = function(badges)
      p.badges = badges
      local set = {}
      for _, id in ipairs(require("src.core.game4.Mart").stock(p, 4)) do set[id] = true end
      return set
    end
  end
  T.check(offered(8)[1604], "the Beast Ball is sold")
  T.check(not offered(6)[1604], "from the seventh Badge")
  if not FIVE then T.check(offered(5)[1603] and not offered(4)[1603], "the Dream Ball from the fifth") end
  T.check(not offered(8)[1660], "no Charm is")
end

-- ------- a wild one and the Balls
local function wild(id, level)
  if FIVE then
    local b, data = game.battle, game.battle.data
    p.party = { data:mon(number("species", "SNORLAX"), 50, 20) }
    b.game, game.mode = game, "battle"
    assert(b:begin(p, "wild", { species = number("species", id), level = level }))
    return b
  end
  p.party = { { species = 143, level = 50, moves = { 33 }, pid = 7, ivs = { 20, 20, 20, 20, 20, 20 }, ot = "Ethan", otId = 12345 } }
  local b = require("src.core.game4.battle.Battle").new(game.cart, p, number("species", id), level, function() end)
  b.random = function(n) return n end
  return b
end
local Capture = require(FIVE and "src.core.game5.battle.Balls" or "src.core.game4.battle.Capture")
local function chance(b, id) return Capture.chance(b, item(id)) end
local PLAIN = { ULTRA = FIVE and 2 or item("ULTRA_BALL"), POKE = FIVE and 4 or item("POKE_BALL") }
do
  local b = wild("NIHILEGO", 40)
  local ultra, beast = Capture.chance(b, PLAIN.ULTRA), chance(b, "BEAST_BALL")
  T.check(beast > ultra, ("a Beast Ball is better on Nihilego (%.2f, %.2f)"):format(beast, ultra))
  b = wild("SNORLAX", 40)
  T.check(chance(b, "BEAST_BALL") < Capture.chance(b, PLAIN.POKE), "and worse than a Poké Ball on a Snorlax")
  if not FIVE then
    local awake = chance(b, "DREAM_BALL")
    T.eq(awake, Capture.chance(b, PLAIN.POKE), "a Dream Ball is a Poké Ball for one that is awake")
    b.foe.status = "sleep"
    T.check(chance(b, "DREAM_BALL") > Capture.chance(b, PLAIN.ULTRA), "and beats an Ultra Ball on a sleeper")
  end
  -- caught in one
  b = wild("NIHILEGO", 40)
  b.foe.hp = 1
  p.party[2] = nil
  Bag.add(p, item("BEAST_BALL"), 2)
  if FIVE then
    local Balls = Capture
    T.eq(Balls.valid(1604), true, "Black takes it for a Ball")
    local listed
    for _, row in ipairs(Balls.list(p)) do if row.id == 1604 then listed = row.count end end
    T.eq(listed, 2, "and lists it")
    b.ballId = 1604
    local real = Balls.bonus
    Balls.bonus = function() return 1e6 end
    local foe = b.foe
    T.eq((Balls.throw(b)), 3, "caught")
    Balls.bonus = real
    T.eq(foe.ball, 2, "it stays in an Ultra Ball")
    b.result = "done"
  else
    b.foe.catchRate, b.random = 255, function() return 1 end
    T.eq(b:useItem(1604), true, "thrown")
    T.eq(b.ball and b.ball.id, item("ULTRA_BALL"), "it looks like an Ultra Ball")
  end
  T.eq(Bag.count(p, item("BEAST_BALL")), 1, "one Ball is gone")
end

-- ------- the Charms come with the Pokédex
local function step()
  local got
  local push = game.stack and game.stack.push
  if push then game.stack.push = function(_, box) got = box end end
  Runtime.emit("world.stepped", { mapId = "x", x = 1, y = 1 })
  if push then game.stack.push = push end
  return got
end
local slots = {}
for _, row in ipairs(game.mods.exports and game.mods.exports.national_dex_gen3 and game.mods.exports.national_dex_gen3.listSpecies() or {}) do
  if row.dex <= 1025 then slots[row.dex] = row.slot end
end
local function catch(n)
  p.caught = {}
  for i = 1, n do p.caught[Species.key(slots[i] or i)] = true end
  Runtime.emit("map.entered", { mapId = "x" })
end
do
  if FIVE then game.mode, game.script, game.motion = "field", nil, nil else game.roaming = function() return true end end
  local has = function(id) return Bag.count(p, item(id)) end
  p.party = {}
  catch(149); step()
  T.eq(has("EXP_CHARM"), 0, "nothing at 149")
  catch(150); step()
  T.eq(has("EXP_CHARM"), 1, "the Exp. Charm at 150")
  step()
  T.eq(has("EXP_CHARM"), 1, "once")
  catch(500); step(); step()
  T.eq(has("CATCHING_CHARM") + has("OVAL_CHARM"), 2, "two more at 500")
  T.eq(has("SHINY_CHARM"), 0, "no Shiny Charm yet")
end

-- ------- and what they do
do
  local function ask(name, ...) return Runtime.call(name, ...) end
  T.eq(ask("exp.gain", function() return 101 end, {}), 151, "half as many Exp. Points again")
  local b, seen = wild("SNORLAX", 40), nil
  local rate = FIVE and b.data:personal(143).catch or b.foe.catchRate
  require("src.mods.DSHooks").catchRate(b, PLAIN.POKE, b.foe, function(_, override) seen = override return true, 3 end)
  T.eq(seen, math.floor(rate * 1.2), "every Ball catches better")
  if FIVE then b.result = "done" end
  T.eq(ask("breeding.compatibility", function() return 51 end, { dayCare = true }), 128, "Eggs come sooner")
  T.eq(ask("breeding.compatibility", function() return 0 end, { dayCare = true }), 0, "but never for a pair that has none")
  T.eq(ask("breeding.compatibility", function() return 51 end, {}), 51, "the old man's words stay")
end

-- ------- shinies
do
  local Identity = FIVE and require("src.core.game5.Identity") or require("src.core.game4.battle.Shiny")
  local lucky = false
  Identity.__ndxCharms.on.random = function(low, high)
    if high == 8192 then return lucky and 1 or 2 end
    return math.random(low, high)
  end
  local function made()
    if FIVE then
      local mon = Identity.wild(game.battle, p, 143, 30, nil, { lead = {} })
      return mon, mon.shiny == true and Identity.sparkles(Identity.owner(p), mon.pid)
    end
    local id = Identity.identity(game.cart, p, 143, nil, true)
    return id, Identity.of(p, { pid = id.pid, species = 143 })
  end
  local function egg()
    local mon = FIVE and Identity.wild(game.battle, p, 143, 1, nil, { lead = {}, plain = true })
      or { species = 143, pid = 123456 * 25 + 7, ivs = { 1, 2, 3, 4, 5, 6 } }
    mon.egg = true
    local pid = mon.pid
    require("src.mods.DSHooks").eggCreated(p, mon, mon, mon, 128)
    local shiny
    if FIVE then shiny = mon.shiny == true and Identity.sparkles(Identity.owner(p), mon.pid) else shiny = Identity.of(p, mon) end
    return mon, pid, shiny
  end
  local function count(n) local s = 0 for _ = 1, n do local _, yes = made() if yes then s = s + 1 end end return s end
  lucky = true
  T.check(count(20) < 3, "no Charm, no luck")
  T.eq(select(3, egg()), false, "nor from an Egg")
  Bag.add(p, item("SHINY_CHARM"), 1)
  T.eq(count(20), 20, "the Shiny Charm's tries make a shiny one, by its own personality")
  local mon, pid, shiny = egg()
  T.eq(shiny, true, "from an Egg too")
  T.eq(mon.pid % 256 < 31, pid % 256 < 31, "of the same Gender")
  if FIVE then T.eq(math.floor(mon.pid / 65536) % 2, math.floor(pid / 65536) % 2, "and the same Ability")
  else T.eq(mon.pid % 25, pid % 25, "and the same nature") end
  lucky = false
  T.check(count(20) < 3, "and only when a try comes out")
end

-- ------- what wild ones hold
do
  local function holds(id)
    local n = number("species", id)
    if FIVE then local list = game.battle.data:personal(n).items return list[1], list[2] end
    local a, b, c, d = game.cart:member("a/0/0/2", n):byte(13, 16)
    return a + b * 256, c + d * 256
  end
  T.eq((holds("CUTIEFLY")), 94, "Cutiefly has Honey")
  T.eq((holds("FARFETCHD_GALAR")), item("STICK"), "Galar's Farfetch’d has the Stick")
  T.eq(select(2, holds("GOLETT")) , item("LIGHT_CLAY"), "Golett may have Light Clay")
  local a, b = holds("SILVALLY")
  T.eq(a + b, 0, "Silvally has nothing")
  local n = 0
  for _ = 1, 60 do
    local mon
    if FIVE then mon = require("src.core.game5.Identity").wild(game.battle, p, number("species", "CUTIEFLY"), 10, nil, { lead = {} })
    else mon = wild("CUTIEFLY", 10).foe end
    if mon.item == 94 then n = n + 1 end
  end
  T.check(n > 10 and n < 50, "about half of the wild ones hold it (" .. n .. " of 60)")
end

-- ------- Register Owned
do
  p.caught, p.party = {}, {}
  local eevee = FIVE and game.battle.data:mon(133, 5, 20) or { species = 133, level = 5, moves = { 33 }, pid = 7, pcSlot = 1, ivs = { 1, 1, 1, 1, 1, 1 } }
  local egg = FIVE and game.battle.data:mon(143, 5, 20) or { species = 143, level = 5, moves = { 33 }, pid = 7, pcSlot = 2, ivs = { 1, 1, 1, 1, 1, 1 } }
  egg.egg = true
  if FIVE then p.boxes = { { eevee, egg } } else p.box = { eevee, egg } end
  Runtime.emit("map.entered", { mapId = "x" })
  T.eq(p.caught["133"], true, "what a Box holds counts as caught")
  T.eq(p.caught["143"], nil, "an Egg doesn't")
end
H.close(game)
T.finish("national_dex_gen3 charms " .. GAME)
