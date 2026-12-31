-- Standalone: luajit mods/national_dex_gen3/tests/ds_type_hints_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- Type Hints on the DS games (src/gen4/type_hint.lua): the number for a move against a foe, what says nothing, that no
-- Ability is given away and nothing of the battle is changed by asking, and when the chip shows.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
local hub = FIVE and require("src.core.game5.battle.Gauge").__ndxBattle or require("src.core.game4.battle.Widgets").__ndxBattle
T.check(type(hub.typeHint) == "function", "the HP boxes have somebody to ask")
local slotOf
if FIVE then slotOf = function(id) return assert(require("src.world.game5.Records").number(game, "species", id), id) end
else slotOf = function(id) return require("src.mods.gen4.Ids").of(game.cart):id("species", id) end end

local TACKLE, SPLASH, SURF, EMBER, THUNDERBOLT, EARTHQUAKE, SEISMIC, SHADOW_BALL, FREEZE_DRY, STRUGGLE = 33, 150, 57, 52, 85, 89, 69, 247, 573, 165
local MEW, SNORLAX, GENGAR, GYARADOS, GOLEM, CHARIZARD = 151, 143, 94, 130, 76, 6
local function duel(mine, theirs, opts)
  for _, rows in ipairs({ mine, theirs }) do for _, row in ipairs(rows) do row.item = row.item or 0 end end
  return H.duel(FIVE and game or game.cart, mine, theirs, opts)
end
-- what the chip says for the move under the cursor
local function hint(b, foe, i)
  if FIVE then b.mode, b.cursor = "moves", i else b.phase, b.menu, b.moves, b.cursor = "choose", "moves", b.ally.moves, i end
  local words, up = hub.typeHint(b, foe)
  return tostring(words) .. (up == true and " +" or up == false and " -" or "")
end
local function against(species, moves, i)
  local b = duel({ { MEW, 50, moves } }, { { species, 50, { SPLASH } } })
  return hint(b, b.foe, i or 1), b
end

T.eq(against(CHARIZARD, { SURF }), "SUPER 2x +", "Surf on Charizard")
T.eq(against(CHARIZARD, { THUNDERBOLT }), "SUPER 2x +", "Thunderbolt on Charizard")
T.eq(against(GOLEM, { SURF }), "SUPER 4x +", "Surf on Golem")
T.eq(against(GYARADOS, { EMBER }), "NOT VERY 0.5x -", "Ember on Gyarados")
T.eq(against(SNORLAX, { SHADOW_BALL }), "NO EFFECT", "Shadow Ball on Snorlax")
T.eq(against(SNORLAX, { TACKLE }), "nil", "nothing for the usual damage")
T.eq(against(GYARADOS, { SPLASH }), "nil", "nor for a move that deals none")
T.eq(against(SNORLAX, { SEISMIC }), "nil", "a set damage says nothing")
T.eq(against(GENGAR, { SEISMIC }), "NO EFFECT", "but when it has no effect")
T.eq(against(GENGAR, { STRUGGLE }), "nil", "and Struggle nothing")
T.eq(against(GYARADOS, { FREEZE_DRY }), "SUPER 4x +", "Freeze-Dry on Water and Flying")
T.eq(against(slotOf("CLEFABLE"), { 337 }), "NO EFFECT", "a Dragon move on a Fairy")

-- Levitate is not given away, and asking changes nothing
do
  local words, b = against(GENGAR, { EARTHQUAKE })
  T.eq(words, "SUPER 2x +", "Earthquake on a Gengar that floats: its Ability is its own secret")
  local hp, ability = b.foe.hp, b.foe.ability
  local before = FIVE and b.stages[b.foe]
  hint(b, b.foe, 1)
  T.eq(b.foe.hp .. "/" .. tostring(b.foe.ability), hp .. "/" .. tostring(ability), "the foe is as it was")
  if FIVE then
    local n = 0
    for _ in pairs(b.stages) do n = n + 1 end
    T.eq(n, 2, "and the battle knows two Pokémon")
    T.check(b.stages[b.foe] == before, "with their own stages")
  end
end

-- when it shows
do
  local _, b = against(CHARIZARD, { SURF, EMBER })
  T.eq(hint(b, b.foe, 2), "NOT VERY 0.5x -", "the cursor moves on, the hint with it")
  T.eq(hint(b, b.foe, 1), "SUPER 2x +", "and back")
  T.eq(tostring((hub.typeHint(b, FIVE and b.hero or b.ally))), "nil", "nothing on one's own")
  if FIVE then b.mode = "target" else b.menu, b.pendingMove = "target", b.ally.moves[1] end
  T.eq(tostring((hub.typeHint(b, b.foe))), "SUPER 2x", "while the target is picked")
  if FIVE then b.mode = "commands" else b.menu = "command" end
  T.eq(tostring((hub.typeHint(b, b.foe))), "nil", "not before a move is looked at")
end
T.finish("national_dex_gen3 " .. GAME .. " type hints")
