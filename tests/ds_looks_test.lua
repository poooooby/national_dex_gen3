-- Standalone: luajit mods/national_dex_gen3/tests/ds_looks_test.lua [heartgold|soulsilver|black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The looks a Pokémon is born with (data/form_looks.lua) on the DS games: a wild one comes in its own, it stays
-- one when caught, and what is already in the party or a Box takes the look its personality gives it.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.modkit")
local GAME = arg and arg[1] or "heartgold"
local FIVE = GAME == "black" or GAME == "white"
local H = dofile("mods/national_dex_gen3/tests/_gen" .. (FIVE and 5 or 4) .. ".lua")
H.boot(GAME)
local game = H.session(true)
T.eq(game.mods and #game.mods.errors or -1, 0, "no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local Runtime = require("src.mods.Runtime")
local dex = game.mods.exports.national_dex_gen3
local function slot(id) return assert(dex.slotOf(id), id) end
local looks = dofile("mods/national_dex_gen3/data/form_looks.lua")

local p
if FIVE then
  p = H.player(game)
  require("src.core.game5.Lifecycle").enter(game, true)
  p = game.player
else
  p = { name = "Ethan", trainerId = 12345, secretId = 54321, sprite = 0, map = 402, money = 1000, party = {}, box = {}, seen = {},
    caught = {}, flags = {}, vars = {}, settings = { 1, 1, 1 }, inventory = {}, badges = 8, badgeSet = {} }
  p.party[1] = { species = 143, level = 50, moves = { 33 }, pid = 7, ivs = { 20, 20, 20, 20, 20, 20 }, ot = "Ethan", otId = 12345 }
  game.player = p
end
local bit = require("bit")
local function bucket(pid, n) return dofile("mods/national_dex_gen3/src/forms/core.lua").bucket(pid, n) end
local function wild(id, level)
  if FIVE then
    local mon = require("src.core.game5.Identity").wild(game.battle, p, slot(id), level, nil, { lead = {} })
    return mon, mon.id
  end
  local foe = require("src.core.game4.battle.Battle").new(game.cart, p, slot(id), level, function() end).foe
  return foe, foe.species
end

-- ------- in the wild
do
  local seen, kinds, wrong = {}, 0, nil
  for _ = 1, 80 do
    local mon, species = wild("VIVILLON", 20)
    local want = looks.VIVILLON.looks[bucket(mon.pid, 20)]
    if species ~= slot(want or "VIVILLON") then wrong = species .. " for " .. tostring(want) end
    if not seen[species] then seen[species], kinds = true, kinds + 1 end
  end
  T.eq(wrong, nil, "each Vivillon has the pattern of its personality")
  T.check(kinds > 8, kinds .. " patterns among 80")
  local females, bad = 0, nil
  for _ = 1, 40 do
    local mon, species = wild("INDEEDEE", 20)
    if species == slot("INDEEDEE_FEMALE") then
      females = females + 1
      if mon.gender ~= 1 then bad = "a male one" end
      if mon.maxHp ~= mon.hp then bad = "hurt" end
    elseif mon.gender ~= 0 then bad = "a female of the male form" end
  end
  T.eq(bad, nil, "an Indeedee's Gender goes with its form")
  T.check(females > 8 and females < 32, females .. " of 40 are female")
  for _ = 1, 20 do
    local mon, species = wild("TOXTRICITY", 40)
    local nature, low = FIVE and mon.nature or mon.pid % 25, false
    for _, n in ipairs(looks.TOXTRICITY.nature) do low = low or n == nature end
    if species ~= slot(low and "TOXTRICITY_LOW_KEY" or "TOXTRICITY") then bad = "nature " .. nature end
  end
  T.eq(bad, nil, "a Toxtricity's form goes with its nature")
  local _, species = wild("VIVILLON_POLAR", 20)
  T.eq(species, slot("VIVILLON_POLAR"), "one that is asked for in a look keeps it")
end

-- ------- in the party and the Boxes
do
  local function owned(id, pid)
    local n = slot(id)
    if FIVE then
      local mon = game.battle.data:mon(n, 20, nil, nil, pid)
      return mon
    end
    local Roster = require("src.core.game4.battle.Roster")
    local mon = { species = n, level = 20, moves = { 33 }, pid = pid, ivs = { 5, 5, 5, 5, 5, 5 }, ot = "Ethan", otId = 12345, gender = 0 }
    Roster.store(mon, Roster.mon(game.cart, mon))
    return mon
  end
  local function kind(mon) return FIVE and mon.id or mon.species end
  local polar
  for hi = 0, 200 do if looks.VIVILLON.looks[bucket(hi * 65536 + 50, 20)] == "VIVILLON_POLAR" then polar = hi * 65536 + 50 end end
  local a, b, c = owned("VIVILLON", polar), owned("INDEEDEE", 30 + 65536 * 7), owned("VIVILLON", polar)
  local s = owned("VIVILLON_SUN", polar)
  p.party[1], p.party[2], p.party[3] = a, b, s
  if FIVE then p.boxes = { { c } } else c.pcSlot = 1; p.box = { c } end
  Runtime.emit("save.loaded", {})
  T.eq(kind(a), slot("VIVILLON_POLAR"), "one of the party takes its pattern")
  T.eq(kind(b), slot("INDEEDEE_FEMALE"), "and an Indeedee its form")
  T.eq(b.gender, 1, "which is female")
  T.eq(kind(c), slot("VIVILLON_POLAR"), "one in a Box too")
  T.eq(kind(s), slot("VIVILLON_SUN"), "a pattern is never taken away")
  T.eq(a.pid, polar, "its personality stays")
end
H.close(game)
T.finish("national_dex_gen3 looks " .. GAME)
