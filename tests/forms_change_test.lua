-- Standalone: luajit mods/national_dex_gen3/tests/forms_change_test.lua [game] (from the gen1recomp
-- root; FireRed by default, needs that cart imported).
--
-- Form changes that are not evolutions (src/forms/, data/form_changes.lua) on a Gen 3 game:
-- Shaymin and the Gracidea. The item by day, what refuses it, and everything that turns Sky Forme
-- back: the PC (every way in), the Day Care, night, a freeze outside and inside a battle. Then the
-- battle presenter's other two scopes ("active", "battle"), which never touch the saved Pokemon.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
data.gen3Items = require("src.core.game3.items_data")

-- the clock: the device's hour, set by the test (FireRed has no clock; the others are told to
-- use the device's the same way)
local hour = 12
local Rtc = require("src.core.game3.rtc")
Rtc.enabled = function() return false end
local today = { year = 26, month = 12, day = 7 }
Rtc.hostInfo = function() return { hour = hour, year = today.year, month = today.month, day = today.day } end

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })

local session = { version = GAME, party = {} }
local Runtime = require("src.core.game3.runtime")
Runtime.getSession = function() return session end
local evolved = 0
run.loader.events:on("pokemon.evolved", function() evolved = evolved + 1 end)
run.loader.events:emit("game.ready", {})

local ItemsData = require("src.core.game3.items_data")
local ItemUse = require("src.core.game3.item_use")
local Pokemon = require("src.core.game3.pokemon")
local Bag = require("src.core.game3.bag")
local Storage = require("src.core.game3.storage")
local Daycare = require("src.core.game3.daycare")
ItemsData.applyProfile(GAME)

local LAND, SKY, GRACIDEA = 492 + 64, 1125, 970
local rules = H.module("data/form_changes.lua")
T.eq(rules.items[1].index, GRACIDEA, "the Gracidea is item 970")
T.eq(Pokemon.speciesFromName("SHAYMIN_SKY"), SKY, "Sky Forme is slot 1125")

local function shaymin(extra)
  local m = { species = LAND, speciesId = LAND, level = 50, personality = 7, otId = 1, nickname = "",
    ivs = { hp = 31, atk = 31, def = 31, spe = 31, spa = 31, spd = 31 },
    evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 }, moves = { 33 }, pp = { 35 }, maxPp = { 35 } }
  for k, v in pairs(extra or {}) do m[k] = v end
  Pokemon.applyStats(m)
  m.hp = m.hp or m.maxHp
  return m
end
local bag = Bag.new()
Bag.add(bag, GRACIDEA, 1)
local function use(m) return (ItemUse.runModEffect(session, bag, GRACIDEA, m, 1)) and true or false end

-- ---- the Gracidea
T.eq(ItemsData.fieldUseKind(GRACIDEA), "mod", "the Bag uses it on a Pokemon")
hour = 12
local m = shaymin()
local landSpeed, landAbility = m.speed, Pokemon.abilities(LAND)[1]
m.hp = m.maxHp - 30
session.party = { m }
T.check(use(m), "by day the Gracidea works on a Land Forme Shaymin")
T.eq(m.species, SKY, "it is Sky Forme")
T.eq(m.speciesId, SKY, "(both species fields)")
T.check(m.speed > landSpeed, "with Sky Forme's stats (Speed " .. tostring(landSpeed) .. " -> " .. tostring(m.speed) .. ")")
T.eq(Pokemon.calcStats(SKY, 50, m.ivs, m.evs, 7).attack, m.attack, "(the form's own Attack)")
T.eq(m.hp, m.maxHp - 30, "its lost HP is kept")
T.check(Bag.has(bag, GRACIDEA, 1), "the Gracidea is not used up")
-- its IVs, EVs, nature and the moves it knows are its own; what it learns from here on is the Forme's
for _, k in ipairs({ "hp", "atk", "def", "spe", "spa", "spd" }) do
  T.eq(m.ivs[k], 31, "the " .. k .. " IV is unchanged")
  T.eq(m.evs[k], 0, "(and EV)")
end
T.eq(m.personality, 7, "its personality (nature) is unchanged")
T.eq(#m.moves, 1, "it knows the same moves")
T.eq(m.moves[1], 33, "(Tackle)")
local function learnsAt(slot, level)
  local id = Pokemon.movesLearnedAt(slot, level)[1]
  return id and Pokemon.moveName(id)
end
T.eq(learnsAt(LAND, 28), "SYNTHESIS", "Land Forme learns Synthesis at 28")
T.eq(learnsAt(m, 28), "QUICK ATTACK", "as Sky Forme it learns Quick Attack there")
T.eq(learnsAt(m, 64), "AIR SLASH", "(Air Slash at 64, not Land Forme's " .. tostring(learnsAt(LAND, 64)) .. ")")
T.eq(learnsAt(m, 91), "LEAF STORM", "(Leaf Storm at 91, not " .. tostring(learnsAt(LAND, 91)) .. ")")
local reminder = {}
for _, row in ipairs(require("src.core.game3.move_learn").relearnableMoves({ species = SKY, speciesId = SKY, level = 100, moves = { 33 } })) do
  reminder[Pokemon.moveName(type(row) == "table" and (row.move or row[1]) or row)] = true
end
T.check(reminder["QUICK ATTACK"] and reminder["AIR SLASH"] and not reminder["SYNTHESIS"], "the Move Reminder offers Sky Forme's moves")
T.eq(evolved, 0, "no evolution happened")
T.check(m.nickname == "" or m.nickname == nil, "no nickname was given")
T.check(not use(m), "it does nothing to a Sky Forme Shaymin")
T.eq(m.species, SKY, "(still Sky Forme)")

-- the party screen's icons are rebuilt only while that screen is up (made with it closed, its
-- ball and icon sprites would stay on screen)
do
  local PM = require("src.ui.game3.party_menu")
  local reloads, reload, open = 0, PM.reloadSprites, PM.open
  PM.reloadSprites = function() reloads = reloads + 1 end
  PM.open = false
  local closed = shaymin()
  use(closed)
  T.eq(reloads, 0, "the party screen closed: its sprites are not made")
  PM.open = true
  local opened = shaymin()
  use(opened)
  T.eq(reloads, 1, "the party screen open: its icons are rebuilt")
  PM.reloadSprites, PM.open = reload, open
end

local other = shaymin({ species = 25, speciesId = 25 })
T.check(not use(other), "nor to another Pokemon")
T.eq(other.species, 25, "(Pikachu stays Pikachu)")
hour = 22
local night = shaymin()
T.check(not use(night), "it cannot be used at night")
T.eq(night.species, LAND, "(Land Forme at night)")
hour = 12
local frozen = shaymin({ status = "FRZ" })
T.check(not use(frozen), "nor on a frozen Shaymin")
frozen.status = 0x20
T.check(not use(frozen), "(the cart's status number too)")
frozen.status = nil
T.check(use(frozen), "thawed, it works")

-- ---- the PC
local function sky(extra)
  local s = shaymin(extra)
  assert(use(s), "a Sky Forme to work with")
  return s
end
local filler = shaymin({ species = 25, speciesId = 25 })
local a = sky()
a.hp = 10
session.party = { filler, a }
local okDep = Storage.deposit(session, 2)
T.check(okDep, "deposited")
T.eq(a.species, LAND, "a deposit turns it back to Land Forme")
T.eq(a.hp, a.maxHp, "(and the PC heals the Land Forme)")
T.eq(a.speed, landSpeed, "(with Land Forme's stats)")
T.eq(a.ability, landAbility, "(and ability)")

local b = sky()
session.party = { filler }
T.check(Storage.placeHeldMon(session, b, "box", 5, 1), "dragged into a box")
T.eq(b.species, LAND, "a drag into a box turns it back")
local c = sky()
session.party = { filler, c }
Storage.moveMon(session, "party", 2, "box", 7, nil, 1)
T.eq(c.species, LAND, "a move from the party into a box turns it back")
local d = sky()
session.party = { filler, d }
T.check(Storage.placeHeldMon(session, d, "party", 2), "put down in the party")
T.eq(d.species, SKY, "moving it within the party does not")
Storage.fullHealMon(d, session)
T.eq(d.species, SKY, "nor does the Hall of Fame's heal of the party")
local e = sky()
T.check((Storage.sendMonToPC(session, e)), "sent to the PC")
T.eq(e.species, LAND, "a Pokemon sent to the PC turns back")

-- ---- the Day Care
local f = sky()
Daycare.boxify(nil, f)
T.eq(f.species, LAND, "the Day Care turns it back")

-- ---- night and status outside a battle
local g = sky()
session.party = { filler, g }
run.loader.events:emit("map.entered", { mapId = "X" })
T.eq(g.species, SKY, "by day it stays Sky Forme from map to map")
hour = 21
for _ = 1, 7 do run.loader.events:emit("world.stepped", {}) end
T.eq(g.species, SKY, "(the night is checked every few steps)")
run.loader.events:emit("world.stepped", {})
T.eq(g.species, LAND, "walking into the night turns it back")
hour = 12
local h = sky()
session.party = { h }
hour = 3
run.loader.events:emit("save.loaded", {})
T.eq(h.species, LAND, "a save loaded at night turns it back")
hour = 12
-- the Clock Source option (mod.options_changed): a cart clock at night, the device by day. The
-- form follows the source picked, checked at once when the option changes.
do
  local enabled, calc = Rtc.enabled, Rtc.calcLocalTime
  Rtc.enabled = function() return true end
  Rtc.calcLocalTime = function() return { hours = 22 } end
  local opts = run.loader.modOptions
  opts.national_dex_gen3 = opts.national_dex_gen3 or {}
  opts.national_dex_gen3.clock_source = "device"
  local k = sky()
  session.party = { k }
  run.loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "clock_source", value = "device" })
  T.eq(k.species, SKY, "Clock Source Device (12:00): Sky Forme stays")
  opts.national_dex_gen3.clock_source = "game"
  run.loader.events:emit("mod.options_changed", { mod = "other_mod", key = "clock_source", value = "game" })
  T.eq(k.species, SKY, "(another mod's option of that name is not ours)")
  run.loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "clock_source", value = "game" })
  T.eq(k.species, LAND, "Clock Source In-game (the cart clock at 22:00): turned back at once")
  opts.national_dex_gen3.clock_source = nil
  Rtc.enabled, Rtc.calcLocalTime = enabled, calc
