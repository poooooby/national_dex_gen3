-- Standalone: luajit mods/national_dex_gen3/tests/gen4_tera_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Terastallization on HeartGold / SoulSilver: the Tera Orb and the Tera Shards, and real battles, alone and in
-- doubles, on both sides.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart = game.cart
local Battle, Inventory = require("src.core.game4.battle.Battle"), require("src.core.game4.Inventory")
local Rules, Data = require("src.core.game4.battle.Rules"), require("src.core.game4.battle.Data")
local hub = Battle.__ndxPower
T.check(hub and hub.on, "it runs")
local G = hub.on.G
local data = dofile("mods/national_dex_gen3/data/gimmicks.lua")
local item = {}
for _, row in ipairs(data.items) do item[row.id] = row.index end
local function slotOf(id) return G.opts.numberOf(id) end

local SPLASH, QUICK, FLAMETHROWER, EMBER, WING, TACKLE, SOAK, TERA_BLAST, STARSTORM = 150, 98, 53, 52, 17, 33, 487, 851, 906
local TRANSFORM, CONVERSION, WATER_GUN, EARTHQUAKE, SHADOW_BALL = 144, 160, 55, 89, 247
local CHARIZARD, SNORLAX, DITTO, PORYGON, KECLEON, GENGAR = 6, 143, 132, 137, 352, 94
local FIRE, FLYING, WATER, NORMAL = 10, 2, 11, 0

-- ------- the items
do
  T.eq(Inventory.name(cart, item.TERA_ORB), "Tera Orb", "the Tera Orb")
  T.eq(Inventory.pocket(item.TERA_ORB), 8, "is a key item")
  local wide, seen, font = nil, 0, require("src.core.game4.Font").new(cart, 1)
  for _, row in ipairs(data.items) do
    if row.kind == "teraShard" then
      local name, about = Inventory.name(cart, row.index), Data.message(cart, 221, row.index)
      if not name or font:width(name) > 74 then wide = tostring(name) .. " " .. tostring(name and font:width(name)) end
      if not about or select(2, about:gsub("\n", "")) > 2 or about:find("nil") then wide = row.id .. " " .. tostring(about) end
      seen = seen + 1
    end
  end
  T.eq(wide, nil, "every shard's name and description fits")
  T.eq(seen, 19, "all 19")
end

local function duel(mine, theirs, opts)
  local b = H.duel(cart, mine, theirs, opts)
  game.player = b.player
  if not (opts and opts.poor) then b.player.inventory[tostring(item.TERA_ORB)] = 1 end
  G.reset(b)
  return b
end
local forced
G.opts.tera = function(mon) return forced and forced[mon.species] end
local function pick(b, mon)
  T.eq(G.shown(b, mon), "tera", "it is offered")
  G.toggle(b, mon)
end
local function hit(b, i, j)
  b.foe.hp = b.foe.maxHp
  local said, ended = H.turn(b, i, j)
  T.check(ended, "the turn ends")
  return b.foe.maxHp - b.foe.hp, said
end
local function close(got, want, why)
  T.check(math.abs(got - want) <= math.max(2, want * 0.04), ("%s (%s, about %.1f)"):format(why, got, want))
end

-- ------- the orb comes with the sixth badge
do
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } }, { poor = true })
  b.player.inventory[tostring(item.MEGA_RING)], b.player.inventory[tostring(item.Z_RING)] = 1, 1
  T.eq(G.shown(b, b.ally), nil, "nothing without the orb")
  b.player.badges = 5
  T.eq(G.hand(), nil, "no orb with five badges")
  b.player.badges = 6
  T.eq((G.hand() or {}).id, "TERA_ORB", "with six it comes")
end

