-- Standalone: luajit mods/national_dex_gen3/tests/gen4_zmoves_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Z-Moves and Ultra Burst on HeartGold / SoulSilver: the ring and the crystals, the moves menu, and real battles,
-- alone and in doubles, on both sides.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart = game.cart
local Battle, Inventory = require("src.core.game4.battle.Battle"), require("src.core.game4.Inventory")
local Rules, Data = require("src.core.game4.battle.Rules"), require("src.core.game4.battle.Data")
local hub = Battle.__ndxPower
T.check(hub and hub.on, "it runs")
local G = hub.on.G
local data = dofile("mods/national_dex_gen3/data/gimmicks.lua")
local item, Z = {}, {}
for _, row in ipairs(data.items) do item[row.id] = row.index end
for _, row in ipairs(data.zmoves) do Z[row.id] = row.num end
local function slotOf(id) return G.opts.numberOf(id) end

local SPLASH, QUICK, FLAMETHROWER, PROTECT, SPORE, MEMENTO, THUNDERBOLT, CURSE = 150, 98, 53, 182, 147, 262, 85, 174
local CHARIZARD, SNORLAX, RATICATE, GENGAR, ELECTRODE = 6, 143, 20, 94, 101

-- ------- the items and the moves
do
  T.eq(Inventory.name(cart, item.Z_RING), "Z-Ring", "the Z-Ring")
  T.eq(Inventory.pocket(item.Z_RING), 8, "is a key item")
  local wide, seen, font = nil, 0, require("src.core.game4.Font").new(cart, 1)
  for _, row in ipairs(data.items) do
    if row.kind == "zCrystal" then
      local name, about = Inventory.name(cart, row.index), Data.message(cart, 221, row.index)
      if not name or font:width(name) > 74 then wide = tostring(name) .. " " .. tostring(name and font:width(name)) end
      if not about or select(2, about:gsub("\n", "")) > 2 or about:find("%s%s") or about:find("nil") then wide = row.id .. " " .. tostring(about) end
      seen = seen + 1
    end
  end
  T.eq(wide, nil, "every crystal's name and description fits")
  T.eq(seen, 34, "all 34")
  local Mart = require("src.core.game4.Mart")
  local function sold(badges, id)
    for _, n in ipairs(Mart.stock({ badges = badges, map = 1 }, 4)) do if n == item[id] then return true end end
    return false
  end
  T.check(not sold(0, "FIRIUM_Z") and sold(16, "FIRIUM_Z"), "crystals are sold by badges")
  local wrong
  for _, z in ipairs(data.zmoves) do
    local move = Rules.move(cart, z.num, {})
    if move.name ~= z.full:gsub("'", "’") then wrong = z.id .. " " .. tostring(move.name) end
    if move.protectable then wrong = z.id .. " can be blocked" end
  end
  T.eq(wrong, nil, "every Z-Move has its name")
  local broad
  for _, z in ipairs(data.zmoves) do
    local name = G.zName(z, "", function(n) return Rules.move(cart, n, {}).name end)
    if font:width(name) > 110 then broad = name end
  end
  T.eq(broad, nil, "and fits a button of the moves menu")
  local learned
  for _, slot in ipairs({ CHARIZARD, slotOf("TAPU_LELE"), slotOf("KOMMO_O") }) do
    for _, n in ipairs(Data.learnset(cart, slot, 100)) do for _, z in ipairs(data.zmoves) do if z.num == n then learned = n end end end
  end
  T.eq(learned, nil, "and nobody learns one")
end

local function duel(mine, theirs, opts)
  local b = H.duel(cart, mine, theirs, opts)
  game.player = b.player
  if not (opts and opts.poor) then b.player.inventory[tostring(item.Z_RING)] = 1 end
  return b
end
local function hold(b, mon, id)
  mon.holds = { id = item[id] }
  local side, slot = b:position(mon)
  if side == 1 then b:recordAt(1, slot).item = item[id] end
end
local function pick(b, mon, kind)
  T.eq(G.shown(b, mon), kind or "z", "it is offered")
  G.toggle(b, mon)
end

-- ------- the ring comes with the fourth badge
do
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } }, { poor = true })
  b.player.inventory[tostring(item.MEGA_RING)] = 1
  b.player.badges = 3
  T.eq(G.hand(), nil, "no ring with three badges")
  b.player.badges = 4
  T.eq((G.hand() or {}).id, "Z_RING", "with four it comes")
end

