-- Standalone: luajit mods/national_dex_gen3/tests/gen4_gimmicks_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Mega Evolution and Primal Reversion on HeartGold / SoulSilver: the items and where they come from, and real
-- battles, alone and in doubles, on both sides.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart = game.cart
local Battle, Inventory = require("src.core.game4.battle.Battle"), require("src.core.game4.Inventory")
local Runtime = require("src.mods.Runtime")
local hub = Battle.__ndxPower
T.check(hub and hub.on, "it runs")
local G = hub.on.G
local ids = require("src.mods.gen4.Ids").of(cart)
local function slotOf(id) return ids:id("species", id) end
local data = dofile("mods/national_dex_gen3/data/gimmicks.lua")
local item = {}
for _, row in ipairs(data.items) do item[row.id] = row.index end

local TACKLE, SPLASH, QUICK, EMBER, DRAGON_CLAW = 33, 150, 98, 52, 337
local CHARIZARD, SNORLAX, KYOGRE, GROUDON, GENGAR, RATICATE, SABLEYE = 6, 143, 382, 383, 94, 20, 302

-- ------- the items
do
  T.eq(Inventory.name(cart, item.MEGA_RING), "Mega Ring", "the Mega Ring")
  T.eq(Inventory.pocket(item.MEGA_RING), 8, "is a key item")
  T.eq(Inventory.fieldUse(cart, item.MEGA_RING), 0, "with no use of its own")
  T.eq(Inventory.name(cart, item.CHARIZARDITE_X), "Charizrdte X", "a Mega Stone")
  T.eq(Inventory.name(cart, item.RED_ORB), "Red Orb", "the orb a Pokémon can hold")
  local wide, font = nil, require("src.core.game4.Font").new(cart, 1)
  local Data, seen = require("src.core.game4.battle.Data"), 0
  for _, row in ipairs(data.items) do
    if row.kind == "megaStone" or row.kind == "orb" then
      local name, about = Inventory.name(cart, row.index), Data.message(cart, 221, row.index)
      if not name or font:width(name) > 74 then wide = tostring(name) end
      if not about or select(2, about:gsub("\n", "")) > 2 or about:find("%s%s") then wide = row.id .. " " .. tostring(about) end
      if Inventory.pocket(row.index) == 8 then wide = row.id .. "'s pocket" end
      seen = seen + 1
    end
  end
  T.eq(wide, nil, "every name and description fits")
  T.check(seen > 90, "all of them")
  local Mart = require("src.core.game4.Mart")
  local function sold(badges, n)
    for _, id in ipairs(Mart.stock({ badges = badges, map = 1 }, 4)) do if id == item[n] then return true end end
    return false
  end
  T.check(not sold(1, "VENUSAURITE") and sold(2, "VENUSAURITE"), "stones are sold from two badges on")
  T.check(not sold(7, "RED_ORB") and sold(8, "RED_ORB"), "the orbs from eight")
  T.check(not sold(16, "MEGA_RING"), "the ring never")
end

local function duel(mine, theirs, opts)
  local b = H.duel(cart, mine, theirs, opts)
  game.player = b.player
  if not (opts and opts.poor) then b.player.inventory[tostring(item.MEGA_RING)] = 1 end
  return b
end
local function hold(b, mon, id)
  mon.holds = { id = item[id] }
  local side, slot = b:position(mon)
  if side == 1 then b:recordAt(1, slot).item = item[id] end
end
local function over(b) Runtime.emit("battle.ended", { battle = b, result = "win" }) end

-- ------- the ring comes with the second badge
do
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } }, { poor = true })
  b.player.badges = 1
  T.eq(G.hand(), nil, "no ring with one badge")
  b.player.badges = 2
  T.eq((G.hand() or {}).id, "MEGA_RING", "with two it comes")
  T.eq(G.hand(), nil, "once")
end