-- ------- another type
do
  forced = { [CHARIZARD] = "WATER" }
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, WATER_GUN, EMBER, WING } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 90, { SPLASH, WATER_GUN, SOAK } } })
  local mon = b.ally
  local fire, water, ember = hit(b, 1, 1), hit(b, 2, 1), hit(b, 3, 1)
  pick(b, mon)
  local now, said = hit(b, 2, 1)
  T.check(said:find("^CHARIZARD Terastallized into the Water%-type! | CHARIZARD used Water Gun"), "its words (" .. said .. ")")
  T.eq(mon.primary .. " " .. mon.secondary, WATER .. " " .. WATER, "it is of its Tera Type")
  T.eq(mon.species, CHARIZARD, "and itself otherwise")
  close(now, water * 1.5 * 1.5, "a 40-power attack of that type has 60, and the bonus")
  close(hit(b, 1, 1), fire, "its own types keep theirs")
  close(hit(b, 3, 1), ember, "with no more power")
  T.eq(({ G.markOf(b, mon) })[2], "WATER", "its HP box says so")
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "once a battle")
  said = H.turn(b, 4, 3)
  T.eq(mon.primary, WATER, "Soak does nothing to it (" .. said .. ")")
  H.turn(b, 4, 1)
  -- away and back
  T.check(b:switch(2), "it leaves")
  H.rest(b)
  T.eq(b.ally.species, SNORLAX, "for another")
  T.eq(b.ally.primary, NORMAL, "who has not Terastallized")
  T.eq(G.shown(b, b.ally), nil, "nor may")
  b:switch(1)
  H.rest(b)
  T.eq(b.ally.species .. " " .. b.ally.primary, CHARIZARD .. " " .. WATER, "back, it still has its Tera Type")
  local record = b.player.party[1]
  T.eq(record.species, CHARIZARD, "nothing of it in the save")
  T.eq(record.ndxTera, nil, "at all")
end

-- ------- its own type, with Adaptability too
do
  forced = { [CHARIZARD] = "FIRE" }
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, WING, EMBER } } }, { { SNORLAX, 90, { SPLASH } } })
  local fire, wing, ember = hit(b, 1, 1), hit(b, 2, 1), hit(b, 3, 1)
  pick(b, b.ally)
  close(hit(b, 1, 1), fire * 2 / 1.5, "twice for its own type")
  close(hit(b, 2, 1), wing, "the other as before")
  close(hit(b, 3, 1), ember * 1.5 * 2 / 1.5, "60 power at least")
  b = duel({ { CHARIZARD, 50, { FLAMETHROWER } } }, { { SNORLAX, 90, { SPLASH } } })
  b.ally.ability = 91
  fire = hit(b, 1, 1)
  pick(b, b.ally)
  close(hit(b, 1, 1), fire * 2.25 / 2, "Adaptability makes it 2.25")
end

-- ------- Tera Blast, and the Stellar type
do
  forced = { [CHARIZARD] = "GROUND", [GENGAR] = "FIRE" }
  local b = duel({ { CHARIZARD, 50, { TERA_BLAST } } }, { { GENGAR, 90, { SPLASH } } })
  T.eq(hit(b, 1, 1), 0, "Tera Blast is Normal")
  b.foe.ability = 0
  pick(b, b.ally)
  local dealt, said = hit(b, 1, 1)
  T.check(dealt > 0 and said:find("super effective"), "then of its Tera Type (" .. said .. ")")
  T.eq(hub.on.labels(b, b.ally)[1].type .. " " .. b.ally.moves[1].type, "4 0", "which the menu shows")
  forced = { [CHARIZARD] = "STELLAR" }
  b = duel({ { CHARIZARD, 50, { TERA_BLAST, FLAMETHROWER, SHADOW_BALL } } }, { { SNORLAX, 90, { SPLASH } } })
  local blast, fire, ball = hit(b, 1, 1), hit(b, 2, 1), 0
  pick(b, b.ally)
  dealt, said = hit(b, 2, 1)
  T.check(said:find("into the Stellar%-type"), "the Stellar type (" .. said .. ")")
  T.eq(b.ally.primary .. " " .. b.ally.secondary, FIRE .. " " .. FLYING, "keeps its own types")
  close(dealt, fire * 2 / 1.5, "its Fire is stronger")
  close(hit(b, 2, 1), fire, "once")
  dealt, said = hit(b, 1, 1)
  close(dealt, blast * 100 / 80 * 1.2, "Tera Blast has 100 power")
  T.eq((b.ally.stages.attack or 0) .. " " .. (b.ally.stages.specialAttack or 0), "-1 -1", "and tires it (" .. said .. ")")
  b.ally.stages = {}
  close(hit(b, 1, 1), blast * 100 / 80, "the second time without the bonus")
  b = duel({ { CHARIZARD, 50, { TERA_BLAST } } }, { { GENGAR, 90, { SPLASH } } })
  pick(b, b.ally)
  dealt = hit(b, 1, 1)
  T.check(dealt > 0, "a Ghost is hit")
  b.ally.stages = {}
  dealt = hit(b, 1, 1)
  b.ally.stages = {}
  b.foe.ndxTera = { type = "NORMAL", from = { 7, 3 } }
  local twice, words = hit(b, 1, 1)
  close(twice, dealt * 2, "twice as hard once it has Terastallized")
  T.check(words:find("super effective"), "which is said")
