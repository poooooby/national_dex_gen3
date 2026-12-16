-- Essentials' PictureEx, the recorder Lucidious89's cut-in scenes are written in, with no engine in
-- sight: pictures given timed commands (set now, or move over so many frames), played back by time.
-- A frame is 1/20 s (Essentials v21). src/gimmicks/scenes.lua writes the scenes with it, close to
-- line for line; src/gimmicks/scene.lua draws them.
--
--   local tl = TL.new()
--   local p = tl:pic({ kind = "cell", cell = "mega_orb1", origin = "center", x = 256, y = 192 })
--   p:setVisible(0, false); p:moveZoom(10, 12, 100); p:setSE(10, "Anim/Psych Up")
--   tl:bake()                    -- once, after the last command
--   tl:at(frames)                -- each picture's p.v (x, y, zx, zy, op, vis, cr..ca, tr..tgray)
--   tl.total                     -- its length in frames
--
-- A move starts from wherever the value is when it starts (a move still under way included) and
-- the one started last wins while two overlap, as in Essentials.
local TL = {}

local Pic = {}
Pic.__index = Pic

-- the numbers a picture has; vis is kept apart (a step, never a blend)
local PROPS = { "x", "y", "zx", "zy", "op", "angle", "cr", "cg", "cb", "ca", "tr", "tg", "tb", "tgray",
                "sx", "sy", "sw", "sh" }
TL.PROPS = PROPS
local DEFAULT = { x = 0, y = 0, zx = 100, zy = 100, op = 255, angle = 0, cr = 0, cg = 0, cb = 0, ca = 0,
                  tr = 0, tg = 0, tb = 0, tgray = 0, sx = 0, sy = 0, sw = -1, sh = -1 }

local Scene = {}
Scene.__index = Scene

function TL.new()
  return setmetatable({ pics = {}, sounds = {}, cues = {}, seq = 0, total = 0 }, Scene)
end

