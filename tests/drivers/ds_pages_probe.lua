-- Driver: HeartGold or Black in a real window: our forms on the Pokedex's FORMS page, the Type Hint while a move is
-- picked, and the WOOBLEDEX row under OPTIONS.
--   SHOT_DIR=<dir> POKEPORT_VERSION=heartgold|black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/ds_pages_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local FIVE = game.version == "black" or game.version == "white"
  local function log(...) print("[dspages]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function yield(n) for _ = 1, n do coroutine.yield() end end
  yield(40)
  local wait, key, shot
  if FIVE then
    function wait(n) for i = 1, n do game:step(1 / 60); if i % 8 == 0 then coroutine.yield() end end end
    function key(k, n) game:press(({ z = "a", x = "b" })[k] or k); wait(n or 12) end
    function shot(name)
      game:draw()
      local both = g.newCanvas(512, 768, { dpiscale = 1 })
      g.push("all"); g.reset(); g.setCanvas(both)
      g.draw(game.canvas, 0, 0, 0, 512 / game.canvas:getWidth())
      if game.dualScreen then g.draw(game.bottom, 0, 384, 0, 512 / game.bottom:getWidth()) end
      g.pop()
      local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
      f:write(both:newImageData():encode("png"):getString()); f:close()
    end
  else
    wait = yield
    function key(k, n)
      game:keypressed(k, false, k); yield(2)
      if game.keyreleased then pcall(game.keyreleased, game, k) end
      yield(n or 12)
    end
    function shot(name)
      g.captureScreenshot(function(data)
        local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
        f:write(data:encode("png"):getString()); f:close()
      end)
      yield(2)
    end
  end
  local SHOWN = { { 6, "charizard" }, { 479, "rotom" }, { 25, "pikachu" } }
  if not game.dualScreen then game:keypressed("f6"); pcall(game.keyreleased, game, "f6") end
  if FIVE then
    local p = require("src.core.game5.Profile").new(game.version)
    p.name, p.stage, p.starter, p.postgame, p.nationalDex, p.dexUpgrade = "Hilbert", 65, 495, true, true, true
    p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
    local Identity, Party = require("src.core.game5.Identity"), require("src.core.game5.Party")
    local function mon(id, moves)
      local m = Identity.wild(game.battle, p, id, 50, nil, { lead = {} })
      m.moves = {}
      for i, n in ipairs(moves) do m.moves[i] = { id = n, pp = game.battle:move(n).pp } end
      Party.register(p, m)
      return m
    end
    p.party = { mon(6, { 57, 85, 89, 33 }) }
    for _, row in ipairs(SHOWN) do mon(row[1], { 33 }) end
    game.player, game.continue = p, nil
    game:scene("field"); wait(30)
    for _, row in ipairs(SHOWN) do
      p.dexLast = row[1]
      game.script = coroutine.create(function() require("src.core.game5.Dex").open(game, 5) end)
      check(coroutine.resume(game.script), "the Pokedex opens")
      wait(60)
      for i = 1, 4 do shot("1_" .. row[2] .. "_" .. i); key("l", 50) end
      key("z", 50); shot("1_" .. row[2] .. "_two")
      check((p.dexShown[tostring(row[1])] or { form = 0 }).form < 100000, "the save keeps none of ours")
      game.script, game.service = nil, nil; game:scene("field"); wait(20)
    end
    game.script = coroutine.create(function() game:fight("wild", { species = 130, level = 40 }) end)
    assert(coroutine.resume(game.script))
    local b, n = game.battle, 0
    while n < 9000 and b.mode ~= "commands" do wait(8); n = n + 8 end
    b.cursor = 1; key("z", 20); shot("2_hint")
    game.script, b.script, b.mode, b.state = nil, nil, nil, nil
  else
    local Roster, Identity = require("src.core.game4.battle.Roster"), require("src.core.game4.Identity")
    game.title = nil
    game:newGame(0, "GOLD"); wait(120)
    local p = game.player
    local moves = { 57, 85, 89, 33 }
    local built = Roster.mon(game.cart, { species = 6, level = 50, pid = 42, moves = moves })
    local r = { species = 6, level = 50, pid = 42, moves = moves, pp = {}, hp = built.maxHp, maxHp = built.maxHp, experience = built.experience }
    for _, m in ipairs(built.moves) do r.pp[m.key] = m.maxPP end
    pcall(Identity.prepare, game.cart, r)
    p.party, p.nationalDex, p.dex, p.shoes, p.bag = { r }, true, true, true, true
    for _, row in ipairs(SHOWN) do p.seen[tostring(row[1])], p.caught[tostring(row[1])] = true, true end
    game:startBattle(130, 40, function() end)
    for _ = 1, 400 do
      if game.battle and game.battle.phase == "choose" then break end
      key("z", 8)
    end
    wait(40); key("z", 60)
    if game.battle.menu ~= "moves" then key("z", 60) end
    shot("2_hint")
    game.battle = nil
    while game.dialog do key("z", 10) end
    local Menu = require("src.core.game4.FieldMenu")
    for _, row in ipairs(SHOWN) do
      require("src.core.game4.Dex").resume = { player = p, national = true, species = row[1] }
      game.menu = Menu.new(game)
      check(pcall(game.menu.choose, game.menu, game, 1), "the Pokedex opens")
      wait(150)
      -- the cover, the list, then the page's tabs: Area, Size, Forms
      key("z", 90); key("z", 90); key("right", 50); key("right", 50); shot("1_" .. row[2] .. "_a")
      for i = 1, 3 do key("down", 50); shot("1_" .. row[2] .. "_" .. i) end
      key("z", 80); shot("1_" .. row[2] .. "_two")
      game.menu = nil; wait(20)
    end
    game.menu = Menu.new(game)
    pcall(game.menu.choose, game.menu, game, 7); wait(60)
    local page = game.menu.recomp and game.menu.recomp:top()
    for i, item in ipairs(page and page.view or {}) do if item.label == "WOOBLEDEX" then page.index = i end end
    shot("3_options"); key("z", 40); shot("3_settings")
  end
  log("failures: " .. fails)
  love.event.quit(fails)
end
