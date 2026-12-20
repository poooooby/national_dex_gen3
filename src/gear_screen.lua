-- Kanto Gear's move screen, themed while a battle gimmick is picked (its Gear Link build's
-- battleUi.registerMoveScreen; a Gear without it keeps its own screen). With Mega Evolution, Ultra
-- Burst, Z-Power or Terastallization picked (or Galar Rising's Dynamax), the Gear's GEAR and FULL
-- GEAR move screens hand their drawing to this one, which draws the Gear's own pieces (its team strip
-- or status cards, its move cards in their type colours) over a backdrop of the change and trims the
-- cards to match, with the button over the strip's VS lit and its icon moving:
--
--   mega     a rainbow keystone swirl; a gleam sweeps each card; the Mega symbol pulses
--   ultra    prism rays and a rainbow ring; light runs round each card's edge; the star turns
--   z        gold rays and rising sparks; a gold frame on each card (the Z-Moves); the crystal spins
--   tera     the Tera Type's facets, scrolling; facets shimmer on each card; its jewel sparkles
--   dynamax  red and pink clouds; a red glow round each card; the Dynamax icon pulses
--
-- Light or Dark and Pokégear or C-Gear: the backdrop is mixed with the skin's own ground and carries
-- its pattern (Pokégear's stripes, C-Gear's hex dots). It moves only while the Gear's UI motion is on
-- (its wantAmbient); off, it is a still picture. Taps are the Gear's own: the cards and the button
-- stand where its fixed rects are (screen.cards, screen.actionRect). Pictures come from the battle
-- gimmicks' atlas (src/gimmicks/gen3_ui.lua's U.pageOf). Each draw makes no tables or closures: the
-- Gear repaints its canvas up to S.FAST times a second while this animates.
local S = {}

S.FAST = 1 / 24    -- the repaint rate asked of the Gear while animating
S.HOLD = 0.5       -- how long each ask keeps it repainting

local sin, cos, floor, pi, max, min = math.sin, math.cos, math.floor, math.pi, math.max, math.min
local TAU = pi * 2

-- each change's colours: base (dark ground), light (light ground), glow (round the cards), trim
local THEMES = {
  mega = { base = { 0.20, 0.10, 0.36 }, light = { 0.90, 0.86, 0.98 }, glow = { 0.78, 0.56, 1.00 },
    trim = { 1.00, 1.00, 1.00 }, icon = "mega_icon" },
  ultra = { base = { 0.24, 0.20, 0.06 }, light = { 0.99, 0.96, 0.84 }, glow = { 1.00, 0.88, 0.46 },
    trim = { 1.00, 0.94, 0.70 }, icon = "icon_ultra" },
  z = { base = { 0.30, 0.18, 0.02 }, light = { 1.00, 0.93, 0.66 }, glow = { 1.00, 0.78, 0.18 },
    trim = { 1.00, 0.84, 0.24 }, icon = "icon_zcrystal" },
  tera = { base = { 0.10, 0.10, 0.14 }, light = { 0.92, 0.92, 0.96 }, glow = { 0.70, 0.90, 1.00 },
    trim = { 1.00, 1.00, 1.00 } },
  dynamax = { base = { 0.30, 0.03, 0.12 }, light = { 1.00, 0.86, 0.90 }, glow = { 1.00, 0.24, 0.44 },
    trim = { 1.00, 0.42, 0.56 } },
}
S.THEMES = THEMES

-- ------------------------------------------------------------------ colours (no tables per draw)

local ground, deep, glow, trim = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }
local BLACK, WHITE = { 0, 0, 0 }, { 1, 1, 1 }
local BUTTON_OPTS = { radius = 5, lip = 3, chamfer = 4 }

local function mixInto(out, a, b, k)
  out[1] = a[1] + (b[1] - a[1]) * k
  out[2] = a[2] + (b[2] - a[2]) * k
  out[3] = a[3] + (b[3] - a[3]) * k
  return out
end

local function copyInto(out, a)
  out[1], out[2], out[3] = a[1], a[2], a[3]
  return out
end

