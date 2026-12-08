-- Driver: the form-change effects (src/forms/fx.lua, fx_gb.lua) on Red / Gold, as frames to look at.
--   <version>_h_NN  the Prison Bottle on Hoopa (the scene over the screen; the game held still)
--   <version>_s_NN  Aegislash attacking (Blade Forme: the swipe), _k_NN King's Shield (back)
--   <version>_w_NN  Wishiwashi schooling as its turn starts
--   SHOT_DIR=<dir> POKEPORT_VERSION=red POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_forms_fx_probe.lua love .
local U = require("tests.drivers.util")

local function body(game, log, dir)
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local version = require("src.core.GameVersion").get()
  local gen = (version == "gold" or version == "silver" or version == "crystal") and 2 or 1
  log("version " .. tostring(version))
  for _ = 1, 600 do
    if game.save and game.stack and game.stack:top() then break end
    U.wait(1)
  end
  U.wait(60)
  local data, save = game.data, game.save
  local function shot(name) U.shot(game, dir .. "/" .. version .. "_" .. name .. ".png") end
  if gen == 1 then U.teleport(game, "ROUTE_1", 5, 5, "down"); U.wait(60) end
  local nd = game.mods and game.mods.exports and game.mods.exports.national_dex_gen3
  local forms, X = nd and nd._forms, nd and nd._formsFx
  check(forms ~= nil and X ~= nil, "form changes and their effects are loaded")
  if not (forms and X) then return end
  check(X.inBattle(), "the battle effects are installed")
  forms.isNight = function() return false end
  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local function make(id, lv) return Mon.new(data, id, lv or 50) end
  local function use(item, mon)
    if gen == 1 then return (require("src.inventory.ItemEffects").use(data, save, item, mon)) end
    local rec = require("src.core.gen2.ItemEffects").recordFor(item, data)
    local out = rec.use({ mon = mon, item = item, data = data })
    return out.used and (out.keep and "kept" or "consumed") or "failed"
  end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do if pred() then return true end; U.wait(1) end
    return pred() and true or false
  end

  -- outside a battle
  local hoopa = make("HOOPA")
  save.party = { hoopa, make("PIDGEY") }
  local depth = #(game.stack.states or {})
  check(use("PRISON_BOTTLE", hoopa) == "kept" and hoopa.species == "HOOPA_UNBOUND", "the Prison Bottle unbinds Hoopa")
  check(X.sceneActive(), "its scene plays")
  check(X.sceneHolds(), "the game is held still for it")
  for i = 1, 30 do U.wait(4); shot(("h_%02d"):format(i)) end
  check(waitFor(function() return not X.sceneActive() end, 1200), "and ends")
  check(not X.sceneHolds() and #(game.stack.states or {}) == depth, "the game is let go (stack " .. #(game.stack.states or {}) .. ")")

  -- the Rotom Catalog's list (c_NN): Down, A = Heat Rotom
  do
    local rotom = make("ROTOM")
    rotom.moves = { { id = "THUNDERSHOCK", pp = 30, maxPp = 30 } }
    save.party = { rotom, make("PIDGEY") }
    check(use("ROTOM_CATALOG", rotom) == "kept", "the Rotom Catalog is used")
    check(X.choosing(), "it opens its list")
    check(rotom.species == "ROTOM", "nothing changes while it is up")
    U.wait(30); shot("c_01")
    U.tap(game, "right"); U.wait(12)
    shot("c_02")
    U.tap(game, "a")
    check(waitFor(function() return rotom.species == "ROTOM_HEAT" end, 120), "choosing Heat Rotom makes Heat Rotom (" .. tostring(rotom.species) .. ")")
    for i = 3, 10 do U.wait(8); shot(("c_%02d"):format(i)) end
    check(waitFor(function() return not X.sceneActive() and not X.choosing() end, 1200), "its scene ends")
    U.wait(30)
    while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
    check(not X.sceneHolds(), "the game is let go")
  end

  -- the Grooming Clippers' list of ten (t_01): the whole list on the screen; B closes it
  do
    local fur = make("FURFROU")
    save.party = { fur, make("PIDGEY") }
    check(use("GROOMING_CLIPPERS", fur) == "kept" and X.choosing(), "the Grooming Clippers open their list")
    U.wait(30); shot("t_01")
    U.tap(game, "b")
    check(waitFor(function() return not X.choosing() end, 120) and not X.sceneHolds(), "B closes it, the game let go")
    check(fur.species == "FURFROU" and #(game.stack.states or {}) <= 1, "with nothing changed (stack " .. #(game.stack.states or {}) .. ")")
  end

  -- the Ability Patch: Darmanitan's Zen Mode; the ground under the player for Burmy's cloak
  do
    local mech = nd._mech
    local core = mech and mech.core
    local darm = make("DARMANITAN")
    save.party = { darm, make("PIDGEY") }
    check(use("ABILITY_PATCH", darm) == "consumed", "the Ability Patch is used on Darmanitan")
    check(core and core.abilityForMon(data.pokemon.DARMANITAN, darm.dvs, darm) == "ZENMODE", "its ability is Zen Mode")
    log("the ground here: " .. tostring(forms.ground()))
    check(forms.ground() ~= nil, "the map under the player tells Burmy's cloak")
  end

  -- a form that ends on its own is told at the next step (n_NN): night ends Sky Forme
  do
    local sky = make("SHAYMIN_SKY")
    save.party = { sky, make("PIDGEY") }
    local F = forms.forms()
    F.takeNotices()
    forms.isNight = function() return true end
    local isNight = F.host.isNight
    F.host.isNight = function() return true end
    forms.tick()
    F.host.isNight = isNight
    forms.isNight = function() return false end
    check(sky.species == "SHAYMIN", "night turned Sky Shaymin back (" .. tostring(sky.species) .. ")")
    check(#F.notices == 1 and not X.sceneActive(), "noted, and nothing shown yet (" .. #F.notices .. ")")
    log("before the step: stack " .. #(game.stack.states or {}) .. ", top " .. tostring(game.stack:top()) .. ", phase " .. tostring(game.phase))
    game.mods.events:emit("world.stepped", {})
    do
      local top, keys = game.stack:top(), {}
      for k, v in pairs(type(top) == "table" and top or {}) do keys[#keys + 1] = tostring(k) .. "=" .. type(v) end
      table.sort(keys)
      log("top state: " .. table.concat(keys, " "):sub(1, 400))
    end
    log("after the step: notices " .. #F.notices .. ", scene " .. tostring(X.sceneActive()))
    check(waitFor(function() return X.sceneActive() end, 60), "at the next step the change is shown")
    for i = 1, 8 do U.wait(8); shot(("n_%02d"):format(i)) end
    check(waitFor(function() return not X.sceneActive() end, 1200), "and ends")
    check(#F.notices == 0 and not X.sceneHolds(), "once, the game let go")
  end

  -- in a battle
  local function films(prefix, n, every, stop)
    local frame = 0
    for f = 1, n * every do
      if f % 12 == 0 then U.tap(game, "a") end
      U.wait(1)
      if f % every == 0 and frame < n then frame = frame + 1; shot(("%s_%02d"):format(prefix, frame)) end
      if stop and stop(f) then break end
    end
  end
  local function lead(id, moves)
    local m = make(id)
    m.moves = moves
    save.party = { m, make("PIDGEY") }
    return m
  end
  local TACKLE, SHIELD = { id = "TACKLE", pp = 35, maxPp = 35 }, { id = "KINGS_SHIELD", pp = 10, maxPp = 10 }
  if gen == 1 then
    local BattleState = require("src.battle.BattleState")
    local function fight(id, moves)
      local m = lead(id, moves)
      local battle = BattleState.newWild(game, "MAGIKARP", 60)
      battle.onFinish = function() end
      game.overworld:pushBattle(battle)
      return battle, m
    end
    local function toMenu(battle, prefix)
      local n = 0
      for f = 1, 900 do
        if battle.phase == "menu" then return true end
        if f % 6 == 0 then U.tap(game, "a") end
        U.wait(1)
        if prefix and f % 3 == 0 and n < 80 then n = n + 1; shot(("%s_%02d"):format(prefix, n)) end
      end
      return battle.phase == "menu"
    end
    local function leave()
      while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
      U.wait(30)
    end
    local battle = fight("AEGISLASH", { TACKLE, SHIELD })
    check(toMenu(battle), "Aegislash's battle reaches its menu")
    battle:resolveTurn(battle.player.curMoves[1])
    films("s", 200, 3, function(f) return (battle.phase == "menu" and f > 10) or battle.result end)
    check(battle.player.def == data.pokemon.AEGISLASH_BLADE, "Blade Forme after attacking")
    check(not X.running(battle.player), "its effect is over")
    toMenu(battle)
    battle:resolveTurn(battle.player.curMoves[2])
    films("k", 200, 3, function(f) return (battle.phase == "menu" and f > 10) or battle.result end)
    check(battle.player.def == data.pokemon.AEGISLASH, "Shield Forme after King's Shield")
    leave()
    local b2 = fight("WISHIWASHI", { TACKLE })
    check(toMenu(b2, "w"), "Wishiwashi's battle reaches its menu")
    check(b2.player.def == data.pokemon.WISHIWASHI_SCHOOL, "as a school (" .. tostring(b2.player.def and b2.player.def.id) .. ")")
    leave()
  else
    local function fight(id, moves, prefix)
      local m = lead(id, moves)
      assert(game.world:startBattle({ wild = Mon.new(data, "MAGIKARP", 60) }), "startBattle failed")
      local screen
      for _ = 1, 900 do
        local top = game.stack:top()
        if top and top.battle then screen = top break end
        U.wait(1)
      end
      assert(screen, "no battle screen")
      local n = 0
      for f = 1, 400 do
        if screen.showPlayerHud and #(screen.queue or {}) == 0 and f > 60 then break end
        if f % 8 == 0 then U.tap(game, "a") end
        U.wait(1)
        if prefix and f % 3 == 0 and n < 80 then n = n + 1; shot(("%s_%02d"):format(prefix, n)) end
      end
      return screen, m
    end
    local function turn(screen, m, id, prefix)
      local b = screen.battle
      b:useMove(m, b.enemy, id)
      screen:pushAll(b:takeEvents())
      films(prefix, 120, 3, function(f) return #(screen.queue or {}) == 0 and not screen.anim and f > 90 end)
    end
    local function leave()
      while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
      U.wait(30)
    end
    local screen, aegis = fight("AEGISLASH", { TACKLE, SHIELD })
    turn(screen, aegis, "TACKLE", "s")
    check(aegis.species == "AEGISLASH_BLADE", "Blade Forme after attacking (" .. tostring(aegis.species) .. ")")
    turn(screen, aegis, "KINGS_SHIELD", "k")
    check(aegis.species == "AEGISLASH", "Shield Forme after King's Shield (" .. tostring(aegis.species) .. ")")
    check(#(screen.queue or {}) == 0, "the battle's events all played (" .. #(screen.queue or {}) .. " left)")
    leave()
    local s2, wishi = fight("WISHIWASHI", { TACKLE }, "w")
    check(wishi.species == "WISHIWASHI_SCHOOL", "Wishiwashi is a school (" .. tostring(wishi.species) .. ")")
    leave()
  end
  -- Ash's Cap on a Greninja, then a wild Pokemon knocked out: the battle ends, so it stays
  -- Greninja (as in the games Battle Bond is from; g_NN)
  do
    local gren = make("GRENINJA")
    gren.moves = { { id = "TACKLE", pp = 35, maxPp = 35 } }
    save.party = { gren, make("PIDGEY") }
    check(use("ASHS_CAP", gren) == "consumed", "Ash's Cap is used on Greninja")
    check(nd.abilities and nd.abilities.hasBattleBond(gren), "it has Battle Bond")
    local seen = false
    if gen == 1 then
      local BattleState = require("src.battle.BattleState")
      local battle = BattleState.newWild(game, "MAGIKARP", 2)
      battle.onFinish = function() end
      game.overworld:pushBattle(battle)
      for f = 1, 900 do
        if battle.phase == "menu" then break end
        if f % 6 == 0 then U.tap(game, "a") end
        U.wait(1)
      end
      battle:resolveTurn(battle.player.curMoves[1])
      local frame = 0
      for f = 1, 900 do
        if battle.player.__ndxFormId == "GRENINJA_ASH" then seen = true end
        if f % 12 == 0 then U.tap(game, "a") end
        U.wait(1)
        if f % 3 == 0 and frame < 90 then frame = frame + 1; shot(("g_%02d"):format(frame)) end
        if battle.result and f > 200 then break end
      end
    else
      assert(game.world:startBattle({ wild = Mon.new(data, "MAGIKARP", 2) }), "startBattle failed")
      local screen
      for _ = 1, 900 do
        local top = game.stack:top()
        if top and top.battle then screen = top break end
        U.wait(1)
      end
      for f = 1, 400 do
        if screen.showPlayerHud and #(screen.queue or {}) == 0 and f > 60 then break end
        if f % 8 == 0 then U.tap(game, "a") end
        U.wait(1)
      end
      local b = screen.battle
      b:useMove(gren, b.enemy, "TACKLE")
      screen:pushAll(b:takeEvents())
      local frame = 0
      for f = 1, 500 do
        if gren.species == "GRENINJA_ASH" then seen = true end
        if f % 12 == 0 then U.tap(game, "a") end
        U.wait(1)
        if f % 3 == 0 and frame < 90 then frame = frame + 1; shot(("g_%02d"):format(frame)) end
        if #(screen.queue or {}) == 0 and not screen.anim and f > 150 then break end
      end
      -- (the battle ends the way it does for a player: A until its screen is gone)
      for f = 1, 1500 do
        if game.stack:top() ~= screen then break end
        if f % 10 == 0 then U.tap(game, "a") end
        U.wait(1)
      end
      log("the battle screen closed by itself: " .. tostring(game.stack:top() ~= screen))
    end
    check(not seen, "knocking out a wild Pokemon (the battle ends), it stays Greninja")
    while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
    U.wait(40)
    log("after the battle: " .. tostring(gren.species))
    check(gren.species == "GRENINJA", "after the battle it is Greninja again (" .. tostring(gren.species) .. ")")
  end
  log(("%d failures"):format(fails))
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
