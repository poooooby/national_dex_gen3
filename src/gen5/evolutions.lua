-- The conditional evolutions on Black and White. What is registered is src/gen4/evolutions.lua's; this
-- is the running side: what a Pokemon holds, knows and has done, read from Black's own records.
--
-- The items an evolution asks for are the cartridge's and items.lua's. There is no Coin Case: one that needs
-- Coins takes what they cost at a Game Corner.
local Evolutions = { COIN = 20 }

local floor = math.floor
local FRIENDSHIP, LEVEL, EVERSTONE = 220, 4, 229
local ROCK_HEAD, MAGIC_GUARD = 69, 98

-- opts: evos (register's), game, item(slug) -> number, cord (the Linking Cord's number), Conditional,
-- events, require, log.
-- Returns a function that ends it.
function Evolutions.install(opts)
  local require, evos, game = opts.require, opts.evos, opts.game
  local Conditional, groups = opts.Conditional, evos.groups
  local Progression = require("src.core.game5.Progression")
  local Gear = require("src.core.game5.battle.Gear")
  local Species = require("src.core.game5.Species")
  local Breeding, Clock = require("src.core.game5.Breeding"), require("src.core.game5.Clock")
  -- the step a Pokemon is about to evolve by: what it uses up goes once it has
  local chosen = setmetatable({}, { __mode = "k" })
  local hub = Progression.__ndx
  -- the Linking Cord does what a trade would: the first of the trade evolutions that would happen
  local TRADE, TRADE_ITEM, TRADE_SPECIES = 5, 6, 7
  local function traded(mon)
    local bytes = game.cart:member("a/0/1/9", mon.id)
    for at = 1, 37, 6 do
      local a, b, c, d, e, f = bytes:byte(at, at + 5)
      if not f then break end
      local method, slot = a + 256 * b, e + 256 * f
      if (method == TRADE or method == TRADE_SPECIES or method == TRADE_ITEM and c + 256 * d == mon.item)
        and Species.known(slot) then return { id = slot, method = method, trigger = "item" } end
    end
  end

  local function rain()
    local ok, weather = pcall(function() return require("src.core.game5.field.Weather").battle(game) end)
    return ok and weather == "rain"
  end
  -- the types by the numbers the other games have: 9 is their "???"
  local function typeId(kind) return kind >= 9 and kind + 1 or kind end
  local function facts(mon)
    local hour = Progression.__ndx.hour and Progression.__ndx.hour() or Clock.date(game.player).hour
    local moves, types, done = {}, {}, type(mon.ndx) == "table" and mon.ndx or {}
    for _, move in ipairs(mon.moves) do moves[move.id] = true end
    for _, other in ipairs(game.player.party) do
      if other ~= mon and not other.egg then
        local own = game.battle.data:personal(other.id, other.form)
        types[typeId(own.kind)], types[typeId(own.secondary)] = true, true
      end
    end
    return { moves = moves, partyTypes = types, held = mon.item or 0, personality = mon.pid or 0,
      nature = mon.nature or 0, rain = rain(), uses = done.uses, steps = done.steps, recoil = done.recoil or 0,
      crits = done.crits, coins = floor((game.player.money or 0) / Evolutions.COIN), hpLost = math.max(0, mon.maxHp - mon.hp),
      gender = mon.gender == 0 and "M" or mon.gender == 1 and "F" or nil,
      friendship = mon.friendship or 0, night = hour >= 20 or hour < 4, dusk = hour == 19 }
  end
  local function winner(mon)
    local group = groups[mon.id]
    if not group then return nil end
    local now, able = facts(mon), {}
    for _, step in ipairs(group) do
      if step.method == "EVO_LEVEL" and (step.level or 1) <= mon.level
        or step.method == "EVO_FRIENDSHIP" and now.friendship >= FRIENDSHIP then able[#able + 1] = step end
    end
    return Conditional.winner(able, now, opts.item)
  end
  function evos.check(mon, step)
    if not step or winner(mon) ~= step then return false end
    chosen[mon] = step
    return true
  end

  if not hub then
    hub = {}
    Progression.__ndx = hub
    local target, transform, create = Progression.target, Progression.transform, Breeding.create
    function Progression.target(data, p, mon, context)
      if hub.cord and context.item == hub.cord then return not mon.egg and hub.traded(mon) or nil end
      if hub.target and context.level and not mon.egg then
        local slot = hub.target(mon)
        if slot then return { id = slot, method = LEVEL, trigger = "level" } end
      end
      return target(data, p, mon, context)
    end
    function Progression.transform(data, p, mon, found)
      if hub.before then hub.before(mon, found) end
      return transform(data, p, mon, found)
    end
    -- an Egg starts from the evolutions a species has in its rows; one past those is told its source
    function Breeding.create(data, a, b, p)
      local from = hub.sourceOf
      if not (from and a and b and (from[a.id] or from[b.id])) then return create(data, a, b, p) end
      local first, second = a.id, b.id
      a.id, b.id = from[first] or first, from[second] or second
      local out = { pcall(create, data, a, b, p) }
      a.id, b.id = first, second
      if not out[1] then error(out[2], 0) end
      return unpack(out, 2)
    end
  end
  hub.sourceOf, hub.cord, hub.traded = evos.sourceOf, opts.cord, traded
  function hub.target(mon)
    chosen[mon] = nil
    local overflow = evos.overflow[mon.id]
    if not overflow or mon.item == EVERSTONE then return nil end
    local step = winner(mon)
    if not (step and overflow[step]) then return nil end
    chosen[mon] = step
    return step.targetSlot
  end
  function hub.before(mon, found)
    local step = chosen[mon]
    chosen[mon] = nil
    if not step or step.targetSlot ~= found.id then return end
    local when, p = step.when or {}, game.player
    if when.hold then mon.item = nil end
    if when.coins then p.money = math.max(0, (p.money or 0) - when.coins * Evolutions.COIN) end
    mon.ndx = nil
  end

  -- the counters, for the Pokemon that need one
  local needs = {}
  for slot, group in pairs(groups) do
    for _, step in ipairs(group) do
      for key in pairs(step.when or {}) do
        if key == "uses" or key == "steps" or key == "recoil" or key == "crits" then
          needs[slot] = needs[slot] or {}
          needs[slot][key] = step.when[key]
        end
      end
    end
  end
  local function counted(mon)
    mon.ndx = type(mon.ndx) == "table" and mon.ndx or {}
    return mon.ndx
  end
  -- an event has copies of the battler and the move: the live ones go by its place and number
  local function mine(ev)
    local mon = ev.user.side == "player" and game.player.party[ev.user.partyIndex or 0] or nil
    return mon, mon and needs[mon.id]
  end
  local function on(name, run)
    opts.events:on(name, function(ev)
      local ok, err = pcall(run, ev)
      if not ok then opts.log:warn("Gen 5 preview: %s: %s", name, tostring(err)) end
    end)
  end
  on("battle.started", function()
    for _, mon in ipairs(game.player and game.player.party or {}) do
      if type(mon.ndx) == "table" then mon.ndx.crits = nil end
    end
  end)
  on("battle.move_used", function(ev)
    if ev.isCalled then return end
    local mon, need = mine(ev)
    if not (need and need.uses) then return end
    for _, id in ipairs(Conditional.usesMoves(need.uses.move)) do
      if id == ev.moveNum then
        local done = counted(mon)
        done.uses = done.uses or {}
        done.uses[id] = (done.uses[id] or 0) + 1
      end
    end
  end)
  on("battle.damage_dealt", function(ev)
    local mon, need = mine(ev)
    if not need then return end
    if need.crits and ev.crit then
      local done = counted(mon)
      done.crits = (done.crits or 0) + 1
    end
    -- the share of its damage a move takes back from its user, in percent
    local drain = need.recoil and game.battle:move(ev.move.num).drain or 0
    local ability = drain < 0 and Gear.ability(game.battle, mon)
    if drain < 0 and ability ~= ROCK_HEAD and ability ~= MAGIC_GUARD then
      local done = counted(mon)
      done.recoil = (done.recoil or 0) + math.max(1, math.floor(ev.damage * -drain / 100))
    end
  end)
  on("world.stepped", function()
    local lead = game.player and game.player.party and game.player.party[1]
    local need = lead and needs[lead.id]
    if need and need.steps then
      local done = counted(lead)
      done.steps = (done.steps or 0) + 1
    end
  end)
  return function()
    evos.check = nil
    if hub.sourceOf == evos.sourceOf then hub.sourceOf, hub.target, hub.before, hub.cord, hub.traded = nil, nil, nil, nil, nil end
  end
end

return Evolutions
