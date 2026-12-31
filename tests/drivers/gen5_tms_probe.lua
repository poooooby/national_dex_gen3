-- Driver: the TMs for the newer moves on Black and White in a real window: Shopping Mall Nine's counter with one
-- bought, the Bag's lines, and three used on the party.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_tms_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5tm]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function shot(name)
    game:draw()
    local both = g.newCanvas(512, game.dualScreen and 768 or 384, { dpiscale = 1 })
    g.push("all"); g.reset(); g.setCanvas(both)
    g.draw(game.canvas, 0, 0, 0, 512 / game.canvas:getWidth())
    if game.dualScreen then g.draw(game.bottom, 0, 384, 0, 512 / game.bottom:getWidth()) end
    g.pop()
    local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
    f:write(both:newImageData():encode("png"):getString()); f:close()
  end
  local function step(n) for i = 1, n do game:step(1 / 60); if i % 8 == 0 then coroutine.yield() end end end
  local function press(...) for _, key in ipairs({ ... }) do game:press(key); step(8) end end
  for _ = 1, 30 do coroutine.yield() end
  local api = game.mods.exports.national_dex_gen3
  local Identity, Inventory = require("src.core.game5.Identity"), require("src.core.game5.Inventory")
  local Records = require("src.world.game5.Records")
  local function number(id) return Records.number(game, "item", id) end
  local p = require("src.core.game5.Profile").new(game.version)
  p.name, p.stage, p.starter, p.postgame, p.nationalDex, p.money = "Hilbert", 65, 495, true, true, 90000
  p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
  for i = 1, 8 do p.badges[i] = true end
  local function mon(id, level)
    local m = Identity.wild(game.battle, p, api.slotOf(id) or number(id) or id, level, nil, { lead = {} })
    require("src.core.game5.Party").register(p, m)
    return m
  end
  p.party = { mon("NINETALES_ALOLA", 20), mon(129, 8), mon(143, 50) }
  p.party[1].moves = { p.party[1].moves[1] }
  game.player, game.continue = p, nil
  if not game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end
  game:scene("field"); step(30)

  local function run(fn)
    game.script = coroutine.create(fn)
    local ok, err = coroutine.resume(game.script)
    check(ok, "it runs " .. tostring(err or ""))
    step(40)
  end
  local names = {}
  for _, row in ipairs(assert(loadfile("mods/national_dex_gen3/data/tms.lua"))()) do names[row.move] = row.index end
  local ROUGH, PRESS = names.PLAY_ROUGH, names.BODY_PRESS

  -- the counter
  local offer = require("src.core.game5.script.Shops").offer(game, 17)
  run(function() require("src.core.game5.menu.Services").trade(game, offer) end)
  shot("01_shop")
  local at
  for i, id in ipairs(offer.items) do if id == ROUGH then at = i end end
  check(at, "the counter sells Play Rough")
  for _ = 1, (at or 1) - 1 do press("down") end
  step(20); shot("02_shop_rough")
  press("a"); step(60); shot("03_sure")
  for _ = 1, 60 do
    if Inventory.count(p, ROUGH) > 0 then break end
    if game.service.stage == "amount" or game.service.asked then press("a") end
    step(8)
  end
  step(120); shot("04_bought")
  check(Inventory.count(p, ROUGH) == 1, "one bought")
  for _ = 1, 40 do if not (game.service and game.service.stage) or game.service.stage == "list" then break end press("a"); step(20) end
  step(20); shot("05_shop_after")
  for _ = 1, 6 do press("b"); step(20) end
  game.script, game.service = nil, nil; game:scene("field"); step(20)

  -- the Bag
  for _, id in ipairs({ 328, 420, 620, names.FIRE_FANG, names.HEX, names.STORED_POWER, PRESS }) do Inventory.add(p, id, 1) end
  run(function() require("src.core.game5.Apps").open(game, 2, function() end) end)
  step(60)
  local function choose(id)
    for i, other in ipairs(game.items) do if other == id then game.cursor = i end end
    step(20)
  end
  choose(620); shot("06_bag_own")
  choose(ROUGH); shot("07_bag_rough")
  choose(PRESS); shot("08_bag_press")
  choose(names.STORED_POWER); shot("09_bag_power")
  for _ = 1, 6 do press("b"); step(20) end
  game.script, game.service = nil, nil; game:scene("field"); step(20)

  -- used on the party
  local function knows(slot, id)
    for _, m in ipairs(p.party[slot].moves) do if m.id == Records.number(game, "move", id) then return true end end
    return false
  end
  local function use(id, slot, name, done)
    run(function() require("src.core.game5.Apps").useItem(game, id, function() end) end)
    step(40); shot(name .. "_1_whom")
    for _ = 2, slot do press("down"); step(10) end
    for i = 1, 40 do
      -- (the new move is under the cursor of the screen that asks which to forget)
      if i == 2 and #p.party[slot].moves == 4 then press("up") end
      press("a"); step(24)
      if i % 3 == 1 and i < 20 then shot(("%s_%02d"):format(name, i)) end
      if done() and i > 4 or not game.script then break end
    end
    step(60); shot(name .. "_9_after")
    game.script, game.service = nil, nil; game:scene("field"); step(20)
  end
  use(ROUGH, 1, "10_rough", function() return knows(1, "PLAY_ROUGH") end)
  check(knows(1, "PLAY_ROUGH"), "Alolan Ninetales learned Play Rough")
  check(Inventory.count(p, ROUGH) == 1, "and the TM is still there")
  use(PRESS, 3, "11_press", function() return knows(3, "BODY_PRESS") end)
  check(knows(3, "BODY_PRESS"), "Snorlax learned Body Press in place of a move")
  use(PRESS, 2, "12_magikarp", function() return false end)
  check(not knows(2, "BODY_PRESS"), "Magikarp can't")
  log("failures: " .. fails)
  love.event.quit(fails)
end
