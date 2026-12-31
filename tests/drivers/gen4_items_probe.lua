-- Driver: this mod's evolution items and the Fairy type in a real HeartGold / SoulSilver window: the
-- Department Store's counter, the Bag, an evolution by an item used from it, one by a condition with its
-- scene, the Fairy icon in the Summary and a Fairy battle. Shots in SHOT_DIR.
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local fails = 0
  local function log(...) print("[gen4i]", ...); io.stdout:flush() end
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
  p.party = { mon("VULPIX_ALOLA", 20), mon("SYLVEON", 40, { moves = { 585, 605, 204, 583 } }) }

  -- the Summary of a Fairy
  local Menu = require("src.core.game4.FieldMenu")
  check(pcall(function() local two = p.party; p.party = { two[2], two[1] }; game.menu = Menu.new(game); game.menu:choose(game, 2) end), "the party opens")
  wait(90)
  key("z", 60); key("z", 90); shot("00_summary_1")
  key("right", 60); shot("00_summary_2")
  game.menu, p.party = nil, { p.party[2], p.party[1] }
  wait(10)

  -- the counter
  game.menu = require("src.core.game4.Mart").new(game.cart, p, function() game.menu = nil end, 5)
  game.menu.audio, game.menu.game, game.fieldPanel = game.audio, game, true
  wait(60); shot("01_counter")
  for i = 1, 3 do game.menu.first, game.menu.cursor = 4 + 4 * i, 1; wait(20); shot("02_counter_" .. i) end
  game.menu = nil
  wait(5)

  -- the Bag
  local Inventory = require("src.core.game4.Inventory")
  for _, id in ipairs({ "ICE_STONE", "LINKING_CORD", "SYRUPY_APPLE", "LEADERS_CREST", "STRAWBERRY_SWEET", "METAL_ALLOY" }) do
    check(Inventory.add(p, ids:id("item", id), 3), "the Bag takes " .. id)
  end
  local Bag = require("src.core.game4.Bag")
  check(pcall(function()
    game.menu = Bag.new(game.cart, p, function() game.menu = nil end)
    game.menu.game, game.menu.audio, game.fieldPanel = game, game.audio, true
  end), "the Bag opens")
  wait(60); shot("03_bag")
  game.menu = nil
  Bag.useOne(game, ids:id("item", "ICE_STONE"), 1)
  wait(60); shot("04_bag_use")
  for i = 1, 70 do
    key("z", 20)
    if i % 10 == 0 then shot(("07_evolves_%02d"):format(i)) end
    if p.party[1].species == species("NINETALES_ALOLA") and i > 25 then break end
  end
  check(p.party[1].species == species("NINETALES_ALOLA"), "Vulpix is Ninetales now")
  for _ = 1, 20 do if not game.battle then break end key("z", 30) end
  game.menu, game.battle, game.fieldPanel = nil, nil, nil
  wait(60)

  -- a Fairy battle
  p.party = { p.party[2] }
  game.menu, game.fieldPanel = nil, nil
  game:startBattle(species("CLEFABLE"), 30, function() end)
  for i = 1, 900 do
    if game.battle and game.battle.phase == "choose" then break end
    if i % 10 == 0 then game:keypressed("z", false, "z") end
    wait(1)
  end
  wait(20); shot("11_battle")
  key("z", 60); shot("12_moves")
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
