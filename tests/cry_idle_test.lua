-- Standalone: luajit mods/national_dex_gen3/tests/cry_idle_test.lua (from the gen1recomp root; no
-- cart needed).
--
-- The cry packs (about 10 MB each, read whole) let their bytes go after a quiet spell and read
-- them again on the next cry not decoded yet (src/cry_idle.lua); the battle animations' sound file
-- goes at the battle's end (src/ess_core.lua Core.dropSounds).
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local ROOT = "mods/national_dex_gen3/"

-- a fake clock and a fake LOVE audio stack: decoding is a table with the bytes it was given
local clock = 0
love = {
  timer = { getTime = function() return clock end },
  filesystem = { newFileData = function(bytes, name) return { bytes = bytes, name = name } end },
  sound = { newSoundData = function(fd) return { from = fd.bytes } end },
}

-- GameVersion stand-in: the weak set of packs lives on it
local GV = {}
package.loaded["src.core.GameVersion"] = GV
local req = require

local Idle = dofile(ROOT .. "src/cry_idle.lua")
local Art = dofile(ROOT .. "src/gen12/art.lua")

-- a mod whose read counts how often the pack is read
local reads = 0
local listeners = {}
local mod = {
  read = function(_, file) reads = reads + 1; return "OggS" .. string.rep("x", 60) end,
  events = { on = function(_, name, fn) listeners[name] = listeners[name] or {}; table.insert(listeners[name], fn) end },
}
local function emit(name) for _, fn in ipairs(listeners[name] or {}) do fn({}) end end

T.check(Idle.listen(mod, req), "the sweep listens on map.entered")
T.check(not Idle.listen(mod, req), "once per mod")

local index = { [1090] = { 0, 20 }, [1091] = { 20, 20 }, [1092] = { 40, 20 } }
local pack = Art.pack(mod, index, nil, nil, Idle.track(req))
T.check(pack.sound(1090) ~= nil, "a cry decodes")
T.eq(reads, 1, "the pack is read once")
T.check(pack.held(), "and held")
pack.sound(1091)
T.eq(reads, 1, "a second cry slices the same bytes")

clock = 100
emit("map.entered")
T.check(pack.held(), "100 s later it is still held")
pack.sound(1092)                 -- a cry at 100 s: the quiet spell starts again
clock = 100 + Idle.SECONDS - 1
emit("map.entered")
T.check(pack.held(), "a cry keeps it")
clock = 100 + Idle.SECONDS
emit("map.entered")
T.check(not pack.held(), "a quiet spell of " .. Idle.SECONDS .. " s lets the bytes go")

T.check(pack.sound(1090) ~= nil, "a cry already decoded still plays")
T.eq(reads, 1, "without reading the pack")
T.check(not pack.held(), "and the bytes stay gone")
-- the cache was bounded at Art.CACHE_CAP; drop one so the next ask decodes
local fresh = Art.pack(mod, index, nil, nil, Idle.track(req))
T.check(fresh.sound(1091) ~= nil, "a cry not decoded yet")
T.eq(reads, 2, "reads the pack again")

-- a pack of another load (a Gen 1/2 pack after a switch to Gen 3) is swept by any load's listener
local other = { read = mod.read, events = { on = function() end } }
local stale = Art.pack(other, index, nil, nil, Idle.track(req))
stale.sound(1090)
clock = clock + Idle.SECONDS
T.eq(Idle.sweep(req), 2, "one sweep lets go of every idle pack, this load's and another's")
T.check(not stale.held() and not fresh.held(), "both")

-- Gen 3's pack (src/cry_art.lua) through Audio.playCry
package.loaded["src.core.game3.audio"] = { playCry = function() return "cart" end, _sfxVolume = 1 }
love.audio = { newSource = function(sd) return { play = function() end, setVolume = function() end } end }
local CryArt = dofile(ROOT .. "src/cry_art.lua")
local function load(path)
  if path == "data/cries.lua" then return { [1090] = { 0, 20 } } end
  if path == "src/cry_idle.lua" then return Idle end
end
local function soundDataStub() return { getDuration = function() return 1 end } end
love.sound.newSoundData = function(fd) local sd = soundDataStub(); sd.from = fd.bytes; return sd end
local readsBefore = reads
T.check(CryArt.install(mod, load, {}), "Gen 3's cry wrap installs")
local Audio = package.loaded["src.core.game3.audio"]
T.eq(Audio.playCry(1090), true, "a new species cries")
T.eq(reads, readsBefore + 1, "reading the pack once")
clock = clock + Idle.SECONDS
T.check(Idle.sweep(req) >= 1, "and the sweep lets Gen 3's pack go too")
T.eq(Audio.playCry(1090), true, "its decoded cry still plays")
T.eq(reads, readsBefore + 1, "with no new read")
T.eq(Audio.playCry(25), "cart", "a cart species is untouched")

-- the battle animations' sound file
local Core = dofile(ROOT .. "src/ess_core.lua")
local state = { sources = { a = { stop = function() end } }, soundBytes = string.rep("o", 100) }
Core.dropSounds(state)
T.eq(next(state.sources), nil, "the battle's end drops the decoded sounds")
T.eq(state.soundBytes, nil, "and the sound file's bytes")

T.finish("national_dex_gen3 cry packs let go")
