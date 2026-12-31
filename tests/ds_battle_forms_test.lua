-- Standalone: luajit mods/national_dex_gen3/tests/ds_battle_forms_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The forms an Ability, a move or coming out makes during a battle, on both DS engines: when each one comes and
-- goes, what it changes, and that nobody keeps one.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)

local slotOf, R
if FIVE then
  slotOf = function(id) return assert(require("src.world.game5.Records").number(game, "species", id), id) end
  R = require("src.core.game5.battle.Rules").__ndxMoves.on.abilities.R
else
  slotOf = function(id) return require("src.mods.gen4.Ids").of(game.cart):id("species", id) end
  R = require("src.core.game4.battle.Abilities").__ndxAbilities.on.R
end
local TACKLE, SPLASH, SURF, EMBER, SWIFT, FURY, SUNNY, HAIL, KINGS, RELIC, TOXIC, SEISMIC = 33, 150, 57, 52, 129, 154, 241, 258, 588, 547, 92, 69
local SNORLAX, RATICATE = 143, 20
local names = {}
local function species(mon)
  local n = mon.id
  if not FIVE then n = mon.species end
  for id, row in pairs(names) do if row == n then return id end end
  return tostring(n)
end
for _, id in ipairs({ "AEGISLASH", "AEGISLASH_BLADE", "MIMIKYU", "MIMIKYU_BUSTED", "EISCUE", "EISCUE_NOICE", "PALAFIN", "PALAFIN_HERO",
    "WISHIWASHI", "WISHIWASHI_SCHOOL", "MORPEKO", "MORPEKO_HANGRY", "CRAMORANT", "CRAMORANT_GULPING", "CRAMORANT_GORGING",
    "TERAPAGOS", "TERAPAGOS_TERASTAL", "MELOETTA", "MELOETTA_PIROUETTE", "XERNEAS", "XERNEAS_ACTIVE", "DARMANITAN", "DARMANITAN_ZEN",
    "GRENINJA", "GRENINJA_ASH", "MINIOR", "MINIOR_RED" }) do names[id] = slotOf(id) end
local function duel(mine, theirs, opts)
  if FIVE then for _, rows in ipairs({ mine, theirs }) do for _, row in ipairs(rows) do row.item = row.item or 0 end end end
  local b = H.duel(FIVE and game or game.cart, mine, theirs, opts)
  return b
end
local function mine(b) return FIVE and b.hero or b.ally end
local function party(b, i) return FIVE and b.p.party[i] or b.player.party[i] end
local function value(b, mon, i)
  if FIVE then return b.data:stat(mon, i) end
  return mon[({ [2] = "attack", [3] = "defense", [4] = "speed", [5] = "specialAttack", [6] = "specialDefense" })[i]]
end
local function has(said, text, what)
  T.check(said:gsub("’", "'"):find(text, 1, true) ~= nil, what .. " (" .. said .. ")")
end
local function setAbility(b, mon, key)
  if FIVE then b.stages[mon].ndxAbility = R.number[key] else mon.ability = R.number[key] end
end
local foeRow = { { SNORLAX, 50, { SPLASH, TACKLE, EMBER, FURY, HAIL, SEISMIC } } }
local function start(id, moves, theirs, opts)
  return duel({ { slotOf(id), 50, moves }, { SNORLAX, 50, { SPLASH } } }, theirs or foeRow, opts)
end
local function switch(b, i)
  if FIVE then return H.swap(b, i) end
  return H.swap(b, i)
end

