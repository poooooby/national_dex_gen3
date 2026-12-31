-- Standalone: luajit mods/national_dex_gen3/tests/gen4_moves_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The newer moves on HeartGold / SoulSilver, in real battles: every one is used by both sides, alone
-- and in a double battle, and those with rules of their own do what they should.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart = game.cart
local MoveList = require("src.core.game4.MoveList")
local Rules = require("src.core.game4.battle.Rules")

local TACKLE, SPLASH, GROWL, QUICK, EARTHQUAKE, SURF, EMBER, THUNDERBOLT, TOXIC, HAIL, PROTECT =
  33, 150, 45, 98, 89, 57, 52, 85, 92, 258, 182
local SNORLAX, LAPRAS, RATICATE, PIDGEOT, MAGNETON, GEODUDE = 143, 131, 20, 18, 82, 74

-- ------- the list
local moves, list = game.mods.content.moves, MoveList.list()
local ids = {}
for _, n in ipairs(list) do ids[moves.get and require("src.mods.gen4.Ids").of(cart):name("move", n)] = n end
local zmoves = {}
for _, z in ipairs(dofile("mods/national_dex_gen3/data/gimmicks.lua").zmoves) do zmoves[z.num] = true end
T.eq(#list, 365, "331 newer moves and 34 Z-Moves")
do
  local wrong
  for id, n in pairs(ids) do
    local row = moves:get(id)
    if not row or row.index ~= n or #row.name > 16 and not zmoves[n] or row.description == "" then wrong = wrong or id end
  end
  T.eq(wrong, nil, "each can be read, with a name and a text")
  local mist = moves:get("MISTY_TERRAIN")
  T.eq(mist.index .. "/" .. mist.native.target .. "/" .. mist.category, "581/64/status", "a move's number is its National one")
  T.eq(moves:get("BOOMBURST").native.target, 8, "Boomburst hits everyone else")
  T.eq(moves:get("NUZZLE").native.flags % 2, 1, "Nuzzle makes contact")
end

-- ------- every one of them
do
  local broken = {}
  local function try(n, what, fn)
    local ok, ended = pcall(fn)
    if not ok or ended == false then broken[#broken + 1] = n .. " " .. what .. ": " .. tostring(ended) end
  end
  for _, n in ipairs(list) do
    try(n, "alone", function()
      local b = H.duel(cart, { { SNORLAX, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } },
        { { LAPRAS, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } })
      for turn = 1, 4 do
        if b.phase ~= "choose" then break end
        local _, ended = H.turn(b, 1, turn == 1 and 2 or turn < 4 and 1 or nil)
        if not ended then return false end
      end
    end)
    try(n, "two against two", function()
      local b = H.duel(cart, { { SNORLAX, 60, { n, SPLASH } }, { PIDGEOT, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } },
        { { LAPRAS, 60, { n, SPLASH } }, { MAGNETON, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } }, { double = true })
      for turn = 1, 3 do
        if b.phase ~= "choose" then break end
        local _, ended = H.both(b, { 1, 1 }, { turn == 1 and 2 or 1, turn == 1 and 2 or 1 })
        if not ended then return false end
      end
    end)
  end
  T.eq(#broken, 0, "every move can be used by everyone (" .. tostring(broken[1]) .. ")")
end

-- ------- what they do
-- one against one; mine is faster unless told otherwise
local function duel(mine, theirs, opts)
  local b = H.duel(cart, mine, theirs, opts)
  b.ally.speed, b.foe.speed = 500, 1
  return b
end
local function hurt(b, i, j)
  local mon, before = b.foe, b.foe.hp
  local said = H.turn(b, i, j)
  return before - mon.hp, said
end
local function has(said, words, what) T.check(said:find(words, 1, true) ~= nil, what .. " (" .. said .. ")") end
local function near(a, b, times, what)
  T.check(math.abs(a - b * times) <= math.max(3, b * times * 0.06), what .. " (" .. a .. " and " .. b .. ")")
end
local big = { LAPRAS, 100, { SPLASH, GROWL, QUICK, EMBER } }

do -- terrain
  local b = duel({ { SNORLAX, 40, { ids.ELECTRIC_TERRAIN, THUNDERBOLT, SPLASH } } }, { big })
  local plain = hurt(b, 2, 1)
  has(H.turn(b, 1, 1), "electric current", "Electric Terrain")
  near(hurt(b, 2, 1), plain, 1.3, "Electric moves hit harder on it")
  for _ = 1, 3 do H.turn(b, 3, 1) end
  T.eq(b.field.ndxTerrain, nil, "it is over after five turns")
  b = duel({ { SNORLAX, 40, { ids.MISTY_TERRAIN, TOXIC } } }, { big })
  H.turn(b, 1, 1) H.turn(b, 2, 1)
  T.eq(b.foe.status, nil, "no poison on Misty Terrain")
  b = duel({ { SNORLAX, 40, { ids.PSYCHIC_TERRAIN, SPLASH } } }, { big })
  H.turn(b, 1, 1)
  local hp = b.ally.hp
  has(H.turn(b, 2, 3), "psychic terrain", "Quick Attack fails on Psychic Terrain")
  T.eq(b.ally.hp, hp, "and does nothing")
  b = duel({ { SNORLAX, 40, { ids.GRASSY_TERRAIN, SPLASH } } }, { big })
  b.ally.hp = 50
  H.turn(b, 1, 1)
  T.check(b.ally.hp > 50, "Grassy Terrain heals a little")
end

do -- shields
  local b = duel({ { SNORLAX, 40, { ids.KINGS_SHIELD, SPLASH } } }, { { LAPRAS, 50, { TACKLE, GROWL } } })
  local said = H.turn(b, 1, 1)
  has(said, "protected itself", "King's Shield")
  T.eq(b.foe.stages.attack, -1, "costs an attacker its Attack")
  b = duel({ { SNORLAX, 40, { ids.KINGS_SHIELD, SPLASH } } }, { { LAPRAS, 50, { TACKLE, GROWL } } })
  H.turn(b, 1, 2)
  T.eq(b.ally.stages.attack, -1, "and lets Growl through")
  b = duel({ { SNORLAX, 40, { ids.SPIKY_SHIELD } } }, { { LAPRAS, 50, { TACKLE } } })
  local hp = b.foe.hp
  H.turn(b, 1, 1)
  T.eq(hp - b.foe.hp, math.floor(b.foe.maxHp / 8), "Spiky Shield hurts by an eighth")
  b = duel({ { SNORLAX, 40, { ids.QUICK_GUARD } } }, { big })
  has(H.turn(b, 1, 3), "protected by its team", "Quick Guard stops Quick Attack")
end

do -- types
  local b = duel({ { SNORLAX, 40, { ids.FREEZE_DRY, ids.SOAK, ids.TRICK_OR_TREAT, THUNDERBOLT } } }, { { 9, 100, { SPLASH } } })
  has(select(2, hurt(b, 1, 1)), "super effective", "Freeze-Dry is good against Water")
  b = duel({ { SNORLAX, 40, { ids.SOAK, THUNDERBOLT, ids.TRICK_OR_TREAT, TACKLE } } }, { { GEODUDE, 100, { SPLASH } } })
  has(H.turn(b, 1, 1), "WATER", "Soak")
  T.check(hurt(b, 2, 1) > 0, "a Rock and Ground type that was soaked feels Thunderbolt")
  H.turn(b, 3, 1)
  T.eq(hurt(b, 4, 1), 0, "with Ghost added Tackle can't touch it")
  b = duel({ { SNORLAX, 40, { ids.SMACK_DOWN, EARTHQUAKE } } }, { { PIDGEOT, 100, { SPLASH } } })
  T.eq(hurt(b, 2, 1), 0, "Earthquake misses what flies")
  has(H.turn(b, 1, 1), "fell straight down", "Smack Down")
  T.check(hurt(b, 2, 1) > 0, "and then it doesn't")
end

do -- which stats count
  local function dealt(move, change)
    local b = duel({ { SNORLAX, 40, { ids[move] } } }, { big })
    change(b.ally, b.foe)
    return (hurt(b, 1, 1))
  end
  T.check(dealt("FOUL_PLAY", function(_, foe) foe.attack = 600 end) > 1.8 * dealt("FOUL_PLAY", function(_, foe) foe.attack = 200 end),
    "Foul Play uses the target's Attack")
  T.check(dealt("BODY_PRESS", function(own) own.defense = 600 end) > 1.8 * dealt("BODY_PRESS", function(own) own.defense = 200 end),
    "Body Press the user's Defense")
  T.check(dealt("PSYSHOCK", function(_, foe) foe.defense = 100 end) > 1.8 * dealt("PSYSHOCK", function(_, foe) foe.defense = 300 end),
    "Psyshock the target's Defense")
  local b = duel({ { SNORLAX, 40, { ids.GUARD_SPLIT, SPLASH } }, { RATICATE, 40, { SPLASH } } }, { big })
  local own = b.ally.defense
  H.turn(b, 1, 1)
  local mon = b.ally
  T.check(mon.defense > own, "Guard Split")
  require("src.core.game4.battle.Abilities").left(mon)
  T.eq(mon.defense, own, "is over when it leaves")
end

do -- power
  local b = duel({ { SNORLAX, 40, { ids.ECHOED_VOICE, ids.RAGE_FIST, SPLASH, ids.HEX } } }, { { LAPRAS, 100, { SPLASH, TACKLE } } })
  local one = hurt(b, 1, 1)
  near(hurt(b, 1, 1), one, 2, "Echoed Voice grows")
  b = duel({ { SNORLAX, 60, { ids.RAGE_FIST, SPLASH } } }, { { LAPRAS, 40, { SPLASH, TACKLE } } })
  b.foe.maxHp, b.foe.hp = 900, 900
  one = hurt(b, 1, 1)
  H.turn(b, 2, 2)
  near(hurt(b, 1, 1), one, 2, "Rage Fist, once its user was hit")
  b = duel({ { SNORLAX, 40, { ids.HEX, TOXIC } } }, { big })
  one = hurt(b, 1, 1)
  b.foe.status = "burn"
  local mon, before = b.foe, b.foe.hp
  H.turn(b, 1, 1)
  near(before - mon.hp - math.floor(mon.maxHp / 8), one, 2, "Hex on someone who is ill")
  b = duel({ { SNORLAX, 40, { ids.STOMPING_TANTRUM, ids.BELCH } } }, { big })
  one = hurt(b, 1, 1)
  has(H.turn(b, 2, 1), "failed", "Belch without a Berry")
  near(hurt(b, 1, 1), one, 2, "Stomping Tantrum after a failure")
  b = duel({ { SNORLAX, 40, { ids.GIGATON_HAMMER, SPLASH } } }, { big })
  H.turn(b, 1, 1)
  T.check(Rules.moveBlocked(b.ally, b.ally.moves[1]), "Gigaton Hammer can't be chosen twice in a row")
  H.turn(b, 2, 1)
  T.check(not Rules.moveBlocked(b.ally, b.ally.moves[1]), "but again after another move")
end

do -- coming and going
  local two = { { LAPRAS, 50, { SPLASH, TACKLE } }, { RATICATE, 50, { SPLASH } } }
  local b = duel({ { SNORLAX, 40, { ids.STICKY_WEB, ids.DRAGON_TAIL } } }, two)
  H.turn(b, 1, 1)
  local said = H.turn(b, 2, 1)
  has(said, "dragged out", "Dragon Tail")
  T.eq(b.foe.species, RATICATE, "brings the next one")
  T.eq(b.foe.stages.speed, -1, "which lands in the Sticky Web")
  b = duel({ { SNORLAX, 40, { ids.SHED_TAIL } }, { RATICATE, 40, { SPLASH } } }, two)
  H.turn(b, 1, 1)
  T.eq(b.ally.species, RATICATE, "Shed Tail changes places")
  T.check((b.ally.volatile.substitute or 0) > 0, "and leaves a substitute")
  b = duel({ { SNORLAX, 40, { ids.REVIVAL_BLESSING } }, { RATICATE, 40, { SPLASH } } }, two)
  b.player.party[2].hp = 0
  has(H.turn(b, 1, 1), "was revived", "Revival Blessing")
  T.check(b.player.party[2].hp > 0, "and the fallen one can fight again")
end

do -- what lasts
  local b = duel({ { SNORLAX, 40, { ids.SALT_CURE, SPLASH } } }, { { PIDGEOT, 100, { SPLASH } } })
  H.turn(b, 1, 1)
  local mon, before = b.foe, b.foe.hp
  has(H.turn(b, 2, 1), "Salt Cure", "Salt Cure goes on")
  T.eq(before - mon.hp, math.floor(mon.maxHp / 8), "by an eighth each turn")
  b = duel({ { SNORLAX, 40, { HAIL, ids.AURORA_VEIL, SPLASH } } }, { { 9, 40, { SPLASH, TACKLE } } })
  local own, hp = b.ally, b.ally.hp
  H.turn(b, 3, 2)
  local plain = hp - own.hp
  H.turn(b, 1, 1)
  has(H.turn(b, 2, 1), "stronger against attacks", "Aurora Veil in hail")
  own.hp = own.maxHp
  hp = own.hp
  H.turn(b, 3, 2)
  near(hp - own.hp - math.floor(own.maxHp / 16), plain, 0.5, "halves the damage")
  b = duel({ { SNORLAX, 40, { ids.POWDER } } }, { big })
  hp = b.foe.hp
  has(H.turn(b, 1, 4), "exploded", "Powder")
  T.eq(hp - b.foe.hp, math.floor(b.foe.maxHp / 4), "costs a quarter")
  b = duel({ { SNORLAX, 40, { ids.THROAT_CHOP, SPLASH } } }, { big })
  H.turn(b, 1, 1)
  T.check(Rules.moveBlocked(b.foe, b.foe.moves[2]), "no Growl after a Throat Chop")
end

do -- in a double battle
  local pair = { { LAPRAS, 60, { SPLASH, TACKLE } }, { MAGNETON, 60, { SPLASH, TACKLE } } }
  local b = H.duel(cart, { { SNORLAX, 60, { ids.AROMATIC_MIST, ids.LIFE_DEW } }, { PIDGEOT, 60, { SPLASH } } }, pair, { double = true })
  H.both(b, { 1, 1 }, { 1, 1 })
  T.eq(b.allies[2].stages.specialDefense, 1, "Aromatic Mist is for the partner")
  b.allies[2].hp = 10
  H.both(b, { 2, 1 }, { 1, 1 })
  T.check(b.allies[2].hp > 10, "Life Dew heals both")
  b = H.duel(cart, { { SNORLAX, 60, { ids.RAGE_POWDER } }, { PIDGEOT, 60, { SPLASH } } }, pair, { double = true })
  local other = b.allies[2].hp
  H.both(b, { 1, 1 }, { 2, 2 })
  T.eq(b.allies[2].hp, other, "Rage Powder draws both attacks")
  -- Ally Switch
  b = H.duel(cart, { { SNORLAX, 60, { ids.ALLY_SWITCH, SPLASH } }, { PIDGEOT, 60, { SPLASH } } }, pair, { double = true })
  local one, two = b.allies[1], b.allies[2]
  local said, ended = H.both(b, { 1, 1 }, { 2, 2 })
  T.check(ended and said:find("SNORLAX and PIDGEOT switched places!", 1, true), "Ally Switch says so (" .. said .. ")")
  T.check(b.allies[1] == two and b.allies[2] == one, "the two changed places")
  T.eq(b.activeSlots[1] .. b.activeSlots[2], "21", "with their numbers in the party")
  T.eq(one.hp, one.maxHp, "what was aimed at Snorlax")
  T.check(two.hp < two.maxHp, "hits Pidgeot")
  T.check(select(2, H.both(b, { 1, 2 }, { 1, 1 })), "and both obey in their new places")
  local held = b.player.party[2]
  b:_save()
  T.eq(held.species, PIDGEOT, "each one's record stays its own")
  b = H.duel(cart, { { SNORLAX, 60, { ids.ALLY_SWITCH } } }, { { LAPRAS, 60, { SPLASH } } })
  T.check(H.turn(b, 1, 1):find("failed", 1, true), "alone it fails")
  b = H.duel(cart, { { SNORLAX, 60, { SPLASH, TACKLE } }, { PIDGEOT, 60, { SPLASH } } },
    { { LAPRAS, 60, { ids.ALLY_SWITCH } }, { MAGNETON, 60, { SPLASH } } }, { double = true })
  one = b.foes[1]
  H.both(b, { 2, 1 }, { 1, 1 })
  T.check(b.foes[2] == one and one.hp == one.maxHp and b.foes[1].hp < b.foes[1].maxHp, "the foe's too")
end

-- ------- in saves and learnsets
do
  local Roster = require("src.core.game4.battle.Roster")
  local mon = Roster.mon(cart, { species = game.mods.exports.national_dex_gen3.slotOf("ARMAROUGE"), level = 60, pid = 1 })
  local own
  for _, mv in ipairs(mon.moves) do if mv.id > 511 then own = mv.name end end
  T.check(own ~= nil, "a wild Armarouge knows a newer move (" .. tostring(own) .. ")")
  local pack = require("src.core.game4.battle.Effects")
  local tackle = { effect = 0, id = ids.KINGS_SHIELD }
  T.check(pack.of(tackle) ~= nil, "the rules are in")
  H.close(game)
  T.eq(pack.of(tackle), nil, "and gone with the session")
end
T.finish("national_dex_gen3 Gen 4 moves")
