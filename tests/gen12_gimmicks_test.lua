-- Mega Evolution, Z-Moves, Terastallization and Primal Reversion on Red to Crystal
-- (src/gen12/gimmicks/). From the gen1recomp root:
--   luajit mods/national_dex_gen3/tests/gen12_gimmicks_test.lua [red|yellow|gold|crystal]
package.path = "./?.lua;./?/init.lua;./mods/national_dex_gen3/?.lua;" .. package.path
local H = require("mods.national_dex_gen3.tests._gen12")
local T = require("tests.modkit")

local version = arg and arg[1] or "red"
local sim = H.sim(version)
local gen, data, api = sim.gen, sim.data, sim.api
local G = api and api._gimmicks12
T.check(G ~= nil, version .. ": the gimmicks are on")
if not G then T.finish("national_dex_gen3 battle gimmicks (" .. version .. ")") return end
local Bt = G.battle

-- the items
for _, id in ipairs({ "MEGA_RING", "Z_RING", "TERA_ORB", "CHARIZARDITE_X", "RED_ORB", "FIRIUM_Z", "FIRE_SHARD" }) do
  T.check(data.items[id] ~= nil, version .. ": " .. id .. " is an item")
end
if gen == 2 then T.eq(data.items.CHARIZARDITE_X.index, 1721, "Gold keeps the Gen 3 number") end
T.check(data.items.MEGA_RING.keyItem == true or data.items.MEGA_RING.pocket == "KEY_ITEM", "the Mega Ring is a key item")
-- the moves
for _, id in ipairs({ "INFERNO_OVERDRIVE", "BREAKNECK_BLITZ", "TERA_BLAST" }) do
  T.check(data.moves[id] ~= nil, version .. ": " .. id .. " is a move")
end

-- a key item put away in the PC counts, as the hand-over counts it (Red: save.pcItems by id)
if gen == 1 then
  local save = require("src.core.Game").save
  if type(save) == "table" then
    local was = save.pcItems
    save.pcItems = {}
    local before = G.has("MEGA_RING")
    save.pcItems = { MEGA_RING = 1 }
    local after = G.has("MEGA_RING")
    save.pcItems = was
    T.check(not before and after, ("a Mega Ring put away in the PC still counts (%s -> %s)"):format(tostring(before), tostring(after)))
  end
end
G.has = function() return true end      -- (every key item in the Bag)
local function hold(w, id)
  local mon = w.mon("player")
  if gen == 1 then
    mon.extra = mon.extra or {}
    mon.extra.national_dex_gen3 = mon.extra.national_dex_gen3 or {}
    mon.extra.national_dex_gen3.item = id
  else
    mon.item = id
  end
end
local function setMoves(w, ids)
  local list = {}
  for i, id in ipairs(ids) do list[i] = { id = id, pp = 10, maxPp = 10 } end
  local b = w.battler("player")
  if gen == 1 then b.curMoves = list; b.mon.moves = list else b.moves = list end
  return list
end
local function action(w, list, i)
  if gen == 1 then return list[i] end
  return { kind = "move", move = list[i].id }
end
local function turn(w, list, i)
  Bt.turnStarted({ battle = w.battle, playerAction = action(w, list, i) })
  w.flush()
end
local function speciesNow(w)
  local b = w.battler("player")
  if gen == 1 then return b.__ndxFormId or b.mon.species end
  return b.species
end
local function has(list, v) for _, x in ipairs(list or {}) do if x == v then return true end end return false end

-- Mega Evolution
do
  local w = sim.fresh({ mine = "CHARIZARD", foe = "RATTATA", level = 50 })
  hold(w, "CHARIZARDITE_X")
  local list = setMoves(w, { "EMBER", "SCRATCH" })
  T.check(Bt.offers(w.battle).mega, "Charizard holding Charizardite X can Mega Evolve")
  T.eq(Bt.toggle(w.battle, 1), "mega", "the toggle picks Mega Evolution")
  turn(w, list, 1)
  T.eq(speciesNow(w), "CHARIZARD_MEGA_X", "Mega Charizard X")
  T.check(has(w.types("player"), "DRAGON"), "a Fire / Dragon type (" .. table.concat(w.types("player"), "/") .. ")")
  T.eq(Bt.markOf(w.battle, w.battler("player")), "mega", "marked Mega")
  T.check(not Bt.offers(w.battle).mega, "once a battle")
  local said = table.concat(w.texts(), " | ")
  T.check(said:find("MEGA RING", 1, true) ~= nil, "the stone reacts (" .. said .. ")")
