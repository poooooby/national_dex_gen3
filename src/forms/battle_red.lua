-- Form changes inside a Red / Blue / Yellow battle (src/forms/core.lua's scopes).
--
-- Red's battler is a table built from the party Pokemon at every switch, and its battle reads the
-- battler's own `def`, `curStats`, `curTypes`, `name` and `sprite` (Transform changes exactly
-- these). So a form that is not the Pokemon's own lives there and is gone with the battler:
--   B.show(battle, b, id, text, opts)   the battler becomes that form, queued as Transform's
--        picture swap is (battle:actNext) with its line after it. opts.scope: "active" (default),
--        "battle" (put back on when the Pokemon comes in again: battle.__ndxForms, by Pokemon,
--        on battle.battler_switched), "kept" (the Pokemon itself already is that species);
--        opts.fx: the effect's rule (src/forms/fx.lua) instead of the form's own, false for none
--   B.restore(battle, b, text)          back to what the battler came in as
-- A kept form its status ends (Shaymin frozen) turns back when the turn ends: the party Pokemon
-- IS the battle's, so the core's revert writes it, and the battler follows here.
local B = {}

local state = { hpHome = setmetatable({}, { __mode = "k" }) }

local function req(name)
  local ok, m = pcall(state.require, name)
  return ok and type(m) == "table" and m or nil
end

-- what the battler would be as that species: the engine's own construction, for the picture in
-- the species' palette (BattleState.speciesSprite is Transform's grey one)
local function built(battle, b, id, stats)
  local BattleState = req("src.battle.BattleState")
  local proxy = setmetatable({ species = id, stats = stats }, { __index = b.mon })
  local ok, made = pcall(BattleState.makeBattler, battle.data, proxy, b.isPlayer)
  if not ok and state.log and not state.warned then
    state.warned = true
    state.log:warn("form changes: no picture for %s (%s)", tostring(id), tostring(made))
  end
  return ok and made or nil
end

-- a row right after the one running (as actNext / sayNext place theirs). With no row run yet
-- (nextInsert is set as each one runs) the battle is still being set up, its intro queued whole
-- (a form taken as it comes in, in battle.started): after the intro, so its line comes after "Go!"
local function insert(battle, row)
  if battle.nextInsert == nil then
    table.insert(battle.queue, row)
    return
  end
  battle.nextInsert = battle.nextInsert + 1
  table.insert(battle.queue, battle.nextInsert, row)
end

-- the change's effect (src/forms/fx.lua) for a battler going to form `id` (rule: the form's own,
-- else `back`, the rule of the form it leaves; `own`: a rule the caller hands over, false: none)
local function effect(id, back, own)
  local X, F = state.fx, state.forms and state.forms()
  if own == false or not (X and X.inBattle()) then return nil end
  if type(own) == "table" then return X.spec(own, true) end
  if not F then return nil end
  local rule = id and F.byId[id]
  if rule and not rule.toBase then return X.spec(rule, true) end
  return back and X.spec(back, false) or nil
end

-- in turn order while the battle is playing its rows; at once when it is waiting on the player.
-- With an effect (spec): it starts, the change is made at its swap frame with the new form's
-- cry, it ends, then the line.
local function queue(battle, fn, text, b, spec)
  local playing = battle.phase == "messages" or battle.phase == "intro" or battle.phase == nil
  if playing and type(battle.actNext) == "function" and type(battle.queue) == "table" then
    local X = state.fx
    if spec and b and X then
      insert(battle, { fn = function() X.start(b, spec) end })
      insert(battle, { wait = spec.swapFrame })
      insert(battle, { fn = function()
        fn()
        local Sound = req("src.core.Sound")
        if Sound and Sound.playCry and b.mon then pcall(Sound.playCry, battle.data, b.mon.species) end
      end })
      insert(battle, { wait = spec.frames - spec.swapFrame })
      insert(battle, { fn = function() X.stop(b) end })
    else
      insert(battle, { fn = fn })
    end
    if text then insert(battle, { text = text }) end
  else
    fn()
  end
end

-- The moves a battle form brings (a rule's `swap`: Zacian's Iron Head is Behemoth Blade while
-- Crowned): the battler's own move list (`curMoves`, as Transform replaces it), the Pokemon's
-- other moves still the same entries so their PP counts. -> the list, or nil for no change
local function swapped(data, b, id)
  local F = state.forms and state.forms()
  local rule = F and F.byId[id]
  local moveId = state.moveId
  if not (rule and rule.swap and moveId and rule.scope ~= "kept" and b.mon) then return nil end
  local out, any = {}, false
  for i, slot in ipairs(b.mon.moves or {}) do
    out[i] = slot
    for _, pair in ipairs(rule.swap) do
      local from, to = moveId(pair[1]), moveId(pair[2])
      local def = to and data.moves and data.moves[to]
      if from and def and slot.id == from then
        out[i] = { id = to, pp = math.min(tonumber(slot.pp) or def.pp or 5, def.pp or 5) }
        any = true
      end
    end
  end
  return any and out or nil
end

