-- Standalone: luajit mods/national_dex_gen3/tests/form_looks_test.lua [game] (from the gen1recomp
-- root; FireRed by default, needs that cart imported).
--
-- The looks a Pokemon is born with (data/form_looks.lua, src/forms/core.lua F.look) on a Gen 3
-- game: Vivillon's pattern, Indeedee by gender (and one saved before she had a form), Toxtricity
-- by nature, the rare looks in the last bucket; a wild one takes its look as its battle is made
-- (never a trainer's), the party and the PC on a load, an egg as it hatches. Then the forms the
-- items and battles give: the Meteorite (Deoxys), the Costume Trunk and the Cap Case (Pikachu),
-- Xerneas' Active Mode, Minior's Core of its own colour.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
data.gen3Items = require("src.core.game3.items_data")

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })

local session = { version = GAME, party = {}, dex = nil }
local Runtime = require("src.core.game3.runtime")
Runtime.getSession = function() return session end
run.loader.events:emit("game.ready", {})

local ItemsData = require("src.core.game3.items_data")
local ItemUse = require("src.core.game3.item_use")
local Pokemon = require("src.core.game3.pokemon")
local Bag = require("src.core.game3.bag")
local State = require("src.core.game3.battle.state")
ItemsData.applyProfile(GAME)

local exports = run.loader.exports.national_dex_gen3
local G = exports._forms
T.check(G ~= nil, "the form changes are installed")
if not G then return T.finish() end
local FormFx = exports._formsFx
if FormFx then FormFx.choose = nil end      -- (the lists step through here; forms_change_test has them)
local F = G.forms()
local looks = H.module("data/form_looks.lua")
local rules = H.module("data/form_changes.lua")
local itemOf = {}
for _, it in ipairs(rules.items) do itemOf[it.slug] = it.index end

local function slot(id) return Pokemon.speciesFromName(id) end
-- a personality whose upper half falls in bucket b of n (and whose lower byte is `low`)
local function inBucket(b, n, low) return (b + n * 3) * 65536 + (low or 200) end
local function mon(id, personality, extra)
  local sp = slot(id)
  T.check(sp ~= nil, id .. " is a species")
  local m = { species = sp, speciesId = sp, level = 30, personality = personality or 0, otId = 1, nickname = "",
    ivs = { hp = 10, atk = 10, def = 10, spe = 10, spa = 10, spd = 10 },
    evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 }, moves = { 33 }, pp = { 35 }, maxPp = { 35 } }
  for k, v in pairs(extra or {}) do m[k] = v end
  Pokemon.applyStats(m)
  m.hp = m.maxHp
  return m
end
local function isA(m, id, label) T.eq(m.species, slot(id), label) end

-- ---- every look names a registered form
for base, l in pairs(looks) do
  T.check(slot(base) ~= nil, base .. ": the base is a species")
  for _, f in pairs(l.looks or {}) do T.check(slot(f) ~= nil, base .. ": its look " .. f .. " is a species") end
  for _, f in pairs(l.gender or {}) do T.check(slot(f) ~= nil, base .. ": its look " .. f .. " is a species") end
  if l.form then T.check(slot(l.form) ~= nil, base .. ": its look " .. l.form .. " is a species") end
end

-- ---- Vivillon: bucket 0 is the Meadow Pattern (the base), bucket i the i-th pattern
local v0 = mon("VIVILLON", inBucket(0, 20))
T.check(not F.look(v0), "a Vivillon of bucket 0 keeps the Meadow Pattern")
isA(v0, "VIVILLON", "(still the base)")
for i, f in ipairs(looks.VIVILLON.looks) do
  local v = mon("VIVILLON", inBucket(i, 20))
  T.check(F.look(v), "bucket " .. i .. " is a look of its own")
  isA(v, f, "bucket " .. i .. " is " .. f)
end
-- the same buckets as Spewpa's evolution (tools/form_list.py), so an evolved one agrees
local polar = mon("VIVILLON", inBucket(2, 20))
F.look(polar)
isA(polar, "VIVILLON_POLAR", "bucket 2 is the Polar Pattern")
T.eq(F.lookKey(polar), slot("VIVILLON_POLAR"), "and its look stays the one its facts give")
T.check(not F.look(polar), "a look is taken once")
-- a look is never taken away: a pattern its facts would not give stays (a save editor's, a trade's)
local odd = mon("VIVILLON_POLAR", inBucket(5, 20))
T.check(not F.look(odd), "a pattern its personality would not give is kept")
isA(odd, "VIVILLON_POLAR", "(still Polar)")
-- with its stats, HP and ability of the form
local before = mon("VIVILLON", inBucket(7, 20))
before.hp = before.maxHp - 5
F.look(before)
T.eq(before.hp, before.maxHp - 5, "the HP it had lost is kept")

