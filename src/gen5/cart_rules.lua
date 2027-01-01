-- What the cartridge's own moves (cart_moves.lua) and held items (cart_items.lua) need of a Black / White battle:
-- what is asked of it (CartRules.extend, on battle_rules.lua's questions) and where the engine is wrapped
-- (CartRules.build, before battle_rules.lua's own wraps, so these lie inside).
--
-- State is on the battle's tables only: b.stages[mon].ndx*, a side's ndx*, b.ndxField.*. A line on the screen
-- suspends the battle: nothing of the process is held across one.
local CartRules = {}
local floor, max, min = math.floor, math.max, math.min

local FLYING, GROUND, ROCK, GHOST, FIRE, WATER, ELECTRIC, PSYCHIC, ICE, DARK, STEEL = 2, 4, 5, 7, 9, 10, 12, 13, 14, 16, 8
local ASLEEP, FROZEN, CONFUSED = 2, 3, 6
local OBLIVIOUS, CUTE_CHARM, KNOT = 12, 56, 280
local TALK, SNORE, PURSUIT, FOCUS_PUNCH = 214, 173, 228, 264
local MULTI = { [115] = "sand", [136] = "rain", [137] = "sun", [164] = "hail" }
local SCREENS = { [35] = "light", [65] = "reflect" }

-- What a battlefield is to Nature Power, Secret Power and Camouflage, by the ground's number (Arena.lua). Anything
-- else is a building's floor.
local MEADOW = { move = 412, kind = 11, ailment = 2 } -- Energy Ball
local SOIL = { move = 414, kind = 4, stats = { accuracy = -1 } } -- Earth Power
local SHORE = { move = 56, kind = 10, stats = { attack = -1 } } -- Hydro Pump
local PLACES = { [0] = MEADOW, SOIL, SOIL, SOIL, nil, MEADOW, SHORE,
  { move = 524, kind = 14, ailment = 3 }, -- snow: Frost Breath
  SOIL,
  { move = 426, kind = 4, stats = { speed = -1 } }, -- marsh: Mud Bomb
  { move = 408, kind = 5, flinch = true }, -- a cave: Power Gem
  SHORE, SHORE,
  { move = 58, kind = 14, ailment = 3 }, -- ice: Ice Beam
  [15] = SOIL }
local FLOOR = { move = 161, kind = 0, ailment = 1 } -- Tri Attack
-- ... and whatever it is, by the terrain on it
local TERRAINS = { ELECTRIC = { move = 85, kind = ELECTRIC, ailment = 1 }, GRASSY = MEADOW, -- Thunderbolt
  PSYCHIC = { move = 94, kind = PSYCHIC, stats = { speed = -1 } } } -- Psychic
local MIST = { move = 585, stats = { specialAttack = -1 } } -- Moonblast; its type is K.fairy

-- opts: require, battle() (the game's), snatch / gravity (sets of move numbers), settles(move, mine, theirs)
-- (ability_rules.lua's)
function CartRules.extend(K, opts)
  local require, Rules, tell, called = opts.require, K.Rules, K.tell, K.called
  local dice = require("src.core.game5.battle.Random").dice
  K.dice, K.settles, K.snatch, K.gravity = dice, opts.settles, opts.snatch, opts.gravity

  -- an attack of one type on one other
  function K.versus(b, mon, kind, against) return K.hub().matchup(b, mon, kind, against) end
  MIST.kind = K.fairy
  TERRAINS.MISTY = MIST
  function K.place(b) return TERRAINS[K.terrain(b)] or PLACES[b.place and b.place.terrain] or FLOOR end
  function K.lane(b, mon) return (b.format or 0) ~= 0 and b.lanes[mon] or 1 end
  -- somebody else has still to act this turn
  function K.waitsAny(b, mon)
    for _, other in ipairs(K.everyone(b)) do
      if other ~= mon and b.ndxActions and b.ndxActions[other] and not b.stages[other].acted then return true end
    end
    return false
  end
  -- mon's turn comes next, or last; only among those still to come
  function K.reorder(b, source, mon, first)
    local queue, from, at = b.ndxQueue, nil, nil
    if (b.format or 0) == 0 or not queue or not K.waits(b, mon) then return false end
    for i, action in ipairs(queue) do
      if action.source == source and not from then from = i elseif action.source == mon then at = i end
    end
    if not from or not at or at < from then return false end
    local action = table.remove(queue, at)
    table.insert(queue, first and from + 1 or #queue + 1, action)
    return true
  end
  function K.opposite(one, other) return one.gender ~= nil and other.gender ~= nil and one.gender ~= other.gender end
  -- mon falls in love with by
  function K.charm(b, mon, by, once)
    local s = b.stages[mon]
    if s.ndxLove or mon.hp <= 0 or not K.opposite(mon, by) or Rules.ability(b, mon) == OBLIVIOUS or K.key(b, mon) == "AROMA_VEIL" then return false end
    s.ndxLove = by
    tell(b, called(b, mon) .. " fell in love!")
    if not once and mon.item == KNOT and not K.barren(b, mon) then K.charm(b, by, mon, true) end
    if b.stages[mon] == s then Rules.berry(b, mon) end
    return true
  end
  function K.flinch(b, mon)
    if K.key(b, mon) ~= "INNER_FOCUS" and Rules.ability(b, mon) ~= 39 and not b.stages[mon].acted then b.stages[mon].ndxFlinch = b.turn end
  end
  -- held items do nothing for it
  function K.barren(b, mon)
    local s = b.stages and b.stages[mon]
    return s ~= nil and (s.ndxEmbargo ~= nil or b.ndxField ~= nil and b.ndxField.magic ~= nil)
  end
  function K.isBerry(id) return id ~= nil and (id >= 149 and id <= 212 or K.held ~= nil and K.held.berry(id)) or false end
  -- what the item's record says of throwing it
  local thrown = {}
  function K.thrown(b, id)
    if thrown[id] == nil then
      local row = require("src.import.gen5.Binary").reader(b.data.cart:member("a/0/2/4", id))
      thrown[id] = { effect = row.u8(2), power = row.u8(6), gift = row.u8(7), kind = row.u8(8) % 32 }
    end
    return thrown[id]
  end
  -- the player's items are back after the battle, but for a trade in the wild
  function K.keeps(b, mon) K.hub().remember(b, mon) end
  function K.steals(b, mon, from)
    local had = from.item
    K.hub().bind(b).steal(mon, from)
    if from.item ~= had then b.ndxHad[from] = nil end
  end
  -- how many turns of a weather, a screen
  function K.skyTurns(b, mon, kind, turns)
    local item, amount = Rules.held(b, mon)
    return turns + (({ [110] = "hail", [111] = "sand", [112] = "sun", [113] = "rain" })[item] == kind and amount or 0)
  end
  function K.screenTurns(b, mon, turns)
    local item, amount = Rules.held(b, mon)
    return turns + (item == 97 and amount or 0)
  end

  -- ------- Transform. Its species stays, so its Exp. and its place in the save are its own; its stats, types,
  -- Ability, stages and moves are the other's, and it is drawn as the other (illusion.lua).
  function K.transform(b, mon, foe)
    local s, t, hub = b.stages[mon], b.stages[foe], K.hub()
    local mask = hub.on.abilities and hub.on.abilities.illusion
    if s.transformed or t.transformed or t.hidden or foe.hp <= 0 or K.tera(b, mon) or mask and mask.masks[foe] then return false end
    local types, stats = K.types(b, foe), {}
    for i = 2, 6 do stats[i] = b.data:stat(foe, i) end
    s.transformed, s.ndxTypes, s.ndxType3, s.ndxStats, s.ndxSpeed = true, { types[1], types[2] }, t.ndxType3, stats, stats[4]
    s.ndxAbility, s.ndxWeight = hub.ability(b, foe), b.data:personal(foe.id, foe.form).weight
    for i = 2, 8 do s[i] = t[i] end
    s.focus = t.focus
    local moves = {}
    for i, slot in ipairs(foe.moves) do moves[i] = { id = slot.id, pp = min(5, b.data:pp(slot)) } end
    b.ndxMoves = b.ndxMoves or {}
    b.ndxMoves[mon] = { own = mon.moves, copy = moves }
    mon.moves = moves
    if mask then
      local look = {}
      for key, value in pairs(foe) do look[key] = value end
      look.ndxCopy, look.gender = true, mon.gender
      mask.masks[mon] = look
    end
    return true
  end
  -- its own moves again. for_: only while it learns one
  function K.restore(b, mon, for_)
    local row = b.ndxMoves and b.ndxMoves[mon]
    if not row then return end
    mon.moves = row.own
    if not for_ then b.ndxMoves[mon] = nil end
  end
  function K.recopy(b)
    for mon, row in pairs(b.ndxMoves or {}) do if mon.moves == row.own and mon.hp > 0 then mon.moves = row.copy end end
  end
  function K.battle() return opts.battle() end
  return K
end

function CartRules.build(hub, require, wrap)
  local Rules, Gear = require("src.core.game5.battle.Rules"), require("src.core.game5.battle.Gear")
  local Data, Events = require("src.core.game5.battle.Data"), require("src.core.game5.BattleEvents")
  local Battle, Rewards = require("src.core.game5.Battle"), require("src.core.game5.battle.Rewards")
  local dice = require("src.core.game5.battle.Random").dice
  -- the questions, while there is a session whose battles have these rules
  local function live(b) return hub.on and hub.on.cart and b and b.ndxField and b.stages and hub.on.K or nil end
  local function sky(b, mon) return hub.on.abilities and hub.sees(b, mon) or not hub.on.abilities and b.weather or nil end

  -- ------- stats and types
  wrap(Data, "stat", function(original)
    return function(self, mon, index)
      local b = index ~= 1 and hub.on and hub.on.cart and hub.battle
      local s = b and b.data == self and b.script and b.stages and b.stages[mon]
      if not s then return original(self, mon, index) end
      if b.ndxField and b.ndxField.wonder and (index == 3 or index == 6) then index = 9 - index end
      return s.ndxStats and s.ndxStats[index] or original(self, mon, index)
    end
  end)
  wrap(Gear, "stat", function(original)
    return function(b, mon, i, value)
      value = original(b, mon, i, value)
      local K = live(b)
      if not K then return value end
      if i == 6 and b.weather == "sand" and K.is(b, mon, ROCK) and sky(b, mon) == "sand" then value = floor(value * 1.5) end
      if i == 3 and b.ndxField.snow and K.is(b, mon, ICE) and sky(b, mon) == "hail" then value = floor(value * 1.5) end
      if i == 4 and Rules.side(b, mon).ndx_swamp then value = floor(value / 4) end
      return value
    end
  end)
  -- fn() with these types for mon
  local function as(b, mon, first, second, fn, ...)
    local before = hub.focus
    hub.focus = { first, second, data = b.data, id = mon.id, form = mon.form or 0 }
    local ok, result = pcall(fn, ...)
    hub.focus = before
    if not ok then error(result, 0) end
    return result
  end
  -- Miracle Eye and the Ring Target: a type of the target's that would stop the move doesn't
  wrap(Rules, "multiplier", function(original)
    -- one type on one other, for somebody (whose Ability is left out)
    function hub.matchup(b, mon, kind, against)
      local before = hub.plain
      hub.plain = mon
      local times = as(b, mon, against, against, original, b, { kind = kind }, mon)
      hub.plain = before
      return times
    end
    return function(b, move, target, source)
      local times = original(b, move, target, source)
      local K, t = live(b), b.stages[target]
      if times ~= 0 or not K or not t or t.magnet then return times end
      local ring = target.item == 543 and not K.barren(b, target)
      if not ring and not (t.ndxMiracle and move.kind == PSYCHIC) then return 0 end
      -- an Ability in the way stays there
      if as(b, target, move.kind, move.kind, original, b, move, target, source) == 0 then return 0 end
      local types = K.types(b, target)
      times = 1
      for i, kind in ipairs(types) do
        if (i == 1 or kind ~= types[1]) and (ring or kind ~= DARK) then
          local one = as(b, target, kind, kind, original, b, move, target, source)
          if one ~= 0 then times = times * one elseif not ring then return 0 end
        end
      end
      return times
    end
  end)

  -- ------- how hard, how sure
  wrap(Rules, "power", function(original)
    return function(b, source, target, move, factor)
      local power, K = original(b, source, target, move, factor), live(b)
      if not K then return power end
      local s, times = b.stages[source], 1
      if s.ndxHelped == b.turn then times = times * 1.5 end
      if s.ndxFirstOff == b.turn then times = times * 1.5 end
      if b.ndxField.mud and move.kind == ELECTRIC then times = times / 3 end
      if s.ndxMetro and s.ndxMetro.id == move.id and Rules.held(b, source) == 105 then times = times * (1 + 0.2 * min(5, s.ndxMetro.count)) end
      return times == 1 and power or max(1, floor(power * times))
    end
  end)
  wrap(Rules, "accurate", function(original)
    return function(b, source, target, move)
      local K = live(b)
      if not K or source == target or move.target == 7 then return original(b, source, target, move) end
      local s, t, entry = b.stages[source], b.stages[target], hub.on.entries[move.id]
      if s.ndxSure and s.ndxSure.at == target and s.ndxSure.till >= b.turn then return true end
      if t.ndxFloat and not (entry and entry.flat) and not t.hidden then return true end
      -- one that is held in the air can still be hit by whoever holds it
      if t.ndxDropped == source then return true end
      local hidden, stage, sight = t.hidden, t[8], s[7]
      if hidden == "air" and entry and entry.air then t.hidden = nil end
      if (stage or 0) > 0 and (t.ndxMiracle or entry and entry.sees) or entry and entry.flat then t[8] = nil end
      if entry and entry.flat then s[7] = nil end
      local value = entry and entry.accuracy and entry.accuracy({ b = b, source = source, target = target, move = move }) or move.accuracy
      local before = value
      if value > 0 and value <= 100 and not (entry and entry.flat) then
        local mine, by = Rules.held(b, source)
        local theirs, off = Rules.held(b, target)
        if b.ndxField.gravity then value = value * 5 / 3 end
        if theirs == 48 then value = value * (100 - off) / 100 end
        if mine == 93 or mine == 104 and b.ndxActions and not K.waits(b, target) then value = value * (100 + by) / 100 end
        if s.ndxMicle then value = value * 1.2 end
      end
      if value ~= before or before ~= move.accuracy then
        move = setmetatable({ accuracy = value <= 0 and 0 or min(100, max(1, floor(value))) }, { __index = move })
      end
      local hits = original(b, source, target, move)
      t.hidden, t[8], s[7] = hidden, stage, sight
      return hits
    end
  end)

  -- ------- what holds mon back
  wrap(Rules, "canAct", function(original)
    return function(b, mon)
      local K = live(b)
      local s = K and b.stages[mon]
      if not s then return original(b, mon) end
      local tell, called = K.tell, K.called
      if s.ndxDropped then
        local by = s.ndxDropped
        if by.hp > 0 and K.out(b, by) and b.stages[by].ndxCarries == mon then
          s.hidden = "air"
          tell(b, "Sky Drop won't let " .. called(b, mon) .. " go!")
          return false
        end
        s.ndxDropped, s.hidden = nil, nil
      end
      if mon.status == ASLEEP then
        for _, other in ipairs(K.everyone(b)) do
          local lock = b.stages[other].ndxLock
          if lock and lock.id == 253 then mon.sleepTurns = 0 end
        end
      end
      local entry = mon.status == FROZEN and hub.on.entries[s.ndxPicked or 0]
      if entry and entry.thaws and (not entry.needs or K.is(b, mon, entry.needs)) then
        Rules.cure(b, mon)
        b:notify(mon, 294)
      end
      if mon.status == ASLEEP and (mon.sleepTurns or 0) > 0 and (s.ndxPicked == TALK or s.ndxPicked == SNORE) then
        mon.sleepTurns = mon.sleepTurns - 1
        b:notify(mon, 309)
        s.ndxDreams = b.turn
      elseif not original(b, mon) then return false end
      local by = s.ndxLove
      if by and by.hp > 0 and K.out(b, by) then
        tell(b, called(b, mon) .. " is in love with " .. called(b, by) .. "!")
        if dice(2) == 1 then
          tell(b, called(b, mon) .. " is immobilized by love!")
          return false
        end
      else s.ndxLove = nil end
      return true
    end
  end)
  wrap(Rules, "canUse", function(original)
    return function(b, mon, slot)
      if not original(b, mon, slot) then return false end
      local K = live(b)
      if not K or not b.stages[mon] then return true end
      if b.ndxField.gravity and K.gravity[slot.id] then return false end
      for _, foe in ipairs(K.foes(b, mon)) do
        if b.stages[foe].ndxSealed then
          for _, one in ipairs(foe.moves) do if one.id == slot.id then return false end end
        end
      end
      return true
    end
  end)
  wrap(Rules, "forced", function(original)
    return function(b, mon)
      local lock = live(b) and b.stages[mon] and b.stages[mon].ndxLock
      return lock and lock.slot or original(b, mon)
    end
  end)
  wrap(Rules, "afflict", function(original)
    return function(b, mon, kind, move, source)
      if kind == ASLEEP and live(b) then
        for _, other in ipairs(hub.on.K.everyone(b)) do
          local lock = b.stages[other].ndxLock
          if lock and lock.id == 253 then return false end
        end
      end
      return original(b, mon, kind, move, source)
    end
  end)

  -- ------- battle_rules.lua's `prepare` asks these
  function hub.gone(b, mon)
    if b.fled then return true end
    return live(b) and b.stages[mon].ndxSpent == b.turn and not b.ndxChasing
  end
  function hub.starts(b, mon, slot, move)
    local K, s = live(b), b.stages[mon]
    if not K then return end
    s.ndxBond, s.ndxGrudge, s.ndxRaging, s.ndxPicked = nil, nil, nil, move and move.id
    if hub.custap then hub.custap(b, mon) end
    -- (a move one is locked into was paid for at first)
    if s.ndxLock and s.ndxLock.slot == slot then slot.pp, s.ndxLock.lent = slot.pp + 1, true end
  end
  function hub.began(b, mon, slot, move)
    local s = b.stages[mon]
    local lock = s.ndxLock
    if lock and not move then
      if lock.lent then slot.pp = max(0, slot.pp - 1) end
      s.ndxLock = nil
    end
    if move and slot then
      s.ndxUsed = s.ndxUsed or {}
      s.ndxUsed[slot.id] = true
    end
  end
  function hub.ready(a)
    local K, b, s = live(a.b), a.b, a.b.stages[a.source]
    if not K then return end
    local entry, move = a.entry, a.move
    if entry and entry.locks and a.slot and not a.called and not s.ndxLock then
      s.ndxLock = { slot = a.slot, id = move.id, left = entry.locks() }
    end
    if hub.prepared then hub.prepared(a) end
    if Rules.side(b, a.source).ndx_rainbow and move.category ~= 0 then
      if (move.flinch or 0) > 0 then move.flinch = min(100, 2 * move.flinch) end
      if (move.chance or 0) > 0 then move.chance = min(100, 2 * move.chance) end
    end
  end
  function hub.finished(a)
    local K, b, s = live(a.b), a.b, a.b.stages[a.source]
    if not K then return end
    local lock = s.ndxLock
    if lock and lock.id == a.move.id and a.entry and a.entry.locks then
      lock.left, lock.lent = lock.left - 1, nil
      local over = lock.left <= 0
      if over or not a.landed and (a.entry.stops or a.entry.tires) then
        s.ndxLock = nil
        if over and a.source.hp > 0 then
          if a.entry.tires and not s.confused and Rules.ability(b, a.source) ~= 20 then
            K.tell(b, K.called(b, a.source) .. " became confused due to fatigue!")
            Rules.afflict(b, a.source, CONFUSED, { minTurns = 0 }, a.source)
          elseif lock.id == 253 then K.tell(b, K.called(b, a.source) .. " calmed down.") end
        end
      end
    end
    if hub.used then hub.used(a) end
  end
  function hub.snatched(a)
    local K, b = live(a.b), a.b
    if not K or a.called or not K.snatch[a.move.id] then return false end
    for _, mon in ipairs(K.everyone(b)) do
      if mon ~= a.source and b.stages[mon].ndxSnatch == b.turn then
        b.stages[mon].ndxSnatch = nil
        hub.announce(b, a.source, a.move)
        K.tell(b, K.called(b, mon) .. " snatched " .. K.called(b, a.source) .. "'s move!")
        b:call(mon, mon, a.move.id)
        return true
      end
    end
    return false
  end

  -- ------- what a status move does here and there
  wrap(Rules, "effects", function(original)
    return function(b, source, target, move)
      local done, K = original(b, source, target, move), live(b)
      if K and done and move.category == 0 then
        if MULTI[move.effect] and b.weather == MULTI[move.effect] and b.weatherTurns then
          b.weatherTurns = K.skyTurns(b, source, b.weather, b.weatherTurns)
        elseif SCREENS[move.effect] then
          local side = Rules.side(b, source)
          side[SCREENS[move.effect]] = K.screenTurns(b, source, side[SCREENS[move.effect]])
        end
      end
      return done
    end
  end)

  -- ------- after a hit
  wrap(Rules, "afterHit", function(original)
    return function(b, source, target, move, damage)
      original(b, source, target, move, damage)
      local K, t = live(b), b.stages[target]
      if not K or source == target or damage <= 0 or t.subHit then return end
      local tell, called = K.tell, K.called
      if target.hp <= 0 and not K.allied(b, source, target) and source.hp > 0 then
        if t.ndxBond then
          source.hp = 0
          tell(b, called(b, target) .. " took its attacker down with it!")
        end
        if t.ndxGrudge then
          for _, slot in ipairs(source.moves) do
            if slot.id == move.id and slot.pp > 0 then
              slot.pp = 0
              tell(b, called(b, source) .. "'s " .. move.name .. " lost all of its PP due to the grudge!")
            end
          end
        end
      end
      if target.hp > 0 and t.ndxRaging and Rules.room(b, target, 1, 1) then
        tell(b, called(b, target) .. "'s rage is building!")
        Rules.change(b, target, target, 1, 1)
      end
      if source.hp > 0 and Rules.ability(b, target) == CUTE_CHARM and hub.touches(b, source, move) and dice(100) <= 30 then
        K.charm(b, source, target)
      end
      if hub.struckItems then hub.struckItems(b, source, target, move, damage) end
    end
  end)

  -- ------- a turn begins, and somebody leaves before it gets there
  wrap(Events, "turnStarted", function(original)
    return function(b, queue, ...)
      local result = original(b, queue, ...)
      local K = live(b)
      if K then
        for _, action in ipairs(queue) do
          local mon = action.source
          if mon and action.slot and action.slot.id == FOCUS_PUNCH and mon.hp > 0 and mon.status ~= ASLEEP then
            K.tell(b, K.called(b, mon) .. " is tightening its focus!")
          end
        end
      end
      return result
    end
  end)
  -- Pursuit: whoever has chosen it strikes as mon turns to go. abilities.lua asks, before anything else.
  function hub.chase(b, mon)
    local K = live(b)
    if not K or mon.hp <= 0 or b.ndxChasing or not b.stages[mon] then return end
    local actions = b.ndxBegan == b.turn and b.ndxActions or nil
    local single = (b.format or 0) == 0
    if actions and not (actions[mon] and actions[mon].switch) then return end
    if not actions and not (single and mon == b.hero and b.turn > 0) then return end
    for _, foe in ipairs(K.foes(b, mon)) do
      local slot
      if actions then slot = actions[foe] and actions[foe].slot
      else
        local knows
        for _, one in ipairs(foe.moves) do knows = knows or one.id == PURSUIT end
        slot = knows and b.enemyMove(b) or nil
      end
      if slot and slot.id == PURSUIT and mon.hp > 0 and foe.hp > 0 and not b.stages[foe].acted and b.stages[foe].ndxSpent ~= b.turn then
        b.ndxChasing = true
        b.attack(b, foe, mon, slot)
        b.ndxChasing = nil
        if b.stages[foe] then b.stages[foe].ndxSpent = b.turn end
      end
    end
    if mon.hp > 0 then return end
    b:notify(mon, 0, { kind = "faint", target = mon })
    if not b.used[mon] then
      local front = b.foe
      b.foe = mon
      b:reward()
      b.foe = front
    end
  end
  wrap(Events, "leaving", function(original)
    return function(b, mon)
      local result, K = original(b, mon), live(b)
      if K and mon then K.restore(b, mon) end
      return result
    end
  end)
  -- one that has transformed learns with its own moves; the others' are back with whoever comes next
  wrap(Rewards, "level", function(original)
    return function(b, mon)
      local K = live(b)
      if K then K.restore(b, mon, true) end
      return original(b, mon)
    end
  end)

  wrap(Rules, "enter", function(original)
    return function(b, mon)
      local K = live(b)
      if not K then return original(b, mon) end
      local side, s, lane = Rules.side(b, mon), b.stages[mon], K.lane(b, mon)
      K.recopy(b)
      if side.pass then
        for _, key in ipairs({ "ndxCursed", "ndxFloat", "ndxStats", "ndxEmbargo", "focus" }) do s[key] = side.pass[key] end
        -- (what Transform gave stays behind)
        if side.pass.transformed then s.ndxStats = nil end
      end
      local offered = side.ndxOffered and side.ndxOffered[lane]
      if offered and mon.hp > 0 then
        side.ndxOffered[lane] = nil
        K.tell(b, offered == "dance" and K.called(b, mon) .. " became cloaked in mystical moonlight!"
          or "The healing wish came true for " .. K.called(b, mon) .. "!")
        mon.hp = mon.maxHp
        if mon.status then Rules.cure(b, mon) end
        if offered == "dance" then for _, slot in ipairs(mon.moves) do slot.pp = b.data:pp(slot) end end
      end
      return original(b, mon)
    end
  end)
  wrap(Events, "faints", function(original)
    return function(b, ...)
      local K = live(b)
      if K then K.recopy(b) end
      if K and b.hero and b.foe then
        for _, list in ipairs((b.format or 0) ~= 0 and { b.allies, b.enemies } or { { b.hero }, { b.foe } }) do
          for _, mon in ipairs(list) do
            local s = b.stages[mon]
            if s and mon.hp <= 0 and not s.ndxGone then
              s.ndxGone = true
              Rules.side(b, mon).ndxFell = b.turn
            elseif s and mon.hp > 0 then
              if (mon.item or 0) ~= 0 then b.ndxHad[mon] = mon.item end
              Rules.berry(b, mon)
            end
          end
        end
      end
      return original(b, ...)
    end
  end)

  -- ------- the end of a turn
  local function falls(b, K, side, lane, mon)
    local row = side.ndxFuture and side.ndxFuture[lane]
    if not row or row.turn > b.turn then return end
    side.ndxFuture[lane] = nil
    K.tell(b, K.called(b, mon) .. " took the " .. row.move.name .. " attack!")
    if not b.stages[row.source] then b.stages[row.source] = {} end
    if Rules.multiplier(b, row.move, mon, row.source) == 0 then return b:notify(mon, 210) end
    local amount = Rules.limitDamage(b, mon, b:blow(row.source, mon, row.move, false))
    mon.hp = max(0, mon.hp - amount)
    b:say("", { kind = "status", target = mon })
  end
  wrap(Rules, "residual", function(original)
    return function(b, mon)
      original(b, mon)
      local K, s = live(b), b.stages[mon]
      if not K or not s or mon.hp <= 0 then return end
      local tell, called = K.tell, K.called
      local side, lane = Rules.side(b, mon), K.lane(b, mon)
      local safe = Rules.ability(b, mon) == 98
      local function lose(part, text)
        if mon.hp <= 0 or safe then return end
        mon.hp = max(0, mon.hp - max(1, floor(mon.maxHp / part)))
        tell(b, called(b, mon) .. text)
      end
      falls(b, K, side, lane, mon)
      local wish = side.ndxWish and side.ndxWish[lane]
      if wish and wish.turn <= b.turn then
        side.ndxWish[lane] = nil
        if mon.hp > 0 then
          tell(b, wish.name .. "'s wish came true!")
          Rules.heal(b, mon, wish.amount)
        end
      end
      if side.ndx_fire and not K.is(b, mon, FIRE) then lose(8, " was hurt by the sea of fire!") end
      if s.ndxNightmare then
        if mon.status == ASLEEP then lose(4, " is locked in a nightmare!") else s.ndxNightmare = nil end
      end
      if s.ndxCursed then lose(4, " was hurt by the curse!") end
      if hub.lasting and mon.hp > 0 then hub.lasting(b, mon, lose) end
      for key, text in pairs({ ndxEmbargo = " can use items again!", ndxFloat = " was freed from the telekinesis!" }) do
        if s[key] then
          s[key] = s[key] > 1 and s[key] - 1 or nil
          if not s[key] and mon.hp > 0 then tell(b, called(b, mon) .. text) end
        end
      end
      if mon.hp > 0 then Rules.berry(b, mon) end
    end
  end)
  local ENDS = { gravity = "Gravity returned to normal!", magic = "Magic Room wore off, and the held items' effects returned to normal!",
    wonder = "Wonder Room wore off, and the Defense and Sp. Def stats returned to normal!" }
  local SIDES = { ndxLucky = "Lucky Chant", ndx_rainbow = "The rainbow", ndx_swamp = "The swamp", ndx_fire = "The sea of fire" }
  wrap(Rules, "tick", function(original)
    return function(b)
      original(b)
      local K = live(b)
      if not K then return end
      local field = b.ndxField
      for _, key in ipairs({ "gravity", "magic", "wonder" }) do
        if field[key] then
          field[key] = field[key] > 1 and field[key] - 1 or nil
          if not field[key] then K.tell(b, ENDS[key]) end
        end
      end
      for i, side in ipairs(b.sides) do
        for _, key in ipairs({ "ndxLucky", "ndx_rainbow", "ndx_swamp", "ndx_fire" }) do
          if side[key] then
            side[key] = side[key] > 1 and side[key] - 1 or nil
            if not side[key] then
              K.tell(b, key == "ndxLucky" and (i == 1 and "Your team's " or "The foe's ") .. "Lucky Chant wore off!" or SIDES[key] .. " disappeared!")
            end
          end
        end
      end
    end
  end)

  wrap(Rules, "trapped", function(original)
    return function(b, mon)
      local s = live(b) and b.stages[mon]
      local by = s and s.ndxDropped
      return original(b, mon) or by ~= nil and by ~= false and by.hp > 0 and b.stages[by] ~= nil and b.stages[by].ndxCarries == mon
    end
  end)
  wrap(Rules, "reset", function(original)
    return function(b)
      if hub.on and hub.on.cart then hub.over(b) end
      return original(b)
    end
  end)

  -- a battle is over, or the session is
  function hub.over(b)
    if not b then return end
    for mon, row in pairs(b.ndxMoves or {}) do mon.moves = row.own end
    b.ndxMoves, b.ndxChasing = nil, nil
  end
end

return CartRules
