-- Standalone: luajit mods/national_dex_gen3/tests/gen5_abilities_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The abilities the engine has nothing for on Black and White, in real battles: each one on both sides,
-- alone and two against two, and what each should do.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
H.boot(arg and arg[1] or "black")
local game = H.session(true)
local Rules, Gear = require("src.core.game5.battle.Rules"), require("src.core.game5.battle.Gear")
local hub = Rules.__ndxMoves
T.check(hub and hub.on and hub.on.abilities, "the layer runs")
local R = hub.on.abilities.R
local Records = require("src.world.game5.Records")
local function slotOf(id) return assert(Records.number(game, "species", id), id) end
local data = game.battle.data

local TACKLE, SPLASH, GROWL, QUICK, EARTHQUAKE, SURF, EMBER, THUNDERBOLT, TOXIC, PROTECT, SWORDS, BITE, STEALTH, SUNNY =
  33, 150, 45, 98, 89, 57, 52, 85, 92, 182, 14, 44, 446, 241
local SNORLAX, LAPRAS, RATICATE, PIDGEOT, MAGNETON = 143, 131, 20, 18, 82
local PLAIN = 17 -- Immunity

local function n(key) return type(key) == "number" and key or key and assert(R.number[key], key) or PLAIN end
local ATK, DEF, SPE, SPA = 2, 3, 4, 5
local function at(b, mon, i) return b.stages[mon][i] or 0 end
local function duel(mine, theirs, opts)
  for _, rows in ipairs({ mine, theirs }) do for _, row in ipairs(rows) do row.ability = n(row[4]) row.item = row.item or 0 end end
  return H.duel(game, mine, theirs, opts)
end
local function one(ability, move, theirs, back, opts)
  opts = opts or {}
  local b = duel({ { opts.mine or SNORLAX, 50, { move, SPLASH }, ability }, { RATICATE, 50, { TACKLE } } },
    { { opts.theirs or LAPRAS, 50, { back or SPLASH, SPLASH }, theirs }, { RATICATE, 50, { TACKLE } } }, opts)
  local start = table.concat(b.said, " | ")
  if opts.before then opts.before(b) end
  local text, fine = H.turn(b, 1, 1)
  T.check(fine, "the turn ends: " .. tostring(ability) .. " " .. tostring(theirs) .. " " .. text)
  return b, text, start
end
local function lost(ability, move, theirs, opts)
  local b = one(ability, move, theirs, SPLASH, opts)
  return b.foe.maxHp - b.foe.hp
end
local function near(a, b, what) T.check(math.abs(a - b) <= math.max(2, b * 0.05), what .. " (" .. a .. " for " .. b .. ")") end

-- ------- who has what
do
  local wrong
  for id, want in pairs({ TOXTRICITY = "PUNK_ROCK", GHOLDENGO = "GOOD_AS_GOLD", CHARCADET = "FLASH_FIRE", DHELMISE = "STEELWORKER",
      GOLISOPOD = "EMERGENCY_EXIT", CORVIKNIGHT = "PRESSURE" }) do
    local mon = data:mon(slotOf(id), 50, 20, nil, 0)
    if R.key[Gear.ability(game.battle, mon)] ~= want then wrong = id .. " " .. tostring(R.key[Gear.ability(game.battle, mon)]) end
  end
  T.eq(wrong, nil, "a newer species has its own ability")
  T.eq(Gear.ability(game.battle, data:mon(SNORLAX, 50, 20, nil, 0)), 17, "a cartridge one keeps its own")
  T.eq(data.text:get(182, R.number.TOUGH_CLAWS), "Tough Claws", "it has its name")
  T.eq(data.text:get(183, R.number.CONTRARY) ~= "", true, "and its description")
end

