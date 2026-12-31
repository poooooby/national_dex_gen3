-- The Balls of data/training.lua the DS games lack: the Dream Ball (HeartGold; Black has one that only the forest
-- hands out) and the Beast Ball. How well each catches is src/balls.lua's Balls.rate. A Pokémon stays in the Ball
-- it is modelled on, as the save has no number for ours.
local Own = {}
local ROWS = {
  DREAM_BALL = { base = "POKE_BALL", text = "A dreamy Ball that works very well on a Pokémon that is asleep." },
  BEAST_BALL = { base = "ULTRA_BALL", text = "A Ball made to catch Ultra Beasts. It has a low success rate for all others." },
}
Own.ROWS = ROWS

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- The items as src/gen4/items.lua registers them. opts: data (data/training.lua), vending, path.
function Own.items(opts)
  local out, badges = {}, {}
  for _, machine in ipairs(opts.vending) do if machine.id == "gear" then badges = machine.badges end end
  for _, item in ipairs(opts.data.items) do
    local own = item.kind == "ball" and ROWS[item.id]
    if own then
      out[#out + 1] = { id = item.id, slug = item.slug, index = item.index, price = item.price, base = own.base,
        description = own.text, badges = badges[item.slug], sold = "power", image = function()
          local cell = love.image.newImageData(24, 24)
          cell:paste(love.image.newImageData(opts.path .. "/assets/items/training.png"), 0, 0,
            item.icon % 16 * 24, math.floor(item.icon / 16) * 24, 24, 24)
          return cell
        end }
    end
  end
  return out
end

-- opts: Balls (src/balls.lua), items (items.lua's), require, generation, baseOf(id) -> the cartridge's number,
-- dexOf(species number) -> its National number. Returns a function that ends it.
function Own.install(opts)
  local require, black = opts.require, opts.generation == 5
  local Mechanics = require("src.mods.DSMechanics")
  local hub = Mechanics.__ndxBalls
  if not hub then
    hub = {}
    local facts, answer = {}, {}
    wrap(Mechanics, "ball", function(original)
      return function(b, id)
        local ball = hub.on and hub.on.byNumber[id]
        local foe = ball and b.foe
        if not foe then return original(b, id) end
        facts.asleep = foe.status == "sleep" or foe.status == 2
        facts.dex = hub.on.dexOf(foe.species or foe.id)
        answer.multiplier = math.floor(hub.on.rate(ball.id, facts) * 10 + 0.5)
        return answer
      end
    end)
    Mechanics.__ndxBalls = hub
  end
  -- Black keeps the numbers of its Balls to itself
  local Balls = black and require("src.core.game5.battle.Balls")
  if Balls and not Balls.__ndxBalls then
    local Bag = require("src.core.game5.Inventory")
    wrap(Balls, "valid", function(original)
      return function(id) return hub.on and hub.on.byNumber[id] ~= nil or original(id) end
    end)
    wrap(Balls, "list", function(original)
      return function(p)
        local out = original(p)
        for _, ball in ipairs(hub.on and hub.on.list or {}) do
          local n = p.inventory and Bag.count(p, ball.index) or 0
          if n > 0 then out[#out + 1] = { id = ball.index, count = n } end
        end
        return out
      end
    end)
    wrap(Balls, "throw", function(original)
      return function(b)
        local ball, foe = hub.on and hub.on.byNumber[b.ballId], b.foe
        local shakes, critical = original(b)
        if ball and shakes == 3 then foe.ball = ball.base end
        return shakes, critical
      end
    end)
    wrap(require("src.core.game5.battle.Capture"), "actor", function(original)
      return function(cart, id)
        local ball = hub.on and hub.on.byNumber[id]
        return original(cart, ball and ball.base or id)
      end
    end)
    Balls.__ndxBalls = hub
  end
  local on = { byNumber = {}, list = {}, rate = opts.Balls.rate, dexOf = opts.dexOf }
  for id, row in pairs(ROWS) do
    local item = opts.items.byId[id]
    if item then
      local ball = { id = id, index = item.index, base = opts.baseOf(row.base) }
      on.byNumber[ball.index], on.list[#on.list + 1] = ball, ball
    end
  end
  table.sort(on.list, function(a, b) return a.index < b.index end)
  hub.on = on
  return function() if hub.on == on then hub.on = nil end end
end

return Own
