-- New species and forms on HeartGold / SoulSilver and Black / White, through the engine's own registry
-- (mod.content.pokemon:register). The engine then has them everywhere: battles, the Boxes, saves,
-- the Pokedex, and every other mod on API 3.
--
-- index is the number a save holds: the slot this mod has on every game (National number + 64, the
-- starters of Generation X and the forms at theirs). It never changes.
local Species = {}

local EV_AT = 10

local EGGS = { EGG_MONSTER = 1, EGG_WATER_1 = 2, EGG_BUG = 3, EGG_FLYING = 4, EGG_GROUND = 5,
  EGG_FAIRY = 6, EGG_PLANT = 7, EGG_HUMANSHAPE = 8, EGG_WATER_3 = 9, EGG_MINERAL = 10,
  EGG_INDETERMINATE = 11, EGG_WATER_2 = 12, EGG_DITTO = 13, EGG_DRAGON = 14, EGG_NONE = 15 }
local EVS = { "hp", "attack", "defense", "speed", "spAttack", "spDefense" }
local TIMES = { EVO_FRIENDSHIP_DAY = "MORNDAY", EVO_FRIENDSHIP_NIGHT = "NITE" }

local floor = math.floor
local function u16(n) return string.char(n % 256, floor(n / 256) % 256) end
Species.u16 = u16

