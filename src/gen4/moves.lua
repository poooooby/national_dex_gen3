-- The newer moves on HeartGold / SoulSilver, through the engine's registry
-- (mod.content.moves:register). index is the move's National number: it is what a save holds, and it
-- never changes. What a move does is src/gen4/move_effects.lua's; how it looks is a move of the
-- cartridge's, its `base`.
local Moves = {}

Moves.CART_LAST = 467
local RECORDS = "a/0/1/1"
local TEXT_WIDTH, TEXT_ROWS = 120, 5 -- the box of the Summary and of the battle's move page

-- by PokeAPI's word for whom a move is aimed at
local RANGE = { ["selected-pokemon"] = 0, ["specific-move"] = 1, ["random-opponent"] = 2, ["all-opponents"] = 4,
  ["all-other-pokemon"] = 8, user = 16, ["fainting-pokemon"] = 16, ["users-field"] = 32, ["user-and-allies"] = 32,
  ["all-allies"] = 32, ["entire-field"] = 64, ["all-pokemon"] = 64, ["opponents-field"] = 128, ally = 256,
  ["user-or-ally"] = 512, ["selected-pokemon-me-first"] = 1024 }
local FLAGS = { contact = 1, protect = 2, reflectable = 4, snatch = 8, mirror = 16 }
local CLASS = { physical = 0, special = 1, status = 2 }
-- what the National table can't say about these
local AIMED = { POLLEN_PUFF = 0, DECORATE = 0 }

-- Whose animation, for the moves src/anims.lua has no closer one for
local LOOKS = { TELEKINESIS = 93, AFTER_YOU = 270, QUASH = 259, DUAL_CHOP = 337, HEART_STAMP = 60, PSYSTRIKE = 94,
  ORIGIN_PULSE = 56, PRECIPICE_BLADES = 89, SPOTLIGHT = 266, TOXIC_THREAD = 81, INSTRUCT = 270, CHILLING_WATER = 55,
  SKY_DROP = 19, ALLY_SWITCH = 270 }
-- Scripts that leave the picture away, small or changed, or are told over two turns
local UNFIT = {}
for _, n in ipairs({ 13, 18, 19, 46, 76, 90, 91, 100, 107, 117, 120, 130, 143, 144, 153, 160, 164, 166, 226, 291, 340 }) do
  UNFIT[n] = true
end
local TWO_TURNS = { [151] = 76, [155] = 19, [75] = 143, [272] = 467 }
-- by type: physical, special, status
local PLAIN = { NORMAL = { 33, 129, 14 }, FIGHTING = { 2, 280, 339 }, FLYING = { 17, 314, 297 }, POISON = { 305, 124, 92 },
  GROUND = { 89, 341, 28 }, ROCK = { 317, 246, 201 }, BUG = { 141, 318, 81 }, GHOST = { 325, 247, 109 },
  STEEL = { 232, 319, 334 }, FIRE = { 7, 53, 261 }, WATER = { 127, 55, 240 }, GRASS = { 348, 202, 312 },
  ELECTRIC = { 9, 85, 268 }, PSYCHIC = { 93, 94, 347 }, ICE = { 8, 58, 54 }, DRAGON = { 337, 225, 349 },
  DARK = { 44, 185, 259 }, FAIRY = { 1, 129, 186 } }

-- The cartridge move whose animation a newer one has. borrowed: src/anims.lua's choice, class: 0 physical, 1 special, 2 status.
function Moves.look(row, number, borrowed, class)
  local base = TWO_TURNS[number] or LOOKS[row.id] or borrowed
  if not base or UNFIT[base] and not TWO_TURNS[number] then base = PLAIN[row.type][class + 1] end
  return base
end

local floor = math.floor
local function u16(n) return string.char(n % 256, floor(n / 256) % 256) end

-- The 16 bytes of a move, from its base's: the contest part stays the base's.
function Moves.record(bytes, m)
  local priority = m.priority % 256
  return u16(m.effect) .. string.char(m.class, m.power, m.type, m.accuracy, m.pp, 0) .. u16(m.target)
    .. string.char(priority, m.flags) .. bytes:sub(13)
end

local function flagsOf(api, flinches)
  local n = 0
  for _, flag in ipairs(api.flags or {}) do n = n + (FLAGS[flag] or 0) end
  if api.damageClass ~= "status" and not flinches then n = n + 32 end -- King's Rock
  return n
end

-- The texts are written for Red to Emerald, with their capitals and their line ends.
local WORDS = { ATTACK = "Attack", DEFENSE = "Defense", SPEED = "Speed", TYPE = "type", REFLECT = "Reflect",
  LIGHT = "Light", SCREEN = "Screen", TERA = "Tera" }
local HYPHEN = { type = true, strike = true, ["and"] = true }
function Moves.plain(text)
  -- a word cut at the end of a line is whole again, "water-type" keeps its hyphen
  text = text:gsub("%-<NEXT>(%a+)", function(rest) return (HYPHEN[rest] and "-" or "") .. rest end):gsub("<NEXT>", " ")
  text = text:gsub("SPCL%.? ?ATK", "Sp. Atk"):gsub("SPCL%.? ?DEF", "Sp. Def"):gsub("SPCL%.?", "special"):gsub("POK[é%a]+MON", "Pokémon")
  return (text:gsub("%u%u%u+", function(word) return WORDS[word] end):gsub("'", "’"))
end

