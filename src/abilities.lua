-- Real abilities newer than Gen 3 (data/abilities.lua, tools/build_abilities.py).
--
-- The Gen 3 battle engine names a battler's ability through the adapter's `abilityOf` (a name
-- string, "TECHNICIAN") and acts on it inside its own functions. A mod cannot add a branch to
-- those, but nearly every place an ability acts is an exported function or a battle hook, so:
--   * names and numbers: each ability gets its id (78+) in the adapter's id table, the species
--     module's ability names and the battle helpers' id lookups; the summary shows its text
--   * which Pokemon have it: a species' ability pair is set on the live table from its real
--     slots (a slot whose ability is not here keeps the closest Gen 3 one), and `abilityOf`
--     answers from the species and the Pokemon's ability slot, so a Pokemon already in a save
--     (it stores the number it was given) gets its real ability too
--   * what it does, through wraps and hooks:
--       Damage.base         power: TECHNICIAN, STRONG_JAW, IRON_FIST, TOUGH_CLAWS, RECKLESS,
--                           SAND_FORCE, RIVALRY, PROTOSYNTHESIS, QUARK_DRIVE; taken: HEATPROOF, DRY_SKIN
--       battle.damage       ADAPTABILITY, SNIPER, TINTED_LENS, MULTISCALE, FLUFFY, FILTER,
--                           SOLID_ROCK, PRISM_ARMOR, PROTOSYNTHESIS, QUARK_DRIVE (defence)
--       battle.crit         SUPER_LUCK          battle.accuracy  SNOW_CLOAK
--       battle.turn_order   PRANKSTER, SAND_RUSH, SLUSH_RUSH, PROTOSYNTHESIS, QUARK_DRIVE (speed)
--       switchIn            SNOW_WARNING, FRISK, ANTICIPATION
--       endTurn             ICE_BODY, HYDRATION, DRY_SKIN
--       switchOut           REGENERATOR
--       absorb              SAP_SIPPER, MOTOR_DRIVE, STORM_DRAIN, DRY_SKIN, BULLETPROOF
--       onDamage            IRON_BARBS, JUSTIFIED, RATTLED, STAMINA, WEAK_ARMOR, AFTERMATH,
--                           POISON_TOUCH, MOXIE, BEAST_BOOST
--       changeStat          BIG_PECKS, FLOWER_VEIL, DEFIANT, COMPETITIVE
--       Status moves        LEAF_GUARD, SWEET_VEIL, FLOWER_VEIL (a status from a move's side
--                           effect is not blocked: that check is local to the engine)
--     HEALER and TELEPATHY are src/abilities_more.lua's, HONEY_GATHER src/honey.lua's (after a won
--     battle); a held Booster Energy (src/held/gen3.lua) also starts PROTOSYNTHESIS / QUARK_DRIVE
--   The rest of the newer abilities are src/abilities_more.lua's
-- An ability whose wrap target is missing is not installed, and its Pokemon keep the closest
-- Gen 3 ability. Every addition runs protected: an error falls back to the engine's own result.

local RealAbilities = {}

local function set(list)
  local t = {}
  for _, k in ipairs(list) do t[k] = true end
  return t
end

-- RealAbilities.flags: data/move_flags.lua's move lists (punch, bite, recoil, bullet), handed over
-- by src/abilities_more.lua's install. Whether a move, by the battle's name for it
-- (Moves.constName), is on one:
local function flagged(kind, name)
  local list = RealAbilities.flags and RealAbilities.flags[kind]
  return list ~= nil and name ~= nil and list[(name:upper():gsub("[^%w]", ""))] == true
end

-- the abilities that have no effect here (installed for their name and text)
-- (nothing to do in a battle: their effects are elsewhere)
local QUIET = set{ "HONEY_GATHER" }

local function safe(fn, ...)
  local ok, a, b = pcall(fn, ...)
  if ok then return true, a, b end
  return false
end

local function contact(move)
  return ((tonumber(move and move.flags) or 0) % 2) == 1
end

-- the battle's current adapter (a mod has no `package`; the module is loaded by then)
local Battle
local function adapter()
  if not Battle then
    local ok, B = pcall(require, "src.core.game3.battle")
    Battle = ok and B or nil
  end
  return Battle and Battle._adapter
end

local function abilityOf(ad, b)
  if not (ad and b) then return nil end
  local ok, name = pcall(ad.abilityOf, ad, b)
  return ok and name or nil
end

-- a battler's HP as the adapter tells it
local function hpOf(ad, x)
  if ad.hp then return tonumber(ad:hp(x)) or 0 end
  return tonumber(x.mon and x.mon.hp) or 0
end

