-- Driver: Mega Evolution and Primal Reversion in a real Gen 3 battle (src/gimmicks/), as frames to
-- look at. A new game outdoors, Venusaur holding Venusaurite with the Mega Ring in the Bag, against a
-- wild Rattata:
--   menu_off / menu_on   the move menu with the button, then lit after R
--   m_NN                 the cut-in scene while it plays (every SHOT_EVERY frames)
--   mega_menu            the next action menu: Mega Venusaur on the field
--   p_NN / primal_menu   Groudon holding the Red Orb sent out: Primal Reversion's scene
--   zmenu_off / zmenu_on / zmenu_tackle / z_NN / z_after
--                        Charizard holding Firium Z: the menu on its Z-Moves, the cut-in, after
--   tmenu_z / tmenu_on / t_NN / t_menu / t_field_1 / t_field_2 / t_moves
--                        Charizard again, Tera Type Water, with the Tera Orb: R past Z-Power to
--                        Terastallization, the cut-in, then the field (the pattern, twice to see it
--                        move; the HP box's mark) and the move menu after
-- ONLY=tera runs the Terastallization battle alone.
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gimmicks_probe.lua love .
-- LOOK=inplace plays the animation pack's look on the field instead of the cut-in.
-- GARBAGE=1 takes no scene shots: it measures the bytes a frame makes (collector held still, as
-- garbage_probe.lua) in the move menu, then while the Mega scene plays.
local realGC = collectgarbage
local function measure(wait, frames)
  realGC("collect")
  realGC("stop")
  _G.collectgarbage = function(opt, ...)
    if opt == "step" or opt == "collect" then return 0 end
    return realGC(opt, ...)
  end
  local before = realGC("count")
  wait(frames)
  local made = (realGC("count") - before) * 1024 / frames
  _G.collectgarbage = realGC
  realGC("restart")
  return made
end
local function body(game, log)
  local U = require("tests.drivers.util")
  local dir = os.getenv("SHOT_DIR") or "/tmp/ndx"
  local every = tonumber(os.getenv("SHOT_EVERY") or "") or 8
  local fails = 0
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do
      if pred() then return true end
      U.wait(1)
    end
    return pred() and true or false
  end
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "MEGA", gender = 0 })
  U.wait(240)
  local okV, VSync = pcall(require, "src.core.VSync")
  log("vsync " .. tostring(okV and VSync.effective and VSync.effective()))

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local Map = require("src.core.game3.map")
  local Player = require("src.core.game3.player")
  local Bag = require("src.core.game3.bag")
  local ItemsData = require("src.core.game3.items_data")
  local GAME = require("src.core.GameVersion").get()
  local C = require("src.core.game3.constants").of(GAME)
  local session = Runtime.getSession()
  check(session ~= nil, "field session exists")
  if not session then return end
  local outdoor = GAME == "emerald" and "EM_ROUTE101" or (GAME == "firered" or GAME == "leafgreen") and "FR_ROUTE1" or nil
  if outdoor then
    local px, py = 10, 10
    pcall(Map.load, nil, game, outdoor, { x = px, y = py, facing = "down" })
    session.x, session.y = px, py
    Player.cellX, Player.cellY, Player.px, Player.py = px, py, px * 16, py * 16
    Player.targetX, Player.targetY, Player.facing = px, py, "down"
    U.wait(40)
  end
  local api = game.mods.exports.national_dex_gen3
  local G = api._gimmicks
  check(G ~= nil, "the battle gimmicks are loaded")
  if not G then return end
  if os.getenv("LOOK") == "inplace" then
    -- (in memory, as the Mod Manager's setOption, minus writing options.lua)
    local loader = game.mods
    loader.modOptions = loader.modOptions or {}
    loader.modOptions.national_dex_gen3 = loader.modOptions.national_dex_gen3 or {}
    loader.modOptions.national_dex_gen3.gimmick_look = "inplace"
    loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "gimmick_look", value = "inplace" })
  end
  local ring = ItemsData.toNumericId("MEGA_RING")
  check(ring ~= nil and Bag.add(session.bag, ring, 1), "the Mega Ring is in the Bag")

  local GARBAGE = os.getenv("GARBAGE") == "1"
  local INPLACE = os.getenv("LOOK") == "inplace"
  local function toMenu(prefix, shots)
    local n, live, seen = 0, false, 0
    for _ = 1, 6000 do
      if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() and not (G._state.scene and G._state.scene.active()) then
        return true, n
      end
      local sc = G._state.scene
      if (sc and sc.active()) or (INPLACE and Anim.busy()) then
        live = true
        seen = seen + 1
        if GARBAGE and seen == 30 then
          log(("garbage: the scene %.0f bytes a frame"):format(measure(U.wait, 120)))
        end
      end
      if prefix and not GARBAGE and live and n < (shots or 60) and U.frame() % every == 0 then
        n = n + 1
        U.shot(game, ("%s/%s_%02d.png"):format(dir, prefix, n))
      end
      if Ui.dialogPending and Ui.dialogPending() and not Anim.busy() and not (sc and sc.active()) then U.tap(game, "a") else U.wait(1) end
    end
    return false, n
  end

  -- ------- Terastallization: Charizard, Tera Type Water, holding Firium Z (R: Z-Power; L on to Tera, R)
  local function teraBattle()
    for _, key in ipairs({ "TERA_ORB", "Z_RING" }) do
      local id = ItemsData.toNumericId(key)
      if id and not Bag.has(session.bag, id) then Bag.add(session.bag, id, 1) end
    end
    session.party = {}
    Party.giveMon(session, api.slotOf("CHARIZARD") or 6, 50, "CHARIZARD")
    local tc = session.party[1]
    tc.moves, tc.pp, tc.maxPp = { 55, 53, 0, 0 }, { 25, 15, 0, 0 }, { 25, 15, 0, 0 }
    tc.item = ItemsData.toNumericId("FIRIUM_Z")
    tc.extra = tc.extra or {}
    tc.extra.national_dex_gen3 = tc.extra.national_dex_gen3 or {}
    tc.extra.national_dex_gen3.teraType = "WATER"
    -- (a foe that lives through Water Gun: the field after is the point)
    local okT, errT = BattleBridge.startWild(Runtime._mod, game,
      { species = C.species.byName.SPECIES_RATTATA, level = 90, moves = { 33 } }, { fade = false })
    check(okT == true, "Tera battle started " .. tostring(errT or ""))
    if not okT then return end
    check(toMenu(nil), "reached the action menu")
    local ts = Battle._st
    check(G.offer(ts, ts.player) == "z", "Z-Power is offered first (" .. tostring(G.offer(ts, ts.player)) .. ")")
    U.tap(game, "a")
    waitFor(function() return Ui._mode == "moves" end, 120)
    U.wait(10)
    U.tap(game, "r")
    U.wait(10)
    check(G.selected(ts.player) == "z", "R: Z-Power")
    U.still(game, dir .. "/tmenu_z.png")
    -- (L: CYCLE, on to Terastallization, unpicked; then R picks it)
    U.tap(game, "l")
    U.wait(10)
    local uk = rawget(Ui, "__ndxGimmickUi").U
    check(G.selected(ts.player) == nil and uk.shown() == "tera", "L: CYCLE to Terastallization, unpicked (" .. tostring(uk.shown()) .. ")")
    U.still(game, dir .. "/tmenu_cycled.png")
    -- (the caps say what is bound now, on the device last used: a rebind, a controller, touch)
    local K = uk.keys
    if K then
      local Input = require("src.core.Input")
      local inp = game.input
      local apply = inp and inp.applyBindings and function(o) inp:applyBindings(o) end
        or function(o) Input:applyBindings(o) end
      apply({ r = { key = "f" }, l = { key = "g" } })
      U.wait(2)
      check(K.label("r") == "F" and K.label("l") == "G", "rebound: the caps show F and G (" .. tostring(K.label("r")) .. ", " .. tostring(K.label("l")) .. ")")
      U.still(game, dir .. "/tmenu_rebound.png")
      apply(game.options and game.options.bindings)
      K.setDevice("pad")
      U.wait(2)
      check(K.label("r") == "R" and K.label("l") == "L", "a controller: R and L")
      U.still(game, dir .. "/tmenu_pad.png")
      K.setDevice("touch")
      U.wait(2)
      local _, style = K.label("r")
      check(style == "touch", "touch: the touch pad's buttons")
      U.still(game, dir .. "/tmenu_touch.png")
      K.setDevice("key")
      U.wait(2)
      check(K.label("r") == "E" and K.label("l") == "Q", "the keyboard: E and Q (" .. tostring(K.label("r")) .. ")")
    end
    U.tap(game, "r")
    U.wait(10)
    check(G.selected(ts.player) == "tera", "R: Terastallization (" .. tostring(G.selected(ts.player)) .. ")")
    U.still(game, dir .. "/tmenu_on.png")
    local uhub = rawget(Ui, "__ndxGimmickUi")
    local pt = uhub and uhub.U and uhub.U._pat
    local draws0 = pt and pt.draws or 0
    U.tap(game, "a")
    local reachedT, shotsT = toMenu("t", 80)
    log(("tera frames: %d"):format(shotsT))
    ts = Battle._st
    check(reachedT, "back at the action menu")
    check(ts and ts.player.__ndxTera == "WATER", "Charizard is Terastallized into Water (" .. tostring(ts and ts.player.__ndxTera) .. ")")
    local Types = require("src.core.game3.battle.types")
    check(ts and ts.player.type1 == Types.ID.WATER, "and is Water-type")
    U.still(game, dir .. "/t_menu.png")
    U.wait(20)
    U.shot(game, dir .. "/t_field_1.png")
    U.wait(30)
    U.shot(game, dir .. "/t_field_2.png")
    -- (the glints: a few more moments)
    for i = 3, 6 do
      U.wait(7)
      U.shot(game, dir .. ("/t_field_%d.png"):format(i))
    end
    check(pt and pt.draws > draws0, ("the Tera pattern is drawn (%s draws)"):format(tostring(pt and pt.draws - draws0)))
    if os.getenv("DIAG") == "1" and uhub then
      local u = uhub.U
      local a = u.PATTERN.ALPHA
      u.PATTERN.ALPHA = 0
      U.wait(4)
      U.shot(game, dir .. "/t_diag_alpha0.png")
      u.PATTERN.ALPHA = a
      local catch = u.catch
      u.catch = function() return false end
      U.wait(4)
      U.shot(game, dir .. "/t_diag_nocatch.png")
      u.catch = catch
      log(("diag: shader %s page %s cell %s"):format(tostring(pt.sh), tostring(pt.page),
        table.concat(pt.cell, ",")))
    end
    U.tap(game, "a")
    waitFor(function() return Ui._mode == "moves" end, 120)
    U.wait(10)
    check(G.offer(ts, ts.player) == nil, "nothing more to offer")
    U.still(game, dir .. "/t_moves.png")
    Battle.abort("run")
    waitFor(function() return not Battle.isActive() end, 600)
    U.wait(60)
  end
  if os.getenv("ONLY") == "tera" then
    teraBattle()
    log(("%d failures"):format(fails))
    return
  end

  -- ------- Mega Evolution
  session.party = {}
  local venusaur = api.slotOf("VENUSAUR") or 3
  Party.giveMon(session, venusaur, 50, "VENUSAUR")
  local v = session.party[1]
  v.moves, v.pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
  v.item = ItemsData.toNumericId("VENUSAURITE")
  local ok, err = BattleBridge.startWild(Runtime._mod, game,
    { species = C.species.byName.SPECIES_RATTATA, level = 60, moves = { 33 } }, { fade = false })
  check(ok == true, "wild battle started " .. tostring(err or ""))
  if not ok then return end
  check(toMenu(nil), "reached the action menu")
  local st = Battle._st
  do
    local gs = G._state
    log(("why: allowed=%s special=%s mr=%s ring=%s held=%s/%s option=%s"):format(tostring(G.allowed(st)),
      tostring(G.special(st)), tostring(st.__mr and st.__mr.allowed), tostring(G.hasKey("MEGA_RING")),
      tostring(st.player.mon and st.player.mon.item), tostring(st.player.mon and st.player.mon.heldItem),
      tostring(gs.option and gs.option("megas"))))
    local okM, m = pcall(function() return gs.core:mega(st.player) end)
    log("core:mega -> " .. tostring(okM and m and m.form or m))
  end
  check(G.offer(st, st.player) == "mega", "Mega Evolution is offered")
  U.tap(game, "a")
  waitFor(function() return Ui._mode == "moves" end, 120)
  U.wait(10)
  if GARBAGE then
    -- (the same menu with the button's code taken out, then in: the difference is ours)
    local uhub = rawget(Ui, "__ndxGimmickUi")
    local u = uhub and uhub.U
    if uhub then uhub.U = nil end
    local off = measure(U.wait, 240)
    if uhub then uhub.U = u end
    local on = measure(U.wait, 240)
    log(("garbage: the move menu %.0f bytes a frame, %.0f without the button (%+.0f)"):format(on, off, on - off))
  end
  U.still(game, dir .. "/menu_off.png")
  U.tap(game, "r")
  U.wait(10)
  check(G.selected(st.player) == "mega", "R picked it")
  U.still(game, dir .. "/menu_on.png")
  U.tap(game, "a")
  local sawScene = false
  do
    local sc = G._state.scene
    if sc then
      local active = sc.active
      sc.active = function(...) local r = active(...) if r then sawScene = true end return r end
    end
  end
  local reached, shots = toMenu("m", 80)
  log(("scene frames: %d"):format(shots))
  if os.getenv("LOOK") == "inplace" then check(not sawScene, "in place: no cut-in played") end
  check(reached, "back at the action menu after the turn")
  st = Battle._st
  check(st and st.player.species == api.slotOf("VENUSAUR_MEGA"), "Mega Venusaur is on the field (" .. tostring(st and st.player.species) .. ")")
  U.still(game, dir .. "/mega_menu.png")
  Battle.abort("run")
  waitFor(function() return not Battle.isActive() end, 600)
  U.wait(60)
  check(session.party[1].species == venusaur, "after the battle it is Venusaur again")

  -- ------- Primal Reversion
  session.party = {}
  Party.giveMon(session, api.slotOf("GROUDON") or C.species.byName.SPECIES_GROUDON, 60, "GROUDON")
  local g = session.party[1]
  g.moves, g.pp = { 33, 0, 0, 0 }, { 35, 0, 0, 0 }
  g.item = ItemsData.toNumericId("RED_ORB")
  ok, err = BattleBridge.startWild(Runtime._mod, game,
    { species = C.species.byName.SPECIES_RATTATA, level = 60, moves = { 33 } }, { fade = false })
  check(ok == true, "second wild battle started " .. tostring(err or ""))
  if not ok then return end
  reached, shots = toMenu("p", 80)
  log(("primal frames: %d"):format(shots))
  st = Battle._st
  check(st and st.player.species == api.slotOf("GROUDON_PRIMAL"), "Primal Groudon is on the field (" .. tostring(st and st.player.species) .. ")")
  U.still(game, dir .. "/primal_menu.png")
  Battle.abort("run")
  waitFor(function() return not Battle.isActive() end, 600)
  U.wait(60)

  -- ------- a Z-Move: Charizard holding Firium Z, Flamethrower (and Tackle, which has none)
  local zring = ItemsData.toNumericId("Z_RING")
  check(zring ~= nil and Bag.add(session.bag, zring, 1), "the Z-Ring is in the Bag")
  session.party = {}
  Party.giveMon(session, api.slotOf("CHARIZARD") or 6, 50, "CHARIZARD")
  local cz = session.party[1]
  cz.moves, cz.pp, cz.maxPp = { 53, 33, 0, 0 }, { 15, 35, 0, 0 }, { 15, 35, 0, 0 }
  cz.item = ItemsData.toNumericId("FIRIUM_Z")
  ok, err = BattleBridge.startWild(Runtime._mod, game,
    { species = C.species.byName.SPECIES_RATTATA, level = 60, moves = { 33 } }, { fade = false })
  check(ok == true, "third wild battle started " .. tostring(err or ""))
  if not ok then return end
  check(toMenu(nil), "reached the action menu")
  st = Battle._st
  check(G.offer(st, st.player) == "z", "Z-Power is offered (" .. tostring(G.offer(st, st.player)) .. ")")
  U.tap(game, "a")
  waitFor(function() return Ui._mode == "moves" end, 120)
  U.wait(10)
  U.still(game, dir .. "/zmenu_off.png")
  U.tap(game, "r")
  U.wait(10)
  check(G.selected(st.player) == "z", "R picked Z-Power")
  U.still(game, dir .. "/zmenu_on.png")
  -- (Tackle, the second: no Z-Move, A refused)
  U.tap(game, "right")
  U.wait(8)
  U.still(game, dir .. "/zmenu_tackle.png")
  U.tap(game, "a")
  U.wait(8)
  check(Ui._mode == "moves", "A on a move with no Z-Move does nothing")
  U.tap(game, "left")
  U.wait(8)
  local foeHp = st.enemy.mon.hp
  U.tap(game, "a")
  reached, shots = toMenu("z", 80)
  log(("z-move frames: %d"):format(shots))
  st = Battle._st
  check(reached or not Battle.isActive(), "the turn played out")
  check(st and (st.enemy.mon.hp < foeHp or st.enemy.fainted), ("the Z-Move hit (%s -> %s)"):format(tostring(foeHp), tostring(st and st.enemy.mon.hp)))
  check(st and G.can(st, st.player, "z") == nil, "Z-Power is spent for the battle")
  check(session.party[1].pp[1] == 14, "Flamethrower's PP paid (" .. tostring(session.party[1].pp[1]) .. ")")
  if Battle.isActive() then
    U.still(game, dir .. "/z_after.png")
    Battle.abort("run")
    waitFor(function() return not Battle.isActive() end, 600)
    U.wait(60)
  end
  teraBattle()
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
