-- Booster Energy on the DS games. Their engines take no new ability, so the Paradox Pokemon don't have
-- Protosynthesis or Quark Drive there: the item goes by the species.
local Paradox = {}
local floor, max, min = math.floor, math.max, math.min

local ABILITY = {}
for _, dex in ipairs({ 984, 985, 986, 987, 988, 989, 1005, 1009, 1020, 1021 }) do ABILITY[dex] = "Protosynthesis" end
for _, dex in ipairs({ 990, 991, 992, 993, 994, 995, 1006, 1010, 1022, 1023 }) do ABILITY[dex] = "Quark Drive" end

-- The ability a species (its National number) has in the later games, or nil.
function Paradox.ability(dex) return ABILITY[dex] end

-- The highest of the five with its stages counted; the first one of `stats` wins a tie.
-- value(stat), stage(stat) -> numbers.
function Paradox.best(stats, value, stage)
  local best, most
  for _, stat in ipairs(stats) do
    local by = stage(stat)
    local now = floor(value(stat) * (2 + max(0, by)) / (2 - min(0, by)))
    if not most or now > most then best, most = stat, now end
  end
  return best
end

-- What the boosted stat is worth.
function Paradox.raise(value, speed) return floor(value * (speed and 15 or 13) / 10) end

return Paradox
