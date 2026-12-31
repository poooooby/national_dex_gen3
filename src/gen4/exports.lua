-- What other mods read on the DS games (mod.exports): the same names as on the Gen 3 games, for all that means
-- something here (a caller tests by presence). src/api.lua has the lists of species; this adds the rest:
--   gimmicks    src/gimmicks/api.lua, version 3, a trainer's side included
--   forms       usable(item, mon) -> true | false, nil for an item that is none of these; note(mon, short)
--   abilities   patch(mon) -> done, line; hasHidden(mon); hasBattleBond(mon); giveBattleBond(mon) -> done
--   battleHud   what an HP box says, for a mod that draws its own: types(mon) -> { 10, 2 } (the badges' numbers, 9 is
--               "???" and 18 Fairy, on both generations), mark(mon) -> { label, type }, chips(mon) -> { { text, up } },
--               hint(mon) -> words, up; each nil for nothing to show, its option off too
--   boxes       the Bigger PC, for a mod with a PC of its own: count() -> how many Boxes there are; open() puts those past the
--               game's own into the player's, close() takes them out again (saving in between is safe); nil for none
--   battle      what is on the field. b: the battle; side: 1 the player's, 2 the foe's. There the engine's lines
--               belong to whoever acts, so these change the battle and return what to say, or false:
--                 terrainOf(b) -> "ELECTRIC" | "GRASSY" | "MISTY" | "PSYCHIC" | nil
--                 startTerrain(b, kind, by, turns)      endTerrain(b)
--                 setHazard(b, side, kind)              "spikes" | "toxicSpikes" | "stealthRock" | "stickyWeb"
--                 clearHazards(b, side) -> any were there
--                 startAuroraVeil(b, side, turns)       hail or not
-- mon is a Pokémon of the party (HeartGold: its record, or one in a battle).
local Exports = {}

-- data/moves.lua by National number, what src/api.lua's moveExtra and moveRule read
function Exports.moves(rows)
  local out = {}
  for i, r in ipairs(rows) do out[i] = { id = r.id, index = r.api, extra = r.extra, rule = r.rule, hits = r.hits } end
  return out
end

