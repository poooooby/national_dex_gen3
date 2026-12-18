-- The gimmick viewer: every battle gimmick of ours in a real Gen 3 battle, one case at a time, to
-- look at and judge by eye. You play each battle yourself (R in the move menu, as in the game), or
-- let the viewer do it; keys jump between cases. Nothing is saved, and no option is changed for good.
--
-- From PowerShell (the engine root found next to this repo):  .\tools\gimmicks_viewer.ps1 [-Game emerald]
-- or by hand from the engine root:
--   POKEPORT_GAME=emerald POKEPORT_VERSION=emerald POKEPORT_DRIVER_PACED=1 \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gimmicks_viewer.lua love .
--
-- Keys (shown on the panel at the top):
--   ] / [            next / previous gimmick       Home          replay this one
--   End              Power-Up Look: cut-in <-> in place
--   Insert           play it for me: picks the gimmick with R and attacks with the first move
--   F9               hide / show the panel         F12           screenshot (SHOT_DIR, else the engine folder)
-- F1 (quick save) and F2 (quick load) are switched off: the viewer's game is a throwaway.
-- One of each: Mega Evolution, Primal Reversion, Ultra Burst, a Z-Move, Terastallization, then a Gym
-- Leader's Mega Evolution, Z-Move and Terastallization (through the trainer planner).
-- VIEWER_START=<n> starts at the n-th. The foe ones set WoobleDex's trainer planner for this run, so
-- WoobleSpawns' BOSS POWER-UPS plans nothing until the game restarts; if WoobleSpawns' TRAINER TEAMS
-- is on, it may give the Gym Leader its own team instead of the viewer's.

-- moves by National number (ours past 354 are mapped to the cart's index)
local MOVE = { TACKLE = 33, SPLASH = 150, FLAMETHROWER = 53, WATER_GUN = 55, ROCK_SLIDE = 157,
  PHOTON_GEYSER = 722 }
local OUTDOOR = { emerald = { "EM_ROUTE101", 10, 10 }, firered = { "FR_ROUTE1", 10, 10 },
  leafgreen = { "FR_ROUTE1", 10, 10 } }
local LEADERS = { "TRAINER_ROXANNE_1", "TRAINER_LEADER_BROCK", "TRAINER_BROCK", "TRAINER_ROXANNE" }

local function pretty(id)
  return (tostring(id):lower():gsub("_", " "):gsub("(%a)(%w*)", function(a, b) return a:upper() .. b end))
end

local function body(game, log)
  local U = require("tests.drivers.util")
  local Gfx = love.graphics
  local dir = os.getenv("SHOT_DIR")

  local function waitFor(pred, limit)
    for _ = 1, limit or 600 do
      if pred() then return true end
      U.wait(1)
    end
    return pred() and true or false
  end
  if not waitFor(function() return game.phase == "boot" and game.boot end, 900) then log("FAIL boot"); return end
  game:_handleBootAction({ action = "new_game", name = "WOOBLE", gender = 0 })
  U.wait(240)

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
  local P = require("src.core.game3.pokemon")
  local GAME = require("src.core.GameVersion").get()
  local C = require("src.core.game3.constants").of(GAME)
  local session = Runtime.getSession()
  if not session then log("FAIL no field session"); return end
  local spot = OUTDOOR[GAME]
  if spot then
    pcall(Map.load, nil, game, spot[1], { x = spot[2], y = spot[3], facing = "down" })
    session.x, session.y = spot[2], spot[3]
    Player.cellX, Player.cellY, Player.px, Player.py = spot[2], spot[3], spot[2] * 16, spot[3] * 16
    Player.targetX, Player.targetY, Player.facing = spot[2], spot[3], "down"
    U.wait(40)
  end
  local loader = game.mods
  local api = loader.exports.national_dex_gen3
  local G = api and api._gimmicks
  if not G then log("FAIL WoobleDex's battle gimmicks are not loaded"); return end
  local data = dofile("mods/national_dex_gen3/data/gimmicks.lua")
  local cartIndex = {}
  for _, row in ipairs(dofile("mods/national_dex_gen3/data/moves.lua")) do
    if row.api then cartIndex[row.api] = row.index end
  end
  local function move(n) return n <= 354 and n or cartIndex[n] end
  local function item(id)
    local ok, n = pcall(ItemsData.toNumericId, id)
    return ok and n or nil
  end
  local function species(id)
    local s = api.slotOf(id)
    if s then return s end
    local ok, v = pcall(function() return C.species.byName["SPECIES_" .. id] end)
    if ok and v then return v end
    local byName = rawget(P, "_byName")
    return byName and (byName[id] or byName[(id:gsub("[^%w]", ""))]) or nil
  end
  local function trainerId()
    for _, name in ipairs(LEADERS) do
      local ok, v = pcall(function() return C.trainers.byName[name] end)
      if ok and v then return v end
    end
  end
  for _, key in ipairs({ "MEGA_RING", "Z_RING", "TERA_ORB" }) do
    local id = item(key)
    if id and not Bag.has(session.bag, id) then Bag.add(session.bag, id, 1) end
  end

  -- ---------------------------------------------------------------- the cases
  local cases = {}
  local function add(label, spec)
    spec.label = label
    cases[#cases + 1] = spec
  end
  local WALL = { id = "WAILORD", level = 60, moves = { MOVE.SPLASH } } -- no type is immune to it
  add("Mega Evolution: Charizard to Mega Charizard X", { party = { { id = "CHARIZARD", item = "CHARIZARDITE_X",
    moves = { MOVE.FLAMETHROWER } } }, foe = WALL, want = "mega" })
  add("Primal Reversion: Groudon", { party = { { id = "GROUDON", item = "RED_ORB", moves = { MOVE.TACKLE } } },
    foe = WALL, form = "GROUDON_PRIMAL" })
  add("Ultra Burst: Necrozma (Dusk Mane)", { party = { { id = "NECROZMA_DUSK", item = "ULTRANECROZIUM_Z",
    moves = { MOVE.PHOTON_GEYSER, MOVE.TACKLE } } }, foe = WALL, want = "ultra" })
  add("Z-Move: Charizard's Inferno Overdrive", { party = { { id = "CHARIZARD", item = "FIRIUM_Z",
    moves = { MOVE.FLAMETHROWER, MOVE.TACKLE } } }, foe = WALL, want = "z" })
  add("Terastallization: Charizard, Tera Water", { party = { { id = "CHARIZARD", tera = "WATER",
    moves = { MOVE.WATER_GUN, MOVE.FLAMETHROWER } } }, foe = WALL, want = "tera" })
  local tid = trainerId()
  if tid then
    local you = { { id = "CHARIZARD", level = 70, moves = { MOVE.TACKLE } } }
    add("Foe Mega Evolution: a Gym Leader's Aerodactyl", { party = you, trainer = tid,
      foeParty = { { id = "AERODACTYL", level = 50, item = "AERODACTYLITE", moves = { MOVE.ROCK_SLIDE } } },
      plan = { slot = 1, kind = "mega" } })
    add("Foe Z-Move: a Gym Leader's Continental Crush", { party = you, trainer = tid,
      foeParty = { { id = "GOLEM", level = 50, item = "ROCKIUM_Z", moves = { MOVE.ROCK_SLIDE } } },
      plan = { slot = 1, kind = "z" } })
    add("Foe Terastallization: a Gym Leader's Tera Rock", { party = you, trainer = tid,
      foeParty = { { id = "NOSEPASS", level = 50, moves = { MOVE.ROCK_SLIDE } } },
      plan = { slot = 1, kind = "tera", teraType = "ROCK" } })
  else
    log("no Gym Leader found: no foe cases")
  end

  -- ---------------------------------------------------------------- state, panel, keys
  local ci = math.max(1, math.min(tonumber(os.getenv("VIEWER_START") or "") or 1, #cases))
  local pending = "load"
  local showPanel = true
  local status = ""
  local opts = loader.modOptions and loader.modOptions.national_dex_gen3
  local lookBefore = opts and opts.gimmick_look
  local look = lookBefore or "cutin"
  local function setLook(v)
    loader.modOptions = loader.modOptions or {}
    loader.modOptions.national_dex_gen3 = loader.modOptions.national_dex_gen3 or {}
    loader.modOptions.national_dex_gen3.gimmick_look = v
    loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "gimmick_look", value = v })
  end
  local function restoreLook()
    local o = loader.modOptions and loader.modOptions.national_dex_gen3
    if o and o.gimmick_look ~= lookBefore then
      o.gimmick_look = lookBefore
      loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "gimmick_look", value = lookBefore })
    end
  end
  local function case() return cases[ci] end
  local function title() return ("%d/%d %s"):format(ci, #cases, case().label) end

  local saved = {}
  local function hook(name, fn)
    saved[name] = love[name]
    love[name] = fn
  end
  local KEYS = { ["]"] = "next", ["["] = "prev", home = "load", ["end"] = "look", insert = "auto" }
  hook("keypressed", function(key, ...)
    if KEYS[key] then pending = KEYS[key]; return end
    if key == "f9" then showPanel = not showPanel; return end
    if key == "f1" or key == "f2" then status = "Quick save / load are off in the viewer"; return end
    if key == "f12" then
      local path = ("%s/gimmick_%s_%d.png"):format(dir or ".", case().label:gsub("[^%w]+", "_"), os.time())
      Gfx.captureScreenshot(function(img)
        local f = io.open(path, "wb")
        if f then f:write(img:encode("png"):getString()); f:close() end
      end)
      status = "Screenshot: " .. path
      return
    end
    return saved.keypressed(key, ...)
  end)
  hook("quit", function(...)
    restoreLook()
    if saved.quit then return saved.quit(...) end
  end)
  local font
  hook("draw", function(...)
    saved.draw(...)
    if not showPanel then return end
    font = font or Gfx.newFont(14)
    Gfx.push("all")
    Gfx.origin()
    local lines = {
      "GIMMICK VIEWER   " .. title() .. "   (look: " .. (look == "inplace" and "in place" or "cut-in") .. ")",
      "] next   [ previous   Home replay   End look   Insert play it for me   F9 panel   F12 screenshot",
      status,
    }
    Gfx.setFont(font)
    local w = 0
    for _, l in ipairs(lines) do w = math.max(w, font:getWidth(l)) end
    local h = font:getHeight() + 2
    Gfx.setColor(0.05, 0.06, 0.12, 0.82)
    Gfx.rectangle("fill", 8, 8, w + 16, h * (status ~= "" and 3 or 2) + 10, 6, 6)
    Gfx.setColor(1, 1, 1, 1)
    for i, l in ipairs(lines) do
      if l ~= "" then Gfx.print(l, 16, 13 + (i - 1) * h) end
    end
    Gfx.pop()
  end)

  -- ---------------------------------------------------------------- running a case
  local function stopBattle()
    local sc = G._state and G._state.scene
    if sc and sc.active() then pcall(sc.skip) end
    waitFor(function() return not (sc and sc.active()) end, 120)
    if Battle.isActive() then
      pcall(Battle.abort, "run")
      waitFor(function() return not Battle.isActive() end, 900)
    end
    U.wait(20)
  end
  local function buildMon(spec, level)
    local slot = species(spec.id)
    if not slot then return nil, "no species " .. spec.id end
    local ok = Party.giveMon(session, slot, spec.level or level, pretty(spec.id):upper():sub(1, 10),
      spec.personality and { fixedPersonality = spec.personality } or nil)
    if not ok then return nil, "could not give " .. spec.id end
    local mon = session.party[#session.party]
    local moves, pp = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
    for i, n in ipairs(spec.moves or {}) do
      local m = move(n)
      if m and i <= 4 then moves[i], pp[i] = m, 10 end
    end
    mon.moves, mon.pp, mon.maxPp = moves, pp, { pp[1], pp[2], pp[3], pp[4] }
    mon.item = spec.item and item(spec.item) or 0
    if spec.item and mon.item == 0 then status = "no item " .. spec.item end
    if spec.tera then
      mon.extra = mon.extra or {}
      mon.extra.national_dex_gen3 = mon.extra.national_dex_gen3 or {}
      mon.extra.national_dex_gen3.teraType = spec.tera
    end
    return mon
  end
  local function trainerFoe(c)
    local Trainers = require("src.core.game3.scripting.trainers")
    local foe = Trainers.foeFromId(c.trainer)
    if not foe then return nil end
    local template = foe.party[1]
    local party = {}
    for i, spec in ipairs(c.foeParty) do
      local m = {}
      for k, v in pairs(template) do m[k] = v end
      m.species, m.level = species(spec.id) or template.species, spec.level
      -- (the battle reads `item`; the party keeps `heldItem`, as WoobleSpawns' teams do)
      local held = spec.item and item(spec.item) or nil
      m.heldItem, m.heldItemId, m.item = held, held, held
      m.nativeNpcTrainer = nil -- (a made-up team: the game's own trainer data would put its items back)
      m.moves = {}
      for j, n in ipairs(spec.moves) do m.moves[j] = move(n) end
      party[i] = m
    end
    foe.party = party
    -- (the lead is built from these top-level fields, the rest from the party)
    local lead = party[1]
    foe.species, foe.level, foe.moves, foe.nativeNpcTrainer = lead.species, lead.level, lead.moves, nil
    foe.item, foe.heldItem, foe.heldItemId = lead.item, lead.heldItem, lead.heldItemId
    return foe
  end
  local function atMenu()
    local sc = G._state and G._state.scene
    return Battle.isActive() and Ui._mode == "menu" and not Anim.busy() and not (sc and sc.active())
  end
  -- to the action menu, A through the messages on the way (never while an animation or scene plays)
  local function toMenu(limit)
    for _ = 1, limit or 2400 do
      if atMenu() or not Battle.isActive() then return atMenu() end
      local sc = G._state and G._state.scene
      if Ui.dialogPending and Ui.dialogPending() and not Anim.busy() and not (sc and sc.active()) then
        U.tap(game, "a")
      else
        U.wait(1)
      end
    end
    return atMenu()
  end
  local function load()
    local c = case()
    love.window.setTitle("WoobleDex gimmick viewer - " .. title())
    status = "Starting..."
    stopBattle()
    session.party = {}
    for _, spec in ipairs(c.party) do
      local _, err = buildMon(spec, 70)
      if err then status = err; log(title() .. ": " .. err); return end
    end
    local ok, err
    if c.trainer then
      api.gimmicks.setTrainerPlanner(function() return c.plan end)
      local foe = trainerFoe(c)
      if not foe then status = "no trainer"; return end
      ok, err = BattleBridge.start(Runtime._mod, game, foe, { trainerId = c.trainer, fade = os.getenv("VIEWER_FADE") == "1" })
    else
      local f = c.foe
      ok, err = BattleBridge.startWild(Runtime._mod, game,
        { species = species(f.id), level = f.level, moves = { move(f.moves[1]) } }, { fade = os.getenv("VIEWER_FADE") == "1" })
    end
    if not ok then status = "Battle did not start: " .. tostring(err); log(title() .. ": " .. status); return end
    waitFor(function() return Battle.isActive() end, 600)
    toMenu()
    status = c.want and "Your move: R in the move menu picks it (or Insert)" or
      (c.plan and "Attack: the foe answers on its first turn (or Insert)" or "Watch it come in")
    log("case " .. title())
  end
  local menuShot = nil
  local function auto()
    local c = case()
    if not toMenu(600) then status = "Not at the action menu"; return false end
    U.tap(game, "a")
    if not waitFor(function() return Ui._mode == "moves" end, 120) then status = "The move menu did not open"; return false end
    U.wait(10)
    local st = Battle._st
    -- (self-test: the move menu with the button, unlit)
    if menuShot then menuShot("m0") end
    if c.want and st then
      for _ = 1, 4 do
        if G.selected(st.player) == c.want then break end
        U.tap(game, "r")
        U.wait(10)
        if os.getenv("VIEWER_SELFTEST") == "1" then log("  after R: " .. tostring(G.selected(st.player)) .. " mode " .. tostring(Ui._mode)) end
      end
      if G.selected(st.player) ~= c.want then
        status = ("Not offered: %s (offer: %s)"):format(c.want, tostring(G.offer(st, st.player)))
        return false
      end
      if menuShot then menuShot("m1") end
    end
    U.tap(game, "a")
    status = "Playing..."
    return true
  end

  if os.getenv("VIEWER_SELFTEST") == "1" then
    -- (each once, played for you: the log says what changed, a shot mid-way and after)
    local fails = 0
    -- (VIEWER_ONLY=1,4: just those; VIEWER_BURST=n: n shots 12 frames apart once it plays)
    local only = os.getenv("VIEWER_ONLY")
    local burst = tonumber(os.getenv("VIEWER_BURST") or "") or 0
    -- (VIEWER_LOOK=inplace / cutin: the Power-Up Look for this run, put back after)
    if os.getenv("VIEWER_LOOK") then setLook(os.getenv("VIEWER_LOOK")) end
    for n = 1, #cases do
      if only and not ("," .. only .. ","):find("," .. n .. ",", 1, true) then goto skip end
      ci = n
      if dir then menuShot = function(tag) U.shot(game, ("%s/self_%02d_%s.png"):format(dir, n, tag)) end end
      load()
      local c = case()
      local ok = Battle.isActive() and toMenu(3000)
      local st0 = Battle._st
      local before = st0 and { you = st0.player.species, foe = st0.enemy.species } or {}
      if ok then ok = auto() end
      if ok and dir and burst > 0 then
        for i = 1, burst do
          U.wait(12)
          U.shot(game, ("%s/self_%02d_burst%02d.png"):format(dir, n, i))
          if Ui.dialogPending and Ui.dialogPending() then U.tap(game, "a") end
        end
      elseif ok and dir then
        U.wait(45)
        U.shot(game, ("%s/self_%02d_a.png"):format(dir, n))
      end
      local back = ok and (toMenu(3000) or not Battle.isActive())
      local st = Battle._st
      local you, foe = st and st.player, st and st.enemy
      local line = ("%s | you %s->%s tera %s | foe %s->%s tera %s | %s"):format(title(),
        tostring(before.you), tostring(you and you.species), tostring(you and you.__ndxTera),
        tostring(before.foe), tostring(foe and foe.species), tostring(foe and foe.__ndxTera), status)
      local good = ok ~= false and back
      if c.form then
        good = good and you and you.species == species(c.form)
      elseif c.want == "mega" or c.want == "ultra" then
        good = good and you and you.species ~= before.you
      elseif c.want == "tera" then
        good = good and you and you.__ndxTera ~= nil
      elseif c.plan then
        local foeUses = st and st.__ndxGimmick and st.__ndxGimmick[1]
        good = good and foeUses and foeUses[c.plan.kind] == true
      end
      if not good then fails = fails + 1 end
      log((good and "ok   " or "FAIL ") .. line)
      if dir and Battle.isActive() then U.shot(game, ("%s/self_%02d_b.png"):format(dir, n)) end
      ::skip::
    end
    stopBattle()
    restoreLook()
    log(("%d failures"):format(fails))
    return
  end

  while true do
    local act = pending
    pending = nil
    if act == "next" then
      ci = ci % #cases + 1
      act = "load"
    elseif act == "prev" then
      ci = (ci - 2) % #cases + 1
      act = "load"
    elseif act == "look" then
      look = look == "inplace" and "cutin" or "inplace"
      setLook(look)
      status = "Power-Up Look: " .. (look == "inplace" and "in place" or "cut-in") .. " (Home replays)"
    elseif act == "auto" then
      auto()
    end
    if act == "load" then load() end
    U.wait(1)
  end
end

return function(game)
  local dir = os.getenv("SHOT_DIR")
  local logFile = dir and io.open(dir .. "/viewer.log", "w")
  local function log(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    local line = table.concat(parts, " ")
    print("[viewer]", line)
    if logFile then logFile:write(line, "\n"); logFile:flush() end
  end
  local ok, err = xpcall(function() body(game, log) end, debug.traceback)
  if not ok then log("VIEWER ERROR:", tostring(err)) end
  if logFile then logFile:close() end
  love.event.quit()
end
