-- Standalone: luajit mods/national_dex_gen3/tests/globals_test.lua (from the gen1recomp root; no
-- cart needed).
--
-- A name read above its `local` line is a global to Lua: always nil, and nothing says so. (The Tera
-- Type's icon was never drawn in the DS games' Summary that way.) No function in the mod's own Lua
-- may read or write a global that Lua, LÖVE or the engine's mod sandbox doesn't have.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local bc, util = require("jit.bc"), require("jit.util")

local ROOT = "mods/national_dex_gen3"
local KNOWN = { love = true }
for name in pairs(_G) do KNOWN[name] = true end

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

-- the unknown globals of a chunk: { "name (line n)", ... }
local function unknown(fn)
  local out = {}
  local function walk(f)
    local pc = 1
    while true do
      local line = bc.line(f, pc)
      if not line then break end
      local name = line:match("G[GS]ET .*\"([%w_]+)\"")
      if name and not KNOWN[name] then out[#out + 1] = name .. " (line " .. util.funcinfo(f, pc).currentline .. ")" end
      pc = pc + 1
    end
    local i = -1
    while true do
      local k = util.funck(f, i)
      if k == nil then break end
      if type(k) == "proto" then walk(k) end
      i = i - 1
    end
  end
  walk(fn)
  return out
end

T.eq(table.concat(unknown(loadstring("local f = function()\n return powers end\nlocal powers = 1")), " "), "powers (line 2)",
  "one read above its local line is found")

local files, checked = { ROOT .. "/main.lua", ROOT .. "/options.lua" }, 0
for _, f in ipairs(listLua(ROOT .. "/src")) do files[#files + 1] = f end
for _, path in ipairs(files) do
  local chunk = loadfile(path)
  if chunk then
    checked = checked + 1
    local found = unknown(chunk)
    if #found > 0 then T.check(false, path .. " uses globals nobody sets: " .. table.concat(found, ", ")) end
  end
end
T.check(checked > 100, "checked " .. checked .. " files")

T.finish("national_dex_gen3 globals")
