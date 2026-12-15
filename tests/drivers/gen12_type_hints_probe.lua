-- Driver: Type Hints on Red / Gold (src/gen12/effect_hint.lua) in a real battle: a Gyarados with Surf,
-- Thunderbolt, Tackle and Swords Dance against a wild Geodude; FIGHT opened with A and the cursor moved
-- down the list with the buttons; on each move the filled chip drawn by the foe's HUD is read (Stat
-- Hints' drawChip seam, its 5th argument) and checked: SUPER 4x, NO EFFECT, NOT VERY 0.5x, none (a
-- status move); none in the action menu or back out of the list. Chips checked on the screen. Shots in
-- SHOT_DIR. WIDE=1: the wide battle layout.
--   SHOT_DIR=<dir> POKEPORT_GAME=red POKEPORT_VERSION=red \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_type_hints_probe.lua love .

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
  local data = game.data
  -- WIDE=1: the wide battle layout (this game's options only; the run's own options.lua)
  if os.getenv("WIDE") == "1" then
    local o = gen == 1 and game.save and game.save.options or game.options
    if o then o.battleLayout = "wide" end
  end
  if gen == 1 then U.teleport(game, "ROUTE_1", 5, 5, "down"); U.wait(60) end
  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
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
  game.save.party = { make("GYARADOS", 40, { "SURF", "THUNDERBOLT", "TACKLE", "SWORDS_DANCE" }) }

  local hub = gen == 1 and require("src.battle.BattleState").__ndxStatHints
    or require("src.ui.gen2.BattleState").__ndxStatHints
  local state = hub and hub.state
  check(state ~= nil and type(state.drawChip) == "function", "Stat Hints are installed on the HUDs")
  if not state then log(("%d failures"):format(fails)) return end
  local ex = game.mods and game.mods.exports or {}
  local hints = ex.national_dex_gen3 and ex.national_dex_gen3._typeHints
  log("type hints exported: " .. tostring(hints ~= nil) .. ", OmniUI: " .. tostring(ex.omni_ui ~= nil))
  local solids, seen = {}, {}
  local drawChip = state.drawChip
  state.drawChip = function(text, up, x, y, solid)
    if solid then
      local key = text .. "@" .. x .. "," .. y
      if not seen[key] then
        seen[key] = true
        solids[#solids + 1] = { text = text, x = x, y = y }
      end
    end
    return drawChip(text, up, x, y, solid)
  end
  local function frame()
    U.wait(2)
    solids, seen = {}, {}
    U.wait(3)
  end

  local screen, menuPhase, listPhase
  if gen == 1 then
    local BattleState = require("src.battle.BattleState")
    screen = BattleState.newWild(game, "GEODUDE", 5)
    screen.onFinish = function() end
    game.overworld:pushBattle(screen)
    menuPhase, listPhase = "menu", "moveSelect"
  else
    assert(game.world:startBattle({ wild = make("GEODUDE", 5) }), "startBattle failed")
    for _ = 1, 900 do
      local top = game.stack:top()
      if top and top.battle then screen = top break end
      U.wait(1)
    end
    assert(screen, "no battle screen")
    menuPhase, listPhase = "menu", "moves"
  end
  local wide = false
  if gen == 1 and type(screen.wideLayout) == "function" then wide = screen:wideLayout() and true or false end
  log("layout " .. (wide and "wide" or "classic"))
  for _ = 1, 120 do
    if screen.phase == menuPhase then break end
    U.tap(game, "a"); U.wait(8)
  end
  U.wait(20)
  log("phase " .. tostring(screen.phase))
  check(screen.phase == menuPhase, "the battle reached its menu")
  frame()
  check(#solids == 0, ("action menu: no hint (%d)"):format(#solids))
  U.shot(game, ("%s/%s_th_menu.png"):format(dir, version))
  for _ = 1, 6 do
    if screen.phase == listPhase then break end
    U.tap(game, "a"); U.wait(12)
  end
  check(screen.phase == listPhase, "the move list opened (" .. tostring(screen.phase) .. ")")
  local want = { "SUPER 4x", "NO EFFECT", "NOT VERY 0.5x", false }
  local wantCard = { "4x", "0x", "0.5x", false }
  local omni = ex.omni_ui ~= nil      -- OmniUI hides the boxes: its cards carry the hints (their tags checked)
  local grid
  -- the list may be one column (classic) or two by two (Red's wide layout, OmniUI): find each move
  -- with the buttons, whichever it is
  local function goTo(slot)
    for _ = 1, 6 do
      local i = tonumber(screen.moveIndex) or 1
      if i == slot then return end
      local key
      if grid then
        local r, c, wr, wc = math.floor((i - 1) / 2), (i - 1) % 2, math.floor((slot - 1) / 2), (slot - 1) % 2
        key = r < wr and "down" or r > wr and "up" or c < wc and "right" or "left"
      else
        key = i < slot and "down" or "up"
      end
      U.tap(game, key); U.wait(8)
    end
  end
  U.tap(game, "down"); U.wait(8)
  grid = screen.moveIndex == 3
  log("move list " .. (grid and "two by two" or "one column"))
  U.tap(game, "up"); U.wait(8)
  for slot = 1, 4 do
    goTo(slot)
    check(screen.moveIndex == slot, ("cursor on move %d (%s)"):format(slot, tostring(screen.moveIndex)))
    frame()
    for _, c in ipairs(solids) do log(("  move %d: %s at %d,%d"):format(slot, c.text, c.x, c.y)) end
    if hints then log(("  card %d: %s"):format(slot, tostring((hints.card(screen, slot))))) end
    local got = solids[1] and solids[1].text or nil
    if omni then
      local tag = hints and (hints.card(screen, slot))
      check(tag == (wantCard[slot] or nil), ("OmniUI move %d: card tag %s (%s)"):format(slot, tostring(wantCard[slot]), tostring(tag)))
    elseif want[slot] then
      check(got == want[slot] and #solids == 1, ("move %d: %s (%s)"):format(slot, want[slot], tostring(got)))
      local c = solids[1]
      if c then check(c.x >= 0 and c.y >= 0, ("move %d: the chip is on the screen (%d,%d)"):format(slot, c.x, c.y)) end
    else
      check(#solids == 0, ("move %d (a status move): no hint (%s)"):format(slot, tostring(got)))
    end
    U.shot(game, ("%s/%s_th_move%d.png"):format(dir, version, slot))
  end
  U.tap(game, "b"); U.wait(12)
  frame()
  check(screen.phase ~= listPhase and #solids == 0, ("out of the list, no hint (%s, %d)"):format(tostring(screen.phase), #solids))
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
