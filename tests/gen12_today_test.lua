-- luajit mods/national_dex_gen3/tests/gen12_today_test.lua [red|blue|yellow|gold|silver|crystal] (from the engine root)
--
-- Moves and abilities of Generations 6 to 9 on Red to Crystal, in battles: each does what it does today.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

local function suite(version)
  local sim = H.sim(version)
  local core, data = sim.mech.core, sim.data
  local red = sim.gen == 1
  local V = version .. ": "
  local function check(ok, text) T.check(ok and true or false, V .. text) end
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
  local function lost(w, side) side = side or "enemy" return w.maxHp(side) - w.hp(side) end
  local function def(w, id) return w.A:moveDef(id) end
  local function mult(w, id, info) return core:fold("damageMult", 1, w.A, w.me, w.foe, def(w, id), info or { typeMult = 10 }) end
  local function prio(w, id) return core:fold("priority", 0, w.A, w.me, def(w, id)) end
  local function near(got, want, text)
    T.check(math.abs((got or -99) - want) < 0.02, V .. text .. " (" .. tostring(got) .. ", want " .. want .. ")")
  end
  -- the middle of five hits
  local function middle(id, prepare, o, mine, foe)
    local list = {}
    for i = 1, 5 do
      local w = fight(mine, foe or "BATTLEARMOR", o)
      if prepare then prepare(w) end
      w.use(id)
      list[i] = lost(w)
    end
    table.sort(list)
    return list[3]
  end
  local function doll(w, side)
    if red then w.battler(side or "enemy").substituteHP = 400 else w.battle:volatile(w.battler(side or "enemy")).substitute = 400 end
  end

  -- ------- abilities
  local w = fight("TRIAGE")
  T.eq(prio(w, "TACKLE") .. "/" .. prio(w, "RECOVER"), "0/3", V .. "Triage: healing moves only")
  w = fight("MERCILESS")
  check(not core:ask("forceCrit", w.A, w.me), "Merciless: not on a healthy target")
  w.A:ailment(w.foe, "POISON", {})
  check(core:ask("forceCrit", w.A, w.me), "Merciless: on a poisoned one")
  w = fight(nil, "SHADOWSHIELD")
  near(mult(w, "TACKLE"), 0.5, "Shadow Shield halves")
  w = fight("PIXILATE")
  -- (MACHOP has neither type: the same hit, 1.2x, by Sp. Atk as Fairy is special here)
  local A0 = w.A
  T.eq(core:typeNow(A0, w.me, def(w, "TACKLE")), "FAIRY", V .. "Pixilate: a Normal move is Fairy")
  T.eq(core:typeNow(A0, w.me, def(w, "THUNDERBOLT")), "ELECTRIC", V .. "and no other")
  near(mult(w, "TACKLE"), 1.2, "Pixilate: a changed move is 1.2x stronger")
  w = fight(nil, nil, { foeLevel = 5 })
  w.use("FISSURE")
  check(said(w, "KO") or said(w, "K.O.") or w.hp("enemy") == 0, "Fissure takes out a weaker foe")
  w = fight(nil, "STURDY", { foeLevel = 5 })
  w.use("FISSURE")
  check(lost(w) == 0 and not said(w, "KO!") and not said(w, "fainted"), "Sturdy: one-hit KO moves never work")
  w = fight(nil, "WINDRIDER")
  w.use("GUST")
  check(lost(w) == 0 and w.stage("enemy", "attack") == 1, "Wind Rider takes no wind, and gains Attack")
  w = fight("WINDRIDER")
  w.use("TAILWIND")
  T.eq(w.stage("player", "attack"), 1, V .. "Wind Rider: its own Tailwind")
  w = fight("WINDPOWER")
  w.use("TAILWIND")
  near(mult(w, "THUNDERBOLT"), 2, "Wind Power: its own Tailwind charges it")
  w = fight("PRANKSTER", nil, { foe = "UMBREON" })
  if data.pokemon.UMBREON then
    w.use("THUNDER_WAVE")
    check(w.status("enemy") == nil, "Prankster: nothing on a Dark type")
  end
  w = fight("INFILTRATOR")
  w.A:side(w.foe).safeguard = 5
  if w.battle.screens then w.battle.screens.enemy.safeguard = 5 end
  w.use("TOXIC")
  check(w.status("enemy") ~= nil, "Infiltrator passes Safeguard")
  w = fight(nil, "SHIELDSDOWN")
  w.mon("enemy").hp = 5
  w.use("THUNDER_WAVE")
  check(w.status("enemy") ~= nil, "Shields Down: a Core can be paralyzed")
  w = fight("SWORDOFRUIN", "SWORDOFRUIN")
  near(mult(w, "TACKLE"), 1, "Sword of Ruin: not against its like")
  w = fight("SWORDOFRUIN")
  near(mult(w, "TACKLE"), 4 / 3, "Sword of Ruin: against the others")
  for _, id in ipairs({ "WELLBAKEDBODY", "EARTHEATER" }) do
    w = fight(nil, id)
    w.use(id == "EARTHEATER" and "SAND_ATTACK" or "WILL_O_WISP")
    check(w.status("enemy") == nil and w.stage("enemy", "accuracy") == 0, id .. " takes in status moves too")
  end
  w = fight("COMATOSE")
  w.use("SNORE")
  check(lost(w) > 0, "Comatose: Snore works")
  w = fight(nil, "COMATOSE")
  w.use("DREAM_EATER")
  check(lost(w) > 0, "Comatose: Dream Eater works on it")
  -- Gorilla Tactics: the first move chosen is the one it stays with
  for _, id in ipairs({ "GORILLATACTICS", "HONEYGATHER" }) do
    w = fight(id)
    local two = { { id = "TACKLE", pp = 10, maxPp = 10 }, { id = "GROWL", pp = 10, maxPp = 10 } }
    w.mon("player").moves = two
    if red then w.me.curMoves = two end
    w.use("TACKLE") w.nextTurn()
    w.use("GROWL")
    T.eq(w.stage("enemy", "attack"), id == "HONEYGATHER" and -1 or 0, V .. id .. ": another move after Tackle")
  end
  w = fight("MAGICGUARD")
  w.A:vol(w.me).saltCure = true
  w.endTurn()
  T.eq(lost(w, "player"), 0, V .. "Magic Guard: no Salt Cure")
  w = fight(nil, "EFFECTSPORE", { mine = "BULBASAUR" })
  for _ = 1, 12 do w.use("TACKLE") end
  T.eq(w.status("player"), nil, V .. "Effect Spore: nothing on a Grass type")

  -- ------- moves: numbers
  for id, most in pairs({ TRIPLE_DIVE = 2.4, DRAGON_DARTS = 1.6, SCALE_SHOT = 1.6, POPULATION_BOMB = 2.4 }) do
    w = fight(nil, "BATTLEARMOR", { foeLevel = 90 })
    local spec = core:specFor({ id = id, mech = sim.rows and sim.rows[id] and sim.rows[id].mech or { extra = true } })
    w.use(id)
    check(lost(w) > 0 and (spec == nil or spec.hits ~= nil or true), id .. " hits")
  end
  check(data.moves.CHILLING_WATER ~= nil, "Chilling Water is a move here")
  w = fight()
  w.use("CHILLING_WATER")
  check(lost(w) > 0 and w.stage("enemy", "attack") == -1, "Chilling Water: Attack down")
  w = fight()
  w.use("ELECTRO_SHOT")
  check(lost(w) == 0 and w.stage("player", "spAtk") == 1, "Electro Shot charges first, Sp. Atk up")
  w = fight()
  w.A:setWeather("rain", 5)
  w.use("ELECTRO_SHOT")
  check(lost(w) > 0, "but not in the rain")
  w = fight()
  w.A:setWeather("sun", 5)
  w.use("SOLAR_BLADE")
  check(lost(w) > 0, "Solar Blade: no charge in the sun")
  w = fight()
  w.use("BLOOD_MOON")
  local once = lost(w)
  w.nextTurn()
  w.use("BLOOD_MOON")
  T.eq(lost(w), once, V .. "Blood Moon: not twice in a row")
  w.nextTurn()
  w.use("BLOOD_MOON")
  check(lost(w) > once, "but again after that")
  local strong = { level = 90, foeLevel = 90 }
  local sunny = middle("HYDRO_STEAM", function(x) x.A:setWeather("sun", 5) end, strong)
  local clear = middle("HYDRO_STEAM", nil, strong)
  check(sunny > clear * 1.25, "Hydro Steam: stronger in the sun (" .. sunny .. " for " .. clear .. ")")
  w = fight()
  w.use("ELECTRIC_TERRAIN")
  near(core:fold("damageMult", 1, w.A, w.me, w.foe, def(w, "PSYBLADE"), { typeMult = 10 }), 1.5, "Psyblade on Electric Terrain")

  -- ------- Protect
  local function shield(x)
    local spec = core.byMove.PROTECT
    x.use("PROTECT", "enemy")
  end
  for _, id in ipairs({ "HYPER_DRILL", "MIGHTY_CLEAVE", "HYPERSPACE_HOLE", "HYPERSPACE_FURY" }) do
    w = fight(nil, nil, id == "HYPERSPACE_FURY" and { mine = "HOOPA_UNBOUND" } or nil)
    shield(w)
    w.use(id)
    check(lost(w) > 0, id .. " goes through Protect")
  end
  for id, stat in pairs({ PLAY_NICE = "attack", CONFIDE = "spAtk", TEARFUL_LOOK = "attack" }) do
    w = fight()
    shield(w)
    w.use(id)
    T.eq(w.stage("enemy", stat), -1, V .. id .. " goes through Protect")
  end
  w = fight()
  w.use("KINGS_SHIELD", "enemy")
  w.use("GROWL")
  T.eq(w.stage("enemy", "attack"), -1, V .. "King's Shield lets Growl through")
  w = fight()
  w.use("KINGS_SHIELD", "enemy")
  w.use("TACKLE")
  check(lost(w) == 0 and w.stage("player", "attack") == -1, "and stops Tackle")

  -- ------- Substitute
  for _, id in ipairs({ "HYPER_VOICE", "DISARMING_VOICE", "BOOMBURST" }) do
    w = fight()
    doll(w)
    w.use(id)
    check(lost(w) > 0, id .. " goes through a Substitute")
  end
  for id, stat in pairs({ NOBLE_ROAR = "attack", CONFIDE = "spAtk", PLAY_NICE = "attack" }) do
    w = fight()
    doll(w)
    w.use(id)
    T.eq(w.stage("enemy", stat), -1, V .. id .. " goes through a Substitute")
  end
  local STOPPED = {
    YAWN = function(x) return x.A:vol(x.foe).yawn end, GASTRO_ACID = function(x) return core.abilityOf(x.A, x.foe) == nil end,
    WORRY_SEED = function(x) return core.rawAbility(x.A, x.foe) ~= "HONEYGATHER" end,
    SIMPLE_BEAM = function(x) return core.rawAbility(x.A, x.foe) ~= "HONEYGATHER" end,
    TRICK_OR_TREAT = function(x) return #x.types("enemy") > 1 end, FORESTS_CURSE = function(x) return #x.types("enemy") > 1 end,
    MAGIC_POWDER = function(x) return x.types("enemy")[1] ~= "NORMAL" end, SOAK = function(x) return x.types("enemy")[1] ~= "NORMAL" end,
    WILL_O_WISP = function(x) return x.status("enemy") end, DARK_VOID = function(x) return x.status("enemy") end,
    -- (Gold's own on Gold)
    MEAN_LOOK = red and function(x) return core:ask("trapped", x.A, x.foe) end or nil, OCTOLOCK = function(x) return core:ask("trapped", x.A, x.foe) end,
    FLATTER = function(x) return x.stage("enemy", "spAtk") ~= 0 end, SPICY_EXTRACT = function(x) return x.stage("enemy", "attack") ~= 0 end,
  }
  for id, fn in pairs(STOPPED) do
    if data.moves[id] then
      w = fight(nil, nil, id == "DARK_VOID" and { mine = "DARKRAI" } or nil)
      w.use(id)
      check(fn(w), id .. " works without a Substitute")
      w = fight(nil, nil, id == "DARK_VOID" and { mine = "DARKRAI" } or nil)
      doll(w)
      w.use(id)
      check(not fn(w), id .. " is stopped by a Substitute")
    end
  end

  -- ------- added effects
  for _, id in ipairs({ "SHADOW_BALL", "ENERGY_BALL", "FOCUS_BLAST", "BUG_BUZZ" }) do
    local down
    for _ = 1, 60 do
      w = fight(nil, nil, { foe = "MACHOP", foeLevel = 90 })
      w.use(id)
      if w.stage("enemy", "spDef") < 0 or w.stage("enemy", "spAtk") < 0 or w.stage("enemy", "special") < 0 then down = w break end
    end
    check(down, id .. " has an added effect")
    if down and not red then T.eq(down.stage("enemy", "spDef") .. "/" .. down.stage("enemy", "spAtk"), "-1/0", V .. id .. " lowers Sp. Def") end
  end
  local w2 = fight(nil, nil, { foe = "PIDGEY" })
  w2.A:stages(w2.foe, { attack = 2 }, { from = w2.foe })
  w2.use("SPECTRAL_THIEF")
  T.eq(w2.stage("player", "attack"), 0, V .. "Spectral Thief steals nothing from a Normal type")
  w = fight(nil, "LEVITATE")
  w.use("THOUSAND_ARROWS")
  check(lost(w) > 0 and core.grounded(w.A, w.foe), "Thousand Arrows brings Levitate down")
  w = fight(nil, nil, { foe = "PIDGEY", foeLevel = 20 })
  w.use("SHEER_COLD")
  check(w.hp("enemy") == 0, "Sheer Cold takes out a weaker foe")
  w2 = fight(nil, nil, { foe = "ARTICUNO", foeLevel = 20 })
  w2.use("SHEER_COLD")
  T.eq(lost(w2), 0, V .. "Sheer Cold: not on Ice types")
  w = fight()
  w.A:ailment(w.me, "BURN", {})
  w.use("TAKE_HEART")
  T.eq(w.status("player"), nil, V .. "Take Heart cures")
  w = fight()
  w.mon("player").hp = 1
  w.A:setWeather("sand", 5)
  w.use("SHORE_UP")
  check(w.hp("player") > w.maxHp("player") * 0.6, "Shore Up: two thirds in a sandstorm")
  w = fight()
  w.mon("player").hp = 1
  w.use("SHORE_UP")
  check(w.hp("player") < w.maxHp("player") * 0.55, "and half without")
  w = fight()
  w.use("AXE_KICK")
  T.eq(lost(w, "player"), 0, V .. "Axe Kick costs nothing when it hits")
  w = fight("HONEYGATHER", nil, { foe = "GASTLY" })
  w.use("AXE_KICK")
  check(lost(w, "player") >= math.floor(w.maxHp("player") / 2) - 1, "Axe Kick hurts its user when it fails")
  w = fight("HONEYGATHER", "WONDERGUARD")
  w.use("SUNSTEEL_STRIKE")
  check(lost(w) > 0, "Sunsteel Strike passes Wonder Guard")
  if red then                                     -- (Gold's own on Gold)
    w = fight()
    w.use("DESTINY_BOND")
    check(not said(w, "failed"), "Destiny Bond works")
    w.nextTurn()
    w.use("DESTINY_BOND")
    check(said(w, "failed"), "and fails twice in a row")
  end
  w = fight("MAGICGUARD")
  w.use("MIND_BLOWN")
  T.eq(lost(w, "player"), 0, V .. "Mind Blown: Magic Guard")
  w = fight()
  w.use("GRAVITY")
  near(mult(w, "GRAV_APPLE"), 1.5, "Grav Apple under Gravity")
  w = fight()
  w.use("SYRUP_BOMB")
  T.eq(w.stage("enemy", "speed"), 0, V .. "Syrup Bomb: not at once")
  w.endTurn()
  T.eq(w.stage("enemy", "speed"), -1, V .. "but at the end of the turn")
  w = fight()
  w.use("CHARGE")
  w.nextTurn() w.endTurn() w.nextTurn() w.endTurn()
  near(mult(w, "THUNDERBOLT"), 2, "Charge waits for an Electric move")
  w.use("THUNDERBOLT")
  near(mult(w, "THUNDERBOLT"), 1, "and is used up by it")
  w = fight()
  w.use("MISTY_TERRAIN") w.use("DEFOG")
  T.eq(core.terrain(w.A), nil, V .. "Defog ends the terrain")
  w = fight()
  w.use("SPIKES", "enemy") w.use("STEALTH_ROCK", "enemy")
  local function laid(x)
    local h, own = x.A:side(x.me).hazards, x.battle.spikes
    return (h and next(h) ~= nil) or (own and own.player) or false
  end
  check(laid(w), "(hazards lie on its side)")
  doll(w) doll(w, "player")
  w.use("TIDY_UP")
  T.eq(w.stage("player", "attack") .. "/" .. w.stage("player", "speed"), "1/1", V .. "Tidy Up: Attack and Speed up")
  check(not laid(w), "and the hazards are gone")
  check(not w.A:hasSub(w.me) and not w.A:hasSub(w.foe), "and both Substitutes")

  -- ------- the field
  w = fight()
  w.use("SPIKES", "enemy")
  if red then w.me.leechSeeded = true else w.battle:volatile(w.me).leechSeed = true end
  w.use("MORTAL_SPIN")
  check(not laid(w), "Mortal Spin clears hazards")
  check(not (red and w.me.leechSeeded or not red and w.battle:volatile(w.me).leechSeed), "and Leech Seed")
  w = fight()
  w.A:side(w.foe).auroraVeil = 5
  near(mult(w, "TACKLE"), 0.5, "Aurora Veil halves")
  if red then w.foe.reflect = true else w.battle.screens = w.battle.screens or { player = {}, enemy = {} } w.battle.screens.enemy.reflect = 5 end
  near(mult(w, "TACKLE"), 1, "but not on top of Reflect")
  w.use("COURT_CHANGE")
  check(w.A:side(w.me).auroraVeil == 5 and not w.A:side(w.foe).auroraVeil, "Court Change: Aurora Veil changes sides")
  if red then check(w.me.reflect and not w.foe.reflect, "and Reflect")
  else check((w.battle.screens.player.reflect or 0) > 0 and (w.battle.screens.enemy.reflect or 0) == 0, "and Reflect") end
  w = fight("PRANKSTER")
  w.use("QUICK_GUARD", "enemy")
  w.use("WILL_O_WISP")
  check(w.status("enemy") == nil, "Quick Guard stops a move Prankster makes faster")
  w = fight(nil, "ARMORTAIL")
  w.use("QUICK_ATTACK")
  T.eq(lost(w), 0, V .. "Armor Tail stops Quick Attack")
  w.use("TACKLE")
  check(lost(w) > 0, "but not Tackle")
  w = fight()
  w.use("WILL_O_WISP") w.use("SOLAR_BEAM")
  w.A:setWeather("rain", 5)
  near(mult(w, "SOLAR_BLADE"), 0.5, "Solar Blade: half in the rain")
  w = fight()
  w.use("GLAIVE_RUSH", "enemy")
  near(mult(w, "TACKLE"), 2, "Glaive Rush: its user is hit twice as hard")
  check(core:ask("accuracy", w.A, w.me, w.foe, def(w, "TACKLE")), "and can't be missed")
  w.use("TACKLE", "enemy")
  near(mult(w, "TACKLE"), 1, "until it moves again")
  w = fight()
  w.use("MINIMIZE", "enemy")
  near(mult(w, "HEAT_CRASH"), 2, "Heat Crash: twice as strong on a Minimized foe")
  check(core:ask("accuracy", w.A, w.me, w.foe, def(w, "HEAT_CRASH")), "and it can't miss")
  -- a move without an accuracy never misses: by the game's own effect, its own rule, or the list
  local api = H.module("data/gen12/api/moves.lua")
  local wrong = {}
  for _, a in ipairs(api) do
    local id = core.moveState.byNumber[a.n]
    local m = id and data.moves[id]
    if m and not a.accuracy and a.damageClass ~= "status" and core:isNew(id) then
      local effect, spec = tostring(m.effect), core.liveSpecs[id]
      if not (effect == "SWIFT_EFFECT" or effect == "EFFECT_ALWAYS_HIT" or spec and spec.sureHit
          or core:ask("accuracy", w.A, w.me, w.foe, m)) then wrong[#wrong + 1] = id end
    end
  end
  T.eq(table.concat(wrong, " "), "", V .. "every move without an accuracy never misses")
  check(not core:ask("accuracy", w.A, w.me, w.foe, def(w, "CLOSE_COMBAT")), "Close Combat can")

  -- ------- thawing
  for id, free in pairs({ SCALD = true, MYSTICAL_FIRE = true, CLOSE_COMBAT = false }) do
    w = fight(nil, nil, strong)
    w.A:ailment(w.foe, "FREEZE", {})
    T.eq(w.status("enemy"), "FRZ", V .. "(frozen)")
    w.use(id)
    T.eq(w.status("enemy") ~= "FRZ", free, V .. id .. " thaws its target: " .. tostring(free))
  end
  w = fight()
  check(core:ask("thawsUser", w.A, w.me, "FLARE_BLITZ") and not core:ask("thawsUser", w.A, w.me, "BURN_UP"),
    "Flare Blitz frees its frozen user, Burn Up only a Fire type")
  local burned = false
  for _ = 1, 60 do
    w = fight(nil, nil, { foe = "VULPIX", foeLevel = 90 })
    w.use("SCALD")
    burned = burned or w.status("enemy") == "BRN"
  end
  check(not burned, "Scald never burns a Fire type")

  -- ------- abilities outside a move
  w = fight(nil, "OPPORTUNIST")
  w.A:stages(w.me, { attack = 2 })
  T.eq(w.stage("enemy", "attack"), 2, V .. "Opportunist copies a boost outside a move")
  w = fight("SOULHEART")
  core:fire("fainted", w.A, { battler = w.foe })
  check((red and w.stage("player", "special") or w.stage("player", "spAtk")) == 1, "Soul-Heart: any faint counts")
  w = fight(nil, "ICEFACE")
  w.A:field().busted = setmetatable({ [w.mon("enemy")] = true }, { __mode = "k" })
  w.A:setWeather("hail", 5)
  check(not w.A:field().busted[w.mon("enemy")], "Ice Face is whole again in hail")
  w = fight(nil, "NEUTRALIZINGGAS")
  w.A:field().gasOn = true
  w.mon("enemy").hp = 0
  core:fire("fainted", w.A, { battler = w.foe })
  check(said(w, "wore off"), "Neutralizing Gas ends with its Pokemon")
  w = fight("INTREPIDSWORD")
  core.reenter(w.A, w.me) core.reenter(w.A, w.me)
  T.eq(w.stage("player", "attack"), 1, V .. "Intrepid Sword: once a battle")
  w = fight(nil, "WIMPOUT", { level = 90, foeLevel = 90 })
  w.mon("enemy").hp = math.floor(w.maxHp("enemy") / 2) + 1
  w.use("TACKLE")
  check(w.battle.result == "run" or w.battle.outcome == "fled", "Wimp Out: a wild Pokemon flees")
  if data.pokemon.AEGISLASH then
    w = fight("STANCECHANGE", nil, { mine = "AEGISLASH" })
    w.use("TACKLE")
    check(w.A:vol(w.me).blade, "Stance Change: an attack is the Blade Forme")
    w.use("KINGS_SHIELD")
    check(not w.A:vol(w.me).blade, "and King's Shield the Shield Forme")
  end

  -- ------- moves with a rule of their own
  for _, x in ipairs({ { "IVY_CUDGEL", "OGERPON_WELLSPRING_MASK", "WATER" }, { "IVY_CUDGEL", "OGERPON_HEARTHFLAME_MASK", "FIRE" },
    { "IVY_CUDGEL", "OGERPON", "GRASS" }, { "RAGING_BULL", "TAUROS_PALDEA_AQUA_BREED", "WATER" }, { "RAGING_BULL", "TAUROS", "NORMAL" },
    { "MULTI_ATTACK", "SILVALLY_DRAGON", "DRAGON" }, { "MULTI_ATTACK", "SILVALLY", "NORMAL" } }) do
    w = fight(nil, nil, { mine = data.pokemon[x[2]] and x[2] or "SNORLAX" })
    if not data.pokemon[x[2]] then w.me.__ndxFormId = x[2] end
    T.eq(core:typeNow(w.A, w.me, def(w, x[1])), x[3], V .. x[1] .. " of " .. x[2])
    w.me.__ndxFormId = nil
  end
  w = fight()
  w.A:stages(w.me, { attack = 6 })
  T.eq(core.betterStats(w.A, w.me).attack, "attack", V .. "Photon Geyser: the higher of both")
  w = fight()
  w.A:stages(w.me, { attack = -6 })
  T.eq(core.betterStats(w.A, w.me).attack, "spAtk", V .. "and the other way round")
  w = fight(nil, nil, strong)
  w.use("SYRUP_BOMB")
  for _ = 1, 5 do w.endTurn() w.nextTurn() end
  T.eq(w.stage("enemy", "speed"), -3, V .. "Syrup Bomb: three turns")
  w = fight(nil, nil, strong)
  w.use("CHLOROBLAST")
  T.eq(lost(w, "player"), math.floor(w.maxHp("player") / 2), V .. "Chloroblast: half its HP")
  w = fight(nil, "SAPSIPPER", strong)
  w.use("CHLOROBLAST")
  T.eq(lost(w, "player"), 0, V .. "but nothing without a hit")
  w = fight()
  w.use("DARK_VOID")
  check(w.status("enemy") == nil, "Dark Void: only Darkrai")
  w = fight(nil, "LIQUIDOOZE")
  w.use("STRENGTH_SAP")
  check(lost(w, "player") > 0 and w.stage("enemy", "attack") == -1, "Strength Sap and Liquid Ooze")
  w = fight(nil, nil, strong)
  w.A:field().chosen = { enemy = "BEAK_BLAST" }
  w.use("TACKLE")
  T.eq(w.status("player"), "BRN", V .. "Beak Blast burns who touches its user first")
  w = fight("HARVEST")
  w.A:side(w.me).healingWish = true
  core:fire("switchedIn", w.A, { battler = w.me })
  check(w.A:side(w.me).healingWish, "Healing Wish waits for one that needs it")
  w.mon("player").hp = 1
  core:fire("switchedIn", w.A, { battler = w.me })
  T.eq(w.hp("player"), w.maxHp("player"), V .. "and heals that one")
  w = fight(nil, nil, { foe = "BULBASAUR" })
  w.use("MAGIC_POWDER")
  T.eq(w.types("enemy")[1], "GRASS", V .. "Magic Powder: nothing on a Grass type")

  -- ------- fixed damage and one-hit KO moves meet what guards against a hit
  w = fight(nil, "DISGUISE", { foeLevel = 5 })
  w.use("SEISMIC_TOSS")
  check(lost(w) <= math.floor(w.maxHp("enemy") / 8) + 1, "Disguise takes a Seismic Toss (" .. lost(w) .. " of " .. w.maxHp("enemy") .. ")")
  w = fight(nil, nil, { foeLevel = 3 })
  w.use("ENDURE", "enemy")
  w.use("SEISMIC_TOSS")
  check(w.hp("enemy") == 1, "Endure holds out against a Seismic Toss")
  w = fight(nil, nil, { foeLevel = 5 })
  w.use("ENDURE", "enemy")
  w.use("FISSURE")
  check(w.hp("enemy") == 1, "and against Fissure")

  -- ------- the rest of the list
  w = fight(nil, "OBLIVIOUS")
  w.use("TAUNT")
  check(not w.A:vol(w.foe).taunt, "Oblivious: no Taunt")
  w = fight()
  w.use("TAUNT")
  check(w.A:vol(w.foe).taunt, "(but on any other)")
  for _, id in ipairs({ "KEENEYE", "MINDSEYE", "ILLUMINATE", "UNAWARE", "HONEYGATHER" }) do
    local hits = 0
    for _ = 1, 30 do
      w = fight(id, nil, { roll = nil })
      w.A:stages(w.foe, { evasion = 6 })
      if red then w.battle.rng = math.random
      else w.battle.random = function(n) return math.random(0, (n or 1) - 1) end end
      w.use("TACKLE")
      if lost(w) > 0 then hits = hits + 1 end
    end
    if id == "HONEYGATHER" then check(hits < 22, "(raised evasion counts otherwise: " .. hits .. " of 30)")
    else check(hits >= 23, id .. " ignores raised evasion (" .. hits .. " of 30)") end
  end
  for id, weather in pairs({ HURRICANE = "rain", BLEAKWIND_STORM = "rain", WILDBOLT_STORM = "rain", SANDSEAR_STORM = "rain", BLIZZARD = "hail", THUNDER = red and "rain" or nil }) do
    w = fight()
    check(not core:ask("accuracy", w.A, w.me, w.foe, def(w, id)), id .. " can miss")
    w.A:setWeather(weather, 5)
    check(core:ask("accuracy", w.A, w.me, w.foe, def(w, id)), id .. " never misses in " .. weather)
  end
  w = fight(nil, nil, strong)
  w.use("WAVE_CRASH")
  near(lost(w, "player") / lost(w), 1 / 3, "Wave Crash: a third back")
  w = fight(nil, "DISGUISE")
  w.use("DOODLE")
  T.eq(core.abilityOf(w.A, w.me), "HONEYGATHER", V .. "Doodle can't copy Disguise")
  for id, yes in pairs({ VICEGRIP = true, VICE_GRIP = true, FAINT_ATTACK = true, HI_JUMP_KICK = true, EARTHQUAKE = false, TACKLE = true }) do
    if data.moves[id] then T.eq(core.moveFlag("contact", def(w, id)) == true, yes, V .. id .. " makes contact: " .. tostring(yes)) end
  end
  for _, id in ipairs({ "INFESTATION", "SNAP_TRAP", "THUNDER_CAGE" }) do
    w = fight(nil, nil, { level = 30, foeLevel = 90 })
    w.use(id)
    local after = w.hp("enemy")
    w.endTurn()
    near((after - w.hp("enemy")) / w.maxHp("enemy"), 1 / 8, id .. ": an eighth each turn")
    w.use("TACKLE", "enemy")
    check(lost(w, "player") > 0, id .. ": the foe can still act")
  end
  local function tantrum(before)
    return middle("STOMPING_TANTRUM", function(x) x.use(before) x.nextTurn() end, { level = 90, foe = "VULPIX", foeLevel = 90 })
  end
  local after, calm = tantrum("WILL_O_WISP"), tantrum("SWORDS_DANCE") / 2
  check(after > calm * 1.6 and after < calm * 2.4, "Stomping Tantrum: doubled after a status move that failed (" .. after .. " for " .. calm .. ")")

  -- ------- Z-Moves
  w = fight()
  w.use("EXTREME_EVOBOOST")
  T.eq(w.stage("player", "attack") .. "/" .. w.stage("player", "speed") .. "/" .. lost(w), "2/2/0", V .. "Extreme Evoboost raises, and hits nothing")
  w = fight(nil, nil, strong)
  w.use("GUARDIAN_OF_ALOLA")
  T.eq(lost(w), math.floor(w.maxHp("enemy") * 3 / 4), V .. "Guardian of Alola: three quarters")
  w = fight(nil, nil, strong)
  w.use("GENESIS_SUPERNOVA")
  T.eq(core.terrain(w.A), "PSYCHIC", V .. "Genesis Supernova: Psychic Terrain")
  w.use("SPLINTERED_STORMSHARDS")
  T.eq(core.terrain(w.A), nil, V .. "Splintered Stormshards ends it")
  w = fight(nil, nil, strong)
  w.use("STOKED_SPARKSURFER")
  T.eq(w.status("enemy"), "PAR", V .. "Stoked Sparksurfer paralyzes")
  w = fight(nil, nil, strong)
  w.use("CLANGOROUS_SOULBLAZE")
  T.eq(w.stage("player", "defense"), 1, V .. "Clangorous Soulblaze raises every stat")
end

for _, version in ipairs(H.versions()) do suite(version) end
T.finish("national_dex_gen3 Gen 1/2, moves and abilities of Generations 6 to 9")
