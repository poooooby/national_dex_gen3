-- The Black / White battle with the newer moves in it: calls move_effects.lua's entries where the engine
-- asks for a move, and has terrains, shields, changed types and the like count for every other move too.
--
-- The wraps are on modules that outlive a session, so they are put in once and ask `hub.on`, set only
-- while a session with this mod is open. With nothing of ours in play each one answers as the engine.
-- A line on the screen suspends the battle, so nothing that has to be put back is held across one, but
-- for `hub.act`, the move being used; a new battle starts without it.
local BattleRules = {}
local floor, max, min = math.floor, math.max, math.min

local GROUND, FIRE, NORMAL, ELECTRIC, DRAGON, FLYING, GHOST = 4, 9, 0, 12, 15, 2, 7
local LEVITATE, STURDY_CRIT, SHELL_ARMOR, MAGIC_GUARD, MOLD_BREAKER, ADAPTABILITY = 26, 4, 75, 98, 104, 91
local SHIELD_DUST = 19
local INTIMIDATE, KLUTZ, OVERCOAT, BREAKERS = 22, 103, 142, { [104] = true, [163] = true, [164] = true }
local AIR_BALLOON, IRON_BALL, KLUTZ = 541, 278, 103
local QUAKES = { [89] = true, [222] = true, [523] = true }
-- the effects that do a set amount of damage
local FIXED = { [26] = true, [40] = true, [41] = true, [87] = true, [88] = true, [89] = true, [130] = true, [144] = true,
  [189] = true, [227] = true }
local SPIN, HAIL, FROZEN = 129, 164, 3
-- status moves the engine only announces: Focus Energy, Odor Sleuth, Water Sport
local SAYS = { [116] = true, [316] = true, [346] = true }
local ABILITY_NAMES, TYPE_NAMES = 182, 199

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("the engine has no " .. name, 0) end
  module[name] = build(original)
  return module[name]
end

