-- Exp. Candies on HeartGold / SoulSilver (src/exp_candies.lua's list and pictures). One is a Rare Candy to
-- this engine, whose steps in the party menu it goes through: the numbers of the new level, the moves, the
-- evolution. What it gives is Exp. Points, for as many levels as they are worth.
local Candies = {}
local HEALS = 1516   -- the sound of an item that worked

-- the items as src/gen4/items.lua registers them
function Candies.items(C)
  local out = {}
  for _, candy in ipairs(C.LIST) do
    out[#out + 1] = { id = candy.id, index = candy.index, price = candy.price, base = "RARE_CANDY",
      name = "ExpCandy " .. candy.id:match("[^_]+$"),
      description = ("A candy packed with energy. It gives a Pokémon %s Exp. Points."):format(candy.amount),
      image = function() return C.iconData(candy) end }
  end
  return out
end

-- opts: list (C.LIST), require, name(record). Returns a function that ends it.
function Candies.install(opts)
  local require = opts.require
  local Inventory, Roster = require("src.core.game4.Inventory"), require("src.core.game4.battle.Roster")
  local Treat, DSHooks = require("src.core.game4.field.Treat"), require("src.mods.DSHooks")
  local hub = Inventory.__ndxCandies
  if not hub then
    hub = {}
    local candy, newMoves, run = Inventory.candy, Roster.newMoves, Treat.run
    if not (candy and newMoves and run) then error("no Rare Candy", 0) end
    Inventory.__ndxCandies = hub
    function Inventory.candy(cart, p, id, record)
      if hub.byNumber and hub.byNumber[id] then return hub.give(cart, p, id, record) end
      return candy(cart, p, id, record)
    end
    -- the menu asks once what is new after a candy: the moves of every level it brought
    function Roster.newMoves(cart, record)
      local waiting = hub.moves
      if waiting and waiting.record == record then
        hub.moves = nil
        return waiting
      end
      return newMoves(cart, record)
    end
    function Treat.run(self)
      if hub.byNumber and hub.byNumber[self.id] then return hub.run(self, run) end
      return run(self)
    end
  end
  local byNumber = {}
  for _, row in ipairs(opts.list) do byNumber[row.index] = row end

  -- how many points it takes, and the Pokémon as it is; nil at level 100, fainted or in an Egg
  local function worth(cart, id, record)
    if record.egg or record.level >= 100 or (record.hp or 1) <= 0 then return end
    local mon = Roster.mon(cart, record)
    return math.min(byNumber[id].exp, mon.growth.u32(400) - mon.experience), mon
  end
  local function give(cart, p, id, record)
    local points, old = worth(cart, id, record)
    if not points or not Inventory.remove(p, id) then return end
    local exp, new, moves, listed = old.experience + points, old, { record = record }, {}
    while record.level < 100 and old.growth.u32(4 * (record.level + 1)) <= exp do
      record.level = record.level + 1
      record.experience = old.growth.u32(4 * record.level)
      new = Roster.recount(cart, record)
      local learnable = Roster.newMoves(cart, record)
      for _, move in ipairs(learnable) do
        if not listed[move] then listed[move], moves[#moves + 1] = true, move end
      end
      DSHooks.leveled(DSHooks.owner(p), record, record.level - 1, learnable)
    end
    record.experience, new.experience = exp, exp
    Roster.sync(p)
    if hub.running == record then hub.moves = moves end
    return old, new
  end
  hub.byNumber, hub.give = byNumber, give
  function hub.run(self, run)
    local record = self.record
    local points, mon = worth(self.cart, self.id, record)
    if not points then return run(self) end   -- "It won't have any effect."
    self:type(("%s gained %d Exp. Points!"):format(opts.name(record), points))
    self:wait()
    if mon.growth.u32(4 * (record.level + 1)) > mon.experience + points then
      give(self.cart, self.player, self.id, record)
      return self:effect(HEALS)
    end
    hub.running = record
    local scene = run(self)
    hub.running, hub.moves = nil, nil
    return scene
  end
  return function()
    if hub.byNumber == byNumber then hub.byNumber, hub.give, hub.run, hub.running, hub.moves = nil, nil, nil, nil, nil end
  end
end

return Candies
