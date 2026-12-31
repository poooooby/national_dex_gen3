-- Driver: HeartGold or Black in a real window: the Bigger PC. Every Box is filled, the PC goes to the last ones, and
-- the adventure is saved and read back.
--   SHOT_DIR=<dir> POKEPORT_VERSION=heartgold|black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/ds_boxes_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local FIVE = game.version == "black" or game.version == "white"
  local function log(...) print("[dsboxes]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function yield(n) for _ = 1, n do coroutine.yield() end end
  yield(40)
  local X = game.mods.exports.national_dex_gen3
  local wait, key, shot
  if not game.dualScreen then game:keypressed("f6"); pcall(game.keyreleased, game, "f6") end
  if FIVE then
    function wait(n) for i = 1, n do game:step(1 / 60); if i % 8 == 0 then coroutine.yield() end end end
    function key(k, n) game:press(({ z = "a", x = "b" })[k] or k); wait(n or 16) end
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
    function key(k, n) game:keypressed(k, false, k); yield(2); if game.keyreleased then pcall(game.keyreleased, game, k) end; yield(n or 16) end
    function shot(name)
      g.captureScreenshot(function(data)
        local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
        f:write(data:encode("png"):getString()); f:close()
      end)
      yield(2)
    end
  end
  local p, ALL = nil, X.boxes.count()
  if FIVE then
    p = require("src.core.game5.Profile").new(game.version)
    p.name, p.stage, p.starter, p.postgame, p.nationalDex = "Hilbert", 65, 495, true, true
    p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
    local Identity, Party = require("src.core.game5.Identity"), require("src.core.game5.Party")
    local function mon(id)
      local m = Identity.wild(game.battle, p, id, 50, nil, { lead = {} })
      Party.register(p, m)
      return m
    end
    p.party = { mon(495) }
    game.player, game.continue = p, nil
    game:scene("field"); wait(30)
    local start = love.timer.getTime()
    X.boxes.open()
    for box = 1, ALL do
      p.boxes[box] = {}
      for slot = 1, 30 do p.boxes[box][slot] = mon((box * 30 + slot) % 649 + 1) end
      if box % 8 == 0 then coroutine.yield() end
    end
    X.boxes.close()
    log(("filled in %.1f s"):format(love.timer.getTime() - start))
    game.script = coroutine.create(function() require("src.core.game5.menu.Boxes").open(game, "move") end)
    assert(coroutine.resume(game.script)); wait(40); shot("1_first")
    key("up"); key("left", 40); shot("2_last")
    key("left", 40); key("z", 40); shot("3_menu"); key("z", 40); shot("4_list")
    key("up", 30); key("up", 30); shot("5_list_up")
    game.script, game.service = nil, nil; X.boxes.close(); game:scene("field"); wait(20)
    start = love.timer.getTime()
    local last = p.modData.national_dex_gen3.boxes.mons[tostring(ALL)]["30"].id
    local saved, why = require("src.core.game5.Lifecycle").write(game)
    check(saved, ("it saves with %d Pokémon (%.1f s) %s"):format(ALL * 30, love.timer.getTime() - start, tostring(why or "")))
    local again, _, _, err = require("src.core.game5.Persistence").read(game)
    check(again, "and is read back " .. tostring(err or ""))
    if again then game.player = again; X.boxes.open()
      check(again.boxes[ALL] and again.boxes[ALL][30] and again.boxes[ALL][30].id == last, "the last one is there")
    end
  else
    game.title = nil
    game:newGame(0, "GOLD"); wait(120)
    p = game.player
    local Roster, Identity = require("src.core.game4.battle.Roster"), require("src.core.game4.Identity")
    local function record(n)
      local built = Roster.mon(game.cart, { species = n, level = 50, pid = n * 7 + 3 })
      local r = { species = n, level = 50, pid = n * 7 + 3, experience = built.experience, moves = {}, pp = {} }
      for i, m in ipairs(built.moves) do r.moves[i], r.pp[m.key] = m.id, m.maxPP end
      r.hp, r.maxHp = built.maxHp, built.maxHp
      pcall(Identity.prepare, game.cart, r)
      return r
    end
    local start = love.timer.getTime()
    p.party = { record(155) }
    Roster.prepare(game.cart, p)
    local built = Roster.mon(game.cart, p.party[1])
    p.party[1].hp, p.party[1].maxHp = built.maxHp, built.maxHp
    for _, m in ipairs(built.moves) do p.party[1].pp[m.key] = m.maxPP end
    X.boxes.open()
    for n = 1, ALL * 30 do
      local r = record((n - 1) % 493 + 1)
      r.pcSlot = n
      p.box[n] = r
      if n % 60 == 0 then yield(1) end
    end
    X.boxes.close()
    log(("filled in %.1f s"):format(love.timer.getTime() - start))
    while game.dialog do key("z", 10) end
    game.pc = require("src.core.game4.field.PC").new(game, function() game.pc = nil end, 2)
    local pc = game.pc
    wait(100); shot("1_first")
    key("up", 30); key("left", 60); shot("2_last")
    check(pc.store.active == ALL - 1, "left of the first Box is the last (" .. tostring(pc.store.active + 1) .. ")")
    key("right", 60); key("z", 60); shot("3_menu")
    -- the hand goes through all of them, to the right and back past the first
    local seen, n = {}, 0
    for i = 1, ALL do
      seen[pc.store.trayBox] = true
      if i == 21 then wait(20); shot("4_list") end
      key("right", 20)
    end
    for _ in pairs(seen) do n = n + 1 end
    check(n == ALL, "the hand comes by every Box (" .. n .. ")")
    check(pc.store.trayBox == 0, "and is back at the first (" .. pc.store.trayBox + 1 .. ")")
    key("left", 40); shot("5_list_last")
    check(pc.store.trayBox == ALL - 1, "left of it is the last (" .. pc.store.trayBox + 1 .. ")")
    game.pc = nil; pc.onClose(); wait(10)
    start = love.timer.getTime()
    local saved, why = game:write()
    check(saved, ("it saves with %d Pokémon (%.1f s) %s"):format(ALL * 30, love.timer.getTime() - start, tostring(why or "")))
    local again = require("src.core.SaveData").load()
    check(type(again) == "table" and #again.box == 540, "and is read back with its own 18 Boxes")
    local e = type(again) == "table" and again.modData and again.modData.national_dex_gen3 and again.modData.national_dex_gen3.boxes
    check(e and #e.mons == (ALL - 18) * 30, "and ours beside them")
  end
  log("failures: " .. fails)
  love.event.quit(fails)
end
