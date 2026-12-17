-- The battle gimmicks' share of the Gen 1/2 mechanics layer (src/gen12/mech/core.lua): a family
-- like the others, loaded before the newer moves are registered so the Z-Moves and Tera Blast
-- become real moves (data/gen12/moves.lua `mech = { rule = "Z_MOVE" | "TERA_BLAST" }`).
--
-- What a battle's gimmicks did lives on the battle: battle.__ndxGim (src/gen12/gimmicks/battle.lua)
--   z     = { mon, power }            the Z-Move running this turn (its power from the base move)
--   tera  = { [mon] = "FIRE" | ... }  who has Terastallized, into what
--   own   = { [mon] = { types } }     their own types (STAB still counts them)
--   stellar = { [mon] = { [type] = true } }  the Stellar boosts spent
--
-- Z-Moves break through Protect for a quarter of the damage. A Terastallized Pokemon's STAB is
-- Scarlet / Violet's (src/gimmicks/core.lua Core.stab): the game's own 1.5 is put right by a
-- damageMult fold; its Tera Type's weaker moves hit at 60 power at least.
return function(core, opts)
  local Core = opts.load and opts.load("src/gimmicks/core.lua")
  if type(Core) ~= "table" then return end

  -- the Z-Moves' ids (data/gimmicks.lua zmoves), for Protect
  local data = opts.load("data/gimmicks.lua")
  -- the forms whose one ability no Ability Patch changes (src/gen12/mech/abilities.lua rawAbility)
  core.fixedForms = core.fixedForms or {}
  if type(data) == "table" then
    for _, r in ipairs(data.megas or {}) do if r.form then core.fixedForms[r.form] = true end end
    for _, r in ipairs(data.primals or {}) do if r.form then core.fixedForms[r.form] = true end end
    if type(data.ultra) == "table" and data.ultra.form then core.fixedForms[data.ultra.form] = true end
    for _, f in pairs(type(data.tera) == "table" and data.tera.forms or {}) do core.fixedForms[f] = true end
  end
  core.zIds = core.zIds or {}
  for _, z in ipairs(type(data) == "table" and data.zmoves or {}) do
    if z.id then core.zIds[z.id] = true end
  end

  local function gim(A) return A and A.battle and rawget(A.battle, "__ndxGim") or nil end
  local function teraOf(A, b)
    local g = gim(A)
    return g and g.tera and g.tera[A:mon(b)] or nil
  end
  local function isZ(m) return type(m) == "table" and m.id ~= nil and core.zIds ~= nil and core.zIds[m.id] == true end
  local function protectedNow(A, t)
    local v = A:vol(t)
    if v and v.protect == A:turn() then return true end
    local aside = A:field().__ndxAside
    return aside ~= nil and aside.protect == true and aside.target == t
  end

  -- ------------------------------------------------------------------ Z-Moves
  core:rule("Z_MOVE", {
    kind = "hit", sureHit = true, ignoresProtect = true,
    power = function(A, u)
      local g = gim(A)
      local z = g and g.z
      return (z and z.mon == A:mon(u) and z.power) or 100
    end,
    mult = function(A, u, t)
      if protectedNow(A, t) then
        local g = gim(A)
        if g then g.zThrough = t end
        return 0.25
      end
      return 1
    end,
    after = function(A, u, t)
      local g = gim(A)
      if g and g.zThrough == t then
        g.zThrough = nil
        A:say(A:text("%s couldn't fully protect itself and got hurt!", A:name(t)))
      end
    end,
  })
  core:on("bypassProtect", function(A, u, t, m)
    if isZ(m) then return true end
    return nil
  end)

  -- ------------------------------------------------------------------ Terastallization
  core:rule("TERA_BLAST", function(row)
    return {
      kind = "hit",
      power = function(A, u, t, m)
        local tera = teraOf(A, u)
        if tera == "STELLAR" then return 100 end
        return (m and m.power) or row.power or 80
      end,
      after = function(A, u)
        if teraOf(A, u) == "STELLAR" and A:hp(u) > 0 then A:stages(u, { attack = -1, spAtk = -1 }) end
      end,
    }
  end)
  core:on("moveType", function(A, u, m)
    if type(m) ~= "table" or m.id ~= "TERA_BLAST" then return nil end
    local tera = teraOf(A, u)
    if tera and tera ~= "STELLAR" then return tera end
    return nil
  end)

  local function moveTypeOf(A, u, m)
    local t = core.hooks.moveType and core:ask("moveType", A, u, m)
    return t or A:moveType(m)
  end
  local function contains(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
  end
  core:on("damageMult", function(k, A, u, t, m)
    local tera = teraOf(A, u)
    if not tera or type(m) ~= "table" then return nil end
    local g = gim(A)
    local mon = A:mon(u)
    local own = g.own and g.own[mon] or {}
    local mt = moveTypeOf(A, u, m)
    if mt == "BIRD" then mt = "FLYING" end
    -- what the game gave (its 1.5 for a type the battler has now: the Tera Type, or the own ones
    -- for Stellar, whose types stay)
    local now = {}
    for i, x in ipairs(A:types(u) or {}) do now[i] = tostring(x):gsub("_TYPE$", "") end
    local given = contains(now, mt) and 1.5 or 1
    local spent = g.stellar and g.stellar[mon]
    local want = Core.stab(mt, { types = own, tera = tera, stellarFresh = tera == "STELLAR" and not (spent and spent[mt]) })
    if tera == "STELLAR" and want > 1 and m.id ~= "TERA_BLAST" then
      g.stellar = g.stellar or setmetatable({}, { __mode = "k" })
      g.stellar[mon] = g.stellar[mon] or {}
      g.stellarPending = { mon = mon, t = mt }
    end
    local r = k * want / given
    -- the Tera Type's weaker moves: 60 power at least
    local p = tonumber(m.power) or 0
    if mt == tera and Core.teraPower(p, mt, tera, { priority = m.priority }) > p and p > 1 then
      r = r * 60 / p
    end
    return r
  end)
  -- a Stellar boost is spent once the move has hit
  core:on("afterMove", function(A)
    local g = gim(A)
    local p = g and g.stellarPending
    if p then
      g.stellarPending = nil
      if g.stellar and g.stellar[p.mon] then g.stellar[p.mon][p.t] = true end
    end
    return nil
  end)
end
