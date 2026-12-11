-- Driver: Tera Shift on Red / Gold. Terapagos comes into a battle, turns into its Terastal Form in
-- the crystals (shots t_NN), its max HP and HP rise, and after the battle its own max is back.
--   SHOT_DIR=<dir> POKEPORT_VERSION=red POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_tera_probe.lua love .
local U = require("tests.drivers.util")

local function body(game, log, dir)
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local version = require("src.core.GameVersion").get()
  local gen = (version == "gold" or version == "silver" or version == "crystal") and 2 or 1
  log("version " .. tostring(version))
  for _ = 1, 600 do
    if game.save and game.stack and game.stack:top() then break end
    U.wait(1)
  end
  U.wait(60)
  local data, save = game.data, game.save
  local function shot(name) U.shot(game, dir .. "/" .. version .. "_" .. name .. ".png") end
  if gen == 1 then U.teleport(game, "ROUTE_1", 5, 5, "down"); U.wait(60) end
  local nd = game.mods and game.mods.exports and game.mods.exports.national_dex_gen3
  local X = nd and nd._formsFx
  check(X ~= nil and X.inBattle(), "the battle effects are installed")
  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local tera = Mon.new(data, "TERAPAGOS", 50)
  tera.moves = { { id = "TACKLE", pp = 35, maxPp = 35 } }
  save.party = { tera, Mon.new(data, "PIDGEY", 50) }
  local function maxOf(m) return gen == 1 and m.stats.hp or (m.maxHp or m.stats.hp) end
  local own = maxOf(tera)
  local hit = math.floor(own / 4)
  tera.hp = own - hit
  log(("own max %d, HP %d"):format(own, tera.hp))
  local function leaveAll(limit)
    for f = 1, limit or 1500 do
      if game.stack:top() == game.overworld then return true end
      if f % 8 == 0 then U.tap(game, "a") end
      U.wait(1)
    end
    return game.stack:top() == game.overworld
  end

  if gen == 1 then
    local BattleState = require("src.battle.BattleState")
    local battle = BattleState.newWild(game, "MAGIKARP", 2)
    game.overworld:pushBattle(battle)
    local n = 0
    for f = 1, 900 do
      if battle.phase == "menu" then break end
      if f % 6 == 0 then U.tap(game, "a") end
      U.wait(1)
      if f % 2 == 0 and n < 260 and f > 60 then n = n + 1; shot(("t_%03d"):format(n)) end
    end
    check(battle.phase == "menu", "the battle reaches its menu")
    shot("t_menu")
    check(battle.player.__ndxFormId == "TERAPAGOS_TERASTAL", "Terastal Form as it came in (" .. tostring(battle.player.__ndxFormId) .. ")")
    local newMax = maxOf(tera)
    check(newMax > own, ("its max HP rose (%d -> %d)"):format(own, newMax))
    check(tera.hp == newMax - hit, ("and its HP with it (%d)"):format(tera.hp))
    check(battle.player.shownHP == tera.hp, "the HP box shows it (" .. tostring(battle.player.shownHP) .. ")")
    battle:resolveTurn(battle.player.curMoves[1])
  else
    assert(game.world:startBattle({ wild = Mon.new(data, "MAGIKARP", 2) }), "startBattle failed")
    local screen
    for _ = 1, 900 do
      local top = game.stack:top()
      if top and top.battle then screen = top break end
      U.wait(1)
    end
    assert(screen, "no battle screen")
    local n = 0
    for f = 1, 600 do
      if screen.showPlayerHud and #(screen.queue or {}) == 0 and not screen.hpAnim and f > 60 then break end
      if f % 8 == 0 then U.tap(game, "a") end
      U.wait(1)
      if f % 2 == 0 and n < 260 and f > 40 then n = n + 1; shot(("t_%03d"):format(n)) end
    end
    U.wait(20)
    shot("t_menu")
    check(tera.species == "TERAPAGOS_TERASTAL", "Terastal Form as it came in (" .. tostring(tera.species) .. ")")
    local newMax = maxOf(tera)
    check(newMax > own, ("its max HP rose (%d -> %d)"):format(own, newMax))
    check(tera.hp == newMax - hit, ("and its HP with it (%d)"):format(tera.hp))
    check(screen.shownHp and screen.shownHp.player == tera.hp,
      "the HP box shows it (" .. tostring(screen.shownHp and screen.shownHp.player) .. ")")
    local b = screen.battle
    b:useMove(tera, b.enemy, "TACKLE")
    screen:pushAll(b:takeEvents())
  end
  check(leaveAll(), "the battle ends")
  U.wait(30)
  check(maxOf(tera) == own, ("its own max HP again (%d)"):format(maxOf(tera)))
  check(tera.hp <= own, ("its HP no higher (%d)"):format(tera.hp))
  check(tera.species == "TERAPAGOS", "Terapagos again (" .. tostring(tera.species) .. ")")
  log(("%d failures"):format(fails))
end

return function(game)
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local logFile = io.open(dir .. "/driver.log", "a")
  local function log(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    local line = table.concat(parts, " ")
    print("[driver]", line)
    if logFile then logFile:write(line, "\n"); logFile:flush() end
  end
  local ok, err = xpcall(function() body(game, log, dir) end, debug.traceback)
  if not ok then log("DRIVER ERROR:", tostring(err)) end
  log("DONE")
  if logFile then logFile:close() end
  love.event.quit()
end
