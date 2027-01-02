-- Standalone: luajit mods/national_dex_gen3/tests/gen5_gimmicks_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Mega Evolution and Primal Reversion on Black / White: the items and where they come from, and real battles,
-- alone and in doubles, on both sides.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local Battle, Inventory = require("src.core.game5.Battle"), require("src.core.game5.Inventory")
local Rules, Shops = require("src.core.game5.battle.Rules"), require("src.core.game5.script.Shops")
local Runtime, Records = require("src.mods.Runtime"), require("src.world.game5.Records")
local hub = Battle.__ndxPower
T.check(hub and hub.on, "it runs")
local G = hub.on.G
local data = dofile("mods/national_dex_gen3/data/gimmicks.lua")
local item = {}
for _, row in ipairs(data.items) do item[row.id] = row.index end
local function slotOf(id) return game.mods.exports.national_dex_gen3.slotOf(id) or Records.number(game, "species", id) end
local FORM = {}
for _, row in ipairs(data.megas) do FORM[row.form] = G.opts.numberOf(row.form) end

local TACKLE, SPLASH = 33, 150
local CHARIZARD, SNORLAX, KYOGRE, GROUDON, GENGAR, RATICATE, SABLEYE, ELECTRODE = 6, 143, 382, 383, 94, 20, 302, 101

-- ------- the items
do
  T.eq(game.text:get(54, item.MEGA_RING), "Mega Ring", "the Mega Ring")
  T.eq(Inventory.info(game.cart, item.MEGA_RING).pocket, 4, "is a key item")
  T.eq(game.text:get(54, item.CHARIZARDITE_X), "Charizrdte X", "a Mega Stone")
  local font, wide, seen = require("src.core.game5.Font").new(game.cart), nil, 0
  for _, row in ipairs(data.items) do
    if row.kind == "megaStone" or row.kind == "orb" then
      local name, about = game.text:get(54, row.index), game.text:get(53, row.index)
      if not name or font:width(name) > 80 then wide = tostring(name) end
      if not about or select(2, about:gsub("\n", "")) > 2 then wide = row.id .. " " .. tostring(about) end
      seen = seen + 1
    end
  end
  T.eq(wide, nil, "every name and description fits")
  T.check(seen > 90, "all of them")
  local p = H.player(game)
  local function sold(badges, shop, id)
    p.badges = {}
    for i = 1, badges do p.badges[i] = true end
    for _, n in ipairs(Shops.offer(game, shop).items) do if n == item[id] then return true end end
    return false
  end
  T.check(not sold(1, 16, "VENUSAURITE") and sold(2, 16, "VENUSAURITE") and sold(5, 14, "VENUSAURITE"), "stones are sold by badges")
  T.check(not sold(7, 16, "RED_ORB") and sold(8, 16, "RED_ORB"), "the orbs from eight")
  T.check(not sold(8, 16, "MEGA_RING"), "the ring never")
end

local function duel(mine, theirs, opts)
  local b = H.duel(game, mine, theirs, opts)
  if not (opts and opts.poor) then b.p.inventory[item.MEGA_RING] = 1 end
  return b
end
local function over(b) Runtime.emit("battle.ended", { battle = b, result = "win" }) end
-- to the moves menu, and what is on the button there
local function menu(b)
  b:advance(1)
  T.eq(b.mode, "moves", "the moves menu")
  return G.shown(b, b.hero)
end

-- ------- the ring comes with the second badge
do
  local p = H.player(game)
  p.badges = { true }
  T.eq(G.hand(), nil, "no ring with one badge")
  p.badges = { true, true }
  T.eq((G.hand() or {}).id, "MEGA_RING", "with two it comes")
  T.eq(G.hand(), nil, "once")
end

