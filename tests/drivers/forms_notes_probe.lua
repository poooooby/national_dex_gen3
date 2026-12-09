-- Driver: what the screens say about a form (Gen 3). A new game with a Shaymin, a trimmed Furfrou,
-- an unbound Hoopa, a fused Kyurem and a Greninja:
--   the summary of each (n_<name>_info / _page2: "5 DAYS LEFT", "3 DAYS LEFT", "WITH RESHIRAM");
--   the party screen opened to use the Gracidea, the Grooming Clippers, the DNA Splicers, the
--   Ability Patch and Ash's Cap (p_<item>: ABLE / NOT ABLE by each Pokemon).
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/forms_notes_probe.lua love .

local function body(game, log)
  local U = require("tests.drivers.util")
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do
      if pred() then return true end
      U.wait(1)
    end
    return pred() and true or false
  end
  local function shot(name) log("shot", name, U.shot(game, dir .. "/" .. name .. ".png") and "ok" or "MISSING") end
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "FORM", gender = 0 })
  U.wait(240)

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local Pokemon = require("src.core.game3.pokemon")
  local ItemUse = require("src.core.game3.item_use")
  local Bag = require("src.core.game3.bag")
  local s0 = Runtime.getSession()
  local nd = game.mods.exports.national_dex_gen3
  check(nd and nd._forms ~= nil, "form changes are loaded")
  if not (nd and nd._forms) then return end
  local G = nd._forms
  local F = G.forms()
  local function slot(id) return nd.slotOf(id) end
  if nd._formsFx then nd._formsFx.choose, nd._formsFx.scene = nil, function() return false end end
  local function is(mon, id) return Pokemon.speciesOf(mon) == slot(id) end

  s0.party = {}
  for _, id in ipairs({ "SHAYMIN", "FURFROU", "HOOPA", "KYUREM", "RESHIRAM", "GRENINJA" }) do
    Party.giveMon(s0, slot(id), 50)
  end
  local shaymin, furfrou, hoopa, kyurem, _, greninja = unpack(s0.party)
  s0.bag = s0.bag or Bag.new()
  for _, id in ipairs({ 970, 973, 979, 983, 984, 985 }) do Bag.add(s0.bag, id, 2) end

  -- before anything is used: who each item is for
  -- (the Gracidea does nothing at night: then Shaymin is not able either)
  local day = F.refused(F.itemRule(shaymin, "gracidea"), shaymin) == nil
  log("  by day:", tostring(day))
  check(G.ableWith(970, shaymin) == day and G.ableWith(970, furfrou) == false, "the Gracidea: Shaymin able by day, Furfrou not")
  check(G.ableWith(983, furfrou) == true and G.ableWith(983, shaymin) == false, "the Grooming Clippers: Furfrou able")
  check(G.ableWith(979, kyurem) == true and G.ableWith(979, hoopa) == false, "the DNA Splicers: Kyurem able (Reshiram is there)")
  check(G.ableWith(984, greninja) == true, "the Ability Patch: Greninja able")
  check(G.ableWith(985, greninja) == true and G.ableWith(985, kyurem) == false, "Ash's Cap: Greninja only")
  check(G.ableWith(1, shaymin) == nil, "a Master Ball is not ours to answer for")
  check(is(shaymin, "SHAYMIN") and is(kyurem, "KYUREM") and #s0.party == 6, "asking changed nothing")

  local PartyMenu = require("src.ui.game3.party_menu")
  local function party(name, item)
    PartyMenu.show(s0.party, s0.moveOverlay, { session = s0, bag = s0.bag, item = item, mode = "use" })
    U.wait(60)
    shot(name)
    local d1 = PartyMenu.slotDescription and PartyMenu.slotDescription(1)
    log("  first slot's label:", tostring(d1 ~= nil))
    pcall(PartyMenu.close)
    U.wait(20)
    return d1 ~= nil
  end
  check(party("p_gracidea", 970), "the party screen labels each Pokemon for the Gracidea")
  party("p_clippers", 983)
  party("p_splicers", 979)
  party("p_patch", 984)
  party("p_cap", 985)
  PartyMenu.show(s0.party, s0.moveOverlay, { session = s0, bag = s0.bag, item = 13, mode = "use" })
  U.wait(30)
  check(PartyMenu._minigameEligible == nil, "a Potion keeps the party screen's own look")
  shot("p_potion")
  pcall(PartyMenu.close)
  U.wait(20)

  -- the forms, then their summaries
  local function use(id, index)
    local ok, kind, text = pcall(ItemUse.useField, s0, s0.bag, id, index)
    log(("  use %d on %d -> %s %s %s"):format(id, index, tostring(ok), tostring(kind),
      type(text) == "table" and table.concat(text, " / ") or tostring(text)))
  end
  use(983, 2)
  use(973, 3)
  use(979, 4)
  check(not is(furfrou, "FURFROU"), "Furfrou is trimmed")
  check(is(hoopa, "HOOPA_UNBOUND"), "Hoopa is Unbound")
  check(is(kyurem, "KYUREM_WHITE") and #s0.party == 5, "Kyurem is fused")
  check(F.noteText(furfrou) == "5 DAYS LEFT", "Furfrou's note (" .. tostring(F.noteText(furfrou)) .. ")")
  check(F.noteText(hoopa) == "3 DAYS LEFT", "Hoopa's note (" .. tostring(F.noteText(hoopa)) .. ")")
  check(F.noteText(kyurem) == "WITH RESHIRAM", "Kyurem's note (" .. tostring(F.noteText(kyurem)) .. ")")
  check(F.noteText(shaymin) == nil, "Shaymin has none")
  check(G.ableWith(979, kyurem) == true, "the DNA Splicers split it again: able")

  local SummaryMenu = require("src.ui.game3.summary_menu")
  for i, name in ipairs({ "shaymin", "furfrou", "hoopa", "kyurem" }) do
    SummaryMenu.openMenu(s0.party, i, { playerState = s0, session = s0 })
    U.wait(50)
    shot("n_" .. name .. "_info")
    U.tap(game, "right")
    U.wait(40)
    shot("n_" .. name .. "_page2")
    U.tap(game, "b")
    U.wait(40)
    pcall(SummaryMenu.close)
    U.wait(10)
  end
  party("p_splicers_fused", 979)

  -- the Pokedex FORMS page's grid (src/dex_forms.lua drawGrid, with the page's own state: the
  -- pictures, and how each form is reached), drawn into a picture of its own: h_<name>.png
  do
    local which = require("src.core.GameVersion").current
    local frlg = tostring(which):find("firered", 1, true) or tostring(which):find("leafgreen", 1, true)
    local okP, Pokedex = pcall(require, frlg and "src.ui.game3.pokedex" or "src.ui.game3.rse.pokedex")
    local live = okP and (Pokedex.__nationalDexCopy or Pokedex)
    local stF = live and live.__nationalDexFormsState
    check(stF ~= nil and type(stF.hints) == "table", "the FORMS page has its hints")
    if stF and stF.hints then
      check(stF.hints.SHAYMIN_SKY == "GRACIDEA" and stF.hints.ZACIAN_CROWNED == "HOLD RUSTED SWORD"
        and stF.hints.AEGISLASH_BLADE == "IN BATTLE" and stF.hints.KELDEO_RESOLUTE == "KNOWS SECRET SWORD",
        "Shaymin: Gracidea; Zacian: its Sword; Aegislash: in battle; Keldeo: its move")
      local DexForms = dofile("mods/national_dex_gen3/src/dex_forms.lua")
      local ink = { fg = { 64 / 255, 64 / 255, 64 / 255, 1 }, shadow = { 216 / 255, 216 / 255, 200 / 255, 1 } }
      for _, row in ipairs({ { "shaymin", 492 }, { "rotom", 479 }, { "zacian", 888 }, { "deerling", 585 }, { "arceus", 493 }, { "genesect", 649 }, { "burmy", 412 }, { "furfrou", 676 } }) do
        local forms = stF.byDex[row[2]]
        check(forms ~= nil, row[1] .. " has forms on the page")
        if forms then
          local canvas = love.graphics.newCanvas(240, 160)
          canvas:setFilter("nearest", "nearest")
          love.graphics.push("all")
          love.graphics.setCanvas(canvas)
          love.graphics.origin()
          love.graphics.clear(248 / 255, 248 / 255, 240 / 255, 1)
          local okD, errD = pcall(DexForms.drawGrid, forms, { x = 4, y = 38, w = 232, h = 118 }, stF.artFor, ink, require, stF.hints, stF.shortHints)
          love.graphics.setCanvas()
          love.graphics.pop()
          check(okD, row[1] .. ": the grid draws " .. tostring(errD or ""))
          local big = love.graphics.newCanvas(720, 480)
          love.graphics.push("all")
          love.graphics.setCanvas(big)
          love.graphics.origin()
          love.graphics.setColor(1, 1, 1, 1)
          love.graphics.draw(canvas, 0, 0, 0, 3, 3)
          love.graphics.setCanvas()
          love.graphics.pop()
          local fd = big:newImageData():encode("png")
          local f = io.open(dir .. "/h_" .. row[1] .. ".png", "wb")
          if f then f:write(fd:getString()); f:close() end
        end
      end
    end
  end

  -- a battle: Zacian with the Rusted Sword enters Crowned, and its Iron Head is Behemoth Blade
  do
    local held = {}
    for _, row in ipairs(dofile("mods/national_dex_gen3/data/held_items.lua")) do held[row.slug] = row.index end
    s0.party = {}
    Party.giveMon(s0, slot("ZACIAN"), 50)
    Party.giveMon(s0, Pokemon.speciesFromNational(25), 50)
    local zac = s0.party[1]
    zac.moves, zac.pp = { 33, 359, 0, 0 }, { 35, 15, 0, 0 }
    zac.item, zac.heldItem = held["rusted-sword"], held["rusted-sword"]
    check(held["rusted-sword"] ~= nil, "the Rusted Sword is an item")
    local BattleBridge = require("src.core.game3.battle_bridge")
    local Battle = require("src.core.game3.battle")
    local Anim = require("src.core.game3.battle.anim")
    local Ui = require("src.core.game3.battle.ui")
    local started, serr = BattleBridge.startWild(Runtime._mod, game,
      { species = Pokemon.speciesFromNational(143), level = 70 }, { fade = false })
    check(started == true, "wild battle started " .. tostring(serr or ""))
    if started then
      local function toMenu()
        for _ = 1, 6000 do
          if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() then return true end
          if not Battle.isActive() then return false end
          if Ui.dialogPending and Ui.dialogPending() then U.tap(game, "a") else U.wait(1) end
        end
        return false
      end
      check(toMenu(), "battle reached the action menu")
      local st = Battle._st
      check(st.player.species == slot("ZACIAN_CROWNED"), "Zacian entered Crowned (" .. tostring(st.player.species) .. ")")
      check(Pokemon.moveIdAt(st.player.mon, 2) == 778, "its second move is Behemoth Blade (" .. tostring(Pokemon.moveIdAt(st.player.mon, 2)) .. ")")
      shot("z_menu")
      local BattleAPI = require("src.battle.game3.BattleAPI")
      local bapi = BattleAPI.new(game)
      local nextId, frame, chose = 0, 0, false
      local hp = st.enemy.mon.hp
      for n = 1, 2400 do
        U.wait(1)
        if not Battle.isActive() then break end
        local sn = bapi:snapshot()
        local p = sn and sn.prompt
        if Ui._mode == "moves" and frame == 0 then frame = 1; shot("z_moves") end
        if chose and n % 10 == 0 and frame < 30 then
          frame = frame + 1
          U.shot(game, ("%s/z_%02d.png"):format(dir, frame))
        end
        if chose and Ui._mode == "menu" and not Anim.busy() then break end
        if p == "advance" then U.tap(game, "a"); U.wait(4)
        elseif not chose and Ui._mode == "menu" then
          nextId = nextId + 1
          bapi:submit({ id = nextId, revision = sn.revision, kind = "menu", choice = "fight" })
        elseif not chose and Ui._mode == "moves" then
          U.wait(20); shot("z_moves")
          sn = bapi:snapshot()
          nextId = nextId + 1
          chose = bapi:submit({ id = nextId, revision = sn.revision, kind = "move", slot = 2 }) and true or false
        end
      end
      check(st.enemy.mon.hp < hp, "Behemoth Blade hit (" .. tostring(hp) .. " -> " .. tostring(st.enemy.mon.hp) .. ")")
      check(zac.moves[2] == 359, "the party's Zacian still knows Iron Head")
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
