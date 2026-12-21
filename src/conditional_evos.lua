-- Evolutions that pick their outcome from the Pokemon itself, which Gen 3's
-- method table cannot express: Rockruff -> Lycanroc (Midday / Midnight / Dusk)
-- and Milcery -> Alcremie (a cream by day or night, or Rainbow Swirl).
--
-- Each outcome is an ordinary EVO_LEVEL row in the live species table (so the
-- Pokedex and everything else that lists evolutions sees them), all at the
-- same level. The engine would take the last row that matches, so this wraps
-- the "evolution.check" hook and lets exactly one of the group through: of
-- the steps whose conditions hold, the one with the highest priority.
--
-- A step's conditions are its `when` table (tools/form_list.py):
--   hold        item slug, or a list of them (any): the Pokemon is holding it
--   time        "night" (20:00-04:00), "dusk" (19:00-20:00) or "day" (every hour
--               but night, so dusk counts); see src/clock.lua for the clock the
--               player chose
--   friendship  at least this much
--   pick        { i, n }: the Pokemon's personality falls in bucket i of n -- a
--               stable "1 in n" that gives the same answer on every check
--   gender      "F" or "M": the Pokemon's gender, from its personality
--   nature      a list of nature numbers (0 Hardy .. 24 Quirky, the games' order): the
--               Pokemon's own nature (personality % 25; on Gen 1/2 its DVs), never a Mint's
--   recoil      the recoil damage the Pokemon has taken in battle, in total (src/counters.lua)
--   crits       critical hits it landed in its current (or last) battle (src/counters.lua)
--   hpLost      HP it is down (max HP - current HP) when it levels up
--   knows       a list of move ids: the Pokemon knows any one of them
--   party       { species = "REMORAID" } or { type = "DARK" }: another Pokemon in the party
--   weather     "rain": the overworld weather is rain, a thunderstorm or a downpour
--   uses        { move = { 677, 99 }, count = 20 }: it has used those moves that many times in
--               battle, all of them together (`move` may also be one id)
--   steps       steps walked while it was first in the party (src/counters.lua)
--   coins       Coin Case coins needed; they are spent when it evolves (src/counters.lua)
--   terrain     "plant", "sandy" or "trash": where the last battle was fought (below)
--   priority    higher wins (default 0)
-- The friendship day/night evolutions (Budew, Riolu, Chingling, Snom, ...) are
-- decided here too, from the same clock, so they work on FireRed and LeafGreen
-- and follow the player's clock option instead of the engine's own noon/midnight
-- split.
-- Held items are resolved live through itemIndex on every check, like the
-- evolution items, so another mod's item of the same name works too.

local ConditionalEvos = {}

-- Burmy's cloak follows the ground of its last battle: the engine keeps the battle
-- background's terrain after the fight (src.core.game3.battle.bg, set at the start of
-- every battle and left alone afterwards), so it is still there when the level-up is
-- checked. Grass and water are Plant, sand / mountain / cave are Sandy, and everything
-- else (buildings, gyms, the League, the Frontier) is Trash. Before the first battle
-- the engine's default is a building. A level-up outside a battle (a Rare Candy) uses
-- the last battle's ground.
local TERRAIN_CLASS = {
  GRASS = "plant", LONG_GRASS = "plant", WATER = "plant", POND = "plant",
  UNDERWATER = "plant", PLAIN = "plant",
  SAND = "sandy", MOUNTAIN = "sandy", CAVE = "sandy",
}

function ConditionalEvos.terrain()
  local ok, Bg = pcall(require, "src.core.game3.battle.bg")
  if not (ok and type(Bg) == "table" and type(Bg.terrainId) == "function") then return "trash" end
  local okId, id = pcall(Bg.terrainId)
  local okT, names = pcall(function() return Bg.TERRAIN end)
  if not (okId and okT and type(names) == "table") then return "trash" end
  for name, value in pairs(names) do
    if value == id and TERRAIN_CLASS[name] then return TERRAIN_CLASS[name] end
  end
  return "trash"
end

-- a mon's held item as an item number (the field is a number or an id)
local function heldNumber(mon)
  local raw = mon and (mon.item or mon.heldItem)
  if raw == nil then return 0 end
  local n = tonumber(raw)
  if n then return n end
  local ok, ItemsData = pcall(require, "src.core.game3.items_data")
  if ok and ItemsData and ItemsData.toNumericId then
    local ok2, id = pcall(ItemsData.toNumericId, raw)
    if ok2 and tonumber(id) then return tonumber(id) end
  end
  return 0
