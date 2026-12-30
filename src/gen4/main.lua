-- HeartGold and SoulSilver (beta), on mod API 3. main.lua hands over here before anything of the
-- other games loads; none of it runs on a DS game. DEVELOPMENT.md "HeartGold and SoulSilver".
return function(mod, loadSibling)
  local Species = loadSibling(mod, "src/gen4/species.lua")
  local Saves = loadSibling(mod, "src/gen4/saves.lua")
  local Looks = loadSibling(mod, "src/gen4/looks.lua")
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
  -- without safe saves there are no new species: the seams come first
  local okSaves, Rules = pcall(function()
    require("src.core.game4.Profile")
    require("src.core.game4.SaveCheck")
    return require("src.core.game4.battle.Rules")
  end)
  if not okSaves then
    mod.log:error("the Gen 4 beta needs a newer engine: %s", tostring(Rules))
    return
  end
  mod.events:on("mods.loaded", function()
    local registry
    local ok, err = pcall(function()
      registry = Species.install({ cart = game.cart, modern = on("modern_moves"),
        read = function(path) return loadSibling(mod, path) end,
        message = function(bank, line) return Rules.message(game.cart, bank, line) end })
      local close = Saves.install(Saves.new(registry), require)
      mod.events:on("session.ending", close)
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
    mod.log:info("Gen 4 beta: %d species", registry.count)
  end)
end
