-- Full redistribution of the runtime's wild tables.
--
-- Every map keeps its original encounter STRUCTURE exactly -- rate, slot
-- count, per-slot level, odds ladder (`buckets`), Super Rod group size --
-- and only the species in each slot is re-picked from the allowed pool.
-- Slots that held the same species form one ROLE, so a table's shape (one
-- common species across four slots, a rare one in the last) survives the
-- redistribution rather than dissolving into ten unrelated picks.
--
-- Deterministic: the same seed, generation cap and data version produce the
-- same tables, and every map is generated in the game's own map order in one
-- pass, so the rolling history (recent species/families) never depends on
-- the order the player happens to visit maps in.
--
-- Legendary, mythical and Ultra Beast species are a hard eligibility rule -- never a
-- score, never relaxed when a pool is thin (contract section 9).

local Generator = {}

local RARITY_RANK = { c = 1, u = 2, r = 3, v = 4 }

-- Floors of one place ("MT_MOON_1F", "MT_MOON_B2F") are one area: they do
-- not penalize each other's species as "recently seen", and reusing a
-- species across them reads as one cave rather than as repetition.
local function areaOf(mapId)
  return (tostring(mapId):gsub("_B?%d+F$", ""))
end

local function copySlot(slot)
  -- maxLevel: Gen 3 slots roll a level range (level = its minimum)
  return { level = slot.level, species = slot.species, maxLevel = slot.maxLevel }
end

local function copyList(list)
  local out = {}
  for i, v in ipairs(list or {}) do out[i] = v end
  return out
end

local function rarityForShare(share)
  if share >= 0.20 then return "c" end
  if share >= 0.10 then return "u" end
  if share >= 0.04 then return "r" end
  return "v"
end

