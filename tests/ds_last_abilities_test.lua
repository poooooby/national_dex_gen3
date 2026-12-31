-- Standalone: luajit mods/national_dex_gen3/tests/ds_last_abilities_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The Abilities that reach past the rules of one attack, on both DS engines: Illusion, Commander, Ball Fetch,
-- Wimp Out in the wild, Sheer Force with a Life Orb, Heavy and Light Metal; and Behemoth Blade.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
local slotOf, R, on, masks
if FIVE then
  slotOf = function(id) return assert(require("src.world.game5.Records").number(game, "species", id), id) end
  on = require("src.core.game5.battle.Rules").__ndxMoves.on.abilities
  masks = require("src.core.game5.Battle").__ndxIllusion
else
  slotOf = function(id) return require("src.mods.gen4.Ids").of(game.cart):id("species", id) end
  on = require("src.core.game4.battle.Abilities").__ndxAbilities.on
  masks = require("src.core.game4.battle.Battle").__ndxIllusion
end
R = on.R
local TACKLE, SPLASH, EMBER, SEISMIC, IRON_HEAD, LOW_KICK, ORDER_UP, SWIFT = 33, 150, 52, 69, 442, 67, 856, 129
local SNORLAX, RATICATE, PIDGEOT, LIFE_ORB = 143, 20, 18, 270
local function duel(mine, theirs, opts)
  if FIVE then for _, rows in ipairs({ mine, theirs }) do for _, row in ipairs(rows) do row.item = row.item or 0 end end end
  return H.duel(FIVE and game or game.cart, mine, theirs, opts)
end
local function mine(b) return FIVE and b.hero or b.ally end
local function party(b, i) return FIVE and b.p.party[i] or b.player.party[i] end
local function nameOf(b, mon) return FIVE and b:label(mon) or mon.name end
local function species(mon) return FIVE and mon.id or mon.species end
local function setAbility(b, mon, key) if FIVE then b.stages[mon].ndxAbility = R.number[key] else mon.ability = R.number[key] end end
local function setItem(b, mon, item) if FIVE then mon.item = item else require("src.core.game4.battle.Rules").hold(game.cart, mon, item) end end
local function has(said, text, what)
  T.check(said:gsub("’", "'"):lower():find(text:lower(), 1, true) ~= nil, what .. " (" .. said .. ")")
end
local foeRow = { { SNORLAX, 50, { SPLASH, TACKLE, SEISMIC } } }

-- Illusion
do
  local zoroark = FIVE and 571 or slotOf("ZOROARK")
  local b = duel({ { zoroark, 50, { SPLASH, TACKLE } }, { SNORLAX, 50, { SPLASH } }, { PIDGEOT, 50, { SPLASH } } }, foeRow)
  if not FIVE then
    -- (which of its Abilities a record has goes by its personality)
    T.eq(mine(b).ability, R.number.ILLUSION, "Zoroark has Illusion")
  end
  local mask = masks.masks[mine(b)]
  T.check(mask and species(mask) == PIDGEOT, "it looks like the last of the party")
  local shown = nameOf(b, mine(b))
  T.check(shown ~= "" and not shown:lower():find("zoroark", 1, true), "under its name: " .. shown)
  T.eq(species(mine(b)), zoroark, "and is itself")
  H.turn(b, 1, 1)
  T.check(masks.masks[mine(b)] ~= nil, "it lasts while nothing hits it")
  has((H.turn(b, 1, 2)), "Zoroark's illusion wore off!", "a hit ends it")
  T.eq(masks.masks[mine(b)], nil, "nothing is left of it")
  T.check(nameOf(b, mine(b)):lower():find("zoroark", 1, true) ~= nil, "its own name is back")
  H.swap(b, 2)
  H.swap(b, 1)
  T.check(masks.masks[mine(b)] ~= nil, "it comes out in disguise again")
  party(b, 3).hp = 0
  H.swap(b, 2)
  H.swap(b, 1)
  T.eq(masks.masks[mine(b)] and species(masks.masks[mine(b)]), SNORLAX, "as the last that can battle")
  party(b, 2).hp = 0
  setAbility(b, mine(b), "PRESSURE")
  has((H.turn(b, 1, 1)), "illusion wore off!", "it goes with the Ability")
  H.over(b, game)
  b = duel({ { SNORLAX, 50, { SPLASH, TACKLE } } }, { { zoroark, 50, { SPLASH } }, { PIDGEOT, 50, { SPLASH } } })
  T.eq(masks.masks[b.foe] and species(masks.masks[b.foe]), PIDGEOT, "a trainer's too")
  setAbility(b, mine(b), "SNOW_CLOAK")
  has((H.turn(b, 2, 1)), "illusion wore off!", "and it is found out")
  H.over(b, game)
  b = duel({ { zoroark, 50, { SPLASH } } }, foeRow)
  T.eq(masks.masks[mine(b)], nil, "alone it is itself")
  H.over(b, game)
