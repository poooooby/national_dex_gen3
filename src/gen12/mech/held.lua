-- Held items in battle on Gen 1 / Gen 2, and the moves that use them.
--
-- Red: the held items of data/gen12/held.lua (src/gen12/held_red.lua gives them) do what they do on
-- Gold: berries, Leftovers, King's Rock, Quick Claw, BrightPowder, Scope Lens, Focus Band, the
-- type boosters, the species items, the Berserk Gene, Everstone, the Smoke Ball, the Amulet Coin
-- and the Lucky Egg. Gold runs its own.
--
-- Both: Knock Off, Thief and Covet (Red), Trick, Switcheroo, Bestow, Recycle, Belch, Bug Bite,
-- Pluck, Incinerate, Fling, Natural Gift, Stuff Cheeks, Teatime. A Pokemon's item knocked off is
-- given back to the player's Pokemon after the battle; one stolen or swapped stays where it went.

return function(core, opts)
  local gen = opts.generation
  local function hit(t) t.kind = "hit"; return t end
  local function status(t) t.kind = "status"; return t end
  local function say(A, fmt, ...) A:say(A:text(fmt, ...)) end

  local held = {}
  core.heldItems = held
  for _, row in ipairs(opts.load and opts.load("data/gen12/held.lua") or {}) do held[row.id] = row end
  local function isBerry(id) return id ~= nil and tostring(id):find("BERRY") ~= nil end
  core.isBerry = isBerry

  -- the item, unless Magic Room or Embargo keeps it quiet
  local function itemOf(A, b)
    if A:field().magicRoom or A:vol(b).embargo then return nil end
    if core.hooks.itemSuppressed and core:ask("itemSuppressed", A, b) then return nil end
    return A:item(b)
  end
  local function eat(A, b)
    local id = A:item(b)
    if not id then return nil end
    A:setItem(b, nil)
    local v = A:vol(b)
    v.consumed = id
    if isBerry(id) then
      v.ateBerry = true
      if core.hooks.ateBerry then core:fire("ateBerry", A, b, id) end
    end
    return id
  end
  -- Sticky Hold: a foe's move cannot take the item
  local function locked(A, b) return core.hooks.itemLocked and core:ask("itemLocked", A, b) or false end

  -- Red's prize money doubled once a battle (the Amulet Coin, the Luck Incense; they don't stack):
  -- the payout reads trainer.baseMoney, so the battle's trainer becomes a copy that pays double
  -- (a proxy: the trainer record itself is the game's data and stays as it is)
  function core.doublePrize(A)
    local bt = A.battle
    local tr = bt and bt.trainer
    if type(tr) ~= "table" or bt.__ndxPrizeDoubled then return false end
    bt.__ndxPrizeDoubled = true
    bt.trainer = setmetatable({ baseMoney = (tonumber(tr.baseMoney) or 0) * 2 }, { __index = tr })
    return true
  end

  -- ------------------------------------------------------------------ Red's held items
  if gen == 1 then
    local function row(A, b) local id = itemOf(A, b); return id and held[id], id end
    local CURES = { PAR = "PAR", SLP = "SLP", BRN = "BRN", FRZ = "FRZ", PSN = "PSN" }
    local function tryBerry(A, b)
      local r, id = row(A, b)
      if not r or A:hp(b) <= 0 then return end
      if r.effect == "heal" and A:hp(b) * 2 <= A:maxHp(b) then
        eat(A, b)
        A:heal(b, r.param, { text = A:text("%s restored its HP using its %s!", A:name(b), A:itemName(id)) })
      elseif r.effect == "cure" then
        local s = A:status(b)
        local want = r.param
        local hit = (want == "ALL" and (s or b.confusedTurns)) or (want == "CONFUSION" and b.confusedTurns)
          or (CURES[want] and (s == want or (want == "PSN" and s == "TOX")))
        if hit then
          eat(A, b)
          if want == "CONFUSION" or want == "ALL" then b.confusedTurns = nil end
          if want ~= "CONFUSION" then A:cure(b) end
          say(A, "%s used its %s!", A:name(b), A:itemName(id))
        end
      end
    end
    core:on("damageDealt", function(A, ev) if ev.target then tryBerry(A, ev.target) end end)
    core:on("statusInflicted", function(A, ev) if ev.target then tryBerry(A, ev.target) end end)
    core:on("endTurn", function(A)
      for _, b in ipairs({ A:battlers() }) do
        if b and A:hp(b) > 0 then
          local r, id = row(A, b)
          if r and r.effect == "leftovers" and A:hp(b) < A:maxHp(b) then
            A:heal(b, math.max(1, math.floor(A:maxHp(b) / 16)),
              { text = A:text("%s restored a little HP using its %s!", A:name(b), A:itemName(id)) })
          end
          tryBerry(A, b)
        end
      end
    end)
    -- a move run out of PP: the Mystery Berry
    core:on("moveUsed", function(A, ev)
      local u = ev.user
      local r = u and row(A, u)
      if not (r and r.effect == "pp") then return end
      for _, mv in ipairs(A:moves(u)) do
        if (mv.pp or 1) == 0 then
          local id = eat(A, u)
          mv.pp = r.param
          say(A, "%s restored PP using its %s!", A:name(u), A:itemName(id))
          return
        end
      end
    end)
    core:on("damageMult", function(k, A, u, t, m)
      local r = row(A, u)
      if r and r.effect == "boost" and A:moveType(m) == r.type then k = k * (100 + r.param) / 100 end
      if r and r.effect == "species" then
        local sp = A:species(u)
        for _, s in ipairs(r.species) do
          if s == sp and (r.stat == "attack" and A:category(m) == "physical"
              or r.stat == "spAtk" and A:category(m) == "special") then k = k * 2 end
        end
      end
      local rt = row(A, t)
      if rt and rt.effect == "species" and rt.stat == "defense" then
        for _, s in ipairs(rt.species) do if s == A:species(t) then k = k * 2 / 3 end end
      end
      return k
    end)
    core:on("critStage", function(n, A, b)
      local r = row(A, b)
      if not r then return n end
      if r.effect == "crit" then return n + 1 end
      if r.effect == "species" and r.stat == "crit" then
        for _, s in ipairs(r.species) do if s == A:species(b) then return n + 2 end end
      end
      return n
    end)
    core:on("accuracy", function(A, u, t)
      local r = t and row(A, t)
      if r and r.effect == "evasion" and A:rng(256) < r.param then return false end
    end)
    core:on("damageCap", function(A, u, t, m, dmg)
      local r = row(A, t)
      if r and r.effect == "focusBand" and dmg >= A:hp(t) and A:hp(t) > 1 and A:rng(256) < r.param then
        say(A, "%s hung on using its %s!", A:name(t), A:itemName(A:item(t)))
        return A:hp(t) - 1
      end
    end)
    core:on("damageDealt", function(A, ev)
      local u, t = ev.user, ev.target
      local r = u and row(A, u)
      if r and r.effect == "flinch" and t and A:hp(t) > 0 and A:rng(256) < r.param then A:flinch(t) end
    end)
    core:on("speed", function(s, A, b)
      local r = row(A, b)
      if r and r.effect == "quickClaw" and A:rng(256) < r.param then return s * 1000 end
      return s
    end)
    core:on("switchedIn", function(A, ev)
      local b = ev.battler
      local r = b and row(A, b)
      -- the Amulet Coin: the player's Pokemon sent out holding it doubles a trainer's prize
      if r and r.effect == "money" and A:sideName(b) == "player" then core.doublePrize(A) end
      if r and r.effect == "berserk" then
        eat(A, b)
        A:stages(b, { attack = 2 })
        A:confuse(b, {})
      end
    end)
  end

  -- ------------------------------------------------------------------ the moves that use items
  -- Knock Off: 1.5x against an item, which goes (given back to the player's Pokemon after)
  core:effect("KNOCK_OFF", function(row)
    return hit({
      power = function(A, u, t, m) return A:item(t) and math.floor((m.power or 65) * 3 / 2) or m.power end,
      secondary = function(A, u, t)
        local id = A:item(t)
        if not id or locked(A, t) then return end
        A:setItem(t, nil)
        if A:sideName(t) == "player" then
          local f = A:field()
          f.knocked = f.knocked or {}
          f.knocked[#f.knocked + 1] = { mon = A:mon(t), item = id }
        end
        say(A, "%s knocked off %s's %s!", A:name(u), A:name(t), A:itemName(id))
      end,
    })
  end)
  core:on("battleEnded", function(A)
    for _, k in ipairs(A:field().knocked or {}) do
      if k.mon then
        if A.gen == 1 then
          k.mon.extra = k.mon.extra or {}
          k.mon.extra.national_dex_gen3 = k.mon.extra.national_dex_gen3 or {}
          k.mon.extra.national_dex_gen3.item = k.mon.extra.national_dex_gen3.item or k.item
        else
          k.mon.item = k.mon.item or k.item
        end
      end
    end
    A:field().knocked = nil
  end)
  -- Red: Thief and Covet steal (Gold runs its own Thief)
  core:effect("THIEF", hit({ secondary = function(A, u, t)
    local id = A:item(t)
    if id and not A:item(u) and not locked(A, t) then
      A:setItem(t, nil)
      A:setItem(u, id)
      say(A, "%s stole %s's %s!", A:name(u), A:name(t), A:itemName(id))
    end end }))
  -- swap items (Trick, Switcheroo)
  core:effect("TRICK", status({ aimed = true, run = function(A, u, t)
    local a, b = A:item(u), A:item(t)
    if not a and not b or locked(A, t) then return false end
    A:setItem(u, b)
    A:setItem(t, a)
    say(A, "%s switched items with its target!", A:name(u))
    return true
  end }))
  core:move("BESTOW", status({ aimed = true, run = function(A, u, t)
    local id = A:item(u)
    if not id or A:item(t) then return false end
    A:setItem(u, nil)
    A:setItem(t, id)
    say(A, "%s received %s from %s!", A:name(t), A:itemName(id), A:name(u))
    return true
  end }))
  core:effect("RECYCLE", status({ selfOnly = true, run = function(A, u)
    local v = A:vol(u)
    if not v.consumed or A:item(u) then return false end
    A:setItem(u, v.consumed)
    say(A, "%s found one %s!", A:name(u), A:itemName(v.consumed))
    v.consumed = nil
    return true
  end }))
  core:rule("BELCH", hit({ fail = function(A, u) return not A:vol(u).ateBerry end }))
  -- eat the target's berry (Bug Bite, Pluck), burn it (Incinerate)
  local function stealBerry(burn)
    return hit({ secondary = function(A, u, t)
      local id = A:item(t)
      if not isBerry(id) or locked(A, t) then return end
      A:setItem(t, nil)
      if burn then
        say(A, "%s's %s was burned up!", A:name(t), A:itemName(id))
      else
        say(A, "%s stole and ate its target's %s!", A:name(u), A:itemName(id))
        local r = held[id]
        if r and r.effect == "heal" then A:heal(u, r.param) end
        A:vol(u).ateBerry = true
      end
    end })
  end
  core:rule("BUG_BITE", stealBerry(false))
  core:rule("PLUCK", stealBerry(false))
  core:rule("INCINERATE", stealBerry(true))
  -- throws the item at today's power for it (data/gen12/api/items.lua), with what some bring (an Orb's burn,
  -- King's Rock's flinch), and it is gone, hit or miss. Not one it can't use (Klutz, Embargo, Magic Room), nor one
  -- with no power at all (Mail, a Mega Stone its holder needs)
  local facts
  local function flung(id)
    if not id then return nil end
    if not facts then
      facts = {}
      for _, r in ipairs(opts.load and opts.load("data/gen12/api/items.lua") or {}) do
        if r.id then facts[(r.id:gsub("[^%w]", ""))] = r end
      end
    end
    return facts[(tostring(id):gsub("[^%w]", ""):upper())]
  end
  local function flingPower(id)
    if isBerry(id) then return 10 end
    local r = flung(id)
    if r then return tonumber(r.flingPower) end
    return id and 30 or nil
  end
  local FLING = { burn = "BURN", ["badly-poison"] = "TOXIC", poison = "POISON", paralyze = "PARALYSIS" }
  core:rule("FLING", hit({
    fail = function(A, u)
      local id = itemOf(A, u)
      if not id or not flingPower(id) then return true end
      A:vol(u).flung = id
      A:setItem(u, nil)
      A:vol(u).consumed = id
      say(A, "%s flung its %s!", A:name(u), A:itemName(id))
      return false
    end,
    power = function(A, u) return flingPower(A:vol(u).flung) or 30 end,
    secondary = function(A, u, t)
      local id = A:vol(u).flung
      local r = flung(id)
      local effect = r and r.flingEffect
      if FLING[effect or ""] then A:ailment(t, FLING[effect], { from = u, secondary = true })
      elseif effect == "flinch" then A:flinch(t)
      elseif isBerry(id) then
        local b = held[id]
        if b and b.effect == "heal" then A:heal(t, b.param) end
        A:vol(t).ateBerry = true
      end
    end,
  }))
  core:rule("NATURAL_GIFT", hit({
    fail = function(A, u) return not isBerry(A:item(u)) end,
    power = function() return 80 end,
    after = function(A, u) eat(A, u) end,
  }))
  local function eatOwn(A, b, extra)
    local id = A:item(b)
    if not isBerry(id) then return false end
    eat(A, b)
    say(A, "%s ate its %s!", A:name(b), A:itemName(id))
    local r = held[id]
    if r and r.effect == "heal" then A:heal(b, r.param) end
    if extra then extra() end
    return true
  end
  core:rule("STUFF_CHEEKS", status({ selfOnly = true, run = function(A, u)
    return eatOwn(A, u, function() A:stages(u, { defense = 2 }) end)
  end }))
  core:move("TEATIME", status({ selfOnly = true, run = function(A)
    local any = false
    for _, b in ipairs({ A:battlers() }) do
      if b and eatOwn(A, b) then any = true end
    end
    return any
  end }))
end
