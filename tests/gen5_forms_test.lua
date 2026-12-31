-- Standalone: luajit mods/national_dex_gen3/tests/gen5_forms_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The items that change a form on Black / White: used, held, fusions, the days, the Boxes, the counters, in
-- a battle, and a save with a fused Pokémon.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local Inventory, Progression = require("src.core.game5.Inventory"), require("src.core.game5.Progression")
local Identity, Records = require("src.core.game5.Identity"), require("src.world.game5.Records")
local Persistence, Storage = require("src.core.game5.Persistence"), require("src.core.game5.Storage")
local Lifecycle, Shops = require("src.core.game5.Lifecycle"), require("src.core.game5.script.Shops")
local data = game.battle.data
local p = H.player(game)
Lifecycle.enter(game, true)
local function slotOf(id) return game.mods.exports.national_dex_gen3.slotOf(id) or Records.number(game, "species", id) end
local function item(id) return (assert(Records.number(game, "item", id), id)) end
local function mon(id, moves, level)
  local m = Identity.wild(game.battle, p, (assert(slotOf(id), id)), level or 50, nil, { lead = {} })
  m.item = nil
  if moves then
    m.moves = {}
    for i, n in ipairs(moves) do m.moves[i] = { id = n, pp = data:move(n).pp } end
  end
  return m
end
local function ids(m) local out = {} for i, move in ipairs(m.moves) do out[i] = move.id end return out end
local forms = Progression.__ndxForms.on
local X = dofile("mods/national_dex_gen3/tests/_ds_forms.lua")({ T = T, game = game, forms = forms, slotOf = slotOf,
  item = item, mon = mon, moves = ids, id = function(m) return m.id end,
  dex = function(n) return p.caught[require("src.core.game5.Species").key(n)] == true end,
  give = function(m, id)
    if id then Inventory.add(p, item(id), 1) end
    T.eq((Inventory.hold(game.cart, p, m, id and item(id) or nil)), true, "it changes hands")
  end,
  box = function(slot) T.eq((Storage.move(p, 0, slot, 3, 4)), true, "into a Box") end,
  release = function(slot) Storage.release(p, 0, slot) end,
  releaseBox = function() Storage.release(p, 3, 4) end,
  boxed = function() return p.boxes[3][4] end,
  empty = function() p.boxes = {} end })

-- ------- the counters
p.badges = {}
for i = 1, 8 do p.badges[i] = true end
local function sold(shop, id)
  for _, n in ipairs(Shops.offer(game, shop).items) do if n == item(id) then return true end end
  return false
end
T.check(sold(15, "REVEAL_GLASS") and sold(19, "DNA_SPLICERS") and sold(19, "CAP_CASE"), "form items with the evolution items")
T.check(sold(13, "FIRE_MEMORY") and sold(13, "RUSTED_SWORD"), "the held ones with the held items")
p.badges = {}
T.check(sold(15, "DNA_SPLICERS") and not sold(15, "ICE_STONE"), "without a Gym Badge, as on the other games")
do
  local font, wide = require("src.core.game5.Font").new(game.cart), nil
  for _, list in ipairs({ dofile("mods/national_dex_gen3/data/form_changes.lua").items, dofile("mods/national_dex_gen3/data/held_items.lua") }) do
    for _, row in ipairs(list) do
      local n = Records.number(game, "item", row.id)
      if n and n > 626 then
        local _, breaks = game.text:get(53, n):gsub("\n", "")
        if font:width(game.text:get(54, n)) > 72 or breaks > 2 or game.text:get(53, n):find("%u%u%u%u") then wide = wide or row.id end
      end
    end
  end
  T.eq(wide, nil, "names and texts fit, in the game's own letters")
end

-- ------- in a battle: Silvally's own type, and its move's
do
  local function dealt(id, foe)
    local b = H.duel(game, { { slotOf(id), 50, { 718 } } }, { { foe, 50, { 150 } } })
    H.turn(b, 1, 1)
    return b.foe.maxHp - b.foe.hp
  end
  T.eq(dealt("SILVALLY", 94), 0, "Multi-Attack does nothing to a Gengar")
  T.check(dealt("SILVALLY_DARK", 94) > 0, "with the Dark Memory's form it does")
end

-- ------- a form weighs what it does, for Low Kick and Heavy Slam
do
  local wrong
  for _, row in ipairs(dofile("mods/national_dex_gen3/data/species/forms.lua")) do
    local n = game.mods.exports.national_dex_gen3.slotOf(row.id)
    if n and math.abs(data:personal(n).weight - row.weight) > 1 then wrong = wrong or row.id end
  end
  T.eq(wrong, nil, "each form's weight")
end

