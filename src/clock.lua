-- The one place this mod reads a clock: which hour it is for the time-of-day
-- rules (Midnight Lycanroc, the day and night Alcremie creams, the friendship
-- day/night evolutions).
--
-- Two sources:
--   "device"  the real-world time of the machine (Rtc.hostInfo(nil): os.date,
--             plus the engine's test overrides such as POKEPORT_RTC)
--   "game"    the cart's own clock (Rtc.calcLocalTime), which is the device time
--             shifted by whatever the player set in-game. Only Ruby, Sapphire and
--             Emerald have one (Rtc.enabled); on FireRed and LeafGreen a "game"
--             request falls back to the device clock, so those games always use it.
-- Night is 20:00-04:00 and day is every other hour; dusk is the hour 19:00-20:00
-- (part of the day, the last hour before night). These are the evolutions' hours. The
-- overworld tint (src/day_night.lua) reads Clock.exactHours and has hours of its own,
-- SuperVoxel69's, shared with Papermon.

local Clock = {}

local NIGHT_BEGIN, NIGHT_END = 20, 4
local DUSK_BEGIN = 19
local AFTERNOON_BEGIN, EVENING_BEGIN = 10, 17

local function rtc()
  local ok, Rtc = pcall(require, "src.core.game3.rtc")
  return ok and type(Rtc) == "table" and Rtc or nil
end

function Clock.deviceHour()
  local Rtc = rtc()
  if Rtc and type(Rtc.hostInfo) == "function" then
    local ok, info = pcall(Rtc.hostInfo, nil)
    if ok and type(info) == "table" and tonumber(info.hour) then return tonumber(info.hour) end
  end
  return tonumber(os.date("*t").hour)
end

-- the device's hour with its minutes as a fraction, 0 <= h < 24
function Clock.deviceTime()
  local Rtc = rtc()
  if Rtc and type(Rtc.hostInfo) == "function" then
    local ok, info = pcall(Rtc.hostInfo, nil)
    if ok and type(info) == "table" and tonumber(info.hour) then
      return tonumber(info.hour) + (tonumber(info.minute) or 0) / 60
    end
  end
  local t = os.date("*t")
  return t.hour + t.min / 60
end

-- the hour with its minutes as a fraction, 0 <= h < 24; the same clock as Clock.hours
function Clock.exactHours(session, source)
  if source ~= "device" then
    local Rtc = rtc()
    if Rtc and Rtc.enabled(session) then
      local t = Rtc.calcLocalTime(session)
      local hours = tonumber(t.hours)
      if hours then return (hours + (tonumber(t.minutes) or 0) / 60) % 24 end
    end
  end
  return Clock.deviceTime() % 24
end

-- 0-23. source: "game" (also nil) or "device".
function Clock.hours(session, source)
  if source ~= "device" then
    local Rtc = rtc()
    if Rtc and Rtc.enabled(session) then
      local hours = tonumber(Rtc.calcLocalTime(session).hours)
      if hours then return hours end
    end
  end
  return Clock.deviceHour()
end

function Clock.isNight(session, source)
  local hours = Clock.hours(session, source)
  return hours >= NIGHT_BEGIN or hours < NIGHT_END
end

function Clock.isDusk(session, source)
  local hours = Clock.hours(session, source)
  return hours >= DUSK_BEGIN and hours < NIGHT_BEGIN
end

-- "morning" | "afternoon" | "evening" | "night" for an hour 0-23 (night as isNight)
function Clock.phaseOf(hours)
  if hours >= NIGHT_BEGIN or hours < NIGHT_END then return "night" end
  if hours < AFTERNOON_BEGIN then return "morning" end
  if hours < EVENING_BEGIN then return "afternoon" end
  return "evening"
end

function Clock.phase(session, source)
  return Clock.phaseOf(Clock.hours(session, source))
end

return Clock
