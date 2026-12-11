-- How a form change looks: one short effect per rule (data/form_changes.lua `fx`), the same on
-- every screen that shows one. Engine-free: this file only says, for a frame of the effect, how
-- the picture stands (offset, scale, turn, opacity, how far it is a flat-coloured silhouette) and
-- where its sparks are; the battle (src/forms/fx_gen3.lua's task) and the scene outside a battle
-- draw it.
--
--   fx = { kind, colour = { r, g, b } | "TYPE", grow = 1 | -1, turns = n, sparks = "in" | "out" | "both" }
--
-- Kinds (each is one sentence of what the player sees; the picture changes at `swap`, where the
-- effect hides it best):
--   glow     turns into a glowing silhouette, swells (grow 1: the form is the bigger one) or
--            shrinks (grow -1), and the new form comes out of the light     Hoopa, Zygarde, schools
--   bloom    a soft glow and a springy pop, petals drifting out             Shaymin, Cherrim
--   fuse     shakes harder and harder into white, then settles out of a flash   the fusions
--   swipe    a quick step left, the new stance stepping back in from the right   Aegislash
--   spin     turns on the spot (`turns` half-turns hide the change)         Meloetta, Oricorio, mirrors
--   zap      flickers and jitters like a bad signal                         Rotom
--   pulse    one strong beat of colour                                      Plates, Memories, Drives, masks
--   shatter  rattles, whites out, and its shell flies off in shards         Eiscue, Minior
--   snap     a jolt, and it slumps                                          Mimikyu
--   rage     trembles in a dark flush                                       Morpeko, Darmanitan
--   gulp     ducks down and bobs back up                                    Cramorant
--   sink     sinks into shadow and rises out of it again                    Giratina
--   tera     whitens, crystals close round it and shake, a flash, and the new form stands in the
--            crystals' shards with a rainbow shine                         Terapagos (Tera Shift)
--            (pictures: Fx.teraLayers; only a screen with them draws more than the pose)
--
-- A way back (the form ending) plays the same effect with `grow` turned round.
local Fx = {}

local sin, cos, pi, abs, min, max, floor = math.sin, math.cos, math.pi, math.abs, math.min, math.max, math.floor

-- the 18 types' colours (the type badges' own, a little brighter: a silhouette reads by its hue)
Fx.TYPE = {
  NORMAL = { 0.78, 0.78, 0.66 }, FIGHTING = { 0.90, 0.36, 0.26 }, FLYING = { 0.66, 0.72, 1.00 },
  POISON = { 0.72, 0.36, 0.78 }, GROUND = { 0.90, 0.76, 0.42 }, ROCK = { 0.74, 0.66, 0.36 },
  BUG = { 0.68, 0.78, 0.22 }, GHOST = { 0.50, 0.40, 0.70 }, STEEL = { 0.74, 0.76, 0.86 },
  FIRE = { 1.00, 0.52, 0.20 }, WATER = { 0.36, 0.60, 1.00 }, GRASS = { 0.44, 0.84, 0.36 },
  ELECTRIC = { 1.00, 0.86, 0.22 }, PSYCHIC = { 1.00, 0.40, 0.60 }, ICE = { 0.62, 0.90, 0.92 },
  DRAGON = { 0.50, 0.36, 1.00 }, DARK = { 0.46, 0.36, 0.30 }, FAIRY = { 1.00, 0.66, 0.84 },
}

local WHITE = { 1, 1, 1 }

