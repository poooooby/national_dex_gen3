-- Gold / Silver / Crystal's Day Care, the newer games' way where theirs differ
-- (src/core/gen2/Breeding.lua; Red's own Day Care Lady is src/gen12/breeding_red.lua):
--   Manaphy   lays a Phione EGG (Breeding.eggSpecies: the mother's base form is Manaphy itself)
--   Destiny Knot   held by either parent: three of the EGG's four DVs come from the parents (each
--             from one of the two at random), the fourth its own roll (Breeding.makeEgg; its HP DV
--             and stats worked out again from them)
-- Both wraps once per process, on the module (hub Breeding.__ndxBreeding).
local BG = {}

BG.EGG = { MANAPHY = "PHIONE" }
BG.KNOT = "DESTINY_KNOT"
local KEYS = { "attack", "defense", "speed", "special" }

-- the DVs a Destiny Knot passes on: `random(n)` 1..n -> a new table
function BG.knotDvs(own, a, b, random)
  local out = {}
  for k, v in pairs(own or {}) do out[k] = v end
  local skip = random(4)
  for i, k in ipairs(KEYS) do
    if i ~= skip then
      local from = random(2) == 1 and a or b
      out[k] = ((from and from.dvs) or {})[k] or out[k]
    end
  end
  return out
end

-- opts: { require }
function BG.install(opts)
  local okB, Breeding = pcall(opts.require, "src.core.gen2.Breeding")
  local okM, Mon = pcall(opts.require, "src.battle.gen2.Mon")
  if not (okB and type(Breeding) == "table" and type(Breeding.eggSpecies) == "function") then return false end
  if rawget(Breeding, "__ndxBreeding") then return true end
  rawset(Breeding, "__ndxBreeding", true)
  local eggSpecies, makeEgg = Breeding.eggSpecies, Breeding.makeEgg
  Breeding.eggSpecies = function(data, mon1, mon2, ...)
    local species, slot = eggSpecies(data, mon1, mon2, ...)
    local into = BG.EGG[species]
    if into and data and data.pokemon and data.pokemon[into] then species = into end
    return species, slot
  end
  if type(makeEgg) == "function" and okM and type(Mon) == "table" then
    Breeding.makeEgg = function(data, mon1, mon2, ...)
      local egg = makeEgg(data, mon1, mon2, ...)
      if type(egg) == "table" and type(mon1) == "table" and type(mon2) == "table"
          and (mon1.item == BG.KNOT or mon2.item == BG.KNOT) then
        local random = (love and love.math and love.math.random) or math.random
        local ok = pcall(function()
          local dvs = BG.knotDvs(egg.dvs, mon1, mon2, random)
          dvs.hp = Mon.hpDV(dvs)
          egg.dvs = dvs
          Mon.refreshStats(egg, data)
          egg.hp = 0
        end)
        if not ok then egg.hp = 0 end
      end
      return egg
    end
  end
  return true
end

return BG
