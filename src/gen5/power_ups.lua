-- Black / White battles with src/gen4/gimmicks.lua: the button in the moves menu, and the change before the
-- first move of the turn. The Pokémon becomes the form by src/gen5/forms.lua's `become`. The battle is one
-- coroutine that a line suspends: while a cut-in plays it waits in the engine's own "wait" mode.
local PowerUps = {}

-- The button in the moves menu, in the DS's own pixels: on the lower screen beside CANCEL, over the battle
-- where one screen shows both, and above either where SHIFT or the turning keys have that place.
PowerUps.BUTTON = { dual = { x = 6, y = 156, h = 28, cycle = 172 }, dualTop = { x = 6, y = 3, h = 26, cycle = 250 },
  single = { x = 4, y = 100, h = 26, cycle = 142 }, singleTop = { x = 4, y = 68, h = 26, cycle = 142 } }

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- What gimmicks.lua asks of a battle. opts: game, require.
function PowerUps.host(opts)
  local game = opts.game
  local Inventory, Records = opts.require("src.core.game5.Inventory"), opts.require("src.core.game5.menu.Records")
  local function inParty(b, mon)
    for _, other in ipairs(b.p and b.p.party or {}) do if other == mon then return true end end
    return false
  end
  return {
    player = function() return game.player end,
    count = Inventory.count, add = function(p, n) return (Inventory.add(p, n, 1)) end,
    badges = function(p) return Records.count(p.badges or {}) end,
    speciesOf = function(mon) return (mon.form or 0) == 0 and mon.id or nil end,
    heldOf = function(mon) return mon.item end,
    knows = function(mon, n)
      for _, move in ipairs(mon.moves) do if move.id == n then return true end end
      return false
    end,
    gender = function(mon) return mon.gender == 1 and "F" or mon.gender == 0 and "M" or nil end,
    key = function(_, mon) return mon end,
    mine = inParty,
    side = function(b, mon) return (mon == b.hero or b.used[mon]) and 1 or 2 end,
    turn = function(b) return b.turn end,
    changed = function(b, mon) return b.stages[mon] ~= nil and b.stages[mon].transformed ~= nil end,
    -- not in a link battle, the lesson, nor where the battle is written down to be shown again
    allowed = function(b) return b.ndxField ~= nil and not (b.duel or b.tape or b.kind == "tutorial") end,
    trainer = function(b)
      local t = b.opponent
      if not t then return nil end
      local name, class = b:owner(t)
      return { trainerId = t.id, trainerClass = t.class, className = class, name = name,
        double = (b.format or 0) ~= 0 }
    end,
    place = function(b, mon)
      for i, other in ipairs(b.opponent and b.opponent.party or {}) do if other == mon then return i end end
    end,
  }
end

