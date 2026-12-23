-- The overworld by time of day (the "Day & Night" option) on outdoor maps: dawn, the game's own
-- look by day, a golden afternoon, sunset, a violet twilight and night, each blending straight
-- into the next on SuperVoxel69's hours (DayNight.DIAL), which Papermon's 3D field uses too.
--
-- When: whether the map is outdoors is decided when the player enters an area (map.entered), on
-- game start / load and when the option or the clock source changes; the hour is read every TICK
-- seconds from the end of the frame, so the light moves on through the day. A warp switches at
-- once (the screen is black); walking across a route border into or out of the outdoors eases
-- over EASE seconds. The clock is src/clock.lua's (Clock Source; FireRed and LeafGreen always the
-- device), as an hour with its minutes (opts.hours).
--
-- Where: Gen 3 draws the world (tiles, people, weather, cave darkness) into the Renderer's world
-- canvas and the menus, text and HUD into its UI canvas; Renderer:endFrame blits the world with
-- Renderer:blitCanvas, then the UI. The grade goes on that world blit: the blit is drawn into a
-- scratch canvas and the scratch onto the screen through the shader. gen3-hd-sprites draws its
-- HD overworld sprites inside the same blit (its own blitCanvas wrap), so they are graded with
-- the world: this wrap must be the OUTERMOST, which endFrame re-checks every frame. Battles,
-- the Bag, the Pokedex and other full-screen menus have no world pass, so they are never graded.
-- A world another mod draws whole (Renderer.worldOverride: Papermon, SuperVoxel69) is left to
-- that mod; Papermon follows this clock through its exports.timeOfDay (main.lua).
-- Tilt mode draws the world without blitCanvas: there (and if the shader cannot compile) the
-- grade is a multiply + add overlay on the view, painted just before the UI blit.
-- The wraps live on the Renderer for the whole run (it is never reloaded, and the player can
-- switch games without restarting), so they are installed once (Renderer.__ndxDayNightHub) and
-- ask the copy of this module that installed last; that copy grades only while one of its
-- games is running (opts.generations: Gen 3 by default; the Gen 1/2 path passes Red / Blue /
-- Yellow's, which draw their overworld through the same world blit, and a Gen 3 tint must never
-- reach a game that did not ask for one).
-- Outdoors: Gen 3's map types by default; opts.outdoor(ev) -> boolean replaces that (Red's
-- tilesets, src/gen12/main.lua).
local DayNight = {}

-- gain: per channel (SuperVoxel69's TINTS); sat: 1 = unchanged; lift: the shadow floor (black
-- becomes this colour). Violet and night are fitted so a 2D frame measures as its 3D world does.
DayNight.LOOKS = {
  day = { gain = { 1, 1, 1 }, sat = 1, lift = { 0, 0, 0 } },
  dawn = { gain = { 1.00, 0.85, 0.75 }, sat = 0.95, lift = { 0.02, 0.02, 0.03 } },
  golden = { gain = { 1.00, 0.91, 0.82 }, sat = 1.02, lift = { 0.01, 0.01, 0.01 } },
  dusk = { gain = { 1.00, 0.75, 0.66 }, sat = 1.05, lift = { 0.03, 0.01, 0.02 } },
  violet = { gain = { 0.72, 0.63, 0.78 }, sat = 0.95, lift = { 0.02, 0.02, 0.04 } },
  night = { gain = { 0.47, 0.53, 0.75 }, sat = 1.00, lift = { 0.01, 0.01, 0.02 } },
}
-- SuperVoxel69's dial in hours from 6:00, past midnight counted on (28.5 is 4:30): dawn 6:00,
-- day 7:30-15:00, golden 16:30, dusk 18:00, violet 18:45, night 19:30-4:30, violet 5:15
DayNight.DIAL = { { 6, "dawn" }, { 7.5, "day" }, { 15, "day" }, { 16.5, "golden" }, { 18, "dusk" },
  { 18.75, "violet" }, { 19.5, "night" }, { 28.5, "night" }, { 29.25, "violet" }, { 30, "dawn" } }
-- map types that are outdoors: TOWN, CITY, ROUTE, UNDERWATER, OCEAN_ROUTE (field_moves.lua
-- MAP_TYPES); caves, indoors, secret bases and UNKNOWN keep the game's look
DayNight.OUTDOOR = { [1] = true, [2] = true, [3] = true, [5] = true, [6] = true }
DayNight.EASE = 1.0
DayNight.TICK = 1.0

