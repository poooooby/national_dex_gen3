-- Standalone: luajit mods/national_dex_gen3/tests/ds_ess_anims_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The newer moves' own animations (src/gen4/ess_anims.lua): which moves play one, how long, from both sides, the first
-- of two turns, a power-up on the battlefield, and that the cartridge's moves keep theirs. The pictures themselves:
-- tests/drivers/ds_ess_probe.lua.
package.path = "./?.lua;./?/init.lua;" .. package.path
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
if FIVE then love = setmetatable({}, { __index = require("tests.love_stub") }) else love = love or require("tests.love_stub") end
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/" .. (FIVE and "_gen5.lua" or "_gen4.lua"))
H.boot(GAME)
local game = H.session(true)
local TACKLE, SNORLAX, CHARIZARD = 33, 143, 6

local hub, open, number, b, one, two
if FIVE then
  local Scene, Records = require("src.core.game5.battle.MoveScene"), require("src.world.game5.Records")
  hub = Scene.__ndxEss
  function number(id) return Records.number(game, "move", id) end
  b = H.duel(game, { { SNORLAX, 50, { TACKLE } } }, { { CHARIZARD, 50, { TACKLE } } })
  one, two = b.hero, b.foe
  function open(n, from, to, charging)
    return Scene.open(b, { kind = "hit", source = from, target = to, old = to.hp, move = b:move(n), charge = charging })
  end
else
  local Show, Data = require("src.core.game4.battle.anim.Show"), require("src.core.game4.battle.Data")
  hub = Show.__ndxEss
  local ids = require("src.mods.gen4.Ids").of(game.cart)
  function number(id) return ids:id("move", id) end
  b = H.duel(game.cart, { { SNORLAX, 50, { TACKLE } } }, { { CHARIZARD, 50, { TACKLE } } })
  one, two = b.ally, b.foe
  function open(n, from, to, charging) return Show.new(b, from, to, Data.move(game.cart, n, {}), charging and 0 or 10) end
end
T.check(hub and hub.on, "it runs")
local E = hub.on

-- ------- every newer move has one, on both sides
do
  local seen, bad = 0, nil
  for n, id in pairs(E.names) do
    seen = seen + 1
    for _, foe in ipairs({ false, true }) do
      local found = E.find(n, foe)
      if not found or found.frames < 1 then bad = id end
    end
  end
  T.eq(bad, nil, "each has frames, from either side")
  T.check(seen > (FIVE and 250 or 330), "all of them (" .. seen .. ")")
end