-- frames (60 a second), where the picture changes (0..1), the sparks it has unless the rule says
-- `sound`: the cue played as the effect starts; each game has its own sound for a cue (Fx.SOUNDS)
Fx.KINDS = {
  glow    = { frames = 64, swap = 0.50, sparks = "in", sound = "shimmer" },
  bloom   = { frames = 52, swap = 0.45, sparks = "out", sound = "bloom" },
  fuse    = { frames = 84, swap = 0.55, sparks = "both", sound = "charge" },
  swipe   = { frames = 22, swap = 0.50, sound = "whoosh" },
  spin    = { frames = 44, swap = 0.50, sound = "whoosh" },
  zap     = { frames = 40, swap = 0.50, sound = "zap" },
  pulse   = { frames = 44, swap = 0.50, sparks = "out", sound = "pulse" },
  shatter = { frames = 44, swap = 0.50, sparks = "out", sound = "crack" },
  snap    = { frames = 30, swap = 0.40, sound = "snap" },
  rage    = { frames = 44, swap = 0.50, sound = "rumble" },
  gulp    = { frames = 30, swap = 0.50, sound = "gulp" },
  sink    = { frames = 64, swap = 0.50, sound = "dark" },
  tera    = { frames = 124, swap = 0.55, sound = "tera" },
}
-- A cue's sound on each engine, by the engine's own names: FireRed to Emerald's sound effects
-- (a name a game lacks plays nothing), Red to Yellow's and Gold to Crystal's.
Fx.SOUNDS = {
  gen3 = { shimmer = "SE_M_MORNING_SUN", bloom = "SE_M_SWEET_SCENT", charge = "SE_M_CHARGE", whoosh = "SE_M_RAZOR_WIND",
    zap = "SE_M_THUNDER_WAVE", pulse = "SE_M_REFLECT", crack = "SE_ICE_BREAK", snap = "SE_M_DOUBLE_SLAP",
    rumble = "SE_M_STRENGTH", gulp = "SE_M_BUBBLE", dark = "SE_M_NIGHTMARE", tera = "SE_SHINY" },
  gen1 = { shimmer = "Shooting_Star", bloom = "Heal_HP", charge = "Intro_Crash", whoosh = "Intro_Whoosh",
    zap = "Tink", pulse = "Shooting_Star", crack = "Tink", snap = "Tink", rumble = "Collision", gulp = "Shrink",
    dark = "Shrink", tera = "Shooting_Star" },
  gen2 = { shimmer = "Sfx_Kinesis", bloom = "Sfx_Potion", charge = "Sfx_MegaKick", whoosh = "Sfx_IntroWhoosh",
    zap = "Sfx_Kinesis", pulse = "Sfx_Kinesis", crack = "Sfx_BallPoof", snap = "Sfx_Pound", rumble = "Sfx_Strength",
    gulp = "Sfx_Surf", dark = "Sfx_WarpTo", tera = "Sfx_Kinesis" },
}
Fx.DEFAULT = { "glow", colour = WHITE }
Fx.SPARKS = 10

local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end
local function smooth(v) v = clamp(v); return v * v * (3 - 2 * v) end
local function tri(u) return 1 - abs(2 * u - 1) end

-- The effect for a rule, ready to play. `toForm` false: the form ending. `type`: the form's first
-- type's name, for a rule whose colour is "TYPE". Never nil: a rule without `fx` glows white.
function Fx.spec(rule, toForm, typeName)
  local fx = type(rule) == "table" and type(rule.fx) == "table" and rule.fx or Fx.DEFAULT
  local kind = Fx.KINDS[fx[1]] and fx[1] or "glow"
  local k = Fx.KINDS[kind]
  local colour = fx.colour
  if colour == "TYPE" then colour = Fx.TYPE[tostring(typeName or ""):upper()] end
  if type(colour) ~= "table" then colour = WHITE end
  local grow = tonumber(fx.grow) or 0
  if toForm == false then grow = -grow end
  return { kind = kind, frames = k.frames, swap = k.swap, colour = colour, grow = grow,
    turns = max(1, floor(tonumber(fx.turns) or 1)), sparks = fx.sparks or k.sparks or false,
    sound = fx.sound or k.sound,
    swapFrame = floor(k.frames * k.swap + 0.5) }
end

-- How big a screen that draws both pictures at one size (the scene outside a battle) stands the
-- old and the new one, so that a form that is the bigger one ends bigger: -> from, to
function Fx.rest(spec)
  local g = spec.grow
  return 1 - 0.18 * g, 1 + 0.18 * g
end

