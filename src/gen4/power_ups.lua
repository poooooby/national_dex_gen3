-- HeartGold / SoulSilver battles with src/gen4/gimmicks.lua: the button in the moves menu, the change before the
-- first move of the turn, the Z-Moves, and a Terastallized Pokémon's types and attacks. The Pokémon becomes the form by src/gen4/forms.lua's `become`.
local PowerUps = {}

-- the button in the moves menu: on the bar that says CANCEL, left of the word, and CYCLE right of it
PowerUps.BUTTON = { x = 14, y = 168, h = 24, cycle = 242 }

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

local CLASS = { [0] = "physical", "special", "status" }
local TERA_BLAST = 851

-- What gimmicks.lua asks of a battle. opts: game, types (number -> name).
function PowerUps.host(opts)
  local game = opts.game
  local Types = require("src.core.game4.battle.Types")
  local Inventory, Forms = require("src.core.game4.Inventory"), require("src.core.game4.Forms")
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
    lane = function(b, mon) return select(2, b:position(mon)) or 1 end,
    -- (the count goes up as a turn begins: what is chosen is for the next one. The first move of a turn goes off
    -- with the battle still on its choice, its actions there by then)
    turn = function(b) return b.turns + (b.phase == "choose" and not (b.actions and b.actions[1]) and 1 or 0) end,
    changed = function(_, mon) return mon.volatile.original ~= nil end,
    moves = function(_, mon) return mon.moves end,
    move = function(_, move) return { type = opts.types[move.type], category = CLASS[move.category], power = move.power } end,
    worth = function(b, mon, z, target)
      target = target or b:isAlly(mon) and b.foe or b.ally
      for n, name in pairs(opts.types) do
        if name == z.type and target then return Types.multiplier(n, target, mon) ~= 0 end
      end
      return true
    end,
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
    ownTypes = function(mon)
      local data = game.cart:member("a/0/0/2", Forms.index(mon.species, mon.form))
      return { opts.types[data:byte(7)], opts.types[data:byte(8)] }
    end,
    seed = function(mon) return mon.pid or 0 end,
    place = function(b, mon)
      -- (in the team as it was made: whoever comes in moves up the list. Of two trainers' it is the first one's,
      -- whose battle the plan was asked for)
      local t, at = b.trainer, 0
      for i, other in ipairs(b.ndxOrder or t and t.party or {}) do
        if not t.owner or t.owner[i] == 1 then
          at = at + 1
          if other == mon then return at end
        end
      end
    end,
  }
end

