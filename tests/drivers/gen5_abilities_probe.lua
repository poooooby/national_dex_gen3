-- Driver: the newer abilities on Black and White in a real window: name and words on the Summary, and one that
-- does something as it comes out.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_abilities_probe.lua love .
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
  p.party = {}
  for i, id in ipairs({ "TINKATON", "GHOLDENGO", "TOXTRICITY", "ORBEETLE", "KOMMO_O", "INDEEDEE" }) do p.party[i] = mon(id, 60) end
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
  local function run(fn, ...)
    game.script = coroutine.create(fn)
    local ok, err = coroutine.resume(game.script, ...)
    check(ok, "it runs " .. tostring(err or ""))
    step(60)
  end
  -- the Summary's page of stats, where the ability and its words stand
  for i = 1, #p.party do
    run(function() require("src.core.game5.menu.Summary").open(game, p.party[i], { list = p.party, index = i }) end)
    press("right"); step(40); shot(("0%d_summary"):format(i))
    game.script, game.service = nil, nil; game:scene("field"); step(20)
  end
  p.party[1], p.party[6] = p.party[6], p.party[1]
  fight({ species = 143, level = 40 })
  shot("10_out")
  turn("11_turn", 1)
  log(fails .. " failures")
  love.event.quit(0)
end
