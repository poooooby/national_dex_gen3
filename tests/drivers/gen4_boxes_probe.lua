-- Driver: the Gen 4 beta's type badges and Stat Hints in a real HeartGold window, singles and
-- doubles. Shots in SHOT_DIR; run it as gen4_probe.lua.
return function(game)
  local dir, fails = os.getenv("SHOT_DIR") or ".", 0
  local function log(...) print("[gen4]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function wait(n) for _ = 1, n do coroutine.yield() end end
  local function shot(name)
    love.graphics.captureScreenshot(function(data)
      local f = io.open(dir .. "/" .. name .. ".png", "wb")
      if f then f:write(data:encode("png"):getString()); f:close() end
    end)
    wait(2)
  end
  local function key(k, n)
    game:keypressed(k, false, k); wait(2)
    if game.keyreleased then pcall(game.keyreleased, game, k) end
    wait(n or 12)
  end
  local function untilChoice(limit)
    for _ = 1, limit or 60 do
      if not game.battle or game.battle.phase == "choose" then break end
      key("z", 20)
    end
    wait(60)
  end
  for _ = 1, 600 do if game.title then break end; wait(1) end
  wait(30)
  local Roster = require("src.core.game4.battle.Roster")
  local function mon(species, level, moves)
    local built = Roster.mon(game.cart, { species = species, level = level, pid = species * 7, moves = moves })
    local r = { species = species, level = level, pid = species * 7, moves = {}, pp = {}, hp = built.maxHp,
      maxHp = built.maxHp, experience = built.experience }
    for i, move in ipairs(built.moves) do r.moves[i], r.pp[move.key] = move.id, move.maxPP end
    pcall(require("src.core.game4.Identity").prepare, game.cart, r)
    return r
  end
  game.title = nil
  game:newGame(0, "GOLD")
  wait(120)
  local p = game.player
  -- Swords Dance and Growl first
  p.party = { mon(558, 40, { 14, 45, 33 }), mon(562, 40, { 45, 14, 33 }) }
  local hub = require("src.core.game4.battle.Widgets").__ndxBattle
  check(hub and hub.on ~= nil, "badges and hints are on")

  game:startBattle(565, 12, function() end)
  untilChoice()
  local b = game.battle
  check(b and b.phase == "choose", "a wild battle asks for a command")
  shot("01_single")
  key("z", 40); key("z", 40)
  if b.phase == "choose" then key("z", 6) end
  local early = false
  for i = 1, 400 do
    if b.phase == "choose" then break end
    if (b.ally.stages.attack or 0) > 0 and hub.hold.read(b.ally.stages, "attack") == 0 then early = true end
    if i == 40 then shot("02_dance_playing") end
    if i % 20 == 0 then key("z", 2) else wait(2) end
  end
  check(early, "the raise waits for its animation")
  wait(60)
  check((b.ally.stages.attack or 0) == 2, "Swords Dance went through")
  b.ally.stages.speed, b.ally.stages.specialAttack, b.ally.stages.accuracy, b.ally.stages.evasion = 1, -1, -2, 1
  b.foe.stages.attack, b.foe.stages.defense, b.foe.stages.specialDefense, b.foe.stages.speed = -1, -2, 3, 1
  wait(30); shot("03_chips")

  -- doubles: a trainer's battle with two a side
  game.battle = nil
  wait(10)
  local Trainer = require("src.core.game4.battle.Trainer")
  local id
  for i = 1, 700 do
    local okD, double = pcall(Trainer.isDouble, game.cart, i)
    if okD and double and pcall(Trainer.load, game.cart, p, i) then id = i break end
  end
  log("double trainer", id)
  local ok, err = pcall(game.contest, game, "trainer", id, function() end)
  check(ok, "a double battle starts " .. tostring(err or ""))
  untilChoice(80)
  b = game.battle
  check(b and b.double and b.phase == "choose", "and asks for a command")
  shot("05_double")
  if b and b.double then
    for _, m in ipairs(b:mons()) do m.stages.attack, m.stages.speed, m.stages.evasion, m.stages.defense = 2, 1, -1, -2 end
    wait(4); shot("06_double_chips")
  end
  log(fails .. " failures")
  love.event.quit()
end