end

-- Commander
do
  local dondozo, tatsugiri = slotOf("DONDOZO"), slotOf("TATSUGIRI")
  local b = duel({ { dondozo, 50, { SPLASH, ORDER_UP } }, { tatsugiri, 50, { TACKLE } }, { SNORLAX, 50, { SPLASH } } },
    { { SNORLAX, 50, { SPLASH, TACKLE } }, { SNORLAX, 50, { SPLASH, SWIFT } } }, { double = true })
  local a = FIVE and b.allies or b.allies
  local dozo, tatsu = a[1], a[2]
  local function stage(mon, i, key) return FIVE and (b.stages[mon][i] or 0) or (mon.stages[key] or 0) end
  T.eq(stage(dozo, 2, "attack") .. stage(dozo, 3, "defense") .. stage(dozo, 4, "speed") .. stage(dozo, 5, "specialAttack")
    .. stage(dozo, 6, "specialDefense"), "22222", "Dondozo has a commander")
  local inside = FIVE and b.stages[tatsu].ndxCommands or tatsu.volatile.ndxCommands
  T.eq(inside, dozo, "Tatsugiri is inside")
  local turn = FIVE and function(own, theirs, aims) return H.turn(b, own, theirs, aims) end
    or function(own, theirs, aims) return H.both(b, own, theirs, aims) end
  local hp = tatsu.hp
  local said, fine = turn({ 1, 1 }, { 1, 2 })
  T.check(fine, "the turn goes on (" .. said .. ")")
  T.check(not said:lower():find("tatsugiri used", 1, true), "it does nothing")
  T.eq(tatsu.hp, hp, "and nothing hits it")
  T.check(dozo.hp < dozo.maxHp, "but its Dondozo")
  local trapped
  if FIVE then trapped = require("src.core.game5.battle.Rules").trapped(b, dozo)
  else trapped = require("src.core.game4.battle.Rules").trappedBy(dozo, b.foes, false) end
  T.eq(trapped, true, "which can't be called back")
  said = turn({ 2, 1 }, { 1, 1 })
  T.eq(stage(dozo, 2, "attack"), 3, "Order Up asks it (" .. said .. ")")
  dozo.hp = 1
  said, fine = turn({ 1, 1 }, { 1, 2 })
  T.check(fine and dozo.hp <= 0, "Dondozo faints (" .. said .. ")")
  local hidden = FIVE and b.stages[tatsu].hidden or nil
  T.eq(hidden, nil, "it is out again")
  said, fine = turn({ 1, 1 }, { 1, 1 })
  T.check(fine and said:lower():find("tatsugiri used", 1, true) ~= nil, "and has a move of its own (" .. said .. ")")
  H.over(b, game)
end

-- Ball Fetch: the engine tells of every Ball
do
  local b = duel({ { slotOf("YAMPER"), 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } }, foeRow)
  setAbility(b, mine(b), "BALL_FETCH")
  local Hooks = require("src.mods.DSHooks")
  Hooks.ballThrown(b, 4, b.foe, false, 1)
  local said = H.turn(b, 1, 1)
  has(said, "picked up the", "the first Ball that failed")
  local held = mine(b).item
  if not FIVE then held = mine(b).holds and mine(b).holds.id end
  T.eq(held, 4, "it has it")
  setItem(b, mine(b), nil)
  Hooks.ballThrown(b, 4, b.foe, false, 1)
  said = H.turn(b, 1, 1)
  T.check(not said:find("picked up", 1, true), "only the first")
  H.over(b, game)
