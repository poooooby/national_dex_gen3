-- Standalone: luajit mods/national_dex_gen3/tests/gimmicks_test.lua [game] (from the gen1recomp root;
-- FireRed by default, needs that cart imported).
--
-- Mega Evolution, Primal Reversion and Ultra Burst in a Gen 3 battle (src/gimmicks/gen3.lua): the
-- items, who may, the move menu's pick marking the action, the change as an action of its own
-- before the first move, the form on the battler only (never the saved Pokemon), the turn in the
-- new Speed's order, once a battle, Primal Reversion on coming in, and the battles that keep the
-- game's own rules. The cut-in's timelines are checked to play through.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
data.gen3Items = require("src.core.game3.items_data")

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })

local session = { version = GAME, party = {} }
local Runtime = require("src.core.game3.runtime")
Runtime.getSession = function() return session end
run.loader.events:emit("game.ready", {})

local ItemsData = require("src.core.game3.items_data")
local Pokemon = require("src.core.game3.pokemon")
local State = require("src.core.game3.battle.state")
local Adapter = require("src.core.game3.battle.adapter")
local Engine = require("src.core.game3.battle.engine")
local Commands = require("src.core.game3.battle.commands")
local Battle = require("src.core.game3.battle")
local Ab = require("src.core.game3.battle.abilities")
ItemsData.applyProfile(GAME)

local gdata = H.module("data/gimmicks.lua")
-- (the copy main.lua installed)
local G = run.loader.exports.national_dex_gen3._gimmicks
T.check(G ~= nil, "the battle gimmicks loaded")
local hub = rawget(Engine, "__ndxGimmicks")
T.check(type(hub) == "table" and hub.action ~= nil, "the battle's wraps are in")
-- (each item's number in this game: ours, or the game's own of that name - the Red and Blue Orbs are
-- in some carts' item lists already)
local itemOf = {}
for _, it in ipairs(gdata.items) do itemOf[it.id] = ItemsData.toNumericId(it.id) or it.index end

-- ------------------------------------------------------------------ items
T.eq(ItemsData.toNumericId("MEGA_RING"), 1700, "the Mega Ring is item 1700")
T.eq(ItemsData.toNumericId("VENUSAURITE"), itemOf.VENUSAURITE, "Venusaurite is registered")
T.check(ItemsData.toNumericId("RED_ORB") ~= nil, "the Red Orb is an item (ours or the game's: " .. tostring(itemOf.RED_ORB) .. ")")
T.eq(ItemsData.toNumericId("TERA_ORB"), 1702, "the Tera Orb is item 1702")
for _, orb in ipairs({ "RED_ORB", "BLUE_ORB" }) do
  local pocket = ItemsData.pocketOf(ItemsData.toNumericId(orb))
  T.check(pocket ~= nil and pocket ~= "KEY_ITEMS" and pocket ~= 5, orb .. " can be held (pocket " .. tostring(pocket) .. ")")
end

-- ------------------------------------------------------------------ a battle
local function mon(id, extra)
  local slot = Pokemon.speciesFromName(id)
  local m = { species = slot, speciesId = slot, level = 50, personality = 8, otId = 1, nickname = "",
    ivs = { hp = 31, atk = 31, def = 31, spe = 31, spa = 31, spd = 31 },
    evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 }, moves = { 33 }, pp = { 35 }, maxPp = { 35 } }
  for k, v in pairs(extra or {}) do m[k] = v end
  Pokemon.applyStats(m)
  m.hp = m.hp or m.maxHp
  return m