-- Stance Change
do
  local b = start("AEGISLASH", { TACKLE, KINGS, SPLASH })
  local attack = value(b, mine(b), 2)
  T.eq(species(mine(b)), "AEGISLASH", "Aegislash comes out in its Shield Forme")
  H.turn(b, 3, 1)
  T.eq(species(mine(b)), "AEGISLASH", "and stays in it for a status move")
  has((H.turn(b, 1, 1)), "Changed to Blade Forme!", "an attack")
  T.eq(species(mine(b)), "AEGISLASH_BLADE", "it is in its Blade Forme")
  T.check(value(b, mine(b), 2) > 2 * attack, "with that one's Attack")
  local said = H.turn(b, 1, 1)
  T.check(not said:find("Changed to", 1, true), "once")
  has((H.turn(b, 2, 1)), "Changed to Shield Forme!", "King's Shield")
  T.eq(species(mine(b)) .. " " .. value(b, mine(b), 2), "AEGISLASH " .. attack, "it is back")
  H.turn(b, 1, 1)
  switch(b, 2)
  T.eq(species(party(b, 1)), "AEGISLASH", "and as it leaves")
  switch(b, 1)
  H.turn(b, 1, 1)
  T.eq(species(mine(b)), "AEGISLASH_BLADE", "again")
  H.over(b, game)
  T.eq(species(party(b, 1)), "AEGISLASH", "itself after the battle")
end

-- Disguise and Ice Face
do
  local b = start("MIMIKYU", { SPLASH, TACKLE })
  local max = mine(b).maxHp
  local said = H.turn(b, 1, 3)
  has(said, "disguise was busted!", "a hit")
  T.eq(max - mine(b).hp, math.floor(max / 8), "takes an eighth")
  T.eq(species(mine(b)), "MIMIKYU_BUSTED", "and the disguise")
  local hp = mine(b).hp
  said = H.turn(b, 1, 3)
  T.check(mine(b).hp < hp and not said:find("decoy", 1, true), "the next one is a hit like any other")
  switch(b, 2)
  switch(b, 1)
  T.eq(species(mine(b)), "MIMIKYU_BUSTED", "it stays busted")
  H.over(b, game)
  T.eq(species(party(b, 1)), "MIMIKYU", "until the battle is over")
  b = start("MIMIKYU", { SPLASH })
  mine(b).hp = 1
  H.turn(b, 1, 3)
  T.eq(party(b, 1).hp, 0, "one with nothing left faints of it")
  H.over(b, game)
  b = start("MIMIKYU", { SPLASH }, { { SNORLAX, 50, { EMBER } } })
  setAbility(b, b.foe, "MOLD_BREAKER")
  H.turn(b, 1, 1)
  T.eq(species(mine(b)), "MIMIKYU", "Mold Breaker goes past it")
  H.over(b, game)

  b = start("EISCUE", { SPLASH, HAIL })
  H.turn(b, 1, 3)
  T.check(mine(b).hp < mine(b).maxHp and species(mine(b)) == "EISCUE", "Ice Face lets a special hit through")
  hp = mine(b).hp
  has((H.turn(b, 1, 2)), "Ice Face broke!", "a physical one")
  T.eq(mine(b).hp .. " " .. species(mine(b)), hp .. " EISCUE_NOICE", "takes only the ice")
  has((H.turn(b, 2, 1)), "Ice Face was restored!", "hail puts it back")
  T.eq(species(mine(b)), "EISCUE", "and its form")
  H.over(b, game)
  -- a move of several hits: the ice stops the first of them only
  b = start("EISCUE", { SPLASH }, { { SNORLAX, 50, { 24 } } })
  hp = mine(b).hp
  said = H.turn(b, 1, 1)
  T.check(mine(b).hp < hp, "a second hit goes through")
  has(said, "super effective", "with what its type makes of it")
  H.over(b, game)
end

-- Zero to Hero
do
  local b = start("PALAFIN", { SPLASH, TACKLE })
  local attack = value(b, mine(b), 2)
  switch(b, 2)
  local said = switch(b, 1) .. H.turn(b, 1, 1)
  has(said, "underwent a heroic transformation!", "Palafin comes back")
  T.eq(species(mine(b)), "PALAFIN_HERO", "as a hero")
  T.check(value(b, mine(b), 2) > 1.5 * attack, "with its Attack")
  switch(b, 2)
  said = switch(b, 1) .. H.turn(b, 1, 1)
  T.check(species(mine(b)) == "PALAFIN_HERO" and not said:find("heroic", 1, true), "and stays one, said once")
  H.over(b, game)
  T.eq(species(party(b, 1)), "PALAFIN", "until the battle is over")
end

