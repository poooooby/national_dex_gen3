-- Standalone: luajit mods/national_dex_gen3/tests/gen5_rules_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The fine print on Black and White, in real battles: what passes a Substitute, what each kind of ground makes of
-- Nature Power, Secret Power and Camouflage, whose ability may go to whom, and what works when its holder is knocked out.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
H.boot(arg and arg[1] or "black")
local game = H.session(true)
local Rules = require("src.core.game5.battle.Rules")
local hub = Rules.__ndxMoves
T.check(hub and hub.on and hub.on.abilities, "the layer runs")
local R, K = hub.on.abilities.R, hub.on.K
local data = game.battle.data
local TACKLE, SPLASH, SNORLAX, LAPRAS, RATICATE = 33, 150, 143, 131, 20
local PLAIN = 17 -- Immunity

local function n(key) return key and assert(R.number[key], key) or PLAIN end
-- opts: mine, theirs (species), key, other (abilities), second (another move), back (the foe's move), before(b), roll
local function use(move, opts)
  opts = opts or {}
  local b = H.duel(game, { { opts.mine or SNORLAX, 50, { move, opts.second or SPLASH }, ability = n(opts.key), item = 0 }, { RATICATE, 50, { TACKLE } } },
    { { opts.theirs or LAPRAS, 50, { opts.back or SPLASH, SPLASH }, ability = n(opts.other), item = 0 }, { RATICATE, 50, { TACKLE } } }, opts)
  if opts.before then opts.before(b) end
  local text, fine = H.turn(b, 1, 1)
  T.check(fine, "the turn ends: " .. move .. " " .. text)
  return b, text
end
local function doll(b) b.stages[b.foe].substitute = 999 end
local function fails(text) return text:find("failed", 1, true) ~= nil or text:find("affect", 1, true) ~= nil end
-- every roll comes up, or none
local function low(a) return a end
local function high(_, b) return b end

-- ------- Substitute
do
  local b, text = use(285, { key = "STURDY", other = "INNER_FOCUS", before = doll })
  T.eq(K.key(b, b.hero) .. "/" .. K.key(b, b.foe), "INNER_FOCUS/STURDY", "Skill Swap goes through: " .. text)
  for id, name in pairs({ [384] = "Power Swap", [391] = "Heart Swap" }) do
    b = use(id, { before = function(b) doll(b) b.stages[b.foe][2] = 3 end })
    T.eq(b.stages[b.hero][2], 3, name .. " goes through")
  end
  b = use(357, { before = doll })
  T.eq(b.stages[b.foe].ndxMiracle, true, "Miracle Eye goes through")
  b = use(213, { before = function(b) doll(b) b.hero.gender, b.foe.gender = "male", "female" end })
  T.eq(b.stages[b.foe].ndxLove, b.hero, "Attract goes through")
  b = use(432, { before = function(b) doll(b) Rules.side(b, b.foe).reflect = 5 end })
  T.eq(tostring(Rules.side(b, b.foe).reflect) .. "/" .. tostring(b.stages[b.foe][8]), "nil/nil", "Defog clears the side, the evasion stays")
  b = use(683, { before = doll })
  T.check(b.stages[b.foe].ndxSpeed ~= nil, "Speed Swap goes through")
  for id, name in pairs({ [170] = "Mind Reader", [199] = "Lock-On" }) do
    b = use(id, { before = doll })
    T.eq(b.stages[b.hero].ndxSure, nil, name .. " is stopped")
  end
  for id, name in pairs({ [567] = "Trick-or-Treat", [571] = "Forest's Curse" }) do
    b = use(id, { before = doll })
    T.eq(b.stages[b.foe].ndxType3, nil, name .. " is stopped")
    b = use(id)
    T.check(b.stages[b.foe].ndxType3 ~= nil, name .. " works without one")
  end
end

-- ------- the ground
do
  local called = { [0] = 412, 414, 414, 414, 161, 412, 56, 524, 414, 426, 408, 56, 56, 58, 161, 414 }
  local wrong
  for ground = 0, 15 do
    local b = use(SPLASH)
    b.place = { terrain = ground }
    if K.place(b).move ~= called[ground] then wrong = ground end
    local text = H.turn(b, 1, 1)
  end
  T.eq(wrong, nil, "Nature Power by the ground")
  local function on(ground, move, roll) return use(move, { roll = roll, before = function(b) b.place = { terrain = ground } end }) end
  local b, text = on(10, 267)
  T.check(text:find("Power Gem", 1, true), "in a cave Nature Power is Power Gem: " .. text)
  b = on(7, 293)
  T.eq(K.types(b, b.hero)[1], 14, "Camouflage on snow: Ice")
  b = on(9, 290, low)
  T.eq(b.stages[b.foe][4], -1, "Secret Power on a marsh: Speed")
  b = on(1, 290, low)
  T.eq(b.stages[b.foe][7], -1, "on bare ground: accuracy")
end

-- ------- odds
do
  local function share(move, key, chance)
    local b = use(move, { key = key, roll = function(a, z) return z == 100 and chance or a == 1 and z == 3 and 1 or math.floor((a + z) / 2) end })
    return b
  end
  T.eq(share(161, nil, 30).foe.status, nil, "Tri Attack: not at 30 of 100")
  T.check(share(161, "SERENE_GRACE", 30).foe.status ~= nil, "with Serene Grace it is")
  local b = share(246, nil, 15)
  T.eq(b.stages[b.hero][2], nil, "AncientPower: not at 15 of 100")
  b = share(246, "SERENE_GRACE", 15)
  T.eq(b.stages[b.hero][2], 1, "with Serene Grace it is")
  b = use(448)
  T.check(b.stages[b.foe].confused, "Chatter confuses, whoever uses it")
  T.eq(hub.on.abilities.added[20], nil, "Sheer Force: not Bind")
  T.eq(hub.on.abilities.added[479], nil, "nor Smack Down")
  T.check(hub.on.abilities.added[290] and hub.on.abilities.added[252], "but Secret Power and Fake Out")
  local function lost(move, key) local b = use(move, { key = key }) return b.foe.maxHp - b.foe.hp end
  T.check(lost(26, "RECKLESS") > lost(26) * 1.1, "Reckless: Jump Kick")
end

-- ------- who never misses, and who doesn't look
do
  for _, id in ipairs({ 574, 593, 684, 793, 869, 870, 911 }) do
    T.check(data:move(id).accuracy == 0 or data:move(id).accuracy > 100, data:move(id).name .. " never misses")
  end
  do
    local b = use(SPLASH)
    b.stages[b.foe][8] = 6
    H.roll = function(_, z) return z end
    T.eq(Rules.accurate(b, b.hero, b.foe, data:move(846)), false, "Bleakwind Storm can miss")
    b.weather, b.weatherTurns = "rain", 5
    T.eq(Rules.accurate(b, b.hero, b.foe, data:move(846)), true, "but not in the rain")
  end
  local function sure(opts, source, target)
    local b = use(SPLASH, opts)
    b.stages[b.hero][7], b.stages[b.foe][8] = source, target
    H.roll = function(_, z) return z == 100 and 60 or z end
    local hits = Rules.accurate(b, b.hero, b.foe, data:move(TACKLE))
    return hits, b
  end
  T.eq(sure({}, 0, 6), false, "evasion counts")
  T.eq(sure({ key = "UNAWARE" }, 0, 6), true, "but not for Unaware")
  T.eq(sure({}, -6, 0), false, "accuracy counts")
  local hits, b = sure({ other = "UNAWARE" }, -6, 0)
  T.eq(hits, true, "but not against Unaware")
  T.eq(b.stages[b.hero][7], -6, "the stages stay")
end

-- ------- abilities that go over
do
  local function after(move, mine, theirs, whose)
    local b = use(move, { key = mine, other = theirs })
    return K.key(b, whose == "theirs" and b.foe or b.hero)
  end
  T.eq(after(285, "STURDY", "FORECAST"), "FORECAST", "Skill Swap takes Forecast")
  T.eq(after(285, "STURDY", "WONDER_GUARD"), "STURDY", "not Wonder Guard")
  T.eq(after(285, "STURDY", "ZEN_MODE"), "STURDY", "nor Zen Mode")
  T.eq(after(272, "STURDY", "WONDER_GUARD"), "STURDY", "Role Play: not Wonder Guard")
  T.eq(after(272, "STURDY", "PRESSURE"), "PRESSURE", "but Pressure")
  T.eq(after(494, "WONDER_GUARD", "STURDY", "theirs"), "STURDY", "Entrainment: not Wonder Guard")
  T.eq(after(494, "PRESSURE", "WONDER_GUARD", "theirs"), "PRESSURE", "but on it")
  T.eq(after(388, "STURDY", "TRUANT", "theirs"), "TRUANT", "Worry Seed: not on Truant")
  T.eq(after(388, "STURDY", "WONDER_GUARD", "theirs"), "INSOMNIA", "but on Wonder Guard")
  T.eq(after(380, "STURDY", "MULTITYPE", "theirs"), "MULTITYPE", "Gastro Acid: not on Multitype")
  T.eq(after(SPLASH, "TRACE", "WONDER_GUARD"), "WONDER_GUARD", "Trace copies Wonder Guard")
  T.eq(after(SPLASH, "TRACE", "MUMMY"), "MUMMY", "and Mummy")
  T.eq(after(SPLASH, "TRACE", "ILLUSION"), "TRACE", "not Illusion")
  T.eq(after(TACKLE, "WONDER_GUARD", "MUMMY"), "MUMMY", "Mummy replaces Wonder Guard")
  T.eq(after(TACKLE, "FORECAST", "MUMMY"), "MUMMY", "and Forecast")
  T.eq(after(TACKLE, "MULTITYPE", "MUMMY"), "MULTITYPE", "not Multitype")
  T.check(R.SOLID.PRISM_ARMOR and not R.SOLID.MULTISCALE and not R.SOLID.DISGUISE, "Mold Breaker: Multiscale and Disguise, not Prism Armor")
end

-- ------- knocked out by the hit
do
  local function last(key)
    return use(TACKLE, { other = key, roll = low, before = function(b) b.foe.hp = 1 end })
  end
  T.eq(last("STATIC").hero.status, 1, "Static still paralyzes")
  T.eq(last("FLAME_BODY").hero.status, 4, "Flame Body still burns")
  local b = last("CURSED_BODY")
  T.eq(b.stages[b.hero].disabled, TACKLE, "Cursed Body still disables")
end

-- ------- Telekinesis
do
  local b = use(477, { theirs = 50 })
  T.eq(b.stages[b.foe].ndxFloat, nil, "Telekinesis can't lift Diglett")
  b = use(477)
  T.check(b.stages[b.foe].ndxFloat, "but Lapras")
end

-- ------- coming out
do
  local function greets(key, moves, before)
    local b = H.duel(game, { { SNORLAX, 50, { SPLASH }, ability = n(key), item = 0 } }, { { LAPRAS, 50, moves, ability = PLAIN, item = 0 } })
    return table.concat(b.said, " | "), b
  end
  T.check(greets("ANTICIPATION", { 329 }):find("shuddered", 1, true), "Anticipation shudders at Sheer Cold")
  T.check(not greets("ANTICIPATION", { 57 }):find("shuddered", 1, true), "not at Surf")
  T.check(greets("FOREWARN", { 56, 329 }):find("Sheer Cold", 1, true), "Forewarn: a one-hit KO move counts 150")
  T.check(greets("FOREWARN", { 53, 68 }):find("Counter", 1, true), "Counter 120")
end

-- ------- the newer moves by the rules of the latest games
local Records = require("src.world.game5.Records")
local function slotOf(id) return assert(Records.number(game, "species", id), id) end
local function give(mon, id) mon.item = assert(Records.number(game, "item", id), id) end
local GASTLY, SANDSLASH, UMBREON, BULBASAUR, PIDGEOT = 92, 28, 197, 1, 18
local PROTECT, THUNDERBOLT, NORMAL_DOLL = 182, 85, 999
local function lost(mon) return mon.maxHp - mon.hp end
local function has(text, words) return text:find(words, 1, true) ~= nil end
local function named(id) return data:move(id).name end
local function plenty(...) for _, mon in ipairs({ ... }) do mon.maxHp, mon.hp = 999, 999 end end
-- rolls that also note what was asked for
local function noting(roll)
  local asked = {}
  return function(a, b) asked[#asked + 1] = b asked[b] = true return roll(a, b) end, asked
end
local function mid(a, b) return math.floor((a + b) / 2) end

do -- snow
  local b, text = use(883, { theirs = RATICATE, second = 258 })
  T.check(has(text, "started to snow"), "Snowscape: it snows (" .. text .. ")")
  T.eq(lost(b.hero) + lost(b.foe), 0, "which hurts nobody")
  text = H.turn(b, 2, 1)
  T.check(not has(text, "failed") and lost(b.hero) > 0 and not b.ndxField.snow, "Hail goes over it: " .. text)
  text = H.turn(b, 1, 1)
  T.check(has(text, "started to snow") and b.ndxField.snow, "and snow over hail")
  b, text = use(881, { theirs = PIDGEOT })
  T.check(has(text, "started to snow") and b.hero.id == RATICATE, "Chilly Reception: snow, and out")
  T.eq(lost(b.foe), 0, "nobody is hurt")
  b = use(883, { theirs = RATICATE, other = "ICE_BODY", before = function(b) b.foe.hp = 1 end })
  T.check(b.foe.hp > 1, "Ice Body heals in the snow")
  local function hurt(sky, move)
    local c = H.duel(game, { { SNORLAX, 50, { sky, move }, ability = PLAIN, item = 0 } }, { { LAPRAS, 50, { SPLASH }, ability = PLAIN, item = 0 } })
    plenty(c.foe)
    H.turn(c, 1, 1)
    H.turn(c, 2, 1)
    return lost(c.foe)
  end
  local plain = hurt(258, 834)
  T.check(math.abs(hurt(883, 834) * 1.5 - plain) <= 3, "the Defense of Ice types is half as high again")
  T.eq(hurt(883, THUNDERBOLT), hurt(258, THUNDERBOLT), "not their Sp. Def")
  b = use(883, { theirs = RATICATE })
  for _ = 1, 4 do H.turn(b, 2, 1) end
  T.check(not b.weather and not b.ndxField.snow, "it stops after five turns")
  b = use(883, { theirs = RATICATE, before = function(b) give(b.hero, "ICY_ROCK") end })
  T.eq(b.weatherTurns, 7, "eight with an Icy Rock")
  b = H.duel(game, { { SNORLAX, 50, { SPLASH }, ability = PLAIN, item = 0 }, { RATICATE, 50, { SPLASH }, ability = n("SNOW_WARNING"), item = 0 } },
    { { LAPRAS, 50, { SPLASH, 883 }, ability = PLAIN, item = 0 } })
  H.turn(b, 1, 2)
  T.check(b.ndxField.snow, "it snows")
  H.swap(b, 2)
  T.check(b.hero.id == RATICATE and b.weather == "hail" and not b.ndxField.snow, "Snow Warning still brings hail")
end

do -- what a move costs, and how often it is critical
  local b = use(834, { theirs = SNORLAX })
  T.check(lost(b.hero) > 0 and math.abs(lost(b.hero) - lost(b.foe) / 3) <= 1, "Wave Crash: a third of the damage comes back")
  T.check(lost(use(834, { theirs = SNORLAX, key = "RECKLESS" }).foe) > lost(use(834, { theirs = SNORLAX }).foe) * 1.1, "and Reckless likes that")
  T.check(lost(use(853, { theirs = SNORLAX, key = "RECKLESS" }).foe) > lost(use(853, { theirs = SNORLAX }).foe) * 1.1, "Axe Kick too")
  local function dodges(b) b.stages[b.foe][8] = 6 end
  b = use(835, { roll = high, before = dodges })
  T.eq(lost(b.hero), 0, "Chloroblast: a miss costs nothing")
  b = use(835, { back = PROTECT })
  T.eq(lost(b.hero), 0, "nor does Protect")
  b = use(835, { roll = low })
  T.eq(lost(b.hero), math.ceil(b.hero.maxHp / 2), "a hit does")
  b = use(720, { other = "DAMP" })
  T.eq(lost(b.hero) + lost(b.foe), 0, "Mind Blown: not with Damp around, and then it costs nothing")
  b = use(720, { roll = high, before = dodges })
  T.check(lost(b.hero) > 0, "but a miss costs half the HP")
  for _, id in ipairs({ 895, 840, 843, 904 }) do
    local roll, asked = noting(mid)
    use(id, { roll = roll })
    T.check(asked[8], named(id) .. " is critical more often")
  end
  local roll, asked = noting(mid)
  use(834, { roll = roll })
  T.eq(asked[8], nil, "Wave Crash isn't")
end

do -- a Substitute
  local b, text = use(586, { theirs = UMBREON, before = doll })
  T.check(lost(b.foe) > 0 and b.stages[b.foe].substitute == NORMAL_DOLL, "Boomburst goes through a Substitute")
  b = use(574, { before = doll })
  T.check(lost(b.foe) > 0, "so does Disarming Voice")
  b = use(568, { before = doll })
  T.eq(b.stages[b.foe][2], -1, "Noble Roar too")
  b = use(590, { before = doll })
  T.eq(b.stages[b.foe][5], -1, "and Confide")
  b = use(575, { before = doll })
  T.check(b.hero.id == RATICATE and b.stages[b.foe][2] == -1, "Parting Shot lowers, and its user leaves")
  b = use(593, { before = doll })
  T.check(lost(b.foe) > 0, "Hyperspace Hole")
  b = use(712, { before = function(b) doll(b) b.stages[b.foe][2] = 2 end })
  T.check(lost(b.foe) > 0 and b.stages[b.hero][2] == 2, "Spectral Thief")
  b, text = use(600, { before = doll })
  T.check(has(text, "covered in powder"), "Powder")
  b = use(TACKLE, { before = doll })
  T.check(lost(b.foe) == 0 and b.stages[b.foe].substitute < NORMAL_DOLL, "Tackle doesn't")
  b = use(405, { before = doll })
  T.eq(lost(b.foe), 0, "nor Bug Buzz, the cartridge's own")
  b = use(576, { before = function(b) doll(b) b.stages[b.foe][2] = 2 end })
  T.eq(b.stages[b.foe][2], 2, "Topsy-Turvy is stopped by it")
end

do -- two against two
  local function one(id, move) return { id, 60, { move }, ability = PLAIN, item = 0 } end
  local b = H.duel(game, { one(SNORLAX, 586), one(RATICATE, SPLASH) }, { one(LAPRAS, SPLASH), one(UMBREON, SPLASH) }, { double = true })
  for _, mon in ipairs(b.enemies) do b.stages[mon].substitute = 50 end
  H.turn(b, { 1, 1 }, { 1, 1 })
  for _, mon in ipairs(b.enemies) do T.check(lost(mon) > 0 and b.stages[mon].substitute == 50, "Boomburst goes through the Substitutes of both") end
end

do -- what comes on top, and what is in its way
  for _, id in ipairs({ 592, 876, 902 }) do
    local b = use(id, { theirs = SNORLAX, before = function(b) b.foe.status = 3 end })
    T.check(b.foe.status ~= 3 and lost(b.foe) > 0, named(id) .. " thaws its target")
  end
  for _, id in ipairs({ 592, 780 }) do
    local b, text = use(id, { before = function(b) b.hero.status = 3 end, roll = function(_, z) return z == 100 and 60 or z end })
    T.check(b.hero.status == nil and lost(b.foe) > 0, named(id) .. " thaws whoever uses it: " .. text)
  end
  local b = use(682, { before = function(b) b.hero.status = 3 end })
  T.eq(b.hero.status, 3, "Burn Up not one that isn't a Fire type")
  b = use(57, { before = function(b) b.foe.status = 3 end })
  T.eq(b.foe.status, 3, "nor does Surf thaw anybody")
  b = use(788, { before = function(b) b.ndxField.gravity = 5 end })
  T.check(lost(b.foe) > lost(use(788).foe) * 1.4, "Grav Apple is stronger under Gravity")
  b = use(694, { before = function(b) b.weather, b.weatherTurns = "hail", 5 give(b.hero, "LIGHT_CLAY") end })
  T.eq(Rules.side(b, b.hero).ndxVeil, 7, "Aurora Veil: eight turns with a Light Clay")
  b = use(694, { before = function(b) b.weather, b.weatherTurns = "hail", 5 end })
  T.eq(Rules.side(b, b.hero).ndxVeil, 4, "five without")
  b = H.duel(game, { { SNORLAX, 50, { 614 }, ability = PLAIN, item = 0 } }, { { PIDGEOT, 50, { 19, SPLASH }, ability = PLAIN, item = 0 } })
  plenty(b.foe)
  local text = H.turn(b, 1, 1)
  T.check(lost(b.foe) > 0 and not b.stages[b.foe].charge, "Thousand Arrows reaches one high up with Fly, and it falls: " .. text)
  local function flat(id, small)
    local b = use(id, { roll = high, before = function(b)
      plenty(b.foe)
      b.stages[b.foe].ndxSmall, b.stages[b.foe][8] = small, small and 6 or nil
    end })
    return lost(b.foe)
  end
  T.eq(lost(use(560, { roll = high, before = function(b) b.stages[b.foe][8] = 6 end }).foe), 0, "Flying Press can miss")
  T.check(flat(560, true) > 1.8 * lost(use(560, { before = function(b) plenty(b.foe) end }).foe), "but not one that used Minimize, and twice as hard")
end

do -- whom a move can't hit it doesn't touch
  local b = use(753, { theirs = GASTLY })
  T.eq(b.stages[b.foe].ndxOcto, nil, "Octolock doesn't hold a Ghost")
  b = use(753)
  T.check(b.stages[b.foe].ndxOcto, "but Lapras")
  local function screens(id, theirs)
    local b = use(id, { theirs = theirs, before = function(b) Rules.side(b, b.foe).reflect = 5 end })
    return Rules.side(b, b.foe).reflect ~= nil
  end
  T.check(screens(706, UMBREON) and screens(873, GASTLY), "Psychic Fangs and Raging Bull leave the screens of whom they can't hit")
  T.check(not screens(706), "not those of Lapras")
end

do -- abilities
  local function proud(key)
    local b = use(TACKLE, { key = key, roll = low, before = function(b) b.foe.hp, b.stages[b.hero][4], b.stages[b.hero][6] = 1, 5, 4 end })
    return b.stages[b.hero][2]
  end
  T.eq(proud("BEAST_BOOST"), 1, "Beast Boost: the best stat, whatever was done to the others")
  T.eq(proud("EELEVATE"), 1, "and Eelevate")
  local function winds(tailwind)
    local b = H.duel(game, { { SNORLAX, 50, { SPLASH }, ability = PLAIN, item = 0 }, { RATICATE, 50, { SPLASH }, ability = n("WIND_RIDER"), item = 0 } },
      { { LAPRAS, 50, { SPLASH }, ability = PLAIN, item = 0 } })
    Rules.side(b, b.hero).tailwind = tailwind
    H.swap(b, 2)
    return b.hero.id == RATICATE and (b.stages[b.hero][2] or 0)
  end
  T.eq(winds(3), 1, "Wind Rider: Attack as it comes into a Tailwind")
  T.eq(winds(nil), 0, "not without one")
  for _, id in ipairs({ 525, 509 }) do
    T.eq(use(id, { theirs = SNORLAX, other = "GUARD_DOG", roll = low }).foe.id, SNORLAX, "Guard Dog can't be thrown out by " .. named(id))
    T.eq(use(id, { theirs = SNORLAX, roll = low }).foe.id, RATICATE, "others can")
  end
  local b = use(TACKLE, { key = "AROMA_VEIL", other = "CURSED_BODY", roll = low })
  T.eq(b.stages[b.hero].disabled, nil, "Aroma Veil stops Cursed Body")
  T.eq(R.priority("TRIAGE", 863, "NORMAL", true), 3, "Triage hastens Revival Blessing")
  b = use(505, { key = "MEGA_LAUNCHER", before = function(b) b.foe.hp = 1 end })
  T.eq(b.foe.hp, 1 + math.floor(b.foe.maxHp * 3 / 4), "Mega Launcher: Heal Pulse heals three quarters")
  b = use(668, { other = "LIQUID_OOZE" })
  T.check(lost(b.hero) > 0 and b.stages[b.foe][2] == -1, "Strength Sap: Liquid Ooze hurts whoever drinks it")
  b = use(668, { other = "LIQUID_OOZE", key = "MAGIC_GUARD" })
  T.eq(lost(b.hero), 0, "but not with Magic Guard")
  local function past(key, move, side)
    local b = use(move, { key = key, roll = low, before = function(b) Rules.side(b, b.foe)[side] = 5 end })
    return b
  end
  b = use(85, { key = "INFILTRATOR", roll = low, before = doll })
  T.check(b.foe.status == 1 and b.stages[b.foe].substitute == NORMAL_DOLL, "what an Infiltrator's attack brings goes past a Substitute too")
  b = use(85, { roll = low, before = doll })
  T.eq(b.foe.status, nil, "not what others' do")
  T.eq(past(nil, 86, "safeguard").foe.status, nil, "Safeguard stops Thunder Wave")
  T.eq(past("INFILTRATOR", 86, "safeguard").foe.status, 1, "not that of an Infiltrator")
  T.eq(past("INFILTRATOR", 34, "safeguard").foe.status, 1, "nor what its attacks bring")
  b = past("INFILTRATOR", 45, "mist")
  T.eq(b.stages[b.foe][2], -1, "nor does Mist")
  T.check(Rules.side(b, b.foe).mist, "which stays where it is")
  b = past(nil, 45, "mist")
  T.eq(b.stages[b.foe][2] or 0, 0, "for others it does")
end

do -- what Sheer Force takes
  local mark = { [864] = "ndxSalt", [675] = "ndxMute", [662] = "trapper", [677] = "trapper", [903] = "ndxSyrup" }
  for id, key in pairs(mark) do
    local function left(opts) local b = use(id, opts) return b.stages[b.foe][key] end
    T.check(left(), named(id) .. " does more than harm")
    T.eq(left({ other = "SHIELD_DUST" }), nil, "not with Shield Dust")
    T.eq(left({ before = function(b) give(b.foe, "COVERT_CLOAK") end }), nil, "nor a Covert Cloak")
    T.eq(left({ key = "SHEER_FORCE" }), nil, "nor by Sheer Force")
  end
  for id, stat in pairs({ [871] = 5, [832] = 5, [840] = 4 }) do
    local b = use(id, { theirs = SNORLAX, roll = low })
    T.eq(b.stages[b.hero][stat], 1, named(id) .. " raises a stat")
    b = use(id, { theirs = SNORLAX, key = "SHEER_FORCE", roll = low })
    T.eq(b.stages[b.hero][stat] or 0, 0, "not with Sheer Force")
  end
  for id, key in pairs({ [845] = "spikes", [830] = "rocks" }) do
    local b = use(id, { roll = low })
    T.eq(Rules.side(b, b.foe)[key], 1, named(id) .. " leaves something behind")
    b = use(id, { key = "SHEER_FORCE", roll = low })
    T.eq(Rules.side(b, b.foe)[key], nil, "not with Sheer Force")
  end
  local b
  for key, left in pairs({ STURDY = "nil/nil/5", SHEER_FORCE = "2/true/nil" }) do
    b = use(866, { key = key, other = "STURDY", before = function(b) Rules.side(b, b.hero).spikes, Rules.side(b, b.hero).ndxWeb = 2, true end })
    local side = Rules.side(b, b.hero)
    T.eq(tostring(side.spikes) .. "/" .. tostring(side.ndxWeb) .. "/" .. tostring(b.foe.status), left, "Mortal Spin clears and poisons, with " .. key)
  end
  b = use(903, { theirs = SNORLAX, roll = low })
  T.eq(b.stages[b.foe][4], -1, "Syrup Bomb lowers Speed at the end of the turn, not at once")
end

do -- asleep without sleeping
  local function hex(other) return lost(use(506, { other = other, before = function(b) plenty(b.foe) end }).foe) end
  T.check(hex("COMATOSE") > hex("STURDY") * 1.8, "Hex is doubled by Comatose")
  for _, id in ipairs({ 214, 173 }) do
    local b = use(id, { key = "COMATOSE", second = TACKLE })
    T.check(lost(b.foe) > 0 and b.hero.status == nil, named(id) .. " works for it")
  end
  local b = use(138, { other = "COMATOSE" })
  T.check(lost(b.foe) > 0 and b.foe.status == nil, "and Dream Eater on it")
end

do -- Stomping Tantrum
  local function tantrum(first, back, theirs)
    local b = H.duel(game, { { PIDGEOT, 60, { first, 707 }, ability = PLAIN, item = 0 } }, { { theirs or LAPRAS, 50, { back or SPLASH, SPLASH }, ability = PLAIN, item = 0 } })
    plenty(b.foe)
    H.turn(b, 1, 1)
    local before = b.foe.hp
    H.turn(b, 2, 2)
    return before - b.foe.hp
  end
  local plain = tantrum(SPLASH)
  T.eq(tantrum(TACKLE, PROTECT), plain, "Stomping Tantrum: a Protect isn't its user's failure")
  T.eq(tantrum(86, PROTECT), plain, "nor for a status move")
  plain = tantrum(SPLASH, nil, SANDSLASH)
  T.check(tantrum(86, nil, SANDSLASH) > plain * 1.8, "a Thunder Wave without effect is")
  plain = tantrum(SPLASH, nil, UMBREON)
  T.check(tantrum(94, nil, UMBREON) > plain * 1.8, "so is a Psychic")
end

do -- the moves of one Pokemon
  local function shurikens(species)
    local b, text = use(594, { theirs = SNORLAX, roll = low, before = function(b)
      b.hero.id = species
      plenty(b.foe)
    end })
    return text, lost(b.foe), b.ndxHits[b.foe]
  end
  local text, three, times = shurikens(slotOf("GRENINJA_ASH"))
  T.eq(times, 3, "Water Shuriken of Ash-Greninja: three times (" .. text .. ")")
  local _, two, twice = shurikens(slotOf("GRENINJA"))
  T.check(twice == 2 and three > two * 1.8, "with 20 power")
  local b
  b, text = use(783)
  T.check(has(text, "use the move!") and lost(b.foe) == 0, "Aura Wheel: not by Snorlax (" .. text .. ")")
  for _, id in ipairs({ "MORPEKO", "MORPEKO_HANGRY" }) do
    b = use(783, { theirs = GASTLY, before = function(b) b.hero.id = slotOf(id) plenty(b.foe) end })
    T.check(lost(b.foe) > 0, "but by " .. id)
    local a = { b = b, source = b.hero, target = b.foe, move = { kind = 12 } }
    hub.on.entries[783].before(a)
    T.eq(a.move.kind, id == "MORPEKO" and 12 or 16, "which a type hint can ask for its type")
  end
end

do -- the ground a move of the cartridge meets
  local function on(kind, id, opts)
    opts = opts or {}
    opts.before = function(b) b.ndxField.terrain = { kind = kind, turns = 5 } end
    opts.roll = opts.roll or low
    return use(id, opts)
  end
  for kind, name in pairs({ ELECTRIC = "Thunderbolt", GRASSY = "Energy Ball", MISTY = "Moonblast", PSYCHIC = "Psychic" }) do
    local b, text = on(kind, 267)
    T.check(lost(b.foe) > 0 and has(text, name), "Nature Power on " .. kind .. ": " .. text)
  end
  T.eq(on("ELECTRIC", 290).foe.status, 1, "Secret Power on electricity paralyzes")
  T.eq(on("GRASSY", 290).foe.status, 2, "on grass it puts to sleep")
  local b = on("MISTY", 290)
  T.eq(b.stages[b.foe][5], -1, "in mist it lowers Sp. Atk")
  b = on("PSYCHIC", 290)
  T.eq(b.stages[b.foe][4], -1, "on the weird ground Speed")
  for kind, number in pairs({ ELECTRIC = 12, GRASSY = 11, PSYCHIC = 13, MISTY = hub.on.abilities.types.FAIRY }) do
    b = on(kind, 293)
    T.eq(K.types(b, b.hero)[1], number, "Camouflage on " .. kind)
  end
  b = use(432, { before = function(b)
    b.ndxField.terrain = { kind = "GRASSY", turns = 5 }
    Rules.side(b, b.hero).ndxWeb, Rules.side(b, b.foe).ndxWeb = true, true
    Rules.side(b, b.hero).spikes = 2
  end })
  T.eq(b.ndxField.terrain, nil, "Defog blows a terrain away")
  T.eq(Rules.side(b, b.hero).ndxWeb, nil, "and the web on its own side")
  T.eq(Rules.side(b, b.hero).spikes, 2, "not the cartridge's own hazards there")
  T.eq(b.stages[b.foe][8], -1, "and still does what it did")
end

T.finish("national_dex_gen3 black fine print")
