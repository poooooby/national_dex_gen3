-- The HeartGold / SoulSilver battle with the newer moves in it: hands src/gen4/move_effects.lua's
-- entries to the engine, and has terrains, rooms, shields and the like count where the engine asks.
--
-- The wraps are on modules that outlive a session, so they are put in once and ask `hub.on`, set only
-- while a session with this mod is open. With nothing of ours in play each one answers as the engine.
local BattleRules = {}
local floor, max = math.floor, math.max

-- The engine as move_effects.lua wants it. slotOf(id) -> species number, fairy: the type's number.
function BattleRules.engine(require, slotOf, fairy)
  local function battle(name) return require("src.core.game4.battle." .. name) end
  local E = { slotOf = slotOf, FAIRY = fairy, Change = battle("Change") }
  for _, name in ipairs({ "Abilities", "Ailments", "Carry", "Choice", "Damage", "Effects", "Entry", "Field",
      "HeldItems", "Holding", "Animation", "Moves", "Order", "Report", "Residual", "Rules", "Stats", "Types", "Wards", "Words" }) do
    E[name] = battle(name)
  end
  E.Data, E.Lifecycle = battle("Data"), require("src.core.game4.Lifecycle")
  E.ItemList, E.DSHooks = require("src.core.game4.ItemList"), require("src.mods.DSHooks")
  local plain = E.Effects.__ndxPlain or E.Effects.of
  function E.native(number) return assert(plain({ effect = number }), "no effect " .. number) end
  function E.message(cart, bank, line) return E.Data.message(cart, bank, line) end
  -- What a Pokemon went through counts for the whole battle, also after it was called back.
  local function record(b, mon)
    local party, index = b:partyOf(mon)
    return party and index and party[index] or mon
  end
  local function tally(key)
    return function(b, mon) return b and b[key] and b[key][record(b, mon)] or 0 end,
      function(b, mon)
        b[key] = b[key] or setmetatable({}, { __mode = "k" })
        local who = record(b, mon)
        b[key][who] = (b[key][who] or 0) + 1
      end
  end
  E.hitsTaken, E.countHit = tally("ndxHits")
  E.berriesEaten, E.countBerry = tally("ndxAte")
  -- "The foe's" or "The wild" goes before a name of theirs, as in the cartridge's lines
  local BEFORE = { [0] = "", "The wild ", "The foe’s " }
  function E.called(mon)
    local hub = E.Rules.__ndxMoves
    local b = hub and hub.battle
    return (b and b:position(mon) and BEFORE[b:side(mon)] or "") .. mon.name
  end
  return E
end

local Rules -- hands some of the others' functions on under names of its own
local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("the engine has no " .. name, 0) end
  local ours = build(original)
  module[name] = ours
  for key, value in pairs(Rules) do if value == original then Rules[key] = ours end end
end

local QUAKES = { [89] = true, [222] = true, [523] = true }
-- Snow is the cartridge's hail with field.ndxSnow beside it. What the end of a turn says of it, by the line of hail
local SNOW = { [811] = "Snow continues to fall.", [812] = "The snow stopped." }
-- any other weather ends it, and so does the hail an ability brings, which has no number of turns
local function melts(b)
  if b.field.ndxSnow and (b.weather ~= "hail" or not b.field.weatherTurns) then b.field.ndxSnow = nil end
end

