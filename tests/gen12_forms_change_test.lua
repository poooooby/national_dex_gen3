-- Standalone: luajit mods/national_dex_gen3/tests/gen12_forms_change_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
--
-- Form changes that are not evolutions (src/forms/, data/form_changes.lua) on Gen 1 / Gen 2:
-- Shaymin and the Gracidea through each game's own item code; what refuses it; what turns Sky
-- Forme back (the PC, the Day Care, night, a freeze outside and inside a battle); and the battle
-- presenter's other scopes, which never reach the saved Pokemon.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

-- the device clock (the mod's sandbox takes its os.date when it loads: the stand-in goes in first)
local fakeHour
do
  local realDate = os.date
  os.date = function(fmt, ...)
    local t = realDate(fmt, ...)
    if fakeHour and type(t) == "table" then t.hour, t.min = fakeHour, 0 end
    return t
  end
end

local LAND, SKY, ITEM = "SHAYMIN", "SHAYMIN_SKY", "GRACIDEA"

local function run(version)
  local gen = H.GENERATION[version]
  local sim = H.sim(version)
  local r, data = sim.run, sim.data
  T.eq(#r.errors, 0, version .. ": loads clean (" .. tostring(r.errors[1]) .. ")")
  local save
  if gen == 1 then
    save = require("src.core.Game").save
  else
    save = { party = {}, boxes = {}, inventory = {}, pokedex = { seen = {}, owned = {}, caught = {} },
      player = { id = 7 } }
  end
  save.pokedex = save.pokedex or { seen = {}, owned = {}, caught = {} }
  local g = { data = data, save = save }
  g.mods = r.loader
  r.loader.game = g
  r.loader.events:emit("game.ready", { game = g })
  local function setHour(h)
    -- (both clocks: Gold reads its own or the device's, as the Clock Source option says)
    if gen == 2 then require("src.core.gen2.Clock").setTime(save, h, 0) end
    fakeHour = h
  end
  local evolved = 0
  r.loader.events:on("pokemon.evolved", function() evolved = evolved + 1 end)

  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local function make(id, lv) return Mon.new(data, id, lv or 40) end
  local function maxHp(m) return gen == 1 and m.stats.hp or m.maxHp end
  local FRZ = gen == 1 and "FRZ" or "freeze"
  local use
  if gen == 1 then
    local ItemEffects = require("src.inventory.ItemEffects")
    use = function(m) return (ItemEffects.use(data, save, ITEM, m)) == "kept" end
  else
    local rec = require("src.core.gen2.ItemEffects").recordFor(ITEM, data)
    T.check(rec ~= nil and rec.needsTarget, version .. ": the Gracidea is used on a Pokemon")
    use = function(m, battle)
      local out = rec.use({ mon = m, item = ITEM, data = data, battle = battle })
      return out.used and out.keep == true
    end
  end
  T.check(data.items[ITEM] ~= nil, version .. ": the Gracidea is an item")
  T.check(data.pokemon[SKY] ~= nil and data.pokemon[LAND] ~= nil, version .. ": both Formes are species")

  -- the evolution machine sells it
  local V = sim.api and sim.api._vending
  if V then
    local sold = false
    for _, entry in ipairs(V.machines) do
      if entry.m.id == "evo" then
        for _, tab in ipairs(V.stock(entry.m, data)) do
          for _, e in ipairs(tab.entries) do if e.id == ITEM then sold = e.price > 0 end end
        end
      end
    end
    T.check(sold, version .. ": the EVO EXPRESS machine sells the Gracidea")
  end

  -- ---- the Gracidea
  setHour(12)
  local m = make(LAND)
  local landSpeed = m.stats.speed
  local dvsBefore, movesBefore = {}, {}
  for k, v in pairs(m.dvs or {}) do dvsBefore[k] = v end
  for i, mv in ipairs(m.moves or {}) do movesBefore[i] = type(mv) == "table" and (mv.id or mv.move) or mv end
  m.hp = maxHp(m) - 20
  save.party = { m }
  T.check(use(m), version .. ": by day the Gracidea works on Land Forme")
  T.eq(m.species, SKY, version .. ": it is Sky Forme")
  T.check(m.stats.speed > landSpeed, version .. ": with Sky Forme's stats")
  T.eq(m.hp, maxHp(m) - 20, version .. ": its lost HP is kept")
  T.eq(evolved, 0, version .. ": no evolution happened")
  T.eq(m.nickname, nil, version .. ": no nickname was given")
  -- its DVs and the moves it knows are its own; what it learns from here on is the Forme's
  T.check(next(dvsBefore) ~= nil, version .. ": (it has DVs)")
  for k, v in pairs(dvsBefore) do T.eq(m.dvs[k], v, version .. ": the " .. k .. " DV is unchanged") end
  for i, id in ipairs(movesBefore) do
    local mv = m.moves[i]
    T.eq(type(mv) == "table" and (mv.id or mv.move) or mv, id, version .. ": move " .. i .. " is still known")
  end
  T.eq(#m.moves, #movesBefore, version .. ": (no move added or lost)")
  local function learnsAt(id, level)
    for _, e in ipairs(data.pokemon[id].learnset or data.pokemon[id].levelMoves or {}) do
      if (e.level or e[1]) == level then return e.move or e[2] end
    end
  end
  T.eq(learnsAt(LAND, 28), "SYNTHESIS", version .. ": Land Forme learns Synthesis at 28")
  T.eq(learnsAt(SKY, 28), "QUICK_ATTACK", version .. ": Sky Forme learns Quick Attack there")
  T.check(learnsAt(SKY, 64) ~= nil and learnsAt(SKY, 64) ~= learnsAt(LAND, 64),
    version .. ": and its own move at 64 (" .. tostring(learnsAt(LAND, 64)) .. " -> " .. tostring(learnsAt(SKY, 64)) .. ")")
  T.check(learnsAt(SKY, 91) ~= nil and learnsAt(SKY, 91) ~= learnsAt(LAND, 91),
    version .. ": and at 91 (" .. tostring(learnsAt(LAND, 91)) .. " -> " .. tostring(learnsAt(SKY, 91)) .. ")")
  local dex = save.pokedex
  T.check((dex.caught and dex.caught[SKY]) or (dex.owned and dex.owned[SKY]), version .. ": the Pokedex has Sky Forme")
  T.check(not use(m), version .. ": nothing on a Sky Forme")
  local other = make("PIDGEY")
  T.check(not use(other), version .. ": nothing on another Pokemon")
  T.eq(other.species, "PIDGEY", version .. ": (it stays as it is)")
  setHour(23)
  local night = make(LAND)
  T.check(not use(night), version .. ": not at night")
  setHour(12)
  local frozen = make(LAND)
  frozen.status = FRZ
  T.check(not use(frozen), version .. ": not on a frozen Shaymin")
  frozen.status = nil
  T.check(use(frozen), version .. ": thawed, it works")
  if gen == 2 then
    T.check(not use(make(LAND), {}), version .. ": not in a battle")
  end

  -- a Sky Forme to work with, and the Speed it had as Land Forme (DVs differ from one to the next)
  local function sky()
    local s = make(LAND)
    local speed = s.stats.speed
    assert(use(s), "a Sky Forme to work with")
    return s, speed
  end
  local filler = make("PIDGEY")

  -- ---- the PC
  local a, aSpeed = sky()
  if gen == 1 then
    require("src.world.PikachuFollower").modifyHappiness(save, "DEPOSITED", a)
  else
    require("src.core.gen2.Boxes").enterBox(a, data)
    T.eq(a.hp, a.maxHp, version .. ": (the box holds it at Land Forme's full HP)")
  end
  T.eq(a.species, LAND, version .. ": the PC turns it back")
  T.eq(a.stats.speed, aSpeed, version .. ": (with Land Forme's stats)")
  local b = sky()
  save.boxes = save.boxes or {}
  save.boxes[1] = save.boxes[1] or {}
  table.insert(save.boxes[1], b)
  r.loader.events:emit("save.writing", { save = save })
  T.eq(b.species, LAND, version .. ": a Sky Forme found in a box when saving is put right")

  -- ---- the Day Care
  local c = sky()
  if gen == 1 then
    save.party = { filler }
    save.daycare = { mon = c, steps = 0 }
    r.loader.events:emit("map.entered", {})
    T.eq(c.species, LAND, version .. ": the Day Care gentleman's Pokemon is Land Forme")
    local d = sky()
    save.modData = save.modData or {}
    save.modData.national_dex_gen3 = save.modData.national_dex_gen3 or {}
    save.modData.national_dex_gen3.breeding = { lady = d }
    r.loader.events:emit("map.entered", {})
    T.eq(d.species, LAND, version .. ": and so is the Day Care Lady's")
    save.daycare, save.modData.national_dex_gen3.breeding = nil, nil
  else
    save.party = { filler, c }
    require("src.core.gen2.Breeding").deposit(data, save, "man", 2, {})
    T.eq(c.species, LAND, version .. ": the Day Care turns it back")
    save.dayCare = nil
  end

  -- ---- night and status outside a battle
  local e = sky()
  save.party = { filler, e }
  r.loader.events:emit("map.entered", {})
  T.eq(e.species, SKY, version .. ": by day it stays Sky Forme")
  setHour(22)
  for _ = 1, 7 do r.loader.events:emit("world.stepped", {}) end
  T.eq(e.species, SKY, version .. ": (the night is checked every few steps)")
  r.loader.events:emit("world.stepped", {})
  T.eq(e.species, LAND, version .. ": walking into the night turns it back")
  setHour(12)
  local f = sky()
  save.party = { f }
  setHour(2)
  r.loader.events:emit("save.loaded", {})
  T.eq(f.species, LAND, version .. ": a save loaded at night turns it back")
  setHour(12)
  local h = sky()
  save.party = { h }
  h.status = FRZ
  r.loader.events:emit("battle.ended", {})
  T.eq(h.species, LAND, version .. ": frozen after a battle: Land Forme")
  local i = sky()
  save.party = { i }
  i.hp = 0
  r.loader.events:emit("battle.ended", {})
  T.eq(i.species, SKY, version .. ": fainting does not end it")

  -- ---- inside a battle: a freeze
  local Present = H.module(gen == 1 and "src/forms/battle_red.lua" or "src/forms/battle_gold.lua")
  local w = sim.fresh({ mine = LAND, foe = "RATTATA", party = { "PIDGEY" } })
  local mine = w.mon("player")
  local mineSpeed = mine.stats.speed
  assert(use(mine), "Sky Forme in battle")
  if gen == 1 then
    -- (the battler is built from the Pokemon: build it again as Sky Forme)
    w = sim.fresh({ mine = LAND, foe = "RATTATA", party = { "PIDGEY" }, setup = nil })
    mine = w.mon("player")
    mine.species = SKY
    mine.stats = require("src.pokemon.Stats").calc(data.pokemon[SKY], mine.level, mine.dvs, mine.statExp)
    mine.hp = mine.stats.hp
    local BattleState = require("src.battle.BattleState")
    w.battle.player = BattleState.makeBattler(data, mine, true, save)
    local pb = w.battle.player
    T.eq(pb.def, data.pokemon[SKY], version .. ": Sky Forme goes into battle as it is")
    require("src.battle.StatusRegistry").inflict(w.battle, pb, "FRZ", {})
    T.eq(mine.status, "FRZ", version .. ": (frozen)")
    r.loader.events:emit("battle.turn_ended", { battle = w.battle, turn = 1 })
    T.eq(mine.species, LAND, version .. ": frozen in battle, the Pokemon is Land Forme when the turn ends")
    T.eq(pb.def, data.pokemon[SKY], version .. ": (the battler changes with its line, not before)")
    w.flush()
    T.eq(pb.def, data.pokemon[LAND], version .. ": the battler is Land Forme")
    T.eq(pb.curStats, mine.stats, version .. ": with the Pokemon's stats")
    T.eq(#pb.curTypes, #data.pokemon[LAND].types, version .. ": and types")
    local said = false
    for _, t in ipairs(w.texts()) do if tostring(t):find("changed Forme", 1, true) then said = true end end
    T.check(said, version .. ": with its line")

    -- the other scopes: on the battler / the battle only
    local w2 = sim.fresh({ mine = LAND, foe = "RATTATA", party = { "PIDGEY" } })
    local mon2, b2 = w2.mon("player"), w2.battler("player")
    Present.install({ mod = { events = { on = function() end } }, require = require, forms = function() return nil end })
    T.check(Present.show(w2.battle, b2, SKY, "It changed!", { scope = "active" }), version .. ": an active form is shown")
    w2.flush()
    T.eq(b2.def, data.pokemon[SKY], version .. ": the battler is the form")
    T.eq(mon2.species, LAND, version .. ": the Pokemon is not")
    T.check(b2.curStats.speed > mon2.stats.speed, version .. ": the form's stats are the battler's")
    T.eq(b2.curStats.hp, mon2.stats.hp, version .. ": (its HP stays its own)")
    -- its cry and its Super Game Boy palette are the form's while it is shown
    T.eq(Present.cryAs(LAND), SKY, version .. ": the battler's cry is the form's")
    T.eq(Present.cryAs("PIDGEY"), nil, version .. ": (no other cry changes)")
    local heard
    local Sound = require("src.core.Sound")
    local hubCry = rawget(Sound, "__ndxFormCry")
    T.check(hubCry ~= nil, version .. ": the cry wrap is in")
    local pals = { [2] = "own", [3] = "foe" }
    local PaletteFX = require("src.render.PaletteFX")
    local monPal = PaletteFX.monPal
    PaletteFX.monPal = function(_, species) heard = species; return "form:" .. tostring(species) end
    Present.palettes(w2.battle, pals)
    PaletteFX.monPal = monPal
    T.eq(heard, SKY, version .. ": the palette asked for is the form's")
    T.eq(pals[2], "form:" .. SKY, version .. ": on the player's picture")
    T.eq(pals[3], "foe", version .. ": (the foe's is its own)")
    T.check(Present.restore(w2.battle, b2, "It changed back!"), version .. ": and put back")
    w2.flush()
    T.eq(Present.cryAs(LAND), nil, version .. ": (its cry is its own again)")
    T.eq(b2.def, data.pokemon[LAND], version .. ": (the battler is the base again)")
    T.eq(b2.curStats, mon2.stats, version .. ": (with its own stats)")
    Present.show(w2.battle, b2, SKY, nil, { scope = "battle" })
    w2.flush()
    T.eq(w2.battle.__ndxForms[mon2], SKY, version .. ": a form held for the battle is remembered by Pokemon")
    T.eq(mon2.species, LAND, version .. ": and still not on the Pokemon")
  else
    local battle = w.battle
    T.eq(mine.species, SKY, version .. ": Sky Forme goes into battle as it is")
    T.check(battle:applyStatus(mine, "freeze"), version .. ": (frozen)")
    T.eq(mine.species, LAND, version .. ": frozen in battle, it is Land Forme")
    T.eq(mine.stats.speed, mineSpeed, version .. ": with Land Forme's stats")
    local shown, said = false, false
    for _, ev in ipairs(battle.events or {}) do
      if ev.kind == "transform" and ev.from == SKY and ev.species == LAND then
        shown = true
        said = tostring(ev.text):find("changed Forme", 1, true) ~= nil
      end
    end
    T.check(shown, version .. ": the screen is told (a transform event, Sky -> Land)")
    T.check(said, version .. ": with its line")

    local w2 = sim.fresh({ mine = LAND, foe = "RATTATA", party = { "PIDGEY" } })
    local mon2, battle2 = w2.mon("player"), w2.battle
    local own = mon2.stats.speed
    Present.install({ mod = { events = { on = function() end } }, require = require, forms = function() return nil end })
    T.check(Present.show(battle2, mon2, SKY, "It changed!", { scope = "active" }), version .. ": an active form is shown")
    T.eq(mon2.species, SKY, version .. ": the battle's Pokemon is the form")
    T.check(mon2.stats.speed > own, version .. ": with the form's stats")
    T.eq(mon2.volatile.preTransform.species, LAND, version .. ": its own species is kept for the way out")
    battle2:clearVolatile(mon2)
    T.eq(mon2.species, LAND, version .. ": switching out puts it back (the engine's own way)")
    T.eq(mon2.stats.speed, own, version .. ": with its own stats")
    Present.show(battle2, mon2, SKY, "It changed!", { scope = "active" })
    T.check(Present.restore(battle2, mon2, "It changed back!"), version .. ": and put back by hand")
    T.eq(mon2.species, LAND, version .. ": (the base again)")
    Present.show(battle2, mon2, SKY, nil, { scope = "battle" })
    T.eq(battle2.__ndxForms[mon2], SKY, version .. ": a form held for the battle is remembered by Pokemon")
    battle2:endBattle("win")
    T.eq(mon2.species, LAND, version .. ": the battle's end puts it back")
  end
  -- Crowned Zacian's Iron Head is Behemoth Blade, on the battle's side only
  do
    local forms = function() return sim.api._forms.forms() end
    local moveId = function(n) return ({ [442] = "IRON_HEAD", [781] = "BEHEMOTH_BLADE" })[n] end
    T.check(data.moves.BEHEMOTH_BLADE ~= nil and data.moves.BEHEMOTH_BASH ~= nil, version .. ": Behemoth Blade and Bash are moves")
    T.eq(data.moves.BEHEMOTH_BLADE and data.moves.BEHEMOTH_BLADE.power, 100, version .. ": (power 100)")
    local w3 = sim.fresh({ mine = "ZACIAN", foe = "RATTATA", party = { "PIDGEY" } })
    local mon3 = w3.mon("player")
    Present.install({ mod = { events = { on = function() end } }, require = require, forms = forms, moveId = moveId })
    if gen == 1 then
      local b3 = w3.battler("player")
      mon3.moves = { { id = "TACKLE", pp = 35 }, { id = "IRON_HEAD", pp = 15 } }
      b3.curMoves = mon3.moves
      Present.show(w3.battle, b3, "ZACIAN_CROWNED", nil, { scope = "battle" })
      w3.flush()
      T.eq(b3.curMoves[2].id, "BEHEMOTH_BLADE", version .. ": Crowned, its Iron Head is Behemoth Blade")
      T.eq(b3.curMoves[2].pp, 5, version .. ": with Behemoth Blade's PP")
      T.eq(b3.curMoves[1], mon3.moves[1], version .. ": its other moves are its own")
      T.eq(mon3.moves[2].id, "IRON_HEAD", version .. ": the Pokemon still knows Iron Head")
      Present.restore(w3.battle, b3, nil)
      w3.flush()
      T.eq(b3.curMoves, mon3.moves, version .. ": put back, its own moves")
    else
      local own = { { id = "TACKLE", pp = 35, maxPp = 35 }, { id = "IRON_HEAD", pp = 15, maxPp = 15 } }
      mon3.moves = own
      Present.show(w3.battle, mon3, "ZACIAN_CROWNED", nil, { scope = "battle", quiet = true })
      T.eq(mon3.moves[2].id, "BEHEMOTH_BLADE", version .. ": Crowned, its Iron Head is Behemoth Blade")
      T.eq(mon3.moves[2].pp, 5, version .. ": with Behemoth Blade's PP")
      T.eq(mon3.moves[1], own[1], version .. ": its other moves are its own")
      w3.battle:endBattle("win")
      T.eq(mon3.moves, own, version .. ": the battle's end gives its own moves back")
      T.eq(own[2].id, "IRON_HEAD", version .. ": Iron Head among them")
      T.eq(own[2].pp, 15, version .. ": with its PP")
    end
    Present.install({ mod = { events = { on = function() end } }, require = require, forms = function() return nil end })
  end
  -- ================= the other forms (data/form_changes.lua) =================
  setHour(12)
  local Gf = sim.api._forms
  -- (the Catalog's and the Grooming Clippers' list is switched off: the checks below step through)
  if sim.api._formsFx then sim.api._formsFx.choose = nil end
  local today = 1000
  Gf.day = function() return today end
  local rulesData = H.module("data/form_changes.lua")
  local itemId = {}
  for _, it in ipairs(rulesData.items) do itemId[it.slug] = it.id end
  local function useItem(slug, m)
    local id = itemId[slug]
    if gen == 1 then
      local out = require("src.inventory.ItemEffects").use(data, save, id, m)
      return out == "kept" or out == "consumed", out
    end
    local rec = require("src.core.gen2.ItemEffects").recordFor(id, data)
    local out = rec.use({ mon = m, item = id, data = data })
    return out.used == true, out.keep and "kept" or "consumed"
  end
  local function hold(m, slug)
    local id = slug and slug:upper():gsub("%-", "_") or nil
    if gen == 1 then
      m.extra = m.extra or {}
      m.extra.national_dex_gen3 = m.extra.national_dex_gen3 or {}
      m.extra.national_dex_gen3.item = id
    else
      m.item = id
    end
  end
  local function knows(m, id)
    for _, slot in ipairs(m.moves or {}) do if slot.id == id then return true end end
    return false
  end
  for _, r in ipairs(rulesData.rules) do
    T.check(data.pokemon[r.base] ~= nil and data.pokemon[r.form] ~= nil, version .. ": " .. r.form .. " and its base are species")
    local c = r.change
    if c.item then T.check(data.items[itemId[c.item]] ~= nil, version .. ": " .. c.item .. " is an item") end
    for _, slug in ipairs(type(c.held) == "table" and c.held or { c.held }) do
      T.check(data.items[(slug:upper():gsub("%-", "_"))] ~= nil, version .. ": the held item " .. slug .. " is an item")
    end
  end

  -- the Reveal Glass, either way
  local torn = make("TORNADUS")
  save.party = { torn }
  local okT, keptT = useItem("reveal-glass", torn)
  T.check(okT, version .. ": the Reveal Glass works")
  T.eq(keptT, "kept", version .. ": and is kept")
  T.eq(torn.species, "TORNADUS_THERIAN", version .. ": Therian Forme")
  setHour(23); Gf.tick(); setHour(12)
  T.eq(torn.species, "TORNADUS_THERIAN", version .. ": night does not end it")
  T.check(useItem("reveal-glass", torn), version .. ": the Glass again")
  T.eq(torn.species, "TORNADUS", version .. ": Incarnate Forme")
  T.check(not useItem("reveal-glass", make("PIDGEY")), version .. ": nothing on a Pidgey")

  -- Hoopa: three days
  local hoopa = make("HOOPA")
  save.party = { hoopa }
  T.check(useItem("prison-bottle", hoopa), version .. ": the Prison Bottle works")
  T.eq(hoopa.species, "HOOPA_UNBOUND", version .. ": Hoopa Unbound")
  today = 1002; Gf.tick()
  T.eq(hoopa.species, "HOOPA_UNBOUND", version .. ": still Unbound two days later")
  today = 1003; Gf.tick()
  T.eq(hoopa.species, "HOOPA", version .. ": Confined on the third day")

  -- Oricorio's Nectars
  local ori = make("ORICORIO")
  save.party = { ori }
  local okN, keptN = useItem("yellow-nectar", ori)
  T.check(okN, version .. ": the Yellow Nectar works")
  T.eq(keptN, "consumed", version .. ": and is used up")
  T.eq(ori.species, "ORICORIO_POM_POM", version .. ": Pom-Pom Style")
  T.check(useItem("purple-nectar", ori), version .. ": Purple on Pom-Pom")
  T.eq(ori.species, "ORICORIO_SENSU", version .. ": Sensu Style")
  T.check(useItem("red-nectar", ori), version .. ": Red on Sensu")
  T.eq(ori.species, "ORICORIO", version .. ": Baile Style")
  T.check(not useItem("red-nectar", ori), version .. ": Red does nothing to Baile")

  -- Rotom's Catalog
  local rotom = make("ROTOM")
  rotom.moves = { { id = "TACKLE", pp = 35 } }
  save.party = { rotom }
  T.check(useItem("rotom-catalog", rotom), version .. ": the Rotom Catalog works")
  T.eq(rotom.species, "ROTOM_HEAT", version .. ": Heat Rotom first")
  T.check(knows(rotom, "OVERHEAT"), version .. ": it learns Overheat")
  T.check(useItem("rotom-catalog", rotom), version .. ": again")
  T.eq(rotom.species, "ROTOM_WASH", version .. ": Wash Rotom")
  T.check(knows(rotom, "HYDRO_PUMP") and not knows(rotom, "OVERHEAT"), version .. ": Overheat gives way to Hydro Pump")
  for _, want in ipairs({ "ROTOM_FROST", "ROTOM_FAN", "ROTOM_MOW", "ROTOM" }) do
    T.check(useItem("rotom-catalog", rotom), version .. ": on to " .. want)
    T.eq(rotom.species, want, version .. ": " .. want)
  end
  T.eq(#rotom.moves, 1, version .. ": Rotom knows its own move only")

  -- held items
  local function holdCase(base, form, slug)
    local m2 = make(base)
    save.party = { m2 }
    hold(m2, slug); Gf.tick()
    T.eq(m2.species, form, version .. ": " .. base .. " holding the " .. slug)
    hold(m2, nil); Gf.tick()
    T.eq(m2.species, base, version .. ": " .. base .. " without it")
  end
  holdCase("GIRATINA", "GIRATINA_ORIGIN", "griseous-orb")
  holdCase("DIALGA", "DIALGA_ORIGIN", "adamant-crystal")
  holdCase("PALKIA", "PALKIA_ORIGIN", "lustrous-globe")
  holdCase("OGERPON", "OGERPON_HEARTHFLAME_MASK", "hearthflame-mask")
  holdCase("GENESECT", "GENESECT_DOUSE", "douse-drive")
  holdCase("ARCEUS", "ARCEUS_FIRE", "flame-plate")
  holdCase("ARCEUS", "ARCEUS_FAIRY", "pixie-plate")
  holdCase("SILVALLY", "SILVALLY_GHOST", "ghost-memory")
  local zac = make("ZACIAN")
  save.party = { zac }
  hold(zac, "rusted-sword"); Gf.tick()
  T.eq(zac.species, "ZACIAN", version .. ": Zacian with the Rusted Sword is the Hero outside a battle")
  T.eq(Gf.forms().enterRule(zac) and Gf.forms().enterRule(zac).form, "ZACIAN_CROWNED", version .. ": and Crowned entering one")

  -- Keldeo
  local kel = make("KELDEO")
  kel.moves = { { id = "TACKLE", pp = 35 } }
  save.party = { kel }
  Gf.tick()
  T.eq(kel.species, "KELDEO", version .. ": Keldeo is Ordinary")
  kel.moves[2] = { id = "SECRET_SWORD", pp = 10 }
  Gf.tick()
  T.eq(kel.species, "KELDEO_RESOLUTE", version .. ": Resolute knowing Secret Sword")
  table.remove(kel.moves, 2)
  Gf.tick()
  T.eq(kel.species, "KELDEO", version .. ": Ordinary without it")

  -- fusions
  local kyu, resh = make("KYUREM"), make("RESHIRAM")
  kyu.moves = { { id = "SCARY_FACE", pp = 10 }, { id = "GLACIATE", pp = 10 } }
  save.party = { kyu }
  T.check(not useItem("dna-splicers", kyu), version .. ": the DNA Splicers need a partner")
  save.party = { kyu, resh }
  T.check(useItem("dna-splicers", kyu), version .. ": Kyurem and Reshiram fuse")
  T.eq(kyu.species, "KYUREM_WHITE", version .. ": White Kyurem")
  T.eq(#save.party, 1, version .. ": Reshiram left the party")
  T.eq(kyu.extra.national_dex_gen3.fused, resh, version .. ": and is kept with Kyurem")
  T.check(knows(kyu, "FUSION_FLARE") and knows(kyu, "ICE_BURN"), version .. ": its moves became Fusion Flare and Ice Burn")
  save.party = { kyu, make("PIDGEY"), make("PIDGEY"), make("PIDGEY"), make("PIDGEY"), make("PIDGEY") }
  T.check(not useItem("dna-splicers", kyu), version .. ": no splitting with a full party")
  save.party = { kyu }
  T.check(useItem("dna-splicers", kyu), version .. ": the Splicers split them")
  T.eq(kyu.species, "KYUREM", version .. ": Kyurem")
  T.eq(save.party[2], resh, version .. ": Reshiram is back")
  T.check(knows(kyu, "SCARY_FACE") and knows(kyu, "GLACIATE"), version .. ": with its own moves")
  -- forms that follow the world: the season (Deerling, Sawsbuck) and the Grooming Clippers (Furfrou)
  do
    local deer, buck, able = make("DEERLING"), make("SAWSBUCK"), make("PIDGEY")
    save.party = { deer, buck, able }
    local season = Gf.season
    for _, row in ipairs({ { "summer", "_SUMMER" }, { "autumn", "_AUTUMN" }, { "winter", "_WINTER" }, { "spring", "" } }) do
      Gf.season = function() return row[1] end
      Gf.tick()
      T.eq(deer.species, "DEERLING" .. row[2], version .. ": Deerling in " .. row[1])
      T.eq(buck.species, "SAWSBUCK" .. row[2], version .. ": Sawsbuck in " .. row[1])
    end
    Gf.season = season
    -- Burmy: the map a battle starts on, for the one that was sent out
    do
      local out, bench = make("BURMY"), make("BURMY")
      save.party = { out, bench, able }
      local ground = Gf.ground
      Gf.ground = function() return "sandy" end
      local fake = { player = gen == 1 and { mon = out, isPlayer = true } or out }
      r.loader.events:emit("battle.started", { battle = fake })
      r.loader.events:emit("battle.ended", { battle = fake })
      T.eq(out.species, "BURMY_SANDY", version .. ": the Burmy that fought in a cave wears the Sandy Cloak")
      T.eq(bench.species, "BURMY", version .. ": the one on the bench keeps its cloak")
      Gf.ground = function() return "trash" end
      r.loader.events:emit("battle.started", { battle = { player = gen == 1 and { mon = able, isPlayer = true } or able } })
      r.loader.events:emit("battle.battler_switched", { battler = gen == 1 and { mon = bench, isPlayer = true } or bench })
      r.loader.events:emit("battle.ended", {})
      T.eq(bench.species, "BURMY_TRASH", version .. ": switched in indoors, it wears the Trash Cloak")
      T.eq(out.species, "BURMY_SANDY", version .. ": (the other, not in this battle, is unchanged)")
      Gf.ground = ground
    end
    -- the Ability Patch: Darmanitan's Zen Mode, and its own ability back
    do
      local mech = sim.api._mech
      local core = mech and mech.core
      local darm = make("DARMANITAN")
      save.party = { darm, able }
      local record = data.pokemon.DARMANITAN
      local own = core.abilityForMon(record, darm.dvs, darm)
      T.eq(core.hiddenFor(record), "ZENMODE", version .. ": Darmanitan's hidden ability is Zen Mode")
      T.check(useItem("ability-patch", darm), version .. ": the Ability Patch works on it")
      T.eq(core.abilityForMon(record, darm.dvs, darm), "ZENMODE", version .. ": its ability is Zen Mode")
      -- what another mod's screens read (WoobleOS's Hidden mark): hasHidden and traitsOf's ability
      local seen, traits = sim.api.abilities, sim.api.traitsOf
      T.check(seen and seen.hasHidden(darm) == true and not seen.hasHidden(able),
        version .. ": the API: its ability is its hidden one")
      local tr = traits and traits(darm, data)
      T.eq(tr and tr.ability, "ZENMODE", version .. ": traitsOf gives the hidden ability")
      T.check(tr and type(tr.abilityName) == "string" and tr.abilityName:upper() == "ZEN MODE",
        version .. ": and names it (" .. tostring(tr and tr.abilityName) .. ")")
      T.check(useItem("ability-patch", darm), version .. ": a second Patch works too")
      T.eq(core.abilityForMon(record, darm.dvs, darm), own, version .. ": its own ability is back")
      T.check(sim.api.abilities.hasHidden(darm) == false, version .. ": the API: no mark now")
      local back = sim.api.traitsOf and sim.api.traitsOf(darm, data)
      T.eq(back and back.ability, own, version .. ": traitsOf: its own ability")
    end
    -- Ash's Cap: Battle Bond on one Greninja
    do
      local core = sim.api._mech.core
      local api = sim.api.abilities
      local gren = make("GRENINJA")
      save.party = { gren, able }
      local record = data.pokemon.GRENINJA
      local own = core.abilityForMon(record, gren.dvs, gren)
      T.check(not useItem("ashs-cap", able), version .. ": Ash's Cap does nothing on another Pokemon")
      T.check(useItem("ashs-cap", gren), version .. ": Ash's Cap works on a Greninja")
      T.eq(core.abilityForMon(record, gren.dvs, gren), "BATTLEBOND", version .. ": its ability is Battle Bond")
      T.eq(core.abilityName("BATTLEBOND"), "BATTLE BOND", version .. ": named")
      T.check(api and api.hasBattleBond(gren), version .. ": the API says so")
      T.check(not useItem("ashs-cap", gren), version .. ": a second Cap does nothing")
      T.check(useItem("ability-patch", gren), version .. ": an Ability Patch switches to its own ability")
      T.eq(core.abilityForMon(record, gren.dvs, gren), own, version .. ": its own ability")
      T.check(useItem("ability-patch", gren), version .. ": and another back to its hidden one")
      T.eq(core.abilityForMon(record, gren.dvs, gren), "BATTLEBOND", version .. ": which is Battle Bond, not Protean")
      local prize = make("GRENINJA")
      T.check(api.giveBattleBond(prize) and api.hasBattleBond(prize), version .. ": the API gives a Greninja Battle Bond")
      T.check(not api.giveBattleBond(make("PIDGEY")), version .. ": and no other species")
    end
    local fur = make("FURFROU")
    save.party = { fur, able }
    T.check(useItem("grooming-clippers", fur), version .. ": the Grooming Clippers work on Furfrou")
    T.eq(fur.species, "FURFROU_HEART", version .. ": the Heart Trim")
    T.check(useItem("grooming-clippers", fur), version .. ": and again")
    T.eq(fur.species, "FURFROU_STAR", version .. ": the Star Trim")
    local day = Gf.day
    local today = Gf.day()
    Gf.day = function() return today + 5 end
    Gf.tick()
    T.eq(fur.species, "FURFROU", version .. ": five days later its fur has grown back")
    Gf.day = day
    Gf.forms().takeNotices()
  end

  -- a fusion leaves a Pokemon that can battle; a fused one is not released; a trade loses none
  do
    local Core = H.module("src/forms/core.lua")
    local k2, r2, able = make("KYUREM"), make("RESHIRAM"), make("PIDGEY")
    k2.hp = 0
    save.party = { k2, r2 }
    T.check(not useItem("dna-splicers", k2), version .. ": a fainted Kyurem does not take the only healthy Pokemon")
    T.check(#save.party == 2 and k2.species == "KYUREM", version .. ": (nothing changed)")
    save.party = { k2, r2, able }
    T.check(useItem("dna-splicers", k2), version .. ": with another healthy one it fuses")
    T.eq(Gf.forms().fused(k2), r2, version .. ": the partner is kept")
    if gen == 2 then
      local Boxes = require("src.core.gen2.Boxes")
      local ok, why = Boxes.releaseFromParty(save, 1)
      T.check(ok == false and why == Core.FUSED_STAYS, version .. ": the PC refuses to release a fused Pokemon")
      T.eq(save.party[1], k2, version .. ": (it is still in the party)")
      local ok2 = Boxes.releaseFromParty(save, 2)
      T.check(ok2 == true and #save.party == 1, version .. ": (another Pokemon is released as ever)")
      save.party[2] = able
    else
      local ListMenu = require("src.ui.ListMenu")
      local Boxes = require("src.pokemon.Boxes")
      local box = Boxes.active(save)
      local keep = {}
      for i, m in ipairs(box) do keep[i] = m end
      for i = #box, 1, -1 do box[i] = nil end
      box[1] = k2
      local chose, pushed = 0, 0
      local fake = { save = save, data = data, stack = { push = function() pushed = pushed + 1 end } }
      local captured
      local orig = rawget(ListMenu, "__ndxForms") and ListMenu.new
      local realNew = ListMenu.new
      -- (the wrap sits on ListMenu.new: hand it a list of the PC's release kind and take the
      -- choice handler it would give the screen)
      local opts2 = { kind = "pc_box_release", onChoose = function() chose = chose + 1 end }
      pcall(realNew, fake, nil, {}, opts2)
      opts2.onChoose({}, { index = 1 })
      T.check(chose == 0 and pushed == 1, version .. ": the PC refuses to release a fused Pokemon (" .. chose .. "/" .. pushed .. ")")
      box[1] = able
      opts2.onChoose({}, { index = 1 })
      T.eq(chose, 1, version .. ": (another Pokemon goes on to the release as ever)")
      for i = #box, 1, -1 do box[i] = nil end
      for i, m in ipairs(keep) do box[i] = m end
    end
    -- traded away: the partner comes back to the player; one received carries none
    save.party = { k2, able }
    local received = make("PIDGEY")
    received.extra = { national_dex_gen3 = { fused = make("ZEKROM") } }
    r.loader.events:emit("pokemon.received", { mon = received, from = "link" })
    T.eq(received.extra.national_dex_gen3.fused, nil, version .. ": a received Pokemon carries no partner")
    save.party = { received, able }
    r.loader.events:emit("trade.completed", { sent = k2, received = received })
    T.eq(save.party[3], r2, version .. ": the traded Kyurem's partner is back in the party")
    T.eq(Gf.forms().fused(k2), nil, version .. ": (and did not go with it)")
    -- a saved Pokemon in a form only a battle makes goes back to its base
    local blade = make("AEGISLASH_BLADE")
    save.party = { blade, able }
    r.loader.events:emit("map.entered", {})
    T.eq(blade.species, "AEGISLASH", version .. ": a Blade Aegislash in the party is Aegislash again")
    local school = make("WISHIWASHI_SCHOOL")
    save.boxes = save.boxes or {}
    save.boxes[1] = save.boxes[1] or {}
    table.insert(save.boxes[1], school)
    -- a boxed Pokemon's held item decides its form too
    local dia = make("DIALGA_ORIGIN")
    table.insert(save.boxes[1], dia)
    r.loader.events:emit("save.writing", { save = save })
    T.eq(school.species, "WISHIWASHI", version .. ": a boxed School Wishiwashi is Wishiwashi when the game saves")
    T.eq(dia.species, "DIALGA", version .. ": a boxed Origin Dialga holding nothing is Dialga")
    for i = #save.boxes[1], 1, -1 do
      if save.boxes[1][i] == school or save.boxes[1][i] == dia then table.remove(save.boxes[1], i) end
    end
  end
  local caly = make("CALYREX")
  caly.moves = { { id = "TACKLE", pp = 35 } }
  save.party = { caly, make("GLASTRIER") }
  T.check(useItem("reins-of-unity", caly), version .. ": the Reins of Unity work")
  T.eq(caly.species, "CALYREX_ICE", version .. ": Ice Rider Calyrex")
  T.check(knows(caly, "GLACIAL_LANCE"), version .. ": it learns Glacial Lance")

  -- ---- forms a battle makes (src/gen12/mech/abilities_more.lua through the presenters)
  if sim.fresh and sim.mech then
    local function speciesNow(w, side)
      local b = w.battler(side)
      if gen == 1 then return b.def and b.def.id or b.mon.species, b.mon.species end
      local pre = b.volatile and b.volatile.preTransform
      return b.species, pre and pre.species or b.species
    end
    local function as(w, side, ability) w.A:vol(w.battler(side)).ability = ability end
    local w = sim.fresh({ mine = "AEGISLASH", foe = "SNORLAX", level = 50 })
    as(w, "player", "STANCECHANGE")
    local shown, own = speciesNow(w, "player")
    T.eq(shown, "AEGISLASH", version .. ": Aegislash enters in Shield Forme")
    w.use("STRENGTH"); if w.flush then w.flush() end
    shown, own = speciesNow(w, "player")
    T.eq(shown, "AEGISLASH_BLADE", version .. ": attacking, it is Blade Forme")
    T.eq(own, "AEGISLASH", version .. ": the Pokemon itself stays Aegislash")
    local blade = data.pokemon.AEGISLASH_BLADE.baseStats or data.pokemon.AEGISLASH_BLADE
    T.check(w.A:stat(w.battler("player"), "attack") > w.A:stat(w.battler("player"), "defense"),
      version .. ": with Blade Forme's stats (Attack over Defense)")
    w.use("KINGS_SHIELD"); if w.flush then w.flush() end
    T.eq((speciesNow(w, "player")), "AEGISLASH", version .. ": King's Shield puts it back in Shield Forme")

    w = sim.fresh({ mine = "MELOETTA", foe = "SNORLAX", level = 50 })
    w.use("RELIC_SONG"); if w.flush then w.flush() end
    T.eq((speciesNow(w, "player")), "MELOETTA_PIROUETTE", version .. ": Relic Song makes Meloetta Pirouette Forme")
    w.use("RELIC_SONG"); if w.flush then w.flush() end
    T.eq((speciesNow(w, "player")), "MELOETTA", version .. ": and again, Aria Forme")

    w = sim.fresh({ mine = "MACHAMP", foe = "SNORLAX", level = 50 })
    as(w, "player", "STANCECHANGE")
    w.use("STRENGTH"); if w.flush then w.flush() end
    T.eq((speciesNow(w, "player")), "MACHAMP", version .. ": another Pokemon with Stance Change keeps its look")

    -- Water Shuriken: 2 to 5 hits, striking first; Ash-Greninja's always three
    do
      local row = data.moves.WATER_SHURIKEN
      T.check(row and tostring(row.effect):find("^NDX_M_") ~= nil, version .. ": Water Shuriken runs on the mechanics")
      local seen = {}
      for _ = 1, 12 do
        local ws = sim.fresh({ mine = "GRENINJA", foe = "SNORLAX", level = 20, foeLevel = 90 })
        ws.use("WATER_SHURIKEN"); if ws.flush then ws.flush() end
        local n = table.concat(ws.texts(), " | "):match("(%d) times")
        seen[tonumber(n) or 0] = true
      end
      T.check(not seen[0] and not seen[1], version .. ": Water Shuriken hits several times")
      local Pb = sim.api._formsBattle
      for _ = 1, 6 do
        local wa = sim.fresh({ mine = "GRENINJA", foe = "SNORLAX", level = 20, foeLevel = 90 })
        if gen == 1 then
          Pb.show(wa.battle, wa.battler("player"), "GRENINJA_ASH", nil, { scope = "battle" })
          wa.flush()
        else
          Pb.show(wa.battle, wa.mon("player"), "GRENINJA_ASH", nil, { scope = "battle", quiet = true })
        end
        T.eq((speciesNow(wa, "player")), "GRENINJA_ASH", version .. ": (Ash-Greninja)")
        wa.use("WATER_SHURIKEN"); if wa.flush then wa.flush() end
        local said = table.concat(wa.texts(), " | ")
        T.eq(said:match("(%d) times"), "3", version .. ": Ash-Greninja's Water Shuriken hits three times (" .. said .. ")")
      end
    end

    -- Tera Shift: Terapagos' Terastal Form as it comes in, its HP and Tera Shell with it
    do
      local core = sim.mech.core
      local function cameIn(wt)
        local ev = { battle = wt.battle, battler = wt.battler("player") }
        core:fire("switchedIn", wt.A, ev)
        if wt.flush then wt.flush() end
      end
      -- (every line said, Gold's form lines riding on their `transform` event)
      local function said(wt)
        local out = wt.texts()
        for _, ev in ipairs(gen == 2 and wt.battle.events or {}) do
          if ev.kind == "transform" and ev.text then out[#out + 1] = ev.text end
        end
        return table.concat(out, " | ")
      end
      local wt = sim.fresh({ mine = "TERAPAGOS", foe = "MACHAMP", level = 50 })
      local mon = wt.mon("player")
      local ownMax, hit
      if gen == 1 then
        ownMax = mon.stats.hp
        hit = math.max(1, math.floor(ownMax / 4))
        mon.hp = ownMax - hit
        cameIn(wt)
      else
        -- (Gold's battle brings it in as it starts: at full HP; its events held for the screen,
        -- which lets them go as it sends Terapagos out)
        T.check(wt.battle.__ndxHeld ~= nil, version .. ": the change made with the battle waits for the screen")
        sim.api._formsBattle.flush(wt.battle)
        local Mon = require("src.battle.gen2.Mon")
        ownMax = Mon.stats(data.pokemon.TERAPAGOS.baseStats, mon.dvs, mon.level, mon.statExp).hp
        hit = 0
      end
      T.eq((speciesNow(wt, "player")), "TERAPAGOS_TERASTAL", version .. ": Tera Shift: the Terastal Form as it comes in")
      T.eq(core.abilityOf(wt.A, wt.battler("player")), "TERASHELL", version .. ": with Tera Shell")
      local newMax = gen == 1 and mon.stats.hp or (mon.maxHp or mon.stats.hp)
      T.check(newMax > ownMax, version .. ": its max HP rises (" .. ownMax .. " -> " .. newMax .. ")")
      T.eq(mon.hp, newMax - hit, version .. ": and its HP with it")
      T.check(said(wt):find("Terastal Form", 1, true) ~= nil, version .. ": the line is said (" .. said(wt) .. ")")
      -- (back in again: no second line, no second gain)
      local before = mon.hp
      cameIn(wt)
      T.eq((speciesNow(wt, "player")), "TERAPAGOS_TERASTAL", version .. ": still Terastal coming back in")
      T.eq(mon.hp, before, version .. ": no more HP the second time")
      local _, n = said(wt):gsub("Terastal Form", "")
      T.eq(n, 1, version .. ": the line once")
      -- Tera Shell at full HP: a super-effective hit is not very effective
      local chop = wt.A:moveDef("KARATE_CHOP")
      local function mult() return core:fold("damageMult", 1, wt.A, wt.battler("enemy"), wt.battler("player"), chop) end
      mon.hp = newMax - 1
      local hurt = mult()
      mon.hp = newMax
      local full = mult()
      T.eq(math.floor(full / hurt * 100 + 0.5), 25, version .. ": Tera Shell: at full HP a super-effective hit lands as not very effective")
      -- the battle ends: its own max again
      local Runtime = require("src.mods.Runtime")
      Runtime.emit("battle.ended", { battle = wt.battle })
      local endMax = gen == 1 and mon.stats.hp or (mon.maxHp or mon.stats.hp)
      T.eq(endMax, ownMax, version .. ": after the battle its own max HP (" .. endMax .. ")")
      T.check(mon.hp <= ownMax, version .. ": and its HP no higher")
    end
  end

  fakeHour = nil
  sim.release()
end

local versions = {}
for i = 1, #arg do versions[#versions + 1] = arg[i] end
if #versions == 0 then versions = { "red", "yellow", "gold", "crystal" } end
for _, v in ipairs(versions) do run(v) end
T.finish("national_dex_gen3 Gen 1/2 form changes")
