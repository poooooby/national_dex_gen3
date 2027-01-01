-- Standalone: luajit mods/national_dex_gen3/tests/gen12_own_rules_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
-- Today's rules of the newer moves and abilities on Gen 1 / Gen 2: src/gen12/mech/own.lua (Bounce, Freeze
-- Shock, Sky Drop, Roost, the binding moves, Telekinesis, Embargo, Population Bomb, Gravity, the weather's
-- accuracy), what stops, copies or sends back a move (volatile.lua, abilities_more.lua), and the abilities
-- that act on one move or one turn.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

local function suite(version)
  local sim = H.sim(version)
  local core, data = sim.mech.core, sim.data
  local V = version .. ": "
  local function check(ok, text) T.check(ok and true or false, V .. text) end
  local function near(got, want, text)
    T.check(math.abs((got or -99) - want) < 0.01, V .. text .. " (" .. tostring(got) .. ", want " .. want .. ")")
  end
  -- a battle that stands a few hits, with the abilities given (none: one that does nothing here)
  local function fight(mine, foe, o)
    o = o or {}
    o.mine, o.foe, o.level, o.foeLevel = o.mine or "SNORLAX", o.foe or "SNORLAX", o.level or 30, o.foeLevel or 50
    local w = sim.fresh(o)
    w.A:vol(w.battler("player")).ability = mine or "HONEYGATHER"
    w.A:vol(w.battler("enemy")).ability = foe or "HONEYGATHER"
    w.me, w.foe = w.battler("player"), w.battler("enemy")
    return w
  end
  local function said(w, text)
    for _, line in ipairs(w.texts()) do if tostring(line):gsub("%s+", " "):find(text, 1, true) then return true end end
    return false
  end
  local function hit(w, side) return w.hp(side or "enemy") < w.maxHp(side or "enemy") end
  local function ability(w, side) return core.rawAbility(w.A, w.battler(side)) end
  local function scale(w, id, from)
    local u, t = w.battler(from or "player"), w.battler(from == "enemy" and "player" or "enemy")
    return core:fold("accuracyScale", 1, w.A, u, t, w.A:moveDef(id))
  end
  local function sure(w, id) return core:ask("accuracy", w.A, w.me, w.foe, w.A:moveDef(id)) end
  local function mult(w, id, info)
    return core:fold("damageMult", 1, w.A, w.me, w.foe, w.A:moveDef(id), info or { typeMult = 10 })
  end

  -- a two-turn move's second turn (Red goes by the very move it began)
  local function again(w, id)
    w.nextTurn()
    if sim.gen == 1 then w.battle:performMove(w.me, w.foe, w.me.charging, false) else w.use(id) end
  end

  -- ---------------------------------------------------------------- two turns
  for id, line in pairs({ BOUNCE = "sprang up", FREEZE_SHOCK = "freezing light", ICE_BURN = "freezing air" }) do
    local w = fight(nil, nil, { foe = "MACHOP", foeLevel = 90 })
    w.use(id)
    check(not hit(w) and said(w, line), id .. " takes a turn first")
    check(w.A:charging(w.me) == id, id .. " is under way")
    again(w, id)
    check(hit(w), id .. " then hits")
    check(w.status("enemy") == (id == "ICE_BURN" and "BRN" or "PAR"), id .. " brings its status")
  end
  local w = fight(nil, nil, { foe = "MACHOP" })
  w.use("SKY_DROP")
  check(not hit(w) and said(w, "into the sky"), "Sky Drop takes its target up")
  w.use("TACKLE", "enemy")
  check(not hit(w, "player") and said(w, "won't let"), "the target of a Sky Drop can't move")
  check(core:ask("trapped", w.A, w.foe), "nor leave")
  again(w, "SKY_DROP")
  check(hit(w), "Sky Drop lands on it")
  w = fight(nil, nil, { foe = "PIDGEY" })
  w.use("SKY_DROP"); again(w, "SKY_DROP")
  check(not hit(w) and said(w, "doesn't affect"), "a Flying type comes to no harm")
  w = fight()
  w.use("SKY_DROP")
  check(w.A:charging(w.me) == nil, "nothing of 200 kg is taken up")

  -- ---------------------------------------------------------------- Roost
  w = fight(nil, nil, { mine = "PIDGEOT", level = 50 })
  check(not core.grounded(w.A, w.me), "a Flying type is off the ground")
  w.mon("player").hp = 10
  w.use("ROOST")
  check(w.hp("player") >= math.floor(w.maxHp("player") / 2), "Roost heals half")
  check(core.grounded(w.A, w.me), "and sits on the ground for the turn")
  w.nextTurn()
  check(not core.grounded(w.A, w.me), "and not after it")

  -- ---------------------------------------------------------------- binding
  w = fight(nil, nil, { foe = "RATTATA", foeLevel = 60, level = 40 })
  w.use("SAND_TOMB")
  check(said(w, "was trapped by"), "Sand Tomb traps")
  check(core:ask("trapped", w.A, w.foe), "the target can't leave")
  local hp = w.hp("enemy")
  w.use("TACKLE", "enemy")
  check(w.hp("player") < w.maxHp("player"), "but it can still act")
  w.endTurn()
  T.eq(hp - w.hp("enemy"), math.floor(w.maxHp("enemy") / 8), V .. "an eighth of its HP a turn")
  for _ = 1, 5 do w.nextTurn(); w.endTurn() end
  check(w.A:vol(w.foe).bound == nil, "it is free after 4 or 5 turns")
  local lost = hp - w.hp("enemy")
  local eighth = math.floor(w.maxHp("enemy") / 8)
  check(lost == 4 * eighth or lost == 5 * eighth, "4 or 5 eighths in all (" .. lost / eighth .. ")")

  -- ---------------------------------------------------------------- Gravity, Telekinesis, Levitate
  w = fight("LEVITATE", "LEVITATE")
  check(core:ask("immune", w.A, w.me, w.foe, w.A:moveDef("EARTHQUAKE")), "Levitate avoids Ground moves")
  check(not core:ask("immune", w.A, w.me, w.foe, w.A:moveDef("THOUSAND_ARROWS")), "but not Thousand Arrows")
  w.use("SMACK_DOWN")
  check(said(w, "fell straight down") and core.grounded(w.A, w.foe), "Smack Down brings a Levitate down")
  check(not core:ask("immune", w.A, w.me, w.foe, w.A:moveDef("EARTHQUAKE")), "and Ground moves reach it")
  w = fight(nil, "LEVITATE")
  w.use("GRAVITY")
  check(not core:ask("immune", w.A, w.me, w.foe, w.A:moveDef("EARTHQUAKE")), "under Gravity Ground moves reach Levitate")
  near(scale(w, "TACKLE"), 5 / 3, "Gravity makes moves likelier to hit")
  w.use("GRAVITY")
  check(w.A:field().gravity ~= nil, "a second Gravity fails, it doesn't end the first")
  for _, id in ipairs({ "FLY", "BOUNCE", "HI_JUMP_KICK", "SPLASH", "MAGNET_RISE", "TELEKINESIS" }) do
    w = fight()
    w.A:field().gravity = 5
    w.use(id)
    check(said(w, "because of gravity"), "Gravity forbids " .. id)
  end
  w = fight()
  w.use("TELEKINESIS")
  check(said(w, "hurled into the air") and not core.grounded(w.A, w.foe), "Telekinesis lifts the target")
  check(sure(w, "THUNDER") == true and sure(w, "FISSURE") == nil, "moves always hit it, one-hit KOs apart")
  check(core:ask("immune", w.A, w.me, w.foe, w.A:moveDef("EARTHQUAKE")), "Ground moves don't")
  for _ = 1, 3 do w.endTurn(); w.nextTurn() end
  check(core.grounded(w.A, w.foe), "it is over after three turns")
  w = fight()
  w.use("EMBARGO")
  check(w.A:vol(w.foe).embargo ~= nil, "Embargo holds")
  for _ = 1, 5 do w.endTurn(); w.nextTurn() end
  check(w.A:vol(w.foe).embargo == nil, "for five turns")

  -- ---------------------------------------------------------------- accuracy
  w = fight()
  w.use("RAIN_DANCE")
  check(sure(w, "HURRICANE") == true and sure(w, "TACKLE") == nil, "Hurricane never misses in the rain")
  w = fight()
  w.use("SUNNY_DAY")
  near(scale(w, "HURRICANE"), 50 / 70, "Hurricane hits half the time in the sun")
  near(scale(w, "TACKLE"), 1, "Tackle as ever")
  near(scale(fight(nil, "WONDERSKIN"), "POISONPOWDER"), 50 / (data.moves.POISONPOWDER.accuracy or 75),
    "Wonder Skin: a status move hits half the time")
  w = fight(nil, "TANGLEDFEET")
  near(scale(w, "TACKLE"), 1, "Tangled Feet waits for confusion")
  w.A:confuse(w.foe, { from = w.me })
  near(scale(w, "TACKLE"), 0.5, "then halves accuracy")
  w = fight(nil, "SANDVEIL")
  w.A:field().weather = nil
  w.A:setWeather("sand", 5, "")
  near(scale(w, "TACKLE"), 0.8, "Sand Veil in a sandstorm")
  for _, id in ipairs({ "CHIP_AWAY", "SACRED_SWORD", "DARKEST_LARIAT" }) do
    check(core:ask("ignoreEvasion", fight().A, w.me, w.foe, w.A:moveDef(id)), id .. " takes no notice of evasion")
  end
  -- (the roll itself, just under what the target's evasion would leave)
  w = fight("HONEYGATHER", nil, { roll = "high" })
  w.A:setStage(w.foe, "evasion", 6)
  w.use("TACKLE")
  check(not hit(w), "evasion at its highest: Tackle misses")
  T.eq(w.A:stage(w.foe, "evasion"), 6, V .. "the evasion stays")

  -- ---------------------------------------------------------------- screens, Present, several strikes
  w = fight(nil, nil, { foe = "MACHOP", foeLevel = 90 })
  w.use("REFLECT", "enemy")
  local function reflect()
    if sim.gen == 1 then return w.foe.reflect and true or false end
    local s = w.battle.screens and w.battle.screens.enemy
    return s ~= nil and (s.reflect or 0) > 0
  end
  check(reflect(), "Reflect is up")
  w.A:vol(w.me).missNext = true
  local list = core.hooks.accuracy
  table.insert(list, 1, function(A, u) if A:vol(u).missNext then return false end end)
  w.use("BRICK_BREAK")
  check(reflect(), "a Brick Break that misses leaves the screen")
  w.A:vol(w.me).missNext = nil
  w.use("BRICK_BREAK")
  check(not reflect() and hit(w), "one that hits breaks it")
  table.remove(list, 1)
  for id, n in pairs({ DRAGON_DARTS = 2, TRIPLE_DIVE = 3, TACHYON_CUTTER = 2 }) do
    w = fight()
    w.use(id)
    check(said(w, n .. " time"), id .. " strikes " .. n .. " times")
  end
  w = fight(nil, nil, { foeLevel = 90 })
  w.use("POPULATION_BOMB")
  check(said(w, "10 times"), "Population Bomb strikes up to ten times")

  -- ---------------------------------------------------------------- what holds a Pokemon to its moves
  w = fight()
  w.A:field().turn = w.A:turn()
  w.use("TAUNT")
  T.eq(w.A:vol(w.foe).taunt - w.A:turn(), 3, V .. "Taunt: three turns")
  w = fight()
  w.use("TACKLE", "enemy"); w.use("TAUNT")
  T.eq(w.A:vol(w.foe).taunt - w.A:turn(), 4, V .. "a turn more when the target has moved already")
  w = fight()
  w.use("UPROAR")
  hp = w.hp("enemy")
  w.nextTurn(); w.use("TACKLE")
  check(w.A:vol(w.me).lastMove == "UPROAR" and w.hp("enemy") < hp, "an Uproar goes on")
  w.nextTurn(); w.nextTurn(); w.use("TACKLE")
  check(w.A:vol(w.me).lastMove == "TACKLE", "for three turns")
  w = fight()
  w.use("STOCKPILE"); w.use("STOCKPILE")
  T.eq(w.stage("player", "defense"), 2, V .. "Stockpile twice: Defense +2")
  w.A:setStage(w.me, "defense", 6)
  w.use("STOCKPILE")
  w.mon("player").hp = 5
  w.use("SWALLOW")
  T.eq(w.stage("player", "defense"), 4, V .. "Swallow takes back only what Stockpile gave")

  -- ---------------------------------------------------------------- sent back, soaked up
  w = fight(nil, "MAGICBOUNCE")
  w.use("SPIKES")
  local mine = w.A:side(w.me)
  check(said(w, "bounced") and ((mine.hazards and mine.hazards.spikes) or (w.battle.spikes and w.battle.spikes.player)),
    "Magic Bounce sends Spikes back")
  w = fight(nil, "MAGICBOUNCE")
  w.use("WILL_O_WISP")
  check(w.status("enemy") == nil and w.status("player") == "BRN", "and Will-O-Wisp")
  w = fight(nil, "MAGICBOUNCE")
  w.use("PSYCH_UP")
  check(not said(w, "bounced"), "but not Psych Up")
  w = fight()
  w.use("MAGIC_COAT", "enemy"); w.use("STEALTH_ROCK")
  mine = w.A:side(w.me)
  check(mine.hazards and mine.hazards.rocks, "Magic Coat sends Stealth Rock back")
  w = fight()
  w.use("SNATCH", "enemy"); w.use("SWORDS_DANCE")
  check(w.stage("enemy", "attack") == 2 and w.stage("player", "attack") == 0, "Snatch takes Swords Dance")
  w = fight()
  w.use("SNATCH", "enemy"); w.use("RAIN_DANCE")
  check(w.A:weather() == "rain" and not said(w, "snatched"), "but not Rain Dance")
  w = fight(nil, "VOLTABSORB")
  w.mon("enemy").hp = 20
  w.use("THUNDER_WAVE")
  check(w.status("enemy") == nil and w.hp("enemy") > 20, "Volt Absorb takes in Thunder Wave")
  w = fight(nil, "FLASHFIRE")
  w.use("WILL_O_WISP")
  check(w.status("enemy") == nil and w.A:vol(w.foe).flashFire, "Flash Fire takes in Will-O-Wisp")
  w = fight(nil, "SAPSIPPER")
  w.use("LEECH_SEED")
  check(w.stage("enemy", "attack") == 1 and not said(w, "was seeded"), "Sap Sipper takes in Leech Seed")
  w = fight("MOLDBREAKER", "SAPSIPPER")
  w.use("SLEEP_POWDER")
  check(w.status("enemy") == "SLP", "Mold Breaker gets past it")
  w = fight("MOLDBREAKER", "SHADOWSHIELD")
  w.A:field().moldBreaking = { user = w.me, target = w.foe }
  T.eq(core.abilityOf(w.A, w.foe), "SHADOWSHIELD", V .. "Mold Breaker leaves Shadow Shield")
  w.A:vol(w.foe).ability = "MULTISCALE"
  T.eq(core.abilityOf(w.A, w.foe), nil, V .. "and sets Multiscale aside")
  w.A:vol(w.foe).ability = "ROUGHSKIN"
  T.eq(core.abilityOf(w.A, w.foe), "ROUGHSKIN", V .. "Rough Skin is no defence, so it stays")

  -- ---------------------------------------------------------------- abilities taken, given, traded
  local function trade(move, a, b, a2, b2, text)
    local x = fight(a, b)
    x.use(move)
    T.eq(tostring(ability(x, "player")) .. "/" .. tostring(ability(x, "enemy")), a2 .. "/" .. b2, V .. move .. ": " .. text)
  end
  trade("ROLE_PLAY", "BLAZE", "LEVITATE", "LEVITATE", "LEVITATE", "copied")
  trade("ROLE_PLAY", "BLAZE", "WONDERGUARD", "BLAZE", "WONDERGUARD", "not Wonder Guard")
  trade("DOODLE", "MULTITYPE", "LEVITATE", "MULTITYPE", "LEVITATE", "not over Multitype")
  trade("SKILL_SWAP", "BLAZE", "LEVITATE", "LEVITATE", "BLAZE", "traded")
  trade("SKILL_SWAP", "BLAZE", "ZENMODE", "BLAZE", "ZENMODE", "not Zen Mode")
  trade("ENTRAINMENT", "TRUANT", "LEVITATE", "TRUANT", "TRUANT", "Truant handed on")
  trade("ENTRAINMENT", "BLAZE", "TRUANT", "BLAZE", "TRUANT", "nothing in place of Truant")
  trade("WORRY_SEED", "BLAZE", "LEVITATE", "BLAZE", "INSOMNIA", "Insomnia given")
  trade("WORRY_SEED", "BLAZE", "STANCECHANGE", "BLAZE", "STANCECHANGE", "not over Stance Change")
  w = fight(nil, "DISGUISE")
  w.use("GASTRO_ACID")
  T.eq(ability(w, "enemy"), "DISGUISE", V .. "Gastro Acid leaves Disguise")
  w = fight("BLAZE", "MUMMY")
  w.use("TACKLE")
  T.eq(ability(w, "player"), "MUMMY", V .. "Mummy spreads by touch")
  w = fight("SHIELDSDOWN", "MUMMY")
  w.use("TACKLE")
  T.eq(ability(w, "player"), "SHIELDSDOWN", V .. "but not to Shields Down")

  -- ---------------------------------------------------------------- one move, one turn
  w = fight("GUTS")
  check(core:ask("noBurnCut", w.A, w.me, w.A:moveDef("TACKLE")), "Guts: a burn doesn't cut Attack")
  local function burned(id)
    local x = fight(id, "BATTLEARMOR", { level = 60 })
    core.lastAdapter = x.A
    x.A:ailment(x.me, "BURN", {})
    local before = x.hp("enemy")
    x.use("TACKLE")
    return before - x.hp("enemy")
  end
  local plain = burned("HONEYGATHER")
  check(burned("GUTS") > 2.5 * plain, "a burned Guts hits three times as hard (" .. burned("GUTS") .. " against " .. plain .. ")")
  w = fight("FLOWERGIFT", "FLOWERGIFT")
  w.use("SUNNY_DAY")
  near(mult(w, "TACKLE"), 1.5, "Flower Gift: Attack in the sun")
  near(mult(w, "PSYCHIC_M"), 1 / 1.5, "and Sp. Def")
  near(mult(fight(nil, "DRYSKIN"), "EMBER"), 1.25, "Dry Skin: Fire hurts more")
  near(mult(fight("SNIPER"), "TACKLE", { typeMult = 10, crit = true }), 1.5, "Sniper: a critical hit hurts more")
  for id, want in pairs({ HONEYGATHER = -1, CONTRARY = 1, SIMPLE = -2, CLEARBODY = 0, INNERFOCUS = 0 }) do
    w = fight("INTIMIDATE", id)
    w.A:vol(w.me).abilityEntered = nil
    core.abilityEntered(w.A, w.me)
    T.eq(w.stage("enemy", "attack"), want, V .. "Intimidate on " .. id)
  end
  w = fight("SPEEDBOOST")
  w.A:vol(w.me).cameIn = w.A:turn()
  w.endTurn()
  T.eq(w.stage("player", "speed"), 0, V .. "Speed Boost: not in the turn it came in")
  w.nextTurn(); w.endTurn()
  T.eq(w.stage("player", "speed"), 1, V .. "but from the next one")
  w = fight("ICEBODY")
  w.mon("player").hp = 10
  w.A:setWeather("hail", 5, "")
  w.endTurn()
  check(w.hp("player") > 10, "Ice Body heals in hail")
  T.eq(core:fold("critStage", 0, fight("SUPERLUCK").A, fight("SUPERLUCK").me), 1, V .. "Super Luck: one stage")
  w = fight("HONEYGATHER", "OBLIVIOUS")
  w.use("TAUNT")
  check(w.A:vol(w.foe).taunt == nil, "Oblivious isn't taunted")
  w = fight()
  w.use("PERISH_SONG")
  for _ = 1, 3 do w.endTurn(); w.nextTurn() end
  check(w.hp("enemy") > 0, "Perish Song: three turns left")
  w.endTurn()
  check(w.hp("enemy") == 0, "and then it faints")
  -- Pressure: aimed at it, or laid for it
  local function paid(id)
    local x = fight(nil, "PRESSURE")
    local mv = { id = id, pp = 10, maxPp = 10, maxPP = 10 }
    x.mon("player").moves[1] = mv
    if x.me.moves then x.me.moves[1] = mv end
    core:fire("beforeMove", x.A, x.me, x.foe, x.A:moveDef(id))
    core:fire("afterMove", x.A, x.me, x.foe, id)
    return 10 - mv.pp
  end
  T.eq(paid("TACKLE"), 1, V .. "Pressure: Tackle costs one more")
  T.eq(paid("SPIKES"), 1, V .. "and Spikes")
  T.eq(paid("RAIN_DANCE"), 1, V .. "and Rain Dance")
  T.eq(paid("SWORDS_DANCE"), 0, V .. "but not Swords Dance")
  -- an item gone, however it went
  w = fight("UNBURDEN")
  -- (an item that leaves Speed alone)
  local item = "LEFTOVERS"
  w.A:setItem(w.me, item)
  local slow = core:fold("speed", 100, w.A, w.me)
  w.A:setItem(w.me, nil)
  T.eq(core:fold("speed", 100, w.A, w.me), slow * 2, V .. "Unburden: twice as fast without its item (" .. tostring(item) .. ")")
  -- by the move's own class (option move_split): Bite is physical, so a burn and Reflect count against it
  if version == "crystal" or version == "gold" then
    local opts = sim.run.loader.modOptions
    opts.national_dex_gen3 = opts.national_dex_gen3 or {}
    opts.national_dex_gen3.move_split = true
    -- (the middle of nine: a roll and the DVs spread a hit)
    local function bite(prepare)
      local hits = {}
      for i = 1, 9 do
        local x = fight(nil, "BATTLEARMOR", { foe = "RATTATA", foeLevel = 90 })
        if prepare then prepare(x) end
        x.use("BITE")
        hits[i] = x.maxHp("enemy") - x.hp("enemy")
      end
      table.sort(hits)
      return hits[5]
    end
    local whole = bite()
    local burned = bite(function(x) x.A:ailment(x.me, "BURN", {}) end)
    local walled = bite(function(x) x.battle.screens.enemy.reflect = 5 end)
    local lit = bite(function(x) x.battle.screens.enemy.lightScreen = 5 end)
    check(burned < 0.7 * whole, "split: a burn cuts Bite (" .. burned .. " against " .. whole .. ")")
    check(walled < 0.7 * whole, "split: Reflect stops half of Bite (" .. walled .. ")")
    check(lit > 0.8 * whole, "split: Light Screen doesn't (" .. lit .. ")")
    opts.national_dex_gen3.move_split = nil
  end
  -- Fling: by the item thrown
  local function fling(id, mine)
    local x = fight(mine, "BATTLEARMOR", { foe = "RATTATA", foeLevel = 90 })
    x.A:setItem(x.me, id)
    x.use("FLING")
    return x.maxHp("enemy") - x.hp("enemy"), x
  end
  if data.items.IRON_BALL and data.items.FLAME_ORB then
    local heavy, x = fling("IRON_BALL")
    local light, y = fling("FLAME_ORB")
    check(heavy > 2 * light, "Fling: an Iron Ball hits harder than a Flame Orb (" .. heavy .. " against " .. light .. ")")
    check(x.A:item(x.me) == nil and y.status("enemy") == "BRN", "the item is gone, and a Flame Orb burns")
    check(fling("IRON_BALL", "KLUTZ") == 0, "Klutz can't throw")
  else
    check(false, "the items to throw are in the game")
  end
  sim.release()
end

for _, version in ipairs(H.versions()) do suite(version) end
T.finish("national_dex_gen3 Gen 1/2 newer moves' own rules")
