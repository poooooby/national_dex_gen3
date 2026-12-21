-- Standalone: luajit mods/national_dex_gen3/tests/gimmicks_data_test.lua (from the gen1recomp root;
-- no cart needed).
--
-- The data Mega Evolution, Primal Reversion, Z-Moves and Terastallization stand on
-- (data/gimmicks.lua from tools/build_gimmicks.py, the late forms in data/species/forms.lua, the
-- new rows in data/moves.lua and data/abilities.lua): every form, item and move one names exists,
-- indices are unique and in their ranges, names fit the games' boxes.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local ROOT = (arg[0]:gsub("\\", "/"):match("^(.*)/tests/") or ".")
local function load(rel) return dofile(ROOT .. "/" .. rel) end

local G = load("data/gimmicks.lua")
local forms = load("data/species/forms.lua")
local moves = load("data/moves.lua")
local abilities = load("data/abilities.lua")

-- the forms
local formBy, bySlot = {}, {}
for _, f in ipairs(forms) do
  formBy[f.id] = f
  T.check(not bySlot[f.slot], "slot " .. f.slot .. " used once")
  bySlot[f.slot] = f
end
local late = 0
for slot = 1310, 1414 do
  local f = bySlot[slot]
  T.check(f ~= nil, "late form slot " .. slot .. " is filled")
  if f then
    late = late + 1
    T.check(f.battleOnly == true, f.id .. " is battle-only")
    T.check(f.baseSpecies ~= nil and f.baseDex ~= nil, f.id .. " names its base")
    T.check(#f.learnset > 0 and f.learnset[1][1] == 1, f.id .. " has a level-1 move")
  end
end
T.eq(late, 105, "105 late forms (97 Megas, 2 Primals, Ultra Necrozma, 5 Terastal forms)")
T.check(bySlot[1289] == nil and bySlot[1525] == nil, "nothing past the ranges (the looks and event forms follow at 1415-1524)")

-- the items: unique indices in their ranges, names that fit, icons in the sheet
local RANGES = { key = { 1700, 1709 }, orb = { 1710, 1719 }, megaStone = { 1720, 1849 },
  zCrystal = { 1850, 1899 }, teraShard = { 1900, 1929 } }
local itemBy, indexSeen, cells = {}, {}, 0
for _, it in ipairs(G.items) do
  itemBy[it.id] = it
  local r = RANGES[it.kind]
  T.check(r and it.index >= r[1] and it.index <= r[2], it.id .. " index in its range")
  T.check(not indexSeen[it.index], it.id .. " index unique")
  indexSeen[it.index] = true
  T.check(#it.name <= 14 and #it.gen2Name <= 12, it.id .. " names fit")
  for line in (it.description .. "\n"):gmatch("([^\n]*)\n") do
    T.check(#line <= 18, it.id .. " description line fits: " .. line)
  end
  cells = math.max(cells, it.icon + 1)
end
T.eq(#G.items, 150, "150 items")
T.eq(cells, #G.items, "one icon cell an item")
for _, id in ipairs({ "MEGA_RING", "Z_RING", "TERA_ORB", "RED_ORB", "BLUE_ORB", "ULTRANECROZIUM_Z", "STELLAR_SHARD" }) do
  T.check(itemBy[id] ~= nil, id .. " is an item")
end
-- the training items (1600-1669) and held items stay clear of these
local training = load("data/training.lua")
for _, it in ipairs(training.items) do T.check(not indexSeen[it.index], it.id .. " not reused") end

-- the Megas: a form, a stone (or Rayquaza's move), a base of the form's own
local megaForms = 0
for _, m in ipairs(G.megas) do
  local f = formBy[m.form]
  T.check(f ~= nil, m.form .. " is a form")
  if f then T.eq(f.baseSpecies, m.base, m.form .. " base") end
  if m.stone then T.eq(itemBy[m.stone] and itemBy[m.stone].kind, "megaStone", m.form .. " stone " .. m.stone)
  else T.eq(m.move, 620, "Mega Rayquaza needs Dragon Ascent") end
  megaForms = megaForms + 1
end
T.eq(megaForms, 97, "97 Megas")
for _, p in ipairs(G.primals) do
  T.check(formBy[p.form] and itemBy[p.orb] and true, p.form .. " has its form and orb")
end
T.check(formBy[G.ultra.form] and formBy[G.ultra.from[1]] and formBy[G.ultra.from[2]] and itemBy[G.ultra.item] and true,
  "Ultra Burst: the forms and the crystal")

-- the Z-Moves: a row in data/moves.lua each, by National number; every crystal names one
local moveByApi = {}
for _, r in ipairs(moves) do if r.api then moveByApi[r.api] = r end end
for _, z in ipairs(G.zmoves) do
  local r = moveByApi[z.num]
  T.check(r ~= nil and r.zmove == true, z.id .. " has a move row")
  T.check(itemBy[z.crystal] ~= nil, z.id .. "'s crystal " .. z.crystal)
end
T.eq(#G.zmoves, 34, "34 Z-Moves (no 10,000,000 Volt Thunderbolt)")
for t, num in pairs(G.typeZMoves) do T.check(moveByApi[num] ~= nil, t .. "'s Z-Move") end
for _, it in ipairs(G.items) do
  if it.kind == "zCrystal" then T.check(moveByApi[it.zmove] ~= nil, it.id .. " -> a Z-Move row") end
end
T.check(moveByApi[G.moves.dragonAscent] and moveByApi[G.tera.teraBlast] and true, "Dragon Ascent and Tera Blast are real moves")
T.eq(G.zpower[85], 175, "Thunderbolt's Z-Move: 175")
T.eq(G.zpower[72], 120, "Mega Drain's own Z power: 120")
T.eq(G.zstatus[14] and G.zstatus[14].effect, "clearnegativeboost", "Swords Dance's Z-effect")
T.eq(G.zstatus[74] and G.zstatus[74].boost and G.zstatus[74].boost.spa, 1, "Growth's Z-effect: +1 SP. ATK")

-- the move indices: 783-818 new, nothing older moved
local seen = {}
for _, r in ipairs(moves) do
  T.check(not seen[r.index], "move index " .. r.index .. " once")
  seen[r.index] = true
end
for i = 783, 818 do T.check(seen[i], "move " .. i .. " is there") end

-- the new abilities (299-314): every late form's PokeAPI slots have a definition or a cart id
local defBy = {}
for _, d in ipairs(abilities.defs) do defBy[d.slug] = d end
for _, slug in ipairs({ "aerilate", "parental-bond", "primordial-sea", "desolate-land", "delta-stream",
  "neuroforce", "embody-aspect", "teraform-zero", "piercing-drill", "dragonize", "mega-sol", "spicy-spray",
  "eelevate", "fire-mane", "aura-guard", "special-order" }) do
  T.check(defBy[slug] and defBy[slug].id >= 299 and defBy[slug].id <= 314, slug .. " has an id 299-314")
end
for id, slots in pairs(abilities.forms) do
  if formBy[id] and formBy[id].slot >= 1310 then
    for _, s in ipairs(slots) do
      T.check(defBy[s[1]] ~= nil or s[2] > 0, id .. "'s " .. s[1] .. " is real or mapped")
    end
  end
end

-- Tera
T.eq(#G.tera.types, 19, "18 types and Stellar")
for _, t in ipairs(G.tera.types) do T.check(itemBy[t .. "_SHARD"] ~= nil, t .. " shard") end
for from, to in pairs(G.tera.forms) do
  T.check(formBy[to] ~= nil, from .. " Terastallizes into " .. to)
end

T.finish("national_dex_gen3 gimmick data")
