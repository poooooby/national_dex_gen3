-- What the player presses for one of the game's buttons ("r", "l"), drawn as a key cap at the
-- window's resolution: the key, pad button or touch pad button bound to it NOW, on the device last
-- pressed with (Galar Rising's DYNAMAX button does the same for R; this is our own). The bindings
-- are read from the engine's Input tables every draw (a rebind shows at once, whether its table is
-- replaced or changed in place); a binding's name is made into a label once and kept.
--
--   K.label(button) -> text, style ("key" | "pad" | "touch")
--   K.draw(G, button, x, y, h, lit) -> width     (x, y: top left; h: the cap's height)
--   K.width(G, button, h) -> width
--   K.noteTouch(ev)                              (an input.pointer event: a touch was the last)
--   K.setInput(input), K.lIsA()                  (the game's Input; whether its L is A just now)
local K = {}

-- the engine's default keys for a button (a player's own binding of it comes first) and the pad's
K.DEFAULT_KEYS = { r = { "e", "rctrl" }, l = { "q", "lctrl" }, a = { "z", "return", "space" } }
K.DEFAULT_PADS = { r = { "rightshoulder" }, l = { "leftshoulder" } }
K.KEY_SHORT = { escape = "ESC", backspace = "BKSP", ["return"] = "ENTER", kpenter = "ENTER",
  space = "SPACE", rctrl = "RCTRL", lctrl = "LCTRL", rshift = "RSHFT", lshift = "LSHFT",
  ralt = "RALT", lalt = "LALT", tab = "TAB", up = "UP", down = "DOWN", left = "LEFT", right = "RIGHT" }
K.PAD_SHORT = { rightshoulder = "R", leftshoulder = "L", triggerleft = "L2", triggerright = "R2",
  lefttrigger = "L2", righttrigger = "R2", leftstick = "LS", rightstick = "RS", back = "BACK",
  start = "START", guide = "GUIDE", a = "A", b = "B", x = "X", y = "Y",
  dpup = "UP", dpdown = "DOWN", dpleft = "LEFT", dpright = "RIGHT" }
-- the engine's touch pad pictures: the shoulders across the middle of a square (that band), A round
-- in all of it (drawn as wide as tall)
K.TOUCH = { r = "assets/touch/r.png", l = "assets/touch/l.png", a = "assets/touch/a.png" }
K.TOUCH_SRC = { r = { 0, 0.30, 1, 0.40 }, l = { 0, 0.30, 1, 0.40 }, a = { 0.04, 0.04, 0.92, 0.92 } }
K.ROUND = { a = true }

-- (the mod's require, handed over by K.setRequire)
local req = nil
function K.setRequire(r) req = r end

local Input = nil
local function input()
  if Input == nil then
    if not req then return nil end
    local ok, I = pcall(req, "src.core.Input")
    Input = ok and type(I) == "table" and I or false
  end
  return Input or nil
end

-- the device last pressed with: the engine's Input calls wrapped once a run (hub on the module)
local hub
local function watch()
  if hub then return hub end
  local I = input()
  hub = I and rawget(I, "__ndxKeyDev") or nil
  if hub then return hub end
  hub = { dev = nil }
  if I then
    rawset(I, "__ndxKeyDev", hub)
    local function wrap(name, dev)
      local f = I[name]
      if type(f) ~= "function" then return end
      I[name] = function(...)
        hub.dev = dev
        return f(...)
      end
    end
    wrap("keypressed", "key")
    wrap("gamepadpressed", "pad")
    wrap("joystickpressed", "pad")
    wrap("overlayPressed", "touch")
  end
  return hub
end
-- (drivers) the device as if last pressed with: "key" | "pad" | "touch" | nil (none yet)
function K.setDevice(dev) watch().dev = dev end
function K.noteTouch(ev)
  if type(ev) == "table" and ev.source == "touch" then watch().dev = "touch" end
end
local function device()
  local h = watch()
  if h.dev then return h.dev end
  if love.system and love.system.getOS then
    local ok, os = pcall(love.system.getOS)
    if ok and (os == "Android" or os == "iOS") then return "touch" end
  end
  if love.joystick and love.joystick.getJoystickCount and love.joystick.getJoystickCount() > 0 then return "pad" end
  return "key"
end

-- a binding's label, made once
local shorts = {}
local function short(name, map)
  local s = shorts[name]
  if not s then
    s = map[name] or tostring(name):upper()
    if #s > 5 then s = s:sub(1, 5) end
    shorts[name] = s
  end
  return s
end
local function isDefault(list, k)
  for i = 1, #list do if list[i] == k then return true end end
  return false
end
-- the key or pad button bound to `button`: a player's own first (not one of the defaults), then
-- the defaults in order, then any other (the alphabetically first, so it holds still)
local function bound(map, button, defaults)
  if type(map) ~= "table" then return nil end
  local best
  for k, v in pairs(map) do
    if v == button and not isDefault(defaults, k) and (best == nil or tostring(k) < tostring(best)) then best = k end
  end
  if best then return best end
  for i = 1, #defaults do
    if map[defaults[i]] == button then return defaults[i] end
  end
  return nil
end
local NONE = {}
-- the game's own Input (its bindings are on it: applyBindings writes self.keyBindings), else the module
local live = nil
function K.setInput(inp) if type(inp) == "table" then live = inp end end
-- whether the game's L presses A too (FireRed / LeafGreen's L=A button mode): L then is not ours
function K.lIsA()
  local al = live and live.aliases
  return type(al) == "table" and al.l == "a"
end
function K.label(button)
  local dev = device()
  local I = live or input()
  if dev == "key" then
    local k = I and bound(I.keyBindings, button, K.DEFAULT_KEYS[button] or NONE)
    if k then return short(k, K.KEY_SHORT), "key" end
  elseif dev == "pad" then
    local p = I and bound(I.padBindings, button, K.DEFAULT_PADS[button] or NONE)
    if p then return short(p, K.PAD_SHORT), "pad" end
  else
    return short(button, K.PAD_SHORT), "touch"
  end
  return short(button, K.PAD_SHORT), dev == "key" and "key" or "pad"
end

-- fonts by pixel size, made once
local fonts = {}
local function fontOf(px)
  local f = fonts[px]
  if not f then
    f = love.graphics.newFont(px)
    fonts[px] = f
  end
  return f
end
K.fontOf = fontOf

-- the touch pad's picture of a button and its band, loaded once (false: none)
local touch, quads = {}, {}
local function touchArt(button)
  local img = touch[button]
  if img == nil then
    img = false
    local file = K.TOUCH[button]
    if file and love.graphics and love.graphics.newImage then
      local ok, im = pcall(love.graphics.newImage, file)
      if ok and im then
        im:setFilter("linear", "linear")
        local w, h = im:getDimensions()
        local S = K.TOUCH_SRC[button]
        quads[button] = love.graphics.newQuad(S[1] * w, S[2] * h, S[3] * w, S[4] * h, w, h)
        img = im
      end
    end
    touch[button] = img
  end
  return img or nil, quads[button]
end

local function textPx(h) return math.max(6, math.floor(h * 0.62 + 0.5)) end

function K.width(G, button, h)
  local text, style = K.label(button)
  if style == "touch" and K.ROUND[button] then return h end
  local f = fontOf(textPx(h))
  local w = f:getWidth(text) + (style == "key" and 0.6 or 0.8) * h
  return math.max(h * (style == "key" and 1.15 or 1.5), w)
end

-- the corner radius of the cap as drawn now (a pill or a round button: half its height), so a frame
-- round it can follow its corners
function K.radius(button, h)
  local _, style = K.label(button)
  if style == "key" then return math.max(1, h * 0.18) end
  if style == "touch" and not K.ROUND[button] and touchArt(button) then return h * 0.34 end
  return h * 0.5
end

-- the cap at (x, y), h tall: a keyboard's key (dark sides, a lighter face), a controller's button
-- as a pill, the touch pad's own button picture; lit brighter while what it does is on
function K.draw(G, button, x, y, h, lit)
  local text, style = K.label(button)
  local w = K.width(G, button, h)
  local r = math.max(1, h * 0.18)
  if style == "key" then
    G.setColor(0, 0, 0, 0.55)
    G.rectangle("fill", x + 1, y + 1.5, w, h, r, r)
    G.setColor(0.16, 0.16, 0.19, 1)
    G.rectangle("fill", x, y, w, h, r, r)
    local v = lit and 0.42 or 0.33
    local inset = math.max(1, h * 0.08)
    G.setColor(v, v, v + 0.04, 1)
    G.rectangle("fill", x + inset, y + inset * 0.6, w - 2 * inset, h - 2 * inset, r, r)
    G.setColor(1, 1, 1, lit and 0.9 or 0.6)
    G.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, r, r)
  else
    local img, q = nil, nil
    if style == "touch" then img, q = touchArt(button) end
    if img and q then
      local _, _, qw, qh = q:getViewport()
      local rr = K.ROUND[button] and h * 0.54 or h * 0.34
      G.setColor(1, 1, 1, lit and 0.45 or 0.3)
      G.rectangle("fill", x - h * 0.04, y - h * 0.04, w + h * 0.08, h * 1.08, rr, rr)
      G.setColor(1, 1, 1, 1)
      G.draw(img, q, x, y, 0, w / qw, h / qh)
    else
      G.setColor(1, 1, 1, lit and 0.45 or 0.3)
      G.rectangle("fill", x - h * 0.04, y - h * 0.04, w + h * 0.08, h * 1.08, h * 0.54, h * 0.54)
      G.setColor(0.2, 0.2, 0.23, 1)
      G.rectangle("fill", x + 1, y + 1, w - 2, h - 2, (h - 2) * 0.5, (h - 2) * 0.5)
    end
  end
  local f = fontOf(textPx(h))
  G.setFont(f)
  local tx = math.floor(x + (w - f:getWidth(text)) / 2 + 0.5)
  local ty = math.floor(y + (h - f:getHeight()) / 2 + 0.5)
  G.setColor(1, 1, 1, 1)
  G.print(text, tx, ty)
  return w
end

return K
