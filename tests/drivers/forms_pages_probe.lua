-- Driver: the two choice pages (src/forms/scene.lua), the Rotom Catalog's and LaFurfrou
-- Magazine's, in a window of a given shape, as frames to look at.
--   c_NN  the catalogue, the cursor on each appliance in turn
--   t_NN  the magazine, the cursor on each look in turn
--   WINDOW=540x900 SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/forms_pages_probe.lua love .
local function body(game, log)
  local U = require("tests.drivers.util")
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do if pred() then return true end; U.wait(1) end
    return pred() and true or false
  end
  local ww, wh = tostring(os.getenv("WINDOW") or ""):match("^(%d+)x(%d+)$")
  if ww then
    pcall(love.window.setMode, tonumber(ww), tonumber(wh), { resizable = true })
    pcall(love.resize, tonumber(ww), tonumber(wh))
  end
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "FORM", gender = 0 })
  U.wait(240)
  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local Pokemon = require("src.core.game3.pokemon")
  local ItemUse = require("src.core.game3.item_use")
  local Bag = require("src.core.game3.bag")
  local nd = game.mods.exports.national_dex_gen3
  local X = nd and nd._formsFx
  check(X ~= nil, "the effects are loaded")
  if not X then return end
  log(("window %dx%d"):format(love.graphics.getDimensions()))
  local function page(prefix, species, item, count)
    local s = Runtime.getSession()
    s.party = {}
    Party.giveMon(s, nd.slotOf(species), 50)
    Party.giveMon(s, Pokemon.speciesFromNational(25), 50)
    s.bag = s.bag or Bag.new()
    Bag.add(s.bag, item, 1)
    local ok = pcall(ItemUse.useField, s, s.bag, item, 1)
    check(ok and X.choosing(), prefix .. ": the page opens")
    U.wait(30)
    for i = 1, count do
      U.shot(game, ("%s/%s_%02d.png"):format(dir, prefix, i))
      U.tap(game, "right"); U.wait(12)
    end
    U.tap(game, "b")
    check(waitFor(function() return not X.choosing() end, 120) and not X.sceneHolds(), prefix .. ": B closes it, the game let go")
    U.wait(30)
  end
  page("c", "ROTOM", 978, 6)
  page("t", "FURFROU", 983, 10)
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
