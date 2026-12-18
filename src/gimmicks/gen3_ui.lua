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
-- move cards show the Z-Moves (its move card provider, src/omni.lua, asks U.zCard).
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
local CURSOR = { mega = "cursor_mega", ultra = "cursor_ultra", z = "cursor_zmove", tera = "cursor_tera" }

-- whether the button shows now, and for what: kind, picked, and for Terastallization the Tera Type
function U.shown()
  local Ui, State, G = state.Ui, state.State, state.G
  local st = Ui and Ui._st
  if not (st and Ui._mode == "moves" and G and G.allowed(st)) then return nil end
  local b = activeBattler(Ui, State, st)
  if not b or b.side ~= "player" then return nil end
  local picked = G.selected(b)
  local kind, on = picked, true
  if not picked then kind, on = G.offer(st, b), false end
  if kind == "tera" then
    local row = G.teraOf(b)
    return kind, on, row and row.type
  end
  return kind, on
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
  elseif on then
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
-- bar (its exports.barTop, a row lower than the cart's 112) as BUTTON is over the cart's
U.BAR_TOP = 112
function U.buttonY()
  local B = U.BUTTON
  local okV, view = pcall(state.view)
  if not (okV and type(view) == "table" and type(view.barTop) == "function") then return B.y end
  local ok, row = pcall(view.barTop)
  row = ok and tonumber(row) or nil
  if row and row > U.BAR_TOP and row <= 160 then return B.y + (row - U.BAR_TOP) end
  return B.y
end

local function drawButton(kind, on, teraType)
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
U.TEXT = { right = 142, top = 6, bottom = 43, icon = { mega = 48, ultra = 50, z = 52, tera = 48 } }
-- (a word a line, as big as fits the band: two short lines read better than one small one)
U.LABELS = { mega = { "MEGA", "EVOLVE" }, ultra = { "ULTRA", "BURST" }, z = { "Z-MOVE" }, tera = { "TERA", "STALLIZE" } }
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

-- the button at (x, y), h window units tall, with its word; -> its width
local function paintButton(G, kind, on, teraType, x, y, h)
  local page, q, w, half = buttonArt(kind, on, teraType)
  if not page then return 0 end
  local k = h / half
  G.setColor(1, 1, 1, 1)
  G.draw(page, q, x, y, 0, k, k)
  local label = labelOf(kind, on, teraType)
  if not label then return w * k end
  local A = U.BAND
  local _, qy = q:getViewport()
  local cq = state.colQuad
  if not cq then
    cq = G.newQuad(0, 0, 1, 1, page:getDimensions())
    state.colQuad = cq
  end
  local c = state.fx.cells[CURSOR[kind]]
  cq:setViewport(c.x + A.src, qy, 1, half, page:getDimensions())
  G.draw(page, cq, x + A.x0 * k, y, 0, (A.x1 - A.x0) * k, k)
  -- (the word: as big as the band holds its lines, smaller till the widest fits)
  local n = #label
  local Tx = U.TEXT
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
    local tx = math.floor(x + (left + Tx.right) / 2 * k - font:getWidth(line) / 2 + 0.5)
    local ty = math.floor(cy + (i - 1) * lh + 0.5)
    G.setColor(0.09, 0.09, 0.11, 1)
    for dx = -o, o do
      for dy = -o, o do
        if dx ~= 0 or dy ~= 0 then G.print(line, tx + dx, ty + dy) end
      end
    end
    G.setColor(1, 1, 1, 1)
    G.print(line, tx, ty)
    G.print(line, tx + 1, ty)
  end
  return w * k
end
U.paintButton = paintButton

-- OmniUI's deck: the button over its top left corner (as Max Raids' DYNAMAX one), a game pixel two
-- window units grown with the display's scale, on whole screen pixels; where it went, for taps
U.OMNI_N = 2
local omniAt = { x = 0, y = 0, w = 0, h = 0, frame = -9 }
function U.omniDraw(layout)
  local deck = type(layout) == "table" and layout.deck
  if not (type(deck) == "table" and tonumber(deck.x) and tonumber(deck.y)) then return end
  local okS, kind, on, teraType = pcall(U.shown)
  if not (okS and kind) then return end
  local page, q, w, half = buttonArt(kind, on, teraType)
  if not page then return end
  local G = love.graphics
  local d = G.getDPIScale and G.getDPIScale() or 1
  if not (d and d > 0) then d = 1 end
  local n = math.max(1, math.floor(U.OMNI_N * d + 0.5)) / d
  local h = U.BUTTON.h * n
  local k = h / half
  local x = math.floor((deck.x + 10) * d + 0.5) / d
  local y = math.floor((deck.y - h - 6) * d + 0.5) / d
  omniAt.x, omniAt.y, omniAt.w, omniAt.h, omniAt.frame = x, y, w * k, h, state.frame or 0
  G.push("all")
  paintButton(G, kind, on, teraType, x, y, h)
  G.pop()
  local slot = state.slot
  if slot then pcall(slot.on, slot) end