-- ---- the rare looks: the LAST bucket, so a personality of 0 (scripted, test) is the usual one
for _, case in ipairs({ { "DUDUNSPARCE", 100, "DUDUNSPARCE_THREE_SEGMENT" }, { "MAUSHOLD", 100, "MAUSHOLD_FAMILY_OF_THREE" },
    { "PICHU", 100, "PICHU_SPIKY_EARED" }, { "MAGEARNA", 50, "MAGEARNA_ORIGINAL" }, { "ZARUDE", 50, "ZARUDE_DADA" },
    { "GIMMIGHOUL", 50, "GIMMIGHOUL_ROAMING" } }) do
  local plain = mon(case[1], 0)
  T.check(not F.look(plain), case[1] .. ": personality 0 is the usual look")
  local rare = mon(case[1], inBucket(case[2] - 1, case[2]))
  T.check(F.look(rare), case[1] .. ": the last bucket is the rare look")
  isA(rare, case[3], "(" .. case[3] .. ")")
end
local sq = mon("SQUAWKABILLY", inBucket(3, 4))
F.look(sq)
isA(sq, "SQUAWKABILLY_WHITE_PLUMAGE", "Squawkabilly bucket 3 is White Plumage")
local tg = mon("TATSUGIRI", inBucket(1, 3))
F.look(tg)
isA(tg, "TATSUGIRI_DROOPY", "Tatsugiri bucket 1 is Droopy")

-- ---- Toxtricity: its own nature (personality % 25)
local amped, lowkey = mon("TOXTRICITY", 3), mon("TOXTRICITY", 5)    -- Adamant / Bold
T.check(not F.look(amped), "an Adamant Toxtricity is Amped")
T.check(F.look(lowkey), "a Bold one is Low Key")
isA(lowkey, "TOXTRICITY_LOW_KEY", "(Low Key)")

