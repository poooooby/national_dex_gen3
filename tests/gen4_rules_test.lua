-- Standalone: luajit mods/national_dex_gen3/tests/gen4_rules_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The fine print on HeartGold / SoulSilver, in real battles: what never misses, who can be reached in the air,
-- whose ability may go to whom, and what works when its holder is knocked out.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart = game.cart
local hub = require("src.core.game4.battle.Abilities").__ndxAbilities
T.check(hub and hub.on, "the layer runs")
local R = hub.on.R
local moves = game.mods.content.moves
local TACKLE, SPLASH, SNORLAX, LAPRAS, PIDGEOT, RATICATE = 33, 150, 143, 131, 18, 20

local function use(move, opts)
  opts = opts or {}
  local b = H.duel(cart, { { opts.mine or SNORLAX, 50, { move, opts.second or SPLASH } }, { RATICATE, 50, { TACKLE } } },
    { { opts.theirs or LAPRAS, 50, { opts.back or SPLASH, SPLASH } }, { RATICATE, 50, { TACKLE } } }, opts)
  b.ally.ability, b.foe.ability = R.number[opts.key or "STURDY"], R.number[opts.other or "STURDY"]
  if opts.before then opts.before(b) end
  return b, H.turn(b, 1, 1)
end
local function high(n) return n end
local function low() return 1 end

-- ------- who never misses
do
  for id, name in pairs({ CLEAR_SMOG = "Clear Smog", DISARMING_VOICE = "Disarming Voice", SMART_STRIKE = "Smart Strike",
      FLOWER_TRICK = "Flower Trick", TACHYON_CUTTER = "Tachyon Cutter", KOWTOW_CLEAVE = "Kowtow Cleave" }) do
    T.eq(require("src.core.game4.battle.Data").move(cart, moves:get(id).index, {}).accuracy, 0, name .. " never misses")
  end
  local function hits(move, weather)
    local b = use(move, { random = high, before = function(b) b.foe.stages.evasion = 6
      if weather then b.weather, b.field.weatherTurns = weather, 5 end end })
    return b.foe.hp < b.foe.maxHp
  end
  T.eq(hits(542), false, "Hurricane can miss")
  T.eq(hits(542, "rain"), true, "but not in the rain")
  T.eq(hits(846), false, "Bleakwind Storm can miss")
  T.eq(hits(846, "rain"), true, "but not in the rain")
end

-- ------- up in the air
do
  local function fly(move) -- the foe flies up first
    local b = H.duel(cart, { { SNORLAX, 50, { SPLASH, move } } }, { { PIDGEOT, 50, { 19, SPLASH } } })
    H.turn(b, 1, 1)
    T.check(b.foe.volatile.rolling, "it is up in the air")
    b.foe.speed = 1
    local before = b.foe.hp
    local text = H.turn(b, 2, 1)
    return before - b.foe.hp, text, b
  end
  T.eq((fly(TACKLE)), 0, "Tackle doesn't reach it")
  T.check((fly(542)) > 0, "Hurricane does")
  local lost, text = fly(479)
  T.check(lost > 0 and text:find("fell straight down", 1, true), "and Smack Down, which brings it down: " .. text)
  T.check((fly(614)) > 0, "Thousand Arrows too")
end

-- ------- Autotomize, Telekinesis
do
  local b, text = use(475)
  T.eq(b.ally.stages.speed, 2, "Autotomize: Speed")
  T.check(text:find("nimble", 1, true), "and lighter: " .. text)
  local LOW_KICK = 67
  local function kicked(light)
    local b = use(LOW_KICK, { before = function(b) if light then b.foe.volatile.ndxLight = 2100 end end })
    return b.foe.maxHp - b.foe.hp
  end
  T.check(kicked(false) > kicked(true) * 2, "Low Kick goes by it")
  b = use(477, { theirs = 50 })
  T.eq(b.foe.volatile.ndxLifted, nil, "Telekinesis can't lift Diglett")
  b = use(477)
  T.check(b.foe.volatile.ndxLifted, "but Lapras")
end

