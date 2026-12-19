-- Lucidious89's cut-in scenes, from the Deluxe Battle Kit ([005] Mega Evolution.rb, [006] Primal
-- Reversion.rb), [DBK] Z-Power ([008] Z-Move Animation.rb, [010] Ultra Burst Animation.rb) and
-- [DBK] Terastallization ([011] Animations.rb), written out close to line for line on
-- src/gimmicks/timeline.lua. Essentials' screen: 512 x 384, frames of 1/20 s. No engine here: the
-- pictures are named by kind and src/gimmicks/scene.lua draws them.
--
-- ctx (each scene takes what it needs):
--   opposes   the Pokemon is the foe's (it faces the other way; its trainer comes from the right)
--   wild      no trainer (nothing slides in, the Pokemon stands lower)
-- Only the foe's trainer slides in, with their key item: on the player's side the Pokemon stands
-- alone (the player's picture is a back picture, cut off at its waist), its held item over it.
--   ring      the key item the trainer raises (MEGA_RING, Z_RING, TERA_ORB)
--   item      the held item shown over the Pokemon (its Mega Stone, its Z-Crystal)
--   topOld, topNew   how far down its 192-pixel box each picture's art starts (Essentials' findTop)
--   primal    GROUDON | KYOGRE
--   outline, bg   the type's colours ({ r, g, b }: Essentials' pbGetTypeColors)
--   title, upper  the Z-Move's title card and whether it goes at the top
--   tera      the Tera Type (its pattern over the new picture)
-- Each scene: the TL scene, baked; cues "cry" (the new form's cry) and "done".
local TL = nil   -- (src/gimmicks/timeline.lua, handed in: S.use)
local S = {}

S.W, S.H = 512, 384
S.FPS = 20
S.BASE_W, S.BASE_H = 256, 64     -- (Essentials' battle base: the scene's platform)
S.POKE = 192                      -- (a battler's picture: 96 px at Essentials' 2x)

local WHITE = { 255, 255, 255, 255 }
local BLACK = { 0, 0, 0, 255 }
local CLEAR = { 0, 0, 0, 0 }
local OUTLINE = { { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 2, 2 }, { -2, -2 }, { 2, -2 }, { -2, 2 }, { 0, 0 } }

function S.use(timeline) TL = timeline end

-- ------------------------------------------------------------------ DBK's dxSet* helpers

local function setBackdrop(tl, delay)
  local p = tl:pic({ kind = "bg", origin = "topleft", x = 0, y = 0, z = 999 })
  p:setVisible(delay, false)
  return p
end

-- the platforms: the trainer's (offset, off the screen's edge) first when there is a trainer
local function setBases(tl, ctx, delay, xpos, ypos, offset)
  local bases = {}
  if offset then
    local x = ctx.opposes and (S.W + S.BASE_W / 2) or -S.BASE_W / 2
    local b = tl:pic({ kind = "base", origin = "top", x = x, y = ypos - 32, z = 999 })
    b:setVisible(delay, false)
    bases[#bases + 1] = b
  end
  local b = tl:pic({ kind = "base", origin = "top", x = xpos, y = ypos + (offset and 20 or 0), z = 999 })
  b:setVisible(delay, false)
  bases[#bases + 1] = b
  return bases, S.BASE_W
end

-- the trainer, and their key item with an outline (nine pictures: eight tinted, then the item)
local function setTrainerWithItem(tl, ctx, delay, mirror, baseW, color)
  color = color or WHITE
  local offsetX = baseW / 2
  local delta = math.floor(baseW * 0.75)
  local x, endX
  if mirror then x = -offsetX; endX = x + delta else x = S.W + offsetX; endX = x - delta end
  local tr = tl:pic({ kind = "trainer", origin = "bottom", x = x, y = 230, z = 999, mirror = mirror })
  tr:setVisible(delay, false)
  local items = {}
  for _, o in ipairs(OUTLINE) do
    local it = tl:pic({ kind = "item", item = ctx.ring, origin = "bottom", x = endX + o[1], y = 96 + o[2], z = 999 })
    it:setVisible(delay, false)
    it:setOpacity(delay, 0)
    if o[1] ~= 0 or o[2] ~= 0 then it:setColor(delay, color) end
    items[#items + 1] = it
  end
  return tr, items
end

local function pokeXY(offset)
  -- (Battle::Scene.pbBattlerPosition(1, 1): the foe's base, 384, 176)
  return 384 - 128, 176 + 80 + (offset and 20 or 0)
end

local function setPokemon(tl, which, delay, mirror, offset, opacity, zoom)
  local x, y = pokeXY(offset)
  local p = tl:pic({ kind = "poke", which = which, origin = "bottom", x = x, y = y, z = 999, mirror = mirror })
  p:setVisible(delay, false)
  if zoom and zoom ~= 100 then p:setZoom(delay, zoom) end
  if opacity and opacity ~= 100 then p:setOpacity(delay, opacity) end
  return p
end

local function setPokemonWithOutline(tl, which, delay, mirror, offset, color)
  color = color or WHITE
  local x, y = pokeXY(offset)
  local list = {}
  for _, o in ipairs(OUTLINE) do
    local p = tl:pic({ kind = "poke", which = which, origin = "bottom", x = x + o[1], y = y + o[2], z = 999,
                       mirror = mirror, outline = not (o[1] == 0 and o[2] == 0) })
    p:setVisible(delay, false)
    if o[1] ~= 0 or o[2] ~= 0 then p:setColor(delay, color) end
    list[#list + 1] = p
  end
  return list
end

local function setSprite(tl, cell, delay, x, y, origin, opacity, zoom)
  local p = tl:pic({ kind = "cell", cell = cell, origin = origin or "center", x = x, y = y, z = 999 })
  p:setXY(delay, x, y)
  if zoom and zoom ~= 100 then p:setZoom(delay, zoom) end
  if opacity and opacity ~= 100 then p:setOpacity(delay, opacity) end
  p:setVisible(delay, false)
  return p
end

local function setItemWithOutline(tl, item, delay, x, y, color)
  local list = {}
  if not item then return list end
  color = color or WHITE
  for _, o in ipairs(OUTLINE) do
    local p = tl:pic({ kind = "item", item = item, origin = "bottom", x = x + o[1], y = y + o[2], z = 999 })
    p:setVisible(delay, false)
    p:setOpacity(delay, 0)
    if o[1] ~= 0 or o[2] ~= 0 then p:setColor(delay, color) end
    list[#list + 1] = p
  end
  return list
end

local function setTitleWithOutline(tl, cell, cw, ch, delay, upper, color)
  local list = {}
  if not cell then return list end
  color = color or WHITE
  for _, o in ipairs(OUTLINE) do
    local x = (S.W - cw / 2) + o[1]
    local y = (upper and (ch / 2) or (S.H - ch / 2)) + o[2]
    local p = tl:pic({ kind = "cell", cell = cell, origin = "center", x = x, y = y, z = 999 })
    p:setVisible(delay, false)
    p:setZoom(delay, 300)
    p:setOpacity(delay, 0)
    if o[1] ~= 0 or o[2] ~= 0 then p:setColor(delay, color) end
    p:setTone(delay, { 255, 255, 255, 255 })
    list[#list + 1] = p
  end
  return list
end

local function setOverlay(tl, delay)
  local p = tl:pic({ kind = "cell", cell = "burst", origin = "topleft", fill = true, x = 0, y = 0, z = 999 })
  p:setVisible(delay, false)
  p:setOpacity(delay, 0)
  return p
end

local function setParticles(tl, cell, delay, x, y, range, offset)
  local list = {}
  local spots = { { -range, -range }, { range, -range }, { -range, range }, { range, range } }
  for _, s in ipairs(spots) do
    local ox, oy = x + s[1], y + s[2] + (offset and 20 or 0)
    local p = tl:pic({ kind = "cell", cell = cell, origin = "center", x = ox, y = oy, z = 999 })
    p:setVisible(delay, false)
    p:setXY(delay, ox, oy)
    list[#list + 1] = { p, ox, oy }
  end
  return list
end

-- four pictures cut from one (DBK's dxSetParticlesRect, centred on the screen); inwards: they
-- start outside and come in, else they start in the middle and fly out
local function setParticlesRect(tl, cell, delay, width, length, range, offset, inwards, cx, cy)
  local list = {}
  local x, y = cx or S.W / 2, cy or S.H / 2
  local hw, hl = math.floor(width / 2 + 0.5), math.floor(length / 2 + 0.5)
  local parts = {
    { 0, 0, hw, hl, x - range, y - range, -range, -range },
    { hw, 0, width, hl, x + hw + range, y - range, S.W + range, -range },
    { 0, hl, hw, length, x - range, y + hl + range, -range, S.H + range },
    { hw, hl, width, length, x + hw + range, y + hl + range, S.W + range, S.H + range },
  }
  for _, q in ipairs(parts) do
    local p = tl:pic({ kind = "cell", cell = cell, origin = "center", z = 999 })
    p:setVisible(delay, false)
    p:setSrc(delay, q[1], q[2])
    p:setSrcSize(delay, q[3], q[4])
    if inwards then
      local sy = q[6] + (offset and 20 or 0)
      p:setXY(delay, q[5], sy)
      list[#list + 1] = { p, q[5], sy }
    else
      local px, py = x + math.floor(width / 4 + 0.5), y + math.floor(length / 4 + 0.5) + (offset and 20 or 0)
      p:setXY(delay, px, py)
      list[#list + 1] = { p, q[7], q[8] }
    end
  end
  return list
end

local function setSkipButton(tl, delay)
  local p = tl:pic({ kind = "cell", cell = "skip_button", origin = "topleft", x = 0, y = S.H, z = 999 })
  p:setXY(delay, 0, S.H)
  return p
end

local function setFade(tl, delay)
  local p = tl:pic({ kind = "rect", origin = "topleft", x = 0, y = 0, z = 999, color = BLACK })
  p:setOpacity(delay, 0)
  return p
end

-- the particles drawn in to the Pokemon, twice round (shared by Mega, Primal and the Z-Move)
local function particlesIn(parts, delay, cx, cy)
  local rep = delay
  for t = 1, 2 do
    if t > 1 then rep = rep - 4 end
    for i, p in ipairs(parts) do
      local k = i - 1
      p[1]:setVisible(rep + k, true)
      p[1]:moveXY(rep + k, 4, cx, cy)
      rep = p[1]:totalDuration()
      p[1]:setVisible(rep + k, false)
      p[1]:setXY(rep + k, p[2], p[3])
      p[1]:setZoom(rep + k, 100)
      rep = p[1]:totalDuration() - 2
    end
  end
end

-- a picture's last position: what Essentials reads off its sprite (@pictureSprites[s].x)
local function home(p) return p.spec.x or 0, p.spec.y or 0 end

local function eachShake(list, delay, t, dy)
  for _, p in ipairs(list) do
    local x, y = home(p)
    p:moveXY(delay, t, x, y + dy)
    p:moveXY(delay + t, t, x, y - dy)
  end
end

-- ------------------------------------------------------------------ Mega Evolution

function S.mega(ctx)
  local tl = TL.new()
  local delay = 0
  local cx, cy = S.W / 2, S.H / 2
  local trainer = ctx.opposes and not ctx.wild
  local bg = setBackdrop(tl, delay)
  local bases, baseW = setBases(tl, ctx, delay, cx, cy, trainer)
  local trPic, items
  if trainer then trPic, items = setTrainerWithItem(tl, ctx, delay, not ctx.opposes, baseW) end
  local overlay = setOverlay(tl, delay)
  local poke = setPokemon(tl, "old", delay, not ctx.opposes, trainer)
  local _, py = pokeXY(trainer)
  local itemY = py - S.POKE + (ctx.topOld or 40)
  -- (with the foe's trainer only their Mega Ring rises at first: the Mega mark over the Pokemon comes
  -- at the end)
  local stone = setItemWithOutline(tl, (not trainer) and ctx.item or nil, delay, cx, itemY)
  local offY = trainer and cy + 20 or cy
  local orb = setSprite(tl, "mega_orb1", delay, cx, offY, "center", 0, 0)
  local shine = setSprite(tl, "mega_shine", delay, cx, offY)
  local mega = setPokemonWithOutline(tl, "new", delay, not ctx.opposes, trainer)
  mega[#mega]:setColor(delay, WHITE)
  local orb2 = setSprite(tl, "mega_orb2", delay, cx, offY, "center", 0)
  local parts = setParticles(tl, "particle", delay, cx, cy, 200)
  local pulse = setSprite(tl, "pulse", delay, cx, offY, "center", 100, 50)
  local iconY = py - S.POKE + (ctx.topNew or 40) - 20
  local icon = setSprite(tl, "mega_icon", delay, cx, iconY, "bottom", 0)
  local button = setSkipButton(tl, delay)
  local fade = setFade(tl, delay)
  -- the scene fades in
  fade:moveOpacity(delay, 8, 255)
  delay = fade:totalDuration()
  bg:setVisible(delay, true)
  bases[#bases]:setVisible(delay, true)
  poke:setVisible(delay, true)
  fade:moveOpacity(delay, 8, 0)
  delay = fade:totalDuration()
  button:moveDelta(delay, 6, 0, -38)
  button:moveDelta(delay + 36, 6, 0, 38)
  -- the trainer slides in with their base; the Mega Ring rises
  if trainer then
    trPic:setVisible(delay + 4, true)
    bases[1]:setVisible(delay + 4, true)
    local delta = math.floor(baseW * 0.75)
    if ctx.opposes then delta = -delta end
    trPic:moveDelta(delay + 4, 8, delta, 0)
    bases[1]:moveDelta(delay + 4, 8, delta, 0)
    delay = trPic:totalDuration() + 1
    trPic:setSE(delay, "DX Action")
    for _, p in ipairs(items) do
      p:setVisible(delay, true)
      p:moveDelta(delay, 15, 0, -20)
      p:moveOpacity(delay, 15, 255)
      p:moveOpacity(delay + 15, 8, 0)
    end
    delay = trPic:totalDuration()
  end
  -- the Mega Stone rises
  for _, p in ipairs(stone) do
    p:setVisible(delay, true)
    p:moveDelta(delay, 15, 0, -20)
    p:moveOpacity(delay, 15, 255)
    p:moveOpacity(delay + 15, 8, 0)
  end
  -- the field darkens; the Pokemon goes white
  if not trainer then bg:setSE(delay, "DX Action") end
  bg:moveTone(delay, 15, { -200, -200, -200 })
  for _, b in ipairs(bases) do b:moveTone(delay, 15, { -200, -200, -200 }) end
  poke:moveTone(delay, 8, { -255, -255, -255, 255 })
  poke:moveColor(delay + 8, 6, WHITE)
  -- the particles drawn in
  particlesIn(parts, delay, cx, cy)
  local particleEnd = parts[#parts][1]:totalDuration()
  delay = poke:totalDuration() + 4
  -- a white orb takes it in; it cracks; it bursts away
  orb:setVisible(delay, true)
  orb2:setVisible(delay, true)
  orb:setSE(delay, "Anim/Psych Up")
  orb:moveZoom(delay, 12, 100)
  orb:moveOpacity(delay, 12, 255)
  orb2:moveOpacity(particleEnd, 16, 255)
  delay = orb2:totalDuration()
  shine:setVisible(delay, true)
  shine:moveOpacity(delay, 4, 255)
  poke:setVisible(delay, false)
  local t = 0.5
  local ox, oy = home(orb)
  for _ = 1, 16 do
    orb:moveXY(delay, t, ox + 2, oy)
    orb2:moveXY(delay, t, ox + 2, oy)
    orb:moveXY(delay + t, t, ox - 2, oy)
    orb2:moveXY(delay + t, t, ox - 2, oy)
    delay = orb2:totalDuration()
  end
  orb2:setSE(delay, "Anim/fog2")
  orb2:moveZoom(delay, 8, 1000)
  orb2:moveOpacity(delay, 8, 0)
  for _, p in ipairs(mega) do p:setVisible(delay + 6, true) end
  orb:moveZoom(delay + 6, 8, 1000)
  orb:moveOpacity(delay + 6, 8, 0)
  -- a white flash; the Mega's silhouette
  fade:setColor(delay + 4, WHITE)
  fade:moveOpacity(delay + 4, 12, 255)
  delay = fade:totalDuration()
  mega[#mega]:setColor(delay, BLACK)
  fade:moveOpacity(delay, 6, 0)
  fade:setColor(delay + 6, BLACK)
  delay = fade:totalDuration()
  -- revealed: the pulse, the burst, the Mega mark
  overlay:setVisible(delay, true)
  overlay:moveOpacity(delay, 5, 0)
  shine:setVisible(delay, true)
  icon:setVisible(delay, true)
  icon:moveOpacity(delay + 4, 8, 255)
  pulse:setVisible(delay, true)
  pulse:moveZoom(delay, 5, 1000)
  pulse:moveOpacity(delay + 2, 5, 0)
  mega[#mega]:moveColor(delay, 8, CLEAR)
  -- it shakes and cries; the burst flashes; out
  for i = 1, 16 do
    if i > 1 then
      eachShake(mega, delay, t, 2)
      overlay:moveOpacity(delay + t, 2, 160)
      shine:moveOpacity(delay + t, 2, 160)
    else
      tl:cue(delay + t, "cry")
    end
    overlay:moveOpacity(delay + t, 2, 240)
    shine:moveOpacity(delay + t, 2, 240)
    delay = math.max(mega[#mega]:totalDuration(), delay + 2 * t)
  end
  overlay:moveOpacity(delay, 4, 0)
  shine:moveOpacity(delay, 4, 0)
  fade:moveOpacity(delay + 20, 8, 255)
  tl:cue(fade:totalDuration(), "done")
  return tl:bake()
end

-- ------------------------------------------------------------------ Primal Reversion

local PRIMAL_BG = { GROUDON = { 255, 0, 0, 180 }, KYOGRE = { 0, 0, 255, 180 } }

function S.primal(ctx)
  local tl = TL.new()
  local delay = 0
  local cx, cy = S.W / 2, S.H / 2
  local bgColor = PRIMAL_BG[ctx.primal] or { 0, 0, 0, 180 }
  local bg = setBackdrop(tl, delay)
  local bases = setBases(tl, ctx, delay, cx, cy, false)
  local overlay = setOverlay(tl, delay)
  local poke = setPokemon(tl, "old", delay, not ctx.opposes, false)
  local orb = setSprite(tl, "primal_orb_" .. tostring(ctx.primal), delay, cx, cy, "center", 0, 0)
  local shine = setSprite(tl, "shine", delay, cx, cy)
  local primal = setPokemonWithOutline(tl, "new", delay, not ctx.opposes, false)
  primal[#primal]:setColor(delay, WHITE)
  local orb2 = setSprite(tl, "primal_icon_" .. tostring(ctx.primal), delay, cx, cy, "center", 0)
  local parts = setParticles(tl, "particle", delay, cx, cy, 200)
  local pulse = setSprite(tl, "pulse", delay, cx, cy, "center", 100, 50)
  local button = setSkipButton(tl, delay)
  local fade = setFade(tl, delay)
  fade:moveOpacity(delay, 8, 255)
  delay = fade:totalDuration()
  bg:setVisible(delay, true)
  bases[1]:setVisible(delay, true)
  poke:setVisible(delay, true)
  fade:moveOpacity(delay, 8, 0)
  delay = fade:totalDuration()
  button:moveDelta(delay, 6, 0, -38)
  button:moveDelta(delay + 36, 6, 0, 38)
  poke:setSE(delay, "DX Action")
  bg:moveTone(delay, 15, { -200, -200, -200 })
  bases[1]:moveTone(delay, 15, { -200, -200, -200 })
  poke:moveTone(delay, 8, { -255, -255, -255, 255 })
  poke:moveColor(delay + 8, 6, WHITE)
  particlesIn(parts, delay, cx, cy)
  local particleEnd = parts[#parts][1]:totalDuration()
  delay = poke:totalDuration() + 4
  orb:setVisible(delay, true)
  orb2:setVisible(delay, true)
  orb:moveZoom(delay, 8, 100)
  orb:moveOpacity(delay, 8, 255)
  poke:moveOpacity(delay + 8, 4, 0)
  orb2:setSE(particleEnd, "Anim/Scary Face")
  orb2:moveOpacity(particleEnd, 16, 255)
  delay = orb2:totalDuration()
  shine:setVisible(delay, true)
  shine:moveOpacity(delay, 4, 255)
  bg:moveColor(delay, 12, bgColor)
  bases[1]:moveColor(delay, 12, bgColor)
  local t = 0.5
  local ox, oy = home(orb)
  for i = 1, 16 do
    if i == 1 then orb:setSE(delay, "Anim/Wring Out", 100, 60) end
    orb:moveXY(delay, t, ox + 2, oy)
    orb2:moveXY(delay, t, ox + 2, oy)
    orb:moveXY(delay + t, t, ox - 2, oy)
    orb2:moveXY(delay + t, t, ox - 2, oy)
    delay = orb2:totalDuration()
  end
  orb2:setSE(delay, "Anim/Explosion")
  orb2:moveZoom(delay, 8, 1000)
  orb2:moveOpacity(delay, 8, 0)
  for _, p in ipairs(primal) do p:setVisible(delay + 6, true) end
  orb:moveZoom(delay + 6, 8, 1000)
  orb:moveOpacity(delay + 6, 8, 0)
  fade:setColor(delay + 4, bgColor)
  fade:moveOpacity(delay + 4, 12, 255)
  delay = fade:totalDuration()
  primal[#primal]:setColor(delay, BLACK)
  fade:moveOpacity(delay, 6, 0)
  fade:setColor(delay + 6, BLACK)
  delay = fade:totalDuration()
  overlay:setVisible(delay, true)
  overlay:moveOpacity(delay, 5, 0)
  shine:setVisible(delay, true)
  pulse:setVisible(delay, true)
  pulse:moveZoom(delay, 5, 1000)
  pulse:moveOpacity(delay + 2, 5, 0)
  primal[#primal]:moveColor(delay, 8, CLEAR)
  for i = 1, 16 do
    if i > 1 then
      eachShake(primal, delay, t, 2)
      overlay:moveOpacity(delay + t, 2, 160)
      shine:moveOpacity(delay + t, 2, 160)
    else
      tl:cue(delay + t, "cry")
    end
    overlay:moveOpacity(delay + t, 2, 240)
    shine:moveOpacity(delay + t, 2, 240)
    delay = math.max(primal[#primal]:totalDuration(), delay + 2 * t)
  end
  overlay:moveOpacity(delay, 4, 0)
  shine:moveOpacity(delay, 4, 0)
  fade:moveOpacity(delay + 20, 8, 255)
  tl:cue(fade:totalDuration(), "done")
  return tl:bake()
end

-- ------------------------------------------------------------------ Ultra Burst

function S.ultra(ctx)
  local tl = TL.new()
  local delay = 0
  local cx, cy = S.W / 2, S.H / 2
  local bg = setBackdrop(tl, delay)
  local bases = setBases(tl, ctx, delay, cx, cy, false)
  local overlay = setOverlay(tl, delay)
  local shine = setSprite(tl, "shine", delay, cx, cy)
  local poke = setPokemon(tl, "old", delay, not ctx.opposes, false)
  local ultra = setPokemonWithOutline(tl, "new", delay, not ctx.opposes, false)
  local pulse = setSprite(tl, "pulse", delay, cx, cy, "center", 100, 50)
  local icon = setSprite(tl, "ultra_icon", delay, cx, cy, "center", 0)
  local parts = setParticlesRect(tl, "ultra_strobes", delay, 154, 128, 200, false, true)
  local button = setSkipButton(tl, delay)
  local fade = setFade(tl, delay)
  fade:moveOpacity(delay, 8, 255)
  delay = fade:totalDuration()
  bg:setVisible(delay, true)
  bases[1]:setVisible(delay, true)
  poke:setVisible(delay, true)
  fade:moveOpacity(delay, 8, 0)
  delay = fade:totalDuration()
  button:moveDelta(delay, 6, 0, -38)
  button:moveDelta(delay + 26, 6, 0, 38)
  poke:setSE(delay, "DX Action")
  bg:moveTone(delay, 15, { -200, -200, -200 })
  bases[1]:moveTone(delay, 15, { -200, -200, -200 })
  local rep = delay
  for t = 1, 2 do
    if t > 1 then rep = rep - 4 end
    for i, p in ipairs(parts) do
      local k = i - 1
      p[1]:setVisible(rep + k, true)
      p[1]:setXY(rep + k, p[2], p[3])
      p[1]:moveXY(rep + k, 4, cx, cy)
      p[1]:moveZoom(rep + k, 4, 0)
      rep = p[1]:totalDuration()
      p[1]:setVisible(rep + k, false)
      p[1]:setXY(rep + k, p[2], p[3])
      p[1]:setZoom(rep + k, 100)
      rep = p[1]:totalDuration() - 2
    end
  end
  local t = 0.5
  local px, py = home(poke)
  for i = 1, 16 do
    poke:moveXY(delay, t, px, py + 2)
    poke:moveXY(delay + t, t, px, py - 2)
    delay = poke:totalDuration()
    if i == 1 then
      icon:setVisible(delay + 8, true)
      icon:moveOpacity(delay + 8, 16, 255)
      icon:moveZoom(delay + 8, 16, 50)
    end
  end
  poke:moveTone(delay - 8, 2, { 255, 255, 255, 255 })
  fade:setColor(delay + 8, WHITE)
  fade:moveOpacity(delay + 8, 12, 255)
  delay = fade:totalDuration()
  poke:setVisible(delay, false)
  icon:setVisible(delay, false)
  for _, p in ipairs(ultra) do p:setVisible(delay, true) end
  fade:moveOpacity(delay, 6, 0)
  fade:setColor(delay + 6, BLACK)
  delay = fade:totalDuration()
  overlay:setVisible(delay, true)
  shine:setVisible(delay, true)
  pulse:setVisible(delay, true)
  pulse:moveZoom(delay, 5, 1000)
  pulse:moveOpacity(delay + 2, 5, 0)
  for i = 1, 16 do
    if i > 1 then
      eachShake(ultra, delay, t, 2)
      overlay:moveOpacity(delay + t, 2, 160)
      shine:moveOpacity(delay + t, 2, 160)
    else
      tl:cue(delay + t, "cry")
    end
    overlay:moveOpacity(delay + t, 2, 240)
    shine:moveOpacity(delay + t, 2, 240)
    delay = math.max(ultra[#ultra]:totalDuration(), delay + 2 * t)
  end
  overlay:moveOpacity(delay, 4, 0)
  shine:moveOpacity(delay, 4, 0)
  fade:moveOpacity(delay + 20, 8, 255)
  tl:cue(fade:totalDuration(), "done")
  return tl:bake()
end

-- ------------------------------------------------------------------ Z-Move

-- ctx.titleW, ctx.titleH: the title card's size (its cell's full picture)
function S.zmove(ctx)
  local tl = TL.new()
  local delay = 0
  local cx, cy = S.W / 2, S.H / 2
  local trainer = ctx.opposes and not ctx.wild
  local outline = { ctx.outline[1], ctx.outline[2], ctx.outline[3], 255 }
  local bgColor = { ctx.bg[1], ctx.bg[2], ctx.bg[3], 180 }
  local bg = setBackdrop(tl, delay)
  local bases, baseW = setBases(tl, ctx, delay, cx, cy, trainer)
  local trPic, items
  if trainer then trPic, items = setTrainerWithItem(tl, ctx, delay, not ctx.opposes, baseW) end
  local overlay = setOverlay(tl, delay)
  local poke = setPokemonWithOutline(tl, "old", delay, not ctx.opposes, trainer, outline)
  local _, py = pokeXY(trainer)
  local crystal = setItemWithOutline(tl, ctx.item, delay, cx, py - S.POKE + (ctx.topOld or 40))
  local parts = setParticles(tl, "z_particle", delay, cx, cy, 200)
  local offY = trainer and cy + 20 or cy
  local pulse = setSprite(tl, "pulse", delay, cx, offY, "center", 100, 50)
  local title = setTitleWithOutline(tl, ctx.title, ctx.titleW or 512, ctx.titleH or 200, delay, ctx.upper, outline)
  local button = setSkipButton(tl, delay)
  local fade = setFade(tl, delay)
  fade:moveOpacity(delay, 8, 255)
  delay = fade:totalDuration()
  bg:setVisible(delay, true)
  bases[#bases]:setVisible(delay, true)
  poke[#poke]:setVisible(delay, true)
  fade:moveOpacity(delay, 8, 0)
  delay = fade:totalDuration()
  button:moveDelta(delay, 6, 0, -38)
  button:moveDelta(delay + 36, 6, 0, 38)
  if trainer then
    trPic:setVisible(delay + 4, true)
    bases[1]:setVisible(delay + 4, true)
    local delta = math.floor(baseW * 0.75)
    if ctx.opposes then delta = -delta end
    trPic:moveDelta(delay + 4, 8, delta, 0)
    bases[1]:moveDelta(delay + 4, 8, delta, 0)
    delay = trPic:totalDuration() + 1
    trPic:setSE(delay, "DX Action")
    for _, p in ipairs(items) do
      p:setVisible(delay, true)
      p:moveDelta(delay, 15, 0, -20)
      p:moveOpacity(delay, 15, 255)
    end
    delay = trPic:totalDuration()
  end
  if not trainer then bg:setSE(delay, "DX Action") end
  for _, p in ipairs(crystal) do
    p:setVisible(delay, true)
    p:moveDelta(delay, 15, 0, -20)
    p:moveOpacity(delay, 15, 255)
  end
  overlay:setVisible(delay, true)
  overlay:moveOpacity(delay, 30, 255)
  particlesIn(parts, delay, cx, cy)
  bg:moveColor(delay, 15, bgColor)
  bg:moveTone(delay, 15, { -200, -200, -200 })
  for _, b in ipairs(bases) do
    b:moveColor(delay, 15, bgColor)
    b:moveTone(delay, 15, { -200, -200, -200 })
  end
  poke[#poke]:moveTone(delay, 15, { 255, 255, 255, 255 })
  delay = poke[#poke]:totalDuration()
  local t = 0.5
  for _ = 1, 16 do
    eachShake(poke, delay, t, 2)
    delay = poke[1]:totalDuration()
  end
  fade:setColor(delay, WHITE)
  fade:moveOpacity(delay, 12, 255)
  delay = fade:totalDuration()
  overlay:setVisible(delay, false)
  if trainer then for _, p in ipairs(items) do p:setVisible(delay, false) end end
  for _, p in ipairs(crystal) do p:setVisible(delay, false) end
  for _, p in ipairs(poke) do p:setVisible(delay, true) end
  poke[#poke]:moveTone(delay, 6, { 0, 0, 0, 0 })
  fade:moveOpacity(delay, 6, 0)
  fade:setColor(delay + 6, BLACK)
  delay = fade:totalDuration()
  if #title > 0 then
    title[#title]:setSE(delay, "Z-Move Title")
    for _, p in ipairs(title) do
      p:setVisible(delay, true)
      p:moveOpacity(delay, 4, 255)
      p:moveZoom(delay, 4, 100)
    end
    delay = title[#title]:totalDuration()
    for _ = 1, 16 do
      for _, p in ipairs(title) do
        local x, y = home(p)
        p:moveXY(delay, t, x + 8, y)
        p:moveXY(delay + t, t, x - 8, y)
      end
      delay = title[#title]:totalDuration()
    end
    for _, p in ipairs(title) do local x, y = home(p); p:moveXY(delay, t, x, y) end
    pulse:setVisible(delay, true)
    pulse:moveZoom(delay, 5, 1000)
    pulse:moveOpacity(delay + 2, 5, 0)
    for _, p in ipairs(title) do
      local x, y = home(p)
      p:setXY(delay, x + 8, y)
      p:setTone(delay, { 0, 0, 0, 0 })
    end
    delay = title[#title]:totalDuration()
  end
  fade:moveOpacity(delay + 20, 8, 255)
  tl:cue(fade:totalDuration(), "done")
  return tl:bake()
end

-- ------------------------------------------------------------------ Terastallization

function S.tera(ctx)
  local tl = TL.new()
  local delay = 0
  local cx, cy = S.W / 2, S.H / 2
  local trainer = ctx.opposes and not ctx.wild
  local outline = { ctx.outline[1], ctx.outline[2], ctx.outline[3], 255 }
  local bgColor = { ctx.bg[1], ctx.bg[2], ctx.bg[3], 180 }
  local bg = setBackdrop(tl, delay)
  local bases, baseW = setBases(tl, ctx, delay, cx, cy, trainer)
  local trPic, items
  if trainer then trPic, items = setTrainerWithItem(tl, ctx, delay, not ctx.opposes, baseW) end
  local overlay = setOverlay(tl, delay)
  local offY = trainer and cy + 20 or cy
  local shine = setSprite(tl, "shine", delay, cx, offY)
  shine:setColor(delay, outline)
  local poke = setPokemon(tl, "old", delay, not ctx.opposes, trainer)
  local tera = setPokemonWithOutline(tl, "new", delay, not ctx.opposes, trainer, outline)
  tera[#tera].spec.pattern = ctx.tera
  local crystals = {}
  for i = 1, 3 do crystals[i] = setSprite(tl, "tera_crystal_" .. i, delay, cx, offY, "center", 100, 0) end
  local shards = setParticlesRect(tl, "tera_crystal_4", delay, 154, 166, 100, trainer)
  local pulse = setSprite(tl, "tera_pulse", delay, cx, offY, "center", 100, 50)
  local icon = setSprite(tl, "tera_icon", delay, cx, offY, "center", 0, 50)
  local shine2 = setSprite(tl, "tera_shine", delay, cx, offY)
  local button = setSkipButton(tl, delay)
  local fade = setFade(tl, delay)
  fade:moveOpacity(delay, 8, 255)
  delay = fade:totalDuration()
  bg:setVisible(delay, true)
  bases[#bases]:setVisible(delay, true)
  poke:setVisible(delay, true)
  fade:moveOpacity(delay, 8, 0)
  delay = fade:totalDuration()
  button:moveDelta(delay, 6, 0, -38)
  button:moveDelta(delay + 36, 6, 0, 38)
  if trainer then
    trPic:setVisible(delay + 4, true)
    bases[1]:setVisible(delay + 4, true)
    local delta = math.floor(baseW * 0.75)
    if ctx.opposes then delta = -delta end
    trPic:moveDelta(delay + 4, 8, delta, 0)
    bases[1]:moveDelta(delay + 4, 8, delta, 0)
    delay = trPic:totalDuration() + 1
    trPic:setSE(delay, "Anim/Saint7", 100, 90)
    for _, p in ipairs(items) do
      p:setVisible(delay, true)
      p:moveDelta(delay, 15, 0, -20)
      p:moveOpacity(delay, 15, 255)
    end
    delay = trPic:totalDuration()
  end
  if not trainer then bg:setSE(delay, "Anim/Saint7", 100, 90) end
  bg:moveColor(delay, 15, bgColor)
  bg:moveTone(delay, 15, { -200, -200, -200 })
  for _, b in ipairs(bases) do
    b:moveColor(delay, 15, bgColor)
    b:moveTone(delay, 15, { -200, -200, -200 })
  end
  poke:moveTone(delay, 15, { 255, 255, 255, 255 })
  icon:setVisible(delay + 4, true)
  icon:moveOpacity(delay + 4, 8, 255)
  icon:moveZoom(delay + 8, 16, 200)
  icon:moveOpacity(delay + 8, 16, 0)
  delay = poke:totalDuration()
  for i = 3, 1, -1 do
    local p = crystals[i]
    p:setVisible(delay, true)
    p:setSE(delay, "Anim/Sword2", 100, 80)
    p:moveZoom(delay, 2, 100)
    delay = p:totalDuration()
    delay = delay + ((i == 3) and 4 or 1)
  end
  delay = crystals[1]:totalDuration()
  poke:setVisible(delay, false)
  local t = 0.5
  for _ = 1, 16 do
    for _, p in ipairs(crystals) do
      local x, y = home(p)
      p:moveXY(delay, t, x + 2, y)
      p:moveXY(delay + t, t, x - 2, y)
    end
    delay = crystals[1]:totalDuration()
  end
  fade:setColor(delay - 8, WHITE)
  fade:moveOpacity(delay - 8, 12, 255)
  delay = fade:totalDuration()
  if trainer then for _, p in ipairs(items) do p:setVisible(delay, false) end end
  for _, p in ipairs(crystals) do p:setVisible(delay, false) end
  icon:setVisible(delay, false)
  shine:setVisible(delay, true)
  for _, p in ipairs(tera) do p:setVisible(delay, true) end
  fade:moveOpacity(delay, 6, 0)
  fade:setColor(delay + 6, BLACK)
  shine2:setVisible(delay + 1, true)
  for i, p in ipairs(shards) do
    p[1]:setVisible(delay + 1, true)
    if i == 1 then p[1]:setSE(delay, "Anim/Earth1", 100, 80) end
    p[1]:moveXY(delay + 1, 4, p[2], p[3])
    p[1]:setVisible(delay + 5, false)
  end
  delay = fade:totalDuration()
  overlay:setVisible(delay, true)
  overlay:moveOpacity(delay, 5, 0)
  pulse:setVisible(delay, true)
  pulse:setSE(delay, "Anim/Ice5", 100, 80)
  pulse:moveZoom(delay, 5, 1000)
  pulse:moveOpacity(delay + 2, 5, 0)
  for i = 1, 6 do
    if i > 1 then
      eachShake(tera, delay, t, 2)
      overlay:moveOpacity(delay, 2, 160)
      shine:moveOpacity(delay, 2, 160)
      shine2:moveOpacity(delay, 2, 160)
      delay = overlay:totalDuration()
    else
      delay = pulse:totalDuration()
      overlay:setOpacity(delay, 255)
      shine:setOpacity(delay, 255)
      shine2:setOpacity(delay, 255)
      tl:cue(delay, "cry")
    end
    overlay:moveOpacity(delay + t, 2, 240)
    shine:moveOpacity(delay + t, 2, 240)
    shine2:moveOpacity(delay + t, 2, 240)
  end
  overlay:moveOpacity(delay, 4, 0)
  shine:moveOpacity(delay, 4, 0)
  shine2:moveOpacity(delay, 4, 0)
  fade:moveOpacity(delay + 20, 8, 255)
  tl:cue(fade:totalDuration(), "done")
  return tl:bake()
end

return S