-- ---- Indeedee: by gender, both ways; the base is male-only now
T.eq(Pokemon.gender(slot("INDEEDEE"), 0), "M", "the base Indeedee is male")
T.eq(Pokemon.gender(slot("INDEEDEE_FEMALE"), 255), "F", "the female form is female")
local she = mon("INDEEDEE", 40)                         -- (a female's personality at 127)
T.check(F.look(she), "a saved Indeedee that was female becomes the female form")
isA(she, "INDEEDEE_FEMALE", "(INDEEDEE_FEMALE)")
local he = mon("INDEEDEE_FEMALE", 200)
T.check(F.look(he), "and one of a male's personality in the female form goes back")
isA(he, "INDEEDEE", "(INDEEDEE)")
T.check(not F.look(mon("INDEEDEE", 200)), "a male stays")

-- ---- a battle-only look is never taken outside one: Minior keeps its shell
T.check(not F.look(mon("MINIOR", inBucket(3, 7))), "Minior keeps its shell outside a battle")

-- ---- the party and the PC: on a load, and as the PC is written
local p1, p2 = mon("VIVILLON", inBucket(1, 20)), mon("INDEEDEE", 10)
session.party = { p1 }
session.storage = { boxes = { { mons = { p2 } } } }
run.loader.events:emit("save.loaded", {})
isA(p1, "VIVILLON_ICY_SNOW", "the party takes its looks on a load")
isA(p2, "INDEEDEE_FEMALE", "and the PC (a female Indeedee from before)")

-- ---- an egg: its look before the hatching shows it
local hatched = mon("VIVILLON", inBucket(4, 20))
run.loader.events:emit("egg.hatched", { mon = hatched, slot = 1 })
isA(hatched, "VIVILLON_CONTINENTAL", "a hatched one takes its look")

-- ---- a wild one: as its battle is made, the one a catch keeps; never a trainer's
local wild = mon("VIVILLON", inBucket(6, 20))
local st = State.new({ wild = true, playerParty = { mon("PIKACHU") }, foeMon = wild })
isA(wild, "VIVILLON_ELEGANT", "a wild Vivillon has its pattern")
T.eq(st.enemy.species, slot("VIVILLON_ELEGANT"), "and battles as it")
T.check(st.enemy.mon == wild, "(the Pokemon a catch keeps)")
local theirs = mon("VIVILLON", inBucket(6, 20))
State.new({ playerParty = { mon("PIKACHU") }, foeParty = { theirs } })
isA(theirs, "VIVILLON", "a trainer's Pokemon is left as it is")

-- ---- the Meteorite: Deoxys through its Formes and back
local bag = Bag.new()
local function useItem(slug, m)
  Bag.add(bag, itemOf[slug], 1)
  return (ItemUse.runModEffect(session, bag, itemOf[slug], m, 1)) and true or false
end
T.eq(itemOf["space-meteorite"], 986, "the Meteorite is item 986")
local dx = mon("DEOXYS")
session.party = { dx }
for _, f in ipairs({ "DEOXYS_ATTACK", "DEOXYS_DEFENSE", "DEOXYS_SPEED", "DEOXYS" }) do
  T.check(useItem("space-meteorite", dx), "the Meteorite works on Deoxys")
  isA(dx, f, "-> " .. f)
end
T.check(not useItem("space-meteorite", mon("PIKACHU")), "and on nothing else")

-- ---- the Costume Trunk: Pikachu in costume, with its move; the Cap Case's caps
local pk = mon("PIKACHU", 0, { moves = { 84, 0, 0, 0 }, pp = { 30, 0, 0, 0 }, maxPp = { 30, 0, 0, 0 } })
session.party = { pk }
T.check(useItem("costume-trunk", pk), "the Costume Trunk works on Pikachu")
isA(pk, "PIKACHU_COSPLAY", "-> Cosplay Pikachu")
T.check(useItem("costume-trunk", pk), "again")
isA(pk, "PIKACHU_ROCK_STAR", "-> Pikachu Rock Star")
T.check(Pokemon.knowsMove(pk, 309), "which learns Meteor Mash")
T.check(not useItem("cap-case", pk), "the Cap Case does nothing to one in costume")
for _ = 1, 5 do useItem("costume-trunk", pk) end
isA(pk, "PIKACHU", "the trunk steps back to plain Pikachu")
T.check(not Pokemon.knowsMove(pk, 309), "Meteor Mash goes with the costume")
T.check(useItem("cap-case", pk), "the Cap Case works on Pikachu")
isA(pk, "PIKACHU_ORIGINAL_CAP", "-> the Original Cap")
T.check(not useItem("cap-case", mon("RAICHU")), "and not on Raichu")
T.eq(#(Pokemon.evolutions and Pokemon.evolutions(slot("PIKACHU_ORIGINAL_CAP")) or {}), 0, "a Pikachu in a cap does not evolve")

-- ---- a rare look still evolves as its base does: the Roaming Gimmighoul into Gholdengo
local function evolvesInto(from, to)
  for _, row in ipairs(Pokemon.evolutions(slot(from))) do
    if tonumber(row.target or row[3]) == slot(to) then return true end
  end
  return false
end
T.check(evolvesInto("GIMMIGHOUL", "GHOLDENGO"), "Gimmighoul evolves into Gholdengo")
T.check(evolvesInto("GIMMIGHOUL_ROAMING", "GHOLDENGO"), "and so does the Roaming Form")

-- ---- Xerneas: Active Mode as it enters a battle
local xr = mon("XERNEAS")
T.eq(F.enterRule(xr) and F.enterRule(xr).form, "XERNEAS_ACTIVE", "Xerneas is in Active Mode in a battle")
isA(xr, "XERNEAS", "(Neutral outside)")

-- ---- Minior: each core has its rule, for the battle presenter
for _, f in pairs(looks.MINIOR.looks) do
  T.check(F.byId[f] ~= nil and F.byId[f].scope == "active", f .. ": a battle form of its own")
end

-- ---- for a mod that shows a wild one before its battle: the number it will be there
local lookOf = exports.lookOf
T.eq(lookOf(slot("VIVILLON"), inBucket(2, 20)), slot("VIVILLON_POLAR"), "lookOf: the Polar Pattern")
T.eq(lookOf(slot("VIVILLON"), 0), slot("VIVILLON"), "the base for bucket 0")
T.eq(lookOf(slot("VIVILLON_SUN"), inBucket(2, 20)), slot("VIVILLON_SUN"), "a look stays")
T.eq(lookOf(slot("INDEEDEE"), 1), slot("INDEEDEE_FEMALE"), "a female Indeedee")
T.eq(lookOf(slot("TOXTRICITY"), 1), slot("TOXTRICITY_LOW_KEY"), "a Lonely Toxtricity")
T.eq(lookOf(slot("MINIOR"), inBucket(2, 7)), slot("MINIOR"), "Minior's Core only shows in a battle")
T.eq(lookOf(19, 12345), 19, "a Rattata is a Rattata")
T.eq(lookOf(19), 19, "no personality, no look")
T.eq(lookOf("x", "y"), "x", "nor from rubbish")
for _, id in ipairs({ "VIVILLON", "INDEEDEE", "TOXTRICITY", "SQUAWKABILLY", "PICHU", "MAUSHOLD" }) do
  local same = true
  for i = 1, 200 do
    local p = (i * 2654435761) % 4294967296
    local wild = mon(id, p)
    F.look(wild)
    same = same and lookOf(slot(id), p) == wild.species
  end
  T.check(same, id .. ": the same answer the battle gives")
end

return T.finish("national_dex_gen3 form looks")