end

-- not in a link battle
do
  local w = sim.fresh({ mine = "CHARIZARD", foe = "RATTATA", level = 50 })
  hold(w, "CHARIZARDITE_X")
  if gen == 1 then w.battle.kind = "link" else w.battle.linkBattle = true end
  T.check(next(Bt.offers(w.battle)) == nil, "nothing in a link battle")
end

-- Terastallization
do
  local w = sim.fresh({ mine = "CHARIZARD", foe = "RATTATA", level = 50 })
  local mon = w.mon("player")
  mon.extra = mon.extra or {}
  mon.extra.national_dex_gen3 = mon.extra.national_dex_gen3 or {}
  mon.extra.national_dex_gen3.teraType = "FIRE"
  T.eq(G.teraTypeOf(mon), "FIRE", "the Tera Type a shard gave")
  local list = setMoves(w, { "EMBER", "WATER_GUN", "WING_ATTACK", "FLAMETHROWER" })
  T.check(Bt.offers(w.battle).tera, "Terastallization on offer")
  Bt.gim(w.battle).pending = "tera"
  turn(w, list, 1)
  T.eq(table.concat(w.types("player"), "/"), "FIRE", "its type is its Tera Type")
  T.eq(Bt.markOf(w.battle, w.battler("player")), "tera", "marked Tera")
  local core, A = sim.mech.core, w.adapter()
  local u, t = w.battler("player"), w.battler("enemy")
  local function k(id) return core:fold("damageMult", 1, A, u, t, data.moves[id], { typeMult = 10 }) end
  T.check(math.abs(k("FLAMETHROWER") - 2 / 1.5) < 1e-6, "Fire moves: 2x STAB (" .. k("FLAMETHROWER") .. ")")
  T.check(math.abs(k("EMBER") - 2) < 1e-6, "Ember: 2x STAB at 60 power (" .. k("EMBER") .. ")")
  T.check(math.abs(k("WING_ATTACK") - 1.5) < 1e-6, "Flying moves keep 1.5x (" .. k("WING_ATTACK") .. ")")
  T.check(math.abs(k("WATER_GUN") - 1) < 1e-6, "Water moves: none")
end

-- a fresh Pokemon's Tera Type is one of its own types, with nothing written
do
  local w = sim.fresh({ mine = "CHARIZARD", foe = "RATTATA", level = 50 })
  local mon = w.mon("player")
  local t = G.teraTypeOf(mon)
  T.check(t == "FIRE" or t == "FLYING", "one of its own types (" .. tostring(t) .. ")")
  local x = type(mon.extra) == "table" and mon.extra.national_dex_gen3
  T.check(not (type(x) == "table" and x.teraType), "nothing written")
end

