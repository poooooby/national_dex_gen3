-- Driver: Terapagos' Tera Shift in a real Gen 3 battle (src/abilities_more.lua, the form slot
-- TERAPAGOS_TERASTAL, src/forms/fx.lua's "tera" effect). A new game outdoors (WoobleView's 3D
-- scene), a Terapagos leading against a wild Rattata: frames of the effect as it comes in, then the
-- form, its HP and Tera Shell checked at the action menu. Shots and driver.log in SHOT_DIR:
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/tera_probe.lua love .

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
  game:_handleBootAction({ action = "new_game", name = "TERA", gender = 0 })
  U.wait(240)

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local Map = require("src.core.game3.map")
  local Player = require("src.core.game3.player")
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
  local api = game.mods.exports.national_dex_gen3
  local terapagos, terastal = api.slotOf("TERAPAGOS"), api.slotOf("TERAPAGOS_TERASTAL")
  check(terapagos == 1088 and terastal == 1288, ("Terapagos %s, Terastal Form %s"):format(tostring(terapagos), tostring(terastal)))
  session.party = {}
  Party.giveMon(session, terapagos, 50, "TERAPAGOS")
  local t = session.party[1]
  t.moves, t.pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
  local before = t.maxHp
  local ok, err = BattleBridge.startWild(Runtime._mod, game,
    { species = C.species.byName.SPECIES_RATTATA, level = 20, moves = { 33 } }, { fade = false })
  check(ok == true, "wild battle started " .. tostring(err or ""))
  if not ok then return end
  -- every 4th frame from the send-out on, while the effect may play
  local n, sawForm = 0, false
  for _ = 1, 3000 do
    if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() then break end
    local st = Battle._st
    if st and st.player and st.player.__ndxAbTeraShell then sawForm = true end
    if sawForm and n < 40 and U.frame() % 4 == 0 then
      n = n + 1
      U.shot(game, ("%s/tera_%02d.png"):format(dir, n))
    end
    if Ui.dialogPending and Ui.dialogPending() and not Anim.busy() then U.tap(game, "a") else U.wait(1) end
  end
  local st, ad = Battle._st, Battle._adapter
  check(Battle.isActive() and Ui._mode == "menu", "reached the action menu")
  check(st.player.species == terastal, "Terapagos is in its Terastal Form (" .. tostring(st.player.species) .. ")")
  check(ad:abilityOf(st.player) == "TERA_SHELL", "with TERA_SHELL (" .. tostring(ad:abilityOf(st.player)) .. ")")
  log(("max HP %s -> %s"):format(tostring(before), tostring(ad:maxHp(st.player))))
  check(ad:maxHp(st.player) > before, "its HP rose with the form")
  local p = Anim.present(st.player.id)
  check(p and p.displayMaxHp == ad:maxHp(st.player) and p.displayHp == ad:hp(st.player),
    ("its HP box shows it (%s/%s)"):format(tostring(p and p.displayHp), tostring(p and p.displayMaxHp)))
  check(t.species == terapagos, "the party Pokemon stays Terapagos")
  U.still(game, dir .. "/tera_menu.png")
  Battle.abort("run")
  waitFor(function() return not Battle.isActive() end, 600)
  U.wait(60)
  check(session.party[1].species == terapagos, "after the battle it is Terapagos again")
  log(("%d failures"):format(fails))
end

return function(game)
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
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
