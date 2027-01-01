-- What the newer held items (data/held_items.lua) do in a HeartGold / SoulSilver battle. The engine
-- asks its own HeldItems about the cartridge's; the wraps here answer for ours next to it, and only
-- while a session with this mod is open (`hub.on`). Everything that tells a line goes through the
-- attack's own say, so the screen has it in order.
--
-- An item counts when Holding.able says so: not under Embargo, Klutz or Magic Room.
-- What is only known once a move is over (Eject Button, Red Card, Eject Pack, Mirror Herb, Throat
-- Spray, Blunder Policy) is added to the attack's lines after Rules.attack.
local Held = {}
local floor, max, min = math.floor, math.max, math.min

local STATS = { "attack", "defense", "speed", "specialAttack", "specialDefense" }
local STAT = { attack = "attack", defense = "defense", speed = "speed", spAtk = "specialAttack", spDef = "specialDefense" }
-- the order in which the best stat is looked for
local FIVE = { "attack", "defense", "specialAttack", "specialDefense", "speed" }
-- moves that take an ability away or change it: Skill Swap, Gastro Acid, Worry Seed, Simple Beam,
-- Entrainment, Doodle
local UNSETTLING = { [285] = true, [380] = true, [388] = true, [493] = true, [494] = true, [867] = true }

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("the engine has no " .. name, 0) end
  module[name] = build(original)
end

