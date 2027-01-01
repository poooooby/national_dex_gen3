-- Standalone: luajit mods/national_dex_gen3/tests/gen4_held_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The newer held items on HeartGold / SoulSilver: how they are registered and sold, and what each
-- kind does in a real battle.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart = game.cart
local Holding = require("src.core.game4.battle.Holding")
local Types = require("src.core.game4.battle.Types")
local names = require("src.mods.gen4.Ids").of(cart)
local slotOf = game.mods.exports.national_dex_gen3.slotOf
local function item(id) return assert(names:id("item", id), id) end
local function move(id) return assert(names:id("move", id), id) end

local TACKLE, SPLASH, GROWL, EARTHQUAKE, SURF, EMBER, THUNDERBOLT = 33, 150, 45, 89, 57, 52, 85
local SNORLAX, LAPRAS, RATICATE, PIDGEOT, CHANSEY, GEODUDE, GENGAR = 143, 131, 20, 18, 113, 74, 94
local rows = dofile("mods/national_dex_gen3/data/held_items.lua")

-- ------- the list
local ours = {}
do
  local font = require("src.core.game4.Font").new(cart, 1)
  local Inventory = require("src.core.game4.Inventory")
  local wrong, kinds = nil, {}
  for _, row in ipairs(rows) do
    if require("src.core.game4.ItemList").added(row.index) then
      ours[#ours + 1] = row
      kinds[row.effect.kind] = true
      local name = Inventory.name(cart, row.index)
      if font:width(name) > 72 then wrong = wrong or name end
      local text = game.mods.content.items:get(row.id).description
      if text == "" or text:find("POK") or text:find(" a [AEIOU]") then wrong = wrong or row.id .. ": " .. text end
    end
  end
  T.eq(#ours, 87, "the 87 held items the cartridge lacks")
  T.eq(wrong, nil, "each with a name that fits and a text")
  T.check(kinds.form and kinds.boosterEnergy, "of every kind")
  local Mart = require("src.core.game4.Mart")
  local function sells(clerk, badges, id)
    for _, n in ipairs(Mart.stock({ badges = badges }, clerk)) do if n == item(id) then return true end end
    return false
  end
  T.check(sells(6, 0, "FIRE_GEM") and sells(23, 0, "FIRE_GEM"), "both Department Stores sell them")
  T.check(not sells(6, 4, "ASSAULT_VEST") and sells(6, 5, "ASSAULT_VEST"), "the strong ones by badge")
  T.check(not sells(5, 8, "FIRE_GEM") and not sells(6, 8, "ICE_STONE"), "each at its own counter")
end

-- ------- what they do
-- one against one, mine the faster one; mine and theirs hold what they are given once the battle runs
local function duel(mine, theirs, opts)
  local b = H.duel(cart, mine, theirs, opts)
  b.ally.speed, b.foe.speed = 500, 1
  return b
end
-- my number i comes in, and the foe only splashes
local function enter(b, i)
  b.said, b._decide = {}, function(_, mon) return { user = mon, move = mon.moves[1] } end
  b:switch(i)
  H.rest(b)
  return table.concat(b.said, " ")
end
local function give(b, mon, id) Holding.give(cart, b, mon, item(id)) end
local function hurt(b, i, j)
  local mon, before = b.foe, b.foe.hp
  local said = H.turn(b, i, j)
  return before - mon.hp, said
end
local function has(said, words, what) T.check(said:find(words, 1, true) ~= nil, what .. " (" .. said .. ")") end
local function hasnt(said, words, what) T.check(said:find(words, 1, true) == nil, what .. " (" .. said .. ")") end
local function near(a, b, times, what)
  T.check(math.abs(a - b * times) <= math.max(3, b * times * 0.06), what .. " (" .. a .. " and " .. b .. ")")
end
local function mine(id, moves, level) return { { id, level or 50, moves } } end
local wall = mine(SNORLAX, { SPLASH, TACKLE, GROWL, EMBER }, 100)
-- the damage of a move without and with an item, on either side
local function compare(id, attack, times, what, opts)
  opts = opts or {}
  local out = {}
  for i = 1, 2 do
    local b = duel(mine(opts.user or SNORLAX, { attack, SPLASH }), mine(opts.target or SNORLAX, { SPLASH }, opts.level or 100))
    if opts.setup then opts.setup(b) end
    if i == 2 then give(b, opts.theirs and b.foe or b.ally, id) end
    out[i] = hurt(b, 1, 1)
  end
  near(out[2], out[1], times, what)
end

compare("PIXIE_PLATE", move("MOONBLAST"), 1.2, "Pixie Plate")
compare("PIXIE_PLATE", TACKLE, 1, "and only Fairy moves")
compare("FAIRY_FEATHER", move("MOONBLAST"), 1.2, "Fairy Feather")
compare("GRISEOUS_CORE", 337, 1.2, "Griseous Core on Giratina", { user = 487 })
compare("GRISEOUS_CORE", 337, 1, "and on nobody else", { user = SNORLAX })
compare("WELLSPRING_MASK", TACKLE, 1.2, "Wellspring Mask on Ogerpon", { user = slotOf("OGERPON") })
compare("PUNCHING_GLOVE", 5, 1.1, "Punching Glove")
compare("EVIOLITE", TACKLE, 2 / 3, "Eviolite", { target = CHANSEY, theirs = true })
compare("EVIOLITE", TACKLE, 1, "not on what is grown", { theirs = true })
compare("EVIOLITE", TACKLE, 2 / 3, "on a newer species too", { target = slotOf("DOUBLADE"), theirs = true, level = 60,
  setup = function(b) b.foe.primary, b.foe.secondary = 0, 0 end })
compare("ASSAULT_VEST", SURF, 2 / 3, "Assault Vest", { theirs = true })
compare("ASSAULT_VEST", TACKLE, 1, "on special moves only", { theirs = true })
compare("FLOAT_STONE", 67, 80 / 100, "Float Stone against Low Kick", { theirs = true,
  setup = function(b) b.foe.weight = 1200 end })
compare("ROSELI_BERRY", move("MOONBLAST"), 0.5, "Roseli Berry", { theirs = true,
  setup = function(b) b.foe.primary, b.foe.secondary = 16, 16 end })
compare("UTILITY_UMBRELLA", SURF, 2 / 3, "Utility Umbrella in the rain", { theirs = true, setup = function(b) b.weather = "rain" end })

do -- a Gem
  local b = duel(mine(SNORLAX, { TACKLE, 3, SPLASH }), wall)
  local plain = hurt(b, 1, 1)
  give(b, b.ally, "NORMAL_GEM")
  local lost, said = hurt(b, 1, 1)
  near(lost, plain, 1.3, "Normal Gem")
  has(said, "strengthened", "says so")
  T.eq(Holding.of(b, b.ally), nil, "and is gone")
  near(hurt(b, 1, 1), plain, 1, "it helps once")
  give(b, b.ally, "FIRE_GEM")
  near(hurt(b, 1, 1), plain, 1, "a Gem of another type does nothing")
  T.check(Holding.of(b, b.ally) ~= nil, "and stays")
end
do -- Air Balloon
  local b = duel(mine(SNORLAX, { EARTHQUAKE, TACKLE }), wall)
  give(b, b.foe, "AIR_BALLOON")
  T.eq(hurt(b, 1, 1), 0, "Air Balloon: no Ground move reaches it")
  has(select(2, hurt(b, 2, 1)), "popped", "a hit pops it")
  T.check(hurt(b, 1, 1) > 0, "and the ground is back")
  b = duel(mine(SNORLAX, { 614, TACKLE }), wall) -- Thousand Arrows
  give(b, b.foe, "AIR_BALLOON")
  T.check(hurt(b, 1, 1) > 0, "Thousand Arrows hits its holder")
  b = duel({ { SNORLAX, 50, { SPLASH } }, { RATICATE, 50, { SPLASH } } }, wall)
  b.player.party[2].item = item("AIR_BALLOON")
  b.sides[1].state.spikes = 3
  has(enter(b, 2), "floats in the air", "it says so as it comes out")
  T.eq(b.ally.hp, b.ally.maxHp, "over the spikes")
  b = duel(mine(SNORLAX, { TACKLE }), { { SNORLAX, 100, { SPLASH } }, { LAPRAS, 100, { SPLASH } } })
  local nextOne = b.trainer.party[2]
  nextOne.item = item("AIR_BALLOON") Holding.hold(cart, nextOne, nextOne.item)
  require("src.core.game4.battle.Rules").__ndxMoves.battle = nil
  give(b, b.foe, "EJECT_BUTTON")
  has(H.turn(b, 1, 1), "The foe’s LAPRAS floats", "a foe is called one")
end
do -- Heavy-Duty Boots
  for i = 1, 2 do
    local b = duel({ { SNORLAX, 50, { SPLASH } }, { RATICATE, 50, { SPLASH } } }, wall)
    if i == 2 then b.player.party[2].item = item("HEAVY_DUTY_BOOTS") end
    local state = b.sides[1].state
    state.spikes, state.stealthRock, state.toxicSpikes, state.ndxWeb = 3, 1, 2, 1
    enter(b, 2)
    local whole = b.ally.hp == b.ally.maxHp and not b.ally.status and (b.ally.stages.speed or 0) == 0
    T.eq(whole, i == 2, i == 2 and "Heavy-Duty Boots: nothing on the ground hurts" or "which hurts without them")
  end
end
do -- Ring Target
  local b = duel(mine(SNORLAX, { TACKLE, EARTHQUAKE }), mine(GENGAR, { SPLASH }, 100))
  T.eq(hurt(b, 1, 1), 0, "a Ghost takes no Normal move")
  give(b, b.foe, "RING_TARGET")
  T.check(hurt(b, 1, 1) > 0, "with a Ring Target it does")
  T.eq(b.foe.primary .. "/" .. b.foe.secondary, "7/3", "and is what it was")
end
do -- Rocky Helmet, and the two that keep it off
  local b = duel(mine(SNORLAX, { TACKLE, SURF, 5 }), wall)
  give(b, b.foe, "ROCKY_HELMET")
  has(H.turn(b, 1, 1), "hurt by the Rocky Helmet", "Rocky Helmet")
  T.eq(b.ally.maxHp - b.ally.hp, math.floor(b.ally.maxHp / 6), "a sixth")
  local hp = b.ally.hp
  H.turn(b, 2, 1)
  T.eq(b.ally.hp, hp, "not without contact")
  give(b, b.ally, "PROTECTIVE_PADS")
  H.turn(b, 1, 1)
  T.eq(b.ally.hp, hp, "Protective Pads")
  give(b, b.ally, "PUNCHING_GLOVE")
  H.turn(b, 3, 1)
  T.eq(b.ally.hp, hp, "Punching Glove")
end
-- raised by a hit
for _, row in ipairs({ { "ABSORB_BULB", SURF, { specialAttack = 1 } }, { "CELL_BATTERY", THUNDERBOLT, { attack = 1 } },
    { "LUMINOUS_MOSS", SURF, { specialDefense = 1 } }, { "SNOWBALL", 58, { attack = 1 } },
    { "WEAKNESS_POLICY", 280, { attack = 2, specialAttack = 2 } }, { "KEE_BERRY", TACKLE, { defense = 1 } },
    { "MARANGA_BERRY", SURF, { specialDefense = 1 } } }) do
  local b = duel(mine(SNORLAX, { row[2], 325, EARTHQUAKE }), wall)
  give(b, b.foe, row[1])
  b.foe.stages = {}
  local said = H.turn(b, 1, 1)
  local right = true
  for stat, by in pairs(row[3]) do if (b.foe.stages[stat] or 0) ~= by then right = false end end
  T.check(right and Holding.of(b, b.foe) == nil, row[1] .. " (" .. said .. ")")
end
do
  local b = duel(mine(SNORLAX, { SURF }), wall)
  give(b, b.foe, "CELL_BATTERY")
  H.turn(b, 1, 1)
  T.check(Holding.of(b, b.foe) ~= nil, "a Water move leaves a Cell Battery alone")
end
do -- who leaves
  local two = { { SNORLAX, 100, { SPLASH, TACKLE } }, { LAPRAS, 100, { SPLASH } } }
  local b = duel(mine(SNORLAX, { TACKLE }), two)
  give(b, b.foe, "EJECT_BUTTON")
  has(H.turn(b, 1, 1), "Eject Button", "Eject Button")
  T.eq(b.foe.species, LAPRAS, "the next one is in")
  b = duel(mine(SNORLAX, { TACKLE }), wall)
  give(b, b.foe, "EJECT_BUTTON")
  H.turn(b, 1, 1)
  T.check(Holding.of(b, b.foe) ~= nil, "with nobody to come in it stays")
  b = duel({ { SNORLAX, 50, { SPLASH } }, { LAPRAS, 50, { SPLASH } } }, two)
  give(b, b.ally, "EJECT_BUTTON")
  H.turn(b, 1, 2)
  T.eq(b.ally.species, LAPRAS, "mine makes way as well")
  b = duel({ { SNORLAX, 50, { TACKLE } }, { LAPRAS, 50, { SPLASH } } }, wall)
  give(b, b.foe, "RED_CARD")
  has(H.turn(b, 1, 1), "Red Card", "Red Card")
  T.eq(b.ally.species, LAPRAS, "drags the attacker out")
  T.eq(b.foe.species, SNORLAX, "not its holder")
  b = duel(mine(SNORLAX, { GROWL }), two)
  give(b, b.foe, "EJECT_PACK")
  has(H.turn(b, 1, 1), "Eject Pack", "Eject Pack")
  T.eq(b.foe.species, LAPRAS, "leaves as a stat falls")
  b = duel({ { SNORLAX, 50, { move("OVERHEAT"), SPLASH } }, { LAPRAS, 50, { SPLASH } } }, wall)
  give(b, b.ally, "EJECT_PACK")
  H.turn(b, 1, 1)
  T.eq(b.ally.species, LAPRAS, "by its own doing too")
end
do -- two against two: a move that hits both, and the first of them has the button
  for slot = 1, 2 do
    local theirs = { { SNORLAX, 100, { SPLASH } }, { RATICATE, 100, { SPLASH } }, { CHANSEY, 100, { SPLASH } } }
    local b = H.duel(cart, { { SNORLAX, 50, { SURF } }, { PIDGEOT, 50, { SPLASH } } }, theirs, { double = true })
    give(b, b:monAt(2, slot), "EJECT_BUTTON")
    local _, ended = H.both(b, { 1, 1 }, { 1, 1 })
    T.check(ended and b:monAt(2, slot).species == CHANSEY, "Eject Button in place " .. slot .. " of a double battle")
  end
end
do -- Clear Amulet, Mirror Herb
  local b = duel(mine(SNORLAX, { GROWL, 14, TACKLE }), wall)
  give(b, b.foe, "CLEAR_AMULET")
  has(H.turn(b, 1, 1), "Clear Amulet", "Clear Amulet")
  T.eq(b.foe.stages.attack or 0, 0, "nothing falls")
  give(b, b.foe, "MIRROR_HERB")
  H.turn(b, 2, 1)
  T.eq((b.ally.stages.attack or 0) .. "/" .. (b.foe.stages.attack or 0), "2/2", "Mirror Herb copies a Swords Dance")
  T.eq(Holding.of(b, b.foe), nil, "once")
end
do -- Intimidate
  local ARBOK = 24
  for _, row in ipairs({ { "CLEAR_AMULET", 0, 0 }, { "ADRENALINE_ORB", -1, 1 } }) do
    local b = duel({ { SNORLAX, 50, { SPLASH } }, { ARBOK, 50, { SPLASH } } }, wall)
    b.player.party[2].ability = 22
    give(b, b.foe, row[1])
    local said = enter(b, 2)
    T.eq((b.foe.stages.attack or 0) .. "/" .. (b.foe.stages.speed or 0), row[2] .. "/" .. row[3], row[1] .. " and Intimidate")
    if row[1] == "CLEAR_AMULET" then
      has(said, "Clear Amulet", "it is named")
    end
  end
end
do -- Heavy-Duty Boots on a Poison type
  local b = duel({ { SNORLAX, 50, { SPLASH } }, { 24, 50, { SPLASH } } }, wall)
  b.sides[1].state.toxicSpikes = 1
  b.player.party[2].item = item("HEAVY_DUTY_BOOTS")
  has(enter(b, 2), "poison spikes away", "Arbok in boots")
  T.eq(b.sides[1].state.toxicSpikes, nil, "clears the Toxic Spikes")
  T.eq(b.ally.status, nil, "and is well")
end
do -- Eject Pack and Intimidate
  local ARBOK, Battle = 24, require("src.core.game4.battle.Battle")
  local stay = { SNORLAX, 50, { SPLASH } }
  local two = { { SNORLAX, 50, { SPLASH } }, { LAPRAS, 50, { SPLASH } } }
  local b = duel({ stay, { ARBOK, 50, { SPLASH } } }, two)
  b.player.party[2].ability = 22
  give(b, b.foe, "EJECT_PACK")
  has(enter(b, 2), "Eject Pack", "Intimidate sets it off")
  T.eq(b.foe.species .. "/" .. b.phase, LAPRAS .. "/choose", "the next one is in, and the turn is over")
  b = duel({ stay, { ARBOK, 50, { SPLASH } } }, { stay })
  b.player.party[2].ability = 22
  give(b, b.foe, "EJECT_PACK")
  enter(b, 2)
  T.check(Holding.of(b, b.foe) ~= nil, "with nobody to come in it stays")
  -- before the first turn
  local ready = Battle._ready
  function Battle._ready(self, ...)
    if not self.ndxSet then
      self.ndxSet = true
      give(self, self.ally, "EJECT_PACK")
      self.foe.ability = 22
    end
    return ready(self, ...)
  end
  b = duel(two, { { ARBOK, 50, { SPLASH } } })
  Battle._ready = ready
  T.eq(b.ally.species .. "/" .. b.phase .. "/" .. b.turns, LAPRAS .. "/choose/0", "mine makes way before the first command")
  T.check(select(2, H.turn(b, 1, 1)), "and the battle goes on")
end
do -- Assault Vest, Safety Goggles, Covert Cloak, Ability Shield
  local b = duel(mine(SNORLAX, { SPLASH, TACKLE, 79, 188 }), wall)
  give(b, b.ally, "ASSAULT_VEST")
  local Choice = require("src.core.game4.battle.Choice")
  T.check(Choice.blocked(b.ally, b.ally.moves[1]) and not Choice.blocked(b.ally, b.ally.moves[2]), "Assault Vest: attacks only")
  T.eq(#Choice.available(b.ally), 2, "the computer knows as well")
  give(b, b.ally, "NORMAL_GEM")
  give(b, b.foe, "SAFETY_GOGGLES")
  has(H.turn(b, 3, 1), "unaffected", "Safety Goggles stop Sleep Powder")
  b.weather, b.field.weatherTurns = "hail", 5
  local hp = b.foe.hp
  H.turn(b, 1, 1)
  T.eq(b.foe.hp, hp, "and hail")
  b = duel(mine(SNORLAX, { move("NUZZLE"), 188 }), mine(LAPRAS, { SPLASH }, 100), { random = function() return 1 end })
  give(b, b.foe, "COVERT_CLOAK")
  H.turn(b, 1, 1)
  T.eq(b.foe.status, nil, "Covert Cloak: no added effect")
  H.turn(b, 2, 1)
  T.eq(b.foe.status, nil, "of the cartridge's moves either")
  give(b, b.foe, "CELL_BATTERY")
  b.foe.hp = b.foe.maxHp
  H.turn(b, 2, 1)
  T.eq(b.foe.status, "poison", "which comes without it")
  b = duel(mine(SNORLAX, { 380 }), wall)
  local ability = b.foe.ability
  give(b, b.foe, "ABILITY_SHIELD")
  has(H.turn(b, 1, 1), "protected by its Ability Shield", "Ability Shield")
  T.check(require("src.core.game4.battle.Abilities").of(b.foe) == ability, "its Ability is still there")
end
do -- hits, misses, sound
  local function strikes(id)
    local b = duel(mine(SNORLAX, { 3 }), wall, { random = function() return 1 end })
    if id then give(b, b.ally, id) end
    return H.turn(b, 1, 1):match("(%d) time")
  end
  local plain, loaded = tonumber(strikes()), tonumber(strikes("LOADED_DICE"))
  T.check(plain and loaded and plain < 4 and loaded >= 4, "Loaded Dice (" .. tostring(plain) .. ", " .. tostring(loaded) .. ")")
  local b = duel(mine(SNORLAX, { 87, 304 }), wall, { random = function(n) return n end })
  give(b, b.ally, "BLUNDER_POLICY")
  H.turn(b, 1, 1)
  T.eq(b.ally.stages.speed, 2, "Blunder Policy after a miss")
  give(b, b.ally, "THROAT_SPRAY")
  H.turn(b, 2, 1)
  T.eq(b.ally.stages.specialAttack, 1, "Throat Spray after a sound move")
end
do -- terrains and rooms
  local b = duel(mine(SNORLAX, { move("ELECTRIC_TERRAIN"), 433, SPLASH }), wall)
  give(b, b.ally, "TERRAIN_EXTENDER")
  give(b, b.foe, "ELECTRIC_SEED")
  H.turn(b, 1, 1)
  T.eq(b.field.ndxTerrain.turns, 7, "Terrain Extender: eight turns, one of them gone")
  T.eq(b.foe.stages.defense, 1, "Electric Seed")
  T.eq(Holding.of(b, b.foe), nil, "is used up")
  give(b, b.foe, "ROOM_SERVICE")
  H.turn(b, 2, 1)
  T.eq(b.foe.stages.speed, -1, "Room Service")
  give(b, b.foe, "GRASSY_SEED")
  H.turn(b, 3, 1)
  T.check(Holding.of(b, b.foe) ~= nil, "a seed of another terrain waits")
end
do -- Booster Energy
  local TUSK, VALIANT = slotOf("GREAT_TUSK"), slotOf("IRON_VALIANT")
  local Order = require("src.core.game4.battle.Order")
  local FIVE = { "attack", "defense", "specialAttack", "specialDefense", "speed" }
  local function best(mon)
    local top
    for _, stat in ipairs(FIVE) do if not top or mon[stat] > mon[top] then top = stat end end
    return top
  end
  for _, id in ipairs({ TUSK, VALIANT }) do
    local b = duel({ { SNORLAX, 50, { SPLASH } }, { id, 50, { SPLASH, 226 } } }, wall)
    give(b, b.ally, "BOOSTER_ENERGY")
    H.turn(b, 1, 1)
    T.check(Holding.of(b, b.ally) ~= nil and not b.ally.volatile.ndxBooster, "nothing for Snorlax")
    b.player.party[2].item = item("BOOSTER_ENERGY")
    local said = enter(b, 2)
    T.eq(tostring(b.ally.volatile.ndxBooster) .. tostring(Holding.of(b, b.ally)), best(b.ally) .. "nil", "used up as it comes out")
    has(said, id == TUSK and "Boost Energy to activate Protosynthesis!" or "Boost Energy to activate Quark Drive!", "and told")
    has(said, "was heightened!", "with the stat")
    enter(b, 1)
    T.eq(b.ally.volatile.ndxBooster, nil, "gone as it leaves")
  end
  local b = duel(mine(TUSK, { SPLASH }), wall)
  local plain = Order.speed(b, b.ally)
  b.ally.stages.attack = -6
  give(b, b.ally, "BOOSTER_ENERGY")
  H.turn(b, 1, 1)
  T.eq(b.ally.volatile.ndxBooster, "speed", "500 Speed is the best, and stages count")
  T.eq(Order.speed(b, b.ally), math.floor(plain * 1.5), "by half")
  for _, row in ipairs({ { "attack", TACKLE, 1.3 }, { "attack", SURF, 1 }, { "specialAttack", SURF, 1.3 }, { "defense", TACKLE, 1 / 1.3, true },
      { "specialDefense", SURF, 1 / 1.3, true }, { "specialDefense", TACKLE, 1, true } }) do
    local lost = {}
    for i = 1, 2 do
      b = duel(mine(SNORLAX, { row[2] }), wall)
      if i == 2 then (row[4] and b.foe or b.ally).volatile.ndxBooster = row[1] end
      lost[i] = hurt(b, 1, 1)
    end
    near(lost[2], lost[1], row[3], row[1] .. " with move " .. row[2])
  end
end
do -- Binding Band
  local lost = {}
  for i = 1, 2 do
    local b = duel(mine(SNORLAX, { 20, SPLASH }), wall)
    if i == 2 then give(b, b.ally, "BINDING_BAND") end
    H.turn(b, 1, 1)
    lost[i] = hurt(b, 2, 1)
  end
  near(lost[2], lost[1], 4 / 3, "Binding Band")
end
do -- Embargo, and somebody with Klutz
  local b = duel(mine(SNORLAX, { TACKLE }), wall)
  give(b, b.foe, "ROCKY_HELMET")
  b.foe.volatile.embargo = 5
  H.turn(b, 1, 1)
  T.eq(b.ally.hp, b.ally.maxHp, "Embargo keeps them quiet")
end

-- ------- every one, on both sides, alone and in a double battle
do
  local broken = {}
  local HITS = { SURF, move("MOONBLAST"), 3, GROWL }
  for _, row in ipairs(ours) do
    for _, double in ipairs({ false, true }) do
      local ok, err = pcall(function()
        local mineAll, theirs = {}, {}
        for i, id in ipairs({ SNORLAX, PIDGEOT, RATICATE, CHANSEY }) do
          mineAll[i], theirs[i] = { id, 60, HITS }, { id, 60, HITS }
        end
        local b = H.duel(cart, mineAll, theirs, { double = double })
        for turn = 1, 4 do
          if b.phase ~= "choose" then break end
          for _, mon in ipairs(b:mons()) do if mon.hp > 0 then give(b, mon, row.id) end end
          local _, ended
          if double then _, ended = H.both(b, { turn, turn }, { turn, turn })
          else _, ended = H.turn(b, turn, turn) end
          if not ended then error("the battle hangs in turn " .. turn) end
        end
      end)
      if not ok then broken[#broken + 1] = row.id .. (double and " two against two: " or " alone: ") .. tostring(err) end
    end
  end
  T.eq(#broken, 0, "every item works in every battle (" .. tostring(broken[1]) .. ")")
end

do -- gone with the session
  local b = duel(mine(SNORLAX, { TACKLE }), wall)
  give(b, b.foe, "AIR_BALLOON")
  T.eq(Types.multiplier(4, b.foe), 0, "in the air")
  H.close(game)
  T.eq(Types.multiplier(4, b.foe), 1, "and not once the session is over")
end
T.finish("national_dex_gen3 Gen 4 held items")
