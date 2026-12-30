-- Standalone: luajit mods/national_dex_gen3/tests/api3_test.lua
-- (from the gen1recomp root; needs Red and Gold imported). src/api3.lua: WoobleDex is an API 3 mod
-- on every game, nothing it registers is refused without a word, and every callback whose payload
-- holds Pokemon is on the list of those that need the live ones.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")
local root = H.modRoot()
local Api3 = dofile(root .. "/src/api3.lua")
local Callbacks = require("src.mods.UnifiedCallbacks")

-- ------- every name in the source
local catalog = Callbacks.catalog()
local windows = package.config:sub(1, 1) == "\\"
local list = io.popen(windows and ('dir /b /s "' .. root:gsub("/", "\\") .. '\\src\\*.lua"')
  or ('find -L "' .. root .. '/src" -name "*.lua"'))
local files = { root .. "/main.lua" }
for path in list:lines() do files[#files + 1] = path end
list:close()
T.check(#files > 100, "the source is read (" .. #files .. " files)")
local RECORDS = { battle = true, pokemon = true, exp = true, evolution = true, encounter = true, egg = true,
  trade = true, happiness = true, breeding = true, item = true }
-- payloads of these families that hold nothing of the kind, or only the battle (which stays live)
local PLAIN = { ["battle.ended"] = true }
local unknown, copied = {}, {}
for _, path in ipairs(files) do
  local f = io.open(path, "rb")
  local source = f:read("*a")
  f:close()
  for name in source:gmatch('[%(%{%s%[]"([a-z_]+%.[a-z_]+)"') do
    local known = catalog.events[name] or catalog.hooks[name]
    if known and RECORDS[name:match("^[a-z_]+")] and not PLAIN[name]
        and not Api3.LIVE[name] and not Api3.EVERY_FRAME[name] then copied[name] = path end
  end
  for name in source:gmatch('events:on%w*%("([a-z_%.]+)"') do
    if not catalog.events[name] then unknown[name] = path end
  end
  for name in source:gmatch('hooks:wrap%("([a-z_%.]+)"') do
    if not catalog.hooks[name] then unknown[name] = path end
  end
end
for name, path in pairs(copied) do print("  a copy, not the live one:", name, path) end
for name, path in pairs(unknown) do print("  the engine has no", name, path) end
T.eq(next(copied), nil, "every callback with Pokemon in it is in LIVE")
T.eq(next(unknown), nil, "every event and hook is one the engine has")
for name in pairs(Api3.LIVE) do
  T.check(catalog.events[name] or catalog.hooks[name], name .. " is a real name")
end

-- ------- the loaded mod
local Logger = require("src.core.Logger")
for _, version in ipairs({ "red", "gold" }) do
  local refused = {}
  local warn = Logger.warn
  Logger.warn = function(fmt, ...)
    local ok, text = pcall(string.format, fmt, ...)
    if ok and (text:find("unsupported: ", 1, true) or text:find("invalid content", 1, true)) then
      refused[#refused + 1] = text
    end
    return warn(fmt, ...)
  end
  local run = H.load(version)
  Logger.warn = warn
  local mod = run.mods.national_dex_gen3
  T.eq(mod and mod.state, "loaded", version .. ": loads")
  T.eq(mod and mod.manifest.api, 3, version .. ": as an API 3 mod")
  T.eq(refused[1], nil, version .. ": nothing it registers is refused")
  local world = require(run.loader.apiModule("world", run.loader.generation, version))
  for name in pairs(Api3.WORLD) do
    T.eq(type(world[name]), "function", version .. ": the game's own world has " .. name)
  end
  run.release()
end

-- ------- the layer itself
local said
local handle = Api3.loud({ register = function() return nil, "unsupported: x" end, get = function() return 7 end },
  "sprites", { warn = function(_, fmt, ...) said = fmt:format(...) end })
handle:register("A", {})
T.eq(said, "sprites register A: unsupported: x", "a refusal is logged")
T.eq(handle:get("A"), 7, "reads pass through")
local plain = { manifest = { api = 2 } }
T.eq(Api3.new(plain, require), plain, "an API 2 mod object is left alone")
T.finish("national_dex_gen3 API 3")
