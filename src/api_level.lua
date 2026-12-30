-- One mod, two mod APIs. The engine only runs a mod on the DS games when its manifest declares
-- API 3, and API 3 hands every game's mods the portable content, event and hook services, which
-- the Gen 1-3 code here was not written for (numbers become names, unknown fields are refused).
--
-- So on Gen 1-3 this asks the loader for the API 2 object it gives any API 2 mod. The loader is
-- reached through `mod.game`, which it answers itself. Needs engine_internals, which the mod has.
local ApiLevel = {}

-- the live loader, or nil and why
function ApiLevel.loader(mod, require)
  local ok, Loader = pcall(require, "src.mods.Loader")
  if not ok or type(Loader) ~= "table" then return nil, "no loader module" end
  local original = Loader._game
  if type(original) ~= "function" then return nil, "the loader has no _game" end
  local found
  Loader._game = function(self)
    found = self
    return original(self)
  end
  pcall(function() return mod.game end)
  Loader._game = original
  if type(found) ~= "table" then return nil, "the loader did not answer" end
  return found
end

-- the API 2 object for this mod, or nil and why; a mod that is already API 2 gets its own back
function ApiLevel.legacy(mod, require)
  if (tonumber(mod.manifest and mod.manifest.api) or 1) < 3 then return mod end
  local loader, why = ApiLevel.loader(mod, require)
  if not loader then return nil, why end
  local record = type(loader.mods) == "table" and loader.mods[mod.id]
  if type(record) ~= "table" or type(record.manifest) ~= "table" then
    return nil, "the loader does not know this mod"
  end
  if type(loader._api) ~= "function" then return nil, "the loader has no _api" end
  local declared = record.manifest.api
  record.manifest.api = 2
  local ok, api = pcall(loader._api, loader, record)
  if not ok or type(api) ~= "table" then
    record.manifest.api = declared
    return nil, tostring(api)
  end
  -- the require shim keeps its own copy of each mod's API level
  if type(loader._installDevShim) == "function" then pcall(loader._installDevShim, loader) end
  return api
end

return ApiLevel
