-- Driver: Mega Evolution, Terastallization and Z-Moves (src/gen12/gimmicks/) on Red / Gold in the
-- real engine, through the move menu: FIGHT, START (the box above the TYPE box: <v>_<k>_menu,
-- <v>_<k>_on), A, frames of the turn (<v>_<k>_NN), the battler after it.
--   SHOT_DIR=<dir> POKEPORT_VERSION=red POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_gimmicks_probe.lua love .
-- ONLY=mega|tera|z runs one battle.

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
  local G = nd and nd._gimmicks12
  check(G ~= nil and G.battle ~= nil, "the battle gimmicks are loaded")
  if not G then return end
  local Bag = require("src.inventory.Bag")
  for _, id in ipairs({ "MEGA_RING", "Z_RING", "TERA_ORB" }) do
    if not G.has(id) then Bag.add(save, id, 1, data) end
    check(G.has(id), id .. " in the Bag")
  end
  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local only = os.getenv("ONLY")

  local function fresh(item, tera)
    local mon = Mon.new(data, "CHARIZARD", 50)
    mon.moves = { { id = "EMBER", pp = 25, maxPp = 25 }, { id = "SCRATCH", pp = 35, maxPp = 35 } }
    mon.extra = { national_dex_gen3 = { teraType = tera } }
    if gen == 1 then mon.extra.national_dex_gen3.item = item else mon.item = item end
    save.party = { mon }
    return mon
  end

  local function backOut()
    while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
    U.wait(30)
  end

  -- -> the battle (Red: the state; Gold: the engine battle) and the screen
  local function start()
    local foe = Mon.new(data, "SNORLAX", 60)
    -- the foe only splashes (a knock-out ends the battle, which clears what the checks read);
    -- FOE_MOVE=GIGA_IMPACT picks another
    foe.moves = { { id = os.getenv("FOE_MOVE") or "SPLASH", pp = 5, maxPp = 5 } }
    if gen == 1 then
      local BattleState = require("src.battle.BattleState")
      local battle = BattleState.newWild(game, "SNORLAX", 60)
      battle.enemy.mon.moves = foe.moves
      battle.enemy.curMoves = foe.moves
      battle.onFinish = function() end
      game.overworld:pushBattle(battle)
      for _ = 1, 400 do
        if battle.phase == "menu" then break end
        U.tap(game, "a"); U.wait(4)
      end
      return battle, battle
    end
    assert(game.world:startBattle({ wild = foe }), "startBattle failed")
    local screen
    for _ = 1, 900 do
      local top = game.stack:top()
      if top and top.battle then screen = top break end
      U.wait(1)
    end
    for _ = 1, 80 do
      if screen.phase == "menu" then break end
      U.tap(game, "a"); U.wait(8)
    end
    return screen.battle, screen
  end
  local function inMoves(screen) return screen.phase == (gen == 1 and "moveSelect" or "moves") end

  local function run(kind, item, tera, after)
    if only and only ~= kind then return end
    local mon = fresh(item, tera)
    local battle, screen = start()
    check(screen.phase == "menu", kind .. ": the battle reaches its menu (" .. tostring(screen.phase) .. ")")
    U.tap(game, "a"); U.wait(20)
    check(inMoves(screen), kind .. ": the move list")
    local shown = G.battle.shown(battle)
    check(shown == kind, kind .. ": the box offers it (" .. tostring(shown) .. ")")
    shot(kind .. "_menu")
    U.tap(game, "start"); U.wait(10)
    local k2, on = G.battle.shown(battle)
    check(k2 == kind and on, kind .. ": START picks it")
    shot(kind .. "_on")
    U.tap(game, "a")
    local frame, sawScene = 0, false
    local sc = G.look and G.look._scene and G.look._scene()
    -- (a scene runs on the clock, not the game's frames: shots a fifth of a second apart while it
    -- plays, and up to a minute for the turn)
    local t0, nextShot = love.timer.getTime(), 0
    for f = 1, 100000 do
      if f > 30 and screen.phase == "menu" then break end
      if love.timer.getTime() - t0 > 60 then break end
      -- (B moves the text on and does nothing at the menu: an A there would start another turn;
      -- not while a cut-in plays, where it would skip it)
      local playing = sc and sc.active()
      if playing then sawScene = true end
      if f % 6 == 0 and not playing then U.tap(game, "b") end
      U.wait(1)
      local due
      if playing then
        local now = love.timer.getTime()
        due = now >= nextShot
        if due then nextShot = now + 0.2 end
      else
        due = f % 8 == 0
      end
      if due and frame < 90 then frame = frame + 1; shot(("%s_%02d"):format(kind, frame)) end
      if os.getenv("TRACE") and f % 8 == 0 and battle.player then
        local A = nd._mech.adapter.adapter(battle, nd._mech.deps)
        local pv = rawget(battle.player, "volatile")
        log(("  f%d %s %s turn=%s %s vol=%s ndx=%s"):format(f, tostring(screen.phase), table.concat(A:types(battle.player), "/"),
          tostring(A:turn()), tostring(battle.player), tostring(pv), tostring(pv and pv.__ndx and pv.__ndx.types and "types")))
      end
    end
    shot(kind .. "_after")
    local look = os.getenv("LOOK") or "cutin"
    if look == "cutin" then check(sawScene, kind .. ": the cut-in played") end
    check(screen.phase == "menu", kind .. ": still in the battle after the turn (" .. tostring(screen.phase) .. ")")
    pcall(after, battle, screen, mon)
    backOut()
  end

  run("mega", "CHARIZARDITE_X", nil, function(battle)
    local b = battle.player
    local id = gen == 1 and b.__ndxFormId or b.species
    check(id == "CHARIZARD_MEGA_X", "mega: Mega Charizard X (" .. tostring(id) .. ")")
  end)
  run("tera", nil, "WATER", function(battle)
    local A = nd._mech.adapter.adapter(battle, nd._mech.deps)
    local t = table.concat(A:types(battle.player), "/")
    check(t == "WATER", "tera: its type is Water (" .. t .. ")")
  end)
  run("z", "FIRIUM_Z", nil, function(battle, screen, mon)
    local g = rawget(battle, "__ndxGim")
    check(g and g.uses[0].z == true, "z: the Z-Move was used")
    local ember = mon.moves[1]
    check(ember.pp == 24, "z: Ember's PP spent (" .. tostring(ember.pp) .. ")")
  end)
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
