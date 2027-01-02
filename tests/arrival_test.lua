-- Standalone: luajit mods/national_dex_gen3/tests/arrival_test.lua [game] (from the gen1recomp root;
-- needs that cart imported, FireRed by default).
--
-- Our abilities that read or change the foe as their Pokemon comes in, on Gen 3, when that foe is
-- still to come: the player's Pokemon is sent out first as the offer to switch is taken, and when both
-- went down (src/abilities_more.lua, src/abilities.lua). Through the game's own switch sequence.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })
run.loader.events:emit("game.ready", {})

local Adapter = require("src.core.game3.battle.adapter")
local Battle = require("src.core.game3.battle")
local Engine = require("src.core.game3.battle.engine")
local State = require("src.core.game3.battle.state")
local SwitchSeq = require("src.core.game3.battle.switch_seq")

local function mon(species, ability, extra)
  local m = { species = species, level = 50, hp = 150, maxHp = 150, moves = { 33 }, pp = { 35 }, attack = 100,
    defense = 100, spAtk = 100, spDef = 100, speed = 100, personality = 0, ability = ability }
  for k, v in pairs(extra or {}) do m[k] = v end
  return m
end
-- my next Pokemon and the trainer's: how = "shift" (the offer taken), "both" (both went down),
-- "foe" (mine stands, the trainer's next comes in), "pivot" (mine comes in by a move of its own
-- side after the foe went down, then the trainer's next)
local function play(mine, his, how)
  local st = State.new({ wild = false, playerParty = { mon(25, "STATIC"), mine }, foeParty = { mon(16, "KEEN_EYE"), his },
    foeMon = mon(16, "KEEN_EYE") })
  st.turn, st.trainerClassName, st.trainerName = 2, "YOUNGSTER", "JOEY"
  st.rng = function(lo) return lo end
  local log = {}
  local ad = Adapter.new(st, function(text) log[#log + 1] = tostring(text) end)
  ad.roll = function(_, lo) return lo end
  Battle._adapter, Battle._st = ad, st
  st.enemy.mon.hp, st.foeParty[1].hp = 0, 0
  local o = { headless = true, onDone = function() end,
    pushMsg = function(text) log[#log + 1] = tostring(text):gsub("%s+", " ") end }
  if how == "shift" then SwitchSeq.beginShiftSwitch(st, 2, 2, o)
  else
    if how == "both" then
      st.player.mon.hp, st.playerParty[1].hp = 0, 0
      SwitchSeq.beginSendOut(st, "player", 2, o)
    elseif how == "pivot" then
      local nb = Engine.performSwitch(st, ad, "player", 2, { reason = "switch" })
      Engine.switchInEffects(st, ad, nb, { spikes = true, deferIntimidate = true, midTurn = true })
    end
    SwitchSeq.beginSendOut(st, "enemy", 2, o)
  end
  return { st = st, log = log, me = st.player, foe = st.enemy }
end
local function said(w, text, from)
  for i = from or 1, #w.log do if w.log[i]:find(text, 1, true) then return i end end
  return nil
end
local function stage(b, s) return b.stages[s] or 0 end

for _, how in ipairs({ "shift", "both" }) do
  local V = (how == "shift" and "switch taken: " or "both down: ")
  local function foe(extra) return mon(149, "INNER_FOCUS", extra) end
  local w = play(mon(137, "DOWNLOAD"), foe({ defense = 50 }), how)
  T.eq(stage(w.me, "attack") .. " " .. stage(w.me, "spAtk"), "1 0", V .. "Download reads the one that comes in")
  w = play(mon(137, "FRISK"), foe({ item = 139 }), how)
  T.check(said(w, "frisked", said(w, "DRAGONITE")), V .. "Frisk finds its item, once it is out")
  w = play(mon(137, "ANTICIPATION"), foe({ moves = { 2 } }), how)
  T.check(said(w, "shuddered", said(w, "DRAGONITE")), V .. "Anticipation knows its moves")
  w = play(mon(137, "FOREWARN"), foe({ moves = { 89 } }), how)
  T.check(said(w, "EARTHQUAKE"), V .. "Forewarn names its strongest move")
  w = play(mon(137, "SUPERSWEET_SYRUP"), foe(), how)
  T.eq(stage(w.foe, "evasion"), -1, V .. "Supersweet Syrup lowers its evasiveness")
  w = play(mon(137, "IMPOSTER"), foe(), how)
  T.eq(tonumber(w.me.mon.species), 149, V .. "Imposter becomes the one that comes in")
  w = play(mon(6, "DOWNLOAD"), mon(130, "INTIMIDATE"), how)
  T.eq(stage(w.me, "attack") .. " " .. stage(w.me, "spAtk"), "-1 1", V .. "both abilities act, once each")
  w = play(mon(6, "BLAZE", { defense = 50 }), mon(137, "DOWNLOAD"), how)
  T.eq(stage(w.foe, "attack"), 1, V .. "the trainer's own acts on the one that came in")
end

local w = play(mon(137, "DOWNLOAD"), mon(149, "INNER_FOCUS"), "foe")
T.eq(stage(w.me, "spAtk"), 0, "no switch: the one that stays does not act again")
w = play(mon(137, "DOWNLOAD"), mon(149, "INNER_FOCUS"), "pivot")
T.eq(stage(w.me, "spAtk"), 0, "come in by a move with no foe standing: nobody to act on")

run.release()
T.finish("national_dex_gen3 arrivals (" .. GAME .. ")")
