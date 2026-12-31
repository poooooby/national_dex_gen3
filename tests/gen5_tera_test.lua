-- Standalone: luajit mods/national_dex_gen3/tests/gen5_tera_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Terastallization on Black / White: the Tera Orb and the Tera Shards, and real battles, alone and in doubles, on
-- both sides.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
H.boot(arg and arg[1] or "black")
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local Battle, Inventory = require("src.core.game5.Battle"), require("src.core.game5.Inventory")
local Runtime = require("src.mods.Runtime")
local hub = Battle.__ndxPower
T.check(hub and hub.on, "it runs")
local G = hub.on.G
local K = require("src.core.game5.battle.Rules").__ndxMoves.on.K
local data = dofile("mods/national_dex_gen3/data/gimmicks.lua")
local item = {}
for _, row in ipairs(data.items) do item[row.id] = row.index end
local function slotOf(id) return G.opts.numberOf(id) end

local SPLASH, FLAMETHROWER, EMBER, WING, TACKLE, MAGIC_POWDER, TERA_BLAST, STARSTORM = 150, 53, 52, 17, 33, 750, 851, 906
local WATER_GUN, SHADOW_BALL = 55, 247
local CHARIZARD, SNORLAX, GENGAR, KECLEON = 6, 143, 94, 352
local FIRE, FLYING, WATER, NORMAL, GRASS = 9, 2, 10, 0, 11

-- ------- the items
do
  T.eq(game.text:get(54, item.TERA_ORB), "Tera Orb", "the Tera Orb")
  T.eq(Inventory.info(game.cart, item.TERA_ORB).pocket, 4, "is a key item")
  local font, wide, seen = require("src.core.game5.Font").new(game.cart), nil, 0
  for _, row in ipairs(data.items) do
    if row.kind == "teraShard" then
      local name, about = game.text:get(54, row.index), game.text:get(53, row.index)
      if not name or font:width(name) > 80 then wide = tostring(name) .. " " .. tostring(name and font:width(name)) end
      if not about or select(2, about:gsub("\n", "")) > 2 or about:find("nil") then wide = row.id .. " " .. tostring(about) end
      seen = seen + 1
    end
  end
  T.eq(wide, nil, "every shard's name and description fits")
  T.eq(seen, 19, "all 19")
end

local forced
G.opts.tera = function(mon) return forced and forced[mon.id] end
local function duel(mine, theirs, opts)
  local b = H.duel(game, mine, theirs, opts)
  for _, id in ipairs({ "MEGA_RING", "Z_RING" }) do b.p.inventory[item[id]] = nil end
  b.p.inventory[item.TERA_ORB] = 1
  G.reset(b)
  return b
end
local function over(b) Runtime.emit("battle.ended", { battle = b, result = "win" }) end
local function pick(b, mon)
  T.eq(G.shown(b, mon), "tera", "it is offered")
  G.toggle(b, mon)
end
local function types(b, mon) return table.concat(K.types(b, mon), " ") end
local function hit(b, i, j)
  b.foe.hp = b.foe.maxHp
  local said, ended = H.turn(b, i, j)
  T.check(ended, "the turn ends")
  return b.foe.maxHp - b.foe.hp, said
end
local function close(got, want, why)
  T.check(math.abs(got - want) <= math.max(2, want * 0.05), ("%s (%s, about %.1f)"):format(why, got, want))
end
local function comeIn(b, i)
  b:advance(3)
  b:advance(i)
  T.check(H.rest(b), "another comes in")
end

-- ------- the orb comes with the sixth badge
do
  local p = H.player(game)
  p.inventory[item.MEGA_RING], p.inventory[item.Z_RING] = 1, 1
  p.badges = { true, true, true, true, true }
  T.eq(G.hand(), nil, "no orb with five badges")
  p.badges[6] = true
  T.eq((G.hand() or {}).id, "TERA_ORB", "with six it comes")
end

