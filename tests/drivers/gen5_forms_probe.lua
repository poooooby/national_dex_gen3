-- Driver: the items that change a form on Black and White in a real window: the counters, the Bag, a toggle,
-- a fusion and its end, a Memory given in the party menu, the Summary and a battle.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_forms_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5forms]", ...); io.stdout:flush() end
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
  p.party = { mon(643, 50), mon(143, 50), mon(646, 50, { 184, 549 }), mon(645, 50), mon("SILVALLY", 50, { 718, 33 }),
    mon("FURFROU", 50) }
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
  p.badges, p.money = {}, 999999
  for i = 1, 8 do p.badges[i] = true end
  for shop, want in pairs({ [15] = "REVEAL_GLASS", [13] = "FIRE_MEMORY" }) do
    local offer, first = require("src.core.game5.script.Shops").offer(game, shop), nil
    for i, id in ipairs(offer.items) do if id == item(want) then first = i end end
    check(first ~= nil, "a counter sells " .. want)
    run(function() require("src.core.game5.menu.Services").trade(game, offer) end)
    for _ = 1, (first or 1) - 1 do press("down") end
    for i = 1, 2 do step(10); shot("00_shop_" .. shop .. "_" .. i); press("down") end
    close()
  end
  for _, id in ipairs({ "REVEAL_GLASS", "DNA_SPLICERS", "GROOMING_CLIPPERS", "PRISON_BOTTLE", "PURPLE_NECTAR",
    "FIRE_MEMORY", "RUSTED_SWORD", "CAP_CASE", "COSTUME_TRUNK", "ZYGARDE_CUBE", "REINS_OF_UNITY" }) do
    check(Inventory.add(p, item(id), 2), "the Bag takes " .. id)
  end
  local Apps = require("src.core.game5.Apps")
  run(function() Apps.open(game, 2, function() end) end)
  shot("01_bag"); press("down"); press("down"); step(20); shot("01_bag_2")
  close()
  local function use(id, slot, name, done)
    run(function() Apps.useItem(game, item(id), function() end, slot) end)
    shot(name .. "_0")
    for i = 1, 40 do
      if not game.script or coroutine.status(game.script) == "dead" then break end
      press("a"); step(16)
      if i < 4 then shot(name .. "_" .. i) end
    end
    check(done(), name)
    close()
  end
  local kyurem, silvally = p.party[3], p.party[5]
  use("REVEAL_GLASS", 4, "02_glass", function() return p.party[4].id == api.slotOf("LANDORUS_THERIAN") end)
  use("DNA_SPLICERS", 3, "03_fuse", function() return kyurem.id == api.slotOf("KYUREM_WHITE") and #p.party == 5 end)
  use("GROOMING_CLIPPERS", 5, "04_trim", function() return p.party[5].id == api.slotOf("FURFROU_HEART") end)
  run(function() Apps.open(game, 1, function() end) end)
  shot("05_party"); close()
  run(function() require("src.core.game5.menu.Summary").open(game, kyurem, { list = p.party, index = 2 }) end)
  shot("06_summary"); press("right"); step(40); shot("06_summary_2"); close()
  use("DNA_SPLICERS", 2, "07_split", function() return kyurem.id == 646 and #p.party == 6 end)
  check(p.party[6].id == 643, "Reshiram is back")
  check(Inventory.hold(game.cart, p, silvally, item("FIRE_MEMORY")), "a Fire Memory for Silvally")
  check(silvally.id == api.slotOf("SILVALLY_FIRE"), "a Fire type now")
  p.party = { silvally, kyurem }
  fight({ foe = mon(143, 50) })
  shot("08_battle")
  b.cursor = 1; press("a"); step(20); shot("08_battle_moves")
  -- Zygarde at half HP, on both sides
  b.state, b.mode, b.script, game.script = nil, nil, nil, nil
  game:scene("field"); step(20)
  local z = mon("ZYGARDE", 50)
  z.moves = { { id = 150, pp = 40 } }
  p.party = { z, kyurem }
  fight({ species = api.slotOf("ZYGARDE"), level = 50 })
  b.foe.moves = { { id = 150, pp = 40 } }
  z.hp, b.foe.hp = math.floor(z.maxHp / 2) - 5, math.floor(b.foe.maxHp / 3)
  step(20); shot("09_before")
  b.cursor = 1; press("a"); step(20); press("a")
  local n = 0
  while n < 3000 and b.mode ~= "commands" do
    if b.mode == "moves" or b.mode == "target" then press("a") end
    step(24); n = n + 24
    if n % 48 == 0 and n < 1200 then shot(("09_turn_%02d"):format(n / 48)) end
  end
  shot("09_after")
  local whole = api.slotOf("ZYGARDE_COMPLETE")
  check(z.id == whole and b.foe.id == whole, "both complete themselves")
  b.cursor = 4; press("a"); n = 0
  while n < 3000 and game.mode == "battle" do step(24); n = n + 24; if b.mode == "commands" then b.cursor = 4; press("a") end end
  check(z.id == api.slotOf("ZYGARDE") and z.hp <= z.maxHp, "itself again after the battle (" .. z.id .. ")")
  log("failures: " .. fails)
  love.event.quit(fails)
end
