-- The Terastal look (the plugin's: 150 of 255 strong, scrolling right and trembling up and down): a
-- second pass of a picture through SRC, the pattern's cell of the atlas (data/gimmick_fx.lua), tiled,
-- where the picture is opaque. On the field (src/gimmicks/gen3_ui.lua) and in the cut-in
-- (src/gimmicks/scene.lua), which on Red to Crystal is the same one.
-- PATTERN: K: cell texels to a battle pixel; SPEED: texels a second; JITTER: the most it trembles each
-- STEP seconds. The uniforms are named as the battle's stat-change pattern's (origin, size, flip,
-- maskTex: the picture's place in the battle's pixels), so WoobleView carries it onto its
-- full-resolution battlers as it carries that one.
-- The glints: a four-point star now and then at a random spot of each GLINT.CELL battle pixels
-- square (CHANCE of the squares have one), lit GLINT.LIT of each PERIOD seconds, its arms 8 battle pixels
-- long at most, only where the picture is; worked out in the same shader (its own clock, `glint`), so they
-- are as sharp as the picture is drawn.
local Pattern = {}

Pattern.PATTERN = { K = 0.8, SPEED = 10, JITTER = 1.7, STEP = 0.05, ALPHA = 150 / 255 }
Pattern.GLINT = { CELL = 16, CHANCE = 0.5, PERIOD = 1.5, LIT = 0.3 }
local SRC = [[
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

local M = {}
M.__index = M

function Pattern.new(log)
  return setmetatable({ log = log, tried = false, sh = nil, page = nil, cells = {}, o = { 0, 0 }, s = { 0, 0 },
    sc = { 0, 0 }, cell = { 0, 0, 1, 1 }, ms = { 1, 1 }, jy = 0, jt = 0, now = 0, gs = { 13, 0.45, 1.7, 0.22 },
    draws = 0 }, M)
end

-- a type's cell in the atlas' `cells` (PLAIN for one it has none for), or false
function M:cellOf(cells, t)
  local c = self.cells[t]
  if c == nil then
    c = cells and (cells["pattern_" .. tostring(t)] or cells.pattern_PLAIN) or false
    self.cells[t] = c
  end
  return c
end

-- its clock, once a frame: `now` in seconds
function M:tick(now)
  local A = Pattern.PATTERN
  self.now = now
  if now - self.jt >= A.STEP then
    self.jt = now
    self.jy = self.jy + (math.random() * 2 - 1) * A.JITTER
  end
end

local function shader(self)
  if not self.tried then
    self.tried = true
    local ok, sh = pcall(love.graphics.newShader, SRC)
    self.sh = ok and sh or nil
    if not ok and self.log then self.log:warn("battle gimmicks: the Tera pattern's shader failed (%s)", tostring(sh)) end
  end
  return self.sh
end

local function send(self, sh, flip)
  local A, Gl, gs = Pattern.PATTERN, Pattern.GLINT, self.gs
  sh:send("maskTex", self.page)
  sh:send("maskSize", self.ms)
  sh:send("origin", self.o)
  sh:send("size", self.s)
  sh:send("flip", flip)
  sh:send("cell", self.cell)
  sh:send("scroll", self.sc)
  sh:send("k", A.K)
  sh:send("eva", A.ALPHA)
  gs[1], gs[2], gs[3], gs[4] = Gl.CELL, Gl.CHANCE, Gl.PERIOD, Gl.LIT
  sh:send("glint", self.now % 3600)
  sh:send("glintSet", gs)
end

-- the pattern over a picture just drawn by `draw` at (x, y), scaled (sx, sy) about (ox, oy): cell c
-- of `page`; unit = pixels drawn to a battle pixel
function M:over(draw, img, x, y, sx, sy, ox, oy, c, page, unit)
  local sh = shader(self)
  if not (sh and c and page) then return end
  if self.page ~= page then
    self.page = page
    self.ms[1], self.ms[2] = page:getDimensions()
  end
  local iw, ih = img:getDimensions()
  local ax, ay = math.abs(sx), math.abs(sy)
  self.o[1] = (sx >= 0 and (x - ox * sx) or (x + (iw - ox) * sx)) / unit
  self.o[2] = (sy >= 0 and (y - oy * sy) or (y + (ih - oy) * sy)) / unit
  self.s[1], self.s[2] = iw * ax / unit, ih * ay / unit
  self.cell[1], self.cell[2], self.cell[3], self.cell[4] = c.x, c.y, c.w, c.h
  -- (scrolling right: the pattern's texels further left each moment)
  self.sc[1] = (-self.now * Pattern.PATTERN.SPEED) % c.w
  self.sc[2] = self.jy % c.h
  local G = love.graphics
  local r, g, b, a = G.getColor()
  if not pcall(send, self, sh, sx < 0 and 1 or 0) then return end
  self.draws = self.draws + 1
  local sh0 = G.getShader()
  G.setShader(sh)
  G.setColor(1, 1, 1, a)
  draw(img, x, y, 0, sx, sy, ox, oy)
  G.setShader(sh0)
  G.setColor(r, g, b, a)
end

return Pattern
