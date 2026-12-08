-- Driver: the other form changes (data/form_changes.lua) on Red / Gold in the real engine.
--   a fusion through the game's own item code, SAVED AND LOADED BACK with its partner (the real
--   save file of the shadow engine folder), then split; Arceus and a Plate; the Rotom Catalog;
--   a wild battle: Aegislash attacks (Blade Forme, frames <version>_f_NN.png) and uses King's Shield.
--   SHOT_DIR=<dir> POKEPORT_VERSION=red POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_forms_more_probe.lua love .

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
  forms.isNight = function() return false end
  -- (the Catalog's list and the scenes are gen12_forms_fx_probe.lua's: here the rules, stepped)
  if nd._formsFx then nd._formsFx.choose, nd._formsFx.scene = nil, function() return false end end

  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local function make(id, lv) return Mon.new(data, id, lv or 50) end
  local function use(item, mon)
    if gen == 1 then return (require("src.inventory.ItemEffects").use(data, save, item, mon)) end
    local rec = require("src.core.gen2.ItemEffects").recordFor(item, data)
    local out = rec.use({ mon = mon, item = item, data = data })
    return out.used and (out.keep and "kept" or "consumed") or "failed"
  end
  local function knows(m, id)
    for _, slot in ipairs(m.moves or {}) do if slot.id == id then return true end end
    return false
  end
  local Screens = require("src.ui.Screens")
  local function summary(name, index)
    if gen == 1 then Screens.push(game, "SummaryMenu", save.party[index or 1])
    else Screens.push(game, "Gen2SummaryMenu", { party = save.party, index = index or 1, onClose = function() end }) end
    U.wait(40); shot(name)
    while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
    U.wait(20)
  end

  -- ---- a fusion, saved and loaded back
  local kyu, resh = make("KYUREM"), make("RESHIRAM")
  kyu.moves = { { id = "SCARY_FACE", pp = 10, maxPp = 10 }, { id = "GLACIATE", pp = 10, maxPp = 10 } }
  resh.nickname = "PARTNER"
  local reshDvs = {}
  for k, v in pairs(resh.dvs or {}) do reshDvs[k] = v end
  save.party = { kyu, resh }
  check(use("DNA_SPLICERS", kyu) == "kept" and kyu.species == "KYUREM_WHITE", "the DNA Splicers fuse Kyurem and Reshiram")
  check(#save.party == 1, "Reshiram left the party")
  check(knows(kyu, "FUSION_FLARE") and knows(kyu, "ICE_BURN"), "its moves became Fusion Flare and Ice Burn")
  summary("a_kyurem_white")
  local back
  if gen == 1 then
    local SaveData = require("src.core.SaveData")
    SaveData.save(save)
    back = SaveData.load(version)
  else
    local Save = require("src.core.gen2.Save")
    check(Save.save(save) ~= false, "saved")
    back = Save.load(version)
  end
  local m = back and back.party and back.party[1]
  check(m and m.species == "KYUREM_WHITE", "the saved file's first Pokemon is White Kyurem (" .. tostring(m and m.species) .. ")")
  local bag = m and type(m.extra) == "table" and m.extra.national_dex_gen3
  local partner = type(bag) == "table" and bag.fused
  check(type(partner) == "table" and partner.species == "RESHIRAM", "its partner is in the save, with it (" .. tostring(partner and partner.species) .. ")")
  if type(partner) == "table" then
    check(partner.nickname == "PARTNER", "the partner's nickname is saved (" .. tostring(partner.nickname) .. ")")
    check(partner.level == resh.level, "its level (" .. tostring(partner.level) .. ")")
    local same = type(partner.dvs) == "table"
    for k, v in pairs(reshDvs) do if not (same and partner.dvs[k] == v) then same = false end end
    check(same, "its DVs")
    check(type(partner.moves) == "table" and #partner.moves == #resh.moves and #partner.moves > 0, "and its moves (" .. tostring(partner.moves and #partner.moves) .. ")")
    -- the loaded Pokemon splits as the live one does
    local saved = save.party
    save.party = { m }
    check(use("DNA_SPLICERS", m) == "kept" and m.species == "KYUREM" and save.party[2] == partner, "the loaded Kyurem splits and gives Reshiram back")
    save.party = saved
  end
  check(use("DNA_SPLICERS", kyu) == "kept" and kyu.species == "KYUREM" and save.party[2] == resh, "the live pair splits too")

  -- ---- a held item, and the Catalog
  local arc = make("ARCEUS")
  save.party = { arc, make("ROTOM") }
  -- (a free move slot: with four moves the appliance's move is not learned)
  save.party[2].moves = { { id = "THUNDERSHOCK", pp = 30, maxPp = 30 } }
  if gen == 1 then
    arc.extra = arc.extra or {}
    arc.extra.national_dex_gen3 = arc.extra.national_dex_gen3 or {}
    arc.extra.national_dex_gen3.item = "FLAME_PLATE"
  else
    arc.item = "FLAME_PLATE"
  end
  for _ = 1, 8 do game.mods.events:emit("world.stepped", {}) end
  forms.tick()
  check(arc.species == "ARCEUS_FIRE", "holding the Flame Plate, Arceus is the Fire form (" .. tostring(arc.species) .. ")")
  summary("b_arceus_fire")
  check(use("ROTOM_CATALOG", save.party[2]) == "kept" and save.party[2].species == "ROTOM_HEAT", "the Rotom Catalog makes Heat Rotom")
  check(knows(save.party[2], "OVERHEAT"), "which learns Overheat")
  summary("c_rotom_heat", 2)

  -- ---- a battle: Aegislash's stances
  local aegis = make("AEGISLASH")
  aegis.moves = { { id = "TACKLE", pp = 35, maxPp = 35 }, { id = "KINGS_SHIELD", pp = 10, maxPp = 10 } }
  save.party = { aegis, make("PIDGEY") }
  if gen == 1 then
    local BattleState = require("src.battle.BattleState")
    local battle = BattleState.newWild(game, "MAGIKARP", 60)
    battle.onFinish = function() end
    game.overworld:pushBattle(battle)
    local function toMenu()
      for _ = 1, 600 do
        if battle.phase == "menu" then return true end
        U.tap(game, "a"); U.wait(4)
      end
      return battle.phase == "menu"
    end
    check(toMenu(), "the battle reaches its menu")
    check(battle.player.def == data.pokemon.AEGISLASH, "Aegislash enters in Shield Forme")
    shot("d_shield")
    local function turn(index, prefix)
      battle:resolveTurn(battle.player.curMoves[index])
      local frame = 0
      for f = 1, 700 do
        if (battle.phase == "menu" and f > 10) or battle.result then break end
        if f % 5 == 0 then U.tap(game, "a") end
        U.wait(1)
        if f % 10 == 0 and frame < 24 then frame = frame + 1; shot(("%s_%02d"):format(prefix, frame)) end
      end
    end
    turn(1, "f")
    check(not battle.result, "the battle goes on")
    check(battle.player.def == data.pokemon.AEGISLASH_BLADE, "after attacking the battler is Blade Forme (" .. tostring(battle.player.def and battle.player.def.id) .. ")")
    check(aegis.species == "AEGISLASH", "the Pokemon itself stays Aegislash")
    shot("e_blade")
    turn(2, "g")
    check(battle.player.def == data.pokemon.AEGISLASH, "after King's Shield it is Shield Forme (" .. tostring(battle.player.def and battle.player.def.id) .. ")")
    shot("h_shield_again")
  else
    local wild = Mon.new(data, "MAGIKARP", 60)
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
    check(b.player == aegis and aegis.species == "AEGISLASH", "Aegislash enters in Shield Forme")
    U.wait(30); shot("d_shield")
    local function turn(id, prefix)
      b:useMove(aegis, b.enemy, id)
      screen:pushAll(b:takeEvents())
      local frame = 0
      for f = 1, 400 do
        if f % 8 == 0 then U.tap(game, "a") end
        U.wait(1)
        if f % 10 == 0 and frame < 20 then frame = frame + 1; shot(("%s_%02d"):format(prefix, frame)) end
        if #(screen.queue or {}) == 0 and f > 120 then break end
      end
    end
    turn("TACKLE", "f")
    check(aegis.species == "AEGISLASH_BLADE" and aegis.volatile.preTransform.species == "AEGISLASH",
      "after attacking it is Blade Forme for the battle (" .. tostring(aegis.species) .. ")")
    shot("e_blade")
    turn("KINGS_SHIELD", "g")
    check(aegis.species == "AEGISLASH", "after King's Shield it is Shield Forme (" .. tostring(aegis.species) .. ")")
    shot("h_shield_again")
  end
  while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
  U.wait(30)
  check(aegis.species == "AEGISLASH", "after the battle the party's Aegislash is Shield Forme (" .. tostring(aegis.species) .. ")")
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