end

local function holds(want, held, itemIndex)
  if held == 0 then return false end
  if type(want) == "string" then return itemIndex(want) == held end
  for _, slug in ipairs(want) do
    if itemIndex(slug) == held then return true end
  end
  return false
end

local TYPE_IDS = {
  NORMAL = 0, FIGHTING = 1, FLYING = 2, POISON = 3, GROUND = 4, ROCK = 5, BUG = 6, GHOST = 7,
  STEEL = 8, FIRE = 10, WATER = 11, GRASS = 12, ELECTRIC = 13, PSYCHIC = 14, ICE = 15,
  DRAGON = 16, DARK = 17,
}

-- the move ids a `uses` condition counts: { 677, 99 } or a single id
function ConditionalEvos.usesMoves(move)
  if type(move) == "table" then return move end
  return { move }
end

-- how often a Pokemon has used any of those moves, together (uses: move id -> count)
function ConditionalEvos.usesOf(uses, move)
  local total = 0
  if type(uses) ~= "table" then return 0 end
  for _, id in ipairs(ConditionalEvos.usesMoves(move)) do total = total + (tonumber(uses[id]) or 0) end
  return total
end

-- Do a step's conditions hold? facts: { held, night, friendship, personality, gender,
-- terrain, recoil, moves (set of move ids), partySpecies (set of slots), partyTypes (set of
-- type ids), speciesSlot(name), rain, uses, steps, coins }
function ConditionalEvos.qualifies(step, facts, itemIndex)
  local when = step.when
  if not when then return true end
  if when.knows then
    local known = false
    for _, id in ipairs(when.knows) do
      if facts.moves and facts.moves[id] then known = true break end
    end
    if not known then return false end
  end
  if when.party then
    if when.party.species then
      local slot = facts.speciesSlot and facts.speciesSlot(when.party.species)
      if not (slot and facts.partySpecies and facts.partySpecies[slot]) then return false end
    end
    if when.party.type then
      local id = TYPE_IDS[when.party.type]
      if not (id and facts.partyTypes and facts.partyTypes[id]) then return false end
    end
  end
  if when.weather == "rain" and not facts.rain then return false end
  if when.uses and ConditionalEvos.usesOf(facts.uses, when.uses.move) < when.uses.count then return false end
  if when.steps and (facts.steps or 0) < when.steps then return false end
  if when.coins and (facts.coins or 0) < when.coins then return false end
  if when.hold and not holds(when.hold, facts.held, itemIndex) then return false end
  if when.time == "night" and not facts.night then return false end
  if when.time == "day" and facts.night then return false end
  if when.time == "dusk" and not facts.dusk then return false end
  if when.friendship and facts.friendship < when.friendship then return false end
  if when.gender and facts.gender ~= when.gender then return false end
  if when.terrain and facts.terrain ~= when.terrain then return false end
  if when.recoil and facts.recoil < when.recoil then return false end
  if when.crits and (facts.crits or 0) < when.crits then return false end
  if when.hpLost and (facts.hpLost or 0) < when.hpLost then return false end
  if when.nature then
    local found = false
    for _, n in ipairs(when.nature) do
      if n == facts.nature then found = true break end
    end
    if not found then return false end
  end
  if when.pick then
    local upper = math.floor(facts.personality / 65536) % 65536
    if upper % when.pick[2] ~= when.pick[1] then return false end
  end
  return true
end

-- The step that applies out of a group, or nil. Ties go to the earlier step.
function ConditionalEvos.winner(group, facts, itemIndex)
  local best, bestPriority
  for _, step in ipairs(group) do
    local priority = step.when and step.when.priority or 0
    if (not best or priority > bestPriority) and ConditionalEvos.qualifies(step, facts, itemIndex) then
      best, bestPriority = step, priority
    end
  end
  return best
end

