-- HeartGold / SoulSilver battles with src/gen4/gimmicks.lua: the button in the moves menu, and the change
-- before the first move of the turn. The Pokémon becomes the form by src/gen4/forms.lua's `become`.
local PowerUps = {}

-- the button in the moves menu: on the bar that says CANCEL, left of the word, and CYCLE right of it
PowerUps.BUTTON = { x = 14, y = 168, h = 24, cycle = 242 }

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- What gimmicks.lua asks of a battle. opts: game, gimmick (number -> a gimmick item's row).
function PowerUps.host(opts)
  local game = opts.game
  local Inventory = require("src.core.game4.Inventory")
  local function record(b, mon)
    local side, slot = b:position(mon)
    return side == 1 and b:controls(1, slot) == "player" and b:recordAt(1, slot) or nil, side, slot
  end
  return {
    player = function() return game.player end,
    count = Inventory.count, add = function(p, n) return Inventory.add(p, n, 1) end,
    badges = function(p) return p.badges or 0 end,
    speciesOf = function(mon) return (mon.form or 0) == 0 and mon.species or nil end,
    heldOf = function(mon) return mon.holds and mon.holds.id end,
    knows = function(mon, n)
      for _, move in ipairs(mon.moves) do if move.id == n then return true end end
      return false
    end,
    gender = function(mon) return mon.gender == 1 and "F" or mon.gender == 0 and "M" or nil end,
    key = function(b, mon) return record(b, mon) or mon end,
    mine = function(b, mon) return record(b, mon) ~= nil end,
    side = function(b, mon) return (b:position(mon)) end,
    turn = function(b) return b.turns end,
    changed = function(_, mon) return mon.volatile.original ~= nil end,
    -- not in a link battle, a lesson, the Safari Zone or a contest, nor where the battle is written down to
    -- be shown again (the Battle Frontier: Recording.lua gives such a battle an _act of its own)
    allowed = function(b)
      return not (b.duel or b.tutorialMode or b.contest or b.safari or rawget(b, "_act"))
    end,
    trainer = function(b)
      local t = b.trainer
      return t and { trainerId = t.id, trainerClass = t.class, className = t.title, name = t.name,
        double = b.double and true or false } or nil
    end,
    place = function(b, mon)
  for i, other in ipairs(b.trainer and b.trainer.party or {}) do if other == mon then return i end end
    end,
  }
end

-- opts: G (gimmicks.lua's), hub (forms.lua's), look (power_look.lua's), game, log. Returns a function that ends it.
function PowerUps.install(opts)
  local Battle, View = require("src.core.game4.battle.Battle"), require("src.core.game4.battle.View")
  local DSHooks, Holding = require("src.mods.DSHooks"), require("src.core.game4.battle.Holding")
  local hub = Battle.__ndxPower
  if not hub then
    hub = {}
    -- who picks a move now
    function hub.chooser(b)
      if not hub.on or b.phase ~= "choose" or b.menu ~= "moves" or b.panel or b.transition or b.emptyPP or b.blockedNotice
        or not hub.on.G.opts.allowed(b) then return nil end
      return b.ally
    end
    local function press(b, what)
      local mon = hub.chooser(b)
      if mon and hub.on.G[what](b, mon) and b.audio then b.audio:effect(1500) end
      return mon ~= nil
    end
    wrap(Battle, "update", function(original)
      return function(self, dt)
        if hub.on then
          if hub.on.look.busy() then return end
          local input = self.game and self.game.input
          if input and hub.chooser(self) then
            if input:wasPressed("r") then press(self, "toggle")
            elseif input:wasPressed("l") and not hub.on.lIsA() then press(self, "cycle") end
          end
        end
        return original(self, dt)
      end
    end)
    for _, name in ipairs({ "keypressed", "mousepressed" }) do
      wrap(Battle, name, function(original)
        return function(self, ...)
          if hub.on then
            if hub.on.look.busy() then return hub.on.look.skip() end
            local x, y, button = ...
            if name == "mousepressed" and button == 1 and hub.chooser(self) and hub.on.G.shown(self, self.ally) then
              local what = hub.on.look.hit(x / 2, y / 2)
              if what then return press(self, what) end
            end
          end
          return original(self, ...)
        end
      end)
    end
    wrap(Battle, "_act", function(original)
      return function(self, move, target)
        if hub.on and move then hub.on.G.commit(self, self.ally) end
        return original(self, move, target)
      end
    end)
    wrap(Battle, "_choose", function(original)
      return function(self, slot)
        if hub.on and not (self.double and slot and slot ~= 1) then hub.on.G.reset(self) end
        return original(self, slot)
      end
    end)
    wrap(View, "draw", function(original)
      return function(b)
        original(b)
        local mon = hub.chooser(b)
        local kind, on, more = nil, nil, nil
        if mon then kind, on, more = hub.on.G.shown(b, mon) end
        if not kind then return end
        local game = b.game
        if game and game.dualScreen then game:screen(2) end
        local ok, err = pcall(hub.on.look.button, kind, on, more, PowerUps.BUTTON)
        if game and game.dualScreen then game:screen(1) end
        if not ok and not hub.told then
          hub.told = true
          hub.on.log:warn("the button of Mega Evolution: %s", tostring(err))
        end
      end
    end)
    -- a stone or an orb stays with whom it can change
    wrap(Holding, "fixed", function(original)
      return function(mon, id) return original(mon, id) or hub.on ~= nil and hub.on.fixed(mon, id) end
    end)
    Battle.__ndxPower = hub
  end

  local G, forms, look, game = opts.G, opts.hub, opts.look, opts.game
  local on = { G = G, look = look, log = opts.log }
  function on.lIsA() return game.player and game.player.settings and game.player.settings[5] == 1 end
  function on.fixed(mon, id)
    local item = G.byNumber[id]
    return item ~= nil and G.keeps(mon, item)
  end
  -- those who move are in a new order: the Speed of the form counts at once
  local function reorder(b)
    if b.double then return b:_reorder() end
    local one, two = b.actions[1], b.actions[2]
    if not (one and two and one.move and two.move and not one.kind and not two.kind) then return end
    local mine, theirs = one, two
    if one.user ~= b.ally then mine, theirs = two, one end
    local first = DSHooks.first(b, mine.user, mine.move, theirs.user, theirs.move, function()
      return mine.move.priority > theirs.move.priority
        or mine.move.priority == theirs.move.priority and b:_faster(mine.user, theirs.user)
    end)
    b.actions[1], b.actions[2] = first and mine or theirs, first and theirs or mine
  end
  local function trainerOf(b, mon)
    if b:isAlly(mon) then return game.player.name end
    local t = b.trainer
    return t and ((t.title and t.title .. " " or "") .. (t.name or "")) or ""
  end
  -- the events of one change
  local function change(b, waiting, mon, row, last)
    local before, after = G.lines(row, forms.who(b, mon), trainerOf(b, mon))
    -- it may have left meanwhile, by an ask before this one
    local function here() return mon.hp > 0 and b:position(mon) ~= nil end
    if before then
      waiting[#waiting + 1] = function()
        return here() and { mon = mon, message = { text = before } } or nil
      end
    end
    waiting[#waiting + 1] = function()
      if not here() then return nil end
      G.spent(b, mon, row)
      local was = mon.species
      local function turn()
        local old = forms.become(b, mon, row.number)
        if last then reorder(b) end
        return old
      end
      if b.animated and look.play(row, mon, was, not b:isAlly(mon), not b:isAlly(mon) and b.trainer or nil, turn) then
        return { mon = mon, message = { text = after } }
      end
      local old = turn()
      if b.animated and b.audio then b.audio:cry(mon.species) end
      return { mon = mon, value = old, message = { id = 721, text = after } }
    end
  end
  -- Groudon and Kyogre as they come out, and before the first move of a turn whoever was told to
  local function ask(b, waiting)
    if not G.opts.allowed(b) then return end
    -- the fastest first, by the engine's number, without its throw of a die for two that are as fast
    local mons, speed = b:mons(), {}
    for i, mon in ipairs(mons) do speed[mon] = b:_order(mon) - i / 100 end
    table.sort(mons, function(one, two) return speed[one] > speed[two] end)
    for _, mon in ipairs(mons) do
      local row = mon.hp > 0 and G.primal(b, mon)
      if row then change(b, waiting, mon, row, false) end
    end
    local action = b.actions and b.actions[1]
    if not (action and action.move and not action.kind) or #waiting > 0 then return end
    local moves = {}
    for _, other in ipairs(b.actions) do if other.move and not other.kind then moves[other.user] = true end end
    for _, row in ipairs(G.due(b, mons, function(mon) return mon.hp > 0 and moves[mon] end)) do
      change(b, waiting, row.mon, row.change, true)
    end
  end
  table.insert(forms.asks, ask)
  hub.on = on
  return function() if hub.on == on then hub.on = nil end end
end

-- The controller, its look and the wraps. opts: Gimmicks (gimmicks.lua), data (data/gimmicks.lua), hub
-- (forms.lua's), game, mod, read, option(key), look(), and gimmicks.lua's idOf, baseOf, numberOf, name.
-- Returns the controller and a function that ends it.
function PowerUps.start(opts)
  local mod, game = opts.mod, opts.game
  local host = PowerUps.host({ game = game })
  host.Core, host.data, host.option, host.log = opts.read("src/gimmicks/core.lua"), opts.data, opts.option, mod.log
  host.idOf, host.baseOf, host.numberOf, host.name = opts.idOf, opts.baseOf, opts.numberOf, opts.name
  local G = opts.Gimmicks.new(host)
  local Portrait, Trainer = require("src.core.game4.battle.Portrait"), require("src.core.game4.battle.Trainer")
  local look, close = opts.read("src/gen4/power_look.lua").new({ mod = mod, read = opts.read, game = game,
    look = opts.look, keys = host.Core.KEY, data = opts.data,
    picture = function(species, mon)
      return Portrait.get(game.cart, species, false, 1, mon.female, require("src.core.game4.battle.Shiny").of(game.player, mon), "battle", mon)
    end,
    trainer = function(trainer)
      local g = love.graphics
      local canvas = g.newCanvas(80, 80, { dpiscale = 1 })
      g.push("all")
      g.setCanvas(canvas)
      g.clear(0, 0, 0, 0)
      g.origin()
      g.setColor(1, 1, 1)
      Trainer.draw(game.cart, trainer, 0, 0, 1)
      g.pop()
      canvas:setFilter("nearest", "nearest")
      return canvas
    end,
    ground = function()
      local field = game.battle and game.battle.ui and game.battle.ui.field
      if field then love.graphics.draw(field.scene) end
      return field ~= nil
    end })
  local done = PowerUps.install({ G = G, hub = opts.hub, look = look, game = game, log = mod.log })
  function G.mark(b, mon, x, y)
    local kind, what = G.markOf(b, mon)
    if kind then look.mark(kind, what, x, y, 12) end
  end
  opts.Gimmicks.watch(G, { mod = mod, game = game, free = function() return game:roaming() end })
  return G, function() done(); close() end
end

return PowerUps
