-- Our species under their names in the engine's own species list on HeartGold / SoulSilver, so
-- every mod on API 3 meets them as it meets the cartridge's: mod.content.pokemon lists, reads and
-- patches them, encounter.roll and pokemon.receive take their ids, and events name them.
--
-- The engine keeps one table of names for a cartridge (src/mods/gen4/Ids.lua) and lists 1-493 from
-- its species codec (src/mods/gen4/Content.lua). The codec outlives a session: it asks `hub`, set
-- only while one is open.
local Registry = {}

-- reg: src/gen4/species.lua's. Returns a function that ends it.
function Registry.install(cart, reg, require)
  local Ids = require("src.mods.gen4.Ids")
  local codec = require("src.mods.gen4.Content").pokemon
  local ids = Ids.of(cart)
  local names, numbers = ids.names.species, ids.numbers.species
  for _, row in ipairs(reg.sorted) do
    if numbers[row.id] and numbers[row.id] ~= row.slot then error("two species are " .. row.id, 0) end
    names[row.slot], numbers[row.id] = row.id, row.slot
  end

  local hub = codec.__ndxSpecies
  if not hub then
    hub = {}
    local list, read = codec.ids, codec.read
    if type(read) ~= "function" then error("the species codec has changed", 0) end
    codec.__ndxSpecies = hub
    codec.ids = function(ctx)
      local out = {}
      if list then
        out = list(ctx)
      else
        for number = 1, codec.count do out[#out + 1] = ctx:id("species", number) end
      end
      if hub.reg and ctx.game.cart == hub.cart then
        for _, row in ipairs(hub.reg.sorted) do out[#out + 1] = row.id end
      end
      return out
    end
    -- the number is the National one; index and native.slot are the session's slot
    codec.read = function(ctx, number)
      local out = read(ctx, number)
      local row = hub.reg and hub.reg.bySlot[number]
      if row and out then out.dex, out.native.slot = row.dex, row.slot end
      return out
    end
  end
  hub.reg, hub.cart = reg, cart
  return function() if hub.reg == reg then hub.reg, hub.cart = nil, nil end end
end

-- the records src/api.lua reads. Every evolution is listed, also those HeartGold can't carry out
-- yet: a caller asks which species belong together.
function Registry.records(reg, idOf)
  local out = {}
  for i, row in ipairs(reg.sorted) do
    local steps = {}
    for _, step in ipairs(row.evolutions or {}) do
      local target = idOf(step.target)
      if target then steps[#steps + 1] = { species = target, method = step.method, level = step.level } end
    end
    out[i] = { id = row.id, dex = row.dex, slot = row.slot, name = row.name, legendary = row.legendary,
      mythical = row.mythical, ultraBeast = row.ultraBeast, evolutions = steps }
  end
  return out
end

return Registry
