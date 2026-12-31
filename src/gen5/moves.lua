-- The newer moves on Black and White. The engine's moves registry takes changes there, but no new ones,
-- so this gives it what it has for HeartGold: `moves:register(id, { base, index, ... })`, where index is
-- the move's National number. An engine that can do it itself is left alone.
--
-- Every wrap is on a public function, lies on a process-wide hub, and does nothing without a session of
-- ours. The engine refuses a save with a move past its last one, so none is ever written into its own
-- fields: while it writes, a Pokemon's go to `mon.ndxMoves`. A save made with them opens without the mod,
-- with Tackle for a Pokemon that knew nothing else, and has them back with it.
--
-- What a move does is move_effects.lua's; most of it is in the 36 bytes this game has for each move.
local Moves = {}
local floor = math.floor

Moves.LAST, Moves.MAX = 559, 4095
local RECORDS, DESCRIPTIONS, NAMES, USED = "a/0/2/1", 202, 203, 13
local STAND_IN = 33 -- Tackle
local TEXT_WIDTH, TEXT_ROWS, NAME_WIDTH = 216, 3, 80

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- ------- the save
-- The moves the engine knows, and ours with the place each has.
local function split(hub, list)
  local kept, ours = {}, nil
  for place, move in ipairs(list) do
    if type(move) == "table" and hub.added[move.id] then
      ours = ours or {}
      ours[#ours + 1] = { place = place, id = move.id, pp = move.pp, ppUps = move.ppUps }
    else kept[#kept + 1] = move end
  end
  return kept, ours
end

-- the Hall of Fame keeps the numbers alone, and nothing but its own fields
local function fameKey(mon) return table.concat({ mon.id, mon.level, mon.pid or 0 }, ":") end

-- Puts our moves where the engine's own checks don't look. Returns what puts them back.
function Moves.park(hub, p)
  -- never written without them: the engine would call that save damaged
  local own = p.modData
  local data = type(own) == "table" and own or {}
  p.modData = data
  local bucket = data[hub.owner]
  if type(bucket) ~= "table" then bucket = {}; data[hub.owner] = bucket end
  local before, undo, fame = bucket.fame, {}, {}
  for key, list in pairs(type(before) == "table" and before or {}) do fame[key] = list end
  hub.eachMon(p, function(mon)
    local list = mon.moves
    if type(list[1]) == "number" then
      local own, clean = false, {}
      for i, id in ipairs(list) do
        own = own or hub.added[id] ~= nil
        clean[i] = hub.added[id] or id
      end
      if not own then return end
      fame[fameKey(mon)] = { unpack(list) }
      mon.moves = clean
      undo[#undo + 1] = function() mon.moves = list end
      return
    end
    local kept, ours = split(hub, list)
    if not ours then return end
    if #kept == 0 then
      kept[1], ours.alone = { id = STAND_IN, pp = hub.pp(STAND_IN) }, true
    end
    mon.moves, mon.ndxMoves = kept, ours
    undo[#undo + 1] = function() mon.moves, mon.ndxMoves = list, nil end
  end)
  bucket.fame = next(fame) and fame or nil
  return function()
    for _, back in ipairs(undo) do back() end
    bucket.fame = before
    p.modData = own
  end
end

-- After a save was read: the ones this session knows are back in their places.
function Moves.unpark(hub, p)
  local bucket = type(p.modData) == "table" and p.modData[hub.owner]
  local fame = type(bucket) == "table" and type(bucket.fame) == "table" and bucket.fame or {}
  hub.eachMon(p, function(mon)
    if type(mon.moves[1]) == "number" then
      local list = fame[fameKey(mon)]
      if type(list) == "table" then
        for _, id in ipairs(list) do if type(id) ~= "number" or id > Moves.LAST and not hub.added[id] then return end end
        mon.moves, fame[fameKey(mon)] = { unpack(list) }, nil
      end
      return
    end
    local ours = mon.ndxMoves
    if type(ours) ~= "table" then return end
    local list, rest, known = mon.moves, {}, {}
    if ours.alone and hub.added[ours[1] and ours[1].id] and #list > 0 and list[1].id == STAND_IN then table.remove(list, 1) end
    for _, move in ipairs(list) do known[move.id] = true end
    for _, row in ipairs(ours) do
      if not hub.added[row.id] then rest[#rest + 1] = row
      -- taught others while the mod was off: those stay, and ours fill what is left
      elseif #list < 4 and not known[row.id] then
        local ups = type(row.ppUps) == "number" and math.max(1, math.min(3, floor(row.ppUps))) or nil
        local move = { id = row.id, ppUps = ups }
        move.pp = math.max(0, math.min(hub.pp(row.id, ups), floor(tonumber(row.pp) or 0)))
        table.insert(list, math.max(1, math.min(row.place or 4, #list + 1)), move)
      end
    end
    if #list == 0 then list[1] = { id = STAND_IN, pp = hub.pp(STAND_IN) } end
    mon.ndxMoves = #rest > 0 and rest or nil
  end)
  if type(bucket) == "table" and not next(fame) then bucket.fame = nil end
end

local function install(require, hub)
  local Content, DSContent = require("src.mods.gen5.Content"), require("src.mods.DSContent")
  local Merge = require("src.mods.Merge")
  local Species, Records = require("src.core.game5.Species"), require("src.world.game5.Records")
  local Persistence, Data = require("src.core.game5.Persistence"), require("src.core.game5.battle.Data")
  local Progression, DSHooks = require("src.core.game5.Progression"), require("src.mods.DSHooks")
  hub.added, hub.names, hub.numbers = {}, {}, {}

  -- ------- the registry
  hub.codec = {}
  function hub.codec.add(ctx, id, value)
    local base, number = ctx:number("move", value.base), value.index
    DSContent.whole(number, Moves.LAST + 1, Moves.MAX, "index")
    DSContent.expect(not hub.added[base], "base must be a move of the cartridge")
    DSContent.expect(not hub.added[number], "index " .. number .. " belongs to " .. tostring(hub.names[number]))
    hub.added[number], hub.names[number], hub.numbers[id] = base, id, number
    -- how it looks and sounds is the base's
    local cart = ctx.game.cart
    cart.words = cart.words or {}
    cart.words.moveAnims = cart.words.moveAnims or {}
    cart.words.moveAnims[number] = base
    local out = Merge.deepCopy(value)
    out.base, out.index = nil, nil
    return out
  end
  function hub.codec.drop(ctx, id, kept)
    for number, name in pairs(hub.names) do
      if name == id or kept and not kept[name] then
        hub.added[number], hub.names[number], hub.numbers[name] = nil, nil, nil
        if ctx.records.moves then ctx.records.moves[name] = nil end
      end
    end
  end
  function hub.codec.ids(ctx)
    local out, more = {}, {}
    for number = 1, Moves.LAST do out[number] = ctx:id("move", number) end
    for number in pairs(hub.added) do more[#more + 1] = number end
    table.sort(more)
    for _, number in ipairs(more) do out[#out + 1] = hub.names[number] end
    return out
  end
  local write = Content.moves.write.name
  function Content.moves.write.name(ctx, number, value, ...)
    write(ctx, number, value, ...)
    if not hub.added[number] then return end
    -- "Tepig used Pound!", the wild one's and the foe's, with the name changed
    local text = ctx.game.text
    local name = text:get(NAMES, STAND_IN)
    for who = 0, 2 do
      local line = text:get(USED, 3 * STAND_IN + who)
      local at, last = line:find(name, 1, true)
      if at then ctx:word(USED, 3 * number + who, line:sub(1, at - 1) .. value .. line:sub(last + 1)) end
    end
  end

  -- ------- its number, name and files
  wrap(Records, "lookup", function(original)
    return function(game, kind, number)
      local id = kind == "move" and hub.names[number]
      if id then return id, game.text:get(NAMES, number) end
      return original(game, kind, number)
    end
  end)
  wrap(Records, "name", function(original)
    return function(game, kind, number) return kind == "move" and hub.names[number] or original(game, kind, number) end
  end)
  wrap(Records, "number", function(original)
    return function(game, kind, id) return kind == "move" and hub.numbers[id] or original(game, kind, id) end
  end)
  wrap(Species, "member", function(original)
    return function(path, index) return path == RECORDS and hub.added[index] or original(path, index) end
  end)
  wrap(Species, "line", function(original)
    return function(bank, index)
      if bank == NAMES or bank == DESCRIPTIONS then return hub.added[index] or original(bank, index) end
      if bank == USED and hub.added[floor(index / 3)] then return 3 * hub.added[floor(index / 3)] + index % 3 end
      return original(bank, index)
    end
  end)

  -- ------- learning one, and the checks of a team
  wrap(Progression, "learn", function(original)
    return function(data, mon, id, slot)
      if not hub.added[id] then return original(data, mon, id, slot) end
      for _, move in ipairs(mon.moves) do
        if move.id == id then return false, "Already knows this move." end
      end
      if #mon.moves < 4 then slot = #mon.moves + 1
      elseif not mon.moves[slot] then return false, "Choose a move to forget."
      elseif Progression.hidden(data, mon.moves[slot].id) then return false, "HM moves can't be forgotten here." end
      mon.moves[slot] = { id = id, pp = data:move(id).pp }
      DSHooks.learned(data.game, mon, id)
      return true, "Learned " .. data:move(id).name .. "!"
    end
  end)
  wrap(Data, "valid", function(original)
    return function(self, mon)
      local list = type(mon) == "table" and next(hub.added) and mon.moves
      if type(list) ~= "table" or #list > 4 then return original(self, mon) end
      local kept, ours = split(hub, list)
      if not ours then return original(self, mon) end
      local known = {}
      for _, move in ipairs(ours) do
        local ups, pp = move.ppUps, move.pp
        if known[move.id] or ups ~= nil and ups ~= 1 and ups ~= 2 and ups ~= 3
          or type(pp) ~= "number" or pp % 1 ~= 0 or pp < 0 or pp > self:pp(move) then return false end
        known[move.id] = true
      end
      if #kept == 0 then kept[1] = { id = STAND_IN, pp = 0 } end
      mon.moves = kept
      local ok, valid = pcall(original, self, mon)
      mon.moves = list
      if not ok then error(valid, 0) end
      return valid
    end
  end)
  wrap(Persistence, "write", function(original)
    return function(g, ...)
      if not (hub.owner and next(hub.added) and g.player) then return original(g, ...) end
      local back = Moves.park(hub, g.player)
      local ok, saved, reason = pcall(original, g, ...)
      back()
      if not ok then error(saved, 0) end
      return saved, reason
    end
  end)
end

-- Before anything is registered. opts: owner (this mod's id), game, events, require, eachMon (items.lua's).
-- Returns the hub and a function that ends it, or nil where the engine takes new moves by itself.
function Moves.open(opts)
  local require = opts.require
  local codec = require("src.mods.gen5.Content").moves
  local hub = codec.__ndxMoves
  if not hub then
    if codec.add then return nil end
    hub = {}
    install(require, hub)
    codec.__ndxMoves = hub
  end
  local data = opts.game.battle.data
  hub.added, hub.names, hub.numbers, hub.owner, hub.eachMon = {}, {}, {}, opts.owner, opts.eachMon
  function hub.pp(id, ups) return data:pp({ id = id, ppUps = ups }) end
  codec.add, codec.drop, codec.ids = hub.codec.add, hub.codec.drop, hub.codec.ids
  opts.events:on("save.loaded", function()
    if hub.owner == opts.owner and opts.game.player then Moves.unpark(hub, opts.game.player) end
  end)
  return hub, function()
    if hub.owner ~= opts.owner then return end
    codec.add, codec.drop, codec.ids = nil, nil, nil
    hub.added, hub.names, hub.numbers, hub.owner, hub.eachMon, hub.pp = {}, {}, {}, nil, nil, nil
  end
end

-- ------- the records
local TARGET = { ["selected-pokemon"] = 0, ["specific-move"] = 13, ["random-opponent"] = 9, ["all-opponents"] = 5,
  ["all-other-pokemon"] = 4, ally = 2 }
Moves.TARGET = TARGET
local CLASS = { physical = 1, special = 2, status = 0 }
local STAT = { attack = 1, defense = 2, specialAttack = 3, specialDefense = 4, speed = 5, accuracy = 6, evasion = 7 }
local STATS = { "attack", "defense", "specialAttack", "specialDefense", "speed", "accuracy", "evasion" }
Moves.STAT, Moves.STATS = STAT, STATS
-- number, how long it lasts (its kind, least and most turns)
local AILMENT = { PARALYSIS = { 1, 1, 0, 0 }, SLEEP = { 2, 2, 2, 4 }, FREEZE = { 3, 1, 0, 0 }, BURN = { 4, 1, 0, 0 },
  POISON = { 5, 1, 0, 0 }, TOXIC = { 5, 1, 15, 15 }, CONFUSION = { 6, 2, 2, 5 }, TRAP = { 8, 4, 5, 6 } }
-- the bits of the last four bytes that say something here
local FLAGS = { contact = 1, charge = 2, recharge = 4, protect = 8, reflectable = 16, snatch = 32, mirror = 64, punch = 128,
  sound = 256, gravity = 512, defrost = 1024, distance = 2048, heal = 4096 }

-- The 36 bytes of a move. m: kind, category, power, accuracy, pp, priority, effect, target, f (move_facts.lua's).
function Moves.record(m)
  local f, b = m.f, {}
  for i = 0, 35 do b[i] = 0 end
  local function put16(at, n) b[at], b[at + 1] = n % 256, floor(n / 256) % 256 end
  local changes = m.category == 0 and f.user or f.target
  local ailment = AILMENT[f.ailment or ""]
  b[0], b[2], b[3], b[5] = m.kind, m.category, m.power, m.pp
  b[1] = ailment and (m.category == 0 and 1 or 4) or changes and (m.category == 0 and 2 or 6) or (f.drain or 0) > 0 and 8 or 0
  b[4], b[6] = m.accuracy == 0 and 101 or m.accuracy, m.priority % 256
  if (f.min or 0) > 1 then b[7] = f.max * 16 + f.min end
  if ailment then
    put16(8, ailment[1])
    b[10], b[11], b[12], b[13] = m.category == 0 and 0 or f.ailmentChance, ailment[2], ailment[3], ailment[4]
  end
  b[14], b[15] = f.crit or 0, m.category ~= 0 and f.flinch or 0
  put16(16, m.effect)
  b[18], b[20] = (f.drain or 0) % 256, m.target
  local at = 0
  for _, stat in ipairs(STATS) do
    local by = changes and changes[stat]
    if by and at < 3 then
      b[21 + at], b[24 + at], b[27 + at] = STAT[stat], by % 256, m.category == 0 and 0 or f.chance
      at = at + 1
    end
  end
  b[30], b[31] = 83, 83
  local flags = 0
  for flag in pairs(f.flags) do flags = flags + (FLAGS[flag] or 0) end
  put16(32, flags)
  local out = {}
  for i = 0, 35 do out[i + 1] = string.char(b[i]) end
  return table.concat(out)
end

-- opts: cart, ids, moves (the registry), read, log, wrap(text, width) -> lines, width(text), types (name ->
-- number, the FAIRY one included once the game has it), entry (move_effects.lua's), facts, look (src/gen4/moves.lua's).
-- Returns { byNumber[n] = id, list, on = what battle_rules.lua installs }.
function Moves.install(opts)
  local cart, read = opts.cart, opts.read
  local api, look, extra = {}, {}, {}
  for _, row in ipairs(read("data/gen12/api/moves.lua")) do api[row.n] = row end
  for _, row in ipairs(read("data/moves.lua")) do
    look[row.id], extra[row.id] = row.look, type(row.extra) == "table" and row.extra or nil
  end
  local anims = read("data/anims.lua")
  for id, donor in pairs(anims and anims.looks or {}) do look[id] = donor end
  cart.edits = cart.edits or {}
  cart.edits[RECORDS] = cart.edits[RECORDS] or {}

  local out = { byNumber = {}, list = {}, left = {} }
  local on = { entries = {}, sound = {}, contact = {} }
  -- the name in full where the buttons have room, else closed up, as this game has SolarBeam
  local function named(name)
    name = name:gsub("'", "’")
    if opts.width(name) <= NAME_WIDTH then return name end
    return (name:gsub("[ %-](%l)", string.upper):gsub("[ %-]", ""))
  end
  -- the texts are written for Red to Emerald, with their capitals
  local WORDS = { ATTACK = "Attack", DEFENSE = "Defense", SPEED = "Speed", TYPE = "type", REFLECT = "Reflect",
    LIGHT = "Light", SCREEN = "Screen", TERA = "Tera" }
  local HYPHEN = { type = true, strike = true, ["and"] = true }
  local function plain(text)
    -- a word cut at the end of a line is whole again, "water-type" keeps its hyphen
    text = text:gsub("%-<NEXT>(%a+)", function(rest) return (HYPHEN[rest] and "-" or "") .. rest end):gsub("<NEXT>", " ")
    text = text:gsub("SPCL%.? ?ATK", "Sp. Atk"):gsub("SPCL%.? ?DEF", "Sp. Def"):gsub("SPCL%.?", "special"):gsub("POK[é%a]+MON", "Pokémon")
    return (text:gsub("%u%u%u+", function(word) return WORDS[word] end):gsub("'", "’"))
  end
  local function register(row)
    local facts = api[row.n]
    if not facts then return false, "no facts" end
    local f = opts.facts(row, facts, extra[row.id])
    local category = CLASS[facts.damageClass]
    local entry = opts.entry(row, category, f)
    if not entry then return nil end
    local kind = opts.types[row.type] and row.type or "NORMAL"
    local power = category == 0 and 0 or math.max(1, math.min(255, row.power))
    local base = opts.look(row, 0, look[row.id], (category + 2) % 3)
    local lines = opts.wrap(plain(row.desc or ""), TEXT_WIDTH)
    cart.edits[RECORDS][row.n] = Moves.record({ kind = opts.types[kind], category = category, power = power,
      accuracy = row.accuracy or 0, pp = row.pp, priority = row.priority or 0, effect = entry.effect or 0,
      target = entry.target or TARGET[facts.target] or 7, f = f })
    local ok, why = opts.moves:register(row.id, { base = opts.ids:name("move", base), index = row.n,
      name = named(facts.name), description = table.concat(lines, "\n", 1, math.min(#lines, TEXT_ROWS)), type = kind,
      power = power, accuracy = row.accuracy or 0, pp = row.pp, priority = row.priority or 0 })
    if not ok then
      cart.edits[RECORDS][row.n] = nil
      return false, why
    end
    on.entries[row.n] = entry
    out.byNumber[row.n] = row.id
    out.list[#out.list + 1] = row.n
    return true
  end

  local refused = 0
  for _, row in ipairs(read("data/gen12/moves.lua")) do
    if row.n > Moves.LAST and not row.zmove then
      local ok, done, why = pcall(register, row)
      if not ok or done == false then
        refused = refused + 1
        if refused <= 5 then opts.log:warn("Black and White preview: move %s: %s", row.id, tostring(ok and why or done)) end
      elseif done == nil then out.left[#out.left + 1] = row.id end
    end
  end
  for n, row in pairs(api) do
    for _, flag in ipairs(row.flags or {}) do if flag == "sound" or flag == "contact" then on[flag][n] = true end end
  end
  out.on = on
  return out
end

return Moves
