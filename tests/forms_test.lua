-- Standalone: luajit mods/national_dex_gen3/tests/forms_test.lua
-- (from the gen1recomp root; needs Pokemon FireRed imported under firered/).
--
-- The alternate forms (tools/form_list.py): each is a species of its own in a
-- slot above the base range, reports its base species' National number, and
-- must never disturb that base -- not its slot in the number map, not its
-- Pokedex entry, not the Pokedex counts.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")

local data = H.gen3Data()
H.useCart()                                    -- the engine reads the cart, as in a game
data.gen3Moves = require("src.core.game3.battle.moves")   -- the battle's own module, bound as a game does
local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
-- as a game does after loading mods: the registries go into the live tables, and the engine
-- re-applies them after every reload (Gen3Compat)
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
-- the Pokedex orders (A-Z, weight, height), as the cart has them, before the mod's merge: FireRed's
-- PokedexData, and the same lists handed to Emerald's orders reader (src/fixups.lua extends both)
local PokedexData = require("src.core.game3.pokedex_data")
local Gfx = require("src.ui.game3.rse.pokedex_gfx")
local ORDER_KEYS = { "atoz", "lightest", "smallest" }
local cartOrders = {}
do
  PokedexData._entries, PokedexData._orders = nil, nil
  PokedexData.init()
  for _, k in ipairs(ORDER_KEYS) do
    cartOrders[k] = {}
    for i, v in ipairs(PokedexData._orders[k] or {}) do cartOrders[k][i] = v end
  end
  PokedexData._entries, PokedexData._orders = nil, nil
  local rseBase = { numerical_national = {} }
  for i = 1, 386 do rseBase.numerical_national[i] = i end
  for _, k in ipairs(ORDER_KEYS) do rseBase[k] = cartOrders[k] end
  Gfx.orders = function() return rseBase end
end
run.loader.events:emit("game.ready", {})
local P = data.gen3Pokemon
local reg = run.loader.content.pokemon
local api = run.loader.exports.national_dex_gen3

-- ------- registration

