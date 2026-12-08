-- Driver: the other form changes (data/form_changes.lua) in a real Gen 3 game. A new game with an
-- Arceus, a Rotom, a Kyurem and a Reshiram, then an Aegislash:
--   the party menu's own give path hands Arceus the Flame Plate (summary a_/b_), the Rotom Catalog
--   and the DNA Splicers go through the Bag's item path (c_ party shot);
--   a wild battle: Aegislash attacks (Blade Forme: frames f_NN.png) and uses King's Shield (g_NN).
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/forms_more_probe.lua love .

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
  local function slot(id) return nd.slotOf(id) end
  -- (the Catalog's list and the scenes are tests/drivers/forms_fx_probe.lua's: here the rules,
  -- stepped through, with no scene in the way of the screens shot below)
  if nd._formsFx then nd._formsFx.choose, nd._formsFx.scene = nil, function() return false end end
  local function is(mon, id) return Pokemon.speciesOf(mon) == slot(id) end
  local held = {}
  for _, row in ipairs(nd._held and nd._held.rows or {}) do held[row.slug] = row.index end
  local ItemsData = require("src.core.game3.items_data")
  local function itemId(name) return ItemsData.toNumericId(name) end
  local PLATE = held["flame-plate"] or itemId("FLAME_PLATE")
  check(PLATE ~= nil, "the Flame Plate is an item (" .. tostring(PLATE) .. ")")

  s0.party = {}
  for _, id in ipairs({ "ARCEUS", "ROTOM", "KYUREM", "RESHIRAM" }) do Party.giveMon(s0, slot(id), 50) end
  local arceus, rotom, kyurem = s0.party[1], s0.party[2], s0.party[3]
  s0.bag = s0.bag or Bag.new()
  Bag.add(s0.bag, PLATE, 1)
  Bag.add(s0.bag, 978, 1)
  Bag.add(s0.bag, 979, 1)

  local SummaryMenu = require("src.ui.game3.summary_menu")
  local function summary(name, index)
    SummaryMenu.openMenu(s0.party, index or 1, { playerState = s0, session = s0 })
    U.wait(50)
    shot(name)
    U.tap(game, "b")
    U.wait(40)
    pcall(SummaryMenu.close)
    U.wait(10)
  end
  summary("a_arceus")
  local okG, why = pcall(ItemUse.giveHeld, s0, s0.bag, PLATE, 1)
  log("give ->", tostring(okG), tostring(why))
  check(is(arceus, "ARCEUS_FIRE"), "given the Flame Plate, Arceus is the Fire form at once")
  summary("b_arceus_fire")
  local okU, kind, text = pcall(ItemUse.useField, s0, s0.bag, 978, 2)
  log("catalog ->", tostring(okU), tostring(kind), tostring(text))
  check(is(rotom, "ROTOM_HEAT"), "the Rotom Catalog makes Heat Rotom")
  okU, kind, text = pcall(ItemUse.useField, s0, s0.bag, 979, 3)
  log("splicers ->", tostring(okU), tostring(kind), tostring(text))
  check(is(kyurem, "KYUREM_WHITE") and #s0.party == 3, "the DNA Splicers fuse Kyurem and Reshiram (party of " .. #s0.party .. ")")
  -- the fused Kyurem in the real save file, with its partner
  do
    local resh
    local bagK = type(kyurem.extra) == "table" and kyurem.extra.national_dex_gen3
    resh = type(bagK) == "table" and bagK.fused
    check(type(resh) == "table", "the partner is kept with Kyurem")
    local okS, wrote = pcall(function() return game:saveGame() end)
    log("saveGame ->", tostring(okS), tostring(wrote))
    local SaveData = require("src.core.SaveData")
    local okL, back = pcall(SaveData.load, require("src.core.GameVersion").get())
    local found, seen = nil, {}
    local function scan(t, depth)
      if found or type(t) ~= "table" or seen[t] or depth > 8 then return end
      seen[t] = true
      local x = rawget(t, "extra")
      local bag = type(x) == "table" and x.national_dex_gen3
      if type(bag) == "table" and type(bag.fused) == "table" then found = t; return end
      for _, v in pairs(t) do scan(v, depth + 1) end
    end
    if okL then scan(back, 0) end
    check(found ~= nil, "the save file holds a Pokemon with a fused partner")
    if found and type(resh) == "table" then
      local p = found.extra.national_dex_gen3.fused
      check(Pokemon.speciesOf(found) == slot("KYUREM_WHITE"), "it is White Kyurem (" .. tostring(found.species) .. ")")
      check(tonumber(p.species) == tonumber(resh.species) and tonumber(p.personality) == tonumber(resh.personality),
        "its partner is the same Reshiram (species " .. tostring(p.species) .. ")")
      local same = type(p.ivs) == "table"
      for k, v in pairs(resh.ivs or {}) do if not (same and p.ivs[k] == v) then same = false end end
      check(same, "with its IVs")
      check(type(p.moves) == "table" and #p.moves > 0 and tonumber(p.level) == tonumber(resh.level), "its moves and level")
    end
  end
  local PartyMenu = require("src.ui.game3.party_menu")
  pcall(PartyMenu.show, s0.party, function() end, { mode = "view" })
  U.wait(50)
  shot("c_party")
  U.tap(game, "b")
  U.wait(40)
  okU, kind, text = pcall(ItemUse.useField, s0, s0.bag, 979, 3)
  check(is(kyurem, "KYUREM") and #s0.party == 4, "and split them again (party of " .. #s0.party .. ")")
  pcall(ItemUse.takeFromMon, s0, s0.bag, 1)
  check(is(arceus, "ARCEUS"), "taking the Plate makes Arceus Normal at once")

  -- a battle: Aegislash's stances
  s0.party = {}
  Party.giveMon(s0, slot("AEGISLASH"), 50)
  Party.giveMon(s0, Pokemon.speciesFromNational(25), 50)
  local aegis = s0.party[1]
  local KINGS_SHIELD = nd.moveIndex and nd.moveIndex("KINGS_SHIELD") or 745
  aegis.moves, aegis.pp = { 33, KINGS_SHIELD, 0, 0 }, { 35, 10, 0, 0 }
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local started, serr = BattleBridge.startWild(Runtime._mod, game,
    { species = Pokemon.speciesFromNational(129), level = 60 }, { fade = false })
  check(started == true, "wild battle started " .. tostring(serr or ""))
  if not started then return end
  local function toMenu()
    for _ = 1, 6000 do
      if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() then return true end
      if not Battle.isActive() then return false end
      if Ui.dialogPending and Ui.dialogPending() then U.tap(game, "a") else U.wait(1) end
    end
    return false
  end
  check(toMenu(), "battle reached the action menu")
  local st, ad = Battle._st, Battle._adapter
  check(st.player.species == slot("AEGISLASH"), "Aegislash enters in Shield Forme")
  log("ability:", tostring(ad:abilityOf(st.player)))
  shot("d_shield")
  local BattleAPI = require("src.battle.game3.BattleAPI")
  local bapi = BattleAPI.new(game)
  local nextId = 0
  local function turn(moveSlot, prefix)
    local frame, chose = 0, false
    for n = 1, 2400 do
      U.wait(1)
      if not Battle.isActive() then break end
      if n % 10 == 0 and frame < 36 then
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
  turn(1, "f")
  check(Battle.isActive(), "the battle goes on")
  check(st.player.species == slot("AEGISLASH_BLADE"), "after attacking the battler is Blade Forme (" .. tostring(st.player.species) .. ")")
  check(Pokemon.speciesOf(st.player.mon) == slot("AEGISLASH"), "the battle's Pokemon is still Aegislash")
  check(ad:abilityOf(st.player) == "STANCE_CHANGE", "it still has Stance Change (" .. tostring(ad:abilityOf(st.player)) .. ")")
  shot("e_blade")
  turn(2, "g")
  check(st.player.species == slot("AEGISLASH"), "after King's Shield it is Shield Forme (" .. tostring(st.player.species) .. ")")
  shot("h_shield_again")
  for _ = 1, 1200 do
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
  check(not Battle.isActive(), "the battle is over")
  U.wait(60)
  check(Pokemon.speciesOf(Runtime.getSession().party[1]) == slot("AEGISLASH"), "after the battle the party's Aegislash is Shield Forme")

  -- forms on entering a battle: Wishiwashi's school, Zacian's Rusted Sword; Zygarde at half HP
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
  local function enter(id, name, setup, foeLevel)
    local sNow = Runtime.getSession()
    sNow.party = {}
    Party.giveMon(sNow, slot(id), 50)
    Party.giveMon(sNow, Pokemon.speciesFromNational(25), 50)
    local lead = sNow.party[1]
    lead.moves, lead.pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
    if setup then setup(lead) end
    local okB = BattleBridge.startWild(Runtime._mod, game,
      { species = Pokemon.speciesFromNational(129), level = foeLevel or 5 }, { fade = false })
    check(okB == true and toMenu(), name .. ": the battle reaches its menu")
    return Battle._st, Battle._adapter, lead
  end
  do
    local st2 = enter("WISHIWASHI", "Wishiwashi")
    check(st2 and st2.player.species == slot("WISHIWASHI_SCHOOL"), "Wishiwashi formed a school on entering (" .. tostring(st2 and st2.player.species) .. ")")
    shot("i_school")
    check(leave(), "left")
    local rusted = itemId("RUSTED_SWORD")
    local st3, _, zac = enter("ZACIAN", "Zacian", function(m) m.item, m.heldItem = rusted, rusted end)
    check(st3 and st3.player.species == slot("ZACIAN_CROWNED"), "Zacian with the Rusted Sword is Crowned in battle (" .. tostring(st3 and st3.player.species) .. ")")
    check(Pokemon.speciesOf(zac) == slot("ZACIAN"), "and the Hero in the party")
    shot("j_crowned")
    check(leave(), "left")
    check(Pokemon.speciesOf(Runtime.getSession().party[1]) == slot("ZACIAN"), "after the battle Zacian is the Hero")
    -- (a foe that survives the turn: the change comes at the turn's end)
    local st4, ad4, zy = enter("ZYGARDE", "Zygarde", nil, 80)
    if st4 then
      local own = zy.maxHp
      st4.player.mon.hp = math.floor(st4.player.mon.maxHp / 2)
      turn(1, "k")
      check(st4.player.species == slot("ZYGARDE_COMPLETE"), "Zygarde at half HP became Complete (" .. tostring(st4.player.species) .. ")")
      check(ad4:maxHp(st4.player) > own, "with more max HP (" .. tostring(own) .. " -> " .. tostring(ad4:maxHp(st4.player)) .. ")")
      shot("l_complete")
      check(leave(), "left")
      local after = Runtime.getSession().party[1]
      check(Pokemon.speciesOf(after) == slot("ZYGARDE") and after.maxHp == own and after.hp <= own,
        "after the battle Zygarde is 50% Forme with its own HP (" .. tostring(after.hp) .. "/" .. tostring(after.maxHp) .. ")")
    end
  end
  log(("%d failures"):format(fails))
end

return function(game)
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  os.execute('mkdir -p "' .. dir .. '" 2>/dev/null')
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
