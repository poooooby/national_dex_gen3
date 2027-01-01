-- Modern Rules on Red to Crystal (option `modern_rules`: on by default on Red / Blue / Yellow, off
-- on Gold / Silver / Crystal): battles by today's rules.
--
-- Red / Blue / Yellow drop the Gen 1 bugs:
--
--   * a ruleset of ours (`national_dex_gen3_modern`, hidden from the game's own Options list) is
--     registered at load: the engine's modern_clean switches (no 1/256 miss, no Focus Energy bug,
--     Hyper Beam always recharges, AI PP, the HP / Substitute / stat-cap bugs fixed) plus stages
--     kept on a critical hit, badge boosts applied once, and poison / burn / Leech Seed at the end
--     of the round. While the option is on, battle.started puts it on the battle (the save's own
--     ruleset choice is left as it is, and comes back when the option is off).
--   * critical hits: 1 in 24, 1 in 8 for a high-critical move, 1 in 2 with Focus Energy as well,
--     always at +3 stages; x1.5 damage, screens ignored (a battle.damage wrap rolls it, runs the
--     game's formula without its own critical hit and scales the result). The mechanics layer's
--     "noCrit" / "forceCrit" answers (Lucky Chant, Battle Armor, Scope Lens ...) still decide
--     first.
--
-- Gold / Silver / Crystal: the same critical hits (a battle.crit wrap rolls them, Scope Lens and the
-- species' own items counted), burns take 1/16 and binding moves 1/8 of the HP each turn.
--
-- Both (ModernRules.mechanics, on the mechanics layer's hooks): paralysis halves Speed and never
-- takes an Electric type; powder moves don't affect Grass types; a Ghost type is never trapped and
-- always gets away; Toxic never misses from a Poison type; sleep is 1 to 3 turns; confusion is 1 in
-- 3; Explosion and Self-Destruct don't halve the target's Defense.
--
-- FireRed to Emerald: src/modern_rules.lua, the same option.

local ModernRules = {}

ModernRules.ID = "national_dex_gen3_modern"
ModernRules.RULESET = {
  name = "WoobleDex modern", hidden = true,
  statCapRollbackBug = false, oneIn256Miss = false, critUsesBaseSpeed = true, critIgnoresStages = false,
  randMin = 217, randMax = 255, focusEnergyBug = false, enemyUnlimitedPP = false,
  hyperBeamSkipRechargeOnKO = false, residualAfterMove = false, badgeBoostReapplyBug = false,
  zeroDamageMiss = false, statusPenaltyIsBaked = false, healHpLowByteBug = false,
  toxicFlagSurvivesCure = false, substituteZeroHpBug = false,
}
-- one in n, by stage (0, +1, +2, +3 and up)
ModernRules.CRIT_ODDS = { 24, 8, 2, 1 }

function ModernRules.critStage(battler, move)
  local stage = 0
  if move and move.highCrit then stage = stage + 1 end
  if battler and battler.focusEnergy then stage = stage + 2 end
  return stage
end

-- the layer's "forceCrit" without the chance it gives a raised ratio, which counts as stages here
function ModernRules.alwaysCrits(core, A, b)
  if not core.hooks.forceCrit then return false end
  core.critByStage = true
  local ok, yes = pcall(core.ask, core, "forceCrit", A, b)
  core.critByStage = nil
  return ok and yes and true or false
end

-- a link battle: Red's kind "link" (src/link/LinkBattle.lua), Gold's linkBattle (LinkBattle2)
function ModernRules.isLink(battle)
  return type(battle) == "table" and (battle.kind == "link" or battle.linkBattle == true)
end

-- a critical hit's stage on Gold: the engine's ladder (a high-critical move two rungs, Focus Energy
-- one, Scope Lens one; Lucky Punch and Stick exactly two) as today's
function ModernRules.goldCritStage(c)
  local level = tonumber(c.criticalLevel) or 0
  local mon = c.attacker or {}
  if (mon.species == "CHANSEY" and mon.item == "LUCKY_PUNCH")
      or (mon.species == "FARFETCH_D" and mon.item == "STICK") then
    return 2 + (c.highCrit and 1 or 0)
  end
  local ok, v = pcall(function() return c.battle:volatile(mon) end)
  local focus = ok and type(v) == "table" and v.focusEnergy and true or false
  local rest = math.max(0, level - (c.highCrit and 2 or 0) - (focus and 1 or 0))
  return (c.highCrit and 1 or 0) + (focus and 2 or 0) + rest
end

local PARALYZES = { THUNDER_WAVE = true, STUN_SPORE = true, GLARE = true }

-- the rules both games share, on the mechanics layer's hooks (src/gen12/mech/core.lua)
function ModernRules.mechanics(core, on)
  local function active(A) return on() and not ModernRules.isLink(A.battle) end
  local function first(name, fn)
    core.hooks[name] = core.hooks[name] or {}
    table.insert(core.hooks[name], 1, fn)
  end
  core:on("speed", function(s, A, b)
    if A:status(b) == "PAR" and active(A) and not (core.abilityOf and core.abilityOf(A, b) == "QUICKFEET") then s = s * 2 end
    return s
  end)
  core:on("beforeMove", function(A, u, t, m)
    if not (t and m and t ~= u) or A:hp(t) <= 0 or not active(A) then return nil end
    if (PARALYZES[m.id] and A:hasType(t, "ELECTRIC"))
        or (core.moveFlag and core.moveFlag("powder", m) and A:hasType(t, "GRASS")) then
      return A:text("It doesn't affect %s...", A:name(t))
    end
  end)
  core:on("blockStatus", function(A, b, s)
    if s == "PAR" and A:hasType(b, "ELECTRIC") and active(A) then return "" end
  end)
  core:on("accuracy", function(A, u, t, m)
    if m and m.id == "TOXIC" and A:hasType(u, "POISON") and active(A) then return true end
  end)
  -- (before every trap's own answer: false lets it go)
  first("trapped", function(A, b)
    if A:hasType(b, "GHOST") and active(A) then return false end
  end)
  -- (before Early Bird halves it) the count a game sleeps through: Red loses the turn it wakes up
  -- on, Gold doesn't
  first("statusInflicted", function(A, ev)
    local b = ev.target
    if not (b and A:status(b) == "SLP" and active(A)) then return end
    local n = A:rng(3) + 1
    local mon = A:mon(b)
    if A.gen == 1 then
      b.sleepTurns = n
      if mon then mon.sleepTurns = n end
    elseif mon and mon.statusTurns then
      mon.statusTurns = n + 1
    end
  end)
  if core.gen == 2 then
    -- (the game took 1/16, rounded down; a Binding Band's share on top is kept)
    core:on("trapDamage", function(n, A, _, b)
      if not (b and active(A)) then return end
      local max = A:maxHp(b)
      return n * math.max(1, math.floor(max / 8)) / math.max(1, math.floor(max / 16))
    end)
  end
end

-- the confusion roll (1 in 2 on both games) as 1 in 3: the first 0-255 roll asked once the count has
-- gone down for the turn. `count()` reads it; `byte(...)` says whether a call is that roll.
local function thirds(count, rng, three)
  local start, done = count(), false
  return function(...)
    if not done and start and count() == start - 1 then
      local a, b = ...
      if (a == 0 and b == 255) or (a == 256 and b == nil) then
        done = true
        return three(rng) and 0 or 255
      end
    end
    return rng(...)
  end
end

-- process-wide wraps (games switch in-process): the hub asks the copy of the mod loaded last
local function hubOn(holder, own)
  local hub = rawget(holder, "__ndxModern")
  local fresh = hub == nil
  if fresh then
    hub = {}
    rawset(holder, "__ndxModern", hub)
  end
  hub.active = own
  return hub, fresh
end

local function installRed(require, active)
  local ok, Status = pcall(require, "src.battle.Status")
  if not (ok and type(Status) == "table" and type(Status.beforeMove) == "function") then return end
  local hub, fresh = hubOn(Status, active)
  if not fresh then return end
  local beforeMove = Status.beforeMove
  Status.beforeMove = function(b, rng, battle, ...)
    if type(b) == "table" and (b.confusedTurns or 0) > 1 and type(rng) == "function" and battle and hub.active(battle) then
      rng = thirds(function() return b.confusedTurns end, rng, function(r) return r(1, 3) == 1 end)
    end
    return beforeMove(b, rng, battle, ...)
  end
end

local function installGold(require, active, hasType)
  local ok, Battle = pcall(require, "src.battle.gen2.Battle")
  if not (ok and type(Battle) == "table") then return nil end
  local hub, fresh = hubOn(Battle, active)
  hub.hasType = hasType
  if not fresh then return Battle end
  if type(Battle.canAct) == "function" then
    local canAct = Battle.canAct
    Battle.canAct = function(self, mon, ...)
      local state = self:volatile(mon)
      if not ((state.confuseCount or 0) > 1 and type(self.random) == "function" and hub.active(self)) then
        return canAct(self, mon, ...)
      end
      local random = self.random
      self.random = thirds(function() return state.confuseCount end, random, function(r) return r(3) == 0 end)
      local r = { pcall(canAct, self, mon, ...) }
      self.random = random
      if not r[1] then error(r[2], 0) end
      return (unpack or table.unpack)(r, 2)
    end
  end
  -- a Ghost type's switch and escape: its wrap and the foe's Mean Look put aside for the question
  for _, name in ipairs({ "switchLocked", "tryRun" }) do
    local ask = Battle[name]
    if type(ask) == "function" then
      Battle[name] = function(self, ...)
        if not (self.player and self.enemy and hub.active(self) and hub.hasType(self, self.player, "GHOST")) then
          return ask(self, ...)
        end
        local mine, theirs = self:volatile(self.player), self:volatile(self.enemy)
        local wrap, pins = mine.wrapCount, theirs.trapsTarget
        mine.wrapCount, theirs.trapsTarget = nil, nil
        local r = { pcall(ask, self, ...) }
        if mine.wrapCount == nil then mine.wrapCount = wrap end
        if theirs.trapsTarget == nil then theirs.trapsTarget = pins end
        if not r[1] then error(r[2], 0) end
        return (unpack or table.unpack)(r, 2)
      end
    end
  end
  return Battle
end

-- opts: { mod, require, generation, option = fn(key) -> value,
--         mech = fn() -> { core, adapter, deps } | nil }
function ModernRules.install(opts)
  local mod = opts.mod
  local generation = opts.generation or 1
  local function on()
    local ok, v = pcall(opts.option, "modern_rules")
    if generation == 2 then return ok and v == true end
    return not ok or v ~= false
  end
  local function active(battle) return on() and not ModernRules.isLink(battle) end
  local layer = opts.mech and opts.mech()
  local core, Adapter = layer and layer.core, layer and layer.adapter
  if core then ModernRules.mechanics(core, on) end
  local function adapterFor(battle)
    return Adapter and Adapter.adapter and Adapter.adapter(battle, layer.deps) or nil
  end
  -- a Ghost type always gets away from a wild battle
  mod.hooks:wrap("battle.run", function(nextFn, c, ...)
    local battle = type(c) == "table" and (c.battle or (core and core.lastAdapter and core.lastAdapter.battle)) or nil
    if battle and battle.player and active(battle) then
      local A = adapterFor(battle)
      if A and A:hasType(battle.player, "GHOST") then return true end
    end
    return nextFn(c, ...)
  end)
  if generation == 2 then
    return ModernRules.gold(opts, on, active, core, adapterFor)
  end
  installRed(opts.require, active)
  if mod.content and mod.content.rulesets then
    local ok, err = pcall(function()
      if mod.content.rulesets:get(ModernRules.ID) == nil then
        mod.content.rulesets:register(ModernRules.ID, ModernRules.RULESET)
      end
    end)
    if not ok and mod.log then mod.log:warn("modern rules: no ruleset: %s", tostring(err)) end
  end

  mod.events:on("battle.started", function(ev)
    local battle = ev and ev.battle
    -- a link battle keeps the ruleset both players agreed on: the link fingerprint does not cover
    -- options, so one player's Modern Rules would desync the two games
    if not battle or ModernRules.isLink(battle) then return end
    local rulesets = battle.data and battle.data.rulesets
    local ours = rulesets and rulesets[ModernRules.ID]
    if on() and ours then
      battle.__ndxSavedRuleset = battle.__ndxSavedRuleset or battle.ruleset
      battle.ruleset = ours
    end
  end)

  mod.hooks:wrap("battle.damage", function(nextFn, c)
    if not (c and c.battle and c.move and on()) or ModernRules.isLink(c.battle) then return nextFn(c) end
    local o = c.opts
    if (c.move.power or 0) == 0 or (o and (o.forceCrit == false or o.typeless)) then return nextFn(c) end
    local crit = o and o.forceCrit == true or nil         -- an always-critical move
    local mech = crit == nil and opts.mech and opts.mech()
    local A = mech and mech.adapter and mech.adapter.adapter and mech.adapter.adapter(c.battle, mech.deps)
    local core = mech and mech.core
    if core and A then
      if core.hooks.noCrit and core:ask("noCrit", A, c.user, c.target) then crit = false
      elseif ModernRules.alwaysCrits(core, A, c.user) then crit = true end
    end
    if crit == nil then
      local more = core and A and core:fold("critStage", 0, A, c.user) or 0
      local odds = ModernRules.CRIT_ODDS[math.min(4, ModernRules.critStage(c.user, c.move) + more + 1)]
      local rng = (o and o.rng) or c.rng or love.math.random
      crit = odds <= 1 or rng(1, odds) == 1
    end
    local copy = {}
    for k, v in pairs(o or {}) do copy[k] = v end
    copy.forceCrit, copy.explode = false, nil       -- (Explosion doesn't halve Defense today)
    if crit then copy.screens = false end
    c.opts = copy
    local dmg, info = nextFn(c)
    c.opts = o
    if crit and type(dmg) == "number" and dmg > 0 then
      dmg = math.max(1, math.floor(dmg * 3 / 2))
      if type(info) == "table" then info.crit = true end
    end
    return dmg, info
  end)
end

-- Gold / Silver / Crystal
function ModernRules.gold(opts, on, active, core, adapterFor)
  local mod = opts.mod
  local Battle = installGold(opts.require, active, function(battle, mon, t)
    local A = adapterFor(battle)
    return A ~= nil and A:hasType(mon, t)
  end)
  -- the burn's share, read each turn: today's for a battle these rules run
  if Battle and tonumber(Battle.BURN_FRACTION) then
    local hub = rawget(Battle, "__ndxModern")
    hub.burn = hub.burn or Battle.BURN_FRACTION
    local now
    local function set(battle)
      now = battle
      Battle.BURN_FRACTION = battle and active(battle) and 16 or hub.burn
    end
    set(nil)
    mod.events:on("battle.started", function(ev) set(ev and ev.battle) end)
    mod.events:on("battle.ended", function() set(nil) end)
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id and ev.key == "modern_rules" then set(now) end
    end)
  end
  mod.hooks:wrap("battle.crit", function(nextFn, c)
    if not (type(c) == "table" and c.battle and c.attacker and active(c.battle)) then return nextFn(c) end
    local calc = rawget(c.battle, "__ndxCalc")
    if calc and calc.crit then return true end
    local A = core and adapterFor(c.battle)
    if A then
      if core.hooks.noCrit and core:ask("noCrit", A, c.attacker, A:foe(c.attacker)) then return false end
      if ModernRules.alwaysCrits(core, A, c.attacker) then return true end
    end
    local more = A and core:fold("critStage", 0, A, c.attacker) or 0
    local odds = ModernRules.CRIT_ODDS[math.min(4, ModernRules.goldCritStage(c) + more + 1)]
    if odds <= 1 then return true end
    local random = c.random or c.battle.random
    if type(random) == "function" then return random(odds) == 0 end
    return love.math.random(odds) == 1
  end)
  mod.hooks:wrap("battle.damage", function(nextFn, c)
    if not (type(c) == "table" and c.battle and c.opts and active(c.battle)) then return nextFn(c) end
    if c.opts.defenseHalved then c.opts.defenseHalved = false end
    local dmg, info = nextFn(c)
    -- the formula's 2x made 1.5x
    if c.opts.critical and type(dmg) == "number" and dmg > 0 then dmg = math.max(1, math.floor(dmg * 3 / 4)) end
    return dmg, info
  end)
end

return ModernRules
