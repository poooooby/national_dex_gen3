-- The gen1recomp save editor.
--
-- The editor loads mods to read and write saves, but never starts a game: it does not hand the
-- loader the move and item modules a game does, never applies the registries to the live species
-- tables, and never fires game.ready. So the species this mod registers have no learnsets, no
-- names, no National numbers, and are missing from the editor's species list, which it builds
-- from the cart's own name table before any mod loads.
--
-- When the editor is the host, this does what a game would:
--   bindModules  (before registration) hands the dataset the species, move and item modules, as
--                Game3:_exposeModData does, so learnsets, TMs and evolution items resolve
--   prepare      (on mods.loaded) applies the registries to the live tables
--                (Gen3Compat.applyMerged + a species reload) and runs this mod's own
--                repairs, the ones game.ready runs in a game
--   addToCatalog adds every species and form this mod registered to the editor's list
--                (data.pokemon), a form under its own id and labelled with its form
--   addItems     adds this mod's items (index 900+) to the editor's item list (data.items),
--                which it builds from the cart's own items only
--   addMoves     adds this mod's moves (index 355+) to the editor's move list (data.moves)
--   retypeMoves  gives the cart's moves that became Fairy their new type in that list
-- The real abilities and the Fairy type install on mods.loaded as they do on game.ready, so the
-- editor's ability picker, legality check and type labels read them from the live tables.
-- In a game none of this runs.

local Editor = {}

-- Is the save editor the host? Only while it is open: its App has a session from App.load (made
-- before it loads mods) until App.unload, and closing it evicts its modules. Its require path
-- stays set for the rest of the run, so `require("Gen")` alone would also answer yes in a
-- FireRed to Emerald game started after the editor was opened (which then lost the new moves,
-- the Bigger PC and the rest of the in-game features). (Mods have no `package`: in such a game
-- App is loaded afresh, with no session.)
function Editor.detect(require)
  local ok, Gen = pcall(require, "Gen")
  if not (ok and type(Gen) == "table" and type(Gen.bindGame3Data) == "function") then return false end
  local okA, App = pcall(require, "App")
  if not (okA and type(App) == "table" and type(App.getState) == "function") then return false end
  local okS, S = pcall(App.getState)
  if not (okS and S ~= nil) then return false end
  local okV, GameVersion = pcall(require, "src.core.GameVersion")
  return okV and type(GameVersion.generation) == "function" and GameVersion.generation() == 3
end

function Editor.bindModules(data, require)
  if type(data) ~= "table" then return end
  -- the species module: the move registry writes a new move's name into its move-name table,
  -- which is the index learnsets resolve moves by (a game binds it the same way)
  local okP, Pokemon = pcall(require, "src.core.game3.pokemon")
  if okP and type(Pokemon) == "table" then data.gen3Pokemon = data.gen3Pokemon or Pokemon end
  local okMv, Moves = pcall(require, "src.core.game3.battle.moves")
  if okMv and type(Moves) == "table" then
    if not Moves._romLoaded and Moves.loadRomPack then
      local okD, Dataset = pcall(require, "src.core.game3.dataset")
      if okD and Dataset and Dataset.cache then pcall(Moves.loadRomPack, Dataset.cache()) end
    end
    data.gen3Moves = data.gen3Moves or Moves
  end
  local okIt, ItemsData = pcall(require, "src.core.game3.items_data")
  if okIt and type(ItemsData) == "table" then
    if ItemsData.ensureLoaded then pcall(ItemsData.ensureLoaded) end
    data.gen3Items = data.gen3Items or ItemsData
  end
end

-- The editor's growth-rate ids (include/constants/pokemon.h), by the registry's names.
local GROWTH = { MEDIUM_FAST = 0, ERRATIC = 1, FLUCTUATING = 2, MEDIUM_SLOW = 3, FAST = 4, SLOW = 5 }

local function formLabel(form)
  return (tostring(form):gsub("_", " "))
end