-- What move_effects.lua and the wraps ask. opts: require, slotOf(id) -> species number, fairy (the type's
-- number), STAT / STATS (moves.lua's).
function BattleRules.questions(opts)
  local require = opts.require
  local Rules = require("src.core.game5.battle.Rules")
  local K = { Rules = Rules, dice = require("src.core.game5.battle.Random").dice, slotOf = opts.slotOf, fairy = opts.fairy,
    STAT = opts.STAT, STATS = opts.STATS }
  local BEFORE = { "The wild ", "The foe's " }
  function K.called(b, mon)
    return ((mon == b.hero or b.used[mon]) and "" or BEFORE[b.trainer and 2 or 1]) .. b:label(mon)
  end
  -- ("The foe's Lapras", but "... for the foe's Lapras")
  function K.tell(b, text)
    text = text:gsub("([^%.!%?]) The (foe's )", "%1 the %2"):gsub("([^%.!%?]) The (wild )", "%1 the %2")
    b:say((text:gsub("'", "’")))
  end
  function K.allied(b, one, other) return Rules.side(b, one) == Rules.side(b, other) end
  function K.against(b, mon) return Rules.side(b, mon) == b.sides[1] and b.sides[2] or b.sides[1] end
  function K.everyone(b)
    local out = {}
    for _, list in ipairs((b.format or 0) ~= 0 and { b.allies, b.enemies } or { { b.hero, b.foe } }) do
      for _, mon in ipairs(list) do if mon.hp > 0 and b.stages[mon] then out[#out + 1] = mon end end
    end
    return out
  end
  function K.out(b, mon)
    for _, other in ipairs(K.everyone(b)) do if other == mon then return true end end
    return false
  end
  function K.team(b, mon)
    local out = {}
    for _, other in ipairs(K.everyone(b)) do if K.allied(b, mon, other) then out[#out + 1] = other end end
    return out
  end
  function K.party(b, mon)
    if Rules.side(b, mon) ~= b.sides[1] then return b.foes end
    for _, other in ipairs(b.allyTrainer and b.allyTrainer.party or {}) do if other == mon then return b.allyTrainer.party end end
    return b.p.party
  end
  -- somebody to take its place
  function K.reserve(b, mon)
    for _, other in ipairs(K.party(b, mon)) do
      if other.hp > 0 and not other.egg and not K.out(b, other) then return other end
    end
  end
  function K.types(b, mon)
    local s = b.stages[mon]
    local own = s and s.ndxTypes
    if not own then
      local species = b.data:personal(mon.id, mon.form)
      own = { species.kind, species.secondary or species.kind }
    end
    -- Roost: on the ground until the turn is over
    if s and s.ndxRoost == b.turn and (own[1] == FLYING or own[2] == FLYING) and not K.tera(b, mon) then
      local first, second = own[1] ~= FLYING and own[1] or own[2], own[2] ~= FLYING and own[2] or own[1]
      if first == FLYING then first, second = 0, 0 end
      return { first, second }
    end
    return own
  end
  function K.is(b, mon, kind)
    local own, s = K.types(b, mon), b.stages[mon]
    return own[1] == kind or own[2] == kind or s ~= nil and s.ndxType3 == kind
  end
  -- the change of one that has Terastallized (power_ups.lua's), or nil
  function K.tera(b, mon) return b.ndxPower and K.teraOf and K.teraOf(b, mon) or nil end
  function K.become(b, mon, first, second)
    if K.tera(b, mon) then return end
    b.stages[mon].ndxTypes, b.stages[mon].ndxType3 = { first, second }, nil
  end
  function K.typeName(b, kind) return b.data.text:get(TYPE_NAMES, kind) end
  function K.abilityName(b, ability) return b.data.text:get(ABILITY_NAMES, ability) end
  function K.terrain(b) local now = b.ndxField and b.ndxField.terrain return now and now.kind end
  function K.weighed(b, mon) return mon.item == IRON_BALL and Rules.ability(b, mon) ~= KLUTZ and not (K.barren and K.barren(b, mon)) end
  function K.grounded(b, mon)
    local s = b.stages[mon]
    if s.ndxGrounded or s.rooted or K.weighed(b, mon) or b.ndxField and b.ndxField.gravity then return true end
    return not (K.is(b, mon, FLYING) or Rules.ability(b, mon) == LEVITATE or K.floats and K.floats(b, mon) or mon.item == AIR_BALLOON or s.magnet)
  end
  -- the move it still has to use this turn
  function K.waits(b, mon)
    local action = b.ndxActions and b.ndxActions[mon]
    if not action or action.switch or action.item or action.used or action.ball or action.run or action.shift
      or b.stages[mon].acted or mon.hp <= 0 then return nil end
    return b:move(action.slot and action.slot.id or 165)
  end
  -- the newer held items (held.lua's Held.new), when there are any
  function K.holds(b, mon, kind) return K.held and K.held.has(b, mon, kind) end
  function K.partner(b, mon)
    for _, other in ipairs(K.team(b, mon)) do if other ~= mon then return other end end
  end
  function K.foes(b, mon)
    local out = {}
    for _, other in ipairs(K.everyone(b)) do if not K.allied(b, mon, other) then out[#out + 1] = other end end
    return out
  end
  -- the ability it has right now, as the rules of the newer ones name it (abilities.lua), and the hub of all this
  function K.hub() return Rules.__ndxMoves end
  function K.key(b, mon, attacker)
    local hub = Rules.__ndxMoves
    return hub and hub.on and hub.on.abilities and hub.keyOf(b, mon, attacker) or nil
  end
  function K.itemName(b, id) return b.data.text:get(54, id) end
  -- the weather as mon feels it
  function K.weather(b, mon)
    local now = b.weather
    return not ((now == "rain" or now == "sun") and K.holds(b, mon, "utilityUmbrella")) and now or nil
  end
  -- eats the Berry it holds, whatever it is for
  function K.eat(b, mon)
    local id, s = mon.item or 0, b.stages[mon]
    if mon.hp <= 0 or (id < 149 or id > 212) and not (K.held and K.held.berry(id)) then return false end
    local effect, amount = Rules.held(b, mon)
    mon.item, b.ndxAte[mon], b.ndxAteLast[mon] = nil, (b.ndxAte[mon] or 0) + 1, id
    if K.feed then
      K.tell(b, K.called(b, mon) .. " ate its " .. b.data.text:get(54, id) .. "!")
      K.feed(b, mon, id)
      return true
    end
    K.tell(b, K.called(b, mon) .. " ate its " .. b.data.text:get(54, id) .. "!")
    if effect == 1 or effect == 13 then Rules.heal(b, mon, effect == 1 and amount or mon.maxHp * amount / 100) end
    if mon.status and (effect == 12 or effect == 4 + min(5, mon.status)) then Rules.cure(b, mon) end
    if effect == 11 or effect == 12 then s.confused = nil end
    return true
  end
  return K
end

local function install(hub, require, build)
  if build then build(hub, require, wrap) end
  local Rules, Gear = require("src.core.game5.battle.Rules"), require("src.core.game5.battle.Gear")
  local Data, Events = require("src.core.game5.battle.Data"), require("src.core.game5.BattleEvents")
  local Formation, DSHooks = require("src.core.game5.battle.Formation"), require("src.mods.DSHooks")
  local dice = require("src.core.game5.battle.Random").dice

  -- the state of a battle of ours: nil without a session, or in a battle begun without one
  local function live(b) return hub.on and b and b.ndxField end
  local function entryOf(move) return hub.on and hub.on.entries[move.id] end
  local function K() return hub.on.K end

  -- ------- a Pokemon whose types have changed: the engine reads them off its species
  wrap(Data, "personal", function(original)
    return function(self, id, form)
      local row, focus = original(self, id, form), hub.focus
      if focus and focus.data == self and focus.id == id and focus.form == (form or 0) then
        return setmetatable({ kind = focus[1], secondary = focus[2] }, { __index = row })
      end
      return row
    end
  end)
  -- fn(...) with `types` for those of mon; for calls that say nothing
  local function as(b, mon, types, fn, ...)
    if not types then return fn(...) end
    local before = hub.focus
    hub.focus = { types[1], types[2], data = b.data, id = mon.id, form = mon.form or 0 }
    local ok, result = pcall(fn, ...)
    hub.focus = before
    if not ok then error(result, 0) end
    return result
  end
  -- a longer one, which may put lines on the screen: the types are its own for as long as it runs
  local function during(b, mon, fn, ...)
    local s = b.stages[mon]
    if not (s and s.ndxTypes) then return fn(...) end
    local before = hub.focus
    hub.focus = { s.ndxTypes[1], s.ndxTypes[2], data = b.data, id = mon.id, form = mon.form or 0 }
    local result = fn(...)
    hub.focus = before
    return result
  end
  wrap(Data, "stat", function(original)
    return function(self, mon, index)
      local b = index == 4 and hub.on and hub.battle
      local s = b and b.data == self and b.script and b.stages and b.stages[mon]
      return s and s.ndxSpeed or original(self, mon, index)
    end
  end)
  local ability = wrap(Gear, "ability", function(original)
    -- the one it has by now, whoever asks
    function hub.ability(b, mon)
      local s, held, first = b.stages[mon], hub.on.held, original(b, mon)
      local own = s and s.ndxAbility or first
      if own ~= first and held and first ~= KLUTZ then
        local row = held.row(mon)
        if row and row.kind == "abilityShield" then own = first end
      end
      return own
    end
    return function(b, mon)
      if live(b) then
        if hub.breaking == mon and mon and hub.tame ~= mon then return MOLD_BREAKER end
        local own = hub.ability(b, mon)
        if hub.tame == mon and BREAKERS[own] then return 0 end
        if hub.first == mon then
          hub.first = nil
          return own == MAGIC_GUARD and own or OVERCOAT
        end
        if hub.bare == mon and own == LEVITATE or hub.plain == mon then return 0 end
        return own
      end
      return original(b, mon)
    end
  end)
  Rules.ability = ability

  -- ------- the use of a move
  local function use(b, source, target, move)
    local a = hub.act
    if a and a.b == b and a.source == source and a.move.id == move.id then
      a.target = target
      return a
    end
    return { b = b, source = source, target = target, move = move }
  end
  -- a shield that let a status move by is up again
  local function release()
    if hub.lifted then hub.lifted.protect, hub.lifted = true, nil end
  end
  local function finish(b)
    release()
    local a, blocked = hub.act, hub.blocked
    hub.act, hub.blocked, hub.breaking = nil, nil, nil
    if blocked and blocked.b == b then
      hub.on.effects.punish(b, blocked.source, blocked.target, blocked.shield)
    end
    if not a or a.b ~= b then return hub.on.held and hub.on.held.over(b) end
    local s = b.stages[a.source]
    if not a.landed and not a.guarded and not SAYS[a.move.id] and s and not blocked then s.ndxFailed = b.turn end
    if a.entry and a.entry.done and not (blocked and not a.landed) and s then a.entry.done(a) end
    if hub.finished and s then hub.finished(a) end
    if hub.on.held then hub.on.held.over(b, a) end
  end
  local function touches(b, source, move)
    return hub.on.contact[move.id] and not (hub.on.held and not hub.on.held.touches(b, source, move))
      and not (hub.on.abilities and hub.keyOf(b, source) == "LONG_REACH")
  end
  hub.touches = touches
  local function shieldOf(b, mon)
    local s = b.stages[mon]
    return s and s.protect and s.ndxShield and s.ndxShield.turn == b.turn and s.ndxShield.kind or nil
  end
  -- what Protect and the shields do about it, before the engine asks
  local function meet(b, source, target, move, entry)
    local s = b.stages[target]
    if move.target == 7 or source == target or not s or not s.protect then return end
    local shield = shieldOf(b, target)
    -- a Z-Move: the shield stands again afterwards
    if entry and entry.pierces then
      hub.lifted, s.protect = s, nil
      if hub.act then hub.act.shielded = target end
    elseif entry and entry.lifts or hub.on.abilities and touches(b, source, move) and hub.pierces(b, source, move) then
      s.protect, s.ndxShield = nil, nil
    elseif shield and shield.attacks and move.category == 0 then hub.lifted, s.protect = s, nil
    elseif shield and touches(b, source, move) then
      hub.blocked = { b = b, source = source, target = target, shield = shield }
    end
    if s.protect and hub.act then hub.act.guarded = true end
  end
  -- What keeps this one off its target: the words, or nothing.
  local function barred(b, source, target, move)
    local modern = Rules.__ndxModern and Rules.__ndxModern.barred(b, target, move)
    if modern then return modern end
    if source == target or move.target == 7 then return end
    if K().allied(b, source, target) then return hub.on.held and hub.on.held.barred(b, target, move) end
    if (hub.on.abilities and hub.priority(b, source, move) or move.priority or 0) > 0 and K().terrain(b) == "PSYCHIC" and K().grounded(b, target) then
      return K().called(b, target) .. " surrounds itself with psychic terrain!"
    end
    if move.category == 0 and Rules.side(b, target).ndxCrafty == b.turn then
      return K().called(b, target) .. " was protected by its team!"
    end
    return hub.on.held and hub.on.held.barred(b, target, move)
  end
  local function announce(b, source, move)
    local who = Rules.side(b, source) == b.sides[1] and 0 or b.trainer and 2 or 1
    b:say(b:msg(13, 3 * move.id + who, b:label(source)))
  end
  hub.announce = announce
  local function refuse(b, source, move, words)
    announce(b, source, move)
    if words then K().tell(b, words) else b:say(b:msg(15, 71)) end
  end

  wrap(Rules, "prepare", function(original)
    return function(b, source, target, slot, extra, called)
      if not live(b) then return original(b, source, target, slot, extra, called) end
      release()
      local s = b.stages[source]
      if extra then
        local move = original(b, source, target, slot, extra, called)
        if not move or hub.act and hub.act.entry and hub.act.entry.once then return nil end
        if hub.act then hub.act.target = target end
        local words = move.category == 0 and barred(b, source, target, move)
        if words then K().tell(b, words) return nil end
        meet(b, source, target, move, entryOf(move))
        return move
      end
      finish(b)
      if hub.gone and hub.gone(b, source) then
        s.acted = true
        return nil
      end
      s.ndxUses = (s.ndxUses or 0) + 1
      local charging, resting = s.charge, s.recharge
      local first = slot and not called and not charging and not resting and b:move(slot.id)
      local entry = first and entryOf(first)
      -- one that needs no turn to charge: as if it had
      local quick = entry and entry.instant and entry.instant({ b = b, source = source, target = target, move = first })
        and Rules.canUse(b, source, slot)
      if quick then s.charge = { move = first, slot = slot } end
      if hub.starts and not called then hub.starts(b, source, slot, first) end
      local move = original(b, source, target, slot, extra, called)
      if hub.began and not called then hub.began(b, source, slot, move) end
      if not move then
        if s.charge and not charging then
          if entry and entry.charging and s.charge.move == first then
            entry.charging({ b = b, source = source, target = target, move = first })
          end
        elseif not s.charge and not resting then s.ndxFailed = b.turn end
        return nil
      end
      entry = entryOf(move)
      if quick then
        slot.pp = max(0, slot.pp - 1)
        if entry.charging then entry.charging({ b = b, source = source, target = target, move = move }) end
      end
      s.ndxAim = target
      -- its own copy: what this use makes of it stays here
      local kind = (s.ndxElectrified == b.turn or move.kind == NORMAL and b.ndxField.deluge == b.turn) and ELECTRIC or nil
      if entry or kind or hub.ready then move = setmetatable({ kind = kind }, { __index = move }) end
      local a = { b = b, source = source, target = target, move = move, entry = entry, slot = slot, called = called ~= nil }
      s.action, hub.act = move, a
      local function stop(quiet)
        s.action, hub.act, hub.breaking, s.ndxFailed = nil, nil, nil, not quiet and b.turn or s.ndxFailed
      end
      if entry and entry.before then
        local result = entry.before(a)
        if result == true then announce(b, source, move) stop(true) return nil end
        if type(result) == "function" then announce(b, source, move) result() stop(true) return nil end
        if result ~= nil then refuse(b, source, move, result) stop() return nil end
      end
      if move.kind == FIRE and s.ndxPowder == b.turn then
        refuse(b, source, move, "When the flame touched the powder on the Pokémon, it exploded!")
        if Rules.ability(b, source) ~= MAGIC_GUARD then source.hp = max(0, source.hp - max(1, floor(source.maxHp / 4))) end
        stop()
        return nil
      end
      local words = barred(b, source, target, move)
      if words then
        refuse(b, source, move, words)
        -- others may still be reached
        if move.category ~= 0 then stop() end
        return nil
      end
      if hub.snatched and move.category == 0 and hub.snatched(a) then
        stop(true)
        return nil
      end
      if hub.ready then hub.ready(a) end
      if entry and entry.breaks then hub.breaking = source end
      meet(b, source, target, move, entry)
      return move
    end
  end)
  -- after every attack
  wrap(Events, "faints", function(original)
    return function(b, ...)
      if live(b) then finish(b) end
      return original(b, ...)
    end
  end)
  wrap(Events, "turnStarted", function(original)
    return function(b, queue, ...)
      if live(b) then
        b.ndxActions, b.ndxQueue, b.ndxBegan = {}, queue, b.turn
        for _, action in ipairs(queue) do if action.source then b.ndxActions[action.source] = action end end
      end
      return original(b, queue, ...)
    end
  end)
  wrap(Rules, "accurate", function(original)
    return function(b, source, target, move)
      if not live(b) then return original(b, source, target, move) end
      release()
      local entry, s = entryOf(move), b.stages[target]
      local a = use(b, source, target, move)
      local open = source ~= target and (s.ndxOpen or -1) >= b.turn and not s.hidden
      local hits = open or original(b, source, target, move)
      if hits and entry and entry.reaches then entry.reaches(a) end
      if not hits and not s.hidden and source ~= target then a.missed = true end
      return hits
    end
  end)
  wrap(Rules, "hits", function(original)
    return function(b, source, move)
      local entry = live(b) and entryOf(move)
      if entry and entry.hits then
        -- sure: no matter of luck. Nothing: as its record says.
        local n, sure = entry.hits(use(b, source, nil, move))
        if n then return not sure and K().holds(b, source, "loadedDice") and max(n, 3 + dice(7)) or n end
      end
      return original(b, source, move)
    end
  end)

  -- ------- types
  wrap(Rules, "multiplier", function(original)
    return function(b, move, target, source)
      local s = live(b) and b.stages[target]
      if not s then return original(b, move, target, source) end
      -- the Stellar type is as good against every type, and better against whoever has Terastallized
      if move.ndxStellar then return K().tera(b, target) and 2 or 1 end
      local entry, types = entryOf(move), s.ndxTypes or s.ndxRoost == b.turn and K().types(b, target) or nil
      local function factor(kind)
        return as(b, target, types, original, b, kind == move.kind and move or setmetatable({ kind = kind }, { __index = move }),
          target, source)
      end
      local times
      local held = move.kind == GROUND and (s.ndxGrounded or s.rooted or b.ndxField.gravity or entry and entry.fells)
      if move.kind == GROUND and not held and K().weighed(b, target) and K().is(b, target, FLYING) then
        times = 1 -- an Iron Ball alone: a Flying type is hit as any other, whatever its second type
      elseif held or move.kind == GROUND and K().weighed(b, target) then
        -- nothing holds it off the ground
        local own = K().types(b, target)
        local first, second = own[1] ~= FLYING and own[1] or own[2], own[2] ~= FLYING and own[2] or own[1]
        if first == FLYING then times = 1
        else
          local item, magnet = target.item, s.magnet
          hub.bare, target.item, s.magnet = target, item ~= AIR_BALLOON and item or nil, nil
          local ok, result = pcall(as, b, target, { first, second }, original, b, move, target, source)
          hub.bare, target.item, s.magnet = nil, item, magnet
          if not ok then error(result, 0) end
          times = result
        end
      else times = factor(move.kind) end
      if times == 0 then return 0 end
      if s.ndxType3 then
        hub.plain = target
        local ok, result = pcall(as, b, target, { s.ndxType3, s.ndxType3 }, original, b, move, target, source)
        hub.plain = nil
        if not ok then error(result, 0) end
        times = times * result
      end
      if entry and entry.typed then times = times * entry.typed(factor, function(kind) return K().is(b, target, kind) end, b, source) end
      if s.ndxTar and move.kind == FIRE then times = times * 2 end
      if entry and entry.part then return times == 0 and 0 or 1 end
      return times
    end
  end)

  -- ------- damage
  wrap(Rules, "power", function(original)
    return function(b, source, target, move, factor)
      if not live(b) then return original(b, source, target, move, factor) end
      hub.struck = target
      local entry, s, t = entryOf(move), b.stages[source], b.stages[target]
      local a = use(b, source, target, move)
      a.factor = factor
      local times, power = 1, nil
      if entry and entry.power then
        -- the engine knows a gem's move by its table, so the power is put in this one
        local own = rawget(move, "power")
        move.power = entry.power(a, move.power)
        power = original(b, source, target, move, factor)
        move.power = own
      else power = original(b, source, target, move, factor) end
      local under, below = K().grounded(b, source) and K().terrain(b), K().grounded(b, target) and K().terrain(b)
      local row = under and hub.on.effects.TERRAINS[under]
      if row and row.boosts and row.kind == move.kind then times = times * 1.3 end
      if below == "MISTY" and move.kind == DRAGON or below == "GRASSY" and QUAKES[move.id] then times = times / 2 end
      if (t.ndxOpen or -1) >= b.turn then times = times * 2 end
      if a.shielded == target then times = times / 4 end
      local tera = K().tera(b, source)
      if tera and move.id ~= 165 then
        local species, bonus = b.data:personal(source.id, source.form), Rules.ability(b, source) == ADAPTABILITY and 2 or 1.5
        local had = species.kind == move.kind or species.secondary == move.kind
        times = times * K().teraBonus(b, source, tera, move) / (had and bonus or 1)
      elseif (s.ndxTypes or s.ndxType3) and move.id ~= 165 then
        -- the engine gives its species' own types the bonus
        local species, bonus = b.data:personal(source.id, source.form), Rules.ability(b, source) == ADAPTABILITY and 2 or 1.5
        local had, has = species.kind == move.kind or species.secondary == move.kind, K().is(b, source, move.kind)
        if has and not had then times = times * bonus elseif had and not has then times = times / bonus end
      end
      if entry and entry.stats then
        local stats, special = entry.stats(a), move.category == 2
        if stats.offense then times = times * stats.offense / Rules.stat(b, source, special and 5 or 2) end
        if stats.defense then times = times * Rules.stat(b, target, special and 6 or 3) / stats.defense end
      end
      return times == 1 and power or max(1, power * times)
    end
  end)
  wrap(DSHooks, "crit", function(original)
    return function(b, attacker, move, high, roll)
      if live(b) and b.stages[attacker] then
        local entry, sure = entryOf(move), b.stages[attacker].ndxFocus == b.turn
        if entry and entry.part then return false end
        local struck, more = hub.struck, hub.sharp and hub.sharp(b, attacker) or 0
        if struck and Rules.side(b, struck).ndxLucky then roll = function() return false end
        elseif sure or more > 0 or entry and (entry.crits or entry.high) then
          roll = function()
            local own = struck and Rules.ability(b, struck)
            if own == STURDY_CRIT or own == SHELL_ARMOR or b.kind == "tutorial" then return false end
            if sure or entry and entry.crits then return true end
            local steps = (high and 2 or 0) + (entry and entry.high and 1 or 0) + more
            return dice(steps > 3 and 2 or ({ 8, 4, 3 })[steps]) == 1
          end
        end
      end
      return original(b, attacker, move, high, roll)
    end
  end)
  wrap(Rules, "baseDamage", function(original)
    return function(b, source, target, move, amount)
      if not live(b) then return original(b, source, target, move, amount) end
      local side = Rules.side(b, target)
      if move.effect == 186 and side.ndxVeil then
        side.ndxVeil = nil
        local a = hub.act
        if a then a.tore = true end
      end
      local screened = move.category == 1 and side.reflect or move.category == 2 and side.light
      amount = original(b, source, target, move, amount)
      if side.ndxVeil and not screened and not FIXED[move.effect] then
        amount = max(1, floor(amount * ((b.format or 0) ~= 0 and 2 / 3 or 0.5)))
      end
      local entry = entryOf(move)
      if entry and entry.damage then amount = entry.damage(use(b, source, target, move), amount) end
      if entry and entry.part then
        amount = max(1, floor(target.hp * entry.part / (use(b, source, target, move).shielded == target and 4 or 1)))
      end
      return amount
    end
  end)
  -- the added effects of a move don't reach it
  local function cloaked(b, mon) return K().holds(b, mon, "covertCloak") or Rules.ability(b, mon) == SHIELD_DUST end
  hub.cloaked = cloaked
  wrap(Rules, "afterHit", function(original)
    return function(b, source, target, move, damage)
      if not live(b) then return original(b, source, target, move, damage) end
      local entry, t = entryOf(move), b.stages[target]
      local a, blocked = use(b, source, target, move), t.subHit
      a.landed = true
      if damage > 0 and not blocked and source ~= target then
        b.ndxHits[target] = (b.ndxHits[target] or 0) + 1
        if touches(b, source, move) then t.ndxTouch = source end
      end
      original(b, source, target, move, damage)
      if a.shielded == target then
        a.shielded = nil
        K().tell(b, K().called(b, target) .. " couldn't fully protect itself and got hurt!")
      end
      if a.tore then
        a.tore = nil
        K().tell(b, "Aurora Veil wore off!")
      end
      if move.effect == SPIN and Rules.side(b, source).ndxWeb then
        Rules.side(b, source).ndxWeb = nil
        K().tell(b, "The sticky web disappeared!")
      end
      local cloak = source ~= target and cloaked(b, target)
      if entry and entry.after and not a.sheer and not blocked and target.hp > 0 and not cloak then entry.after(a) end
      if entry and entry.thaws and target.status == FROZEN and damage > 0 and not blocked then
        Rules.cure(b, target)
        b:notify(target, 294)
      end
      -- the engine looks for this before a flinch
      if cloak and not t.subHit and (move.flinch or 0) > 0 then t.subHit = 0 end
    end
  end)

  -- ------- status moves, and what a terrain keeps off
  local function shrouded(b, mon, ailment)
    local kind = K().terrain(b)
    return (kind == "MISTY" and ailment >= 1 and ailment <= 6 or kind == "ELECTRIC" and ailment == 2) and K().grounded(b, mon)
  end
  local function mist(b, mon)
    K().tell(b, K().called(b, mon) .. " surrounds itself with " .. (K().terrain(b) == "MISTY" and "a protective mist!" or "electrified terrain!"))
  end
  wrap(Rules, "effects", function(original)
    return function(b, source, target, move)
      if not live(b) then return original(b, source, target, move) end
      release()
      local entry, status = entryOf(move), move.category == 0
      if status and entry and entry.status then
        local a = use(b, source, target, move)
        a.landed = true
        local done = entry.status(a) ~= false
        if not done then b.stages[source].ndxFailed = b.turn end
        return done
      end
      if not status and source ~= target and move.class ~= 7 and cloaked(b, target) then return false end
      if status and move.effect == 37 and shrouded(b, source, 2) then mist(b, source) return true end
      if (move.ailment or 0) > 0 and shrouded(b, target, move.ailment) then
        if status then mist(b, target) return true end
        move = setmetatable({ ailment = 0 }, { __index = move })
      end
      -- (to the engine it hails already while it snows)
      local snow = status and b.ndxField.snow
      if snow and move.effect == HAIL then b.weather, b.ndxField.snow = nil, nil end
      local done = during(b, target, original, b, source, target, move)
      if snow and b.weather ~= "hail" then b.ndxField.snow = nil end
      if status and not done then b.stages[source].ndxFailed = b.turn end
      if status and done then use(b, source, target, move).landed = true end
      return done
    end
  end)
  wrap(Rules, "afflict", function(original)
    return function(b, mon, kind, move, source)
      if live(b) and shrouded(b, mon, kind) then return false end
      if live(b) and (b.stages[mon].substitute and source ~= mon or Rules.side(b, mon).safeguard) then return false end
      if live(b) then return during(b, mon, original, b, mon, kind, move, source) end
      return original(b, mon, kind, move, source)
    end
  end)

  -- ------- what can be chosen, and by whom it is drawn
  wrap(Rules, "canUse", function(original)
    return function(b, mon, slot)
      if not original(b, mon, slot) then return false end
      local s = live(b) and b.stages[mon]
      if not s then return true end
      if (s.ndxMute or -1) >= b.turn and hub.on.sound[slot.id] then return false end
      local entry = hub.on.entries[slot.id]
      return not (entry and entry.rests and s.last and s.last.id == slot.id)
    end
  end)
  wrap(Rules, "trapped", function(original)
    return function(b, mon)
      return original(b, mon) or live(b) and (b.ndxField.lock or -1) >= b.turn and not K().is(b, mon, GHOST)
    end
  end)
  wrap(Formation, "targets", function(original)
    return function(b, source, move)
      -- (an attack that reaches both foes for some. The row is the game's, put right each time: whoever asks for the
      -- targets reads its `target` next)
      local entry = move and hub.on and hub.on.entries[move.id]
      if entry and entry.wide then move.target = live(b) and entry.wide(b, source) and 5 or 0 end
      local out = original(b, source, move)
      if not live(b) or #out < 2 or move.target ~= 0 and move.target ~= 3 and move.target ~= 9 then return out end
      for _, mon in ipairs(out) do
        local s = b.stages[mon]
        if s and s.ndxCenter == b.turn and not K().allied(b, source, mon) then return { mon } end
      end
      return out
    end
  end)
  wrap(Rules, "berry", function(original)
    return function(b, mon)
      local had = live(b) and mon.item
      original(b, mon)
      if had and not mon.item and had >= 149 and had <= 212 then
        b.ndxAte[mon], b.ndxAteLast[mon], b.ndxUsed[mon] = (b.ndxAte[mon] or 0) + 1, had, { id = had, turn = b.turn }
      end
    end
  end)

  -- ------- an Eject Pack answers what happens as somebody comes out at once: whoever holds it makes way
  -- for another before the next command. (What a move does to it is held.lua's.)
  local function lowers(b, by, mon, stat)
    local s = b.stages[mon]
    local fell = s.ndxFell
    s.ndxFell = nil
    Rules.change(b, by, mon, stat, -1)
    s.ndxCowed, s.ndxFell = s.ndxCowed or s.ndxFell, fell
  end
  local function relieve(b, mon)
    local Formation = require("src.core.game5.battle.Formation")
    if (b.format or 0) ~= 0 then
      local side = K().allied(b, mon, b.allies[1]) and b.allies or b.enemies
      local team, theirs = K().party(b, mon), side == b.enemies or b.allyTrainer and b.lanes[mon] == 2
      local lane, other = b.lanes[mon], nil
      if theirs then other = team[Formation.bench(team, side) or 0] else other = Formation.replacement(b, nil, true) end
      if other and lane then Formation.send(b, side, lane, other) end
    elseif mon == b.foe then
      for i, other in ipairs(b.foes) do
        if other ~= mon and other.hp > 0 then return b:replaceFoe(i) end
      end
    else
      local party, first, other = b.p.party, nil, nil
      for i, one in ipairs(party) do if one ~= mon and one.hp > 0 and not one.egg then first = i break end end
      repeat
        b.mustPick = true
        local index = b:choose("party", #party, first)
        b.mustPick = nil
        local one = party[index or 0]
        if one and one.hp == 0 then b:say(b:msg(18, 87, b:label(one)))
        elseif one and one.egg then b:say(b:msg(18, 89))
        elseif one and one ~= mon then other = one end
      until other
      local Events, Status = require("src.core.game5.BattleEvents"), require("src.mods.DSStatus")
      local previous = Events.leaving(b, mon)
      b.hero, b.stages[other] = other, {}
      Status.returned(other)
      Events.switched(b, other, previous)
      if b.foe.hp > 0 then b.used[other] = true end
      b:say(b:msg(15, 11, b:label(other)), { kind = "enter", target = other })
      Rules.enter(b, other)
    end
  end
  local function packs(b)
    for _, mon in ipairs(K().everyone(b)) do
      local s = b.stages[mon]
      local cowed = s and s.ndxCowed
      if cowed then s.ndxCowed = nil end
      if cowed and hub.on.held and mon.hp > 0 and hub.on.held.has(b, mon, "ejectPack") and K().reserve(b, mon) then
        local held = hub.on.held
        K().tell(b, K().called(b, mon) .. " is switched out by the " .. held.name(b, held.spend(b, mon)) .. "!")
        relieve(b, mon)
      end
    end
  end

  -- ------- Intimidate, which the engine doesn't have (the Adrenaline Orb answers it). Whoever comes out
  -- waits until everybody on the other side stands there too: at the start one side is first.
  local function intimidate(b, mon)
    local foes = {}
    for _, other in ipairs(K().everyone(b)) do
      if not K().allied(b, mon, other) then
        if not (b.stages[other] and b.stages[other].ndxHere) then return end
        foes[#foes + 1] = other
      end
    end
    if #foes == 0 then return end
    b.stages[mon].ndxStares = nil
    if Rules.ability(b, mon) ~= INTIMIDATE then return end
    K().tell(b, K().called(b, mon) .. "'s " .. K().abilityName(b, INTIMIDATE) .. "!")
    local attack = K().STAT.attack
    for _, foe in ipairs(foes) do
      local s, key = b.stages[foe], hub.on.abilities and hub.keyOf(b, foe)
      if key == "GUARD_DOG" and not s.substitute then
        if Rules.room(b, foe, attack, 1) then Rules.change(b, foe, foe, attack, 1) end
      elseif not s.substitute and Rules.room(b, foe, attack, -1) then
        lowers(b, mon, foe, attack)
        if key == "RATTLED" and Rules.room(b, foe, K().STAT.speed, 1) then Rules.change(b, foe, foe, K().STAT.speed, 1) end
        if K().holds(b, foe, "adrenalineOrb") then hub.on.held.raise(b, foe, { speed = 1 }) end
      end
    end
  end
  local function stares(b)
    local waiting = {}
    for _, mon in ipairs(K().everyone(b)) do
      if b.stages[mon] and b.stages[mon].ndxStares then waiting[#waiting + 1] = mon end
    end
    local speed = {}
    for i, mon in ipairs(waiting) do speed[mon] = Rules.stat(b, mon, 4) - i / 10 end
    table.sort(waiting, function(one, other) return speed[one] > speed[other] end)
    for _, mon in ipairs(waiting) do intimidate(b, mon) end
  end

  -- ------- a new battle, coming out, and the end of a turn
  wrap(Rules, "reset", function(original)
    return function(b)
      original(b)
      hub.act, hub.lifted, hub.blocked, hub.breaking, hub.focus, hub.struck = nil, nil, nil, nil, nil, nil
      hub.battle, b.ndxActions, hub.tame, hub.first = b, nil, nil, nil
      b.ndxField = hub.on and {} or nil
      b.ndxHits, b.ndxAte = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
      b.ndxAteLast, b.ndxOnce, b.ndxLater, b.ndxTaken = setmetatable({}, { __mode = "k" }), nil, nil, nil
      b.ndxHad, b.ndxQueue, b.ndxBegan = setmetatable({}, { __mode = "k" }), nil, nil
      b.ndxUsed = setmetatable({}, { __mode = "k" }) -- who used up what, and when
    end
  end)
  wrap(Rules, "enter", function(original)
    return function(b, mon)
      if live(b) then
        local side = Rules.side(b, mon)
        if side.ndxDoll then b.stages[mon].substitute, side.ndxDoll = side.ndxDoll, nil end
      end
      original(b, mon)
      if live(b) and mon.hp > 0 and Rules.side(b, mon).ndxWeb and K().grounded(b, mon)
          and not K().holds(b, mon, "heavyDutyBoots") then
        K().tell(b, K().called(b, mon) .. " was caught in a sticky web!")
        lowers(b, nil, mon, 5)
      end
      if live(b) then
        b.stages[mon].ndxHere, b.stages[mon].ndxStares = true, true
        stares(b)
        if hub.on.held then hub.on.held.look(b) end
        packs(b)
      end
    end
  end)
  wrap(Rules, "residual", function(original)
    return function(b, mon)
      if not live(b) then return original(b, mon) end
      local s = b.stages[mon]
      if s.yawn == 1 and shrouded(b, mon, 2) then s.yawn = nil end
      during(b, mon, original, b, mon)
      local safe = Rules.ability(b, mon) == MAGIC_GUARD
      if mon.hp > 0 and K().terrain(b) == "GRASSY" and K().grounded(b, mon) then Rules.heal(b, mon, mon.maxHp / 16) end
      if mon.hp > 0 and s.ndxSalt and not safe then
        local weak = K().is(b, mon, 10) or K().is(b, mon, 8)
        mon.hp = max(0, mon.hp - max(1, floor(mon.maxHp / (weak and 4 or 8))))
        K().tell(b, K().called(b, mon) .. " is being hurt by Salt Cure!")
      end
      if mon.hp > 0 and s.ndxOcto then
        if s.ndxOcto.hp > 0 and K().out(b, s.ndxOcto) then
          for _, stat in ipairs({ 2, 4 }) do if Rules.room(b, mon, stat, -1) then Rules.change(b, s.ndxOcto, mon, stat, -1) end end
        else s.ndxOcto = nil end
      end
      if mon.hp > 0 and s.ndxSyrup then
        if Rules.room(b, mon, 5, -1) then Rules.change(b, nil, mon, 5, -1) end
        s.ndxSyrup = s.ndxSyrup > 1 and s.ndxSyrup - 1 or nil
      end
    end
  end)
  wrap(Rules, "tick", function(original)
    return function(b)
      if not live(b) then return original(b) end
      finish(b)
      original(b)
      if b.weather ~= "hail" then b.ndxField.snow = nil end
      for _, s in pairs(b.stages) do s.ndxTouch = nil end
      for i, side in ipairs(b.sides) do
        if side.ndxVeil then
          side.ndxVeil = side.ndxVeil > 1 and side.ndxVeil - 1 or nil
          if not side.ndxVeil then K().tell(b, (i == 1 and "Your team's" or "The foe's") .. " Aurora Veil wore off!") end
        end
      end
      local now = b.ndxField.terrain
      if now then
        now.turns = now.turns - 1
        if now.turns <= 0 then hub.on.effects.endTerrain(b) end
      end
    end
  end)
end

-- on: entries[move number], sound / contact (sets of move numbers), effects (move_effects.lua's), K (questions),
-- held (held.lua's Held.new, or nil), abilities (abilities.lua's, or nil). build: Held.build; over: Abilities.build.
-- Returns the function that ends it.
function BattleRules.install(require, on, build, over)
  local Rules = require("src.core.game5.battle.Rules")
  local hub = Rules.__ndxMoves
  if not hub then
    hub = {}
    Rules.__ndxMoves = hub
    install(hub, require, build)
    if over then over(hub, require, wrap) end
  end
  hub.on, hub.battle, hub.act, hub.focus = on, nil, nil, nil
  return function()
    if hub.on ~= on then return end
    if hub.over and on.K and on.K.battle then hub.over(on.K.battle()) end
    hub.on, hub.battle, hub.act, hub.focus, hub.lifted, hub.blocked, hub.breaking, hub.struck = nil, nil, nil, nil, nil, nil, nil, nil
  end
end

return BattleRules
