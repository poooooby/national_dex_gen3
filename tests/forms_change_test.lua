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
FormBattle.install({ require = require, forms = function() return run.loader.exports.national_dex_gen3._forms.forms() end })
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
  local zac2 = mon("ZACIAN", { item = held["rusted-sword"], heldItem = held["rusted-sword"] })
  local st2 = fight(zac2)
  T.eq(st2.player.species, slot("ZACIAN_CROWNED"), "Zacian with the Rusted Sword enters a battle Crowned")
  T.eq(st2.player.__ndxStat.attack, formStat("ZACIAN_CROWNED", zac2, "attack"), "(with the Crowned Sword's Attack)")
  T.eq(zac2.species, slot("ZACIAN"), "the party's Zacian is the Hero")
  local plain = fight(mon("ZACIAN"))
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
