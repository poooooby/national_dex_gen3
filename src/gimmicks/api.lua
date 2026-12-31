-- exports.gimmicks: Mega Evolution, Primal Reversion, Ultra Burst, Z-Moves and Terastallization
-- for other mods (a trainer mod giving a Pokemon a Tera Type, a prize screen naming its Mega).
-- Engine-free: main.lua (Gen 3) and src/gen12/main.lua (Red to Crystal) hand it their host.
--
--   Api.new(host) -> the export table. host:
--     core()          -> the rules (src/gimmicks/core.lua's instance) or nil while the game isn't up
--     subject(mon)    -> what the core's host takes for a party Pokemon (Gen 3: a battler-like
--                        { species, mon }; Red to Crystal: the Pokemon itself)
--     teraTypeOf(mon) -> its Tera Type now ("FIRE"), the game's own answer
--     facts(move)     -> a game move's { type, category, power } or nil
--     moveId(num)     -> a Z-Move's game move id from its National number, or nil
--     data            -> data/gimmicks.lua
--     bag             -> the mod's bag key on mon.extra ("national_dex_gen3")
--     foeAllowed(kind) -> whether trainers may use `kind` now (version 2)
--     setPlanner(fn)  -> takes the trainer planner (version 2)
--     changed(b, mon) -> what a Pokemon in battle has become (version 3)
--     setTera(mon, t) -> done, where a Pokemon has no `extra` of its own (the DS games)
--
-- Every function answers what its line says, or its default when the call fails (a bad argument,
-- a game not up yet): it never throws into the caller's code. Returns are copies.
local Api = {}

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

