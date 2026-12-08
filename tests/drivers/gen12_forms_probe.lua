-- Driver: form changes (src/forms/) on Red / Gold in the real engine. A Shaymin: the Gracidea
-- through the game's own item code (refused at night, working by day; summary shots), the PC,
-- then a wild battle as Sky Forme, frozen: frames of the picture and line as it turns back
-- (<version>_f_NN.png), and the presenter's "active" form shown and put back.
--   SHOT_DIR=<dir> POKEPORT_VERSION=red POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_forms_probe.lua love .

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
  local forms = nd and nd._forms
  check(forms ~= nil, "form changes are loaded")
  if not forms then return end
  local night = false
  forms.isNight = function() return night end

  local LAND, SKY, ITEM = "SHAYMIN", "SHAYMIN_SKY", "GRACIDEA"
  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local mon = Mon.new(data, LAND, 40)
  mon.moves = { { id = "TACKLE", pp = 35, maxPp = 35 } }
  save.party = { mon, Mon.new(data, "PIDGEY", 40) }
  local use
  if gen == 1 then
    local ItemEffects = require("src.inventory.ItemEffects")
    use = function() return (ItemEffects.use(data, save, ITEM, mon)) end
  else
    local rec = require("src.core.gen2.ItemEffects").recordFor(ITEM, data)
    use = function() local out = rec.use({ mon = mon, item = ITEM, data = data }); return out.used and "kept" or "failed" end
  end
  local Screens = require("src.ui.Screens")
  local function summary(name)
    if gen == 1 then Screens.push(game, "SummaryMenu", mon)
    else Screens.push(game, "Gen2SummaryMenu", { party = save.party, index = 1, onClose = function() end }) end
    U.wait(40); shot(name)
    while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
    U.wait(20)
  end

  summary("a_land")
  night = true
  check(use() == "failed" and mon.species == LAND, "at night the Gracidea does nothing")
  night = false
  check(use() == "kept" and mon.species == SKY, "by day Shaymin is Sky Forme")
  summary("b_sky")

  -- the PC, as each game's box menu stores a Pokemon
  if gen == 1 then
    local Boxes = require("src.pokemon.Boxes")
    table.remove(save.party, 1)
    table.insert(Boxes.active(save), mon)
    require("src.world.PikachuFollower").modifyHappiness(save, "DEPOSITED", mon)
    check(mon.species == LAND, "a deposit turns it back to Land Forme")
    local box = Boxes.active(save)
    table.remove(box, #box)
    table.insert(save.party, 1, mon)
  else
    local Boxes = require("src.core.gen2.Boxes")
    local ok, why = Boxes.deposit(save, 1, nil, data)
    log("deposit:", tostring(ok), tostring(why))
    check(mon.species == LAND, "a deposit turns it back to Land Forme")
    for _, box in pairs(save.boxes or {}) do
      if type(box) == "table" then
        for i = #box, 1, -1 do if box[i] == mon then table.remove(box, i) end end
      end
    end
    if save.party[1] ~= mon then table.insert(save.party, 1, mon) end
  end
  check(use() == "kept" and mon.species == SKY, "Sky Forme for the battle")

  local Present = nd._formsBattle
  if gen == 1 then
    local BattleState = require("src.battle.BattleState")
    local battle = BattleState.newWild(game, "RATTATA", 3)
    battle.onFinish = function() end
    game.overworld:pushBattle(battle)
    local function toMenu()
      for _ = 1, 400 do
        if battle.phase == "menu" then return true end
        U.tap(game, "a"); U.wait(4)
      end
      return battle.phase == "menu"
    end
    check(toMenu(), "the battle reaches its menu")
    check(battle.player.def == data.pokemon[SKY], "the battler is Sky Forme")
    shot("d_battle_sky")
    require("src.battle.StatusRegistry").inflict(battle, battle.player, "FRZ", {})
    battle:resolveTurn(battle.player.curMoves[1])
    local frame = 0
    for f = 1, 500 do
      if battle.phase == "menu" or battle.result then break end
      if f % 5 == 0 then U.tap(game, "a") end
      U.wait(1)
      if f % 10 == 0 and frame < 30 then frame = frame + 1; shot(("f_%02d"):format(frame)) end
    end
    check(mon.species == LAND, "frozen: the Pokemon is Land Forme")
    check(battle.player.def == data.pokemon[LAND], "and the battler")
    shot("e_battle_land")
    if Present and not battle.result then
      Present.show(battle, battle.player, SKY, nil, { scope = "active" })
      for _ = 1, 30 do U.wait(1) end
      check(battle.player.def == data.pokemon[SKY] and mon.species == LAND, "an active form: on the battler only")
      shot("p_active_sky")
      Present.restore(battle, battle.player, nil)
      for _ = 1, 30 do U.wait(1) end
      check(battle.player.def == data.pokemon[LAND], "and put back")
      shot("p_active_land")
    end
  else
    local wild = Mon.new(data, "RATTATA", 3)
    assert(game.world:startBattle({ wild = wild }), "startBattle failed")
    local screen
    for _ = 1, 900 do
      local top = game.stack:top()
      if top and top.battle then screen = top break end
      U.wait(1)
    end
    assert(screen, "no battle screen")
    for _ = 1, 40 do
      if screen.showPlayerHud then break end
      U.tap(game, "a"); U.wait(8)
    end
    local b = screen.battle
    check(b.player == mon and mon.species == SKY, "the battler is Sky Forme")
    U.wait(30); shot("d_battle_sky")
    b:applyStatus(mon, "freeze")
    check(mon.species == LAND, "frozen: the Pokemon is Land Forme")
    screen:pushAll(b:takeEvents())
    local held = screen.shownMon and screen.shownMon.player
    check(held and held.species == SKY, "the screen holds Sky Forme's picture until the line (" .. tostring(held and held.species) .. ")")
    local frame = 0
    for f = 1, 300 do
      if f % 8 == 0 then U.tap(game, "a") end
      U.wait(1)
      if f % 10 == 0 and frame < 16 then frame = frame + 1; shot(("f_%02d"):format(frame)) end
      if #(screen.queue or {}) == 0 and f > 120 then break end
    end
    shot("e_battle_land")
    local now = screen.shownMon and screen.shownMon.player
    check(now and now.species == LAND, "then shows Land Forme (" .. tostring(now and now.species) .. ")")
    if Present then
      Present.show(b, mon, SKY, "SHAYMIN changed Forme!", { scope = "active" })
      screen:pushAll(b:takeEvents())
      for f = 1, 120 do if f % 8 == 0 then U.tap(game, "a") end U.wait(1) end
      check(mon.species == SKY and mon.volatile.preTransform.species == LAND, "an active form: for the battle only")
      shot("p_active_sky")
      b:clearVolatile(mon)
      check(mon.species == LAND, "the engine's way out puts it back")
    end
  end
  while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
  U.wait(30)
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
