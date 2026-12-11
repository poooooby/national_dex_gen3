-- Driver: the last forty newer abilities (src/abilities_more.lua) in real Gen 3 battles. A new game,
-- then one wild battle each for Solar Power, Protean, Magic Bounce, Mirror Armor, Ball Fetch, Poison
-- Heal and Imposter, and a trainer doubles battle for Commander. Abilities come from the species or
-- the Ability Patch's call (exports.abilities.patch); a foe's patch is the same flag on its battle
-- copy. Shots and driver.log in SHOT_DIR. From the gen1recomp root (or a shadow copy of it):
--   SHOT_DIR=<dir> POKEPORT_GAME=emerald POKEPORT_VERSION=emerald \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/abilities_last_probe.lua love .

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
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "ABIL", gender = 0 })
  U.wait(240)

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local Status = require("src.core.game3.battle.status")
  local Catching = require("src.core.game3.battle.catching")
  local GAME = require("src.core.GameVersion").get()
  local C = require("src.core.game3.constants").of(GAME)
  local session = Runtime.getSession()
  check(session ~= nil, "field session exists")
  if not session then return end
  local api = game.mods and game.mods.exports and game.mods.exports.national_dex_gen3
  check(api ~= nil and api.abilities ~= nil, "WoobleDex exports abilities")
  if not (api and api.abilities) then return end
  local function sp(name) return C.species.byName["SPECIES_" .. name] or api.slotOf(name) end

  local BattleAPI = require("src.battle.game3.BattleAPI")
  local bapi = BattleAPI.new(game)
  local nextId = 0
  local function toMenu()
    waitFor(function() return Battle.isActive() end, 900)
    for _ = 1, 6000 do
      if Battle.isActive() and Ui._mode == "menu" and not Anim.busy() then return true end
      if not Battle.isActive() then return false end
      if Ui.dialogPending and Ui.dialogPending() then U.tap(game, "a") else U.wait(1) end
    end
    return false
  end
  -- one turn: FIGHT, move `slot` (target `target` in doubles), until the menu is back
  local function turn(slot, target)
    local chose = false
    for _ = 1, 3000 do
      U.wait(1)
      local sn = bapi:snapshot()
      local p = sn and sn.prompt
      if not Battle.isActive() then break end
      if chose and Ui._mode == "menu" and not Anim.busy() then break end
      if p == "advance" then U.tap(game, "a"); U.wait(4)
      elseif not chose and Ui._mode == "menu" then
        nextId = nextId + 1
        bapi:submit({ id = nextId, revision = sn.revision, kind = "menu", choice = "fight" })
      elseif not chose and Ui._mode == "moves" then
        nextId = nextId + 1
        chose = bapi:submit({ id = nextId, revision = sn.revision, kind = "move", slot = slot }) and true or false
      end
    end
  end
  local function leave()
    Battle.abort("run")
    waitFor(function() return not Battle.isActive() end, 600)
    U.wait(90)
  end
  local function party(list)
    session.party = {}
    for i, d in ipairs(list) do
      Party.giveMon(session, d.species, d.level, d.name)
      local m = session.party[i]
      local moves = d.moves or { 45 }
      m.moves, m.pp = { moves[1] or 0, moves[2] or 0, moves[3] or 0, moves[4] or 0 },
        { moves[1] and 30 or 0, moves[2] and 30 or 0, moves[3] and 30 or 0, moves[4] and 30 or 0 }
      if d.abilityNum then m.abilityNum = d.abilityNum end
      if d.patch then
        local ok, line = api.abilities.patch(m)
        check(ok == true, d.name .. " patched: " .. tostring(line))
      end
      m.hp = m.maxHp or m.hp
    end
  end
  local function wild(foe, label)
    local ok, err = BattleBridge.startWild(Runtime._mod, game,
      { species = foe.species, level = foe.level, moves = foe.moves or { 150 } }, { fade = false })
    check(ok == true, label .. ": wild battle started " .. tostring(err or ""))
    if not ok then return nil end
    if not toMenu() then check(false, label .. ": reached the action menu"); return nil end
    local st = Battle._st
    -- (a wild set may hold anything: the foe only Splashes unless told otherwise)
    st.enemy.mon.moves, st.enemy.mon.pp = { (foe.moves or { 150 })[1], 0, 0, 0 }, { 30, 0, 0, 0 }
    if foe.patch then
      st.enemy.mon.extra = st.enemy.mon.extra or {}
      st.enemy.mon.extra.national_dex_gen3 = st.enemy.mon.extra.national_dex_gen3 or {}
      st.enemy.mon.extra.national_dex_gen3.hiddenAbility = true
    end
    return st, Battle._adapter
  end
  local function abilityIs(ad, b, key, who)
    local got = ad:abilityOf(b)
    check(got == key, ("%s's ability is %s (%s)"):format(who, key, tostring(got)))
  end

  -- 1. Solar Power: a patched Charmander sets the sun and loses an eighth at the turn's end
  party({ { species = sp("CHARMANDER"), level = 40, name = "CHARMANDER", moves = { 241, 52 }, patch = true } })
  do
    local st, ad = wild({ species = sp("SLOWPOKE"), level = 10 }, "Solar Power")
    if st then
      abilityIs(ad, st.player, "SOLAR_POWER", "Charmander")
      local max, before = ad:maxHp(st.player), ad:hp(st.player)
      turn(1)
      local lost = before - ad:hp(st.player)
      log("weather " .. tostring(st.weather) .. ", lost " .. lost .. " of " .. max)
      check(lost == math.floor(max / 8), ("it lost an eighth in the sun (%d, want %d)"):format(lost, math.floor(max / 8)))
      U.still(game, dir .. "/solar_power.png")
      leave()
    end
  end

  -- 2. Protean: a patched Froakie's Pound makes it Normal
  party({ { species = sp("FROAKIE"), level = 40, name = "FROAKIE", moves = { 1 }, patch = true } })
  do
    local st, ad = wild({ species = sp("SLOWPOKE"), level = 40 }, "Protean")
    if st then
      abilityIs(ad, st.player, "PROTEAN", "Froakie")
      log(("before: types %s / %s"):format(tostring(st.player.type1), tostring(st.player.type2)))
      turn(1)
      log(("after:  types %s / %s"):format(tostring(st.player.type1), tostring(st.player.type2)))
      check(st.player.type1 == 0, "Pound turned it Normal (type1 " .. tostring(st.player.type1) .. ")")
      U.still(game, dir .. "/protean.png")
      leave()
    end
  end

  -- 3. Magic Bounce: a patched wild Espeon sends the Growl back
  party({ { species = sp("BULBASAUR"), level = 40, name = "BULBASAUR", moves = { 45 } } })
  do
    local st, ad = wild({ species = sp("ESPEON"), level = 20, patch = true }, "Magic Bounce")
    if st then
      abilityIs(ad, st.enemy, "MAGIC_BOUNCE", "Espeon")
      turn(1)
      log(("stages: player atk %d, foe atk %d"):format(st.player.stages.attack, st.enemy.stages.attack))
      check(st.player.stages.attack == -1 and st.enemy.stages.attack == 0, "the Growl came back on Bulbasaur")
      U.still(game, dir .. "/magic_bounce.png")
      leave()
    end
  end

  -- 4. Mirror Armor: a patched wild Corviknight reflects the Leer
  party({ { species = sp("BULBASAUR"), level = 40, name = "BULBASAUR", moves = { 43 } } })
  do
    local st, ad = wild({ species = sp("CORVIKNIGHT"), level = 20, patch = true }, "Mirror Armor")
    if st then
      abilityIs(ad, st.enemy, "MIRROR_ARMOR", "Corviknight")
      turn(1)
      log(("stages: player def %d, foe def %d"):format(st.player.stages.defense, st.enemy.stages.defense))
      check(st.player.stages.defense == -1 and st.enemy.stages.defense == 0, "the Leer came back on Bulbasaur")
      U.still(game, dir .. "/mirror_armor.png")
      leave()
    end
  end

  -- 5. Ball Fetch: Yamper picks up the first ball that misses
  party({ { species = sp("YAMPER"), level = 20, name = "YAMPER", moves = { 45 } } })
  do
    local st, ad = wild({ species = sp("BELDUM"), level = 60 }, "Ball Fetch")
    if st then
      abilityIs(ad, st.player, "BALL_FETCH", "Yamper")
      local caught = Catching.tryCatch(4, st.enemy, st, session, function(_, hi) return hi end)
      U.wait(30)
      while Ui.dialogPending and Ui.dialogPending() do U.tap(game, "a"); U.wait(4) end
      check(caught == false, "the Poke Ball missed")
      check(tonumber(st.player.item) == 4, "Yamper holds the Poke Ball (" .. tostring(st.player.item) .. ")")
      U.still(game, dir .. "/ball_fetch.png")
      leave()
    end
  end

  -- 6. Poison Heal: a poisoned, patched Gliscor heals an eighth instead (the cart's Shroomish has
  -- one slot, Effect Spore, so its Poison Heal is out of reach)
  party({ { species = sp("GLISCOR"), level = 30, name = "GLISCOR", moves = { 45 }, patch = true } })
  do
    local st, ad = wild({ species = sp("SLOWPOKE"), level = 10 }, "Poison Heal")
    if st then
      abilityIs(ad, st.player, "POISON_HEAL", "Gliscor")
      Status.set(st.player, "PSN")
      local max = ad:maxHp(st.player)
      ad:applyHpLoss(st.player, math.floor(max / 2))
      local before = ad:hp(st.player)
      turn(1)
      local gained = ad:hp(st.player) - before
      log(("hp %d -> %d of %d"):format(before, ad:hp(st.player), max))
      check(gained == math.floor(max / 8), ("it healed an eighth (%d, want %d)"):format(gained, math.floor(max / 8)))
      U.still(game, dir .. "/poison_heal.png")
      leave()
    end
  end

  -- 7. Imposter: a patched Ditto comes in transformed
  party({ { species = sp("DITTO"), level = 40, name = "DITTO", moves = { 144 }, patch = true } })
  do
    local st, ad = wild({ species = sp("SLOWPOKE"), level = 20 }, "Imposter")
    if st then
      local into = st.player.expTransform and st.player.expTransform.species
      log(("Ditto battler: transformed %s into %s"):format(tostring(st.player.transformed), tostring(into)))
      check(st.player.transformed and true or false, "Ditto transformed on entry")
      check(into == sp("SLOWPOKE"), "into the Slowpoke")
      U.still(game, dir .. "/imposter.png")
      leave()
    end
  end

  -- 8. Commander: Tatsugiri hides in Dondozo in a trainer doubles battle
  local Trainers = require("src.core.game3.scripting.trainers")
  local foe, foeId
  for id = 1, 900 do
    local info = Trainers.info(id)
    if info and info.doubleBattle and (info.partySize or 0) >= 2 then foe, foeId = info, id break end
  end
  check(foe ~= nil, "found a double trainer " .. tostring(foeId))
  if foe then
    party({ { species = sp("DONDOZO"), level = 50, name = "DONDOZO", moves = { 33 } },
            { species = sp("TATSUGIRI"), level = 50, name = "TATSUGIRI", moves = { 33 } } })
    local okD, why = BattleBridge.start(Runtime._mod, game, foe, { wild = false, trainerId = foeId, double = true, noWhiteout = true })
    check(okD == true, "doubles battle started " .. tostring(why or ""))
    if okD and toMenu() then
      local st = Battle._st
      local dozo, tatsu
      for i = 0, 3 do
        local b = st.battlers and st.battlers[i]
        if b and b.species == sp("DONDOZO") then dozo = b end
        if b and b.species == sp("TATSUGIRI") then tatsu = b end
      end
      check(dozo ~= nil and tatsu ~= nil, "both are out")
      if dozo and tatsu then
        local s = dozo.stages
        log(("Dondozo stages atk %d def %d spa %d spd %d spe %d"):format(s.attack, s.defense, s.spAtk, s.spDef, s.speed))
        -- (a foe's Intimidate takes one Attack stage back: FireRed's first double trainer has two)
        check(s.attack >= 1 and s.defense == 2 and s.spAtk == 2 and s.spDef == 2 and s.speed == 2, "Dondozo rose by 2 in every stat")
        check(tatsu.__ndxAbCommanding == dozo, "Tatsugiri is commanding it")
        check(tatsu.semiInvulnerable == "VANISHED", "Tatsugiri is out of reach")
      end
      U.still(game, dir .. "/commander.png")
      leave()
    else
      check(false, ("the doubles battle reached the action menu (active %s, mode %s)"):format(
        tostring(Battle.isActive()), tostring(Ui._mode)))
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
