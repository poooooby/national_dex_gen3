-- The Dynamax marks on the Pokemon summary (src/dynamax.lua): Sword / Shield show a Pokemon's
-- Dynamax Level as a gauge of ten and its Gigantamax Factor by the Dynamax icon. Drawn here over the
-- game's own summary, in its 240 x 160 space, after each skin's draw: FireRed / LeafGreen's
-- (src/ui/game3/summary_menu.lua SummaryMenu.draw), Emerald's (rse/summary_menu.lua
-- RseSummary.draw) and Ruby / Sapphire's (rs/summary_menu.lua S.draw). The engine has no summary
-- hook, so each draw is wrapped; Emerald's and Ruby / Sapphire's are rebuilt by src/type_icons.lua,
-- so this installs after it. The gauge on the info page with the icon beside it; the icon in the
-- picture's corner on the other pages; neither on an egg, nor the gauge for a Pokemon that cannot
-- Dynamax. The PC's hovered Pokemon (every game's) shows the icon too (DS.installPc).
--   DS.install({ which = "frlg" | "rse" | "rs", dynamax = Dx, require, icon = Image }) -> true | false, why
--   DS.drawMarks(mon, spot, page)   (spot = DS.SPOTS[which]; drivers)
--   DS.extra = fn(G, mon, at, page)  another mark, drawn after these on every page and on the PC
--                                    (at = spot.tera / DS.PC_TERA: its top left; src/gimmicks' Tera Type)

local DS = {}

-- where the marks go, per skin: the icon's top left in the picture's frame (`gmax`); the gauge's top
-- left, its label over the bar ("stack") or beside it ("row"), the label's ink; Emerald's and Ruby /
-- Sapphire's gauge sits in the strip under the level, where the status shows - with a status it
-- moves into the picture frame's foot, the bar alone (`busy`)
-- The Gigantamax Factor is the Dynamax icon (assets/ui/icon_dynamax.png): beside the gauge on the info
-- page (`icon`, `busyIcon` with the gauge in the frame), in the picture frame's corner on the others
-- (`gmax`); `ICON` its size
DS.ICON = 12
DS.SPOTS = {
  -- (FireRed / LeafGreen's: the frame's bottom left, mirroring the Poke Ball in its bottom right -
  -- the ball 12 x 12 at 100..111 x 82..93 inside the frame's 4..116 x ..94)
  frlg = { gmax = { 9, 82 }, gauge = { 8, 143, "row" }, icon = { 105, 139 }, ink = { 0.25, 0.25, 0.3 }, infoPage = 0,
    note = { 7, 34, 106 }, tera = { 24, 82, 12 } },
  rse = { gmax = { 11, 35 }, gauge = { 5, 145, "stack" }, icon = { 61, 145 }, ink = { 0.94, 0.97, 0.94 },
    busy = { 11, 88 }, busyIcon = { 62, 84, 10 }, infoPage = 0, note = { 9, 39, 62 }, tera = { 57, 35, 12 } },
  rs = { gmax = { 11, 35 }, gauge = { 5, 145, "stack" }, icon = { 61, 145 }, ink = { 0.3, 0.22, 0.42 },
    busy = { 11, 88 }, busyIcon = { 62, 84, 10 }, infoPage = 0, note = { 9, 39, 62 }, tera = { 57, 35, 12 } },
}

-- ------- a 3 x 5 pixel font (the marks' own: the game's font has no room for them)
local GLYPH = {
  ["G"] = { "111", "100", "101", "101", "111" }, ["M"] = { "101", "111", "111", "101", "101" },
  ["A"] = { "010", "101", "111", "101", "101" }, ["X"] = { "101", "101", "010", "101", "101" },
  ["D"] = { "110", "101", "101", "101", "110" }, ["Y"] = { "101", "101", "010", "010", "010" },
  ["N"] = { "111", "101", "101", "101", "101" }, ["L"] = { "100", "100", "100", "100", "111" },
  ["V"] = { "101", "101", "101", "101", "010" }, ["-"] = { "000", "000", "111", "000", "000" },
  [" "] = { "000", "000", "000", "000", "000" },
  ["B"] = { "110", "101", "110", "101", "110" }, ["C"] = { "111", "100", "100", "100", "111" },
  ["E"] = { "111", "100", "110", "100", "111" }, ["F"] = { "111", "100", "110", "100", "100" },
  ["H"] = { "101", "101", "111", "101", "101" }, ["I"] = { "111", "010", "010", "010", "111" },
  ["J"] = { "001", "001", "001", "101", "111" }, ["K"] = { "101", "101", "110", "101", "101" },
  ["O"] = { "111", "101", "101", "101", "111" }, ["P"] = { "111", "101", "111", "100", "100" },
  ["Q"] = { "111", "101", "101", "111", "001" }, ["R"] = { "110", "101", "110", "101", "101" },
  ["S"] = { "011", "100", "010", "001", "110" }, ["T"] = { "111", "010", "010", "010", "010" },
  ["U"] = { "101", "101", "101", "101", "111" }, ["W"] = { "101", "101", "111", "111", "101" },
  ["Z"] = { "111", "001", "010", "100", "111" }, ["."] = { "000", "000", "000", "000", "010" },
  ["'"] = { "010", "010", "000", "000", "000" },
  ["0"] = { "111", "101", "101", "101", "111" }, ["1"] = { "010", "110", "010", "010", "111" },
  ["2"] = { "111", "001", "111", "100", "111" }, ["3"] = { "111", "001", "111", "001", "111" },
  ["4"] = { "101", "101", "111", "001", "001" }, ["5"] = { "111", "100", "111", "001", "111" },
  ["6"] = { "111", "100", "111", "101", "111" }, ["7"] = { "111", "001", "001", "001", "001" },
  ["8"] = { "111", "101", "111", "101", "111" }, ["9"] = { "111", "101", "111", "001", "111" },
}
local function textWidth(s) return #s * 4 - 1 end
local function pixelText(G, s, x, y)
  for i = 1, #s do
    local g = GLYPH[s:sub(i, i)] or GLYPH[" "]
    for row = 1, 5 do
      local line = g[row]
      for col = 1, 3 do
        if line:sub(col, col) == "1" then G.rectangle("fill", x + (i - 1) * 4 + col - 1, y + row - 1, 1, 1) end
      end
    end
  end
end

DS.RED = { 0.86, 0.1, 0.24 }
DS.DARK = { 0.3, 0.02, 0.08 }
DS.ORANGE = { 1, 0.56, 0.08 }
DS.EMPTY = { 0.33, 0.33, 0.4 }

-- the Gigantamax Factor's mark: the Dynamax icon (DS.icon, set by install), `size` px at (x, y);
-- the G-MAX plate below stands in without it
DS.icon = nil
function DS.drawIcon(G, x, y, size)
  local img = DS.icon
  if not img then return DS.drawGmax(G, x, y) end
  size = size or DS.ICON
  local k = size / img:getWidth()
  G.setColor(1, 1, 1, 1)
  G.draw(img, x, y, 0, k, k)
end

-- the G-MAX mark: a red cloud-cornered plate with white letters (25 x 9)
function DS.drawGmax(G, x, y)
  local w, h = textWidth("G-MAX") + 6, 9
  G.setColor(DS.DARK)
  G.rectangle("fill", x + 1, y, w - 2, h)
  G.rectangle("fill", x, y + 1, w, h - 2)
  G.setColor(DS.RED)
  G.rectangle("fill", x + 1, y + 1, w - 2, h - 2)
  -- (the cloud's bumps over the top)
  G.setColor(DS.DARK)
  G.rectangle("fill", x + 4, y - 1, 4, 1); G.rectangle("fill", x + 12, y - 1, 5, 1)
  G.setColor(1, 1, 1, 1)
  pixelText(G, "G-MAX", x + 3, y + 2)
  return w, h
end

-- the Dynamax Level gauge: "DYNAMAX LV" and ten segments, the level's filled orange; layout
-- "stack" (label over the bar), "row" (beside it) or "bar" (the bar alone)
local GAUGE_INK = { 0.2, 0.2, 0.25 }
function DS.drawGauge(G, x, y, level, layout, ink)
  local bx, by = x, y
  if layout ~= "bar" then
    G.setColor(ink or GAUGE_INK)
    pixelText(G, "DYNAMAX LV", x, y)
    if layout == "row" then bx, by = x + textWidth("DYNAMAX LV") + 4, y - 0.5
    else by = y + 7 end
  end
  G.setColor(0.12, 0.12, 0.16, 1)
  G.rectangle("fill", bx, by, 10 * 5 + 1, 6)
  for i = 1, 10 do
    G.setColor(i <= level and DS.ORANGE or DS.EMPTY)
    G.rectangle("fill", bx + 1 + (i - 1) * 5, by + 1, 4, 4)
  end
  G.setColor(1, 1, 1, 1)
end

-- A line about the Pokemon's form (src/forms: "5 DAYS LEFT" for a form that ends by itself, "WITH
-- RESHIRAM" for a fused one), on a dark plate at the top of the picture's frame, on every page.
-- DS.note(mon) -> the words or nil (set by install's `note`); spot.note = the plate's top left
-- and the width it may take
DS.note = nil
-- (the plate's words as last shaped: the same note is drawn every frame of a summary)
local noteIn, noteMax, noteOut = nil, nil, nil
function DS.drawNote(G, text, x, y, maxW)
  if text ~= noteIn or maxW ~= noteMax then
    local shaped = tostring(text):upper()
    local most = math.floor(((maxW or 104) - 5) / 4)
    if #shaped > most then shaped = shaped:sub(1, most - 1) .. "." end
    noteIn, noteMax, noteOut = text, maxW, shaped
  end
  text = noteOut
  local w = textWidth(text) + 6
  G.setColor(0.08, 0.08, 0.12, 0.85)
  G.rectangle("fill", x + 1, y, w - 2, 9)
  G.rectangle("fill", x, y + 1, w, 7)
  G.setColor(1, 1, 1, 1)
  pixelText(G, text, x + 3, y + 2)
  return w, 9
end

local Dx = nil

-- The engine modules the marks read, looked up once per require (a summary draws every frame):
-- moduleOf(req, name) -> the module, or nil (the miss is kept too, as false)
local resolved = setmetatable({}, { __mode = "k" })
local function moduleOf(req, name)
  local mods = resolved[req]
  if not mods then
    mods = {}
    resolved[req] = mods
  end
  local m = mods[name]
  if m == nil then
    local ok, got = pcall(req, name)
    m = ok and got or false
    mods[name] = m
  end
  return m or nil
end

local function isEgg(mon, req)
  local Pokemon = moduleOf(req, "src.core.game3.pokemon")
  if Pokemon and Pokemon.isEgg then
    local okE, e = pcall(Pokemon.isEgg, mon)
    if okE then return e == true end
  end
  return false
end

-- the marks for one Pokemon on one page (in the summary's own space)
function DS.drawMarks(mon, spot, page, req)
  if not (Dx and type(mon) == "table" and spot and love and love.graphics) then return end
  req = req or require
  if isEgg(mon, req) then return end
  local G = love.graphics
  local pr, pg, pb, pa = G.getColor()
  if DS.note and spot.note then
    local okN, words = pcall(DS.note, mon)
    if okN and words then DS.drawNote(G, words, spot.note[1], spot.note[2], spot.note[3]) end
  end
  local gmax = Dx.canGigantamax(mon)
  if page == spot.infoPage and Dx.canDynamax(mon) then
    -- the gauge, and the icon beside it
    local SD = moduleOf(req, "src.core.game3.summary_data")
    local ailing = false
    if spot.busy and SD and SD.statusAilment then
      local okA, a = pcall(SD.statusAilment, mon)
      ailing = okA and (tonumber(a) or 0) > 0
    end
    if ailing then
      DS.drawGauge(G, spot.busy[1], spot.busy[2], Dx.level(mon), "bar")
      if gmax then DS.drawIcon(G, spot.busyIcon[1], spot.busyIcon[2], spot.busyIcon[3]) end
    else
      DS.drawGauge(G, spot.gauge[1], spot.gauge[2], Dx.level(mon), spot.gauge[3], spot.ink)
      if gmax then DS.drawIcon(G, spot.icon[1], spot.icon[2]) end
    end
  elseif gmax then
    DS.drawIcon(G, spot.gmax[1], spot.gmax[2])
  end
  if DS.extra and spot.tera then pcall(DS.extra, G, mon, spot.tera, page) end
  G.setColor(pr, pg, pb, pa)
end

-- the PC (every game's: src/ui/game3/pc_chrome.lua drawLeftDataPanel, the hovered Pokemon's picture
-- centred on (40, 48)): the G-MAX mark in the picture's top left corner
DS.PC_GMAX = { 11, 20 }
DS.PC_TERA = { 57, 20, 12 }
-- (a named function handed to pcall: a closure made per frame would stop the JIT)
local function pcMark(mon, req)
  if isEgg(mon, req) then return end
  local G = love.graphics
  local pr, pg, pb, pa = G.getColor()
  if Dx.canGigantamax(mon) then DS.drawIcon(G, DS.PC_GMAX[1], DS.PC_GMAX[2], 12) end
  if DS.extra then pcall(DS.extra, G, mon, DS.PC_TERA, nil) end
  G.setColor(pr, pg, pb, pa)
end
function DS.installPc(req)
  local ok, Pc = pcall(req, "src.ui.game3.pc_chrome")
  if not (ok and type(Pc) == "table" and Pc.drawLeftDataPanel) or Pc._ndxDynamax then return false end
  local orig = Pc.drawLeftDataPanel
  Pc.drawLeftDataPanel = function(mon, ...)
    local r = orig(mon, ...)
    if Dx and type(mon) == "table" and love and love.graphics then
      pcall(pcMark, mon, req)
    end
    return r
  end
  Pc._ndxDynamax = true
  return true
end

function DS.install(opts)
  Dx = opts.dynamax
  DS.icon = opts.icon or DS.icon
  DS.note = opts.note or DS.note
  local req = opts.require or require
  local which = opts.which
  local spot = DS.SPOTS[which]
  if Dx then DS.installPc(req) end
  if not (Dx and spot) then return false, "no skin" end
  if which == "frlg" then
    local ok, Sm = pcall(req, "src.ui.game3.summary_menu")
    if not (ok and type(Sm) == "table" and Sm.draw) or Sm._ndxDynamax then return false, "no FRLG summary" end
    local orig = Sm.draw
    Sm.draw = function(...)
      local r = orig(...)
      if Sm.open and not Sm._nativeDelegate and not (Sm._slide and Sm._slide.active) then
        local mon = Sm._party and Sm._party[Sm._cursor]
        pcall(DS.drawMarks, mon, spot, Sm._page, req)
      end
      return r
    end
    Sm._ndxDynamax = true
    return true
  elseif which == "rse" then
    local ok, Rse = pcall(req, "src.ui.game3.rse.summary_menu")
    if not (ok and type(Rse) == "table" and Rse.draw) or Rse._ndxDynamax then return false, "no Emerald summary" end
    local orig = Rse.draw
    Rse.draw = function(Sm, ...)
      local r = orig(Sm, ...)
      Sm = Sm or moduleOf(req, "src.ui.game3.summary_menu")
      if Sm and Sm.open then
        local mon = Sm._loaded or (Sm._party and Sm._party[Sm._cursor])
        local page = Rse.page and select(2, pcall(Rse.page, Sm)) or Sm._page
        pcall(DS.drawMarks, mon, spot, page, req)
      end
      return r
    end
    Rse._ndxDynamax = true
    return true
  elseif which == "rs" then
    local ok, S = pcall(req, "src.ui.game3.rs.summary_menu")
    if not (ok and type(S) == "table" and S.draw) or S._ndxDynamax then return false, "no Ruby / Sapphire summary" end
    local orig = S.draw
    S.draw = function(...)
      local r = orig(...)
      if S.open and not S._pageTask and S._state == "normal" then
        local mon = S._loaded or (S._party and S._party[S._cursor])
        pcall(DS.drawMarks, mon, spot, S._page, req)
      end
      return r
    end
    S._ndxDynamax = true
    return true
  end
  return false, "unknown skin"
end

return DS