-- A form with HP of its own (a rule's `hp`: Zygarde Complete, Terastal Terapagos): the Pokemon's
-- max HP rises to the form's and its HP with it, once a battle (state.hpHome keeps its own max;
-- coming back in, the max is already up). Its own max is back when the form ends or the battle
-- does, the HP no higher than that.
local function showHp(battle, b)
  local Timing = req("src.core.Timing")
  if b.shownHP then b.shownHP = b.mon.hp end
  if Timing and Timing.hpBarPixels then
    b.shownPx = Timing.hpBarPixels(b.mon.hp or 0, math.max(1, b.mon.stats.hp or 1))
  end
end
local function raiseHp(b, max)
  local mon = b.mon
  if not (max and type(mon.stats) == "table" and (mon.stats.hp or 0) < max) then return false end
  local first = state.hpHome[mon] == nil
  if first then state.hpHome[mon] = mon.stats.hp end
  local gain = first and (max - mon.stats.hp) or 0
  mon.stats.hp = max
  if (mon.hp or 0) > 0 then mon.hp = mon.hp + gain end
  return true
end
local function lowerHp(mon)
  local own = type(mon) == "table" and state.hpHome[mon]
  if not own then return false end
  state.hpHome[mon] = nil
  if type(mon.stats) == "table" then mon.stats.hp = own end
  if (mon.hp or 0) > own then mon.hp = own end
  return true
end
B.lowerHp = lowerHp