-- spec: what to draw (the drawer's business: kind, cell, origin, mirror, ...) and where it starts
-- (x, y, z, zoom, op, visible)
function Scene:pic(spec)
  local p = setmetatable({ spec = spec, scene = self, cmds = {}, v = {}, tracks = nil, z = spec.z or 0,
                           index = #self.pics + 1 }, Pic)
  local init = {}
  for _, k in ipairs(PROPS) do init[k] = DEFAULT[k] end
  if spec.x then init.x = spec.x end
  if spec.y then init.y = spec.y end
  if spec.zoom then init.zx, init.zy = spec.zoom, spec.zoom end
  if spec.op then init.op = spec.op end
  p.init = init
  p.initVis = spec.visible ~= false
  self.pics[#self.pics + 1] = p
  return p
end

local function cmd(p, t0, dur, prop, to, delta)
  local s = p.scene
  s.seq = s.seq + 1
  local t1 = t0 + (dur or 0)
  p.cmds[#p.cmds + 1] = { t0 = t0, t1 = t1, prop = prop, to = to, delta = delta, seq = s.seq }
  if t1 > (p.last or 0) then p.last = t1 end
end

-- Essentials' totalDuration: the end of this picture's last command
function Pic:totalDuration() return self.last or 0 end

function Pic:setXY(t, x, y) cmd(self, t, 0, "x", x); cmd(self, t, 0, "y", y) end
function Pic:moveXY(t, d, x, y) cmd(self, t, d, "x", x); cmd(self, t, d, "y", y) end
function Pic:moveDelta(t, d, dx, dy) cmd(self, t, d, "x", nil, dx); cmd(self, t, d, "y", nil, dy) end
function Pic:setZoom(t, z) cmd(self, t, 0, "zx", z); cmd(self, t, 0, "zy", z) end
function Pic:moveZoom(t, d, z) cmd(self, t, d, "zx", z); cmd(self, t, d, "zy", z) end
function Pic:setOpacity(t, o) cmd(self, t, 0, "op", o) end
function Pic:moveOpacity(t, d, o) cmd(self, t, d, "op", o) end
function Pic:setAngle(t, a) cmd(self, t, 0, "angle", a) end
function Pic:moveAngle(t, d, a) cmd(self, t, d, "angle", a) end
-- colour: { r, g, b, a } 0-255, blended over the picture by a/255
function Pic:setColor(t, c) self:moveColor(t, 0, c) end
function Pic:moveColor(t, d, c)
  cmd(self, t, d, "cr", c[1]); cmd(self, t, d, "cg", c[2]); cmd(self, t, d, "cb", c[3]); cmd(self, t, d, "ca", c[4] or 255)
end
-- tone: { r, g, b, gray } (-255..255 added; gray 0-255 takes the colour out)
function Pic:setTone(t, c) self:moveTone(t, 0, c) end
function Pic:moveTone(t, d, c)
  cmd(self, t, d, "tr", c[1]); cmd(self, t, d, "tg", c[2]); cmd(self, t, d, "tb", c[3]); cmd(self, t, d, "tgray", c[4] or 0)
end
function Pic:setSrc(t, x, y) cmd(self, t, 0, "sx", x); cmd(self, t, 0, "sy", y) end
function Pic:setSrcSize(t, w, h) cmd(self, t, 0, "sw", w); cmd(self, t, 0, "sh", h) end
function Pic:setVisible(t, on)
  local s = self.scene
  s.seq = s.seq + 1
  self.vis = self.vis or {}
  self.vis[#self.vis + 1] = { t = t, on = on and true or false, seq = s.seq }
  if t > (self.last or 0) then self.last = t end
end
function Pic:setZ(_, z) self.z = z end
-- a sound at frame t: name (the scene's sound id), volume and pitch as Essentials' (100 = as is)
function Pic:setSE(t, name, vol, pitch)
  local s = self.scene
  s.sounds[#s.sounds + 1] = { t = t, name = name, vol = vol or 100, pitch = pitch or 100 }
  if t > (self.last or 0) then self.last = t end
end

-- a moment the scene's host acts on (the new form shown, the cry): at frame t
function Scene:cue(t, name)
  self.cues[#self.cues + 1] = { t = t, name = name }
end

local function byStart(a, b)
  if a.t0 ~= b.t0 then return a.t0 < b.t0 end
  return a.seq < b.seq
end

-- a track's value at time t, from the segments built so far (the start of a move)
local function valueAt(track, init, t)
  local v = init
  for i = 1, #track do
    local s = track[i]
    if s.t0 > t then break end
    if t >= s.t1 then v = s.to
    else v = s.from + (s.to - s.from) * ((t - s.t0) / (s.t1 - s.t0)) end
  end
  return v
end

-- works every command out into segments { t0, t1, from, to } a property; then plays back
function Scene:bake()
  local total = 0
  for _, p in ipairs(self.pics) do
    table.sort(p.cmds, byStart)
    local tracks = {}
    for _, k in ipairs(PROPS) do tracks[k] = {} end
    for _, c in ipairs(p.cmds) do
      local track = tracks[c.prop]
      local from = valueAt(track, p.init[c.prop], c.t0)
      local to = c.to
      if c.delta then to = from + c.delta end
      track[#track + 1] = { t0 = c.t0, t1 = c.t1, from = from, to = to }
    end
    p.tracks = tracks
    if p.vis then table.sort(p.vis, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.seq < b.seq end) end
    p.cur = {}
    for _, k in ipairs(PROPS) do p.cur[k] = 0 end
    p.visCur = 0
    total = math.max(total, p.last or 0)
  end
  table.sort(self.sounds, function(a, b) return a.t < b.t end)
  table.sort(self.cues, function(a, b) return a.t < b.t end)
  for _, c in ipairs(self.cues) do total = math.max(total, c.t) end
  -- (drawn in z order, then as made; Essentials' sprites all sit at 999 here, so as made)
  local order = {}
  for i, p in ipairs(self.pics) do order[i] = p end
  table.sort(order, function(a, b) if a.z ~= b.z then return a.z < b.z end return a.index < b.index end)
  self.order = order
  self.total = total
  self.baked = true
  self.lastT = -1
  return self
end

-- the values at time t (frames); time only goes forward between calls (each track keeps its place)
function Scene:at(t)
  if t < (self.lastT or -1) then
    for _, p in ipairs(self.pics) do
      for _, k in ipairs(PROPS) do p.cur[k] = 0 end
      p.visCur = 0
    end
  end
  self.lastT = t
  for _, p in ipairs(self.pics) do
    local v, tracks, cur = p.v, p.tracks, p.cur
    for i = 1, #PROPS do
      local k = PROPS[i]
      local track = tracks[k]
      local n = #track
      local j = cur[k]
      while j < n and track[j + 1].t0 <= t do j = j + 1 end
      cur[k] = j
      if j == 0 then
        v[k] = p.init[k]
      else
        -- (the one started last wins; an earlier move still under way is only seen through it
        -- before the later one starts)
        local s = track[j]
        if t >= s.t1 then v[k] = s.to
        else v[k] = s.from + (s.to - s.from) * ((t - s.t0) / (s.t1 - s.t0)) end
      end
    end
    local vis = p.vis
    if vis then
      local j = p.visCur
      while j < #vis and vis[j + 1].t <= t do j = j + 1 end
      p.visCur = j
      if j == 0 then v.vis = p.initVis else v.vis = vis[j].on end
    else
      v.vis = p.initVis
    end
  end
  return self
end

return TL
