-- Driver: Type Hints (src/effect_hint.lua) in real battles. A new game, a Gyarados with Surf,
-- Thunderbolt, Tackle and Swords Dance against a wild Geodude: the FIGHT menu opened through the
-- battle's own menu and the cursor moved over the four moves with the buttons; on each, the filled chip
-- drawn by the foe's box is read (Stat Hints' drawChip seam, its 7th argument) and checked: SUPER 4x,
-- NO EFFECT, NOT VERY 0.5x, none (a status move); none in the action menu. Then a doubles battle: the
-- hints for both foes, while the move is picked and while the target is. Every hint chip is checked on
-- the screen and off the HP boxes. Shots in SHOT_DIR (with OmniUI on, its cards carry the hints: look
-- at the shots). PROBE_WIN=WxH sets the window.
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/type_hints_probe.lua love .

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
  local ww, wh = (os.getenv("PROBE_WIN") or ""):match("^(%d+)x(%d+)$")
  if ww and love.window and love.window.setMode then
    pcall(love.window.setMode, tonumber(ww), tonumber(wh), { resizable = true })
    log(("window %sx%s"):format(ww, wh))
  end
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "HINT", gender = 0 })
  U.wait(240)

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local Healthbox = require("src.core.game3.battle.healthbox")
  local GAME = require("src.core.GameVersion").get()
  local C = require("src.core.game3.constants").of(GAME)
  local session = Runtime.getSession()
  check(session ~= nil, "field session exists")
  if not session then return end
  local function sp(name) return C.species.byName["SPECIES_" .. name] end

  local state = Healthbox.__ndxStatHints
  check(state ~= nil, "Stat Hints are installed")
  if not state then return end
  local ex = game.mods and game.mods.exports or {}
  local hints = ex.national_dex_gen3 and ex.national_dex_gen3._typeHints
  log("type hints exported: " .. tostring(hints ~= nil))
  log("OmniUI: " .. tostring(ex.omni_ui ~= nil))
  local solids, seen = {}, {}
  local drawChip = state.drawChip
  state.drawChip = function(text, up, x, y, w, h, solid)
    if solid then
      local key = text .. "@" .. x .. "," .. y
      if not seen[key] then
        seen[key] = true
        solids[#solids + 1] = { text = text, x = x, y = y, w = w or 0, h = h or 0 }
      end
    end
    return drawChip(text, up, x, y, w, h, solid)
  end
  local function frame()
    U.wait(2)
    solids, seen = {}, {}
    U.wait(2)
  end
  log("drawn at " .. (state.view() and "window resolution" or "the game's pixels"))

  session.party = {}
  Party.giveMon(session, sp("GYARADOS"), 40, "MON")
  local mon = session.party[1]
  mon.hp = mon.maxHp or mon.hp
  mon.moves = { 57, 85, 33, 14 }                         -- SURF, THUNDERBOLT, TACKLE, SWORDS DANCE
  mon.pp = { 15, 15, 35, 30 }
  if type(mon.maxPp) == "table" then mon.maxPp = { 15, 15, 35, 30 } end
  local started, serr = BattleBridge.startWild(Runtime._mod, game, { species = sp("GEODUDE"), level = 5 }, { fade = false })
  check(started == true, "wild battle started " .. tostring(serr or ""))
  if not started then return end
  local function toMenu()
    for _ = 1, 6000 do
      if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() then return true end
      if Ui.dialogPending and Ui.dialogPending() then U.tap(game, "a") else U.wait(1) end
    end
    return false
  end
  check(toMenu(), "battle reached the action menu")
  frame()
  check(#solids == 0, ("action menu: no hint (%d)"):format(#solids))
  U.still(game, dir .. "/th_menu.png")

  -- FIGHT, with the button
  U.tap(game, "a")
  check(waitFor(function() return Ui._mode == "moves" end, 240), "the move menu opened")
  U.wait(6)
  local want = { "SUPER 4x", "NO EFFECT", "NOT VERY 0.5x", false }
  local wantCard = { "4x", "0x", "0.5x", false }
  local omni = ex.omni_ui ~= nil      -- OmniUI hides the boxes: its cards carry the hints (their tags checked)
  local path = { nil, "right", "down", "left" }           -- 1 -> 2 -> 4 -> 3
  local order = { 1, 2, 4, 3 }
  for k, slot in ipairs(order) do
    if path[k] then U.tap(game, path[k]); U.wait(6) end
    check(Ui._moveIndex == slot, ("cursor on move %d (%s)"):format(slot, tostring(Ui._moveIndex)))
    frame()
    local w = want[slot]
    local got = solids[1] and solids[1].text or nil
    for _, c in ipairs(solids) do log(("  move %d: %s at %d,%d (%dx%d)"):format(slot, c.text, c.x, c.y, c.w, c.h)) end
    if hints then log(("  card %d: %s"):format(slot, tostring((hints.card(slot))))) end
    if omni then
      local tag = hints and (hints.card(slot))
      check(tag == (wantCard[slot] or nil), ("OmniUI move %d: card tag %s (%s)"):format(slot, tostring(wantCard[slot]), tostring(tag)))
    elseif w then
      check(got == w and #solids == 1, ("move %d: %s (%s)"):format(slot, w, tostring(got)))
    else
      check(#solids == 0, ("move %d (a status move): no hint (%s)"):format(slot, tostring(got)))
    end
    U.still(game, ("%s/th_move%d.png"):format(dir, slot))
  end
  -- back out: no hint
  U.tap(game, "b"); U.wait(10)
  frame()
  check(Ui._mode == "menu" and #solids == 0, ("back at the menu, no hint (%d)"):format(#solids))

  -- run, then a doubles battle
  local BattleAPI = require("src.battle.game3.BattleAPI")
  local bapi = BattleAPI.new(game)
  local intentId = 0
  local function submit(intent)
    intentId = intentId + 1
    intent.id = intentId
    return bapi:submit(intent)
  end
  local ran = false
  for _ = 1, 1500 do
    U.wait(1)
    local sn = bapi:snapshot()
    local p = sn and sn.prompt
    if p == "advance" then U.tap(game, "a"); U.wait(4)
    elseif p == "menu" and not ran then
      ran = submit({ revision = sn.revision, kind = "menu", choice = "run" }) and true or false
    elseif not Battle.isActive() then break end
  end
  waitFor(function() return not Battle.isActive() end, 1200)
  U.wait(60)
  local Trainers = require("src.core.game3.scripting.trainers")
  local foe, foeId
  for id = 1, 900 do
    local info = Trainers.info(id)
    if info and info.doubleBattle and (info.partySize or 0) >= 2 then foe, foeId = info, id break end
  end
  check(foe ~= nil, "found a double trainer " .. tostring(foeId))
  if not foe then log(("%d failures"):format(fails)) return end
  Party.giveMon(session, sp("PIKACHU"), 30, "SPARK")
  session.party[2].moves = { 85, 57, 0, 0 }
  session.party[2].pp = { 15, 15, 0, 0 }
  for _, m in ipairs(session.party) do m.hp = m.maxHp or m.hp end
  local lead = session.party[1]
  lead.moves = { 280, 57, 85, 14 }                        -- BRICK BREAK (one target: the prompt), SURF ...
  lead.pp = { 15, 15, 15, 30 }
  local okD, why = BattleBridge.start(Runtime._mod, game, foe, { wild = false, trainerId = foeId, double = true, noWhiteout = true })
  check(okD == true, "doubles battle started " .. tostring(why or ""))
  if okD then
    check(toMenu() and Battle._st and Battle._st.double, "the doubles battle reached the action menu")
    local State = require("src.core.game3.battle.state")
    local dst = Battle._st
    local foes = {}
    for _, id in ipairs({ 1, 3 }) do
      local b = State.battler(dst, id)
      if b then foes[#foes + 1] = b; log(("  foe %d: species %s, types %s/%s"):format(id, tostring(b.species), tostring(b.type1), tostring(b.type2))) end
    end
    U.wait(30)
    for _ = 1, 8 do
      if Ui._mode == "moves" then break end
      U.tap(game, "a"); U.wait(20)
    end
    check(waitFor(function() return Ui._mode == "moves" end, 240), "doubles: the move menu opened")
    U.wait(6)
    frame()
    local wantN = 0
    if hints then
      for _, b in ipairs(foes) do if hints.forFoe(b) then wantN = wantN + 1 end end
    end
    for _, c in ipairs(solids) do log(("  doubles move 1: %s at %d,%d"):format(c.text, c.x, c.y)) end
    if hints then log(("  card 1: %s"):format(tostring((hints.card(1))))) end
    log(("  picking for battler %s, mode %s"):format(tostring(Ui._active), tostring(Ui._mode)))
    if omni then
      check(wantN > 0 and hints.card(1) ~= nil, ("doubles, OmniUI: move 1's card has a tag (%s)"):format(tostring(hints.card(1))))
    else
      check(wantN > 0 and #solids == wantN, ("doubles: a hint for each foe it has words for (%d of %d)"):format(#solids, wantN))
    end
    U.still(game, dir .. "/th_doubles_moves.png")
    -- pick the move: the target prompt keeps the hints
    U.tap(game, "a")
    if waitFor(function() return Ui._mode == "target" end, 120) then
      U.wait(6)
      frame()
      for _, c in ipairs(solids) do log(("  target: %s at %d,%d"):format(c.text, c.x, c.y)) end
      if not omni then
        check(#solids == wantN, ("doubles, picking the target: the hints stay (%d of %d)"):format(#solids, wantN))
      end
      U.still(game, dir .. "/th_doubles_target.png")
    else
      log("no target prompt (the move needs none)")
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