-- ------- one of them
do
  for _, side in ipairs({ { one, two }, { two, one } }) do
    local scene = open(number("MOONBLAST"), side[1], side[2])
    T.check(scene and scene.ndx, "Moonblast plays its own")
    T.eq(scene.found.name, "MOONBLAST", "by name")
    if FIVE then
      T.eq(scene.length, scene.found.frames * 3, "20 frames a second, of 60")
      T.eq(#scene.cues, 0, "with none of the borrowed one's sounds")
      T.eq(scene:at(-0.1), nil, "not before it starts")
      T.eq(scene:at(scene.length / 60 + 0.1), nil, "and not after")
      T.eq(scene:at(0.1), scene.ndx, "but in between")
    else
      T.eq(scene.length, math.ceil(scene.found.frames * 1.5), "20 frames a second, of 30")
      T.eq(#scene.sounds, 0, "with none of the borrowed one's sounds")
      T.check(scene.record[1] and scene.record[scene.length] and not scene.record[scene.length + 1], "a picture for each tick")
      E.step(scene.st, 1e9)
      T.eq(scene.st.frame, scene.st.last - 1, "it runs to its end")
    end
  end
  local scene = open(TACKLE, one, two)
  T.check(scene and not scene.ndx, "the game's own moves keep theirs")
end

-- ------- its backdrop on a battle painted wider than the picture: no gap, and no seam beside the picture
do
  local Core, real = E.Core, love.graphics
  local drawn
  love.graphics = setmetatable({ draw = function(_, _, x, y, _, sx, sy) drawn[#drawn + 1] = { x, y, sx, sy } end }, { __index = real })
  local function paint(x, y, w, h, slides, tall)
    drawn = {}
    Core.drawWide({ w = 256, h = 192, wx = x, wy = y, ww = w, wh = h }, nil, nil, 0, 0, 288, tall, 1.2, slides)
    local left, top, right, bottom, over = 1e9, 1e9, -1e9, -1e9, 0
    for _, d in ipairs(drawn) do
      local x1, y1 = d[3] < 0 and d[1] - 288 or d[1], d[4] < 0 and d[2] - tall or d[2]
      left, top, right, bottom = math.min(left, x1), math.min(top, y1), math.max(right, x1 + 288), math.max(bottom, y1 + tall)
      if d[3] < 0 or d[4] < 0 then over = over + 1 end
      if x1 < 256 and x1 + 288 > 0 and y1 < 192 and y1 + tall > 0 then T.check(d[3] > 0 and d[4] > 0, "the picture's own stays") end
    end
    T.check(left <= x and top <= y and right >= x + w and bottom >= y + h, "it reaches every edge")
    return #drawn, over
  end
  local n, over = paint(-100, 0, 456, 192, false, 192)
  T.eq(n, 3, "one more at each side")
  T.eq(over, 2, "turned over")
  n, over = paint(-100, 0, 456, 192, true, 192)
  T.eq(over, 0, "but not one that slides")
  paint(0, -200, 256, 592, false, 192)
  paint(-400, -200, 1056, 592, false, 144)
  paint(0, 0, 256, 192, false, 144)

  -- (Red's wide layout is wide too, but gives no area: its backdrops stay on its own field)
  drawn = {}
  love.graphics.setColor, love.graphics.rectangle = function() end, function(_, x, y, w, h) drawn[1] = { x, y, w, h } end
  Core.drawPlane(E.state, { wide = true, w = 304, h = 144 }, { solid = true, o = 255, c = { 0, 0, 0, 255 } })
  T.eq(table.concat(drawn[1] or {}, " "), "0 0 304 144", "a plain wide battle's backdrop")

  -- a flash as wide as the picture (a cel, its origin anywhere) goes on to every edge too
  local function spread(x, y, w, h, list, sx, tall)
    drawn = {}
    local wide = { w = 256, h = 192, wx = x, wy = y, ww = w, wh = h }
    local rx = sx < 0 and 156 or 100
    Core.spread(wide, list, list[1], nil, nil, rx, 50, sx, 2, 50, 25, 0, 0, 256, tall)
    local left, top, right, bottom = 0, 0, 256, tall
    for _, d in ipairs(drawn) do
      local x1 = d[3] > 0 and d[1] - 50 * d[3] or d[1] - 78 * -d[3]
      local y1 = d[4] > 0 and d[2] - 50 or d[2] - (tall - 50)
      T.eq((x1 % 256) + (y1 % tall), 0, "each beside the last, without a gap")
      left, top, right, bottom = math.min(left, x1), math.min(top, y1), math.max(right, x1 + 256), math.max(bottom, y1 + tall)
    end
    return #drawn, left <= x and right >= x + w and top <= y and bottom >= y + h
  end
  local flash = { 1, 0, 0, 4 }
  local n, all = spread(-44, 0, 344, 192, { flash }, 2, 192)
  T.check(n == 2 and all, "a flash covers a wide battle")
  n, all = spread(-44, 0, 344, 192, { flash }, -2, 192)
  T.check(n == 2 and all, "also turned over")
  n, all = spread(-300, -60, 856, 312, { flash }, 2, 192)
  T.check(n == 14 and all, "and one wider and taller still")
  T.eq(spread(-44, 0, 344, 192, { flash, { 1, -512, 0, 4 }, { 1, 512, 0, 4 } }, 2, 192), 0, "not one with its own copies beside it")
  T.eq(spread(-44, 0, 344, 192, { flash }, 2, 60), 0, "nor a strip across it")
  love.graphics = real
  local still = E.start(E.find(number("INFERNO_OVERDRIVE"), false, false) or E.commons({ kind = "z", zmove = "INFERNO_OVERDRIVE" }, false)[1],
    { key = 1, side = "player", x = 60, y = 110 }, { key = 2, side = "enemy", x = 190, y = 50 }, function() end, function() end)
  T.check(still.fgSlides and not still.bgSlides, "Inferno Overdrive: only the sheet in front slides")
end

-- ------- the first of two turns
do
  local n = number("SOLAR_BLADE")
  T.check(open(n, one, two).ndx, "Solar Blade as it strikes")
  T.eq(open(n, one, two, true).ndx, nil, "gathers light as the move it borrows")
end

-- ------- a power-up on the battlefield
do
  local function names(row, foe)
    local list = {}
    for _, found in ipairs(E.commons(row, foe) or {}) do list[#list + 1] = found.name end
    return table.concat(list, " ")
  end
  T.eq(names({ kind = "mega" }), "C_MEGAEVOLUTION C_MEGAEVOLUTION2", "Mega Evolution")
  T.eq(names({ kind = "primal", primal = "GROUDON" }), "C_PRIMALGROUDON C_PRIMALGROUDON2", "Primal Groudon")
  T.eq(names({ kind = "primal", primal = "KYOGRE" }), "C_PRIMALKYOGRE C_PRIMALKYOGRE2", "Primal Kyogre")
  T.eq(names({ kind = "ultra" }), "C_ULTRABURST C_ULTRABURST2", "Ultra Burst")
  T.eq(names({ kind = "tera" }, true), "C_TERASTALLIZE", "Terastallizing")
  T.eq(names({ kind = "z" }), "C_ZPOWER", "Z-Power")
  local turned = 0
  local function turn() turned = turned + 1 end
  if FIVE then
    local said, say = {}, b.say
    b.say = function(self, text, e) said[#said + 1] = { text = text, e = e, turned = turned } end
    T.check(E.inPlace(b, one, { kind = "mega" }, turn), "it plays")
    T.eq(#said, 2, "two of them")
    T.eq(said[1].turned .. said[2].turned, "01", "and it changes in between")
    T.eq(require("src.core.game5.battle.MoveScene").open(b, said[2].e).found.name, "C_MEGAEVOLUTION2", "the one asked for")
    b.p.noScene = true
    T.eq(E.inPlace(b, one, { kind = "mega" }, turn), false, "not with the battle scenes off")
    b.p.noScene, b.say = nil, say
  else
    local Animation = require("src.core.game4.battle.Animation")
    local animated, enabled = b.animated, Animation.enabled
    b.animated, Animation.enabled = true, function() return true end
    T.check(E.inPlace(b, one, { kind = "mega" }, turn), "it plays")
    T.eq(turned, 1, "it has changed")
    T.check(Animation.ahead(b, one, 19), "ahead of its line")
    local shows = b.anim.shows
    T.eq(#shows, 2, "two of them")
    T.eq(shows[2].at, shows[1].length, "one after the other")
    T.eq(b.anim.length, shows[1].length + shows[2].length, "to the end")
    T.eq(E.pending, nil, "once")
    b.anim, Animation.enabled = nil, function() return false end
    T.eq(E.inPlace(b, one, { kind = "mega" }, turn), false, "not with the battle scenes off")
    b.animated, Animation.enabled = animated, enabled
  end
end

-- ------- gone with the session
H.close(game)
T.eq(hub.on, nil, "gone with the session")
T.finish("ds_ess_anims " .. GAME)
