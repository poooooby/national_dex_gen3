-- Standalone: luajit mods/national_dex_gen3/tests/gen4_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The Gen 4 beta on the engine's real loader, cartridge object and save code; save files live in
-- memory. New species and forms build and fight, and a save holding them opens with AND without the mod.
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
local Forms = require("src.core.game4.Forms")
local plainIcon = Forms.icon
local game = session(true)
local record = game.mods and game.mods.mods.national_dex_gen3
T.check(record and record.state == "loaded", "the mod loads on HeartGold (" .. tostring(record and (record.error or record.state)) .. ")")
T.eq(game.mods and #game.mods.errors or -1, 0, "with no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
if not (record and record.state == "loaded") then T.finish("national_dex_gen3 Gen 4 beta") return end

-- ------- the menu icons: never another Pokemon's
do
  local api, pokemon, wrong, kept = game.mods.exports.national_dex_gen3, game.mods.content.pokemon, nil, 0
  local function icon(...) return table.concat({ Forms.icon(...) }, " ") end
  local function cart(...) return table.concat({ plainIcon(...) }, " ") end
  for at, rows in ipairs({ api.listSpecies(), api.listForms() }) do
    for _, row in ipairs(rows) do
      local slot, entry = api.slotOf(row.id), pokemon:get(row.id)
      local ofCart = at == 2 and entry.dex <= 493
      if ofCart then kept = kept + 1 end
      if icon(slot, 0) ~= (ofCart and cart(slot, 0) or "7 0") then wrong = wrong or row.id end
      if icon(slot, 0, nil, true) ~= cart(slot, 0, nil, true) then wrong = wrong or row.id .. "'s Egg" end
      if icon(slot, 0, true) ~= cart(slot, 0, true) then wrong = wrong or row.id .. " in the Pokedex" end
    end
  end
  T.eq(wrong, nil, "a new species has the question mark for its icon, and its Egg an Egg's")
  T.check(kept > 50, kept .. " forms of the cartridge's own species keep that one's")
  for id = 1, 493 do if icon(id, 0) ~= cart(id, 0) then wrong = wrong or id end end
  T.eq(wrong, nil, "the cartridge's own keep theirs")
end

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
  local MoveList = require("src.core.game4.MoveList")
  local function level(slot, move)
    for _, row in ipairs(MoveList.learned(game.cart, slot)) do if row[2] == move then return row[1] end end
  end
  T.eq(level(7, 55), 3, "Squirtle learns Water Gun at 3, as today")
  local wrong
  for slot = 1, 493 do
    local own, last = #game.cart:archive("a/0/3/3").member(slot), 0
    local rows = MoveList.learned(game.cart, slot)
    for _, row in ipairs(rows) do
      if row[1] < last or not MoveList.known(row[2]) then wrong = wrong or slot end
      last = row[1]
    end
    if #rows * 2 < own - 4 then wrong = wrong or slot end
    if not pcall(Roster.mon, game.cart, { species = slot, level = 60, pid = slot }) then wrong = wrong or slot end
  end
  T.eq(level(6, 542), nil, "Charizard has no Hurricane by level")
  T.check(level(37, 511) == nil and level(282, 585) ~= nil, "Gardevoir learns Moonblast by level")
  T.eq(wrong, nil, "all 493 have an ordered list the game can read")
end

-- ------- species
local cart = game.cart
local api = game.mods.exports.national_dex_gen3 or {}
local species, forms = api.listSpecies and api.listSpecies() or {}, api.listForms and api.listForms() or {}
local SPECIES, FORMS = 541, 253
T.eq(#species .. "/" .. #forms, SPECIES .. "/" .. FORMS, "#494-1034 and the forms are there")
local slots = {}
for _, list in ipairs({ species, forms }) do for _, row in ipairs(list) do slots[#slots + 1] = row.slot end end
local bad
for _, slot in ipairs(slots) do
  for _, level in ipairs({ 1, 5, 50, 100 }) do
    local ok, mon = pcall(Roster.mon, cart, { species = slot, level = level, pid = slot })
    if not (ok and mon.maxHp > 0 and #mon.moves > 0 and mon.name and not mon.name:find("No%.")
        and (mon.ability or 0) > 0) then
      bad = bad or (slot .. " Lv" .. level .. ": " .. tostring(not ok and mon or mon.name))
    end
  end
end
T.eq(bad, nil, "all build at levels 1, 5, 50 and 100, with an ability")
local victini = Roster.mon(cart, { species = 558, level = 50, pid = 1 })
T.eq(victini.name, "VICTINI", "slot 558 is Victini")
T.eq(victini.primary .. "/" .. victini.secondary, "14/10", "Psychic and Fire")
T.eq(Rules.message(cart, 720, Roster.mon(cart, { species = 559, level = 5, pid = 0 }).ability), "Overgrow", "Snivy has Overgrow")
T.eq(cart:member("a/0/0/2", 561):byte(11), 192, "Serperior yields 3 Speed EVs")
local pictures
for _, slot in ipairs(slots) do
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
do
  local function evolves(id)
    local row = game.mods.content.pokemon:get(id).evolutions[1] or {}
    return table.concat({ tostring(row.species), tostring(row.method), tostring(row.item or row.time or row.level) }, " ")
  end
  T.eq(evolves("PANSAGE"), "SIMISAGE ITEM LEAF_STONE", "a stone of the cartridge's evolves Pansage")
  T.eq(evolves("ZORUA_HISUI"), "ZOROARK_HISUI LEVEL 30", "a form evolves into a form")
  T.eq(evolves("SNOM"), "FROSMOTH FRIENDSHIP NITE", "Snom by friendship at night")
  T.eq(evolves("VULPIX_ALOLA"), "NINETALES_ALOLA ITEM ICE_STONE", "one with an item of ours")
  local vulpix = game.mods.content.pokemon:get("VULPIX_ALOLA")
  T.eq(vulpix.dex .. "/" .. vulpix.index .. "/" .. vulpix.types[1], "37/1180/ICE", "Alolan Vulpix is No. 37 and Ice")
  T.eq(tostring(vulpix.itemCommon or nil) .. "/" .. tostring(vulpix.itemRare), "nil/SNOWBALL", "and holds what it holds today, nothing of its stand-in's")
  T.eq(game.mods.content.pokemon:get("GECQUA").index, 1307, "the starters of Generation X keep their slot")
  T.eq(api.slotOf("ROTOM_HEAT"), nil, "a form the cartridge has stays the cartridge's")
end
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
  T.eq(listed, 493 + SPECIES + FORMS + 127, "the registry lists the cartridge's species and ours")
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

  T.eq(api.formsOf("DARUMAKA")[1].id, "DARUMAKA_GALAR", "formsOf")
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
-- Profile.open and the save.loading that follows it in the game
local function continue()
  local p, note = Profile.open(world, function(s) SaveCheck.prepare(game.cart, s) end, GAME)
  if p then Runtime.emit("save.loading", { raw = p }) end
  return p, note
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
T.eq(#Dex:order(11), 493 + SPECIES, "the National list goes on past #493, a form on its base's page")
T.eq(#Dex:order(12), 256, "Johto's stays as it is")
T.eq(Dex:number(true, 558) .. "/" .. #Dex:areas(558, 0, 0), "494/0", "Victini is #494, found nowhere")
T.eq(Dex:measure("height", 559), 6, "Snivy is 0.6 m tall there")
T.eq(Dex:number(true, 1180), 37, "Alolan Vulpix is No. 37")
T.eq(Rules.message(cart, 816, 559) .. "/" .. Rules.message(cart, 813, 559), "Grasssnake Pokémon/\226\128\137\226\128\13717.9 lbs.", "its category and weight, written as the cartridge does")
T.eq(require("src.core.game4.boxes.Info").number({ player = { nationalDex = true }, cart = cart }, 559), 495, "the Boxes say No. 495")
T.eq(require("src.core.game4.Summary").johto({ cart = cart }, 559), 0, "no Johto number, and no crash without the National Dex")
T.eq(require("src.core.game4.Summary").johto({ cart = cart }, 25), 22, "Pikachu keeps its own")
local Actors = require("src.core.game4.Actors")
T.eq(Actors.follower(558), Actors.follower(251), "Celebi's sprite walks behind for Victini")
T.eq(Actors.follower(1423), Actors.follower(25), "and Pikachu's for Pikachu Pop Star")

local p = player(cart, { mon(cart, 25, 20), mon(cart, 559, 16, { nickname = "Leaf" }), mon(cart, 16, 9) },
  { mon(cart, 558, 50, { pcSlot = 40 }), mon(cart, 19, 4, { pcSlot = 41 }), mon(cart, 1180, 12, { pcSlot = 42 }) })
p.hallOfFame = { total = 1, teams = { { mons = { { species = 559, level = 60 }, { species = 25, level = 61 } } } } }
p.seen["559"], p.caught["559"], p.seen["25"] = true, true, true
good, reason = SaveCheck.check(cart, p, world)
T.check(good, "a party and Box with ours passes the save check (" .. tostring(reason) .. ")")
local spoiled = copy(p)
spoiled.party[2].hp = 9999
T.check(not SaveCheck.check(cart, spoiled, world), "a broken record of ours is still refused")
T.eq(SaveData.save(p), true, "it saves")
T.eq(onDisk().party[2].species, 559, "under their own numbers")

local opened = continue()
T.check(opened ~= nil, "Continue opens it")
T.eq(opened and #opened.party, 3, "three in the party again")
T.eq(opened and opened.party[2].species, 559, "Snivy back in second place")
T.eq(opened and opened.party[2].nickname, "Leaf", "nickname and all")
T.eq(opened and #opened.box == 3 and opened.box[1].species .. "@" .. tostring(opened.box[1].pcSlot), "558@40", "Victini back in its Box cell")
T.eq(opened and opened.caught["559"], true, "and in the Pokedex")
T.eq(opened and opened.hallOfFame and #opened.hallOfFame.teams[1].mons, 2, "the Hall of Fame keeps a team with Snivy")
T.check(opened and SaveCheck.check(cart, opened, world), "and it can be saved again")
close(game)

-- without the mod: the save opens, is played and saved
local plain = session(false)
local bare, refused = Profile.open(world, function(s) SaveCheck.prepare(plain.cart, s) end, GAME)
T.check(bare ~= nil, "the save opens WITHOUT the mod (" .. tostring(refused) .. ")")
T.eq(bare and #bare.party .. "/" .. #bare.box, "2/1", "with the cartridge's own Pokemon only")
if bare then
  bare.party[#bare.party + 1] = mon(plain.cart, 10, 3)
  bare.box[#bare.box + 1] = mon(plain.cart, 21, 5, { pcSlot = 40 })
  T.eq(SaveData.save(bare), true, "it is played on and saved without the mod")
end

-- and with it again: nothing lost
game = session(true)
local again = continue()
local found = {}
for _, r in ipairs(again and again.box or {}) do found[r.species] = (found[r.species] or 0) + 1 end
T.eq(table.concat({ found[558] or 0, found[559] or 0, found[1180] or 0 }, "/"), "1/1/1", "with the mod back, all three are back once, in the Boxes")
T.eq(again and again.caught["559"], true, "still in the Pokedex")
T.eq(again and again.hallOfFame and #again.hallOfFame.teams[1].mons, 2, "and the Hall of Fame is whole")
SaveCheck.prepare(game.cart, again)
good, reason = SaveCheck.check(game.cart, again, world)
T.check(good, "and it can be saved (" .. tostring(reason) .. ")")

-- a save of the beta's first builds, which kept ours in the mod's own part of it
local old = player(game.cart, { mon(game.cart, 25, 20) }, { mon(game.cart, 19, 4, { pcSlot = 40 }) })
local function put(list, index, species, extra)
  local record = mon(game.cart, species, 10, extra)
  record.species = nil
  return { list = list, index = index, id = api.idOfSlot(species), record = record }
end
old.modData.national_dex_gen3 = { gen4 = { dex = { caught = { SNIVY = true } }, mons = { put("party", 1, 559),
  put("box", 1, 558, { pcSlot = 40 }), { list = "party", index = 1, id = "FUTUREMON", record = { level = 5, moves = { 33 } } } } } }
T.eq(SaveData.save(old), true, "an old beta save is there")
local back = continue()
T.eq(back and #back.party .. "/" .. back.party[1].species .. "/" .. #back.box .. "/" .. back.box[2].species, "2/559/2/558", "its Snivy is in the party and its Victini in a Box")
T.eq(back and back.caught["559"], true, "and in the Pokedex")
T.check(back and back.box[2].pcSlot ~= 40, "no two in one Box cell")
SaveCheck.prepare(game.cart, back)
good, reason = SaveCheck.check(game.cart, back, world)
T.check(good, "and it can be saved (" .. tostring(reason) .. ")")
local kept = back and back.modData.national_dex_gen3.gen4
T.eq(kept and #kept.mons .. kept.mons[1].id, "1FUTUREMON", "one from a later version waits in the save")
Runtime.emit("save.loading", { raw = back })
T.eq(#back.party, 2, "and nobody comes back twice")
close(game)

-- the wraps are silent once the session is over
local after = session(false)
T.eq(after.cart:member("a/0/3/3", 7), after.cart:archive("a/0/3/3").member(7), "and the cartridge's own learnsets")
T.eq(#require("src.mods.gen4.Content").pokemon.ids({ game = after, id = function(_, _, n) return n end }), 493,
  "and the registry lists 493 again")
T.eq(require("src.core.game4.battle.Widgets").__ndxBattle.on, nil, "and no badges")
T.eq(table.concat({ Forms.icon(25, 0) }, " "), table.concat({ plainIcon(25, 0) }, " "), "and the cartridge's icons")
local stray = player(after.cart, { mon(after.cart, 25, 20) })
stray.party[1].species = 559
T.check(not SaveCheck.check(after.cart, stray, world), "without the mod the engine's own check is back")
T.finish("national_dex_gen3 Gen 4 beta")
