-- The abilities newer than the cartridge in a HeartGold / SoulSilver battle. What they do is
-- src/gen4/ability_rules.lua's (R); this is where the engine asks. A Pokemon has its ability's National
-- number in mon.ability like the cartridge's own; its record never holds it (a personal record has one byte).
--
-- The wraps are on modules that outlive a session and answer as the engine while none of ours is open. What
-- lasts is on the battle's own tables, as in move_effects.lua: mon.volatile.ndx*, battle.field.ndx*, battle.ndx*.
--
-- c, a context, is where something is told: during an attack its lines, elsewhere an event of its own.
local A = {}
local floor, max, min, unpack = math.floor, math.max, math.min, unpack

local CART_LAST = 123
local STAT = { attack = "attack", defense = "defense", speed = "speed", spAtk = "specialAttack", spDef = "specialDefense",
  accuracy = "accuracy", evasion = "evasion" }
local ORDER = { "attack", "defense", "spAtk", "spDef", "speed", "accuracy", "evasion" }
local FIVE = { "attack", "defense", "spAtk", "spDef", "speed" }
-- a stat that moved, by the line that says so, and the line for the other way
local ARROWS = { [750] = 762, [753] = 765, [762] = 750, [765] = 753 }
local PREVENTED = { poison = 650, toxic = 650, paralyze = 644, burn = 686, sleep = 329 }
-- moves whose type is their own affair
local OWN_TYPE = { [165] = true, [237] = true, [311] = true, [363] = true, [449] = true, [546] = true, [686] = true, [718] = true,
  [805] = true, [851] = true, [873] = true, [904] = true }
local SCREENS = { "reflect", "lightScreen", "safeguard", "mist", "ndxVeil" }
-- moves that change an ability
local UNSETTLING = { [272] = true, [285] = true, [380] = true, [388] = true, [493] = true, [494] = true, [867] = true }
local BREAKERS = { [280] = true, [432] = true, [706] = true, [873] = true } -- they break screens themselves
local BEAK_BLAST, MIND_BLOWN, CHARGE = 690, 720, 268
local TERRAIN_TYPES = { ELECTRIC = "ELECTRIC", GRASSY = "GRASS", MISTY = "FAIRY", PSYCHIC = "PSYCHIC" }

local Rules
local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("the engine has no " .. name, 0) end
  local ours = build(original)
  module[name] = ours
  for key, value in pairs(Rules) do if value == original then Rules[key] = ours end end
end

