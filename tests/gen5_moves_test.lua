-- Standalone: luajit mods/national_dex_gen3/tests/gen5_moves_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The newer moves on Black / White, in real battles: every one is used by both sides, alone and two
-- against two, those with rules of their own do what they should, and a save with them is safe.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local Records, Rules = require("src.world.game5.Records"), require("src.core.game5.battle.Rules")
local game = H.session(true)
local record = game.mods and game.mods.mods.national_dex_gen3
T.check(record and record.state == "loaded", "the mod loads (" .. tostring(record and (record.error or record.state)) .. ")")
T.eq(game.mods and #game.mods.errors or -1, 0, "with no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local moves, exports, data = game.mods.content.moves, game.mods.exports.national_dex_gen3, game.battle.data

local TACKLE, SPLASH, GROWL, QUICK, EARTHQUAKE, EMBER, THUNDERBOLT, TOXIC, HAIL, PROTECT =
  33, 150, 45, 98, 89, 52, 85, 92, 258, 182
local SNORLAX, LAPRAS, RATICATE, PIDGEOT, MAGNETON, GEODUDE = 143, 131, 20, 18, 82, 74

-- ------- the list
local ids, list = {}, {}
for n = 560, 1000 do
  local id = Records.name(game, "move", n)
  if id then ids[id], list[#list + 1] = n, n end
end
T.eq(#list, 243, "243 newer moves (the Z-Moves and Ally Switch are not here)")
do
  local wrong
  for id, n in pairs(ids) do
    local row = moves:get(id)
    if not row or row.index ~= n or row.name == "" or row.description == "" then wrong = wrong or id end
  end
  T.eq(wrong, nil, "each can be read, with a name and a text")
  for id in pairs(ids) do if moves:get(id).description:find("%u%u%u") then wrong = wrong or id .. ": " .. moves:get(id).description end end
  T.eq(wrong, nil, "written as this game writes")
  T.eq(moves:get("MISTY_TERRAIN").index .. "/" .. moves:get("MISTY_TERRAIN").category, "581/status", "a move's number is its National one")
  T.eq(moves:get("BOOMBURST").native.target, 4, "Boomburst hits everyone else")
  T.eq(moves:get("MOONBLAST").type, "FAIRY", "Moonblast is a Fairy move")
  T.eq(data:move(ids.MOONBLAST).name, "Moonblast", "the battle has its name")
  T.eq(game.text:get(13, 3 * ids.MOONBLAST):find("Moonblast", 1, true) ~= nil, true, "and the line that announces it")
end

-- ------- every one of them
do
  local broken = {}
  local function try(n, what, fn)
    local ok, ended, said = pcall(fn)
    if not ok or ended == false then
      broken[#broken + 1] = Records.name(game, "move", n) .. " " .. what .. ": " .. tostring(ok and said or ended)
    end
  end
  for _, n in ipairs(list) do
    try(n, "alone", function()
      local b = H.duel(game, { { SNORLAX, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } },
        { { LAPRAS, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } })
      for turn = 1, 4 do
        if b.result then break end
        local said, ended = H.turn(b, 1, turn == 1 and 2 or 1)
        if not ended then return false, said end
      end
    end)
    try(n, "two against two", function()
      local b = H.duel(game, { { SNORLAX, 60, { n, SPLASH } }, { PIDGEOT, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } },
        { { LAPRAS, 60, { n, SPLASH } }, { MAGNETON, 60, { n, SPLASH } }, { RATICATE, 50, { TACKLE } } }, { double = true })
      for turn = 1, 3 do
        if b.result then break end
        local said, ended = H.turn(b, { 1, 1 }, turn == 1 and { 2, 2 } or { 1, 1 })
        if not ended then return false, said end
      end
    end)
  end
  for i = 1, math.min(12, #broken) do print("   " .. broken[i]:sub(1, 400)) end
  T.eq(#broken, 0, "every move can be used by everyone")
end

-- ------- what they do
local function duel(mine, theirs, opts) return H.duel(game, mine, theirs, opts) end
-- one against one: how much it lost, and the lines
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
local big = { LAPRAS, 100, { SPLASH, GROWL, QUICK, EMBER } }
local small = { LAPRAS, 5, { SPLASH, GROWL, QUICK, TACKLE } }

do -- the record's own part
  local b = duel({ { SNORLAX, 40, { ids.NUZZLE, ids.DRAINING_KISS, ids.PLAY_NICE } } }, { big })
  H.turn(b, 1, 1)
  T.eq(b.foe.status, 1, "Nuzzle paralyzes")
  b = duel({ { SNORLAX, 40, { ids.DRAINING_KISS, ids.PLAY_NICE } } }, { big })
  b.hero.hp = 20
  H.turn(b, 1, 1)
  T.check(b.hero.hp > 20, "Draining Kiss gives HP back")
  H.turn(b, 2, 1)
  T.eq(stage(b, b.foe, 2), -1, "Play Nice lowers Attack")
  b = duel({ { SNORLAX, 40, { ids.POWER_UP_PUNCH, ids.ARMOR_CANNON } } }, { big })
  H.turn(b, 1, 1)
  T.eq(stage(b, b.hero, 2), 1, "Power-Up Punch raises the user's own")
  H.turn(b, 2, 1)
  T.eq(stage(b, b.hero, 3) .. stage(b, b.hero, 6), "-1-1", "Armor Cannon costs both defenses")
  b = duel({ { SNORLAX, 40, { ids.DUAL_WINGBEAT } } }, { big })
  local _, said = hurt(b, 1, 1)
  T.eq(b.ndxHits[b.foe], 2, "Dual Wingbeat hits twice")
end

do -- terrain
  local b = duel({ { SNORLAX, 40, { ids.ELECTRIC_TERRAIN, THUNDERBOLT, SPLASH } } }, { big })
  local plain = hurt(b, 2, 1)
  has(H.turn(b, 1, 1), "electric current", "Electric Terrain")
  near(hurt(b, 2, 1), plain, 1.3, "Electric moves hit harder on it")
  for _ = 1, 3 do H.turn(b, 3, 1) end
  T.eq(b.ndxField.terrain, nil, "it is over after five turns")
  b = duel({ { SNORLAX, 40, { ids.MISTY_TERRAIN, TOXIC } } }, { big })
  H.turn(b, 1, 1) H.turn(b, 2, 1)
  T.eq(b.foe.status, nil, "no poison on Misty Terrain")
  b = duel({ { SNORLAX, 40, { ids.PSYCHIC_TERRAIN, SPLASH } } }, { big })
  H.turn(b, 1, 1)
  local hp = b.hero.hp
  has(H.turn(b, 2, 3), "psychic terrain", "Quick Attack fails on Psychic Terrain")
  T.eq(b.hero.hp, hp, "and does nothing")
  b = duel({ { SNORLAX, 40, { ids.GRASSY_TERRAIN, SPLASH } } }, { big })
  b.hero.hp = 50
  H.turn(b, 1, 1)
  T.check(b.hero.hp > 50, "Grassy Terrain heals a little")
end

do -- shields
  local b = duel({ { SNORLAX, 40, { ids.KINGS_SHIELD, SPLASH } } }, { { LAPRAS, 50, { TACKLE, GROWL } } })
  local hp = b.hero.hp
  local said = H.turn(b, 1, 1)
  has(said, "protected itself", "King's Shield")
  T.eq(b.hero.hp, hp, "keeps an attack off")
  T.eq(stage(b, b.foe, 2), -1, "and costs the attacker its Attack")
  b = duel({ { SNORLAX, 40, { ids.KINGS_SHIELD, SPLASH } } }, { { LAPRAS, 50, { TACKLE, GROWL } } })
  H.turn(b, 1, 2)
  T.eq(stage(b, b.hero, 2), -1, "and lets Growl through")
  b = duel({ { SNORLAX, 40, { ids.SPIKY_SHIELD } } }, { { LAPRAS, 50, { TACKLE } } })
  hp = b.foe.hp
  H.turn(b, 1, 1)
  T.eq(hp - b.foe.hp, math.floor(b.foe.maxHp / 8), "Spiky Shield hurts by an eighth")
  b = duel({ { SNORLAX, 40, { SPLASH, PROTECT } } }, { { LAPRAS, 50, { ids.HYPERSPACE_HOLE } } })
  hp = b.hero.hp
  H.turn(b, 2, 1)
  T.check(b.hero.hp < hp, "Hyperspace Hole goes through Protect")
end

do -- types
  local b = duel({ { SNORLAX, 40, { ids.FREEZE_DRY, ids.TRICK_OR_TREAT, TACKLE, ids.MAGIC_POWDER } } }, { { 9, 100, { SPLASH } } })
  has(select(2, hurt(b, 1, 1)), "super effective", "Freeze-Dry is good against Water")
  H.turn(b, 2, 1)
  T.eq(hurt(b, 3, 1), 0, "with Ghost added Tackle can't touch it")
  H.turn(b, 4, 1)
  T.eq(table.concat(b.stages[b.foe].ndxTypes, " "), "13 13", "Magic Powder makes it Psychic")
  T.check(hurt(b, 3, 1) > 0, "and Tackle works again")
  b = duel({ { SNORLAX, 40, { ids.THOUSAND_ARROWS, EARTHQUAKE } } }, { { PIDGEOT, 100, { SPLASH } } })
  T.eq(hurt(b, 2, 1), 0, "Earthquake misses what flies")
  local lost, said = hurt(b, 1, 1)
  T.check(lost > 0, "Thousand Arrows doesn't")
  has(said, "fell straight down", "and brings it down")
  T.check(hurt(b, 2, 1) > 0, "where Earthquake reaches it")
  b = duel({ { 6, 60, { ids.BURN_UP, SPLASH } } }, { big })
  has(H.turn(b, 1, 1), "burned itself out", "Burn Up")
  has(H.turn(b, 1, 1), "failed", "works once")
  b = duel({ { 68, 40, { ids.FLYING_PRESS } } }, { { 286, 100, { SPLASH } } })
  has(select(2, hurt(b, 1, 1)), "super effective", "Flying Press counts Flying too: good against Breloom")
end

do -- which stats count
  local function dealt(move, change)
    local b = duel({ { SNORLAX, 90, { ids[move] } } }, { big })
    change(b.stages[b.hero], b.stages[b.foe])
    return (hurt(b, 1, 1))
  end
  local function none() end
  near(dealt("BODY_PRESS", function(own) own[3] = 2 end), dealt("BODY_PRESS", none), 2, "Body Press uses the user's Defense")
  near(dealt("BODY_PRESS", function(own) own[2] = 2 end), dealt("BODY_PRESS", none), 1, "and not its Attack")
  near(dealt("DARKEST_LARIAT", function(_, foe) foe[3] = 6 end), dealt("DARKEST_LARIAT", none), 1, "Darkest Lariat ignores raised Defense")
end

do -- power
  local b = duel({ { SNORLAX, 60, { ids.RAGE_FIST, SPLASH } } }, { { LAPRAS, 60, { SPLASH, TACKLE } } })
  local one = hurt(b, 1, 1)
  H.turn(b, 2, 2)
  near(hurt(b, 1, 1), one, 2, "Rage Fist, once its user was hit")
  b = duel({ { SNORLAX, 40, { ids.STOMPING_TANTRUM, ids.BELCH } } }, { big })
  one = hurt(b, 1, 1)
  has(H.turn(b, 2, 1), "failed", "Belch without a Berry")
  near(hurt(b, 1, 1), one, 2, "Stomping Tantrum after a failure")
  b = duel({ { SNORLAX, 40, { ids.GIGATON_HAMMER, SPLASH } } }, { big })
  H.turn(b, 1, 1)
  T.check(not b:canUse(b.hero, b.hero.moves[1]), "Gigaton Hammer can't be chosen twice in a row")
  H.turn(b, 2, 1)
  T.check(b:canUse(b.hero, b.hero.moves[1]), "but again after another move")
  b = duel({ { SNORLAX, 40, { ids.POWER_TRIP } } }, { big })
  one = hurt(b, 1, 1)
  b.stages[b.hero][7] = 2 -- accuracy, which does nothing else
  near(hurt(b, 1, 1), one, 3, "Power Trip grows with every raised stat")
  b = duel({ { SNORLAX, 40, { ids.FIRST_IMPRESSION } } }, { big })
  T.check(hurt(b, 1, 1) > 0, "First Impression works on the first turn")
  T.eq(hurt(b, 1, 1), 0, "and never after")
  b = duel({ { SNORLAX, 40, { ids.NATURES_MADNESS } } }, { big })
  T.eq(hurt(b, 1, 1), math.floor(b.foe.maxHp / 2), "Nature's Madness takes half")
end

do -- coming and going
  local two = { { LAPRAS, 50, { SPLASH, TACKLE } }, { RATICATE, 50, { SPLASH } } }
  local b = duel({ { SNORLAX, 40, { ids.STICKY_WEB, 525 } } }, two)
  has(H.turn(b, 1, 1), "sticky web", "Sticky Web")
  H.turn(b, 2, 1)
  T.eq(b.foe.id, RATICATE, "Dragon Tail brings the next one")
  T.eq(stage(b, b.foe, 4) + stage(b, b.foe, 6), -1, "which lands in it")
  b = duel({ { SNORLAX, 40, { ids.SHED_TAIL } }, { RATICATE, 40, { SPLASH } } }, two)
  H.turn(b, 1, 1)
  T.eq(b.hero.id, RATICATE, "Shed Tail changes places")
  T.check((b.stages[b.hero].substitute or 0) > 0, "and leaves a substitute")
  b = duel({ { SNORLAX, 40, { ids.PARTING_SHOT } }, { RATICATE, 40, { SPLASH } } }, two)
  H.turn(b, 1, 1)
  T.eq(b.hero.id .. "/" .. stage(b, b.foe, 2), RATICATE .. "/-1", "Parting Shot lowers and leaves")
  b = duel({ { SNORLAX, 40, { ids.FLIP_TURN } }, { RATICATE, 40, { SPLASH } } }, { { PIDGEOT, 50, { SPLASH } } })
  H.turn(b, 1, 1)
  T.eq(b.hero.id, RATICATE, "so does Flip Turn")
  b = duel({ { SNORLAX, 40, { ids.REVIVAL_BLESSING } }, { RATICATE, 40, { SPLASH } } }, two)
  b.p.party[2].hp = 0
  has(H.turn(b, 1, 1), "was revived", "Revival Blessing")
  T.check(b.p.party[2].hp > 0, "and the fallen one can fight again")
end

do -- what lasts
  local b = duel({ { SNORLAX, 40, { ids.SALT_CURE, SPLASH } } }, { { PIDGEOT, 100, { SPLASH } } })
  H.turn(b, 1, 1)
  local mon, before = b.foe, b.foe.hp
  has(H.turn(b, 2, 1), "Salt Cure", "Salt Cure goes on")
  T.eq(before - mon.hp, math.floor(mon.maxHp / 8), "by an eighth each turn")
  b = duel({ { SNORLAX, 40, { HAIL, ids.AURORA_VEIL, SPLASH } } }, { { 9, 40, { SPLASH, TACKLE } } })
  local own, hp = b.hero, b.hero.hp
  H.turn(b, 3, 2)
  local plain = hp - own.hp
  H.turn(b, 1, 1)
  has(H.turn(b, 2, 1), "stronger against attacks", "Aurora Veil in hail")
  own.hp = own.maxHp
  hp = own.hp
  H.turn(b, 3, 2)
  near(hp - own.hp - math.floor(own.maxHp / 16), plain, 0.5, "halves the damage")
  b = duel({ { PIDGEOT, 100, { ids.POWDER } } }, { { LAPRAS, 50, { EMBER } } })
  hp = b.foe.hp
  has(H.turn(b, 1, 1), "exploded", "Powder")
  T.eq(hp - b.foe.hp, math.floor(b.foe.maxHp / 4), "costs a quarter")
  b = duel({ { PIDGEOT, 100, { ids.THROAT_CHOP, SPLASH } } }, { { LAPRAS, 100, { SPLASH, GROWL } } })
  H.turn(b, 1, 1)
  T.check(not b:canUse(b.foe, b.foe.moves[2]), "no Growl after a Throat Chop")
  b = duel({ { SNORLAX, 40, { ids.GEOMANCY } } }, { big })
  local said = H.turn(b, 1, 1)
  T.eq(select(2, said:gsub("The foe.-Lapras", "")), 2, "Geomancy takes two turns (" .. said .. ")")
  T.eq(stage(b, b.hero, 5) .. stage(b, b.hero, 6) .. stage(b, b.hero, 4), "222", "and raises three stats")
  b = duel({ { SNORLAX, 40, { ids.CLANGOROUS_SOUL } } }, { big })
  hp = b.hero.hp
  H.turn(b, 1, 1)
  T.eq(hp - b.hero.hp, math.floor(b.hero.maxHp / 3), "Clangorous Soul costs a third")
  b = duel({ { SNORLAX, 40, { ids.MIND_BLOWN } } }, { big })
  hp = b.hero.hp
  H.turn(b, 1, 1)
  T.eq(hp - b.hero.hp, math.ceil(b.hero.maxHp / 2), "Mind Blown half")
end

do -- two against two
  local pair = { { LAPRAS, 60, { SPLASH, TACKLE } }, { MAGNETON, 60, { SPLASH, TACKLE } } }
  local b = duel({ { SNORLAX, 60, { ids.AROMATIC_MIST, ids.LIFE_DEW } }, { PIDGEOT, 60, { SPLASH } } }, pair, { double = true })
  H.turn(b, { 1, 1 }, { 1, 1 })
  T.eq(stage(b, b.allies[2], 6) + stage(b, b.allies[2], 5), 1, "Aromatic Mist is for the partner")
  b.allies[2].hp = 10
  H.turn(b, { 2, 1 }, { 1, 1 })
  T.check(b.allies[2].hp > 10, "Life Dew heals both")
  b = duel({ { SNORLAX, 60, { ids.MIND_BLOWN } }, { PIDGEOT, 60, { SPLASH } } }, pair, { double = true })
  local own = b.allies[1]
  local hp = own.hp
  H.turn(b, { 1, 1 }, { 1, 1 })
  T.eq(hp - own.hp, math.ceil(own.maxHp / 2), "Mind Blown costs its half once, whoever it hits")
end

-- ------- learnsets and saves
do
  local own
  for _, mv in ipairs(data:mon(exports.slotOf("ARMAROUGE"), 60, 20).moves) do if mv.id > 559 then own = data:move(mv.id).name end end
  T.check(own ~= nil, "a wild Armarouge knows a newer move (" .. tostring(own) .. ")")
end
local Persistence = require("src.core.game5.Persistence")
do
  game.battle.state, game.battle.mode, game.battle.script, game.mode = nil, nil, nil, "field"
  H.roll = nil
  local p = H.player(game)
  local Identity = require("src.core.game5.Identity")
  local function own(id, level, known)
    local mon = Identity.wild(game.battle, p, id, level, nil, { lead = {} })
    mon.moves = {}
    for i, n in ipairs(known) do mon.moves[i] = { id = n, pp = data:move(n).pp - 1 } end
    return mon
  end
  p.party = { own(SNORLAX, 50, { TACKLE, ids.BODY_PRESS, GROWL, ids.HIGH_HORSEPOWER }), own(PIDGEOT, 50, { ids.DUAL_WINGBEAT }) }
  T.check(data:valid(p.party[1]) and data:valid(p.party[2]), "a Pokemon with newer moves is a valid one")
  local function list(mon)
    local out = {}
    for i, mv in ipairs(mon.moves) do out[i] = mv.id .. ":" .. mv.pp end
    return table.concat(out, " ")
  end
  local one, two = list(p.party[1]), list(p.party[2])
  do -- the Hall of Fame keeps numbers alone, and allows nothing beside them
    local Moves = dofile("mods/national_dex_gen3/src/gen5/moves.lua")
    local hub = { owner = "x", added = { [ids.BODY_PRESS] = 34 }, pp = function() return 10 end,
      eachMon = dofile("mods/national_dex_gen3/src/gen5/items.lua").eachMon }
    local entry = { id = SNORLAX, level = 50, pid = 7, moves = { TACKLE, ids.BODY_PRESS } }
    local q = { party = {}, hall = { { entry } } }
    local back = Moves.park(hub, q)
    T.eq(table.concat(entry.moves, " "), "33 34", "an entry of the Hall of Fame is written with the cartridge's moves")
    local data = { x = { fame = q.modData.x.fame } }
    back()
    T.eq(table.concat(entry.moves, " ") .. tostring(q.modData), TACKLE .. " " .. ids.BODY_PRESS .. "nil", "and is as it was after")
    q.modData, entry.moves = data, { 33, 34 }
    back = Moves.park(hub, { party = {}, hall = { { { id = 1, level = 1, pid = 1, moves = { ids.BODY_PRESS } } } }, modData = data })
    Moves.unpark(hub, q)
    T.eq(table.concat(entry.moves, " "), TACKLE .. " " .. ids.BODY_PRESS, "with ours back once read")
  end
  local saved, why = Persistence.write(game)
  T.check(saved, "saves (" .. tostring(why) .. ")")
  T.eq(list(p.party[1]) .. "|" .. list(p.party[2]), one .. "|" .. two, "nothing changes in the game that goes on")
  H.close(game)
  T.eq(Records.name(game, "move", ids.BODY_PRESS), nil, "the moves are gone with the session")
  T.eq(require("src.mods.gen5.Content").moves.add, nil, "and the registry is the engine's own")

  local plain = H.session(false)
  local q, _, _, err = Persistence.read(plain)
  plain.player = q
  T.check(q, "the save opens without the mod (" .. tostring(err) .. ")")
  T.eq(#plain.player.party[1].moves .. "/" .. plain.player.party[2].moves[1].id, "2/33", "with the cartridge's moves, or Tackle")
  T.check(Persistence.write(plain), "and saves there")
  H.close(plain)
  local again = H.session(true)
  again.player = Persistence.read(again)
  T.check(again.player, "with the mod it opens again")
  require("src.core.game5.Lifecycle").enter(again, false)
  T.eq(list(again.player.party[1]) .. "|" .. list(again.player.party[2]), one .. "|" .. two, "and every move is back in its place")
  H.close(again)
end
T.finish("national_dex_gen3 " .. GAME .. " moves")
