-- Driver: Gear Link's move screen in the theme of the picked change (src/gear_screen.lua), as
-- frames to look at. A new game outdoors, Charizard holding Firium Z with the Mega Ring, Z-Ring and
-- Tera Orb in the Bag, against a wild Rattata; in the move menu:
--   off_<theme>_<view>            nothing picked: the Gear's own move screen
--   <kind>_<theme>_<view>         each change picked (mega, ultra, z, tera), each Gear theme
--                                 (hgss, hgss_dark, cgear, cgear_dark), GEAR and FULL GEAR
--   <kind>_anim_1 / _2            the same frame a moment later (the backdrop moves)
-- Needs Gear Link (kanto_gear with battleUi.registerMoveScreen) on, its display combined and stacked
-- (the Gear under the game in the one window), OmniUI, WoobleOS and Galar Rising off.
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gear_screen_probe.lua love .
local function body(game, log)
  local U = require("tests.drivers.util")
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do
      if pred() then return true end
      U.wait(1)
    end
    return pred() and true or false
  end
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "GEAR", gender = 0 })
  U.wait(240)

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local Map = require("src.core.game3.map")
  local Player = require("src.core.game3.player")
  local Bag = require("src.core.game3.bag")
  local ItemsData = require("src.core.game3.items_data")
  local GAME = require("src.core.GameVersion").get()
  local C = require("src.core.game3.constants").of(GAME)
  local session = Runtime.getSession()
  check(session ~= nil, "field session exists")
  if not session then return end
  local outdoor = GAME == "emerald" and "EM_ROUTE101" or (GAME == "firered" or GAME == "leafgreen") and "FR_ROUTE1" or nil
  if outdoor then
    local px, py = 10, 10
    pcall(Map.load, nil, game, outdoor, { x = px, y = py, facing = "down" })
    session.x, session.y = px, py
    Player.cellX, Player.cellY, Player.px, Player.py = px, py, px * 16, py * 16
    Player.targetX, Player.targetY, Player.facing = px, py, "down"
    U.wait(40)
  end
  local loader = game.mods
  local gearFound = loader.exports and loader.exports.kanto_gear
  local B = gearFound and gearFound.battleUi
  check(B ~= nil and B.registerMoveScreen ~= nil, "Gear Link with registerMoveScreen is on")
  local api = loader.exports.national_dex_gen3
  local G = api._gimmicks
  check(G ~= nil, "the battle gimmicks are loaded")
  if not (G and B) then return end
  local gopts = loader.modOptions.kanto_gear
  local function setGear(key, value)
    gopts[key] = value
    loader.events:emit("mod.options_changed", { mod = "kanto_gear", key = key, value = value })
  end
  setGear("display_mode", "combined")
  setGear("combined_layout", "stacked")
  setGear("battle_view", "gear")
  for _, key in ipairs({ "MEGA_RING", "Z_RING", "TERA_ORB" }) do
    local id = ItemsData.toNumericId(key)
    if id and not Bag.has(session.bag, id) then Bag.add(session.bag, id, 1) end
  end
  session.party = {}
  Party.giveMon(session, api.slotOf("CHARIZARD") or 6, 50, "CHARIZARD")
  local mon = session.party[1]
  mon.moves, mon.pp, mon.maxPp = { 53, 17, 89, 14 }, { 15, 35, 10, 30 }, { 15, 35, 10, 30 }
  mon.item = ItemsData.toNumericId("FIRIUM_Z")
  mon.extra = mon.extra or {}
  mon.extra.national_dex_gen3 = mon.extra.national_dex_gen3 or {}
  mon.extra.national_dex_gen3.teraType = "WATER"
  local ok, err = BattleBridge.startWild(Runtime._mod, game,
    { species = C.species.byName.SPECIES_RATTATA, level = 90, moves = { 33 } }, { fade = false })
  check(ok == true, "battle started " .. tostring(err or ""))
  if not ok then return end
  waitFor(function()
    if Ui.dialogPending and Ui.dialogPending() and not Anim.busy() then U.tap(game, "a") end
    return Battle.isActive() and Ui._mode == "menu" and not Anim.busy()
  end, 3000)
  check(Ui._mode == "menu", "reached the action menu")
  U.tap(game, "a")
  check(waitFor(function() return Ui._mode == "moves" end, 120), "the move menu is open")
  U.wait(30)
  local st = Battle._st
  local uk = rawget(Ui, "__ndxGimmickUi").U
  local themes = { "hgss", "hgss_dark", "cgear", "cgear_dark" }
  local views = { "gear", "full" }
  local function shots(prefix)
    for _, theme in ipairs(themes) do
      for _, view in ipairs(views) do
        setGear("theme_v3", theme)
        setGear("battle_view", view)
        U.wait(24)
        U.shot(game, ("%s/%s_%s_%s.png"):format(dir, prefix, theme, view))
      end
    end
  end
  shots("off")
  -- (Mega: Charizard holds Charizardite X for it, then its Firium Z again)
  local function hold(name)
    local id = ItemsData.toNumericId(name)
    mon.item = id
    if st.player.mon then st.player.mon.item = id end
    local pm = rawget(st.player, "_partyMon")
    if pm then pm.item = id end
    st.player.item = id
  end
  for _, kind in ipairs({ "mega", "z", "tera" }) do
    hold(kind == "mega" and "CHARIZARDITE_X" or "FIRIUM_Z")
    G.select(st, st.player, kind)
    U.wait(10)
    local shown = uk.card()
    check(shown == kind, kind .. ": the button shows it picked (" .. tostring(shown) .. ")")
    shots(kind)
    setGear("theme_v3", "hgss")
    setGear("battle_view", "gear")
    U.wait(24)
    U.shot(game, ("%s/%s_anim_1.png"):format(dir, kind))
    U.wait(9)
    U.shot(game, ("%s/%s_anim_2.png"):format(dir, kind))
  end
  -- Gear Link has the move menu: the game's own button shows too, on the game screen's bottom edge,
  -- and takes a tap
  setGear("battle_view", "gear")
  U.wait(24)
  local seen = rawget(Ui, "__ndxBarSeen")
  check(uk.gearHosted() == true, "Gear Link has the move menu")
  check(seen and seen.shown == false, "Gear Link has hidden the battle's bar")
  check(uk.buttonY() == uk.BUTTON.y + 160 - uk.BAR_TOP, "hosted: the button on the bottom edge (row " .. tostring(uk.buttonY()) .. ")")
  local H = uk._hudAt
  check(uk.hudLive() and H.kind == "tera", "hosted: the game's button is drawn (" .. tostring(H.kind) .. ")")
  U.shot(game, dir .. "/hosted_tera.png")
  local tapped = uk.pointer(function() return false end, game, { phase = "pressed", x = H.x + H.w / 2, y = H.y + H.h / 2 })
  U.wait(10)
  check(tapped == true and G.selected(st.player) == nil, "hosted: a tap on it takes Tera back")
  U.shot(game, dir .. "/hosted_off.png")
  G.select(st, st.player, "tera")
  U.wait(10)
  -- a Gear with no battle API (the released Kanto Gear): it hides the battle's bar, but the button is
  -- not told the Gear has the menu, so it shows; it stands on the game screen's bottom edge
  local hostAsk = rawget(Ui, "__ndxGearHost")
  rawset(Ui, "__ndxGearHost", nil)
  setGear("battle_view", "gear")
  U.wait(24)
  check(seen and seen.shown == false, "the Gear has hidden the battle's bar")
  check(uk.buttonY() == uk.BUTTON.y + 160 - uk.BAR_TOP, "the button stands on the bottom edge (row " .. tostring(uk.buttonY()) .. ")")
  U.shot(game, dir .. "/nohost_tera.png")
  rawset(Ui, "__ndxGearHost", hostAsk)
  -- STANDARD: the game's own move menu, with the button over it
  setGear("battle_view", "standard")
  U.wait(24)
  check(seen and seen.shown ~= false and uk.buttonY() < uk.BUTTON.y + 160 - uk.BAR_TOP,
    "STANDARD: the bar is back, the button over it (row " .. tostring(uk.buttonY()) .. ")")
  U.shot(game, dir .. "/standard_tera.png")
  G.select(st, st.player, nil)
  U.wait(24)
  U.shot(game, dir .. "/standard_off.png")
  setGear("battle_view", "gear")
  U.wait(24)
  U.shot(game, dir .. "/after_off.png")
  log(("%d failures"):format(fails))
end

return function(game)
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  os.execute('mkdir -p "' .. dir .. '" 2>/dev/null')
  local logFile = io.open(dir .. "/driver.log", "w")
  local function log(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    local line = table.concat(parts, " ")
    print("[driver]", line)
    if logFile then logFile:write(line, "\n"); logFile:flush() end
  end
  local ok, err = xpcall(function() body(game, log) end, debug.traceback)
  if not ok then log("DRIVER ERROR:", tostring(err)) end
  log("DONE")
  if logFile then logFile:close() end
  love.event.quit()
end
