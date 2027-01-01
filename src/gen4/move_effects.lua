-- What a newer move does on HeartGold / SoulSilver: an entry for each, in the shape of the engine's
-- own (src/core/game4/battle/Effects.lua says which functions an entry may have and when they run).
-- src/gen4/battle_rules.lua hands them to the battle; what lasts lives on the battle's own tables:
--   mon.volatile.ndx*          gone when it leaves
--   side.state.ndx*            one side: the web, Aurora Veil, a guard, what waits for the next one
--   battle.field.ndx*          both sides: the terrain, the rooms
-- Nothing is ever written on a party Pokemon's record.
--
-- E is the engine: require'd modules by name, and native(number), the cartridge's own entry.
return function(E)
  local Abilities, Ailments, Change, Field, Holding, HeldItems, ItemList, Stats, Types, Wards, Words =
    E.Abilities, E.Ailments, E.Change, E.Field, E.Holding, E.HeldItems, E.ItemList, E.Stats, E.Types, E.Wards, E.Words
  local native = E.native
  local floor, max, min = math.floor, math.max, math.min
  local M = { rules = {}, moves = {} }
  local rules = M.rules

  -- ------- telling and asking
  local FAILED = 796
  local function failed() return "Failed.", FAILED end
  -- words of ours, with the cartridge's own apostrophe
  local function typed(text) return (text:gsub("'", "’")) end
  local function tell(a, text, mon)
    text = typed(text)
    a.say(text, { text = text }, mon)
  end
  M.tell = tell
  -- a move that does nothing, with words of its own
  local function refuse(a, text, mon)
    a.failed = true
    E.Carry.stop(a.user)
    text = typed(text)
    return text, { text = text }, mon
  end
  M.refuse = refuse
  local function turn(a) return a.battle and a.battle.turns or 0 end
  local nowhere = {}
  local function field(a) return a.battle and a.battle.field or nowhere end
  local function sideOf(a, mon) return a.battle and a.battle:sideOf(mon).state or {} end
  local function against(a, mon) return a.battle and a.battle:sideAgainst(mon).state or {} end
  local function everyone(a) return a.battle and a.battle:mons() or { a.user, a.target } end
  local function partner(a, mon) return a.battle and a.battle:_partner(mon) or nil end
  local function team(a)
    local other = partner(a, a.user)
    return other and { a.user, other } or { a.user }
  end
  local function waits(a, mon) return mon.volatile.pending ~= nil end
  -- the key of its ability, the newer ones' too (abilities.lua). by: who asks, and may break it
  local function key(mon, by)
    local hub = Abilities.__ndxAbilities
    return hub and hub.on and (hub.key(mon, by)) or nil
  end
  -- Sheer Force takes the added effect of this attack
  local function sheer(a) return a.ndxAdded ~= nil and key(a.user) == "SHEER_FORCE" end
  -- its type does nothing to the target
  local function useless(a) return Types.multiplier(a.move.type, a.target, a.user) == 0 end
  -- the form of a battle it is in (ability_rules.lua's shapes), by its id
  local function shape(mon)
    local hub = Abilities.__ndxAbilities
    local row = hub and hub.on and hub.on.shapes and hub.on.shapes.byNumber[mon.species]
    return row and row.id or nil
  end
  -- fn(), with a Comatose mon as one that sleeps. Of itself it isn't told that it is fast asleep.
  local function dozing(a, mon, fn)
    if mon.status or key(mon, a.user) ~= "COMATOSE" then return fn() end
    local told = a.opts.alreadySpent
    a.opts.alreadySpent = told or mon == a.user
    mon.status = "sleep"
    local one, two, three, four = fn()
    mon.status, a.opts.alreadySpent = nil, told
    return one, two, three, four
  end
  local function bound(mon) return mon.ndxTera ~= nil or mon.ability == Abilities.MULTITYPE or mon.holds ~= nil and mon.holds.id == 112 end
  -- once for a use of the move, whoever and however often it hits
  local function once(a, key)
    local tally = a.user.volatile.tally
    if not tally then return true end
    if tally[key] then return false end
    tally[key] = true
    return true
  end
  local function comes(a, chance)
    if chance >= 100 then return true end
    return a.random(100) <= chance * (Abilities.of(a.user) == Abilities.SERENE_GRACE and 2 or 1)
  end
  -- an added effect gets through to the target
  local function open(a)
    return a.target.hp > 0 and not Wards.covers(a.target) and Abilities.of(a.target, a.user) ~= Abilities.SHIELD_DUST
      and not (E.holds and E.holds(a.target, "covertCloak")) and not sheer(a)
  end
  local function heal(mon, amount)
    if mon.volatile.healBlock then
      local text = E.called(mon) .. " was prevented from healing!"
      return { text, { text = text }, mon }
    end
    if mon.hp >= mon.maxHp then return { "HP is full.", 187, mon } end
    mon.hp = min(mon.maxHp, mon.hp + max(1, floor(amount)))
    return { "Recovered HP.", 184, mon }
  end
  local function lose(mon, amount) mon.hp = max(0, mon.hp - max(1, floor(amount))) end
  local function terrain(a) local t = field(a).ndxTerrain; return t and t.kind end
  M.terrain = terrain
  local function types(mon, first, second)
    if mon.ndxTera then return end
    mon.volatile.born = mon.volatile.born or { mon.primary, mon.secondary }
    mon.primary, mon.secondary, mon.volatile.ndxType3 = first, second or first, nil
  end
  local function typeName(a, kind) return a.opts.cart and E.message(a.opts.cart, 735, kind) or "" end
  local function turned(a, change) a.move = setmetatable(change, { __index = a.move }) end

  -- a status move told line by line. fn(a, line) returns false to fail; line(words, id, mon, value),
  -- or line(text, nil, mon) for words of ours
  local function status(fn, more)
    local entry = more or {}
    entry.status = function(a)
      local lines = {}
      local function line(words, id, mon, value) 
        if not id then words = typed(words) end
        lines[#lines + 1] = { words, id or { text = words }, mon, value }
      end
      if fn(a, line) == false then return failed() end
      if #lines == 0 then return "Nothing happened.", 795 end
      return Words.several(lines)
    end
    return entry
  end
  -- stats: { attack = 1 }. In the cartridge's order; a stat at its limit only speaks when nothing moved.
  local ORDER = { "attack", "defense", "speed", "specialAttack", "specialDefense", "accuracy", "evasion" }
  local function shift(a, mon, stats, line)
    local still, any
    for _, stat in ipairs(ORDER) do
      if stats[stat] then
        local row, moved = Change(a, mon, stat, stats[stat])
        if moved then line(unpack(row, 1, 4)) any = true else still = still or row end
      end
    end
    if not any and still then line(unpack(still, 1, 4)) end
    return any
  end
  M.shift = shift
  -- the same as an attack's extra effect: nothing is said when it can't
  local function nudge(a, mon, stats)
    for _, stat in ipairs(ORDER) do
      local by = stats[stat]
      if by then
        local moved
        if mon == a.user then
          local old = mon.stages[stat] or 0
          mon.stages[stat] = max(-6, min(6, old + by))
          moved = mon.stages[stat] ~= old
        else moved = Stats.boost(mon, stat, by) end
        if moved then a.say("", by == 1 and 750 or by > 1 and 753 or by == -1 and 762 or 765, mon, stat) end
      end
    end
  end

  -- ------- parts that many share
  local KINDS = { BURN = "burn", PARALYSIS = "paralyze", POISON = "poison", TOXIC = "toxic", SLEEP = "sleep", FREEZE = "freeze" }
  local function ail(a, kind)
    if kind == "CONFUSION" then a.say(native(76).after(a)) return end
    if kind == "FREEZE" and a.weather == "sun" then return end
    a.say(Ailments.give(a, KINDS[kind]))
  end
  local function flinch(a) native(31).after(a) end
  local function trap(a)
    local v = a.target.volatile
    if a.target.hp > 0 and not Wards.covers(a.target) and not v.trapped then
      v.trapped, v.captor = true, a.user
      a.say(a.target.name .. " cannot escape.", 408, a.target)
    end
  end
  local function drain(a, percent)
    local dealt = a.damage
    a.damage = floor(dealt * percent / 50)
    a.say(native(3).hit(a))
    a.damage = dealt
  end
  local RECOIL = { [25] = 48, [33] = 198, [50] = 269 }
  local function clear(state)
    local any
    for _, key in ipairs({ "spikes", "toxicSpikes", "stealthRock", "ndxWeb" }) do
      if (state[key] or 0) > 0 then state[key], any = key == "spikes" and 0 or nil, true end
    end
    return any
  end
  local function certainHit(a)
    a.crits = not Abilities.noCritical(a) and (Field.state(a.target).luckyChant or 0) <= 0
  end
  local function pivot(a)
    if a.user.hp > 0 and a.battle and a.battle:_canPivot(a.user) then a.user.volatile.pivoting = true end
  end
  local function double(cond) return { power = function(a, power) return cond(a) and power * 2 or power end } end
  local function raised(mon)
    local n = 0
    for _, stage in pairs(mon.stages) do n = n + max(0, stage) end
    return n
  end
  local function speed(a, mon) return a.battle and a.battle:_speed(mon) or Stats.stat(mon, "speed") end
  local function berry(a, mon)
    local id = Holding.of(a.battle, mon)
    local kind = id and ItemList.base(id)
    return kind and kind >= 149 and kind <= 212 and id or nil
  end
  local function eat(a, mon)
    local id = berry(a, mon)
    if not id then return false end
    local data = Holding.data(a.opts.cart, id)
    Holding.spend(a.opts.cart, a.battle, mon)
    tell(a, E.called(mon) .. " ate its " .. Holding.name(a.opts.cart, id) .. "!", mon)
    if Holding.able(mon) then HeldItems.feel(a, mon, id, data.eaten, data.amount) end
    return true
  end
  -- stats that are swapped or shared stay so until it leaves (put back in battle_rules.lua)
  local function own(mon, stat, value)
    mon.ndxOwn = mon.ndxOwn or {}
    if mon.ndxOwn[stat] == nil then mon.ndxOwn[stat] = mon[stat] end
    mon[stat] = max(1, floor(value))
  end

  -- ------- power
  rules.HEX = double(function(a) return a.target.status ~= nil or key(a.target, a.user) == "COMATOSE" end)
  rules.VENOSHOCK = double(function(a) return Ailments.poisoned(a.target) end)
  rules.ACROBATICS = double(function(a) return a.user.holds == nil end)
  rules.RETALIATE = double(function(a) return sideOf(a, a.user).ndxFell == turn(a) - 1 end)
  rules.STOMPING_TANTRUM = double(function(a) return a.user.volatile.ndxFailed == turn(a) - 1 end)
  rules.FICKLE_BEAM = double(function(a)
    if a.random(100) > 30 then return false end
    tell(a, E.called(a.user) .. " is going all out for this attack!", a.user)
    return true
  end)
  rules.BOLT_BEAK = double(function(a) return waits(a, a.target) or a.target.volatile.arrived == turn(a) and turn(a) > 1 end)
  rules.FISHIOUS_REND = rules.BOLT_BEAK
  local function fusion(kind)
    return { power = function(a, power)
      local last = field(a).ndxFusion
      return last and last.turn == turn(a) and last.kind ~= kind and power * 2 or power
    end, landed = function(a) field(a).ndxFusion = { turn = turn(a), kind = kind } end }
  end
  rules.FUSION_FLARE, rules.FUSION_BOLT = fusion("flare"), fusion("bolt")
  M.moves.ROUND = { power = function(a, power)
    local before = field(a).ndxRound == turn(a)
    field(a).ndxRound = turn(a)
    return before and power * 2 or power
  end }
  rules.ECHOED_VOICE = { power = function(a, power)
    local f, now = field(a), turn(a)
    local echo = f.ndxEcho
    if not echo or echo.turn < now - 1 then echo = { turn = now, count = 1 }
    elseif echo.turn == now - 1 then echo = { turn = now, count = min(5, echo.count + 1) } end
    f.ndxEcho = echo
    return power * echo.count
  end }
  -- three times with 20 each by Ash-Greninja
  local function ash(mon) return shape(mon) == "GRENINJA_ASH" and not mon.volatile.original end
  M.moves.WATER_SHURIKEN = { before = function(a) if ash(a.user) then turned(a, { power = 20 }) end end,
    hits = function(a) return ash(a.user) and 3 or native(29).hits(a) end }
  rules.STORED_POWER = { power = function(a, power) return power + 20 * raised(a.user) end }
  rules.POWER_TRIP = rules.STORED_POWER
  local function heft(a)
    local times = a.user.weight / max(1, a.target.weight)
    return times >= 5 and 120 or times >= 4 and 100 or times >= 3 and 80 or times >= 2 and 60 or 40
  end
  rules.HEAVY_SLAM, rules.HEAT_CRASH = { power = heft }, { power = heft }
  rules.ELECTRO_BALL = { power = function(a)
    local times = speed(a, a.user) / max(1, speed(a, a.target))
    return times >= 4 and 150 or times >= 3 and 120 or times >= 2 and 80 or times >= 1 and 60 or 40
  end }
  rules.RAGE_FIST = { power = function(a, power) return min(350, power + 50 * E.hitsTaken(a.battle, a.user)) end }
  rules.LAST_RESPECTS = { power = function(a, power) return power + 50 * min(100, sideOf(a, a.user).ndxFallen or 0) end }
  rules.COLLISION_COURSE = { scale = function(a) return a.multiple > 1 and 5461 / 4096 or 1 end }
  rules.ELECTRO_DRIFT = rules.COLLISION_COURSE
  M.moves.GRAV_APPLE = { power = function(a, power) return (field(a).gravity or 0) > 0 and floor(power * 1.5) or power end }
  M.moves.PSYBLADE = { power = function(a, power) return terrain(a) == "ELECTRIC" and floor(power * 1.5) or power end }
  -- the engine halves Water in the sun: three times that is half as much again
  M.moves.HYDRO_STEAM = { scale = function(a) return a.weather == "sun" and 3 or 1 end }
  rules.TERRAIN_PULSE = { before = function(a)
    local kind = Field.grounded(a.user) and M.TERRAINS[terrain(a)]
    if kind then turned(a, { type = kind.type, power = a.move.power * 2 }) end
  end }
  rules.RISING_VOLTAGE = double(function(a) return terrain(a) == "ELECTRIC" and Field.grounded(a.target) end)
  -- (wide: both foes of a double battle, asked of whoever uses it)
  rules.EXPANDING_FORCE = { power = function(a, power)
    return terrain(a) == "PSYCHIC" and Field.grounded(a.user) and floor(power * 1.5) or power
  end, wide = function(user)
    local t = Field.over(user).ndxTerrain
    return t ~= nil and t.kind == "PSYCHIC" and Field.grounded(user)
  end }

  -- ------- which stats count
  rules.FOUL_PLAY = { basis = function(a) a.attack = a.target.attack end,
    stage = function(a, mon, stat, original)
      if mon == a.user then return original(a, a.target, stat) end
      return original(a, mon, stat)
    end }
  rules.BODY_PRESS = { basis = function(a) a.attack = a.user.defense end,
    stage = function(a, mon, stat, original) return original(a, mon, mon == a.user and "defense" or stat) end }
  rules.PSYSHOCK = { onDefense = true, basis = function(a) a.defense = a.target.defense end,
    stage = function(a, mon, stat, original) return original(a, mon, mon == a.target and "defense" or stat) end }
  rules.SECRET_SWORD, M.moves.PSYSTRIKE = rules.PSYSHOCK, rules.PSYSHOCK
  rules.SACRED_SWORD = { stage = function(a, mon, stat, original) return mon == a.target and 0 or original(a, mon, stat) end }
  rules.DARKEST_LARIAT, rules.CHIP_AWAY = rules.SACRED_SWORD, rules.SACRED_SWORD
  -- whichever of the two would hurt more
  local function stronger(a)
    local user = a.user
    return user.attack * Stats.factor(user, "attack") > user.specialAttack * Stats.factor(user, "specialAttack")
  end
  M.moves.PHOTON_GEYSER = { before = function(a) if stronger(a) then turned(a, { category = 0 }) end end, breaks = true }
  M.moves.SHELL_SIDE_ARM = { before = function(a)
    local user, target = a.user, a.target
    local touch = user.attack * Stats.factor(user, "attack") / max(1, target.defense * Stats.factor(target, "defense"))
    local shot = user.specialAttack * Stats.factor(user, "specialAttack") / max(1, target.specialDefense * Stats.factor(target, "specialDefense"))
    if touch > shot then turned(a, { category = 0, contact = true }) end
  end }

  -- ------- critical hits
  for _, name in ipairs({ "FROST_BREATH", "STORM_THROW", "WICKED_BLOW", "FLOWER_TRICK", "SURGING_STRIKES" }) do
    rules[name] = { reaches = certainHit }
  end
  rules.LASER_FOCUS = status(function(a, line)
    a.user.volatile.ndxFocus = turn(a) + 1
    line(E.called(a.user) .. " concentrated intensely!", nil, a.user)
  end)

  -- ------- a fixed amount
  M.moves.NATURES_MADNESS, M.moves.RUINATION = native(40), native(40)
  rules.FINAL_GAMBIT = { silent = true, damage = function(a) a.staked = a.user.hp return a.user.hp end,
    hit = function(a) a.user.hp = 0 end }

  -- ------- what it takes to be used
  rules.FIRST_IMPRESSION = { before = native(158).before }
  rules.GIGATON_HAMMER = {} -- battle_rules.lua keeps it from being chosen twice in a row
  rules.SYNCHRONOISE = { fails = function(a)
    return not (Types.is(a.target, a.user.primary) or Types.is(a.target, a.user.secondary))
  end }
  rules.SHELL_TRAP = { before = function(a)
    local struck = a.user.volatile.struck
    if not (struck and struck.physical) then return refuse(a, E.called(a.user) .. "'s shell trap didn't work!", a.user) end
  end }
  -- (a type hint asks for the type too, and has nothing to say it with)
  M.moves.AURA_WHEEL = { before = function(a)
    if shape(a.user) == "MORPEKO_HANGRY" then turned(a, { type = 17 })
    elseif a.say and a.user.species ~= E.slotOf("MORPEKO") then
      return refuse(a, "But " .. E.called(a.user) .. " can't use the move!", a.user)
    end
  end }
  rules.BELCH = { before = function(a)
    if E.berriesEaten(a.battle, a.user) == 0 then return failed() end
  end }
  M.moves.HYPERSPACE_FURY = { lifts = true, before = function(a)
    if a.user.species ~= E.slotOf("HOOPA_UNBOUND") then
      return refuse(a, "But " .. E.called(a.user) .. " can't use the move!", a.user)
    end
  end }
  local function spends(kind, words)
    return { before = function(a) if not Types.is(a.user, kind) then return failed() end end,
      hit = function(a)
        local user = a.user
        local first = user.primary ~= kind and user.primary or user.secondary ~= kind and user.secondary or 0
        types(user, first)
        tell(a, E.called(user) .. words, user)
      end }
  end
  rules.BURN_UP, rules.DOUBLE_SHOCK = spends(10, " burned itself out!"), spends(13, " used up all its electricity!")
  rules.STEEL_ROLLER = { before = function(a) if not terrain(a) then return failed() end end,
    hit = function(a) M.endTerrain(a) end }
  rules.ICE_SPINNER = { hit = function(a) M.endTerrain(a) end }

  -- ------- types
  rules.FLYING_PRESS = { typed = function(a) return Types.multiplier(2, a.target, a.user) end }
  M.moves.FREEZE_DRY = { typed = function(a) return Types.is(a.target, 11) and 4 or 1 end }
  rules.REVELATION_DANCE = { before = function(a) turned(a, { type = a.user.primary }) end }
  local function formType(list)
    return function(a)
      for id, kind in pairs(list) do
        if a.user.species == E.slotOf(id) then return turned(a, { type = kind }) end
      end
    end
  end
  -- Of one that has Terastallized (src/gen4/power_ups.lua: `ndxTera`, whose `number` the Stellar type lacks). An
  -- attack of the Stellar type is as good against every type, and better against whoever has Terastallized.
  local STELLAR = 9
  local function stellar(a, power)
    a.ndxStellar = true
    turned(a, { type = STELLAR, power = power, category = stronger(a) and 0 or 1 })
  end
  local function typed(a) return a.ndxStellar and a.target.ndxTera and 2 or 1 end
  M.moves.TERA_BLAST = { typed = typed, before = function(a)
    local tera = a.user.ndxTera
    if tera and not tera.number then return stellar(a, 100) end
    if tera then turned(a, { type = tera.number }) end
    if stronger(a) then turned(a, { category = 0 }) end
  end, hit = function(a)
    if a.ndxStellar and once(a, "ndxDrained") then nudge(a, a.user, { attack = -1, specialAttack = -1 }) end
  end }
  M.moves.TERA_STARSTORM = { typed = typed, before = function(a)
    if a.user.species == E.slotOf("TERAPAGOS_STELLAR") then stellar(a) end
  end }
  M.moves.IVY_CUDGEL = { before = formType({ OGERPON_WELLSPRING_MASK = 11, OGERPON_HEARTHFLAME_MASK = 10, OGERPON_CORNERSTONE_MASK = 5,
    OGERPON_WELLSPRING_MASK_TERA = 11, OGERPON_HEARTHFLAME_MASK_TERA = 10, OGERPON_CORNERSTONE_MASK_TERA = 5 }) }
  local memories = { SILVALLY_FAIRY = E.FAIRY }
  for kind, name in pairs({ "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL", [10] = "FIRE",
    [11] = "WATER", [12] = "GRASS", [13] = "ELECTRIC", [14] = "PSYCHIC", [15] = "ICE", [16] = "DRAGON", [17] = "DARK" }) do
    memories["SILVALLY_" .. name] = kind
  end
  M.moves.MULTI_ATTACK = { before = formType(memories) }
  M.moves.TECHNO_BLAST = { before = formType({ GENESECT_BURN = 10, GENESECT_DOUSE = 11, GENESECT_SHOCK = 13, GENESECT_CHILL = 15 }) }
  M.moves.RAGING_BULL = { reaches = native(186).reaches,
    before = formType({ TAUROS_PALDEA_COMBAT_BREED = 1, TAUROS_PALDEA_BLAZE_BREED = 10, TAUROS_PALDEA_AQUA_BREED = 11 }) }
  local function becomes(kind)
    return status(function(a, line)
      local target = a.target
      if Wards.covers(target) or bound(target) or target.primary == kind and target.secondary == kind then return false end
      types(target, kind)
      line(E.called(target) .. " transformed into the " .. typeName(a, kind) .. " type!", nil, target)
    end)
  end
  rules.SOAK, rules.MAGIC_POWDER = becomes(11), becomes(14)
  local function adds(kind)
    return status(function(a, line)
      local target = a.target
      if Wards.covers(target) or Types.is(target, kind) or target.volatile.ndxType3 == kind or bound(target) then return false end
      if target.primary == target.secondary then types(target, target.primary, kind)
      else target.volatile.ndxType3 = kind end
      line(typeName(a, kind) .. " type was added to " .. E.called(target) .. "!", nil, target)
    end)
  end
  rules.TRICK_OR_TREAT, rules.FORESTS_CURSE = adds(7), adds(12)
  rules.REFLECT_TYPE = status(function(a, line)
    if bound(a.user) then return false end
    types(a.user, a.target.primary, a.target.secondary)
    line(E.called(a.user) .. " became the same type as " .. E.called(a.target) .. "!", nil, a.user)
  end)
  rules.ELECTRIFY = status(function(a, line)
    if Wards.covers(a.target) or not waits(a, a.target) then return false end
    a.target.volatile.ndxElectrified = turn(a)
    line(E.called(a.target) .. "'s moves have been electrified!", nil, a.target)
  end)
  local DELUGE = "A deluge of ions showers the battlefield!"
  rules.ION_DELUGE = status(function(a, line)
    field(a).ndxDeluge = turn(a)
    line(DELUGE)
  end)
  rules.PLASMA_FISTS = { hit = function(a)
    if field(a).ndxDeluge ~= turn(a) then field(a).ndxDeluge = turn(a) tell(a, DELUGE) end
  end }
  rules.POWDER = status(function(a, line)
    if Wards.covers(a.target) or a.target.volatile.ndxPowder == turn(a) then return false end
    a.target.volatile.ndxPowder = turn(a)
    line(E.called(a.target) .. " is covered in powder!", nil, a.target)
  end)
  rules.TAR_SHOT = status(function(a, line)
    if Wards.covers(a.target) then return false end
    shift(a, a.target, { speed = -1 }, line)
    if not a.target.volatile.ndxTar then
      a.target.volatile.ndxTar = true
      line(E.called(a.target) .. " became weaker to fire!", nil, a.target)
    end
  end)

  -- ------- after the hit
  rules.FELL_STINGER = { hit = function(a) if a.target.hp <= 0 and a.user.hp > 0 then nudge(a, a.user, { attack = 3 }) end end }
  rules.CLEAR_SMOG = { after = function(a)
    local any
    for stat, stage in pairs(a.target.stages) do if stage ~= 0 then a.target.stages[stat], any = 0, true end end
    if any then tell(a, E.called(a.target) .. "'s stat changes were removed!", a.target) end
  end }
  rules.DIRE_CLAW = { after = function(a)
    if open(a) and comes(a, 50) then ail(a, ({ "POISON", "PARALYSIS", "SLEEP" })[a.random(3)]) end
  end }
  rules.SPARKLING_ARIA = { after = function(a)
    if a.target.status ~= "burn" then return end
    Ailments.cure(a.target)
    tell(a, E.called(a.target) .. "'s burn was healed.", a.target)
  end }
  local function half(a)
    if a.user.hp > 0 and Abilities.of(a.user) ~= Abilities.MAGIC_GUARD and once(a, "ndxHalf") then
      lose(a.user, math.ceil(a.user.maxHp / 2))
      tell(a, E.called(a.user) .. " cut its own HP to power up its move!", a.user)
    end
  end
  rules.MIND_BLOWN, rules.CHLOROBLAST = { hit = half, miss = half }, { hit = half }
  rules.INCINERATE = { after = function(a)
    local id = berry(a, a.target) or E.holds and E.holds(a.target, "gem") and Holding.of(a.battle, a.target)
    if not id or Abilities.of(a.target, a.user) == Abilities.STICKY_HOLD then return end
    Holding.take(a.opts.cart, a.battle, a.target)
    tell(a, E.called(a.target) .. "'s " .. Holding.name(a.opts.cart, id) .. " was burned up!", a.target)
  end }
  -- (only what Thousand Waves does is no added effect)
  local function shackles(a) if open(a) then trap(a) end end
  rules.SPIRIT_SHACKLE, rules.ANCHOR_SHOT, rules.THOUSAND_WAVES = { landed = shackles }, { landed = shackles }, { landed = trap }
  rules.JAW_LOCK = { landed = function(a)
    trap(a)
    if a.user.hp > 0 and not a.user.volatile.trapped then a.user.volatile.trapped, a.user.volatile.captor = true, a.target end
  end }
  rules.CORE_ENFORCER = { landed = function(a)
    local target = a.target
    if waits(a, target) or target.volatile.suppressed or bound(target) or Wards.covers(target) then return end
    target.volatile.suppressed = true
    a.say(target.name .. "'s ability was suppressed!", 1012, target)
  end }
  rules.EERIE_SPELL = { landed = function(a)
    local target = a.target
    local last = target.volatile.lastMove
    if not last or (target.pp[last] or 0) <= 0 or not open(a) then return end
    target.pp[last] = max(0, target.pp[last] - 3)
    for _, mv in ipairs(target.moves) do
      if mv.key == last then tell(a, "It reduced the PP of " .. E.called(target) .. "'s " .. mv.name .. "!", target) end
    end
  end }
  rules.THROAT_CHOP = { landed = function(a)
    if open(a) then a.target.volatile.ndxMute = turn(a) + 1 end
  end }
  rules.SALT_CURE = { landed = function(a)
    if not open(a) or a.target.volatile.ndxSalt then return end
    a.target.volatile.ndxSalt = true
    tell(a, E.called(a.target) .. " is being salt cured!", a.target)
  end }
  M.moves.SYRUP_BOMB = { landed = function(a)
    if not open(a) or a.target.volatile.ndxSyrup then return end
    a.target.volatile.ndxSyrup = 3
    tell(a, E.called(a.target) .. " got covered in sticky candy syrup!", a.target)
  end }
  rules.GLAIVE_RUSH = { hit = function(a) a.user.volatile.ndxOpen = turn(a) + 1 end }
  rules.SPECTRAL_THIEF = { reaches = function(a)
    if useless(a) then return end
    local any
    for stat, stage in pairs(a.target.stages) do
      if stage > 0 then
        a.user.stages[stat], a.target.stages[stat], any = min(6, (a.user.stages[stat] or 0) + stage), 0, true
      end
    end
    if any then tell(a, E.called(a.user) .. " stole the target's boosted stats!", a.user) end
  end }
  local function ground(a)
    local target = a.target
    local volatile = target.volatile
    if volatile.ndxGrounded or Wards.covers(target) or Field.grounded(target) and E.Carry.away(target) ~= "air" then return end
    if E.Carry.away(target) == "air" then E.Carry.stop(target) end
    volatile.risen, volatile.ndxLifted, volatile.ndxGrounded = nil, nil, true
    if target.ability == Abilities.LEVITATE then Abilities.change(target, 0) end
    return true
  end
  -- the sky's own: sure in the rain; Hurricane is Thunder's equal in the sun as well
  M.moves.HURRICANE = { accuracy = native(152).accuracy }
  local function rains(a, value) return a.weather == "rain" and 0 or value end
  M.moves.BLEAKWIND_STORM, M.moves.WILDBOLT_STORM, M.moves.SANDSEAR_STORM = { accuracy = rains }, { accuracy = rains }, { accuracy = rains }
  M.moves.AUTOTOMIZE = status(function(a, line)
    local user = a.user
    if (user.stages.speed or 0) >= 6 then return failed() end
    shift(a, user, { speed = 2 }, line)
    user.volatile.ndxLight = (user.volatile.ndxLight or 0) + 1000
    line(E.called(user) .. " became nimble!", nil, user)
  end)
  rules.SMACK_DOWN = { landed = function(a)
    if ground(a) then tell(a, E.called(a.target) .. " fell straight down!", a.target) end
  end }
  -- it reaches what flies, and brings it down
  rules.THOUSAND_ARROWS = { reaches = function(a) a.fell = ground(a) end, landed = function(a)
    if a.fell then tell(a, E.called(a.target) .. " fell straight down!", a.target) end
  end }
  M.moves.FLAME_BURST = { hit = function(a)
    local other = partner(a, a.target)
    if other and Abilities.of(other) ~= Abilities.MAGIC_GUARD then
      lose(other, other.maxHp / 16)
      tell(a, "The bursting flame hit " .. E.called(other) .. "!", other)
    end
  end }
  M.moves.MAKE_IT_RAIN = { hit = function(a) if once(a, "ndxCoins") then a.say(native(34).hit(a)) end end }
  -- the cartridge's two screens, and the newer one
  local function breaks(a)
    native(186).reaches(a)
    local state = sideOf(a, a.target)
    if state.ndxVeil then
      state.ndxVeil = nil
      tell(a, "Aurora Veil wore off!")
    end
  end
  local function bites(a) if not useless(a) then breaks(a) end end
  M.moves.PSYCHIC_FANGS, M.moves.BRICK_BREAK = { reaches = bites }, { reaches = breaks }
  M.moves.RAGING_BULL.reaches = bites
  local function sweeps(a, mon)
    local state = sideOf(a, mon)
    if not state.ndxWeb then return end
    state.ndxWeb = nil
    tell(a, "The sticky web disappeared!")
  end
  M.moves.RAPID_SPIN = { hit = function(a)
    sweeps(a, a.user)
    return native(129).hit(a)
  end }
  M.moves.DEFOG = { status = function(a)
    sweeps(a, a.target)
    sweeps(a, a.user)
    M.endTerrain(a)
    local state = sideOf(a, a.target)
    if state.ndxVeil then
      state.ndxVeil = nil
      tell(a, "Aurora Veil wore off!")
    end
    return native(258).status(a)
  end }
  rules.MORTAL_SPIN = { hit = function(a) if not sheer(a) then return M.moves.RAPID_SPIN.hit(a) end end,
    after = function(a) ail(a, "POISON") end }
  local function lays(number) return { hit = function(a)
    if sheer(a) then return end
    local words, id, mon = native(number).status(a)
    if id ~= FAILED then a.say(words, id, mon) end
  end } end
  rules.CEASELESS_EDGE, rules.STONE_AXE = lays(112), lays(266)
  rules.POLLEN_PUFF = { before = function(a)
    if a.target ~= partner(a, a.user) then return end
    return unpack(heal(a.target, a.target.maxHp / 2), 1, 3)
  end }
  -- the battle is told once the move is over (battle_rules.lua)
  local function throws(a)
    local target = a.target
    if target.hp <= 0 or a.user.hp <= 0 or Wards.covers(target) or target.volatile.rooted or not a.battle
        or Abilities.of(target, a.user) == Abilities.SUCTION_CUPS or key(target, a.user) == "GUARD_DOG" then return end
    a.battle.ndxThrown = target
  end
  rules.DRAGON_TAIL, rules.CIRCLE_THROW = { landed = throws }, { landed = throws }
  rules.VOLT_SWITCH, rules.FLIP_TURN = native(228), native(228)

  -- ------- two turns, or a rest
  M.moves.SOLAR_BLADE = native(151)
  rules.PHANTOM_FORCE = native(272)
  M.moves.RAGING_FURY = native(27)
  M.moves.SKY_DROP = { before = native(155).before, fails = function(a) return Types.is(a.target, 2) end }
  local cloaked = native(75).before
  M.moves.FREEZE_SHOCK, M.moves.ICE_BURN = { before = cloaked }, { before = cloaked }
  rules.GEOMANCY = status(function(a, line)
    shift(a, a.user, { specialAttack = 2, specialDefense = 2, speed = 2 }, line)
  end, { before = function(a)
    -- told for moves of the cartridge by their effect, which this one hasn't got
    local words, id, mon = cloaked(a)
    if type(id) == "table" and id.lines and id.lines[1] then
      id.id, id.lines[1][2] = nil, { text = E.called(a.user) .. " is absorbing power!" }
    end
    return words, id, mon
  end })
  M.moves.ELECTRO_SHOT = { ownStats = true, before = function(a)
    local user, volatile = a.user, a.user.volatile
    local now = turn(a)
    local first = not volatile.rolling and volatile.released ~= now
    if first and a.weather == "rain" then
      volatile.released = now
      nudge(a, user, { specialAttack = 1 })
      return
    end
    local words, id, mon = native(151).before(a)
    if first and type(id) == "table" and id.lines and Stats.boost(user, "specialAttack", 1) then
      table.insert(id.lines, 2, { "", 750, user, "specialAttack" })
    end
    return words, id, mon
  end }

  -- ------- shields. An attack that is stopped feels the shield (battle_rules.lua asks here).
  M.SHIELDS = {
    KINGS_SHIELD = { attacks = true, stats = { attack = -1 } }, OBSTRUCT = { attacks = true, stats = { defense = -2 } },
    SILK_TRAP = { attacks = true, stats = { speed = -1 } }, SPIKY_SHIELD = { part = 8 },
    BANEFUL_BUNKER = { ailment = "poison" }, BURNING_BULWARK = { attacks = true, ailment = "burn" },
  }
  for name in pairs(M.SHIELDS) do
    -- in a row they work one time in 3, 9, 27 ...
    rules[name] = { chain = true, status = function(a)
      local random, chain = a.random, min(a.user.volatile.protectChain or 0, 6)
      a.random = function() return random(3 ^ chain) end
      local words, id, mon = native(111).status(a)
      a.random = random
      if id ~= FAILED then a.user.volatile.ndxShield = { kind = name, turn = turn(a) } end
      return words, id, mon
    end }
  end
  function M.punish(a, shield)
    local user, target = a.user, a.target
    if not a.move.contact or user.hp <= 0 then return end
    if shield.stats then
      for stat, by in pairs(shield.stats) do
        if not Abilities.keepsStat(user, stat) and Stats.boost(user, stat, by) then
          a.say("", by == -1 and 762 or 765, user, stat)
        end
      end
    elseif shield.part and Abilities.of(user) ~= Abilities.MAGIC_GUARD then
      lose(user, user.maxHp / shield.part)
      tell(a, E.called(user) .. " was hurt!", user)
    elseif shield.ailment and Ailments.afflict(user, shield.ailment, a.random, target, "touch", a.weather) then
      a.say(user.name .. " fell ill.", Ailments.text[shield.ailment], user)
    end
  end
  M.GUARDS = {
    QUICK_GUARD = function(move) return (move.priority or 0) > 0 end,
    WIDE_GUARD = function(move) return move.target == 4 or move.target == 8 end,
    CRAFTY_SHIELD = function(move) return move.category == 2 end,
  }
  for name in pairs(M.GUARDS) do
    rules[name] = status(function(a, line)
      local state = sideOf(a, a.user)
      state.ndxGuard = state.ndxGuard and state.ndxGuard.turn == turn(a) and state.ndxGuard or { turn = turn(a) }
      if state.ndxGuard[name] then return false end
      state.ndxGuard[name] = true
      line(a.move.name .. " protected the team!")
    end)
  end
  for _, name in ipairs({ "HYPERSPACE_HOLE", "MIGHTY_CLEAVE", "HYPER_DRILL" }) do M.moves[name] = { lifts = true } end
  rules.HYPERSPACE_HOLE = { lifts = true, reaches = function(a)
    a.target.volatile.protected, a.target.volatile.ndxShield = nil, nil
  end }

  -- ------- sides and field
  rules.STICKY_WEB = status(function(a, line)
    local state = against(a, a.user)
    if state.ndxWeb then return false end
    state.ndxWeb = 1
    line("A sticky web spreads out on the ground around the opposing team!")
  end)
  rules.AURORA_VEIL = status(function(a, line)
    local state = sideOf(a, a.user)
    if a.weather ~= "hail" or state.ndxVeil then return false end
    state.ndxVeil = 5 + (Holding.has(a.user, 97) or 0)
    line("Aurora Veil made the team stronger against attacks!")
  end)
  rules.COURT_CHANGE = status(function(a, line)
    local mine, theirs = sideOf(a, a.user), against(a, a.user)
    for _, key in ipairs({ "spikes", "toxicSpikes", "stealthRock", "ndxWeb", "reflect", "lightScreen", "mist",
        "safeguard", "tailwind", "luckyChant", "ndxVeil" }) do mine[key], theirs[key] = theirs[key], mine[key] end
    line(E.called(a.user) .. " swapped the battle effects affecting each side of the field!", nil, a.user)
  end)
  M.moves.TIDY_UP = status(function(a, line)
    local any = clear(sideOf(a, a.user))
    any = clear(against(a, a.user)) or any
    for _, mon in ipairs(everyone(a)) do
      if mon.volatile.substitute then mon.volatile.substitute, any = nil, true end
    end
    if any then line("Tidying up complete!") end
    shift(a, a.user, { attack = 1, speed = 1 }, line)
  end)
  M.TERRAINS = {
    ELECTRIC = { type = 13, boosts = true, on = "An electric current ran across the battlefield!", off = "The electricity disappeared from the battlefield." },
    GRASSY = { type = 12, boosts = true, on = "Grass grew to cover the battlefield!", off = "The grass disappeared from the battlefield." },
    MISTY = { type = E.FAIRY, on = "Mist swirled around the battlefield!", off = "The mist disappeared from the battlefield." },
    PSYCHIC = { type = 14, boosts = true, on = "The battlefield got weird!", off = "The weirdness disappeared from the battlefield!" },
  }
  for kind, row in pairs(M.TERRAINS) do
    rules[kind .. "_TERRAIN"] = status(function(a, line)
      if terrain(a) == kind then return false end
      field(a).ndxTerrain = { kind = kind, turns = E.holds and E.holds(a.user, "terrainExtender") and 8 or 5 }
      line(row.on)
    end)
  end
  function M.endTerrain(a)
    local kind = terrain(a)
    if not kind then return end
    field(a).ndxTerrain = nil
    tell(a, M.TERRAINS[kind].off)
  end
  M.ROOMS = {
    ndxMagicRoom = { "It created a bizarre area in which Pokémon's held items lose their effects!",
      "Magic Room wore off, and held items' effects returned to normal!" },
    ndxWonderRoom = { "It created a bizarre area in which Defense and Sp. Def stats are swapped!",
      "Wonder Room wore off, and Defense and Sp. Def stats returned to normal!" },
  }
  local function room(key)
    return status(function(a, line)
      local f = field(a)
      if f[key] then f[key] = nil line(M.ROOMS[key][2]) else f[key] = 5 line(M.ROOMS[key][1]) end
    end)
  end
  rules.MAGIC_ROOM, rules.WONDER_ROOM = room("ndxMagicRoom"), room("ndxWonderRoom")
  rules.FAIRY_LOCK = status(function(a, line)
    field(a).ndxLock = turn(a) + 1
    line("No one will be able to run away during the next turn!")
  end)

  -- ------- the cartridge's own, where they meet something newer
  local function sleeper(number, name)
    local own, entry = native(number), {}
    for part, value in pairs(own) do entry[part] = value end
    entry[name] = function(a) return dozing(a, a.user, function() return own[name](a) end) end
    return entry
  end
  M.moves.SLEEP_TALK, M.moves.SNORE = sleeper(97, "status"), sleeper(92, "before")
  M.moves.DREAM_EATER = { hit = native(8).hit, accuracy = function(a, value)
    return dozing(a, a.target, function() return native(8).accuracy(a, value) end)
  end }
  -- on a terrain: Thunderbolt, Energy Ball, Moonblast, Psychic
  local NATURE = { ELECTRIC = 85, GRASSY = 412, MISTY = 585, PSYCHIC = 94 }
  M.moves.NATURE_POWER = { status = function(a)
    local id = NATURE[terrain(a)]
    if not id then return native(173).status(a) end
    return "It turned into another move!",
      { lines = { { "", { id = 490, names = { a.move.name, Words.moveName(a.opts.cart, id) } } } }, calls = id }
  end }
  M.moves.SECRET_POWER = { after = function(a)
    local kind = terrain(a)
    if not kind then return native(197).after(a) end
    if kind == "ELECTRIC" then return Ailments.give(a, "paralyze") elseif kind == "GRASSY" then return Ailments.give(a, "sleep") end
    nudge(a, a.target, kind == "MISTY" and { specialAttack = -1 } or { speed = -1 })
  end }
  local camouflage = status(function(a, line)
    local user, kind = a.user, M.TERRAINS[terrain(a)].type
    if bound(user) or user.primary == kind and user.secondary == kind then return false end
    types(user, kind)
    line(E.called(user) .. " transformed into the " .. typeName(a, kind) .. " type!", nil, user)
  end)
  M.moves.CAMOUFLAGE = { status = function(a)
    return (terrain(a) and camouflage or native(213)).status(a)
  end }

  -- ------- healing
  -- the cartridge's hail with another name (battle_rules.lua). It fails only if it snows already.
  local function snows(a)
    local b = a.battle
    if not b or b.weather == "hail" and b.field.ndxSnow then return nil end
    b.weather, b.field.weatherTurns, b.field.ndxSnow = "hail", 5 + (Holding.has(a.user, 110) or 0), true
    local text = "It started to snow!"
    return text, { id = Field.begins.hail, text = text }
  end
  M.moves.SNOWSCAPE = status(function(a, line)
    local words, id = snows(a)
    if not words then return false end
    line(words, id)
  end)
  M.moves.HAIL = { status = function(a)
    local b = a.battle
    if b and b.field.ndxSnow then b.weather, b.field.weatherTurns, b.field.ndxSnow = nil, nil, nil end
    return native(164).status(a)
  end }
  local function heals(who, part)
    return status(function(a, line)
      local mon = who(a)
      if mon ~= a.user and Wards.covers(mon) then return false end
      line(unpack(heal(mon, mon.maxHp * (type(part) == "function" and part(a) or part)), 1, 3))
    end)
  end
  local function them(a) return a.target end
  M.moves.HEAL_PULSE = heals(them, function(a) return key(a.user) == "MEGA_LAUNCHER" and 3 / 4 or 1 / 2 end)
  M.moves.FLORAL_HEALING = heals(them, function(a) return terrain(a) == "GRASSY" and 2 / 3 or 1 / 2 end)
  M.moves.SHORE_UP = heals(function(a) return a.user end, function(a) return a.weather == "sand" and 2 / 3 or 1 / 2 end)
  M.moves.LIFE_DEW = status(function(a, line)
    for _, mon in ipairs(team(a)) do line(unpack(heal(mon, mon.maxHp / 4), 1, 3)) end
  end)
  rules.JUNGLE_HEALING = status(function(a, line)
    for _, mon in ipairs(team(a)) do
      if mon.status then Ailments.cure(mon) line(mon.name .. "'s status returned to normal!", 491, mon) end
      line(unpack(heal(mon, mon.maxHp / 4), 1, 3))
    end
  end)
  rules.TAKE_HEART = status(function(a, line)
    if a.user.status then Ailments.cure(a.user) line(a.user.name .. "'s status returned to normal!", 491, a.user) end
    shift(a, a.user, { specialAttack = 1, specialDefense = 1 }, line)
  end)
  rules.PURIFY = status(function(a, line)
    if not a.target.status or Wards.covers(a.target) then return false end
    Ailments.cure(a.target)
    line(a.target.name .. "'s status returned to normal!", 491, a.target)
    line(unpack(heal(a.user, a.user.maxHp / 2), 1, 3))
  end)
  rules.STRENGTH_SAP = status(function(a, line)
    local target = a.target
    if Wards.covers(target) or (target.stages.attack or 0) <= -6 then return false end
    local amount = max(1, floor(target.attack * Stats.factor(target, "attack")))
    shift(a, target, { attack = -1 }, line)
    if Abilities.of(target, a.user) == Abilities.LIQUID_OOZE then
      if Abilities.of(a.user) == Abilities.MAGIC_GUARD then return end
      lose(a.user, amount)
      return line("It sucked up the liquid ooze!", 720)
    end
    line(unpack(heal(a.user, amount), 1, 3))
  end)
  rules.REVIVAL_BLESSING = status(function(a, line)
    local party, own = {}, nil
    if a.battle then party, own = a.battle:partyOf(a.user) end
    for i, mon in ipairs(party) do
      -- a fallen partner still has its place on the field
      if i ~= own and not mon.egg and (mon.hp or 0) <= 0 and not a.battle:position(mon)
          and not (a.battle:isAlly(a.user) and a.battle:isActiveSlot(i)) then
        mon.hp, mon.status, mon.sleep, mon.fainted = max(1, floor((mon.maxHp or 2) / 2)), nil, nil, nil
        local name = mon.nickname ~= "" and mon.nickname or mon.name or E.message(a.opts.cart, 237, mon.species)
        line(name .. " was revived and is ready to fight again!")
        return
      end
    end
    return false
  end)

  -- ------- stats
  local function costs(part, stats)
    return status(function(a, line)
      local user = a.user
      local cost = max(1, floor(user.maxHp / part))
      if user.hp <= cost then return false end
      local can
      for stat, by in pairs(stats) do if by > 0 and (user.stages[stat] or 0) < 6 then can = true end end
      if not can then return false end
      user.hp = user.hp - cost
      shift(a, user, stats, line)
    end)
  end
  rules.CLANGOROUS_SOUL = costs(3, { attack = 1, defense = 1, speed = 1, specialAttack = 1, specialDefense = 1 })
  rules.FILLET_AWAY = costs(2, { attack = 2, specialAttack = 2, speed = 2 })
  rules.NO_RETREAT = status(function(a, line)
    if a.user.volatile.ndxStays then return false end
    a.user.volatile.ndxStays, a.user.volatile.trapped = true, true
    shift(a, a.user, { attack = 1, defense = 1, speed = 1, specialAttack = 1, specialDefense = 1 }, line)
    line(E.called(a.user) .. " can no longer escape because it used No Retreat!", nil, a.user)
  end)
  rules.STUFF_CHEEKS = status(function(a, line)
    if not eat(a, a.user) then return false end
    shift(a, a.user, { defense = 2 }, line)
  end)
  M.moves.TEATIME = status(function(a)
    local any
    for _, mon in ipairs(everyone(a)) do any = eat(a, mon) or any end
    if not any then return false end
  end)
  local function lowers(stats, needs)
    return status(function(a, line)
      if Wards.covers(a.target) or needs and not needs(a) then return false end
      shift(a, a.target, stats, line)
    end)
  end
  rules.VENOM_DRENCH = lowers({ attack = -1, specialAttack = -1, speed = -1 }, function(a) return Ailments.poisoned(a.target) end)
  rules.PARTING_SHOT = status(function(a, line)
    if Wards.covers(a.target) then return false end
    if shift(a, a.target, { attack = -1, specialAttack = -1 }, line) then pivot(a) end
  end)
  rules.OCTOLOCK = status(function(a, line)
    if a.target.volatile.ndxOcto or Wards.covers(a.target) or Types.is(a.target, 7) then return false end
    a.target.volatile.ndxOcto = a.user
    a.target.volatile.trapped, a.target.volatile.captor = true, a.user
    line(E.called(a.target) .. " can no longer escape because of Octolock!", nil, a.target)
  end)
  M.moves.TOXIC_THREAD = status(function(a, line)
    if Wards.covers(a.target) then return false end
    local words, id, mon = Ailments.give(a, "poison")
    if words then line(words, id, mon) end
    shift(a, a.target, { speed = -1 }, line)
  end)
  rules.TOPSY_TURVY = status(function(a, line)
    if Wards.covers(a.target) then return false end
    local any
    for stat, stage in pairs(a.target.stages) do if stage ~= 0 then a.target.stages[stat], any = -stage, true end end
    if not any then return false end
    line(E.called(a.target) .. "'s stat changes were all reversed!", nil, a.target)
  end)
  local function garden(stats, who)
    return status(function(a, line)
      local any
      for _, mon in ipairs(everyone(a)) do if Types.is(mon, 12) and who(mon) then shift(a, mon, stats, line) any = true end end
      if not any then return false end
    end)
  end
  rules.FLOWER_SHIELD = garden({ defense = 1 }, function() return true end)
  rules.ROTOTILLER = garden({ attack = 1, specialAttack = 1 }, Field.grounded)
  local function charged(stats)
    return status(function(a, line)
      local any
      for _, mon in ipairs(team(a)) do
        local ability = Abilities.of(mon)
        if ability == Abilities.PLUS or ability == Abilities.MINUS then shift(a, mon, stats, line) any = true end
      end
      if not any then return false end
    end)
  end
  rules.MAGNETIC_FLUX, rules.GEAR_UP = charged({ defense = 1, specialDefense = 1 }), charged({ attack = 1, specialAttack = 1 })
  M.moves.AROMATIC_MIST = status(function(a, line)
    -- in a single battle the engine aims it at the foe
    if a.target ~= partner(a, a.user) then return false end
    shift(a, a.target, { specialDefense = 1 }, line)
  end)
  M.moves.DECORATE = status(function(a, line)
    if Wards.covers(a.target) then return false end
    shift(a, a.target, { attack = 2, specialAttack = 2 }, line)
  end)
  local function splits(first, second, words)
    return status(function(a, line)
      local user, target = a.user, a.target
      if Wards.covers(target) then return false end
      for _, stat in ipairs({ first, second }) do
        local even = (user[stat] + target[stat]) / 2
        own(user, stat, even)
        own(target, stat, even)
      end
      line(E.called(user) .. words, nil, user)
    end)
  end
  rules.GUARD_SPLIT = splits("defense", "specialDefense", " shared its guard with the target!")
  rules.POWER_SPLIT = splits("attack", "specialAttack", " shared its power with the target!")
  rules.SPEED_SWAP = status(function(a, line)
    local user, target = a.user, a.target
    if Wards.covers(target) then return false end
    local mine, theirs = user.speed, target.speed
    own(user, "speed", theirs)
    own(target, "speed", mine)
    line(E.called(user) .. " switched Speed with its target!", nil, user)
  end)

  -- ------- abilities and items
  local function gains(mon, ability, line, a)
    Abilities.change(mon, ability)
    line(E.called(mon) .. " acquired " .. Words.abilityName(a.opts.cart, ability) .. "!", nil, mon)
  end
  local function keeps(mon) return bound(mon) or mon.ability == Abilities.TRUANT or mon.ability == 0 end
  rules.SIMPLE_BEAM = status(function(a, line)
    if Wards.covers(a.target) or keeps(a.target) or a.target.ability == Abilities.SIMPLE then return false end
    gains(a.target, Abilities.SIMPLE, line, a)
  end)
  -- (whose ability may go to whom: ability_rules.lua's `settles`, asked before the move)
  rules.ENTRAINMENT = status(function(a, line)
    local ability = a.user.ability
    if Wards.covers(a.target) or keeps(a.target) or ability == 0 or a.target.ability == ability then return false end
    gains(a.target, ability, line, a)
  end)
  rules.DOODLE = status(function(a, line)
    local ability, any = a.target.ability, nil
    if ability == 0 then return false end
    for _, mon in ipairs(team(a)) do
      if mon.ability ~= ability and not bound(mon) then gains(mon, ability, line, a) any = true end
    end
    if not any then return false end
  end)
  M.moves.BESTOW = status(function(a, line)
    local user, target, cart = a.user, a.target, a.opts.cart
    local id = Holding.of(a.battle, user)
    if not id or Holding.of(a.battle, target) or Holding.fixed(user, id) or Wards.covers(target) then return false end
    Holding.take(cart, a.battle, user)
    Holding.give(cart, a.battle, target, id)
    line(E.called(target) .. " received " .. Holding.name(cart, id) .. " from " .. E.called(user) .. "!", nil, target)
  end)

  -- ------- leaving
  rules.SHED_TAIL = status(function(a)
    local user = a.user
    local cost = math.ceil(user.maxHp / 2)
    if user.hp <= cost or not a.battle or not a.battle:_canPivot(user) then return false end
    user.hp = user.hp - cost
    local _, slot = a.battle:position(user)
    sideOf(a, user).ndxDoll = { slot = slot, hp = max(1, floor(user.maxHp / 4)) }
    user.volatile.pivoting = true
    tell(a, E.called(user) .. " shed its tail to create a decoy!", user)
    a.shed = true
  end)
  local shed = rules.SHED_TAIL.status
  function rules.SHED_TAIL.status(a)
    local words, id = shed(a)
    if a.shed then return nil end
    return words, id
  end
  rules.CHILLY_RECEPTION = status(function(a, line)
    line(E.called(a.user) .. " is preparing to tell a chillingly bad joke!", nil, a.user)
    local words, id = snows(a)
    if words then line(words, id) end
    pivot(a)
  end)

  -- ------- with others around
  -- (whom it doesn't draw: abilities.lua's `_resolveTarget`)
  M.moves.RAGE_POWDER = { status = function(a)
    a.user.volatile.ndxRage = turn(a)
    return native(172).status(a)
  end }
  M.moves.SPOTLIGHT = status(function(a, line)
    a.target.volatile.followed = true
    line(a.target.name .. " became the center of attention!", 484, a.target)
  end)
  local function takeOut(a, mon)
    for i, action in ipairs(a.battle and a.battle.actions or {}) do
      if action.user == mon and action.move and not action.spreadFollowup then return table.remove(a.battle.actions, i) end
    end
  end
  M.moves.AFTER_YOU = status(function(a, line)
    local action = takeOut(a, a.target)
    if not action then return false end
    table.insert(a.battle.actions, 1, action)
    line(E.called(a.target) .. " took the kind offer!", nil, a.target)
  end)
  M.moves.QUASH = status(function(a, line)
    local action = not Wards.covers(a.target) and takeOut(a, a.target)
    if not action then return false end
    local at = #a.battle.actions + 1
    for i, other in ipairs(a.battle.actions) do if other.kind == "residual" then at = i break end end
    table.insert(a.battle.actions, at, action)
    line(E.called(a.target) .. "'s move was postponed!", nil, a.target)
  end)
  -- the two change places: what was aimed at one of them hits whoever stands there by then. They do so once
  -- the line is read (battle_rules.lua's `trade`)
  M.moves.ALLY_SWITCH = status(function(a, line)
    local b, mon = a.battle, a.user
    local side = b and b.double and b:position(mon)
    local other = side and b:_partner(mon)
    if not other or b:controls(side, 1) ~= b:controls(side, 2) or side == 2 and b.trainer and b.trainer.owner then
      return false
    end
    -- in a row it works one time in 3, 9, 27 ...
    local v, now = mon.volatile, turn(a)
    local chain = v.ndxSwitched and v.ndxSwitched.turn == now - 1 and v.ndxSwitched.chain or 0
    v.ndxSwitched = nil
    if chain > 0 and a.random(3 ^ min(chain, 6)) ~= 1 then return false end
    v.ndxSwitched = { turn = now, chain = chain + 1 }
    b.ndxPlaces = side
    for _, action in ipairs(b.actions) do
      if action.user and b:position(action.user) ~= side then
        if action.target == mon then action.target = other elseif action.target == other then action.target = mon end
      end
    end
    line(E.called(mon) .. " and " .. E.called(other):gsub("^The ", "the ") .. " switched places!", nil, mon)
  end)
  M.moves.INSTRUCT = status(function(a, line)
    local target, again = a.target, nil
    for _, mv in ipairs(target.moves or {}) do if mv.key == target.volatile.lastMove then again = mv end end
    if not again or not a.battle or target.volatile.rolling or (target.pp[again.key] or 0) <= 0
        or again.id == a.move.id or E.Moves.noEncore[again.id] then return false end
    table.insert(a.battle.actions, 1, { user = target, move = again, skipStatus = true, skipDisobey = true })
    line(E.called(target) .. " followed " .. E.called(a.user) .. "'s instructions!", nil, target)
  end)
  -- what lives under the ground can't be lifted, nor Mega Gengar
  local LOW = { "DIGLETT_ALOLA", "DUGTRIO_ALOLA", "SANDYGAST", "PALOSSAND", "GENGAR_MEGA" }
  local function low(mon)
    if mon.species == 50 or mon.species == 51 then return true end
    for _, id in ipairs(LOW) do if E.slotOf(id) == mon.species then return true end end
    return false
  end
  M.moves.TELEKINESIS = status(function(a, line)
    local target = a.target
    if Wards.covers(target) or low(target) or (field(a).gravity or 0) > 0 or target.volatile.ndxLifted or target.volatile.rooted or target.volatile.ndxGrounded
        or Types.weighed(target) then return false end
    -- the engine's own floating, a turn longer than ours so that ours has the last word
    target.volatile.ndxLifted, target.volatile.risen = 3, 4
    line(E.called(target) .. " was hurled into the air!", nil, target)
  end)

  -- ------- everything a move's own facts say (src/gen4/move_facts.lua)
  M.facts = E.facts

  local function hold(a)
    local target = a.target
    if target.hp <= 0 or target.volatile.wrap or Wards.covers(target) then return end
    -- one more than the turns it hurts: four or five, with a Grip Claw seven
    target.volatile.wrap, target.volatile.wrapMove = Holding.has(a.user, 114) and 8 or a.random(2) + 4, a.move.id
    target.volatile.wrapper = a.user
    tell(a, E.called(target) .. " became trapped by " .. a.move.name .. "!", target)
  end

  local FISTS = Abilities.IRON_FIST
  -- one function out of two that both run; the first one that answers has the word
  local function both(first, second)
    if not (first and second) then return first or second end
    return function(...)
      local words, id, mon, value = first(...)
      if words ~= nil then
        local a = ...
        a.say(words, id, mon, value)
      end
      return second(...)
    end
  end

  -- the ones whose `before` says what type they have, which a type hint asks too
  M.TYPED = { REVELATION_DANCE = true, TERRAIN_PULSE = true, TERA_BLAST = true, TERA_STARSTORM = true, IVY_CUDGEL = true,
    MULTI_ATTACK = true, TECHNO_BLAST = true, RAGING_BULL = true, AURA_WHEEL = true }
  -- The entry of a move, and the cartridge's effect number closest to it: what the computer goes by.
  function M.entry(row, api, extra)
    local special = M.moves[row.id] or rules[row.mech and row.mech.rule or ""]
    local f = M.facts(row, api, extra)
    local entry, number = {}, 0
    for name, value in pairs(special or {}) do entry[name] = value end
    entry.types = M.TYPED[row.id] or nil
    entry.through = f.flags.bypasssub -- a Substitute doesn't stop it (abilities.lua)

    if api.damageClass == "status" then
      if not entry.status then
        if f.user then
          entry.status = status(function(a, line) shift(a, a.user, f.user, line) end).status
        elseif f.target then entry.status = lowers(f.target).status
        else return nil end
      end
      return entry, M.LIKE[row.id] or 0, f
    end

    -- attacks
    if f.crit == 6 then entry.reaches = both(entry.reaches, certainHit)
    elseif (f.crit or 0) > 0 then entry.critical, number = true, 43 end
    if (f.min or 0) > 1 then
      number = 29
      entry.hits = entry.hits or f.min == f.max and function() return f.min end or native(29).hits
    end
    if row.id == "POPULATION_BOMB" then entry.hits, entry.aims = function() return 10 end, true end
    if f.drain then
      if f.drain > 0 then
        entry.hit, number = both(entry.hit, function(a) drain(a, f.drain) end), 3
      else
        number = RECOIL[-f.drain] or 48
        local back = native(number)
        entry.hit, entry.power = both(entry.hit, back.hit), entry.power or back.power
      end
    end
    if f.flags.recharge then entry.hit, number = both(entry.hit, native(80).hit), 80 end
    if f.ailment == "TRAP" then entry.hit, number = both(entry.hit, hold), 42
      f.ailment = nil
    end
    if f.user and not entry.ownStats then
      -- once, when the last of several hits is done
      entry.hit = both(entry.hit, function(a)
        local last = not a.hits or a.strike >= a.hits or a.target.hp <= 0
        if last and a.user.hp > 0 and not sheer(a) and once(a, "ndxOwn") and comes(a, f.chance) then nudge(a, a.user, f.user) end
      end)
      if entry.hits then
        local count = entry.hits
        entry.hits = function(a) a.hits = count(a) return a.hits end
      end
    end
    if f.target or f.ailment or f.flinch then
      entry.after = both(entry.after, function(a)
        if not open(a) then return end
        if f.target and comes(a, f.chance) then nudge(a, a.target, f.target) end
        if f.ailment and a.target.hp > 0 and comes(a, f.ailmentChance) then ail(a, f.ailment) end
        if f.flinch and comes(a, f.flinch) then flinch(a) end
      end)
      if number == 0 then
        number = ({ BURN = 4, PARALYSIS = 6, FREEZE = 5, POISON = 2, CONFUSION = 76 })[f.ailment or ""] or f.flinch and 31
          or f.target and (f.target.attack and 68 or f.target.defense and 69 or f.target.speed and 70
          or f.target.specialAttack and 71 or f.target.specialDefense and 72) or 0
      end
    end
    if row.id == "AXE_KICK" then
      entry.power, entry.miss, number = native(45).power, native(45).miss, 45
    end
    if row.mech and row.mech.g3 == "ERUPTION" then entry.power, number = native(190).power, 190 end
    if f.flags.punch then
      local power = entry.power
      entry.power = function(a, value)
        if power then value = power(a, value) end
        return value and Abilities.of(a.user) == FISTS and floor(value * 1.2) or value
      end
    end
    if f.flags.minimize then
      local power, accuracy = entry.power, entry.accuracy
      entry.power = function(a, value)
        if power then value = power(a, value) end
        return a.target.volatile.minimized and value * 2 or value
      end
      entry.accuracy = function(a, value)
        if a.target.volatile.minimized then return 0 end
        return accuracy and accuracy(a, value) or value
      end
    end
    if f.flags.defrost then
      entry.thaws = true
      entry.landed = both(entry.landed, function(a)
        if a.move.type ~= 10 and a.target.status == "freeze" then
          Ailments.cure(a.target)
          a.say(a.target.name .. " thawed out!", 114, a.target)
        end
      end)
    end
    -- effects the engine knows by their number
    if special == native(151) or row.id == "ELECTRO_SHOT" then number = 151 end
    if row.mech and row.mech.rule == "PHANTOM_FORCE" then number = 272 end
    if row.id == "RAGING_FURY" then number = 27 end
    -- these reach whoever is up in the air
    if row.id == "HURRICANE" then number = 152
    elseif row.id == "SMACK_DOWN" or row.id == "THOUSAND_ARROWS" then number = 207 end
    if row.id == "SKY_DROP" then number = 155 end
    if row.id == "FREEZE_SHOCK" or row.id == "ICE_BURN" then number = 75 end
    if row.id == "SUNSTEEL_STRIKE" or row.id == "MOONGEIST_BEAM" then entry.breaks = true end
    return entry, number, f
  end
  -- ------- Z-Moves
  -- One goes through Protect and the guards of a side for a quarter of its damage.
  local function shielded(a)
    if a.target == a.user or not a.battle then return false end
    local guard = sideOf(a, a.target).ndxGuard
    return a.target.volatile.protected == true or guard ~= nil and guard.turn == turn(a)
  end
  function M.pierces(entry)
    local power, damage = entry.power, entry.damage
    if damage then
      entry.damage = function(a, ...) return max(1, floor(damage(a, ...) / (shielded(a) and 4 or 1))) end
    else
      entry.power = function(a, value)
        if power then value = power(a, value) end
        return value and shielded(a) and max(1, floor(value / 4)) or value
      end
    end
    entry.hit = both(entry.hit, function(a)
      if shielded(a) then tell(a, E.called(a.target) .. " couldn't fully protect itself and got hurt!", a.target) end
    end)
  end
  M.moves.GUARDIAN_OF_ALOLA = { damage = function(a) return max(1, floor(a.target.hp * 3 / 4)) end, silent = true }
  M.moves.LIGHT_THAT_BURNS_THE_SKY = M.moves.PHOTON_GEYSER
  M.moves.SEARING_SUNRAZE_SMASH, M.moves.MENACING_MOONRAZE_MAELSTROM = { breaks = true }, { breaks = true }
  M.moves.SPLINTERED_STORMSHARDS = { hit = function(a) M.endTerrain(a) end }
  M.moves.GENESIS_SUPERNOVA = { hit = function(a)
    if sheer(a) or terrain(a) == "PSYCHIC" then return end
    field(a).ndxTerrain = { kind = "PSYCHIC", turns = E.holds and E.holds(a.user, "terrainExtender") and 8 or 5 }
    tell(a, M.TERRAINS.PSYCHIC.on)
  end }
  -- moves that ARE one of the cartridge's effects: the engine runs them by that number alone
  M.NATIVE = { THUNDERCLAP = 248, COMEUPPANCE = 227, VOLT_SWITCH = 228,
    FLIP_TURN = 228, SOLAR_BLADE = 151, PHANTOM_FORCE = 272, RAGING_FURY = 27, NATURES_MADNESS = 40, RUINATION = 40,
    RAGING_BULL = nil }
  -- status moves with an entry of their own that the computer uses as it does one of the cartridge's
  M.LIKE = { SNOWSCAPE = 164, RAGE_POWDER = 172 }
  return M
end
