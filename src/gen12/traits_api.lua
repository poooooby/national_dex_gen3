-- A Pokemon's parity traits on Gen 1 / Gen 2, as the summary screens show them (src/gen12/summary.lua)
-- and other mods read them (exports.traitsOf, src/gen12/main.lua): its nature (from the DVs,
-- src/gen12/mech/traits.lua), its ability (from its species and DVs, src/gen12/mech/abilities.lua), its
-- gender (Gold's rule on both games), and on Red its held item and Sp. Def.
--
--   local T = TraitsApi.new(core, generation)
--   T.nature(mon)          "ADAMANT" (nil without the traits family)
--   T.ability(data, mon)   the ability's id ("KEENEYE"), nil when its species has none
--   T.gender(data, mon)    "M" / "F" / nil (genderless)
--   T.of(mon, data, abilityById) -> the export's record (below)

local TraitsApi = {}

local KEYS = { "attack", "defense", "speed", "spAtk", "spDef" }

function TraitsApi.new(core, gen)
  local T = {}
  function T.nature(mon)
    return core.traits and core.traits.nature(type(mon.dvs) == "table" and mon.dvs or {}) or nil
  end
  function T.ability(data, mon)
    if not core.abilityForMon then return nil end
    return core.abilityForMon(data and data.pokemon and data.pokemon[mon.species],
      type(mon.dvs) == "table" and mon.dvs or {}, mon)
  end
  function T.gender(data, mon)
    if not core.traits then return nil end
    local dvs = type(mon.dvs) == "table" and mon.dvs or {}
    local r = data and data.pokemon and data.pokemon[mon.species]
    if r and r.genderRatio then return core.traits.gender(r.genderRatio, dvs) end
    local dex = r and (r.baseDex or r.dex)
    local rates = core.facts and core.facts.genderRates
    local rate = dex and rates and rates[dex]
    if rate == nil or rate < 0 then return nil end
    local ratio = rate == 0 and 0 or rate == 8 and 254 or rate * 32 - 1
    return core.traits.gender(ratio, dvs)
  end

  -- { nature, natureName, raises, lowers (attack / defense / speed / spAtk / spDef; nil for the five
  --   neutral natures), ability, abilityName, abilityText, gender, item (Red), spDef (Red) }; a new
  -- table each call. abilityById: exports.abilityById, for the ability's name and short effect.
  function T.of(mon, data, abilityById)
    if type(mon) ~= "table" or mon.isEgg == true or mon.egg == true then return nil end
    local out = {}
    local nature = T.nature(mon)
    if nature then
      out.nature = nature
      out.natureName = nature:sub(1, 1) .. nature:sub(2):lower()
      local mods = core.traits.mods(type(mon.dvs) == "table" and mon.dvs or {})
      for _, k in ipairs(KEYS) do
        local f = mods[k]
        if f and f > 1 then out.raises = k elseif f and f < 1 then out.lowers = k end
      end
    end
    local id = T.ability(data, mon)
    if id then
      out.ability = id
      local row = abilityById and abilityById(id)
      out.abilityName = type(row) == "table" and row.name
        or (core.abilityName and core.abilityName(id)) or tostring(id)
      out.abilityText = type(row) == "table" and (row.shortEffect or row.effect) or nil
    end
    out.gender = T.gender(data, mon)
    if gen == 1 then
      local x = type(mon.extra) == "table" and mon.extra.national_dex_gen3
      local held = type(x) == "table" and x.item or nil
      out.item = held ~= "" and held or nil
      out.spDef = core.traits and core.traits.spDef and core.traits.spDef(mon, data) or nil
    end
    return out
  end
  return T
end

return TraitsApi
