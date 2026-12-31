-- TMs for the newer moves on Black and White. The list and who learns them are src/gen4/tms.lua's; this
-- makes the items of src/gen5/items.lua's patch machines: the move they teach, one of each at most, their
-- number on the screens. A TM is never used up there, as the cartridge's own.
local Tms = {}

local PICTURES, PICTURE = "a/0/2/5", 0x2000
-- numbers of items that are no machine, among the ones the engine goes through for an Egg
local PLACES = { 626, 625, 624, 623, 622, 621, 617, 616 }

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- opts: as src/gen4/tms.lua's register, without cart, last, width, native and around, and with items (the
-- registry), hub (items.lua's), Tms (src/gen4/tms.lua), last5 (the cartridge's last species), game, require.
-- Returns the list and a function that ends it.
function Tms.install(opts)
  local require, items = opts.require, opts.hub
  local Inventory, Content = require("src.core.game5.Inventory"), require("src.mods.gen5.Content")
  local Bag, Shop = require("src.core.game5.Bag"), require("src.core.game5.menu.Shop")
  local Text = require("src.core.game5.Text")
  local Lz = require("src.import.gen5.Lz")
  local hub = Inventory.__ndxTms
  if not hub then
    hub = {}
    Inventory.__ndxTms = hub
    local function ours(id) return hub.tms and hub.tms.byNumber[id] end
    -- (the record is the base's, copied once by items.lua)
    wrap(Inventory, "info", function(original)
      return function(cart, id)
        local egg = hub.bred and hub.bred[id]
        if egg then return egg end
        local info, tm = original(cart, id), ours(id)
        if tm and info.machine ~= tm.move then
          -- behind the cartridge's, whose places end at 100
          info.machine, info.bit, info.sort = tm.move, nil, 100 + tm.number
        end
        return info
      end
    end)
    wrap(Inventory, "learns", function(original)
      return function(cart, species, id)
        if hub.bred and hub.bred[id] then id = hub.bred[id].index end
        if ours(id) then return hub.tms.learns(species, id) end
        return original(cart, species, id)
      end
    end)
    -- an Egg has its father's moves that a machine teaches it, ours included
    wrap(require("src.core.game5.Breeding"), "create", function(original)
      return function(data, a, b, p)
        local bred, n = {}, 0
        for _, mon in ipairs({ a or nil, b or nil }) do
          for _, slot in ipairs(hub.tms and mon.moves or {}) do
            for _, tm in ipairs(hub.tms.list) do
              if tm.move == slot.id and PLACES[n + 1] then
                n = n + 1
                bred[PLACES[n]] = { machine = tm.move, index = tm.index }
              end
            end
          end
        end
        if n == 0 then return original(data, a, b, p) end
        hub.bred = bred
        local out = { pcall(original, data, a, b, p) }
        hub.bred = nil
        if not out[1] then error(out[2], 0) end
        return unpack(out, 2)
      end
    end)
    wrap(Inventory, "add", function(original)
      return function(p, id, n)
        if ours(id) and (n or 1) + Inventory.count(p, id) > 1 then return false, "No room in the Bag." end
        return original(p, id, n)
      end
    end)
    wrap(Inventory, "icon", function(original)
      return function(cart, id)
        local tile, palette = original(cart, id)
        local tm = ours(id)
        if not (tm and tm.fairy) then return tile, palette end
        local own = PICTURE + 2 * id + 1
        cart.edits = cart.edits or {}
        cart.edits[PICTURES] = cart.edits[PICTURES] or {}
        if not cart.edits[PICTURES][own] then
          cart.edits[PICTURES][own] = opts.Tms.pink(Lz.decode(cart:member(PICTURES, palette)))
        end
        return tile, own
      end
    end)
    wrap(Shop, "number", function(original)
      return function(id)
        local tm = ours(id)
        if tm then return tm.number end
        return original(id)
      end
    end)
    -- The Bag works the number out from the item's: while it draws one of ours, its line has the number.
    wrap(Bag, "draw", function(original)
      return function(g, index)
        hub.shown = index == 1 and g.items and ours(g.items[g.cursor]) or nil
        local ok, err = pcall(original, g, index)
        hub.shown = nil
        if not ok then error(err, 0) end
      end
    end)
    wrap(Text, "get", function(original)
      return function(self, bank, index, story)
        local line = original(self, bank, index, story)
        if hub.shown and bank == 3 and index == 69 and not story then
          line = line:gsub("{0%x+:0}", tostring(hub.shown.number))
        end
        return line
      end
    end)
    wrap(Content.items, "read", function(original)
      return function(ctx, number)
        local out, tm = original(ctx, number), ours(number)
        if out and tm then out.machine = { kind = "TM", move = ctx:id("move", tm.move), number = tm.number } end
        return out
      end
    end)
  end
  local cart = {}
  for item = 328, 419 do cart[#cart + 1] = { item = item, move = Inventory.info(opts.game.cart, item).machine } end
  for item = 618, 620 do cart[#cart + 1] = { item = item, move = Inventory.info(opts.game.cart, item).machine } end
  opts.cart, opts.last, opts.width, opts.native = cart, 95, 208, opts.last5
  function opts.around(rows, register, out)
    hub.tms = out
    for _, tm in ipairs(rows) do items.machines[tm.index] = true end
    register()
  end
  local tms = opts.Tms.register(opts)
  return tms, function() if hub.tms == tms then hub.tms = nil end end
end

return Tms
