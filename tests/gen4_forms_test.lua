-- Standalone: luajit mods/national_dex_gen3/tests/gen4_forms_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The items that change a form on HeartGold / SoulSilver: used, held, fusions, the days and seasons, the
-- Boxes, the counters, and in a battle.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
T.eq(#game.mods.errors, 0, "the mod loads (" .. tostring(game.mods.errors[1]) .. ")")
local cart, content = game.cart, game.mods.content
local Inventory, Forms = require("src.core.game4.Inventory"), require("src.core.game4.Forms")
local Identity, Storage = require("src.core.game4.Identity"), require("src.core.game4.boxes.Storage")
local Roster, Mart = require("src.core.game4.battle.Roster"), require("src.core.game4.Mart")
local Holding = require("src.core.game4.battle.Holding")
local names = require("src.mods.gen4.Ids").of(cart)
local function slotOf(id) return game.mods.exports.national_dex_gen3.slotOf(id) or names:id("species", id) end
local function item(id) return (assert(names:id("item", id), id)) end
local p = { name = "Ethan", trainerId = 12345, sprite = 0, map = 402, money = 1000, party = {}, box = {}, seen = {},
  caught = {}, flags = {}, vars = {}, settings = { 1, 1, 1 }, inventory = {}, badges = 8, badgeSet = {} }
game.player = p
local pid = 100
local function mon(id, moves, level)
  pid = pid + 25
  local r = { species = (assert(slotOf(id), id)), level = level or 50, moves = moves or { 33 }, pp = {}, pid = pid, ability = 0,
    ivs = { 20, 20, 20, 20, 20, 20 }, ot = "Ethan", otId = 12345 }
  for _, n in ipairs(r.moves) do r.pp[tostring(n)] = 5 end
  Identity.prepare(cart, r)
  Roster.recount(cart, r)
  return r
end
local forms = Forms.__ndxForms.on
local store
local X = dofile("mods/national_dex_gen3/tests/_ds_forms.lua")({ T = T, game = game, forms = forms, slotOf = slotOf,
  item = item, mon = mon, moves = function(r) return r.moves end, id = function(r) return r.species end,
  dex = function(n) return p.caught[require("src.core.game4.Species").key(n)] == true end,
  give = function(r, id) r.item = id and item(id) or nil Forms.held(cart, r) end,
  box = function(slot) store = Storage.new(cart, p) store:move(Storage.party + slot - 1, 5) end,
  release = function(slot) Storage.new(cart, p):release(Storage.party + slot - 1) end,
  releaseBox = function() store:release(5) end,
  boxed = function() T.eq(#p.box, 1, "one in the Box") T.eq(store:at(5), p.box[1], "in the same place") return p.box[1] end,
  empty = function() p.box = {} end })

-- ------- Genesect and the seasons, which Black and White have themselves
local g = X.party(mon("GENESECT"), mon("DEERLING"))
g.item = item("BURN_DRIVE") Forms.held(cart, g)
X.is(g, "GENESECT_BURN", "Genesect with the Burn Drive")
forms.now = function() return { year = 2026, month = 11, day = 3, hour = 9 } end
forms.tick()
X.is(p.party[2], "DEERLING_AUTUMN", "Deerling in autumn")
forms.now = function() return { year = 2026, month = 12, day = 3, hour = 9 } end
forms.tick()
X.is(p.party[2], "DEERLING_WINTER", "and in winter")
forms.now = nil

-- ------- the cartridge's own forms are its own
local ghost = X.party(mon("GIRATINA"))
ghost.item = 112 Forms.held(cart, ghost)
T.eq(ghost.species .. " " .. tostring(ghost.form), "487 1", "Giratina with the Griseous Orb")

-- ------- the counters
local function sold(clerk, id)
  for _, n in ipairs(Mart.stock(p, clerk)) do if n == item(id) then return true end end
  return false
end
T.check(sold(5, "REVEAL_GLASS") and sold(22, "DNA_SPLICERS") and sold(5, "CAP_CASE"), "form items with the evolution items")
T.check(sold(6, "FIRE_MEMORY") and sold(23, "RUSTED_SWORD") and sold(6, "BURN_DRIVE"), "the held ones with the held items")
p.badges = 0
T.check(sold(5, "DNA_SPLICERS") and not sold(5, "ICE_STONE"), "without a Gym Badge, as on the other games")
do
  local font, wide = require("src.core.game4.Font").new(cart, 1), nil
  for _, list in ipairs({ dofile("mods/national_dex_gen3/data/form_changes.lua").items, dofile("mods/national_dex_gen3/data/held_items.lua") }) do
    for _, row in ipairs(list) do
      local record = content.items:get(row.id)
      if record and record.index and record.index > 536 then
        local _, breaks = record.description:gsub("\n", "")
        if font:width(record.name) > 72 or breaks > 2 then wide = wide or row.id end
      end
    end
  end
  T.eq(wide, nil, "names and texts fit")
end

-- ------- in a battle
do
  local function dealt(id, move, foe)
    local b = H.duel(cart, { { slotOf(id), 50, { move } } }, { { foe, 50, { 150 } } })
    H.turn(b, 1, 1)
    return b.foe.maxHp - b.foe.hp
  end
  T.eq(dealt("SILVALLY", 718, 94), 0, "Multi-Attack does nothing to a Gengar")
  T.check(dealt("SILVALLY_DARK", 718, 94) > 0, "with the Dark Memory's form it does")
  T.check(dealt("GENESECT_BURN", 546, 94) > 0, "Techno Blast by the Drive")
  T.eq(Holding.fixed({ species = slotOf("SILVALLY_DARK") }, item("DARK_MEMORY")), true, "Trick can't take a Memory from it")
  T.eq(Holding.fixed({ species = 143 }, item("DARK_MEMORY")), false, "but from a Snorlax")
end
-- ------- a form weighs what it does, for Low Kick and Heavy Slam
do
  local wrong
  for _, row in ipairs(dofile("mods/national_dex_gen3/data/species/forms.lua")) do
    local n = slotOf(row.id)
    if n and math.abs(require("src.core.game4.battle.Rules").mon(cart, n, 50, nil, { 33 }, 20).weight - row.weight) > 1 then wrong = wrong or row.id end
  end
  T.eq(wrong, nil, "each form's weight")
end

-- ------- Zygarde completes itself at half HP, for the battle
do
  local WHOLE, SNORLAX, SPLASH = slotOf("ZYGARDE_COMPLETE"), 143, 150
  local wall = { { SNORLAX, 50, { SPLASH } } }
  local function duel(id, theirs, opts)
    return H.duel(cart, { { slotOf(id), 50, { SPLASH, 33 } }, { SNORLAX, 50, { SPLASH } } }, theirs or wall, opts)
  end
  for _, id in ipairs({ "ZYGARDE", "ZYGARDE_10" }) do
    local b = duel(id)
    local record = b.player.party[1]
    local own, max, speed, defense, weight = b.ally.species, b.ally.maxHp, b.ally.speed, b.ally.defense, b.ally.weight
    H.turn(b, 1, 1)
    T.eq(b.ally.species, own, id .. " stays as it is with all its HP")
    b.ally.hp = math.floor(max / 2)
    local said, ended = H.turn(b, 1, 1)
    T.check(ended, "the battle goes on")
    T.eq(b.ally.species, WHOLE, "Complete at half HP")
    T.check(said:find("You sense the presence of many! | ZYGARDE transformed into its Complete Forme!", 1, true), "and told (" .. said .. ")")
    T.check(b.ally.maxHp > max and b.ally.hp == math.floor(max / 2) + b.ally.maxHp - max, "with the HP it gains")
    T.check(b.ally.speed ~= speed and b.ally.defense >= defense and b.ally.weight > weight, "and its stats")
    T.check(not H.turn(b, 1, 1):find("presence"), "once")
    local whole, hp = b.ally.maxHp, b.ally.hp
    b._decide = function(_, mon) return { user = mon, move = mon.moves[1] } end
    b:switch(2) H.rest(b)
    T.eq(b.ally.species, SNORLAX, "it goes back")
    b:switch(1) H.rest(b)
    T.eq(b.ally.species .. " " .. b.ally.hp .. "/" .. b.ally.maxHp, WHOLE .. " " .. hp .. "/" .. whole, "and comes out as it left")
    require("src.mods.Runtime").emit("battle.ended", { battle = b, result = "win" })
    T.eq(record.species, own, "itself again after the battle")
    T.eq(record.hp .. "/" .. record.maxHp, math.min(hp, max) .. "/" .. max, "with its own HP, no more than it can have")
  end
  local b = duel("ZYGARDE", { { slotOf("ZYGARDE"), 50, { SPLASH } } })
  b.foe.hp = 5
  T.check(H.turn(b, 1, 1):find("The foe’s ZYGARDE transformed", 1, true) and b.foe.species == WHOLE, "a foe's does it too")
  T.eq(b.ally.species, slotOf("ZYGARDE"), "without mine")
  b = duel("KYUREM")
  b.ally.hp = 1
  T.check(not H.turn(b, 1, 1):find("presence"), "nobody else")
  b = duel("ZYGARDE")
  b.ally.hp, b.foe.hp = 10, 1
  T.check(not H.turn(b, 2, 1):find("presence"), "not when the battle is won")
  b = duel("ZYGARDE", { { slotOf("ZYGARDE"), 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, { double = true })
  for _, one in ipairs(b:mons()) do one.hp = 20 end
  local said, ended = H.both(b, { 1, 1 }, { 1, 1 })
  T.check(ended and select(2, said:gsub("Complete Forme", "")) == 2, "both sides' in a double battle")
  -- what an older save or a catch brings along
  p.party, p.box = { mon("ZYGARDE_COMPLETE") }, { mon("ZYGARDE_COMPLETE") }
  p.party[1].hp = 40
  forms.loaded(p)
  T.eq(p.party[1].species .. " " .. p.box[1].species .. " " .. p.party[1].hp, slotOf("ZYGARDE") .. " " .. slotOf("ZYGARDE") .. " 40",
    "nobody keeps the Complete Forme")
  p.box = {}
end
H.close(game)
T.eq(Forms.__ndxForms.on, nil, "a session that ends takes the form changes with it")
T.finish("national_dex_gen3 forms " .. game.version)
