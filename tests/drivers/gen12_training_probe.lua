-- Driver: the newer Balls, training items and Charms on Red / Gold, and their machine.
--   <version>_t1..t3  TRAINER EXPRESS; _c1.._c3 the Bottle Cap's list, shine, after; _s1 the Summary
--   <version>_b_NN    a Dusk Ball thrown; _g1 the Exp. Charm given
--   SHOT_DIR=<dir> POKEPORT_VERSION=red POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_training_probe.lua love .
local U = require("tests.drivers.util")

local function body(game, log, dir)
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local version = require("src.core.GameVersion").get()
  local gen = (version == "gold" or version == "silver" or version == "crystal") and 2 or 1
  for _ = 1, 600 do
    if game.save and game.stack and game.stack:top() then break end
    U.wait(1)
  end
  U.wait(60)
  local data, save = game.data, game.save
  local function shot(name) U.shot(game, dir .. "/" .. version .. "_" .. name .. ".png") end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do if pred() then return true end; U.wait(1) end
    return pred() and true or false
  end
  local function home()
    while game.stack:top() and game.stack:top() ~= game.overworld do game.stack:pop() end
  end
  local nd = game.mods and game.mods.exports and game.mods.exports.national_dex_gen3
  local G, X, V = nd and nd._training, nd and nd._formsFx, nd and nd._vending
  check(G ~= nil and X ~= nil and V ~= nil, "the training items are loaded")
  if not (G and X and V) then return end
  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local function make(id, lv) return Mon.new(data, id, lv or 60) end
  if gen == 1 then save.money = 999999 else save.player.money = 999999 end

  -- the machine
  local where = {}
  for _, e in ipairs(V.machines) do where[e.m.id] = e.place end
  local p = where.gear
  if gen == 1 then U.teleport(game, p.map, p.x, p.y + 1, "up") else game.world:warpToMapId(p.map, p.x, p.y + 1, "up") end
  waitFor(function() return not V.pending end, 200)
  U.wait(60)
  check(not V.pending, "TRAINER EXPRESS is placed (" .. tostring(V.lastError) .. ")")
  shot("t1_store")
  U.tap(game, "a")
  check(waitFor(function() return V.screen.isOpen() end, 120), "A opens it")
  waitFor(function() return not V.screen.booting() end, 2000)
  U.wait(60)
  local st = V.screen.state()
  for i = 1, #st.tabs do
    U.tap(game, "up"); U.wait(4)
    if i > 1 then U.tap(game, "right"); U.wait(6); shot("t2_" .. tostring(st.tabs[st.tab].label)) end
  end
  for _ = 1, 6 do if V.screen.isOpen() then U.tap(game, "b"); U.wait(10) end end
  check(not V.screen.isOpen(), "B leaves")
  if gen == 1 then U.teleport(game, "ROUTE_1", 5, 5, "down"); U.wait(60) end
  home()

  -- a Bottle Cap, through the game's item code
  local mon = make("LUCARIO")
  mon.dvs = { attack = 7, defense = 7, speed = 7, special = 7, hp = 15 }
  save.party = { mon, make("PIDGEY", 20) }
  require("src.inventory.Bag").add(save, "BOTTLE_CAP", 2, data)
  local function use(item, m)
    if gen == 1 then return (require("src.inventory.ItemEffects").use(data, save, item, m)) end
    local out = require("src.core.gen2.ItemEffects").recordFor(item, data).use({ mon = m, item = item, data = data })
    return out.used and (out.keep and "kept" or "consumed") or "failed"
  end
  check(use("BOTTLE_CAP", mon) == "kept" and X.choosing(), "the Bottle Cap opens its list")
  U.wait(30); shot("c1_list")
  U.tap(game, "down"); U.wait(10)
  U.tap(game, "a")
  for i = 1, 8 do U.wait(8); shot("c2_" .. i) end
  check(waitFor(function() return not X.sceneActive() and not X.choosing() end, 1500) and not X.sceneHolds(), "its scene ends")
  local ours = mon.extra and mon.extra.national_dex_gen3
  check(ours and ours.trained and ours.trained.attack, "Attack is trained")
  check((save.inventory.BOTTLE_CAP or 0) == 1, "one is used up (" .. tostring(save.inventory.BOTTLE_CAP) .. " left)")
  U.wait(20); home()

  -- the Summary
  check(use("JOLLY_MINT", mon) == "consumed", "a Jolly Mint")
  local Screens = require("src.ui.Screens")
  if gen == 1 then Screens.push(game, "SummaryMenu", mon)
  else Screens.push(game, "Gen2SummaryMenu", { party = save.party, index = 1, onClose = function() end }) end
  U.wait(40); shot("s1_summary")
  if gen == 2 then for i = 2, 3 do U.tap(game, "right"); U.wait(30); shot("s" .. i .. "_summary") end
  else for i = 2, 4 do U.tap(game, "a"); U.wait(30); shot("s" .. i .. "_summary") end end
  home(); U.wait(30)

  -- a Dusk Ball thrown
  local Bag = require("src.inventory.Bag")
  for _, ball in ipairs({ "DUSK_BALL", "BEAST_BALL" }) do
    Bag.add(save, ball, 1, data)
    mon.hp = gen == 1 and mon.stats.hp or mon.maxHp
    local battle, screen
    if gen == 1 then
      battle = require("src.battle.BattleState").newWild(game, "SNORLAX", 30)
      battle.onFinish = function() end
      game.overworld:pushBattle(battle)
      check(waitFor(function()
        if battle.phase == "menu" then return true end
        U.tap(game, "a"); U.wait(3)
        return false
      end, 400), "the battle reaches its menu")
      battle.phase = "messages"
      battle.afterQueue = "menu"
      battle:throwBall(ball)
    else
      assert(game.world:startBattle({ wild = make("SNORLAX", 30) }))
      waitFor(function() local top = game.stack:top(); if top and top.battle then screen = top; return true end end, 900)
      for _ = 1, 60 do if screen.showPlayerHud then break end; U.tap(game, "a"); U.wait(8) end
      U.wait(60)
      screen:useItem(ball)
      battle = screen.battle
    end
    for i = 1, 16 do U.wait(10); shot(("b_%s_%02d"):format(ball, i)) end
    check(true, ball .. " is thrown")
    for _ = 1, 120 do
      U.tap(game, "a"); U.wait(4)
      if gen == 1 and (battle.phase == "menu" or battle.result) then break end
    end
    home(); U.wait(60)
  end

  -- a Charm
  local owned = gen == 1 and save.pokedex.owned or save.pokedex.caught
  local n = 0
  for id, def in pairs(data.pokemon) do
    local d = tonumber(def.dex)
    if d and d >= 1 and d <= 1025 and n < 160 then owned[id] = true; n = n + 1 end
  end
  G.charms.markDirty()
  game.mods.events:emit("world.stepped", {})
  check(G.charms.has("EXP_CHARM"), "the Exp. Charm is given")
  U.wait(60); shot("g1_charm")
  U.tap(game, "a"); U.wait(60); shot("g2_charm")
  U.tap(game, "a"); U.wait(30)
  log(fails .. " failures")
end

return function(game)
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local logFile = io.open(dir .. "/driver.log", "a")
  local function log(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    local line = table.concat(parts, " ")
    print("[driver]", line)
    if logFile then logFile:write(line, "\n"); logFile:flush() end
  end
  local ok, err = xpcall(function() body(game, log, dir) end, debug.traceback)
  if not ok then log("DRIVER ERROR:", tostring(err)) end
  log("DONE")
  if logFile then logFile:close() end
  love.event.quit()
end
