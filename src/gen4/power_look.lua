-- What a change of src/gen4/gimmicks.lua looks like on the DS games: the button in the moves menu (the other
-- games' own, src/gimmicks/gen3_ui.lua) and the cut-in scenes (src/gimmicks/scene.lua) over the window, the
-- battle held while one plays.
local PowerLook = {}

local SCENE = { mega = "mega", primal = "primal", ultra = "ultra", z = "zmove" }

-- opts: mod, read(path), game, require (another than this file's), look() -> "cutin" | "inplace", picture(species number, mon) -> image,
-- trainer(foe's trainer) -> image or nil, ground() (draws the battle's ground 256 wide and 192 high, or nil), keys (the
-- key each kind needs: Core.KEY), scale (of the picture the menu is on, where it isn't twice
-- the DS's own), data (data/gimmicks.lua). Returns the look and a function that ends it.
function PowerLook.new(opts)
  local L = {}
  local mod, read, game = opts.mod, opts.read, opts.game
  local fx, Ess = read("data/gimmick_fx.lua"), read("src/ess_core.lua")
  local keys = read("src/gimmicks/keycaps.lua")
  local ui = read("src/gimmicks/gen3_ui.lua")
  local scene
  local function image(file)
    local ok, picture = pcall(love.graphics.newImage, mod.path .. "/" .. tostring(file))
    return ok and picture or nil
  end
  keys.setRequire(opts.require or require)
  keys.setInput(game.input)
  -- the button's module draws with what its own game hands it
  local own = ui._state
  own.fx, own.image, own.keys, own.pages = fx, image, keys, {}
  own.G = { TERA_ROW = {}, heldOf = function() end, markOf = function(mark) return mark.kind, mark.what end }

  -- ------- the button
  -- spot: { x, y, h, cycle } of the button in the moves menu, in the DS's own pixels; CYCLE ends at `cycle`.
  -- Drawn at twice their number. `at` gets where both went.
  local at = { x = 0, y = 0, w = 0, h = 0, cx = 0, cy = 0, cw = 0, ch = 0 }
  function L.button(kind, on, more, spot, tera)
    local g = love.graphics
    g.push("all")
    if opts.scale then g.scale(opts.scale) else g.origin() end
    ui.paintButton(g, kind, on, tera, 2 * spot.x, 2 * spot.y, 2 * spot.h, at, more, spot.cycle and 2 * spot.cycle)
    g.pop()
  end
  -- What somebody has become, on its HP box: size pixels wide and high at (x, y).
  local mark = {}
  function L.mark(kind, what, x, y, size)
    mark.kind, mark.what = kind, what
    ui.drawMark(mark, x, y, size)
  end
  -- what is under a tap, in the DS's own pixels: "toggle", "cycle" or nil
  function L.hit(x, y)
    x, y = 2 * x, 2 * y
    if at.w > 0 and x >= at.x and y >= at.y and x < at.x + at.w and y < at.y + at.h then return "toggle" end
    if at.cw > 0 and x >= at.cx and y >= at.cy and x < at.cx + at.cw and y < at.cy + at.ch then return "cycle" end
  end

  -- ------- the scenes
  local sounds = { data = { soundFile = fx.soundFile, sounds = fx.sounds }, sources = {}, mod = mod, root = mod.path,
    log = mod.log }
  local host = { fx = fx, items = {}, image = image, keys = keys, pattern = read("src/gimmicks/pattern.lua"),
    base = function() return nil end,
    -- the scene's own is 240 wide
    backdrop = function()
      local g = love.graphics
      g.push()
      g.scale(240 / 256)
      local ok, drawn = pcall(opts.ground)
      g.pop()
      if ok and drawn then return end
      local r, gr, b, a = g.getColor()
      g.setColor(0.55 * r, 0.72 * gr, 0.86 * b, a)
      g.rectangle("fill", 0, 0, 240, 60)
      g.setColor(0.52 * r, 0.70 * gr, 0.44 * b, a)
      g.rectangle("fill", 0, 60, 240, 100)
      g.setColor(r, gr, b, a)
    end,
    trainer = function(spec)
      local picture = spec.trainer and opts.trainer(spec.trainer)
      return picture and { img = picture, w = picture:getWidth(), h = picture:getHeight() } or nil
    end,
    picture = function(number, mon) return opts.picture(number, mon) end,
    sound = function(id)
      local gain = game.audio and tonumber(game.audio.sfxGain) or 0
      return gain > 0 and Ess.playSound(sounds, id, gain, 1, false)
    end,
    cry = function(number) if game.audio then game.audio:cry(number) end end }
  for _, item in ipairs(opts.data.items) do host.items[item.id] = item.icon end
  if love and love.graphics and love.timer then
    scene = read("src/gimmicks/scene.lua").new(host, read("src/gimmicks/scenes.lua"), read("src/gimmicks/timeline.lua"))
    if not scene.install(mod, read("src/hook_slot.lua")) then scene = nil end
  end
  -- change: gimmicks.lua's; was: the species number until now; foe: it faces the other way; trainer: the foe's.
  -- -> whether a scene plays now. landed() runs behind it, once it is over.
  local landed
  function L.play(change, mon, was, foe, trainer, after)
    if not scene or opts.look() == "inplace" then return false end
    local ok, handle = pcall(scene.play, { kind = SCENE[change.kind], old = was, new = change.number, mon = mon,
      opposes = foe, wild = foe and not trainer, item = change.item, ring = opts.keys[change.kind],
      primal = change.primal, type = change.type, zmove = change.zmove, trainer = trainer })
    if not ok then mod.log:warn("battle scene: %s", tostring(handle)) end
    if not (ok and handle) then return false end
    landed = { handle = handle, run = after }
    return true
  end
  -- whether the battle has to wait
  function L.busy()
    if not landed then return false end
    scene.watchdog()
    if not landed.handle.done then return true end
    local run = landed.run
    landed = nil
    run()
    return false
  end
  function L.skip() if scene then scene.skip() end end
  mod.events:on("battle.ended", function() pcall(Ess.dropSounds, sounds) end)
  return L, function()
    if landed then landed.run() end
    landed = nil
    if scene then scene.skip() end
  end
end

return PowerLook
