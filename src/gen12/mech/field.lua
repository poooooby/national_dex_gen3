-- The field on Gen 1 / Gen 2: weather, Protect and its kin, entry hazards, side conditions,
-- terrains and rooms. Today's rules; state on the battle's own tables (A:field(), A:side(),
-- A:vol()), never the party Pokemon.
--   weather    Red has none, so rain / sun / sand / hail / snow are all ours there; Gold runs its own
--              rain / sun / sandstorm (A:setWeather hands them over) and gets hail / snow from here
--   Protect    Red has none: a protected battler's foe's move is stopped right after "X used Y!"
--              (core "blocks"); Gold's own protect flag carries ours
--   hazards    on the side they were laid on, met at a switch-in (core "switchedIn")
--   terrains, Trick Room, Gravity, Magic Room, Wonder Room, Tailwind, Aurora Veil, Safeguard,
--   Lucky Chant: counted down at the end of the turn (core "endTurn")

return function(core)
  local function status(t) t.kind = "status"; return t end
  local function hit(t) t.kind = "hit"; return t end
  local function say(A, fmt, ...) A:say(A:text(fmt, ...)) end
  local function sideOf(A, b) return A:side(b) end

  -- on the ground (the terrains, Spikes, Toxic Spikes, Sticky Web)
  local function grounded(A, b)
    local v = A:vol(b)
    if A:field().gravity or v.smackedDown or v.ingrain or core:ask("heldDown", A, b) then return true end
    -- (Roost: no Flying type for the rest of the turn)
    if A:hasType(b, "FLYING") and v.roost ~= A:turn() then return false end
    return core:ask("ungrounded", A, b) == nil
  end
  core.grounded = grounded

  -- ------------------------------------------------------------------ weather
  local WEATHER = {
    rain = { start = "It started to rain!", go = "Rain continues to fall.", stop = "The rain stopped." },
    sun = { start = "The sunlight turned harsh!", go = "The sunlight is strong.", stop = "The harsh sunlight faded." },
    sand = { start = "A sandstorm kicked up!", go = "The sandstorm is raging.", stop = "The sandstorm subsided.",
      hurt = "%s is buffeted by the sandstorm!", immune = { "ROCK", "GROUND", "STEEL" } },
    hail = { start = "It started to hail!", go = "Hail continues to fall.", stop = "The hail stopped.",
      hurt = "%s is pelted by hail!", immune = { "ICE" } },
    snow = { start = "It started to snow!", go = "Snow continues to fall.", stop = "The snow stopped." },
  }
  local function startWeather(kind)
    return function(A, u)
      -- a strong weather (Primordial Sea, Desolate Land, Delta Stream) stays: its line
      if core.strongStays and core.strongStays(A) then return true end
      if A:weather() == kind then return false end
      A:setWeather(kind, core:fold("weatherTurns", 5, A, u, kind), A:text(WEATHER[kind].start))
      return true
    end
  end
  core:effect("RAIN_DANCE", status({ selfOnly = true, run = startWeather("rain") }))
  core:effect("SUNNY_DAY", status({ selfOnly = true, run = startWeather("sun") }))
  core:effect("SANDSTORM", status({ selfOnly = true, run = startWeather("sand") }))
  core:effect("HAIL", function(row)
    return status({ selfOnly = true, run = startWeather(row.id == "SNOWSCAPE" and "snow" or "hail") })
  end)

  -- the weather's own damage and boosts (Gold already runs rain and sun's)
  core:on("damageMult", function(k, A, u, t, m)
    local w = A:weather()
    local mt = A:moveType(m)
    local umbrella = core:ask("ignoresWeather", A, u) or core:ask("ignoresWeather", A, t)
    -- Gold's own rain and sun are in its formula already: undone where they don't count (Cloud
    -- Nine, Air Lock, a Utility Umbrella)
    local native = A.gen == 2 and type(A.battle) == "table" and ({ rain = "rain", sun = "sun" })[A.battle.weather or ""]
    if native and (umbrella or (core.hooks.noWeather and core:ask("noWeather", A))) then
      if (native == "rain" and mt == "WATER") or (native == "sun" and mt == "FIRE") then k = k / 1.5
      elseif (native == "rain" and mt == "FIRE") or (native == "sun" and mt == "WATER") then k = k * 2 end
    end
    if (w == "rain" or w == "sun") and umbrella then
      w = nil
    end
    if (w == "rain" or w == "sun") and not A:nativeWeather(w) then
      if mt == "WATER" then k = k * (w == "rain" and 1.5 or 0.5)
      elseif mt == "FIRE" then k = k * (w == "sun" and 1.5 or 0.5) end
    end
    if w == "sand" and A:hasType(t, "ROCK") and A:category(m) == "special" then k = k * 2 / 3 end
    if w == "snow" and A:hasType(t, "ICE") and A:category(m) == "physical" then k = k * 2 / 3 end
    return k
  end)
  core:on("skipCharge", function(A, u, m)
    if A:weather() == "sun" and (m.id == "SOLARBEAM" or m.id == "SOLAR_BEAM" or m.id == "SOLAR_BLADE") then
      return true
    end
  end)
  -- 100 power and the weather's type
  local BALL = { rain = "WATER", sun = "FIRE", sand = "ROCK", hail = "ICE", snow = "ICE" }
  core:effect("WEATHER_BALL", hit({
    power = function(A, u, t, m) return A:weather() and 100 or 50 end,
    type = function(A) return BALL[A:weather() or ""] end,
  }))
  -- 2/3 in the sun, 1/4 in any other weather, else 1/2
  local function sunHeal(A, u)
    if A:hp(u) >= A:maxHp(u) then return false end
    local w = A:weather()
    local f = w == "sun" and 2 / 3 or (w and 1 / 4) or 1 / 2
    A:heal(u, math.max(1, math.floor(A:maxHp(u) * f)), { text = true })
    return true
  end
  for _, name in ipairs({ "MOONLIGHT", "MORNING_SUN", "SYNTHESIS" }) do
    core:effect(name, status({ selfOnly = true, run = sunHeal }))
  end

  -- ------------------------------------------------------------------ Protect and its kin
  -- each use in a row is a third as likely; it stops the foe's moves this turn
  local function protect(kind, text)
    return status({ selfOnly = true, run = function(A, u)
      local v, turn = A:vol(u), A:turn()
      local streak = (v.protectTurn == turn - 1) and (v.protectStreak or 0) or 0
      if streak > 0 and A:rng(3 ^ math.min(streak, 5)) ~= 0 then
        v.protectStreak, v.protectTurn = 0, nil
        return false
      end
      v.protectStreak, v.protectTurn, v.protect, v.protectKind = streak + 1, turn, turn, kind
      if A.gen == 2 then A.battle:volatile(u).protect = true end
      say(A, text or "%s protected itself!", A:name(u))
      return true
    end })
  end
  core:effect("PROTECT", protect(nil))
  for _, kind in ipairs({ "KINGS_SHIELD", "SPIKY_SHIELD", "BANEFUL_BUNKER", "OBSTRUCT", "SILK_TRAP",
      "BURNING_BULWARK" }) do
    core:rule(kind, protect(kind))
  end
  core:effect("ENDURE", status({ selfOnly = true, run = function(A, u)
    local v, turn = A:vol(u), A:turn()
    local streak = (v.protectTurn == turn - 1) and (v.protectStreak or 0) or 0
    if streak > 0 and A:rng(3 ^ math.min(streak, 5)) ~= 0 then
      v.protectStreak, v.protectTurn = 0, nil
      return false
    end
    v.protectStreak, v.protectTurn, v.endure = streak + 1, turn, turn
    if A.gen == 2 then A.battle:volatile(u).endure = true end
    say(A, "%s braced itself!", A:name(u))
    return true
  end }))
  core:on("damageCap", function(A, u, t, m, dmg)
    if A:vol(t).endure == A:turn() and dmg >= A:hp(t) and A:hp(t) > 1 then
      say(A, "%s endured the hit!", A:name(t))
      return A:hp(t) - 1
    end
  end)

  -- what a shield does to an attacker that touched it
  local function punish(A, u, t, m, kind)
    if not kind or not (core.moveFlag and core.moveFlag("contact", m)) or A:hp(u) <= 0
        or (core.hooks.noContact and core:ask("noContact", A, u)) then
      return
    end
    if kind == "KINGS_SHIELD" then A:stages(u, { attack = -1 }, { from = t })
    elseif kind == "OBSTRUCT" then A:stages(u, { defense = -2 }, { from = t })
    elseif kind == "SILK_TRAP" then A:stages(u, { speed = -1 }, { from = t })
    elseif kind == "SPIKY_SHIELD" and not core:ask("noIndirect", A, u) then
      A:damage(u, math.max(1, math.floor(A:maxHp(u) / 8)), { text = A:text("%s was hurt!", A:name(u)) })
    elseif kind == "BANEFUL_BUNKER" then A:ailment(u, "POISON", { from = t })
    elseif kind == "BURNING_BULWARK" then A:ailment(u, "BURN", { from = t }) end
  end
  -- the shields that let status moves through
  local ATTACKS_ONLY = { KINGS_SHIELD = true, OBSTRUCT = true, SILK_TRAP = true }
  local function lets(A, t, m)
    local v = A:vol(t)
    return v.protect == A:turn() and ATTACKS_ONLY[v.protectKind or ""] and core.isStatusMove(A, m) or false
  end
  -- Red: the move stops here (Gold: its own flag)
  core:on("blocks", function(A, u, t, m)
    local v = A:vol(t)
    if A.gen == 2 or v.protect ~= A:turn() or m.id == "FEINT" then return nil end
    if core.hooks.bypassProtect and core:ask("bypassProtect", A, u, t, m) then return nil end
    if lets(A, t, m) then return nil end
    return function()
      say(A, "%s protected itself!", A:name(t))
      punish(A, u, t, m, v.protectKind)
      return "protected"
    end
  end)
  -- Gold stopped it with its own flag: the shield's touch
  core:on("afterMove", function(A, u, t, moveId)
    if A.gen ~= 2 then return end
    local v = A:vol(t)
    local ev = A.battle.moveEvent
    if t and t ~= u and ev and ev.missed and A.battle:volatile(t).protect then
      if v.protect == A:turn() and v.protectKind then punish(A, u, t, A:moveDef(moveId) or {}, v.protectKind) end
      -- (a miss for the move, but no failure: Axe Kick, Stomping Tantrum)
      core.track.failed(A, u, false)
      local spec = core.liveSpecs and core.liveSpecs[moveId]
      if spec and spec.onMiss then spec.onMiss(A, u, t, A:moveDef(moveId) or {}, "protected") end
    elseif ev and ev.missed then
      core.track.failed(A, u, true)
    end
    -- Gold's own Rapid Spin also clears our hazards
    if moveId == "RAPID_SPIN" and not (ev and ev.missed) and A:hp(u) > 0 then
      A:side(u).hazards, A:side(u).goldSpikes = nil, nil
    end
  end)
  -- the side's guard this turn (Quick Guard, Wide Guard, Crafty Shield)
  local SPREAD = { EARTHQUAKE = true, MAGNITUDE = true, SURF = true, ROCK_SLIDE = true, EXPLOSION = true,
    SELFDESTRUCT = true, BLIZZARD = true, RAZOR_LEAF = true, ICY_WIND = true, HEAT_WAVE = true,
    HYPER_VOICE = true, BULLDOZE = true, DISCHARGE = true, SLUDGE_WAVE = true, LAVA_PLUME = true }
  local function guarded(A, kind, u, m)
    if kind == "QUICK_GUARD" then return core:priorityOf(A, u, m) > 0 end
    if kind == "WIDE_GUARD" then return SPREAD[m.id] or false end
    if kind == "CRAFTY_SHIELD" then return core.isStatusMove(A, m) end
    return false
  end
  local function guard(kind, text)
    return status({ selfOnly = true, run = function(A, u)
      A:side(u).guard = { kind = kind, turn = A:turn() }
      say(A, text, A:name(u))
      return true
    end })
  end
  core:rule("QUICK_GUARD", guard("QUICK_GUARD", "Quick Guard protected %s's team!"))
  core:rule("WIDE_GUARD", guard("WIDE_GUARD", "Wide Guard protected %s's team!"))
  core:rule("CRAFTY_SHIELD", guard("CRAFTY_SHIELD", "Crafty Shield protected %s's team!"))
  core:on("blocks", function(A, u, t, m)
    local g = A:side(t).guard
    if g and g.turn == A:turn() and guarded(A, g.kind, u, m) then
      return function()
        say(A, "%s protected itself!", A:name(t))
        return "protected"
      end
    end
  end)
  -- breaks through and lifts a protection
  core:rule("FEINT", hit({ ignoresProtect = true, fail = function(A, u, t)
    local v = A:vol(t)
    local was = v.protect == A:turn() or (A.gen == 2 and A.battle:volatile(t).protect)
    if was then
      v.protect = nil
      if A.gen == 2 then A.battle:volatile(t).protect = nil end
      say(A, "%s fell for the feint!", A:name(t))
    end
    return false
  end }))

  -- ------------------------------------------------------------------ entry hazards
  local function hazards(A, b)
    local s = sideOf(A, b)
    s.hazards = s.hazards or {}
    return s.hazards
  end
  local function lay(field, max, text)
    return function(A, u)
      local h = hazards(A, A:foe(u))
      if max == 1 then
        if h[field] then return false end
        h[field] = true
      else
        if (h[field] or 0) >= max then return false end
        h[field] = (h[field] or 0) + 1
      end
      say(A, text, A:name(A:foe(u)))
      return true
    end
  end
  core:effect("SPIKES", status({ run = lay("spikes", 3, "Spikes were scattered around %s's feet!") }))
  -- Gold's own Spikes lay one layer and fail after: two more go on our side table (goldSpikes,
  -- read by src/gen12/battle/gold.lua's spikesDamage wrap); Rapid Spin clearing Gold's clears ours
  core:on("beforeMove", function(A, u, t, m, isCalled)
    if A.gen ~= 2 or not m or m.id ~= "SPIKES" then return nil end
    local bt, foe = A.battle, A:foe(u)
    local side = bt and foe and bt:sideOf(foe)
    local s = foe and A:side(foe)
    if not (side and s and bt.spikes) then return nil end
    if not bt.spikes[side] then s.goldSpikes = nil return nil end      -- the first: the game's own
    local n = s.goldSpikes or 1
    if n >= 3 then return A:failText() end
    s.goldSpikes = n + 1
    return A:text("Spikes were scattered around %s's feet!", A:name(foe))
  end)
  core:rule("STEALTH_ROCK", status({ run = lay("rocks", 1, "Pointed stones float in the air around %s!") }))
  core:rule("TOXIC_SPIKES", status({ run = lay("toxic", 2, "Poison spikes were scattered around %s's feet!") }))
  core:rule("STICKY_WEB", status({ run = lay("web", 1, "A sticky web spreads out around %s!") }))
  core:rule("CEASELESS_EDGE", hit({ after = function(A, u, t, m, dealt)
    if dealt > 0 then lay("spikes", 3, "Spikes were scattered around %s's feet!")(A, u) end end }))
  core:rule("STONE_AXE", hit({ after = function(A, u, t, m, dealt)
    if dealt > 0 then lay("rocks", 1, "Pointed stones float in the air around %s!")(A, u) end end }))
  core:on("switchedIn", function(A, ev)
    local b = ev.battler
    if not b or A:hp(b) <= 0 then return end
    local h = sideOf(A, b).hazards
    if not h or core:ask("hazardImmune", A, b) then return end
    local max = A:maxHp(b)
    if h.rocks then
      local eff = A:effectiveness("ROCK", b) or 10
      A:damage(b, math.max(1, math.floor(max * eff / 80)),
        { text = A:text("Pointed stones dug into %s!", A:name(b)) })
    end
    if A:hp(b) > 0 and (h.spikes or 0) > 0 and grounded(A, b) then
      local d = ({ 8, 6, 4 })[math.min(3, h.spikes)]
      A:damage(b, math.max(1, math.floor(max / d)), { text = A:text("%s was hurt by the spikes!", A:name(b)) })
    end
    if A:hp(b) > 0 and (h.toxic or 0) > 0 and grounded(A, b) then
      if A:hasType(b, "POISON") then
        h.toxic = nil
        say(A, "The poison spikes disappeared from around %s's feet!", A:name(b))
      elseif not A:hasType(b, "STEEL") then
        A:ailment(b, h.toxic >= 2 and "TOXIC" or "POISON", {})
      end
    end
    if A:hp(b) > 0 and h.web and grounded(A, b) then
      say(A, "%s was caught in a sticky web!", A:name(b))
      A:stages(b, { speed = -1 }, { from = A:foe(b) })
    end
  end)
  -- every hazard on a battler's side, the game's own Spikes too -> was there any
  local function sweep(A, b)
    local s = sideOf(A, b)
    local any = s.hazards ~= nil and next(s.hazards) ~= nil
    s.hazards, s.goldSpikes = nil, nil
    local own = A.gen == 2 and A.battle.spikes
    if own and own[A:sideName(b)] then own[A:sideName(b)], any = false, true end
    return any
  end
  core.sweep = sweep
  -- what Rapid Spin and Mortal Spin free their user from: hazards, Leech Seed, a binding move
  local function clearOwn(A, u)
    sweep(A, u)
    A:vol(u).bound = nil
    if A.gen == 1 then
      u.leechSeeded = nil
      local foe = A:foe(u)
      if foe then foe.trappingTurns, foe.trapMove = nil, nil end
    else
      local v = A.battle:volatile(u)
      v.leechSeed, v.wrapCount, v.wrapMove, v.wrapMoveId = nil, nil, nil, nil
    end
  end
  core:effect("RAPID_SPIN", hit({ after = function(A, u, t, m, dealt)
    if dealt > 0 and A:hp(u) > 0 then
      clearOwn(A, u)
      A:stages(u, { speed = 1 })
    end end }))
  core:rule("MORTAL_SPIN", hit({
    after = function(A, u, t, m, dealt) if dealt > 0 and A:hp(u) > 0 then clearOwn(A, u) end end,
    secondary = function(A, u, t, m) A:ailment(t, "POISON", { from = u, secondary = true, moveType = m.type }) end,
  }))
  core:rule("DEFOG", status({ aimed = true, run = function(A, u, t)
    A:stages(t, { evasion = -1 }, { from = u })
    sweep(A, u); sweep(A, t)
    local s = A:side(t)
    s.auroraVeil, s.safeguard = nil, nil
    if A.gen == 1 then t.reflect, t.lightScreen, t.mist = nil, nil, nil
    else
      local screens = A.battle.screens and A.battle.screens[A:sideName(t)]
      if screens then screens.reflect, screens.lightScreen, screens.safeguard = 0, 0, 0 end
      A.battle:volatile(t).mist = nil
    end
    core.endTerrain(A)
    return true
  end }))
  core:rule("COURT_CHANGE", status({ selfOnly = true, run = function(A, u)
    local mine, theirs = A:side(u), A:side(A:foe(u))
    local foe = A:foe(u)
    local keys = { "hazards", "goldSpikes", "auroraVeil", "tailwind", "safeguard", "luckyChant" }
    for _, k in ipairs(keys) do mine[k], theirs[k] = theirs[k], mine[k] end
    -- (the games' own: Reflect, Light Screen, Mist, Gold's Safeguard and Spikes)
    local function trade(a, b, ...)
      if not (a and b) then return end
      for _, k in ipairs({ ... }) do a[k], b[k] = b[k], a[k] end
    end
    if A.gen == 1 then trade(u, foe, "reflect", "lightScreen", "mist")
    else
      local bt, me, other = A.battle, A:sideName(u), A:sideName(foe)
      if bt.screens then trade(bt.screens[me], bt.screens[other], "reflect", "lightScreen", "safeguard") end
      trade(bt:volatile(u), bt:volatile(foe), "mist")
      if bt.spikes then bt.spikes[me], bt.spikes[other] = bt.spikes[other], bt.spikes[me] end
    end
    say(A, "%s swapped the battle effects affecting each side of the field!", A:name(u))
    return true
  end }))

  -- ------------------------------------------------------------------ side conditions
  local function sideTurns(field, turns, text, need)
    return status({ selfOnly = true, run = function(A, u)
      if need and not need(A, u) then return false end
      local s = sideOf(A, u)
      if (s[field] or 0) > 0 then return false end
      s[field] = (field == "auroraVeil") and core:fold("screenTurns", turns, A, u) or turns
      say(A, text, A:name(u))
      if field == "tailwind" then core:fire("tailwindSet", A, u) end
      return true
    end })
  end
  core:rule("AURORA_VEIL", sideTurns("auroraVeil", 5, "Aurora Veil made %s's team stronger against attacks!",
    function(A) local w = A:weather(); return w == "hail" or w == "snow" end))
  core:rule("TAILWIND", sideTurns("tailwind", 4, "The tailwind blew from behind %s's team!"))
  core:rule("LUCKY_CHANT", sideTurns("luckyChant", 5, "Lucky Chant shielded %s's team from critical hits!"))
  core:effect("SAFEGUARD", sideTurns("safeguard", 5, "%s's team cloaked itself in a mystical veil!"))
  core:on("damageMult", function(k, A, u, t, m, info)
    if (A:side(t).auroraVeil or 0) > 0 and not (info and (info.crit or info.critical))
        and not core:ask("infiltrates", A, u, t) then
      -- (not on top of a Reflect or Light Screen that halves the hit already)
      local physical, up = A:category(m) == "physical", nil
      if A.gen == 1 then up = (physical and t.reflect) or (not physical and t.lightScreen)
      else up = A.battle:screenActive(t, physical) end
      if not up then k = k * 0.5 end
    end
    return k
  end)
  core:on("speed", function(s, A, b)
    if (A:side(b).tailwind or 0) > 0 then return s * 2 end
    return s
  end)
  -- what the games guard with on their own, set aside for one move: Unseen Fist through Gold's
  -- Protect / Detect, and King's Shield's status moves; Infiltrator past Gold's Reflect / Light Screen, either
  -- game's Substitute and Mist, and Safeguard; a newer move that goes through a Substitute past that.
  -- Put back after the move (or at the turn's end, if something stopped it first)
  local function volOf(A, b)
    local bt = A.battle
    if A.gen == 2 and type(bt) == "table" and type(bt.volatile) == "function" then
      local ok, v = pcall(bt.volatile, bt, b)
      if ok and type(v) == "table" then return v end
    end
    return nil
  end
  local function putBack(A)
    local f = A:field()
    local s = f.__ndxAside
    if not s then return end
    f.__ndxAside = nil
    local v = s.target and volOf(A, s.target)
    if s.protect and v then v.protect = true end
    if s.sub then
      if v then v.substitute = s.sub else s.target.substituteHP = s.sub end
    end
    if s.mist then (v or s.target).mist = s.mist end
    if s.safeguard then s.side.safeguard = s.safeguard end
    if s.screens then
      for k, val in pairs(s.screens.saved) do s.screens.side[k] = val end
    end
  end
  core:on("beforeMove", function(A, u, t, m)
    putBack(A)
    if not (u and t and t ~= u and m) then return nil end
    local aside = {}
    local v = volOf(A, t)
    if v and v.protect and (lets(A, t, m)
        or (core.hooks.bypassProtect and core:ask("bypassProtect", A, u, t, m))) then
      v.protect, aside.protect = nil, true
    end
    local infiltrates = core.hooks.infiltrates and core:ask("infiltrates", A, u, t)
    if infiltrates or (core:isNew(m.id) and core.moveFlag and core.moveFlag("bypasssub", m)) then
      if v and (v.substitute or 0) > 0 then aside.sub, v.substitute = v.substitute, nil
      elseif not v and t.substituteHP then aside.sub, t.substituteHP = t.substituteHP, nil end
    end
    if infiltrates then
      local holder = v or t
      if holder.mist then aside.mist, holder.mist = holder.mist, nil end
      local mine = A:side(t)
      if (mine.safeguard or 0) > 0 then aside.side, aside.safeguard, mine.safeguard = mine, mine.safeguard, nil end
      local bt = A.battle
      local side = A.gen == 2 and type(bt) == "table" and bt.screens and bt.screens[bt:sideOf(t)]
      if side and ((side.reflect or 0) > 0 or (side.lightScreen or 0) > 0 or (side.safeguard or 0) > 0) then
        aside.screens = { side = side, saved = { reflect = side.reflect, lightScreen = side.lightScreen,
          safeguard = side.safeguard } }
        side.reflect, side.lightScreen, side.safeguard = nil, nil, nil
      end
    end
    if next(aside) then aside.target = t; A:field().__ndxAside = aside end
    return nil
  end)
  core:on("afterMove", function(A) putBack(A) end)
  core:on("moveStopped", function(A) putBack(A) end)
  -- Gold's own Reflect / Light Screen: the turns they just set go through Light Clay
  local SCREEN_MOVE = { REFLECT = "reflect", LIGHT_SCREEN = "lightScreen" }
  core:on("afterMove", function(A, u, t, moveId)
    local key = A.gen == 2 and SCREEN_MOVE[moveId or ""]
    local bt = A.battle
    local side = key and u and bt.screens and bt.screens[bt:sideOf(u)]
    local full = bt and bt.SCREEN_TURNS or 5
    if side and side[key] == full and core.hooks.screenTurns then
      side[key] = core:fold("screenTurns", full, A, u)
    end
  end)
  core:on("endTurn", function(A) putBack(A) end)
  core:on("noCrit", function(A, attacker, target)
    if target and (A:side(target).luckyChant or 0) > 0 then return true end
  end)
  core:on("blockStatus", function(A, b, s, opts)
    local from = opts and opts.from
    if from and from ~= b and (A:side(b).safeguard or 0) > 0 then
      return A:text("%s is protected by Safeguard!", A:name(b))
    end
  end)

  -- ------------------------------------------------------------------ terrains
  local TERRAIN = {
    ELECTRIC = { start = "An electric current ran across the battlefield!",
      stop = "The electricity disappeared from the battlefield.", boost = "ELECTRIC" },
    GRASSY = { start = "Grass grew to cover the battlefield!",
      stop = "The grass disappeared from the battlefield.", boost = "GRASS" },
    MISTY = { start = "Mist swirled around the battlefield!",
      stop = "The mist disappeared from the battlefield." },
    PSYCHIC = { start = "The battlefield got weird!",
      stop = "The weirdness disappeared from the battlefield!", boost = "PSYCHIC" },
  }
  local function terrain(A) local t = A:field().terrain; return t and t.kind or nil end
  core.terrain = terrain
  function core.endTerrain(A)
    local kind = terrain(A)
    if not kind then return false end
    A:field().terrain = nil
    say(A, TERRAIN[kind].stop)
    return true
  end
  for kind, row in pairs(TERRAIN) do
    core:rule(kind .. "_TERRAIN", status({ selfOnly = true, run = function(A, u)
      if terrain(A) == kind then return false end
      A:field().terrain = { kind = kind, turns = core:fold("terrainTurns", 5, A, u) }
      say(A, row.start)
      return true
    end }))
  end
  local HALVED_BY_GRASS = { EARTHQUAKE = true, BULLDOZE = true, MAGNITUDE = true }
  core:on("damageMult", function(k, A, u, t, m)
    local tk = terrain(A)
    if not tk then return k end
    local mt = A:moveType(m)
    local row = TERRAIN[tk]
    if row.boost and mt == row.boost and grounded(A, u) then k = k * 1.3 end
    if tk == "MISTY" and mt == "DRAGON" and grounded(A, t) then k = k * 0.5 end
    if tk == "GRASSY" and HALVED_BY_GRASS[m.id] and grounded(A, t) then k = k * 0.5 end
    return k
  end)
  core:on("blockStatus", function(A, b, s)
    local tk = terrain(A)
    if not tk or not grounded(A, b) then return nil end
    if tk == "MISTY" then return A:text("%s surrounds itself with a protective mist!", A:name(b)) end
    if tk == "ELECTRIC" and s == "SLP" then return A:text("%s is protected by the Electric Terrain!", A:name(b)) end
  end)
  -- Rest: the game puts its user to sleep past blockStatus, so it asks first (a terrain,
  -- Insomnia, Vital Spirit, Comatose, Sweet Veil, Leaf Guard in the sun...); a Rest that worked is
  -- then told as a status given (core "statusInflicted": a Chesto or Lum Berry, Early Bird)
  core:on("beforeMove", function(A, u, t, m)
    if m.id ~= "REST" or A:status(u) == "SLP" or not core.hooks.blockStatus then return nil end
    local r = core:ask("blockStatus", A, u, "SLP", {})
    if r then return (type(r) == "string" and r ~= "") and r or A:failText() end
  end)
  core:on("afterMove", function(A, u, t, moveId)
    if moveId == "REST" and u and A:status(u) == "SLP" and A:hp(u) > 0 then
      core:fire("statusInflicted", A, { target = u, status = "SLP" })
      -- Gold's own berries (Mint, MiracleBerry) are its own: its check, which Rest never runs
      local bt = A.battle
      if A:status(u) == "SLP" and type(bt) == "table" and type(bt.cureHeldStatus) == "function" then
        pcall(bt.cureHeldStatus, bt, u)
      end
    end
  end)
  core:on("blocks", function(A, u, t, m)
    if terrain(A) == "PSYCHIC" and core:priorityOf(A, u, m) > 0 and grounded(A, t) then
      return function() say(A, "%s is protected by the Psychic Terrain!", A:name(t)) end
    end
  end)
  local PULSE = { ELECTRIC = "ELECTRIC", GRASSY = "GRASS", MISTY = "FAIRY", PSYCHIC = "PSYCHIC" }
  core:rule("TERRAIN_PULSE", hit({
    power = function(A, u, t, m) return (terrain(A) and grounded(A, u)) and (m.power or 50) * 2 or m.power end,
    type = function(A, u) return grounded(A, u) and PULSE[terrain(A) or ""] or nil end,
  }))
  core:rule("RISING_VOLTAGE", hit({ power = function(A, u, t, m)
    return (terrain(A) == "ELECTRIC" and grounded(A, t)) and (m.power or 70) * 2 or m.power end }))
  core:rule("EXPANDING_FORCE", hit({ power = function(A, u, t, m)
    return (terrain(A) == "PSYCHIC" and grounded(A, u)) and math.floor((m.power or 80) * 3 / 2) or m.power end }))
  core:rule("STEEL_ROLLER", hit({
    fail = function(A) return terrain(A) == nil end,
    after = function(A) core.endTerrain(A) end,
  }))

  -- ------------------------------------------------------------------ rooms
  local function room(field, startText, stopText)
    return status({ selfOnly = true, run = function(A, u)
      local f = A:field()
      if f[field] then
        f[field] = nil
        say(A, stopText)
      else
        f[field] = 5
        say(A, startText, A:name(u))
      end
      return true
    end })
  end
  core:rule("TRICK_ROOM", room("trickRoom", "%s twisted the dimensions!", "The twisted dimensions returned to normal!"))
  core:rule("GRAVITY", status({ selfOnly = true, run = function(A)
    local f = A:field()
    if f.gravity then return false end
    f.gravity = 5
    say(A, "Gravity intensified!")
    for _, b in ipairs({ A:battlers() }) do
      if b then A:vol(b).magnetRise, A:vol(b).telekinesis = nil, nil end
    end
    return true
  end }))
  core:rule("MAGIC_ROOM", room("magicRoom", "It created a bizarre area in which Pokemon's held items lose their effects!",
    "Magic Room wore off, and held items' effects returned to normal!"))
  core:rule("WONDER_ROOM", room("wonderRoom", "It created a bizarre area in which Defense and Sp. Def stats are swapped!",
    "Wonder Room wore off, and Defense and Sp. Def stats returned to normal!"))
  core:on("trickRoom", function(A) if A:field().trickRoom then return true end end)
  core:on("damageMult", function(k, A, u, t, m)
    if not A:field().wonderRoom then return k end
    local def, spd = A:stat(t, "defense"), A:stat(t, "spDef")
    if A:category(m) == "physical" then return k * def / math.max(1, spd) end
    return k * spd / math.max(1, def)
  end)

  -- ------------------------------------------------------------------ the end of the turn
  local SIDE_ENDS = { auroraVeil = "%s's team's Aurora Veil wore off!", tailwind = "%s's team's tailwind petered out!",
    luckyChant = "%s's team's Lucky Chant wore off!", safeguard = "%s's team is no longer protected by Safeguard!" }
  local FIELD_ENDS = { trickRoom = "The twisted dimensions returned to normal!",
    gravity = "Gravity returned to normal!",
    magicRoom = "Magic Room wore off, and held items' effects returned to normal!",
    wonderRoom = "Wonder Room wore off, and Defense and Sp. Def stats returned to normal!" }
  core:on("endTurn", function(A)
    local f = A:field()
    local p, e = A:battlers()
    -- our weather
    local w = f.weather
    if w then
      w.turns = w.turns - 1
      local row = WEATHER[w.kind]
      if w.turns <= 0 then
        f.weather = nil
        say(A, row.stop)
      else
        say(A, row.go)
        if row.hurt and not core:ask("noWeather", A) then
          for _, b in ipairs({ p, e }) do
            local immune = false
            for _, ty in ipairs(row.immune) do if A:hasType(b, ty) then immune = true end end
            if b and A:hp(b) > 0 and not immune and not core:ask("weatherImmune", A, b) then
              A:damage(b, math.max(1, math.floor(A:maxHp(b) / 16)), { text = A:text(row.hurt, A:name(b)) })
            end
          end
        end
      end
    end
    -- the terrain
    local tr = f.terrain
    if tr then
      if tr.kind == "GRASSY" then
        for _, b in ipairs({ p, e }) do
          if b and A:hp(b) > 0 and A:hp(b) < A:maxHp(b) and grounded(A, b) then
            A:heal(b, math.max(1, math.floor(A:maxHp(b) / 16)),
              { text = A:text("%s's HP was restored.", A:name(b)) })
          end
        end
      end
      tr.turns = tr.turns - 1
      if tr.turns <= 0 then
        f.terrain = nil
        say(A, TERRAIN[tr.kind].stop)
      end
    end
    -- the sides' conditions
    for _, b in ipairs({ p, e }) do
      if b then
        local s = A:side(b)
        for key, text in pairs(SIDE_ENDS) do
          if (s[key] or 0) > 0 then
            s[key] = s[key] - 1
            if s[key] <= 0 then
              s[key] = nil
              say(A, text, A:name(b))
            end
          end
        end
      end
    end
    -- the rooms
    for key, text in pairs(FIELD_ENDS) do
      if f[key] then
        f[key] = f[key] - 1
        if f[key] <= 0 then
          f[key] = nil
          say(A, text)
        end
      end
    end
  end)
end