local SHADER = [[
extern vec3 gain;
extern vec3 lift;
extern float sat;
vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  vec4 p = Texel(tex, uv);
  if (p.a <= 0.0) return p;
  vec3 c = p.rgb / p.a;
  c *= gain;
  float l = dot(c, vec3(0.299, 0.587, 0.114));
  c = mix(vec3(l), c, sat);
  c = clamp(lift + c * (1.0 - lift), 0.0, 1.0);
  return vec4(c * p.a, p.a) * color;
}
]]

local function blend(out, a, b, u)
  local v = 1 - u
  out.sat = a.sat * v + b.sat * u
  for i = 1, 3 do
    out.gain[i] = a.gain[i] * v + b.gain[i] * u
    out.lift[i] = a.lift[i] * v + b.lift[i] * u
  end
  return out
end

-- the look at an hour (0-24) written into out (nothing is made), and the name of the look that
-- weighs most there
function DayNight.lookAt(hours, out)
  local h = (tonumber(hours) or 12) % 24
  if h < 6 then h = h + 24 end
  local dial, looks = DayNight.DIAL, DayNight.LOOKS
  for i = 1, #dial - 1 do
    local a, b = dial[i], dial[i + 1]
    if h < b[1] then
      local u = (h - a[1]) / (b[1] - a[1])
      return blend(out, looks[a[2]], looks[b[2]], u), u < 0.5 and a[2] or b[2]
    end
  end
  return blend(out, looks.dawn, looks.dawn, 0), "dawn"
end

local function fresh() return { gain = { 1, 1, 1 }, lift = { 0, 0, 0 }, sat = 1 } end
local cur = fresh()                          -- the grade now
local look = fresh()                         -- the look at the hour (outdoors)
local day = DayNight.LOOKS.day
local level, levelFrom, levelTo = 0, 0, 0    -- how much of the look shows: 1 outdoors, 0 not
local easeStart, easing = 0, false
local lastTick = -math.huge
local dirty = true

local opts = {}
local shader, shaderFailed = nil, false
local scratch, scratchW, scratchH, scratchDpi = nil, 0, 0, 0
local disabled = false
local drawn = false                          -- the world blit was graded this frame
local GameVersion                            -- src.core.GameVersion, found at install
local generations = { [3] = true }           -- the games this copy grades
local impl                                   -- this copy's part of the Renderer hub (held here, weakly there)

-- one of this copy's games is running (nothing else is ever graded)
local function allowed()
  if not GameVersion then return false end
  local ok, gen = pcall(GameVersion.generation)
  return ok and generations[gen] == true
end
local busy = false                           -- inside our own grade (an inner copy of the wrap passes through)

local function now()
  local t = love and love.timer and love.timer.getTime
  return t and t() or os.clock()
end

local function identity(g)
  return g.gain[1] == 1 and g.gain[2] == 1 and g.gain[3] == 1 and g.sat == 1
    and g.lift[1] == 0 and g.lift[2] == 0 and g.lift[3] == 0
end

local function currentMapType()
  local okM, Map = pcall(opts.require or require, "src.core.game3.map")
  local def = okM and type(Map) == "table" and Map.currentDef and Map.currentDef()
  return type(def) == "table" and def.mapType or nil
end

-- is the map outdoors? opts.outdoor(ev) when given, else Gen 3's map types
local function outdoors(ev)
  if opts.outdoor then
    local ok, out = pcall(opts.outdoor, ev)
    return ok and out == true
  end
  local mapType = ev and type(ev.map) == "table" and ev.map.mapType
  if mapType == nil then mapType = currentMapType() end
  return DayNight.OUTDOOR[tonumber(mapType) or -1] == true
end

