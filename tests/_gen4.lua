-- What the HeartGold / SoulSilver tests share: a session of the engine's real loader with only this
-- mod in it (save files in memory), and battles that can be played turn by turn.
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
  require("src.core.GameVersion").set(GAME)
  local SaveData = require("src.core.SaveData")
  SaveData.portableFs = function() return fs end
  SaveData.persistenceFs = function() return fs end
  local Cart = require("src.import.gen4.Cart")
  local world = { canStand = function() return true end, setPlayer = function() end,
    resetObjects = function() end, restore = function() end }
  function H.session(modded)
    local game = { version = GAME, world = world,
      cart = Cart.new(function(path) return assert(disk(GAME .. "/" .. Cart.fileFor(path)), path) end, GAME) }
    world.cart = game.cart
    if modded then require("src.mods.DSHost").start(game, GAME) end
    return game
  end
  function H.close(game)
    require("src.mods.Runtime").emit("session.ending", { game = game })
    require("src.mods.DSHost").close(game)
  end
end

local function record(row)
  return { species = row[1], level = row[2], moves = row[3], pid = 7, ability = 0, ivs = { 20, 20, 20, 20, 20, 20 },
    ot = "Ethan", otId = 12345 }
end
local function player(cart, party)
  local p = { name = "Ethan", trainerId = 12345, sprite = 0, map = 402, money = 1000, party = party, box = {}, seen = {},
    caught = {}, flags = {}, vars = {}, settings = { 1, 1, 1 }, inventory = {}, badges = 8, badgeSet = {} }
  for i = 0, 7 do p.badgeSet[tostring(i)] = true end
  require("src.core.game4.battle.Roster").prepare(cart, p)
  return p
end

-- mine and theirs: lists of { species, level, { move numbers } }. A trainer battle, one against one;
-- opts.random(n), or the middle roll. b.said has every line since the last turn began.
function H.duel(cart, mine, theirs, opts)
  opts = opts or {}
  local Battle, Rules = require("src.core.game4.battle.Battle"), require("src.core.game4.battle.Rules")
  local party = {}
  for i, row in ipairs(mine) do party[i] = record(row) end
  local b = Battle.trainer(cart, player(cart, party), opts.double and 10 or 5, function() end)
  local list = {}
  for i, row in ipairs(theirs) do
    list[i] = Rules.mon(cart, row[1], row[2], nil, row[3], 20)
    list[i].gender = 0
  end
  b.trainer.party, b.trainer.flags, b.trainer.items = list, 0, {}
  b.random = opts.random or function(n) return math.ceil(n / 2) end
  b:put(2, 1, list[1], 1)
  if b.double then b:put(2, 2, list[2], 2) end
  b.said = {}
  local display, finish = b._display, b._finish
  b._display = function(self, words, ...) self.said[#self.said + 1] = words return display(self, words, ...) end
  b._finish = function(self, result, words, again)
    if not again then self.said[#self.said + 1] = words end
    return finish(self, result, words, again)
  end
  H.rest(b)
  return b
end

-- on to the next choice; false when the battle hangs
function H.rest(b)
  for _ = 1, 600 do
    if b.phase == "choose" and not b.panel or b.phase == "done" or b.phase == "result" then return true end
    if b.phase == "choose" and b.panel then
      -- somebody has to come in: the first one that can
      for i = 1, #b.player.party do if b:switch(i, true) then break end end
    else
      if b.levelWindow then b:keypressed("z") end
      b:_advance()
    end
  end
  return false
end

-- One turn: mine uses its move number i, the foe its number j (or what it likes). Returns the lines.
function H.turn(b, i, j)
  b.said = {}
  if j then
    b._decide = function(_, mon) return { user = mon, move = mon.moves[j] } end
  else b._decide = nil end
  b:_act(b.ally.volatile.rolling and b.ally.volatile.rolling.move or b.ally.moves[i], b.foe)
  local ended = H.rest(b)
  local out = {}
  for n, line in ipairs(b.said) do out[n] = tostring(line):gsub("%s+", " ") end
  return table.concat(out, " | "), ended
end

-- My number i of the party comes in while the foe uses its first move. Returns the lines.
function H.swap(b, i)
  b.said = {}
  b._decide = function(_, mon) return { user = mon, move = mon.moves[1] } end
  b:switch(i)
  H.rest(b)
  local out = {}
  for n, line in ipairs(b.said) do out[n] = tostring(line):gsub("%s+", " ") end
  return table.concat(out, " | ")
end

-- the battle is over
function H.over(b, game)
  if b._save then b:_save() end
  game.player = b.player
  require("src.mods.Runtime").emit("battle.ended", { battle = b, result = "win" })
end

-- The same in a double battle: what my two do and what theirs do, by move number.
function H.both(b, mine, theirs, aims)
  b.said = {}
  b._decide = function(self, mon)
    local _, slot = self:position(mon)
    return { user = mon, move = mon.moves[theirs[slot] or 1] }
  end
  for slot = 1, 2 do
    if b.phase ~= "choose" or b.commandSlot ~= slot then
      if slot == 1 and b.commandSlot == 2 then slot = 2 else break end
    end
    local mon = b.ally
    b:_act(mon.volatile.rolling and mon.volatile.rolling.move or mon.moves[mine[slot]], aims and aims[slot] or b.foes[1])
    if b.phase == "choose" and b.commandSlot ~= 2 then break end
  end
  local ended = H.rest(b)
  local out = {}
  for n, line in ipairs(b.said) do out[n] = tostring(line):gsub("%s+", " ") end
  return table.concat(out, " | "), ended
end

return H
