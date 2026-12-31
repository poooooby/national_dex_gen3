-- Standalone: luajit mods/national_dex_gen3/tests/gen5_held_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The newer held items on Black / White: how they are registered and sold, what each kind does in a real
-- battle, and that none of it is left once the session ends.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local Records, Rules = require("src.world.game5.Records"), require("src.core.game5.battle.Rules")
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local data, exports = game.battle.data, game.mods.exports.national_dex_gen3
local function item(id) return (assert(Records.number(game, "item", id), id)) end
local function move(id) return (assert(Records.number(game, "move", id), id)) end
local function slotOf(id) return exports.slotOf(id) or Records.number(game, "species", id) end

local TACKLE, SPLASH, GROWL, SWORDS, SURF, EMBER, THUNDERBOLT, EARTHQUAKE = 33, 150, 45, 14, 57, 52, 85, 89
local SNORLAX, LAPRAS, RATICATE, PIDGEOT, MAGNETON, HAXORUS = 143, 131, 20, 18, 82, 612

-- ------- the list
local ours = {}
do
  local font = require("src.core.game5.Font").new(game.cart)
  local wrong
  for _, row in ipairs(dofile("mods/national_dex_gen3/data/held_items.lua")) do
    if Records.name(game, "item", row.index) then
      ours[#ours + 1] = row
      local own = game.mods.content.items:get(row.id)
      if font:width(own.name) > 80 then wrong = wrong or own.name .. " " .. font:width(own.name) end
      if own.description == "" or own.description:find("%u%u%u") or own.description:find(" a [AEIOU]") then
        wrong = wrong or row.id .. ": " .. own.description
      end
    end
  end
  T.eq(#ours, 56, "the 56 held items the cartridge lacks")
  T.eq(wrong, nil, "each with a name that fits and a text")
  local p = H.player(game)
  local function sells(shop, badges, id)
    p.badges = {}
    for i = 1, badges do p.badges[i] = true end
    for _, n in ipairs(require("src.core.game5.script.Shops").offer(game, shop).items) do if n == item(id) then return true end end
    return false
  end
  T.check(sells(13, 8, "ASSAULT_VEST") and not sells(13, 4, "ASSAULT_VEST"), "sold beside the X Attack, by Badges")
  T.check(not sells(19, 8, "ASSAULT_VEST") and not sells(13, 8, "ICE_STONE"), "each at its own counter")
end

-- ------- what they do
local function duel(mine, theirs, opts) return H.duel(game, mine, theirs, opts) end
local function give(mon, id) mon.item = item(id) end
local function hurt(b, i, j)
  local mon, before = b.foe, b.foe.hp
  local said = H.turn(b, i, j)
  return before - mon.hp, said
end
local function has(said, words, what) T.check(said:gsub("’", "'"):find(words, 1, true) ~= nil, what .. " (" .. said .. ")") end
local function near(a, b, times, what)
  T.check(math.abs(a - b * times) <= math.max(3, b * times * 0.06), what .. " (" .. a .. " and " .. b .. ")")
end
local function stage(b, mon, i) return b.stages[mon][i] or 0 end
local function mine(id, moves, level) return { { id, level or 50, moves } } end
local wall = mine(SNORLAX, { SPLASH, TACKLE, GROWL, EMBER }, 100)
-- the damage of a move without and with an item, on either side
local function compare(id, attack, times, what, opts)
  opts = opts or {}
  local out = {}
  for i = 1, 2 do
    local b = duel(mine(opts.user or SNORLAX, { attack, SPLASH }), mine(opts.target or SNORLAX, { SPLASH }, 100))
    if opts.setup then opts.setup(b) end
    if i == 2 then give(opts.theirs and b.foe or b.hero, id) end
    out[i] = hurt(b, 1, 1)
  end
  near(out[2], out[1], times, what)
end
compare("PIXIE_PLATE", move("MOONBLAST"), 1.2, "Pixie Plate")
compare("PIXIE_PLATE", TACKLE, 1, "and only Fairy moves")
compare("FAIRY_FEATHER", move("MOONBLAST"), 1.2, "Fairy Feather")
compare("GRISEOUS_CORE", 337, 1.2, "Griseous Core on Giratina", { user = 487 })
compare("GRISEOUS_CORE", 337, 1, "and on nobody else")
compare("WELLSPRING_MASK", TACKLE, 1.2, "Wellspring Mask on Ogerpon", { user = slotOf("OGERPON") })
compare("PUNCHING_GLOVE", 5, 1.1, "Punching Glove")
compare("ASSAULT_VEST", SURF, 2 / 3, "Assault Vest", { theirs = true })
compare("ASSAULT_VEST", TACKLE, 1, "on special moves only", { theirs = true })
compare("ROSELI_BERRY", move("MOONBLAST"), 0.5, "Roseli Berry", { theirs = true, target = HAXORUS })
compare("ROSELI_BERRY", move("MOONBLAST"), 1, "not where the hit is a plain one", { theirs = true })
compare("UTILITY_UMBRELLA", SURF, 2 / 3, "Utility Umbrella in the rain", { theirs = true,
  setup = function(b) b.weather, b.weatherTurns = "rain", 5 end })

do -- the Gem and the Berry are told and gone
  local b = duel(mine(SNORLAX, { move("MOONBLAST"), TACKLE }), mine(HAXORUS, { SPLASH }, 100))
  local plain = hurt(b, 1, 1)
  give(b.hero, "FAIRY_GEM")
  near(hurt(b, 2, 1), hurt(b, 2, 1), 1, "a Fairy Gem leaves Tackle alone")
  T.check(b.hero.item, "and stays")
  local lost, said = hurt(b, 1, 1)
  near(lost, plain, 1.5, "Fairy Gem, by half as this game's own")
  has(said, "strengthened Moonblast", "says so")
  T.eq(b.hero.item, nil, "and is gone")
  b = duel(mine(SNORLAX, { move("MOONBLAST") }), mine(HAXORUS, { SPLASH }, 100))
  give(b.foe, "ROSELI_BERRY")
  has(select(2, hurt(b, 1, 1)), "Roseli Berry weakened", "so does the Roseli Berry")
  T.eq((b.ndxAte[b.foe] or 0) .. tostring(b.foe.item), "1nil", "which was eaten")
end
-- raised by a hit
for _, row in ipairs({ { "LUMINOUS_MOSS", SURF, { [6] = 1 } }, { "SNOWBALL", 58, { [2] = 1 } }, { "WEAKNESS_POLICY", 280, { [2] = 2, [5] = 2 } },
    { "KEE_BERRY", TACKLE, { [3] = 1 } }, { "MARANGA_BERRY", SURF, { [6] = 1 } } }) do
  local b = duel(mine(SNORLAX, { row[2] }), wall)
  give(b.foe, row[1])
  local said, right = H.turn(b, 1, 1), true
  for i, by in pairs(row[3]) do if stage(b, b.foe, i) ~= by then right = false end end
  T.check(right and b.foe.item == nil, row[1] .. " (" .. said .. ")")
end
do
  local b = duel(mine(SNORLAX, { SURF }), wall)
  give(b.foe, "WEAKNESS_POLICY")
  H.turn(b, 1, 1)
  T.check(b.foe.item, "a Weakness Policy waits for its weakness")
end
do -- contact
  local b = duel(mine(SNORLAX, { TACKLE, 5 }), mine(LAPRAS, { move("SPIKY_SHIELD") }, 100))
  give(b.hero, "PROTECTIVE_PADS")
  H.turn(b, 1, 1)
  T.eq(b.hero.hp, b.hero.maxHp, "Protective Pads: no spikes of a Spiky Shield")
  b = duel(mine(SNORLAX, { TACKLE, 5 }), mine(LAPRAS, { move("SPIKY_SHIELD") }, 100))
  give(b.hero, "PUNCHING_GLOVE")
  H.turn(b, 2, 1)
  T.eq(b.hero.hp, b.hero.maxHp, "nor for a punch with the Glove")
end
do -- who leaves, and what lies on the ground
  local two = { { SNORLAX, 100, { SPLASH } }, { LAPRAS, 100, { SPLASH } } }
  local b = duel(mine(SNORLAX, { GROWL }), two)
  give(b.foe, "EJECT_PACK")
  has(H.turn(b, 1, 1), "Eject Pack", "Eject Pack")
  T.eq(b.foe.id, LAPRAS, "leaves as a stat falls")
  b = duel({ { SNORLAX, 50, { 315 } }, { LAPRAS, 50, { SPLASH } } }, wall)
  give(b.hero, "EJECT_PACK")
  H.turn(b, 1, 1)
  T.eq(b.hero.id, LAPRAS, "by its own doing too (Overheat)")
  b = duel(mine(SNORLAX, { GROWL }), wall)
  give(b.foe, "EJECT_PACK")
  H.turn(b, 1, 1)
  T.check(b.foe.item, "with nobody to come in it stays")
  for i = 1, 2 do
    b = duel({ { SNORLAX, 50, { move("FLIP_TURN") } }, { RATICATE, 50, { SPLASH } } }, wall)
    if i == 2 then give(b.p.party[2], "HEAVY_DUTY_BOOTS") end
    local side = Rules.side(b, b.hero)
    side.spikes, side.rocks, side.toxic, side.ndxWeb = 3, 1, 2, true
    H.turn(b, 1, 1)
    T.eq(b.hero.id, RATICATE, "Raticate comes in")
    T.eq(b.hero.hp == b.hero.maxHp and not b.hero.status and stage(b, b.hero, 4) == 0, i == 2,
      i == 2 and "Heavy-Duty Boots: nothing on the ground hurts" or "which hurts without them")
    T.eq(side.spikes .. side.rocks .. side.toxic, "312", "and all of it is still there")
  end
end
do -- stats
  local b = duel(mine(SNORLAX, { GROWL, SWORDS }), wall)
  give(b.foe, "CLEAR_AMULET")
  has(H.turn(b, 1, 1), "Clear Amulet prevents", "Clear Amulet")
  T.eq(stage(b, b.foe, 2), 0, "nothing falls")
  give(b.foe, "MIRROR_HERB")
  H.turn(b, 2, 1)
  T.eq(stage(b, b.hero, 2) .. "/" .. stage(b, b.foe, 2) .. tostring(b.foe.item), "2/2nil", "Mirror Herb copies a Swords Dance, once")
end
do -- Assault Vest, Safety Goggles, Covert Cloak, Ability Shield
  local b = duel(mine(SNORLAX, { SPLASH, TACKLE, 79 }), wall)
  give(b.hero, "ASSAULT_VEST")
  T.check(not b:canUse(b.hero, b.hero.moves[1]) and b:canUse(b.hero, b.hero.moves[2]), "Assault Vest: attacks only")
  b.hero.item = nil
  give(b.foe, "SAFETY_GOGGLES")
  has(H.turn(b, 3, 1), "unaffected", "Safety Goggles stop Sleep Powder")
  T.eq(b.foe.status, nil, "nobody sleeps")
  b.weather, b.weatherTurns = "hail", 5
  local hp, own = b.foe.hp, b.hero.hp
  H.turn(b, 1, 1)
  T.eq(tostring(b.foe.hp == hp) .. tostring(b.hero.hp < own), "truetrue", "and hail, which hurts the other")
  b = duel(mine(SNORLAX, { move("NUZZLE"), 44, move("SALT_CURE") }), mine(LAPRAS, { SPLASH }, 100), { roll = function(low) return low end })
  give(b.foe, "COVERT_CLOAK")
  H.turn(b, 1, 1)
  T.eq(b.foe.status, nil, "Covert Cloak: no added effect")
  T.check(not H.turn(b, 3, 1):find("salt"), "of ours either")
  b.foe.item = nil
  H.turn(b, 1, 1)
  T.eq(b.foe.status, 1, "which comes without it")
  -- a flinch: my Bite, first
  for i = 1, 2 do
    b = duel(mine(PIDGEOT, { 44 }, 100), mine(SNORLAX, { TACKLE }, 60), { roll = function(low) return low end })
    if i == 2 then give(b.foe, "COVERT_CLOAK") end
    hp = b.hero.hp
    H.turn(b, 1, 1)
    T.eq(b.hero.hp < hp, i == 2, i == 2 and "nobody flinches in it" or "Bite makes the foe flinch")
  end
  b = duel(mine(SNORLAX, { move("CORE_ENFORCER") }, 60), mine(SNORLAX, { SPLASH }, 100))
  give(b.foe, "ABILITY_SHIELD")
  b.foe.ability = 47
  b.stages[b.foe].ndxAbility = 0
  T.eq(Rules.ability(b, b.foe), 47, "Ability Shield keeps the Ability")
  b.foe.ability, b.hero.ability = 26, 104
  T.eq(Rules.multiplier(b, { kind = 4 }, b.foe, b.hero), 0, "from Mold Breaker as well")
  b.foe.item = nil
  T.eq(Rules.multiplier(b, { kind = 4 }, b.foe, b.hero), 1, "which breaks it without")
end
do -- hits, misses, sound
  local function strikes(id)
    local b = duel(mine(SNORLAX, { 3 }), wall, { roll = function(low) return low end })
    if id then give(b.hero, id) end
    H.turn(b, 1, 1)
    return b.ndxHits[b.foe]
  end
  T.eq(strikes(), 2, "two hits with a poor roll")
  T.eq(strikes("LOADED_DICE"), 4, "four with Loaded Dice")
  local b = duel(mine(SNORLAX, { 87, 304, GROWL }), wall, { roll = function(_, high) return high end })
  give(b.hero, "BLUNDER_POLICY")
  H.turn(b, 1, 1)
  T.eq(stage(b, b.hero, 4), 2, "Blunder Policy after a miss")
  give(b.hero, "THROAT_SPRAY")
  H.turn(b, 2, 1)
  T.eq(stage(b, b.hero, 5) .. tostring(b.hero.item), "1nil", "Throat Spray after a sound move")
  give(b.hero, "THROAT_SPRAY")
  H.turn(b, 3, 1)
  T.eq(stage(b, b.hero, 5), 2, "a status one too")
end
do -- terrains and rooms
  local b = duel(mine(SNORLAX, { move("ELECTRIC_TERRAIN"), 433, SPLASH }), wall)
  give(b.hero, "TERRAIN_EXTENDER")
  give(b.foe, "ELECTRIC_SEED")
  H.turn(b, 1, 1)
  T.eq(b.ndxField.terrain.turns, 7, "Terrain Extender: eight turns, one of them gone")
  T.eq(stage(b, b.foe, 3) .. tostring(b.foe.item), "1nil", "Electric Seed")
  give(b.foe, "ROOM_SERVICE")
  H.turn(b, 2, 1)
  T.eq(stage(b, b.foe, 4), -1, "Room Service")
  give(b.foe, "GRASSY_SEED")
  H.turn(b, 3, 1)
  T.check(b.foe.item, "a seed of another terrain waits")
  give(b.foe, "ELECTRIC_SEED")
  b.foe.ability = 103
  H.turn(b, 3, 1)
  T.check(b.foe.item, "and any with Klutz")
end

do -- Booster Energy
  local TUSK, VALIANT = slotOf("GREAT_TUSK"), slotOf("IRON_VALIANT")
  local energy = item("BOOSTER_ENERGY")
  local function out(id, stats, opts)
    local b = duel({ { id, 50, { TACKLE, SURF, SPLASH }, item = energy }, { SNORLAX, 50, { SPLASH } } }, wall, opts)
    return b, b.stages[b.hero]
  end
  local b, s = out(TUSK)
  local best, most = nil, 0
  for _, i in ipairs({ 2, 3, 5, 6, 4 }) do if data:stat(b.hero, i) > most then best, most = i, data:stat(b.hero, i) end end
  T.eq(s.ndxBooster .. tostring(b.hero.item), best .. "nil", "Great Tusk uses it up as it comes out, for its best stat")
  for i = 2, 6 do
    s.ndxBooster = nil
    local plain = Rules.stat(b, b.hero, i)
    s.ndxBooster = i
    T.eq(Rules.stat(b, b.hero, i), math.floor(plain * (i == 4 and 1.5 or 1.3)), "stat " .. i .. " by " .. (i == 4 and "half" or "three tenths"))
  end
  T.eq(select(2, out(VALIANT)).ndxBooster ~= nil, true, "Iron Valiant too")
  b, s = out(SNORLAX)
  T.check(b.hero.item == energy and not s.ndxBooster, "nobody else")
  b = duel(mine(TUSK, { SPLASH, SWORDS }), wall)
  b.stages[b.hero][3] = -6
  give(b.hero, "BOOSTER_ENERGY")
  local said = H.turn(b, 1, 1)
  has(said, "used its Boost Energy to activate Protosynthesis!", "handed over in battle it works at once")
  has(said, "Attack was heightened!", "stages count for which stat is the best")
  give(b.hero, "BOOSTER_ENERGY")
  H.turn(b, 1, 1)
  T.check(b.hero.item, "a second one waits")
  b = duel({ { VALIANT, 50, { 226 }, item = energy }, { SNORLAX, 50, { SPLASH } } }, wall)
  local first = b.hero
  H.turn(b, 1, 1)
  T.eq(tostring(b.hero ~= first) .. tostring(b.stages[b.hero].ndxBooster), "truenil", "Baton Pass doesn't hand it on")
end
do -- Intimidate, and the Adrenaline Orb
  local ARBOK, orb = 24, item("ADRENALINE_ORB")
  local function meet(own, foe, opts) return duel({ own }, { foe }, opts) end
  local function snorlax(more)
    local row = { SNORLAX, 50, { SPLASH, 164 }, ability = 17 }
    for key, value in pairs(more or {}) do row[key] = value end
    return row
  end
  local arbok = { ARBOK, 50, { SPLASH }, ability = 22 }
  local b = meet(arbok, snorlax())
  T.eq(stage(b, b.foe, 2) .. stage(b, b.hero, 2), "-10", "mine lowers the foe's Attack")
  b = meet(snorlax(), arbok)
  T.eq(stage(b, b.hero, 2) .. stage(b, b.foe, 2), "-10", "the foe's waits for mine, though it is out first")
  b = meet(snorlax({ item = orb }), arbok)
  T.eq(stage(b, b.hero, 2) .. stage(b, b.hero, 4) .. tostring(b.hero.item), "-11nil", "the Adrenaline Orb raises Speed")
  b = meet(snorlax({ ability = 29, item = orb }), arbok)
  T.eq(stage(b, b.hero, 2) .. stage(b, b.hero, 4), "01", "Clear Body keeps the Attack, the Orb still answers")
  b = meet(snorlax({ item = item("CLEAR_AMULET") }), arbok)
  T.eq(stage(b, b.hero, 2), 0, "so does a Clear Amulet")
  b = meet(snorlax({ item = item("EJECT_PACK") }), arbok)
  T.eq(b.hero.id .. tostring(b.hero.item ~= nil), SNORLAX .. "true", "an Eject Pack waits with nobody to come in")
  b = duel({ snorlax({ item = item("EJECT_PACK") }), { LAPRAS, 50, { SPLASH } } }, { arbok })
  T.eq(b.hero.id .. stage(b, b.hero, 2) .. b.mode, LAPRAS .. "0commands", "with somebody it changes places before the first command")
  H.turn(b, 1, 1)
  T.eq(b.hero.id, LAPRAS, "and that is all")
  b = duel({ arbok }, { snorlax({ item = item("EJECT_PACK") }), { LAPRAS, 50, { SPLASH } } })
  T.eq(b.foe.id .. tostring(b.foes[1].item), LAPRAS .. "nil", "the foe's too")
  b = duel({ arbok, { LAPRAS, 50, { SPLASH } } }, { snorlax({ item = item("EJECT_PACK") }), { LAPRAS, 50, { SPLASH } },
    { RATICATE, 50, { SPLASH } } }, { double = true })
  T.eq(b.enemies[1].id .. "/" .. b.enemies[2].id, RATICATE .. "/" .. LAPRAS, "in a double battle in its own place")
  b = duel({ { LAPRAS, 50, { SPLASH } }, snorlax({ item = item("EJECT_PACK") }), { RATICATE, 50, { SPLASH } } },
    { arbok, { LAPRAS, 50, { SPLASH } } }, { double = true })
  T.eq(b.allies[1].id .. "/" .. b.allies[2].id, LAPRAS .. "/" .. RATICATE, "mine as well")
  T.check(select(2, H.turn(b, { 1, 1 }, { 1, 1 })), "and the battle goes on")
  -- a switch in the middle, against a Substitute
  b = duel({ snorlax(), arbok }, { snorlax() })
  b.stages[b.foe].substitute = 20
  local party = b.p.party
  b:advance(3)
  T.eq(stage(b, b.foe, 2), 0, "nobody is stared at yet")
  b = duel({ { SNORLAX, 50, { 226 } }, arbok }, { snorlax({ item = orb }) })
  local said = H.turn(b, 1, 1)
  T.eq(b.hero.id .. stage(b, b.foe, 2) .. stage(b, b.foe, 4), ARBOK .. "-11", "one that comes in later stares too (" .. said .. ")")
  has(said, "Intimidate!", "and says so")
  b = duel({ { SNORLAX, 50, { 226 } }, arbok }, { snorlax({ item = orb }) })
  b.stages[b.foe].substitute = 20
  H.turn(b, 1, 1)
  T.eq(stage(b, b.foe, 2) .. tostring(b.foe.item ~= nil), "0true", "a Substitute hides from it")
  b = duel({ snorlax({ item = orb }), snorlax({ item = orb }) }, { arbok, arbok }, { double = true })
  T.eq(stage(b, b.allies[1], 2) .. stage(b, b.allies[2], 2), "-2-2", "two of them against two, each once")
  T.eq(stage(b, b.allies[1], 4) .. stage(b, b.enemies[1], 2), "10", "one Orb each, and none for the partner")
end

-- ------- every one, on both sides, alone and two against two
do
  local broken = {}
  local HITS = { SURF, move("MOONBLAST"), 3, GROWL }
  for _, row in ipairs(ours) do
    for _, double in ipairs({ false, true }) do
      local ok, err = pcall(function()
        local own, theirs = {}, {}
        for i, id in ipairs({ SNORLAX, PIDGEOT, RATICATE, MAGNETON }) do own[i], theirs[i] = { id, 60, HITS }, { id, 60, HITS } end
        local b = duel(own, theirs, { double = double })
        for turn = 1, 4 do
          if b.result then break end
          for _, team in ipairs({ b.p.party, b.foes }) do for _, mon in ipairs(team) do if mon.hp > 0 then give(mon, row.id) end end end
          local said, ended = H.turn(b, { turn, turn }, { turn, turn })
          if not ended then error("hangs in turn " .. turn .. ": " .. said) end
        end
      end)
      if not ok then broken[#broken + 1] = row.id .. (double and " two against two: " or " alone: ") .. tostring(err) end
    end
  end
  for i = 1, math.min(#broken, 8) do print("   " .. broken[i]:sub(1, 400)) end
  T.eq(#broken, 0, "every item works in every battle")
end
do -- gone with the session
  local b = duel(mine(SNORLAX, { SPLASH, TACKLE }), wall)
  give(b.hero, "ASSAULT_VEST")
  T.check(not b:canUse(b.hero, b.hero.moves[1]), "no Splash in a Vest")
  H.close(game)
  T.check(Rules.canUse(b, b.hero, b.hero.moves[1]), "and nothing of it once the session is over")
end
T.finish("national_dex_gen3 " .. GAME .. " held items")
