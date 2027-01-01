-- What the abilities newer than the cartridge do on the DS games, without an engine: HeartGold's side is
-- src/gen4/abilities.lua, Black's src/gen5/abilities.lua. Each tells the rules what they ask (`q`, a hit)
-- and carries out what they answer (`e`, the things that can be done to a battle).
--
-- An ability is its KEY here ("TOUGH_CLAWS") and its National number in a battle, the way the cartridge's
-- own are numbered. The one without a National number is SPECIAL_ORDER, 315. Numbers are never moved.
--
-- q (a hit): id (the move), kind (type name), class ("physical", "special"), contact, times (what the types
--   make of it), power, user / target (keys), ally / guard (keys of their partners), out (key -> how many of
--   them stand on the field), weather, under / below (the terrain the user / the target stands on), full (the
--   target's HP are), low (the user has half or less), burned, poisoned (the user), fallen (of its team),
--   moved (the target has had its turn), fresh (it came out this turn), added (the move has an added
--   effect), female / male pairs are the engine's own.
return function(opts)
  local R = { key = {}, number = {}, name = {}, text = {}, flags = {} }

  -- ------- names and numbers
  local function add(slug, n, name, text)
    local key = slug:upper():gsub("%-", "_")
    R.key[n], R.number[key], R.name[key], R.text[key] = key, n, name, text
  end
  for _, row in ipairs(opts.api) do add(row.slug, row.n, row.name, row.shortEffect) end
  for _, def in ipairs(opts.defs) do
    if def.slug == "special-order" then add(def.slug, 315, "Special Order", def.text) end
    local key = def.slug:upper():gsub("%-", "_")
    if R.number[key] then R.text[key] = def.text end
  end
  -- a species' own: what PokeAPI names, in its order. -> first, second, hidden (numbers)
  local byName = {}
  for key, name in pairs(R.name) do byName[name:lower()] = byName[name:lower()] or R.number[key] end
  byName["as one"] = nil
  function R.own(list)
    local out, hidden = {}, nil
    for _, row in ipairs(list or {}) do
      local n = byName[row.name:lower()]
      if row.hidden then hidden = n elseif n and out[1] ~= n then out[#out + 1] = n end
    end
    return out[1], out[2], hidden
  end

  -- the kinds of moves, by number
  local number = {}
  for _, row in ipairs(opts.moves) do number[row.strippedId or ""] = row.n end
  for kind, list in pairs(opts.flags) do
    R.flags[kind] = {}
    for id in pairs(list) do if number[id] then R.flags[kind][number[id]] = true end end
  end
  local function set(text)
    local out = {}
    for word in text:gmatch("%S+") do out[word] = true end
    return out
  end
  local function moves(text)
    local out = {}
    for word in text:gmatch("%S+") do out[number[word] or -1] = true end
    return out
  end
  R.flags.heal = moves("ABSORB MEGADRAIN GIGADRAIN LEECHLIFE DRAINPUNCH HORNLEECH PARABOLICCHARGE DRAININGKISS "
    .. "OBLIVIONWING DREAMEATER RECOVER SOFTBOILED MILKDRINK SLACKOFF ROOST MOONLIGHT MORNINGSUN SYNTHESIS REST WISH "
    .. "HEALORDER SHOREUP STRENGTHSAP JUNGLEHEALING LIFEDEW LUNARBLESSING HEALPULSE FLORALHEALING PURIFY SWALLOW "
    .. "HEALINGWISH LUNARDANCE MATCHAGOTCHA BITTERBLADE REVIVALBLESSING")
  R.flags.mental = moves("TAUNT TORMENT ENCORE DISABLE HEALBLOCK ATTRACT")
  R.flags.weather = moves("RAINDANCE SUNNYDAY SANDSTORM HAIL SNOWSCAPE CHILLYRECEPTION")
  R.flags.surf = moves("SURF DIVE")
  -- never a second hit from Parental Bond
  R.flags.single = moves("EXPLOSION SELFDESTRUCT MISTYEXPLOSION FLING ENDEAVOR SOLARBEAM SOLARBLADE SKYATTACK RAZORWIND "
    .. "SKULLBASH FLY DIG DIVE BOUNCE PHANTOMFORCE SHADOWFORCE METEORBEAM ELECTROSHOT FUTURESIGHT DOOMDESIRE ROLLOUT "
    .. "ICEBALL UPROAR OUTRAGE THRASH PETALDANCE RAGINGFURY DRAGONRAGE SONICBOOM SEISMICTOSS NIGHTSHADE SUPERFANG "
    .. "RUINATION NATURESMADNESS PSYWAVE COUNTER MIRRORCOAT METALBURST COMEUPPANCE FISSURE GUILLOTINE HORNDRILL "
    .. "SHEERCOLD SPITUP BEATUP FOCUSPUNCH BIDE FINALGAMBIT HYPERBEAM GIGAIMPACT STRUGGLE")
  local function flag(kind, id) return (R.flags[kind] or {})[id] == true end
  R.flag = flag

  -- ------- which ones others can touch (data/ability_flags.lua)
  local function marked(kind)
    local out = {}
    for key in pairs(R.number) do if (opts.traits[kind] or {})[(key:gsub("_", ""))] then out[key] = true end end
    return out
  end
  -- the target's ability stays although the attacker breaks molds
  local breakable = marked("breakable")
  R.SOLID = {}
  for key in pairs(R.number) do if not breakable[key] then R.SOLID[key] = true end end
  -- nothing takes these away: not Neutralizing Gas, Gastro Acid, Mummy nor Worry Seed
  R.FIXED = marked("cantsuppress")
  R.FIXED.NEUTRALIZING_GAS = true
  R.BREAKS = set("MOLD_BREAKER TERAVOLT TURBOBLAZE")
  -- never handed on: by Receiver; by Trace; by Role Play and Doodle; by Entrainment; by Skill Swap and Wandering Spirit
  R.OWN, R.UNTRACED, R.UNPLAYED = marked("noreceiver"), marked("notrace"), marked("failroleplay")
  R.UNSHARED, R.UNSWAPPED = marked("noentrain"), marked("failskillswap")
  -- Whether a move may change whose abilities: Role Play, Doodle, Skill Swap, Gastro Acid, Worry Seed, Simple Beam,
  -- Entrainment, by number. mine, theirs: the keys of the user and the target
  local REPLACES = { [388] = "INSOMNIA", [493] = "SIMPLE" }
  function R.settles(id, mine, theirs)
    if not theirs then return false end
    if id == 272 or id == 867 then return not R.UNPLAYED[theirs] and not R.FIXED[mine] end
    if id == 285 then return mine ~= nil and not R.UNSWAPPED[mine] and not R.UNSWAPPED[theirs] end
    if R.FIXED[theirs] and theirs ~= "NEUTRALIZING_GAS" then return false end
    if id == 494 then return mine ~= nil and not R.UNSHARED[mine] and theirs ~= "TRUANT" and theirs ~= mine end
    return id == 380 or theirs ~= "TRUANT" and theirs ~= REPLACES[id]
  end

  -- ------- how hard a hit is: the user's side, then the target's
  local function kind(name, by) return function(q) return q.kind == name and by end end
  local function flagged(name, by) return function(q) return flag(name, q.id) and by end end
  local function overlord(q) return 1 + math.min(5, q.fallen or 0) / 10 end
  R.POWER = {
    STRONG_JAW = flagged("bite", 1.5), MEGA_LAUNCHER = flagged("pulse", 1.5), SHARPNESS = flagged("slicing", 1.5),
    PUNK_ROCK = flagged("sound", 1.3), IRON_FIST = flagged("punch", 1.2),
    TOUGH_CLAWS = function(q) return q.contact and 1.3 end,
    RECKLESS = function(q) return q.recoil and 1.2 end,
    TECHNICIAN = function(q) return (q.power or 0) <= 60 and 1.5 end,
    SHEER_FORCE = function(q) return q.added and 1.3 end,
    SAND_FORCE = function(q) return q.weather == "sand" and (q.kind == "ROCK" or q.kind == "GROUND" or q.kind == "STEEL") and 1.3 end,
    ANALYTIC = function(q) return q.moved and 1.3 end,
    STAKEOUT = function(q) return q.fresh and 2 end,
    WATER_BUBBLE = kind("WATER", 2), STEELWORKER = kind("STEEL", 1.5), TRANSISTOR = kind("ELECTRIC", 1.3),
    DRAGONS_MAW = kind("DRAGON", 1.5), ROCKY_PAYLOAD = kind("ROCK", 1.5), FIRE_MANE = kind("FIRE", 1.5),
    STEELY_SPIRIT = kind("STEEL", 1.5), SUPREME_OVERLORD = overlord,
    NEUROFORCE = function(q) return q.times > 1 and 1.25 end,
    TINTED_LENS = function(q) return q.times < 1 and 2 end,
    DEFEATIST = function(q) return q.low and 0.5 end,
    GORILLA_TACTICS = function(q) return q.class == "physical" and 1.5 end,
    FLARE_BOOST = function(q) return q.class == "special" and q.burned and 1.5 end,
    TOXIC_BOOST = function(q) return q.class == "physical" and q.poisoned and 1.5 end,
    SOLAR_POWER = function(q) return q.class == "special" and q.weather == "sun" and 1.5 end,
    ORICHALCUM_PULSE = function(q) return q.class == "physical" and q.weather == "sun" and 4 / 3 end,
    HADRON_ENGINE = function(q) return q.class == "special" and q.under == "ELECTRIC" and 4 / 3 end,
    SNIPER = function(q) return q.critical and 1.5 end,
    HUSTLE = function(q) return q.class == "physical" and 1.5 end,
    FLOWER_GIFT = function(q) return q.class == "physical" and q.weather == "sun" and 1.5 end,
  }
  R.CHEER = { STEELY_SPIRIT = kind("STEEL", 1.5), POWER_SPOT = function() return 1.3 end,
    BATTERY = function(q) return q.class == "special" and 1.3 end, FLOWER_GIFT = R.POWER.FLOWER_GIFT }
  R.GUARD = {
    MULTISCALE = function(q) return q.full and 0.5 end, SHADOW_SHIELD = function(q) return q.full and 0.5 end,
    TERA_SHELL = function(q) return q.full and q.times >= 1 and 0.5 / q.times end,
    FLUFFY = function(q) return (q.contact and 0.5 or 1) * (q.kind == "FIRE" and 2 or 1) end,
    FILTER = function(q) return q.times > 1 and 0.75 end, SOLID_ROCK = function(q) return q.times > 1 and 0.75 end,
    PRISM_ARMOR = function(q) return q.times > 1 and 0.75 end,
    FUR_COAT = function(q) return q.class == "physical" and 0.5 end,
    ICE_SCALES = function(q) return q.class == "special" and 0.5 end,
    PUNK_ROCK = flagged("sound", 0.5), WATER_BUBBLE = kind("FIRE", 0.5), PURIFYING_SALT = kind("GHOST", 0.5),
    HEATPROOF = kind("FIRE", 0.5), THICK_FAT = function(q) return (q.kind == "FIRE" or q.kind == "ICE") and 0.5 end,
    DRY_SKIN = kind("FIRE", 1.25),
    GRASS_PELT = function(q) return q.class == "physical" and q.below == "GRASSY" and 2 / 3 end,
    FLOWER_GIFT = function(q) return q.class == "special" and q.weather == "sun" and 2 / 3 end,
    AURA_GUARD = function(q) return q.contact and 0.5 end,
  }
  -- native: the keys the engine sees to by itself
  local native = opts.native
  R.native = native
  local function ask(list, key, q)
    if not key or native[key] then return 1 end
    return list[key] and list[key](q) or 1
  end
  function R.power(q)
    local times = ask(R.POWER, q.user, q) * ask(R.CHEER, q.ally, q)
    local out = q.out
    local aura = q.kind == "FAIRY" and out.FAIRY_AURA or q.kind == "DARK" and out.DARK_AURA
    if aura then times = times * (out.AURA_BREAK and 0.75 or 4 / 3) end
    local weak, thin = "TABLETS_OF_RUIN", "SWORD_OF_RUIN"
    if q.class == "special" then weak, thin = "VESSEL_OF_RUIN", "BEADS_OF_RUIN" end
    if out[weak] and q.user ~= weak then times = times * 0.75 end
    if out[thin] and q.target ~= thin then times = times / 0.75 end
    return times
  end
  function R.guard(q)
    return ask(R.GUARD, q.target, q) * (q.guard == "FRIEND_GUARD" and 0.75 or 1)
      * (q.guard == "FLOWER_GIFT" and ask(R.GUARD, q.guard, q) or 1)
  end

  -- ------- before a move
  local ATE = { REFRIGERATE = "ICE", GALVANIZE = "ELECTRIC", PIXILATE = "FAIRY", AERILATE = "FLYING", DRAGONIZE = "DRAGON" }
  -- the type a damaging move takes, and what that is worth
  function R.turns(key, id, type)
    if not key or native[key] then return nil end
    if ATE[key] and type == "NORMAL" then return ATE[key], 1.2 end
    if key == "NORMALIZE" and type ~= "NORMAL" then return "NORMAL", 1.2 end
    if key == "LIQUID_VOICE" and flag("sound", id) then return "WATER", 1 end
  end
  function R.priority(key, id, type, status, full)
    if not key or native[key] then return 0 end
    if key == "PRANKSTER" then return status and 1 or 0 end
    if key == "GALE_WINGS" then return type == "FLYING" and full and 1 or 0 end
    if key == "TRIAGE" then return flag("heal", id) and 3 or 0 end
    return 0
  end
  -- a type that does nothing to it: how many stages of what, or a quarter of its HP
  R.DRINKS = { SAP_SIPPER = { "GRASS", attack = 1 }, WELL_BAKED_BODY = { "FIRE", defense = 2 },
    EARTH_EATER = { "GROUND", heal = true }, WATER_ABSORB = { "WATER", heal = true }, DRY_SKIN = { "WATER", heal = true },
    VOLT_ABSORB = { "ELECTRIC", heal = true }, MOTOR_DRIVE = { "ELECTRIC", speed = 1 },
    LIGHTNING_ROD = { "ELECTRIC", spAtk = 1 }, STORM_DRAIN = { "WATER", spAtk = 1 } }
  function R.drinks(key, id, type)
    if not key or native[key] then return nil end
    if key == "WIND_RIDER" and flag("wind", id) then return { attack = 1 } end
    local row = R.DRINKS[key]
    return row and row[1] == type and row or nil
  end
  R.BLOCKERS = set("QUEENLY_MAJESTY DAZZLING ARMOR_TAIL")
  -- What keeps a move off somebody else: the key of the ability that does, and whether it is its partner's.
  -- m: id, status, priority, aimed (at the target, not at a side), foe (it comes from the other side)
  function R.bars(key, partner, m)
    if m.foe and m.aimed and (m.priority or 0) > 0 then
      if R.BLOCKERS[key] then return key end
      if R.BLOCKERS[partner] then return partner, true end
    end
    if m.foe and flag("mental", m.id) then
      if key == "AROMA_VEIL" then return key end
      if partner == "AROMA_VEIL" then return partner, true end
    end
    if key and not native[key] then
      if key == "BULLETPROOF" and flag("bullet", m.id) or key == "SOUNDPROOF" and flag("sound", m.id)
        or key == "OVERCOAT" and flag("powder", m.id) then return key end
    end
    if key == "GOOD_AS_GOLD" and m.status and m.aimed then return key end
    if key == "TELEPATHY" and not m.foe and not m.status then return key end
  end
  -- What keeps a condition off (poison, toxic, burn, paralyze, sleep, freeze). grass: it is a Grass type;
  -- hale: it has more than half its HP.
  local AWAKE = set("INSOMNIA VITAL_SPIRIT")
  function R.shuns(key, partner, condition, grass, hale)
    if condition == "confusion" or condition == "love" then return key == "OWN_TEMPO" and condition == "confusion" and key or nil end
    if key == "PURIFYING_SALT" or key == "COMATOSE" or key == "SHIELDS_DOWN" and hale then return key end
    if condition == "burn" and (key == "WATER_BUBBLE" or key == "THERMAL_EXCHANGE") then return key end
    if condition == "sleep" and AWAKE[key] and not native[key] then return key end
    for _, one in ipairs({ key or false, partner or false }) do
      if one == "SWEET_VEIL" and condition == "sleep" or one == "PASTEL_VEIL" and (condition == "poison" or condition == "toxic")
        or one == "FLOWER_VEIL" and grass then return one end
    end
  end
  -- what keeps somebody else from lowering a stat
  local WHOLE = set("CLEAR_BODY WHITE_SMOKE FULL_METAL_BODY")
  local ONE = { BIG_PECKS = "defense", MINDS_EYE = "accuracy", KEEN_EYE = "accuracy", HYPER_CUTTER = "attack" }
  function R.keeps(key, partner, stat, grass)
    if key and (WHOLE[key] or ONE[key] == stat) and not native[key] then return key end
    if grass and key == "FLOWER_VEIL" then return key end
    if grass and partner == "FLOWER_VEIL" then return partner end
  end
  -- how much faster it is. own: volatile state { laden = it came with an item, slow = turns left of Slow Start }
  function R.speed(key, weather, terrain, own)
    if not key or native[key] then return 1 end
    if key == "SAND_RUSH" and weather == "sand" or key == "SLUSH_RUSH" and weather == "hail"
      or key == "SWIFT_SWIM" and weather == "rain" or key == "CHLOROPHYLL" and weather == "sun"
      or key == "SURGE_SURFER" and terrain == "ELECTRIC" or key == "UNBURDEN" and own.lightened then return 2 end
    return 1
  end

  -- ------- what a hit sets off. e: what can be done, me: whose ability, by: the attacker, q: the hit with
  -- lost (HP), before (its HP until then), critical
  local function raises(stats) return function(e, me) e.raise(me, stats, true) end end
  local function sticky(e, me, by, q) if q.contact and e.up(by) then e.raise(by, { speed = -1 }, me) end end
  local function hands(e, me, by, q)
    local mine, theirs = e.key(me), e.key(by)
    if not q.contact or not e.up(by) or not theirs or R.FIXED[theirs] and theirs ~= "NEUTRALIZING_GAS" or theirs == "MUMMY"
      or theirs == mine then return end
    e.set(by, mine)
    e.tell(e.called(by) .. " acquired " .. R.name[mine] .. "!", by)
  end
  local function crossed(me, q, hp, max) return q.before * 2 > max and hp * 2 <= max and hp > 0 end
  local function charges(e, me) e.charge(me) end
  local function pricks(part) return function(e, me, by, q)
    if q.contact and e.up(by) and e.key(by) ~= "MAGIC_GUARD" then
      e.hurt(by, e.max(by) / part, e.called(by) .. " was hurt by " .. e.called(me) .. "'s " .. R.name[e.key(me) or "ROUGH_SKIN"] .. "!")
    end
  end end
  local function infects(...)
    local kinds = { ... }
    return function(e, me, by, q)
      if q.contact and e.up(by) and e.random(100) <= 30 then e.ail(by, kinds[#kinds > 1 and e.random(#kinds) or 1], me) end
    end
  end
  R.STRUCK = {
    JUSTIFIED = function(e, me, by, q) if q.kind == "DARK" then e.raise(me, { attack = 1 }, true) end end,
    RATTLED = function(e, me, by, q)
      if q.kind == "DARK" or q.kind == "BUG" or q.kind == "GHOST" then e.raise(me, { speed = 1 }, true) end
    end,
    STAMINA = raises({ defense = 1 }),
    WEAK_ARMOR = function(e, me, by, q) if q.class == "physical" then e.raise(me, { defense = -1, speed = 2 }, true) end end,
    WATER_COMPACTION = function(e, me, by, q) if q.kind == "WATER" then e.raise(me, { defense = 2 }, true) end end,
    THERMAL_EXCHANGE = function(e, me, by, q) if q.kind == "FIRE" then e.raise(me, { attack = 1 }, true) end end,
    STEAM_ENGINE = function(e, me, by, q)
      if q.kind == "FIRE" or q.kind == "WATER" then e.raise(me, { speed = 6 }, true) end
    end,
    ANGER_POINT = function(e, me, by, q) if q.critical then e.raise(me, { attack = 12 }, true) end end,
    IRON_BARBS = pricks(8), ROUGH_SKIN = pricks(8), GOOEY = sticky, TANGLING_HAIR = sticky,
    STATIC = infects("paralyze"), POISON_POINT = infects("poison"), FLAME_BODY = infects("burn"),
    EFFECT_SPORE = infects("poison", "paralyze", "sleep"),
    SPICY_SPRAY = function(e, me, by) if e.up(by) then e.ail(by, "burn", me) end end,
    MUMMY = hands, LINGERING_AROMA = hands,
    WANDERING_SPIRIT = function(e, me, by, q)
      local theirs = e.key(by)
      if not q.contact or not e.up(by) or not theirs or R.UNSWAPPED[theirs] or theirs == "WANDERING_SPIRIT" then return end
      e.set(by, "WANDERING_SPIRIT")
      e.set(me, theirs)
      e.tell(e.called(me) .. " swapped Abilities with its target!", me)
    end,
    CURSED_BODY = function(e, me, by, q)
      local other = e.partner(by)
      if not e.up(by) or e.key(by) == "AROMA_VEIL" or other and e.up(other) and e.key(other) == "AROMA_VEIL" then return end
      if e.random(100) <= 30 then e.disable(by, q.id, me) end
    end,
    COTTON_DOWN = function(e, me)
      for _, mon in ipairs(e.out()) do if mon ~= me then e.raise(mon, { speed = -1 }, me) end end
    end,
    SAND_SPIT = function(e) e.weather("sand", 5, "A sandstorm kicked up!") end,
    SEED_SOWER = function(e) e.terrain("GRASSY") end,
    ELECTROMORPHOSIS = charges,
    WIND_POWER = function(e, me, by, q) if flag("wind", q.id) then e.charge(me) end end,
    TOXIC_DEBRIS = function(e, me, by, q) if q.class == "physical" then e.debris(by) end end,
    PERISH_BODY = function(e, me, by, q) if q.contact and e.up(by) then e.perish(me, by) end end,
    PICKPOCKET = function(e, me, by, q) if q.contact and e.up(by) then e.steal(me, by) end end,
    BERSERK = function(e, me, by, q)
      if crossed(me, q, e.hp(me), e.max(me)) then e.raise(me, { spAtk = 1 }, true) end
    end,
    ANGER_SHELL = function(e, me, by, q)
      if crossed(me, q, e.hp(me), e.max(me)) then
        e.raise(me, { attack = 1, spAtk = 1, speed = 1, defense = -1, spDef = -1 }, true)
      end
    end,
    WIMP_OUT = function(e, me, by, q) if crossed(me, q, e.hp(me), e.max(me)) then e.leave(me) end end,
    COLOR_CHANGE = function(e, me, by, q) e.become(me, q.kind) end,
    GULP_MISSILE = function(e, me, by)
      local prey = e.stay(me).prey
      if not prey then return end
      e.stay(me).prey = nil
      e.form(me, nil, e.called(me) .. " spat out its catch!")
      if not e.up(by) then return end
      if e.key(by) ~= "MAGIC_GUARD" then e.hurt(by, e.max(by) / 4, e.called(by) .. " was hit by the prey!") end
      if not e.up(by) then return end
      if prey == "CRAMORANT_GORGING" then e.ail(by, "paralyze", me) else e.raise(by, { defense = -1 }, me) end
    end,
  }
  R.STRUCK.EMERGENCY_EXIT = R.STRUCK.WIMP_OUT
  -- those that also work when the hit was the last one
  R.LAST = {
    AFTERMATH = function(e, me, by, q)
      if q.contact and e.up(by) and e.key(by) ~= "MAGIC_GUARD" and not e.anyone("DAMP") then
        e.hurt(by, e.max(by) / 4, e.called(by) .. " was hurt by the Aftermath!")
      end
    end,
    INNARDS_OUT = function(e, me, by, q)
      if e.up(by) and e.key(by) ~= "MAGIC_GUARD" then
        e.hurt(by, q.before, e.called(by) .. " was hurt by " .. e.called(me) .. "'s Innards Out!")
      end
    end,
    GULP_MISSILE = R.STRUCK.GULP_MISSILE, IRON_BARBS = R.STRUCK.IRON_BARBS, ROUGH_SKIN = R.STRUCK.ROUGH_SKIN,
    COTTON_DOWN = R.STRUCK.COTTON_DOWN, GOOEY = sticky, TANGLING_HAIR = sticky, SPICY_SPRAY = R.STRUCK.SPICY_SPRAY,
    SAND_SPIT = R.STRUCK.SAND_SPIT, SEED_SOWER = R.STRUCK.SEED_SOWER, TOXIC_DEBRIS = R.STRUCK.TOXIC_DEBRIS,
    MUMMY = hands, LINGERING_AROMA = hands, WANDERING_SPIRIT = R.STRUCK.WANDERING_SPIRIT, PERISH_BODY = R.STRUCK.PERISH_BODY,
    CURSED_BODY = R.STRUCK.CURSED_BODY, STATIC = R.STRUCK.STATIC, POISON_POINT = R.STRUCK.POISON_POINT,
    FLAME_BODY = R.STRUCK.FLAME_BODY, EFFECT_SPORE = R.STRUCK.EFFECT_SPORE,
  }
  -- the attacker's, after a hit of its own
  R.LANDED = {
    POISON_TOUCH = function(e, me, on, q) if q.contact and e.up(on) and e.random(100) <= 30 then e.ail(on, "poison", me) end end,
    TOXIC_CHAIN = function(e, me, on) if e.up(on) and e.random(100) <= 30 then e.ail(on, "toxic", me) end end,
    STENCH = function(e, me, on) if e.up(on) and e.random(100) <= 10 then e.flinch(on) end end,
    MAGICIAN = function(e, me, on) e.steal(me, on) end,
  }
  local function proud(stat) return function(e, me) e.raise(me, { [stat] = 1 }, true) end end
  -- the highest of its stats, whatever they were raised or lowered by
  local function best(e, me) e.raise(me, { [e.best(me, true)] = 1 }, true) end
  -- it has knocked somebody out
  R.FELLS = { MOXIE = proud("attack"), CHILLING_NEIGH = proud("attack"), AS_ONE_GLASTRIER = proud("attack"),
    GRIM_NEIGH = proud("spAtk"), AS_ONE_SPECTRIER = proud("spAtk"), BEAST_BOOST = best, EELEVATE = best }
  function R.FELLS.BATTLE_BOND(e, me) e.form(me, "GRENINJA_ASH", e.called(me) .. " became Ash-Greninja!") end
  -- somebody else has fainted: `one`, and whether it was its partner
  R.FALLEN = {
    SOUL_HEART = proud("spAtk"),
    RECEIVER = function(e, me, one, partner)
      local key = partner and e.key(one, true)
      if not key or R.OWN[key] then return end
      e.tell(e.called(one) .. "'s " .. R.name[key] .. " was taken over!", me)
      e.set(me, key)
    end,
  }
  R.FALLEN.POWER_OF_ALCHEMY = R.FALLEN.RECEIVER

  -- ------- coming out
  local function surge(kind) return function(e, me) e.terrain(kind) end end
  local function calls(weather, text) return function(e) e.weather(weather, e.sky, text) end end
  local function says(text) return function(e, me) e.tell(e.called(me) .. text, me) end end
  local function first(stats) return function(e, me)
    if e.battle(me).proud then return end
    e.battle(me).proud = true
    e.raise(me, stats, true)
  end end
  R.STRONG = {
    PRIMORDIAL_SEA = { weather = "rain", start = "A heavy rain began to fall!", type = "FIRE",
      stays = "There is no relief from this heavy rain!", ends = "The heavy rain has lifted!",
      fizzles = "The Fire-type attack fizzled out in the heavy rain!" },
    DESOLATE_LAND = { weather = "sun", start = "The sunlight turned extremely harsh!", type = "WATER",
      stays = "The extremely harsh sunlight was not lessened at all!", ends = "The harsh sunlight faded!",
      fizzles = "The Water-type attack evaporated in the harsh sunlight!" },
    DELTA_STREAM = { start = "Mysterious strong winds are protecting Flying-type Pokémon!",
      stays = "The mysterious strong winds blow on regardless!", ends = "The mysterious strong winds have dissipated!" },
  }
  R.ENTRY = {
    ELECTRIC_SURGE = surge("ELECTRIC"), PSYCHIC_SURGE = surge("PSYCHIC"), GRASSY_SURGE = surge("GRASSY"),
    MISTY_SURGE = surge("MISTY"), HADRON_ENGINE = surge("ELECTRIC"),
    ORICHALCUM_PULSE = calls("sun", "The sunlight turned harsh!"), DROUGHT = calls("sun", "The sunlight turned harsh!"),
    DRIZZLE = calls("rain", "It started to rain!"), SAND_STREAM = calls("sand", "A sandstorm kicked up!"),
    SNOW_WARNING = calls("hail", "It started to hail!"),
    INTREPID_SWORD = first({ attack = 1 }), DAUNTLESS_SHIELD = first({ defense = 1 }),
    SPECIAL_ORDER = raises({ spAtk = 1 }),
    WIND_RIDER = function(e, me) if e.tailwind(me) then e.raise(me, { attack = 1 }, true) end end,
    SCREEN_CLEANER = function(e, me) e.screens(me) end,
    SUPERSWEET_SYRUP = function(e, me)
      if e.battle(me).syrup then return end
      e.battle(me).syrup = true
      e.tell("A supersweet aroma is wafting from the syrup covering " .. e.called(me) .. "!", me)
      for _, foe in ipairs(e.foes(me)) do e.raise(foe, { evasion = -1 }, me) end
    end,
    PASTEL_VEIL = function(e, me)
      local other = e.partner(me)
      if other and e.poisoned(other) then
        e.cure(other)
        e.tell(e.called(other) .. " was cured of its poisoning!", other)
      end
    end,
    CURIOUS_MEDICINE = function(e, me)
      local other = e.partner(me)
      if other and e.level(other) then e.tell(e.called(other) .. "'s stat changes were removed!", other) end
    end,
    HOSPITALITY = function(e, me)
      local other = e.partner(me)
      if other and e.hp(other) < e.max(other) then
        e.heal(other, e.max(other) / 4, e.called(other) .. " drank down all the matcha that " .. e.called(me) .. " made!")
      end
    end,
    COSTAR = function(e, me)
      local other = e.partner(me)
      if other and e.copy(me, other) then e.tell(e.called(me) .. " copied " .. e.called(other) .. "'s stat changes!", me) end
    end,
    IMPOSTER = function(e, me) e.transform(me) end,
    UNNERVE = function(e, me)
      e.tell((e.mine(me) and "The foe's team" or "Your team") .. " is too nervous to eat Berries!", me)
    end,
    MOLD_BREAKER = says(" breaks the mold!"), TERAVOLT = says(" is radiating a bursting aura!"),
    TURBOBLAZE = says(" is radiating a blazing aura!"), PRESSURE = says(" is exerting its Pressure!"),
    DARK_AURA = says(" is radiating a dark aura!"), FAIRY_AURA = says(" is radiating a fairy aura!"),
    AURA_BREAK = says(" reversed all other Pokémon's auras!"), COMATOSE = says(" is drowsing!"),
    NEUTRALIZING_GAS = function(e, me) e.tell("Neutralizing gas filled the area!", me) end,
    TABLETS_OF_RUIN = says("'s Tablets of Ruin weakened the Attack of all surrounding Pokémon!"),
    SWORD_OF_RUIN = says("'s Sword of Ruin weakened the Defense of all surrounding Pokémon!"),
    VESSEL_OF_RUIN = says("'s Vessel of Ruin weakened the Sp. Atk of all surrounding Pokémon!"),
    BEADS_OF_RUIN = says("'s Beads of Ruin weakened the Sp. Def of all surrounding Pokémon!"),
    TERAFORM_ZERO = function(e, me) e.clear(me) end,
    DOWNLOAD = function(e, me) e.raise(me, { [e.weaker(me)] = 1 }, true) end,
    TRACE = function(e, me)
      local list = {}
      for _, foe in ipairs(e.foes(me)) do
        local key = e.key(foe)
        if key and not R.UNTRACED[key] then list[#list + 1] = foe end
      end
      local foe = list[#list > 1 and e.random(#list) or 1]
      if not foe then return false end
      local key = e.key(foe)
      e.set(me, key)
      e.tell(e.called(me) .. " traced " .. e.called(foe) .. "'s " .. R.name[key] .. "!", me)
    end,
    FRISK = function(e, me)
      for _, foe in ipairs(e.foes(me)) do
        local item = e.item(foe)
        if item then e.tell(e.called(me) .. " frisked " .. e.called(foe) .. " and found its " .. item .. "!", me) end
      end
    end,
  }
  R.ENTRY.AS_ONE_GLASTRIER, R.ENTRY.AS_ONE_SPECTRIER = R.ENTRY.UNNERVE, R.ENTRY.UNNERVE
  for key, row in pairs(R.STRONG) do
    R.ENTRY[key] = function(e, me) e.strong(me, key, row) end
  end
  -- Ogerpon's masks; `aspects`: the species number of a form -> the stat it raises
  R.aspects = {}
  function R.ENTRY.EMBODY_ASPECT(e, me)
    local stat = R.aspects[type(me.id) == "number" and me.id or me.species]
    if stat then e.raise(me, { [stat] = 1 }, true) end
  end

  -- ------- the forms of a battle (data/form_changes.lua). e.shape(mon): the id of the one it is in, or nil.
  -- e.form(mon, id, text, now): it takes one that belongs to its species (nil: its own again), and says whether
  -- it can; now: in the middle of a move. e.slip(mon, id): the same unseen, as it leaves.
  local KINGS_SHIELD, RELIC_SONG, AURA_WHEEL = 588, 547, 783
  -- before its own move. now: during it
  function R.readies(e, me, id, status, now)
    if e.key(me) ~= "STANCE_CHANGE" then return end
    local blade = e.shape(me) == "AEGISLASH_BLADE"
    if id == KINGS_SHIELD then
      if blade then e.form(me, nil, "Changed to Shield Forme!", now) end
    elseif not status and not blade then e.form(me, "AEGISLASH_BLADE", "Changed to Blade Forme!", now) end
  end
  function R.spins(id, shape) return id == AURA_WHEEL and shape == "MORPEKO_HANGRY" and "DARK" or nil end
  local ORDER_UP, FIVE_UP = 856, { attack = 2, defense = 2, spAtk = 2, spDef = 2, speed = 2 }
  -- after its own move has hit
  function R.struck(e, me, id)
    if not e.up(me) then return end
    local rider = id == ORDER_UP and e.rider(me)
    if rider and e.stay(me).served ~= e.turn() then
      e.stay(me).served = e.turn()
      e.raise(me, { [rider] = 1 }, true)
    end
    if id == RELIC_SONG and e.stay(me).sang ~= e.turn() then
      e.stay(me).sang = e.turn()
      e.form(me, not e.shape(me) and "MELOETTA_PIROUETTE" or nil, e.called(me) .. " transformed!")
    elseif R.flags.surf[id] then R.catches(e, me) end
  end
  -- (Dive: as it goes under, on its first turn)
  function R.catches(e, me)
    if e.up(me) and e.key(me) == "GULP_MISSILE" and not e.stay(me).prey then
      local prey = e.hp(me) * 2 > e.max(me) and "CRAMORANT_GULPING" or "CRAMORANT_GORGING"
      if e.form(me, prey, e.called(me) .. " caught something!") then e.stay(me).prey = prey end
    end
  end
  -- Commander: Tatsugiri goes into the mouth of the Dondozo beside it, whichever of them came second
  function R.commands(e, me)
    if e.key(me) ~= "COMMANDER" then return end
    local other = e.partner(me)
    if not other or not e.up(me) or not e.up(other) or not e.mounts(me, other) then return end
    e.tell(e.called(me) .. " was swallowed by " .. e.called(other) .. " and became its commander!", me)
    e.raise(other, FIVE_UP, true)
  end
  -- Ball Fetch: the first Ball of a battle that didn't hold
  function R.fetches(e, item)
    for _, mon in ipairs(e.out()) do
      if e.mine(mon) and e.up(mon) and e.key(mon) == "BALL_FETCH" and not e.item(mon) then
        e.fetch(mon, item)
        return e.tell(e.called(mon) .. " picked up the " .. (e.item(mon) or "Poké Ball") .. " that was thrown!", mon)
      end
    end
  end
  -- The part of its HP a hit takes that its disguise or its ice stops; nil for any other hit.
  function R.soaks(e, me, key, physical)
    if key == "DISGUISE" and not e.battle(me).busted and e.takes(me, "MIMIKYU_BUSTED") then return 1 / 8 end
    if key == "ICE_FACE" and physical and not e.battle(me).noice and e.takes(me, "EISCUE_NOICE") then return 0 end
  end
  -- ... after which
  function R.broken(e, me, key)
    if key == "DISGUISE" then
      e.battle(me).busted = true
      e.tell("Its disguise served it as a decoy!", me)
      e.form(me, "MIMIKYU_BUSTED", e.called(me) .. "'s disguise was busted!")
    else
      e.battle(me).noice = true
      e.form(me, "EISCUE_NOICE", e.called(me) .. "'s Ice Face broke!")
    end
  end
  local function whether(want, id, on, off)
    return function(e, me)
      local wants, has = want(e, me), e.shape(me) ~= nil
      if wants == has then return end
      local form = type(id) == "function" and id(e, me) or id
      e.form(me, wants and form or nil, (wants and on or off):gsub("%%s", function() return e.called(me) end))
    end
  end
  local CORES = { [0] = "MINIOR_RED", "MINIOR_ORANGE", "MINIOR_YELLOW", "MINIOR_GREEN", "MINIOR_BLUE", "MINIOR_INDIGO", "MINIOR_VIOLET" }
  local function halved(e, me) return e.hp(me) * 2 <= e.max(me) end
  -- the ones that go by its HP
  R.ENTRY.SCHOOLING = whether(function(e, me) return e.grown(me) >= 20 and e.hp(me) * 4 > e.max(me) end,
    "WISHIWASHI_SCHOOL", "%s formed a school!", "%s stopped schooling!")
  R.ENTRY.SHIELDS_DOWN = whether(halved, function(e, me) return CORES[math.floor((e.pid(me) or 0) / 65536) % 65536 % 7] end,
    "Shields Down activated!", "Shields Down deactivated!")
  R.zen = whether(halved, function(e, me) return e.takes(me, "DARMANITAN_ZEN") and "DARMANITAN_ZEN" or "DARMANITAN_GALAR_ZEN" end,
    "%s transformed into Zen Mode!", "%s left Zen Mode!")
  -- hail and snow put the ice back
  function R.ENTRY.ICE_FACE(e, me)
    if not e.battle(me).noice or e.sees(me) ~= "hail" then return end
    e.battle(me).noice = nil
    e.form(me, nil, e.called(me) .. "'s Ice Face was restored!")
  end
  function R.ENTRY.ZERO_TO_HERO(e, me)
    if not e.battle(me).hero then return end
    e.battle(me).hero = nil
    e.tell(e.called(me) .. " underwent a heroic transformation!", me)
  end
  function R.ENTRY.TERA_SHIFT(e, me)
    e.form(me, "TERAPAGOS_TERASTAL", e.called(me) .. " transformed into its Terastal Form!")
  end
  -- Cherrim, where the engine has nothing for it
  R.blooms = whether(function(e, me) return e.key(me) == "FLOWER_GIFT" and e.sees(me) == "sun" end, "CHERRIM_SUNSHINE",
    "%s transformed!", "%s transformed!")
  -- as it comes out, whatever its ability
  function R.comes(e, me) e.form(me, "XERNEAS_ACTIVE", e.called(me) .. " entered Active Mode!") end
  function R.leaves(e, me)
    e.slip(me)
    if e.key(me) == "ZERO_TO_HERO" and e.up(me) and e.slip(me, "PALAFIN_HERO") then e.battle(me).hero = true end
  end

  -- what an ability does before anybody else's
  R.EARLY = set("NEUTRALIZING_GAS TRACE")

  -- ------- the end of a turn
  local FIVE = { "attack", "defense", "spAtk", "spDef", "speed" }
  R.ENDS = {
    SPEED_BOOST = function(e, me) if not e.stay(me).fresh then e.raise(me, { speed = 1 }, true) end end,
    MOODY = function(e, me)
      local up, down = {}, {}
      for _, stat in ipairs(FIVE) do if e.stage(me, stat) < 6 then up[#up + 1] = stat end end
      local rise = up[1] and up[e.random(#up)]
      for _, stat in ipairs(FIVE) do if stat ~= rise and e.stage(me, stat) > -6 then down[#down + 1] = stat end end
      if rise then e.raise(me, { [rise] = 2 }, true) end
      if down[1] then e.raise(me, { [down[e.random(#down)]] = -1 }, true) end
    end,
    SHED_SKIN = function(e, me)
      if e.ill(me) and e.random(3) == 1 then e.cure(me) e.tell(e.called(me) .. "'s Shed Skin cured it!", me) end
    end,
    HYDRATION = function(e, me)
      if e.ill(me) and e.sees(me) == "rain" then e.cure(me) e.tell(e.called(me) .. "'s Hydration cured it!", me) end
    end,
    HEALER = function(e, me)
      local other = e.partner(me)
      if other and e.ill(other) and e.random(100) <= 30 then
        e.cure(other)
        e.tell(e.called(me) .. "'s Healer cured its partner!", me)
      end
    end,
    RAIN_DISH = function(e, me) if e.sees(me) == "rain" then e.heal(me, e.max(me) / 16) end end,
    ICE_BODY = function(e, me) if e.sees(me) == "hail" then e.heal(me, e.max(me) / 16) end end,
    DRY_SKIN = function(e, me)
      if e.sees(me) == "rain" then e.heal(me, e.max(me) / 8)
      elseif e.sees(me) == "sun" then e.hurt(me, e.max(me) / 8, e.called(me) .. " was hurt by its Dry Skin!") end
    end,
    SOLAR_POWER = function(e, me)
      if e.sees(me) == "sun" then e.hurt(me, e.max(me) / 8, e.called(me) .. " was hurt by its Solar Power!") end
    end,
    BAD_DREAMS = function(e, me)
      for _, foe in ipairs(e.foes(me)) do
        if e.asleep(foe) and e.key(foe) ~= "MAGIC_GUARD" then
          e.hurt(foe, e.max(foe) / 8, e.called(foe) .. " is tormented!")
        end
      end
    end,
    HARVEST = function(e, me) if e.sees(me) == "sun" or e.random(2) == 1 then e.regrow(me) end end,
    CUD_CHEW = function(e, me) e.chew(me) end,
    SCHOOLING = R.ENTRY.SCHOOLING, SHIELDS_DOWN = R.ENTRY.SHIELDS_DOWN, ICE_FACE = R.ENTRY.ICE_FACE, ZEN_MODE = R.zen,
    HUNGER_SWITCH = function(e, me)
      if not e.crystal(me) then e.form(me, not e.shape(me) and "MORPEKO_HANGRY" or nil, e.called(me) .. " transformed!") end
    end,
  }
  -- The forms a battle makes, by their ids and by the numbers of their species. rules: data/form_changes.lua's;
  -- numberOf(id) -> a species' number, or nil
  function R.shapes(rules, numberOf)
    local out = { byId = {}, byNumber = {} }
    for _, rule in ipairs(rules) do
      local change = rule.change or {}
      if rule.scope ~= "kept" and rule.scope and not change.held and rule.base ~= "ZYGARDE" then
        local n, base = numberOf(rule.form), numberOf(rule.base)
        if n and base then
          local row = { id = rule.form, n = n, base = base, lasts = rule.scope == "battle", whole = rule.hp }
          out.byId[row.id], out.byNumber[n] = row, row
        end
      end
    end
    return out
  end
  -- Iron Head is another move with the rusted sword or shield: a species' number -> { [move] = the other }
  function R.arms(rules, numberOf)
    local out = {}
    for _, rule in ipairs(rules) do
      local n = rule.swap and numberOf(rule.form)
      if n then
        out[n] = {}
        for _, pair in ipairs(rule.swap) do out[n][pair[1]] = pair[2] end
      end
    end
    return out
  end
  -- who gives which stat from inside a Dondozo that uses Order Up
  local TATSUGIRI = { [""] = "attack", _CURLY_MEGA = "attack", _DROOPY = "defense", _DROOPY_MEGA = "defense",
    _STRETCHY = "speed", _STRETCHY_MEGA = "speed" }
  function R.riders(numberOf)
    local out = {}
    for form, stat in pairs(TATSUGIRI) do
      local n = numberOf("TATSUGIRI" .. form)
      if n then out[n] = stat end
    end
    return out
  end
  -- the number `species` becomes for a form's id (nil: its own again), if it can
  function R.takes(shapes, species, id)
    local now = shapes and shapes.byNumber[species]
    if not id then return now and now.base or nil end
    local row = shapes and shapes.byId[id]
    if row and row.n ~= species and row.base == (now and now.base or species) then return row.n, row end
  end
  return R
end
