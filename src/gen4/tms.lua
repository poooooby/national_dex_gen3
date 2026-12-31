-- TMs for the newer moves on HeartGold / SoulSilver and Black / White: the ones of data/tms.lua whose move
-- no machine of the cartridge teaches. The items keep their numbers of the other games (1100 up; a save
-- holds them). The cartridge has TMs past TM50 of its own, so the TM numbers go on from its last one:
-- TM93 up on HeartGold, TM96 up on Black.
--
-- Each has a TM of the cartridge as its base, one that teaches a move of the same type: its pocket, use and
-- picture are that one's. Who can learn it is data/tms.lua's, by National number and form.
local Tms = {}

-- the seven shades of a disc are colours 3 to 9 of its palette; the cartridge has none for Fairy
local SHADES = { { 255, 231, 247 }, { 255, 214, 239 }, { 255, 198, 231 }, { 255, 181, 222 }, { 247, 156, 214 },
  { 239, 132, 198 }, { 222, 107, 181 } }
local floor = math.floor

-- A palette file of a cartridge's TM in pink.
function Tms.pink(bytes)
  local first = 0x28 + 2 * 3
  local out = {}
  for _, c in ipairs(SHADES) do
    local n = floor(c[1] / 8) + 32 * floor(c[2] / 8) + 1024 * floor(c[3] / 8)
    out[#out + 1] = string.char(n % 256, floor(n / 256))
  end
  return bytes:sub(1, first) .. table.concat(out) .. bytes:sub(first + 2 * #SHADES + 1)
end

-- opts: list (data/tms.lua), vending (data/vending.lua), cart = { { item, move } } the cartridge's TMs in
-- order, last (the number of its last TM), moves (the registry), items (the registry), ids, wrap(text,
-- width) -> lines, width, moveRows (data/gen12/moves.lua, whose texts are short), plain (moves.lua's), reg (species.lua's), native (its last species), around(rows, register, out) which runs
-- register() with the engine ready for them, log.
-- Returns { list, byNumber = { [item] = { id, index, number, move, base, fairy, badges } }, learns(slot, item) }.
function Tms.register(opts)
  local out = { list = {}, byNumber = {} }
  local taught, bases, badges, short = {}, {}, {}, {}
  for _, row in ipairs(opts.moveRows) do short[row.id] = row.desc end
  for _, machine in ipairs(opts.vending or {}) do if machine.id == "tm" then badges = machine.badges or {} end end
  for _, tm in ipairs(opts.cart) do
    taught[tm.move] = true
    local record = opts.moves:get(opts.ids:name("move", tm.move))
    if record and not bases[record.type] then bases[record.type] = tm.item end
  end
  local rows, number = {}, opts.last
  for _, row in ipairs(opts.list) do
    local move = opts.ids:id("move", row.move)
    if not (move and taught[move]) then
      -- a number stays its move's also where the move is missing
      number = number + 1
      local record = move and opts.moves:get(row.move)
      if record then
        rows[#rows + 1] = { id = "TM" .. number, index = row.index, number = number, move = move, row = row,
          base = bases[record.type] or bases.NORMAL, fairy = record.type == "FAIRY", badges = badges[row.move] or 0,
          text = record.description }
      end
    end
  end
  opts.around(rows, function()
    for _, tm in ipairs(rows) do
      local lines = opts.wrap((tostring(tm.text or ""):gsub("%s+", " ")), opts.width)
      -- the Bag has room for three; the game's text for a move can be longer
      if #lines > 3 then lines = opts.wrap(opts.plain(short[tm.row.move] or ""), opts.width) end
      out.byNumber[tm.index] = tm
      local ok, done, why = pcall(opts.items.register, opts.items, tm.id, {
        base = opts.ids:name("item", tm.baseItem or tm.base), index = tm.index, name = tm.id, price = tm.row.price,
        description = table.concat(lines, "\n", 1) })
      if ok and done then
        local species, forms = {}, {}
        for _, dex in ipairs(tm.row.dex) do species[dex] = true end
        for _, id in ipairs(tm.row.forms or {}) do forms[id] = true end
        tm.species, tm.forms, tm.row, tm.text = species, forms, nil, nil
        out.list[#out.list + 1] = tm
      else
        out.byNumber[tm.index] = nil
        opts.log:warn("%s: %s", tm.id, tostring(ok and why or done))
      end
    end
  end, out)
  function out.learns(slot, item)
    local tm, row = out.byNumber[item], opts.reg.bySlot[slot]
    if not tm then return false end
    if row and row.baseSpecies then return tm.forms[row.id] == true end
    if not row and slot > opts.native then return false end
    return tm.species[row and row.dex or slot] == true
  end
  return out
end

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- HeartGold's: opts as register's, without cart, last, width, native and around, and with game and require.
-- Returns the list and a function that ends it.
function Tms.install(opts)
  local require = opts.require
  local Inventory, Machines = require("src.core.game4.Inventory"), require("src.core.game4.Machines")
  local ItemList, Content = require("src.core.game4.ItemList"), require("src.mods.gen4.Content")
  local Art, Bag = require("src.core.game4.UiArt"), require("src.core.game4.Bag")
  local FIRST, LAST, BITS = 328, 92, 29 -- (BITS: where a species' machines start in its record)
  local hub = Inventory.__ndxTms
  if not hub then
    hub = {}
    Inventory.__ndxTms = hub
    local function ours(id) return hub.tms and hub.tms.byNumber[id] end
    wrap(Inventory, "move", function(original)
      return function(id)
        local tm = ours(id)
        if tm then return tm.move end
        return original(id)
      end
    end)
    -- the engine's limit for a Hidden Machine, by number
    wrap(Inventory, "space", function(original)
      return function(p, id)
        if ours(id) then return math.max(0, 99 - Inventory.count(p, id)) end
        return original(p, id)
      end
    end)
    wrap(Inventory, "canTeach", function(original)
      return function(cart, id, record)
        local tm = ours(id)
        if not tm then return original(cart, id, record) end
        if record.egg then return false, 120 end
        for _, known in ipairs(record.moves) do if known == tm.move then return false, 64 end end
        if not hub.tms.learns(record.species, id) then return false, 63 end
        return true
      end
    end)
    wrap(Inventory, "icon", function(original)
      return function(cart, id)
        local tm = ours(id)
        if not (tm and tm.fairy) then return original(cart, id) end
        if hub.pink == nil then
          hub.pink = false
          -- the disc, in Normal's colours but for the shades
          local ok, image = pcall(function()
            return Art.tiles(cart, "a/0/1/8", 397, Tms.pink(Art.member(cart, "a/0/1/8", 402)), 4, 4)
          end)
          if ok then hub.pink = image else hub.log:warn("the Fairy TMs' picture: %s", tostring(image)) end
        end
        return hub.pink or original(cart, id)
      end
    end)
    -- "No." and the number: the game's own takes an item past TM92 for a Hidden Machine
    wrap(Bag, "drawNumber", function(original)
      return function(self, id, x, y)
        local tm = ours(id)
        if not tm then return original(self, id, x, y) end
        local digits, g = self.ui.digits, love.graphics
        self.numbers = self.numbers
          or Art.tiles(self.cart, "a/0/1/6", 5, Art.member(self.cart, "a/0/1/5", 8), 23, 1, { palette = 3 })
        g.draw(self.numbers, digits[13], x, y + 5)
        g.draw(self.numbers, digits[14], x + 8, y + 5)
        x = x + 16
        if tm.number > 99 then
          g.draw(self.numbers, digits[floor(tm.number / 100)], x, y + 5)
          x = x + 8
        end
        g.draw(self.numbers, digits[floor(tm.number / 10) % 10], x, y + 5)
        g.draw(self.numbers, digits[tm.number % 10], x + 8, y + 5)
      end
    end)
    -- An Egg has its father's moves that a machine teaches it. The engine goes through the cartridge's
    -- machines by their bits: while an Egg is made, those of ours a parent knows are behind them.
    local Forms, DayCare = require("src.core.game4.Forms"), require("src.core.game4.field.DayCare")
    wrap(Forms, "personal", function(original)
      return function(cart, record, ...)
        local bytes, bred = original(cart, record, ...), hub.bred
        if not (bred and hub.tms) then return bytes end
        local bits = { bytes:byte(BITS, BITS + 15) }
        for i, tm in ipairs(bred) do
          local at = #Machines - #bred + i - 1
          local n, mask = floor(at / 8) + 1, 2 ^ (at % 8)
          local set = floor(bits[n] / mask) % 2 == 1
          if hub.tms.learns(record.species, tm.index) ~= set then bits[n] = bits[n] + (set and -mask or mask) end
        end
        return bytes:sub(1, BITS - 1) .. string.char(unpack(bits)) .. bytes:sub(BITS + 16)
      end
    end)
    wrap(DayCare, "give", function(original)
      return function(cart, p, ...)
        local bred = {}
        for _, record in ipairs(hub.tms and p.daycare and p.daycare.mons or {}) do
          for _, id in ipairs(record.moves) do
            for _, tm in ipairs(hub.tms.list) do if tm.move == id then bred[#bred + 1] = tm end end
          end
        end
        if #bred == 0 then return original(cart, p, ...) end
        local last = #Machines
        for i, tm in ipairs(bred) do Machines[last + i] = tm.move end
        hub.bred = bred
        local out = { pcall(original, cart, p, ...) }
        hub.bred = nil
        for i = #Machines, last + 1, -1 do Machines[i] = nil end
        if not out[1] then error(out[2], 0) end
        return unpack(out, 2)
      end
    end)
    local items = Content.items
    wrap(items, "read", function(original)
      return function(ctx, number)
        local out, tm = original(ctx, number), ours(number)
        if out and tm then out.machine = { kind = "TM", move = ctx:id("move", tm.move), number = tm.number } end
        return out
      end
    end)
  end
  hub.log, hub.pink = opts.log, nil
  local cart = {}
  for i = 1, LAST do cart[i] = { item = FIRST - 1 + i, move = Machines[i] } end
  opts.cart, opts.last, opts.width, opts.native = cart, LAST, 208, 493
  -- the registry takes no machine as a base: it is given a stone, and the item its real one before it is written
  function opts.around(rows, register, out)
    hub.tms = out
    local codec, add, real = Content.items, Content.items.add, {}
    for _, tm in ipairs(rows) do real[tm.index], tm.baseItem = tm.base, 80 end
    codec.add = function(ctx, id, value)
      local out = add(ctx, id, value)
      if real[value.index] then ItemList.add(value.index, real[value.index]) end
      return out
    end
    local ok, err = pcall(register)
    codec.add = add
    if not ok then error(err, 0) end
  end
  local tms = Tms.register(opts)
  return tms, function() if hub.tms == tms then hub.tms, hub.pink = nil, nil end end
end

return Tms
