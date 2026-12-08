-- Driver: form changes (src/forms/) in a real Gen 3 game. A new game with a Shaymin: the Gracidea
-- through the engine's own item path by day (summary and party shots before and after), refused at
-- night; the PC and back; then a wild battle as Sky Forme, frozen: the picture and the line as it
-- turns back (frames f_NN.png), the battle left, and the party's Shaymin Land Forme afterwards.
-- Then the battle presenter on its own: an "active" form shown and put back (p_*.png).
--   SHOT_DIR=<dir> POKEPORT_RTC=2026-06-01T12:00 POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/forms_probe.lua love .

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
  local Storage = require("src.core.game3.storage")
  local Rtc = require("src.core.game3.rtc")
  local s0 = Runtime.getSession()
  local nd = game.mods.exports.national_dex_gen3
  check(nd and nd._forms ~= nil, "form changes are loaded")
  if not (nd and nd._forms) then return end
  -- the device's clock for every game, set here (day unless a step says otherwise)
  local hour = 12
  Rtc.enabled = function() return false end
  Rtc.hostInfo = function() return { hour = hour } end

  local LAND, SKY, GRACIDEA = nd.slotOf("SHAYMIN"), nd.slotOf("SHAYMIN_SKY"), 970
  check(LAND and SKY, "both Formes have slots (" .. tostring(LAND) .. ", " .. tostring(SKY) .. ")")
  s0.party = {}
  Party.giveMon(s0, LAND, 50)
  Party.giveMon(s0, Pokemon.speciesFromNational(25), 50)
  local mon = s0.party[1]
  mon.moves, mon.pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
  s0.bag = s0.bag or Bag.new()
  Bag.add(s0.bag, GRACIDEA, 1)

  local SummaryMenu = require("src.ui.game3.summary_menu")
  local function summary(name)
    SummaryMenu.openMenu(s0.party, 1, { playerState = s0, session = s0 })
    U.wait(50)
    shot(name)
    U.tap(game, "b")
    U.wait(40)
    pcall(SummaryMenu.close)
    U.wait(10)
  end
  local function use()
    local ok, kind, text = pcall(ItemUse.useField, s0, s0.bag, GRACIDEA, 1)
    log("use ->", tostring(ok), tostring(kind), tostring(text))
    return ok and kind
  end

  summary("a_land")
  hour = 22
  use()
  check(Pokemon.speciesOf(mon) == LAND, "at night the Gracidea does nothing")
  hour = 12
  use()
  check(Pokemon.speciesOf(mon) == SKY, "by day Shaymin is Sky Forme")
  check(Bag.has(s0.bag, GRACIDEA, 1), "the Gracidea is kept")
  summary("b_sky")
  local PartyMenu = require("src.ui.game3.party_menu")
  local okP = pcall(PartyMenu.show, s0.party, function() end, { mode = "view" })
  U.wait(50)
  shot("c_party_sky")
  U.tap(game, "b")
  U.wait(40)
  log("party menu shown:", tostring(okP))

  -- the PC and back
  local okD = Storage.deposit(s0, 1)
  local boxed = Storage.ensure(s0).boxes[Storage.ensure(s0).currentBox or 1]
  check(okD and Pokemon.speciesOf(mon) == LAND, "a deposit turns it back to Land Forme")
  for b, box in pairs(Storage.ensure(s0).boxes) do
    for i, m in pairs(box.mons or {}) do
      if m == mon then
        box.mons[i] = nil
        table.insert(s0.party, 1, mon)
        log("taken back from box", b, i)
      end
    end
  end
  check(s0.party[1] == mon, "back in the party")
  use()
  check(Pokemon.speciesOf(mon) == SKY, "Sky Forme again")

  -- night, walking
  hour = 22
  nd._forms._state.watch = true
  for _ = 1, 8 do game.mods.events:emit("world.stepped", {}) end
  check(Pokemon.speciesOf(mon) == LAND, "walking into the night turns it back")
  hour = 12
  use()
  check(Pokemon.speciesOf(mon) == SKY, "Sky Forme for the battle")

  -- a battle: frozen
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local started, serr = BattleBridge.startWild(Runtime._mod, game,
    { species = Pokemon.speciesFromNational(19), level = 3 }, { fade = false })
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
  check(st.player.species == SKY, "the battler is Sky Forme")
  shot("d_battle_sky")
  ad:applyStatus(st.player, "FRZ", st.enemy)
  -- (no thaw this turn: the engine's rolls at their top, a freeze stays)
  local rng = ad.rng
  ad.rng = function() return function(_, hi) return hi end end
  local BattleAPI = require("src.battle.game3.BattleAPI")
  local bapi = BattleAPI.new(game)
  local nextId, frame, chose = 0, 0, false
  for n = 1, 2400 do
    U.wait(1)
    if not Battle.isActive() then break end
    if n % 12 == 0 and frame < 40 then
      frame = frame + 1
      U.shot(game, ("%s/f_%02d.png"):format(dir, frame))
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
      chose = bapi:submit({ id = nextId, revision = sn.revision, kind = "move", slot = 1 }) and true or false
    end
  end
  ad.rng = rng
  check(st.player.species == LAND, "frozen: the battler is Land Forme (" .. tostring(st.player.species) .. ")")
  check(Pokemon.speciesOf(st.player.mon) == LAND, "and the battle's Pokemon")
  shot("e_battle_land")

  -- the presenter: an active form, shown and put back
  local FB = nd._formsBattle
  if FB and Battle.isActive() then
    -- (outside a turn there is no line to wait for: the picture changes at once)
    FB.show(nil, st.player, SKY, nil, { scope = "active" })
    check(st.player.species == SKY and Pokemon.speciesOf(st.player.mon) == LAND, "an active form: on the battler only")
    U.wait(20)
    shot("p_active_sky")
    FB.restore(nil, st.player, nil)
    check(st.player.species == LAND, "and put back")
    U.wait(20)
    shot("p_active_land")
  end

  -- leave the battle: the party's Shaymin is what the battle left it as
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
  local after = Runtime.getSession().party[1]
  check(Pokemon.speciesOf(after) == LAND, "after the battle the party's Shaymin is Land Forme (" .. tostring(Pokemon.speciesOf(after)) .. ")")
  log("status after:", tostring(after.status))
  summary("g_after")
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
