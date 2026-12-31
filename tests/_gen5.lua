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

-- mine and theirs: lists of { species, level, { move numbers } }, against a trainer of the Battle Subway's
-- kind (no Exp. and no prize). opts: double, roll(low, high) (else the middle one). b.said has the lines of
-- the last turn.
function H.duel(game, mine, theirs, opts)
  opts = opts or {}
  local Pick = require("src.mods.gen5.Battle")
  if not H.pick then
    H.pick = Pick.pick
    function Pick.pick(b, opponent, foe, hero, slot, ...)
      if b.plan then return foe.moves[b.plan[foe] or 1] end
      return H.pick(b, opponent, foe, hero, slot, ...)
    end
    local real = math.random
    math.random = function(low, high)
      if not H.roll then
        if low then return high and real(low, high) or real(low) end
        return real()
      end
      if not low then return 0.5 end
      if not high then low, high = 1, low end
      return H.roll(low, high)
    end
  end
  H.roll = opts.roll or function(low, high) return math.floor((low + high) / 2) end
  local data = game.battle.data
  local function team(rows)
    local out = {}
    for i, row in ipairs(rows) do
      local mon = data:mon(row[1], row[2], 20)
      mon.moves = {}
      for n, id in ipairs(row[3]) do mon.moves[n] = { id = id, pp = data:move(id).pp } end
      -- what it comes out with
      mon.item, mon.ability = row.item or mon.item, row.ability or mon.ability
      out[i] = mon
    end
    return out
  end
  local b = game.battle
  local p = H.player(game)
  p.party = team(mine)
  b.game, game.mode, b.plan = game, "battle", {}
  local rival = { id = 0, name = "N", class = 2, quotes = {}, party = team(theirs), format = opts.double and 1 or 0 }
  assert(b:begin(p, "trainer", { facilityTrainer = rival }))
  b.said = {}
  H.rest(b)
  return b
end

-- on to the next command; false when the battle hangs
function H.rest(b)
  for _ = 1, 3000 do
    if b.result or b.mode == "commands" then return true end
    if b.mode == "message" then
      if b.message ~= "" then b.said[#b.said + 1] = b.message end
      b:advance()
    elseif b.mode == "party" then
      local pick
      for i, mon in ipairs(b.p.party) do
        if not pick and mon.hp > 0 and mon ~= b.hero and not (b.allies and (mon == b.allies[1] or mon == b.allies[2])) then pick = i end
      end
      b:advance(pick)
    elseif b.mode == "ask" then b:advance(2)
    else return false end
  end
  return false
end

-- One turn: each of mine uses its move number mine[i] (on the aims[i]-th it can reach), theirs[i] theirs.
-- Returns the lines, and whether the turn came to an end.
function H.turn(b, mine, theirs, aims)
  mine, theirs = type(mine) == "table" and mine or { mine }, type(theirs) == "table" and theirs or { theirs }
  b.said, b.plan = {}, {}
  for i, foe in ipairs((b.format or 0) ~= 0 and b.enemies or { b.foe }) do b.plan[foe] = theirs[i] or 1 end
  local turn, fine = b.turn, true
  for _ = 1, 40 do
    if b.result or b.turn ~= turn then break end
    if b.mode == "commands" then
      local place = 1
      for i, mon in ipairs(b.allies or {}) do if mon == b.hero then place = i end end
      if b.asked == b.hero and b.askedTurn == turn then fine = false break end
      b.asked, b.askedTurn = b.hero, turn
      b:advance(1)
      if b.mode == "moves" then
        local slot = mine[place] or 1
        for i, move in ipairs(b.hero.moves) do
          if not b:canUse(b.hero, b.hero.moves[slot]) and b:canUse(b.hero, move) then slot = i end
        end
        b:advance(slot)
      end
      if b.mode == "target" then b:advance(b.whole and 1 or math.min(#b.picks, aims and aims[place] or 1)) end
    end
    if not H.rest(b) then fine = false break end
  end
  b.asked = nil
  local out = {}
  for n, line in ipairs(b.said) do out[n] = line:gsub("%s+", " ") end
  return table.concat(out, " | "), fine
end

-- My number i of the party comes in while the foe uses its first move. Returns the lines.
function H.swap(b, i)
  b.said, b.plan = {}, {}
  b:advance(3)
  if b.mode == "party" then b:advance(i) end
  H.rest(b)
  local out = {}
  for n, line in ipairs(b.said) do out[n] = line:gsub("%s+", " ") end
  return table.concat(out, " | ")
end

-- the battle is over
function H.over(b)
  require("src.mods.Runtime").emit("battle.ended", { battle = b, result = "win" })
end

return H