end
-- whether OmniUI drew the button lately (then the game's own UI leaves it out)
local function omniLive() return (state.frame or 0) - omniAt.frame <= 2 end
U.omniLive = omniLive

U.drawButton = function(kind, on, teraType) return drawButton(kind, on, teraType) end

-- render.hud: the button at the window's resolution, where the game's UI went (WoobleView's uiMap,
-- else the engine's fit of the game: render.hud's viewport), on whole screen pixels. The game's UI
-- leaves it out while this one draws (hudLive); a host with no render.hud keeps the UI's.
local hudAt = { frame = -9, kind = nil, on = false, t = nil }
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
  paintButton(G, kind, hudAt.on, hudAt.t, x, y, h)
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
U.PATTERN = { K = 0.8, SPEED = 10, JITTER = 1.7, STEP = 0.05, ALPHA = 150 / 255 }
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
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  float a = Texel(tex, tc).a;
  if (a < 0.01) discard;
  vec2 t = tc;
  if (flip > 0.5) t.x = 1.0 - t.x;
  vec2 pos = origin + t * size;
  vec2 c = mod(pos * k + scroll, cell.zw);
  c = clamp(c, vec2(0.5), cell.zw - vec2(0.5));
  vec4 p = Texel(maskTex, (cell.xy + c) / maskSize);
  return vec4(p.rgb, eva * a * p.a * color.a);
}
]]
local pat = { tried = false, sh = nil, page = nil, cells = {}, o = { 0, 0 }, s = { 0, 0 }, sc = { 0, 0 },
  cell = { 0, 0, 1, 1 }, ms = { 1, 1 }, jy = 0, jt = 0, now = 0,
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

function U.boxMark(b, side, x, y, game)
  local G, fx = state.G, state.fx
  local spot = U.MARK[side]
  if not (game and G and fx and spot and type(b) == "table") then return end
  local shown = G.heldOf(b) or b
  local kind, what = G.markOf(shown)
  if not kind then return end
  local name = MARK_CELL[kind]
  if type(name) == "table" then name = name[what] end
  if kind == "tera" then name = "tera_types" end
  local c = name and fx.cells[name]
  local page = c and pageOf(c.page)
  if not page then return end
  local cy, h = c.y, c.h
  if kind == "tera" then
    local row = G.TERA_ROW[what]
    if not row then return end
    h = c.h / U.TERA_ICONS
    cy = c.y + row * h
  end
  local q = state.markQuad
  if not q then
    q = love.graphics.newQuad(0, 0, 1, 1, page:getDimensions())
    state.markQuad = q
  end
  q:setViewport(c.x, cy, c.w, h, page:getDimensions())
  local k = spot.size / math.max(c.w, h)
  local Gr = love.graphics
  Gr.setColor(1, 1, 1, 1)
  Gr.draw(page, q, x + spot.x + (spot.size - c.w * k) / 2, y + spot.y + (spot.size - h * k) / 2, 0, k, k)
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

-- R or a tap for the Pokemon choosing: the first change it can make, then the next (a Pokemon
-- holding a Z-Crystal may Terastallize instead), then none
function U.toggle()
  local Ui, G = state.Ui, state.G
  local st = Ui and Ui._st
  local b = st and activeBattler(Ui, state.State, st)
  local kind, picked = U.shown()
  if not (b and kind) then return false end
  G.select(st, b, G.nextOffer(st, b, picked and kind or nil))
  if state.Audio and state.Audio.playSe and state.Se and state.Se.SE_SELECT then pcall(state.Audio.playSe, state.Se.SE_SELECT) end
  return true
end

-- input.pointer: a press on the button
function U.pointer(nxt, game, ev)
  if type(ev) == "table" and ev.phase == "pressed" then
    local kind = U.shown()
    if kind and omniLive() then
      local x, y = tonumber(ev.x) or -1, tonumber(ev.y) or -1
      local A = omniAt
      if x >= A.x and y >= A.y and x <= A.x + A.w and y <= A.y + A.h and U.toggle() then return true end
    elseif kind then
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
  local Ui = state.Ui
  if not (Ui and state.State and state.G) then return false, "no battle UI" end
  -- (OmniUI's battle widget, src/omni.lua's, draws the button on its deck when it is there)
  local GV = req(require, "src.core.GameVersion")
  local ohub = GV and rawget(GV, "__ndxOmni3")
  if type(ohub) == "table" then
    ohub.gimmick = function(layout) return U.omniDraw(layout) end
    ohub.zCard = function(slot) return U.zCard(slot) end
  end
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
    local b = activeBattler(Ui, s.State, st)
    if b and mode == "moves" and input:wasPressed("r") and not input:wasPressed("l") and u.toggle() then return true end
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
      local okS, kind, on, teraType = pcall(u.shown)
      -- (at the window's resolution from render.hud; the UI's own pixels until that draws. OmniUI's
      -- deck draws its own: the tap below still wants the slot)
      local drawn = okS and kind and not u.omniLive()
      local hud = s.hud
      if drawn and hud then
        u._hudAt.kind, u._hudAt.on, u._hudAt.t, u._hudAt.want = kind, on, teraType, s.frame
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
      if u and not Help.open and input and input.wasPressed and input:wasPressed("r") and not input:wasPressed("l") then
        local ok, kind = pcall(u.shown)
        if ok and kind then return false end
      end
      return helpUpdate(game, ...)
    end
  end
  return true
end

return U