-- by its HP
do
  local b = start("WISHIWASHI", { SPLASH })
  local said = table.concat(b.said, " | ") .. H.turn(b, 1, 1)
  has(said, "formed a school!", "Schooling")
  T.eq(species(mine(b)), "WISHIWASHI_SCHOOL", "at Lv. 50")
  mine(b).hp = 5
  has((H.turn(b, 1, 1)), "stopped schooling!", "with little HP left")
  T.eq(species(mine(b)), "WISHIWASHI", "it is alone")
  H.over(b, game)
  b = duel({ { slotOf("WISHIWASHI"), 19, { SPLASH } } }, foeRow)
  H.turn(b, 1, 1)
  T.eq(species(mine(b)), "WISHIWASHI", "not below Lv. 20")
  H.over(b, game)

  b = start("MINIOR", { SPLASH, TACKLE }, { { SNORLAX, 50, { SPLASH, TOXIC } } })
  mine(b).pid = 7
  H.turn(b, 1, 2)
  T.eq(mine(b).status, nil, "a whole Minior can't be poisoned")
  mine(b).hp = 20
  has((H.turn(b, 1, 1)), "Shields Down activated!", "Shields Down")
  T.eq(species(mine(b)), "MINIOR_RED", "its Core")
  T.check(value(b, mine(b), 4) > 100, "is quick")
  H.over(b, game)

  b = start("DARMANITAN", { SPLASH })
  setAbility(b, mine(b), "ZEN_MODE")
  mine(b).hp = 20
  has((H.turn(b, 1, 1)), "transformed into Zen Mode!", "Zen Mode")
  T.eq(species(mine(b)), "DARMANITAN_ZEN", "at half HP")
  mine(b).hp = mine(b).maxHp
  has((H.turn(b, 1, 1)), "left Zen Mode!", "above it")
  H.over(b, game)
end

-- Hunger Switch, Gulp Missile
do
  local b = start("MORPEKO", { SPLASH })
  H.turn(b, 1, 1)
  T.eq(species(mine(b)), "MORPEKO_HANGRY", "Morpeko is hungry after a turn")
  H.turn(b, 1, 1)
  T.eq(species(mine(b)), "MORPEKO", "and full after the next")
  H.over(b, game)
  b = start("CRAMORANT", { SURF, SPLASH })
  has((H.turn(b, 1, 1)), "caught something!", "Surf")
  T.eq(species(mine(b)), "CRAMORANT_GULPING", "an Arrokuda")
  local hp, max = b.foe.hp, b.foe.maxHp
  local said = H.turn(b, 2, 2)
  has(said, "was hit by the prey!", "a hit")
  T.eq(hp - b.foe.hp, math.floor(max / 4), "it takes a quarter")
  H.turn(b, 2, 1)
  T.eq(species(mine(b)), "CRAMORANT", "and is itself again")
  mine(b).hp = math.floor(mine(b).maxHp / 3)
  H.turn(b, 1, 1)
  T.eq(species(mine(b)), "CRAMORANT_GORGING", "a Pikachu with little HP")
  b.random = b.random
  H.turn(b, 2, 2)
  T.check(b.foe.status ~= nil or mine(b).hp <= 0, "which paralyzes")
  H.over(b, game)
  b = start("CRAMORANT", { 291, SPLASH })
  has((H.turn(b, 1, 1)), "caught something!", "Dive")
  T.eq(species(mine(b)), "CRAMORANT_GULPING", "as it goes under")
  T.check(select(2, H.turn(b, 1, 1)), "and it comes up again")
  T.eq(species(mine(b)), "CRAMORANT_GULPING", "with it")
  H.over(b, game)
end

