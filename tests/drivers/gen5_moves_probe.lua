-- Driver: the newer moves on Black and White in a real window: the longest names on the buttons, a few turns
-- with their animations, single and double, the Summary's page of moves, and learning one at a level.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_moves_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5moves]", ...); io.stdout:flush() end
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
  local small = require("src.core.game5.Font").new(game.cart, 2)
  local ids, long = {}, {}
  for n = 560, 1000 do
    local id = Records.name(game, "move", n)
    if id then ids[id] = n; long[#long + 1] = n end
  end
  table.sort(long, function(a, c) return small:width(b:move(a).name) > small:width(b:move(c).name) end)
  check(#long == 277, #long .. " moves (243, and 34 Z-Moves)")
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
  p.party = { mon("SYLVEON", 60, { long[1], long[2], long[3], long[4] }), mon("GRENINJA", 60), mon(143, 60) }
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
  fight({ species = 143, level = 60 })
  teach(b.foe, { ids.SPIKY_SHIELD, 33 })
  for page = 1, 3 do
    teach(p.party[1], { long[page * 4 - 3], long[page * 4 - 2], long[page * 4 - 1], long[page * 4] })
    press("a"); step(20); shot("01_names_" .. page)
    if page == 1 then game:keypressed("f6"); game:keyreleased("f6"); step(20); shot("01_names_one_screen"); game:keypressed("f6"); game:keyreleased("f6"); step(20) end
    press("b"); step(20)
  end
  teach(b.foe, { 150 })
  teach(p.party[1], { ids.MOONBLAST, ids.MISTY_TERRAIN, ids.KINGS_SHIELD, ids.FLIP_TURN })
  local hp = b.foe.hp
  turn("02_moonblast", 1); check(b.foe.hp < hp, "Moonblast hurts")
  turn("03_terrain", 2); check(b.ndxField.terrain ~= nil, "Misty Terrain is up")
  turn("04_shield", 3)
  turn("05_flip_turn", 4); check(b.hero ~= p.party[1], "Flip Turn changes places")
  b.state, b.mode, b.script, game.script = nil, nil, nil, nil
  game:scene("field"); step(20)
  -- learning one: Sylveon's own list
  local id, level
  for _, row in ipairs(b.data:personal(p.party[1].id).learn) do if row.id > 559 and row.level > 5 then id, level = row.id, row.level end end
  check(id ~= nil, "Sylveon learns " .. tostring(id and b:move(id).name) .. " at " .. tostring(level))
  local function open(name, fn, keys)
    game.script = coroutine.create(fn)
    local ok, err = coroutine.resume(game.script)
    check(ok, name .. " opens " .. tostring(err or ""))
    step(60); shot(name .. "_0")
    for i, key in ipairs(keys) do press(key); step(40); shot(name .. "_" .. i) end
    game.script, game.service = nil, nil; game:scene("field"); step(20)
  end
  open("06_summary", function() require("src.core.game5.menu.Summary").open(game, p.party[1], { list = p.party, index = 1 }) end, { "right", "right", "a", "down" })
  log("failures: " .. fails)
  love.event.quit(fails)
end
