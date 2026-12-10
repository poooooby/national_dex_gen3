-- Standalone: luajit mods/national_dex_gen3/tests/gen12_gen10_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
--
-- The Generation X starters (#1026-1034, tools/gen10.py) on Red to Crystal: each registered with
-- its National number and its Gen 3 slot (the key saves and other mods share), Gold's index its own
-- (1000 + dex); today's typing (Fire / Fairy, Water / Psychic, Grass / Ground); each line evolving
-- at 16 and 36; a Pokedex entry; and the hidden abilities the Ability Patch gives.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

local LINES = {
  { "BROWT", "BRUMPEAK", "BUSHAWK" },
  { "POMBON", "BONSHIN", "BARONGUARD" },
  { "GECQUA", "TAILASH", "SHENGONG" },
}
local TYPES = {
  { "GRASS", "GRASS/GROUND", "GRASS/GROUND" },
  { "FIRE", "FIRE/FAIRY", "FIRE/FAIRY" },
  { "WATER", "WATER/PSYCHIC", "WATER/PSYCHIC" },
}
local HIDDEN = { "CHLOROPHYLL", "GUARDDOG", "PRANKSTER" }
local battle = H.module("data/gen12/battle.lua")

for _, version in ipairs(H.versions()) do
  local gen = H.GENERATION[version]
  local run = H.load(version)
  T.eq(#run.errors, 0, version .. ": loads clean")
  local pokemon = run.data.pokemon
  local dex = 1026
  for li, line in ipairs(LINES) do
    for stage, id in ipairs(line) do
      local r = pokemon[id]
      T.check(type(r) == "table", version .. ": " .. id .. " is registered")
      if r then
        T.eq(r.dex, dex, version .. ": " .. id .. " is #" .. dex)
        T.eq(r.slot, 1301 + (dex - 1026), version .. ": " .. id .. " keeps its Gen 3 slot")
        if gen == 2 then T.eq(r.index, 1000 + dex, version .. ": " .. id .. ": Gold's index") end
        local types = {}
        -- (the carts spell Psychic PSYCHIC_TYPE)
        for _, t in ipairs(r.types or {}) do
          t = tostring(t):gsub("_TYPE$", "")
          if types[#types] ~= t then types[#types + 1] = t end
        end
        T.eq(table.concat(types, "/"), TYPES[li][stage], version .. ": " .. id .. ": its types")
        local evo = (r.evolutions or {})[1]
        local nextId = line[stage + 1]
        if nextId then
          T.check(evo and (evo.species or evo.into) == nextId and evo.level == (stage == 1 and 16 or 36),
            version .. ": " .. id .. " evolves into " .. nextId)
        else
          T.check(evo == nil, version .. ": " .. id .. " is the last stage")
        end
        T.check(r.dexEntry ~= nil, version .. ": " .. id .. ": a Pokedex entry")
        local ab = battle.abilities[dex]
        T.check(ab and ab[3] == HIDDEN[li], version .. ": " .. id .. ": hidden ability " .. HIDDEN[li])
      end
      dex = dex + 1
    end
  end
  run.release()
end

T.finish("national_dex_gen3 Generation X starters on Red to Crystal")
