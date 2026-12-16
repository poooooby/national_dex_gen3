-- Type badges on Gen 1 / Gen 2 (option type_badges): the Gen 3 badges' colours and symbols
-- (src/type_badges.lua, loaded as it is), 10 x 10 here: a darker rim round the 8 x 8 symbol, to
-- suit a 160 x 144 screen whose boxes leave little room. They show the battler's types as they are
-- now (Conversion, Transform).
--
-- Where (as on Gen 3: beside each box, level with its name and HP lines): a foe's just right of
-- its name / HP bar (they end at x 87; its picture starts at x 96), yours just left of your name /
-- HP bar (they start at x 80; your Pokemon's back picture ends at x 64). Same on both games. A
-- second type goes straight under the first: the gaps are 8 px wide, so Gen 3's diagonal step
-- would cover the Pokemon.
--   Red   classic layout: drawn with the boxes (BattleState.drawHUDs, and on the coloured path
--         right after the drawZonePass that puts them on screen), so they stay on the boxes'
--         layer when a mod draws the field and the boxes apart (gen3-hd-sprites' Battle Fit);
--         only while the game draws that box (the same tests as drawHUDs). The wide layout
--         (WideBattle's panels, elsewhere) from the battle.overlay hook.
--   Gold  BattleState.drawEnemyHud / drawPlayerHud are wrapped (the game calls them through the
--         module, in every layout), and the badges are drawn right after the box when it was
--         drawn; what is drawn later (menus) covers them as it covers the boxes.
-- A mod that draws a Gen 3 box in place of a HUD (Facets' BATTLE UI in wide battles: Red from
-- battle.overlay, Gold from drawEnemyHud / drawPlayerHud) is seen while that draw runs
-- (src/box_shape.lua's watch, opts.shape) and the badges go beside that box's own frame instead.
local Badges = {}

Badges.SIZE = 10
Badges.STEP = 11          -- one badge to the next, top to bottom
-- the first badge's top left; the next go under it
Badges.CLASSIC = {
  enemy = { x = 89, y = 2 },          -- right of the foe's name (row 0) / HP bar (row 16, to x 87)
  player = { x = 69, y = 57 },        -- left of your name (row 56) / HP bar (row 72, from x 80)
}
Badges.WIDE1 = {                      -- Red's wide layout (src/battle/WideBattle.lua panels)
  enemy = { x = 130, y = 2 },         -- right of the foe's panel: x 0-128, rows 0-32
  player = { x = 173, y = 58 },       -- left of yours: x 184-304, rows 56-96
}

-- type names of both games -> the Gen 3 badge ids (src/type_badges.lua COLORS / GLYPHS)
Badges.ID = {
  NORMAL = 0, FIGHTING = 1, FLYING = 2, BIRD = 2, POISON = 3, GROUND = 4, ROCK = 5, BUG = 6,
  GHOST = 7, STEEL = 8, CURSE = 9, FIRE = 10, WATER = 11, GRASS = 12, ELECTRIC = 13, PSYCHIC = 14,
  ICE = 15, DRAGON = 16, DARK = 17, FAIRY = 18,
}

function Badges.idOf(name)
  if type(name) ~= "string" then return nil end
  return Badges.ID[(name:upper():gsub("_TYPE$", ""))]
end

-- the badge ids to show for a list of type names: each once, ??? only alone
-- out: a list to fill (emptied first; the HUD draws pass one of their own: no table a frame)
local NONE = {}
function Badges.ids(types, out)
  if out then
    for i = #out, 1, -1 do out[i] = nil end
  else
    out = {}
  end
  for _, t in ipairs(type(types) == "table" and types or NONE) do
    local id = Badges.idOf(t)
    if id then
      local dup = false
      for i = 1, #out do if out[i] == id then dup = true end end
      if not dup then out[#out + 1] = id end
    end
  end
  if #out > 1 then
    for i = #out, 1, -1 do if out[i] == 9 then table.remove(out, i) end end
  end
  return out
end

-- A battler's power-up (opts.mark): Mega Evolved, Ultra Burst, Primal (Groudon's omega, Kyogre's
-- alpha), Terastallized (its jewel; the badges show the Tera Type). Under the type badges, the
-- same 10 x 10 tile; drawn whether or not the type badges are on.
Badges.MARKS = {
  mega = { "C060E0", { "..###...", ".#...##.", "#..##..#", "#.#.#..#", "#..#.#.#", "#..##..#", ".##...#.", "...###.." } },
  ultra = { "D8B018", { "...##...", ".#.##.#.", "..####..", "########", "########", "..####..", ".#.##.#.", "...##..." } },
  primal_red = { "D04020", { "..####..", ".#....#.", "#......#", "#......#", "#......#", ".#....#.", "..#..#..", "###..###" } },
  primal_blue = { "3070E0", { "........", "..##...#", ".#..#.#.", "#....#..", "#....#..", ".#..#.#.", "..##...#", "........" } },
  tera = { "4AA8D8", { "..####..", ".#.##.#.", "########", "#..##..#", ".#.##.#.", "..#..#..", "...##...", "........" } },
}

function Badges.imageData(G, typeId)
  local color, glyph
  local mark = type(typeId) == "string" and Badges.MARKS[typeId]
  if mark then color, glyph = mark[1], mark[2]
  else color, glyph = G.COLORS[typeId], G.GLYPHS[typeId] end
  if not (color and glyph) then return nil end
  local r = tonumber(color:sub(1, 2), 16) / 255
  local g = tonumber(color:sub(3, 4), 16) / 255
  local b = tonumber(color:sub(5, 6), 16) / 255
  local S = Badges.SIZE
  local d = love.image.newImageData(S, S)
  for y = 0, S - 1 do
    for x = 0, S - 1 do
      local edgeX, edgeY = x == 0 or x == S - 1, y == 0 or y == S - 1
      if not (edgeX and edgeY) then
        if edgeX or edgeY then d:setPixel(x, y, r * 0.55, g * 0.55, b * 0.55, 1)
        else d:setPixel(x, y, r, g, b, 1) end
      end
    end
  end
  for gy = 1, 8 do
    local row = glyph[gy]
    for gx = 1, 8 do
      if row:sub(gx, gx) == "#" then d:setPixel(gx, gy, 1, 1, 1, 1) end
    end
  end
  return d
end

-- opts: { require, generation, glyphs (src/type_badges.lua), enabled = fn() -> bool, data, log,
--   shape = src/box_shape.lua, front = src/gen12/front.lua (both optional),
--   mark = fn(battle, battler) -> a Badges.MARKS key | nil (optional: Red's battle state and
--   battler, Gold's engine battle and Pokemon) }
-- Returns the state (state.overlay: Red's hook body), or nil. Gold's wraps are made once per
-- process (games switch in-process) and ask the last install's state; `data` is that game's
-- data, so a later game without this mod draws none.
function Badges.install(opts)
  local require, gen = opts.require, opts.generation
  local G = opts.glyphs
  local state = { enabled = opts.enabled or function() return true end, log = opts.log,
    data = opts.data, shape = opts.shape, mark = opts.mark }
  local images = {}

  local function badge(t)
    local img = images[t]
    if img == nil then
      img = false
      if love and love.graphics and love.image and love.image.newImageData then
        local ok, made = pcall(function()
          local d = Badges.imageData(G, t)
          if not d then return false end
          local im = love.graphics.newImage(d)
          im:setFilter("nearest", "nearest")
          return im
        end)
        img = ok and made or false
      end
      images[t] = img
    end
    return img
  end
  -- one badge (state.drawBadge: the seam tests watch)
  state.drawBadge = function(t, x, y)
    local img = badge(t)
    if img then love.graphics.draw(img, x, y) end
  end

  local function on()
    local ok, v = pcall(state.enabled)
    return not ok or v ~= false
  end
  -- side: a mod's box for that side may have been drawn just now (Shape.seen); the badges go by it.
  -- The types while the badges are on, then the battler's mark (state.mark) under them.
  local idList = {}
  local function markOf(battle, battler)
    if not state.mark then return nil end
    local ok, m = pcall(state.mark, battle, battler)
    return ok and Badges.MARKS[m] and m or nil
  end
  local function drawRow(types, spot, side, mark)
    local ids = idList
    if on() then ids = Badges.ids(types, idList) else for i = #idList, 1, -1 do idList[i] = nil end end
    if mark then ids[#ids + 1] = mark end
    if #ids == 0 then return end
    local x, y = spot.x, spot.y
    local Shape = state.shape
    local seen = side and Shape and Shape.seen[side]
    local s = seen and seen.img and Shape.of(seen.img)
    if s then
      local bx, by = Shape.badgeSpot(s, side, #ids, Badges.SIZE, 0, Badges.STEP, 2)
      if bx then x, y = seen.x + bx, seen.y + by end
    end
    local g = love and love.graphics
    local shader = g and g.getShader and g.getShader()
    if shader then g.setShader() end
    if g and g.setColor then g.setColor(1, 1, 1, 1) end
    for i = 1, #ids do
      state.drawBadge(ids[i], x, y + (i - 1) * Badges.STEP)
    end
    if shader then g.setShader(shader) end
  end
  local function safely(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and state.log and not state.warned then
      state.warned = true
      state.log:warn("type badge draw failed: %s", tostring(err))
    end
  end

  if gen == 1 then
    -- the tests BattleState:drawHUDs / WideBattle's drawHUDs make before drawing each box
    local function enemyShown(b, wide)
      local e = b.enemy
      return not b.fieldCleared and b:statusHUDVisible() and e and not b.showEnemyTrainer
        and not b.enemySendingOut and (wide or not b.enemyHudPending)
        and not b:growInScale(e) and (b.introSlide or 0) == 0 and not b.introBalls
        and not e.fainted
    end
    local function playerShown(b)
      local p = b.player
      return not b.fieldCleared and b:statusHUDVisible() and p and not b.safari and not b.demo
        and not b.showPlayerBack and (b.introSlide or 0) == 0 and not p.fainted
    end
    local function typesOf(battler)
      return battler.curTypes or (battler.def and battler.def.types)
        or (battler.mon and battler.mon.types)
    end
    -- a mod's box for that side drawn this frame (it may hide the game's own through
    -- battle.status_hud_visible, as Facets' BATTLE UI does: the box is shown, as the mod's)
    local function modBox(side)
      local Shape = state.shape
      return Shape ~= nil and Shape.seen[side].img ~= nil
    end
    -- boxed: from battle.overlay, where a mod's boxes were watched (wide)
    local function drawSides(b, spots, wide, boxed)
      if enemyShown(b, wide) or (boxed and b.enemy and modBox("enemy")) then
        -- AnimationShakeEnemyHUD nudges the foe's box sideways; its badges go with it
        local shake = not wide and b.fx and b.fx.hudShakeX or 0
        if shake ~= 0 then love.graphics.push(); love.graphics.translate(shake, 0) end
        local ok, err = pcall(drawRow, typesOf(b.enemy), spots.enemy, boxed and "enemy" or nil, markOf(b, b.enemy))
        if shake ~= 0 then love.graphics.pop() end
        if not ok then error(err, 0) end
      end
      if playerShown(b) or (boxed and b.player and modBox("player")) then
        drawRow(typesOf(b.player), spots.player, boxed and "player" or nil, markOf(b, b.player))
      end
    end
    local function ours(b)
      if type(b) ~= "table" or b.blankForAskName or b.blackoutBlank or not (on() or state.mark) then return false end
      return not (state.data and b.data and b.data ~= state.data)
    end

    -- The classic layout: drawn with the boxes themselves, not from battle.overlay. A mod may
    -- draw the battle's field and its boxes on two layers of different scales (gen3-hd-sprites'
    -- Battle Fit: the field zoomed to the window, the boxes and the text box on a canvas of their
    -- own); the overlay hook belongs to the field, so badges drawn from it drift off the boxes.
    -- BattleState:drawHUDs draws the boxes: straight onto the screen on the flat path, else
    -- into a gray canvas that drawZonePass then colours and puts on the layer the boxes show
    -- on. Drawn after that pass, the badges keep their own colours and sit on that layer (and
    -- shake with it). A frame whose boxes were held back (a drawHUDs shadowed on the battle)
    -- draws none.
    local okB, BS = pcall(require, "src.battle.BattleState")
    if okB and type(BS) == "table" and type(BS.drawHUDs) == "function"
      and type(BS.drawZonePass) == "function" then
      local hub = BS.__ndxBadges
      if not hub then
        hub = {}
        BS.__ndxBadges = hub
        local drawHUDs, drawZonePass = BS.drawHUDs, BS.drawZonePass
        BS.drawHUDs = function(self, slide, ...)
          local a, b = drawHUDs(self, slide, ...)
          if hub.hud then hub.safely(hub.hud, self, slide) end
          return a, b
        end
        BS.drawZonePass = function(self, src, sx, sy, ...)
          local a, b = drawZonePass(self, src, sx, sy, ...)
          if hub.zone then hub.safely(hub.zone, self, sx, sy) end
          return a, b
        end
      end
      function state.hud(b, slide)
        state.pending = nil
        if (slide or 0) ~= 0 or not ours(b) then return end
        local colour = type(b.colorMode) == "function" and b:colorMode()
        if colour then state.pending = b; return end
        drawSides(b, Badges.CLASSIC, false)
      end
      local function coloured(b, sx, sy)
        local g = love.graphics
        local moved = (sx or 0) ~= 0 or (sy or 0) ~= 0
        if moved then g.push(); g.translate(sx or 0, sy or 0) end
        local ok, err = pcall(drawSides, b, Badges.CLASSIC, false)
        if moved then g.pop() end
        if not ok then error(err, 0) end
      end
      -- over the pictures, which a colour frame draws after this pass (src/gen12/front.lua)
      local front = opts.front and opts.front.red(BS)
      function state.zone(b, sx, sy)
        if state.pending ~= b then return end
        state.pending = nil
        if front and front.waiting then return front.later(safely, coloured, b, sx, sy) end
        coloured(b, sx, sy)
      end
      hub.hud, hub.zone, hub.safely, hub.state = state.hud, state.zone, safely, state
      state.classicWithBoxes = true
    end

    -- the wide layout (its boxes are WideBattle's own locals: no seam but the overlay), and the
    -- classic one when the boxes could not be wrapped
    function state.overlay(b)
      if not ours(b) or type(b.drawHUDs) ~= "function" then return end
      local wide = type(b.wideLayout) == "function" and b:wideLayout()
      if not wide and state.classicWithBoxes then return end
      drawSides(b, wide and Badges.WIDE1 or Badges.CLASSIC, wide, wide)
    end
    return state
  end

  -- Gold
  local okS, GS = pcall(require, "src.ui.gen2.BattleState")
  if not (okS and type(GS) == "table" and type(GS.drawEnemyHud) == "function"
    and type(GS.drawPlayerHud) == "function") then
    if opts.log then opts.log:warn("type badges are off: the battle's HP boxes were not found") end
    return nil
  end
  local function typesOf(self, mon)
    local battle = self.battle
    if battle and type(battle.battlerTypes) == "function" then
      local ok, t = pcall(battle.battlerTypes, battle, mon)
      if ok and type(t) == "table" then return t end
    end
    return mon.types
  end
  local function after(self, side)
    if not (on() or state.mark) then return end
    local data = self.data or (self.game and self.game.data)
    if state.data and data and data ~= state.data then return end
    local shown
    if side == "enemy" then shown = self.showEnemyHud else shown = self.showPlayerHud end
    if not (shown and self:statusHUDVisible() and not self:hudCleared(side)) then return end
    local mon = self:activeMon(side)
    if type(mon) ~= "table" then return end
    drawRow(typesOf(self, mon), Badges.CLASSIC[side], side, markOf(self.battle, mon))
  end
  local hub = GS.__ndxBadges
  if not hub then
    hub = {}
    GS.__ndxBadges = hub
    local drawEnemy, drawPlayer = GS.drawEnemyHud, GS.drawPlayerHud
    -- (a mod's box drawn inside is watched: hub.watch, src/box_shape.lua)
    GS.drawEnemyHud = function(self, ...)
      local a, b
      if hub.watch then a, b = hub.watch(drawEnemy, self, ...) else a, b = drawEnemy(self, ...) end
      if hub.after then hub.safely(hub.after, self, "enemy") end
      return a, b
    end
    GS.drawPlayerHud = function(self, ...)
      local a, b
      if hub.watch then a, b = hub.watch(drawPlayer, self, ...) else a, b = drawPlayer(self, ...) end
      if hub.after then hub.safely(hub.after, self, "player") end
      return a, b
    end
  end
  -- the foe's wait for the pictures, which Gold draws after its HUD (src/gen12/front.lua)
  local front = opts.front and opts.front.gold(GS)
  hub.after = not front and after or function(self, side)
    if front.waiting then return front.later(safely, after, self, side) end
    return after(self, side)
  end
  hub.safely, hub.state = safely, state
  hub.watch = state.shape and state.shape.watch or nil
  return state
end

-- Red: the battle.overlay hook body for mod.hooks:wrap (state from Badges.install)
function Badges.overlayHook(state)
  local watch = state.shape and state.shape.watch
  return function(next, b, ...)
    local r
    if watch then r = watch(next, b, ...) else r = next(b, ...) end
    local ok, err = pcall(state.overlay, b)
    if not ok and state.log and not state.warned then
      state.warned = true
      state.log:warn("type badge draw failed: %s", tostring(err))
    end
    return r
  end
end

return Badges
