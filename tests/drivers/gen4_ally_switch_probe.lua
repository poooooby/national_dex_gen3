-- Driver: a double battle in a real HeartGold window: Ally Switch from start to end (who stands where, whose HP
-- box), then an Eject Pack answering Intimidate before the first turn. Shots in SHOT_DIR; run it as gen4_probe.lua.
return function(game)
  local dir, fails = os.getenv("SHOT_DIR") or ".", 0
  local function log(...) print("[gen4as]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function wait(n) for _ = 1, n do coroutine.yield() end end
  local function shot(name)
    love.graphics.captureScreenshot(function(data)
      local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
      f:write(data:encode("png"):getString()); f:close()
    end)
    wait(2)
  end
  for _ = 1, 600 do if game.title then break end wait(1) end
  wait(20)
  game.title = nil
  game:newGame(0, "GOLD")
  wait(60)
  local Roster, Identity = require("src.core.game4.battle.Roster"), require("src.core.game4.Identity")
  local Trainer, List = require("src.core.game4.battle.Trainer"), require("src.core.game4.MoveList").list()
  local function mon(species, moves, item)
    local r = { species = species, level = 60, pid = species * 7, moves = moves, item = item }
    local built = Roster.mon(game.cart, r)
    r.pp, r.hp, r.maxHp, r.experience = {}, built.maxHp, built.maxHp, built.experience
    for _, move in ipairs(built.moves) do r.pp[move.key] = move.maxPP end
    pcall(Identity.prepare, game.cart, r)
    return r
  end
  local function settle(limit, name)
    local b, count = nil, 0
    for i = 1, limit do
      b = game.battle
      if b and b.phase == "choose" and b.chooseStart and not b.transition and not b.anim and not b.panel then break end
      game:keypressed("z", false, "z"); wait(2); pcall(game.keyreleased, game, "z"); wait(8)
      if name and i % 3 == 0 and count < 16 then count = count + 1; shot(("%s_%02d"):format(name, count)) end
    end
    check(b and b.phase == "choose", (name or "the battle") .. ": asks for a command")
    return b
  end
  local own
  for _, n in ipairs(List) do
    local move = require("src.core.game4.battle.Data").move(game.cart, n, {})
    if move.name == "ALLY SWITCH" or move.name == "Ally Switch" then own = n end
  end
  check(own ~= nil, "Ally Switch is " .. tostring(own))
  game.player.party = { mon(143, { own, 150 }), mon(18, { 150 }), mon(131, { 150 }) }
  for i = 1, 700 do
    local ok, double = pcall(Trainer.isDouble, game.cart, i)
    if ok and double and pcall(Trainer.load, game.cart, game.player, i) then game:contest("trainer", i, function() end) break end
  end
  local b = settle(250)
  if not (b and b.double) then check(false, "two against two") else
    local one, two = b.allies[1], b.allies[2]
    shot("1_before")
    b.actions = b.actions or {}
    for _, foe in ipairs(b.foes) do foe.moves = { foe.moves[1] } end
    -- the first command: FIGHT, the first move; the second likewise
    for _ = 1, 4 do game:keypressed("z", false, "z"); wait(3); pcall(game.keyreleased, game, "z"); wait(12) end
    shot("1_picked")
    for i = 1, 60 do
      if b.phase ~= "choose" then break end
      game:keypressed("z", false, "z"); wait(3); pcall(game.keyreleased, game, "z"); wait(12)
    end
    b = settle(200, "2_turn")
    check(b.allies[1] == two and b.allies[2] == one, "they changed places")
    wait(20); shot("3_after")
  end
  game.battle, game.dialog = nil, nil
  wait(10)
  -- mine holds the Pack; the foe that comes out has Intimidate
  local Battle = require("src.core.game4.battle.Battle")
  local Holding = require("src.core.game4.battle.Holding")
  local ids = require("src.mods.gen4.Ids").of(game.cart)
  local ready = Battle._ready
  function Battle._ready(self, ...)
    if not self.ndxSet then
      self.ndxSet = true
      Holding.give(game.cart, self, self.ally, ids:id("item", "EJECT_PACK"))
      self.foe.ability = 22
    end
    return ready(self, ...)
  end
  game:startBattle(24, 50, function() end)
  local first
  for _ = 1, 40 do wait(5); first = game.battle and game.battle.ally if first then break end end
  local count = 0
  for i = 1, 200 do
    b = game.battle
    if b.panel or b.phase == "party" or b.phase == "switch" then break end
    if b.phase == "choose" and b.chooseStart and not b.transition and not b.anim then break end
    game:keypressed("z", false, "z"); wait(2); pcall(game.keyreleased, game, "z"); wait(8)
    if i % 5 == 0 and count < 10 then count = count + 1; shot(("5_pack_%02d"):format(count)) end
  end
  wait(10); shot("6_choice")
  log("phase", b.phase, "panel", b.panel ~= nil)
  if b.panel or b.phase ~= "choose" then
    game:keypressed("down", false, "down"); wait(3); pcall(game.keyreleased, game, "down"); wait(10)
  end
  b = settle(120, "7_in")
  Battle._ready = ready
  check(b.ally ~= first, "another one is in before the first command")
  wait(20); shot("8_after")
  log("failures: " .. fails)
  love.event.quit(fails)
end
