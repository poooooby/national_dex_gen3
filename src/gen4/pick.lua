-- What the older games show over their screens when an item is used from the Bag, on the DS games: a list to
-- choose from (the Bottle Cap's stats, the trims of a Furfrou) and a change's effect (src/forms/scene.lua).
-- An item is used in the engine's own script there, which waits here until the player is done.
local Pick = {}

-- opts: mod, read(path), game, generation, picture(species number, mon) -> image, cry(species number),
-- sound(cue), require. Returns the calls below and a function that ends it.
function Pick.new(opts)
  local P, game = {}, opts.game
  local Input = opts.require("src.core.Input")
  local scene, waits

  -- While something of ours is up the buttons are its own: the engine asks for them as ever and hears nothing.
  local native = {}
  local function let()
    if Input.__ndxPick ~= P then return end
    Input.__ndxPick, Input.step, Input.wasPressed, Input.isDown = nil, native.step, native.pressed, native.down
  end
  local function quiet() return false end
  function native.wasPressed(_, button) return native.pressed(Input, button) end
  function native.isDown(_, button) return native.down(Input, button) end
  local function hold()
    if Input.__ndxPick then return end
    local step = Input.step
    native.step, native.pressed, native.down = step, Input.wasPressed, Input.isDown
    Input.__ndxPick = P
    function Input.step(self, ...)
      local busy = scene.choosing() or scene.active()
      if not busy and not waits then
        let()
        return step(self, ...)
      end
      step(self, ...)
      if scene.choosing() then scene.input(native)
      elseif scene.active() then scene.watchdog() end
      -- Black's script is only carried on by those who know what it waits for
      if waits and opts.generation == 5 and not (scene.choosing() or scene.active()) then
        waits = nil
        game:resume()
      end
    end
    Input.wasPressed, Input.isDown = quiet, quiet
  end

  if love and love.graphics and love.timer then
    scene = opts.read("src/forms/scene.lua").new({ Fx = opts.read("src/forms/fx.lua"), unit = 240, picture = function(key, _, mon)
      local ok, image = pcall(opts.picture, key, mon)
      return ok and image or nil
    end, cry = opts.cry, sound = opts.sound, hold = hold, release = function() end })
    if not scene.install(opts.mod, opts.read("src/hook_slot.lua")) then scene = nil end
  end

  local function wait()
    if opts.generation == 5 then
      waits = true
      repeat coroutine.yield() until not waits
    else
      waits = true
      repeat coroutine.yield() until not (scene.choosing() or scene.active())
      waits = nil
    end
  end
  local function able() return scene ~= nil and coroutine.running() ~= nil end

  -- opts as S.choose's. -> whether it could be shown, the option (nil: none taken)
  function P.list(list)
    local taken
    list.onPick = function(option) taken = option end
    if not (able() and scene.choose(list)) then return false end
    wait()
    return true, taken
  end
  -- a change from one species number to another by a rule, over the screen, until it is over
  function P.show(from, to, rule, toForm, more)
    local form = tostring(rule and rule.form or "")
    local typeName = toForm ~= false and form:match("_([A-Z]+)$") or "NORMAL"
    if not (able() and scene.play(from, to, rule, toForm, typeName, more)) then return false end
    wait()
    return true
  end
  return P, function()
    waits = nil
    let()
  end
end

return Pick