local function build(hub, E)
  Rules = E.Rules
  local Abilities, Field, Types, Holding = E.Abilities, E.Field, E.Types, E.Holding
  local function M() return hub.on and hub.on.effects end
  local function ground(mon)
    local t = hub.on and Field.over(mon).ndxTerrain
    return t and Field.grounded(mon) and t.kind or nil
  end
  local function matchup(kind, t) return E.DSHooks.matchup(kind, t) or Types.matchup(kind, t) end

  -- an attack that reaches both foes for some
  wrap(require("src.core.game4.battle.Battle"), "_useMove", function(original)
    return function(self, action)
      local move = action.move
      local entry = hub.on and self.double and move and not action.resolvedSpread and hub.on.entries[move.id]
      if entry and entry.wide and move.target ~= 4 and entry.wide(action.user) then
        local own = {}
        for key, value in pairs(move) do own[key] = value end
        own.target, action.move = 4, own
      end
      return original(self, action)
    end
  end)

  -- which entry a move has
  E.Effects.__ndxPlain = E.Effects.of
  wrap(E.Effects, "of", function(original)
    return function(move)
      local on = hub.on
      return on and move and on.entries[move.id] or original(move)
    end
  end)

  -- ------- before a move
  wrap(E.Rules, "attack", function(original)
    return function(user, target, move, random, opts)
      if not hub.on then return original(user, target, move, random, opts) end
      -- nobody is ahead of a Z-Move with Me First
      if move.id == 382 and target.volatile.pending and target.volatile.pending.ndxBase then target.volatile.pending = nil end
      hub.typing, hub.breaking = nil, nil
      if type(opts) == "table" and opts.battle then hub.battle = opts.battle end
      local words, id, mon, value = original(user, target, move, random, opts)
      hub.typing, hub.breaking = nil, nil
      -- "It doesn't affect ..." is a failure too, for a Stomping Tantrum
      if (type(id) == "table" and id.id or id) == 27 and type(opts) == "table" and opts.battle then
        user.volatile.ndxFailed = opts.battle.turns
      end
      return words, id, mon, value
    end
  end)

  -- What keeps this one move off, asked where the engine asks about Protect: the words, or nothing.
  local function barred(a, on)
    local user, target, move = a.user, a.target, a.move
    local b = a.battle
    if not b then return end
    local now = b.turns
    if move.type == 10 and user.volatile.ndxPowder == now then
      if Abilities.of(user) ~= Abilities.MAGIC_GUARD then user.hp = max(0, user.hp - max(1, floor(user.maxHp / 4))) end
      return "When the flame touched the powder on the Pokémon, it exploded!", user
    end
    if target == user or a.effect and a.effect.lifts then return end
    if (move.priority or 0) >= 1 and ground(target) == "PSYCHIC" and b:isAlly(user) ~= b:isAlly(target) then
      return E.called(target) .. " surrounds itself with psychic terrain!", target
    end
    local guard = b:sideOf(target).state.ndxGuard
    if guard and guard.turn == now and b:isAlly(user) ~= b:isAlly(target) then
      for name, stops in pairs(on.effects.GUARDS) do
        -- (a Crafty Shield also stops what goes through Protect)
        if guard[name] and (move.protectable or name == "CRAFTY_SHIELD" and E.Carry.aims(move)) and stops(move) then
          return E.called(target) .. " was protected by its team!", target
        end
      end
    end
  end

  wrap(E.Carry, "divert", function(original)
    return function(a)
      local shown = original(a)
      local on = hub.on
      if not on then return shown end
      local now = a.battle and a.battle.turns or 0
      local kind = a.user.volatile.ndxElectrified == now and 13
        or a.move.type == 0 and a.battle and a.battle.field.ndxDeluge == now and 13
      if kind and a.move.key and a.move.type ~= kind then a.move = setmetatable({ type = kind }, { __index = a.move }) end
      local own = a.effect
      local shield = a.target.volatile.ndxShield
      shield = shield and shield.turn == now and a.target.volatile.protected and a.target ~= a.user
        and a.move.protectable and not (own and own.lifts) and on.effects.SHIELDS[shield.kind]
      local over = {
        before = function()
          if own and own.before then
            local words, id, mon, value = own.before(a)
            if words then return words, id, mon, value end
          end
          local words, about = barred(a, on)
          if words then return on.effects.refuse(a, words, about) end
        end,
      }
      if shield and shield.attacks and a.move.category == 2 then over.lifts = true
      elseif shield then
        over.miss = function()
          if own and own.miss then own.miss(a) end
          on.effects.punish(a, shield)
        end
      end
      a.effect = setmetatable(over, { __index = own })
      if own and own.typed then hub.typing = a end
      if own and own.breaks then hub.breaking = a.user end
      return shown
    end
  end)

  wrap(E.Carry, "struck", function(original)
    return function(a, lost)
      if hub.on and lost > 0 and a.battle and a.target ~= a.user then E.countHit(a.battle, a.target) end
      return original(a, lost)
    end
  end)
  wrap(E.Carry, "used", function(original)
    return function(b, user, target, move, failed)
      if hub.on and b then
        -- (stopped by its target's Protect it hasn't failed)
        local stopped = target ~= user and target.volatile.protected and move.protectable
        user.volatile.ndxFailed = failed and not stopped and b.turns or nil
      end
      original(b, user, target, move, failed)
      -- after a Z-Move Sketch sees the move it came from, and Copycat fails as after a Copycat
      if hub.on and move.ndxBase then
        user.volatile.shown = move.ndxBase
        if b and b.field then b.field.lastUsed = 383 end
      end
    end
  end)
  -- the end of a move that throws its target out: the battle has cleared what Roar left by now
  wrap(E.Report, "pages", function(original)
    return function(b, texts)
      local thrown = hub.on and b.ndxThrown
      if thrown then
        b.ndxThrown = nil
        if thrown.hp > 0 and b:position(thrown) then b.forced = b:_reserve(thrown) end
      end
      return original(b, texts)
    end
  end)

  -- ------- types and abilities
  local function factor(kind, target, user)
    local volatile, times = target.volatile, 1
    if volatile.ndxType3 then times = matchup(kind, volatile.ndxType3) end
    if volatile.ndxTar and kind == 10 then times = times * 2 end
    local a = hub.typing
    if a and a.target == target and a.user == user and a.move.type == kind then times = times * a.effect.typed(a) end
    return times
  end
  -- Smack Down: the ground reaches it, as it does one with roots
  local function rooted(original, kind, target, ...)
    local volatile = target.volatile
    if kind ~= 4 or not volatile.ndxGrounded or volatile.rooted then return original(...) end
    volatile.rooted = true
    local result = original(...)
    volatile.rooted = nil
    return result
  end
  wrap(Types, "multiplier", function(original)
    return function(kind, target, user)
      if not hub.on then return original(kind, target, user) end
      local times = rooted(original, kind, target, kind, target, user)
      return times == 0 and 0 or times * factor(kind, target, user)
    end
  end)
  wrap(Types, "weigh", function(original)
    return function(damage, kind, target, user)
      if not hub.on then return original(damage, kind, target, user) end
      damage = rooted(original, kind, target, damage, kind, target, user)
      local times = damage > 0 and factor(kind, target, user) or 1
      return times == 1 and damage or max(1, floor(damage * times))
    end
  end)
  wrap(Abilities, "of", function(original)
    return function(mon, attacker)
      if attacker and attacker == hub.breaking and hub.on and mon ~= attacker then
        local own = attacker.ability
        attacker.ability = Abilities.MOLD_BREAKER
        local ability = original(mon, attacker)
        attacker.ability = own
        return ability
      end
      return original(mon, attacker)
    end
  end)
  wrap(Abilities, "deaf", function(original)
    return function(mon, move, user)
      return original(mon, move, user)
        or hub.on ~= nil and hub.on.sound[move.id] == true and Abilities.of(mon, user) == Abilities.SOUNDPROOF
    end
  end)
  wrap(Abilities, "certain", function(original)
    return function(a)
      if original(a) then return true end
      if not hub.on then return false end
      local volatile = a.target.volatile
      if a.target == a.user or a.move.effect == 38 then return false end
      return volatile.ndxLifted ~= nil or (volatile.ndxOpen or -1) >= (a.battle and a.battle.turns or 0)
    end
  end)
  wrap(Abilities, "stage", function(original)
    return function(a, mon, stat)
      local own = hub.on and a.effect and a.effect.stage
      if own then return own(a, mon, stat, original) end
      return original(a, mon, stat)
    end
  end)
  wrap(Abilities, "left", function(original)
    return function(mon)
      for stat, value in pairs(mon.ndxOwn or {}) do mon[stat] = value end
      mon.ndxOwn = nil
      return original(mon)
    end
  end)

  -- ------- damage
  wrap(E.Damage, "basis", function(original)
    return function(a)
      original(a)
      if not hub.on then return end
      if Field.over(a.target).ndxWonderRoom then a.defense = a.target[a.special and "defense" or "specialDefense"] end
      if a.effect and a.effect.basis then a.effect.basis(a) end
      -- snow: the Defense of Ice types, also against what goes by it with a special attack
      if a.weather == "hail" and Field.over(a.target).ndxSnow and (not a.special or a.effect and a.effect.onDefense)
          and Types.is(a.target, 15) then
        a.defense = floor(a.defense * 3 / 2)
      end
    end
  end)
  wrap(E.Damage, "critical", function(original)
    return function(a)
      local focus = hub.on and a.user.volatile.ndxFocus
      if focus and a.battle and focus == a.battle.turns and not Abilities.noCritical(a) then return true end
      return original(a)
    end
  end)
  wrap(Field, "damage", function(original)
    return function(a, base)
      base = original(a, base)
      local on = hub.on
      if not on or a.own then return base end
      local user, target, state = a.user, a.target, Field.state(a.target)
      if state.ndxVeil and not a.critical and (state[a.special and "lightScreen" or "reflect"] or 0) <= 0 then
        base = a.battle and a.battle:_partner(target) and floor(base * 2 / 3) or floor(base / 2)
      end
      local under = ground(user)
      local row = under and on.effects.TERRAINS[under]
      if row and row.boosts and row.type == a.kind then base = floor(base * 13 / 10) end
      local below = ground(target)
      if below == "MISTY" and a.kind == 16 or below == "GRASSY" and QUAKES[a.move.id] then base = floor(base / 2) end
      if a.effect and a.effect.scale and a.multiple then base = floor(base * a.effect.scale(a)) end
      if a.battle and (target.volatile.ndxOpen or -1) >= a.battle.turns then base = base * 2 end
      return base
    end
  end)

  -- ------- the ground, the rooms, what can be chosen
  wrap(Field, "grounded", function(original)
    return function(mon) return hub.on ~= nil and mon.volatile.ndxGrounded == true or original(mon) end
  end)
  wrap(E.Ailments, "refusal", function(original)
    return function(mon, kind, user, how, weather)
      local below = ground(mon)
      if below == "MISTY" or below == "ELECTRIC" and kind == "sleep" then return 796 end
      return original(mon, kind, user, how, weather)
    end
  end)
  wrap(E.Ailments, "steady", function(original)
    return function(mon, user, how) return original(mon, user, how) or ground(mon) == "MISTY" and 796 or nil end
  end)
  wrap(Holding, "able", function(original)
    return function(mon)
      if hub.on and Field.over(mon).ndxMagicRoom then return false end
      return original(mon)
    end
  end)
  wrap(E.HeldItems, "feel", function(original)
    return function(a, mon, id, ...)
      if hub.on and a.battle and id and id >= 149 and id <= 212 then E.countBerry(a.battle, mon) end
      return original(a, mon, id, ...)
    end
  end)
  wrap(E.Rules, "trappedBy", function(original)
    return function(mon, foes, flee)
      if hub.on and Field.over(mon).ndxLock and not Types.is(mon, 7) then return true end
      return original(mon, foes, flee)
    end
  end)
  local function silenced(mon, move)
    local on = hub.on
    return on and mon.volatile.ndxMute and (on.sound[move.id] or on.cartSound[move.id]) and 609 or nil
  end
  wrap(E.Choice, "blocked", function(original)
    return function(mon, move)
      local on = hub.on
      return silenced(mon, move) or on and on.tiring[move.id] and mon.volatile.shown == move.id and 609
        or original(mon, move)
    end
  end)
  wrap(E.Choice, "prevented", function(original)
    return function(mon, move) return silenced(mon, move) or original(mon, move) end
  end)
  wrap(E.Lifecycle, "fainted", function(original)
    return function(b, mon)
      if hub.on and b.sides and not mon.ndxFell and b:position(mon) then
        local state = b:sideOf(mon).state
        mon.ndxFell = true
        state.ndxFell, state.ndxFallen = b.turns, (state.ndxFallen or 0) + 1
      end
      return original(b, mon)
    end
  end)

  -- a line made of names: "The foe's Lapras" in the middle of it is "the foe's Lapras"
  wrap(require("src.core.game4.battle.Battle"), "_display", function(original)
    return function(b, words, ...)
      if hub.on and type(words) == "string" and words:find("The ", 2, true) then
        words = words:gsub("([^%.!%?\n\f\r]%s)The (foe)", "%1the %2"):gsub("([^%.!%?\n\f\r]%s)The (wild )", "%1the %2")
      end
      return original(b, words, ...)
    end
  end)

  -- ------- Ally Switch
  local function trade(b, side)
    local mons, slots = b.allies, b.activeSlots
    if side == 2 then mons, slots = b.foes, b.enemySlots end
    mons[1], mons[2], slots[1], slots[2] = mons[2], mons[1], slots[2], slots[1]
    -- who shares in a foe's Exp. goes with it
    local shares = side == 2 and b.foeParticipants
    if shares then shares[1], shares[2] = shares[2], shares[1] end
    local list = b.lineups and b.lineups[side] and b.lineups[side][1]
    if list and list[2] then list[1], list[2] = list[2], list[1] end
    b:_syncActive()
  end
  wrap(require("src.core.game4.battle.Battle"), "_casualties", function(original)
    return function(b, after)
      local side = b.ndxPlaces
      b.ndxPlaces = nil
      if side and hub.on then trade(b, side) end
      return original(b, after)
    end
  end)

  -- ------- coming out, and the end of a turn
  wrap(E.Entry, "arrive", function(original)
    return function(b, mon)
      if hub.on then
        mon.volatile.ndxLands, mon.ndxFell = true, nil
        local side, slot = b:position(mon)
        local state = side and b.sides[side].state
        if state and state.ndxDoll and state.ndxDoll.slot == slot then
          mon.volatile.substitute, state.ndxDoll = state.ndxDoll.hp, nil
        end
      end
      return original(b, mon)
    end
  end)
  wrap(E.Entry, "steps", function(original)
    return function(b)
      local steps = original(b)
      if not hub.on then return steps end
      local mons, at, over = b:mons(), 0, false
      return function()
        while at < #mons do
          at = at + 1
          local mon = mons[at]
          if mon.volatile.ndxLands then
            mon.volatile.ndxLands = nil
            if b:sideOf(mon).state.ndxWeb and Field.grounded(mon) and E.Stats.boost(mon, "speed", -1) then
              local way = E.turned and E.turned(b, mon, "speed", -1) or "fell" -- abilities.lua
              local text = E.called(mon) .. " was caught in a sticky web! Its Speed " .. way .. "!"
              return { words = text, message = { text = text }, mon = mon, old = mon.hp }
            end
          end
        end
        if over then return nil end
        local event = steps()
        over = event == nil
        melts(b)
        return event
      end
    end
  end)
  wrap(E.Residual, "steps", function(original)
    return function(b)
      local steps = original(b)
      if not hub.on then return steps end
      local later
      return function()
        if not later then
          local event = steps()
          if event then
            local said = b.field.ndxSnow and type(event.message) == "table" and SNOW[event.message.id]
            if said then event.message = { id = event.message.id, text = said } end
            return event
          end
          melts(b)
          later = coroutine.wrap(function() BattleRules.turnEnds(b, E, M(), ground) end)
        end
        if later == true then return nil end
        local event = later()
        if not event then later = true end
        return event
      end
    end
  end)
