-- Driver: the Gen 4 beta in a real HeartGold window. A new game with Victini, Snivy and Alolan Vulpix in the party
-- and a Tepig in the Boxes; a wild Oshawott; the party, Summary and Pokedex screens; a save and a
-- Continue. Shots in SHOT_DIR.
--   SHOT_DIR=<dir> POKEPORT_VERSION=heartgold \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen4_probe.lua love .
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local fails = 0
  local function log(...) print("[gen4]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function wait(n) for _ = 1, n do coroutine.yield() end end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do if pred() then return true end; wait(1) end
    return pred() and true or false
  end
  local function shot(name)
    love.graphics.captureScreenshot(function(data)
      local f = io.open(dir .. "/" .. name .. ".png", "wb")
      if f then f:write(data:encode("png"):getString()); f:close() end
    end)
    wait(2)
  end
  local function key(k, n)
    game:keypressed(k, false, k); wait(2)
    if game.keyreleased then pcall(game.keyreleased, game, k) end
    if love.keyreleased then pcall(love.keyreleased, k) end
    wait(n or 12)
  end

  check(waitFor(function() return game.title ~= nil end), "the title opens")
  local record = game.mods and game.mods.mods.national_dex_gen3
  check(record and record.state == "loaded", "WoobleDex is loaded")
  wait(30)
  local Roster = require("src.core.game4.battle.Roster")
  local Identity = require("src.core.game4.Identity")
  local function mon(species, level, extra)
    local built = Roster.mon(game.cart, { species = species, level = level, pid = species * 7, moves = extra and extra.moves })
    local r = { species = species, level = level, pid = species * 7, moves = {}, pp = {}, hp = built.maxHp,
      maxHp = built.maxHp, experience = built.experience }
    for i, move in ipairs(built.moves) do r.moves[i], r.pp[move.key] = move.id, move.maxPP end
    for k, v in pairs(extra or {}) do if k ~= "moves" then r[k] = v end end
    pcall(Identity.prepare, game.cart, r)
    return r
  end

  game.title = nil
  game:newGame(0, "GOLD")
  wait(120)
  local p = game.player
  p.party = { mon(558, 30, { moves = { 93, 98 } }), mon(559, 16), mon(1180, 12) }
  p.box = { mon(562, 20, { pcSlot = 1 }) }
  for _, s in ipairs({ 558, 559, 562, 1307 }) do p.seen[tostring(s)], p.caught[tostring(s)] = true, true end
  p.flags = p.flags or {}
  shot("01_field")

  -- a battle, ours on both sides
  local over
  game:startBattle(565, 12, function(result) over = result end)
  wait(200); shot("02_battle_intro")
  for i = 1, 8 do key("z", 50) end
  shot("03_battle_menu")
  key("z", 60); shot("04_battle_moves")
  for i = 1, 60 do
    if over then break end
    key("z", 24)
    if i == 4 or i == 10 then shot("05_turn_" .. i) end
  end
  check(over ~= nil, "the battle ends (" .. tostring(over) .. ")")
  check(p.party[1].species == 558, "Victini is still Victini")
  wait(120); shot("06_after")

  -- the menus
  while game.dialog do key("z", 10) end
  p.nationalDex, p.shoes, p.dex, p.bag = true, true, true, true
  local Menu = require("src.core.game4.FieldMenu")
  local function app(slot, name, steps)
    game.menu = Menu.new(game)
    local opened, err = pcall(game.menu.choose, game.menu, game, slot)
    check(opened, name .. " opens " .. tostring(err or ""))
    wait(90); shot("1" .. slot .. "_" .. name .. "_a")
    for i, k in ipairs(steps) do key(k, 60); shot("1" .. slot .. "_" .. name .. "_" .. i) end
    game.menu = nil
    wait(10)
  end
  app(2, "party", { "z", "z", "right" })
  require("src.core.game4.Dex").resume = { player = p, national = true, species = 559 }
  app(1, "dex", { "z", "z", "down" })
  p.nationalDex = nil
  app(2, "party_johto", { "z", "z" })
  p.nationalDex = true
  local PC = require("src.core.game4.boxes.Storage")
  local okPc, pcErr = pcall(function()
    game.pc = require("src.core.game4.field.PC").new(game, function() game.pc = nil end, 0)
  end)
  check(okPc and PC ~= nil, "the Boxes open " .. tostring(pcErr or ""))
  wait(90); shot("20_boxes")
  game.pc = nil
  -- it walks behind the player
  p.flags = p.flags or {}
  local Actors = require("src.core.game4.Actors")
  local okWalk, walkErr = pcall(function() return game.scene.actors and game.scene.actors:image(Actors.follower(558), "down", 0, 0, false) end)
  check(okWalk, "its follower draws " .. tostring(walkErr or ""))
  -- cries, ours and not the stand-in's
  check(game.audio:cry(558) == true and game.audio.lastCry == game.audio.effects["ndxcry558"], "Victini cries with its own voice")
  wait(30)

  -- save, then what Continue does
  while game.dialog do key("z", 10) end
  local ok, why = game:write()
  check(ok, "the game saves (" .. tostring(why) .. ")")
  game:restart(true)
  wait(60); shot("07_title")
  local saved = game:openSlot()
  check(saved and saved.party[1].species == 558 and saved.party[2].species == 559 and saved.party[3].species == 1180,
    "Continue finds Victini, Snivy and Alolan Vulpix")
  check(saved and saved.box[1] and saved.box[1].species == 562, "and Tepig in the Box")
  if saved then
    game.title = nil
    game.player = saved
    game:place()
    wait(120)
    check(game.player.party[1].species == 558, "and plays on with them")
    shot("08_continued")
  end
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
