-- The form-change effects (src/forms/fx.lua) on Red / Blue / Yellow and Gold / Silver / Crystal.
--
-- The Game Boy battles draw a picture with their own palettes, so a picture is not recoloured
-- into a silhouette as on Gen 3: the effect's motion (offset, scale, turn, opacity) is a
-- transform round the picture's own draw, and its `tint` is a ball of the effect's light drawn
-- over the picture, as wide as the picture, that swells and fades with it. The sparks are the
-- same. (Transforms and plain shapes are also what a sprite mod's own pictures go through.)
--
--   Red   src/forms/battle_red.lua queues, in the turn's rows: start, a wait to the swap frame,
--         the picture swap, a wait to the end, stop, then the line. X.start(battle, battler,
--         spec) / X.stop(battler); BattleState:drawBattlerPic is wrapped.
--   Gold  src/forms/battle_gold.lua emits an event of its own in front of the `transform` event,
--         carrying a move animation that is only a wait to the swap frame ("ndx:form:<kind>", a
--         battle_anims script; `animParam` is the effect's number). The screen starts that
--         script when it reads the event (BattleState:startAnim, wrapped: the effect starts
--         there), the picture changes when it reads the `transform` event after it, and the
--         effect's second half plays under the change's line. BattleState:drawPic is wrapped.
--         With BATTLE SCENE off the screen plays no move animation: no effect, the picture
--         changes with its line as before.
-- One set of wraps for the run (the battle screens' classes are shared by every load); each asks
-- the copy installed last.
--
-- Outside a battle: X.scene (src/forms/scene.lua) with the game's picture, cry and a layer on
-- the game's state stack that holds the game still.
local X = {}

local state = { fx = setmetatable({}, { __mode = "k" }), pending = {}, seq = 0 }
local SCRIPT = "ndx:form:"
local MOVE = "NDX_FORM_"
-- where each side's picture stands on Gold's screen (its middle), and how big it is
local GOLD = { player = { 40, 72, 48 }, enemy = { 124, 28, 56 } }

local function req(name)
  local ok, m = pcall(state.require, name)
  return ok and type(m) == "table" and m or nil
end

local function now() return love.timer.getTime() end

local function typeOf(rule, toForm)
  local id = tostring(rule and rule.form or "")
  return toForm ~= false and id:match("_([A-Z]+)$") or "NORMAL"
end
X.typeOf = typeOf

-- an effect's sound: the cue's sound on this engine
local function sound(cue)
  local Fx = state.Fx
  local name = Fx and Fx.SOUNDS and Fx.SOUNDS[state.gen == 1 and "gen1" or "gen2"][cue]
  local g = state.game and state.game()
  local Sound = req("src.core.Sound")
  if name and g and g.data and Sound and Sound.play then pcall(Sound.play, g.data, name) end
end
X.sound = sound

-- Tera Shift's cues: the animation pack's recordings (Lucidious89's plugin plays Saint7 and
-- Sword2), else the game's own sound for the jewel
local TERA_SOUNDS = { start = "NDX_ESS_SAINT7_V80_P100", crystal = "NDX_ESS_SWORD1_V100_P80",
  burst = "NDX_ESS_ICE8_V100_P110" }
local function teraSound(cue)
  if state.packSound and TERA_SOUNDS[cue] then
    local ok, played = pcall(state.packSound, TERA_SOUNDS[cue])
    if ok and played then return end
  end
  if cue == "start" then pcall(sound, "tera") end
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
-- (Essentials pixels -> Game Boy pixels: Gen 3's 0.14 for its 64 px pictures, for 56 px ones)
X.TERA_SCALE = 0.1225

-- one of Tera Shift's pictures, S: its scale, (mx, my): the picture's middle (no closure a frame)
local CRYSTALS = { "crystal1", "crystal2", "crystal3" }
local function cell(art, S, mx, my, name, dx, dy, ck, a, rot)
  local c, q = art.cells[name], art.quads[name]
  if not (c and q) or a <= 0 or ck <= 0 then return end
  local sc = S * c.scale * ck
  local G = love.graphics
  G.setColor(1, 1, 1, a)
  G.draw(art.image, q, mx + (dx + c.ox * ck) * S, my + (dy + c.oy * ck) * S, rot or 0, sc, sc, c.w / 2, c.h / 2)
end

-- Tera Shift's layers round the picture's middle (mx, my), k: the picture's size over 56 px
local function drawTera(e, f, mx, my, k)
  local Fx, G = state.Fx, love.graphics
  local L = Fx.teraLayers(e.spec, f, e.layers)
  e.layers = L
  local art = teraArt()
  if art then
    local S = X.TERA_SCALE * k
    cell(art, S, mx, my, "icon", 0, 0, L.iconK, L.iconA)
    for i = 1, 3 do
      if L.crystal[i] > 0 then cell(art, S, mx, my, CRYSTALS[i], L.shake / X.TERA_SCALE, 0, L.crystal[i], 1) end
    end
    for i = 1, Fx.TERA.shards do
      local dx, dy, rot, sk, a = Fx.teraShard(e.spec, f, i)
      if dx then cell(art, S, mx, my, "shard", dx, dy, sk, a, rot) end
    end
    if L.shineA > 0 then cell(art, S, mx, my, "shine", 0, 0, L.shineK, L.shineA * 0.85, L.shineRot) end
    if L.pulseA > 0 then cell(art, S, mx, my, "pulse", 0, 0, L.pulseK, L.pulseA) end
  end
  if L.flash > 0 then
    G.setColor(1, 1, 1, L.flash)
    G.rectangle("fill", -512, -512, 1536, 1536)
  end
end

function X.spec(rule, toForm)
  local Fx = state.Fx
  return Fx and Fx.spec(rule, toForm, typeOf(rule, toForm)) or nil
end

-- ---- Red: by battler
function X.start(key, spec)
  if not (spec and type(love) == "table" and love.timer) then return false end
  state.fx[key] = { spec = spec, t0 = now(), pose = {} }
  if spec.sound and spec.kind ~= "tera" then pcall(sound, spec.sound) end
  return true
end
function X.stop(key) state.fx[key] = nil end
function X.running(key) return state.fx[key] ~= nil end

-- ---- Gold: queued by number until the screen starts its script
function X.queue(mon, side, spec)
  if not spec then return nil end
  state.seq = state.seq % 250 + 1
  state.pending[state.seq] = { mon = mon, side = side, spec = spec }
  return state.seq, MOVE .. spec.kind:upper()
end

-- the picture's pose and its light, round draw(...) (the game's own draw of the picture and its
-- arguments: handed over, so no closure is made each frame).
-- cx, fy: the picture's middle and feet; w, h: its size, game px
local function posed(e, cx, fy, w, h, canFade, draw, ...)
  local G, Fx = love.graphics, state.Fx
  local f = math.floor((now() - e.t0) * 60)
  if f >= e.spec.frames then
    e.over = true
    return draw(...)
  end
  local tera = e.spec.kind == "tera"
  if tera then
    -- (its sounds on their frames, once each)
    local last = e.lastFrame or -1
    for _, cue in ipairs(Fx.TERA.sounds) do
      if cue[1] > last and cue[1] <= f then teraSound(cue[2]) end
    end
    e.lastFrame = f
  end
  local q = Fx.pose(e.spec, f, e.pose)
  local hidden = q.alpha < (canFade and 0.02 or 0.5)
  G.push()
  G.translate(cx + q.ox, fy + q.oy)
  G.rotate(q.rot)
  G.scale(q.sx, q.sy)
  G.translate(-cx, -fy)
  local ok, err = true, nil
  if not hidden then
    if canFade then G.setColor(1, 1, 1, q.alpha) end
    ok, err = pcall(draw, ...)
  end
  G.pop()
  local col = e.spec.colour
  local mx, my = cx + q.ox, fy + q.oy - h * q.sy / 2
  if q.tint > 0 then
    -- the light: the effect's colour, a paler heart
    local rx, ry = w * 0.52 * q.sx, h * 0.52 * q.sy
    G.setColor(col[1], col[2], col[3], 0.90 * q.tint)
    G.ellipse("fill", mx, my, rx, ry)
    G.setColor(1, 1, 1, 0.55 * q.tint)
    G.ellipse("fill", mx, my, rx * 0.6, ry * 0.6)
  end
  for i = 1, Fx.SPARKS do
    local dx, dy, size, a = Fx.spark(e.spec, f, i)
    if dx then
      G.setColor(col[1], col[2], col[3], a)
      G.rectangle("fill", math.floor(mx + dx * 0.8 - size / 2 + 0.5), math.floor(my + dy * 0.8 - size / 2 + 0.5), size, size)
    end
  end
  if tera then pcall(drawTera, e, f, mx, my, w / 56) end
  G.setColor(1, 1, 1, 1)
  if not ok then error(err, 0) end
end

local function installRed()
  local BS = req("src.battle.BattleState")
  if not (BS and type(BS.drawBattlerPic) == "function") then return false end
  local hub = rawget(BS, "__ndxFormFx")
  if not hub then
    hub = {}
    rawset(BS, "__ndxFormFx", hub)
    local drawBattlerPic = BS.drawBattlerPic
    BS.drawBattlerPic = function(self, battler, x, y, scale, shakeX, shakeY, ...)
      local e = hub.fx and battler and hub.fx[battler]
      if not e or e.over then return drawBattlerPic(self, battler, x, y, scale, shakeX, shakeY, ...) end
      local s = scale or 1
      local img = type(self.picImage) == "function" and battler.sprite and self:picImage(battler.sprite)
      local w, h = 56 * s, 56 * s
      if img then w, h = img:getWidth() * s, img:getHeight() * s end
      return hub.posed(e, x + w / 2, y + h, w, h, true, drawBattlerPic, self, battler, x, y, scale, shakeX, shakeY, ...)
    end
  end
  hub.fx, hub.posed = state.fx, posed
  return true
end

local function installGold(mod)
  local BS = req("src.ui.gen2.BattleState")
  if not (BS and type(BS.drawPic) == "function" and type(BS.startAnim) == "function") then return false end
  -- the waits: one script a kind, as long as the kind takes to its swap
  local anims = mod.content and mod.content.battle_anims
  local Fx = state.Fx
  local scripts, moves = {}, {}
  for kind, k in pairs(Fx.KINDS) do
    local key = SCRIPT .. kind
    scripts[key] = { { "wait", math.max(1, math.floor(k.frames * k.swap + 0.5) - 1) }, { "ret" } }
    moves[MOVE .. kind:upper()] = key
  end
  local ok = anims and pcall(anims.patch, anims, "scripts", scripts) and pcall(anims.patch, anims, "moves", moves)
  if not ok then return false, "no battle_anims registry" end
  state.gold = true
  local hub = rawget(BS, "__ndxFormFx")
  if not hub then
    hub = {}
    rawset(BS, "__ndxFormFx", hub)
    local startAnim, drawPic = BS.startAnim, BS.drawPic
    BS.startAnim = function(self, key, opts, ...)
      local r = startAnim(self, key, opts, ...)
      if r and type(key) == "string" and key:sub(1, #SCRIPT) == SCRIPT and hub.begin then
        pcall(hub.begin, self, opts)
      end
      return r
    end
    BS.drawPic = function(self, mon, back, ...)
      local e = hub.fx and hub.fx[self]
      e = e and e[back and "player" or "enemy"]
      if not e or e.over or self.liftedPass then return drawPic(self, mon, back, ...) end
      local c = GOLD[back and "player" or "enemy"]
      return hub.posed(e, c[1], c[2] + c[3] / 2, c[3], c[3], false, drawPic, self, mon, back, ...)
    end
  end
  hub.fx, hub.posed = state.fx, posed
  -- the screen starts the wait: the effect of that number starts with it, on its side
  hub.begin = function(screen, opts)
    local n = tonumber(type(opts) == "table" and opts.param)
    local p = n and state.pending[n]
    if not p then return end
    state.pending[n] = nil
    local sides = state.fx[screen]
    if not sides then sides = {}; state.fx[screen] = sides end
    sides[p.side] = { spec = p.spec, t0 = now(), pose = {} }
    if p.spec.sound and p.spec.kind ~= "tera" then pcall(sound, p.spec.sound) end
  end
  return true
end

-- opts: { mod, require, Fx, generation, log, game = function() -> the game, path (the mod's
-- folder), tera (data/tera_fx.lua), packSound = function(id) -> played (the animation pack's) }
function X.install(opts)
  state.require, state.Fx, state.gen = opts.require, opts.Fx, opts.generation
  state.path, state.packSound = opts.path, opts.packSound
  if type(opts.tera) == "table" and state.tera ~= opts.tera then state.tera = opts.tera end
  state.game = opts.game or state.game
  if not (type(love) == "table" and love.graphics and love.timer) then return false, "no screen" end
  local ok, done, why
  if opts.generation == 1 then ok, done, why = pcall(installRed)
  else ok, done, why = pcall(installGold, opts.mod) end
  state.battle = ok and done == true
  if not state.battle and opts.log then
    opts.log:warn("form changes play no effect in battle: %s", tostring(ok and why or done))
  end
  if opts.mod and opts.mod.events then
    opts.mod.events:on("battle.ended", function() state.pending = {} end)
  end
  return state.battle
end
function X.inBattle() return state.battle == true end

--------------------------------------------------------------------------------------------------
-- Outside a battle
local scene
local layer = {}
function layer.update()
  if not scene then return end
  -- (a list to choose from takes the buttons; a scene only needs its watchdog)
  if scene.choosing() then
    local g = state.game and state.game()
    scene.input(g and g.input)
  else
    scene.watchdog()
  end
end
function layer.draw() end

-- opts: { mod, Slot, Scene, game = function() -> the game }
function X.installScene(opts)
  if not (opts and opts.Slot and opts.Scene and opts.mod and state.Fx) then return false end
  local game = opts.game
  state.game = game
  local mod = opts.mod
  local pics = {}
  -- a sprite mod's own art for a species (the new species' file is one placeholder: a sprite
  -- mod puts its art in as the game draws): the `frontArt(mon)` export g9-battle-sprites and
  -- g9-battle-sprites-gen3 both give
  local function packArt(id, mon)
    if not (mod and mod.find) then return nil end
    for _, name in ipairs({ "g9-battle-sprites-gen3", "g9-battle-sprites" }) do
      local okF, found = pcall(mod.find, name)
      local ex = okF and type(found) == "table" and type(found.exports) == "table" and found.exports or nil
      if ex and type(ex.frontArt) == "function" then
        local stub = setmetatable({ species = id }, { __index = type(mon) == "table" and mon or nil })
        local okA, img = pcall(ex.frontArt, stub)
        if okA and img then return img end
      end
    end
    return nil
  end
  scene = opts.Scene.new({
    Fx = state.Fx,
    unit = 144,
    picture = function(id, _, mon)
      local art = packArt(id, mon)
      if art then return art end
      local p = pics[id]
      if p == nil then
        p = false
        local g = game()
        local Sprites = req("src.pokemon.Sprites")
        if Sprites and g and g.data then
          local okP, path = pcall(Sprites.path, g.data, id, "front", { kind = "dex" })
          local okI, img = false, nil
          if okP and path then okI, img = pcall(love.graphics.newImage, path) end
          if okI and img then
            pcall(img.setFilter, img, "nearest", "nearest")
            p = img
          end
        end
        pics[id] = p
      end
      return p or nil
    end,
    cry = function(id)
      local g, Sound = game(), req("src.core.Sound")
      if g and Sound and Sound.playCry then pcall(Sound.playCry, g.data, id) end
    end,
    sound = sound,
    -- a state of ours on top of the game's stack: the states under it are drawn and not run
    hold = function()
      local g = game()
      if not (g and g.stack and g.stack.push) then return false end
      state.held = g.stack
      return (pcall(g.stack.push, g.stack, layer))
    end,
    release = function()
      local stack = state.held
      state.held = nil
      if stack and stack.top and stack:top() == layer then pcall(stack.pop, stack) end
    end,
    holds = function()
      local stack = state.held
      return stack ~= nil and stack.top ~= nil and stack:top() == layer
    end,
  })
  return scene.install(opts.mod, opts.Slot)
end

function X.scene(from, to, rule, toForm, opts)
  if not scene then return false end
  return scene.play(from, to, rule, toForm, typeOf(rule, toForm), opts)
end
function X.sceneActive() return scene ~= nil and scene.active() end
function X.choose(opts) return scene ~= nil and scene.choose(opts) end
function X.choosing() return scene ~= nil and scene.choosing() end
function X._sceneInput(input) return scene ~= nil and scene.input(input) end
function X.sceneHolds() return scene ~= nil and scene.holds() end

X._state, X.SCRIPT, X.MOVE = state, SCRIPT, MOVE
return X
