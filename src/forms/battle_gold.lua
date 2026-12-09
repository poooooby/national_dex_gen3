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
--        that species: only the event)
--   B.restore(battle, mon, text)         back to its own form now
-- A kept form its status ends (Shaymin frozen) turns back as the status lands (Battle.applyStatus).
local B = {}

local state = {}
local STATS = { "attack", "defense", "speed", "specialAttack", "specialDefense" }

local function req(name)
  local ok, m = pcall(state.require, name)
  return ok and type(m) == "table" and m or nil
end

-- The change's event. With an effect (src/forms/fx_gb.lua), an event of ours goes in front of
-- it carrying a move animation that is only a wait: the screen starts the effect with it, and
-- changes the picture as it reads the `transform` event after.
local function event(battle, mon, from, text, back)
  local X, F = state.fx, state.forms and state.forms()
  if text and X and F and X.inBattle() then
    local rule = F.byId[mon.species]
    local spec
    if rule and not rule.toBase then spec = X.spec(rule, true)
    else
      back = back or F.byId[from]
      spec = back and X.spec(back, false) or nil
    end
    local n, move = X.queue(mon, battle:sideOf(mon), spec)
    if n then
      battle:emit({ kind = "ndx_form_fx", side = battle:sideOf(mon), mon = mon, moveAnim = move, animParam = n })
    end
  end
  battle:emit({ kind = "transform", side = battle:sideOf(mon), mon = mon, species = mon.species,
    from = from, text = text })
end

function B.show(battle, mon, id, text, opts)
  local data = battle and battle.data
  local def = data and data.pokemon and data.pokemon[id]
  if not (def and type(mon) == "table") then return false end
  opts = opts or {}
  local scope = opts.scope or "active"
  local from = opts.from or mon.species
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
  if opts.quiet ~= true then event(battle, mon, from, text) end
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
  -- (not a Pokemon that is something else for now: Transform, or a battle form of ours)
  hub.status = function(battle, mon)
    local F = state.forms and state.forms()
    if not F or type(mon) ~= "table" or (mon.volatile and mon.volatile.preTransform) then return end
    if not F.ends(mon, "status") then return end
    local from = mon.species
    local done, text = F.mute(F.revert, mon, "status")
    if done then B.show(battle, mon, mon.species, text, { scope = "kept", from = from }) end
  end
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
