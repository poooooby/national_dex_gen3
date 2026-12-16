-- Form changes inside a Gen 3 battle (src/forms/core.lua's scopes):
--
--   B.show(ad, b, slot, text, opts)  the battler becomes that form from its line on: species (the
--        picture, cry, weight and real ability follow it), types, ability and, for a form that is
--        not the Pokemon's own (opts.scope "active" | "battle"), its stats on `__ndxStat`
--        (src/move_rules.lua and RealAbilities read them). The picture changes when the line is
--        shown, not when the engine works the turn out: the old one is held as the display's
--        stand-in until then (the engine's own switch-out does the same).
--   B.restore(ad, b, text)           back to the form the battler came in as
--
-- Where a form lives decides what it lasts through:
--   "active"  on the battler only: every switch builds a new battler from the party Pokemon
--   "battle"  on the battle state too (st.__ndxForms, by party Pokemon): put back on when it
--             comes in again (State.makeBattler, the one seam every way in uses)
--   "kept"    on the Pokemon itself; here only its END is handled: after each action a kept form
--             whose status rule holds (Shaymin frozen) turns back, on the battle's copy of the
--             Pokemon, which the engine writes back when the battle ends
-- Nothing is put on the party Pokemon by the first two, so they never reach a save.
local B = {}

local MARK = "NDX_FORM:"
local state = {}

local function req(require, name)
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

local function partyMon(b)
  return b and (rawget(b, "_partyMon") or b.mon)
end

local function typesOf(Pokemon, slot)
  local t = Pokemon.types(slot)
  return t[1], (t[2] ~= t[1]) and t[2] or nil
end

local function abilityOf(Pokemon, slot, mon)
  local pair = Pokemon.abilities(slot)
  local num = tonumber(mon and mon.abilityNum)
  local ability = num and pair[num + 1]
  if not ability or ability == 0 then ability = Pokemon.abilityId(slot, mon and mon.personality or 0) end
  return ability
end

-- hold the picture the battler has now until its line plays
local function holdPicture(require, b, oldSlot)
  local Anim = req(require, "src.core.game3.battle.anim")
  if not (Anim and Anim.present and Anim.setShown) or Anim._headless then return end
  local ok, p = pcall(Anim.present, b.id)
  if not (ok and p) or p.shown then return end
  -- (its types as they were, too: what is drawn beside the box changes with the picture)
  Anim.setShown(b.id, setmetatable({ species = oldSlot, __ndxHeldTypes = { b.type1, b.type2 or false } },
    { __index = b }))
end

-- The types to show for a battler while its old picture is held, or nil: { type1, type2 | false }.
-- Read by the type badges and OmniUI's cards through Healthbox.__ndxHeldTypes.
function B.heldTypes(b)
  local Anim = state.Anim
  local present = Anim and Anim._present
  local p = type(present) == "table" and type(b) == "table" and rawget(present, b.id)
  local shown = p and p.shown
  return shown and rawget(shown, "__ndxHeldTypes") or nil
end

-- The Pokemon's own max HP and HP, and the way to change them (nil: straight on the Pokemon).
-- Another mod may be scaling them just now (Max Raids' Dynamax doubles both): it says so through
-- exports.battle.setHpScaler, and a form's HP is then worked out on the Pokemon's own numbers and
-- handed back to that mod to scale again.
local function ownHp(require, b)
  local mon = b.mon
  local Engine = req(require, "src.core.game3.battle.engine")
  local scaler = Engine and rawget(Engine, "__ndxHpScaler")
  if type(scaler) == "function" then
    local ok, max, hp, set = pcall(scaler, b)
    if ok and tonumber(max) and type(set) == "function" then return tonumber(max), tonumber(hp) or 0, set end
  end
  return tonumber(mon.maxHp), tonumber(mon.hp) or 0, nil
end

local function setOwnHp(b, set, max, hp)
  local mon = b.mon
  local ok, done = false, nil
  if set then ok, done = pcall(set, max, hp) end
  if not ok or done == false then mon.maxHp, mon.hp = max, hp end
  if b.maxHp ~= nil then b.maxHp = mon.maxHp end
  if b.hp ~= nil then b.hp = mon.hp end
  -- (the HP box draws the battle's display copy of these: B.reveal brings it up to date)
  if b.id ~= nil then
    state.hpShown = state.hpShown or {}
    state.hpShown[tonumber(b.id) or b.id] = b
  end
end

-- opts.keepAbility: the form is its ability's doing (Stance Change), so the ability stays;
-- opts.hp: the form's HP too (Zygarde Complete): the max rises and its HP with it
local function apply(require, b, slot, withStats, opts)
  local Pokemon = req(require, "src.core.game3.pokemon")
  if not Pokemon then return false end
  b.species = slot
  if not b.transformed then
    b.type1, b.type2 = typesOf(Pokemon, slot)
    if not (opts and opts.keepAbility) then b.ability = abilityOf(Pokemon, slot, b.mon) end
  end
  if withStats then
    local mon = b.mon or {}
    local st = Pokemon.calcStats(slot, mon.level, mon.ivs, mon.evs, mon.personality or 0)
    b.__ndxStat = { attack = st.attack, defense = st.defense, speed = st.speed, spAtk = st.spAtk, spDef = st.spDef }
    if opts and opts.hp and b.mon and b.__ndxFormHome then
      local newMax = tonumber(st.maxHp)
      local oldMax, hp, set = ownHp(require, b)
      if newMax and oldMax and newMax > oldMax then
        b.__ndxFormHome.maxHp = oldMax
        setOwnHp(b, set, newMax, hp + (newMax - oldMax))
      end
    end
  end
  return true
end

-- The moves a battle form brings (a rule's `swap`: Zacian's Iron Head is Behemoth Blade while
-- Crowned), on the battler only: the engine's own battle-only move list (State.ensureBattleMoves,
-- Mimic's), the slot marked not permanent so nothing of it is written back to the Pokemon.
-- `home` (the battler's __ndxFormHome) remembers what was there.
local function swapMoves(require, b, slot, home)
  local F = state.forms and state.forms()
  local rule = F and F.byForm[slot]
  local index = state.moveIndex
  if not (rule and rule.swap and index and rule.scope ~= "kept") or b.transformed then return end
  local State = req(require, "src.core.game3.battle.state")
  local Pokemon = req(require, "src.core.game3.pokemon")
  if not (State and State.ensureBattleMoves and Pokemon and Pokemon.moveIdAt and b.mon) then return end
  for _, pair in ipairs(rule.swap) do
    local from, to = index(pair[1]), index(pair[2])
    for i = 1, 4 do
      if from and to and Pokemon.moveIdAt(b.mon, i) == from then
        local mon = State.ensureBattleMoves(b)
        if home then
          home.moves = home.moves or {}
          home.moves[i] = { mon.moves[i], mon.pp[i], b.permanentSlots and b.permanentSlots[i] }
        end
        local row = Pokemon.battleMove and Pokemon.battleMove(to)
        local pp = row and tonumber(row.pp) or 5
        mon.moves[i] = to
        mon.pp[i] = math.min(tonumber(mon.pp[i]) or pp, pp)
        if b.permanentSlots then b.permanentSlots[i] = false end
      end
    end
  end
end

-- The change's effect (src/forms/fx.lua), put in front of its line: an animation of the turn that
-- lets the new picture through part-way. -> the line's mark's tail (":<n>", or "" without one)
local function effect(ad, b, old, new, cry)
  local X, F = state.fx, state.forms and state.forms()
  if not (X and F and ad and type(ad.playAnim) == "function") then return "" end
  -- (the rule of the form it turns into, else of the one it leaves: the way back)
  local rule, toForm = F.byForm[new], true
  if not rule then rule, toForm = F.byForm[old], false end
  if not rule then return "" end
  local n = X.queue(b.id, rule, toForm, cry)
  if not n then return "" end
  local ok = pcall(ad.playAnim, ad, "general", X.name(n), b, b)
  return ok and (":" .. n) or ""
end

-- opts: { scope = "active" | "battle" | "kept" (default "active"), cry = false }
function B.show(ad, b, slot, text, opts)
  local require = state.require
  slot = tonumber(slot)
  if not (require and b and slot) or b.species == slot then return false end
  opts = opts or {}
  local scope = opts.scope or "active"
  local old = b.species
  if scope ~= "kept" and not b.__ndxFormHome then
    b.__ndxFormHome = { species = old, type1 = b.type1, type2 = b.type2, ability = b.ability, stat = b.__ndxStat }
  end
  holdPicture(require, b, old)
  if not apply(require, b, slot, scope ~= "kept", opts) then return false end
  if scope ~= "kept" then pcall(swapMoves, require, b, slot, b.__ndxFormHome) end
  local st = ad and (ad._st or ad.st)
  if scope == "battle" and type(st) == "table" then
    st.__ndxForms = st.__ndxForms or setmetatable({}, { __mode = "k" })
    st.__ndxForms[partyMon(b)] = slot
    -- (whether the form's own ability comes back with it: a Mega's does; a form its ability made
    -- keeps that one)
    st.__ndxFormsAbility = st.__ndxFormsAbility or setmetatable({}, { __mode = "k" })
    st.__ndxFormsAbility[partyMon(b)] = not opts.keepAbility
  end
  if ad and text then
    local cry = opts.cry ~= false and slot or nil
    ad:say(text, MARK .. tostring(b.id) .. ":" .. tostring(cry or "") .. effect(ad, b, old, slot, cry))
  else
    B.reveal(b.id)
  end
  return true
end

function B.restore(ad, b, text)
  local home = b and b.__ndxFormHome
  if not home then return false end
  local require = state.require
  holdPicture(require, b, b.species)
  local was = b.species
  b.species, b.type1, b.type2, b.__ndxStat = home.species, home.type1, home.type2, home.stat
  if not b.transformed and rawget(b, "expTracedAbility") == nil then b.ability = home.ability end
  if home.maxHp and b.mon then
    local _, hp, set = ownHp(require, b)
    setOwnHp(b, set, home.maxHp, math.min(hp, home.maxHp))
  end
  -- (the moves the form brought: the Pokemon's own again)
  if home.moves and b.mon and rawget(b, "_partyMon") then
    for i, was3 in pairs(home.moves) do
      b.mon.moves[i], b.mon.pp[i] = was3[1], was3[2]
      if b.permanentSlots then b.permanentSlots[i] = was3[3] end
    end
  end
  b.__ndxFormHome = nil
  local st = ad and (ad._st or ad.st)
  if type(st) == "table" and st.__ndxForms then st.__ndxForms[partyMon(b)] = nil end
  if ad and text then ad:say(text, MARK .. tostring(b.id) .. ":" .. effect(ad, b, was, b.species, nil)) else B.reveal(b.id) end
  return true
end

-- Is this battler the base of form `id` (in a rule of data/form_changes.lua)? -> the form's slot
function B.fits(b, id)
  local F = state.forms and state.forms()
  local rule = F and F.byId[id]
  if not (rule and type(b) == "table") or b.transformed then return nil end
  local home = b.__ndxFormHome
  local own = home and home.species or b.species
  if own == rule.formKey then return nil end
  local kept = F.byForm[own]                       -- (a kept form of the same base: 10% Zygarde)
  if own ~= rule.baseKey and not (kept and kept.baseKey == rule.baseKey) then return nil end
  return rule.formKey, rule
end

-- the line is on screen: the picture is the battler's own again
function B.reveal(id, crySlot)
  local require = state.require
  local Anim = req(require, "src.core.game3.battle.anim")
  if Anim and Anim.setShown and not Anim._headless then pcall(Anim.setShown, tonumber(id), nil) end
  -- a form with HP of its own: the box shows its new numbers with the new picture
  local b = state.hpShown and state.hpShown[tonumber(id)]
  if b then
    state.hpShown[tonumber(id)] = nil
    local ok, p = pcall(function() return Anim and Anim.present and Anim.present(tonumber(id)) end)
    if ok and type(p) == "table" and b.mon then
      p.displayHp = tonumber(b.mon.hp) or p.displayHp
      p.displayMaxHp = tonumber(b.mon.maxHp) or p.displayMaxHp
    end
  end
  if crySlot then
    local Audio = req(require, "src.core.game3.audio")
    if Audio and Audio.playCry then pcall(Audio.playCry, tonumber(crySlot)) end
  end
end

-- a kept form its status ends, for every battler; -> how many turned back
function B.tick(st, ad)
  local F = state.forms and state.forms()
  local State = req(state.require, "src.core.game3.battle.state")
  if not (F and State and st and ad) then return 0 end
  local n = 0
  for _, id in ipairs(State.battlerOrder(st)) do
    local b = State.battler(st, id)
    -- (a transformed battler's Pokemon is a stand-in with the copied species: not a form of its own)
    local mon = b and not b.transformed and b.mon
    if mon and not b.fainted and F.ends(mon, "status") then
      local was = b.species
      local done, text, rule = F.mute(F.revert, mon, "status")
      if done then
        n = n + 1
        if was == rule.formKey then
          B.show(ad, b, rule.baseKey, text, { scope = "kept" })
        end
      end
    end
  end
  return n
end

-- opts: { require, forms = function() -> core, log, fx = src/forms/fx_gen3.lua (installed),
--         moveIndex = function(National move number) -> this game's move index }
function B.install(opts)
  state.require, state.forms, state.log, state.fx = opts.require, opts.forms, opts.log, opts.fx
  state.moveIndex = opts.moveIndex
  local require = opts.require
  local AnimSeq = req(require, "src.core.game3.battle.anim_seq")
  local Engine = req(require, "src.core.game3.battle.engine")
  local State = req(require, "src.core.game3.battle.state")
  if not (AnimSeq and Engine and State) then return false, "no battle engine" end

  -- one set of wraps for the run; each asks the copy installed last
  local hub = rawget(Engine, "__ndxFormsBattle")
  if not hub then
    hub = {}
    rawset(Engine, "__ndxFormsBattle", hub)
    local function marked(push)
      if type(push) ~= "function" then return push end
      return function(text, wait, id, ...)
        if type(id) == "string" and id:sub(1, #MARK) == MARK then
          local who, cry, fx = id:sub(#MARK + 1):match("^(%d+):?(%d*):?(%d*)$")
          -- (its effect already let the picture through, with the cry)
          if who and fx ~= "" and hub.played and hub.played(fx) then cry = "" end
          if who and hub.reveal then pcall(hub.reveal, who, cry ~= "" and cry or nil) end
          id = nil
        end
        return push(text, wait, id, ...)
      end
    end
    local begin, beginEvents = AnimSeq.begin, AnimSeq.beginEvents
    AnimSeq.begin = function(result, push, ...) return begin(result, marked(push), ...) end
    AnimSeq.beginEvents = function(events, push, ...) return beginEvents(events, marked(push), ...) end
    local after = Engine.afterAction
    Engine.afterAction = function(st, ad, ...)
      if hub.tick and st and not st.over then pcall(hub.tick, st, ad) end
      return after(st, ad, ...)
    end
    local make = State.makeBattler
    State.makeBattler = function(mon, side, o, ...)
      local b = make(mon, side, o, ...)
      if hub.enter then pcall(hub.enter, b, o) end
      return b
    end
  end
  hub.reveal = B.reveal
  hub.played = opts.fx and opts.fx.played or nil
  hub.tick = B.tick
  -- for the abilities' code (src/abilities_more.lua C.form)
  hub.show, hub.restore, hub.fits = B.show, B.restore, B.fits
  state.Anim = req(require, "src.core.game3.battle.anim")
  local Healthbox = req(require, "src.core.game3.battle.healthbox")
  if Healthbox then rawset(Healthbox, "__ndxHeldTypes", B.heldTypes) end
  -- a form held for the battle is put back on when its Pokemon comes in again
  hub.enter = function(b, o)
    -- (who has been out in this battle: Burmy's cloak only changes when it took part. By party
    -- slot: the battle works on its own copies of the party's Pokemon)
    if type(b) == "table" and b.side == "player" and tonumber(b.partyIndex) then
      hub.sent = hub.sent or {}
      hub.sent[tonumber(b.partyIndex)] = true
    end
    local st = type(o) == "table" and o.st
    if not st then
      local Battle = req(state.require, "src.core.game3.battle")
      local ok, live = pcall(function() return Battle and Battle.getState and Battle.getState() end)
      st = ok and live or nil
    end
    local kept = type(st) == "table" and st.__ndxForms
    local slot = kept and b and kept[partyMon(b)]
    if not slot or b.species == slot then return end
    b.__ndxFormHome = { species = b.species, type1 = b.type1, type2 = b.type2, ability = b.ability, stat = b.__ndxStat }
    local own = type(st.__ndxFormsAbility) == "table" and st.__ndxFormsAbility[partyMon(b)]
    apply(state.require, b, slot, true, { keepAbility = not own })
    pcall(swapMoves, state.require, b, slot, b.__ndxFormHome)
  end
  -- A form a held item gives for the battle (Zacian's Rusted Sword) is taken as the Pokemon comes
  -- in, with its effect and line; held for the battle from then on (above, when it comes in
  -- again). Abilities.switchIn runs for the two a battle starts with and for every switch.
  hub.entered = function(ad, b)
    local F = state.forms and state.forms()
    local rule = F and type(b) == "table" and b.mon and not b.transformed and F.enterRule(b.mon)
    if not rule or b.species == rule.formKey then return end
    B.show(ad, b, rule.formKey, F.line(rule, true, b.mon), { scope = "battle" })
  end
  local Ab = req(require, "src.core.game3.battle.abilities")
  if Ab and type(Ab.switchIn) == "function" and not hub.switchWrapped then
    hub.switchWrapped = true
    local switchIn = Ab.switchIn
    Ab.switchIn = function(ad, b, ...)
      if hub.entered and type(ad) == "table" and type(b) == "table" then pcall(hub.entered, ad, b) end
      return switchIn(ad, b, ...)
    end
  end
  return true
end

B.MARK = MARK
B._state = state
return B
