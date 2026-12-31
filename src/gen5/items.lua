-- New items on Black and White. The engine's items registry takes changes there, but no new ones, so this
-- gives it what it has for HeartGold: `items:register(id, { base, index, ... })`, with the base's pocket,
-- use and record, and our name, words, price and number. An engine that can do it itself is left alone.
--
-- Every wrap is on a public function, lies on a process-wide hub, and does nothing without a session of
-- ours. The engine refuses a save with an item past its last one, so none is ever written into its own
-- fields: while it writes, the Bag's go to this mod's part of the save (`modData`) and a held one to
-- `mon.ndxItem`. A save made with them opens without the mod, and has them back with it.
local Items = {}
local floor = math.floor

Items.LAST, Items.MAX = 626, 4095
local RECORDS, PICTURES, NAMES = "a/0/2/4", "a/0/2/5", 54
-- the message banks with a line for each item: description, name, "a ..." and the plural
local BANKS = { [53] = true, [54] = true, [279] = true, [280] = true }
-- our pictures are files of the archive of item pictures, past its own: tiles, then palette, per item
local PICTURE = 0x2000
-- Shops.offer's counters with the evolution items, Driftveil Market's incenses and Shopping Mall Nine's vitamins,
-- with the held items, that Mall's X Attack and the like, with the TMs, Nimbasa City's and that Mall's, and
-- with the Mega Stones, the Market's herbs and that Mall's medicine
Items.COUNTERS = { [15] = "sold", [19] = "sold", [13] = "soldHeld", [14] = "soldPower", [16] = "soldPower", [4] = "soldTms", [17] = "soldTms" }
-- the Bag's order of its pockets
local POCKETS = { [0] = 2, 1, 3, 4, 5 }