local function guarded(fn, default)
  return function(...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return default
  end
end

function Api.new(host)
  local data = host.data or {}
  local tera = data.tera or {}
  local teraTypes = {}
  for _, t in ipairs(tera.types or {}) do teraTypes[t] = true end
  local bagKey = host.bag or "national_dex_gen3"

  local function core() return host.core and host.core() or nil end
  local function subject(mon)
    if type(mon) ~= "table" then return nil end
    return host.subject and host.subject(mon) or mon
  end

  -- the form a row leads to, or nil
  local function form(fn)
    return function(mon)
      local c, s = core(), subject(mon)
      if not (c and s) then return nil end
      local row = c[fn](c, s)
      return row and row.form or nil
    end
  end

  -- version 2: trainers (foeAllowed, setTrainerPlanner, megaStonesFor, zCrystalFor)
  -- version 3: each of the player's places on the field has its own set, nothing follows a Mega Evolution
  -- or a Terastallization, and Galar Rising's Dynamax (its dynamaxButton api 2) is on the same button
  local api = { version = 3 }

  -- changed(battle, battler) -> "mega" | "ultra" | "primal" | "tera", what this Pokemon has become this
  -- battle, or nil. battle and battler: the engine's own (Gen 3: st and b; the DS games: the battle and
  -- the Pokemon fighting in it).
  api.changed = guarded(function(battle, b)
    if type(battle) ~= "table" or type(b) ~= "table" or not host.changed then return nil end
    return (host.changed(battle, b))
  end, nil)

  -- teraType(mon) -> "FIRE" | ... | "STELLAR": its saved one (a Tera Shard's, or setTeraType's),
  -- Ogerpon's and Terapagos's own, else one of its types picked by its personality (Red to
  -- Crystal: its DVs). Nothing is written by asking.
  api.teraType = guarded(function(mon)
    if type(mon) ~= "table" then return nil end
    return host.teraTypeOf and host.teraTypeOf(mon) or nil
  end, nil)

  -- setTeraType(mon, t) -> true, or false and why: "type" (not one of the 19), "forced" (Ogerpon,
  -- Terapagos: theirs never changes), "egg". Kept on the Pokemon (mon.extra.<bag>.teraType: saved
  -- with it, as a Tera Shard's). t = nil puts it back to its own pick.
  api.setTeraType = guarded(function(mon, t)
    if type(mon) ~= "table" then return false, "egg" end
    if mon.isEgg == true or mon.egg == true then return false, "egg" end
    if t ~= nil and not teraTypes[t] then return false, "type" end
    local c, s = core(), subject(mon)
    local id = c and s and c.host.formId and c.host.formId(s)
    local base = id and c.host.baseId and c.host.baseId(id) or id
    if tera.forced and ((id and tera.forced[id]) or (base and tera.forced[base])) then return false, "forced" end
    if host.setTera then return host.setTera(mon, t) == true end
    if type(mon.extra) ~= "table" then
      if t == nil then return true end
      mon.extra = {}
    end
    local x = mon.extra[bagKey]
    if type(x) ~= "table" then
      if t == nil then return true end
      x = {}
      mon.extra[bagKey] = x
    end
    x.teraType = t
    return true
  end, false)

  -- megaFormOf(mon) -> "CHARIZARD_MEGA_X" | nil: the Mega Evolution its held stone (Rayquaza:
  -- Dragon Ascent) allows now
  api.megaFormOf = guarded(form("mega"), nil)
  -- primalFormOf(mon) -> "GROUDON_PRIMAL" | nil: holding its orb, it reverts as it comes in
  api.primalFormOf = guarded(form("primal"), nil)
  -- ultraFormOf(mon) -> "NECROZMA_ULTRA" | nil: Dusk Mane / Dawn Wings holding Ultranecrozium Z
  api.ultraFormOf = guarded(form("ultra"), nil)

  -- zMoveFor(mon, move) -> { id, name, type, category, power, crystal, signature, moveId } | nil:
  -- the Z-Move a game move (its id in this game) becomes with the Z-Crystal held. A status move
  -- stays itself: { status = true, crystal, type }.
  api.zMoveFor = guarded(function(mon, move)
    local c, s = core(), subject(mon)
    if not (c and s and host.facts) then return nil end
    local info = host.facts(move)
    if not info then return nil end
    local z = c:zMove(s, move, info)
    if not z then return nil end
    if z.category == "status" then return { status = true, crystal = z.crystal, type = z.type } end
    return { id = z.id, name = z.name, type = z.type, category = z.category, power = z.power,
             crystal = z.crystal, signature = z.signature == true,
             moveId = host.moveId and host.moveId(z.num) or nil }
  end, nil)

  -- items() -> { { id, kind, index, name, type, base, form }, ... }: the key items ("key"), Mega
  -- Stones ("megaStone"), orbs ("orb"), Z-Crystals ("zCrystal") and Tera Shards ("teraShard")
  local stoneOf = {}
  for _, m in ipairs(data.megas or {}) do
    if m.stone then stoneOf[m.stone] = stoneOf[m.stone] or { base = m.base, form = m.form } end
  end
  for _, p in ipairs(data.primals or {}) do
    if p.orb then stoneOf[p.orb] = { base = p.base, form = p.form } end
  end
  api.items = guarded(function()
    local out = {}
    for _, it in ipairs(data.items or {}) do
      local s = stoneOf[it.id]
      out[#out + 1] = { id = it.id, kind = it.kind, index = it.index, name = it.name, type = it.type,
                        base = s and s.base or nil, form = s and s.form or nil }
    end
    return out
  end, {})

  -- keyItems -> { mega = "MEGA_RING", z = "Z_RING", tera = "TERA_ORB" } and keyBadges ->
  -- { MEGA_RING = 2, Z_RING = 4, TERA_ORB = 6 }: the Gym Badges that hand each over
  local Core = host.Core or {}
  api.keyItems = { mega = (Core.KEY or {}).mega, z = (Core.KEY or {}).z, tera = (Core.KEY or {}).tera }
  api.keyBadges = copy(Core.KEY_BADGES or {})

  -- ---------------------------------------------------------------- trainers (version 2)
  -- A trainer mod gives a boss's Pokemon one change a battle. Rules it can count on:
  --   * one change for the foe's side a battle, on one Pokemon (the plan's), never two;
  --   * never before the player could: `kind`'s option on and the player owns its key item (the
  --     Mega Ring, Z-Ring or Tera Orb); never in a link battle or the Battle Frontier;
  --   * a Mega Evolution needs its stone held, a Z-Move its Z-Crystal held (megaStonesFor /
  --     zCrystalFor name them; the trainer mod hands them over); Terastallization needs nothing.

  -- foeAllowed(kind) -> bool: "mega" | "z" | "tera" may be planned now (ask while building a team,
  -- so no stone is handed out uselessly)
  api.foeAllowed = guarded(function(kind)
    return host.foeAllowed ~= nil and host.foeAllowed(kind) == true
  end, false)

  -- setTrainerPlanner(fn) -> true | false: one planner (the last one set; nil takes it away).
  -- WoobleDex asks it once a trainer battle, as it starts:
  --   fn(battle) -> { slot = the Pokemon's party index (1-6), kind = "mega" | "z" | "tera",
  --                   teraType = "FIRE" | ... | "STELLAR" (tera; else the Pokemon's own) } | nil
  --   battle (Gen 3) = { trainerId, trainerIdB, className, name, double }
  --   battle (Red to Crystal) = { trainerClass, trainerId, className, double = false }
  -- The foe uses it as soon as that Pokemon is out and attacks (a Z-Move: the first turn its
  -- chosen move has a damaging Z-Move the target isn't immune to). Errors are logged and ignored.
  api.setTrainerPlanner = guarded(function(fn)
    if not host.setPlanner or (fn ~= nil and type(fn) ~= "function") then return false end
    host.setPlanner(fn)
    return true
  end, false)

  -- megaStonesFor(speciesId) -> { { stone = "VENUSAURITE", form = "VENUSAUR_MEGA" }, ... }: the
  -- species' Mega Evolutions by stone ({} for none; Rayquaza's needs Dragon Ascent: { move = 620 })
  api.megaStonesFor = guarded(function(id)
    local out = {}
    for _, m in ipairs(data.megas or {}) do
      if m.base == id then
        out[#out + 1] = { stone = m.stone, form = m.form, move = m.move, gender = m.gender }
      end
    end
    return out
  end, {})

  -- zCrystalFor(type) -> "FIRIUM_Z" | nil: the type's own Z-Crystal (any damaging move of that type)
  api.zCrystalFor = guarded(function(t)
    for _, it in ipairs(data.items or {}) do
      if it.kind == "zCrystal" and it.type == t and not it.move then return it.id end
    end
    return nil
  end, nil)
  return api
end

return Api