-- The Z-Moves have their numbers and names here too, for the lines and pictures of the battle; nobody learns one
-- (out.list leaves them out), and what makes one is src/gen4/gimmicks.lua's.
-- opts: cart, ids, moves (the registry), read, log, wrap(text, width) -> lines, types (name -> number,
-- the FAIRY one included once the game has it), engine (battle_rules.lua's), Effects (move_effects.lua).
-- Returns { byNumber[n] = id, on = what battle_rules.lua installs }.
function Moves.install(opts)
  local cart, read = opts.cart, opts.read
  local effects = opts.Effects(opts.engine)
  local api, look, extra = {}, {}, {}
  for _, row in ipairs(read("data/gen12/api/moves.lua")) do api[row.n] = row end
  local anims = read("data/anims.lua")
  for _, row in ipairs(read("data/moves.lua")) do
    look[row.id], extra[row.id] = row.look, type(row.extra) == "table" and row.extra or nil
  end
  for id, donor in pairs(anims and anims.looks or {}) do look[id] = donor end

  local out = { byNumber = {}, list = {} }
  local on = { entries = {}, effects = effects, sound = {}, cartSound = {}, tiring = {}, punch = {}, powder = {}, fixed = {} }
  local function register(row, z)
    local facts = api[row.n]
    if not facts then return false, "no facts" end
    local native = effects.NATIVE[row.id]
    local entry, number, f = nil, native or 0, nil
    if not native then
      entry, number, f = effects.entry(row, facts, extra[row.id])
      if not entry then return nil end
      if z and facts.damageClass ~= "status" then effects.pierces(entry) end
    end
    local kind = opts.types[row.type] and row.type or "NORMAL"
    local class = CLASS[facts.damageClass]
    local base = Moves.look(row, number, look[row.id], class)
    local text = opts.wrap(Moves.plain(row.desc or ""), TEXT_WIDTH)
    -- target and flags have no field in a record: they are in the bytes the registry starts from
    cart.edits = cart.edits or {}
    cart.edits[RECORDS] = cart.edits[RECORDS] or {}
    local range = AIMED[row.id] or RANGE[facts.target] or 0
    local power = class == 2 and 0 or math.max(1, math.min(255, z and z.power or row.power))
    cart.edits[RECORDS][row.n] = Moves.record(cart:member(RECORDS, base), { effect = number, class = class,
      power = power, type = opts.types[kind], accuracy = facts.accuracy or 0, pp = row.pp, target = range,
      priority = row.priority or 0, flags = flagsOf(facts, f and f.flinch) })
    local ok, why = opts.moves:register(row.id, { base = opts.ids:name("move", base), index = row.n,
      name = z and z.full:gsub("'", "’") or facts.name, description = table.concat(text, "\n", 1, math.min(#text, TEXT_ROWS)), type = kind,
      power = power, accuracy = facts.accuracy or 0, pp = row.pp, priority = row.priority or 0 })
    if not ok then
      cart.edits[RECORDS][row.n] = nil
      return false, why
    end
    if entry then on.entries[row.n] = entry end
    for _, flag in ipairs(facts.flags or {}) do if flag == "sound" then on.sound[row.n] = true end end
    if row.id == "GIGATON_HAMMER" or row.id == "BLOOD_MOON" then on.tiring[row.n] = true end
    if z then out.z = (out.z or 0) + 1 return true end
    out.byNumber[row.n] = row.id
    out.list[#out.list + 1] = row.n
    return true
  end
  local zmoves = {}
  for _, z in ipairs(read("data/gimmicks.lua").zmoves) do zmoves[z.num] = z end

  local refused = 0
  for _, row in ipairs(read("data/gen12/moves.lua")) do
    if row.n > Moves.CART_LAST and (not row.zmove or zmoves[row.n]) then
      local ok, done, why = pcall(register, row, zmoves[row.n])
      if not ok or done == false then
        refused = refused + 1
        if refused <= 5 then opts.log:warn("Gen 4 beta: move %s: %s", row.id, tostring(ok and why or done)) end
      elseif done == nil then out.left = out.left or {} out.left[#out.left + 1] = row.id end
    end
  end
  on.uncalled, on.uncopied = {}, {}
  for n, row in pairs(api) do
    if n > Moves.CART_LAST then
      local has = {}
      for _, flag in ipairs(row.flags or {}) do has[flag] = true end
      -- what Metronome, Assist and Copycat leave alone, and Mimic
      if not has.metronome or zmoves[n] then on.uncalled[n] = true end
      if has.failmimic or zmoves[n] then on.uncopied[n] = true end
    end
    for _, flag in ipairs(row.flags or {}) do if flag == "punch" or flag == "powder" then on[flag][n] = true end end
    if row.minHits and row.minHits == row.maxHits then on.fixed[n] = true end
    if n <= Moves.CART_LAST then
      for _, flag in ipairs(row.flags or {}) do if flag == "sound" then on.cartSound[n] = true end end
    end
  end
  -- the cartridge's own moves that meet something newer: what lies on a side, snow, a terrain, Comatose
  for n, id in pairs({ [138] = "DREAM_EATER", [173] = "SNORE", [214] = "SLEEP_TALK", [229] = "RAPID_SPIN", [258] = "HAIL",
      [267] = "NATURE_POWER", [280] = "BRICK_BREAK", [290] = "SECRET_POWER", [293] = "CAMOUFLAGE", [432] = "DEFOG" }) do
    on.entries[n] = effects.moves[id]
  end
  out.on = on
  return out
end

return Moves
