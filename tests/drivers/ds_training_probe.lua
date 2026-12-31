-- Driver: the training items and the lists to choose from in a real window of a DS game: a Bottle Cap's stats,
-- a Mint, Ash's Cap, the magazine of the Grooming Clippers and the scene of a form change. Shots in SHOT_DIR.
return function(game)
  local dir, fails = os.getenv("SHOT_DIR") or ".", 0
  local FIVE = tostring(os.getenv("POKEPORT_GAME")):find("^[bw][lh][ai]") ~= nil
  local function log(...) print("[training]", ...); io.stdout:flush() end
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
    wait(n or 12)
  end
  local p, item, use, mon, idle
  if FIVE then
    wait(30)
    local api, b = game.mods.exports.national_dex_gen3, game.battle
    local Identity, Records = require("src.core.game5.Identity"), require("src.world.game5.Records")
    p = require("src.core.game5.Profile").new(game.version)
    p.name, p.stage, p.starter, p.postgame, p.nationalDex = "Hilbert", 65, 495, true, true
    p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
    function mon(id, level)
      local m = Identity.wild(b, p, api.slotOf(id) or id, level, nil, { lead = {} })
      require("src.core.game5.Party").register(p, m)
      return m
    end
    function item(id) return (assert(Records.number(game, "item", id), id)) end
    p.party = { mon(143, 60) }
    game.player, game.continue = p, nil
    game:scene("field"); wait(40)
    function use(id, slot)
      local Apps = require("src.core.game5.Apps")
      game.script = coroutine.create(function()
        Apps.open(game, 2, function() end)
      end)
      coroutine.resume(game.script)
      wait(40)
      game.script = coroutine.create(function() Apps.useItem(game, item(id), function() end, slot) end)
      local ok, err = coroutine.resume(game.script)
      if not ok then check(false, tostring(err)) end
    end
    function idle() return not game.script or coroutine.status(game.script) == "dead" end
  else
    for _ = 1, 600 do if game.title then break end wait(1) end
    wait(20)
    local Roster, Identity = require("src.core.game4.battle.Roster"), require("src.core.game4.Identity")
    local ids = require("src.mods.gen4.Ids").of(game.cart)
    function item(id) return (assert(ids:id("item", id), id)) end
    function mon(id, level)
      local r = { species = type(id) == "number" and id or ids:id("species", id), level = level, pid = 1000 + math.random(9000) }
      local built = Roster.mon(game.cart, r)
      r.moves, r.pp, r.hp, r.maxHp, r.experience = {}, {}, built.maxHp, built.maxHp, built.experience
      for i, move in ipairs(built.moves) do r.moves[i], r.pp[move.key] = move.id, move.maxPP end
      pcall(Identity.prepare, game.cart, r)
      return r
    end
    game.title = nil
    game:newGame(0, "GOLD")
    wait(60)
    p = game.player
    p.dex, p.bag, p.nationalDex = true, true, true
    function use(id, slot) require("src.core.game4.Bag").useOne(game, item(id), slot) end
    function idle() return not game.menu end
  end
  p.party = { mon(143, 60), mon("FURFROU", 50), mon("GRENINJA", 50) }
  local Inventory = require("src.core.game" .. (FIVE and 5 or 4) .. ".Inventory")
  for _, id in ipairs({ "BOTTLE_CAP", "ADAMANT_MINT", "ASHS_CAP", "GROOMING_CLIPPERS" }) do Inventory.add(p, item(id), 3) end
  local function done(limit)
    for _ = 1, limit or 30 do
      if idle() then break end
      key("z", 14)
    end
    check(idle(), "it is over")
    if not FIVE then game.menu = nil end
    wait(20)
  end
  local Input = require("src.core.Input")
  local function open() return Input.__ndxPick ~= nil end
  local function untilOpen(yes) local t = love.timer.getTime(); while love.timer.getTime() - t < 8 and open() ~= yes do wait(2) end return open() == yes end

  local snorlax = p.party[1]
  local function hp() return snorlax.maxHp end
  local before = hp()
  use("BOTTLE_CAP", 1)
  check(untilOpen(true), "the list of stats is up")
  wait(20); shot("01_stats"); key("down", 10); key("down", 10); shot("01_stats_2")
  key("x", 30)
  check(not open(), "B puts it away")
  shot("02_put_away")
  done()
  check(Inventory.count(p, item("BOTTLE_CAP")) == 3, "nothing used")
  use("BOTTLE_CAP", 1)
  untilOpen(true); wait(20)
  key("z", 20); shot("03_shine")
  check(untilOpen(false), "the shine is over")
  wait(30); shot("03_line")
  done()
  check(hp() > before and Inventory.count(p, item("BOTTLE_CAP")) == 2, "its HP are trained, for one Bottle Cap")
  use("ADAMANT_MINT", 1); wait(50); shot("04_mint"); done()
  local furfrou = p.party[2].species or p.party[2].id
  use("GROOMING_CLIPPERS", 2)
  check(untilOpen(true), "the magazine is up")
  wait(20); shot("05_magazine"); key("right", 10); key("right", 10); shot("05_magazine_2")
  key("z", 30); shot("06_scene"); wait(30); shot("06_scene_2")
  untilOpen(false); wait(30); shot("06_line")
  done()
  local at = p.party[2]
  check((at.species or at.id) ~= furfrou, "Furfrou has another trim")
  use("ASHS_CAP", 3); wait(50); shot("07_cap"); done()
  log(fails .. " failures")
  love.event.quit()
end
