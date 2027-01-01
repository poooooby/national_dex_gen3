-- The cartridge's own moves that the Black / White engine shows but has no rules for: Transform, Trick, Wish,
-- Memento, Attract, Sucker Punch, Rollout ... Written as move_effects.lua's (its header says what an entry can have),
-- by the moves' numbers; what they need between two moves is cart_rules.lua's.
--
-- An engine that has learned one of them does it itself: CartMoves.gaps leaves that move out.
local CartMoves = {}
local floor, max, min = math.floor, math.max, math.min

-- ------- what the engine does by now
-- Its source is asked for each effect number. KNOWN: where one of ours stands in it today without being done (the list
-- of moves that can't be copied, the reach of a tornado).
local KNOWN = { [83] = 1, [95] = 1, [97] = 1, [173] = 1 }
-- (tables that go by an item, a type or a target)
local OTHERS = { "boost", "pinch", "spreads", "whole", "itemType", "orbs" }
function CartMoves.mentions(source, n)
  local count = 0
  for _, pattern in ipairs({ "%f[%w]e==" .. n .. "%f[%D]", "effect==" .. n .. "%f[%D]", "%[" .. n .. "%]=" }) do
    for _ in source:gmatch(pattern) do count = count + 1 end
  end
  return count
end
-- the engine's own code, or nil where a game can't read it
local FILES = { "MoveEffects", "Rules", "Gear", "Formation" }
function CartMoves.clean(source)
  for _, name in ipairs(OTHERS) do source = source:gsub("local " .. name .. "=%b{}", "") end
  return source
end
function CartMoves.source(require)
  local ok, text = pcall(function()
    local readFs, out = require("src.import.CacheBlob").readFs, {}
    for i, name in ipairs(FILES) do out[i] = assert(readFs("src/core/game5/battle/" .. name .. ".lua")) end
    out[#out + 1] = assert(readFs("src/core/game5/Battle.lua"))
    return CartMoves.clean(table.concat(out, "\n"))
  end)
  return ok and text or nil
end
-- move number -> how much more often it is a critical hit, by the moves' own records; 6 is always
function CartMoves.sharp(cart, count)
  local out = {}
  for id = 1, count do
    local by = cart:member("a/0/2/1", id):byte(15)
    if by > 0 then out[id] = by end
  end
  return out
end
-- entries without those the engine has. effectOf(move number); source: nil where it can't be read.
function CartMoves.gaps(entries, effectOf, source)
  if not source then return entries, 0 end
  local out, left = {}, 0
  for id, entry in pairs(entries) do
    local n = effectOf(id)
    if entry.asks ~= false and CartMoves.mentions(source, n) > (entry.known or KNOWN[n] or 0) then left = left + 1
    else out[id] = entry end
  end
  return out, left
end

-- K: battle_rules.lua's questions with cart_rules.lua's, M: move_effects.lua's.
-- opts: known(number) (one a Pokemon can have), count (how many moves the cartridge has), flags(number) -> its flags.
function CartMoves.entries(K, M, opts)
  local T, Rules, dice = M.tools, K.Rules, K.dice
  local tell, called, is = K.tell, K.called, K.is
  local me, them, state, covered = T.me, T.them, T.state, T.covered
  local shift, nudge, status, double = T.shift, T.nudge, T.status, T.double
  local NORMAL, FIGHTING, FLYING, POISON, GROUND, ROCK, BUG, GHOST, STEEL, FIRE, WATER, GRASS, ELECTRIC, PSYCHIC, ICE, DRAGON, DARK =
    0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16
  local PARALYZED, ASLEEP, FROZEN, BURNED, POISONED = 1, 2, 3, 4, 5
  local OBLIVIOUS, INSOMNIA, MULTITYPE, TRUANT, SIMPLE = 12, 15, 121, 54, 86
  local STRUGGLE, SKETCH, CHATTER = 165, 166, 448
  local E = {}

  local function field(a) return a.b.ndxField end
  local function mine(a) return Rules.side(a.b, a.source) end
  local function theirs(a) return K.against(a.b, a.source) end
  local function doubles(a) return (a.b.format or 0) ~= 0 end
  local function numbers(text)
    local out = {}
    for n in text:gmatch("%d+") do out[tonumber(n)] = true end
    return out
  end
  -- it is its user's, whomever the engine names as its target: no shield of the other's is in its way
  local function own(entry)
    local before = entry.before
    entry.once = true
    entry.before = function(a)
      a.move.target = 7
      if before then return before(a) end
    end
    return entry
  end
  local function mine_(fn, more) return own(status(fn, more)) end
  local function foe(a)
    local list = K.foes(a.b, a.source)
    return list[dice(max(1, #list))]
  end
  -- another move in its place
  local function use(a, id, at)
    if not at or at.hp <= 0 or at == a.source then at = foe(a) end
    a.b:call(a.source, at or a.source, id)
  end
  local function asleep(a, mon) return mon.status == ASLEEP or K.key(a.b, mon) == "COMATOSE" end
  local function dreams(a) return me(a).ndxDreams == a.b.turn or K.key(a.b, a.source) == "COMATOSE" end
  local function set(a, mon, key, value, text)
    if state(a, mon)[key] then return false end
    state(a, mon)[key] = value
    tell(a.b, called(a.b, mon) .. text)
  end

  -- ------- another move
  local NO_METRONOME = numbers("68 102 118 119 144 165 166 168 173 182 194 197 203 214 243 264 266 267 270 271 274 289 343 364 382 383 "
    .. "415 448 469 476 495 501 511 516 546 547 548 553 554 555 557 502 607 621 622")
  E[118] = mine_(function(a)
    local id
    repeat id = dice(opts.count) until not NO_METRONOME[id]
    use(a, id)
  end)
  local NO_TALK = numbers("13 19 76 91 102 117 118 119 130 143 165 166 214 253 264 267 274 291 340 382 383 448 467 507 553 554 173")
  E[214] = mine_(function(a)
    local list = {}
    for _, slot in ipairs(a.source.moves) do
      if not NO_TALK[slot.id] and a.b:move(slot.id).effect ~= 272 then list[#list + 1] = slot.id end
    end
    if not dreams(a) or #list == 0 then return false end
    use(a, list[dice(#list)])
  end)
  E[173] = { before = function(a) if not dreams(a) then return false end end }
  E[267] = mine_(function(a) use(a, K.place(a.b).move, a.target) end)
  local NO_FIRST = numbers("68 243 368 264 448 168 343 382 165 14")
  E[382] = mine_(function(a)
    local move = K.waits(a.b, a.target)
    if K.allied(a.b, a.source, a.target) or not move or move.category == 0 or NO_FIRST[move.id] then return false end
    me(a).ndxFirstOff = a.b.turn
    use(a, move.id, a.target)
    if me(a) then me(a).ndxFirstOff = nil end
  end)
  E[166] = status(function(a)
    local last, slot = them(a).last, nil
    if me(a).transformed or not last or last.id == STRUGGLE or last.id == SKETCH or last.id == CHATTER or not opts.known(last.id) then return false end
    for _, one in ipairs(a.source.moves) do
      if one.id == last.id then return false end
      if one.id == SKETCH then slot = one end
    end
    if not slot then return false end
    slot.id, slot.ppUps = last.id, nil
    slot.pp = a.b.data:pp(slot)
    tell(a.b, called(a.b, a.source) .. " sketched " .. last.name .. "!")
  end)

  -- ------- how it looks, and what it is
  E[144] = status(function(a)
    if covered(a) or not K.transform(a.b, a.source, a.target) then return false end
    tell(a.b, called(a.b, a.source) .. " transformed into " .. a.b:label(a.target) .. "!")
  end)
  E[150] = mine_(function(a) tell(a.b, "But nothing happened!") end)
  local function turns(a, mon, first, second)
    K.become(a.b, mon, first, second or first)
    tell(a.b, called(a.b, mon) .. " transformed into the " .. K.typeName(a.b, first) .. " type!")
  end
  E[160] = mine_(function(a)
    local list = {}
    for _, slot in ipairs(a.source.moves) do
      local kind = a.b:move(slot.id).kind
      if not is(a.b, a.source, kind) then list[#list + 1] = kind end
    end
    if #list == 0 or T.fixed(a, a.source) then return false end
    turns(a, a.source, list[dice(#list)])
  end)
  E[176] = status(function(a)
    local last, list = them(a).last, {}
    if not last or T.fixed(a, a.source) then return false end
    for kind = 0, 16 do
      if not is(a.b, a.source, kind) and K.versus(a.b, a.source, last.kind, kind) < 1 then list[#list + 1] = kind end
    end
    if #list == 0 then return false end
    turns(a, a.source, list[dice(#list)])
  end)
  E[293] = mine_(function(a)
    local kind = K.place(a.b).kind
    if T.fixed(a, a.source) or K.types(a.b, a.source)[1] == kind and K.types(a.b, a.source)[2] == kind then return false end
    turns(a, a.source, kind)
  end)
  E[487] = status(function(a)
    local types = K.types(a.b, a.target)
    if covered(a) or T.fixed(a, a.target) or types[1] == WATER and types[2] == WATER then return false end
    turns(a, a.target, WATER)
  end)
  E[513] = status(function(a)
    if T.fixed(a, a.source) then return false end
    local types = K.types(a.b, a.target)
    K.become(a.b, a.source, types[1], types[2])
    me(a).ndxType3 = them(a).ndxType3
    tell(a.b, called(a.b, a.source) .. "'s type changed to match " .. called(a.b, a.target) .. "'s!")
  end)

  -- ------- Abilities
  local function settles(a) return K.settles(a.move.id, K.key(a.b, a.source), K.key(a.b, a.target)) end
  local function gives(a, mon, n)
    state(a, mon).ndxAbility = n
    tell(a.b, called(a.b, mon) .. " acquired " .. K.abilityName(a.b, n) .. "!")
  end
  E[272] = status(function(a)
    local n = Rules.ability(a.b, a.target)
    if n == 0 or n == Rules.ability(a.b, a.source) or not settles(a) then return false end
    gives(a, a.source, n)
  end)
  E[285] = status(function(a)
    local one, other = Rules.ability(a.b, a.source), Rules.ability(a.b, a.target)
    if one == 0 or other == 0 or not settles(a) then return false end
    me(a).ndxAbility, them(a).ndxAbility = other, one
    tell(a.b, called(a.b, a.source) .. " swapped Abilities with its target!")
  end)
  E[380] = status(function(a)
    if covered(a) or Rules.ability(a.b, a.target) == 0 or not settles(a) then return false end
    them(a).ndxAbility = 0
    tell(a.b, called(a.b, a.target) .. "'s Ability was suppressed!")
  end)
  E[388] = status(function(a)
    if covered(a) or not settles(a) then return false end
    gives(a, a.target, INSOMNIA)
    if a.target.status == ASLEEP then T.cure(a, a.target) end
  end)
  E[493] = status(function(a)
    if covered(a) or not settles(a) then return false end
    gives(a, a.target, SIMPLE)
  end)
  E[494] = status(function(a)
    local n = Rules.ability(a.b, a.source)
    if covered(a) or n == 0 or not settles(a) then return false end
    gives(a, a.target, n)
  end)

  -- ------- stats and stages
  local ALL = { attack = 1, defense = 1, speed = 1, specialAttack = 1, specialDefense = 1 }
  E[187] = mine_(function(a)
    local mon, s = a.source, me(a)
    local cost = max(1, floor(mon.maxHp / 2))
    if mon.hp <= cost or (s[2] or 0) >= 6 then return false end
    mon.hp, s[2] = mon.hp - cost, 6
    tell(a.b, called(a.b, mon) .. " cut its own HP and maximized its Attack!")
  end)
  E[504] = mine_(function(a)
    if not shift(a, a.source, { defense = -1, specialDefense = -1, attack = 2, specialAttack = 2, speed = 2 }) then return false end
  end)
  E[174] = status(function(a)
    if not is(a.b, a.source, GHOST) then
      if not shift(a, a.source, { speed = -1, attack = 1, defense = 1 }) then return false end
      return
    end
    if them(a).ndxCursed or a.target == a.source then return false end
    a.source.hp = max(0, a.source.hp - max(1, floor(a.source.maxHp / 2)))
    them(a).ndxCursed = true
    tell(a.b, called(a.b, a.source) .. " cut its own HP and laid a curse on " .. called(a.b, a.target) .. "!")
  end, { once = true, before = function(a) if not is(a.b, a.source, GHOST) then a.move.target = 7 end end })
  E[445] = status(function(a)
    if covered(a) or not K.opposite(a.source, a.target) or Rules.ability(a.b, a.target) == OBLIVIOUS then return false end
    shift(a, a.target, { specialAttack = -2 })
  end)
  E[268] = mine_(function(a)
    me(a).ndxCharged = true
    tell(a.b, called(a.b, a.source) .. " began charging power!")
    shift(a, a.source, { specialDefense = 1 })
  end)
  E[74] = mine_(function(a)
    local by = K.weather(a.b, a.source) == "sun" and 2 or 1
    shift(a, a.source, { attack = by, specialAttack = by })
  end)
  E[111] = mine_(function(a)
    me(a).ndxCurled = true
    shift(a, a.source, { defense = 1 })
  end)
  E[107] = mine_(function(a)
    me(a).ndxSmall = true
    shift(a, a.source, { evasion = 2 })
  end)
  E[475] = mine_(function(a)
    if not shift(a, a.source, { speed = 2 }) then return end
    me(a).ndxLight = (me(a).ndxLight or 0) + 1000
    tell(a.b, called(a.b, a.source) .. " became nimble!")
  end)
  local WHICH = { "attack", "defense", "specialAttack", "specialDefense", "speed", "accuracy", "evasion" }
  E[367] = status(function(a)
    local mon = K.allied(a.b, a.source, a.target) and a.target or a.source
    local list = {}
    if mon ~= a.source and covered(a) then return false end
    for _, name in ipairs(WHICH) do if Rules.room(a.b, mon, K.STAT[name], 1) then list[#list + 1] = name end end
    if #list == 0 then return false end
    shift(a, mon, { [list[dice(#list)]] = 2 })
  end, { once = true, before = function(a) if not K.allied(a.b, a.source, a.target) then a.move.target = 7 end end })
  local function trade(list, text)
    return status(function(a)
      for _, i in ipairs(list) do me(a)[i], them(a)[i] = them(a)[i], me(a)[i] end
      tell(a.b, called(a.b, a.source) .. " switched all " .. text .. " with the target!")
    end)
  end
  E[384], E[385] = trade({ 2, 5 }, "changes to its Attack and Sp. Atk"), trade({ 3, 6 }, "changes to its Defense and Sp. Def")
  E[391] = trade({ 2, 3, 4, 5, 6, 7, 8 }, "its stat changes")
  local function stats(a, mon)
    local s = state(a, mon)
    s.ndxStats = s.ndxStats or {}
    return s.ndxStats
  end
  E[379] = mine_(function(a)
    local data, mon = a.b.data, a.source
    local attack, defense = data:stat(mon, 2), data:stat(mon, 3)
    stats(a, mon)[2], stats(a, mon)[3] = defense, attack
    tell(a.b, called(a.b, mon) .. " switched its Attack and Defense!")
  end)
  local function share(one, other, text)
    return status(function(a)
      if covered(a) then return false end
      for _, i in ipairs({ one, other }) do
        local value = max(1, floor((a.b.data:stat(a.source, i) + a.b.data:stat(a.target, i)) / 2))
        stats(a, a.source)[i], stats(a, a.target)[i] = value, value
      end
      tell(a.b, called(a.b, a.source) .. " shared its " .. text .. " with the target!")
    end)
  end
  E[470], E[471] = share(3, 6, "guard"), share(2, 5, "power")
  E[254] = mine_(function(a)
    local s = me(a)
    if (s.ndxStock or 0) >= 3 then return false end
    s.ndxStock = (s.ndxStock or 0) + 1
    tell(a.b, called(a.b, a.source) .. " stockpiled " .. s.ndxStock .. "!")
    s.ndxStored = s.ndxStored or { defense = 0, specialDefense = 0 }
    for _, name in ipairs({ "defense", "specialDefense" }) do
      if Rules.room(a.b, a.source, K.STAT[name], 1) and shift(a, a.source, { [name] = 1 }) then s.ndxStored[name] = s.ndxStored[name] + 1 end
    end
  end)
  local function unstock(a)
    local s = me(a)
    local stored = s.ndxStored or {}
    s.ndxStock, s.ndxStored = nil, nil
    tell(a.b, called(a.b, a.source) .. "'s stockpiled effect wore off!")
    for _, name in ipairs({ "defense", "specialDefense" }) do
      if (stored[name] or 0) > 0 then nudge(a, a.source, { [name] = -stored[name] }) end
    end
  end
  E[255] = { before = function(a)
    if not me(a).ndxStock then return false end
    a.move.power = 100 * me(a).ndxStock
  end, done = function(a) if a.source.hp > 0 and me(a).ndxStock then unstock(a) end end }
  E[256] = mine_(function(a)
    local n = me(a).ndxStock
    if not n then return false end
    T.heal(a, a.source, a.source.maxHp * ({ 0.25, 0.5, 1 })[n])
    unstock(a)
  end)

  -- ------- HP and conditions
  local function bell(text)
    return mine_(function(a)
      tell(a.b, text)
      for _, mon in ipairs(K.party(a.b, a.source)) do
        if mon.status and mon.hp > 0 and not mon.egg then
          if a.b.stages[mon] then Rules.cure(a.b, mon) else mon.status, mon.sleepTurns = nil, nil end
        end
      end
      local other = K.partner(a.b, a.source)
      if other and other.status then Rules.cure(a.b, other) end
    end)
  end
  E[215], E[312] = bell("A bell chimed!"), bell("A soothing aroma wafted through the area!")
  E[287] = mine_(function(a)
    local n = a.source.status
    if not n or n == ASLEEP or n == FROZEN then return false end
    T.cure(a, a.source)
  end)
  E[375] = status(function(a)
    local n = a.source.status
    if not n or covered(a) or a.target.status or n > 6 then return false end
    if not Rules.afflict(a.b, a.target, min(n, POISONED), { minTurns = n == 6 and 15 or 0 }, a.source) then return false end
    T.cure(a, a.source)
  end)
  E[505] = status(function(a)
    return not covered(a) and T.heal(a, a.target, a.target.maxHp * (K.key(a.b, a.source) == "MEGA_LAUNCHER" and 3 / 4 or 1 / 2))
  end)
  E[355] = mine_(function(a)
    if not T.heal(a, a.source, a.source.maxHp / 2) then return false end
    me(a).ndxRoost = a.b.turn
  end)
  E[273] = mine_(function(a)
    local side, lane = mine(a), K.lane(a.b, a.source)
    side.ndxWish = side.ndxWish or {}
    if side.ndxWish[lane] then return false end
    side.ndxWish[lane] = { turn = a.b.turn + 1, amount = floor(a.source.maxHp / 2), name = a.b:label(a.source) }
    tell(a.b, called(a.b, a.source) .. " made a wish!")
  end)
  -- the user faints, and whoever takes its place is well again
  local function offers(what)
    return mine_(function(a)
      if not K.reserve(a.b, a.source) then return false end
      local side = mine(a)
      side.ndxOffered = side.ndxOffered or {}
      side.ndxOffered[K.lane(a.b, a.source)] = what
      a.source.hp = 0
    end)
  end
  E[361], E[461] = offers("wish"), offers("dance")
  E[262] = status(function(a)
    if covered(a) then return false end
    shift(a, a.target, { attack = -2, specialAttack = -2 })
    a.source.hp = 0
  end)
  E[171] = status(function(a)
    if covered(a) or not asleep(a, a.target) or them(a).ndxNightmare then return false end
    them(a).ndxNightmare = true
    tell(a.b, called(a.b, a.target) .. " began having a nightmare!")
  end)
  E[213] = status(function(a)
    if not K.charm(a.b, a.target, a.source) then return false end
  end)

  -- ------- what lasts on the user
  E[194] = mine_(function(a)
    me(a).ndxBond = true
    tell(a.b, called(a.b, a.source) .. " is hoping to take its attacker down with it!")
  end)
  E[288] = mine_(function(a)
    me(a).ndxGrudge = true
    tell(a.b, called(a.b, a.source) .. " wants its target to bear a grudge!")
  end)
  E[266] = mine_(function(a)
    me(a).ndxCenter = a.b.turn
    tell(a.b, called(a.b, a.source) .. " became the center of attention!")
  end)
  E[476] = E[266]
  E[277] = mine_(function(a)
    if not K.waitsAny(a.b, a.source) then return false end
    me(a).ndxCoat = a.b.turn
    tell(a.b, called(a.b, a.source) .. " shrouded itself with Magic Coat!")
  end)
  E[289] = mine_(function(a)
    if not K.waitsAny(a.b, a.source) then return false end
    me(a).ndxSnatch = a.b.turn
    tell(a.b, called(a.b, a.source) .. " is waiting for a target to make a move!")
  end)
  E[286] = mine_(function(a) return set(a, a.source, "ndxSealed", true, " sealed any moves its target shares with it!") end)
  local function aims(a)
    if covered(a) then return false end
    me(a).ndxSure = { at = a.target, till = a.b.turn + 1 }
    tell(a.b, called(a.b, a.source) .. " took aim at " .. called(a.b, a.target) .. "!")
  end
  E[170], E[199] = status(aims), status(aims)
  E[270] = mine_(function(a)
    local other = K.partner(a.b, a.source)
    if not other or not K.waits(a.b, other) then return false end
    state(a, other).ndxHelped = a.b.turn
    tell(a.b, called(a.b, a.source) .. " is ready to help " .. called(a.b, other) .. "!")
  end)

  -- ------- on the target
  E[180] = status(function(a)
    local last = them(a).last
    for _, slot in ipairs(last and a.target.moves or {}) do
      if slot.id == last.id and slot.pp > 0 then
        local by = min(4, slot.pp)
        slot.pp = slot.pp - by
        tell(a.b, "It reduced the PP of " .. called(a.b, a.target) .. "'s " .. last.name .. " by " .. by .. "!")
        return
      end
    end
    return false
  end)
  E[357] = status(function(a) return set(a, a.target, "ndxMiracle", true, " was identified!") end)
  E[373] = status(function(a) return not covered(a) and set(a, a.target, "ndxEmbargo", 5, " can't use items anymore!") end)
  -- what lives under the ground can't be lifted, nor Mega Gengar
  local LOW = { "DIGLETT_ALOLA", "DUGTRIO_ALOLA", "SANDYGAST", "PALOSSAND", "GENGAR_MEGA" }
  local function low(mon)
    if mon.id == 50 or mon.id == 51 then return true end
    for _, id in ipairs(LOW) do if K.slotOf(id) == mon.id then return true end end
    return false
  end
  E[477] = status(function(a)
    if covered(a) or low(a.target) or field(a).gravity or them(a).rooted or them(a).ndxGrounded or them(a).ndxFloat then return false end
    them(a).ndxFloat, them(a).magnet = 3, 3
    tell(a.b, called(a.b, a.target) .. " was hurled into the air!")
  end)
  E[432] = status(function(a)
    if not covered(a) then shift(a, a.target, { evasion = -1 }) end
    local side = Rules.side(a.b, a.target)
    for _, key in ipairs({ "reflect", "light", "mist", "safeguard", "spikes", "toxic", "rocks", "ndxWeb", "ndxVeil" }) do side[key] = nil end
    mine(a).ndxWeb = nil
    M.endTerrain(a.b)
  end)

  -- ------- held items
  local function sticks(a, mon) return (mon.item or 0) ~= 0 and (K.sticks and K.sticks(mon) or K.key(a.b, mon, a.source) == "STICKY_HOLD") end
  local function tricks(a)
    local one, other = a.source.item, a.target.item
    if covered(a) or (one or 0) == 0 and (other or 0) == 0 or sticks(a, a.source) or sticks(a, a.target) then return false end
    K.keeps(a.b, a.source)
    K.keeps(a.b, a.target)
    a.source.item, a.target.item = other, one
    tell(a.b, called(a.b, a.source) .. " switched items with its target!")
    for _, mon in ipairs({ a.source, a.target }) do
      state(a, mon).choice = nil
      if (mon.item or 0) ~= 0 then tell(a.b, called(a.b, mon) .. " obtained one " .. K.itemName(a.b, mon.item) .. "!") end
    end
  end
  E[271], E[415] = status(tricks), status(tricks)
  E[516] = status(function(a)
    if covered(a) or (a.source.item or 0) == 0 or (a.target.item or 0) ~= 0 or sticks(a, a.source) then return false end
    K.keeps(a.b, a.source)
    K.keeps(a.b, a.target)
    a.target.item, a.source.item = a.source.item, nil
    tell(a.b, called(a.b, a.target) .. " received " .. K.itemName(a.b, a.target.item) .. " from " .. called(a.b, a.source) .. "!")
  end)
  E[278] = mine_(function(a)
    local id = a.b.ndxHad[a.source]
    if not id or (a.source.item or 0) ~= 0 then return false end
    a.source.item = id
    tell(a.b, called(a.b, a.source) .. " found one " .. K.itemName(a.b, id) .. "!")
  end)
  E[168] = { after = function(a) K.steals(a.b, a.source, a.target) end }
  E[343] = E[168]
  E[282] = { after = function(a)
    local id = a.target.item
    if (id or 0) == 0 or sticks(a, a.target) then return end
    K.keeps(a.b, a.target)
    a.target.item, a.b.ndxHad[a.target] = nil, nil
    tell(a.b, called(a.b, a.source) .. " knocked off " .. called(a.b, a.target) .. "'s " .. K.itemName(a.b, id) .. "!")
  end }
  E[365] = { after = function(a)
    local id = a.target.item
    if not K.isBerry(id) or sticks(a, a.target) then return end
    a.target.item, a.b.ndxHad[a.target] = nil, nil
    tell(a.b, called(a.b, a.source) .. " stole and ate its target's " .. K.itemName(a.b, id) .. "!")
    if a.source.hp > 0 then K.feed(a.b, a.source, id) end
  end }
  E[450] = E[365]
  E[374] = { before = function(a)
    local id = a.source.item
    local row = (id or 0) ~= 0 and not K.barren(a.b, a.source) and not sticks(a, a.source) and K.thrown(a.b, id)
    if not row or row.power == 0 then return false end
    a.move.power, a.flung = row.power, id
    a.source.item, a.b.ndxHad[a.source] = nil, id
  end, after = function(a)
    local effect = a.flung and K.thrown(a.b, a.flung).effect
    if K.isBerry(a.flung) then return K.feed(a.b, a.target, a.flung) end
    local kind = ({ [100] = POISONED, [101] = BURNED, [71] = PARALYZED, [80] = POISONED })[effect]
    if kind then Rules.afflict(a.b, a.target, kind, { minTurns = effect == 100 and 15 or 0 }, a.source)
    elseif effect == 56 then K.flinch(a.b, a.target) end
  end }
  E[363] = { before = function(a)
    local id = a.source.item
    if not K.isBerry(id) or id > 212 or K.barren(a.b, a.source) then return false end
    local row = K.thrown(a.b, id)
    a.move.power, a.move.kind = row.gift, row.kind
    a.source.item, a.b.ndxHad[a.source] = nil, id
  end }
  -- the type of the plate or the drive it holds
  local PLATES = { FIRE, WATER, ELECTRIC, GRASS, ICE, FIGHTING, POISON, GROUND, FLYING, PSYCHIC, BUG, ROCK, GHOST, DRAGON, DARK, STEEL }
  E[449] = { types = true, before = function(a)
    local effect = Rules.held(a.b, a.source)
    if effect >= 126 and effect <= 141 then a.move.kind = PLATES[effect - 125] end
  end }
  local DRIVES = { [116] = WATER, [117] = ELECTRIC, [118] = FIRE, [119] = ICE }
  E[546] = { types = true, before = function(a)
    if not K.barren(a.b, a.source) then a.move.kind = DRIVES[a.source.item] or a.move.kind end
  end }

  -- ------- sides, the field and the order
  -- one shield after the other works half as often each time (the engine's always do)
  local function shield(a)
    local s, now = me(a), a.b.turn
    local chain = s.ndxChain and s.ndxChain.turn == now - 1 and s.ndxChain.count or 0
    if chain > 0 and dice(2 ^ min(chain, 6)) > 1 then s.ndxChain = nil return false end
    s.ndxChain = { turn = now, count = chain + 1 }
  end
  for _, id in ipairs({ 182, 197, 203 }) do E[id] = { before = shield, asks = false } end
  local function guard(key, text)
    return mine_(function(a)
      if shield(a) == false then return false end
      mine(a)[key] = a.b.turn
      tell(a.b, text .. " protected the team!")
    end)
  end
  E[469], E[501] = guard("ndxWide", "Wide Guard"), guard("ndxQuick", "Quick Guard")
  E[381] = mine_(function(a)
    if mine(a).ndxLucky then return false end
    mine(a).ndxLucky = 5
    tell(a.b, "The Lucky Chant shielded the team from critical hits!")
  end)
  E[300] = mine_(function(a)
    if field(a).mud then return false end
    field(a).mud = true
    tell(a.b, "Electricity's power was weakened!")
  end)
  E[356] = mine_(function(a)
    if field(a).gravity then return false end
    field(a).gravity = 5
    tell(a.b, "Gravity intensified!")
    for _, mon in ipairs(K.everyone(a.b)) do
      local s = state(a, mon)
      if s.hidden == "air" and s.charge then
        s.hidden, s.charge = nil, nil
        tell(a.b, called(a.b, mon) .. " fell from the sky due to the gravity!")
      end
      s.magnet, s.ndxFloat = nil, nil
    end
  end)
  local function room(key, on, off)
    return mine_(function(a)
      field(a)[key] = not field(a)[key] and 5 or nil
      tell(a.b, field(a)[key] and on or off)
    end)
  end
  E[472] = room("wonder", "It created a bizarre area in which the Defense and Sp. Def stats are swapped!", "Wonder Room wore off, and the Defense and Sp. Def stats returned to normal!")
  E[478] = room("magic", "It created a bizarre area in which Pokémon's held items lose their effects!", "Magic Room wore off, and the held items' effects returned to normal!")
  E[495] = status(function(a)
    if not doubles(a) or not K.reorder(a.b, a.source, a.target, true) then return false end
    tell(a.b, called(a.b, a.target) .. " took the kind offer!")
  end)
  E[511] = status(function(a)
    if not doubles(a) or covered(a) or not K.reorder(a.b, a.source, a.target, false) then return false end
    tell(a.b, called(a.b, a.target) .. "'s move was postponed!")
  end)
  -- the two change places: what was aimed at one place hits whoever stands there by then
  E[502] = mine_(function(a)
    local b, mon = a.b, a.source
    local own_ = Rules.side(b, mon) == b.sides[1]
    if not doubles(a) or b.format == 3 or own_ and b.allyTrainer or not own_ and b.partner then return false end
    local from, side = b.lanes[mon], own_ and b.allies or b.enemies
    local to, other = (b.format == 1 and 3 or 4) - from, nil
    for _, one in ipairs(side) do if one ~= mon and one.hp > 0 and b.lanes[one] == to then other = one end end
    if not other then return false end
    b.lanes[mon], b.lanes[other] = to, from
    table.sort(side, function(one, two) return b.lanes[one] < b.lanes[two] end)
    b:say((called(b, mon) .. " and " .. (called(b, other):gsub("^The ", "the ")) .. " switched places!"):gsub("'", "’"),
      { kind = "shift", source = mon, from = from, target = other, to = to })
  end)
  E[100] = mine_(function(a)
    local b = a.b
    if b.trainer or doubles(a) or b.duel or Rules.trapped(b, a.source) then return false end
    b.fled = true
    b:say(b:msg(15, 72), { kind = "run" })
  end)

  -- ------- attacks: how hard
  E[492] = { stats = function(a) return { offense = Rules.stat(a.b, a.target, 2) } end }
  local function physical(a) return { defense = Rules.stat(a.b, a.target, 3) } end
  E[473], E[540], E[548] = { stats = physical }, { stats = physical }, { stats = physical }
  E[498] = { stats = M.rules.DARKEST_LARIAT.stats, sees = true }
  E[533] = E[498]
  E[496] = { power = function(a, p) return field(a).round == a.b.turn and p * 2 or p end, done = function(a)
    field(a).round = a.b.turn
    -- the others sing at once
    for _, mon in ipairs(K.everyone(a.b)) do
      local move = mon ~= a.source and doubles(a) and K.waits(a.b, mon)
      if move and move.id == 496 then return K.reorder(a.b, a.source, mon, true) end
    end
  end }
  E[497] = { before = function(a)
    local echo = field(a).echo
    if not echo or echo.turn < a.b.turn - 1 then echo = { count = 0 } end
    if echo.turn ~= a.b.turn then echo = { turn = a.b.turn, count = min(5, echo.count + 1) } end
    field(a).echo = echo
    a.move.power = a.move.power * echo.count
  end }
  E[514] = double(function(a) return (mine(a).ndxFell or -1) == a.b.turn - 1 end)
  local function fused(other) return { power = function(a, p)
    local last = field(a).fused
    return last and last.turn == a.b.turn and last.id == other and p * 2 or p
  end, done = function(a) if a.landed then field(a).fused = { turn = a.b.turn, id = a.move.id } end end } end
  E[558], E[559] = fused(559), fused(558)
  E[210] = { before = function(a)
    local cut = me(a).ndxCut
    if not cut or cut.turn < a.b.turn - 1 then cut = { count = 0 } end
    a.count = cut.count
    a.move.power = min(160, a.move.power * 2 ^ cut.count)
  end, done = function(a) me(a).ndxCut = a.landed and { turn = a.b.turn, count = min(3, a.count + 1) } or nil end }
  local rolls = { locks = function() return 5 end, stops = true, power = function(a, p)
    local lock = me(a).ndxLock
    return p * 2 ^ ((lock and lock.id == a.move.id and 5 - lock.left or 0) + (me(a).ndxCurled and 1 or 0))
  end }
  E[205], E[301] = rolls, rolls
  -- three turns at most, then it is confused
  local raging = { locks = M.moves.RAGING_FURY.locks, tires = true }
  E[37], E[80], E[200] = raging, raging, raging
  E[253] = { locks = function() return 3 end, before = function(a)
    if not me(a).ndxLock then
      for _, mon in ipairs(K.everyone(a.b)) do if mon.status == ASLEEP then mon.sleepTurns = 0 end end
    end
  end }
  E[23] = double(function(a) return them(a).ndxSmall end)
  E[537] = E[23]
  E[217] = { before = function(a)
    local n = dice(100)
    if n <= 20 then
      return function() if not T.heal(a, a.target, a.target.maxHp / 4) then a.b:notify(a.target, 210) end end
    end
    a.move.power = n <= 60 and 40 or n <= 90 and 80 or 120
  end }
  E[228] = double(function(a) return a.b.ndxChasing end)
  E[99] = { done = function(a) me(a).ndxRaging = true end }
  E[485] = { typed = function(_, has, b, source)
    local types = K.types(b, source)
    return (has(types[1]) or has(types[2])) and 1 or 0
  end }

  -- ------- attacks: what it takes
  E[389] = M.rules.SUCKER_PUNCH
  E[252] = M.rules.FIRST_IMPRESSION
  E[138] = { before = function(a) if not asleep(a, a.target) then return false end end }
  -- (the engine knows of whoever has a status)
  E[506] = { asks = false, power = function(a, p) return not a.target.status and asleep(a, a.target) and p * 2 or p end }
  E[264] = { before = function(a)
    if me(a).hurt then return function() tell(a.b, called(a.b, a.source) .. " lost its focus and couldn't move!") end end
  end }
  E[387] = { before = function(a)
    local used, count = me(a).ndxUsed or {}, 0
    for _, slot in ipairs(a.source.moves) do
      if slot.id ~= 387 then
        count = count + 1
        if not used[slot.id] then return false end
      end
    end
    if count == 0 then return false end
  end }
  E[364] = { lifts = true }
  E[248] = { before = function(a)
    local side, lane = theirs(a), K.lane(a.b, a.target)
    side.ndxFuture = side.ndxFuture or {}
    if side.ndxFuture[lane] then return false end
    side.ndxFuture[lane] = { turn = a.b.turn + 2, source = a.source, move = a.b:move(a.move.id) }
    local text = a.move.id == 248 and " foresaw an attack!" or " chose Doom Desire as its destiny!"
    return function() tell(a.b, called(a.b, a.source) .. text) end
  end }
  E[353] = E[248]

  -- ------- attacks: a set amount
  local function fells(a)
    return a.source.level - a.target.level + 30
  end
  for _, id in ipairs({ 12, 32, 90, 329 }) do
    E[id] = { flat = true, accuracy = fells, before = function(a)
      if a.target.level > a.source.level then return called(a.b, a.target) .. " is unaffected!" end
      if K.key(a.b, a.target, a.source) == "STURDY" or Rules.ability(a.b, a.target) == 5 then
        return called(a.b, a.target) .. " endured the hit thanks to Sturdy!"
      end
    end, damage = function(a) return a.target.hp end, done = function(a)
      if a.landed and a.target.hp <= 0 then tell(a.b, "It's a one-hit KO!") end
    end }
  end
  E[515] = { damage = function(a) return a.source.hp end, done = function(a) if a.landed then a.source.hp = 0 end end }

  -- ------- attacks: afterwards
  E[26], E[136] = M.moves.AXE_KICK, M.moves.AXE_KICK
  E[6] = { done = function(a)
    if not a.landed then return end
    tell(a.b, "Coins were scattered everywhere!")
    if a.b.used[a.source] and a.b.p.money then a.b.p.money = min(9999999, a.b.p.money + 5 * a.source.level) end
  end }
  local function ail(a, mon, kind) Rules.afflict(a.b, mon, kind, { minTurns = 0 }, a.source) end
  -- Serene Grace doubles what the record knows nothing of as well
  local function comes(a, chance) return dice(100) <= chance * (K.key(a.b, a.source) == "SERENE_GRACE" and 2 or 1) end
  E[161] = { after = function(a) if comes(a, 20) then ail(a, a.target, ({ PARALYZED, BURNED, FROZEN })[dice(3)]) end end }
  E[290] = { after = function(a)
    if not comes(a, 30) then return end
    local way = K.place(a.b)
    if way.stats then nudge(a, a.target, way.stats)
    elseif way.flinch then K.flinch(a.b, a.target)
    else ail(a, a.target, way.ailment) end
  end }
  E[246] = { done = function(a) if a.landed and not a.sheer and a.source.hp > 0 and comes(a, 10) then nudge(a, a.source, ALL) end end }
  -- Chatter: whoever uses it
  E[448] = { after = function(a) ail(a, a.target, 6) end }
  E[318], E[466] = E[246], E[246]
  E[479] = { air = true, fells = true, after = T.falls }
  E[327] = { air = true }
  E[239] = { air = true, power = function(a, p) return them(a).hidden == "air" and p * 2 or p end }
  E[481] = { after = function(a)
    for _, mon in ipairs(doubles(a) and K.team(a.b, a.target) or {}) do
      local far = a.b.format == 2 and math.abs((a.b.lanes[mon] or 1) - (a.b.lanes[a.target] or 1)) > 1
      if mon ~= a.target and mon.hp > 0 and not far and not T.guarded(a, mon) then
        T.lose(a, mon, mon.maxHp / 16, "The bursting flame hit " .. called(a.b, mon) .. "!")
      end
    end
  end }
  -- it carries its target up, and lets go of it a turn later
  E[507] = { typed = function(_, has) return has(FLYING) and 0 or 1 end, before = function(a)
    local s, t = me(a), them(a)
    if s.ndxCarries then
      if s.ndxCarries == a.target or K.out(a.b, s.ndxCarries) then t = state(a, s.ndxCarries) end
      s.ndxCarries, t.ndxDropped, t.hidden = nil, nil, nil
      return
    end
    if a.called or K.allied(a.b, a.source, a.target) or covered(a) or t.hidden or t.ndxDropped or t.protect then return false end
    return function()
      s.charge, s.hidden, s.ndxCarries = { move = a.b:move(a.move.id), slot = a.slot }, "air", a.target
      t.hidden, t.ndxDropped, t.charge = "air", a.source, nil
      tell(a.b, called(a.b, a.source) .. " took " .. called(a.b, a.target) .. " into the sky!")
    end
  end }
  -- two of these in one turn become one attack, and leave something behind
  local PLEDGES = { [518] = { [519] = "rainbow", [520] = "swamp" }, [519] = { [518] = "rainbow", [520] = "fire" },
    [520] = { [518] = "swamp", [519] = "fire" } }
  local LEFT = { rainbow = { kind = WATER, mine = true, text = "A rainbow appeared in the sky!" },
    swamp = { kind = GRASS, text = "A swamp enveloped the opposing team!" }, fire = { kind = FIRE, text = "A sea of fire enveloped the opposing team!" } }
  for id, with in pairs(PLEDGES) do
    E[id] = { before = function(a)
      local other = doubles(a) and K.partner(a.b, a.source)
      local first = me(a).ndxPledged
      me(a).ndxPledged = nil
      if first and first.turn == a.b.turn and with[first.id] then
        a.leaves = with[first.id]
        a.move.kind, a.move.power = LEFT[a.leaves].kind, 150
        return
      end
      local move = other and K.waits(a.b, other)
      if not move or not with[move.id] then return end
      state(a, other).ndxPledged = { turn = a.b.turn, id = id }
      K.reorder(a.b, a.source, other, true)
      return function() tell(a.b, called(a.b, a.source) .. " is waiting for " .. called(a.b, other) .. "'s move...") end
    end, done = function(a)
      local row = a.landed and LEFT[a.leaves or ""]
      if not row then return end
      (row.mine and mine(a) or theirs(a))["ndx_" .. a.leaves] = 4
      tell(a.b, row.text)
    end }
  end

  -- ------- critical hits: every move whose record says so
  for id, by in pairs(opts.sharp) do
    local entry = { asks = E[id] ~= nil and E[id].asks or false }
    for key, value in pairs(E[id] or {}) do entry[key] = value end
    if by >= 6 then entry.crits = true else entry.high = true end
    E[id] = entry
  end
  return E
end

return CartMoves