-- ------- abilities that go over
do
  local function after(move, mine, theirs, whose)
    local b = use(move, { key = mine, other = theirs, random = low })
    return R.key[(whose == "theirs" and b.foe or b.ally).ability]
  end
  T.eq(after(494, "WONDER_GUARD", "STURDY", "theirs"), "STURDY", "Entrainment: not Wonder Guard")
  T.eq(after(494, "ILLUSION", "STURDY", "theirs"), "STURDY", "nor Illusion")
  T.eq(after(494, "PRESSURE", "STURDY", "theirs"), "PRESSURE", "but Pressure")
  T.eq(after(493, "STURDY", "TRUANT", "theirs"), "TRUANT", "Simple Beam: not on Truant")
  T.eq(after(867, "STURDY", "WONDER_GUARD"), "STURDY", "Doodle: not Wonder Guard")
  T.eq(after(867, "STURDY", "ROUGH_SKIN"), "ROUGH_SKIN", "but Rough Skin")
  T.eq(after(380, "STURDY", "DISGUISE", "theirs"), "DISGUISE", "Gastro Acid: not Disguise")
  T.eq(after(TACKLE, "WONDER_GUARD", "MUMMY"), "MUMMY", "Mummy replaces Wonder Guard")
  T.eq(after(TACKLE, "MULTITYPE", "MUMMY"), "MULTITYPE", "not Multitype")
  T.eq(hub.on.added[20], nil, "Sheer Force: not Bind")
  T.check(hub.on.added[290] and hub.on.added[252], "but Secret Power and Fake Out")
  local b = use(TACKLE, { other = "CURSED_BODY", random = low, before = function(b) b.foe.hp = 1 end })
  T.eq(b.ally.volatile.disabled, tostring(TACKLE), "Cursed Body disables when it is knocked out")
end

-- ------- the newer moves by the rules of the latest games
local function slotOf(id)
  local shape = hub.on.shapes.byId[id]
  return shape and shape.n or assert(game.mods.exports.national_dex_gen3.slotOf(id), id)