-- species, forms: Species.register's lists; registry: the loader's pokemon registry, for the
-- stats and types the editor shows. Returns how many rows were added.
function Editor.addToCatalog(data, species, forms, registry)
  if type(data) ~= "table" then return 0 end
  data.pokemon = data.pokemon or {}
  local added = 0
  local function add(r, key, label, dex)
    local record = registry and registry.get and registry:get(r.id) or {}
    local row = {
      id = key, name = label, baseName = r.name, species = r.slot, speciesId = r.slot, dex = dex,
      growthRate = GROWTH[record.growthRate] or 0, baseStats = record.baseStats, types = record.types,
    }
    data.pokemon[key], data.pokemon[r.slot] = row, row
    added = added + 1
  end
  for _, r in ipairs(species or {}) do add(r, r.id, r.name, r.dex) end
  for _, f in ipairs(forms or {}) do
    -- (a form only a battle makes is not a Pokemon to put in a save: Blade Aegislash, a school)
    if not f.battleOnly then
      add(f, f.id, tostring(f.name) .. " (" .. formLabel(f.form) .. ")", f.baseDex or f.dex)
    end
  end
  return added
end

-- items: Items.register's list ({ id, name, index }). Keyed the way the editor keys the cart's
-- own items: the name in capitals with "_" for anything else, the number, and its string.
function Editor.addItems(data, items, require)
  if type(data) ~= "table" then return 0 end
  data.items = data.items or {}
  local okI, ItemsData = pcall(require, "src.core.game3.items_data")
  local added = 0
  for _, r in ipairs(items or {}) do
    local index = tonumber(r.index)
    if index then
      local info = okI and ItemsData.info and select(2, pcall(ItemsData.info, index)) or nil
      local name = (type(info) == "table" and info.name) or r.name
      local key = tostring(name):upper():gsub("[^A-Z0-9_]", "_"):gsub("_+", "_")
      local row = { id = key, name = name, itemId = index,
                    pocket = (type(info) == "table" and info.pocket) or "ITEMS" }
      data.items[key], data.items[index], data.items[tostring(index)] = row, row, row
      added = added + 1
    end
  end
  return added
end

-- moves: src/moves.lua's registered rows ({ id, name, index, pp, power, type }). Keyed the way
-- the editor keys the cart's own moves (Gen.bindGame3Data): the name and the number.
function Editor.addMoves(data, moves)
  if type(data) ~= "table" then return 0 end
  data.moves = data.moves or {}
  local added = 0
  for _, r in ipairs(moves or {}) do
    local index = tonumber(r.index)
    if index and r.name then
      local row = { id = r.name, moveId = index, name = r.name, pp = r.pp or 10, power = r.power or 0,
                    type = r.type or "NORMAL" }
      data.moves[r.name], data.moves[index] = row, row
      added = added + 1
    end
  end
  return added
end

-- The editor builds its rows for the cart's own moves before any mod loads, so a cart move this
-- mod retypes (Charm, Sweet Kiss, Moonlight become Fairy) keeps its old type there.
-- nums: move numbers; typeName: the type's name ("FAIRY"). Returns how many rows changed.
function Editor.retypeMoves(data, nums, typeName)
  if type(data) ~= "table" or type(data.moves) ~= "table" then return 0 end
  local changed = 0
  for _, num in ipairs(nums or {}) do
    local row = data.moves[num]
    if type(row) == "table" and row.type ~= typeName then
      row.type = typeName
      changed = changed + 1
    end
  end
  return changed
end

-- ev: the mods.loaded payload ({ loader, data }); repair: this mod's own game.ready work.
function Editor.prepare(ev, require, repair, log)
  local okC, Compat = pcall(require, "src.mods.Gen3Compat")
  local okP, Pokemon = pcall(require, "src.core.game3.pokemon")
  if not (okC and okP and Compat.applyMerged and Pokemon.install) then return false end
  local okA, errA = pcall(Compat.applyMerged, { mods = ev and ev.loader, data = ev and ev.data })
  if not okA and log then log:warn("save editor: could not apply the registries (%s)", tostring(errA)) end
  pcall(Pokemon.install, nil)
  local okR, errR = pcall(repair)
  if not okR and log then log:warn("save editor: repairs failed (%s)", tostring(errR)) end
  return okA and okR
end

return Editor
