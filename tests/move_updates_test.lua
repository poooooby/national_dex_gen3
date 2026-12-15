-- Standalone: luajit mods/national_dex_gen3/tests/move_updates_test.lua [game ...] (from the
-- gen1recomp root; one game a run, FireRed by default; any imported cart of any generation).
--
-- The Move Updates option (src/move_updates.lua, data/move_updates.lua): off, every move row is the
-- cart's; on, today's numbers; the cart's again in a link battle, for a link fingerprint and once off.
package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end
local T = require("tests.modkit")
local DIR = (arg[0]:gsub("\\", "/"):match("^(.*)/") or ".")
local GAME = arg[1] or "firered"
local GEN12 = { red = 1, blue = 1, yellow = 1, gold = 2, silver = 2, crystal = 2 }
local gen = GEN12[GAME] or 3
local data = dofile("mods/national_dex_gen3/data/move_updates.lua")

local run, row, setOption, romRows, live
if gen == 3 then
  local H = dofile(DIR .. "/_gen3.lua")
  local d = H.gen3Data(GAME)
  H.useCart(GAME)
  live = d
  local Moves = require("src.core.game3.battle.moves")
  d.gen3Moves = Moves
  run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = d, generation = 3 })
  pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = d })
  run.loader.modOptions.national_dex_gen3 = {}
  run.loader.events:emit("game.ready", {})
  local P = require("src.core.game3.pokemon")
  row = function(n) return Moves.get(n), P.battleMove(n) end
  romRows = dofile(GAME .. "/data/generated/gba/pokemon/battle_moves.lua").moves
else
  local H = dofile(DIR .. "/_gen12.lua")
  local sim = H.sim(GAME)
  run = sim.run
  live = sim.data
  run.loader.modOptions.national_dex_gen3 = run.loader.modOptions.national_dex_gen3 or {}
  run.loader.events:emit("game.ready", { game = { data = sim.data } })
  local by = {}
  for _, r in pairs(sim.data.moves) do if type(r) == "table" and tonumber(r.index) then by[r.index] = r end end
  row = function(n) return by[n] end
  local rom = dofile(GAME .. "/data/generated/moves.lua")
  romRows = {}
  for _, r in pairs(rom.moves or rom) do if type(r) == "table" and tonumber(r.index) then romRows[r.index] = r end end
end
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
local events = run.loader.events
function setOption(on)
  run.loader.modOptions.national_dex_gen3.move_updates = on
  events:emit("mod.options_changed", { mod = "national_dex_gen3", key = "move_updates", value = on })
end

local last = gen == 1 and 165 or gen == 2 and 251 or 354
local FIELDS = { "power", "accuracy", "pp" }
-- rows away from the cart's numbers
local function moved()
  local n, first = 0, nil
  for num = 1, last do
    for _, r in ipairs({ row(num) }) do
      for _, f in ipairs(FIELDS) do
        if (tonumber(r[f]) or 0) ~= (tonumber(romRows[num][f]) or 0) then
          n = n + 1
          first = first or (num .. "." .. f)
        end
      end
      if gen == 2 and r.accuracyRaw ~= romRows[num].accuracyRaw then n, first = n + 1, first or (num .. ".raw") end
    end
  end
  return n, first
end
local function nums(n)
  local r = row(n)
  return ("%d/%d/%d"):format(r.power, r.accuracy, r.pp)
end

T.eq(moved(), 0, GAME .. ": off by default, every row the cart's")
setOption(true)
T.check(moved() > 50, GAME .. ": on: " .. moved() .. " numbers are today's")
T.eq(nums(33), "40/100/35", "Tackle")
T.eq(nums(141), "80/100/10", "Leech Life")
T.eq(nums(57), "90/100/15", "Surf")
T.eq(row(105).pp, 5, "Recover's PP")
T.eq(nums(92):match("/(%d+)/"), "90", "Toxic's accuracy")
T.eq(row(12).power, romRows[12].power, "Guillotine's power is left alone")
T.eq(row(69).power, romRows[69].power, "Seismic Toss's too")
T.eq(row(14).power, 0, "a status move has none")
T.eq(row(14).pp, 20, "Swords Dance's PP")
T.eq(row(83).power, gen == 1 and 15 or 35, "Fire Spin, but on Red to Yellow, where it holds the foe still")
if gen == 2 then T.eq(row(33).accuracyRaw, 255, "the byte Gold rolls against follows") end
if gen >= 2 then T.eq(row(210).power, romRows[210].power, "Fury Cutter's power is left alone") end
if gen == 3 then
  local P = require("src.core.game3.pokemon")
  T.eq(P.movePp(105), 5, "the PP a heal gives back")
  local Moves = require("src.core.game3.battle.moves")
  Moves.loadRomPack(nil)
  T.eq(nums(33), "40/100/35", "still, after the engine reads its moves again")
  local okH, HostRules = pcall(require, "src.core.game3.link.host_rules")
  if okH then
    local okB, block = pcall(HostRules.block, GAME)
    if okB then
      local seen, same = 0, true
      for _, text in ipairs(block.rows) do
        local id, r = HostRules.decodeRow(text)
        if id and romRows[id] and id <= last then
          seen = seen + 1
          if r.power ~= romRows[id].power or r.pp ~= romRows[id].pp then same = false end
        end
      end
      T.check(seen >= 350 and same, "a link host's rules carry the cart's numbers (" .. seen .. " rows)")
    end
  end
  T.eq(nums(33), "40/100/35", "and the rows are today's again after it")
end

-- a link battle, then one that isn't
local function battle(link)
  if gen == 1 then return { kind = link and "link" or "wild" } end
  if gen == 2 then return { linkBattle = link or nil } end
  return { link = link or nil, kinds = {} }
end
events:emit("battle.started", { battle = battle(true) })
T.eq(moved(), 0, GAME .. ": a link battle has the cart's numbers")
events:emit("battle.ended", {})
T.eq(nums(33), "40/100/35", "back after it")
events:emit("battle.started", { battle = battle(false) })
T.eq(nums(33), "40/100/35", "any other battle has today's")
events:emit("battle.ended", {})

local Fingerprint = require("src.link.Fingerprint")
if gen < 3 then
  Fingerprint.forget(live)
  local on = Fingerprint.compute(live, {}, gen)
  setOption(false)
  Fingerprint.forget(live)
  T.eq(Fingerprint.compute(live, {}, gen), on, "the link fingerprint is the same on or off")
end
setOption(false)
local n, first = moved()
T.eq(n, 0, GAME .. ": off again: every row the cart's (" .. tostring(first) .. ")")
run.release()
T.finish("national_dex_gen3 move updates (" .. GAME .. ")")
