-- Driver: Mega Evolution in a real HeartGold / SoulSilver window: the button in the moves menu (by R and by a
-- tap), the cut-in, the form afterwards, and Primal Reversion on a wild Kyogre's side. Shots in SHOT_DIR.
-- KIND=tera: Terastallization (TYPE=, else WATER; SPECIES=, else CHARIZARD).
-- KIND=form: a form its Ability makes instead (SPECIES=, else AEGISLASH): it attacks once, and is hit.
-- LOOK=inplace: on the battlefield, not as a cut-in.
-- KIND=z: a Z-Move instead (the names in the menu, the cut-in, the move), and Z-Splash.
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local fails = 0
  local function log(...) print("[gen4d]", ...); io.stdout:flush() end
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
  if os.getenv("LOOK") then game.mods.modOptions.national_dex_gen3 = game.mods.modOptions.national_dex_gen3 or {}; game.mods.modOptions.national_dex_gen3.gimmick_look = os.getenv("LOOK") end
  for _ = 1, 600 do if game.title then break end wait(1) end
  wait(20)
  local Roster = require("src.core.game4.battle.Roster")
  local Identity = require("src.core.game4.Identity")
  local ids = require("src.mods.gen4.Ids").of(game.cart)
  local G = require("src.core.game4.battle.Battle").__ndxPower.on.G
  local function mon(id, level, item)
    local r = { species = ids:id("species", id), level = level, pid = 5, item = item and G.byId[item].index }
    local built = Roster.mon(game.cart, r)
    r.moves, r.pp, r.hp, r.maxHp, r.experience = {}, {}, built.maxHp, built.maxHp, built.experience
    for i, move in ipairs(built.moves) do r.moves[i], r.pp[move.key] = move.id, move.maxPP end
    pcall(Identity.prepare, game.cart, r)
    return r
  end
  game.title = nil
  game:newGame(0, "GOLD")
  wait(60)
  local p = game.player
  p.dex, p.bag, p.nationalDex, p.badges, p.money = true, true, true, 8, 500000
  p.party = { mon("CHARIZARD", 60, "CHARIZARDITE_X"), mon("GROUDON", 60, "RED_ORB") }
  check((G.hand() or {}).id == "MEGA_RING", "the ring")
  local Z = os.getenv("KIND") == "z"
  if Z then
    p.party[1] = mon("CHARIZARD", 60, "FIRIUM_Z")
    p.party[1].moves = { 53, 19, 33, 261 }
    p.party[1].pp = { ["53"] = 15, ["19"] = 15, ["33"] = 35, ["261"] = 15 }
    check((G.hand() or {}).id == "Z_RING", "the Z-Ring")
  end
  local TERA = os.getenv("KIND") == "tera"
  if TERA then
    p.party[1] = mon(os.getenv("SPECIES") or "CHARIZARD", 60)
    p.party[1].moves = { 851, 19, 33, 55 }
    p.party[1].pp = { ["851"] = 10, ["19"] = 15, ["33"] = 35, ["55"] = 25 }
    G.opts.setTera(p.party[1], os.getenv("TYPE") or "WATER")
    G.hand()
    check((G.hand() or {}).id == "TERA_ORB", "the Tera Orb")
  end
  local FORM = os.getenv("KIND") == "form"
  if FORM then
    p.party[1] = mon(os.getenv("SPECIES") or "AEGISLASH", 60)
    p.party[1].moves, p.party[1].pp = { 57, 33 }, { ["57"] = 15, ["33"] = 35 }
    if os.getenv("SPECIES") == "ZOROARK" then p.party[2] = mon("PIDGEOT", 60) end -- (whom it looks like)
  end
  local function choose()
    for _ = 1, 150 do
      local b = game.battle
      if b and b.phase == "choose" and b.chooseStart and not b.transition and not b.anim and not b.panel then break end
      key("z", 10)
    end
    local b = game.battle
    for _ = 1, 6 do if b.menu == "moves" then break end key("z", 20) end
    return b
  end
  check(pcall(function() game:startBattle((TERA or FORM) and 143 or 382, (Z or TERA) and 60 or FORM and 45 or 40, function() end) end), "a battle")
  local b = choose()
  check(b.menu == "moves", "the moves menu")
  wait(10) shot("01_button")
  if FORM then
    local was = b.ally.species
    local masks = os.getenv("SPECIES") == "ZOROARK" and require("src.core.game4.battle.Battle").__ndxIllusion.masks
    if masks then check(masks[b.ally] ~= nil, "in disguise") end
    key("z", 1)
    for i = 1, 170 do wait(9) shot(("40_form_%03d"):format(i)) if b.phase == "choose" then break end if i % 6 == 0 then key("z", 1) end end
    if masks then check(masks[b.ally] == nil, "found out") else check(b.ally.species ~= was, "another form") end
    log(fails .. " failures")
    love.event.quit(0)
    return wait(5)
  end
  key("e", 20)
  check(select(2, G.shown(b, b.ally)) == true, "R picks it")
  shot("02_picked")
  key("e", 20)
  check(select(2, G.shown(b, b.ally)) == false, "and puts it back")
  b:mousepressed(60, 340, 1) wait(10)
  check(select(2, G.shown(b, b.ally)) == true, "a tap too")
  key("z", 1)
  for i = 1, 40 do wait(8) shot(("10_scene_%02d"):format(i)) if b.phase == "choose" then break end end
  for i = 1, 4 do key("z", 40) shot("20_after_" .. i) end
  if TERA then check(b.ally.ndxTera ~= nil, "it Terastallized")
  elseif Z then check(b.ndxPower.uses.places[1].z, "the Z-Move happened")
  else check(b.ally.species == ids:id("species", "CHARIZARD_MEGA_X"), "Mega Charizard X") end
  if TERA then
    -- a move of its own seen from its start to its end
    b:_act(b.ally.moves[1], b.foe)
    for i = 1, 24 do wait(9) shot(("25_move_%02d"):format(i)) if b.phase == "choose" then break end end
    for _ = 1, 4 do key("z", 40) end
  end
  b = choose()
  shot("30_mega_menu")
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