-- Z-Moves
do
  local w = sim.fresh({ mine = "CHARIZARD", foe = "RATTATA", level = 50 })
  hold(w, "FIRIUM_Z")
  local list = setMoves(w, { "EMBER", "SCRATCH" })
  local z = Bt.zFor(w.battle, 1)
  T.eq(z and z.id, "INFERNO_OVERDRIVE", "Ember becomes Inferno Overdrive")
  T.eq(z and z.power, 100, "at 100 power")
  T.eq(Bt.zFor(w.battle, 2), nil, "Scratch does not")
  Bt.gim(w.battle).pending = "z"
  turn(w, list, 1)
  local g = Bt.gim(w.battle)
  local zw = g.zs and g.zs[gen == 1 and w.mon("player") or w.battler("player")]
  T.eq(zw and zw.zid, "INFERNO_OVERDRIVE", "the Z-Move waits for the turn")
  local spec = sim.mech.specs and sim.mech.specs.INFERNO_OVERDRIVE
  T.check(spec ~= nil and spec.power(w.adapter(), w.battler("player")) == 100, "its power is the base move's")
  if gen == 1 then
    local def = w.battle:moveDef(list[1])
    T.eq(def and def.id, "INFERNO_OVERDRIVE", "the move used is the Z-Move")
    T.eq(w.battle:moveDef(list[2]).id, "SCRATCH", "the other moves stay")
    w.battle:performMove(w.battler("player"), w.battler("enemy"), list[1], false)
    T.eq(w.battler("player").lastMove, "EMBER", "after it, the battle remembers Ember (Mimic, Mirror Move)")
  else
    local hp = w.hp("enemy")
    w.battle:useMove(w.battler("player"), w.battler("enemy"), "EMBER")
    local used = false
    for _, ev in ipairs(w.battle.events or {}) do if ev.kind == "move" and ev.move == "INFERNO_OVERDRIVE" then used = true end end
    T.check(used, "the move used is the Z-Move")
    T.check(w.hp("enemy") < hp, "and it hit")
    T.eq(list[1].pp, 9, "Ember's PP spent")
    local v = w.battle:volatile(w.battler("player"))
    T.eq(v.lastMove, "EMBER", "after it, the battle remembers Ember (Sketch, Mimic, Encore, Mirror Move)")
    T.check(not has(v.usedMoves, "INFERNO_OVERDRIVE"), "and never the Z-Move")
  end
  T.check(not Bt.offers(w.battle).z, "once a battle")
end

-- Primal Reversion, as it comes in
do
  local w = sim.fresh({ mine = "GROUDON", foe = "RATTATA", level = 60 })
  hold(w, "RED_ORB")
  Bt.entered(w.battle, w.battler("player"))
  w.flush()
  T.eq(speciesNow(w), "GROUDON_PRIMAL", "Primal Groudon")
  T.eq(Bt.markOf(w.battle, w.battler("player")), "primal", "marked Primal")
  local core, A = sim.mech.core, w.adapter()
  T.eq(core.abilityOf(A, w.battler("player")), "DESOLATELAND", "Primal Groudon has Desolate Land")
  T.eq(A:weather(), "sun", "the extremely harsh sunlight comes with it")
  T.check(A:field().strong ~= nil, "a strong weather")
end

-- a foe's orb: no Primal Reversion (the player's side only, as on Gen 3)
do
  local w = sim.fresh({ mine = "RATTATA", foe = "GROUDON", level = 60 })
  local foe = w.mon("enemy")
  if gen == 1 then
    foe.extra = foe.extra or {}
    foe.extra.national_dex_gen3 = foe.extra.national_dex_gen3 or {}
    foe.extra.national_dex_gen3.item = "RED_ORB"
  else
    foe.item = "RED_ORB"
  end
  Bt.entered(w.battle, w.battler("enemy"))
  w.flush()
  local b = w.battler("enemy")
  local now = gen == 1 and (b.__ndxFormId or b.mon.species) or b.species
  T.eq(now, "GROUDON", "a foe's Groudon holding the Red Orb stays Groudon")
end

-- Ultra Burst, then (another turn) Ultra Necrozma's own Z-Move
do
  local w = sim.fresh({ mine = "NECROZMA_DUSK", foe = "RATTATA", level = 60 })
  hold(w, "ULTRANECROZIUM_Z")
  local list = setMoves(w, { "PHOTON_GEYSER" })
  T.check(Bt.offers(w.battle).ultra, "Dusk Mane Necrozma with Ultranecrozium Z can Ultra Burst")
  Bt.gim(w.battle).pending = "ultra"
  turn(w, list, 1)
  T.eq(speciesNow(w), "NECROZMA_ULTRA", "Ultra Necrozma")
  -- (the game counts the next turn only once its move is chosen: the menu still sees this one)
  local z = Bt.zFor(w.battle, 1)
  T.eq(z and z.id, "LIGHT_THAT_BURNS_THE_SKY", "then Photon Geyser: Light That Burns the Sky")
  T.check(Bt.offers(w.battle).z, "Z-Power on offer after its Ultra Burst")
