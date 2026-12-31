-- The evolution items and held items HeartGold / SoulSilver lack, through the engine's items registry: the
-- ones of data/items.lua and data/held_items.lua whose name the cartridge doesn't have, at the same numbers as on the other games
-- (a save holds the number, so it never changes). Sold in the Department Stores of Goldenrod and Celadon.
-- What the held ones do in battle is src/gen4/held.lua's.
--
-- `base` gives an item its pocket and its use: a stone's opens the party, the rest are only held.
-- The picture is this mod's own, 24 x 24 in the middle of the game's 32 x 32.
local Items = {}
local floor = math.floor

local STONE, HELD = "SUN_STONE", "PROTECTOR"
-- Mart.stock's counters, Goldenrod's and Celadon's: the battle items', the vitamins' for held items, the TMs', the Balls' for
-- Mega Stones
Items.COUNTERS = { [5] = "sold", [22] = "sold", [6] = "soldHeld", [23] = "soldHeld", [7] = "soldTms", [20] = "soldTms",
  [4] = "soldPower", [19] = "soldPower" }
-- the longest name this game's lists hold is 72 dots wide ("DeepSeaScale")
local NAMES = { ["leaders-crest"] = "Leader Crest", ["whipped-dream"] = "WhippedDream",
  ["auspicious-armor"] = "Auspic. Armor", ["malicious-armor"] = "Malic. Armor", ["black-augurite"] = "Blk. Augurite",
  ["strawberry-sweet"] = "Strwb. Sweet", ["galarica-wreath"] = "Glr. Wreath",
  ["scroll-of-darkness"] = "Dark Scroll",
  ["scroll-of-waters"] = "Water Scroll", ["unremarkable-teacup"] = "Plain Teacup",
  ["masterpiece-teacup"] = "Fine Teacup",
  ["safety-goggles"] = "Safe Goggles", ["weakness-policy"] = "Weak. Policy", ["luminous-moss"] = "LuminousMoss",
  ["maranga-berry"] = "MarangaBerry", ["protective-pads"] = "Prot. Pads", ["terrain-extender"] = "Terr. Extend",
  ["adrenaline-orb"] = "Adrenal. Orb", ["booster-energy"] = "Boost Energy", ["heavy-duty-boots"] = "H-Duty Boots", ["utility-umbrella"] = "Umbrella",
  ["blunder-policy"] = "Blund. Policy", ["punching-glove"] = "Punch Glove", ["fairy-feather"] = "FairyFeather",
  ["charizardite-x"] = "Charizrdte X", ["charizardite-y"] = "Charizrdte Y", ["kangaskhanite"] = "Kangaskhnite",
  ["aerodactylite"] = "Aerodactlite", ["garchompite-z"] = "Garchompte Z", ["eelektrossite"] = "Eelektrosite",
  ["chesnaughtite"] = "Chesnaughtte",
  ["adamant-crystal"] = "AdamntCrystl", ["lustrous-globe"] = "Lustr. Globe", ["griseous-core"] = "GriseousCore",
  ["wellspring-mask"] = "Wells. Mask", ["hearthflame-mask"] = "Hearth. Mask", ["cornerstone-mask"] = "Corner. Mask",
  ["purple-nectar"] = "PurpleNectar", ["dna-splicers"] = "DNA Splicers", ["n-solarizer"] = "N-Solarizer",
  ["n-lunarizer"] = "N-Lunarizer", ["reins-of-unity"] = "Unity Reins", ["grooming-clippers"] = "Clippers",
  ["costume-trunk"] = "Costumes", ["fighting-memory"] = "Fight Memory", ["electric-memory"] = "Elec. Memory",
  ["psychic-memory"] = "Psych Memory", ["dragon-memory"] = "DragonMemory", ["ground-memory"] = "GroundMemory",
  ["poison-memory"] = "PoisonMemory" }
local WORDS = { SPEED = "Speed", GROUND = "Ground", ["SP. DEF"] = "Sp. Def", ["SP. ATK"] = "Sp. Atk",
  ["TRICK ROOM"] = "Trick Room", ["TECHNO BLAST"] = "Techno Blast",
  ["FORCE OF NATURE"] = "Force of Nature" }

-- "whipped-dream" -> "Whipped Dream", as this game writes its items
function Items.name(slug)
  return NAMES[slug] or (slug:gsub("%-", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end))
end

