-- Honey on FireRed to Emerald (2026-12-10). The item itself is a row of data/held_items.lua
-- (index 1505, registered with the other newer held items by src/held/gen3.lua; it does nothing in
-- battle). This file gives it its two jobs:
--
--   Honey Gather   after a battle the party wins, each Pokemon with Honey Gather that holds
--                  nothing may find Honey: 5% at levels 1-10, 10% at 11-20 ... 50% at 91-100, from
--                  anywhere in the party, fainted too. A wrap of the engine's Pickup step
--                  (Prize.pickup, battle/prize.lua), which runs at that moment and nowhere else.
--   Using it       from the Bag: the Bag closes and a sweet scent spreads, as the Sweet Scent field
--                  move's does, drawing out a wild Pokemon where they live (grass, caves, water;
--                  "nothing here" elsewhere). The `item.use` hook (registered at load) answers for
--                  Honey with the Bag's own "use it on the field" path (ItemUse.setUpOnFieldCallback,
--                  the kind "on_field"), then runs the field move's ending: FieldEffects.startSweetScent
--                  and Field.finishSweetScent.
local Honey = {}

local state = {}

local function req(name)
  local require = state.require
  if not require then return nil end
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

-- Honey Gather's chance at a level, in percent
function Honey.chance(level)
  local l = math.max(1, math.min(100, math.floor(tonumber(level) or 1)))
  return math.ceil(l / 10) * 5
end

local function empty(v) return v == nil or v == 0 or v == "" or v == "NONE" or v == "ITEM_NONE" end

-- Honey Gather over a party: `random()` an integer (the engine's Random), `keyOf(mon)` a Pokemon's
-- ability key. -> the Pokemon that found Honey
function Honey.gather(party, random, keyOf, honeyId)
  local found = {}
  if type(party) ~= "table" or not honeyId then return found end
  for i = 1, 6 do
    local mon = party[i]
    if type(mon) == "table" and not (mon.isEgg or mon.egg) and (tonumber(mon.species) or 0) ~= 0
        and empty(mon.item) and empty(mon.heldItem) then
      local ok, key = pcall(keyOf, mon)
      if ok and key == "HONEY_GATHER" and (random() % 100) < Honey.chance(mon.level) then
        mon.item, mon.heldItem = honeyId, honeyId
        found[#found + 1] = mon
      end
    end
  end
  return found
end

-- Honey's item number in this game (nil: not registered, so nothing here answers for it)
function Honey.id()
  if state.id ~= nil then return state.id or nil end
  local mod = state.mod
  local items = mod and mod.content and mod.content.items
  local ok, rec = pcall(function() return items and items:get("HONEY") end)
  state.id = (ok and type(rec) == "table" and tonumber(rec.index)) or false
  return state.id or nil
end

function Honey.isHoney(id)
  local honey = Honey.id()
  if not honey or id == nil then return false end
  if tonumber(id) == honey or id == "HONEY" then return true end
  local ItemsData = req("src.core.game3.items_data")
  local n = ItemsData and ItemsData.toNumericId and ItemsData.toNumericId(id)
  return n == honey
end

-- the sweet scent, once the Bag has closed
local function spread()
  local Field, FE = req("src.core.game3.field"), req("src.core.game3.field_effects")
  if not (Field and FE and FE.startSweetScent and Field.finishSweetScent) then return end
  Field.locked = true
  local Ids, Audio = req("src.core.game3.se_ids"), req("src.core.game3.audio")
  if Ids and Audio and Audio.playSe and Ids.SE_M_SWEET_SCENT then pcall(Audio.playSe, Ids.SE_M_SWEET_SCENT) end
  local ok = pcall(FE.startSweetScent, function() Field.finishSweetScent({}) end)
  if not ok then
    -- (no effect to play: straight to the ending)
    local ok2 = pcall(Field.finishSweetScent, {})
    if not ok2 then Field.locked = false end
  end
end

-- Honey used from the Bag -> ok, kind, text (the Bag's own results)
function Honey.use(bag, id)
  local ItemUse, Bag = req("src.core.game3.item_use"), req("src.core.game3.bag")
  if not (ItemUse and ItemUse.setUpOnFieldCallback) then return false, "none", nil end
  if not ItemUse.setUpOnFieldCallback(spread) then return false, "none", nil end
  if Bag and Bag.remove and bag then pcall(Bag.remove, bag, id, 1) end
  return true, "on_field", nil
end

-- at load: the item.use hook (Honey only; every other item goes on as before)
function Honey.hooks(mod, require)
  state.mod, state.require = mod, require
  if not (mod and mod.hooks and mod.hooks.wrap) then return false end
  mod.hooks:wrap("item.use", function(nextFn, game, x, id, partySlot, bag, ...)
    if Honey.isHoney(id) then
      local ok, used, kind, text = pcall(Honey.use, bag, id)
      if ok then return used, kind, text end
    end
    return nextFn(game, x, id, partySlot, bag, ...)
  end)
  return true
end

-- on game.ready: Honey Gather. opts: { mod, require, keyOf (RealAbilities.keyOf), log }
function Honey.install(opts)
  state.mod, state.require = opts.mod or state.mod, opts.require or state.require
  state.id = nil
  local keyOf = opts.keyOf
  local Prize = req("src.core.game3.battle.prize")
  if not (Prize and type(Prize.pickup) == "function" and keyOf) then return false, "no Pickup step" end
  state.keyOf = function(mon) return keyOf({ mon = mon, species = mon.species }) end
  -- (one wrap for the run, Prize being shared by every game played; it asks the copy installed last)
  local hub = rawget(Prize, "__ndxHoney")
  if not hub then
    hub = {}
    rawset(Prize, "__ndxHoney", hub)
    local pickup = Prize.pickup
    Prize.pickup = function(party, random, rules, ...)
      local picked = pickup(party, random, rules, ...)
      if hub.gather and not (rules and (rules.pickup == false or rules.noPickup)) then
        pcall(hub.gather, party, random)
      end
      return picked
    end
  end
  hub.gather = function(party, random)
    local rng = random or (req("src.core.game3.rng") or {}).Random
    if type(rng) == "function" then Honey.gather(party, rng, state.keyOf, Honey.id()) end
  end
  return true
end

Honey._state = state
return Honey