-- ------- another type
do
  forced = { [CHARIZARD] = "WATER" }
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, WATER_GUN, EMBER, WING } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 90, { SPLASH, MAGIC_POWDER } } })
  local mon = b.hero
  local fire, water, ember = hit(b, 1, 1), hit(b, 2, 1), hit(b, 3, 1)
  pick(b, mon)
  local now, said = hit(b, 2, 1)
  T.check(said:find("^Charizard Terastallized into the Water%-type! | Charizard used Water Gun"), "its words (" .. said .. ")")
  T.eq(types(b, mon), WATER .. " " .. WATER, "it is of its Tera Type")
  T.eq(mon.id, CHARIZARD, "and itself otherwise")
  close(now, water * 1.5 * 1.5, "a 40-power attack of that type has 60, and the bonus")
  close(hit(b, 1, 1), fire, "its own types keep theirs")
  close(hit(b, 3, 1), ember, "with no more power")
  T.eq(({ G.markOf(b, mon) })[2], "WATER", "its HP box says so")
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "once a battle")
  said = H.turn(b, 4, 2)
  T.eq(types(b, mon), WATER .. " " .. WATER, "Magic Powder does nothing to it (" .. said .. ")")
  comeIn(b, 2)
  T.eq(b.hero.id .. " " .. types(b, b.hero):sub(1, 1), SNORLAX .. " " .. tostring(types(b, b.hero)):sub(1, 1), "another")
  T.eq(G.shown(b, b.hero), nil, "who may not")
  comeIn(b, 1)
  T.eq(b.hero.id .. " " .. types(b, b.hero), CHARIZARD .. " " .. WATER .. " " .. WATER, "back, it still has its Tera Type")
  local left
  for key in pairs(b.hero) do if tostring(key):find("ndx") then left = key end end
  T.eq(left, nil, "nothing of it in the save")
  over(b)
end

-- ------- its own type, with Adaptability too
do
  forced = { [CHARIZARD] = "FIRE" }
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, WING, EMBER } } }, { { SNORLAX, 90, { SPLASH } } })
  local fire, wing, ember = hit(b, 1, 1), hit(b, 2, 1), hit(b, 3, 1)
  pick(b, b.hero)
  close(hit(b, 1, 1), fire * 2 / 1.5, "twice for its own type")
  close(hit(b, 2, 1), wing, "the other as before")
  close(hit(b, 3, 1), ember * 1.5 * 2 / 1.5, "60 power at least")
  over(b)
  b = duel({ { CHARIZARD, 50, { FLAMETHROWER }, ability = 91 } }, { { SNORLAX, 90, { SPLASH } } })
  fire = hit(b, 1, 1)
  pick(b, b.hero)
  close(hit(b, 1, 1), fire * 2.25 / 2, "Adaptability makes it 2.25")
  over(b)
end

-- ------- Tera Blast, and the Stellar type
do
  forced = { [CHARIZARD] = "GROUND", [GENGAR] = "FIRE" }
  local b = duel({ { CHARIZARD, 50, { TERA_BLAST } } }, { { GENGAR, 90, { SPLASH }, ability = 5 } })
  T.eq(hit(b, 1, 1), 0, "Tera Blast is Normal")
  pick(b, b.hero)
  local dealt, said = hit(b, 1, 1)
  T.check(dealt > 0 and said:find("super effective"), "then of its Tera Type (" .. said .. ")")
  over(b)
  forced = { [CHARIZARD] = "STELLAR" }
  b = duel({ { CHARIZARD, 50, { TERA_BLAST, FLAMETHROWER, SHADOW_BALL } } }, { { SNORLAX, 90, { SPLASH } } })
  local own, blast, fire = types(b, b.hero), hit(b, 1, 1), hit(b, 2, 1)
  pick(b, b.hero)
  dealt, said = hit(b, 2, 1)
  T.check(said:find("into the Stellar%-type"), "the Stellar type (" .. said .. ")")
  T.eq(types(b, b.hero), own, "keeps its own types")
  close(dealt, fire * 2 / 1.5, "its Fire is stronger")
  close(hit(b, 2, 1), fire, "once")
  dealt, said = hit(b, 1, 1)
  close(dealt, blast * 100 / 80 * 1.2, "Tera Blast has 100 power")
  local s = b.stages[b.hero]
  T.eq((s[2] or 0) .. " " .. (s[5] or 0), "-1 -1", "and tires it (" .. said .. ")")
  s[2], s[5] = 0, 0
  close(hit(b, 1, 1), blast * 100 / 80, "the second time without the bonus")
  over(b)
  G.setPlanner(function() return { slot = 1, kind = "tera", teraType = "NORMAL" } end)
  b = duel({ { CHARIZARD, 50, { TERA_BLAST } } }, { { GENGAR, 90, { SPLASH } } })
  pick(b, b.hero)
  dealt, said = hit(b, 1, 1)
  T.check(dealt > 0 and said:find("super effective"), "it hits whoever has Terastallized harder (" .. said .. ")")
  G.setPlanner(nil)
  over(b)
end

-- ------- Color Change
do
  forced = { [KECLEON] = "FIRE" }
  local b = duel({ { KECLEON, 50, { SPLASH }, ability = 16 } }, { { SNORLAX, 20, { TACKLE } } })
  pick(b, b.hero)
  local said = H.turn(b, 1, 1)
  T.eq(types(b, b.hero), FIRE .. " " .. FIRE, "Color Change does nothing (" .. said .. ")")
  over(b)
end