-- ------- the button, for a mod that draws the menu itself
do
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, SPLASH } } }, { { SNORLAX, 80, { SPLASH } } })
  local was = game.battle
  hold(b, b.ally, "FIRIUM_Z")
  game.battle, b.phase, b.menu, b.panel, b.transition = b, "choose", "moves", nil, nil
  do
    local P = game.mods.exports.national_dex_gen3.powerButton
    local mine = b.ally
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
      -- (the least of three: the compiler's own work lands in one of them now and then)
      local made = math.huge
      for _ = 1, 3 do
        local before = collectgarbage("count")
        for _ = 1, 2000 do fn(1) end
        made = math.min(made, collectgarbage("count") - before)
      end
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
    b.menu = nil
    T.eq(P.shown(), nil, "nothing to pick outside the menu")
    T.eq(P.toggle(), false, "nor to press")
  end
  game.battle = was
end

-- ------- an attack
do
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, SPLASH, QUICK } } }, { { SNORLAX, 80, { SPLASH } } })
  local mon = b.ally
  T.eq(G.shown(b, mon), nil, "nothing without a crystal")
  hold(b, mon, "WATERIUM_Z")
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "nor with another type's")
  hold(b, mon, "FIRIUM_Z")
  G.reset(b)
  T.check(require("src.core.game4.battle.Holding").fixed(mon, item.FIRIUM_Z), "nobody takes a crystal")
  local full = b.foe.maxHp
  H.turn(b, 1, 1)
  local plain, pp = full - b.foe.hp, mon.pp[tostring(FLAMETHROWER)]
  b.foe.hp = full
  pick(b, mon)
  local list = hub.on.labels(b, mon)
  T.eq(list[1].name, "Inferno Overdrive", "the menu shows it")
  T.eq(list[1].id, false, "by the name alone")
  T.eq(list[2].id .. " " .. list[1].key, SPLASH .. " " .. FLAMETHROWER, "the others as they are, with their PP")
  T.eq(mon.moves[1].name, Rules.move(cart, FLAMETHROWER, {}).name, "nothing in its own moves")
  local said, ended = H.turn(b, 1, 1)
  T.check(ended, "the turn ends")
  T.check(said:find("^CHARIZARD surrounded itself with its Z%-Power! | CHARIZARD unleashed its full force Z%-Move! | CHARIZARD used Inferno Overdrive!"),
    "its words (" .. said .. ")")
  local strong = full - b.foe.hp
  T.check(strong > plain * 1.5 and strong < plain * 2.2, "175 power, not 90 (" .. plain .. " -> " .. strong .. ")")
  T.eq(mon.pp[tostring(FLAMETHROWER)], pp - 1, "for one PP of its move")
  T.eq(mon.pp[tostring(Z.INFERNO_OVERDRIVE)], nil, "and none of its own")
  T.eq(mon.volatile.lastMove, tostring(FLAMETHROWER), "the battle remembers its move")
  T.eq(mon.moves[1].id, FLAMETHROWER, "which it still has")
  G.reset(b)
  T.eq(G.shown(b, mon), nil, "once a battle")
  T.eq(G.markOf(b, mon), nil, "with no mark on its HP box")
  b = duel({ { CHARIZARD, 50, { FLAMETHROWER, SPLASH } } }, { { SNORLAX, 80, { SPLASH } } })
  hold(b, b.ally, "FIRIUM_Z")
  pick(b, b.ally)
  said = H.turn(b, 2, 1)
  T.check(not said:find("Z%-Power"), "a move of another type stays itself")
  local punch = duel({ { SNORLAX, 50, { 264 } } }, { { SNORLAX, 80, { SPLASH } } })
  hold(punch, punch.ally, "FIGHTINIUM_Z")
  local plain = H.turn(punch, 1, 1)
  T.check(plain:find("tightening its focus"), "Focus Punch tightens its focus (" .. plain .. ")")
  pick(punch, punch.ally)
  plain = H.turn(punch, 1, 1)
  T.check(plain:find("All%-Out Pummeling") and not plain:find("tightening"), "but not as a Z-Move (" .. plain .. ")")
  T.eq(G.shown(b, b.ally), "z", "and nothing is used up")
end

-- ------- the faster one's Z-Move belongs to its own turn: the next one has its power-up too
do
  local b = duel({ { ELECTRODE, 50, { QUICK, SPLASH } } }, { { SNORLAX, 80, { SPLASH } } })
  b.player.inventory[tostring(item.TERA_ORB)] = 1
  hold(b, b.ally, "NORMALIUM_Z")
  pick(b, b.ally)
  T.check(H.turn(b, 1, 1):find("Z%-Power.*SNORLAX used"), "it goes first")
  T.eq(G.shown(b, b.ally), "tera", "and can Terastallize the turn after")
end

