-- Driver: Modern Rules and Move Updates in the real game, as the player's options set them
-- (src/modern_rules.lua, src/move_updates.lua; FireRed to Emerald). It reads the two options from the
-- loader, then checks: Tackle's live row (40 / 100 / 35 with Move Updates on, the game's 35 / 95 / 35
-- off); a burned wild Magikarp's loss over one turn played through the battle's own menu (Gyarados
-- uses Swords Dance): 1/16 of its HP with Modern Rules on, 1/8 off. Run it with the options both ways.
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/rules_probe.lua love .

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
  game:_handleBootAction({ action = "new_game", name = "RULE", gender = 0 })
  U.wait(240)
  local opts = game.mods and game.mods.modOptions and game.mods.modOptions.national_dex_gen3 or {}
  local rulesOn, updatesOn = opts.modern_rules == true, opts.move_updates == true
  log(("options: modern_rules %s, move_updates %s"):format(tostring(opts.modern_rules), tostring(opts.move_updates)))

  local Moves = require("src.core.game3.battle.moves")
  local t = Moves.get(33)
  local nums = ("%s/%s/%s"):format(tostring(t.power), tostring(t.accuracy), tostring(t.pp))
  check(nums == (updatesOn and "40/100/35" or "35/95/35"), "Tackle's row: " .. nums)
  local s = Moves.get(57)
  check(s.power == (updatesOn and 90 or 95), "Surf's power: " .. tostring(s.power))
  local Rules = require("src.core.game3.battle.rules")
  check(rawget(Rules, "__ndxModern") ~= nil, "Modern Rules' wraps are in place")

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local GAME = require("src.core.GameVersion").get()
  local C = require("src.core.game3.constants").of(GAME)
  local session = Runtime.getSession()
  local function sp(name) return C.species.byName["SPECIES_" .. name] end
  session.party = {}
  Party.giveMon(session, sp("GYARADOS"), 60, "MON")
  local mon = session.party[1]
  mon.hp = mon.maxHp or mon.hp
  mon.moves = { 14, 33, 0, 0 }                            -- SWORDS DANCE, TACKLE
  mon.pp = { 30, 35, 0, 0 }
  local started = BattleBridge.startWild(Runtime._mod, game, { species = sp("MAGIKARP"), level = 50 }, { fade = false })
  check(started == true, "wild battle started")
  if not started then return end
  local function toMenu()
    for _ = 1, 6000 do
      if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() then return true end
      if Ui.dialogPending and Ui.dialogPending() then U.tap(game, "a") else U.wait(1) end
    end
    return false
  end
  check(toMenu(), "battle reached the action menu")
  local st = Battle._st
  local foe = st.enemy
  foe.status = "BRN"
  if type(foe.mon) == "table" then foe.mon.status = "BRN" end
  local function hpOf(b) return tonumber(b.mon and b.mon.hp) or tonumber(b.hp) or 0 end
  local max = tonumber(foe.mon and foe.mon.maxHp) or tonumber(foe.maxHp) or 0
  local before = hpOf(foe)
  local BattleAPI = require("src.battle.game3.BattleAPI")
  local bapi = BattleAPI.new(game)
  local id = 0
  local function submit(intent) id = id + 1; intent.id = id; return bapi:submit(intent) end
  local sn = bapi:snapshot()
  submit({ revision = sn.revision, kind = "menu", choice = "fight" })
  waitFor(function() return Ui._mode == "moves" end, 240)
  U.wait(4)
  sn = bapi:snapshot()
  check(submit({ revision = sn.revision, kind = "move", slot = 1 }) and true or false, "Swords Dance chosen")
  U.wait(30)
  check(toMenu(), "the turn played out")
  local lost = before - hpOf(Battle._st.enemy)
  local want = math.floor(max / (rulesOn and 16 or 8))
  log(("Magikarp: %d max HP, lost %d to its burn"):format(max, lost))
  check(lost == want, ("the burn took 1/%d (%d)"):format(rulesOn and 16 or 8, want))
  U.still(game, dir .. "/rules_burn.png")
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
