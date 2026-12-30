-- Our Pokemon in a HeartGold / SoulSilver save. Continue refuses a save whose party or Boxes hold a
-- species past #493, so one written as it is could not be opened again without this mod. The file
-- therefore never holds one: for the write they move to this mod's own part of the save
-- (modData.national_dex_gen3.gen4), under their id, and go back to their places afterwards. Without
-- the mod the save opens with those places empty, and they return with the mod.
--
-- The seams are the engine's: SaveData.save / writeSlot (the write), Profile.open (the read) and
-- SaveCheck.check / record (its own questions, which stop at #493).
local Saves = {}

local MOD, KEY = "national_dex_gen3", "gen4"
local PARTY, BOXES = 6, 540
-- the Pokedex lists kept by species number
local DEX = { "seen", "caught", "seenGenders", "seenForms", "caughtForms", "dexLanguages" }

local function lists(p)
  return { { "party", p.party }, { "box", p.box }, { "daycare", type(p.daycare) == "table" and p.daycare.mons } }
end

local function stash(p, create)
  local data = p.modData
  if type(data) ~= "table" then
    if not create then return end
    data = {}
    p.modData = data
  end
  local bucket = data[MOD]
  if type(bucket) ~= "table" then
    if not create then return end
    bucket = {}
    data[MOD] = bucket
  end
  local own = bucket[KEY]
  if type(own) ~= "table" then
    if not create then return end
    own = {}
    bucket[KEY] = own
  end
  return own
end

function Saves.new(reg)
  local S = {}

  function S.owns(record) return type(record) == "table" and reg.bySlot[record.species] ~= nil end

  -- Moves ours out of `p`. Returns a function that puts everything back exactly, or nil when there
  -- is nothing to move. What an earlier Continue could not place stays stored.
  function S.split(p)
    local mons, dex, undo = {}, {}, {}
    for _, list in ipairs(lists(p)) do
      local name, records = list[1], list[2]
      if type(records) == "table" then
        local kept, all = {}, {}
        for i, record in ipairs(records) do
          all[i] = record
          if S.owns(record) then
            local copy = {}
            for key, value in pairs(record) do copy[key] = value end
            copy.species = nil
            mons[#mons + 1] = { list = name, index = i, id = reg.bySlot[record.species].id, record = copy }
          else kept[#kept + 1] = record end
        end
        if #kept < #all then
          for i = 1, #all do records[i] = kept[i] end
          undo[#undo + 1] = function() for i = 1, #all do records[i] = all[i] end end
        end
      end
    end
    for _, name in ipairs(DEX) do
      local rows = p[name]
      if type(rows) == "table" then
        local moved = {}
        for key, value in pairs(rows) do
          local row = reg.bySlot[tonumber(key)]
          if row then moved[key], dex[name] = value, dex[name] or {}; dex[name][row.id] = value end
        end
        for key in pairs(moved) do rows[key] = nil end
        if next(moved) then
          undo[#undo + 1] = function() for key, value in pairs(moved) do rows[key] = value end end
        end
      end
    end
    if #undo == 0 then return nil end
    local own = stash(p, true)
    local oldMons, oldDex = own.mons, own.dex
    for _, left in ipairs(oldMons or {}) do mons[#mons + 1] = left end
    for name, rows in pairs(oldDex or {}) do
      dex[name] = dex[name] or {}
      for id, value in pairs(rows) do if dex[name][id] == nil then dex[name][id] = value end end
    end
    own.mons, own.dex = #mons > 0 and mons or nil, next(dex) and dex or nil
    return function()
      own.mons, own.dex = oldMons, oldDex
      for _, back in ipairs(undo) do back() end
    end
  end

  -- Puts what a save has stored back into its places. A place that has been taken since (the save
  -- was played without the mod) moves up; a full party sends it to the Boxes. One whose species this
  -- version doesn't have, or with no room anywhere, stays stored. Returns how many came back.
  function S.merge(p)
    local own = stash(p)
    if not own then return 0 end
    local left, placed = {}, 0
    for _, entry in ipairs(own.mons or {}) do
      local row = reg.byId[entry.id]
      local record, done = entry.record, false
      if row and type(record) == "table" then
        record.species = row.slot
        local function put(records, max, index)
          if type(records) ~= "table" or #records >= max then return false end
          table.insert(records, math.max(1, math.min(index, #records + 1)), record)
          return true
        end
        if entry.list == "party" then done = put(p.party, PARTY, entry.index)
        elseif entry.list == "daycare" then
          done = type(p.daycare) == "table" and put(p.daycare.mons, 2, entry.index)
        end
        if not done then
          p.box = p.box or {}
          -- its cell in the Boxes may hold another by now; the game then finds a free one
          for _, other in ipairs(p.box) do
            if record.pcSlot and other.pcSlot == record.pcSlot then record.pcSlot = nil end
          end
          done = put(p.box, BOXES, entry.list == "box" and entry.index or #p.box + 1)
        end
        if not done then record.species = nil end
      end
      if done then placed = placed + 1 else left[#left + 1] = entry end
    end
    own.mons = #left > 0 and left or nil
    local dexLeft = {}
    for name, rows in pairs(own.dex or {}) do
      p[name] = p[name] or {}
      for id, value in pairs(rows) do
        local row = reg.byId[id]
        if row then p[name][tostring(row.slot)] = value
        else dexLeft[name] = dexLeft[name] or {}; dexLeft[name][id] = value end
      end
    end
    own.dex = next(dexLeft) and dexLeft or nil
    return placed
  end

  -- What SaveCheck asks of a Pokemon, for one of ours: true, or nil and why.
  function S.check(cart, record, Roster)
    local function whole(n, min, max) return type(n) == "number" and n % 1 == 0 and n >= min and n <= max end
    if not whole(record.level, 1, 100) then return nil, "level must be 1 to 100" end
    if type(record.moves) ~= "table" or #record.moves > 4 or #record.moves == 0 and not record.egg then
      return nil, "moves must be a list of 1 to 4 moves"
    end
    for _, id in ipairs(record.moves) do
      if not whole(id, 1, 467) then return nil, "has a bad move number: " .. tostring(id) end
    end
    local spare = {}
    for key, value in pairs(record) do spare[key] = value end
    spare.pp = {}
    for key, value in pairs(record.pp or {}) do spare.pp[key] = value end
    local built, mon = pcall(Roster.mon, cart, spare)
    if not built then return nil, "can't be built: " .. tostring(mon) end
    if record.maxHp and record.maxHp ~= mon.maxHp then return nil, "maxHp must be " .. mon.maxHp end
    if record.hp and not whole(record.hp, 0, mon.maxHp) then return nil, "hp must be 0 to " .. mon.maxHp end
    return true
  end

  return S
end

-- The wraps are on modules that outlive a session, so they ask `hub.saves`, which only an open
-- HeartGold / SoulSilver session with this mod sets. Returns a function that ends it.
function Saves.install(saves, require)
  local SaveData = require("src.core.SaveData")
  local Profile = require("src.core.game4.Profile")
  local SaveCheck = require("src.core.game4.SaveCheck")
  local Roster = require("src.core.game4.battle.Roster")
  local hub = Profile.__ndxSaves
  if not hub then
    hub = {}
    Profile.__ndxSaves = hub

    -- runs `write` with ours moved out of `p`, whatever happens in it
    local function without(p, write, ...)
      local S = hub.saves
      local back = S and type(p) == "table" and p.engine == "game4" and S.split(p)
      if not back then return write(...) end
      local result = { pcall(write, ...) }
      back()
      if not result[1] then error(result[2], 0) end
      return result[2], result[3], result[4]
    end
    if not SaveData.__ndxGen4Saves then
      local save, writeSlot = SaveData.save, SaveData.writeSlot
      SaveData.__ndxGen4Saves = { without = without }
      SaveData.save = function(p, ...) return SaveData.__ndxGen4Saves.without(p, save, p, ...) end
      SaveData.writeSlot = function(version, id, p, ...)
        return SaveData.__ndxGen4Saves.without(p, writeSlot, version, id, p, ...)
      end
    else SaveData.__ndxGen4Saves.without = without end

    local open = Profile.open
    Profile.open = function(...)
      local p, note = open(...)
      if hub.saves and type(p) == "table" then hub.saves.merge(p) end
      return p, note
    end

    local check, record = SaveCheck.check, SaveCheck.record
    SaveCheck.check = function(cart, p, world)
      local S = hub.saves
      if not S or type(p) ~= "table" then return check(cart, p, world) end
      for _, list in ipairs(lists(p)) do
        for i, mon in ipairs(type(list[2]) == "table" and list[2] or {}) do
          if S.owns(mon) then
            local ok, why = S.check(cart, mon, Roster)
            if not ok then return nil, ("%s.%d %s"):format(list[1], i, why) end
          end
        end
      end
      return without(p, check, cart, p, world)
    end
    -- the Day Care's tidying on every Continue drops a species past #493: ours wait outside it
    local DayCare = require("src.core.game4.field.DayCare")
    local Identity = require("src.core.game4.Identity")
    local prepare = DayCare.prepare
    DayCare.prepare = function(cart, p)
      local S, care = hub.saves, type(p.daycare) == "table" and p.daycare
      local mons = care and type(care.mons) == "table" and care.mons or {}
      local waiting, others = {}, {}
      for i, mon in ipairs(mons) do
        if S and S.owns(mon) then waiting[#waiting + 1] = { i, mon } else others[#others + 1] = mon end
      end
      if #waiting == 0 then return prepare(cart, p) end
      local egg = care.egg
      care.mons = others
      prepare(cart, p)
      for _, entry in ipairs(waiting) do
        local mon = entry[2]
        mon.boarded = type(mon.boarded) == "number" and mon.boarded or 0
        mon.pp = type(mon.pp) == "table" and mon.pp or {}
        Identity.prepare(cart, mon)
        table.insert(p.daycare.mons, math.min(entry[1], #p.daycare.mons + 1), mon)
      end
      if egg and #p.daycare.mons == 2 and DayCare.compatibility(cart, p) > 0 then p.daycare.egg = egg end
    end
    SaveCheck.record = function(cart, mon)
      if hub.saves and hub.saves.owns(mon) then return hub.saves.check(cart, mon, Roster) end
      return record(cart, mon)
    end
  end
  hub.saves = saves
  return function() if hub.saves == saves then hub.saves = nil end end
end

return Saves
