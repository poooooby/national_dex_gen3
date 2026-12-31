-- Standalone: luajit mods/national_dex_gen3/tests/gen5_zmoves_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Z-Moves and Ultra Burst on Black / White: the ring and the crystals, the moves menu, and real battles, alone and
-- in doubles, on both sides.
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
local Z = {}
for _, row in ipairs(data.zmoves) do Z[row.id] = row.num end
local function slotOf(id) return G.opts.numberOf(id) end

local SPLASH, QUICK, FLAMETHROWER, PROTECT, SPORE, PARTING_SHOT, CURSE = 150, 98, 53, 182, 147, 575, 174
local CHARIZARD, SNORLAX, RATICATE, GENGAR, ELECTRODE = 6, 143, 20, 94, 101

-- ------- the items and the moves
do
  T.eq(game.text:get(54, item.Z_RING), "Z-Ring", "the Z-Ring")
  T.eq(Inventory.info(game.cart, item.Z_RING).pocket, 4, "is a key item")
  local font, wide, seen = require("src.core.game5.Font").new(game.cart), nil, 0
  for _, row in ipairs(data.items) do
    if row.kind == "zCrystal" then
      local name, about = game.text:get(54, row.index), game.text:get(53, row.index)
      if not name or font:width(name) > 80 then wide = tostring(name) .. " " .. tostring(name and font:width(name)) end
      if not about or select(2, about:gsub("\n", "")) > 2 or about:find("nil") then wide = row.id .. " " .. tostring(about) end
      seen = seen + 1
    end
  end
  T.eq(wide, nil, "every crystal's name and description fits")
  T.eq(seen, 34, "all 34")
  local p = H.player(game)
  local function sold(badges, shop, id)
    p.badges = {}
    for i = 1, badges do p.badges[i] = true end
    for _, n in ipairs(Shops.offer(game, shop).items) do if n == item[id] then return true end end
    return false
  end
  T.check(not sold(0, 16, "FIRIUM_Z") and sold(8, 16, "FIRIUM_Z"), "crystals are sold by badges")
  local wrong, b = nil, game.battle
  for _, z in ipairs(data.zmoves) do
    local move = b.data:move(z.num)
    if not move or move.name ~= z.full:gsub("'", "’") then wrong = z.id .. " " .. tostring(move and move.name) end
  end
  T.eq(wrong, nil, "every Z-Move has its name")
  local broad
  for _, z in ipairs(data.zmoves) do
    local name = G.zName(z, "", function(n) return b.data:move(n).name end)
    if font:width(name) > 110 then broad = name end
  end
  T.eq(broad, nil, "and fits a button of the moves menu")
end

local function duel(mine, theirs, opts)
  local b = H.duel(game, mine, theirs, opts)
  b.p.inventory[item.MEGA_RING] = nil
  b.p.inventory[item.Z_RING] = 1
  return b
end
local function over(b) Runtime.emit("battle.ended", { battle = b, result = "win" }) end
local function hold(b, mon, id) mon.item = item[id] G.reset(b) end
local function pick(b, mon, kind)
  T.eq(G.shown(b, mon), kind or "z", "it is offered")
  G.toggle(b, mon)
end
-- the moves menu as it is drawn: the names it asks for
local Controls = require("src.core.game5.battle.Controls")

-- ------- the ring comes with the fourth badge
do
  local p = H.player(game)
  p.inventory[item.MEGA_RING] = 1
  p.badges = { true, true, true }
  T.eq(G.hand(), nil, "no ring with three badges")
  p.badges = { true, true, true, true }
  T.eq((G.hand() or {}).id, "Z_RING", "with four it comes")
end

