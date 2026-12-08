-- The form-change effects (src/forms/fx.lua) on a Gen 3 game.
--
-- In a battle: a visual task of ours, "NdxFormFx", played as a general animation in front of the
-- change's line. src/forms/battle_gen3.lua queues one for each change it shows and puts
--     anim general "NDX_FORM_FX:<n>"   then   msg <line>
-- into the turn; a wrap of Anim.tableScript answers that name with the task's script. The task
-- poses the battler through its `present` (offset, scale, turn, opacity and the palette affine a
-- silhouette is), lets the new picture through at the effect's swap frame (the presenter's reveal,
-- with the cry) and draws the sparks. An animation the battle skips (behind a Substitute, in a
-- headless battle) leaves the line to reveal the picture, as before.
--
-- Outside a battle (an item used from the Bag, a held item given or taken): X.scene, the same
-- effect on the Pokemon's picture in the middle of the screen with the change's line under it,
-- drawn over the window from render.hud for as long as it plays (src/hook_slot.lua: no hook is
-- held otherwise). While it plays a layer of ours is on the Gen 3 UI stack and takes every
-- button: the player does not walk (no wild or trainer battle can start under it) and a message
-- underneath is not dismissed.
local X = {}

local PREFIX = "NDX_FORM_FX:"
local KEEP = { "ox", "oy", "sx", "sy", "rotation", "alpha", "palAffine" }
local state = { queue = {}, seq = 0, played = {} }

local function req(require, name)
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

-- the type a rule's "TYPE" colour means: the form's own (ARCEUS_FIRE, SILVALLY_WATER)
local function typeOf(rule, toForm)
  local id = tostring(rule and rule.form or "")
  return toForm ~= false and id:match("_([A-Z]+)$") or "NORMAL"
end
X.typeOf = typeOf

-- An effect for battler `id`, to play before its line. -> its number (the animation's name is
-- X.name(n)), or nil when effects are off
function X.queue(id, rule, toForm, cry)
  local Fx = state.Fx
  if not (Fx and state.task and id ~= nil) then return nil end
  state.seq = state.seq + 1
  state.queue[state.seq] = { id = id, spec = Fx.spec(rule, toForm, typeOf(rule, toForm)), cry = cry }
  return state.seq
end

function X.name(n) return PREFIX .. tostring(n) end
-- did effect `n` already let the new picture through (and play its cry)?
function X.played(n) return state.played[tonumber(n) or -1] == true end

local function script(name)
  return {
    { op = "createvisualtask", task = "NdxFormFx", priority = 2, args = { name } },
    { op = "waitforvisualfinish" },
    { op = "end" },
  }
end

