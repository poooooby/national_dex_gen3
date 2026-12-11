-- Standalone: luajit mods/national_dex_gen3/tests/item_art_test.lua (from the gen1recomp root;
-- no cart needed).
--
-- The Bag icons (src/item_art.lua): a wrap of each Bag chrome's drawItemIcon. An evolution item
-- (900) draws its cell of the atlas, an Exp. Candy (950) the picture `extra` hands over (asked
-- first), any other id falls through to the game's own draw, and installing twice adds no second
-- wrap. The Bag chrome modules and love.graphics are stand-ins: this runs without a window.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local ROOT = "mods/national_dex_gen3"

-- ------- stand-ins: love.graphics records what is drawn; two Bag chromes record their own draws
local drawn
local function newImage(name, w, h)
  return { name = name, setFilter = function() end, getDimensions = function() return w, h end,
           getWidth = function() return w end, getHeight = function() return h end }
end
_G.love = {
  graphics = {
    newImage = function(path) return newImage(path, 480, 96) end,
    newQuad = function(x, y, w, h) return { x = x, y = y, w = w, h = h } end,
    setColor = function() end,
    draw = function(img, quad, x, y) drawn[#drawn + 1] = { img = img, quad = quad, x = x, y = y } end,
  },
}
local origCalls
local frlg = { drawItemIcon = function(id) origCalls[#origCalls + 1] = { "frlg", id } return "game" end }
local rse = { drawItemIcon = function(id) origCalls[#origCalls + 1] = { "rse", id } return "game" end }
package.loaded["src.ui.game3.bag_chrome"] = frlg
package.loaded["src.ui.game3.rse.bag_chrome"] = rse
local function reset() drawn, origCalls = {}, {} end

local ItemArt = dofile(ROOT .. "/src/item_art.lua")
local mod = { path = ROOT }
local function load(rel) return dofile(ROOT .. "/" .. rel) end
local candy = newImage("candy XS", 24, 24)
local extraAsked = 0
local function extra() extraAsked = extraAsked + 1 return { [950] = candy } end

local frlgOrig, rseOrig = frlg.drawItemIcon, rse.drawItemIcon
T.eq(ItemArt.install(mod, load, extra), 2, "installs over both Bag chromes (FRLG and RSE)")
T.check(frlg.drawItemIcon ~= frlgOrig and rse.drawItemIcon ~= rseOrig, "both draws are wrapped")

local cells = load("data/item_icons.lua")
T.check(cells.cells[900] ~= nil, "item 900 (Dawn Stone) has an atlas cell")

-- an evolution item: its cell of the atlas
for _, chrome in ipairs({ { "frlg", frlg }, { "rse", rse } }) do
  reset()
  chrome[2].drawItemIcon(900, 10, 20)
  local d = drawn[1]
  T.eq(#drawn, 1, chrome[1] .. ": 900 is drawn once")
  T.check(d and d.img.name:find("assets/items/icons.png", 1, true), chrome[1] .. ": from the evolution items' atlas")
  T.check(d and d.quad.x == cells.cells[900].x and d.quad.y == cells.cells[900].y and d.quad.w == 24,
    chrome[1] .. ": its own 24 x 24 cell")
  T.check(d and d.x == 10 and d.y == 20, chrome[1] .. ": where the Bag asked")
  T.eq(#origCalls, 0, chrome[1] .. ": the game's draw is not asked")
end

-- an Exp. Candy: the picture `extra` hands over, the whole of it
for _, chrome in ipairs({ { "frlg", frlg }, { "rse", rse } }) do
  reset()
  local before = extraAsked
  chrome[2].drawItemIcon(950, 0, 0)
  T.check(extraAsked > before, chrome[1] .. ": 950 asks `extra` first")
  T.check(drawn[1] and drawn[1].img == candy, chrome[1] .. ": and draws its picture")
  T.check(drawn[1] and drawn[1].quad.w == 24 and drawn[1].quad.h == 24, chrome[1] .. ": the whole picture")
  T.eq(#origCalls, 0, chrome[1] .. ": the game's draw is not asked")
end

-- an id this mod has no icon for: the game's own draw
for _, chrome in ipairs({ { "frlg", frlg }, { "rse", rse } }) do
  reset()
  local out = chrome[2].drawItemIcon(1, 0, 0)
  T.eq(#drawn, 0, chrome[1] .. ": a cart item (1) draws nothing of ours")
  T.check(origCalls[1] and origCalls[1][1] == chrome[1] and origCalls[1][2] == 1,
    chrome[1] .. ": it falls through to the game's draw")
  T.eq(out, "game", chrome[1] .. ": and the game's answer comes back")
end

-- a second install (another game.ready, the editor): no wrap over the wrap
local frlgWrap, rseWrap = frlg.drawItemIcon, rse.drawItemIcon
T.eq(ItemArt.install(mod, load, extra), 0, "a second install reaches nothing")
T.check(frlg.drawItemIcon == frlgWrap and rse.drawItemIcon == rseWrap, "and adds no second wrap")
reset()
frlg.drawItemIcon(900, 0, 0)
T.eq(#drawn, 1, "900 is still drawn once")

package.loaded["src.ui.game3.bag_chrome"], package.loaded["src.ui.game3.rse.bag_chrome"] = nil, nil
T.finish("national_dex_gen3 item art")
