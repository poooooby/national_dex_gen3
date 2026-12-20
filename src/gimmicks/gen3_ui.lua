-- The move menu's button for Mega Evolution, Ultra Burst, Z-Moves and Terastallization on a Gen 3
-- game: the Deluxe Battle Kit's own button (its art: off, then lit when picked; Terastallization's
-- lit in its Tera Type) over the move menu's top left corner while the Pokemon choosing can, and R
-- to pick it, then the next it can make (a Z-Crystal holder may Terastallize instead), then none. Backing out of the
-- move menu puts it back too. In game it is drawn at the window's resolution (render.hud), where the
-- game's UI went, with what R does written on it in place of the plugin's "ACTION", just over the
-- battle's bar (WoobleView's Battle Text Box bar too: its exports.barTop). With Z-Power picked the menu shows the Z-Moves (and a doubles
-- battle's target choice works on them): a status move as "Z-" and its name, a move with no Z-Move
-- as "-", which A refuses.
--
--   U.install({ require, gimmicks = src/gimmicks/gen3.lua, fx = data/gimmick_fx.lua, image = fn(file) })
--
-- Max Raids' DYNAMAX button stands in the same place; src/gimmicks/gen3.lua offers nothing in a
-- battle where its Dynamax is allowed, so the two never show together. FireRed / LeafGreen open
-- their Help System on L or R: while our button shows, R is ours (L still opens it). A tap or a
-- click on the button picks it too (input.pointer, held only while the button shows). With OmniUI's
-- battle deck on (its overlay hides the game's move menu) the button stands over the deck's top
-- left corner at window resolution instead, drawn from its battle widget (src/omni.lua), and its
-- move cards show the Z-Moves (its move card provider, src/omni.lua, asks U.zCard). With Kanto
-- Gear's battle view on (it draws the move menu on its own screen) the Gear draws a button and the
-- Z-Moves too (src/gear.lua), and this one stays on the game screen's bottom edge (U.buttonY).
--
-- On the field: a Terastallized Pokemon wears its type's pattern (a second pass of its picture,
-- caught as Ui.draw draws it: U.catch), and the player's HP box the plugin's databox mark (Mega,
-- Primal, Ultra Burst, the Tera Type) in its empty corner, drawn from src/type_badges.lua's box wrap
-- (Healthbox.__ndxBoxMark).
local U = {}

U.BUTTON = { x = 2, y = 98, h = 15 }     -- in the game's 240 x 160, over the move menu
local state = {}
U._state = state

local function req(require, name)
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

local function activeBattler(Ui, State, st)
  if not st then return nil end
  if st.double then return State.battler(st, Ui._active or 0) end
  return st.player
end

-- the button's art for a change: its cell in the atlas (two halves: off, then on)
local CURSOR = { mega = "cursor_mega", ultra = "cursor_ultra", z = "cursor_zmove", tera = "cursor_tera",
  dynamax = "cursor_mega" }

-- the change the button shows for each battler when none is picked (CYCLE moves it on), this battle's
local focus = {}
state.focus = focus
local function focusOf(st, b)
  if state.focusSt ~= st then
    for k in pairs(focus) do focus[k] = nil end
    state.focusSt = st
  end
  return b.id ~= nil and focus[b.id] or nil
end

-- whether the button shows now, and for what: kind, picked, and for Terastallization the Tera Type
-- (the picked change, else the one CYCLE moved to while it can, else the first it can make)
function U.shown()
  local Ui, State, G = state.Ui, state.State, state.G
  local st = Ui and Ui._st
  if not (st and Ui._mode == "moves" and G and G.allowed(st)) then return nil end
  local b = activeBattler(Ui, State, st)
  if not b or b.side ~= "player" then return nil end
  local picked = G.selected(b)
  local kind, on = picked, true
  if not picked then
    local f = focusOf(st, b)
    if f and G.can(st, b, f) then kind = f else kind = G.offer(st, b) end
    on = false
  end
  if kind == "tera" then
    local row = G.teraOf(b)
    return kind, on, row and row.type
  end
  return kind, on
end

-- how many changes the Pokemon choosing can make (CYCLE shows for two or more)
function U.offers()
  local Ui, G = state.Ui, state.G
  local st = Ui and Ui._st
  local b = st and activeBattler(Ui, state.State, st)
  if not (b and G) then return 0 end
  local n, k = 0, nil
  repeat
    k = G.nextOffer(st, b, k)
    if k then n = n + 1 end
  until not k or n >= 8
  return n
end

-- Galar Rising's DYNAMAX button (its exports.dynamaxButton), drawn as one of ours: it shows where it
-- allows Dynamax, which is where ours offers nothing (src/gimmicks/gen3.lua's G.allowed)
local function dynamax()
  local dx = state.dx
  if dx == nil then
    dx = false
    local m = state.mod
    local okF, found = pcall(function()
      return m and type(m.find) == "function" and m.find("max_raids") or nil
    end)
    local api = okF and type(found) == "table" and type(found.exports) == "table" and found.exports.dynamaxButton or nil
    if type(api) == "table" and api.api == 1 and type(api.shown) == "function" and type(api.toggle) == "function" then
      dx = api
      if type(api.host) == "function" then
        pcall(api.host, function() return state.hud ~= nil end)
      end
    end
    state.dx = dx
  end
  return dx or nil
end
U.dynamaxApi = dynamax

-- what the button shows now: U.shown's, else Galar Rising's DYNAMAX ("dynamax", picked)
function U.card()
  local kind, on, t = U.shown()
  if kind then return kind, on, t end
  local Ui = state.Ui
  local dx = Ui and Ui._mode == "moves" and Ui._st and dynamax()
  if not dx then return nil end
  local ok, yes = pcall(dx.shown)
  if not (ok and yes) then return nil end
  local okP, p = pcall(dx.picked)
  return "dynamax", okP and p == true
end

-- the Tera button's art: a row a type (Gen 3's order, Fairy, Stellar) under the unlit one
U.TERA_ROWS = 21

-- an atlas page (data/gimmick_fx.lua's), loaded once, or nil
local function pageOf(n)
  local page = state.pages[n]
  if page == nil then
    local fx = state.fx
    page = fx and fx.pages[n] and state.image(fx.pages[n].file) or false
    if page then page:setFilter("linear", "linear") end
    state.pages[n] = page
  end
  return page or nil
end
U.pageOf = pageOf

-- the button's page and its half's quad (off / on; Terastallization: unlit / its type's), or nil
local function buttonArt(kind, on, teraType)
  local fx = state.fx
  local name = CURSOR[kind]
  local c = name and fx and fx.cells and fx.cells[name]
  if not c then return end
  local page = pageOf(c.page)
  if not page then return end
  local half, y = c.h / 2, 0
  if kind == "tera" then
    half = c.h / U.TERA_ROWS
    local row = on and state.G.TERA_ROW[teraType or ""]
    y = row and (row + 1) * half or 0
  elseif on and kind ~= "dynamax" then
    y = half
  end
  local q = state.quad
  if not q then
    q = love.graphics.newQuad(0, 0, 1, 1, page:getDimensions())
    state.quad = q
  end
  q:setViewport(c.x, c.y + y, c.w, half, page:getDimensions())
  return page, q, c.w, half
end

-- the button's row in the game's 240 x 160: BUTTON.y, or as far over WoobleView's Battle Text Box
-- bar (its exports.barTop, a row lower than the cart's 112) as BUTTON is over the cart's. With the bar
-- hidden by another mod (a second screen's battle view drawing the menus, as Kanto Gear's GEAR view
-- does; U.watchBar) the button stands on the game screen's bottom edge as it stood on the bar.
U.BAR_TOP = 112
function U.buttonY()
  local B = U.BUTTON
  local seen = state.barSeen
  if seen and seen.shown == false then return B.y + (160 - U.BAR_TOP) end
  local okV, view = pcall(state.view)
  if not (okV and type(view) == "table" and type(view.barTop) == "function") then return B.y end
  local ok, row = pcall(view.barTop)
  row = ok and tonumber(row) or nil
  if row and row > U.BAR_TOP and row <= 160 then return B.y + (row - U.BAR_TOP) end
  return B.y
end

local function drawButton(kind, on, teraType)
  if kind == "dynamax" then return end
  local page, q, _, half = buttonArt(kind, on, teraType)
  if not page then return end
  local B = U.BUTTON
  local k = B.h / half
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(page, q, B.x, U.buttonY(), 0, k, k)
end

-- At the window's resolution the plugin's word on the button ("ACTION", the same on every one) is
-- painted over with the button's own band (its column BAND.src stretched over BAND.x0..x1, in the
-- art's pixels) and what R does is written there instead (LOVE's font, outlined as the art's word).
U.BAND = { src = 56, x0 = 54, x1 = 136 }
-- the word's room, in the art's pixels: from the icon's right edge (each button's own) to the coloured
-- face's right edge, from its top to where the battle's bar covers it (a game pixel of its foot)
U.TEXT = { right = 142, top = 6, bottom = 43, icon = { mega = 48, ultra = 50, z = 52, tera = 48, dynamax = 48 } }
-- (a word a line, as big as fits the band: two short lines read better than one small one)
U.LABELS = { mega = { "MEGA", "EVOLVE" }, ultra = { "ULTRA", "BURST" }, z = { "Z-MOVE" }, tera = { "TERA", "STALLIZE" },
  dynamax = { "DYNA", "MAX" } }
local teraLabels = {}
local fonts = {}
local fitSize = {}   -- label -> { height drawn at, font size that fits }
local function fontOf(px)
  local f = fonts[px]
  if not f then
    f = love.graphics.newFont(px)
    fonts[px] = f
  end
  return f
end
local function labelOf(kind, on, teraType)
  if kind == "tera" and on and teraType then
    local l = teraLabels[teraType]
    if not l then
      l = { "TERA", tostring(teraType) }
      teraLabels[teraType] = l
    end
    return l
  end
  return U.LABELS[kind]
end

-- The key that picks it (R's, as bound now: src/gimmicks/keycaps.lua) on a cap inside the card, left
-- of the icon: the art from column FACE on (past its rounded corner, where the icon starts) moved right
-- by the cap's room, the plain column SLOT_SRC (BAND's: border, rim and face, no word) stretched under
-- it; the cap from the face's left edge INNER. KEY: the cap's height and the room either side, in the
-- art's pixels; MID: the face's middle row. Past the card's right edge, while the Pokemon can make two or more changes, a
-- chip with L's cap and CYCLE (no cap while L presses A too, FireRed / LeafGreen's L=A mode: a tap
-- still cycles). Galar Rising's DYNAMAX card is Mega Evolution's unlit art, darker until picked, its
-- icon painted over with the face and the Dynamax icon drawn there.
U.FACE, U.INNER, U.SLOT_SRC, U.MID = 14, 8, 56, 24.5
U.KEY = { h = 22, pad = 3, gap = 5 }
U.DYNAMAX_DIM = 0.62
U.DYNAMAX_ICON = 34
U.CYCLE = "CYCLE"
local quads = {}
local function quadOf(i, G, pw, ph)
  local q = quads[i]
  if not q then
    q = G.newQuad(0, 0, 1, 1, pw, ph)
    quads[i] = q
  end
  return q
end
local dmaxIcon = nil
local function outlined(G, text, tx, ty, o)
  G.setColor(0.09, 0.09, 0.11, 1)
  for dx = -o, o do
    for dy = -o, o do
      if dx ~= 0 or dy ~= 0 then G.print(text, tx + dx, ty + dy) end
    end
  end
  G.setColor(1, 1, 1, 1)
  G.print(text, tx, ty)
  G.print(text, tx + 1, ty)
end

-- the button at (x, y), h window units tall, with its key and word (and CYCLE's chip when `cycle`);
-- where its card and chip went into `at` (window units; at.cw 0: no chip) -> the card's width
local function paintButton(G, kind, on, teraType, x, y, h, at, cycle)
  local page, q, w, half = buttonArt(kind, on, teraType)
  if not page then return 0 end
  local k = h / half
  local c = state.fx.cells[CURSOR[kind]]
  local _, qy = q:getViewport()
  local pw, ph = page:getDimensions()
  local K = state.keys
  local KY = U.KEY
  local capH = KY.h * k
  local F = U.FACE
  local slot = K and math.max(0, K.width(G, "r", capH) / k + 2 * KY.pad - (F - U.INNER)) or 0
  local dim = (kind == "dynamax" and not on) and U.DYNAMAX_DIM or 1
  local lq, cq, rq = quadOf(1, G, pw, ph), quadOf(2, G, pw, ph), quadOf(3, G, pw, ph)
  G.setColor(dim, dim, dim, 1)
  lq:setViewport(c.x, qy, F, half, pw, ph)
  G.draw(page, lq, x, y, 0, k, k)
  if slot > 0 then
    cq:setViewport(c.x + U.SLOT_SRC, qy, 1, half, pw, ph)
    G.draw(page, cq, x + F * k, y, 0, slot * k, k)
  end
  -- (the art's own columns from FACE on, moved right by the cap's room)
  local sx = x + slot * k
  rq:setViewport(c.x + F, qy, w - F, half, pw, ph)
  G.draw(page, rq, sx + F * k, y, 0, k, k)
  local cardW = (w + slot) * k
  if at then
    at.x, at.y, at.w, at.h, at.cw = x, y, cardW, h, 0
  end
  -- (the plugin's word painted over with the face: DYNAMAX's icon too)
  local A = U.BAND
  local Tx = U.TEXT
  local b0 = kind == "dynamax" and F or A.x0
  cq:setViewport(c.x + A.src, qy, 1, half, pw, ph)
  G.draw(page, cq, sx + b0 * k, y, 0, (A.x1 - b0) * k, k)
  if kind == "dynamax" then
    if dmaxIcon == nil then
      dmaxIcon = state.image and state.image("assets/ui/icon_dynamax.png") or false
      if dmaxIcon then dmaxIcon:setFilter("linear", "linear") end
    end
    if dmaxIcon then
      local s = U.DYNAMAX_ICON * k
      local iw, ih = dmaxIcon:getDimensions()
      local d = on and 1 or 0.8
      G.setColor(d, d, d, 1)
      G.draw(dmaxIcon, sx + (F + Tx.icon.dynamax) / 2 * k - s / 2, y + U.MID * k - s / 2, 0, s / iw, s / ih)
    end
  end
  if K then K.draw(G, "r", x + (U.INNER + KY.pad) * k, y + U.MID * k - capH / 2, capH, on) end
  local label = labelOf(kind, on, teraType)
  if label then
    -- (the word: as big as the band holds its lines, smaller till the widest fits)
    local n = #label
    local left = Tx.icon[kind] or A.x0
    local bandW = (Tx.right - left - 4) * k
    local bandH = (Tx.bottom - Tx.top - 2) * k
    local memo = fitSize[label]
    if not memo then
      memo = { h = -1, px = 0 }
      fitSize[label] = memo
    end
    if memo.h ~= bandH then
      local px = math.max(6, math.floor(bandH / n * 0.95))
      local function wide(f)
        local m = 0
        for i = 1, n do m = math.max(m, f:getWidth(label[i])) end
        return m
      end
      while px > 6 and (wide(fontOf(px)) > bandW or fontOf(px):getHeight() * n > bandH * 1.1) do px = px - 1 end
      memo.h, memo.px = bandH, px
    end
    local font = fontOf(memo.px)
    local lh = font:getHeight() * 0.92
    local o = math.max(1, math.floor(memo.px / 8 + 0.5))
    -- (centred on the capitals themselves: from the first line's tops to the last's baseline; Vera's
    -- capitals stand 0.73 of its size)
    local cap = memo.px * 0.73
    local cy = y + (Tx.top + Tx.bottom) / 2 * k - ((n - 1) * lh + cap) / 2 - (font:getBaseline() - cap)
    G.setFont(font)
    for i = 1, n do
      local line = label[i]
      local tx = math.floor(sx + (left + Tx.right) / 2 * k - font:getWidth(line) / 2 + 0.5)
      outlined(G, line, tx, math.floor(cy + (i - 1) * lh + 0.5), o)
    end
  end
  if cycle then
    -- (CYCLE's chip: L's cap and the word on a dark ground as tall as the cap and its room, its
    -- corners round the cap's own, the same room all round it: a key's square-ish, a button's a pill)
    local lCap = K and not K.lIsA()
    local p = KY.pad * k
    local px = math.max(6, math.floor(capH * 0.62 + 0.5))
    local f = fontOf(px)
    local tw = f:getWidth(U.CYCLE)
    local lw = lCap and K.width(G, "l", capH) or 0
    local chipH = capH + 2 * p
    local chipW = (lCap and (lw + 2.5 * p) or 2 * p) + tw + 2 * p
    local cx = x + cardW + KY.gap * k
    local cy = y + U.MID * k - chipH / 2
    local rr = lCap and math.min(chipH / 2, p + K.radius("l", capH)) or chipH / 2
    G.setColor(0.05, 0.05, 0.08, 0.78)
    G.rectangle("fill", cx, cy, chipW, chipH, rr, rr)
    G.setColor(1, 1, 1, 0.4)
    G.rectangle("line", cx + 0.5, cy + 0.5, chipW - 1, chipH - 1, rr, rr)
    local tx = cx + 2 * p
    if lCap then
      K.draw(G, "l", cx + p, cy + p, capH, false)
      tx = cx + p + lw + 1.5 * p
    end
    G.setFont(f)
    outlined(G, U.CYCLE, math.floor(tx + 0.5), math.floor(cy + (chipH - f:getHeight()) / 2 + 0.5),
      math.max(1, math.floor(px / 10 + 0.5)))
    if at then at.cx, at.cy, at.cw, at.ch = cx, cy, chipW, chipH end
  end
  return cardW
end
U.paintButton = paintButton

-- OmniUI's deck: the button standing on its top edge (the art's foot is open: it sits on a bar), in
-- from its left as OmniUI pads its cards, as big as the game's own UI would draw it (BUTTON.h game
-- rows: WoobleView's uiMap, else the window's height over the game's 160), never under the art's own
-- size (OMNI_H window units), on whole screen pixels; where it went, for taps
U.OMNI_H = 46
local omniAt = { x = 0, y = 0, w = 0, h = 0, cx = 0, cy = 0, cw = 0, ch = 0, frame = -9 }
U._omniAt = omniAt
function U.omniDraw(layout)
  local deck = type(layout) == "table" and layout.deck
  if not (type(deck) == "table" and tonumber(deck.x) and tonumber(deck.y)) then return end
  local okS, kind, on, teraType = pcall(U.card)
  if not (okS and kind) then return end
  if not buttonArt(kind, on, teraType) then return end
  local okN, offers = false, 0
  if kind ~= "dynamax" then okN, offers = pcall(U.offers) end
  local G = love.graphics
  local d = G.getDPIScale and G.getDPIScale() or 1
  if not (d and d > 0) then d = 1 end
  local sy = G.getHeight() / 160
  local okV, view = pcall(state.view)
  if okV and type(view) == "table" and type(view.uiMap) == "function" then
    local okM, map = pcall(view.uiMap)
    local m = okM and type(map) == "table" and (tonumber(map.sy) or tonumber(map.sx)) or nil
    if m and m > 0 then sy = m end
  end
  local h = math.floor(math.max(U.OMNI_H, U.BUTTON.h * sy) * d + 0.5) / d
  local x = math.floor((deck.x + 10) * d + 0.5) / d
  local y = math.floor((deck.y - h) * d + 0.5) / d
  G.push("all")
  paintButton(G, kind, on, teraType, x, y, h, omniAt, okN and (tonumber(offers) or 0) >= 2)
  G.pop()
  omniAt.frame = state.frame or 0
  local slot = state.slot
  if slot then pcall(slot.on, slot) end
end
-- whether OmniUI drew the button lately (then the game's own UI leaves it out)
local function omniLive() return (state.frame or 0) - omniAt.frame <= 2 end
U.omniLive = omniLive

-- whether Kanto Gear's battle view has the move menu now (src/gear.lua leaves the ask on the battle
-- UI module). The Gear draws a button of its own there; this one still shows on the game screen (on
-- its bottom edge, the bar being hidden: U.buttonY), and both work
local function gearHosted()
  local f = state.Ui and rawget(state.Ui, "__ndxGearHost")
  if type(f) ~= "function" then return false end
  local ok, on = pcall(f)
  return ok and on == true
end
U.gearHosted = gearHosted

U.drawButton = function(kind, on, teraType) return drawButton(kind, on, teraType) end

-- render.hud: the button at the window's resolution, where the game's UI went (WoobleView's uiMap,
-- else the engine's fit of the game: render.hud's viewport), on whole screen pixels. The game's UI
-- leaves it out while this one draws (hudLive); a host with no render.hud keeps the UI's.
local hudAt = { frame = -9, kind = nil, on = false, t = nil, n = 0, x = 0, y = 0, w = 0, h = 0, cx = 0, cy = 0, cw = 0, ch = 0 }
local function hudLive() return (state.frame or 0) - hudAt.frame <= 2 end
U.hudLive = hudLive
U._hudAt = hudAt
function U.hudDraw(viewport)
  local kind = hudAt.kind
  if not kind or hudAt.want ~= state.frame then return end
  local x0, y0, sx, sy
  local okV, view = pcall(state.view)
  if okV and type(view) == "table" and type(view.uiMap) == "function" then
    local okM, map = pcall(view.uiMap)
    if okM and type(map) == "table" and (tonumber(map.sx) or 0) > 0 then
      x0, y0, sx, sy = tonumber(map.x) or 0, tonumber(map.y) or 0, map.sx, tonumber(map.sy) or map.sx
    end
  end
  if not x0 then
    if type(viewport) ~= "table" or not ((tonumber(viewport.scale) or 0) > 0) then return end
    sx = viewport.scale
    sy = (tonumber(viewport.gameHeight) or 0) > 0 and viewport.gameHeight / 160 or sx
    x0, y0 = tonumber(viewport.gameX) or 0, tonumber(viewport.gameY) or 0
  end
  local G = love.graphics
  local d = G.getDPIScale and G.getDPIScale() or 1
  if not (d and d > 0) then d = 1 end
  local B = U.BUTTON
  local x = math.floor((x0 + B.x * sx) * d + 0.5) / d
  local y = math.floor((y0 + U.buttonY() * sy) * d + 0.5) / d
  local h = math.floor(B.h * sy * d + 0.5) / d
  G.push("all")
  G.origin()
  G.setScissor()
  G.setShader()
  G.setBlendMode("alpha")
  paintButton(G, kind, hudAt.on, hudAt.t, x, y, h, hudAt, kind ~= "dynamax" and (hudAt.n or 0) >= 2)
  G.pop()
  hudAt.frame = state.frame or 0
end

-- ------------------------------------------------------------------ the Terastal look

-- The type's pattern over a Terastallized Pokemon (the plugin's: 150 of 255 strong, scrolling right
-- and trembling up and down), a second pass of its picture through PATTERN_SRC: the pattern's cell
-- of the atlas, tiled, where the picture is opaque. K: cell texels to a battle pixel; SPEED: texels
-- a second; JITTER: the most it trembles each STEP seconds. The uniforms are named as the battle's
-- stat-change pattern's (origin, size, flip, maskTex: the picture's place in the battle's pixels),
-- so WoobleView carries it onto its full-resolution battlers as it carries that one.
-- The glints: a four-point star now and then at a random spot of each GLINT.CELL battle pixels
-- square (CHANCE of the squares have one), lit GLINT.LIT of each PERIOD seconds, its arms 8 battle pixels
-- long at most, only where the picture is; worked out in the same shader (its own clock, `glint`), so they
-- are as sharp as the picture is drawn.
U.PATTERN = { K = 0.8, SPEED = 10, JITTER = 1.7, STEP = 0.05, ALPHA = 150 / 255 }
U.GLINT = { CELL = 16, CHANCE = 0.5, PERIOD = 1.5, LIT = 0.3 }
local PATTERN_SRC = [[
extern Image maskTex;
extern vec2 origin;
extern vec2 size;
extern float flip;
extern vec4 cell;
extern vec2 maskSize;
extern vec2 scroll;
extern float k;
extern float eva;
extern float glint;
extern vec4 glintSet;
float hash(vec2 v) { return fract(sin(dot(v, vec2(12.9898, 78.233))) * 43758.5453); }
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  float a = Texel(tex, tc).a;
  if (a < 0.01) discard;
  vec2 t = tc;
  if (flip > 0.5) t.x = 1.0 - t.x;
  vec2 pos = origin + t * size;
  vec2 c = mod(pos * k + scroll, cell.zw);
  c = clamp(c, vec2(0.5), cell.zw - vec2(0.5));
  vec4 p = Texel(maskTex, (cell.xy + c) / maskSize);
  // (the glints: each square's star, if it has one, lit for a moment of each period; the squares
  // round this one too, so an arm reaching over a square's edge is not cut)
  float g = 0.0;
  vec2 here = floor(pos / glintSet.x);
  for (int i = -1; i <= 1; i++) {
    for (int j = -1; j <= 1; j++) {
      vec2 id = here + vec2(float(i), float(j));
      if (hash(id + vec2(3.1, 7.7)) < glintSet.y) {
        float ph = fract(glint / glintSet.z + hash(id));
        if (ph < glintSet.w) {
          float life = sin(3.14159 * ph / glintSet.w);
          vec2 at = (id + vec2(0.25) + 0.5 * vec2(hash(id + 1.3), hash(id + 5.9))) * glintSet.x;
          vec2 d = abs(pos - at);
          float arm = 7.0 * life + 1.0;
          float h = max(0.0, 1.0 - d.x / arm) * max(0.0, 1.0 - d.y * 0.9);
          float v = max(0.0, 1.0 - d.y / arm) * max(0.0, 1.0 - d.x * 0.9);
          float core = max(0.0, 1.0 - length(d) / (2.0 * life + 0.5));
          float halo = 0.45 * max(0.0, 1.0 - length(d) / (4.0 * life + 1.0));
          g = max(g, clamp((max(max(h, v), core) + halo) * life * 1.3, 0.0, 1.0));
        }
      }
    }
  }
  return vec4(mix(p.rgb, vec3(1.0), g), max(eva * p.a, g) * a * color.a);
}
]]
local pat = { tried = false, sh = nil, page = nil, cells = {}, o = { 0, 0 }, s = { 0, 0 }, sc = { 0, 0 },
  cell = { 0, 0, 1, 1 }, ms = { 1, 1 }, jy = 0, jt = 0, now = 0, gs = { 13, 0.45, 1.7, 0.22 },
  -- (the picture Ui.sidePic handed out last, and its Tera Type or false: the draw after it is it)
  img = nil, t = false, on = false, draws = 0 }
U._pat = pat

local function patternShader()
  if not pat.tried then
    pat.tried = true
    local ok, sh = pcall(love.graphics.newShader, PATTERN_SRC)
    pat.sh = ok and sh or nil
    if not ok and state.log then state.log:warn("battle gimmicks: the Tera pattern's shader failed (%s)", tostring(sh)) end
  end
  return pat.sh
end

local function sendPattern(sh, flip, eva)
  sh:send("maskTex", pat.page)
  sh:send("maskSize", pat.ms)
  sh:send("origin", pat.o)
  sh:send("size", pat.s)
  sh:send("flip", flip)
  sh:send("cell", pat.cell)
  sh:send("scroll", pat.sc)
  sh:send("k", U.PATTERN.K)
  sh:send("eva", eva)
  local Gl, gs = U.GLINT, pat.gs
  gs[1], gs[2], gs[3], gs[4] = Gl.CELL, Gl.CHANCE, Gl.PERIOD, Gl.LIT
  sh:send("glint", pat.now % 3600)
  sh:send("glintSet", gs)
end

-- the pattern over a picture just drawn by `draw` at (x, y), scaled (sx, sy) about (ox, oy)
local function patternOver(draw, img, x, y, sx, sy, ox, oy, t)
  local sh = patternShader()
  local c = pat.cells[t]
  if c == nil then
    local cells = state.fx and state.fx.cells or {}
    c = cells["pattern_" .. tostring(t)] or cells.pattern_PLAIN or false
    pat.cells[t] = c
  end
  local page = c and pageOf(c.page)
  if not (sh and page) then return end
  if pat.page ~= page then
    pat.page = page
    pat.ms[1], pat.ms[2] = page:getDimensions()
  end
  local iw, ih = img:getDimensions()
  local ax, ay = math.abs(sx), math.abs(sy)
  pat.o[1] = sx >= 0 and (x - ox * sx) or (x + (iw - ox) * sx)
  pat.o[2] = sy >= 0 and (y - oy * sy) or (y + (ih - oy) * sy)
  pat.s[1], pat.s[2] = iw * ax, ih * ay
  pat.cell[1], pat.cell[2], pat.cell[3], pat.cell[4] = c.x, c.y, c.w, c.h
  -- (scrolling right: the pattern's texels further left each moment)
  pat.sc[1] = (-pat.now * U.PATTERN.SPEED) % c.w
  pat.sc[2] = pat.jy % c.h
  local G = love.graphics
  local r, g, b, a = G.getColor()
  if not pcall(sendPattern, sh, sx < 0 and 1 or 0, U.PATTERN.ALPHA) then return end
  pat.draws = pat.draws + 1
  local sh0 = G.getShader()
  G.setShader(sh)
  G.setColor(1, 1, 1, a)
  draw(img, x, y, 0, sx, sy, ox, oy)
  G.setShader(sh0)
  G.setColor(r, g, b, a)
end

-- love.graphics.draw while the battle draws (only while a Terastallized Pokemon is on the field):
-- the draw of the picture Ui.sidePic just handed out for one gets the pattern over it
local realDraw = nil
local function catcher(img, x, y, rot, sx, sy, ox, oy, kx, ky)
  realDraw(img, x, y, rot, sx, sy, ox, oy, kx, ky)
  if pat.t and img == pat.img and type(x) == "number" then
    local t = pat.t
    pat.t, pat.img = false, nil
    if (tonumber(rot) or 0) == 0 then
      local nsx = tonumber(sx) or 1
      pcall(patternOver, realDraw, img, x, tonumber(y) or 0, nsx, tonumber(sy) or nsx, tonumber(ox) or 0,
        tonumber(oy) or 0, t)
    end
  end
end

-- the battler as drawn now (its held look until its line), and whether any on the field shows a Tera
local function shows(b)
  return type(b) == "table" and (state.G.heldOf(b) or b).__ndxTera or nil
end
local function teraShown(Ui, State, st)
  if st.double then
    for id = 0, 3 do
      local okB, b = pcall(State.battler, st, id)
      if okB and shows(b) then return true end
    end
    return false
  end
  return (shows(st.player) or shows(st.enemy)) and true or false
end
U.teraShown = teraShown

-- ------------------------------------------------------------------ the Tera Type's icon

-- a Tera Type's icon (the plugin's tera_types, a row a type) `size` px square at (x, y); -> drawn
function U.drawTeraIcon(t, x, y, size)
  local G, fx = state.G, state.fx
  local c = fx and fx.cells and fx.cells.tera_types
  local row = G and t and G.TERA_ROW[t]
  local page = c and row and pageOf(c.page)
  if not page then return false end
  local h = c.h / U.TERA_ICONS
  local q = state.teraIconQuad
  if not q then
    q = love.graphics.newQuad(0, 0, 1, 1, page:getDimensions())
    state.teraIconQuad = q
  end
  q:setViewport(c.x, c.y + row * h, c.w, h, page:getDimensions())
  local k = size / math.max(c.w, h)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(page, q, x, y, 0, k, k)
  return true
end

-- The Summary's and the PC's mark (src/dynamax_summary.lua's DS.extra): the Pokemon's Tera Type,
-- while Terastallization is on. Its answer is kept for the Pokemon (a summary draws every frame)
-- until its species, personality or saved Tera Type changes.
local teraOfMon = setmetatable({}, { __mode = "k" })
function U.summaryMark(Gr, mon, at)
  local G = state.G
  if not (G and type(mon) == "table" and at) then return end
  if state.option and state.option("terastal") == false then return end
  local x = type(mon.extra) == "table" and mon.extra.national_dex_gen3
  local saved = type(x) == "table" and x.teraType or false
  local c = teraOfMon[mon]
  if not (c and c.species == mon.species and c.personality == mon.personality and c.saved == saved) then
    c = c or {}
    teraOfMon[mon] = c
    c.species, c.personality, c.saved = mon.species, mon.personality, saved
    c.type = G.teraTypeOf(mon) or false
  end
  if c.type then U.drawTeraIcon(c.type, at[1], at[2], at[3] or 12) end
end

-- ------------------------------------------------------------------ the HP box's mark

-- The Deluxe Battle Kit's databox icon on the HP box (Mega, Primal, Ultra Burst, the Tera Type), in
-- the box's empty corner under the name (the game's own boxes; another mod's are left alone):
-- where, from the box's top left, and its size in game pixels.
U.MARK = { player = { x = 16, y = 15, size = 12 }, enemy = { x = 12, y = 14, size = 10 } }
local MARK_CELL = { mega = "icon_mega", ultra = "icon_ultra",
  primal = { GROUDON = "icon_primal_GROUDON", KYOGRE = "icon_primal_KYOGRE" } }
U.TERA_ICONS = 20

-- battler b's mark drawn size x size with its top left at (x, y), in whatever units the caller draws
-- in; true when it drew one
local function drawMark(b, x, y, size)
  local G, fx = state.G, state.fx
  if not (G and fx and type(b) == "table") then return false end
  local shown = G.heldOf(b) or b
  local kind, what = G.markOf(shown)
  if not kind then return false end
  local name = MARK_CELL[kind]
  if type(name) == "table" then name = name[what] end
  if kind == "tera" then name = "tera_types" end
  local c = name and fx.cells[name]
  local page = c and pageOf(c.page)
  if not page then return false end
  local cy, h = c.y, c.h
  if kind == "tera" then
    local row = G.TERA_ROW[what]
    if not row then return false end
    h = c.h / U.TERA_ICONS
    cy = c.y + row * h
  end
  local q = state.markQuad
  if not q then
    q = love.graphics.newQuad(0, 0, 1, 1, page:getDimensions())
    state.markQuad = q
  end
  q:setViewport(c.x, cy, c.w, h, page:getDimensions())
  local k = size / math.max(c.w, h)
  local Gr = love.graphics
  Gr.setColor(1, 1, 1, 1)
  Gr.draw(page, q, x + (size - c.w * k) / 2, y + (size - h * k) / 2, 0, k, k)
  return true
end

-- With WoobleView placing the battle's UI (its uiMap), the mark waits for render.hud and is drawn
-- there at the window's resolution, where the box went (banded: the band its row is in, clipped to
-- that band's box, as the Stat Hints' chips); else on the game's pixels. The hook is held only while
-- a mark waits (src/hook_slot.lua); MARKS_MAX a frame, nothing made per frame.
local MARKS_MAX = 4
local marks = { n = 0 }
for i = 1, MARKS_MAX do marks[i] = { b = nil, x = 0, y = 0, size = 0 } end
U._marks = marks
local function viewPlaces()
  local okV, view = pcall(state.view)
  if not (okV and type(view) == "table" and type(view.features) == "table" and view.features.uiMap
    and type(view.uiMap) == "function" and type(view.isActive) == "function") then return nil end
  local okA, on = pcall(view.isActive)
  return (okA and on) and view or nil
end
function U.boxMark(b, side, x, y, game)
  local spot = U.MARK[side]
  if not (game and spot) then return end
  local mx, my = x + spot.x, y + spot.y
  local slot, G = state.markHud, state.G
  if slot and marks.n < MARKS_MAX and type(b) == "table" and G and G.markOf(G.heldOf(b) or b) and viewPlaces() then
    local n = marks.n + 1
    local m = marks[n]
    m.b, m.x, m.y, m.size = b, mx, my, spot.size
    marks.n = n
    pcall(slot.on, slot)
    return
  end
  drawMark(b, mx, my, spot.size)
end
local function drawMarks(Gr, map)
  for i = 1, marks.n do
    local m = marks[i]
    local top = map.banded and m.y < (tonumber(map.split) or 0)
    local box = map.banded and (top and map.topBox or map.lowBox) or map.box
    if type(box) == "table" then Gr.setScissor(box[1], box[2], box[3], box[4]) else Gr.setScissor() end
    local oy = (top and tonumber(map.topY)) or tonumber(map.y) or 0
    local sx, sy = map.sx, tonumber(map.sy) or map.sx
    drawMark(m.b, (tonumber(map.x) or 0) + m.x * sx, oy + m.y * sy, m.size * sx)
  end
end
-- render.hud (held while marks wait): this frame's marks, then the queue cleared; a frame with none
-- lets the hook go
function U.markHud(nxt, game, ...)
  local a, b2, c = nxt(game, ...)
  if marks.n > 0 then
    local view = viewPlaces()
    local okM, map = false, nil
    if view then okM, map = pcall(view.uiMap) end
    if okM and type(map) == "table" and (tonumber(map.sx) or 0) > 0 then
      local Gr = love.graphics
      Gr.push("all")
      Gr.origin()
      Gr.setShader()
      Gr.setBlendMode("alpha")
      local ok, err = pcall(drawMarks, Gr, map)
      Gr.pop()
      if not ok and state.log and not state.markWarned then
        state.markWarned = true
        state.log:warn("battle gimmicks: the HP box mark failed (%s)", tostring(err))
      end
    end
    for i = 1, marks.n do marks[i].b = nil end
    marks.n = 0
  elseif state.markHud then
    state.markHud:off()
  end
  return a, b2, c
end

-- OmniUI's battle card (its overlay hides the HP boxes): the same mark on the card's top right
-- corner, half over its edge, where Galar Rising (max_raids) puts its Dynamax icon; x, y, w: the
-- card's top left and width in OmniUI's units (window pixels)
U.OMNI_MARK = 18
function U.omniMark(b, x, y, w)
  local s = U.OMNI_MARK
  return drawMark(b, x + w - s * 0.6, y - s * 0.4, s)
end

-- OmniUI's move card for a slot (its deck, not the game's menu, shows the moves): the Z-Move's
-- while Z-Power is picked, else nil
-- (and Tera Blast's, once Terastallized: its Tera Type; one table a type, made once)
local teraCards = {}
function U.zCard(slot)
  local Ui, G = state.Ui, state.G
  local st = Ui and Ui._st
  local b = st and activeBattler(Ui, state.State, st)
  if not (b and G) then return nil end
  slot = tonumber(slot)
  if G.selected(b) == "z" then return G.zCard(b, slot) end
  local t = slot and U.teraBlastType(b.mon, slot) and b.__ndxTera
  if not t then return nil end
  local c = teraCards[t]
  if not c then
    c = { type = t }
    teraCards[t] = c
  end
  return c
end

-- Tera Blast's type in the move menu once its Pokemon is Terastallized (not Stellar: no such type
-- on the game's own screens): the type's id, or nil
function U.teraBlastType(mon, slot)
  local G = state.G
  local tb = G and G._state.teraBlast
  if not (tb and type(mon) == "table" and mon.moves and mon.moves[slot] == tb) then return nil end
  local b = U.battlerOf(mon)
  local t = b and b.__ndxTera
  if not t or t == "STELLAR" then return nil end
  local Types = G.E and G.E.Types
  return Types and Types.ID and Types.ID[t] or nil
end

-- a tap or click to the game's 240 x 160: where WoobleView put the UI (its uiMap, window units; the
-- button is below its split), else the game's own fit of the viewport
function U.toUi(ev)
  local okV, view = pcall(state.view)
  if okV and type(view) == "table" and type(view.features) == "table" and view.features.uiMap
    and type(view.uiMap) == "function" and type(view.isActive) == "function" and view.isActive() then
    local okM, map = pcall(view.uiMap)
    if okM and type(map) == "table" and (tonumber(map.sx) or 0) > 0 and (tonumber(map.sy) or 0) > 0 then
      return ((tonumber(ev.x) or -1) - map.x) / map.sx, ((tonumber(ev.y) or -1) - map.y) / map.sy
    end
  end
  local Viewport, Display = state.Viewport, state.Display
  if not (Viewport and Display and Viewport.dimensions and Display.fit and ev.insideGame) then return nil end
  local vw, vh = Viewport.dimensions()
  local a, ox, oy, _, _, f = Display.fit(vw, vh)
  if not (a and a > 0) then return nil end
  return ((tonumber(ev.gameX) or -1) - ox) / a, ((tonumber(ev.gameY) or -1) - oy) / (f or a)