end

-- ------- what would change its types
do
  forced = { [PORYGON] = "FIRE", [KECLEON] = "FIRE", [CHARIZARD] = "WATER", [DITTO] = "FIRE" }
  local b = duel({ { PORYGON, 50, { CONVERSION, EARTHQUAKE } } }, { { SNORLAX, 50, { SPLASH } } })
  pick(b, b.ally)
  local said = H.turn(b, 1, 1)
  T.eq(b.ally.primary, FIRE, "Conversion fails (" .. said .. ")")
  T.check(said:find("failed"), "and says so")
  b = duel({ { KECLEON, 50, { SPLASH } } }, { { SNORLAX, 20, { TACKLE } } })
  b.ally.ability = 16
  pick(b, b.ally)
  said = H.turn(b, 1, 1)
  T.check(b.ally.primary == FIRE and not said:find("Color Change"), "Color Change does nothing (" .. said .. ")")
  b = duel({ { CHARIZARD, 50, { SPLASH } } }, { { DITTO, 50, { TRANSFORM } } })
  pick(b, b.ally)
  H.turn(b, 1, 1)
  T.eq(b.foe.species .. " " .. b.foe.primary .. " " .. b.foe.secondary, CHARIZARD .. " " .. FIRE .. " " .. FLYING, "a copy has its own types")
  b = duel({ { DITTO, 50, { TRANSFORM } } }, { { CHARIZARD, 50, { SPLASH } } })
  pick(b, b.ally)
  H.turn(b, 1, 1)
  T.eq(b.ally.species .. " " .. b.ally.primary, CHARIZARD .. " " .. FIRE, "one that copies keeps its Tera Type")
end

