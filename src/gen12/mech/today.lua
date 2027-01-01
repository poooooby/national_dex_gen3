-- Rules of Generations 6 to 9 that cut across the other families, on Gen 1 / Gen 2. The games' own moves keep
-- the games' rules; `core:isNew(id)` tells the two apart.
--   blocks     what a move meets as it lands: a Substitute (a newer status move fails), Armor Tail and its kin,
--              a Dark type against Prankster, Sturdy and one-hit KO moves, Grass types and powder
--   Protect    the newer moves it doesn't stop (data/move_flags.lua `noprotect`)
--   thawing    Fire moves and the hot ones free a frozen target, and a frozen user
--   abilities  Wind Rider, Wind Power, Stance Change, Comatose, Ice Face, Soul-Heart, Opportunist, the end of
--              Neutralizing Gas
--   moves      with a rule of their own: Electro Shot, Syrup Bomb, Axe Kick, Ivy Cudgel, Multi-Attack, Raging
--              Bull, Tidy Up, Take Heart, Shore Up, Floral Healing, Photon Geyser, Shell Side Arm, Beak Blast ...

return function(core)
  local Core = getmetatable(core)
  local Track = core.track
  local ab = core.abilityOf
  local function nameOf(id) return core.abilityName and core.abilityName(id) or tostring(id) end
  local function say(A, fmt, ...) A:say(A:text(fmt, ...)) end
  local function flag(kind, m) return core.moveFlag ~= nil and core.moveFlag(kind, m) or false end
  local function letters(id) return (tostring(id or ""):gsub("[^%w]", ""):upper()) end
  local function set(list)
    local out = {}
    for id in list:gmatch("%S+") do out[id] = true end
    return out
  end
  -- a handler that answers before the ones the other families registered
  local function first(name, fn)
    core.hooks[name] = core.hooks[name] or {}
    table.insert(core.hooks[name], 1, fn)
  end
  -- a stat as the battle has it now: its stages, and what a move put in its place
  local function statNow(A, b, s)
    local n, over = A:stage(b, s), A:vol(b).statOver
    return ((over and over[s]) or A:stat(b, s)) * math.max(2, 2 + n) / math.max(2, 2 - n)
  end
  -- stats `by` keeps lowering after its move: the target's ability answers as it does to a move
  function core.lower(A, b, changes, by)
    local before, fell = {}, {}
    for st in pairs(changes) do before[st] = A:stage(b, st) end
    A:stages(b, changes, { from = by })
    for st in pairs(changes) do
      local d = A:stage(b, st) - before[st]
      if d < 0 then fell[st] = d end
    end
    if next(fell) then core.reactToDrops(A, b, fell, by) end
  end

  -- ------------------------------------------------------------------ what stops a move as it lands
  local OHKO = set("FISSURE GUILLOTINE HORNDRILL SHEERCOLD")
  local NO_PRIORITY = { ARMORTAIL = true, DAZZLING = true, QUEENLYMAJESTY = true }
  local function noEffect(A, u, t)
    Track.failed(A, u, true)
    say(A, "It doesn't affect %s...", A:name(t))
  end
  core:on("blocks", function(A, u, t, m)
    if not t or t == u then return nil end
    local id, tid = letters(m.id), ab(A, t)
    if OHKO[id] and (tid == "STURDY" or (id == "SHEERCOLD" and A:hasType(t, "ICE"))) then return noEffect end
    if not core.aimedAtFoe(m) then return nil end
    if NO_PRIORITY[tid or ""] and core:priorityOf(A, u, m) > 0 then
      return function() say(A, "%s cannot use %s!", A:name(u), m.name or m.id) end
    end
    if not core.isStatusMove(A, m) then return nil end
    if ab(A, u) == "PRANKSTER" and A:hasType(t, "DARK") then return noEffect end
    if tid == "WINDRIDER" and flag("wind", m) then
      return function()
        say(A, "%s's %s!", A:name(t), nameOf(tid))
        A:stages(t, { attack = 1 })
      end
    end
    if not core:isNew(m.id) then return nil end
    if flag("powder", m) and A:hasType(t, "GRASS") then return noEffect end
    -- (a move that goes through a Substitute has it set aside by now: src/gen12/mech/field.lua)
    if A:hasSub(t) then
      return function()
        Track.failed(A, u, true)
        A:say(A:failText())
      end
    end
  end)
  core:on("powderProof", function(A, b)
    if A:hasType(b, "GRASS") or ab(A, b) == "OVERCOAT" then return true end
  end)

  -- Protect doesn't stop these. (Gold: what lifts the protection does that itself)
  local LIFTS = set("FEINT PHANTOMFORCE SHADOWFORCE")
  core:on("bypassProtect", function(A, u, t, m)
    if not flag("noprotect", m) then return nil end
    if A.gen == 1 or (core:isNew(m.id) and not LIFTS[letters(m.id)]) then return true end
  end)

  core:on("accuracy", function(A, u, t, m) if m and core:neverMisses(m.id) then return true end end)

  -- ------------------------------------------------------------------ a Minimized target
  local SQUASHES = set("DRAGONRUSH FLYINGPRESS HEAVYSLAM HEATCRASH STEAMROLLER MALICIOUSMOONSAULT SUPERCELLSLAM")
  local function minimized(A, b)
    return A:vol(b).minimized or (A.gen == 2 and A.battle:volatile(b).minimized) or false
  end
  core:on("afterMove", function(A, u, t, moveId)
    if moveId == "MINIMIZE" and u and A:hp(u) > 0 then A:vol(u).minimized = true end
  end)
  core:on("accuracy", function(A, u, t, m)
    if t and m and SQUASHES[letters(m.id)] and minimized(A, t) then return true end
  end)

  -- ------------------------------------------------------------------ power by the field
  core:on("damageMult", function(k, A, u, t, m)
    local id, w = letters(m.id), A:weather()
    if id == "HYDROSTEAM" and (w == "sun" or ab(A, u) == "MEGASOL")
        and not (core:ask("ignoresWeather", A, u) or core:ask("ignoresWeather", A, t)) then
      k = k * 3                      -- (the sun halved it, as any Water move: 1.5x in all)
    elseif id == "PSYBLADE" and core.terrain(A) == "ELECTRIC" then k = k * 1.5
    elseif id == "GRAVAPPLE" and A:field().gravity then k = k * 1.5
    elseif (id == "SOLARBLADE" or (id == "SOLARBEAM" and A.gen == 1)) and w and w ~= "sun" then k = k * 0.5 end
    if SQUASHES[id] and minimized(A, t) then k = k * 2 end
    return k
  end)

  -- ------------------------------------------------------------------ thawing
  local THAWS_USER = set("BURNUP FLAMEWHEEL FLAREBLITZ FUSIONFLARE HYDROSTEAM MATCHAGOTCHA PYROBALL SACREDFIRE SCALD SCORCHINGSANDS SIZZLYSLIDE STEAMERUPTION")
  local THAWS_TARGET = set("HYDROSTEAM MATCHAGOTCHA SCALD SCORCHINGSANDS STEAMERUPTION")
  core:on("thawsUser", function(A, u, id)
    local key = letters(id)
    if THAWS_USER[key] and core:isNew(id) and (key ~= "BURNUP" or A:hasType(u, "FIRE")) then return true end
  end)
  core:on("beforeMove", function(A, u, t, m)
    A:field().frozenHp = t and t ~= u and A:status(t) == "FRZ" and A:hp(t) or nil
  end)
  core:on("afterMove", function(A, u, t, moveId)
    local f = A:field()
    local hp = f.frozenHp
    f.frozenHp = nil
    if not (hp and t and A:hp(t) > 0 and A:hp(t) < hp and A:status(t) == "FRZ" and core:isNew(moveId)) then return end
    local m = A:moveDef(moveId)
    if m and (THAWS_TARGET[letters(moveId)] or core:typeNow(A, u, m) == "FIRE") then
      A:cure(t)
      say(A, "%s thawed out!", A:name(t))
    end
  end)

  -- ------------------------------------------------------------------ abilities
  -- Wind Rider: no damage from a wind move, and its Attack rises; its side's Tailwind does that too. Wind Power is
  -- charged by its side's Tailwind
  core:on("immune", function(A, u, t, m)
    if u ~= t and ab(A, t) == "WINDRIDER" and flag("wind", m) then
      say(A, "%s's %s!", A:name(t), nameOf("WINDRIDER"))
      A:stages(t, { attack = 1 })
      return true
    end
  end)
  local function tailwind(A, b, set)
    local id = ab(A, b)
    if id == "WINDRIDER" then
      say(A, "%s's %s!", A:name(b), nameOf(id))
      A:stages(b, { attack = 1 })
    elseif id == "WINDPOWER" and set then
      A:vol(b).charged = true
      say(A, "Being hit by %s charged %s with power!", "Tailwind", A:name(b))
    end
  end
  core:on("tailwindSet", function(A, u) tailwind(A, u, true) end)
  core:on("switchedIn", function(A, ev)
    local b = ev.battler
    if b and A:hp(b) > 0 and (A:side(b).tailwind or 0) > 0 then tailwind(A, b) end
  end)

  -- Comatose and the games' own moves that want a sleeper: asleep while that one move runs
  local WANTS_SLEEP = { SNORE = "user", SLEEP_TALK = "user", DREAM_EATER = "target" }
  local function wake(A)
    local f = A:field()
    local mon = f.dozing
    if mon then mon.status, f.dozing = nil, nil end
  end
  first("beforeMove", function(A) wake(A) end)
  first("afterMove", function(A) wake(A) end)
  first("endTurn", function(A) wake(A) end)
  core:on("beforeMove", function(A, u, t, m)
    local who = WANTS_SLEEP[m.id]
    if not who or core:isNew(m.id) then return nil end
    local b = who == "user" and u or t
    if b and not A:status(b) and ab(A, b) == "COMATOSE" then
      local mon = A:mon(b)
      mon.status = A.gen == 1 and "SLP" or "sleep"
      A:field().dozing = mon
    end
  end)

  -- Ice Face: whole again when hail or snow begins, or as it comes in during one
  local function refreeze(A, b)
    local f, w = A:field(), A:weather()
    local mon = b and A:mon(b)
    if not mon or A:hp(b) <= 0 or not (f.busted and f.busted[mon]) or (w ~= "hail" and w ~= "snow") then return end
    if ab(A, b) ~= "ICEFACE" then return end
    f.busted[mon] = nil
    core.showForm(A, b, nil, A:text("%s's %s!", A:name(b), nameOf("ICEFACE")))
  end
  core:on("weatherSet", function(A) for _, b in ipairs({ A:battlers() }) do refreeze(A, b) end end)
  core:on("switchedIn", function(A, ev) refreeze(A, ev.battler) end)

  -- Soul-Heart: any Pokemon that faints, whatever the cause
  core:on("fainted", function(A, ev)
    for _, x in ipairs({ A:battlers() }) do
      if x and x ~= ev.battler and A:hp(x) > 0 and ab(A, x) == "SOULHEART" then
        say(A, "%s's %s!", A:name(x), nameOf("SOULHEART"))
        A:stages(x, { spAtk = 1 })
      end
    end
  end)

  -- Opportunist: the foe's boosts outside a move too (an entry, the end of the turn, an item). Those of a move
  -- are copied once it is over (src/gen12/mech/abilities_more.lua)
  core:on("statsRose", function(A, b, rose)
    local f, o = A:field(), A:foe(b)
    if f.abSnap or f.copying or not o or A:hp(o) <= 0 or ab(A, o) ~= "OPPORTUNIST" then return end
    f.copying = true
    say(A, "%s's %s!", A:name(o), nameOf("OPPORTUNIST"))
    A:stages(o, rose)
    f.copying = nil
  end)

  -- Neutralizing Gas gone with its Pokemon: the others' abilities work again, as if they had just come in
  local function gasCheck(A, leaving, coming)
    local f = A:field()
    if not f.gasOn then return end
    local others = {}
    for _, x in ipairs({ A:battlers() }) do
      if x and x ~= leaving and A:hp(x) > 0 then
        if core.rawAbility(A, x) == "NEUTRALIZINGGAS" then return end
        if x ~= coming then others[#others + 1] = x end
      end
    end
    f.gasOn = nil
    say(A, "The effects of the neutralizing gas wore off!")
    for _, x in ipairs(others) do core.reenter(A, x) end
  end
  first("switchedIn", function(A, ev) gasCheck(A, ev.previous, ev.battler) end)
  core:on("fainted", function(A, ev) gasCheck(A, ev.battler) end)
  core:on("endTurn", function(A) gasCheck(A) end)

  -- ------------------------------------------------------------------ the type a form gives a move
  local IVY = { OGERPON_WELLSPRING = "WATER", OGERPON_HEARTHFLAME = "FIRE", OGERPON_CORNERSTONE = "ROCK" }
  local BREED = { TAUROS_PALDEA_COMBAT_BREED = "FIGHTING", TAUROS_PALDEA_BLAZE_BREED = "FIRE",
    TAUROS_PALDEA_AQUA_BREED = "WATER" }
  core:on("moveType", function(A, u, m)
    local id = m.id
    if id ~= "IVY_CUDGEL" and id ~= "RAGING_BULL" and id ~= "MULTI_ATTACK" then return nil end
    local form = tostring(core.shownAs(A, u) or "")
    if id == "IVY_CUDGEL" then return IVY[form:match("^OGERPON_%u+") or ""] end
    if id == "RAGING_BULL" then return BREED[form] end
    return form:match("^SILVALLY_(%u+)$")
  end)

  -- ------------------------------------------------------------------ moves with a rule of their own
  local function described(change)
    return function(row, c)
      local spec = Core.extraSpec(c.extra[row.id] or { kind = "hit" })
      Core.applyMeta(spec, row.meta)
      change(spec)
      return spec
    end
  end
  core:move("CHILLING_WATER", Core.extraSpec({ kind = "hit", foe = { attack = -1 }, chance = 100 }))
  core:move("ESPER_WING", described(function(spec) spec.highCrit = true end))
  core:move("TRIPLE_ARROWS", described(function(spec) spec.highCrit = true end))

  -- Electro Shot: Sp. Atk rises in the turn it charges; in the rain, both in one turn
  core:move("ELECTRO_SHOT", { kind = "hit", charge = { text = "%s absorbed electricity!" }, fail = function(A, u)
    local v = A:vol(u)
    if v.chargedUp ~= A:turn() - 1 then
      say(A, "%s absorbed electricity!", A:name(u))
      A:stages(u, { spAtk = 1 })
    end
    v.chargedUp = nil
    return false
  end })
  core:on("afterMove", function(A, u, t, moveId)
    if moveId == "ELECTRO_SHOT" and A:hp(u) > 0 and A:charging(u) == moveId then
      A:vol(u).chargedUp = A:turn()
      A:stages(u, { spAtk = 1 })
    end
  end)
  core:on("skipCharge", function(A, u, m)
    if m.id == "ELECTRO_SHOT" and A:weather() == "rain" and not core:ask("ignoresWeather", A, u) then return true end
  end)

  -- Syrup Bomb: Speed falls at the end of this turn and the next two, while the one that used it stays
  core:move("SYRUP_BOMB", { kind = "hit", secondary = function(A, u, t)
    local v = A:vol(t)
    if v.syrup then return end
    v.syrup = { by = u, left = 3 }
    say(A, "%s got covered in sticky candy syrup!", A:name(t))
  end })
  core:on("endTurn", function(A)
    for _, b in ipairs({ A:battlers() }) do
      local s = b and A:hp(b) > 0 and A:vol(b).syrup
      if s then
        s.left = s.left - 1
        if A:foe(b) ~= s.by or A:hp(s.by) <= 0 then A:vol(b).syrup = nil
        else
          core.lower(A, b, { speed = -1 }, s.by)
          if s.left <= 0 then A:vol(b).syrup = nil end
        end
      end
    end
  end)

  -- Axe Kick: half its HP when it misses, meets a Protect or has no effect
  core:move("AXE_KICK", described(function(spec)
    spec.onMiss = function(A, u)
      if A:hp(u) <= 0 or core:ask("noIndirect", A, u) then return end
      A:damage(u, math.max(1, math.floor(A:maxHp(u) / 2)), { text = A:text("%s kept going and crashed!", A:name(u)) })
    end
  end))

  -- whichever of Attack and Sp. Atk is higher now (Photon Geyser, Light That Burns the Sky), or whichever pair
  -- of stats does more (Shell Side Arm)
  local PHYSICAL, SPECIAL = { attack = "attack", defense = "defense" }, { attack = "spAtk", defense = "spDef" }
  function core.betterStats(A, u)
    return statNow(A, u, "attack") > statNow(A, u, "spAtk") and PHYSICAL or SPECIAL
  end
  core:move("PHOTON_GEYSER", { kind = "hit", stats = core.betterStats })
  core:move("SHELL_SIDE_ARM", described(function(spec)
    spec.stats = function(A, u, t, m)
      if core.moveCategory and core.moveCategory(m, A.battle) then return nil end
      local p = statNow(A, u, "attack") / math.max(1, statNow(A, t, "defense"))
      local s = statNow(A, u, "spAtk") / math.max(1, statNow(A, t, "spDef"))
      return p > s and PHYSICAL or SPECIAL
    end
  end))

  -- Tidy Up: every hazard and Substitute on the field, then the stats
  core:move("TIDY_UP", { kind = "status", selfOnly = true, run = function(A, u)
    local any = false
    for _, b in ipairs({ A:battlers() }) do
      if b then
        if core.sweep(A, b) then any = true end
        if A:hasSub(b) then
          if A.gen == 1 then b.substituteHP = nil else A.battle:volatile(b).substitute = nil end
          say(A, "%s's SUBSTITUTE faded!", A:name(b))
          any = true
        end
      end
    end
    if any then say(A, "Tidying up complete!") end
    return A:stages(u, { attack = 1, speed = 1 }) or any
  end })
  core:move("TAKE_HEART", { kind = "status", selfOnly = true, run = function(A, u)
    local ill = A:status(u) ~= nil
    if ill then
      A:cure(u)
      say(A, "%s's status returned to normal!", A:name(u))
    end
    return A:stages(u, { spAtk = 1, spDef = 1 }) or ill
  end })

  -- healing that the field makes stronger
  local function heals(whose, better)
    return { kind = "status", selfOnly = whose == "user" or nil, aimed = whose == "target" or nil, run = function(A, u, t)
      local b = whose == "user" and u or t
      if A:hp(b) >= A:maxHp(b) then
        say(A, "%s's HP is full!", A:name(b))
        return nil
      end
      A:heal(b, math.max(1, math.floor(A:maxHp(b) * (better(A) and 2 / 3 or 1 / 2))), { text = true })
      return true
    end }
  end
  core:move("SHORE_UP", heals("user", function(A) return A:weather() == "sand" end))
  core:move("FLORAL_HEALING", heals("target", function(A) return core.terrain(A) == "GRASSY" end))

  -- Beak Blast heats up till its turn comes: whoever touches its user is burned
  core:on("damageDealt", function(A, ev)
    local u, t, m = ev.user, ev.target, ev.move
    if not (u and t and m) or u == t or A:hp(t) <= 0 or A:hp(u) <= 0 or A:status(u) then return end
    if A:chosen(t) ~= "BEAK_BLAST" or Track.movedThisTurn(A, t) or A:status(t) == "SLP" or A:status(t) == "FRZ" then return end
    if not flag("contact", m) or core:ask("noContact", A, u) then return end
    local s = A:field().abSnap
    if s and s[t] and A:hp(t) >= s[t].hp then return end      -- (its Substitute took the hit)
    A:ailment(u, "BURN", { from = t, secondary = true })
  end)

  -- ------------------------------------------------------------------ around a move
  core:on("moveStopped", function(A)
    wake(A)
    local f = A:field()
    f.abSnap, f.moldBreaking, f.mover, f.moverMove, f.frozenHp = nil, nil, nil, nil, nil
  end)
  -- (after every rule that could have stopped the move)
  core:on("beforeMove", function(A, u, t, m) core.stanceChange(A, u, m) end)
end
