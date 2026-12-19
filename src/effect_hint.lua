-- Type Hints (option type_hints): what the move under the cursor will do to the foe, while a move is
-- being picked: "SUPER 2x", "NOT VERY 0.5x", "NO EFFECT"; a move that hits for its usual damage, and
-- one that deals none, say nothing. Shown as a filled chip at the head of the foe's Stat Hints (beside
-- its HP box: src/stat_hints.lua state.hint, src/gen12/stat_hints.lua on Red to Crystal), so it goes
-- wherever those go (WoobleView's Fill Screen, another mod's box art, Ruby / Sapphire's narrower
-- boxes) and in a double battle each foe has its own. OmniUI hides the boxes: there the chip is on the
-- foe's card, and each of the four move cards carries its multiplier (src/omni.lua, src/gen12/omni.lua).
--
-- What it goes by is what the type badges show: the foe's types as they are in this battle and the
-- type the move will really have (Hidden Power, Judgment, Weather Ball, Pixilate, Electrify), with
-- Freeze-Dry, Flying Press and a third type counted. An ability that would stop the move (Levitate)
-- is not given away. A move of fixed damage only ever says NO EFFECT.
--
-- This file: the words (shared) and Gen 3's numbers. Nothing is made per frame: an answer is worked
-- out when the move, the battlers, their types or the turn change.
local EffectHint = {}

-- a multiplier (0, 0.25, 0.5, 2, 4, ...) -> the chip's words and way: up = true (more), false (less),
-- nil (none at all). nil, nil for 1 and for what is not known.
local WORDS = {
  [0] = "NO EFFECT", [0.125] = "NOT VERY 0.13x", [0.25] = "NOT VERY 0.25x", [0.5] = "NOT VERY 0.5x",
  [2] = "SUPER 2x", [4] = "SUPER 4x", [8] = "SUPER 8x",
}
-- the same for a move card, which has room for the number only
local SHORT = { [0] = "0x", [0.125] = "0.13x", [0.25] = "0.25x", [0.5] = "0.5x", [1] = "1x", [2] = "2x", [4] = "4x", [8] = "8x" }
EffectHint.WORDS, EffectHint.SHORT = WORDS, SHORT

local function way(m)
  if m == 0 then return nil end
  return m > 1
end
function EffectHint.words(m)
  local t = m ~= nil and WORDS[m] or nil
  if not t then return nil end
  return t, way(m)
end

-- a move card's tag for one foe's multiplier, or two foes' (a double battle: "2x / 0.5x", the upper
-- foe first; both alike: one number). nil when there is nothing to say.
local PAIRS = {}
function EffectHint.tag(a, b)
  if a == nil then a, b = b, nil end
  if a == nil or not SHORT[a] then return nil end
  if b == nil or b == a or not SHORT[b] then
    if a == 1 then return nil end
    return SHORT[a], way(a)
  end
  local row = PAIRS[a]
  if not row then row = {}; PAIRS[a] = row end
  local t = row[b]
  if not t then t = SHORT[a] .. " / " .. SHORT[b]; row[b] = t end
  -- the colour: the better of the two
  return t, way(math.max(a, b))
end

-- a x10 multiplier (Red to Crystal) as the halves and doubles the charts are made of: they round
-- down, so a quarter comes as 2 and Freeze-Dry's four times that as 8
function EffectHint.fromTens(n)
  n = tonumber(n)
  if not n then return nil end
  if n <= 0 then return 0 end
  return 2 ^ math.floor(math.log(n / 10) / math.log(2) + 0.5)
end

