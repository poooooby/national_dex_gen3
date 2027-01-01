-- Standalone: luajit mods/national_dex_gen3/tests/gen12_mech_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
-- The mechanics layer (src/gen12/mech/, src/gen12/battle/): every newer move with no cart effect
-- runs on a mechanic of its own, through each game's adapter, and each family does what it says.
-- Battles come from tests/_gen12.lua's H.sim; "low" rolls land every accuracy and chance roll.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")
local Moves = H.module("src/gen12/moves.lua")
local api = H.module("data/gen12/api/moves.lua")

-- the moves each game must run on the layer: no cart effect there, not doubles-only
local function expected(gen)
  local maxMove = gen == 1 and 165 or 251
  local out = {}
  local rows = H.module("data/gen12/moves.lua")
  Moves.ownFacts(rows, gen, api)
  for _, r in ipairs(rows) do
    if r.n > maxMove and not r["gen" .. gen] and r.mech and not r.mech.doubles then out[#out + 1] = r.id end
  end
  return out
end

for _, version in ipairs(H.versions()) do
  local sim = H.sim(version)
  local gen, data = sim.gen, sim.data
  T.check(sim.mech ~= nil, version .. ": the mechanics layer is loaded")

  -- coverage: how many of the moves that need a mechanic have one (the rest are still stand-ins)
  local want, have = expected(gen), 0
  for _, id in ipairs(want) do
    if data.moves[id] and tostring(data.moves[id].effect):find("^NDX_M_") then have = have + 1 end
  end
  print(("  %s: %d of %d newer moves run on the mechanics layer"):format(version, have, #want))
  T.eq(have + #sim.mech.missing, #want, version .. ": every such move is either real or reported missing")

  -- the adapter's facts, the same on both games
  local w = sim.fresh({ mine = "ALAKAZAM", foe = "GENGAR" })
  local A = w.A
  local me, foe = w.battler("player"), w.battler("enemy")
  T.eq(A:foe(me), foe, version .. ": A:foe")
  T.eq(A:sideName(foe), "enemy", version .. ": A:sideName")
  T.check(A:hasType(foe, "GHOST") and A:hasType(me, "PSYCHIC"), version .. ": A:types in modern names")
  T.eq(A:hp(me), A:maxHp(me), version .. ": A:hp / A:maxHp")
  A:vol(me).mark = true
  T.check(A:vol(me).mark and not A:vol(foe).mark, version .. ": A:vol is the battler's own")
  A:side(me).mark = 1
  T.check(A:side("player").mark == 1 and not A:side("enemy").mark, version .. ": A:side")
  A:field().mark = 2
  T.eq(A:field().mark, 2, version .. ": A:field")

  -- a stat change both ways, as the cart prints it; Red's SPECIAL takes Sp. Atk's
  T.check(A:stages(me, { spAtk = 2 }), version .. ": A:stages raises")
  T.eq(w.stage("player", "spAtk"), 2, version .. ": Sp. Atk +2")
  T.check(A:stages(foe, { attack = -1 }, { from = me }), version .. ": A:stages lowers the foe")
  T.eq(w.stage("enemy", "attack"), -1, version .. ": Attack -1")
  T.check(A:ailment(foe, "BURN", { from = me }) and w.status("enemy") == "BRN", version .. ": A:ailment")

  -- the `extra` moves through the layer
  w = sim.fresh()
  local hp = w.hp("enemy")
  w.use("CLOSE_COMBAT")
  T.check(w.hp("enemy") < hp and w.stage("player", "defense") == -1, version .. ": Close Combat")

  -- every move on the layer runs both ways without an error (low and high rolls)
  local failed, first = 0, nil
  for _, id in ipairs(want) do
    if data.moves[id] and tostring(data.moves[id].effect):find("^NDX_M_") then
      for _, roll in ipairs({ "low", "high" }) do
        for _, side in ipairs({ "player", "enemy" }) do
          local x = sim.fresh({ roll = roll })
          local ok, err = pcall(x.use, id, side)
          if not ok then failed = failed + 1; first = first or (id .. ": " .. tostring(err)) end
        end
      end
    end
  end
  T.eq(failed, 0, version .. ": every layer move runs" .. (first and (" -- " .. first) or ""))

  -- simple moves from PokeAPI's modern facts (src/gen12/mech/meta.lua)
  local function use(id, o)
    local x = sim.fresh(o)
    x.hp0 = x.hp("enemy")
    x.use(id)
    return x
  end
  w = use("TAIL_GLOW")
  T.eq(w.stage("player", "spAtk"), 3, version .. ": Tail Glow: Sp. Atk +3 (Gen 9)")
  w = use("CHARM")
  if gen == 2 then
    T.eq(w.stage("enemy", "attack"), -2, version .. ": Charm: Attack -2")
  else
    T.eq(w.stage("enemy", "attack"), -2, version .. ": Charm (new on Red): Attack -2")
  end
  w = use("POISON_FANG")
  T.eq(w.status("enemy"), "TOX", version .. ": Poison Fang badly poisons")
  w = use("DUAL_CHOP", { foe = "SNORLAX", level = 20, foeLevel = 70 })
  local said = table.concat(w.texts(), " | ")
  T.check(said:find("2 times") ~= nil, version .. ": Dual Chop hits twice (" .. said .. ")")
  w = use("OVERHEAT")
  T.eq(w.stage("player", "spAtk"), -2, version .. ": Overheat: the user's Sp. Atk -2")
  w = use("TOXIC_THREAD")
  T.check(w.status("enemy") == "PSN" and w.stage("enemy", "speed") == -1, version .. ": Toxic Thread")
  w = use("SWAGGER")
  T.eq(w.stage("enemy", "attack"), 2, version .. ": Swagger: the foe's Attack +2")

  -- damage-formula moves (src/gen12/mech/power.lua)
  local specs = sim.mech.specs
  local function power(id, x)
    local m = data.moves[id]
    return specs[id].power(x.A, x.battler("player"), x.battler("enemy"), m)
  end
  w = sim.fresh({ mine = "PRIMEAPE", foe = "SNORLAX", level = 50, foeLevel = 50 })
  T.eq(power("RAGE_FIST", w), 50, version .. ": Rage Fist starts at 50")
  w.use("TACKLE", "enemy"); w.use("TACKLE", "enemy")
  T.eq(power("RAGE_FIST", w), 150, version .. ": +50 for each hit taken (2)")
  T.eq(power("HEX", w), 65, version .. ": Hex 65 against a healthy target")
  w.A:ailment(w.battler("enemy"), "BURN", {})
  T.eq(power("HEX", w), 130, version .. ": Hex doubles against a status")
  T.eq(power("HEAVY_SLAM", w), 40, version .. ": Heavy Slam: light against heavy (40)")
  w = sim.fresh({ mine = "SNORLAX", foe = "PIDGEY" })
  T.eq(power("HEAVY_SLAM", w), 120, version .. ": Heavy Slam: Snorlax on a Pidgey (120)")
  T.check(power("GYRO_BALL", w) > 25, version .. ": Gyro Ball: slow user, fast target")
  w = sim.fresh({ foe = "SNORLAX", setup = function(x) x.mon("player").hp = 10 end })
  w.use("ENDEAVOR")
  T.eq(w.hp("enemy"), 10, version .. ": Endeavor cuts the target to the user's HP")
  w = sim.fresh({ foe = "SNORLAX" })
  hp = w.hp("enemy")
  w.use("SUCKER_PUNCH")
  T.eq(w.hp("enemy"), hp, version .. ": Sucker Punch fails when the target is not attacking")
  w = sim.fresh({ foe = "SNORLAX", level = 30, foeLevel = 70 })
  hp = w.hp("enemy")
  w.use("FAKE_OUT")
  T.check(w.hp("enemy") < hp, version .. ": Fake Out on the first turn")
  hp = w.hp("enemy")
  w.use("FAKE_OUT")
  T.eq(w.hp("enemy"), hp, version .. ": and only then")
  w = sim.fresh({ level = 50, foeLevel = 30 })
  w.use("SHEER_COLD")
  T.eq(w.hp("enemy"), 0, version .. ": Sheer Cold (one-hit KO)")
  w = sim.fresh({ foe = "SNORLAX", level = 50, foeLevel = 70 })
  local mine = w.hp("player")
  w.use("FINAL_GAMBIT")
  T.check(w.hp("player") == 0, version .. ": Final Gambit: the user faints (" .. mine .. ")")

  -- the field (src/gen12/mech/field.lua)
  local core = sim.mech.core
  w = sim.fresh({ mine = "GOLEM", foe = "RATTATA" })
  w.use("SANDSTORM")
  T.eq(w.A:weather(), "sand", version .. ": Sandstorm (Gold's own on Gold)")
  hp = w.hp("enemy")
  local golem = w.hp("player")
  w.endTurn()
  T.check(w.hp("enemy") < hp and w.hp("player") == golem, version .. ": the sandstorm chips a Rattata, not a Golem")
  w = sim.fresh({ foe = "RATTATA" })
  w.use("HAIL")
  T.eq(w.A:weather(), "hail", version .. ": Hail")
  hp = w.hp("enemy")
  w.endTurn()
  T.check(w.hp("enemy") < hp, version .. ": hail chips the foe")
  w = sim.fresh({ foe = "SNORLAX" })
  w.use("PROTECT", "enemy")
  hp = w.hp("enemy")
  w.use("TACKLE")
  T.eq(w.hp("enemy"), hp, version .. ": Protect stops a Tackle")
  said = table.concat(w.texts(), " | ")
  -- (Gold's own line is in capitals: "PROTECTED itself!")
  T.check(said:lower():find("protected itself") ~= nil, version .. ": \"protected itself\"")
  w = sim.fresh({ foe = "SNORLAX" })
  w.use("STEALTH_ROCK")
  T.check(w.A:side("enemy").hazards and w.A:side("enemy").hazards.rocks, version .. ": Stealth Rock on the foe's side")
  hp = w.hp("enemy")
  core:fire("switchedIn", w.A, { battler = w.battler("enemy") })
  T.check(w.hp("enemy") < hp, version .. ": and it hurts the next one in")
  w = sim.fresh()
  local s0 = w.A:speed(w.battler("player"))
  w.use("TAILWIND")
  T.eq(core:fold("speed", s0, w.A, w.battler("player")), s0 * 2, version .. ": Tailwind doubles Speed")
  w.use("TRICK_ROOM")
  T.check(core:ask("trickRoom", w.A), version .. ": Trick Room")
  w = sim.fresh({ mine = "PIKACHU" })
  w.use("ELECTRIC_TERRAIN")
  local thunder = data.moves.THUNDERBOLT
  T.eq(core:fold("damageMult", 1, w.A, w.battler("player"), w.battler("enemy"), thunder, {}), 1.3,
    version .. ": Electric Terrain boosts a grounded Electric move")
  T.check(not w.A:ailment(w.battler("enemy"), "SLEEP", {}), version .. ": and keeps the grounded asleep... awake")
  w.A:damage(w.battler("player"), 30)
  w.use("REST")
  T.eq(w.status("player"), nil, version .. ": Rest fails on it")
  w.use("YAWN")
  T.eq(w.A:vol(w.battler("enemy")).yawn, nil, version .. ": and so does Yawn")
  w = sim.fresh()
  w.A:damage(w.battler("player"), 30)
  w.use("REST")
  T.eq(w.status("player"), "SLP", version .. ": (Rest works with no terrain)")
  w = sim.fresh()
  w.A:setItem(w.battler("player"), "TERRAIN_EXTENDER")
  w.use("ELECTRIC_TERRAIN")
  T.eq(w.A:field().terrain.turns, 8, version .. ": a Terrain Extender makes it last 8 turns")
  do
    local cls = getmetatable(w.A).__index
    local callMove, called = cls.callMove, nil
    cls.callMove = function(self, u, t, id) called = id; return callMove(self, u, t, id) end
    w = sim.fresh()
    w.use("NATURE_POWER")
    T.eq(called, "TRI_ATTACK", version .. ": Nature Power is Tri Attack with no terrain")
    w = sim.fresh()
    w.use("ELECTRIC_TERRAIN")
    w.use("NATURE_POWER")
    T.eq(called, "THUNDERBOLT", version .. ": and Thunderbolt on Electric Terrain")
    cls.callMove = callMove
  end
  w = sim.fresh()
  w.use("SAFEGUARD", "enemy")
  T.check(not w.A:ailment(w.battler("enemy"), "BURN", { from = w.battler("player") }), version .. ": Safeguard")
  w = sim.fresh()
  w.use("HAIL")
  w.use("AURORA_VEIL", "enemy")
  T.eq(core:fold("damageMult", 1, w.A, w.battler("player"), w.battler("enemy"), data.moves.TACKLE, {}), 0.5,
    version .. ": Aurora Veil halves a hit")

  -- conditions (src/gen12/mech/volatile.lua)
  w = sim.fresh()
  w.use("TAUNT", "enemy")
  w.use("SWORDS_DANCE")
  T.eq(w.stage("player", "attack"), 0, version .. ": Taunt stops Swords Dance")
  w = sim.fresh()
  w.use("BELLY_DRUM")
  T.check(w.stage("player", "attack") == 6 and w.hp("player") <= math.ceil(w.maxHp("player") / 2) + 1,
    version .. ": Belly Drum")
  w = sim.fresh({ foe = "CHARMANDER" })
  w.use("SOAK")
  T.check(#w.types("enemy") == 1 and w.types("enemy")[1] == "WATER", version .. ": Soak makes it Water")
  w = sim.fresh()
  w.use("MAGNET_RISE", "enemy")
  T.check(core:ask("immune", w.A, w.battler("player"), w.battler("enemy"), data.moves.EARTHQUAKE),
    version .. ": Magnet Rise: Ground moves miss it")
  w = sim.fresh({ foe = "SNORLAX", level = 30, foeLevel = 70 })
  w.use("STOCKPILE"); w.use("STOCKPILE")
  hp = w.hp("enemy")
  w.use("SPIT_UP")
  T.check(w.hp("enemy") < hp and (w.A:vol(w.battler("player")).stockpile or 0) == 0, version .. ": Stockpile, Spit Up")
  w = sim.fresh({ foe = "RATTATA" })
  w.use("WISH")
  w.mon("player").hp = 10
  w.nextTurn()
  w.endTurn()
  T.check(w.hp("player") > 10, version .. ": Wish heals the next turn")
  w = sim.fresh()
  w.use("INGRAIN")
  w.mon("player").hp = 10
  w.endTurn()
  T.check(w.hp("player") > 10, version .. ": Ingrain heals at the end of the turn")
  w = sim.fresh({ level = 50, foeLevel = 50 })
  w.use("PERISH_SONG")
  -- the turn it is sung, and three more
  for _ = 1, 3 do w.endTurn() end
  T.check(w.hp("enemy") > 0, version .. ": Perish Song leaves it three turns")
  w.endTurn()
  T.check(w.hp("enemy") == 0, version .. ": Perish Song")
  w = sim.fresh()
  w.use("GEOMANCY")
  T.eq(w.stage("player", "spAtk"), 0, version .. ": Geomancy charges first")
  w = sim.fresh()
  w.use("HEAL_BLOCK", "enemy")
  w.mon("player").hp = 10
  w.use("RECOVER")
  T.eq(w.hp("player"), 10, version .. ": Heal Block stops Recover")

  -- switching (src/gen12/mech/switching.lua)
  w = sim.fresh({ mine = "SCYTHER", party = { "PIKACHU" }, foe = "SNORLAX", level = 30, foeLevel = 70 })
  w.use("U_TURN")
  w.flush()
  T.eq(w.A:species(w.battler("player")), "PIKACHU", version .. ": U-turn brings in the next Pokemon")
  w = sim.fresh({ party = { "PIKACHU" } })
  w.use("SWORDS_DANCE")
  w.use("BATON_PASS")
  w.flush()
  T.check(w.A:species(w.battler("player")) == "PIKACHU" and w.stage("player", "attack") == 2,
    version .. ": Baton Pass carries the stages")
  w = sim.fresh({ party = { "PIKACHU" } })
  w.use("MEAN_LOOK", "enemy")
  -- Gold's own Mean Look locks Gold's own way; Red's is ours
  T.check(gen == 2 and w.battle:switchLocked() or core:ask("trapped", w.A, w.battler("player")) ~= nil,
    version .. ": Mean Look traps")
  w = sim.fresh({ party = { "PIKACHU" } })
  w.use("NO_RETREAT")
  T.check(gen == 1 and core:ask("trapped", w.A, w.battler("player")) ~= nil or (gen == 2 and w.battle:switchLocked()),
    version .. ": No Retreat keeps the user in")

  -- natures and gender (src/gen12/mech/traits.lua)
  local Traits = core.traits
  local modest = { attack = 0, defense = 0, speed = 0, special = 15 }      -- index 15: MODEST
  T.eq(Traits.nature(modest), "MODEST", version .. ": a nature from the DVs")
  local base = { hp = 100, attack = 100, defense = 100, speed = 100, special = 100,
    specialAttack = 100, specialDefense = 100 }
  local function copyStats() local c = {} for k, v in pairs(base) do c[k] = v end return c end
  local applied = Traits.apply(copyStats(), modest, gen)
  T.eq(applied.attack, 90, version .. ": Modest lowers Attack")
  if gen == 1 then
    T.eq(applied.special, 110, version .. ": and raises Red's SPECIAL")
  else
    T.eq(applied.specialAttack, 110, version .. ": and raises Sp. Atk")
  end
  w = sim.fresh({ mine = "NIDORAN_F", foe = "NIDORAN_M" })
  T.eq(core:ask("gender", w.A, w.battler("player")), "F", version .. ": Nidoran F is female")
  T.eq(core:ask("gender", w.A, w.battler("enemy")), "M", version .. ": Nidoran M is male")
  w.use("ATTRACT")
  T.check(gen == 2 or w.A:vol(w.battler("enemy")).attract ~= nil, version .. ": Attract (Red's ours)")

  -- held items and the moves that use them (src/gen12/mech/held.lua, src/gen12/held_red.lua)
  T.check(data.items.LEFTOVERS ~= nil, version .. ": Leftovers is an item")
  w = sim.fresh()
  w.A:setItem(w.battler("player"), "LEFTOVERS")
  w.mon("player").hp = 10
  w.endTurn()
  T.check(w.hp("player") > 10, version .. ": Leftovers heals at the end of the turn")
  w = sim.fresh({ foe = "SNORLAX", level = 30, foeLevel = 70 })
  w.A:setItem(w.battler("enemy"), "LEFTOVERS")
  w.use("KNOCK_OFF")
  T.eq(w.A:item(w.battler("enemy")), nil, version .. ": Knock Off knocks the item off")
  w = sim.fresh({ foe = "SNORLAX", level = 70, foeLevel = 30 })
  w.A:setItem(w.battler("player"), "LEFTOVERS")
  w.use("KNOCK_OFF", "enemy")
  T.eq(w.A:item(w.battler("player")), nil, version .. ": your item knocked off for the battle")
  core:fire("battleEnded", w.A, {})
  T.eq(w.A:item(w.battler("player")), "LEFTOVERS", version .. ": and given back after it")
  w = sim.fresh()
  w.A:setItem(w.battler("player"), "CHARCOAL")
  w.use("TRICK")
  T.check(w.A:item(w.battler("enemy")) == "CHARCOAL" and w.A:item(w.battler("player")) == nil, version .. ": Trick")
  w = sim.fresh({ foe = "SNORLAX", level = 30, foeLevel = 70 })
  w.A:setItem(w.battler("player"), "CHARCOAL")
  w.use("FLING")
  T.eq(w.A:item(w.battler("player")), nil, version .. ": Fling throws the item")

  -- abilities (src/gen12/mech/abilities.lua): the first of the species' list for an even
  -- Defense DV, the second for an odd one
  local function first(x, side) x.mon(side).dvs.defense = 0; x.A:vol(x.battler(side)).abilityEntered = nil end
  local function second(x, side) x.mon(side).dvs.defense = 1; x.A:vol(x.battler(side)).abilityEntered = nil end
  w = sim.fresh({ mine = "GYARADOS", foe = "RATTATA" })
  first(w, "player")
  T.eq(core.abilityOf(w.A, w.battler("player")), "INTIMIDATE", version .. ": Gyarados has Intimidate")
  w.A:setStage(w.battler("enemy"), "attack", 0)
  core:fire("switchedIn", w.A, { battler = w.battler("player") })
  T.eq(w.stage("enemy", "attack"), -1, version .. ": Intimidate lowers the foe's Attack")
  w = sim.fresh({ mine = "KOFFING" })
  first(w, "player")
  T.check(core:ask("immune", w.A, w.battler("enemy"), w.battler("player"), data.moves.EARTHQUAKE),
    version .. ": Levitate: Ground moves miss")
  w = sim.fresh({ mine = "LAPRAS" })
  first(w, "player")
  w.mon("player").hp = 10
  T.check(core:ask("immune", w.A, w.battler("enemy"), w.battler("player"), data.moves.WATER_GUN)
    and w.hp("player") > 10, version .. ": Water Absorb takes Water moves and heals")
  w = sim.fresh({ mine = "MAGIKARP" })
  first(w, "player")
  local sp = w.A:speed(w.battler("player"))
  w.A:setWeather("rain", 5)
  T.eq(core:fold("speed", sp, w.A, w.battler("player")), sp * 2, version .. ": Swift Swim in the rain")
  w = sim.fresh({ mine = "GEODUDE", foe = "MACHAMP", level = 10, foeLevel = 90 })
  second(w, "player")
  T.eq(core.abilityOf(w.A, w.battler("player")), "STURDY", version .. ": Geodude's second ability, Sturdy")
  w.use("KARATE_CHOP", "enemy")
  T.eq(w.hp("player"), 1, version .. ": Sturdy survives at full HP")
  w = sim.fresh({ mine = "GYARADOS", foe = "PIKACHU" })
  first(w, "player"); first(w, "enemy")
  w.use("SKILL_SWAP")
  T.eq(core.abilityOf(w.A, w.battler("player")), "STATIC", version .. ": Skill Swap")
  -- abilities that only hold in a weather or a terrain
  w = sim.fresh({ mine = "LEAFEON" })
  first(w, "player")
  T.eq(core.abilityOf(w.A, w.battler("player")), "LEAFGUARD", version .. ": Leafeon has Leaf Guard")
  T.eq(core:ask("blockStatus", w.A, w.battler("player"), "PAR"), nil, version .. ": Leaf Guard does nothing out of the sun")
  w.A:setWeather("sun", 5)
  T.check(core:ask("blockStatus", w.A, w.battler("player"), "PAR") ~= nil, version .. ": Leaf Guard in the sun")
  w = sim.fresh({ mine = "RAICHU_ALOLA" })
  first(w, "player")
  T.eq(core.abilityOf(w.A, w.battler("player")), "SURGESURFER", version .. ": Alolan Raichu has Surge Surfer")
  sp = w.A:speed(w.battler("player"))
  T.eq(core:fold("speed", sp, w.A, w.battler("player")), sp, version .. ": Surge Surfer does nothing without a terrain")
  w.A:field().terrain = { kind = "ELECTRIC", turns = 5 }
  T.eq(core:fold("speed", sp, w.A, w.battler("player")), sp * 2, version .. ": Surge Surfer on Electric Terrain")
  -- accuracy multipliers and an ability that acts as its Pokemon leaves
  w = sim.fresh({ mine = "BUTTERFREE" })
  first(w, "player")
  T.eq(core:fold("accuracyScale", 1, w.A, w.battler("player"), w.battler("enemy"), data.moves.SLEEP_POWDER), 1.3,
    version .. ": Compound Eyes")
  w = sim.fresh({ mine = "CORSOLA" })
  first(w, "player")
  T.eq(core.abilityOf(w.A, w.battler("player")), "HUSTLE", version .. ": Corsola has Hustle")
  T.check(math.abs(core:fold("accuracyScale", 1, w.A, w.battler("player"), w.battler("enemy"), data.moves.TACKLE) - 0.8) < 1e-9,
    version .. ": Hustle: physical moves 0.8")
  w = sim.fresh({ mine = "MIENFOO" })
  second(w, "player")
  T.eq(core.abilityOf(w.A, w.battler("player")), "REGENERATOR", version .. ": Mienfoo's Regenerator")
  local max = w.A:maxHp(w.battler("player"))
  w.mon("player").hp = 1
  core:fire("switchedIn", w.A, { battler = w.battler("enemy"), previous = w.battler("player") })
  T.eq(w.mon("player").hp, 1 + math.floor(max * 0.3333), version .. ": Regenerator heals a third as it leaves")

  -- Corrosion, Imposter, Illusion, Ball Fetch, Honey Gather (src/gen12/mech/abilities_more.lua)
  local function give(x, side, id) x.A:vol(x.battler(side)).ability = id end
  w = sim.fresh({ mine = "GRIMER", foe = "MAGNEMITE" })
  w.use("TOXIC")
  T.eq(w.status("enemy"), nil, version .. ": Toxic does not poison a Steel type")
  w = sim.fresh({ mine = "GRIMER", foe = "MAGNEMITE" })
  give(w, "player", "CORROSION")
  w.use("TOXIC")
  T.check(w.status("enemy") == "TOX" or w.status("enemy") == "PSN", version .. ": Corrosion poisons a Steel type ("
    .. tostring(w.status("enemy")) .. ")")
  w = sim.fresh({ mine = "GRIMER", foe = "EKANS" })
  give(w, "player", "CORROSION")
  w.use("TOXIC")
  T.check(w.status("enemy") ~= nil, version .. ": ... and a Poison type")
  w = sim.fresh({ mine = "DITTO", foe = "PIKACHU" })
  give(w, "player", "IMPOSTER")
  core:fire("switchedIn", w.A, { battler = w.battler("player") })
  w.flush()
  T.check(w.A:hasType(w.battler("player"), "ELECTRIC"), version .. ": Imposter: Ditto comes in as the foe")
  local knows = false
  for _, mv in ipairs(w.A:moves(w.battler("player"))) do if mv.id == w.A:moves(w.battler("enemy"))[1].id then knows = true end end
  T.check(knows, version .. ": ... with its moves")
  w = sim.fresh({ mine = "ZORUA", party = { "PIDGEY" }, foe = "RATTATA" })
  give(w, "player", "ILLUSION")
  core:fire("switchedIn", w.A, { battler = w.battler("player") })
  T.check(w.A:name(w.battler("player")):find("PIDGEY") ~= nil, version .. ": Illusion: Zorua goes by the last Pokemon's name ("
    .. w.A:name(w.battler("player")) .. ")")
  w.use("TACKLE", "enemy")
  w.flush()
  T.check(w.A:name(w.battler("player")):find("ZORUA") ~= nil, version .. ": ... until a hit")
  local woreOff = false
  for _, t in ipairs(w.texts()) do if t:gsub("\n", " "):find("illusion wore off") then woreOff = true end end
  T.check(woreOff, version .. ": ... which says so")
  w = sim.fresh({ mine = "ZORUA", foe = "RATTATA" })
  give(w, "player", "ILLUSION")
  core:fire("switchedIn", w.A, { battler = w.battler("player") })
  T.check(w.A:name(w.battler("player")):find("ZORUA") ~= nil, version .. ": ... nobody to pass for when it is alone")
  w = sim.fresh({ mine = "RATTATA", foe = "PIDGEY" })
  give(w, "player", "BALLFETCH")
  core.lastAdapter = w.A
  require("src.mods.Runtime").emit("battle.ball_thrown", { battle = w.battle, ball = "POKE_BALL", caught = false })
  w.endTurn()
  T.eq(w.A:item(w.battler("player")), "POKE_BALL", version .. ": Ball Fetch picks up the ball that missed")
  w = sim.fresh({ mine = "COMBEE", foe = "PIDGEY", level = 100 })
  first(w, "player")
  T.eq(core.abilityForMon(data.pokemon.COMBEE, w.mon("player").dvs, w.mon("player")), "HONEYGATHER",
    version .. ": Combee has Honey Gather")
  -- recoil taken, counted for White-Striped Basculin (src/gen12/evolutions.lua)
  for _, move in ipairs({ "DOUBLE_EDGE", "WAVE_CRASH" }) do
    local xb = sim.fresh({ mine = "BASCULIN_WHITE_STRIPED", foe = "SNORLAX", level = 50 })
    local hp0 = xb.hp("player")
    xb.use(move)
    xb.flush()
    local bagB = xb.mon("player").extra and xb.mon("player").extra.national_dex_gen3
    T.check(bagB and (bagB.recoilTaken or 0) > 0 and bagB.recoilTaken == hp0 - xb.hp("player"),
      version .. ": the recoil " .. move .. " costs is counted (" .. tostring(bagB and bagB.recoilTaken) .. ")")
  end
  w = sim.fresh({ mine = "COMBEE", foe = "PIDGEY", level = 100 })
  first(w, "player")
  w.mon("player").hp = 0
  core:fire("battleEnded", w.A, { battle = w.battle, result = "win" })
  T.eq(w.A:item(w.battler("player")), "HONEY", version .. ": Honey Gather finds Honey after a battle, fainted too")
  -- Honey from the Bag (src/gen12/honey.lua): Gold offers USE; Red rolls the step's encounter, sure
  local HoneyUse = H.module("src/gen12/honey.lua")
  if gen == 2 then
    T.eq(data.items.HONEY and data.items.HONEY.fieldMenu, "ITEMMENU_CLOSE", version .. ": Honey can be used from the Pack")
  end
  do
    local rolled
    local cell = { grass = true }
    local ow = { player = { cellX = 1, cellY = 1 }, map = { id = "ROUTE_1",
      isGrassCell = function() return cell.grass end, isWaterCell = function() return false end, def = {} },
      rollEncounter = function(_, def, terrain)
        rolled = terrain
        return (def.grass.rate > 255) and { species = def.grass.slots[1].species, level = 3 } or nil
      end }
    local fake = { encounters = { ROUTE_1 = { grass = { rate = 1, slots = { { species = "PIDGEY", level = 3 } } } } }, field = {} }
    local enc = HoneyUse.redRoll(ow, fake)
    T.check(enc and enc.species == "PIDGEY" and rolled == "grass", version .. ": Honey: a wild Pokemon in the grass, every time")
    cell.grass = false
    T.eq(HoneyUse.redRoll(ow, fake), nil, version .. ": ... none off it")
  end
  -- Gold's Day Care (src/gen12/breeding_gold.lua): Manaphy's Phione EGG, the Destiny Knot
  if gen == 2 then
    local Breeding = require("src.core.gen2.Breeding")
    local Mon = require("src.battle.gen2.Mon")
    local manaphy, ditto = Mon.new(data, "MANAPHY", 50), Mon.new(data, "DITTO", 50)
    T.eq((Breeding.eggSpecies(data, manaphy, ditto)), "PHIONE", version .. ": Manaphy lays a Phione EGG")
    local a, b = Mon.new(data, "PIDGEY", 30), Mon.new(data, "DITTO", 30)
    a.dvs = { attack = 13, defense = 13, speed = 13, special = 13 }
    b.dvs = { attack = 11, defense = 11, speed = 11, special = 11 }
    a.item = "DESTINY_KNOT"
    local passed = 0
    for _ = 1, 8 do
      local egg = Breeding.makeEgg(data, a, b, {})
      local n = 0
      for _, k in ipairs({ "attack", "defense", "speed", "special" }) do
        if egg.dvs[k] == 13 or egg.dvs[k] == 11 then n = n + 1 end
      end
      if n >= 3 and egg.hp == 0 and egg.dvs.hp == Mon.hpDV(egg.dvs) then passed = passed + 1 end
    end
    T.eq(passed, 8, version .. ": a Destiny Knot passes three DVs on, every EGG")
  end

  -- physical / special by the move (option move_split, src/gen12/mech/split.lua)
  local opts = sim.run.loader.modOptions
  opts.national_dex_gen3 = opts.national_dex_gen3 or {}
  w = sim.fresh()
  T.eq(w.A:category(data.moves.FIRE_PUNCH), "special", version .. ": off: Fire Punch is special by its type")
  opts.national_dex_gen3.move_split = true
  T.eq(w.A:category(data.moves.FIRE_PUNCH), "physical", version .. ": on: Fire Punch is physical")
  T.eq(w.A:category(data.moves.SHADOW_BALL or data.moves.NIGHT_SHADE), (data.moves.SHADOW_BALL and "special") or w.A:category(data.moves.NIGHT_SHADE),
    version .. ": on: Shadow Ball is special")
  local x = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50, foeLevel = 50 })
  hp = x.hp("enemy")
  x.use("FIRE_PUNCH")
  T.check(x.hp("enemy") < hp, version .. ": a physical Fire Punch still hits")
  -- a link battle keeps the game's split: the other player's game must work out the same damage
  local lk = sim.fresh()
  if gen == 1 then lk.battle.kind = "link" else lk.battle.linkBattle = true end
  T.eq(lk.A:category(data.moves.FIRE_PUNCH), "special", version .. ": on, in a link battle: Fire Punch stays special")
  opts.national_dex_gen3.move_split = nil

  -- the newer held items (src/held/effects.lua): registered, and what a few do
  local heldState = sim.api and sim.api._heldModern
  T.check(heldState and heldState.byId.LIFE_ORB and heldState.byId.CHOICE_SCARF, version .. ": the newer held items are registered")
  T.check(data.items.LIFE_ORB ~= nil and data.items.FOCUS_SASH ~= nil, version .. ": ... as this game's items")
  local function give(x, side, id) x.A:setItem(x.battler(side), id) end
  local function hitWith(item, move, o)
    local x = sim.fresh(o or { mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    if item then give(x, "player", item) end
    local before = x.hp("enemy")
    x.use(move)
    return before - x.hp("enemy"), x
  end
  -- (the damage multipliers asked directly: a fresh battle rolls new stats)
  local xm = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
  give(xm, "player", "CHOICE_BAND")
  T.eq(core:fold("damageMult", 1, xm.A, xm.battler("player"), xm.battler("enemy"), data.moves.STRENGTH, {}), 1.5,
    version .. ": Choice Band: 1.5x a physical move")
  give(xm, "player", "LIFE_ORB")
  T.eq(core:fold("damageMult", 1, xm.A, xm.battler("player"), xm.battler("enemy"), data.moves.STRENGTH, {}), 1.3,
    version .. ": Life Orb: 1.3x")
  local orb, xo = hitWith("LIFE_ORB", "STRENGTH")
  T.check(xo.hp("player") < xo.maxHp("player"), version .. ": ... and the user loses HP")
  w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA", level = 80, foeLevel = 5 })
  give(w, "enemy", "FOCUS_SASH")
  w.use("STRENGTH")
  T.eq(w.hp("enemy"), 1, version .. ": Focus Sash: a full-HP holder lives with 1 HP")
  T.eq(w.A:item(w.battler("enemy")), nil, version .. ": ... and the sash is used up")
  w = sim.fresh({ mine = "GEODUDE", foe = "PIKACHU", level = 40 })
  give(w, "enemy", "AIR_BALLOON")
  hp = w.hp("enemy")
  w.use("EARTHQUAKE")
  T.eq(w.hp("enemy"), hp, version .. ": Air Balloon: Ground moves miss")
  w.use("TACKLE")
  T.eq(w.A:item(w.battler("enemy")), nil, version .. ": ... until a hit pops it")
  give(w, "enemy", "AIR_BALLOON")
  hp = w.hp("enemy")
  w.use("THOUSAND_ARROWS")
  T.check(w.hp("enemy") < hp, version .. ": ... and Thousand Arrows hits its holder")
  w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
  give(w, "enemy", "ROCKY_HELMET")
  w.use("STRENGTH")
  T.eq(w.hp("player"), w.maxHp("player") - math.floor(w.maxHp("player") / 6), version .. ": Rocky Helmet hurts a contact attacker 1/6")
  w = sim.fresh({ mine = "SQUIRTLE", foe = "SNORLAX", level = 50 })
  give(w, "enemy", "SITRUS_BERRY")
  local snor = w.mon("enemy")
  snor.hp = math.floor(w.maxHp("enemy") / 2) + 2
  hp = snor.hp
  w.use("WATER_GUN")
  T.check(w.A:item(w.battler("enemy")) == nil and w.hp("enemy") > hp - 20, version .. ": Sitrus Berry heals once at half HP")
  w = sim.fresh({ mine = "SQUIRTLE", foe = "CHARMANDER", level = 20, foeLevel = 45 })
  give(w, "enemy", "WEAKNESS_POLICY")
  w.use("WATER_GUN")
  T.eq(w.stage("enemy", "attack"), 2, version .. ": Weakness Policy: +2 Attack after a super-effective hit")
  w = sim.fresh({ mine = "PIKACHU", foe = "RATTATA" })
  give(w, "player", "BLACK_SLUDGE")
  w.endTurn()
  T.eq(w.hp("player"), w.maxHp("player") - math.floor(w.maxHp("player") / 8), version .. ": Black Sludge hurts a holder that is not Poison")
  w = sim.fresh({ mine = "PIKACHU", foe = "RATTATA" })
  give(w, "player", "CHOICE_SCARF")
  local sp = w.A:speed(w.battler("player"))
  T.eq(core:fold("speed", sp, w.A, w.battler("player")), sp * 1.5, version .. ": Choice Scarf: 1.5x Speed")
  w = sim.fresh({ mine = "SQUIRTLE", foe = "CHARMANDER", level = 30 })
  give(w, "enemy", "PASSHO_BERRY")
  local d1 = (function() local x = sim.fresh({ mine = "SQUIRTLE", foe = "CHARMANDER", level = 30 }); local h0 = x.hp("enemy"); x.use("WATER_GUN"); return h0 - x.hp("enemy") end)()
  hp = w.hp("enemy")
  w.use("WATER_GUN")
  T.check(hp - w.hp("enemy") < d1 and w.A:item(w.battler("enemy")) == nil, version .. ": Passho Berry halves a super-effective Water hit")
  -- Binding Band: a bind's damage 1/8 -> 1/6 (the fold each game's bind asks); Grip Claw: Red's
  -- Wrap lasts its longest
  w = sim.fresh({ mine = "ARBOK", foe = "SNORLAX", level = 50 })
  give(w, "player", "BINDING_BAND")
  T.eq(core:fold("trapDamage", 30, w.A, w.battler("player"), w.battler("enemy")), 40, version .. ": Binding Band: binds hurt 4/3 more")
  give(w, "player", nil)
  T.eq(core:fold("trapDamage", 30, w.A, w.battler("player"), w.battler("enemy")), 30, version .. ": ... only when held")
  if gen == 1 then
    w = sim.fresh({ mine = "ARBOK", foe = "SNORLAX", level = 50 })
    give(w, "player", "GRIP_CLAW")
    w.use("WRAP")
    local u = w.battler("player")
    local plain = sim.fresh({ mine = "ARBOK", foe = "SNORLAX", level = 50 })
    plain.use("WRAP")
    local pu = plain.battler("player")
    T.check((u.trappingTurns or 0) >= 3 and (u.trappingTurns or 0) > (pu.trappingTurns or 0),
      version .. ": Grip Claw: Wrap lasts its longest (" .. tostring(u.trappingTurns) .. " vs " .. tostring(pu.trappingTurns) .. ")")
  end
  -- the prize money: Luck Incense (and Red's Amulet Coin) double a trainer's prize, once
  for _, id in ipairs(gen == 1 and { "LUCK_INCENSE", "AMULET_COIN" } or { "LUCK_INCENSE" }) do
    w = sim.fresh()
    give(w, "player", id)
    w.A.battle.trainer = { baseMoney = 30 }
    w.A.battle.amuletCoin, w.A.battle.__ndxPrizeDoubled = nil, nil
    core:fire("switchedIn", w.A, { battler = w.battler("player") })
    core:fire("switchedIn", w.A, { battler = w.battler("player") })
    if gen == 1 then
      T.eq(w.A.battle.trainer.baseMoney, 60, version .. ": " .. id .. " doubles a trainer's prize, once")
    else
      T.eq(w.A.battle.amuletCoin, true, version .. ": " .. id .. " doubles a trainer's prize")
    end
  end
  if gen == 1 then
    T.check(data.items.AMULET_COIN ~= nil, version .. ": the Amulet Coin is a Red item")
  end

  -- outside the moves (src/held/outside.lua): experience, stat experience, encounters, friendship
  do
    local Runtime = require("src.mods.Runtime")
    local Outside = H.module("src/held/outside.lua")
    local m = sim.fresh({ mine = "PIKACHU" }).mon("player")
    local function hold(mon, id) if gen == 1 then mon.extra = { national_dex_gen3 = { item = id } } else mon.item = id end end
    local base = { baseStats = { hp = 50, attack = 60, defense = 70, speed = 80, special = 90, specialAttack = 90 } }
    hold(m, "MACHO_BRACE")
    m.statExp = { attack = 0 }
    Runtime.call("exp.gain", function() return 100 end, { mon = m, defeatedDef = base, participants = 1 })
    T.eq(m.statExp.attack, 60, version .. ": Macho Brace: the win's stat experience again")
    hold(m, "POWER_BRACER")
    Runtime.call("exp.gain", function() return 100 end, { mon = m, defeatedDef = base, participants = 1 })
    T.eq(m.statExp.attack, 60 + Outside.POWER_GAIN, version .. ": Power Bracer: Attack's stat experience grows")
    if gen == 1 then
      hold(m, "LUCKY_EGG")
      T.eq(Runtime.call("exp.gain", function() return 100 end, { mon = m, defeatedDef = base, participants = 1 }), 150,
        version .. ": Lucky Egg: 1.5x Exp.")
      local Evolutions = H.module("src/gen12/evolutions.lua")
      hold(m, "SOOTHE_BELL")
      m.extra.national_dex_gen3.friendship = 70
      T.eq(Evolutions.addFriendship(m, 70, 2), 73, version .. ": Soothe Bell: friendship rises half again")
    end
  end

  -- the abilities written out (src/gen12/mech/abilities_more.lua)
  do
    local function as(x, side, id) x.A:vol(x.battler(side)).ability = id end
    -- every ability a species can have does something, or is one of the few that cannot here
    local ABS = H.module("data/gen12/abilities.lua")
    local function slurp(path) local f = io.open(H.modRoot() .. path, "rb"); local t = f:read("*a"); f:close(); return t end
    local src = slurp("/src/gen12/mech/abilities_more.lua") .. slurp("/src/gen12/mech/abilities.lua")
      .. slurp("/src/gen12/mech/today.lua")
    -- (the partner abilities and the ones with nothing to act on are swapped for a working one)
    local SWAP = core.ABILITY_SWAP or {}
    -- what the generic runner acts on, by the data's trigger and effect kind (src/gen12/mech/abilities.lua):
    -- an ability whose data the runner can't act on must be written out (named in the code), not
    -- merely have data (Moxie, Cotton Down and the like passed on their data alone, doing nothing)
    local MULT = { damage_dealt_multiplier = true, damage_taken_multiplier = true, stat_multiplier = true,
      priority_change = true, crit_change = true, accuracy_multiplier = true, status_immunity = true,
      type_immunity = true }
    local APPLY = { stat_change = true, set_weather = true, set_terrain = true, heal = true, damage_self = true }
    local RUNS = {
      passive = MULT, on_weather = { heal = true, damage_self = true }, on_terrain = MULT, on_status = MULT,
      switch_in = APPLY, turn_end = APPLY,
      on_hit_by = { stat_change = true, set_terrain = true, set_weather = true, type_immunity = true, heal = true },
      on_contact_taken = { inflict_status = true, damage = true, stat_change = true },
      on_switch_out = { heal = true },
    }
    for _, k in ipairs({ "on_weather", "on_terrain", "on_status" }) do
      for kind in pairs(MULT) do RUNS[k][kind] = true end
    end
    local function named(id) return src:find('"' .. id .. '"', 1, true) ~= nil or src:find(id .. " =", 1, true) ~= nil end
    local function dataRuns(b)
      local kinds = RUNS[b.trigger or ""] or {}
      if #(b.effects or {}) == 0 then return false end
      for _, e in ipairs(b.effects) do
        -- a "hit by ..." stat change runs on the hit, whatever the trigger says (Thermal Exchange)
        local onHit = e.kind == "stat_change" and tostring(e.when or ""):lower():find("^hit by") ~= nil
        if not kinds[e.kind] and not onHit then return false end
      end
      return true
    end
    local function works(id)
      local a = ABS[id]
      return a ~= nil and ((a.b ~= nil and dataRuns(a.b)) or named(id))
    end
    -- done by the form, not by the ability's name: Zygarde at half its HP, Silvally's Memories
    local BY_FORM = { POWERCONSTRUCT = true, RKSSYSTEM = true }
    local missing = {}
    for id in pairs(ABS) do
      if not BY_FORM[id] and not (SWAP[id] and works(SWAP[id]) and not SWAP[SWAP[id]]) and not (works(id) and not SWAP[id]) then
        missing[#missing + 1] = id
      end
    end
    table.sort(missing)
    T.eq(#missing, 0, version .. ": every ability has an effect or a working stand-in (" .. table.concat(missing, ", ") .. ")")
    T.eq(SWAP.BATTERY, "STATIC", version .. ": Battery (a partner's boost) is Static here")
    w = sim.fresh({ mine = "CHARJABUG", foe = "RATTATA" })
    T.eq(core.abilityOf(w.A, w.battler("player")), "STATIC", version .. ": a Charjabug battles with Static")

    -- (the player's Growl: the game's own makes a foe's stat drops fail at the low test roll)
    w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA" })
    as(w, "enemy", "CLEARBODY")
    w.use("GROWL")
    T.eq(w.stage("enemy", "attack"), 0, version .. ": Clear Body: Growl does nothing")
    w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA" })
    as(w, "enemy", "DEFIANT")
    w.use("GROWL")
    T.eq(w.stage("enemy", "attack"), 1, version .. ": Defiant: Growl, then +2 Attack")
    w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA" })
    as(w, "player", "CONTRARY")
    w.use("SWORDS_DANCE")
    T.eq(w.stage("player", "attack"), -2, version .. ": Contrary: Swords Dance lowers Attack")
    local function dealt(o, setup)
      local x = sim.fresh(o)
      if setup then setup(x) end
      local h0 = x.hp("enemy")
      x.use(o.move or "STRENGTH")
      return h0 - x.hp("enemy"), x
    end
    -- (one battle, the foe's HP put back between hits: a fresh battle rolls new stats)
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    local full = w.hp("enemy")
    local function hitOnce()
      w.mon("enemy").hp = full
      w.use("STRENGTH")
      return full - w.hp("enemy")
    end
    as(w, "enemy", "UNAWARE")
    local base = hitOnce()
    w.A:setStage(w.battler("player"), "attack", 6)
    if gen == 1 then
      T.eq(hitOnce(), base, version .. ": Unaware: the attacker's +6 does not count")
    else
      -- (Gold's test rolls vary hit to hit: the stage the formula reads is what counts)
      local Damage = require("src.battle.gen2.Damage")
      local calc, seen = Damage.calc, nil
      Damage.calc = function(o, ...) seen = o.attacker and o.attacker.stages and o.attacker.stages.attack; return calc(o, ...) end
      hitOnce()
      Damage.calc = calc
      T.eq(seen, 0, version .. ": Unaware: the attacker's +6 does not count")
    end
    w.A:setStage(w.battler("player"), "attack", 0)
    as(w, "enemy", "RUNAWAY")
    local plain = hitOnce()
    as(w, "player", "SWORDOFRUIN")
    T.check(hitOnce() > plain, version .. ": Sword of Ruin hits harder")
    w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA" })
    as(w, "player", "NOGUARD")
    T.eq(core:ask("accuracy", w.A, w.battler("player"), w.battler("enemy"), data.moves.STRENGTH), true,
      version .. ": No Guard: never misses")
    w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA" })
    as(w, "enemy", "SHADOWTAG")
    T.check(core:ask("trapped", w.A, w.battler("player")) ~= nil, version .. ": Shadow Tag traps")
    w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA" })
    as(w, "enemy", "STATIC")
    as(w, "player", "TRACE")
    w.A:vol(w.battler("player")).abilityEntered = nil
    core:fire("switchedIn", w.A, { battler = w.battler("player") })
    T.eq(core.abilityOf(w.A, w.battler("player")), "STATIC", version .. ": Trace copies the foe's ability")
    w = sim.fresh({ mine = "PIDGEOT", foe = "SNORLAX", level = 50 })
    as(w, "player", "ROCKHEAD")
    w.use("BRAVE_BIRD")
    T.eq(w.hp("player"), w.maxHp("player"), version .. ": Rock Head: no recoil")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    as(w, "player", "MAGICGUARD")
    w.A:setItem(w.battler("player"), "LIFE_ORB")
    w.use("STRENGTH")
    T.eq(w.hp("player"), w.maxHp("player"), version .. ": Magic Guard: no Life Orb cost")
    w = sim.fresh({ mine = "CLEFAIRY", foe = "SNORLAX", level = 50 })
    as(w, "enemy", "LIQUIDOOZE")
    w.mon("player").hp = w.maxHp("player") - 20
    hp = w.hp("player")
    w.use("DRAINING_KISS")
    T.check(w.hp("player") < hp, version .. ": Liquid Ooze: draining hurts")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX" })
    as(w, "enemy", "HEAVYMETAL")
    T.eq(w.A:weight(w.battler("enemy")), core:weight(w.A:record(w.battler("enemy"))) * 2,
      version .. ": Heavy Metal doubles weight")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    as(w, "enemy", "DISGUISE")
    hp = w.hp("enemy")
    w.use("STRENGTH")
    T.eq(hp - w.hp("enemy"), math.floor(w.maxHp("enemy") / 8), version .. ": Disguise takes the hit, at 1/8 HP")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    as(w, "player", "TRUANT")
    core:ask("beforeMove", w.A, w.battler("player"), w.battler("enemy"), data.moves.STRENGTH, false)
    T.check(core:ask("beforeMove", w.A, w.battler("player"), w.battler("enemy"), data.moves.STRENGTH, false) ~= nil,
      version .. ": Truant loafs every other turn")
    w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA" })
    as(w, "enemy", "DAMP")
    T.check(core:ask("beforeMove", w.A, w.battler("player"), w.battler("enemy"), data.moves.EXPLOSION, false) ~= nil,
      version .. ": Damp stops Explosion")
    w = sim.fresh({ mine = "MACHAMP", foe = "RATTATA" })
    as(w, "enemy", "SOUNDPROOF")
    T.check(core:ask("beforeMove", w.A, w.battler("player"), w.battler("enemy"), data.moves.GROWL, false) ~= nil,
      version .. ": Soundproof: Growl does nothing")
    w = sim.fresh({ mine = "GEODUDE", foe = "GASTLY", level = 40 })
    as(w, "player", "MOLDBREAKER")
    as(w, "enemy", "LEVITATE")
    hp = w.hp("enemy")
    w.use("EARTHQUAKE")
    T.check(w.hp("enemy") < hp, version .. ": Mold Breaker: Earthquake hits a Levitate Pokemon")
    w = sim.fresh({ mine = "KOFFING", foe = "RATTATA" })
    as(w, "player", "NEUTRALIZINGGAS")
    as(w, "enemy", "STATIC")
    core:fire("switchedIn", w.A, { battler = w.battler("player") })
    T.eq(core.abilityOf(w.A, w.battler("enemy")), nil, version .. ": Neutralizing Gas quiets the foe's ability")
    w = sim.fresh({ mine = "PSYDUCK", foe = "RATTATA" })
    as(w, "player", "CLOUDNINE")
    w.A:setWeather("rain", 5)
    T.eq(w.A:weather(), nil, version .. ": Cloud Nine: no weather")
    w = sim.fresh({ mine = "PORYGON", foe = "SNORLAX" })
    as(w, "player", "DOWNLOAD")
    w.A:vol(w.battler("player")).abilityEntered = nil
    -- (its own ability, by its DVs, may have been Download as the battle began)
    w.A:setStage(w.battler("player"), "attack", 0); w.A:setStage(w.battler("player"), "spAtk", 0)
    core:fire("switchedIn", w.A, { battler = w.battler("player") })
    T.eq(w.stage("player", "attack") + w.stage("player", "spAtk"), 1, version .. ": Download raises one stat")
    w = sim.fresh({ mine = "RATTATA", foe = "RATTATA", level = 40 })
    as(w, "player", "GUARDDOG")
    as(w, "enemy", "INTIMIDATE")
    w.A:vol(w.battler("enemy")).abilityEntered = nil
    core:fire("switchedIn", w.A, { battler = w.battler("enemy") })
    T.eq(w.stage("player", "attack"), 1, version .. ": Guard Dog: Intimidate raises its Attack")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    as(w, "player", "STANCECHANGE")
    w.use("STRENGTH")
    T.check(w.A:vol(w.battler("player")).statOver ~= nil, version .. ": Stance Change: an attack is the Blade Forme")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 30, foeLevel = 60 })
    as(w, "player", "MAGICIAN")
    w.A:setItem(w.battler("enemy"), "LEFTOVERS")
    w.use("STRENGTH")
    T.eq(w.A:item(w.battler("player")), "LEFTOVERS", version .. ": Magician steals the item")

    -- the Mega / Primal / Tera abilities (src/gen12/mech/abilities_more.lua)
    local function mult(x, move)
      return core:fold("damageMult", 1, x.A, x.battler("player"), x.battler("enemy"), data.moves[move], {})
    end
    local function near(a, b) return math.abs(a - b) < 1e-6 end
    local function enter(x, side)
      x.A:vol(x.battler(side)).abilityEntered = nil
      core:fire("switchedIn", x.A, { battler = x.battler(side) })
    end
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX" })
    as(w, "player", "DRAGONIZE")
    T.eq(core:ask("moveType", w.A, w.battler("player"), data.moves.TACKLE), "DRAGON", version .. ": Dragonize: Normal moves are Dragon")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX" })
    local plainF, plainS = mult(w, "EMBER"), mult(w, "STRENGTH")
    as(w, "player", "FIREMANE")
    T.check(near(mult(w, "EMBER"), plainF * 1.5), version .. ": Fire Mane: Fire moves x1.5")
    as(w, "player", "MEGASOL")
    T.check(near(mult(w, "EMBER"), plainF * 1.5), version .. ": Mega Sol: Fire moves as in sunshine")
    T.eq(core:ask("skipCharge", w.A, w.battler("player"), data.moves.SOLAR_BEAM or data.moves.SOLARBEAM), true,
      version .. ": Mega Sol: Solar Beam needs no charge")
    as(w, "player", "RUNAWAY")
    as(w, "enemy", "AURAGUARD")
    T.check(near(mult(w, "STRENGTH"), plainS * 0.5), version .. ": Aura Guard halves contact moves")
    as(w, "enemy", "RUNAWAY")
    as(w, "player", "PIERCINGDRILL")
    T.eq(core:ask("bypassProtect", w.A, w.battler("player"), w.battler("enemy"), data.moves.STRENGTH), true,
      version .. ": Piercing Drill: contact moves go through Protect")
    T.check(near(mult(w, "STRENGTH"), plainS * 0.25), version .. ": ... for a quarter")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 30, foeLevel = 70 })
    as(w, "player", "PARENTALBOND")
    w.use("STRENGTH")
    T.check(table.concat(w.texts(), " | "):find("2 times") ~= nil, version .. ": Parental Bond hits twice")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 30, foeLevel = 70 })
    as(w, "enemy", "SPICYSPRAY")
    w.use("STRENGTH")
    T.eq(w.status("player"), "BRN", version .. ": Spicy Spray burns the attacker")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX" })
    as(w, "enemy", "EELEVATE")
    T.eq(core:ask("immune", w.A, w.battler("player"), w.battler("enemy"), data.moves.EARTHQUAKE), true,
      version .. ": Eelevate: Ground moves miss")
    T.eq(core:ask("ungrounded", w.A, w.battler("enemy")), true, version .. ": ... it floats")
    -- the strong weathers
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX" })
    as(w, "player", "PRIMORDIALSEA")
    enter(w, "player")
    T.eq(w.A:weather(), "rain", version .. ": Primordial Sea: heavy rain")
    T.check(core:ask("beforeMove", w.A, w.battler("enemy"), w.battler("player"), data.moves.EMBER, false) ~= nil,
      version .. ": ... Fire moves fizzle")
    w.use("SUNNY_DAY", "enemy")
    T.eq(w.A:weather(), "rain", version .. ": ... Sunny Day does not replace it")
    w.endTurn()
    T.eq(w.A:weather(), "rain", version .. ": ... it lasts")
    as(w, "player", "RUNAWAY")
    core.strongCheck(w.A)
    T.eq(w.A:weather(), nil, version .. ": ... and ends when it leaves")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX" })
    as(w, "player", "DESOLATELAND")
    enter(w, "player")
    T.eq(w.A:weather(), "sun", version .. ": Desolate Land: extremely harsh sunlight")
    T.check(core:ask("beforeMove", w.A, w.battler("enemy"), w.battler("player"), data.moves.WATER_GUN, false) ~= nil,
      version .. ": ... Water moves evaporate")
    w = sim.fresh({ mine = "MACHAMP", foe = "PIDGEY" })
    local plainT = mult(w, "THUNDERBOLT")
    as(w, "player", "DELTASTREAM")
    enter(w, "player")
    T.check(w.A:field().strong ~= nil, version .. ": Delta Stream: strong winds")
    T.check(near(mult(w, "THUNDERBOLT"), plainT * 0.5), version .. ": ... Electric hits a Flying type as neutral")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX" })
    w.A:setWeather("rain", 5)
    as(w, "player", "TERAFORMZERO")
    enter(w, "player")
    T.eq(w.A:weather(), nil, version .. ": Teraform Zero clears the weather")
    w = sim.fresh({ mine = "OGERPON_WELLSPRING_MASK_TERA", foe = "SNORLAX" })
    as(w, "player", "EMBODYASPECT")
    w.A:setStage(w.battler("player"), "spDef", 0)   -- (Gold: it came in with it as the battle began)
    enter(w, "player")
    T.eq(w.stage("player", "spDef"), 1, version .. ": Embody Aspect (Wellspring): Sp. Def +1")
  end

  -- Red's Sp. Def (src/gen12/mech/traits.lua Traits.spDef, src/gen12/battle/red.lua)
  if gen == 1 then
    w = sim.fresh({ mine = "MEWTWO", foe = "ALAKAZAM", level = 50 })
    local Traits = core.traits
    local mew = w.mon("player")
    mew.dvs = { attack = 0, defense = 0, speed = 0, special = 0, hp = 0 }  -- Hardy: no nature change
    T.eq(Traits.nature(mew.dvs), "HARDY", version .. ": a neutral nature for the numbers")
    T.eq(Traits.spDef(mew, data), math.floor(90 * 2 * 50 / 100) + 5, version .. ": Mewtwo's Sp. Def from its base 90")
    local chansey = w.battler("enemy")
    local spd = w.A:stat(chansey, "spDef")
    T.check(spd < w.A:stat(chansey, "spAtk"), version .. ": Alakazam defends with its Sp. Def (base 95), below its SPECIAL (135)")
    local psy = data.moves.PSYCHIC_M or data.moves.PSYCHIC
    local tb = w.battle
    local before = tb:computeDamage(tb.player, chansey, psy, { rng = tb.rng, forceCrit = false })
    w.A:stages(chansey, { spDef = -2 })
    T.eq(w.A:stage(chansey, "spDef"), -2, version .. ": Sp. Def has its own stage")
    T.eq(chansey.stages.special or 0, 0, version .. ": the SPECIAL (Sp. Atk) stage is untouched")
    local after = tb:computeDamage(tb.player, chansey, psy, { rng = tb.rng, forceCrit = false })
    T.check(after > before, version .. ": a lowered Sp. Def lets a special move hit harder")
    T.eq(chansey.curStats.special, chansey.mon.stats.special, version .. ": the SPECIAL is put back after the hit")
    w.A:stages(w.battler("player"), { spAtk = 1 })
    T.eq(w.A:stage(w.battler("player"), "spAtk"), 1, version .. ": Sp. Atk changes are the SPECIAL's")
  end

  -- shiny on Red (src/gen12/shiny_red.lua): the engine's own rule, a sparkle as it comes out
  if gen == 1 then
    local ShinyRed = H.module("src/gen12/shiny_red.lua")
    T.check(ShinyRed.isShiny(require, { dvs = { attack = 2, defense = 10, speed = 10, special = 10 } }), version .. ": shiny DVs")
    T.check(not ShinyRed.isShiny(require, { dvs = { attack = 1, defense = 10, speed = 10, special = 10 } }), version .. ": not shiny")
    w = sim.fresh({ mine = "PIKACHU", foe = "RATTATA" })
    w.mon("enemy").dvs = { attack = 2, defense = 10, speed = 10, special = 10, hp = 0 }
    local Runtime = require("src.mods.Runtime")
    local drew = 0
    local g = love.graphics
    local rect = g.rectangle
    g.rectangle = function(...) drew = drew + 1; return rect(...) end
    pcall(Runtime.call, "battle.overlay", function() end, w.battle)
    g.rectangle = rect
    T.check(drew > 0, version .. ": a shiny foe sparkles as it comes out")
    T.check(w.battle.__ndxShiny and w.battle.__ndxShiny.seen[w.battle.enemy] == 1, version .. ": the sparkle counts its frames")
  end

  -- Modern Rules on Red (src/gen12/modern_rules.lua, option modern_rules, on by default)
  if gen == 1 then
    local MR = sim.api and sim.api._modernRules
    T.check(MR ~= nil, version .. ": Modern Rules installed")
    local ours = MR and data.rulesets and data.rulesets[MR.ID]
    T.check(ours ~= nil and ours.hidden == true and ours.oneIn256Miss == false and ours.focusEnergyBug == false,
      version .. ": its ruleset is registered, hidden from the game's own list")
    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    sim.run.loader.events:emit("battle.started", { battle = w.battle })
    T.check(ours ~= nil and w.battle.ruleset == ours, version .. ": a battle takes it when it starts")
    local tb, punch = w.battle, data.moves.STRENGTH
    local base = tb:computeDamage(tb.player, tb.enemy, punch, { rng = tb.rng, forceCrit = false })
    local crit = tb:computeDamage(tb.player, tb.enemy, punch, { rng = tb.rng })
    T.eq(crit, math.floor(base * 3 / 2), version .. ": a critical hit does 1.5x")
    T.eq(tb:computeDamage(tb.player, tb.enemy, punch, { rng = function(a, b) if b == 24 then return 24 end return a end }),
      base, version .. ": 23 rolls in 24 are not critical")
    T.eq(MR.CRIT_ODDS[MR.critStage({ focusEnergy = true }, { highCrit = true }) + 1], 1, version .. ": Focus Energy + a high-critical move always crits")
    opts.national_dex_gen3.modern_rules = false
    local w2 = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    sim.run.loader.events:emit("battle.started", { battle = w2.battle })
    T.check(w2.battle.ruleset ~= ours, version .. ": off: the game's own ruleset")
    opts.national_dex_gen3.modern_rules = nil
    -- a link battle keeps the ruleset both players agreed on, and the game's own critical hits
    local w3 = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    w3.battle.kind = "link"
    local agreed = w3.battle.ruleset
    sim.run.loader.events:emit("battle.started", { battle = w3.battle })
    T.check(w3.battle.ruleset == agreed and agreed ~= ours, version .. ": a link battle keeps its agreed ruleset")
    local rolls = 0
    local lb = w3.battle
    lb:computeDamage(lb.player, lb.enemy, punch, { rng = function(a, b) if b == 24 then rolls = rolls + 1 end return a end })
    T.eq(rolls, 0, version .. ": and draws no critical-hit roll of ours")
  end

  -- breeding on Red (src/gen12/breeding_red.lua)
  if gen == 1 then
    local Breeding = H.module("src/gen12/breeding_red.lua")
    local facts = H.module("data/gen12/battle.lua")
    local pikaF = { dex = 25, groups = facts.eggGroups[25], gender = "F" }
    local pikaM = { dex = 25, groups = facts.eggGroups[25], gender = "M" }
    local ditto = { dex = 132, groups = facts.eggGroups[132] }
    T.eq(Breeding.chance(pikaF, pikaM), 70, version .. ": two Pikachu get along very well")
    T.eq(Breeding.chance(pikaF, pikaF), 0, version .. ": not two of one gender")
    T.eq(Breeding.chance(pikaM, ditto), 20, version .. ": anything with Ditto")
    T.eq(Breeding.babyOf(facts, pikaF, pikaM), 172, version .. ": a Pikachu EGG hatches into Pichu")
    T.eq(Breeding.babyOf(facts, { dex = 143, groups = facts.eggGroups[143], gender = "F" }, ditto), 143,
      version .. ": a Snorlax EGG hatches into Snorlax (no Full Incense here)")
    local Game = require("src.core.Game")
    local st = Breeding.stateOf(Game.save)
    local before = #Game.save.party
    st.egg = { dex = 172, stepsLeft = 1, moves = {} }
    require("src.mods.Runtime").emit("world.stepped", {})
    T.check(#Game.save.party == before + 1 and Game.save.party[#Game.save.party].species == "PICHU",
      version .. ": the carried EGG hatches into the party")
    T.check(st.egg == nil, version .. ": and is gone")
  end
  sim.release()
end

T.finish("national_dex_gen3 Gen 1/2 mechanics layer")
