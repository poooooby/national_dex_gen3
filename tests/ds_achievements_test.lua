-- Standalone: luajit mods/national_dex_gen3/tests/ds_achievements_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- WoobleDex's achievements on the DS games, against a stand-in for Recomp Achievements (which doesn't run on
-- them): what is registered, and that the counts follow the save's Pokédex.
package.path = "./?.lua;./?/init.lua;" .. package.path
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
love = FIVE and setmetatable({}, { __index = require("tests.love_stub") }) or love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/" .. (FIVE and "_gen5.lua" or "_gen4.lua"))
H.boot(GAME)

local OTHER = "mods/recomp_achievements"
local fs, files = love.filesystem, {
  [OTHER .. "/manifest.json"] = '{"id":"recomp_achievements","name":"Stand-in","version":"1.0.0","api":3,"entry":"main.lua",'
    .. '"priority":1,"game_version":">=0.0.1","games":["gen4","gen5"]}',
  [OTHER .. "/main.lua"] = [[return function(mod)
    local list, goals, asked = {}, {}, {}
    mod.exports.apiVersion, mod.exports.goals, mod.exports.asked = "1.2.0", goals, asked
    mod.exports.connect = function()
      local handle = {}
      function handle:register(def) goals[def.id] = def.goal return true end
      function handle:setProgress(id, n) asked[id] = n return true end
      return handle
    end
  end]] }
local read, info, items = fs.read, fs.getInfo, fs.getDirectoryItems
fs.read = function(path) return files[path] or read(path) end
fs.getInfo = function(path)
  if path == OTHER then return { type = "directory" } end
  return files[path] and { type = "file", size = #files[path] } or info(path)
end
fs.getDirectoryItems = function(path)
  local out = items(path)
  if path == "mods" then out[#out + 1] = "recomp_achievements" end
  return out
end

local game = H.session(true)
T.eq(#game.mods.errors, 0, "both mods load (" .. tostring(game.mods.errors[1]) .. ")")
local ach, own = game.mods.exports.recomp_achievements, game.mods.exports.national_dex_gen3
local goals, asked = ach.goals, ach.asked
local n = 0
for _ in pairs(goals) do n = n + 1 end
T.eq(n, 33, "33 of the 34")
T.eq(goals.family_rotom, nil, "Rotom's forms are the cartridge's: its Pokédex doesn't tell them apart")
T.eq(goals.dex_complete .. " " .. goals.gen_5 .. " " .. goals.regional_all .. " " .. goals.family_lycanroc, "1025 156 57 3", "the goals of the other games")
T.check(goals.dex_master > 1025 + 57 and goals.dex_master < 1153, "every form that can be told apart (" .. goals.dex_master .. ")")

local key = require(FIVE and "src.core.game5.Species" or "src.core.game4.Species").key
local Runtime = require("src.mods.Runtime")
local p = { party = {}, caught = {}, seen = {} }
game.player = p
local function catch(...)
  for _, slot in ipairs({ ... }) do p.caught[key(slot)], p.seen[key(slot)] = true, true end
  Runtime.emit("pokemon.caught", {})
end
Runtime.emit("save.loaded", { save = p })
T.eq(asked.dex_complete, 0, "a new save starts at 0")
catch(1, 152, own.slotOf("ROWLET"), own.slotOf("VULPIX_ALOLA"))
p.seen[key(4)] = true
Runtime.emit("battle.ended", {})
T.eq(asked.dex_complete .. " " .. asked.dex_seen .. " " .. asked.starters, "4 5 3", "four species (Alolan Vulpix is a Vulpix), a fifth seen")
T.eq(asked.regional_alola .. " " .. asked.dex_master, "1 5", "and a form")
catch(own.slotOf("GECQUA"))
T.eq(asked.gen10_starter, 1, "the secret one")
T.finish("national_dex_gen3 " .. GAME .. " achievements")
