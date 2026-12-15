-- What wild Pokemon of the newer species hold (data/wild_items.lua, tools/build_wild_items.py).
-- The engines already roll it from the species: Gen 3 from its meta (itemCommon half the time,
-- itemRare 1 in 20), Gold from its record's two items. Only this mod's own species and forms are
-- given any: the cart's stay as they are. Red to Yellow have no wild held items.
--
--   W.gen3(meta, rows, itemIndex, slots)     meta = Pokemon's species table by slot; slots =
--     { species = { { dex, slot } }, forms = { { id, slot } } } -> how many hold something
--   W.gold(pokemon, rows, itemId, ids)       pokemon = data.pokemon; ids = { species = { [dex] = id },
--     forms = { id } } -> how many
local W = {}

local function each(rows, list, fn)
  local n = 0
  for _, e in ipairs(list) do
    local row = rows[e.key]
    if row and fn(row, e) then n = n + 1 end
  end
  return n
end

function W.gen3(meta, rows, itemIndex, slots)
  local function put(row, e)
    local m = meta[e.slot]
    if type(m) ~= "table" then return false end
    local common, rare = row.common and itemIndex(row.common), row.rare and itemIndex(row.rare)
    if not (common or rare) then return false end
    m.itemCommon, m.itemRare = tonumber(common) or 0, tonumber(rare) or 0
    return true
  end
  local species, forms = {}, {}
  for _, s in ipairs(slots.species or {}) do species[#species + 1] = { key = s.dex, slot = s.slot } end
  for _, f in ipairs(slots.forms or {}) do forms[#forms + 1] = { key = f.id, slot = f.slot } end
  return each(rows.species or {}, species, put) + each(rows.forms or {}, forms, put)
end

function W.gold(pokemon, rows, itemId, ids)
  local function put(row, e)
    local r = pokemon[e.id]
    if type(r) ~= "table" then return false end
    local common, rare = row.common and itemId(row.common), row.rare and itemId(row.rare)
    if not (common or rare) then return false end
    r.items = { common or nil, rare or nil }
    if not common then r.items = { [2] = rare } end
    return true
  end
  local species, forms = {}, {}
  for dex, id in pairs(ids.species or {}) do species[#species + 1] = { key = dex, id = id } end
  for _, id in ipairs(ids.forms or {}) do forms[#forms + 1] = { key = id, id = id } end
  return each(rows.species or {}, species, put) + each(rows.forms or {}, forms, put)
end

return W
