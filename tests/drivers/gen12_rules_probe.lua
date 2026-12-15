-- Driver: Modern Rules and Move Updates on Red to Crystal as the player's options set them
-- (src/gen12/modern_rules.lua, src/move_updates.lua). It reads the two options from the loader, then
-- checks Tackle's live row (power 40 with Move Updates on, 35 off) and, on Gold to Crystal, a burned
-- wild Magikarp's loss over one real turn (Gyarados uses Swords Dance): 1/16 of its HP with Modern
-- Rules on, 1/8 off. (Red to Yellow burn for 1/16 either way.) Run it with the options both ways.
--   SHOT_DIR=<dir> POKEPORT_GAME=gold POKEPORT_VERSION=gold \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_rules_probe.lua love .

local U = require("tests.drivers.util")

local function body(game, log, dir)
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local version = require("src.core.GameVersion").get()
  local gen = (version == "gold" or version == "silver" or version == "crystal") and 2 or 1
  for _ = 1, 600 do
    if game.save and game.stack and game.stack:top() then break end
    U.wait(1)
  end
  U.wait(60)
  local opts = game.mods and game.mods.modOptions and game.mods.modOptions.national_dex_gen3 or {}
  local rulesOn, updatesOn = opts.modern_rules == true, opts.move_updates == true
  log(("%s: modern_rules %s, move_updates %s"):format(version, tostring(opts.modern_rules), tostring(opts.move_updates)))
  local data = game.data
  local t = data.moves.TACKLE
  log(("Tackle: power %s, accuracy %s, pp %s"):format(tostring(t.power), tostring(t.accuracy), tostring(t.pp)))
  check(t.power == (updatesOn and 40 or 35), "Tackle's power: " .. tostring(t.power))
  if gen == 1 then log(("%d failures"):format(fails)) return end

  local Mon = require("src.battle.gen2.Mon")
  local function make(id, lv, moves)
    local m = Mon.new(data, id, lv)
    if moves then
      m.moves = {}
      for i, mid in ipairs(moves) do
        local d = data.moves[mid]
        m.moves[i] = { id = mid, pp = d and d.pp or 10, maxPp = d and d.pp or 10 }
      end
    end
    return m
  end
  game.save.party = { make("GYARADOS", 60, { "SWORDS_DANCE", "TACKLE" }) }
  assert(game.world:startBattle({ wild = make("MAGIKARP", 50) }), "startBattle failed")
  local screen
  for _ = 1, 900 do
    local top = game.stack:top()
    if top and top.battle then screen = top break end
    U.wait(1)
  end
  assert(screen, "no battle screen")
  for _ = 1, 60 do
    if screen.showPlayerHud and screen.phase == "menu" then break end
    U.tap(game, "a"); U.wait(8)
  end
  local b = screen.battle
  local foe = b.enemy
  foe.status = "burn"
  local max, before = foe.maxHp, foe.hp
  screen:submit({ kind = "move", move = b.player.moves[1].id })
  for _ = 1, 600 do
    if screen.phase ~= "resolving" and #(screen.queue or {}) == 0 then break end
    U.tap(game, "a"); U.wait(3)
  end
  U.wait(30)
  local lost = before - b.enemy.hp
  local want = math.floor(max / (rulesOn and 16 or 8))
  log(("Magikarp: %d max HP, lost %d to its burn"):format(max, lost))
  check(lost == want, ("the burn took 1/%d (%d)"):format(rulesOn and 16 or 8, want))
  U.shot(game, dir .. "/" .. version .. "_rules_burn.png")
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
  local ok, err = xpcall(function() body(game, log, dir) end, debug.traceback)
  if not ok then log("DRIVER ERROR:", tostring(err)) end
  log("DONE")
  if logFile then logFile:close() end
  love.event.quit()
end
