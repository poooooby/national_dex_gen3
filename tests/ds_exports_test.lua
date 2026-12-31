-- Standalone: luajit mods/national_dex_gen3/tests/ds_exports_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- What another mod reads there (src/gen4/exports.lua, src/api.lua), called as such a mod does: a Pokémon of the party,
-- the one in battle, and rubbish, which no call may throw at.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
local X = game.mods.exports.national_dex_gen3
T.check(type(X) == "table", "its exports are there")
local item = {}
for _, row in ipairs(X.gimmicks.items()) do item[row.id] = row.index end
local GENGAR, SNORLAX, GRENINJA, RATTATA = 94, 143, X.slotOf("GRENINJA"), 19
local SHADOW_BALL, SPLASH, CHARM = 247, 150, 204

local function duel(mine, theirs)
  for _, rows in ipairs({ mine, theirs }) do for _, row in ipairs(rows) do row.item = row.item or 0 end end
  local b = H.duel(FIVE and game or game.cart, mine, theirs, {})
  game.battle, b.game = b, b.game or game
  return b
end
local b = duel({ { GENGAR, 50, { SHADOW_BALL, SPLASH, CHARM } }, { GRENINJA, 50, { SPLASH } }, { RATTATA, 50, { SPLASH } } },
  { { SNORLAX, 50, { SPLASH } } })
local p = FIVE and b.p or b.player
game.player = p
local gengar, frog, rat = p.party[1], p.party[2], p.party[3]
-- (the bare ones of a Gen 5 test have no personality)
for i, mon in ipairs(p.party) do mon.pid = mon.pid or 100 + i end
local mine, foe = FIVE and b.hero or b.ally, b.foe

-- ------- power-ups
local G = X.gimmicks
T.eq(G.version, 3, "trainers can be planned for, and Dynamax can be told what has changed")
local own = G.teraType(gengar)
T.check(own == "GHOST" or own == "POISON", "a Tera Type of its own (" .. tostring(own) .. ")")
T.eq(G.setTeraType(gengar, "STELLAR"), true, "given another")
T.eq(G.teraType(gengar), "STELLAR", "which it has now")
T.eq(G.teraType(mine), "STELLAR", "in battle too")
T.eq(select(2, G.setTeraType(gengar, "SHADOW")), "type", "no such type")
G.setTeraType(gengar, nil)
T.eq(G.teraType(gengar), own, "and its own again")
T.eq(G.megaFormOf(gengar), nil, "no stone, no Mega Evolution")
gengar.item = item.GENGARITE
T.eq(G.megaFormOf(gengar), "GENGAR_MEGA", "with its stone")
gengar.item = item.GHOSTIUM_Z
local z = G.zMoveFor(gengar, SHADOW_BALL) or {}
T.eq(z.id, "NEVER_ENDING_NIGHTMARE", "its Z-Move")
T.eq(z.power, 160, "as strong as it gets")
T.eq(z.type, "GHOST", "a Ghost one")
T.eq(G.zMoveFor(gengar, SPLASH), nil, "none for a move of another type")
gengar.item = 0
T.eq(G.megaStonesFor("GENGAR")[1].stone, "GENGARITE", "the stone a trainer's needs")
T.eq(G.zCrystalFor("FIRE"), "FIRIUM_Z", "and the crystal")
T.eq(G.foeAllowed("mega"), (FIVE and require("src.core.game5.Inventory") or require("src.core.game4.Inventory")).count(p, item.MEGA_RING) > 0,
  "a trainer's only once the player has the ring")
T.eq(G.setTrainerPlanner(function() end), true, "a planner is taken")
T.eq(G.setTrainerPlanner(5), false, "but not that")
G.setTrainerPlanner(nil)

-- ------- items and Abilities
local F, A = X.forms, X.abilities
T.eq(F.usable("ABILITY_PATCH", frog), true, "the Patch does something for Greninja")
T.eq(F.usable("ASHS_CAP", frog), true, "so does the cap")
T.eq(F.usable("ASHS_CAP", rat), false, "not for Rattata")
T.eq(F.usable("GRACIDEA", rat), false, "nor a flower")
T.eq(F.usable("POTION", rat), nil, "which is none of these items")
T.eq(F.note(rat, true), nil, "nothing to note")
T.eq(A.hasHidden(frog), false, "its own Ability")
T.eq((A.patch(frog)), true, "patched")
T.eq(A.hasHidden(frog), true, "the hidden one")
T.eq(A.hasBattleBond(frog), false, "which is not Battle Bond")
T.eq(A.giveBattleBond(rat), false, "never Rattata's")
T.eq(A.giveBattleBond(frog), true, "a prize Greninja's")
T.eq(A.hasBattleBond(frog), true, "is")
T.eq(A.giveBattleBond(frog), true, "asked twice, still")
T.eq(A.hasBattleBond(frog), true, "it has it")
T.eq(F.usable("ASHS_CAP", frog), false, "and the cap does no more")

