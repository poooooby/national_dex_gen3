-- Standalone: luajit mods/national_dex_gen3/tests/gen4_abilities_test.lua [heartgold|soulsilver]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The abilities newer than the cartridge on HeartGold / SoulSilver, in real battles: each one on both
-- sides, alone and in a double battle, and what each should do.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen4.lua")
H.boot(arg and arg[1] or "heartgold")
local game = H.session(true)
local cart = game.cart
local Rules = require("src.core.game4.battle.Rules")
local hub = require("src.core.game4.battle.Abilities").__ndxAbilities
T.check(hub and hub.on, "the layer runs")
local R = hub.on.R
local slotOf = function(id) return require("src.mods.gen4.Ids").of(cart):id("species", id) end

local TACKLE, SPLASH, GROWL, QUICK, EARTHQUAKE, SURF, EMBER, THUNDERBOLT, TOXIC, PROTECT, SWORDS, BITE, DRAGON_CLAW, STEALTH =
  33, 150, 45, 98, 89, 57, 52, 85, 92, 182, 14, 44, 337, 446
local SNORLAX, LAPRAS, RATICATE, PIDGEOT, MAGNETON, GEODUDE, MACHAMP = 143, 131, 20, 18, 82, 74, 68

local function put(mon, key) if key then mon.ability = assert(R.number[key], key) end return mon end
-- mine and theirs: { species, level, moves, ability }
local function duel(mine, theirs, opts)
  local b = H.duel(cart, mine, theirs, opts)
  if opts and opts.double then
    for i = 1, 2 do put(b.allies[i], mine[i][4]) put(b.foes[i], theirs[i][4]) end
  else put(b.ally, mine[1][4]) put(b.foe, theirs[1][4]) end
  -- what a new ability does on coming out comes with the next action
  return b
end
local function one(mineAbility, move, theirAbility, theirMove, opts)
  local b = duel({ { opts and opts.mine or SNORLAX, 50, { move, SPLASH }, mineAbility }, { RATICATE, 50, { TACKLE } } },
    { { opts and opts.theirs or LAPRAS, 50, { theirMove or SPLASH, SPLASH }, theirAbility }, { RATICATE, 50, { TACKLE } } }, opts)
  if opts and opts.before then opts.before(b) end
  local text = H.turn(b, 1, 1)
  return b, text
end
local function lost(ability, move, theirs, opts)
  local b = one(ability, move, theirs, SPLASH, opts)
  return b.foe.maxHp - b.foe.hp
end
local function near(a, b, what) T.check(math.abs(a - b) <= math.max(2, b * 0.05), what .. " (" .. a .. " for " .. b .. ")") end

-- ------- who has what
do
  local wrong
  for dex, want in pairs({ TOXTRICITY = "PUNK_ROCK", CHIMECHO = nil, CORVIKNIGHT = "PRESSURE", GOLISOPOD = "EMERGENCY_EXIT",
      TINKATON = "MOLD_BREAKER", GHOLDENGO = "GOOD_AS_GOLD", CHARCADET = "FLASH_FIRE", DHELMISE = "STEELWORKER" }) do
    local mon = Rules.mon(cart, slotOf(dex), 50, nil, { TACKLE }, 20)
    if R.key[mon.ability] ~= want then wrong = dex .. " " .. tostring(R.key[mon.ability]) end
  end
  T.eq(wrong, nil, "a newer species has its own ability")
  T.eq(Rules.mon(cart, SNORLAX, 50, nil, { TACKLE }, 20).ability, 17, "a cartridge one keeps its own")
  local Data = require("src.core.game4.battle.Data")
  T.eq(Data.message(cart, 720, R.number.TOUGH_CLAWS), "Tough Claws", "it has its name")
  T.eq(Data.message(cart, 722, R.number.CONTRARY), "Stat changes are reversed.", "and its description")
end

