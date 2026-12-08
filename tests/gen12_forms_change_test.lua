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
    if gen == 2 then require("src.core.gen2.Clock").setTime(save, h, 0) else fakeHour = h end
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
  -- ================= the other forms (data/form_changes.lua) =================
  setHour(12)
  local Gf = sim.api._forms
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
  end

  fakeHour = nil
  sim.release()
end

local versions = {}
for i = 1, #arg do versions[#versions + 1] = arg[i] end
if #versions == 0 then versions = { "red", "yellow", "gold", "crystal" } end
for _, v in ipairs(versions) do run(v) end
T.finish("national_dex_gen3 Gen 1/2 form changes")