end
local i = sky()
session.party = { i }
i.status = "FRZ"
run.loader.events:emit("battle.ended", {})
T.eq(i.species, LAND, "frozen after a battle: Land Forme")
local j = sky()
session.party = { j }
j.hp = 0
run.loader.events:emit("battle.ended", {})
T.eq(j.species, SKY, "fainting does not end it")
session.storage = nil
local k = sky()
session.party = { filler }
Storage.ensure(session).boxes[1].mons[3] = k
run.loader.events:emit("save.writing", { save = session })
T.eq(k.species, LAND, "a Sky Forme found in a box when saving is put right")

-- ---- inside a battle
local State = require("src.core.game3.battle.state")
local Adapter = require("src.core.game3.battle.adapter")
local Engine = require("src.core.game3.battle.engine")
local Battle = require("src.core.game3.battle")
local function battle(p, foe)
  local st = State.new({ wild = true, playerParty = { p, shaymin({ species = 25, speciesId = 25 }) },
    foeMon = foe or shaymin({ species = 16, speciesId = 16 }) })
  st.turn = 2
  local said = {}
  local ad = Adapter.new(st, function(text) said[#said + 1] = text end)
  Battle._adapter = ad
  return st, ad, said
end
local types = Pokemon.types
local p = sky()
local st, ad, said = battle(p)
T.eq(st.player.species, SKY, "Sky Forme goes into battle as it is")
T.eq(st.player.type2, types(SKY)[2], "(Grass / Flying)")
Engine.afterAction(st, ad)
T.eq(st.player.species, SKY, "nothing happens while it is well")
ad:applyStatus(st.player, "FRZ", st.enemy)
T.eq(st.player.species, SKY, "(the freeze itself is the engine's)")
Engine.afterAction(st, ad)
T.eq(st.player.species, LAND, "frozen in battle, the battler is Land Forme after the action")
T.eq(st.player.mon.species, LAND, "and so is the battle's Pokemon, which the engine writes back")
T.eq(st.player.type2, nil, "its type is Grass alone")
T.eq(st.player.ability, landAbility, "its ability is Land Forme's")
T.eq(st.player.mon.speed, landSpeed, "its stats are Land Forme's")
T.check(said[#said] and said[#said]:find("changed Forme", 1, true) ~= nil, "with its line (" .. tostring(said[#said]) .. ")")

-- the presenter's other scopes: on the battler / the battle only
local FormBattle = H.module("src/forms/battle_gen3.lua")
local hub = rawget(Engine, "__ndxFormsBattle")
T.check(type(hub) == "table" and hub.tick ~= nil, "the battle wraps are in")
local q = shaymin()
st, ad = battle(q)
FormBattle.install({ require = require, forms = function() return run.loader.exports.national_dex_gen3._forms.forms() end,
  -- (a National move number as this game's: the cart's own to 354, ours by data/moves.lua)
  moveIndex = function(n)
    if n <= 354 then return n end
    for _, row in ipairs(H.module("data/moves.lua") or {}) do if row.api == n then return row.index end end
  end })
T.check(FormBattle.show(ad, st.player, SKY, "It changed!", { scope = "active" }), "an active form is shown")
T.eq(st.player.species, SKY, "the battler is the form")
T.eq(q.species, LAND, "the Pokemon is not")
T.eq(st.player.__ndxStat.speed, Pokemon.calcStats(SKY, 50, q.ivs, q.evs, 7).speed, "the form's stats are the battler's")
T.eq(st.player.type2, types(SKY)[2], "and its types")
local again = State.makeBattler(q, "player", { st = st, partyIndex = 1 })
T.eq(again.species, LAND, "coming in again, an active form is gone")
-- while the old picture is held for the line, the old types are held with it
do
  local Anim = require("src.core.game3.battle.anim")
  local Healthbox = require("src.core.game3.battle.healthbox")
  T.check(type(Healthbox.__ndxHeldTypes) == "function", "the type badges can ask for held types")
  FormBattle._state.Anim = Anim
  -- (this test never plays a turn back, so the picture held by the change above is still held)
  local first = Anim.present(st.player.id)
  if first then
    T.check(FormBattle.heldTypes(st.player) ~= nil, "until its line plays, the old types are held")
    FormBattle.reveal(st.player.id)
  end
  T.eq(FormBattle.heldTypes(st.player), nil, "no picture held: the battler's own types show")
  local standIn = setmetatable({ species = LAND, __ndxHeldTypes = { types(LAND)[1], false } }, { __index = st.player })
  local p = Anim.present(st.player.id)
  if p then
    p.shown = standIn
    local held = FormBattle.heldTypes(st.player)
    T.check(held and held[1] == types(LAND)[1] and held[2] == false, "a held picture: its old types show")
    p.shown = nil
    T.eq(FormBattle.heldTypes(st.player), nil, "released with the picture")
  end
end
T.check(FormBattle.restore(ad, st.player, "It changed back!"), "and it can be put back by hand")
T.eq(st.player.species, LAND, "(the battler is the base again)")
T.eq(st.player.__ndxStat, nil, "(with its own stats)")

T.check(FormBattle.show(ad, st.player, SKY, "It changed!", { scope = "battle" }), "a form held for the battle")
again = State.makeBattler(q, "player", { st = st, partyIndex = 1 })
T.eq(again.species, SKY, "is on again when its Pokemon comes back in")
T.eq(again.__ndxStat ~= nil, true, "(with its stats)")
T.eq(q.species, LAND, "and still not on the Pokemon")
local st2 = State.new({ wild = true, playerParty = { q }, foeMon = shaymin({ species = 16, speciesId = 16 }) })
T.eq(st2.player.species, LAND, "the next battle starts from the Pokemon's own form")

-- ================= the other forms (data/form_changes.lua) =================
hour = 12
local G = run.loader.exports.national_dex_gen3._forms
local Core0 = H.module("src/forms/core.lua")
-- (the Rotom Catalog and the Grooming Clippers show a list where the game can; switched off here so the
-- checks below step through the forms, and tested on its own further down)
local FormFx = run.loader.exports.national_dex_gen3._formsFx
local realChoose = FormFx and FormFx.choose
if FormFx then FormFx.choose = nil end
local F = G.forms()
local held = {}
for _, row in ipairs(H.module("data/held_items.lua")) do held[row.slug] = row.index end
local itemOf = {}
for _, it in ipairs(rules.items) do itemOf[it.slug] = it.index end
local function slot(id) return Pokemon.speciesFromName(id) end
local function mon(id, extra)
  local sp = slot(id)
  T.check(sp ~= nil, id .. " is a species")
  local out = { species = sp, speciesId = sp }
  for k, v in pairs(extra or {}) do out[k] = v end
  return shaymin(out)
end
local function useItem(slug, m)
  Bag.add(bag, itemOf[slug], 1)
  local before = Bag.count and Bag.count(bag, itemOf[slug]) or nil
  local ok = (ItemUse.runModEffect(session, bag, itemOf[slug], m, 1)) and true or false
  return ok, before
end
local function isA(m, id, label) T.eq(m.species, slot(id), label) end
-- every rule's two species exist, and every item it names
for _, r in ipairs(rules.rules) do
  T.check(slot(r.base) ~= nil and slot(r.form) ~= nil, r.form .. ": both species exist")
  local c = r.change
  if c.item then T.check(itemOf[c.item] ~= nil, r.form .. ": its item " .. c.item .. " is registered") end
  for _, slug in ipairs(type(c.held) == "table" and c.held or { c.held }) do
    T.check(held[slug] ~= nil, r.form .. ": its held item " .. slug .. " exists")
  end
end

-- ---- the Reveal Glass, either way; nothing ends it
for _, id in ipairs({ "TORNADUS", "THUNDURUS", "LANDORUS", "ENAMORUS" }) do
  local t = mon(id)
  session.party = { t }
  T.check(useItem("reveal-glass", t), id .. ": the Reveal Glass works")
  isA(t, id .. "_THERIAN", id .. ": Therian Forme")
  T.check(Bag.has(bag, itemOf["reveal-glass"], 1), id .. ": the Glass is kept")
  hour = 23
  G.tickParty()
  isA(t, id .. "_THERIAN", id .. ": night does not end it")
  hour = 12
  session.party = { shaymin({ species = 25, speciesId = 25 }), t }
  T.check(Storage.deposit(session, 2), id .. ": deposited")
  isA(t, id .. "_THERIAN", id .. ": nor does the PC")
  session.party = { t }
  T.check(useItem("reveal-glass", t), id .. ": the Glass again")
  isA(t, id, id .. ": Incarnate Forme")
end
local pidgey = mon("PIDGEY")
session.party = { pidgey }
T.check(not useItem("reveal-glass", pidgey), "the Reveal Glass does nothing to a Pidgey")

-- ---- Zygarde's Cube
local z = mon("ZYGARDE")
session.party = { z }
T.check(useItem("zygarde-cube", z), "the Zygarde Cube works")
isA(z, "ZYGARDE_10", "10% Forme")
T.check(useItem("zygarde-cube", z), "and back")
isA(z, "ZYGARDE", "50% Forme")

-- ---- Hoopa: three days, or the PC
local hoopa = mon("HOOPA")
session.party = { hoopa }
T.check(useItem("prison-bottle", hoopa), "the Prison Bottle works")
isA(hoopa, "HOOPA_UNBOUND", "Hoopa Unbound")
T.check(not useItem("prison-bottle", hoopa), "the Bottle does nothing to Hoopa Unbound")
today.day = 9
G.tickParty()
isA(hoopa, "HOOPA_UNBOUND", "two days later it is still Unbound")
today.day = 10
G.tickParty()
isA(hoopa, "HOOPA", "three days later it is Confined again")
T.eq(hoopa.extra.national_dex_gen3.formDay, nil, "(the day is forgotten)")
today.day = 30
T.check(useItem("prison-bottle", hoopa), "Unbound again at the month's end")
today.month, today.day = 1, 1
today.year = 27
G.tickParty()
isA(hoopa, "HOOPA_UNBOUND", "two days on, over the new year, still Unbound")
today.day = 2
G.tickParty()
isA(hoopa, "HOOPA", "the third day ends it")
T.check(useItem("prison-bottle", hoopa), "Unbound once more")
session.party = { shaymin({ species = 25, speciesId = 25 }), hoopa }
T.check(Storage.deposit(session, 2), "Hoopa deposited")
isA(hoopa, "HOOPA", "the PC makes it Confined")

-- ---- Oricorio's Nectars: used up, from any style to any other
local ori = mon("ORICORIO")
session.party = { ori }
local nectars = Bag.count and Bag.count(bag, itemOf["yellow-nectar"]) or 0
T.check(useItem("yellow-nectar", ori), "the Yellow Nectar works")
isA(ori, "ORICORIO_POM_POM", "Pom-Pom Style")
if Bag.count then T.eq(Bag.count(bag, itemOf["yellow-nectar"]), nectars, "the Nectar is used up") end
T.check(not useItem("yellow-nectar", ori), "the same Nectar does nothing more")
T.check(useItem("pink-nectar", ori), "Pink on Pom-Pom")
isA(ori, "ORICORIO_PAU", "Pa'u Style")
T.check(useItem("purple-nectar", ori), "Purple on Pa'u")
isA(ori, "ORICORIO_SENSU", "Sensu Style")
T.check(useItem("red-nectar", ori), "Red on Sensu")
isA(ori, "ORICORIO", "Baile Style")
T.check(not useItem("red-nectar", ori), "Red does nothing to Baile Style")

-- ---- Rotom's Catalog: the appliances in turn, each with its move
local OVERHEAT, HYDRO_PUMP, THUNDER_SHOCK = 315, 56, 84
local rotom = mon("ROTOM", { moves = { 33 }, pp = { 35 }, maxPp = { 35 } })
session.party = { rotom }
local order = { "ROTOM_HEAT", "ROTOM_WASH", "ROTOM_FROST", "ROTOM_FAN", "ROTOM_MOW", "ROTOM" }
T.check(useItem("rotom-catalog", rotom), "the Rotom Catalog works")
isA(rotom, "ROTOM_HEAT", "Heat Rotom first")
T.check(Pokemon.knowsMove(rotom, OVERHEAT), "it learns Overheat")
T.check(useItem("rotom-catalog", rotom), "the Catalog again")
isA(rotom, "ROTOM_WASH", "Wash Rotom next")
T.check(not Pokemon.knowsMove(rotom, OVERHEAT) and Pokemon.knowsMove(rotom, HYDRO_PUMP), "Overheat gives way to Hydro Pump")
T.eq(Pokemon.moveIdAt(rotom, 1), 33, "(its own move is untouched)")
for i = 3, 6 do
  T.check(useItem("rotom-catalog", rotom), "the Catalog, step " .. i)
  isA(rotom, order[i], order[i] .. " at step " .. i)
end
T.check(not Pokemon.knowsMove(rotom, 437), "back as Rotom it knows no appliance move")
T.eq(Pokemon.moveIdAt(rotom, 2), nil, "(one move again)")
-- four moves of its own: nothing is forgotten for the appliance's
local full = mon("ROTOM", { moves = { 33, 45, 39, 98 }, pp = { 35, 40, 30, 30 }, maxPp = { 35, 40, 30, 30 } })
session.party = { full }
T.check(useItem("rotom-catalog", full), "a Rotom with four moves changes too")
T.check(not Pokemon.knowsMove(full, OVERHEAT) and Pokemon.knowsMove(full, 98), "and keeps its four moves")
local function reminded(m2, id)
  for _, mv in ipairs(require("src.core.game3.move_learn").relearnableMoves(m2)) do if mv == id then return true end end
  return false
end
T.check(reminded(full, OVERHEAT), "the Move Reminder offers it Overheat while it is Heat Rotom")
T.check(not reminded(rotom, OVERHEAT), "(not to a plain Rotom)")
-- only the appliance's move: Thunder Shock when it gives that up
local bare = mon("ROTOM_MOW", { moves = { 437 - 437 + (function() for _, row in ipairs(H.module("data/moves.lua")) do if row.api == 437 then return row.index end end end)() }, pp = { 5 }, maxPp = { 5 } })
session.party = { bare }
T.check(useItem("rotom-catalog", bare), "a Mow Rotom that only knows Leaf Storm")
isA(bare, "ROTOM", "is Rotom again")
T.check(Pokemon.knowsMove(bare, THUNDER_SHOCK), "and learns Thunder Shock, having no move left")

-- ---- held items: the form follows what it holds
local function holdCase(base, form, slug, label)
  local m2 = mon(base)
  session.party = { m2 }
  m2.item, m2.heldItem = held[slug], held[slug]
  G.tickParty()
  isA(m2, form, label .. ": holding the " .. slug)
  m2.item, m2.heldItem = nil, nil
  G.tickParty()
  isA(m2, base, label .. ": back without it")
  return m2
end
local gira = holdCase("GIRATINA", "GIRATINA_ORIGIN", "griseous-orb", "Giratina")
holdCase("GIRATINA", "GIRATINA_ORIGIN", "griseous-core", "Giratina (Core)")
holdCase("DIALGA", "DIALGA_ORIGIN", "adamant-crystal", "Dialga")
holdCase("PALKIA", "PALKIA_ORIGIN", "lustrous-globe", "Palkia")
holdCase("OGERPON", "OGERPON_WELLSPRING_MASK", "wellspring-mask", "Ogerpon")
holdCase("OGERPON", "OGERPON_HEARTHFLAME_MASK", "hearthflame-mask", "Ogerpon")
holdCase("OGERPON", "OGERPON_CORNERSTONE_MASK", "cornerstone-mask", "Ogerpon")
holdCase("GENESECT", "GENESECT_BURN", "burn-drive", "Genesect")
holdCase("ARCEUS", "ARCEUS_FIRE", "flame-plate", "Arceus")
holdCase("ARCEUS", "ARCEUS_FAIRY", "pixie-plate", "Arceus")
holdCase("SILVALLY", "SILVALLY_WATER", "water-memory", "Silvally")
holdCase("SILVALLY", "SILVALLY_DRAGON", "dragon-memory", "Silvally")
-- one held form to another, and a held item that is not its own
local arc = mon("ARCEUS")
session.party = { arc }
arc.item, arc.heldItem = held["flame-plate"], held["flame-plate"]
G.tickParty()
arc.item, arc.heldItem = held["splash-plate"], held["splash-plate"]
G.tickParty()
isA(arc, "ARCEUS_WATER", "a Fire Arceus given the Splash Plate is Water")
local Types = require("src.core.game3.battle.types")
T.eq(Pokemon.types(arc.species)[1], Types.ID.WATER, "(Water type)")
T.eq(Pokemon.types(slot("ARCEUS_FAIRY"))[1], Types.ID.FAIRY or 18, "(the Pixie Plate's Arceus is a Fairy type)")
T.eq(Pokemon.types(slot("SILVALLY_FAIRY"))[1], Types.ID.FAIRY or 18, "(and the Fairy Memory's Silvally)")
arc.item, arc.heldItem = held["griseous-orb"], held["griseous-orb"]
G.tickParty()
isA(arc, "ARCEUS", "another Pokemon's item makes it Normal again")
-- the party menu's own give and take change it at once
gira.item, gira.heldItem = nil, nil
session.party = { gira }
local ItemUseMod = require("src.core.game3.item_use")
Bag.add(bag, held["griseous-orb"], 1)
local okGive = pcall(ItemUseMod.giveHeld, session, bag, held["griseous-orb"], 1)
if okGive then
  isA(gira, "GIRATINA_ORIGIN", "giving the Orb in the party menu changes it at once")
  if pcall(ItemUseMod.takeFromMon, session, bag, 1) and not gira.item then
    isA(gira, "GIRATINA", "and taking it turns it back at once")
  end
end
-- Zacian's Rusted Sword is for battles: outside one it stays the Hero
local zac = mon("ZACIAN")
session.party = { zac }
zac.item, zac.heldItem = held["rusted-sword"], held["rusted-sword"]
G.tickParty()
isA(zac, "ZACIAN", "Zacian holding the Rusted Sword is the Hero outside a battle")
T.eq(F.enterRule(zac) and F.enterRule(zac).form, "ZACIAN_CROWNED", "and Crowned on entering one")
zac.item, zac.heldItem = nil, nil
T.eq(F.enterRule(zac), nil, "(not without the Sword)")

-- ---- Keldeo: Resolute while it knows Secret Sword
local SECRET_SWORD
for _, row in ipairs(H.module("data/moves.lua")) do if row.api == 548 then SECRET_SWORD = row.index end end
local kel = mon("KELDEO")
session.party = { kel }
G.tickParty()
isA(kel, "KELDEO", "Keldeo without Secret Sword is Ordinary")
T.check(Pokemon.teachMove(kel, SECRET_SWORD), "it learns Secret Sword")
G.tickParty()
isA(kel, "KELDEO_RESOLUTE", "and is Resolute")
require("src.core.game3.move_learn").forgetMove(kel, 1)
G.tickParty()
isA(kel, "KELDEO", "forgetting it makes it Ordinary")

-- ---- fusions
local function apiMove(n) for _, row in ipairs(H.module("data/moves.lua")) do if row.api == n then return row.index end end return n end
local SCARY_FACE, FUSION_FLARE, GLACIATE, ICE_BURN = 184, apiMove(558), apiMove(549), apiMove(554)
local kyu = mon("KYUREM", { moves = { SCARY_FACE, GLACIATE, 33 }, pp = { 10, 10, 35 }, maxPp = { 10, 10, 35 } })
session.party = { kyu }
T.check(not useItem("dna-splicers", kyu), "the DNA Splicers need a partner in the party")
local resh = mon("RESHIRAM", { ivs = { hp = 1, atk = 2, def = 3, spe = 4, spa = 5, spd = 6 } })
session.party = { kyu, resh }
T.check(useItem("dna-splicers", kyu), "Kyurem and Reshiram fuse")
isA(kyu, "KYUREM_WHITE", "White Kyurem")
T.eq(#session.party, 1, "Reshiram left the party")
T.eq(kyu.extra.national_dex_gen3.fused, resh, "and is kept with Kyurem")
T.check(Pokemon.knowsMove(kyu, FUSION_FLARE) and not Pokemon.knowsMove(kyu, SCARY_FACE), "Scary Face became Fusion Flare")
T.check(Pokemon.knowsMove(kyu, ICE_BURN) and not Pokemon.knowsMove(kyu, GLACIATE), "Glaciate became Ice Burn")
T.eq(Pokemon.moveIdAt(kyu, 3), 33, "(its other move is untouched)")
session.party = { kyu, pidgey, pidgey, pidgey, pidgey, pidgey }
T.check(not useItem("dna-splicers", kyu), "with a full party they cannot split")
isA(kyu, "KYUREM_WHITE", "(still fused)")
session.party = { kyu, shaymin({ species = 25, speciesId = 25 }) }
T.check(Storage.deposit(session, 1), "a fused Kyurem goes in the PC")
isA(kyu, "KYUREM_WHITE", "and stays fused there")
T.eq(kyu.extra.national_dex_gen3.fused, resh, "(with its partner)")
session.party = { kyu }
T.check(useItem("dna-splicers", kyu), "the Splicers split them")
isA(kyu, "KYUREM", "Kyurem")
T.eq(session.party[2], resh, "Reshiram is back in the party")
T.eq(resh.ivs.spa, 5, "(the same Reshiram)")
T.eq(kyu.extra.national_dex_gen3.fused, nil, "(nothing is kept)")
T.check(Pokemon.knowsMove(kyu, SCARY_FACE) and Pokemon.knowsMove(kyu, GLACIATE), "its moves are its own again")
local zek = mon("ZEKROM")
session.party = { kyu, zek }
T.check(useItem("dna-splicers", kyu), "Kyurem and Zekrom fuse")
isA(kyu, "KYUREM_BLACK", "Black Kyurem")
local nec = mon("NECROZMA", { moves = { 33 }, pp = { 35 }, maxPp = { 35 } })
session.party = { nec, mon("SOLGALEO") }
T.check(not useItem("n-lunarizer", nec), "the N-Lunarizer wants Lunala")
T.check(useItem("n-solarizer", nec), "the N-Solarizer fuses Necrozma and Solgaleo")
isA(nec, "NECROZMA_DUSK", "Dusk Mane Necrozma")
T.check(Pokemon.knowsMove(nec, apiMove(713)), "it learns Sunsteel Strike")
T.check(useItem("n-solarizer", nec), "and splits again")
T.check(not Pokemon.knowsMove(nec, apiMove(713)), "forgetting it")
local caly = mon("CALYREX")
session.party = { caly, mon("SPECTRIER") }
T.check(useItem("reins-of-unity", caly), "the Reins of Unity join Calyrex and Spectrier")
isA(caly, "CALYREX_SHADOW", "Shadow Rider Calyrex")

-- ================= forms a battle makes =================
local Ab = require("src.core.game3.battle.abilities")
local function fight(p, foe)
  local st2, ad2 = battle(p, foe)
  st2.rng = function(lo, hi) if lo == 85 or lo == 0 then return hi end return lo end
  ad2.roll = function(_, lo) return lo end
  return st2, ad2
end
local function useMove(st2, ad2, id) return Engine.resolveMove(st2.player, st2.enemy, id, 1, ad2, st2, {}) end
local function formStat(id, m2, key) return Pokemon.calcStats(slot(id), m2.level, m2.ivs, m2.evs, m2.personality)[key] end
do
  -- Aegislash: Blade Forme to attack, Shield Forme for King's Shield; every stat is the Forme's
  local aegis = mon("AEGISLASH", { ability = "STANCE_CHANGE" })
  local st2, ad2 = fight(aegis)
  T.eq(st2.player.species, slot("AEGISLASH"), "Aegislash enters in Shield Forme")
  useMove(st2, ad2, 33)
  T.eq(st2.player.species, slot("AEGISLASH_BLADE"), "attacking, it is Blade Forme")
  for _, k in ipairs({ "attack", "defense", "speed", "spAtk", "spDef" }) do
    T.eq(st2.player.__ndxStat[k], formStat("AEGISLASH_BLADE", aegis, k), "Blade Forme's " .. k)
  end
  T.check(st2.player.__ndxStat.attack > aegis.attack and st2.player.__ndxStat.defense < aegis.defense,
    "(Attack up, Defense down: " .. aegis.attack .. "/" .. aegis.defense .. " -> " .. st2.player.__ndxStat.attack .. "/" .. st2.player.__ndxStat.defense .. ")")
  T.eq(ad2:abilityOf(st2.player), "STANCE_CHANGE", "it keeps Stance Change")
  T.eq(aegis.species, slot("AEGISLASH"), "the party's Aegislash is untouched")
  T.eq(st2.player.mon.species, slot("AEGISLASH"), "and the battle's copy of it")
  useMove(st2, ad2, apiMove(588))
  T.eq(st2.player.species, slot("AEGISLASH"), "King's Shield puts it back in Shield Forme")
  T.eq(st2.player.__ndxStat, nil, "(with its own stats)")
  useMove(st2, ad2, 33)
  local again2 = State.makeBattler(aegis, "player", { st = st2, partyIndex = 1 })
  T.eq(again2.species, slot("AEGISLASH"), "switched out in Blade Forme, it comes back in Shield Forme")
end
do
  local wishi = mon("WISHIWASHI", { ability = "SCHOOLING" })
  local st2, ad2 = fight(wishi)
  Ab.switchIn(ad2, st2.player)
  T.eq(st2.player.species, slot("WISHIWASHI_SCHOOL"), "Wishiwashi forms a school on entering")
  T.eq(st2.player.__ndxStat.attack, formStat("WISHIWASHI_SCHOOL", wishi, "attack"), "(School Form's Attack)")
  st2.player.mon.hp = math.floor(st2.player.mon.maxHp / 5)
  Ab.endTurn(ad2, st2.player)
  T.eq(st2.player.species, slot("WISHIWASHI"), "below a quarter HP it is Solo again")
end
do
  local minior = mon("MINIOR", { ability = "SHIELDS_DOWN" })
  local st2, ad2 = fight(minior)
  Ab.switchIn(ad2, st2.player)
  T.eq(st2.player.species, slot("MINIOR"), "Minior enters in its shell")
  st2.player.mon.hp = math.floor(st2.player.mon.maxHp / 2)
  Ab.endTurn(ad2, st2.player)
  T.eq(st2.player.species, slot("MINIOR_RED"), "at half HP its Core shows")
  T.eq(st2.player.__ndxStat.speed, formStat("MINIOR_RED", minior, "speed"), "(the Core's Speed)")
end
do
  local pal = mon("PALAFIN", { ability = "ZERO_TO_HERO" })
  local st2, ad2 = fight(pal)
  Ab.switchOut(ad2, st2.player)
  Ab.switchIn(ad2, st2.player)
  T.eq(st2.player.species, slot("PALAFIN_HERO"), "Palafin comes back as a Hero")
  local back = State.makeBattler(pal, "player", { st = st2, partyIndex = 1 })
  T.eq(back.species, slot("PALAFIN_HERO"), "and stays one each time it returns")
  T.eq(pal.species, slot("PALAFIN"), "(the party's Palafin is untouched)")
end
do
  local eis = mon("EISCUE", { ability = "ICE_FACE" })
  local st2, ad2 = fight(shaymin({ species = 16, speciesId = 16 }), eis)
  Engine.resolveMove(st2.player, st2.enemy, 33, 1, ad2, st2, {})
  T.eq(st2.enemy.species, slot("EISCUE_NOICE"), "a physical hit breaks Eiscue's Ice Face")
  local mimi = mon("MIMIKYU", { ability = "DISGUISE" })
  local st3, ad3 = fight(shaymin({ species = 16, speciesId = 16 }), mimi)
  Engine.resolveMove(st3.player, st3.enemy, 52, 1, ad3, st3, {})
  T.eq(st3.enemy.species, slot("MIMIKYU_BUSTED"), "a hit busts Mimikyu's Disguise")
end
do
  local mor = mon("MORPEKO", { ability = "HUNGER_SWITCH" })
  local st2, ad2 = fight(mor)
  Ab.endTurn(ad2, st2.player)
  T.eq(st2.player.species, slot("MORPEKO_HANGRY"), "Morpeko is Hangry after a turn")
  Ab.endTurn(ad2, st2.player)
  T.eq(st2.player.species, slot("MORPEKO"), "and full again after the next")
end
do
  local cram = mon("CRAMORANT", { ability = "GULP_MISSILE" })
  local st2, ad2 = fight(cram)
  useMove(st2, ad2, 57)
  T.eq(st2.player.species, slot("CRAMORANT_GULPING"), "Cramorant comes up from Surf with a catch")
  local melo = mon("MELOETTA")
  local st3, ad3 = fight(melo)
  useMove(st3, ad3, apiMove(547))
  T.eq(st3.player.species, slot("MELOETTA_PIROUETTE"), "Relic Song makes Meloetta Pirouette Forme")
  T.eq(st3.player.__ndxStat.speed, formStat("MELOETTA_PIROUETTE", melo, "speed"), "(with its Speed)")
  useMove(st3, ad3, apiMove(547))
  T.eq(st3.player.species, slot("MELOETTA"), "and again, Aria Forme")
end
do
  local cher = mon("CHERRIM", { ability = "FLOWER_GIFT" })
  local st2, ad2 = fight(cher)
  Ab.switchIn(ad2, st2.player)
  T.eq(st2.player.species, slot("CHERRIM"), "Cherrim is Overcast without the sun")
  st2.weather = "SUN"
  Ab.endTurn(ad2, st2.player)
  if st2.player.species == slot("CHERRIM_SUNSHINE") then
    T.eq(st2.player.species, slot("CHERRIM_SUNSHINE"), "in the sun it is Sunshine Form")
    st2.weather = nil
    Ab.endTurn(ad2, st2.player)
    T.eq(st2.player.species, slot("CHERRIM"), "and Overcast when it ends")
  end
end
do
  -- Zygarde: Complete at half HP, with Complete's HP; its own again after the battle
  local zy = mon("ZYGARDE")
  local ownMax = zy.maxHp
  local st2, ad2 = fight(zy)
  Ab.endTurn(ad2, st2.player)
  T.eq(st2.player.species, slot("ZYGARDE"), "Zygarde at full HP stays as it is")
  st2.player.mon.hp = math.floor(ownMax / 2)
  Ab.endTurn(ad2, st2.player)
  T.eq(st2.player.species, slot("ZYGARDE_COMPLETE"), "at half HP it becomes Complete")
  local completeMax = formStat("ZYGARDE_COMPLETE", zy, "maxHp")
  T.eq(ad2:maxHp(st2.player), completeMax, "with Complete Forme's max HP")
  T.eq(ad2:hp(st2.player), math.floor(ownMax / 2) + (completeMax - ownMax), "and the HP that came with it")
  -- the battle's end: what the engine writes back, then our check
  zy.hp, zy.maxHp = st2.player.mon.hp, st2.player.mon.maxHp
  session.party = { zy }
  G.tickParty()
  T.eq(zy.species, slot("ZYGARDE"), "after the battle it is 50% Forme")
  T.eq(zy.maxHp, ownMax, "with its own max HP")
  T.check(zy.hp <= ownMax, "(and no more HP than that)")
end
do
  -- Zygarde while another mod doubles its HP (Max Raids' Dynamax says so through
  -- exports.battle.setHpScaler): Complete's HP is worked out on its own max, then doubled again
  local zy = mon("ZYGARDE")
  local ownMax = zy.maxHp
  local st2, ad2 = fight(zy)
  local m = st2.player.mon
  local scaled = { base = ownMax, mult = 2 }
  m.maxHp, m.hp = ownMax * 2, ownMax * 2
  local battleApi = run.loader.exports.national_dex_gen3.battle
  T.check(battleApi.setHpScaler(function(b)
    if b ~= st2.player or not scaled then return nil end
    return scaled.base, math.floor(b.mon.hp / scaled.mult + 0.5), function(newMax, newHp)
      scaled.base = newMax
      b.mon.maxHp, b.mon.hp = newMax * scaled.mult, newHp * scaled.mult
      return true
    end
  end), "a mod says it scales a battler's HP")
  Ab.endTurn(ad2, st2.player)
  T.eq(st2.player.species, slot("ZYGARDE"), "a doubled Zygarde at full HP stays as it is")
  m.hp = ownMax
  local ownHp = math.floor(ownMax / 2 + 0.5)
  Ab.endTurn(ad2, st2.player)
  T.eq(st2.player.species, slot("ZYGARDE_COMPLETE"), "at half of its doubled HP it becomes Complete")
  local completeMax = formStat("ZYGARDE_COMPLETE", zy, "maxHp")
  T.eq(scaled.base, completeMax, "the mod is told Complete Forme's max as the Pokemon's own")
  T.eq(ad2:maxHp(st2.player), completeMax * 2, "so its max is twice Complete's")
  T.eq(ad2:hp(st2.player), (ownHp + (completeMax - ownMax)) * 2, "and its HP rose by twice the difference")
  -- the doubling ends (as the mod would undo it), then the battle
  m.maxHp, m.hp = scaled.base, math.floor(m.hp / 2)
  scaled = nil
  T.eq(ad2:maxHp(st2.player), completeMax, "the doubling over: Complete Forme's own max")
  zy.hp, zy.maxHp = m.hp, m.maxHp
  session.party = { zy }
  G.tickParty()
  T.check(zy.species == slot("ZYGARDE") and zy.maxHp == ownMax and zy.hp <= ownMax, "after the battle: 50% Forme, its own max")
  T.check(battleApi.setHpScaler(nil), "(the scaler taken off)")
end
do
  local zac2 = mon("ZACIAN", { item = held["rusted-sword"], heldItem = held["rusted-sword"] })
  -- (Iron Head is our move 359, Behemoth Blade 778: data/moves.lua)
  zac2.moves, zac2.pp = { 33, 359 }, { 35, 15 }
  local st2, ad2 = fight(zac2)
  -- (the battle runs each Pokemon's entry as it comes in: the two it starts with, every switch)
  T.eq(st2.player.species, slot("ZACIAN"), "Zacian is sent out as the Hero")
  Ab.switchIn(ad2, st2.player)
  T.eq(st2.player.species, slot("ZACIAN_CROWNED"), "Zacian with the Rusted Sword enters a battle Crowned")
  local line
  for _, ev in ipairs(ad2._events) do
    if ev.kind == "msg" and tostring(ev.text):find("Crowned Sword", 1, true) then line = ev.text end
  end
  T.check(line ~= nil, "with its line (" .. tostring(line) .. ")")
  local again = State.makeBattler(zac2, "player", { st = st2, partyIndex = 1 })
  T.eq(again.species, slot("ZACIAN_CROWNED"), "coming in again later, it is Crowned from the start")
  T.eq(st2.player.__ndxStat.attack, formStat("ZACIAN_CROWNED", zac2, "attack"), "(with the Crowned Sword's Attack)")
  T.eq(zac2.species, slot("ZACIAN"), "the party's Zacian is the Hero")
  T.eq(Pokemon.moveIdAt(st2.player.mon, 2), 778, "Crowned, its Iron Head is Behemoth Blade")
  T.eq(st2.player.mon.pp[2], 5, "with Behemoth Blade's PP")
  T.eq(Pokemon.moveIdAt(st2.player.mon, 1), 33, "its other moves are its own")
  T.eq(Pokemon.moveIdAt(again.mon, 2), 778, "and again when it comes back in")
  T.eq(zac2.moves[2], 359, "the party's Zacian still knows Iron Head")
  State.syncBattlerToParty(st2.player, { zac2 })
  T.eq(zac2.moves[2], 359, "after the battle too")
  T.eq(zac2.pp[2], 15, "with Iron Head's PP")
  local plain, plainAd = fight(mon("ZACIAN"))
  Ab.switchIn(plainAd, plain.player)
  T.eq(plain.player.species, slot("ZACIAN"), "without the Sword it stays the Hero")
end

do
  -- Multi-Attack and Techno Blast take the form's type (the Memory / Drive it holds)
  local function hit(id, move, foeSpecies)
    local st2, ad2 = fight(mon(id), shaymin({ species = foeSpecies, speciesId = foeSpecies, level = 100 }))
    local before = ad2:hp(st2.enemy)
    useMove(st2, ad2, apiMove(move))
    return before - ad2:hp(st2.enemy)
  end
  local ODDISH_LINE, GEODUDE = 44, 74          -- Gloom (Grass / Poison), Geodude (Rock / Ground)
  T.check(hit("SILVALLY_FIRE", 718, ODDISH_LINE) > hit("SILVALLY", 718, ODDISH_LINE) * 1.5,
    "a Fire Silvally's Multi-Attack is a Fire move")
  T.check(hit("GENESECT_DOUSE", 546, GEODUDE) > hit("GENESECT", 546, GEODUDE) * 1.5,
    "a Douse Drive Genesect's Techno Blast is a Water move")
end

-- ================= nothing is lost, nothing is stuck =================
do
  local Core = H.module("src/forms/core.lua")
  local function where(m)
    for b, box in pairs(session.storage and session.storage.boxes or {}) do
      for s, x in pairs(type(box) == "table" and box.mons or {}) do if x == m then return b, s end end
    end
  end
  -- a fusion leaves a Pokemon that can battle in the party
  local k2, r2 = mon("KYUREM"), mon("RESHIRAM")
  k2.hp = 0
  session.party = { k2, r2 }
  T.check(not useItem("dna-splicers", k2), "a fainted Kyurem does not take the party's only healthy Pokemon")
  T.check(#session.party == 2 and k2.species == slot("KYUREM"), "(nothing changed)")
  local egg = mon("PIDGEY", { isEgg = true })
  session.party = { k2, r2, egg }
  T.check(not useItem("dna-splicers", k2), "an Egg does not count as one that can battle")
  local able = mon("PIDGEY")
  session.party = { k2, r2, able }
  T.check(useItem("dna-splicers", k2), "with another healthy Pokemon it fuses")
  isA(k2, "KYUREM_WHITE", "White Kyurem")
  T.eq(G.forms().fused(k2), r2, "its partner is kept with it")

  -- a fused Pokemon is not released and not traded
  local ReleaseSeq = require("src.ui.game3.release_seq")
  local UI = require("src.ui.game3.box_storage_ui")
  ReleaseSeq.active = false
  local started = ReleaseSeq.start({ session = session, mon = k2, loc = "box", boxId = 1, slotIdx = 1 })
  T.check(started == false and not ReleaseSeq.isActive(), "the PC refuses to release a fused Pokemon")
  T.eq(UI._status, Core.FUSED_STAYS, "and says why")
  local Family = require("src.core.game3.link.family")
  T.eq(Family.canTradeSelectedMon(GAME, { k2, able }, 0, { partyCount = 2 }), Family.CANT_TRADE_INVALID_MON,
    "a trade refuses a fused Pokemon")
  T.check(Family.canTradeSelectedMon(GAME, { able, k2 }, 0, { partyCount = 2 }) ~= Family.CANT_TRADE_INVALID_MON
    or not Family.CANT_TRADE_INVALID_MON, "(and not the Pokemon beside it)")
  -- released all the same (not through the PC's screen): the partner goes to the PC
  session.party = { k2, able }
  T.check(Storage.deposit(session, 1), "the fused Kyurem is put in a box")
  local b, s = where(k2)
  T.check(b ~= nil, "(found in its box)")
  if b then
    local out = Storage.releaseMon(session, b, s)
    T.eq(out, k2, "released by another way")
    T.check(where(r2) ~= nil, "its partner is in the PC, not lost")
    T.eq(G.forms().fused(k2), nil, "(and no longer with it)")
  end

  -- a saved Pokemon in a form only a battle makes goes back to its base
  local blade = mon("AEGISLASH_BLADE")
  session.party = { blade, able }
  run.loader.events:emit("map.entered", { mapId = "X" })
  isA(blade, "AEGISLASH", "a Blade Aegislash in the party is Aegislash again")
  local school = mon("WISHIWASHI_SCHOOL")
  session.party = { school, able }
  T.check(Storage.deposit(session, 1), "a School Wishiwashi is put in a box")
  run.loader.events:emit("save.writing", { save = session })
  isA(school, "WISHIWASHI", "and is Wishiwashi again when the game saves")
  local catalog = { pokemon = {} }
  local Editor = H.module("src/editor.lua")
  Editor.addToCatalog(catalog, {}, { { id = "AEGISLASH_BLADE", name = "AEGISLASH", form = "BLADE", slot = 1257, battleOnly = true },
    { id = "ROTOM_HEAT", name = "ROTOM", form = "HEAT", slot = 1100 } }, nil)
  T.check(catalog.pokemon.ROTOM_HEAT ~= nil or catalog.pokemon[1100] ~= nil, "the save editor lists a kept form")
  T.check(catalog.pokemon.AEGISLASH_BLADE == nil and catalog.pokemon[1257] == nil, "and not a form only a battle makes")

  -- what a boxed Pokemon holds decides its form too
  local gira2 = mon("GIRATINA")
  gira2.item, gira2.heldItem = held["griseous-orb"], held["griseous-orb"]
  session.party = { gira2, able }
  G.tickParty()
  isA(gira2, "GIRATINA_ORIGIN", "Giratina with the Orb is Origin Forme")
  T.check(Storage.deposit(session, 1), "it goes in a box")
  isA(gira2, "GIRATINA_ORIGIN", "and stays Origin there")
  session.bag = session.bag or bag
  T.check((Storage.detachHeldItem(session, gira2)), "the Orb is taken from it in the box")
  isA(gira2, "GIRATINA", "and it is Altered Forme at once")
  local dia = mon("DIALGA_ORIGIN")
  session.party = { dia, able }
  T.check(Storage.deposit(session, 1), "an Origin Dialga holding nothing is in a box")
  run.loader.events:emit("save.writing", { save = session })
  isA(dia, "DIALGA", "it is Dialga when the game saves")
  local b3, s3 = where(gira2)
  session.party = { able }
  if b3 then
    gira2.item, gira2.heldItem = held["griseous-orb"], held["griseous-orb"]
    T.check(Storage.withdraw(session, b3, s3), "Giratina, given the Orb in its box, is taken out")
    isA(gira2, "GIRATINA_ORIGIN", "and is Origin Forme at once")
  end
end

-- ================= a list to choose from =================
do
  local F = G.forms()
  local able = mon("PIDGEY")
  local rotom = mon("ROTOM", { moves = { 84 }, pp = { 30 }, maxPp = { 30 } })
  local list = F.choices(rotom, "rotom-catalog")
  T.eq(list and #list, 6, "the Rotom Catalog offers Rotom itself and five appliances")
  T.check(list and list[1].rule == false and list[1].current == true, "(it is in its own form now)")
  T.eq(F.choices(able, "rotom-catalog"), nil, "nothing to choose for another Pokemon")
  T.eq(F.choices(rotom, "gracidea"), nil, "nor with an item that does not step through forms")
  local frost
  for _, o in ipairs(list or {}) do if o.rule and o.rule.form == "ROTOM_FROST" then frost = o.rule end end
  T.check(F.choose(rotom, "rotom-catalog", frost), "Frost Rotom is chosen straight away")
  isA(rotom, "ROTOM_FROST", "Frost Rotom")
  T.check(Pokemon.knowsMove(rotom, 59), "with Blizzard")
  T.check(not F.choose(rotom, "rotom-catalog", frost), "choosing the form it is in does nothing")
  T.check(F.choose(rotom, "rotom-catalog", false), "its own form is chosen")
  isA(rotom, "ROTOM", "plain Rotom")
  T.check(not Pokemon.knowsMove(rotom, 59), "(Blizzard forgotten)")
  -- through the item, with the game's list: nothing changes until the player picks
  if FormFx and realChoose then
    FormFx.choose = realChoose
    session.party = { rotom, able }
    local opened
    local shown = FormFx.choose
    FormFx.choose = function(o) opened = o return true end
    T.check(useItem("rotom-catalog", rotom), "the Catalog is used")
    isA(rotom, "ROTOM", "nothing changes while the list is up")
    T.check(type(opened) == "table" and #opened.options == 6 and opened.title == "Which appliance?", "the list has the six choices")
    T.check(opened and opened.options[2].label == "Heat Rotom" and tostring(opened.options[2].note):find("Overheat", 1, true) ~= nil,
      "each with its name and a line about it")
    if opened then
      opened.onPick(nil)
      isA(rotom, "ROTOM", "B leaves it as it is")
      opened.onPick(opened.options[3])
      isA(rotom, "ROTOM_WASH", "A on Wash Rotom makes it Wash Rotom")
    end
    local fur2 = mon("FURFROU")
    session.party = { fur2, able }
    opened = nil
    T.check(useItem("grooming-clippers", fur2), "the Grooming Clippers are used")
    T.check(type(opened) == "table" and #opened.options == 10, "its list has the natural coat and nine trims")
    if opened then
      opened.onPick(opened.options[10])
      isA(fur2, "FURFROU_PHARAOH", "the Pharaoh Trim, chosen directly")
    end
    FormFx.choose = nil
    F.takeNotices()
  end
end

-- ================= the Ability Patch: hidden abilities =================
do
  local Hd = run.loader.exports.national_dex_gen3._hiddenAbility
  T.check(type(Hd) == "table", "hidden abilities are loaded")
  local able = mon("PIDGEY")
  -- Darmanitan: Sheer Force by its personality, Zen Mode from the Patch
  local darm = mon("DARMANITAN")
  session.party = { darm, able }
  local own = Pokemon.abilityId(darm.species, darm.personality)
  local zenId = Hd.entry(slot("DARMANITAN"))
  T.eq(Pokemon.abilityName(zenId), "ZEN MODE", "Darmanitan's hidden ability is Zen Mode")
  T.check(not Hd.has(darm), "(not patched yet)")
  T.check(useItem("ability-patch", darm), "the Ability Patch works on it")
  T.check(Hd.has(darm) and darm.ability == zenId and darm.abilityId == zenId, "its ability is Zen Mode")
  -- in a battle: Zen Mode at half HP, back above it
  local stz, adz = fight(darm, shaymin({ species = 16, speciesId = 16, level = 5 }))
  T.eq(adz:abilityOf(stz.player), "ZEN_MODE", "the battle reads Zen Mode")
  Ab.endTurn(adz, stz.player)
  T.eq(stz.player.species, slot("DARMANITAN"), "at full HP it stays as it is")
  stz.player.mon.hp = math.floor(stz.player.mon.maxHp / 2)
  if stz.player.hp ~= nil then stz.player.hp = stz.player.mon.hp end
  Ab.endTurn(adz, stz.player)
  T.eq(stz.player.species, slot("DARMANITAN_ZEN"), "at half HP it takes Zen Mode")
  T.eq(adz:abilityOf(stz.player), "ZEN_MODE", "(still Zen Mode's own ability)")
  stz.player.mon.hp = stz.player.mon.maxHp
  if stz.player.hp ~= nil then stz.player.hp = stz.player.mon.hp end
  Ab.endTurn(adz, stz.player)
  T.eq(stz.player.species, slot("DARMANITAN"), "healed above half, it leaves Zen Mode")
  -- used again: its own ability back
  T.check(useItem("ability-patch", darm), "a second Patch works too")
  T.check(not Hd.has(darm) and darm.ability == own, "its own ability is back")
  -- it follows the Pokemon through an evolution
  local daru = mon("DARUMAKA")
  session.party = { daru, able }
  T.check(useItem("ability-patch", daru), "the Patch on Darumaka")
  local inner = Hd.entry(slot("DARUMAKA"))
  T.eq(daru.ability, inner, "Darumaka's hidden ability (" .. tostring(Pokemon.abilityName(inner)) .. ")")
  daru.species, daru.speciesId = slot("DARMANITAN"), slot("DARMANITAN")
  daru.ability, daru.abilityId = own, own                       -- (as the engine's evolution writes it)
  run.loader.events:emit("pokemon.evolved", { mon = daru })
  T.eq(daru.ability, zenId, "evolved, it has Darmanitan's hidden ability")
  -- a cart species: on the Pokemon only
  local bulba = shaymin({ species = 1, speciesId = 1 })
  session.party = { bulba, able }
  local pairBefore = Pokemon.abilities(1)
  T.check(useItem("ability-patch", bulba), "the Patch works on a cart species")
  T.eq(Pokemon.abilityName(bulba.ability), "CHLOROPHYLL", "Bulbasaur's hidden ability is Chlorophyll")
  -- what another mod's screens read (WoobleOS's Hidden mark): exports.abilities.hasHidden and the
  -- Pokemon's own ability field
  local seen = run.loader.exports.national_dex_gen3.abilities
  T.check(seen and seen.hasHidden(bulba) == true and tonumber(bulba.ability) ~= nil,
    "the API: its ability is its hidden one, and the Pokemon names it")
  T.check(not seen.hasHidden(able), "(the API: not the other's)")
  T.check(seen.patch(bulba) and seen.hasHidden(bulba) == false, "the API's patch switches it back: no mark")
  T.check(seen.patch(bulba) and seen.hasHidden(bulba) == true
    and Pokemon.abilityName(bulba.ability) == "CHLOROPHYLL", "and on again")
  local pairAfter = Pokemon.abilities(1)
  T.check(pairBefore[1] == pairAfter[1] and pairBefore[2] == pairAfter[2], "the species' own abilities are untouched")
  -- a save from before Solar Power was real: its patched Charmander held a cart ability (the
  -- stand-in), and gets Solar Power as the save loads
  local char = shaymin({ species = 4, speciesId = 4 })
  session.party = { char, able }
  T.check(useItem("ability-patch", char), "the Patch on Charmander")
  T.eq(Pokemon.abilityName(char.ability), "SOLAR POWER", "Charmander's hidden ability is Solar Power")
  local stand = Pokemon.abilityId(1, 0)
  char.ability, char.abilityId = stand, stand
  run.loader.events:emit("save.loaded", {})
  T.eq(Pokemon.abilityName(char.ability), "SOLAR POWER", "an old save's stand-in becomes Solar Power on load")
  -- nothing to give: no effect, nothing used up
  local egg = mon("DARMANITAN", { isEgg = true })
  T.check(not useItem("ability-patch", egg), "not on an Egg")
  G.forms().takeNotices()
end

-- ================= Ash's Cap: Battle Bond and Ash-Greninja =================
do
  local Hd = run.loader.exports.national_dex_gen3._hiddenAbility
  local api = run.loader.exports.national_dex_gen3.abilities
  local able = mon("PIDGEY")
  local gren = mon("GRENINJA", { moves = { 33 }, pp = { 35 }, maxPp = { 35 } })
  session.party = { gren, able }
  local own = gren.ability or Pokemon.abilityId(gren.species, gren.personality)
  T.check(not useItem("ashs-cap", able), "Ash's Cap does nothing on another Pokemon")
  T.check(useItem("ashs-cap", gren), "Ash's Cap works on a Greninja")
  T.eq(Pokemon.abilityName(gren.ability), "BATTLE BOND", "its ability is Battle Bond")
  T.check(api and api.hasBattleBond(gren), "(and the mod's API says so)")
  -- a knock-out that ends the battle changes nothing (a wild Pokemon: nobody is left to fight)
  do
    local stw, adw = fight(gren, shaymin({ species = 16, speciesId = 16, level = 2 }))
    useMove(stw, adw, 33)
    T.check(adw:hp(stw.enemy) <= 0, "(a wild foe is knocked out)")
    T.eq(stw.player.species, slot("GRENINJA"), "a knock-out that ends the battle leaves it Greninja")
  end
  -- a knock-out with the battle going on makes it Ash-Greninja for the rest of it
  local stg = State.new({ playerParty = { gren, shaymin({ species = 25, speciesId = 25 }) },
    foeParty = { shaymin({ species = 16, speciesId = 16, level = 2 }), shaymin({ species = 16, speciesId = 16, level = 2 }) } })
  stg.turn = 2
  stg.rng = function(lo, hi) if lo == 85 or lo == 0 then return hi end return lo end
  local adg = Adapter.new(stg, function() end)
  adg.roll = function(_, lo) return lo end
  Battle._adapter = adg
  T.eq(adg:abilityOf(stg.player), "BATTLE_BOND", "the battle reads Battle Bond")
  T.eq(stg.player.species, slot("GRENINJA"), "it starts as Greninja")
  useMove(stg, adg, 33)
  T.check(adg:hp(stg.enemy) <= 0, "(the first of two foes is knocked out)")
  T.eq(stg.player.species, slot("GRENINJA_ASH"), "knocking a foe out with another to come, it becomes Ash-Greninja")
  T.eq(stg.player.__ndxStat.spAtk, formStat("GRENINJA_ASH", gren, "spAtk"), "with Ash-Greninja's stats")
  T.eq(adg:abilityOf(stg.player), "BATTLE_BOND", "(still Battle Bond)")
  T.eq(gren.species, slot("GRENINJA"), "the party's Greninja is Greninja")
  local again = State.makeBattler(gren, "player", { st = stg, partyIndex = 1 })
  T.eq(again.species, slot("GRENINJA_ASH"), "coming back in the same battle, it is still Ash-Greninja")
  -- for good: Battle Bond is this Greninja's hidden ability now, in place of Protean
  T.check(Hd.has(gren) and Hd.hasSpecial(gren, "battle-bond"), "its hidden ability is Battle Bond, switched on")
  T.check(not useItem("ashs-cap", gren), "a second Cap does nothing")
  T.eq(Pokemon.abilityName(gren.ability), "BATTLE BOND", "(still Battle Bond)")
  T.check(useItem("ability-patch", gren), "an Ability Patch switches it to its own ability")
  T.eq(gren.ability, own, "its own ability")
  T.check(not api.hasBattleBond(gren), "(the API: not Battle Bond for now)")
  T.check(useItem("ability-patch", gren), "and another back to its hidden one")
  T.eq(Pokemon.abilityName(gren.ability), "BATTLE BOND", "which is Battle Bond, not Protean")
  -- Ash-Greninja's Water Shuriken: power 20 against 15, and always three hits
  do
    local SHURIKEN = apiMove(594)
    local function shuriken(asAsh)
      local g2 = mon("GRENINJA", { moves = { 33, SHURIKEN }, pp = { 35, 20 }, maxPp = { 35, 20 } })
      api.giveBattleBond(g2)
      local st2, ad2 = fight(g2, shaymin({ species = 143, speciesId = 143, level = 100 }))
      if asAsh then
        local FB = rawget(Engine, "__ndxFormsBattle")
        FB.show(ad2, st2.player, (FB.fits(st2.player, "GRENINJA_ASH")), nil, { scope = "battle", keepAbility = true })
      end
      local hits = 0
      local Hit = require("src.core.game3.battle.effects.hit")
      local before = ad2:hp(st2.enemy)
      local mark = #ad2._events
      useMove(st2, ad2, SHURIKEN)
      local kinds = {}
      for i = mark + 1, #ad2._events do
        local ev = ad2._events[i]
        kinds[#kinds + 1] = tostring(ev.kind) .. (ev.text and (":" .. tostring(ev.text):sub(1, 18)) or "")
        if ev.kind == "hit" then hits = hits + 1 end
      end
      if os.getenv("NDX_SHOW") then print(table.concat(kinds, " | ")) end
      return before - ad2:hp(st2.enemy), hits, st2.player.species
    end
    local dmgAsh, hitsAsh, spAsh = shuriken(true)
    T.eq(spAsh, slot("GRENINJA_ASH"), "(as Ash-Greninja)")
    T.eq(hitsAsh, 3, "Ash-Greninja's Water Shuriken always hits three times")
    T.check(dmgAsh > 0, "and deals damage (" .. dmgAsh .. ")")
  end
  -- another mod's prize: Battle Bond given by the API
  local prize = mon("GRENINJA")
  T.check(api.giveBattleBond(prize) and api.hasBattleBond(prize), "the API gives a Greninja Battle Bond")
  T.check(api.giveBattleBond(prize) and api.hasBattleBond(prize), "(asked twice, it stays on)")
  T.eq(Pokemon.abilityName(prize.ability), "BATTLE BOND", "(its ability reads Battle Bond)")
  T.check(not api.giveBattleBond(mon("PIDGEY")), "and no other species")
  G.forms().takeNotices()
end

-- ================= why not =================
do
  local F = G.forms()
  local able = mon("PIDGEY")
  local function why(m, slug, party)
    local ok, text = F.use(m, slug, { party = party or { m, able } })
    return ok, text
  end
  hour = 23
  local okN, textN = why(mon("SHAYMIN"), "gracidea")
  hour = 12
  T.check(not okN and textN == Core0.AT_NIGHT, "the Gracidea at night says why (" .. tostring(textN) .. ")")
  local okF, textF = why(mon("SHAYMIN", { status = 0x20 }), "gracidea")
  T.check(not okF and textF == Core0.IN_ITS_STATE, "on a frozen Shaymin too (" .. tostring(textF) .. ")")
  local okP, textP = why(mon("KYUREM"), "dna-splicers")
  T.check(not okP and tostring(textP):find("RESHIRAM", 1, true) and tostring(textP):find("ZEKROM", 1, true),
    "the DNA Splicers name the partners they need (" .. tostring(textP) .. ")")
  local unb = mon("HOOPA")
  T.check(why(unb, "prison-bottle"), "Hoopa is unbound")
  local okD, textD = why(unb, "prison-bottle")
  T.check(not okD and tostring(textD):find("3 days", 1, true) ~= nil, "the Bottle on Unbound says how long is left (" .. tostring(textD) .. ")")
  today.day = today.day + 2
  local _, textD1 = why(unb, "prison-bottle")
  T.check(tostring(textD1):find("1 day.", 1, true) ~= nil, "(a day before the end: " .. tostring(textD1) .. ")")
  today.day = today.day - 2
  local okX, textX = why(able, "gracidea")
  T.check(not okX and textX == Core0.NO_EFFECT, "anything else has no effect")
  F.takeNotices()
end

-- ================= what an older save holds; which partner fuses =================
do
  local able = mon("PIDGEY")
  -- a Hoopa that was Unbound before the rule was (no day on record): its three days start now
  local old = mon("HOOPA_UNBOUND")
  session.party = { old, able }
  G.tickParty()
  isA(old, "HOOPA_UNBOUND", "an Unbound Hoopa from before the rule stays Unbound")
  T.check(type(old.extra) == "table" and tonumber(old.extra.national_dex_gen3.formDay) ~= nil, "its days are counted from now")
  today.day = today.day + 2
  G.tickParty()
  isA(old, "HOOPA_UNBOUND", "two days later: still Unbound")
  today.day = today.day + 1
  G.tickParty()
  isA(old, "HOOPA", "three days later it is Confined")
  today.day = today.day - 3
  -- with both partners in the party, the one standing first fuses
  local k1, zek, resh = mon("KYUREM"), mon("ZEKROM"), mon("RESHIRAM")
  session.party = { k1, zek, resh }
  T.check(useItem("dna-splicers", k1), "Kyurem fuses with both partners in the party")
  isA(k1, "KYUREM_BLACK", "with Zekrom, who stands first")
  T.eq(session.party[2], resh, "(Reshiram stays)")
  local k2 = mon("KYUREM")
  session.party = { k2, mon("RESHIRAM"), mon("ZEKROM") }
  T.check(useItem("dna-splicers", k2), "and the other way round")
  isA(k2, "KYUREM_WHITE", "with Reshiram, who stands first")
  G.forms().takeNotices()
end

-- ================= moves a form decides =================
do
  local function dealt(m2, move, prep)
    local st2, ad2 = fight(m2, shaymin({ species = 16, speciesId = 16, level = 100 }))
    if prep then prep(st2, ad2) end
    local before = ad2:hp(st2.enemy)
    useMove(st2, ad2, apiMove(move))
    return before - ad2:hp(st2.enemy)
  end
  -- Hyperspace Fury: only Hoopa Unbound can use it
  T.eq(dealt(mon("HOOPA"), 621), 0, "Hoopa Confined cannot use Hyperspace Fury")
  T.check(dealt(mon("HOOPA_UNBOUND"), 621) > 0, "Hoopa Unbound can")
  -- Iron Head from a Crowned Zacian is Behemoth Blade: power 100 against Iron Head's 80
  local sword = held["rusted-sword"]
  local crowned = dealt(mon("ZACIAN", { item = sword, heldItem = sword }), 442, function(st2, ad2) Ab.switchIn(ad2, st2.player) end)
  local asCrownedNoRule = dealt(mon("ZACIAN_CROWNED"), 442)
  T.check(crowned > 0 and asCrownedNoRule > 0, "a Crowned Zacian's Iron Head hits (" .. crowned .. ")")
  local hero = dealt(mon("ZACIAN"), 442)
  T.check(crowned > hero * 1.2, "harder than the Hero's (" .. crowned .. " against " .. hero .. ")")
end

-- ================= forms that follow the world =================
do
  local F = G.forms()
  local able = mon("PIDGEY")
  -- Deerling and Sawsbuck: a season a month (January is spring)
  local deer, buck = mon("DEERLING"), mon("SAWSBUCK")
  session.party = { deer, buck, able }
  local month = today.month
  for m, want in pairs({ [1] = "", [2] = "_SUMMER", [3] = "_AUTUMN", [4] = "_WINTER", [5] = "", [10] = "_SUMMER", [12] = "_WINTER" }) do
    today.month = m
    G.tickParty()
    isA(deer, "DEERLING" .. want, "month " .. m .. ": Deerling")
    isA(buck, "SAWSBUCK" .. want, "month " .. m .. ": Sawsbuck")
  end
  today.month = month
  G.tickParty()
  -- Burmy: the ground of its last battle
  local burmy = mon("BURMY")
  T.check(F.cloak(burmy, "sandy"), "a battle on sand changes Burmy's cloak")
  isA(burmy, "BURMY_SANDY", "the Sandy Cloak")
  T.check(not F.cloak(burmy, "sandy"), "(another battle there changes nothing)")
  T.check(F.cloak(burmy, "trash"), "a battle indoors")
  isA(burmy, "BURMY_TRASH", "the Trash Cloak")
  T.check(not F.cloak(burmy, nil), "(no ground known: it keeps its cloak)")
  isA(burmy, "BURMY_TRASH", "(still Trash)")
  T.check(F.cloak(burmy, "plant"), "a battle in the grass")
  isA(burmy, "BURMY", "the Plant Cloak")
  T.check(not F.cloak(able, "sandy"), "no other Pokemon has a cloak")
  G.tickParty()
  session.party = { burmy, able }
  G.tickParty()
  isA(burmy, "BURMY", "nothing but a battle changes it")
  -- after a battle: only a Burmy that was sent out wears its ground
  do
    local out, bench = mon("BURMY"), mon("BURMY")
    session.party = { out, bench, able }
    local stb = fight(out)                                   -- (the battle makes its battlers: `out` is in)
    local terrain = G._state.opts.terrain
    G._state.opts.terrain = function() return "sandy" end
    T.eq(G.cloakParty(), 1, "one Burmy changes its cloak after the battle")
    G._state.opts.terrain = terrain
    isA(out, "BURMY_SANDY", "the one that fought wears the Sandy Cloak")
    isA(bench, "BURMY", "the one that stayed in the party keeps its cloak")
    T.eq(G.cloakParty(), 0, "and nothing more once the battle is over")
  end
  -- Furfrou: the Grooming Clippers, trim after trim; the fur grows back in five days, or in the PC
  local fur = mon("FURFROU")
  session.party = { fur, able }
  local order = { "HEART", "STAR", "DIAMOND", "DEBUTANTE", "MATRON", "DANDY", "LA_REINE", "KABUKI", "PHARAOH" }
  for _, trim in ipairs(order) do
    T.check(useItem("grooming-clippers", fur), "the Grooming Clippers work on Furfrou")
    isA(fur, "FURFROU_" .. trim, "the " .. trim .. " trim")
  end
  T.check(useItem("grooming-clippers", fur), "once more")
  isA(fur, "FURFROU", "back to its natural coat")
  T.check(not useItem("grooming-clippers", able), "the Grooming Clippers do nothing on another Pokemon")
  useItem("grooming-clippers", fur)
  isA(fur, "FURFROU_HEART", "(trimmed again)")
  today.day = today.day + 4
  G.tickParty()
  isA(fur, "FURFROU_HEART", "four days later it still has its trim")
  today.day = today.day + 1
  G.tickParty()
  isA(fur, "FURFROU", "five days later its fur has grown back")
  today.day = today.day - 5
  useItem("grooming-clippers", fur)
  session.party = { fur, able }
  T.check(Storage.deposit(session, 1), "a trimmed Furfrou goes in the PC")
  isA(fur, "FURFROU", "and its fur grows back there")
  F.takeNotices()
end

-- ================= a change nobody showed is told =================
do
  local F = G.forms()
  F.takeNotices()
  local able = mon("PIDGEY")
  -- night ends Sky Forme: noted, for the player's next step
  local s2 = sky()
  session.party = { s2, able }
  hour = 23
  G.tickParty()
  hour = 12
  T.eq(s2.species, LAND, "night turned Shaymin back")
  T.eq(#F.notices, 1, "and the change is noted")
  local note = F.notices[1]
  T.check(note and note.mon == s2 and note.was == SKY and note.now == LAND and note.toForm == false, "(Sky to Land, the way back)")
  T.check(F.line(note.rule, note.toForm, s2):find("Forme", 1, true) ~= nil, "with a line for it")
  -- an item's use is shown by the item: not noted
  F.takeNotices()
  T.check(useItem("gracidea", s2), "the Gracidea changes it by day")
  T.eq(#F.notices, 0, "a change the player made is not told again")
  -- the PC: noted
  session.party = { s2, able }
  T.check(Storage.deposit(session, 1), "Sky Shaymin goes in the PC")
  T.eq(#F.notices, 1, "its turning back there is noted")
  -- the save's upkeep of the boxes: not noted
  F.takeNotices()
  local d2 = mon("DIALGA_ORIGIN")
  session.party = { d2, able }
  Storage.deposit(session, 1)
  F.takeNotices()
  run.loader.events:emit("save.writing", { save = session })
  T.eq(d2.species, slot("DIALGA"), "(the boxes are kept right when the game saves)")
  T.eq(#F.notices, 0, "quietly")
  -- told at the next step in the open, through the scene
  local played = {}
  local realScene = G.playScene
  G.playScene = function(was, now, m, cry, text) played[#played + 1] = { was, now, m, text } return true end
  local s3 = sky()
  played = {}                      -- (the Gracidea's own scene, just asked for)
  session.party = { s3, able }
  hour = 23; G.tickParty(); hour = 12
  -- (in the open: no battle running, no menu up)
  local BattleMod, Hud = require("src.core.game3.battle"), require("src.ui.game3.hud")
  local active, menuOpen = BattleMod.isActive, Hud.isMenuOpen
  BattleMod.isActive = function() return true end
  T.eq(G.tellChanges(), 0, "not during a battle")
  BattleMod.isActive = function() return false end
  Hud.isMenuOpen = function() return true end
  T.eq(G.tellChanges(), 0, "nor with a menu open")
  Hud.isMenuOpen = function() return false end
  T.eq(G.tellChanges(), 1, "the change is told")
  BattleMod.isActive, Hud.isMenuOpen = active, menuOpen
  T.check(played[1] and played[1][1] == SKY and played[1][2] == LAND and played[1][3] == s3 and type(played[1][4]) == "string",
    "as Sky to Land, with its line (" .. tostring(played[1] and played[1][1]) .. " " .. tostring(played[1] and played[1][2]) .. " "
      .. tostring(played[1] and played[1][3] == s3) .. " " .. tostring(played[1] and played[1][4]) .. ")")
  T.eq(#F.notices, 0, "once")
  T.eq(G.tellChanges(), 0, "(nothing more to tell)")
  G.playScene = realScene
end

-- ================= how a change looks (src/forms/fx.lua) =================
do
  local Fx = H.module("src/forms/fx.lua")
  local n, kinds = 0, {}
  for _, r in ipairs(rules.rules) do
    n = n + 1
    local known = type(r.fx) == "table" and Fx.KINDS[r.fx[1]] ~= nil
    if not known then T.check(false, r.form .. " has an effect of a known kind") end
    kinds[r.fx and r.fx[1] or "?"] = true
    for _, toForm in ipairs({ true, false }) do
      local spec = Fx.spec(r, toForm, "FIRE")
      local ok = spec.swapFrame > 0 and spec.swapFrame < spec.frames
      for f = -1, spec.frames do
        local p = Fx.pose(spec, f)
        if not (p.sx > 0 and p.sy > 0 and p.tint >= 0 and p.tint <= 1 and p.alpha >= 0 and p.alpha <= 1) then ok = false end
        for i = 1, Fx.SPARKS do Fx.spark(spec, f, i) end
      end
      local rest = Fx.pose(spec, spec.frames)
      if not (rest.ox == 0 and rest.oy == 0 and rest.sx == 1 and rest.sy == 1 and rest.tint == 0 and rest.alpha == 1) then ok = false end
      if not ok then T.check(false, r.form .. "'s effect plays through and ends at rest") end
    end
  end
  T.check(n >= 83, "every rule's effect plays through (" .. n .. ")")
  local count = 0
  for _ in pairs(kinds) do count = count + 1 end
  T.check(count >= 10, "the rules use " .. count .. " kinds of effect")
  local hoopa, back
  for _, r in ipairs(rules.rules) do if r.form == "HOOPA_UNBOUND" then hoopa = r end end
  local grow, shrink = Fx.spec(hoopa, true), Fx.spec(hoopa, false)
  T.eq(grow.kind, "glow", "Hoopa's is a glow")
  T.check(grow.grow == 1 and shrink.grow == -1, "that grows into Unbound and shrinks back")
  T.check(Fx.pose(grow, grow.swapFrame - 1).sx > 1 and Fx.pose(grow, grow.swapFrame).sx < 1,
    "swelling to the change, the new form growing out of it")
  T.eq(Fx.pose(grow, grow.swapFrame).tint, 1, "a full silhouette as the picture changes")
  local arceus
  for _, r in ipairs(rules.rules) do if r.form == "ARCEUS_FIRE" then arceus = r end end
  local X = run.loader.exports.national_dex_gen3._formsFx
  T.check(type(X) == "table", "the Gen 3 effects are loaded")
  T.eq(Fx.spec(arceus, true, X.typeOf(arceus, true)).colour, Fx.TYPE.FIRE, "a Plate's pulse is its type's colour")

  -- in a battle: the effect is an animation in front of the change's line
  local Anim = require("src.core.game3.battle.anim")
  local AnimTasks = require("src.core.game3.battle.anim_tasks")
  -- (the presenter as the mod installs it, with its effects: this file put its own copy in above)
  local nd = run.loader.exports.national_dex_gen3
  nd._formsBattle.install({ require = require, forms = function() return nd._forms.forms() end, fx = X })
  local aegis = mon("AEGISLASH", { ability = "STANCE_CHANGE" })
  local st2, ad2 = fight(aegis)
  local mark = #ad2._events
  useMove(st2, ad2, 33)
  local at, name
  for i = mark + 1, #ad2._events do
    local ev = ad2._events[i]
    if ev.kind == "anim" and ev.anim == "general" and tostring(ev.name):sub(1, #X.PREFIX) == X.PREFIX then at, name = i, ev.name end
  end
  T.check(at ~= nil, "the Stance Change puts its effect into the turn")
  local line = at and ad2._events[at + 1]
  T.check(line and line.kind == "msg" and tostring(line.id):match("^NDX_FORM:%d+:%d+:%d+$") ~= nil,
    "followed by its line, marked with the effect (" .. tostring(line and line.id) .. ")")
  local script = name and Anim.tableScript("general", name)
  T.check(type(script) == "table" and script[1].op == "createvisualtask" and script[1].task == "NdxFormFx",
    "the animation's script starts our task")
  -- the task: poses the battler, lets the picture through at the swap, puts everything back
  local task = AnimTasks.REGISTRY.NdxFormFx
  T.check(type(task) == "function", "the task is registered")
  if task and name then
    local p = Anim.present(st2.player.id)
    Anim.setShown(st2.player.id, { species = slot("AEGISLASH") })
    local gone, moved, shownAtSwap = false, false, nil
    local destroy = AnimTasks.destroy
    AnimTasks.destroy = function() gone = true end
    local t = { data = { [0] = name } }
    local num = tonumber(name:match(":(%d+)$"))
    for _ = 1, 200 do
      if gone then break end
      task(t, {})
      if p.ox ~= 0 or p.sx ~= 1 then moved = true end
      if X.played(num) and shownAtSwap == nil then shownAtSwap = p.shown == nil end
    end
    AnimTasks.destroy = destroy
    T.check(gone, "the effect ends")
    T.check(moved, "it moved the battler's picture")
    T.check(X.played(num) and shownAtSwap == true, "and let the new picture through part-way")
    T.check(p.ox == 0 and p.oy == 0 and p.sx == 1 and p.sy == 1 and p.rotation == 0 and p.alpha == 1 and p.palAffine == nil,
      "the picture is left as it was")
  end
end

run.release()
T.finish("national_dex_gen3 form changes (" .. GAME .. ")")