end
local Ids = require("src.mods.gen4.Ids").of(cart)
local GASTLY, SANDSLASH, UMBREON, BULBASAUR = 92, 28, 197, 1
local PROTECT, THUNDERBOLT = 182, 85
local function lost(mon) return mon.maxHp - mon.hp end
local function named(id) return require("src.core.game4.battle.Data").move(cart, id, {}).name end
local function doll(b) b.foe.volatile.substitute = 100 end
local function give(b, mon, id) require("src.core.game4.battle.Holding").give(cart, b, mon, (assert(Ids:id("item", id), id))) end
local function has(text, words) return text:find(words, 1, true) ~= nil end
-- opts.random that also notes what was asked for
local function noting(roll)
  local asked = {}
  return function(n) asked[#asked + 1] = n asked[n] = true return roll(n) end, asked
end

do -- snow
  local b, text = use(883, { theirs = RATICATE, second = 258 })
  T.check(has(text, "started to snow") and has(text, "Snow continues to fall"), "Snowscape: it snows (" .. text .. ")")
  T.eq(lost(b.ally) + lost(b.foe), 0, "which hurts nobody")
  text = H.turn(b, 2, 1)
  T.check(has(text, "hail") and lost(b.ally) > 0, "Hail goes over it: " .. text)
  b, text = use(881, { theirs = RATICATE })
  T.check(has(text, "started to snow") and b.ally.species == RATICATE, "Chilly Reception: snow, and out")
  T.eq(lost(b.foe), 0, "nobody is hurt")
  b = use(883, { theirs = RATICATE, other = "ICE_BODY", before = function(b) b.foe.hp = 1 end })
  T.check(b.foe.hp > 1, "Ice Body heals in the snow")
  local function hurt(sky, move, stat)
    local c = H.duel(cart, { { SNORLAX, 50, { sky, move } } }, { { LAPRAS, 50, { SPLASH } } })
    c.ally.ability, c.foe.ability = R.number.STURDY, R.number.STURDY
    c.foe.defense, c.foe.specialDefense = 100, 100
    H.turn(c, 1, 1)
    H.turn(c, 2, 1)
    return lost(c.foe) / (stat or 1)
  end
  local plain = hurt(258, TACKLE)
  T.check(math.abs(hurt(883, TACKLE) * 1.5 - plain) <= 3, "the Defense of Ice types is half as high again")
  T.eq(hurt(883, THUNDERBOLT), hurt(258, THUNDERBOLT), "not their Sp. Def")
  b = use(883, { theirs = RATICATE, before = function(b) b.foe.ability = R.number.STURDY end })
  for _ = 1, 3 do H.turn(b, 2, 1) end
  T.check(has(H.turn(b, 2, 1), "snow stopped") and not b.weather and not b.field.ndxSnow, "it stops after five turns")
  b = use(883, { theirs = RATICATE, other = "SNOW_WARNING", before = function(b) b.foe.volatile.known = { weather = true } end })
  b.foe.volatile.known = nil
  H.turn(b, 2, 1)
  T.check(lost(b.ally) > 0, "Snow Warning still brings hail")
end

do -- what a move costs, and how often it is critical
  local b = use(834, { theirs = SNORLAX })
  T.check(lost(b.ally) > 0 and math.abs(lost(b.ally) - lost(b.foe) / 3) <= 1, "Wave Crash: a third of the damage comes back")
  local other = use(834, { theirs = SNORLAX, key = "RECKLESS" })
  T.check(lost(other.foe) > lost(b.foe), "and Reckless likes that")
  b = use(835, { random = high, before = function(b) b.foe.stages.evasion = 6 end })
  T.eq(lost(b.ally), 0, "Chloroblast: a miss costs nothing")
  b = use(835, { back = PROTECT })
  T.eq(lost(b.ally), 0, "nor does Protect")
  b = use(835)
  T.eq(lost(b.ally), math.ceil(b.ally.maxHp / 2), "a hit does")
  b = use(720, { other = "DAMP" })
  T.eq(lost(b.ally) + lost(b.foe), 0, "Mind Blown: not with Damp around, and then it costs nothing")
  b = use(720, { random = high, before = function(b) b.foe.stages.evasion = 6 end })
  T.check(lost(b.ally) > 0, "but a miss costs half the HP")
  for id, name in pairs({ [895] = "Aqua Cutter", [840] = "Esper Wing", [843] = "Triple Arrows", [904] = "Ivy Cudgel" }) do
    local random, asked = noting(high)
    use(id, { random = random })
    T.check(asked[8], name .. " is critical more often")
  end
end

do -- a Substitute
  local b, text = use(586, { theirs = UMBREON, before = doll })
  T.check(lost(b.foe) > 0 and b.foe.volatile.substitute == 100, "Boomburst goes through a Substitute")
  b = use(574, { before = doll })
  T.check(lost(b.foe) > 0, "so does Disarming Voice")
  b = use(568, { before = doll })
  T.eq(b.foe.stages.attack, -1, "Noble Roar too")
  b = use(590, { before = doll })
  T.eq(b.foe.stages.specialAttack, -1, "and Confide")
  b = use(575, { before = doll })
  T.check(b.ally.species == RATICATE and b.foe.stages.attack == -1, "Parting Shot lowers, and its user leaves")
  b = use(593, { before = doll })
  T.check(lost(b.foe) > 0, "Hyperspace Hole")
  b = use(712, { before = function(b) doll(b) b.foe.stages.attack = 2 end })
  T.check(lost(b.foe) > 0 and b.ally.stages.attack == 2, "Spectral Thief")
  b, text = use(600, { before = doll })
  T.check(has(text, "covered in powder"), "Powder")
  b, text = use(683, { before = doll })
  T.check(has(text, "switched Speed"), "Speed Swap")
  b, text = use(516, { before = function(b) doll(b) give(b, b.ally, "POTION") end })
  T.check(has(text, "received"), "Bestow: " .. text)
  b = use(TACKLE, { before = doll })
  T.check(lost(b.foe) == 0 and b.foe.volatile.substitute < 100, "Tackle doesn't")
  b = use(405, { before = doll })
  T.eq(lost(b.foe), 0, "nor Bug Buzz, the cartridge's own")
  b = use(576, { before = function(b) doll(b) b.foe.stages.attack = 2 end })
  T.eq(b.foe.stages.attack, 2, "Topsy-Turvy is stopped by it, and turns nothing around")
  b = use(567, { before = doll })
  T.eq(b.foe.volatile.ndxType3, nil, "Trick-or-Treat is stopped")
  b = use(571, { before = doll })
  T.eq(b.foe.volatile.ndxType3, nil, "and Forest's Curse")
  b, text = use(582, { before = function(b) doll(b) b.foe.speed = 1 end })
  T.check(not has(text, "electrified"), "and Electrify")
end

do -- whom a move can't hit it doesn't touch
  local function screens(id, theirs)
    local b = use(id, { theirs = theirs, before = function(b) b:sideOf(b.foe).state.reflect = 5 end })
    return (b:sideOf(b.foe).state.reflect or 0) > 0
  end
  T.check(screens(706, UMBREON), "Psychic Fangs leaves the screens of a Dark type")
  T.check(not screens(706), "not those of Lapras")
  T.check(screens(873, GASTLY), "Raging Bull those of a Ghost")
  local b = use(712, { theirs = RATICATE, before = function(b) b.foe.stages.attack = 2 end })
  T.check(b.foe.stages.attack == 2 and (b.ally.stages.attack or 0) == 0, "Spectral Thief steals nothing from a Normal type")
  b = use(753, { theirs = GASTLY })
  T.eq(b.foe.volatile.ndxOcto, nil, "Octolock doesn't hold a Ghost")
  b = use(753)
  T.check(b.foe.volatile.ndxOcto, "but Lapras")
end

do -- Beak Blast: hot until it goes off
  local b = use(690, { back = TACKLE })
  T.eq(b.foe.status, "burn", "Beak Blast: whoever touches its user is burned")
  b = use(690, { back = 157 })
  T.check(lost(b.ally) > 0 and b.foe.status == nil, "not by a Rock Slide")
  b = use(690, { back = TACKLE, before = function(b) b.ally.hp = 1 end })
  T.eq(b.foe.status, "burn", "also by the last hit")
end

do -- held for four or five turns
  for id, name in pairs({ [611] = "Infestation", [779] = "Snap Trap", [819] = "Thunder Cage" }) do
    local turns = {}
    for i, roll in ipairs({ low, high }) do
      local b = use(id, { theirs = SNORLAX, random = function(n) return n == 100 and 1 or n == 16 and 1 or roll(n) end })
      b.foe.hp = b.foe.maxHp
      local n = 1
      while b.foe.volatile.wrap and n < 9 do
        H.turn(b, 2, 1)
        n = n + 1
      end
      turns[i] = n - 1
    end
    T.eq(table.concat(turns, "-"), "4-5", name .. " holds on for four or five turns")
  end
end

do -- abilities
  local function shock(key, waits)
    local b = H.duel(cart, { { SNORLAX, 50, { SPLASH, THUNDERBOLT } } }, { { SNORLAX, 50, { TACKLE, SPLASH } } })
    b.ally.ability, b.foe.ability = R.number[key], R.number.STURDY
    b.foe.maxHp, b.foe.hp = 999, 999
    H.turn(b, 1, 1)
    for _ = 1, waits do H.turn(b, 1, 2) end
    local out = {}
    for i = 1, 2 do
      local before = b.foe.hp
      H.turn(b, 2, 2)
      out[i] = before - b.foe.hp
    end
    return out[1], out[2]
  end
  local charged, after = shock("ELECTROMORPHOSIS", 3)
  T.check(charged > after * 1.8, "Electromorphosis: the charge stays until an Electric move (" .. charged .. ", " .. after .. ")")
  T.eq(after, (shock("STURDY", 0)), "and is used up by it")
  local function proud(key)
    local b = use(TACKLE, { key = key, before = function(b)
      b.foe.hp = 1
      b.ally.attack, b.ally.defense, b.ally.speed, b.ally.specialAttack, b.ally.specialDefense = 200, 90, 100, 90, 90
      b.ally.stages.speed = 5
    end })
    return b.ally.stages
  end
  T.eq(proud("BEAST_BOOST").attack, 1, "Beast Boost: the best stat, whatever was done to the others")
  T.eq(proud("EELEVATE").attack, 1, "and Eelevate")
  local b = use(SPLASH, { key = "WIND_RIDER", before = function(b) b:sideOf(b.ally).state.tailwind = 3 end })
  T.eq(b.ally.stages.attack, 1, "Wind Rider: Attack as it comes into a Tailwind")
  b = use(SPLASH, { key = "WIND_RIDER" })
  T.eq(b.ally.stages.attack or 0, 0, "not without one")
  for id, name in pairs({ [525] = "Dragon Tail", [509] = "Circle Throw" }) do
    b = use(id, { theirs = SNORLAX, other = "GUARD_DOG" })
    T.eq(b.foe.species, SNORLAX, "Guard Dog can't be thrown out by " .. name)
  end
  b = use(TACKLE, { key = "AROMA_VEIL", other = "CURSED_BODY", random = low })
  T.eq(b.ally.volatile.disabled, nil, "Aroma Veil stops Cursed Body")
  T.eq(R.priority("TRIAGE", 863, "NORMAL", true), 3, "Triage hastens Revival Blessing")
  b = use(505, { key = "MEGA_LAUNCHER", before = function(b) b.foe.hp = 1 end })
  T.eq(b.foe.hp, 1 + math.floor(b.foe.maxHp * 3 / 4), "Mega Launcher: Heal Pulse heals three quarters")
  b = use(668, { other = "LIQUID_OOZE" })
  T.check(lost(b.ally) > 0 and b.foe.stages.attack == -1, "Strength Sap: Liquid Ooze hurts whoever drinks it")
end

do -- what keeps an added effect off
  local cured = { [864] = "ndxSalt", [675] = "ndxMute", [662] = "trapped", [677] = "trapped", [903] = "ndxSyrup" }
  for id, mark in pairs(cured) do
    local name = named(id)
    T.check(use(id, {}).foe.volatile[mark], name .. " does more than harm")
    T.eq(use(id, { other = "SHIELD_DUST" }).foe.volatile[mark], nil, "not with Shield Dust")
    T.eq(use(id, { before = function(b) give(b, b.foe, "COVERT_CLOAK") end }).foe.volatile[mark], nil, "nor a Covert Cloak")
    T.eq(use(id, { key = "SHEER_FORCE" }).foe.volatile[mark], nil, "nor by Sheer Force")
  end
  local function pp(other) -- the PP of its only move after an Eerie Spell
    local b = use(826, { theirs = SNORLAX, other = other, before = function(b) b.foe.speed = 500 end })
    return b.foe.pp[tostring(SPLASH)]
  end
  T.eq(pp("SHIELD_DUST") - pp("STURDY"), 3, "Eerie Spell takes PP, not from Shield Dust")
  for id, stat in pairs({ [871] = "specialAttack", [832] = "specialAttack", [840] = "speed" }) do
    T.eq(use(id, { theirs = SNORLAX }).ally.stages[stat], 1, named(id) .. " raises " .. stat)
    T.eq(use(id, { theirs = SNORLAX, key = "SHEER_FORCE" }).ally.stages[stat] or 0, 0, "not with Sheer Force")
  end
  local b = use(845, { key = "SHEER_FORCE" })
  T.check((b:sideOf(b.foe).state.spikes or 0) == 0, "Ceaseless Edge: no Spikes with Sheer Force")
  for key, left in pairs({ STURDY = "0/poison", SHEER_FORCE = "2/nil" }) do
    b = use(866, { key = key, theirs = SNORLAX, before = function(b) b:sideOf(b.ally).state.spikes = 2 end })
    T.eq((b:sideOf(b.ally).state.spikes or 0) .. "/" .. tostring(b.foe.status), left, "Mortal Spin clears and poisons, with " .. key)
  end
  T.eq(use(903, { theirs = SNORLAX }).foe.stages.speed, -1, "Syrup Bomb lowers Speed at the end of the turn, not at once")
end

do -- shields
  local b = use(578, { back = 590 })
  T.eq(b.ally.stages.specialAttack or 0, 0, "Crafty Shield stops Confide")
  b = use(578, { back = 715 })
  T.eq(b.ally.stages.attack or 0, 0, "and Tearful Look")
  local random, asked = noting(low)
  b = H.duel(cart, { { SNORLAX, 50, { 588 } } }, { { LAPRAS, 50, { TACKLE } } }, { random = random })
  for _, n in ipairs({ false, 3, 9, 27 }) do
    for k in pairs(asked) do asked[k] = nil end
    H.turn(b, 1, 1)
    T.check(not n or asked[1] == n or asked[n], "King's Shield" .. (n and " again: one in " .. n or ""))
  end
end

do -- asleep without sleeping
  local function hex(other) return lost(use(506, { other = other }).foe) end
  T.check(hex("COMATOSE") > hex("STURDY") * 1.8, "Hex is doubled by Comatose")
  local b = use(214, { key = "COMATOSE", second = TACKLE })
  T.check(lost(b.foe) > 0 and b.ally.status == nil, "Sleep Talk works for it")
  b = use(173, { key = "COMATOSE" })
  T.check(lost(b.foe) > 0 and b.ally.status == nil, "and Snore")
  b = use(214, { second = TACKLE, before = function(b) b.ally.status, b.ally.sleep = "sleep", 3 end })
  T.check(lost(b.foe) > 0, "Sleep Talk works for one that sleeps")
  b = use(138, { other = "COMATOSE" })
  T.check(lost(b.foe) > 0 and b.foe.status == nil, "and Dream Eater on it")
end

do -- Stomping Tantrum
  local function tantrum(first, back, theirs)
    local b = H.duel(cart, { { SNORLAX, 50, { first, 707 } } }, { { theirs or LAPRAS, 50, { back or SPLASH, SPLASH } } })
    b.ally.ability, b.foe.ability = R.number.STURDY, R.number.STURDY
    b.ally.speed, b.foe.speed, b.foe.maxHp, b.foe.hp = 500, 1, 999, 999
    H.turn(b, 1, 1)
    local before = b.foe.hp
    H.turn(b, 2, 2)
    return before - b.foe.hp
  end
  local plain = tantrum(SPLASH)
  T.eq(tantrum(TACKLE, PROTECT), plain, "Stomping Tantrum: a Protect isn't its user's failure")
  plain = tantrum(SPLASH, nil, SANDSLASH)
  T.check(tantrum(86, nil, SANDSLASH) > plain * 1.8, "a Thunder Wave without effect is")
  plain = tantrum(SPLASH, nil, GASTLY)
  T.check(tantrum(TACKLE, nil, GASTLY) > plain * 1.8, "so is a Tackle")
end

do -- the moves of one Pokemon
  local ash = slotOf("GRENINJA_ASH")
  local function shurikens(species)
    local random, asked = noting(low)
    local b, text = use(594, { theirs = SNORLAX, random = random, before = function(b)
      b.ally.species, b.foe.defense, b.foe.specialDefense, b.foe.hp, b.foe.maxHp = species, 10, 10, 999, 999
    end })
    return text, lost(b.foe)
  end
  local text, three = shurikens(ash)
  T.check(has(text, "3 time") , "Water Shuriken of Ash-Greninja: three times (" .. text .. ")")
  local other, two = shurikens(SNORLAX)
  T.check(not has(other, "3 time") and three > two * 1.8, "with 20 power")
  local b
  b, text = use(783)
  T.check(has(text, "use the move!") and lost(b.foe) == 0, "Aura Wheel: not by Snorlax (" .. text .. ")")
  for id, kind in pairs({ MORPEKO = 13, MORPEKO_HANGRY = 17 }) do
    b = use(783, { theirs = GASTLY, before = function(b) b.ally.species = slotOf(id) b.foe.hp, b.foe.maxHp = 500, 500 end })
    T.check(lost(b.foe) > 0, "but by " .. id)
  end
  b = use(510, { theirs = SNORLAX, before = function(b) give(b, b.foe, "FIRE_GEM") end })
  T.eq(b.foe.holds, nil, "Incinerate burns a Gem too")
end

do -- the ground a move of the cartridge meets
  local function on(kind, id, opts)
    opts = opts or {}
    opts.before = function(b) b.field.ndxTerrain = { kind = kind, turns = 5 } end
    opts.random = opts.random or low
    return use(id, opts)
  end
  local names = { ELECTRIC = "THUNDERBOLT", GRASSY = "ENERGY BALL", MISTY = "Moonblast", PSYCHIC = "PSYCHIC" }
  for kind, name in pairs(names) do
    local b, text = on(kind, 267)
    T.check(lost(b.foe) > 0, "Nature Power hits")
    T.check(has(text:lower():gsub("%s", ""), (name:lower():gsub("%s", ""))), "Nature Power on " .. kind .. ": " .. text)
  end
  T.check(lost(use(267).foe) > 0, "and without a terrain")
  local b = on("ELECTRIC", 290)
  T.eq(b.foe.status, "paralyze", "Secret Power on electricity paralyzes")
  T.eq(on("GRASSY", 290).foe.status, "sleep", "on grass it puts to sleep")
  T.eq(on("MISTY", 290).foe.stages.specialAttack, -1, "in mist it lowers Sp. Atk")
  T.eq(on("PSYCHIC", 290).foe.stages.speed, -1, "on the weird ground Speed")
  T.eq(on("ELECTRIC", 293).ally.primary, 13, "Camouflage: Electric")
  T.eq(on("GRASSY", 293).ally.primary, 12, "Grass")
  b = use(432, { before = function(b)
    b.field.ndxTerrain = { kind = "GRASSY", turns = 5 }
    b:sideOf(b.ally).state.ndxWeb, b:sideOf(b.foe).state.ndxWeb = 1, 1
  end })
  T.eq(b.field.ndxTerrain, nil, "Defog blows a terrain away")
  T.eq(b:sideOf(b.ally).state.ndxWeb, nil, "and the web on its own side")
  T.eq(b.foe.stages.evasion, -1, "and still does what it did")
end

do -- two against two
  local pair = { { BULBASAUR, 60, { SPLASH, TACKLE } }, { LAPRAS, 60, { SPLASH, TACKLE } } }
  local b = H.duel(cart, { { SNORLAX, 60, { 476 } }, { PIDGEOT, 60, { SPLASH } } }, pair, { double = true })
  local function strikes(slot) -- who is hit when that foe aims at Pidgeot
    b.allies[1].hp, b.allies[2].hp = b.allies[1].maxHp, b.allies[2].maxHp
    b.random = function(n) return n == 2 and 2 or math.ceil(n / 2) end
    H.both(b, { 1, 1 }, { slot == 1 and 2 or 1, slot == 2 and 2 or 1 })
    return lost(b.allies[2]) > 0 and "Pidgeot" or lost(b.allies[1]) > 0 and "Snorlax" or "nobody"
  end
  T.eq(strikes(2), "Snorlax", "Rage Powder draws Lapras")
  T.eq(strikes(1), "Pidgeot", "not a Grass type")
  local random, asked = noting(function(n) return n == 3 and 2 or math.ceil(n / 2) end)
  b = H.duel(cart, { { SNORLAX, 60, { 502, SPLASH } }, { PIDGEOT, 60, { SPLASH } } }, pair, { double = true, random = random })
  local one = b.allies[1]
  H.both(b, { 1, 1 }, { 1, 1 })
  T.check(b.allies[2] == one, "Ally Switch")
  asked[3] = nil
  local text = H.both(b, { 1, 1 }, { 1, 1 })
  T.check(asked[3] and b.allies[2] == one, "is a matter of luck the second time in a row (" .. text .. ")")
end

T.finish("national_dex_gen3 heartgold fine print")
