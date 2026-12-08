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

  -- ---- a list to choose from (the Rotom Catalog's appliances, the Trim Kit's trims), over the
  -- screen like the scene, the game held the same way.
  --   S.choose({ title, options = { { label, note, current = bool, value } }, onPick = fn })
  -- onPick(option) on A, onPick(nil) on B. S.input(input) each frame while it is up (the host
  -- hands the game's input: wasPressed("up" | "down" | "a" | "b")).
  drawList = function()
    local c = S.list
    local G = love.graphics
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
      G.print((on and "> " or "  ") .. tostring(o.label or ""), px + 6 * unit, y)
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
      t0 = love.timer.getTime() }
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

  function S.input(input)
    local c = S.list
    if not (c and type(input) == "table" and input.wasPressed) then return false end
    if c.waitRelease then
      local okD, down = pcall(function() return input.isDown and input:isDown("a") end)
      if okD and down then return true end
      c.waitRelease = false
      return true
    end
    local function pressed(k)
      local ok, v = pcall(input.wasPressed, input, k)
      return ok and v and true or false
    end
    if pressed("up") then c.index = (c.index - 2) % #c.options + 1
    elseif pressed("down") then c.index = c.index % #c.options + 1
    elseif pressed("a") then closeList(c.options[c.index])
    elseif pressed("b") then closeList(nil) end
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