-- ------- one Mega Evolution
do
  local b = duel({ { CHARIZARD, 50, { TACKLE, SPLASH } }, { RATICATE, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon, record = b.ally, b.player.party[1]
  T.eq(G.shown(b, mon), nil, "nothing without a stone")
  hold(b, mon, "VENUSAURITE")
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "nor with another's")
  hold(b, mon, "CHARIZARDITE_X")
  G.reset(b)
  local kind, on = G.shown(b, mon)
  T.eq(kind .. tostring(on), "megafalse", "with its own it can")
  T.check(require("src.core.game4.battle.Holding").fixed(mon, item.CHARIZARDITE_X), "and nobody takes the stone")
  T.check(not require("src.core.game4.battle.Holding").fixed(b.foe, item.CHARIZARDITE_X), "from it alone")
  local species, attack, max = mon.species, mon.attack, mon.maxHp
  H.turn(b, 2, 1)
  T.eq(mon.species, species, "nothing happens unasked")
  G.toggle(b, mon) G.toggle(b, mon)
  H.turn(b, 2, 1)
  T.eq(mon.species, species, "nor when it was put back")
  G.toggle(b, mon)
  local said, ended = H.turn(b, 1, 1)
  T.check(ended, "the turn ends")
  T.eq(mon.species, slotOf("CHARIZARD_MEGA_X"), "it changes")
  T.check(said:find("^CHARIZARD’s Charizardite X is reacting to Ethan’s Mega Ring! | CHARIZARD has Mega Evolved into Mega CHARIZARD X! | CHARIZARD used"),
    "before its move (" .. said .. ")")
  T.eq(mon.primary .. " " .. mon.secondary, "10 16", "Fire and Dragon")
  T.check(mon.attack > attack and mon.maxHp == max, "stronger, with the same HP")
  local R = require("src.core.game4.battle.Abilities").__ndxAbilities.on.R
  T.eq(R.key[mon.ability], "TOUGH_CLAWS", "with the Ability of the form")
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "once a battle")
  b._decide = function(_, m) return { user = m, move = m.moves[1] } end
  b:switch(2) H.rest(b)
  hold(b, b.ally, "CHARIZARDITE_X")
  b:switch(1) H.rest(b)
  T.eq(b.ally.species, slotOf("CHARIZARD_MEGA_X"), "it is still one after it left")
  T.eq(R.key[b.ally.ability], "TOUGH_CLAWS", "with that Ability")
  over(b)
  T.eq(record.species, CHARIZARD, "itself after the battle")
  T.eq(record.ability, 0, "with the Ability it had")
  b.ndxPower = nil
end

-- ------- Mega Starmie has Starmie's Abilities (Legends: Z-A's data): each one keeps its own
local keys, analytic = require("src.core.game4.battle.Abilities").__ndxAbilities.on.R.key, nil
for number, key in pairs(keys) do if key == "ANALYTIC" then analytic = number end end
T.check(analytic ~= nil, "Analytic is one here")
for _, ability in ipairs({ 35, 30, analytic }) do -- Illuminate, Natural Cure, Analytic
  local STARMIE = 121
  local b = duel({ { STARMIE, 50, { SPLASH } }, { RATICATE, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon, record = b.ally, b.player.party[1]
  mon.ability, record.ability = ability, ability
  hold(b, mon, "STARMINITE")
  G.reset(b)
  G.toggle(b, mon)
  H.turn(b, 1, 1)
  T.eq(mon.species, slotOf("STARMIE_MEGA"), "Mega Starmie")
  T.eq(mon.ability, ability, "keeps its Ability")
  b._decide = function(_, m) return { user = m, move = m.moves[1] } end
  b:switch(2) H.rest(b)
  b:switch(1) H.rest(b)
  T.eq(b.ally.species .. " " .. b.ally.ability, slotOf("STARMIE_MEGA") .. " " .. ability, "and after it left")
  over(b)
  T.eq(record.species .. " " .. record.ability, STARMIE .. " " .. ability, "itself after the battle")
  b.ndxPower = nil
end

-- ------- one of the cartridge's own other forms: nothing to change, and nothing goes wrong
do
  local b = duel({ { 479, 50, { SPLASH } } }, { { 479, 50, { SPLASH } } })
  b.ally.form, b.foe.form = 2, 2
  hold(b, b.ally, "CHARIZARDITE_X")
  T.eq(G.shown(b, b.ally), nil, "a Rotom in another form has nothing")
  T.eq(G.primal(b, b.foe), nil, "nor a foe's")
  T.check(not G.keeps(b.ally, G.byNumber[item.CHARIZARDITE_X]), "and no stone is its own")
  T.check(select(2, H.turn(b, 1, 1)), "the turn ends")
end

-- ------- its new Speed counts at once, and the setting
do
  local b = duel({ { GENGAR, 50, { SPLASH } } }, { { 101, 50, { SPLASH } } })   -- Electrode is faster than Gengar
  hold(b, b.ally, "GENGARITE")
  b.foe.speed = b.ally.speed + 5
  G.toggle(b, b.ally)
  local said = H.turn(b, 1, 1)
  T.check(said:find("GENGAR used.*The foe’s ELECTRODE used"), "the faster form moves first (" .. said .. ")")
  b = duel({ { GENGAR, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } }, { poor = true })
  hold(b, b.ally, "GENGARITE")
  T.eq(G.shown(b, b.ally), nil, "nothing without the ring")
  local option = G.opts.option
  b.player.inventory[tostring(item.MEGA_RING)] = 1
  G.opts.option = function() return false end
  G.reset(b)
  T.eq(G.shown(b, b.ally), nil, "nor with the setting off")
  G.opts.option = option
  b._act = b._act
  G.reset(b)
  T.eq(G.shown(b, b.ally), nil, "nor in a battle that is written down")
end

-- ------- doubles
do
  local b = duel({ { CHARIZARD, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } },
    { double = true })
  hold(b, b.allies[1], "CHARIZARDITE_Y")
  hold(b, b.allies[2], "GENGARITE")
  b._decide = function(_, m) return { user = m, move = m.moves[1] } end
  T.eq(b.commandSlot, 1, "the first one")
  G.toggle(b, b.allies[1])
  b:_act(b.ally.moves[1], b.foes[1])
  T.eq(b.commandSlot, 2, "then the second")
  T.eq(G.shown(b, b.allies[2]), "mega", "which has its own")
  b:_choose(1)
  T.eq(select(2, G.shown(b, b.allies[1])), false, "going back takes it back")
  b:_act(b.ally.moves[1], b.foes[1])
  G.toggle(b, b.allies[2])
  b.said = {}
  b:_act(b.ally.moves[1], b.foes[1])
  T.check(H.rest(b), "the turn ends")
  T.eq(b.allies[1].species .. " " .. b.allies[2].species, CHARIZARD .. " " .. slotOf("GENGAR_MEGA"), "the one that was told to")
  T.eq(G.shown(b, b.allies[2]), nil, "once for its place")
  G.reset(b)
  G.toggle(b, b.allies[1])
  T.check(select(2, H.both(b, { 1, 1 }, { 1, 1 })), "another turn")
  T.eq(b.allies[1].species, slotOf("CHARIZARD_MEGA_Y"), "and the other one with its place's")
  over(b)
end
do
  local b = duel({ { CHARIZARD, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } },
    { double = true })
  hold(b, b.allies[1], "CHARIZARDITE_Y")
  hold(b, b.allies[2], "GENGARITE")
  G.toggle(b, b.allies[1])
  G.commit(b, b.allies[1])
  G.toggle(b, b.allies[2])
  G.commit(b, b.allies[2])
  T.check(select(2, H.both(b, { 1, 1 }, { 1, 1 })), "both told to in one turn")
  T.eq(b.allies[1].species .. " " .. b.allies[2].species, slotOf("CHARIZARD_MEGA_Y") .. " " .. slotOf("GENGAR_MEGA"), "both change")
  over(b)
end

-- Galar Rising's Dynamax, as its exports.dynamaxButton (api 2) answers
local function galar()
  local dx = { sel = {}, spent = {}, on = {} }
  function dx.can(_, mon) return not dx.spent[mon] and not dx.on[mon] end
  function dx.picked(mon) return dx.sel[mon] == true end
  function dx.pick(_, mon, on) dx.sel[mon] = on and true or nil return true end
  function dx.active(mon) return dx.on[mon] ~= nil end
  return dx
end
do
  local b = duel({ { CHARIZARD, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.ally, "CHARIZARDITE_X")
  local mon, dx, own = b.ally, galar(), G.opts.dynamax
  G.over(b)
  G.opts.dynamax = function() return dx end
  T.eq(G.shown(b, mon), "mega", "Mega Evolution first")
  T.eq(G.count(b), 2, "and Dynamax")
  T.check(G.cycle(b, mon), "L")
  T.eq(G.shown(b, mon), "dynamax", "shows it")
  T.check(G.toggle(b, mon), "R")
  T.check(dx.sel[mon] and select(2, G.shown(b, mon)), "picks it, where Galar Rising sees it")
  G.cycle(b, mon)
  T.eq(dx.sel[mon], nil, "L again takes it back")
  T.eq(G.shown(b, mon), "mega", "and goes round")
  dx.on[mon] = true
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "nothing while it is Dynamaxed")
  dx.on[mon], dx.spent[mon] = nil, true
  G.reset(b)
  T.eq(G.shown(b, mon), "mega", "after it, it can still Mega Evolve")
  G.toggle(b, mon)
  H.turn(b, 1, 1)
  T.eq(G.markOf(b, mon), "mega", "and does")
  dx.spent[mon] = nil
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "then nothing more, Dynamax neither")
  over(b)
  G.opts.dynamax, dx.can = own, function() return false end
end


-- ------- Mega Charizard Y's Drought, and a Mega that is a copy
do
  local b = duel({ { CHARIZARD, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.ally, "CHARIZARDITE_Y")
  G.toggle(b, b.ally)
  local said = H.turn(b, 1, 1)
  T.eq(b.weather, "sun", "the form's Ability shows (" .. said .. ")")
  b = duel({ { CHARIZARD, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.ally, "CHARIZARDITE_Y")
  b.ally.volatile.original = b.ally
  T.eq(G.shown(b, b.ally), nil, "nobody changes while it is a copy")
end

-- ------- Primal Reversion, on both sides
do
  local b = duel({ { SNORLAX, 50, { SPLASH } }, { KYOGRE, 50, { SPLASH } } }, { { GROUDON, 50, { SPLASH } } })
  b.player.party[2].item = item.BLUE_ORB
  hold(b, b.foe, "RED_ORB")
  local said = H.turn(b, 1, 1)
  T.eq(b.foe.species, slotOf("GROUDON_PRIMAL"), "a foe's Groudon")
  T.check(said:find("The foe’s GROUDON’s Primal Reversion! It reverted to its primal form!", 1, true), "says so (" .. said .. ")")
  b._decide = function(_, m) return { user = m, move = m.moves[1] } end
  b.said = {}
  b:switch(2) H.rest(b)
  T.eq(b.ally.species, slotOf("KYOGRE_PRIMAL"), "mine as it comes in, with no ring asked for")
  over(b)
  T.eq(b.player.party[2].species, KYOGRE, "and is itself afterwards")
end

-- ------- a trainer's, by another mod's plan
do
  local asked
  G.setPlanner(function(told) asked = told return { slot = 1, kind = "mega" } end)
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SABLEYE, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } } })
  hold(b, b.foe, "SABLENITE")
  local said = H.turn(b, 1, 1)
  T.eq(b.foe.species, slotOf("SABLEYE_MEGA"), "a trainer's changes by the plan (" .. said .. ")")
  T.eq(asked.trainerId, b.trainer.id, "which was told whose battle it is")
  b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SABLEYE, 50, { SPLASH } } }, { poor = true })
  hold(b, b.foe, "SABLENITE")
  H.turn(b, 1, 1)
  T.eq(b.foe.species, SABLEYE, "never before the player has the ring")
  -- the third of its team, which comes in second: the game moves it up the list, before the plan is even asked for
  G.setPlanner(function() return { slot = 3, kind = "mega" } end)
  b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } }, { SABLEYE, 50, { SPLASH } } })
  local gengar, sableye = b.trainer.party[2], b.trainer.party[3]
  T.eq(b:_moveUp(3), 2, "it moves up")
  T.eq(b.trainer.party[2], sableye, "to the second place")
  b:put(2, 1, sableye, 2)
  hold(b, b.foe, "SABLENITE")
  T.eq(G.can(b, gengar, "mega"), nil, "the one now third isn't the plan's")
  said = H.turn(b, 1, 1)
  T.eq(b.foe.species, slotOf("SABLEYE_MEGA"), "the plan's own changes (" .. said .. ")")
  -- two trainers, their teams in one list: the slot is the first one's
  b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } }, { SABLEYE, 50, { SPLASH } } })
  b.trainer.owner = { 1, 2, 1 }
  G.setPlanner(function() return { slot = 2, kind = "mega" } end)
  b:_moveUp(3)
  b:put(2, 1, b.trainer.party[2], 2)
  hold(b, b.foe, "SABLENITE")
  H.turn(b, 1, 1)
  T.eq(b.foe.species, slotOf("SABLEYE_MEGA"), "the second of the first trainer's")
  G.setPlanner(nil)
end

H.close(game)
T.eq(hub.on, nil, "a session that ends takes it with it")
T.finish("national_dex_gen3 gimmicks " .. game.version)
