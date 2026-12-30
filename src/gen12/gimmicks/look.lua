-- How Mega Evolution, Ultra Burst, Primal Reversion, Z-Moves and Terastallizing look on Red to
-- Crystal (option gimmick_look):
--   "cutin"   the Deluxe Battle Kit's scene over the window (src/gimmicks/scene.lua, the same as
--             Gen 3's), the battle held while it plays: Red by a `ui` row in the turn's rows (the
--             queue waits while a state is above the battle), Gold by an event of ours the screen
--             reads in its turn (a wrap of BattleState:advanceQueue: a state above the screen, the
--             queue read on once it goes)
--   "inplace" the form effects of src/forms/fx_gb.lua on the battler: with a form change, handed
--             to the form presenter (the picture changes on the effect's swap frame); without one
--             (a Z-Move, a Tera Type with no form), on its own in the turn's rows / events
--
--   local L = Look.new(opts)  opts: { mod, generation, require, Scene, Scenes, Timeline, Slot,
--                                     fx = data/gimmick_fx.lua, data = data/gimmicks.lua,
--                                     formsFx = fn -> src/forms/fx_gb.lua, Ess = src/ess_core.lua,
--                                     KEY = src/gimmicks/core.lua's KEY (each kind's key item),
--                                     look = fn -> "cutin" | "inplace", game = fn -> the game, log }
--   L.install()               the scene's hook slot and Gold's wrap (once a run: a hub)
--   L.play(A, b, kind, info)  -> the effect's rule for the form presenter (in place, a form change),
--                             false (the cut-in plays: the presenter shows no effect of its own),
--                             or nil
--      kind: "mega" | "ultra" | "primal" | "z" | "tera"; info: { form, item, primal, type, zmove }
local Look = {}

local EVENT = "ndx_gimmick_scene"
-- the in-place effects (src/forms/fx.lua kinds); "_TYPE" forms take the type's colour
local FX = {
  mega = { "fuse", colour = { 0.86, 0.62, 1.00 }, grow = 1, sparks = "both" },
  ultra = { "bloom", colour = { 1.00, 0.96, 0.62 }, grow = 1 },
  GROUDON = { "rage", colour = { 1.00, 0.42, 0.18 }, grow = 1 },
  KYOGRE = { "rage", colour = { 0.30, 0.60, 1.00 }, grow = 1 },
  z = { "pulse", colour = "TYPE", sparks = "out" },
  tera = { "tera", colour = "TYPE" },
}
local SCENE = { mega = "mega", ultra = "ultra", primal = "primal", z = "zmove", tera = "tera" }