-- hue 0..1 -> r, g, b (full saturation and value, softened by `soft`)
local function hue(h, soft)
  h = (h % 1) * 6
  local i = floor(h)
  local f = h - i
  local r, g, b
  if i == 0 then r, g, b = 1, f, 0
  elseif i == 1 then r, g, b = 1 - f, 1, 0
  elseif i == 2 then r, g, b = 0, 1, f
  elseif i == 3 then r, g, b = 0, 1 - f, 1
  elseif i == 4 then r, g, b = f, 0, 1
  else r, g, b = 1, 0, 1 - f end
  soft = soft or 0
  return r + (1 - r) * soft, g + (1 - g) * soft, b + (1 - b) * soft
end

-- ------------------------------------------------------------------ state

local st = { key = nil, kind = nil, tera = nil, pattern = nil, ramp = nil, quads = {} }
S._state = st

-- the battle gimmicks' button module (src/gimmicks/gen3_ui.lua's U), looked up when asked
local function gimmickUi()
  local Ui = st.Ui
  local hub = Ui and rawget(Ui, "__ndxGimmickUi")
  return type(hub) == "table" and hub.U or nil
end

-- key -> kind (and the Tera Type), parsed once per change of key
local function parse(key)
  if key == st.key then return end
  st.key = key
  local kind, rest = tostring(key):match("^(%a+):?(.*)$")
  st.kind = THEMES[kind or ""] and kind or "mega"
  st.tera = st.kind == "tera" and rest ~= "" and rest:upper() or nil
  st.pattern = "pattern_" .. (st.tera or "STELLAR")
  st.ramp = nil
end

