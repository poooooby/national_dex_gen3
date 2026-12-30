-- HeartGold and SoulSilver (beta), on mod API 3. main.lua hands over here before anything of the
-- other games loads; none of it runs on a DS game. DEVELOPMENT.md "HeartGold and SoulSilver".
return function(mod, loadSibling)
  local Species = loadSibling(mod, "src/gen4/species.lua")
  local Saves = loadSibling(mod, "src/gen4/saves.lua")
  local Looks = loadSibling(mod, "src/gen4/looks.lua")
  local CryArt = loadSibling(mod, "src/cry_art.lua")
  local game = mod.game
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
      registry = Species.install({ cart = game.cart,
        read = function(path) return loadSibling(mod, path) end,
        message = function(bank, line) return Rules.message(game.cart, bank, line) end })
      local close = Saves.install(Saves.new(registry), require)
      mod.events:on("session.ending", close)
      Looks.words(game.cart, registry)
      local pack = CryArt and CryArt.pack(mod, function(path) return loadSibling(mod, path) end)
      mod.events:on("session.ending", Looks.install(registry, pack, require, mod.log))
    end)
    if not ok then
      mod.log:error("the Gen 4 beta could not add its species: %s", tostring(err))
      return
    end
    mod.log:info("Gen 4 beta: %d species", registry.count)
  end)
end
