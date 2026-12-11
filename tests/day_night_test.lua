-- Standalone: luajit mods/national_dex_gen3/tests/day_night_test.lua (from the gen1recomp root;
-- needs Pokemon FireRed imported under firered/).
--
-- The Day & Night look (src/day_night.lua, src/clock.lua, the day_night option): which time of
-- day an hour is, which maps are graded, that the grade is decided on entering an area (eased on
-- a walking route change, at once on a warp), and the draw seam -- the world blit goes through a
-- scratch canvas and the shader, the UI blit is untouched, the wrap stays outermost when another
-- mod wraps blitCanvas later, and battles (no world pass) are never graded. love.graphics and
-- the Renderer are stubs: this runs without a window.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")

-- ------- the option

local data = H.gen3Data()
local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
local row
for _, r in ipairs(run.loader.optionSchemas.national_dex_gen3 or {}) do
  if r.key == "day_night" then row = r end
end
T.check(row ~= nil and row.type == "toggle", "the mod defines a day_night toggle")
T.check(row and #row.label <= 14, "its label fits the Mod Manager (14 characters)")
T.eq(row and row.default, true, "on by default")

-- ------- the hours

local Clock = dofile("mods/national_dex_gen3/src/clock.lua")
local bands = {
  [0] = "night", [3] = "night", [4] = "morning", [9] = "morning", [10] = "afternoon",
  [16] = "afternoon", [17] = "evening", [19] = "evening", [20] = "night", [23] = "night",
}
for hour, want in pairs(bands) do
  T.eq(Clock.phaseOf(hour), want, string.format("%02d:00 is %s", hour, want))
end
for h = 0, 23 do
  if (Clock.phaseOf(h) == "night") ~= (h >= 20 or h < 4) then T.check(false, "night matches isNight at " .. h) end
end
local Rtc = require("src.core.game3.rtc")
do
  local enabled, calc, host = Rtc.enabled, Rtc.calcLocalTime, Rtc.hostInfo
  Rtc.enabled = function() return true end
  Rtc.calcLocalTime = function() return { hours = 21 } end
  Rtc.hostInfo = function() return { hour = 13 } end
  T.eq(Clock.phase({}, "game"), "night", "a cart clock at 21:00, Clock Source In-game: night")
  T.eq(Clock.phase({}, "device"), "afternoon", "the device at 13:00, Clock Source Device: afternoon")
  Rtc.enabled = function() return false end
  T.eq(Clock.phase({}, "game"), "afternoon", "no cart clock (FireRed): the device, whatever the source")
  Rtc.enabled, Rtc.calcLocalTime, Rtc.hostInfo = enabled, calc, host
end

-- ------- stubs: love.graphics records what is drawn; a Renderer with blitCanvas / endFrame

local log = {}
local function rec(...) log[#log + 1] = table.concat({ ... }, " ") end
local canvasTarget, shaderSet, sent = nil, nil, {}
local function newCanvas(name, w, h)
  return { name = name, getWidth = function() return w end, getHeight = function() return h end,
           getDPIScale = function() return 1 end }
end
local screenW, screenH = 960, 640
local shaderObj = { send = function(_, k, v) sent[k] = type(v) == "table" and { v[1], v[2], v[3] } or v end }
local timeNow = 100
love = {
  timer = { getTime = function() return timeNow end },
  graphics = {
    newShader = function() return shaderObj end,
    newCanvas = function(w, h) rec("newCanvas", w, h) return newCanvas("scratch", w, h) end,
    getCanvas = function() return canvasTarget end,
    setCanvas = function(c) canvasTarget = c rec("setCanvas", c and c.name or "screen") end,
    getDimensions = function() return screenW, screenH end,
    getDPIScale = function() return 1 end,
    getScissor = function() return nil end, setScissor = function() end,
    clear = function() rec("clear") end,
    getShader = function() return shaderSet end,
    setShader = function(s) shaderSet = s end,
    getBlendMode = function() return "alpha", "alphamultiply" end, setBlendMode = function(m) rec("blend", m) end,
    getColor = function() return 1, 1, 1, 1 end, setColor = function() end,
    push = function() end, pop = function() end, origin = function() end,
    draw = function(img) rec("draw", img.name, shaderSet and "shaded" or "plain", canvasTarget and canvasTarget.name or "screen") end,
    rectangle = function() rec("rect") end,
  },
}

local Renderer = { worldCanvas = newCanvas("world", 240, 160), canvas = newCanvas("ui", 240, 160), worldActive = true }
function Renderer:blitCanvas(canvas) love.graphics.draw(canvas) end
function Renderer:endFrame()
  if self.worldActive and not self.tilted then self:blitCanvas(self.worldCanvas) end
  self:blitCanvas(self.canvas)
end
function Renderer:frameRects() return { vux = 0, vuy = 0, vuw = screenW, vuh = screenH } end

local mapType, enabled, phase = 3, true, "night"
local stubs = {
  ["src.render.Renderer"] = Renderer,
  ["src.core.game3.map"] = { currentDef = function() return { mapType = mapType } end },
}
local GameVersion = require("src.core.GameVersion")
GameVersion.set("emerald")
local DayNight = dofile("mods/national_dex_gen3/src/day_night.lua")
local function frame()
  log = {}
  Renderer:endFrame()
  return table.concat(log, "\n")
end

T.check(DayNight.install({ require = function(n) return stubs[n] or require(n) end,
  enabled = function() return enabled end, phase = function() return phase end }), "installs on the Renderer")
T.eq(DayNight.current, "night", "a route at night: the night grade")

-- ------- the draw seam

local f = frame()
T.check(f:find("setCanvas scratch", 1, true) and f:find("draw world plain scratch", 1, true),
  "the world blit is drawn into the scratch canvas")
T.check(f:find("draw scratch shaded screen", 1, true), "and the scratch onto the screen through the shader")
T.check(f:find("draw ui plain screen", 1, true), "the UI (menus, text) is drawn plain on top")
T.eq(sent.sat, DayNight.PHASES.night.sat, "the night saturation reaches the shader")
T.eq(sent.gain and sent.gain[3], DayNight.PHASES.night.gain[3], "and its gain")
T.check(not frame():find("newCanvas", 1, true), "the scratch canvas is made once, not every frame")

Renderer.worldActive = false
f = frame()
T.check(not f:find("scratch", 1, true) and not f:find("rect", 1, true), "a battle or full-screen menu (no world pass) is never graded")
Renderer.worldActive = true

-- another game in the same run: the wraps stay on the Renderer, but grade nothing there
for _, other in ipairs({ "red", "yellow", "gold", "crystal" }) do
  GameVersion.set(other)
  f = frame()
  T.check(not f:find("scratch", 1, true) and not f:find("shaded", 1, true) and f:find("draw world plain screen", 1, true),
    "switched to " .. other .. " without restarting: its world is drawn as it is")
end
Renderer.tilted = true
f = frame()
T.check(not f:find("blend multiply", 1, true), "nor overlaid in tilt")
Renderer.tilted = nil
GameVersion.set("emerald")
f = frame()
T.check(f:find("draw scratch shaded screen", 1, true), "back on Emerald: graded again")

-- another mod (gen3-hd-sprites) wraps blitCanvas after us: we go back on the outside
local inner = Renderer.blitCanvas
Renderer.blitCanvas = function(self, canvas, ...)
  if canvas == self.worldCanvas then rec("hd sprites", canvasTarget and canvasTarget.name or "screen") end
  return inner(self, canvas, ...)
end
f = frame()
T.check(f:find("hd sprites scratch", 1, true), "a later blitCanvas wrap (HD sprites) draws inside our grade")
local _, shadedCount = f:gsub("draw scratch shaded", "")
T.eq(shadedCount, 1, "and the world is graded once, not twice")

-- ------- when it changes: entering an area

mapType = 8
DayNight.refresh({ map = { mapType = 8 }, via = "warp" })
T.eq(DayNight.current, "afternoon", "indoors: the game's own look")
T.check(not frame():find("scratch", 1, true), "and nothing is graded")
for _, t in ipairs({ 4, 7, 9 }) do
  T.eq(DayNight.phaseFor(t, true, "night"), "afternoon", "map type " .. t .. " (cave / unknown / secret base) is never graded")
end
for _, t in ipairs({ 1, 2, 3, 5, 6 }) do
  T.eq(DayNight.phaseFor(t, true, "evening"), "evening", "map type " .. t .. " (outdoors) is graded")
end

phase = "evening"
DayNight.refresh({ map = { mapType = 3 }, via = "warp" })
T.eq(DayNight.grade().gain[3], DayNight.PHASES.evening.gain[3], "a warp switches at once")

phase = "night"
DayNight.refresh({ map = { mapType = 3 }, via = "connection" })
local g0 = DayNight.grade().gain[3]
T.eq(g0, DayNight.PHASES.evening.gain[3], "walking across a route border starts from the old grade")
timeNow = timeNow + DayNight.EASE / 2
DayNight.step()
local half = DayNight.grade().gain[3]
T.check(half > DayNight.PHASES.evening.gain[3] and half < DayNight.PHASES.night.gain[3], "eases halfway after half the time")
timeNow = timeNow + DayNight.EASE
DayNight.step()
T.eq(DayNight.grade().gain[3], DayNight.PHASES.night.gain[3], "and arrives")

phase = "afternoon"
DayNight.refresh({ map = { mapType = 3 }, via = "warp" })
T.check(not frame():find("scratch", 1, true), "afternoon is the game's own look: nothing extra is drawn")

mapType, phase, enabled = 3, "night", false
DayNight.refresh(nil)
T.eq(DayNight.current, "afternoon", "option off: the game's own look")
enabled = true
DayNight.refresh(nil)
T.eq(DayNight.current, "night", "option on again: back to the time of day")

-- the overlay (tilt draws the world without blitCanvas): multiply + add before the UI
Renderer.tilted = true
f = frame()
T.check(f:find("blend multiply", 1, true) and f:find("blend add", 1, true), "tilt: the world gets the overlay before the UI")
Renderer.tilted = nil

-- ------- another load in the same run: Red / Blue / Yellow's copy (src/gen12/main.lua)
-- The renderer keeps one set of wraps; the copy installed last answers, for its own games only.
local endFrameBefore = Renderer.endFrame
local outdoorRed = true
local DayNightRed = dofile("mods/national_dex_gen3/src/day_night.lua")
T.check(DayNightRed.install({ require = function(n) return stubs[n] or require(n) end,
  generations = { [1] = true }, outdoor = function() return outdoorRed end,
  enabled = function() return true end, phase = function() return "evening" end }), "a Red copy installs")
T.eq(Renderer.endFrame, endFrameBefore, "no second end-of-frame wrap: the hub's one stays")
GameVersion.set("red")
DayNightRed.refresh(nil)
T.eq(DayNightRed.current, "evening", "Red outdoors in the evening: the evening grade")
f = frame()
T.check(f:find("draw scratch shaded screen", 1, true), "Red's overworld is graded by its own copy")
outdoorRed = false
DayNightRed.refresh(nil)
T.eq(DayNightRed.current, "afternoon", "indoors (Red's own outdoor test says no): the game's look")
outdoorRed = true
DayNightRed.refresh(nil)
GameVersion.set("emerald")
f = frame()
T.check(not f:find("shaded", 1, true), "Emerald is not graded by Red's copy")
GameVersion.set("gold")
f = frame()
T.check(not f:find("shaded", 1, true), "nor Gold")

-- ------- the hub holds the last copy weakly: a copy whose mod is gone (another game) is collected
do
  local hub = Renderer.__ndxDayNightHub
  local held = setmetatable({}, { __mode = "v" })
  do
    local Dropped = dofile("mods/national_dex_gen3/src/day_night.lua")
    Dropped.install({ require = function(n) return stubs[n] or require(n) end, generations = { [2] = true },
      enabled = function() return true end, phase = function() return "night" end })
    held.module = Dropped
  end
  T.check(hub.ref and hub.ref.impl ~= nil, "the copy installed last answers")
  collectgarbage("collect")
  collectgarbage("collect")
  T.eq(held.module, nil, "a copy nobody holds any more is collected (the Renderer does not keep it)")
  T.eq(hub.ref.impl, nil, "and the hub lets go of it")
  GameVersion.set("red")
  f = frame()
  T.check(not f:find("shaded", 1, true) and f:find("draw world plain screen", 1, true),
    "with no copy the wraps pass the frame through")
  -- the next game's copy (a game switch) installs and answers
  T.check(DayNightRed.install({ require = function(n) return stubs[n] or require(n) end,
    generations = { [1] = true }, outdoor = function() return true end,
    enabled = function() return true end, phase = function() return "evening" end }), "the next game's copy installs")
  f = frame()
  T.check(f:find("draw scratch shaded screen", 1, true), "and grades its game again")
end

-- ------- the option and the clock source, from the mod menu (main.lua's own copy)
-- mod.options_changed for day_night / clock_source re-decides the grade at once.
do
  local Rtc3 = require("src.core.game3.rtc")
  local enabledR, calcR, hostR = Rtc3.enabled, Rtc3.calcLocalTime, Rtc3.hostInfo
  Rtc3.enabled = function() return true end                 -- Emerald: a cart clock
  Rtc3.calcLocalTime = function() return { hours = 21 } end -- in-game: night
  Rtc3.hostInfo = function() return { hour = 13 } end       -- the device: afternoon
  local loadedBefore = {}
  for name, stub in pairs(stubs) do loadedBefore[name] = package.loaded[name]; package.loaded[name] = stub end
  GameVersion.set("emerald")
  mapType = 3
  run.loader.modOptions.national_dex_gen3 = { day_night = true, clock_source = "game" }
  run.loader.events:emit("game.ready", {})
  local function shaded() return frame():find("draw scratch shaded screen", 1, true) ~= nil end
  T.check(shaded(), "the mod's own copy: outdoors, the cart clock at 21:00, graded night")
  local function change(key, value)
    run.loader.modOptions.national_dex_gen3[key] = value
    run.loader.events:emit("mod.options_changed", { mod = "national_dex_gen3", key = key, value = value })
  end
  change("day_night", false)
  T.check(not shaded(), "mod.options_changed day_night off: the game's own look at once")
  change("day_night", true)
  T.check(shaded(), "day_night on again: graded again")
  change("clock_source", "device")
  T.check(not shaded(), "mod.options_changed clock_source device: the device's 13:00, the game's own look")
  change("clock_source", "game")
  T.check(shaded(), "clock_source back to in-game: night again")
  for name in pairs(stubs) do package.loaded[name] = loadedBefore[name] end
  Rtc3.enabled, Rtc3.calcLocalTime, Rtc3.hostInfo = enabledR, calcR, hostR
end

T.finish("national_dex_gen3 day & night")
