-- Driver: the form-change effects (src/forms/fx.lua) in a real Gen 3 game, as frames to look at.
--   h_NN  the Prison Bottle on Hoopa (the scene over the screen: a pink silhouette that grows)
--   p_NN  the Flame Plate given to Arceus
--   s_NN  Aegislash attacking (Blade Forme: the swipe), k_NN King's Shield (back)
--   w_NN  Wishiwashi entering a battle (the school gathering)
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/forms_fx_probe.lua love .
local function body(game, log)
  local U = require("tests.drivers.util")
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do if pred() then return true end; U.wait(1) end
    return pred() and true or false
  end
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "FORM", gender = 0 })
  U.wait(240)
  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local Pokemon = require("src.core.game3.pokemon")
  local ItemUse = require("src.core.game3.item_use")
  local Bag = require("src.core.game3.bag")
  local Map = require("src.core.game3.map")
  local Player = require("src.core.game3.player")
  local nd = game.mods.exports.national_dex_gen3
  local X = nd and nd._formsFx
  check(X ~= nil, "the effects are loaded")
  if not X then return end
  local function slot(id) return nd.slotOf(id) end
  local s0 = Runtime.getSession()
  -- (outdoors: WoobleView's 3D battle scene, where sizes matter)
  local px, py = 10, 10
  pcall(Map.load, nil, game, "EM_ROUTE101", { x = px, y = py, facing = "down" })
  s0.x, s0.y = px, py
  Player.cellX, Player.cellY, Player.px, Player.py = px, py, px * 16, py * 16
  Player.targetX, Player.targetY, Player.facing = px, py, "down"
  U.wait(40)
  local function frames(prefix, n, every)
    for i = 1, n do
      U.wait(every or 4)
      U.shot(game, ("%s/%s_%02d.png"):format(dir, prefix, i))
    end
  end
  local held = {}
  for _, row in ipairs(nd._held and nd._held.rows or {}) do held[row.slug] = row.index end

  -- outside a battle
  s0.party = {}
  Party.giveMon(s0, slot("HOOPA"), 50)
  Party.giveMon(s0, slot("ARCEUS"), 50)
  s0.bag = s0.bag or Bag.new()
  Bag.add(s0.bag, 973, 1)
  local okU, kind, text = pcall(ItemUse.useField, s0, s0.bag, 973, 1)
  log("bottle ->", tostring(okU), tostring(kind), tostring(text))
  check(Pokemon.speciesOf(s0.party[1]) == slot("HOOPA_UNBOUND"), "Hoopa is Unbound")
  check(X.sceneActive(), "its scene plays")
  check(X.sceneHolds(), "the game is held still for it")
  -- (walking is not possible while it plays: no battle can start under it)
  local cx, cy = Player.cellX, Player.cellY
  U.hold(game, "down", 24)
  check(Player.cellX == cx and Player.cellY == cy, "the player cannot walk during it")
  frames("h", 30, 4)
  -- (the scene runs on the clock, not on frames: a run with vsync off draws them faster)
  check(waitFor(function() return not X.sceneActive() end, 1200), "and ends")
  check(not X.sceneHolds(), "the game is let go")
  U.hold(game, "down", 40)
  U.wait(20)
  check(Player.cellX ~= cx or Player.cellY ~= cy, "and the player walks again")
  local ItemsData = require("src.core.game3.items_data")
  local PLATE = held["flame-plate"] or ItemsData.toNumericId("FLAME_PLATE")
  if PLATE then
    Bag.add(s0.bag, PLATE, 1)
    local okG = pcall(ItemUse.giveHeld, s0, s0.bag, PLATE, 2)
    check(okG and Pokemon.speciesOf(s0.party[2]) == slot("ARCEUS_FIRE"), "Arceus is the Fire form")
    check(X.sceneActive(), "its scene plays")
    frames("p", 20, 4)
    check(waitFor(function() return not X.sceneActive() end, 1200) and not X.sceneHolds(), "and ends, the game let go")
  end

  -- from the party screen, the way a player uses it: Bag -> USE -> the Pokemon (m_NN)
  do
    local PartyMenu = require("src.ui.game3.party_menu")
    local s = Runtime.getSession()
    s.party = {}
    Party.giveMon(s, slot("HOOPA"), 50)
    Party.giveMon(s, Pokemon.speciesFromNational(25), 50)
    Bag.add(s.bag, 973, 1)
    PartyMenu.show(s.party, { mode = "use", item = 973, session = s, bag = s.bag })
    U.wait(60)
    U.shot(game, dir .. "/m_00.png")
    U.tap(game, "a")
    check(waitFor(function() return X.sceneActive() end, 120), "used from the party screen, its scene plays")
    check(Pokemon.speciesOf(s.party[1]) == slot("HOOPA_UNBOUND"), "Hoopa is Unbound")
    check(X.sceneHolds(), "the game is held still")
    -- (buttons pressed during it reach nothing underneath: the party screen's message stays)
    local i = 0
    while X.sceneActive() and i < 60 do
      i = i + 1
      if i % 5 == 0 then U.tap(game, i % 10 == 0 and "b" or "a") else U.wait(4) end
      if i <= 30 then U.shot(game, ("%s/m_%02d.png"):format(dir, i)) end
    end
    check(i >= 10, "buttons were pressed while it played (" .. i .. " steps)")
    check(not X.sceneActive() and not X.sceneHolds(), "it ends, the game let go")
    check(PartyMenu.isOpen(), "the party screen is still open under it")
    U.wait(20)
    U.shot(game, dir .. "/m_31.png")
    U.tap(game, "a")
    U.wait(40)
    U.shot(game, dir .. "/m_32.png")
    check(PartyMenu.isOpen(), "its message is dismissed by the player afterwards")
    U.tap(game, "b")
    U.wait(60)
    U.tap(game, "b")
    U.wait(60)
    pcall(PartyMenu.close)
    U.wait(30)
    U.shot(game, dir .. "/m_33.png")
  end

  -- in a battle
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local BattleAPI = require("src.battle.game3.BattleAPI")
  local bapi = BattleAPI.new(game)
  local nextId = 0
  local function toMenu(prefix)
    local n = 0
    for f = 1, 6000 do
      if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() then return true end
      if not Battle.isActive() then return false end
      if Ui.dialogPending and Ui.dialogPending() then U.tap(game, "a") else U.wait(1) end
      if prefix and f % 4 == 0 and n < 90 then
        n = n + 1
        U.shot(game, ("%s/%s_%02d.png"):format(dir, prefix, n))
      end
    end
    return false
  end
  local function turn(moveSlot, prefix)
    local frame, chose = 0, false
    for n = 1, 2400 do
      U.wait(1)
      if not Battle.isActive() then break end
      if chose and n % 3 == 0 and frame < 70 then
        frame = frame + 1
        U.shot(game, ("%s/%s_%02d.png"):format(dir, prefix, frame))
      end
      local sn = bapi:snapshot()
      local p = sn and sn.prompt
      if chose and Ui._mode == "menu" and not Anim.busy() then break end
      if p == "advance" then U.tap(game, "a"); U.wait(4)
      elseif not chose and Ui._mode == "menu" then
        nextId = nextId + 1
        bapi:submit({ id = nextId, revision = sn.revision, kind = "menu", choice = "fight" })
      elseif not chose and Ui._mode == "moves" then
        nextId = nextId + 1
        chose = bapi:submit({ id = nextId, revision = sn.revision, kind = "move", slot = moveSlot }) and true or false
      end
    end
  end
  local function leave()
    for _ = 1, 1500 do
      if not Battle.isActive() then break end
      local sn = bapi:snapshot()
      local p = sn and sn.prompt
      if p == "advance" then U.tap(game, "a"); U.wait(4)
      elseif Ui._mode == "menu" and not Anim.busy() then
        nextId = nextId + 1
        bapi:submit({ id = nextId, revision = sn.revision, kind = "menu", choice = "run" })
        U.wait(10)
      else U.wait(1) end
    end
    U.wait(60)
    return not Battle.isActive()
  end
  local function start(id, foeLevel, moves)
    local s = Runtime.getSession()
    s.party = {}
    Party.giveMon(s, slot(id), 50)
    local lead = s.party[1]
    lead.moves, lead.pp = moves or { 33, 0, 0, 0 }, { 35, 10, 0, 0 }
    return BattleBridge.startWild(Runtime._mod, game, { species = Pokemon.speciesFromNational(129), level = foeLevel or 60 },
      { fade = false })
  end
  local KINGS_SHIELD = nd.moveIndex and nd.moveIndex("KINGS_SHIELD") or 745
  check(start("AEGISLASH", 60, { 33, KINGS_SHIELD, 0, 0 }) == true and toMenu(), "Aegislash's battle reaches its menu")
  turn(1, "s")
  check(Battle._st.player.species == slot("AEGISLASH_BLADE"), "Blade Forme after attacking")
  turn(2, "k")
  check(Battle._st.player.species == slot("AEGISLASH"), "Shield Forme after King's Shield")
  check(leave(), "left")
  check(start("WISHIWASHI", 5) == true, "Wishiwashi's battle starts")
  check(toMenu("w"), "and reaches its menu")
  check(Battle._st.player.species == slot("WISHIWASHI_SCHOOL"), "as a school")
  local p = Anim.present(0)
  check(p and p.sx == 1 and p.sy == 1 and (p.ox or 0) == 0 and p.palAffine == nil and (p.alpha or 1) == 1,
    "the battler's picture is left as it was")
  check(leave(), "left")
  log(("%d failures"):format(fails))
end

return function(game)
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local logFile = io.open(dir .. "/driver.log", "w")
  local function log(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    local line = table.concat(parts, " ")
    print("[driver]", line)
    if logFile then logFile:write(line, "\n"); logFile:flush() end
  end
  local ok, err = xpcall(function() body(game, log) end, debug.traceback)
  if not ok then log("DRIVER ERROR:", tostring(err)) end
  log("DONE")
  if logFile then logFile:close() end
  love.event.quit()
end
