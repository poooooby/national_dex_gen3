-- Standalone: luajit mods/national_dex_gen3/tests/gimmicks_translation_test.lua [game] (from the
-- gen1recomp root; FireRed by default, needs that cart imported).
--
-- Mega Evolution under a translation mod (tests/fixtures/translation_mod, the calls thibautbus'
-- translation mods make): the game's species are renamed (CHARIZARD shown as DRACAUFEU), and
-- the battle still knows a Charizard holding Charizardite X (a player's report: Megas broke).

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
data.gen3Items = require("src.core.game3.items_data")

local run = T.sdk.loadMods({ "mods/national_dex_gen3", H.modRoot() .. "/tests/fixtures/translation_mod" },
  { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })

local session = { version = GAME, party = {} }
local Runtime = require("src.core.game3.runtime")
Runtime.getSession = function() return session end
run.loader.events:emit("game.ready", {})

local ItemsData = require("src.core.game3.items_data")
local Pokemon = require("src.core.game3.pokemon")
local State = require("src.core.game3.battle.state")
local Adapter = require("src.core.game3.battle.adapter")
local Engine = require("src.core.game3.battle.engine")
local Battle = require("src.core.game3.battle")
ItemsData.applyProfile(GAME)

local G = run.loader.exports.national_dex_gen3._gimmicks
T.check(G ~= nil, "the battle gimmicks loaded")
local hub = rawget(Engine, "__ndxGimmicks")

local function mon(id, extra)
  local slot = Pokemon.speciesFromName(id)
  local m = { species = slot, speciesId = slot, level = 50, personality = 8, otId = 1, nickname = "",
    ivs = { hp = 31, atk = 31, def = 31, spe = 31, spa = 31, spd = 31 },
    evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 }, moves = { 33 }, pp = { 35 }, maxPp = { 35 } }
  for k, v in pairs(extra or {}) do m[k] = v end
  Pokemon.applyStats(m)
  m.hp = m.hp or m.maxHp
  return m
end
local function battle(party, foe)
  Battle._st = nil
  local st = State.new({ wild = true, playerParty = party, foeMon = foe })
  st.turn = 1
  local ad = Adapter.new(st, function() end)
  Battle._adapter, Battle._st = ad, st
  if hub and hub.reset then hub.reset() end
  return st, ad
end

-- the rename took: the game shows Charizard as DRACAUFEU, and the name-made key follows it
local CHARIZARD = Pokemon.speciesFromName("CHARIZARD")
T.check(CHARIZARD ~= nil, "CHARIZARD is still found by its id")
T.eq(Pokemon.name(CHARIZARD), "DRACAUFEU", "the translation renamed Charizard")
T.eq(Pokemon.keyName(CHARIZARD), "DRACAUFEU", "(the engine's name-made key follows the name)")

G.testKeys({ MEGA_RING = true })
for _, c in ipairs({
  { "CHARIZARD", "CHARIZARDITE_X", "CHARIZARD_MEGA_X" },
  { "CHARIZARD", "CHARIZARDITE_Y", "CHARIZARD_MEGA_Y" },
  { "VENUSAUR", "VENUSAURITE", "VENUSAUR_MEGA" },
  { "BLASTOISE", "BLASTOISINITE", "BLASTOISE_MEGA" },
  { "GENGAR", "GENGARITE", "GENGAR_MEGA" },
  { "GYARADOS", "GYARADOSITE", "GYARADOS_MEGA" },
}) do
  local st = battle({ mon(c[1], { item = ItemsData.toNumericId(c[2]) }) }, mon("PIDGEY"))
  local _, slot = G.can(st, st.player, "mega")
  T.eq(slot, Pokemon.speciesFromName(c[3]), c[1] .. " holding " .. c[2] .. " can Mega Evolve, renamed")
  T.eq(G.offer(st, st.player), "mega", "(the button offers it)")
end
-- a species the translation doesn't touch, ours, still does
local st = battle({ mon("LUCARIO", { item = ItemsData.toNumericId("LUCARIONITE") }) }, mon("PIDGEY"))
local _, lslot = G.can(st, st.player, "mega")
T.eq(lslot, Pokemon.speciesFromName("LUCARIO_MEGA"), "Lucario with Lucarionite too")
-- and the wrong stone still does nothing
st = battle({ mon("CHARIZARD", { item = ItemsData.toNumericId("VENUSAURITE") }) }, mon("PIDGEY"))
T.eq(G.can(st, st.player, "mega"), nil, "Charizard holding Venusaurite: no Mega")

-- Primal Reversion and a species' own Z-Crystal, renamed in Japanese
local Ab = require("src.core.game3.battle.abilities")
for _, c in ipairs({ { "KYOGRE", "BLUE_ORB", "KYOGRE_PRIMAL" }, { "GROUDON", "RED_ORB", "GROUDON_PRIMAL" } }) do
  local item = ItemsData.toNumericId(c[2])
  local m = mon(c[1], { item = item })
  T.check(Pokemon.keyName(m.species) ~= c[1], "(" .. c[1] .. " is renamed)")
  local pst, pad = battle({ m }, mon("PIDGEY"))
  Ab.switchIn(pad, pst.player)
  T.eq(pst.player.species, Pokemon.speciesFromName(c[3]), c[1] .. " holding the " .. c[2] .. " comes in Primal, renamed")
end
G.testKeys({ Z_RING = true })
local zst = battle({ mon("PIKACHU", { item = ItemsData.toNumericId("PIKANIUM_Z"), moves = { 344 }, pp = { 15 }, maxPp = { 15 } }) },
  mon("CHANSEY", { level = 100 }))
local v = G.can(zst, zst.player, "z")
T.eq(v and v.z[1] and v.z[1].id, "CATASTROPIKA", "Pikachu with Pikanium Z: Catastropika, renamed")

T.finish("national_dex_gen3 battle gimmicks under a translation mod (" .. GAME .. ")")
