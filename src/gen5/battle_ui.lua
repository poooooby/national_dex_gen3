-- Black and White battles: the type badges and the Stat Hints beside each HP box, drawn with the same
-- pictures as on the other games (src/type_badges.lua, src/stat_hints.lua). The engine's Gauge draws a
-- box and says where it goes (Gauge.place); this adds to it, sliding and bobbing with it.
local BattleUi = {}

-- from Gauge.place's point: the first badge, the way the next one steps, and the chips. A box of a
-- double or triple battle has the next one right under it.
BattleUi.SPOTS = {
  enemy = { bx = 62, by = -13, step = 9, down = 8, chips = { mode = "row", x = -56, y = 13, limit = 120 } },
  player = { bx = -73, by = -13, step = -9, down = 8, chips = { mode = "left", x = 54, y = -23, limit = 110 } },
  enemy2 = { bx = 62, by = -13, step = 13, down = 0, chips = { mode = "column", dir = 1, x = 90, y = -13, limit = 19 } },
  player2 = { bx = -73, by = -13, step = -13, down = 0, chips = { mode = "column", dir = -1, x = -90, y = -13, limit = 19 } },
}
-- Rules' order of a stage
local STAGE = { attack = 2, defense = 3, speed = 4, spAtk = 5, spDef = 6, accuracy = 7, evasion = 8 }
local floor = math.floor

-- opts: Badges, Hints (the shared modules), badges() / hints() -> bool, typeHint(b, mon) (type_hint.lua's forFoe), mark(b, mon, x, y) (draws what it has
-- become, 12 pixels wide and high), require. Returns a function that
-- ends it.
function BattleUi.install(opts)
  local require, Badges, Hints = opts.require, opts.Badges, opts.Hints
  local Gauge, Battle = require("src.core.game5.battle.Gauge"), require("src.core.game5.Battle")
  local hub = Gauge.__ndxBattle
  if not hub then
    if type(Gauge.draw) ~= "function" or type(Gauge.place) ~= "function" then error("no Gauge.draw", 0) end
    hub = { images = {}, hold = Hints.holder(), chipOf = Hints.cache(), list = {}, spot = {} }
    local function stageOf(stages, key) return stages[STAGE[key]] or 0 end
    local function heldOf(stages, key) return hub.hold.read(stages, key) end
    -- the cartridge has no "???": the shared badges count it as 9
    local function badge(kind) return kind >= 9 and kind + 1 or kind end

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
    function hub.typesOf(b, mon)
      -- (one in disguise is shown as whom it looks like)
      local illusion = Battle.__ndxIllusion
      local shown = illusion and illusion.masks[mon] or mon
      local kinds = b.data:personal(shown.id, shown.form)
      return badge(kinds.kind), kinds.secondary ~= kinds.kind and badge(kinds.secondary) or nil
    end
    function hub.chipsOf(b, mon, list)
      local stages = b.stages and b.stages[mon]
      if not stages then return Hints.none(list) end
      -- cause, then effect: a stage changes before its line is on the screen
      if b.mode ~= "message" or (b.elapsed or 0) >= (b.printed or 0) then hub.hold.take(stages, stageOf, stages) end
      return Hints.chips(heldOf, stages, list)
    end
    local function place(i, x, y) hub.drawChip(hub.list[i].text, hub.list[i].up, x, y, hub.list[i].solid) end

    local original = Gauge.draw
    function Gauge.draw(self, b, mon, back, compact, hp, time, age, ...)
      original(self, b, mon, back, compact, hp, time, age, ...)
      if not hub.on or age and age < 0 then return end
      local x, y = Gauge.place(b, mon, back)
      -- as Gauge.draw moves the box itself
      local many = (b.format or 0) ~= 0
      if age then x = x + (back and 8 or -8) * math.max(0, (many and 1 or 2) - floor(age * 60)) end
      if back then
        if compact then y = y - 15 end
        if mon == b.hero and (b.mode == "commands" or b.mode == "moves" or b.mode == "target") then
          local bob = 2 * math.sin(floor(time * 60) * math.pi / 32)
          y = y + (bob < 0 and math.ceil(bob) or floor(bob))
        end
      end
      local spot = BattleUi.SPOTS[(back and "player" or "enemy") .. (many and "2" or "")]
      love.graphics.setColor(1, 1, 1)
      if hub.badges() then
        local first, second = hub.typesOf(b, mon)
        hub.drawBadge(first, x + spot.bx, y + spot.by)
        if second then hub.drawBadge(second, x + spot.bx + spot.step, y + spot.by + spot.down) end
      end
      -- in the empty place left of the HP bar, right of a status
      if hub.mark then hub.mark(b, mon, x + (back and -28 or -36), y + 1) end
      love.graphics.setColor(1, 1, 1)
      local stages = b.stages and b.stages[mon]
      local words, up
      if hub.typeHint and not back then words, up = hub.typeHint(b, mon) end
      if stages and (words or hub.hints()) then
        if hub.hints() then hub.chipsOf(b, mon, hub.list) else Hints.none(hub.list) end
        if words then Hints.lead(hub.list, words, up) end
        local at = hub.spot
        for key, value in pairs(spot.chips) do at[key] = value end
        at.dir = spot.chips.dir
        at.x, at.y = x + at.x, y + at.y
        Hints.layout(hub.list, at, place)
      end
    end
    Gauge.__ndxBattle = hub
  end
  hub.on, hub.badges, hub.hints, hub.mark, hub.typeHint = opts, opts.badges, opts.hints, opts.mark, opts.typeHint
  return function() if hub.on == opts then hub.on, hub.mark, hub.typeHint = nil, nil, nil end end
end

return BattleUi