-- opts: items (the registry), names (normalized name -> id, the cartridge's; ours are added), rows
-- (data/items.lua), held (data/held_items.lua), vending (data/vending.lua), wrap(text, width) -> lines, log,
-- more (items with a base, name, description, effect and image of their own; `sold` ones go on the counter
-- of the vitamins, as on the Gen 3 games, `sold = "power"` ones on the Balls', and ones with a `slug` where the vending machines have them; `badges`:
-- how many it takes), idle (more
-- kinds of held items to leave out), plain(text) (how the game writes the older games' capitals).
-- Returns { list, held, more, bySlug, byNumber, sold, soldHeld, soldPower }.
function Items.register(opts)
  local out, machines = { list = {}, held = {}, more = {}, bySlug = {}, byNumber = {}, byId = {} }, {}
  for _, machine in ipairs(opts.vending or {}) do machines[machine.id] = machine end
  -- in the order of the vending machine
  local function sold(id)
    local list = {}
    for _, tab in ipairs(machines[id] and machines[id].tabs or {}) do
      for _, slug in ipairs(tab.add) do list[#list + 1] = out.bySlug[slug] end
    end
    return list
  end
  local function words(row)
    local text = tostring(row.description or row.desc or ""):gsub("%s+", " "):gsub("POK[eé]MON", "Pokémon")
      :gsub("POKéMON", "Pokémon"):gsub(" a ([AEIOU])", " an %1")
    for word, plain in pairs(WORDS) do text = text:gsub((word:gsub("%.", "%%.")), plain) end
    return opts.plain and opts.plain(text) or text
  end
  local function register(row, list, badges)
    local key = row.id:gsub("_", "")
    if not opts.names[key] then
      local text = words(row)
      local ok, done, why = pcall(opts.items.register, opts.items, row.id, {
        base = (row.use == "evo") and STONE or HELD, index = row.index, name = Items.name(row.slug),
        description = table.concat(opts.wrap(text, 208), "\n", 1), price = row.price })
      if ok and done then
        opts.names[key] = row.id
        local item = { id = row.id, slug = row.slug, index = row.index, badges = badges[row.slug] or 0, icon = row.icon }
        list[#list + 1], out.bySlug[row.slug], out.byNumber[row.index] = item, item, item
      else opts.log:warn("Gen 4 beta: %s: %s", row.id, tostring(ok and why or done)) end
    end
  end
  for _, row in ipairs(opts.rows) do register(row, out.list, machines.evo and machines.evo.badges or {}) end
  for _, row in ipairs(opts.held or {}) do register(row, out.held, machines.held and machines.held.badges or {}) end
  out.soldHeld = {}
  local balls = {} -- (ahead of the Mega Stones)
  for _, row in ipairs(opts.more or {}) do
    local key = row.id:gsub("_", "")
    if not opts.names[key] then
      local ok, done, why = pcall(opts.items.register, opts.items, row.id, { base = row.base, index = row.index,
        name = row.name or Items.name(row.slug), price = row.price, effect = row.effect,
        description = table.concat(opts.wrap(row.slug and words(row) or (row.description:gsub("%s+", " ")), 208), "\n", 1) })
      if ok and done then
        opts.names[key] = row.id
        local badges = row.slug and machines.evo and machines.evo.badges[row.slug]
        local item = { id = row.id, slug = row.slug, index = row.index, badges = row.badges or badges or 0, image = row.image }
        if row.slug then out.bySlug[row.slug] = item end
        out.more[#out.more + 1], out.byNumber[row.index], out.byId[row.id] = item, item, item
        if row.sold == "power" then balls[#balls + 1] = item elseif row.sold then out.soldHeld[#out.soldHeld + 1] = item end
      else opts.log:warn("Gen 4 beta: %s: %s", row.id, tostring(ok and why or done)) end
    end
  end
  out.sold = sold("evo")
  out.soldPower = sold("power")
  for i, item in ipairs(balls) do table.insert(out.soldPower, i, item) end
  for _, item in ipairs(sold("held")) do out.soldHeld[#out.soldHeld + 1] = item end
  return out
end

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- The pictures of register's items, 24 x 24 in the middle of 32 x 32. opts: items, cells, path, log.
-- Returns id -> ImageData (nil where there is nothing to draw with).
function Items.painter(opts)
  local atlases = {}
  return function(id)
    local item = opts.items.byNumber[id]
    local held, image = item.icon, item.image
    local cell = held and { x = held % 16 * 24, y = floor(held / 16) * 24 } or opts.cells.cells[id]
    if not ((cell or image) and love and love.image and love.graphics) then return nil end
    local size = opts.cells.size
    local data, margin = love.image.newImageData(32, 32), (32 - size) / 2
    if image then data:paste(image(), margin, margin, 0, 0, size, size)
    else
      local name = held and "held_icons" or "icons"
      atlases[name] = atlases[name] or love.image.newImageData(opts.path .. "/assets/items/" .. name .. ".png")
      data:paste(atlases[name], margin, margin, cell.x, cell.y, size, size)
    end
    return data
  end
end

-- The same as pictures to draw: id -> image, or false.
function Items.pictures(opts)
  local images, paint = {}, Items.painter(opts)
  return function(id)
    if images[id] ~= nil then return images[id] end
    images[id] = false
    local ok, err = pcall(function()
      local data = paint(id)
      if not data then return end
      images[id] = love.graphics.newImage(data)
      images[id]:setFilter("nearest", "nearest")
    end)
    if not ok then opts.log:warn("Gen 4 beta: item pictures: %s", tostring(err)) end
    return images[id]
  end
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
        for _, item in ipairs(hub.items[Items.COUNTERS[clerk]] or {}) do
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
  hub.items, hub.icon = opts.items, Items.pictures(opts)
  return function() if hub.items == opts.items then hub.items, hub.icon = nil, nil end end
end

return Items