-- ------- every one of them
do
  local broken, count = {}, 0
  for number, key in pairs(R.key) do
    count = count + 1
    local function try(what, fn)
      local ok, ended = pcall(fn)
      if not ok or ended == false then broken[#broken + 1] = key .. " " .. what .. ": " .. tostring(ended) end
    end
    try("alone", function()
      local b = duel({ { SNORLAX, 60, { TACKLE, SURF, SWORDS, TOXIC }, number }, { RATICATE, 50, { TACKLE, BITE, QUICK, SURF } } },
        { { LAPRAS, 60, { BITE, EMBER, GROWL, THUNDERBOLT }, number }, { RATICATE, 50, { TACKLE, BITE, QUICK, SURF } } })
      for turn = 1, 4 do
        if b.result then break end
        local _, ended = H.turn(b, turn, turn)
        if not ended then return false end
      end
    end)
    try("two against two", function()
      local b = duel({ { SNORLAX, 60, { TACKLE, SURF, GROWL }, number }, { PIDGEOT, 60, { QUICK, EARTHQUAKE, TOXIC }, number }, { RATICATE, 50, { TACKLE, BITE, QUICK } } },
        { { LAPRAS, 60, { EMBER, SURF, SPLASH }, number }, { MAGNETON, 60, { THUNDERBOLT, GROWL, SPLASH }, number }, { RATICATE, 50, { TACKLE, BITE, QUICK } } }, { double = true })
      for turn = 1, 3 do
        if b.result then break end
        local _, ended = H.turn(b, { turn, turn }, { turn, turn })
        if not ended then return false end
      end
    end)
  end
  T.eq(table.concat(broken, "\n", 1, math.min(6, #broken)), "", ("each of the %d gets through its battles"):format(count))
end

-- ------- damage
do
  local plain = lost(nil, TACKLE)
  near(lost("TOUGH_CLAWS", TACKLE), plain * 1.3, "Tough Claws: 1.3x on contact")
  near(lost(nil, TACKLE, "FLUFFY"), plain / 2, "Fluffy: half on contact")
  near(lost(nil, TACKLE, "SHADOW_SHIELD"), plain / 2, "Shadow Shield: half at full HP")
  near(lost(nil, TACKLE, "FUR_COAT"), plain / 2, "Fur Coat: half of a physical hit")
  near(lost("STRONG_JAW", BITE), lost(nil, BITE) * 1.5, "Strong Jaw: a bite 1.5x")
  near(lost("SHEER_FORCE", BITE), lost(nil, BITE) * 1.3, "Sheer Force: 1.3x with an added effect")
  near(lost("PIXILATE", TACKLE), plain * 1.2 / 1.5, "Pixilate: Fairy, 1.2x, no STAB for Snorlax")
  near(lost("TRANSISTOR", THUNDERBOLT), lost(nil, THUNDERBOLT) * 1.3, "Transistor: Electric 1.3x")
  near(lost("NEUROFORCE", THUNDERBOLT), lost(nil, THUNDERBOLT) * 1.25, "Neuroforce: super effective 1.25x")
  near(lost("DARK_AURA", BITE, "AURA_BREAK"), lost(nil, BITE) * 3 / 4, "Aura Break turns Dark Aura round")
  near(lost("SWORD_OF_RUIN", 34), lost(nil, 34) * 4 / 3, "Sword of Ruin")
  near(lost("IRON_FIST", 8), lost(nil, 8) * 1.2, "Iron Fist, which the engine lacks")
  near(lost("TERAVOLT", TACKLE, "FUR_COAT"), plain, "Teravolt goes past it")
  near(lost("TERAVOLT", EARTHQUAKE, "LEVITATE"), lost(nil, EARTHQUAKE), "and past Levitate")
  near(lost(nil, TACKLE, "UNAWARE", { before = function(b) b.stages[b.hero][ATK] = 6 end }), plain, "Unaware doesn't see a raised stat")
  local b, text = one("PARENTAL_BOND", TACKLE)
  near(b.foe.maxHp - b.foe.hp, plain * 1.25, "Parental Bond hits again for a quarter")
  T.eq(lost(nil, EARTHQUAKE, "EELEVATE"), 0, "Eelevate floats")
  T.eq(lost(nil, EARTHQUAKE, "EARTH_EATER"), 0, "Earth Eater takes it in")
  b, text = one(nil, SURF, "WATER_ABSORB", SPLASH, { before = function(b) b.foe.hp = 50 end })
  T.eq(b.foe.hp, 50 + math.floor(b.foe.maxHp / 4), "Water Absorb heals: " .. text)
  T.check(not text:find("affect"), "and nothing else is said")
end

-- ------- stats
do
  local b, text = one(nil, GROWL, "CONTRARY")
  T.eq(at(b, b.foe, ATK), 1, "Contrary: Growl raises Attack")
  b = one(nil, GROWL, "DEFIANT")
  T.eq(at(b, b.foe, ATK), 1, "Defiant: down one, up two")
  b = one(nil, GROWL, "COMPETITIVE")
  T.eq(at(b, b.foe, SPA), 2, "Competitive")
  b = one(nil, GROWL, "MIRROR_ARMOR")
  T.eq(at(b, b.foe, ATK) .. "/" .. at(b, b.hero, ATK), "0/-1", "Mirror Armor sends it back")
  b = one(nil, GROWL, "FULL_METAL_BODY")
  T.eq(at(b, b.foe, ATK), 0, "Full Metal Body keeps it off")
  b = one(nil, SWORDS, "OPPORTUNIST")
  T.eq(at(b, b.foe, ATK), 2, "Opportunist copies a rise")
  b = one(nil, BITE, "JUSTIFIED")
  T.eq(at(b, b.foe, ATK), 1, "Justified")
  b = one(nil, TACKLE, "STAMINA")
  T.eq(at(b, b.foe, DEF), 1, "Stamina")
  b = one(nil, TACKLE, "WEAK_ARMOR")
  T.eq(at(b, b.foe, DEF) .. "/" .. at(b, b.foe, SPE), "-1/2", "Weak Armor")
  b = one(nil, TACKLE, "GOOEY")
  T.eq(at(b, b.hero, SPE), -1, "Gooey")
  local start
  b, text, start = one("INTREPID_SWORD", SPLASH)
  T.eq(at(b, b.hero, ATK), 1, "Intrepid Sword")
  T.check(start:find("Attack"), "as it comes out: " .. start)
  b = one("MOXIE", TACKLE, nil, SPLASH, { before = function(b) b.foe.hp = 1 end })
  T.eq(at(b, b.hero, ATK), 1, "Moxie after a knock-out")
  b = one("SPEED_BOOST", SPLASH)
  T.eq(at(b, b.hero, SPE), 1, "Speed Boost")
  b = one("MOODY", SPLASH)
  local up, down = 0, 0
  for i = 2, 8 do local by = at(b, b.hero, i) if by > 0 then up = up + by else down = down + by end end
  T.eq(up .. "/" .. down, "2/-1", "Moody")
  for key, want in pairs({ CONTRARY = 1, DEFIANT = 1, GUARD_DOG = 1, FULL_METAL_BODY = 0 }) do
    b = duel({ { SNORLAX, 50, { SPLASH }, 22 } }, { { LAPRAS, 50, { SPLASH }, key } })
    T.eq(at(b, b.foe, ATK), want, "Intimidate against " .. key)
  end
end

-- ------- kept off
do
  local b, text = one(nil, TOXIC, "GOOD_AS_GOLD")
  T.eq(b.foe.status, nil, "Good as Gold: " .. text)
  b, text = one(nil, TOXIC, "MAGIC_BOUNCE")
  T.eq(tostring(b.foe.status) .. "/" .. tostring(b.hero.status), "nil/nil", "Magic Bounce sends Toxic back to one that can't be poisoned")
  b, text = one("SCRAPPY", TOXIC, "MAGIC_BOUNCE")
  T.eq(tostring(b.foe.status) .. "/" .. tostring(b.hero.status), "nil/6", "and to one that can: " .. text)
  b = one(nil, STEALTH, "MAGIC_BOUNCE")
  T.eq(tostring(b.sides[2].rocks) .. "/" .. tostring(b.sides[1].rocks), "nil/1", "and what lands on the ground")
  b, text = one(nil, TOXIC, "PURIFYING_SALT")
  T.eq(b.foe.status, nil, "Purifying Salt: " .. text)
  b = one("CORROSION", TOXIC, nil, SPLASH, { theirs = MAGNETON, before = function(b) b.foe.ability = 5 end })
  T.eq(b.foe.status, 6, "Corrosion poisons Steel")
  T.eq(b.stages[b.foe].ndxTypes, nil, "which stays Steel")
  T.eq(lost(nil, QUICK, "QUEENLY_MAJESTY"), 0, "Queenly Majesty stops Quick Attack")
  T.check(lost(nil, TACKLE, "QUEENLY_MAJESTY") > 0, "not Tackle")
  T.eq(lost(nil, 247, "BULLETPROOF"), 0, "Bulletproof stops Shadow Ball")
  b = one(nil, 202, "SAP_SIPPER")
  T.eq(b.foe.hp .. "/" .. at(b, b.foe, ATK), b.foe.maxHp .. "/1", "Sap Sipper takes in Giga Drain")
  b = one("UNSEEN_FIST", TACKLE, nil, PROTECT)
  local whole = b.foe.maxHp - b.foe.hp
  T.check(whole > 0, "Unseen Fist through Protect")
  b = one("PIERCING_DRILL", TACKLE, nil, PROTECT)
  near(b.foe.maxHp - b.foe.hp, whole / 4, "Piercing Drill for a quarter")
  b = one("INFILTRATOR", TACKLE, nil, SPLASH, { before = function(b) b.stages[b.foe].substitute = 40 end })
  T.check(b.foe.hp < b.foe.maxHp and b.stages[b.foe].substitute == 40, "Infiltrator past a substitute")
  -- the middle roll of a hundred is 50: a chance of 30 fails there
  b = one(nil, TACKLE, "STATIC", SPLASH, { mine = LAPRAS, roll = function(low) return low end })
  T.eq(b.hero.status, 1, "Static, which the engine lacks")
end

-- ------- the field
do
  local b, text, start = one("GRASSY_SURGE", SPLASH)
  T.eq(b.ndxField.terrain and b.ndxField.terrain.kind, "GRASSY", "Grassy Surge: " .. start)
  b, text = one("PRIMORDIAL_SEA", SPLASH, nil, EMBER)
  T.check(b.weather == "rain" and text:find("fizzled out"), "Primordial Sea: Fire fizzles out: " .. text)
  T.eq(b.hero.hp, b.hero.maxHp, "and does nothing")
  b.hero.ability = PLAIN
  H.turn(b, 2, 2)
  T.eq(b.weather, nil, "it ends with its owner")
  b = one("DRIZZLE", SPLASH)
  for _ = 1, 6 do H.turn(b, 1, 1) end
  T.eq(b.weather, "rain", "Drizzle stays, as on the cartridge")
  b = one("DELTA_STREAM", SPLASH, nil, THUNDERBOLT, { mine = PIDGEOT })
  local halved = b.hero.maxHp - b.hero.hp
  local plain = one(nil, SPLASH, nil, THUNDERBOLT, { mine = PIDGEOT })
  near(halved, (plain.hero.maxHp - plain.hero.hp) / 2, "Delta Stream halves what is good against Flying")
  near(lost("NEUTRALIZING_GAS", TACKLE, "FUR_COAT"), lost(nil, TACKLE), "Neutralizing Gas takes Fur Coat away")
  b = one("PROTOSYNTHESIS", SPLASH, nil, SUNNY)
  T.eq(b.stages[b.hero].ndxBooster, ATK, "Protosynthesis in the sun")
end

-- ------- order and turns
do
  local function first(ability, move)
    local b = duel({ { SNORLAX, 50, { move }, ability } }, { { PIDGEOT, 50, { TACKLE } } })
    return tostring(H.turn(b, 1, 1):find("^Snorlax") ~= nil)
  end
  T.eq(first(nil, 71) .. first("TRIAGE", 71), "falsetrue", "Triage hurries a draining move")
  local b = one("REGENERATOR", SPLASH, nil, SPLASH, { before = function(b) b.hero.hp = 30 end })
  local mon = b.hero
  b:advance(3)
  H.rest(b)
  T.eq(b.hero ~= mon and mon.hp, 30 + math.floor(mon.maxHp / 3), "Regenerator heals a third on the way out")
  b = one(nil, TACKLE, "EMERGENCY_EXIT", SPLASH, { before = function(b) b.foe.hp = math.floor(b.foe.maxHp / 2) + 5 end })
  T.eq(b.foe.id, RATICATE, "Emergency Exit makes way")
  b = one("PROTEAN", EMBER)
  T.eq(b.stages[b.hero].ndxTypes and b.stages[b.hero].ndxTypes[1], 9, "Protean")
  b = duel({ { SNORLAX, 50, { TACKLE }, "PICKPOCKET" } }, { { LAPRAS, 50, { TACKLE }, item = 234 } })
  local text = H.turn(b, 1, 1)
  T.eq(tostring(b.hero.item) .. "/" .. tostring(b.foe.item), "234/nil", "Pickpocket: " .. text)
  mon = b.hero
  require("src.mods.Runtime").emit("battle.ended", { battle = b })
  T.eq(tostring(mon.item) .. "/" .. tostring(b.foe.item), "nil/234", "a trainer's item goes back after the battle")
  local stone
  for _, row in ipairs(dofile("mods/national_dex_gen3/data/gimmicks.lua").items) do if row.id == "BLASTOISINITE" then stone = row.index end end
  b = duel({ { SNORLAX, 50, { TACKLE }, "PICKPOCKET" } }, { { 9, 50, { TACKLE }, item = stone } })
  H.turn(b, 1, 1)
  T.eq((b.hero.item or 0) .. "/" .. tostring(b.foe.item), "0/" .. stone, "nobody takes a Mega Stone from its own Pokemon")
end

-- ------- Pickup: what the other one used up in this turn
do
  local b = duel({ { SNORLAX, 50, { SPLASH } } }, { { LAPRAS, 50, { SPLASH } } })
  b.stages[b.hero].ndxAbility = 53
  b.hero.item, b.foe.item = nil, 155 -- an Oran Berry
  b.foe.hp = math.floor(b.foe.maxHp / 2)
  local text = H.turn(b, 1, 1)
  T.check(text:find("found one Oran Berry", 1, true), "Pickup finds the Berry: " .. text)
  T.eq(b.hero.item, 155, "and holds it")
  T.check(not H.turn(b, 1, 1):find("found one", 1, true), "once")
end

-- ------- two against two
do
  local function pair(mine, second, move, aims, theirs)
    local b = duel({ { SNORLAX, 50, { move, SPLASH }, mine }, { PIDGEOT, 50, { SPLASH, TACKLE }, second }, { RATICATE, 50, { TACKLE } } },
      { { LAPRAS, 50, { SPLASH, SWORDS }, theirs }, { MAGNETON, 50, { SPLASH, TACKLE } }, { RATICATE, 50, { TACKLE } } }, { double = true })
    local text, fine = H.turn(b, { 1, 1 }, { 1, 1 }, aims)
    T.check(fine, "the turn ends")
    return b, text
  end
  local function hurt(b) return b.enemies[1].maxHp - b.enemies[1].hp + b.enemies[2].maxHp - b.enemies[2].hp end
  near(hurt((pair(nil, "POWER_SPOT", TACKLE))), hurt((pair(nil, nil, TACKLE))) * 1.3, "Power Spot helps its partner")
  local b, text = pair(nil, "DANCER", SWORDS)
  T.eq(at(b, b.allies[2], ATK), 2, "Dancer dances along: " .. text)
  b, text = pair(nil, nil, SURF, nil, "STORM_DRAIN")
  T.check(b.enemies[1].hp == b.enemies[1].maxHp and b.enemies[2].hp < b.enemies[2].maxHp, "one of two takes the water in, the other is hit: " .. text)
end

H.close(game)
T.eq(hub.on, nil, "over with the session")
do
  local plain = H.session(false)
  local b = H.duel(plain, { { SNORLAX, 50, { TACKLE } } }, { { LAPRAS, 50, { SPLASH } } })
  T.check(select(2, H.turn(b, 1, 1)), "a battle without the mod goes on as ever")
end
T.finish("national_dex_gen3 Gen 5 abilities")
