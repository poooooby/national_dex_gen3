-- Standalone: luajit mods/national_dex_gen3/tests/gen12_modern_rules_test.lua [versions] (from the
-- gen1recomp root; every imported Gen 1 / Gen 2 cart by default).
--
-- The Modern Rules option on Red to Crystal (src/gen12/modern_rules.lua): the rules both games share
-- and Gold's own, each with the option off (the game's rule), on (today's) and on in a link battle
-- (the game's again). Red's ruleset and critical hits are in gen12_mech_test.lua.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

for _, version in ipairs(H.versions()) do
  local sim = H.sim(version)
  local gen, data = sim.gen, sim.data
  local MR = sim.api and sim.api._modernRules
  T.check(MR ~= nil, version .. ": Modern Rules installed")
  local opts = sim.run.loader.modOptions
  opts.national_dex_gen3 = opts.national_dex_gen3 or {}
  local events = sim.run.loader.events
  local LINK = false

  local function setOption(on)
    opts.national_dex_gen3.modern_rules = on
    events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "modern_rules", value = on })
  end
  -- the same Pokemon every time: their DVs are random
  local function fixed(a, b)
    if a == nil then return 0.5 end
    if b == nil then return math.max(1, math.floor(a / 2)) end
    return math.floor((a + b) / 2)
  end
  local function fresh(o)
    local r1, r2 = math.random, love.math.random
    math.random, love.math.random = fixed, fixed
    local ok, w = pcall(sim.fresh, o)
    math.random, love.math.random = r1, r2
    if not ok then error(w, 0) end
    if LINK then
      if gen == 1 then w.battle.kind = "link" else w.battle.linkBattle = true end
    end
    events:emit("battle.started", { battle = w.battle })
    return w
  end
  local function rule(label, ask, game, today)
    label = version .. ": " .. label
    setOption(false); LINK = false
    local off = ask()
    setOption(true)
    local on = ask()
    LINK = true
    local link = ask()
    LINK = false
    if type(game) == "function" then
      T.check(game(off), label .. ": the game's rule when off (" .. tostring(off) .. ")")
      T.check(today(on, off), label .. ": today's when on (" .. tostring(off) .. " -> " .. tostring(on) .. ")")
    else
      T.eq(off, game, label .. ": the game's rule when off")
      T.eq(on, today, label .. ": today's when on")
    end
    T.eq(link, off, label .. ": the game's in a link battle")
  end
  -- a battler given a status the way a move gives it
  local function hurt(w, side, s)
    w.A:ailment(w.battler(side), s, {})
  end

  -- the default: on where Gen 1's bugs are, off on Gold to Crystal
  opts.national_dex_gen3.modern_rules = nil
  local shown = sim.api._options
  T.eq(shown and shown.option("modern_rules"), gen == 1, version .. ": on by default on Red to Yellow only")

  -- ------- paralysis
  rule("paralysis and who moves first", function()
    local w = fresh({ mine = "SNORLAX", foe = "SNORLAX", level = 50 })
    hurt(w, "player", "PARALYSIS")
    local A, core = w.A, sim.mech.core
    local s = A:speed(w.battler("player"))
    return math.floor(core:fold("speed", s, A, w.battler("player")) / s * 10)
  end, 10, 20)
  rule("Thunder Wave on an Electric type", function()
    local w = fresh({ mine = "SNORLAX", foe = "PIKACHU", level = 50 })
    w.use("THUNDER_WAVE")
    if w.flush then w.flush() end
    return tostring(w.status("enemy"))
  end, "PAR", "nil")
  rule("Thunder Wave on anything else (the same)", function()
    local w = fresh({ mine = "SNORLAX", foe = "RATTATA", level = 50 })
    w.use("THUNDER_WAVE")
    if w.flush then w.flush() end
    return tostring(w.status("enemy"))
  end, "PAR", "PAR")
  rule("a newer move's paralysis on an Electric type (the same)", function()
    local w = fresh({ mine = "SNORLAX", foe = "PIKACHU", level = 50 })
    hurt(w, "enemy", "PARALYSIS")
    return tostring(w.status("enemy"))
  end, "nil", "nil")

  -- ------- powder moves
  rule("Sleep Powder on a Grass type", function()
    local w = fresh({ mine = "SNORLAX", foe = "ODDISH", level = 50 })
    w.use("SLEEP_POWDER")
    if w.flush then w.flush() end
    return tostring(w.status("enemy"))
  end, "SLP", "nil")
  rule("Sleep Powder on anything else (the same)", function()
    local w = fresh({ mine = "SNORLAX", foe = "RATTATA", level = 50 })
    w.use("SLEEP_POWDER")
    if w.flush then w.flush() end
    return tostring(w.status("enemy"))
  end, "SLP", "SLP")

  -- ------- sleep: every count a new sleep can start at
  rule("the turns of sleep", function()
    local seen, top = {}, 0
    for i = 0, 6 do
      local w = fresh({ mine = "SNORLAX", foe = "RATTATA", level = 50 })
      if gen == 1 then w.battle.rng = function(a, b) return math.min(b, a + i) end
      else w.battle.random = function(n) return math.min((n or 1) - 1, i) end end
      hurt(w, "enemy", "SLEEP")
      local mon = w.mon("enemy")
      local n = gen == 1 and mon.sleepTurns or (mon.statusTurns - 1)
      seen[n] = true
      top = math.max(top, n)
    end
    return (seen[1] and "1" or "?") .. "-" .. top
  end, gen == 1 and "1-7" or "1-6", "1-3")

  -- ------- confusion: a roll just over a third hits itself by the game's rule only
  rule("confusion at a roll of 100 in 256", function()
    local w = fresh({ mine = "SNORLAX", foe = "RATTATA", level = 50 })
    local b = w.battler("player")
    if gen == 1 then
      b.confusedTurns = 4
      local Status = require("src.battle.Status")
      local _, _, selfHit = Status.beforeMove(b, function(a, z) if z == 255 then return 100 end return math.min(z, 2) end, w.battle)
      return selfHit and true or false
    end
    w.battle:volatile(b).confuseCount = 4
    w.battle.random = function(n) if n == 256 then return 100 end return math.min((n or 1) - 1, 1) end
    return not w.battle:canAct(b, "TACKLE")
  end, true, false)
  rule("confusion at the lowest roll (the same)", function()
    local w = fresh({ mine = "SNORLAX", foe = "RATTATA", level = 50 })
    local b = w.battler("player")
    if gen == 1 then
      b.confusedTurns = 4
      local _, _, selfHit = require("src.battle.Status").beforeMove(b, function(a) return a end, w.battle)
      return selfHit and true or false
    end
    w.battle:volatile(b).confuseCount = 4
    w.battle.random = function() return 0 end
    return not w.battle:canAct(b, "TACKLE")
  end, true, true)

  -- ------- Toxic, Ghost types
  local Runtime = require("src.mods.Runtime")
  for _, case in ipairs({ { "EKANS", true }, { "SNORLAX", false } }) do
    rule("Toxic from " .. case[1] .. " on a miss", function()
      local w = fresh({ mine = case[1], foe = "RATTATA", level = 50 })
      local A, core = w.A, sim.mech.core
      return core:ask("accuracy", A, w.battler("player"), w.battler("enemy"), data.moves.TOXIC) == true
    end, false, case[2])
  end
  -- (the mechanics layer's own traps never hold a Ghost, on either game)
  if gen == 2 then
    rule("a Ghost held by a wrap", function()
      local w = fresh({ mine = "GASTLY", foe = "RATTATA", level = 50 })
      w.battle:volatile(w.battle.player).wrapCount = 3
      local locked = w.battle:switchLocked()
      T.eq(w.battle:volatile(w.battle.player).wrapCount, 3, version .. ": the wrap goes on")
      return locked
    end, true, false)
    rule("a Ghost held by Mean Look runs", function()
      local w = fresh({ mine = "GASTLY", foe = "RATTATA", level = 50 })
      w.battle:volatile(w.battle.enemy).trapsTarget = true
      return w.battle:tryRun(999) and true or false
    end, false, true)
  end
  rule("a slow Ghost running away", function()
    local w = fresh({ mine = "GASTLY", foe = "RATTATA", level = 50, roll = "high" })
    return Runtime.call("battle.run", function() return false end,
      { battle = w.battle, pSpd = 1, eSpd = 900, attempts = 1 }) and true or false
  end, false, true)

  -- ------- damage
  local function strike(id, o, change)
    local w = fresh({ mine = "SNORLAX", foe = "SNORLAX", level = 50 })
    if change then change(w) end
    if gen == 1 then
      return w.battle:computeDamage(w.battle.player, w.battle.enemy, data.moves[id],
        { rng = function(_, b) return b end, explode = id == "EXPLOSION" or nil })
    end
    w.battle.random = function(n) return (n or 1) - 1 end
    local d, info = w.battle:hitOnce(w.battle.player, w.battle.enemy, data.moves[id], { calculateOnly = true })
    return d, info
  end
  rule("Explosion", function() return (strike("EXPLOSION")) end, function(v) return v > 0 end,
    function(on, off) return on < off and math.abs(on * 2 - off) <= math.max(6, off * 0.05) end)

  if gen == 2 then
    local w0 = fresh({ mine = "SNORLAX", foe = "SNORLAX", level = 50 })
    -- how often, by what helps it
    for _, c in ipairs({ { "plain", {}, 17 / 256, 1 / 24 }, { "a high-critical move", { highCrit = true, level = 2 }, 64 / 256, 1 / 8 },
                         { "Focus Energy", { focus = true, level = 1 }, 32 / 256, 1 / 2 },
                         { "Focus Energy and a high-critical move", { focus = true, highCrit = true, level = 3 }, 85 / 256, 1 },
                         { "Scope Lens", { level = 1 }, 32 / 256, 1 / 8 } }) do
      setOption(true)
      w0.battle:volatile(w0.battle.player).focusEnergy = c[2].focus
      local stage = MR.goldCritStage({ battle = w0.battle, attacker = w0.battle.player, highCrit = c[2].highCrit,
        criticalLevel = c[2].level or 0 })
      T.eq(1 / MR.CRIT_ODDS[math.min(4, stage + 1)], c[4], version .. ": critical hits today, " .. c[1])
    end
    w0.battle:volatile(w0.battle.player).focusEnergy = nil
    local function crits(sides)
      return function()
        local w = fresh({ mine = "SNORLAX", foe = "SNORLAX", level = 50 })
        local asked
        w.battle.random = function(n) if n == 24 or n == 256 then asked = asked or n end return (n or 1) - 1 end
        w.battle:hitOnce(w.battle.player, w.battle.enemy, data.moves.TACKLE, { calculateOnly = true })
        return asked == sides[1] and "game" or asked == sides[2] and "today" or tostring(asked)
      end
    end
    rule("the critical-hit roll", crits({ 256, 24 }), "game", "today")
    rule("a critical hit's damage over a plain one's", function()
      local function hit(crit)
        local w = fresh({ mine = "SNORLAX", foe = "SNORLAX", level = 50 })
        w.battle.random = function(n)
          if n == 24 then return crit and 0 or 23 end
          return (n or 1) - 1
        end
        w.battle.__ndxCalc = nil
        local chances = data.type_chart.battleRules.criticalChances
        local was = chances[0]
        chances[0] = crit and 256 or 0
        local d, info = w.battle:hitOnce(w.battle.player, w.battle.enemy, data.moves.STRENGTH, { calculateOnly = true })
        chances[0] = was
        T.eq(info.critical and true or false, crit, version .. ": critical or not, as asked")
        return d
      end
      return math.floor(hit(true) / hit(false) * 10 + 0.5)
    end, 20, 15)
    local function ticks(status, set)
      return function()
        local w = fresh({ mine = "SNORLAX", foe = "SNORLAX", level = 50 })
        local max = w.maxHp("enemy")
        if status then hurt(w, "enemy", status) end
        if set then set(w) end
        local hp = w.hp("enemy")
        if set then w.battle:tickWrap(w.battle.enemy) else w.battle:tickStatus(w.battle.enemy) end
        for _, n in ipairs({ 8, 16 }) do if hp - w.hp("enemy") == math.floor(max / n) then return n end end
        return -1
      end
    end
    rule("burn: one part in", ticks("BURN"), 8, 16)
    rule("a bind: one part in", ticks(nil, function(w)
      w.battle:volatile(w.battle.enemy).wrapCount, w.battle:volatile(w.battle.enemy).wrapMove = 4, "WRAP"
    end), 16, 8)
  end
  setOption(nil)
  sim.release()
end

T.finish("national_dex_gen3 Gen 1/2 modern rules")
