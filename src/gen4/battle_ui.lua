-- HeartGold / SoulSilver battles: the type badges and the Stat Hints beside each HP box, drawn with
-- the same pictures as on the other games (src/type_badges.lua, src/stat_hints.lua).
--
-- The box itself is a local function of the engine's View, but it writes each level through
-- Widgets:level with "battle.player" / "battle.enemy", at a fixed place in the box: that call says
-- whose box it is and where it is this frame, sliding and bobbing included.
local BattleUi = {}

-- the level's place in a box: 64 + the box's left padding, 20 down
local PAD = { enemy = 8, player = 24, enemy2 = 8, player2 = 16 }
-- from a box's top left: the first badge, the way the next one steps, and the chips
BattleUi.SPOTS = {
  enemy = { bx = 119, by = 11, step = 8, chips = { mode = "row", x = 8, y = 46, limit = 120 } },
  player = { bx = -2, by = 10, step = -8, chips = { mode = "column", dir = -1, x = -12, y = 10, limit = 50 } },
  enemy2 = { bx = 119, by = 17, step = 8, chips = { mode = "column", dir = 1, x = 141, y = 17, limit = 29 } },
  player2 = { bx = -2, by = 10, step = -8, chips = { mode = "column", dir = -1, x = -12, y = 10, limit = 29 } },
}
local STAGE = { spAtk = "specialAttack", spDef = "specialDefense" }
local NONE = 9

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- opts: Badges, Hints (the shared modules), badges() / hints() -> bool, typeHint(battle, mon) (type_hint.lua's forFoe), mark(battle, mon, x, y) (draws what it
-- has become, 12 pixels wide and high), require, log.
-- Returns a function that ends it.
function BattleUi.install(opts)
  local require, Badges, Hints = opts.require, opts.Badges, opts.Hints
  local Widgets = require("src.core.game4.battle.Widgets")
  local hub = Widgets.__ndxBattle
  if not hub then
    local View = require("src.core.game4.battle.View")
    local Battle = require("src.core.game4.battle.Battle")
    hub = { images = {}, hold = Hints.holder(), chipOf = Hints.cache(), list = {}, spot = {} }
    local function stageOf(stages, key) return stages[STAGE[key] or key] or 0 end
    local function heldOf(stages, key) return hub.hold.read(stages, key) end

    function hub.drawBadge(typeId, x, y)
      local image = hub.images[typeId]
      if image == nil then
        local data = Badges.imageData(typeId)
        image = data and love.graphics.newImage(data) or false
        if image then image:setFilter("nearest", "nearest") end
        hub.images[typeId] = image
      end
      if image then love.graphics.draw(image, x, y) end
    end
    function hub.drawChip(text, up, x, y, solid)
      local image = hub.chipOf(text, up, solid)
      if image then love.graphics.draw(image, x, y) end
    end
    -- the numbers of its types, as the badges show them
    function hub.typesOf(_, mon)
      -- (one in disguise is shown as whom it looks like)
      local mask = Battle.__ndxIllusion and Battle.__ndxIllusion.masks[mon] or mon
      local first, second = mask.primary, mask.secondary
      if second == first or second == NONE then second = nil end
      if first == NONE and second then first, second = second, nil end
      return first, second
    end
    function hub.chipsOf(battle, mon, list)
      if battle.phase == "choose" then hub.hold.take(mon.stages, stageOf, mon.stages) end
      return Hints.chips(heldOf, mon.stages, list)
    end
    local function place(i, x, y) hub.drawChip(hub.list[i].text, hub.list[i].up, x, y, hub.list[i].solid) end

    -- cause, then effect: the engine changes a stage before it shows the move, so while a turn
    -- plays the chips read what was true when the last step finished
    wrap(Battle, "_advance", function(original)
      return function(self, ...)
        if hub.on and not (self.resume or self.anim or self.transition or self.printer and not self.printer.done) then
          for _, mon in ipairs(self:mons()) do hub.hold.take(mon.stages, stageOf, mon.stages) end
        end
        return original(self, ...)
      end
    end)
    wrap(View, "draw", function(original)
      return function(battle, ...)
        hub.battle = battle
        return original(battle, ...)
      end
    end)
    wrap(Widgets, "level", function(original)
      return function(self, mon, x, y, where)
        original(self, mon, x, y, where)
        local battle = hub.on and hub.battle
        local side = where == "battle.player" and "player" or where == "battle.enemy" and "enemy"
        if not (battle and side) then return end
        -- (the box of a Pokemon gaining Exp. is drawn from a copy)
        if not battle.double then mon = side == "player" and battle.ally or battle.foe end
        if battle.double then side = side == "player" and "player2" or "enemy2" end
        local spot = BattleUi.SPOTS[side]
        x, y = x - 64 - PAD[side], y - 20
        love.graphics.setColor(1, 1, 1)
        if hub.badges() then
          local first, second = hub.typesOf(battle, mon)
          if first then hub.drawBadge(first, x + spot.bx, y + spot.by) end
          if second then hub.drawBadge(second, x + spot.bx + spot.step, y + spot.by + 8) end
        end
        -- in the empty place beside the HP bar, right of a status
        if hub.mark then hub.mark(battle, mon, x + PAD[side] + (side == "player" and 20 or 25), y + 29) end
        love.graphics.setColor(1, 1, 1)
        local words, up
        if hub.typeHint then words, up = hub.typeHint(battle, mon) end
        if mon.stages and (words or hub.hints()) then
          if hub.hints() then hub.chipsOf(battle, mon, hub.list) else Hints.none(hub.list) end
          if words then Hints.lead(hub.list, words, up) end
          local at = hub.spot
          for key, value in pairs(spot.chips) do at[key] = value end
          at.dir = spot.chips.dir
          at.x, at.y = x + at.x, y + at.y
          Hints.layout(hub.list, at, place)
        end
      end
    end)
    Widgets.__ndxBattle = hub
  end
  hub.on, hub.badges, hub.hints, hub.mark, hub.typeHint = opts, opts.badges, opts.hints, opts.mark, opts.typeHint
  return function() if hub.on == opts then hub.on, hub.battle, hub.mark, hub.typeHint = nil, nil, nil, nil end end
end

return BattleUi
