-- The abilities in a Black / White battle that its engine has nothing for: those newer than the cartridge,
-- and the cartridge's own it doesn't have yet (Static, Drizzle, Defiant ...). What they do is
-- src/gen4/ability_rules.lua's (R); this is where the engine asks. battle_rules.lua's hub is shared.
--
-- An ability is its National number, the cartridge's own numbering. A record has a byte for it that stops at
-- 164, so a species of ours has its real ones put in the row the engine keeps of it (A.build, "personal").
--
-- What lasts is on the battle's tables, as everywhere here: b.stages[mon].ndx*, b.ndxField.*, b.ndx*. A line
-- on the screen suspends the battle: nothing of the process is held across one.
local A = {}
local floor, max, min = math.floor, math.max, math.min

local GROUND, ROCK, FLYING, GHOST, FIRE, ELECTRIC, ICE, DARK = 4, 5, 2, 7, 9, 12, 14, 16
local KLUTZ, CONTRARY, FLOAT_STONE = 103, 126, 539
local CHERRIM = 421
local INDEX = { attack = 2, defense = 3, speed = 4, spAtk = 5, spDef = 6, accuracy = 7, evasion = 8 }
local WHICH = { attack = 1, defense = 2, spAtk = 3, spDef = 4, speed = 5, accuracy = 6, evasion = 7 }
local STATS = { "attack", "defense", "spAtk", "spDef", "speed", "accuracy", "evasion" } -- by WHICH
local FIVE = { "attack", "defense", "spAtk", "spDef", "speed" }
local STAT_NAMES = { attack = "Attack", defense = "Defense", speed = "Speed", spAtk = "Sp. Atk", spDef = "Sp. Def" }
local KIND = { paralyze = 1, sleep = 2, freeze = 3, burn = 4, poison = 5, toxic = 5, confusion = 6 }
local CONDITION = { "paralyze", "sleep", "freeze", "burn", "poison", "confusion" }
-- effects: set amounts of damage, hazards, the two that put to sleep in another way
local FIXED = { [26] = true, [40] = true, [41] = true, [87] = true, [88] = true, [89] = true, [130] = true, [144] = true,
  [189] = true, [227] = true }
local HAZARD = { [112] = true, [249] = true, [266] = true }
local EXPLODES, ROAR, REST, YAWN, TAILWIND, SOLAR, CRASH, THROW, SPIN = 7, 28, 37, 187, 225, 151, 45, 313, 129
local STICKY_WEB, MIND_BLOWN = 564, 720
-- Anticipation and Forewarn: one-hit KO moves; Counter, Mirror Coat and Metal Burst
local KNOCKS_OUT, RETURNS = 38, { [68] = true, [243] = true, [368] = true }
local SPREAD = { [4] = true, [5] = true, [6] = true, [8] = true }
-- moves that go by weight, and who changes theirs
local WEIGHED, METAL = { [196] = true, [291] = true }, { HEAVY_METAL = 2, LIGHT_METAL = 0.5 }
-- whom a move is for: not a side, the field or its user
local AIMED = { [0] = true, [2] = true, [3] = true, [4] = true, [5] = true, [8] = true, [9] = true }
-- moves whose type is their own affair: Struggle, Hidden Power, Weather Ball, Natural Gift, Judgment and
-- the like, Revelation Dance, Multi-Attack, Terrain Pulse, Tera Blast, Ivy Cudgel
local OWN_TYPE = { [165] = true, [237] = true, [311] = true, [363] = true, [449] = true, [546] = true, [686] = true, [718] = true,
  [805] = true, [851] = true, [873] = true, [904] = true }
local TERRAIN_TYPES = { ELECTRIC = "ELECTRIC", GRASSY = "GRASS", MISTY = "FAIRY", PSYCHIC = "PSYCHIC" }

-- What the engine does itself: these never get an answer from the rules.
A.NATIVE = {}
for key in ("CLEAR_BODY WHITE_SMOKE HYPER_CUTTER SWIFT_SWIM CHLOROPHYLL SAND_RUSH PRANKSTER INSOMNIA VITAL_SPIRIT OWN_TEMPO "
    .. "TINTED_LENS FILTER SOLID_ROCK MULTISCALE TOXIC_BOOST FLARE_BOOST TECHNICIAN HEATPROOF THICK_FAT HUSTLE"):gmatch("%S+") do
  A.NATIVE[key] = true
end
-- ... and in part. R: ability_rules.lua's, this game's own copy
function A.trim(R)
  R.GUARD.DRY_SKIN = nil
  return R
end

