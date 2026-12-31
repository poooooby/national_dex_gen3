-- Mega Evolution and Primal Reversion on the DS games: the items, who can change, what the player picked and
-- a trainer's plan. The rules are the other games' (src/gimmicks/core.lua, data/gimmicks.lua); how a battle is
-- changed is src/gen4/power_ups.lua's and src/gen5/power_ups.lua's. DEVELOPMENT.md "Mega Evolution on the DS
-- games".
local Gimmicks = {}

-- what the DS games can do so far, in the order R and the button go through
Gimmicks.KINDS = { "mega" }
-- a key item nothing happens with
local KEY_BASE, HELD_BASE = "LOCK_CAPSULE", "PROTECTOR"
-- the cartridges have a Red Orb and a Blue Orb of their own, key items nobody can hold
local IDS = { RED_ORB = "PRIMAL_RED_ORB", BLUE_ORB = "PRIMAL_BLUE_ORB" }
local FOE_KINDS = { mega = true }

local function title(text)
  return (tostring(text):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b:lower() end))
end
Gimmicks.title = title

-- CHARIZARD_MEGA_X -> " X"
function Gimmicks.suffix(form)
  local letter = tostring(form):match("_MEGA_([A-Z])$")
  return letter and " " .. letter or ""
end

-- The items as src/gen4/items.lua registers them. opts: data (data/gimmicks.lua), path (this mod's folder),
-- name(id) (a species as this game writes it), badges (slug -> how many, data/vending.lua's).
function Gimmicks.items(opts)
  local out, whose = {}, {}
  for _, row in ipairs(opts.data.megas) do if row.stone then whose[row.stone] = row.base end end
  for _, row in ipairs(opts.data.primals) do whose[row.orb] = row.base end
  for _, item in ipairs(opts.data.items) do
    local text, base
    if item.id == "MEGA_RING" then
      text, base = "A ring set with a mysterious stone. It lets a Pokémon holding its Mega Stone Mega Evolve in battle.", KEY_BASE
    elseif item.kind == "megaStone" then
      text = ("One of the mysterious Mega Stones. If %s holds it, it can Mega Evolve in battle."):format(opts.name(whose[item.id]))
    elseif item.kind == "orb" then
      text = ("A shiny orb full of the power of nature. %s returns to its Primal form when it holds it."):format(opts.name(whose[item.id]))
    end
    if text then
      out[#out + 1] = { id = IDS[item.id] or item.id, slug = item.slug, index = item.index, price = item.price,
        base = base or HELD_BASE, description = text, badges = opts.badges[item.slug] or 0,
        image = function()
          local cell = love.image.newImageData(24, 24)
          cell:paste(love.image.newImageData(opts.path .. "/assets/items/gimmicks.png"), 0, 0,
            item.icon % 16 * 24, math.floor(item.icon / 16) * 24, 24, 24)
          return cell
        end }
    end
  end
  return out
end

-- opts: Core (src/gimmicks/core.lua), data, idOf(number) -> species id, baseOf(id) -> the base species' id,
-- numberOf(id) -> number, name(id), option(key) -> bool, player() -> the player, count(p, item number) -> how
-- many are in the Bag, badges(p), add(p, item number) -> it had room, log,
-- and what a battle says of a Pokémon in it (`mon`):
--   speciesOf(mon), heldOf(mon) -> an item's number, knows(mon, move), gender(mon) -> "M" / "F",
--   key(b, mon)      what stays the same for as long as the battle lasts, also over a switch
--   mine(b, mon)     the player gives it its commands        allowed(b)   the game's own rules don't hold
--   side(b, mon)     1 or 2                                   turn(b)
--   trainer(b) -> what a planner is told, or nil              place(b, mon) -> its place in its trainer's team
--   changed(b, mon)  it is a copy of another (Transform)
function Gimmicks.new(opts)
  local G, Core = { opts = opts }, opts.Core
  local byNumber, byId = {}, {}
  for _, item in ipairs(opts.data.items) do byNumber[item.index], byId[item.id] = item, item end
  G.byNumber, G.byId = byNumber, byId
  -- (one of the cartridge's own other forms, a Rotom's or a Deoxys', is no species: nil)
  local function idOf(mon)
    local number = opts.speciesOf(mon)
    return number and opts.idOf(number) or nil
  end
  local rules = Core.new(opts.data, {
    formId = idOf,
    baseId = opts.baseOf,
    heldId = function(mon)
      local item = byNumber[opts.heldOf(mon) or 0]
      return item and item.id
    end,
    knows = opts.knows, gender = opts.gender,
  })
  G.rules = rules

  -- ------- the Bag
  function G.has(id)
    local p = opts.player()
    return p ~= nil and byId[id] ~= nil and opts.count(p, byId[id].index) > 0
  end
  -- The key items come with the Gym Badges, as on the other games. Returns the one that came now.
  function G.hand()
    local p = opts.player()
    if not p then return nil end
    for _, kind in ipairs(G.kinds or Gimmicks.KINDS) do
      local id = Core.KEY[kind]
      if opts.option(Core.OPTION[kind]) and not G.has(id) and opts.badges(p) >= Core.KEY_BADGES[id]
          and opts.add(p, byId[id].index) then
        return byId[id]
      end
    end
  end

  -- ------- a battle's own
  function G.state(b)
    if not b.ndxPower then
      b.ndxPower = { uses = Core.newUses(), picked = {}, waiting = {}, done = {}, focus = {} }
    end
    return b.ndxPower
  end
  function G.over(b) b.ndxPower = nil end

  local planner
  function G.setPlanner(plan) planner = type(plan) == "function" and plan or nil end
  function G.foeAllowed(kind)
    return FOE_KINDS[kind] == true and opts.option(Core.OPTION[kind]) and G.has(Core.KEY[kind])
  end
  -- a trainer mod's plan for this battle: asked once
  local function plan(b)
    local state = G.state(b)
    if state.plan == nil then
      state.plan = false
      local told = planner and opts.trainer(b)
      if told then
        local ok, answer = pcall(planner, told)
        if not ok then opts.log:warn("trainer planner: %s", tostring(answer))
        elseif type(answer) == "table" and tonumber(answer.slot) and G.foeAllowed(answer.kind) then
          state.plan = { kind = answer.kind, slot = tonumber(answer.slot) }
        end
      end
    end
    return state.plan or nil
  end

  -- the row of the change a Pokémon can make now, or nil
  function G.can(b, mon, kind)
    if not opts.allowed(b) or opts.changed(b, mon) then return nil end
    local state, mine = G.state(b), opts.mine(b, mon)
    if state.done[opts.key(b, mon)] then return nil end
    if not mine then
      local own = opts.side(b, mon) == 2 and plan(b)
      if not (own and own.kind == kind and own.slot == opts.place(b, mon)) then return nil end
    end
    for other, picked in pairs(state.waiting) do if other ~= mon and mine and picked == kind then return nil end end
    if not Core.ready(state.uses, kind, { side = opts.side(b, mon) - 1, player = mine, trainers = not mine,
        hasKey = G.has, option = opts.option }) then return nil end
    local row = rules[kind](rules, mon)
    local number = row and opts.numberOf(row.form)
    return number and { kind = kind, row = row, number = number, form = row.form, item = row.stone } or nil
  end
  -- Groudon and Kyogre with their orbs, on either side
  function G.primal(b, mon)
    if not opts.allowed(b) or opts.changed(b, mon) or not opts.option(Core.OPTION.primal) then return nil end
    local row = rules:primal(mon)
    local number = row and opts.numberOf(row.form)
    return number and { kind = "primal", row = row, number = number, form = row.form, item = row.orb, primal = row.base } or nil
  end

  -- ------- the moves menu
  local function offers(b, mon)
    local out = {}
    for _, kind in ipairs(G.kinds or Gimmicks.KINDS) do if G.can(b, mon, kind) then out[#out + 1] = kind end end
    return out
  end
  -- what the button shows while a Pokémon chooses -> kind, it is picked, more than one. Asked every frame,
  -- so it is worked out once a turn.
  function G.shown(b, mon)
    local state = G.state(b)
    local turn = opts.turn(b)
    if state.shownFor ~= mon or state.shownTurn ~= turn or state.stale then
      state.shownFor, state.shownTurn, state.stale = mon, turn, nil
      state.offers = offers(b, mon)
    end
    local list = state.offers
    if #list == 0 then return nil end
    if state.picked[mon] then return state.picked[mon], true, #list > 1 end
    for _, kind in ipairs(list) do if kind == state.focus[mon] then return kind, false, #list > 1 end end
    return list[1], false, #list > 1
  end
  -- R, or a tap on it: on or off
  function G.toggle(b, mon)
    local kind, on = G.shown(b, mon)
    if not kind then return false end
    G.state(b).picked[mon] = not on and kind or nil
    return true
  end
  -- L, or a tap on CYCLE: the next one
  function G.cycle(b, mon)
    local kind, _, more = G.shown(b, mon)
    if not more then return false end
    local state = G.state(b)
    for i, other in ipairs(state.offers) do
      if other == kind then
        state.focus[mon], state.picked[mon] = state.offers[i % #state.offers + 1], nil
        return true
      end
    end
  end
  -- its move is chosen
  function G.commit(b, mon)
    local state = b.ndxPower
    if not (state and state.picked[mon]) then return end
    state.waiting[mon], state.picked[mon], state.stale = state.picked[mon], nil, true
  end
  -- asked again: what it was told is taken back
  function G.recall(b, mon)
    local state = b.ndxPower
    if state and state.waiting[mon] then state.waiting[mon], state.stale = nil, true end
  end
  -- the choice starts over
  function G.reset(b)
    local state = b.ndxPower
    if state then state.waiting, state.picked, state.stale = {}, {}, true end
  end

  -- ------- the change
  -- What is due before the next move: a list of { mon, change }, in the order of `mons` (the fastest first).
  -- moving(mon): it has yet to move this turn.
  function G.due(b, mons, moving)
    local out, sides, state = {}, {}, G.state(b)
    for _, mon in ipairs(mons) do
      local side, change = opts.side(b, mon), nil
      if side and moving(mon) then
        if state.waiting[mon] then change = G.can(b, mon, state.waiting[mon])
        elseif side == 2 and not opts.mine(b, mon) and plan(b) then change = G.can(b, mon, plan(b).kind) end
      end
      if change and not sides[side] then
        sides[side] = true
        out[#out + 1] = { mon = mon, change = change }
      end
    end
    return out
  end
  -- it has happened
  function G.spent(b, mon, change)
    local state = G.state(b)
    state.done[opts.key(b, mon)], state.waiting[mon], state.stale = change, nil, true
    if change.kind ~= "primal" then Core.use(state.uses, change.kind, { side = opts.side(b, mon) - 1 }) end
  end
  -- a stone or an orb nobody can take from it
  function G.keeps(mon, item)
    local base = opts.baseOf(idOf(mon) or "")
    for _, row in ipairs(opts.data.megas) do if row.stone == item.id and row.base == base then return true end end
    for _, row in ipairs(opts.data.primals) do if row.orb == item.id and row.base == base then return true end end
    return false
  end
  -- what it has become: the kind, and whose Primal form or which Tera Type
  function G.markOf(b, mon)
    local change = b.ndxPower and b.ndxPower.done[opts.key(b, mon)]
    if change then return change.kind, change.primal or change.type end
  end

  -- the words before a change and after it. who: the Pokémon as a line names it; trainer: its trainer's name
  function G.lines(change, who, trainer)
    local base = opts.name(change.row.base)
    if change.kind == "primal" then
      return nil, ("%s’s Primal Reversion! It reverted to its primal form!"):format(who)
    elseif change.row.message == "wish" then
      return ("%s’s fervent wish has reached %s!"):format(trainer, who),
        ("%s has Mega Evolved into Mega %s!"):format(who, base)
    end
    return ("%s’s %s is reacting to %s’s Mega Ring!"):format(who, title(byId[change.item].slug:gsub("%-", " ")), trainer),
      ("%s has Mega Evolved into Mega %s%s!"):format(who, base, Gimmicks.suffix(change.form))
  end
  return G
end

-- The key items at the player's next step in the open. opts: mod, game, free() (nothing else is going on).
function Gimmicks.watch(G, opts)
  local mod, game = opts.mod, opts.game
  mod.events:on("world.stepped", function()
    if not opts.free() then return end
    local item = G.hand()
    if not item then return end
    local box = game.stack and mod.ui and mod.ui.TextBox
    if box then game.stack:push(box.new(game, ("%s received the %s!"):format(game.player.name, title(item.name)))) end
  end)
end

return Gimmicks