-- several hits, two against two, one that has Terastallized
do
  local b = start("MIMIKYU", { SPLASH }, { { SNORLAX, 50, { SWIFT, 41 } } })
  if FIVE then b.stages[b.foe].ndxTypes = nil end
  local said = H.turn(b, 1, 2) -- Twineedle
  local _, count = said:gsub("decoy", "")
  T.eq(count, 1, "Disguise stops the first of two hits (" .. said .. ")")
  H.over(b, game)

  local rows = { { slotOf("AEGISLASH"), 50, { TACKLE, KINGS } }, { slotOf("MORPEKO"), 50, { SPLASH } } }
  b = duel(rows, { { SNORLAX, 50, { SPLASH } }, { slotOf("WISHIWASHI"), 50, { SPLASH } } }, { double = true })
  local ended
  if FIVE then said, ended = H.turn(b, { 1, 1 }, { 1, 1 }) else said, ended = H.both(b, { 1, 1 }, { 1, 1 }) end
  T.check(ended, "a double battle goes on")
  local foes = FIVE and b.enemies or b.foes
  T.eq(species(b.allies[1]) .. " " .. species(b.allies[2]) .. " " .. species(foes[2]), "AEGISLASH_BLADE MORPEKO_HANGRY WISHIWASHI_SCHOOL",
    "each has its own (" .. said .. ")")
  H.over(b, game)
end

-- Tera Shift, Relic Song, Active Mode, Battle Bond
do
  local b = start("TERAPAGOS", { SPLASH, TACKLE })
  local said = table.concat(b.said, " | ") .. H.turn(b, 1, 1)
  has(said, "transformed into its Terastal Form!", "Terapagos")
  T.eq(species(mine(b)), "TERAPAGOS_TERASTAL", "as it comes out")
  T.check(mine(b).hp == mine(b).maxHp, "with that form's HP")
  local key = FIVE and require("src.core.game5.battle.Rules").__ndxMoves.keyOf(b, mine(b)) or R.key[mine(b).ability]
  T.eq(key, "TERA_SHELL", "and its Ability")
  H.over(b, game)
  T.eq(species(party(b, 1)), "TERAPAGOS", "itself after the battle")

  b = start("MELOETTA", { RELIC, SPLASH })
  H.turn(b, 1, 1)
  T.eq(species(mine(b)), "MELOETTA_PIROUETTE", "Relic Song")
  H.turn(b, 2, 1)
  H.turn(b, 1, 1)
  T.eq(species(mine(b)), "MELOETTA", "and back")
  H.over(b, game)

  b = start("XERNEAS", { SPLASH })
  said = table.concat(b.said, " | ") .. H.turn(b, 1, 1)
  has(said, "entered Active Mode!", "Xerneas")
  H.over(b, game)

  b = start("GRENINJA", { TACKLE, SPLASH }, { { SNORLAX, 50, { SPLASH } }, { SNORLAX, 50, { SPLASH } } })
  setAbility(b, mine(b), "BATTLE_BOND")
  b.foe.hp = 1
  said = H.turn(b, 1, 1)
  has(said, "became Ash-Greninja!", "a knock-out with Battle Bond")
  T.eq(species(mine(b)), "GRENINJA_ASH", "for the rest of the battle")
  H.over(b, game)
  T.eq(species(party(b, 1)), "GRENINJA", "itself after it")
end

-- the cartridge's own that Black and White's engine leaves alone: Castform and Cherrim
if FIVE then
  local b = duel({ { 351, 50, { SUNNY, SPLASH, HAIL }, ability = 59 }, { SNORLAX, 50, { SPLASH } } }, foeRow)
  H.turn(b, 1, 1)
  local K = require("src.core.game5.battle.Rules").__ndxMoves.on.K
  T.eq((b.hero.form or 0) .. " " .. K.types(b, b.hero)[1], "1 9", "Castform in the sun")
  H.turn(b, 3, 1)
  T.eq((b.hero.form or 0) .. " " .. K.types(b, b.hero)[1], "3 14", "in hail")
  H.swap(b, 2)
  T.eq(b.p.party[1].form or 0, 0, "itself as it leaves")
  H.over(b, game)

  b = duel({ { 421, 50, { SUNNY, TACKLE }, ability = 122 } }, foeRow)
  H.turn(b, 1, 1)
  T.eq(b.hero.id, slotOf("CHERRIM_SUNSHINE"), "Cherrim in the sun")
  H.over(b, game)
  T.eq(b.p.party[1].id, 421, "itself after the battle")
end

H.close(game)
T.finish("national_dex_gen3 battle forms " .. game.version)
