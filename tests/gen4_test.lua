-- Standalone: luajit mods/national_dex_gen3/tests/gen4_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The Gen 4 beta on the engine's real loader, cartridge object and save code; save files live in
-- memory. New species build and fight, and a save holding them opens with AND without the mod.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")

local GAME = arg and arg[1] or "heartgold"
local MOD = "mods/national_dex_gen3"
local function disk(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local body = f:read("*a")
  f:close()
  return body
end

-- the mod from disk, everything else in memory
local files = {}
local fs = {
  read = function(path) return files[path] or (path:sub(1, #MOD) == MOD and disk(path)) or nil end,
  write = function(path, body) files[path] = body; return true end,
  remove = function(path) files[path] = nil; return true end,
  createDirectory = function() return true end,
  getInfo = function(path)
    if path == "mods" or path == MOD then return { type = "directory" } end
    local body = files[path] or path:sub(1, #MOD) == MOD and disk(path)
    return body and { type = "file", size = #body } or nil
  end,
  getDirectoryItems = function(path) return path == "mods" and { "national_dex_gen3" } or {} end,
}
fs.load = function(path) return load(assert(fs.read(path)), "@" .. path) end
love.filesystem = fs

require("src.core.GameVersion").set(GAME)
local SaveData = require("src.core.SaveData")
SaveData.portableFs = function() return fs end
SaveData.persistenceFs = function() return fs end
local Serializer = require("src.core.SaveSerializer")
local Cart = require("src.import.gen4.Cart")
local DSHost = require("src.mods.DSHost")
local Runtime = require("src.mods.Runtime")
local Profile = require("src.core.game4.Profile")
local SaveCheck = require("src.core.game4.SaveCheck")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Portrait = require("src.core.game4.battle.Portrait")

local function newCart()
  return Cart.new(function(path) return assert(disk(GAME .. "/" .. Cart.fileFor(path)), path) end, GAME)
end
local world = { canStand = function() return true end, setPlayer = function() end,
  resetObjects = function() end, restore = function() end }

-- a session, with the mod or without it
local function session(modded)
  local game = { version = GAME, cart = newCart(), world = world, player = nil }
  world.cart = game.cart
  if modded then DSHost.start(game, GAME) end
  return game
end
local function close(game)
  if game.mods then
    Runtime.emit("session.ending", { game = game })
    DSHost.close(game)
  end
end
local function deep(a, b, path)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b, path end
  for k, v in pairs(a) do
    local ok, at = deep(v, b[k], path .. "." .. tostring(k))
    if not ok then return false, at end
  end
  for k in pairs(b) do if a[k] == nil then return false, path .. "." .. tostring(k) end end
  return true
end
local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

-- ------- loading
local game = session(true)
local record = game.mods and game.mods.mods.national_dex_gen3
T.check(record and record.state == "loaded", "the mod loads on HeartGold (" .. tostring(record and (record.error or record.state)) .. ")")
T.eq(game.mods and #game.mods.errors or -1, 0, "with no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
if not (record and record.state == "loaded") then T.finish("national_dex_gen3 Gen 4 beta") return end

-- ------- the battle's HP boxes: badges and chips
do
  local Widgets = require("src.core.game4.battle.Widgets")
  local Battle = require("src.core.game4.battle.Battle")
  local hub = Widgets.__ndxBattle
  T.check(hub and hub.on, "the badges and Stat Hints are installed")
  local seen = {}
  hub.drawBadge = function(id, x, y) seen[#seen + 1] = id .. "@" .. x .. "," .. y end
  hub.drawChip = function(text) seen[#seen + 1] = text end
  local gfx = love.graphics
  love.graphics = setmetatable({ draw = function() end, setColor = function() end }, { __index = gfx })
  local function box(where, x, y)
    seen = {}
    Widgets.level({ levels = { [2] = {}, [0] = {}, [1] = {} }, number = function() end }, { level = 5, ratio = 255 }, x, y, where)
    return table.concat(seen, " ")
  end
  local mine = { primary = 14, secondary = 10, stages = {} }
  local battle = setmetatable({ phase = "choose", ally = mine, foe = { primary = 11, secondary = 11, stages = { defense = -1 } },
    allies = {}, foes = {}, mons = function(self) return { self.ally, self.foe } end, actions = {} }, { __index = Battle })
  hub.battle = battle
  T.eq(box("battle.player", 216, 104), "14@126,94 10@118,102", "yours: Psychic and Fire, left of the box")
  T.eq(box("battle.enemy", 66, 28), "11@113,19 DEF 0.67x", "the foe's: one Water badge, and its Defense down")
  battle.phase = "turn"
  mine.stages.attack = 2
  T.eq(box("battle.player", 216, 104), "14@126,94 10@118,102", "Swords Dance shows nothing while it plays")
  battle._casualties = function() return true end
  battle:_advance()
  T.eq(box("battle.player", 216, 104), "14@126,94 10@118,102 ATK 2x", "and ATK 2x once it has")
  mine.stages = {}
  T.eq(box("battle.player", 216, 104), "14@126,94 10@118,102", "gone with a switch")
  T.eq(box("party", 216, 104), "", "nothing outside a battle")
  hub.battle, love.graphics = nil, gfx
end

-- ------- Modern Moves
do
  local function level(slot, move)
    local bytes = game.cart:member("a/0/3/3", slot)
    for i = 1, #bytes - 1, 2 do
      local entry = bytes:byte(i) + 256 * bytes:byte(i + 1)
      if entry == 65535 then return nil end
      if entry % 512 == move then return math.floor(entry / 512) end
    end
  end
  T.eq(level(7, 55), 3, "Squirtle learns Water Gun at 3, as today")
  local wrong
  for slot = 1, 493 do
    local own, merged = game.cart:archive("a/0/3/3").member(slot), game.cart:member("a/0/3/3", slot)
    local last, count = 0, 0
    for i = 1, #merged - 1, 2 do
      local entry = merged:byte(i) + 256 * merged:byte(i + 1)
      if entry == 65535 then count = -count break end
      if math.floor(entry / 512) < last or entry % 512 > 467 or entry % 512 == 0 then wrong = wrong or slot end
      last, count = math.floor(entry / 512), count + 1
    end
    if count >= 0 or #merged < #own - 2 then wrong = wrong or slot end
    if not pcall(Roster.mon, game.cart, { species = slot, level = 60, pid = slot }) then wrong = wrong or slot end
  end
  T.eq(wrong, nil, "all 493 have an ordered list the game can read")
end

-- ------- species
local FIRST, COUNT = 558, 442
local cart = game.cart
local bad
for slot = FIRST, FIRST + COUNT - 1 do
  for _, level in ipairs({ 1, 5, 50, 100 }) do
    local ok, mon = pcall(Roster.mon, cart, { species = slot, level = level, pid = slot })
    if not (ok and mon.maxHp > 0 and #mon.moves > 0 and mon.name and not mon.name:find("No%.")) then
      bad = bad or (slot .. " Lv" .. level .. ": " .. tostring(not ok and mon or mon.name))
    end
  end
end
T.eq(bad, nil, "all 442 build at levels 1, 5, 50 and 100")
local victini = Roster.mon(cart, { species = 558, level = 50, pid = 1 })
T.eq(victini.name, "VICTINI", "slot 558 is Victini")
T.eq(victini.primary .. "/" .. victini.secondary, "14/10", "Psychic and Fire")
T.eq(Rules.message(cart, 720, Roster.mon(cart, { species = 559, level = 5, pid = 0 }).ability), "Overgrow", "Snivy has Overgrow")
T.eq(cart:member("a/0/0/2", 561):byte(11), 192, "Serperior yields 3 Speed EVs")
local pictures
for slot = FIRST, FIRST + COUNT - 1 do
  for _, back in ipairs({ false, true }) do
    local ok, why = pcall(Portrait.decode, cart, slot, back, false, 0, 0, false)
    if not ok then pictures = pictures or (slot .. ": " .. tostring(why)) end
    ok, why = pcall(Portrait.pose, cart, slot, back, 0.5)
    if not ok then pictures = pictures or (slot .. " pose: " .. tostring(why)) end
  end
end
T.eq(pictures, nil, "each has a stand-in picture, front and back")
local ok, why = pcall(function()
  local evo = cart:member("a/0/3/4", 559)
  assert(evo:byte(1) == 4 and evo:byte(3) == 17 and evo:byte(5) + 256 * evo:byte(6) == 560, "row")
end)
T.check(ok, "Snivy evolves into Servine at 17 (" .. tostring(why) .. ")")
local foe = Roster.mon(cart, { species = 152, level = 50, pid = 3 })
local before = foe.hp
local tepig = Roster.mon(cart, { species = 562, level = 50, pid = 2, moves = { 53 } })
local okHit, hitErr = pcall(Rules.attack, tepig, foe, tepig.moves[1], function() return 1 end, nil)
T.check(okHit and foe.hp < before, "Tepig's Flamethrower hits Chikorita (" .. tostring(hitErr) .. ")")

-- ------- the engine's registry: what another mod on API 3 sees
do
  local pokemon = game.mods.content.pokemon
  local listed, seen, unread = 0, {}, nil
  for id in pokemon:each() do
    listed = listed + 1
    if seen[id] then unread = "twice " .. id end
    seen[id] = true
    local okR, row = pcall(pokemon.get, pokemon, id)
    if not (okR and row and row.id == id and row.baseStats and #row.learnset + #row.level1Moves > 0) then
      unread = unread or id .. " " .. tostring(row)
    end
  end
  T.eq(listed, 493 + COUNT, "the registry lists the cartridge's species and ours")
  T.eq(unread, nil, "each once, and each can be read")
  local victini2 = pokemon:get("VICTINI")
  T.eq(victini2.dex .. "/" .. victini2.index .. "/" .. table.concat(victini2.types, "+"), "494/558/PSYCHIC+FIRE", "VICTINI by its id")
  T.eq(pokemon:get("SNIVY").evolutions[1].species, "SERVINE", "an evolution names ours")
  T.eq(pokemon:get("PIKACHU").dex, 25, "the cartridge's own as before")

  local DSHooks = require("src.mods.DSHooks")
  local off = game.mods.hooks:wrap("encounter.roll", function() return { species = "SNIVY", level = 7 } end)
  local species, level = DSHooks.encounter(game, "ROUTE_29", "grass", function() return 16, 3 end)
  T.eq(tostring(species) .. "@" .. tostring(level), "559@7", "a spawn mod puts Snivy in the grass by its id")
  if type(off) == "function" then off() end

  local api = game.mods.exports.national_dex_gen3 or {}
  T.eq(api.listSpecies and #api.listSpecies(), COUNT, "listSpecies has them all")
  local evo = api.evolutionsOf and api.evolutionsOf("SERVINE") or {}
  T.eq(evo.evolvesFrom and evo.evolvesFrom.id .. ">" .. evo.evolvesInto[1].id, "SNIVY>SERPERIOR", "evolutionsOf links a family")
  T.eq(api.idOfSlot and api.idOfSlot(558), "VICTINI", "idOfSlot")
  T.eq(api.setArtProvider, nil, "nothing published that does nothing here")
end

-- ------- saves
local function mon(c, species, level, extra)
  local built = Roster.mon(c, { species = species, level = level, pid = species * 7 })
  local r = { species = species, level = level, pid = species * 7, moves = {}, pp = {}, hp = built.maxHp,
    maxHp = built.maxHp, experience = built.experience }
  for i, move in ipairs(built.moves) do r.moves[i], r.pp[move.key] = move.id, move.maxPP end
  for k, v in pairs(extra or {}) do r[k] = v end
  return r
end
local function player(c, party, box)
  local p = Profile.new(0, "Test", GAME)
  Profile.prepare(p)
  p.modData, p.party, p.box = {}, party, box or {}
  p.map, p.x, p.z = 64, 6, 6
  SaveCheck.prepare(c, p)
  return p
end
local slot = SaveData.createSlot(GAME)
SaveData.setActiveSlot(GAME, slot)
local main = SaveData.saveFilename(GAME)
local function onDisk() return Serializer.decode(files[main]) end
local function foreign(p)
  local n = 0
  for _, list in ipairs({ p.party, p.box, p.daycare and p.daycare.mons or {} }) do
    for _, r in ipairs(list) do if type(r.species) ~= "number" or r.species > 493 then n = n + 1 end end
  end
  for _, name in ipairs({ "seen", "caught", "seenGenders" }) do
    for key in pairs(p[name] or {}) do if tonumber(key) > 493 then n = n + 1 end end
  end
  return n
end

-- the Day Care, whose tidying on Continue would drop ours
local care = player(cart, { mon(cart, 25, 20) })
care.daycare = { mons = { mon(cart, 559, 16), mon(cart, 16, 9) } }
SaveCheck.prepare(cart, care)
T.eq(#care.daycare.mons .. "/" .. care.daycare.mons[1].species, "2/559", "Snivy stays in the Day Care")
local good, reason
local okCare, whyCare = SaveCheck.check(cart, care, world)
T.check(okCare, "and it saves there (" .. tostring(whyCare) .. ")")

-- the Pokedex, the follower
local Dex = require("src.core.game4.dex.Data").new(cart, { caught = { ["558"] = true }, seen = {} })
T.eq(#Dex:order(11), 493 + COUNT, "the National list goes on past #493")
T.eq(#Dex:order(11), 493 + COUNT, "and is only extended once")
T.eq(#Dex:order(12), 256, "Johto's stays as it is")
T.eq(Dex:number(true, 558) .. "/" .. #Dex:areas(558, 0, 0), "494/0", "Victini is #494, found nowhere")
T.eq(Rules.message(cart, 816, 559) .. "/" .. Rules.message(cart, 813, 559), "Grasssnake Pokémon/\226\128\137\226\128\13717.9 lbs.", "its category and weight, written as the cartridge does")
T.eq(require("src.core.game4.boxes.Info").number({ player = { nationalDex = true }, cart = cart }, 559), 495, "the Boxes say No. 495")
T.eq(require("src.core.game4.Summary").johto({ cart = cart }, 559), 0, "no Johto number, and no crash without the National Dex")
T.eq(require("src.core.game4.Summary").johto({ cart = cart }, 25), 22, "Pikachu keeps its own")
local Actors = require("src.core.game4.Actors")
T.eq(Actors.follower(558), Actors.follower(251), "Celebi's sprite walks behind for Victini")

local p = player(cart, { mon(cart, 25, 20), mon(cart, 559, 16, { nickname = "Leaf" }), mon(cart, 16, 9) },
  { mon(cart, 558, 50, { pcSlot = 40 }), mon(cart, 19, 4, { pcSlot = 41 }) })
p.seen["559"], p.caught["559"], p.seen["25"] = true, true, true
good, reason = SaveCheck.check(cart, p, world)
T.check(good, "a party and Box with ours passes the save check (" .. tostring(reason) .. ")")
local spoiled = copy(p)
spoiled.party[2].hp = 9999
T.check(not SaveCheck.check(cart, spoiled, world), "a broken record of ours is still refused")
local snapshot, second = copy(p), p.party[2]
T.eq(SaveData.save(p), true, "it saves")
p.meta = p.meta or nil
snapshot.meta, snapshot.modData = p.meta, p.modData
local same, at = deep(snapshot, p, "p")
T.check(same and p.party[2] == second, "the game in progress is untouched by it (" .. tostring(at) .. ")")
T.eq(foreign(onDisk()), 0, "the file holds nothing past #493")

local opened = Profile.open(world, function() end, GAME)
T.check(opened ~= nil, "Continue opens it")
T.eq(opened and #opened.party, 3, "three in the party again")
T.eq(opened and opened.party[2].species, 559, "Snivy back in second place")
T.eq(opened and opened.party[2].nickname, "Leaf", "nickname and all")
T.eq(opened and #opened.box == 2 and opened.box[1].species .. "@" .. tostring(opened.box[1].pcSlot), "558@40", "Victini back in its Box cell")
T.eq(opened and opened.caught["559"], true, "and in the Pokedex")
T.check(opened and SaveCheck.check(cart, opened, world), "and it can be saved again")
close(game)

-- without the mod: the save opens, is played and saved
local plain = session(false)
local bare, refused = Profile.open(world, function(s) SaveCheck.prepare(plain.cart, s) end, GAME)
T.check(bare ~= nil, "the save opens WITHOUT the mod (" .. tostring(refused) .. ")")
T.eq(bare and #bare.party .. "/" .. #bare.box, "2/1", "with the cartridge's own Pokemon only")
if bare then
  bare.party[#bare.party + 1] = mon(plain.cart, 10, 3)
  for i = 1, 3 do bare.party[#bare.party + 1] = mon(plain.cart, 13, 3 + i) end
  bare.box[#bare.box + 1] = mon(plain.cart, 21, 5, { pcSlot = 40 })
  T.eq(SaveData.save(bare), true, "it is played on and saved without the mod")
end
T.eq(#onDisk().party, 6, "with a full party")

-- and with it again: nothing lost
game = session(true)
local again = Profile.open(world, function() end, GAME)
local found, cells, clash = {}, {}, nil
for _, list in ipairs({ again.party, again.box }) do for _, r in ipairs(list) do found[r.species] = (found[r.species] or 0) + 1 end end
for _, r in ipairs(again.box) do
  if r.pcSlot and cells[r.pcSlot] then clash = r.pcSlot end
  if r.pcSlot then cells[r.pcSlot] = true end
end
T.eq(found[558], 1, "with the mod back, Victini is back once")
T.eq(found[559], 1, "Snivy too, in a Box, as the party is full")
T.eq(#again.party, 6, "the party stays six")
T.eq(clash, nil, "no two Pokemon in one Box cell")
SaveCheck.prepare(game.cart, again)
good, reason = SaveCheck.check(game.cart, again, world)
T.check(good, "and it can be saved (" .. tostring(reason) .. ")")

-- a write that fails puts them back too
local encode = Serializer.encode
Serializer.encode = function() error("disk full") end
pcall(SaveData.save, again)
Serializer.encode = encode
local still = 0
for _, r in ipairs(again.box) do if r.species == 558 or r.species == 559 then still = still + 1 end end
T.eq(still, 2, "a failed write loses nobody")

-- a party of ours alone, and one this version doesn't know
local alone = player(game.cart, { mon(game.cart, 562, 10) })
alone.modData.national_dex_gen3 = { gen4 = { mons = { { list = "party", index = 1, id = "FUTUREMON", record = { level = 5, moves = { 33 } } } } } }
T.eq(SaveData.save(alone), true, "a party of ours alone saves")
local back = Profile.open(world, function() end, GAME)
T.eq(back and #back.party == 1 and back.party[1].species, 562, "and comes back")
local kept = back and back.modData.national_dex_gen3.gen4.mons
T.eq(kept and kept[1].id, "FUTUREMON", "one from a later version waits in the save")
close(game)

-- the wraps are silent once the session is over
local after = session(false)
T.eq(after.cart:member("a/0/3/3", 7), after.cart:archive("a/0/3/3").member(7), "and the cartridge's own learnsets")
T.eq(#require("src.mods.gen4.Content").pokemon.ids({ game = after, id = function(_, _, n) return n end }), 493,
  "and the registry lists 493 again")
T.eq(require("src.core.game4.battle.Widgets").__ndxBattle.on, nil, "and no badges")
local stray = player(after.cart, { mon(after.cart, 25, 20) })
stray.party[1].species = 559
T.check(not SaveCheck.check(after.cart, stray, world), "without the mod the engine's own check is back")
T.finish("national_dex_gen3 Gen 4 beta")