end
local function battle(party, foe, opts)
  local o = { wild = true, playerParty = party, foeMon = foe }
  for k, v in pairs(opts or {}) do o[k] = v end
  Battle._st = nil
  local st = State.new(o)
  st.turn = 1
  st.playerName = "RED"
  local said = {}
  local ad = Adapter.new(st, function(text) said[#said + 1] = text end)
  Battle._adapter, Battle._st = ad, st
  if hub.reset then hub.reset() end
  return st, ad, said
end

-- the turn as the battle runs it: the menu's pick, the plan, each row resolved in order
local function turn(st, ad, playerAct, enemyAct)
  local actions = Engine.planTurnFromActions(st, ad, playerAct, enemyAct)
  Battle._actions, Battle._actionI = actions, 1
  local ran = {}
  while true do
    local act = actions[Battle._actionI]
    if not act then break end
    Battle._actionI = Battle._actionI + 1
    ran[#ran + 1] = act
    local out = {}
    Engine.resolveMove(act.user, act.target, act.move, act.slot, ad, st, out)
    act.out = out
    if st.over then break end
  end
  return actions, ran
end
-- an action's words as one line (the box's breaks taken out: they fall by each cart's font)
local function words(out) return (table.concat(out, " "):gsub("\\p", " "):gsub("\n", " ")) end
local function fight(st) return Commands.playerAction(st, 1, 1) end
local function foeMove(st) return { kind = "move", user = st.enemy, target = st.player, move = 33, slot = 1 } end

local MEGA_VENUSAUR = Pokemon.speciesFromName("VENUSAUR_MEGA")
T.check(MEGA_VENUSAUR and MEGA_VENUSAUR >= 1310, "Mega Venusaur has a slot of its own (" .. tostring(MEGA_VENUSAUR) .. ")")

-- no Mega Ring: nothing offered
G.testKeys({})
local venu = mon("VENUSAUR", { item = itemOf.VENUSAURITE })
local st, ad, said = battle({ venu }, mon("PIDGEY"))
T.eq(G.can(st, st.player, "mega"), nil, "no Mega Ring, no Mega Evolution")
G.testKeys({ MEGA_RING = true })
local row, slot = G.can(st, st.player, "mega")
T.eq(slot, MEGA_VENUSAUR, "with the Mega Ring and Venusaurite: Mega Venusaur")
T.eq(G.offer(st, st.player), "mega", "the button offers Mega Evolution")
T.eq(G.can(st, st.player, "ultra"), nil, "(and no Ultra Burst)")

-- the move menu's button: R picks it and puts it back, a tap on it too (a tap off it is the game's)
do
  local BUi = require("src.core.game3.battle.ui")
  local uhub = rawget(BUi, "__ndxGimmickUi")
  local U = uhub and uhub.U
  T.check(U ~= nil, "the move menu's button is in")
  if U then
    local oldSt, oldMode = BUi._st, BUi._mode
    BUi._st, BUi._mode = st, "moves"
    T.eq(U.shown(), "mega", "the button shows in the move menu")
    local R = { wasPressed = function(_, k) return k == "r" end }
    T.eq(BUi.handleInput(R), true, "R is the button's")
    T.eq(G.selected(st.player), "mega", "R picked Mega Evolution")
    BUi.handleInput(R)
    T.eq(G.selected(st.player), nil, "R again put it back")
    local fake = { features = { uiMap = true }, isActive = function() return true end,
      uiMap = function() return { x = 10, y = 20, sx = 4, sy = 4 } end }
    U._state.view = function() return fake end
    local passed = 0
    local function nxt() passed = passed + 1 return false end
    local B = U.BUTTON
    T.eq(U.pointer(nxt, nil, { phase = "pressed", x = 10 + (B.x + 4) * 4, y = 20 + (B.y + 4) * 4 }), true, "a tap on the button")
    T.eq(G.selected(st.player), "mega", "picked it")
    U.pointer(nxt, nil, { phase = "pressed", x = 10 + 200 * 4, y = 20 + 20 * 4 })
    T.eq(passed, 1, "a tap off it goes on to the game")
    T.eq(G.selected(st.player), "mega", "(and leaves the pick)")
    G.select(st, st.player, nil)
    -- (what the move menu asks every frame makes no garbage: the Mega Ring really in the Bag)
    local Bag = require("src.core.game3.bag")
    session.bag = Bag.new()
    Bag.add(session.bag, ItemsData.toNumericId("MEGA_RING"), 1)
    G.testKeys(nil)
    T.eq(U.shown(), "mega", "(the Mega Ring from the Bag)")
    for _ = 1, 20 do U.shown() end
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 1000 do U.shown() end
    local grew = (collectgarbage("count") - before) * 1024
    collectgarbage("restart")
    -- (a table or a string is 30-40 bytes and up; under 16 a frame is the JIT's own noise)
    T.check(grew < 16 * 1000, ("the button's check, 1000 frames: %.0f bytes"):format(grew))
    G.testKeys({ MEGA_RING = true })
    session.bag = nil
    U._state.view = function() return nil end
    BUi._mode = "menu"
    T.eq(U.shown(), nil, "no button outside the move menu")
    BUi._st, BUi._mode = oldSt, oldMode
  end
end

-- the pick marks the action; the plan puts the change before the first move
T.eq(G.select(st, st.player, "mega"), "mega", "picked")
local act = fight(st)
T.eq(act.ndxGimmick, "mega", "the chosen move is marked")
local before = { species = venu.species, ability = st.player.ability, type1 = st.player.type1, type2 = st.player.type2 }
local actions, ran = turn(st, ad, act, foeMove(st))
T.eq(ran[1].ndxGimmick, "mega", "the change is the turn's first action")
T.eq(ran[1].move, G.MARK, "(a row of its own)")
T.eq(st.player.species, MEGA_VENUSAUR, "the battler is Mega Venusaur")
T.check(st.player.ability ~= before.ability, "with Mega Venusaur's ability (" .. tostring(st.player.ability) .. ")")
T.check(st.player.__ndxStat and st.player.__ndxStat.defense > (venu.defense or 0), "and its stats (Defense "
  .. tostring(venu.defense) .. " -> " .. tostring(st.player.__ndxStat and st.player.__ndxStat.defense) .. ")")
T.eq(venu.species, before.species, "the party's Venusaur is still Venusaur")
local lines = words(ran[1].out)
T.check(lines:find("Venusaurite", 1, true) or lines:find("VENUSAURITE", 1, true), "its line names the stone (" .. lines .. ")")
T.check(lines:find("Mega Evolved", 1, true) ~= nil, "and says it Mega Evolved")
T.check(lines:find("MEGA VENUSAUR", 1, true) ~= nil, "into MEGA VENUSAUR")
T.eq(G.selected(st.player), nil, "the pick is spent")
T.eq(G.can(st, st.player, "mega"), nil, "once a battle")
T.eq(G.markOf(st.player), "mega", "its HP box marks a Mega")
T.eq(G.markOf(st.enemy), nil, "(the foe's none)")
-- the next turn: no second Mega, and the move goes on as Mega Venusaur
st.turn = 2
G.select(st, st.player, "mega")
T.eq(G.selected(st.player), nil, "it cannot be picked again")
-- a form held for the battle: back on if it comes in again, never on the Pokemon
local again = State.makeBattler(venu, "player", { st = st, partyIndex = 1 })
T.eq(again.species, MEGA_VENUSAUR, "switched out and back in, it is still Mega Venusaur")
T.eq(again.ability, st.player.ability, "(its Mega ability too)")
-- one change a Pokemon a battle: back in after a switch, the Mega can't Terastallize too
do
  G.testKeys({ MEGA_RING = true, TERA_ORB = true })
  local stC = battle({ mon("VENUSAUR") }, mon("PIDGEY"))
  T.check(G.can(stC, stC.player, "tera") ~= nil, "(a Venusaur that has not changed may Terastallize)")
  T.eq(G.can(st, again, "tera"), nil, "a Mega back in after a switch can't Terastallize too")
  T.eq(G.changedOf(st, again), "mega", "(what it has become is remembered)")
  G.testKeys({ MEGA_RING = true })
end
-- the key items by their number in the running game (another mod's of the same id, if it kept the slot)
do
  local was = G._state.itemIndex
  G._state.itemIndex = function(id) if id == "MEGA_RING" then return 1234 end end
  T.eq(G.liveIndex({ id = "MEGA_RING", index = 1700 }), 1234, "the Mega Ring looked for by the game's own number")
  T.eq(G.liveIndex({ id = "Z_RING", index = 1701 }), 1701, "(ours when the game has no other)")
  G._state.itemIndex = was
end
local st2 = battle({ venu }, mon("PIDGEY"))
T.eq(st2.player.species, venu.species, "the next battle starts from Venusaur")

-- ------------------------------------------------------------------ Speed: the order follows the Mega
-- Beedrill (Speed 75) is slower than Jolteon (130); Mega Beedrill (145) is faster
local bee = mon("BEEDRILL", { item = itemOf.BEEDRILLITE })
st, ad = battle({ bee }, mon("JOLTEON"))
T.check(st.player.mon.speed < st.enemy.mon.speed, "Beedrill is slower than Jolteon")
G.select(st, st.player, "mega")
actions, ran = turn(st, ad, fight(st), foeMove(st))
T.eq(ran[1].ndxGimmick, "mega", "Beedrill Mega Evolves first")
T.eq(ran[2].user, st.player, "then, faster, Mega Beedrill moves before Jolteon")

-- ------------------------------------------------------------------ Mega Rayquaza: Dragon Ascent
local DRAGON_ASCENT = H.moveIndex and H.moveIndex(620) or nil
if not DRAGON_ASCENT then
  for _, r in ipairs(H.module("data/moves.lua")) do if r.api == 620 then DRAGON_ASCENT = r.index end end
end
local ray = mon("RAYQUAZA", { moves = { 33, DRAGON_ASCENT }, pp = { 35, 5 }, maxPp = { 35, 5 } })
st, ad = battle({ ray }, mon("PIDGEY"))
local _, rslot = G.can(st, st.player, "mega")
T.eq(rslot, Pokemon.speciesFromName("RAYQUAZA_MEGA"), "Rayquaza knowing Dragon Ascent can Mega Evolve")
G.select(st, st.player, "mega")
actions, ran = turn(st, ad, fight(st), foeMove(st))
T.check(words(ran[1].out):find("fervent wish", 1, true) ~= nil, "with its own line")

-- ------------------------------------------------------------------ Ultra Burst
G.testKeys({ Z_RING = true })
local dusk = mon("NECROZMA_DUSK", { item = itemOf.ULTRANECROZIUM_Z })
st, ad = battle({ dusk }, mon("PIDGEY"))
local _, uslot = G.can(st, st.player, "ultra")
T.eq(uslot, Pokemon.speciesFromName("NECROZMA_ULTRA"), "Dusk Mane Necrozma with Ultranecrozium Z: Ultra Burst")
T.eq(G.offer(st, st.player), "ultra", "the button offers it")
G.select(st, st.player, "ultra")
actions, ran = turn(st, ad, fight(st), foeMove(st))
T.eq(st.player.species, uslot, "it is Ultra Necrozma")
T.check(words(ran[1].out):find("Ultra Burst", 1, true) ~= nil, "with its line (" .. words(ran[1].out) .. ")")
G.testKeys({ MEGA_RING = true })

-- ------------------------------------------------------------------ Primal Reversion
local groudon = mon("GROUDON", { item = itemOf.RED_ORB })
st, ad, said = battle({ groudon }, mon("PIDGEY"))
Ab.switchIn(ad, st.player)
T.eq(st.player.species, Pokemon.speciesFromName("GROUDON_PRIMAL"), "Groudon holding the Red Orb comes in as Primal Groudon")
T.eq(groudon.species, Pokemon.speciesFromName("GROUDON"), "(not on the Pokemon)")
local lateHub = rawget(Pokemon, "__ndxLateForms")
T.eq(lateHub and lateHub.baseOf[Pokemon.speciesFromName("GROUDON_PRIMAL")], Pokemon.speciesFromName("GROUDON"),
  "a sprite pack without Primal Groudon draws Groudon (a form of the game's own species)")
local kyogre = mon("KYOGRE", { item = itemOf.BLUE_ORB })
st, ad = battle({ kyogre }, mon("PIDGEY"))
Ab.switchIn(ad, st.player)
T.eq(st.player.species, Pokemon.speciesFromName("KYOGRE_PRIMAL"), "Kyogre with the Blue Orb: Primal Kyogre")
local plain = mon("GROUDON", { item = itemOf.BLUE_ORB })
st, ad = battle({ plain }, mon("PIDGEY"))
Ab.switchIn(ad, st.player)
T.eq(st.player.species, Pokemon.speciesFromName("GROUDON"), "Groudon with the wrong orb stays Groudon")

-- ------------------------------------------------------------------ Z-Moves
do
  local Moves = require("src.core.game3.battle.moves")
  local idxOf = {}
  for _, r in ipairs(H.module("data/moves.lua")) do if r.api then idxOf[r.api] = r.index end end
  local INFERNO = idxOf[640]
  T.check(INFERNO ~= nil, "Inferno Overdrive is a move here (" .. tostring(INFERNO) .. ")")
  local function charm(extra)
    local o = { item = itemOf.FIRIUM_Z, moves = { 52, 33 }, pp = { 25, 35 }, maxPp = { 25, 35 } }
    for k, v in pairs(extra or {}) do o[k] = v end
    return mon("CHARMANDER", o)
  end
  local function chansey() return mon("CHANSEY", { level = 100 }) end
  G.testKeys({})
  st, ad = battle({ charm() }, chansey())
  T.eq(G.can(st, st.player, "z"), nil, "no Z-Ring, no Z-Moves")
  G.testKeys({ Z_RING = true })
  local v = G.can(st, st.player, "z")
  T.check(v and v.any, "with the Z-Ring and Firium Z: Z-Power")
  T.eq(G.offer(st, st.player), "z", "the button offers it")
  T.eq(v and v.idx[1], INFERNO, "Ember's Z-Move is Inferno Overdrive")
  T.eq(v and v.z[1] and v.z[1].power, 100, "at 100 power (Ember's 40)")
  T.eq(v and v.z[2], false, "Tackle has none with a Firium Z")
  T.eq(v and v.label[2], "-", "the menu shows it as -")
  local card = G.zCard(st.player, 1)
  T.eq(card and card.name, "Inferno Overdrive", "OmniUI's card: the Z-Move's whole name")
  T.eq(card and card.power, 100, "(its power; " .. tostring(card and card.desc) .. ")")
  T.eq(G.zCard(st.player, 2) and G.zCard(st.player, 2).name, "-", "(and - for Tackle)")

  -- the menu: the Z-Moves swapped in for its draw, the pick on the Pokemon's own move
  G.select(st, st.player, "z")
  local own = st.player.mon.moves[1]
  T.check(G.zSwapIn(st.player), "the move menu shows the Z-Moves")
  T.eq(st.player.mon.moves[1], INFERNO, "(Inferno Overdrive in Ember's place)")
  T.eq(G.zLabel(33), "-", "Tackle labelled -")
  local act = fight(st)
  G.zSwapOut(st.player)
  T.eq(st.player.mon.moves[1], own, "and Ember back after")
  T.eq(act.move, INFERNO, "the action is Inferno Overdrive")
  T.eq(act.ndxZ and act.ndxZ.base, 52, "on Ember's slot")

  -- the turn: the words, the power, Ember's PP, once a battle
  local hp0 = st.enemy.mon.hp
  actions, ran = turn(st, ad, act, foeMove(st))
  local mine
  for _, r in ipairs(ran) do if r.user == st.player then mine = r end end
  local line = mine and words(mine.out) or ""
  T.check(line:find("surrounded itself with its Z-Power", 1, true) ~= nil, "it surrounds itself with its Z-Power (" .. line .. ")")
  T.check(line:find("unleashed its full force Z-Move", 1, true) ~= nil, "and unleashes its full force Z-Move")
  T.check(line:find("INFERNO DRV", 1, true) ~= nil or line:find("Inferno", 1, true) ~= nil, "and uses Inferno Overdrive")
  local zLost = hp0 - st.enemy.mon.hp
  T.eq(st.player.mon.pp[1], 24, "Ember's PP pays for it")
  T.eq(st.player.lastMove, 52, "after it, the battle remembers Ember (Mimic, Encore, Disable)")
  T.eq(st.player.expLastPrinted, 52, "(and Sketch copies Ember, never the Z-Move)")
  T.eq(G.can(st, st.player, "z"), nil, "once a battle")
  local q = G._state.queue[G._state.seq]
  T.eq(q and q.spec and q.spec.zmove, "INFERNO_OVERDRIVE", "the cut-in shows the Z-Move's title")
  -- the same Ember without Z-Power
  st, ad = battle({ charm() }, chansey())
  hp0 = st.enemy.mon.hp
  turn(st, ad, fight(st), foeMove(st))
  local eLost = hp0 - st.enemy.mon.hp
  T.check(zLost > eLost * 1.7, ("the Z-Move hits far harder than Ember (%d vs %d)"):format(zLost, eLost))

  -- through Protect, for a quarter
  st, ad = battle({ charm() }, chansey())
  G.select(st, st.player, "z")
  hp0 = st.enemy.mon.hp
  actions, ran = turn(st, ad, fight(st), { kind = "move", user = st.enemy, target = st.enemy, move = 182, slot = 1 })
  local pLost = hp0 - st.enemy.mon.hp
  for _, r in ipairs(ran) do if r.user == st.player then mine = r end end
  line = mine and words(mine.out) or ""
  T.check(pLost > 0 and pLost < zLost * 0.5, ("through Protect for a quarter (%d of about %d)"):format(pLost, zLost))
  T.check(line:find("couldn't fully protect", 1, true) ~= nil, "and says so (" .. line .. ")")

  -- a status move's Z-Power: Z-Tail Whip raises the user's Attack first
  st, ad = battle({ mon("RATTATA", { item = itemOf.NORMALIUM_Z, moves = { 39 }, pp = { 30 }, maxPp = { 30 } }) }, chansey())
  v = G.can(st, st.player, "z")
  T.check(v and v.z[1] and v.z[1].status ~= nil, "Tail Whip has a Z-Power effect with a Normalium Z")
  T.check(v and tostring(v.label[1]):sub(1, 2) == "Z-", "the menu calls it " .. tostring(v and v.label[1]))
  T.eq(v and v.idx[1], 39, "(it is still Tail Whip)")
  card = G.zCard(st.player, 1)
  T.check(card and tostring(card.desc):find("^Z%-Power first raises its Attack%.") ~= nil,
    "its OmniUI card says what Z-Power does (" .. tostring(card and card.desc) .. ")")
  G.select(st, st.player, "z")
  actions, ran = turn(st, ad, fight(st), foeMove(st))
  for _, r in ipairs(ran) do if r.user == st.player then mine = r end end
  line = mine and words(mine.out) or ""
  T.eq(st.player.stages.attack, 1, "Z-Tail Whip: Attack +1")
  T.check(line:find("boosted its Attack using its Z-Power", 1, true) ~= nil, "with its line (" .. line .. ")")
  T.eq(st.enemy.stages.defense, -1, "then Tail Whip itself")

  -- Memento's: the next Pokemon in is healed
  st, ad = battle({ charm() }, chansey())
  st.__ndxZHeal = { player = true }
  st.player.mon.hp = 1
  local healed = {}
  ad._say = function(t) healed[#healed + 1] = t end
  hub.healIn(ad, st.player)
  T.eq(st.player.mon.hp, st.player.mon.maxHp, "the Z-Power heals the Pokemon that comes in after Z-Memento")
  T.check(words(healed):find("The Z-Power healed", 1, true) ~= nil, "with its line")

  -- a signature Z-Move: Pikachu, Pikanium Z and Volt Tackle
  st, ad = battle({ mon("PIKACHU", { item = itemOf.PIKANIUM_Z, moves = { 344 }, pp = { 15 }, maxPp = { 15 } }) }, chansey())
  v = G.can(st, st.player, "z")
  T.eq(v and v.z[1] and v.z[1].id, "CATASTROPIKA", "Pikachu's Volt Tackle with Pikanium Z: Catastropika")
  T.eq(v and v.idx[1], idxOf[658], "(its own move)")
  st, ad = battle({ mon("RAICHU", { item = itemOf.PIKANIUM_Z, moves = { 344 }, pp = { 15 }, maxPp = { 15 } }) }, chansey())
  T.eq(G.can(st, st.player, "z"), nil, "Raichu can't")

  -- Ultra Burst, then (another turn) Ultra Necrozma's own Z-Move
  local dusk2 = mon("NECROZMA_DUSK", { item = itemOf.ULTRANECROZIUM_Z, moves = { idxOf[722] }, pp = { 5 }, maxPp = { 5 } })
  st, ad = battle({ dusk2 }, chansey())
  T.eq(G.offer(st, st.player), "ultra", "Dusk Mane Necrozma knowing Photon Geyser: Ultra Burst first")
  T.eq(G.can(st, st.player, "z"), nil, "(no Z-Move before it bursts)")
  G.select(st, st.player, "ultra")
  turn(st, ad, fight(st), foeMove(st))
  T.eq(G.can(st, st.player, "z"), nil, "nor the turn it bursts")
  -- (the game counts the next turn only once its moves are chosen: the menu still sees this one)
  local phase = Battle._phase
  Battle._phase = "command"
  v = G.can(st, st.player, "z")
  Battle._phase = phase
  T.eq(v and v.z[1] and v.z[1].id, "LIGHT_THAT_BURNS_THE_SKY", "then Photon Geyser: Light That Burns the Sky")
  do
    local split = rawget(require("src.core.game3.battle.types"), "__ndxSplit")
    local was = split and split.enabled
    if split then split.enabled = function() return true end end
    local hp = st.enemy.mon.hp
    G.select(st, st.player, "z")
    local okT, errT = pcall(turn, st, ad, fight(st), foeMove(st))
    if split then split.enabled = was end
    T.check(okT, "it strikes (Move Split on: its class by the higher stat) " .. tostring(errT or ""))
    T.check(st.enemy.mon.hp < hp, ("and hits (%d -> %d)"):format(hp, st.enemy.mon.hp))
  end

  -- a double battle: both of the player's picked Z-Power, each place has its own
  do
    Battle._st = nil
    local ds = State.new({ wild = false, double = true, playerParty = { charm(), charm() },
      foeParty = { chansey(), chansey() } })
    ds.turn, ds.playerName = 1, "RED"
    local dad = Adapter.new(ds, function() end)
    Battle._adapter, Battle._st = dad, ds
    if hub.reset then hub.reset() end
    local chosen = {}
    for _, id in ipairs({ 0, 2 }) do
      G.select(ds, ds.battlers[id], "z")
      chosen[id] = Commands.playerAction(ds, 1, 1, id, 1)
    end
    chosen[1] = { kind = "move", move = 33, slot = 1, target = 0 }
    chosen[3] = { kind = "move", move = 33, slot = 1, target = 2 }
    local acts = Engine.planTurnActions(ds, dad, chosen)
    local zs, base = 0, 0
    for _, a in ipairs(acts) do
      if a.battler == 0 or a.battler == 2 then
        if a.ndxZ and a.move == INFERNO then zs = zs + 1 elseif a.move == 52 then base = base + 1 end
      end
    end
    T.eq(zs, 2, "doubles: a Z-Move for each of the player's places")
    T.eq(base, 0, "(neither uses Ember as it is)")
  end

  -- Move Split on: the Z-Move takes its move's class (Fire Punch: physical, though Fire is special
  -- in Gen 3), lent for the one use only
  do
    local Types = require("src.core.game3.battle.types")
    local split = rawget(Types, "__ndxSplit")
    T.check(split ~= nil, "Move Split's hub is in")
    if split then
      local was = split.enabled
      split.enabled = function() return true end
      st, ad = battle({ charm({ moves = { 7 }, pp = { 15 }, maxPp = { 15 } }) }, chansey())
      v = G.can(st, st.player, "z")
      T.eq(v and v.z[1] and v.z[1].category, "physical", "Move Split: Fire Punch's Z-Move is physical")
      local seen
      local calc = require("src.core.game3.battle.damage").calc
      require("src.core.game3.battle.damage").calc = function(a, d, m, o, ...)
        if a == st.player then seen = split.categoryOf(INFERNO, st) end
        return calc(a, d, m, o, ...)
      end
      G.select(st, st.player, "z")
      turn(st, ad, fight(st), foeMove(st))
      require("src.core.game3.battle.damage").calc = calc
      T.eq(seen, "physical", "and strikes as one")
      T.eq(split.classes[INFERNO], nil, "(the class put back after)")
      split.enabled = was
    end
  end

  -- never with a link
  st = battle({ charm() }, chansey())
  st.link = true
  T.eq(G.can(st, st.player, "z"), nil, "no Z-Moves in a link battle")
  G.testKeys({ MEGA_RING = true })
end

-- ------------------------------------------------------------------ Terastallization
do
  local Types = require("src.core.game3.battle.types")
  local Damage = require("src.core.game3.battle.damage")
  local idxOf = {}
  for _, r in ipairs(H.module("data/moves.lua")) do if r.api then idxOf[r.api] = r.index end end
  local TERA_BLAST = idxOf[851]
  local FIRE, WATER = Types.ID.FIRE, Types.ID.WATER
  local function charm(extra)
    local o = { moves = { 52, 55, TERA_BLAST }, pp = { 25, 25, 10 }, maxPp = { 25, 25, 10 } }
    for k, v in pairs(extra or {}) do o[k] = v end
    return mon("CHARMANDER", o)
  end
  local function chansey() return mon("CHANSEY", { level = 100 }) end
  local FIXED = { noRandom = true, noCrit = true }
  -- (against a weak Pokemon: big numbers, so the rounding hardly shows in the ratios)
  local dummy = State.makeBattler(mon("MACHOP", { level = 5 }), "enemy", {})
  local function dmg(st, move) return (Damage.calc(st.player, dummy, move, FIXED)) end

  G.testKeys({})
  st, ad = battle({ charm() }, chansey())
  T.eq(G.can(st, st.player, "tera"), nil, "no Tera Orb, no Terastallization")
  G.testKeys({ TERA_ORB = true })
  local row = G.can(st, st.player, "tera")
  T.eq(row and row.type, "FIRE", "with the Tera Orb: Charmander's Tera Type is Fire (its own type)")
  do
    -- (its types changed in battle, by Protean or Conversion: its Tera Type is still its Summary's)
    local stP = battle({ charm() }, chansey())
    stP.player.type1, stP.player.type2 = WATER, WATER
    local rowP = G.can(stP, stP.player, "tera")
    T.eq(rowP and rowP.type, "FIRE", "its types changed in battle, its Tera Type stays Fire")
    st, ad = battle({ charm() }, chansey())
  end
  T.eq(G.offer(st, st.player), "tera", "the button offers it")
  local U = rawget(require("src.core.game3.battle.ui"), "__ndxGimmickUi").U
  local BUi = require("src.core.game3.battle.ui")
  local oldSt, oldMode = BUi._st, BUi._mode
  BUi._st, BUi._mode = st, "moves"
  local k, on, tt = U.shown()
  T.check(k == "tera" and on == false and tt == "FIRE", "the button: unlit, with the Fire row to light (" .. tostring(tt) .. ")")
  BUi._st, BUi._mode = oldSt, oldMode

  local before = dmg(st, 52)
  G.select(st, st.player, "tera")
  actions, ran = turn(st, ad, fight(st), foeMove(st))
  T.eq(ran[1].ndxGimmick, "tera", "it Terastallizes before the first move")
  T.eq(st.player.__ndxTera, "FIRE", "it is Terastallized")
  local mk, mt = G.markOf(st.player)
  T.check(mk == "tera" and mt == "FIRE", "its HP box marks the Fire Tera Type")
  T.check(words(ran[1].out):find("Terastallized into the FIRE-type", 1, true) ~= nil, "with its line (" .. words(ran[1].out) .. ")")
  T.check(st.player.type1 == FIRE and st.player.type2 == FIRE, "Fire alone now")
  local after = dmg(st, 52)
  T.check(math.abs(after / before - 2 / 1.5) < 0.05, ("Ember: STAB 2 for a Tera Type it had (%d -> %d)"):format(before, after))
  do
    -- (every wrap inside the damage sees its Tera type, never ???: a Tera Flying is never grounded)
    local seenT
    hub.teraCalc(function(a)
      seenT = a.type1
      return 10, { stab = 1.5, moveType = FIRE, move = {}, typeFlags = {} }
    end, st.player, dummy, 52, {})
    T.eq(seenT, FIRE, "the damage's other wraps see its Fire type")
  end
  T.eq(G.can(st, st.player, "tera"), nil, "once a battle")
  -- back in after a switch: still Terastallized
  local again = State.makeBattler(st.player.mon, "player", { st = st, partyIndex = 1 })
  T.eq(again.__ndxTera, "FIRE", "still Terastallized when it comes back in")
  T.eq(st.player.mon.extra and st.player.mon.extra.national_dex_gen3 and st.player.mon.extra.national_dex_gen3.tera, nil,
    "(nothing on the Pokemon)")

  -- a Tera Type it did not have: Water; Ember keeps 1.5, Water Gun gains it at 60 power at least
  local wet = charm({ extra = { national_dex_gen3 = { teraType = "WATER" } } })
  st, ad = battle({ wet }, chansey())
  T.eq(G.can(st, st.player, "tera").type, "WATER", "a saved Tera Type: Water")
  local ember0, gun0 = dmg(st, 52), dmg(st, 55)
  G.select(st, st.player, "tera")
  turn(st, ad, fight(st), foeMove(st))
  T.check(st.player.type1 == WATER, "Water now")
  T.check(math.abs(dmg(st, 52) / ember0 - 1) < 0.05, "Ember: still 1.5 (an own type)")
  local seenPower
  local calc = Damage.calc
  Damage.calc = function(a, d, m, o, ...)
    local x, info = calc(a, d, m, o, ...)
    if a == st.player and info then seenPower = info.power end
    return x, info
  end
  local hp = st.enemy.mon.hp
  turn(st, ad, Commands.playerAction(st, 1, 2), foeMove(st))
  Damage.calc = calc
  T.eq(seenPower, 60, "Water Gun (40) hits at 60 power once Terastallized into Water")
  T.check(st.enemy.mon.hp < hp, "and hits")

  -- Tera Blast: the Tera Type's
  st, ad = battle({ charm() }, chansey())
  G.select(st, st.player, "tera")
  turn(st, ad, fight(st), foeMove(st))
  local seenType
  Damage.calc = function(a, d, m, o, ...)
    local x, info = calc(a, d, m, o, ...)
    if a == st.player and info then seenType = info.moveType end
    return x, info
  end
  turn(st, ad, Commands.playerAction(st, 1, 3), foeMove(st))
  Damage.calc = calc
  T.eq(seenType, FIRE, "Tera Blast takes the Tera Type (Fire)")
  BUi._st, BUi._mode = st, "moves"
  T.eq(U.teraBlastType(st.player.mon, 3), FIRE, "the move menu shows Tera Blast as Fire")
  T.eq(U.teraBlastType(st.player.mon, 1), nil, "(Ember as it is)")
  local card = U.zCard(3)
  T.eq(card and card.type, "FIRE", "OmniUI's card too")
  BUi._st, BUi._mode = oldSt, oldMode

  -- Stellar: its own types stay; Tera Blast at 100 power lowers its Attack and Sp. Atk; a type's
  -- boost once
  local star = charm({ extra = { national_dex_gen3 = { teraType = "STELLAR" } } })
  st, ad = battle({ star }, chansey())
  local e0 = dmg(st, 52)
  G.select(st, st.player, "tera")
  -- (Water Gun that turn: Water's boost spent, Fire's not yet)
  turn(st, ad, Commands.playerAction(st, 1, 2), foeMove(st))
  T.eq(st.player.__ndxTera, "STELLAR", "Stellar")
  T.eq(st.player.type1, FIRE, "keeps its own types")
  T.check(math.abs(dmg(st, 52) / e0 - 2 / 1.5) < 0.05, "Ember: 2 the first time")
  turn(st, ad, fight(st), foeMove(st))
  T.check(math.abs(dmg(st, 52) / e0 - 1) < 0.05, "then 1.5 again")
  seenPower = nil
  Damage.calc = function(a, d, m, o, ...)
    local x, info = calc(a, d, m, o, ...)
    if a == st.player and info then seenPower = info.power end
    return x, info
  end
  turn(st, ad, Commands.playerAction(st, 1, 3), foeMove(st))
  Damage.calc = calc
  T.eq(seenPower, 100, "Stellar Tera Blast: 100 power")
  do
    local x, info
    Damage.calc = function(a, d, m, o, ...)
      local r, i = calc(a, d, m, o, ...)
      if a == st.player and i then x, info = r, i end
      return r, i
    end
    local s2, ad2 = battle({ charm({ extra = { national_dex_gen3 = { teraType = "STELLAR" } } }) }, chansey())
    G.select(s2, s2.player, "tera")
    turn(s2, ad2, fight(s2), foeMove(s2))
    local stx = st
    st = s2
    local hp = s2.enemy.mon.hp
    turn(s2, ad2, Commands.playerAction(s2, 1, 3), foeMove(s2))
    st = stx
    Damage.calc = calc
    T.check(info and info.moveType ~= Types.ID.MYSTERY, "Stellar Tera Blast is never ??? (" .. tostring(info and info.moveType) .. ")")
    T.check((x or 0) >= 8 and hp - s2.enemy.mon.hp >= 8, ("and hits for real (%s, HP %d -> %d)"):format(tostring(x), hp, s2.enemy.mon.hp))
    local ghost = State.makeBattler(mon("GASTLY", { level = 5 }), "enemy", {})
    local gd = Damage.calc(s2.player, ghost, TERA_BLAST, FIXED)
    T.check((gd or 0) > 0, "it reaches a Ghost (" .. tostring(gd) .. ")")
    local rock = State.makeBattler(mon("GEODUDE", { level = 5 }), "enemy", {})
    local _, rinfo = Damage.calc(s2.player, rock, TERA_BLAST, FIXED)
    T.eq(rinfo and rinfo.effectiveness, 1, "and is neutral on Rock")
    T.eq(FIXED.foresight, nil, "(the call's options put back)")
  end
  T.check(st.player.stages.attack == -1 and st.player.stages.spAtk == -1, "and lowers its Attack and Sp. Atk")

  -- R goes through each change it can make: a Z-Crystal holder may Terastallize instead
  G.testKeys({ TERA_ORB = true, Z_RING = true })
  st, ad = battle({ charm({ item = itemOf.FIRIUM_Z }) }, chansey())
  T.eq(G.nextOffer(st, st.player, nil), "z", "R: Z-Power first")
  T.eq(G.nextOffer(st, st.player, "z"), "tera", "then Terastallization")
  T.eq(G.nextOffer(st, st.player, "tera"), nil, "then none")

  -- the button: R picks what it shows, L moves it on to the next (unpicked, round to the first), a
  -- tap on the card or on CYCLE's chip the same; Galar Rising's DYNAMAX drawn as ours where it shows
  do
    local BUi = require("src.core.game3.battle.ui")
    local U = rawget(BUi, "__ndxGimmickUi").U
    local oldSt, oldMode = BUi._st, BUi._mode
    BUi._st, BUi._mode = st, "moves"
    local function keys(a2, b2)
      return { wasPressed = function(_, k) return k == a2 or k == b2 end }
    end
    T.eq(U.shown(), "z", "the button shows Z-Power first")
    T.eq(U.offers(), 2, "two changes: CYCLE shows")
    T.eq(U.cycles(), true, "and L cycles")
    T.eq(BUi.handleInput(keys("l")), true, "L is the button's")
    local k, on = U.shown()
    T.check(k == "tera" and on == false, "L: Terastallization, unpicked (" .. tostring(k) .. ")")
    BUi.handleInput(keys("r"))
    T.eq(G.selected(st.player), "tera", "R picks what it shows")
    BUi.handleInput(keys("r"))
    T.eq(G.selected(st.player), nil, "R again puts it back")
    T.eq(U.shown(), "tera", "(and the button stays on it)")
    BUi.handleInput(keys("r"))
    BUi.handleInput(keys("l"))
    T.eq(U.shown(), "z", "L again: round to Z-Power")
    T.eq(G.selected(st.player), nil, "and the pick put back")
    local H = U._hudAt
    local oldFrame = H.frame
    H.frame = U._state.frame or 0
    H.x, H.y, H.w, H.h, H.cx, H.cy, H.cw, H.ch = 0, 0, 100, 30, 110, 5, 60, 20
    local passed = 0
    local function nxt() passed = passed + 1 return false end
    U.pointer(nxt, nil, { phase = "pressed", x = 130, y = 15 })
    T.eq(U.shown(), "tera", "a tap on CYCLE")
    U.pointer(nxt, nil, { phase = "pressed", x = 50, y = 15 })
    T.eq(G.selected(st.player), "tera", "a tap on the card picks it")
    U.pointer(nxt, nil, { phase = "pressed", x = 300, y = 15 })
    T.eq(passed, 1, "a tap off both goes on to the game")
    G.select(st, st.player, nil)
    -- (one change: no CYCLE, and L is the game's)
    G.testKeys({ TERA_ORB = true })
    T.eq(U.offers(), 1, "one change: no CYCLE")
    T.eq(U.cycle(), false, "L does nothing then")
    -- (none of ours where Galar Rising's DYNAMAX shows: its card, its toggle)
    G.testKeys({})
    local presses, picked = 0, false
    local oldDx = U._state.dx
    U._state.dx = { api = 1, shown = function() return true end, picked = function() return picked end,
      toggle = function() presses = presses + 1 picked = not picked return true end }
    T.eq(U.shown(), nil, "(nothing of ours)")
    local ck, con = U.card()
    T.check(ck == "dynamax" and con == false, "the DYNAMAX card, unlit")
    U.pointer(nxt, nil, { phase = "pressed", x = 50, y = 15 })
    T.eq(presses, 1, "a tap on it is Galar Rising's toggle")
    ck, con = U.card()
    T.check(ck == "dynamax" and con == true, "lit once picked")
    U._state.dx = oldDx
    G.testKeys({ TERA_ORB = true, Z_RING = true })
    H.frame = oldFrame
    BUi._st, BUi._mode = oldSt, oldMode
  end

  -- in place: the form effects' Tera
  local look = G._state.look
  G._state.look = function() return "inplace" end
  st, ad = battle({ charm() }, chansey())
  G.select(st, st.player, "tera")
  local mark = ad:eventMark()
  turn(st, ad, fight(st), foeMove(st))
  local fx
  for _, ev in ipairs(ad:eventsSince(mark)) do
    if ev.kind == "anim" and tostring(ev.name):find("^NDX_FORM_FX:") then fx = ev.name end
  end
  G._state.look = look
  T.check(fx ~= nil, "in place: the Tera effect on the field (" .. tostring(fx) .. ")")

  -- Ogerpon: its Tera form
  local og = Pokemon.speciesFromName("OGERPON")
  if og then
    st, ad = battle({ mon("OGERPON") }, chansey())
    local r, slot = G.can(st, st.player, "tera")
    T.eq(r and r.type, "GRASS", "Ogerpon's Tera Type is Grass")
    T.eq(slot, Pokemon.speciesFromName("OGERPON_TERA"), "and it takes its Terastal form")
    G.select(st, st.player, "tera")
    turn(st, ad, fight(st), foeMove(st))
    T.eq(st.player.species, slot, "Ogerpon Terastallized is in its Terastal form")
  end
  -- one change a Pokemon a battle: Terastallized, it can't Mega Evolve on a later turn
  G.testKeys({ TERA_ORB = true, MEGA_RING = true })
  st, ad = battle({ mon("CHARIZARD", { item = itemOf.CHARIZARDITE_X, moves = { 52 }, pp = { 25 }, maxPp = { 25 } }) }, chansey())
  T.check(G.can(st, st.player, "mega") ~= nil, "(Charizard holding Charizardite X may Mega Evolve)")
  G.select(st, st.player, "tera")
  turn(st, ad, fight(st), foeMove(st))
  T.check(st.player.__ndxTera ~= nil, "(it Terastallized)")
  st.turn = 2
  T.eq(G.can(st, st.player, "mega"), nil, "Terastallized, it can't Mega Evolve too")
  G.testKeys({ MEGA_RING = true })
end

-- ------------------------------------------------------------------ outside battle
local okOut, errOut = xpcall(function()
  local Bag = require("src.core.game3.bag")
  -- the Tera Type off the field: its own type, then a shard's
  local ch = mon("CHARMANDER")
  T.eq(G.teraTypeOf(ch), "FIRE", "Charmander's Tera Type off the field: Fire")
  local bag = Bag.new()
  local ctx = { target = ch, session = { bag = bag } }
  local WATER = itemOf.WATER_SHARD
  Bag.add(bag, WATER, 49)
  local r, lines = G.useShard(ctx, { id = "WATER_SHARD", type = "WATER", index = WATER })
  T.eq(r, "failed", "49 Water Shards are too few")
  T.check(lines and tostring(lines[1]):find("50", 1, true) ~= nil, "and it says 50 (" .. tostring(lines and lines[1]) .. ")")
  Bag.add(bag, WATER, 1)
  r, lines = G.useShard(ctx, { id = "WATER_SHARD", type = "WATER", index = WATER })
  T.eq(r, "consumed", "50 make it Water")
  T.eq(ch.extra.national_dex_gen3.teraType, "WATER", "kept on the Pokemon")
  T.eq(G.teraTypeOf(ch), "WATER", "its Tera Type is Water now")
  T.eq(Bag.get(bag, WATER), 1, "49 taken here (the one used goes with the effect)")
  T.check(tostring(lines and lines[1]):find("WATER", 1, true) ~= nil, "with its line (" .. tostring(lines and lines[1]) .. ")")
  Bag.add(bag, WATER, 49)
  r = G.useShard(ctx, { id = "WATER_SHARD", type = "WATER", index = WATER })
  T.eq(r, "failed", "the same type again: no effect")
  T.eq(Bag.get(bag, WATER), 50, "(nothing taken)")
  if Pokemon.speciesFromName("OGERPON") then
    local og = mon("OGERPON")
    r = G.useShard({ target = og, session = { bag = bag } }, { id = "WATER_SHARD", type = "WATER", index = WATER })
    T.eq(r, "failed", "Ogerpon's Tera Type never changes")
  end
  -- the key items by Gym Badges, at the next step in the open
  local K = G.keys
  T.check(K ~= nil, "the key items' hand-over is set up")
  if K then
    T.eq(#K.rows, 3, "three key items")
    T.check(K.rows[1].id == "MEGA_RING" and K.rows[1].badges == 2 and K.rows[2].id == "Z_RING"
      and K.rows[2].badges == 4 and K.rows[3].id == "TERA_ORB" and K.rows[3].badges == 6,
      "the Mega Ring at 2 badges, the Z-Ring at 4, the Tera Orb at 6")
    local Flags = require("src.core.game3.scripting.flags")
    local Message = require("src.ui.game3.message")
    local count, show, isOpen = Flags.countBadges, Message.show, Message.isOpen
    local badges, said = 1, {}
    Flags.countBadges = function() return badges end
    Message.show = function(text, o) said[#said + 1] = text return true end
    Message.isOpen = function() return false end
    local was = session.bag
    session.bag = Bag.new()
    K.markDirty()
    T.eq(K.tell(), nil, "1 badge: nothing yet")
    badges = 2
    K.markDirty()
    local given = K.tell()
    T.eq(given and given.id, "MEGA_RING", "2 badges: the Mega Ring")
    T.check(Bag.has(session.bag, ItemsData.toNumericId("MEGA_RING"), 1), "in the Bag")
    T.check(tostring(said[#said]):find("MEGA RING", 1, true) ~= nil, "with a line (" .. tostring(said[#said]) .. ")")
    T.eq(K.tell(), nil, "(one at a step: nothing more at 2)")
    badges = 8
    K.markDirty()
    T.eq((K.tell() or {}).id, "Z_RING", "8 badges: the Z-Ring at the next step")
    T.eq((K.tell() or {}).id, "TERA_ORB", "then the Tera Orb")
    T.eq(K.tell(), nil, "then nothing")
    Flags.countBadges, Message.show, Message.isOpen = count, show, isOpen
    session.bag = was
  end
  -- the Move Reminder offers Dragon Ascent to a Rayquaza without it, and to nobody else
  do
    local ML = require("src.core.game3.move_learn")
    local function offers(m)
      for _, mv in ipairs(ML.relearnableMoves(m) or {}) do if mv == DRAGON_ASCENT then return true end end
      return false
    end
    T.check(offers(mon("RAYQUAZA")), "the Move Reminder offers Rayquaza Dragon Ascent")
    T.check(not offers(mon("RAYQUAZA", { moves = { 33, DRAGON_ASCENT }, pp = { 35, 5 }, maxPp = { 35, 5 } })),
      "not once it knows it")
    T.check(not offers(mon("GROUDON")), "nor to another Pokemon")
  end
end, debug.traceback)
T.check(okOut, "outside battle ran (" .. tostring(errOut) .. ")")

-- ------------------------------------------------------------------ battles that keep the game's rules
for _, k in ipairs({ "link", "facility", "safari", "battleTower" }) do
  st = battle({ mon("VENUSAUR", { item = itemOf.VENUSAURITE }) }, mon("PIDGEY"), { [k] = true })
  st[k] = st[k] or true
  T.eq(G.can(st, st.player, "mega"), nil, "no Mega Evolution in a " .. k .. " battle")
end
st, ad = battle({ mon("GROUDON", { item = itemOf.RED_ORB }) }, mon("PIDGEY"))
st.link = true
Ab.switchIn(ad, st.player)
T.eq(st.player.species, Pokemon.speciesFromName("GROUDON"), "nor Primal Reversion in a link battle")
-- Max Raids' Dynamax has the button in its own battles
st = battle({ mon("VENUSAUR", { item = itemOf.VENUSAURITE }) }, mon("PIDGEY"))
st.__mr = { allowed = true }
G.testBand(false)
T.check(G.can(st, st.player, "mega") ~= nil, "a battle Max Raids allows Dynamax in, no Dynamax Band: Mega Evolution")
G.testBand(true)
T.eq(G.can(st, st.player, "mega"), nil, "with the Band, its DYNAMAX button has the place")
-- (a newer one hands its Dynamax over: one more kind on our button)
do
  local dx = { api = 2, sel = {}, spent = {}, on = {} }
  function dx.can(_, b) return b.side == "player" and not dx.spent[b.mon] and not dx.on[b.mon] end
  function dx.picked(b) return dx.sel[b.id] == true end
  function dx.pick(_, b, on) dx.sel[b.id] = on and true or nil return true end
  G.setDynamax(dx)
  G.testKeys({ MEGA_RING = true, Z_RING = true, TERA_ORB = true })
  local b = st.player
  T.check(G.can(st, b, "mega") ~= nil, "Mega Evolution beside Dynamax")
  T.eq(G.offer(st, b), "mega", "the first it offers")
  T.eq(G.nextOffer(st, b, "mega"), "tera", "then Terastallizing")
  T.eq(G.nextOffer(st, b, "tera"), "dynamax", "then Dynamax")
  T.eq(G.nextOffer(st, b, "dynamax"), nil, "and round")
  T.eq(G.select(st, b, "dynamax"), "dynamax", "it is picked")
  T.check(dx.sel[b.id], "where Galar Rising sees it")
  local act = Commands.playerAction(st, 1, 1, 0)
  T.eq(act and act.ndxGimmick, nil, "and nothing of ours goes with the move")
  T.eq(G.select(st, b, "mega"), "mega", "Mega Evolution picked instead")
  T.eq(dx.sel[b.id], nil, "takes Dynamax back")
  dx.sel[b.id] = true
  T.eq(G.selected(b), "dynamax", "picked by its own button, it goes first")
  act = Commands.playerAction(st, 1, 1, 0)
  T.eq(act and act.ndxGimmick, nil, "one a turn")
  T.eq(G.select(st, b, nil), nil, "put back")
  T.eq(dx.sel[b.id], nil, "there too")
  b.__mrDmax = {}
  T.eq(G.offer(st, b), nil, "nothing while it is Dynamaxed")
  b.__mrDmax, dx.spent[b.mon] = nil, true
  T.eq(G.can(st, b, "dynamax"), nil, "once")
  T.check(G.can(st, b, "mega") ~= nil, "it can still Mega Evolve after it")
  dx.spent[b.mon] = nil
  st.__ndxChanged = setmetatable({ [b.mon] = "mega" }, { __mode = "k" })
  T.eq(G.offer(st, b), nil, "after a Mega Evolution, nothing")
  st.__ndxChanged[b.mon] = "ultra"
  T.eq(G.can(st, b, "dynamax"), nil, "after Ultra Burst, no Dynamax")
  T.eq(G.can(st, b, "tera"), nil, "nor Terastallizing")
  st.__ndxChanged[b.mon] = "primal"
  T.eq(G.offer(st, b), "dynamax", "a Primal one can Dynamax")
  T.eq(G.can(st, st.enemy, "dynamax"), nil, "never a foe's")
  G.setDynamax(nil)
  G.testKeys({ MEGA_RING = true })
end
G.testBand(nil)
-- the foe's side never does (an API will hand it to trainers)
st = battle({ mon("PIDGEY") }, mon("VENUSAUR", { item = itemOf.VENUSAURITE }))
T.eq(G.can(st, st.enemy, "mega"), nil, "the foe does not Mega Evolve")

-- ------------------------------------------------------------------ the look
do
  st, ad = battle({ mon("VENUSAUR", { item = itemOf.VENUSAURITE }) }, mon("PIDGEY"))
  G.select(st, st.player, "mega")
  local mark = ad:eventMark()
  turn(st, ad, fight(st), foeMove(st))
  local anim
  for _, ev in ipairs(ad:eventsSince(mark)) do
    if ev.kind == "anim" and ev.anim == "general" and tostring(ev.name):sub(1, #G.ANIM) == G.ANIM then anim = ev.name end
  end
  T.check(anim ~= nil, "the change plays its animation (" .. tostring(anim) .. ")")
  local Anim = require("src.core.game3.battle.anim")
  local s = anim and Anim.tableScript("general", anim)
  T.check(type(s) == "table" and s[1] and s[1].op == "createvisualtask" and s[1].task == "NdxGimmick",
    "the cut-in: a visual task that holds the turn while the scene plays")

  -- in place: the animation pack's Common:MegaEvolution on the field, then its second part
  local look = G._state.look
  G._state.look = function() return "inplace" end
  local hadPack = Anim._pack
  Anim._pack = hadPack or {}
  st, ad = battle({ mon("VENUSAUR", { item = itemOf.VENUSAURITE }) }, mon("PIDGEY"))
  G.select(st, st.player, "mega")
  mark = ad:eventMark()
  turn(st, ad, fight(st), foeMove(st))
  local names = {}
  for _, ev in ipairs(ad:eventsSince(mark)) do
    if ev.kind == "anim" and ev.anim == "general" and tostring(ev.name):sub(1, #G.ANIM) == G.ANIM then
      local sc = Anim.tableScript("general", ev.name)
      local row = type(sc) == "table" and sc[1]
      names[#names + 1] = row and row.task == "NdxEss" and row.args and row.args[1] or tostring(row and row.task)
    end
  end
  T.eq(table.concat(names, ","), "ESS:C_MEGAEVOLUTION,ESS:C_MEGAEVOLUTION2",
    "in place: the pack's Mega Evolution, before and after the change")
  Anim._pack = hadPack
  G._state.look = look
end

-- ------------------------------------------------------------------ the scenes play through
do
  local TL = H.module("src/gimmicks/timeline.lua")
  local Scenes = H.module("src/gimmicks/scenes.lua")
  Scenes.use(TL)
  local fx = H.module("data/gimmick_fx.lua")
  local kinds = {
    mega = { ring = "MEGA_RING", item = "VENUSAURITE" },
    primal = { primal = "GROUDON" },
    ultra = {},
    zmove = { ring = "Z_RING", item = "FIRIUM_Z", outline = fx.typeColors.FIRE[1], bg = fx.typeColors.FIRE[2],
      title = fx.titles.INFERNO_OVERDRIVE, titleW = 400, titleH = 150 },
    tera = { ring = "TERA_ORB", outline = fx.typeColors.FIRE[1], bg = fx.typeColors.FIRE[2], tera = "FIRE" },
  }
  for kind, ctx in pairs(kinds) do
    local tl = Scenes[kind](ctx)
    local done, cry = nil, nil
    for _, c in ipairs(tl.cues) do if c.name == "done" then done = c.t elseif c.name == "cry" then cry = c.t end end
    T.check(done and done / 20 > 3 and done / 20 < 12, kind .. ": a scene of a few seconds (" .. tostring(done and done / 20) .. ")")
    if kind ~= "zmove" then T.check(cry and cry < done, kind .. ": the new form's cry before its end") end
    local missing = {}
    for _, p in ipairs(tl.pics) do
      local cell = p.spec.cell
      if cell and not fx.cells[cell] then missing[#missing + 1] = cell end
    end
    for _, s in ipairs(tl.sounds) do
      local id = s.name .. ((s.pitch ~= 100) and ("@" .. s.pitch) or "")
      if not fx.sounds[id] then missing[#missing + 1] = id end
    end
    T.eq(table.concat(missing, ", "), "", kind .. ": every picture and sound is packed")
    -- (the player's side: the Pokemon alone, its held item over it; the foe's: their trainer, and a
    -- Mega's stone only as the Mega mark at the end)
    local function count(t2, k2, field, value)
      local n = 0
      for _, pc in ipairs(t2.pics) do if pc.spec.kind == k2 and (not field or pc.spec[field] == value) then n = n + 1 end end
      return n
    end
    T.eq(count(tl, "trainer"), 0, kind .. ": no trainer on the player's side")
    if ctx.ring then T.eq(count(tl, "item", "item", ctx.ring), 0, kind .. ": nor their key item") end
    if ctx.item then T.check(count(tl, "item", "item", ctx.item) > 0, kind .. ": the held item over the Pokemon") end
    if ctx.ring then
      local foe = {}
      for k2, v in pairs(ctx) do foe[k2] = v end
      foe.opposes = true
      local ftl = Scenes[kind](foe)
      T.eq(count(ftl, "trainer"), 1, kind .. ": the foe's trainer slides in")
      T.check(count(ftl, "item", "item", ctx.ring) > 0, kind .. ": with their key item")
      if kind == "mega" then T.eq(count(ftl, "item", "item", ctx.item), 0, "mega: the foe's stone not raised with the ring") end
    end
    local nan = false
    for f = 0, tl.total, 0.25 do
      tl:at(f)
      for _, p in ipairs(tl.pics) do for _, v in pairs(p.v) do if v ~= v then nan = true end end end
    end
    T.check(not nan, kind .. ": plays through")
  end
end

-- ------------------------------------------------------------------ the new form's ability
do
  -- Mega Charizard Y's Drought, as it Mega Evolves
  G.testKeys({ MEGA_RING = true })
  local st, ad = battle({ mon("CHARIZARD", { item = itemOf.CHARIZARDITE_Y }) }, mon("PIDGEY"))
  G.select(st, st.player, "mega")
  turn(st, ad, fight(st), foeMove(st))
  T.eq(st.weather, "SUN", "Mega Charizard Y's Drought: harsh sunlight as it Mega Evolves")
  -- an Ability Patch (Solar Power) does not follow it into its Mega: Mega Charizard X has Tough Claws
  local Hd = run.loader.exports.national_dex_gen3._hiddenAbility
  if Hd then
    local m = mon("CHARIZARD", { item = itemOf.CHARIZARDITE_X })
    m.extra = { national_dex_gen3 = { hiddenAbility = true } }
    local hid = Hd.entry(Pokemon.speciesFromName("CHARIZARD"))
    m.ability, m.abilityId = hid, hid
    st, ad = battle({ m }, mon("PIDGEY"))
    T.eq(ad:abilityOf(st.player), "SOLAR_POWER", "a patched Charizard has Solar Power")
    G.select(st, st.player, "mega")
    turn(st, ad, fight(st), foeMove(st))
    T.eq(ad:abilityOf(st.player), "TOUGH_CLAWS", "... and its Mega X has Tough Claws, not its hidden ability")
  end
  -- Mega Starmie has Starmie's Abilities (Legends: Z-A's data): each one keeps its own
  for _, case in ipairs({ { 0, "ILLUMINATE" }, { 1, "NATURAL_CURE" }, { 0, "ANALYTIC" } }) do
    local m = mon("STARMIE", { item = itemOf.STARMINITE, abilityNum = case[1], personality = 8 + case[1] })
    if case[2] == "ANALYTIC" and Hd then
      m.extra = { national_dex_gen3 = { hiddenAbility = true } }
      local hid = Hd.entry(Pokemon.speciesFromName("STARMIE"))
      m.ability, m.abilityId = hid, hid
    end
    st, ad = battle({ m }, mon("PIDGEY"))
    T.eq(ad:abilityOf(st.player), case[2], "a Starmie with " .. case[2])
    G.select(st, st.player, "mega")
    turn(st, ad, fight(st), foeMove(st))
    T.eq(st.player.species, Pokemon.speciesFromName("STARMIE_MEGA"), "Mega Evolves")
    T.eq(ad:abilityOf(st.player), case[2], "... and keeps it")
  end
  -- Ogerpon's Embody Aspect, as it Terastallizes (the Wellspring Mask: Sp. Def)
  G.testKeys({ TERA_ORB = true })
  if Pokemon.speciesFromName("OGERPON_WELLSPRING_MASK") then
    st, ad = battle({ mon("OGERPON_WELLSPRING_MASK") }, mon("PIDGEY"))
    G.select(st, st.player, "tera")
    turn(st, ad, fight(st), foeMove(st))
    T.eq(st.player.stages and st.player.stages.spDef, 1, "EMBODY_ASPECT: Wellspring Mask Ogerpon's Sp. Def rises")
  end
  -- Primal Kyogre's Primordial Sea, as it comes in
  G.testKeys({})
  st, ad = battle({ mon("KYOGRE", { item = itemOf.BLUE_ORB }) }, mon("PIDGEY"))
  Ab.switchIn(ad, st.player)
  T.check(st.weather == "RAIN" and st.__ndxAbStrong ~= nil, "Primal Kyogre's Primordial Sea: heavy rain")
end

-- ------------------------------------------------------------------ the foe's, by a trainer mod's plan
do
  local Types = require("src.core.game3.battle.types")
  local idxOf = {}
  for _, r in ipairs(H.module("data/moves.lua")) do if r.api then idxOf[r.api] = r.index end end
  local INFERNO = idxOf[640]
  local asked, plan = 0, nil
  G.setPlanner(function(b)
    asked = asked + 1
    if type(plan) == "function" then return plan(b) end
    return plan
  end)
  -- a Gym Leader's battle: the foe's party, its trainer named
  local function gym(party, foeParty, double)
    Battle._st = nil
    local o = { wild = false, playerParty = party, foeParty = foeParty, double = double or nil }
    local st = State.new(o)
    st.turn, st.playerName = 1, "RED"
    st.trainerId, st.trainerClassName, st.trainerName = 265, "LEADER", "ROXANNE"
    local ad = Adapter.new(st, function() end)
    Battle._adapter, Battle._st = ad, st
    if hub.reset then hub.reset() end
    return st, ad
  end
  local function gimmickRows(actions, id)
    local n = 0
    for _, a in ipairs(actions) do if a.ndxGimmick and a.battler == id then n = n + 1 end end
    return n
  end

  -- no Mega Ring: the foe never has one before you
  G.testKeys({})
  plan = { slot = 1, kind = "mega" }
  local foeVenu = mon("VENUSAUR", { item = itemOf.VENUSAURITE })
  local st, ad = gym({ mon("PIDGEY") }, { foeVenu })
  local actions = turn(st, ad, fight(st), foeMove(st))
  T.eq(gimmickRows(actions, 1), 0, "foe: no Mega Ring in your Bag, no Mega Evolution")
  T.eq(st.enemy.species, Pokemon.speciesFromName("VENUSAUR"), "(it stays Venusaur)")

  -- with it: the planned Pokemon Mega Evolves as it attacks, once
  G.testKeys({ MEGA_RING = true })
  asked = 0
  foeVenu = mon("VENUSAUR", { item = itemOf.VENUSAURITE })
  st, ad = gym({ mon("PIDGEY") }, { foeVenu })
  local ran
  actions, ran = turn(st, ad, fight(st), foeMove(st))
  T.eq(gimmickRows(actions, 1), 1, "foe: its Mega Evolution is an action of its own")
  T.eq(st.enemy.species, MEGA_VENUSAUR, "the Gym Leader's Venusaur is Mega Venusaur")
  T.eq(foeVenu.species, Pokemon.speciesFromName("VENUSAUR"), "(the party Pokemon is not changed)")
  local line = ""
  for _, r in ipairs(ran) do if r.ndxGimmick then line = words(r.out) end end
  T.check(line:find("LEADER ROXANNE's", 1, true) ~= nil, "its line names the trainer (" .. line .. ")")
  st.turn = 2
  actions = turn(st, ad, fight(st), foeMove(st))
  T.eq(gimmickRows(actions, 1), 0, "foe: once a battle")
  T.eq(asked, 1, "the planner is asked once a battle")

  -- both sides the same turn: one each, the player's first
  local mine = mon("VENUSAUR", { item = itemOf.VENUSAURITE })
  st, ad = gym({ mine }, { mon("VENUSAUR", { item = itemOf.VENUSAURITE }) })
  G.select(st, st.player, "mega")
  actions = turn(st, ad, fight(st), foeMove(st))
  local order = {}
  for _, a in ipairs(actions) do if a.ndxGimmick then order[#order + 1] = a.battler end end
  T.eq(table.concat(order, ","), "0,1", "both Mega Evolve, one a side, yours first")
  T.check(st.player.species == MEGA_VENUSAUR and st.enemy.species == MEGA_VENUSAUR, "(both are Mega Venusaur)")

  -- the plan names a party Pokemon: another isn't changed
  plan = { slot = 2, kind = "mega" }
  st, ad = gym({ mon("PIDGEY") }, { mon("VENUSAUR", { item = itemOf.VENUSAURITE }), mon("PIDGEY") })
  actions = turn(st, ad, fight(st), foeMove(st))
  T.eq(gimmickRows(actions, 1), 0, "foe: only the plan's Pokemon")

  -- a wild battle never asks
  asked = 0
  plan = { slot = 1, kind = "mega" }
  st, ad = battle({ mon("PIDGEY") }, mon("VENUSAUR", { item = itemOf.VENUSAURITE }))
  turn(st, ad, fight(st), foeMove(st))
  T.eq(asked, 0, "a wild battle: the planner isn't asked")
  T.eq(st.enemy.species, Pokemon.speciesFromName("VENUSAUR"), "(and nothing changes)")

  -- a planner that errors: logged, nothing happens
  plan = function() error("boom") end
  st, ad = gym({ mon("PIDGEY") }, { mon("VENUSAUR", { item = itemOf.VENUSAURITE }) })
  local okE = pcall(turn, st, ad, fight(st), foeMove(st))
  T.check(okE and st.enemy.species == Pokemon.speciesFromName("VENUSAUR"), "a planner's error: the battle goes on as it is")

  -- Terastallization into the planned type, on the battler only
  G.testKeys({ TERA_ORB = true })
  plan = { slot = 1, kind = "tera", teraType = "FIRE" }
  local foeRock = mon("GEODUDE")
  st, ad = gym({ mon("PIDGEY") }, { foeRock })
  actions = turn(st, ad, fight(st), foeMove(st))
  T.eq(gimmickRows(actions, 1), 1, "foe: Terastallization is an action of its own")
  T.eq(st.enemy.__ndxTera, "FIRE", "into the trainer's Tera Type")
  T.eq(st.enemy.type1, Types.ID.FIRE, "(its type is Fire)")
  T.check(not (foeRock.extra and foeRock.extra.national_dex_gen3), "nothing is written on the Pokemon")
  -- (no Tera Orb in your Bag: none)
  G.testKeys({})
  st, ad = gym({ mon("PIDGEY") }, { mon("GEODUDE") })
  turn(st, ad, fight(st), foeMove(st))
  T.eq(st.enemy.__ndxTera, nil, "no Tera Orb in your Bag, no foe Terastallization")

  -- a Z-Move: its chosen move's, worth using
  G.testKeys({ Z_RING = true })
  plan = { slot = 1, kind = "z" }
  local foeCharm = mon("CHARMANDER", { item = itemOf.FIRIUM_Z, moves = { 52 }, pp = { 25 }, maxPp = { 25 } })
  st, ad = gym({ mon("PIDGEY") }, { foeCharm })
  actions = turn(st, ad, fight(st), { kind = "move", user = st.enemy, target = st.player, move = 52, slot = 1 })
  local zRow
  for _, a in ipairs(actions) do if a.battler == 1 and a.move == INFERNO then zRow = a end end
  T.check(zRow ~= nil, "foe: Ember becomes Inferno Overdrive")
  T.check(st.__ndxGimmick and st.__ndxGimmick[1] and st.__ndxGimmick[1].z == true, "(the foe's side has used its Z-Move)")
  T.eq(foeCharm.moves[1], 52, "(its own move stays Ember)")
  -- Normalium Z's Tackle against a Ghost: not worth it, kept for later
  local foeRat = mon("RATTATA", { item = itemOf.NORMALIUM_Z })
  st, ad = gym({ mon("GASTLY") }, { foeRat })
  actions = turn(st, ad, fight(st), foeMove(st))
  local wasted = false
  for _, a in ipairs(actions) do if a.battler == 1 and a.move ~= 33 and a.kind == "move" then wasted = true end end
  T.check(not wasted, "foe: no Z-Move the target is immune to")

  -- a double battle: the plan's Pokemon on the right
  G.testKeys({ MEGA_RING = true })
  plan = { slot = 2, kind = "mega" }
  st, ad = gym({ mon("PIDGEY"), mon("PIDGEY") }, { mon("PIDGEY"), mon("VENUSAUR", { item = itemOf.VENUSAURITE }) }, true)
  local chosen = { [0] = Commands.playerAction(st, 1, 1, 0, 1), [2] = Commands.playerAction(st, 1, 1, 2, 1),
    [1] = { kind = "move", move = 33, slot = 1, target = 0 }, [3] = { kind = "move", move = 33, slot = 1, target = 2 } }
  actions = Engine.planTurnActions(st, ad, chosen)
  T.eq(gimmickRows(actions, 3), 1, "doubles: the foe's second Pokemon Mega Evolves")
  T.eq(gimmickRows(actions, 1), 0, "(its partner doesn't)")

  -- the cut-in of a foe's change shows its trainer (wild only in a wild battle)
  G.testKeys({ MEGA_RING = true })
  plan = { slot = 1, kind = "mega" }
  st, ad = gym({ mon("PIDGEY") }, { mon("VENUSAUR", { item = itemOf.VENUSAURITE }) })
  local spec = G.sceneSpec(st, st.enemy, "mega", nil, MEGA_VENUSAUR)
  T.check(spec.opposes == true and spec.wild == false, "a trainer's Pokemon: its scene has its trainer")
  spec = G.sceneSpec(st, st.player, "mega", nil, MEGA_VENUSAUR)
  T.check(spec.opposes == false and spec.wild == false, "yours: not wild (its scene: the Pokemon alone)")
  st, ad = battle({ mon("PIDGEY") }, mon("VENUSAUR"))
  spec = G.sceneSpec(st, st.enemy, "primal", nil, nil)
  T.check(spec.wild == true, "a wild Pokemon: no trainer")

  -- Ogerpon and Terapagos keep their own Tera Type over the trainer's
  G.testKeys({ TERA_ORB = true })
  plan = { slot = 1, kind = "tera", teraType = "FIRE" }
  st, ad = gym({ mon("PIDGEY") }, { mon("OGERPON") })
  turn(st, ad, fight(st), foeMove(st))
  T.eq(st.enemy.__ndxTera, "GRASS", "a trainer's Ogerpon Terastallizes into its own Grass, not the plan's Fire")

  -- doubles: a Z-Move aimed at a Pokemon immune to it is kept for later; at another, used
  G.testKeys({ Z_RING = true })
  plan = { slot = 1, kind = "z" }
  local function zDoubles(targetId)
    st, ad = gym({ mon("GASTLY"), mon("PIDGEY") }, { mon("RATTATA", { item = itemOf.NORMALIUM_Z }), mon("PIDGEY") }, true)
    local c = { [0] = Commands.playerAction(st, 1, 1, 0, 1), [2] = Commands.playerAction(st, 1, 1, 2, 1),
      [1] = { kind = "move", move = 33, slot = 1, target = targetId }, [3] = { kind = "move", move = 33, slot = 1, target = 0 } }
    local acts = Engine.planTurnActions(st, ad, c)
    for _, a in ipairs(acts) do if a.battler == 1 and a.kind == "move" and a.move ~= 33 then return true end end
    return false
  end
  T.check(not zDoubles(0), "doubles: no Z-Move at the Ghost")
  T.check(zDoubles(2), "doubles: a Z-Move at the Pidgey")

  -- the key item got since the last battle counts for the next trainer (the Bag read again)
  do
    local Bag = require("src.core.game3.bag")
    session.bag = Bag.new()
    G.testKeys(nil)
    T.eq(G.hasKey("MEGA_RING"), false, "(no Mega Ring yet)")
    Bag.add(session.bag, ItemsData.toNumericId("MEGA_RING"), 1)
    T.eq(G.foeAllowed("mega"), true, "a Mega Ring just got: the next trainer may Mega Evolve")
    T.eq(G.hasKey("MEGA_RING"), true, "(and the move menu's answer follows)")
    session.bag = nil
  end

  plan = nil
  G.setPlanner(nil)
  G.testKeys({ MEGA_RING = true })
end

-- ------------------------------------------------------------------ exports.gimmicks
do
  local api = run.loader.exports.national_dex_gen3.gimmicks
  T.check(type(api) == "table" and api.version == 3, "exports.gimmicks is published (version 3)")
  if api then
    T.eq(api.megaFormOf(mon("CHARIZARD", { item = itemOf.CHARIZARDITE_X })), "CHARIZARD_MEGA_X",
      "megaFormOf: Charizard holding Charizardite X")
    T.eq(api.megaFormOf(mon("CHARIZARD")), nil, "megaFormOf: nothing held, no Mega")
    T.eq(api.primalFormOf(mon("GROUDON", { item = itemOf.RED_ORB })), "GROUDON_PRIMAL", "primalFormOf: Groudon's Red Orb")
    T.eq(api.ultraFormOf(mon("NECROZMA_DUSK", { item = itemOf.ULTRANECROZIUM_Z })), "NECROZMA_ULTRA",
      "ultraFormOf: Dusk Mane holding Ultranecrozium Z")
    local z = api.zMoveFor(mon("CHARIZARD", { item = itemOf.FIRIUM_Z, moves = { 52 } }), 52)
    T.eq(z and z.id, "INFERNO_OVERDRIVE", "zMoveFor: Ember with Firium Z")
    T.check(z and z.moveId ~= nil and z.power ~= nil, "zMoveFor: its move here and its power")
    T.eq(api.zMoveFor(mon("CHARIZARD", { item = itemOf.FIRIUM_Z }), 33), nil, "zMoveFor: Tackle is no Fire move")
    local m = mon("CHARIZARD")
    local own = api.teraType(m)
    T.check(own == "FIRE" or own == "FLYING", "teraType: one of its own types (" .. tostring(own) .. ")")
    T.check(api.setTeraType(m, "FAIRY") == true and api.teraType(m) == "FAIRY", "setTeraType: FAIRY kept")
    T.eq(m.extra and m.extra.national_dex_gen3 and m.extra.national_dex_gen3.teraType, "FAIRY", "... on the Pokemon")
    local ok, why = api.setTeraType(m, "SOUND")
    T.check(ok == false and why == "type", "setTeraType: not a type")
    T.check(api.setTeraType(m, nil) == true and api.teraType(m) == own, "setTeraType(nil): its own again")
    local ok2, why2 = api.setTeraType(mon("OGERPON"), "FIRE")
    T.check(ok2 == false and why2 == "forced", "setTeraType: Ogerpon's never changes")
    T.eq(api.teraType(mon("TERAPAGOS")), "STELLAR", "teraType: Terapagos is Stellar")
    T.eq(#api.items(), #gdata.items, "items(): every gimmick item")
    T.eq(api.keyBadges.TERA_ORB, 6, "keyBadges: the Tera Orb at 6")
    T.eq(api.teraType(nil), nil, "a bad argument: nil, no error")
    -- version 2: trainers
    G.testKeys({ MEGA_RING = true })
    T.eq(api.foeAllowed("mega"), true, "foeAllowed: Mega Evolution with your Mega Ring")
    T.eq(api.foeAllowed("tera"), false, "foeAllowed: no Tera Orb, no foe Terastallization")
    T.eq(api.foeAllowed("ultra"), false, "foeAllowed: never Ultra Burst")
    G.testKeys({})
    T.eq(api.foeAllowed("mega"), false, "foeAllowed: nothing before your key item")
    T.eq(#api.megaStonesFor("CHARIZARD"), 2, "megaStonesFor: Charizard's two")
    T.eq(api.megaStonesFor("CHARIZARD")[1].stone, "CHARIZARDITE_X", "(Charizardite X first)")
    T.eq(#api.megaStonesFor("PIDGEY"), 0, "megaStonesFor: none for Pidgey")
    T.eq(api.zCrystalFor("FIRE"), "FIRIUM_Z", "zCrystalFor: Firium Z")
    T.eq(api.zCrystalFor("SOUND"), nil, "zCrystalFor: no such type")
    T.eq(api.setTrainerPlanner(function() return nil end), true, "setTrainerPlanner takes a function")
    T.eq(api.setTrainerPlanner("x"), false, "... and nothing else")
    T.eq(api.setTrainerPlanner(nil), true, "... nil takes it away")
  end
end

-- ------------------------------------------------------------------ the player's, in a double battle
-- (a player's report: nothing changed in doubles) the pick goes through the doubles menu's own call,
-- the turn is planned for four, and each row runs as the doubles stepper runs it
do
  local function doubleTurn(party, kinds)
    Battle._st = nil
    local ds = State.new({ wild = false, double = true, playerParty = party,
      foeParty = { mon("CHANSEY", { level = 100 }), mon("CHANSEY", { level = 100 }) } })
    ds.turn, ds.playerName = 1, "RED"
    local dad = Adapter.new(ds, function() end)
    Battle._adapter, Battle._st = dad, ds
    if hub.reset then hub.reset() end
    local chosen = {}
    for _, id in ipairs({ 0, 2 }) do
      if kinds[id] then G.select(ds, ds.battlers[id], kinds[id]) end
      chosen[id] = Commands.playerAction(ds, 1, 1, id, 1)
    end
    chosen[1] = { kind = "move", move = 33, slot = 1, target = 0, battler = 1 }
    chosen[3] = { kind = "move", move = 33, slot = 1, target = 2, battler = 3 }
    local acts = Engine.planTurnActions(ds, dad, chosen)
    Battle._actions, Battle._actionI = acts, 1
    local rows = {}
    while true do
      local act = acts[Battle._actionI]
      if not act then break end
      Battle._actionI = Battle._actionI + 1
      if act.kind == "move" and Engine.actionRunnable(ds, act) then
        rows[#rows + 1] = act
        Engine.resolveMove(act.battler, act.target, act.move, act.slot, dad, ds, {})
      end
      if ds.over then break end
    end
    return ds, rows
  end
  local function changes(rows, kind)
    local n = 0
    for _, r in ipairs(rows) do if r.ndxGimmick == kind and r.move ~= 33 and r.move ~= 52 then n = n + 1 end end
    return n
  end
  G.testKeys({ MEGA_RING = true, TERA_ORB = true })
  local ds, rows = doubleTurn({ mon("VENUSAUR", { item = itemOf.VENUSAURITE }), mon("PIDGEY") }, { [0] = "mega" })
  T.eq(ds.battlers[0].species, MEGA_VENUSAUR, "doubles: the left Pokemon Mega Evolves")
  T.eq(changes(rows, "mega"), 1, "(one change row, before the moves)")
  local at, own = nil, nil
  for i, r in ipairs(rows) do
    if r.ndxChange and r.battler == 0 then at = at or i end
    if not r.ndxChange and r.battler == 0 then own = own or i end
  end
  T.check(at and own and at < own, ("(it changes before its own move: rows %s, %s)"):format(tostring(at), tostring(own)))
  -- the move menu's button, for the Pokemon choosing (the right one here)
  do
    local BUi = require("src.core.game3.battle.ui")
    local U = rawget(BUi, "__ndxGimmickUi") and rawget(BUi, "__ndxGimmickUi").U
    Battle._st = nil
    local ds2 = State.new({ wild = false, double = true, playerParty = { mon("PIDGEY"), mon("VENUSAUR", { item = itemOf.VENUSAURITE }) },
      foeParty = { mon("PIDGEY"), mon("PIDGEY") } })
    Battle._adapter, Battle._st = Adapter.new(ds2, function() end), ds2
    if hub.reset then hub.reset() end
    local oldSt, oldMode, oldActive = BUi._st, BUi._mode, BUi._active
    BUi._st, BUi._mode = ds2, "moves"
    BUi._active = 0
    T.eq(U and U.shown(), "tera", "doubles: the Pidgey's button is Tera, not Mega")
    BUi._active = 2
    T.eq(U and U.shown(), "mega", "doubles: the button for the Venusaur")
    BUi._st, BUi._mode, BUi._active = oldSt, oldMode, oldActive
  end
  ds, rows = doubleTurn({ mon("PIDGEY"), mon("VENUSAUR", { item = itemOf.VENUSAURITE }) }, { [2] = "mega" })
  T.eq(ds.battlers[2].species, MEGA_VENUSAUR, "doubles: the right Pokemon Mega Evolves")
  ds = doubleTurn({ mon("VENUSAUR", { item = itemOf.VENUSAURITE }), mon("CHARIZARD", { item = itemOf.CHARIZARDITE_X }) },
    { [0] = "mega", [2] = "mega" })
  T.eq(ds.battlers[0].species, MEGA_VENUSAUR, "doubles: both picked, the first Mega Evolves")
  T.eq(ds.battlers[2].species, Pokemon.speciesFromName("CHARIZARD_MEGA_X"), "and the second, with its place's own")
  do
    ds.turn = 2
    local cz = mon("CHARIZARD", { item = itemOf.CHARIZARDITE_X })
    ds.battlers[0] = State.makeBattler(cz, "player", { st = ds, partyIndex = 3 })
    ds.battlers[0].id = 0
    T.eq(G.can(ds, ds.battlers[0], "mega"), nil, "whoever comes in there has none left")
    T.check(G.can(ds, ds.battlers[0], "tera") ~= nil, "(but can Terastallize)")
  end
  ds = doubleTurn({ mon("PIDGEY"), mon("CHARMANDER", { moves = { 52 }, pp = { 25 }, maxPp = { 25 } }) }, { [2] = "tera" })
  T.check(ds.battlers[2].__ndxTera ~= nil, "doubles: the right Pokemon Terastallizes (" .. tostring(ds.battlers[2].__ndxTera) .. ")")
  G.testKeys({ MEGA_RING = true })
end

T.finish("national_dex_gen3 battle gimmicks (" .. GAME .. ")")
