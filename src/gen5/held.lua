-- What the newer held items (data/held_items.lua) do in a Black / White battle. The cartridge has the older
-- ones itself; the engine asks for those by their numbers and never sees ours, so each is answered here.
--
-- Half of it is wraps of the engine's own questions (Held.build, called by battle_rules.lua before its
-- own, on the same hub: they lie inside), half is what battle_rules.lua asks at its moments (Held.new).
-- A line on the screen suspends the battle: damage is worked out silently, and what an item did there is
-- told after the hit.
local Held = {}
local floor = math.floor

local ITEM_NAMES = 54
local KLUTZ, SKILL_LINK = 103, 92
local SWIFT, CHLOROPHYLL = 33, 34
local WATER, FIRE, POISON, FIXED = 10, 9, 3, { [26] = true, [40] = true, [41] = true, [87] = true, [88] = true, [89] = true,
  [130] = true, [144] = true, [189] = true, [227] = true }
local STAT = { attack = "attack", defense = "defense", speed = "speed", spAtk = "specialAttack", spDef = "specialDefense" }
-- the five stats by the engine's numbers, in the order in which the best one is looked for
local FIVE, SPEED = { 2, 3, 5, 6, 4 }, 4
local FIVE_NAMES = { [2] = "Attack", [3] = "Defense", [4] = "Speed", [5] = "Sp. Atk", [6] = "Sp. Def" }

-- opts: K (battle_rules.lua's questions), rows (data/held_items.lua), byNumber (the registered ones), types (name ->
-- number), sound / punch / powder (sets of move numbers), dexOf(species number) -> National number,
-- paradox (src/gen4/paradox.lua).
function Held.new(opts)
  local K, Rules = opts.K, opts.K.Rules
  local H, rows = { types = opts.types, punch = opts.punch, dexOf = opts.dexOf, paradox = opts.paradox }, {}
  for _, row in ipairs(opts.rows) do
    if opts.byNumber[row.index] then rows[row.index] = { effect = row.effect, berry = row.id:find("BERRY", 1, true) ~= nil } end
  end
  function H.row(mon)
    local row = mon and rows[mon.item]
    return row and row.effect
  end
  -- the effect of what mon holds, if it is of that kind and can be used
  function H.has(b, mon, kind)
    local effect = H.row(mon)
    if effect and (not kind or effect.kind == kind) and Rules.ability(b, mon) ~= KLUTZ and not (K.barren and K.barren(b, mon)) then return effect end
  end
  local has = H.has
  function H.berry(id) return rows[id] ~= nil and rows[id].berry end
  function H.name(b, id) return b.data.text:get(ITEM_NAMES, id) end
  function H.spend(b, mon)
    local id = mon.item
    if H.berry(id) then b.ndxAte[mon], b.ndxAteLast[mon] = (b.ndxAte[mon] or 0) + 1, id end
    mon.item, b.ndxUsed[mon] = nil, { id = id, turn = b.turn }
    return id
  end
  local function told(b, mon, words) K.tell(b, K.called(b, mon) .. words) end
  -- used up to change stats: { specialAttack = 1 }. Nothing happens when none can.
  function H.raise(b, mon, stats)
    local can = false
    for name, by in pairs(stats) do can = can or Rules.room(b, mon, K.STAT[name], by) end
    if not can then return false end
    local id = H.spend(b, mon)
    told(b, mon, (H.berry(id) and " ate its " or " used its ") .. H.name(b, id) .. "!")
    for _, name in ipairs(K.STATS) do
      if stats[name] and Rules.room(b, mon, K.STAT[name], stats[name]) then
        Rules.change(b, mon, mon, K.STAT[name], stats[name])
      end
    end
    return true
  end

  -- ------- battle_rules.lua's moments
  function H.touches(b, source, move)
    return not (has(b, source, "protectivePads") or H.punch[move.id] and has(b, source, "punchingGlove"))
  end
  function H.barred(b, target, move)
    if opts.powder[move.id] and has(b, target, "safetyGoggles") then
      return K.called(b, target) .. " is unaffected thanks to its " .. H.name(b, target.item) .. "!"
    end
  end
  -- Booster Energy: used up by a Paradox Pokemon that has come out, for as long as it stays
  local function boost(b, mon)
    local s, ability = b.stages[mon], opts.paradox.ability(opts.dexOf(mon.id))
    if not ability or not s.ndxHere or s.ndxBooster then return end
    local best = opts.paradox.best(FIVE, function(i) return b.data:stat(mon, i) end, function(i) return s[i] or 0 end)
    local id = H.spend(b, mon)
    s.ndxBooster = best
    told(b, mon, " used its " .. H.name(b, id) .. " to activate " .. ability .. "!")
    told(b, mon, "'s " .. FIVE_NAMES[best] .. " was heightened!")
  end
  -- the seeds, Room Service and Booster Energy
  function H.look(b)
    for _, mon in ipairs(K.everyone(b)) do
      local effect = has(b, mon)
      if effect and effect.kind == "seed" and effect.terrain == K.terrain(b) then H.raise(b, mon, { [STAT[effect.stat]] = 1 })
      elseif effect and effect.kind == "roomService" and b.trickRoom then H.raise(b, mon, { speed = -1 })
      elseif effect and effect.kind == "boosterEnergy" then boost(b, mon) end
    end
  end
  -- A move is over. a: its use, nil at the end of a turn.
  function H.over(b, a)
    local user = a and a.source
    if user and user.hp > 0 then
      if a.landed and opts.sound[a.move.id] and has(b, user, "throatSpray") then H.raise(b, user, { specialAttack = 1 }) end
      if a.missed and has(b, user, "blunderPolicy") then H.raise(b, user, { speed = 2 }) end
    end
    local out = K.everyone(b)
    for _, mon in ipairs(out) do
      if has(b, mon, "mirrorHerb") then
        local stats
        for _, foe in ipairs(out) do
          if not K.allied(b, mon, foe) then
            for name, by in pairs(b.stages[foe].ndxGained or {}) do stats = stats or {}; stats[name] = (stats[name] or 0) + by end
          end
        end
        if stats then H.raise(b, mon, stats) end
      end
    end
    for _, mon in ipairs(out) do
      if b.stages[mon].ndxFell and not b.switching and mon.hp > 0 and has(b, mon, "ejectPack") and K.reserve(b, mon) then
        told(b, mon, " is switched out by the " .. H.name(b, H.spend(b, mon)) .. "!")
        b.switching = { mon = mon }
      end
    end
    for _, mon in ipairs(out) do b.stages[mon].ndxGained, b.stages[mon].ndxFell = nil, nil end
    H.look(b)
  end
  return H
