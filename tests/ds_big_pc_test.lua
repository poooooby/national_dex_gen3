-- Standalone: luajit mods/national_dex_gen3/tests/ds_big_pc_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The Bigger PC on the DS games (src/gen4/big_pc.lua): the Boxes past the game's own are there while the PC is open and in
-- this mod's part of the save otherwise, so what the game writes is a save it takes; no Pokémon is ever lost or doubled.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
local loader = game.mods
local X = loader.exports.national_dex_gen3
local OWN, ALL = FIVE and 24 or 18, FIVE and 40 or 42
local Storage = require(FIVE and "src.core.game5.Storage" or "src.core.game4.boxes.Storage")
local Serializer = require("src.core.SaveSerializer")

local function mon(n)
  if FIVE then
    local m = game.battle.data:mon(504, 5, nil, nil, 1000 + n)
    m.hp = m.maxHp
    return m
  end
  return { species = 16, level = 5, moves = { 33 }, pp = {}, pid = 1000 + n, ability = 0, ivs = { 1, 2, 3, 4, 5, 6 }, ot = "Ethan", otId = 1 }
end
local p
if FIVE then p = H.player(game)
else
  p = H.duel(game.cart, { { 155, 5, { 33 } } }, { { 16, 5, { 33 } } }).player
  game.player = p
end
loader.modSave = loader.modSave or {}
local function own() return loader.modSave.national_dex_gen3 end

-- every Pokémon there is, by its personality -> how many times
local function census()
  local out, n = {}, 0
  local function add(m) out[m.pid] = (out[m.pid] or 0) + 1; n = n + 1 end
  if FIVE then for _, box in pairs(p.boxes) do for _, m in pairs(box) do add(m) end end
  else for _, m in ipairs(p.box) do add(m) end end
  local e = own() and own().boxes
  if e and e.mons then
    if FIVE then for _, box in pairs(e.mons) do for _, m in pairs(box) do add(m) end end
    else for _, m in ipairs(e.mons) do add(m) end end
  end
  for pid, times in pairs(out) do if times > 1 then T.check(false, pid .. " is there " .. times .. " times") end end
  return n