local function whole(n, low, high) return type(n) == "number" and n % 1 == 0 and n >= low and n <= high end

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- The Bag without our items, and what they were: { inventory, bagOrder } as the player has them.
local function bagWithout(hub, p)
  local ours
  for id in pairs(type(p.inventory) == "table" and p.inventory or {}) do if hub.added[id] then ours = true end end
  for _, id in ipairs(type(p.bagOrder) == "table" and p.bagOrder or {}) do if hub.added[id] then ours = true end end
  if not ours then return nil end
  local kept = { inventory = p.inventory, bagOrder = p.bagOrder }
  p.inventory = {}
  for id, n in pairs(kept.inventory) do if not hub.added[id] then p.inventory[id] = n end end
  if kept.bagOrder then
    p.bagOrder = {}
    for _, id in ipairs(kept.bagOrder) do if not hub.added[id] then p.bagOrder[#p.bagOrder + 1] = id end end
  end
  return kept
end
local function bagBack(p, kept) if kept then p.inventory, p.bagOrder = kept.inventory, kept.bagOrder end end

-- every Pokemon a save has, wherever it is: the party, the Boxes, the Day Care, a team
local function eachMon(p, visit)
  local seen = {}
  local function walk(t)
    if seen[t] then return end
    seen[t] = true
    if type(t.moves) == "table" and type(t.id) == "number" then return visit(t) end
    for _, value in pairs(t) do if type(value) == "table" then walk(value) end end
  end
  for key, value in pairs(p) do
    if key ~= "modData" and key ~= "meta" and type(value) == "table" then walk(value) end
  end
end
Items.eachMon = eachMon

-- Puts our items where the engine's own checks don't look. Returns what puts them back.
function Items.park(hub, p)
  -- never written without them: the engine would call that save damaged
  local own = p.modData
  local data = type(own) == "table" and own or {}
  p.modData = data
  local bucket = data[hub.owner]
  if type(bucket) ~= "table" then bucket = {}; data[hub.owner] = bucket end
  -- one whose mod is off stays as it was parked
  local before, bag = bucket.bag, { count = {}, order = {} }
  for id, n in pairs(type(before) == "table" and before.count or {}) do
    if not hub.added[tonumber(id)] then bag.count[id] = n end
  end
  for place, id in ipairs(p.bagOrder or {}) do
    if hub.added[id] then bag.order[#bag.order + 1] = { id, place } end
  end
  for id, n in pairs(p.inventory) do if hub.added[id] then bag.count[tostring(id)] = n end end
  bucket.bag = next(bag.count) and bag or nil
  local kept, held = bagWithout(hub, p), {}
  eachMon(p, function(mon)
    if hub.added[mon.item] then
      held[#held + 1] = { mon, mon.item }
      mon.ndxItem, mon.item = mon.item, nil
    end
  end)
  return function()
    bagBack(p, kept)
    for _, row in ipairs(held) do row[1].item, row[1].ndxItem = row[2], nil end
    bucket.bag = before
    p.modData = own
  end
end

-- After a save was read: the ones this session knows are back in the Bag and in hand.
function Items.unpark(hub, p)
  local bucket = type(p.modData) == "table" and p.modData[hub.owner]
  local bag = type(bucket) == "table" and type(bucket.bag) == "table" and bucket.bag
  if bag then
    local rest
    for key, n in pairs(type(bag.count) == "table" and bag.count or {}) do
      local id = tonumber(key)
      if not hub.added[id] then rest = rest or {}; rest[key] = n
      elseif whole(n, 1, 999) then p.inventory[id] = math.min(hub.machines[id] and 1 or 999, (p.inventory[id] or 0) + n) end
    end
    for _, row in ipairs(type(bag.order) == "table" and bag.order or {}) do
      if hub.added[row[1]] and p.inventory[row[1]] then
        p.bagOrder = p.bagOrder or {}
        table.insert(p.bagOrder, math.min(row[2], #p.bagOrder + 1), row[1])
      end
    end
    bucket.bag = rest and { count = rest, order = {} } or nil
  end
  eachMon(p, function(mon)
    local id = mon.ndxItem
    if not hub.added[id] then return end
    mon.ndxItem = nil
    -- given another one while the mod was off: ours goes to the Bag
    if mon.item and mon.item ~= 0 then hub.Inventory.add(p, id, 1) else mon.item = id end
  end)
end

local function u16(n) return string.char(n % 256, floor(n / 256) % 256) end
local function u32(n) return u16(n % 65536) .. u16(floor(n / 65536)) end
local function file(magic, section, body)
  local size = 8 + #body
  return magic .. u16(0xfeff) .. u16(0x0100) .. u32(16 + size) .. u16(16) .. u16(1) .. section .. u32(size) .. body
end
-- A file of tiles of 8 x 8 in 256 colours: at(x, y) is a dot's place in the palette, where 0 is clear.
function Items.tiles(at, width, height)
  local dots = {}
  for y = 0, height - 8, 8 do
    for x = 0, width - 8, 8 do
      for dot = 0, 63 do dots[#dots + 1] = string.char(at(x + dot % 8, y + floor(dot / 8))) end
    end
  end
  return file("RGCN", "RAHC", u16(height / 8) .. u16(width / 8) .. u32(4) .. u32(0) .. u32(0) .. u32(#dots) .. u32(24)
    .. table.concat(dots))
end
-- A picture as this game keeps its own: the tiles and their palette.
function Items.encode(picture)
  local width, height = picture:getDimensions()
  local index, colours = {}, { u16(0) }
  local tiles = Items.tiles(function(x, y)
    local r, g, b, a = picture:getPixel(x, y)
    if a < 0.5 then return 0 end
    local value = floor(r * 31 + 0.5) + 32 * floor(g * 31 + 0.5) + 1024 * floor(b * 31 + 0.5)
    if not index[value] then
      index[value] = math.min(#colours, 255)
      colours[index[value] + 1] = u16(value)
    end
    return index[value]
  end, width, height)
  local palette = table.concat(colours)
  return tiles, file("RLCN", "TTLP", u32(4) .. u32(0) .. u32(#palette) .. u32(16) .. palette)
end

local function install(require, hub)
  local Content, DSContent = require("src.mods.gen5.Content"), require("src.mods.DSContent")
  local Merge = require("src.mods.Merge")
  local Species, Records = require("src.core.game5.Species"), require("src.world.game5.Records")
  local Inventory = require("src.core.game5.Inventory")
  local Shops, Persistence = require("src.core.game5.script.Shops"), require("src.core.game5.Persistence")
  local Profile, Data = require("src.core.game5.Profile"), require("src.core.game5.battle.Data")
  local count = require("src.core.game5.menu.Records").count
  hub.Inventory = Inventory
  hub.added, hub.names, hub.numbers, hub.machines = {}, {}, {}, {}

  -- ------- the registry
  local codec = Content.items
  wrap(DSContent, "fields", function(original)
    return function(name, generation)
      local out = original(name, generation)
      if name == "items" and generation == 5 then out.base = true end
      return out
    end
  end)
  hub.codec = {}
  function hub.codec.add(ctx, id, value)
    local base, number = ctx:number("item", value.base), value.index
    DSContent.whole(number, Items.LAST + 1, Items.MAX, "index")
    DSContent.expect(not hub.added[base], "base must be an item of the cartridge")
    local info = Inventory.info(ctx.game.cart, base)
    -- (src/gen5/tms.lua makes its own machines)
    DSContent.expect(not info.machine or hub.machines[number], "base can't be a machine")
    DSContent.expect(not hub.added[number], "index " .. number .. " belongs to " .. tostring(hub.names[number]))
    hub.added[number], hub.names[number], hub.numbers[id] = base, id, number
    local out = Merge.deepCopy(value)
    out.base, out.index = nil, nil
    return out
  end
  function hub.codec.drop(ctx, id, kept)
    for number, name in pairs(hub.names) do
      if name == id or kept and not kept[name] then
        hub.added[number], hub.names[number], hub.numbers[name] = nil, nil, nil
        if ctx.records.items then ctx.records.items[name] = nil end
      end
    end
  end
  function hub.codec.ids(ctx)
    local out, more = {}, {}
    for number = 1, Items.LAST do
      local id = ctx:id("item", number)
      if id and ctx:number("item", id) == number then out[#out + 1] = id end
    end
    for number in pairs(hub.added) do more[#more + 1] = number end
    table.sort(more)
    for _, number in ipairs(more) do out[#out + 1] = hub.names[number] end
    return out
  end
  local write = codec.write.name
  function codec.write.name(ctx, number, value, ...)
    write(ctx, number, value, ...)
    if hub.added[number] then
      ctx:word(279, number, (value:find("^[AEIOUaeiou]") and "an " or "a ") .. value)
      ctx:word(280, number, value .. (value:find("s$") and "" or "s"))
    end
  end

  -- ------- its number, name and files
  wrap(Records, "lookup", function(original)
    return function(game, kind, number)
      local id = kind == "item" and hub.names[number]
      if id then return id, game.text:get(NAMES, number) end
      return original(game, kind, number)
    end
  end)
  wrap(Records, "name", function(original)
    return function(game, kind, number) return kind == "item" and hub.names[number] or original(game, kind, number) end
  end)
  wrap(Records, "number", function(original)
    return function(game, kind, id) return kind == "item" and hub.numbers[id] or original(game, kind, id) end
  end)
  wrap(Species, "member", function(original)
    return function(path, index) return path == RECORDS and hub.added[index] or original(path, index) end
  end)
  wrap(Species, "line", function(original)
    return function(bank, index) return BANKS[bank] and hub.added[index] or original(bank, index) end
  end)

  -- ------- the Bag
  wrap(Inventory, "info", function(original)
    return function(cart, id)
      local base = hub.added[id]
      if not base then return original(cart, id) end
      cart.items = cart.items or {}
      if not cart.items[id] then
        local info, a, b = {}, cart:member(RECORDS, id):byte(1, 2)
        for key, value in pairs(original(cart, base)) do info[key] = value end
        info.price = (a + 256 * b) * 10
        cart.items[id] = info
      end
      return cart.items[id]
    end
  end)
  wrap(Inventory, "add", function(original)
    return function(p, id, n)
      if not hub.added[id] then return original(p, id, n) end
      n = n or 1
      if not whole(n, 1, 999) then return false, "Invalid item or amount." end
      local had = p.inventory[id] or 0
      if had + n > 999 then return false, "No room in the Bag." end
      if had == 0 then
        -- behind the others, all of which get a place, as the engine does for its own
        local order, seen = {}, { [id] = true }
        local function keep(other)
          if not seen[other] and Inventory.count(p, other) > 0 then order[#order + 1], seen[other] = other, true end
        end
        for _, other in ipairs(p.bagOrder or {}) do keep(other) end
        for other = 1, Items.LAST do keep(other) end
        order[#order + 1] = id
        p.bagOrder = order
      end
      p.inventory[id] = had + n
      return true
    end
  end)
  wrap(Inventory, "remove", function(original)
    return function(p, id, n)
      if not hub.added[id] then return original(p, id, n) end
      n = n or 1
      local had = p.inventory[id] or 0
      if not whole(n, 1, 999) or had < n then return false, "Not enough items." end
      p.inventory[id] = had > n and had - n or nil
      return true
    end
  end)
  wrap(Inventory, "list", function(original)
    return function(cart, p)
      local ids, more, at = original(cart, p), {}, {}
      for id, n in pairs(p.inventory) do if hub.added[id] and n > 0 then more[#more + 1] = id end end
      if #more == 0 then return ids end
      for i, id in ipairs(p.bagOrder or {}) do at[id] = i end
      local function before(a, b)
        local x, y = POCKETS[Inventory.info(cart, a).pocket], POCKETS[Inventory.info(cart, b).pocket]
        if x ~= y then return x < y end
        if x == POCKETS[2] then x, y = Inventory.info(cart, a).sort, Inventory.info(cart, b).sort
        else x, y = at[a] or math.huge, at[b] or math.huge end
        return x < y or x == y and a < b
      end
      table.sort(more, before)
      local place = 1
      for _, id in ipairs(more) do
        while ids[place] and not before(id, ids[place]) do place = place + 1 end
        table.insert(ids, place, id)
      end
      return ids
    end
  end)
  wrap(Inventory, "icon", function(original)
    return function(cart, id)
      local base = hub.added[id]
      if not base then return original(cart, id) end
      local own = PICTURE + 2 * id
      if not (cart.edits and cart.edits[PICTURES] and cart.edits[PICTURES][own]) then
        local ok, picture = pcall(function() return hub.paint and hub.paint(id) end)
        if not (ok and picture) then return original(cart, base) end
        cart.edits = cart.edits or {}
        cart.edits[PICTURES] = cart.edits[PICTURES] or {}
        cart.edits[PICTURES][own], cart.edits[PICTURES][own + 1] = Items.encode(picture)
      end
      return own, own + 1
    end
  end)
  wrap(Shops, "offer", function(original)
    return function(g, shop)
      local offer = original(g, shop)
      if hub[Items.COUNTERS[shop] or ""] then
        local badges, items = count(g.player.badges), {}
        for i, id in ipairs(offer.items) do items[i] = id end
        for _, item in ipairs(hub[Items.COUNTERS[shop]]) do
          if badges >= item.badges then items[#items + 1] = item.index end
        end
        offer.items = items
      end
      return offer
    end
  end)

  -- ------- the save
  -- a check of what is being played: ours count as an empty hand and an empty place
  wrap(Data, "valid", function(original)
    return function(self, mon)
      local item = type(mon) == "table" and mon.item
      if not hub.added[item or 0] then return original(self, mon) end
      mon.item = nil
      local ok, valid = pcall(original, self, mon)
      mon.item = item
      if not ok then error(valid, 0) end
      return valid
    end
  end)
  wrap(Profile, "valid", function(original)
    return function(p, ...)
      local kept = type(p) == "table" and next(hub.added) and bagWithout(hub, p)
      if not kept then return original(p, ...) end
      local ok, valid, reason = pcall(original, p, ...)
      bagBack(p, kept)
      if not ok then error(valid, 0) end
      return valid, reason
    end
  end)
  wrap(Persistence, "write", function(original)
    return function(g, ...)
      if not (hub.owner and next(hub.added) and g.player) then return original(g, ...) end
      local back = Items.park(hub, g.player)
      local ok, saved, reason = pcall(original, g, ...)
      back()
      if not ok then error(saved, 0) end
      return saved, reason
    end
  end)
end

-- Before anything is registered. opts: owner (this mod's id), game, events, require.
-- Returns the hub (its `sold`, `soldHeld`, `soldPower`, `soldTms` and `paint` are to be filled) and a function that ends it, or nil where the engine takes new items by itself.
function Items.open(opts)
  local require = opts.require
  local codec = require("src.mods.gen5.Content").items
  local hub = codec.__ndxItems
  if not hub then
    if codec.add then return nil end
    hub = {}
    install(require, hub)
    codec.__ndxItems = hub
  end
  hub.added, hub.names, hub.numbers, hub.machines, hub.owner = {}, {}, {}, {}, opts.owner
  codec.add, codec.drop, codec.ids = hub.codec.add, hub.codec.drop, hub.codec.ids
  Items.hub = hub
  opts.events:on("save.loaded", function()
    if hub.owner == opts.owner and opts.game.player then Items.unpark(hub, opts.game.player) end
  end)
  return hub, function()
    if Items.hub ~= hub or hub.owner ~= opts.owner then return end
    codec.add, codec.drop, codec.ids = nil, nil, nil
    hub.added, hub.names, hub.numbers, hub.machines, hub.owner = {}, {}, {}, {}, nil
    hub.sold, hub.soldHeld, hub.soldPower, hub.soldTms, hub.paint = nil, nil, nil, nil, nil
  end
end

return Items