end

-- The wraps, once in a process. hub: battle_rules.lua's; hub.on.held is Held.new's while a session is open.
function Held.build(hub, require, wrap)
  local Rules, Gear = require("src.core.game5.battle.Rules"), require("src.core.game5.battle.Gear")
  local dice = require("src.core.game5.battle.Random").dice
  local function live(b) return hub.on and b and b.ndxField and hub.on.held end
  local function K() return hub.on.K end
  -- Utility Umbrella: neither rain nor sun
  local function dry(H, b, mon) return (b.weather == "rain" or b.weather == "sun") and H.has(b, mon, "utilityUmbrella") ~= nil end

  wrap(Gear, "stat", function(original)
    return function(b, mon, i, value)
      value = original(b, mon, i, value)
      local H = live(b)
      if not H then return value end
      if b.stages[mon].ndxBooster == i then value = H.paradox.raise(value, i == SPEED) end
      if not H.row(mon) then return value end
      if i == 6 and H.has(b, mon, "assaultVest") then return floor(value * 1.5) end
      if i == 4 and dry(H, b, mon) then
        local ability = Rules.ability(b, mon)
        if ability == SWIFT and b.weather == "rain" or ability == CHLOROPHYLL and b.weather == "sun" then return floor(value / 2) end
      end
      return value
    end
  end)
  wrap(Rules, "canUse", function(original)
    return function(b, mon, slot)
      local can, H = original(b, mon, slot), live(b)
      return can and not (H and H.has(b, mon, "assaultVest") and b:move(slot.id).category == 0)
    end
  end)

  -- ------- damage
  wrap(Rules, "multiplier", function(original)
    return function(b, move, target, source)
      local H = live(b)
      if not (H and source and H.has(b, target, "abilityShield")) then return original(b, move, target, source) end
      hub.tame = source
      local times = original(b, move, target, source)
      hub.tame = nil
      return times
    end
  end)
  wrap(Rules, "power", function(original)
    return function(b, source, target, move, factor)
      local H = live(b)
      if not H then return original(b, source, target, move, factor) end
      b.stages[target].ndxFactor = factor
      local weather = b.weather
      if (move.kind == FIRE or move.kind == WATER) and dry(H, b, target) then b.weather = nil end
      if H.has(b, target, "abilityShield") then hub.tame = source end
      local power = original(b, source, target, move, factor)
      b.weather, hub.tame = weather, nil
      return power
    end
  end)
  wrap(Gear, "power", function(original)
    return function(b, source, target, move, power, factor)
      local H = live(b)
      if not H then return original(b, source, target, move, power, factor) end
      local s, t = b.stages[source], b.stages[target]
      local effect, set = H.has(b, source), move.id == 165 or FIXED[move.effect]
      local kind = effect and effect.kind
      if set or factor <= 0 then kind = nil end
      if kind == "gem" and H.types[effect.type] == move.kind and s.gemMove ~= move then
        s.ndxGem = H.spend(b, source)
        -- the engine's own mark: every hit of this use is stronger
        if s.action == move then s.gemMove = move else power = power * 1.5 end
      elseif kind == "boostType" and H.types[effect.type] == move.kind then power = power * effect.mult
      elseif kind == "punchingGlove" and H.punch[move.id] then power = power * 1.1
      elseif kind == "speciesType" then
        local dex, mine, fits = H.dexOf(source.id), false, false
        for _, one in ipairs(effect.species) do mine = mine or one == dex end
        for _, one in ipairs(effect.types) do fits = fits or H.types[one] == move.kind end
        if mine and fits then power = power * effect.mult end
      end
      local berry = not set and factor > 1 and not t.substitute and H.has(b, target, "berryResist")
      if berry and H.types[berry.type] == move.kind then
        t.ndxSoftened = H.spend(b, target)
        power = power / 2
      end
      return original(b, source, target, move, power, factor)
    end
  end)
  wrap(Rules, "hits", function(original)
    return function(b, source, move)
      local n, H = original(b, source, move), live(b)
      if H and move.hits == 82 and n < 4 and Rules.ability(b, source) ~= SKILL_LINK and H.has(b, source, "loadedDice") then return 3 + dice(2) end
      return n
    end
  end)
  wrap(Rules, "afterHit", function(original)
    return function(b, source, target, move, damage)
      local H = live(b)
      if not H then return original(b, source, target, move, damage) end
      local s, t = b.stages[source], b.stages[target]
      local gem, berry, blocked = s.ndxGem, t.ndxSoftened, t.subHit
      s.ndxGem, t.ndxSoftened = nil, nil
      if gem then K().tell(b, "The " .. H.name(b, gem) .. " strengthened " .. move.name .. "'s power!") end
      if berry then K().tell(b, "The " .. H.name(b, berry) .. " weakened the damage to " .. K().called(b, target) .. "!") end
      original(b, source, target, move, damage)
      local effect = damage > 0 and not blocked and source ~= target and target.hp > 0 and H.has(b, target, "statOnHit")
      if effect and (effect.superEffective and (t.ndxFactor or 1) > 1 or effect.type and H.types[effect.type] == move.kind
          or effect.category and move.category == (effect.category == "physical" and 1 or 2)) then
        local stats = {}
        for name, by in pairs(effect.stats) do stats[STAT[name]] = by end
        H.raise(b, target, stats)
      end
    end
  end)

  -- ------- stats
  wrap(Rules, "change", function(original)
    return function(b, source, mon, which, delta, quiet)
      local H = live(b)
      if not H then return original(b, source, mon, which, delta, quiet) end
      local s = b.stages[mon]
      if source ~= mon and H.has(b, mon, "clearAmulet") and (Rules.ability(b, mon) == 126 and -delta or delta) < 0 then
        if not quiet then K().tell(b, K().called(b, mon) .. "'s " .. H.name(b, mon.item) .. " prevents its stats from being lowered!") end
        return false
      end
      local was = {}
      for i = 2, 8 do was[i] = s[i] or 0 end
      local changed = original(b, source, mon, which, delta, quiet)
      for i = 2, 8 do
        local by = (s[i] or 0) - was[i]
        if by < 0 then s.ndxFell = true
        elseif by > 0 then
          local name = K().STATS[which]
          s.ndxGained = s.ndxGained or {}
          s.ndxGained[name] = (s.ndxGained[name] or 0) + by
        end
      end
      return changed
    end
  end)

  -- ------- coming out, and the end of a turn
  wrap(Rules, "enter", function(original)
    return function(b, mon)
      local H = live(b)
      if not (H and H.has(b, mon, "heavyDutyBoots")) then return original(b, mon) end
      local side = Rules.side(b, mon)
      if side.toxic and K().is(b, mon, POISON) and K().grounded(b, mon) then side.toxic = nil end
      local rocks, spikes, toxic = side.rocks, side.spikes, side.toxic
      side.rocks, side.spikes, side.toxic = nil, nil, nil
      original(b, mon)
      side.rocks, side.spikes, side.toxic = rocks, spikes, toxic
    end
  end)
  -- Safety Goggles in sand and hail: the residual's first question is the Ability, and battle_rules.lua
  -- answers that one with Overcoat
  wrap(Rules, "residual", function(original)
    return function(b, mon)
      local H = live(b)
      if H and mon.hp > 0 and (b.weather == "sand" or b.weather == "hail") and H.has(b, mon, "safetyGoggles") then hub.first = mon end
      original(b, mon)
      hub.first = nil
    end
  end)
end

return Held