local function guarded(fn, default)
  return function(...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return default
  end
end

local LABELS = { mega = "MEGA", primal = "PRIMAL", ultra = "ULTRA", tera = "TERA" }
local VEIL = "Aurora Veil made the team stronger against attacks!"

-- opts: Api (src/gimmicks/api.lua), Core, data (data/gimmicks.lua), powers() (the power-ups' controller or nil),
-- battler(mon) (what the rules look at), facts(number), setTera(mon, type), party(),
-- formItems, trainingItems (their rows), forms, training, boxes (big_pc.lua's), hud() (battle_ui.lua's hub), battle() (the one now), field (heartgoldField / blackField).
function Exports.add(exports, opts)
  local data = opts.data
  if opts.Api then
    local subject = guarded(function(mon) return opts.battler(mon) end, nil)
    exports.gimmicks = opts.Api.new({ data = data, Core = opts.Core,
      core = function() local G = opts.powers() return G and G.rules end,
      subject = subject,
      teraTypeOf = function(mon) return opts.powers().teraType(subject(mon)) end,
      setTera = opts.setTera,
      changed = function(b, mon) local G = opts.powers() return G and G.markOf(b, mon) end,
      facts = opts.facts,
      -- (a move's number is its National one here)
      moveId = function(n) return n end,
      foeAllowed = function(kind) local G = opts.powers() return G ~= nil and G.foeAllowed(kind) end,
      setPlanner = function(plan) opts.powers().setPlanner(plan) end })
  end

  -- The power-up button of the moves menu, for a mod that draws the menu itself. Asked every frame, so nothing here
  -- makes a table:
  --   (kind: "mega", "ultra", "z", "tera", or "dynamax" with Galar Rising)
  --   shown() -> kind, picked, how many it can offer, its Tera Type, or nil when there is nothing to pick now
  --   toggle(), cycle() -> whether something changed: what R and L do, with their sound
  --   moveName(i) -> what the menu calls move i while its Z-Move is picked, and its type (Tera Blast: nil, its type)
  --   host(fn) while fn() is true ours is neither drawn nor tapped
  --   scene() -> a cut-in plays over the window; skip() -> it was one
  if opts.power then
    local function now()
      local hub, b = opts.power(), opts.battle()
      if not (hub and hub.on and b) then return nil end
      return hub, b, hub.chooser(b)
    end
    local function shown()
      local hub, b, mon = now()
      if not mon then return nil end
      local kind, picked, _, tera = hub.on.G.shown(b, mon)
      if kind then return kind, picked, hub.on.G.count(b), tera end
    end
    local function change(what)
      local hub, b = now()
      return hub ~= nil and hub.change(b, what)
    end
    local function name(i)
      local hub, b, mon = now()
      if mon then return hub.on.menu(b, mon, tonumber(i) or 0) end
    end
    local function look() local hub = opts.power() return hub and hub.on and hub.on.look end
    local function playing() local l = look() return l ~= nil and l.playing() end
    exports.powerButton = { api = 1,
      shown = function()
        local ok, kind, picked, count, tera = pcall(shown)
        if ok then return kind, picked, count, tera end
      end,
      toggle = function() local ok, done = pcall(change, "toggle") return ok and done == true end,
      cycle = function() local ok, done = pcall(change, "cycle") return ok and done == true end,
      moveName = guarded(name, nil),
      host = function(fn)
        local hub = opts.power()
        if not (hub and hub.on) then return false end
        hub.on.host = type(fn) == "function" and fn or nil
        return true
      end,
      scene = guarded(playing, false),
      skip = guarded(function()
        if not playing() then return false end
        look().skip()
        return true
      end, false),
    }
  end

  local bySlug
  local function itemOf(item)
    if not bySlug then
      bySlug = {}
      for _, row in ipairs(opts.formItems) do bySlug[row.id], bySlug[row.index] = row, row end
      for _, row in ipairs(opts.trainingItems) do bySlug[row.id], bySlug[row.index] = row, row end
    end
    return bySlug[item]
  end
  exports.forms = {
    usable = guarded(function(item, mon)
      local row = itemOf(item)
      if not row or row.kind == "ball" or row.kind == "charm" then return nil end
      if row.patch or row.special or row.kind then return opts.training ~= nil and opts.training.usable(row, mon) end
      return opts.forms ~= nil and opts.forms.F.usable(mon, row.slug, { party = opts.party() }) == true
    end, nil),
    note = guarded(function(mon, short) return opts.forms and opts.forms.F.noteText(mon, short) or nil end, nil),
  }
  -- what one of this species with this personality is in a battle and once caught (its own number where nothing
  -- changes). nature: Black and White's, where the personality doesn't give it
  exports.lookOf = function(species, personality, nature)
    local facts = { pid = tonumber(personality), nature = tonumber(nature) }
    local ok, look = pcall(function() return opts.forms and opts.forms.born(species, facts) end)
    return ok and look or species
  end
  local T = opts.training
  if T then
    exports.abilities = {
      patch = guarded(function(mon) return T.patch(mon) end, false),
      hasHidden = guarded(function(mon) return T.which(mon) == "hidden" end, false),
      hasBattleBond = guarded(function(mon) return T.special(mon) ~= nil and T.which(mon) == "hidden" end, false),
      giveBattleBond = guarded(function(mon)
        if not T.special(mon) then return (T.give(mon, { ability = "battle-bond", base = "GRENINJA" })) == true end
        if T.which(mon) ~= "hidden" then T.patch(mon) end
        return true
      end, false),
    }
  end

  local types, chips, mark = {}, {}, {}
  exports.battleHud = { api = 1,
    types = guarded(function(mon)
      local hub = opts.hud()
      if not (hub and hub.on and hub.badges()) then return nil end
      types[1], types[2] = hub.typesOf(opts.battle(), mon)
      return types[1] and types or nil
    end, nil),
    mark = guarded(function(mon)
      local kind, what = opts.powers().markOf(opts.battle(), mon)
      if not LABELS[kind] then return nil end
      mark.label, mark.type = LABELS[kind], kind == "tera" and what or nil
      return mark
    end, nil),
    chips = guarded(function(mon)
      local hub = opts.hud()
      if not (hub and hub.on and hub.hints()) then return nil end
      hub.chipsOf(opts.battle(), mon, chips)
      return chips[1] and chips or nil
    end, nil),
    hint = guarded(function(mon)
      local hub = opts.hud()
      if hub and hub.on and hub.typeHint then return hub.typeHint(opts.battle(), mon) end
    end, nil),
  }
  local B = opts.boxes
  if B then
    exports.boxes = {
      count = guarded(function() return B.enabled() and B.all or B.own end, 0),
      open = guarded(function() return B.merge() end, false),
      close = guarded(function() return B.split() end, false),
    }
  end
  if opts.field then
    exports.battle = { version = 1 }
    for name, fn in pairs(opts.field) do exports.battle[name] = guarded(fn, false) end
  end
end

-- the most layers of each, as the cartridges count them
local LAYERS = { spikes = 3, toxicSpikes = 2, stealthRock = 1, stickyWeb = 1 }
local WORDS = { spikes = "Spikes were scattered all around the feet of %s!", toxicSpikes = "Poison spikes were scattered all around the feet of %s!",
  stealthRock = "Pointed stones float in the air around %s!", stickyWeb = "A sticky web spreads out on the ground around %s!" }
local WHOM = { "your team", "the opposing team" }

-- terrains: move_effects.lua's TERRAINS; extends(b, by): it holds a Terrain Extender; state(b, side): a side's own table;
-- now(b) -> the terrain's table; put(b, terrain); keys: what a side calls each hazard; web: how the web is written down;
-- none: what is left of Spikes that are gone
local function field(how)
  local F = {}
  function F.terrainOf(b) local now = how.now(b) return now and now.kind or nil end
  function F.startTerrain(b, kind, by, turns)
    local row = how.terrains[kind]
    if not row or F.terrainOf(b) == kind then return false end
    how.put(b, { kind = kind, turns = turns or by and how.extends(b, by) and 8 or 5 })
    return row.on
  end
  function F.endTerrain(b)
    local kind = F.terrainOf(b)
    if not kind then return false end
    how.put(b, nil)
    return how.terrains[kind].off
  end
  function F.setHazard(b, side, kind)
    local state, key = how.state(b, side), how.keys[kind]
    if not (state and key) then return false end
    local n = state[key] == true and 1 or state[key] or 0
    if n >= LAYERS[kind] then return false end
    state[key] = kind == "stickyWeb" and how.web or n + 1
    return WORDS[kind]:format(WHOM[side])
  end
  function F.clearHazards(b, side)
    local state, any = how.state(b, side), false
    for _, key in pairs(how.keys) do
      if state[key] and state[key] ~= 0 then state[key], any = key == "spikes" and how.none or nil, true end
    end
    return any
  end
  function F.startAuroraVeil(b, side, turns)
    local state = how.state(b, side)
    if not state or state.ndxVeil then return false end
    state.ndxVeil = turns or 5
    return VEIL
  end
  return F
end

function Exports.heartgoldField(E, terrains)
  return field({ terrains = terrains, web = 1, none = 0,
    keys = { spikes = "spikes", toxicSpikes = "toxicSpikes", stealthRock = "stealthRock", stickyWeb = "ndxWeb" },
    state = function(b, side) return b.sides[side] and b.sides[side].state end,
    now = function(b) return b.field and b.field.ndxTerrain end,
    put = function(b, terrain) b.field.ndxTerrain = terrain end,
    extends = function(_, by) return E.holds ~= nil and E.holds(by, "terrainExtender") end })
end
function Exports.blackField(K, terrains)
  return field({ terrains = terrains, web = true,
    keys = { spikes = "spikes", toxicSpikes = "toxic", stealthRock = "rocks", stickyWeb = "ndxWeb" },
    state = function(b, side) return b.sides[side] end,
    now = function(b) return b.ndxField and b.ndxField.terrain end,
    put = function(b, terrain) b.ndxField.terrain = terrain end,
    extends = function(b, by) return K.holds(b, by, "terrainExtender") end })
end

return Exports
