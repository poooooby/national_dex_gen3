-- A form change played over the screen, outside a battle (an item used from the Bag, a held item
-- given or taken): the change's effect (src/forms/fx.lua) on the Pokemon's picture in the middle
-- of the window, with its line in a bar under it. The same on every game; the game's side is a
-- host:
--   Fx                     src/forms/fx.lua
--   picture(key, shiny, mon)   a species' front picture, a LOVE image (any size: drawn into a
--                          64 px box); `mon` is the Pokemon changing (opts.mon), when given
--   cry(key)               play its cry
--   sound(cue)             play the effect's sound (src/forms/fx.lua Fx.SOUNDS)
--   hold() / release()     hold the game still while it plays, and let it go: the player does not
--                          walk (no wild or trainer battle can start under it) and nothing
--                          underneath takes a button. holds() -> is it held now
--   unit                   the game screen's height in its own pixels (160, or the Game Boy's 144)
--
--   local S = Scene.new(host)
--   S.install(mod, Slot)                                    (src/hook_slot.lua)
--   S.play(from, to, rule, toForm, typeName, opts) -> started   opts: { shiny, mon, cry = key, text,
--                                                               onDone = function() when it ends }
--   S.active() / S.holds()
--   S.watchdog()   call from whatever the game still runs each frame while held: ends the scene
--                  half a second late should the drawing ever stop, so the game is never left held
--
-- Drawn from render.hud, held through the hook slot only while a scene plays. The wrap has the
-- highest priority (it runs first and so draws last, after its next()): over another mod's
-- screens too (WoobleSpritePack draws its party screen from render.hud at 0). It runs on the clock, not on
-- frames: a game running fast shows it at its own pace.
local Scene = {}

local SHADER = [[
extern vec3 tintc;
extern float amt;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec4 p = Texel(tex, tc);
  p.rgb = mix(p.rgb, tintc * p.a, amt);
  return p * color;
}
]]
local LEAD, TAIL, FADE = 14, 40, 8
local PRIORITY = 1000

-- ---- what the pages draw every frame, made once and looked up by value after (a page is up for
-- as long as the player reads it: nothing in its draw makes a table, a closure or a string)
local EMPTY = {}                                  -- (read only)
local MAG_TINT = { 0.99, 0.84, 0.89 }
local memoUpper, memoQuoted, memoShort, memoKickTall, memoKickWide = {}, {}, {}, {}, {}
local memoListOn, memoListOff, memoNumbered, memoLines = {}, {}, {}, {}
local function upper(s)
  local v = memoUpper[s]
  if not v then v = s:upper(); memoUpper[s] = v end
  return v
end
-- fmt:format(n), e.g. ("No. %02d"):format(3)
local function numbered(fmt, n)
  local byN = memoNumbered[fmt]
  if not byN then byN = {}; memoNumbered[fmt] = byN end
  local v = byN[n]
  if not v then v = fmt:format(n); byN[n] = v end
  return v
end
local function quoted(s)
  local v = memoQuoted[s]
  if not v then v = "\"" .. s .. "\""; memoQuoted[s] = v end
  return v
end
-- a trim's name without " Trim" (the contact sheet's tiles are small)
local function shortLabel(s)
  local v = memoShort[s]
  if not v then v = (s:gsub(" Trim$", "")); memoShort[s] = v end
  return v
end
-- the magazine's kicker with the region: one row on a narrow page, two on a wide one
local function kickerLine(kicker, tall)
  local memo = tall and memoKickTall or memoKickWide
  local v = memo[kicker]
  if not v then v = kicker:upper() .. (tall and "   KALOS" or "\nKALOS"); memo[kicker] = v end
  return v
end
-- a plain list's row: "> " before the one the cursor is on
local function listLine(label, on)
  local memo = on and memoListOn or memoListOff
  local v = memo[label]
  if not v then v = (on and "> " or "  ") .. label; memo[label] = v end
  return v
end
-- a sticker's words, its lines as written ("\n" between them): { n, longest, [1..n] = line }
local function wordLines(words)
  local v = memoLines[words]
  if not v then
    v = { n = 0, longest = "" }
    for line in (words .. "\n"):gmatch("(.-)\n") do
      v.n = v.n + 1
      v[v.n] = line
      if #line > #v.longest then v.longest = line end
    end
    memoLines[words] = v
  end
  return v
end
-- how many lines `text` wraps to in `font` at `width` (Font:getWrap makes a table a call): the last
-- width asked per font and text
local memoWraps = setmetatable({}, { __mode = "k" })
local function wrapCount(font, text, width)
  local byText = memoWraps[font]
  if not byText then byText = {}; memoWraps[font] = byText end
  local e = byText[text]
  if not e then e = {}; byText[text] = e end
  if e.width ~= width then
    local _, lines = font:getWrap(text, width)
    e.width, e.n = width, #lines
  end
  return e.n
end
-- a starburst's corners (x, y pairs), filled in place each draw: PTS[1..ptsN]
local PTS, ptsN = {}, 0