local function build(hub, E, Battle)
  Rules = E.Rules
  local Abilities, Ailments, Field, HeldItems, Holding, Types, Wards, Words =
    E.Abilities, E.Ailments, E.Field, E.HeldItems, E.Holding, E.Types, E.Wards, E.Words
  local moving = Rules.__ndxMoves -- battle_rules.lua's hub: the battle that goes on, whose move breaks abilities
  local GAS, BREAKING -- numbers, once a session has told them

  local function typed(text) return (text:gsub("'", "’")) end
  local function ability(mon, attacker) -- the key of a newer one, or of the cartridge's
    local n = Abilities.of(mon, attacker)
    return n and n > 0 and hub.on.R.key[n] or nil, n
  end
  local function newer(mon, attacker)
    local key, n = ability(mon, attacker)
    return key and n > CART_LAST and key or nil
  end
  hub.key = ability
  -- the Dondozo a Tatsugiri commands from inside, as long as both are there
  local function commanded(b, mon)
    local dozo = mon and mon.volatile and mon.volatile.ndxCommands
    if dozo and dozo.hp > 0 and mon.hp > 0 and dozo.volatile.ndxCommander == mon and b:position(dozo) and b:position(mon) then return dozo end
  end
  local function partner(b, mon) return b and b.sides and b:_partner(mon) or nil end
  local function keyOfPartner(b, mon)
    local other = partner(b, mon)
    return other and ability(other) or nil
  end
  local function against(b, one, other) return b ~= nil and b:isAlly(one) ~= b:isAlly(other) end
  local function terrain(mon)
    local t = Field.over(mon).ndxTerrain
    return t and Field.grounded(mon) and t.kind or nil
  end
  local function record(b, mon)
    local party, index = b:partyOf(mon)
    return party and index and party[index] or mon
  end

  -- ------- which ability counts
  local function gassed(mon, n)
    local gas = mon.side and mon.side.field and mon.side.field.ndxGas
    if not gas or n == GAS or gas.hp <= 0 or not gas.volatile.ndxGas or gas.volatile.suppressed then return false end
    return not hub.on.R.FIXED[hub.on.R.key[n]] and not E.holds(mon, "abilityShield")
  end
  wrap(Abilities, "of", function(original)
    return function(mon, attacker)
      local on, n = hub.on, mon.ability
      if not on or not n or n == 0 then return original(mon, attacker) end
      if gassed(mon, n) then return 0 end
      if not attacker or attacker == mon then return original(mon, attacker) end
      local own = attacker.ability
      local breaks = BREAKING[own] and not (attacker.volatile and attacker.volatile.suppressed) and not gassed(attacker, own)
      if n > CART_LAST then
        if (breaks or moving.breaking == attacker) and not on.R.SOLID[on.R.key[n]] and not E.holds(mon, "abilityShield") then return 0 end
        return original(mon)
      end
      if not breaks or own == Abilities.MOLD_BREAKER then return original(mon, attacker) end
      attacker.ability = Abilities.MOLD_BREAKER
      local answer = original(mon, attacker)
      attacker.ability = own
      return answer
    end
  end)
  -- a species of ours has its own abilities, whatever its record says
  wrap(E.Data, "mon", function(original)
    return function(cart, species, ...)
      local mon = original(cart, species, ...)
      local own = hub.on and hub.on.own(species)
      if own then mon.ability, mon.secondAbility = own[1], own[2] or 0 end
      return mon
    end
  end)

  -- what waits until the attack that goes on is over
  local function later(b, fn)
    b.ndxLater = b.ndxLater or {}
    table.insert(b.ndxLater, fn)
  end

  -- ------- stats
  local function statName(c, stat) return E.Data.statName(c.cart, stat) end
  local function shift(c, mon, stat, by, source, copied)
    local own = source == nil or source == true or source == mon
    if mon.hp <= 0 or by == 0 then return false end
    if by < 0 and not own then
      if Wards.covers(mon) or Abilities.keepsStat(mon, stat, source) then return false end
      if ability(mon, source) == "MIRROR_ARMOR" and not copied then
        c.say(E.called(mon) .. "'s Mirror Armor reflected it!", mon)
        return shift(c, source, stat, by, mon, true)
      end
    end
    if ability(mon, not own and source or nil) == "CONTRARY" then by = -by end
    local old = mon.stages[stat] or 0
    local now = max(-6, min(6, old + by))
    if now == old then return false end
    mon.stages[stat] = now
    if c.snap and c.snap[mon] then c.snap[mon][stat] = now end
    by = now - old
    c.say(("%s's %s %s"):format(E.called(mon), statName(c, stat), by >= 3 and "rose drastically!" or by == 2 and "rose sharply!"
      or by == 1 and "rose!" or by == -1 and "fell!" or "fell harshly!"), mon)
    hub.moved(c, mon, stat, by, source, copied)
    return true
  end
  hub.shift = shift
  -- what a stat that moved sets off
  function hub.moved(c, mon, stat, by, source, copied)
    local b = c.battle
    if by < 0 and source and source ~= true and source ~= mon and against(b, mon, source) then
      local key = ability(mon)
      if key == "DEFIANT" then shift(c, mon, "attack", 2)
      elseif key == "COMPETITIVE" then shift(c, mon, "specialAttack", 2) end
    elseif by > 0 and not copied and b then
      for _, foe in ipairs(b:mons(b:isAlly(mon) and 2 or 1)) do
        if ability(foe) == "OPPORTUNIST" then shift(c, foe, stat, by, true, true) end
      end
    end
  end

  -- ------- what the rules can do, for one context
  local function typeName(c, n) return c.cart and E.message(c.cart, 735, n) or "" end
  local function bind(c)
    local b = c.battle
    local e = { called = E.called, sky = nil }
    local function hurt(mon, now, text)
      mon.hp = now
      c.say(text, mon)
      if now == 0 and not (c.a and (mon == c.a.user or mon == c.a.target)) then E.Lifecycle.fainted(b, mon) end
    end
    function e.up(mon) return mon.hp > 0 and b:position(mon) ~= nil end
    function e.hp(mon) return mon.hp end
    function e.max(mon) return mon.maxHp end
    function e.random(n) return c.random(n) end
    function e.tell(text, mon) c.say(text, mon) end
    function e.key(mon, gone)
      if gone then return hub.on.R.key[mon.ability] end
      return (ability(mon))
    end
    function e.set(mon, key) Abilities.change(mon, hub.on.R.number[key]) end
    function e.stay(mon)
      mon.volatile.ndxStay = mon.volatile.ndxStay or { fresh = mon.volatile.arrived == b.turns }
      return mon.volatile.ndxStay
    end
    function e.battle(mon)
      b.ndxOnce = b.ndxOnce or setmetatable({}, { __mode = "k" })
      local who = record(b, mon)
      b.ndxOnce[who] = b.ndxOnce[who] or {}
      return b.ndxOnce[who]
    end
    function e.raise(mon, stats, source)
      local any
      for _, stat in ipairs(ORDER) do
        if stats[stat] and shift(c, mon, STAT[stat], stats[stat], source) then any = true end
      end
      return any
    end
    function e.stage(mon, stat) return mon.stages[STAT[stat]] or 0 end
    -- its highest stat. bare: without what it was raised or lowered by
    function e.best(mon, bare)
      local best, most
      for _, stat in ipairs(FIVE) do
        local by = bare and 0 or mon.stages[STAT[stat]] or 0
        local value = floor(mon[STAT[stat]] * (2 + max(0, by)) / (2 - min(0, by)))
        if not most or value > most then best, most = stat, value end
      end
      return best
    end
    function e.weaker(mon)
      local sum = 0
      for _, foe in ipairs(e.foes(mon)) do sum = sum + foe.specialDefense - foe.defense end
      return sum <= 0 and "spAtk" or "attack"
    end
    function e.ail(mon, kind, source)
      if Ailments.afflict(mon, kind, c.random, source, "touch", Field.weather(b)) then
        local text = { burn = "was burned", paralyze = "is paralyzed! It may be unable to move", poison = "was poisoned",
          toxic = "was badly poisoned", sleep = "fell asleep" }
        c.say(E.called(mon) .. " " .. text[kind] .. "!", mon)
      end
    end
    function e.hurt(mon, amount, text) hurt(mon, max(0, mon.hp - max(1, floor(amount))), text) end
    function e.heal(mon, amount, text)
      if mon.hp >= mon.maxHp or mon.volatile.healBlock then return end
      mon.hp = min(mon.maxHp, mon.hp + max(1, floor(amount)))
      c.say(text or E.called(mon) .. "'s HP was restored.", mon)
    end
    function e.cure(mon) Ailments.cure(mon) end
    function e.ill(mon) return mon.status ~= nil end
    function e.asleep(mon) return mon.status == "sleep" or ability(mon) == "COMATOSE" end
    function e.poisoned(mon) return Ailments.poisoned(mon) end
    function e.flinch(mon) if Abilities.of(mon) ~= Abilities.INNER_FOCUS then mon.volatile.flinch = true end end
    function e.out() return b:mons() end
    function e.foes(mon) return b:mons(b:isAlly(mon) and 2 or 1) end
    function e.partner(mon) return b:_partner(mon) end
    function e.mine(mon) return b:isAlly(mon) end
    function e.anyone(key)
      for _, mon in ipairs(b:mons()) do if ability(mon) == key then return true end end
      return false
    end
    function e.sees() return Field.weather(b) end
    function e.tailwind(mon) return (b:sideOf(mon).state.tailwind or 0) > 0 end
    function e.weather(kind, turns, text)
      if b.weather == kind or b.field.ndxStrong and b.field.ndxStrong.weather then return end
      b.weather, b.field.weatherTurns = kind, turns
      c.say(text)
    end
    function e.strong(me, key, row)
      local now = b.field.ndxStrong
      if now and now.key == key then return end
      b.field.ndxStrong = { key = key, weather = row.weather }
      if row.weather then b.weather, b.field.weatherTurns = row.weather, nil end
      c.say(row.start, me)
    end
    function e.terrain(kind)
      local now = b.field.ndxTerrain
      if now and now.kind == kind then return end
      b.field.ndxTerrain = { kind = kind, turns = c.me and E.holds(c.me, "terrainExtender") and 8 or 5 }
      c.say(hub.on.effects.TERRAINS[kind].on)
    end
    function e.clear()
      if b.weather then b.weather, b.field.weatherTurns, b.field.ndxStrong = nil, nil, nil c.say("The weather returned to normal!") end
      if b.field.ndxTerrain then
        local kind = b.field.ndxTerrain.kind
        b.field.ndxTerrain = nil
        c.say(hub.on.effects.TERRAINS[kind].off)
      end
    end
    function e.screens(me)
      local any
      for side = 1, 2 do
        local state = b.sides[side].state
        for _, key in ipairs({ "reflect", "lightScreen", "ndxVeil" }) do
          if (state[key] or 0) > 0 then state[key], any = nil, true end
        end
      end
      if any then c.say(E.called(me) .. "'s Screen Cleaner cleared away the screens on both sides!", me) end
    end
    function e.level(mon)
      local any
      for stat, by in pairs(mon.stages) do if by ~= 0 then mon.stages[stat], any = 0, true end end
      return any
    end
    function e.copy(mon, other)
      local any
      for _, stat in pairs(STAT) do
        local by = other.stages[stat] or 0
        if by ~= (mon.stages[stat] or 0) then mon.stages[stat], any = by, true end
      end
      return any
    end
    function e.transform(me)
      local side, slot = b:position(me)
      local foe = b:monAt(3 - side, b.double and 3 - slot or 1)
      if not foe or foe.hp <= 0 then foe = e.foes(me)[1] end
      if not foe or foe.volatile.substitute then return end
      local _, id = E.native(57).status({ user = me, target = foe, battle = b, random = c.random, opts = { cart = c.cart } })
      if id ~= 796 then
        me.volatile.ndxEntered = nil
        c.say(E.called(me) .. " transformed into " .. foe.name .. "!", me)
      end
    end
    function e.become(mon, kind)
      if mon.ndxTera then return end
      local n = hub.on.types[kind]
      mon.volatile.born = mon.volatile.born or { mon.primary, mon.secondary }
      mon.primary, mon.secondary, mon.volatile.ndxType3 = n, n, nil
      c.say(E.called(mon) .. " transformed into the " .. typeName(c, n) .. " type!", mon)
    end
    function e.disable(mon, id, me)
      local key, v = tostring(id), mon.volatile
      if v.disabled or (mon.pp[key] or 0) <= 0 then return end
      v.disabled, v.disableTurns = key, 4
      c.say(E.called(mon) .. "'s " .. Words.moveName(c.cart, id) .. " was disabled!", mon)
    end
    -- (until its next Electric move)
    function e.charge(mon)
      mon.volatile.ndxCharged = true
      c.say("Being hit charged " .. E.called(mon) .. " with power!", mon)
    end
    function e.debris(by)
      local state = b:sideOf(by).state
      if (state.toxicSpikes or 0) >= 2 then return end
      state.toxicSpikes = (state.toxicSpikes or 0) + 1
      c.say("Poison spikes were scattered on the ground all around " .. (b:isAlly(by) and "your team!" or "the foe's team!"))
    end
    function e.perish(me, by)
      if me.volatile.perish and by.volatile.perish then return end
      me.volatile.perish, by.volatile.perish = me.volatile.perish or 3, by.volatile.perish or 3
      c.say("Both Pokémon will faint in three turns!", me)
    end
    function e.steal(me, from)
      if not c.a or Holding.of(b, me) then return end
      c.a.say(E.native(105).hit({ user = me, target = from, battle = b, random = c.random, opts = c.a.opts, say = c.a.say }))
    end
    function e.leave(me) c.wimp = me end
    function e.item(mon) return mon.holds and Holding.name(c.cart, mon.holds.id) end
    function e.fetch(mon, item) Holding.give(c.cart, b, mon, item) end
    function e.mounts(me, other)
      if other.species ~= hub.on.dondozo or other.volatile.original or other.volatile.ndxCommander or commanded(b, me) then return false end
      me.volatile.ndxCommands, other.volatile.ndxCommander = other, me
      return true
    end
    function e.rider(me)
      local one = me.volatile.ndxCommander
      return one and commanded(b, one) and hub.on.riders[one.species] or nil
    end
    -- an illusion ends: between two actions, as its own picture comes out of the other
    function e.unmask(mon)
      local mask = hub.on.illusion
      if not mask or not mask.masks[mon] or not c.shows then return end
      local look = mask.look(mon)
      mask.drop(mon)
      local text = typed(E.called(mon) .. "'s illusion wore off!")
      c.shows({ words = text, message = { id = 721, text = text }, mon = mon, value = look, old = mon.hp })
    end
    function e.regrow(me)
      local id = b.ndxAteLast and b.ndxAteLast[record(b, me)]
      if not id or Holding.of(b, me) then return end
      b.ndxAteLast[record(b, me)] = nil
      Holding.give(c.cart, b, me, id)
      c.say(E.called(me) .. " harvested one " .. Holding.name(c.cart, id) .. "!", me)
      HeldItems.look(c.like(), me)
    end
    function e.chew(me)
      local eaten = me.volatile.ndxChew
      if not eaten or eaten.at >= b.turns then return end
      me.volatile.ndxChew = nil
      local data = Holding.data(c.cart, eaten.id)
      HeldItems.feel(c.like(), me, eaten.id, data.eaten, data.amount)
    end
    function e.turn() return b.turns end
    function e.grown(mon) return mon.level end
    function e.pid(mon) return mon.pid end
    function e.crystal(mon) return mon.ndxTera ~= nil end
    -- the forms of a battle. on.turn: forms.lua's `become`
    local function takes(mon, id)
      if mon.volatile.original or not hub.on.turn then return nil end
      return hub.on.R.takes(hub.on.shapes, mon.species, id)
    end
    local function turn(mon, n)
      local row = hub.on.shapes.byNumber[n] or hub.on.shapes.byNumber[mon.species]
      return hub.on.turn(b, mon, n, not row.whole and "ability" or nil)
    end
    function e.takes(mon, id) return takes(mon, id) ~= nil end
    function e.shape(mon)
      local row = not mon.volatile.original and hub.on.shapes and hub.on.shapes.byNumber[mon.species]
      return row and row.id or nil
    end
    function e.form(mon, id, text, now)
      local n = mon.hp > 0 and takes(mon, id)
      if not n then return false end
      if c.shows then
        -- between two actions the picture dissolves into the next
        text = typed(text)
        local look = turn(mon, n)
        c.shows({ words = text, message = { id = 721, text = text }, mon = mon, value = look, old = mon.hp })
      elseif now then
        turn(mon, n)
        c.say(text, mon)
      else
        later(b, function(other) if other.up(mon) then other.form(mon, id, text) end end)
      end
      return true
    end
    function e.slip(mon, id)
      local n, row = takes(mon, id), hub.on.shapes and hub.on.shapes.byNumber[mon.species]
      if not n or not id and row.lasts then return false end
      turn(mon, n)
      local kept = record(b, mon)
      kept.species, kept.maxHp = mon.species, mon.maxHp
      return true
    end
    c.e = e
    return c
  end

  -- during an attack
  local function during(a)
    local c = { a = a, battle = a.battle, random = a.random, cart = a.opts.cart, snap = {}, hidden = {} }
    function c.say(text, mon)
      text = typed(text)
      if c.out then c.out[#c.out + 1] = { text, { text = text }, mon }
      else c.real(text, { text = text }, mon) end
    end
    function c.like() return a end
    for _, mon in ipairs(a.battle:mons()) do
      local row = {}
      for stat, stage in pairs(mon.stages) do row[stat] = stage end
      c.snap[mon] = row
    end
    return bind(c)
  end
  -- between them: `emit` takes an event
  local function between(b, emit, who)
    local c = { battle = b, random = b.random, cart = b.cart }
    local seen = {}
    for _, mon in ipairs(b:mons()) do seen[mon] = mon.hp end
    function c.say(text, mon)
      text = typed(text)
      local event = { words = text, message = { text = text }, [who] = mon, old = mon and (seen[mon] or mon.hp) }
      if mon then seen[mon] = mon.hp end
      emit(event)
    end
    if who == "mon" then c.shows = emit end
    -- what an item asks of an attack
    function c.like()
      return { battle = b, random = b.random, opts = { cart = b.cart }, say = function(words, id, mon, value)
        if words == nil then return end
        emit({ words = words, message = id, [who] = mon, value = value, old = mon and (seen[mon] or mon.hp) })
        if mon then seen[mon] = mon.hp end
      end }
    end
    return bind(c)
  end

  -- A line of the engine's about a stat that moved, put right for who it happened to. -> a list of lines
  local function settle(c, out, words, id, mon, value)
    if type(id) == "table" and id.lines then
      for _, line in ipairs(id.lines) do settle(c, out, line[1], line[2], line[3], line[4]) end
      return
    end
    local before = type(id) == "number" and ARROWS[id] and mon and type(value) == "string" and c.snap[mon]
    if not before then
      out[#out + 1] = { words, id, mon, value }
      return
    end
    local now = mon.stages[value] or 0
    local by = now - (before[value] or 0)
    before[value] = now
    local user = c.a.user
    local key = by ~= 0 and ability(mon, user)
    c.out = out
    if key == "CONTRARY" then
      mon.stages[value] = max(-6, min(6, now - 2 * by))
      before[value], by, id = mon.stages[value], -by, ARROWS[id]
    elseif key == "MIRROR_ARMOR" and by < 0 and mon ~= user then
      mon.stages[value], before[value] = now - by, now - by
      c.say(E.called(mon) .. "'s Mirror Armor reflected it!", mon)
      shift(c, user, value, by, mon, true)
      c.out = nil
      return
    end
    out[#out + 1] = { words, id, mon, value }
    if by ~= 0 then hub.moved(c, mon, value, by, mon ~= user and user or nil) end
    c.out = nil
  end
  local function settled(c, words, ...)
    if not words then return words, ... end
    local out, id = {}, (...)
    settle(c, out, words, ...)
    -- Sleep Talk and Nature Power go on with another move: the battle reads that off the same table
    if type(id) == "table" and (id.calls or id.again) then
      local kept = {}
      for name, value in pairs(id) do kept[name] = value end
      kept.lines = out
      return words, kept, select(2, ...)
    end
    if c.a.move.id == 366 and not c.a.failed and select("#", ...) > 0 and (...) ~= 796 then -- Tailwind
      c.out = out
      for _, mon in ipairs({ c.a.user, partner(c.battle, c.a.user) }) do
        local key = ability(mon)
        if key == "WIND_RIDER" then shift(c, mon, "attack", 1) elseif key == "WIND_POWER" then c.e.charge(mon) end
      end
      c.out = nil
    end
    if #out == 0 then return nil end
    if #out == 1 then return unpack(out[1], 1, 4) end
    return Words.several(out)
  end

  -- ------- the attack begins
  local function refuse(a, text, mon) return hub.on.effects.refuse(a, text, mon) end
  -- what keeps this one move off, or nothing
  local function barred(c, a)
    local R, user, target, move, b = hub.on.R, a.user, a.target, a.move, a.battle
    local kind, status = hub.on.typeNames[move.type], move.category == 2
    local strong = b.field.ndxStrong
    if strong then
      local row = R.STRONG[strong.key]
      if R.flag("weather", move.id) then return refuse(a, row.stays) end
      if row.type and row.type == kind and not status and a.weather == row.weather then return refuse(a, row.fizzles) end
    end
    if move.id == MIND_BLOWN then
      for _, mon in ipairs(b:mons()) do
        if ability(mon, user) == "DAMP" then
          return refuse(a, ("%s's Damp prevents %s from using %s!"):format(E.called(mon), E.called(user):gsub("^The ", "the "), move.name), mon)
        end
      end
    end
    if target == user then return end
    local key, others = ability(target, user), keyOfPartner(b, target)
    local foe = against(b, user, target)
    if UNSETTLING[move.id] and not R.settles(move.id, ability(user), ability(target)) then return refuse(a, "But it failed!") end
    if key == "GUARD_DOG" and move.effect == 28 then return refuse(a, E.called(target) .. " stands its ground!", target) end
    if move.ndxPrank and foe and Types.is(target, 17) then return refuse(a, "It doesn't affect " .. E.called(target) .. "...", target) end
    local by, theirs = R.bars(key, others, { id = move.id, status = status, priority = floor(move.priority or 0), foe = foe,
      aimed = move.target ~= 128 and move.target ~= 64 })
    if not by then return end
    if R.BLOCKERS[by] then return refuse(a, E.called(user) .. " can't use " .. move.name .. "!", user) end
    if by == "TELEPATHY" then return refuse(a, E.called(target) .. " avoids attacks by its ally Pokémon!", target) end
    return refuse(a, ("%s's %s protects it!"):format(E.called(theirs and partner(b, target) or target), R.name[by]), target)
  end
  local function become(c, a, key)
    local user, move = a.user, a.move
    if key ~= "PROTEAN" and key ~= "LIBERO" or not move.key or move.type < 0 or move.type == 9 then return end
    local stay = c.e.stay(user)
    if stay.changed or user.ndxTera or user.primary == move.type and user.secondary == move.type then return end
    stay.changed = true
    c.e.become(user, hub.on.typeNames[move.type])
  end
  local function turned(a, change) a.move = setmetatable(change, { __index = a.move }) end

  wrap(E.Carry, "divert", function(original)
    return function(a)
      local on = hub.on
      if not on or not (a.battle and a.battle.sides) then return original(a) end
      local R, b, first = on.R, a.battle, a.user
      local c = during(a)
      hub.now = c
      c.real = a.say
      a.say = function(words, ...)
        if not words then return end
        local out = {}
        settle(c, out, words, ...)
        for _, line in ipairs(out) do c.real(unpack(line, 1, 4)) end
      end
      -- Magic Bounce, by way of Magic Coat
      local shown
      local back = a.move.key and on.reflects[a.move.id]
      if back and a.move.target == 128 then
        for _, foe in ipairs(b:mons(b:isAlly(first) and 2 or 1)) do
          if ability(foe, first) == "MAGIC_BOUNCE" and not E.Carry.away(foe) then
            shown = { user = foe, target = foe, old = foe.hp, oldTarget = foe.hp, from = 1 }
            c.say(E.called(first) .. "'s " .. a.move.name .. " was bounced back by Magic Bounce!", foe)
            a.user, a.target = foe, foe
            break
          end
        end
      elseif back and a.target ~= first and ability(a.target, first) == "MAGIC_BOUNCE" and not E.Carry.away(a.target) then
        a.target.volatile.coated = true
        local flags = a.move.flags or 0
        if floor(flags / 4) % 2 == 0 then a.move = setmetatable({ flags = flags + 4 }, { __index = a.move }) end
        shown = original(a)
        local line = shown and a.lines[#a.lines]
        if line then
          line[1] = typed(E.called(first) .. "'s " .. a.move.name .. " was bounced back by Magic Bounce!")
          line[2] = { id = 574, text = line[1] }
        end
      end
      shown = shown or original(a)

      local user, target = a.user, a.target
      local key = ability(user)
      local v = user.volatile
      if key == "MEGA_SOL" then a.weather = "sun" end
      local status = a.move.category == 2
      if key == "MYCELIUM_MIGHT" and status then moving.breaking = user end
      if key == "GORILLA_TACTICS" and a.move.key then v.ndxFirst = v.ndxFirst or a.move.key end
      if not status and a.move.key and not OWN_TYPE[a.move.id] then
        local kind, times = R.turns(key, a.move.id, on.typeNames[a.move.type])
        if kind and on.types[kind] then turned(a, { type = on.types[kind], power = floor(a.move.power * times) }) end
      end
      if key == "LONG_REACH" and a.move.contact then turned(a, { contact = false }) end
      local spun = R.spins(a.move.id, c.e.shape(user))
      if spun then turned(a, { type = on.types[spun] }) end
      become(c, a, key)
      R.readies(c.e, user, a.move.id, status, true)

      local own = a.effect
      local over = setmetatable({}, { __index = own })
      a.effect = over
      if not status and a.move.contact and target ~= user and (key == "UNSEEN_FIST" or key == "PIERCING_DRILL") then
        over.lifts = true
        a.ndxDrilled = key == "PIERCING_DRILL" and target.volatile.protected or nil
      end
      a.ndxAdded = not status and on.added[a.move.id] or nil
      if a.ndxAdded and key == "SHEER_FORCE" then
        over.after = false
        if (a.move.chance or 0) > 0 or a.move.id > 467 then over.own = false end
      end
      if key == "PARENTAL_BOND" and not status and a.move.key and target ~= user and not (own and (own.hits or own.damage or own.chain))
          and not R.flags.single[a.move.id] and not v.rolling and not (b.double and (a.move.target == 4 or a.move.target == 8)) then
        a.ndxBond = true
        over.hits = function() return 2 end
      end
      -- the newer moves that go through a Substitute (move_effects.lua's `through`), and whoever goes through more
      if (key == "INFILTRATOR" or own and own.through) and target ~= user then
        if target.volatile.substitute then c.hidden.doll, target.volatile.substitute = target.volatile.substitute, nil end
        c.hidden.of, target.volatile.shielded = target, nil
        if key == "INFILTRATOR" and not BREAKERS[a.move.id] and against(b, user, target) then
          local state = b:sideOf(target).state
          c.hidden.state = state
          for _, name in ipairs(SCREENS) do c.hidden[name], state[name] = state[name], nil end
        end
      end
      over.before = function()
        local words, id, mon, value = barred(c, a)
        if words then return words, id, mon, value end
        if own and own.before then return own.before(a) end
      end
      if own and own.status then over.status = function() return settled(c, own.status(a)) end end
      return shown
    end
  end)

  wrap(E.Rules, "attack", function(original)
    return function(user, target, move, random, opts)
      if not (hub.on and type(opts) == "table" and opts.battle and opts.battle.sides) then
        return original(user, target, move, random, opts)
      end
      local outer = hub.now
      hub.now = nil
      local words, id, mon, value = original(user, target, move, random, opts)
      local c, b = hub.now, opts.battle
      hub.now = outer
      local rolling = user.volatile.rolling
      if rolling and rolling.away == "water" and ability(user) == "GULP_MISSILE" then
        later(b, function(e) hub.on.R.catches(e, user) end)
      end
      if c then
        local hidden = c.hidden
        if hidden.doll and hidden.of.hp > 0 then hidden.of.volatile.substitute = hidden.of.volatile.substitute or hidden.doll end
        if hidden.state then for _, name in ipairs(SCREENS) do hidden.state[name] = hidden.state[name] or hidden[name] end end
        if c.a.move.type == hub.on.types.ELECTRIC and c.a.move.id ~= CHARGE and not opts.more then c.a.user.volatile.ndxCharged = nil end
        local gone = c.wimp
        -- (one in the wild runs)
        if gone and gone.hp > 0 and not opts.more and not b.ndxThrown and not c.a.user.volatile.pivoting
            and (b:_canPivot(gone) or not b.trainer and not b.double and not b:isAlly(gone)) then
          b.ndxThrown = gone
          b.ndxLeaves = { mon = gone, kind = "eject", move = c.a.move, by = gone == user and target or user }
        end
      end
      return words, id, mon, value
    end
  end)

  -- ------- how hard it hits
  local function facts(a)
    local on, user, target, b = hub.on, a.user, a.target, a.battle
    if a.own or not on or not (b and b.sides) then return nil end
    local q = { id = a.move.id, kind = on.typeNames[a.kind], class = a.special and "special" or "physical",
      contact = a.move.contact, times = a.multiple or 1, power = a.power, user = ability(user), target = ability(target, user),
      ally = keyOfPartner(b, user), guard = target ~= user and keyOfPartner(b, target) or nil, out = {}, weather = a.weather,
      under = terrain(user), below = terrain(target), full = target.hp >= target.maxHp, low = user.hp * 2 <= user.maxHp,
      burned = user.status == "burn", poisoned = Ailments.poisoned(user), fallen = Field.state(user).ndxFallen,
      moved = target.volatile.pending == nil and not a.estimate, fresh = b.turns > 0 and target.volatile.arrived == b.turns,
      added = a.ndxAdded, critical = a.critical }
    for _, mon in ipairs(b:mons()) do
      local key = ability(mon)
      if key then q.out[key] = true end
    end
    return q
  end
  wrap(Abilities, "pinch", function(original)
    return function(a, power)
      power = original(a, power)
      local q = facts(a)
      a.ndxHit = q
      if not q then return power end
      local times = hub.on.R.power(q)
      if a.ndxBond and a.strike == 2 then times = times / 4 end
      if a.ndxDrilled then times = times / 4 end
      if a.user.volatile.ndxCharged and q.kind == "ELECTRIC" and not a.user.volatile.charged then times = times * 2 end
      return times == 1 and power or max(1, floor(power * times))
    end
  end)
  wrap(Abilities, "settles", function(original)
    return function(a, damage)
      damage = original(a, damage)
      local q = hub.on and a.ndxHit
      if not q or damage <= 0 then return damage end
      q.times = a.multiple or 1
      local times = hub.on.R.guard(q)
      return times == 1 and damage or max(1, floor(damage * times))
    end
  end)
  wrap(E.Damage, "critical", function(original)
    return function(a)
      if hub.on and ability(a.user) == "MERCILESS" and Ailments.poisoned(a.target) and not Abilities.noCritical(a) then return true end
      return original(a)
    end
  end)
  -- Disguise and Ice Face: what the hit takes instead
  wrap(E.DSHooks, "damage", function(original)
    return function(b, user, target, move, roll)
      local c = hub.on and b and b.sides and hub.now
      local key = c and c.a and target ~= user and not target.volatile.substitute and ability(target, user)
      local part = key and hub.on.R.soaks(c.e, target, key, c.a.special == false)
      if not part then return original(b, user, target, move, roll) end
      local damage, critical, times = original(b, user, target, move, roll)
      if damage <= 0 then return damage, critical, times end
      c.soaked = key
      return part > 0 and max(1, floor(target.maxHp * part)) or 0, false, 1
    end
  end)
  -- a moment in which the target counts as found out
  local function seen(user, target, ask)
    if not (user and hub.on) or ability(user) ~= "MINDS_EYE" or target.volatile.identified then return ask() end
    target.volatile.identified = true
    local one = ask()
    target.volatile.identified = nil
    return one
  end
  wrap(Abilities, "chance", function(original)
    return function(a, value)
      if not hub.on then return original(a, value) end
      if a.move.category == 2 and a.target ~= a.user and ability(a.target, a.user) == "WONDER_SKIN" then value = min(value, 50) end
      value = seen(a.user, a.target, function() return original(a, value) end)
      if ability(a.user) == "VICTORY_STAR" or keyOfPartner(a.battle, a.user) == "VICTORY_STAR" then value = floor(value * 11 / 10) end
      return value
    end
  end)
  local function low(mon)
    local v = mon.volatile
    return v.rooted or v.ndxGrounded or (Field.over(mon).gravity or 0) > 0 or Types.weighed(mon)
  end
  local function winds(kind, target)
    local strong = Field.over(target).ndxStrong
    return strong and strong.key == "DELTA_STREAM" and Types.is(target, 2) and Types.matchup(kind, 2) > 1
  end
  wrap(Types, "multiplier", function(original)
    return function(kind, target, user)
      if not hub.on then return original(kind, target, user) end
      if kind == 4 and ability(target, user) == "EELEVATE" and not low(target) then return 0 end
      local times = seen(user, target, function() return original(kind, target, user) end)
      return winds(kind, target) and times / 2 or times
    end
  end)
  wrap(Types, "weigh", function(original)
    return function(damage, kind, target, user)
      if not hub.on then return original(damage, kind, target, user) end
      damage = seen(user, target, function() return original(damage, kind, target, user) end)
      return damage > 0 and winds(kind, target) and max(1, floor(damage / 2)) or damage
    end
  end)
  wrap(Field, "grounded", function(original)
    return function(mon) return original(mon) and not (hub.on and newer(mon) == "EELEVATE" and not low(mon)) end
  end)

  -- ------- what it doesn't do
  wrap(Abilities, "takes", function(original)
    return function(a)
      local words, id, mon = original(a)
      if words or not hub.on or a.target == a.user or not E.Carry.aims(a.move) then return words, id, mon end
      local target, c = a.target, hub.now
      local row = c and hub.on.R.drinks(newer(target, a.user), a.move.id, hub.on.typeNames[a.move.type])
      if not row then return end
      local none = typed("It doesn't affect " .. E.called(target) .. "...")
      if row.heal then
        if target.hp >= target.maxHp then return none, { text = none }, target end
        target.hp = min(target.maxHp, target.hp + max(1, floor(target.maxHp / 4)))
        local text = typed(E.called(target) .. " restored HP using its " .. hub.on.R.name[ability(target)] .. "!")
        return text, { text = text }, target
      end
      c.out = {}
      c.e.raise(target, row, true)
      local out = c.out
      c.out = nil
      if #out == 0 then return none, { text = none }, target end
      return Words.several(out)
    end
  end)
  wrap(Ailments, "refusal", function(original)
    return function(mon, kind, user, how, weather)
      local id = original(mon, kind, user, how, weather)
      if not hub.on or mon.hp <= 0 then return id end
      if id == 27 and user and (kind == "poison" or kind == "toxic") and ability(user) == "CORROSION" then
        local first, second = mon.primary, mon.secondary
        mon.primary, mon.secondary = 9, 9
        id = original(mon, kind, user, how, weather)
        mon.primary, mon.secondary = first, second
      end
      if id then return id end
      local by = hub.on.R.shuns(ability(mon, user), keyOfPartner(moving.battle, mon), kind, Types.is(mon, 12), mon.hp * 2 > mon.maxHp)
      return by and (by == ability(mon) and PREVENTED[kind] or 796) or nil
    end
  end)
  wrap(Ailments, "give", function(original)
    return function(a, kind)
      local words, id, mon, value = original(a, kind)
      if words and hub.on and (kind == "poison" or kind == "toxic") and a.target ~= a.user and ability(a.user) == "POISON_PUPPETEER"
          and not Ailments.steady(a.target, a.user) then
        a.say(words, id, mon, value)
        return Ailments.confuse(a, a.target)
      end
      return words, id, mon, value
    end
  end)
  wrap(Abilities, "keepsStat", function(original)
    return function(mon, stat, user)
      local id = original(mon, stat, user)
      if id or not hub.on then return id end
      local by, grass = ability(mon, user), Types.is(mon, 12)
      local own = hub.on.R.keeps(by, keyOfPartner(moving.battle, mon), stat, grass)
      if not own then return nil end
      if own == by and own ~= "FLOWER_VEIL" then return stat == nil and 669 or own == "FULL_METAL_BODY" and 669 or 704 end
      return { text = typed(E.called(mon) .. " is protected by Flower Veil!") }
    end
  end)

  -- ------- after a hit
  wrap(Abilities, "touched", function(original)
    return function(a)
      local c = hub.on and hub.now
      if not c then return original(a) end
      a.say(original(a))
      local user, target, R = a.user, a.target, hub.on.R
      if c.soaked then
        local by = c.soaked
        c.soaked = nil
        R.broken(c.e, target, by)
        -- (the next hits of the same move find what is under it)
        a.multiple = Types.multiplier(a.move.type, target, user)
      end
      if a.damage <= 0 or user == target then return end
      if target.hp > 0 and R and hub.on.illusion and hub.on.illusion.masks[target] then
        later(a.battle, function(e) if e.up(target) then e.unmask(target) end end)
      end
      local q = { id = a.move.id, kind = hub.on.typeNames[a.move.type], class = a.special and "special" or "physical",
        contact = a.move.contact, lost = a.damage, before = target.hp + a.damage, critical = a.critical }
      if q.contact and E.holds(user, "protectivePads") then q.contact = false end
      -- the beak is hot until the Beak Blast goes off
      local waiting = target.volatile.pending
      if q.contact and waiting and waiting.id == BEAK_BLAST and c.e.up(user) then c.e.ail(user, "burn", target) end
      local key, mine = newer(target), newer(user)
      c.me = target
      local fn = key and (target.hp > 0 and R.STRUCK or R.LAST)[key]
      if fn then fn(c.e, target, user, q) end
      c.me = user
      fn = mine and target.hp > 0 and R.LANDED[mine]
      if fn and Abilities.of(target, user) ~= Abilities.SHIELD_DUST and not E.holds(target, "covertCloak") then fn(c.e, user, target, q) end
      fn = mine and target.hp <= 0 and R.FELLS[mine]
      if fn then later(a.battle, function(e) if e.up(user) then fn(e, user) end end) end
      R.struck(c.e, user, a.move.id)
    end
  end)
  wrap(E.Lifecycle, "fainted", function(original)
    return function(b, mon)
      local first = hub.on and b.sides and not mon.ndxFell and b:position(mon)
      local result = original(b, mon)
      if first then
        for _, other in ipairs(b:mons()) do
          local key = other ~= mon and newer(other)
          local fn = key and hub.on.R.FALLEN[key]
          if fn then
            local same = b:isAlly(other) == b:isAlly(mon)
            later(b, function(e) if e.up(other) then fn(e, other, mon, same) end end)
          end
        end
      end
      return result
    end
  end)

  -- a move that Sheer Force made stronger costs nothing, and brings nothing
  wrap(HeldItems, "finish", function(original)
    return function(a, dealt)
      if hub.on and a.move and hub.on.added[a.move.id] and ability(a.user) == "SHEER_FORCE" then return end
      return original(a, dealt)
    end
  end)
  wrap(E.DSHooks, "ballThrown", function(original)
    return function(b, ball, foe, caught, ...)
      if hub.on and b.sides and not caught and not b.ndxFetched then
        b.ndxFetched = true
        later(b, function(e) hub.on.R.fetches(e, ball) end)
      end
      return original(b, ball, foe, caught, ...)
    end
  end)

  -- ------- inside a Dondozo: no choice, no action, no hit and no way out
  wrap(Battle, "_commander", function(original)
    return function(b, slot)
      local at = original(b, slot)
      while at and commanded(b, b:monAt(1, at)) do at = original(b, at) end
      return at
    end
  end)
  wrap(Battle, "_choose", function(original)
    return function(b, slot)
      if slot and b.double and commanded(b, b:monAt(1, slot)) then slot = nil end
      return original(b, slot)
    end
  end)
  wrap(Battle, "_decide", function(original)
    return function(b, mon, taken)
      if commanded(b, mon) then return { user = mon, kind = "ndxCommands" } end
      return original(b, mon, taken)
    end
  end)
  wrap(E.Carry, "hides", function(original)
    return function(a) return a.target ~= a.user and a.battle and commanded(a.battle, a.target) ~= nil or original(a) end
  end)
  wrap(E.Rules, "trappedBy", function(original)
    return function(mon, ...)
      local rider = mon.volatile and mon.volatile.ndxCommander
      if rider and rider.hp > 0 and rider.volatile.ndxCommands == mon then return true end
      return original(mon, ...)
    end
  end)
  wrap(E.Animation, "hidden", function(original)
    return function(b, mon) return commanded(b, mon) ~= nil or original(b, mon) end
  end)

  -- ------- coming out, and whatever happens between two actions
  -- Iron Head, in the battle's own list of moves
  local function arm(b, mon)
    local other = hub.on.arms and hub.on.arms[mon.species]
    for i, move in ipairs(other and mon.moves or {}) do
      if other[move.id] then
        local own = E.Data.move(b.cart, other[move.id], {})
        own.key, own.maxPP = move.key, move.maxPP
        mon.moves[i] = own
      end
    end
  end
  local function strongEnds(b, c)
    local strong = b.field.ndxStrong
    if not strong or c.e.anyone(strong.key) then return end
    b.field.ndxStrong = nil
    if strong.weather and b.weather == strong.weather then b.weather, b.field.weatherTurns = nil, nil end
    c.say(hub.on.R.STRONG[strong.key].ends)
  end
  local function intimidated(c, event, emit)
    local by, foe = event.message.of[1], event.message.of[2]
    local key = ability(foe, by)
    local function undo(to) foe.stages.attack = max(-6, min(6, (foe.stages.attack or 0) + to)) end
    if key == "CONTRARY" or key == "GUARD_DOG" then
      undo(1)
      return shift(c, foe, "attack", key == "GUARD_DOG" and 1 or -1, key ~= "GUARD_DOG" and by or true)
    elseif key == "MIRROR_ARMOR" then
      undo(1)
      return shift(c, foe, "attack", -1, by)
    end
    emit(event)
    hub.moved(c, foe, "attack", -1, by)
    if key == "RATTLED" then shift(c, foe, "speed", 1) end
  end
  -- Protosynthesis and Quark Drive go by the sun and Electric Terrain, or by Booster Energy (held.lua)
  local function spurred(b, c, mon)
    local key, v = newer(mon), mon.volatile
    if v.original then return end
    local on
    if key == "PROTOSYNTHESIS" then on = Field.weather(b) == "sun"
    elseif key == "QUARK_DRIVE" then on = (b.field.ndxTerrain or {}).kind == "ELECTRIC"
    else return end
    local name = hub.on.R.name[key]
    if on and not v.ndxBooster then
      v.ndxBooster, v.ndxSpurred = STAT[c.e.best(mon)], true
      c.say(("The %s activated %s's %s!"):format(key == "PROTOSYNTHESIS" and "harsh sunlight" or "Electric Terrain", E.called(mon), name), mon)
      c.say(E.called(mon) .. "'s " .. statName(c, v.ndxBooster) .. " was heightened!", mon)
    elseif v.ndxSpurred and not on then
      v.ndxBooster, v.ndxSpurred = nil, nil
      c.say(("The effects of %s's %s wore off!"):format(E.called(mon), name), mon)
    end
  end
  local function mimics(b, c, mon)
    local v = mon.volatile
    if mon.ndxTera then return end
    local kind = ability(mon) == "MIMICRY" and b.field.ndxTerrain and TERRAIN_TYPES[b.field.ndxTerrain.kind] or nil
    if kind == v.ndxMimics then return end
    if kind then c.e.become(mon, kind)
    elseif v.born then
      mon.primary, mon.secondary, v.born = v.born[1], v.born[2], nil
      c.say(E.called(mon) .. " returned to its original type!", mon)
    end
    v.ndxMimics = kind
  end
  local function enters(b, c, mon)
    local key, n = ability(mon)
    local v = mon.volatile
    if not key or v.ndxEntered == n then return end
    v.ndxEntered = n
    if n <= CART_LAST then return end
    c.me = mon
    if key == "LIGHT_METAL" or key == "HEAVY_METAL" then
      mon.ndxOwn = mon.ndxOwn or {}
      if mon.ndxOwn.weight == nil then
        mon.ndxOwn.weight, mon.weight = mon.weight, max(1, floor(mon.weight * (key == "LIGHT_METAL" and 0.5 or 2)))
      end
    end
    local fn = key ~= "NEUTRALIZING_GAS" and hub.on.R.ENTRY[key]
    if fn then fn(c.e, mon) end
  end
  wrap(E.Entry, "steps", function(original)
    return function(b)
      local steps = original(b)
      if not hub.on then return steps end
      moving.battle = b
      return coroutine.wrap(function()
        local c = between(b, coroutine.yield, "mon")
        for _, mon in ipairs(b:mons()) do
          if mon.ability == GAS and not mon.volatile.ndxGas and not mon.volatile.suppressed then
            mon.volatile.ndxGas, b.field.ndxGas = true, mon
            hub.on.R.ENTRY.NEUTRALIZING_GAS(c.e, mon)
          end
        end
        local waiting = b.ndxLater
        b.ndxLater = nil
        for _, fn in ipairs(waiting or {}) do fn(c.e) end
        strongEnds(b, c)
        if b.field.ndxStrong then
          -- the weather of a cartridge ability doesn't come over a strong one
          for _, mon in ipairs(b:mons()) do
            if Abilities.bring[mon.ability] then
              mon.volatile.known = mon.volatile.known or {}
              mon.volatile.known.weather = true
            end
          end
        end
        while true do
          local event = steps()
          if not event then break end
          local message = event.message
          if type(message) == "table" and message.id == 662 then intimidated(c, event, coroutine.yield) else coroutine.yield(event) end
        end
        local order = #b:mons() > 1 and b:_bySpeed() or b:mons()
        for _, mon in ipairs(order) do
          if mon.hp > 0 and b:position(mon) then
            hub.on.R.comes(c.e, mon)
            enters(b, c, mon)
          end
        end
        for _, mon in ipairs(order) do
          if mon.hp > 0 and b:position(mon) then
            arm(b, mon)
            if ability(mon) ~= "ILLUSION" then c.e.unmask(mon) end
            if b.double then hub.on.R.commands(c.e, mon) end
            spurred(b, c, mon)
            mimics(b, c, mon)
            HeldItems.look(c.like(), mon)
          end
        end
        -- Stance Change comes ahead of the move, if nothing may keep it from being used
        local action = b.actions and b.actions[1]
        local user = action and action.move and not action.kind and action.user
        local v = user and user.volatile
        if user and user.hp > 0 and b:position(user) and (not user.status or user.status == "burn" or Ailments.poisoned(user))
            and not (v.flinch or v.infatuated or (v.confused or 0) > 0) then
          hub.on.R.readies(c.e, user, action.move.id, action.move.category == 2)
        end
      end)
    end
  end)
  wrap(E.Residual, "steps", function(original)
    return function(b)
      local steps = original(b)
      if not hub.on then return steps end
      return coroutine.wrap(function()
        while true do
          local event = steps()
          if not event then break end
          coroutine.yield(event)
        end
        local c = between(b, coroutine.yield, "user")
        for _, mon in ipairs(b:_bySpeed()) do
          local key = mon.hp > 0 and newer(mon)
          if key and hub.on.R.ENDS[key] then hub.on.R.ENDS[key](c.e, mon) end
        end
      end)
    end
  end)
  -- a stat that something on the ground has just lowered: what is said of it, if not that
  function E.turned(b, mon, stat, by)
    if not hub.on then return nil end
    local key = ability(mon)
    if key == "CONTRARY" then
      mon.stages[stat] = max(-6, min(6, (mon.stages[stat] or 0) - 2 * by))
      return "rose"
    elseif key == "DEFIANT" or key == "COMPETITIVE" then
      later(b, function(e) if e.up(mon) then e.raise(mon, { [key == "DEFIANT" and "attack" or "spAtk"] = 2 }, true) end end)
    end
  end

  -- ------- leaving
  wrap(Battle, "_leave", function(original)
    return function(b, mon)
      if hub.on and mon.hp > 0 and newer(mon) == "REGENERATOR" then
        mon.hp = min(mon.maxHp, mon.hp + floor(mon.maxHp / 3))
        local side, slot = b:position(mon)
        local kept = side == 1 and b:recordAt(1, slot)
        if kept then kept.hp = mon.hp end
      end
      if hub.on and b:position(mon) then hub.on.R.leaves(between(b, function() end, "mon").e, mon) end
      return original(b, mon)
    end
  end)

  -- ------- the order, and whom it hits
  wrap(E.Order, "speed", function(original)
    return function(b, mon)
      local speed = original(b, mon)
      local key = hub.on and newer(mon)
      if not key then return speed end
      return floor(speed * hub.on.R.speed(key, Field.weather(b), (Field.over(mon).ndxTerrain or {}).kind, {}))
    end
  end)
  -- the move with the priority its user's ability gives it. In between two steps: first or last among its like.
  local function hastened(b, mon, move)
    if not hub.on or not move or not move.key or mon.volatile.rolling then return move end
    local key = newer(mon)
    if not key then return move end
    local status = move.category == 2
    local by = hub.on.R.priority(key, move.id, hub.on.typeNames[move.type], status, mon.hp >= mon.maxHp)
    if key == "MYCELIUM_MIGHT" and status then by = -0.1
    elseif key == "QUICK_DRAW" and not status and b.random(100) <= 30 then by = 0.1 end
    if by == 0 then return move end
    return setmetatable({ priority = (move.priority or 0) + by, ndxPrank = key == "PRANKSTER" or nil }, { __index = move })
  end
  wrap(Battle, "_act", function(original)
    return function(b, move, target) return original(b, hastened(b, b.ally, move), target) end
  end)
  wrap(Battle, "_decide", function(original)
    return function(b, mon, taken)
      local action = original(b, mon, taken)
      if action and not action.kind then action.move = hastened(b, mon, action.move) end
      return action
    end
  end)
  hub.hastened = hastened
  wrap(Battle, "_resolveTarget", function(original)
    return function(b, user, move, preferred, meant, called)
      local key = hub.on and newer(user)
      if (key == "STALWART" or key == "PROPELLER_TAIL") and preferred and preferred.hp > 0 and preferred ~= user
          and b:position(preferred) and (move.target or 0) == 0 then return preferred end
      -- Rage Powder draws nobody that powder does nothing to
      local powdered = {}
      if hub.on and (key == "OVERCOAT" or Types.is(user, hub.on.types.GRASS) or E.holds(user, "safetyGoggles")) then
        for _, foe in ipairs(b:mons(b:isAlly(user) and 2 or 1)) do
          local v = foe.volatile
          if v.followed and v.ndxRage == b.turns then powdered[#powdered + 1], v.followed = v, nil end
        end
      end
      local one = original(b, user, move, preferred, meant, called)
      for _, v in ipairs(powdered) do v.followed = true end
      return one
    end
  end)
  wrap(Abilities, "draws", function(original)
    return function(b, user, target, move)
      if hub.on then
        local key = ability(user)
        if key == "STALWART" or key == "PROPELLER_TAIL" or hub.on.R.BREAKS[key] then return nil end
      end
      return original(b, user, target, move)
    end
  end)
  wrap(E.Choice, "blocked", function(original)
    return function(mon, move)
      local id = original(mon, move)
      if id or not hub.on then return id end
      local first = mon.volatile.ndxFirst
      return first and move.key and move.key ~= first and ability(mon) == "GORILLA_TACTICS" and 609 or nil
    end
  end)
  -- Dancer: the same move once more, by whoever has it
  wrap(Battle, "_attack", function(original)
    return function(b, user, target, move, action)
      local one, other = original(b, user, target, move, action)
      if not hub.on or action and (action.ndxDance or action.spreadFollowup or action.again) or not hub.on.R.flag("dance", move.id)
          or b.outcome == 796 or b.outcome == false or b.refusal then return one, other end
      for _, mon in ipairs(b:_bySpeed()) do
        if mon ~= user and newer(mon) == "DANCER" and not mon.volatile.rolling then
          local at = target ~= user and (b:isAlly(mon) == b:isAlly(user) and target or user) or nil
          table.insert(b.actions, 1, { user = mon, move = move, target = at, meant = true, alreadySpent = true, skipDisobey = true,
            fromMetronome = true, ndxDance = true })
        end
      end
      return one, other
    end
  end)

  -- ------- weather and what is held
  local SHELTERED = { sand = { SAND_RUSH = true, SAND_FORCE = true, OVERCOAT = true }, hail = { SLUSH_RUSH = true, OVERCOAT = true, ICE_FACE = true } }
  wrap(Field, "exposure", function(original)
    return function(mon, weather)
      local key = hub.on and newer(mon)
      if key and SHELTERED[weather] and SHELTERED[weather][key] then return 0 end
      local change, why = original(mon, weather)
      -- snow (battle_rules.lua) hurts nobody
      if hub.on and why == "weather" and weather == "hail" and Field.over(mon).ndxSnow then return 0 end
      return change, why
    end
  end)
  local function berry(id)
    if not id then return false end
    local base = E.ItemList.base(id)
    return base and base >= 149 and base <= 212 or hub.on.berry(id)
  end
  wrap(HeldItems, "look", function(original)
    return function(a, mon)
      if not hub.on or not mon.holds then return original(a, mon) end
      local id, b = mon.holds.id, a.battle
      if not berry(id) or not (b and b.sides and b:position(mon)) then return original(a, mon) end
      for _, foe in ipairs(b:mons(b:isAlly(mon) and 2 or 1)) do
        local key = newer(foe)
        if key == "UNNERVE" or key == "AS_ONE_GLASTRIER" or key == "AS_ONE_SPECTRIER" then return false end
      end
      return original(a, mon)
    end
  end)
  wrap(HeldItems, "feel", function(original)
    return function(a, mon, id, kind, amount, how)
      local b = a.battle
      if not hub.on or not (b and b.sides) or not berry(id) then return original(a, mon, id, kind, amount, how) end
      local key = newer(mon)
      if key == "RIPEN" and kind and amount then
        if kind == 7 or kind == 10 then amount = amount * 2
        elseif kind >= 11 and kind <= 15 then amount = max(1, floor(amount / 2)) end
      end
      local said = original(a, mon, id, kind, amount, how)
      if key == "RIPEN" and said and kind and kind >= 16 and kind <= 20 then original(a, mon, id, kind, amount, how) end
      if said and mon.hp > 0 then
        b.ndxAteLast = b.ndxAteLast or setmetatable({}, { __mode = "k" })
        b.ndxAteLast[record(b, mon)] = id
        if key == "CUD_CHEW" and how then mon.volatile.ndxChew = { id = id, at = b.turns } end
        if key == "CHEEK_POUCH" and mon.hp < mon.maxHp then
          mon.hp = min(mon.maxHp, mon.hp + max(1, floor(mon.maxHp / 3)))
          local text = typed(E.called(mon) .. "'s Cheek Pouch restored its HP!")
          a.say(text, { text = text }, mon)
        end
      end
      return said
    end
  end)
  wrap(Holding, "spend", function(original)
    return function(cart, b, mon)
      local id = original(cart, b, mon)
      local other = hub.on and id and partner(b, mon)
      if other and newer(other) == "SYMBIOSIS" then
        later(b, function(e)
          local theirs = Holding.of(b, other)
          if not theirs or Holding.of(b, mon) or not e.up(mon) or not e.up(other) or Holding.fixed(other, theirs) then return end
          Holding.take(cart, b, other)
          Holding.give(cart, b, mon, theirs)
          e.tell(E.called(other) .. " passed its " .. Holding.name(cart, theirs) .. " to " .. E.called(mon) .. "!", mon)
        end)
      end
      return id
    end
  end)

  function hub.begin(on)
    GAS = on.R.number.NEUTRALIZING_GAS
    BREAKING = { [Abilities.MOLD_BREAKER] = true, [on.R.number.TERAVOLT] = true, [on.R.number.TURBOBLAZE] = true }
  end
end

-- E: battle_rules.lua's engine. on: R (ability_rules.lua), own(species) -> { first, second } of a species of
-- ours, types (name -> number), typeNames (the other way), effects (move_effects.lua), added (moves with an
-- added effect), reflects (those Magic Bounce sends back), berry(item); later: shapes (R.shapes) and turn
-- (forms.lua's `become`), arms (R.arms), riders (R.riders), dondozo (its species' number), illusion (illusion.lua's). Returns the function that ends it.
function A.install(E, on, Battle)
  local hub = E.Abilities.__ndxAbilities
  if not hub then
    hub = {}
    E.Abilities.__ndxAbilities = hub
    build(hub, E, Battle)
    hub.turned = E.turned
  end
  E.turned = hub.turned
  hub.begin(on)
  hub.on, hub.now = on, nil
  return function() if hub.on == on then hub.on, hub.now = nil, nil end end
end

-- The moves with an effect that Sheer Force takes away, by number. rows: data/gen12/api/moves.lua, flags:
-- data/move_flags.lua
function A.added(rows, flags)
  local out = {}
  for _, row in ipairs(rows) do if flags.secondary[row.strippedId or ""] then out[row.n] = true end end
  return out
end

-- those with a flag, by number
function A.flagged(rows, flag)
  local out = {}
  for _, row in ipairs(rows) do
    for _, name in ipairs(row.flags or {}) do if name == flag then out[row.n] = true end end
  end
  return out
end

-- names and descriptions, in the cartridge's own banks
function A.words(cart, R, banks, last, wrap, width)
  cart.words = cart.words or {}
  for _, bank in ipairs(banks) do cart.words[bank] = cart.words[bank] or {} end
  for n, key in pairs(R.key) do
    if n > last then
      cart.words[banks[1]][n] = R.name[key]
      -- the older games write types and stats in capitals
      local text = tostring(R.text[key] or ""):gsub("'", "’"):gsub("SP%.", "Sp.")
        :gsub("%u%u%u+", function(word) return word:sub(1, 1) .. word:sub(2):lower() end)
      local lines = wrap(text, width)
      cart.words[banks[2]][n] = table.concat(lines, "\n", 1, min(#lines, 2))
    end
  end
end

return A