local function build(hub, E, Battle)
  local Abilities, Field, Holding, HeldItems, Types = E.Abilities, E.Field, E.Holding, E.HeldItems, E.Types

  local function effectOf(mon)
    local on, holds = hub.on, mon and mon.holds
    local row = on and holds and on.byNumber[holds.id]
    if row and Holding.able(mon) then return row.effect, holds.id end
  end
  -- the effect and the item's number, if mon holds one of that kind and can use it
  local function has(mon, kind)
    local effect, id = effectOf(mon)
    if effect and effect.kind == kind then return effect, id end
  end
  E.holds = has
  local function called(mon) return E.called(mon) end
  local function words(text) return (text:gsub("'", "’")) end
  local function named(a, id) return Holding.name(a.opts.cart, id) end
  local function tell(a, text, mon)
    text = words(text)
    a.say(text, { text = text }, mon)
  end
  local function spend(a, mon, id)
    if hub.on.byNumber[id].berry then E.countBerry(a.battle, mon) end
    Holding.spend(a.opts.cart, a.battle, mon)
  end
  -- "X's Y raised its Z!", in the cartridge's words. Returns whether a stat can go up at all.
  local function room(mon, stats)
    for _, stat in ipairs(STATS) do if stats[stat] and (mon.stages[stat] or 0) < 6 then return true end end
    return false
  end
  local function raise(a, mon, id, stats)
    for _, stat in ipairs(STATS) do
      local by, old = stats[stat], mon.stages[stat] or 0
      if by and old < 6 then
        mon.stages[stat] = min(6, old + by)
        a.say("", { id = by > 1 and 759 or 756, of = mon,
          names = { mon.name, named(a, id), E.Data.statName(a.opts.cart, stat) } }, mon)
      end
    end
  end

  -- ------- types and the ground
  local function low(mon)
    local volatile = mon.volatile
    return volatile.rooted or volatile.ndxGrounded or (Field.over(mon).gravity or 0) > 0
  end
  local function floats(mon) return has(mon, "airBalloon") ~= nil and not low(mon) end
  -- Ring Target: the type that would keep the attack off doesn't count for this one question
  local function matchup(kind, t) return E.DSHooks.matchup(kind, t) or Types.matchup(kind, t) end
  local function bared(kind, target, ask)
    if not has(target, "ringTarget") then return ask() end
    local first, second = target.primary, target.secondary
    local one, two = matchup(kind, first) == 0, matchup(kind, second) == 0
    if not (one or two) then return ask() end
    target.primary = one and (two and 9 or second) or first
    target.secondary = two and (one and 9 or first) or second
    local ok, answer = pcall(ask)
    target.primary, target.secondary = first, second
    if not ok then error(answer, 0) end
    return answer
  end
  wrap(Types, "multiplier", function(original)
    return function(kind, target, user)
      if not hub.on then return original(kind, target, user) end
      if kind == 4 and floats(target) then return 0 end
      return bared(kind, target, function() return original(kind, target, user) end)
    end
  end)
  wrap(Types, "weigh", function(original)
    return function(damage, kind, target, user)
      if not hub.on then return original(damage, kind, target, user) end
      return bared(kind, target, function() return original(damage, kind, target, user) end)
    end
  end)
  wrap(Field, "grounded", function(original)
    return function(mon) return not (hub.on and floats(mon)) and original(mon) end
  end)

  -- ------- abilities. The Shield keeps Mold Breaker out. Heavy-Duty Boots: what lies on the ground
  -- asks for Magic Guard first of all, right after Entry.arrive.
  wrap(Abilities, "of", function(original)
    return function(mon, attacker)
      if hub.on then
        if hub.boots then
          local booted = hub.boots == mon
          hub.boots = nil
          if booted then return Abilities.MAGIC_GUARD end
        end
        if attacker and attacker ~= mon and has(mon, "abilityShield") then attacker = nil end
      end
      return original(mon, attacker)
    end
  end)
  wrap(Abilities, "keepsStat", function(original)
    return function(mon, ...)
      local id = original(mon, ...)
      if id or not hub.on then return id end
      local _, item = has(mon, "clearAmulet")
      return item and { text = words(called(mon) .. "'s Clear Amulet prevents its stats from being lowered!") } or nil
    end
  end)

  -- ------- weather
  local function dry(mon, weather) return (weather == "rain" or weather == "sun") and has(mon, "utilityUmbrella") ~= nil end
  wrap(Field, "damage", function(original)
    return function(a, base)
      local weather = a.weather
      if not (weather and hub.on and dry(a.target, weather)) then return original(a, base) end
      a.weather = nil
      base = original(a, base)
      a.weather = weather
      return base
    end
  end)
  wrap(Field, "exposure", function(original)
    return function(mon, weather)
      if hub.on and dry(mon, weather) then return 0 end
      local change, why = original(mon, weather)
      if why == "weather" and has(mon, "safetyGoggles") then return 0 end
      return change, why
    end
  end)
  wrap(Field, "weather", function(original)
    return function(b)
      local weather = original(b)
      if hub.dry and dry(hub.dry, weather) then return nil end
      return weather
    end
  end)
  wrap(E.Order, "speed", function(original)
    return function(b, mon)
      if not hub.on then return original(b, mon) end
      hub.dry = b.weather and mon or nil
      local ok, speed = pcall(original, b, mon)
      hub.dry = nil
      if not ok then error(speed, 0) end
      return mon.volatile.ndxBooster == "speed" and hub.on.paradox.raise(speed, true) or speed
    end
  end)

  -- ------- damage
  wrap(E.Damage, "ready", function(original)
    return function(a)
      if not hub.on then return original(a) end
      local user, target = a.user, a.target
      local mine, theirs = user.weight, target.weight
      -- (Autotomize took some off)
      if user.volatile.ndxLight then user.weight = max(1, user.weight - user.volatile.ndxLight) end
      if target ~= user and target.volatile.ndxLight then target.weight = max(1, target.weight - target.volatile.ndxLight) end
      if has(user, "floatStone") then user.weight = max(1, floor(user.weight / 2)) end
      if target ~= user and has(target, "floatStone") then target.weight = max(1, floor(target.weight / 2)) end
      local ok, ready, text, id, mon, value = pcall(original, a)
      user.weight, target.weight = mine, theirs
      if not ok then error(ready, 0) end
      return ready, text, id, mon, value
    end
  end)
  -- a Gem is used up by the first hit and helps all of the move
  local function gem(a)
    local tally = a.user.volatile.tally
    if a.own or not a.move.key or a.effect and a.effect.damage then return false end
    if tally and tally.ndxGem == a.kind and not a.estimate then return true end
    local effect, id = has(a.user, "gem")
    if not effect or hub.on.types[effect.type] ~= a.kind then return false end
    if a.estimate then return true end
    if not a.say then return false end
    spend(a, a.user, id)
    tell(a, "The " .. named(a, id) .. " strengthened " .. a.move.name .. "'s power!", a.user)
    if tally then tally.ndxGem = a.kind end
    return true
  end
  wrap(HeldItems, "power", function(original)
    return function(a, power)
      power = original(a, power)
      if not hub.on then return power end
      if gem(a) then return floor(power * 13 / 10) end
      local effect = effectOf(a.user)
      if not effect or a.own then return power end
      local kind, times = effect.kind, nil
      if kind == "boostType" and hub.on.types[effect.type] == a.kind then times = effect.mult
      elseif kind == "punchingGlove" and hub.on.punch[a.move.id] then times = 1.1
      elseif kind == "speciesType" then
        local dex = hub.on.dexOf(a.user.species)
        for _, one in ipairs(effect.species) do
          if one == dex then
            for _, t in ipairs(effect.types) do if hub.on.types[t] == a.kind then times = effect.mult end end
          end
        end
      end
      return times and floor(power * times + 1e-6) or power
    end
  end)
  wrap(HeldItems, "attack", function(original)
    return function(a, value)
      value = original(a, value)
      if hub.on and a.user.volatile.ndxBooster == (a.special and "specialAttack" or "attack") then return hub.on.paradox.raise(value) end
      return value
    end
  end)
  wrap(HeldItems, "defense", function(original)
    return function(a, value)
      value = original(a, value)
      if hub.on and a.target.volatile.ndxBooster == (a.special and "specialDefense" or "defense") then value = hub.on.paradox.raise(value) end
      local effect = hub.on and effectOf(a.target)
      local kind = effect and effect.kind
      if kind == "assaultVest" and a.special or kind == "eviolite" and hub.on.evolves(a.target.species) then
        return floor(value * 15 / 10)
      end
      return value
    end
  end)
  wrap(HeldItems, "soothes", function(original)
    return function(a, damage)
      damage = original(a, damage)
      if not hub.on then return damage end
      local target = a.target
      local effect, id = has(target, "berryResist")
      if not effect or hub.on.types[effect.type] ~= a.move.type or a.multiple <= 1 or not a.move.key
          or a.effect and a.effect.damage then return damage end
      a.say("", { id = 1131, names = { named(a, id), a.move.name } }, target)
      spend(a, target, id)
      return max(1, floor(damage / 2))
    end
  end)

  -- ------- before a move, and what its entry does
  wrap(E.Carry, "divert", function(original)
    return function(a)
      local shown = original(a)
      local on = hub.on
      if not on then return shown end
      hub.attack = a
      local user, target, move, own = a.user, a.target, a.move, a.effect
      if move.contact and (has(user, "protectivePads") or on.punch[move.id] and has(user, "punchingGlove")) then
        a.move = setmetatable({ contact = false }, { __index = move })
      end
      local over = { before = function()
        local _, vest = has(user, "assaultVest")
        if vest and move.category == 2 and move.key then
          return on.effects.refuse(a, called(user) .. " can't use status moves with its " .. named(a, vest) .. "!", user)
        end
        if target ~= user then
          local _, goggles = has(target, "safetyGoggles")
          if goggles and on.powder[move.id] then
            return on.effects.refuse(a, called(target) .. " is unaffected thanks to its " .. named(a, goggles) .. "!", target)
          end
          local _, shield = has(target, "abilityShield")
          if shield and UNSETTLING[move.id] then
            return on.effects.refuse(a, called(target) .. "'s Ability is protected by its " .. named(a, shield) .. "!", target)
          end
        end
        if own and own.before then return own.before(a) end
      end }
      if own and own.after and move.category ~= 2 and target ~= user then
        over.after = function()
          if ((move.chance or 0) > 0 or on.ours[move.id]) and has(a.target, "covertCloak") then return end
          return own.after(a)
        end
      end
      if own and own.hits and move.effect == 29 and has(user, "loadedDice") then
        over.hits = function()
          local count = own.hits(a)
          if on.fixed[move.id] then return count end
          count = max(count, 3 + a.random(2))
          a.hits = count
          return count
        end
      end
      a.effect = setmetatable(over, { __index = own })
      return shown
    end
  end)
  wrap(E.Choice, "blocked", function(original)
    return function(mon, move)
      local id = original(mon, move)
      if id or not hub.on or move.category ~= 2 or not move.key then return id end
      if has(mon, "assaultVest") then return { text = words("The Assault Vest prevents the use of status moves!") } end
    end
  end)
  -- King's Rock
  wrap(HeldItems, "struck", function(original)
    return function(a)
      if hub.on and has(a.target, "covertCloak") then return end
      return original(a)
    end
  end)

  -- ------- after each hit
  local function answers(a)
    local user, target = a.user, a.target
    if user == target or (a.damage or 0) <= 0 or target.volatile.shielded or target.volatile.substitute then return end
    local effect, id = effectOf(target)
    if not effect then return end
    local kind = effect.kind
    if kind == "airBalloon" then
      Holding.spend(a.opts.cart, a.battle, target)
      tell(a, called(target) .. "'s " .. named(a, id) .. " popped!", target)
    elseif kind == "rockyHelmet" and a.move.contact and user.hp > 0 and Abilities.of(user) ~= Abilities.MAGIC_GUARD then
      user.hp = max(0, user.hp - max(1, floor(user.maxHp / 6)))
      tell(a, called(user) .. " was hurt by the " .. named(a, id) .. "!", target)
    elseif kind == "statOnHit" and target.hp > 0 then
      local fits = effect.superEffective and a.multiple > 1 or effect.type and hub.on.types[effect.type] == a.move.type
        or effect.category and a.move.category == (effect.category == "physical" and 0 or 1)
      local stats = {}
      for stat, by in pairs(effect.stats) do stats[STAT[stat]] = by end
      if fits and room(target, stats) then
        spend(a, target, id)
        raise(a, target, id, stats)
      end
    end
  end
  wrap(HeldItems, "after", function(original)
    return function(a, hit)
      original(a, hit)
      if hub.on and hit then answers(a) end
    end
  end)

  -- ------- once the move is over
  local function snapshot(b)
    local out = {}
    for _, mon in ipairs(b:mons()) do
      out[mon] = {}
      for stat, stage in pairs(mon.stages) do out[mon][stat] = stage end
    end
    return out
  end
  -- mon makes way: battle_rules.lua's end of an attack finds it in b.ndxThrown
  local function leaves(a, mon, kind)
    a.battle.ndxThrown = mon
    a.battle.ndxLeaves = { mon = mon, kind = kind, move = a.move, by = mon == a.user and a.target or a.user }
  end
  local function over(a, before)
    local b, user, target = a.battle, a.user, a.target
    -- everyone this use of the move has hit, the earlier targets of one with several included
    if not a.opts.spreadFollowup then b.ndxStruck = {} end
    local struck = b.ndxStruck or {}
    b.ndxStruck = struck
    if a.landed and target ~= user and not target.volatile.shielded and not target.volatile.substitute then
      struck[#struck + 1] = target
    end
    if user.hp > 0 then
      local _, spray = has(user, "throatSpray")
      if spray and hub.on.sound(a.move.id) and not a.failed and (user.stages.specialAttack or 0) < 6 then
        spend(a, user, spray)
        raise(a, user, spray, { specialAttack = 1 })
      end
      local _, policy = has(user, "blunderPolicy")
      if policy and a.unseen and a.multiple ~= 0 and (user.stages.speed or 0) < 6 then
        spend(a, user, policy)
        raise(a, user, policy, { speed = 2 })
      end
    end
    -- what the user gave itself
    local gained, was = {}, before[user]
    for _, stat in ipairs(STATS) do
      local by = was and (user.stages[stat] or 0) - (was[stat] or 0) or 0
      if by > 0 then gained[stat] = by end
    end
    if next(gained) then
      for _, foe in ipairs(b:mons(b:isAlly(user) and 2 or 1)) do
        local _, herb = has(foe, "mirrorHerb")
        if herb and foe.hp > 0 and room(foe, gained) then
          spend(a, foe, herb)
          raise(a, foe, herb, gained)
        end
      end
    end
    -- who leaves: nobody while the move has more to hit, and only one
    if a.opts.more or b.ndxThrown or b:_routed(1) or b:_routed(2) then return end
    for _, mon in ipairs(struck) do
      local _, button = has(mon, "ejectButton")
      if button and mon.hp > 0 and b:position(mon) and b:_canPivot(mon) then
        spend(a, mon, button)
        tell(a, called(mon) .. " is switched out with the Eject Button!", mon)
        return leaves(a, mon, "eject")
      end
      local _, card = has(mon, "redCard")
      if card and mon.hp > 0 and user.hp > 0 and not user.volatile.pivoting then
        local side = b:position(user)
        if b.trainer and side and b:_hasReserve(user) or not b.trainer and side == 2 then
          spend(a, mon, card)
          tell(a, called(mon) .. " held up its Red Card against " .. called(user) .. "!", mon)
          if not user.volatile.rooted and Abilities.of(user) ~= Abilities.SUCTION_CUPS then leaves(a, user, "card") end
          return
        end
      end
    end
    for _, mon in ipairs(b:mons()) do
      local _, pack = has(mon, "ejectPack")
      if pack and mon.hp > 0 and before[mon] and not mon.volatile.pivoting and b:_canPivot(mon) then
        for _, stat in ipairs({ "attack", "defense", "speed", "specialAttack", "specialDefense", "accuracy", "evasion" }) do
          if (mon.stages[stat] or 0) < (before[mon][stat] or 0) then
            spend(a, mon, pack)
            tell(a, called(mon) .. " is switched out by the Eject Pack!", mon)
            return leaves(a, mon, "eject")
          end
        end
      end
    end
  end
  wrap(E.Rules, "attack", function(original)
    return function(user, target, move, random, opts)
      local b = type(opts) == "table" and opts.battle
      if not (hub.on and b and b.sides) then return original(user, target, move, random, opts) end
      local before, outer = snapshot(b), hub.attack
      hub.attack, b.ndxLeaves = nil, nil
      local text, id, mon, value = original(user, target, move, random, opts)
      local a = hub.attack
      hub.attack = outer
      -- one that goes on as another move is not over yet
      if not a or id == false or type(id) == "string" or type(id) == "table" and (id.again or id.calls) then
        return text, id, mon, value
      end
      local had = #a.lines
      if had == 0 and id ~= nil then a.lines[1] = { "", id, mon, value, at = a.now() } end
      local first = #a.lines
      over(a, before)
      if #a.lines == first then
        for i = #a.lines, had + 1, -1 do a.lines[i] = nil end
        return text, id, mon, value
      end
      local whole = type(id) == "table" and id or {}
      return text, { id = type(id) == "number" and id or whole.id, lines = a.lines, dealt = a.dealt,
        about = whole.about, variant = whole.variant, instead = whole.instead }, mon, value
    end
  end)
  wrap(Battle, "_force", function(original)
    return function(b, mon, index)
      local way = hub.on and b.ndxLeaves
      b.ndxLeaves = nil
      if not way then return original(b, mon, index) end
      if way.mon.hp <= 0 or not b:position(way.mon) then return b:_advance() end
      -- (in the wild there is nobody to take its place: it runs)
      if way.kind == "eject" and (b.trainer or b:isAlly(way.mon)) then return b:_pivot(way.mon, way.move, way.by) end
      return original(b, way.mon, index)
    end
  end)

  -- An Eject Pack also answers what happens as somebody comes out (Intimidate, a web), once all of that is
  -- said. Before the first turn the battle goes on to the commands from there, not to the end of a turn.
  wrap(Battle, "_settle", function(original)
    return function(b, after)
      if not hub.on then return original(b, after) end
      b.ndxWere = b.ndxWere or snapshot(b)
      if original(b, after) then return true end
      if b.refilling and (b.refilling[1] or b:_vacancies()[1]) then return false end
      local were = b.ndxWere
      b.ndxWere = nil
      for _, mon in ipairs(b:mons()) do
        local effect, id = effectOf(mon)
        if effect and effect.kind == "ejectPack" and were[mon] and not mon.volatile.pivoting and b:_canPivot(mon) then
          for stat, stage in pairs(mon.stages) do
            if stage < (were[mon][stat] or 0) then
              local a = { battle = b, opts = { cart = b.cart }, say = function() end }
              E.Rules.__ndxMoves.battle = b
              spend(a, mon, id)
              b.ndxBack = b.turns == 0 and after or nil
              b:_display(called(mon) .. " is switched out by the Eject Pack!", function() b:_pivot(mon, nil, mon) end)
              return true
            end
          end
        end
      end
      return false
    end
  end)
  wrap(Battle, "_nibble", function(original)
    return function(b)
      local back = b.ndxBack
      b.ndxBack = nil
      if back then return back() end
      return original(b)
    end
  end)

  -- ------- whenever anyone looks at what it holds: the seeds, Room Service and Booster Energy
  wrap(HeldItems, "look", function(original)
    return function(a, mon)
      if original(a, mon) then return true end
      local effect, id = effectOf(mon)
      if not effect or mon.hp <= 0 then return false end
      if effect.kind == "seed" then
        local terrain, stat = Field.over(mon).ndxTerrain, STAT[effect.stat]
        if not terrain or terrain.kind ~= effect.terrain or (mon.stages[stat] or 0) >= 6 then return false end
        spend(a, mon, id)
        raise(a, mon, id, { [stat] = 1 })
        return true
      elseif effect.kind == "roomService" and (Field.over(mon).trickRoom or 0) > 0 and (mon.stages.speed or 0) > -6 then
        spend(a, mon, id)
        mon.stages.speed = (mon.stages.speed or 0) - 1
        tell(a, called(mon) .. "'s Speed fell because of its " .. named(a, id) .. "!", mon)
        return true
      elseif effect.kind == "boosterEnergy" then
        local ability = not mon.volatile.original and hub.on.paradox.ability(hub.on.dexOf(mon.species))
        if not ability or mon.volatile.ndxBooster then return false end
        local best = hub.on.paradox.best(FIVE, function(stat) return mon[stat] end, function(stat) return mon.stages[stat] or 0 end)
        spend(a, mon, id)
        mon.volatile.ndxBooster = best
        tell(a, called(mon) .. " used its " .. named(a, id) .. " to activate " .. ability .. "!", mon)
        tell(a, called(mon) .. "'s " .. E.Data.statName(a.opts.cart, best) .. " was heightened!", mon)
        return true
      end
      return false
    end
  end)

  -- ------- coming out, and the end of a turn
  wrap(E.Entry, "arrive", function(original)
    return function(b, mon)
      original(b, mon)
      hub.boots = nil
      if hub.on then
        mon.volatile.ndxFloats = true
        if has(mon, "heavyDutyBoots") then
          mon.volatile.ndxLands = nil -- the web (battle_rules.lua)
          -- a Poison type takes the Toxic Spikes away all the same
          local side = b:position(mon)
          local state = b.opened and side and b.sides[side].state
          if state and (state.toxicSpikes or 0) > 0 and mon.hp > 0 and Types.is(mon, 3) and Field.grounded(mon) then
            state.toxicSpikes = nil
            b.ndxLater = b.ndxLater or {}
            table.insert(b.ndxLater, function(e) e.tell(called(mon) .. " took the poison spikes away!", mon) end)
          end
          if b.opened and mon.hp > 0 then hub.boots = mon end
        end
      end
    end
  end)
  wrap(E.Entry, "steps", function(original)
    return function(b)
      hub.boots = nil
      local steps = original(b)
      if not hub.on then return steps end
      E.Rules.__ndxMoves.battle = b -- whose names E.called tells apart
      local waiting, over = {}, false
      local a = { battle = b, random = b.random, opts = { cart = b.cart } }
      function a.say(text, message, mon)
        waiting[#waiting + 1] = { words = text, message = message, mon = mon, old = mon.hp }
      end
      return function()
        if waiting[1] then return table.remove(waiting, 1) end
        if not over then
          local event = steps()
          if event then
            local id, mon = type(event.message) == "table" and event.message.id, event.mon
            -- Intimidate: 727 names the ability that kept it off, 662 is a lowered Attack
            local amulet = id == 727 and has(mon, "clearAmulet") and Abilities.keepsStat(mon, "attack")
            if type(amulet) == "table" then event.message, event.words = amulet, amulet.text
            elseif id == 662 or id == 727 then
              local foe = event.message.of[id == 662 and 2 or 1]
              local _, orb = has(foe, "adrenalineOrb")
              if orb and (foe.stages.speed or 0) < 6 then
                spend(a, foe, orb)
                raise(a, foe, orb, { speed = 1 })
              end
            end
            return event
          end
          over = true
        end
        for _, mon in ipairs(b:mons()) do
          if mon.volatile.ndxFloats then
            mon.volatile.ndxFloats = nil
            local _, id = has(mon, "airBalloon")
            if id then
              tell(a, called(mon) .. " floats in the air with its " .. named(a, id) .. "!", mon)
              return table.remove(waiting, 1)
            end
          end
        end
      end
    end
  end)
  -- Binding Band: a twelfth instead of a sixteenth, as on the other games
  wrap(E.Residual, "steps", function(original)
    return function(b)
      local steps = original(b)
      return function()
        local event = steps()
        local message, mon = event and event.message, event and event.user
        if hub.on and mon and type(message) == "table" and message.id == 262 and mon.volatile.wrapper
            and has(mon.volatile.wrapper, "bindingBand") then
          mon.hp = max(0, mon.hp - max(0, floor(mon.maxHp / 12) - floor(mon.maxHp / 16)))
        end
        return event
      end
    end
  end)
end

-- The rows that have something to do here: the ones registered (items.lua), by number.
function Held.rows(rows, registered)
  local out = {}
  for _, row in ipairs(rows) do
    if registered.byNumber[row.index] then
      out[row.index] = { id = row.id, effect = row.effect, berry = row.id:find("BERRY", 1, true) ~= nil }
    end
  end
  return out
end

-- E: battle_rules.lua's engine. on: byNumber (Held.rows), types (name -> number), effects
-- (move_effects.lua), ours / punch / powder / fixed (sets of move numbers), sound(move number),
-- dexOf(species), evolves(species), paradox (paradox.lua). Returns the function that ends it.
function Held.install(E, on, Battle)
  local hub = E.HeldItems.__ndxHeld
  if not hub then
    hub = {}
    E.HeldItems.__ndxHeld = hub
    build(hub, E, Battle)
    hub.holds = E.holds
  end
  E.holds = hub.holds
  hub.on, hub.attack, hub.boots, hub.dry = on, nil, nil, nil
  return function() if hub.on == on then hub.on, hub.attack, hub.boots, hub.dry = nil, nil, nil, nil end end
end

return Held
