-- The cry packs are read whole (a mod reads a file whole: no ranged reads), about 10 MB each, and
-- each cry is sliced out of that string. Kept for good, two or three packs sat in memory all game,
-- which Android feels. So a pack lets its bytes go after a quiet spell (Idle.SECONDS with no cry
-- that needed them; the decoded cries it already made stay cached) and reads them again on the next
-- new cry. The packs of every load live in one weak set on GameVersion (it outlives a game switch),
-- so a Gen 1/2 pack still held by its process-wide cry hook after a switch to Gen 3 is let go too.
-- Swept on map.entered, never per frame.

local Idle = { SECONDS = 180 }

local function now()
  if love and love.timer and love.timer.getTime then return love.timer.getTime() end
  return nil
end
Idle.now = now

local function hub(req)
  local ok, GV = pcall(req or require, "src.core.GameVersion")
  if not (ok and type(GV) == "table") then return nil end
  local set = rawget(GV, "__ndxCryPaks")
  if not set then
    set = setmetatable({}, { __mode = "k" })
    GV.__ndxCryPaks = set
  end
  return set
end

-- a pack's tracker: t.used() when its bytes are read or used, t.release is set by the pack
function Idle.track(req)
  local t = { usedAt = nil, release = nil }
  function t.used() t.usedAt = now() end
  local set = hub(req)
  if set then set[t] = true end
  return t
end

-- let go of every pack idle for Idle.SECONDS or more; returns how many were let go
function Idle.sweep(req, at)
  local set = hub(req)
  at = at or now()
  if not (set and at) then return 0 end
  local n = 0
  for t in pairs(set) do
    if t.usedAt and t.release and at - t.usedAt >= Idle.SECONDS then
      t.usedAt = nil
      if t.release() then n = n + 1 end
    end
  end
  return n
end

-- sweep on this load's map.entered (once per mod object)
local wired = setmetatable({}, { __mode = "k" })
function Idle.listen(mod, req)
  if not (type(mod) == "table" and mod.events and mod.events.on) or wired[mod] then return false end
  wired[mod] = true
  mod.events:on("map.entered", function() pcall(Idle.sweep, req) end)
  return true
end

return Idle
