-- Driver: the TMs for the newer moves in a real HeartGold / SoulSilver window: Goldenrod's counter, the Bag's
-- pocket and its panel, and three used on the party. Shots in SHOT_DIR.
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local fails = 0
  local function log(...) print("[gen4tm]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function wait(n) for _ = 1, n do coroutine.yield() end end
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
  for _ = 1, 600 do if game.title then break end wait(1) end
  wait(20)
  local Roster = require("src.core.game4.battle.Roster")
  local Identity = require("src.core.game4.Identity")
  local ids = require("src.mods.gen4.Ids").of(game.cart)
  local function species(id) return ids:id("species", id) end
  local function mon(id, level, extra)
    local r = { species = species(id), level = level, pid = 5 }
    for k, v in pairs(extra or {}) do r[k] = v end
    local built = Roster.mon(game.cart, r)
    r.moves, r.pp, r.hp, r.maxHp, r.experience = r.moves or {}, {}, built.maxHp, built.maxHp, built.experience
    for i, move in ipairs(built.moves) do r.moves[i], r.pp[move.key] = move.id, move.maxPP end
    pcall(Identity.prepare, game.cart, r)
    return r
  end
  game.title = nil
  game:newGame(0, "GOLD")
  wait(60)
  local p = game.player
  p.dex, p.bag, p.nationalDex, p.badges, p.money = true, true, true, 8, 500000
  p.party = { mon("SNORLAX", 50), mon("NINETALES_ALOLA", 5), mon("MAGIKARP", 8) }
  p.party[2].pid, p.party[3].pid = 6, 8
  p.party[2].moves, p.party[2].pp = { 33 }, { ["33"] = 35 }

  local names = {}
  for _, row in ipairs(assert(loadfile("mods/national_dex_gen3/data/tms.lua"))()) do names[row.move] = row.index end

  -- the counter with the TMs
  local Mart = require("src.core.game4.Mart")
  game.menu = Mart.new(game.cart, p, function() game.menu = nil end, 7)
  game.menu.audio, game.menu.game, game.fieldPanel = game.audio, game, true
  wait(60); shot("01_counter")
  for i, first in ipairs({ 10, 40, 90 }) do game.menu.first, game.menu.cursor = first, 1; wait(20); shot("02_counter_" .. i) end
  game.menu = nil
  wait(5)

  -- the Bag's pocket: two and three digits, the Fairy disc, the panel of a move
  local Inventory, Bag = require("src.core.game4.Inventory"), require("src.core.game4.Bag")
  for _, id in ipairs({ "FIRE_FANG", "ACROBATICS", "PLAY_ROUGH", "DAZZLING_GLEAM", "BODY_PRESS", "BUG_BUZZ", "HEX" }) do
    check(Inventory.add(p, names[id], 3), "the Bag takes " .. id)
  end
  Inventory.add(p, 328, 2); Inventory.add(p, 420, 1)
  local function bag()
    game.menu = Bag.new(game.cart, p, function() game.menu = nil end)
    game.menu.game, game.menu.audio, game.fieldPanel = game, game.audio, true
    wait(40); game.menu:select(4); wait(40)
  end
  check(pcall(bag), "the Bag opens"); shot("03_bag")
  for i = 1, 3 do key("down", 20) end
  shot("04_bag_next")
  key("z", 60); shot("05_bag_chosen")
  game.menu = nil

  -- one taught, through the Bag's own steps
  local function use(id, slot, name, done, limit)
    limit = limit or 25
    Bag.useOne(game, names[id], slot)
    wait(60); shot(name .. "_00")
    for i = 1, limit do
      key("z", 20)
      if i % 3 == 0 then shot(("%s_%02d"):format(name, i)) end
      if done() and i > 3 and not game.menu then break end
      if i > limit then break end
    end
    game.menu = nil
    wait(20)
  end
  local function knows(slot, id)
    local n = ids:id("move", id)
    for _, m in ipairs(p.party[slot].moves) do if m == n then return true end end
    return false
  end
  use("PLAY_ROUGH", 2, "06_rough", function() return knows(2, "PLAY_ROUGH") end)
  check(knows(2, "PLAY_ROUGH") and Inventory.count(p, names.PLAY_ROUGH) == 2, "Alolan Ninetales learned Play Rough for one TM")
  use("PLAY_ROUGH", 3, "07_magikarp", function() return false end)
  check(not knows(3, "PLAY_ROUGH") and Inventory.count(p, names.PLAY_ROUGH) == 2, "Magikarp can't")
  use("BODY_PRESS", 1, "08_press", function() return knows(1, "BODY_PRESS") end, 80)
  check(knows(1, "BODY_PRESS"), "Snorlax learned Body Press in place of a move")
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