-- ------- the button, for a mod that draws the menu itself
do
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, SPLASH } } }, { { SNORLAX, 80, { SPLASH } } })
  local was, mode, script = game.battle, b.mode, b.script
  hold(b, b.hero, "FIRIUM_Z")
  game.battle, b.mode, b.script = b, "moves", b.script or true
  do
    local P = game.mods.exports.national_dex_gen3.powerButton
    local mine = b.hero
    T.eq(P.api, 1, "the button's calls")
    G.reset(b)
    local kind, on, count = P.shown()
    T.eq(kind, "z", "it offers Z-Power")
    T.eq(on, false, "not picked")
    T.eq(count, 1, "alone")
    T.eq(P.moveName(1), nil, "the move has its own name")
    T.eq(P.toggle(), true, "picked")
    T.eq(select(2, P.shown()), true, "it is")
    local name, kindOf = P.moveName(1)
    T.eq(name, "Inferno Overdrive", "and the menu says so")
    T.eq(kindOf, "FIRE", "with its type")
    T.eq(P.moveName(2), nil, "no Z-Move for the other")
    T.eq(P.moveName(9), nil, "nor for one it hasn't")
    T.eq(P.cycle(), false, "nothing else to cycle to")
    collectgarbage(); collectgarbage("stop")
    for _, ask in ipairs({ "shown", "moveName", "scene" }) do
      local fn = P[ask]
      for _ = 1, 200 do fn(1) end
      local before = collectgarbage("count")
      for _ = 1, 2000 do fn(1) end
      local made = collectgarbage("count") - before
      T.check(made < 8, ask .. " makes no garbage (" .. made .. " KB)")
    end
    collectgarbage("restart")
    T.eq(P.toggle(), true, "put back")
    local hosted = true
    T.eq(P.host(function() return hosted end), true, "drawn by another")
    T.eq(hub.hosted(), true, "not by us")
    hosted = false
    T.eq(hub.hosted(), false, "until it says so")
    P.host(error)
    T.eq(hub.hosted(), false, "nor when it fails")
    P.host(nil)
    T.eq(P.scene(), false, "no scene plays")
    T.eq(P.skip(), false, "so there is none to skip")
    b.mode = "message"
    T.eq(P.shown(), nil, "nothing to pick outside the menu")
    T.eq(P.toggle(), false, "nor to press")
  end
  game.battle, b.mode, b.script = was, mode, script
  over(b)
end

-- ------- an attack
do
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, SPLASH, QUICK } } }, { { SNORLAX, 80, { SPLASH } } })
  local mon = b.hero
  T.eq(G.shown(b, mon), nil, "nothing without a crystal")
  hold(b, mon, "WATERIUM_Z")
  T.eq(G.shown(b, mon), nil, "nor with another type's")
  hold(b, mon, "FIRIUM_Z")
  local full = b.foe.maxHp
  H.turn(b, 1, 1)
  local plain, pp = full - b.foe.hp, mon.moves[1].pp
  b.foe.hp = full
  pick(b, mon)
  T.eq(hub.on.label(b.data:move(FLAMETHROWER), G.zShown(b, mon)[FLAMETHROWER]), "Inferno Overdrive", "the menu's name for it")
  T.eq(G.zShown(b, mon)[SPLASH], nil, "the others stay")
  local said, ended = H.turn(b, 1, 1)
  T.check(ended, "the turn ends")
  T.check(said:find("^Charizard surrounded itself with its Z%-Power! | Charizard unleashed its full force Z%-Move! | Charizard used Inferno Overdrive!"),
    "its words (" .. said .. ")")
  local strong = full - b.foe.hp
  T.check(strong > plain * 1.5 and strong < plain * 2.2, "175 power, not 90 (" .. plain .. " -> " .. strong .. ")")
  T.eq(mon.moves[1].pp, pp - 1, "for one PP of its move")
  T.eq(mon.moves[1].id, FLAMETHROWER, "which it still has")
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "once a battle")
  T.eq(G.markOf(b, mon), nil, "with no mark on its HP box")
  over(b)
  b = duel({ { CHARIZARD, 50, { FLAMETHROWER, SPLASH } } }, { { SNORLAX, 80, { SPLASH } } })
  hold(b, b.hero, "FIRIUM_Z")
  pick(b, b.hero)
  said = H.turn(b, 2, 1)
  T.check(not said:find("Z%-Power"), "a move of another type stays itself")
  T.eq(G.shown(b, b.hero), "z", "and nothing is used up")
  over(b)
end

-- ------- its place in the turn, sleep
do
  local b = duel({ { SNORLAX, 50, { QUICK } } }, { { ELECTRODE, 50, { SPLASH } } })
  hold(b, b.hero, "NORMALIUM_Z")
  T.check(H.turn(b, 1, 1):find("Snorlax used.*Electrode used"), "Quick Attack goes first")
  b.foe.hp = b.foe.maxHp
  pick(b, b.hero)
  local said = H.turn(b, 1, 1)
  T.check(said:find("Electrode used.*Snorlax used Breakneck Blitz"), "its Z-Move doesn't (" .. said .. ")")
  over(b)
  b = duel({ { CHARIZARD, 50, { FLAMETHROWER } } }, { { SNORLAX, 80, { SPORE } } })
  hold(b, b.hero, "FIRIUM_Z")
  H.turn(b, 1, 1)
  local pp = b.hero.moves[1].pp
  pick(b, b.hero)
  said = H.turn(b, 1, 1)
  T.check(said:find("asleep") and not said:find("Z%-Power"), "one that sleeps doesn't (" .. said .. ")")
  T.eq(b.hero.moves[1].pp, pp, "and pays nothing")
  G.reset(b)
  T.eq(G.shown(b, b.hero), "z", "it can later")
  over(b)