-- ------- Zygarde completes itself at half HP, for the battle
do
  local WHOLE, SNORLAX, SPLASH = slotOf("ZYGARDE_COMPLETE"), 143, 150
  local wall = { { SNORLAX, 50, { SPLASH } } }
  local Rules = require("src.core.game5.battle.Rules")
  local function duel(id, theirs, opts)
    return H.duel(game, { { slotOf(id), 50, { SPLASH, 33 } }, { SNORLAX, 50, { SPLASH } } }, theirs or wall, opts)
  end
  for _, id in ipairs({ "ZYGARDE", "ZYGARDE_10" }) do
    local b = duel(id)
    local z = b.hero
    local own, max, speed = z.id, z.maxHp, Rules.stat(b, z, 4)
    H.turn(b, 1, 1)
    T.eq(z.id, own, id .. " stays as it is with all its HP")
    z.hp = math.floor(max / 2)
    local said, ended = H.turn(b, 1, 1)
    T.check(ended, "the battle goes on")
    T.eq(z.id, WHOLE, "Complete at half HP")
    T.check(said:find("You sense the presence of many! | Zygarde transformed into its Complete Forme!", 1, true), "and told (" .. said .. ")")
    T.check(z.maxHp > max and z.hp == math.floor(max / 2) + z.maxHp - max, "with the HP it gains")
    T.check(Rules.stat(b, z, 4) ~= speed, "and its stats")
    T.check(not H.turn(b, 1, 1):find("presence"), "once")
    local hp = z.hp
    require("src.mods.Runtime").emit("battle.ended", { battle = b, result = "win" })
    T.eq(z.id, own, "itself again after the battle")
    T.eq(z.hp .. "/" .. z.maxHp, math.min(hp, max) .. "/" .. max, "with its own HP, no more than it can have")
    T.eq(data:valid(z), true, "and sound")
  end
  local b = duel("ZYGARDE", { { slotOf("ZYGARDE"), 50, { SPLASH } } })
  b.foe.hp = 5
  local said = H.turn(b, 1, 1):gsub("’", "'")
  T.check(said:find("The foe's Zygarde transformed", 1, true) and b.foe.id == WHOLE, "a foe's does it too (" .. said .. ")")
  T.eq(b.hero.id, slotOf("ZYGARDE"), "without mine")
  b = duel("GIRATINA")
  b.hero.hp = 1
  T.check(not H.turn(b, 1, 1):find("presence"), "nobody else")
  b = duel("ZYGARDE")
  b.hero.hp, b.foe.hp = 10, 1
  T.check(not H.turn(b, 2, 1):find("presence"), "not when the battle is won")
  b = duel("ZYGARDE", { { slotOf("ZYGARDE"), 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, { double = true })
  b.allies[1].hp, b.enemies[1].hp = 20, 20
  local both, ended = H.turn(b, { 1, 1 }, { 1, 1 })
  T.check(ended and select(2, both:gsub("Complete Forme", "")) == 2, "both sides' in a double battle")
  -- what an older save or a catch brings along
  p = H.player(game)
  p.party, p.boxes = { mon("ZYGARDE_COMPLETE") }, { [1] = { [3] = mon("ZYGARDE_COMPLETE") } }
  forms.loaded(p)
  T.eq(p.party[1].id .. " " .. p.boxes[1][3].id, slotOf("ZYGARDE") .. " " .. slotOf("ZYGARDE"), "nobody keeps the Complete Forme")
  T.eq(p.party[1].hp, p.party[1].maxHp, "its HP no higher than its own")
end

-- ------- a save with a fused one
H.player(game)
p = game.player
game.adopted = nil
Lifecycle.enter(game, true)
local k, r = mon("KYUREM", { 184 }), mon("RESHIRAM", { 1 })
r.nickname = "Blaze"
k.item = item("FIRE_MEMORY")
p.party = { k, r, mon("SNIVY") }
X.use(k, "DNA_SPLICERS")
X.is(k, "KYUREM_WHITE", "White Kyurem")
T.eq(data:valid(k), true, "the engine finds nothing wrong with it")
local ok, why = Lifecycle.write(game)
T.eq(ok, true, "it saves (" .. tostring(why) .. ")")
H.close(game)
T.eq(Progression.__ndxForms.on, nil, "a session that ends takes the form changes with it")
game = H.session(true)
game.player = assert(Persistence.read(game))
Lifecycle.enter(game, false)
forms = Progression.__ndxForms.on
k = game.player.party[1]
T.eq(k.id, slotOf("KYUREM_WHITE"), "White Kyurem is back")
local result = require("src.mods.DSMechanics").useItem(item("DNA_SPLICERS"), { target = k, slot = 1 })
T.eq(result, "kept", "the DNA Splicers split it")
T.eq((game.player.party[3] or {}).nickname, "Blaze", "and Reshiram is itself")
T.eq(data:valid(game.player.party[3]), true, "and sound")
H.close(game)
T.finish("national_dex_gen3 forms " .. GAME)
