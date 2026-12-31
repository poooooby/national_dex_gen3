-- Mega Evolution, Primal Reversion, Z-Moves, Ultra Burst and Terastallization: the rules, with no
-- engine in sight (Gen 3 and Gen 1/2 both load this file and hand it a host).
--
-- data = data/gimmicks.lua. Every move number in it is a National Dex number; the host turns a
-- game's move into one (host.moveNational). host:
--   formId(mon)            -> the species / form id the battler is now ("CHARIZARD", "ZYGARDE_COMPLETE")
--   baseId(id)             -> that id's base species id ("FLOETTE" for "FLOETTE_ETERNAL")
--   heldId(mon)            -> the held item's id ("VENUSAURITE") or nil
--   knows(mon, national)   -> whether the Pokemon knows that move
--   gender(mon)            -> "M" / "F" / nil
--   moveNational(move)     -> a game move's National number
-- The battle side of things (whose turn, which side, a link battle, the key item in the Bag) is
-- the caller's, handed in as ctx to Core.ready.
local Core = {}

Core.KINDS = { "mega", "z", "ultra", "tera" }
-- the key item each needs in the Bag (Ultra Burst is a Z-Power: the Z-Ring)
Core.KEY = { mega = "MEGA_RING", z = "Z_RING", ultra = "Z_RING", tera = "TERA_ORB" }
-- the Gym Badges that bring each key item (handed over at the next step, as the Charms)
Core.KEY_BADGES = { MEGA_RING = 2, Z_RING = 4, TERA_ORB = 6 }
-- the option that turns each on (main.lua's options; all on by default)
Core.OPTION = { mega = "megas", z = "z_moves", ultra = "z_moves", tera = "terastal", primal = "megas" }

-- (a row's one-or-many as a list; the empty one shared: the move menu asks every frame)
local NONE = {}
local function list(v)
  if type(v) == "table" then return v end
  return v and { v } or NONE
end

local function contains(t, v)
  for _, x in ipairs(t) do if x == v then return true end end
  return false
end

function Core.new(data, host)
  local c = { data = data, host = host or {}, items = {}, megas = {}, primals = {}, zmoves = {},
              crystals = {}, ultraFrom = {} }
  for _, it in ipairs(data.items or {}) do
    c.items[it.id] = it
    if it.kind == "zCrystal" then c.crystals[it.id] = it end
  end
  for _, m in ipairs(data.megas or {}) do
    c.megas[m.base] = c.megas[m.base] or {}
    table.insert(c.megas[m.base], m)
  end
  for _, p in ipairs(data.primals or {}) do c.primals[p.base] = p end
  for _, z in ipairs(data.zmoves or {}) do c.zmoves[z.num] = z end
  if data.ultra then for _, f in ipairs(data.ultra.from or {}) do c.ultraFrom[f] = true end end
  return setmetatable(c, { __index = Core })
end

-- ------------------------------------------------------------------ who can

local function ids(c, mon)
  local h = c.host
  local id = h.formId and h.formId(mon)
  if not id then return nil end
  return id, (h.baseId and h.baseId(id)) or id
end

local function held(c, mon)
  return c.host.heldId and c.host.heldId(mon) or nil
end

-- the Mega Evolution this Pokemon can make now (a row of data.megas), or nil
function Core:mega(mon)
  local id, base = ids(self, mon)
  local rows = id and self.megas[base]
  if not rows then return nil end
  local item = held(self, mon)
  for _, m in ipairs(rows) do
    local ok
    if m.move then
      -- Mega Rayquaza: Dragon Ascent, and no Z-Crystal held
      ok = self.host.knows and self.host.knows(mon, m.move) and not (item and self.crystals[item])
    else
      ok = item == m.stone
    end
    if ok and m.needForm then ok = id == m.needForm
    elseif ok then
      -- the base species itself (a regional form or another forme has no Mega), unless a row
      -- names the formes it is not for
      local nots = list(m.notForm)
      ok = (id == base or (#nots > 0 and not contains(nots, id))) and not contains(nots, id)
    end
    if ok and m.gender then ok = self.host.gender and self.host.gender(mon) == m.gender end
    if ok then return m end
  end
  return nil
end

-- the Primal Reversion this Pokemon makes on coming in (a row of data.primals), or nil
function Core:primal(mon)
  local id, base = ids(self, mon)
  local p = id and self.primals[base]
  if p and id == base and held(self, mon) == p.orb then return p end
  return nil
end

-- Ultra Burst: Dusk Mane / Dawn Wings Necrozma holding Ultranecrozium Z
function Core:ultra(mon)
  local u = self.data.ultra
  local id = ids(self, mon)
  if u and id and self.ultraFrom[id] and held(self, mon) == u.item then return u end
  return nil
end

-- The Z-Move a move becomes in this Pokemon's hands, or nil. info = the base move's
-- { type = "FIRE", category = "physical" | "special" | "status", power = n }. Returns
--   { num, id, name, type, category, power, crystal, status = data.zstatus row | nil, signature }
-- A status move stays itself (status = its Z-effect); a damaging one becomes its type's Z-Move
-- (power from data.zpower by the move), or the Pokemon's own one for a signature crystal.
function Core:zMove(mon, move, info)
  local item = held(self, mon)
  local crystal = item and self.crystals[item]
  if not (crystal and info) then return nil end
  local national = self.host.moveNational and self.host.moveNational(move)
  if not national then return nil end
  if crystal.move then
    local id = ids(self, mon)
    if national ~= crystal.move or not contains(crystal.users or {}, id) then return nil end
    local z = self.zmoves[crystal.zmove]
    if not z then return nil end
    return { num = z.num, id = z.id, name = z.name, type = z.type, category = z.category, power = z.power,
             crystal = crystal.id, signature = true }
  end
  if crystal.type ~= info.type then return nil end
  if info.category == "status" then
    local zs = self.data.zstatus and self.data.zstatus[national]
    return { num = national, type = info.type, category = "status", power = 0, crystal = crystal.id,
             status = zs or {} }
  end
  local z = self.zmoves[crystal.zmove]
  if not z then return nil end
  return { num = z.num, id = z.id, name = z.name, type = z.type, category = info.category,
           power = Core.zPower(self.data, national, info.power), crystal = crystal.id }
end

-- a damaging move's Z-Move power: the move's own (Showdown's zMove.basePower, data.zpower), else
-- the table by base power
function Core.zPower(data, national, power)
  local own = data.zpower and data.zpower[national]
  if own then return own end
  power = tonumber(power) or 0
  if power <= 55 then return 100 elseif power <= 65 then return 120 elseif power <= 75 then return 140
  elseif power <= 85 then return 160 elseif power <= 95 then return 175 elseif power <= 100 then return 180
  elseif power <= 110 then return 185 elseif power <= 125 then return 190 elseif power <= 130 then return 195 end
  return 200
end

-- ------------------------------------------------------------------ Terastallization

-- The Pokemon's Tera Type: the one 50 Tera Shards gave it (saved), the one its species always has
-- (Ogerpon's masks, Terapagos), else one of its own types picked by a number fixed for this
-- Pokemon (Gen 3's personality, Gen 1/2's DVs): nothing is written until a shard changes it.
function Core:teraType(mon, ownTypes, seed, saved)
  if saved then return saved end
  local id, base = ids(self, mon)
  local t = self.data.tera
  local forced = t and t.forced and ((id and t.forced[id]) or (base and t.forced[base]))
  if forced then return forced end
  ownTypes = ownTypes or {}
  local n = #ownTypes
  if n == 0 then return "NORMAL" end
  if n == 1 or ownTypes[1] == ownTypes[2] then return ownTypes[1] end
  return ownTypes[(math.floor(tonumber(seed) or 0) % n) + 1]
end

-- whether a Pokemon's Tera Type is its species' own and never changes (Ogerpon's masks, Terapagos):
-- no shard and no trainer's plan picks another
function Core:teraFixed(mon)
  local id, base = ids(self, mon)
  local t = self.data.tera
  return (t and t.forced and ((id and t.forced[id]) or (base and t.forced[base]))) and true or false
end

-- A Tera Shard of type t used on a Pokemon, with `have` of them in the Bag (the one used included):
-- -> true and the new Tera Type (the caller writes it to mon.extra.national_dex_gen3.teraType and
-- takes the rest of the shards), or false and why: "egg", "forced" (Ogerpon, Terapagos: theirs
-- never changes), "few" (fewer than data.tera.shardsNeeded), "same" (already that type).
-- current: its Tera Type now (Core:teraType's answer).
function Core:useShard(mon, t, have, current)
  if type(mon) ~= "table" or mon.isEgg == true then return false, "egg" end
  local id, base = ids(self, mon)
  local tera = self.data.tera or {}
  if tera.forced and ((id and tera.forced[id]) or (base and tera.forced[base])) then return false, "forced" end
  if (tonumber(have) or 0) < (tera.shardsNeeded or 50) then return false, "few" end
  if current == t then return false, "same" end
  return true, t
end
Core.SHARD_LINES = {
  egg = "It won't have any\neffect.",
  forced = "It won't have any\neffect.",
  few = "It takes %d TERA\nSHARDS of a type to\nchange a TERA TYPE.",
  same = "It won't have any\neffect.",
  done = "%s's TERA TYPE\nis now %s!",
}

-- the form a Pokemon takes when it Terastallizes (Ogerpon's masks, Terapagos), or nil
function Core:teraForm(mon)
  local id, base = ids(self, mon)
  local f = self.data.tera and self.data.tera.forms
  return f and id and (f[id] or (id == base and f[base])) or nil
end

-- STAB for a move of moveType. s = { types = the Pokemon's own types, tera = its Tera Type when
-- Terastallized (nil if not), adaptability = bool, stellarFresh = this type's Stellar boost is
-- unspent (Terapagos: always) }. Scarlet / Violet (Showdown's numbers):
--   own type, not Terastallized: 1.5 (Adaptability 2)
--   Tera Type: 1.5 if new, 2 if also an own type (Adaptability 2 / 2.25)
--   an own type that is not the Tera Type: 1.5
--   Stellar: an own type 2 once a type (then 1.5), any other type 4915/4096 once a type
function Core.stab(moveType, s)
  local own = contains(s.types or {}, moveType)
  local tera = s.tera
  if not tera then
    if own then return s.adaptability and 2 or 1.5 end
    return 1
  end
  if tera == "STELLAR" then
    if s.stellarFresh then return own and 2 or 4915 / 4096 end
    return own and 1.5 or 1
  end
  if moveType == tera then
    if own then return s.adaptability and 2.25 or 2 end
    return s.adaptability and 2 or 1.5
  end
  return own and 1.5 or 1
end

-- A Terastallized Pokemon's moves of its Tera Type hit at 60 power at least (not priority moves,
-- not multi-hit ones, not those whose power is worked out in battle)
function Core.teraPower(power, moveType, tera, opts)
  power = tonumber(power) or 0
  opts = opts or {}
  if tera and tera ~= "STELLAR" and moveType == tera and power > 1 and power < 60
      and (opts.priority or 0) <= 0 and not opts.multihit and not opts.variable then
    return 60
  end
  return power
end

-- Tera Blast once Terastallized: the Tera Type, physical when Attack (with its stages) beats Sp.
-- Atk; Stellar's is 100 power and lowers the user's Attack and Sp. Atk
function Core.teraBlast(tera, attack, spAttack)
  if not tera then return nil end
  local r = { type = tera == "STELLAR" and "NORMAL" or tera,
              category = (tonumber(attack) or 0) > (tonumber(spAttack) or 0) and "physical" or "special" }
  if tera == "STELLAR" then r.power = 100; r.selfDrop = true; r.stellar = true end
  return r
end

-- ------------------------------------------------------------------ once a battle

-- a fresh record of what has been used: uses[side][kind] = true; uses.turn[key] = turn; where uses go by
-- place, uses.places[place][kind] and uses.users[user][kind]
function Core.newUses()
  return { [0] = {}, [1] = {}, turn = {}, places = {}, users = setmetatable({}, { __mode = "k" }) }
end

-- Whether a Pokemon that has changed ("mega" | "ultra" | "primal" | "tera") may still use `kind`: nothing
-- after a Mega Evolution or Terastallization; after Ultra Burst its own Z-Move; after a Primal Reversion,
-- which its trainer doesn't choose, a Z-Move or Dynamax.
function Core.after(changed, kind)
  if changed == nil then return true end
  if changed == "ultra" then return kind == "z" end
  return changed == "primal" and (kind == "z" or kind == "dynamax")
end

-- Whether a battler can do `kind` now. ctx = { side = 0 | 1, player = bool (the player's own
-- Pokemon), link = bool, hasKey = function(itemId) -> bool, option = function(key) -> bool,
-- key = a stable key for this battler, turn = the turn number, trainers = bool (WoobleSpawns'
-- trainers, through the API, may), place, user = its place on the field and the Pokemon itself: with a
-- place, each kind is once a place and once a Pokemon (a switch gives neither another), not once a side }.
-- Returns ok, why.
function Core.ready(uses, kind, ctx)
  ctx = ctx or {}
  if ctx.link then return false, "link" end
  if not (ctx.player or ctx.trainers) then return false, "player" end
  if ctx.option and not ctx.option(Core.OPTION[kind]) then return false, "off" end
  if ctx.player and ctx.hasKey and not ctx.hasKey(Core.KEY[kind]) then return false, "key" end
  if ctx.place ~= nil then
    local place, user = uses.places[ctx.place], ctx.user ~= nil and uses.users[ctx.user]
    if place and place[kind] or user and user[kind] then return false, "used" end
  else
    local side = uses[ctx.side or 0]
    if side and side[kind] then return false, "used" end
  end
  if ctx.key ~= nil and ctx.turn ~= nil and uses.turn[ctx.key] == ctx.turn then return false, "turn" end
  return true
end

local function note(list, key, kind)
  if key == nil then return end
  list[key] = list[key] or {}
  list[key][kind] = true
end
function Core.use(uses, kind, ctx)
  local side = uses[ctx.side or 0]
  if ctx.place ~= nil then
    note(uses.places, ctx.place, kind)
    note(uses.users, ctx.user, kind)
  elseif side then side[kind] = true end
  if ctx.key ~= nil and ctx.turn ~= nil then uses.turn[ctx.key] = ctx.turn end
end

return Core
