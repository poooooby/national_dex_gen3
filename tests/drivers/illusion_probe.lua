-- Driver: Illusion (src/abilities_more.lua) in a real Gen 3 battle. A new game, a Zoroark leading a
-- Bulbasaur against a wild Rattata: the battle shows a Bulbasaur under Bulbasaur's name until the
-- Rattata's Tackle hits, then Zoroark. Shots and driver.log in SHOT_DIR. From the gen1recomp root
-- (or a shadow copy of it):
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/illusion_probe.lua love .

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
  game:_handleBootAction({ action = "new_game", name = "ILLU", gender = 0 })
  U.wait(240)

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local State = require("src.core.game3.battle.state")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local GAME = require("src.core.GameVersion").get()
  local C = require("src.core.game3.constants").of(GAME)
  local session = Runtime.getSession()
  check(session ~= nil, "field session exists")
  if not session then return end
  -- (outdoors: WoobleView's 3D battle scene, which frames and sizes each side by its species)
  local Map = require("src.core.game3.map")
  local Player = require("src.core.game3.player")
  local outdoor = GAME == "emerald" and "EM_ROUTE101" or (GAME == "firered" or GAME == "leafgreen") and "FR_ROUTE1" or nil
  if outdoor then
    local px, py = 10, 10
    pcall(Map.load, nil, game, outdoor, { x = px, y = py, facing = "down" })
    session.x, session.y = px, py
    Player.cellX, Player.cellY, Player.px, Player.py = px, py, px * 16, py * 16
    Player.targetX, Player.targetY, Player.facing = px, py, "down"
    U.wait(40)
    log("outdoors: " .. tostring(Map.current))
  end
  local api = game.mods and game.mods.exports and game.mods.exports.national_dex_gen3
  local zoroark = api and api.slotOf("ZOROARK")
  check(zoroark ~= nil, "Zoroark has a slot")
  if not zoroark then return end

  session.party = {}
  Party.giveMon(session, zoroark, 30, "ZOROARK")
  Party.giveMon(session, C.species.byName.SPECIES_BULBASAUR, 10, "BULBASAUR")
  local z = session.party[1]
  z.moves, z.pp = { 43, 0, 0, 0 }, { 30, 0, 0, 0 }                -- Leer: it never hits back
  z.hp = z.maxHp or z.hp
  local started, serr = BattleBridge.startWild(Runtime._mod, game,
    { species = C.species.byName.SPECIES_RATTATA, level = 20, moves = { 33 } }, { fade = false })
  check(started == true, "wild battle started " .. tostring(serr or ""))
  if not started then return end
  local function toMenu()
    for _ = 1, 6000 do
      if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() then return true end
      if not Battle.isActive() then return false end
      if Ui.dialogPending and Ui.dialogPending() then U.tap(game, "a") else U.wait(1) end
    end
    return false
  end
  check(toMenu(), "battle reached the action menu")
  local st = Battle._st
  local ad = Battle._adapter
  check(ad:abilityOf(st.player) == "ILLUSION", "Zoroark's ability is ILLUSION (" .. tostring(ad:abilityOf(st.player)) .. ")")
  local ill = st.player.__ndxAbIllusion
  check(type(ill) == "table" and ill.species == C.species.byName.SPECIES_BULBASAUR, "it is disguised as the Bulbasaur")
  check(State.displayName(st.player) == "BULBASAUR", "under Bulbasaur's name (" .. tostring(State.displayName(st.player)) .. ")")
  check(st.player.species == zoroark, "its own species stays Zoroark")
  U.still(game, dir .. "/illusion_menu.png")

  -- force the foe's Tackle (a wild Rattata's set may hold Tail Whip)
  st.enemy.mon.moves, st.enemy.mon.pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
  local BattleAPI = require("src.battle.game3.BattleAPI")
  local bapi = BattleAPI.new(game)
  local nextId = 0
  local function turn(slot)
    local chose = false
    for _ = 1, 3000 do
      U.wait(1)
      local sn = bapi:snapshot()
      local p = sn and sn.prompt
      if not Battle.isActive() then break end
      if chose and Ui._mode == "menu" and not Anim.busy() then break end
      if p == "advance" then U.tap(game, "a"); U.wait(4)
      elseif not chose and Ui._mode == "menu" then
        nextId = nextId + 1
        bapi:submit({ id = nextId, revision = sn.revision, kind = "menu", choice = "fight" })
      elseif not chose and Ui._mode == "moves" then
        nextId = nextId + 1
        chose = bapi:submit({ id = nextId, revision = sn.revision, kind = "move", slot = slot }) and true or false
      end
    end
  end
  for _ = 1, 4 do
    if not Battle.isActive() or st.player.__ndxAbIllusion == false then break end
    turn(1)
  end
  check(st.player.__ndxAbIllusion == false, "the Rattata's Tackle broke the illusion")
  check(State.displayName(st.player) == "ZOROARK", "its own name is back (" .. tostring(State.displayName(st.player)) .. ")")
  U.still(game, dir .. "/illusion_broken.png")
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