-- What differs between the cartridges; Black and White's is src/gen5/cartridge.lua.
--   last       its last species of its own
--   personal, learnsets   its files; decode(bytes) -> { { level =, move = } }, encode(rows) -> bytes
--   names, abilityNames   its text banks; abilities = the last ability it has
--   hidden     a species has a third, hidden ability
--   baseExp    the most a species may give; width = of a Pokedex line in pixels
--   sizes      the registry takes height and weight
--   mixedCase  its names are Snivy, not SNIVY
--   ownForms   Pokemon whose forms it has itself, by National number: those stay its own
Species.HEARTGOLD = {
  last = 493, personal = "a/0/0/2", learnsets = "a/0/3/3", names = 237, abilityNames = 720, abilities = 123,
  baseExp = 255, width = 222,
  ownForms = { [172] = true, [386] = true, [412] = true, [413] = true, [422] = true, [423] = true,
    [479] = true, [487] = true, [492] = true, [493] = true },
}
-- An entry has 9 bits for the move: a larger number follows an entry for move 0 (the engine's
-- MoveList.learned).
function Species.HEARTGOLD.decode(bytes)
  local rows, i = {}, 1
  while i < #bytes do
    local entry = bytes:byte(i) + 256 * bytes:byte(i + 1)
    if entry == 65535 then break end
    local move = entry % 512
    if move == 0 and i + 3 <= #bytes then
      i = i + 2
      move = bytes:byte(i) + 256 * bytes:byte(i + 1)
    end
    rows[#rows + 1] = { level = floor(entry / 512), move = move }
    i = i + 2
  end
  return rows
end
function Species.HEARTGOLD.encode(rows)
  local out = {}
  for _, row in ipairs(rows) do
    out[#out + 1] = u16(row.level * 512 + (row.move < 512 and row.move or 0))
    if row.move >= 512 then out[#out + 1] = u16(row.move) end
  end
  out[#out + 1] = u16(65535)
  if #out % 2 == 1 then out[#out + 1] = u16(0) end
  return table.concat(out)
end

-- "MR. RIME" as "Mr. Rime", "JANGMO-O" as "Jangmo-o"
function Species.title(text)
  text = text:lower():gsub("É", "é"):gsub("^%l", string.upper):gsub("([ %-])(%l)", function(gap, letter)
    return gap .. letter:upper()
  end)
  return (text:gsub("%-O$", "-o"))
end

local function evYield(yield)
  local n = 0
  for i, stat in ipairs(EVS) do n = n + (yield and yield[stat] or 0) * 4 ^ (i - 1) end
  return n
end

-- Fairy counts as Normal on an engine without room for the type
function Species.types(types, fairy)
  local out = {}
  for _, name in ipairs(types) do
    if name == "FAIRY" and not fairy then name = "NORMAL" end
    if out[1] ~= name and #out < 2 then out[#out + 1] = name end
  end
  return out
end

-- level-up moves this game has, ours included; nobody is left without a level-1 move
function Species.moves(learnset, moveId)
  local first, later = {}, {}
  for _, step in ipairs(learnset) do
    local id = moveId(step[2])
    if id and step[1] <= 1 then first[#first + 1] = id
    elseif id then later[#later + 1] = { level = step[1], move = id } end
  end
  if #first == 0 then first[1] = "TACKLE" end
  return first, later
end

-- The evolutions the cartridge can carry out: levels, friendship, trades, and the items it has.
-- Those with a condition of their own (step.when) or of one gender are left out.
function Species.evolutions(row, idOf, itemId)
  local out = {}
  for _, step in ipairs(row.evolutions or {}) do
    local evo = { species = idOf(step) }
    local item = step.item and itemId(step.item)
    if step.when or step.gender or not evo.species then evo = nil
    elseif step.method == "EVO_LEVEL" then evo.method, evo.level = "LEVEL", step.level
    elseif step.method == "EVO_FRIENDSHIP" or TIMES[step.method] then
      evo.method, evo.time = "FRIENDSHIP", TIMES[step.method]
    elseif step.method == "EVO_TRADE" then evo.method = "TRADE"
    elseif step.method == "EVO_TRADE_ITEM" and item then evo.method, evo.item = "TRADE", item
    elseif step.method == "EVO_ITEM" and item then evo.method, evo.item = "ITEM", item
    else evo = nil end
    if evo and #out < 7 then out[#out + 1] = evo end
  end
  return out
end

-- Modern Moves: a cartridge Pokemon's own list with today's moves added, those moveId knows. A
-- move in both comes at the earlier level; its own rows stay first at a level.
function Species.modernLearnset(cartridge, bytes, extra, moveId)
  local rows, at = cartridge.decode(bytes), {}
  for i, row in ipairs(rows) do
    row.order = i - 1
    at[row.move] = at[row.move] or row
  end
  for _, step in ipairs(extra) do
    local level, move = math.max(1, step[1]), step[2]
    if at[move] then at[move].level = math.min(at[move].level, level)
    elseif moveId(move) then
      at[move] = { level = level, move = move, order = #rows }
      rows[#rows + 1] = at[move]
    end
  end
  table.sort(rows, function(a, b)
    if a.level ~= b.level then return a.level < b.level end
    return a.order < b.order
  end)
  return cartridge.encode(rows)
end

-- edits[file] answers `build(index)` for members nobody has set. Returns a function that forgets
-- what was built, for when the answer changes.
local function lazy(cart, path, build)
  cart.edits = cart.edits or {}
  local rows = cart.edits[path] or {}
  cart.edits[path] = rows
  local built = {}
  setmetatable(rows, { __index = function(_, index)
    if type(index) ~= "number" then return nil end
    if built[index] == nil then built[index] = build(index) or false end
    return built[index] or nil
  end })
  return function() built = {} end
end

local function eachRow(read, folder, visit)
  local index = read(folder .. "/index.lua")
  -- a list of names, or of { file =, first =, last = }
  for _, shard in ipairs(index and (index.shards or index) or {}) do
    for _, row in ipairs(read(folder .. "/" .. (type(shard) == "table" and shard.file or shard)) or {}) do visit(row) end
  end
end

-- opts: cartridge (above), cart, ids (the engine's table of names), machines (the moves its machines teach), pokemon (the
-- registry), fairy (the type is there), itemNames (normalized name -> id, this mod's included),
-- read(path) -> table, wrap(text, width) -> lines, fits(name) (the HP box has room for it), message(bank, line) -> text, modern (Modern Moves on), log.
-- Returns bySlot[slot], byId[id], byDex[dex] = row, and the lists `sorted`, `forms` and `battle` (the forms that
-- only last for a battle, such as the Megas).
function Species.install(opts)
  local cart, ids, message, read, own = opts.cart, opts.ids, opts.message, opts.read, opts.cartridge
  local LAST = own.last
  local reg = { bySlot = {}, byId = {}, byDex = {}, sorted = {}, forms = {}, battle = {} }

  local cartNames, abilityNames, machines = {}, {}, {}
  for n = 1, LAST do cartNames[(message(own.names, n) or ""):upper()] = n end
  for n = 1, own.abilities do abilityNames[(message(own.abilityNames, n) or ""):lower()] = n end
  for _, move in ipairs(opts.machines) do machines[move] = true end
  local function moveId(n) return ids:name("move", n) end
  local function itemId(slug)
    if slug == "leek" then slug = "stick" end -- (its name on the DS)
    return opts.itemNames[(slug:upper():gsub("%W", ""))]
  end

  local modern, cartSteps = {}, {}
  local function take(row, list)
    local entry = {}
    for key, value in pairs(row) do entry[key] = value end
    reg.bySlot[entry.slot], reg.byId[entry.id] = entry, entry
    list[#list + 1] = entry
    return entry
  end
  eachRow(read, "data/gen12/species", function(row)
    if row.dex <= LAST then
      modern[row.dex] = row.learnset
      if row.dex > 251 then cartSteps[row.dex] = row.evolutions end -- crossgen.lua has those before
    else reg.byDex[row.dex] = take(row, reg.sorted) end
  end)
  for _, row in ipairs(read("data/gen12/modern.lua") or {}) do modern[row.dex] = row.learnset end
  for _, row in ipairs(read("data/gen12/forms.lua") or {}) do
    if not own.ownForms[row.baseDex] then take(row, row.battleOnly and reg.battle or reg.forms) end
  end
  table.sort(reg.sorted, function(a, b) return a.dex < b.dex end)
  table.sort(reg.forms, function(a, b) return a.slot < b.slot end)
  table.sort(reg.battle, function(a, b) return a.slot < b.slot end)

  local extra = {}
  eachRow(read, "data/gen12/api/species", function(row) extra[row.dex] = row end)
  for _, row in ipairs(read("data/gen12/api/forms.lua") or {}) do extra[row.id] = row end
  -- the closest ability a Gen 3 game has, for those newer than this one. 76 and 77 are the other way
  -- round there: its Air Lock is 77.
  local closest = {}
  local function mapped(row) closest[row.id] = row.abilities end
  eachRow(read, "data/species", mapped)
  for _, row in ipairs(read("data/species/forms.lua") or {}) do mapped(row) end
  local function more(row) return extra[row.baseSpecies and row.id or row.dex] or {} end
  local function abilities(row)
    local out = {}
    for _, ability in ipairs(more(row).abilities or {}) do
      local n = not ability.hidden and abilityNames[ability.name:lower()]
      if n and out[1] ~= n and #out < 2 then out[#out + 1] = n end
    end
    if #out == 0 then
      for _, n in ipairs(closest[row.id] or {}) do
        n = n == 77 and 76 or n
        if n >= 1 and n <= own.abilities and out[1] ~= n and #out < 2 then out[#out + 1] = n end
      end
    end
    if own.hidden and #out > 0 then
      for _, ability in ipairs(more(row).abilities or {}) do
        local n = ability.hidden and abilityNames[ability.name:lower()]
        if n then out[2], out[3] = out[2] or 0, n end
      end
    end
    return #out > 0 and out or nil
  end
  -- What each of ours really has: slot -> { first, second, hidden }, by National number. A record can't say it
  -- (one byte, and only the cartridge's own there); abilities.lua gives it in battle. R: ability_rules.lua
  function reg.abilities(R)
    local out = {}
    for slot, row in pairs(reg.bySlot) do
      local one, two, hidden = R.own(more(row).abilities)
      if one or hidden then out[slot] = { one or hidden, two, hidden } end
      -- (PokeAPI has these with the Ability from before they Terastallized)
      if row.id:find("^OGERPON.*_TERA$") then out[slot] = { R.number.EMBODY_ASPECT } end
    end
    return out
  end
  -- species number -> its hidden Ability, the cartridge's own too
  function reg.hidden(R)
    return function(slot)
      local _, _, hidden = R.own(more(reg.bySlot[slot] or { dex = slot }).abilities)
      return hidden
    end
  end
  local function known(list, allowed)
    local out, seen = {}, {}
    for _, n in ipairs(list) do
      local id = (not allowed or allowed[n]) and not seen[n] and moveId(n)
      if id then out[#out + 1], seen[n] = id, true end
    end
    return out
  end

  -- a cartridge Pokemon keeps its National number as its slot
  function reg.slotOf(dex)
    if not dex then return nil end
    if dex <= LAST then return dex end
    return reg.byDex[dex] and reg.byDex[dex].slot
  end
  local function idOf(step)
    if step.targetForm then return reg.byId[step.targetForm] and step.targetForm end
    return step.target and (step.target <= LAST and ids:name("species", step.target)
      or reg.byDex[step.target] and reg.byDex[step.target].id) or nil
  end
  reg.idOf = idOf

  -- the entry's box has three lines
  local function pages(text)
    local lines = opts.wrap((tostring(text or ""):gsub("%s+", " ")), own.width)
    return table.concat(lines, "\n", 1, math.min(#lines, 3))
  end
  -- the name in full, where there is room for it
  local function longName(row)
    local full = Species.title(row.fullName or row.name)
    return (not opts.fits or opts.fits(full)) and full or Species.title(row.name)
  end
  local function register(row)
    -- what the record leaves out is its stand-in's; a form of the cartridge's own has that one
    local base = row.baseSpecies and row.baseDex <= LAST and row.baseDex
      or cartNames[row.proxy and row.proxy.gen2 or ""] or cartNames[row.proxy and row.proxy.gen1 or ""] or 132
    row.standIn = base
    local api = more(row)
    -- The registry has no field for the effort values: they are in the bytes it starts from.
    if api.evYield then
      local bytes = cart:member(own.personal, base)
      cart.edits = cart.edits or {}
      cart.edits[own.personal] = cart.edits[own.personal] or {}
      -- (its upper four bits are not yields)
      local flags = floor(bytes:byte(EV_AT + 2) / 16) * 4096
      cart.edits[own.personal][row.slot] = bytes:sub(1, EV_AT) .. u16(evYield(api.evYield) + flags) .. bytes:sub(EV_AT + 3)
    end
    local teach = {}
    for _, list in ipairs({ row.teach or {}, api.movesByMethod and api.movesByMethod.machine or {} }) do
      for _, n in ipairs(list) do teach[#teach + 1] = n end
    end
    local eggs, first, later = {}, Species.moves(row.learnset, moveId)
    for i, name in ipairs(row.eggGroups or {}) do if i <= 2 then eggs[i] = EGGS[name] or 15 end end
    local holds = opts.wildItems and (row.baseSpecies and opts.wildItems.forms[row.id]
      or not row.baseSpecies and opts.wildItems.species[row.dex]) or {}
    local entry = row.dexEntry
    local text = entry and entry.text
    if type(text) == "table" then text = table.concat(text, " ") end
    return opts.pokemon:register(row.id, {
      base = ids:name("species", base), index = row.slot, dex = row.dex,
      name = own.mixedCase and longName(row) or row.name,
      types = Species.types(row.types, opts.fairy), baseStats = row.baseStats, catchRate = row.catchRate,
      baseExp = math.min(own.baseExp, row.baseExp), growthRate = row.growthRate, genderRatio = row.genderRatio,
      eggCycles = row.eggCycles, friendship = row.friendship, eggGroups = #eggs > 0 and eggs or nil,
      abilities = abilities(row), level1Moves = first, learnset = later, evolutions = {},
      tmhm = known(teach, machines), eggMoves = known(row.eggMoves or {}), itemCommon = holds.common and itemId(holds.common) or false, itemRare = holds.rare and itemId(holds.rare) or false,
      dexEntry = entry and { kind = Species.title(entry.kind) .. " Pokémon",
        text = pages(text), height = own.sizes and entry.height or nil, weight = own.sizes and entry.weight or nil }
        -- a form has no words of its own, but its own size: what a battle takes the weight from
        or own.sizes and row.weight and { height = row.height, weight = row.weight } or nil,
    })
  end

  local refused = 0
  local function refuse(row, why)
    refused = refused + 1
    if refused <= 5 then opts.log:warn("DS preview: %s: %s", row.id, tostring(why)) end
  end
  for _, list in ipairs({ reg.sorted, reg.forms, reg.battle }) do
    for i = #list, 1, -1 do
      local row = list[i]
      local ok, done, why = pcall(register, row)
      if not (ok and done) then
        refuse(row, ok and why or done)
        table.remove(list, i)
        reg.bySlot[row.slot], reg.byId[row.id] = nil, nil
        if reg.byDex[row.dex] == row then reg.byDex[row.dex] = nil end
      end
    end
  end
  -- What evolutions.lua registers now that every species is there: the rows the cartridge has a method
  -- for, and the new evolutions of its own Pokemon.
  function reg.plain(steps) return Species.evolutions({ evolutions = steps }, idOf, itemId) end
  reg.sources = {}
  local bySource = {}
  local function newer(dex, steps)
    for _, step in ipairs(steps) do
      if step.targetForm and reg.byId[step.targetForm] or (step.target or 0) > LAST then
        if not bySource[dex] then
          bySource[dex] = { id = ids:name("species", dex), slot = dex, evolutions = {} }
          reg.sources[#reg.sources + 1] = bySource[dex]
        end
        table.insert(bySource[dex].evolutions, step)
      end
    end
  end
  for _, step in ipairs(read("data/gen12/crossgen.lua") or {}) do newer(step.source, { step }) end
  for dex, steps in pairs(cartSteps) do newer(dex, steps) end
  table.sort(reg.sources, function(a, b) return a.slot < b.slot end)

  do
    local on = opts.modern
    local forget = lazy(cart, own.learnsets, function(slot)
      if on and modern[slot] then return Species.modernLearnset(own, cart:archive(own.learnsets).member(slot), modern[slot], moveId) end
    end)
    -- the player changed the setting
    function reg.setModern(value)
      if on == value then return end
      on = value
      forget()
    end
  end
  return reg
end

-- The new evolutions of the cartridge's own Pokemon, as src/api.lua's `bridges`.
function Species.bridges(reg)
  local out = {}
  for _, source in ipairs(reg.sources) do
    for _, step in ipairs(source.evolutions) do
      local target = reg.idOf(step)
      if target then
        out[#out + 1] = { species = target, sourceId = source.id, sourceDex = source.slot, method = step.method,
          level = step.level }
      end
    end
  end
  return out
end

-- The records src/api.lua reads, of `list` (reg.sorted or reg.forms). Every evolution is listed: a caller
-- asks which species belong together.
function Species.records(reg, list)
  local out = {}
  for i, row in ipairs(list) do
    local steps = {}
    for _, step in ipairs(row.evolutions or {}) do
      local target = reg.idOf(step)
      if target then steps[#steps + 1] = { species = target, method = step.method, level = step.level } end
    end
    out[i] = { id = row.id, dex = row.dex, slot = row.slot, name = row.name, legendary = row.legendary,
      mythical = row.mythical, ultraBeast = row.ultraBeast, evolutions = steps,
      baseSpecies = row.baseSpecies, form = row.form, baseDex = row.baseDex }
  end
  return out
end

-- The forms that only last for a battle, in slot order.
function Species.battleForms(reg)
  local out = {}
  for i, row in ipairs(reg.battle) do out[i] = { id = row.id, slot = row.slot, baseSpecies = row.baseSpecies } end
  return out
end

return Species
