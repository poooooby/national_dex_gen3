-- Driver: Mega Evolution on Black and White in a real window: the button in the moves menu on one screen and on
-- two, the cut-in, the form afterwards, and Primal Reversion. KIND=z: a Z-Move, then a Z-Splash instead.
-- KIND=tera: Terastallization (TYPE=, else WATER; SPECIES=, else CHARIZARD).
-- LOOK=inplace: on the battlefield, not as a cut-in.
-- KIND=form: a form its Ability makes (SPECIES=, else AEGISLASH): it attacks once, and is hit.
--   SHOT_DIR=<dir> POKEPORT_VERSION=black \
--   POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen5_gimmicks_probe.lua love .
return function(game)
  local dir, fails, g = os.getenv("SHOT_DIR") or ".", 0, love.graphics
  local function log(...) print("[gen5gim]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
  local function shot(name)
    game:draw()
    local both = g.newCanvas(512, game.dualScreen and 768 or 384, { dpiscale = 1 })
    g.push("all"); g.reset(); g.setCanvas(both)
    g.draw(game.canvas, 0, 0, 0, 512 / game.canvas:getWidth())
    if game.dualScreen then g.draw(game.bottom, 0, 384, 0, 512 / game.bottom:getWidth()) end
    g.pop()
    local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
    f:write(both:newImageData():encode("png"):getString()); f:close()
  end
  local function step(n) for i = 1, n do game:step(1 / 60); if i % 8 == 0 then coroutine.yield() end end end
  local function press(...) for _, key in ipairs({ ... }) do game:press(key); step(8) end end
  for _ = 1, 30 do coroutine.yield() end
  if os.getenv("LOOK") then game.mods.modOptions.national_dex_gen3 = game.mods.modOptions.national_dex_gen3 or {}; game.mods.modOptions.national_dex_gen3.gimmick_look = os.getenv("LOOK") end
  local api, b = game.mods.exports.national_dex_gen3, game.battle
  local Records, Identity = require("src.world.game5.Records"), require("src.core.game5.Identity")
  local function item(id) return (assert(Records.number(game, "item", id), id)) end
  local p = require("src.core.game5.Profile").new(game.version)
  p.name, p.stage, p.starter, p.postgame, p.nationalDex = "Hilbert", 65, 495, true, true
  p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
  local function teach(m, list)
    m.moves = {}
    for i, n in ipairs(list) do m.moves[i] = { id = n, pp = b:move(n).pp } end
  end
  local function mon(id, level, moves)
    local m = Identity.wild(b, p, Records.number(game, "species", id), level, nil, { lead = {} })
    if moves then teach(m, moves) end
    require("src.core.game5.Party").register(p, m)
    return m
  end
  p.party = { mon("CHARIZARD", 60), mon("GROUDON", 60) }
  p.badges = { true, true, true, true, true, true, true, true }
  p.party[1].item, p.party[2].item = item("CHARIZARDITE_X"), item("PRIMAL_RED_ORB")
  local G = require("src.core.game5.Battle").__ndxPower.on.G
  local Z = os.getenv("KIND") == "z"
  if Z then
    p.party = { mon("CHARIZARD", 60, { 53, 19, 33, 261 }), mon("SNORLAX", 60, { 150, 33 }) }
    p.party[1].item, p.party[2].item = item("FIRIUM_Z"), item("NORMALIUM_Z")
  end
  local TERA = os.getenv("KIND") == "tera"
  if TERA then
    p.party = { mon(os.getenv("SPECIES") or "CHARIZARD", 60, { 851, 19, 33, 55 }), mon("SNORLAX", 60, { 150, 33 }) }
    G.opts.setTera(p.party[1], os.getenv("TYPE") or "WATER")
  end
  local FORM = os.getenv("KIND") == "form"
  if FORM then p.party = { mon(os.getenv("SPECIES") or "AEGISLASH", 60, { 57, 33 }) } end
  local FOX = FORM and os.getenv("SPECIES") == "ZOROARK"
  if FOX then p.party[2] = mon("PIDGEOT", 60) end -- (whom it looks like)
  game.player, game.continue = p, nil
  check((G.hand() or {}).id == "MEGA_RING", "the ring")
  if Z then check((G.hand() or {}).id == "Z_RING", "the Z-Ring") end
  if TERA then
    G.hand()
    check((G.hand() or {}).id == "TERA_ORB", "the Tera Orb")
  end
  game:scene("field"); step(30)
  local Input = require("src.core.Input")
  local function fight(options)
    game.script = coroutine.create(function() game:fight("wild", options) end)
    assert(coroutine.resume(game.script))
    local n = 0
    while n < 9000 and not (b.mode == "commands" and game.mode == "battle") do step(8); n = n + 8 end
    check(b.mode == "commands", "a battle")
  end
  -- what plays over the window is in the window alone
  local function window(name)
    love.graphics.captureScreenshot(function(data)
      local f = io.open(dir .. "/" .. name .. ".png", "wb")
      if f then f:write(data:encode("png"):getString()); f:close() end
    end)
    coroutine.yield(); coroutine.yield()
  end
  fight({ species = 143, level = Z and 90 or TERA and 55 or 40 })
  b.showCursor = true
  press("a"); step(30)
  check(b.mode == "moves", "the moves menu")
  if FORM then
    local was = b.hero.id
    local masks = FOX and require("src.core.game5.Battle").__ndxIllusion.masks
    if masks then check(masks[b.hero] ~= nil, "in disguise") end
    if game.dualScreen then game:keypressed("f6"); game:keyreleased("f6"); step(8) end
    window("01_before")
    press("a")
    for i = 1, 99 do
      for _ = 1, 12 do coroutine.yield() end
      window(("40_form_%02d"):format(i))
      if b.mode == "commands" then break end
    end
    if masks then check(masks[b.hero] == nil, "found out") else check(b.hero.id ~= was, "another form") end
    log(fails .. " failures")
    return love.event.quit(0)
  end
  local function screens() game:keypressed("f6"); game:keyreleased("f6"); step(8) end
  if not game.dualScreen then screens() end
  window("01_two_screens")
  require("src.core.game5.View").tap(game, 40, 170); step(8)
  check(select(2, G.shown(b, b.hero)) == true, "a tap picks it")
  window("02_picked")
  screens()
  window("03_one_screen")
  require("src.core.game5.View").tap(game, 40, 112); step(8)
  check(select(2, G.shown(b, b.hero)) == false, "a tap there puts it back")
  require("src.core.game5.View").tap(game, 40, 112); step(8)
  if not os.getenv("ONE") then screens() end
  press("a")
  for i = 1, 60 do
    for _ = 1, 10 do coroutine.yield() end
    if i % 3 == 0 then window(("10_scene_%02d"):format(i / 3)) end
    if b.mode == "commands" then break end
  end
  -- (a cut-in goes by the clock, not by steps)
  local function rest()
    local till = love.timer.getTime() + 25
    while b.mode ~= "commands" and love.timer.getTime() < till do coroutine.yield() end
  end
  rest()
  if Z or TERA then
    check(b.ndxPower.uses.places[1][Z and "z" or "tera"], "it happened")
    window("20_after")
    log(fails .. " failures")
    return love.event.quit(0)
  end
  check(b.hero.id == G.opts.numberOf("CHARIZARD_MEGA_X"), "Mega Charizard X")
  window("20_after")
  b.cursor = 3; press("a"); step(20)
  b:advance(2)
  for i = 1, 12 do for _ = 1, 40 do coroutine.yield() end window(("30_primal_%02d"):format(i)) end
  rest()
  window("40_primal_after")
  check(b.hero.id == G.opts.numberOf("GROUDON_PRIMAL"), "Primal Groudon")
  log(fails .. " failures")
  love.event.quit(0)
end
