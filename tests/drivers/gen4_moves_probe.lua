-- Driver: the newer moves in a real HeartGold / SoulSilver window, with the pictures of their stand-ins.
-- One battle a move against a trainer, the clock run fast. PART=1/2 does the first of two halves; SHOTS=a,b
-- (National move numbers) are photographed. Shots in SHOT_DIR.
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local part, parts = (os.getenv("PART") or "1/1"):match("(%d+)/(%d+)")
  local wanted = {}
  for n in (os.getenv("SHOTS") or "581,588,564,864,694"):gmatch("%d+") do wanted[tonumber(n)] = true end
  local fails = 0
  local function log(...) print("[gen4m]", ...); io.stdout:flush() end
  local function wait(n) for _ = 1, n do coroutine.yield() end end
  local function shot(name)
    love.graphics.captureScreenshot(function(data)
      local f = io.open(dir .. "/" .. name .. ".png", "wb")
      if f then f:write(data:encode("png"):getString()); f:close() end
    end)
    wait(2)
  end
  for _ = 1, 600 do if game.title then break end wait(1) end
  wait(20)
  game.title = nil
  game:newGame(0, "GOLD")
  wait(60)
  local Roster = require("src.core.game4.battle.Roster")
  local Identity = require("src.core.game4.Identity")
  local function mon(species, level, moves)
    local built = Roster.mon(game.cart, { species = species, level = level, pid = species * 7, moves = moves })
    local r = { species = species, level = level, pid = species * 7, moves = moves, pp = {}, hp = built.maxHp,
      maxHp = built.maxHp, experience = built.experience }
    for _, move in ipairs(built.moves) do r.pp[move.key] = move.maxPP end
    pcall(Identity.prepare, game.cart, r)
    return r
  end
  local done, slow = 0, 0
  local count = tonumber(os.getenv("COUNT") or 999)
  local only = os.getenv("ONLY") -- National numbers, comma separated
  if only then only = "," .. only .. "," end
  for at, n in ipairs(require("src.core.game4.MoveList").list()) do
    if fails > 5 or done >= count then break end
    if (only and only:find("," .. n .. ",", 1, true)) or not only and at % tonumber(parts) == tonumber(part) - 1 then
      game.player.party = { mon(143, 60, { n, 150 }), mon(20, 50, { 33 }) }
      local over
      local ok, err = xpcall(function()
        game:startBattle(131, 60, function(result) over = result or true end)
        for i = 1, 600 do
          local b = game.battle
          if b and b.phase == "choose" then break end
          game:update(1 / 15)
          if b and not b.transition and not b.anim and i % 3 == 0 then b:keypressed("z") end
          if i % 40 == 0 then wait(1) end
        end
        local b = assert(game.battle, "no battle")
        assert(b.phase == "choose", "never gets to choose: " .. tostring(b.phase) .. " " .. tostring(b.message))
        b.ally.speed = 500
        b:_act(b.ally.moves[1], b.foe)
        local seen
        for i = 1, 900 do
          game:update(1 / 20)
          if not b.anim and i % 3 == 0 and b.phase ~= "choose" then b:keypressed("z") end
          if i % 8 == 0 then
            wait(1) -- draws it
            if wanted[n] and i < 90 then shot(("m%d_%02d"):format(n, i)) end
          end
          -- A faint ends it: the next Pokemon's panel is not this driver's business. (Lapras's own Sheer
          -- Cold plays for 15 seconds.)
          if over or not b.anim and (b.ally.hp == 0 or b.foe.hp == 0) or b.phase == "choose" and i > 8 then seen = true break end
        end
        if not seen then slow = slow + 1 log("still at it: " .. n .. " " .. tostring(b.phase) .. " anim " .. tostring(b.anim and (b.anim.id or b.anim.script or true))
          .. " timer " .. tostring(b.timer) .. " panel " .. tostring(b.panel ~= nil) .. " | " .. tostring(b.message)) end
      end, debug.traceback)
      done = done + 1
      if not ok then fails = fails + 1 log("FAIL move " .. n .. ": " .. tostring(err):sub(1, 500)) end
      game.battle, game.dialog = nil, nil
    end
  end
  log(("%.1f s"):format(os.clock()))
  log(done .. " moves, " .. slow .. " slow, " .. fails .. " failures")
  love.event.quit()
end