-- Group slots by their vanilla species, heaviest role first.
-- `times[i]` (Gen 2 grass only) is the time of day slot i belongs to;
-- a role then knows whether it is a night-only or a day-only role.
local function buildRoles(slots, weights, times)
  local roles, bySpecies, total = {}, {}, 0
  for i, slot in ipairs(slots) do
    if type(slot) == "table" and type(slot.species) == "string" then
      local role = bySpecies[slot.species]
      if not role then
        role = { species = slot.species, slots = {}, first = i, weight = 0,
                 minLevel = slot.level, maxLevel = slot.level }
        bySpecies[slot.species] = role
        roles[#roles + 1] = role
      end
      if times and times[i] then
        role.times = role.times or {}
        role.times[times[i]] = true
      end
      role.slots[#role.slots + 1] = i
      role.weight = role.weight + (weights[i] or 0)
      role.minLevel = math.min(role.minLevel, slot.level)
      role.maxLevel = math.max(role.maxLevel, slot.maxLevel or slot.level)
      total = total + (weights[i] or 0)
    end
  end
  -- A table whose every slot held one species (Sootopolis' and Route 19's surf: all Magikarp
  -- or all Tentacool) would be one role, so one species however it is drawn. Each slot is a
  -- role of its own instead, keeping the cart's odds per slot, so these tables vary like any
  -- other.
  -- A Gen 2 grass table holds morning, day and night (`times`), and a role there spans all
  -- three: the nth slot of each time shares one role, so a species stays out all day as the
  -- cart's own do.
  if #roles == 1 and #roles[1].slots > 1 then
    local only = roles[1]
    roles = {}
    local byKey, nth = {}, {}
    for _, i in ipairs(only.slots) do
      local slot = slots[i]
      local key = i
      if times and times[i] then
        nth[times[i]] = (nth[times[i]] or 0) + 1
        key = "n" .. nth[times[i]]
      end
      local role = byKey[key]
      if not role then
        role = { species = only.species, slots = {}, first = i, weight = 0,
                 minLevel = slot.level, maxLevel = slot.maxLevel or slot.level }
        byKey[key] = role
        roles[#roles + 1] = role
      end
      role.slots[#role.slots + 1] = i
      role.weight = role.weight + (weights[i] or 0)
      role.minLevel = math.min(role.minLevel, slot.level)
      role.maxLevel = math.max(role.maxLevel, slot.maxLevel or slot.level)
      if times and times[i] then
        role.times = role.times or {}
        role.times[times[i]] = true
      end
    end
  end
  for _, role in ipairs(roles) do
    -- the role's share of the table's odds (COMPLETE sizes its pool by it)
    role.share = total > 0 and role.weight / total or 0
    role.rarity = rarityForShare(role.share)
    if role.times then
      role.nightOnly = role.times.NITE and not (role.times.MORN or role.times.DAY)
      role.dayOnly = not role.times.NITE
    end
  end
  table.sort(roles, function(a, b)
    if a.weight ~= b.weight then return a.weight > b.weight end
    return a.first < b.first
  end)
  return roles
end

-- -------------------------------------------------------------- filtering

-- Habitat tags that say nothing about a place: nearly every species has been
-- met on some route, so sharing one is a weak hint, not a fit.
local GENERIC_HABITATS = { route = true, general = true }
-- Tags that make a map a PLACE (a cave, a forest, a tower, a beach) rather
-- than an ordinary route: such a map, or one with a theme type (GHOST in a
-- tower, ELECTRIC in a power plant), draws its strict tier from species that
-- share one of these or a theme type.
local THEME_HABITATS = { cave = true, forest = true, ruins = true, snow = true,
                         desert = true, mountain = true, water = true, coast = true }

local function themed(env)
  if next(env.mapTypes or {}) then return true end
  for h in pairs(env.habitats or {}) do
    if THEME_HABITATS[h] then return true end
  end
  return false
end

local function fitsTheme(c, env)
  for t in pairs(c.types) do
    if env.mapTypes[t] then return true end
  end
  for h in pairs(c.habitats) do
    if THEME_HABITATS[h] and env.habitats[h] then return true end
  end
  return false
end

local function terrainOk(c, terrain, relaxed)
  local t = c.terrains
  if terrain == "water" or terrain == "fish" then
    return t.water or t.fish or c.types.WATER or false
  end
  if terrain == "cave" then
    return t.cave or t.grass or relaxed or false
  end
  -- grass: a species only ever found on/in water does not walk the grass
  return t.grass or t.cave or (relaxed and not (t.water or t.fish)) or false
end

-- The lowest level a candidate counts as appearing at. A first-stage,
-- low-base-stat species ("plausible basic", SpawnConfig.plausible_basic) is
-- treated as available from `floor_level` even when its observed wild levels
-- start later: most modern species are only met at higher levels by game
-- design, so the observed data alone leaves an early slot with a couple of
-- dozen candidates. Only the LOWER bound moves; `hi` is never raised.
local function effectiveLo(c, rule)
  if rule and c.basic and c.bst <= rule.max_bst and c.lo > rule.floor_level then
    return rule.floor_level
  end
  return c.lo
end

local function levelDistance(c, role, rule)
  local lo = effectiveLo(c, rule)
  if lo <= role.maxLevel and c.hi >= role.minLevel then return 0 end
  if lo > role.maxLevel then return lo - role.maxLevel end
  return role.minLevel - c.hi
end

local function underleveled(c, role, tolerance)
  return c.evolveLevel ~= nil and role.maxLevel < c.evolveLevel - tolerance
end

-- TIME OF DAY SPAWNS: the periods a pick for this role is shown in. Gen 2
-- grass knows each slot's time; a day or night pass (env.period) shows its own;
-- a COMPLETE pool member (`pooled`) is drawn whenever its seat is rolled, by
-- day and at night.
local function periodsOf(env, role, pooled)
  if role.times then
    return (role.times.MORN or role.times.DAY) and true or false, role.times.NITE == true
  end
  if pooled or not env.period then return true, true end
  return env.period == "day", env.period == "night"
end

-- STRICT: a species that only comes out by day (or at night) is never shown at
-- the other time. A primary must suit every period it is shown in, a pool
-- member some period its seat is rolled in (the runtime skips it at the
-- other). Always true while the option is OFF (env.tod nil).
local function strictOk(c, env, role, pooled)
  if env.tod ~= "strict" or not c.todOnly then return true end
  local day, night = periodsOf(env, role, pooled)
  if pooled then return (c.tod == "day" and day) or (c.tod == "night" and night) or false end
  if c.tod == "day" then return not night end
  return not day
end

-- tier 1: terrain + plausible level (+ the place's theme on a themed map);
-- tier 2: terrain; tier 3: anything non-special under the cap. Special
-- species are never eligible at any tier, nor (STRICT) one out at the wrong
-- time.
local function eligible(c, env, role, tier, pooled)
  if c.special then return false end
  if not env.gens[c.gen] then return false end
  -- COMPLETE (selection.small_role_first_stage): a role too small to give
  -- anyone `complete.min_share` (a 1% slot) holds a first stage, which also
  -- gets a bigger seat elsewhere; an evolved species there would be seen that
  -- rarely and nowhere else
  if not pooled and (c.stage or 1) > 1 and env.selection and env.selection.small_role_first_stage then
    local minShare = env.config.complete and env.config.complete.min_share
    if minShare and (role.share or 1) * 100 < minShare then return false end
  end
  if not strictOk(c, env, role, pooled) then return false end
  if tier >= 3 then return true end
  if not terrainOk(c, env.terrain, tier >= 2) then return false end
  if tier >= 2 then return true end
  if env.themed and not fitsTheme(c, env) then return false end
  return levelDistance(c, role, env.config.plausible_basic) <= env.config.strict_level_distance
    and not underleveled(c, role, env.config.evolve_tolerance)
end

-- ---------------------------------------------------------------- scoring

-- `labelled` builds the reason/penalty lists; it is only asked for the
-- winning candidate, because scoring ~1000 candidates per role with a label
-- list each would be most of the generator's cost. `pooled` scores a COMPLETE
-- pool member, which is drawn by day and at night alike.
local function score(c, role, env, labelled, pooled)
  local W = env.config.scoring
  local total = 0
  local reasons, penalties
  if labelled then reasons, penalties = {}, {} end
  local function add(value, label)
    if value == 0 then return end
    total = total + value
    if not labelled then return end
    if value > 0 then reasons[#reasons + 1] = label
    else penalties[#penalties + 1] = label end
  end

  local rule = env.config.plausible_basic
  local dist = levelDistance(c, role, rule)
  if dist == 0 then
    add(W.level_overlap, "level_overlap")
  else
    add(dist * W.level_distance, "level_distance")
  end
  -- fitting only through the basic's lowered floor: observed data wins a
  -- close call, the same way an estimated profile does
  if rule and levelDistance(c, role) > dist then
    add(rule.penalty, "plausible_basic")
  end
  local mid = (role.minLevel + role.maxLevel) / 2
  add(math.abs(c.typ - mid) * W.typical_distance, "typical_level_gap")
  if underleveled(c, role, env.config.evolve_tolerance) then
    add(W.underleveled, "below_evolve_level")
  elseif c.evolves and role.minLevel > c.hi + 15 then
    add(W.overleveled, "overleveled_base_form")
  end

  if c.terrains[env.terrain] then
    add(W.terrain_match, "terrain_match")
  elseif env.terrain == "cave" and c.terrains.grass then
    add(W.terrain_partial, "terrain_partial")
  end

  local shared, generic = 0, false
  for h in pairs(c.habitats) do
    if env.habitats[h] then
      if GENERIC_HABITATS[h] then generic = true else shared = shared + 1 end
    end
  end
  if shared > 0 then
    add(W.habitat_match + (shared - 1) * W.habitat_extra, "habitat_match")
  elseif generic then
    add(W.habitat_generic, "habitat_generic")
  end

  local vanilla = env.pool.byId[role.species]
  if vanilla then
    local same = 0
    for t in pairs(c.types) do
      if vanilla.types[t] then same = same + 1 end
    end
    if same > 0 then add(math.min(same, 2) * W.type_match, "type_match") end
    -- LIMITED (SpawnConfig.selection.seeded.resemble): a replacement that
    -- shares the replaced species' types keeps the original table's character
    local resemble = env.selection and env.selection.resemble
    if resemble and same > 0 then add(math.min(same, 2) * resemble, "resembles_replaced") end
  end
  for t in pairs(c.types) do
    if env.mapTypes[t] then
      add(W.map_type, "map_type")
      break
    end
  end

  -- Gen 2 day/night: the game's own tables say which species only come out
  -- at night (or never do); keep them on the matching side of the clock.
  -- TIME OF DAY SPAWNS reads the day/night data instead (the cart's own habit
  -- where the data has no call; species_pool.lua).
  if (role.nightOnly or role.dayOnly) and (env.tod or env.timeOf) then
    local habit
    if env.tod then habit = c.tod else habit = env.timeOf(c.id) end
    if (role.nightOnly and habit == "day") or (role.dayOnly and habit == "night") then
      add(W.time_mismatch, "wrong_time_of_day")
    elseif role.nightOnly and (habit == "night" or c.types.GHOST or c.types.DARK) then
      add(W.time_match, "time_of_day_match")
    end
  end
  -- TIME OF DAY SPAWNS: a day or night roster favours what is out at its time,
  -- and the night roster keeps a role's day species when it is no day one
  if env.tod and env.period and not pooled then
    if c.tod == env.period then
      add(W.tod_match, "time_of_day_match")
    elseif c.tod then
      add(W.tod_mismatch, "wrong_time_of_day")
    end
    if env.keep and env.keep[role.first] == c.id then
      add(W.tod_keep, "out_day_and_night")
    end
  end

  if c.source == "estimate" and not c.estimateOnlyGen then
    add(W.estimated_profile, "estimated_profile")
  end

  local gap = math.abs((RARITY_RANK[c.rarity] or 2) - (RARITY_RANK[role.rarity] or 2))
  if gap == 0 then add(W.rarity_match, "rarity_match")
  elseif gap >= 2 then add(W.rarity_mismatch, "rarity_mismatch") end

  local state, history = env.state, env.history
  if state.species[c.id] then
    add(W.same_species_current, "same_species_current")
  elseif state.families[c.family] then
    add(W.same_family_current, "same_family_current")
  end
  if history.previous[c.id] then
    add(W.same_species_previous, "same_species_previous")
  elseif history.recent[c.id] then
    add(W.same_species_recent, "same_species_recent")
  elseif history.recentFamilies[c.family] then
    add(W.same_family_recent, "same_family_recent")
  else
    add(W.new_species, "not_seen_recently")
  end
  if env.areaSpecies[c.id] and not state.species[c.id] then
    add(W.same_area, "same_area")
  end
  local genCount = state.gens[c.gen] or 0
  if genCount == 0 then
    add(W.new_generation, "new_generation")
  elseif genCount >= 2 then
    add((genCount - 1) * W.generation_overrepresented, "generation_overrepresented")
  end

  -- COMPLETE (SpawnConfig.selection.complete): a primary leans toward first
  -- stages (the rest come from evolving them) and toward species with no
  -- seat elsewhere yet, so more species get a seat of their own
  local selection = env.selection
  if selection and not pooled then
    if selection.stage_penalty and (c.stage or 1) > 1 then
      add((c.stage - 1) * selection.stage_penalty, "evolved_form")
      -- a middle stage (Ivysaur, Pidgeotto) gives way to a final one
      -- (Raichu, Persian): both come from evolving, the final one is the
      -- rarer sight
      if c.evolves and selection.mid_stage_penalty then
        add(selection.mid_stage_penalty, "middle_stage")
      end
    end
    local seated = env.seatCount and env.seatCount[c.id]
    if selection.repeat_penalty and seated and seated > 0 then
      add(seated * selection.repeat_penalty, "seated_elsewhere")
    end
  end

  return total, reasons, penalties
end

-- -------------------------------------------------------------- selection

-- RANDOM (selection.anywhere): any species that may come out here, each equally
-- likely; one the map already holds only when there is no other.
local function chooseAny(role, env, rng)
  local fresh, held = {}, {}
  for _, c in ipairs(env.pool.list) do
    if eligible(c, env, role, 3) then
      local list = env.state.species[c.id] and held or fresh
      list[#list + 1] = c
    end
  end
  local list = #fresh > 0 and fresh or held
  if #list == 0 then return nil end
  return { c = list[rng:int(1, #list)], reasons = { "randomized" }, penalties = {} }
end

local function choose(role, env, rng)
  if env.selection and env.selection.anywhere then return chooseAny(role, env, rng) end
  for tier = 1, 3 do
    local scored = {}
    for _, c in ipairs(env.pool.list) do
      if eligible(c, env, role, tier) then
        scored[#scored + 1] = { c = c, score = score(c, role, env, false) }
      end
    end
    -- a thin strict tier is widened before it is drawn from (contract 17)
    if #scored > 0 and (tier == 3 or #scored >= env.config.top_candidates / 2) then
      table.sort(scored, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.c.id < b.c.id
      end)
      local selection = env.selection or {}
      local top = math.min(#scored, selection.top or env.config.top_candidates)
      local weights = {}
      if selection.temperature then
        -- Softmax over the scorers within `window` points of the best: a
        -- long, flat-enough shortlist so seeds and draws differ, but nothing
        -- more than `window` worse than the best fit is ever drawn.
        local best = scored[1].score
        local window = selection.window or math.huge
        for i = 1, top do
          if best - scored[i].score > window then break end
          weights[i] = math.exp((scored[i].score - best) / selection.temperature)
        end
      else
        -- the original rule (SpawnConfig.selection without a temperature):
        -- weighted by score above the worst of the top N, to a power
        local power = selection.power or 2
        local floor = scored[top].score
        for i = 1, top do
          weights[i] = (scored[i].score - floor + 1) ^ power
        end
      end
      local pick = scored[rng:weighted(weights) or 1]
      pick.tier = tier
      local _, reasons, penalties = score(pick.c, role, env, true)
      pick.reasons, pick.penalties = reasons, penalties
      return pick
    end
  end
  return nil
end

-- COMPLETE with TIME OF DAY SPAWNS: a role with room for one species
-- (under twice `complete.min_share`) keeps its day pick at night, so day and
-- night don't split a 5% slot into two 2.5% species. Not a day-only species
-- under STRICT, which cannot come out at night: that role gets a night pick.
local function keptByNight(role, env)
  local seat = env.daySeats and env.daySeats[role.first]
  local minShare = env.config.complete and env.config.complete.min_share
  if not (seat and minShare and (role.share or 0) * 100 < 2 * minShare) then return nil end
  local c = env.pool.byId[seat.base]
  if not c then return nil end
  if env.tod == "strict" and c.todOnly and c.tod == "day" then return nil end
  return { c = c, shown = seat.pool[1], reasons = { "kept_day_and_night" }, penalties = {} }
end

-- COMPLETE (buildAtlas): a role too small to give anyone `complete.min_share`
-- of its table (Gen 3's 4% and 1% slots, Gen 2's 4% and 1%, Gen 1's 11/256
-- and 3/256) hands each of its slots to the table's biggest role out at that
-- slot's time (Gen 2 grass; any role elsewhere), so the slot carries that
-- role's species and pool and nobody is met there under the minimum share.
-- The slot odds stay the cart's; a host keeps its own levels and rarity for
-- scoring. Roles come heaviest first, so every host is already in `out`; a
-- role with a slot no host can take stays as it is.
--
-- HeartGold's lists differ more through the day (Turtwig's slots are 15% of Ilex Forest's morning
-- and 5% of its day), so its adapter asks for the shares time by time (`perTime`): a role gives up
-- its slots at the times it is under the minimum, to that time's biggest role, and its share is
-- then its smallest of any time it is out, which is what its pool must fit in.
local function mergeByTime(roles, env, weights, minShare)
  local times, total, shares, host = env.slotTimes, {}, {}, {}
  local function measure()
    total, shares = {}, {}
    for _, role in ipairs(roles) do
      local mine = {}
      for _, i in ipairs(role.slots) do
        local t, w = times[i], weights[i] or 0
        mine[t], total[t] = (mine[t] or 0) + w, (total[t] or 0) + w
      end
      shares[role] = mine
    end
  end
  local function shareAt(role, t) return (total[t] or 0) > 0 and (shares[role][t] or 0) / total[t] or 0 end
  measure()
  for _, role in ipairs(roles) do
    for t in pairs(shares[role]) do
      if not host[t] or shareAt(role, t) > shareAt(host[t], t) then host[t] = role end
    end
  end
  local held = {}
  for _, role in ipairs(roles) do held[role] = {} end
  for _, role in ipairs(roles) do
    for _, i in ipairs(role.slots) do
      local t = times[i]
      local to = shareAt(role, t) * 100 < minShare and host[t] or role
      held[to][#held[to] + 1] = i
    end
  end
  local out = {}
  for _, role in ipairs(roles) do
    local slots = held[role]
    if #slots > 0 then
      table.sort(slots)
      role.slots, role.first, role.weight, role.times = slots, slots[1], 0, {}
      for _, i in ipairs(slots) do
        role.weight = role.weight + (weights[i] or 0)
        role.times[times[i]] = true
      end
      role.nightOnly = role.times.NITE and not (role.times.MORN or role.times.DAY)
      role.dayOnly = not role.times.NITE
      out[#out + 1] = role
    end
  end
  roles = out
  measure()
  for _, role in ipairs(roles) do
    role.share = 1
    for t in pairs(role.times) do role.share = math.min(role.share, shareAt(role, t)) end
  end
  table.sort(roles, function(a, b)
    if a.weight ~= b.weight then return a.weight > b.weight end
    return a.first < b.first
  end)
  return roles
end

local function mergeSmallRoles(roles, env, weights)
  local minShare = env.seats and env.config.complete and env.config.complete.min_share
  if not (minShare and minShare > 0) then return roles end
  if env.perTime and env.slotTimes then return mergeByTime(roles, env, weights, minShare) end
  local times = env.slotTimes
  local out = {}
  for _, role in ipairs(roles) do
    local hosts
    if (role.share or 0) * 100 < minShare then
      hosts = {}
      -- one host out at all the role's times keeps it one species all day
      local whole
      for _, h in ipairs(out) do
        local fits = (h.share or 0) * 100 >= minShare
        for t in pairs(fits and role.times or {}) do
          if not (h.times and h.times[t]) then fits = false break end
        end
        if fits then whole = h break end
      end
      for n, i in ipairs(role.slots) do
        if whole then hosts[n] = whole end
      end
      for n, i in ipairs(whole and {} or role.slots) do
        local t = times and times[i]
        for _, h in ipairs(out) do
          if (h.share or 0) * 100 >= minShare and (not t or (h.times and h.times[t])) then
            hosts[n] = h
            break
          end
        end
        if not hosts[n] then hosts = nil break end
      end
    end
    if hosts then
      local perWeight = role.weight > 0 and (role.share or 0) / role.weight or 0
      for n, i in ipairs(role.slots) do
        local h, w = hosts[n], weights[i] or 0
        h.slots[#h.slots + 1] = i
        h.weight = h.weight + w
        h.share = (h.share or 0) + w * perWeight
      end
    else
      out[#out + 1] = role
    end
  end
  return out
end

-- The smallest share a role has of its table at any time it is out (Gen 2's
-- grass and HeartGold's hold three lists in one); its share elsewhere.
local function leastShare(role, weights, times)
  if not times then return role.share or 0 end
  local total, mine, least = {}, {}, nil
  for i, t in pairs(times) do total[t] = (total[t] or 0) + (weights[i] or 0) end
  for _, i in ipairs(role.slots) do mine[times[i]] = (mine[times[i]] or 0) + (weights[i] or 0) end
  for t, w in pairs(mine) do
    local share = total[t] > 0 and w / total[t] or 0
    if not least or share < least then least = share end
  end
  return least or 0
end

-- `weights[i]` is slot i's odds as the running game rolls them (the
-- adapter's business: Gen 1 ladders, Gen 2 percents, fish chances).
local function redistribute(def, env, rng, weights)
  local out = { rate = def.rate, slots = {} }
  if def.buckets then out.buckets = copyList(def.buckets) end
  for i, slot in ipairs(def.slots or {}) do out.slots[i] = copySlot(slot) end
  if not def.slots or #def.slots == 0 or def.rate == 0 then
    return out, {}
  end

  local explain = {}
  for _, role in ipairs(mergeSmallRoles(buildRoles(def.slots, weights, env.slotTimes), env, weights)) do
    local kept = keptByNight(role, env)
    local pick = kept or choose(role, env, rng)
    local species = pick and pick.c.id or role.species
    -- a species with looks (Rotom's appliances, Flabebe's colours, ...) is shown as itself
    -- or one of them, equally likely; a species without any draws nothing
    local shown = species
    if kept then
      shown = kept.shown
    elseif pick and (pick.c.variants or pick.c.retiredLooks) then
      local options = { species }
      for _, id in ipairs(pick.c.variants or {}) do options[#options + 1] = id end
      -- (a retired look still has its place in the draw, and shows the species itself)
      shown = options[rng:int(1, #options + (pick.c.retiredLooks or 0))] or species
    end
    for _, i in ipairs(role.slots) do
      out.slots[i].species = shown
      explain[#explain + 1] = {
        slot = i,
        level = out.slots[i].level,
        species = shown,
        variantOf = shown ~= species and species or nil,
        replaced = role.species,
        score = pick and pick.score or nil,
        tier = pick and pick.tier or nil,
        source = pick and pick.c.source or "vanilla",
        reasons = pick and copyList(pick.reasons) or { "kept_vanilla" },
        penalties = pick and copyList(pick.penalties) or {},
      }
    end
    local c = pick and pick.c or env.pool.byId[species]
    -- TIME OF DAY SPAWNS: the day pass remembers each role's pick (the night
    -- pass may keep it) and seat (the night pick joins its pool)
    if env.record then env.record.picks[role.first] = { id = species, c = c } end
    -- COMPLETE DEX (buildAtlas) collects every walking/surfing role as a seat
    -- whose pool the coverage pass extends; the primary is the role's pick.
    -- A fishing table joins only when its adapter marks it `pooled` (Gen 3's
    -- Good and Super Rods). A night pick is the same seat's second primary:
    -- one pool serves the role day and night.
    if env.seats and (env.terrain ~= "fish" or env.pooled) then
      local daySeat = env.daySeats and env.daySeats[role.first]
      if daySeat then
        daySeat.nightBase = species
        local present = false
        for _, id in ipairs(daySeat.pool) do
          if id == shown then present = true break end
        end
        if not present then daySeat.pool[#daySeat.pool + 1] = shown end
      else
        local seat = { mapId = env.mapId, kind = env.kind, role = role,
                       env = env, base = species, pool = { shown },
                       least = leastShare(role, weights, env.slotTimes) }
        env.seats[#env.seats + 1] = seat
        if env.seatCount then env.seatCount[species] = (env.seatCount[species] or 0) + 1 end
        if env.record then env.record.seats[role.first] = seat end
      end
    end
    env.state.species[species] = true
    if c then
      env.state.families[c.family] = true
      env.state.gens[c.gen] = (env.state.gens[c.gen] or 0) + 1
    end
  end
  table.sort(explain, function(a, b) return a.slot < b.slot end)
  return out, explain
end

-- ------------------------------------------------------------------ build

-- The rolling memory one generation pass carries from map to map: which
-- species/families recent maps used, and what each area already has.
-- SEEDED builds every map in one pass with a fresh memory; EVERY MAP and
-- CHAOS keep one memory for the session, fed in the order maps are visited.
local HISTORY_KEEP = 16

function Generator.newMemory()
  return { history = { maps = {} }, areaSpecies = {} }
end

local function historyView(history, area, window)
  local view = { previous = {}, recent = {}, recentFamilies = {} }
  local counted = 0
  for i = #history.maps, 1, -1 do
    local entry = history.maps[i]
    if entry.area ~= area then
      counted = counted + 1
      if counted > window then break end
      for id in pairs(entry.species) do
        if counted == 1 then view.previous[id] = true end
        view.recent[id] = true
      end
      for fam in pairs(entry.families) do view.recentFamilies[fam] = true end
    end
  end
  return view
end

-- ctx fields:
--   world     adapter (src/adapters/gen1.lua / gen2.lua): mapOrder(),
--             mapInfo(id), tables(id) -> { {kind, terrain, def, weights} }
--   pool      SpeciesPool.build(...) result
--   seed      per-save seed (any string or number; hashed)
--   maxGen    1..9, or a GENERATIONS key ("5", "1,3,6": Config.genSet), part
--             of every RNG key
--   gens      { [gen] = true }, the generations allowed (default: 1..maxGen)
--   config    Config.SpawnConfig
--   dataVersion  profile data version (part of the determinism key)
--   MapContext, Rng  modules
--
-- One map's generated tables, keyed by the adapter's entry kinds, each
-- { rate, slots, buckets? } in the generator's flat shape (the adapter's
-- assemble() turns them back into the game's own), plus explain[kind]; nil
-- for a map with no wild data. `nonce` distinguishes repeated generations
-- of the same map under one seed (EVERY MAP visits, CHAOS encounters);
-- `remember` false leaves `memory` untouched (a throwaway CHAOS draw).
-- The generations a ctx allows: ctx.gens, else Gen 1 through a numeric maxGen.
local function gensOf(ctx)
  if ctx.gens then return ctx.gens end
  if not ctx._gens then
    local set = {}
    for g = 1, tonumber(ctx.maxGen) or 9 do set[g] = true end
    ctx._gens = set
  end
  return ctx._gens
end

-- One pass over a map's tables into `result`. `period` is TIME OF DAY SPAWNS'
-- "day"/"night" (nil while OFF), `suffix` a field appended to every RNG key
-- (the night pass), `record` collects the day pass's picks and seats per kind,
-- `dayRecord` hands them to the night pass. A night pass skips the tables that
-- already know each slot's time (Gen 2 grass). Returns whether any table ran.
local function mapPass(ctx, mapId, entries, info, area, memory, nonce, remember,
                       result, period, suffix, record, dayRecord)
  local config = ctx.config
  local history, areaSpecies = memory.history, memory.areaSpecies
  areaSpecies[area] = areaSpecies[area] or {}
  local state = { species = {}, families = {}, gens = {} }
  local ran = false
  -- `isolated` tables (Gen 3's rods, added after 0.13.0) see what the map
  -- already holds but share their own picks only with each other: the map's
  -- memory and the rolling history never hear of them, so adding them did
  -- not move any walking or surfing roster
  local isolatedState

  for _, entry in ipairs(entries) do
    if not (suffix and entry.times) then
      ran = true
      local kind, terrain = entry.kind, entry.terrain
      local place = ctx.MapContext.describe(mapId, info, terrain)
      local entryState = state
      if entry.isolated then
        if not isolatedState then
          isolatedState = { species = {}, families = {}, gens = {} }
          for _, key in ipairs({ "species", "families", "gens" }) do
            for k, v in pairs(state[key]) do isolatedState[key][k] = v end
          end
        end
        entryState = isolatedState
      end
      local env = {
        terrain = terrain, habitats = place.habitats, mapTypes = place.types,
        maxGen = ctx.maxGen, gens = gensOf(ctx), config = config, pool = ctx.pool, state = entryState,
        pooled = entry.pooled, passing = entry.passing,
        history = historyView(history, area, config.history_window_maps),
        areaSpecies = areaSpecies[area],
        selection = ctx.selection,
        slotTimes = entry.times, perTime = entry.perTime, timeOf = ctx.world.timeOf,
        mapId = mapId, kind = kind, seats = ctx.seats, seatCount = ctx.seatCount,
      }
      env.themed = themed(env)
      if ctx.timeOfDay then
        env.tod = ctx.timeOfDay
        env.period = not entry.times and period or nil
        if record then
          record[kind] = { picks = {}, seats = {} }
          env.record = record[kind]
        end
        local day = dayRecord and dayRecord[kind]
        if day then
          env.daySeats = day.seats
          -- the night roster keeps a role's day species unless it is a day one
          env.keep = {}
          for first, pick in pairs(day.picks) do
            if not (pick.c and pick.c.tod == "day") then env.keep[first] = pick.id end
          end
        end
      end
      -- SEEDED passes no nonce and must hash exactly as 0.1.0 did, so a save's
      -- rosters survive upgrades; an extra field would reshuffle every draw
      local key
      if suffix == nil then
        key = nonce == nil
          and ctx.Rng.hash(ctx.seed, mapId, kind, ctx.maxGen, ctx.dataVersion)
          or ctx.Rng.hash(ctx.seed, mapId, kind, ctx.maxGen, ctx.dataVersion, nonce)
      else
        key = nonce == nil
          and ctx.Rng.hash(ctx.seed, mapId, kind, ctx.maxGen, ctx.dataVersion, suffix)
          or ctx.Rng.hash(ctx.seed, mapId, kind, ctx.maxGen, ctx.dataVersion, nonce, suffix)
      end
      local rng = ctx.Rng.new(key)
      local table_, explain = redistribute(entry.def, env, rng, entry.weights)
      result[kind] = table_
      result.explain[kind] = explain
    end
  end

  if remember ~= false and ran then
    for id in pairs(state.species) do areaSpecies[area][id] = true end
    history.maps[#history.maps + 1] = {
      area = area, species = state.species, families = state.families,
    }
    while #history.maps > HISTORY_KEEP do table.remove(history.maps, 1) end
  end
  return ran
end

function Generator.buildMap(ctx, mapId, memory, nonce, remember)
  local entries = ctx.world.tables(mapId)
  if not entries or #entries == 0 then return nil end
  local info = ctx.world.mapInfo(mapId)
  local area = areaOf(mapId)
  local result = { explain = {} }

  -- TIME OF DAY SPAWNS (ctx.timeOfDay "prefer"/"strict"; nil while OFF, which
  -- builds exactly one pass as before): the day roster on the usual keys and
  -- memory, then a night roster with "night" appended to every key and a
  -- memory of its own (memory.night), so night picks never move a day roster.
  -- `ctx.only` builds one period's roster alone (CHAOS's one-off draws).
  local tod = ctx.timeOfDay
  local dayRecord = tod and not ctx.only and {} or nil
  mapPass(ctx, mapId, entries, info, area, memory, nonce, remember, result,
          tod and (ctx.only or "day") or nil, nil, dayRecord, nil)
  if tod and not ctx.only then
    memory.night = memory.night or Generator.newMemory()
    local night = { explain = {} }
    if mapPass(ctx, mapId, entries, info, area, memory.night, nonce, remember, night,
               "night", "night", nil, dayRecord) then
      result.night = night
    end
  end
  return result
end

-- Every map in the game's own order, in one pass (SEEDED).
-- Returns { [mapId] = buildMap result }.
function Generator.buildAll(ctx)
  local memory = Generator.newMemory()
  local out = {}
  for _, mapId in ipairs(ctx.world.mapOrder()) do
    out[mapId] = Generator.buildMap(ctx, mapId, memory)
  end
  return out
end

-- ------------------------------------------------------------ complete dex

-- COMPLETE DEX: every species under the cap is catchable somewhere. There are
-- more species than slots on every game (Emerald: ~940 at GEN 1-9 against
-- 1319 walking/surfing slots in 454 roles), so a role carries a POOL: the
-- engine still rolls the slot with the game's own odds, and the species is
-- drawn from that slot's pool afterwards (src/runtime.lua).
--
-- Pass 1 is buildAll (same seed key per map, drawn with COMPLETE's own
-- `selection`, so the primaries differ from LIMITED's), which gives every role
-- its primary species. Pass 2 places every species still missing: hardest
-- first (fewest strict-tier roles), each scored against every role through
-- the usual tiers, minus `pool_penalty` per species a role already holds so
-- extras spread out, then a seeded softmax draw among the best. A role holds
-- at most `max_pool` species while any other role has room, so late-game
-- evolutions overflow to the next-best area instead of all landing in the
-- last high-level cave. Tier 3 takes any role, so coverage is total.
--
-- Returns buildAll's shape plus result.pools[kind][slot] = { species ids },
-- the primary first and the cart's own species for the role last; slots of
-- one role share one list.
local COVERAGE_PASSES = {
  { tier = 1, capped = true },
  { tier = 2, capped = true, onTheme = true },
  { tier = 2, capped = true },
  { tier = 3, capped = true, onTheme = true },
  { tier = 3, capped = true },
  { tier = 3, capped = false },
}

-- Every slot of a seat's role draws from the seat's pool.
local function sharePools(out, seats)
  for _, seat in ipairs(seats) do
    local result = out[seat.mapId]
    if result then
      result.pools[seat.kind] = result.pools[seat.kind] or {}
      for _, i in ipairs(seat.role.slots) do result.pools[seat.kind][i] = seat.pool end
    end
  end
end

-- RANDOM: pass 1 gave the seats (which slots belong together, and the share
-- they have); their species come from one shuffled deck of everything the
-- GENERATIONS allow, evolved species too, dealt to the seats in shuffled
-- order, as many to a seat as keep `min_share` each at every time of day.
-- Level, terrain and place play no part. Every seat gets a card first, then
-- the rooms left over. A deck that runs out is shuffled again until every seat
-- has a card and `fill` of the rooms are taken.
--
-- What COMPLETE promises holds here too: a species the player can't evolve into
-- (`needsSeat`) is dealt before the deck runs out of rooms, and only where it
-- keeps `minShare` all year. STRICT: a seat's first card comes out at any hour,
-- so no slot is ever empty by day or at night.
local function dealDeck(ctx, out, seats, needsSeat)
  local gens, rules = gensOf(ctx), ctx.config.complete
  local minShare = (rules.min_share or 0) / 100
  local rng = ctx.Rng.new(ctx.Rng.hash(ctx.seed, "deck", ctx.maxGen, ctx.dataVersion))
  local function shuffle(list)
    for i = #list, 2, -1 do
      local j = rng:int(1, i)
      list[i], list[j] = list[j], list[i]
    end
    return list
  end

  local needed, others = {}, {}
  for _, c in ipairs(ctx.pool.list) do
    if not c.special and gens[c.gen] then
      local list = needsSeat(c) and needed or others
      list[#list + 1] = c
    end
  end
  if #needed + #others == 0 then return end
  local function byId(a, b) return a.id < b.id end
  table.sort(needed, byId)
  table.sort(others, byId)

  local firsts, spares = {}, {}
  for _, seat in ipairs(seats) do
    local n = minShare <= 0 and rules.max_pool
      or math.max(1, math.min(rules.max_pool, math.floor(seat.least / minShare + 1e-9)))
    seat.pool, seat.nightBase = {}, nil
    seat.lasting = not seat.env.passing and seat.least / n >= minShare - 1e-9
    firsts[#firsts + 1] = seat
    for _ = 2, n do spares[#spares + 1] = seat end
  end
  shuffle(firsts)
  shuffle(spares)

  -- the deck: everything needed, and as many of the others as there is room for
  shuffle(others)
  local deck = {}
  for _, c in ipairs(needed) do deck[#deck + 1] = { c = c, needed = true } end
  for i = 1, math.min(#others, math.max(0, #firsts + #spares - #needed)) do deck[#deck + 1] = { c = others[i] } end
  shuffle(deck)

  local onMap = {} -- mapId -> { [species] = true }
  local function put(card, seat)
    seat.pool[#seat.pool + 1] = card.c.id
    onMap[seat.mapId] = onMap[seat.mapId] or {}
    onMap[seat.mapId][card.c.id] = true
  end
  local function fits(card, seat, anyMap)
    local c = card.c
    if card.needed and not seat.lasting then return false end
    for _, id in ipairs(seat.pool) do if id == c.id then return false end end
    if not anyMap and onMap[seat.mapId] and onMap[seat.mapId][c.id] then return false end
    if #seat.pool == 0 then return not (seat.env.tod == "strict" and c.todOnly) end
    return strictOk(c, seat.env, seat.role, true)
  end
  -- the first card left in `cards` that may go to `seat`
  local function draw(cards, seat)
    for pass = 1, 2 do
      for i, card in ipairs(cards) do
        if fits(card, seat, pass == 2) then return table.remove(cards, i) end
      end
    end
    return nil
  end

  -- a card from the deck shuffled again (a second home for its species)
  local again = {}
  local function drawAgain(seat)
    local card = draw(again, seat)
    if card then return card end
    again = {}
    for _, list in ipairs({ needed, others }) do
      for _, c in ipairs(list) do again[#again + 1] = { c = c } end
    end
    return draw(shuffle(again), seat)
  end

  local taken, enough = 0, (ctx.selection.fill or 0) * (#firsts + #spares)
  for _, seat in ipairs(firsts) do
    local card = draw(deck, seat) or drawAgain(seat)
    if card then put(card, seat) taken = taken + 1 end
  end
  for _, seat in ipairs(spares) do
    if #deck == 0 and taken >= enough then break end
    local card = draw(deck, seat) or taken < enough and drawAgain(seat)
    if card then put(card, seat) taken = taken + 1 end
  end
  -- (no room left for one that is needed: where it keeps the biggest share)
  for _, card in ipairs(deck) do
    if card.needed then
      local best, share
      for _, seat in ipairs(seats) do
        local mine = seat.least / (#seat.pool + 1)
        if not seat.env.passing and (not share or mine > share) and strictOk(card.c, seat.env, seat.role, true) then
          best, share = seat, mine
        end
      end
      if best then put(card, best) end
    end
  end

  -- each slot's own species is its pool's first, by day and at night
  for _, seat in ipairs(seats) do
    local first, result = seat.pool[1], out[seat.mapId]
    if first then
      local mine = {}
      for _, i in ipairs(seat.role.slots) do mine[i] = true end
      for _, roster in ipairs({ result, result.night }) do
        local table_ = roster[seat.kind]
        for i in pairs(table_ and mine or {}) do table_.slots[i].species = first end
        for _, e in ipairs(roster.explain and roster.explain[seat.kind] or {}) do
          if mine[e.slot] then
            e.species, e.variantOf, e.score, e.tier = first, nil, nil, nil
            e.source, e.reasons, e.penalties = ctx.pool.byId[first].source, { "randomized" }, {}
          end
        end
      end
      seat.base = first
    else
      seat.pool = { seat.base }
    end
  end
end

function Generator.buildAtlas(ctx)
  local seats = {}
  local actx = setmetatable({ seats = seats, seatCount = {} }, { __index = ctx })
  local memory = Generator.newMemory()
  local out = {}
  for _, mapId in ipairs(ctx.world.mapOrder()) do
    local result = Generator.buildMap(actx, mapId, memory)
    if result then
      result.pools = {}
      out[mapId] = result
    end
  end

  -- a seat's pool already holds its primary (and, with TIME OF DAY SPAWNS, its
  -- night primary); pools are drawn from by day and at night alike, so the
  -- coverage below is period-neutral (`pooled`) and STRICT only asks that a
  -- species can come out at some time its seat is rolled
  local rules = ctx.config.complete
  local gens = gensOf(ctx)
  -- How many species a seat holds while each keeps `min_share` percent of
  -- the table's encounters (a 40% role holds 8 at 5%, a 1% role its primary
  -- alone), never more than `max_pool`.
  local minShare = (rules.min_share or 0) / 100
  local function room(seat)
    if minShare <= 0 then return rules.max_pool end
    return math.max(1, math.min(rules.max_pool,
      math.floor((seat.role.share or 0) / minShare + 1e-9)))
  end
  -- a species counts as placed where it keeps that share; a primary in a 1%
  -- slot alone still gets a seat of its own below
  local placed = {}
  for _, seat in ipairs(seats) do
    local good = (seat.role.share or 0) / #seat.pool >= minShare
    -- (nor does one in a table that is not there all year: Black / White's `passing`)
    if good and not seat.env.passing then
      for _, id in ipairs(seat.pool) do placed[id] = true end
      placed[seat.base] = true
      if seat.nightBase then placed[seat.nightBase] = true end
    end
  end
  -- A species that evolves from one the player can catch needs no seat of
  -- its own (`evolved_by_evolving`): every first stage is placed below, so
  -- a chain of non-special species under the cap is all reachable.
  local function needsSeat(c)
    if not rules.evolved_by_evolving then return true end
    local parent = c.parent and ctx.pool.byId[c.parent]
    return not (parent and not parent.special and gens[parent.gen])
  end

  if ctx.selection and ctx.selection.anywhere then
    dealDeck(ctx, out, seats, needsSeat)
    sharePools(out, seats)
    return out
  end

  local missing = {}
  for _, c in ipairs(ctx.pool.list) do
    if not c.special and gens[c.gen] and not placed[c.id] and needsSeat(c) then
      local strict = 0
      for _, seat in ipairs(seats) do
        if eligible(c, seat.env, seat.role, 1, true) then strict = strict + 1 end
      end
      missing[#missing + 1] = { c = c, strict = strict }
    end
  end
  table.sort(missing, function(a, b)
    if a.strict ~= b.strict then return a.strict < b.strict end
    return a.c.id < b.c.id
  end)

  for _, m in ipairs(missing) do
    local c, scored = m.c, {}
    -- a full role (`room`) is skipped while any tier has room elsewhere,
    -- and a species that misses a themed map's theme tries the roles it fits
    -- and the unthemed ones first, so it lands on a plain route rather than in
    -- a tower; only when every role is full does the last pass ignore the cap,
    -- and then it takes the role where it keeps the biggest share
    for _, pass in ipairs(COVERAGE_PASSES) do
      for i, seat in ipairs(seats) do
        if not seat.env.passing and eligible(c, seat.env, seat.role, pass.tier, true)
          and (not pass.capped or #seat.pool < room(seat))
          and (not pass.onTheme or not seat.env.themed or fitsTheme(c, seat.env)) then
          local value = score(c, seat.role, seat.env, false, true)
            + (#seat.pool - 1) * rules.pool_penalty
          if not pass.capped then
            value = (seat.role.share or 0) / (#seat.pool + 1) * 10000 + value / 1000
          end
          scored[#scored + 1] = { seat = seat, order = i, score = value }
        end
      end
      if #scored > 0 then break end
    end
    if #scored > 0 then
      table.sort(scored, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.order < b.order
      end)
      local best, weights = scored[1].score, {}
      for i = 1, math.min(#scored, rules.top) do
        if best - scored[i].score > rules.window then break end
        weights[i] = math.exp((scored[i].score - best) / rules.temperature)
      end
      local rng = ctx.Rng.new(ctx.Rng.hash(ctx.seed, "atlas", c.id, ctx.maxGen,
                                           ctx.dataVersion))
      local seat = scored[rng:weighted(weights) or 1].seat
      seat.pool[#seat.pool + 1] = c.id
      seat.env.state.species[c.id] = true
    end
  end

  -- The cart's own species stay catchable where the cart put them: a seat's
  -- pool also holds the species its role replaced (Viridian Forest's Pikachu,
  -- Route 119's Feebas), when it is under the cap. Added last, so it never
  -- takes a `room` place from coverage, and never as the primary. With
  -- `original_homes`, a species the cart put everywhere (Tentacool on every
  -- sea route) keeps only that many homes, its biggest slots first, and one
  -- that evolves from a catchable species is left to evolving.
  local homes = {}
  for i, seat in ipairs(seats) do
    local original = ctx.pool.byId[seat.role.species]
    if original and not original.special and gens[original.gen]
        and (not rules.original_homes or needsSeat(original)) then
      local present = false
      for _, id in ipairs(seat.pool) do
        if id == original.id then present = true break end
      end
      if not present then
        homes[original.id] = homes[original.id] or {}
        table.insert(homes[original.id], { seat = seat, order = i })
      end
    end
  end
  local originals = {}
  for id in pairs(homes) do originals[#originals + 1] = id end
  table.sort(originals)
  for _, id in ipairs(originals) do
    local list = homes[id]
    if rules.original_homes then
      table.sort(list, function(a, b)
        local sa, sb = a.seat.role.share or 0, b.seat.role.share or 0
        if sa ~= sb then return sa > sb end
        return a.order < b.order
      end)
    end
    local added = 0
    for _, home in ipairs(list) do
      if rules.original_homes and added >= rules.original_homes then break end
      if #home.seat.pool < room(home.seat) then
        home.seat.pool[#home.seat.pool + 1] = id
        added = added + 1
      end
    end
  end

  sharePools(out, seats)
  return out
end

-- ------------------------------------------------------------ legendaries

-- Where each legendary/mythical/Ultra Beast may appear when LEGENDARIES is ON. They are
-- never put in a table (eligible() refuses them at every tier); instead each
-- one gets a few HOME maps, and the runtime lets a tiny share of encounters
-- there become that species. A home must fit on level (the table's levels
-- within `level_tolerance` of the species' window), terrain, and place (a
-- habitat or map theme it matches), so Articuno ends up in an icy cave and
-- nothing legendary ever lives on Route 1. Seed-independent on purpose:
-- homes read as "where it lives" and stay put across saves and modes.
--
-- Returns { [mapId] = { grass = { {id, score, category}, ... }, water = {...} } }
function Generator.legendaryHomes(ctx)
  local world, config = ctx.world, ctx.config
  local rules = config.legendary
  local specials = {}
  for _, c in ipairs(ctx.pool.list) do
    if c.special and gensOf(ctx)[c.gen] then specials[#specials + 1] = c end
  end
  if #specials == 0 then return {} end

  -- every (map, table) a legendary could host in, with its scoring env
  local slots, all, order = {}, {}, 0
  local emptyHistory = { previous = {}, recent = {}, recentFamilies = {} }
  for _, mapId in ipairs(world.mapOrder()) do
    local info = world.mapInfo(mapId)
    for _, entry in ipairs(world.tables(mapId) or {}) do
      local kind, terrain, def = entry.kind, entry.terrain, entry.def
      -- walking and surfing tables only; nothing legendary on a fishing line
      if terrain ~= "fish" then
        if type(def.slots) == "table"
          and #def.slots > 0 and (def.rate or 0) > 0 then
          local lo, hi
          for _, slot in ipairs(def.slots) do
            lo = math.min(lo or slot.level, slot.level)
            hi = math.max(hi or slot.level, slot.level)
          end
          local place = ctx.MapContext.describe(mapId, info, terrain)
          order = order + 1
          local candidate = {
            mapId = mapId, kind = kind, order = order,
            role = { minLevel = lo, maxLevel = hi, rarity = "v" },
            env = {
              terrain = terrain, habitats = place.habitats, mapTypes = place.types,
              maxGen = ctx.maxGen, gens = gensOf(ctx), config = config, pool = ctx.pool,
              state = { species = {}, families = {}, gens = {} },
              history = emptyHistory, areaSpecies = {},
            },
          }
          candidate.env.themed = themed(candidate.env)
          all[#all + 1] = candidate
          if hi >= rules.min_level then slots[#slots + 1] = candidate end
        end
      end
    end
  end

  -- every acceptable (species, map table) pair, scored
  local fits = {}
  for _, c in ipairs(specials) do
    for _, slot in ipairs(slots) do
      if terrainOk(c, slot.env.terrain, false)
        and levelDistance(c, slot.role) <= rules.level_tolerance then
        local value, reasons = score(c, slot.role, slot.env, true)
        local placed = false
        for _, reason in ipairs(reasons) do
          if reason == "map_type" then value = value + rules.theme_bonus end
          if reason == "habitat_match" or reason == "map_type" then placed = true end
        end
        if placed then fits[#fits + 1] = { c = c, slot = slot, score = value } end
      end
    end
  end

  -- best fits claim homes first; a species stops at homes_per_species and a
  -- map table at max_per_map, so the next-best fit moves elsewhere
  table.sort(fits, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    if a.c.id ~= b.c.id then return a.c.id < b.c.id end
    return a.slot.order < b.slot.order
  end)
  local homes, perSpecies, perSlot = {}, {}, {}
  for _, fit in ipairs(fits) do
    local slot = fit.slot
    if (perSpecies[fit.c.id] or 0) < rules.homes_per_species
      and (perSlot[slot] or 0) < rules.max_per_map then
      perSpecies[fit.c.id] = (perSpecies[fit.c.id] or 0) + 1
      perSlot[slot] = (perSlot[slot] or 0) + 1
      homes[slot.mapId] = homes[slot.mapId] or {}
      local list = homes[slot.mapId][slot.kind] or {}
      homes[slot.mapId][slot.kind] = list
      list[#list + 1] = { id = fit.c.id, score = fit.score, category = fit.c.special }
    end
  end
  -- COMPLETE DEX: every special in the cap must be reachable, so one left
  -- without a home gets its best walking/surfing table, ignoring the level
  -- floor, the level tolerance and the per-table limit.
  if ctx.guaranteeHomes then
    for _, c in ipairs(specials) do
      if not perSpecies[c.id] then
        local best, bestScore
        for _, slot in ipairs(all) do
          local value = score(c, slot.role, slot.env, false)
          if not terrainOk(c, slot.env.terrain, false) then value = value - 100 end
          if not best or value > bestScore then best, bestScore = slot, value end
        end
        if best then
          perSpecies[c.id] = 1
          homes[best.mapId] = homes[best.mapId] or {}
          local list = homes[best.mapId][best.kind] or {}
          homes[best.mapId][best.kind] = list
          list[#list + 1] = { id = c.id, score = bestScore, category = c.special }
        end
      end
    end
  end
  for _, byKind in pairs(homes) do
    for _, list in pairs(byKind) do
      table.sort(list, function(a, b) return a.id < b.id end)
    end
  end
  return homes
end

-- exposed for tests
Generator._areaOf = areaOf
Generator._buildRoles = buildRoles

return Generator
