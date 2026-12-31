-- Dynamax on HeartGold / SoulSilver: a Pokémon's Dynamax Level and Gigantamax Factor, the items that
-- change them (src/dynamax.lua's rules and words) and their marks in the Summary. Max Raids reads and
-- writes them through exports.dynamax, as on the Gen 3 games.
--
-- This engine's Pokémon have no bag for mods, so the marks are kept in this mod's part of the save, by the
-- Pokémon's personality. It stays through an evolution, the Boxes and a trade, and a battle's copy
-- (`pid`) and a raid's (`personality`) carry it too, so all of them have the same marks.
local Marks = {}
local KEY = "dynamaxMarks"
-- the pocket and picture each item starts from
local BASE = { DYNAMAX_CANDY = "RARE_CANDY" }
local HELD = "PROTECTOR"
local NAMES = { DYNAMAX_CANDY = "DynamaxCandy", MAX_MUSHROOMS = "MaxMushrooms", MAX_HONEY = "Max Honey",
  DYNAMAX_CRYSTAL = "DynmxCrystal" }

-- opts: Dynamax (src/dynamax.lua), data (data/dynamax.lua), mod, row(slot) -> { id, baseDex, form? } of a
-- species of ours | nil, name(record) -> what it is called, speciesOf(record) (else its `species`)
function Marks.new(opts)
  local mod = opts.mod
  -- src/dynamax.lua asks the Gen 3 engine about a Pokémon: the same questions, answered here
  local pokemon = {
    speciesOf = opts.speciesOf or function(mon) return mon.species end,
    national = function(slot) local row = opts.row(slot) return row and row.baseDex or slot end,
    displayMonName = opts.name,
    isEgg = function(mon) return mon.egg == true end,
  }
  local Dx = opts.Dynamax(mod, { data = opts.data,
    formIdOf = function(slot) local row = opts.row(slot) return row and row.form and row.id or nil end,
    require = function(name)
      if name == "src.core.game3.pokemon" then return pokemon end
      error("not on this game", 0)
    end })

  local function keyOf(mon)
    local pid = type(mon) == "table" and tonumber(mon.pid or mon.personality)
    return pid and pid > 0 and ("%d"):format(pid) or nil
  end
  local function marks(mon)
    local key, all = keyOf(mon), mod.save:get(KEY)
    local row = key and type(all) == "table" and all[key]
    return type(row) == "table" and row or nil
  end
  local function mark(mon, field, value)
    local key, all = keyOf(mon), mod.save:get(KEY)
    if not key then return false end
    if type(all) ~= "table" then all = {} end
    local row = type(all[key]) == "table" and all[key] or {}
    row[field] = value
    all[key] = next(row) and row or nil
    mod.save:set(KEY, all)
    return true
  end
  local most = opts.data.MAX_LEVEL
  local function clamp(n) return math.max(0, math.min(most, math.floor(tonumber(n) or 0))) end
  function Dx.level(mon) local row = marks(mon) return clamp(row and row.level) end
  function Dx.setLevel(mon, n)
    n = clamp(n)
    return mark(mon, "level", n > 0 and n or nil) and n or nil
  end
  function Dx.hasFactor(mon) local row = marks(mon) return row ~= nil and row.factor == true end
  function Dx.setFactor(mon, on)
    if not mark(mon, "factor", on and true or nil) then return nil end
    return on and true or false
  end
  -- the Tera Type Tera Shards gave it, kept with them
  function Dx.tera(mon) local row = marks(mon) return row and row.tera or nil end
  function Dx.setTera(mon, kind) return mark(mon, "tera", kind) end
  return Dx
end

-- The items as src/gen4/items.lua registers them. Inventory: the engine's; effects: the registry of item
-- effects; path: this mod's folder.
function Marks.items(Dx, opts)
  local function used(use)
    return function(ctx)
      local p = ctx.game.player
      local result, texts = use(ctx.target, function(id) return opts.Inventory.count(p, id) end,
        function(id, n) if n > 0 then opts.Inventory.remove(p, id, n) end end)
      -- the lines are broken for the older games' box
      for i, text in ipairs(texts or {}) do texts[i] = text:gsub("\n", " ") end
      return result, texts
    end
  end
  local USE = { DYNAMAX_CANDY = used(Dx.useCandy), MAX_MUSHROOMS = used(Dx.useSoup) }
  local out = {}
  for _, item in ipairs(Dx.ITEMS) do
    if USE[item.id] then
      opts.effects:register(item.id, { use = USE[item.id], needsTarget = true, field = true, battle = false })
    end
    out[#out + 1] = { id = item.id, index = item.index, name = NAMES[item.id], description = item.description,
      price = item.price, base = BASE[item.id] or HELD, effect = USE[item.id] and item.id,
      image = function()
        return love.image.newImageData(opts.path .. "/assets/items/dynamax/" .. item.id:lower() .. ".png")
      end }
  end
  return out
end

-- The Summary's upper screen: the gauge on the Trainer Memo's page, and the Dynamax icon of one that
-- Gigantamaxes in the corner of its picture on every page. Look: src/dynamax_summary.lua.
Marks.GAUGE, Marks.ICON, Marks.TERA = { 93, 172 }, { 162, 132 }, { 162, 146 }
-- opts.tera(record, x, y): draws the icon of its Tera Type
function Marks.install(Dx, opts)
  local Page = opts.require("src.core.game4.summary.Page")
  local hub = Page.__ndxDynamax
  if not hub then
    hub = {}
    Page.__ndxDynamax = hub
    local original = Page.upper
    if type(original) ~= "function" then error("no summary page", 0) end
    function Page.upper(self, kit)
      original(self, kit)
      if hub.draw then hub.draw(self) end
    end
  end
  local Look = opts.Look
  local ok, icon = pcall(function() return love.graphics.newImage(opts.path .. "/assets/ui/icon_dynamax.png") end)
  Look.icon = ok and icon or nil
  local ink = { 0.25, 0.25, 0.3 }
  local function draw(self)
    local record = self.record
    if self.mon.egg then return end
    local g = love.graphics
    if opts.tera then opts.tera(record, Marks.TERA[1], Marks.TERA[2]) end
    if not Dx.canDynamax(record) then return end
    if Dx.canGigantamax(record) then Look.drawIcon(g, Marks.ICON[1], Marks.ICON[2]) end
    -- (the Shiny Leaves of a Pokémon that has them are in its place)
    if self.page == 0 and (record.shinyLeaves or 0) == 0 then
      Look.drawGauge(g, Marks.GAUGE[1], Marks.GAUGE[2], Dx.level(record), "stack", ink)
    end
    g.setColor(1, 1, 1, 1)
  end
  hub.draw = draw
  return function() if hub.draw == draw then hub.draw = nil end end
end

return Marks
