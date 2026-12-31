-- The cut-in scene's drawing (src/gimmicks/scene.lua) on a stand-in love.graphics: the burst over
-- the whole window, SKIP on the window's corner, and the Tera Type's pattern over the new look.
--   luajit mods/national_dex_gen3/tests/gimmicks_scene_test.lua   (from the engine's root)
package.path = "./?.lua;./mods/national_dex_gen3/tests/?.lua;" .. package.path
local T = require("tests.harness").suite("national_dex_gen3 gimmick scenes")
local function load(name) return assert(loadfile("mods/national_dex_gen3/" .. name))() end

local W, H, clock = 0, 0, 0
local draws, color, shader = {}, { 1, 1, 1, 1 }, nil
local function picture(w, h)
  return { getDimensions = function() return w, h end, setFilter = function() end }
end
local function quad() return { setViewport = function() end } end
local G = setmetatable({
  getDimensions = function() return W, H end,
  newQuad = quad,
  newShader = function() return { send = function() end } end,
  setShader = function(s) shader = s end,
  getShader = function() return shader end,
  setColor = function(r, g, b, a) color = { r, g, b, a } end,
  getColor = function() return color[1], color[2], color[3], color[4] end,
  draw = function(img, q, ...)
    local row = type(q) == "table" and { ... } or { q, ... }
    draws[#draws + 1] = { img = img, shader = shader, x = row[1], y = row[2], sx = row[4], sy = row[5] }
  end,
}, { __index = function() return function() end end })
love = { graphics = G, timer = { getTime = function() return clock end } }

local fx = load("data/gimmick_fx.lua")
local pages, mon = {}, picture(64, 64)
local Pattern = load("src/gimmicks/pattern.lua")
local scene = load("src/gimmicks/scene.lua").new({
  fx = fx, items = {}, pattern = Pattern,
  image = function(file) pages[file] = pages[file] or picture(1024, 1024) return pages[file] end,
  backdrop = function() end, base = function() end, trainer = function() end,
  picture = function() return mon end, sound = function() end, cry = function() end,
}, load("src/gimmicks/scenes.lua"), load("src/gimmicks/timeline.lua"))
local frame
local slot = { on = function() end, off = function() end }
scene.install({ log = { warn = function(_, ...) error(string.format(...)) end } },
  { new = function(_, _, fn) frame = fn return slot end })

local P, seen = scene._P, nil
local put = P.put
P.put = function(img, q, k, ox, oy, v, mirror)
  local n = #draws
  put(img, q, k, ox, oy, v, mirror)
  if seen.want then seen.want(draws[n + 1], v) end
end
local cell = P.kinds.cell
P.kinds.cell = function(p, v, sc)
  seen.want = function(d)
    if p.spec.fill then seen.burst = d elseif p.spec.cell == "skip_button" then seen.skip[#seen.skip + 1] = d.y end
  end
  cell(p, v, sc)
  seen.want = nil
end

for _, size in ipairs({ { 960, 640 }, { 540, 1170 }, { 1920, 800 }, { 512, 384 } }) do
  W, H = size[1], size[2]
  local name = W .. "x" .. H
  for _, opposes in ipairs({ false, true }) do
    seen, draws = { skip = {} }, {}
    scene.play({ kind = "tera", old = 1, new = 1, type = "FIRE", ring = "TERA_ORB", opposes = opposes })
    local pattern0 = P.pat.draws
    for _ = 1, 400 do
      clock = clock + 0.03
      frame(function() end)
      if not scene.active() then break end
    end
    T.check(not scene.active(), name .. ": the scene ends")
    local b, c = seen.burst, fx.cells.burst
    T.check(b and b.x <= 0.01 and b.y <= 0.01 and b.x + c.w * b.sx >= W - 0.01 and b.y + c.h * b.sy >= H - 0.01,
      name .. ": the burst covers the window")
    T.check(b and math.abs(b.sx - b.sy) < 1e-6, name .. ": unstretched")
    local s = math.min(W / 512, H / 384)
    T.check(math.abs(math.min(unpack(seen.skip)) - (H - 38 * s)) < 0.5, name .. ": SKIP stands on the window's foot")
    T.check(math.abs(seen.skip[#seen.skip] - H) < 0.5, name .. ": and leaves the window")
    T.check(P.pat.draws > pattern0, name .. ": the type's pattern over the new look")
  end
end
seen = { skip = {} }
scene.play({ kind = "mega", old = 1, new = 1, ring = "MEGA_RING" })
local before = P.pat.draws
for _ = 1, 400 do clock = clock + 0.03 frame(function() end) if not scene.active() then break end end
T.eq(P.pat.draws, before, "a Mega Evolution has none")

-- SKIP: the press that chose the move may still be there as the scene starts
do
  local held = true
  local game = { input = { wasPressed = function(_, k) return held and k == "a" end } }
  local function play(n) for _ = 1, n do clock = clock + 0.03 frame(function() end, game) if not scene.active() then return true end end return false end
  scene.play({ kind = "tera", old = 1, new = 1, type = "FIRE", ring = "TERA_ORB" })
  T.check(not play(40), "that press doesn't skip the scene")
  held = false play(2)
  held = true play(1)
  held = false
  T.check(play(25), "a new one does")
end
T.finish()
