-- Driver: the items that change a form in a real HeartGold / SoulSilver window: the counters, the Bag, a
-- toggle, a fusion and its end in the party menu, a Memory given and taken in the Bag's own way, the Summary.
-- Shots in SHOT_DIR.
return function(game)
  local dir = os.getenv("SHOT_DIR") or "."
  local fails = 0
  local function log(...) print("[gen4f]", ...); io.stdout:flush() end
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
  local Inventory, Bag = require("src.core.game4.Inventory"), require("src.core.game4.Bag")
  local function item(id) return (assert(ids:id("item", id), id)) end
  p.dex, p.bag, p.nationalDex, p.badges, p.money = true, true, true, 8, 500000
  p.party = { mon("RESHIRAM", 50), mon("SNORLAX", 50), mon("KYUREM", 50), mon("LANDORUS", 50), mon("SILVALLY", 50),
    mon("FURFROU", 50) }
  for i, r in ipairs(p.party) do r.pid = 100 + i end
  for _, id in ipairs({ "REVEAL_GLASS", "DNA_SPLICERS", "GROOMING_CLIPPERS", "PRISON_BOTTLE", "PURPLE_NECTAR",
    "FIRE_MEMORY", "RUSTED_SWORD", "BURN_DRIVE", "CAP_CASE", "COSTUME_TRUNK", "ZYGARDE_CUBE", "REINS_OF_UNITY" }) do
    check(Inventory.add(p, item(id), 2), "the Bag takes " .. id)
  end
  for clerk, name in pairs({ [5] = "00_counter_evo", [6] = "00_counter_held" }) do
    game.menu = require("src.core.game4.Mart").new(game.cart, p, function() game.menu = nil end, clerk)
    game.menu.audio, game.menu.game, game.fieldPanel = game.audio, game, true
    wait(60)
    game.menu.first, game.menu.cursor = clerk == 5 and 30 or 60, 1; wait(20); shot(name)
    game.menu = nil
    wait(5)
  end
  game.menu = Bag.new(game.cart, p, function() game.menu = nil end)
  game.menu.game, game.menu.audio, game.fieldPanel = game, game.audio, true
  wait(80); shot("01_bag"); key("down", 20); key("down", 20); shot("01_bag_2")
  game.menu = nil
  wait(10)

  local function use(id, slot, name, done)
    Bag.useOne(game, item(id), slot)
    wait(60); shot(name .. "_0")
    for i = 1, 12 do
      key("z", 25)
      if i < 4 then shot(name .. "_" .. i) end
      if done() and not game.menu then break end
    end
    check(done(), name)
    game.menu = nil
    wait(20)
  end
  local kyurem, silvally = p.party[3], p.party[5]
  use("REVEAL_GLASS", 4, "02_glass", function() return p.party[4].species == species("LANDORUS_THERIAN") end)
  use("DNA_SPLICERS", 3, "03_fuse", function() return kyurem.species == species("KYUREM_WHITE") end)
  check(#p.party == 5 and p.party[2] == kyurem, "Reshiram is with it")
  use("GROOMING_CLIPPERS", 5, "04_trim", function() return p.party[5].species == species("FURFROU_HEART") end)

  -- the Summary of the fused one
  local Menu = require("src.core.game4.FieldMenu")
  game.menu = Menu.new(game); game.menu:choose(game, 2); wait(90)
  shot("05_party")
  key("right", 20); key("z", 60); key("z", 90); key("tab", 30); shot("06_summary"); key("right", 60); shot("06_summary_2")
  game.menu = nil
  wait(20)
  use("DNA_SPLICERS", 2, "07_split", function() return kyurem.species == species("KYUREM") end)
  check(#p.party == 6 and p.party[6].species == species("RESHIRAM"), "Reshiram is back")
  -- GIVE from the party menu's own Bag
  silvally.item = item("FIRE_MEMORY")
  require("src.core.game4.Forms").held(game.cart, silvally)
  check(silvally.species == species("SILVALLY_FIRE"), "Silvally with the Fire Memory")

  -- Zygarde at half HP, against a wild one of its kind
  local Rules = require("src.core.game4.battle.Rules")
  local z = p.party[1]
  z.species, z.form, z.moves, z.pp, z.item = species("ZYGARDE"), nil, { 150 }, { ["150"] = 40 }, nil
  local built = require("src.core.game4.battle.Roster").mon(game.cart, z)
  z.maxHp, z.hp, p.party = built.maxHp, math.floor(built.maxHp / 2) - 5, { z, p.party[2] }
  local over
  game:startBattle(species("ZYGARDE"), 50, function(result) over = result or true end)
  for i = 1, 300 do if game.battle then break end game:update(1 / 15) if i % 20 == 0 then wait(1) end end
  local b = game.battle
  if b then
    b.random = function(n) return math.ceil(n / 2) end
    b.foe.hp = math.floor(b.foe.maxHp / 3)
    local turn, count, last = 0, 0, nil
    for i = 1, 5000 do
      game:update(1 / 20)
      if over then break end
      if b.phase == "choose" then
        turn = turn + 1
        if turn == 1 then
          shot("08_before")
          b._decide = function(_, foe) return { user = foe, move = Rules.move(game.cart, 150, {}) } end
          b:_act(b.ally.moves[1], b.foe)
        else break end
      elseif not b.anim and i % 6 == 0 then b:keypressed("z") end
      if turn == 1 and (b.message ~= last or b.anim and i % 6 == 0) and count < 24 then
        last, count = b.message, count + 1
        shot(("08_turn_%02d"):format(count))
      end
      if i % 10 == 0 then wait(1) end
    end
    shot("08_after")
    local whole = species("ZYGARDE_COMPLETE")
    check(b.ally.species == whole and b.foe.species == whole, "both complete themselves")
    require("src.mods.Runtime").emit("battle.ended", { battle = b, result = "win" })
    check(z.species == species("ZYGARDE") and z.hp <= z.maxHp, "itself again after the battle")
    game.battle = nil
  else check(false, "a battle") end
  log(fails .. " failures")
  love.event.quit(0)
  wait(5)
end
