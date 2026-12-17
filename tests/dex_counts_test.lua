-- Standalone: luajit mods/national_dex_gen3/tests/dex_counts_test.lua [game] (from the gen1recomp
-- root; needs that cart imported, FireRed by default).
--
-- src/dex_counts.lua: the continue screen counts WoobleDex's species once the National Dex is on
-- (the story's or the option), forms once; FireRed / LeafGreen's boot count, taken before
-- game.ready, is redone on game.ready. Oak's Aides (FireRed / LeafGreen) count every species
-- caught; Oak's own National Dex check and the PC rating keep the Kanto count.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"
local FRLG = GAME == "firered" or GAME == "leafgreen"

require("src.core.GameVersion").set(GAME)
H.useCart(GAME)
local data = H.gen3Data(GAME)
local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
local api = run.loader.exports.national_dex_gen3
local Dex = require("src.core.game3.dex")
local function setUnlock(on) run.loader.modOptions.national_dex_gen3 = { unlock_national = on } end

local pikachu = require("src.core.game3.pokemon").speciesFromName("PIKACHU")
local lechonk = api.slotOf("LECHONK")
local form = api.slotOf("VULPIX_ALOLA")
local vulpix = require("src.core.game3.pokemon").speciesFromName("VULPIX")
T.check(pikachu and lechonk and form and vulpix, "the test's species are there")

-- Pikachu, Lechonk (#915) and an Alolan Vulpix (a form: counts as its base, Vulpix, once)
local function saveWith()
  local dex = Dex.new()
  for _, id in ipairs({ pikachu, lechonk, form, vulpix }) do dex.seen[id], dex.caught[id] = true, true end
  return { version = GAME, dex = dex, flags = {}, vars = {}, name = "TEST" }
end

-- ------- FireRed / LeafGreen: the boot count taken before game.ready is redone on it

setUnlock(true)
local Boot = require("src.ui.game3.boot")
local bootSave = saveWith()
local info = Boot.continueInfoFromSave(bootSave)
local before = info.dexCount
local game = { boot = { continueInfo = info } }
run.loader.events:emit("game.ready", { game = game })
local DexCounts = assert(loadfile(H.modRoot() .. "/src/dex_counts.lua"))
T.check(DexCounts ~= nil, "module loads")
if FRLG then
  T.eq(before, 2, "before game.ready the boot count is Kanto only (Pikachu, Vulpix)")
end
T.eq(info.dexCount, 3, "on game.ready the boot screen counts every species, a form once (was " .. tostring(before) .. ")")
T.eq(Dex.summaryCount(bootSave), 3, "the same number the save window shows")

-- ------- Ruby / Sapphire / Emerald: their own continue count follows the National Dex

if not FRLG then
  local Menu = require(GAME == "emerald" and "src.ui.game3.rse.main_menu_rse" or "src.ui.game3.rs.main_menu")
  setUnlock(false)
  local locked = Menu.continueInfoFromSave(saveWith(), GAME)
  -- (the Hoenn table is not loaded headless: the game's own number, whatever it is, is kept)
  T.check(locked.dexCount ~= 3, "without the National Dex: the game's own Hoenn count is kept")
  setUnlock(true)
  T.eq(Menu.continueInfoFromSave(saveWith(), GAME).dexCount, 3, "the National Dex option: every species, a form once")
  setUnlock(false)
  local story = saveWith()
  Dex.enableNational(story)
  T.eq(Menu.continueInfoFromSave(story, GAME).dexCount, 3, "the story's National Dex: the same")
end

-- ------- Oak's Aides (FireRed / LeafGreen)

if FRLG then
  setUnlock(false)
  local Natives = require("src.core.game3.scripting.natives")
  local Flags = require("src.core.game3.scripting.flags")
  local Space = require("src.core.game3.scripting.space")
  local Runtime = require("src.core.game3.runtime")
  Natives.bind(GAME)
  local special
  for id = 0, 1000 do
    if Natives.specialName(id) == "GetPokedexCount" then special = id break end
  end
  T.check(special ~= nil, "GetPokedexCount has a special id")
  local oldVm, oldStore, oldSession = Space.vm, Space.store, Runtime.session
  Space.store = Flags.newStore()
  Space.vm = { scripts = {
    -- an Aide (Route 2's): setvar 0x8004 0, specialvar GetPokedexCount, buffernumberstring 2 0x8006
    AIDE = { { op = "setvar" }, { op = "specialvar", 0x800D, special }, { op = "buffernumberstring", 2, 0x8006 },
             { op = "compare_var_to_value", 0x8006, 10 } },
    -- Oak's National Dex check: copyvar 0x8008 0x8005 first
    OAK = { { op = "setvar" }, { op = "specialvar", 0x800D, special }, { op = "copyvar", 0x8008, 0x8005 } },
  } }
  Runtime.session = { version = GAME, dex = saveWith().dex }
  local function ask(list, mode)
    local ctx = { pc = { listKey = list, index = 3 }, specialVars = {} }
    Flags.setVar(Space.store, ctx, 0x8004, mode)
    Natives.special(ctx, special, {})
    return Flags.getVar(Space.store, ctx, 0x8006), Flags.getVar(Space.store, ctx, 0x8005)
  end
  local caught, seen = ask("AIDE", 0)
  T.eq(caught, 3, "an Aide counts every species caught, a form once")
  T.eq(seen, 3, "and every species seen")
  T.eq((ask("OAK", 0)), 2, "Oak's National Dex check keeps the Kanto count (Pikachu, Vulpix)")
  T.eq((ask("AIDE", 1)), 3, "a National count is left as it is")
  Space.vm, Space.store, Runtime.session = oldVm, oldStore, oldSession
end

run.release()
T.finish("national_dex_gen3 Pokedex counts (" .. GAME .. ")")
