-- Driver: with Galar Rising (max_raids) loaded, one Pokémon on HeartGold / SoulSilver or Black / White goes through
-- everything the rule allows: Dynamax, back to its size, a Z-Move, then it Terastallizes, and nothing is left.
-- FIRST=mega: Mega Evolution first, after which nothing is offered. Shots in SHOT_DIR.
-- PROBE_WIN=WxH: one screen in a window of that size, and what each change looks like, SHOTS moments of it, STEP seconds apart (with
-- WoobleView: whether it reaches the sides). LOOK=inplace: on the battlefield, not as a cut-in.
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local five = require("src.core.GameVersion").generation() == 5
  local fails = 0
  local function log(...) print("[order]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function wait(n) for _ = 1, n do coroutine.yield() end end
  local function shot(name)
    love.graphics.captureScreenshot(function(data)
      local f = io.open(dir .. "/" .. name .. ".png", "wb")
      if f then f:write(data:encode("png"):getString()); f:close() end
    end)
    wait(2)
  end
  local function key(k, n)
    game:keypressed(k, false, k); wait(2)
    if game.keyreleased then pcall(game.keyreleased, game, k) end
    if love.keyreleased then pcall(love.keyreleased, k) end
    wait(n or 12)
  end
  local function finish() log(fails .. " failures"); love.event.quit(0); wait(5) end
  if five then game.saveGame = function() return true end
  else for _ = 1, 600 do if game.title then break end wait(1) end end
  wait(20)
  local ww, wh = (os.getenv("PROBE_WIN") or ""):match("^(%d+)x(%d+)$")
  if ww then love.window.setMode(tonumber(ww), tonumber(wh), { resizable = true, vsync = 0 }); game.dualScreen = false; wait(20) end
  if os.getenv("LOOK") then
    game.mods.modOptions.national_dex_gen3 = game.mods.modOptions.national_dex_gen3 or {}
    game.mods.modOptions.national_dex_gen3.gimmick_look = os.getenv("LOOK")
  end
  local Battle = require(five and "src.core.game5.Battle" or "src.core.game4.battle.Battle")
  local G = Battle.__ndxPower.on.G
  local dex = game.mods.exports.national_dex_gen3
  local max = game.mods.exports.max_raids
  if not (max and max._test) then check(false, "Galar Rising is loaded") return finish() end
  max._test.dmaxMode("all")
  max.dens.awake = function() return true end
  local FIRST = os.getenv("FIRST")
  local held = FIRST == "mega" and "CHARIZARDITE_X" or "FIRIUM_Z"
  local p
  if five then
    local Records, Identity = require("src.world.game5.Records"), require("src.core.game5.Identity")
    p = require("src.core.game5.Profile").new(game.version)
    p.name, p.stage, p.starter, p.postgame, p.nationalDex = "Hilbert", 65, 495, true, true
    p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
    local mon = Identity.wild(game.battle, p, Records.number(game, "species", "CHARIZARD"), 70, nil, { lead = {} })
    mon.moves = {}
    for i, n in ipairs({ 53, 19, 33, 182 }) do mon.moves[i] = { id = n, pp = game.battle:move(n).pp } end
    require("src.core.game5.Party").register(p, mon)
    mon.item = assert(Records.number(game, "item", held))
    p.party, p.badges = { mon }, { true, true, true, true, true, true, true, true }
    game.player, game.continue = p, nil
  else
    local Roster, Identity = require("src.core.game4.battle.Roster"), require("src.core.game4.Identity")
    game.title = nil
    game:newGame(0, "GOLD") wait(60)
    p = game.player
    local r = { species = 6, level = 70, pid = 5, item = G.byId[held].index }
    local built = Roster.mon(game.cart, r)
    r.moves, r.pp, r.hp, r.maxHp, r.experience = { 53, 19, 33, 182 }, { ["53"] = 15, ["19"] = 15, ["33"] = 35, ["182"] = 10 },
      built.maxHp, built.maxHp, built.experience
    pcall(Identity.prepare, game.cart, r)
    p.party = { r }
    p.dex, p.bag, p.nationalDex, p.badges = true, true, true, 8
  end
  for _ = 1, 3 do G.hand() end
  check(G.has("MEGA_RING") and G.has("Z_RING") and G.has("TERA_ORB"), "the key items")
  if five then
    game:scene("field") wait(30)
    game.script = coroutine.create(function() game:fight("wild", { species = 143, level = 100 }) end)
    assert(coroutine.resume(game.script))
  else game:startBattle(143, 100, function() end) end
  local function mine() local b = game.battle return five and b.hero or b.ally end
  -- (a cut-in leaves the menu as it was)
  local function inMoves(b) return not dex.powerButton.scene() and (five and b.mode == "moves" or not five and b.phase == "choose" and b.menu == "moves" and not b.transition and not b.panel) end
  local function menu()
    local till = love.timer.getTime() + 45
    while love.timer.getTime() < till do
      local b = game.battle
      -- (nobody faints: it goes on until everything was tried)
      if b and b.foe and mine() then
        b.foe.hp, mine().hp = b.foe.maxHp, mine().maxHp
        for _, m in ipairs(b.foe.moves or {}) do if type(m) == "table" then m.id = 150 end end
        if type((b.foe.moves or {})[1]) == "number" then b.foe.moves = { 150 } end
      end
      if b and inMoves(b) then break end
      if not five then key("z", 8)
      elseif game.mode == "battle" and b.mode == "commands" then game:press("a") wait(8)
      else wait(8) end
    end
    check(inMoves(game.battle), "the moves menu")
    local b = game.battle
    wait(20)
    return b
  end
  local function offers(b)
    local out = {}
    local first = G.shown(b, mine())
    if not first then return "nothing" end
    for i = 1, G.count(b) do
      out[i] = G.shown(b, mine())
      G.cycle(b, mine())
    end
    return table.concat(out, " ")
  end
  -- (what R and L do)
  local function to(b, kind)
    for _ = 1, 6 do if G.shown(b, mine()) == kind then break end dex.powerButton.cycle() end
    dex.powerButton.toggle()
    wait(8)
  end
  local function go(name)
    if five then game:press("a") else key("z", 10) end
    if not (ww and name) then return wait(60) end
    local start = love.timer.getTime()
    for i = 1, tonumber(os.getenv("SHOTS")) or 16 do
      while love.timer.getTime() < start + i * (tonumber(os.getenv("STEP")) or 0.45) do wait(1) end
      shot(("scene_%s_%02d"):format(name, i))
    end
  end
  local b = menu()
  local dx = max.dynamaxButton
  if FIRST == "mega" then
    check(offers(b) == "mega tera dynamax", "first: " .. offers(b))
    to(b, "mega")
    shot("10_mega")
    go("mega")
    b = menu()
    check(dex.gimmicks.changed(b, mine()) == "mega", "Mega Charizard X")
    check(offers(b) == "nothing", "then: " .. offers(b))
    shot("11_nothing")
    return finish()
  end
  check(offers(b) == "z tera dynamax", "first: " .. offers(b))
  shot("01_first")
  to(b, "dynamax")
  check(dx.picked(mine()) == true, "R picks Dynamax on our button")
  wait(10) shot("02_dynamax_picked")
  dex.powerButton.cycle()
  check(dx.picked(mine()) == false, "L takes it back")
  to(b, "dynamax")
  local hp = mine().maxHp
  go("dynamax")
  b = menu()
  check(dx.active(mine()) and mine().maxHp > hp, ("it is Dynamaxed (%d -> %d)"):format(hp, mine().maxHp))
  check(offers(b) == "nothing", "meanwhile: " .. offers(b))
  shot("03_dynamaxed")
  for _ = 1, 4 do
    if not dx.active(mine()) then break end
    go()
    b = menu()
  end
  check(not dx.active(mine()) and mine().maxHp == hp, "its own size again: " .. mine().maxHp)
  check(offers(b) == "z tera", "after it: " .. offers(b))
  to(b, "z")
  wait(10) shot("04_z_picked")
  go("z")
  b = menu()
  check(offers(b) == "tera", "after the Z-Move: " .. offers(b))
  to(b, "tera")
  go("tera")
  b = menu()
  check(dex.gimmicks.changed(b, mine()) == "tera", "it Terastallized")
  check(offers(b) == "nothing", "and at the end: " .. offers(b))
  shot("05_end")
  finish()
end
