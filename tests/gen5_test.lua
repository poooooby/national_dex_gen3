-- Standalone: luajit mods/national_dex_gen3/tests/gen5_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The Black and White beta on the engine's real loader, cartridge object and save code.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)

local Species = require("src.core.game5.Species")
local Progression = require("src.core.game5.Progression")
local Identity = require("src.core.game5.Identity")
local Party = require("src.core.game5.Party")
local Persistence = require("src.core.game5.Persistence")
local Runtime = require("src.mods.Runtime")

local vanilla = H.cart()
local plainIcon = require("src.core.game5.Icons").find
local game = H.session(true)
local record = game.mods and game.mods.mods.national_dex_gen3
T.check(record and record.state == "loaded", "the mod loads (" .. tostring(record and (record.error or record.state)) .. ")")
T.eq(game.mods and #game.mods.errors or -1, 0, "with no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
if not (record and record.state == "loaded") then T.finish("national_dex_gen3 " .. GAME) return end
local content, exports = game.mods.content, game.mods.exports.national_dex_gen3
local data, text = game.battle.data, game.text

-- ------- every species and form
local FORMS = dofile("mods/national_dex_gen3/data/gen12/forms.lua")
local list, forms = exports.listSpecies(), exports.listForms()
T.eq(#list, 385, "#650 to #1034")
T.check(#forms > 200, #forms .. " forms")
do
  local at, wrong = {}, nil
  for _, row in ipairs(FORMS) do at[row.id] = row.slot end
  for _, row in ipairs(list) do
    local slot = exports.slotOf(row.id)
    if not Species.added(slot) or Species.national(slot) ~= row.dex or row.dex <= 1025 and slot ~= row.dex + 64 then wrong = wrong or row.id end
  end
  T.eq(wrong, nil, "each species has its slot of the other games")
  for _, row in ipairs(forms) do if exports.slotOf(row.id) ~= at[row.id] then wrong = wrong or row.id end end
  T.eq(wrong, nil, "each form too")
  local own = {}
  for _, id in ipairs({ "ROTOM_HEAT", "GIRATINA_ORIGIN", "DEERLING_SUMMER", "GENESECT_BURN", "ARCEUS_FIRE" }) do
    if content.pokemon:get(id) then own[#own + 1] = id end
  end
  T.eq(table.concat(own, " "), "", "the cartridge keeps the forms it has")
  for _, id in ipairs({ "BASCULIN_WHITE_STRIPED", "KYUREM_BLACK", "LANDORUS_THERIAN", "DIALGA_ORIGIN", "ZORUA_HISUI" }) do
    if not content.pokemon:get(id) then own[#own + 1] = id end
  end
  T.eq(table.concat(own, " "), "", "and gets those it lacks")
end
do -- the Pokédex's habitat page
  local read, wrong = require("src.core.game5.menu.DexArea").read, nil
  for _, row in ipairs(list) do
    local area = read(game.cart, exports.slotOf(row.id))
    for season = 1, 4 do
      if area[season].known or #area[season].places ~= 61 then wrong = wrong or row.id end
      for _, bits in ipairs(area[season].places) do if bits ~= 0 then wrong = wrong or row.id end end
    end
  end
  T.eq(wrong, nil, "a new species' habitat is unknown, not another's")
  T.check(read(game.cart, 504)[1].known, "Patrat keeps its own")
end
do
  local bad, tall
  local font = require("src.core.game5.Font").new(game.cart)
  for _, slot in ipairs(Species.list()) do
    local s = data:personal(slot)
    if #s.learn == 0 or s.learn[1].level > 1 then bad = bad or slot end
    for _, row in ipairs(s.learn) do if row.id < 1 or row.id > 559 and not require("src.world.game5.Records").name(game, "move", row.id) then bad = bad or slot end end
    if s.kind > 17 or s.secondary > 17 or s.abilities[1] < 1 then bad = bad or slot end
    local built = pcall(data.mon, data, slot, 50, 20)
    if not built then bad = bad or slot end
    -- (a form of the cartridge's own species has that one's page)
    local page, lines = Species.page(slot) > 649 and text:get(236, Species.page(slot)) or "", 0
    for line in (page .. "\n"):gmatch("(.-)\n") do
      lines = lines + 1
      if font:width(line) > 216 then tall = tall or slot end
    end
    if lines > 3 then tall = tall or slot end
  end
  T.eq(bad, nil, "each has a level-1 move, types, an ability and moves of the cartridge")
  T.eq(tall, nil, "and a Pokedex text that fits its box")
end
do -- the menu icons: never another Pokémon's
  local find, wrong, kept = require("src.core.game5.Icons").find, nil, 0
  local function icon(mon) return table.concat({ find(game.cart, mon) }, " ") end
  local function cart(mon) return table.concat({ plainIcon(game.cart, mon) }, " ") end
  for _, rows in ipairs({ list, forms }) do
    for _, row in ipairs(rows) do
      local slot, entry = exports.slotOf(row.id), content.pokemon:get(row.id)
      local ofCart = rows == forms and entry.dex <= 649
      local mon = { id = slot, form = 0, gender = 0 }
      if ofCart then kept = kept + 1 end
      if icon(mon) ~= (ofCart and cart({ id = entry.dex, form = 0, gender = 0 }) or "7 0") then wrong = wrong or row.id end
      mon.egg = true
      if icon(mon) ~= cart(mon) then wrong = wrong or row.id .. "'s Egg" end
    end
  end
  T.eq(wrong, nil, "a new species has the question mark for its icon, and its Egg an Egg's")
  T.check(kept > 50, kept .. " forms of the cartridge's own species keep that one's")
  for id = 1, 649 do
    local mon = { id = id, form = 0, gender = 0 }
    if icon(mon) ~= cart(mon) then wrong = wrong or id end
  end
  T.eq(wrong, nil, "the cartridge's own keep theirs")
end
local chespin = content.pokemon:get("CHESPIN")
T.eq(table.concat({ chespin.index, chespin.dex, chespin.name, chespin.types[1], chespin.baseStats.defense,
  chespin.abilities[1] }, " "), "714 650 Chespin GRASS 65 65", "Chespin reads back")
T.eq(table.concat(content.pokemon:get("FROAKIE").abilities, " "), "67", "Froakie has Torrent")
do
  local hidden = 0
  for _, row in ipairs(list) do if (content.pokemon:get(row.id).abilities[3] or 0) > 0 then hidden = hidden + 1 end end
  T.check(hidden > 100, hidden .. " species have a hidden ability")
end
T.eq(content.pokemon:get("MR_RIME").name .. " " .. content.pokemon:get("JANGMO_O").name, "Mr. Rime Jangmo-o", "names as Black writes them")
T.eq(table.concat(content.pokemon:get("SYLVEON").types, " "), "FAIRY", "Sylveon is Fairy")
T.eq(table.concat(data:personal(714).effort, ""), "001000", "its effort values")
T.eq(text:get(260, 714) .. " " .. text:get(245, 714), "Spiny Nut Pokémon 1'04\"", "its Pokedex page")

do
  local small, wide = require("src.core.game5.Font").new(game.cart, 2), {}
  for _, slot in ipairs(Species.list()) do
    if small:width(text:get(70, slot)) > 64 then wide[#wide + 1] = text:get(70, slot) end
  end
  T.eq(table.concat(wide, " "), "", "every name fits the HP box")
  T.eq(content.pokemon:get("CORVIKNIGHT").name, "Corviknight", "in full where it does")
end

-- ------- the cartridge's own
do
  local wrong
  for _, path in ipairs({ "a/0/1/6", "a/1/2/3" }) do
    for n = 1, 649 do
      local now, was = game.cart:member(path, n), vanilla:member(path, n)
      -- (the types are gen5_fairy_test's)
      if path == "a/0/1/6" then now, was = now:sub(1, 6) .. now:sub(9), was:sub(1, 6) .. was:sub(9) end
      if now ~= was then wrong = wrong or path .. " " .. n end
    end
  end
  T.eq(wrong, nil, "its own Pokemon keep their stats and Egg moves")
end

-- ------- Modern Moves
do
  local function level(slot, move)
    for _, row in ipairs(data:personal(slot).learn) do if row.id == move then return row.level end end
  end
  T.eq(level(7, 55), 3, "Squirtle learns Water Gun at 3, as today")
  local wrong
  for slot = 1, 649 do
    local last = 0
    for _, row in ipairs(data:personal(slot).learn) do
      if row.level < last then wrong = wrong or slot end
      last = row.level
    end
  end
  T.eq(wrong, nil, "every list is in order")
end

-- ------- evolutions
local p = H.player(game)
local function wild(slot, level) return Identity.wild(game.battle, p, slot, level, nil, { lead = {} }) end
local function slotOf(id) return exports.slotOf(id) or require("src.world.game5.Records").number(game, "species", id) end
local function grows(mon, context)
  local found = Progression.target(data, p, mon, context or { level = true })
  return found and (require("src.world.game5.Records").name(game, "species", found.id)) or nil, found
end
local function item(id) return require("src.world.game5.Records").number(game, "item", id) end
local hour = 12
Progression.__ndx.hour = function() return hour end
T.eq(grows(wild(slotOf("CHESPIN"), 16)), "QUILLADIN", "Chespin grows at 16")
T.eq(grows(wild(slotOf("CHESPIN"), 15)), nil, "not before")
do
  local rockruff = wild(slotOf("ROCKRUFF"), 25)
  rockruff.pid = 65536 * 3 + 5
  T.eq(grows(rockruff), "LYCANROC", "Rockruff by day")
  hour = 22
  T.eq(grows(rockruff), "LYCANROC_MIDNIGHT", "and by night")
  hour = 12
  rockruff.item = 229
  T.eq(grows(rockruff), nil, "never with an Everstone")
end
do
  local eevee = wild(133, 20)
  eevee.friendship, eevee.moves = 230, { { id = 33, pp = 35 } }
  T.eq(grows(eevee, { level = true, hour = 12 }), "ESPEON", "Eevee is Espeon by day")
  eevee.moves = { { id = 204, pp = 20 } }
  T.eq(grows(eevee, { level = true, hour = 12 }), "SYLVEON", "and Sylveon if it knows Charm")
  T.eq(grows(eevee, { item = item("FIRE_STONE") }), "FLAREON", "and Flareon by its stone")
end
do
  local pancham = wild(slotOf("PANCHAM"), 32)
  p.party = { pancham, wild(495, 10) }
  T.eq(grows(pancham), nil, "Pancham wants a Dark type along")
  p.party = { pancham, wild(509, 10) }
  T.eq(grows(pancham), "PANGORO", "Purrloin is one")
end
do
  local primeape = wild(57, 40)
  p.party = { primeape }
  T.eq(grows(primeape), nil, "Primeape waits")
  for _ = 1, 20 do
    Runtime.emit("battle.move_used", { side = "player", user = { side = "player", partyIndex = 1 }, moveNum = 99, battle = game.battle })
  end
  T.eq(grows(primeape), "ANNIHILAPE", "and evolves after 20 of Rage")
  local _, found = grows(primeape)
  Progression.transform(data, p, primeape, found)
  T.eq(primeape.id, slotOf("ANNIHILAPE"), "it is one now")
  T.eq(primeape.ndx, nil, "with its count spent")
end
do
  local girafarig = wild(203, 40)
  girafarig.moves = { { id = 60, pp = 20 } }
  T.eq(grows(girafarig), "FARIGIRAF", "Girafarig with Psybeam")
  local basculin = wild(slotOf("BASCULIN_WHITE_STRIPED"), 40)
  p.party = { basculin }
  T.eq(grows(basculin), nil, "Basculin waits")
  -- a real battle: Take Down on a Snorlax
  basculin.moves = { { id = 36, pp = 20 } }
  local b = game.battle
  require("src.core.game5.Lifecycle").enter(game, true)
  T.check(b:begin(p, "wild", { species = 143, level = 60 }), "against a Snorlax")
  b.game, game.mode = game, "battle"
  require("src.core.game5.Lifecycle").battleStarted(game)
  local function settle() for _ = 1, 300 do if b.mode ~= "message" or b.result then return end; b:press("start") end end
  settle()
  for _ = 1, 6 do
    basculin.hp, b.foe.hp = basculin.maxHp, b.foe.maxHp
    if b.mode == "commands" then b.cursor = 1; b:press("a") end
    if b.mode == "moves" then b.cursor = 1; b:press("a") end
    settle()
    if basculin.ndx then break end
  end
  T.check(basculin.ndx and basculin.ndx.recoil > 0, "Take Down's recoil counts (" .. tostring(basculin.ndx and basculin.ndx.recoil) .. ")")
  b.state, b.mode, game.mode = nil, nil, "field"
  basculin.ndx, basculin.status = { recoil = 294 }, nil
  T.check((grows(basculin) or ""):find("BASCULEGION"), "Basculin has taken enough recoil")
end
-- an Egg from the end of a line past the seven rows
do
  local Breeding = require("src.core.game5.Breeding")
  local wrong
  for _, form in ipairs({ "VIVILLON", "ALCREMIE", "GRENINJA", "LYCANROC_DUSK" }) do
    local parent = data:mon(slotOf(form), 40)
    local egg = Breeding.create(data, parent, data:mon(Breeding.ditto, 20), p)
    local id = require("src.world.game5.Records").name(game, "species", egg.id)
    if not ({ SCATTERBUG = 1, MILCERY = 1, FROAKIE = 1, ROCKRUFF = 1 })[id] then wrong = form .. " -> " .. tostring(id) end
  end
  T.eq(wrong, nil, "Eggs hatch the first of their line")
end
-- every evolution leads to a species that is there
do
  local rows, bad = 0, nil
  for id, row in content.pokemon:each() do
    for _, evo in ipairs(row.evolutions) do
      rows = rows + 1
      if not content.pokemon:get(evo.species) then bad = bad or id end
    end
  end
  T.eq(bad, nil, rows .. " evolutions, each to somebody")
end

-- ------- the battle's HP boxes
do
  local Gauge = require("src.core.game5.battle.Gauge")
  local hub = Gauge.__ndxBattle
  T.check(hub and hub.on, "the badges and Stat Hints are installed")
  local seen = {}
  hub.drawBadge = function(id) seen[#seen + 1] = id end
  hub.drawChip = function(words) seen[#seen + 1] = words end
  local gfx = love.graphics
  love.graphics = setmetatable({ draw = function() end, setColor = function() end }, { __index = gfx })
  local blank = setmetatable({}, { __index = function() return function() return 0 end end })
  local view = setmetatable({ font = blank, controls = blank, tiles = {} }, { __index = function(_, key)
    return Gauge[key] or function() end end })
  local mon = wild(slotOf("CHANDELURE") or 609, 30)
  local stages = {}
  local b = setmetatable({ mode = "commands", hero = mon, stages = { [mon] = stages }, data = data, format = 0,
    label = function() return "X" end, progress = function() return 0 end, elapsed = 0, printed = 1 }, { __index = game.battle })
  local function box()
    seen = {}
    Gauge.draw(view, b, mon, true, false, mon.hp, 0)
    return table.concat(seen, " ")
  end
  T.eq(box(), "7 10", "Chandelure: Ghost and Fire")
  b.mode, stages[5] = "message", 2
  T.eq(box(), "7 10", "a rise shows nothing before its line")
  b.elapsed = 2
  T.eq(box(), "7 10 SPA 2x", "and SPA 2x after it")
  love.graphics = gfx
end

-- ------- the save
p = H.player(game)
p.party = { wild(497, 50), wild(slotOf("GRENINJA"), 40), wild(slotOf("VULPIX_ALOLA"), 12) }
p.party[2].ndx = { steps = 5 }
p.boxes = { [2] = { [5] = wild(slotOf("GIMMIGHOUL"), 20) } }
for _, mon in ipairs({ p.party[1], p.party[2], p.party[3], p.boxes[2][5] }) do Party.register(p, mon) end
T.check(p.caught[tostring(slotOf("GRENINJA"))] and p.caught["37"], "caught ones count, a form for its base")
T.eq(game.battle:begin(p, "wild", { species = slotOf("ZACIAN"), level = 70 }), true, "a wild Zacian")
T.eq(game.battle.foe.id, slotOf("ZACIAN"), "is in the battle")
game.battle.state = nil
local ok, why = Persistence.write(game)
T.eq(ok, true, "it saves (" .. tostring(why) .. ")")
local q, _, _, err = Persistence.read(game)
T.check(q, "CONTINUE opens it (" .. tostring(err) .. ")")
T.eq(q and #q.party, 3, "with everyone")
T.eq(q and q.party[2].ndx and q.party[2].ndx.steps, 5, "and what they counted")
local greninja = slotOf("GRENINJA")
H.close(game)

game = H.session(false)
q, _, _, err = Persistence.read(game)
T.check(q, "it opens without the mod (" .. tostring(err) .. ")")
T.eq(q and #q.party .. " " .. #(q.orphaned and q.orphaned.mons or {}), "1 3", "ours wait")
T.eq(Species.added(greninja), false, "nothing of ours is left in the engine")
T.eq(require("src.core.game5.Icons").__ndxLooks.reg, nil, "nor our icons")
T.eq(#data.cart:member("a/0/1/8", 7) ~= #game.cart:member("a/0/1/8", 7), true, "and Squirtle learns its own moves")
game.player = q
T.eq(Persistence.write(game), true, "it saves again")
game = H.session(true)
q = Persistence.read(game)
local boxed = 0
for _, box in pairs(q and q.boxes or {}) do for _ in pairs(box) do boxed = boxed + 1 end end
T.eq(boxed, 3, "with the mod they come back, in the Boxes")
H.close(game)
T.finish("national_dex_gen3 " .. GAME)
