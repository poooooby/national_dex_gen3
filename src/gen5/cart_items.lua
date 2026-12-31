-- The cartridge's own held items that the Black / White engine leaves without an effect in battle: the Berries for a
-- pinch, those that soften a hit, King's Rock, the lenses, Rocky Helmet, Red Card, Eject Button ... The newer ones
-- are held.lua's.
--
-- An item says what it does by a number in its record (Rules.held); the ones of this game all have the same, 147, and
-- go by the item. Asked by cart_rules.lua at its moments (hub.*), and wraps of the engine's own questions.
local CartItems = {}
local floor, max, min = math.floor, math.max, math.min

local GLUTTONY, MAGIC_GUARD, SUCTION_CUPS, POISON = 82, 98, 21, 3
local ROCKY_HELMET, RED_CARD, BINDING_BAND, ABSORB_BULB, CELL_BATTERY, EJECT_BUTTON = 540, 542, 544, 545, 546, 547
local LEPPA, ENIGMA, CUSTAP, JABOCA, ROWAP, WHITE_HERB, MENTAL_HERB = 10, 43, 45, 46, 47, 49, 54
local KINGS_ROCK, FOCUS_BAND, SHELL_BELL, LAGGING_TAIL, BLACK_SLUDGE, GRIP_CLAW, STICKY_BARB, SHED_SHELL, BIG_ROOT =
  56, 65, 88, 107, 109, 114, 116, 123, 124
-- by the numbers from 19 (Occa Berry) to 35 (Chilan Berry), which answers any Normal hit
local SOFTENS = { 9, 10, 12, 11, 14, 1, 3, 4, 2, 13, 6, 5, 7, 15, 16, 8, 0 }
-- 36 (Liechi Berry) to 40
local RAISES = { "attack", "defense", "speed", "specialAttack", "specialDefense" }
-- 14 (Figy Berry) to 18: the flavour, by the stat a nature lowers
local DISLIKES = { 1, 4, 3, 5, 2 }
local CONFUSED, LANSAT, STARF, MICLE = 6, 41, 42, 44
local SHARPER = { [89] = { 113, 2 }, [92] = { 83, 2 } } -- Lucky Punch, Stick
local FIXED = { [26] = true, [40] = true, [41] = true, [87] = true, [88] = true, [89] = true, [130] = true, [144] = true,
  [189] = true, [227] = true }

