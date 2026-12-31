-- Mega Evolution, Primal Reversion, Ultra Burst, Z-Moves and Terastallization on the DS games: the items, who can, what the player
-- picked and a trainer's plan. The rules are the other games' (src/gimmicks/core.lua, data/gimmicks.lua); how a battle is
-- changed is src/gen4/power_ups.lua's and src/gen5/power_ups.lua's. DEVELOPMENT.md "Mega Evolution on the DS
-- games", "Z-Moves on the DS games" and "Terastallization on the DS games".
local Gimmicks = {}

-- what the DS games can do so far, in the order R and the button go through
Gimmicks.KINDS = { "mega", "ultra", "z", "tera" }
-- a key item nothing happens with
local KEY_BASE, HELD_BASE = "LOCK_CAPSULE", "PROTECTOR"
-- the cartridges have a Red Orb and a Blue Orb of their own, key items nobody can hold
local IDS = { RED_ORB = "PRIMAL_RED_ORB", BLUE_ORB = "PRIMAL_BLUE_ORB" }
local FOE_KINDS = { mega = true, z = true, tera = true }
-- too long for the Bag's list, or not as its slug has it
local SHORT = { ULTRANECROZIUM_Z = "Ultranecro. Z", Z_RING = "Z-Ring", ELECTRIC_SHARD = "Electr. Shard",
  FIGHTING_SHARD = "Fight. Shard" }