-- the first frame on which the new form's picture is the one drawn
function Fx.swapped(spec, frame) return frame >= spec.swapFrame end
function Fx.done(spec, frame) return frame >= spec.frames end

-- A frame's pose, into `out` (and returned):
--   ox, oy   offset in game pixels (x to the right, y down)
--   sx, sy   scale about the picture's feet
--   rot      turn, radians
--   alpha    opacity
--   tint     0 = its own colours .. 1 = a flat silhouette of spec.colour
local POSE = {}
function POSE.glow(s, u, v, new, p)
  p.tint = new and (1 - smooth((v - 0.35) / 0.65)) or smooth(u / (s.swap * 0.7))
  local g = s.grow
  local k
  if new then
    -- (out of the light at the size the old one left it, a little past its own, and settles.
    -- spec.newStart: that size against the new picture's own, where the screen knows both)
    local start = s.newStart or (1 - 0.45 * g)
    k = 1 + (start - 1) * (1 - v) * (1 - v) + 0.10 * abs(g) * sin(pi * v) * v
  else
    local w = u / s.swap
    k = 1 + 0.28 * g * w * w + 0.04 * sin(w * pi * 4) * w
  end
  p.sx, p.sy = k, k
end
function POSE.bloom(s, u, v, new, p)
  p.tint = new and (1 - smooth(v / 0.6)) * 0.9 or smooth(u / s.swap) * 0.9
  if new then
    local pop = sin(pi * min(1, v * 1.6)) * (1 - v)
    p.sy, p.sx = 1 + 0.26 * pop, 1 - 0.14 * pop
  else
    local w = u / s.swap
    p.sy, p.sx = 1 - 0.12 * w, 1 + 0.08 * w
  end
end
function POSE.fuse(s, u, v, new, p, frame)
  if new then
    p.tint = 1 - smooth((v - 0.25) / 0.75)
    local k = 1 + 0.30 * (1 - v) * (1 - v)
    p.sx, p.sy = k, k
  else
    local w = u / s.swap
    p.tint = smooth(w * 1.15)
    p.ox = ((frame % 4 < 2) and 1 or -1) * (0.5 + 3 * w * w)
    local k = 1 + 0.10 * w
    p.sx, p.sy = k, k
  end
end
function POSE.swipe(s, u, v, new, p)
  if new then
    local e = 1 - (1 - v) * (1 - v)
    p.ox, p.sx, p.alpha = 26 * (1 - e), 0.55 + 0.45 * e, 0.35 + 0.65 * e
  else
    local w = u / s.swap
    local e = w * w
    p.ox, p.sx, p.alpha = -26 * e, 1 - 0.45 * e, 1 - 0.65 * e
  end
  p.tint = 0.35 * tri(u)
end
function POSE.spin(s, u, v, new, p)
  -- (an odd number of quarter turns to the swap: edge-on, the picture hidden, as it changes)
  p.sx = max(0.04, abs(cos(pi * (2 * s.turns - 1) * u)))
  p.oy = -5 * sin(pi * u)
  p.tint = 0.55 * tri(u)
end
function POSE.zap(s, u, v, new, p, frame)
  local t = tri(u)
  p.tint = 0.8 * t
  p.ox = ((frame * 7) % 5 - 2) * t * 1.5
  p.sy = 1 + (((frame * 3) % 4) - 1.5) * 0.04 * t
  if t > 0.45 and frame % 3 == 0 then p.alpha = 0.25 end
end
function POSE.pulse(s, u, v, new, p)
  p.tint = min(1, 1.5 * sin(pi * u))
  local k = 1 + 0.07 * sin(pi * u)
  p.sx, p.sy = k, k
end
function POSE.shatter(s, u, v, new, p, frame)
  if new then
    p.tint = 1 - smooth(v / 0.35)
    p.oy = -3 * sin(pi * min(1, v * 2)) * (1 - v)
  else
    local w = u / s.swap
    p.tint = w * w
    p.ox = ((frame % 2 == 0) and 1 or -1) * (1 + 2 * w)
  end
end
function POSE.snap(s, u, v, new, p, frame)
  if new then
    p.tint = max(0, 1 - v * 4)
    p.rot = 0.30 * (1 - smooth(v / 0.5))
    p.oy = 3 * (1 - smooth(v / 0.5))
  else
    local w = u / s.swap
    p.ox = ((frame % 2 == 0) and 2 or -2) * w
    p.rot = 0.30 * w * w
    p.oy = 3 * w * w
    p.tint = w > 0.8 and 1 or 0
  end
end
function POSE.rage(s, u, v, new, p, frame)
  local t = tri(u)
  p.tint = 0.85 * t
  p.ox = 3 * sin(frame * 1.9) * t
  local k = 1 + 0.10 * t
  p.sx, p.sy = k, k
end
function POSE.gulp(s, u, v, new, p)
  local d = sin(pi * u)
  -- (mostly a squash: an offset in game pixels is lost on a picture a sprite mod draws big)
  p.oy, p.sy, p.sx = 6 * d, 1 - 0.40 * d, 1 + 0.16 * d
end
function POSE.sink(s, u, v, new, p)
  local d = new and (1 - smooth(v / 0.8)) or smooth(u / s.swap)
  p.tint, p.alpha, p.oy = min(1, d * 1.6), 1 - d, 18 * d
  p.sy = 1 - 0.60 * d
end

-- (white, hidden in the crystals once they close, out of the flash white and settling)
function POSE.tera(s, u, v, new, p, frame)
  if new then
    p.tint = 1 - smooth(v / 0.35)
    local k = 1 + 0.08 * sin(pi * min(1, v * 2.5)) * (1 - v)
    p.sx, p.sy = k, k
  else
    p.tint = smooth(frame / 18)
    if frame >= Fx.TERA.closed then p.alpha = 0 end
  end
end

-- Tera Shift's effect, frame by frame (60 a second; the change at frame 68, the flash's peak)
Fx.TERA = {
  icon = { 4, 34 },                 -- the Tera jewel: in, then grows and fades
  crystals = { 22, 28, 34 },        -- each cluster pops in (the third, second, first picture)
  closed = 40,                      -- the picture is hidden in them from here
  flash = { 54, 68, 84 },           -- white: rising, full (the change), gone
  shards = 10, shine = { 68, 120 }, pulse = { 68, 104 },
  sounds = { { 4, "start" }, { 22, "crystal" }, { 28, "crystal" }, { 34, "crystal" }, { 66, "burst" } },
}

