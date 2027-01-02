-- Black / White battles with src/gen4/gimmicks.lua: the button in the moves menu, the change before the first move
-- of the turn, and the Z-Moves. The Pokémon becomes the form by src/gen5/forms.lua's `become`. The battle is one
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

local CLASS = { [0] = "status", "physical", "special" }
local ADAPTABILITY, TERA_BLAST = 91, 851
-- the effects of attacks that hit more than once, or whose power the battle works out
local MANY = {}
for _, effect in ipairs({ 29, 44, 77, 104, 154, 99, 117, 119, 121, 123, 151, 169, 171, 185, 190, 196, 203, 217, 219, 221, 230,
  231, 235, 237, 245, 283, 291, 293, 305, 310, 317 }) do MANY[effect] = true end

-- What gimmicks.lua asks of a battle. opts: game, types (number -> name), require.
function PowerUps.host(opts)
  local game = opts.game
  local Rules = opts.require("src.core.game5.battle.Rules")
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
    -- (one fights at a time in a rotation battle: one place)
    lane = function(b, mon) return (b.format == 1 or b.format == 2) and b.lanes and b.lanes[mon] or 1 end,
    turn = function(b) return b.turn end,
    changed = function(b, mon) return b.stages[mon] ~= nil and b.stages[mon].transformed ~= nil end,
    moves = function(_, mon) return mon.moves end,
    move = function(b, move)
      local row = b:move(move.id)
      return { type = opts.types[row.kind], category = CLASS[row.category], power = row.power }
    end,
    worth = function(b, mon, z, target)
      return not (target and b.stages[target]) or Rules.multiplier(b, b:move(z.num), target, mon) ~= 0
    end,
    -- not in a link battle, the lesson, nor where the battle is written down to be shown again
    allowed = function(b) return b.ndxField ~= nil and not (b.duel or b.tape or b.kind == "tutorial") end,
    trainer = function(b)
      local t = b.opponent
      if not t then return nil end
      local name, class = b:owner(t)
      return { trainerId = t.id, trainerClass = t.class, className = class, name = name,
        double = (b.format or 0) ~= 0 }
    end,
    ownTypes = function(mon)
      local species = game.battle.data:personal(mon.id, mon.form)
      return { opts.types[species.kind], opts.types[species.secondary or species.kind] }
    end,
    seed = function(mon) return mon.personality or mon.pid or 0 end,
    place = function(b, mon)
      for i, other in ipairs(b.opponent and b.opponent.party or {}) do if other == mon then return i end end
    end,
  }
end

