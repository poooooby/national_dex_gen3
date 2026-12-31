-- Modern Rules on the DS games (option modern_rules, off by default; src/modern_rules.lua is the other games'):
-- battles by today's rules where HeartGold's and Black's are older.
--
--                      HeartGold, SoulSilver           Black, White
--   critical hits      1 in 24, 1 in 8, 1 in 2, always, for 1.5x damage, not 2x (both)
--   burn               takes 1/16 a turn, not 1/8 (both)
--   paralysis          halves Speed, not quarters it; Electric types can't be paralyzed (both)
--   sleep              1 to 3 turns, not 1 to 4        the game's own
--   confusion          1 in 3 to hit itself, not 1 in 2 (both)
--   powder moves       don't affect Grass types (both)
--   Toxic              never misses when a Poison type uses it (both)
--   Ghost types        can't be trapped and always run (both)
--   weather            from an Ability lasts 5 turns, HeartGold's rocks make it 8 (both)
--   binding moves      take 1/8 a turn, not 1/16 (both)
--   Explosion          no longer halves Defense        the game's own
--
-- A battle with another player keeps the game's rules. The wraps are on modules that outlive a session: they are put
-- in once, after every other one of ours, and ask `hub.on`, set only while a session with this mod is open.
local Modern = {}
local floor, max, min = math.floor, math.max, math.min

local function wrap(module, name, build, aliases)
  local original = module[name]
  if type(original) ~= "function" then error("the engine has no " .. name, 0) end
  local ours = build(original)
  module[name] = ours
  for key, value in pairs(aliases or {}) do if value == original then aliases[key] = ours end end
end
local TOXIC, BURNED, BOUND = 92, 95, 262
local ROCKS = { hail = 110, sand = 111, sun = 112, rain = 113 } -- what HeartGold's do, by effect

-- the 1 in n of HeartGold's stages, by the number it rolls
local ODDS = { [16] = 24, [8] = 8, [4] = 2, [3] = 1, [2] = 1 }

local function heartgold(hub, E)
  local Ailments, Types, Abilities, Rules = E.Ailments, E.Types, E.Abilities, E.Rules
  local ELECTRIC, GRASS, POISON, GHOST = 13, 12, 3, 7
  -- the battle that goes on, for the calls that aren't told
  local function active(b)
    b = b or Rules.__ndxMoves and Rules.__ndxMoves.battle
    return hub.on ~= nil and hub.on.enabled() and not (b and (b.duel or b.exchange))
  end
  hub.active = active
  -- fn with the random numbers of `holder` going through `turn(n, roll)`; nothing in it waits for a line
  local function rolling(holder, turn, fn, ...)
    local own = holder.random
    holder.random = function(n) return turn(n, own) end
    local ok, r = pcall(fn, ...)
    holder.random = own
    if not ok then error(r, 0) end
    return r
  end

  wrap(E.Damage, "critical", function(original)
    return function(a)
      if not active(a.battle) then return original(a) end
      return rolling(a, function(n, roll) return roll(ODDS[n] or n) end, original, a)
    end
  end)
  -- (Sniper's 3x becomes 2.25x)
  wrap(E.HeldItems, "boosts", function(original)
    return function(a, damage)
      if a.critical and active(a.battle) then damage = floor(damage * 3 / 4) end
      return original(a, damage)
    end
  end)
  wrap(E.Field, "damage", function(original)
    return function(a, base)
      -- (Explosion's halved Defense, taken back)
      if a.crumbles and active(a.battle) then base = floor(base / 2) end
      return original(a, base)
    end
  end)
  wrap(E.Order, "speed", function(original)
    return function(b, mon, ...)
      if mon.status ~= "paralyze" or not active(b) or Abilities.of(mon) == Abilities.QUICK_FEET then return original(b, mon, ...) end
      mon.status = nil
      local ok, speed = pcall(original, b, mon, ...)
      mon.status = "paralyze"
      if not ok then error(speed, 0) end
      return floor(speed / 2)
    end
  end)
  wrap(Ailments, "refusal", function(original)
    return function(mon, kind, ...)
      local id = original(mon, kind, ...)
      if id == nil and kind == "paralyze" and Types.is(mon, ELECTRIC) and active() then return 27 end
      return id
    end
  end, Rules)
  wrap(Ailments, "afflict", function(original)
    return function(mon, kind, random, ...)
      if kind == "sleep" and active() then
        local own = random
        random = function(n) return own(n == 4 and 3 or n) end
      end
      return original(mon, kind, random, ...)
    end
  end, Rules)
  wrap(Rules, "statusCheck", function(original)
    return function(user, random, move, lines, b)
      if not ((user.volatile.confused or 0) > 0 and active(b)) then return original(user, random, move, lines, b) end
      -- the first toss of a coin of a confused one is whether it hurts itself
      local tossed
      return original(user, function(n, ...)
        if n == 2 and not tossed and (user.volatile.confused or 0) > 0 then
          tossed = true
          return random(3) == 1 and 1 or 2
        end
        return random(n, ...)
      end, move, lines, b)
    end
  end)
  wrap(E.Carry, "divert", function(original)
    return function(a)
      local shown = original(a)
      if a.target == a.user or not Types.is(a.target, GRASS) or not hub.on or not hub.on.powder[a.move.id] or not active(a.battle) then
        return shown
      end
      local own = a.effect
      a.effect = setmetatable({ before = function()
        return hub.on.refuse(a, "It doesn't affect " .. E.called(a.target) .. "...", a.target)
      end }, { __index = own })
      return shown
    end
  end)
  wrap(Abilities, "certain", function(original)
    return function(a)
      return original(a) or a.move.id == TOXIC and Types.is(a.user, POISON) and active(a.battle)
    end
  end)
  wrap(Rules, "trappedBy", function(original)
    return function(mon, ...)
      if Types.is(mon, GHOST) and active() then return false end
      return original(mon, ...)
    end
  end)
  hub.runs = function(b) return Types.is(b.ally, GHOST) end
  wrap(E.Entry, "steps", function(original)
    return function(b)
      local steps = original(b)
      return function()
        local weather, turns = b.weather, b.field.weatherTurns
        local event = steps()
        local mon = event and event.mon
        -- (an Ability's weather is the one without a number of turns)
        if mon and b.weather and not b.field.weatherTurns and (b.weather ~= weather or turns) and not b.field.ndxStrong
            and active(b) then
          b.field.weatherTurns = 5 + (ROCKS[b.weather] and E.Holding.has(mon, ROCKS[b.weather]) or 0)
        end
        return event
      end
    end
  end)
  wrap(E.Residual, "steps", function(original)
    return function(b)
      local steps = original(b)
      return function()
        local event = steps()
        local id = event and event.user and event.old and type(event.message) == "table" and event.message.id
        if (id == BURNED or id == BOUND) and event.user.hp < event.old and active(b) then
          local mon = event.user
          local lost, part = event.old - mon.hp, nil
          if id == BURNED then part = Abilities.of(mon) == Abilities.HEATPROOF and 32 or 16
          else part = lost > max(1, floor(mon.maxHp / 16)) and 6 or 8 end -- (more than that: a Binding Band)
          mon.hp = max(0, event.old - max(1, floor(mon.maxHp / part)))
        end
        return event
      end
    end
  end)
end

local function black(hub, require)
  local Rules, DSHooks = require("src.core.game5.battle.Rules"), require("src.mods.DSHooks")
  local Battle, dice = require("src.core.game5.Battle"), require("src.core.game5.battle.Random").dice
  local GRASS, ELECTRIC, POISON, GHOST = 11, 12, 3, 7
  local PARALYZED, CONFUSED, SNAPPED, HURT_ITSELF, UNAFFECTED = 1, 348, 351, 80, 210
  local STURDY_CRIT, SHELL_ARMOR = 4, 75
  local function active(b) return hub.on ~= nil and hub.on.enabled() and b ~= nil and not b.duel end
  hub.active = active
  local function is(b, mon, kind) return hub.on.K.is(b, mon, kind) end
  -- what Overcoat's and the Safety Goggles' moment says of a powder move (battle_rules.lua asks held.lua)
  function hub.barred(b, target, move)
    if active(b) and hub.on.powder[move.id] and is(b, target, GRASS) then
      return "It doesn't affect " .. hub.on.K.called(b, target) .. "..."
    end
  end

  -- the game's own rolls are 1 in 16 and, with Focus Energy, 1 in 4
  wrap(DSHooks, "crit", function(original)
    return function(b, attacker, move, high, roll)
      if not active(b) or not b.stages or not b.stages[attacker] then return original(b, attacker, move, high, roll) end
      local focused = b.stages[attacker].focus
      local hit = original(b, attacker, move, high, function()
        local own, struck = roll(), Rules.__ndxMoves and Rules.__ndxMoves.struck
        if not focused then return own and dice(3) <= 2 end
        if own or not struck then return own end
        local ability = Rules.ability(b, struck)
        return ability ~= STURDY_CRIT and ability ~= SHELL_ARMOR and dice(3) == 1
      end)
      hub.critical = hit or nil
      return hit
    end
  end)
  wrap(Rules, "baseDamage", function(original)
    return function(b, source, target, move, amount)
      if hub.critical then
        hub.critical = nil
        if active(b) then amount = max(1, floor(amount * 3 / 4)) end
      end
      return original(b, source, target, move, amount)
    end
  end)
  wrap(Rules, "stat", function(original)
    return function(b, mon, i, ...)
      if i ~= 4 or mon.status ~= PARALYZED or not active(b) or Rules.ability(b, mon) == 95 then return original(b, mon, i, ...) end
      mon.status = nil
      local ok, value = pcall(original, b, mon, i, ...)
      mon.status = PARALYZED
      if not ok then error(value, 0) end
      return max(1, floor(value / 2))
    end
  end)
  wrap(Rules, "afflict", function(original)
    return function(b, mon, kind, ...)
      if kind == PARALYZED and active(b) and is(b, mon, ELECTRIC) then return false end
      return original(b, mon, kind, ...)
    end
  end)
  -- (the engine's own moves ask a function of its own)
  wrap(Rules, "effects", function(original)
    return function(b, source, target, move, ...)
      if move.ailment == PARALYZED and active(b) and is(b, target, ELECTRIC) then
        if move.category == 0 then
          b:notify(target, UNAFFECTED)
          return true
        end
        move = setmetatable({ ailment = 0 }, { __index = move })
      end
      return original(b, source, target, move, ...)
    end
  end)
  -- Confusion is taken over whole: its toss is inside the engine's function.
  wrap(Rules, "canAct", function(original)
    return function(b, mon, ...)
      local s = b.stages[mon]
      if not (s and s.confused and active(b)) then return original(b, mon, ...) end
      local left = s.confused
      s.confused = nil
      if not original(b, mon, ...) then
        s.confused = s.confused or left
        return false
      end
      if left == 0 then
        b:notify(mon, SNAPPED)
        return true
      end
      s.confused = left - 1
      b:notify(mon, CONFUSED)
      if dice(3) ~= 1 then return true end
      local damage = floor((floor(2 * mon.level / 5) + 2) * 40 * Rules.stat(b, mon, 2) / Rules.stat(b, mon, 3) / 50) + 2
      mon.hp = max(0, mon.hp - damage)
      b:say(b:msg(15, HURT_ITSELF))
      return false
    end
  end)
  wrap(Rules, "accurate", function(original)
    return function(b, source, target, move, ...)
      if move.id == TOXIC and active(b) and is(b, source, POISON) then return true end
      return original(b, source, target, move, ...)
    end
  end)
  wrap(Rules, "trapped", function(original)
    return function(b, mon, ...)
      if active(b) and is(b, mon, GHOST) then return false end
      return original(b, mon, ...)
    end
  end)
  hub.runs = function(b) return is(b, b.hero, GHOST) end
  -- how long an Ability's weather lasts (abilities.lua asks); nil = for good
  hub.lasts = function(b) return active(b) and 5 or nil end
  -- burn and the binding moves at the turn's end
  wrap(Battle, "notify", function(original)
    return function(b, mon, id, ...)
      local at = hub.burning
      if at and at.mon == mon and id == 261 then
        hub.burning = nil
        mon.hp = max(0, at.hp - max(1, floor(mon.maxHp / 16)))
      end
      return original(b, mon, id, ...)
    end
  end)
  wrap(Rules, "ability", function(original)
    return function(b, mon, ...)
      local at = hub.burning
      if at and at.mon == mon then at.hp = mon.hp end -- (asked last right before the burn takes its part)
      return original(b, mon, ...)
    end
  end)
  wrap(Rules, "residual", function(original)
    return function(b, mon)
      if not active(b) or mon.hp <= 0 then return original(b, mon) end
      local s = b.stages[mon]
      local by = s.boundBy
      if by and by.hp > 0 and hub.on.K.out(b, by) and Rules.ability(b, mon) ~= 98 then
        -- the engine takes the other sixteenth
        mon.hp = max(0, mon.hp - max(1, floor(mon.maxHp / 8) - floor(mon.maxHp / 16)))
        if mon.hp == 0 then return end
      end
      hub.burning = mon.status == 4 and { mon = mon, hp = mon.hp } or nil
      local r = original(b, mon)
      hub.burning = nil
      return r
    end
  end)
end

-- a Ghost type runs from any wild Pokemon
local function flee(hub, DSHooks)
  wrap(DSHooks, "run", function(original)
    return function(b, own, other, attempts, roll)
      if hub.on and hub.active(b) and hub.runs(b) then return true end
      return original(b, own, other, attempts, roll)
    end
  end)
end

-- on: enabled(), powder (set of move numbers), refuse (move_effects.lua's) / K (Black's questions, battle_rules.lua).
-- Each returns the function that ends it.
local function start(home, on, build)
  local hub = home.__ndxModern
  if not hub then
    hub = {}
    home.__ndxModern = hub
    build(hub)
  end
  hub.on, hub.burning, hub.critical = on, nil, nil
  return function() if hub.on == on then hub.on, hub.burning, hub.critical = nil, nil, nil end end
end
function Modern.heartgold(E, on)
  return start(E.Rules, on, function(hub) heartgold(hub, E); flee(hub, E.DSHooks) end)
end
function Modern.black(require, on)
  return start(require("src.core.game5.battle.Rules"), on, function(hub)
    black(hub, require)
    flee(hub, require("src.mods.DSHooks"))
  end)
end

return Modern
