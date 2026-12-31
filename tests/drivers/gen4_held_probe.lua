-- Driver: the newer held items in a real HeartGold / SoulSilver window: the Department Store's counter,
-- the Bag, and battles in which they speak up (Air Balloon, Rocky Helmet, a Gem, Eject Button, Red Card,
-- a seed, the Assault Vest's refusal). Shots in SHOT_DIR.
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local fails = 0
  local function log(...) print("[gen4h]", ...); io.stdout:flush() end
  local function check(ok, what) if not ok then fails = fails + 1 end; log((ok and "ok   " or "FAIL ") .. what) end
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
  local Roster, Rules = require("src.core.game4.battle.Roster"), require("src.core.game4.battle.Rules")
  local Holding = require("src.core.game4.battle.Holding")
  local Battle = require("src.core.game4.battle.Battle")
  local ids = require("src.mods.gen4.Ids").of(game.cart)
  local function item(id) return ids:id("item", id) end
  local function mon(species, level, moves, held)
    local r = { species = species, level = level, pid = 5, ability = 0, moves = moves, pp = {}, item = held and item(held) }
    local built = Roster.mon(game.cart, r)
    r.hp, r.maxHp, r.experience = built.maxHp, built.maxHp, built.experience
    for _, move in ipairs(built.moves) do r.pp[move.key] = move.maxPP end
    pcall(require("src.core.game4.Identity").prepare, game.cart, r)
    return r
  end
  game.title = nil
  game:newGame(0, "GOLD")
  wait(60)
  local p = game.player
  p.dex, p.bag, p.nationalDex, p.badges, p.money = true, true, true, 8, 500000
  p.party = { mon(143, 50, { 33 }) }

  game.menu = require("src.core.game4.Mart").new(game.cart, p, function() game.menu = nil end, 6)
  game.menu.audio, game.menu.game, game.fieldPanel = game.audio, game, true
  wait(60); shot("01_counter")
  for i = 1, 4 do game.menu.first, game.menu.cursor = 4 + 12 * i, 1; wait(15); shot("02_counter_" .. i) end
  game.menu = nil
  wait(5)
  local Inventory = require("src.core.game4.Inventory")
  for _, id in ipairs({ "ROCKY_HELMET", "FIRE_GEM", "AIR_BALLOON", "WEAKNESS_POLICY", "HEAVY_DUTY_BOOTS", "KEE_BERRY" }) do
    check(Inventory.add(p, item(id), 2), "the Bag takes " .. id)
  end
  game.menu = require("src.core.game4.Bag").new(game.cart, p, function() game.menu = nil end)
  game.menu.game, game.menu.audio, game.fieldPanel = game, game.audio, true
  wait(60); shot("03_bag")
  game.menu, game.fieldPanel = nil, nil
  wait(10)

  -- a trainer's battle: mine and theirs with items, `turns` = { my move, their move }, and the words that
  -- have to come up
  local function battle(name, mine, theirs, turns, expect)
    p.party = mine
    local said, over = {}, nil
    local ok, err = xpcall(function()
      game:startBattle(143, 50, function(result) over = result or true end)
      for i = 1, 300 do if game.battle then break end game:update(1 / 15) if i % 20 == 0 then wait(1) end end
      local shell = assert(game.battle, "no battle")
      -- the wild one's window, with a trainer's battle in it
      local b = Battle.trainer(game.cart, p, 5, function(result) over = result or true end)
      for _, key in ipairs({ "game", "audio", "animated", "hud", "scene", "terrain" }) do if b[key] == nil then b[key] = shell[key] end end
      b.random = function(n) return math.ceil(n / 2) end -- nothing misses
      b.trainer.party = {}
      for i, row in ipairs(theirs) do
        local foe = Rules.mon(game.cart, row[1], 50, nil, row[2], 20)
        foe.gender = 0
        if row[3] then foe.item = item(row[3]) Holding.hold(game.cart, foe, foe.item) end
        b.trainer.party[i] = foe
      end
      b:put(2, 1, b.trainer.party[1], 1)
      game.battle = b
      local display = b._display
      b._display = function(self, words, ...) said[#said + 1] = tostring(words):gsub("%s+", " ") return display(self, words, ...) end
      local turn, shots, last = 0, 0, nil
      for i = 1, 6000 do
        game:update(1 / 20)
        if over then break end
        if b.phase == "choose" then
          if b.panel then
            for n = 1, #p.party do if b:switch(n, true) then break end end
          else
            turn = turn + 1
            if turn > #turns then break end
            b.ally.speed, b.foe.speed = 500, 1
            local move = b.ally.moves[turns[turn][1]] or b.ally.moves[1]
            b._decide = function(_, foe) return { user = foe, move = foe.moves[turns[turn][2]] or foe.moves[1] } end
            b:_act(move, b.foe)
          end
        elseif not b.anim and i % 4 == 0 then b:keypressed("z") end
        local words = b.message or ""
        if words ~= last and shots < 12 then
          last = words
          for _, want in ipairs(expect) do
            if words:gsub("%s+", " "):find(want, 1, true) then
              shots = shots + 1
              for _ = 1, 14 do game:update(1 / 30) end
              wait(1) shot(name .. "_" .. shots)
            end
          end
        end
        if i % 10 == 0 then wait(1) end
      end
      check(turn > #turns or over, name .. " goes on to its end (" .. tostring(b.phase) .. ")")
    end, debug.traceback)
    check(ok, name .. (ok and "" or ": " .. tostring(err):sub(1, 600)))
    local all = table.concat(said, " | ")
    for _, want in ipairs(expect) do check(all:find(want, 1, true) ~= nil, name .. ": \"" .. want .. "\"") end
    if not all:find(expect[1], 1, true) then log(all) end
    game.battle, game.dialog, game.menu = nil, nil, nil
    wait(5)
  end
  battle("10_balloon", { mon(143, 50, { 33, 89 }, "NORMAL_GEM") }, { { 143, { 150 }, "AIR_BALLOON" } }, { { 2, 1 }, { 1, 1 } },
    { "floats in the air", "doesn’t affect", "Normal Gem strengthened", "popped" })
  battle("11_helmet", { mon(143, 50, { 33 }) }, { { 143, { 150 }, "ROCKY_HELMET" } }, { { 1, 1 } }, { "Rocky Helmet" })
  battle("12_policy", { mon(143, 50, { 280 }) }, { { 143, { 150 }, "WEAKNESS_POLICY" } }, { { 1, 1 } }, { "Weak. Policy" })
  battle("13_button", { mon(143, 50, { 33 }) }, { { 143, { 150 }, "EJECT_BUTTON" }, { 131, { 150 } } }, { { 1, 1 } },
    { "Eject Button", "went back to", "sent out LAPRAS" })
  battle("14_card", { mon(143, 50, { 33 }), mon(131, 50, { 150 }) }, { { 143, { 150 }, "RED_CARD" } }, { { 1, 1 } },
    { "Red Card", "was dragged out" })
  battle("15_seed", { mon(143, 50, { ids:id("move", "ELECTRIC_TERRAIN") }, "ELECTRIC_SEED") }, { { 143, { 150 } } }, { { 1, 1 } },
    { "Electric Seed" })
  battle("16_booster", { mon(game.mods.exports.national_dex_gen3.slotOf("GREAT_TUSK"), 50, { 33 }, "BOOSTER_ENERGY") }, { { 143, { 150 } } }, { { 1, 1 } },
    { "activate Protosynthesis", "was heightened" })
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
