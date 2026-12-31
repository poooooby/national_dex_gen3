-- Driver: the Dynamax marks and items and the Exp. Candies in a real HeartGold / SoulSilver window: the
-- Summary, the vitamins' counter, the Bag, and a candy with its levels, moves and evolution. Shots in SHOT_DIR.
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local fails = 0
  local function log(...) print("[gen4d]", ...); io.stdout:flush() end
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
  local Dx = game.mods.exports.national_dex_gen3.dynamax
  p.dex, p.bag, p.nationalDex, p.badges, p.money = true, true, true, 8, 500000
  p.party = { mon("SNORLAX", 50), mon("CHIKORITA", 12), mon("RATTATA", 8, { status = "poison" }) }
  p.party[2].pid, p.party[3].pid = 6, 8
  Dx.setLevel(p.party[1], 6) Dx.setFactor(p.party[1], true)

  -- the Summary: the gauge and the icon, then one without the factor
  local Menu = require("src.core.game4.FieldMenu")
  check(pcall(function() game.menu = Menu.new(game); game.menu:choose(game, 2) end), "the party opens")
  wait(90)
  key("z", 60); key("z", 90); key("tab", 30); shot("00_summary_memo")
  key("down", 60); shot("01_summary_memo_2")
  key("up", 60); key("right", 60); shot("02_summary_moves")
  game.menu = nil
  wait(10)

  -- the counter with the vitamins
  game.menu = require("src.core.game4.Mart").new(game.cart, p, function() game.menu = nil end, 6)
  game.menu.audio, game.menu.game, game.fieldPanel = game.audio, game, true
  wait(60); game.menu.first, game.menu.cursor = 7, 1; wait(20); shot("03_counter")
  game.menu = nil
  wait(5)

  -- the Bag
  local Inventory = require("src.core.game4.Inventory")
  for _, id in ipairs({ "EXP_CANDY_XS", "EXP_CANDY_S", "EXP_CANDY_M", "EXP_CANDY_L", "EXP_CANDY_XL", "DYNAMAX_CANDY",
    "MAX_MUSHROOMS", "MAX_HONEY", "DYNAMAX_CRYSTAL" }) do
    check(Inventory.add(p, ids:id("item", id), 3), "the Bag takes " .. id)
  end
  local Bag = require("src.core.game4.Bag")
  local function bag(tab)
    game.menu = Bag.new(game.cart, p, function() game.menu = nil end)
    game.menu.game, game.menu.audio, game.fieldPanel = game, game.audio, true
    wait(40)
    if tab then game.menu:select(tab) end
    wait(40)
  end
  check(pcall(bag), "the Bag opens"); shot("04_bag_items")
  check(pcall(bag, 2), "its Medicine"); shot("05_bag_medicine")
  game.menu = nil

  -- a candy that brings levels, moves and an evolution
  local function use(id, slot, name, every, done)
    Bag.useOne(game, ids:id("item", id), slot)
    wait(60); shot(name .. "_00")
    for i = 1, 90 do
      key("z", 20)
      if i % every == 0 then shot(("%s_%02d"):format(name, i)) end
      if done() and i > 3 and not game.battle and not game.menu then break end
    end
    game.menu, game.battle = nil, nil
    wait(20)
  end
  local before = p.party[2].experience
  use("EXP_CANDY_M", 2, "06_candy", 2, function() return p.party[2].species ~= species("CHIKORITA") end)
  check(p.party[2].experience == before + 3000, "3,000 Exp. Points")
  check(p.party[2].species == species("BAYLEEF"), "Chikorita is Bayleef now")
  use("DYNAMAX_CANDY", 1, "07_dynamax", 1, function() return true end)
  check(Dx.level(p.party[1]) == 7, "Dynamax Level 7")
  use("MAX_MUSHROOMS", 1, "08_soup", 1, function() return true end)
  check(not Dx.hasFactor(p.party[1]), "the soup took the factor")

  -- the save keeps them
  local Lifecycle = require("src.core.game4.Lifecycle")
  local view = Lifecycle.saveView(game)
  local data = view and view.modData and view.modData.national_dex_gen3
  check(data and data.dynamaxMarks and data.dynamaxMarks[tostring(p.party[1].pid)].level == 7, "the save has the marks")
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