-- ------- Ogerpon and Terapagos
do
  forced = {}
  local b = duel({ { slotOf("OGERPON_WELLSPRING_MASK"), 50, { SPLASH }, item = 1479 }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon = b.hero
  pick(b, mon)
  local said = H.turn(b, 1, 1)
  T.eq(mon.id, slotOf("OGERPON_WELLSPRING_MASK_TERA"), "a mask of Ogerpon's shines (" .. said .. ")")
  T.eq(types(b, mon), WATER .. " " .. WATER, "its type is always the mask's")
  T.eq(b.stages[mon][6], 1, "and raises a stat")
  comeIn(b, 2)
  comeIn(b, 1)
  T.eq(b.hero.id .. " " .. types(b, b.hero), slotOf("OGERPON_WELLSPRING_MASK_TERA") .. " " .. WATER .. " " .. WATER, "it stays so")
  T.eq(b.stages[b.hero][6], 1, "raising it anew")
  over(b)
  T.eq(mon.id, slotOf("OGERPON_WELLSPRING_MASK"), "and is itself after the battle")
  b = duel({ { slotOf("TERAPAGOS"), 50, { STARSTORM, FLAMETHROWER } } }, { { GENGAR, 100, { SPLASH } } })
  mon = b.hero
  local fire = hit(b, 2, 1)
  pick(b, mon)
  local dealt
  dealt, said = hit(b, 1, 1)
  T.eq(mon.id, slotOf("TERAPAGOS_STELLAR"), "Terapagos becomes its Stellar Form (" .. said .. ")")
  T.check(dealt > 0, "whose Tera Starstorm hits a Ghost")
  local one, two = hit(b, 2, 1), hit(b, 2, 1)
  T.check(one == two and one > fire, "and whose bonus never ends")
  over(b)
end

-- ------- Expanding Force: both foes while its user stands on Psychic Terrain
do
  local EXPANDING, SURGE = 797, 678
  local b = duel({ { SNORLAX, 50, { EXPANDING, SURGE } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, { double = true })
  local function lost(first)
    local one, two = b.enemies[1].hp, b.enemies[2].hp
    H.turn(b, { first, 1 }, { 1, 1 })
    return one - b.enemies[1].hp, two - b.enemies[2].hp
  end
  local one, two = lost(1)
  T.check((one > 0) ~= (two > 0), "one foe on bare ground")
  lost(2)
  one, two = lost(1)
  T.check(one > 0 and two > 0, "both on Psychic Terrain (" .. one .. ", " .. two .. ")")
  over(b)
end

-- ------- Tera Shards
do
  local kept = {}
  G.opts.tera, G.opts.setTera = function(mon) return kept[mon] end, function(mon, kind) kept[mon] = kind return true end
  local mon, taken = game.battle.data:mon(CHARIZARD, 5, 20), 0
  mon.personality, mon.pid = 1234, 1234
  local shard = { id = "WATER_SHARD", type = "WATER" }
  local function use(have) return G.useShard(mon, shard, have, function(n) taken = taken + n end) end
  local result, texts = use(49)
  T.eq(result .. taken, "failed0", "49 are too few (" .. texts[1] .. ")")
  T.eq(G.teraType(mon), "FIRE", "its Tera Type is one of its own")
  result, texts = use(50)
  T.eq(result .. taken, "consumed49", "50 change it")
  T.eq(texts[1], "Charizard’s Tera Type is now Water!", "and say so")
  T.eq(G.teraType(mon), "WATER", "for good")
  T.eq((use(50)), "failed", "not to what it is")
end

-- ------- a trainer's, by another mod's plan, and doubles
do
  G.opts.tera = function() end
  G.setPlanner(function() return { slot = 1, kind = "tera", teraType = "GHOST" } end)
  local b = duel({ { SNORLAX, 50, { TACKLE } } }, { { CHARIZARD, 50, { SPLASH } } })
  local said = H.turn(b, 1, 1)
  T.check(said:find("The foe.s Charizard Terastallized into the Ghost%-type!"), "a trainer's (" .. said .. ")")
  T.eq(b.foe.hp, b.foe.maxHp, "Tackle no longer reaches it")
  G.setPlanner(nil)
  over(b)
  G.opts.tera = function(mon) return mon.id == CHARIZARD and "GRASS" or nil end
  b = duel({ { CHARIZARD, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } } }, { double = true })
  G.toggle(b, b.allies[1])
  local _, ended = H.turn(b, { 1, 1 }, { 1, 1 })
  T.check(ended, "a double battle goes on")
  T.eq(types(b, b.allies[1]) .. " " .. types(b, b.allies[2]), "11 11 0 0", "one of two")
  over(b)
end

H.close(game)
T.finish("national_dex_gen3 Terastallization " .. game.version)