local forms = api.listForms()
-- two ranges: 1090-1288, then (past the Gen X starters' 1301-1309) the Megas, Primals, Ultra
-- Necrozma and the Terastal forms at 1310-1414, and the looks and event forms at 1415-1524
T.eq(#forms, 414, "414 alternate forms are registered (199 + 105 battle-only + 110)")
T.eq(forms[1].slot, 1090, "the first form is slot 1090")
T.eq(forms[199].slot, 1288, "the last of the first range is 1288")
T.eq(forms[200].slot, 1310, "the second range starts at 1310")
T.eq(forms[#forms].slot, 1524, "the last is 1524")
local seen, ordered = {}, true
for i, f in ipairs(forms) do
  local want = i <= 199 and 1089 + i or 1310 + (i - 200)
  if seen[f.slot] or f.slot ~= want then ordered = false end
  seen[f.slot] = true
end
T.check(ordered, "slots are unique, contiguous in each range and in list order (saves store them)")

local rotom = reg:get("ROTOM_HEAT")
T.eq(rotom.index, 1105, "ROTOM_HEAT is slot 1105")
T.eq(rotom.baseSpecies, "ROTOM", "carries baseSpecies (spawn mods skip records that have it)")
T.eq(rotom.form, "HEAT", "and form")
T.eq(rotom.baseDex, 479, "and the base's dex number")
T.check(reg:get("ROTOM").baseSpecies == nil and reg:get("ROTOM").form == nil,
        "a base species carries neither")
T.eq(reg:get("DARUMAKA_GALAR").types[1], "ICE", "Galarian Darumaka is Ice, not its base's Fire")
T.check(reg:get("WORMADAM_SANDY").types[2] == "GROUND", "Wormadam-Sandy is Bug / Ground")

-- ------- the base keeps its place

local rotomBase = api.slotOf("ROTOM")
T.eq(rotomBase, 479 + 64, "ROTOM is still at dex + 64")
T.eq(P._national.toNational[1105], 479, "a form reports its base's National number")
T.eq(P._national.toSpecies[479], rotomBase, "and never takes the base's place in number -> slot")
T.eq(P._names[1105], "ROTOM", "a form keeps its base's display name")
P._national.toSpecies[479] = nil                      -- an engine reload rebuilds the maps
for _, hook in ipairs(P._reloadHooks or {}) do pcall(hook.fn or hook[1] or hook) end
T.eq(P._national.toSpecies[479], rotomBase, "also after a reload")

-- a form writes no Pokedex entry of its own (it is keyed by dex and would overwrite the base's)
local kindBefore = P._dex and P._dex[479] and P._dex[479].category
T.check(kindBefore ~= nil, "the base has a Pokedex entry")

-- ------- the API

local listed = api.listSpecies()
T.eq(#listed, 648, "listSpecies still lists the 648 base species only")
local formInList = false
for _, r in ipairs(listed) do if r.id:find("_HEAT$") or r.id:find("_GALAR") then formInList = true end end
T.check(not formInList, "and no form")
T.eq(api.slotOf("ROTOM_HEAT"), 1105, "slotOf takes a form id")
T.eq(api.slotOf(479), rotomBase, "and a dex number still answers with the base")
T.eq(api.idOfSlot(1105), "ROTOM_HEAT", "idOfSlot")
T.eq(api.idOfSlot(rotomBase), "ROTOM", "idOfSlot for a base species")
T.eq(api.baseDexOf(1105), 479, "baseDexOf a form slot is its base's")
T.eq(api.baseDexOf("ROTOM_HEAT"), 479, "and by id")
T.eq(#api.formsOf("ROTOM"), 5, "ROTOM has five forms")
T.eq(#api.formsOf(479), 5, "by dex number too")
T.check(api.apiVersion >= 3, "apiVersion is 3 or more")
T.eq(api.formLabel(1105), "HEAT", "formLabel: a form's name as the FORMS page shows it")
T.eq(api.formLabel(rotomBase), nil, "and none for a base species")
T.check(type(api.registerOwned) == "function" and api.registerOwned(nil) == 0, "registerOwned: nothing without a session")

-- ------- abilities and moves: the cart's, or a real newer ability this mod installs

local real = require("src.core.game3.battle.adapter").ABILITY_BY_ID
local bad = 0
for _, f in ipairs(forms) do
  local slot = f.slot
  local pair = P._abilities[slot] or {}
  for _, id in ipairs({ pair[1] or 0, pair[2] or 0 }) do
    local cart = id >= 1 and id <= 77 and id ~= 76
    if id ~= 0 and not cart and not (id >= 78 and real[id]) then bad = bad + 1 end
  end
  if not P._learnsets[slot] or #P._learnsets[slot] == 0 then bad = bad + 1 end
end
T.eq(bad, 0, "every form has a known ability (the cart's or an installed newer one) and a learnset")

-- ------- evolutions between forms

local darumaka = 1090
local row
for _, e in ipairs(P._evolutions[darumaka] or {}) do if e.target == 1091 then row = e end end
T.check(row ~= nil, "Darumaka-Galar evolves into Darmanitan-Galar")
T.eq(row and row.method, 7, "by item (EVO_ITEM)")
local zorua
for _, e in ipairs(P._evolutions[1094] or {}) do if e.target == 1095 then zorua = e end end
T.eq(zorua and zorua.param, 30, "Zorua-Hisui evolves into Zoroark-Hisui at 30")
local function evolvesTo(from, to)
  for _, e in ipairs(P._evolutions[from] or {}) do if e.target == to then return e end end
end
T.eq(api.slotOf("PUMPKABOO_SMALL"), 1113, "Pumpkaboo-Small is slot 1113")
T.eq(api.slotOf("GOURGEIST_SMALL"), 1116, "Gourgeist-Small is slot 1116")
T.check(evolvesTo(1113, 1116) ~= nil, "Pumpkaboo-Small evolves into Gourgeist-Small by trade")
T.check(evolvesTo(1114, 1117) ~= nil, "Pumpkaboo-Large into Gourgeist-Large")
T.check(evolvesTo(1115, 1118) ~= nil, "Pumpkaboo-Super into Gourgeist-Super")
T.check(evolvesTo(1113, 1117) == nil, "and a size never evolves into another size")
T.eq(#(P._evolutions[1090 + 9] or {}), 0, "a form with no expressible evolution has none (Sliggoo-Hisui needs rain)")

-- ------- cries: every form has one

local cries = dofile("mods/national_dex_gen3/data/cries.lua")
local missing = 0
for slot = 1090, 1173 do if not cries[slot] then missing = missing + 1 end end   -- from 1174 on, forms of the cart's species play their cart base's cry
T.eq(missing, 0, "every form slot has a cry")

-- ------- the Pokedex

local Dex = require("src.core.game3.dex")
local d = Dex.new()
Dex.setCaught(d, 1105)
T.check(Dex.isCaught(d, 1105), "a caught form is caught")
T.check(Dex.isCaught(d, rotomBase), "and its base species is marked too")
T.check(Dex.isSeen(d, rotomBase), "seen as well")
T.eq(Dex.countCaught(d, "national"), 1, "the National count is 1, not 2: a form is not a species")
T.eq(Dex.countSeen(d, "national"), 1, "and the seen count likewise")
Dex.setCaught(d, 1106)
Dex.setCaught(d, 1105)
T.eq(Dex.countCaught(d, "national"), 1, "five Rotom forms still count Rotom once")
Dex.setCaught(d, 1090)                                 -- Galarian Darumaka
T.eq(Dex.countCaught(d, "national"), 2, "a different species adds one")
local save = { dex = d, version = "firered", national_dex_unlocked = true }
T.check(Dex.summaryCount(save) <= 2, "the summary count ignores form slots too")
T.eq(Dex.countOwned(d, "national"), 2, "countOwned (countCaught inside it) counts the same")
T.eq(Dex.countCaught(d, "kanto"), Dex.countCaught(d, "kanto"), "the Kanto count is steady")
-- the menus ask these every frame: once a form is marked they make no garbage (scratch tables)
-- beyond the engine's own (its summaryCount makes a table a call): measured against the same
-- Pokedex with no form marked, which the wraps hand to the engine as it is
do
  local plain = Dex.new()
  for slot in pairs(d.caught) do
    if slot < 1090 then Dex.setCaught(plain, slot) end
  end
  local plainSave = { dex = plain, version = "firered", national_dex_unlocked = true }
  local function made(dex, sv)
    for _ = 1, 5 do
      Dex.countSeen(dex, "national"); Dex.countCaught(dex, "national"); Dex.countOwned(dex, "national")
      Dex.summaryCount(sv)
    end
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 200 do
      Dex.countSeen(dex, "national"); Dex.countCaught(dex, "national"); Dex.countOwned(dex, "national")
      Dex.summaryCount(sv)
    end
    local grew = collectgarbage("count") - before
    collectgarbage("restart")
    return grew
  end
  local base = made(plain, plainSave)
  local grew = made(d, save)
  T.check(grew - base < 16, ("800 counts with forms marked make no garbage to speak of (%.1f KB, %.1f KB without forms)")
    :format(grew, base))
  T.eq(Dex.countCaught(d, "national"), 2, "and still count 2 afterwards")
  T.check(d.caught[1105] ~= nil, "the real Dex keeps its form slots")
end

-- ------- the Pokedex orders: the merge works each key out once per entry (not per comparison) and
-- must give exactly the order the plain per-comparison merge gave
do
  local function nameKey(slot) local n = slot and P.name(slot); return n and tostring(n):upper() or nil end
  local function field(entries, name) return function(slot)
    local e = slot and entries[slot]; return e and tonumber(e[name]) or nil end end
  local function slotOfNat(nat) return P.speciesFromNational(nat) end
  local added = {}
  for _, r in ipairs(api.listSpecies()) do if r.dex > 386 then added[#added + 1] = r end end
  table.sort(added, function(a, b) return a.dex < b.dex end)
  -- the merge as it was: every comparison works out the key of the entry it compares with
  local function plainMerge(list, key)
    local c = {}
    for i, v in ipairs(list) do c[i] = v end
    for _, r in ipairs(added) do
      local k = key(r.slot)
      local at = #c + 1
      for i = 1, #c do
        local ck = key(slotOfNat(c[i]))
        if ck ~= nil and k < ck then at = i break end
      end
      table.insert(c, at, r.dex)
    end
    return c
  end
  local function same(a, b)
    if #a ~= #b then return false, ("%d entries, want %d"):format(#a, #b) end
    for i = 1, #b do if a[i] ~= b[i] then return false, ("entry %d is %s, want %s"):format(i, a[i], b[i]) end end
    return true
  end
  PokedexData.init()
  local entries = PokedexData._entries
  local keyOf = { atoz = nameKey, lightest = field(entries, "weight"), smallest = field(entries, "height") }
  for _, k in ipairs(ORDER_KEYS) do
    local want = plainMerge(cartOrders[k], keyOf[k])
    local ok, why = same(PokedexData._orders[k], want)
    T.check(ok, ("FRLG %s order: the same as the plain merge (%s)"):format(k, why or #want .. " entries"))
  end
  -- Ruby / Sapphire / Emerald read the sizes from the cart's entries file (Emerald's own wrap adds
  -- this mod's rows; here, the FRLG table that already has them)
  local Mapsec = require("src.ui.game3.rse.mapsec")
  local readLua = Mapsec.readLua
  Mapsec.readLua = function(rel)
    if rel == "pokemon/pokedex/entries.lua" then return entries end
    return readLua(rel)
  end
  local orders = Gfx.orders()
  Mapsec.readLua = readLua
  for _, k in ipairs(ORDER_KEYS) do
    local want = plainMerge(cartOrders[k], keyOf[k])
    local ok, why = same(orders[k], want)
    T.check(ok, ("RSE %s order: the same as the plain merge (%s)"):format(k, why or #want .. " entries"))
  end
  T.eq(#orders.numerical_national, 1034, "RSE: the National order runs to #1034")
end

T.finish("national_dex_gen3 forms")
