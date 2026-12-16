-- The battle gimmicks' move menu on Red to Crystal: START (or R on a keyboard) in the move list
-- picks what the battler can do this turn (Mega Evolution, Ultra Burst, a Z-Move, Terastallization)
-- and again for the next, then none; a small box above the TYPE box says which, in the game's own
-- font and box (Red: Font.drawBox, Gold: Chrome.box). The wide layout's move grid is the engine's
-- local: there START still picks, with no box.
--
--   Ui.install({ generation, require, battle = src/gen12/gimmicks/battle.lua's Bt })
-- One wrap a run on each engine module (hub __ndxGimmickUi), asking the copy installed last.
local Ui = {}

Ui.LABEL = { mega = "MEGA", ultra = "ULTRA", z = "Z-MOVE", tera = "TERA" }
-- the box: tiles (0,4), 8 x 4 (the foe's HP box above, the TYPE box below, the player's type
-- badges from x 69 beside); drawn over the battlers' pictures (Red draws them after the text,
-- clipped only below the TYPE box's top)
Ui.BOX = { x = 0, y = 4, w = 8, h = 4 }

function Ui.install(opts)
  local gen, Bt = opts.generation, opts.battle
  local function req(name)
    local ok, m = pcall(opts.require, name)
    return ok and type(m) == "table" and m or nil
  end
  local BS = req(gen == 1 and "src.battle.BattleState" or "src.ui.gen2.BattleState")
  if not BS then return false end
  local hub = rawget(BS, "__ndxGimmickUi")
  if not hub then
    hub = {}
    rawset(BS, "__ndxGimmickUi", hub)
    local update = BS.update
    BS.update = function(self, ...)
      if hub.input then hub.input(self) end
      return update(self, ...)
    end
    if gen == 1 then
      local drawPicsLayer = BS.drawPicsLayer
      BS.drawPicsLayer = function(self, slide, sx, sy, onlySide, ...)
        local a, b, c = drawPicsLayer(self, slide, sx, sy, onlySide, ...)
        if hub.draw and self.phase == "moveSelect" and (onlySide == nil or onlySide == "player") then hub.draw(self) end
        return a, b, c
      end
    else
      local info = BS.drawMoveInfoBox
      BS.drawMoveInfoBox = function(self, ...)
        local a, b, c = info(self, ...)
        if hub.draw and self.phase == "moves" then hub.draw(self) end
        return a, b, c
      end
    end
  end

  local Sound = req("src.core.Sound")
  hub.input = function(self)
    local moveList = (gen == 1 and self.phase == "moveSelect") or (gen == 2 and self.phase == "moves")
    if not moveList then return end
    local input = self.game and self.game.input
    if not (input and (input:wasPressed("start") or input:wasPressed("r"))) then return end
    local battle = gen == 1 and self or self.battle
    if not (battle and Bt.shown(battle)) then return end
    local ok = pcall(Bt.toggle, battle, self.moveIndex)
    if not ok then return end
    if gen == 1 then
      if Sound and Sound.play then pcall(Sound.play, self.data, "Press_AB") end
    elseif self.playSfx then
      pcall(self.playSfx, self, "Sfx_ReadText2")
    end
  end

  local box = Ui.BOX
  if gen == 1 then
    local Font = req("src.render.Font")
    hub.draw = function(self)
      if not Font or self:isWideBattleLayout() then return end
      local kind, on = Bt.shown(self)
      if not kind then return end
      Font.drawBox(box.x, box.y, box.w, box.h)
      love.graphics.setColor(0, 0, 0, 1)
      Font.draw(Ui.LABEL[kind], (box.x + 1) * 8, (box.y + 1) * 8)
      Font.drawCode(on and 0xED or 0xEC, (box.x + 1) * 8, (box.y + 2) * 8)
      Font.draw(on and "ON!" or "START", (box.x + 2) * 8, (box.y + 2) * 8)
    end
  else
    local Chrome = req("src.ui.gen2.Chrome")
    hub.draw = function(self)
      if not (Chrome and self.battle) then return end
      local kind, on = Bt.shown(self.battle)
      if not kind then return end
      local pal = Chrome.DEFAULT_BOX_PALETTE
      Chrome.box(box.x, box.y, box.w, box.h)
      Chrome.printThrough(Ui.LABEL[kind], box.x + 1, box.y + 1, pal)
      Chrome.printThrough(on and "\u{25B6}" or "\u{25B7}", box.x + 1, box.y + 2, pal)
      Chrome.printThrough(on and "ON!" or "START", box.x + 2, box.y + 2, pal)
      love.graphics.setColor(0, 0, 0, 1)
    end
  end
  return true
end

return Ui
