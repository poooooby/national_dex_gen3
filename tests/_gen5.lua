-- What the Black / White tests share: a session of the engine's real loader with only this mod in it,
-- save files in memory. The game must be imported under its own folder.
local H = {}
local MOD = "mods/national_dex_gen3"

local function disk(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local body = f:read("*a")
  f:close()
  return body
end

function H.boot(GAME)
  local files = {}
  H.files = files
  local fs = {
    read = function(path) return files[path] or (path:sub(1, #MOD) == MOD and disk(path)) or nil end,
    write = function(path, body) files[path] = body; return true end,
    remove = function(path) files[path] = nil; return true end,
    createDirectory = function() return true end,
    getInfo = function(path)
      if path == "mods" or path == MOD then return { type = "directory" } end
      local body = files[path] or path:sub(1, #MOD) == MOD and disk(path)
      return body and { type = "file", size = #body } or nil
    end,
    getDirectoryItems = function(path) return path == "mods" and { "national_dex_gen3" } or {} end,
  }
  fs.load = function(path) return load(assert(fs.read(path)), "@" .. path) end
  love.filesystem = fs
  love.audio = nil
  require("src.core.GameVersion").set(GAME)
  local SaveData = require("src.core.SaveData")
  SaveData.portableFs = function() return fs end
  SaveData.persistenceFs = function() return fs end
  local Cart = require("src.import.gen5.Cart")
  function H.cart()
    return Cart.new(function(path) return assert(disk(GAME .. "/" .. Cart.fileFor(path)), path) end, GAME)
  end
  function H.session(modded)
    local game = require("src.core.Game5").new(GAME)
    game:init(H.cart(), { blackMusicVol = 0, blackSfxVol = 0 })
    if modded and not game.mods then require("src.mods.DSHost").start(game, GAME) end
    return game
  end
  function H.close(game)
    if not game.mods then return end
    require("src.mods.Runtime").emit("session.ending", { game = game })
    require("src.mods.DSHost").close(game)
  end
  -- a player far enough to save, with nobody in the party
  function H.player(game)
    local p = require("src.core.game5.Profile").new(GAME)
    game.player, game.battle.p = p, p
    p.name, p.gender, p.trainerId, p.secretId, p.stage, p.starter = "Hilda", "girl", 12345, 54321, 5, 495
    p.returnPoint, p.vars = 3, { [0x4081] = 2, [0x4085] = 1, [0x4078] = 1, [0x4079] = 1, [0x407c] = 1 }
    p.map, p.x, p.y, p.dir = "town", 772, 736, "down"
    p.services = { visited = {}, claimed = {}, objects = {}, care = {} }
    p.nationalDex, p.party = true, {}
    return p
  end
end

return H