-- opts: G (gimmicks.lua's), hub (forms.lua's), look (power_look.lua's), typeNumber(name), named(number) -> a move's name, game, log. Returns a function that ends it.
function PowerUps.install(opts)
  local Battle, View = require("src.core.game4.battle.Battle"), require("src.core.game4.battle.View")
  local DSHooks, Holding = require("src.mods.DSHooks"), require("src.core.game4.battle.Holding")
  local Rules, Abilities = require("src.core.game4.battle.Rules"), require("src.core.game4.battle.Abilities")
  local Animation, Motion = require("src.core.game4.battle.Animation"), require("src.core.game4.battle.MotionView")
  local Damage, Effects = require("src.core.game4.battle.Damage"), require("src.core.game4.battle.Effects")
  local Show = require("src.core.game4.battle.anim.Show")
  local Types, Forms = require("src.core.game4.battle.Types"), require("src.core.game4.Forms")
  local hub = Battle.__ndxPower
  if not hub then
    hub = {}
    -- who picks a move now
    function hub.chooser(b)
      if not hub.on or b.phase ~= "choose" or b.menu ~= "moves" or b.panel or b.transition or b.emptyPP or b.blockedNotice
        or not hub.on.G.opts.allowed(b) then return nil end
      return b.ally
    end
    function hub.change(b, what)
      local mon = hub.chooser(b)
      if not (mon and hub.on.G[what](b, mon)) then return false end
      if b.audio then b.audio:effect(1500) end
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
            if name == "mousepressed" and button == 1 and hub.chooser(self) and not hub.hosted() and hub.on.G.shown(self, self.ally) then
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
    wrap(Battle, "_moveUp", function(original)
      return function(self, index)
        if hub.on and not self.ndxOrder then self.ndxOrder = { unpack(self.trainer.party) } end
        return original(self, index)
      end
    end)
    wrap(Battle, "_choose", function(original)
      return function(self, slot)
        if hub.on and not (self.double and slot and slot ~= 1) then hub.on.G.reset(self) end
        return original(self, slot)
      end
    end)
    wrap(Battle, "_useMove", function(original)
      return function(self, action)
        if hub.on and action.ndxZ and not action.ndxUnleashed then return hub.on.unleash(self, action, original) end
        return original(self, action)
      end
    end)
    wrap(View, "draw", function(original)
      return function(b)
        local mon = hub.chooser(b)
        local own, shown, plain = b.moves, nil, nil
        if mon then shown, plain = hub.on.labels(b, mon) end
        local ui, bold = b.ui, b.ui and b.ui.bold
        -- (their names are longer than the bold letters have room for)
        if shown then
          b.moves = shown
          if ui and not plain then ui.bold = ui.normal end
        end
        local drawn, why = pcall(original, b)
        b.moves = own
        if ui then ui.bold = bold end
        if not drawn then error(why, 0) end
        local kind, on, more, tera = nil, nil, nil, nil
        if mon then kind, on, more, tera = hub.on.G.shown(b, mon) end
        if not kind or hub.hosted() then return end
        local game = b.game
        -- (the screen's own pixels, wherever it is painted: on a wide battle the picture is moved over)
        if game and game.dualScreen then
          game:screen(2)
          love.graphics.origin()
        end
        local ok, err = pcall(hub.on.look.button, kind, on, more, PowerUps.BUTTON, tera)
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
    -- ------- Terastallization
    -- (its shadow is drawn about another middle)
    local function body(quad, _, _, _, _, ox, oy) return quad ~= nil or ox == 40 and oy == 40 end
    wrap(Motion, "battler", function(original)
      return function(g, b, mon)
        local tera = hub.on and mon and mon.ndxTera
        if not tera or mon.volatile.substitute then return original(g, b, mon) end
        return hub.on.look.over(tera.type, body, original, g, b, mon)
      end
    end)
    wrap(Show, "picture", function(original)
      return function(show, pic, index)
        local image = original(show, pic, index)
        if not hub.on or type(pic) == "table" and pic.mode == 2 or show.ndx and show.ndx.veiled() then return image end
        local at = show.battlers[type(pic) ~= "table" and pic or pic.mode == 0 and pic.target or pic.battler]
        local tera = at and at.mon and at.mon.ndxTera
        return tera and hub.on.look.glowing(tera.type, image, at.mon) or image
      end
    end)
    -- a party member that comes back in is made from its record
    wrap(Battle, "put", function(original)
      return function(self, side, slot, mon, index)
        original(self, side, slot, mon, index)
        if hub.on and self.ndxPower and mon and not mon.ndxTera then hub.on.again(self, mon) end
      end
    end)
    wrap(Damage, "ready", function(original)
      return function(a)
        local ok, words, id, mon, value = original(a)
        local tera = hub.on and a.user.ndxTera
        if ok and tera and a.power < 60 and a.move.key and a.move.type == tera.number
            and not (a.effect and (a.effect.power or a.effect.hits or a.effect.damage)) then
          a.power = hub.on.G.opts.Core.teraPower(a.power, tera.type, tera.type, { priority = a.move.priority })
        end
        return ok, words, id, mon, value
      end
    end)
    wrap(Damage, "roll", function(original)
      return function(a)
        local damage = original(a)
        local tera = hub.on and a.user.ndxTera
        -- (the computer works the types of an estimate out by itself, with a stand-in without any)
        if not tera or damage <= 0 or not a.move.key or a.effect and a.effect.damage or a.user.primary < 0 then return damage end
        return hub.on.bonus(a, tera, damage)
      end
    end)
    -- its type stays: Color Change, Conversion and Conversion 2; and a copy of it has its types from before
    wrap(Abilities, "touched", function(original)
      return function(a)
        if hub.on and a.target.ndxTera and Abilities.of(a.target) == Abilities.COLOR_CHANGE then return end
        return original(a)
      end
    end)
    for _, number in ipairs({ 30, 93 }) do
      wrap(assert(Effects.of({ effect = number })), "status", function(original)
        return function(a)
          if hub.on and a.user.ndxTera then return "Failed.", 796 end
          return original(a)
        end
      end)
    end
    wrap(assert(Effects.of({ effect = 57 })), "status", function(original)
      return function(a)
        local words, id, mon, value = original(a)
        if hub.on and id ~= 796 then
          local user, theirs = a.user, a.target.ndxTera
          if user.ndxTera then hub.on.types(user, user.ndxTera)
          elseif theirs then user.primary, user.secondary = theirs.from[1], theirs.from[2] end
        end
        return words, id, mon, value
      end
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
  -- while the Z-Moves are picked the menu shows them, in moves of its own
  function on.labels(b, mon)
    local z = G.zShown(b, mon)
    if b.ally ~= mon then return nil end
    if not z then return on.blast(mon), true end
    if on.labelled ~= z then
      on.labelled, on.list = z, {}
      for i, move in ipairs(mon.moves) do
        local row = z[move.id]
        -- (no number: the menu writes the name of a move without one as it stands)
        local shown = {}
        if row then shown.id, shown.name = false, on.label(row, move) end
        on.list[i] = setmetatable(shown, { __index = move })
      end
    end
    return on.list
  end
  -- the type its Tera Blast has by now
  function on.blast(mon)
    local tera = mon.ndxTera
    if not (tera and tera.number) then return nil end
    if not tera.menu then
      tera.menu = {}
      for i, move in ipairs(mon.moves) do
        tera.menu[i] = move.id == TERA_BLAST and setmetatable({ type = tera.number }, { __index = move }) or move
      end
    end
    for i, move in ipairs(mon.moves) do
      if (tera.menu[i] or {}).id ~= move.id then tera.menu = nil return nil end
    end
    return tera.menu
  end
  function on.label(z, move) return G.zName(z, move.name, opts.named) end
  -- what the menu says of its move i, where a power-up changes it: a name, a type
  function on.menu(b, mon, i)
    local move, z = mon.moves[i], G.zShown(b, mon)
    if not move then return nil end
    if z then
      if not z[move.id] then return nil end
      return on.labels(b, mon)[i].name, z[move.id].type
    end
    local tera = mon.ndxTera
    return nil, move.id == TERA_BLAST and tera and tera.number and tera.type or nil
  end
  -- ------- Terastallization
  -- (a Stellar one keeps its types)
  function on.types(mon, tera)
    if tera.number then mon.primary, mon.secondary = tera.number, tera.number end
    mon.volatile.ndxType3 = nil
  end
  function on.again(b, mon)
    local tera = G.tera(b, mon)
    if not tera then return end
    mon.ndxTera = tera
    on.types(mon, tera)
  end
  local function terastallize(b, mon, row)
    local v = mon.volatile
    local old = Forms.look(mon.species, Forms.of(mon))
    if row.number then old = forms.become(b, mon, row.number) end
    local from = v.born or { mon.primary, mon.secondary }
    v.born = nil
    row.from, row.number = from, opts.typeNumber(row.type)
    G.terastallize(mon, row, { G.opts.types[from[1]], G.opts.types[from[2]] })
    on.again(b, mon)
    return old
  end
  function on.bonus(a, tera, damage)
    local kind = a.ndxStellar and "STELLAR" or G.opts.types[a.move.type]
    if not kind then return damage end
    local adaptable = Abilities.of(a.user) == Abilities.ADAPTABILITY
    local usual = not Types.is(a.user, a.move.type) and 1 or adaptable and 2 or 1.5
    local now = G.teraStab(a.battle, tera, kind, adaptable)
    if not a.estimate then G.teraSpent(a.battle, tera, kind) end
    return math.max(1, math.floor(damage * now / usual))
  end
  -- those who move are in a new order: the Speed of the form counts at once
  local function reorder(b)
    if b.double then return b:_reorder() end
    local one, two = b.actions[1], b.actions[2]
    if not (one and two and one.move and two.move and not one.kind and not two.kind and one.user ~= two.user) then return end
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
        local old
        if row.kind == "tera" then old = terastallize(b, mon, row)
        else old = forms.become(b, mon, row.number, row.row and row.row.keepsAbility and "ability") end
        if last then reorder(b) end
        return old
      end
      if b.animated and look.play(row, mon, was, not b:isAlly(mon), not b:isAlly(mon) and b.trainer or nil, turn) then
        return { mon = mon, message = { text = after } }
      end
      -- (619: one of the lines whose pictures come first)
      if opts.inPlace and opts.inPlace(b, mon, row, turn) then return { mon = mon, message = { id = 619, text = after } } end
      local old = turn()
      if b.animated and b.audio then b.audio:cry(mon.species) end
      if row.kind == "tera" and mon.species == was then return { mon = mon, message = { text = after } } end
      return { mon = mon, value = old, message = { id = 721, text = after } }
    end
  end
  -- ------- Z-Moves
  -- What the action is from now on: an attack's own Z-Move, or the status move with Z-Power behind it.
  local function arm(b, action, z)
    action.ndxZ = { z = z, base = action.move, slot = action.moveSlot }
    if z.status then return end
    local own = Rules.move(game.cart, z.num, {})
    own.power, own.maxPP, own.ndxBase = z.power, 1, action.move.id
    if not z.signature then own.category = action.move.category end
    action.move, action.moveSlot, action.alreadySpent = own, nil, true
  end
  -- as it was chosen, where the crystal is gone or the engine picks its move (Encore)
  local function disarm(b, action)
    local own = action.ndxZ
    if not own then return end
    action.move, action.moveSlot, action.alreadySpent, action.ndxZ = own.base, own.slot, nil, nil
    G.disarm(b, action.user)
  end
  local function restored(mon)
    local any = false
    for stat, stage in pairs(mon.stages) do if stage < 0 then mon.stages[stat], any = 0, true end end
    return any
  end
  local function zPower(b, mon, z, who)
    return G.zStatus(z, who, {
      raise = function(stat, by)
        local old = mon.stages[stat] or 0
        mon.stages[stat] = math.min(6, old + by)
        return mon.stages[stat] ~= old
      end,
      heal = function()
        if mon.hp >= mon.maxHp then return false end
        mon.hp = mon.maxHp
        return true
      end,
      ghost = function() return mon.primary == 7 or mon.secondary == 7 end,
      focus = function()
        if mon.volatile.focus then return false end
        mon.volatile.focus = true
        return true
      end,
      restore = function() return restored(mon) end,
      center = function() mon.volatile.followed = true return true end,
      next = function() b:sideOf(mon).state.ndxZHeal = mon end,
    })
  end
  -- The engine's own start of a move, then the Z-Power, and the move goes on from there.
  function on.unleash(b, action, go)
    local user, own = action.user, action.ndxZ
    local encore = user.volatile.encore
    if G.armed(b, user) ~= own.z or encore and (user.pp[encore] or 0) > 0 or user.hp <= 0
        or own.base.key and (user.pp[own.base.key] or 0) <= 0 then
      disarm(b, action)
      return go(b, action)
    end
    if not action.skipStatus then
      user.volatile.bond, user.volatile.grudge = nil, nil
      if b:_held(action, user.hp) then return end
    end
    if not action.skipDisobey then
      if b:isAlly(user) and not Rules.isPlayerOT(b.player, user) and user.level > Rules.obedienceLevel(b.player)
        and b:_disobeys(action, user.hp) then return end
      action.skipDisobey = true
    end
    G.spent(b, user, { kind = "z" })
    if not own.z.status then
      user.pp[own.base.key] = math.max(0, user.pp[own.base.key] - Abilities.cost(b, user, action.target or user, own.base))
      user.volatile.lastMove = own.base.key
      user.volatile.used = user.volatile.used or {}
      user.volatile.used[own.base.key] = true
    end
    action.ndxUnleashed = true
    local who, foe = forms.who(b, user), not b:isAlly(user)
    local before, after = G.zLines(who)
    local function use()
      b:_display(after, function() go(b, action) end)
    end
    local function power()
      local old = user.hp
      local words = own.z.status and zPower(b, user, own.z, who)
      if not words then return use() end
      b:_save()
      b:_display(words, use)
      if user.hp ~= old then Animation.action(b, user, nil, nil, 184, old, nil) end
    end
    b:_display(before, function()
      local z = own.z
      if not (b.animated and look.play({ kind = "z", number = user.species, item = z.crystal, type = z.type,
          zmove = not z.status and z.id or nil }, user, user.species, foe, foe and b.trainer or nil, power)) then
        if opts.inPlace and opts.inPlace(b, user, { kind = "z" }) then b:_before(power, Animation.ahead, user) else power() end
      end
    end)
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
      -- whoever comes after a Z-Memento
      local state = b:sideOf(mon).state
      if state.ndxZHeal and state.ndxZHeal ~= mon and mon.hp > 0 then
        waiting[#waiting + 1] = function()
          if not state.ndxZHeal then return nil end
          state.ndxZHeal = nil
          local old = mon.hp
          if old >= mon.maxHp then return nil end
          mon.hp = mon.maxHp
          return { mon = mon, message = { text = G.zHealed(forms.who(b, mon)) } }
        end
      end
    end
    local action = b.actions and b.actions[1]
    if not (action and action.move and not action.kind) or #waiting > 0 then return end
    local moves = {}
    for _, other in ipairs(b.actions) do if other.move and not other.kind then moves[other.user] = true end end
    for _, row in ipairs(G.due(b, mons, function(mon) return mon.hp > 0 and moves[mon] end)) do
      change(b, waiting, row.mon, row.change, true)
    end
    -- the Z-Moves take their place in the order too
    for _, other in ipairs(b.actions) do
      if other.move and other.move.key and not other.kind and not other.ndxZ and not other.alreadySpent and other.user.hp > 0
          and G.arms(b, other.user, other.move.id, other.target) then
        waiting[#waiting + 1] = function()
          local z = not other.ndxZ and G.arm(b, other.user, other.move.id, other.target)
          if z then
            arm(b, other, z)
            reorder(b)
          end
        end
      end
    end
  end
  table.insert(forms.asks, ask)
  hub.on = on
  return function() if hub.on == on then hub.on = nil end end
end

-- The controller, its look and the wraps. opts: Gimmicks (gimmicks.lua), data (data/gimmicks.lua), hub
-- (forms.lua's), game, mod, read, option(key), look(), types (number -> name), typeNumber(name), named(number) -> a move's name,
-- tera(mon) / setTera(mon, type) (dynamax.lua's), nameOf(mon),
-- and gimmicks.lua's idOf, baseOf, numberOf, name.
-- Returns the controller and a function that ends it.
function PowerUps.start(opts)
  local mod, game = opts.mod, opts.game
  local host = PowerUps.host({ game = game, types = opts.types })
  host.Core, host.data, host.option, host.log = opts.read("src/gimmicks/core.lua"), opts.data, opts.option, mod.log
  host.idOf, host.baseOf, host.numberOf, host.name = opts.idOf, opts.baseOf, opts.numberOf, opts.name
  host.types, host.tera, host.setTera, host.nameOf = opts.types, opts.tera, opts.setTera, opts.nameOf
  host.dynamax = opts.Gimmicks.dynamax(mod, function()
    local hub, b = require("src.core.game4.battle.Battle").__ndxPower, game.battle
    return hub ~= nil and hub.on ~= nil and b ~= nil and hub.chooser(b) ~= nil
  end)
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
  local done = PowerUps.install({ G = G, hub = opts.hub, look = look, named = opts.named, typeNumber = opts.typeNumber, game = game, log = mod.log,
    inPlace = function(...) return opts.look() == "inplace" and opts.anims ~= nil and opts.anims.inPlace(...) end })
  function G.mark(b, mon, x, y)
    local kind, what = G.markOf(b, mon)
    if kind then look.mark(kind, what, x, y, 12) end
  end
  function G.teraIcon(mon, x, y) look.teraIcon(G.teraType(mon), x, y, 12) end
  opts.Gimmicks.watch(G, { mod = mod, game = game, free = function() return game:roaming() end })
  return G, function() done(); close() end
end

return PowerUps
