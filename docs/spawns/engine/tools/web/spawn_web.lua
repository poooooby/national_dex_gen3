-- WoobleSpawns in a web page (dev tool, not shipped): the mod's own generator
-- (src/generator.lua, src/rates.lua, ...) run over a game snapshot written by
-- tools/web/export.lua, so a page can show where each Pokemon lives for a
-- seed without the game. Pure Lua that runs on LuaJIT and on Lua 5.4
-- (wasmoon in the browser); tools/web/parity.mjs checks it against the real
-- mod's exports.encounters.
--
--   local Web = makeWeb({ Config, Rng, MapContext, Generator, Rates }, snapshot)
--   local world = Web.build({ seed = "HOENN", mode = "complete",
--                             generations = { 1, ..., 9 }, timeOfDay = "off" })
--   world.encounters(mapId, period)  -- as exports.encounters, LIMITED/COMPLETE/RANDOM only
--   world.where(period)              -- { [speciesId] = { { map, name, method, chance, ... } } }
--
-- It mirrors Runtime.encountersAt (src/runtime.lua) for an active save with
-- no LEGENDARIES: keep the two in step (the parity test fails when they drift).

return function(M, snap)
  local Config, Rng, MapContext, Generator, Rates = M.Config, M.Rng, M.MapContext, M.Generator, M.Rates
  local Web = { snapshot = snap }

  local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
  end

  -- the candidate pool as SpeciesPool.build left it in the game
  local pool = { list = snap.pool, byId = {} }
  local poolGens = {}
  for _, c in ipairs(snap.pool) do
    pool.byId[c.id] = c
    poolGens[c.gen] = true
  end

  -- the adapter's answers, replayed (fresh copies: the game builds new ones per call)
  local world = { generation = snap.generation }
  function world.mapOrder() return copy(snap.mapOrder) end
  function world.mapInfo(id) local m = snap.maps[id]; return m and copy(m.info) or nil end
  function world.tables(id) local m = snap.maps[id]; return copy(m and m.tables or {}) end
  function world.fixedTables(id) local m = snap.maps[id]; return copy(m and m.fixed or {}) end
  function world.hasSpecies(id) return snap.registered[id] == true end
  function world.mapName(id) local m = snap.maps[id]; return m and m.name or tostring(id) end
  -- Gen 2: the cart's own night-only / day-only species (the adapter reads its grass lists)
  if snap.timeOf then
    function world.timeOf(id) return snap.timeOf[id] end
  end

  -- What each table kind is to a player (runtime.lua METHOD / METHOD_ORDER).
  local METHOD = {
    grass = "grass", land = "grass", water = "surf", superRod = "super",
    ["fish.old"] = "old", ["fish.good"] = "good", ["fish.super"] = "super", rocks = "rock",
  }
  local METHOD_ORDER = { grass = 1, cave = 1, surf = 2, old = 3, good = 4, super = 5, rock = 6 }
  local TIME_ORDER = { MORN = 1, DAY = 2, NITE = 3 }

  -- a look (Rotom's appliances) counts as its base species
  local lookBase = {}
  for _, c in ipairs(pool.list) do
    for _, v in ipairs(c.variants or {}) do lookBase[v] = c.id end
  end

  -- GENERATIONS: the picked generations that have species (Runtime.registeredGenerations)
  local function genSet(picked)
    local set = {}
    for _, g in ipairs(picked or {}) do
      if poolGens[g] then set[g] = true end
    end
    return Config.genSet(set)
  end
  Web.genSet = genSet

  -- settings: { seed, mode = "seeded" | "complete" | "randomized", generations = { n, ... },
  --             timeOfDay = "off" | "prefer" | "strict" } -> a built world, or nil
  function Web.build(settings)
    local seed = Config.normalizeSeed(settings.seed)
    if not seed then return nil, "no seed" end
    seed = seed:sub(1, Config.SEED_MAX_LEN)
    local mode = Config.FIXED_MODES[settings.mode] and settings.mode or "complete"
    local gs = genSet(settings.generations)
    if not gs then return nil, "no generation with Pokemon" end
    local tod = settings.timeOfDay
    if tod ~= "prefer" and tod ~= "strict" then tod = "off" end
    local ctx = {
      world = world, pool = pool, seed = seed, maxGen = gs.key, gens = gs.has,
      config = Config.SpawnConfig, dataVersion = snap.dataVersion,
      MapContext = MapContext, Rng = Rng,
      selection = Config.SpawnConfig.selection[mode],
      timeOfDay = tod ~= "off" and tod or nil,
    }
    local build = Config.POOLED_MODES[mode] and Generator.buildAtlas or Generator.buildAll
    local tables = build(ctx)

    local B = { seed = seed, mode = mode, generations = gs.list, timeOfDay = tod }

    local function checked(def)
      if type(def) ~= "table" or type(def.slots) ~= "table" then return nil end
      for _, slot in ipairs(def.slots) do
        if not world.hasSpecies(slot.species) then return nil end
      end
      return def
    end
    local function generated(mapId, kind, period)
      local entry = tables[mapId]
      if not entry then return nil end
      local def = period == "night" and entry.night and entry.night[kind] or entry[kind]
      return checked(def)
    end
    local function poolsOf(mapId, kind)
      if not Config.POOLED_MODES[mode] then return nil end
      local entry = tables[mapId]
      return entry and entry.pools and entry.pools[kind] or nil
    end
    local function todWeight(id, period)
      local rules = Config.SpawnConfig.time_of_day
      local c = pool.byId[id] or pool.byId[lookBase[id]]
      if not (c and c.tod) or c.tod == period then return rules.off_hours end
      if c.todOnly and tod == "strict" then return 0 end
      return 1
    end
    local baseOf = function(id) return lookBase[id] end
    local floor = Config.SpawnConfig.complete and Config.SpawnConfig.complete.min_share

    -- Runtime.encountersAt for one map. period: "day" | "night" (TIME OF DAY on)
    function B.encounters(mapId, period)
      if tod == "off" then period = nil
      elseif period ~= "night" then period = "day" end
      local out = { mapId = mapId, name = world.mapName(mapId), mode = mode, period = period,
                    sections = {} }
      local function push(entry, def, pools, weightOf, time, indices, spareOf)
        local mons = Rates.section({ slots = def.slots, weights = entry.weights, indices = indices,
                                     pools = pools, weightOf = weightOf, floor = floor,
                                     spareOf = spareOf, baseOf = baseOf })
        if #mons == 0 then return end
        local method = METHOD[entry.kind] or entry.kind
        if method == "grass" and entry.terrain == "cave" then method = "cave" end
        out.sections[#out.sections + 1] = { method = method, kind = entry.kind, time = time,
                                            rate = def.rate, mons = mons }
      end
      local dry = snap.maps[mapId] and snap.maps[mapId].noWater
      for _, entry in ipairs(world.tables(mapId)) do
        local kind = entry.kind
        -- Gen 2's rods on a map without water are not fishable there (world.hasWater)
        if dry and (kind == "fish.good" or kind == "fish.super") then goto continue end
        local def = generated(mapId, kind, period)
        local pools = def and poolsOf(mapId, kind) or nil
        def = def or entry.def
        if entry.times then
          for _, time in ipairs({ "MORN", "DAY", "NITE" }) do
            local indices = {}
            for i, t in ipairs(entry.times) do
              if t == time then indices[#indices + 1] = i end
            end
            local p = tod ~= "off" and (time == "NITE" and "night" or "day") or nil
            local weightOf = pools and p and function(id) return todWeight(id, p) end or nil
            push(entry, def, pools, weightOf, time, indices)
          end
        else
          local weightOf = pools and period and function(id) return todWeight(id, period) end or nil
          local spareOf
          if weightOf then
            local otherDef = generated(mapId, kind, period == "night" and "day" or "night")
            spareOf = function(i) return otherDef and otherDef.slots[i] and otherDef.slots[i].species end
          end
          push(entry, def, pools, weightOf, nil, nil, spareOf)
        end
        ::continue::
      end
      for _, entry in ipairs(world.fixedTables(mapId)) do push(entry, entry.def, nil, nil, nil, nil) end
      table.sort(out.sections, function(a, b)
        local oa, ob = METHOD_ORDER[a.method] or 9, METHOD_ORDER[b.method] or 9
        if oa ~= ob then return oa < ob end
        return (TIME_ORDER[a.time or ""] or 0) < (TIME_ORDER[b.time or ""] or 0)
      end)
      return out
    end

    -- Every map with wild Pokemon, in the snapshot's display order.
    function B.maps()
      return copy(snap.mapList or snap.mapOrder)
    end

    -- species id -> every place it is met: { map, name, method, time?, chance, minLevel, maxLevel }
    -- (a look is listed under its base species, as the Pokedex shows one entry)
    function B.where(period)
      local out = {}
      for _, mapId in ipairs(B.maps()) do
        local enc = B.encounters(mapId, period)
        for _, sec in ipairs(enc.sections) do
          for _, m in ipairs(sec.mons) do
            local id = lookBase[m.id] or m.id
            out[id] = out[id] or {}
            table.insert(out[id], { map = mapId, name = enc.name, method = sec.method, time = sec.time,
                                    chance = m.chance, minLevel = m.minLevel, maxLevel = m.maxLevel })
          end
        end
      end
      for _, list in pairs(out) do
        table.sort(list, function(a, b)
          if a.chance ~= b.chance then return a.chance > b.chance end
          if a.name ~= b.name then return a.name < b.name end
          return (METHOD_ORDER[a.method] or 9) < (METHOD_ORDER[b.method] or 9)
        end)
      end
      return out
    end

    return B
  end

  -- The parity test's text form of a built world: one line per Pokemon per
  -- section per map (tools/web/export.lua writes the game's own the same way).
  function Web.lines(B, period, prefix)
    local out = {}
    for _, mapId in ipairs(B.maps()) do
      local enc = B.encounters(mapId, period)
      for _, sec in ipairs(enc.sections) do
        for _, m in ipairs(sec.mons) do
          out[#out + 1] = table.concat({ prefix or "", mapId, sec.method, sec.time or "-", m.id,
            string.format("%.6f", m.chance), string.format("%d", m.minLevel or 0),
            string.format("%d", m.maxLevel or 0) }, "|")
        end
      end
    end
    return out
  end

  return Web
end
