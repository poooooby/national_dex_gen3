-- Exp. Candies on Black / White (the items are src/gen4/exp_candies.lua's). One is a Rare Candy to this
-- engine and goes through the steps of one: the words, the moves (Evolution.moves), the evolution
-- (Progression.target). What it gives is Exp. Points, for as many levels as they are worth.
local Candies = {}

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

local function install(require, hub)
  local Inventory, Progression = require("src.core.game5.Inventory"), require("src.core.game5.Progression")
  local Evolution, DSHooks = require("src.core.game5.Evolution"), require("src.mods.DSHooks")

  wrap(Inventory, "use", function(original)
    return function(data, p, id, index, slot, later)
      -- what a candy left for the menu's next steps, which come right after it
      hub.steps = nil
      local candy = hub.byNumber and hub.byNumber[id]
      if not candy then return original(data, p, id, index, slot, later) end
      local mon = p.party[index]
      if not mon or mon.egg or mon.level >= 100 or mon.hp <= 0 or Inventory.count(p, id) < 1 then return false end
      local species = data:personal(mon.id, mon.form)
      local growth, name, before = species.exp, mon.nickname or species.name, mon.level
      local now = mon.exp or growth[before]
      local points = math.min(candy.exp, growth[100] - now)
      local words, moves, listed = ("%s gained %d Exp. Points!"):format(name, points), {}, {}
      Inventory.remove(p, id)
      while mon.level < 100 and growth[mon.level + 1] <= now + points do
        mon.level = mon.level + 1
        mon.exp = growth[mon.level]
        Progression.refresh(data, mon)
        local learnable = {}
        for _, row in ipairs(species.learn) do
          if row.level == mon.level then
            learnable[#learnable + 1] = row.id
            if not listed[row.id] then listed[row.id], moves[#moves + 1] = true, row.id end
          end
        end
        DSHooks.leveled(data.game, mon, mon.level - 1, learnable)
      end
      mon.exp = now + points
      local grew = mon.level > before
      if grew then words = words .. "\f" .. Inventory.say(data, 157, name, mon.level) end
      if later then hub.steps = { mon = mon, moves = moves, grew = grew }
      elseif grew then
        for _, move in ipairs(moves) do if #mon.moves < 4 then Progression.learn(data, mon, move) end end
        Progression.evolve(data, p, mon, { level = true })
      end
      return true, words
    end
  end)
  -- the menu asks for the moves of the present level: here, those of every level the candy brought
  wrap(Evolution, "moves", function(original)
    return function(g, mon, ...)
      local steps = hub.steps
      if not (steps and steps.mon == mon and steps.moves) then return original(g, mon, ...) end
      local data, rows = g.battle.data, {}
      for i, id in ipairs(steps.moves) do rows[i] = { id = id, level = mon.level } end
      steps.moves = nil
      if #rows == 0 then return end
      -- it reads the list once, before anything else: this answer is for that one question
      local own = rawget(data, "personal")
      data.personal = function(self, ...)
        self.personal = own
        return setmetatable({ learn = rows }, { __index = self:personal(...) })
      end
      return original(g, mon, ...)
    end
  end)
  -- and whether it evolves, which only a new level can bring
  wrap(Progression, "target", function(original)
    return function(data, p, mon, context)
      local steps = hub.steps
      if steps and steps.mon == mon and context.level then
        hub.steps = nil
        if not steps.grew then return nil end
      end
      return original(data, p, mon, context)
    end
  end)
end

-- opts: list (src/exp_candies.lua's LIST), require. Returns a function that ends it.
function Candies.install(opts)
  local Inventory = opts.require("src.core.game5.Inventory")
  local hub = Inventory.__ndxCandies
  if not hub then
    hub = {}
    install(opts.require, hub)
    Inventory.__ndxCandies = hub
  end
  local byNumber = {}
  for _, row in ipairs(opts.list) do byNumber[row.index] = row end
  hub.byNumber, hub.steps = byNumber, nil
  return function() if hub.byNumber == byNumber then hub.byNumber, hub.steps = nil, nil end end
end

return Candies
