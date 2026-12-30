-- New species on HeartGold / SoulSilver. The mod API can only change the cartridge's own species, so
-- these go in through the cartridge object: `cart.edits[file][member]` is asked before the file, and
-- `cart.words[bank][line]` before the text. Both belong to one session's cartridge.
--
-- Nothing is built until the game asks for it: each file's edits answer from __index.
-- Slots are session numbers only (dex + 64, clear of the cartridge's 1-507): saves name a species by
-- its id (src/gen4/saves.lua), so this numbering can change.
local Species = {}

-- the game packs species + 1000 x form in one number, so a slot stays under 1000
Species.FIRST, Species.LAST = 494, 935
Species.CART_LAST, Species.MOVE_LAST = 493, 467

local PERSONAL, LEARNSETS, EVOLUTIONS = "a/0/0/2", "a/0/3/3", "a/0/3/4"
local PICTURES, HEIGHTS, ICONS, FOOTPRINTS = "a/0/0/4", "a/0/0/5", "a/0/2/0", "a/0/6/9"
local NAMES = 237
local ICON_OFFSET, FOOTPRINT_OFFSET = 7, 3

local TYPES = { NORMAL = 0, FIGHTING = 1, FLYING = 2, POISON = 3, GROUND = 4, ROCK = 5, BUG = 6,
  GHOST = 7, STEEL = 8, FIRE = 10, WATER = 11, GRASS = 12, ELECTRIC = 13, PSYCHIC = 14, ICE = 15,
  DRAGON = 16, DARK = 17 }
local GROWTH = { MEDIUM_FAST = 0, ERRATIC = 1, FLUCTUATING = 2, MEDIUM_SLOW = 3, FAST = 4, SLOW = 5 }
local EGGS = { EGG_MONSTER = 1, EGG_WATER_1 = 2, EGG_BUG = 3, EGG_FLYING = 4, EGG_GROUND = 5,
  EGG_FAIRY = 6, EGG_PLANT = 7, EGG_HUMANSHAPE = 8, EGG_WATER_3 = 9, EGG_MINERAL = 10,
  EGG_INDETERMINATE = 11, EGG_WATER_2 = 12, EGG_DITTO = 13, EGG_DRAGON = 14, EGG_NONE = 15 }
local EVS = { "hp", "attack", "defense", "speed", "spAttack", "spDefense" }
local LEVEL_UP = 4

local floor = math.floor
local function u16(n) return string.char(n % 256, floor(n / 256) % 256) end

local function evYield(yield)
  local n = 0
  for i, stat in ipairs(EVS) do n = n + (yield and yield[stat] or 0) * 4 ^ (i - 1) end
  return n
end

-- the 44 bytes of a species. No machine bits yet: it learns no TM.
function Species.personal(row, abilities)
  local s, types, eggs = row.baseStats, row.types, row.eggGroups or {}
  local first = TYPES[types[1]] or 0
  return string.char(s.hp, s.attack, s.defense, s.speed, s.specialAttack, s.specialDefense,
      first, types[2] and TYPES[types[2]] or first, row.catchRate, math.min(255, row.baseExp))
    .. u16(evYield(row.evYield)) .. u16(0) .. u16(0)
    .. string.char(row.genderRatio, row.eggCycles, row.friendship, GROWTH[row.growthRate] or 0,
      EGGS[eggs[1]] or 15, EGGS[eggs[2] or eggs[1]] or 15, abilities[1] or 0, abilities[2] or 0,
      0, row.color or 0, 0, 0)
    .. string.rep("\0", 16)
end

-- level-up moves the cartridge has, in level order; nobody is left without a level-1 move
function Species.learnset(row)
  local out, first = {}, false
  for _, step in ipairs(row.learnset) do
    if step[2] <= Species.MOVE_LAST then
      if step[1] <= 1 then first = true end
      out[#out + 1] = u16(math.max(1, step[1]) * 512 + step[2])
    end
  end
  if not first then table.insert(out, 1, u16(512 + 33)) end
  out[#out + 1] = u16(65535)
  if #out % 2 == 1 then out[#out + 1] = u16(0) end
  return table.concat(out)
end

-- Modern Moves: a cartridge Pokemon's own list with today's moves added, those the cartridge has. A
-- move in both comes at the earlier level; its own rows stay first at a level.
function Species.modernLearnset(bytes, extra)
  local rows, at = {}, {}
  for i = 1, #bytes - 1, 2 do
    local entry = bytes:byte(i) + 256 * bytes:byte(i + 1)
    if entry == 65535 then break end
    local row = { level = floor(entry / 512), move = entry % 512, order = #rows }
    rows[#rows + 1] = row
    at[row.move] = at[row.move] or row
  end
  for _, step in ipairs(extra) do
    local level, move = math.max(1, step[1]), step[2]
    if at[move] then at[move].level = math.min(at[move].level, level)
    elseif move <= Species.MOVE_LAST then
      at[move] = { level = level, move = move, order = #rows }
      rows[#rows + 1] = at[move]
    end
  end
  table.sort(rows, function(a, b)
    if a.level ~= b.level then return a.level < b.level end
    return a.order < b.order
  end)
  local out = {}
  for i, row in ipairs(rows) do out[i] = u16(row.level * 512 + row.move) end
  out[#out + 1] = u16(65535)
  if #out % 2 == 1 then out[#out + 1] = u16(0) end
  return table.concat(out)
end

-- seven rows of method, value and target. Level-ups only for now.
function Species.evolutions(row, slotOf)
  local out = {}
  for _, step in ipairs(row.evolutions or {}) do
    local target = slotOf(step.target)
    if step.method == "EVO_LEVEL" and not step.when and target and #out < 7 then
      out[#out + 1] = u16(LEVEL_UP) .. u16(step.level) .. u16(target)
    end
  end
  while #out < 7 do out[#out + 1] = u16(0) .. u16(0) .. u16(0) end
  return table.concat(out) .. u16(0)
end

-- edits[file] answers `build(index)` for members nobody has set; false from it means "not ours"
local function lazy(cart, path, build)
  cart.edits = cart.edits or {}
  local rows = cart.edits[path] or {}
  cart.edits[path] = rows
  setmetatable(rows, { __index = function(t, index)
    local value = type(index) == "number" and build(index) or nil
    if value then rawset(t, index, value) end
    return value
  end })
end

local function eachRow(read, folder, from, visit)
  local index = read(folder .. "/index.lua")
  -- a list of names, or of { file =, first =, last = } by National number
  for _, shard in ipairs(index and (index.shards or index) or {}) do
    local file = type(shard) == "table" and shard.file or shard
    local wanted = type(shard) ~= "table" or shard.last >= from and shard.first <= Species.LAST
    for _, row in ipairs(wanted and read(folder .. "/" .. file) or {}) do visit(row) end
  end
end

-- opts: cart, read(path) -> table, message(bank, line) -> text, modern (Modern Moves on). Returns the registry:
--   bySlot[slot], byId[id], byDex[dex] = row (id, name, dex, slot, ...)
function Species.install(opts)
  local cart, message = opts.cart, opts.message
  local reg = { bySlot = {}, byId = {}, byDex = {}, sorted = {}, count = 0 }

  local cartNames, abilityNames = {}, {}
  for n = 1, Species.CART_LAST do cartNames[(message(NAMES, n) or ""):upper()] = n end
  for n = 1, 123 do abilityNames[(message(720, n) or ""):lower()] = n end

  local modern = {}
  if opts.modern then
    for _, row in ipairs(opts.read("data/gen12/modern.lua") or {}) do modern[row.dex] = row.learnset end
  end
  eachRow(opts.read, "data/gen12/species", opts.modern and 1 or Species.FIRST, function(row)
    if opts.modern and row.dex <= Species.CART_LAST and not row.baseSpecies then
      modern[row.dex] = modern[row.dex] or row.learnset
    end
    if row.dex < Species.FIRST or row.dex > Species.LAST or row.baseSpecies then return end
    local entry = {}
    for key, value in pairs(row) do entry[key] = value end
    entry.standIn = cartNames[row.proxy and row.proxy.gen2 or ""]
      or cartNames[row.proxy and row.proxy.gen1 or ""] or 132
    reg.bySlot[entry.slot], reg.byId[entry.id], reg.byDex[entry.dex] = entry, entry, entry
    reg.count = reg.count + 1
    reg.sorted[reg.count] = entry
  end)
  eachRow(opts.read, "data/gen12/api/species", Species.FIRST, function(row)
    local entry = reg.byDex[row.dex]
    if not entry then return end
    entry.evYield, entry.abilityIds = row.evYield, {}
    for _, ability in ipairs(row.abilities or {}) do
      local id = not ability.hidden and abilityNames[ability.name:lower()]
      if id then entry.abilityIds[#entry.abilityIds + 1] = id end
    end
  end)

  for _, row in ipairs(reg.sorted) do row.color = cart:member(PERSONAL, row.standIn):byte(26) end
  table.sort(reg.sorted, function(a, b) return a.dex < b.dex end)

  -- a cartridge Pokemon keeps its National number as its slot
  function reg.slotOf(dex)
    if not dex then return nil end -- an evolution into a form, which this game has none of
    if dex <= Species.CART_LAST then return dex end
    return reg.byDex[dex] and reg.byDex[dex].slot
  end

  local function own(build)
    return function(slot)
      local row = reg.bySlot[slot]
      return row and build(row)
    end
  end
  -- a stand-in's members, `size` to a species
  local function borrowed(path, size, offset)
    return function(index)
      local slot, part = floor((index - offset) / size), (index - offset) % size
      local row = reg.bySlot[slot]
      return row and cart:member(path, row.standIn * size + part + offset)
    end
  end
  lazy(cart, PERSONAL, own(function(row) return Species.personal(row, row.abilityIds or {}) end))
  local newer = own(Species.learnset)
  lazy(cart, LEARNSETS, function(slot)
    if modern[slot] then return Species.modernLearnset(cart:archive(LEARNSETS).member(slot), modern[slot]) end
    return newer(slot)
  end)
  lazy(cart, EVOLUTIONS, own(function(row) return Species.evolutions(row, reg.slotOf) end))
  lazy(cart, PICTURES, borrowed(PICTURES, 6, 0))
  lazy(cart, HEIGHTS, borrowed(HEIGHTS, 4, 0))
  lazy(cart, ICONS, borrowed(ICONS, 1, ICON_OFFSET))
  lazy(cart, FOOTPRINTS, borrowed(FOOTPRINTS, 1, FOOTPRINT_OFFSET))

  cart.words = cart.words or {}
  cart.words[NAMES] = cart.words[NAMES] or {}
  for slot, row in pairs(reg.bySlot) do
    cart.words[NAMES][slot] = row.name
  end
  return reg
end

return Species