-- what the move screen shows now (Gear Link's active(ctx)): the picked change, or nil
function S.active()
  local U = gimmickUi()
  if not (U and U.card) then return nil end
  local ok, kind, on, t = pcall(U.card)
  if not (ok and kind and on) or not THEMES[kind] then return nil end
  if kind == "tera" then return "tera:" .. tostring(t or "STELLAR") end
  return kind
end

-- an atlas cell's page and quad, or nil
local function cell(name)
  local U = gimmickUi()
  local fx = U and U._state and U._state.fx
  local c = fx and fx.cells and fx.cells[name]
  local page = c and U.pageOf and U.pageOf(c.page)
  if not page then return nil end
  local q = st.quads[name]
  if not q then
    q = love.graphics.newQuad(c.x, c.y, c.w, c.h, page:getDimensions())
    st.quads[name] = q
  end
  return page, q, c.w, c.h
end
S.cell = cell

local function dynamaxIcon()
  if st.dmax == nil then
    local U = gimmickUi()
    local image = U and U._state and U._state.image
    local ok, img = false, nil
    if image then ok, img = pcall(image, "assets/ui/icon_dynamax.png") end
    st.dmax = ok and img or false
    if st.dmax then st.dmax:setFilter("linear", "linear") end
  end
  return st.dmax or nil
end

-- ------------------------------------------------------------------ the backdrops (240 x 216)

local W, Hh = 240, 216

local function skinPattern(G, H, t)
  local a = H.dark and 0.06 or 0.08
  if H.skinName == "cgear" then
    -- C-Gear: a field of hex dots, the brighter row drifting down
    local lit = floor(t * 3) % 14
    for row = 0, 14 do
      local y = row * 16 + 4
      local shift = (row % 2) * 8
      G.setColor(1, 1, 1, row == lit and a * 2.5 or a)
      for col = 0, 15 do G.rectangle("fill", col * 16 + shift + 3, y, 2, 2) end
    end
  else
    -- Pokégear: its diagonal stripes, scrolling slowly
    G.setColor(1, 1, 1, a)
    local off = (t * 6) % 16
    for k = -16, W + Hh, 16 do
      local x = k + off
      G.polygon("fill", x, 0, x + 6, 0, x + 6 - Hh, Hh, x - Hh, Hh)
    end
  end
end

local function fillGround(G, H, theme)
  local skinBg = H.colors and H.colors.bg
  if H.dark then
    copyInto(ground, theme.base)
    copyInto(deep, theme.base)
    deep[1], deep[2], deep[3] = deep[1] * 0.55, deep[2] * 0.55, deep[3] * 0.55
  else
    copyInto(ground, theme.light)
    mixInto(deep, theme.light, theme.glow, 0.35)
  end
  if type(skinBg) == "table" then mixInto(ground, ground, skinBg, 0.25) end
  -- (top to bottom: the ground, then deeper toward the cards)
  for band = 0, 7 do
    local k = band / 7
    G.setColor(ground[1] + (deep[1] - ground[1]) * k, ground[2] + (deep[2] - ground[2]) * k,
      ground[3] + (deep[3] - ground[3]) * k, 1)
    G.rectangle("fill", 0, band * 27, W, 28)
  end
end

local function backMega(G, H, t)
  -- a keystone swirl: rainbow arms turning about the strip's VS
  local cx, cy = 120, 108
  local arms, a0 = 10, t * 0.35
  local alpha = H.dark and 0.22 or 0.30
  for i = 0, arms - 1 do
    local base = a0 + i * TAU / arms
    local r, g, b = hue(i / arms + t * 0.05, H.dark and 0.15 or 0.35)
    G.setColor(r, g, b, alpha)
    local prevA, prevB, prevR = base, base + 0.16, 6
    for seg = 1, 7 do
      local rad = 6 + seg * 26
      local aa = base + seg * 0.30
      local bb = aa + 0.16 + seg * 0.015
      G.polygon("fill",
        cx + cos(prevA) * prevR, cy + sin(prevA) * prevR,
        cx + cos(aa) * rad, cy + sin(aa) * rad,
        cx + cos(bb) * rad, cy + sin(bb) * rad,
        cx + cos(prevB) * prevR, cy + sin(prevB) * prevR)
      prevA, prevB, prevR = aa, bb, rad
    end
  end
  -- a ring breathing out from the middle
  local page, q, w, h = cell("pulse")
  if page then
    local k = (t * 0.5) % 1
    local s = (0.6 + k * 2.4)
    G.setColor(1, 1, 1, (1 - k) * 0.45)
    G.draw(page, q, cx, cy, 0, s, s, w / 2, h / 2)
  end
end

local function rays(G, n, cx, cy, turn, r1, g1, b1, a1, r2, g2, b2, a2, width)
  for i = 0, n - 1 do
    local a = turn + i * TAU / n
    if i % 2 == 0 then G.setColor(r1, g1, b1, a1) else G.setColor(r2, g2, b2, a2) end
    G.polygon("fill", cx, cy, cx + cos(a - width) * 260, cy + sin(a - width) * 260,
      cx + cos(a + width) * 260, cy + sin(a + width) * 260)
  end
end

local function backUltra(G, H, t)
  local cx, cy = 120, 108
  local a = H.dark and 0.16 or 0.30
  rays(G, 18, cx, cy, t * 0.12, 1, 1, 1, a, 1, 0.86, 0.40, a, 0.09)
  local page, q, w, h = cell("tera_shine")
  if page then
    G.setColor(1, 1, 1, H.dark and 0.55 or 0.75)
    G.draw(page, q, cx, cy, t * 0.4, 1.3, 1.3, w / 2, h / 2)
  end
  page, q, w, h = cell("icon_ultra")
  if page then
    G.setColor(1, 1, 1, H.dark and 0.10 or 0.18)
    G.draw(page, q, cx, cy, -t * 0.15, 4.2, 4.2, w / 2, h / 2)
  end
end

local function backZ(G, H, t)
  local cx, cy = 120, 120
  local a = H.dark and 0.20 or 0.32
  rays(G, 16, cx, cy, -t * 0.10, 1, 0.82, 0.22, a, 1, 0.95, 0.70, a * 0.6, 0.11)
  local page, q, w, h = cell("z_particle")
  if page then
    for i = 0, 13 do
      local speed = 16 + (i * 7) % 13
      local y = Hh + 20 - ((t * speed + i * 37) % (Hh + 40))
      local x = (i * 53) % W + sin(t * 1.3 + i) * 6
      local s = 0.18 + (i % 4) * 0.06
      G.setColor(1, 0.92, 0.55, 0.85)
      G.draw(page, q, x, y, 0, s, s, w / 2, h / 2)
    end
  end
end

local function backTera(G, H, t)
  local page, q, w, h = cell(st.pattern)
  if not page then page, q, w, h = cell("pattern_PLAIN") end
  if page then
    local ox, oy = (t * 9) % w, (t * 5) % h
    G.setColor(1, 1, 1, H.dark and 0.55 or 0.80)
    for i = -1, 1 do
      for j = -1, 1 do G.draw(page, q, i * w + ox, j * h + oy) end
    end
  end
  -- a band of light sweeping across the facets
  local k = (t * 0.33) % 1.6
  local x = -80 + k * 260
  G.setColor(1, 1, 1, H.dark and 0.10 or 0.22)
  G.polygon("fill", x, 0, x + 34, 0, x + 34 - 90, Hh, x - 90, Hh)
end

local function backDynamax(G, H, t)
  local page, q, w, h = cell("particle")
  if not page then return end
  for i = 0, 10 do
    local speed = 5 + (i % 4) * 3
    local x = (i * 71 - t * speed) % (W + 120) - 60
    local y = 20 + (i * 47) % 190 + sin(t * 0.6 + i) * 6
    local s = 2.0 + (i % 3) * 0.9
    if i % 2 == 0 then G.setColor(1, 0.30, 0.48, H.dark and 0.32 or 0.40)
    else G.setColor(0.95, 0.18, 0.30, H.dark and 0.26 or 0.30) end
    G.draw(page, q, x, y, 0, s, s, w / 2, h / 2)
  end
end

-- ------------------------------------------------------------------ the card trims

local function clipTo(G, x, y, w, h)
  local sx, sy = G.transformPoint(x, y)
  local ex, ey = G.transformPoint(x + w, y + h)
  G.setScissor(sx, sy, max(0, ex - sx), max(0, ey - sy))
end

-- a point at distance d round a rect's edge
local function perimeter(x, y, w, h, d)
  local p = 2 * (w + h)
  d = d % p
  if d < w then return x + d, y end
  d = d - w
  if d < h then return x + w, y + d end
  d = d - h
  if d < w then return x + w - d, y + h end
  return x, y + h - (d - w)
end

local function trimCard(G, H, kind, x, y, w, h, t, slot)
  local face = h - 4
  if kind == "mega" then
    clipTo(G, x + 2, y + 2, w - 4, face - 2)
    local k = (t * 0.55 + slot * 0.21) % 1.5
    local gx = x - 40 + k * (w + 80) / 1.0
    G.setColor(1, 1, 1, 0.34)
    G.polygon("fill", gx, y, gx + 12, y, gx + 12 - face * 0.5, y + face, gx - face * 0.5, y + face)
    G.setScissor()
    local r, g, b = hue(t * 0.18 + slot * 0.25, 0.2)
    G.setColor(r, g, b, 0.9)
    G.rectangle("line", x + 0.5, y + 0.5, w - 1, face - 1, 6, 6)
  elseif kind == "ultra" then
    G.setColor(trim[1], trim[2], trim[3], 0.75)
    G.rectangle("line", x + 0.5, y + 0.5, w - 1, face - 1, 6, 6)
    local page, q, pw, ph = cell("particle")
    local run = 2 * (w + face)
    for k = 0, 1 do
      local px, py = perimeter(x, y, w, face, t * 90 + slot * 37 + k * run / 2)
      if page then
        G.setColor(1, 1, 1, 0.95)
        G.draw(page, q, px, py, 0, 0.42, 0.42, pw / 2, ph / 2)
      else
        G.setColor(1, 1, 1, 1)
        G.rectangle("fill", px - 1, py - 1, 3, 3)
      end
    end
  elseif kind == "z" then
    G.setLineWidth(2)
    G.setColor(trim[1], trim[2], trim[3], 1)
    G.rectangle("line", x + 1, y + 1, w - 2, face - 2, 6, 6)
    G.setLineWidth(1)
    -- (the frame's corners glint in turn)
    local c = floor(t * 2 + slot) % 4
    local cx = (c == 1 or c == 2) and x + w - 3 or x + 3
    local cy = c >= 2 and y + face - 3 or y + 3
    G.setColor(1, 1, 0.85, 0.9)
    G.polygon("fill", cx, cy - 4, cx + 1.5, cy, cx, cy + 4, cx - 1.5, cy)
    G.polygon("fill", cx - 4, cy, cx, cy - 1.5, cx + 4, cy, cx, cy + 1.5)
  elseif kind == "tera" then
    local page, q, pw, ph = cell(st.pattern)
    if page then
      clipTo(G, x + 3, y + 3, w - 6, face - 6)
      local shimmer = 0.16 + 0.10 * sin(t * 2.4 + slot)
      G.setColor(1, 1, 1, shimmer)
      local ox = (t * 14 + slot * 40) % pw
      G.draw(page, q, x - ox, y - 20)
      G.draw(page, q, x - ox + pw, y - 20)
      G.setScissor()
    end
    G.setColor(1, 1, 1, 0.8)
    G.rectangle("line", x + 0.5, y + 0.5, w - 1, face - 1, 6, 6)
    -- (a facet catches the light)
    local s = (t * 0.8 + slot * 0.37) % 1
    if s < 0.3 then
      local a = sin(s / 0.3 * pi)
      local px, py = x + 12 + (slot * 29) % (w - 24), y + 8 + (slot * 13) % 12
      G.setColor(1, 1, 1, a)
      G.polygon("fill", px, py - 5, px + 1.5, py, px, py + 5, px - 1.5, py)
      G.polygon("fill", px - 5, py, px, py - 1.5, px + 5, py, px, py + 1.5)
    end
  else
    local a = 0.65 + 0.35 * sin(t * 4 + slot)
    G.setLineWidth(2)
    G.setColor(trim[1], trim[2], trim[3], a)
    G.rectangle("line", x + 1, y + 1, w - 2, face - 2, 6, 6)
    G.setLineWidth(1)
  end
end

-- ------------------------------------------------------------------ the button's icon

local function drawIcon(G, kind, cx, cy, size, t)
  if kind == "tera" then
    local U = gimmickUi()
    local pulse = 1 + 0.08 * sin(t * 5)
    G.push()
    G.translate(cx, cy)
    G.scale(pulse, pulse)
    local drawn = U and U.drawTeraIcon and U.drawTeraIcon(st.tera or "STELLAR", -size / 2, -size / 2, size)
    G.pop()
    if drawn then
      -- (a sparkle on the jewel's shoulder)
      local s = (t * 1.2) % 1
      if s < 0.45 then
        local a = sin(s / 0.45 * pi)
        local px, py = cx + size * 0.32, cy - size * 0.30
        G.setColor(1, 1, 1, a)
        G.polygon("fill", px, py - 4, px + 1, py, px, py + 4, px - 1, py)
        G.polygon("fill", px - 4, py, px, py - 1, px + 4, py, px, py + 1)
      end
    end
    return drawn
  end
  if kind == "dynamax" then
    local img = dynamaxIcon()
    if not img then return false end
    local iw, ih = img:getDimensions()
    local k = size / max(iw, ih) * (1 + 0.10 * sin(t * 4))
    G.setColor(1, 1, 1, 1)
    G.draw(img, cx, cy, 0, k, k, iw / 2, ih / 2)
    return true
  end
  local page, q, w, h = cell(THEMES[kind].icon)
  if not page then return false end
  local k = size / max(w, h)
  G.setColor(1, 1, 1, 1)
  if kind == "mega" then
    local p = 1 + 0.10 * sin(t * 4)
    G.draw(page, q, cx, cy, 0, k * 1.15 * p, k * 1.15 * p, w / 2, h / 2)
  elseif kind == "ultra" then
    G.draw(page, q, cx, cy, t * 1.4, k, k, w / 2, h / 2)
  else
    -- (the crystal turning on its axis)
    local k2 = size * 1.35 / max(w, h)
    G.draw(page, q, cx, cy, 0, k2 * cos(t * 2.6), k2, w / 2, h / 2)
  end
  return true
end

local function drawButton(G, H, screen, kind, t)
  local r = screen.actionRect
  local button = screen.mon and screen.mon.actionButton
  if not (r and button) then return end
  -- a halo pulsing in the change's colour, then the key itself
  local a = 0.55 + 0.35 * sin(t * 4)
  G.setColor(glow[1], glow[2], glow[3], a)
  G.rectangle("fill", r.x - 2, r.y - 2, r.w + 4, r.h + 4, 7, 7)
  local pressed = H:beginPress(r.x, r.y, r.w, r.h)
  local ramp = st.ramp
  if ramp == nil then
    -- (the key's colours, made once a change: the Gear's own ramp of the glow, a shade down)
    local v4 = H.v4
    ramp = v4 and v4.rampOf and v4.rampOf({ glow[1] * 0.75, glow[2] * 0.75, glow[3] * 0.75, 1 }) or false
    st.ramp = ramp
  end
  local off = 0
  if ramp and H.v4Button then
    off = H:v4Button(r.x, r.y, r.w, r.h, ramp, BUTTON_OPTS) or 0
  else
    G.setColor(glow[1] * 0.75, glow[2] * 0.75, glow[3] * 0.75, 1)
    G.rectangle("fill", r.x, r.y, r.w, r.h, 5, 5)
  end
  drawIcon(G, kind, r.x + r.w / 2, r.y + off + (r.h - 3) / 2, r.h - 7, t)
  H:endPress(pressed)
end

-- ------------------------------------------------------------------ the screen

-- Gear Link's draw(screen): the backdrop, the Gear's strip or status cards, its four cards trimmed,
-- the lit button. screen = { key, H, full, mon, playerTeam, enemyTeam, cards, actionRect, focus,
-- drawStatus, drawCard, drawActionButton, stab } (runtime/battle_views.lua's moveScreen).
function S.draw(screen)
  local G, H = love.graphics, screen.H
  parse(screen.key)
  local kind = st.kind
  local theme = THEMES[kind]
  local t = H.clock and H:clock() or 0
  if kind == "tera" then
    -- (the Tera Type's own colour, as the Gear paints that type)
    local tc = H.typeColor and H:typeColor(st.tera or "STELLAR")
    if type(tc) == "table" then
      mixInto(theme.base, tc, BLACK, 0.62)
      mixInto(theme.light, tc, WHITE, 0.78)
      copyInto(theme.glow, tc)
    end
  end
  copyInto(glow, theme.glow)
  copyInto(trim, theme.trim)
  G.setLineStyle("smooth")
  G.setLineWidth(1)

  fillGround(G, H, theme)
  if kind == "mega" then backMega(G, H, t)
  elseif kind == "ultra" then backUltra(G, H, t)
  elseif kind == "z" then backZ(G, H, t)
  elseif kind == "tera" then backTera(G, H, t)
  else backDynamax(G, H, t) end
  skinPattern(G, H, t)

  screen:drawStatus()
  local mon = screen.mon
  for slot = 1, 4 do
    local rect = screen.cards[slot]
    local move = rect and mon and mon.moves[slot]
    if move and move.available ~= false then
      local live = not move.disabled
      local off = 0
      if live then
        G.setColor(glow[1], glow[2], glow[3], 0.30 + 0.18 * sin(t * 3 + slot))
        G.rectangle("fill", rect.x - 2, rect.y - 2, rect.w + 4, rect.h, 8, 8)
        off = H.isPressed and H:isPressed(rect.x, rect.y, rect.w, rect.h, true) and 2 or 0
      end
      screen:drawCard(slot)
      if live then trimCard(G, H, kind, rect.x, rect.y + off, rect.w, rect.h, t, slot) end
    end
  end
  drawButton(G, H, screen, kind, t)
  if H.wantAmbient then H:wantAmbient(S.HOLD, S.FAST) end
end

-- api: the Gear's exports.battleUi; Ui: the battle UI module (the gimmicks' hub hangs off it);
-- id: this mod's id. -> whether the move screen is in (a Gear without registerMoveScreen: false)
function S.install(api, Ui, id)
  if type(api) ~= "table" or type(api.registerMoveScreen) ~= "function" then return false end
  st.Ui, st.key, st.dmax = Ui, nil, nil
  for k in pairs(st.quads) do st.quads[k] = nil end
  local ok = api.registerMoveScreen({ id = id, active = function() return S.active() end,
    draw = function(screen) return S.draw(screen) end })
  return ok == true
end

return S
