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
  -- can the player walk here at all? (a new game's first room may hold them in a script)
  local function walks()
    local x0, y0 = Player.cellX, Player.cellY
    for _, way in ipairs({ "down", "left", "right", "up" }) do
      U.hold(game, way, 40)
      U.wait(20)
      if Player.cellX ~= x0 or Player.cellY ~= y0 then return true end
    end
    return false
  end
  local couldWalk = walks()
  log("the player can walk here: " .. tostring(couldWalk))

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
  for _, way in ipairs({ "down", "left", "right", "up" }) do U.hold(game, way, 6) end
  check(Player.cellX == cx and Player.cellY == cy, "the player cannot walk during it")
  frames("h", 30, 4)
  -- (the scene runs on the clock, not on frames: a run with vsync off draws them faster)
  check(waitFor(function() return not X.sceneActive() end, 1200), "and ends")
  check(not X.sceneHolds(), "the game is let go")
  if couldWalk then check(walks(), "and the player walks again") end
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

  -- the Rotom Catalog's list, from the party screen (c_NN): Down twice, A = Wash Rotom
  do
    local PartyMenu = require("src.ui.game3.party_menu")
    local s = Runtime.getSession()
    s.party = {}
    Party.giveMon(s, slot("ROTOM"), 50)
    Party.giveMon(s, Pokemon.speciesFromNational(25), 50)
    s.party[1].moves, s.party[1].pp = { 84, 0, 0, 0 }, { 30, 0, 0, 0 }
    Bag.add(s.bag, 978, 1)
    PartyMenu.show(s.party, { mode = "use", item = 978, session = s, bag = s.bag })
    U.wait(60)
    U.tap(game, "a")
    check(waitFor(function() return X.choosing() end, 120), "the Rotom Catalog opens its list")
    check(X.sceneHolds(), "the game is held for it")
    check(Pokemon.speciesOf(s.party[1]) == slot("ROTOM"), "nothing changes while it is up")
    U.wait(30); U.shot(game, dir .. "/c_01.png")
    U.tap(game, "right"); U.wait(12)
    U.tap(game, "right"); U.wait(12)
    U.shot(game, dir .. "/c_02.png")
    U.tap(game, "a")
    check(waitFor(function() return Pokemon.speciesOf(s.party[1]) == slot("ROTOM_WASH") end, 120), "choosing Wash Rotom makes Wash Rotom")
    check(waitFor(function() return X.sceneActive() end, 60), "with its scene")
    for i = 3, 14 do U.wait(8); U.shot(game, ("%s/c_%02d.png"):format(dir, i)) end
    check(waitFor(function() return not X.sceneActive() and not X.choosing() end, 1200) and not X.sceneHolds(), "and the game is let go")
    -- B closes the list with nothing changed
    U.tap(game, "a"); U.wait(40)
    U.tap(game, "a")
    if waitFor(function() return X.choosing() end, 120) then
      U.wait(20); U.tap(game, "b")
      check(waitFor(function() return not X.choosing() end, 120) and not X.sceneHolds(), "B closes the list, the game let go")
      check(Pokemon.speciesOf(s.party[1]) == slot("ROTOM_WASH"), "with nothing changed")
    else
      log("(the list was not reopened: skipped the B check)")
    end
    for _ = 1, 3 do U.tap(game, "b"); U.wait(40) end
    pcall(PartyMenu.close)
    U.wait(30)
  end

  -- the Grooming Clippers' list of ten (t_01): the whole list on the screen; B closes it
  do
    local s = Runtime.getSession()
    s.party = {}
    Party.giveMon(s, slot("FURFROU"), 50)
    Party.giveMon(s, Pokemon.speciesFromNational(25), 50)
    Bag.add(s.bag, 983, 1)
    local okT = pcall(ItemUse.useField, s, s.bag, 983, 1)
    check(okT and X.choosing(), "the Grooming Clippers open their list")
    U.wait(30); U.shot(game, dir .. "/t_01.png")
    U.tap(game, "right"); U.wait(12); U.tap(game, "a")
    check(waitFor(function() return Pokemon.speciesOf(s.party[1]) == slot("FURFROU_HEART") end, 120), "the Heart Trim is chosen")
    for i = 2, 9 do U.wait(8); U.shot(game, ("%s/t_%02d.png"):format(dir, i)) end
    check(waitFor(function() return not X.sceneActive() and not X.choosing() end, 1200) and not X.sceneHolds(), "and the game is let go")
  end

  -- a form that ends on its own is told at the next step (n_NN): night ends Sky Forme
  do
    local s = Runtime.getSession()
    local F = nd._forms.forms()
    s.party = {}
    Party.giveMon(s, slot("SHAYMIN_SKY"), 50)
    Party.giveMon(s, Pokemon.speciesFromNational(25), 50)
    F.takeNotices()
    local isNight = F.host.isNight
    F.host.isNight = function() return true end
    nd._forms.tickParty()
    F.host.isNight = isNight
    check(Pokemon.speciesOf(s.party[1]) == slot("SHAYMIN"), "night turned Sky Shaymin back")
    check(#F.notices == 1 and not X.sceneActive(), "noted, and nothing shown yet")
    if couldWalk then
      walks()
      check(waitFor(function() return X.sceneActive() end, 120), "at the next step the change is shown")
      for i = 1, 10 do U.wait(8); U.shot(game, ("%s/n_%02d.png"):format(dir, i)) end
      check(waitFor(function() return not X.sceneActive() end, 1200), "and ends")
    else
      check(nd._forms.tellChanges() == 1 and X.sceneActive(), "told (asked directly: the player cannot walk here)")
      for i = 1, 10 do U.wait(8); U.shot(game, ("%s/n_%02d.png"):format(dir, i)) end
      waitFor(function() return not X.sceneActive() end, 1200)
    end
    check(#F.notices == 0, "once")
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
  -- Zacian with the Rusted Sword: Crowned as it comes in (z_NN), and its Iron Head
  do
    local ItemsData = require("src.core.game3.items_data")
    local sword = held["rusted-sword"] or ItemsData.toNumericId("RUSTED_SWORD")
    local s = Runtime.getSession()
    s.party = {}
    Party.giveMon(s, slot("ZACIAN"), 50)
    s.party[1].item, s.party[1].heldItem = sword, sword
    local okZ = BattleBridge.startWild(Runtime._mod, game, { species = Pokemon.speciesFromNational(129), level = 60 }, { fade = false })
    check(okZ == true and toMenu("z"), "Zacian's battle reaches its menu")
    check(Battle._st.player.species == slot("ZACIAN_CROWNED"), "Crowned in battle")
    check(Pokemon.speciesOf(s.party[1]) == slot("ZACIAN"), "the Hero in the party")
    check(leave(), "left")
  end
  check(start("WISHIWASHI", 5) == true, "Wishiwashi's battle starts")
  check(toMenu("w"), "and reaches its menu")
  check(Battle._st.player.species == slot("WISHIWASHI_SCHOOL"), "as a school")
  local p = Anim.present(0)
  check(p and p.sx == 1 and p.sy == 1 and (p.ox or 0) == 0 and p.palAffine == nil and (p.alpha or 1) == 1,
    "the battler's picture is left as it was")
  check(leave(), "left")
  -- the Ability Patch from the party screen, then Zen Mode at half HP (a_NN)
  do
    local PartyMenu = require("src.ui.game3.party_menu")
    local Hd = nd._hiddenAbility
    check(Hd ~= nil, "hidden abilities are loaded")
    local s = Runtime.getSession()
    s.party = {}
    Party.giveMon(s, slot("DARMANITAN"), 50)
    Party.giveMon(s, Pokemon.speciesFromNational(25), 50)
    local darm = s.party[1]
    darm.moves, darm.pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
    Bag.add(s.bag, 984, 1)
    PartyMenu.show(s.party, { mode = "use", item = 984, session = s, bag = s.bag })
    U.wait(60)
    U.tap(game, "a")
    U.wait(60)
    U.shot(game, dir .. "/a_01.png")
    check(Hd and Hd.has(darm), "the Ability Patch was used on Darmanitan")
    check(Pokemon.abilityName(darm.ability) == "ZEN MODE", "its ability is Zen Mode (" .. tostring(Pokemon.abilityName(darm.ability)) .. ")")
    check(not Bag.has(s.bag, 984, 1), "the Patch is used up")
    for _ = 1, 4 do U.tap(game, "a"); U.wait(30) end
    for _ = 1, 3 do U.tap(game, "b"); U.wait(40) end
    pcall(PartyMenu.close)
    U.wait(30)
    local okB = BattleBridge.startWild(Runtime._mod, game, { species = Pokemon.speciesFromNational(129), level = 80 }, { fade = false })
    check(okB == true and toMenu(), "Darmanitan's battle reaches its menu")
    local st = Battle._st
    check(Battle._adapter:abilityOf(st.player) == "ZEN_MODE", "the battle reads Zen Mode (" .. tostring(Battle._adapter:abilityOf(st.player)) .. ")")
    st.player.mon.hp = math.floor(st.player.mon.maxHp / 2)
    if st.player.hp ~= nil then st.player.hp = st.player.mon.hp end
    turn(1, "a")
    check(Battle.isActive() and st.player.species == slot("DARMANITAN_ZEN"), "at half HP it takes Zen Mode (" .. tostring(st.player.species) .. ")")
    check(leave(), "left")
    check(Pokemon.speciesOf(Runtime.getSession().party[1]) == slot("DARMANITAN"), "after the battle it is Darmanitan again")
  end

  -- Burmy: only the one that fought wears the battle's ground (b_NN: the change told at the next step)
  do
    local s = Runtime.getSession()
    local F = nd._forms.forms()
    s.party = {}
    Party.giveMon(s, slot("BURMY_SANDY"), 50)
    Party.giveMon(s, slot("BURMY_SANDY"), 50)
    s.party[1].moves, s.party[1].pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
    F.takeNotices()
    local okB = BattleBridge.startWild(Runtime._mod, game, { species = Pokemon.speciesFromNational(129), level = 5 }, { fade = false })
    check(okB == true and toMenu(), "Burmy's battle reaches its menu")
    check(leave(), "left")
    local a, b = Pokemon.speciesOf(s.party[1]), Pokemon.speciesOf(s.party[2])
    log("after a battle outdoors: lead " .. tostring(nd.formIdOf and nd.formIdOf(a) or a) .. ", bench " .. tostring(b))
    check(a ~= slot("BURMY_SANDY"), "the Burmy that fought changed its cloak (" .. tostring(a) .. ")")
    check(b == slot("BURMY_SANDY"), "the one on the bench kept its cloak")
    if #F.notices > 0 then
      -- (asked directly rather than by walking: a step in this grass can start a wild battle,
      -- which the battles below must not find running)
      nd._forms.tellChanges()
      check(waitFor(function() return X.sceneActive() end, 120), "the change is shown")
      for i = 1, 8 do U.wait(8); U.shot(game, ("%s/b_%02d.png"):format(dir, i)) end
      waitFor(function() return not X.sceneActive() end, 1200)
    end
  end
  -- Ash's Cap on a Greninja, then a knock-out: Ash-Greninja (g_NN)
  do
    local s = Runtime.getSession()
    s.party = {}
    Party.giveMon(s, slot("GRENINJA"), 50)
    local gren = s.party[1]
    gren.moves, gren.pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
    Bag.add(s.bag, 985, 1)
    local okH = pcall(ItemUse.useField, s, s.bag, 985, 1)
    check(okH and Pokemon.abilityName(gren.ability) == "BATTLE BOND", "Ash's Cap gives Greninja Battle Bond (" .. tostring(Pokemon.abilityName(gren.ability)) .. ")")
    check(nd.abilities and nd.abilities.hasBattleBond(gren), "the API agrees")
    -- a wild Pokemon: the knock-out ends the battle, so nothing changes (as in the games it is from)
    local okW = BattleBridge.startWild(Runtime._mod, game, { species = Pokemon.speciesFromNational(129), level = 2 }, { fade = false })
    check(okW == true and toMenu(), "a wild battle reaches its menu")
    local function attack(prefix, limit, untilFn)
      local seen, frame, chose = false, 0, false
      for n = 1, limit do
        U.wait(1)
        local stn = Battle.isActive() and Battle._st
        if stn and stn.player and stn.player.species == slot("GRENINJA_ASH") then seen = true end
        if prefix and n % 3 == 0 and frame < 110 then frame = frame + 1; U.shot(game, ("%s/%s_%03d.png"):format(dir, prefix, frame)) end
        if not Battle.isActive() then break end
        if untilFn and untilFn(seen) then break end
        local sn = bapi:snapshot()
        local p = sn and sn.prompt
        if p == "advance" then U.tap(game, "a"); U.wait(4)
        elseif not chose and Ui._mode == "menu" then
          nextId = nextId + 1
          bapi:submit({ id = nextId, revision = sn.revision, kind = "menu", choice = "fight" })
        elseif not chose and Ui._mode == "moves" then
          nextId = nextId + 1
          chose = bapi:submit({ id = nextId, revision = sn.revision, kind = "move", slot = 1 }) and true or false
        elseif chose and Ui._mode == "menu" and not Anim.busy() then
          break
        end
      end
      return seen
    end
    check(not attack(nil, 1500), "knocking out a wild Pokemon, it stays Greninja")
    U.wait(60)
    check(not Battle.isActive(), "(that battle is over)")
    -- a trainer with two Pokemon: after the first knock-out it becomes Ash-Greninja (g_NNN).
    -- The driver's last battle: the rest of a trainer battle is not played out.
    -- (one of the game's own trainers with two or more Pokemon; Greninja strong enough to knock
    -- the first out in one hit)
    local Trainers = require("src.core.game3.scripting.trainers")
    local foe
    for id = 1, 300 do
      local okF, f = pcall(Trainers.foeFromId, id)
      if okF and type(f) == "table" and type(f.party) == "table" and #f.party >= 2 then foe = f; log("trainer", id, "with", #f.party, "Pokemon") break end
    end
    local lead = Runtime.getSession().party[1]
    lead.level = 100
    Pokemon.applyStats(lead)
    lead.hp = lead.maxHp
    local okT, errT = false, "no trainer with two Pokemon found"
    if foe then okT, errT = BattleBridge.start(Runtime._mod, game, foe, { fade = false }) end
    log("trainer battle ->", tostring(okT), tostring(errT))
    if okT == true and toMenu() then
      -- (a turn can go wrong: the foe moves first with a Quick Claw and confuses it. Up to four
      -- turns for the first knock-out)
      local seen = false
      for turnNo = 1, 4 do
        seen = attack(turnNo == 1 and "g" or nil, 1500, function(s) return s and Ui._mode == "menu" and not Anim.busy() end)
        if seen or not Battle.isActive() then break end
        toMenu()
      end
      check(seen, "with another foe to come, the knock-out made it Ash-Greninja")
      check(Battle.isActive(), "and the battle goes on")
      log("(left running: this is the driver's last battle)")
    else
      log("(no trainer battle could be started here: the mid-battle change was not seen live)")
    end
  end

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
