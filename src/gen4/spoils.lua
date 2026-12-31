-- What a battle or the Day Care leaves on the DS games, as on the others:
--   a parent's Destiny Knot passes on five of the six IVs, not three (one is certain with a Power item beside it);
--   a Power item adds 8 effort values, not the 4 of these games (Pokérus doubles them);
--   Black (whose engine has neither yet): Pickup and Honey Gather after a battle that was won.
local Spoils = {}
local KNOT, HONEY = 280, 94
local PICKUP, GATHER = 53, 118
-- the stat (HP, Attack, Defense, Speed, Sp. Atk, Sp. Def) of each Power item
local POWER = { [294] = 1, [289] = 2, [290] = 3, [293] = 4, [291] = 5, [292] = 6 }
-- Black's own list: every ten levels its window moves by one, and the two rare ones have a window of their own
local COMMON = { 17, 18, 26, 3, 79, 78, 27, 25, 2, 28, 50, 80, 81, 93, 23, 29, 53, 41 }
local RARE = { 77, 92, 221, 23, 278, 231, 537, 40, 537, 234, 537 }
local BELOW = { 30, 40, 50, 60, 70, 80, 90, 94, 98 }

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

function Spoils.found(level, random)
  if random(1, 10) ~= 1 then return nil end
  local row, roll = math.min(9, math.floor((level - 1) / 10)), random(0, 99)
  for i, limit in ipairs(BELOW) do if roll < limit then return COMMON[row + i] end end
  return RARE[row + 100 - roll]
end

-- the six of an Egg; a, b: { item, ivs(i) }
function Spoils.knot(a, b, random)
  local left, out = { 1, 2, 3, 4, 5, 6 }, {}
  local first, second = POWER[a.item], POWER[b.item]
  if first and second then if random(0, 1) == 0 then second = nil else first = nil end end
  local sure = first or second
  local count = 5
  if sure then
    out[sure], count = (first and a or b).ivs(sure), 4
    table.remove(left, sure)
  end
  for _ = 1, count do
    local stat = table.remove(left, random(1, #left))
    out[stat] = (random(0, 1) == 0 and a or b).ivs(stat)
  end
  out[left[1]] = random(0, 31)
  return out
end

-- what more a Power item gives: evs is changed, and answers how much
local function more(evs, stat, amount)
  local total = 0
  for i = 1, 6 do total = total + (evs[i] or 0) end
  local gain = math.min(amount, 510 - total, 255 - (evs[stat] or 0))
  if gain <= 0 then return 0 end
  evs[stat] = (evs[stat] or 0) + gain
  return gain
end

-- opts: game, require, random, events, base(item) (a new item's stand-in) or nil
local function install(opts, five)
  local require, game, random = opts.require, opts.game, opts.random
  local Hooks = require("src.mods.DSHooks")
  local hub = Hooks.__ndxSpoils
  if not hub then
    hub = {}
    wrap(Hooks, "eggCreated", function(original)
      return function(p, egg, mother, father, ...)
        if hub.on and mother and father then hub.on.laid(p, egg, mother, father) end
        return original(p, egg, mother, father, ...)
      end
    end)
    Hooks.__ndxSpoils = hub
  end
  local S = {}
  local function parent(mon)
    return { item = mon.item, ivs = function(i) return mon.ivs and mon.ivs[i] or mon.iv or (five and 0 or 15) end }
  end
  function S.laid(p, egg, mother, father)
    if p ~= game.player or (mother.item ~= KNOT and father.item ~= KNOT) then return end
    egg.ivs = Spoils.knot(parent(mother), parent(father), random)
    S.settle(p, egg)
  end
  hub.on = S
  return S, hub, function() if hub.on == S then hub.on = nil end end
end

function Spoils.heartgold(opts)
  local require, game = opts.require, opts.game
  local Roster, Pokerus = require("src.core.game4.battle.Roster"), require("src.core.game4.field.Pokerus")
  local S, hub, close = install(opts, false)
  function S.settle(p, egg)
    egg.hp, egg.maxHp = nil, nil
    Roster.prepare(game.cart, p)
  end
  function S.trained(record)
    local stat = POWER[record.item]
    if stat and record.evs then more(record.evs, stat, Pokerus.had(record) and 8 or 4) end
  end
  if not Roster.__ndxSpoils then
    wrap(Roster, "train", function(original)
      return function(cart, record, species)
        original(cart, record, species)
        if hub.on then hub.on.trained(record) end
      end
    end)
    Roster.__ndxSpoils = true
  end
  return close
end

function Spoils.black(opts)
  local require, game, random = opts.require, opts.game, opts.random
  local Rewards, Gear = require("src.core.game5.battle.Rewards"), require("src.core.game5.battle.Gear")
  local Pokerus = require("src.core.game5.Pokerus")
  local S, hub, close = install(opts, true)
  function S.settle(_, egg)
    egg.iv = egg.ivs[1]
    egg.maxHp = game.battle.data:stat(egg, 1)
  end
  function S.trained(b, mon, gained)
    local stat = POWER[mon.item]
    -- (none where the game itself gives none, nor with Klutz)
    if gained <= 0 or not (stat and mon.evs and Gear.item(b, mon)) then return gained end
    local extra = more(mon.evs, stat, Pokerus.of(mon) > 0 and 8 or 4)
    if extra > 0 and stat == 1 then
      local hp = b.data:stat(mon, 1)
      mon.hp, mon.maxHp = mon.hp + hp - mon.maxHp, hp
    end
    return gained + extra
  end
  if not Rewards.__ndxSpoils then
    wrap(Rewards, "effort", function(original)
      return function(b, mon, foe)
        local gained = original(b, mon, foe)
        return hub.on and hub.on.trained(b, mon, gained) or gained
      end
    end)
    Rewards.__ndxSpoils = true
  end
  function S.gather()
    for _, mon in ipairs(game.player.party or {}) do
      if not mon.egg and (mon.item or 0) == 0 then
        local ability = Gear.ability(game.battle, mon)
        if ability == PICKUP then mon.item = Spoils.found(mon.level, random)
        elseif ability == GATHER and random(1, 100) <= 5 * math.floor((mon.level + 9) / 10) then mon.item = HONEY end
      end
    end
  end
  opts.events:on("battle.ended", function(ev)
    local b = game.battle
    if hub.on == S and ev.result == "win" and game.player and not (b and (b.facility or b.kind == "tutorial" or b.kind == "link")) then S.gather() end
  end)
  return close
end

return Spoils