function B.show(battle, b, id, text, opts)
  local data = battle and battle.data
  local def = data and data.pokemon and data.pokemon[id]
  if not (def and b and b.mon) then return false end
  opts = opts or {}
  local scope = opts.scope or "active"
  local hpMax
  local mon = b.mon
  local stats = mon.stats
  if scope ~= "kept" then
    local Stats = req("src.pokemon.Stats")
    if not Stats then return false end
    stats = Stats.calc(def, mon.level or 1, mon.dvs or {}, mon.statExp)
    local F = state.forms and state.forms()
    local rule = F and F.byId[id]
    hpMax = rule and rule.hp and tonumber(stats.hp) or nil      -- (the form's own: below)
    stats.hp = mon.stats and mon.stats.hp or stats.hp          -- HP stays the Pokemon's own
    if not b.__ndxFormHome then
      b.__ndxFormHome = { def = b.def, curStats = b.curStats, curTypes = b.curTypes, name = b.name,
        sprite = b.sprite, critBaseSpeed = b.critBaseSpeed, curMoves = b.curMoves }
    end
    if scope == "battle" then
      battle.__ndxForms = battle.__ndxForms or setmetatable({}, { __mode = "k" })
      battle.__ndxForms[mon] = id
    end
    -- (what the battler is shown as: its cry and its Super Game Boy palette follow, below)
    b.__ndxFormId = id
    state.battle = battle
  end
  -- The picture. A kept form is the Pokemon's own species, so the battler's picture is built
  -- as the engine builds any battler's. A form on the battler only takes the battle's own
  -- "looks like this species now" picture (BattleState:speciesSprite, Transform's): a sprite
  -- mod reads the species from the party Pokemon, and that call is how it learns a battler
  -- shows another one.
  local made = built(battle, b, id, stats)
  if scope ~= "kept" and type(battle.speciesSprite) == "function" then
    local ok, pic = pcall(battle.speciesSprite, battle, id, b.isPlayer)
    if ok and pic ~= nil then made = { sprite = pic } end
  end
  local moves = scope ~= "kept" and b.curMoves == mon.moves and swapped(data, b, id) or nil
  queue(battle, function()
    b.def, b.curStats, b.curTypes = def, stats, def.types
    if moves then b.curMoves = moves end
    b.name = mon.nickname or def.name
    b.critBaseSpeed = def.baseStats and def.baseStats.speed or b.critBaseSpeed
    if made and made.sprite then b.sprite = made.sprite end
    if hpMax and raiseHp(b, hpMax) then
      stats.hp = mon.stats.hp
      showHp(battle, b)
    end
  end, text, b, text and effect(id, opts.back, opts.fx) or nil)
  return true
end

-- the game's own code for this battler (Imposter's Transform): Red queues its rows in order as it
-- is (src/gen12/battle/red.lua), so nothing is held (Gold's holds them, battle_gold.lua)
function B.during(battle, b, fn) return fn() end

function B.restore(battle, b, text)
  local home = b and b.__ndxFormHome
  if not home then return false end
  local F = state.forms and state.forms()
  local back = F and b.__ndxFormId and F.byId[b.__ndxFormId] or nil
  b.__ndxFormHome, b.__ndxFormId = nil, nil
  if battle.__ndxForms then battle.__ndxForms[b.mon] = nil end
  -- (its own picture built afresh: the one it came in with may be a sprite mod's frame by now)
  local own = built(battle, b, b.mon.species, b.mon.stats)
  queue(battle, function()
    b.def, b.curStats, b.curTypes, b.name = home.def, home.curStats, home.curTypes, home.name
    b.sprite, b.critBaseSpeed = own and own.sprite or home.sprite, home.critBaseSpeed
    if home.curMoves then b.curMoves = home.curMoves end
    if lowerHp(b.mon) then showHp(battle, b) end
  end, text, b, text and effect(nil, back) or nil)
  return true
end

-- a kept form its status ends, for both battlers
function B.tick(battle)
  local F = state.forms and state.forms()
  if not (F and type(battle) == "table") then return 0 end
  local n = 0
  for _, b in ipairs({ battle.player, battle.enemy }) do
    local mon = type(b) == "table" and b.mon
    if mon and (mon.hp or 0) > 0 and F.ends(mon, "status") then
      local own = b.curStats == mon.stats            -- (not while it is Transformed)
      local done, text, rule = F.mute(F.revert, mon, "status")
      if done then
        n = n + 1
        if own then B.show(battle, b, rule.baseKey, text, { scope = "kept", back = rule }) end
      end
    end
  end
  return n
end

-- The species a cry of `species` is played as: the form of the battler shown as one, in the
-- battle a form was last shown in. (The battle plays every cry by the party Pokemon's species.)
function B.cryAs(species)
  local battle = state.battle
  if type(battle) ~= "table" or battle.result then return nil end
  local p, e = battle.player, battle.enemy
  local pf = type(p) == "table" and p.__ndxFormId and p.mon and p.mon.species == species and p.__ndxFormId
  local ef = type(e) == "table" and e.__ndxFormId and e.mon and e.mon.species == species and e.__ndxFormId
  -- (both sides the same species and only one in a form: no telling whose cry it is)
  if pf and not ef and type(e) == "table" and e.mon and e.mon.species == species then return nil end
  if ef and not pf and type(p) == "table" and p.mon and p.mon.species == species then return nil end
  return pf or ef or nil
end

-- the Super Game Boy palettes of the two pictures (slots 2 and 3): the shown form's
function B.palettes(battle, out)
  local p, e = battle.player, battle.enemy
  local pf = type(p) == "table" and p.__ndxFormId
  local ef = type(e) == "table" and e.__ndxFormId
  if not (pf or ef) then return end
  local PaletteFX = req("src.render.PaletteFX")
  if not (PaletteFX and PaletteFX.monPal) then return end
  if pf and not (battle.showPlayerBack or battle.safari or battle.demo) then
    out[2] = PaletteFX.monPal(battle.data, pf) or out[2]
  end
  if ef and not battle.showEnemyTrainer then
    out[3] = PaletteFX.monPal(battle.data, ef) or out[3]
  end
end

-- one set of wraps for the run; each asks the copy installed last
local function installReaders()
  local Sound = req("src.core.Sound")
  if Sound and type(Sound.playCry) == "function" then
    local hub = rawget(Sound, "__ndxFormCry")
    if not hub then
      hub = {}
      rawset(Sound, "__ndxFormCry", hub)
      local cry = Sound.playCry
      Sound.playCry = function(data, species, ...)
        return cry(data, hub.as and hub.as(species) or species, ...)
      end
      if type(Sound.playMoveCry) == "function" then
        local moveCry = Sound.playMoveCry
        Sound.playMoveCry = function(data, species, ...)
          return moveCry(data, hub.as and hub.as(species) or species, ...)
        end
      end
    end
    hub.as = B.cryAs
  end
  local BattleState = req("src.battle.BattleState")
  if BattleState and type(BattleState.sgbBattlePals) == "function" then
    local hub = rawget(BattleState, "__ndxFormPals")
    if not hub then
      hub = {}
      rawset(BattleState, "__ndxFormPals", hub)
      local pals = BattleState.sgbBattlePals
      BattleState.sgbBattlePals = function(self)
        local out = pals(self)
        if type(out) == "table" and hub.palettes then pcall(hub.palettes, self, out) end
        return out
      end
    end
    hub.palettes = B.palettes
  end
end

-- opts: { mod, require, forms = function() -> core, log, fx = src/forms/fx_gb.lua (installed) }
function B.install(opts)
  state.require, state.forms, state.log, state.fx = opts.require, opts.forms, opts.log, opts.fx
  state.moveId = opts.moveId
  local mod = opts.mod
  pcall(installReaders)
  -- a battle form's HP ends with the battle (every Pokemon it was raised on, a caught one too)
  mod.events:on("battle.ended", function()
    for mon in pairs(state.hpHome) do pcall(lowerHp, mon) end
  end)
  mod.events:on("battle.turn_ended", function(ev)
    if type(ev) == "table" and ev.battle then pcall(B.tick, ev.battle) end
  end)
  -- a form held for the battle is put back on when its Pokemon comes in again
  mod.events:on("battle.battler_switched", function(ev)
    local battle, b = type(ev) == "table" and ev.battle, type(ev) == "table" and ev.battler
    local held = type(battle) == "table" and battle.__ndxForms
    local id = held and type(b) == "table" and b.mon and held[b.mon]
    if id then pcall(B.show, battle, b, id, nil, { scope = "battle" }) end
  end)
  return true
end

B._state = state
return B
