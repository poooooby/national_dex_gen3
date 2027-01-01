-- Type Hints on Red to Crystal (option type_hints; src/effect_hint.lua has the words and the why):
-- the move under the cursor against the foe, while the move list is open. The numbers are this
-- game's own chart (with this mod's types) over the foe's types as the battle has them, for the type
-- the move will really have: the mechanics layer is asked as the damage sum asks it (core "moveType",
-- "dropTypes", a move's own `type`). The foe's ability and held item are not given away.
local Hint12 = {}

-- moves that never ask the chart, and those that ask it only for "no effect"
Hint12.TYPELESS = {
  [1] = { SPECIAL_DAMAGE_EFFECT = true, SUPER_FANG_EFFECT = true, BIDE_EFFECT = true },
  [2] = { EFFECT_FUTURE_SIGHT = true, EFFECT_BEAT_UP = true, EFFECT_BIDE = true },
}
Hint12.ONLY_NONE = {
  [1] = { OHKO_EFFECT = true },
  [2] = { EFFECT_OHKO = true, EFFECT_STATIC_DAMAGE = true, EFFECT_LEVEL_DAMAGE = true, EFFECT_SUPER_FANG = true,
    EFFECT_PSYWAVE = true, EFFECT_COUNTER = true, EFFECT_MIRROR_COAT = true },
}

-- opts: { require, generation, words = src/effect_hint.lua, enabled = fn() -> bool,
-- mech = fn() -> mod.exports._mech, log }
-- Returns state.forFoe(screen, battle, foe) -> words, up; state.card(screen, i) -> tag, up.
-- `screen` is the battle screen: Red's BattleState, Gold's (its model is screen.battle).
function Hint12.new(opts)
  local gen, Words = opts.generation, opts.words
  local state = { enabled = opts.enabled or function() return true end }

  local function plain(t) return (tostring(t or ""):gsub("_TYPE$", "")) end
  function state.multiplier(battle, user, target, moveId)
    local data = battle.data
    local def = data and data.moves and data.moves[moveId]
    if type(def) ~= "table" or (tonumber(def.power) or 0) <= 0 then return nil end
    if moveId == "STRUGGLE" or (gen == 1 and moveId == "COUNTER") or Hint12.TYPELESS[gen][def.effect] then return nil end
    local mech = opts.mech and opts.mech()
    if not (mech and mech.adapter and mech.core) then return nil end
    local A, core = mech.adapter.adapter(battle, mech.deps), mech.core
    local spec = mech.specs and mech.specs[moveId]
    -- the type it will have this time
    local m = setmetatable({}, { __index = def })
    if spec and spec.type then m.type = spec.type(A, user, target, def) or def.type end
    if gen == 2 and def.effect == "EFFECT_HIDDEN_POWER" and type(battle.hiddenPower) == "function" then
      local _, t = battle:hiddenPower(user)
      m.type = t or def.type
    end
    m.type = core:ask("moveType", A, user, m) or m.type
    local mt = plain(m.type)
    local drop = core:ask("dropTypes", A, user, target, m)
    local eff
    if drop then
      eff = 10
      for _, t in ipairs(A:types(target)) do
        if not drop[plain(t)] then eff = math.floor(eff * (A:typeEff(mt, plain(t)) or 10) / 10) end
      end
    else
      eff = A:effectiveness(mt, target) or 10
    end
    if spec and spec.typed and spec.mult and eff > 0 then
      eff = math.floor(eff * (spec.mult(A, user, target, m, { typeMult = eff }) or 1))
    end
    local up = A:vol(target).magnetRise
    if mt == "GROUND" and up and up > A:turn() and not A:field().gravity then eff = 0 end
    if ((spec and spec.fixed) or Hint12.ONLY_NONE[gen][def.effect]) and eff ~= 0 then return nil end
    return Words.fromTens(eff)
  end

  -- the foe's types as this battle has them (the live list, or nil)
  local function typesOf(battle, foe)
    if gen == 1 then return foe.curTypes end
    if type(battle.battlerTypes) ~= "function" then return foe.types end
    return battle:battlerTypes(foe)
  end
  -- one answer per move slot, asked again when anything it rests on changes
  local kept = {}
  for i = 1, 4 do kept[i] = setmetatable({}, { __mode = "v" }) end
  local values = {}
  local function ask(battle, user, foe, slot, moveId)
    local r = kept[slot]
    if not r then return nil end
    local turn = (gen == 1 and (battle.turnCount or 0) + (rawget(battle, "__ndxRounds") or 0) or battle.turn) or 0
    local types = typesOf(battle, foe) or r
    local v = values[slot]
    if not v then v = {}; values[slot] = v end
    if r.battle ~= battle or r.user ~= user or r.foe ~= foe or v.move ~= moveId or v.turn ~= turn
      or v.t1 ~= types[1] or v.t2 ~= types[2] or v.t3 ~= types[3] then
      r.battle, r.user, r.foe = battle, user, foe
      v.move, v.turn, v.t1, v.t2, v.t3 = moveId, turn, types[1], types[2], types[3]
      local ok, n = pcall(state.multiplier, battle, user, foe, moveId)
      if not ok and opts.log and not state.warned then
        state.warned = true
        opts.log:warn("type hint failed: %s", tostring(n))
      end
      v.value = ok and n or nil
    end
    return v.value
  end

  -- the battle's model, who picks and the move list, or nil while no move is being picked
  local function picking(screen)
    if type(screen) ~= "table" or screen.phase ~= (gen == 1 and "moveSelect" or "moves") then return nil end
    local okOn, on = pcall(state.enabled)
    if okOn and on == false then return nil end
    if gen == 1 then
      local p = screen.player
      if type(p) ~= "table" then return nil end
      return screen, p, p.curMoves
    end
    local battle = screen.battle
    if type(battle) ~= "table" or type(battle.player) ~= "table" or type(screen.playerMoves) ~= "function" then return nil end
    return battle, battle.player, screen:playerMoves()
  end
  local function value(screen, foe, slot)
    local battle, user, moves = picking(screen)
    local mv = battle and type(moves) == "table" and slot and moves[slot]
    if not mv then return nil end
    foe = foe or battle.enemy
    if type(foe) ~= "table" then return nil end
    return ask(battle, user, foe, slot, type(mv) == "table" and mv.id or mv)
  end
  function state.forFoe(screen, foe)
    return Words.words(value(screen, foe, type(screen) == "table" and screen.moveIndex or nil))
  end
  function state.card(screen, i) return Words.tag(value(screen, nil, i)) end
  return state
end

return Hint12
