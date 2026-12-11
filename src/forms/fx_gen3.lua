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

-- an effect's sound: the cue's sound effect on this game (a name the game lacks plays nothing)
local function sound(cue)
  local Fx = state.Fx
  local name = Fx and Fx.SOUNDS and Fx.SOUNDS.gen3[cue]
  local Ids, Audio = req(state.require, "src.core.game3.se_ids"), req(state.require, "src.core.game3.audio")
  local id = name and Ids and Ids[name]
  if id and Audio and Audio.playSe then pcall(Audio.playSe, id) end
end
X.sound = sound

-- Tera Shift's cues: the animation pack's recordings (Lucidious89's plugin plays Saint7 and Sword2),
-- else the cart's own sound
local TERA_SOUNDS = {
  start = { "NDX_ESS_SAINT7_V80_P100", "SE_SHINY" },
  crystal = { "NDX_ESS_SWORD1_V100_P80", "SE_ICE_CRACK" },
  burst = { "NDX_ESS_ICE8_V100_P110", "SE_ICE_BREAK" },
}
local function teraSound(cue)
  local pair = TERA_SOUNDS[cue]
  if not pair then return end
  if state.packSound then
    local ok, played = pcall(state.packSound, pair[1])
    if ok and played then return end
  end
  local Ids, Audio = req(state.require, "src.core.game3.se_ids"), req(state.require, "src.core.game3.audio")
  local id = Ids and Ids[pair[2]]
  if id and Audio and Audio.playSe then pcall(Audio.playSe, id) end
end

-- Tera Shift's pictures (assets/forms/tera.png, data/tera_fx.lua), loaded the first time one plays
local function teraArt()
  local t = state.tera
  if not (t and t.cells) then return nil end
  if t.image == nil then
    t.image = false
    local ok, im = pcall(love.graphics.newImage, tostring(state.path) .. "/assets/forms/tera.png")
    if ok and im then
      im:setFilter("linear", "linear")
      t.image = im
      t.quads = {}
      for name, c in pairs(t.cells) do
        t.quads[name] = love.graphics.newQuad(c.x, c.y, c.w, c.h, t.width, t.height)
      end
    end
  end
  return t.image and t or nil
end
-- (Essentials pixels -> battle pixels: the crystals, about 46 px across, close round a Pokemon's
-- picture as the plugin's do; at the animation pack's 0.375 they buried the field)
X.TERA_SCALE = 0.14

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
  state.path, state.packSound = opts.path, opts.packSound
  if type(opts.tera) == "table" and state.tera ~= opts.tera then state.tera = opts.tera end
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

  -- a picture of Tera Shift's, its middle `dx, dy` Essentials pixels from the battler's, at k
  local function teraCell(art, name, cx, cy, dx, dy, k, a, rot)
    local cell, q = art.cells[name], art.quads[name]
    if not (cell and q) or a <= 0 or k <= 0 then return end
    local S = X.TERA_SCALE
    local s = S * cell.scale * k
    love.graphics.setColor(1, 1, 1, a)
    love.graphics.draw(art.image, q, cx + (dx + cell.ox * k) * S, cy + (dy + cell.oy * k) * S, rot or 0, s, s,
      cell.w / 2, cell.h / 2)
  end
  local function drawTera(st, c)
    local art = teraArt()
    local L = Fx.teraLayers(st.spec, st.frame, st.layers)
    st.layers = L
    local G = love.graphics
    if art then
      teraCell(art, "icon", c.x, c.y, 0, 0, L.iconK, L.iconA)
      for i = 1, 3 do
        local k = L.crystal[i]
        if k > 0 then teraCell(art, "crystal" .. i, c.x, c.y, L.shake / X.TERA_SCALE, 0, k, 1) end
      end
      for i = 1, Fx.TERA.shards do
        local dx, dy, rot, k, a = Fx.teraShard(st.spec, st.frame, i)
        if dx then teraCell(art, "shard", c.x, c.y, dx, dy, k, a, rot) end
      end
      -- (drawn over, not added: added, the rainbow went white on a bright field)
      if L.shineA > 0 then teraCell(art, "shine", c.x, c.y, 0, 0, L.shineK, L.shineA * 0.85, L.shineRot) end
      if L.pulseA > 0 then teraCell(art, "pulse", c.x, c.y, 0, 0, L.pulseK, L.pulseA) end
    end
    if L.flash > 0 then
      G.setColor(1, 1, 1, L.flash)
      G.rectangle("fill", -64, -64, 368, 288)
    end
    G.setColor(1, 1, 1, 1)
  end

  local function draw(t)
    local st = t._ndxFx
    if not (st and hasLove) then return end
    local c = st.centre
    if not c then return end
    if st.spec.kind == "tera" then return drawTera(st, c) end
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
      if st.spec.sound and st.spec.kind ~= "tera" and not Anim._headless then pcall(sound, st.spec.sound) end
    end
    st.frame = st.frame + 1
    if st.spec.kind == "tera" and not Anim._headless then
      for _, cue in ipairs(Fx.TERA.sounds) do
        if cue[1] == st.frame then teraSound(cue[2]) end
      end
    end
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
-- Outside a battle: src/forms/scene.lua, with this game's picture, cry and hold.
local LAYER_ID = "national_dex_gen3_form_fx"
local scene

-- the layer that holds the game still: nothing to draw, every button taken. The stack updates its
-- top layer each frame: the scene checks itself there too, should the screen's drawing ever stop
-- calling it, so the game is never left held.
local Layer = { isMenu = false }
function Layer.handleInput(input) if scene then scene.input(input) end end
function Layer.draw() end
function Layer.update() if scene then scene.watchdog() end end

local function sceneHost()
  return {
    Fx = state.Fx,
    picture = function(slot, shiny)
      local Pokemon = req(state.require, "src.core.game3.pokemon")
      if not (Pokemon and Pokemon.frontPic) then return nil end
      local ok, pic = pcall(Pokemon.frontPic, slot, 0, shiny and true or false, 0, "dex")
      return ok and type(pic) == "table" and pic.image or nil
    end,
    cry = function(slot)
      local Audio = req(state.require, "src.core.game3.audio")
      if Audio and Audio.playCry then pcall(Audio.playCry, slot) end
    end,
    sound = sound,
    -- (over whatever is open, the party screen included, which stays drawn)
    hold = function()
      local Stack = req(state.require, "src.ui.game3.stack")
      if not (Stack and Stack.push) then return false end
      return (pcall(Stack.push, LAYER_ID, Layer, { hideBelow = false, drawUnder = true, isMenu = false }))
    end,
    release = function()
      local Stack = req(state.require, "src.ui.game3.stack")
      if Stack and Stack.pop then pcall(Stack.pop, LAYER_ID) end
    end,
    holds = function()
      local Stack = req(state.require, "src.ui.game3.stack")
      return Stack and Stack.has and Stack.has(LAYER_ID) and true or false
    end,
    unit = 160,
  }
end

-- Play a change from species slot `from` to `to` over the screen. opts: { shiny, cry = slot,
-- text }. -> true when it started (the cry is then the scene's to play, at the change)
function X.scene(from, to, rule, toForm, opts)
  if not scene then return false end
  return scene.play(from, to, rule, toForm, typeOf(rule, toForm), opts)
end
function X.sceneActive() return scene ~= nil and scene.active() end
-- a list to choose from over the screen (src/forms/scene.lua S.choose) -> opened
function X.choose(opts) return scene ~= nil and scene.choose(opts) end
function X.choosing() return scene ~= nil and scene.choosing() end
function X._sceneInput(input) return scene ~= nil and scene.input(input) end
-- is the game held still for it (the layer on the UI stack)?
function X.sceneHolds() return scene ~= nil and scene.holds() end

-- opts: { mod, Slot (src/hook_slot.lua), Scene (src/forms/scene.lua) }
function X.installScene(opts)
  if not (opts and opts.Slot and opts.mod and opts.Scene) then return false end
  scene = opts.Scene.new(sceneHost())
  return scene.install(opts.mod, opts.Slot)
end

X._state, X.PREFIX = state, PREFIX
return X