-- opts: G (gimmicks.lua's), named(number) -> a move's name, become (forms.lua's), look (power_look.lua's), rules (battle_rules.lua's session,
-- which asks `arrives`), game, require, log. Returns a function that ends it.
function PowerUps.install(opts)
  local require = opts.require
  local Battle, Controls = require("src.core.game5.Battle"), require("src.core.game5.battle.Controls")
  local Events, Rules = require("src.core.game5.BattleEvents"), require("src.core.game5.battle.Rules")
  local DSHooks, Input = require("src.mods.DSHooks"), require("src.core.Input")
  local Art = require("src.core.game5.battle.Art")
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
    function hub.change(b, what)
      local mon = hub.chooser(b)
      if not (mon and hub.on.G[what](b, mon)) then return false end
      if b.audio then b.audio:effect(0x54d) end
      return true
    end
    local function press(b, what)
      hub.change(b, what)
      return hub.chooser(b) ~= nil
    end
    -- another mod draws the button and takes its taps (exports.powerButton.host)
    function hub.hosted()
      local host = hub.on.host
      if not host then return false end
      local ok, does = pcall(host)
      return ok and does == true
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
          if hub.chooser(self) and not hub.hosted() and hub.on.G.shown(self, self.hero) then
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
        local mon = hub.chooser(b)
        local names = mon and hub.on.G.zShown(b, mon)
        local tera = mon and not names and hub.on.G.tera(b, mon)
        if names or tera and tera.number then
          -- while the Z-Moves are picked the menu shows them; and the type its Tera Blast has by now
          local own = rawget(b, "move")
          b.move = function(self, id)
            local row, z = (own or Battle.move)(self, id), names and names[id]
            if not names and id == TERA_BLAST then return setmetatable({ kind = tera.number }, { __index = row }) end
            return z and setmetatable({ name = hub.on.label(row, z) }, { __index = row }) or row
          end
          local drawn, why = pcall(original, self, b, dual)
          b.move = own
          if not drawn then error(why, 0) end
        else original(self, b, dual) end
        local kind, on, more, tera = nil, nil, nil, nil
        if mon then kind, on, more, tera = hub.on.G.shown(b, mon) end
        if not kind or hub.hosted() then return end
        local ok, err = pcall(hub.on.look.button, kind, on, more, hub.spot(b, dual), tera)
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
    -- a Z-Move goes by its own priority
    wrap(Rules, "priority", function(original)
      return function(b, mon, move)
        local own = hub.on and hub.on.moves[mon]
        if own and own.move and own.base == move.id then move = own.move end
        return original(b, mon, move)
      end
    end)
    -- the engine's own start of a move, then the Z-Power, and the move goes on from there
    wrap(Rules, "prepare", function(original)
      return function(b, source, target, slot, extra, called)
        local own = hub.on and not extra and not called and slot and hub.on.moves[source]
        if not own then return original(b, source, target, slot, extra, called) end
        hub.on.moves[source] = nil
        local s = b.stages[source]
        if own.slot ~= slot or hub.on.G.armed(b, source) ~= own.z or s.charge or s.recharge or not Rules.canUse(b, source, slot) then
          hub.on.G.disarm(b, source)
          return original(b, source, target, slot, extra, called)
        end
        if not Rules.canAct(b, source) then return nil end
        slot.pp = math.max(0, slot.pp - 1)
        hub.on.unleash(b, source, own.z)
        if source.hp <= 0 then return nil end
        if not own.move then return original(b, source, target, slot, extra, b:move(slot.id)) end
        local move = original(b, source, target, slot, extra, own.move)
        -- what copies a move sees the one it came from, and Copycat fails as after a Copycat
        if s.last == own.move then s.last = b:move(slot.id) end
        if b.lastMove == own.move then b.lastMove = setmetatable({ effect = 242 }, { __index = own.move }) end
        return move
      end
    end)
    -- ------- Terastallization
    -- (its shadow is black)
    local function body() return (love.graphics.getColor()) > 0 end
    wrap(Art, "sprite", function(original)
      return function(self, mon, ...)
        local b = hub.on and type(mon) == "table" and hub.on.b
        local tera = b and b.view and b.view.art == self and b.stages and b.stages[mon] and hub.on.G.tera(b, mon)
        if not tera or b.stages[mon].substitute or hub.on.hides(b, mon) then return original(self, mon, ...) end
        return hub.on.look.over(tera.type, body, original, self, mon, ...)
      end
    end)
    -- it comes back with its Tera Type, before what lies on the ground
    wrap(Rules, "enter", function(original)
      return function(b, mon)
        local tera = hub.on and hub.on.G.tera(b, mon)
        if tera then b.stages[mon].ndxTypes = tera.kinds end
        return original(b, mon)
      end
    end)
    wrap(Rules, "afterHit", function(original)
      return function(b, source, target, move, damage)
        local tera = hub.on and source ~= target and damage > 0 and hub.on.G.tera(b, source)
        if tera then hub.on.G.teraSpent(b, tera, move.ndxStellar and "STELLAR" or hub.on.G.opts.types[move.kind] or "") end
        return original(b, source, target, move, damage)
      end
    end)
    -- the least power of its attacks of that type
    wrap(Rules, "power", function(original)
      return function(b, source, target, move, factor)
        local tera = hub.on and hub.on.G.tera(b, source)
        local power = move.power
        if not (tera and power > 1 and power < 60 and move.kind == tera.number and not MANY[move.effect]
            and not hub.on.varies(move)) then return original(b, source, target, move, factor) end
        local own = rawget(move, "power")
        move.power = hub.on.G.opts.Core.teraPower(power, tera.type, tera.type, { priority = move.priority })
        local result = original(b, source, target, move, factor)
        move.power = own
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
  -- moves: who has a Z-Move this turn -> { z, slot, base = its number, move = the Z-Move, none for a status move }
  local on = { G = G, look = look, log = opts.log, hides = opts.hides, moves = setmetatable({}, { __mode = "k" }) }
  function on.label(row, z) return G.zName(z, row.name, opts.named) end
  -- what the menu says of its move i, where a power-up changes it: a name, a type
  local menu = {}
  function on.menu(b, mon, i)
    local move, z = mon.moves[i], G.zShown(b, mon)
    if not move then return nil end
    if z then
      local row = z[move.id]
      if not row then return nil end
      if menu.of ~= z then menu = { of = z } end
      menu[move.id] = menu[move.id] or on.label(b:move(move.id), row)
      return menu[move.id], row.type
    end
    local tera = G.tera(b, mon)
    return nil, move.id == TERA_BLAST and tera and tera.number and tera.type or nil
  end
  local function who(b, mon) return opts.rules.K.called(b, mon) end
  local function trainerOf(b, mon)
    if G.opts.side(b, mon) == 1 then return b.p.name end
    if not b.opponent then return "" end
    local name, class = b:owner(b.opponent)
    return class .. " " .. name
  end
  local function wait(b)
    b.mode, b.message, b.effect, b.duration, b.elapsed, b.ndxCutIn = "wait", "", nil, 0, 0, true
    coroutine.yield()
  end
  local function restored(s)
    local any = false
    for i = 2, 8 do if (s[i] or 0) < 0 then s[i], any = 0, true end end
    return any
  end
  local STAT = { attack = 2, defense = 3, speed = 4, specialAttack = 5, specialDefense = 6, accuracy = 7, evasion = 8 }
  function on.unleash(b, mon, z)
    G.spent(b, mon, { kind = "z" })
    local name, foe, s = who(b, mon), G.opts.side(b, mon) == 2, b.stages[mon]
    local before, after = G.zLines(name)
    b:say(before)
    if look.play({ kind = "z", number = mon.id, item = z.crystal, type = z.type, zmove = not z.status and z.id or nil },
        mon, mon.id, foe, foe and b.opponent or nil, function() end) then wait(b)
    elseif opts.inPlace then opts.inPlace(b, mon, { kind = "z" }) end
    if z.status then
      local words = G.zStatus(z, name, {
        raise = function(stat, by)
          local i = STAT[stat]
          local old = s[i] or 0
          s[i] = math.min(6, old + by)
          return s[i] ~= old
        end,
        heal = function()
          if mon.hp >= mon.maxHp then return false end
          mon.hp = mon.maxHp
          return true
        end,
        ghost = function() return opts.rules.K.is(b, mon, 7) end,
        focus = function()
          if s.focus then return false end
          s.focus = true
          return true
        end,
        restore = function() return restored(s) end,
        center = function() s.ndxCenter = b.turn return true end, -- (battle_rules.lua's Follow Me)
        next = function() Rules.side(b, mon).ndxZHeal = mon end,
      })
      if words then b:say(words) end
    end
    b:say(after)
  end
  local K = opts.rules.K
  K.teraOf = G.tera
  -- its own stone or orb, or a Z-Crystal: nobody takes it
  function K.sticks(mon)
    local item = G.byNumber[mon.item]
    return item ~= nil and G.keeps(mon, item)
  end
  function K.teraBonus(b, mon, tera, move)
    return G.teraStab(b, tera, move.ndxStellar and "STELLAR" or G.opts.types[move.kind], Rules.ability(b, mon) == ADAPTABILITY)
  end
  -- whether the power of a move is worked out in battle
  function on.varies(move)
    local entry = opts.rules.entries[move.id]
    return entry ~= nil and (entry.power or entry.hits) ~= nil
  end
  local function terastallize(b, mon, row)
    local names = G.opts.types
    if row.number then opts.become(b, mon, row.number) end
    local own = K.types(b, mon)
    row.number = opts.typeNumber(row.type)
    row.kinds = row.number and { row.number, row.number } or { own[1], own[2] }
    G.terastallize(mon, row, { names[own[1]], names[own[2]] })
    b.stages[mon].ndxTypes, b.stages[mon].ndxType3 = row.kinds, nil
  end
  local function change(b, mon, row)
    local before, after = G.lines(row, who(b, mon), trainerOf(b, mon))
    if before then b:say(before) end
    local foe = G.opts.side(b, mon) == 2
    local function turn()
      if row.kind == "tera" then terastallize(b, mon, row)
      else opts.become(b, mon, row.number, row.row and row.row.keepsAbility) end
      G.spent(b, mon, row)
    end
    if look.play(row, mon, mon.id, foe, foe and b.opponent or nil, turn) then
      wait(b)
      b:say(after)
    elseif opts.inPlace and opts.inPlace(b, mon, row, turn) then b:say(after)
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
    -- whoever comes after a Z-Memento
    local side = Rules.side(b, mon)
    if side.ndxZHeal and side.ndxZHeal ~= mon and mon.hp > 0 then
      side.ndxZHeal = nil
      if mon.hp < mon.maxHp then
        mon.hp = mon.maxHp
        b:say(G.zHealed(who(b, mon)))
      end
    end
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
    -- the Z-Moves take their place in the order too
    for mon in pairs(on.moves) do on.moves[mon] = nil end
    for _, mon in ipairs(mons) do
      local action = acts[mon]
      local z = action.slot and mon.hp > 0 and G.arm(b, mon, action.slot.id, action.target or G.opts.side(b, mon) == 2 and b.hero or b.foe)
      if z then
        local own = not z.status and setmetatable({ power = z.power,
          category = not z.signature and b:move(action.slot.id).category or nil }, { __index = b:move(z.num) }) or nil
        on.moves[mon] = { z = z, slot = action.slot, base = action.slot.id, move = own }
        if own and action.move then action.move = own end
        due[#due + 1] = { mon = mon }
      end
    end
    G.settled(b)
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
  on.b = game.battle
  hub.on = on
  return function()
    if hub.on == on then hub.on = nil end
    opts.rules.arrives = nil
  end
end

-- The controller, its look and the wraps. opts: Gimmicks (src/gen4/gimmicks.lua), data (data/gimmicks.lua),
-- become, rules, game, mod, read, require, option(key), look(), types (number -> name), named(number) -> a move's
-- name, and gimmicks.lua's idOf, baseOf, numberOf, name.
-- Returns the controller and a function that ends it.
function PowerUps.start(opts)
  local mod, game, require = opts.mod, opts.game, opts.require
  local host = PowerUps.host({ game = game, types = opts.types, require = require })
  host.Core, host.data, host.option, host.log = opts.read("src/gimmicks/core.lua"), opts.data, opts.option, mod.log
  host.idOf, host.baseOf, host.numberOf, host.name = opts.idOf, opts.baseOf, opts.numberOf, opts.name
  host.types, host.tera, host.setTera, host.nameOf = opts.types, opts.tera, opts.setTera, opts.nameOf
  host.dynamax = opts.Gimmicks.dynamax(mod, function()
    local hub, b = require("src.core.game5.Battle").__ndxPower, game.battle
    return hub ~= nil and hub.on ~= nil and b ~= nil and hub.chooser(b) ~= nil
  end)
  local G = opts.Gimmicks.new(host)
  local Art = require("src.core.game5.battle.Art")
  local pictures = opts.read("src/gen5/pictures.lua").new(game, require)
  local look, close = opts.read("src/gen4/power_look.lua").new({ mod = mod, read = opts.read, game = game, require = require,
    scale = 0.5, look = opts.look, keys = host.Core.KEY, data = opts.data,
    picture = pictures.pokemon,
    trainer = function(trainer)
      local id = "class" .. tostring(trainer.class)
      if not Art.hasTrainer(game.cart, id) then return nil end
      return pictures.canvas(96, function() pictures.art():sprite(id, 48, 96, 1, 1, false, true) end)
    end,
    ground = function()
      local b = game.battle
      if not (b.view and b.view.art and b.place) then return false end
      b.view.art:background(b, b.age, require("src.core.game5.battle.Motion").camera(b, false))
      return true
    end })
  local done = PowerUps.install({ G = G, named = opts.named, become = opts.become, typeNumber = opts.typeNumber, rules = opts.rules, look = look, game = game,
    hides = function(b, mon) return opts.anims ~= nil and opts.anims.hides(b, mon) end,
    inPlace = function(...) return opts.look() == "inplace" and opts.anims ~= nil and opts.anims.inPlace(...) end,
    require = require, log = mod.log })
  function G.mark(b, mon, x, y)
    local kind, what = G.markOf(b, mon)
    if kind then look.mark(kind, what, x, y, 12) end
  end
  function G.teraIcon(mon, x, y) look.teraIcon(G.teraType(mon), x, y, 12) end
  mod.events:on("battle.ended", function() G.over(game.battle) end)
  opts.Gimmicks.watch(G, { mod = mod, game = game, free = function()
    return game.mode == "field" and not game.script and not game.motion
  end })
  return G, function() done(); close() end
end

return PowerUps