function Scene.new(host)
  local S = { pose = {}, fonts = {}, queue = {} }
  local Fx = host.Fx

  local function total(st) return LEAD + st.spec.frames + TAIL end

  -- The game is held once, however many things ask (a list, then the scene its pick starts), and
  -- let go once: a second hold on top of the first would be left behind.
  local function hold()
    -- (nothing playing: whatever hold there was is gone - the game may have cleared it itself)
    if not S.now and not S.list and not S.picking then S.held = false end
    if S.held then return end
    S.held = true
    if host.hold then pcall(host.hold) end
  end
  local function release()
    if not S.held then return end
    S.held = false
    if host.release then pcall(host.release) end
  end

  -- (a scene asked for while one plays waits its turn: the game stays held between them)
  local function finish()
    local done = S.now and S.now.onDone
    S.now = nil
    -- (what the caller does next - a move to offer - once its scene is over)
    if done then pcall(done) end
    local nextUp = table.remove(S.queue, 1)
    if nextUp then
      nextUp.t0 = love.timer.getTime()
      S.now = nextUp
      return
    end
    release()
  end

  local function fontOf(px)
    px = math.max(8, math.floor(px))
    local f = S.fonts[px]
    if f == nil then
      local ok, made = pcall(love.graphics.newFont, px)
      f = ok and made or false
      S.fonts[px] = f
    end
    return f or nil
  end

  local drawList                                  -- (defined with the list, below)
  local function draw()
    if S.list then return drawList() end
    local st = S.now
    if not st then return false end
    local G = love.graphics
    local frame = math.floor((love.timer.getTime() - st.t0) * 60)
    local all = total(st)
    if frame >= all then
      finish()
      return S.now ~= nil
    end
    local f = frame - LEAD
    if not st.sounded and f >= 0 then
      st.sounded = true
      if st.spec.sound and host.sound then pcall(host.sound, st.spec.sound) end
    end
    if not st.swapped and Fx.swapped(st.spec, f) then
      st.swapped = true
      if st.cry and host.cry then pcall(host.cry, st.cry) end
    end
    local img = st.swapped and st.to or st.from
    local w, h = G.getDimensions()
    local unit = math.max(1, math.floor(h / (host.unit or 160)))
    local K = unit * 1.5
    local env = math.min(1, frame / FADE, (all - frame) / FADE)
    local q = Fx.pose(st.spec, f, S.pose)
    local col = st.spec.colour
    -- (both pictures fill the same box: the bigger form stands bigger)
    K = K * (st.swapped and st.restTo or st.restFrom)
    G.push("all")
    G.origin()
    G.setScissor()
    G.setShader()
    G.setBlendMode("alpha")
    -- (dark enough that a party screen underneath, which already shows the new form and its own
    -- copy of the line, does not give the change away or read through the bar)
    G.setColor(0, 0, 0, 0.80 * env)
    G.rectangle("fill", 0, 0, w, h)
    -- a soft ring of the effect's colour behind the picture, as strong as the silhouette
    local cx, feet = math.floor(w / 2), math.floor(h / 2 + 30 * K)
    local glow = q.tint * env
    if glow > 0 then
      for i = 3, 1, -1 do
        G.setColor(col[1], col[2], col[3], 0.10 * glow)
        G.circle("fill", cx, feet - 28 * K * q.sy, (26 + i * 9) * K * (0.9 + 0.1 * q.sx))
      end
    end
    if img then
      local iw, ih = img:getDimensions()
      if S.shader == nil then
        local okS, sh = pcall(G.newShader, SHADER)
        S.shader = okS and sh or false
      end
      if S.shader and q.tint > 0 then
        S.shader:send("tintc", col)
        S.shader:send("amt", q.tint)
        G.setShader(S.shader)
      end
      G.setColor(1, 1, 1, q.alpha * env)
      G.draw(img, cx + q.ox * K, feet + q.oy * K, q.rot, K * q.sx * 64 / iw, K * q.sy * 64 / ih, iw / 2, ih)
      G.setShader()
    else
      -- no picture to show (no sprite mod draws this species): the effect's light alone, a ball
      -- that moves, swells and fades as the picture would
      local a = q.alpha * env * (0.35 + 0.65 * q.tint)
      local mx, my = cx + q.ox * K, feet + q.oy * K - 26 * K * q.sy
      G.setColor(col[1], col[2], col[3], a)
      G.ellipse("fill", mx, my, 22 * K * q.sx, 26 * K * q.sy)
      G.setColor(1, 1, 1, 0.5 * a)
      G.ellipse("fill", mx, my, 13 * K * q.sx, 16 * K * q.sy)
    end
    for i = 1, Fx.SPARKS do
      local dx, dy, size, a = Fx.spark(st.spec, f, i)
      if dx then
        G.setColor(col[1], col[2], col[3], a * env)
        G.rectangle("fill", cx + (dx - size / 2) * K, feet + (dy - 28 - size / 2) * K, size * K, size * K)
      end
    end
    -- the change's line, in a bar under the picture, from the moment the picture changes
    if st.text and st.swapped then
      local font = fontOf(9 * unit)
      if font then
        local shown = math.min(1, (f - st.spec.swapFrame) / 10) * env
        local tw, th = font:getWidth(st.text), font:getHeight()
        local padX, padY = 8 * unit, 4 * unit
        local bw = math.min(w - 8 * unit, tw + padX * 2)
        local bx, by = math.floor(w / 2 - bw / 2), math.floor(h / 2 + 52 * unit)
        G.setColor(0.06, 0.07, 0.10, 0.88 * shown)
        G.rectangle("fill", bx, by, bw, th + padY * 2, 3 * unit, 3 * unit)
        G.setColor(col[1], col[2], col[3], 0.9 * shown)
        G.rectangle("fill", bx, by, bw, unit)
        G.setFont(font)
        G.setColor(1, 1, 1, shown)
        G.printf(st.text, bx + padX, by + padY, bw - padX * 2, "center")
      end
    end
    G.pop()
    return true
  end

  -- ---- a list to choose from (the Rotom Catalog's appliances, the Grooming Clippers' trims), over the
  -- screen like the scene, the game held the same way.
  --   S.choose({ title, options = { { label, note, current = bool, value } }, onPick = fn })
  -- (with `style`: a printed page of tiles, see THEMES below)
  -- onPick(option) on A, onPick(nil) on B. S.input(input) each frame while it is up (the host
  -- hands the game's input: wasPressed("up" | "down" | "a" | "b")).
  -- A list with a `style` is a printed page instead: every choice a tile with its picture.
  --   catalog    a mail-order catalogue page (the Rotom Catalog's appliances)
  --   magazine   a style magazine's spread (Furfrou's trims)
  -- opts: style, heading (the masthead), kicker (the line beside it), folio (the page number),
  -- shiny, mon; each option `key` = the species whose picture it shows (host.picture).
  -- Each page is a printed sheet: a featured product (the choice the cursor is on), big, with
  -- its selling points, beside the small pictures of all of them. option.page (data rule
  -- `page`): { tagline, features = { ... }, copy, tint = { r, g, b } }.
  local THEMES = {
    catalog = { cols = 2, colsTall = 3,
      paper = { 0.96, 0.93, 0.83 }, ink = { 0.13, 0.12, 0.11 }, red = { 0.74, 0.11, 0.10 }, cream = { 1, 0.97, 0.88 },
      yellow = { 0.99, 0.82, 0.14 }, soft = { 0.42, 0.38, 0.32 }, card = { 1, 0.99, 0.94 } },
    magazine = { cols = 5, colsTall = 5,
      paper = { 0.99, 0.94, 0.95 }, ink = { 0.09, 0.08, 0.10 }, pink = { 0.93, 0.20, 0.50 }, white = { 1, 1, 1 },
      gold = { 0.80, 0.63, 0.28 }, soft = { 0.44, 0.38, 0.42 }, card = { 1, 1, 1 } },
  }
  local function ink(col, a) love.graphics.setColor(col[1], col[2], col[3], a or 1) end
  local function gridCols(style, w, h)
    local T = THEMES[style]
    return w < h and T.colsTall or T.cols
  end
  -- text: a face that fits a width; bold (printed twice); slanted
  local function fit(text, maxW, px, least)
    local f = fontOf(px)
    for _ = 1, 6 do
      if not f or f:getWidth(text) <= maxW or px <= (least or 8) then break end
      px = math.max(least or 8, px * maxW / f:getWidth(text) * 0.97)
      f = fontOf(px)
    end
    return f
  end
  local function bold(G, f, text, x, y, u)
    G.setFont(f)
    G.print(text, x, y)
    G.print(text, x + math.max(1, f:getHeight() * 0.04), y)
  end
  local function slant(G, f, text, x, y, wrap, align)
    G.push()
    G.translate(x, y + f:getHeight())
    G.shear(-0.22, 0)
    G.setFont(f)
    if wrap then G.printf(text, 0, -f:getHeight(), wrap, align or "left") else G.print(text, 0, -f:getHeight()) end
    G.pop()
  end
  -- a starburst sticker, its words inside, tilted
  local function burst(G, cx, cy, r, points, tilt, fill, edge, words, wordsInk, f)
    local pts, n = PTS, 0
    for i = 0, points * 2 - 1 do
      local a = tilt + i * math.pi / points
      local rr = (i % 2 == 0) and r or r * 0.78
      pts[n + 1] = cx + math.cos(a) * rr
      pts[n + 2] = cy + math.sin(a) * rr
      n = n + 2
    end
    -- (a burst with fewer points than the last: the old corners off the end)
    for i = n + 1, ptsN do pts[i] = nil end
    ptsN = n
    ink(fill)
    for i = 1, n - 2, 2 do G.polygon("fill", cx, cy, pts[i], pts[i + 1], pts[i + 2], pts[i + 3]) end
    G.polygon("fill", cx, cy, pts[n - 1], pts[n], pts[1], pts[2])
    if edge then
      ink(edge)
      G.polygon("line", pts)
    end
    if words then
      -- (its lines as written, "\n" between them, in the biggest face that stays inside)
      local lines = wordLines(words)
      local face = fit(lines.longest, r * 1.42, math.min(f, r * 1.3 / lines.n), 8)
      if face then
        G.push()
        G.translate(cx, cy)
        G.rotate(tilt)
        ink(wordsInk)
        local y = -lines.n * face:getHeight() / 2
        for k = 1, lines.n do
          local line = lines[k]
          bold(G, face, line, -face:getWidth(line) / 2, y)
          y = y + face:getHeight()
        end
        G.pop()
      end
    end
  end
  local function dots(G, x, y, w, h, step, r, col, a)
    ink(col, a)
    local row = 0
    for yy = y + step / 2, y + h, step do
      for xx = x + step / 2 + (row % 2) * step / 2, x + w, step do G.circle("fill", xx, yy, r) end
      row = row + 1
    end
  end
  local function picture(G, c, o, x, y, box, lift)
    if o.img == nil then
      local okP, img = pcall(host.picture, o.key, c.shiny, c.mon)
      o.img = okP and img or false
    end
    if o.img then
      local iw, ih = o.img:getDimensions()
      G.setColor(1, 1, 1, 1)
      G.draw(o.img, x, y - (lift or 0), 0, box / iw, box / ih)
      return true
    end
    return false
  end
  -- the sheet, and where the featured product and the small pictures go on it
  -- (worked out when the window's size changes, kept on the list for the frames after: c.sheet)
  local function sheet(c, T, headH, footH)
    local G = love.graphics
    local w, h = G.getDimensions()
    local L = c.sheet
    if not (L and L.w == w and L.h == h and L.T == T and L.headH == headH and L.footH == footH
        and L.count == #c.options) then
      local tall = w < h
      local m = math.floor(math.min(w, h) * 0.03)
      local ph = h - 2 * m
      local pw = math.min(w - 2 * m, math.floor(ph * (tall and 0.72 or 1.5)))
      local px, py = math.floor((w - pw) / 2), math.floor((h - ph) / 2)
      local u = tall and pw / 120 or ph / 160
      L = { G = G, w = w, h = h, px = px, py = py, pw = pw, ph = ph, u = u, tall = tall,
        T = T, headH = headH, footH = footH, count = #c.options }
      local top, bottom = py + headH * u, py + ph - footH * u
      if tall then
        local split = top + (bottom - top) * 0.56
        L.hx, L.hy, L.hw, L.hh = px + 5 * u, top + 3 * u, pw - 10 * u, split - top - 5 * u
        L.gx, L.gy, L.gw, L.gh = px + 5 * u, split, pw - 10 * u, bottom - split - 2 * u
      else
        local split = px + pw * 0.50
        L.hx, L.hy, L.hw, L.hh = px + 5 * u, top + 3 * u, split - px - 7 * u, bottom - top - 5 * u
        L.gx, L.gy, L.gw, L.gh = split + 1 * u, top + 3 * u, px + pw - split - 6 * u, bottom - top - 5 * u
      end
      L.cols = tall and T.colsTall or T.cols
      L.rows = math.ceil(#c.options / L.cols)
      c.sheet = L
    end
    c.cols = L.cols
    local u, px, py, pw, ph = L.u, L.px, L.py, L.pw, L.ph
    G.push("all")
    G.origin()
    G.setScissor()
    G.setShader()
    G.setBlendMode("alpha")
    G.setLineWidth(math.max(1, u * 0.5))
    G.setLineJoin("miter")
    G.setColor(0, 0, 0, 0.76)
    G.rectangle("fill", 0, 0, w, h)
    G.setColor(0, 0, 0, 0.4)
    G.rectangle("fill", px + 3 * u, py + 3 * u, pw, ph)
    ink(T.paper, 0.8)
    G.rectangle("fill", px + 1.5 * u, py + 1.5 * u, pw, ph)
    ink(T.paper)
    G.rectangle("fill", px, py, pw, ph)
    G.setScissor(px, py, pw, ph)
    return L
  end
  local function now() return love.timer.getTime() end

  -- ---- the appliance catalogue: a store's mail-order page
  local function drawCatalog(c, T)
    local L = sheet(c, T, 40, 15)
    local G, u, px, py, pw, ph = L.G, L.u, L.px, L.py, L.pw, L.ph
    local o = c.options[c.index]
    local pg = type(o.page) == "table" and o.page or EMPTY
    local tint = pg.tint or T.yellow
    local tiny, small, mid = fontOf(4.6 * u), fontOf(5.6 * u), fontOf(7.5 * u)
    if not (tiny and small and mid) then G.pop() return true end
    -- the store's strip, then the red masthead
    ink(T.ink)
    G.rectangle("fill", px, py, pw, 7 * u)
    ink(T.cream)
    do
      -- (a narrow page has room for the promise alone)
      local store, promise = "ROTOM & CO.", "SATISFACTION GUARANTEED! IT'S FREE AINT IT?"
      local both = tiny:getWidth(store) + tiny:getWidth(promise) + 14 * u <= pw
      local f = both and tiny or fit(promise, pw - 10 * u, 4.6 * u, 8)
      G.setFont(f)
      if both then G.print(store, px + 5 * u, py + (7 * u - f:getHeight()) / 2) end
      G.printf(promise, px, py + (7 * u - f:getHeight()) / 2, pw - (both and 5 * u or 0), both and "right" or "center")
    end
    ink(T.red)
    G.rectangle("fill", px, py + 7 * u, pw, 24 * u)
    dots(G, px, py + 7 * u, pw, 24 * u, 3 * u, 0.5 * u, T.ink, 0.10)
    local title = tostring(c.heading or "CATALOG")
    local big = fit(title, pw - 52 * u, 17 * u, 10)
    ink(T.ink, 0.45)
    bold(G, big, title, px + 6.8 * u, py + 7.8 * u + (24 * u - big:getHeight()) / 2, u)
    ink(T.cream)
    bold(G, big, title, px + 6 * u, py + 7 * u + (24 * u - big:getHeight()) / 2, u)
    ink(T.yellow)
    G.rectangle("fill", px + 6 * u, py + 27.5 * u, big:getWidth(title) + 2 * u, 1.2 * u)
    burst(G, px + pw - 21 * u, py + 20 * u, 15 * u, 12, -0.22 + math.sin(now() * 2) * 0.03, T.yellow, T.ink,
      tostring(c.kicker or "NEW!"), T.red, 7 * u)
    -- the question, on a yellow highlighter stroke
    local q = tostring(c.title or "")
    ink(T.yellow)
    G.rectangle("fill", px + 5 * u, py + 33.5 * u, mid:getWidth(q) + 4 * u, 6 * u)
    ink(T.ink)
    bold(G, mid, q, px + 7 * u, py + 36.5 * u - mid:getHeight() / 2, u)
    -- the featured product
    local hx, hy, hw, hh = L.hx, L.hy, L.hw, L.hh
    ink(T.card)
    G.rectangle("fill", hx, hy, hw, hh)
    ink(T.ink)
    G.rectangle("line", hx, hy, hw, hh)
    G.rectangle("line", hx + u, hy + u, hw - 2 * u, hh - 2 * u)
    local side = L.tall                             -- (tall page: picture left, words right)
    local box = side and math.min(hw * 0.44, hh - 8 * u) or math.min(hw - 16 * u, hh * 0.36)
    local bx, by = side and hx + 4 * u or hx + (hw - box) / 2, hy + (side and (hh - box) / 2 or 6 * u)
    ink(tint, 0.9)
    G.circle("fill", bx + box / 2, by + box / 2, box * 0.50)
    dots(G, bx, by, box, box, 2.6 * u, 0.55 * u, T.card, 0.35)
    ink(T.ink, 0.18)
    G.ellipse("fill", bx + box / 2, by + box * 0.93, box * 0.30, box * 0.045)
    if not picture(G, c, o, bx, by, box, math.sin((now() - (c.t0 or 0)) * 4) * u) then
      ink(T.card, 0.6)
      G.circle("fill", bx + box / 2, by + box / 2, box * 0.22)
    end
    G.setFont(tiny)
    ink(T.soft)
    G.print(numbered("MODEL RT-479-%02d", c.index), hx + 3 * u, hy + 2.5 * u)
    if o.current then
      burst(G, bx + box * 0.88, by + box * 0.14, 10 * u, 10, 0.2, T.red, T.ink, "IN\nUSE", T.cream, 6 * u)
    else
      burst(G, bx + box * 0.88, by + box * 0.14, 10 * u, 10, 0.2, T.yellow, T.ink, "ORDER\nNOW", T.red, 5 * u)
    end
    local tx = side and bx + box + 4 * u or hx + 5 * u
    local tw = hx + hw - 5 * u - tx
    local ty = side and hy + 7 * u or by + box + 2 * u
    local label = upper(tostring(o.label or ""))
    local nameF = fit(label, tw, 10 * u, 9)
    ink(T.red)
    bold(G, nameF, label, tx, ty, u)
    ty = ty + nameF:getHeight()
    if pg.tagline then
      ink(T.ink)
      slant(G, small, tostring(pg.tagline), tx + 1.2 * u, ty)
      ty = ty + small:getHeight() + u
    end
    ink(T.ink)
    G.rectangle("fill", tx, ty, tw, math.max(1, 0.5 * u))
    ty = ty + 2 * u
    -- (the selling points, or the choice's note alone)
    local feats = type(pg.features) == "table" and pg.features or nil
    for k = 1, math.huge do
      local line
      if feats then line = feats[k] elseif k == 1 then line = o.note end
      if line == nil then break end
      if ty + small:getHeight() > hy + hh - 11 * u then break end
      ink(T.red)
      G.setLineWidth(math.max(2, 1.1 * u))
      G.line(tx, ty + small:getHeight() * 0.55, tx + 1.6 * u, ty + small:getHeight() * 0.85, tx + 4.4 * u, ty + small:getHeight() * 0.2)
      G.setLineWidth(math.max(1, u * 0.5))
      ink(T.ink)
      G.setFont(small)
      local lines = wrapCount(small, tostring(line), tw - 7 * u)
      G.printf(tostring(line), tx + 7 * u, ty, tw - 7 * u, "left")
      ty = ty + lines * small:getHeight() + 0.8 * u
    end
    -- the price tag: the Catalog itself is the price
    -- (its two small lines in a face that stays inside the tag, tails of the letters included)
    local pgh = 8.5 * u
    local tagF = fontOf((pgh - 1.8 * u) / 2.4) or tiny
    if tagF:getHeight() * 2 > pgh - 1.6 * u then tagF = fontOf(8) or tagF end
    local pgw = math.min(tw, 10 * u + mid:getWidth("FREE") + tagF:getWidth("with your") + 3 * u)
    local pgx, pgy = tx, hy + hh - pgh - 2.5 * u
    ink(T.yellow)
    G.polygon("fill", pgx, pgy + pgh / 2, pgx + 4 * u, pgy, pgx + pgw, pgy, pgx + pgw, pgy + pgh, pgx + 4 * u, pgy + pgh)
    ink(T.ink)
    G.polygon("line", pgx, pgy + pgh / 2, pgx + 4 * u, pgy, pgx + pgw, pgy, pgx + pgw, pgy + pgh, pgx + 4 * u, pgy + pgh)
    G.circle("fill", pgx + 3.4 * u, pgy + pgh / 2, 0.8 * u)
    bold(G, mid, "FREE", pgx + 6.5 * u, pgy + (pgh - mid:getHeight()) / 2, u)
    G.setFont(tagF)
    G.printf("with your\nCatalog", pgx + 8 * u + mid:getWidth("FREE"), pgy + (pgh - tagF:getHeight() * 2) / 2, pgw, "left")
    -- every model, small
    local gap = 2.5 * u
    local cw, ch = (L.gw - (L.cols - 1) * gap) / L.cols, (L.gh - (L.rows - 1) * gap) / L.rows
    local longest = ""
    for _, it in ipairs(c.options) do
      if #tostring(it.label or "") > #longest then longest = tostring(it.label or "") end
    end
    local nf = fit(longest, cw - 3 * u, 6 * u, 8)
    local longSub = ""
    for _, it in ipairs(c.options) do
      local sub = tostring(type(it.page) == "table" and it.page.tagline or it.note or "")
      if #sub > #longSub then longSub = sub end
    end
    local sf = fit(longSub, cw - 3 * u, 4.6 * u, 8) or tiny
    for i, it in ipairs(c.options) do
      local x = L.gx + ((i - 1) % L.cols) * (cw + gap)
      local y = L.gy + math.floor((i - 1) / L.cols) * (ch + gap)
      local on = i == c.index
      ink(on and T.yellow or T.card)
      G.rectangle("fill", x, y, cw, ch)
      local b = math.max(8, math.min(cw - 4 * u, ch - nf:getHeight() - sf:getHeight() - 5 * u))
      picture(G, c, it, x + (cw - b) / 2, y + 2 * u, b)
      G.setFont(tiny)
      ink(T.soft)
      G.print(numbered("No. %02d", i), x + 1.5 * u, y + 1.2 * u)
      ink(T.ink)
      bold(G, nf, tostring(it.label or ""), x + (cw - nf:getWidth(tostring(it.label or ""))) / 2, y + ch - nf:getHeight() - sf:getHeight() - 2 * u, u)
      local sub = type(it.page) == "table" and it.page.tagline or it.note
      if sub then
        G.setFont(sf)
        ink(T.soft)
        G.printf(tostring(sub), x + u, y + ch - sf:getHeight() - 1.4 * u, cw - 2 * u, "center")
      end
      if it.current then
        local rw = tiny:getWidth("IN USE") + 3 * u
        ink(T.red)
        G.rectangle("fill", x + cw - rw, y, rw, tiny:getHeight() + u)
        ink(T.cream)
        G.setFont(tiny)
        G.print("IN USE", x + cw - rw + 1.5 * u, y + 0.5 * u)
      end
      if on then
        G.setLineWidth(math.max(2, 1.4 * u))
        ink(T.red)
        G.rectangle("line", x, y, cw, ch)
        G.setLineWidth(math.max(1, u * 0.5))
      else
        ink(T.ink, 0.5)
        G.rectangle("line", x, y, cw, ch)
      end
    end
    -- the order form: a coupon to cut out
    local fy = py + ph - 13 * u
    ink(T.ink)
    for x = px + 5 * u, px + pw - 8 * u, 4 * u do G.rectangle("fill", x, fy, 2.4 * u, math.max(1, 0.5 * u)) end
    local fine = "The appliance's move is learned on delivery and returned with it."
    local ff = fit(fine, pw - 12 * u, 4.6 * u, 8) or tiny
    G.setFont(ff)
    ink(T.soft)
    G.print(fine, px + 6 * u, fy + 2 * u)
    ink(T.ink)
    bold(G, small, "A: ORDER      B: CLOSE", px + 6 * u, fy + 2.4 * u + ff:getHeight(), u)
    G.setFont(tiny)
    ink(T.soft)
    G.printf("ORDER FORM  479", px, fy + 3.2 * u + ff:getHeight(), pw - 6 * u, "right")
    G.pop()
    return true
  end

  -- ---- LaFurfrou Magazine: a fashion magazine's page, this season's looks
  local function drawMagazine(c, T)
    local L = sheet(c, T, 34, 12)
    local G, u, px, py, pw, ph = L.G, L.u, L.px, L.py, L.pw, L.ph
    local o = c.options[c.index]
    local pg = type(o.page) == "table" and o.page or EMPTY
    local tint = pg.tint or MAG_TINT
    local tiny, small, mid = fontOf(4.6 * u), fontOf(5.8 * u), fontOf(7.5 * u)
    if not (tiny and small and mid) then G.pop() return true end
    -- the masthead: the name huge, the picture allowed to stand over it
    local title = tostring(c.heading or "LaFurfrou")
    local big = fit(title, L.tall and pw - 16 * u or pw - 70 * u, L.tall and 21 * u or 26 * u, 12)
    ink(T.pink)
    G.rectangle("fill", px, py, pw, 2.2 * u)
    ink(T.ink)
    slant(G, big, title, px + 6 * u, py + 3 * u)
    slant(G, big, title, px + 6 * u + math.max(1, 0.7 * u), py + 3 * u)
    local mw = big:getWidth(title)
    G.setFont(tiny)
    local spaced = "M A G A Z I N E"
    if L.tall then
      -- (a narrow page: the name across it, the small print in one row under it)
      ink(T.pink)
      G.print(spaced, px + 6 * u, py + 30 * u - tiny:getHeight() - u)
      ink(T.ink)
      G.printf(kickerLine(tostring(c.kicker or ""), true), px, py + 30 * u - tiny:getHeight() - u, pw - 6 * u, "right")
    else
      ink(T.pink)
      G.print(spaced, px + 9 * u + mw, py + 3 * u + big:getHeight() * 0.62)
      ink(T.ink)
      G.printf(kickerLine(tostring(c.kicker or ""), false), px, py + 6 * u, pw - 6 * u, "right")
    end
    G.rectangle("fill", px + 6 * u, py + 31 * u, pw - 12 * u, math.max(1, 0.4 * u))
    -- the look of the page: its picture on a soft round of its colour, stripes behind
    local hx, hy, hw, hh = L.hx, L.hy, L.hw, L.hh
    ink(tint, 0.55)
    G.rectangle("fill", hx, hy, hw, hh)
    G.setScissor(math.floor(hx), math.floor(hy), math.ceil(hw), math.ceil(hh))
    ink(T.white, 0.35)
    G.setLineWidth(3 * u)
    for d = -hh, hw, 9 * u do G.line(hx + d, hy + hh, hx + d + hh, hy) end
    G.setLineWidth(math.max(1, u * 0.5))
    local box = math.min(hw * (L.tall and 0.55 or 0.96), hh * 0.96)
    local bx, by = L.tall and hx + 2 * u or hx + (hw - box) / 2, hy + (hh - box) / 2
    ink(T.white, 0.85)
    G.circle("fill", bx + box / 2, by + box / 2, box * 0.47)
    ink(T.ink, 0.15)
    G.ellipse("fill", bx + box / 2, by + box * 0.94, box * 0.30, box * 0.04)
    picture(G, c, o, bx, by, box, math.sin((now() - (c.t0 or 0)) * 3) * u)
    G.setScissor(px, py, pw, ph)
    ink(T.ink)
    G.rectangle("line", hx, hy, hw, hh)
    -- its name on a pink bar, a line about it, the stylist's words
    local label = upper(tostring(o.label or ""))
    local gridRows = L.rows
    local cwT = (L.gw - (L.cols - 1) * 2 * u) / L.cols
    local gridH = mid:getHeight() + 3 * u + gridRows * math.min(cwT * 1.45, (L.gh * (L.tall and 1 or 0.46)) / gridRows)
    local tx = L.tall and bx + box + 3 * u or L.gx
    local tw = (L.tall and hx + hw - 4 * u or L.gx + L.gw) - tx
    local nameF = fit(label, tw - 4 * u, 12 * u, 9)
    local ny = L.tall and hy + 5 * u or L.gy + gridH + 5 * u
    local quoteF = L.tall and small or mid
    if not L.tall then
      ink(T.gold)
      G.rectangle("fill", tx, ny - 3 * u, tw, math.max(1, 0.6 * u))
    end
    ink(T.pink)
    G.rectangle("fill", tx, ny, math.min(tw, nameF:getWidth(label) + 4 * u), nameF:getHeight() + u)
    ink(T.white)
    bold(G, nameF, label, tx + 2 * u, ny + 0.5 * u, u)
    ny = ny + nameF:getHeight() + 2.5 * u
    if o.note then
      ink(T.ink)
      local said = quoted(tostring(o.note))
      slant(G, quoteF, said, tx + 2 * u, ny, tw - 3 * u)
      ny = ny + wrapCount(quoteF, said, tw - 3 * u) * quoteF:getHeight() + u
    end
    if pg.copy then
      G.setFont(small)
      ink(T.ink, 0.85)
      G.printf(tostring(pg.copy), tx + 2 * u, ny, tw - 4 * u, "left")
      ny = ny + wrapCount(small, tostring(pg.copy), tw - 4 * u) * small:getHeight() + 2 * u
    end
    local fineLines = wrapCount(tiny, "Fur grows back in five days, or in the PC. Ask your stylist.", tw - 4 * u)
    if ny + fineLines * tiny:getHeight() <= (L.tall and hy + hh - u or L.gy + L.gh) then
      G.setFont(tiny)
      ink(T.soft)
      G.printf("Fur grows back in five days, or in the PC. Ask your stylist.", tx + 2 * u, ny, tw - 4 * u, "left")
    end
    -- a round sticker on the picture's corner
    local sx, sy = L.tall and bx + 9 * u or hx + hw - 13 * u, L.tall and hy + hh - 11 * u or hy + 13 * u
    if o.current then
      burst(G, sx, sy, (L.tall and 9 or 11) * u, 16, -0.25, T.ink, nil, "NOW\nWEARING", T.white, 5 * u)
    else
      burst(G, sx, sy, (L.tall and 9 or 11) * u, 16, -0.25 + math.sin(now() * 2) * 0.03, T.pink, nil,
        "THIS\nSEASON", T.white, 5 * u)
    end
    -- the looks, as a contact sheet
    local gx, gy, gw, gh = L.gx, L.gy, L.gw, L.gh
    ink(T.ink)
    bold(G, mid, "THE LOOKS", gx, gy, u)
    G.setFont(tiny)
    ink(T.soft)
    G.printf(tostring(c.title or ""), gx, gy + (mid:getHeight() - tiny:getHeight()) / 2 + u, gw, "right")
    ink(T.gold)
    G.rectangle("fill", gx, gy + mid:getHeight() + 0.5 * u, gw, math.max(1, 0.6 * u))
    local top = gy + mid:getHeight() + 3 * u
    local gap = 2 * u
    local cw = (gw - (L.cols - 1) * gap) / L.cols
    local ch = (gridH - mid:getHeight() - 3 * u - (L.rows - 1) * gap) / L.rows
    for i, it in ipairs(c.options) do
      local x = gx + ((i - 1) % L.cols) * (cw + gap)
      local y = top + math.floor((i - 1) / L.cols) * (ch + gap)
      local on = i == c.index
      local itint = type(it.page) == "table" and it.page.tint or tint
      ink(T.card)
      G.rectangle("fill", x, y, cw, ch)
      local b = math.max(8, math.min(cw - 2 * u, ch - tiny:getHeight() - 3 * u))
      ink(itint, 0.6)
      G.rectangle("fill", x + u, y + u, cw - 2 * u, b)
      picture(G, c, it, x + (cw - b) / 2, y + u, b)
      local short = shortLabel(tostring(it.label or ""))
      local nf = fit(short, cw - 2 * u, 4.6 * u, 8)
      ink(on and T.pink or T.ink)
      G.setFont(nf)
      G.printf(short, x, y + ch - nf:getHeight() - u, cw, "center")
      if it.current then
        ink(T.ink)
        G.circle("fill", x + cw - 2.6 * u, y + 2.6 * u, 1.8 * u)
        ink(T.white)
        G.circle("fill", x + cw - 2.6 * u, y + 2.6 * u, 0.8 * u)
      end
      if on then
        G.setLineWidth(math.max(2, 1.4 * u))
        ink(T.pink)
        G.rectangle("line", x, y, cw, ch)
        G.setLineWidth(math.max(1, u * 0.5))
        G.polygon("fill", x + cw / 2 - 2 * u, y - 0.4 * u, x + cw / 2 + 2 * u, y - 0.4 * u, x + cw / 2, y + 2.2 * u)
      else
        ink(T.ink, 0.35)
        G.rectangle("line", x, y, cw, ch)
      end
    end
    -- the foot: a barcode, and how to book
    local fy = py + ph - 10 * u
    ink(T.ink)
    local bxs = px + 6 * u
    for i = 0, 21 do
      local bw = ((i * 7) % 3 + 1) * 0.35 * u
      G.rectangle("fill", bxs, fy, bw, 6.5 * u)
      bxs = bxs + bw + ((i * 5) % 2 + 1) * 0.4 * u
    end
    local keys = "A: BOOK THIS LOOK      B: CLOSE"
    local kf = fit(keys, px + pw - 6 * u - (bxs + 5 * u), 5.8 * u, 8) or small
    bold(G, kf, keys, bxs + 5 * u, fy + (6.5 * u - kf:getHeight()) / 2, u)
    if bxs + 5 * u + kf:getWidth(keys) + tiny:getWidth("LaFurfrou Magazine") + 12 * u <= px + pw then
      G.setFont(tiny)
      ink(T.soft)
      G.printf("LaFurfrou Magazine", px, fy + (6.5 * u - tiny:getHeight()) / 2, pw - 6 * u, "right")
    end
    G.pop()
    return true
  end
  local function drawPage(c, T)
    if c.style == "magazine" then return drawMagazine(c, T) end
    return drawCatalog(c, T)
  end

  drawList = function()
    local c = S.list
    local G = love.graphics
    if c.style and THEMES[c.style] then return drawPage(c, THEMES[c.style]) end
    local w, h = G.getDimensions()
    -- Sized to the window: the game's pixel as the unit, then shrunk until the whole list (a
    -- note line only when some choice has one) fits its height.
    local unit = math.max(1, math.floor(h / (host.unit or 160)))
    local noted = false
    for _, o in ipairs(c.options) do if o.note then noted = true end end
    local font, small, rowH, ph
    for _ = 1, 4 do
      font, small = fontOf(9 * unit), fontOf(7 * unit)
      if not font then return true end
      rowH = font:getHeight() + (noted and small and small:getHeight() or 0) + 5 * unit
      ph = (font:getHeight() + 8 * unit) + #c.options * rowH + (small and small:getHeight() or 0) + 8 * unit
      if ph <= h * 0.94 then break end
      unit = unit * (h * 0.94) / ph
    end
    G.push("all")
    G.origin()
    G.setScissor()
    G.setShader()
    G.setBlendMode("alpha")
    G.setColor(0, 0, 0, 0.72)
    G.rectangle("fill", 0, 0, w, h)
    local pw = math.min(w - 16 * unit, 150 * unit)
    local px, py = math.floor((w - pw) / 2), math.floor((h - ph) / 2)
    G.setColor(0.07, 0.08, 0.12, 0.96)
    G.rectangle("fill", px, py, pw, ph, 4 * unit, 4 * unit)
    G.setColor(1, 1, 1, 0.14)
    G.rectangle("line", px, py, pw, ph, 4 * unit, 4 * unit)
    G.setFont(font)
    G.setColor(1, 0.88, 0.45, 1)
    G.printf(c.title or "", px + 6 * unit, py + 4 * unit, pw - 12 * unit, "center")
    local y = py + font:getHeight() + 8 * unit
    for i, o in ipairs(c.options) do
      local on = i == c.index
      if on then
        G.setColor(1, 1, 1, 0.12)
        G.rectangle("fill", px + 3 * unit, y - unit, pw - 6 * unit, rowH - unit, 2 * unit, 2 * unit)
      end
      G.setFont(font)
      G.setColor(1, 1, 1, on and 1 or 0.72)
      G.print(listLine(tostring(o.label or ""), on), px + 6 * unit, y)
      if o.current then
        G.setColor(0.55, 0.9, 0.6, 1)
        G.printf("now", px + 6 * unit, y, pw - 12 * unit, "right")
      end
      if small and o.note then
        G.setFont(small)
        G.setColor(0.78, 0.82, 0.9, on and 0.95 or 0.6)
        G.print(tostring(o.note), px + 14 * unit, y + font:getHeight())
      end
      y = y + rowH
    end
    if small then
      G.setFont(small)
      G.setColor(1, 1, 1, 0.6)
      G.printf("A: choose     B: cancel", px, py + ph - small:getHeight() - 3 * unit, pw, "center")
    end
    G.pop()
    return true
  end

  function S.choose(opts)
    if not (S.slot and type(love) == "table" and love.graphics and type(opts) == "table"
        and type(opts.options) == "table" and #opts.options > 0) then return false end
    local index = 1
    for i, o in ipairs(opts.options) do if o.current then index = i end end
    -- (the press that opened it must be let go first)
    hold()
    S.list = { title = opts.title, options = opts.options, onPick = opts.onPick, index = index, waitRelease = true,
      t0 = love.timer.getTime(), style = opts.style, heading = opts.heading, kicker = opts.kicker, folio = opts.folio,
      shiny = opts.shiny, mon = opts.mon }
    -- (a page is a grid: its columns are known before the first draw, for the first press)
    if S.list.style and THEMES[S.list.style] then
      local w, h = love.graphics.getDimensions()
      S.list.cols = gridCols(S.list.style, w, h)
    end
    S.slot:on()
    return true
  end
  function S.choosing() return S.list ~= nil end

  local function closeList(option)
    local c = S.list
    S.list = nil
    -- (still held while the pick is made: the scene it starts takes the same hold over)
    S.picking = true
    if c and c.onPick then pcall(c.onPick, option) end
    S.picking = nil
    -- (a pick usually starts the change's scene, which keeps the game held; else let it go)
    if not S.now and not S.list then release() end
  end

  -- (S.input runs every frame while a list is up: these are made once)
  local function aDown(input) return input.isDown and input:isDown("a") end
  local function pressedKey(input, k)
    local ok, v = pcall(input.wasPressed, input, k)
    return ok and v and true or false
  end
  function S.input(input)
    local c = S.list
    if not (c and type(input) == "table" and input.wasPressed) then return false end
    if c.waitRelease then
      local okD, down = pcall(aDown, input)
      if okD and down then return true end
      c.waitRelease = false
      return true
    end
    local n, cols = #c.options, c.cols
    if cols then
      -- a page: left / right along the tiles, up / down a row (staying on the page)
      if pressedKey(input, "left") then c.index = (c.index - 2) % n + 1
      elseif pressedKey(input, "right") then c.index = c.index % n + 1
      elseif pressedKey(input, "up") then if c.index - cols >= 1 then c.index = c.index - cols end
      elseif pressedKey(input, "down") then c.index = math.min(n, c.index + cols)
      elseif pressedKey(input, "a") then closeList(c.options[c.index])
      elseif pressedKey(input, "b") then closeList(nil) end
      return true
    end
    if pressedKey(input, "up") then c.index = (c.index - 2) % #c.options + 1
    elseif pressedKey(input, "down") then c.index = c.index % #c.options + 1
    elseif pressedKey(input, "a") then closeList(c.options[c.index])
    elseif pressedKey(input, "b") then closeList(nil) end
    return true
  end

  function S.play(from, to, rule, toForm, typeName, opts)
    if not (Fx and S.slot and type(love) == "table" and love.graphics and love.timer) then return false end
    opts = opts or {}
    -- (with neither picture the effect still plays, as light: see draw)
    local a, b = host.picture(from, opts.shiny, opts.mon), host.picture(to, opts.shiny, opts.mon)
    local spec = Fx.spec(rule, toForm, typeName)
    local restFrom, restTo = Fx.rest(spec)
    -- (a glow's new picture comes out at the size the old one swelled to)
    if spec.kind == "glow" and spec.grow ~= 0 then spec.newStart = (1 + 0.28 * spec.grow) * restFrom / restTo end
    local text = type(opts.text) == "string" and opts.text:gsub("%s+", " ") or nil
    local st = { from = a or b or nil, to = b or a or nil, spec = spec, restFrom = restFrom, restTo = restTo,
      cry = opts.cry, text = text, onDone = opts.onDone, t0 = love.timer.getTime() }
    if S.now then
      S.queue[#S.queue + 1] = st
      return true
    end
    hold()
    S.now = st
    S.slot:on()
    return true
  end

  function S.active() return S.now ~= nil end
  function S.holds() return host.holds ~= nil and host.holds() == true end

  function S.watchdog()
    if S.list then return end
    local st = S.now
    if not st or (love.timer.getTime() - st.t0) * 60 >= total(st) + 30 then
      S.queue = {}
      finish()
    end
  end

  function S.install(mod, Slot)
    if not (mod and Slot) then return false end
    S.log = mod.log
    S.slot = Slot.new(mod, "render.hud", function(nxt, ...)
      local a, b, c = nxt(...)
      -- (a drawing error must not leave the game held, nor our graphics state pushed: only what
      -- this draw pushed is popped, never another mod's)
      local G = love.graphics
      local depth = G.getStackDepth and G.getStackDepth() or nil
      local ok, live = pcall(draw)
      if not ok then
        if S.log and not S.warned then
          S.warned = true
          S.log:warn("form changes: the scene could not be drawn: %s", tostring(live))
        end
        S.list, S.queue = nil, {}
        finish()
        if depth then
          while G.getStackDepth() > depth do G.pop() end
        end
      end
      -- (let go once it is over, after next() has returned: src/hook_slot.lua)
      if not (ok and live) then S.slot:off() end
      return a, b, c
    end, PRIORITY)
    return true
  end

  return S
end

return Scene