end

-- Wimp Out in the wild
do
  local golisopod = slotOf("GOLISOPOD")
  local b, said, result
  if FIVE then
    b = duel({ { SNORLAX, 50, { SEISMIC, SPLASH } } }, foeRow)
    local p = b.p
    H.over(b, game)
    local foe = game.battle.data:mon(golisopod, 50, 20)
    foe.item, foe.maxHp = 0, foe.maxHp
    foe.moves = { { id = SPLASH, pp = 40 } }
    foe.hp = math.floor(foe.maxHp / 2) + 5
    b = game.battle
    assert(b:begin(p, "wild", { mon = foe }))
    b.said = {}
    H.rest(b)
    setAbility(b, b.foe, "EMERGENCY_EXIT")
    said = H.turn(b, 1, 1)
    result = b.result
    T.check(b.result ~= "win" and b.result ~= nil, "a wild one runs (" .. tostring(b.result) .. ": " .. said .. ")")
  else
    b = duel({ { SNORLAX, 50, { SEISMIC, SPLASH } } }, foeRow)
    local Battle = require("src.core.game4.battle.Battle")
    b = Battle.new(game.cart, b.player, golisopod, 50, function() end)
    b.said, b.random = {}, function(n) return math.ceil(n / 2) end
    local display = b._display
    b._display = function(self, words, ...) self.said[#self.said + 1] = words return display(self, words, ...) end
    b:_ready()
    H.rest(b)
    setAbility(b, b.foe, "EMERGENCY_EXIT")
    b.foe.hp = math.floor(b.foe.maxHp / 2) + 5
    b.foe.moves = { require("src.core.game4.battle.Data").move(game.cart, SPLASH, b.foe.pp) }
    said = H.turn(b, 1, 1)
    T.eq(b.result, "fled", "a wild one runs (" .. said .. ")")
  end
end

-- Sheer Force and the Life Orb: Swift has nothing to lose, Ember has
do
  local b = duel({ { SNORLAX, 50, { EMBER, SWIFT } } }, foeRow)
  local me = mine(b)
  setAbility(b, me, "SHEER_FORCE")
  setItem(b, me, LIFE_ORB)
  H.turn(b, 1, 1)
  T.eq(me.hp, me.maxHp, "a move it makes stronger costs nothing")
  H.turn(b, 2, 1)
  T.eq(me.maxHp - me.hp, math.floor(me.maxHp / 10), "any other does")
  H.over(b, game)
end

-- What a Pokemon weighs
do
  local function hit(key)
    local b = duel({ { RATICATE, 50, { LOW_KICK } } }, { { slotOf("DRAGONITE"), 50, { SPLASH } } }) -- 210 kg: at most, or half
    setAbility(b, mine(b), "PRESSURE")
    setAbility(b, b.foe, key)
    local before = b.foe.hp
    -- (the weight changes as the Ability comes in)
    H.turn(b, 1, 1)
    local first = before - b.foe.hp
    before = b.foe.hp
    H.turn(b, 1, 1)
    local second = before - b.foe.hp
    H.over(b, game)
    return math.min(first, second)
  end
  local plain, light = hit("PRESSURE"), hit("LIGHT_METAL")
  T.check(light < plain, ("Light Metal: Low Kick takes %d of it, not %d"):format(light, plain))
end

-- Behemoth Blade
do
  local crowned = slotOf("ZACIAN_CROWNED")
  local b = duel({ { crowned, 50, { IRON_HEAD, SPLASH } }, { SNORLAX, 50, { SPLASH } } }, foeRow)
  T.eq(mine(b).moves[1].id, 781, "Iron Head is Behemoth Blade")
  has((H.turn(b, 1, 1)), "Behemoth Blade", "it is used")
  H.swap(b, 2)
  local kept = party(b, 1).moves[1]
  if FIVE then kept = kept.id end
  T.eq(kept, IRON_HEAD, "it knows Iron Head")
  H.over(b, game)
end

H.close(game)
T.finish("ds_last_abilities_test " .. GAME)
