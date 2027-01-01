-- What the games' data say about a newer move, for HeartGold / SoulSilver and Black / White alike: whose
-- stats it changes, its ailment, flinch, drain, hits and critical hits.
local STAT = { attack = "attack", defense = "defense", speed = "speed", spAtk = "specialAttack",
  spDef = "specialDefense", accuracy = "accuracy", evasion = "evasion" }
local API_STAT = { ["special-attack"] = "specialAttack", ["special-defense"] = "specialDefense" }
local AIL = { burn = "BURN", paralysis = "PARALYSIS", poison = "POISON", freeze = "FREEZE", sleep = "SLEEP", confusion = "CONFUSION", trap = "TRAP" }
local function named(stats)
  if not stats then return nil end
  local out = {}
  for key, by in pairs(stats) do out[STAT[key]] = by end
  return out
end
-- api: the row of data/gen12/api/moves.lua; extra: that of data/moves.lua, where the games' data
-- says more than PokeAPI
local HITS = { TWIN_BEAM = 2, TACHYON_CUTTER = 2, DRAGON_DARTS = 2, TRIPLE_DIVE = 3 }
-- what neither of them says: critical hits that come more often, and recoil
local CRITICAL = { AQUA_CUTTER = 1, ESPER_WING = 1, TRIPLE_ARROWS = 1, IVY_CUDGEL = 1 }
local RECOIL = { WAVE_CRASH = -33 }
local function facts(row, api, extra)
  local f = { flags = {} }
  for _, flag in ipairs(api.flags or {}) do f.flags[flag] = true end
  if extra then
    f.user, f.target, f.chance = named(extra.self), named(extra.foe), extra.chance or 100
    f.ailment, f.ailmentChance, f.flinch, f.drain = extra.ailment, extra.ailmentChance or 100, extra.flinch, extra.drain
    f.heal = extra.heal
  end
  local stats = {}
  for _, change in ipairs(api.statChanges or {}) do
    stats[API_STAT[change.stat] or change.stat] = change.change
  end
  if next(stats) and not f.user and not f.target then
    local mine = api.category == "damage-raise" or api.damageClass == "status" and api.target == "user"
    f[mine and "user" or "target"], f.chance = stats, (api.statChance or 0) > 0 and api.statChance or 100
  end
  if not f.ailment and AIL[api.ailment or ""] then
    f.ailment, f.ailmentChance = AIL[api.ailment], (api.ailmentChance or 0) > 0 and api.ailmentChance or 100
  end
  if not f.flinch and (api.flinchChance or 0) > 0 then f.flinch = api.flinchChance end
  if not f.drain and (api.drain or 0) ~= 0 then f.drain = api.drain end
  -- PokeAPI has the drop of a Stellar Tera Blast as if every one did it
  if row.id == "TERA_BLAST" then f.user, f.target = nil, nil end
  -- and the Speed a Syrup Bomb takes at the end of each turn as if the hit did it
  if row.id == "SYRUP_BOMB" then f.target = nil end
  f.drain = f.drain or RECOIL[row.id]
  f.min, f.max, f.crit = api.minHits, api.maxHits, CRITICAL[row.id] or api.critRate
  if HITS[row.id] then f.min, f.max = HITS[row.id], HITS[row.id] end
  return f
end

return facts