-- Where Tera Shift's pictures stand on a frame, into `out` (scales are against the pictures'
-- Essentials size; offsets in Essentials pixels from the battler's middle):
--   iconK, iconA        the jewel          crystal[1..3] = k, a (0: not out)   shake (x offset)
--   flash               white over the screen, 0..1
--   shineK, shineA, shineRot           pulseK, pulseA
function Fx.teraLayers(spec, frame, out)
  local T, o = Fx.TERA, out or { crystal = {} }
  local c = o.crystal or {}
  o.crystal = c
  local i0, i1 = T.icon[1], T.icon[2]
  if frame >= i0 and frame < i1 then
    local w = (frame - i0) / (i1 - i0)
    o.iconK, o.iconA = 1 + smooth((w - 0.3) / 0.7), min(1, w * 5) * (1 - smooth((w - 0.3) / 0.7))
  else
    o.iconK, o.iconA = 1, 0
  end
  local swap = spec.swapFrame
  for i = 1, 3 do
    local at = T.crystals[4 - i]
    if frame >= at and frame < swap then
      -- (a pop: in a little big, settling)
      local w = clamp((frame - at) / 6)
      c[i] = w < 0.6 and (w / 0.6) * 1.2 or 1.2 - 0.2 * ((w - 0.6) / 0.4)
    else
      c[i] = 0
    end
  end
  o.shake = (frame >= T.closed and frame < swap) and ((frame % 2 == 0) and 2 or -2) or 0
  local f0, f1, f2 = T.flash[1], T.flash[2], T.flash[3]
  if frame >= f0 and frame < f1 then o.flash = smooth((frame - f0) / (f1 - f0))
  elseif frame >= f1 and frame < f2 then o.flash = 1 - smooth((frame - f1) / (f2 - f1))
  else o.flash = 0 end
  local s0, s1 = T.shine[1], T.shine[2]
  if frame >= s0 and frame < s1 then
    local w = (frame - s0) / (s1 - s0)
    o.shineK, o.shineA, o.shineRot = 0.7 + 0.6 * w, 1 - smooth((w - 0.35) / 0.65), w * 0.6
  else
    o.shineK, o.shineA, o.shineRot = 1, 0, 0
  end
  local p0, p1 = T.pulse[1], T.pulse[2]
  if frame >= p0 and frame < p1 then
    local w = (frame - p0) / (p1 - p0)
    o.pulseK, o.pulseA = 0.5 + 3.5 * (1 - (1 - w) * (1 - w)), 1 - w
  else
    o.pulseK, o.pulseA = 1, 0
  end
  return o