-- ------- Ogerpon and Terapagos
do
  forced = { [slotOf("OGERPON_WELLSPRING_MASK")] = "FIRE" }
  local b = duel({ { slotOf("OGERPON_WELLSPRING_MASK"), 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon = b.ally
  pick(b, mon)
  local said = H.turn(b, 1, 1)
  T.eq(mon.species, slotOf("OGERPON_WELLSPRING_MASK_TERA"), "a mask of Ogerpon's shines (" .. said .. ")")
  T.eq(mon.primary, WATER, "its type is always the mask's")
  T.eq(mon.stages.specialDefense, 1, "and raises a stat")
  b:switch(2) H.rest(b) b:switch(1) H.rest(b)
  T.eq(b.ally.species .. " " .. b.ally.primary, slotOf("OGERPON_WELLSPRING_MASK_TERA") .. " " .. WATER, "it stays so")
  T.eq(b.ally.stages.specialDefense, 1, "raising it anew")
  b = duel({ { slotOf("TERAPAGOS"), 50, { STARSTORM, FLAMETHROWER } } }, { { GENGAR, 100, { SPLASH } } })
  mon = b.ally
  local fire = hit(b, 2, 1)
  pick(b, mon)
  local dealt
  dealt, said = hit(b, 1, 1)
  T.eq(mon.species, slotOf("TERAPAGOS_STELLAR"), "Terapagos becomes its Stellar Form (" .. said .. ")")
  T.check(dealt > 0, "whose Tera Starstorm hits a Ghost")
  local one, two = hit(b, 2, 1), hit(b, 2, 1)
  T.check(one == two and one > fire, "and whose bonus never ends")
end

-- ------- Expanding Force: both foes while its user stands on Psychic Terrain
do
  local EXPANDING, SURGE = 797, 678
  local b = duel({ { SNORLAX, 50, { EXPANDING, SURGE } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, { double = true })
  local function lost(first)
    local one, two = b.foes[1].hp, b.foes[2].hp
    H.both(b, { first, 1 }, { 1, 1 })
    return one - b.foes[1].hp, two - b.foes[2].hp
  end
  local one, two = lost(1)
  T.check(one > 0 and two == 0, "one foe on bare ground")
  lost(2)
  one, two = lost(1)
  T.check(one > 0 and two > 0, "both on Psychic Terrain (" .. one .. ", " .. two .. ")")
end

-- ------- Tera Shards
do
  G.opts.tera = nil
  local marks = game.mods and game.mods.exports and game.mods.exports.national_dex_gen3
  local effects = require("src.mods.Runtime")
  local kept = {}
  G.opts.tera, G.opts.setTera = function(mon) return kept[mon] end, function(mon, kind) kept[mon] = kind return true end
  local mon, taken = { species = CHARIZARD, pid = 1234, level = 5 }, 0
  local shard = { id = "WATER_SHARD", type = "WATER" }
  local function use(have) return G.useShard(mon, shard, have, function(n) taken = taken + n end) end
  local result, texts = use(49)
  T.eq(result .. taken, "failed0", "49 are too few (" .. texts[1] .. ")")
  T.eq(G.teraType(mon), "FIRE", "its Tera Type is one of its own")
  T.eq(G.teraType({ species = CHARIZARD, pid = 1235 }), "FLYING", "by its personality")
  result, texts = use(50)
  T.eq(result .. taken, "consumed49", "50 change it")
  T.eq(texts[1], "CHARIZARD’s Tera Type is now Water!", "and say so")
  T.eq(G.teraType(mon), "WATER", "for good")
  T.eq((use(50)), "failed", "not to what it is")
  mon = { species = slotOf("OGERPON"), pid = 1 }
  T.eq((use(50)), "failed", "nor Ogerpon")
  mon = { species = CHARIZARD, pid = 9, egg = true }
  T.eq((use(50)), "failed", "nor an Egg")
end

-- ------- a trainer's, by another mod's plan, and both sides in doubles
do
  G.opts.tera = function() end
  G.setPlanner(function() return { slot = 1, kind = "tera", teraType = "GHOST" } end)
  local b = duel({ { SNORLAX, 50, { TACKLE } } }, { { CHARIZARD, 50, { SPLASH } } })
  local said = H.turn(b, 1, 1)
  T.check(said:find("The foe’s CHARIZARD Terastallized into the Ghost%-type!"), "a trainer's (" .. said .. ")")
  T.eq(b.foe.hp, b.foe.maxHp, "Tackle no longer reaches it")
  G.setPlanner(nil)
  forced = { [CHARIZARD] = "GRASS" }
  G.opts.tera = function(mon) return forced[mon.species] end
  b = duel({ { CHARIZARD, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } } }, { double = true })
  G.toggle(b, b.allies[1])
  local _, ended = H.both(b, { 1, 1 }, { 1, 1 })
  T.check(ended, "a double battle goes on")
  T.eq(b.allies[1].primary .. " " .. b.allies[2].primary, "12 0", "one of two")
end

H.close(game)
T.finish("national_dex_gen3 Terastallization " .. game.version)
