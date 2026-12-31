-- The evolution items HeartGold / SoulSilver lack, through the engine's items registry: the ones of
-- data/items.lua whose name the cartridge doesn't have, at the same numbers as on the other games
-- (a save holds the number, so it never changes). Sold in the Department Stores of Goldenrod and Celadon.
--
-- `base` gives an item its pocket and its use: a stone's opens the party, the rest are only held.
-- The picture is this mod's own, 24 x 24 in the middle of the game's 32 x 32.
local Items = {}

local STONE, HELD = "SUN_STONE", "PROTECTOR"
-- Mart.stock's counters with the battle items: Goldenrod's and Celadon's
Items.COUNTERS = { [5] = true, [22] = true }
-- the longest name this game's lists hold is 72 dots wide ("DeepSeaScale")
local NAMES = { ["leaders-crest"] = "Leader Crest", ["whipped-dream"] = "WhippedDream",
  ["auspicious-armor"] = "Auspic. Armor", ["malicious-armor"] = "Malic. Armor", ["black-augurite"] = "Blk. Augurite",
  ["strawberry-sweet"] = "Strwb. Sweet", ["galarica-wreath"] = "Glr. Wreath",
  ["scroll-of-darkness"] = "Dark Scroll",
  ["scroll-of-waters"] = "Water Scroll", ["unremarkable-teacup"] = "Plain Teacup",
  ["masterpiece-teacup"] = "Fine Teacup" }

-- "whipped-dream" -> "Whipped Dream", as this game writes its items
function Items.name(slug)
  return NAMES[slug] or (slug:gsub("%-", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end))
end

-- opts: items (the registry), names (normalized name -> id, the cartridge's; ours are added), rows
-- (data/items.lua), vending (data/vending.lua), wrap(text, width) -> lines, log.
-- Returns { list, bySlug = { [slug] = id }, byNumber }.
function Items.register(opts)
  local out, badges, sold = { list = {}, bySlug = {}, byNumber = {} }, {}, {}
  for _, machine in ipairs(opts.vending or {}) do
    if machine.id == "evo" then
      badges = machine.badges
      for _, tab in ipairs(machine.tabs) do
        for _, slug in ipairs(tab.add) do sold[#sold + 1] = slug end
      end
    end
  end
  for _, row in ipairs(opts.rows) do
    local key = row.id:gsub("_", "")
    if not opts.names[key] then
      local text = tostring(row.description or ""):gsub("%s+", " "):gsub("POK[eé]MON", "Pokémon")
      local ok, done, why = pcall(opts.items.register, opts.items, row.id, {
        base = (row.use == "evo") and STONE or HELD, index = row.index, name = Items.name(row.slug),
        description = table.concat(opts.wrap(text, 208), "\n", 1), price = row.price })
      if ok and done then
        opts.names[key] = row.id
        local item = { id = row.id, slug = row.slug, index = row.index, badges = badges[row.slug] or 0 }
        out.list[#out.list + 1], out.bySlug[row.slug], out.byNumber[row.index] = item, item, item
      else opts.log:warn("Gen 4 beta: %s: %s", row.id, tostring(ok and why or done)) end
    end
  end
  -- in the order of the vending machine
  out.sold = {}
  for _, slug in ipairs(sold) do out.sold[#out.sold + 1] = out.bySlug[slug] end
  return out
end

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- opts: items (register's), cells (data/item_icons.lua), path (this mod's folder), require, log.
-- Returns a function that ends it.
function Items.install(opts)
  local require = opts.require
  local Mart = require("src.core.game4.Mart")
  local hub = Mart.__ndxItems
  if not hub then
    hub = {}
    Mart.__ndxItems = hub
    wrap(Mart, "stock", function(original)
      return function(p, clerk)
        local list = original(p, clerk)
        if not (hub.items and Items.COUNTERS[clerk]) then return list end
        local out = {}
        for i, id in ipairs(list) do out[i] = id end
        for _, item in ipairs(hub.items.sold) do
          if (p.badges or 0) >= item.badges then out[#out + 1] = item.index end
        end
        return out
      end
    end)
    wrap(require("src.core.game4.Inventory"), "icon", function(original)
      return function(cart, id)
        return hub.items and hub.items.byNumber[id] and hub.icon(id) or original(cart, id)
      end
    end)
  end
  local images, atlas = {}, nil
  hub.items = opts.items
  function hub.icon(id)
    if images[id] ~= nil then return images[id] end
    images[id] = false
    local cell = opts.cells.cells[id]
    if not (cell and love and love.image and love.graphics) then return false end
    local ok, err = pcall(function()
      atlas = atlas or love.image.newImageData(opts.path .. "/assets/items/icons.png")
      local size = opts.cells.size
      local data, margin = love.image.newImageData(32, 32), (32 - size) / 2
      data:paste(atlas, margin, margin, cell.x, cell.y, size, size)
      images[id] = love.graphics.newImage(data)
      images[id]:setFilter("nearest", "nearest")
    end)
    if not ok then opts.log:warn("Gen 4 beta: item pictures: %s", tostring(err)) end
    return images[id]
  end
  return function() if hub.items == opts.items then hub.items, hub.icon = nil, nil end end
end

return Items
