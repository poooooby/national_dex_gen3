-- HeartGold and SoulSilver (beta), on mod API 3. main.lua hands over here before anything of the
-- other games loads; none of it runs on a DS game. DEVELOPMENT.md "HeartGold and SoulSilver".
-- the types by the cartridge's numbers; 9 is its "???"
local TYPES = { [0] = "NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL",
  [10] = "FIRE", [11] = "WATER", [12] = "GRASS", [13] = "ELECTRIC", [14] = "PSYCHIC", [15] = "ICE", [16] = "DRAGON",
  [17] = "DARK" }
return function(mod, loadSibling)
  local Species = loadSibling(mod, "src/gen4/species.lua")
  local Saves = loadSibling(mod, "src/gen4/saves.lua")
  local Moves, MoveEffects = loadSibling(mod, "src/gen4/moves.lua"), loadSibling(mod, "src/gen4/move_effects.lua")
  local BattleRules = loadSibling(mod, "src/gen4/battle_rules.lua")
  local Looks = loadSibling(mod, "src/gen4/looks.lua")
  local Api = loadSibling(mod, "src/api.lua")
  local BattleUi = loadSibling(mod, "src/gen4/battle_ui.lua")
  local Badges, Hints = loadSibling(mod, "src/type_badges.lua"), loadSibling(mod, "src/stat_hints.lua")
  local CryArt = loadSibling(mod, "src/cry_art.lua")
  local game = mod.game
  -- the options that do something here; the DS games set them in the launcher only
  local WORKING = { modern_moves = true, type_badges = true, stat_hints = true }
  local rows = {}
  for _, row in ipairs(loadSibling(mod, "options.lua") or {}) do
    if WORKING[row.key] then rows[#rows + 1] = row end
  end
  pcall(function() mod.options:define(rows) end)
  local function on(key) return mod.options:get(key) ~= false end
  if not (Species and Saves and Looks and game and game.cart) then
    mod.log:error("the Gen 4 beta could not start")
    return
  end
  local okEngine, Rules, Ids, Machines = pcall(function()
    -- the engine that takes them, 0.4.27
    if not require("src.core.game4.Species").FIRST then error("it takes no new species", 0) end
    return require("src.core.game4.battle.Rules"), require("src.mods.gen4.Ids"), require("src.core.game4.Machines")
  end)
  if not okEngine then
    mod.log:error("the Gen 4 beta needs a newer engine: %s", tostring(Rules))
    return
  end
  -- Now, not once every mod is loaded: a mod that loads after this one finds them in the registry.
  local registry
  local function read(path) return loadSibling(mod, path) end
  local font = require("src.core.game4.Font").new(game.cart, 1)
  local function wrap(text, width) return font:wrap(text, width) end
  -- the moves first: the species' learnsets name them
  local okMoves, movesErr = pcall(function()
    local types = {}
    for n, name in pairs(TYPES) do types[name] = n end
    local engine = BattleRules.engine(require, function(id) return registry and registry.byId[id] and registry.byId[id].slot end,
      types.FAIRY or types.NORMAL)
    local moves = Moves.install({ cart = game.cart, ids = Ids.of(game.cart), moves = mod.content.moves, read = read,
      log = mod.log, wrap = wrap, types = types, engine = engine, Effects = MoveEffects })
    mod.events:on("session.ending", BattleRules.install(engine, moves.on))
    mod.log:info("Gen 4 beta: %d moves", #moves.list)
  end)
  if not okMoves then mod.log:error("the Gen 4 beta could not add its moves: %s", tostring(movesErr)) end
  local ok, err = pcall(function()
    registry = Species.install({ cart = game.cart, ids = Ids.of(game.cart), machines = Machines,
      pokemon = mod.content.pokemon, modern = on("modern_moves"), log = mod.log,
      read = read, wrap = wrap,
      message = function(bank, line) return Rules.message(game.cart, bank, line) end })
    mod.events:on("save.loading", function(ev) Saves.migrate(ev.raw, registry) end)
    Looks.words(game.cart, registry)
    local pack = CryArt and CryArt.pack(mod, function(path) return loadSibling(mod, path) end)
    mod.events:on("session.ending", Looks.install(registry, pack, require, mod.log))
  end)
  -- on its own: a battle screen that changed must not take the species with it
  local badges, hints = on("type_badges"), on("stat_hints")
  local okUi, uiErr = pcall(function()
    mod.events:on("session.ending", BattleUi.install({ Badges = Badges, Hints = Hints, require = require,
      badges = function() return badges end, hints = function() return hints end }))
  end)
  if not okUi then mod.log:warn("Gen 4 beta: no type badges or Stat Hints: %s", tostring(uiErr)) end
  if not ok then
    mod.log:error("the Gen 4 beta could not add its species: %s", tostring(err))
    return
  end
  if Api then
    Api(mod, { species = Species.records(registry, registry.sorted),
      forms = Species.records(registry, registry.forms), bridges = {} })
    -- the calls that have nothing behind them here (a caller tests by presence)
    local KEEP = { apiVersion = true, isActive = true, provider = true, listSpecies = true, slotOf = true,
      idOfSlot = true, baseDexOf = true, listForms = true, formsOf = true, evolutionsOf = true }
    for name in pairs(mod.exports) do if not KEEP[name] then mod.exports[name] = nil end end
    mod.exports.generation = function() return 4 end
  end
  mod.log:info("Gen 4 beta: %d species, %d forms", #registry.sorted, #registry.forms)
end