end

-- the button's width in the game's pixels (its art's)
local function buttonW(kind)
  local c = state.fx and state.fx.cells and state.fx.cells[CURSOR[kind] or ""]
  if not c then return 0 end
  return c.w * U.BUTTON.h / (c.h / (kind == "tera" and U.TERA_ROWS or 2))
end

-- R, or a tap on the card: the change the button shows picked, or put back (the next attack makes it)
function U.toggle()
  local Ui, G = state.Ui, state.G
  local st = Ui and Ui._st
  local b = st and activeBattler(Ui, state.State, st)
  local kind, picked = U.shown()
  if not (b and kind) then return false end
  G.select(st, b, (not picked) and kind or nil)
  if state.Audio and state.Audio.playSe and state.Se and state.Se.SE_SELECT then pcall(state.Audio.playSe, state.Se.SE_SELECT) end
  return true
end

-- L, or a tap on CYCLE: the button on to the next change the Pokemon can make (round to the first),
-- unpicked; false with one or none
function U.cycle()
  local Ui, G = state.Ui, state.G
  local st = Ui and Ui._st
  local b = st and activeBattler(Ui, state.State, st)
  local kind = U.shown()
  if not (b and kind and b.id ~= nil) then return false end
  local nxt = G.nextOffer(st, b, kind) or G.nextOffer(st, b, nil)
  if not nxt or nxt == kind then return false end
  G.select(st, b, nil)
  focusOf(st, b)
  focus[b.id] = nxt
  if state.Audio and state.Audio.playSe and state.Se and state.Se.SE_SELECT then pcall(state.Audio.playSe, state.Se.SE_SELECT) end
  return true
end

-- whether L cycles now: the button shows, two or more changes, and L is not A too
function U.cycles()
  local K = state.keys
  if K and K.lIsA() then return false end
  return U.shown() ~= nil and U.offers() >= 2
end

-- a tap on the card: ours toggled, Galar Rising's DYNAMAX through its own toggle
function U.press()
  local kind = U.card()
  if kind == "dynamax" then
    local dx = dynamax()
    local ok, done = pcall(dx.toggle)
    return ok and done == true
  end
  return U.toggle()
end

local function inside(x, y, ax, ay, aw, ah) return aw > 0 and x >= ax and y >= ay and x <= ax + aw and y <= ay + ah end

-- input.pointer: a press on the card (U.press) or on CYCLE's chip (U.cycle)
function U.pointer(nxt, game, ev)
  if type(ev) == "table" and ev.phase == "pressed" then
    local K = state.keys
    if K then K.noteTouch(ev) end
    local kind = U.card()
    local A = kind and (omniLive() and omniAt or (hudLive() and hudAt)) or nil
    if A then
      local x, y = tonumber(ev.x) or -1, tonumber(ev.y) or -1
      if inside(x, y, A.x, A.y, A.w, A.h) and U.press() then return true end
      if A.cw > 0 and inside(x, y, A.cx, A.cy, A.cw, A.ch) and U.cycle() then return true end
    elseif kind and kind ~= "dynamax" then
      local x, y = U.toUi(ev)
      local B = U.BUTTON
      local by = U.buttonY()
      if x and x >= B.x and y >= by and x <= B.x + buttonW(kind) and y <= by + B.h then
        if U.toggle() then return true end
      end
    end
  end
  return nxt(game, ev)
end

-- the battler on the field a Pokemon is, or nil
function U.battlerOf(mon)
  local Ui, State = state.Ui, state.State
  local st = Ui and Ui._st
  if not (st and mon) then return nil end
  if st.double then
    for id = 0, 3 do
      local okB, b = pcall(State.battler, st, id)
      if okB and type(b) == "table" and b.mon == mon then return b end
    end
    return nil
  end
  local p, e = st.player, st.enemy
  if type(p) == "table" and p.mon == mon then return p end
  if type(e) == "table" and e.mon == mon then return e end
  return nil
end

-- Whether the battle's bar is drawn, as the battle's draw last asked (its Ui.bottomUIVisible() each
-- frame, which the mods hiding it answer): the answer is kept as it goes by, so the button asks
-- nothing more a frame. One watch however often this installs (Ui.__ndxBarSeen).
function U.watchBar(Ui)
  local seen = rawget(Ui, "__ndxBarSeen")
  if type(seen) ~= "table" then
    local base = Ui.bottomUIVisible
    if type(base) ~= "function" then return nil end
    seen = { shown = true }
    rawset(Ui, "__ndxBarSeen", seen)
    Ui.bottomUIVisible = function(st, query, ...)
      local v = base(st, query, ...)
      if st == nil then seen.shown = v ~= false end
      return v
    end
  end
  return seen
end

-- the Tera Type a Pokemon on the field shows now (its battler as drawn: not before its line), or nil
function U.teraOfMon(mon)
  if not state.G then return nil end
  return shows(U.battlerOf(mon))
end

-- love.graphics.draw caught (true) or given back (false); -> whether it is caught
function U.catch(on)
  local G = love.graphics
  if on then
    if G.draw == catcher then return true end
    realDraw = G.draw
    G.draw = catcher
    return true
  end
  if G.draw == catcher and realDraw then G.draw = realDraw end
  return false
end

function U.install(opts)
  local require = opts.require
  state.Ui = req(require, "src.core.game3.battle.ui")
  state.State = req(require, "src.core.game3.battle.state")
  state.Audio = req(require, "src.core.game3.audio")
  state.Se = req(require, "src.core.game3.se_ids")
  state.Moves = req(require, "src.core.game3.battle.moves")
  state.G, state.fx, state.image = opts.gimmicks, opts.fx, opts.image
  state.log, state.option = opts.log, opts.option
  state.keys, state.mod, state.dx = opts.keys, opts.mod, nil
  U.keys = opts.keys
  if state.keys and state.keys.setRequire then state.keys.setRequire(require) end
  -- (the Summary's and the PC's Tera Type: src/dynamax_summary.lua draws it)
  if opts.summary then
    opts.summary.extra = function(Gr, mon, at) return U.summaryMark(Gr, mon, at) end
  end
  state.view = opts.view or function() return nil end
  state.Viewport = req(require, "src.render.GameViewport")
  state.Display = req(require, "src.core.game3.display")
  state.pages = {}
  -- (the tap: held while the button shows)
  if state.slot then state.slot:off() end
  state.slot = (opts.Slot and opts.mod) and opts.Slot.new(opts.mod, "input.pointer",
    function(nxt, game, ev) return U.pointer(nxt, game, ev) end) or nil
  -- (the button at the window's resolution: held while it shows)
  if state.hud then state.hud:off() end
  state.hud = (opts.Slot and opts.mod) and opts.Slot.new(opts.mod, "render.hud", function(nxt, game, viewport)
    local res = nxt(game, viewport)
    pcall(U.hudDraw, viewport)
    return res
  end) or nil
  -- (the HP box marks at the window's resolution with WoobleView: held while one waits)
  if state.markHud then state.markHud:off() end
  marks.n = 0
  state.markHud = (opts.Slot and opts.mod) and opts.Slot.new(opts.mod, "render.hud",
    function(nxt, game, ...) return U.markHud(nxt, game, ...) end) or nil
  local Ui = state.Ui
  if not (Ui and state.State and state.G) then return false, "no battle UI" end
  state.barSeen = U.watchBar(Ui)
  -- (OmniUI's battle widget, src/omni.lua's, draws the button on its deck when it is there)
  local GV = req(require, "src.core.GameVersion")
  local ohub = GV and rawget(GV, "__ndxOmni3")
  if type(ohub) == "table" then
    ohub.gimmick = function(layout) return U.omniDraw(layout) end
    ohub.zCard = function(slot) return U.zCard(slot) end
    ohub.mark = function(b, x, y, w) return U.omniMark(b, x, y, w) end
  end
  -- (Galar Rising's DYNAMAX button: ours draws it, in the same look)
  pcall(dynamax)
  local hub = rawget(Ui, "__ndxGimmickUi")
  if hub then
    hub.U = U
    return true
  end
  hub = { U = U }
  rawset(Ui, "__ndxGimmickUi", hub)

  -- the move menu's names while the Z-Moves show
  local Moves = state.Moves
  if Moves and type(Moves.displayName) == "function" then
    local displayName = Moves.displayName
    Moves.displayName = function(mv, ...)
      local u = hub.U
      if u and u._state.labels then
        local label = u._state.G.zLabel(mv)
        if label then return label end
      end
      return displayName(mv, ...)
    end
  end

  -- R picks it; leaving the move menu puts it back; with Z-Power picked, the menu on the Z-Moves
  local handleInput = Ui.handleInput
  Ui.handleInput = function(input, ...)
    local u = hub.U
    local st = Ui._st
    local mode = Ui._mode
    if not (u and input and st and (mode == "moves" or mode == "target")) then return handleInput(input, ...) end
    local s = u._state
    local G = s.G
    if s.keys then s.keys.setInput(input) end
    local b = activeBattler(Ui, s.State, st)
    if b and mode == "moves" and input:wasPressed("r") and not input:wasPressed("l") and u.toggle() then return true end
    -- (L cycles: not while it presses A too, FireRed / LeafGreen's L=A mode)
    if b and mode == "moves" and input:wasPressed("l") and not input:wasPressed("r") and not input:wasPressed("a")
      and u.cycle() then return true end
    local z = b and G.selected(b) == "z"
    if z and mode == "moves" and input:wasPressed("a") and not G.zSlot(b, Ui._moveIndex) then
      if s.Audio and s.Audio.playSe and s.Se and s.Se.SE_FAILURE then pcall(s.Audio.playSe, s.Se.SE_FAILURE) end
      return true
    end
    local swapped = z and G.zSwapIn(b)
    local ok, r = pcall(handleInput, input, ...)
    if swapped then G.zSwapOut(b) end
    if not ok then error(r, 0) end
    if b and Ui._mode == "menu" and G.selected(b) then G.select(st, b, nil) end
    return r
  end

  local draw = Ui.draw
  Ui.draw = function(w, h, ...)
    local u = hub.U
    local s = u and u._state
    local swapped, b = false, nil
    local mode = Ui._mode
    local st = Ui._st
    if s and st and (mode == "moves" or mode == "target") then
      b = activeBattler(Ui, s.State, st)
      if b and s.G.selected(b) == "z" then
        swapped = s.G.zSwapIn(b)
        s.labels = swapped
      end
    end
    -- (the Tera pattern: love.graphics.draw caught while one shows)
    local pt = u and u._pat
    local catching = false
    if pt and st and love and love.graphics then
      local okT, any = pcall(u.teraShown, Ui, s.State, st)
      if okT and any then
        local now = love.timer and love.timer.getTime() or 0
        pt.now = now
        if now - pt.jt >= u.PATTERN.STEP then
          pt.jt = now
          pt.jy = pt.jy + (math.random() * 2 - 1) * u.PATTERN.JITTER
        end
        pt.on, pt.t, pt.img = true, false, nil
        catching = u.catch(true)
      end
    end
    local ok, a, b2, c = pcall(draw, w, h, ...)
    if catching then u.catch(false) end
    if pt then pt.on, pt.t, pt.img = false, false, nil end
    if swapped then
      s.G.zSwapOut(b)
      s.labels = false
    end
    if not ok then error(a, 0) end
    if u and love and love.graphics then
      local s = u._state
      s.frame = (s.frame or 0) + 1
      local okS, kind, on, teraType = pcall(u.card)
      -- (at the window's resolution from render.hud; the UI's own pixels until that draws. OmniUI's
      -- deck draws its own: the tap below still wants the slot)
      local drawn = okS and kind and not u.omniLive()
      local hud = s.hud
      if drawn and hud then
        local H = u._hudAt
        H.kind, H.on, H.t, H.want = kind, on, teraType, s.frame
        local okN, n = false, 0
        if kind ~= "dynamax" then okN, n = pcall(u.offers) end
        H.n = okN and tonumber(n) or 0
        pcall(hud.on, hud)
      elseif hud and hud:held() then
        u._hudAt.kind = nil
        hud:off()
      end
      if drawn and not (hud and u.hudLive()) then pcall(u.drawButton, kind, on, teraType) end
      local slot = s.slot
      if slot then
        if okS and kind then pcall(slot.on, slot) elseif slot:held() then slot:off() end
      end
    end
    return a, b2, c
  end

  -- (the picture each Pokemon is drawn with: a Terastallized one's draw next gets the pattern)
  if type(Ui.sidePic) == "function" then
    local sidePic = Ui.sidePic
    Ui.sidePic = function(back, ign, picSp, form, shiny, personality, mon, ...)
      local entry = sidePic(back, ign, picSp, form, shiny, personality, mon, ...)
      local u = hub.U
      local pt = u and u._pat
      if pt and pt.on then
        pt.img, pt.t = nil, false
        if mon and type(entry) == "table" and entry.image then
          local t = u.teraOfMon(mon)
          if t then pt.img, pt.t = entry.image, t end
        end
      end
      return entry
    end
  end

  -- (Tera Blast's type, once Terastallized)
  if type(Ui.moveTypeOf) == "function" then
    local moveTypeOf = Ui.moveTypeOf
    Ui.moveTypeOf = function(mon, slot, def, ...)
      local u = hub.U
      if u and mon and slot then
        local id = u.teraBlastType(mon, slot)
        if id then return id end
      end
      return moveTypeOf(mon, slot, def, ...)
    end
  end

  -- (the HP box's mark: src/type_badges.lua's Healthbox.draw wrap asks it after each box)
  local Healthbox = req(require, "src.core.game3.battle.healthbox")
  if Healthbox and not rawget(Healthbox, "__ndxBoxMark") then
    rawset(Healthbox, "__ndxBoxMark", function(b, side, x, y, game)
      local u = hub.U
      if u then return u.boxMark(b, side, x, y, game) end
    end)
  end

  local Help = req(require, "src.ui.game3.help_system")
  if Help and type(Help.update) == "function" then
    local helpUpdate = Help.update
    Help.update = function(game, ...)
      local input = type(game) == "table" and game.input or nil
      local u = hub.U
      if u and not Help.open and input and input.wasPressed then
        -- (R while the button shows, L while it cycles: ours)
        local r, l = input:wasPressed("r"), input:wasPressed("l")
        if r and not l then
          local ok, kind = pcall(u.shown)
          if ok and kind then return false end
        elseif l and not r and not input:wasPressed("a") then
          local ok, yes = pcall(u.cycles)
          if ok and yes then return false end
        end
      end
      return helpUpdate(game, ...)
    end
  end
  return true
end

return U
