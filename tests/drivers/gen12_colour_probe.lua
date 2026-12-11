-- Driver: Gold's move animations keep a newer species in its own colours. Sprigatito against
-- Fuecoco uses a pack-animated move and a cart-animated one (Substitute keeps the cart's); shots
-- c_<move>_NNN every 4 frames.
--   SHOT_DIR=<dir> POKEPORT_VERSION=gold POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_colour_probe.lua love .
local U = require("tests.drivers.util")

local MOVES = { "TACKLE", "SUBSTITUTE", "GROWL", "AGILITY" }

local function body(game, log, dir)
  local version = require("src.core.GameVersion").get()
  log("version " .. tostring(version))
  for _ = 1, 600 do
    if game.save and game.stack and game.stack:top() then break end
    U.wait(1)
  end
  U.wait(60)
  local data, save = game.data, game.save
  local function shot(name) U.shot(game, dir .. "/" .. version .. "_" .. name .. ".png") end
  local Mon = require("src.battle.gen2.Mon")
  local me = Mon.new(data, os.getenv("MINE") or "SPRIGATITO", 50)
  me.moves = {}
  for i, id in ipairs(MOVES) do me.moves[i] = { id = id, pp = 30, maxPp = 30 } end
  save.party = { me }
  assert(game.world:startBattle({ wild = Mon.new(data, os.getenv("FOE") or "FUECOCO", 50) }), "startBattle failed")
  local screen
  for _ = 1, 900 do
    local top = game.stack:top()
    if top and top.battle then screen = top break end
    U.wait(1)
  end
  assert(screen, "no battle screen")
  for f = 1, 900 do
    if screen.showPlayerHud and #(screen.queue or {}) == 0 and not screen.hpAnim and f > 60 then break end
    if f % 8 == 0 then U.tap(game, "a") end
    U.wait(1)
  end
  shot("c_start")
  local b = screen.battle
  for _, move in ipairs(MOVES) do
    b:useMove(me, b.enemy, move)
    screen:pushAll(b:takeEvents())
    local n = 0
    for f = 1, 400 do
      if f % 4 == 0 and n < 60 then n = n + 1; shot(("c_%s_%03d"):format(move:lower(), n)) end
      if f % 10 == 0 then U.tap(game, "a") end
      U.wait(1)
      if f > 30 and #(screen.queue or {}) == 0 and not screen.anim and not screen.hpAnim then break end
    end
    log(move .. " done, " .. n .. " shots")
  end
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
