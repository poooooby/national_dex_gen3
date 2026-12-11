-- Standalone: luajit mods/national_dex_gen3/tests/hook_slot_test.lua [game]
-- (from the gen1recomp root; the second half needs the cart imported, default emerald).
--
-- src/hook_slot.lua: a per-frame hook is wrapped only while it has work (the engine's call into a
-- wrapped hook makes garbage every call). Checked against the engine's own Hooks chain, then on a
-- loaded game: none of the per-frame hooks are held by this mod while nothing needs them.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Hooks = require("src.mods.Hooks")
local Slot = dofile("mods/national_dex_gen3/src/hook_slot.lua")

local function modOn(hooks, owner)
  return { hooks = { wrap = function(_, name, fn, priority) return hooks:wrap(name, fn, priority, owner) end } }
end
local function count(hooks, name)
  return hooks.chains[name] and #hooks.chains[name] or 0
end

do -- on / off
  local hooks = Hooks.new()
  local calls = 0
  local s = Slot.new(modOn(hooks, "me"), "render.hud", function(nextFn, ...) calls = calls + 1; return nextFn(...) end)
  T.check(not s:held(), "a new slot holds nothing")
  T.check(s:on(), "on() wraps")
  T.check(s:on(), "on() again says yes")
  T.eq(count(hooks, "render.hud"), 1, "but wraps once")
  hooks:call("render.hud", function() end)
  T.eq(calls, 1, "the wrap runs")
  s:off()
  T.check(not s:held(), "off() lets go")
  T.eq(hooks.chains["render.hud"], nil, "and the chain is gone (the engine stops calling into it)")
  hooks:call("render.hud", function() end)
  T.eq(calls, 1, "nothing runs while off")
  s:off()
  T.check(not s:held(), "off() twice is harmless")
  T.check(s:on(), "on() after off()")
  T.eq(count(hooks, "render.hud"), 1, "wraps again")
  hooks:call("render.hud", function() end)
  T.eq(calls, 2, "and runs again")
end

do -- an engine whose wrap gives back no remover: held for good
  local wraps = 0
  local mod = { hooks = { wrap = function() wraps = wraps + 1 end } }
  local s = Slot.new(mod, "input.step", function(nextFn, ...) return nextFn(...) end)
  T.check(s:on(), "on() with no remover")
  T.check(s:held(), "is held")
  s:off()
  T.check(s:held(), "off() can't take it away, so it stays held")
  s:on()
  T.eq(wraps, 1, "and on() never wraps it twice")
end

do -- no hooks at all
  local s = Slot.new({}, "render.hud", function() end)
  T.check(not s:on(), "on() without hooks says no")
  T.check(not s:held(), "and holds nothing")
end

do -- off() from inside the callback, after next() returned: the link after it still runs
  local hooks = Hooks.new()
  local order = {}
  local s
  s = Slot.new(modOn(hooks, "me"), "input.step", function(nextFn, ...)
    order[#order + 1] = "slot"
    local r = nextFn(...)
    s:off()
    return r
  end, 10)
  hooks:wrap("input.step", function(nextFn, ...) order[#order + 1] = "other"; return nextFn(...) end, 5, "other")
  s:on()
  local ran = 0
  hooks:call("input.step", function() ran = ran + 1 end)
  T.eq(table.concat(order, ","), "slot,other", "the wrap after ours ran on the call that let go")
  T.eq(ran, 1, "and so did the game's own")
  T.eq(count(hooks, "input.step"), 1, "only the other mod's link is left")
  order = {}
  hooks:call("input.step", function() ran = ran + 1 end)
  T.eq(table.concat(order, ","), "other", "the next call skips ours")
end

do -- a wrap that throws is the engine's to report; on() passes it on
  local mod = { hooks = { wrap = function() error("no such hook") end } }
  local s = Slot.new(mod, "render.nope", function() end)
  T.check(not pcall(s.on, s), "on() raises the engine's refusal")
  T.check(not s:held(), "and holds nothing")
end

-- ---- on a loaded game: nothing per frame is held while nothing needs it
local game = arg[1] or "emerald"
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local okData, data = pcall(H.gen3Data, game)
if okData and data then
  local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
  T.eq(#run.errors, 0, game .. ": loads clean (" .. tostring(run.errors[1]) .. ")")
  run.loader.events:emit("game.ready", {})
  local function ours(name)
    local n = 0
    for _, e in ipairs(run.loader.hooks.chains[name] or {}) do
      if e.owner == "national_dex_gen3" then n = n + 1 end
    end
    return n
  end
  for _, name in ipairs({ "render.hud", "input.pointer", "input.wheel" }) do
    T.eq(ours(name), 0, game .. ": " .. name .. " is not held after game.ready")
  end
else
  print("(skipped the loaded-game checks: " .. game .. " is not imported)")
end

T.finish("national_dex_gen3 hook slots")
