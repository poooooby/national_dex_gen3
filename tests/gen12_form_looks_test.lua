-- Standalone: luajit mods/national_dex_gen3/tests/gen12_form_looks_test.lua [red|blue|yellow|gold|silver|crystal ...]
-- (from the gen1recomp root; runs on red, yellow, gold and crystal when none is named).
--
-- The looks a Pokemon is born with (data/form_looks.lua) on Gen 1 / Gen 2, where its DVs stand
-- in for a personality: Vivillon's pattern, Indeedee by gender, the party and the PC on a load,
-- a wild one as its battle is made. Then the new form items through each game's own item code:
-- the Meteorite (Deoxys), the Costume Trunk and the Cap Case (Pikachu).
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen12.lua")

-- DVs whose one number (Attack, Defense, Speed, Special as hex digits) is n (0-255)
local function dvsOf(n, attack)
  return { attack = attack or 0, defense = 0, speed = math.floor(n / 16) % 16, special = n % 16 }
end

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

  local Mon = gen == 1 and require("src.pokemon.Pokemon") or require("src.battle.gen2.Mon")
  local function make(id, dvs)
    local m = Mon.new(data, id, 30)
    if dvs then
      m.dvs = dvs
      if gen == 2 then Mon.refreshStats(m, data) end
    end
    return m
  end
  local G = r.loader.exports.national_dex_gen3._forms
  T.check(G ~= nil, version .. ": the form changes are installed")
  if not G then sim.release() return end
  local F = G.forms()
  local fx = r.loader.exports.national_dex_gen3._formsFx
  if fx then fx.choose = nil end

  -- ---- the looks, by the DVs
  local v = make("VIVILLON", dvsOf(2))
  T.check(F.look(v), version .. ": a Vivillon of bucket 2 takes its look")
  T.eq(v.species, "VIVILLON_POLAR", version .. ": the Polar Pattern")
  local v0 = make("VIVILLON", dvsOf(0))
  T.check(not F.look(v0), version .. ": bucket 0 keeps the Meadow Pattern")
  local she, he = make("INDEEDEE", dvsOf(0, 0)), make("INDEEDEE", dvsOf(0, 15))
  T.check(F.look(she), version .. ": a female Indeedee (Attack DV 0) is the female form")
  T.eq(she.species, "INDEEDEE_FEMALE", version .. ": INDEEDEE_FEMALE")
  T.check(not F.look(he), version .. ": a male stays")
  -- Toxtricity by its nature: the DVs' number % 25 (1 = Lonely, Low Key)
  local tox = make("TOXTRICITY", dvsOf(1))
  T.check(F.look(tox), version .. ": a Lonely Toxtricity is Low Key")
  T.eq(tox.species, "TOXTRICITY_LOW_KEY", version .. ": TOXTRICITY_LOW_KEY")

  -- ---- the same, before there is a Pokemon
  local lookOf = r.loader.exports.national_dex_gen3.lookOf
  T.eq(lookOf("VIVILLON", dvsOf(2)), "VIVILLON_POLAR", version .. ": lookOf, by the DVs")
  T.eq(lookOf("VIVILLON", dvsOf(0)), "VIVILLON", version .. ": the base")
  T.eq(lookOf("INDEEDEE", dvsOf(0, 0)), "INDEEDEE_FEMALE", version .. ": by gender")
  T.eq(lookOf("RATTATA", dvsOf(2)), "RATTATA", version .. ": nothing to change")
  T.eq(lookOf("VIVILLON"), "VIVILLON", version .. ": nor without DVs")

  -- ---- the party and the PC on a load
  local p1, p2 = make("VIVILLON", dvsOf(1)), make("INDEEDEE", dvsOf(0, 0))
  save.party = { p1 }
  save.boxes = { { p2 } }
  r.loader.events:emit("save.loaded", {})
  T.eq(p1.species, "VIVILLON_ICY_SNOW", version .. ": the party takes its looks on a load")
  T.eq(p2.species, "INDEEDEE_FEMALE", version .. ": and the PC")

  -- ---- a wild one, as its battle is made
  if gen == 2 then
    local Battle = require("src.battle.gen2.Battle")
    local wild = make("VIVILLON", dvsOf(4))
    local ok = pcall(Battle.new, { data = data, party = { make("PIKACHU") }, wild = wild })
    T.check(ok, version .. ": a wild battle is made")
    T.eq(wild.species, "VIVILLON_CONTINENTAL", version .. ": a wild Vivillon has its pattern")
  else
    local BattleState = require("src.battle.BattleState")
    save.party = { make("PIKACHU") }
    local shown, agree = 0, true
    for _ = 1, 12 do
      local ok, b = pcall(BattleState.newWild, g, "VIVILLON", 20)
      if ok and b and b.enemy then
        local m = b.enemy.mon
        if m.species ~= "VIVILLON" then shown = shown + 1 end
        if F.lookKey(m) ~= m.species then agree = false end
      end
    end
    T.check(agree, version .. ": every wild Vivillon has the pattern its DVs give")
    T.check(shown > 0, version .. ": (" .. shown .. " of 12 not the Meadow Pattern)")
  end

  -- ---- the items
  local use
  if gen == 1 then
    local ItemEffects = require("src.inventory.ItemEffects")
    use = function(item, m) return (ItemEffects.use(data, save, item, m)) == "kept" end
  else
    use = function(item, m)
      local rec = require("src.core.gen2.ItemEffects").recordFor(item, data)
      if not rec then return false end
      local out = rec.use({ mon = m, item = item, data = data })
      return out.used and true or false
    end
  end
  for _, id in ipairs({ "SPACE_METEORITE", "COSTUME_TRUNK", "CAP_CASE" }) do
    T.check(data.items[id] ~= nil, version .. ": " .. id .. " is an item")
  end
  local dx = make("DEOXYS")
  save.party = { dx }
  for _, f in ipairs({ "DEOXYS_ATTACK", "DEOXYS_DEFENSE", "DEOXYS_SPEED", "DEOXYS" }) do
    use("SPACE_METEORITE", dx)
    T.eq(dx.species, f, version .. ": the Meteorite -> " .. f)
  end
  local pk = make("PIKACHU")
  save.party = { pk }
  use("COSTUME_TRUNK", pk)
  T.eq(pk.species, "PIKACHU_COSPLAY", version .. ": the Costume Trunk -> Cosplay Pikachu")
  T.check(not use("CAP_CASE", pk), version .. ": the Cap Case does nothing to one in costume")
  for _ = 1, 6 do use("COSTUME_TRUNK", pk) end
  T.eq(pk.species, "PIKACHU", version .. ": the trunk steps back to Pikachu")
  use("CAP_CASE", pk)
  T.eq(pk.species, "PIKACHU_ORIGINAL_CAP", version .. ": the Cap Case -> the Original Cap")

  sim.release()
end

local versions = {}
for i = 1, #arg do versions[#versions + 1] = arg[i] end
if #versions == 0 then versions = { "red", "yellow", "gold", "crystal" } end
for _, v in ipairs(versions) do run(v) end
T.finish("national_dex_gen3 Gen 1/2 form looks")