-- ------- its place in the turn, sleep, and a crystal that went
do
  local b = duel({ { SNORLAX, 50, { QUICK } } }, { { ELECTRODE, 50, { SPLASH } } })
  hold(b, b.ally, "NORMALIUM_Z")
  T.check(H.turn(b, 1, 1):find("SNORLAX used.*ELECTRODE used"), "Quick Attack goes first")
  b.foe.hp = b.foe.maxHp
  pick(b, b.ally)
  local said = H.turn(b, 1, 1)
  T.check(said:find("ELECTRODE used.*SNORLAX used Breakneck Blitz"), "its Z-Move doesn't (" .. said .. ")")
  b = duel({ { CHARIZARD, 50, { FLAMETHROWER } } }, { { SNORLAX, 80, { SPLASH } } })
  hold(b, b.ally, "FIRIUM_Z")
  b.ally.status, b.ally.sleep = "sleep", 3
  pick(b, b.ally)
  said = H.turn(b, 1, 1)
  T.check(not said:find("Z%-Power"), "one that sleeps doesn't (" .. said .. ")")
  b.ally.status, b.ally.sleep = nil, nil
  G.reset(b)
  T.eq(G.shown(b, b.ally), "z", "and can later")
end

-- ------- through Protect
do
  local b = duel({ { CHARIZARD, 50, { FLAMETHROWER, SPLASH } } }, { { SNORLAX, 80, { PROTECT, SPLASH } } })
  hold(b, b.ally, "FIRIUM_Z")
  local full = b.foe.maxHp
  T.check(H.turn(b, 1, 1):find("protected itself"), "Protect holds off Flamethrower")
  T.eq(b.foe.hp, full, "wholly")
  H.turn(b, 2, 2)
  pick(b, b.ally)
  local said = H.turn(b, 1, 1)
  T.check(said:find("couldn’t fully protect itself and got hurt!", 1, true), "but not a Z-Move (" .. said .. ")")
  local through = full - b.foe.hp
  b = duel({ { CHARIZARD, 50, { FLAMETHROWER } } }, { { SNORLAX, 80, { SPLASH } } })
  hold(b, b.ally, "FIRIUM_Z")
  pick(b, b.ally)
  H.turn(b, 1, 1)
  local whole = b.foe.maxHp - b.foe.hp
  T.check(through > whole / 5 and through < whole / 3, "for a quarter (" .. through .. " of " .. whole .. ")")
end

-- ------- what calls or copies a move
do
  local Moves = require("src.core.game4.battle.Moves")
  local got
  for _, n in pairs(Z) do if not Moves.noMetronome[n] or not Moves.noMimic[n] then got = n end end
  T.eq(got, nil, "Metronome never comes up with one")
  T.check(Moves.noMetronome[588] and not Moves.noMetronome[585], "nor with King's Shield, but Moonblast it can")
  local COPYCAT, SKETCH, ENCORE = 383, 166, 227
  local b = duel({ { ELECTRODE, 60, { 33 } } }, { { SNORLAX, 90, { COPYCAT, SKETCH, ENCORE } } })
  hold(b, b.ally, "NORMALIUM_Z")
  pick(b, b.ally)
  local said = H.turn(b, 1, 1)
  T.check(said:find("Breakneck Blitz") and said:find("Copycat!.*failed"), "Copycat fails after one (" .. said .. ")")
  T.eq(b.ally.volatile.shown, 33, "Sketch would see Tackle")
  T.check(H.turn(b, 1, 3):find("encore"), "and Encore")
  T.check(H.turn(b, 1, 3):find("used Tackle"), "holds it to Tackle")
end

