-- WoobleDex on mod API 3, on Red to Emerald.
--
-- The mod object is the engine's own API 3 one, and its portable services are used wherever they can
-- carry the job: worlds, saves, options, screens, most registries, and every event and hook that is
-- not named here. The four lists below are what they can't carry; each entry is a gap in the portable
-- API, so when the engine closes one, take its name out and run the whole suite.
--
--   LIVE       A portable payload holds copies of Pokemon, battlers and moves. Our abilities, items,
--              forms and power-ups run ON the live ones: they keep battle state on them, compare them
--              and change types and stats the portable record has no field for.
--   EVERY_FRAME  The portable boundary builds its converters on each call. These run every frame and
--              carry no record, so there is nothing to convert.
--   RECORDS    Portable species, moves and items have no field for a fixed save slot (gen3Species), a
--              form's base, a move's target and flags, or a held item's effect. Slots are in players'
--              saves and may never move. The rest refuse fields the games read but the engine's schema
--              doesn't list: Red's move effect steps (afterDamage, chooseDamage, gate ...) and most
--              rulesets switches, Gold's item_effects.action, balls.specialty, a sprite's frame size
--              and anchor.
--
--   WORLD      The portable spawnNpc waits until the player stands still. Our machines go in while a
--              door is still fading, or they would pop into view, on a tile the player may be on.
--
-- A portable write the game can't represent answers `nil, reason` and raises nothing, so every
-- refusal is logged here: content must never go missing without a word.
--
-- HeartGold and SoulSilver use the mod object as it is (src/gen4/main.lua).
-- Reaching the registries needs the loader itself, which `mod.game` answers from; needs
-- engine_internals, which the mod has.
local Api3 = {}

local function set(names)
  local out = {}
  for name in names:gmatch("%S+") do out[name] = true end
  return out
end

Api3.LIVE = set([[
  mods.loaded
  battle.started battle.turn_started battle.turn_ended battle.move_used battle.damage_dealt
  battle.fainted battle.ball_thrown battle.battler_switched battle.status_inflicted
  pokemon.caught pokemon.evolved pokemon.level_up pokemon.move_learned pokemon.received
  egg.hatched trade.completed happiness.changed
  battle.damage battle.crit battle.accuracy battle.turn_order battle.run battle.charge_required
  battle.exp_award exp.gain evolution.check encounter.roll breeding.compatibility
  pokemon.sprite item.use ui.party.submenu
]])
Api3.EVERY_FRAME = set("input.step input.pointer input.wheel render.hud battle.overlay")
Api3.RECORDS = set("pokemon moves items move_effects item_effects balls sprites rulesets")
Api3.WORLD = set("spawnNpc")

-- a portable registry whose refusals are logged
function Api3.loud(handle, name, log)
  local out = setmetatable({}, { __index = handle })
  for _, verb in ipairs({ "register", "override", "patch", "remove" }) do
    if handle[verb] then
      out[verb] = function(_, id, value)
        local result, reason = handle[verb](handle, id, value)
        if result == nil and reason ~= nil then
          log:warn("%s %s %s: %s", name, verb, tostring(id), tostring(reason))
        end
        return result, reason
      end
    end
  end
  return out
end

-- the live loader, or nil and why
function Api3.loader(mod, require)
  local ok, Loader = pcall(require, "src.mods.Loader")
  if not ok or type(Loader) ~= "table" then return nil, "no loader module" end
  local original = Loader._game
  if type(original) ~= "function" then return nil, "the loader has no _game" end
  local found
  Loader._game = function(self)
    found = self
    return original(self)
  end
  pcall(function() return mod.game end)
  Loader._game = original
  if type(found) ~= "table" then return nil, "the loader did not answer" end
  return found
end

-- the mod object with the lists above served by the engine's own buses and registries, or nil and
-- why; a mod that is not API 3 gets its own back
function Api3.new(mod, require)
  if (tonumber(mod.manifest and mod.manifest.api) or 1) < 3 then return mod end
  local loader, why = Api3.loader(mod, require)
  if not loader then return nil, why end
  local record = type(loader.mods) == "table" and loader.mods[mod.id]
  if not (record and loader.events and loader.hooks and type(loader.content) == "table"
      and type(loader._contentApi) == "function") then
    return nil, "the loader has changed"
  end
  local id = mod.id
  local function raw(name) return Api3.LIVE[name] or Api3.EVERY_FRAME[name] end
  local function subscribe(verb)
    return function(_, name, fn, priority)
      if raw(name) then return loader.events[verb](loader.events, name, fn, priority, id) end
      return mod.events[verb](mod.events, name, fn, priority)
    end
  end
  local own = {
    events = {
      on = subscribe("on"), once = subscribe("once"),
      emit = function(_, name, payload) return mod.events:emit(name, payload) end,
    },
    hooks = { wrap = function(_, name, fn, priority)
      if raw(name) then return loader.hooks:wrap(name, fn, priority, id) end
      return mod.hooks:wrap(name, fn, priority)
    end },
    content = setmetatable({}, { __index = function(t, name)
      local handle, native = mod.content[name], loader.content[name]
      -- (a registry the portable service doesn't offer on this game reads as empty: Gold's cries)
      if native and (Api3.RECORDS[name] or handle and handle.available == false) then
        handle = loader:_contentApi(record, native)
      elseif handle then
        handle = Api3.loud(handle, name, mod.log)
      end
      rawset(t, name, handle)
      return handle
    end }),
  }
  -- (the engine's own world, made for the game that is running when it is asked)
  own.world = setmetatable({}, { __index = function(t, name)
    local method = mod.world[name]
    if Api3.WORLD[name] then
      method = function(_, ...)
        local game = mod.game
        local path = loader.apiModule("world", loader.generation, loader.version)
        if not (game and path) then return nil, "no overworld" end
        local world = require(path).new(game, id)
        return world[name](world, ...)
      end
    end
    rawset(t, name, method)
    return method
  end })
  return setmetatable({}, {
    __index = function(_, key)
      local value = own[key]
      if value ~= nil then return value end
      return mod[key]
    end,
    -- `exports` and the like land on the engine's object
    __newindex = function(_, key, value) mod[key] = value end,
  })
end

return Api3
