-- Standalone: luajit mods/national_dex_gen3/tests/upvalue_test.lua (from the gen1recomp root; no
-- cart needed).
--
-- LuaJIT refuses to compile a function that holds more than 60 upvalues ("function at line N has
-- more than 60 upvalues"), and the mod then fails to load at all. main.lua's game.ready install
-- reached 59 before it was split into steps. This keeps every function in the mod's own Lua
-- (main.lua, options.lua, src/, data/) at or under LIMIT, so a growing function is caught here
-- with room to spare, not by a broken load.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local util = require("jit.util")

local ROOT = "mods/national_dex_gen3"
local LIMIT = 50

-- every .lua file under these, relative to the gen1recomp root
local function listLua(dir)
  local cmd
  if package.config:sub(1, 1) == "\\" then
    cmd = 'dir /s /b /a-d "' .. dir:gsub("/", "\\") .. '\\*.lua" 2>nul'
  else
    cmd = 'find "' .. dir .. '" -name "*.lua" -type f 2>/dev/null'
  end
  local out = {}
  local p = io.popen(cmd)
  if p then
    for line in p:lines() do
      line = line:gsub("\r$", ""):gsub("\\", "/")
      if line ~= "" then out[#out + 1] = line end
    end
    p:close()
  end
  return out
end

-- the most upvalues any function in this chunk holds, and where
local function widest(fn)
  local most, at = 0, nil
  local function walk(f)
    local info = util.funcinfo(f)
    local n = info.upvalues or 0
    if n > most then most, at = n, (info.linedefined or 0) .. "-" .. (info.lastlinedefined or 0) end
    local i = -1
    while true do
      local k = util.funck(f, i)
      if k == nil then break end
      if type(k) == "proto" then walk(k) end
      i = i - 1
    end
  end
  walk(fn)
  return most, at
end

local files = { ROOT .. "/main.lua", ROOT .. "/options.lua" }
for _, sub in ipairs({ "src", "data" }) do
  for _, f in ipairs(listLua(ROOT .. "/" .. sub)) do files[#files + 1] = f end
end
T.check(#files > 100, "found the mod's Lua files (" .. #files .. ")")

local checked, top, topAt = 0, 0, nil
for _, path in ipairs(files) do
  local fh = io.open(path, "rb")
  local src = fh and fh:read("*a")
  if fh then fh:close() end
  -- (data files are big tables: skip any too big to matter, they hold no functions to speak of)
  if src and (#src < 2000000 or not path:find("/data/", 1, true)) then
    local chunk, err = loadstring(src, "@" .. path)
    T.check(chunk ~= nil, path .. " compiles (" .. tostring(err) .. ")")
    if chunk then
      local most, at = widest(chunk)
      checked = checked + 1
      if most > top then top, topAt = most, path .. ":" .. tostring(at) end
      if most > LIMIT then
        T.check(false, ("%s: a function at lines %s holds %d upvalues (keep it at %d or under; LuaJIT's cap is 60)")
          :format(path, tostring(at), most, LIMIT))
      end
    end
  end
end
T.check(checked > 100, "checked " .. checked .. " files")
print(("(the most: %d upvalues, %s)"):format(top, tostring(topAt)))
T.check(top <= LIMIT, "no function holds more than " .. LIMIT .. " upvalues")

T.finish("national_dex_gen3 upvalues")