-- whether added effects pass a Pokemon by: Shield Dust, a Covert Cloak (RealAbilities.heldKind: what
-- kind of held item it has, src/abilities_more.lua's)
function RealAbilities.sparedAdded(ad, b)
  return abilityOf(ad, b) == "SHIELD_DUST"
    or (RealAbilities.heldKind ~= nil and RealAbilities.heldKind(b) == "covertCloak")
end

-- b's standing partner in a double battle, else nil. The one copy: src/abilities_more.lua,
-- src/move_field.lua, src/move_rules.lua and src/held/gen3.lua ask this one too
function RealAbilities.partnerOf(ad, b)
  if not (ad and b and ad.partnerOf) then return nil end
  local ok, p = pcall(ad.partnerOf, ad, b)
  if ok and type(p) == "table" and p ~= b and hpOf(ad, p) > 0 then return p end
  return nil
end
local partnerOf = RealAbilities.partnerOf

-- every standing foe of b (both in a double battle). A fainted foe is never in it: with no foe
-- standing the list is empty. (The adapter's foeOf only stands in for an adapter without foesOf.)
function RealAbilities.foesOf(ad, b)
  local list = {}
  if not (ad and b) then return list end
  local ok, all = false, nil
  if ad.foesOf then ok, all = pcall(ad.foesOf, ad, b) end
  if not (ok and type(all) == "table") then
    local okF, f = false, nil
    if ad.foeOf then okF, f = pcall(ad.foeOf, ad, b) end
    all = (okF and type(f) == "table") and { f } or {}
  end
  for _, f in ipairs(all) do
    if type(f) == "table" and f ~= b and hpOf(ad, f) > 0 then list[#list + 1] = f end
  end
  return list
end
local foesOf = RealAbilities.foesOf

-- a battle line broken to the text box's width (26 letters)
local function wrap26(s)
  local out, line = {}, ""
  for word in tostring(s):gmatch("%S+") do
    if line == "" then line = word
    elseif #line + 1 + #word <= 26 then line = line .. " " .. word
    else out[#out + 1] = line; line = word end
  end
  if line ~= "" then out[#out + 1] = line end
  return table.concat(out, "\n")
end

local WeatherRules
local function weatherRules()
  if WeatherRules == nil then
    local ok, R = pcall(require, "src.core.game3.battle.rules")
    WeatherRules = ok and type(R) == "table" and R.weather or false
  end
  return WeatherRules or nil
end
-- the battle's weather as the engine decides it (SNOWY is hail; none under Cloud Nine / Air Lock)
local function weather(ad)
  local st = ad and ad._st
  local W = weatherRules()
  if not (st and W and W.effective) then return st and st.weather or nil end
  local ok, w = pcall(W.effective, st, ad)
  return ok and w or nil
end

-- Protosynthesis in sun, Quark Drive on Electric Terrain (src/move_field.lua keeps the terrain)
-- b: the battler (Booster Energy, src/held/gen3.lua, sets b.__ndxBooster while it is in)
local function boosterOn(ad, ab, b)
  if (ab == "PROTOSYNTHESIS" or ab == "QUARK_DRIVE") and b and b.__ndxBooster then return true end
  if ab == "PROTOSYNTHESIS" then return weather(ad) == "SUN" end
  if ab ~= "QUARK_DRIVE" then return false end
  local f = ad and ad._st and ad._st.__ndxField
  return f ~= nil and (f.terrainTurns or 0) > 0 and f.terrain == "ELECTRIC"
end

local function gender(b)
  local mon = b and b.mon
  local g = mon and mon.gender
  if g == "M" or g == "F" then return g end
  return nil
end

local function moveName(require, move)
  if type(move) ~= "table" then return nil end
  if type(move.id) == "string" then return move.id end
  local okM, Moves = pcall(require, "src.core.game3.battle.moves")
  return okM and Moves.constName and Moves.constName(tonumber(move.numId) or tonumber(move.id) or -1) or nil
end

-- the highest of the battler's five stats (ties in order); staged: with its stat stages counted
local FIVE = { "attack", "defense", "spAtk", "spDef", "speed" }
local function bestStat(b, staged)
  local mon = b and b.mon or {}
  local okD, Damage = false, nil
  if staged then okD, Damage = pcall(require, "src.core.game3.battle.damage") end
  local best, val = "attack", -1
  for _, k in ipairs(FIVE) do
    local v = tonumber(mon[k]) or 0
    if okD and Damage.applyStage then v = Damage.applyStage(v, b.stages and b.stages[k] or 0) end
    if v > val then best, val = k, v end
  end
  return best
end
-- the stat Protosynthesis and Quark Drive raise: settled when the boost is first asked for, kept
-- while it lasts (effectiveSpeed below forgets it once the boost is off)
local function boostedStat(b)
  if not b.__ndxBoostStat then b.__ndxBoostStat = bestStat(b, true) end
  return b.__ndxBoostStat
end

-- Hooks have to exist when the mod loads; they act only once install() has run.
function RealAbilities.hooks(mod)
  local on = function() return RealAbilities._on end

  mod.hooks:wrap("battle.damage", function(nextFn, c)
    local dmg, info = nextFn(c)
    if not on() or type(c) ~= "table" or (tonumber(dmg) or 0) <= 0 or type(info) ~= "table" then return dmg, info end
    local ok, out = pcall(function()
      local ad = adapter()
      local ua, ta = abilityOf(ad, c.user), abilityOf(ad, c.target)
      local d = tonumber(dmg)
      local eff = tonumber(info.effectiveness) or 1
      local mtype = tonumber(info.moveType)
      if ua == "ADAPTABILITY" and (tonumber(info.stab) or 1) > 1 and not info.teraStab then d = d * 2 / 1.5 end
      if ua == "SNIPER" and info.critical then d = d * 1.5 end
      if ua == "TINTED_LENS" and eff > 0 and eff < 1 then d = d * 2 end
      if ta == "MULTISCALE" and ad and ad:hp(c.target) >= ad:maxHp(c.target) then d = d / 2 end
      if ta == "FLUFFY" then
        if contact(c.move) then d = d / 2 end
        if mtype == 10 then d = d * 2 end                     -- FIRE
      end
      if (ta == "FILTER" or ta == "SOLID_ROCK" or ta == "PRISM_ARMOR") and eff > 1 then d = d * 0.75 end
      if boosterOn(ad, ta, c.target) then
        local best = boostedStat(c.target)
        if (info.physical and best == "defense") or (not info.physical and best == "spDef") then d = d / 1.3 end
      end
      return math.max(1, math.floor(d))
    end)
    if ok then return out, info end
    return dmg, info
  end)

  mod.hooks:wrap("battle.accuracy", function(nextFn, c)
    if on() and type(c) == "table" and tonumber(c.accuracy) then
      local ad = adapter()
      if abilityOf(ad, c.target) == "SNOW_CLOAK" and weather(ad) == "HAIL" then
        c.accuracy = math.floor(c.accuracy * 80 / 100)
      end
    end
    return nextFn(c)
  end)

  -- a: first battler, b: second; true when a moves first
  mod.hooks:wrap("battle.turn_order", function(nextFn, a, aMove, b, bMove, ctx)
    if not on() or not (a and b and aMove and bMove) then return nextFn(a, aMove, b, bMove, ctx) end
    local ok, decided = pcall(function()
      local ad = adapter()
      local pa, pb = RealAbilities.priorityOf(ad, a, aMove), RealAbilities.priorityOf(ad, b, bMove)
      -- a priority one of ours changed (Prankster, Triage, Gale Wings): it decides; the cart only
      -- knows the moves' own
      local rawA, rawB = tonumber(aMove.priority) or 0, tonumber(bMove.priority) or 0
      if pa ~= pb and (pa ~= rawA or pb ~= rawB) then return pa > pb end
      if pa ~= pb then return nil end
      -- only decide when something of ours changes the speeds, so the cart keeps its own
      -- tie-break otherwise
      local reverse = RealAbilities.reverseSpeed and RealAbilities.reverseSpeed(ad and ad._st)
      local sa, ma = RealAbilities.effectiveSpeed(ad, a)
      local sb, mb = RealAbilities.effectiveSpeed(ad, b)
      if not (ma or mb or reverse) or sa == sb then return nil end
      if reverse then return sa < sb end
      return sa > sb
    end)
    if ok and decided ~= nil then return decided end
    return nextFn(a, aMove, b, bMove, ctx)
  end)
end

-- Speed as the turn order sees it: stages, paralysis, the weather-speed abilities, plus any
-- modifier another module registered (src/move_field.lua: Tailwind). Returns the speed and
-- whether anything of ours changed it.
RealAbilities.boosterOn = function(ad, ab, b) return boosterOn(ad, ab, b) end
RealAbilities.speedModifiers = {}                -- key -> fn(ad, b) -> multiplier (1 = none)
RealAbilities.reverseSpeed = nil                 -- fn(st) -> true while slower goes first
function RealAbilities.effectiveSpeed(ad, b)
  local over = b.__ndxStat and tonumber(b.__ndxStat.speed)        -- Speed Swap (src/move_rules.lua)
  local s
  -- the cart's own Speed first (Transform, Swift Swim, Chlorophyll, stages, the badge, Macho Brace,
  -- paralysis, a Quick Claw that came up), with Speed Swap's base in for the one call
  local okE, Engine = pcall(require, "src.core.game3.battle.engine")
  if okE and type(Engine.speedOf) == "function" and b.mon then
    local mon, base = b.mon, b.mon.speed
    if over then mon.speed = over end
    local okS, v = pcall(Engine.speedOf, b, ad and ad._st, ad)
    mon.speed = base
    if okS then s = tonumber(v) end
  end
  local cart = s ~= nil
  if not s then
    s = over or tonumber(b.mon and b.mon.speed) or 0
    local okD, Damage = pcall(require, "src.core.game3.battle.damage")
    if okD and Damage.applyStage then s = Damage.applyStage(s, b.stages and b.stages.speed or 0) end
  end
  local ab, w, modified = abilityOf(ad, b), weather(ad), over ~= nil
  local boosted = boosterOn(ad, ab, b)
  if not boosted then b.__ndxBoostStat = nil end
  if boosted and boostedStat(b) == "speed" then s, modified = s * 1.5, true
  elseif (ab == "SAND_RUSH" and w == "SAND") or (ab == "SLUSH_RUSH" and w == "HAIL") then s, modified = s * 2, true end
  for _, fn in pairs(RealAbilities.speedModifiers) do
    local okM, m = pcall(fn, ad, b)
    if okM and tonumber(m) and m ~= 1 then s, modified = s * m, true end
  end
  if not cart and ad and ad:status(b) == "PAR" then s = s / 4 end
  return s, modified
end

function RealAbilities.priorityOf(ad, b, mv)
  local p = tonumber(mv and mv.priority) or 0
  if abilityOf(ad, b) == "PRANKSTER" and (tonumber(mv and mv.power) or 0) == 0 then p = p + 1 end
  return p
end

-- opts: { data = data/abilities.lua, require, log, formSlots = { [formId] = slot } }
function RealAbilities.install(opts)
  local require, log, data = opts.require, opts.log, opts.data or {}
  local okA, Adapter = pcall(require, "src.core.game3.battle.adapter")
  local okAb, Ab = pcall(require, "src.core.game3.battle.abilities")
  local okP, P = pcall(require, "src.core.game3.pokemon")
  if not (okA and okAb and okP and type(Adapter.ABILITY_BY_ID) == "table" and type(Adapter.new) == "function") then
    if log then log:warn("real abilities are off: the battle engine's ability table was not found") end
    return false
  end
  local okS, Secondary = pcall(require, "src.core.game3.battle.effects.secondary")
  local okD, Damage = pcall(require, "src.core.game3.battle.damage")
  local okSt, Status = pcall(require, "src.core.game3.battle.effects.status")
  local okT, Types = pcall(require, "src.core.game3.battle.types")
  local okState, State = pcall(require, "src.core.game3.battle.state")
  local okI, ItemsData = pcall(require, "src.core.game3.items_data")

  -- which abilities can work: their wrap targets exist
  local need = {
    damage = okD and type(Damage.base) == "function",
    switchIn = type(Ab.switchIn) == "function", endTurn = type(Ab.endTurn) == "function",
    switchOut = type(Ab.switchOut) == "function", absorb = type(Ab.absorb) == "function",
    onDamage = type(Ab.onDamage) == "function",
    stat = okS and type(Secondary.changeStat) == "function",
    status = okSt and type(Status.cantMakeAsleep) == "function",
  }
  local REQUIRES = {
    TECHNICIAN = "damage", STRONG_JAW = "damage", IRON_FIST = "damage", TOUGH_CLAWS = "damage",
    RECKLESS = "damage", SAND_FORCE = "damage", HEATPROOF = "damage", DRY_SKIN = "damage", RIVALRY = "damage",
    PROTOSYNTHESIS = "damage", QUARK_DRIVE = "damage", SNOW_WARNING = "switchIn", FRISK = "switchIn", ANTICIPATION = "switchIn",
    ICE_BODY = "endTurn", HYDRATION = "endTurn", REGENERATOR = "switchOut", SAP_SIPPER = "absorb",
    MOTOR_DRIVE = "absorb", STORM_DRAIN = "absorb", BULLETPROOF = "absorb", IRON_BARBS = "onDamage",
    JUSTIFIED = "onDamage", RATTLED = "onDamage", STAMINA = "onDamage", WEAK_ARMOR = "onDamage",
    AFTERMATH = "onDamage", POISON_TOUCH = "onDamage", MOXIE = "onDamage", BEAST_BOOST = "onDamage",
    EELEVATE = "onDamage",
    BATTLE_BOND = "onDamage",
    BIG_PECKS = "stat", DEFIANT = "stat", COMPETITIVE = "stat", FLOWER_VEIL = "stat",
    LEAF_GUARD = "status", SWEET_VEIL = "status",
  }
  local byKey, bySlug, idOf, textOf = {}, {}, {}, {}
  for _, d in ipairs(data.defs or {}) do
    local req = REQUIRES[d.key]
    if req == nil or need[req] then
      byKey[d.key], bySlug[d.slug], idOf[d.key], textOf[d.id] = d, d, d.id, d.text
    end
  end

  -- names and numbers
  local function names()
    for key, d in pairs(byKey) do
      Adapter.ABILITY_BY_ID[d.id] = key
      if type(P._abilityNames) == "table" then P._abilityNames[d.id] = d.name end
    end
  end
  if not P._abilityNames then pcall(P.abilityName, 1) end
  names()
  if not Ab.__nationalDexAbilities then
    Ab.__nationalDexAbilities = true
    local id = Ab.id
    Ab.id = function(ab) return idOf[ab] or id(ab) end
    local okH, H = pcall(require, "src.core.game3.battle.effects._helpers")
    if okH and type(H) == "table" and type(H.abilityId) == "function" then
      local hid = H.abilityId
      H.abilityId = function(name) return idOf[name] or hid(name) end
    end
    local okSD, SummaryData = pcall(require, "src.core.game3.summary_data")
    if okSD and type(SummaryData.abilityDescription) == "function" then
      local desc = SummaryData.abilityDescription
      SummaryData.abilityDescription = function(abilityId, name, ...)
        local t = textOf[tonumber(abilityId) or -1]
        if t then return t end
        return desc(abilityId, name, ...)
      end
    end
  end

  -- which Pokemon have it: live ability pairs, and the real name by species and slot
  local real = {}                                  -- slot -> { [1] = KEY?, [2] = KEY? }
  local function pairOf(slots)
    local ids, keys = {}, {}
    for _, s in ipairs(slots or {}) do
      local d = bySlug[s[1]]
      local id = d and d.id or tonumber(s[2]) or 0
      if id > 0 then
        local dup = false
        for _, v in ipairs(ids) do if v == id then dup = true end end
        if not dup then ids[#ids + 1] = id; keys[#ids] = d and d.key or false end
      end
    end
    return ids, keys
  end
  local function applyPairs()
    if type(P._abilities) ~= "table" then return 0 end
    local n = 0
    local function put(slot, slots)
      if not slot then return end
      local ids, keys = pairOf(slots)
      if #ids == 0 then return end
      local any = keys[1] or keys[2]
      if not any then return end                       -- nothing real: keep the record's pair
      P._abilities[slot] = { ids[1], ids[2] or 0 }
      real[slot] = { keys[1] or nil, keys[2] or nil }
      n = n + 1
    end
    for dex, slots in pairs(data.species or {}) do
      put(P.speciesFromNational and P.speciesFromNational(dex), slots)
    end
    for fid, slots in pairs(data.forms or {}) do
      put(opts.formSlots and opts.formSlots[fid], slots)
    end
    return n
  end
  local count = applyPairs()
  if P.onReload then P.onReload(function() names() applyPairs() end, "national_dex_gen3.abilities") end

  local function realFor(b)
    -- (an Ability Patch was used on it: its hidden ability, src/hidden_ability.lua; a cart
    -- ability has no key here and keeps the name the battle gave it)
    local hiddenKeyFor = RealAbilities.hiddenKeyFor
    if hiddenKeyFor then
      local patched, key = hiddenKeyFor(b)
      if patched then return key end
    end
    local mon = b.mon or {}
    local species = tonumber(b.species) or tonumber(mon.species)
    local r = species and real[species]
    if not r then return nil end
    local pair = P._abilities and P._abilities[species] or {}
    local slot = tonumber(mon.abilityNum or mon.altAbility)
    if not slot then slot = (pair[2] and pair[2] ~= 0) and ((tonumber(mon.personality) or 0) % 2) or 0 end
    if not (pair[2] and pair[2] ~= 0) then slot = 0 end
    return r[(slot % 2) + 1]
  end
  -- a battler's newer ability without a battle's adapter (Illusion is decided as it is built)
  RealAbilities.keyOf = realFor

  if not Adapter.__nationalDexAbilities then
    Adapter.__nationalDexAbilities = true
    local new = Adapter.new
    Adapter.new = function(...)
      local a = new(...)
      if type(a) == "table" and type(a.abilityOf) == "function" then
        local of = a.abilityOf
        a.abilityOf = function(self, b)
          local name = of(self, b)
          if not b or b.expTracedAbility or b.expAbilitySuppressed then return name end
          local ok, r = pcall(realFor, b)
          if ok and r then return r end
          return name
        end
      end
      return a
    end
  end

  local function prefixed(ad, b)
    if okState and State.prefixedName then
      local ok, n = pcall(State.prefixedName, ad._st, b)
      if ok and n then return n end
    end
    return (ad.displayName and ad:displayName(b)) or "POKeMON"
  end
  local function raise(ad, b, stat, delta, flags)
    if okS then return Secondary.changeStat(ad, b, stat, delta, flags or {}) end
  end
  local function hasType(b, t) return b and (b.type1 == t or b.type2 == t) end
  local ID = okT and Types.ID or {}

  -- Damage.base: power, and the defending side's Heatproof / Dry Skin
  if need.damage and not Damage.__nationalDexAbilities then
    Damage.__nationalDexAbilities = true
    local base = Damage.base
    Damage.base = function(attacker, defender, move, o, ...)
      if not (RealAbilities._on and type(o) == "table" and o.adapter and type(move) == "table") then
        return base(attacker, defender, move, o, ...)
      end
      local ok, mult = pcall(function()
        local ad = o.adapter
        local aa, da = abilityOf(ad, attacker), abilityOf(ad, defender)
        local power = tonumber(o.power) or tonumber(move.power) or 0
        local mtype = tonumber(o.moveType) or tonumber(move.type) or 0
        local name = moveName(require, move)
        local m = 1
        if power <= 0 then return 1 end
        if aa == "TECHNICIAN" and power <= 60 then m = m * 1.5 end
        if aa == "STRONG_JAW" and flagged("bite", name) then m = m * 1.5 end
        if aa == "IRON_FIST" and flagged("punch", name) then m = m * 1.2 end
        if aa == "TOUGH_CLAWS" and contact(move) then m = m * 1.3 end
        if aa == "RECKLESS" and flagged("recoil", name) then m = m * 1.2 end
        if aa == "SAND_FORCE" and weather(ad) == "SAND"
            and (mtype == ID.ROCK or mtype == ID.GROUND or mtype == ID.STEEL) then m = m * 1.3 end
        if aa == "RIVALRY" then
          local ga, gd = gender(attacker), gender(defender)
          if ga and gd then m = m * (ga == gd and 1.25 or 0.75) end
        end
        if boosterOn(ad, aa, attacker) then
          local best = boostedStat(attacker)
          local phys = okT and Types.isPhysical(mtype)
          if (phys and best == "attack") or (not phys and best == "spAtk") then m = m * 1.3 end
        end
        if da == "HEATPROOF" and mtype == ID.FIRE then m = m * 0.5 end
        if da == "DRY_SKIN" and mtype == ID.FIRE then m = m * 1.25 end
        return m
      end)
      if ok and mult and mult ~= 1 then
        local copy = {}
        for k, v in pairs(o) do copy[k] = v end
        copy.power = math.max(1, math.floor((tonumber(o.power) or tonumber(move.power) or 0) * mult))
        return base(attacker, defender, move, copy, ...)
      end
      return base(attacker, defender, move, o, ...)
    end
  end

  -- Super Luck: one critical-hit stage more, on top of a high-ratio move's
  local okRu, Rules = pcall(require, "src.core.game3.battle.rules")
  if okRu and type(Rules.crit) == "table" and type(Rules.crit.stage) == "function" and not Rules.crit.__ndxLuck then
    Rules.crit.__ndxLuck = true
    local stage = Rules.crit.stage
    Rules.crit.stage = function(attacker, ...)
      local s = stage(attacker, ...)
      if RealAbilities._on and type(attacker) == "table" and tonumber(s) and s < 4
          and abilityOf(adapter(), attacker) == "SUPER_LUCK" then return s + 1 end
      return s
    end
  end

  -- switch-in
  if need.switchIn and not Ab.__nationalDexSwitchIn then
    Ab.__nationalDexSwitchIn = true
    local switchIn = Ab.switchIn
    Ab.switchIn = function(ad, b, ...)
      local r = switchIn(ad, b, ...)
      if r or not RealAbilities._on or not b or ad:isFainted(b) then return r end
      local ok, acted = safe(function()
        local ab = abilityOf(ad, b)
        local st = ad._st
        local W = weatherRules()
        local kind = st and (W and W.kind and W.kind(st.weather) or st.weather)
        if ab == "SNOW_WARNING" and st and kind ~= "HAIL" then
          st.weather, st.weatherTurns = "HAIL", 0
          st.__ndxSnow = true                         -- snow (src/move_field.lua): no chip, Ice's Defense
          ad:sayText("STRINGID_STARTEDHAIL", {})
          pcall(ad.playAnim, ad, "general", "HAIL_CONTINUES", nil, nil)
          return true
        elseif ab == "FRISK" and not b.expFrisked then
          -- every foe's item (both in a double battle); with no foe there yet, still to come
          local found, foes = false, foesOf(ad, b)
          b.expFrisked = #foes > 0
          for _, foe in ipairs(foes) do
            local item = foe.mon and tonumber(foe.mon.item or foe.mon.heldItem) or 0
            if item > 0 and okI and ItemsData.displayName then
              ad:say(wrap26(prefixed(ad, b) .. " frisked " .. prefixed(ad, foe) .. " and found its "
                .. tostring(ItemsData.displayName(item)) .. "!"))
              found = true
            end
          end
          if found then return true end
        elseif ab == "ANTICIPATION" and not b.expAnticipated then
          local foes = foesOf(ad, b)
          b.expAnticipated = #foes > 0
          -- a move of any foe's: super effective, or a one-hit knock-out move
          local okM, Moves = pcall(require, "src.core.game3.battle.moves")
          local okF, EffectIds = pcall(require, "src.core.game3.battle.effect_ids")
          for _, foe in ipairs(foes) do
            for _, mv in ipairs(foe.mon and foe.mon.moves or {}) do
              local num = type(mv) == "table" and tonumber(mv.id or mv.move) or tonumber(mv)
              local okG, def = false, nil
              if okM then okG, def = pcall(Moves.get, num) end        -- (`a and pcall()` keeps one value)
              if okG and type(def) == "table" and (tonumber(def.power) or 0) > 0 and okT
                  and (Types.effectiveness(def.type, b.type1, b.type2) > 1
                    or (okF and EffectIds.OHKO ~= nil and tonumber(def.effect) == EffectIds.OHKO)) then
                ad:say(prefixed(ad, b) .. " shuddered!")
                return true
              end
            end
          end
        end
        return false
      end)
      if ok then return acted or r end
      return r
    end
  end

  -- end of turn
  if need.endTurn and not Ab.__nationalDexEndTurn then
    Ab.__nationalDexEndTurn = true
    local endTurn = Ab.endTurn
    Ab.endTurn = function(ad, b, ...)
      local r = endTurn(ad, b, ...)
      if r or not RealAbilities._on or not b or ad:hp(b) <= 0 then return r end
      local ok, acted = safe(function()
        local ab, w = abilityOf(ad, b), weather(ad)
        local maxHp, hp = ad:maxHp(b), ad:hp(b)
        if ab == "ICE_BODY" and w == "HAIL" and hp < maxHp then
          ad:heal(b, math.max(1, math.floor(maxHp / 16)))
          ad:sayText("STRINGID_PKMNSXRESTOREDHPALITTLE2", { atk = b, atkAbility = idOf.ICE_BODY })
          return true
        elseif ab == "DRY_SKIN" and w == "RAIN" and hp < maxHp then
          ad:heal(b, math.max(1, math.floor(maxHp / 8)))
          ad:sayText("STRINGID_PKMNSXRESTOREDHPALITTLE2", { atk = b, atkAbility = idOf.DRY_SKIN })
          return true
        elseif ab == "DRY_SKIN" and w == "SUN" then
          ad:applyHpLoss(b, math.max(1, math.floor(maxHp / 8)))
          ad:say(prefixed(ad, b) .. " was hurt by its\nDRY SKIN!")
          return true
        elseif ab == "HYDRATION" and w == "RAIN" and ad:status(b) then
          ad:clearStatus(b)
          if okState and State.partyMon then
            local pm = State.partyMon(b)
            if pm then pm.status = nil end
          end
          ad:say(prefixed(ad, b) .. "'s HYDRATION\ncured its status problem!")
          return true
        end
        return false
      end)
      if ok then return acted or r end
      return r
    end
  end

  -- switch-out
  if need.switchOut and not Ab.__nationalDexSwitchOut then
    Ab.__nationalDexSwitchOut = true
    local switchOut = Ab.switchOut
    Ab.switchOut = function(ad, b, ...)
      local r = switchOut(ad, b, ...)
      if RealAbilities._on and b then
        safe(function()
          if abilityOf(ad, b) == "REGENERATOR" and ad:hp(b) > 0 and ad:hp(b) < ad:maxHp(b) then
            local mon = b.mon
            local amt = math.floor(ad:maxHp(b) / 3)
            mon.hp = math.min(ad:maxHp(b), ad:hp(b) + amt)
            if okState and State.partyMon then
              local pm = State.partyMon(b)
              if pm and pm ~= mon then pm.hp = mon.hp end
            end
          end
        end)
      end
      return r
    end
  end

  -- Storm Drain draws a one-target Water move to itself in a double battle (from a foe or its
  -- partner), as the cart's Lightning Rod does Electric ones; the absorb below then takes it.
  -- Follow Me goes first; Snipe Shot, Mold Breaker, Stalwart and Propeller Tail are not drawn.
  local okE, Engine = pcall(require, "src.core.game3.battle.engine")
  if need.absorb and okE and type(Engine.resolveTarget) == "function" and not Engine.__nationalDexStormDrain then
    Engine.__nationalDexStormDrain = true
    local resolveTarget = Engine.resolveTarget
    local NOT_DRAWN = set{ "MOLD_BREAKER", "TURBOBLAZE", "TERAVOLT", "STALWART", "PROPELLER_TAIL" }
    Engine.resolveTarget = function(st, ad, attacker, moveId, chosenId, info, ...)
      local rid = resolveTarget(st, ad, attacker, moveId, chosenId, info, ...)
      if not (RealAbilities._on and st and st.double and ad and attacker and tonumber(rid)) then return rid end
      local ok, drawn = safe(function()
        local okM, Moves = pcall(require, "src.core.game3.battle.moves")
        local okS, State = pcall(require, "src.core.game3.battle.state")
        local mv = okM and Moves.get(moveId)
        if not (okS and type(mv) == "table" and (tonumber(mv.target) or 0) == 0
            and tonumber(mv.type) == ID.WATER) then return nil end
        if NOT_DRAWN[abilityOf(ad, attacker) or ""] or moveName(require, mv) == "SNIPE_SHOT" then return nil end
        if Engine.followMeId and Engine.followMeId(st, ad, attacker) ~= nil then return nil end
        local aid = State.idOf(attacker)
        if abilityOf(ad, State.battler(st, rid)) == "STORM_DRAIN" then return nil end
        local best, bestNum = nil, 99
        for id = 0, 3 do
          local b = id ~= aid and id ~= rid and State.isPresent(st, id) and State.battler(st, id)
          if b and (tonumber(b.mon and b.mon.hp) or 0) > 0 and abilityOf(ad, b) == "STORM_DRAIN" then
            local n = Engine.turnOrderNum and tonumber(Engine.turnOrderNum(st, id)) or id
            if n < bestNum then best, bestNum = id, n end
          end
        end
        return best
      end)
      if ok and drawn ~= nil then return drawn end
      return rid
    end
  end

  -- absorbing a move's type
  if need.absorb and not Ab.__nationalDexAbsorb then
    Ab.__nationalDexAbsorb = true
    local absorb = Ab.absorb
    Ab.absorb = function(M, ...)
      local r = absorb(M, ...)
      if r or not RealAbilities._on or type(M) ~= "table" then return r end
      local ad, user, target = M.adapter, M.user, M.target
      if not (ad and target and target ~= user) or M.nationalDexAbsorbChecked then return r end
      M.nationalDexAbsorbChecked = true
      local ok, acted = safe(function()
        local ab = abilityOf(ad, target)
        local mt = tonumber(M.moveType or (M.move and M.move.type)) or 0
        local name = moveName(require, M.move)
        local stat
        if ab == "SAP_SIPPER" and mt == ID.GRASS then stat = "attack"
        elseif ab == "MOTOR_DRIVE" and mt == ID.ELECTRIC then stat = "speed"
        elseif ab == "STORM_DRAIN" and mt == ID.WATER then stat = "spAtk"
        elseif ab == "DRY_SKIN" and mt == ID.WATER then stat = "heal"
        elseif ab == "BULLETPROOF" and flagged("bullet", name) then stat = "block"
        end
        if not stat then return false end
        if M.attackString then M:attackString() end
        M.absorbed, M.noEffect = true, true
        if M.anim then M.anim.missed = true end
        if stat == "heal" then
          if ad:hp(target) < ad:maxHp(target) then
            ad:heal(target, math.max(1, math.floor(ad:maxHp(target) / 4)))
            ad:sayText("STRINGID_PKMNRESTOREDHPUSING", { def = target, defAbility = idOf.DRY_SKIN })
          else
            ad:sayText("STRINGID_PKMNSXMADEYUSELESS", { def = target, defAbility = idOf.DRY_SKIN, currentMove = M.moveName })
          end
        elseif stat == "block" then
          ad:say("It doesn't affect\n" .. prefixed(ad, target) .. "...")
        else
          local res = raise(ad, target, stat, 1, {})
          if res ~= "worked" then
            ad:sayText("STRINGID_PKMNSXMADEYUSELESS", { def = target, defAbility = idOf[ab], currentMove = M.moveName })
          end
        end
        return true
      end)
      if ok then return acted or r end
      return r
    end
  end

  -- after a hit lands
  if need.onDamage and not Ab.__nationalDexOnDamage then
    Ab.__nationalDexOnDamage = true
    local onDamage = Ab.onDamage
    -- (src/abilities_more.lua asks it too, between the hits of a multi-hit move)
    function RealAbilities.reactToHit(M)
      local ad, user, target = M.adapter, M.user, M.target
      if not (ad and user and target) or target == user or M.noEffect or not M.targetDamaged then return false end
      -- (the last of several hits has had its turn already: src/abilities_more.lua betweenHits)
      if M.__ndxReacted ~= nil and M.__ndxReacted == M.hitsLanded then return false end
      local ok, acted = safe(function()
        local ta, ua = abilityOf(ad, target), abilityOf(ad, user)
        local mt = tonumber(M.moveType or (M.move and M.move.type)) or 0
        local touched = contact(M.move)
        local targetDown = ad:hp(target) <= 0
        local did = false
        -- the target's ability
        if ta == "IRON_BARBS" and touched and ad:hp(user) > 0 then
          ad:applyHpLoss(user, math.max(1, math.floor(ad:maxHp(user) / 8)))
          ad:sayText("STRINGID_PKMNHURTSWITH", { def = target, defAbility = idOf.IRON_BARBS, atk = user })
          if M.tryFaintUser then M:tryFaintUser() end
          did = true
        elseif ta == "AFTERMATH" and touched and targetDown and ad:hp(user) > 0 then
          -- Damp on any standing Pokemon stops it
          local damp
          for _, x in ipairs(ad:activeBattlers() or {}) do
            if ad:hp(x) > 0 and abilityOf(ad, x) == "DAMP" then damp = damp or x end
          end
          if damp then
            ad:say(wrap26(prefixed(ad, damp) .. "'s DAMP prevents the AFTERMATH!"))
          else
            ad:applyHpLoss(user, math.max(1, math.floor(ad:maxHp(user) / 4)))
            ad:say(prefixed(ad, user) .. " was hurt by\nthe AFTERMATH!")
            if M.tryFaintUser then M:tryFaintUser() end
          end
          did = true
        elseif not targetDown then
          if ta == "JUSTIFIED" and mt == ID.DARK then did = raise(ad, target, "attack", 1) == "worked"
          elseif ta == "RATTLED" and (mt == ID.BUG or mt == ID.GHOST or mt == ID.DARK) then
            did = raise(ad, target, "speed", 1) == "worked"
          elseif ta == "STAMINA" then did = raise(ad, target, "defense", 1) == "worked"
          elseif ta == "WEAK_ARMOR" and okT and Types.isPhysical(mt) then
            raise(ad, target, "defense", -1, { user = true, certain = true })
            did = raise(ad, target, "speed", 2) == "worked"
          end
        end
        -- the user's ability
        if ua == "POISON_TOUCH" and touched and not targetDown and not ad:status(target)
            and not RealAbilities.sparedAdded(ad, target) and ad:roll(1, 100) <= 30 then
          did = Ab.applyStatus(ad, user, target, "PSN", false, M) or did
        elseif (ua == "MOXIE" or ua == "BEAST_BOOST" or ua == "EELEVATE") and targetDown and ad:hp(user) > 0 then
          local stat = ua == "MOXIE" and "attack" or bestStat(user)
          did = raise(ad, user, stat, 1) == "worked" or did
        elseif ua == "BATTLE_BOND" and targetDown and ad:hp(user) > 0 then
          -- Ash-Greninja for the rest of the battle (src/forms/battle_gen3.lua, through its hub).
          -- As in the games it comes from, not when the knock-out ends the battle: only while
          -- the other side still has a Pokemon that can fight (never in a wild battle).
          local stB = ad._st or ad.st
          local theirs = type(stB) == "table" and (target.side == "enemy" and stB.foeParty or stB.playerParty) or nil
          local goesOn = false
          for i, m in ipairs(type(theirs) == "table" and theirs or {}) do
            if i ~= target.partyIndex and type(m) == "table" and not m.isEgg and (tonumber(m.hp) or 0) > 0 then goesOn = true end
          end
          local okEng, Eng = pcall(require, "src.core.game3.battle.engine")
          local FB = okEng and type(Eng) == "table" and rawget(Eng, "__ndxFormsBattle") or nil
          local slot, rule = nil, nil
          if goesOn and FB and FB.fits then slot, rule = FB.fits(user, "GRENINJA_ASH") end
          if slot and FB.show then
            local text = ("%s became Ash-Greninja!"):format(prefixed(ad, user))
            did = FB.show(ad, user, slot, text, { scope = "battle", keepAbility = true }) == true or did
          end
        end
        return did
      end)
      return ok and acted or false
    end
    Ab.onDamage = function(M, ...)
      local r = onDamage(M, ...)
      if not RealAbilities._on or type(M) ~= "table" then return r end
      return RealAbilities.reactToHit(M) or r
    end
  end

  -- stat changes
  if need.stat and not Secondary.__nationalDexAbilities then
    Secondary.__nationalDexAbilities = true
    local changeStat = Secondary.changeStat
    local busy = false
    Secondary.changeStat = function(ad, battler, stat, delta, flags, ...)
      flags = flags or {}
      if not RealAbilities._on or busy or not battler then return changeStat(ad, battler, stat, delta, flags, ...) end
      local ab = abilityOf(ad, battler)
      -- a foe's drop, a 100% added one (the cart's "certain") included; not the user's own
      if delta < 0 and not flags.user then
        -- Flower Veil: a Grass-type holder or partner of the holder
        local holder, key = battler, ab
        local blocks = (ab == "BIG_PECKS" and stat == "defense")
          or (ab == "FLOWER_VEIL" and hasType(battler, ID.GRASS))
        if not blocks and hasType(battler, ID.GRASS) then
          local p = partnerOf(ad, battler)
          if abilityOf(ad, p) == "FLOWER_VEIL" then blocks, holder, key = true, p, "FLOWER_VEIL" end
        end
        if blocks then
          if flags.allowPtr then
            ad:sayText("STRINGID_PKMNSXPREVENTSYLOSS", {
              scrActive = holder, scrActiveAbility = idOf[key], buff1 = Secondary.statName(stat),
            })
          end
          return "blocked"
        end
      end
      local res = changeStat(ad, battler, stat, delta, flags, ...)
      -- a foe's drop, not the partner's (RealAbilities.moverOf: whose move this is)
      local mover = RealAbilities.moverOf and RealAbilities.moverOf()
      if res == "worked" and delta < 0 and not flags.user and (ab == "DEFIANT" or ab == "COMPETITIVE")
          and not (type(mover) == "table" and mover.side == battler.side) then
        busy = true
        safe(changeStat, ad, battler, ab == "DEFIANT" and "attack" or "spAtk", 2, {})
        busy = false
      end
      return res
    end
  end

  -- status moves
  if need.status and not Status.__nationalDexAbilities then
    Status.__nationalDexAbilities = true
    local function guarded(ad, target, status)
      local ab = abilityOf(ad, target)
      if ab == "LEAF_GUARD" and weather(ad) == "SUN" then return ab end
      -- Sweet Veil and Flower Veil cover the holder and its partner
      local pab = abilityOf(ad, partnerOf(ad, target))
      if status == "SLP" and (ab == "SWEET_VEIL" or pab == "SWEET_VEIL") then return "SWEET_VEIL" end
      if hasType(target, ID.GRASS) and (ab == "FLOWER_VEIL" or pab == "FLOWER_VEIL") then return "FLOWER_VEIL" end
      return nil
    end
    -- for src/abilities_more.lua's guard (the adapter's canApplyStatus, the abilities that pass
    -- on a status, Yawn)
    RealAbilities.guarded = function(ad, target, status)
      if not RealAbilities._on then return nil end
      local ok, ab = pcall(guarded, ad, target, status)
      return ok and ab or nil
    end
    local function say(ad, target, ab)
      ad:say(prefixed(ad, target) .. " is protected\nby " .. tostring(byKey[ab] and byKey[ab].name or ab) .. "!")
    end
    local sleepCheck = Status.cantMakeAsleep
    Status.cantMakeAsleep = function(ctx, target, ...)
      if RealAbilities._on and ctx and ctx.adapter and target then
        local ab = guarded(ctx.adapter, target, "SLP")
        if ab then say(ctx.adapter, target, ab) return true end
      end
      return sleepCheck(ctx, target, ...)
    end
    -- burn / poison / toxic / paralysis moves: the effect registry holds the Status functions
    -- themselves (captured at load), so the guard sits on Effects.run, which every status move
    -- goes through
    local okE, Effects = pcall(require, "src.core.game3.battle.effects")
    local BY_EFFECT = { EXP_BURN_EFFECT = "BRN", EXP_POISON_EFFECT = "PSN", EXP_TOXIC_EFFECT = "TOX",
                        EXP_PARALYZE_EFFECT = "PAR" }
    if okE and type(Effects) == "table" and type(Effects.run) == "function" and not Effects.__nationalDexAbilities then
      Effects.__nationalDexAbilities = true
      local run = Effects.run
      Effects.run = function(id, ad, user, target, ...)
        local status = BY_EFFECT[id]
        if status and RealAbilities._on and ad and target and target ~= user then
          local okG, ab = pcall(guarded, ad, target, status)
          if okG and ab then
            if ad:status(target) == nil then say(ad, target, ab) return true end
          end
        end
        return run(id, ad, user, target, ...)
      end
    end
  end

  RealAbilities._on = true
  local n = 0
  for _ in pairs(byKey) do n = n + 1 end
  if log then log:info("real abilities: %d installed, on %d species and forms", n, count) end
  return true
end

RealAbilities.QUIET = QUIET
return RealAbilities
