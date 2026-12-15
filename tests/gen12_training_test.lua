-- Standalone: luajit mods/national_dex_gen3/tests/gen12_training_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
--
-- The newer Balls, Mints, Bottle Caps, Ability Capsule, feathers and Charms on Gen 1 / Gen 2
-- (src/training/gen12.lua, src/balls.lua, src/charms.lua) and Gold's wild held items.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

local fakeHour = 12
do
  local realDate = os.date
  os.date = function(fmt, ...)
    local t = realDate(fmt, ...)
    if fakeHour and type(t) == "table" then t.hour, t.min = fakeHour, 0 end
    return t
  end
end

local function run(version)
  local gen = H.GENERATION[version]
  local sim = H.sim(version)
  local r, data, api = sim.run, sim.data, sim.api
  local function check(v, text) T.check(v, version .. ": " .. text) end
  local function eq(a, b, text) T.eq(a, b, version .. ": " .. text) end
  eq(#r.errors, 0, "loads clean (" .. tostring(r.errors[1]) .. ")")
  local save
  if gen == 1 then
    save = require("src.core.Game").save
  else
    save = { party = {}, boxes = {}, inventory = {}, pokedex = { seen = {}, owned = {}, caught = {} }, player = { id = 7 } }
  end
  save.pokedex = { seen = {}, owned = {}, caught = {} }
  save.inventory = save.inventory or {}
  local g = { data = data, save = save }
  g.mods = r.loader
  r.loader.game = g
  r.loader.events:emit("game.ready", { game = g })
  local function setHour(h)
    if gen == 2 then require("src.core.gen2.Clock").setTime(save, h, 0) end
    fakeHour = h
  end
  setHour(12)

  local G = api._training
  check(type(G) == "table", "the module is there")
  if not G then return end
  local rows = H.module and H.module("data/training.lua").items or dofile("mods/national_dex_gen3/data/training.lua").items
  eq(#G.items, #rows, "every item is registered")
  for _, it in ipairs(rows) do check(data.items[it.id] ~= nil, it.id) end
  local core = api._mech.core
  local Core = core.trainingMarks
  check(core.markedFor == G.markedFor, "the stat sums ask it")

  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local FLAT = { attack = 8, defense = 8, speed = 8, special = 8, hp = 0 }
  local function refresh(m)
    if gen == 1 then m.stats = require("src.pokemon.Stats").calc(data.pokemon[m.species], m.level, m.dvs, m.statExp)
    else Mon.refreshStats(m, data) end
  end
  local function make(id, lv, dvs)
    local m = Mon.new(data, id, lv or 60)
    m.dvs = {}
    for k, v in pairs(dvs or FLAT) do m.dvs[k] = v end
    refresh(m)
    m.hp = gen == 1 and m.stats.hp or m.maxHp
    return m
  end
  local function maxHp(m) return gen == 1 and m.stats.hp or m.maxHp end
  local function stat(m, k)
    if k == "hp" then return maxHp(m) end
    if gen == 1 then return m.stats[k] end
    return m.stats[k] or m.stats[({ special = "specialAttack", spAtk = "specialAttack", spDef = "specialDefense" })[k] or k]
  end
  local byId = G.byId
  local function use(id, m)
    if gen == 1 then return (require("src.inventory.ItemEffects").use(data, save, id, m)) end
    local out = require("src.core.gen2.ItemEffects").recordFor(id, data).use({ mon = m, item = id, data = data })
    return out.used and "consumed" or "failed"
  end

  -- ---- Mints
  save.party = {}
  local m, plain = make("ABRA"), make("ABRA")
  save.party[1] = m
  local own = core.traits.natureIndex(m.dvs)
  local want = own == 10 and "ADAMANT_MINT" or "TIMID_MINT"
  eq(use(want, m), "consumed", "a Mint is used from the Bag")
  eq(Core.mint(m), want == "TIMID_MINT" and 10 or 3, "and is marked on the Pokemon")
  check(stat(m, "speed") ~= stat(plain, "speed") or stat(m, "attack") ~= stat(plain, "attack"), "its stats follow")
  eq(core.traits.natureIndex(m.dvs), own, "its own nature stays")
  for k, v in pairs(FLAT) do eq(m.dvs[k], v, "the " .. k .. " DV stays") end
  eq(stat(make("ABRA"), "speed"), stat(plain, "speed"), "another Pokemon's stats do not move")
  eq(use(want, m), "failed", "not twice")
  check(G.note(m) ~= nil, "the summary's line: " .. tostring(G.note(m)))

  -- ---- Bottle Caps
  local c = make("ABRA")
  save.party[1] = c
  local BEST = { attack = 15, defense = 15, speed = 15, special = 15, hp = 15 }
  local top = make("ABRA", 60, BEST)
  -- (the DVs also decide the nature: the trained sum keeps the Pokemon's own)
  local mint = core.traits.natureIndex(c.dvs)
  Core.bag(top, true).mint = mint
  save.party[2] = top
  refresh(top)
  eq((G.T.use(make("ABRA", 49), byId.BOTTLE_CAP, "speed")), false, "Lv. 50 or higher")
  check((G.T.use(c, byId.BOTTLE_CAP, "speed")), "a Bottle Cap trains Speed")
  eq(stat(c, "speed"), stat(top, "speed"), "Speed is that of a DV of 15")
  eq(stat(c, "attack"), stat(plain, "attack"), "Attack is as it was")
  eq(stat(c, "hp"), stat(plain, "hp"), "HP is as it was")
  c.hp = c.hp - 10
  local hp, max = c.hp, maxHp(c)
  eq(use("GOLD_BOTTLE_CAP", c), "consumed", "the gold one, from the Bag")
  for _, k in ipairs({ "hp", "attack", "defense", "speed", "special" }) do eq(stat(c, k), stat(top, k), "gold: " .. k) end
  if gen == 2 then eq(c.stats.specialDefense, top.stats.specialDefense, "gold: Sp. Def") end
  eq(c.hp, hp + maxHp(c) - max, "HP rises with the maximum")
  eq(c.dvs.speed, 8, "the DVs stay")
  eq(use("GOLD_BOTTLE_CAP", c), "failed", "nothing left")
  -- (a copy read from a save: the table is another one)
  do
    local copy = {}
    for k, v in pairs(c) do copy[k] = v end
    copy.dvs = {}
    for k, v in pairs(c.dvs) do copy.dvs[k] = v end
    save.party = { copy }
    r.loader.events:emit("save.loaded", { game = g })
    refresh(copy)
    eq(stat(copy, "speed"), stat(top, "speed"), "kept through a save")
    save.party = { make("ABRA") }
    save.boxes = gen == 1 and { [1] = { copy } } or { [1] = { copy } }
    r.loader.events:emit("save.loaded", { game = g })
    refresh(copy)
    eq(stat(copy, "speed"), stat(top, "speed"), "and in a box")
    save.boxes = {}
  end

  -- ---- the Ability Capsule
  do
    local a = make("ABRA")
    save.party = { a }
    local pair1, pair2 = core.abilityPair(data.pokemon.ABRA)
    check(pair1 and pair2 and pair1 ~= pair2, "Abra has two abilities")
    local before = core.abilityForMon(data.pokemon.ABRA, a.dvs, a)
    eq(use("ABILITY_CAPSULE", a), "consumed", "the Ability Capsule")
    local after = core.abilityForMon(data.pokemon.ABRA, a.dvs, a)
    check(before ~= after and after ~= nil, "another ability (" .. tostring(before) .. " -> " .. tostring(after) .. ")")
    eq(use("ABILITY_CAPSULE", a), "consumed", "and back")
    eq(core.abilityForMon(data.pokemon.ABRA, a.dvs, a), before, "its own")
  end

  -- ---- feathers
  do
    local f = make("ABRA")
    save.party = { f }
    eq(use("SWIFT_FEATHER", f), "consumed", "a Swift Feather")
    eq(f.statExp and f.statExp.speed, 1024, "four EVs of stat experience")
    f.statExp.speed = 65535
    eq(use("SWIFT_FEATHER", f), "failed", "full")
  end

  -- ---- Balls
  local balls = gen == 1 and data.balls or data.gen2Balls
  check(balls and balls.DUSK_BALL ~= nil, "the Balls are registered")
  local battle = { turn = 3 }
  local function mult(id, def, status, b)
    b = b or battle
    if gen == 1 then
      local ctx = { targetMon = { status = status }, targetDef = def or data.pokemon.RATTATA, battle = b,
        rateOverride = 40, vanillaAttempt = function() end }
      balls[id].attempt(ctx)
      return ctx.rateOverride / 40
    end
    return balls[id].specialty(40, { battle = b, mon = { status = status }, def = def or data.pokemon.RATTATA,
      status = status }) / 40
  end
  if gen == 1 then r.loader.events:emit("battle.turn_ended", { battle = battle }) end
  eq(mult("HEAL_BALL"), 1, "Heal Ball x1")
  eq(mult("DUSK_BALL"), 1, "Dusk Ball by day")
  setHour(23)
  eq(mult("DUSK_BALL"), 3, "Dusk Ball at night")
  setHour(12)
  eq(mult("QUICK_BALL"), 1, "Quick Ball later on")
  eq(mult("QUICK_BALL", nil, nil, { turn = 0 }), 5, "Quick Ball on the first turn")
  eq(mult("DREAM_BALL", nil, gen == 1 and "SLP" or "sleep"), 4, "Dream Ball on a sleeping one")
  eq(mult("DREAM_BALL"), 1, "Dream Ball on one awake")
  check(math.abs(mult("BEAST_BALL") - 0.1) < 0.001, "Beast Ball x0.1")
  eq(mult("BEAST_BALL", data.pokemon.NIHILEGO), 5, "Beast Ball on Nihilego")
  do
    local caught = make("RATTATA", 20)
    caught.hp, caught.status = 1, gen == 1 and "PSN" or "poison"
    r.loader.events:emit("pokemon.caught", { mon = caught, ball = "HEAL_BALL", battle = { data = data } })
    eq(caught.hp, maxHp(caught), "a Heal Ball heals")
    eq(caught.status, nil, "its status too")
  end
  -- thrown for real in a battle
  do
    local w = sim.fresh({ foe = "RATTATA", foeLevel = 5 })
    for _, id in ipairs(G.items) do
      if byId[id].kind == "ball" then
        local ok, res
        if gen == 1 then ok, res = pcall(w.battle.catchAttempt, w.battle, id)
        else ok, res = pcall(require("src.battle.gen2.Catching").attempt, { ball = id, mon = w.mon and w.mon("enemy"),
          catchRate = 255, def = data.pokemon.RATTATA, battle = w.battle, hp = 1, maxHp = 20, data = data }) end
        check(ok, id .. " is thrown without an error (" .. tostring(res) .. ")")
      end
    end
  end

  -- ---- Charms
  local C = G.charms
  eq(C.count(), 0, "nothing caught yet")
  local owned = gen == 1 and save.pokedex.owned or save.pokedex.caught
  local byDex = {}
  for id, def in pairs(data.pokemon) do local n = tonumber(def.dex); if n and n >= 1 and n <= 1025 then byDex[n] = id end end
  for n = 1, 500 do if byDex[n] then owned[byDex[n]] = true end end
  eq(C.count(), 500, "500 caught")
  local shown
  if gen == 1 then
    g.overworld = {}
    g.stack = { top = function() return g.overworld end, push = function(_, x) shown = x end }
  else
    g.stack = { top = function() return nil end }
    g.phase = "play"
    g.world = { showText = function(_, text) shown = text end }
  end
  C.markDirty()
  local got = {}
  for _ = 1, 4 do local it = C.tell(); got[#got + 1] = it and it.id end
  eq(table.concat(got, " "), "EXP_CHARM CATCHING_CHARM OVAL_CHARM", "three Charms, one a step")
  check(shown ~= nil, "with a line")
  check(not C.has("SHINY_CHARM"), "no Shiny Charm yet")
  for n = 501, 1025 do if byDex[n] then owned[byDex[n]] = true end end
  C.markDirty()
  eq((C.tell() or {}).id, "SHINY_CHARM", "the Shiny Charm at 1025")
  local R = require("src.mods.Runtime")
  eq(R.call("exp.gain", function() return 100 end, {}), 150, "Exp. Charm")
  if gen == 2 then eq(R.call("breeding.compatibility", function() return 50 end, {}), 128, "Oval Charm") end
  eq(C.oval(20), 40, "Oval Charm at the Day Care Lady's")
  do
    local n, realLuck = 0, C.luck
    C.luck = function() return true end
    local dvs = (gen == 1 and require("src.pokemon.Stats") or Mon).randomDVs(function(a, b) return b and a or 1 end)
    C.luck = realLuck
    check(dvs.defense == 10 and dvs.speed == 10 and dvs.special == 10, "Shiny Charm: shiny DVs")
    eq(dvs.hp, (dvs.attack % 2) * 8, "with the HP DV they give")
  end
  -- ---- wild items
  if gen == 2 then
    check((G.wild or 0) > 80, "newer species hold items in the wild (" .. tostring(G.wild) .. ")")
    local it = data.pokemon.MUNCHLAX and data.pokemon.MUNCHLAX.items
    eq(it and it[1], "LEFTOVERS", "Munchlax: Leftovers")
  end
  sim.release()
end

local versions = #arg > 0 and arg or { "red", "yellow", "gold", "crystal" }
for _, v in ipairs(versions) do run(v) end
T.finish("national_dex_gen3 training items on Gen 1/2 (" .. table.concat(versions, ", ") .. ")")
