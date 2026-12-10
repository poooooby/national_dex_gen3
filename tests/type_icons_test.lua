-- Standalone: luajit mods/national_dex_gen3/tests/type_icons_test.lua (from the gen1recomp root;
-- reads the engine's own Ruby/Sapphire/Emerald summary sources, no cart needed).
--
-- src/type_icons.lua re-runs the summary screen's source on the live module so a FAIRY type
-- draws its own icon. That must keep every OTHER function as it was, another mod's wraps
-- included (OmniUI wraps the screen's input, page and detail once, at its load; when they were
-- thrown away its Summary could not turn past MOVES), share the screen's state, and leave the
-- module untouched when the copy fails.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.modkit")

local function slurp(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local here = (arg[0]:gsub("\\", "/"):match("^(.*)/") or ".")
local TypeIcons = assert(loadfile(here .. "/../src/type_icons.lua"))()

-- the engine's own files: every edit found exactly once, and the result compiles
for which, screen in pairs(TypeIcons.SCREENS) do
  local real = slurp(screen.path)
  T.check(real ~= nil, which .. ": the engine's summary source is readable")
  if real then
    local patched = TypeIcons.patch(real, which)
    T.check(patched ~= nil, which .. ": every edit matches the engine source")
    if patched then T.check(loadstring(patched, "@" .. which) ~= nil, which .. ": the patched source compiles") end
  end
end

-- stand-ins with the same lines
local STUBS = {
  rse = [[
local RseSummary = {}
local st = { contest = false }
RseSummary._st = st
local m = { moveTypes = {} }
local function drawFrame(entry, frame, x, y) DRAWN[#DRAWN + 1] = frame end
local function drawTypeIcon(m, typeId, x, y)
  drawFrame(m.moveTypes, typeId, x, y)
end
local function drawMoves(cm, i)
  drawTypeIcon(m, 18 + (cm and cm.category or 0), 85, 32 + (i - 1) * 16)
end
function RseSummary.handleInput() st.contest = true; return "engine" end
function RseSummary.page() return st.contest and "contest" or "battle" end
function RseSummary.draw(typeId) drawTypeIcon(m, typeId, 0, 0); drawMoves({ category = 1 }, 1) end
return RseSummary
]],
  rs = [[
local Policy = { PAGE = {}, MODE = {} }
local S = {isMenu = true, open = false, PAGE = Policy.PAGE, MODE = Policy.MODE, policy = Policy}
local function typeIcon(index, x, y)
  index = tonumber(index) or require("src.core.game3.battle.types").ID[index]
  DRAWN[#DRAWN + 1] = index
end
function S.handleInput() S._page = "contest"; return "engine" end
function S.draw(typeId)
  typeIcon(typeId, 0, 0)
  local contestPage, c, def, y = true, { category = 1 }, { type = typeId }, 0
  typeIcon(contestPage and c.category + 18 or def.type, 87, y)
end
return S
]],
}

local log = { info = function() end, warn = function() end }
for which, stub in pairs(STUBS) do
  local screen = TypeIcons.SCREENS[which]
  -- the engine's module, then another mod's wrap on its input (as OmniUI's)
  local live = assert(loadstring(stub, "@" .. which))()
  local engineInput, engineDraw = live.handleInput, live.draw
  live.handleInput = function(...) return "wrapped:" .. engineInput(...) end
  local wrapped = live.handleInput
  local st = live._st
  -- the copy runs as a mod's chunk does: its `require` is the mod's
  local function sandbox(module)
    local env = setmetatable({ require = function(name) if name == screen.module then return module end end },
      { __index = _G })
    return env, function(src, name)
      local f, e = loadstring(src, name)
      if f then setfenv(f, env) end
      return f, e
    end
  end
  local function opts(source)
    local env, load = sandbox(live)
    return { which = which, log = log, load = load, env = env, read = function() return source end,
      require = env.require }
  end
  T.check(TypeIcons.patch(stub, which) ~= nil, which .. ": the stand-in has every line the patch edits")
  local ok = TypeIcons.install(opts(stub))
  T.eq(ok, true, which .. ": installs")
  T.check(live.handleInput == wrapped, which .. ": another mod's wrap of the input is kept")
  T.eq(live.handleInput(), "wrapped:engine", which .. ": and still reaches the screen's own input")
  T.check(live.draw ~= engineDraw, which .. ": draw comes from the patched copy")
  if which == "rse" then
    T.check(live._st == st, "rse: the copy shares the screen's state")
    T.eq(live.page(), "contest", "rse: the state the input set is the state the screen reads")
  end
  rawset(_G, "DRAWN", {})
  live.draw(18)
  T.check(DRAWN[1] ~= 18, which .. ": a FAIRY Pokemon does not draw frame 18 (the COOL icon)")
  T.eq(DRAWN[#DRAWN], 19, which .. ": a contest category still draws its own frame")
  rawset(_G, "DRAWN", {})
  live.draw(3)
  T.eq(DRAWN[1], 3, which .. ": other types draw as before")
  T.eq(TypeIcons.install(opts(stub)), true, which .. ": a second install changes nothing")
  T.check(live.handleInput == wrapped, which .. ": still the wrap after a second install")

  -- a copy that breaks while running leaves every function as it was
  local broken = assert(loadstring(stub, "@" .. which))()
  local bInput, bDraw = broken.handleInput, broken.draw
  local envB, loadB = sandbox(broken)
  local okB = TypeIcons.install({ which = which, log = log, load = loadB, env = envB,
    read = function() return (stub:gsub("\nreturn [%w]+\n$", "\nerror('boom')\n")) end,
    require = envB.require })
  T.eq(okB, false, which .. ": a copy that errors is refused")
  T.check(broken.handleInput == bInput and broken.draw == bDraw, which .. ": and the module is as it was")
end
rawset(_G, "DRAWN", nil)

T.finish("national_dex_gen3 summary type icons")
