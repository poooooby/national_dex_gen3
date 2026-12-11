-- Manaphy lays a Phione egg; a parent holding a Destiny Knot passes on five IVs.
--
-- The engine finds the species an egg hatches as by walking pre-evolutions through the live
-- evolution table (src/core/game3/breeding.lua Breeding.eggSpecies, the Gen 3 GetEggSpecies).
-- Phione never evolves, so it has no row to walk back along, and a Manaphy (or a Manaphy with
-- a Ditto) would hatch a Manaphy. This wraps Breeding.eggSpecies so Manaphy answers Phione;
-- everything else is untouched. Installed once; reads the slots registered at the time.

local Breeding = {}

-- manaphy, phione: the species slots this mod registered
function Breeding.install(manaphy, phione)
  if not (manaphy and phione) then return false end
  local ok, Engine = pcall(require, "src.core.game3.breeding")
  if not (ok and type(Engine) == "table" and type(Engine.eggSpecies) == "function") then return false end
  Engine._nationalDexEggOverrides = { [manaphy] = phione }
  if Engine._nationalDexEggWrapped then return true end
  Engine._nationalDexEggWrapped = true
  local original = Engine.eggSpecies
  Engine.eggSpecies = function(species)
    local egg = original(species)
    local override = Engine._nationalDexEggOverrides[tonumber(egg) or -1]
    return override or egg
  end
  return true
end

-- Destiny Knot: with either parent holding one, the egg takes five of its six IVs from the
-- parents (each a random one of them) instead of the cart's three. Wraps Breeding.inheritIVs (the
-- Gen 3 InheritIVs, src/core/game3/breeding.lua) once; isKnot(mon) -> true for a parent holding it,
-- read live (the newest install's).
Breeding.KNOT_IVS = 5
function Breeding.installKnot(isKnot)
  local ok, Engine = pcall(require, "src.core.game3.breeding")
  if not (ok and type(Engine) == "table" and type(Engine.inheritIVs) == "function") then return false end
  Engine._nationalDexKnot = isKnot
  if Engine._nationalDexKnotWrapped then return true end
  Engine._nationalDexKnotWrapped = true
  local original = Engine.inheritIVs
  Engine.inheritIVs = function(egg, dc, session, ...)
    local knot = Engine._nationalDexKnot
    local okD, Daycare = pcall(require, "src.core.game3.daycare")
    local keys = Engine.IV_KEYS
    if not (egg and dc and knot and okD and type(keys) == "table") then return original(egg, dc, session, ...) end
    local a, b = Daycare.mon(dc, 1), Daycare.mon(dc, 2)
    local okK, held = pcall(function() return knot(a) or knot(b) end)
    if not (okK and held) then return original(egg, dc, session, ...) end
    local Rng = require("src.core.game3.rng")
    local avail = {}
    for i = 1, #keys do avail[i] = i end
    local selected, which = {}, {}
    egg.ivs = egg.ivs or {}
    for i = 1, math.min(Breeding.KNOT_IVS, #keys) do
      selected[i] = table.remove(avail, (Rng.Random() % #avail) + 1)
      which[i] = (Rng.Random() % 2) + 1
      local parent = Daycare.mon(dc, which[i])
      local v = parent and type(parent.ivs) == "table" and tonumber(parent.ivs[keys[selected[i]]])
      if v then egg.ivs[keys[selected[i]]] = v end
    end
    return selected, which
  end
  return true
end

return Breeding
