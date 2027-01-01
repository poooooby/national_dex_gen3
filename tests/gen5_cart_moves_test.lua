-- Standalone: luajit mods/national_dex_gen3/tests/gen5_cart_moves_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The cartridge's own moves on Black / White (src/gen5/cart_moves.lua, cart_rules.lua): every one of the 559 is used
-- by both sides, alone and two against two, and those the engine has no rules for do what they should.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local Rules = require("src.core.game5.battle.Rules")
local game = H.session(true)
local record = game.mods and game.mods.mods.national_dex_gen3
T.check(record and record.state == "loaded", "the mod loads (" .. tostring(record and (record.error or record.state)) .. ")")
local hub, data = Rules.__ndxMoves, game.battle.data
T.eq(hub.on.cart, true, "with the cartridge's own moves")

local TACKLE, SPLASH = 33, 150
local SNORLAX, LAPRAS, RATICATE, PIDGEOT, MAGNETON = 143, 131, 20, 18, 82

-- ------- every one of them
-- (one move by its number, or `rules` for the second half alone)
local ONLY = arg and tonumber(arg[2])
if not (arg and arg[2] == "rules") then
  local broken = {}
  local function try(n, what, fn)
    local ok, ended, said = pcall(fn)
    if not ok or ended == false then
      broken[#broken + 1] = n .. " " .. data:move(n).name .. " " .. what .. ": " .. tostring(ok and said or ended)
    end
  end
  for n = ONLY or 1, ONLY or 559 do
    try(n, "alone", function()
      local b = H.duel(game, { { SNORLAX, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } },
        { { LAPRAS, 60, { n, TACKLE } }, { RATICATE, 50, { TACKLE } } })
      for turn = 1, 4 do
        if b.result then break end
        local said, ended = H.turn(b, 1, turn == 1 and 2 or 1)
        if ONLY then print(said) end
        if not ended then return false, said end
      end
      H.over(b)
    end)
    try(n, "two against two", function()
      local b = H.duel(game, { { SNORLAX, 60, { n, SPLASH } }, { PIDGEOT, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } },
        { { LAPRAS, 60, { n, TACKLE } }, { MAGNETON, 60, { n, TACKLE } }, { RATICATE, 50, { TACKLE } } }, { double = true })
      for turn = 1, 3 do
        if b.result then break end
        local said, ended = H.turn(b, { 1, 1 }, turn == 1 and { 2, 2 } or { 1, 1 })
        if ONLY then print(said) end
        if not ended then return false, said end
      end
      H.over(b)
    end)
  end
  for i = 1, math.min(25, #broken) do print("   " .. broken[i]:sub(1, 500)) end
  T.eq(#broken, 0, "every move can be used by everyone")
end
if ONLY then T.finish("one move") return end

-- ------- what they do
local ALAKAZAM, GENGAR, DITTO, GOLEM, CHANSEY, AERODACTYL = 65, 94, 132, 76, 113, 142
local NONE = 50 -- Run Away: an Ability that does nothing here
local function duel(mine, theirs, opts) return H.duel(game, mine, theirs, opts) end
local function mon(id, level, moves, more)
  local row = { id, level, moves, ability = NONE }
  for key, value in pairs(more or {}) do row[key] = value end
  return row
end
local function high(low, top) return top or low end
local function low(first, top) return top and first or 1 end
-- one turn of one against one: my move, theirs. Returns the battle and what was said
local function once(move, other, more)
  more = more or {}
  local b = duel({ mon(more.me or ALAKAZAM, more.level or 60, { move, SPLASH, more.third }, more.mine), mon(RATICATE, 50, { TACKLE }) },
    { mon(more.foe or SNORLAX, 60, { other or SPLASH, SPLASH }, more.theirs), mon(RATICATE, 50, { TACKLE }) }, { roll = more.roll })
  if more.set then more.set(b, b.hero, b.foe) end
  local hero, foe = b.hero, b.foe
  local said = H.turn(b, 1, 1)
  return b, said, hero, foe
end
local function has(said, text, what) T.check(said:find(text, 1, true) ~= nil, what .. (said:find(text, 1, true) and "" or " -- " .. said)) end
local function lacks(said, text, what) T.check(said:find(text, 1, true) == nil, what .. (said:find(text, 1, true) and " -- " .. said or "")) end
local TELEPORT, TRANSFORM, WISH, MEMENTO, HEALING_WISH, LUNAR_DANCE, DESTINY_BOND, FOLLOW_ME, ATTRACT =
  100, 144, 273, 262, 361, 461, 194, 266, 213
local PROTECT, SPIKES, SUBSTITUTE, SLEEP, TOXIC, RECOVER, SWORDS_DANCE = 182, 191, 164, 147, 92, 105, 14

do -- Transform
  local b, said, hero, foe = once(TRANSFORM, TACKLE, { me = DITTO, foe = LAPRAS })
  local own = b.ndxMoves[hero].own
  has(said, "Ditto transformed into Lapras!", "Transform")
  T.eq(hero.moves[1].id .. "/" .. hero.moves[1].pp, TACKLE .. "/5", "it has the other's moves, with 5 PP each")
  T.eq(Rules.stat(b, hero, 2), Rules.stat(b, foe, 2), "and its Attack")
  T.eq(hub.on.K.is(b, hero, 14), true, "and its types")
  T.eq(hero.id, DITTO, "and stays what it is")
  T.eq(hub.on.abilities.illusion.masks[hero].id, LAPRAS, "it looks like the other")
  local names = {}
  local nothing = function() end
  local box = { font = { draw = function(_, text) names[#names + 1] = text end, width = function() return 0 end }, player = nothing, plain = nothing,
    enemy = nothing, bar = nothing, numbers = nothing, tile = nothing, fill = nothing, experience = nothing }
  pcall(require("src.core.game5.battle.Gauge").draw, box, b, hero, true, false, hero.hp, 0)
  T.eq(names[1], "Ditto", "with its own name on its HP box")
  H.swap(b, 2)
  T.eq(hero.moves == own, true, "back in the party it has its own moves")
  b = once(TRANSFORM, SPLASH, { me = DITTO })
  local mine, real = b.hero, b.ndxMoves[b.hero].own
  H.over(b)
  T.eq(mine.moves == real, true, "and after the battle")
  T.eq(real[1].id, TRANSFORM, "none of them lost")
end
do -- fainting for others
  local b, said, _, foe = once(MEMENTO)
  T.eq((b.stages[foe][2] or 0) .. "/" .. (b.stages[foe][5] or 0), "-2/-2", "Memento lowers Attack and Sp. Atk by two")
  T.eq(b.hero.id, RATICATE, "and its user faints")
  b, said = once(HEALING_WISH, SPLASH, { set = function(b) b.p.party[2].hp, b.p.party[2].status = 5, 1 end })
  T.eq(b.hero.hp == b.hero.maxHp and b.hero.status == nil, true, "Healing Wish: the next one is well")
  b = duel({ mon(ALAKAZAM, 60, { HEALING_WISH }) }, { mon(SNORLAX, 60, { SPLASH }) })
  has(H.turn(b, 1, 1), "failed", "not without a next one")
  b = once(LUNAR_DANCE, SPLASH, { set = function(b) b.p.party[2].hp, b.p.party[2].moves[1].pp = 5, 1 end })
  T.eq(b.hero.moves[1].pp, data:pp(b.hero.moves[1]), "Lunar Dance: PP too")
  b, said, _, foe = once(DESTINY_BOND, 63, { set = function(_, hero) hero.hp = 1 end, roll = low })
  T.eq(foe.hp, 0, "Destiny Bond takes the attacker along")
  has(said, "took its attacker down with it", "and says so")
end
do -- two against two
  local b = duel({ mon(ALAKAZAM, 60, { FOLLOW_ME }), mon(PIDGEOT, 60, { SPLASH }), mon(RATICATE, 50, { TACKLE }) },
    { mon(SNORLAX, 60, { TACKLE }), mon(LAPRAS, 60, { TACKLE }) }, { double = true })
  local other = b.allies[2]
  H.turn(b, { 1, 1 }, { 1, 1 })
  T.eq(other.hp, other.maxHp, "Follow Me draws the attacks")
  b = duel({ mon(ALAKAZAM, 60, { 270 }), mon(SNORLAX, 60, { TACKLE }) }, { mon(GOLEM, 60, { SPLASH }), mon(LAPRAS, 60, { SPLASH }) }, { double = true })
  has(H.turn(b, { 1, 1 }, { 1, 1 }), "ready to help Snorlax", "Helping Hand")
  b = duel({ mon(AERODACTYL, 60, { 502 }), mon(PIDGEOT, 60, { SPLASH }) }, { mon(SNORLAX, 60, { TACKLE }), mon(LAPRAS, 60, { SPLASH }) }, { double = true })
  local one, two = b.allies[1], b.allies[2]
  H.turn(b, { 1, 1 }, { 1, 1 })
  T.eq(b.lanes[one] .. b.lanes[two], "21", "Ally Switch: the two change places")
  T.eq((one.hp < one.maxHp) ~= (two.hp < two.maxHp), true, "and one of them is hit")
  b = duel({ mon(ALAKAZAM, 60, { 495 }), mon(SNORLAX, 60, { TACKLE }) }, { mon(AERODACTYL, 40, { SPLASH }), mon(PIDGEOT, 40, { SPLASH }) }, { double = true })
  local said = H.turn(b, { 1, 1 }, { 1, 1 }, { 3 })
  has(said, "took the kind offer!", "After You")
  T.check((said:find("Snorlax used Tackle", 1, true) or 1e9) < (said:find("Aerodactyl used", 1, true) or 0), "the partner is next")
  b = duel({ mon(AERODACTYL, 60, { 519 }), mon(SNORLAX, 60, { 520 }) }, { mon(LAPRAS, 60, { SPLASH }), mon(PIDGEOT, 60, { SPLASH }) }, { double = true })
  said = H.turn(b, { 1, 1 }, { 1, 1 })
  has(said, "waiting for Snorlax", "Fire Pledge waits for Grass Pledge")
  T.eq(b.sides[2].ndx_fire, 3, "and together they leave a sea of fire")
end
do -- love
  local b, said, _, foe = once(ATTRACT, TACKLE, { roll = low, set = function(b, hero, foe) hero.gender, foe.gender = "male", "female" end })
  has(said, "fell in love", "Attract")
  has(said, "immobilized by love", "and half of the time it can't move")
  T.eq(b.stages[foe].ndxLove ~= nil, true, "for as long as both stay")
  b, said = once(ATTRACT, TACKLE, { set = function(b, hero, foe) hero.gender, foe.gender = "male", "male" end })
  has(said, "failed", "not among the same")
end
do -- items change hands
  local b, said, hero, foe = once(271, SPLASH, { mine = { item = 220 }, theirs = { item = 234 } })
  T.eq(hero.item .. "/" .. foe.item, "234/220", "Trick")
  H.over(b)
  T.eq(hero.item, 220, "back after the battle")
  b, said, hero, foe = once(168, SPLASH, { theirs = { item = 234 } })
  T.eq((hero.item or 0) .. "/" .. (foe.item or 0), "234/0", "Thief")
  b, said, hero, foe = once(282, SPLASH, { theirs = { item = 234 } })
  has(said, "knocked off the foe’s Snorlax’s Leftovers", "Knock Off")
  T.eq(foe.item or 0, 0, "and it is gone")
  b, said, hero, foe = once(374, SPLASH, { mine = { item = 273 } })
  T.eq(foe.status, 4, "Fling with a Flame Orb burns")
  T.eq(hero.item or 0, 0, "and it is spent")
  has(select(2, once(374)), "failed", "with nothing to throw it fails")
  b, said, hero, foe = once(278, SPLASH, { set = function(b, hero) b.ndxHad[hero] = 158 end })
  T.eq(hero.item, 158, "Recycle")
  b, said, hero, foe = once(365, SPLASH, { theirs = { item = 158 }, set = function(_, hero) hero.hp = 20 end })
  T.eq(foe.item or 0, 0, "Pluck takes a Berry")
  has(said, "stole and ate its target’s Sitrus Berry", "and eats it")
  b, said, hero = once(363, SPLASH, { mine = { item = 149 } })
  T.eq(hero.item or 0, 0, "Natural Gift uses up its Berry")
end
do -- HP
  local b, said, hero = once(WISH, SPLASH, { set = function(_, hero) hero.hp = 20 end })
  T.eq(hero.hp, 20, "Wish: not yet")
  H.turn(b, 2, 1)
  T.eq(hero.hp, 20 + math.floor(hero.maxHp / 2), "but a turn later")
  b, said, hero = once(187)
  T.eq((b.stages[hero][2] or 0) .. "/" .. (hero.hp <= hero.maxHp - math.floor(hero.maxHp / 2) and 1 or 0), "6/1", "Belly Drum")
  local foe
  b, said, hero, foe = once(174, SPLASH, { me = GENGAR })
  T.eq(foe.hp, foe.maxHp - math.floor(foe.maxHp / 4), "a Ghost's Curse takes a quarter each turn")
  T.eq(hero.hp <= hero.maxHp - math.floor(hero.maxHp / 2), true, "for half of its own HP")
  b, said, hero = once(174, SPLASH)
  T.eq((b.stages[hero][2] or 0) .. "/" .. (b.stages[hero][3] or 0) .. "/" .. (b.stages[hero][4] or 0), "1/1/-1", "anyone else's is Attack and Defense for Speed")
  b, said, hero = once(174, PROTECT)
  T.eq(b.stages[hero][2], 1, "whatever the foe's Protect")
  b, said, hero, foe = once(171, SPLASH, { set = function(_, _, foe) foe.status, foe.sleepTurns = 2, 3 end })
  T.eq(foe.hp, foe.maxHp - math.floor(foe.maxHp / 4), "Nightmare")
  b, said, hero, foe = once(505, SPLASH, { set = function(_, hero, foe) hero.hp, foe.hp = 20, 20 end })
  T.eq(hero.hp .. "/" .. foe.hp, "20/" .. 20 + math.floor(foe.maxHp / 2), "Heal Pulse heals its target")
  b, said, hero = once(215, SPLASH, { set = function(b, hero) hero.status, b.p.party[2].status = 5, 1 end })
  T.eq(tostring(hero.status) .. tostring(b.p.party[2].status), "nilnil", "Heal Bell reaches the party")
  b, said, hero, foe = once(375, SPLASH, { set = function(_, hero) hero.status = 4 end })
  T.eq(tostring(hero.status) .. "/" .. tostring(foe.status), "nil/4", "Psycho Shift")
end
do -- stats
  local b, said, hero, foe = once(504)
  local s = b.stages[hero]
  T.eq(table.concat({ s[2], s[3], s[4], s[5], s[6] }, "/"), "2/-1/2/2/-1", "Shell Smash")
  b, said, hero, foe = once(379)
  T.eq(data:stat(hero, 2) > data:stat(hero, 3), false, "Power Trick turns Attack and Defense round")
  b, said, hero, foe = once(471)
  T.eq(data:stat(hero, 5), data:stat(foe, 5), "Power Split shares Sp. Atk")
  b, said, hero, foe = once(391, SPLASH, { set = function(b, _, foe) b.stages[foe][2] = 3 end })
  T.eq((b.stages[hero][2] or 0) .. "/" .. (b.stages[foe][2] or 0), "3/0", "Heart Swap")
  b, said, hero = once(367)
  local sum = 0
  for i = 2, 8 do sum = sum + (b.stages[hero][i] or 0) end
  T.eq(sum, 2, "Acupressure raises one stat by two")
  b, said, hero = once(74, SPLASH, { set = function(b) b.weather, b.weatherTurns = "sun", 5 end })
  T.eq(b.stages[hero][2] .. "/" .. b.stages[hero][5], "2/2", "Growth counts twice in the sun")
  b, said, hero = once(254)
  T.eq(b.stages[hero].ndxStock .. "/" .. b.stages[hero][3] .. "/" .. b.stages[hero][6], "1/1/1", "Stockpile")
  b, said, hero = once(472)
  T.eq(data:stat(hero, 3) > data:stat(hero, 6), true, "Wonder Room turns Defense and Sp. Def round")
  T.eq(b.ndxField.wonder, 4, "for five turns")
end
do -- types and Abilities
  local K = hub.on.K
  local b, said, hero, foe = once(487)
  T.eq(K.is(b, foe, 10) and not K.is(b, foe, 0), true, "Soak")
  b, said, hero, foe = once(513)
  T.eq(K.is(b, hero, 0), true, "Reflect Type")
  b, said, hero = once(160, SPLASH, { third = 53 })
  T.eq(K.types(b, hero)[1] ~= 13, true, "Conversion")
  b, said, hero = once(176, SPLASH, { me = SNORLAX, foe = ALAKAZAM, set = function(b, _, foe) b.stages[foe].last = data:move(94) end })
  T.eq(K.versus(b, hero, 0, 7), 0, "Normal does nothing to a Ghost")
  b, said, hero, foe = once(388)
  T.eq(Rules.ability(b, foe), 15, "Worry Seed")
  b, said, hero, foe = once(285, SPLASH, { mine = { ability = 28 }, theirs = { ability = 47 } })
  T.eq(Rules.ability(b, hero) .. "/" .. Rules.ability(b, foe), "47/28", "Skill Swap")
  b, said, hero, foe = once(380)
  T.eq(Rules.ability(b, foe), 0, "Gastro Acid")
  b, said, hero, foe = once(272, SPLASH, { theirs = { ability = 47 } })
  T.eq(Rules.ability(b, hero), 47, "Role Play")
end
do -- the field
  local b, said, hero, foe = once(356, 19, { foe = PIDGEOT, theirs = {} })
  T.eq(b.ndxField.gravity, 4, "Gravity")
  T.eq(b:canUse(foe, foe.moves[1]), false, "nobody flies under it")
  T.eq(Rules.multiplier(b, data:move(89), foe, hero) > 0, true, "and the ground reaches a bird")
  b, said, hero, foe = once(478, SPLASH, { theirs = { item = 234 }, set = function(_, _, foe) foe.hp = 50 end })
  T.eq(foe.hp, 50, "Magic Room: no Leftovers")
  b, said, hero, foe = once(373, SPLASH, { theirs = { item = 234 }, set = function(_, _, foe) foe.hp = 50 end })
  T.eq(foe.hp, 50, "Embargo: none either")
  b, said, hero, foe = once(300)
  T.eq(b.ndxField.mud, true, "Mud Sport")
  b, said, hero, foe = once(432, SPLASH, { set = function(b) b.sides[2].reflect, b.sides[2].spikes = 5, 2 end })
  T.eq(tostring(b.sides[2].reflect) .. tostring(b.sides[2].spikes), "nilnil", "Defog")
  b, said, hero, foe = once(381)
  T.eq(b.sides[1].ndxLucky, 4, "Lucky Chant")
end
do -- what it says about the other's choice
  local b, said, hero, foe = once(389, TACKLE)
  T.eq(foe.hp < foe.maxHp, true, "Sucker Punch hits one about to attack")
  has(select(2, once(389, SPLASH)), "failed", "and nobody else")
  b, said, hero, foe = once(382, 85)
  has(said, "Alakazam used Thunderbolt", "Me First")
  b, said, hero, foe = once(289, SWORDS_DANCE)
  has(said, "snatched", "Snatch")
  T.eq((b.stages[hero][2] or 0) .. "/" .. (b.stages[foe][2] or 0), "2/0", "the boost is whoever's snatched it")
  b, said, hero, foe = once(277, TOXIC)
  T.eq(tostring(hero.status), "nil", "Magic Coat sends it back")
  T.eq(foe.status, 6, "to whoever used it")
  b, said, hero, foe = once(286, SPLASH)
  T.eq(b:canUse(foe, foe.moves[1]), false, "Imprison: not what its user knows too")
  b, said, hero, foe = once(180, TACKLE, { me = SNORLAX, foe = ALAKAZAM })
  T.eq(foe.moves[1].pp, data:pp(foe.moves[1]) - 5, "Spite")
  b, said, hero, foe = once(264, TACKLE)
  has(said, "tightening its focus", "Focus Punch tells")
  has(said, "lost its focus", "and is lost to a hit")
  b, said, hero, foe = once(252)
  has(H.turn(b, 1, 1), "failed", "Fake Out only works at once")
end
do -- Pursuit
  local b = duel({ mon(ALAKAZAM, 60, { SPLASH }), mon(SNORLAX, 60, { TACKLE }) }, { mon(AERODACTYL, 60, { 228 }) })
  local hero = b.hero
  local said = H.swap(b, 2)
  T.eq(hero.hp < hero.maxHp, true, "Pursuit strikes whoever leaves")
  T.eq(b.hero.id .. "/" .. (b.hero.maxHp - b.hero.hp), SNORLAX .. "/0", "and not the one that comes")
  b = duel({ mon(ALAKAZAM, 60, { SPLASH }), mon(SNORLAX, 60, { TACKLE }) }, { mon(AERODACTYL, 60, { 228 }) })
  hero, b.hero.hp = b.hero, 1
  H.swap(b, 2)
  T.eq(hero.hp .. "/" .. b.hero.id, "0/" .. SNORLAX, "even when that is the end of it")
end
do -- attacks
  local b, said, hero, foe = once(12, SPLASH, { level = 100, roll = low })
  has(said, "one-hit KO", "Guillotine")
  T.eq(foe.hp, 0, "is the end")
  b, said, hero, foe = once(12, SPLASH, { level = 10, roll = low })
  has(said, "unaffected", "not of somebody stronger")
  b, said, hero, foe = once(515)
  T.eq(foe.maxHp - foe.hp, hero.maxHp, "Final Gambit: its HP is the damage")
  T.eq(hero.hp, 0, "and it faints")
  b, said, hero, foe = once(26, PROTECT, { me = AERODACTYL })
  T.eq(hero.hp < hero.maxHp, true, "Jump Kick crashes")
  b, said, hero, foe = once(138)
  has(said, "failed", "Dream Eater needs one asleep")
  b, said, hero, foe = once(210)
  T.eq(b.stages[hero].ndxCut.count, 1, "Fury Cutter grows")
  b, said, hero, foe = once(255)
  has(said, "failed", "Spit Up needs a Stockpile")
  b, said, hero, foe = once(6)
  has(said, "Coins were scattered", "Pay Day")
  b, said, hero, foe = once(248)
  H.turn(b, 2, 1)
  local full = foe.hp
  said = H.turn(b, 2, 1)
  has(said, "took the Future Sight attack", "Future Sight arrives two turns later")
  T.eq(foe.hp < full, true, "and hurts")
  b, said, hero, foe = once(387)
  has(said, "failed", "Last Resort comes last")
  b, said, hero, foe = once(481)
  T.eq(foe.hp < foe.maxHp, true, "Flame Burst")
  b, said, hero, foe = once(449, SPLASH, { mine = { item = 298 }, foe = GENGAR })
  T.eq(foe.hp < foe.maxHp, true, "Judgment is as its plate: a Fire one hits a Ghost")
  local function dealt(move, more) local _, _, _, foe = once(move, SPLASH, more) return foe.maxHp - foe.hp end
  T.eq(dealt(473, { foe = CHANSEY }) > dealt(94, { foe = CHANSEY }), true, "Psyshock goes against Defense")
  T.eq(dealt(498, { set = function(b, _, foe) b.stages[foe][3] = 6 end }), dealt(498), "Chip Away cares for no Defense stage")
  T.eq(dealt(479, { foe = PIDGEOT }) > 0, true, "Smack Down")
end
do -- held items at their moment
  local b, said, hero, foe = once(TACKLE, TACKLE, { mine = { item = 540 } })
  T.eq(foe.hp <= foe.maxHp - math.floor(foe.maxHp / 6), true, "Rocky Helmet")
end
do -- Splash, Teleport
  has(select(2, once(SPLASH)), "nothing happened", "Splash")
  has(select(2, once(TELEPORT)), "failed", "Teleport isn't for a trainer's battle")
end

-- ------- an engine that has learned one of them does it itself
do
  local C = dofile("mods/national_dex_gen3/src/gen5/cart_moves.lua")
  local text = {}
  for i, name in ipairs({ "battle/MoveEffects", "battle/Rules", "battle/Gear", "battle/Formation", "Battle" }) do
    local f = assert(io.open("src/core/game5/" .. name .. ".lua", "rb"))
    text[i] = f:read("*a")
    f:close()
  end
  local source = C.clean(table.concat(text, "\n"))
  local read = love.filesystem.read
  love.filesystem.read = function(path)
    local f = io.open(path, "rb")
    local all = f and f:read("*a")
    if f then f:close() end
    return all
  end
  T.check(C.source(require) == source, "the engine's own code is found in a game")
  love.filesystem.read = read
  local ours, count = {}, 0
  for id = 1, 559 do if hub.on.entries[id] then ours[id], count = hub.on.entries[id], count + 1 end end
  local function effectOf(id) return data:move(id).effect end
  local out, left = C.gaps(ours, effectOf, source)
  local gone = {}
  for id in pairs(ours) do if not out[id] then gone[#gone + 1] = data:move(id).name end end
  T.eq(table.concat(gone, ", "), "", "today's engine does none of them")
  out, left = C.gaps(ours, effectOf, source .. "\nelseif e==" .. effectOf(MEMENTO) .. " then")
  T.eq(tostring(out[MEMENTO]) .. "/" .. left, "nil/1", "one that has Memento keeps its own")
  T.check(count > 150, "of " .. count)
end
T.finish("national_dex_gen3 " .. GAME .. " cartridge moves")