end

-- What of ours happens when a turn is over. Yields an event for each, as the engine's Residual does.
function BattleRules.turnEnds(b, E, effects, ground)
  local field, now = b.field, b.turns
  local function tell(text, mon, old)
    text = text:gsub("'", "’")
    coroutine.yield({ words = text, message = { text = text }, user = mon, old = old })
  end
  local function part(mon, n) return max(1, floor(mon.maxHp / n)) end
  local function lose(mon, amount, text)
    if E.Abilities.of(mon) == E.Abilities.MAGIC_GUARD then return end
    local old = mon.hp
    mon.hp = max(0, old - amount)
    tell(text, mon, old)
  end
  local function drop(mon, stats)
    for _, row in ipairs(stats) do
      if mon.hp > 0 and E.Stats.boost(mon, row[1], -1) then
        tell(E.called(mon) .. "'s " .. row[2] .. " fell!", mon, mon.hp)
      end
    end
  end
  for _, mon in ipairs(b:_bySpeed()) do
    local v = mon.volatile
    if mon.hp > 0 and ground(mon) == "GRASSY" and mon.hp < mon.maxHp and not v.healBlock then
      local old = mon.hp
      mon.hp = math.min(mon.maxHp, old + part(mon, 16))
      tell(E.called(mon) .. " restored a little HP from the grass.", mon, old)
    end
    if mon.hp > 0 and v.ndxSalt then
      local weak = E.Types.is(mon, 11) or E.Types.is(mon, 8)
      lose(mon, part(mon, weak and 4 or 8), E.called(mon) .. " is being hurt by Salt Cure!")
    end
    if v.ndxOcto then
      if v.ndxOcto.hp > 0 and b:position(v.ndxOcto) then drop(mon, { { "defense", "Defense" }, { "specialDefense", "Sp. Def" } })
      else v.ndxOcto = nil end
    end
    if v.ndxSyrup then
      drop(mon, { { "speed", "Speed" } })
      v.ndxSyrup = v.ndxSyrup > 1 and v.ndxSyrup - 1 or nil
    end
    if v.ndxLifted then
      v.ndxLifted = v.ndxLifted > 1 and v.ndxLifted - 1 or nil
      if not v.ndxLifted then
        v.risen = nil
        tell(E.called(mon) .. " was freed from the telekinesis!", mon, mon.hp)
      end
    end
    if v.ndxMute and v.ndxMute <= now then v.ndxMute = nil end
  end
  for side = 1, 2 do
    local state = b.sides[side].state
    if state.ndxVeil then
      state.ndxVeil = state.ndxVeil > 1 and state.ndxVeil - 1 or nil
      if not state.ndxVeil then tell((side == 1 and "Your team's" or "The foe's") .. " Aurora Veil wore off!") end
    end
  end
  if field.ndxLock and field.ndxLock <= now then field.ndxLock = nil end
  local terrain = field.ndxTerrain
  if terrain then
    terrain.turns = terrain.turns - 1
    if terrain.turns <= 0 then
      field.ndxTerrain = nil
      tell(effects.TERRAINS[terrain.kind].off)
    end
  end
  for _, key in ipairs({ "ndxMagicRoom", "ndxWonderRoom" }) do
    if field[key] then
      field[key] = field[key] > 1 and field[key] - 1 or nil
      if not field[key] then tell(effects.ROOMS[key][2]) end
    end
  end
end

-- on: entries[move number], effects (move_effects.lua), sound / cartSound / tiring (sets of move
-- numbers). Returns the function that ends it.
function BattleRules.install(E, on)
  local hub = E.Rules.__ndxMoves
  if not hub then
    hub = {}
    E.Rules.__ndxMoves = hub
    build(hub, E)
  end
  hub.on, hub.battle = on, nil
  for n in pairs(on.uncalled or {}) do E.Moves.noMetronome[n] = true end
  for n in pairs(on.uncopied or {}) do E.Moves.noMimic[n] = true end
  return function()
    if hub.on ~= on then return end
    hub.on, hub.battle, hub.typing, hub.breaking = nil, nil, nil, nil
    for n in pairs(on.uncalled or {}) do E.Moves.noMetronome[n] = nil end
    for n in pairs(on.uncopied or {}) do E.Moves.noMimic[n] = nil end
  end
end

return BattleRules
