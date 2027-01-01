-- Newer moves with a rule no other family has, on Gen 1 / Gen 2: Bounce, Freeze Shock and Ice Burn (a
-- turn first, then the hit and its added effect), Sky Drop, Roost, the binding moves, Telekinesis,
-- Embargo, Population Bomb. Also what the weather and Gravity do to accuracy, and the moves Gravity
-- forbids. Today's rules (Sky Drop, Telekinesis and Embargo: their last generation's).

return function(core)
  local Core = getmetatable(core)
  local function status(t) t.kind = "status"; return t end
  local function say(A, fmt, ...) A:say(A:text(fmt, ...)) end
  local function letters(id) return (tostring(id or ""):gsub("[^%w]", ""):upper()) end
  local function flag(kind, m) return core.moveFlag ~= nil and core.moveFlag(kind, m) or false end
  local function active(v, key, A) return v[key] ~= nil and v[key] > A:turn() end

  -- ------------------------------------------------------------------ two-turn moves
  local function charging(text, vanish)
    return function(row)
      local spec = Core.metaSpec(row)
      if spec then spec.charge = { text = text, vanish = vanish } end
      return spec
    end
  end
  core:move("BOUNCE", charging("%s sprang up!", true))
  core:move("FREEZE_SHOCK", charging("%s became cloaked in a freezing light!"))
  core:move("ICE_BURN", charging("%s became cloaked in freezing air!"))

  -- Sky Drop: up with the target, which does nothing till it lands; not one of 200 kg and up, nor one
  -- behind a Substitute or out of reach. A Flying type comes to no harm
  core:move("SKY_DROP", { kind = "hit", charge = { text = "%s took its target into the sky!", vanish = true },
    fail = function(A, u, t)
      if A:hasType(t, "FLYING") then return A:text("It doesn't affect %s...", A:name(t)) end
      return false
    end })
  core:on("beforeMove", function(A, u, t, m)
    if t and t ~= u and A:charging(t) == "SKY_DROP" and A:charging(u) == nil then
      return A:text("Sky Drop won't let %s go!", A:name(u))
    end
    if m and m.id == "SKY_DROP" and t and A:charging(u) ~= "SKY_DROP"
        and (A:hasSub(t) or A:charging(t) ~= nil or (A.weight and A:weight(t) or 0) >= 2000) then
      return A:failText()
    end
  end)
  core:on("trapped", function(A, b)
    local o = A:foe(b)
    if o and A:charging(o) == "SKY_DROP" then return A:text("Sky Drop won't let %s go!", A:name(b)) end
  end)

  -- ------------------------------------------------------------------ Roost
  core:move("ROOST", status({ selfOnly = true, run = function(A, u)
    if A:hp(u) >= A:maxHp(u) then return false end
    A:heal(u, math.max(1, math.floor(A:maxHp(u) / 2)), { text = true })
    -- (no Flying type till the turn is over: core.grounded, "dropTypes")
    A:vol(u).roost = A:turn()
    return true
  end }))

  -- ------------------------------------------------------------------ the binding moves
  -- an eighth of its HP after each of 4 or 5 turns (7 with a Grip Claw), and no way out, as long as
  -- the one that used it stays
  for _, id in ipairs({ "WHIRLPOOL", "SAND_TOMB", "MAGMA_STORM", "INFESTATION", "SNAP_TRAP", "THUNDER_CAGE" }) do
    core:move(id, { kind = "hit", secondary = function(A, u, t, m)
      local v = A:vol(t)
      if v.bound or A:hp(t) <= 0 then return end
      v.bound = { by = u, name = m.name or m.id, turns = core:fold("bindTurns", 4 + A:rng(2), A, u) }
      say(A, "%s was trapped by %s!", A:name(t), v.bound.name)
    end })
  end
  local function boundBy(A, b)
    local w = A:vol(b).bound
    if not w then return nil end
    if A:foe(b) ~= w.by or A:hp(w.by) <= 0 then A:vol(b).bound = nil return nil end
    return w
  end
  core:on("trapped", function(A, b)
    if boundBy(A, b) and not A:hasType(b, "GHOST") then return A:text("%s can't escape!", A:name(b)) end
  end)

  -- ------------------------------------------------------------------ Telekinesis, Embargo
  local GROUNDLINGS = { DIGLETT = true, DUGTRIO = true, SANDYGAST = true, PALOSSAND = true }
  core:move("TELEKINESIS", status({ aimed = true, run = function(A, u, t)
    local v = A:vol(t)
    local sp = tostring(A:species(t) or "")
    if active(v, "telekinesis", A) or A:field().gravity or v.smackedDown or v.ingrain or core:ask("heldDown", A, t)
        or GROUNDLINGS[sp:match("^%u+") or ""] then
      return false
    end
    v.telekinesis = A:turn() + 3
    say(A, "%s was hurled into the air!", A:name(t))
    return true
  end }))
  core:on("ungrounded", function(A, b) if active(A:vol(b), "telekinesis", A) then return true end end)
  core:on("immune", function(A, u, t, m)
    if A:moveType(m) == "GROUND" and m.id ~= "THOUSAND_ARROWS" and active(A:vol(t), "telekinesis", A)
        and not core.grounded(A, t) then
      return true
    end
  end)
  core:move("EMBARGO", status({ aimed = true, run = function(A, u, t)
    local v = A:vol(t)
    if v.embargo then return false end
    v.embargo = A:turn() + 5
    say(A, "%s can't use items anymore!", A:name(t))
    return true
  end }))

  -- ------------------------------------------------------------------ strikes that each can miss
  core:move("POPULATION_BOMB", { kind = "hit", hits = function(A, u)
    if core:ask("skillLink", A, u) then return 10 end
    if core:ask("loadedDice", A, u) then return 4 + A:rng(7) end
    local n = 1
    while n < 10 and A:rng(100) < 90 do n = n + 1 end
    return n
  end })

  -- ------------------------------------------------------------------ Gravity, and the weather's say in accuracy
  core:on("beforeMove", function(A, u, t, m)
    if m and A:field().gravity and flag("gravity", m) then
      return A:text("%s can't use %s because of gravity!", A:name(u), m.name or m.id)
    end
  end)
  local OHKO = { FISSURE = true, GUILLOTINE = true, HORNDRILL = true, SHEERCOLD = true }
  local RAIN_SURE = { THUNDER = true, HURRICANE = true, BLEAKWINDSTORM = true, WILDBOLTSTORM = true, SANDSEARSTORM = true }
  local SUN_HALF = { THUNDER = true, HURRICANE = true }
  core:on("accuracy", function(A, u, t, m)
    if not (t and m) then return nil end
    local id = letters(m.id)
    if not OHKO[id] and active(A:vol(t), "telekinesis", A) then return true end
    local w = A:weather()
    if w == "rain" and RAIN_SURE[id] and not core:ask("ignoresWeather", A, t) then return true end
    if (w == "snow" or w == "hail") and id == "BLIZZARD" then return true end
  end)
  core:on("accuracyScale", function(k, A, u, t, m)
    if A:field().gravity then k = k * 5 / 3 end
    if m and t and A:weather() == "sun" and SUN_HALF[letters(m.id)] and not core:ask("ignoresWeather", A, t) then
      k = k * 50 / math.max(1, tonumber(m.accuracy) or 100)
    end
    return k
  end)
  -- whose evasion a move takes no notice of: it was identified, the user sees through it, or the move does
  local SEES = { KEENEYE = true, MINDSEYE = true, ILLUMINATE = true }
  local THROUGH = { CHIPAWAY = true, SACREDSWORD = true, DARKESTLARIAT = true }
  core:on("ignoreEvasion", function(A, u, t, m)
    local v = A:vol(t)
    if v.foresight or v.miracleEye or THROUGH[letters(m and m.id)] then return true end
    local id = core:ask("ability", A, u)
    if id and SEES[id] then return true end
  end)

  -- ------------------------------------------------------------------ the end of the turn
  core:on("endTurn", function(A)
    local turn = A:turn()
    for _, b in ipairs({ A:battlers() }) do
      if b and A:hp(b) > 0 then
        local v = A:vol(b)
        local w = boundBy(A, b)
        if w and w.turns <= 0 then
          v.bound = nil
          say(A, "%s was freed from %s!", A:name(b), w.name)
        elseif w then
          w.turns = w.turns - 1
          if not core:ask("noIndirect", A, b) then
            local n = A:maxHp(b) / 8
            if core:ask("strongBind", A, w.by) then n = A:maxHp(b) / 6 end
            A:damage(b, math.max(1, math.floor(n)), { text = A:text("%s is hurt by %s!", A:name(b), w.name) })
          end
        end
        if v.telekinesis and v.telekinesis <= turn + 1 then
          v.telekinesis = nil
          say(A, "%s was freed from the telekinesis!", A:name(b))
        end
        if v.embargo and v.embargo <= turn + 1 then
          v.embargo = nil
          say(A, "%s can use items again!", A:name(b))
        end
      end
    end
  end)
end
