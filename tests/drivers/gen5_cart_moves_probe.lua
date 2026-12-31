-- Driver: the cartridge's own moves that src/gen5/cart_moves.lua carries out, in a real Black / White window: in a
-- double battle, with pictures of the ones that change what is seen, then an Eject Pack before the first turn.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_cart_moves_probe.lua love .
-- ONLY=502,144 takes these moves only.
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5cart]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function shot(name)
    game:draw()
    local out = g.newCanvas(256, 192, { dpiscale = 1 })
    g.push("all"); g.reset(); g.setCanvas(out)
    g.draw(game.canvas, 0, 0, 0, 256 / game.canvas:getWidth())
    g.pop()
    local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
    f:write(out:newImageData():encode("png"):getString()); f:close()
  end
  local function step(n) for i = 1, n do game:step(1 / 60); if i % 8 == 0 then coroutine.yield() end end end
  local function press(...) for _, key in ipairs({ ... }) do game:press(key); step(8) end end
  for _ = 1, 30 do coroutine.yield() end
  local b, Identity = game.battle, require("src.core.game5.Identity")
  local p = require("src.core.game5.Profile").new(game.version)
  p.name, p.stage, p.starter, p.postgame, p.nationalDex = "Hilbert", 65, 495, true, true
  p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
  local function mon(id, moves)
    local m = Identity.wild(b, p, id, 60, nil, { lead = {} })
    m.moves = {}
    for i, n in ipairs(moves) do m.moves[i] = { id = n, pp = b:move(n).pp } end
    return m
  end
  game.player, game.continue = p, nil
  if not game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end
  local function fight(options)
    game:scene("field"); step(20)
    game.script = coroutine.create(function() game:fight("wild", options) end)
    assert(coroutine.resume(game.script))
    local n = 0
    while n < 9000 and not (b.mode == "commands" and game.mode == "battle") do
      if b.mode == "party" then
        for i, m in ipairs(p.party) do if m.hp > 0 and m ~= b.hero then b:advance(i) break end end
      end
      step(8); n = n + 8
    end
    return b.mode == "commands"
  end
  local only = os.getenv("ONLY")
  for _, row in ipairs({ { 502, "ally_switch" }, { 144, "transform" }, { 507, "sky_drop", 2 }, { 262, "memento" }, { 164, "substitute" },
      { 361, "healing_wish" }, { 194, "destiny_bond" }, { 266, "follow_me" }, { 213, "attract" }, { 516, "bestow" }, { 385, "power_swap" },
      { 100, "teleport" }, { 226, "baton_pass" }, { 173, "snore" }, { 340, "bounce", 2 }, { 288, "grudge" } }) do
    local id, name = row[1], ("%03d_%s"):format(row[1], row[2])
    if not only or ("," .. only .. ","):find("," .. id .. ",", 1, true) then
      p.party = { mon(143, { id, 150 }), mon(18, { 150 }), mon(131, { 150 }) }
      check(fight({ species = 20, level = 50, paired = true, second = { species = 82, level = 50 } }), name .. ": a battle")
      for _, foe in ipairs(b.enemies or { b.foe }) do foe.moves = { { id = 150, pp = 40 } } end
      log(name, "format", b.format)
      for turn = 1, row[3] or 1 do
        local n, count = 0, 0
        for _ = 1, 40 do
          if b.mode == "commands" then b.cursor = 1; press("a"); step(12)
          elseif b.mode == "moves" then b.cursor = 1; press("a"); step(8)
          elseif b.mode == "target" then press("a"); step(8)
          else break end
        end
        while n < 5000 and b.mode ~= "commands" and b.script do
          if b.mode == "party" then
            for i, m in ipairs(p.party) do if m.hp > 0 and m ~= p.party[1] and m ~= p.party[2] then b:advance(i) break end end
          end
          if b.mode == "moves" or b.mode == "target" then press("a") end
          step(8); n = n + 8
          if n % 64 == 0 and count < 9 then count = count + 1; shot(("%s_t%d_%02d"):format(name, turn, count)) end
        end
        check(b.mode == "commands" or not b.script, name .. " is over")
        if b.mode ~= "commands" then break end
      end
      if b.mode == "commands" then step(30); shot(name .. "_z") end
      b.state, b.mode, b.script, game.script = nil, nil, nil, nil
    end
  end
  if not only then
    -- Intimidate and an Eject Pack
    local pack = require("src.world.game5.Records").number(game, "item", "EJECT_PACK")
    p.party = { mon(143, { 150 }), mon(131, { 150 }) }
    p.party[1].item = pack
    check(fight({ species = 58, level = 50, paired = false }), "Growlithe")
    log("foe's Ability", require("src.core.game5.battle.Rules").ability(b, b.foe), "mine", b.hero.id)
    shot("900_eject_pack")
  end
  log("failures: " .. fails)
  love.event.quit(fails)
end
