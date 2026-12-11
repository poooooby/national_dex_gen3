-- Counters kept on a party Pokemon for the evolutions that ask for something it has done
-- (src/conditional_evos.lua reads them as `when` conditions):
--
--   recoilTaken  the recoil damage it has taken in battle, in total (Basculin: 294)
--   moveUses     how often it has used a move, by move id (Primeape: Rage Fist, 20 times)
--   stepsAsLead  steps walked while it was first in the party (Pawmo, Bramblin, Rellor: 1000)
--   critsThisBattle  critical hits it landed in its current (or last) battle (Galarian
--                Farfetch'd: 3), set back to 0 when a battle starts
--
-- plus the Coin Case coins Gimmighoul spends when it evolves.
--
-- The engine tells mods nothing about recoil, but it does emit the damage of every hit
-- ("battle.damage_dealt"), and a recoil move's recoil is a fixed share of that: a quarter
-- for the Take Down family (ROM effect 48), a third for Volt Tackle's (198), at least 1.
-- Rock Head takes none. Moves come from "battle.move_used", steps from "world.stepped".
-- The totals live on the party Pokemon itself, so they are saved with it. A Gen 3 battle works
-- on shallow copies of the party (PartyView.fromSession) and copies back only a fixed list of
-- fields when it ends, so the battle's events write the totals through to the party Pokemon
-- of the session (`keep`): the copy keeps them for the end-of-battle evolution scan, the
-- session's for the save, a Rare Candy and the next battle.
--
-- The end-of-battle evolution scan only looks at Pokemon that gained a level, so a Pokemon
-- whose counter is met is marked for it (Battle._mergeLeveledSet), at the moment it is met
-- or, for steps walked outside battle, on the next turn of the next battle.

local Counters = {}

local ROCK_HEAD = 69          -- the cart's own ability id
local SHARE = { [48] = 4, RECOIL = 4, RECOIL_25 = 4, [198] = 3, RECOIL_33 = 3 }

-- how much recoil one hit's damage causes with this move (0 for a move without)
function Counters.recoil(effect, damage)
  local share = SHARE[effect]
  if not share then return 0 end
  return math.max(1, math.floor((tonumber(damage) or 0) / share))
end

-- the move ids a `uses` need counts (a list, or one id)
local function usesMoves(move)
  if type(move) == "table" then return move end
  return { move }
end

-- how often it has used any of those moves, together
function Counters.uses(mon, move)
  local uses = type(mon) == "table" and type(mon.moveUses) == "table" and mon.moveUses or {}
  local total = 0
  for _, id in ipairs(usesMoves(move)) do total = total + (tonumber(uses[id]) or 0) end
  return total
end

-- Is every counter this Pokemon's evolution asks for met?
-- need: { recoil = n, uses = { move = id or { ids }, count }, steps = n }
function Counters.met(mon, need)
  if type(mon) ~= "table" or type(need) ~= "table" then return false end
  if need.recoil and (tonumber(mon.recoilTaken) or 0) < need.recoil then return false end
  if need.uses and Counters.uses(mon, need.uses.move) < need.uses.count then return false end
  if need.steps and (tonumber(mon.stepsAsLead) or 0) < need.steps then return false end
  if need.crits and (tonumber(mon.critsThisBattle) or 0) < need.crits then return false end
  return true
end

-- needs: { [species slot] = { recoil?, uses?, steps?, crits?, coins? } }, from the evolution steps
function Counters.install(mod, needs)
  if next(needs) == nil then return end
  local okP, Pokemon = pcall(require, "src.core.game3.pokemon")
  if not okP then return end

  local function mark(partyIndex)
    local okB, Battle = pcall(require, "src.core.game3.battle")
    if okB and type(Battle) == "table" and Battle._mergeLeveledSet then
      Battle._mergeLeveledSet({ [partyIndex] = true })
    end
  end

  -- the session's own party Pokemon behind a battle copy (the same table outside a battle, or
  -- in a test that hands the party in whole); nil when it cannot be told
  local function sessionMon(index, copy)
    local session = mod.game and mod.game.session
    if type(session) ~= "table" then
      local okR, Runtime = pcall(require, "src.core.game3.runtime")
      session = okR and type(Runtime) == "table" and Runtime.getSession and Runtime.getSession() or nil
    end
    local party = type(session) == "table" and session.party or nil
    local m = type(party) == "table" and party[index] or nil
    if type(m) ~= "table" then return nil end
    if m == copy then return m end
    if m.personality ~= nil and m.personality == copy.personality and m.otId == copy.otId then return m end
    return nil
  end

  -- puts a battle copy's totals on the session's own Pokemon too (one moveUses table for both)
  local function keep(index, copy)
    local real = sessionMon(index, copy)
    if not real or real == copy then return end
    real.recoilTaken = copy.recoilTaken
    if type(copy.moveUses) == "table" then real.moveUses = copy.moveUses end
  end

  -- the party Pokemon behind a battler of ours, with the need its species has
  local function ours(ev)
    local user, st = ev and ev.user, ev and ev.battle
    if type(user) ~= "table" or user.side ~= "player" or type(st) ~= "table" then return end
    local mon = type(st.playerParty) == "table" and st.playerParty[user.partyIndex or 0] or nil
    if type(mon) ~= "table" then return end
    local slot = Pokemon.speciesOf(mon)
    return mon, slot and needs[slot], user.partyIndex, slot
  end

  mod.events:on("battle.damage_dealt", function(ev)
    local mon, need, index, slot = ours(ev)
    if need and need.crits and ev.crit then
      mon.critsThisBattle = (tonumber(mon.critsThisBattle) or 0) + 1
      if Counters.met(mon, need) then mark(index) end
    end
    if not (need and need.recoil) then return end
    local recoil = Counters.recoil(ev.move and ev.move.effect, ev.damage)
    if recoil == 0 then return end
    if Pokemon.abilityId and Pokemon.abilityId(slot, tonumber(mon.personality) or 0) == ROCK_HEAD then return end
    mon.recoilTaken = (tonumber(mon.recoilTaken) or 0) + recoil
    keep(index, mon)
    if Counters.met(mon, need) then mark(index) end
  end)

  mod.events:on("battle.move_used", function(ev)
    local mon, need, index = ours(ev)
    if not (need and need.uses) or ev.isCalled then return end
    local num, counted = tonumber(ev.moveNum), false
    for _, id in ipairs(usesMoves(need.uses.move)) do
      if num == id then counted = true end
    end
    if not counted then return end
    mon.moveUses = type(mon.moveUses) == "table" and mon.moveUses or {}
    mon.moveUses[num] = (tonumber(mon.moveUses[num]) or 0) + 1
    keep(index, mon)
    if Counters.met(mon, need) then mark(index) end
  end)

  -- critical hits are counted per battle
  mod.events:on("battle.started", function(ev)
    local party = ev and ev.battle and ev.battle.playerParty
    for _, mon in ipairs(type(party) == "table" and party or {}) do
      if type(mon) == "table" and mon.critsThisBattle then mon.critsThisBattle = 0 end
    end
  end)

  -- steps walked while it is first in the party (it follows you)
  mod.events:on("world.stepped", function()
    local session = mod.game and mod.game.session
    local lead = type(session) == "table" and type(session.party) == "table" and session.party[1]
    if type(lead) ~= "table" then return end
    local slot = Pokemon.speciesOf(lead)
    local need = slot and needs[slot]
    if need and need.steps then lead.stepsAsLead = (tonumber(lead.stepsAsLead) or 0) + 1 end
  end)

  -- a counter met outside battle (steps) joins the end-of-battle scan on the next turn
  mod.events:on("battle.turn_started", function(ev)
    local party = ev and ev.battle and ev.battle.playerParty
    if type(party) ~= "table" then return end
    for index, mon in ipairs(party) do
      local slot = type(mon) == "table" and Pokemon.speciesOf(mon)
      local need = slot and needs[slot]
      if need and (need.steps or need.uses or need.recoil) and Counters.met(mon, need) then
        mark(index)
      end
    end
  end)

  -- the coins an evolution asked for are spent when it happens
  mod.events:on("pokemon.evolved", function(ev)
    local need = ev and needs[tonumber(ev.fromSpeciesId) or -1]
    if not (need and need.coins) then return end
    local session = mod.game and mod.game.session
    local okB, Bag = pcall(require, "src.core.game3.bag")
    if type(session) == "table" and okB and Bag.Coins then
      Bag.Coins.set(session, Bag.Coins.get(session) - need.coins)
    end
  end)
end

return Counters