-- ------- every one of them
do
  local broken, count = {}, 0
  for n, key in pairs(R.key) do
    if n > 123 then
      count = count + 1
      local function try(what, fn)
        local ok, ended = pcall(fn)
        if not ok or ended == false then broken[#broken + 1] = key .. " " .. what .. ": " .. tostring(ended) end
      end
      try("alone", function()
        local b = duel({ { SNORLAX, 60, { TACKLE, SURF, SWORDS, TOXIC }, key }, { RATICATE, 50, { TACKLE } } },
          { { LAPRAS, 60, { BITE, EMBER, GROWL, THUNDERBOLT }, key }, { RATICATE, 50, { TACKLE } } })
        for turn = 1, 4 do
          if b.phase ~= "choose" then break end
          local _, ended = H.turn(b, turn, turn)
          if not ended then return false end
        end
      end)
      try("two against two", function()
        local b = duel({ { SNORLAX, 60, { TACKLE, SURF, GROWL }, key }, { PIDGEOT, 60, { QUICK, EARTHQUAKE, TOXIC }, key }, { RATICATE, 50, { TACKLE, BITE, QUICK } } },
          { { LAPRAS, 60, { EMBER, SURF, SPLASH }, key }, { MAGNETON, 60, { THUNDERBOLT, GROWL, SPLASH }, key }, { RATICATE, 50, { TACKLE, BITE, QUICK } } }, { double = true })
        for turn = 1, 3 do
          if b.phase ~= "choose" then break end
          local _, ended = H.both(b, { turn, turn }, { turn, turn })
          if not ended then return false end
        end
      end)
    end
  end
  T.eq(table.concat(broken, "\n", 1, math.min(6, #broken)), "", ("each of the %d gets through its battles"):format(count))
end

-- ------- damage
do
  local plain = lost(nil, TACKLE)
  near(lost("TOUGH_CLAWS", TACKLE), plain * 1.3, "Tough Claws: 1.3x on contact")
  near(lost(nil, TACKLE, "FLUFFY"), plain / 2, "Fluffy: half on contact")
  near(lost(nil, TACKLE, "MULTISCALE"), plain / 2, "Multiscale: half at full HP")
  near(lost(nil, TACKLE, "FUR_COAT"), plain / 2, "Fur Coat: half of a physical hit")
  near(lost("STRONG_JAW", BITE), lost(nil, BITE) * 1.5, "Strong Jaw: a bite 1.5x")
  near(lost("SHEER_FORCE", BITE), lost(nil, BITE) * 1.3, "Sheer Force: 1.3x with an added effect")
  near(lost("PIXILATE", TACKLE), plain * 1.2 / 1.5, "Pixilate: Fairy, 1.2x, no STAB for Snorlax")
  near(lost("TRANSISTOR", THUNDERBOLT), lost(nil, THUNDERBOLT) * 1.3, "Transistor: Electric 1.3x")
  near(lost("NEUROFORCE", THUNDERBOLT), lost(nil, THUNDERBOLT) * 1.25, "Neuroforce: super effective 1.25x")
  near(lost("DARK_AURA", BITE), lost(nil, BITE) * 4 / 3, "Dark Aura")
  near(lost("DARK_AURA", BITE, "AURA_BREAK"), lost(nil, BITE) * 3 / 4, "Aura Break turns it round")
  near(lost("SWORD_OF_RUIN", 34), lost(nil, 34) * 4 / 3, "Sword of Ruin")
  near(lost("TERAVOLT", TACKLE, "FUR_COAT"), plain, "Teravolt goes past it")
  near(lost("TERAVOLT", EARTHQUAKE, nil, { theirs = 200, before = function(b) b.foe.ability = 26 end }),
    lost(nil, EARTHQUAKE, nil, { theirs = 200, before = function(b) b.foe.ability = 15 end }), "and past the cartridge's Levitate")
  local b, text = one("PARENTAL_BOND", TACKLE)
  near(b.foe.maxHp - b.foe.hp, plain * 1.25, "Parental Bond hits again for a quarter")
  T.check(text:find("2 time"), "and says so")
  T.eq(lost(nil, EARTHQUAKE, "EELEVATE"), 0, "Eelevate floats")
  T.eq(lost(nil, EARTHQUAKE, "EARTH_EATER"), 0, "Earth Eater takes it in")
end

-- ------- stats
do
  local b, text = one(nil, GROWL, "CONTRARY")
  T.eq(b.foe.stages.attack, 1, "Contrary: Growl raises Attack")
  T.check(text:find("rose"), "and the line says so: " .. text)
  b = one(nil, GROWL, "DEFIANT")
  T.eq(b.foe.stages.attack, 1, "Defiant: down one, up two")
  b = one(nil, GROWL, "MIRROR_ARMOR")
  T.eq((b.foe.stages.attack or 0) .. "/" .. (b.ally.stages.attack or 0), "0/-1", "Mirror Armor sends it back")
  b = one(nil, GROWL, "FULL_METAL_BODY")
  T.eq(b.foe.stages.attack or 0, 0, "Full Metal Body keeps it off")
  b = one("CONTRARY", SWORDS)
  T.eq(b.ally.stages.attack, -2, "Contrary turns its own round too")
  b = one(nil, SWORDS, "OPPORTUNIST")
  T.eq(b.foe.stages.attack, 2, "Opportunist copies a rise")
  b = one(nil, BITE, "JUSTIFIED")
  T.eq(b.foe.stages.attack, 1, "Justified")
  b = one(nil, TACKLE, "STAMINA")
  T.eq(b.foe.stages.defense, 1, "Stamina")
  b = one(nil, TACKLE, "WEAK_ARMOR")
  T.eq(b.foe.stages.defense .. "/" .. b.foe.stages.speed, "-1/2", "Weak Armor")
  b = one(nil, TACKLE, "GOOEY")
  T.eq(b.ally.stages.speed, -1, "Gooey")
  b = one("INTREPID_SWORD", SPLASH)
  T.eq(b.ally.stages.attack, 1, "Intrepid Sword")
  H.turn(b, 1, 1)
  T.eq(b.ally.stages.attack, 1, "once")
  b = one("MOXIE", TACKLE, nil, SPLASH, { before = function(b) b.foe.hp = 1 end })
  T.eq(b.ally.stages.attack, 1, "Moxie after a knock-out")
  b = one("MOODY", SPLASH)
  local up, down = 0, 0
  for _, by in pairs(b.ally.stages) do if by > 0 then up = up + by elseif by < 0 then down = down + by end end
  T.eq(up .. "/" .. down, "2/-1", "Moody")
  -- the cartridge's Intimidate, on those that turn it round
  for key, want in pairs({ CONTRARY = 1, DEFIANT = 1, GUARD_DOG = 1, FULL_METAL_BODY = 0 }) do
    b = duel({ { SNORLAX, 50, { SPLASH } } }, { { LAPRAS, 50, { SPLASH }, key } })
    b.ally.ability = 22
    b.ally.volatile.known = nil
    H.turn(b, 1, 1)
    T.eq(b.foe.stages.attack or 0, want, "Intimidate against " .. key)
  end
end

-- ------- kept off
do
  local b = one(nil, TOXIC, "GOOD_AS_GOLD")
  T.eq(b.foe.status, nil, "Good as Gold")
  b = one(nil, TOXIC, "MAGIC_BOUNCE")
  T.eq(tostring(b.foe.status) .. "/" .. tostring(b.ally.status), "nil/toxic", "Magic Bounce sends Toxic back")
  b = one(nil, STEALTH, "MAGIC_BOUNCE")
  T.eq((b.sides[2].state.stealthRock or 0) .. "/" .. (b.sides[1].state.stealthRock or 0), "0/1", "and what lands on the ground")
  b = one(nil, TOXIC, "PURIFYING_SALT")
  T.eq(b.foe.status, nil, "Purifying Salt")
  b = one("CORROSION", TOXIC, nil, SPLASH, { theirs = MAGNETON })
  T.eq(b.foe.status, "toxic", "Corrosion poisons Steel")
  T.eq(lost(nil, QUICK, "QUEENLY_MAJESTY"), 0, "Queenly Majesty stops Quick Attack")
  T.check(lost(nil, TACKLE, "QUEENLY_MAJESTY") > 0, "not Tackle")
  T.eq(lost(nil, 247, "BULLETPROOF"), 0, "Bulletproof stops Shadow Ball")
  b = one(nil, 202, "SAP_SIPPER")
  T.eq(b.foe.hp .. "/" .. (b.foe.stages.attack or 0), b.foe.maxHp .. "/1", "Sap Sipper takes in Giga Drain")
  b = one("UNSEEN_FIST", TACKLE, nil, PROTECT)
  T.check(b.foe.hp < b.foe.maxHp, "Unseen Fist through Protect")
  local whole = b.foe.maxHp - b.foe.hp
  b = one("PIERCING_DRILL", TACKLE, nil, PROTECT)
  near(b.foe.maxHp - b.foe.hp, whole / 4, "Piercing Drill for a quarter")
  b = one("INFILTRATOR", TACKLE, nil, SPLASH, { before = function(b) b.foe.volatile.substitute = 40 end })
  T.check(b.foe.hp < b.foe.maxHp and b.foe.volatile.substitute == 40, "Infiltrator past a substitute")
end

-- ------- the field
do
  local b, text = one("GRASSY_SURGE", SPLASH)
  T.eq(b.field.ndxTerrain and b.field.ndxTerrain.kind, "GRASSY", "Grassy Surge")
  b, text = one("PRIMORDIAL_SEA", SPLASH, nil, EMBER)
  T.eq(b.weather, "rain", "Primordial Sea")
  text = H.turn(b, 2, 1)
  T.check(text:find("fizzled out"), "Fire fizzles out: " .. text)
  T.eq(b.ally.hp, b.ally.maxHp, "and does nothing")
  b.ally.ability = 17
  H.turn(b, 2, 1)
  T.eq(b.weather, nil, "it ends with its owner")
  b = one("DELTA_STREAM", SPLASH, nil, THUNDERBOLT, { mine = PIDGEOT })
  local first = b.ally.maxHp - b.ally.hp
  H.turn(b, 1, 1)
  local plain = one(nil, SPLASH, nil, THUNDERBOLT, { mine = PIDGEOT })
  T.check(b.ally.maxHp - b.ally.hp - first <= (plain.ally.maxHp - plain.ally.hp) * 0.55, "Delta Stream halves what is good against Flying")
  b = one("NEUTRALIZING_GAS", TACKLE, "FUR_COAT")
  near(b.foe.maxHp - b.foe.hp, lost(nil, TACKLE), "Neutralizing Gas takes Fur Coat away")
  b = one("PROTOSYNTHESIS", SPLASH, nil, 241)
  T.eq(b.ally.volatile.ndxBooster, "attack", "Protosynthesis in the sun")
end

-- ------- order and turns
do
  local function first(ability, move, mine)
    local b = duel({ { mine or SNORLAX, 50, { move }, ability } }, { { PIDGEOT, 50, { TACKLE } } })
    local text = H.turn(b, 1, 1)
    return text:find("^SNORLAX") ~= nil, text
  end
  T.eq(tostring(first(nil, GROWL)) .. tostring(first("PRANKSTER", GROWL)), "falsetrue", "Prankster hurries a status move")
  T.eq(tostring(first(nil, 71)) .. tostring(first("TRIAGE", 71)), "falsetrue", "Triage a draining one")
  local b = one("REGENERATOR", SPLASH, nil, SPLASH, { before = function(b) b.ally.hp = 30 end })
  local mon, max = b.player.party[1], b.ally.maxHp
  b:switch(2)
  H.rest(b)
  T.eq(mon.hp, 30 + math.floor(max / 3), "Regenerator heals a third on the way out")
  b = one(nil, TACKLE, "EMERGENCY_EXIT", SPLASH, { before = function(b) b.foe.hp = math.floor(b.foe.maxHp / 2) + 5 end })
  T.eq(b.foe.species, RATICATE, "Emergency Exit makes way")
  b = one("PROTEAN", EMBER)
  T.eq(b.ally.primary, 10, "Protean")
  b = one("IMPOSTER", SPLASH)
  T.eq(b.ally.species, LAPRAS, "Imposter")
end

-- ------- two against two
do
  local function pair(mine, partner, move, aims, theirs)
    local b = duel({ { SNORLAX, 50, { move, SPLASH }, mine }, { PIDGEOT, 50, { SPLASH, TACKLE }, partner }, { RATICATE, 50, { TACKLE } } },
      { { LAPRAS, 50, { SPLASH, 14 }, theirs }, { MAGNETON, 50, { SPLASH, TACKLE } }, { RATICATE, 50, { TACKLE } } }, { double = true })
    local text = H.both(b, { 1, 1 }, { 1, 1 }, aims)
    return b, text
  end
  local function hurt(b) return b.foes[1].maxHp - b.foes[1].hp end
  local plain = hurt((pair(nil, nil, TACKLE)))
  near(hurt((pair(nil, "POWER_SPOT", TACKLE))), plain * 1.3, "Power Spot helps its partner")
  local b, text = pair(nil, "DANCER", SWORDS)
  T.eq(b.allies[2].stages.attack, 2, "Dancer dances along: " .. text)
  b = pair(nil, "HOSPITALITY", SPLASH)
  T.check(b.phase == "choose", "Hospitality with nothing to heal")
  b = pair("TELEPATHY", nil, SPLASH)
  T.check(b.phase == "choose", "Telepathy")
end

H.close(game)
T.eq(hub.on, nil, "over with the session")
do
  local plain = H.session(false)
  local b = H.duel(plain.cart, { { SNORLAX, 50, { TACKLE } } }, { { LAPRAS, 50, { SPLASH } } })
  T.check(select(2, H.turn(b, 1, 1)), "a battle without the mod goes on as ever")
end
T.finish("national_dex_gen3 Gen 4 abilities")
