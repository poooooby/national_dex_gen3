-- What a newer move does on Black and White beyond the bytes of its record (moves.lua): an entry for each,
-- with the functions battle_rules.lua calls. `a` is the use of a move: b (the battle), source, target, move,
-- landed (it hit somebody), factor (in power).
--   before(a)    once it is announced. false = it fails, a text = it fails with that, true = that was all of it
--   reaches(a)   the hit is certain, nothing is worked out yet
--   power(a, p)  -> the power        stats(a) -> { offense, defense } that count instead
--   typed(factor(kind), is(kind))    -> a multiplier on top of the type's
--   hits(a)      -> how many         crits / high = always a critical hit, more often one
--   after(a)     each hit on a target that still stands
--   done(a)      the move is over, hit or not
--   status(a)    what a status move does; false = it fails
--   lifts / breaks / fells / air     goes through Protect, past abilities, reaches what floats, what flies high up
--   through / thaws                  a Substitute doesn't stop it; it thaws its user, and whom it hits
--   pierces                          a Z-Move: through Protect for a quarter of the damage
--   part                             that much of what HP the target has left, whatever the stats say
--   instant(a), charging(a)          skips its first turn; what it does during that
-- What lasts lives on the battle's own tables, never on the Pokemon: b.stages[mon].ndx* (gone when it
-- leaves), Rules.side(b, mon).ndx* and b.ndxField.
--
-- K is battle_rules.lua's: the engine's Rules and Data, and the questions and words both files share.
return function(K)
  local Rules, dice = K.Rules, K.dice
  local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
  local FAIRY = K.fairy
  local NORMAL, FLYING, ROCK, GHOST, FIRE, WATER, GRASS, ELECTRIC, PSYCHIC, DARK =
    0, 2, 5, 7, 9, 10, 11, 12, 13, 16
  local PARALYSIS, SLEEP, BURN, POISON = 1, 2, 4, 5
  local MAGIC_GUARD = 98
  local M = { rules = {}, moves = {} }
  local rules, moves = M.rules, M.moves
  local tell, called, is = K.tell, K.called, K.is

  local function state(a, mon) return a.b.stages[mon] end
  local function me(a) return a.b.stages[a.source] end
  local function them(a) return a.b.stages[a.target] end
  local function covered(a) return a.source ~= a.target and them(a).substitute ~= nil end
  local function field(a) return a.b.ndxField end
  local function terrain(a) return K.terrain(a.b) end
  local function guarded(a, mon) return Rules.ability(a.b, mon) == MAGIC_GUARD end
  local function lose(a, mon, amount, text)
    if mon.hp <= 0 then return end
    mon.hp = max(0, mon.hp - max(1, floor(amount)))
    tell(a.b, text)
  end
  local function heal(a, mon, amount) return Rules.heal(a.b, mon, amount) end
  local function team(a) return K.team(a.b, a.source) end
  local ORDER, STAT = K.STATS, K.STAT

  -- stats: { attack = 1 }. A stat at its limit only speaks when nothing moved. Returns whether one did.
  local function shift(a, mon, stats)
    local any, first
    for _, name in ipairs(ORDER) do
      local by = stats[name]
      if by then
        first = first or name
        if Rules.room(a.b, mon, STAT[name], by) and Rules.change(a.b, a.source, mon, STAT[name], by) then any = true end
      end
    end
    if not any and first then Rules.change(a.b, a.source, mon, STAT[first], stats[first]) end
    return any
  end
  -- the same as what an attack does to its user: nothing is said when it can't
  local function nudge(a, mon, stats)
    for _, name in ipairs(ORDER) do
      if stats[name] and Rules.room(a.b, mon, STAT[name], stats[name]) then
        Rules.change(a.b, mon, mon, STAT[name], stats[name], true)
      end
    end
  end
  local function status(fn, more)
    local entry = more or {}
    entry.status = fn
    return entry
  end
  local function cure(a, mon)
    Rules.cure(a.b, mon)
    tell(a.b, called(a.b, mon) .. "'s status returned to normal!")
  end

  -- ------- power
  local function double(cond) return { power = function(a, p) return cond(a) and p * 2 or p end } end
  rules.HEX = double(function(a) return a.target.status ~= nil or K.key(a.b, a.target) == "COMATOSE" end)
  rules.VENOSHOCK = double(function(a) return (a.target.status or 0) >= POISON end)
  rules.STOMPING_TANTRUM = double(function(a) return me(a).ndxFailed == a.b.turn - 1 end)
  rules.FICKLE_BEAM = { before = function(a) a.strong = dice(100) <= 30 end,
    power = function(a, p) return a.strong and p * 2 or p end }
  rules.BOLT_BEAK = double(function(a) return not them(a).acted end)
  rules.FISHIOUS_REND = rules.BOLT_BEAK
  local function raised(s)
    local n = 0
    for i = 2, 8 do n = n + max(0, s[i] or 0) end
    return n
  end
  rules.POWER_TRIP = { power = function(a, p) return p + 20 * raised(me(a)) end }
  rules.RAGE_FIST = { power = function(a, p) return min(350, p + 50 * (a.b.ndxHits[a.source] or 0)) end }
  rules.LAST_RESPECTS = { power = function(a, p)
    local n = 0
    for _, mon in ipairs(K.party(a.b, a.source)) do if mon ~= a.source and not mon.egg and mon.hp <= 0 then n = n + 1 end end
    return p + 50 * n
  end }
  rules.COLLISION_COURSE = { power = function(a, p) return a.factor > 1 and p * 5461 / 4096 or p end }
  rules.ELECTRO_DRIFT = rules.COLLISION_COURSE
  moves.GRAV_APPLE = { power = function(a, p) return field(a).gravity and p * 1.5 or p end }
  moves.PSYBLADE = { power = function(a, p) return terrain(a) == "ELECTRIC" and p * 1.5 or p end }
  -- the engine halves Water in the sun: three times that is half as much again
  moves.HYDRO_STEAM = { power = function(a, p) return K.weather(a.b, a.target) == "sun" and p * 3 or p end }
  rules.TERRAIN_PULSE = { before = function(a)
    local row = K.grounded(a.b, a.source) and M.TERRAINS[terrain(a)]
    if row then a.move.kind, a.move.power = row.kind, a.move.power * 2 end
  end }
  rules.RISING_VOLTAGE = double(function(a) return terrain(a) == "ELECTRIC" and K.grounded(a.b, a.target) end)
  rules.EXPANDING_FORCE = { power = function(a, p)
    return terrain(a) == "PSYCHIC" and K.grounded(a.b, a.source) and p * 1.5 or p
  end, wide = function(b, mon) return K.terrain(b) == "PSYCHIC" and K.grounded(b, mon) end }
  moves.DRAGON_ENERGY = { effect = 190 }

  -- ------- which stats count
  rules.BODY_PRESS = { stats = function(a) return { offense = Rules.stat(a.b, a.source, 3) } end }
  rules.DARKEST_LARIAT = { stats = function(a)
    local s, i = them(a), a.move.category == 2 and 6 or 3
    local stage = s[i]
    s[i] = nil
    local value = Rules.stat(a.b, a.target, i)
    s[i] = stage
    return { defense = value }
  end }
  -- whichever of the two would hurt more
  local function stronger(a) return Rules.stat(a.b, a.source, 2) > Rules.stat(a.b, a.source, 5) end
  moves.PHOTON_GEYSER = { before = function(a) if stronger(a) then a.move.category = 1 end end, breaks = true }
  -- Of one that has Terastallized (power_ups.lua). An attack of the Stellar type: battle_rules.lua's `multiplier`.
  local function stellar(a) a.move.ndxStellar, a.move.kind = true, NORMAL end
  moves.TERA_BLAST = { before = function(a)
    local tera = K.tera(a.b, a.source)
    if stronger(a) then a.move.category = 1 end
    if tera and tera.number then a.move.kind = tera.number
    elseif tera then
      stellar(a)
      a.move.power = 100
    end
  end, done = function(a)
    if a.landed and a.move.ndxStellar then nudge(a, a.source, { attack = -1, specialAttack = -1 }) end
  end }
  moves.TERA_STARSTORM = { before = function(a)
    if a.source.id ~= K.slotOf("TERAPAGOS_STELLAR") then return end
    if stronger(a) then a.move.category = 1 end
    stellar(a)
  end }
  moves.SHELL_SIDE_ARM = { before = function(a)
    local function against(own, other) return Rules.stat(a.b, a.source, own) / max(1, Rules.stat(a.b, a.target, other)) end
    if against(2, 3) > against(5, 6) then a.move.category = 1 end
  end }
  moves.SUNSTEEL_STRIKE, moves.MOONGEIST_BEAM = { breaks = true }, { breaks = true }

  -- ------- critical hits
  for _, name in ipairs({ "WICKED_BLOW", "FLOWER_TRICK", "SURGING_STRIKES" }) do rules[name] = { crits = true } end
  rules.LASER_FOCUS = status(function(a)
    me(a).ndxFocus = a.b.turn + 1
    tell(a.b, called(a.b, a.source) .. " concentrated intensely!")
  end)

  -- ------- a fixed amount: half of the HP
  moves.NATURES_MADNESS, moves.RUINATION = { effect = 40 }, { effect = 40 }
  moves.COMEUPPANCE = { effect = 227 }

  -- ------- what it takes to be used
  rules.FIRST_IMPRESSION = { before = function(a) if (me(a).ndxUses or 0) > 1 then return false end end }
  rules.SUCKER_PUNCH = { before = function(a)
    local move = K.waits(a.b, a.target)
    if not move or move.category == 0 then return false end
  end }
  rules.GIGATON_HAMMER, moves.BLOOD_MOON = { rests = true }, { rests = true }
  rules.SHELL_TRAP = { before = function(a)
    local s = me(a)
    if not (s.hurt and s.taken and s.taken.category == 1) then return called(a.b, a.source) .. "'s shell trap didn't work!" end
  end }
  -- the beak is hot while it waits: whoever touched it is burned
  moves.BEAK_BLAST = { before = function(a)
    local by = me(a).ndxTouch
    if by and by.hp > 0 then Rules.afflict(a.b, by, BURN, { minTurns = 0 }, a.source) end
  end }
  rules.BELCH = { before = function(a) if not a.b.ndxAte[a.source] then return false end end }
  moves.HYPERSPACE_FURY = { lifts = true, before = function(a)
    if a.source.id ~= K.slotOf("HOOPA_UNBOUND") then return "But " .. called(a.b, a.source) .. " can't use the move!" end
  end }
  local function spends(kind, words)
    return { needs = kind, before = function(a) if not is(a.b, a.source, kind) then return false end end,
      done = function(a)
        if not a.landed or K.tera(a.b, a.source) then return end
        local own = K.types(a.b, a.source)
        local other = own[1] ~= kind and own[1] or own[2] ~= kind and own[2] or NORMAL
        K.become(a.b, a.source, other, other)
        tell(a.b, called(a.b, a.source) .. words)
      end }
  end
  rules.BURN_UP, rules.DOUBLE_SHOCK = spends(FIRE, " burned itself out!"), spends(ELECTRIC, " used up all its electricity!")
  local function endTerrain(a) if a.landed then M.endTerrain(a.b) end end
  rules.STEEL_ROLLER = { before = function(a) if not terrain(a) then return false end end, done = endTerrain }
  rules.ICE_SPINNER = { done = endTerrain }

  -- ------- types
  rules.FLYING_PRESS = { typed = function(factor) return factor(FLYING) end }
  moves.FREEZE_DRY = { typed = function(_, has) return has(WATER) and 4 or 1 end }
  rules.REVELATION_DANCE = { before = function(a) a.move.kind = K.types(a.b, a.source)[1] end }
  local function formType(list, more)
    local entry = more or {}
    entry.before = function(a)
      for id, kind in pairs(list) do if a.source.id == K.slotOf(id) then a.move.kind = kind end end
    end
    return entry
  end
  moves.IVY_CUDGEL = formType({ OGERPON_WELLSPRING_MASK = WATER, OGERPON_HEARTHFLAME_MASK = FIRE, OGERPON_CORNERSTONE_MASK = ROCK,
    OGERPON_WELLSPRING_MASK_TERA = WATER, OGERPON_HEARTHFLAME_MASK_TERA = FIRE, OGERPON_CORNERSTONE_MASK_TERA = ROCK })
  local memories = { SILVALLY_FAIRY = FAIRY }
  for kind, name in ipairs({ "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL", "FIRE", "WATER",
    "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK" }) do memories["SILVALLY_" .. name] = kind end
  moves.MULTI_ATTACK = formType(memories)
  moves.RAGING_BULL = formType({ TAUROS_PALDEA_COMBAT_BREED = 1, TAUROS_PALDEA_BLAZE_BREED = FIRE,
    TAUROS_PALDEA_AQUA_BREED = WATER }, { effect = 186 })
  moves.PSYCHIC_FANGS = { effect = 186 }
  -- Morpeko's own (one that has transformed has it from a Morpeko)
  moves.AURA_WHEEL = { before = function(a)
    if a.source.id == K.slotOf("MORPEKO_HANGRY") then a.move.kind = DARK
    elseif a.source.id ~= K.slotOf("MORPEKO") and not me(a).transformed then
      return "But " .. called(a.b, a.source) .. " can't use the move!"
    end
  end }
  -- Multitype keeps Arceus' type
  local function fixed(a, mon) return Rules.ability(a.b, mon) == 121 or K.tera(a.b, mon) ~= nil end
  rules.MAGIC_POWDER = status(function(a)
    local own = K.types(a.b, a.target)
    if covered(a) or fixed(a, a.target) or own[1] == PSYCHIC and own[2] == PSYCHIC then return false end
    K.become(a.b, a.target, PSYCHIC, PSYCHIC)
    tell(a.b, called(a.b, a.target) .. " transformed into the " .. K.typeName(a.b, PSYCHIC) .. " type!")
  end)
  local function adds(kind)
    return status(function(a)
      if covered(a) or is(a.b, a.target, kind) or fixed(a, a.target) then return false end
      local own = K.types(a.b, a.target)
      if own[1] == own[2] then K.become(a.b, a.target, own[1], kind) else them(a).ndxType3 = kind end
      tell(a.b, K.typeName(a.b, kind) .. " type was added to " .. called(a.b, a.target) .. "!")
    end)
  end
  rules.TRICK_OR_TREAT, rules.FORESTS_CURSE = adds(GHOST), adds(GRASS)
  rules.ELECTRIFY = status(function(a)
    if covered(a) or not K.waits(a.b, a.target) then return false end
    them(a).ndxElectrified = a.b.turn
    tell(a.b, called(a.b, a.target) .. "'s moves have been electrified!")
  end)
  local DELUGE = "A deluge of ions showers the battlefield!"
  rules.ION_DELUGE = status(function(a)
    field(a).deluge = a.b.turn
    tell(a.b, DELUGE)
  end)
  rules.PLASMA_FISTS = { done = function(a)
    if a.landed and field(a).deluge ~= a.b.turn then field(a).deluge = a.b.turn; tell(a.b, DELUGE) end
  end }
  rules.POWDER = status(function(a)
    if them(a).ndxPowder == a.b.turn then return false end
    them(a).ndxPowder = a.b.turn
    tell(a.b, called(a.b, a.target) .. " is covered in powder!")
  end)
  rules.TAR_SHOT = status(function(a)
    if covered(a) then return false end
    shift(a, a.target, { speed = -1 })
    if not them(a).ndxTar then
      them(a).ndxTar = true
      tell(a.b, called(a.b, a.target) .. " became weaker to fire!")
    end
  end)
  -- sure in the rain
  local function rains(a) return K.weather(a.b, a.source) == "rain" and 0 or a.move.accuracy end
  moves.BLEAKWIND_STORM, moves.WILDBOLT_STORM, moves.SANDSEAR_STORM = { accuracy = rains }, { accuracy = rains }, { accuracy = rains }
  -- whoever isn't on the ground is from now on
  local function falls(a)
    local t = them(a)
    if K.grounded(a.b, a.target) and t.hidden ~= "air" then return end
    if t.hidden == "air" then t.hidden, t.charge = nil, nil end
    t.ndxGrounded, t.magnet, t.ndxFloat = true, nil, nil
    tell(a.b, called(a.b, a.target) .. " fell straight down!")
  end
  rules.THOUSAND_ARROWS = { air = true, fells = true, after = falls }

  -- ------- after the hit
  rules.FELL_STINGER = { done = function(a)
    if a.landed and a.target.hp <= 0 and a.source.hp > 0 then nudge(a, a.source, { attack = 3 }) end
  end }
  rules.DIRE_CLAW = { after = function(a)
    if dice(100) <= 50 then Rules.afflict(a.b, a.target, ({ POISON, PARALYSIS, SLEEP })[dice(3)], { minTurns = 0 }, a.source) end
  end }
  rules.SPARKLING_ARIA = { after = function(a)
    if a.target.status ~= BURN then return end
    Rules.cure(a.b, a.target)
    tell(a.b, called(a.b, a.target) .. "'s burn was healed.")
  end }
  local function half(a)
    if a.source.hp > 0 and not guarded(a, a.source) then
      lose(a, a.source, ceil(a.source.maxHp / 2), called(a.b, a.source) .. " cut its own HP to power up its move!")
    end
  end
  -- (damped: Damp stopped it, abilities.lua)
  rules.MIND_BLOWN = { done = function(a) if not a.damped then half(a) end end }
  rules.CHLOROBLAST = { done = function(a) if a.landed then half(a) end end }
  moves.AXE_KICK = { done = function(a)
    if not a.landed and a.source.hp > 0 and not guarded(a, a.source) then
      lose(a, a.source, a.source.maxHp / 2, called(a.b, a.source) .. " kept going and crashed!")
    end
  end }
  local function hold(a)
    if them(a).trapper or a.target.hp <= 0 then return end
    them(a).trapper = a.source
    tell(a.b, called(a.b, a.target) .. " can no longer escape!")
  end
  rules.SPIRIT_SHACKLE, rules.ANCHOR_SHOT, rules.THOUSAND_WAVES = { after = hold }, { after = hold }, { after = hold }
  rules.JAW_LOCK = { after = function(a)
    hold(a)
    if a.source.hp > 0 then me(a).trapper = me(a).trapper or a.target end
  end }
  rules.CORE_ENFORCER = { after = function(a)
    if not them(a).acted or them(a).ndxAbility == 0 or not K.settles(380, nil, K.key(a.b, a.target)) then return end
    them(a).ndxAbility = 0
    tell(a.b, called(a.b, a.target) .. "'s Ability was suppressed!")
  end }
  rules.EERIE_SPELL = { after = function(a)
    local last = them(a).last
    for _, slot in ipairs(last and a.target.moves or {}) do
      if slot.id == last.id and slot.pp > 0 then
        slot.pp = max(0, slot.pp - 3)
        tell(a.b, "It reduced the PP of " .. called(a.b, a.target) .. "'s " .. last.name .. "!")
      end
    end
  end }
  rules.THROAT_CHOP = { after = function(a) them(a).ndxMute = a.b.turn + 1 end }
  rules.SALT_CURE = { after = function(a)
    if them(a).ndxSalt then return end
    them(a).ndxSalt = true
    tell(a.b, called(a.b, a.target) .. " is being salt cured!")
  end }
  moves.SYRUP_BOMB = { after = function(a)
    if them(a).ndxSyrup then return end
    them(a).ndxSyrup = 3
    tell(a.b, called(a.b, a.target) .. " got covered in sticky candy syrup!")
  end }
  rules.GLAIVE_RUSH = { done = function(a) if a.landed then me(a).ndxOpen = a.b.turn + 1 end end }
  rules.SPECTRAL_THIEF = { reaches = function(a)
    if Rules.multiplier(a.b, a.move, a.target, a.source) == 0 then return end
    local mine, theirs, any = me(a), them(a), nil
    for i = 2, 8 do
      if (theirs[i] or 0) > 0 then mine[i], theirs[i], any = min(6, (mine[i] or 0) + theirs[i]), nil, true end
    end
    if any then tell(a.b, called(a.b, a.source) .. " stole the target's boosted stats!") end
  end }
  moves.MAKE_IT_RAIN = { done = function(a)
    if not a.landed then return end
    tell(a.b, "Coins were scattered everywhere!")
    if a.b.used[a.source] and a.b.p.money then a.b.p.money = min(9999999, a.b.p.money + 5 * a.source.level) end
  end }
  -- Rapid Spin's, and it poisons
  rules.MORTAL_SPIN = { effect = 129, after = function(a) Rules.afflict(a.b, a.target, POISON, { minTurns = 0 }, a.source) end }
  local function lays(key, most, words) return { done = function(a)
    local side = K.against(a.b, a.source)
    if not a.landed or a.sheer or (side[key] or 0) >= most then return end
    side[key] = (side[key] or 0) + 1
    tell(a.b, words)
  end } end
  rules.CEASELESS_EDGE = lays("spikes", 3, "Spikes were scattered all around the opposing team's feet!")
  rules.STONE_AXE = lays("rocks", 1, "Pointed stones float in the air around the opposing team!")
  rules.POLLEN_PUFF = { before = function(a)
    if a.target == a.source or not K.allied(a.b, a.source, a.target) then return end
    if not heal(a, a.target, a.target.maxHp / 2) then return false end
    return true
  end }
  rules.FLIP_TURN = { effect = 228 } -- U-turn's
  moves.POPULATION_BOMB = { hits = function()
    local n = 1
    while n < 10 and dice(100) <= 90 do n = n + 1 end
    return n
  end }
  -- Ash-Greninja: three times 20; anybody else as often as its record says
  local function ash(a) return a.source.id == K.slotOf("GRENINJA_ASH") and not me(a).transformed end
  moves.WATER_SHURIKEN = { some = true, hits = function(a) if ash(a) then return 3, true end end,
    power = function(a, p) return ash(a) and 20 or p end }

  -- ------- two turns, or a rest
  moves.SOLAR_BLADE = { effect = 151 }
  rules.PHANTOM_FORCE = { effect = 272, lifts = true }
  -- a rage of two or three turns (cart_rules.lua's), after which it is confused
  moves.RAGING_FURY = { effect = 27, locks = function() return dice(2, 3) end, tires = true }
  rules.GEOMANCY = status(function(a)
    shift(a, a.source, { specialAttack = 2, specialDefense = 2, speed = 2 })
  end, { effect = 39, target = 7 })
  moves.ELECTRO_SHOT = { effect = 39, own = false, instant = function(a) return K.weather(a.b, a.source) == "rain" end,
    charging = function(a) nudge(a, a.source, { specialAttack = 1 }) end }

  -- ------- shields. An attack that is stopped feels the shield (battle_rules.lua asks here).
  M.SHIELDS = {
    KINGS_SHIELD = { attacks = true, stats = { attack = -1 } }, OBSTRUCT = { attacks = true, stats = { defense = -2 } },
    SILK_TRAP = { attacks = true, stats = { speed = -1 } }, SPIKY_SHIELD = { part = 8 },
    BANEFUL_BUNKER = { ailment = POISON }, BURNING_BULWARK = { attacks = true, ailment = BURN },
  }
  for name, shield in pairs(M.SHIELDS) do
    rules[name] = status(function(a)
      local s, now = me(a), a.b.turn
      -- one after the other works a third as often each time
      local chain = s.ndxChain and s.ndxChain.turn == now - 1 and s.ndxChain.count or 0
      if chain > 0 and dice(3 ^ min(chain, 6)) > 1 then s.ndxChain = nil return false end
      s.ndxChain = { turn = now, count = chain + 1 }
      s.protect, s.ndxShield = true, { turn = now, kind = shield }
      tell(a.b, called(a.b, a.source) .. " protected itself!")
    end)
  end
  -- source ran into target's shield
  function M.punish(b, source, target, shield)
    if source.hp <= 0 then return end
    local a = { b = b, source = target, target = source }
    if shield.stats then shift(a, source, shield.stats)
    elseif shield.part and not guarded(a, source) then
      lose(a, source, source.maxHp / shield.part, called(b, source) .. " was hurt!")
    elseif shield.ailment then Rules.afflict(b, source, shield.ailment, { minTurns = 0 }, target) end
  end
  rules.CRAFTY_SHIELD = status(function(a)
    local side = Rules.side(a.b, a.source)
    if side.ndxCrafty == a.b.turn then return false end
    side.ndxCrafty = a.b.turn
    tell(a.b, "Crafty Shield protected the team!")
  end)
  for _, name in ipairs({ "MIGHTY_CLEAVE", "HYPER_DRILL" }) do moves[name] = { lifts = true } end
  rules.HYPERSPACE_HOLE = { lifts = true }

  -- ------- sides and field
  rules.STICKY_WEB = status(function(a)
    local side = K.against(a.b, a.source)
    if side.ndxWeb then return false end
    side.ndxWeb = true
    tell(a.b, "A sticky web spreads out on the ground around the opposing team!")
  end)
  rules.AURORA_VEIL = status(function(a)
    local side = Rules.side(a.b, a.source)
    if a.b.weather ~= "hail" or side.ndxVeil then return false end
    side.ndxVeil = K.screenTurns and K.screenTurns(a.b, a.source, 5) or 5
    tell(a.b, "Aurora Veil made the team stronger against attacks!")
  end)
  rules.COURT_CHANGE = status(function(a)
    local mine, theirs = Rules.side(a.b, a.source), K.against(a.b, a.source)
    for _, key in ipairs({ "spikes", "toxic", "rocks", "ndxWeb", "reflect", "light", "mist", "safeguard", "tailwind", "ndxVeil" }) do
      mine[key], theirs[key] = theirs[key], mine[key]
    end
    tell(a.b, called(a.b, a.source) .. " swapped the battle effects affecting each side of the field!")
  end)
  moves.TIDY_UP = status(function(a)
    local any
    for _, side in ipairs({ Rules.side(a.b, a.source), K.against(a.b, a.source) }) do
      for _, key in ipairs({ "spikes", "toxic", "rocks", "ndxWeb" }) do if side[key] then side[key], any = nil, true end end
    end
    for _, mon in ipairs(K.everyone(a.b)) do
      if state(a, mon).substitute then state(a, mon).substitute, any = nil, true end
    end
    if any then tell(a.b, "Tidying up complete!") end
    if not shift(a, a.source, { attack = 1, speed = 1 }) and not any then return false end
  end)
  M.TERRAINS = {
    ELECTRIC = { kind = ELECTRIC, boosts = true, on = "An electric current ran across the battlefield!", off = "The electricity disappeared from the battlefield." },
    GRASSY = { kind = GRASS, boosts = true, on = "Grass grew to cover the battlefield!", off = "The grass disappeared from the battlefield." },
    MISTY = { kind = FAIRY, on = "Mist swirled around the battlefield!", off = "The mist disappeared from the battlefield." },
    PSYCHIC = { kind = PSYCHIC, boosts = true, on = "The battlefield got weird!", off = "The weirdness disappeared from the battlefield!" },
  }
  for kind, row in pairs(M.TERRAINS) do
    rules[kind .. "_TERRAIN"] = status(function(a)
      if terrain(a) == kind then return false end
      field(a).terrain = { kind = kind, turns = K.holds(a.b, a.source, "terrainExtender") and 8 or 5 }
      tell(a.b, row.on)
    end)
  end
  function M.endTerrain(b)
    local now = b.ndxField.terrain
    if not now then return end
    b.ndxField.terrain = nil
    tell(b, M.TERRAINS[now.kind].off)
  end
  rules.FAIRY_LOCK = status(function(a)
    field(a).lock = a.b.turn + 1
    tell(a.b, "No one will be able to run away during the next turn!")
  end)

  -- ------- healing
  moves.FLORAL_HEALING = status(function(a)
    return not covered(a) and heal(a, a.target, a.target.maxHp * (terrain(a) == "GRASSY" and 2 / 3 or 1 / 2))
  end)
  moves.SHORE_UP = status(function(a) return heal(a, a.source, a.source.maxHp * (a.b.weather == "sand" and 2 / 3 or 1 / 2)) end)
  moves.LIFE_DEW = status(function(a)
    local any = false
    for _, mon in ipairs(team(a)) do any = heal(a, mon, mon.maxHp / 4) or any end
    return any
  end)
  rules.JUNGLE_HEALING = status(function(a)
    local any = false
    for _, mon in ipairs(team(a)) do
      if mon.status then cure(a, mon) any = true end
      any = heal(a, mon, mon.maxHp / 4) or any
    end
    return any
  end)
  rules.TAKE_HEART = status(function(a)
    if a.source.status then cure(a, a.source) end
    shift(a, a.source, { specialAttack = 1, specialDefense = 1 })
  end)
  rules.PURIFY = status(function(a)
    if not a.target.status or covered(a) then return false end
    cure(a, a.target)
    heal(a, a.source, a.source.maxHp / 2)
  end)
  rules.STRENGTH_SAP = status(function(a)
    if covered(a) or (them(a)[2] or 0) <= -6 then return false end
    local amount = Rules.stat(a.b, a.target, 2)
    shift(a, a.target, { attack = -1 })
    if K.key(a.b, a.target, a.source) ~= "LIQUID_OOZE" then heal(a, a.source, amount)
    elseif not guarded(a, a.source) then lose(a, a.source, amount, called(a.b, a.source) .. " sucked up the liquid ooze!") end
  end)
  rules.REVIVAL_BLESSING = status(function(a)
    for _, mon in ipairs(K.party(a.b, a.source)) do
      if mon.hp <= 0 and not mon.egg and not K.out(a.b, mon) then
        mon.hp, mon.status, mon.sleepTurns = max(1, floor(mon.maxHp / 2)), nil, nil
        tell(a.b, a.b:label(mon) .. " was revived and is ready to fight again!")
        return
      end
    end
    return false
  end)

  -- ------- stats
  local function costs(part, stats)
    return status(function(a)
      local mon = a.source
      local cost, can = max(1, floor(mon.maxHp / part)), false
      for name, by in pairs(stats) do if Rules.room(a.b, mon, STAT[name], by) then can = true end end
      if mon.hp <= cost or not can then return false end
      mon.hp = mon.hp - cost
      shift(a, mon, stats)
    end)
  end
  local ALL = { attack = 1, defense = 1, speed = 1, specialAttack = 1, specialDefense = 1 }
  rules.CLANGOROUS_SOUL = costs(3, ALL)
  rules.FILLET_AWAY = costs(2, { attack = 2, specialAttack = 2, speed = 2 })
  rules.NO_RETREAT = status(function(a)
    if me(a).ndxStays then return false end
    -- held by itself: that ends when it leaves
    me(a).ndxStays, me(a).trapper = true, me(a).trapper or a.source
    shift(a, a.source, ALL)
    tell(a.b, called(a.b, a.source) .. " can no longer escape because it used No Retreat!")
  end)
  rules.STUFF_CHEEKS = status(function(a)
    if not K.eat(a.b, a.source) then return false end
    shift(a, a.source, { defense = 2 })
  end)
  moves.TEATIME = status(function(a)
    local any = false
    for _, mon in ipairs(K.everyone(a.b)) do any = K.eat(a.b, mon) or any end
    return any
  end)
  rules.VENOM_DRENCH = status(function(a)
    if covered(a) or (a.target.status or 0) < POISON then return false end
    shift(a, a.target, { attack = -1, specialAttack = -1, speed = -1 })
  end)
  -- the engine sends in the next one once the move is over
  local function leaves(a) if a.source.hp > 0 and K.reserve(a.b, a.source) then a.b.switching = { mon = a.source } end end
  rules.PARTING_SHOT = status(function(a)
    if shift(a, a.target, { attack = -1, specialAttack = -1 }) then leaves(a) end
  end)
  rules.OCTOLOCK = status(function(a)
    if them(a).ndxOcto or covered(a) or is(a.b, a.target, GHOST) then return false end
    them(a).ndxOcto, them(a).trapper = a.source, a.source
    tell(a.b, called(a.b, a.target) .. " can no longer escape because of Octolock!")
  end)
  rules.TOPSY_TURVY = status(function(a)
    local any
    if covered(a) then return false end
    for i = 2, 8 do if (them(a)[i] or 0) ~= 0 then them(a)[i], any = -them(a)[i], true end end
    if not any then return false end
    tell(a.b, called(a.b, a.target) .. "'s stat changes were all reversed!")
  end)
  local function each(list, who, stats)
    return status(function(a)
      local any = false
      for _, mon in ipairs(list(a)) do if who(a, mon) then shift(a, mon, stats) any = true end end
      return any
    end)
  end
  local function everyone(a) return K.everyone(a.b) end
  rules.FLOWER_SHIELD = each(everyone, function(a, mon) return is(a.b, mon, GRASS) end, { defense = 1 })
  rules.ROTOTILLER = each(everyone, function(a, mon) return is(a.b, mon, GRASS) and K.grounded(a.b, mon) end,
    { attack = 1, specialAttack = 1 })
  local function charged(a, mon) local n = Rules.ability(a.b, mon) return n == 57 or n == 58 end -- Plus, Minus
  rules.MAGNETIC_FLUX = each(team, charged, { defense = 1, specialDefense = 1 })
  rules.GEAR_UP = each(team, charged, { attack = 1, specialAttack = 1 })
  moves.AROMATIC_MIST = status(function(a)
    if a.target == a.source or not K.allied(a.b, a.source, a.target) then return false end
    shift(a, a.target, { specialDefense = 1 })
  end)
  rules.SPEED_SWAP = status(function(a)
    local data = a.b.data
    local mine, theirs = data:stat(a.source, 4), data:stat(a.target, 4)
    me(a).ndxSpeed, them(a).ndxSpeed = theirs, mine
    tell(a.b, called(a.b, a.source) .. " switched Speed with its target!")
  end)
  rules.DOODLE = status(function(a)
    local ability, any = Rules.ability(a.b, a.target), false
    if ability == 0 then return false end
    for _, mon in ipairs(team(a)) do
      if Rules.ability(a.b, mon) ~= ability and K.settles(a.move.id, K.key(a.b, mon), K.key(a.b, a.target)) then
        state(a, mon).ndxAbility, any = ability, true
        tell(a.b, called(a.b, mon) .. " acquired " .. K.abilityName(a.b, ability) .. "!")
      end
    end
    return any
  end)

  -- ------- leaving
  rules.SHED_TAIL = status(function(a)
    local mon = a.source
    local cost = ceil(mon.maxHp / 2)
    if mon.hp <= cost or not K.reserve(a.b, mon) then return false end
    mon.hp = mon.hp - cost
    Rules.side(a.b, mon).ndxDoll = max(1, floor(mon.maxHp / 4))
    tell(a.b, called(a.b, mon) .. " shed its tail to create a decoy!")
    leaves(a)
  end)
  -- Snow is the game's hail (its picture, Blizzard, Ice Body, Aurora Veil) with a mark: it hurts nobody, and
  -- Ice types have half as much Defense again. battle_rules.lua, abilities.lua and cart_rules.lua ask for field.snow.
  local function snows(a)
    if field(a).snow then return false end
    a.b.weather, a.b.weatherTurns, a.b.fieldWeather = "hail", K.skyTurns and K.skyTurns(a.b, a.source, "hail", 5) or 5, nil
    field(a).snow = true
    tell(a.b, "It started to snow!")
    return true
  end
  moves.SNOWSCAPE = status(snows)
  rules.CHILLY_RECEPTION = status(function(a)
    tell(a.b, called(a.b, a.source) .. " is preparing to tell a chillingly bad joke!")
    if not snows(a) and not K.reserve(a.b, a.source) then return false end
    leaves(a)
  end)

  -- ------- with others around
  moves.SPOTLIGHT = status(function(a)
    them(a).ndxCenter = a.b.turn
    tell(a.b, called(a.b, a.target) .. " became the center of attention!")
  end)
  moves.INSTRUCT = status(function(a)
    local s, slot = them(a), nil
    for _, own in ipairs(a.target.moves) do if s.last and own.id == s.last.id then slot = own end end
    local aim = s.ndxAim
    if not slot or slot.pp <= 0 or s.charge or s.recharge or slot.id == a.move.id or not aim or aim.hp <= 0
      or not K.out(a.b, aim) then return false end
    tell(a.b, called(a.b, a.target) .. " followed " .. called(a.b, a.source) .. "'s instructions!")
    slot.pp = slot.pp - 1
    a.b:call(a.target, aim, slot.id, slot)
  end)

  -- ------- Z-Moves
  -- five stats: a status move's own bytes have room for three
  moves.EXTREME_EVOBOOST = status(function(a)
    shift(a, a.source, { attack = 2, defense = 2, speed = 2, specialAttack = 2, specialDefense = 2 })
  end)
  moves.GUARDIAN_OF_ALOLA = { part = 3 / 4 }
  moves.LIGHT_THAT_BURNS_THE_SKY = moves.PHOTON_GEYSER
  moves.SEARING_SUNRAZE_SMASH, moves.MENACING_MOONRAZE_MAELSTROM = { breaks = true }, { breaks = true }
  moves.SPLINTERED_STORMSHARDS = { done = function(a) if a.landed then M.endTerrain(a.b) end end }
  moves.GENESIS_SUPERNOVA = { done = function(a)
    if not a.landed or a.sheer or terrain(a) == "PSYCHIC" then return end
    field(a).terrain = { kind = "PSYCHIC", turns = K.holds(a.b, a.source, "terrainExtender") and 8 or 5 }
    tell(a.b, M.TERRAINS.PSYCHIC.on)
  end }

  -- what cart_moves.lua's are made of
  M.tools = { me = me, them = them, state = state, covered = covered, guarded = guarded, lose = lose, heal = heal, team = team,
    shift = shift, nudge = nudge, status = status, cure = cure, double = double, fixed = fixed, leaves = leaves, half = half,
    formType = formType, falls = falls }

  -- the ones whose `before` says what type they have, which a type hint asks too
  M.TYPED = { REVELATION_DANCE = true, TERRAIN_PULSE = true, TERA_BLAST = true, TERA_STARSTORM = true, IVY_CUDGEL = true,
    MULTI_ATTACK = true, RAGING_BULL = true, AURA_WHEEL = true }

  -- ------- the entry of a move
  -- row: of data/gen12/moves.lua, category: 0 status, 1 physical, 2 special, f: move_facts.lua's.
  -- nil for one this game has no way to do.
  function M.entry(row, category, f)
    local special = moves[row.id] or rules[row.mech and row.mech.rule or ""]
    local entry = {}
    for key, value in pairs(special or {}) do entry[key] = value end
    entry.types = M.TYPED[row.id] or nil
    entry.through, entry.thaws = f.flags.bypasssub, f.flags.defrost
    if category == 0 then
      if not entry.status and not (f.user or f.target) and not f.ailment then return nil end
      -- the record's own changes would come on top
      if entry.status then f.user, f.target, f.ailment = nil, nil, nil end
      if f.user then entry.target = 7 end
      return entry
    end
    if f.crit == 6 then entry.crits = true elseif (f.crit or 0) > 0 then entry.high = true end
    if entry.hits and not entry.some then f.min, f.max = nil, nil end
    -- whoever has used Minimize: surely, and twice as hard
    if f.flags.minimize then
      local power = entry.power
      entry.power = function(a, p)
        if power then p = power(a, p) end
        return them(a).ndxSmall and p * 2 or p
      end
      entry.accuracy = function(a) return them(a).ndxSmall and 0 or a.move.accuracy end
    end
    if f.flags.recharge then entry.effect = 80 end
    if f.ailment == "TRAP" then entry.effect = 42 end
    if entry.own == false then f.user = nil end
    if f.user then
      -- once, whoever and however often it hits
      local stats, chance, done = f.user, f.chance or 100, entry.done
      entry.done = function(a)
        if a.landed and not a.sheer and a.source.hp > 0 and dice(100) <= chance then nudge(a, a.source, stats) end
        if done then done(a) end
      end
    end
    return entry
  end
  return M
end
