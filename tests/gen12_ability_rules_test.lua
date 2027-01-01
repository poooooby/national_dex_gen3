-- Standalone: luajit mods/national_dex_gen3/tests/gen12_ability_rules_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
-- When an ability works and when it does not, by today's rules (src/gen12/mech/abilities.lua,
-- abilities_more.lua), and the added effects of moves: each at its own odds on Red too
-- (src/gen12/moves.lua ownFacts), none with Sheer Force, doubled by Serene Grace, stopped by Shield Dust.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

local NEUTRAL, SUPER, RESISTED = { typeMult = 10 }, { typeMult = 20 }, { typeMult = 5 }

local function suite(version)
  local sim = H.sim(version)
  local core = sim.mech.core
  local V = version .. ": "
  local function near(got, want, text) T.check(math.abs(got - want) < 0.005, V .. text .. " (" .. tostring(got) .. ", want " .. want .. ")") end
  -- a battle with the abilities given (nil: none)
  local function fight(mine, foe, o)
    local w = sim.fresh(o or {})
    w.A:vol(w.battler("player")).ability = mine or "HONEYGATHER"
    w.A:vol(w.battler("enemy")).ability = foe or "HONEYGATHER"
    return w
  end
  -- what abilities make of a move's damage (the whole "damageMult" fold)
  local function mult(w, id, info, from)
    local u, t = w.battler(from or "player"), w.battler(from == "enemy" and "player" or "enemy")
    local m = w.A:moveDef(id)
    assert(m, version .. " has no " .. id)
    return core:fold("damageMult", 1, w.A, u, t, m, info or NEUTRAL)
  end
  local function boosts(id, k, with, without, info)
    near(mult(fight(id), with, info), k, id .. " boosts " .. with)
    if without then near(mult(fight(id), without, info), 1, id .. " leaves " .. without) end
  end

  -- ---------------------------------------------------------------- the kinds of move
  boosts("IRONFIST", 1.2, "MEGA_PUNCH", "TACKLE")
  boosts("RECKLESS", 1.2, "DOUBLE_EDGE", "TACKLE")
  boosts("RECKLESS", 1.2, "HI_JUMP_KICK", "DOUBLE_KICK")
  boosts("STRONGJAW", 1.5, "BITE", "TACKLE")
  boosts("SHARPNESS", 1.5, "SLASH", "TACKLE")
  boosts("MEGALAUNCHER", 1.5, "WATER_PULSE", "SURF")
  boosts("TOUGHCLAWS", 1.3, "TACKLE", "SURF")
  boosts("SHEERFORCE", 1.3, "FLAMETHROWER", "SURF")
  boosts("BATTERY", 1, "SURF")
  boosts("POWERSPOT", 1, "SURF")

  -- ---------------------------------------------------------------- by the matchup
  boosts("TINTEDLENS", 2, "TACKLE", nil, RESISTED)
  boosts("TINTEDLENS", 1, "TACKLE", nil, NEUTRAL)
  boosts("NEUROFORCE", 1.25, "TACKLE", nil, SUPER)
  boosts("NEUROFORCE", 1, "TACKLE", nil, NEUTRAL)
  for _, id in ipairs({ "FILTER", "SOLIDROCK", "PRISMARMOR" }) do
    near(mult(fight(nil, id), "TACKLE", SUPER), 0.75, id .. " weakens a super effective hit")
    near(mult(fight(nil, id), "TACKLE", NEUTRAL), 1, id .. " leaves a neutral hit")
  end
  near(mult(fight(nil, "FURCOAT"), "TACKLE"), 0.5, "Fur Coat halves a physical hit")
  near(mult(fight(nil, "FURCOAT"), "SURF"), 1, "Fur Coat leaves a special hit")
  near(mult(fight(nil, "ICESCALES"), "SURF"), 0.5, "Ice Scales halves a special hit")
  near(mult(fight(nil, "ICESCALES"), "TACKLE"), 1, "Ice Scales leaves a physical hit")
  near(mult(fight(nil, "FRIENDGUARD"), "TACKLE"), 1, "Friend Guard does nothing for its holder")

  -- ---------------------------------------------------------------- by HP and by turn
  for _, id in ipairs({ "MULTISCALE", "SHADOWSHIELD" }) do
    local w = fight(nil, id)
    near(mult(w, "TACKLE"), 0.5, id .. " halves a hit at full HP, once")
    w.mon("enemy").hp = w.maxHp("enemy") - 1
    near(mult(w, "TACKLE"), 1, id .. " is off below full HP")
  end
  local w = fight("DEFEATIST")
  near(mult(w, "TACKLE"), 1, "Defeatist is off above half HP")
  w.mon("player").hp = math.floor(w.maxHp("player") / 2)
  near(mult(w, "TACKLE"), 0.5, "Defeatist halves at half HP")
  w = fight("ANALYTIC")
  core.track.openRound(w.A, { id = "TACKLE" }, { id = "TACKLE" })
  near(mult(w, "TACKLE"), 1, "Analytic waits while the foe has yet to move")
  w.A:field().moved.enemy = w.A:turn()
  near(mult(w, "TACKLE"), 1.3, "Analytic boosts the last to move")
  w = fight("STAKEOUT")
  near(mult(w, "TACKLE"), 1, "Stakeout leaves a foe that was out already")
  core:fire("switchedIn", w.A, { battler = w.battler("enemy") })
  w.A:vol(w.battler("enemy")).ability = "HONEYGATHER"
  near(mult(w, "TACKLE"), 2, "Stakeout doubles on a foe that just came in")
  w.nextTurn()
  near(mult(w, "TACKLE"), 1, "Stakeout is over the next turn")

  -- the auras: whoever holds them
  near(mult(fight("DARKAURA"), "BITE"), 4 / 3, "Dark Aura boosts its holder")
  near(mult(fight(nil, "DARKAURA"), "BITE"), 4 / 3, "Dark Aura boosts the foe too")
  near(mult(fight("DARKAURA"), "TACKLE"), 1, "Dark Aura leaves a Normal move")
  near(mult(fight("DARKAURA", "AURABREAK"), "BITE"), 0.75, "Aura Break turns it around")

  -- ---------------------------------------------------------------- priority and critical hits
  w = fight("TRIAGE")
  T.eq(core:fold("priority", 0, w.A, w.battler("player"), w.A:moveDef("RECOVER")), 3, V .. "Triage: a healing move goes first")
  T.eq(core:fold("priority", 0, w.A, w.battler("player"), w.A:moveDef("TACKLE")), 0, V .. "Triage leaves Tackle")
  w = fight("MERCILESS")
  T.eq(core:ask("forceCrit", w.A, w.battler("player")), nil, V .. "Merciless needs a poisoned target")
  w.mon("enemy").status = sim.gen == 1 and "PSN" or "poison"
  T.eq(core:ask("forceCrit", w.A, w.battler("player")), true, V .. "Merciless crits a poisoned target")

  -- ---------------------------------------------------------------- added effects
  -- the odds a move rolls its effect at: the share of 0-255 that lands it
  local function odds(id, mine, foe)
    local hits = 0
    local STEP = 4
    for r = 0, 255, STEP do
      local x = fight(mine, foe, { foe = "SNORLAX", level = 10, foeLevel = 70 })
      if sim.gen == 1 then
        x.battle.rng = function(a, b) if a == 0 and b == 255 then return r end return a end
      else
        x.battle.random = function(n) if n == 256 then return r end return 0 end
      end
      local m = x.A:moveDef(id)
      x.mon("enemy").hp = x.maxHp("enemy")
      -- (only the effect's roll counts: the move itself always hits)
      core.hooks.accuracy[#core.hooks.accuracy + 1] = function() return true end
      local before = { st = x.status("enemy") }
      for _, s in ipairs({ "attack", "defense", "spAtk", "spDef", "speed" }) do before[s] = x.stage("enemy", s) end
      x.use(id)
      core.hooks.accuracy[#core.hooks.accuracy] = nil
      local e = x.battler("enemy")
      local vol = sim.gen == 2 and x.battle:volatile(e) or {}
      local landed = x.status("enemy") ~= before.st or e.flinched or vol.flinched or e.confusedTurns or vol.confuseCount
      for _, s in ipairs({ "attack", "defense", "spAtk", "spDef", "speed" }) do
        if x.stage("enemy", s) ~= before[s] then landed = true end
      end
      assert(m)
      if landed then hits = hits + 1 end
    end
    return hits * STEP * 100 / 256
  end
  local function chance(id, want, text, ...)
    local got = odds(id, ...)
    T.check(math.abs(got - want) <= 2, ("%s%s: %s (%.0f%%, want %d%%)"):format(V, id, text, got, want))
  end
  chance("INFERNO", 100, "burns every time")
  chance("SCALD", 30, "burns three times in ten")
  chance("ENERGY_BALL", 10, "lowers Sp. Def once in ten")
  chance("ROCK_TOMB", 100, "always lowers Speed")
  chance("DARK_PULSE", 20, "flinches twice in ten")
  chance("WATER_PULSE", 20, "confuses twice in ten")
  if sim.gen == 1 then
    chance("DYNAMICPUNCH", 100, "confuses every time")
    chance("ZAP_CANNON", 100, "paralyzes every time")
    chance("SLUDGE_BOMB", 30, "poisons three times in ten")
    chance("CRUNCH", 20, "lowers Defense twice in ten")
  end
  chance("DOUBLE_IRON_BASH", 30, "flinches three times in ten")
  chance("SCALD", 60, "Serene Grace doubles ours", "SERENEGRACE")
  chance("SCALD", 0, "Sheer Force gives it up", "SHEERFORCE")
  chance("SCALD", 0, "Shield Dust stops it", nil, "SHIELDDUST")
  chance("ENERGY_BALL", 0, "Shield Dust stops a stat drop", nil, "SHIELDDUST")
  chance("FLAMETHROWER", 10, "the game's own burn")
  chance("FLAMETHROWER", 20, "Serene Grace doubles the game's own", "SERENEGRACE")
  chance("FLAMETHROWER", 0, "Sheer Force gives up the game's own", "SHEERFORCE")
  chance("FLAMETHROWER", 0, "Shield Dust stops the game's own", nil, "SHIELDDUST")
  w = fight(nil, nil)
  w.use("ENERGY_BALL")
  T.check(w.stage("enemy", "spDef") == -1 and w.stage("enemy", "spAtk") == 0, V .. "Energy Ball lowers Sp. Def, not Sp. Atk")
  -- a gain of the user's own: Shield Dust has no say in it, Sheer Force gives it up
  w = fight(nil, "SHIELDDUST")
  w.use("FLAME_CHARGE")
  T.eq(w.stage("player", "speed"), 1, V .. "Flame Charge raises Speed past Shield Dust")
  w = fight("SHEERFORCE")
  w.use("FLAME_CHARGE")
  T.eq(w.stage("player", "speed"), 0, V .. "Sheer Force gives up Flame Charge's Speed")

  -- ---------------------------------------------------------------- Aftermath
  local function koBy(id, foe, mine)
    local x = fight(mine, foe)
    x.mon("enemy").hp = 1
    local hp = x.hp("player")
    x.use(id)
    return hp - x.hp("player"), x
  end
  local lost, x = koBy("TACKLE", "AFTERMATH")
  T.eq(lost, math.floor(x.maxHp("player") / 4), V .. "Aftermath: a quarter from a knock-out by contact")
  T.eq((koBy("SURF", "AFTERMATH")), 0, V .. "Aftermath: nothing without contact")
  T.eq((koBy("TACKLE", "AFTERMATH", "DAMP")), 0, V .. "Aftermath: nothing under Damp")
  w = fight(nil, "AFTERMATH")
  local hp = w.hp("player")
  w.use("TACKLE")
  T.eq(w.hp("player"), hp, V .. "Aftermath: nothing while it stands")
  -- contact is the move's own mark, not its class
  w = fight(nil, "ROUGHSKIN")
  hp = w.hp("player")
  w.use("ROCK_THROW")
  T.eq(w.hp("player"), hp, V .. "Rough Skin: nothing from Rock Throw, which doesn't touch")
  w.use("TACKLE")
  T.check(w.hp("player") < hp, V .. "Rough Skin hurts Tackle's user")

  -- ---------------------------------------------------------------- rounds on Red
  if sim.gen == 1 then
    w = fight(nil, nil)
    local b = w.battle
    b.turnCount = 3
    core.track.openRound(w.A, { id = "PROTECT" }, { id = "TACKLE" })
    w.use("PROTECT")
    b:endOfTurn()
    hp = w.hp("player")
    b:executeAction(b.enemy, b.player, { id = "TACKLE", pp = 10 })
    T.check(w.hp("player") < hp, V .. "Protect is over in the next round, one spent on an item too")
    T.eq(w.A:turn(), 4, V .. "a round spent on an item counts as a turn")
  end
  sim.release()
end

for _, version in ipairs(H.versions()) do suite(version) end
T.finish("national_dex_gen3 Gen 1/2 ability rules")
