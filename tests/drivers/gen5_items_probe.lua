-- Driver: the evolution items on Black and White in a real window: Driftveil's counter with one bought, the
-- Bag, an Ice Stone on Alolan Vulpix through the Bag's own steps, and a held Sachet with the Linking Cord.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_items_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5items]", ...); io.stdout:flush() end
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
  p.party = { mon("VULPIX_ALOLA", 20), mon("SPRITZEE", 30) }
  game.player, game.continue = p, nil
  if not game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end
  game:scene("field"); step(30)

  local function run(fn)
    game.script = coroutine.create(fn)
    local ok, err = coroutine.resume(game.script)
    check(ok, "it runs " .. tostring(err or ""))
    step(40)
  end
  -- the counter
  local ICE, SACHET, CORD = number("ICE_STONE"), number("SACHET"), number("LINKING_CORD")
  local offer = require("src.core.game5.script.Shops").offer(game, 15)
  run(function() require("src.core.game5.menu.Services").trade(game, offer) end)
  local at
  for i, id in ipairs(offer.items) do if id == ICE then at = i end end
  check(at, "the counter sells the Ice Stone")
  for _ = 1, (at or 1) - 1 do press("down") end
  step(20); shot("01_shop")
  press("a"); step(60); shot("02_amount")
  for _ = 1, 60 do
    if Inventory.count(p, ICE) > 0 then break end
    if game.service.stage == "amount" or game.service.asked then press("a") end
    step(8)
  end
  step(120); shot("03_bought")
  check(Inventory.count(p, ICE) == 1, "one bought")
  for i = 1, 40 do if not (game.service and game.service.stage) or game.service.stage == "list" then break end press("a"); step(20) end
  for page = 1, 3 do for _ = 1, 7 do press("down") end step(10); shot("04_shop_page" .. page) end
  for _ = 1, 6 do press("b"); step(20) end
  game.script, game.service = nil, nil; game:scene("field"); step(20)

  -- every picture, in a sheet: through the game's own reader
  do
    local sheet = g.newCanvas(8 * 34, 4 * 34, { dpiscale = 1 })
    local list, drawn = Inventory.list, 0
    g.push("all"); g.reset(); g.setCanvas(sheet); g.clear(0.8, 0.85, 0.9, 1)
    for _, id in ipairs(offer.items) do
      if id > 626 then
        local tile, palette = Inventory.icon(game.cart, id)
        check(tile >= 0x2000, "a picture of its own for " .. id)
        local image = require("src.core.game4.UiArt").tiles(game.cart, "a/0/2/5", tile, palette, 4, 4)
        g.setColor(1, 1, 1); g.draw(image, drawn % 8 * 34, math.floor(drawn / 8) * 34)
        drawn = drawn + 1
      end
    end
    g.pop()
    local f = assert(io.open(dir .. "/05_pictures.png", "wb"))
    f:write(sheet:newImageData():encode("png"):getString()); f:close()
  end

  -- the Bag, and the stone through it
  Inventory.add(p, SACHET, 1); Inventory.add(p, CORD, 1); Inventory.add(p, 80, 1)
  Inventory.hold(game.cart, p, 2, SACHET)
  run(function() require("src.core.game5.Apps").open(game, 2, function() end) end)
  step(60); shot("06_bag")
  press("down"); step(30); shot("07_bag_next")
  for _ = 1, 6 do press("b"); step(20) end
  game.script, game.service = nil, nil; game:scene("field"); step(20)
  local function use(id, slot, name)
    local before = p.party[slot].id
    run(function() require("src.core.game5.Apps").useItem(game, id, function() end) end)
    step(40); shot(name .. "_1_whom")
    for _ = 2, slot do press("down"); step(10) end
    press("a")
    for i = 1, 400 do
      step(8)
      if i == 45 or i == 90 then shot(name .. "_" .. i) end
      if i % 8 == 0 then press("a") end
      if p.party[slot].id ~= before and game.mode == "field" and coroutine.status(game.script or coroutine.create(function() end)) == "dead" then break end
      if not game.script then break end
    end
    step(40); shot(name .. "_9_after")
    game.script, game.service = nil, nil; game:scene("field"); step(20)
  end
  use(ICE, 1, "08_ice")
  check(p.party[1].id == api.slotOf("NINETALES_ALOLA"), "Alolan Vulpix evolved by the Ice Stone")
  check(Inventory.count(p, ICE) == 0, "which is spent")
  use(CORD, 2, "09_cord")
  check(p.party[2].id == api.slotOf("AROMATISSE"), "Spritzee evolved by the cord")
  check(not p.party[2].item, "with the Sachet spent")
  log("failures: " .. fails)
  love.event.quit(fails)
end