end

-- ------- through Protect
do
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, SPLASH } } }, { { SNORLAX, 80, { PROTECT, SPLASH } } })
  hold(b, b.hero, "FIRIUM_Z")
  local full = b.foe.maxHp
  local kept = H.turn(b, 1, 1)
  T.check(kept:find("is unaffected"), "Protect holds off Flamethrower (" .. kept .. ")")
  T.eq(b.foe.hp, full, "wholly")
  H.turn(b, 2, 2)
  pick(b, b.hero)
  local said = H.turn(b, 1, 1)
  T.check(said:find("couldn't fully protect itself and got hurt!", 1, true) or said:find("couldn’t fully protect itself and got hurt!", 1, true), "but not a Z-Move (" .. said .. ")")
  local through = full - b.foe.hp
  over(b)
  b = duel({ { CHARIZARD, 50, { FLAMETHROWER } } }, { { SNORLAX, 80, { SPLASH } } })
  hold(b, b.hero, "FIRIUM_Z")
  pick(b, b.hero)
  H.turn(b, 1, 1)
  local whole = b.foe.maxHp - b.foe.hp
  T.check(through > whole / 5 and through < whole / 3, "for a quarter (" .. through .. " of " .. whole .. ")")
  over(b)
end

-- ------- what copies a move
do
  local b = duel({ { ELECTRODE, 60, { 33 } } }, { { SNORLAX, 90, { 383, 227 } } })
  hold(b, b.hero, "NORMALIUM_Z")
  pick(b, b.hero)
  local said = H.turn(b, 1, 1)
  T.check(said:find("Breakneck Blitz!.*failed"), "Copycat fails after a Z-Move (" .. said .. ")")
  T.eq(b.stages[b.hero].last.id, 33, "Encore and Mimic see Tackle")
  over(b)
end

