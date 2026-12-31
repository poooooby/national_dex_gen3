-- Driver: HeartGold or Black in a real window: the newer moves' own animations (src/gen4/ess_anims.lua). A sheet of
-- six moments a move, yours in one row and the foe's in the next, then every move once, drawn to its end.
-- PROBE_WIN=WxH: the window's size, and a picture of the window for each move (what WoobleView's Fill Screen shows).
-- MOVES=ID,ID: which on the sheets (else a few of each kind). ALL=0: without the last part. DOUBLE=1: two against two.
--   SHOT_DIR=<dir> POKEPORT_VERSION=heartgold|black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/ds_ess_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local FIVE = game.version == "black" or game.version == "white"
  local function log(...) print("[dsess]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function yield(n) for _ = 1, n do coroutine.yield() end end
  yield(40)
  local ww, wh = (os.getenv("PROBE_WIN") or ""):match("^(%d+)x(%d+)$")
  if ww then love.window.setMode(tonumber(ww), tonumber(wh), { resizable = true, vsync = 0 }); game.dualScreen = false; yield(20) end
  local W, H, SHOTS = 256, 192, 6
  local list = {}
  for id in (os.getenv("MOVES") or "MOONBLAST,PLAY_ROUGH,WAVE_CRASH,CEASELESS_EDGE,MAKE_IT_RAIN,GIGATON_HAMMER,VICTORY_DANCE,DRAGON_ASCENT,PSYBLADE"):gmatch("[%w_]+") do list[#list + 1] = id end
  local E, play, draw, b, one, two
  if FIVE then
    local Identity, Scene = require("src.core.game5.Identity"), require("src.core.game5.battle.MoveScene")
    E = Scene.__ndxEss.on
    b = game.battle
    local p = require("src.core.game5.Profile").new(game.version)
    p.name, p.stage, p.starter, p.postgame, p.nationalDex = "Hilbert", 65, 495, true, true
    p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
    p.party = { Identity.wild(b, p, 6, 60, nil, { lead = {} }), Identity.wild(b, p, 143, 60, nil, { lead = {} }) }
    game.player, game.continue = p, nil
    game:scene("field")
    for i = 1, 30 do game:step(1 / 60) end
    game.script = coroutine.create(function() 
      if not os.getenv("DOUBLE") then return game:fight("wild", { species = 143, level = 40 }) end
      for n = 1, 600 do
        local ok, t = pcall(b.data.trainer, b.data, n)
        if ok and t and t.format == 1 and #t.party >= 2 then return game:fight("trainer", { trainerId = n, format = 1 }) end
      end
    end)
    assert(coroutine.resume(game.script))
    for n = 1, 9000 do game:step(1 / 60); if n % 40 == 0 then yield(1) end if b.mode == "commands" and game.mode == "battle" then break end end
    check(b.mode == "commands", "a battle")
    one, two = b.hero, b.foe
    if os.getenv("DOUBLE") then one, two = b.allies[2], b.enemies[1] end
    local step = game.step
    game.step = function() end -- (time is the driver's)
    function play(number, from, to)
      local e = { kind = "hit", source = from, target = to, old = to.hp, move = setmetatable({ id = number }, { __index = b:move(number) }) }
      e.scene = Scene.open(b, e)
      b.effect, b.mode, b.message = e, "message", ""
      local scene = e.scene
      return scene and scene.ndx and scene.length / 60, function(t) b.elapsed = t end, function() return scene.ndx.st end
    end
    function draw() game:draw() return game.canvas end
  else
    local Show, View = require("src.core.game4.battle.anim.Show"), require("src.core.game4.battle.View")
    E = Show.__ndxEss.on
    local Roster, Identity = require("src.core.game4.battle.Roster"), require("src.core.game4.Identity")
    local function mon(n)
      local r = { species = n, level = 60, pid = 5 }
      local built = Roster.mon(game.cart, r)
      r.moves, r.pp, r.hp, r.maxHp, r.experience = {}, {}, built.maxHp, built.maxHp, built.experience
      for i, move in ipairs(built.moves) do r.moves[i], r.pp[move.key] = move.id, move.maxPP end
      pcall(Identity.prepare, game.cart, r)
      return r
    end
    for _ = 1, 600 do if game.title then break end yield(1) end
    game.title = nil
    game:newGame(0, "GOLD"); yield(60)
    game.player.party = { mon(6), mon(143) }
    if os.getenv("DOUBLE") then
      local Trainer = require("src.core.game4.battle.Trainer")
      for i = 1, 700 do
        local ok, double = pcall(Trainer.isDouble, game.cart, i)
        if ok and double and pcall(Trainer.load, game.cart, game.player, i) then game:contest("trainer", i, function() end) break end
      end
    else game:startBattle(143, 40, function() end) end
    for _ = 1, 250 do
      b = game.battle
      if b and b.phase == "choose" and b.chooseStart and not b.transition and not b.anim and not b.panel then break end
      game:keypressed("z", false, "z"); yield(2); pcall(game.keyreleased, game, "z"); yield(10)
    end
    check(b and b.phase == "choose", "a battle")
    one, two = b.ally, b.foe
    if os.getenv("DOUBLE") then one, two = b.allies[2], b.foes[1] end
    local MoveList = require("src.core.game4.MoveList")
    function play(number, from, to)
      local move = require("src.core.game4.battle.Data").move(game.cart, number, {})
      local show = Show.new(b, from, to, move, 10)
      if not (show and show.ndx) then return nil end
      show.at = 0
      b.anim = { kind = "move", mon = from, target = to, shows = { show }, sounds = {}, bars = {}, dolls = {}, clouds = {}, frame = 0, length = 1e9 }
      return show.length / 30, function(t) b.anim.frame = t * 30 end, function() return show.st end
    end
    local canvas = g.newCanvas(W * 2, H * 2, { dpiscale = 1 })
    game.ndxFreeze = true
    function draw()
      g.push("all"); g.reset(); g.setCanvas({ canvas, stencil = true })
      local ok, err = pcall(View.top or View.draw, b)
      g.pop()
      if not ok then error(err, 0) end
      return canvas
    end
  end
  local numbers = {}
  for n, name in pairs(E.names) do numbers[name] = n end
  local Core = E.Core
  local broken = {}
  local function frames(id, from, to, paint)
    local number = assert(numbers[id], id)
    local length, at, st = play(number, from, to)
    if not length then broken[#broken + 1] = id .. " (keeps the borrowed one)" return end
    for i = 1, SHOTS do
      at((i - 0.4) / SHOTS * length)
      local canvas = draw()
      if paint then paint(i, canvas) end
    end
    if ww and paint then
      at(0.45 * length); yield(2)
      g.captureScreenshot(function(data)
        local f = assert(io.open(("%s/wide_%s_%d.png"):format(dir, id, from == one and 1 or 2), "wb"))
        f:write(data:encode("png"):getString()); f:close()
      end)
      yield(2)
    end
    if E.warned then broken[#broken + 1] = id; E.warned = nil end
    return length, st()
  end
  for page = 1, math.ceil(#list / 5) do
    local sheet = g.newCanvas(W * SHOTS, H * 10, { dpiscale = 1 })
    for k = 1, 5 do
      local id = list[(page - 1) * 5 + k]
      if id then
        for side = 1, 2 do
          local ok, length = pcall(frames, id, side == 1 and one or two, side == 1 and two or one, function(i, canvas)
            g.push("all"); g.reset(); g.setCanvas(sheet)
            g.draw(canvas, (i - 1) * W, ((k - 1) * 2 + side - 1) * H, 0, W / canvas:getWidth())
            g.print(id, 4, ((k - 1) * 2 + side - 1) * H + 2)
            g.pop()
          end)
          check(ok and length, id .. (side == 1 and " of yours" or " of the foe's") .. (ok and length and (" %.1f s"):format(length) or " " .. tostring(length)))
          yield(1)
        end
      end
    end
    local f = assert(io.open(("%s/sheet_%d.png"):format(dir, page), "wb"))
    f:write(sheet:newImageData():encode("png"):getString()); f:close()
  end
  if os.getenv("ALL") ~= "0" then
    local all, worst, slow = {}, 0, ""
    for id in pairs(numbers) do all[#all + 1] = id end
    table.sort(all)
    collectgarbage(); collectgarbage()
    local before = collectgarbage("count")
    for i, id in ipairs(all) do
      local start = love.timer.getTime()
      local ok, err = pcall(frames, id, i % 2 == 0 and one or two, i % 2 == 0 and two or one)
      if not ok then broken[#broken + 1] = id .. ": " .. tostring(err) end
      local took = (love.timer.getTime() - start) / SHOTS * 1000
      if took > worst then worst, slow = took, id end
      if i % 10 == 0 then yield(1) end
    end
    log(("%d moves, the slowest %.1f ms a picture (%s)"):format(#all, worst, slow))
    check(#broken == 0, "all of them draw: " .. table.concat(broken, "; "):sub(1, 900))
  end
  log("failures: " .. fails)
  love.event.quit(fails)
end
