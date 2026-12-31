-- Driver: the Black and White preview in a real window. Chespin, Greninja and Alolan Vulpix in the
-- party; a wild Chandelure and a wild Hawlucha; the party, Summary, Pokedex and Box screens; an evolution.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_probe.lua love .
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local fails = 0
  local g = love.graphics
  local function log(...) print("[gen5]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function wait(n) for _ = 1, n do coroutine.yield() end end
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
  local function press(...)
    for _, key in ipairs({ ... }) do game:press(key); step(8) end
  end

  wait(30)
  local record = game.mods and game.mods.mods.national_dex_gen3
  check(record and record.state == "loaded", "WoobleDex is loaded " .. tostring(record and record.error or ""))
  local api = game.mods.exports.national_dex_gen3
  local Identity = require("src.core.game5.Identity")
  local p = require("src.core.game5.Profile").new(game.version)
  p.name, p.stage, p.starter, p.postgame = "Hilbert", 65, 495, true
  p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
  p.nationalDex = true
  local function mon(id, level, moves)
    local m = Identity.wild(game.battle, p, api.slotOf(id) or id, level, nil, { lead = {} })
    if moves then m.moves = {}; for i, n in ipairs(moves) do m.moves[i] = { id = n, pp = game.battle:move(n).pp } end end
    require("src.core.game5.Party").register(p, m)
    return m
  end
  p.party = { mon("CHESPIN", 15, { 14, 22 }), mon("GRENINJA", 40), mon("VULPIX_ALOLA", 12), mon("CORVIKNIGHT", 40) }
  p.boxes = { [1] = { [1] = mon("SYLVEON", 20), [2] = mon("ZACIAN", 70) } }
  game.player, game.continue = p, nil
  if not game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end
  game:scene("field")
  step(30); shot("01_field")

  -- battles: Swords Dance, then Vine Whip until it is over
  local Lifecycle = require("src.core.game5.Lifecycle")
  local b = game.battle
  local function battle(name, kind, options, turns)
    game.script = coroutine.create(function() game.lastResult = game:fight(kind, options) end)
    assert(coroutine.resume(game.script))
    local n, seen = 0, 0
    while n < 9000 and not (b.mode == "commands" and game.mode == "battle") do step(8); n = n + 8 end
    check(b.mode == "commands", name .. " starts")
    for _, foe in ipairs(b.enemies or { b.foe }) do foe.moves = { { id = 150, pp = 40 } } end -- Splash
    step(40); shot(name .. "_1_start")
    for turn = 1, turns do
      if b.mode ~= "commands" then break end
      press("a"); step(20)
      if turn == 1 then shot(name .. "_2_moves") end
      b.cursor = turn == 1 and 1 or 2
      press("a"); n = 0
      while n < 4000 and b.mode ~= "commands" and game.mode == "battle" and not b.result do
        step(8); n = n + 8
        if b.mode == "target" then press("a") end
        if b.mode ~= "message" and b.mode ~= "commands" and b.mode ~= "target" then press("b") end
      end
      step(30)
      if turn <= 2 and game.mode == "battle" then shot(name .. "_3_turn" .. turn) end
    end
  end
  battle("02_wild", "wild", { species = 609, level = 20 }, 2)
  b.foe.hp = 1
  if b.mode == "commands" then
    p.party[1].exp = b.data:personal(p.party[1].id).exp[16] - 1
    press("a"); step(20); b.cursor = 2; press("a")
  end
  for i = 1, 700 do
    step(8)
    if i % 60 == 0 then shot(("03_after_%02d"):format(i / 60)) end
    if game.mode == "field" and not game.script then break end
    if game.mode == "battle" and i % 6 == 0 then press("a") end
    if game.mode ~= "battle" and game.mode ~= "field" then press("a") end
  end
  check(p.party[1].id == api.slotOf("QUILLADIN"), "Chespin evolved after the battle (" .. tostring(p.party[1].id) .. ")")
  game.script = nil

  -- the menus
  game:scene("field"); step(20)
  local function open(name, which, keys)
    press("start"); step(30)
    local ok, err = pcall(game.menuAction, game, which)
    check(ok, name .. " opens " .. tostring(err or ""))
    step(60); shot(name .. "_0")
    for i, key in ipairs(keys) do press(key); step(40); shot(name .. "_" .. i) end
    for _ = 1, 6 do press("b"); step(20) end
    if game.mode ~= "field" or game.script then game.script, game.service = nil, nil; game:scene("field"); step(20) end
  end
  open("10_party", 1, { "right", "a", "a" })
  press("start"); step(30)
  check(pcall(game.menuAction, game, 3), "the Pokedex opens"); step(60)
  for _ = 1, 92 do game:press("right"); step(8) end
  for _ = 1, 7 do
    if game.service and game.service.list and game.service.list[game.service.index] == 722 then break end
    press("down")
  end
  shot("11_dex_list"); press("a"); step(60); shot("12_dex_page")
  for _ = 1, 6 do press("b"); step(20) end
  game.script, game.service = nil, nil; game:scene("field"); step(20)
  -- a double battle
  local double
  for n = 1, 600 do
    local ok, t = pcall(b.data.trainer, b.data, n)
    if ok and t and t.format == 1 and #t.party >= 2 then double = n break end
  end
  p.party[1], p.party[2] = p.party[2], p.party[3]
  battle("20_double", "trainer", { trainerId = double, format = 1 }, 1)
  for i, own in ipairs(b.allies or {}) do b.stages[own][2], b.stages[own][5] = i, -1 end
  for i, foe in ipairs(b.enemies or {}) do b.stages[foe][3], b.stages[foe][4] = -i, 1 end
  if b.mode == "commands" then step(8); shot("20_double_9") end
  -- cries, ours and not the stand-in's
  local slot = api.slotOf("GRENINJA")
  check(game.audio:cry(slot) == true and game.audio.lastCry == game.audio.effects["ndxcry" .. slot], "Greninja cries with its own voice")
  wait(20)
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