function CartItems.extend(K)
  local Rules, tell, called, dice = K.Rules, K.tell, K.called, K.dice
  local function up(b, mon, name, by)
    if Rules.room(b, mon, K.STAT[name], by) then return Rules.change(b, mon, mon, K.STAT[name], by) end
  end
  -- a nature lowers one of the five and raises another: natures go by fives, Attack Defense Speed Sp. Atk Sp. Def
  local function dislikes(mon, effect)
    local n = mon.nature or 0
    local lifted, lowered = floor(n / 5) + 1, n % 5 + 1
    return lifted ~= lowered and lowered == DISLIKES[effect - 13]
  end
  -- what eating that Berry does, whoever's it was
  function K.feed(b, mon, id)
    local item, s = b.data:item(id), b.stages[mon]
    local effect, amount = item and item.effect, item and item.amount or 0
    if not effect or not s or mon.hp <= 0 then return end
    if effect == 1 or effect == 13 then Rules.heal(b, mon, effect == 1 and amount or mon.maxHp * amount / 100) end
    if mon.status and (effect == 12 or effect == 4 + min(5, mon.status)) then Rules.cure(b, mon) end
    if effect == 11 or effect == 12 then s.confused = nil end
    if effect == LEPPA then
      local low
      for _, slot in ipairs(mon.moves) do if not low or slot.pp < low.pp then low = slot end end
      if low then low.pp = max(low.pp, min(b.data:pp(low), low.pp + amount)) end
    elseif effect >= 14 and effect <= 18 then
      Rules.heal(b, mon, mon.maxHp / 8)
      if dislikes(mon, effect) and not s.confused then Rules.afflict(b, mon, CONFUSED, { minTurns = 0 }, mon) end
    elseif effect >= 36 and effect <= 40 then up(b, mon, RAISES[effect - 35], 1)
    elseif effect == LANSAT then
      s.focus = true
      tell(b, called(b, mon) .. " is getting pumped!")
    elseif effect == STARF then
      local can = {}
      for _, name in ipairs(RAISES) do if Rules.room(b, mon, K.STAT[name], 1) then can[#can + 1] = name end end
      if #can > 0 then up(b, mon, can[dice(#can)], 2) end
    elseif effect == ENIGMA then Rules.heal(b, mon, mon.maxHp / 4)
    elseif effect == MICLE then s.ndxMicle = true end
  end
end

function CartItems.build(hub, require, wrap)
  local Rules, Gear = require("src.core.game5.battle.Rules"), require("src.core.game5.battle.Gear")
  local dice = require("src.core.game5.battle.Random").dice
  local function live(b) return hub.on and hub.on.cart and b and b.ndxField and b.stages and hub.on.K or nil end
  local function holds(b, mon, id) return mon.item == id and Rules.ability(b, mon) ~= 103 and not hub.on.K.barren(b, mon) end
  local function unnerved(b, mon)
    for _, foe in ipairs(hub.on.K.foes(b, mon)) do
      local key = hub.on.K.key(b, foe)
      if key == "UNNERVE" or key == "AS_ONE_GLASTRIER" or key == "AS_ONE_SPECTRIER" then return true end
    end
    return false
  end
  local function spend(b, mon)
    local id = mon.item
    mon.item, b.ndxHad[mon], b.ndxUsed[mon] = nil, id, { id = id, turn = b.turn }
    if id >= 149 and id <= 212 then b.ndxAte[mon], b.ndxAteLast[mon] = (b.ndxAte[mon] or 0) + 1, id end
    return id
  end
  local function named(b, mon, id) return hub.on.K.called(b, mon) .. "'s " .. hub.on.K.itemName(b, id) end

  -- Embargo and Magic Room
  wrap(Rules, "held", function(original)
    return function(b, mon)
      local K = live(b)
      if K and K.barren(b, mon) then return 0, 0 end
      return original(b, mon)
    end
  end)
  wrap(Gear, "item", function(original)
    return function(b, mon)
      local K = live(b)
      if K and K.barren(b, mon) then return nil end
      return original(b, mon)
    end
  end)

  -- ------- when a Berry or a herb is due. (Whoever unnerves it is abilities.lua's question.)
  wrap(Rules, "berry", function(original)
    return function(b, mon)
      local had = mon.item
      original(b, mon)
      local K, s = live(b), b.stages[mon]
      if not K or not s or mon.hp <= 0 or (had or 0) == 0 or mon.item ~= had then return end
      local effect = Rules.held(b, mon)
      if effect == WHITE_HERB then
        local low
        for i = 2, 8 do if (s[i] or 0) < 0 then s[i], low = nil, true end end
        if low then
          spend(b, mon)
          K.tell(b, K.called(b, mon) .. " restored its stats using its " .. K.itemName(b, had) .. "!")
        end
        return
      elseif effect == MENTAL_HERB then
        if not (s.ndxLove or s.taunt or s.encore or s.torment or s.disable or s.healBlock) then return end
        s.ndxLove, s.taunt, s.encore, s.torment, s.disable, s.healBlock = nil, nil, nil, nil, nil, nil
        spend(b, mon)
        K.tell(b, K.called(b, mon) .. " snapped out of it using its " .. K.itemName(b, had) .. "!")
        return
      end
      local due
      if effect == LEPPA then for _, slot in ipairs(mon.moves) do due = due or slot.pp == 0 and b.data:pp(slot) > 0 end
      elseif effect >= 14 and effect <= 18 then due = mon.hp * 2 <= mon.maxHp and not s.healBlock
      elseif effect >= 36 and effect <= 42 or effect == MICLE then
        due = mon.hp * (Rules.ability(b, mon) == GLUTTONY and 2 or 4) <= mon.maxHp
        if effect <= 40 then due = due and Rules.room(b, mon, K.STAT[RAISES[effect - 35]], 1) end
        if effect == LANSAT then due = due and not s.focus end
      end
      if not due then return end
      -- (battle_rules.lua counts what was eaten here)
      mon.item, b.ndxHad[mon], b.ndxUsed[mon] = nil, had, { id = had, turn = b.turn }
      K.tell(b, K.called(b, mon) .. " ate its " .. K.itemName(b, had) .. "!")
      K.feed(b, mon, had)
    end
  end)

  -- ------- order: Lagging Tail goes last among its kind, a Custap Berry first
  local function hurries(b, mon)
    return Rules.held(b, mon) == CUSTAP and mon.hp > 0 and mon.hp * (Rules.ability(b, mon) == GLUTTONY and 2 or 4) <= mon.maxHp
      and not unnerved(b, mon)
  end
  wrap(Rules, "priority", function(original)
    return function(b, mon, move)
      local p = original(b, mon, move)
      if not live(b) or not b.stages[mon] then return p end
      if Rules.held(b, mon) == LAGGING_TAIL then return p - 0.4 end
      return hurries(b, mon) and p + 0.5 or p
    end
  end)
  function hub.custap(b, mon)
    if not live(b) or not hurries(b, mon) then return end
    local id = spend(b, mon)
    hub.on.K.tell(b, hub.on.K.called(b, mon) .. " used its " .. hub.on.K.itemName(b, id) .. " to move sooner!")
  end

  -- ------- damage
  wrap(Gear, "power", function(original)
    return function(b, source, target, move, power, factor)
      local K = live(b)
      local t = K and source ~= target and b.stages[target]
      if t and not t.substitute and not t.ndxSoftened and factor > 0 and move.id ~= 165 and not FIXED[move.effect] then
        local kind = SOFTENS[Rules.held(b, target) - 18]
        if kind == move.kind and (factor > 1 or kind == 0) and not unnerved(b, target) then
          t.ndxSoftened = spend(b, target)
          power = power / 2
        end
      end
      return original(b, source, target, move, power, factor)
    end
  end)
  function hub.sharp(b, mon)
    if not live(b) then return 0 end
    local effect = Rules.held(b, mon)
    local own = SHARPER[effect]
    return effect == 67 and 1 or own and own[1] == mon.id and own[2] or 0
  end
  wrap(Rules, "limitDamage", function(original)
    return function(b, mon, amount)
      amount = original(b, mon, amount)
      if live(b) and b.stages[mon] and amount >= mon.hp and mon.hp > 0 then
        local effect, chance = Rules.held(b, mon)
        if effect == FOCUS_BAND and dice(100) <= chance then
          b.stages[mon].ndxHung = true
          return mon.hp - 1
        end
      end
      return amount
    end
  end)

  -- ------- moves in a row (Metronome), and the one after a Micle Berry
  function hub.prepared(a)
    local s = a.b.stages[a.source]
    if s.ndxMetro and s.ndxMetro.id ~= a.move.id then s.ndxMetro = nil end
  end
  function hub.used(a)
    local s = a.b.stages[a.source]
    if not a.landed then s.ndxMetro = nil
    else s.ndxMetro = { id = a.move.id, count = s.ndxMetro and s.ndxMetro.count + 1 or 1 } end
    if a.move.category ~= 0 then s.ndxMicle = nil end
  end

  -- ------- after a hit
  wrap(Rules, "afterHit", function(original)
    return function(b, source, target, move, damage)
      local K = live(b)
      if not K then return original(b, source, target, move, damage) end
      local t, effect, amount = b.stages[target], Rules.held(b, source)
      if effect == BIG_ROOT and (move.drain or 0) > 0 then
        move = setmetatable({ drain = move.drain * (100 + amount) / 100 }, { __index = move })
      end
      local bound = t.bind
      original(b, source, target, move, damage)
      if effect == GRIP_CLAW and t.bind and not bound then t.bind = 6 end
    end
  end)
  -- damage: more than none, and not to a Substitute
  function hub.struckItems(b, source, target, move, damage)
    local K, t, s = live(b), b.stages[target], b.stages[source]
    if not K then return end
    local tell, called = K.tell, K.called
    local touched = hub.touches(b, source, move)
    if t.ndxHung then
      t.ndxHung = nil
      tell(b, called(b, target) .. " hung on using its " .. K.itemName(b, target.item) .. "!")
    end
    local function hurts(part, id)
      if source.hp <= 0 or Rules.ability(b, source) == MAGIC_GUARD then return end
      source.hp = max(0, source.hp - max(1, floor(source.maxHp / part)))
      tell(b, called(b, source) .. " was hurt by " .. named(b, target, id) .. "!")
    end
    if touched and holds(b, target, ROCKY_HELMET) then hurts(6, ROCKY_HELMET) end
    local effect = Rules.held(b, target)
    if (effect == JABOCA and move.category == 1 or effect == ROWAP and move.category == 2) and target.hp > 0
        and source.hp > 0 and not unnerved(b, target) then hurts(8, spend(b, target)) end
    if effect == ENIGMA and target.hp > 0 and target.hp < target.maxHp and (t.ndxFactor or 1) > 1 and not unnerved(b, target) then
      local id = spend(b, target)
      tell(b, called(b, target) .. " ate its " .. K.itemName(b, id) .. "!")
      K.feed(b, target, id)
    end
    if effect == STICKY_BARB and touched and (source.item or 0) == 0 and source.hp > 0 then
      hub.hand(b, target, source)
      tell(b, named(b, source, source.item) .. " latched on to it!")
    end
    local function lifts(id, kind, name)
      if target.hp > 0 and move.kind == kind and holds(b, target, id) and Rules.room(b, target, K.STAT[name], 1) then
        spend(b, target)
        tell(b, called(b, target) .. " used its " .. K.itemName(b, id) .. "!")
        Rules.change(b, target, target, K.STAT[name], 1)
      end
    end
    lifts(ABSORB_BULB, 10, "specialAttack")
    lifts(CELL_BATTERY, 12, "attack")
    local own, amount = Rules.held(b, source)
    if own == SHELL_BELL and source.hp > 0 then Rules.heal(b, source, damage / amount) end
    if own == KINGS_ROCK and target.hp > 0 and (move.flinch or 0) == 0 and dice(100) <= amount then K.flinch(b, target) end
    -- who has to go: the user's own way out comes first
    if b.switching or target.hp <= 0 or hub.act and hub.act.sheer then return end
    if holds(b, target, EJECT_BUTTON) and K.reserve(b, target) then
      spend(b, target)
      tell(b, called(b, target) .. " is switched out with the Eject Button!")
      b.switching = { mon = target }
    elseif holds(b, target, RED_CARD) and source.hp > 0 and (K.reserve(b, source) or not b.trainer and source == b.foe) then
      spend(b, target)
      tell(b, called(b, target) .. " held up its Red Card against " .. called(b, source) .. "!")
      if not s.rooted and Rules.ability(b, source) ~= SUCTION_CUPS then b.switching = { mon = source, forced = true } end
    end
  end

  -- ------- the end of a turn
  function hub.lasting(b, mon, lose)
    local K, effect, amount = hub.on.K, Rules.held(b, mon)
    if effect == BLACK_SLUDGE then
      if K.is(b, mon, POISON) then Rules.heal(b, mon, mon.maxHp / amount)
      else lose(8, " was hurt by its " .. K.itemName(b, mon.item) .. "!") end
    elseif effect == STICKY_BARB then lose(amount, " was hurt by its " .. K.itemName(b, mon.item) .. "!") end
  end
  wrap(Rules, "residual", function(original)
    return function(b, mon)
      local K = live(b)
      local by = K and mon.hp > 0 and b.stages[mon].boundBy
      -- (a Leech Seed's is the one healing here that isn't its own)
      b.ndxSapped = K and mon or nil
      original(b, mon)
      b.ndxSapped = nil
      if by and by.hp > 0 and mon.hp > 0 and K.out(b, by) and holds(b, by, BINDING_BAND) and Rules.ability(b, mon) ~= MAGIC_GUARD then
        mon.hp = max(0, mon.hp - max(1, floor(mon.maxHp / 16)))
      end
    end
  end)
  wrap(Rules, "heal", function(original)
    return function(b, mon, amount)
      if b.ndxSapped and b.ndxSapped ~= mon and live(b) then
        local effect, more = Rules.held(b, mon)
        if effect == BIG_ROOT then amount = amount * (100 + more) / 100 end
      end
      return original(b, mon, amount)
    end
  end)
  -- a Shed Shell: abilities.lua asks before anything that would keep it here
  function hub.sheds(b, mon) return live(b) ~= nil and b.stages[mon] ~= nil and Rules.held(b, mon) == SHED_SHELL end
end

return CartItems
