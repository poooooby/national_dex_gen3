-- The evolutions HeartGold / SoulSilver have no method for (src/conditional_evos.lua's `when`: what it
-- holds, knows, has done; the hour; one in so many), and the new evolutions of the cartridge's own Pokemon.
--
-- A conditional step is a row with a method of ours, NDX_STEP, whose param is the step's place in `steps`:
-- it holds for the one step of its group that wins (ConditionalEvos.winner). A species has room for
-- seven rows. Steps past those (Vivillon's patterns, Alcremie's creams, Eevee's eighth) are answered by a
-- wrap of the engine's Evolution.target, and Cart.baby is told where their Eggs come from.
local Evolutions = { METHOD = "NDX_STEP", ROWS = 7, FRIENDSHIP = 220 }

local EVOLUTIONS = "a/0/3/4"
local LEVEL, TRADE, TRADE_ITEM, STONE = 4, 5, 6, 7
local EVERSTONE = 229
-- what a move's effect number gives back of its damage as recoil: one part in so many
local RECOIL = { [48] = 4, [198] = 3, [253] = 3, [262] = 3, [269] = 2 }
local ROCK_HEAD, MAGIC_GUARD = 69, 98

-- (Evolution.__ndx.hour is the tests' own clock)
local function clock() return os.date("*t").hour end

-- opts: content, reg (species.lua's: idOf, byId, bySlot, sorted, forms), sources (rows { slot, evolutions } of
-- the cartridge's own), plain(steps) -> the rows the cartridge can carry out itself (Species.evolutions),
-- item(slug) -> number, when(conditions) -> the ones this cartridge can meet, Conditional (src/conditional_evos.lua), slotOf(id), log.
-- Registers everything; returns { groups, steps, overflow, sourceOf }.
function Evolutions.register(opts)
  local reg, Conditional = opts.reg, opts.Conditional
  local out = { steps = {}, groups = {}, overflow = {}, sourceOf = {} }
  local species = {}
  for _, list in ipairs({ reg.sorted, reg.forms, opts.sources }) do
    for _, row in ipairs(list) do
      local steps = {}
      for _, step in ipairs(row.evolutions or {}) do
        local target = reg.idOf(step)
        if target then
          steps[#steps + 1] = { method = step.method, level = step.level,
            when = opts.when and opts.when(step.when) or step.when, item = step.item,
            gender = step.gender, target = target, targetSlot = opts.slotOf(target), step = step }
        end
      end
      if #steps > 0 then species[#species + 1] = { slot = row.slot, evolutions = steps, row = row } end
    end
  end
  out.groups = Conditional.groups(species)
  local ours = {}
  for _, group in pairs(out.groups) do for _, step in ipairs(group) do ours[step] = true end end

  local okMethod, methodErr = pcall(opts.content.evolution_methods.register, opts.content.evolution_methods,
    Evolutions.METHOD, { check = function(_, mon, row, trigger)
      return trigger.kind == "levelup" and out.check ~= nil and out.check(mon, out.steps[row.param]) or false
    end })
  if not okMethod then error(methodErr, 0) end

  for _, entry in ipairs(species) do
    local rows, own = {}, #opts.cartRows(entry.slot)
    local plain = {}
    for _, step in ipairs(entry.evolutions) do if not ours[step] then plain[#plain + 1] = step.step end end
    for _, row in ipairs(opts.plain(plain)) do rows[#rows + 1] = row end
    for _, step in ipairs(entry.evolutions) do
      if ours[step] then
        if own + #rows < Evolutions.ROWS then
          out.steps[#out.steps + 1] = step
          rows[#rows + 1] = { method = Evolutions.METHOD, param = #out.steps, species = step.target }
        else
          out.overflow[entry.slot] = out.overflow[entry.slot] or {}
          out.overflow[entry.slot][step] = true
          out.sourceOf[step.targetSlot] = entry.slot
        end
      end
    end
    if #rows > 0 then
      local id = entry.row.id
      local ok, done, why = pcall(opts.content.pokemon.patch, opts.content.pokemon, id,
        { evolutions = own > 0 and { __append = rows } or rows })
      if not (ok and done) then opts.log:warn("Gen 4 beta: %s's evolutions: %s", id, tostring(ok and why or done)) end
    end
  end
  return out
end

-- what a Pokemon has done, kept with it in the save
local function counted(record)
  record.ndx = type(record.ndx) == "table" and record.ndx or {}
  return record.ndx
end

-- opts: evos (register's), game, cart, item(slug) -> number, cord (the Linking Cord's number), Conditional,
-- events, bank (species -> { types }), require, log. Returns a function that ends it.
function Evolutions.install(opts)
  local require, evos, game = opts.require, opts.evos, opts.game
  local Conditional, groups = opts.Conditional, evos.groups
  local Evolution = require("src.core.game4.Evolution")
  local Roster = require("src.core.game4.battle.Roster")
  local Rules = require("src.core.game4.battle.Rules")
  local ItemList, Field = require("src.core.game4.ItemList"), require("src.core.game4.battle.Field")
  -- the step a Pokemon is about to evolve by: what it uses up goes once it has
  local chosen = setmetatable({}, { __mode = "k" })

  local function facts(record)
    local mon, hour = Roster.mon(game.cart, record), (Evolution.__ndx.hour or clock)()
    local moves, types, done = {}, {}, type(record.ndx) == "table" and record.ndx or {}
    for _, id in ipairs(record.moves) do moves[id] = true end
    for _, other in ipairs(game.player.party) do
      if other ~= record and not other.egg then
        local built = Roster.mon(game.cart, other)
        types[built.primary], types[built.secondary] = true, true
      end
    end
    local pid = record.pid or 0
    return { moves = moves, partyTypes = types, held = record.item or 0, personality = pid, nature = pid % 25,
      rain = game.world and game.world.weather and Field.ofHeader(game.world:weather(game.player.map)) == "rain",
      uses = done.uses, steps = done.steps, recoil = done.recoil or 0, crits = done.crits,
      coins = game.player.coins or 0, hpLost = math.max(0, mon.maxHp - (record.hp or mon.maxHp)),
      gender = mon.gender == 0 and "M" or mon.gender == 1 and "F" or nil,
      friendship = Roster.friendship(game.cart, record), night = hour >= 20 or hour < 4, dusk = hour == 19 }
  end
  local function winner(record)
    local group = groups[record.species]
    if not group then return nil end
    local now, able = facts(record), {}
    for _, step in ipairs(group) do
      if step.method == "EVO_LEVEL" and (step.level or 1) <= record.level
        or step.method == "EVO_FRIENDSHIP" and now.friendship >= Evolutions.FRIENDSHIP then able[#able + 1] = step end
    end
    return Conditional.winner(able, now, opts.item)
  end
  local function check(record, step)
    if not step or winner(record) ~= step then return false end
    chosen[record] = step
    return true
  end
  evos.check = check

  local function rows(cart, species)
    local data, list = cart:member(EVOLUTIONS, species), {}
    for at = 1, 6 * Evolutions.ROWS, 6 do
      local a, b, c, d, e, f = data:byte(at, at + 5)
      if f and a + b * 256 > 0 then list[#list + 1] = { a + b * 256, c + d * 256, e + f * 256 } end
    end
    return list
  end

  local hub = Evolution.__ndx
  if not hub then
    hub = {}
    Evolution.__ndx = hub
    local target, after = Evolution.target, Evolution.after
    function Evolution.target(cart, p, record, item)
      if hub.target and not record.egg then
        local species, method = hub.target(cart, record, item)
        if species then return species, method end
      end
      return target(cart, p, record, item)
    end
    function Evolution.after(cart, p, record, method)
      if hub.after then hub.after(p, record) end
      return after(cart, p, record, method)
    end
    local Cart = require("src.import.gen4.Cart")
    local baby = Cart.baby
    function Cart:baby(species) return baby(self, hub.sourceOf and hub.sourceOf[species] or species) end
  end
  hub.sourceOf = evos.sourceOf
  function hub.target(cart, record, item)
    chosen[record] = nil
    if item then
      if item ~= opts.cord then return nil end
      -- the Linking Cord: what a trade does, with the item that trade needs in its hands
      for _, row in ipairs(rows(cart, record.species)) do
        if row[1] == TRADE or row[1] == TRADE_ITEM and row[2] == record.item then
          chosen[record] = { targetSlot = row[3], when = row[1] == TRADE_ITEM and { hold = true } or nil }
          return row[3], STONE
        end
      end
      return nil
    end
    local overflow = evos.overflow[record.species]
    if not overflow or ItemList.base(record.item) == EVERSTONE then return nil end
    local step = winner(record)
    if not (step and overflow[step]) then return nil end
    chosen[record] = step
    return step.targetSlot, LEVEL
  end
  function hub.after(p, record)
    local step = chosen[record]
    chosen[record] = nil
    if not step or step.targetSlot ~= record.species then return end
    local when = step.when or {}
    if when.hold then record.item = nil end
    if when.coins then p.coins = math.max(0, (p.coins or 0) - when.coins) end
    record.ndx = nil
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
  local offs = {}
  local function on(name, run)
    offs[#offs + 1] = opts.events:on(name, function(ev)
      local ok, err = pcall(run, ev)
      if not ok then opts.log:warn("Gen 4 beta: %s: %s", name, tostring(err)) end
    end)
  end
  -- an event has copies of the battler and the move: the live ones go by its place and number
  local function mine(ev)
    if ev.user.side ~= "player" then return nil end
    local b = ev.battle
    local record = b.player.party[ev.user.partyIndex or 0]
    return record, record and needs[record.species], b.double and b.allies[ev.user.id / 2 + 1] or b.ally
  end
  on("battle.started", function()
    for _, record in ipairs(game.player and game.player.party or {}) do
      if type(record.ndx) == "table" then record.ndx.crits = nil end
    end
  end)
  on("battle.move_used", function(ev)
    if ev.isCalled or ev.userId % 2 == 1 then return end
    local record = ev.battle.player.party[ev.user.partyIndex]
    local need = record and needs[record.species]
    if not (need and need.uses) then return end
    for _, id in ipairs(Conditional.usesMoves(need.uses.move)) do
      if id == ev.moveNum then
        local done = counted(record)
        done.uses = done.uses or {}
        done.uses[id] = (done.uses[id] or 0) + 1
      end
    end
  end)
  on("battle.damage_dealt", function(ev)
    local record, need, mon = mine(ev)
    if not need then return end
    if need.crits and ev.crit then
      local done = counted(record)
      done.crits = (done.crits or 0) + 1
    end
    local part = need.recoil and RECOIL[Rules.move(game.cart, ev.move.num, {}).effect]
    if part and mon and mon.ability ~= ROCK_HEAD and mon.ability ~= MAGIC_GUARD then
      local done = counted(record)
      done.recoil = (done.recoil or 0) + math.max(1, math.floor(ev.damage / part))
    end
  end)
  on("world.stepped", function()
    local lead = game.player and game.player.party and game.player.party[1]
    if lead and needs[lead.species] and needs[lead.species].steps then
      local done = counted(lead)
      done.steps = (done.steps or 0) + 1
    end
  end)
  return function()
    evos.check = nil
    if hub.sourceOf == evos.sourceOf then hub.sourceOf, hub.target, hub.after = nil, nil, nil end
  end
end

return Evolutions