-- a Z-Move whose name has no room on a button of the moves menu
local MENU = { SUPERSONIC_SKYSTRIKE = "Skystrike", NEVER_ENDING_NIGHTMARE = "Nightmare",
  SOUL_STEALING_7_STAR_STRIKE = "7-Star Strike", LIGHT_THAT_BURNS_THE_SKY = "Burns the Sky",
  SEARING_SUNRAZE_SMASH = "Sunraze Smash", MENACING_MOONRAZE_MAELSTROM = "Moonraze Maelstrom",
  LETS_SNUGGLE_FOREVER = "Snuggle Forever", SPLINTERED_STORMSHARDS = "Stormshards",
  CLANGOROUS_SOULBLAZE = "Soulblaze" }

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
-- name(id) (a species as this game writes it), move(n) (a move's name, by its National number), badges (slug ->
-- how many, data/vending.lua's), effects (the registry of item effects) and shard(item, ctx) (a Tera Shard is used).
function Gimmicks.items(opts)
  local out, whose = {}, {}
  for _, row in ipairs(opts.data.megas) do if row.stone then whose[row.stone] = row.base end end
  for _, row in ipairs(opts.data.primals) do whose[row.orb] = row.base end
  local function user(id)
    if id:find("^TAPU_") then return "a Tapu" elseif id == "KOMMO_O" then return "Kommo-o"
    elseif id == "RAICHU_ALOLA" then return "Alolan " .. opts.name("RAICHU")
    elseif id == "NECROZMA_ULTRA" then return "Ultra " .. opts.name("NECROZMA") end
    return opts.name(id)
  end
  for _, item in ipairs(opts.data.items) do
    local text, base
    if item.id == "MEGA_RING" then
      text, base = "A ring set with a mysterious stone. It lets a Pokémon holding its Mega Stone Mega Evolve in battle.", KEY_BASE
    elseif item.kind == "megaStone" then
      text = ("One of the mysterious Mega Stones. If %s holds it, it can Mega Evolve in battle."):format(opts.name(whose[item.id]))
    elseif item.kind == "orb" then
      text = ("A shiny orb full of the power of nature. %s returns to its Primal form when it holds it."):format(opts.name(whose[item.id]))
    end
    if item.id == "Z_RING" then
      text, base = "A mysterious ring. It lets a Pokémon holding the right Z-Crystal use a Z-Move once a battle.", KEY_BASE
    elseif item.kind == "zCrystal" and item.type then
      text = ("Z-Power in the shape of a crystal. It upgrades one %s-type move of its holder to a Z-Move."):format(title(item.type))
    elseif item.kind == "zCrystal" then
      text = ("Z-Power in the shape of a crystal. It upgrades %s to a Z-Move when %s holds it."):format(opts.move(item.move), user(item.users[1]))
    end
    local effect
    if item.id == "TERA_ORB" then
      text, base = "An orb that stores Terastal energy. It lets one Pokémon a battle Terastallize.", KEY_BASE
    elseif item.kind == "teraShard" then
      text = ("A shard of a crystal. %d of them change a Pokémon’s Tera Type to %s."):format(opts.data.tera.shardsNeeded, title(item.type))
      effect = item.id
      opts.effects:register(item.id, { use = function(ctx) return opts.shard(item, ctx) end,
        needsTarget = true, field = true, battle = false })
    end
    if text then
      out[#out + 1] = { effect = effect, id = IDS[item.id] or item.id, slug = item.slug, name = SHORT[item.id], index = item.index, price = item.price,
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
--   lane(b, mon)     which of the player's places on the field it stands at
--   dynamax() -> Galar Rising's exports.dynamaxButton (api 2 or later), or nil
--   changed(b, mon)  it is a copy of another (Transform)
--   ownTypes(mon) -> the names of its species' types          seed(mon) -> a number that stays its own
--   tera(mon) -> the Tera Type Tera Shards gave it, or nil; setTera(mon, type) -> it was kept
--   moves(b, mon) -> its moves, each with an `id`; move(b, move) -> { type = "FIRE", category = "physical",
--                    "special" or "status", power }          worth(b, mon, z, target) -> a trainer's Z-Move would do something
function Gimmicks.new(opts)
  local G, Core = { opts = opts }, opts.Core
  local TERA = {}
  for _, name in ipairs(opts.data.tera.types) do TERA[name] = true end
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
    knows = opts.knows, gender = opts.gender, moveNational = function(move) return type(move) == "table" and move.id or move end,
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

  -- Galar Rising's Dynamax, one more kind on the button: it keeps its own pick and its own count
  local dx, DYNAMAX = nil, { kind = "dynamax" }
  local function dynamaxed(mon) return dx ~= nil and dx.picked(mon) == true end

  -- ------- a battle's own
  function G.state(b)
    if not b.ndxPower then
      dx = dx or opts.dynamax and opts.dynamax() or nil
      b.ndxPower = { uses = Core.newUses(), picked = {}, waiting = {}, done = {}, focus = {}, armed = {} }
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
          state.plan = { kind = answer.kind, slot = tonumber(answer.slot), teraType = TERA[answer.teraType] and answer.teraType or nil }
        end
      end
    end
    return state.plan or nil
  end

  -- the row of the change a Pokémon can make now, or nil
  function G.can(b, mon, kind)
    local state, mine, key = G.state(b), opts.mine(b, mon), opts.key(b, mon)
    local done = state.done[key]
    if done and not Core.after(done.kind, kind) or dx and dx.active(mon) then return nil end
    if kind == "dynamax" then return mine and dx and dx.can(b, mon) == true and DYNAMAX or nil end
    if not opts.allowed(b) or opts.changed(b, mon) then return nil end
    local own
    if not mine then
      own = opts.side(b, mon) == 2 and plan(b)
      if not (own and own.kind == kind and own.slot == opts.place(b, mon)) then return nil end
    end
    if not Core.ready(state.uses, kind, { side = opts.side(b, mon) - 1, player = mine, trainers = not mine,
        place = mine and opts.lane(b, mon) or nil, user = key,
        hasKey = G.has, option = opts.option, key = key, turn = opts.turn(b) }) then return nil end
    if kind == "z" then
      local moves, any = {}, false
      for _, move in ipairs(opts.moves(b, mon)) do
        local z = rules:zMove(mon, move, opts.move(b, move))
        if z then moves[move.id], any = z, true end
      end
      return any and { kind = "z", moves = moves } or nil
    end
    if kind == "tera" then
      local form = rules:teraForm(mon)
      return { kind = "tera", type = G.teraType(mon, own and own.teraType), form = form,
        number = form and opts.numberOf(form) or nil }
    end
    local row = rules[kind](rules, mon)
    local number = row and opts.numberOf(row.form)
    return number and { kind = kind, row = row, number = number, form = row.form, item = row.stone or row.item } or nil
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
    if G.can(b, mon, "dynamax") then out[#out + 1] = "dynamax" end
    return out
  end
  -- what the button shows while a Pokémon chooses -> kind, it is picked, more than one, its Tera Type. Asked every frame,
  -- so it is worked out once a turn.
  function G.shown(b, mon)
    local state = G.state(b)
    local turn = opts.turn(b)
    if state.shownFor ~= mon or state.shownTurn ~= turn or state.stale then
      state.shownFor, state.shownTurn, state.stale = mon, turn, nil
      state.offers = offers(b, mon)
      state.teraType = G.teraType(mon)
    end
    local list = state.offers
    if #list == 0 then return nil end
    if dynamaxed(mon) then
      state.picked[mon] = nil
      return "dynamax", true, #list > 1, state.teraType
    end
    if state.picked[mon] then return state.picked[mon], true, #list > 1, state.teraType end
    for _, kind in ipairs(list) do if kind == state.focus[mon] then return kind, false, #list > 1, state.teraType end end
    return list[1], false, #list > 1, state.teraType
  end
  -- how many it can offer (after shown)
  function G.count(b) return #G.state(b).offers end
  -- R, or a tap on it: on or off
  function G.toggle(b, mon)
    local kind, on = G.shown(b, mon)
    if not kind then return false end
    if kind == "dynamax" then return dx.pick(b, mon, not on) == true end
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
        if dynamaxed(mon) then dx.pick(b, mon, false) end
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
    if state then state.waiting, state.picked, state.armed, state.stale = {}, {}, {}, true end
  end
  -- everyone has been asked
  function G.settled(b)
    local state = b.ndxPower
    if state then state.waiting, state.picked, state.stale = {}, {}, true end
  end

  -- the Z-Moves of the one that chooses, while they are picked: a move's number -> its Z-Move
  function G.zShown(b, mon)
    local state = b.ndxPower
    if not state or state.picked[mon] ~= "z" then return nil end
    if state.zFor ~= mon or state.zTurn ~= opts.turn(b) then
      local change = G.can(b, mon, "z")
      state.zFor, state.zTurn, state.zMoves = mon, opts.turn(b), change and change.moves or nil
    end
    return state.zMoves
  end
  -- what a button says for a move that would be the Z-Move z. named(number) -> a move's name
  function G.zName(z, own, named)
    if z.status then return "Z-" .. own end
    return MENU[z.id] or named(z.num)
  end
  -- What the move chosen (its number) becomes this turn, for whoever was told to or whose trainer planned it: once
  -- a turn, before the first move. target: whom a trainer's is meant for.
  function G.arm(b, mon, id, target)
    local z = G.arms(b, mon, id, target)
    if z then G.state(b).armed[mon] = z end
    return z
  end
  -- the same, asked only
  function G.arms(b, mon, id, target)
    local state = G.state(b)
    if state.armed[mon] then return nil end
    local mine = state.waiting[mon] == "z"
    local own = not mine and opts.side(b, mon) == 2 and not opts.mine(b, mon) and plan(b)
    if not mine and not (own and own.kind == "z") then return nil end
    local change = G.can(b, mon, "z")
    local z = change and change.moves[id]
    if not z or own and (z.status or not opts.worth(b, mon, z, target)) then return nil end
    return z
  end
  -- its Z-Move, while it still has the crystal it takes
  function G.armed(b, mon)
    local z = b.ndxPower and b.ndxPower.armed[mon]
    return z and opts.heldOf(mon) == byId[z.crystal].index and z or nil
  end
  function G.disarm(b, mon) if b.ndxPower then b.ndxPower.armed[mon] = nil end end

  -- ------- the change
  -- What is due before the next move: a list of { mon, change }, in the order of `mons` (the fastest first).
  -- moving(mon): it has yet to move this turn.
  function G.due(b, mons, moving)
    local out, sides, state = {}, {}, G.state(b)
    for _, mon in ipairs(mons) do
      local side, change = opts.side(b, mon), nil
      if side and moving(mon) then
        local kind = state.waiting[mon] or side == 2 and not opts.mine(b, mon) and plan(b) and plan(b).kind
        if kind and kind ~= "z" then change = G.can(b, mon, kind) end
      end
      -- (each of the player's own; one of a trainer's)
      if change and not sides[side] then
        sides[side] = not opts.mine(b, mon)
        out[#out + 1] = { mon = mon, change = change }
      end
    end
    return out
  end
  -- it has happened
  function G.spent(b, mon, change)
    local state = G.state(b)
    if change.kind == "z" then state.armed[mon] = nil else state.done[opts.key(b, mon)] = change end
    state.waiting[mon], state.stale = nil, true
    if change.kind ~= "primal" then
      local key = opts.key(b, mon)
      Core.use(state.uses, change.kind, { side = opts.side(b, mon) - 1, key = key, turn = opts.turn(b), user = key,
        place = opts.mine(b, mon) and opts.lane(b, mon) or nil })
    end
  end

  -- ------- Terastallization
  -- Its Tera Type: its species' own (Ogerpon, Terapagos), what Tera Shards made it, or one of its species' types.
  -- planned: a trainer mod's
  function G.teraType(mon, planned)
    local fixed = rules:teraFixed(mon)
    if planned and not fixed then return planned end
    return rules:teraType(mon, opts.ownTypes(mon), opts.seed(mon), not fixed and opts.tera(mon) or nil)
  end
  -- the change of one that has Terastallized, or nil
  function G.tera(b, mon)
    local change = b.ndxPower and b.ndxPower.done[opts.key(b, mon)]
    return change and change.kind == "tera" and change or nil
  end
  -- It Terastallizes. own: the names of its types until now
  function G.terastallize(mon, change, own)
    change.own, change.spent, change.always = own, {}, opts.baseOf(idOf(mon) or "") == "TERAPAGOS"
  end
  -- The bonus of its move of a type ("STELLAR": its Tera Blast), in place of the usual one
  function G.teraStab(b, change, kind, adaptable)
    local stellar, now = change.type == "STELLAR", opts.turn(b)
    return Core.stab(kind, { types = change.own, tera = change.type, adaptability = adaptable and not stellar,
      stellarFresh = stellar and (change.always or (change.spent[kind] or now) == now) })
  end
  -- such a move has hit: the Stellar type strengthens each type for one turn
  function G.teraSpent(b, change, kind)
    if change.type == "STELLAR" then change.spent[kind] = change.spent[kind] or opts.turn(b) end
  end
  -- A Tera Shard is used on one. have: how many the Bag holds; take(n): n more of them go.
  function G.useShard(mon, item, have, take)
    local none = "It won’t have any effect."
    if type(mon) ~= "table" or mon.egg then return "failed", { none } end
    local ok, why = rules:useShard(mon, item.type, have, G.teraType(mon))
    if why == "few" then
      return "failed", { ("It takes %d Tera Shards of a type to change a Tera Type."):format(opts.data.tera.shardsNeeded) }
    elseif not ok or not opts.setTera(mon, item.type) then return "failed", { none } end
    take(opts.data.tera.shardsNeeded - 1)
    return "consumed", { ("%s’s Tera Type is now %s!"):format(opts.nameOf(mon), title(item.type)) }
  end

  -- a stone or an orb nobody can take from it
  function G.keeps(mon, item)
    if item.kind == "zCrystal" then return true end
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
    if change.kind == "primal" then
      return nil, ("%s’s Primal Reversion! It reverted to its primal form!"):format(who)
    elseif change.kind == "ultra" then
      return ("Bright light is about to burst out of %s!"):format(who),
        ("%s regained its true power through Ultra Burst!"):format(who)
    elseif change.kind == "tera" then
      return nil, ("%s Terastallized into the %s-type!"):format(who, title(change.type))
    end
    local base = opts.name(change.row.base)
    if change.row.message == "wish" then
      return ("%s’s fervent wish has reached %s!"):format(trainer, who),
        ("%s has Mega Evolved into Mega %s!"):format(who, base)
    end
    return ("%s’s %s is reacting to %s’s Mega Ring!"):format(who, title(byId[change.item].slug:gsub("%-", " ")), trainer),
      ("%s has Mega Evolved into Mega %s%s!"):format(who, base, Gimmicks.suffix(change.form))
  end

  -- ------- Z-Power
  local STATS = { atk = "attack", def = "defense", spa = "specialAttack", spd = "specialDefense", spe = "speed",
    accuracy = "accuracy", evasion = "evasion" }
  local ORDER = { "atk", "def", "spa", "spd", "spe", "accuracy", "evasion" }
  local WORDS = { atk = "Attack", def = "Defense", spa = "Sp. Atk", spd = "Sp. Def", spe = "Speed",
    accuracy = "accuracy", evasion = "evasiveness" }
  function G.zLines(who)
    return ("%s surrounded itself with its Z-Power!"):format(who), ("%s unleashed its full force Z-Move!"):format(who)
  end
  -- What the Z-Power of a status move does before the move: does what `how` can and returns the words, or nil.
  -- how: raise(stat, by) -> it moved, heal() -> it did, ghost() (Curse), focus(), restore() (lowered stats), all -> it did,
  -- center() (draws the foes' moves), next() (whoever takes its place is healed)
  function G.zStatus(z, who, how)
    local row = z.status or {}
    local effect = row.effect
    if effect == "curse" then effect = how.ghost() and "heal" or nil end
    if row.boost then
      local raised, top = {}, 0
      for _, key in ipairs(ORDER) do
        local by = tonumber(row.boost[key]) or 0
        if by > 0 and how.raise(STATS[key], by) then
          raised[#raised + 1], top = WORDS[key], math.max(top, by)
        end
      end
      if #raised == 0 then return nil end
      return ("%s boosted its %s%s using its Z-Power!"):format(who, #raised == 1 and raised[1] or "stats",
        top >= 3 and " drastically" or top == 2 and " sharply" or "")
    elseif effect == "heal" then return how.heal() and who .. " restored its HP using its Z-Power!" or nil
    elseif effect == "crit2" then return how.focus() and who .. " boosted its critical-hit ratio using its Z-Power!" or nil
    elseif effect == "clearnegativeboost" then
      return how.restore() and who .. " returned its decreased stats to normal using its Z-Power!" or nil
    elseif effect == "redirect" then
      return how.center and how.center() and who .. " became the center of attention using its Z-Power!" or nil
    elseif effect == "healreplacement" then how.next() end
  end
  function G.zHealed(who) return ("The Z-Power healed %s!"):format(who) end
  return G
end

-- What finds Galar Rising's Dynamax for `new`: its exports.dynamaxButton, api 2 or later, told that our button
-- shows it wherever ours() says one stands. The mod is asked for as a battle begins: it may load after this one.
function Gimmicks.dynamax(mod, ours)
  return function()
    local ok, found = pcall(function() return type(mod.find) == "function" and mod.find("max_raids") or nil end)
    local api = ok and type(found) == "table" and type(found.exports) == "table" and found.exports.dynamaxButton or nil
    if type(api) ~= "table" or (tonumber(api.api) or 0) < 2 then return nil end
    for _, name in ipairs({ "can", "pick", "picked", "active", "host" }) do
      if type(api[name]) ~= "function" then return nil end
    end
    api.host(ours)
    return api
  end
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
