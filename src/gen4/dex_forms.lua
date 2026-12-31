-- The forms this mod adds, on the FORMS page of the DS games' own Pokédex: after the forms and sexes the game lists
-- itself, each with its picture from both sides, its icon, its name and how it is reached. They are looked at only:
-- the page's choice of a form for the list goes to the save, so one of ours is never kept there.
--
-- An entry of ours has FORM + its species number for a form, and the wraps below draw that species instead.
local Page = {}
local FORM = 100000

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("the engine has no " .. name, 0) end
  module[name] = build(original)
end

-- "GALARIAN" -> "Galarian", "10%" -> "10%"
local function words(text)
  if text == "PHD" then return "Ph. D." end
  return (text:lower():gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end))
end

-- opts: DexForms (src/dex_forms.lua), reg (species.lua's), last (the cartridge's own species), hints (Forms.hints), megas (data/gimmicks.lua's:
-- reached with their stone).
-- Returns { [species number] = { { slot, name, hint }, ... } }.
function Page.list(opts)
  local rows, out, stones = {}, {}, {}
  for _, m in ipairs(opts.megas or {}) do stones[m.form] = m.stone and "HOLD " .. m.stone:gsub("_", " ") end
  for _, list in ipairs({ opts.reg.forms, opts.reg.battle }) do for _, r in ipairs(list) do rows[#rows + 1] = r end end
  table.sort(rows, function(a, b) return a.slot < b.slot end)
  for dex, forms in pairs(opts.DexForms.byDex(rows)) do
    local base = dex <= opts.last and dex or opts.reg.byDex[dex] and opts.reg.byDex[dex].slot
    if base then
      out[base] = {}
      for i, r in ipairs(forms) do
        out[base][i] = { slot = r.slot, name = words(opts.DexForms.label(r)), hint = (stones[r.id] or opts.hints[r.id]) and words(stones[r.id] or opts.hints[r.id]) }
      end
    end
  end
  return out
end

local function heartgold(hub, require)
  local Data, Kit = require("src.core.game4.dex.Data"), require("src.core.game4.dex.Kit")
  local Dex, Forms = require("src.core.game4.Dex"), require("src.core.game4.dex.Forms")
  wrap(Data, "forms", function(original)
    return function(self, species)
      local out = original(self, species)
      for _, row in ipairs(hub.on and hub.on[species] or {}) do
        out[#out + 1] = { form = FORM + row.slot, female = false, name = row }
      end
      return out
    end
  end)
  wrap(Dex, "message", function(original)
    return function(self, id, ...)
      if type(id) == "table" then return id.name end
      return original(self, id, ...)
    end
  end)
  for _, name in ipairs({ "icon", "picture", "lift" }) do
    wrap(Kit, name, function(original)
      return function(self, species, form, ...)
        if type(form) == "number" and form >= FORM then species, form = form - FORM, 0 end
        return original(self, species, form, ...)
      end
    end)
  end
  wrap(Forms.page, "upper", function(original)
    return function(self, kit)
      original(self, kit)
      local entry = self.forms[(self.shown or 0) + 1]
      local hint = entry and type(entry.name) == "table" and entry.name.hint
      if hint then kit:print(hint, 128, 168, 18, 1, 2, 1, "center") end
    end
  end)
end

local function black(hub, require)
  local Forms, Info = require("src.core.game5.menu.DexForms"), require("src.core.game5.menu.DexInfo")
  local Text, Battle = require("src.core.game5.Text"), require("src.core.game5.Battle")
  local names = {}
  hub.names = names
  local METRIC = 244 -- the names of the forms
  wrap(Forms, "entries", function(original)
    return function(g, id)
      local list, at = original(g, id)
      for _, row in ipairs(hub.on and hub.on[id] or {}) do
        names[FORM + row.slot] = row.name
        list[#list + 1] = { form = FORM + row.slot, look = 1, shiny = false, group = "ndx" .. row.slot, kind = "form",
          gender = 0, hint = row.hint }
      end
      return list, at
    end
  end)
  wrap(Info, "metric", function(original)
    return function(g, id, form, ...)
      if form and form >= FORM then return form end
      return original(g, id, form, ...)
    end
  end)
  wrap(Text, "get", function(original)
    return function(self, bank, line, ...)
      if bank == METRIC and names[line] then return names[line] end
      return original(self, bank, line, ...)
    end
  end)
  wrap(Info, "mon", function(original)
    return function(g, id, form, look)
      if form and form >= FORM then id, form = form - FORM, 0 end
      return original(g, id, form, look)
    end
  end)
  wrap(Battle, "icon", function(original)
    return function(self, mon, ...)
      if type(mon) == "table" and (tonumber(mon.form) or 0) >= FORM then
        mon = { id = mon.form - FORM, form = 0, gender = mon.gender }
      end
      return original(self, mon, ...)
    end
  end)
  -- the page keeps the form it stops at for the list
  wrap(Forms, "update", function(original)
    return function(g, s)
      local key = tostring(s.list[s.index])
      local before = g.player.dexShown and g.player.dexShown[key]
      original(g, s)
      local now = g.player.dexShown and g.player.dexShown[key]
      if now and (now.form or 0) >= FORM then g.player.dexShown[key] = before end
    end
  end)
  wrap(Forms, "draw", function(original)
    return function(g, s, a, upper)
      original(g, s, a, upper)
      local entry = upper and hub.on and s.forms[s.first]
      if entry and entry.hint then
        -- (right of the icon: 106 wide. A longer one goes without its first word)
        local hint, wide = entry.hint, g.font:width(entry.hint)
        if wide > 107 then hint = hint:gsub("^%a+ ", "") wide = g.font:width(hint) end
        require("src.core.game5.menu.DexDetail").put(g, hint, math.max(184, 145 + math.ceil(wide / 2)), 112, { color = { 1, 1, 1 }, shadow = { 0.65, 0.65, 0.68 } }, "center")
        love.graphics.setColor(1, 1, 1)
      end
    end
  end)
end

-- list: Page.list's. Each returns the function that ends it.
local function start(home, list, build)
  local hub = home.__ndxPage
  if not hub then
    hub = {}
    home.__ndxPage = hub
    build(hub)
  end
  hub.on = list
  return function()
    if hub.on ~= list then return end
    hub.on = nil
    for key in pairs(hub.names or {}) do hub.names[key] = nil end
  end
end
function Page.heartgold(require, list)
  return start(require("src.core.game4.dex.Forms"), list, function(hub) heartgold(hub, require) end)
end
function Page.black(require, list)
  return start(require("src.core.game5.menu.DexForms"), list, function(hub) black(hub, require) end)
end

return Page
