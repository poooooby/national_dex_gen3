-- Driver: the Dynamax marks and items and the Exp. Candies on Black and White in a real window: the
-- Summary, the counter, the Bag, and a candy with its levels, moves and evolution.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_dynamax_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5dyna]", ...); io.stdout:flush() end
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
  local api, b = game.mods.exports.national_dex_gen3, game.battle
  local Records, Identity = require("src.world.game5.Records"), require("src.core.game5.Identity")
  local function item(id) return (assert(Records.number(game, "item", id), id)) end
  local p = require("src.core.game5.Profile").new(game.version)
  p.name, p.stage, p.starter, p.postgame, p.nationalDex = "Hilbert", 65, 495, true, true
  p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
  local function teach(m, list)
    m.moves = {}
    for i, n in ipairs(list) do m.moves[i] = { id = n, pp = b:move(n).pp } end
  end
  local function mon(id, level, moves)
    local m = Identity.wild(b, p, api.slotOf(id) or id, level, nil, { lead = {} })
    if moves then teach(m, moves) end
    require("src.core.game5.Party").register(p, m)
    return m
  end
  p.party = { mon(143, 60), mon(495, 14, { 33, 43, 22, 35 }), mon("SYLVEON", 60) }
  local Inventory = require("src.core.game5.Inventory")
  game.player, game.continue = p, nil
  if not game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end
  game:scene("field"); step(30)
  local function fight(options)
    game.script = coroutine.create(function() game:fight("wild", options) end)
    assert(coroutine.resume(game.script))
    local n = 0
    while n < 9000 and not (b.mode == "commands" and game.mode == "battle") do step(8); n = n + 8 end
    check(b.mode == "commands", "a battle")
  end
  -- a turn, with a picture every so often
  local function turn(name, slot)
    b.cursor = 1; press("a"); step(20)
    if b.mode ~= "moves" then check(false, name .. ": no move menu, " .. tostring(b.mode)) return end
    b.cursor = slot; press("a"); step(8)
    if b.mode == "target" then shot(name .. "_target"); press("a") end
    local n, count = 0, 0
    while n < 6000 and b.mode ~= "commands" and b.script do
      if b.mode == "party" then for i, m in ipairs(p.party) do if m.hp > 0 and m ~= b.hero then b:advance(i) break end end end
      if b.mode == "moves" or b.mode == "target" then press("a") end
      step(8); n = n + 8
      if n % 72 == 0 and count < 14 then count = count + 1; shot(("%s_%02d"):format(name, count)) end
    end
    check(b.mode == "commands" or not b.script, name .. " is over")
  end
  local Dx = game.mods.exports.national_dex_gen3.dynamax
  Dx.setLevel(p.party[1], 6) Dx.setFactor(p.party[1], true)
  local function run(fn, ...)
    game.script = coroutine.create(fn)
    local ok, err = coroutine.resume(game.script, ...)
    check(ok, "it runs " .. tostring(err or ""))
    step(60)
  end
  local function close() game.script, game.service = nil, nil; game:scene("field"); step(20) end
  local function summary(name, index)
    run(function() require("src.core.game5.menu.Summary").open(game, p.party[index], { list = p.party, index = index }) end)
    shot(name)
    return close
  end
  run(function() require("src.core.game5.menu.Summary").open(game, p.party[1], { list = p.party, index = 1 }) end)
  shot("00_summary"); press("right"); step(40); shot("00_summary_2"); press("left"); step(40)
  game:keypressed("f6"); game:keyreleased("f6"); step(20); shot("00_summary_one_screen")
  press("select"); step(20); shot("00_summary_one_screen_2")
  game:keypressed("f6"); game:keyreleased("f6"); close()
  summary("01_summary_plain", 3)()

  p.badges, p.money = {}, 999999
  for i = 1, 8 do p.badges[i] = true end
  local offer = require("src.core.game5.script.Shops").offer(game, 13)
  local first
  for i, id in ipairs(offer.items) do if id == 955 then first = i end end
  check(first ~= nil, "the counter sells the Dynamax Candy")
  run(function() require("src.core.game5.menu.Services").trade(game, offer) end)
  for _ = 1, first - 1 do press("down") end
  for i = 1, 3 do step(10); shot("02_shop_" .. i); press("down") end
  close()

  for _, id in ipairs({ "EXP_CANDY_XS", "EXP_CANDY_S", "EXP_CANDY_M", "EXP_CANDY_L", "EXP_CANDY_XL", "DYNAMAX_CANDY",
    "MAX_MUSHROOMS", "MAX_HONEY", "DYNAMAX_CRYSTAL" }) do check(Inventory.add(p, item(id), 5), "the Bag takes " .. id) end
  local Apps = require("src.core.game5.Apps")
  run(function() Apps.open(game, 2, function() end) end)
  for page = 1, 3 do
    shot("03_bag_" .. page); press("down"); press("down"); step(20); shot("03_bag_" .. page .. "b")
    press("right"); step(30)
  end
  close()

  -- used, with A pressed at every stop
  local function use(id, slot, name, done)
    run(function() Apps.useItem(game, item(id), function() end, slot) end)
    local count = 0
    shot(name .. "_00")
    for i = 1, 260 do
      if not game.script or coroutine.status(game.script) == "dead" then break end
      -- "forget a move?" no, then "give up on it?" yes, on what the game asks
      press("a"); step(16)
      if i % 3 == 0 and count < 24 then count = count + 1; shot(("%s_%02d"):format(name, count)) end
    end
    check(done(), name)
    close()
  end
  local before = p.party[2].exp
  use("EXP_CANDY_M", 2, "04_candy", function() return p.party[2].exp == before + 3000 and p.party[2].id == 496 end)
  use("DYNAMAX_CANDY", 1, "05_dynamax", function() return Dx.level(p.party[1]) == 7 end)
  use("MAX_MUSHROOMS", 1, "06_soup", function() return not Dx.hasFactor(p.party[1]) end)
  summary("07_summary_after", 1)()
  log("failures: " .. fails)
  love.event.quit(fails)
end
