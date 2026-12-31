-- The cut-in scenes (src/gimmicks/scenes.lua: Lucidious89's Deluxe Battle Kit scenes on
-- src/gimmicks/timeline.lua) drawn over the whole window from render.hud, at its resolution.
-- Essentials' 512 x 384 screen is fitted into the window by its height (or width, whichever is
-- tighter) and centred; the backdrop and the fades cover the rest. The same on every game; the
-- game's side is a host:
--   fx                     data/gimmick_fx.lua (the atlas, the titles, the type colours, the sounds)
--   items                  { [item id] = icon cell } of assets/items/gimmicks.png (24 x 24, 16 a row)
--   image(file)            a LOVE image from the mod's files
--   backdrop()             draws the battle's ground in the game's 240 x 160, no platforms
--   base()                 { img, quad, w, h }: a platform (the foe's), or nil
--   trainer(spec)          { img, quad, w, h }: the trainer's picture (the player's own), or nil
--   picture(slot, mon)     a species' front picture (a LOVE image), or nil
--   sound(id)              play a scene sound (the id is the sounds table's: "Anim/Sword2@80")
--   cry(slot)              play a species' cry
--   keys                   src/gimmicks/keycaps.lua (optional): the SKIP button's key, as bound now
--   pattern                src/gimmicks/pattern.lua (optional): the Tera Type's pattern over the new look
--
--   local S = Scene.new(host, Scenes, Timeline)
--   S.install(mod, Slot)          (src/hook_slot.lua: render.hud held only while a scene plays)
--   S.play(spec) -> handle        spec: { kind = "mega"|"primal"|"ultra"|"zmove"|"tera", old, new, mon,
--                                 opposes, wild, item, ring, primal, type, zmove }; handle.done once over
--   S.skip()                      (the B button, A, a tap: on to its end)
--   S.active()
--
-- A scene runs on the clock (not on the game's frames): a game running fast shows it at its pace,
-- and the battle waits on handle.done (src/gimmicks/gen3.lua's visual task). Nothing is made per
-- frame: the timeline plays into each picture's own values, the shader's values go through two
-- tables kept for it.
local Scene = {}

local PRIORITY = 1000
local LIFT = 0.25           -- seconds of black lifting off the battle after a scene
local WATCHDOG = 2          -- seconds without a draw before a scene is given up (never left held)

local SHADER = [[
extern vec4 tone;
extern vec4 blend;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec4 p = Texel(tex, tc);
  vec3 c = p.rgb;
  float g = dot(c, vec3(0.299, 0.587, 0.114));
  c = mix(c, vec3(g), tone.w);
  c = clamp(c + tone.rgb, 0.0, 1.0);
  c = mix(c, blend.rgb, blend.a);
  return vec4(c, p.a) * color;
}
]]

function Scene.new(host, Scenes, Timeline)
  local S = { host = host }
  Scenes.use(Timeline)
  local cur = nil             -- the scene playing: { tl, t, handle, pics, fired, cue, ended, back }
  local res = { tried = false, pages = {}, quads = {} }
  local toneV, blendV = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
  local fx = host.fx or {}
  local cells = fx.cells or {}

  local function now() return love and love.timer and love.timer.getTime() or 0 end

  -- ------- the pictures, made once

  local function ready()
    if res.tried then return res end
    res.tried = true
    local G = love.graphics
    local ok, sh = pcall(G.newShader, SHADER)
    res.shader = ok and sh or nil
    for i, p in ipairs(fx.pages or {}) do
      local img = host.image(p.file)
      if img then img:setFilter("linear", "linear") end
      res.pages[i] = img or false
    end
    res.items = host.image("assets/items/gimmicks.png")
    if res.items then res.items:setFilter("nearest", "nearest") end
    res.itemQuad = G.newQuad(0, 0, 24, 24, 24, 24)
    return res
  end

  local function cellQuad(name)
    local q = res.quads[name]
    if q ~= nil then return q or nil end
    local c = cells[name]
    local page = c and res.pages[c.page]
    if not (c and page) then res.quads[name] = false return nil end
    q = love.graphics.newQuad(c.x, c.y, c.w, c.h, page:getDimensions())
    res.quads[name] = q
    return q
  end

  -- the first opaque row of a picture (Essentials' findTop), on its own canvas: once a scene
  local function topOf(img)
    if not img then return nil end
    local ok, top = pcall(function()
      local G = love.graphics
      local w, h = img:getDimensions()
      local cv = G.newCanvas(w, h, { dpiscale = 1 })
      G.push("all")
      G.setCanvas(cv)
      G.clear(0, 0, 0, 0)
      G.origin()
      G.setColor(1, 1, 1, 1)
      G.draw(img, 0, 0)
      G.pop()
      local d = cv:newImageData()
      local found = nil
      for y = 0, h - 1 do
        for x = 0, w - 1 do
          local _, _, _, a = d:getPixel(x, y)
          if a > 0.05 then found = y break end
        end
        if found then break end
      end
      d:release()
      cv:release()
      return found and (found / h) or nil
    end)
    return ok and top or nil
  end

  -- ------- what each kind of picture draws

  local P = {}            -- (the draw's helpers: one upvalue)
  P.S, P.X0, P.Y0, P.vw, P.vh = 1, 0, 0, 0, 0

  -- tone and colour through the shader, only when either is set
  function P.shade(v)
    local sh = res.shader
    if not sh then return false end
    if v.ca <= 0 and v.tr == 0 and v.tg == 0 and v.tb == 0 and v.tgray <= 0 then return false end
    toneV[1], toneV[2], toneV[3], toneV[4] = v.tr / 255, v.tg / 255, v.tb / 255, v.tgray / 255
    blendV[1], blendV[2], blendV[3], blendV[4] = v.cr / 255, v.cg / 255, v.cb / 255, v.ca / 255
    sh:send("tone", toneV)
    sh:send("blend", blendV)
    love.graphics.setShader(sh)
    return true
  end

  -- a picture `img` (quad q, its cut w x h image pixels) standing for `ew` Essentials pixels a
  -- pixel... drawn at the pic's place: k = Essentials pixels per image pixel; ox, oy = its origin
  -- in image pixels
  function P.put(img, q, k, ox, oy, v, mirror)
    local G = love.graphics
    local s = P.S * k
    local sx, sy = s * v.zx / 100, s * v.zy / 100
    if mirror then sx = -sx end
    local x, y = P.X0 + v.x * P.S, P.Y0 + v.y * P.S
    local shaded = P.shade(v)
    G.setColor(1, 1, 1, v.op / 255)
    if q then G.draw(img, q, x, y, math.rad(v.angle), sx, sy, ox, oy)
    else G.draw(img, x, y, math.rad(v.angle), sx, sy, ox, oy) end
    if shaded then G.setShader() end
  end

  local function originOf(origin, w, h)
    if origin == "center" then return w / 2, h / 2 end
    if origin == "bottom" then return w / 2, h end
    if origin == "top" then return w / 2, 0 end
    return 0, 0
  end

  -- one of the atlas' pictures; a source rect (setSrc / setSrcSize) cuts it, in its own pixels
  function P.cell(p, v)
    local c = cells[p.spec.cell]
    local q = c and cellQuad(p.spec.cell)
    if not q then return end
    local img = res.pages[c.page]
    local sc = c.scale
    if p.spec.fill then
      -- (the burst: over the whole window, whatever its shape, its middle on the stage's)
      local s0, x0, y0 = P.S, P.X0, P.Y0
      local s = math.max(P.vw / 512, P.vh / 384)
      P.S, P.X0, P.Y0 = s, (P.vw - 512 * s) / 2, (P.vh - 384 * s) / 2
      P.put(img, q, (512 / c.fw) / sc, 0, 0, v, false)
      P.S, P.X0, P.Y0 = s0, x0, y0
      return
    end
    local fw, fh = c.fw, c.fh
    local srcX, srcY, srcW, srcH = 0, 0, fw, fh
    if v.sw >= 0 then srcX, srcY, srcW, srcH = v.sx, v.sy, v.sw, v.sh end
    -- (what of the source rect the atlas holds)
    local x0, y0 = math.max(srcX, c.cx), math.max(srcY, c.cy)
    local x1, y1 = math.min(srcX + srcW, c.cx + c.cw), math.min(srcY + srcH, c.cy + c.ch)
    if x1 <= x0 or y1 <= y0 then return end
    local ox, oy = originOf(p.spec.origin, srcW, srcH)
    local pq = p.quad
    if not pq then
      pq = love.graphics.newQuad(0, 0, 1, 1, img:getDimensions())
      p.quad = pq
    end
    pq:setViewport(c.x + (x0 - c.cx) * sc, c.y + (y0 - c.cy) * sc, (x1 - x0) * sc, (y1 - y0) * sc)
    P.put(img, pq, 1 / sc, (ox - (x0 - srcX)) * sc, (oy - (y0 - srcY)) * sc, v, false)
  end

  -- the SKIP button's key (the plugin's art says ACTION there): painted over with the button's own
  -- face (its plain column SKIP_KEY.col stretched over the key's place) and the cap of what skips it
  -- drawn there instead (A, as bound now, on the device last used: host.keys,
  -- src/gimmicks/keycaps.lua), in the art's pixels
  P.SKIP_KEY = { x0 = 76, x1 = 136, y0 = 11, y1 = 37, col = 72, h = 17, mid = 22.5 }
  function P.skipKey(p, v)
    local K = host.keys
    local c = cells.skip_button
    local img = c and res.pages[c.page]
    if not (K and img) then return end
    local G = love.graphics
    local A = P.SKIP_KEY
    local sc = c.scale
    local kx, ky = P.S * v.zx / 100, P.S * v.zy / 100
    local x, y = P.X0 + v.x * P.S, P.Y0 + v.y * P.S
    local q = p.keyQuad
    if not q then
      q = G.newQuad(0, 0, 1, 1, img:getDimensions())
      p.keyQuad = q
    end
    local pw, ph = img:getDimensions()
    q:setViewport(c.x + (A.col - c.cx) * sc, c.y + (A.y0 - c.cy) * sc, sc, (A.y1 - A.y0) * sc, pw, ph)
    G.setColor(1, 1, 1, v.op / 255)
    G.draw(img, q, x + A.x0 * kx, y + A.y0 * ky, 0, (A.x1 - A.x0) * kx / sc, ky / sc)
    local h = A.h * ky
    local w = K.width(G, "a", h)
    K.draw(G, "a", x + (A.x0 + A.x1) / 2 * kx - w / 2, y + A.mid * ky - h / 2, h, false)
    G.setColor(1, 1, 1, 1)
  end

  function P.poke(p, v, sc)
    local img = p.spec.which == "new" and sc.newPic or sc.oldPic
    if not img then return end
    local w, h = img:getDimensions()
    local k = 192 / math.max(w, h)
    local ox, oy = originOf(p.spec.origin, w, h)
    P.put(img, nil, k, ox, oy, v, p.spec.mirror)
    -- a Terastallized one wears its type's pattern, as on the field (192 of the stage's pixels are
    -- the 64 of a picture there)
    local pat = p.spec.pattern and P.pat
    local c = pat and pat:cellOf(cells, p.spec.pattern)
    local page = c and res.pages[c.page]
    if not page then return end
    local s = P.S * k
    local sx = s * v.zx / 100
    if p.spec.mirror then sx = -sx end
    pat:tick(now())
    love.graphics.setColor(1, 1, 1, v.op / 255)
    pat:over(love.graphics.draw, img, P.X0 + v.x * P.S, P.Y0 + v.y * P.S, sx, s * v.zy / 100, ox, oy, c, page, 3 * P.S)
  end
  P.pat = host.pattern and host.pattern.new(host.log) or nil

  function P.item(p, v)
    local id = p.spec.item
    local icon = id and host.items and host.items[id]
    if not (icon and res.items) then return end
    local q = p.quad
    if not q then
      q = love.graphics.newQuad((icon % 16) * 24, math.floor(icon / 16) * 24, 24, 24, res.items:getDimensions())
      p.quad = q
    end
    local ox, oy = originOf(p.spec.origin, 24, 24)
    P.put(res.items, q, 2, ox, oy, v, false)
  end

  function P.trainer(p, v, sc)
    local tr = sc.trainer
    if not tr then return end
    local ox, oy = originOf(p.spec.origin, tr.w, tr.h)
    P.put(tr.img, tr.quad, 2.5, ox, oy, v, p.spec.mirror and not tr.facing)
  end

  -- a platform (Essentials' battle base, 256 x 64, its top at y): an ellipse in the colours of the
  -- game's own (its rim, then its face), else a soft shadow; toned as the field is
  function P.base(_, v, sc)
    local G = love.graphics
    local b = sc.base
    local cx, cy = P.X0 + v.x * P.S, P.Y0 + (v.y + 32) * P.S
    local rx, ry = 128 * P.S * v.zx / 100, 30 * P.S * v.zy / 100
    local a = v.op / 255
    if not b then
      G.setColor(0, 0, 0, 0.35 * a)
      G.ellipse("fill", cx, cy, rx, ry)
      return
    end
    local k = 1 + math.min(0, (v.tr + v.tg + v.tb) / 765)
    local m = v.ca / 255
    P.baseColour(G, b.rim, k, m, v, a)
    G.ellipse("fill", cx, cy, rx, ry)
    P.baseColour(G, b.centre, k, m, v, a)
    G.ellipse("fill", cx, cy - ry * 0.08, rx * 0.9, ry * 0.78)
  end
  -- (a platform colour darkened by the tone, k, and blended to the pic's colour, m)
  function P.baseColour(G, c, k, m, v, a)
    local r = (c[1] * k) * (1 - m) + (v.cr / 255) * m
    local g = (c[2] * k) * (1 - m) + (v.cg / 255) * m
    local bb = (c[3] * k) * (1 - m) + (v.cb / 255) * m
    G.setColor(r, g, bb, a)
  end

  -- the battle's ground over the whole window, toned and coloured as the backdrop picture is: its
  -- rows down to the text box's line (P.GROUND), whatever the window's shape - the cart's rows under
  -- it are the text box's (black), and a picture fitted whole showed them as a band
  function P.bg(_, v)
    local G = love.graphics
    local rows = P.GROUND
    local k = math.max(P.vw / 240, P.vh / rows)
    G.push()
    G.translate((P.vw - 240 * k) / 2, (P.vh - rows * k) / 2)
    G.scale(k)
    local shaded = P.shade(v)
    G.setColor(1, 1, 1, v.op / 255)
    local ok = pcall(host.backdrop)
    if shaded then G.setShader() end
    G.pop()
    if not ok then
      G.setColor(0.1, 0.1, 0.12, v.op / 255)
      G.rectangle("fill", 0, 0, P.vw, P.vh)
    end
  end

  function P.rect(p, v)
    local c = p.spec.color
    local a = v.ca / 255
    local r = (c[1] / 255) * (1 - a) + (v.cr / 255) * a
    local g = (c[2] / 255) * (1 - a) + (v.cg / 255) * a
    local b = (c[3] / 255) * (1 - a) + (v.cb / 255) * a
    love.graphics.setColor(r, g, b, v.op / 255)
    love.graphics.rectangle("fill", 0, 0, P.vw, P.vh)
  end

  P.GROUND = 112
  P.kinds = { cell = P.cell, poke = P.poke, item = P.item, trainer = P.trainer, base = P.base, bg = P.bg, rect = P.rect }

  -- ------- playing

  local function idOf(name, pitch)
    pitch = tonumber(pitch) or 100
    if pitch ~= 100 then return name .. "@" .. pitch end
    return name
  end

  local function finish(sc)
    if sc.ended then return end
    sc.ended, sc.back = true, 0
    sc.handle.done = true
  end

  -- the scene's moment t (seconds): its sounds and cues up to it
  local function advance(sc, t)
    sc.t = t
    local f = t * 20
    local tl = sc.tl
    while sc.fired < #tl.sounds and tl.sounds[sc.fired + 1].t <= f do
      sc.fired = sc.fired + 1
      local s = tl.sounds[sc.fired]
      if not sc.skipped then pcall(host.sound, idOf(s.name, s.pitch)) end
    end
    while sc.cue < #tl.cues and tl.cues[sc.cue + 1].t <= f do
      sc.cue = sc.cue + 1
      local c = tl.cues[sc.cue]
      if c.name == "cry" and not sc.skipped then pcall(host.cry, sc.spec.new)
      elseif c.name == "done" then finish(sc) end
    end
  end

  local function draw()
    local sc = cur
    if not sc then return false end
    local G = love.graphics
    local w, h = G.getDimensions()
    local t = now()
    local dt = math.min(0.1, math.max(0, t - (sc.drawnAt or t)))
    sc.drawnAt = t
    if sc.ended then
      sc.back = sc.back + dt
      local u = sc.back / LIFT
      if u >= 1 then cur = nil return false end
      G.setColor(0, 0, 0, 1 - u)
      G.rectangle("fill", 0, 0, w, h)
      G.setColor(1, 1, 1, 1)
      return true
    end
    advance(sc, sc.t + dt)
    if sc.ended then
      G.setColor(0, 0, 0, 1)
      G.rectangle("fill", 0, 0, w, h)
      G.setColor(1, 1, 1, 1)
      return true
    end
    local S = math.min(w / 512, h / 384)
    P.S, P.X0, P.Y0, P.vw, P.vh = S, (w - 512 * S) / 2, (h - 384 * S) / 2, w, h
    sc.tl:at(sc.t * 20)
    G.push("all")
    G.setBlendMode("alpha")
    local order = sc.tl.order
    for i = 1, #order do
      local p = order[i]
      local v = p.v
      if v.vis and v.op > 0 then
        local fn = P.kinds[p.spec.kind]
        if p.spec.cell == "skip_button" then
          -- (on the window's bottom left corner, not the stage's: its way out is off the window)
          local x0, y0 = P.X0, P.Y0
          P.X0, P.Y0 = 0, h - 384 * S
          fn(p, v, sc)
          P.skipKey(p, v)
          P.X0, P.Y0 = x0, y0
        elseif fn then fn(p, v, sc) end
      end
    end
    G.pop()
    G.setColor(1, 1, 1, 1)
    return true
  end

  -- the scene's words for the battler's change -> ctx for src/gimmicks/scenes.lua
  local function ctxOf(spec, sc)
    local ctx = { opposes = spec.opposes, wild = spec.wild, ring = spec.ring, item = spec.item,
      primal = spec.primal, topOld = 40, topNew = 40 }
    local top = topOf(sc.oldPic)
    if top then ctx.topOld = top * 192 end
    top = topOf(sc.newPic)
    if top then ctx.topNew = top * 192 end
    local colors = fx.typeColors and fx.typeColors[spec.type or "NORMAL"]
    if colors then ctx.outline, ctx.bg = colors.outline or colors[1], colors.bg or colors[2] end
    ctx.outline = ctx.outline or { 255, 255, 255 }
    ctx.bg = ctx.bg or { 0, 0, 0 }
    ctx.tera = spec.type
    if spec.zmove then
      local title = fx.titles and fx.titles[spec.zmove]
      local c = title and cells[title]
      if c then
        ctx.title, ctx.titleW, ctx.titleH = title, c.fw, c.fh
        ctx.upper = fx.upperTitles and fx.upperTitles[spec.zmove] or false
      end
    end
    return ctx
  end

  local BUILD = { mega = "mega", primal = "primal", ultra = "ultra", zmove = "zmove", tera = "tera" }

  function S.play(spec)
    if not (love and love.graphics) or not S.slot then return nil end
    local build = Scenes[BUILD[spec.kind] or ""]
    if not build then return nil end
    ready()
    local sc = { spec = spec, t = 0, fired = 0, cue = 0, handle = { done = false } }
    sc.oldPic = host.picture(spec.old, spec.mon)
    sc.newPic = host.picture(spec.new, spec.mon)
    sc.trainer = (spec.opposes and not spec.wild) and host.trainer(spec) or nil
    sc.base = host.base()
    sc.tl = build(ctxOf(spec, sc))
    sc.drawnAt = now()
    if cur and not cur.ended then finish(cur) end
    cur = sc
    S.slot:on()
    return sc.handle
  end

  function S.skip()
    local sc = cur
    if not sc or sc.ended or sc.skipped then return false end
    sc.skipped = true
    -- (on to the black at its end)
    local done = sc.tl.total
    for _, c in ipairs(sc.tl.cues) do if c.name == "done" then done = c.t end end
    advance(sc, math.max(sc.t, (done - 8) / 20))
    return true
  end

  function S.active() return cur ~= nil and not cur.ended end
  -- (the battle's task asks each step: a scene whose drawing stopped is over)
  function S.watchdog()
    local sc = cur
    if sc and not sc.ended and now() - (sc.drawnAt or 0) > WATCHDOG then finish(sc) end
  end

  function S.install(mod, Slot)
    if not (mod and Slot) then return false end
    S.log = mod.log
    S.slot = Slot.new(mod, "render.hud", function(nxt, game, ...)
      local a, b, c = nxt(game, ...)
      -- (a skip: A or B, read here, where the battle's input is not)
      local input = type(game) == "table" and game.input or nil
      if cur and not cur.ended and input and input.wasPressed then
        local okA, pa = pcall(input.wasPressed, input, "a")
        local okB, pb = pcall(input.wasPressed, input, "b")
        local pressed = (okA and pa) or (okB and pb)
        -- (the press that chose the move can still be there as the scene starts: that one isn't a skip)
        if not pressed then cur.listens = true elseif cur.listens then S.skip() end
      end
      local G = love.graphics
      local depth = G.getStackDepth and G.getStackDepth() or nil
      local ok, live = pcall(draw)
      if not ok then
        if S.log and not S.warned then
          S.warned = true
          S.log:warn("battle gimmicks: the scene could not be drawn: %s", tostring(live))
        end
        if cur then finish(cur) end
        cur = nil
        if depth then
          while G.getStackDepth() > depth do G.pop() end
        end
        G.setShader()
      end
      if not (ok and live) then S.slot:off() end
      return a, b, c
    end, PRIORITY)
    return true
  end

  S._P = P
  return S
end

return Scene
