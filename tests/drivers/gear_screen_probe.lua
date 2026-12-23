-- Driver: Kanto Gear's move screen in the theme of the picked change (src/gear_screen.lua), as
-- frames to look at. A new game outdoors, Charizard holding Firium Z with the Mega Ring, Z-Ring and
-- Tera Orb in the Bag, against a wild Rattata; in the move menu:
--   off_<theme>_<view>            nothing picked: the Gear's own move screen
--   <kind>_<theme>_<view>         each change picked (mega, ultra, z, tera), each Gear theme
--                                 (hgss, hgss_dark, cgear, cgear_dark), GEAR and FULL GEAR
--   <kind>_anim_1 / _2            the same frame a moment later (the backdrop moves)
-- Needs Kanto Gear 4.8.0+ (battleUi.registerMoveScreen) on, its display combined and stacked
-- (the Gear under the game in the one window), OmniUI, WoobleOS and Galar Rising off.
-- With a Kanto Gear before 4.8.0 (no battle API) on instead, it takes
--   plain_<kind>_<theme>_<view>   each change picked over the Gear's own move screen, the button
--                                 on the game screen's bottom edge; plain_standard_<kind> STANDARD
-- MOVES=357,363,362,486 gives Charizard those moves (cart index), SPECIES=CLEFABLE another Pokemon;
-- ONLY_OFF=1 stops after the off_
-- shots (a check of how the Gear colours our moves). NO_NDX_FAIRY=1 undoes WoobleDex's own
-- naming of FAIRY moves in the battle API's snapshot for the run (src/types.lua), so the shots show
-- what the Gear makes of a move the engine's unified view hands over untyped.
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
  local GEAR = loader.exports and loader.exports.kanto_gear and "kanto_gear"
  local gearFound = GEAR and loader.exports[GEAR]
  local B = gearFound and gearFound.battleUi
  check(GEAR ~= nil, "a Gear is on (" .. tostring(GEAR) .. ")")
  if not GEAR then return end
  local hasApi = B ~= nil and B.registerMoveScreen ~= nil
  log(("%s: %s"):format(GEAR, hasApi and "battleUi with registerMoveScreen" or "no battle API"))
  local api = loader.exports.national_dex_gen3
  local G = api._gimmicks
  check(G ~= nil, "the battle gimmicks are loaded")
  if not G then return end
  local gopts = loader.modOptions[GEAR]
  local function setGear(key, value)
    gopts[key] = value
    loader.events:emit("mod.options_changed", { mod = GEAR, key = key, value = value })
  end
  setGear("display_mode", "combined")
  setGear("combined_layout", "stacked")
  setGear("battle_view", "gear")
  for _, key in ipairs({ "MEGA_RING", "Z_RING", "TERA_ORB" }) do
    local id = ItemsData.toNumericId(key)
    if id and not Bag.has(session.bag, id) then Bag.add(session.bag, id, 1) end
  end
  session.party = {}
  local who = os.getenv("SPECIES") or "CHARIZARD"
  Party.giveMon(session, api.slotOf(who) or C.species.byName["SPECIES_" .. who] or 6, 50, who)
  local mon = session.party[1]
  mon.moves, mon.pp, mon.maxPp = { 53, 17, 89, 14 }, { 15, 35, 10, 30 }, { 15, 35, 10, 30 }
  if os.getenv("MOVES") then
    mon.moves, mon.pp, mon.maxPp = {}, {}, {}
    for n in os.getenv("MOVES"):gmatch("%d+") do
      mon.moves[#mon.moves + 1], mon.pp[#mon.pp + 1], mon.maxPp[#mon.maxPp + 1] = tonumber(n), 10, 10
    end
    log("moves: " .. table.concat(mon.moves, ","))
  end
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
  local function hold(name)
    local id = ItemsData.toNumericId(name)
    mon.item = id
    if st.player.mon then st.player.mon.item = id end
    local pm = rawget(st.player, "_partyMon")
    if pm then pm.item = id end
    st.player.item = id
  end
  if os.getenv("NO_NDX_FAIRY") then
    local BattleAPI = require("src.battle.game3.BattleAPI")
    for i = 1, 20 do
      local name, value = debug.getupvalue(BattleAPI.snapshot, i)
      if not name then break end
      if name == "orig" and type(value) == "function" then
        BattleAPI.snapshot = value
        log("WoobleDex's FAIRY naming in the battle snapshot is off for this run")
        break
      end
    end
  end
  if os.getenv("ONLY_OFF") then
    -- where the Gear reads a Pokemon's types: the game's species data by its symbolic id
    local function types(t)
      if type(t) ~= "table" then return tostring(t) end
      local out = {}
      for i, v in ipairs(t) do out[i] = tostring(v) end
      return "{" .. table.concat(out, ",") .. "}"
    end
    local P = require("src.core.game3.pokemon")
    local sp = st.player and st.player.mon and st.player.mon.species
    log(("species %s, P.types %s, Types.ID.FAIRY %s"):format(tostring(sp), types(sp and P.types(sp)),
      tostring(require("src.core.game3.battle.types").ID.FAIRY)))
    local dp = game.data and game.data.pokemon
    if type(dp) == "table" then
      for _, key in ipairs({ who, "SPECIES_" .. who, sp }) do
        local row = dp[key]
        if row then log(("game.data.pokemon[%s].types %s"):format(tostring(key), types(row.types))) end
      end
    else
      log("game.data.pokemon: " .. type(dp))
    end
    local content = loader.content
    local reg = content and content.pokemon
    local rec = reg and reg.get and (reg:get(who) or reg:get("SPECIES_" .. who))
    log("registry record types " .. (rec and types(rec.types) or "none"))
    local themes = { "hgss", "hgss_dark", "cgear", "cgear_dark" }
    for _, theme in ipairs(themes) do
      for _, view in ipairs({ "gear", "full" }) do
        setGear("theme_v3", theme)
        setGear("battle_view", view)
        U.wait(24)
        U.shot(game, ("%s/moves_%s_%s.png"):format(dir, theme, view))
      end
    end
    log(("%d failures"):format(fails))
    return
  end
  if not hasApi then
    -- the released Kanto Gear: its own move screen, untouched; the button on the bottom edge
    check(rawget(Ui, "__ndxGearHost") == nil and uk.gearHosted() ~= true, "no battle API: nothing hosted")
    local seen = rawget(Ui, "__ndxBarSeen")
    for _, kind in ipairs({ "mega", "z", "tera" }) do
      hold(kind == "mega" and "CHARIZARDITE_X" or "FIRIUM_Z")
      G.select(st, st.player, kind)
      U.wait(10)
      check(uk.card() == kind, kind .. ": the button shows it picked (" .. tostring(uk.card()) .. ")")
      for _, theme in ipairs({ "hgss", "cgear_dark" }) do
        for _, view in ipairs({ "gear", "full" }) do
          setGear("theme_v3", theme)
          setGear("battle_view", view)
          U.wait(24)
          check(seen and seen.shown == false, ("%s %s %s: the Gear has hidden the battle's bar"):format(kind, theme, view))
          check(uk.buttonY() == uk.BUTTON.y + 160 - uk.BAR_TOP,
            ("%s %s %s: the button on the bottom edge (row %s)"):format(kind, theme, view, tostring(uk.buttonY())))
          U.shot(game, ("%s/plain_%s_%s_%s.png"):format(dir, kind, theme, view))
        end
      end
      setGear("theme_v3", "hgss")
      setGear("battle_view", "standard")
      U.wait(24)
      check(seen and seen.shown ~= false and uk.buttonY() < uk.BUTTON.y + 160 - uk.BAR_TOP,
        kind .. " STANDARD: the bar is back, the button over it (row " .. tostring(uk.buttonY()) .. ")")
      U.shot(game, ("%s/plain_standard_%s.png"):format(dir, kind))
      setGear("battle_view", "gear")
    end
    G.select(st, st.player, nil)
    log(("%d failures"):format(fails))
    return
  end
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
  -- The Gear has the move menu: the game's own button shows too, on the game screen's bottom edge,
  -- and takes a tap
  setGear("battle_view", "gear")
  U.wait(24)
  local seen = rawget(Ui, "__ndxBarSeen")
  check(uk.gearHosted() == true, "the Gear has the move menu")
  check(seen and seen.shown == false, "the Gear has hidden the battle's bar")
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