-- ------- the HP boxes, for a mod that draws its own
local hud = X.battleHud
T.eq(hud.api, 1, "the boxes' words")
local types = hud.types(mine)
T.eq(types and table.concat(types, ","), "7,3", "Gengar's types by the badges' numbers")
T.eq(#(hud.types(foe) or {}), 1, "Snorlax has one")
T.eq(hud.chips(foe), nil, "no stage changed")
if FIVE then b.stages[foe][2] = 1 else foe.stages.attack, b.phase = 1, "choose" end
b.mode = FIVE and "commands" or b.mode
local chips = hud.chips(foe)
T.eq(chips and chips[1].text, "ATK 1.5x", "one that did")
T.eq(chips and chips[1].up, true, "up")
T.eq(hud.mark(mine), nil, "it has not changed")

-- ------- the field
local E = X.battle
T.eq(E.terrainOf(b), nil, "no terrain")
T.eq(E.startTerrain(b, "GRASSY", mine), "Grass grew to cover the battlefield!", "one is laid, and what to say")
T.eq(E.terrainOf(b), "GRASSY", "it is there")
T.eq(E.startTerrain(b, "GRASSY", mine), false, "not twice")
T.eq(E.startTerrain(b, "LAVA", mine), false, "nor one there is none of")
foe.hp = foe.maxHp - 60
local hp = foe.hp
H.turn(b, 2, 1)
T.eq(foe.hp - hp, math.floor(foe.maxHp / 16), "and it heals as our own does")
T.check(E.endTerrain(b), "gone")
T.eq(E.terrainOf(b), nil, "for good")
T.check(E.setHazard(b, 2, "stealthRock"), "rocks around the foe's")
T.eq(E.setHazard(b, 2, "stealthRock"), false, "once")
T.check(E.setHazard(b, 2, "toxicSpikes") and E.setHazard(b, 2, "toxicSpikes"), "poison twice")
T.eq(E.setHazard(b, 2, "toxicSpikes"), false, "no more")
T.check(E.setHazard(b, 1, "stickyWeb"), "a web around the player's")
T.eq(E.clearHazards(b, 2), true, "swept away")
T.eq(E.clearHazards(b, 2), false, "nothing left")
T.check(E.startAuroraVeil(b, 1), "a veil without hail")
T.eq(E.startAuroraVeil(b, 1), false, "one is enough")

-- ------- lists and words
T.eq(X.formLabel(X.slotOf("CHARIZARD_MEGA_X") or -1), nil, "a battle's form is in no list")
T.eq(X.formLabel(X.slotOf("VULPIX_ALOLA")), "ALOLAN", "a form's name")
T.eq(X.moveRule("HEX"), "HEX", "how a move works")
T.eq(X.moveRule(506), "HEX", "by its number here")
T.check(type(X.registerOwned()) == "number", "Register Owned's step")

-- ------- the look of one before it is there
local function look(id, pid, nature) return X.lookOf(X.slotOf(id), pid, nature) end
T.eq(look("VIVILLON", (2 + 20 * 3) * 65536), X.slotOf("VIVILLON_POLAR"), "lookOf: the Polar Pattern")
T.eq(look("VIVILLON", 0), X.slotOf("VIVILLON"), "the base")
T.eq(look("INDEEDEE", 1), X.slotOf("INDEEDEE_FEMALE"), "by gender")
T.eq(look("TOXTRICITY", 1, FIVE and 1 or nil), X.slotOf("TOXTRICITY_LOW_KEY"), "by nature")
if FIVE then T.eq(look("TOXTRICITY", 1, 3), X.slotOf("TOXTRICITY"), "Black's own, not the personality's") end
T.eq(X.lookOf(RATTATA, 5), RATTATA, "a Rattata is a Rattata")
T.eq(X.lookOf(RATTATA), RATTATA, "nor without a personality")
T.eq(X.lookOf("x", {}), "x", "nor from rubbish")

-- ------- nothing throws
local calls = 0
for _, group in ipairs({ X.gimmicks, X.forms, X.abilities, X.battleHud, X.battle, X.dynamax }) do
  for name, fn in pairs(group) do
    if type(fn) == "function" and name ~= "setTrainerPlanner" then
      for _, bad in ipairs({ false, 3, "x", {} }) do
        local ok, err = pcall(fn, bad, bad)
        calls = calls + 1
        if not ok then T.check(false, name .. " threw: " .. tostring(err)) end
      end
      T.check(pcall(fn), name .. " with nothing")
    end
  end
end
T.check(calls > 80, "asked with rubbish")
H.over(b, game)
H.close(game)
T.finish("national_dex_gen3 DS exports")