-- opts: { require, Fx, reveal = function(battlerId, crySlot), log }
function X.install(opts)
  local require = opts.require
  state.Fx, state.reveal, state.require = opts.Fx, opts.reveal, require
  state.queue, state.played = {}, {}
  local AnimTasks = req(require, "src.core.game3.battle.anim_tasks")
  local Anim = req(require, "src.core.game3.battle.anim")
  if not (AnimTasks and Anim and type(AnimTasks.REGISTRY) == "table" and type(Anim.tableScript) == "function") then
    return false, "no animation tasks"
  end
  local Fx = opts.Fx
  local hasLove = type(love) == "table" and type(love.graphics) == "table"

  local function restore(st)
    local p = st.p
    if p then for _, k in ipairs(KEEP) do p[k] = st.keep[k] end end
  end

  local function draw(t)
    local st = t._ndxFx
    if not (st and hasLove) then return end
    local c = st.centre
    if not c then return end
    local G = love.graphics
    local col = st.spec.colour
    for i = 1, Fx.SPARKS do
      local dx, dy, size, a = Fx.spark(st.spec, st.frame, i)
      if dx then
        G.setColor(col[1], col[2], col[3], a)
        G.rectangle("fill", math.floor(c.x + dx - size / 2 + 0.5), math.floor(c.y + dy - size / 2 + 0.5), size, size)
      end
    end
    G.setColor(1, 1, 1, 1)
  end

  local function task(t, vm)
    local st = t._ndxFx
    if not st then
      local n = tonumber(tostring(t.data and t.data[0] or ""):match(":(%d+)$"))
      local entry = n and state.queue[n]
      if not entry then AnimTasks.destroy(t) return end
      state.queue[n] = nil
      local p = Anim.present(entry.id)
      if not p then AnimTasks.destroy(t) return end
      st = { n = n, id = entry.id, spec = entry.spec, cry = entry.cry, p = p, keep = {}, frame = -1, aff = {}, pose = {} }
      for _, k in ipairs(KEEP) do st.keep[k] = p[k] end
      local okC, c = pcall(Anim.coords, nil, entry.id)
      st.centre = okC and type(c) == "table" and c or nil
      t._ndxFx = st
      t.draw, t.z = draw, (Anim.Z and Anim.Z.FRONT) or 150
    end
    st.frame = st.frame + 1
    local spec, p = st.spec, st.p
    if not st.swapped and Fx.swapped(spec, st.frame) then
      st.swapped = true
      state.played[st.n] = true
      if state.reveal then pcall(state.reveal, st.id, st.cry) end
    end
    if Fx.done(spec, st.frame) then
      restore(st)
      t._ndxFx = nil
      AnimTasks.destroy(t)
      return
    end
    local q = Fx.pose(spec, st.frame, st.pose)
    local keep = st.keep
    -- (the battle scales a picture about its middle: stood back on its feet)
    p.ox = (keep.ox or 0) + q.ox
    p.oy = (keep.oy or 0) + q.oy - (q.sy - 1) * X.FEET
    p.sx, p.sy = (keep.sx or 1) * q.sx, (keep.sy or 1) * q.sy
    p.rotation = (keep.rotation or 0) + q.rot
    p.alpha = (keep.alpha or 1) * q.alpha
    if q.tint > 0 then
      local a, c = q.tint, spec.colour
      local aff = st.aff
      aff.m, aff.r, aff.g, aff.b = 1 - a, c[1] * a, c[2] * a, c[3] * a
      p.palAffine = aff
    else
      p.palAffine = keep.palAffine
    end
  end

  state.task = task
  AnimTasks.REGISTRY.NdxFormFx = task
  -- one wrap for the run (Anim is shared by the games); it asks the copy installed last
  local hub = rawget(Anim, "__ndxFormFx")
  if not hub then
    hub = { scripts = {} }
    rawset(Anim, "__ndxFormFx", hub)
    local tableScript = Anim.tableScript
    Anim.tableScript = function(kind, which, ...)
      if kind == "general" and type(which) == "string" and which:sub(1, #PREFIX) == PREFIX then
        local s = hub.scripts[which]
        if not s then
          s = script(which)
          hub.scripts[which] = s
        end
        return s, 0
      end
      return tableScript(kind, which, ...)
    end
  end
  hub.scripts = {}
  return true
end

-- how far under a picture's middle its feet are, game px (a 64 px picture box, its art standing
-- in the lower part of it)
X.FEET = 24

--------------------------------------------------------------------------------------------------
-- Outside a battle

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
local LAYER_ID = "national_dex_gen3_form_fx"
-- the outermost render.hud wrap (the highest priority runs first and so draws last, after its
-- next()): over another mod's screens too (OmniUI draws its party screen from render.hud at 0)
local SCENE_PRIORITY = 1000
local scene = { pose = {}, fonts = {} }

-- the layer that holds the game still: nothing to draw, every button taken
local Layer = { isMenu = false }
function Layer.handleInput() end
function Layer.draw() end

local function release()
  local Stack = req(state.require, "src.ui.game3.stack")
  if Stack and Stack.pop then pcall(Stack.pop, LAYER_ID) end
  scene.held = false
end

local function total(st) return LEAD + st.spec.frames + TAIL end

-- (the stack updates its top layer each frame: the scene ends here too, should the screen's
-- drawing ever stop calling it, so the game is never left held)
function Layer.update()
  local st = scene.now
  if not st or (love.timer.getTime() - st.t0) * 60 >= total(st) + 30 then
    scene.now = nil
    release()
  end
end

local function hold()
  local Stack = req(state.require, "src.ui.game3.stack")
  if not (Stack and Stack.push) then return false end
  -- (over whatever is open, the party screen included, which stays drawn)
  local ok = pcall(Stack.push, LAYER_ID, Layer, { hideBelow = false, drawUnder = true, isMenu = false })
  scene.held = ok
  return ok
