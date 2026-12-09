-- Driver: what the screens say about a form, and the two battle moves, on Red / Gold in the real
-- engine:
--   exports.forms.usable for each item, without changing anything;
--   a trimmed Furfrou, an unbound Hoopa and a fused Kyurem: their summary's line (<version>_n_*);
--   the Pokedex FORMS page of Shaymin and Rotom, with how each form is reached (<version>_h_*);
--   a wild battle: Zacian with the Rusted Sword enters Crowned, its Iron Head is Behemoth Blade
--   (<version>_z_*: the move menu, the attack).
--   SHOT_DIR=<dir> POKEPORT_VERSION=red POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_forms_notes_probe.lua love .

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
  check(forms ~= nil and nd.forms ~= nil, "form changes are loaded, with their exports")
  if not (forms and nd.forms) then return end
  forms.isNight = function() return false end
  if nd._formsFx then nd._formsFx.choose, nd._formsFx.scene = nil, function() return false end end
  local base = game.stack:top()
  local function popTo()
    while #(game.stack.states or {}) > 1 and game.stack:top() ~= base and game.stack:top() ~= game.overworld do
      game.stack:pop()
    end
    U.wait(20)
  end

  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local function make(id, lv) return Mon.new(data, id, lv or 50) end
  local function use(item, mon)
    if gen == 1 then return (require("src.inventory.ItemEffects").use(data, save, item, mon)) end
    local rec = require("src.core.gen2.ItemEffects").recordFor(item, data)
    local out = rec.use({ mon = mon, item = item, data = data })
    return out.used and (out.keep and "kept" or "consumed") or "failed"
  end
  local Screens = require("src.ui.Screens")

  local shaymin, furfrou, hoopa, kyurem, resh, gren = make("SHAYMIN"), make("FURFROU"), make("HOOPA"),
    make("KYUREM"), make("RESHIRAM"), make("GRENINJA")
  save.party = { shaymin, furfrou, hoopa, kyurem, resh, gren }
  local able = nd.forms.usable
  check(able("GRACIDEA", shaymin) == true and able("GRACIDEA", furfrou) == false, "the Gracidea: Shaymin able, Furfrou not")
  check(able("GROOMING_CLIPPERS", furfrou) == true and able("GROOMING_CLIPPERS", hoopa) == false, "the Grooming Clippers: Furfrou")
  check(able("DNA_SPLICERS", kyurem) == true and able("DNA_SPLICERS", resh) == false, "the DNA Splicers: Kyurem (Reshiram is there)")
  check(able("ABILITY_PATCH", gren) == true, "the Ability Patch: Greninja")
  check(able("ASHS_CAP", gren) == true and able("ASHS_CAP", kyurem) == false, "Ash's Cap: Greninja only")
  check(able("POTION", shaymin) == nil, "a Potion is not ours to answer for")
  check(shaymin.species == "SHAYMIN" and kyurem.species == "KYUREM" and #save.party == 6, "asking changed nothing")

  use("GROOMING_CLIPPERS", furfrou)
  use("PRISON_BOTTLE", hoopa)
  use("DNA_SPLICERS", kyurem)
  check(furfrou.species ~= "FURFROU", "Furfrou is trimmed (" .. tostring(furfrou.species) .. ")")
  check(hoopa.species == "HOOPA_UNBOUND", "Hoopa is Unbound")
  check(kyurem.species == "KYUREM_WHITE" and #save.party == 5, "Kyurem is fused")
  check(nd.forms.note(furfrou) == "5 DAYS LEFT", "Furfrou's note (" .. tostring(nd.forms.note(furfrou)) .. ")")
  check(nd.forms.note(hoopa) == "3 DAYS LEFT", "Hoopa's note (" .. tostring(nd.forms.note(hoopa)) .. ")")
  check(nd.forms.note(kyurem) == "WITH RESHIRAM", "Kyurem's note (" .. tostring(nd.forms.note(kyurem)) .. ")")
  check(nd.forms.note(kyurem, true) == "W/RESHIRAM", "(short: " .. tostring(nd.forms.note(kyurem, true)) .. ")")
  check(nd.forms.note(furfrou, true) == "5D LEFT", "(short: " .. tostring(nd.forms.note(furfrou, true)) .. ")")
  check(nd.forms.note(shaymin) == nil, "Shaymin has none")

  -- the summary's page that carries it
  for i, name in ipairs({ "shaymin", "furfrou", "hoopa", "kyurem" }) do
    if gen == 1 then
      Screens.push(game, "SummaryMenu", save.party[i])
      U.wait(40)
      U.tap(game, "a"); U.wait(30)
      U.tap(game, "a"); U.wait(30)
    else
      Screens.push(game, "Gen2SummaryMenu", { party = save.party, index = i, onClose = function() end })
      U.wait(40)
      local top = game.stack:top()
      if top then top.page = 3 end
      U.wait(20)
    end
    shot("n_" .. name)
    popTo()
  end

  if gen == 1 then
    local Sprites = require("src.pokemon.Sprites")
    for _, id in ipairs({ "SHAYMIN", "SHAYMIN_SKY", "ROTOM_HEAT" }) do
      log("  picture of", id, "dex:", tostring((Sprites.path(data, id, "front", { kind = "dex" }))), "plain:",
        tostring((Sprites.path(data, id, "front"))))
    end
  end
  -- the Pokedex FORMS page
  local dex = save.pokedex
  for _, id in ipairs({ "SHAYMIN", "ROTOM", "ZACIAN", "BURMY" }) do
    for _, k in ipairs({ "seen", "caught", "owned" }) do
      if type(dex[k]) == "table" then dex[k][id] = true end
    end
  end
  for _, id in ipairs({ "SHAYMIN", "ROTOM", "ZACIAN", "BURMY" }) do
    if gen == 1 then
      Screens.push(game, "PokedexMenu")
      U.wait(10)
      Screens.push(game, "DexEntryMenu", id)
      local page
      -- (a long entry has more text to page through first)
      for _ = 1, 160 do
        local top = game.stack:top()
        if top and top.list and top.entry then page = top break end
        U.tap(game, "a"); U.wait(15)
      end
      check(page ~= nil, id .. ": its FORMS page opens")
      U.wait(10); shot("h_" .. id:lower())
      if page and #page.list > 1 then U.tap(game, "down"); U.wait(10); shot("h_" .. id:lower() .. "_2") end
    else
      Screens.push(game, "Gen2PokedexMenu", { entrySpecies = id, onClose = function() game.stack:pop() end })
      U.wait(60)
      local m = game.stack:top()
      if m and m.view == "entry" then
        m.page = 2
        U.tap(game, "a"); U.wait(20)
        check(m.page == 3, id .. ": PAGE goes on to its forms")
        shot("h_" .. id:lower())
        U.tap(game, "down"); U.wait(15); shot("h_" .. id:lower() .. "_2")
      else
        check(false, id .. ": Gold's Pokedex opened on its entry (" .. tostring(m and m.view) .. ")")
      end
    end
    popTo()
  end

  -- ---- a battle: Crowned Zacian's Behemoth Blade
  local zac = make("ZACIAN")
  zac.moves = { { id = "TACKLE", pp = 35, maxPp = 35 }, { id = "IRON_HEAD", pp = 15, maxPp = 15 } }
  if gen == 1 then
    zac.extra = zac.extra or {}
    zac.extra.national_dex_gen3 = zac.extra.national_dex_gen3 or {}
    zac.extra.national_dex_gen3.item = "RUSTED_SWORD"
  else
    zac.item = "RUSTED_SWORD"
  end
  check(data.items.RUSTED_SWORD ~= nil, "the Rusted Sword is an item")
  save.party = { zac, make("PIDGEY") }
  if gen == 1 then
    local BattleState = require("src.battle.BattleState")
    local battle = BattleState.newWild(game, "SNORLAX", 70)
    battle.onFinish = function() end
    game.overworld:pushBattle(battle)
    local function toMenu()
      for _ = 1, 700 do
        if battle.phase == "menu" then return true end
        U.tap(game, "a"); U.wait(4)
      end
      return battle.phase == "menu"
    end
    check(toMenu(), "the battle reaches its menu")
    check(battle.player.def == data.pokemon.ZACIAN_CROWNED, "Zacian entered Crowned (" .. tostring(battle.player.def and battle.player.def.id) .. ")")
    local second = battle.player.curMoves[2]
    check(second and second.id == "BEHEMOTH_BLADE", "its second move is Behemoth Blade (" .. tostring(second and second.id) .. ")")
    check(zac.moves[2].id == "IRON_HEAD", "the Pokemon still knows Iron Head")
    shot("z_menu")
    local hp = battle.enemy.mon.hp
    battle:resolveTurn(battle.player.curMoves[2])
    local frame = 0
    for f = 1, 700 do
      if (battle.phase == "menu" and f > 10) or battle.result then break end
      if f % 5 == 0 then U.tap(game, "a") end
      U.wait(1)
      if f % 10 == 0 and frame < 16 then frame = frame + 1; shot(("z_%02d"):format(frame)) end
    end
    check(battle.enemy.mon.hp < hp, "Behemoth Blade hit (" .. hp .. " -> " .. tostring(battle.enemy.mon.hp) .. ")")
  else
    local wild = Mon.new(data, "SNORLAX", 70)
    assert(game.world:startBattle({ wild = wild }), "startBattle failed")
    local screen
    for _ = 1, 900 do
      local top = game.stack:top()
      if top and top.battle then screen = top break end
      U.wait(1)
    end
    assert(screen, "no battle screen")
    for _ = 1, 60 do
      if screen.showPlayerHud and #(screen.queue or {}) == 0 then break end
      U.tap(game, "a"); U.wait(8)
    end
    local b = screen.battle
    U.wait(40)
    check(zac.species == "ZACIAN_CROWNED", "Zacian entered Crowned (" .. tostring(zac.species) .. ")")
    check(zac.moves[2] and zac.moves[2].id == "BEHEMOTH_BLADE", "its second move is Behemoth Blade (" .. tostring(zac.moves[2] and zac.moves[2].id) .. ")")
    shot("z_menu")
    local hp = b.enemy.hp
    b:useMove(zac, b.enemy, "BEHEMOTH_BLADE")
    screen:pushAll(b:takeEvents())
    local frame = 0
    for f = 1, 400 do
      if f % 8 == 0 then U.tap(game, "a") end
      U.wait(1)
      if f % 10 == 0 and frame < 16 then frame = frame + 1; shot(("z_%02d"):format(frame)) end
      if #(screen.queue or {}) == 0 and f > 120 then break end
    end
    check(b.enemy.hp < hp, "Behemoth Blade hit (" .. tostring(hp) .. " -> " .. tostring(b.enemy.hp) .. ")")
    pcall(function() b:endBattle("win") end)
  end
  while #(game.stack.states or {}) > 1 and game.stack:top() ~= game.overworld do game.stack:pop() end
  U.wait(30)
  check(zac.species == "ZACIAN" and zac.moves[2].id == "IRON_HEAD", "after the battle it is the Hero with Iron Head (" ..
    tostring(zac.species) .. ", " .. tostring(zac.moves[2] and zac.moves[2].id) .. ")")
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