-- ------- Gen 3
-- what never asks the type chart (the cart's effect numbers: Future Sight and Doom Desire, Beat Up),
-- and what asks it only for "no effect" beside the engine's own fixed-damage moves (the one-hit KOs)
EffectHint.TYPELESS = { [148] = true, [154] = true }
EffectHint.ONLY_NONE = { [38] = true, [26] = true, [89] = true, [144] = true }   -- OHKO, Bide, Counter, Mirror Coat
EffectHint.STRUGGLE = 165

local function steady() return 100 end
local function highest(_, _, hi) return tonumber(hi) or 100 end

-- opts: { require, enabled = fn() -> bool, log }. Returns the state: state.forFoe(battler) -> words, up
-- (the move under the cursor); state.card(i) -> tag, up (move i against the foe or foes);
-- state.against(i, foe) -> number | nil (move i against one foe: Kanto Gear's cards);
-- state.multiplier(attacker, moveId, defender, moveType) -> number | nil
function EffectHint.install(opts)
  local require = opts.require
  local function need(name)
    local ok, m = pcall(require, name)
    return ok and type(m) == "table" and m or nil
  end
  local Ui, Damage = need("src.core.game3.battle.ui"), need("src.core.game3.battle.damage")
  local Moves, Battle = need("src.core.game3.battle.moves"), need("src.core.game3.battle")
  if not (Ui and Damage and Moves and Battle and type(Damage.calc) == "function" and type(Moves.get) == "function") then
    if opts.log then opts.log:warn("type hints are off: the battle's move menu was not found") end
    return nil
  end
  local state = { enabled = opts.enabled or function() return true end }

  -- The engine's own damage sum is asked, so every rule on it (this mod's too) counts. It rolls
  -- nothing: a steady die, no critical hit, and the battle's dice held for the one call (a link
  -- battle's dice must fall the same on both sides).
  local calcOpts = { forceCrit = false, noCrit = true, noRandom = true, rng = steady }
  function state.multiplier(attacker, moveId, defender, moveType)
    local move = Moves.get(moveId)
    if type(move) ~= "table" or (tonumber(move.power) or 0) <= 0 then return nil end
    local effect = tonumber(move.effect)
    if EffectHint.TYPELESS[effect] or tonumber(moveId) == EffectHint.STRUGGLE then return nil end
    local ad, st = rawget(Battle, "_adapter"), rawget(Battle, "_st")
    for k in pairs(calcOpts) do
      if k ~= "forceCrit" and k ~= "noCrit" and k ~= "noRandom" and k ~= "rng" then calcOpts[k] = nil end
    end
    calcOpts.forceCrit, calcOpts.noCrit, calcOpts.noRandom, calcOpts.rng = false, true, true, steady
    calcOpts.adapter, calcOpts.st = ad, st
    calcOpts.weather, calcOpts.moveType = type(st) == "table" and st.weather or nil, moveType
    local own
    if type(ad) == "table" then own = rawget(ad, "roll"); rawset(ad, "roll", highest) end
    local ok, _, info = pcall(Damage.calc, attacker, defender, moveId, calcOpts)
    if type(ad) == "table" then rawset(ad, "roll", own) end
    if not (ok and type(info) == "table") or info.status then return nil end
    local eff = tonumber(info.effectiveness)
    if eff == nil then return nil end
    if (type(info.typeFlags) == "table" and info.typeFlags.immune) then eff = 0 end
    if (info.fixed or info.setDamage or info.failed or EffectHint.ONLY_NONE[effect]) and eff ~= 0 then return nil end
    return eff
  end

  -- the answers kept, by defender, then move slot; asked again when anything they rest on changes
  local kept = setmetatable({}, { __mode = "k" })
  local function ask(attacker, slot, moveId, defender, turn)
    local rows = kept[defender]
    if not rows then rows = {}; kept[defender] = rows end
    local r = rows[slot]
    if not r then r = {}; rows[slot] = r end
    local mon = attacker.mon
    local moveType = type(mon) == "table" and type(mon.moveTypes) == "table" and mon.moveTypes[slot] or nil
    local t1, t2, t3 = defender.type1, defender.type2, defender.__ndxType3
    if r.by ~= attacker or r.move ~= moveId or r.turn ~= turn or r.t1 ~= t1 or r.t2 ~= t2 or r.t3 ~= t3
      or r.a1 ~= attacker.type1 or r.mt ~= moveType or r.epoch ~= state.epoch then
      r.by, r.move, r.turn, r.t1, r.t2, r.t3 = attacker, moveId, turn, t1, t2, t3
      r.a1, r.mt, r.epoch = attacker.type1, moveType, state.epoch
      r.value = state.multiplier(attacker, moveId, defender, moveType)
    end
    return r.value
  end
  state.epoch = 0                       -- (an option that changes the rules: state.forget)
  function state.forget() state.epoch = state.epoch + 1 end

  -- the battle being commanded: who picks, or nil while no move is being picked
  local function picking()
    local mode = Ui._mode
    if not (mode == "moves" or mode == "target") or Ui._swap then return nil end
    local okOn, on = pcall(state.enabled)
    if okOn and on == false then return nil end
    local st = rawget(Battle, "_st") or Ui._st
    if type(st) ~= "table" then return nil end
    local bs = rawget(st, "battlers")
    local b = st.double and type(bs) == "table" and bs[tonumber(Ui._active) or 0] or st.player
    if type(b) ~= "table" or type(b.mon) ~= "table" then return nil end
    return b, st, mode
  end
  local function moveIn(b, slot)
    local mv = b.mon.moves and b.mon.moves[slot]
    if type(mv) == "table" then mv = mv.id end
    if mv == nil or mv == 0 or mv == "" then return nil end
    return mv
  end
  local function standing(b)
    return type(b) == "table" and type(b.mon) == "table" and (tonumber(b.mon.hp) or 0) > 0
  end

  function state.forFoe(foe)
    local b, st, mode = picking()
    if not (b and standing(foe)) or foe == b or foe.side == b.side then return nil end
    local slot = mode == "target" and Ui._target and Ui._target.slot or Ui._moveIndex
    local mv = slot and moveIn(b, slot)
    if not mv then return nil end
    return EffectHint.words(ask(b, slot, mv, foe, st.turn))
  end

  function state.card(i)
    local b, st = picking()
    local mv = b and moveIn(b, i)
    if not mv then return nil end
    local bs = rawget(st, "battlers")
    local one = type(bs) == "table" and bs[1] or st.enemy
    local two = st.double and type(bs) == "table" and bs[3] or nil
    return EffectHint.tag(standing(one) and ask(b, i, mv, one, st.turn) or nil,
      standing(two) and ask(b, i, mv, two, st.turn) or nil)
  end

  -- move i against one foe, as a multiplier (Kanto Gear's move cards, src/gear.lua), or nil
  function state.against(i, foe)
    local b, st = picking()
    local mv = b and moveIn(b, i)
    if not (mv and standing(foe)) or foe == b or foe.side == b.side then return nil end
    return ask(b, i, mv, foe, st.turn)
  end
  return state
end

return EffectHint