end

-- a Mega's own ability as it changes: Mega Charizard Y's Drought
do
  local w = sim.fresh({ mine = "CHARIZARD", foe = "RATTATA", level = 50 })
  hold(w, "CHARIZARDITE_Y")
  local list = setMoves(w, { "EMBER", "SCRATCH" })
  Bt.gim(w.battle).pending = "mega"
  turn(w, list, 1)
  T.eq(speciesNow(w), "CHARIZARD_MEGA_Y", "Mega Charizard Y")
  local core, A = sim.mech.core, w.adapter()
  T.eq(core.abilityOf(A, w.battler("player")), "DROUGHT", "with Drought")
  T.eq(A:weather(), "sun", "the sunlight turns harsh as it Mega Evolves")
end

-- an Ability Patch (Solar Power) does not follow it into its Mega: Mega Charizard X has Tough Claws
do
  local w = sim.fresh({ mine = "CHARIZARD", foe = "RATTATA", level = 50 })
  hold(w, "CHARIZARDITE_X")
  local mon = w.mon("player")
  mon.extra = mon.extra or {}
  mon.extra.national_dex_gen3 = mon.extra.national_dex_gen3 or {}
  mon.extra.national_dex_gen3.hiddenAbility = true
  local core, A = sim.mech.core, w.adapter()
  T.eq(core.abilityOf(A, w.battler("player")), "SOLARPOWER", "a patched Charizard has Solar Power")
  local list = setMoves(w, { "EMBER", "SCRATCH" })
  Bt.gim(w.battle).pending = "mega"
  turn(w, list, 1)
  T.eq(core.abilityOf(A, w.battler("player")), "TOUGHCLAWS", "... and its Mega X has Tough Claws")
end

-- Mega Starmie has Starmie's Abilities (Legends: Z-A's data): each one keeps its own
for _, case in ipairs({ { 0, false, "ILLUMINATE" }, { 1, false, "NATURALCURE" }, { 0, true, "ANALYTIC" } }) do
  local w = sim.fresh({ mine = "STARMIE", foe = "RATTATA", level = 50 })
  hold(w, "STARMINITE")
  local mon = w.mon("player")
  mon.extra = mon.extra or {}
  mon.extra.national_dex_gen3 = mon.extra.national_dex_gen3 or {}
  mon.extra.national_dex_gen3.abilitySlot, mon.extra.national_dex_gen3.hiddenAbility = case[1], case[2] or nil
  local core, A = sim.mech.core, w.adapter()
  T.eq(core.abilityOf(A, w.battler("player")), case[3], "a Starmie with " .. case[3])
  local list = setMoves(w, { "WATER_GUN", "TACKLE" })
  Bt.gim(w.battle).pending = "mega"
  turn(w, list, 1)
  T.eq(speciesNow(w), "STARMIE_MEGA", "Mega Evolves")
  T.eq(core.abilityOf(A, w.battler("player")), case[3], "... and keeps it")
end

