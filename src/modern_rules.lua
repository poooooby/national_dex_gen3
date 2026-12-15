-- Modern Rules on FireRed to Emerald (option `modern_rules`, off by default here; the same key as
-- Red to Crystal's src/gen12/modern_rules.lua): battles by today's rules instead of Gen 3's.
--
--   critical hits   1 in 24, 1 in 8, 1 in 2, always (stages 0 to 3), for 1.5x damage, not 2x
--   burn            takes 1/16 of the holder's HP a turn, not 1/8
--   paralysis       halves Speed, not quarters it; Electric types can't be paralyzed
--   sleep           lasts 1 to 3 turns, not 1 to 4
--   confusion       a 1 in 3 chance to hit itself, not 1 in 2
--   powder moves    don't affect Grass types (Effect Spore neither)
--   Toxic           never misses when a Poison type uses it
--   Ghost types     can't be trapped: they always switch out and always run from a wild battle
--   weather         from an ability lasts 5 turns (8 with the weather's rock), not the whole battle
--   sandstorm       raises the Sp. Def of Rock types by half
--   binding moves   take 1/8 of the target's HP a turn, not 1/16
--   Self-Destruct, Explosion   no longer halve the target's Defense
--   spread moves    do 75% to each of two targets, not 50%
--
-- Link battles, live or recorded, keep the game's rules: both games must work out the same battle
-- and the link fingerprint doesn't cover options.
--
-- The wraps are process-wide and installed once (hub `Rules.__ndxModern`); a later install only
-- hands over a new option reader. Install them before Move Split, whose wraps of Damage.calc and
-- Hit.run must stay the outermost.
local Modern = {}

-- one in n, by critical-hit stage
Modern.CRIT_ODDS = { [0] = 24, [1] = 8, [2] = 2, [3] = 1, [4] = 1 }
Modern.BIND_PART = 8
Modern.BURN_PART = 16
Modern.WEATHER_TURNS = 5
local TOXIC = 92
local WEATHER_OF = { DRIZZLE = "RAIN", SAND_STREAM = "SAND", DROUGHT = "SUN", SNOW_WARNING = "HAIL" }
-- what keeps a Pokemon in, hidden from the engine's checks while it asks about a Ghost type
local TRAPS = { "expTrapped", "escapePrevention", "expTrapTurns", "expIngrain" }

local state = {}          -- enabled() -> bool, ID = Types.ID

local function linked(st)
  return type(st) == "table" and (st.link or (type(st.kinds) == "table" and st.kinds.recordedLink)) and true or false
end
Modern.isLink = linked

local function active(st)
  return state.enabled ~= nil and state.enabled() and not linked(st)
end
Modern.active = active

local function hasType(b, t)
  if type(b) ~= "table" or t == nil then return false end
  local x = type(b.expTransform) == "table" and b.expTransform or nil
  return (x and x.type1 or b.type1) == t or (x and x.type2 or b.type2) == t or b.__ndxType3 == t
end

-- at load: the engine's hooks (a mod may only wrap them while it loads)
function Modern.hooks(mod)
  mod.hooks:wrap("battle.accuracy", function(nextFn, c)
    if type(c) == "table" and tonumber(c.moveNum) == TOXIC and state.ID and active(c.battle)
        and hasType(c.user, state.ID.POISON) then
      return true
    end
    return nextFn(c)
  end)
  mod.hooks:wrap("battle.run", function(nextFn, c)
    if type(c) == "table" and state.ID and active(c.battle) and hasType(c.battler, state.ID.GHOST) then return true end
    return nextFn(c)
  end)
end

-- opts: { require, log, enabled = fn() -> bool, flags = data/move_flags.lua,
--         abilities = RealAbilities, lengthen = fn(ad, user, st, weatherBefore) | nil }
function Modern.install(opts)
  local require, log = opts.require, opts.log
  local B = "src.core.game3.battle."
  local okR, Rules = pcall(require, B .. "rules")
  local okT, Types = pcall(require, B .. "types")
  local okD, Damage = pcall(require, B .. "damage")
  local okA, Adapter = pcall(require, B .. "adapter")
  local okE, Engine = pcall(require, B .. "engine")
  if not (okR and okT and okD and okA and okE and type(Rules.crit) == "table") then
    if log then log:warn("modern rules are off: the battle engine's functions were not found") end
    return nil
  end
  local okAb, Ab = pcall(require, B .. "abilities")
  local okF, Effects = pcall(require, B .. "effects")
  local okS, Chip = pcall(require, B .. "status")
  local okRe, Residuals = pcall(require, B .. "residuals")
  local okC, Caps = pcall(require, B .. "capabilities")
  local okEf, EffectIds = pcall(require, B .. "effect_ids")
  local ID = Types.ID

  state.enabled, state.ID = opts.enabled, ID
  local hub = Rules.__ndxModern
  local first = hub == nil
  hub = hub or {}
  Rules.__ndxModern = hub
  -- (the wraps ask the hub, so a later copy of this mod's answers count)
  hub.active, hub.hasType, hub.lengthen = active, hasType, opts.lengthen
  hub.powder = type(opts.flags) == "table" and opts.flags.powder or {}

  local RA = opts.abilities
  if type(RA) == "table" and type(RA.speedModifiers) == "table" then
    -- the cart's Speed has the quarter off already (Quick Feet puts it back itself)
    RA.speedModifiers.modernRules = function(ad, b)
      if ad and b and ad:status(b) == "PAR" and active(ad._st) and ad:abilityOf(b) ~= "QUICK_FEET" then return 2 end
      return 1
    end
  end
  if not first then return hub end

  -- ------------------------------------------------------------- critical hits and damage
  local crit = Rules.crit
  local roll, multiplier, stock = crit.roll, crit.multiplier, crit.CHANCE
  crit.roll = function(attacker, move, highCrit, rng, st, ...)
    if not hub.active(st) then return roll(attacker, move, highCrit, rng, st, ...) end
    crit.CHANCE = Modern.CRIT_ODDS
    local ok, hit = pcall(roll, attacker, move, highCrit, rng, st, ...)
    crit.CHANCE = stock
    if not ok then error(hit, 0) end
    return hit
  end
  -- the 1.5x goes on in Damage.base, whole numbers only: the cart's multiplier is asked between
  local inCalc = false
  crit.multiplier = function(...)
    if inCalc then return 1 end
    return multiplier(...)
  end
  local calc = Damage.calc
  Damage.calc = function(attacker, defender, moveId, o, ...)
    local st = type(o) == "table" and (o.st or (type(o.adapter) == "table" and o.adapter._st)) or nil
    local was = inCalc
    inCalc = st ~= nil and hub.active(st)
    local ok, dmg, info = pcall(calc, attacker, defender, moveId, o, ...)
    inCalc = was
    if not ok then error(dmg, 0) end
    return dmg, info
  end
  local function copyOf(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
  end
  local base = Damage.base
  Damage.base = function(attacker, defender, move, o, ...)
    local st = type(o) == "table" and (o.st or (type(o.adapter) == "table" and o.adapter._st)) or nil
    if not (st and hub.active(st)) then return base(attacker, defender, move, o, ...) end
    if okEf and type(move) == "table" and tonumber(move.effect) == EffectIds.EXPLOSION then
      move = copyOf(move)
      move.effect = 0
    end
    local spread = o.spread
    if spread then
      o = copyOf(o)
      o.spread = nil
    end
    local n = base(attacker, defender, move, o, ...)
    if type(n) ~= "number" then return n end
    -- (the formula adds 2 last)
    local d = math.max(0, n - 2)
    if spread then d = math.max(1, math.floor(d * 3 / 4)) end
    local t = tonumber(o.moveType) or tonumber(move.type) or 0
    if o.weatherKind == "SAND" and t ~= ID.MYSTERY and not Types.isPhysical(t) and hub.hasType(defender, ID.ROCK) then
      d = math.floor(d * 2 / 3)
    end
    n = d + 2
    if inCalc and o.crit then n = math.floor(n * 3 / 2) end
    return n
  end

  -- ------------------------------------------------------------- status problems
  local new = Adapter.new
  Adapter.new = function(...)
    local a = new(...)
    if type(a) ~= "table" then return a end
    local can = a.canApplyStatus
    if type(can) == "function" then
      a.canApplyStatus = function(self, b, status, ...)
        if type(b) == "table" and (status == "PAR" or status == "PARALYSIS") and hub.active(self._st)
            and not self:status(b) and hub.hasType(b, ID.ELECTRIC) then
          return false, "type"
        end
        return can(self, b, status, ...)
      end
    end
    local sleep = a.rollSleepTurns
    if type(sleep) == "function" then
      -- the counter is one more than the turns slept through
      a.rollSleepTurns = function(self, ...)
        if not hub.active(self._st) then return sleep(self, ...) end
        return self:roll(2, 4)
      end
    end
    -- confusion: the roll right after "X is confused!" and its animation (an animation alone is
    -- also how a Pokemon becomes confused)
    local say, anim, rng = a.sayText, a.playAnim, a.rng
    local told, armed = false, false
    if type(say) == "function" and type(anim) == "function" and type(rng) == "function" then
      a.sayText = function(self, id, ...)
        told, armed = id == "STRINGID_PKMNISCONFUSED", false
        return say(self, id, ...)
      end
      a.playAnim = function(self, kind, name, ...)
        armed = told and name == "CONFUSION" and hub.active(self._st)
        told = false
        return anim(self, kind, name, ...)
      end
      a.rng = function(self, ...)
        local f = rng(self, ...)
        if not armed then return f end
        armed = false
        return function(lo, hi)
          if lo == 0 and hi == 1 then return f(0, 2) == 0 and 0 or 1 end
          return f(lo, hi)
        end
      end
    end
    return a
  end

  if okS and type(Chip) == "table" and type(Chip.tickChip) == "function" then
    local tick = Chip.tickChip
    Chip.tickChip = function(b, ad, ...)
      if type(b) == "table" and type(ad) == "table" and ad:status(b) == "BRN" and hub.active(ad._st)
          and not ad:isFainted(b) then
        local msg = ad:sayText("STRINGID_PKMNHURTBYBURN", { atk = b })
        if ad.playAnim then ad:playAnim("status", "BURN", b, b) end
        ad:applyHpLoss(b, math.max(1, math.floor(ad:maxHp(b) / Modern.BURN_PART)))
        return { msg }
      end
      return tick(b, ad, ...)
    end
  end

  -- ------------------------------------------------------------- what a type keeps off
  if okF and type(Effects.run) == "function" then
    local run = Effects.run
    Effects.run = function(id, ad, user, target, move, moveId, moveCtx, ...)
      if type(ad) == "table" and type(target) == "table" and target ~= user and hub.active(ad._st) then
        local name = type(move) == "table" and type(move.id) == "string" and move.id:upper():gsub("[^%w]", "") or nil
        if (id == "EXP_PARALYZE_EFFECT" and hub.hasType(target, ID.ELECTRIC))
            or (name and hub.powder[name] and hub.hasType(target, ID.GRASS)) then
          if type(moveCtx) == "table" then moveCtx.failed = true end
          ad:sayText("STRINGID_ITDOESNTAFFECT", { def = target })
          return true
        end
      end
      return run(id, ad, user, target, move, moveId, moveCtx, ...)
    end
  end
  if okAb and type(Ab.applyStatus) == "function" then
    local applyStatus = Ab.applyStatus
    Ab.applyStatus = function(ad, holder, victim, status, ...)
      if type(ad) == "table" and type(victim) == "table" and hub.active(ad._st) then
        if status == "PAR" and hub.hasType(victim, ID.ELECTRIC) then return false end
        if type(holder) == "table" and hub.hasType(victim, ID.GRASS) and ad:abilityOf(holder) == "EFFECT_SPORE" then
          return false
        end
      end
      return applyStatus(ad, holder, victim, status, ...)
    end
  end

  -- ------------------------------------------------------------- Ghost types are never held
  if okAb and type(Ab.escapeBlocker) == "function" then
    local blocker = Ab.escapeBlocker
    Ab.escapeBlocker = function(ad, b, ...)
      if type(ad) == "table" and hub.active(ad._st) and hub.hasType(b, ID.GHOST) then return nil end
      return blocker(ad, b, ...)
    end
  end
  for _, name in ipairs({ "canSwitch", "canRun" }) do
    local ask = Engine[name]
    if type(ask) == "function" then
      Engine[name] = function(st, ad, b, ...)
        local who = b or (type(st) == "table" and st.player) or nil
        if not (type(who) == "table" and hub.active(st) and hub.hasType(who, ID.GHOST)) then return ask(st, ad, b, ...) end
        -- the traps are put aside, so every other reason to say no (the Battle Arena, a trainer) stands
        local kept = {}
        for i, key in ipairs(TRAPS) do
          kept[i] = who[key]
          who[key] = nil
        end
        local ok, can, why = pcall(ask, st, ad, b, ...)
        for i, key in ipairs(TRAPS) do who[key] = kept[i] end
        if not ok then error(can, 0) end
        return can, why
      end
    end
  end

  -- ------------------------------------------------------------- weather and binding moves
  if okAb and type(Ab.switchIn) == "function" then
    local switchIn = Ab.switchIn
    Ab.switchIn = function(ad, b, ...)
      local st = type(ad) == "table" and ad._st or nil
      local kind = type(b) == "table" and st and hub.active(st) and not ad:isFainted(b) and WEATHER_OF[ad:abilityOf(b)] or nil
      if not kind then return switchIn(ad, b, ...) end
      local before = st.weather
      local up = Rules.weather.kind(before)
      if up == kind then return false end             -- it is up already: nothing to say
      local r = switchIn(ad, b, ...)
      if Rules.weather.kind(st.weather) == kind and (tonumber(st.weatherTurns) or 0) <= 0 then
        st.weatherTurns = Modern.WEATHER_TURNS
        if hub.lengthen then pcall(hub.lengthen, ad, b, st, before) end
      end
      return r
    end
  end
  if okC and okRe and type(Residuals.register) == "function" and tonumber(Caps.partialTrapChipDenom) then
    local part = Caps.partialTrapChipDenom
    local order = Rules.BATTLER_PHASES_ORDER
    for i, name in ipairs(order) do
      if name == "ndx_bind_on" or name == "partial_trap_chip" then
        table.insert(order, i, "ndx_modern_bind")
        break
      end
    end
    Residuals.register("ndx_modern_bind", function(ctx)
      Caps.partialTrapChipDenom = ctx and ctx.adapter and hub.active(ctx.adapter._st) and Modern.BIND_PART or part
    end)
  end
  return hub
end

return Modern