end
local function put(box, slot, m)
  if FIVE then p.boxes[box] = p.boxes[box] or {}; p.boxes[box][slot] = m
  else m.pcSlot = (box - 1) * 30 + slot; p.box[#p.box + 1] = m end
end
local function at(box, slot)
  if FIVE then return p.boxes[box] and p.boxes[box][slot] end
  for _, m in ipairs(p.box) do if m.pcSlot == (box - 1) * 30 + slot then return m end end
end
local function normal()
  if FIVE then
    for box in pairs(p.boxes) do if box > OWN then return false end end
  else for _, m in ipairs(p.box) do if (m.pcSlot or 1) > OWN * 30 then return false end end end
  for _, field in ipairs({ "boxNames", "boxWallpapers" }) do
    for box in pairs(p[field] or {}) do if tonumber(box) > OWN then return false end end
  end
  return (p.activeBox or 1) <= OWN and Storage.boxes == OWN
end

T.eq(X.boxes.count(), ALL, "so many Boxes")
T.check(normal(), "a game's own until the PC opens")
put(1, 1, mon(1))
T.eq(X.boxes.open(), true, "opened")
T.eq(Storage.boxes, ALL, "all of them are there")
T.eq(X.boxes.open(), false, "once is enough")
put(ALL, 30, mon(2))
put(OWN + 1, 1, mon(3))
p.boxNames, p.boxWallpapers, p.activeBox = { ["2"] = "OWN", [tostring(ALL)] = "LAST" }, { [tostring(ALL)] = 3 }, ALL
T.eq(X.boxes.close(), true, "closed")
T.check(normal(), "the save is a normal one")
T.eq(p.boxNames["2"], "OWN", "with its own names")
T.eq(census(), 3, "nobody is gone")
T.check(Serializer.decode(Serializer.encode(own())) ~= nil, "what is kept can be written")
X.boxes.open()
T.eq((at(ALL, 30) or {}).pid, 1002, "back in its place")
T.eq((at(OWN + 1, 1) or {}).pid, 1003, "and the other")
T.eq(p.boxNames[tostring(ALL)], "LAST", "the name")
T.eq(p.boxWallpapers[tostring(ALL)], 3, "the wallpaper")
T.eq(p.activeBox, ALL, "and the Box that was open")
-- somebody writes in between
local seen
do
  local name = FIVE and "src.core.game5.Persistence" or "src.core.Game4"
  local M = require(name)
  local hub = require(FIVE and "src.core.game5.menu.Boxes" or "src.core.game4.field.PC").__ndxBoxes
  T.eq(hub.on.apart(function(a) seen = normal() return a, nil, 7 end, 5), 5, "a write goes through " .. (M and "" or ""))
  T.eq(seen, true, "and sees a normal save")
  T.eq(Storage.boxes, ALL, "then the PC goes on")
  local ok = pcall(hub.on.apart, function() error("disk") end)
  T.check(not ok and Storage.boxes == ALL, "also when it fails")
end
X.boxes.close()
T.eq(census(), 3, "still three")

-- ------- full
for box = 1, OWN do for slot = 1, 30 do if not at(box, slot) and not (FIVE and p.boxes[box] and p.boxes[box][slot]) then put(box, slot, mon(box * 100 + slot)) end end end
local total = census()
T.eq(total, OWN * 30 + 2, "every Box of the game's own is full")
loader.events:emit("battle.started", { battle = {} })
T.eq(at(OWN, 30), nil, "the last one makes room")
T.eq(census(), total, "and is not gone")
X.boxes.open()
T.eq((at(OWN + 1, 2) or {}).pid, 1000 + OWN * 100 + 30, "it is in the next free place")
X.boxes.close()
put(OWN, 30, mon(9000))
loader.events:emit("map.entered", {})
T.eq(at(OWN, 30), nil, "again and again")
T.eq(census(), total + 1, "with everybody")

-- ------- the option
loader.modOptions.national_dex_gen3 = { big_pc = false }
T.eq(X.boxes.count(), OWN, "off: the game's own")
T.eq(X.boxes.open(), false, "and nothing joins them")
put(OWN, 30, mon(9001))
loader.events:emit("map.entered", {})
T.check(at(OWN, 30), "nor moves over")
T.eq(census(), total + 2, "who was there waits")
loader.modOptions.national_dex_gen3 = { big_pc = true }

-- ------- the PC itself
if FIVE then
  local Boxes = require("src.core.game5.menu.Boxes")
  local View = require("src.core.game5.menu.BoxView")
  loader.events:emit("map.entered", {})
  local co = coroutine.create(function() return Boxes.open(game, "move") end)
  local ok, err = coroutine.resume(co)
  T.check(ok, "it opens " .. tostring(err))
  T.eq(game.service.boxes, ALL, "with all of them in its list")
  T.eq(View.name(game, ALL), "LAST", "a name of one")
  T.eq(View.name(game, ALL - 1), "BOX " .. ALL - 1, "and without")
  -- left as it is: another adventure begins
  local old = p
  p = H.player(game)
  loader.events:emit("map.entered", {})
  T.eq(Storage.boxes, OWN, "one that is left with its PC open leaves nothing behind")
  T.check(old ~= p, "a new one")
else
  local PC = require("src.core.game4.field.PC")
  loader.events:emit("map.entered", {})
  local closed
  local ok, pc = pcall(PC.new, game, function() closed = true end, 2)
  T.check(ok, "it opens " .. tostring(ok and "" or pc))
  if ok then
    local store = pc.store
    T.eq(Storage.boxes, ALL, "with all of them")
    T.eq(store:name(ALL - 1, game.dialogue), "LAST", "a name of one")
    T.eq(store:name(ALL - 2, game.dialogue), "BOX " .. ALL - 1, "and without")
    store.active = OWN
    local box = store:firstEmpty()
    T.eq(box, OWN, "a free place past the game's own")
    T.eq(store:count(OWN), 4, "who is in the first of ours")
    pc.onClose()
    T.eq(closed, true, "closed as ever")
  end
end
T.check(normal(), "and the save is a normal one")
H.close(game)
T.finish("national_dex_gen3 DS bigger PC")