end

-- Shard `i` (1..Fx.TERA.shards) of the crystals breaking: dx, dy (Essentials pixels from the
-- middle), turn, scale, opacity; nil when not out
function Fx.teraShard(spec, frame, i)
  local f = frame - spec.swapFrame
  if f < 0 or f >= 40 then return nil end
  local t = f / 40
  local a = i * 2.39996 + 0.4
  local r = 60 + 200 * (1 - (1 - t) * (1 - t))
  return cos(a) * r, sin(a) * r * 0.75 + 220 * t * t, a + t * (3 + i % 3), 0.22 + 0.06 * (i % 4), 1 - smooth((t - 0.5) / 0.5)
end

function Fx.pose(spec, frame, out)
  local p = out or {}
  p.ox, p.oy, p.sx, p.sy, p.rot, p.alpha, p.tint = 0, 0, 1, 1, 0, 1, 0
  if frame < 0 or frame >= spec.frames then return p end
  local u = frame / spec.frames
  local new = frame >= spec.swapFrame
  local v = new and clamp((u - spec.swap) / (1 - spec.swap)) or 0
  POSE[spec.kind](spec, u, v, new, p, frame)
  p.tint, p.alpha = clamp(p.tint), clamp(p.alpha)
  return p
end

-- Spark `i` (1..Fx.SPARKS) on a frame: dx, dy from the picture's middle (game px), size (px),
-- opacity; nil when it is not out. "in": drawn toward the picture before the change; "out":
-- thrown from it after (and falling, for shards); "both".
function Fx.spark(spec, frame, i)
  local mode = spec.sparks
  if not mode or frame < 0 or frame >= spec.frames then return nil end
  local new = frame >= spec.swapFrame
  local a = i * 2.39996 + (spec.kind == "bloom" and frame * 0.02 or 0)
  if not new and (mode == "in" or mode == "both") then
    local w = frame / max(1, spec.swapFrame)
    -- (each sets off a little after the last, and is gone as it reaches the picture)
    local t = clamp(w * 1.4 - (i % 5) * 0.08)
    if t <= 0 or t >= 1 then return nil end
    local r = 44 * (1 - t) + 6
    return cos(a) * r, sin(a) * r * 0.8, t < 0.5 and 2 or 3, min(1, t * 3)
  end
  if new and (mode == "out" or mode == "both") then
    local n = spec.frames - spec.swapFrame
    local t = clamp((frame - spec.swapFrame) / max(1, n) * 1.3 - (i % 3) * 0.05)
    if t <= 0 or t >= 1 then return nil end
    local r = 8 + 40 * (1 - (1 - t) * (1 - t))
    local fall = spec.kind == "shatter" and 30 * t * t or (spec.kind == "bloom" and 8 * t or 0)
    return cos(a) * r, sin(a) * r * 0.7 + fall, t < 0.6 and 3 or 2, 1 - t
  end
  return nil
end

return Fx
