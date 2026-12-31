-- Driver: the Fairy type on Black and White in a real window: the move buttons on one and two screens, a hit
-- on a Dragon, the Summary, the Boxes and the Pokedex.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_fairy_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5fairy]", ...); io.stdout:flush() end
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
  local Identity = require("src.core.game5.Identity")
  local p = require("src.core.game5.Profile").new(game.version)
  p.name, p.stage, p.starter, p.postgame, p.nationalDex = "Hilbert", 65, 495, true, true
  p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
  local function mon(id, level, moves)
    local m = Identity.wild(game.battle, p, api.slotOf(id) or id, level, nil, { lead = {} })
    if moves then m.moves = {}; for i, n in ipairs(moves) do m.moves[i] = { id = n, pp = game.battle:move(n).pp } end end
    require("src.core.game5.Party").register(p, m)
    return m
  end
  -- Charm, Dragon Claw, Moonlight, Psychic
  p.party = { mon("SYLVEON", 50, { 204, 337, 236, 94 }), mon(36, 30), mon("NINETALES_ALOLA", 40) }
  p.boxes = { [1] = { [1] = mon("GRIMMSNARL", 50), [2] = mon(282, 40) } }
  game.player, game.continue = p, nil
  if not game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end
  game:scene("field"); step(30)
  local b = game.battle
  game.script = coroutine.create(function() game:fight("wild", { species = 612, level = 40 }) end)
  assert(coroutine.resume(game.script))
  local n = 0
  while n < 9000 and not (b.mode == "commands" and game.mode == "battle") do step(8); n = n + 8 end
  check(b.mode == "commands", "a battle with Haxorus")
  b.foe.moves = { { id = 337, pp = 15 } } -- Dragon Claw, which does nothing to Sylveon
  step(40); press("a"); step(20); shot("01_moves_two_screens")
  game:keypressed("f6"); game:keyreleased("f6"); step(20); shot("02_moves_one_screen")
  game:keypressed("f6"); game:keyreleased("f6"); step(20)
  local hp = p.party[1].hp
  b.cursor = 1; press("a"); n = 0
  while n < 4000 and b.mode ~= "commands" do step(8); n = n + 8; if n % 240 == 0 then shot(("03_turn_%02d"):format(n / 240)) end end
  check(p.party[1].hp == hp, "Dragon Claw does nothing to Sylveon")
  b.state, b.mode, game.script = nil, nil, nil
  game:scene("field"); step(20)
  local function open(name, fn, keys)
    game.script = coroutine.create(fn)
    local ok, err = coroutine.resume(game.script)
    check(ok, name .. " opens " .. tostring(err or ""))
    step(60); shot(name .. "_0")
    for i, key in ipairs(keys) do press(key); step(40); shot(name .. "_" .. i) end
    game.script, game.service = nil, nil; game:scene("field"); step(20)
  end
  open("04_summary", function() require("src.core.game5.menu.Summary").open(game, p.party[1], { list = p.party, index = 1 }) end, { "right", "right" })
  open("05_boxes", function() require("src.core.game5.menu.Boxes").open(game, "items") end, { "a", "down", "b" })
  open("06_dex", function() require("src.core.game5.Dex").open(game) end, { "a", "a" })
  -- the search's list of types, down to its end
  p.dexUpgrade = true
  game.script = coroutine.create(function() require("src.core.game5.Dex").open(game) end)
  assert(coroutine.resume(game.script)); step(60)
  local Search = require("src.core.game5.menu.DexSearch")
  for _, key in ipairs({ "select", "start", "x", "y" }) do
    if game.dex and game.dex.page == "main" then break end
    press(key); step(60)
  end
  check(game.dex and game.dex.page == "main", "the search opens")
  if game.dex and game.dex.page == "main" then
    game.dex.row = 3; press("a"); step(40)
    for _ = 1, 17 do press("down"); step(12) end
    shot("07_search_types"); press("a"); step(20); shot("07_search_picked")
    check(game.dex.filters.type1 == 17, "Fairy is picked")
    press("b"); step(40); shot("07_search_main")
    Search.press(game, "start"); step(420); shot("07_search_found")
  end
  log("failures: " .. fails)
  love.event.quit(fails)
end