-- ------- status moves
do
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.hero, "NORMALIUM_Z")
  local pp = b.hero.moves[1].pp
  pick(b, b.hero)
  T.eq(hub.on.label(b.data:move(SPLASH), G.zShown(b, b.hero)[SPLASH]), "Z-Splash", "Z-Splash in the menu")
  local said = H.turn(b, 1, 1)
  T.eq(b.stages[b.hero][2], 3, "Attack by three")
  T.check(said:find("Z%-Power! | Snorlax boosted its Attack drastically using its Z%-Power! | Snorlax unleashed its full force Z%-Move! | Snorlax used Splash"),
    "then the move (" .. said .. ")")
  T.eq(b.hero.moves[1].pp, pp - 1, "for one PP")
  over(b)
  b = duel({ { GENGAR, 50, { CURSE, SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.hero, "GHOSTIUM_Z")
  b.hero.hp = 10
  pick(b, b.hero)
  said = H.turn(b, 1, 1)
  T.check(said:find("restored its HP using its Z%-Power"), "a Ghost's Curse heals it first (" .. said .. ")")
  over(b)
  b = duel({ { RATICATE, 50, { PARTING_SHOT } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.hero, "DARKINIUM_Z")
  b.p.party[2].hp = 5
  pick(b, b.hero)
  said = H.turn(b, 1, 1)
  T.eq(b.hero.id, SNORLAX, "after a Z-Parting Shot the next one comes (" .. said .. ")")
  T.eq(b.hero.hp, b.hero.maxHp, "healed (" .. said .. ")")
  over(b)
  b = duel({ { SNORLAX, 50, { 288 } }, { RATICATE, 50, { SPLASH } } }, { { SNORLAX, 50, { 33 } }, { SNORLAX, 50, { SPLASH } } }, { double = true })
  hold(b, b.hero, "GHOSTIUM_Z")
  pick(b, b.hero)
  said = H.turn(b, 1, 1)
  T.check(said:find("center of attention using its Z%-Power"), "a Z-Grudge draws the foes' moves (" .. said .. ")")
  T.eq(b.stages[b.allies[1]].ndxCenter ~= nil, true, "for that turn")
  T.check(b.allies[1].hp < b.allies[1].maxHp and b.allies[2].hp == b.allies[2].maxHp, "Tackle hits it")
  over(b)
end

-- ------- moves of their own, and Ultra Burst
do
  local b = duel({ { slotOf("TAPU_LELE"), 50, { 717 } } }, { { SNORLAX, 90, { SPLASH } } })
  hold(b, b.hero, "TAPUNIUM_Z")
  pick(b, b.hero)
  local said = H.turn(b, 1, 1)
  T.eq(b.foe.hp, b.foe.maxHp - math.floor(b.foe.maxHp * 3 / 4), "Guardian of Alola: three quarters (" .. said .. ")")
  over(b)
  b = duel({ { slotOf("EEVEE"), 50, { 387 } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.hero, "EEVIUM_Z")
  pick(b, b.hero)
  said = H.turn(b, 1, 1)
  local s, five = b.stages[b.hero], {}
  for i = 2, 6 do five[#five + 1] = s[i] or 0 end
  T.eq(table.concat(five, " "), "2 2 2 2 2", "Extreme Evoboost (" .. said .. ")")
  over(b)
  b = duel({ { 151, 50, { 94 } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.hero, "MEWNIUM_Z")
  pick(b, b.hero)
  said = H.turn(b, 1, 1)
  T.check(b.ndxField and b.ndxField.terrain and b.ndxField.terrain.kind == "PSYCHIC" or b.ndxTerrain, "Genesis Supernova leaves Psychic Terrain (" .. said .. ")")
  over(b)
  -- both foes
  b = duel({ { slotOf("KOMMO_O"), 50, { 691 } }, { RATICATE, 50, { SPLASH } } }, { { SNORLAX, 80, { SPLASH } }, { SNORLAX, 80, { SPLASH } } }, { double = true })
  local first = b.allies[1]
  hold(b, first, "KOMMONIUM_Z")
  pick(b, first)
  local fine
  said, fine = H.turn(b, { 1, 1 }, { 1, 1 })
  T.check(fine, "the turn ends")
  T.check(b.enemies[1].hp < b.enemies[1].maxHp and b.enemies[2].hp < b.enemies[2].maxHp, "Clangorous Soulblaze hits both")
  T.eq(b.stages[first][2], 1, "and raises its stats once (" .. said .. ")")
  T.eq(select(2, said:gsub("surrounded itself", "")), 1, "told once")
  over(b)
  -- Necrozma
  b = duel({ { slotOf("NECROZMA_DUSK"), 50, { 722, SPLASH } } }, { { SNORLAX, 90, { SPLASH } } })
  local mon = b.hero
  hold(b, mon, "ULTRANECROZIUM_Z")
  pick(b, mon, "ultra")
  said = H.turn(b, 2, 1)
  T.eq(mon.id, slotOf("NECROZMA_ULTRA"), "Ultra Burst")
  T.check(said:find("^Bright light is about to burst out of .-! | .- regained its true power through Ultra Burst!"), "its words (" .. said .. ")")
  T.eq(G.markOf(b, mon), "ultra", "its mark")
  pick(b, mon)
  T.eq(hub.on.label(b.data:move(722), G.zShown(b, mon)[722]), "Burns the Sky", "then its Z-Move")
  said = H.turn(b, 1, 1)
  T.check(said:find("used Light That Burns the Sky"), "the next turn (" .. said .. ")")
  over(b)
  T.eq(mon.id, slotOf("NECROZMA_DUSK"), "itself after the battle")
end

-- ------- what other mods are told
do
  local seen = {}
  for _, row in ipairs(game.mods.exports.national_dex_gen3.listBattleForms()) do seen[row.id] = row end
  T.eq((seen.PIDGEOT_MEGA or {}).baseSpecies, "PIDGEOT", "the battle-only forms are listed")
  T.eq(seen.ROTOM_HEAT or seen.LYCANROC, nil, "and only those")
end

-- ------- a trainer's, by another mod's plan
do
  G.setPlanner(function() return { slot = 1, kind = "z" } end)
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { GENGAR, 50, { 247 }, item = item.GHOSTIUM_Z } })
  local said = H.turn(b, 1, 1)
  T.check(not said:find("Z%-Power"), "not where it would do nothing (" .. said .. ")")
  over(b)
  b = duel({ { CHARIZARD, 80, { SPLASH } } }, { { GENGAR, 50, { 247 }, item = item.GHOSTIUM_Z } })
  said = H.turn(b, 1, 1)
  T.check(said:find("Gengar surrounded itself with its Z-Power!", 1, true) and said:find("used Never-Ending Nightmare", 1, true), "else as soon as it can (" .. said .. ")")
  T.check(not H.turn(b, 1, 1):find("Z%-Power"), "once")
  over(b)
  G.setPlanner(nil)
end

H.close(game)
T.eq(hub.on, nil, "a session that ends takes it with it")
T.finish("national_dex_gen3 Z-Moves " .. GAME)
