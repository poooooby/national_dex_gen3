-- In front of the Pokemon on Gen 1 / Gen 2: what we draw by the HUDs (the type badges and the Stat
-- Hints) goes over the battle's pictures. The game draws its HUDs first: Red colours them
-- (drawZonePass) and then puts the pictures on top, Gold draws the foe's HUD, both pictures, then
-- yours. The cart's 56 px pictures keep clear of the HUDs, a sprite mod's larger ones do not.
--
--   Red   a draw asked for at the zone pass waits for the frame's animation layer (drawAnimLayer:
--         straight after the pictures, under a move's own sprites)
--   Gold  a draw asked for at the foe's HUD waits until the pictures are down (the end of drawPics)
--
-- A mod that draws the field first and the HUDs after it (WoobleView's Battle Fit) has them in
-- front already, on a layer of their own: there nothing waits. On Red that frame is told by its
-- zone pass coming without the HUDs, on Gold by its HUD drawn outside drawHud.
--
-- One hub per battle class and process; a waiting draw is a function and up to four values, in
-- lists used again every frame.
local Front = {}

local function hubOn(class)
  local hub = class.__ndxFront
  if hub then return hub, false end
  hub = { n = 0, fn = {}, a = {}, b = {}, c = {}, d = {} }
  class.__ndxFront = hub
  function hub.later(fn, a, b, c, d)
    local n = hub.n + 1
    hub.n = n
    hub.fn[n], hub.a[n], hub.b[n], hub.c[n], hub.d[n] = fn, a, b, c, d
  end
  function hub.flush()
    local n = hub.n
    if n == 0 then return end
    hub.n = 0
    for i = 1, n do
      local fn, a, b, c, d = hub.fn[i], hub.a[i], hub.b[i], hub.c[i], hub.d[i]
      hub.fn[i], hub.a[i], hub.b[i], hub.c[i], hub.d[i] = nil, nil, nil, nil, nil
      fn(a, b, c, d)   -- (each is its owner's guarded draw: it never throws)
    end
  end
  return hub, true
end

-- Red's BattleState: hub, or nil when a seam is missing (the caller then draws at once).
-- hub.waiting: the zone pass being drawn has the pictures still to come
function Front.red(BS)
  if not (type(BS) == "table" and type(BS.drawHUDs) == "function" and type(BS.drawZonePass) == "function"
    and type(BS.drawAnimLayer) == "function") then return nil end
  local hub, fresh = hubOn(BS)
  if not fresh then return hub end
  local drawHUDs, drawZonePass, drawAnimLayer = BS.drawHUDs, BS.drawZonePass, BS.drawAnimLayer
  local huds, fieldFirst = false, false
  BS.drawHUDs = function(self, ...)
    huds = true
    hub.n = 0            -- (a frame that never reached its animation layer)
    return drawHUDs(self, ...)
  end
  BS.drawZonePass = function(self, ...)
    if huds then
      hub.waiting = not fieldFirst
      huds, fieldFirst = false, false
    else
      hub.waiting, fieldFirst = false, true
    end
    return drawZonePass(self, ...)
  end
  BS.drawAnimLayer = function(self, ...)
    hub.waiting = false
    hub.flush()
    return drawAnimLayer(self, ...)
  end
  return hub
end

-- Gold's BattleState. hub.waiting: inside drawHud, before its pictures
function Front.gold(GS)
  if not (type(GS) == "table" and type(GS.drawHud) == "function" and type(GS.drawPics) == "function") then
    return nil
  end
  local hub, fresh = hubOn(GS)
  if not fresh then return hub end
  local drawHud, drawPics = GS.drawHud, GS.drawPics
  GS.drawHud = function(self, ...)
    hub.n, hub.waiting = 0, true
    local ok, err = pcall(drawHud, self, ...)
    hub.waiting = false
    hub.flush()
    if not ok then error(err, 0) end
  end
  GS.drawPics = function(self, ...)
    drawPics(self, ...)
    if hub.waiting then
      hub.waiting = false
      hub.flush()
    end
  end
  return hub
end

return Front