-- exports.gimmicks: the same calls as on Gen 3
do
  local X = api and api.gimmicks
  T.check(type(X) == "table" and X.version == 3, "exports.gimmicks is published (version 3)")
  if X then
    local w = sim.fresh({ mine = "CHARIZARD", foe = "RATTATA", level = 50 })
    local m = w.mon("player")
    hold(w, "CHARIZARDITE_Y")
    T.eq(X.megaFormOf(m), "CHARIZARD_MEGA_Y", "megaFormOf: Charizard holding Charizardite Y")
    hold(w, "FIRIUM_Z")
    T.eq(X.megaFormOf(m), nil, "megaFormOf: a Z-Crystal held, no Mega")
    local z = X.zMoveFor(m, "EMBER")
    T.eq(z and z.id, "INFERNO_OVERDRIVE", "zMoveFor: Ember with Firium Z")
    T.check(z and z.moveId ~= nil, "zMoveFor: its move here (" .. tostring(z and z.moveId) .. ")")
    local own = X.teraType(m)
    T.check(own == "FIRE" or own == "FLYING", "teraType: one of its own types (" .. tostring(own) .. ")")
    T.check(X.setTeraType(m, "WATER") == true and X.teraType(m) == "WATER", "setTeraType: WATER kept")
    local ok, why = X.setTeraType(m, "SOUND")
    T.check(ok == false and why == "type", "setTeraType: not a type")
    T.eq(#X.items(), #(G.data.items or {}), "items(): every gimmick item")
    -- version 2: trainers, as on Gen 3
    local hasWas = G.has
    G.has = function(id) return id == "MEGA_RING" end
    T.eq(X.foeAllowed("mega"), true, "foeAllowed: Mega Evolution with your Mega Ring")
    T.eq(X.foeAllowed("z"), false, "foeAllowed: no Z-Ring, no foe Z-Move")
    G.has = hasWas
    T.eq(X.zCrystalFor("FIRE"), "FIRIUM_Z", "zCrystalFor: Firium Z")
    T.eq(#X.megaStonesFor("CHARIZARD"), 2, "megaStonesFor: Charizard's two")
    T.eq(X.setTrainerPlanner(function() return nil end), true, "setTrainerPlanner takes a function")
    T.eq(X.setTrainerPlanner(nil), true, "... nil takes it away")
  end
end

-- ------------------------------------------------------------------ the foe's, by a trainer mod's plan
do
  local keys = {}
  local hasWas = G.has
  G.has = function(id) return keys[id] == true end
  local asked, plan = 0, nil
  Bt.setPlanner(function(info)
    asked = asked + 1
    return plan
  end)
  -- a Gym Leader's battle out of a fresh one: its trainer named, its party the foe
  local function gym(foe, mine)
    local w = sim.fresh({ mine = mine or "RATTATA", foe = foe, level = 50 })
    local b = w.battle
    if gen == 1 then
      b.kind, b.oppClass, b.partyIndex = "trainer", "OPP_BROCK", 1
      b.trainer = { name = "BROCK" }
      b.enemyParty, b.enemyIndex = { b.enemy.mon }, 1
    else
      b.wild = false
      b.trainer = { name = "FALKNER", classId = "FALKNER", memberId = "FALKNER1", party = { b.enemy } }
      b.enemyParty = { b.enemy }
    end
    return w
  end
  local function foeHold(w, id)
    local mon = w.mon("enemy")
    if gen == 1 then
      mon.extra = mon.extra or {}
      mon.extra.national_dex_gen3 = mon.extra.national_dex_gen3 or {}
      mon.extra.national_dex_gen3.item = id
    else
      mon.item = id
    end
  end
  local function foeMoves(w, ids)
    local list = {}
    for i, id in ipairs(ids) do list[i] = { id = id, pp = 10, maxPp = 10 } end
    local b = w.battler("enemy")
    if gen == 1 then b.curMoves = list; b.mon.moves = list else b.moves = list end
    return list
  end
  local function foeTurn(w, mineList, foeList, i)
    local ea = gen == 1 and foeList[i] or { kind = "move", id = foeList[i].id, move = foeList[i].id }
    Bt.turnStarted({ battle = w.battle, playerAction = action(w, mineList, 1), enemyAction = ea })
    w.flush()
  end
  local function foeSpecies(w)
    local b = w.battler("enemy")
    if gen == 1 then return b.__ndxFormId or b.mon.species end
    return b.species
  end

  -- no Mega Ring in your Bag: the foe never has one before you
  plan = { slot = 1, kind = "mega" }
  local w = gym("CHARIZARD")
  foeHold(w, "CHARIZARDITE_X")
  local mine, theirs = setMoves(w, { "TACKLE" }), foeMoves(w, { "EMBER" })
  foeTurn(w, mine, theirs, 1)
  T.eq(foeSpecies(w), "CHARIZARD", "foe: no Mega Ring in your Bag, no Mega Evolution")

  -- with it: Mega Charizard X, once, its line naming the trainer
  keys.MEGA_RING = true
  asked = 0
  w = gym("CHARIZARD")
  foeHold(w, "CHARIZARDITE_X")
  mine, theirs = setMoves(w, { "TACKLE" }), foeMoves(w, { "EMBER" })
  foeTurn(w, mine, theirs, 1)
  T.eq(foeSpecies(w), "CHARIZARD_MEGA_X", "foe: the Gym Leader's Charizard Mega Evolves")
  T.eq(Bt.markOf(w.battle, w.battler("enemy")), "mega", "(marked Mega)")
  local said = table.concat(w.texts(), " | ")
  T.check(said:find(gen == 1 and "BROCK" or "FALKNER", 1, true) ~= nil, "its line names the trainer (" .. said .. ")")
  if gen == 2 then w.battle.turn = (w.battle.turn or 0) + 1 else w.nextTurn() end
  T.eq(asked, 1, "the planner is asked once a battle")

  -- both sides the same turn: one each
  w = gym("CHARIZARD", "CHARIZARD")
  foeHold(w, "CHARIZARDITE_X")
  hold(w, "CHARIZARDITE_Y")
  mine, theirs = setMoves(w, { "EMBER" }), foeMoves(w, { "EMBER" })
  Bt.gim(w.battle).pending = "mega"
  foeTurn(w, mine, theirs, 1)
  T.check(speciesNow(w) == "CHARIZARD_MEGA_Y" and foeSpecies(w) == "CHARIZARD_MEGA_X",
    "both Mega Evolve the same turn (" .. tostring(speciesNow(w)) .. ", " .. tostring(foeSpecies(w)) .. ")")

  -- the plan names a party Pokemon: another isn't changed
  plan = { slot = 2, kind = "mega" }
  w = gym("CHARIZARD")
  foeHold(w, "CHARIZARDITE_X")
  mine, theirs = setMoves(w, { "TACKLE" }), foeMoves(w, { "EMBER" })
  foeTurn(w, mine, theirs, 1)
  T.eq(foeSpecies(w), "CHARIZARD", "foe: only the plan's Pokemon")

  -- a wild battle never asks
  asked = 0
  plan = { slot = 1, kind = "mega" }
  w = sim.fresh({ mine = "RATTATA", foe = "CHARIZARD", level = 50 })
  mine, theirs = setMoves(w, { "TACKLE" }), foeMoves(w, { "EMBER" })
  foeTurn(w, mine, theirs, 1)
  T.eq(asked, 0, "a wild battle: the planner isn't asked")

  -- Terastallization into the planned type
  keys.TERA_ORB = true
  plan = { slot = 1, kind = "tera", teraType = "FIRE" }
  w = gym("GEODUDE")
  mine, theirs = setMoves(w, { "TACKLE" }), foeMoves(w, { "TACKLE" })
  foeTurn(w, mine, theirs, 1)
  T.eq(table.concat(w.types("enemy"), "/"), "FIRE", "foe: Terastallized into the trainer's Fire type")
  local x = w.mon("enemy").extra
  T.check(not (type(x) == "table" and type(x.national_dex_gen3) == "table" and x.national_dex_gen3.teraType),
    "nothing is written on the Pokemon")

  -- a Z-Move: its chosen move's
  keys.Z_RING = true
  plan = { slot = 1, kind = "z" }
  w = gym("CHARMANDER")
  foeHold(w, "FIRIUM_Z")
  mine, theirs = setMoves(w, { "TACKLE" }), foeMoves(w, { "EMBER" })
  foeTurn(w, mine, theirs, 1)
  local g = Bt.gim(w.battle)
  local zf = g.zs and g.zs[gen == 1 and w.mon("enemy") or w.battler("enemy")]
  T.eq(zf and zf.zid, "INFERNO_OVERDRIVE", "foe: Ember becomes Inferno Overdrive")
  -- Normalium Z's Tackle against a Ghost: kept for later
  w = gym("RATTATA", "GASTLY")
  foeHold(w, "NORMALIUM_Z")
  mine, theirs = setMoves(w, { "LICK" }), foeMoves(w, { "TACKLE" })
  foeTurn(w, mine, theirs, 1)
  g = Bt.gim(w.battle)
  T.check(not (g.zs and next(g.zs)), "foe: no Z-Move the target is immune to")

  -- a move the battle made it use (a rampage: Thrash, Outrage) is never turned into a Z-Move
  w = gym("CHARMANDER")
  foeHold(w, "FIRIUM_Z")
  mine, theirs = setMoves(w, { "TACKLE" }), foeMoves(w, { "EMBER" })
  if gen == 1 then
    local eb = w.battler("enemy")
    eb.thrashTurns, eb.thrashMove = 2, theirs[1]
  else
    local v = w.battle:volatile(w.battler("enemy"))
    v.rampageTurns, v.rampageMove = 2, theirs[1].id
  end
  T.check(Bt.lockedIn(w.battle, w.battler("enemy")), "(the foe is locked into its move)")
  foeTurn(w, mine, theirs, 1)
  g = Bt.gim(w.battle)
  T.check(not (g.zs and next(g.zs)), "foe: no Z-Move out of a locked-in move")
  w = gym("CHARMANDER")
  T.check(not Bt.lockedIn(w.battle, w.battler("enemy")), "(a fresh foe is not locked in)")

  -- Ogerpon keeps its own Tera Type over the trainer's
  keys.TERA_ORB = true
  plan = { slot = 1, kind = "tera", teraType = "FIRE" }
  w = gym("OGERPON")
  mine, theirs = setMoves(w, { "TACKLE" }), foeMoves(w, { "TACKLE" })
  foeTurn(w, mine, theirs, 1)
  local og = Bt.gim(w.battle).tera
  T.eq(og and og[gen == 1 and w.mon("enemy") or w.battler("enemy")], "GRASS",
    "foe: Ogerpon Terastallizes into its own Grass, not the plan's Fire")
  T.eq(table.concat(w.types("enemy"), "/"), "GRASS", "(its type is Grass)")

  -- the cut-in of a foe's change: from its side, with its trainer
  local L = G.look
  local mech = api._mech
  if L and L.specFor and mech and mech.adapter then
    w = gym("CHARIZARD")
    local A = mech.adapter.adapter(w.battle, mech.deps)
    local spec = L.specFor(A, w.battler("enemy"), "mega", {})
    T.check(spec.opposes == true and spec.wild == false, "a trainer's Pokemon: its scene has its trainer")
    local mineSpec = L.specFor(A, w.battler("player"), "mega", {})
    T.check(mineSpec.opposes == false and mineSpec.wild == false, "yours: your own trainer")
    if gen == 1 then
      w.battle.trainerPic, w.battle.playerBackPic = "FOE", "YOU"
      w.battle.picImage = function(_, p) return { tag = p } end
      spec.screen, mineSpec.screen = w.battle, w.battle
    else
      local screen = { enemyTrainerImage = { tag = "FOE" }, playerBackImage = { tag = "YOU" } }
      spec.screen, mineSpec.screen = screen, screen
    end
    T.eq((L.trainerImage(spec) or {}).tag, "FOE", "the foe's scene shows its trainer's picture")
    T.eq((L.trainerImage(mineSpec) or {}).tag, "YOU", "yours shows your back")
    local ww = sim.fresh({ mine = "RATTATA", foe = "CHARIZARD", level = 50 })
    local Aw = mech.adapter.adapter(ww.battle, mech.deps)
    T.check(L.specFor(Aw, ww.battler("enemy"), "primal", {}).wild == true, "a wild Pokemon: no trainer")
  else
    T.check(false, "the look's spec and the mech adapter are reachable")
  end

  Bt.setPlanner(nil)
  G.has = hasWas
end

sim.release()
T.finish("national_dex_gen3 battle gimmicks (" .. version .. ")")
