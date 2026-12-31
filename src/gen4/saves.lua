-- Saves from the first builds of the Gen 4 preview. The engine took no species of a mod then, so ours
-- waited in modData.national_dex_gen3.gen4 while the file was written. The engine keeps them itself
-- since 0.4.27: this moves what such a save still holds into the party, the Boxes and the Pokedex.
local Saves = {}

local PARTY, BOXES = 6, 540

-- raw: the save as `save.loading` hands it over. Returns how many Pokemon came back; one that this
-- version doesn't have, or with no room, stays where it is.
function Saves.migrate(raw, reg)
  local bucket = type(raw) == "table" and type(raw.modData) == "table" and raw.modData.national_dex_gen3
  local own = type(bucket) == "table" and bucket.gen4
  if type(own) ~= "table" then return 0 end
  raw.party, raw.box = raw.party or {}, raw.box or {}
  local left, placed = {}, 0
  for _, entry in ipairs(own.mons or {}) do
    local row, record = reg.byId[entry.id], entry.record
    local list = entry.list == "party" and #raw.party < PARTY and raw.party or #raw.box < BOXES and raw.box
    if row and type(record) == "table" and list then
      record.species = row.slot
      -- its cell in the Boxes may hold another by now; the game then finds a free one
      for _, other in ipairs(raw.box) do
        if record.pcSlot and other.pcSlot == record.pcSlot then record.pcSlot = nil end
      end
      local at = entry.list == "party" and list == raw.party and tonumber(entry.index) or #list + 1
      table.insert(list, math.max(1, math.min(at, #list + 1)), record)
      placed = placed + 1
    else left[#left + 1] = entry end
  end
  local waiting = {}
  for name, rows in pairs(own.dex or {}) do
    raw[name] = raw[name] or {}
    for id, value in pairs(rows) do
      local row = reg.byId[id]
      if row then raw[name][tostring(row.slot)] = value
      else waiting[name] = waiting[name] or {}; waiting[name][id] = value end
    end
  end
  own.mons, own.dex = #left > 0 and left or nil, next(waiting) and waiting or nil
  if next(own) == nil then bucket.gen4 = nil end
  return placed
end

return Saves
