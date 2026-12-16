-- Form changes inside a Gold / Silver / Crystal battle (src/forms/core.lua's scopes).
--
-- Gold's battle works on the party Pokemon itself, and Transform shows how a battle-only identity
-- is done there: the Pokemon's own species, types and stats go into `volatile.preTransform`, and
-- the engine puts them back on every way out (a switch, a faint's replacement, a catch, the end
-- of the battle: Battle:untransform). A form that is not the Pokemon's own rides the same record:
--   B.show(battle, mon, id, text, opts)  the Pokemon is that form until the engine puts it back,
--        shown by a `transform` event (the screen swaps the picture when the event is read, its
--        line with it). opts.scope: "active" (default), "battle" (put back on when it comes in
--        again: battle.__ndxForms, on battle.battler_switched), "kept" (the Pokemon already is
--        that species: only the event); opts.fx: the effect's rule (src/forms/fx.lua) instead of
--        the form's own, false for none
--   B.restore(battle, mon, text)         back to its own form now
-- A kept form its status ends (Shaymin frozen) turns back as the status lands (Battle.applyStatus).
local B = {}

local state = { hpHome = setmetatable({}, { __mode = "k" }) }
local STATS = { "attack", "defense", "speed", "specialAttack", "specialDefense" }

local function req(name)
  local ok, m = pcall(state.require, name)
  return ok and type(m) == "table" and m or nil
end

-- Gold's battle is made before its screen, and a form a Pokemon takes as it comes in at the start
-- (Tera Shift, a school) is decided then, in the battle's own battle.started. Its events wait
-- (battle.__ndxHeld) for the screen to send the Pokemon out, and the screen shows it as it was until
-- then (B.flush, the wraps in B.install); otherwise its line came before "Go!" and its new picture
-- came out of the ball.
-- (each held event with the Pokemon it is about: the foe's are let go as the foe comes out, the
-- rest as yours does)
local function emit(battle, ev, mon)
  local held = battle.__ndxHeld
  if held then held[#held + 1] = { ev = ev, mon = mon or ev.mon } else battle:emit(ev) end
end

-- what is held for this Pokemon (nil: everything) goes out now -> how many events
function B.flush(battle, mon)
  local held = type(battle) == "table" and battle.__ndxHeld
  if not held then return 0 end
  local out, keep = {}, {}
  for _, e in ipairs(held) do
    if mon == nil or e.mon == mon then out[#out + 1] = e.ev else keep[#keep + 1] = e end
  end
  if #keep == 0 then
    battle.__ndxHeld, battle.__ndxHeldMons = nil, nil
  else
    battle.__ndxHeld = keep
    if battle.__ndxHeldMons and mon then battle.__ndxHeldMons[mon] = nil end
  end
  for _, ev in ipairs(out) do battle:emit(ev) end
  return #out
end

-- the Pokemon as the screen should show it until it is sent out
local function hold(battle, mon)
  battle.__ndxHeld = battle.__ndxHeld or {}
  battle.__ndxHeldMons = battle.__ndxHeldMons or setmetatable({}, { __mode = "k" })
  if not battle.__ndxHeldMons[mon] then
    battle.__ndxHeldMons[mon] = { species = mon.species, hp = mon.hp,
      maxHp = mon.maxHp or (mon.stats and mon.stats.hp) }
  end
end

-- fn() runs the game's own code for this Pokemon (Imposter's Transform); while the battle is
-- being made, what it says and shows is held as a form's is
function B.during(battle, mon, fn)
  if not (state.hub and state.hub.starting and type(battle) == "table" and type(mon) == "table") then return fn() end
  hold(battle, mon)
  local had = rawget(battle, "emit")
  rawset(battle, "emit", function(_, ev) emit(battle, ev, mon) end)
  local ok, r = pcall(fn)
  rawset(battle, "emit", had)
  if not ok then error(r, 0) end
  return r
end

-- The change's event. With an effect (src/forms/fx_gb.lua), an event of ours goes in front of
-- it carrying a move animation that is only a wait: the screen starts the effect with it, and
-- changes the picture as it reads the `transform` event after.
local function event(battle, mon, from, text, back, own)
  local X, F = state.fx, state.forms and state.forms()
  if text and X and F and X.inBattle() and own ~= false then
    local rule = F.byId[mon.species]
    local spec
    if type(own) == "table" then spec = X.spec(own, true)
    elseif rule and not rule.toBase then spec = X.spec(rule, true)
    else
      back = back or F.byId[from]
      spec = back and X.spec(back, false) or nil
    end
    local n, move = X.queue(mon, battle:sideOf(mon), spec)
    if n then
      emit(battle, { kind = "ndx_form_fx", side = battle:sideOf(mon), mon = mon, moveAnim = move, animParam = n })
    end
  end
  emit(battle, { kind = "transform", side = battle:sideOf(mon), mon = mon, species = mon.species,
    from = from, text = text })
end

-- A form with HP of its own (a rule's `hp`: Zygarde Complete, Terastal Terapagos): the max HP rises
-- to the form's and the HP with it, once a battle (state.hpHome keeps its own max; coming back in,
-- only the max goes up again). preTransform keeps its own max, so the engine's untransform puts it
-- back; the wrap of Battle.untransform below keeps the HP no higher. -> the HP gained
local function raiseHp(battle, mon, v, fresh, max)
  local stats = mon.stats
  local cur = tonumber(mon.maxHp or (stats and stats.hp))
  if not (max and cur and stats and max > cur) then return 0 end
  if fresh then v.preTransform.stats.hp = stats.hp end
  local first = state.hpHome[mon] == nil
  if first then state.hpHome[mon] = cur end
  stats.hp, mon.maxHp = max, max
  local gain = first and (mon.hp or 0) > 0 and (max - cur) or 0
  mon.hp = (mon.hp or 0) + gain
  return gain
end
local function lowerHp(mon)
  local own = type(mon) == "table" and state.hpHome[mon]
  if not own then return end
  if (tonumber(mon.maxHp) or 0) > own then mon.maxHp = own end
  if type(mon.stats) == "table" and (mon.stats.hp or 0) > own then mon.stats.hp = own end
  if (mon.hp or 0) > own then mon.hp = own end
end

function B.show(battle, mon, id, text, opts)
  local data = battle and battle.data
  local def = data and data.pokemon and data.pokemon[id]
  if not (def and type(mon) == "table") then return false end
  opts = opts or {}
  local scope = opts.scope or "active"
  local from = opts.from or mon.species
  local gain = 0
  -- (as the battle is made: held for the screen, which shows it as it was until then)
  if state.hub and state.hub.starting and opts.quiet ~= true then hold(battle, mon) end
  if scope ~= "kept" then
    local Mon = req("src.battle.gen2.Mon")
    if not Mon or mon.species == id then return false end
    local v = battle:volatile(mon)
    local stats = mon.stats or {}
    local fresh = v.preTransform == nil
    if fresh then
      v.preTransform = { species = mon.species, types = mon.types, moves = mon.moves, shiny = mon.shiny,
        stats = {} }
    end
    local theirs = Mon.stats(def.baseStats, mon.dvs, mon.level or 1, mon.statExp)
    for _, key in ipairs(STATS) do
      if fresh then v.preTransform.stats[key] = stats[key] end
      stats[key] = theirs[key] or stats[key]
    end
    mon.stats = stats
    local Fh = state.forms and state.forms()
    local rh = Fh and Fh.byId[id]
    if rh and rh.hp then gain = raiseHp(battle, mon, v, fresh, tonumber(theirs.hp)) end
    mon.species = id
    -- (the moves the form brings, a rule's `swap`: Zacian's Iron Head is Behemoth Blade while
    -- Crowned. A list of its own; the engine puts the Pokemon's back with the rest)
    local F = state.forms and state.forms()
    local rule = F and F.byId[id]
    if rule and rule.swap and state.moveId and mon.moves == v.preTransform.moves then
      local list, any = {}, false
      for i, slot in ipairs(mon.moves or {}) do
        list[i] = slot
        for _, pair in ipairs(rule.swap) do
          local a, b = state.moveId(pair[1]), state.moveId(pair[2])
          local mdef = b and data.moves and data.moves[b]
          if a and mdef and slot.id == a then
            local pp = mdef.pp or 5
            list[i] = { id = b, pp = math.min(tonumber(slot.pp) or pp, pp), maxPp = pp }
            any = true
          end
        end
      end
      if any then mon.moves = list end
    end
    mon.types = def.types
    v.types = def.types
    v.__ndxForm = id
    if scope == "battle" then
      battle.__ndxForms = battle.__ndxForms or setmetatable({}, { __mode = "k" })
      battle.__ndxForms[mon] = id
    end
  end
  if opts.quiet ~= true then event(battle, mon, from, text, nil, opts.fx) end
  -- (the HP box climbs to the new HP, as a heal's does)
  if gain > 0 then
    emit(battle, { kind = "heal", side = battle:sideOf(mon), amount = gain, hp = mon.hp }, mon)
  end
  return true
end

function B.restore(battle, mon, text)
  local v = type(mon) == "table" and mon.volatile
  if not (v and v.__ndxForm and v.preTransform) then return false end
  local from = mon.species
  v.__ndxForm = nil
  if battle.__ndxForms then battle.__ndxForms[mon] = nil end
  battle:untransform(mon)
  event(battle, mon, from, text)
  return true
end

-- opts: { mod, require, forms = function() -> core, log, fx = src/forms/fx_gb.lua (installed) }
function B.install(opts)
  state.require, state.forms, state.log, state.fx = opts.require, opts.forms, opts.log, opts.fx
  state.moveId = opts.moveId
  local Battle = req("src.battle.gen2.Battle")
  if not (Battle and type(Battle.applyStatus) == "function") then return false end
  local hub = rawget(Battle, "__ndxFormsBattle")
  if not hub then
    hub = {}
    rawset(Battle, "__ndxFormsBattle", hub)
    local apply = Battle.applyStatus
    Battle.applyStatus = function(self, mon, ...)
      local landed = apply(self, mon, ...)
      if landed and hub.status then pcall(hub.status, self, mon) end
      return landed
    end
  end
  -- a form's HP: its own max again whenever the engine puts the Pokemon back (a switch, the end)
  if not hub.untransform and type(Battle.untransform) == "function" then
    hub.untransform = true
    local untransform = Battle.untransform
    Battle.untransform = function(self, mon, ...)
      local r = untransform(self, mon, ...)
      if hub.lowerHp then pcall(hub.lowerHp, mon) end
      return r
    end
  end
  hub.lowerHp = lowerHp
  -- a battle being made: what a form does in its battle.started is held for the screen
  if not hub.new and type(Battle.new) == "function" then
    hub.new = true
    local new = Battle.new
    Battle.new = function(...)
      hub.starting = true
      local ok, r = pcall(new, ...)
      hub.starting = false
      if not ok then error(r, 0) end
      return r
    end
  end
  state.hub = hub
  local Screen = req("src.ui.gen2.BattleState")
  if Screen and type(Screen.startSendOut) == "function" and not hub.sendOut then
    hub.sendOut = true
    local startSendOut = Screen.startSendOut
    Screen.startSendOut = function(self, side, mon, ...)
      local b = self.battle
      local was = b and b.__ndxHeldMons and mon and b.__ndxHeldMons[mon]
      if not (was and hub.release) then return startSendOut(self, side, mon, ...) end
      -- (out of the ball as it was; its change, line and HP straight after)
      local r = startSendOut(self, side, setmetatable({ species = was.species }, { __index = mon }), ...)
      pcall(hub.release, self, b, mon, side)
      return r
    end
  end
  -- (the foe comes out first: its own events then; yours, and anything left, as yours does)
  hub.release = function(screen, b, mon, side)
    if B.flush(b, side ~= "player" and mon or nil) > 0 and type(screen.pushFront) == "function" then
      screen:pushFront(b:takeEvents())
    end
  end
  -- the screen opens: each held Pokemon drawn as it was (picture, max HP, HP)
  opts.mod.events:on("battle.started", function(ev)
    local screen = type(ev) == "table" and ev.battle
    local b = type(screen) == "table" and screen.battle
    local mons = type(b) == "table" and b.__ndxHeldMons
    if not (mons and type(screen.shownMon) == "table") then return end
    for _, side in ipairs({ "player", "enemy" }) do
      local mon = screen.shownMon[side]
      local was = mon and mons[mon]
      if was then
        screen.shownMon[side] = setmetatable({ species = was.species, maxHp = was.maxHp }, { __index = mon })
        if screen.shownHp then screen.shownHp[side] = was.hp or screen.shownHp[side] end
      end
    end
  end)
  -- (not a Pokemon that is something else for now: Transform, or a battle form of ours)
  hub.status = function(battle, mon)
    local F = state.forms and state.forms()
    if not F or type(mon) ~= "table" or (mon.volatile and mon.volatile.preTransform) then return end
    if not F.ends(mon, "status") then return end
    local from = mon.species
    local done, text = F.mute(F.revert, mon, "status")
    if done then B.show(battle, mon, mon.species, text, { scope = "kept", from = from }) end
  end
  opts.mod.events:on("battle.ended", function()
    for mon in pairs(state.hpHome) do pcall(lowerHp, mon) end
    state.hpHome = setmetatable({}, { __mode = "k" })
  end)
  opts.mod.events:on("battle.battler_switched", function(ev)
    local battle, mon = type(ev) == "table" and ev.battle, type(ev) == "table" and ev.battler
    local held = type(battle) == "table" and battle.__ndxForms
    local id = held and type(mon) == "table" and held[mon]
    if id and type(battle.volatile) == "function" then
      pcall(B.show, battle, mon, id, nil, { scope = "battle", quiet = true })
    end
  end)
  return true
end

B._state = state
return B
