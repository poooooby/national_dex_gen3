-- Standalone: luajit mods/national_dex_gen3/tests/gen10_test.lua [game] (from the gen1recomp root;
-- needs that cart imported, FireRed by default).
--
-- The Generation X starters (#1026-1034, tools/gen10.py): each registered at its own slot past the
-- forms (1301-1309) with its National number both ways; the Pokedex runs to #1034; Browt's line is
-- Grass then Grass / Ground, Pombon's Fire then Fire / Fairy (after game.ready, as the cart's Fairy
-- Pokemon), Gecqua's Water then Water / Psychic; each line evolves at 16 and 36; Overgrow, Blaze and
-- Torrent, with Chlorophyll, Guard Dog and Prankster as their hidden abilities; every one has a
-- learnset, TMs, a Pokedex entry and a borrowed cry; the first stages lay eggs of their own kind.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
require("src.core.GameVersion").set(GAME)
local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
run.loader.events:emit("game.ready", {})

local P = require("src.core.game3.pokemon")
local Types = require("src.core.game3.battle.types")
local Dex = require("src.core.game3.dex")
local api = run.loader.exports.national_dex_gen3

local LINES = {
  { { "BROWT", 1026 }, { "BRUMPEAK", 1027 }, { "BUSHAWK", 1028 } },
  { { "POMBON", 1029 }, { "BONSHIN", 1030 }, { "BARONGUARD", 1031 } },
  { { "GECQUA", 1032 }, { "TAILASH", 1033 }, { "SHENGONG", 1034 } },
}
local TYPES = {
  { { "GRASS" }, { "GRASS", "GROUND" }, { "GRASS", "GROUND" } },
  { { "FIRE" }, { "FIRE", "FAIRY" }, { "FIRE", "FAIRY" } },
  { { "WATER" }, { "WATER", "PSYCHIC" }, { "WATER", "PSYCHIC" } },
}
local ABILITY = { "OVERGROW", "BLAZE", "TORRENT" }
local ABILITY_ID = { 65, 66, 67 }      -- the cart's own
local HIDDEN = { "chlorophyll", "guard-dog", "prankster" }

T.eq(Dex.NATIONAL_MAX, 1034, "the National Dex runs to #1034")
local listed = {}
for _, s in ipairs(api.listSpecies()) do listed[s.id] = s end

local abilities = dofile("mods/national_dex_gen3/data/abilities.lua")
local cries = dofile("mods/national_dex_gen3/data/cries.lua")
local tms = dofile("mods/national_dex_gen3/data/tms.lua")
local tmDex = {}
for _, tm in ipairs(tms) do for _, d in ipairs(tm.dex or {}) do tmDex[d] = (tmDex[d] or 0) + 1 end end

-- (type and ability names are ROM text, not there headless: by number)
local typeName = {}
for name, id in pairs(Types.ID) do typeName[id] = name end
local function typeNames(slot)
  local t = P.types(slot)
  local out = { typeName[t[1]] or tostring(t[1]) }
  if t[2] and t[2] ~= t[1] then out[2] = typeName[t[2]] or tostring(t[2]) end
  return table.concat(out, "/")
end

for li, line in ipairs(LINES) do
  for stage, sp in ipairs(line) do
    local id, dex = sp[1], sp[2]
    local slot = 1301 + (dex - 1026)
    local rec = run.loader.content.pokemon:get(id)
    T.check(rec and rec.index == slot, id .. " is registered at slot " .. slot)
    T.eq(P.national(slot), dex, id .. " is National #" .. dex)
    T.eq(P.speciesFromNational(dex), slot, "and #" .. dex .. " is " .. id)
    T.eq(P._names[slot], id, id .. ": its name")
    T.check(listed[id] and listed[id].dex == dex and listed[id].slot == slot, id .. ": in the API's list")
    T.eq(typeNames(slot), table.concat(TYPES[li][stage], "/"), id .. ": its types")
    local pair = P._abilities[slot]
    T.eq(pair and pair[1], ABILITY_ID[li], id .. ": " .. ABILITY[li])
    T.check(abilities.hidden[dex] and abilities.hidden[dex][1] == HIDDEN[li], id .. ": hidden ability " .. HIDDEN[li])
    T.check(#(P._learnsets[slot] or {}) >= 12, id .. ": a learnset (" .. #(P._learnsets[slot] or {}) .. ")")
    -- (most of their TM moves are the cart's own TM01-50, on the species record; these are TM51 on)
    T.check((tmDex[dex] or 0) >= 3, id .. ": learns some of the newer TMs (" .. tostring(tmDex[dex]) .. ")")
    T.check(cries[slot] ~= nil, id .. ": a cry")
    local m = P.speciesMeta(slot)
    T.check(m and (tonumber(m.catchRate) or 0) == 45, id .. ": a catch rate")
    -- the evolution to the next stage, at 16 and 36
    local nextSp = line[stage + 1]
    if nextSp then
      local row = (P._evolutions[slot] or {})[1]
      T.check(row and row.param == (stage == 1 and 16 or 36) and row.target == 1301 + (nextSp[2] - 1026),
        id .. " evolves into " .. nextSp[1] .. " at " .. (stage == 1 and 16 or 36))
    else
      T.eq(#(P._evolutions[slot] or {}), 0, id .. ": the last stage")
    end
  end
end

-- the borrowed cries: Rowlet's line, Fidough / Dachsbun / Boltund, Sobble's line
local function sameCry(slot, dex, what)
  local a, b = cries[slot], cries[dex + 64]
  T.check(a and b and a[1] == b[1] and a[2] == b[2], what)
end
sameCry(1301, 722, "Browt plays Rowlet's cry")
sameCry(1306, 836, "Baronguard plays Boltund's cry")
sameCry(1309, 818, "Shengong plays Inteleon's cry")

-- the forms keep clear of 1301-1309: the first range below, the battle-only one (Megas...) above
local forms = dofile("mods/national_dex_gen3/data/species/forms.lua")
local clash
for _, f in ipairs(forms) do if f.slot >= 1301 and f.slot <= 1309 then clash = f.id end end
T.check(clash == nil, "no form slot among the Generation X starters (" .. tostring(clash) .. ")")

run.release()
T.finish("national_dex_gen3 Generation X starters (" .. GAME .. ")")
