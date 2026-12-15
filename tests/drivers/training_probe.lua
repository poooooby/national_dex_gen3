-- Driver: the newer Balls, training items and Charms (src/training/, src/balls.lua, src/charms.lua)
-- and their machine in a real Gen 3 game.
--   t1..t3  TRAINER EXPRESS: where it stands, its tabs
--   c1..c4  a Bottle Cap from the party screen: the list of stats, the shine, the line
--   s1      the Summary of a Pokemon a Mint was used on
--   b_NN    each new Ball thrown at a wild Pokemon; o_NN one sent out from a Beast Ball
--   g1      the Exp. Charm given in the open
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/training_probe.lua love .
local function body(game, log)
  local U = require("tests.drivers.util")
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function shot(name) U.shot(game, dir .. "/" .. name .. ".png") end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do if pred() then return true end; U.wait(1) end
    return pred() and true or false
  end
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "GEAR", gender = 0 })
  U.wait(240)
  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local Pokemon = require("src.core.game3.pokemon")
  local Bag = require("src.core.game3.bag")
  local Map = require("src.core.game3.map")
  local Warp = require("src.core.game3.warp")
  local Profile = require("src.core.game3.profile")
  local PartyMenu = require("src.ui.game3.party_menu")
  local Dex = require("src.core.game3.dex")
  local Flags = require("src.core.game3.scripting.flags")
  local Space = require("src.core.game3.scripting.space")
  local nd = game.mods.exports.national_dex_gen3
  local G = nd and nd._training
  check(G ~= nil, "the training items are loaded")
  if not G then return end
  local X = nd._formsFx
  local s = Runtime.getSession()
  s.money = 999999
  for i = 1, 8 do Flags.setBadge(Space.store or s, i, i <= 6) end
  s.bag = s.bag or Bag.new()
  local id = function(name) return G.byId[name].index end

  -- ---- the machine
  local V = nd._vending
  local machine
  for _, m in ipairs(V.machines) do if m.id == "gear" then machine = m end end
  local place = V.placeIn(machine)
  local mapId = Profile.forSession(s).map.enginePrefix .. place.map
  Warp.request(nil, game, mapId, place.x, place.y + 1, "up", {})
  check(waitFor(function() return Map.current == mapId and not Warp.isBusy() end, 1200), "warped to " .. mapId)
  U.wait(90)
  check((V.spawned[mapId] or {}).gear ~= nil, "TRAINER EXPRESS stands at " .. place.x .. "," .. place.y)
  shot("t1_store")
  U.tap(game, "a")
  check(waitFor(function() return V.screen.isOpen() end, 120), "A opens it")
  waitFor(function() return not V.screen.booting() end, 2000)
  U.wait(30)
  shot("t2_balls")
  local st = V.screen.state()
  for i = 1, #st.tabs do
    U.tap(game, "up"); U.wait(4)
    if i > 1 then U.tap(game, "right"); U.wait(4) end
    if i > 1 then shot("t3_" .. tostring(st.tabs[st.tab].label)) end
  end
  for _ = 1, 6 do if V.screen.isOpen() then U.tap(game, "b"); U.wait(10) end end
  check(not V.screen.isOpen(), "B leaves")

  -- ---- a Bottle Cap, from the party screen
  s.party = {}
  Party.giveMon(s, Pokemon.speciesFromNational(448), 60)
  Party.giveMon(s, Pokemon.speciesFromNational(25), 20)
  Bag.add(s.bag, id("BOTTLE_CAP"), 2)
  PartyMenu.show(s.party, { mode = "use", item = id("BOTTLE_CAP"), session = s, bag = s.bag })
  U.wait(60)
  shot("c1_party")
  U.tap(game, "a")
  U.wait(50)
  shot("c2_list")
  U.tap(game, "down"); U.wait(8)
  U.tap(game, "a")
  for i = 1, 8 do U.wait(8); shot("c3_" .. i) end
  if X and X.sceneActive then waitFor(function() return not X.sceneActive() end, 1500) end
  U.wait(30)
  shot("c4_after")
  local bagOf = s.party[1].extra and s.party[1].extra.national_dex_gen3
  check(bagOf and bagOf.trained ~= nil, "a stat is trained")
  check(Bag.has(s.bag, id("BOTTLE_CAP"), 1) and not Bag.has(s.bag, id("BOTTLE_CAP"), 2), "one Bottle Cap used up")
  for _ = 1, 6 do U.tap(game, "b"); U.wait(20) end
  pcall(PartyMenu.close)
  U.wait(30)

  -- ---- the Summary after a Mint
  check((G.T.use(s.party[1], G.byId.JOLLY_MINT)), "a Jolly Mint")
  local SummaryMenu = require("src.ui.game3.summary_menu")
  SummaryMenu.openMenu(s.party, 1, { playerState = s, session = s })
  U.wait(90)
  shot("s1_summary")
  pcall(SummaryMenu.close)
  U.wait(60)

  -- ---- the Balls, thrown
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local BUi = require("src.core.game3.battle.ui")
  local function atMenu() return Battle.isActive() and Battle._phase == "command" and BUi._mode == "menu" end
  local thrown                              -- what the battle says was thrown
  require("src.mods.Runtime").emit = (function(emit)
    return function(name, ev, ...)
      if name == "battle.ball_thrown" then thrown = ev and ev.ballId end
      return emit(name, ev, ...)
    end
  end)(require("src.mods.Runtime").emit)
  local function fight(species, level)
    if not BattleBridge.startWild(Runtime._mod, game, { species = species, level = level }, { fade = false }) then return false end
    local at = waitFor(function()
      if atMenu() then return true end
      if BUi._mode ~= "menu" then U.tap(game, "a") end
      return false
    end, 2400)
    U.wait(20)
    return at
  end
  local function throw(name, species, prefix)
    s.party[1].hp = s.party[1].maxHp
    if not fight(species, 5) then check(false, name .. ": a wild battle starts"); return end
    thrown = nil
    Bag.add(s.bag, id(name), 1)
    BUi._mode, BUi._pendingCommand = "none", { kind = "bag", user = "player", itemId = id(name) }
    for i = 1, 20 do U.wait(10); shot(("%s_%s_%02d"):format(prefix, name, i)) end
    local done = waitFor(function()
      if not Battle.isActive() or atMenu() then return true end
      U.tap(game, "b")
      return false
    end, 2400)
    check(tonumber(thrown) == id(name), name .. " is thrown (" .. tostring(thrown) .. ")")
    check(done, "and the battle goes on or ends")
    if Battle.isActive() then
      BUi._pendingCommand = { kind = "run", user = "player" }
      BUi._mode = "none"
      waitFor(function() if not Battle.isActive() then return true end; U.tap(game, "b"); return false end, 1800)
    end
    U.wait(60)
  end
  for _, name in ipairs({ "HEAL_BALL", "DUSK_BALL", "QUICK_BALL", "DREAM_BALL" }) do
    throw(name, Pokemon.speciesFromNational(129), "b")
  end
  throw("BEAST_BALL", Pokemon.speciesFromNational(793), "b")
  -- one kept in a Beast Ball, sent out
  do
    local mon = s.party[1]
    mon.ball, mon.pokeball, mon.ballId = id("BEAST_BALL"), id("BEAST_BALL"), id("BEAST_BALL")
    if BattleBridge.startWild(Runtime._mod, game, { species = Pokemon.speciesFromNational(129), level = 5 }, { fade = false }) then
      local n = 0
      waitFor(function()
        n = n + 1
        if n % 6 == 0 and n / 6 <= 60 then shot(("o_%02d"):format(n / 6)) end
        if atMenu() then return true end
        if n % 40 == 0 then U.tap(game, "a") end
        return false
      end, 2400)
      BUi._pendingCommand = { kind = "run", user = "player" }
      BUi._mode = "none"
      waitFor(function() if not Battle.isActive() then return true end; U.tap(game, "b"); return false end, 1800)
    end
  end
  U.wait(90)

  -- ---- a Charm
  s.dex = s.dex or Dex.new()
  for d = 1, 150 do local sp = Pokemon.speciesFromNational(d); if sp then Dex.setCaught(s.dex, sp) end end
  G.charms.markDirty()
  local given
  for _ = 1, 10 do given = G.charms.tell(); if given then break end; U.wait(20) end
  check(given and given.id == "EXP_CHARM", "the Exp. Charm is given")
  U.wait(60)
  shot("g1_charm")
  U.tap(game, "a"); U.wait(60)
  shot("g2_charm")
  U.tap(game, "a"); U.wait(40)
  log(fails .. " failures")
end
return function(game)
  local log = function(...) print("[driver]", ...) end
  local ok, err = pcall(body, game, log)
  if not ok then log("FAIL error: " .. tostring(err)) end
  log("done")
  love.event.quit()
end