-- The wraps, once in a process, over battle_rules.lua's. hub.on.abilities is there while a session is open:
-- R, own(species) -> { first, second, hidden }, types / typeNames, added / reflects (sets of move numbers),
-- shapes (R.shapes), turn (forms.lua's `become`), arms (R.arms), riders (R.riders), dondozo (its species'
-- number), illusion (src/gen4/illusion.lua's).
function A.build(hub, require, wrap)
  local Rules, Gear = require("src.core.game5.battle.Rules"), require("src.core.game5.battle.Gear")
  local Data, Events = require("src.core.game5.battle.Data"), require("src.core.game5.BattleEvents")
  local Formation, DSHooks = require("src.core.game5.battle.Formation"), require("src.mods.DSHooks")
  local ModBattle = require("src.mods.gen5.Battle")
  local dice = require("src.core.game5.battle.Random").dice

  local function live(b) return hub.on and b and b.ndxField and b.stages and hub.on.abilities or nil end
  local function K() return hub.on.K end
  local function R() return hub.on.abilities.R end
  local function tell(b, text) K().tell(b, text) end
  local function called(b, mon) return K().called(b, mon) end

  -- ------- which ability counts
  wrap(Data, "personal", function(original)
    return function(self, id, form)
      local row, on = original(self, id, form), hub.on and hub.on.abilities
      if on then
        local own = on.own(id)
        if own and rawget(row, "abilities") and not row.ndxOwn then
          row.ndxOwn = true
          row.abilities = { own[1], own[2] or 0, own[3] or 0 }
        end
      end
      return row
    end
  end)
  local function shielded(b, mon)
    local row = hub.on.held and hub.on.held.row(mon)
    return row ~= nil and row.kind == "abilityShield"
  end
  local function gassed(b, mon, n)
    local gas = b.ndxField.gas
    if not gas or gas == mon or gas.hp <= 0 or not b.stages[gas] or not K().out(b, gas) then return false end
    return R().key[hub.ability(b, gas)] == "NEUTRALIZING_GAS" and not R().FIXED[R().key[n]] and not shielded(b, mon)
  end
  -- its number, whatever a move does about it
  local function number(b, mon)
    local n = hub.ability(b, mon)
    return n ~= 0 and gassed(b, mon, n) and 0 or n
  end
  -- it goes past the abilities of whom it strikes
  local function breaks(b, user)
    if hub.breaking == user and user then return true end
    local a, key = hub.act, R().key[number(b, user)]
    if R().BREAKS[key] then return true end
    return key == "MYCELIUM_MIGHT" and a ~= nil and a.source == user and a.move.category == 0
  end
  local function keyOf(b, mon, attacker)
    local n = number(b, mon)
    local key = n ~= 0 and R().key[n] or nil
    if key and attacker and attacker ~= mon and not R().SOLID[key] and not shielded(b, mon) and breaks(b, attacker) then return nil end
    return key
  end
  hub.keyOf = keyOf
  Rules.ability = wrap(Gear, "ability", function(original)
    return function(b, mon)
      local n = original(b, mon)
      if n == 0 or not live(b) or not b.stages[mon] then return n end
      if gassed(b, mon, n) then return 0 end
      local a = hub.act
      if a and a.b == b and a.target == mon and a.source ~= mon and a.breaks and n ~= KLUTZ and not R().SOLID[R().key[n]]
          and not shielded(b, mon) then return 0 end
      return n
    end
  end)

  -- battle_rules.lua's: what an ability holds up
  function hub.floats(b, mon) return hub.on.abilities ~= nil and keyOf(b, mon) == "EELEVATE" end
  local function partner(b, mon)
    for _, other in ipairs(K().team(b, mon)) do if other ~= mon then return other end end
  end
  local function keyOfPartner(b, mon, attacker)
    local other = partner(b, mon)
    return other and keyOf(b, other, attacker) or nil
  end
  local function foes(b, mon)
    local out = {}
    for _, other in ipairs(K().everyone(b)) do if not K().allied(b, mon, other) then out[#out + 1] = other end end
    return out
  end
  local function anyone(b, key)
    for _, mon in ipairs(K().everyone(b)) do if keyOf(b, mon) == key then return mon end end
  end
  local function clouded(b) return anyone(b, "CLOUD_NINE") or anyone(b, "AIR_LOCK") end
  local function weather(b, mon) return not clouded(b) and K().weather(b, mon) or nil end
  local function under(b, mon) return K().grounded(b, mon) and K().terrain(b) or nil end
  local function bySpeed(b)
    local out, speed = K().everyone(b), {}
    for i, mon in ipairs(out) do speed[mon] = (b.trickRoom and -1 or 1) * Rules.stat(b, mon, 4) - i / 10 end
    table.sort(out, function(one, other) return speed[one] > speed[other] end)
    return out
  end
  local function later(b, fn)
    b.ndxLater = b.ndxLater or {}
    table.insert(b.ndxLater, fn)
  end
  -- fn() with another weather: only what counts, not what is seen
  local function amid(b, sky, fn, ...)
    local before = b.weather
    b.weather = sky or nil
    local result = fn(...)
    if b.weather == (sky or nil) then b.weather = before end
    return result
  end

  -- the Dondozo a Tatsugiri commands from inside, as long as both are there
  local function commanded(b, mon)
    local dozo = b.stages[mon] and b.stages[mon].ndxCommands
    if dozo and dozo.hp > 0 and mon.hp > 0 and b.stages[dozo] and b.stages[dozo].ndxCommander == mon and K().out(b, dozo) then return dozo end
  end

  -- ------- what the rules can do
  local bind
  local function raise(b, mon, stats, source)
    if source == nil or source == true then source = mon end
    local any
    for which, stat in ipairs(STATS) do
      local by = stats[stat]
      if by and mon.hp > 0 and b.stages[mon] and Rules.room(b, mon, which, by) and Rules.change(b, source, mon, which, by) then any = true end
    end
    return any
  end
  local function simple(b, mon, id)
    local item = b.data:item(id)
    local effect, amount = item and item.effect, item and item.amount or 0
    if effect == 1 or effect == 13 then Rules.heal(b, mon, effect == 1 and amount or mon.maxHp * amount / 100) end
    if mon.status and (effect == 12 or effect == 4 + min(5, mon.status)) then Rules.cure(b, mon) end
    if effect == 11 or effect == 12 then b.stages[mon].confused = nil end
  end
  local function feed(b, mon, id) return (K().feed or simple)(b, mon, id) end
  -- who had what before somebody took it: put right when the battle ends
  local function remember(b, mon)
    b.ndxTaken = b.ndxTaken or {}
    if b.ndxTaken[mon] == nil then b.ndxTaken[mon] = mon.item or 0 end
  end
  local function hand(b, from, to)
    remember(b, from)
    remember(b, to)
    to.item, from.item = from.item, nil
  end
  function bind(b, me)
    local e = { called = function(mon) return called(b, mon) end, me = me }
    local function lose(mon, amount, text)
      mon.hp = max(0, mon.hp - max(1, floor(amount)))
      tell(b, text)
      Rules.berry(b, mon)
    end
    function e.up(mon) return mon.hp > 0 and K().out(b, mon) end
    function e.hp(mon) return mon.hp end
    function e.max(mon) return mon.maxHp end
    function e.random(n) return dice(n) end
    function e.tell(text) tell(b, text) end
    function e.key(mon) return keyOf(b, mon) end
    function e.set(mon, key) b.stages[mon].ndxAbility = R().number[key] end
    function e.stay(mon)
      local s = b.stages[mon]
      s.ndxStay = s.ndxStay or {}
      s.ndxStay.fresh = s.ndxCame == b.turn
      return s.ndxStay
    end
    function e.battle(mon)
      b.ndxOnce = b.ndxOnce or setmetatable({}, { __mode = "k" })
      b.ndxOnce[mon] = b.ndxOnce[mon] or {}
      return b.ndxOnce[mon]
    end
    function e.raise(mon, stats, source) return raise(b, mon, stats, source) end
    function e.stage(mon, stat) return b.stages[mon][INDEX[stat]] or 0 end
    -- bare: without the stages it has gained or lost
    function e.best(mon, bare)
      local best, most
      for _, stat in ipairs(FIVE) do
        local by = not bare and b.stages[mon][INDEX[stat]] or 0
        local value = floor(b.data:stat(mon, INDEX[stat]) * (2 + max(0, by)) / (2 - min(0, by)))
        if not most or value > most then best, most = stat, value end
      end
      return best
    end
    function e.weaker(mon)
      local sum = 0
      for _, foe in ipairs(foes(b, mon)) do sum = sum + Rules.stat(b, foe, 6) - Rules.stat(b, foe, 3) end
      return sum <= 0 and "spAtk" or "attack"
    end
    function e.ail(mon, kind, source) return Rules.afflict(b, mon, KIND[kind], { minTurns = kind == "toxic" and 15 or 0 }, source) end
    function e.hurt(mon, amount, text) lose(mon, amount, text) end
    function e.heal(mon, amount, text)
      if not text then return Rules.heal(b, mon, amount) end
      if mon.hp <= 0 or mon.hp >= mon.maxHp or b.stages[mon].healBlock then return false end
      local old = mon.hp
      mon.hp = min(mon.maxHp, old + max(1, floor(amount)))
      b:say((text:gsub("'", "’")), { kind = "heal", target = mon, old = old })
      return true
    end
    function e.cure(mon) Rules.cure(b, mon) end
    function e.ill(mon) return mon.status ~= nil end
    function e.asleep(mon) return mon.status == 2 or keyOf(b, mon) == "COMATOSE" end
    function e.poisoned(mon) return (mon.status or 0) >= 5 end
    function e.flinch(mon) if keyOf(b, mon) ~= "INNER_FOCUS" and not b.stages[mon].acted then b.stages[mon].ndxFlinch = b.turn end end
    function e.out() return K().everyone(b) end
    function e.foes(mon) return foes(b, mon) end
    function e.partner(mon) return partner(b, mon) end
    function e.mine(mon) return Rules.side(b, mon) == b.sides[1] end
    function e.tailwind(mon) return Rules.side(b, mon).tailwind ~= nil end
    function e.anyone(key) return anyone(b, key) ~= nil end
    function e.sees(mon) return weather(b, mon) end
    function e.weather(kind, turns, text)
      if b.weather == kind and not b.ndxField.snow or b.ndxField.strong and b.ndxField.strong.weather then return end
      b.ndxField.snow = nil
      -- without a number of turns it stays, as everything the cartridge's own bring (but by Modern Rules)
      turns = turns or Rules.__ndxModern and Rules.__ndxModern.lasts(b)
      if turns and me and K().skyTurns then turns = K().skyTurns(b, me, kind, turns) end
      b.weather, b.weatherTurns, b.fieldWeather = kind, turns, not turns and kind or nil
      tell(b, text)
    end
    function e.strong(mon, key, row)
      local now = b.ndxField.strong
      if now and now.key == key then return end
      b.ndxField.strong = { key = key, weather = row.weather }
      if row.weather then b.weather, b.weatherTurns, b.fieldWeather = row.weather, nil, row.weather end
      tell(b, row.start)
    end
    function e.terrain(kind)
      local now = b.ndxField.terrain
      if now and now.kind == kind then return end
      b.ndxField.terrain = { kind = kind, turns = me and K().holds(b, me, "terrainExtender") and 8 or 5 }
      tell(b, hub.on.effects.TERRAINS[kind].on)
    end
    function e.clear()
      if b.weather then
        b.weather, b.weatherTurns, b.fieldWeather, b.ndxField.strong = nil, nil, nil, nil
        tell(b, "The weather returned to normal!")
      end
      hub.on.effects.endTerrain(b)
    end
    function e.screens(mon)
      local any
      for _, side in ipairs(b.sides) do
        for _, key in ipairs({ "reflect", "light", "ndxVeil" }) do if side[key] then side[key], any = nil, true end end
      end
      if any then tell(b, called(b, mon) .. "'s Screen Cleaner cleared away the screens on both sides!") end
    end
    function e.level(mon)
      local any
      for i = 2, 8 do if (b.stages[mon][i] or 0) ~= 0 then b.stages[mon][i], any = nil, true end end
      return any
    end
    function e.copy(mon, other)
      local any
      for i = 2, 8 do
        local by = b.stages[other][i] or 0
        if by ~= (b.stages[mon][i] or 0) then b.stages[mon][i], any = by, true end
      end
      return any
    end
    function e.become(mon, kind)
      if K().tera(b, mon) then return end
      local n = hub.on.abilities.types[kind]
      K().become(b, mon, n, n)
      tell(b, called(b, mon) .. " transformed into the " .. K().typeName(b, n) .. " type!")
    end
    function e.disable(mon, id)
      local s = b.stages[mon]
      if s.disable or not id or id == 165 then return end
      s.disable, s.disabled = 4, id
      tell(b, called(b, mon) .. "'s " .. b:move(id).name .. " was disabled!")
    end
    function e.charge(mon)
      b.stages[mon].ndxCharged = true
      tell(b, "Being hit charged " .. called(b, mon) .. " with power!")
    end
    function e.debris(by)
      local side = Rules.side(b, by)
      if (side.toxic or 0) >= 2 then return end
      side.toxic = (side.toxic or 0) + 1
      tell(b, "Poison spikes were scattered on the ground all around " .. (side == b.sides[1] and "your team!" or "the foe's team!"))
    end
    function e.perish(mon, by)
      local mine, theirs = b.stages[mon], b.stages[by]
      if mine.perish and theirs.perish then return end
      mine.perish, theirs.perish = mine.perish or 4, theirs.perish or 4
      tell(b, "Both Pokémon will faint in three turns!")
    end
    function e.steal(mon, from)
      local id = from.item or 0
      if (mon.item or 0) ~= 0 or id == 0 or mon.hp <= 0 or keyOf(b, from) == "STICKY_HOLD" or K().sticks and K().sticks(from) then return end
      hand(b, from, mon)
      tell(b, called(b, mon) .. " stole " .. called(b, from) .. "'s " .. b.data.text:get(54, id) .. "!")
    end
    function e.leave(mon)
      if b.switching then return end
      if K().reserve(b, mon) then b.switching = { mon = mon }
      -- one in the wild runs
      elseif not b.trainer and (b.format or 0) == 0 and mon == b.foe then b.switching = { mon = mon, forced = true } end
    end
    function e.fetch(mon, item) mon.item = item end
    function e.mounts(mon, other)
      if (b.format or 0) == 3 or other.id ~= hub.on.abilities.dondozo or b.stages[other].transformed or commanded(b, mon)
        or b.stages[other].ndxCommander then return false end
      b.stages[mon].ndxCommands, b.stages[other].ndxCommander = other, mon
      b.stages[mon].hidden = "shadow"
      return true
    end
    function e.rider(mon)
      local one = b.stages[mon] and b.stages[mon].ndxCommander
      return one and commanded(b, one) and hub.on.abilities.riders[one.id] or nil
    end
    function e.unmask(mon)
      local mask = hub.on.abilities.illusion
      if not mask or not mask.masks[mon] then return end
      mask.drop(mon)
      if mon.hp > 0 then
        b:say((called(b, mon) .. "'s illusion wore off!"):gsub("'", "’"), { kind = "status", target = mon, up = true, changed = true })
      end
    end
    function e.item(mon) return (mon.item or 0) ~= 0 and b.data.text:get(54, mon.item) or nil end
    function e.regrow(mon)
      local id = b.ndxAteLast[mon]
      if not id or (mon.item or 0) ~= 0 then return end
      b.ndxAteLast[mon], mon.item = nil, id
      tell(b, called(b, mon) .. " harvested one " .. b.data.text:get(54, id) .. "!")
      Rules.berry(b, mon)
    end
    function e.chew(mon)
      local s = b.stages[mon]
      if not s.ndxChew or s.ndxChew.at >= b.turn then return end
      local id = s.ndxChew.id
      s.ndxChew = nil
      feed(b, mon, id)
    end
    function e.turn() return b.turn end
    -- Imposter: whoever stands opposite
    function e.transform(mon)
      local foe = foes(b, mon)[1]
      if foe and K().transform and K().transform(b, mon, foe) then tell(b, called(b, mon) .. " transformed into " .. b:label(foe) .. "!") end
    end
    function e.grown(mon) return mon.level end
    function e.pid(mon) return mon.pid end
    function e.crystal(mon) return K().tera(b, mon) ~= nil end
    -- the forms of a battle
    local on = hub.on.abilities
    local function takes(mon, id)
      if not on.turn or not b.stages[mon] or b.stages[mon].transformed then return nil end
      return R().takes(on.shapes, mon.id, id)
    end
    local function turn(mon, n)
      local row = on.shapes.byNumber[n] or on.shapes.byNumber[mon.id]
      on.turn(b, mon, n, not row.whole)
    end
    function e.takes(mon, id) return takes(mon, id) ~= nil end
    function e.shape(mon)
      local row = on.shapes and on.shapes.byNumber[mon.id]
      return row and row.id or nil
    end
    function e.form(mon, id, text)
      local n = mon.hp > 0 and takes(mon, id)
      if not n then return false end
      turn(mon, n)
      b:say((text:gsub("'", "’")), { kind = "status", target = mon, up = true, changed = true })
      return true
    end
    function e.slip(mon, id)
      local n, row = takes(mon, id), on.shapes and on.shapes.byNumber[mon.id]
      if not n or not id and row.lasts then return false end
      turn(mon, n)
      return true
    end
    return e
  end
  hub.bind, hub.hand, hub.remember, hub.sees, hub.partner = bind, hand, remember, weather, partner

  -- fn() without what protects the side of mon (safeguard, mist) where an Infiltrator comes
  local function slips(b, source, mon, key, fn, ...)
    local side = source and source ~= mon and b.stages[source] and keyOf(b, source) == "INFILTRATOR" and not K().allied(b, source, mon)
      and Rules.side(b, mon)
    local was = side and side[key]
    if not was then return fn(...) end
    side[key] = nil
    local result = fn(...)
    side[key] = was
    return result
  end
  -- a Substitute doesn't stop this move of its
  local function passes(b, source, move)
    local entry = hub.on.entries[move.id]
    return entry ~= nil and entry.through or keyOf(b, source) == "INFILTRATOR"
  end

  -- ------- stats
  wrap(Rules, "change", function(original)
    return function(b, source, mon, which, delta, quiet)
      if not live(b) or not b.stages[mon] then return original(b, source, mon, which, delta, quiet) end
      local stat, s = STATS[which], b.stages[mon]
      local other = source ~= mon
      local attacker = other and source or nil
      local key = keyOf(b, mon, attacker)
      if other and (key == "CONTRARY" and -delta or delta) < 0 and (not Rules.side(b, mon).mist or source and keyOf(b, source) == "INFILTRATOR") then
        local by = R().keeps(key, keyOfPartner(b, mon, attacker), stat, K().is(b, mon, 11))
        if by then
          if not quiet then tell(b, called(b, mon) .. "'s stats weren't lowered, thanks to " .. R().name[by] .. "!") end
          return false
        end
        if key == "MIRROR_ARMOR" and source and not b.ndxMirrored then
          tell(b, called(b, mon) .. "'s Mirror Armor reflected it!")
          b.ndxMirrored = true
          if Rules.room(b, source, which, delta) then Rules.change(b, mon, source, which, delta) end
          b.ndxMirrored = nil
          return false
        end
      end
      local was = s[INDEX[stat]] or 0
      local changed = slips(b, source, mon, "mist", original, b, source, mon, which, delta, quiet)
      local by = (s[INDEX[stat]] or 0) - was
      if by < 0 and other and (source == nil or not K().allied(b, mon, source)) then
        if key == "DEFIANT" then raise(b, mon, { attack = 2 }) elseif key == "COMPETITIVE" then raise(b, mon, { spAtk = 2 }) end
      elseif by > 0 and not b.ndxCopying then
        for _, foe in ipairs(foes(b, mon)) do
          if keyOf(b, foe) == "OPPORTUNIST" and Rules.room(b, foe, which, by) then
            b.ndxCopying = true
            Rules.change(b, foe, foe, which, by)
            b.ndxCopying = nil
          end
        end
      end
      return changed
    end
  end)
  wrap(Gear, "stat", function(original)
    return function(b, mon, i, value)
      value = original(b, mon, i, value)
      local s = live(b) and b.stages[mon]
      if not s then return value end
      local key = keyOf(b, mon)
      if i == 4 then
        value = floor(value * R().speed(key, weather(b, mon), K().terrain(b), { lightened = s.ndxLaden and (mon.item or 0) == 0 }))
      elseif i == 5 and (key == "PLUS" or key == "MINUS") then
        local other = keyOfPartner(b, mon)
        if other == "PLUS" or other == "MINUS" then value = floor(value * 1.5) end
      end
      if key == "SLOW_START" and (i == 2 or i == 4) and b.turn - (s.ndxCame or 0) < 5 then value = floor(value / 2) end
      return value
    end
  end)

  -- ------- conditions
  local function condition(kind, move) return kind == 5 and move and move.minTurns == 15 and "toxic" or CONDITION[kind] end
  -- the key of what keeps it off mon
  local function shuns(b, mon, name, source)
    local key = keyOf(b, mon, source)
    if key == "LEAF_GUARD" and name ~= "confusion" and weather(b, mon) == "sun" then return key end
    return R().shuns(key, keyOfPartner(b, mon, source), name, K().is(b, mon, 11), mon.hp * 2 > mon.maxHp)
  end
  -- fn() while neither Poison nor Steel is in the way
  local function corroding(b, mon, name, source, fn, ...)
    local s = b.stages[mon]
    if (name ~= "poison" and name ~= "toxic") or not source or keyOf(b, source) ~= "CORROSION" then return fn(...) end
    local before = s.ndxTypes
    s.ndxTypes = { 0, 0 }
    local result = fn(...)
    if b.stages[mon] == s then s.ndxTypes = before end
    return result
  end
  wrap(Rules, "afflict", function(original)
    return function(b, mon, kind, move, source)
      if not live(b) or not b.stages[mon] then return original(b, mon, kind, move, source) end
      local name = condition(kind, move)
      if name and shuns(b, mon, name, source) then return false end
      return slips(b, source, mon, "safeguard", corroding, b, mon, name, source, original, b, mon, kind, move, source)
    end
  end)
  wrap(DSHooks, "statusInflicted", function(original)
    return function(b, mon, status, source, ...)
      original(b, mon, status, source, ...)
      if not live(b) or not source or source == mon or type(status) ~= "number" or not b.stages[mon] then return end
      if status ~= 2 and status ~= 3 and keyOf(b, mon) == "SYNCHRONIZE" then
        later(b, function(e) if e.up(source) then e.ail(source, status == 6 and "toxic" or CONDITION[status], mon) end end)
      end
      if status >= 5 and keyOf(b, source) == "POISON_PUPPETEER" then
        later(b, function(e) if e.up(mon) then e.ail(mon, "confusion", source) end end)
      end
    end
  end)
  wrap(Rules, "effects", function(original)
    return function(b, source, target, move)
      if not live(b) then return original(b, source, target, move) end
      local status, t = move.category == 0, b.stages[target]
      local kind = (move.ailment or 0) > 0 and move.ailment or status and (move.effect == YAWN and 2) or nil
      local name = kind and condition(kind, move)
      if status and move.effect == REST and shuns(b, source, "sleep") then return false end
      if name and target.hp > 0 then
        local by = shuns(b, target, name, source)
        if by then
          if status then
            tell(b, called(b, target) .. " is protected by " .. R().name[by] .. "!")
            return true
          end
          move, name = setmetatable({ ailment = 0 }, { __index = move }), nil
        end
      end
      local doll = status and t and source ~= target and t.substitute and passes(b, source, move) and t.substitute
      if doll then t.substitute = nil end
      local result
      if name then result = slips(b, source, target, "safeguard", corroding, b, target, name, source, original, b, source, target, move)
      else result = corroding(b, target, name, source, original, b, source, target, move) end
      if doll and b.stages[target] == t then t.substitute = t.substitute or doll end
      if result and move.effect == TAILWIND then
        local e = bind(b)
        for _, mon in ipairs(K().team(b, source)) do
          local key = keyOf(b, mon)
          if key == "WIND_RIDER" then e.raise(mon, { attack = 1 }, true) elseif key == "WIND_POWER" then e.charge(mon) end
        end
      end
      return result
    end
  end)

  -- ------- the use of a move
  function hub.priority(b, source, move)
    local key, status = keyOf(b, source), move.category == 0
    return (move.priority or 0) + (key == "PRANKSTER" and status and 1 or 0)
      + R().priority(key, move.id, hub.on.abilities.typeNames[move.kind], status, source.hp >= source.maxHp)
  end
  wrap(Rules, "priority", function(original)
    return function(b, mon, move)
      local p = original(b, mon, move)
      if not live(b) or not b.stages[mon] then return p end
      local key, status = keyOf(b, mon), move.category == 0
      p = p + R().priority(key, move.id, hub.on.abilities.typeNames[move.kind], status, mon.hp >= mon.maxHp)
      -- in between two steps: first or last among its like
      if key == "STALL" or key == "MYCELIUM_MIGHT" and status then p = p - 0.1
      elseif key == "QUICK_DRAW" and not status and dice(100) <= 30 then p = p + 0.1 end
      return p
    end
  end)
  -- a contact move that Protect doesn't stop
  function hub.pierces(b, source, move)
    local key = move.category ~= 0 and keyOf(b, source)
    return key == "UNSEEN_FIST" or key == "PIERCING_DRILL"
  end
  local function altered(b, source, move, a)
    local key, on = keyOf(b, source), hub.on.abilities
    local new
    local function set(name, value) new = new or {} new[name] = value end
    if move.category ~= 0 then
      if not OWN_TYPE[move.id] then
        local kind, times = R().turns(key, move.id, on.typeNames[move.kind])
        if kind and on.types[kind] then
          set("kind", on.types[kind])
          set("power", floor(move.power * times))
        end
      end
      local spun = R().spins(move.id, bind(b).shape(source))
      if spun then set("kind", on.types[spun]) end
      if key == "SHEER_FORCE" and on.added[move.id] then
        a.added, a.sheer = true, true
        set("ailment", 0)
        set("flinch", 0)
        set("changes", {})
        if move.effect == SPIN then set("effect", 0) end
      end
    end
    if key == "SERENE_GRACE" then
      if (move.flinch or 0) > 0 then set("flinch", min(100, 2 * move.flinch)) end
      if (move.chance or 0) > 0 then set("chance", min(100, 2 * move.chance)) end
      if move.changes and move.changes[1] then
        local list = {}
        for i, change in ipairs(move.changes) do
          list[i] = setmetatable({ chance = change.chance > 0 and min(100, 2 * change.chance) or 0 }, { __index = change })
        end
        set("changes", list)
      end
    end
    return new and setmetatable(new, { __index = move }) or move
  end
  wrap(Rules, "prepare", function(original)
    return function(b, source, target, slot, extra, called_)
      if not live(b) then return original(b, source, target, slot, extra, called_) end
      local s = b.stages[source]
      if slot and slot.ndxIdle then
        s.acted = true
        return nil
      end
      if extra then
        local drilled = b.stages[target].protect
        local move = original(b, source, target, slot, extra, called_)
        if move and hub.act then hub.act.drilled = drilled and not b.stages[target].protect and keyOf(b, source) == "PIERCING_DRILL" end
        return move
      end
      if s.ndxFlinch == b.turn and not s.acted and not called_ then
        s.ndxFlinch, s.acted = nil, true
        b:notify(source, 363)
        if keyOf(b, source) == "STEADFAST" then raise(b, source, { speed = 1 }) end
        return nil
      end
      local key = keyOf(b, source)
      if key == "TRUANT" and not called_ then
        s.ndxLoafs = not s.ndxLoafs
        if not s.ndxLoafs then
          s.acted = true
          tell(b, called(b, source) .. " is loafing around!")
          return nil
        end
      end
      if key == "EARLY_BIRD" and source.status == 2 and (source.sleepTurns or 0) > 0 then source.sleepTurns = source.sleepTurns - 1 end
      local first = slot and not called_ and not s.charge and slot.pp
      local up = b.stages[target].protect
      local move
      if key == "MEGA_SOL" and slot and b:move(slot.id).effect == SOLAR then
        move = amid(b, "sun", original, b, source, target, slot, extra, called_)
      else move = original(b, source, target, slot, extra, called_) end
      if first and slot.pp < first and source ~= target then
        for _, foe in ipairs(foes(b, source)) do if keyOf(b, foe) == "PRESSURE" then slot.pp = max(0, slot.pp - 1) end end
      end
      if not move then
        if key == "GULP_MISSILE" and s.charge and s.hidden == "water" then R().catches(bind(b), source) end
        return nil
      end
      local a = hub.act
      if not a then return move end
      if key == "GORILLA_TACTICS" and slot and not called_ then s.ndxFirst = s.ndxFirst or slot.id end
      local now = altered(b, source, move, a)
      if now ~= move then move, s.action, a.move = now, now, now end
      a.breaks = breaks(b, source)
      a.added = a.added or move.category ~= 0 and hub.on.abilities.added[move.id]
      a.drilled = up and not b.stages[target].protect and key == "PIERCING_DRILL"
      if (key == "PROTEAN" or key == "LIBERO") and move.id ~= 165 and not s.ndxChanged and not K().tera(b, source)
          and not (K().types(b, source)[1] == move.kind and K().types(b, source)[2] == move.kind) then
        s.ndxChanged = true
        bind(b).become(source, hub.on.abilities.typeNames[move.kind])
      end
      R().readies(bind(b), source, move.id, move.category == 0)
      return move
    end
  end)

  -- What keeps a move off its target: a function that says so.
  local function refusal(b, source, target, move)
    local on, rules = hub.on.abilities, R()
    local kind, status = on.typeNames[move.kind], move.category == 0
    local function says(text) return function() tell(b, text) end end
    local strong = b.ndxField.strong
    if strong then
      local row = rules.STRONG[strong.key]
      if rules.flag("weather", move.id) then return says(row.stays) end
      if row.type and row.type == kind and not status and not clouded(b) then return says(row.fizzles) end
    end
    if (move.effect == EXPLODES or move.id == MIND_BLOWN) and anyone(b, "DAMP") and not breaks(b, source) then
      if hub.act then hub.act.damped = true end
      return says(called(b, source) .. " can't use " .. move.name .. " because of Damp!")
    end
    local key = keyOf(b, target, source)
    if status and on.reflects[move.id] and not b.ndxBounced then
      -- Magic Coat does the same for a turn
      local function sends(mon) return keyOf(b, mon, source) == "MAGIC_BOUNCE" or b.stages[mon].ndxCoat == b.turn end
      local by = target ~= source and move.target ~= 7 and sends(target) and target or nil
      if HAZARD[move.effect] or move.id == STICKY_WEB then
        by = nil
        for _, foe in ipairs(foes(b, source)) do if not by and sends(foe) then by = foe end end
      end
      if by and not b.stages[by].hidden then
        return function()
          tell(b, called(b, source) .. "'s " .. move.name .. (keyOf(b, by, source) == "MAGIC_BOUNCE" and " was bounced back by Magic Bounce!"
            or " was bounced back by Magic Coat!"))
          b.ndxBounced = true
          b:call(by, source, move.id)
          b.ndxBounced = nil
        end
      end
    end
    if target == source or move.target == 7 then return end
    local foe = not K().allied(b, source, target)
    local side = Rules.side(b, target)
    if side.ndxWide == b.turn and SPREAD[move.target] and not status then
      return says("Wide Guard protected " .. called(b, target) .. "!")
    end
    if side.ndxQuick == b.turn and foe and AIMED[move.target] and hub.priority(b, source, move) > 0 and not (hub.act and hub.act.entry and hub.act.entry.lifts) then
      return says("Quick Guard protected " .. called(b, target) .. "!")
    end
    if status and foe and keyOf(b, source) == "PRANKSTER" and K().is(b, target, DARK) and AIMED[move.target] then
      return function() b:notify(target, 210) end
    end
    if key == "GUARD_DOG" and move.effect == ROAR then return says(called(b, target) .. " stands its ground!") end
    local by, theirs = rules.bars(key, keyOfPartner(b, target, source), { id = move.id, status = status,
      priority = hub.priority(b, source, move), foe = foe, aimed = AIMED[move.target] })
    if by then
      if rules.BLOCKERS[by] then return says(called(b, source) .. " can't use " .. move.name .. "!") end
      if by == "TELEPATHY" then return says(called(b, target) .. " avoids attacks by its ally Pokémon!") end
      return says(called(b, theirs and partner(b, target) or target) .. "'s " .. rules.name[by] .. " protects it!")
    end
    if not AIMED[move.target] then return end
    if key == "FLASH_FIRE" and move.kind == FIRE then
      return function()
        if b.stages[target].ndxFlash then return b:notify(target, 210) end
        b.stages[target].ndxFlash = true
        tell(b, "The power of " .. called(b, target) .. "'s Fire-type moves rose!")
      end
    end
    local row = rules.drinks(key, move.id, kind)
    if not row then return end
    return function()
      local e = bind(b)
      if row.heal then
        if not e.heal(target, target.maxHp / 4, called(b, target) .. " restored HP using its " .. rules.name[key] .. "!") then
          b:notify(target, 210)
        end
      elseif not e.raise(target, row, true) then b:notify(target, 210) end
    end
  end
  -- a moment in which the target counts as found out
  local function seen(b, source, target, fn, ...)
    local t = source and source ~= target and b.stages[target]
    if not t or t.identified or keyOf(b, source) ~= "MINDS_EYE" then return fn(...) end
    t.identified = true
    local result = fn(...)
    t.identified = nil
    return result
  end
  wrap(Rules, "accurate", function(original)
    return function(b, source, target, move)
      hub.refused = nil
      if not live(b) then return original(b, source, target, move) end
      local fn = refusal(b, source, target, move)
      if fn then
        hub.refused = { b = b, target = target, fn = fn }
        return false
      end
      local shown = move
      if source ~= target and (move.accuracy or 0) > 0 and move.accuracy <= 100 then
        local own, key, value = keyOf(b, source), keyOf(b, target, source), move.accuracy
        if key == "WONDER_SKIN" and move.category == 0 then value = min(value, 50) end
        if own == "VICTORY_STAR" or keyOfPartner(b, source) == "VICTORY_STAR" then value = value * 1.1 end
        local sky = weather(b, target)
        if key == "SAND_VEIL" and sky == "sand" or key == "SNOW_CLOAK" and sky == "hail" then value = value * 0.8 end
        if key == "TANGLED_FEET" and b.stages[target].confused then value = value / 2 end
        if value ~= move.accuracy then shown = setmetatable({ accuracy = min(100, max(1, floor(value))) }, { __index = move }) end
      end
      -- Unaware: the other's stages don't count, its own do
      local s, t = b.stages[source], source ~= target and b.stages[target]
      local blind, unseen = t and keyOf(b, target, source) == "UNAWARE", t and keyOf(b, source) == "UNAWARE"
      if not blind and not unseen then return seen(b, source, target, original, b, source, target, shown) end
      local accuracy, evasion = s[7], t[8]
      if blind then s[7] = nil end
      if unseen then t[8] = nil end
      local hits = seen(b, source, target, original, b, source, target, shown)
      s[7], t[8] = accuracy, evasion
      return hits
    end
  end)
  wrap(ModBattle, "missed", function(original)
    return function(b, target, move)
      local refused = hub.refused
      hub.refused = nil
      if refused and refused.b == b and refused.target == target then
        refused.fn()
        return true
      end
      return original(b, target, move)
    end
  end)
  wrap(Rules, "hits", function(original)
    return function(b, source, move)
      local n = original(b, source, move)
      local a = live(b) and hub.act
      if a and a.source == source and n == 1 and (move.hits or 0) == 0 and move.category ~= 0 and move.id ~= 165 and not FIXED[move.effect]
          and not (a.entry and a.entry.hits) and not R().flags.single[move.id] and keyOf(b, source) == "PARENTAL_BOND"
          and not ((b.format or 0) ~= 0 and SPREAD[move.target] and #Formation.targets(b, source, move) > 1) then
        a.bond = true
        return 2
      end
      return n
    end
  end)

  -- ------- how hard it hits
  wrap(Rules, "multiplier", function(original)
    return function(b, move, target, source)
      if not live(b) or not b.stages[target] then return original(b, move, target, source) end
      if move.kind == GROUND and not K().grounded(b, target) and keyOf(b, target, source) == "EELEVATE" then return 0 end
      local times = seen(b, source, target, original, b, move, target, source)
      local strong = b.ndxField.strong
      if times > 0 and strong and strong.key == "DELTA_STREAM" and (move.kind == ROCK or move.kind == ELECTRIC or move.kind == ICE)
          and K().is(b, target, FLYING) then times = times / 2 end
      return times
    end
  end)
  -- a stat without the stages it has gained or lost
  local function bare(b, mon, i)
    local s = b.stages[mon]
    local by = s[i]
    s[i] = nil
    local value = Rules.stat(b, mon, i)
    s[i] = by
    return value
  end
  wrap(Rules, "power", function(original)
    return function(b, source, target, move, factor)
      if not live(b) then return original(b, source, target, move, factor) end
      local on, s, t = hub.on.abilities, b.stages[source], b.stages[target]
      local mine, theirs = keyOf(b, source), keyOf(b, target, source)
      local a = hub.act and hub.act.source == source and hub.act or nil
      local sky = weather(b, target)
      if mine == "MEGA_SOL" then sky = "sun" end
      local power
      if sky ~= b.weather and (mine == "MEGA_SOL" or clouded(b)) then power = amid(b, sky, original, b, source, target, move, factor)
      elseif WEIGHED[move.effect] then
        -- Heavy Metal and Light Metal: the species' row says what it weighs
        local one, other = b.data:personal(source.id, source.form), b.data:personal(target.id, target.form)
        local was, theirs_ = one.weight, other.weight
        local function weighs(mon, state, row, key)
          local own = state.ndxWeight or row.weight
          own = own * (METAL[key] or 1) * (mon.item == FLOAT_STONE and Rules.held(b, mon) ~= 0 and 0.5 or 1) - (state.ndxLight or 0)
          return max(1, floor(own))
        end
        local heavy, light = weighs(source, s, one, mine), weighs(target, t, other, theirs)
        if one ~= other then one.weight = heavy end
        other.weight = light
        power = original(b, source, target, move, factor)
        one.weight = was
        other.weight = theirs_
      else power = original(b, source, target, move, factor) end
      local fallen = 0
      for _, mon in ipairs(K().party(b, source)) do if mon ~= source and not mon.egg and mon.hp <= 0 then fallen = fallen + 1 end end
      local special = move.category == 2
      local q = { id = move.id, kind = on.typeNames[move.kind], class = special and "special" or "physical",
        contact = hub.touches(b, source, move), times = factor, power = power, user = mine, target = theirs,
        ally = keyOfPartner(b, source), guard = target ~= source and keyOfPartner(b, target, source) or nil, out = {},
        weather = sky, under = under(b, source), below = under(b, target), full = target.hp >= target.maxHp,
        low = source.hp * 2 <= source.maxHp, burned = source.status == 4, poisoned = (source.status or 0) >= 5, fallen = fallen,
        moved = b.ndxActions ~= nil and K().waits(b, target) == nil, fresh = b.ndxActions ~= nil and t.ndxCame == b.turn,
        added = a and a.added, recoil = (move.drain or 0) < 0 or move.effect == CRASH or R().flag("recoil", move.id) }
      for _, mon in ipairs(K().everyone(b)) do
        local key = keyOf(b, mon)
        if key then q.out[key] = true end
      end
      local times = R().power(q) * R().guard(q)
      if s.ndxFlash and move.kind == FIRE and mine == "FLASH_FIRE" then times = times * 1.5 end
      if s.ndxCharged and move.kind == ELECTRIC then times = times * 2 end
      if theirs == "UNAWARE" then times = times * bare(b, source, special and 5 or 2) / Rules.stat(b, source, special and 5 or 2) end
      if mine == "UNAWARE" then times = times * Rules.stat(b, target, special and 6 or 3) / bare(b, target, special and 6 or 3) end
      if a then
        if a.bond then
          a.blows = (a.blows or 0) + 1
          if a.blows == 2 then times = times / 4 end
        end
        if a.drilled then times = times / 4 end
      end
      return times == 1 and power or max(1, floor(power * times))
    end
  end)
  wrap(DSHooks, "crit", function(original)
    return function(b, attacker, move, high, roll)
      local struck = live(b) and b.stages[attacker] and hub.struck
      if not struck or not b.stages[struck] then return original(b, attacker, move, high, roll) end
      local own, key = keyOf(b, struck, attacker), keyOf(b, attacker)
      if own ~= "BATTLE_ARMOR" and own ~= "SHELL_ARMOR" and b.kind ~= "tutorial" then
        if key == "MERCILESS" and (struck.status or 0) >= 5 then roll = function() return true end
        elseif key == "SUPER_LUCK" then
          local before = roll
          roll = function() return before() or dice(high and 4 or 16) == 1 end
        end
      end
      local critical = original(b, attacker, move, high, roll)
      b.stages[struck].ndxCrit = critical
      return critical
    end
  end)
  wrap(Rules, "baseDamage", function(original)
    return function(b, source, target, move, amount)
      local key = live(b) and keyOf(b, source)
      if not key then return original(b, source, target, move, amount) end
      if key == "SNIPER" and b.stages[target].ndxCrit then amount = floor(amount * 1.5) end
      local side = key == "INFILTRATOR" and not K().allied(b, source, target) and Rules.side(b, target)
      if not side then return original(b, source, target, move, amount) end
      local reflect, light, veil = side.reflect, side.light, side.ndxVeil
      side.reflect, side.light, side.ndxVeil = nil, nil, nil
      amount = original(b, source, target, move, amount)
      side.reflect, side.light, side.ndxVeil = reflect, light, veil
      return amount
    end
  end)
  wrap(Rules, "absorb", function(original)
    return function(b, source, target, move, amount)
      local t = live(b) and source ~= target and b.stages[target]
      if not t or not t.substitute or not passes(b, source, move) then return original(b, source, target, move, amount) end
      local doll = t.substitute
      t.substitute = nil
      amount = original(b, source, target, move, amount)
      t.substitute = doll
      return amount
    end
  end)

  -- Disguise and Ice Face: what the hit takes instead
  wrap(DSHooks, "damage", function(original)
    return function(b, source, target, move, roll)
      local t = live(b) and source ~= target and b.stages[target]
      local key = t and (not t.substitute or passes(b, source, move)) and keyOf(b, target, source)
      local part = key and R().soaks(bind(b), target, key, move.category == 1)
      local damage, critical, times = original(b, source, target, move, roll)
      if not part or damage <= 0 then return damage, critical, times end
      t.ndxSoaked = key
      return part > 0 and max(1, floor(target.maxHp * part)) or 0, false, 1
    end
  end)

  -- ------- after a hit
  wrap(Rules, "afterHit", function(original)
    return function(b, source, target, move, damage)
      if not live(b) then return original(b, source, target, move, damage) end
      local soaked = b.stages[target].ndxSoaked
      if soaked then
        b.stages[target].ndxSoaked = nil
        original(b, source, target, move, damage)
        return R().broken(bind(b, target), target, soaked)
      end
      local on, blocked = hub.on.abilities, b.stages[target].subHit
      local mine, theirs = keyOf(b, source), keyOf(b, target)
      local critical = b.stages[target].ndxCrit
      local oozes = (move.drain or 0) > 0 and theirs == "LIQUID_OOZE" and mine ~= "MAGIC_GUARD"
      -- Guard Dog isn't thrown out
      local stays = move.effect == THROW and keyOf(b, target, source) == "GUARD_DOG"
      local shown = oozes and setmetatable({ drain = 0 }, { __index = move }) or stays and setmetatable({ effect = 0 }, { __index = move }) or move
      -- what went past a Substitute does everything else past it too
      local t = b.stages[target]
      local doll = source ~= target and not blocked and t.substitute
      if doll then t.substitute = nil end
      original(b, source, target, shown, damage)
      if doll and b.stages[target] == t then t.substitute = t.substitute or doll end
      if blocked or damage <= 0 or source == target then return end
      local e = bind(b, target)
      if on.illusion and on.illusion.masks[target] and not b.stages[target].transformed then
        if target.hp > 0 then later(b, function(on_) on_.unmask(target) end) else e.unmask(target) end
      end
      if oozes and source.hp > 0 then e.hurt(source, damage * move.drain / 100, called(b, source) .. " sucked up the liquid ooze!") end
      local q = { id = move.id, kind = on.typeNames[move.kind], class = move.category == 2 and "special" or "physical",
        contact = hub.touches(b, source, move), lost = damage, before = target.hp + damage, critical = critical }
      local fn = theirs and (target.hp > 0 and R().STRUCK or R().LAST)[theirs]
      if fn then fn(e, target, source, q) end
      e = bind(b, source)
      fn = mine and target.hp > 0 and R().LANDED[mine]
      if fn and not hub.cloaked(b, target) then fn(e, source, target, q) end
      fn = mine and target.hp <= 0 and R().FELLS[mine]
      if fn then later(b, function(on_) if on_.up(source) then fn(on_, source) end end) end
      R().struck(e, source, move.id)
    end
  end)

  -- a move that Sheer Force made stronger costs nothing
  wrap(Rules, "finishMove", function(original)
    return function(b, source, move)
      if live(b) and b.stages[source] and move and move.category ~= 0 and hub.on.abilities.added[move.id]
          and keyOf(b, source) == "SHEER_FORCE" then
        if move.effect == EXPLODES then source.hp = 0 end
        return Rules.berry(b, source)
      end
      return original(b, source, move)
    end
  end)
  wrap(DSHooks, "ballThrown", function(original)
    return function(b, ball, foe, caught, ...)
      if live(b) and not caught and not b.ndxFetched then
        b.ndxFetched = true
        later(b, function(e) R().fetches(e, ball) end)
      end
      return original(b, ball, foe, caught, ...)
    end
  end)
  -- inside a Dondozo it does nothing, and nobody asks it
  local IDLE = { id = 150, pp = 1, ndxIdle = true }
  wrap(Rules, "forced", function(original)
    return function(b, mon)
      if live(b) and b.stages[mon] and commanded(b, mon) then return IDLE end
      return original(b, mon)
    end
  end)
  -- Iron Head with the rusted sword or shield, until it leaves or the battle ends
  local function arm(b, mon)
    local other = hub.on.abilities.arms and hub.on.abilities.arms[mon.id]
    for _, slot in ipairs(other and mon.moves or {}) do
      if other[slot.id] then
        b.ndxArmed = b.ndxArmed or {}
        b.ndxArmed[slot], slot.id = slot.id, other[slot.id]
      end
    end
  end

  -- ------- between two actions: coming out, and what a changed ability starts
  local function here(b, mon)
    local any = false
    if not b.stages[mon].ndxHere then return false end
    for _, foe in ipairs(foes(b, mon)) do
      if not b.stages[foe].ndxHere then return false end
      any = true
    end
    return any
  end
  local function enters(b, mon)
    local s, n = b.stages[mon], number(b, mon)
    if s.ndxEntered == n or not here(b, mon) then return end
    s.ndxEntered = n
    local key = R().key[n]
    local e = bind(b, mon)
    if key == "NEUTRALIZING_GAS" then b.ndxField.gas = mon end
    if key == "ANTICIPATION" then
      for _, foe in ipairs(foes(b, mon)) do
        for _, slot in ipairs(foe.moves) do
          local move = b:move(slot.id)
          if move.category ~= 0 and (move.effect == KNOCKS_OUT or Rules.multiplier(b, move, mon, foe) > 1) then return tell(b, called(b, mon) .. " shuddered!") end
        end
      end
    elseif key == "FOREWARN" then
      local best, power
      for _, foe in ipairs(foes(b, mon)) do
        for _, slot in ipairs(foe.moves) do
          local move = b:move(slot.id)
          local worth = move.effect == KNOCKS_OUT and 150 or RETURNS[move.id] and 120 or move.power == 1 and 80 or move.power
          if move.category ~= 0 and (not best or worth > power) then best, power = move.name, worth end
        end
      end
      if best then tell(b, called(b, mon) .. "'s Forewarn alerted it to " .. best .. "!") end
    elseif key == "SLOW_START" then tell(b, called(b, mon) .. " can't get it going!")
    elseif key == "CLOUD_NINE" or key == "AIR_LOCK" then tell(b, "The effects of the weather disappeared.")
    end
    local fn = key and R().ENTRY[key]
    if fn then fn(e, mon) end
  end
  -- Protosynthesis and Quark Drive go by the sun and Electric Terrain, or by Booster Energy (held.lua)
  local function spurred(b, mon)
    local key, s = keyOf(b, mon), b.stages[mon]
    local on
    if key == "PROTOSYNTHESIS" then on = weather(b, mon) == "sun"
    elseif key == "QUARK_DRIVE" then on = K().terrain(b) == "ELECTRIC"
    else return end
    local name = R().name[key]
    if on and not s.ndxBooster then
      local best = bind(b).best(mon)
      s.ndxBooster, s.ndxSpurred = INDEX[best], true
      tell(b, ("The %s activated %s's %s!"):format(key == "PROTOSYNTHESIS" and "harsh sunlight" or "Electric Terrain", called(b, mon), name))
      tell(b, called(b, mon) .. "'s " .. STAT_NAMES[best] .. " was heightened!")
    elseif s.ndxSpurred and not on then
      s.ndxBooster, s.ndxSpurred = nil, nil
      tell(b, ("The effects of %s's %s wore off!"):format(called(b, mon), name))
    end
  end
  local function mimics(b, mon)
    local s, now = b.stages[mon], K().terrain(b)
    if K().tera(b, mon) then return end
    local kind = keyOf(b, mon) == "MIMICRY" and now and TERRAIN_TYPES[now] or nil
    if kind == s.ndxMimics then return end
    if kind then bind(b).become(mon, kind)
    else
      s.ndxTypes = nil
      tell(b, called(b, mon) .. " returned to its original type!")
    end
    s.ndxMimics = kind
  end
  -- Castform's are the cartridge's own forms
  local CASTFORM, SKIES = 351, { sun = { 1, "FIRE" }, rain = { 2, "WATER" }, hail = { 3, "ICE" } }
  local function forecast(b, mon)
    if mon.id ~= CASTFORM or b.stages[mon].transformed then return end
    local sky = keyOf(b, mon) == "FORECAST" and SKIES[weather(b, mon)] or nil
    local form = sky and sky[1] or 0
    if (mon.form or 0) == form then return end
    b.ndxCast = b.ndxCast or {}
    if not b.ndxCast[mon] then b.ndxCast[mon] = { mon.form } end
    mon.form = form > 0 and form or nil
    if not K().tera(b, mon) then
      local n = hub.on.abilities.types[sky and sky[2] or "NORMAL"]
      K().become(b, mon, n, n)
    end
    b:say(called(b, mon) .. " transformed!", { kind = "status", target = mon, up = true, changed = true })
  end
  local function between(b)
    for _, mon in ipairs(bySpeed(b)) do
      if mon.hp > 0 and b.stages[mon] then
        -- (Groudon and Kyogre change before their Ability shows)
        if hub.on.arrives and here(b, mon) then hub.on.arrives(b, mon) end
        if here(b, mon) then R().comes(bind(b), mon) end
        enters(b, mon)
      end
    end
    local strong = b.ndxField.strong
    if strong and not anyone(b, strong.key) then
      b.ndxField.strong = nil
      if strong.weather and b.weather == strong.weather then b.weather, b.weatherTurns, b.fieldWeather = nil, nil, nil end
      tell(b, R().STRONG[strong.key].ends)
    end
    for _, mon in ipairs(bySpeed(b)) do
      if b.stages[mon].ndxHere then
        arm(b, mon)
        if keyOf(b, mon) ~= "ILLUSION" and not b.stages[mon].transformed then bind(b).unmask(mon) end
        if (b.format or 0) ~= 0 and mon.hp > 0 then R().commands(bind(b), mon) end
        if b.stages[mon].ndxCommands and not commanded(b, mon) then b.stages[mon].ndxCommands, b.stages[mon].hidden = nil, nil end
        spurred(b, mon)
        mimics(b, mon)
        if mon.hp > 0 then
          forecast(b, mon)
          if mon.id == CHERRIM or bind(b).shape(mon) == "CHERRIM_SUNSHINE" then R().blooms(bind(b), mon) end
        end
      end
    end
  end
  wrap(Rules, "enter", function(original)
    return function(b, mon)
      if not live(b) then return original(b, mon) end
      local s, side = b.stages[mon], Rules.side(b, mon)
      s.ndxCame = b.ndxActions and b.turn or b.turn - 1
      s.ndxLaden = (mon.item or 0) ~= 0
      local toxic = side.toxic
      local safe = toxic and shuns(b, mon, toxic == 2 and "toxic" or "poison")
      if safe and not K().is(b, mon, 3) then side.toxic = nil end
      original(b, mon)
      if safe and not side.toxic and not K().is(b, mon, 3) then side.toxic = toxic end
      between(b)
    end
  end)
  -- after every action, and whenever somebody may have fainted
  wrap(Events, "faints", function(original)
    return function(b, ...)
      local a = live(b) and hub.act and hub.act.b == b and hub.act or nil
      local result = original(b, ...)
      if not live(b) or b.ndxSettling then return result end
      b.ndxSettling = true
      if a and a.move.kind == ELECTRIC and a.move.category ~= 0 and b.stages[a.source] then b.stages[a.source].ndxCharged = nil end
      for _, list in ipairs((b.format or 0) ~= 0 and { b.allies, b.enemies } or { { b.hero }, { b.foe } }) do
        for _, mon in ipairs(list) do
          local s = b.stages[mon]
          if s and mon.hp <= 0 and not s.ndxDown then
            s.ndxDown = true
            for _, other in ipairs(K().everyone(b)) do
              local fn = R().FALLEN[keyOf(b, other)]
              if fn then
                -- what it had, gone or not
                later(b, function(e)
                  if not e.up(other) then return end
                  local key = e.key
                  function e.key(one, gone) if gone then return R().key[hub.ability(b, one)] end return key(one) end
                  fn(e, other, mon, K().allied(b, other, mon))
                end)
              end
            end
          end
        end
      end
      while b.ndxLater do
        local waiting = b.ndxLater
        b.ndxLater = nil
        for _, fn in ipairs(waiting) do fn(bind(b)) end
      end
      if b.hero and b.foe then between(b) end
      b.ndxSettling = nil
      -- Dancer: the same move once more, by whoever has it
      if a and a.landed and not b.ndxDancing and R().flag("dance", a.move.id) then
        for _, mon in ipairs(bySpeed(b)) do
          if mon ~= a.source and mon.hp > 0 and keyOf(b, mon) == "DANCER" and not b.stages[mon].charge then
            local at = a.target
            if at == a.source or not at or at.hp <= 0 or at == mon then at = K().allied(b, mon, a.source) and foes(b, mon)[1] or a.source end
            if at and at.hp > 0 then
              b.ndxDancing = true
              b:call(mon, at, a.move.id)
              Events.faints(b)
              b.ndxDancing = nil
            end
          end
        end
      end
      return result
    end
  end)
  wrap(Events, "leaving", function(original)
    return function(b, mon)
      if live(b) and mon and hub.chase then hub.chase(b, mon) end
      if live(b) and mon and mon.hp > 0 and b.stages[mon] then
        local key = keyOf(b, mon)
        if key == "REGENERATOR" then mon.hp = min(mon.maxHp, mon.hp + floor(mon.maxHp / 3))
        elseif key == "NATURAL_CURE" and mon.status then Rules.cure(b, mon) end
      end
      if live(b) and mon and b.stages[mon] then
        A.disarm(b, mon)
        R().leaves(bind(b), mon)
        if b.ndxCast and b.ndxCast[mon] then mon.form, b.ndxCast[mon] = b.ndxCast[mon][1], nil end
      end
      return original(b, mon)
    end
  end)

  -- ------- the end of a turn
  -- Pickup: what somebody else has used up in this turn
  local PICKUP = 53
  local function pickUp(b, mon)
    local found = {}
    for _, other in ipairs(K().everyone(b)) do
      local used = b.ndxUsed and b.ndxUsed[other]
      if other ~= mon and used and used.turn == b.turn then found[#found + 1] = other end
    end
    local from = found[1] and found[math.random(#found)]
    if not from then return end
    remember(b, mon)
    mon.item = b.ndxUsed[from].id
    b.ndxUsed[from], b.ndxHad[from], b.ndxAteLast[from] = nil, nil, nil
    tell(b, called(b, mon) .. " found one " .. b.data.text:get(54, mon.item) .. "!")
  end
  wrap(Rules, "residual", function(original)
    return function(b, mon)
      if not live(b) then return original(b, mon) end
      -- (alone against one the engine keeps a flinch to itself: whoever hasn't had its turn by now)
      for _, one in ipairs(b.ndxSteady ~= b.turn and b.ndxActions and K().everyone(b) or {}) do
        if keyOf(b, one) == "STEADFAST" and K().waits(b, one) then raise(b, one, { speed = 1 }) end
      end
      b.ndxSteady = b.turn
      local s, key = b.stages[mon], keyOf(b, mon)
      if s.yawn == 1 and shuns(b, mon, "sleep") then s.yawn = nil end
      local safe = clouded(b) or b.weather == "hail" and (b.ndxField.snow or key == "SLUSH_RUSH" or key == "ICE_FACE")
      if safe and (b.weather == "sand" or b.weather == "hail") then amid(b, nil, original, b, mon) else original(b, mon) end
      s.ndxFlinch = nil
      if mon.hp > 0 and (mon.item or 0) == 0 and Rules.ability(b, mon) == PICKUP then pickUp(b, mon) end
      local fn = mon.hp > 0 and key and R().ENDS[key]
      if fn then fn(bind(b, mon), mon) end
    end
  end)

  -- ------- what can be chosen
  wrap(Rules, "trapped", function(original)
    return function(b, mon)
      if live(b) and hub.sheds and hub.sheds(b, mon) then return false end
      if original(b, mon) then return true end
      if not live(b) or not b.stages[mon] or not K().out(b, mon) then return false end
      local rider = b.stages[mon].ndxCommander
      if rider and commanded(b, rider) == mon then return true end
      for _, foe in ipairs(foes(b, mon)) do
        local key = keyOf(b, foe)
        if key == "SHADOW_TAG" and keyOf(b, mon) ~= key or key == "ARENA_TRAP" and K().grounded(b, mon)
          or key == "MAGNET_PULL" and K().is(b, mon, 8) then return true end
      end
      return false
    end
  end)
  wrap(Rules, "canUse", function(original)
    return function(b, mon, slot)
      if not original(b, mon, slot) then return false end
      local s = live(b) and b.stages[mon]
      return not (s and s.ndxFirst and s.ndxFirst ~= slot.id and keyOf(b, mon) == "GORILLA_TACTICS")
    end
  end)
  local DRAWS = { LIGHTNING_ROD = ELECTRIC, STORM_DRAIN = 10 }
  wrap(Formation, "targets", function(original)
    return function(b, source, move)
      local out = original(b, source, move)
      -- while the moves are chosen everybody can be
      if not live(b) or b.reserved or move.target ~= 0 and move.target ~= 3 and move.target ~= 9 then return out end
      local key = keyOf(b, source)
      if key == "STALWART" or key == "PROPELLER_TAIL" then
        local s = b.stages[source]
        local at = b.ndxActions and b.ndxActions[source] and b.ndxActions[source].target
        if s and at and at.hp > 0 and K().out(b, at) then return { at } end
        return out
      end
      if #out < 2 or breaks(b, source) then return out end
      for _, mon in ipairs(out) do if DRAWS[keyOf(b, mon)] == move.kind then return { mon } end end
      return out
    end
  end)

  -- ------- berries
  local function berry(id) return id and (id >= 149 and id <= 212 or hub.on.held and hub.on.held.berry(id)) end
  wrap(Rules, "berry", function(original)
    return function(b, mon)
      local s = live(b) and b.stages[mon]
      if not s or not berry(mon.item) then return original(b, mon) end
      for _, foe in ipairs(foes(b, mon)) do
        local key = keyOf(b, foe)
        if key == "UNNERVE" or key == "AS_ONE_GLASTRIER" or key == "AS_ONE_SPECTRIER" then return end
      end
      local had, hp = mon.item, mon.hp
      original(b, mon)
      if mon.item or mon.hp <= 0 then return end
      local key = keyOf(b, mon)
      if key == "RIPEN" and mon.hp > hp then feed(b, mon, had) end
      if key == "CUD_CHEW" then s.ndxChew = { id = had, at = b.turn } end
      if key == "CHEEK_POUCH" then bind(b).heal(mon, mon.maxHp / 3, called(b, mon) .. "'s Cheek Pouch restored its HP!") end
      local other = partner(b, mon)
      if other and keyOf(b, other) == "SYMBIOSIS" and (other.item or 0) ~= 0 then
        later(b, function(e)
          if (mon.item or 0) ~= 0 or (other.item or 0) == 0 or not e.up(mon) or not e.up(other) then return end
          local name = e.item(other)
          hand(b, other, mon)
          e.tell(called(b, other) .. " passed its " .. name .. " to " .. called(b, mon) .. "!")
        end)
      end
    end
  end)
end

function A.disarm(b, mon)
  for _, slot in ipairs(b.ndxArmed and mon.moves or {}) do
    if b.ndxArmed[slot] then slot.id, b.ndxArmed[slot] = b.ndxArmed[slot], nil end
  end
end

-- The battle is over: what was taken in it goes back, but for what the player took in the wild.
function A.over(b)
  local taken = b.ndxTaken
  b.ndxTaken = nil
  for mon, was in pairs(b.ndxCast or {}) do mon.form = was[1] end
  b.ndxCast = nil
  for slot, id in pairs(b.ndxArmed or {}) do slot.id = id end
  b.ndxArmed, b.ndxFetched, b.ndxLater = nil, nil, nil
  if b.ndxField then b.ndxField.gas, b.ndxField.strong = nil, nil end
  local own = {}
  for _, mon in ipairs(b.p and b.p.party or {}) do own[mon] = true end
  -- those that lost something get it back; what the others still have of it goes
  for mon, item in pairs(taken or {}) do
    if b.trainer or own[mon] then
      if item ~= 0 then mon.item = item
      elseif b.trainer then mon.item = nil
      else
        for other, had in pairs(taken) do if own[other] and other ~= mon and had ~= 0 and had == mon.item then mon.item = nil break end end
      end
    end
  end
end

return A
