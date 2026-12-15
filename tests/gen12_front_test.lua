-- src/gen12/front.lua: the type badges and the Stat Hints are drawn over the Pokemon's pictures on
-- Gen 1 / Gen 2, in the game's own draw order and in WoobleView's (field first, HUDs after it).
--   luajit mods/national_dex_gen3/tests/gen12_front_test.lua
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local Front = dofile("mods/national_dex_gen3/src/gen12/front.lua")

local log = {}
local function say(x) log[#log + 1] = x end
local function took() local s = table.concat(log, " "); log = {}; return s end

-- Red's class, its frame in the engine's order (src/battle/BattleState.lua drawClassic)
local BS = {}
BS.drawHUDs = function() say("huds") end
BS.drawZonePass = function() say("zone") end
BS.drawPicsLayer = function() say("pics") end
BS.drawAnimLayer = function() say("anim") end
local function classic(b)
  b:drawHUDs(0); b:drawZonePass(nil, 0, 0); b:drawPicsLayer(); b:drawAnimLayer(true)
end
local front = Front.red(BS)
T.check(front ~= nil and Front.red(BS) == front, "Red: one hub per class")
-- our draw, asked for after the zone pass as the badges and the chips ask
local zone = BS.drawZonePass
BS.drawZonePass = function(self, ...)
  zone(self, ...)
  if front.waiting then front.later(say, "chip") else say("chip") end
end
local b = setmetatable({}, { __index = BS })
classic(b)
T.eq(took(), "huds zone pics chip anim", "Red: over the pictures, under the move's own sprites")
classic(b)
T.eq(took(), "huds zone pics chip anim", "Red: the same on the next frame")
-- WoobleView's Battle Fit: the field without its HUDs, then the HUDs coloured on their own
local function split()
  b.drawHUDs = function() end
  classic(b)
  b.drawHUDs = nil
  b:drawHUDs(0); b:drawZonePass(nil, 0, 0)
end
BS.drawZonePass = function(self, ...)       -- (the badges draw only after the HUDs were drawn)
  zone(self, ...)
  if not rawget(self, "drawHUDs") then
    if front.waiting then front.later(say, "chip") else say("chip") end
  end
end
split()
T.eq(took(), "zone pics anim huds zone chip", "Red, WoobleView: drawn with the HUDs, after the field")
split()
T.eq(took(), "zone pics anim huds zone chip", "Red, WoobleView: the same on the next frame")
classic(b)
T.eq(took(), "huds zone pics chip anim", "Red: and back (the fit turned off)")
b:drawHUDs(0); b:drawZonePass(nil, 0, 0)   -- a frame cut short before its animation layer
took()
classic(b)
T.eq(took(), "huds zone pics chip anim", "Red: a frame cut short leaves nothing behind")
T.check(front.a[1] == nil and front.fn[1] == nil, "Red: no battle is kept once drawn")

-- Gold's class, its HUD in the engine's order (src/ui/gen2/BattleState.lua drawHud)
local GS = {}
GS.drawEnemyHud = function() say("foe") end
GS.drawPics = function() say("pics") end
GS.drawPlayerHud = function() say("mine") end
GS.drawHud = function(self) self:drawEnemyHud(); self:drawPics(); self:drawPlayerHud() end
local gold = Front.gold(GS)
for _, name in ipairs({ "drawEnemyHud", "drawPlayerHud" }) do
  local own = GS[name]
  GS[name] = function(self)
    own(self)
    if gold.waiting then gold.later(say, "chip:" .. name) else say("chip:" .. name) end
  end
end
local g = setmetatable({}, { __index = GS })
g:drawHud()
T.eq(took(), "foe pics chip:drawEnemyHud mine chip:drawPlayerHud", "Gold: the foe's over both pictures")
g.drawEnemyHud = function() end
g.drawPlayerHud = function() end
g:drawHud()
g.drawEnemyHud, g.drawPlayerHud = nil, nil
g:drawEnemyHud(); g:drawPlayerHud()
T.eq(took(), "pics foe chip:drawEnemyHud mine chip:drawPlayerHud", "Gold, WoobleView: drawn with each HUD")
-- a picture layer another mod draws itself (the move animations): still in front at the end
local pics = GS.drawPics
GS.drawPics = function() say("own pics") end
g:drawHud()
T.eq(took(), "foe own pics mine chip:drawEnemyHud chip:drawPlayerHud", "Gold: the pictures drawn another way")
GS.drawPics = pics
g.drawPlayerHud = function() error("boom") end
T.check(not pcall(g.drawHud, g), "Gold: an error in the HUD is passed on")
g.drawPlayerHud = nil
took()
g:drawHud()
T.eq(took(), "foe pics chip:drawEnemyHud mine chip:drawPlayerHud", "Gold: and the next frame is whole")

T.eq(Front.red({}), nil, "a class without the seams: nil (the caller draws at once)")
T.eq(Front.gold({}), nil, "the same on Gold")
T.finish("gen12_front_test")
