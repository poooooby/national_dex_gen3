-- Type Hints on the DS games (option type_hints): what the move under the cursor will do to a foe, for the chip at
-- the head of that foe's Stat Hints (src/gen4/battle_ui.lua, src/gen5/battle_ui.lua). The words, and what is said and
-- what isn't, are src/effect_hint.lua's: a move that deals no damage and one that hits as usual say nothing, one of fixed
-- damage only says when it has no effect, and no Ability is given away. A foe in disguise goes by its disguise.
local TypeHint = {}
-- by the games' effect numbers: nothing asks the chart about these (Future Sight, Beat Up)
local TYPELESS = { [148] = true, [154] = true }
-- and these only whether it has no effect: a set damage, or one hit is all
local FIXED = { [26] = true, [38] = true, [40] = true, [41] = true, [87] = true, [88] = true, [89] = true, [130] = true,
  [144] = true, [189] = true, [227] = true, [320] = true }
local STRUGGLE = 165

-- The last answer for each foe, asked again when the move, its user, the turn or the foe's types change.
local function memo(work)
  local kept = setmetatable({}, { __mode = "k" })
  return function(b, user, id, foe, turn, one, two)
    local r = kept[foe]
    if not r then r = {}; kept[foe] = r end
    if r.user ~= user or r.id ~= id or r.turn ~= turn or r.one ~= one or r.two ~= two then
      r.user, r.id, r.turn, r.one, r.two = user, id, turn, one, two
      local ok, times = pcall(work, b, user, id, foe)
      r.times = ok and times or nil
    end
    return r.times
  end
end

-- opts: words (src/effect_hint.lua's), enabled(), require, on (moves.lua's: what the newer moves do), typeNames (number ->
-- name), types (name -> number), R (ability_rules.lua's).
-- Returns forFoe(b, mon) -> words, up; and times(b, user, move number, foe) -> the multiplier or nil.
function TypeHint.heartgold(opts)
  local require = opts.require
  local Types, Estimate = require("src.core.game4.battle.Types"), require("src.core.game4.battle.Estimate")
  local Abilities = require("src.core.game4.battle.Abilities")
  local Battle = require("src.core.game4.battle.Battle")
  local function work(b, user, id, foe)
    local move = Estimate.move(b.cart, id)
    if not move or (move.power or 0) <= 0 or id == STRUGGLE or TYPELESS[move.effect] then return nil end
    local mask = Battle.__ndxIllusion and Battle.__ndxIllusion.masks[foe] or foe
    local target = setmetatable({ ability = 0, primary = mask.primary, secondary = mask.secondary }, { __index = foe })
    local a = { battle = b, user = user, target = target, move = setmetatable({}, { __index = move }), opts = { cart = b.cart },
      effect = opts.on and opts.on.entries[id] }
    local own = a.effect
    local kind = Estimate.kind(b, user, move)
    if kind ~= 0 then a.move.type = kind
    elseif own and own.types then own.before(a) end
    if Abilities.of(user) == Abilities.NORMALIZE then a.move.type = 0
    else
      local key = opts.R and Abilities.__ndxAbilities and Abilities.__ndxAbilities.key(user)
      local turned = key and opts.R.turns(key, id, opts.typeNames[a.move.type])
      if turned then a.move.type = opts.types[turned] end
    end
    local times = Types.multiplier(a.move.type, target, user)
    if own and own.typed and times ~= 0 then times = times * own.typed(a) end
    if FIXED[move.effect] and times ~= 0 then return nil end
    return times
  end
  local ask = memo(work)
  local out = { times = work }
  function out.forFoe(b, foe)
    if b.phase ~= "choose" or b.panel or b.transition or not (b.menu == "moves" or b.menu == "target") or not opts.enabled() then return nil end
    local move = b.menu == "target" and b.pendingMove or b.menu == "moves" and b.moves and b.moves[b.cursor]
    if not (move and move.id) or foe.hp <= 0 or b:isAlly(foe) then return nil end
    return opts.words(ask(b, b.ally, move.id, foe, b.turns, foe.primary, foe.secondary))
  end
  return out
end

function TypeHint.black(opts)
  local require = opts.require
  local Rules, Battle = require("src.core.game5.battle.Rules"), require("src.core.game5.Battle")
  local WEATHER = { sand = 5, rain = 10, sun = 9, hail = 14 }
  local NORMALIZE, NOTHING = 96, 1 -- (Stench does nothing to an attack)
  local function work(b, user, id, foe)
    local row = b:move(id)
    if not row or (row.power or 0) <= 0 or id == STRUGGLE or TYPELESS[row.effect] then return nil end
    local move = setmetatable({}, { __index = row })
    local entry = opts.on and opts.on.entries[id]
    if row.effect == 135 then -- Hidden Power
      local kind = 0
      for i = 1, 6 do kind = kind + (user.ivs and user.ivs[i] or user.iv or 0) % 2 * 2 ^ (i - 1) end
      move.kind = 1 + math.floor(kind * 15 / 63)
    elseif row.effect == 203 and b.weather then move.kind = WEATHER[b.weather] or move.kind
    elseif entry and entry.types then entry.before({ b = b, source = user, target = foe, move = move, entry = entry }) end
    local key = opts.R and Rules.__ndxMoves and Rules.__ndxMoves.keyOf(b, user)
    if Rules.ability(b, user) == NORMALIZE then move.kind = 0
    elseif key then
      local turned = opts.R.turns(key, id, opts.typeNames[move.kind])
      if turned then move.kind = opts.types[turned] end
    end
    local mask = Battle.__ndxIllusion and Battle.__ndxIllusion.masks[foe] or foe
    local target = setmetatable({ id = mask.id, form = mask.form or false, ability = NOTHING }, { __index = foe })
    b.stages[target] = b.stages[foe]
    local ok, times = pcall(Rules.multiplier, b, move, target, user)
    b.stages[target] = nil
    if not ok or FIXED[row.effect] and times ~= 0 then return nil end
    return times
  end
  local ask, picked = memo(work), {}
  local out = { times = work }
  function out.forFoe(b, foe)
    if b.mode ~= "moves" and b.mode ~= "target" or not (b.hero and b.stages and b.stages[foe]) or not opts.enabled() then return nil end
    -- (while a target is picked the cursor is on that)
    if b.mode == "moves" then picked.by, picked.at = b.hero, b.cursor end
    local slot = picked.by == b.hero and b.hero.moves[picked.at]
    if not slot or foe.hp <= 0 or foe == b.hero then return nil end
    for _, mon in ipairs(b.allies or {}) do if mon == foe then return nil end end
    local s = b.stages[foe]
    return opts.words(ask(b, b.hero, slot.id, foe, b.turn, s.ndxTypes and s.ndxTypes[1] or foe.id, s.ndxType3))
  end
  return out
end

return TypeHint