-- species: every registered species and form (bookkeeping from Species.register);
-- bridges: the evolutions added to the cart's own species (Lickitung, Eevee ...), each
-- { sourceSlot, targetSlot, method, level, when }.
-- A group is the steps of one species that compete: every step with conditions, plus the
-- unconditioned level-ups at a level where one of them has some (like Midday Lycanroc).
function ConditionalEvos.groups(species, bridges)
  local out = {}
  local function add(slot, list)
    local levels = {}
    for _, step in ipairs(list) do
      if step.when and step.method == "EVO_LEVEL" then levels[step.level or 0] = true end
    end
    for _, step in ipairs(list) do
      local gated = step.when ~= nil
      local sibling = step.method == "EVO_LEVEL" and levels[step.level or 0]
      if (gated or sibling) and step.targetSlot then
        out[slot] = out[slot] or {}
        table.insert(out[slot], step)
      end
    end
  end
  for _, r in ipairs(species) do add(r.slot, r.evolutions or {}) end
  local bySource = {}
  for _, b in ipairs(bridges or {}) do
    if b.sourceSlot then
      bySource[b.sourceSlot] = bySource[b.sourceSlot] or {}
      table.insert(bySource[b.sourceSlot], b)
    end
  end
  for slot, list in pairs(bySource) do add(slot, list) end
  return out
end

local RAIN = { [3] = true, [5] = true, [13] = true }   -- Weather.RAIN, RAIN_THUNDERSTORM, DOWNPOUR

local function isRaining()
  local ok, Weather = pcall(require, "src.core.game3.weather")
  if not (ok and type(Weather) == "table") then return false end
  local okG, current = pcall(function()
    if type(Weather.get) == "function" then Weather.get() end
    return Weather.current
  end)
  return okG and RAIN[tonumber(current) or -1] == true
end

-- opts.isNight(session), opts.isDusk(session) -> boolean, from the clock the player chose
-- (src/clock.lua)
function ConditionalEvos.install(mod, species, itemIndex, opts)
  local groups = ConditionalEvos.groups(species, opts and opts.bridges)
  local isNight = opts and opts.isNight or function() return false end
  local isDusk = opts and opts.isDusk or function() return false end
  local okP, Pokemon = pcall(require, "src.core.game3.pokemon")
  local function friendship(mon)
    return okP and Pokemon.friendshipOf and Pokemon.friendshipOf(mon) or 0
  end
  mod.hooks:wrap("evolution.check", function(nextFn, game, mon, view, ctx)
    local matched = nextFn()
    if type(ctx) ~= "table" or ctx.kind ~= "levelup" then return matched end
    if not matched then return matched end
    local slot = okP and Pokemon.speciesOf and Pokemon.speciesOf(mon)
      or tonumber(mon and (mon.species or mon.speciesId))
    local group = slot and groups[slot]
    if not group then return matched end
    local target, mine = tonumber(view and view.speciesId), nil
    for _, step in ipairs(group) do
      if step.targetSlot == target then mine = step break end
    end
    if not mine then return matched end
    local personality = tonumber(mon.personality) or 0
    -- what the conditions look at, gathered once per check
    local moves, partySpecies, partyTypes = {}, {}, {}
    if okP and Pokemon.moveIdAt then
      for i = 1, 4 do
        local okM, raw = pcall(Pokemon.moveIdAt, mon, i)
        local id = okM and tonumber(raw) or nil
        if id and id > 0 then moves[id] = true end
      end
    end
    local session = ctx.session
    for _, member in ipairs(type(session) == "table" and session.party or {}) do
      if member ~= mon and okP and Pokemon.speciesOf then
        local memberSlot = Pokemon.speciesOf(member)
        if memberSlot then
          partySpecies[memberSlot] = true
          for _, typeId in ipairs(Pokemon.types(memberSlot)) do partyTypes[typeId] = true end
        end
      end
    end
    local chosen = ConditionalEvos.winner(group, {
      moves = moves, partySpecies = partySpecies, partyTypes = partyTypes,
      speciesSlot = function(name) return okP and Pokemon.speciesFromName(name) or nil end,
      rain = isRaining(),
      uses = type(mon.moveUses) == "table" and mon.moveUses or {},
      steps = tonumber(mon.stepsAsLead) or 0,
      coins = tonumber(type(session) == "table" and session.coins) or 0,
      gender = okP and Pokemon.gender and Pokemon.gender(slot, personality) or nil,
      terrain = ConditionalEvos.terrain(),
      recoil = tonumber(mon.recoilTaken) or 0,
      crits = tonumber(mon.critsThisBattle) or 0,
      hpLost = math.max(0, (tonumber(mon.maxHp or mon.maxhp) or 0) - (tonumber(mon.hp) or 0)),
      held = heldNumber(mon),
      night = isNight(ctx.session),
      dusk = isDusk(ctx.session),
      friendship = friendship(mon),
      personality = personality,
      nature = personality % 25,
    }, itemIndex)
    return chosen == mine
  end)
end