function Look.new(opts)
  local L = {}
  local gen = opts.generation
  local Ess = opts.Ess
  local scene = nil
  local pics, trainers = {}, setmetatable({}, { __mode = "k" })
  local soundState = { data = { soundFile = opts.fx and opts.fx.soundFile, sounds = opts.fx and opts.fx.sounds },
    sources = {}, mod = opts.mod, root = opts.mod and opts.mod.path, log = opts.log }

  local function req(name)
    local ok, m = pcall(opts.require, name)
    return ok and type(m) == "table" and m or nil
  end
  local function game() return opts.game and opts.game() or nil end

  -- ---------------------------------------------------------------- the scene's host
  local function image(file)
    local ok, img = pcall(love.graphics.newImage, opts.mod.path .. "/" .. tostring(file))
    return ok and img or nil
  end
  -- a sprite mod's own picture (the `frontArt` export of the WoobleSprite packs), else the game's
  local function packArt(id, mon)
    local mod = opts.mod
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
  local function picture(id, mon)
    if not id then return nil end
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
  end
  -- the trainer's picture, 64 px as Gen 3's (the scene draws it 2.5x): the player's back picture,
  -- or for a foe's change its trainer's front picture (Red `trainerPic`, Gold `enemyTrainerImage`);
  -- made once a picture
  local function trainerImage(spec)
    local src = spec.screen
    if gen == 1 then
      local pic = src and (spec.opposes and src.trainerPic or src.playerBackPic)
      if pic and type(src.picImage) == "function" then
        local ok, im = pcall(src.picImage, src, pic)
        return ok and im or nil
      end
      return nil
    end
    return src and (spec.opposes and src.enemyTrainerImage or src.playerBackImage) or nil
  end
  L.trainerImage = trainerImage
  local function trainer(spec)
    local img = trainerImage(spec)
    if not (img and img.getDimensions) then return nil end
    local made = trainers[img]
    if made == nil then
      made = false
      local w, h = img:getDimensions()
      local G = love.graphics
      local okC, canvas = pcall(G.newCanvas, 64, 64, { dpiscale = 1 })
      if okC and canvas then
        pcall(img.setFilter, img, "nearest", "nearest")
        local k = 64 / math.max(w, h)
        G.push("all")
        G.setCanvas(canvas)
        G.clear(0, 0, 0, 0)
        G.origin()
        G.setColor(1, 1, 1, 1)
        G.draw(img, (64 - w * k) / 2, 64 - h * k, 0, k, k)
        G.pop()
        canvas:setFilter("nearest", "nearest")
        made = { img = canvas, w = 64, h = 64, facing = not spec.opposes }
      end
      trainers[img] = made
    end
    return made or nil
  end
  local function level()
    local g = game()
    local o = g and (gen == 1 and g.save and g.save.options or g.options)
    return math.max(0, math.min(7, tonumber(o and o.sfxVol) or 7)) / 7
  end

  -- ---------------------------------------------------------------- holding the battle
  -- a state above the battle for as long as the scene plays (the states under it are drawn, not
  -- run); Gold's screen is told to read on once it goes. Made once a scene.
  local function layer(handle, g, screen)
    local st = {}
    local function finish()
      local stack = g and g.stack
      if stack and stack.top and stack:top() == st then pcall(stack.pop, stack) end
      if screen and type(screen.advanceQueue) == "function" then screen:advanceQueue() end
    end
    st.update = function()
      if scene and scene.watchdog then scene.watchdog() end
      if not handle or handle.done then finish() end
    end
    st.draw = function() end
    return st
  end
  local function start(spec, g, screen)
    local okP, handle = pcall(scene.play, spec)
    if not (okP and handle) then
      if not okP and opts.log then opts.log:warn("battle gimmick scene: %s", tostring(handle)) end
      return nil
    end
    return layer(handle, g, screen)
  end

  -- a row right after the one running (as the form presenter places its own), at the end while
  -- the turn's rows are not queued yet
  local function insert(battle, row)
    if battle.nextInsert == nil then
      table.insert(battle.queue, row)
      return
    end
    battle.nextInsert = battle.nextInsert + 1
    table.insert(battle.queue, battle.nextInsert, row)
  end

  -- ---------------------------------------------------------------- the look
  local function fxRule(kind, info)
    local base = kind == "primal" and FX[tostring(info.primal or "")] or FX[kind]
    if not base then return nil end
    local t = tostring(info.type or "NORMAL")
    return { form = (kind == "z" or kind == "tera") and ("NDX_" .. t) or tostring(info.form or ""), fx = base }
  end

  -- an effect with no form change to carry it: on its own
  local function alone(A, b, rule)
    local X = opts.formsFx and opts.formsFx()
    if not (X and X.inBattle and X.inBattle()) then return end
    local spec = X.spec(rule, true)
    if not spec then return end
    local battle = A.battle
    if gen == 1 then
      if type(battle.queue) ~= "table" then return end
      insert(battle, { fn = function() X.start(b, spec) end })
      insert(battle, { wait = spec.frames })
      insert(battle, { fn = function() X.stop(b) end })
    else
      local n, move = X.queue(b, battle:sideOf(b), spec)
      if n then battle:emit({ kind = "ndx_form_fx", side = battle:sideOf(b), mon = b, moveAnim = move, animParam = n }) end
    end
  end

  local function shownSpecies(b)
    if gen == 1 then return b.__ndxFormId or (b.mon and b.mon.species) end
    return b.species
  end

  -- the cut-in's spec for battler b's change (a foe's is drawn from its side, with its trainer:
  -- WoobleSpawns' bosses)
  function L.specFor(A, b, kind, info)
    info = info or {}
    local battle = A and A.battle
    local mon = gen == 1 and b.mon or b
    local old = shownSpecies(b)
    local okS, sideName = pcall(A.sideName, A, b)
    local foe = okS and sideName ~= nil and sideName ~= "player"
    local okW, wild = pcall(A.isWild, A)
    return { kind = SCENE[kind], old = old, new = info.form or old, mon = mon, opposes = foe,
      wild = foe and okW and wild == true, item = info.item,
      ring = opts.KEY and opts.KEY[kind] or nil, primal = info.primal,
      type = info.type, zmove = info.zmove, screen = gen == 1 and battle or nil }
  end

  function L.play(A, b, kind, info)
    info = info or {}
    local battle = A and A.battle
    if not (battle and b) then return nil end
    local look = opts.look and opts.look() or "cutin"
    local headless = not (type(love) == "table" and love.graphics and love.timer)
    if look ~= "inplace" and scene and not headless then
      local spec = L.specFor(A, b, kind, info)
      if gen == 1 then
        if type(battle.queue) ~= "table" then return nil end
        insert(battle, { ui = function()
          local st = start(spec, battle.game, nil)
          if st then return st end
          -- (no scene: a state that goes at once)
          return layer(nil, battle.game, nil)
        end })
      else
        battle:emit({ kind = EVENT, spec = spec })
      end
      return false
    end
    local rule = fxRule(kind, info)
    if not rule then return nil end
    if info.form then return rule end
    alone(A, b, rule)
    return nil
  end

  -- ---------------------------------------------------------------- install
  function L.install()
    local Slot = opts.Slot
    if opts.Scene and opts.Scenes and opts.Timeline and Slot and type(love) == "table" and love.graphics then
      local items = {}
      for _, it in ipairs(opts.data and opts.data.items or {}) do items[it.id] = it.icon end
      if opts.keys and opts.keys.setRequire then opts.keys.setRequire(opts.require) end
      scene = opts.Scene.new({
        fx = opts.fx or {}, items = items, image = image, keys = opts.keys, pattern = opts.pattern,
        -- (the Game Boy's battle has no ground: its pale screen)
        backdrop = function()
          local G = love.graphics
          local r, g, bl, a = G.getColor()
          G.setColor(0.94 * r, 0.95 * g, 0.88 * bl, a)
          G.rectangle("fill", 0, 0, 240, 160)
          G.setColor(0.80 * r, 0.84 * g, 0.74 * bl, a)
          G.rectangle("fill", 0, 104, 240, 56)
          G.setColor(r, g, bl, a)
        end,
        base = function() return nil end,
        trainer = trainer,
        picture = function(id, mon) return picture(id, mon) end,
        sound = function(id)
          if not Ess then return false end
          local okR, Sound = pcall(opts.require, "src.core.Sound")
          local rate = okR and type(Sound) == "table" and Sound.rate and tonumber(Sound.rate()) or 1
          return Ess.playSound(soundState, id, level(), rate, false)
        end,
        cry = function(id)
          local g, Sound = game(), req("src.core.Sound")
          if g and Sound and Sound.playCry then pcall(Sound.playCry, g.data, id) end
        end,
      }, opts.Scenes, opts.Timeline)
      scene.install(opts.mod, Slot)
    end
    -- the sounds go with the battle (the next one decodes them again)
    if Ess and opts.mod and opts.mod.events then
      opts.mod.events:on("battle.ended", function() pcall(Ess.dropSounds, soundState) end)
    end
    if gen == 2 then
      local BS = req("src.ui.gen2.BattleState")
      if BS and type(BS.advanceQueue) == "function" then
        local hub = rawget(BS, "__ndxGimmickScene")
        if not hub then
          hub = {}
          rawset(BS, "__ndxGimmickScene", hub)
          local advanceQueue = BS.advanceQueue
          BS.advanceQueue = function(self, ...)
            local q = rawget(self, "queue")
            local ev = type(q) == "table" and q[1]
            if type(ev) == "table" and ev.kind == EVENT then
              table.remove(q, 1)
              local st = hub.start and hub.start(self, ev)
              if st then
                local stack = self.game and self.game.stack
                if stack and pcall(stack.push, stack, st) then return end
              end
              return self:advanceQueue(...)
            end
            return advanceQueue(self, ...)
          end
        end
        hub.start = function(screen, ev)
          if not (scene and ev.spec) then return nil end
          ev.spec.screen = screen
          return start(ev.spec, screen.game, screen)
        end
      end
    end
    return scene ~= nil
  end

  L._scene = function() return scene end
  L.FX, L.EVENT = FX, EVENT
  return L
end

return Look