end

local function fontOf(px)
  px = math.max(8, math.floor(px))
  local f = scene.fonts[px]
  if f == nil then
    local ok, made = pcall(love.graphics.newFont, px)
    f = ok and made or false
    scene.fonts[px] = f
  end
  return f or nil
end

local function picture(slot, shiny)
  local Pokemon = req(state.require, "src.core.game3.pokemon")
  if not (Pokemon and Pokemon.frontPic) then return nil end
  local ok, pic = pcall(Pokemon.frontPic, slot, 0, shiny and true or false, 0, "dex")
  return ok and type(pic) == "table" and pic.image or nil
end

local function drawScene()
  local st = scene.now
  if not st then return false end
  local G, Fx = love.graphics, state.Fx
  local frame = math.floor((love.timer.getTime() - st.t0) * 60)
  local total = total(st)
  if frame >= total then
    scene.now = nil
    release()
    return false
  end
  local f = frame - LEAD
  if not st.swapped and Fx.swapped(st.spec, f) then
    st.swapped = true
    local Audio = st.cry and req(state.require, "src.core.game3.audio")
    if Audio and Audio.playCry then pcall(Audio.playCry, st.cry) end
  end
  local img = st.swapped and st.to or st.from
  local w, h = G.getDimensions()
  local K = math.max(1, math.floor(h / 160)) * 1.5
  local env = math.min(1, frame / FADE, (total - frame) / FADE)
  local q = Fx.pose(st.spec, f, scene.pose)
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
    if scene.shader == nil then
      local okS, sh = pcall(G.newShader, SHADER)
      scene.shader = okS and sh or false
    end
    if scene.shader and q.tint > 0 then
      scene.shader:send("tintc", col)
      scene.shader:send("amt", q.tint)
      G.setShader(scene.shader)
    end
    G.setColor(1, 1, 1, q.alpha * env)
    G.draw(img, cx + q.ox * K, feet + q.oy * K, q.rot, K * q.sx * 64 / iw, K * q.sy * 64 / ih, iw / 2, ih)
    G.setShader()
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
    local unit = math.max(1, math.floor(h / 160))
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

-- Play a change from species slot `from` to `to` over the screen. opts: { shiny, cry = slot }.
-- -> true when it started (the cry is then the scene's to play, at the change)
function X.scene(from, to, rule, toForm, opts)
  local Fx, slot = state.Fx, scene.slot
  if not (Fx and slot and type(love) == "table" and love.graphics and love.timer) then return false end
  opts = opts or {}
  local a, b = picture(from, opts.shiny), picture(to, opts.shiny)
  if not (a or b) then return false end
  local spec = Fx.spec(rule, toForm, typeOf(rule, toForm))
  local restFrom, restTo = Fx.rest(spec)
  -- (a glow's new picture comes out at the size the old one swelled to)
  if spec.kind == "glow" and spec.grow ~= 0 then spec.newStart = (1 + 0.28 * spec.grow) * restFrom / restTo end
  local text = type(opts.text) == "string" and opts.text:gsub("%s+", " ") or nil
  scene.now = { from = a or b, to = b or a, spec = spec, restFrom = restFrom, restTo = restTo,
    cry = opts.cry, text = text, t0 = love.timer.getTime() }
  slot:on()
  hold()
  return true
end

function X.sceneActive() return scene.now ~= nil end
-- is the game held still for it (the layer on the UI stack)?
function X.sceneHolds()
  local Stack = req(state.require, "src.ui.game3.stack")
  return Stack and Stack.has and Stack.has(LAYER_ID) and true or false
end

-- opts: { mod, Slot (src/hook_slot.lua) }
function X.installScene(opts)
  if not (opts and opts.Slot and opts.mod) then return false end
  scene.slot = opts.Slot.new(opts.mod, "render.hud", function(nxt, ...)
    local a, b, c = nxt(...)
    local ok, live = pcall(drawScene)
    if not ok then
      scene.now = nil
      release()
      pcall(love.graphics.pop)
    end
    -- (let go once it is over, after next() has returned: src/hook_slot.lua)
    if not (ok and live) then scene.slot:off() end
    return a, b, c
  end, SCENE_PRIORITY)
  return true
end

X._state, X._scene, X.PREFIX = state, scene, PREFIX
return X