-- ------- status moves
do
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.ally, "NORMALIUM_Z")
  local pp = b.ally.pp[tostring(SPLASH)]
  pick(b, b.ally)
  T.eq(hub.on.labels(b, b.ally)[1].name, "Z-" .. b.ally.moves[1].name, "Z-Splash in the menu")
  local said = H.turn(b, 1, 1)
  T.eq(b.ally.stages.attack, 3, "Attack by three")
  T.check(said:find("Z%-Power! | SNORLAX boosted its Attack drastically using its Z%-Power! | SNORLAX unleashed its full force Z%-Move! | SNORLAX used"),
    "then the move (" .. said .. ")")
  T.eq(b.ally.pp[tostring(SPLASH)], pp - 1, "for one PP")
  b = duel({ { GENGAR, 50, { CURSE, SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.ally, "GHOSTIUM_Z")
  b.ally.hp = 10
  if G.shown(b, b.ally) then
    G.toggle(b, b.ally)
    said = H.turn(b, 1, 1)
    T.check(said:find("restored its HP using its Z%-Power"), "a Ghost's Curse heals it first (" .. said .. ")")
  end
  b = duel({ { RATICATE, 50, { MEMENTO } }, { SNORLAX, 50, { SPLASH } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.ally, "DARKINIUM_Z")
  b.player.party[2].hp = 5
  pick(b, b.ally)
  said = H.turn(b, 1, 1)
  T.eq(b.ally.species, SNORLAX, "after a Z-Memento the next one comes")
  if b.ally.hp ~= b.ally.maxHp then said = said .. " || " .. H.turn(b, 1, 1) end
  T.eq(b.ally.hp, b.ally.maxHp, "healed (" .. said .. ")")
end

-- ------- moves of their own, and Ultra Burst
do
  local LELE, KOMMO, DUSK = slotOf("TAPU_LELE"), slotOf("KOMMO_O"), slotOf("NECROZMA_DUSK")
  local b = duel({ { LELE, 50, { 717 } } }, { { SNORLAX, 90, { SPLASH } } })
  hold(b, b.ally, "TAPUNIUM_Z")
  pick(b, b.ally)
  local said = H.turn(b, 1, 1)
  T.eq(b.foe.hp, b.foe.maxHp - math.floor(b.foe.maxHp * 3 / 4), "Guardian of Alola: three quarters (" .. said .. ")")
  b = duel({ { slotOf("EEVEE"), 50, { 387 } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.ally, "EEVIUM_Z")
  pick(b, b.ally)
  H.turn(b, 1, 1)
  local s = b.ally.stages
  T.eq(table.concat({ s.attack or 0, s.defense or 0, s.specialAttack or 0, s.specialDefense or 0, s.speed or 0 }, " "), "2 2 2 2 2", "Extreme Evoboost")
  b = duel({ { 151, 50, { 94 } } }, { { SNORLAX, 50, { SPLASH } } })
  hold(b, b.ally, "MEWNIUM_Z")
  pick(b, b.ally)
  H.turn(b, 1, 1)
  T.eq(b.field.ndxTerrain and b.field.ndxTerrain.kind, "PSYCHIC", "Genesis Supernova leaves Psychic Terrain")
  -- both foes
  b = duel({ { KOMMO, 50, { 691 } }, { RATICATE, 50, { SPLASH } } }, { { SNORLAX, 80, { SPLASH } }, { SNORLAX, 80, { SPLASH } } }, { double = true })
  hold(b, b.allies[1], "KOMMONIUM_Z")
  b._decide = function(_, m) return { user = m, move = m.moves[1] } end
  pick(b, b.allies[1])
  b.said = {}
  b:_act(b.ally.moves[1], b.foes[1])
  b:_act(b.ally.moves[1], b.foes[1])
  T.check(H.rest(b), "the turn ends")
  T.check(b.foes[1].hp < b.foes[1].maxHp and b.foes[2].hp < b.foes[2].maxHp, "Clangorous Soulblaze hits both")
  T.eq(b.allies[1].stages.attack, 1, "and raises its stats once (" .. table.concat(b.said, " | ") .. ")")
  local _, times = table.concat(b.said, " | "):gsub("surrounded itself", "")
  T.eq(times, 1, "told once")
  -- Necrozma
  b = duel({ { DUSK, 50, { 722, SPLASH } } }, { { SNORLAX, 90, { SPLASH } } })
  hold(b, b.ally, "ULTRANECROZIUM_Z")
  pick(b, b.ally, "ultra")
  said = H.turn(b, 2, 1)
  T.eq(b.ally.species, slotOf("NECROZMA_ULTRA"), "Ultra Burst")
  T.check(said:find("^Bright light is about to burst out of .-! | .- regained its true power through Ultra Burst!"), "its words (" .. said .. ")")
  T.eq(G.markOf(b, b.ally), "ultra", "its mark")
  pick(b, b.ally)
  T.eq(hub.on.labels(b, b.ally)[1].name, "Burns the Sky", "then its Z-Move")
  said = H.turn(b, 1, 1)
  T.check(said:find("used Light That Burns the Sky"), "the next turn (" .. said .. ")")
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
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { GENGAR, 50, { 247 } } })
  hold(b, b.foe, "GHOSTIUM_Z")
  local said = H.turn(b, 1, 1)
  T.check(not said:find("Z%-Power"), "not where it would do nothing (" .. said .. ")")
  b = duel({ { CHARIZARD, 80, { SPLASH } } }, { { GENGAR, 50, { 247 } } })
  hold(b, b.foe, "GHOSTIUM_Z")
  said = H.turn(b, 1, 1)
  T.check(said:find("The foe’s GENGAR surrounded itself with its Z-Power!", 1, true) and said:find("used Never-Ending Nightmare", 1, true), "else as soon as it can (" .. said .. ")")
  T.check(not H.turn(b, 1, 1):find("Z%-Power"), "once")
  G.setPlanner(nil)
end

H.close(game)
T.finish("national_dex_gen3 Z-Moves " .. game.version)