-- The engine's evolution_methods registry (engine 0.3.95+): every level-up, trade and item scan
-- asks a method's record `check(game, mon, view, trigger)`, and overriding a NATIVE method keeps
-- the species' rows numeric (other mods and the Pokedex keep reading them as before). Two
-- overrides, registered at load (ConditionalEvos.registerMethods):
--   * EVO_FRIENDSHIP_DAY / _NIGHT: friendship as the cart (220+), day or night from this mod's
--     clock (src/clock.lua: the player's choice, and the device on FireRed/LeafGreen, which
--     have no clock of their own)
--   * EVO_ITEM: the engine's own item check, plus a gender for the cross-generation Dawn Stone
--     pair (male Kirlia -> Gallade, female Snorunt -> Froslass); it covers using the item and
--     the Bag's "able to evolve" check alike
-- The gender rules come from the bridges' `gender` (Species.register), set by installItemGender.
ConditionalEvos._itemGender = {}

-- evolutions: the cross-generation bookkeeping (Species.register's `bridges`), whose steps carry
-- `gender`. Safe to call again (a reload replaces the rules).
function ConditionalEvos.installItemGender(evolutions)
  local rules = {}
  for _, step in ipairs(evolutions or {}) do
    if step.gender and step.sourceSlot and step.targetSlot then
      rules[step.sourceSlot] = rules[step.sourceSlot] or {}
      rules[step.sourceSlot][step.targetSlot] = step.gender
    end
  end
  ConditionalEvos._itemGender = rules
  return true
end

-- At load. opts: { isNight = fn(session) -> bool, log }
function ConditionalEvos.registerMethods(mod, opts)
  local okE, Evolution = pcall(require, "src.core.game3.evolution")
  local okP, Pokemon = pcall(require, "src.core.game3.pokemon")
  local methods = mod.content and mod.content.evolution_methods
  if not (okE and okP and methods and type(Evolution.nativeCheck) == "function") then
    if opts and opts.log then opts.log:warn("day/night friendship and Dawn Stone gender use the cart's rules: no evolution_methods registry") end
    return false
  end
  local isNight = opts and opts.isNight or function() return false end
  local function friendship(mon)
    return Pokemon.friendshipOf and Pokemon.friendshipOf(mon) or 0
  end
  local function byClock(night)
    return function(_, mon, _, trigger)
      if not (type(trigger) == "table" and trigger.kind == "levelup") then return false end
      if friendship(mon) < ConditionalEvos.FRIENDSHIP_NEEDED then return false end
      return isNight(trigger.session) == night
    end
  end
  local itemNative = Evolution.nativeCheck(Evolution.EVO_ITEM or 7)
  -- Two registered items with one name (ours DAWN_STONE 900, PlayNav's ST_DAWN_STONE 409,
  -- both "Dawn Stone"): the engine's item index is by name, lowest number first, so a
  -- record re-written on a reload may carry the other's number. Either one evolves.
  -- The party screen asks this for every slot, every frame, with a stone selected: once the
  -- registries are frozen (mods.loaded) the names come from one table built from one scan,
  -- the same answers the scan gives (the first named item with that number).
  local frozen, nameOfNum = false, nil
  if mod.events and mod.events.on then
    mod.events:on("mods.loaded", function() frozen, nameOfNum = true, nil end)
  end
  local function itemName(num)
    local items = mod.content and mod.content.items
    num = tonumber(num)
    if not (items and num) then return nil end
    if frozen and nameOfNum then return nameOfNum[num] end
    local okE, each = pcall(items.each, items)
    if not okE then return nil end
    local list = {}
    if type(each) == "function" then for id in each do list[#list + 1] = id end
    elseif type(each) == "table" then list = each end
    if frozen then
      local map = {}
      for _, id in ipairs(list) do
        local okG, r = pcall(items.get, items, id)
        local n = okG and type(r) == "table" and r.name and tonumber(r.index)
        if n and map[n] == nil then map[n] = (tostring(r.name):upper():gsub("[^A-Z0-9]", "")) end
      end
      nameOfNum = map
      return map[num]
    end
    for _, id in ipairs(list) do
      local okG, r = pcall(items.get, items, id)
      if okG and type(r) == "table" and tonumber(r.index) == num and r.name then
        return (tostring(r.name):upper():gsub("[^A-Z0-9]", ""))
      end
    end
    return nil
  end
  local function sameItem(view, trigger)
    if not (type(trigger) == "table" and trigger.kind == "item") then return false end
    local used = type(trigger.item) == "number" and trigger.item or tonumber(trigger.item)
    local a, b = itemName(view and view.param), itemName(used)
    return a ~= nil and a == b
  end
  -- the Linking Cord: used from the Bag it stands in for a trade, any trade - a plain one, or one
  -- holding an item (Porygon2 holding a Dubious Disc), whose held item the evolution then uses up
  -- as the trade would; real trades still work. Resolved by slug on every use, so another mod's
  -- LINKING_CORD counts too
  local tradeNative = Evolution.nativeCheck(Evolution.EVO_TRADE or 5)
  local tradeItemNative = Evolution.nativeCheck(Evolution.EVO_TRADE_ITEM or 6)
  local function heldItem(mon)
    local held = type(mon) == "table" and (mon.item or mon.heldItem)
    local n = tonumber(held)
    if n == nil and held ~= nil then
      local okI, ItemsData = pcall(require, "src.core.game3.items_data")
      if okI and type(ItemsData.toNumericId) == "function" then
        local okN, v = pcall(ItemsData.toNumericId, held)
        n = okN and tonumber(v) or nil
      end
    end
    return n or 0
  end
  -- the held item the row asks for: its number, or another item of the same name (the Dawn Stone
  -- case above: a re-written row may carry another mod's number for the same item)
  local function holdsRowItem(mon, view)
    local want, held = tonumber(view and view.param), heldItem(mon)
    if not want or want == 0 or held == 0 then return false end
    if held == want then return true end
    local a = itemName(want)
    return a ~= nil and a == itemName(held)
  end
  -- a Pokemon the cord just let through a held-item trade row: { [mon] = target slot }
  local cordTrades = setmetatable({}, { __mode = "k" })
  local itemIndex = opts and opts.itemIndex
  local function linkingCord(trigger)
    if not (itemIndex and type(trigger) == "table" and trigger.kind == "item") then return false end
    local cord = itemIndex("linking-cord")
    local used = tonumber(trigger.item)
    if used == nil and trigger.item ~= nil then
      local okI, ItemsData = pcall(require, "src.core.game3.items_data")
      if okI and type(ItemsData.toNumericId) == "function" then
        local okN, n = pcall(ItemsData.toNumericId, trigger.item)
        used = okN and tonumber(n) or nil
      end
    end
    return cord ~= nil and used ~= nil and used == cord
  end
  local ok, err = pcall(function()
    methods:override("EVO_TRADE", { check = function(game, mon, view, trigger)
      return tradeNative(game, mon, view, trigger) or linkingCord(trigger)
    end })
    methods:override("EVO_TRADE_ITEM", { check = function(game, mon, view, trigger)
      if tradeItemNative(game, mon, view, trigger) then return true end
      if linkingCord(trigger) and holdsRowItem(mon, view) then
        cordTrades[mon] = tonumber(view and view.speciesId)
        return true
      end
      return false
    end })
    methods:override("EVO_FRIENDSHIP_DAY", { check = byClock(false) })
    methods:override("EVO_FRIENDSHIP_NIGHT", { check = byClock(true) })
    methods:override("EVO_ITEM", { check = function(game, mon, view, trigger)
      if not (itemNative(game, mon, view, trigger) or sameItem(view, trigger)) then return false end
      local slot = Pokemon.speciesOf and Pokemon.speciesOf(mon)
      local want = slot and ConditionalEvos._itemGender[slot]
        and ConditionalEvos._itemGender[slot][tonumber(view and view.speciesId) or -1]
      if want then return Pokemon.gender(slot, tonumber(mon.personality) or 0) == want end
      return true
    end })
  end)
  if not ok and opts and opts.log then opts.log:warn("evolution method overrides failed: %s", tostring(err)) end
  -- the held item of a cord-made trade evolution goes, as a trade's does (Evolution.tradeTarget)
  if ok and mod.events and mod.events.on then
    mod.events:on("pokemon.evolved", function(ev)
      local mon = type(ev) == "table" and ev.mon
      local target = mon and cordTrades[mon]
      if not target then return end
      cordTrades[mon] = nil
      if ev.via == "item" and tonumber(ev.toSpeciesId) == target then
        mon.item, mon.heldItem = 0, 0
      end
    end)
  end
  return ok
end

ConditionalEvos.FRIENDSHIP_DAY, ConditionalEvos.FRIENDSHIP_NIGHT = 2, 3
ConditionalEvos.FRIENDSHIP_NEEDED = 220   -- the engine's own threshold (evolution.lua)
return ConditionalEvos
