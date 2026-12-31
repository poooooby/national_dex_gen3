-- The Dynamax marks in Black / White's Summary: on the upper screen the gauge, above the Trainer
-- Memo (whose longest text fills its page); on the lower the Dynamax icon of one that Gigantamaxes, by its
-- picture. Look: src/dynamax_summary.lua.
local Marks = {}
Marks.GAUGE, Marks.ICON, Marks.TERA = { 33, 31 }, { 188, 122 }, { 174, 122 }

-- opts: Dynamax (src/gen4/dynamax.lua's Marks.new), Look, path, require, tera(mon, x, y) (draws the icon of its Tera Type). Returns a function that ends it.
function Marks.install(opts)
  local View = opts.require("src.core.game5.menu.SummaryView")
  local Dx, Look = opts.Dynamax, opts.Look
  local hub = View.__ndxDynamax
  if not hub then
    hub = {}
    -- the Summary keeps both functions under its own names
    local Summary = opts.require("src.core.game5.menu.Summary")
    for _, name in ipairs({ "upper", "draw" }) do
      local original = View[name]
      if type(original) ~= "function" then error("no summary " .. name, 0) end
      local function wrapped(g)
        original(g)
        if hub[name] then hub[name](g) end
      end
      if Summary[name] == original then Summary[name] = wrapped end
      View[name] = wrapped
    end
    View.__ndxDynamax = hub
  end
  local ok, icon = pcall(function() return love.graphics.newImage(opts.path .. "/assets/ui/icon_dynamax.png") end)
  Look.icon = ok and icon or nil
  local ink = { 1, 1, 1 }
  local function shown(s) return s and s.mon and not s.mon.egg and Dx.canDynamax(s.mon) end
  local function upper(g)
    local s = g.service
    if not shown(s) or s.select or s.page ~= 0 then return end
    Look.drawGauge(love.graphics, Marks.GAUGE[1], Marks.GAUGE[2], Dx.level(s.mon), "row", ink)
  end
  local function draw(g)
    local s = g.service
    if opts.tera and s and s.mon and not s.mon.egg and not s.reading and not s.learn then
      opts.tera(s.mon, Marks.TERA[1], Marks.TERA[2])
      love.graphics.setColor(1, 1, 1, 1)
    end
    if not shown(s) or s.reading or s.learn or not Dx.canGigantamax(s.mon) then return end
    Look.drawIcon(love.graphics, Marks.ICON[1], Marks.ICON[2])
    love.graphics.setColor(1, 1, 1, 1)
  end
  hub.upper, hub.draw = upper, draw
  return function() if hub.upper == upper then hub.upper, hub.draw = nil, nil end end
end

return Marks
