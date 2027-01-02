-- luajit mods/national_dex_gen3/tests/gen12_arrival_test.lua [red|blue|yellow|gold|silver|crystal] (from the engine root)
--
-- Who an entry ability acts on when a side changes its Pokemon (src/gen12/mech/arrival.lua): trainer
-- battles through the game's own queue, the offer to switch after a knock-out taken, turned down and
-- off (SET), both Pokemon down at once, the player's own going down. Abilities are the species' own.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")
local function flat(s) return (tostring(s or ""):gsub("{%u+}", ""):gsub("%s+", " ")) end

-- One knock-out in a trainer battle. o: mine, foes (species lists), answer ("yes" | "no"), style
-- ("SET"), down ("foe", default, "mine" or "both"), sand (a sandstorm blows), hp (the player's).
-- -> { log (lines in the order shown, "ASK" where the offer came), A (adapter), player, enemy }
local function redFight(sim, o)
  local data = sim.data
  local Game, Pokemon = require("src.core.Game"), require("src.pokemon.Pokemon")
  local BattleState, Screens = require("src.battle.BattleState"), require("src.ui.Screens")
  local Runtime = require("src.mods.Runtime")
  local opened
  local push = Screens.push
  Screens.push = function(_, _, opts) opened = opts end
  local function mk(id)
    local m = Pokemon.new(data, id, 50)
    m.moves = { { id = "TACKLE", pp = 20 } }
    return m
  end
  Game.save.options.animations = false
  Game.save.options.battleStyle = o.style == "SET" and "set" or "shift"
  Game.save.party = {}
  for i, id in ipairs(o.mine) do Game.save.party[i] = mk(id) end
  local b = BattleState.newTrainer(Game, "OPP_YOUNGSTER", 1)
  b.enemyParty = {}
  for i, id in ipairs(o.foes) do b.enemyParty[i] = mk(id) end
  b.enemyIndex, b.enemy = 1, BattleState.makeBattler(data, b.enemyParty[1], false)
  b:syncSides()
  b.rng = function(a) return a end
  b.participants = {}
  b:markParticipant()
  b.queue, b.nextInsert = {}, 0
  local log = {}
  local function pump()
    for _ = 1, 2000 do
      local row = table.remove(b.queue, 1)
      if not row then return end
      b.nextInsert = 0
      if row.text then log[#log + 1] = flat(row.text) end
      if row.fn then row.fn() end
      if row.choice then
        log[#log + 1] = "ASK"
        row.choice(o.answer == "yes")
        if opened then opened.onSwitch(Game.save.party[2], nil); opened = nil end
      end
    end
  end
  local w = { A = sim.mech.adapter.adapter(b, sim.mech.deps), log = log, battle = b, pump = pump }
  b.turnCount = 1
  Runtime.emit("battle.turn_started", { battle = b, turn = 1, playerAction = { id = "TACKLE" }, enemyAction = { id = "TACKLE" } })
  pump()
  for i = #log, 1, -1 do log[i] = nil end
  if o.sand then w.A:setWeather("sand", 5) end
  if o.before then o.before(w) end
  if o.run then o.run(w)
  else
    if o.down ~= "mine" then b.enemy.mon.hp = 0; b:act(function() b:onFaint(b.enemy) end) end
    if o.down then b.player.mon.hp = 0; b:act(function() b:onFaint(b.player) end) end
  end
  b:act(function() b:endOfTurn() end)
  pump()
  if b.player.mon.hp <= 0 then
    local build = b.buildScreen
    b.buildScreen = function(_, _, opts) opts.onSwitch(Game.save.party[2], nil) end
    b:openReplacementMenu()
    local row = table.remove(b.queue, 1)
    row.ui()
    b.buildScreen = build
    pump()
  end
  Screens.push = push
  w.player, w.enemy = b.player, b.enemy
  return w
end

local function goldFight(sim, o)
  local data = sim.data
  local Battle, Mon = require("src.battle.gen2.Battle"), require("src.battle.gen2.Mon")
  local BattleState, Input = require("src.ui.gen2.BattleState"), require("src.core.Input")
  data.text = data.text or require("tests.gen2_battle_text_fixture")()
  local perfect = { attack = 15, defense = 15, speed = 15, special = 15 }
  perfect.hp = Mon.hpDV(perfect)
  local function mk(id, move)
    local m = Mon.new(data, id, 50, { dvs = perfect })
    m.moves = { { id = move or "TACKLE", pp = 20, maxPp = 20 } }
    return m
  end
  Input:init()
  local pushed, party, foes = {}, {}, {}
  local move = o.down == "both" and "SELFDESTRUCT" or "TACKLE"
  for i, id in ipairs(o.mine) do party[i] = mk(id, i == 1 and move or nil) end
  for i, id in ipairs(o.foes) do foes[i] = mk(id) end
  local save = { party = party, inventory = {}, player = { id = 7, name = "KRIS", badges = {}, kantoBadges = {} } }
  local game = { data = data, save = save, input = Input, options = { battleStyle = o.style or "SHIFT" },
    stack = { push = function(_, s) pushed[#pushed + 1] = s end, pop = function() table.remove(pushed) end,
      top = function() return pushed[#pushed] end } }
  local b = Battle.new({ data = data, party = party, save = save,
    random = function(n) if (n or 1) <= 1 then return 0 end return n == 256 and 128 or 1 end,
    trainer = { class = "FALKNER", name = "FALKNER", party = foes } })
  local screen = BattleState.new(game, { battle = b, save = save })
  -- the lines as they leave the screen's queue
  local log, coming = {}, {}
  local pushEvent = screen.push
  screen.push = function(self, ev, ...) coming[#coming + 1] = ev; return pushEvent(self, ev, ...) end
  local function shown()
    while coming[1] do
      for _, ev in ipairs(screen.queue) do if ev == coming[1] then return end end
      if coming[1].text then log[#log + 1] = flat(coming[1].text) end
      table.remove(coming, 1)
    end
  end
  local function press() Input:overlayPressed("a"); Input:step(); screen:update(1 / 60); Input:overlayReleased("a") end
  local function play()
    for _ = 1, 20000 do
      shown()
      if screen.phase == "ask-shift" and (screen.messageTimer or 0) <= 0 and not (screen.typer and not screen.typer:done()) then
        log[#log + 1] = "ASK"
        screen.shiftIndex = o.answer == "yes" and 1 or 2
        press()
        if o.answer == "yes" then pushed[#pushed].onChoose(2, party[2]) end
      elseif screen.phase == "forced-switch" then
        screen:openParty(true)
        pushed[#pushed].onChoose(2, party[2])
      elseif (screen.messageTimer or 0) > 0 or screen.phase == "stats-box" then press()
      else Input:step(); screen:update(1 / 60) end
      if (screen.phase == "menu" and #screen.queue == 0) or screen.phase == "done" then return shown() end
    end
    T.check(false, "the battle goes on (stuck in " .. tostring(screen.phase) .. ")")
  end
  play()
  for i = #log, 1, -1 do log[i] = nil end
  local w = { A = sim.mech.adapter.adapter(b, sim.mech.deps), log = log, battle = b }
  if o.sand then b.weather, b.weatherTurns = "sandstorm", 4 end
  if o.hp then b.player.hp = o.hp end
  if o.before then o.before(w) end
  if o.down ~= "mine" then b.enemy.hp = 1 else b.player.hp = 1 end
  screen:submit({ kind = "move", move = move })
  play()
  w.player, w.enemy = b.player, b.enemy
  return w
end

local function suite(version)
  local sim = H.sim(version)
  local red, core = sim.gen == 1, sim.mech.core
  local V = version .. ": "
  local fight = red and redFight or goldFight
  local function at(w, text, from)
    for i = from or 1, #w.log do if w.log[i]:find(text, 1, true) then return i end end
    return nil
  end
  -- the lines named came in this order, the first of each
  local function order(w, texts, label)
    local last, good = 0, true
    for _, t in ipairs(texts) do
      local i = at(w, t, last + 1)
      if not i then good = false break end
      last = i
    end
    T.check(good, V .. label .. (good and "" or "\n    wanted: " .. table.concat(texts, " > ") .. "\n    got: " .. table.concat(w.log, " | ")))
  end
  local function atk(w, side) return w.A:stage(w[side], "attack") end
  local function raised(w, side) return atk(w, side) + w.A:stage(w[side], "spAtk") end

  -- ------- the offer taken: it acts on the one that came in
  local w = fight(sim, { mine = { "BLASTOISE", "PIKACHU" }, foes = { "RATTATA", "GYARADOS" }, answer = "yes" })
  order(w, { "ASK", "sent out GYARADOS", "Go! PIKACHU", "GYARADOS's INTIMIDATE", "PIKACHU's ATTACK fell" },
    "switch taken: Intimidate once both are out")
  T.eq(atk(w, "player"), -1, V .. "switch taken: on the one that came in")
  T.eq(at(w, "BLASTOISE's ATTACK fell"), nil, V .. "switch taken: not on the one that left")
  w = fight(sim, { mine = { "BLASTOISE", "SALAMENCE" }, foes = { "RATTATA", "GYARADOS" }, answer = "yes" })
  order(w, { "Go! SALAMENCE", "SALAMENCE's INTIMIDATE", "GYARADOS's ATTACK fell", "GYARADOS's INTIMIDATE", "SALAMENCE's ATTACK fell" },
    "switch taken: both act, the faster first")
  T.eq(atk(w, "player") .. " " .. atk(w, "enemy"), "-1 -1", V .. "switch taken: on each other")
  w = fight(sim, { mine = { "BLASTOISE", "SALAMENCE" }, foes = { "RATTATA", "GYARADOS" }, answer = "yes",
    before = function(x) x.A:field().trickRoom = 4 end })
  order(w, { "Go! SALAMENCE", "GYARADOS's INTIMIDATE", "SALAMENCE's INTIMIDATE" }, "Trick Room: the slower first")

  -- ------- turned down, or not made
  w = fight(sim, { mine = { "BLASTOISE", "PIKACHU" }, foes = { "RATTATA", "GYARADOS" }, answer = "no" })
  order(w, { "ASK", "sent out GYARADOS", "GYARADOS's INTIMIDATE", "BLASTOISE's ATTACK fell" }, "no switch: on the one that stays")
  T.eq(atk(w, "player"), -1, V .. "no switch: once")
  w = fight(sim, { mine = { "BLASTOISE", "PIKACHU" }, foes = { "RATTATA", "GYARADOS" }, style = "SET" })
  order(w, { "sent out GYARADOS", "GYARADOS's INTIMIDATE", "BLASTOISE's ATTACK fell" }, "SET: as it comes in")
  T.eq(at(w, "ASK"), nil, V .. "SET: no offer")
  T.eq(atk(w, "player"), -1, V .. "SET: once")

  -- ------- both down
  w = fight(sim, { mine = { "GOLEM", "SALAMENCE" }, foes = { "RATTATA", "GYARADOS" }, down = "both" })
  order(w, { "SALAMENCE's INTIMIDATE", "GYARADOS's ATTACK fell", "GYARADOS's INTIMIDATE", "SALAMENCE's ATTACK fell" },
    "both down: both act, the faster first")
  T.check(math.max(at(w, "sent out GYARADOS") or 99, at(w, "Go! SALAMENCE") or 99) < (at(w, "INTIMIDATE") or 0),
    V .. "both down: once both are out")
  T.eq(atk(w, "player") .. " " .. atk(w, "enemy"), "-1 -1", V .. "both down: on each other")
  w = fight(sim, { mine = { "GOLEM", "GENESECT" }, foes = { "RATTATA", "GENESECT" }, down = "both" })
  T.eq(raised(w, "player") .. " " .. raised(w, "enemy"), "1 1", V .. "both down: Download reads the one that came in")

  -- ------- only the player's own down: nothing to wait for
  w = fight(sim, { mine = { "RATTATA", "GYARADOS" }, foes = { "BLASTOISE", "PIDGEOT" }, down = "mine" })
  order(w, { "Go! GYARADOS", "GYARADOS's INTIMIDATE", "BLASTOISE's ATTACK fell" }, "the player's next one acts as it comes in")
  T.eq(atk(w, "enemy"), -1, V .. "the player's next one: on the foe that stands")

  -- ------- the next turn acts for one still waiting
  -- (Gold's battle has begun already: as if its foe had yet to act)
  local function waiting()
    local x = sim.fresh({ mine = "BLASTOISE", foe = "GYARADOS" })
    local v = x.A:vol(x.battler("enemy"))
    v.entryHeld, v.abilityEntered, v.moreEntered = true, nil, nil
    x.A:setStage(x.battler("player"), "attack", 0)
    return x, v
  end
  local x, v = waiting()
  core:fire("switchedIn", x.A, { battler = x.battler("player") })
  T.eq(x.stage("player", "attack"), -1, V .. "one that waited acts as the other comes in")
  T.eq(v.entryHeld, nil, V .. "and waits no more")
  x, v = waiting()
  core.reenter(x.A, x.battler("enemy"))
  T.eq(x.stage("player", "attack"), 0, V .. "a change of ability does not make it act sooner")
  core:fire("turnStarted", x.A, {})
  T.eq(x.stage("player", "attack"), -1, V .. "at the latest at the next turn's start")

  -- ------- a battle's start: the faster first, whichever side it is on
  for _, pair in ipairs({ { "SALAMENCE", "GYARADOS" }, { "GYARADOS", "SALAMENCE" } }) do
    w = sim.fresh({ mine = pair[1], foe = pair[2] })
    core:fire("battleStarted", w.A, {})
    local first
    for _, line in ipairs(w.texts()) do first = first or flat(line):match("(%u+)'s INTIMIDATE") end
    T.eq(first, "SALAMENCE", V .. "battle start, " .. pair[1] .. " against " .. pair[2] .. ": the faster first")
  end

  if red then
    -- ------- Red gives the event before the line that sends the Pokemon out
    w = fight(sim, { mine = { "BLASTOISE", "PIKACHU" }, foes = { "RATTATA", "GYARADOS" }, run = function(x)
      x.battle:act(function() x.battle:executeAction(x.battle.enemy, x.battle.player, { special = "aiSwitch", index = 2 }) end)
    end })
    order(w, { "RATTATA!", "sent out GYARADOS", "GYARADOS's INTIMIDATE" }, "a trainer's own switch: after the line that sends it out")
    w = fight(sim, { mine = { "BLASTOISE", "GYARADOS" }, foes = { "PIDGEOT" }, run = function(x)
      x.battle:resolveSwitch(x.battle:playerPartyView()[2])
    end })
    order(w, { "Come back", "Go! GYARADOS", "GYARADOS's INTIMIDATE", "PIDGEOT's ATTACK fell" }, "the player's switch: after Go!")
    w = fight(sim, { mine = { "BLASTOISE", "KYOGRE" }, foes = { "RATTATA", "PIDGEOT" }, answer = "yes",
      before = function(x) x.A:setItem(x.battle:playerPartyView()[2], "BLUE_ORB") end })
    order(w, { "Go! KYOGRE", "Primal Reversion" }, "Primal Reversion: after Go!")
    w = fight(sim, { mine = { "BLASTOISE", "PIKACHU" }, foes = { "RATTATA", "ZOROARK", "PIDGEOT" }, answer = "no" })
    T.check(at(w, "sent out PIDGEOT") and not at(w, "sent out ZOROARK"), V .. "Illusion: sent out under the name it takes")
    w = fight(sim, { mine = { "BLASTOISE", "PIKACHU" }, foes = { "RATTATA", "PIDGEOT" }, answer = "yes",
      before = function(x) x.A:side("enemy").hazards = { rocks = 1 } end })
    order(w, { "sent out PIDGEOT", "Pointed stones dug into" }, "hazards: after the line that sends it out")
  else
    -- ------- Gold works the whole turn out before it asks
    w = fight(sim, { mine = { "BLASTOISE", "PIKACHU" }, foes = { "RATTATA", "TYRANITAR" }, answer = "yes" })
    T.eq(at(w, "hits BLASTOISE"), nil, V .. "Sand Stream: not on the one that leaves")
    order(w, { "Go! PIKACHU", "TYRANITAR's SAND STREAM" }, "Sand Stream: once both are out")
    T.eq(w.A:weather(), "sand", V .. "Sand Stream: the sandstorm blows")
    w = fight(sim, { mine = { "BLASTOISE", "PIKACHU" }, foes = { "RATTATA", "GYARADOS" }, answer = "no", sand = true, hp = 3 })
    order(w, { "sent out GYARADOS", "BLASTOISE fainted", "Go! PIKACHU", "GYARADOS's INTIMIDATE", "PIKACHU's ATTACK fell" },
      "the sandstorm takes the player's one: the foe acts on the next")
    T.eq(w.player.species .. " " .. atk(w, "player"), "PIKACHU -1", V .. "on the next, once")
  end
  sim.release()
end

for _, version in ipairs(H.versions()) do suite(version) end
T.finish("national_dex_gen3 Gen 1/2 arrivals")
