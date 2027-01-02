-- Abilities on Gen 1 / Gen 2, neither of which has any.
--
-- Each Pokemon has one of its species' abilities (data/gen12/battle.lua `abilities`, by dex
-- number and form): the first or, when there is one, the second, picked from its DVs, so it keeps
-- it for good and nothing new is saved (the hidden ability is not picked). A move can change it for
-- the battle (Skill Swap, Worry Seed, Gastro Acid: A:vol(b).ability).
--
-- What an ability does is data/gen12/abilities.lua's `b` (tools/ability_behaviour.py's
-- vocabulary), run here on the core hooks: stat and damage multipliers, crits, priority, status and
-- type immunities, healing and stat changes on a trigger, weather and terrain on entry, a contact
-- punished. CONDITION adds what the data leaves to the battle code (Swift Swim's rain, Guts'
-- status, Technician's 60 power ...); a few are written out in full (Sturdy, Wonder Guard, Battle
-- Armor, Multiscale, Shed Skin, Natural Cure).

return function(core, opts)
  local load = opts.load
  local ABILITIES = (load and load("data/gen12/abilities.lua")) or {}
  local facts = core.facts or {}
  -- what other abilities and moves may do to an ability (Mold Breaker, Role Play, Trace, Skill Swap ...)
  local AFLAGS = (load and load("data/ability_flags.lua")) or {}
  local function abilityFlag(kind, id) return id ~= nil and AFLAGS[kind] ~= nil and AFLAGS[kind][id] == true end
  core.abilityFlag = abilityFlag
  local function say(A, fmt, ...) A:say(A:text(fmt, ...)) end
  local STAT = { attack = "attack", defense = "defense", ["special-attack"] = "spAtk",
    ["special-defense"] = "spDef", speed = "speed", accuracy = "accuracy", evasion = "evasion" }
  local STATUS = { paralysis = "PAR", freeze = "FRZ", burn = "BRN", sleep = "SLP", poison = "PSN",
    confusion = "CONFUSION" }
  local AILMENT = { paralysis = "PARALYSIS", freeze = "FREEZE", burn = "BURN", sleep = "SLEEP", poison = "POISON",
    confusion = "CONFUSION" }

  -- ------------------------------------------------------------------ whose ability
  local function speciesList(A, b)
    -- a battle form on Red (the battler's record stays the Pokemon's own: a Mega, a Primal)
    local fid = type(b) == "table" and rawget(b, "__ndxFormId")
    if fid and facts.formAbilities and facts.formAbilities[fid] then return facts.formAbilities[fid] end
    local r = A:record(b)
    if r and r.form and facts.formAbilities then
      local list = facts.formAbilities[r.id]
      if list then return list end
    end
    local dex = A:dex(b)
    return dex and facts.abilities and facts.abilities[dex] or nil
  end
  -- Abilities that only act on a battle partner, or on nothing these battles have: the Pokemon
  -- has a working one in their place (the Gen 3 path's stand-in where that one works here)
  local SWAP = { BATTERY = "STATIC", POWERSPOT = "ROCKYPAYLOAD", FRIENDGUARD = "SHELLARMOR",
    HOSPITALITY = "SHEDSKIN", HEALER = "SHEDSKIN", PLUS = "LIGHTNINGROD", MINUS = "VOLTABSORB",
    COMMANDER = "STORMDRAIN", RECEIVER = "TRACE", POWEROFALCHEMY = "TRACE", COSTAR = "TRACE",
    TELEPATHY = "OBLIVIOUS", SYMBIOSIS = "PICKUP", CURIOUSMEDICINE = "NATURALCURE",
    PROPELLERTAIL = "SWIFTSWIM", STALWART = "INNERFOCUS" }
  core.ABILITY_SWAP = SWAP
  -- Has an Ability Patch been used on this Pokemon? Its hidden ability then stands in for the one
  -- its DVs pick (saved with it: mon.extra.national_dex_gen3.hiddenAbility).
  local function patched(mon)
    local bag = type(mon) == "table" and type(mon.extra) == "table" and mon.extra.national_dex_gen3
    return type(bag) == "table" and bag.hiddenAbility == true
  end
  core.patched = patched
  -- which of its species' two abilities it has, 0 or 1: its DVs' pick, unless an Ability Capsule
  -- switched it (mon.extra.national_dex_gen3.abilitySlot, src/training/gen12.lua)
  local function abilitySlot(mon, dvs)
    local bag = type(mon) == "table" and type(mon.extra) == "table" and mon.extra.national_dex_gen3
    local slot = type(bag) == "table" and tonumber(bag.abilitySlot)
    if slot == 0 or slot == 1 then return slot end
    return (tonumber(dvs and dvs.defense) or 0) % 2
  end
  core.abilitySlot = abilitySlot
  -- An ability no species has becomes ONE Pokemon's hidden ability, for good, by an item of its
  -- own (Ash's Cap: Battle Bond on a Greninja, in place of Protean):
  -- mon.extra.national_dex_gen3.specialAbility, the ability's PokeAPI slug. Switched on and
  -- off like any hidden ability (`hiddenAbility`); it counts while the Pokemon is that species
  -- or a form of it.
  local SPECIAL = { ["battle-bond"] = { id = "BATTLEBOND", base = "GRENINJA" } }
  core.SPECIAL = SPECIAL
  local function special(mon, species)
    local bag = type(mon) == "table" and type(mon.extra) == "table" and mon.extra.national_dex_gen3
    local spec = type(bag) == "table" and bag.specialAbility and SPECIAL[bag.specialAbility]
    if not spec then return nil end
    species = tostring(species or mon.species or "")
    if species ~= spec.base and species:sub(1, #spec.base + 1) ~= spec.base .. "_" then return nil end
    return spec.id
  end
  core.special = special
  -- the ability its species has (SWAP not applied), or nil (suppressed, or none known)
  local function bornAbility(A, b)
    if not b then return nil end
    local v = A:vol(b)
    if v.abilitySuppressed then return nil end
    if v.ability then return v.ability end
    -- (a Mega, a Primal, Ultra Necrozma, a Terastal form: its one ability, patched or not;
    -- core.fixedForms from src/gen12/gimmicks/mech.lua)
    local fixed = core.fixedForms
    local fid = fixed and (rawget(b, "__ndxFormId") or (A:record(b) or {}).id)
    if fid and fixed[fid] then
      local list = facts.formAbilities and facts.formAbilities[fid]
      local first = list and list[1]
      if first and first ~= false then return first end
    end
    -- (its hidden ability, switched on: the species', or the one an item made its own)
    if patched(A:mon(b)) then
      local sp = special(A:mon(b))
      if sp then return sp end
    end
    local list = speciesList(A, b)
    if not list then return nil end
    local hidden = list[3]
    if hidden and hidden ~= false and patched(A:mon(b)) then return hidden end
    local first, second = list[1], list[2]
    if second and second ~= false then
      if abilitySlot(A:mon(b), A:dvs(b)) == 1 then return second end
    end
    return first ~= false and first or nil
  end
  core.bornAbility = bornAbility
  -- the Pokemon's own ability id as it works here, or nil
  local function rawAbility(A, b)
    local id = bornAbility(A, b)
    return id and (SWAP[id] or id)
  end
  core.rawAbility = rawAbility
  -- the ability as the battle sees it: Neutralizing Gas on the field quiets every other one; the
  -- target of a Mold Breaker's move (A:field().moldBreaking, set for that move) has none
  local function abilityOf(A, b)
    local id = rawAbility(A, b)
    if not id then return nil end
    local f = A:field()
    if id ~= "NEUTRALIZINGGAS" and f.gasOn then
      for _, x in ipairs({ A:battlers() }) do
        if x and x ~= b and A:hp(x) > 0 and rawAbility(A, x) == "NEUTRALIZINGGAS" then return nil end
      end
    end
    local mb = f.moldBreaking
    if mb and mb.target == b and mb.user ~= b and abilityFlag("breakable", id) then return nil end
    return id
  end
  core.abilityOf = abilityOf
  -- asleep, or as good as (Comatose: Snore, Sleep Talk, Dream Eater, Hex, Nightmare, Bad Dreams)
  function core.asleep(A, b) return b ~= nil and (A:status(b) == "SLP" or abilityOf(A, b) == "COMATOSE") end
  -- outside battle (the summary): a party Pokemon's ability from its species record and DVs
  local function listFor(record)
    if not record then return nil end
    local list = record.form and facts.formAbilities and facts.formAbilities[record.id]
    if not list then
      local dex = record.baseDex or record.dex
      list = dex and facts.abilities and facts.abilities[dex]
    end
    return list
  end
  -- a species' hidden ability (what the Ability Patch gives), or nil
  function core.hiddenFor(record)
    local list = listFor(record)
    local hidden = list and list[3]
    return hidden and hidden ~= false and (SWAP[hidden] or hidden) or nil
  end
  -- its species' two abilities, as they work here; the second nil when it has one only
  function core.abilityPair(record)
    local list = listFor(record)
    if not list then return nil end
    local function id(x) return x and x ~= false and (SWAP[x] or x) or nil end
    return id(list[1]), id(list[2])
  end
  -- (`mon`: the Pokemon itself, for an Ability Patch used on it)
  function core.abilityForMon(record, dvs, mon)
    if patched(mon) then
      local sp = special(mon, record and record.id)
      if sp then return sp end
    end
    local list = listFor(record)
    if not list then return nil end
    if patched(mon) and list[3] and list[3] ~= false then return SWAP[list[3]] or list[3] end
    if list[2] and list[2] ~= false and abilitySlot(mon, dvs) == 1 then return SWAP[list[2]] or list[2] end
    return list[1] ~= false and (SWAP[list[1]] or list[1]) or nil
  end
  core:on("ability", function(A, b) return abilityOf(A, b) end)
  local function nameOf(id) local a = ABILITIES[id]; return a and a.name or (id and tostring(id)) or "" end
  core.abilityName = nameOf

  -- ------------------------------------------------------------------ conditions
  -- CONDITION[id](A, holder, move, info, other): whether the ability's effects count now. `move` and
  -- `other` (the Pokemon on the other end) only while a move is being worked out, `info` (its
  -- typeMult: 10 neutral) only for its damage
  local function weather(A) return A:weather() end
  local function statused(A, b) return A:status(b) ~= nil end
  local function flag(kind, m) return m ~= nil and core.moveFlag ~= nil and core.moveFlag(kind, m) and true or false end
  core.hasFlag = flag
  local function ofKind(kind) return function(_, _, m) return flag(kind, m) end end
  local function never() return false end
  local function fullHp(A, b) return A:hp(b) >= A:maxHp(b) end
  local function effective(_, _, _, info) return info ~= nil and (info.typeMult or 10) > 10 end
  local function letters(id) return (tostring(id or ""):gsub("[^%w]", ""):upper()) end
  local CONDITION = {
    -- the kinds of move they boost
    IRONFIST = ofKind("punch"), STRONGJAW = ofKind("bite"), SHARPNESS = ofKind("slicing"),
    MEGALAUNCHER = ofKind("pulse"), TOUGHCLAWS = ofKind("contact"), RECKLESS = ofKind("recoil"),
    TRIAGE = ofKind("heal"),
    -- a move with an added effect, which it then loses (core "noSecondary"); Electro Shot is boosted and
    -- keeps its own
    SHEERFORCE = function(_, _, m) return flag("secondary", m) or (m ~= nil and letters(m.id) == "ELECTROSHOT") end,
    -- the last to move this turn; the target came in this turn
    ANALYTIC = function(A, b, m, _, other)
      local id = m and letters(m.id)
      return other ~= nil and id ~= "FUTURESIGHT" and id ~= "DOOMDESIRE" and core.track ~= nil
        and not core.track.movesLater(A, other)
    end,
    STAKEOUT = function(A, _, _, _, other) return other ~= nil and core.track ~= nil and core.track.cameInNow(A, other) end,
    -- by how the type matches up
    TINTEDLENS = function(_, _, _, info) return info ~= nil and (info.typeMult or 10) < 10 end,
    NEUROFORCE = effective, FILTER = effective, SOLIDROCK = effective, PRISMARMOR = effective,
    DEFEATIST = function(A, b) return A:hp(b) * 2 <= A:maxHp(b) end,
    FURCOAT = function(A, _, m) return m ~= nil and A:category(m) == "physical" end,
    ICESCALES = function(A, _, m) return m ~= nil and A:category(m) == "special" end,
    MERCILESS = function(A, _, _, _, other)
      local s = other and A:status(other)
      return s == "PSN" or s == "TOX"
    end,
    -- what they give a partner, never the holder
    BATTERY = never, POWERSPOT = never, FRIENDGUARD = never,
    SWIFTSWIM = function(A) return weather(A) == "rain" end,
    CHLOROPHYLL = function(A) return weather(A) == "sun" end,
    SANDRUSH = function(A) return weather(A) == "sand" end,
    SLUSHRUSH = function(A) local w = weather(A); return w == "hail" or w == "snow" end,
    SOLARPOWER = function(A) return weather(A) == "sun" end,
    SANDVEIL = function(A) return weather(A) == "sand" end,
    SNOWCLOAK = function(A) local w = weather(A); return w == "hail" or w == "snow" end,
    GUTS = statused, MARVELSCALE = statused, QUICKFEET = statused,
    TOXICBOOST = function(A, b) local s = A:status(b); return s == "PSN" or s == "TOX" end,
    FLAREBOOST = function(A, b) return A:status(b) == "BRN" end,
    TECHNICIAN = function(A, b, m) return m and (m.power or 0) > 0 and (m.power or 0) <= 60 end,
    PRANKSTER = function(A, b, m) return m and (m.power or 0) == 0 end,
    GALEWINGS = function(A, b, m) return m and A:moveType(m) == "FLYING" and fullHp(A, b) end,
    MULTISCALE = fullHp, SHADOWSHIELD = fullHp,
    FLOWERGIFT = function(A) return weather(A) == "sun" end,
    SANDFORCE = function(A) return weather(A) == "sand" end,
    HUSTLE = function(A, b, m) return m and A:category(m) == "physical" end,
    LEAFGUARD = function(A) return weather(A) == "sun" end,
    SURGESURFER = function(A) return core.terrain ~= nil and core.terrain(A) == "ELECTRIC" end,
    GRASSPELT = function(A) return core.terrain ~= nil and core.terrain(A) == "GRASSY" end,
    -- Shields Down: no status only in its Meteor Form
    SHIELDSDOWN = function(A, b) return A:hp(b) * 2 > A:maxHp(b) end,
    -- Slow Start: its first five turns out (counted from the first time anything asks)
    SLOWSTART = function(A, b)
      local v = A:vol(b)
      v.slowStartUntil = v.slowStartUntil or (A:turn() + 5)
      return A:turn() < v.slowStartUntil
    end,
    -- Poison Heal: its heal only while poisoned (the poison's own damage is held off in the
    -- adapters' end-of-turn wraps)
    POISONHEAL = function(A, b) local s = A:status(b); return s == "PSN" or s == "TOX" end,
    TANGLEDFEET = function(A, b)
      if b.confusedTurns then return true end
      local ok, v = pcall(function() return A.battle:volatile(b) end)
      return ok and type(v) == "table" and v.confuseCount ~= nil or false
    end,
  }
  -- what the data's kinds can't say when happens: the generic runner skips these kinds for these
  -- abilities, and the code below does them (Flash Fire only after a Fire move it absorbed, the
  -- charge only after a hit, Anger Point only on a critical hit, Weak Armor only physical hits)
  local BY_HAND = {
    FLASHFIRE = { damage_dealt_multiplier = true },
    ELECTROMORPHOSIS = { damage_dealt_multiplier = true },
    WINDPOWER = { damage_dealt_multiplier = true },
    -- their boost only while their own terrain / sun lasts (by hand in damageMult)
    HADRONENGINE = { stat_multiplier = true },
    ORICHALCUMPULSE = { stat_multiplier = true },
    -- immune to the wind moves, which raise its Attack (src/gen12/mech/today.lua)
    WINDRIDER = { stat_change = true },
    -- every Pokemon's Dark / Fairy moves, not the holder's alone (by hand in damageMult)
    DARKAURA = { damage_dealt_multiplier = true },
    FAIRYAURA = { damage_dealt_multiplier = true },
  }
  -- the data's own "when" phrases
  -- (`other`: the Pokemon on the other end of the hit, for Rivalry)
  local function whenHolds(A, b, m, when, ability, other)
    if when == nil then return true end
    when = tostring(when):lower()
    if when:find("1/3") then return A:hp(b) * 3 <= A:maxHp(b) end
    if when:find("gender") then
      local g1 = other and core:ask("gender", A, b)
      local g2 = other and core:ask("gender", A, other)
      if not (g1 and g2) then return false end
      if when:find("opposite") then return g1 ~= g2 end
      return g1 == g2
    end
    if when == "contact" then
      if not m then return false end
      if core.moveFlag then return core.moveFlag("contact", m) and true or false end
      return A:category(m) == "physical"
    end
    if when:find("stab") then
      return m and A:hasType(b, A:moveType(m)) or false
    end
    for _, w in ipairs({ "rain", "sun", "sand", "hail", "snow" }) do
      if when:find(w) then
        local now = weather(A)
        return now == w or (w == "hail" and now == "snow") or (w == "snow" and now == "hail")
      end
    end
    if when:find("full hp") then return A:hp(b) >= A:maxHp(b) end
    if when:find("status") then return statused(A, b) end
    return true
  end
  local function behaviourOf(id)
    local a = ABILITIES[id]
    return a and a.b
  end
  local function holds(A, b, m, id, info, other)
    local c = CONDITION[id]
    return c == nil or c(A, b, m, info, other) and true or false
  end

  -- each effect of a battler's ability of `kind`: fn(effect, behaviour, id)
  local function each(A, b, kind, fn, m, info, other)
    local id = abilityOf(A, b)
    local beh = id and behaviourOf(id)
    if not beh or not holds(A, b, m, id, info, other) then return end
    if BY_HAND[id] and BY_HAND[id][kind] then return end
    for _, e in ipairs(beh.effects or {}) do
      if e.kind == kind then fn(e, beh, id) end
    end
  end

  -- ------------------------------------------------------------------ passive: damage, speed, crits
  local function onField(A, id)
    for _, x in ipairs({ A:battlers() }) do
      if x and A:hp(x) > 0 and abilityOf(A, x) == id then return true end
    end
    return false
  end
  core:on("damageMult", function(k, A, u, t, m, info)
    local mt, cat = A:moveType(m), A:category(m)
    each(A, u, "damage_dealt_multiplier", function(e, beh, id)
      if (not e.moveType or e.moveType == mt) and whenHolds(A, u, m, e.when, id, t) then
        -- Adaptability's 2x STAB replaces the game's own 1.5x
        k = k * (id == "ADAPTABILITY" and 4 / 3 or e.factor)
      end
    end, m, info, t)
    each(A, u, "stat_multiplier", function(e)
      if (e.stat == "attack" and cat == "physical") or (e.stat == "special-attack" and cat == "special") then
        k = k * e.factor
      end
    end, m, info, t)
    each(A, t, "damage_taken_multiplier", function(e, beh, id)
      if (not e.moveType or e.moveType == mt) and whenHolds(A, t, m, e.when, id, u) then k = k * e.factor end
    end, m, info, u)
    -- Dark Aura, Fairy Aura: whoever has it, every move of its type
    if (mt == "DARK" and onField(A, "DARKAURA")) or (mt == "FAIRY" and onField(A, "FAIRYAURA")) then k = k * 4 / 3 end
    -- Flash Fire, once it has taken in a Fire move
    if mt == "FIRE" and A:vol(u).flashFire then k = k * 1.5 end
    -- Hadron Engine on Electric Terrain (special), Orichalcum Pulse in the sun (physical)
    local ua = abilityOf(A, u)
    if ua == "HADRONENGINE" and cat == "special" and core.terrain and core.terrain(A) == "ELECTRIC" then
      k = k * 4 / 3
    elseif ua == "ORICHALCUMPULSE" and cat == "physical" and weather(A) == "sun" then
      k = k * 4 / 3
    elseif ua == "FLOWERGIFT" and cat == "physical" and weather(A) == "sun" then
      k = k * 1.5
    end
    each(A, t, "stat_multiplier", function(e)
      if (e.stat == "defense" and cat == "physical") or (e.stat == "special-defense" and cat == "special") then
        k = k / e.factor
      end
    end, m, info, u)
    local ta = abilityOf(A, t)
    if ta == "FLOWERGIFT" and cat == "special" and weather(A) == "sun" then k = k / 1.5 end
    if ta == "DRYSKIN" and mt == "FIRE" then k = k * 1.25 end
    -- Tera Shell: at full HP every hit lands as "not very effective" (the type multiplier, x10 here,
    -- becomes 5)
    -- (Tera Shift: once its Terastal Form is on; where the form cannot be shown, the flag alone)
    if (ta == "TERASHELL" or (ta == "TERASHIFT" and A:vol(t).teraShell)) and A:hp(t) >= A:maxHp(t) then
      local eff = A:effectiveness(mt, t) or 10
      if eff > 5 then k = k * 5 / eff end
    end
    return k
  end)
  core:on("speed", function(s, A, b)
    each(A, b, "stat_multiplier", function(e) if e.stat == "speed" then s = s * e.factor end end)
    return s
  end)
  core:on("priority", function(p, A, b, m)
    each(A, b, "priority_change", function(e) p = p + (e.amount or 0) end, m)
    return p
  end)
  core:on("forceCrit", function(A, b)
    local hit = false
    each(A, b, "crit_change", function(e) if e.always then hit = true end end, nil, nil, A:foe(b))
    if hit then return true end
    -- a raised critical-hit ratio (core "critStage") by the games' own odds, which know no stages: one in
    -- eight more, one in four from two stages on. Modern Rules counts the stages itself (core.critByStage)
    if core.critByStage then return nil end
    local n = core:fold("critStage", 0, A, b)
    if n > 0 and A:rng(n >= 2 and 4 or 8) == 0 then return true end
  end)
  core:on("critStage", function(n, A, b)
    each(A, b, "crit_change", function(e) n = n + (e.amount or 0) end)
    return n
  end)
  -- Guts: a burn doesn't cut its Attack
  core:on("noBurnCut", function(A, b) if abilityOf(A, b) == "GUTS" then return true end end)
  core:on("noCrit", function(A, attacker, target)
    local id = target and abilityOf(A, target)
    if id == "BATTLEARMOR" or id == "SHELLARMOR" then return true end
  end)
  -- the added effect of `m` (a status, a flinch, a stat change with a chance) that does not happen:
  -- the user trades it for power (Sheer Force), or the one it would fall on (`t`; nil: the user
  -- itself) is spared (core "sparedAdded": Shield Dust, Covert Cloak)
  function core.noAdded(A, u, t, m)
    if not flag("secondary", m) then return false end
    if u and abilityOf(A, u) == "SHEERFORCE" then return true end
    return t ~= nil and t ~= u and core:ask("sparedAdded", A, t) and true or false
  end
  core:on("sparedAdded", function(A, b) if abilityOf(A, b) == "SHIELDDUST" then return true end end)
  -- the chance of an added effect: none with Sheer Force, doubled by Serene Grace
  core:on("chanceScale", function(p, A, u, m)
    if not flag("secondary", m) then return p end
    local id = abilityOf(A, u)
    if id == "SHEERFORCE" then return 0 end
    if id == "SERENEGRACE" then return math.min(100, p * 2) end
    return p
  end)
  -- an accuracy multiplier on the user (Compound Eyes 1.3, Victory Star 1.1, Hustle's 0.8 on
  -- physical moves), read by the adapters' battle.accuracy wrap
  core:on("accuracyScale", function(k, A, u, t, m)
    if not (m and (m.power or 0) >= 0) then return k end
    each(A, u, "accuracy_multiplier", function(e) k = k * (e.factor or 1) end, m)
    -- the target's evasion (Sand Veil and Snow Cloak 1.25, Tangled Feet 2)
    if t and t ~= u then
      each(A, t, "stat_multiplier", function(e) if e.stat == "evasion" then k = k / e.factor end end, m, nil, u)
    end
    return k
  end)

  -- ------------------------------------------------------------------ immunities
  core:on("blockStatus", function(A, b, s)
    local id = abilityOf(A, b)
    local beh = id and behaviourOf(id)
    if not beh or not holds(A, b, nil, id) then return nil end
    for _, e in ipairs(beh.effects or {}) do
      if e.kind == "status_immunity" then
        local want = e.status
        if want == "any" or (want == "major" and s ~= "CONFUSION") or STATUS[want] == s
            or (want == "poison" and s == "TOX") then
          return A:text("%s's %s prevents it!", A:name(b), nameOf(id))
        end
      end
    end
  end)
  -- a type it is immune to; the absorbing ones heal or rise instead
  local function absorbs(A, u, t, m)
    local id = abilityOf(A, t)
    local beh = id and behaviourOf(id)
    if not beh or u == t then return nil end
    -- (Levitate: not while something holds it to the ground)
    if (id == "LEVITATE" or id == "EELEVATE")
        and (m.id == "THOUSAND_ARROWS" or (core.grounded and core.grounded(A, t))) then
      return nil
    end
    local mt = A:moveType(m)
    local immune = false
    for _, e in ipairs(beh.effects or {}) do
      if e.kind == "type_immunity" and e.moveType == mt then immune = true end
    end
    if not immune then return nil end
    -- Flash Fire: its own Fire moves are stronger from now on
    if id == "FLASHFIRE" and not A:vol(t).flashFire then
      A:vol(t).flashFire = true
      say(A, "%s's %s raised the power of its Fire-type moves!", A:name(t), nameOf(id))
    end
    -- what it does with the hit (Water Absorb heals, Motor Drive and Lightning Rod raise a stat)
    for _, e in ipairs(beh.effects or {}) do
      if e.kind == "heal" and A:hp(t) < A:maxHp(t) then
        A:heal(t, math.max(1, math.floor(A:maxHp(t) * (e.fraction or 0.25))))
        say(A, "%s's %s restored its HP!", A:name(t), nameOf(id))
      elseif e.kind == "stat_change" and STAT[e.stat] then
        A:stages(t, { [STAT[e.stat]] = e.stages or 1 })
      end
    end
    return true
  end
  core:on("immune", absorbs)
  -- a status move of the type it takes in (Thunder Wave on Volt Absorb, Leech Seed on Sap Sipper): as a hit of
  -- that type; Levitate lets them by
  function core.absorbsStatus(A, u, t, m)
    local id = abilityOf(A, t)
    if not id or id == "LEVITATE" or id == "EELEVATE" then return nil end
    return absorbs(A, u, t, m)
  end
  -- Wonder Guard: only a super-effective hit lands
  core:on("immune", function(A, u, t, m)
    if abilityOf(A, t) == "WONDERGUARD" and (m.power or 0) > 0 and u ~= t then
      local eff = A:effectiveness(A:moveType(m), t) or 10
      if eff <= 10 then return true end
    end
  end)
  core:on("ungrounded", function(A, b)
    local id = abilityOf(A, b)
    if id == "LEVITATE" or id == "EELEVATE" then return true end
  end)
  -- Sturdy: a full-HP Pokemon survives with 1 HP
  core:on("damageCap", function(A, u, t, m, dmg)
    if abilityOf(A, t) == "STURDY" and A:hp(t) >= A:maxHp(t) and dmg >= A:hp(t) and A:hp(t) > 1 then
      say(A, "%s endured the hit!", A:name(t))
      return A:hp(t) - 1
    end
  end)

  -- ------------------------------------------------------------------ triggers
  -- once a battle for each Pokemon (Gen 9)
  local ONCE = { INTREPIDSWORD = true, DAUNTLESSSHIELD = true, SUPERSWEETSYRUP = true }
  local function spentOnce(A, b, id)
    if not ONCE[id] then return false end
    local f = A:field()
    f.onceEach = f.onceEach or setmetatable({}, { __mode = "k" })
    local mine = f.onceEach[A:mon(b)]
    if not mine then mine = {}; f.onceEach[A:mon(b)] = mine end
    if mine[id] then return true end
    mine[id] = true
    return false
  end
  -- abilities that shrug off Intimidate (Gen 8 on), and Guard Dog, which turns it around
  local INTIMIDATE_PROOF = { OWNTEMPO = true, OBLIVIOUS = true, INNERFOCUS = true, SCRAPPY = true }
  local function apply(A, b, beh, id, foe)
    for _, e in ipairs(beh.effects or {}) do
      local who = (beh.scope == "foes") and foe or b
      if e.kind == "stat_change" and STAT[e.stat] and who and A:hp(who) > 0 then
        say(A, "%s's %s!", A:name(b), nameOf(id))
        local delta = e.stages or 1
        local wid = who ~= b and abilityOf(A, who) or nil
        if wid == "CONTRARY" then delta = -delta elseif wid == "SIMPLE" then delta = delta * 2 end
        if id == "INTIMIDATE" and wid and INTIMIDATE_PROOF[wid] then
          say(A, "%s's %s prevents it from being intimidated!", A:name(who), nameOf(wid))
        elseif id == "INTIMIDATE" and wid == "GUARDDOG" then
          A:stages(who, { attack = 1 })
        elseif id == "INTIMIDATE" and who ~= b and A:hasSub(who) then
          say(A, "It doesn't affect %s...", A:name(who))
        else
          local before = A:stage(who, STAT[e.stat])
          A:stages(who, { [STAT[e.stat]] = delta }, who ~= b and { from = b } or nil)
          -- what the one whose stat fell does about it (Clear Body, Defiant, Contrary ...)
          local fell = A:stage(who, STAT[e.stat]) - before
          if who ~= b and fell < 0 and core.reactToDrops then core.reactToDrops(A, who, { [STAT[e.stat]] = fell }, b) end
          if id == "INTIMIDATE" and who ~= b then core:fire("intimidated", A, who, b) end
          -- Rattled: Intimidate raises its Speed (Gen 8 on)
          if id == "INTIMIDATE" and who ~= b and wid == "RATTLED" and A:hp(who) > 0 then
            say(A, "%s's %s!", A:name(who), nameOf(wid))
            A:stages(who, { speed = 1 })
          end
        end
      elseif e.kind == "set_weather" then
        local w = ({ rain = "rain", sun = "sun", sandstorm = "sand", hail = (id == "SNOWWARNING") and "snow" or "hail" })[e.weather]
        -- (the strong weathers are abilities_more.lua's; none replaces another while one holds)
        local strong = core.STRONG and core.STRONG[id]
        if w and not strong and A:weather() ~= w and not (core.strongWeather and core.strongWeather(A)) then
          say(A, "%s's %s!", A:name(b), nameOf(id))
          local text = ({ rain = "It started to rain!", sun = "The sunlight turned harsh!",
            sand = "A sandstorm kicked up!", hail = "It started to hail!", snow = "It started to snow!" })[w]
          A:setWeather(w, core:fold("weatherTurns", 5, A, b, w), A:text(text))
        end
      elseif e.kind == "set_terrain" then
        local kind = tostring(e.terrain or ""):upper()
        local f = A:field()
        if kind ~= "" and not (f.terrain and f.terrain.kind == kind) then
          say(A, "%s's %s!", A:name(b), nameOf(id))
          f.terrain = { kind = kind, turns = core:fold("terrainTurns", 5, A, b) }
        end
      elseif e.kind == "heal" and A:hp(b) > 0 and A:hp(b) < A:maxHp(b) and whenHolds(A, b, nil, e.when, id) then
        A:heal(b, math.max(1, math.floor(A:maxHp(b) * (e.fraction or 0.0625))),
          { text = A:text("%s's %s restored its HP!", A:name(b), nameOf(id)) })
      elseif e.kind == "damage_self" and A:hp(b) > 0 and whenHolds(A, b, nil, e.when, id) then
        A:damage(b, math.max(1, math.floor(A:maxHp(b) * (e.fraction or 0.125))))
      end
    end
  end
  local function entered(A, b)
    if not b or A:hp(b) <= 0 then return end
    local v = A:vol(b)
    if v.abilityEntered then return end
    v.abilityEntered = true
    local id = abilityOf(A, b)
    local beh = id and behaviourOf(id)
    if beh and beh.trigger == "switch_in" and holds(A, b, nil, id) and not spentOnce(A, b, id) then
      apply(A, b, beh, id, A:foe(b))
    end
  end
  -- (entryHeld: it waits for the Pokemon it will face, src/gen12/mech/arrival.lua)
  core:on("switchedIn", function(A, ev)
    if ev.battler and not A:vol(ev.battler).entryHeld then entered(A, ev.battler) end
  end)
  local function bothEnter(A) for _, b in ipairs(core:entryOrder(A)) do entered(A, b) end end
  core:on("battleStarted", bothEnter)
  -- the first turn of a battle that began without the event (and any battler not yet seen)
  core:on("turnStarted", bothEnter)
  core:on("endTurn", function(A)
    for _, b in ipairs({ A:battlers() }) do
      if b and A:hp(b) > 0 then
        local id = abilityOf(A, b)
        local beh = id and behaviourOf(id)
        -- (Speed Boost: not in the turn it came in)
        if beh and beh.trigger == "turn_end" and holds(A, b, nil, id)
            and not (id == "SPEEDBOOST" and core.track and core.track.cameInNow(A, b)) then apply(A, b, beh, id, A:foe(b)) end
        -- the weather's turn (Dry Skin, Solar Power): their "each turn in ..." heal or damage
        if beh and beh.trigger == "on_weather" then
          local list = {}
          for _, e in ipairs(beh.effects or {}) do
            if (e.kind == "heal" or e.kind == "damage_self") and tostring(e.when or ""):find("each turn") then
              list[#list + 1] = e
            end
          end
          if #list > 0 then apply(A, b, { effects = list, scope = "self" }, id, A:foe(b)) end
        end
        -- Hydration: rain cures its status
        if id == "HYDRATION" and A:status(b) and weather(A) == "rain" then
          A:cure(b)
          say(A, "%s's %s cured its status!", A:name(b), nameOf(id))
        end
        -- Slow Start: the last of its five turns
        local v = A:vol(b)
        if id == "SLOWSTART" and v.slowStartUntil and A:turn() + 1 == v.slowStartUntil then
          say(A, "%s got its act together!", A:name(b))
        end
        -- Shed Skin: a third of the time, its status is cured
        if id == "SHEDSKIN" and A:status(b) and A:rng(3) == 0 then
          A:cure(b)
          say(A, "%s's %s cured its status!", A:name(b), nameOf(id))
        end
      end
    end
  end)
  -- hit: what the hit Pokemon's ability does back
  -- does a hit by `m` meet an on-hit effect's "when" ("hit by a damaging move", "hit by a wind
  -- move", "hit by a Fire-type move"; none: any hit)
  local function hitMatches(A, m, when)
    when = tostring(when or ""):lower()
    if when == "" or when:find("damaging") then return true end
    if when:find("wind") then return core.moveFlag ~= nil and core.moveFlag("wind", m) and true or false end
    -- "a Fire-type move", "a Bug-, Ghost- or Dark-type move": any type named
    local mt = A:moveType(m):lower()
    local named = false
    for ty in when:gmatch("(%a+)%-") do
      named = true
      if ty == mt then return true end
    end
    return not named
  end
  local function wind(m) return core.moveFlag ~= nil and core.moveFlag("wind", m) and true or false end
  core:on("damageDealt", function(A, ev)
    local u, t, m = ev.user, ev.target, ev.move
    if not (u and t and m) or u == t or A:hp(u) <= 0 then return end
    -- the attacker's own: Stench (a tenth of its hits flinch), Poison Touch (a contact move
    -- poisons three times in ten)
    local uid = abilityOf(A, u)
    if uid == "STENCH" and A:hp(t) > 0 and A:rng(10) == 0 then A:flinch(t)
    elseif uid == "POISONTOUCH" and A:hp(t) > 0 and not A:status(t) and whenHolds(A, u, m, "contact")
        and not core:ask("noContact", A, u) and A:rng(10) < 3 then
      A:ailment(t, "POISON", { from = u, secondary = true })
    end
    local id = abilityOf(A, t)
    -- a Substitute took it: nothing of the Pokemon behind it was touched
    local s = A:field().abSnap
    if s and s[t] and A:hp(t) >= s[t].hp then return end
    -- charged by the hit: Electromorphosis (any hit), Wind Power (a wind move); the next Electric
    -- move is doubled, as after Charge
    if A:hp(t) > 0 and (id == "ELECTROMORPHOSIS" or (id == "WINDPOWER" and wind(m))) then
      A:vol(t).charged = true
      say(A, "Being hit by %s charged %s with power!", m.name or m.id or "the move", A:name(t))
    end
    local beh = id and behaviourOf(id)
    if not beh then return end
    if beh.trigger == "on_contact_taken" then
      if not whenHolds(A, t, m, "contact") or core:ask("noContact", A, u) then return end
      if id == "EFFECTSPORE" and core:ask("powderProof", A, u) then return end
      if beh.chance and A:rng(100) >= beh.chance then return end
      -- Aftermath: only as it goes down, and nothing blows up under Damp
      if id == "AFTERMATH" and (A:hp(t) > 0 or onField(A, "DAMP")) then return end
      local effects = beh.effects or {}
      local list = {}
      for _, e in ipairs(effects) do list[#list + 1] = e end
      -- Effect Spore: one of its statuses
      local e = (#list > 1 and list[1].kind == "inflict_status") and list[A:rng(#list) + 1] or nil
      for _, x in ipairs(e and { e } or list) do
        if x.kind == "inflict_status" and AILMENT[x.status] then
          A:ailment(u, AILMENT[x.status], { from = t, secondary = true })
        elseif x.kind == "inflict_status" and x.status == "infatuation" then
          if core.infatuate then core.infatuate(A, u, t) end
        elseif x.kind == "damage" and not core:ask("noIndirect", A, u) then
          A:damage(u, math.max(1, math.floor(A:maxHp(u) * (x.fraction or 0.125))),
            { text = A:text("%s was hurt by %s's %s!", A:name(u), A:name(t), nameOf(id)) })
        elseif x.kind == "stat_change" and STAT[x.stat] then
          A:stages(u, { [STAT[x.stat]] = x.stages or -1 }, { from = t })
        end
      end
    elseif A:hp(t) > 0 then
      -- an on-hit ability, or a passive one whose effect says "hit by ..." (Thermal Exchange)
      if id == "ANGERPOINT" and not ev.crit then return end
      if id == "WEAKARMOR" and A:category(m) ~= "physical" then return end
      for _, x in ipairs(beh.effects or {}) do
        local when = tostring(x.when or "")
        local byHit = beh.trigger == "on_hit_by" or when:lower():find("^hit by") ~= nil
        if byHit and hitMatches(A, m, when) then
          if x.kind == "stat_change" and STAT[x.stat] and not (BY_HAND[id] and BY_HAND[id].stat_change) then
            -- "foes": the attacker (Cotton Down), else the holder
            local who = beh.scope == "foes" and u or t
            if A:hp(who) > 0 then
              if id == "ANGERPOINT" then say(A, "%s maxed its Attack!", A:name(t)) end
              A:stages(who, { [STAT[x.stat]] = x.stages or 1 }, who ~= t and { from = t } or nil)
            end
          elseif x.kind == "set_terrain" or x.kind == "set_weather" then
            apply(A, t, { effects = { x }, scope = beh.scope }, id, u)          -- Seed Sower
          end
        end
      end
    end
  end)
  -- as it leaves: Natural Cure cures its status, Regenerator (an on_switch_out heal) gives back
  -- a third of its HP
  core:on("switchedIn", function(A, ev)
    local prev = ev.previous
    local id = prev and abilityOf(A, prev)
    if not id then return end
    local mon = A:mon(prev)
    if not mon then return end
    if id == "NATURALCURE" then mon.status = nil end
    local beh = behaviourOf(id)
    if beh and beh.trigger == "on_switch_out" and (mon.hp or 0) > 0 then
      for _, e in ipairs(beh.effects or {}) do
        if e.kind == "heal" and e.fraction then
          local max = A:maxHp(prev)
          mon.hp = math.min(max, (mon.hp or 0) + math.floor(max * e.fraction))
        end
      end
    end
  end)

  -- ------------------------------------------------------------------ the moves that change abilities
  local function setAbility(A, b, id)
    if core:ask("abilityLocked", A, b) then return false end
    local v = A:vol(b)
    v.ability, v.abilitySuppressed, v.abilityEntered = id, nil, nil
    return true
  end
  -- an ability nothing takes away: its own (Multitype, Zen Mode ...), or one an Ability Shield guards
  local function fixedAbility(A, b)
    return abilityFlag("cantsuppress", rawAbility(A, b)) or core:ask("abilityLocked", A, b) and true or false
  end
  core.fixedAbility = fixedAbility
  core.setAbility = setAbility
  core.abilityEntered = function(A, b) entered(A, b) end
  -- its ability again, as if it had just come in (a Mega Evolution or Primal Reversion changed
  -- it: Mega Charizard Y's Drought, Primal Kyogre's Primordial Sea)
  core.reenter = function(A, b)
    if not b or A:hp(b) <= 0 then return end
    A:vol(b).abilityEntered = nil
    if A:vol(b).entryHeld then return end             -- (it still has to act at all)
    entered(A, b)
    if core.moreEntered then core.moreEntered(A, b) end
  end
  local function status(t) t.kind = "status"; return t end
  local function copyAbility(A, u, t)
    local id = rawAbility(A, t)
    if not id or abilityFlag("failroleplay", id) or id == rawAbility(A, u) or fixedAbility(A, u) then return false end
    setAbility(A, u, id)
    say(A, "%s copied %s's %s!", A:name(u), A:name(t), nameOf(id))
    return true
  end
  core:effect("ROLE_PLAY", status({ aimed = true, run = copyAbility }))
  core:rule("DOODLE", status({ aimed = true, run = copyAbility }))
  core:effect("SKILL_SWAP", status({ aimed = true, run = function(A, u, t)
    local a, b = rawAbility(A, u), rawAbility(A, t)
    if not a and not b or abilityFlag("failskillswap", a) or abilityFlag("failskillswap", b)
        or fixedAbility(A, u) or fixedAbility(A, t) then
      return false
    end
    setAbility(A, u, b)
    setAbility(A, t, a)
    say(A, "%s swapped Abilities with its target!", A:name(u))
    return true
  end }))
  core:rule("ENTRAINMENT", status({ aimed = true, run = function(A, u, t)
    local id, tid = rawAbility(A, u), rawAbility(A, t)
    if not id or id == tid or tid == "TRUANT" or abilityFlag("noentrain", id) or fixedAbility(A, t) then return false end
    setAbility(A, t, id)
    say(A, "%s acquired %s!", A:name(t), nameOf(id))
    return true
  end }))
  local function giveTo(id)
    return status({ aimed = true, run = function(A, u, t)
      local tid = rawAbility(A, t)
      if tid == id or tid == "TRUANT" or fixedAbility(A, t) then return false end
      setAbility(A, t, id)
      say(A, "%s acquired %s!", A:name(t), nameOf(id))
      return true
    end })
  end
  core:rule("SIMPLE_BEAM", giveTo("SIMPLE"))
  core:rule("WORRY_SEED", giveTo("INSOMNIA"))
  core:rule("GASTRO_ACID", status({ aimed = true, run = function(A, u, t)
    local v = A:vol(t)
    if v.abilitySuppressed or fixedAbility(A, t) then return false end
    v.abilitySuppressed = true
    say(A, "%s's Ability was suppressed!", A:name(t))
    return true
  end }))
  core:rule("CORE_ENFORCER", { kind = "hit", secondary = function(A, u, t)
    if core.track.movedThisTurn(A, t) and not A:vol(t).abilitySuppressed and not fixedAbility(A, t) then
      A:vol(t).abilitySuppressed = true
      say(A, "%s's Ability was suppressed!", A:name(t))
    end
  end })
end
