-- Driver: the newer abilities in a real HeartGold / SoulSilver window: name and words on the Summary, and one
-- that does something as it comes out. Shots in SHOT_DIR.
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
  for _ = 1, 600 do if game.title then break end wait(1) end
  wait(20)
  local Roster = require("src.core.game4.battle.Roster")
  local Identity = require("src.core.game4.Identity")
  local ids = require("src.mods.gen4.Ids").of(game.cart)
  local function species(id) return ids:id("species", id) end
  local function mon(id, level, extra)
    local r = { species = species(id), level = level, pid = 5 }
    for k, v in pairs(extra or {}) do r[k] = v end
    local built = Roster.mon(game.cart, r)
    r.moves, r.pp, r.hp, r.maxHp, r.experience = r.moves or {}, {}, built.maxHp, built.maxHp, built.experience
    for i, move in ipairs(built.moves) do r.moves[i], r.pp[move.key] = move.id, move.maxPP end
    pcall(Identity.prepare, game.cart, r)
    return r
  end
  game.title = nil
  game:newGame(0, "GOLD")
  wait(60)
  local p = game.player
  p.dex, p.bag, p.nationalDex, p.badges, p.money = true, true, true, 8, 500000
  p.party = {}
  for i, id in ipairs({ "INDEEDEE", "GHOLDENGO", "TOXTRICITY", "ORBEETLE", "KOMMO_O", "TINKATON" }) do p.party[i] = mon(id, 60) end
  local Menu = require("src.core.game4.FieldMenu")
  check(pcall(function() game.menu = Menu.new(game); game.menu:choose(game, 2) end), "the party opens")
  wait(90)
  key("z", 60); key("z", 90); key("tab", 30); key("right", 60)
  for i = 1, #p.party do shot(("0%d_summary"):format(i)); key("down", 60) end
  game.menu = nil
  wait(10)
  check(pcall(function() game:startBattle(143, 40, function() end) end), "a battle")
  for i = 1, 14 do wait(70); shot("10_out_" .. i) key("z", 4) end
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
