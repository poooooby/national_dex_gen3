-- Natures and gender on Gen 1 / Gen 2.
--
-- Natures (both games): each Pokemon's nature comes from its DVs (a stable pick of the 25, so a
-- Pokemon keeps it for good and nothing new is saved), and raises one stat 10% and lowers another
-- 10% where the game works its stats out (Red Stats.calc, Gold Mon.stats). Red's one SPECIAL is
-- its Sp. Atk (Sp. Atk's factor); its Sp. Def is worked out here, never saved (Traits.spDef: the
-- species' base Sp. Def from data/gen12/battle.lua, the Special DV and stat experience, Gen 1's
-- formula, Sp. Def's factor), and the battle defends with it against special moves
-- (src/gen12/battle/red.lua). The party's stats are worked out again when a save loads, so
-- Pokemon from before this get theirs at once.
--
-- Gender: Gold's rule on both games (its Attack and Speed DVs against the species' ratio), Red
-- reading the ratios from data/gen12/battle.lua. core "gender" answers it (Attract, Captivate).

return function(core, opts)
  local gen, require, mod = opts.generation, opts.require, opts.mod
  local Traits = {}
  core.traits = Traits

  Traits.NATURES = { "HARDY", "LONELY", "BRAVE", "ADAMANT", "NAUGHTY", "BOLD", "DOCILE", "RELAXED",
    "IMPISH", "LAX", "TIMID", "HASTY", "SERIOUS", "JOLLY", "NAIVE", "MODEST", "MILD", "QUIET",
    "BASHFUL", "RASH", "CALM", "GENTLE", "SASSY", "CAREFUL", "QUIRKY" }
  local KEYS = { "attack", "defense", "speed", "spAtk", "spDef" }

  function Traits.natureIndex(dvs)
    if type(dvs) ~= "table" then return 0 end
    local s = dvs.special or dvs.specialAttack or 0
    return ((dvs.attack or 0) * 4096 + (dvs.defense or 0) * 256 + (dvs.speed or 0) * 16 + s) % 25
  end
  function Traits.nature(dvs) return Traits.NATURES[Traits.natureIndex(dvs) + 1] end
  -- the stat a battler's nature lowers (attack / defense / speed / spAtk / spDef), or nil
  core.natureDown = function(A, b)
    local i = Traits.natureIndex(A:dvs(b) or {})
    local up, down = math.floor(i / 5) + 1, i % 5 + 1
    if up == down then return nil end
    return KEYS[down]
  end
  -- What a Mint and a Bottle Cap did to the Pokemon these DVs belong to (src/training/gen12.lua):
  -- its marks, or nil
  function Traits.marks(dvs)
    local mon = core.markedFor and core.markedFor(dvs)
    local bag = mon and type(mon.extra) == "table" and mon.extra.national_dex_gen3
    return type(bag) == "table" and bag or nil
  end
  -- { stat = 1.1 / 0.9 } (empty for the five neutral natures); a Mint's nature in place of its own
  function Traits.mods(dvs)
    local marks = Traits.marks(dvs)
    local i = marks and tonumber(marks.mint) or Traits.natureIndex(dvs)
    local up, down = math.floor(i / 5) + 1, i % 5 + 1
    if up == down then return {} end
    return { [KEYS[up]] = 1.1, [KEYS[down]] = 0.9 }
  end
  function Traits.apply(stats, dvs, generation)
    local m = Traits.mods(dvs)
    if not next(m) or type(stats) ~= "table" then return stats end
    local function scale(key, k) if k and stats[key] then stats[key] = math.floor(stats[key] * k) end end
    scale("attack", m.attack)
    scale("defense", m.defense)
    scale("speed", m.speed)
    if generation == 1 then
      scale("special", m.spAtk)
    else
      scale("specialAttack", m.spAtk)
      scale("specialDefense", m.spDef)
    end
    return stats
  end

  -- The stats a Bottle Cap trained (`t`), from the sum with every DV at 15 (`full`)
  local FULL = { hp = 15, attack = 15, defense = 15, speed = 15, special = 15, specialAttack = 15, specialDefense = 15 }
  Traits.FULL = FULL
  function Traits.train(stats, t, full)
    for _, key in ipairs({ "hp", "attack", "defense", "speed" }) do
      if t[key] then stats[key] = full[key] end
    end
    if t.special then
      for _, key in ipairs({ "special", "specialAttack", "specialDefense" }) do
        if stats[key] then stats[key] = full[key] end
      end
    end
    return stats
  end

  -- Red: the Sp. Def a Pokemon defends with (nil when its species is unknown)
  function Traits.spDef(mon, data)
    if gen ~= 1 or type(mon) ~= "table" then return nil end
    local facts = core.facts or {}
    local r = data and data.pokemon and data.pokemon[mon.species]
    if not r then return nil end
    local base = r.baseSpecies and facts.formSpDef and facts.formSpDef[mon.species]
    base = base or (facts.spDef and facts.spDef[r.baseDex or r.dex or 0])
    if not base then return nil end
    local dvs, exp = mon.dvs or {}, mon.statExp or {}
    local ev = math.floor(math.min(255, math.ceil(math.sqrt(exp.special or 0))) / 4)
    local marks = Traits.marks(dvs)
    local dv = marks and type(marks.trained) == "table" and marks.trained.special and 15 or dvs.special or 0
    local v = math.floor(((base + dv) * 2 + ev) * (mon.level or 1) / 100) + 5
    local k = Traits.mods(dvs).spDef
    if k then v = math.floor(v * k) end
    return v
  end
  core.spDefOf = gen == 1 and function(A, b) return Traits.spDef(A:mon(b), A.battle and A.battle.data) end or nil
  -- Haze resets every stage, Sp. Def's too
  if gen == 1 then
    core:on("moveUsed", function(A, ev)
      local id = ev.moveId or (ev.move and ev.move.id)
      if id ~= "HAZE" then return end
      for _, side in ipairs({ "player", "enemy" }) do
        local b = A.battle and A.battle[side]
        if b then A:vol(b).spDefStage = nil end
      end
    end)
  end

  -- once per process (games switch in-process); applies only on the version this install is for
  local GameVersion = require("src.core.GameVersion")
  local version = GameVersion.get()
  local function on(hub) return hub.version == GameVersion.get() end
  if gen == 1 then
    local Stats = require("src.pokemon.Stats")
    local hub = Stats.__ndxNature
    if not hub then
      hub = {}
      Stats.__ndxNature = hub
      local calc = Stats.calc
      Stats.calc = function(speciesDef, level, dvs, statExp, ...)
        local out = calc(speciesDef, level, dvs, statExp, ...)
        if on(hub) then
          local Tr = hub.traits
          local marks = Tr.marks(dvs)
          if marks and type(marks.trained) == "table" then
            Tr.train(out, marks.trained, calc(speciesDef, level, Tr.FULL, statExp))
          end
          Tr.apply(out, dvs or {}, 1)
        end
        return out
      end
    end
    hub.version, hub.traits = version, Traits
  else
    local Mon = require("src.battle.gen2.Mon")
    local hub = Mon.__ndxNature
    if not hub then
      hub = {}
      Mon.__ndxNature = hub
      local stats = Mon.stats
      Mon.stats = function(baseStats, dvs, level, statExp, ...)
        local out = stats(baseStats, dvs, level, statExp, ...)
        if on(hub) then
          local Tr = hub.traits
          local marks = Tr.marks(dvs)
          if marks and type(marks.trained) == "table" then
            Tr.train(out, marks.trained, stats(baseStats, Tr.FULL, level, statExp))
          end
          Tr.apply(out, dvs or {}, 2)
        end
        return out
      end
    end
    hub.version, hub.traits = version, Traits
  end

  -- the party's stats again on load (a full Pokemon stays full)
  local function refresh(game)
    local data = game and game.data
    local party = game and game.save and game.save.party
    if not (data and type(party) == "table") then return end
    for _, mon in ipairs(party) do
      if type(mon) == "table" and mon.species and mon.dvs then
        local def = data.pokemon[mon.species]
        local oldMax = mon.stats and mon.stats.hp
        if gen == 1 and def and def.baseStats then
          mon.stats = require("src.pokemon.Stats").calc(def, mon.level or 1, mon.dvs, mon.statExp)
        elseif gen == 2 and def then
          require("src.battle.gen2.Mon").refreshStats(mon, data)
        end
        local max = mon.stats and mon.stats.hp
        if max and oldMax and mon.hp == oldMax then mon.hp = max end
        if max and mon.hp and mon.hp > max then mon.hp = max end
      end
    end
  end
  if mod then
    mod.events:on("save.loaded", function(ev)
      local game = (ev and ev.game) or mod.game
      pcall(refresh, game)
    end)
  end

  -- ------------------------------------------------------------------ gender
  local function ratioOf(A, b)
    local r = A:record(b)
    if r and r.genderRatio then return r.genderRatio end
    local facts = core.facts
    local dex = A:dex(b)
    local rate = facts and facts.genderRates and dex and facts.genderRates[dex]
    if rate == nil or rate < 0 then return 255 end
    if rate == 0 then return 0 end
    if rate == 8 then return 254 end
    return rate * 32 - 1
  end
  -- "M" / "F" / nil (genderless)
  function Traits.gender(ratio, dvs)
    if ratio == nil or ratio == 255 then return nil end
    if ratio == 0 then return "M" end
    if ratio == 254 then return "F" end
    return ((dvs.attack or 0) * 16 + (dvs.speed or 0)) <= ratio and "F" or "M"
  end
  core:on("gender", function(A, b) return Traits.gender(ratioOf(A, b), A:dvs(b)) end)
  core:on("nature", function(A, b) return Traits.nature(A:dvs(b)) end)

  -- Red: Attract (Gold runs its own): half the time an infatuated Pokemon can't move
  -- falls in love with `by` (Attract, Cute Charm): opposite genders, once, never Oblivious or behind an Aroma
  -- Veil. Gold keeps its own state
  function core.infatuate(A, b, by)
    local gb, go = core:ask("gender", A, b), core:ask("gender", A, by)
    local id = core:ask("ability", A, b)
    if not gb or not go or gb == go or A:hp(b) <= 0 or id == "OBLIVIOUS" or id == "AROMAVEIL" then return false end
    if A.gen == 2 then
      local v = A.battle:volatile(b)
      if v.attract then return false end
      v.attract = true
    else
      if A:vol(b).attract then return false end
      A:vol(b).attract = by
    end
    A:say(A:text("%s fell in love!", A:name(b)))
    return true
  end
  core:effect("ATTRACT", { kind = "status", aimed = true, run = function(A, u, t)
    return core.infatuate(A, t, u)
  end })
  core:on("beforeMove", function(A, u, t, m, isCalled)
    local v = A:vol(u)
    if v.attract and v.attract == A:foe(u) and not isCalled then
      A:say(A:text("%s is in love with %s!", A:name(u), A:name(v.attract)))
      if A:chance(50) then return A:text("%s is immobilized by love!", A:name(u)) end
    end
  end)
end
