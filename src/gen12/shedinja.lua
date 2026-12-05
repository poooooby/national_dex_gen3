-- Shedinja on Gen 1 / Gen 2: when Nincada evolves into Ninjask with a free party slot and a
-- Poke Ball in the Bag (the rule since Diamond / Pearl), a Shedinja joins the party and the
-- ball is used up. Neither game knows the split, so a `pokemon.evolved` listener makes it, the
-- way pokeemerald's CreateShedinja does: a copy of the evolved Pokemon (DVs, Stat Exp., level,
-- Exp., moves, OT) as Shedinja, with no nickname, held item or status. Nothing is said, as in
-- the newer games.
--
-- Shedinja's HP is always 1: the only species with a base HP of 1, so a wrap of the game's stat
-- builder (Red Stats.calc, Gold Mon.stats) sets the HP of any base-HP-1 result to 1. Once per
-- process (games switch in-process), active only on the version this install is for.

local Shedinja = {}

Shedinja.NINCADA, Shedinja.NINJASK, Shedinja.SHEDINJA = 290, 291, 292
Shedinja.BALL = "POKE_BALL"
Shedinja.BAG = "national_dex_gen3"   -- the mod's bag on the Pokemon (src/gen12/evolutions.lua)

local function copy(v, seen)
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local out = {}
  seen[v] = out
  for k, x in pairs(v) do out[copy(k, seen)] = copy(x, seen) end
  return setmetatable(out, getmetatable(v))
end
Shedinja.copy = copy

-- base HP 1 -> HP 1
function Shedinja.fixHp(baseHp, stats)
  if baseHp == 1 and type(stats) == "table" and stats.hp then stats.hp = 1 end
  return stats
end

function Shedinja.installHp(gen, require)
  local GameVersion = require("src.core.GameVersion")
  local version = GameVersion.get()
  if gen == 1 then
    local Stats = require("src.pokemon.Stats")
    local hub = Stats.__ndxShedinja
    if not hub then
      hub = {}
      Stats.__ndxShedinja = hub
      local calc = Stats.calc
      Stats.calc = function(def, ...)
        local out = calc(def, ...)
        if hub.version == GameVersion.get() then
          Shedinja.fixHp(type(def) == "table" and def.baseStats and def.baseStats.hp, out)
        end
        return out
      end
    end
    hub.version = version
  else
    local Mon = require("src.battle.gen2.Mon")
    local hub = Mon.__ndxShedinja
    if not hub then
      hub = {}
      Mon.__ndxShedinja = hub
      local stats = Mon.stats
      Mon.stats = function(baseStats, ...)
        local out = stats(baseStats, ...)
        if hub.version == GameVersion.get() then
          Shedinja.fixHp(type(baseStats) == "table" and baseStats.hp, out)
        end
        return out
      end
    end
    hub.version = version
  end
end

-- The Shedinja made from `evolved` (the Ninjask just made), or nil.
function Shedinja.make(gen, require, data, evolved, id)
  local def = data and data.pokemon and data.pokemon[id]
  if not (def and type(evolved) == "table") then return nil end
  local mon = copy(evolved)
  mon.species, mon.nickname, mon.status, mon.item, mon.mail = id, nil, nil, nil, nil
  local bag = type(mon.extra) == "table" and mon.extra[Shedinja.BAG]
  if type(bag) == "table" then bag.item = nil end        -- Red's held item lives there
  if gen == 1 then
    mon.stats = require("src.pokemon.Stats").calc(def, mon.level or 1, mon.dvs or {}, mon.statExp)
    mon.catchRate = def.catchRate
    mon.name = nil
  else
    mon.name = nil
    require("src.battle.gen2.Mon").refreshStats(mon, data)
    mon.maxHp = mon.stats and mon.stats.hp
  end
  mon.hp = mon.stats and mon.stats.hp or 1
  return mon
end

-- opts: { mod, generation, require, species = Species state (byDex), log }
function Shedinja.install(opts)
  local mod, gen, req = opts.mod, opts.generation, opts.require or require
  local byDex = opts.species and opts.species.byDex or {}
  local function idOf(dex) return byDex[dex] and byDex[dex].id end
  local nincada, ninjask, shedinja = idOf(Shedinja.NINCADA), idOf(Shedinja.NINJASK), idOf(Shedinja.SHEDINJA)
  if not (nincada and ninjask and shedinja) then return nil end
  pcall(Shedinja.installHp, gen, req)

  local state = { made = 0 }
  function state.split(game, evolved)
    local save, data = game and game.save, game and game.data
    local party = save and save.party
    if type(party) ~= "table" or #party >= 6 then return nil end
    local inv = save.inventory
    if not (type(inv) == "table" and (inv[Shedinja.BALL] or 0) > 0) then return nil end
    local mon = Shedinja.make(gen, req, data, evolved, shedinja)
    if not mon then return nil end
    req("src.inventory.Bag").remove(save, Shedinja.BALL, 1, data)
    party[#party + 1] = mon
    local dex = save.pokedex
    if type(dex) == "table" then
      for _, k in ipairs({ "seen", "owned", "caught" }) do
        if type(dex[k]) == "table" then dex[k][shedinja] = true end
      end
    end
    state.made = state.made + 1
    return mon
  end

  mod.events:on("pokemon.evolved", function(ev)
    if not (type(ev) == "table" and ev.fromSpecies == nincada and ev.toSpecies == ninjask) then return end
    local ok, err = pcall(state.split, mod.game, ev.mon)
    if not ok and opts.log and not state.warned then
      state.warned = true
      opts.log:warn("Shedinja: %s", tostring(err))
    end
  end)
  return state
end

return Shedinja