-- opts: G (gimmicks.lua's), become (forms.lua's), look (power_look.lua's), rules (battle_rules.lua's session,
-- which asks `arrives`), game, require, log. Returns a function that ends it.
function PowerUps.install(opts)
  local require = opts.require
  local Battle, Controls = require("src.core.game5.Battle"), require("src.core.game5.battle.Controls")
  local Events, Rules = require("src.core.game5.BattleEvents"), require("src.core.game5.battle.Rules")
  local DSHooks, Input = require("src.mods.DSHooks"), require("src.core.Input")
  local hub = Battle.__ndxPower
  if not hub then
    hub = {}
    -- who picks a move now
    function hub.chooser(b)
      if not hub.on or b.mode ~= "moves" or not b.script or not b.stages or not hub.on.G.opts.allowed(b) then return nil end
      return b.hero
    end
    function hub.spot(b, dual)
      local taken = b.canShift or b.canTurn
      return PowerUps.BUTTON[(dual and "dual" or "single") .. (taken and "Top" or "")]
    end
    local function press(b, what)
      local mon = hub.chooser(b)
      if mon and hub.on.G[what](b, mon) and b.audio then b.audio:effect(0x54d) end
      return mon ~= nil
    end
    wrap(Battle, "update", function(original)
      return function(self, dt)
        if hub.on then
          if hub.on.look.busy() then return end
          if self.ndxCutIn then
            self.ndxCutIn = nil
            return self:advance()
          end
          if hub.chooser(self) then
            if Input:wasPressed("r") then press(self, "toggle")
            elseif Input:wasPressed("l") then press(self, "cycle") end
          end
        end
        return original(self, dt)
      end
    end)
    wrap(Battle, "press", function(original)
      return function(self, key)
        if hub.on and hub.on.look.busy() then return hub.on.look.skip() end
        return original(self, key)
      end
    end)
    wrap(Battle, "tap", function(original)
      return function(self, x, y, dual)
        if hub.on then
          if hub.on.look.busy() then return hub.on.look.skip() end
          if hub.chooser(self) and hub.on.G.shown(self, self.hero) then
            local what = hub.on.look.hit(x, y)
            if what then return press(self, what) end
          end
        end
        return original(self, x, y, dual)
      end
    end)
    -- Where several fight, each says its move before the next is asked; going back takes it back. (Alone, what
    -- is picked counts as the turn starts.)
    wrap(Battle, "choose", function(original)
      return function(self, mode, ...)
        local mon = self.hero
        if hub.on and mode == "commands" and self.ndxPower and mon then hub.on.G.recall(self, mon) end
        local answer = original(self, mode, ...)
        if hub.on and mode == "moves" and type(answer) == "number" and answer <= #mon.moves then hub.on.G.commit(self, mon) end
        return answer
      end
    end)
    wrap(Controls, "moves", function(original)
      return function(self, b, dual)
        original(self, b, dual)
        local mon = hub.chooser(b)
        local kind, on, more = nil, nil, nil
        if mon then kind, on, more = hub.on.G.shown(b, mon) end
        if not kind then return end
        local ok, err = pcall(hub.on.look.button, kind, on, more, hub.spot(b, dual))
        if not ok and not hub.told then
          hub.told = true
          hub.on.log:warn("the button of Mega Evolution: %s", tostring(err))
        end
      end
    end)
    wrap(Events, "turnStarted", function(original)
      return function(b, queue, ...)
        local result = original(b, queue, ...)
        if hub.on and b.stages then hub.on.turn(b, queue) end
        return result
      end
    end)
    wrap(Battle, "begin", function(original)
      return function(self, ...)
        if hub.on then hub.on.G.over(self) end
        self.ndxCutIn = nil
        return original(self, ...)
      end
    end)
    Battle.__ndxPower = hub
  end

  local G, look, game = opts.G, opts.look, opts.game
  local on = { G = G, look = look, log = opts.log }
  local function who(b, mon) return opts.rules.K.called(b, mon) end
  local function trainerOf(b, mon)
    if G.opts.side(b, mon) == 1 then return b.p.name end
    if not b.opponent then return "" end
    local name, class = b:owner(b.opponent)
    return class .. " " .. name
  end
  local function change(b, mon, row)
    local before, after = G.lines(row, who(b, mon), trainerOf(b, mon))
    if before then b:say(before) end
    local foe = G.opts.side(b, mon) == 2
    local function turn()
      G.spent(b, mon, row)
      opts.become(b, mon, row.number)
    end
    if look.play(row, mon, mon.id, foe, foe and b.opponent or nil, turn) then
      b.mode, b.message, b.effect, b.duration, b.elapsed, b.ndxCutIn = "wait", "", nil, 0, 0, true
      coroutine.yield()
      b:say(after)
    else
      turn()
      if b.audio then b.audio:cry(mon.id) end
      b:say(after, { kind = "status", target = mon, up = true, changed = true })
    end
  end
  -- Groudon and Kyogre as they come out
  opts.rules.arrives = function(b, mon)
    local row = G.primal(b, mon)
    if row and not G.markOf(b, mon) then change(b, mon, row) end
  end
  local function moves(action)
    return action.source and not (action.used or action.item or action.switch or action.run or action.ball
      or action.shift or action.spent)
  end
  -- before the first move of a turn, whoever was told to
  function on.turn(b, queue)
    if not G.opts.allowed(b) then return end
    local mons, speed, acts = {}, {}, {}
    for i, action in ipairs(queue) do
      local mon = action.source
      if moves(action) and mon and mon.hp > 0 and b.stages[mon] and not acts[mon] then
        mons[#mons + 1], acts[mon] = mon, action
        speed[mon] = (b.trickRoom and -1 or 1) * Rules.stat(b, mon, 4) - i / 100
        if G.opts.mine(b, mon) then G.commit(b, mon) end
      end
    end
    table.sort(mons, function(one, two) return speed[one] > speed[two] end)
    local due = G.due(b, mons, function(mon) return acts[mon] ~= nil end)
    for _, row in ipairs(due) do change(b, row.mon, row.change) end
    G.reset(b)
    -- alone, the engine asks who is faster after this; where several fight, their order stands already
    if #due > 0 and queue[1] and queue[1].priority then
      for _, row in ipairs(due) do
        local action, now = acts[row.mon], Rules.stat(b, row.mon, 4)
        if action.move then action.priority = Rules.priority(b, row.mon, action.move) end
        action.speed = b.trickRoom and -now or now
      end
      DSHooks.sort(b, queue, function(a, c)
        if a.priority ~= c.priority then return a.priority > c.priority end
        if a.speed ~= c.speed then return a.speed > c.speed end
        return a.tie > c.tie
      end, function(action) return b.used[action.source] == true end)
    end
  end
  hub.on = on
  return function()
    if hub.on == on then hub.on = nil end
    opts.rules.arrives = nil
  end
end

-- The controller, its look and the wraps. opts: Gimmicks (src/gen4/gimmicks.lua), data (data/gimmicks.lua),
-- become, rules, game, mod, read, require, option(key), look(), and gimmicks.lua's idOf, baseOf, numberOf, name.
-- Returns the controller and a function that ends it.
function PowerUps.start(opts)
  local mod, game, require = opts.mod, opts.game, opts.require
  local host = PowerUps.host({ game = game, require = require })
  host.Core, host.data, host.option, host.log = opts.read("src/gimmicks/core.lua"), opts.data, opts.option, mod.log
  host.idOf, host.baseOf, host.numberOf, host.name = opts.idOf, opts.baseOf, opts.numberOf, opts.name
  local G = opts.Gimmicks.new(host)
  local DSArt, Art = require("src.mods.DSArt"), require("src.core.game5.battle.Art")
  local art
  -- a picture of ours, `size` pixels wide and high
  local function canvas(size, draw)
    local g = love.graphics
    local out = g.newCanvas(size, size, { dpiscale = 1 })
    g.push("all")
    g.reset()
    g.setCanvas(out)
    g.clear(0, 0, 0, 0)
    local ok, err = pcall(draw)
    g.pop()
    if not ok then error(err, 0) end
    out:setFilter("nearest", "nearest")
    return out
  end
  local function pictures()
    art = game.battle.view and game.battle.view.art or art or Art.new(game.cart)
    return art
  end
  local look, close = opts.read("src/gen4/power_look.lua").new({ mod = mod, read = opts.read, game = game, require = require,
    scale = 0.5, look = opts.look, keys = host.Core.KEY, data = opts.data,
    picture = function(species, mon)
      local path, owner = DSArt.sprite(species, false, "battle", nil, mon.shiny)
      local own = path and DSArt.image(path, owner)
      if own then return own.image end
      return canvas(96, function()
        pictures():still({ id = species, gender = mon.gender, shiny = mon.shiny, level = mon.level }, 48, 48, 1, false)
      end)
    end,
    trainer = function(trainer)
      local id = "class" .. tostring(trainer.class)
      if not Art.hasTrainer(game.cart, id) then return nil end
      return canvas(96, function() pictures():sprite(id, 48, 96, 1, 1, false, true) end)
    end,
    ground = function()
      local b = game.battle
      if not (b.view and b.view.art and b.place) then return false end
      b.view.art:background(b, b.age, require("src.core.game5.battle.Motion").camera(b, false))
      return true
    end })
  local done = PowerUps.install({ G = G, become = opts.become, rules = opts.rules, look = look, game = game,
    require = require, log = mod.log })
  function G.mark(b, mon, x, y)
    local kind, what = G.markOf(b, mon)
    if kind then look.mark(kind, what, x, y, 12) end
  end
  mod.events:on("battle.ended", function() G.over(game.battle) end)
  opts.Gimmicks.watch(G, { mod = mod, game = game, free = function()
    return game.mode == "field" and not game.script and not game.motion
  end })
  return G, function() done(); close() end
end

return PowerUps