-- ------- one Mega Evolution
do
  local b = duel({ { CHARIZARD, 50, { TACKLE, SPLASH } }, { RATICATE, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon = b.hero
  T.eq(menu(b), nil, "nothing without a stone")
  mon.item = item.VENUSAURITE
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "nor with another's")
  mon.item = item.CHARIZARDITE_X
  G.reset(b)
  T.eq(G.shown(b, mon), "mega", "with its own it can")
  local attack, max = b.data:stat(mon, 2), mon.maxHp
  G.toggle(b, mon) G.toggle(b, mon)
  b.said = {}
  b:advance(2) H.rest(b)
  T.eq(mon.id, CHARIZARD, "nothing happens unasked")
  menu(b)
  G.toggle(b, mon)
  T.eq(select(2, G.shown(b, mon)), true, "picked")
  b.said = {}
  b:advance(1)
  T.check(H.rest(b), "the turn ends")
  local said = table.concat(b.said, " | "):gsub("%s+", " ")
  T.eq(mon.id, FORM.CHARIZARD_MEGA_X, "it changes")
  T.check(said:find("^Charizard’s Charizardite X is reacting to Hilda’s Mega Ring! | Charizard has Mega Evolved into Mega Charizard X! | Charizard used"),
    "before its move (" .. said .. ")")
  local row = b.data:personal(mon.id)
  T.eq(row.kind .. " " .. row.secondary, "9 15", "Fire and Dragon")
  T.check(b.data:stat(mon, 2) > attack and mon.maxHp == max, "stronger, with the same HP")
  local R = Rules.__ndxMoves.on.abilities.R
  T.eq(R.key[Rules.ability(b, mon)], "TOUGH_CLAWS", "with the Ability of the form")
  T.eq(menu(b), nil, "once a battle")
  T.eq(G.markOf(b, mon), "mega", "the HP box has its mark")
  over(b)
  T.eq(mon.id, CHARIZARD, "itself after the battle")
  T.eq(mon.maxHp, max, "with its own HP")
  T.eq(b.ndxPower, nil, "and nothing is kept")
end

-- ------- Mega Starmie has Starmie's Abilities (Legends: Z-A's data): each one keeps its own
for _, ability in ipairs({ 35, 30, 148 }) do -- Illuminate, Natural Cure, Analytic
  local STARMIE = 121
  local b = duel({ { STARMIE, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  local mon = b.hero
  mon.ability, mon.item = ability, item.STARMINITE
  G.reset(b)
  T.eq(menu(b), "mega", "it can")
  G.toggle(b, mon)
  b:advance(1)
  H.rest(b)
  T.eq(mon.id, FORM.STARMIE_MEGA, "Mega Starmie")
  T.eq(Rules.ability(b, mon), ability, "keeps its Ability")
  over(b)
  T.eq(mon.id .. " " .. mon.ability, STARMIE .. " " .. ability, "itself after the battle")
end

-- ------- one of the cartridge's own other forms: nothing to change, and nothing goes wrong
do
  local ROTOM = 479
  local b = duel({ { ROTOM, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, { { ROTOM, 50, { SPLASH } } })
  for _, mon in ipairs({ b.p.party[1], b.foe }) do mon.form = 2 end
  b.hero.item = item.CHARIZARDITE_X
  T.eq(menu(b), nil, "a Rotom in another form has nothing")
  T.eq(G.primal(b, b.foe), nil, "nor a foe's")
  T.check(not G.keeps(b.hero, G.byNumber[item.CHARIZARDITE_X]), "and no stone is its own")
  b:advance(1)
  T.check(H.rest(b), "the turn ends")
end

-- ------- its new Speed counts at once, and the setting
do
  local b = duel({ { GENGAR, 50, { SPLASH } } }, { { ELECTRODE, 38, { SPLASH } } })
  b.hero.item = item.GENGARITE
  local before = b.data:stat(b.hero, 4)
  for level = 38, 60 do
    b.foe.level = level
    if b.data:stat(b.foe, 4) > before then break end
  end
  T.check(b.data:stat(b.foe, 4) > before, "a faster foe")
  menu(b)
  G.toggle(b, b.hero)
  b.said = {}
  b:advance(1) H.rest(b)
  local said = table.concat(b.said, " | "):gsub("%s+", " ")
  T.check(said:find("| Gengar used.*Electrode used"), "the faster form moves first (" .. said .. ")")
  b = duel({ { GENGAR, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } }, { poor = true })
  b.hero.item = item.GENGARITE
  T.eq(menu(b), nil, "nothing without the ring")
  b.p.inventory[item.MEGA_RING] = 1
  local option = G.opts.option
  G.opts.option = function() return false end
  G.reset(b)
  T.eq(G.shown(b, b.hero), nil, "nor with the setting off")
  G.opts.option = option
  b.duel = {}
  G.reset(b)
  T.eq(G.shown(b, b.hero), nil, "nor in a link battle")
  b.duel = nil
  G.reset(b)
  T.eq(G.shown(b, b.hero), "mega", "else it can")
end

-- ------- doubles
do
  local b = duel({ { CHARIZARD, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } },
    { double = true })
  local one, two = b.allies[1], b.allies[2]
  one.item, two.item = item.CHARIZARDITE_Y, item.GENGARITE
  T.eq(menu(b), "mega", "the first one")
  G.toggle(b, one)
  b:advance(1)
  if b.mode == "target" then b:advance(1) end
  T.eq(b.hero == two and b.mode, "commands", "then the second")
  T.eq(menu(b), "mega", "which has its own")
  b:advance(nil)          -- out of the moves
  if b.mode == "commands" and b.hero == two then b:advance(nil) end   -- and back to the first
  T.eq(b.hero == one and b.mode, "commands", "back at the first")
  T.eq(select(2, menu(b)), false, "which has to be told again")
  b:advance(1)
  if b.mode == "target" then b:advance(1) end
  T.eq(menu(b), "mega", "the second can now")
  G.toggle(b, two)
  b.said = {}
  b:advance(1)
  if b.mode == "target" then b:advance(1) end
  T.check(H.rest(b), "the turn ends")
  T.eq(one.id .. " " .. two.id, CHARIZARD .. " " .. FORM.GENGAR_MEGA, "the one that was told to")
  over(b)
  T.eq(two.id, GENGAR, "and is itself afterwards")
end
do
  local b = duel({ { CHARIZARD, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } },
    { double = true })
  local one, two = b.allies[1], b.allies[2]
  one.item, two.item = item.CHARIZARDITE_Y, item.GENGARITE
  for _, mon in ipairs({ one, two }) do
    T.eq(menu(b), "mega", "each its own")
    G.toggle(b, mon)
    b:advance(1)
    if b.mode == "target" then b:advance(1) end
  end
  T.check(H.rest(b), "both told to in one turn")
  T.eq(one.id .. " " .. two.id, FORM.CHARIZARD_MEGA_Y .. " " .. FORM.GENGAR_MEGA, "both change")
  T.eq(G.markOf(b, one) .. G.markOf(b, two), "megamega", "and both are marked")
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
  b.hero.item = item.CHARIZARDITE_X
  local mon, dx, own = b.hero, galar(), G.opts.dynamax
  G.over(b)
  G.opts.dynamax = function() return dx end
  T.eq(menu(b), "mega", "Mega Evolution first")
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
  b:advance(1) H.rest(b)
  T.eq(G.markOf(b, mon), "mega", "and does")
  dx.spent[mon] = nil
  G.reset(b)
  T.eq(menu(b), nil, "then nothing more, Dynamax neither")
  over(b)
  G.opts.dynamax, dx.can = own, function() return false end
end


-- ------- Mega Charizard Y's Drought, and a Pokémon that is a copy
do
  local b = duel({ { CHARIZARD, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  b.hero.item = item.CHARIZARDITE_Y
  menu(b)
  G.toggle(b, b.hero)
  b.said = {}
  b:advance(1) H.rest(b)
  T.check(Rules.__ndxMoves.on.K and b.weather ~= nil, "the form's Ability shows (" .. table.concat(b.said, " | "):gsub("%s+", " ") .. ")")
  b = duel({ { CHARIZARD, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  b.hero.item = item.CHARIZARDITE_Y
  b.stages[b.hero].transformed = true
  T.eq(menu(b), nil, "nobody changes while it is a copy")
end

-- ------- Primal Reversion, on both sides
do
  local b = duel({ { SNORLAX, 50, { SPLASH } }, { KYOGRE, 50, { SPLASH }, item = item.BLUE_ORB } },
    { { GROUDON, 50, { SPLASH }, item = item.RED_ORB } })
  local PRIMAL = { G.opts.numberOf("GROUDON_PRIMAL"), G.opts.numberOf("KYOGRE_PRIMAL") }
  T.eq(b.foe.id, PRIMAL[1], "a foe's Groudon, as it comes out")
  local said = table.concat(b.said, " | "):gsub("%s+", " ")
  T.check(said:find("Groudon’s Primal Reversion! It reverted to its primal form!", 1, true), "says so (" .. said .. ")")
  local first, second = said:find("Primal Reversion", 1, true), said:find("extremely harsh", 1, true)
  T.check(second and first < second, "before its Ability")
  local kyogre = b.p.party[2]
  b:advance(3)
  T.eq(b.mode, "party", "the party")
  b:advance(2) H.rest(b)
  T.eq(b.hero == kyogre and kyogre.id, PRIMAL[2], "mine as it comes in, with no ring asked for")
  over(b)
  T.eq(kyogre.id, KYOGRE, "and is itself afterwards")
end

-- ------- a trainer's, by another mod's plan
do
  local asked
  G.setPlanner(function(told) asked = told return { slot = 1, kind = "mega" } end)
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SABLEYE, 50, { SPLASH } }, { GENGAR, 50, { SPLASH } } })
  b.foe.item = item.SABLENITE
  local said = H.turn(b, 1, 1)
  T.eq(b.foe.id, FORM.SABLEYE_MEGA, "a trainer's changes by the plan (" .. said .. ")")
  T.eq(asked and asked.name, "N", "which was told whose battle it is")
  b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SABLEYE, 50, { SPLASH } } }, { poor = true })
  b.foe.item = item.SABLENITE
  H.turn(b, 1, 1)
  T.eq(b.foe.id, SABLEYE, "never before the player has the ring")
  G.setPlanner(nil)
end

H.close(game)
T.eq(hub.on, nil, "a session that ends takes it with it")
T.finish("national_dex_gen3 gimmicks " .. GAME)
