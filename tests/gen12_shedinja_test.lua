-- Standalone: luajit mods/national_dex_gen3/tests/gen12_shedinja_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
-- src/gen12/shedinja.lua through each game's own Evolution.apply: Nincada -> Ninjask leaves a
-- Shedinja in a free party slot when the Bag has a Poke Ball (one used up), copied from the
-- Ninjask (level, DVs, moves) with no nickname, held item or status, marked in the Pokedex; no
-- Shedinja with a full party or no ball, or on any other evolution; Shedinja's HP is 1 however
-- it is made or levelled.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

-- the game the mod sees (mod.game reads loader.game)
local function game(r, data)
  local g = { data = data, save = { party = {}, inventory = {},
    pokedex = { seen = {}, owned = {}, caught = {} } } }
  g.mods = r.loader
  r.loader.game = g
  return g
end

local function run(version)
  local gen = H.GENERATION[version]
  local r = H.load(version)
  for i = 1, math.min(5, #r.errors) do print("load error: " .. tostring(r.errors[i])) end
  T.eq(#r.errors, 0, version .. ": loads clean")
  local data = r.data
  local g = game(r, data)
  local save = g.save

  local new, evolve
  if gen == 1 then
    local Pokemon = require("src.pokemon.Pokemon")
    local Evolution = require("src.pokemon.Evolution")
    new = function(species, level) return Pokemon.new(data, species, level) end
    evolve = function(mon, into) Evolution.apply(g, mon, into, "LEVEL"); return mon end
  else
    local Mon = require("src.battle.gen2.Mon")
    local Evolution = require("src.core.gen2.Evolution")
    new = function(species, level) return Mon.new(data, species, level) end
    evolve = function(mon, into)
      for i, m in ipairs(save.party) do
        if m == mon then
          local out = Evolution.apply(data, mon, { into = into, method = "EVOLVE_LEVEL" })
          save.party[i] = out
          return out
        end
      end
    end
  end

  -- the split
  local nincada = new("NINCADA", 20)
  nincada.nickname = "BUGGY"
  if gen == 2 then nincada.item = "LEFTOVERS" end
  nincada.extra = { national_dex_gen3 = { friendship = 90, item = "LEFTOVERS" } }
  save.party = { new("PIDGEY", 5), nincada }
  save.inventory.POKE_BALL = 2
  local ninjask = evolve(nincada, "NINJASK")
  T.eq(ninjask and ninjask.species, "NINJASK", version .. ": Nincada became Ninjask")
  T.eq(#save.party, 3, version .. ": a third Pokemon joined")
  local shed = save.party[3]
  T.eq(shed and shed.species, "SHEDINJA", version .. ": it is Shedinja")
  T.eq(shed and shed.hp, 1, version .. ": with 1 HP")
  T.eq(shed and shed.stats and shed.stats.hp, 1, version .. ": out of 1")
  T.eq(shed and shed.level, 20, version .. ": at Nincada's level")
  T.eq(shed and shed.nickname, nil, version .. ": no nickname")
  T.eq(shed and shed.item, nil, version .. ": no held item")
  T.eq(shed and shed.extra.national_dex_gen3.item, nil, version .. ": no held item (Red's)")
  T.eq(shed and shed.extra.national_dex_gen3.friendship, 90, version .. ": friendship kept")
  T.check(shed and shed.moves ~= ninjask.moves and #shed.moves == #ninjask.moves
    and shed.moves[1].id == ninjask.moves[1].id, version .. ": Ninjask's moves, copied")
  T.check(shed and shed.dvs ~= ninjask.dvs and shed.dvs.attack == ninjask.dvs.attack, version .. ": the same DVs")
  T.eq(ninjask.nickname, "BUGGY", version .. ": Ninjask keeps its nickname")
  T.eq(save.inventory.POKE_BALL, 1, version .. ": one Poke Ball used")
  T.check(save.pokedex.seen.SHEDINJA and (save.pokedex.owned.SHEDINJA or save.pokedex.caught.SHEDINJA),
    version .. ": Shedinja is in the Pokedex")
  if gen == 2 then
    T.eq(shed and shed.name, data.pokemon.SHEDINJA.name, version .. ": named Shedinja")
    T.eq(shed and shed.maxHp, 1, version .. ": maxHp 1")
  end

  -- the last ball
  save.party = { new("NINCADA", 20) }
  save.inventory.POKE_BALL = 1
  evolve(save.party[1], "NINJASK")
  T.eq(#save.party, 2, version .. ": the last Poke Ball makes one too")
  T.eq(save.inventory.POKE_BALL, nil, version .. ": none left")
  -- no ball
  save.party = { new("NINCADA", 20) }
  save.inventory.GREAT_BALL = 5
  evolve(save.party[1], "NINJASK")
  T.eq(#save.party, 1, version .. ": no Poke Ball, no Shedinja (a Great Ball does not count)")
  T.eq(save.inventory.GREAT_BALL, 5, version .. ": the Great Balls are kept")
  -- a full party
  save.inventory.POKE_BALL = 3
  save.party = {}
  for i = 1, 5 do save.party[i] = new("PIDGEY", 5) end
  save.party[6] = new("NINCADA", 20)
  evolve(save.party[6], "NINJASK")
  T.eq(#save.party, 6, version .. ": a full party, no Shedinja")
  T.eq(save.inventory.POKE_BALL, 3, version .. ": and no ball used")
  -- another evolution
  save.party = { new("WURMPLE", 7) }
  evolve(save.party[1], "SILCOON")
  T.eq(#save.party, 1, version .. ": Wurmple -> Silcoon makes nothing")

  -- 1 HP however Shedinja is made or levelled
  local wild = new("SHEDINJA", 40)
  T.eq(wild.hp, 1, version .. ": a new Shedinja has 1 HP")
  T.eq(wild.stats.hp, 1, version .. ": out of 1")
  if gen == 1 then
    local Stats = require("src.pokemon.Stats")
    T.eq(Stats.calc(data.pokemon.SHEDINJA, 100, wild.dvs, { hp = 65535 }).hp, 1, version .. ": at 100, full Stat Exp.")
    T.check(Stats.calc(data.pokemon.NINJASK, 40, wild.dvs).hp > 1, version .. ": Ninjask's HP is its own")
  else
    local Mon = require("src.battle.gen2.Mon")
    T.eq(Mon.stats(data.pokemon.SHEDINJA.baseStats, wild.dvs, 100, { hp = 65535 }).hp, 1, version .. ": at 100, full Stat Exp.")
    T.check(Mon.stats(data.pokemon.NINJASK.baseStats, wild.dvs, 40).hp > 1, version .. ": Ninjask's HP is its own")
  end
end

for _, version in ipairs(H.versions()) do run(version) end
T.finish("national_dex_gen3 Gen 1/2 Shedinja")
