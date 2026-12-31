-- Driver: the newer held items on Black and White in a real window: the counter that sells them, some at work
-- in a battle with their messages, and the Summary of a holder.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_held_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5held]", ...); io.stdout:flush() end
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
  local function move(id) return (assert(Records.number(game, "move", id), id)) end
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
  p.party = { mon("SYLVEON", 60, { move("MOONBLAST"), 304, 14, move("MISTY_TERRAIN") }), mon("GRENINJA", 60), mon(143, 60) }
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
  -- the counter with the X Attack
  p.badges, p.money = {}, 999999
  for i = 1, 8 do p.badges[i] = true end
  local offer = require("src.core.game5.script.Shops").offer(game, 13)
  local first
  for i, id in ipairs(offer.items) do if id >= 1300 and not first then first = i end end
  check(first ~= nil and #offer.items - first + 1 == 56, #offer.items - first + 1 .. " held items at that counter")
  game.script = coroutine.create(function() require("src.core.game5.menu.Services").trade(game, offer) end)
  assert(coroutine.resume(game.script)); step(40); shot("00_shop")
  for _ = 1, first - 1 do press("down") end
  for page = 1, 6 do step(10); shot("00_shop_" .. page); for _ = 1, 7 do press("down") end end
  game.script, game.service = nil, nil; game:scene("field"); step(20)

  fight({ species = 143, level = 60 })
  local foe, mine = b.foe, p.party[1]
  foe.maxHp = 900; foe.hp = 900
  teach(foe, { 150, 53 })
  mine.item, foe.item = item("FAIRY_GEM"), item("KEE_BERRY")
  turn("01_gem", 1); check(mine.item == nil, "the Fairy Gem is used up")
  mine.item, foe.item = item("THROAT_SPRAY"), item("CLEAR_AMULET")
  turn("02_spray", 2); check(mine.item == nil, "so is the Throat Spray")
  foe.item = item("MIRROR_HERB")
  turn("03_herb", 3); check(foe.item == nil, "and the Mirror Herb")
  mine.item, foe.item = item("TERRAIN_EXTENDER"), item("MISTY_SEED")
  turn("04_seed", 4); check(foe.item == nil and b.ndxField.terrain.turns == 7, "and the seed, in a long terrain")
  teach(foe, { 45 })
  mine.item = item("EJECT_PACK")
  b.stages[mine][2] = 0
  turn("05_eject", 1); check(b.hero ~= mine and mine.item == nil, "the Eject Pack sends its holder back")
  b.state, b.mode, b.script, game.script = nil, nil, nil, nil
  game:scene("field"); step(20)
  mine.item = item("HEAVY_DUTY_BOOTS")
  game.script = coroutine.create(function() require("src.core.game5.menu.Summary").open(game, mine, { list = p.party, index = 1 }) end)
  assert(coroutine.resume(game.script)); step(60); shot("06_summary")
  -- Baton Pass to an Arbok that stares at an Adrenaline Orb, then back to a Great Tusk with Booster Energy
  game.script, game.service = nil, nil; game:scene("field"); step(20)
  local tusk, arbok = mon("GREAT_TUSK", 60, { 226 }), mon(24, 60, { 226 })
  arbok.ability, p.party = 22, { tusk, arbok }
  fight({ species = 143, level = 60 })
  teach(b.foe, { 150 })
  b.foe.item = item("ADRENALINE_ORB")
  turn("07_stare", 1)
  check(b.hero == arbok and b.stages[b.foe][2] == -1 and b.stages[b.foe][4] == 1 and not b.foe.item, "Intimidate, and the Adrenaline Orb")
  tusk.item = item("BOOSTER_ENERGY")
  turn("08_booster", 1)
  check(b.hero == tusk and b.stages[tusk].ndxBooster and not tusk.item, "Booster Energy")
  log("failures: " .. fails)
  love.event.quit(fails)
end