-- the look at the hour, from opts.hours (the day's look when it has no answer)
local function readLook()
  local ok, hours = pcall(opts.hours or function() return nil end)
  if ok and type(hours) == "number" and hours == hours then
    local _, name = DayNight.lookAt(hours, look)
    return name
  end
  blend(look, day, day, 0)
  return "day"
end

local function compose()
  blend(cur, day, look, level)
  dirty = true
end

-- re-decide the grade. ev: a map.entered payload ({ map = def, mapId, via }) or nil (the current
-- map, switched at once). DayNight.current: the look shown ("day" when none is)
function DayNight.refresh(ev)
  local okE, on = pcall(opts.enabled or function() return false end)
  local target = (okE and on and outdoors(ev)) and 1 or 0
  local name = readLook()
  lastTick = now()
  DayNight.current = target == 1 and name or "day"
  if target ~= levelTo or easing then
    levelTo = target
    if ev and ev.via == "connection" and DayNight.EASE > 0 then
      levelFrom, easeStart, easing = level, now(), true
    else
      level, easing = target, false
    end
  end
  compose()
  return DayNight.current
end

-- once a frame, from endFrame: the hour every TICK seconds, an ease every frame
function DayNight.step(t)
  t = t or now()
  local changed = false
  if t - lastTick >= DayNight.TICK then
    lastTick = t
    if levelTo == 1 or easing then
      local name = readLook()
      if levelTo == 1 then DayNight.current = name end
      changed = true
    end
  end
  if easing then
    local k = (t - easeStart) / DayNight.EASE
    if k >= 1 then level, easing = levelTo, false
    else level = levelFrom + (levelTo - levelFrom) * k end
    changed = true
  end
  if changed then compose() end
end

function DayNight.grade() return cur end

local function getShader(G)
  if shader or shaderFailed then return shader end
  local ok, s = pcall(G.newShader, SHADER)
  if ok and s then shader = s else
    shaderFailed = true
    if opts.log then opts.log:warn("day & night: the shader did not compile (%s); using a simple overlay", tostring(s)) end
  end
  return shader
end

local function sendGrade(s)
  if not dirty then return end
  s:send("gain", cur.gain)
  s:send("lift", cur.lift)
  s:send("sat", cur.sat)
  dirty = false
end

-- the world blit, drawn into the scratch canvas, then onto the target through the shader
local function gradeBlit(orig, self, canvas, ...)
  local G = love.graphics
  local s = getShader(G)
  if not s then return false end
  local target = G.getCanvas()
  local w, h, dpi
  if target then w, h, dpi = target:getWidth(), target:getHeight(), target:getDPIScale()
  else w, h = G.getDimensions(); dpi = G.getDPIScale() end
  if not scratch or w ~= scratchW or h ~= scratchH or dpi ~= scratchDpi then
    if scratch and scratch.release then scratch:release() end
    scratch = G.newCanvas(w, h, { dpiscale = dpi })
    scratchW, scratchH, scratchDpi = w, h, dpi
  end
  local sx, sy, sw, sh = G.getScissor()
  G.setCanvas(scratch)
  G.setScissor()
  G.clear(0, 0, 0, 0)
  if sx then G.setScissor(sx, sy, sw, sh) end
  busy = true
  local ok, err = pcall(orig, self, canvas, ...)
  busy = false
  G.setCanvas(target)
  if not ok then error(err, 0) end
  sendGrade(s)
  local prevShader = G.getShader()
  local mode, alphaMode = G.getBlendMode()
  local r, g, b, a = G.getColor()
  sx, sy, sw, sh = G.getScissor()
  G.push()
  G.origin()
  G.setScissor()
  G.setShader(s)
  G.setBlendMode("alpha", "premultiplied")
  G.setColor(1, 1, 1, 1)
  G.draw(scratch, 0, 0)
  G.pop()
  G.setShader(prevShader)
  G.setBlendMode(mode, alphaMode)
  G.setColor(r, g, b, a)
  if sx then G.setScissor(sx, sy, sw, sh) else G.setScissor() end
  return true
end

-- multiply + add over the view (tilt, or no shader): per channel, no saturation change
local function overlay(self)
  local G = love.graphics
  local okR, R = pcall(self.frameRects, self)
  if not (okR and type(R) == "table" and R.vuw) then return end
  local mode, alphaMode = G.getBlendMode()
  local r, g, b, a = G.getColor()
  local sx, sy, sw, sh = G.getScissor()
  G.setScissor(R.vux, R.vuy, R.vuw, R.vuh)
  local gn, l = cur.gain, cur.lift
  G.setBlendMode("multiply", "premultiplied")
  G.setColor(gn[1] * (1 - l[1]), gn[2] * (1 - l[2]), gn[3] * (1 - l[3]), 1)
  G.rectangle("fill", R.vux, R.vuy, R.vuw, R.vuh)
  G.setBlendMode("add", "premultiplied")
  G.setColor(l[1], l[2], l[3], 1)
  G.rectangle("fill", R.vux, R.vuy, R.vuw, R.vuh)
  G.setBlendMode(mode, alphaMode)
  G.setColor(r, g, b, a)
  if sx then G.setScissor(sx, sy, sw, sh) else G.setScissor() end
end

local function fail(err)
  disabled = true
  if opts.log then opts.log:warn("day & night is off for this session: %s", tostring(err)) end
end

-- this copy's part of the world blit (the process-wide wrap below hands it the call)
local function blit(orig, self, canvas, ...)
  if busy or disabled or identity(cur) or not (love and love.graphics) or not allowed() then
    return orig(self, canvas, ...)
  end
  if canvas == self.worldCanvas and self.worldActive and not self.worldOverride then
    local ok, done = pcall(gradeBlit, orig, self, canvas, ...)
    if ok and done then drawn = true return end
    if not ok then fail(done) end
    return orig(self, canvas, ...)
  end
  if canvas == self.canvas and self.worldActive and not self.worldOverride and not drawn then
    local ok, err = pcall(overlay, self)
    if not ok then fail(err) end
    drawn = true
  end
  return orig(self, canvas, ...)
end

-- keep the blitCanvas wrap outermost (a mod wrapping it later would draw outside the grade).
-- The wrap is made in a function of its own: this check runs every frame, and a function that
-- makes a closure closes its upvalues on every return, which LuaJIT cannot compile. A frame
-- that aborts there leaves the engine's own frame code interpreted, about 2.5 KB of garbage a
-- frame on Emerald that compiled code would not make (tests/drivers/garbage_probe.lua).
local function wrapBlit(Renderer, hub)
  hub.wraps = hub.wraps + 1
  local orig = Renderer.blitCanvas
  local ref = hub.ref
  local wrap = function(self, canvas, ...)
    local live = ref.impl
    if not live then return orig(self, canvas, ...) end
    return live.blit(orig, self, canvas, ...)
  end
  hub.blit = wrap
  Renderer.blitCanvas = wrap
end
local function ensureOutermost(Renderer)
  local hub = Renderer.__ndxDayNightHub
  if Renderer.blitCanvas == hub.blit or hub.wraps >= 8 then return end
  wrapBlit(Renderer, hub)
end

-- this copy's end of frame: a new frame is ungraded; the hour and any ease move on
local function endFrame(Renderer)
  drawn = false
  if not disabled and allowed() then
    ensureOutermost(Renderer)
    DayNight.step()
  end
end

-- opts: { require, log, enabled = fn() -> bool, hours = fn() -> hour 0-24 with minutes, outdoor,
--   generations }
function DayNight.install(o)
  opts = o or {}
  generations = opts.generations or { [3] = true }
  local okV, GV = pcall(opts.require or require, "src.core.GameVersion")
  GameVersion = okV and type(GV) == "table" and type(GV.generation) == "function" and GV or nil
  local okR, Renderer = pcall(opts.require or require, "src.render.Renderer")
  if not (okR and type(Renderer) == "table" and type(Renderer.blitCanvas) == "function"
      and type(Renderer.endFrame) == "function") then
    if opts.log then opts.log:warn("day & night is off: the renderer was not found") end
    return false
  end
  -- The hub is process-wide (the Renderer is never reloaded) and answers through the copy
  -- installed last. It holds that copy WEAKLY: the copy (its scratch canvas, options, grade) is
  -- kept alive by its own module (`impl` below), which the mod's event listeners hold, so a copy
  -- whose mod was released (another game) is not kept alive by the Renderer.
  local hub = Renderer.__ndxDayNightHub
  if not hub then
    hub = { wraps = 0 }
    Renderer.__ndxDayNightHub = hub
  end
  if not hub.ref then
    hub.ref = setmetatable({}, { __mode = "v" })
    local ref = hub.ref
    -- `hub.impl` still reads the live copy (a reader of the older layout), through the weak table
    rawset(hub, "impl", nil)
    if getmetatable(hub) == nil then setmetatable(hub, { __index = ref }) end
    local origEnd = Renderer.endFrame
    Renderer.endFrame = function(self, ...)
      local live = ref.impl
      if live then pcall(live.endFrame, Renderer) end
      return origEnd(self, ...)
    end
  end
  impl = { blit = blit, endFrame = endFrame }
  hub.ref.impl = impl
  ensureOutermost(Renderer)
  DayNight.refresh(nil)
  if opts.log then opts.log:info("day & night: %s", tostring(DayNight.current)) end
  return true
end

return DayNight
