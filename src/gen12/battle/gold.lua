-- Gold / Silver / Crystal's side of the mechanics layer (src/gen12/mech/core.lua): the adapter a
-- mechanic talks to, and the move_effects record a mechanic becomes.
--
-- Gold's battle is src/battle/gen2/Battle.lua: the battlers ARE the mon tables (hp, maxHp, stats
-- with split specials, status "burn" / "paralyze" / "poison" / "toxic" / "sleep" / "freeze"),
-- their volatile state hangs off Battle:volatile(mon) (dropped at a switch and at the end), stat
-- stages are per SIDE (battle.stages[side]), and everything the screen shows is an emitted event
-- (message, damage, heal, stage ...). A move whose effect has a move_effects record with `run` is
-- handed to that run after Protect and the Fly / Dig check (Battle:useMove), so every mechanic is
-- a "primary" record here: it rolls its own accuracy and lands its hits through Battle:hitOnce
-- (the cart's formula, held items, weather, screens; `power` overridable).
--
-- Our state: a battler's in volatile(mon).__ndx (gone with the volatile), a side's in
-- battle.__ndxSides[side], the field's in battle.__ndxField.

local Gold = {}

local GoldA = {}
GoldA.__index = GoldA

local STAGE = { attack = "attack", defense = "defense", speed = "speed", spAtk = "specialAttack",
  spDef = "specialDefense", accuracy = "accuracy", evasion = "evasion" }
local STAT = { attack = "attack", defense = "defense", speed = "speed", spAtk = "specialAttack",
  spDef = "specialDefense" }
local STATUS_OUT = { burn = "BRN", paralyze = "PAR", poison = "PSN", toxic = "TOX", sleep = "SLP",
  freeze = "FRZ" }
local AILMENT = { BURN = "burn", PARALYSIS = "paralyze", POISON = "poison", TOXIC = "toxic",
  SLEEP = "sleep", FREEZE = "freeze", CONFUSION = "confuse" }
local ORDER = { "attack", "defense", "spAtk", "spDef", "speed", "accuracy", "evasion" }
local WIDTH = 18

local function rand(random, n)
  if random then return random(n) end
  return math.random(n) - 1
end

-- 18 columns, the battle text box's width (the cart breaks every line itself)
function Gold.wrap(text)
  local out = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    while #line > WIDTH do
      local cut = line:sub(1, WIDTH + 1):match("^.*() ")
      if not cut or cut <= 1 then cut = WIDTH + 1 end
      out[#out + 1] = line:sub(1, cut - 1)
      line = line:sub(cut):gsub("^ +", "")
    end
    out[#out + 1] = line
  end
  return table.concat(out, "\n")
end

-- the adapter for one battle (kept on it); deps: { require, core, types }
function Gold.adapter(battle, deps)
  local A = rawget(battle, "__ndxA")
  if A and A.core == deps.core then return A end
  A = setmetatable({ battle = battle, gen = 2, core = deps.core, deps = deps,
    Strings = deps.require("src.core.Strings"), Damage = deps.require("src.battle.gen2.Damage") }, GoldA)
  battle.__ndxA = A
  return A
end

-- ------------------------------------------------------------------ who and where
function GoldA:name(b) return self.battle:battlerName(b) end
function GoldA:foe(b) local bt = self.battle; return b == bt.player and bt.enemy or bt.player end
function GoldA:sideName(b) return self.battle:sideOf(b) end
function GoldA:side(b)
  local name = type(b) == "string" and b or self:sideName(b)
  local sides = rawget(self.battle, "__ndxSides")
  if not sides then sides = { player = {}, enemy = {} }; self.battle.__ndxSides = sides end
  return sides[name]
end
function GoldA:field()
  local f = rawget(self.battle, "__ndxField")
  if not f then f = {}; self.battle.__ndxField = f end
  return f
end
function GoldA:vol(b)
  local state = self.battle:volatile(b)
  local v = state.__ndx
  if not v then v = {}; state.__ndx = v end
  return v
end
function GoldA:battlers() return self.battle.player, self.battle.enemy end
function GoldA:isWild() return not self.battle.trainer end

-- ------------------------------------------------------------------ facts
function GoldA:hp(b) return b.hp or 0 end
function GoldA:maxHp(b) return b.maxHp or (b.stats and b.stats.hp) or 1 end
function GoldA:level(b) return b.level or 1 end
function GoldA:species(b) return b.species end
function GoldA:mon(b) return b end
function GoldA:stat(b, s) return (b.stats and b.stats[STAT[s] or s]) or 1 end
function GoldA:stage(b, s)
  local st = self.battle.stages[self:sideName(b)]
  return (st and st[STAGE[s] or s]) or 0
end
function GoldA:setStage(b, s, v)
  self.battle.stages[self:sideName(b)][STAGE[s] or s] = math.max(-6, math.min(6, v))
end
function GoldA:types(b)
  local out = {}
  for _, t in ipairs(self.battle:battlerTypes(b) or {}) do
    local name = tostring(t):gsub("_TYPE$", "")
    local seen = false
    for _, x in ipairs(out) do if x == name then seen = true end end
    if not seen then out[#out + 1] = name end
  end
  return out
end
function GoldA:hasType(b, name)
  for _, t in ipairs(self:types(b)) do if t == name then return true end end
  return false
end
function GoldA:setTypes(b, list)
  local Types = self.deps.types
  local out = {}
  for i, t in ipairs(list) do out[i] = Types and Types.cartId(t) or t end
  if #out == 1 then out[2] = out[1] end
  self:vol(b).types = out
end
function GoldA:status(b) return STATUS_OUT[b.status] end
function GoldA:hasSub(b) return (self.battle:volatile(b).substitute or 0) > 0 end
-- the two-turn move it is in the middle of, or nil
function GoldA:charging(b) return self.battle:volatile(b).chargeMove end
function GoldA:turn() return self.battle.turn or 0 end
function GoldA:speed(b) return self.battle:effectiveSpeed(b) end
function GoldA:record(b) return self.battle.data.pokemon[b.species] end
function GoldA:dex(b) local r = self:record(b); return r and (r.baseDex or r.dex) end
function GoldA:weight(b)
  local w = self.core:weight(self:record(b), b.species)
  if w and self.core.hooks.weight then w = self.core:fold("weight", w, self, b) end
  return w
end
function GoldA:friendship(b) return b.happiness or 70 end
function GoldA:item(b) return b.item end
function GoldA:setItem(b, id) b.item = id end
function GoldA:itemName(id)
  local d = id and self.battle:itemDef(id)
  return (d and d.name) or (id and tostring(id):gsub("_", " ")) or ""
end
function GoldA:dvs(b) return b.dvs or {} end
function GoldA:moves(b) return b.moves or {} end
-- the weather: Gold's own rain / sun / sandstorm (battle.weather: its damage, its turns, its
-- screen), and our hail / snow beside it (one weather at a time)
local NATIVE_WEATHER = { rain = "rain", sun = "sun", sand = "sandstorm" }
local FROM_NATIVE = { rain = "rain", sun = "sun", sandstorm = "sand" }
function GoldA:weather()
  if self.core.hooks.noWeather and self.core:ask("noWeather", self) then return nil end
  local w = FROM_NATIVE[self.battle.weather or ""]
  if w then return w end
  local f = self:field().weather
  return f and f.kind or nil
end
function GoldA:setWeather(kind, turns, text)
  local native = NATIVE_WEATHER[kind]
  if native then
    self:field().weather = nil
    self.battle.weather, self.battle.weatherTurns = native, turns or 5
    self.battle:emit({ kind = "weather", weather = native, text = text })
  else
    self.battle.weather, self.battle.weatherTurns = nil, 0
    self:field().weather = { kind = kind, turns = turns or 5 }
    if text then self:say(text) end
  end
  if self.core.hooks.weatherSet then self.core:fire("weatherSet", self, kind) end
end
function GoldA:clearWeather()
  self.battle.weather, self.battle.weatherTurns = nil, 0
  self:field().weather = nil
end
function GoldA:nativeWeather(kind) return NATIVE_WEATHER[kind] ~= nil end
-- a move record's priority as Gold orders it (by its effect; ours by their own)
function GoldA:basePriority(move)
  if not move then return 0 end
  return self.battle:movePriority(move.id) or 0
end
function GoldA:typeEff(attackType, defendType)
  local Types = self.deps.types
  local a = Types and Types.cartId(attackType) or attackType
  local d = Types and Types.cartId(defendType) or defendType
  return self.Damage.typeMultiplier(a, { d }, nil)
end
function GoldA:effectiveness(typeName, b)
  local Types = self.deps.types
  local t = Types and Types.cartId(typeName) or typeName
  return self.Damage.typeMultiplier(t, self.battle:battlerTypes(b), self.battle:matchupsAgainst(b))
end
function GoldA:category(move)
  local by = self.core.moveCategory and self.core.moveCategory(move, self.battle)
  if by then return by end
  local chart = self.battle.data.type_chart
  return self.Damage.isPhysical(move.type, chart and chart.types) and "physical" or "special"
end
function GoldA:callMove(u, t, id)
  local bt = self.battle
  bt.copyDepth = (bt.copyDepth or 0) + 1
  local ok, err = pcall(bt.useMove, bt, u, t, id)
  bt.copyDepth = bt.copyDepth - 1
  if not ok then error(err, 0) end
end
function GoldA:party(b)
  local bt = self.battle
  if bt:sideOf(b) == "player" then return bt.party or { b } end
  return bt.enemyParty or { b }
end
-- the party Pokemon that could come in for this battler (index, mon), or nil
function GoldA:replacement(b, random)
  local bt = self.battle
  local player = bt:sideOf(b) == "player"
  if not player and not bt.trainer then return nil end
  local party = player and bt.party or bt.enemyParty or {}
  local pool = {}
  for i, mon in ipairs(party) do
    if mon ~= b and (mon.hp or 0) > 0 and not mon.isEgg then pool[#pool + 1] = i end
  end
  if #pool == 0 then return nil end
  local i = random and pool[self:rng(#pool) + 1] or pool[1]
  return i, party[i]
end

-- switch this battler out mid-turn, through Gold's own switch (its events, Spikes, the new
-- side's empty stages); opts: random, carry (Baton Pass: stages and the volatile go with it)
function GoldA:switchOut(b, opts)
  opts = opts or {}
  local bt = self.battle
  local i, mon = self:replacement(b, opts.random)
  if not mon then return false end
  local side = bt:sideOf(b)
  local stages = opts.carry and bt.stages[side] or nil
  local vol = opts.carry and bt:volatile(b) or nil
  local ok
  if side == "player" then ok = bt:switch(i) else ok = bt:switchEnemy(i) end
  if ok and opts.carry then
    local now = side == "player" and bt.player or bt.enemy
    bt.stages[side] = stages
    now.volatile = vol
  end
  return ok and true or false
end
-- as b comes in (battle.battler_switched): is the Pokemon facing it about to be replaced. After a
-- double knock-out it is; so may the player's be as a trainer sends out the next one, when the
-- screen will offer the switch (it plays the "send" event later, and the switch itself comes
-- once everything of the turn has been shown)
function GoldA:foeComing(b)
  local bt = self.battle
  if bt.over then return false end
  local mine = b == bt.player
  if self:hp(self:foe(b)) <= 0 then return (mine and bt.pendingEnemySwitch or not mine and bt.pendingSwitch) and true or false end
  if mine then return false end
  local events = bt.events or {}
  for i = #events, 1, -1 do
    local ev = events[i]
    if ev.kind == "send" and ev.mon == b then
      local hub = ev.replacement and rawget(self.deps.require("src.ui.gen2.BattleState"), "__ndxArrival")
      local screen = hub and hub.screens[bt]
      return screen and screen:shiftOfferAllowed() and true or false
    end
  end
  return false
end
function GoldA:chosen(b)
  local c = self:field().chosen
  return c and c[self:sideName(b)] or nil
end
function GoldA:lastMove(b) return self.battle:volatile(b).lastMove end
function GoldA:moveDef(id) return self.battle:moveDef(id) end
function GoldA:moveType(m) return (tostring(m.type or ""):gsub("_TYPE$", "")) end

-- ------------------------------------------------------------------ chance
function GoldA:rng(n) return rand(self.battle.random, n or 256) end
function GoldA:chance(pct)
  pct = tonumber(pct) or 100
  local f = self:field()
  if f.mover and self.core.hooks.chanceScale then pct = self.core:fold("chanceScale", pct, self, f.mover, f.moverMove) end
  if pct >= 100 then return true end
  return rand(self.battle.random, 256) < math.floor(pct * 256 / 100)
end

-- ------------------------------------------------------------------ text
function GoldA:text(fmt, ...) return Gold.wrap(self.Strings(fmt, ...)) end
function GoldA:say(text) self.battle:emit({ kind = "message", text = text }) end
function GoldA:failText() return self.Strings("But it failed!") end

-- ------------------------------------------------------------------ changes
function GoldA:stages(b, t, opts)
  opts = opts or {}
  local fromFoe = opts.from ~= nil and opts.from ~= b
  local any, rose = false, nil
  for _, s in ipairs(ORDER) do
    local d = t[s]
    if d and d ~= 0 then
      local ok
      if fromFoe then
        ok = self.battle:changeStageAgainstMist(opts.from, b, STAGE[s], d)
      else
        ok = self.battle:changeStage(b, STAGE[s], d)
      end
      if ok then
        any = true
        if d > 0 then rose = rose or {}; rose[s] = d end
      end
    end
  end
  if rose and self.core.hooks.statsRose then self.core:fire("statsRose", self, b, rose) end
  return any
end
function GoldA:ailment(b, name, opts)
  opts = opts or {}
  local s = AILMENT[name]
  if not s then return false end
  if s == "confuse" then return self.battle:applyConfusion(b, nil, opts.from) and true or false end
  -- (the type a status never takes, whatever type the move has: a burn a Fire type's, paralysis an Electric
  -- type's, freezing an Ice type's)
  local proof = self.core.AILMENT_PROOF[STATUS_OUT[s]]
  if proof and self:hasType(b, proof) then return false end
  return self.battle:applyStatus(b, s, opts.from, { secondary = opts.secondary, primary = not opts.secondary,
    moveType = not proof and opts.moveType or nil }) and true or false
end
function GoldA:confuse(b, opts) return self:ailment(b, "CONFUSION", opts) end
function GoldA:cure(b) b.status, b.statusTurns, b.toxicCounter = nil, nil, nil end
function GoldA:flinch(b)
  if self.core.hooks.noFlinch and self.core:ask("noFlinch", self, b) then return end
  if self.battle.flinch then return self.battle:flinch(b) end
  self.battle:volatile(b).flinched = true
end
function GoldA:damage(b, n, opts)
  n = math.max(0, math.floor(n))
  local dealt = math.min(n, b.hp or 0)
  b.hp = (b.hp or 0) - dealt
  if dealt > 0 then
    self.battle:emit({ kind = "damage", side = self:sideName(b), amount = dealt, hp = b.hp, anim = false })
  end
  if opts and opts.text then self:say(opts.text) end
  return dealt
end
function GoldA:heal(b, n, opts)
  if self.core.hooks.noHeal and self.core:ask("noHeal", self, b) then return 0 end
  local healed = self.battle:heal(b, math.max(0, math.floor(n)))
  if opts and opts.text then
    self:say(type(opts.text) == "string" and opts.text or self:text("%s regained health!", self:name(b)))
  end
  return healed
end
function GoldA:drain(u, t, n)
  if self.core.hooks.drainReversed and self.core:ask("drainReversed", self, u, t) then
    self:damage(u, math.max(1, math.floor(n)))
    self:say(self:text("%s sucked up the liquid ooze!", self:name(u)))
    return 0
  end
  if self:hp(u) >= self:maxHp(u) then return 0 end
  if self.core.hooks.noHeal and self.core:ask("noHeal", self, u) then return 0 end
  if self.core.hooks.drainHeal then n = self.core:fold("drainHeal", n, self, u) end
  local healed = self.battle:heal(u, n)
  self:say(self:text("%s's energy was drained!", self:name(t)))
  return healed
end
function GoldA:recoil(u, n)
  if self.core.hooks.noRecoil and self.core:ask("noRecoil", self, u) then return end
  local dealt = self:damage(u, math.max(1, math.floor(n)))
  self:say(self:text("%s is hit with recoil!", self:name(u)))
  local rHub = rawget(self.deps.require("src.battle.gen2.Battle"), "__ndxRecoil")
  if rHub and rHub.taken then pcall(rHub.taken, self.battle, u, dealt) end
end
-- a wild Pokemon leaves the battle (Emergency Exit, Wimp Out)
function GoldA:fleeWild(b)
  local bt = self.battle
  if bt.trainer or bt:sideOf(b) == "player" then return false end
  bt.over, bt.outcome, bt.forcedSwitch = true, "fled", true
  bt:emit({ kind = "run", side = bt:sideOf(b), text = self:text("%s fled!", self:name(b)) })
  return true
end
-- become a copy of the target as Transform makes it (Imposter): Gold's own, so the engine puts
-- the Pokemon back on every way out. Whether it could (not onto a Pokemon that is itself a copy,
-- or out of sight)
function GoldA:canTransform(u, t)
  local tv = self.battle:volatile(t)
  return not (tv.transformed or tv.vanished or (tv.substitute or 0) > 0 or self.battle:volatile(u).transformed)
end
function GoldA:transform(u, t)
  local Battle = self.deps.require("src.battle.gen2.Battle")
  Battle.MOVE_EFFECTS.EFFECT_TRANSFORM(self.battle, u, t)
  return self.battle:volatile(u).transformed == true
end
-- Illusion: the Pokemon named (Battle.monName, every line) and shown (the screen's picture and
-- HUD name) as another party Pokemon (`as`) until undisguise; battle.__ndxIllusion[mon], read by
-- the wraps in Gold.installSeams. The screen keeps the disguise until the line saying it is gone
-- is read (`screen` false then)
function GoldA:disguise(b, as)
  local bt = self.battle
  if type(as) ~= "table" or not as.species then return false end
  local d = rawget(bt, "__ndxIllusion")
  if not d then d = setmetatable({}, { __mode = "k" }); rawset(bt, "__ndxIllusion", d) end
  local Battle = self.deps.require("src.battle.gen2.Battle")
  local hub = rawget(Battle, "__ndxIllusionHub")
  local name = ((hub and hub.monName) or Battle.monName)(bt, as)
  d[b] = { mon = b, species = as.species, shiny = as.shiny, name = name, on = true, screen = true,
    pics = setmetatable({}, { __mode = "k" }) }
  return true
end
function GoldA:undisguise(b, fmt)
  local d = rawget(self.battle, "__ndxIllusion")
  local e = d and d[b]
  if not (e and e.on) then return false end
  e.on = false
  self.battle:emit({ kind = "message", text = fmt and self:text(fmt, self:name(b)) or "", ndxIllusionOff = e })
  return true
end

-- ------------------------------------------------------------------ the record a mechanic becomes
function Gold.record(spec, deps)
  local Strings = deps.require("src.core.Strings")
  return {
    kind = "primary",
    run = function(self, attacker, defender, def, moveId, sureHit)
      local A = Gold.adapter(self, deps)
      local name = self:battlerName(attacker)
      if spec.kind == "status" then
        if spec.aimed and not sureHit and not self:accuracyRoll(def, attacker, defender) then
          self:markMissed()
          A:say(Strings("%s's attack missed!", name))
          return
        end
        local result = spec.run(A, attacker, defender, def)
        if result == false then
          self:markMissed()
          A:say(A:failText())
        elseif result == nil then
          self:markMissed()
        end
        return
      end

      if spec.fail then
        local r = spec.fail(A, attacker, defender, def)
        if r then
          self:markMissed()
          if type(r) ~= "string" then A:say(A:failText()) elseif r ~= "" then A:say(r) end
          return
        end
      end
      if not (sureHit or spec.sureHit) and not self:accuracyRoll(def, attacker, defender) then
        self:markMissed()
        A:say(Strings("%s's attack missed!", name))
        if spec.onMiss then spec.onMiss(A, attacker, defender, def, "accuracy") end
        return
      end
      local count = 1
      if spec.hits then
        count = type(spec.hits) == "number" and spec.hits or (spec.hits(A, attacker, defender, def) or 1)
      end
      -- it lands: what comes before the damage (the screens broken); a line instead stops it there
      if spec.struck and (A:effectiveness(A:moveType(def), defender) or 10) > 0 then
        local r = spec.struck(A, attacker, defender, def)
        if type(r) == "string" then
          self:markMissed()
          if r ~= "" then A:say(r) end
          return
        end
      end
      -- (the strikes after the one that broke a Substitute reach the Pokemon)
      local total, landed, hadSub = 0, 0, true
      for _ = 1, count do
        hadSub = hadSub and A:hasSub(defender)
        if (defender.hp or 0) <= 0 or (attacker.hp or 0) <= 0 then break end
        local dealt, info
        if spec.fixed then
          local mult = A.Damage.typeMultiplier(def.type, self:battlerTypes(defender),
            self:matchupsAgainst(defender))
          if mult == 0 then
            self:markMissed()
            A:say(Strings("It doesn't affect\n%s!", self:battlerName(defender)))
            if spec.onMiss then spec.onMiss(A, attacker, defender, def, "immune") end
            return
          end
          local n = spec.fixed(A, attacker, defender, def)
          if not n then
            self:markMissed()
            A:say(A:failText())
            return
          end
          dealt = self:dealDamage(attacker, defender, math.max(1, math.floor(n)), { move = def, moveId = moveId })
        else
          local power
          if spec.power then
            power = math.max(1, math.floor(spec.power(A, attacker, defender, def) or def.power))
          end
          local hitDef = def
          if spec.type then
            local t = spec.type(A, attacker, defender, def)
            if t then
              hitDef = {}
              for k, v in pairs(def) do hitDef[k] = v end
              hitDef.type = deps.types and deps.types.cartId(t) or t
            end
          end
          local crit = spec.crit
          if type(crit) == "function" then crit = crit(A, attacker, defender, def) end
          local stats = spec.stats
          if type(stats) == "function" then stats = stats(A, attacker, defender, hitDef) end
          self.__ndxCalc = { stats = stats, crit = crit, mult = spec.mult, typed = spec.typed, A = A, user = attacker,
            target = defender, def = hitDef,
            cap = spec.cap and not A:hasSub(defender) and spec.cap(A, attacker, defender, def) or nil }
          local ok, a, b = pcall(self.hitOnce, self, attacker, defender, hitDef, { power = power, moveId = moveId })
          self.__ndxCalc = nil
          if not ok then error(a, 0) end
          dealt, info = a, b
          if info and info.effectiveness == 0 then
            if spec.onMiss then spec.onMiss(A, attacker, defender, def, "immune") end
            return
          end
        end
        total = total + (dealt or 0)
        landed = landed + 1
      end
      if count > 1 and landed > 0 then A:say(Strings("Hit %d times!", landed)) end
      if spec.after then spec.after(A, attacker, defender, def, total) end
      if spec.secondary and (defender.hp or 0) > 0 and total > 0 and not hadSub
          and not (deps.core.noAdded and deps.core.noAdded(A, attacker, defender, def)) then
        spec.secondary(A, attacker, defender, def, total)
      end
      self:heldFlinch(attacker, defender, def, total)
    end,
  }
end

-- ------------------------------------------------------------------ seams (once per mod load)
-- battle.crit: a move that always crits (its __ndxCalc.crit). battle.damage: `stats` (Psyshock,
-- Body Press, Foul Play, Sacred Sword) writes the stats the move reads into the slots Gold's
-- formula reads (the move's type picks physical or special), and `mult` scales the finished
-- number (Collision Course).
-- A process-wide hub (Gold's battle classes outlive a load, so their wraps are made once a
-- process) answering for the newest load still here: the same as src/gen12/battle/red.lua's.
-- Each load's part (`own`, the handlers that hold its mechanics core) is held weakly, newest last;
-- the load keeps it alive itself (`keep`, held by its own event listener), so a load that is gone
-- (another game, a closed editor) is not kept alive by the battle classes, and the load before
-- it answers again. Handlers are read through the hub; a load writes its own into `own`. State
-- the wraps keep for one call (`from`, `mover`) is written on the hub itself.
local function liveHub(holder, key, keep)
  local hub = rawget(holder, key)
  if not hub then
    local loads = setmetatable({}, { __mode = "v" })
    hub = setmetatable({ __loads = loads, __top = 0 }, { __index = function(self, k)
      for i = rawget(self, "__top"), 1, -1 do
        local own = loads[i]
        if own then return own[k] end
      end
      return nil
    end })
    rawset(holder, key, hub)
  end
  local own = {}
  local top = rawget(hub, "__top") + 1
  rawset(hub, "__top", top)
  rawget(hub, "__loads")[top] = own
  keep[#keep + 1] = own
  return hub, own
end
Gold._liveHub = liveHub

function Gold.installSeams(mod, deps)
  -- this load's part of the process-wide hubs below, kept alive by this load's own listener
  local keep = {}
  if mod.events and mod.events.on then
    mod.events:on("battle.ended", function() local _ = keep end)
  else
    keep.strong = true                  -- (no event bus: kept for good by the hubs, as before)
  end
  local function hubFor(holder, key)
    local hub, own = liveHub(holder, key, keep)
    if keep.strong then rawset(hub, "__kept", keep) end
    return hub, own
  end
  local Damage = deps.require("src.battle.gen2.Damage")

  -- the formula's inputs with the stats a move reads put in place (copies: the stage tables
  -- are the battle's own)
  local function placeStats(c, want)
    local battle, o = c.battle, c.opts
    local physical = Damage.isPhysical(c.move.type, battle.data.type_chart and battle.data.type_chart.types)
    local atkSlot = physical and "attack" or "specialAttack"
    local defSlot = physical and "defense" or "specialDefense"
    local function stagesOf(mon)
      local copy = {}
      for k, v in pairs(battle.stages[battle:sideOf(mon)] or {}) do copy[k] = v end
      return copy
    end
    if want.attack then
      local from = want.from == "target" and c.target or c.user
      local st = stagesOf(c.user)
      st[atkSlot] = (battle.stages[battle:sideOf(from)] or {})[STAGE[want.attack]] or 0
      o.attacker.stages = st
      o.attacker[atkSlot] = (from.stats or {})[STAT[want.attack]] or o.attacker[atkSlot]
    end
    if want.defense or want.ignoreDefenseStages then
      local st = stagesOf(c.target)
      if want.defense then
        st[defSlot] = (battle.stages[battle:sideOf(c.target)] or {})[STAGE[want.defense]] or 0
        o.defender[defSlot] = (c.target.stats or {})[STAT[want.defense]] or o.defender[defSlot]
      end
      if want.ignoreDefenseStages then st[defSlot] = 0 end
      o.defender.stages = st
    end
  end

  mod.hooks:wrap("battle.crit", function(nextFn, c)
    local calc = c and c.battle and rawget(c.battle, "__ndxCalc")
    if calc and calc.crit then return true end
    -- a critical hit the field forbids (core "noCrit": Lucky Chant)
    if c and c.battle and c.attacker then
      local A = Gold.adapter(c.battle, deps)
      if deps.core.hooks.noCrit and deps.core:ask("noCrit", A, c.attacker, A:foe(c.attacker)) then return false end
      if deps.core.hooks.forceCrit and deps.core:ask("forceCrit", A, c.attacker) then return true end
    end
    return nextFn(c)
  end)
  local core = deps.core
  -- before the formula: an immunity the field gives (core "immune"), types a hit ignores (core
  -- "dropTypes"), the move's type this time (core "moveType"), a battler's stats as moves left
  -- them (A:vol(b).statOver)
  mod.hooks:wrap("battle.damage", function(nextFn, c)
    if not (c and c.battle and c.opts) then return nextFn(c) end
    local A = Gold.adapter(c.battle, deps)
    local o = c.opts
    -- the type it has this time first: what is immune to it goes by that (`ndxType`: the move's own)
    if core.hooks.moveType then
      local t = core:ask("moveType", A, c.user, c.move)
      if t then
        local m = {}
        for k, v in pairs(c.move) do m[k] = v end
        m.ndxType = A:moveType(c.move)
        m.type = deps.types and deps.types.cartId(t) or t
        c.move, o.moveType = m, m.type
      end
    end
    if core.hooks.immune and core:ask("immune", A, c.user, c.target, c.move) then
      return 0, { effectiveness = 0, typeMult = 0 }
    end
    if core.hooks.dropTypes then
      local drop = core:ask("dropTypes", A, c.user, c.target, c.move)
      if drop and o.defender and o.defender.types then
        local keep = {}
        for _, t in ipairs(o.defender.types) do
          if not drop[(tostring(t):gsub("_TYPE$", ""))] then keep[#keep + 1] = t end
        end
        if #keep == 0 then keep[1] = deps.types and deps.types.cartId("NORMAL") or "NORMAL" end
        o.defender.types = keep
      end
    end
    local function over(mon, side, keys)
      local v = mon and mon.volatile and mon.volatile.__ndx
      local s = v and v.statOver
      if s and side then
        for stat, slot in pairs(keys) do if s[stat] then side[slot] = s[stat] end end
      end
    end
    -- Unaware: the other side's stages do not count for this hit (copies: the stage tables are the
    -- battle's own)
    if core.hooks.ignoreStages then
      local function zeroed(st, keys)
        local copy = {}
        for k, v in pairs(st or {}) do copy[k] = v end
        for _, k in ipairs(keys) do copy[k] = 0 end
        return copy
      end
      if o.attacker and core:ask("ignoreStages", A, c.target, c.user) then
        o.attacker.stages = zeroed(o.attacker.stages, { "attack", "specialAttack" })
      end
      if o.defender and core:ask("ignoreStages", A, c.user, c.target) then
        o.defender.stages = zeroed(o.defender.stages, { "defense", "specialDefense", "evasion" })
      end
    end
    -- a burn that doesn't cut Attack (Guts, Facade)
    if o.attacker and o.attacker.attackPenalty and core.hooks.noBurnCut
        and core:ask("noBurnCut", A, c.user, c.move) then
      o.attacker.attackPenalty = nil
    end
    over(c.user, o.attacker, { attack = "attack", spAtk = "specialAttack" })
    over(c.target, o.defender, { defense = "defense", spDef = "specialDefense" })
    -- physical / special by the move (option move_split): Gold picks by type, so the class's
    -- stats go where the type's formula looks
    local by = core.moveCategory and core.moveCategory(c.move, c.battle)
    if by and o.attacker and o.defender then
      local typePhysical = A.Damage.isPhysical(o.moveType or c.move.type, o.types)
      if (by == "physical") ~= typePhysical then
        local function swapped(stages, a, b)
          local copy = {}
          for k, v in pairs(stages or {}) do copy[k] = v end
          copy[a], copy[b] = (stages or {})[b] or 0, (stages or {})[a] or 0
          return copy
        end
        o.attacker.attack, o.attacker.specialAttack = o.attacker.specialAttack, o.attacker.attack
        o.attacker.stages = swapped(o.attacker.stages, "attack", "specialAttack")
        o.defender.defense, o.defender.specialDefense = o.defender.specialDefense, o.defender.defense
        o.defender.stages = swapped(o.defender.stages, "defense", "specialDefense")
        -- the burn's cut and the screen go by the class too, where the formula goes by the type
        local cut = o.attacker.attackPenalty
        if by == "physical" and cut then
          o.attacker.specialAttack = math.max(1, math.floor((o.attacker.specialAttack or 1) * cut[1] / cut[2]))
        end
        o.attacker.attackPenalty = nil
        if c.battle.screenActive and o.screen ~= nil then o.screen = c.battle:screenActive(c.target, by == "physical") end
      end
    end
    return nextFn(c)
  end)
  mod.hooks:wrap("battle.damage", function(nextFn, c)
    local calc = c and c.battle and rawget(c.battle, "__ndxCalc")
    if not calc then
      local dmg, info = nextFn(c)
      -- every hit: the multipliers the field, abilities and items put on it
      if c and c.battle and core.hooks.damageMult and dmg and dmg > 0 then
        local eff = type(info) == "table" and (info.effectiveness or info.typeMult) or 10
        if eff > 0 then
          local A = Gold.adapter(c.battle, deps)
          local k = core:fold("damageMult", 1, A, c.user, c.target, c.move,
            { typeMult = eff, crit = c.opts and c.opts.critical or nil })
          if k ~= 1 then dmg = math.max(1, math.floor(dmg * k)) end
        end
      end
      return dmg, info
    end
    if calc.stats then placeStats(c, calc.stats) end
    local dmg, info = nextFn(c)
    if core.hooks.damageMult and dmg and dmg > 0 then
      local eff = type(info) == "table" and (info.effectiveness or info.typeMult) or 10
      if eff > 0 then
        local k = core:fold("damageMult", 1, calc.A, calc.user, calc.target, c.move or calc.def,
          { typeMult = eff, crit = c.opts and c.opts.critical or nil })
        if k ~= 1 then dmg = math.max(1, math.floor(dmg * k)) end
      end
    end
    if calc.mult and dmg and dmg > 0 then
      local eff = type(info) == "table" and (info.effectiveness or info.typeMult) or 10
      if eff > 0 then
        local k = calc.mult(calc.A, calc.user, calc.target, calc.def, { typeMult = eff })
        if k and k ~= 1 then
          dmg = math.max(1, math.floor(dmg * k))
          -- (a type matchup of the move's own: the battle's "super effective" goes by it)
          if calc.typed and type(info) == "table" then
            local now = math.floor(eff * k)
            info.effectiveness, info.typeMult = now, now
          end
        end
      end
    end
    if calc.cap and dmg then dmg = math.max(0, math.min(dmg, calc.cap)) end
    return dmg, info
  end)

  -- a charge turn the field skips (core "skipCharge": Solar Blade in the sun, Electro Shot in the rain)
  mod.hooks:wrap("battle.charge_required", function(nextFn, c)
    if c and c.battle and core.hooks.skipCharge then
      if core:ask("skipCharge", Gold.adapter(c.battle, deps), c.user, c.move) then return false end
    end
    return nextFn(c)
  end)

  -- once per process (games switch in-process): Gold orders moves by their EFFECT's priority, so
  -- a move on our records answers its own; a type change made by a move (Soak, Burn Up) is the
  -- battler's types until it switches out (volatile(mon).__ndx.types)
  -- a move that never misses this time (core "accuracy": Lock-On)
  local roll
  function roll(nextFn, c)
    if c and c.battle and core.hooks.accuracy then
      local r = core:ask("accuracy", Gold.adapter(c.battle, deps), c.user, c.target, c.move)
      if r ~= nil then return r end
    end
    -- the stages this roll takes no notice of (Foresight, Sacred Sword, Unaware), put back after it
    if c and c.battle and not c.__ndxStages and c.user and c.target and c.battle.stages then
      local A = Gold.adapter(c.battle, deps)
      local us, ts = c.battle.stages[c.battle:sideOf(c.user)], c.battle.stages[c.battle:sideOf(c.target)]
      local ua, te = us and us.accuracy or 0, ts and ts.evasion or 0
      local noAcc = ua ~= 0 and core:ask("ignoreStages", A, c.target, c.user)
      local noEva = te ~= 0 and (core:ask("ignoreStages", A, c.user, c.target)
        or (te > 0 and core:ask("ignoreEvasion", A, c.user, c.target, c.move)))
      if noAcc or noEva then
        c.__ndxStages = true
        if noAcc then us.accuracy = 0 end
        if noEva then ts.evasion = 0 end
        local ok, r = pcall(roll, nextFn, c)
        if us then us.accuracy = ua end
        if ts then ts.evasion = te end
        c.__ndxStages = nil
        if not ok then error(r, 0) end
        return r
      end
    end
    -- core "accuracyScale" (Compound Eyes, Hustle) scales the move's accuracy for this roll
    if c and c.battle and core.hooks.accuracyScale and (c.accuracy or c.accuracyRaw) then
      local k = core:fold("accuracyScale", 1, Gold.adapter(c.battle, deps), c.user, c.target, c.move)
      if k ~= 1 then
        if c.accuracyRaw then c.accuracyRaw = math.max(0, math.min(255, math.floor(c.accuracyRaw * k))) end
        if c.accuracy then c.accuracy = math.max(0, math.min(100, math.floor(c.accuracy * k))) end
      end
    end
    return nextFn(c)
  end
  -- core "missed" (Blunder Policy) when the roll fails
  mod.hooks:wrap("battle.accuracy", function(nextFn, c)
    local hit = roll(nextFn, c)
    if hit == false and c and c.battle and core.hooks.missed then
      pcall(core.fire, core, "missed", Gold.adapter(c.battle, deps), c.user, c.target, c.move)
    end
    return hit
  end)

  -- who moves first: priority and Speed as the field and abilities change them (Core:order)
  mod.hooks:wrap("battle.turn_order", function(nextFn, a, aMove, b, bMove, c)
    local battle = c and c.battle
    if battle and battle.player == a then
      local first = core:order(Gold.adapter(battle, deps), a, aMove, b, bMove)
      if first ~= nil then return first end
    end
    return nextFn(a, aMove, b, bMove, c)
  end)

  local Battle = deps.require("src.battle.gen2.Battle")
  local mechWrapped = rawget(Battle, "__ndxMech") ~= nil
  local hub, own = hubFor(Battle, "__ndxMech")
  if not mechWrapped then
    local movePriority, battlerTypes = Battle.movePriority, Battle.battlerTypes
    local betweenTurnEffects, useMove = Battle.betweenTurnEffects, Battle.useMove
    Battle.movePriority = function(self, moveId, ...)
      local def = moveId and self:moveDef(moveId)
      if def and tostring(def.effect or ""):find("^NDX_M_") then return def.priority or 0 end
      return movePriority(self, moveId, ...)
    end
    Battle.battlerTypes = function(self, mon, ...)
      local v = mon and mon.volatile and mon.volatile.__ndx
      if v and v.types then return v.types end
      return battlerTypes(self, mon, ...)
    end
    -- the end of the turn (core "endTurn"), after Gold's own; then any faint it caused
    Battle.betweenTurnEffects = function(self, ...)
      local a, b = betweenTurnEffects(self, ...)
      if hub.endTurn and not self.over then
        local ok, err = pcall(hub.endTurn, self)
        if not ok and hub.log then hub.log:warn("move mechanics: end of turn failed: %s", tostring(err)) end
        if ((self.player and self.player.hp or 1) <= 0 or (self.enemy and self.enemy.hp or 1) <= 0) then
          self:resolveFaints(true)
        end
      end
      return a, b
    end
    -- the player's switch, refused while a move or the field holds it (core "trapped")
    local switchLocked = Battle.switchLocked
    Battle.switchLocked = function(self, ...)
      if switchLocked(self, ...) then return true end
      if hub.trapped and self.player then
        local ok, r = pcall(hub.trapped, self, self.player)
        if ok and r then return true end
      end
      return false
    end
    -- a status the field or an ability stops (core "blockStatus")
    local applyStatus, applyConfusion = Battle.applyStatus, Battle.applyConfusion
    Battle.applyStatus = function(self, mon, status, source, ...)
      if hub.gate and mon and not mon.status and status ~= "confuse" then
        local ok, r = pcall(hub.gate, self, mon, status, source, (...))
        if ok and r then return false end
      end
      -- (who gives it, for the type check below while it runs)
      local was = hub.from
      hub.from = source
      local r = { pcall(applyStatus, self, mon, status, source, ...) }
      hub.from = was
      if not r[1] then error(r[2], 0) end
      return (unpack or table.unpack)(r, 2)
    end
    -- the poison a type refuses (Steel, Poison), given anyway by a Corrosion user
    local refusedByType = Battle.statusRefusedByType
    Battle.statusRefusedByType = function(self, mon, moveType, status, ...)
      if (status == "poison" or status == "toxic") and hub.from and hub.corrodes then
        local ok, yes = pcall(hub.corrodes, self, hub.from)
        if ok and yes then return false end
      end
      if hub.byNature then
        local ok, r = pcall(hub.byNature, self, mon, status)
        if ok and r ~= nil then return r end
      end
      return refusedByType(self, mon, moveType, status, ...)
    end
    Battle.applyConfusion = function(self, mon, turns, source, ...)
      if hub.gate and mon then
        local ok, r = pcall(hub.gate, self, mon, "confuse", source)
        if ok and r then return false end
      end
      return applyConfusion(self, mon, turns, source, ...)
    end
    -- Gold's own added effects: none (Sheer Force, Shield Dust), or at other odds (Serene Grace);
    -- the roll names no attacker, so it is the one moving now
    local effectChanceFailed = Battle.effectChanceFailed
    if type(effectChanceFailed) == "function" then
      Battle.effectChanceFailed = function(self, def, defender, ...)
        if hub.added and def then
          local ok, r = pcall(hub.added, self, def, defender)
          if ok and r == true then return true end
          if ok and type(r) == "table" then def = r end
        end
        return effectChanceFailed(self, def, defender, ...)
      end
    end
    -- the most a strike of a move may take (core "damageCap": Endure, Sturdy), whatever set its damage (the
    -- formula, a fixed amount, a one-hit KO)
    local dealDamage = Battle.dealDamage
    Battle.dealDamage = function(self, attacker, defender, damage, o, ...)
      if hub.cap and attacker and defender and attacker ~= defender and type(o) == "table" and o.move
          and (tonumber(damage) or 0) > 0 then
        local ok, most = pcall(hub.cap, self, attacker, defender, o.move, math.floor(damage))
        if ok and tonumber(most) then damage = math.max(0, math.min(damage, most)) end
      end
      return dealDamage(self, attacker, defender, damage, o, ...)
    end
    -- a frozen Pokemon using a move that thaws it (core "thawsUser") is free before it acts
    local canAct = Battle.canAct
    Battle.canAct = function(self, mon, moveId, ...)
      if hub.thaws and mon and mon.status == "freeze" and moveId then pcall(hub.thaws, self, mon, moveId) end
      return canAct(self, mon, moveId, ...)
    end
    -- after a move (core "afterMove"): what a Protect variant does to the attacker
    Battle.useMove = function(self, attacker, defender, moveId, ...)
      -- before the move (core "beforeMove"): stopped with a line, or another move / user
      if hub.before and attacker and moveId then
        local okB, r = pcall(hub.before, self, attacker, defender, moveId)
        if okB and r ~= nil then
          if type(r) == "string" then
            if r ~= "" then self:emit({ kind = "message", text = r }) end
            return
          end
          if type(r) == "table" then
            if r.id then moveId = r.id end
            if r.user then attacker, defender = r.user, r.target end
          end
        end
      end
      -- Rock Head / Magic Guard: Gold's own recoil moves (Double-Edge, Brave Bird ...) hit plainly,
      -- the move's record swapped for a copy without the recoil effect for the one call
      local moves, swapped = self.data and self.data.moves, nil
      if hub.noRecoil and moves and type(moveId) == "string" and moves[moveId]
          and moves[moveId].effect == "EFFECT_RECOIL_HIT" then
        local okR, yes = pcall(hub.noRecoil, self, attacker)
        if okR and yes then
          swapped = moves[moveId]
          local copy = {}
          for k, v in pairs(swapped) do copy[k] = v end
          copy.effect = "EFFECT_NORMAL_HIT"
          moves[moveId] = copy
        end
      end
      -- something stops it as it lands (core "blocks": a terrain, a guard, a Substitute): it is used all the same
      local stop
      if hub.block and attacker and defender then
        local okS, r = pcall(hub.block, self, attacker, defender, moveId)
        stop = okS and r or nil
      end
      local okU, a, b, c
      if stop then okU, a = pcall(hub.announce, self, attacker, defender, moveId, stop)
      else okU, a, b, c = pcall(useMove, self, attacker, defender, moveId, ...) end
      if swapped then moves[moveId] = swapped end
      if not okU then error(a, 0) end
      if hub.afterMove then
        local ok, err = pcall(hub.afterMove, self, attacker, defender, moveId)
        if not ok and hub.log then hub.log:warn("move mechanics: after a move failed: %s", tostring(err)) end
      end
      return a, b, c
    end
  end
  own.log = core.log
  -- the recoil a Pokemon took (core "recoilTaken": White-Striped Basculin counts it): Gold's own
  -- recoil moves work it out with Effects.recoilDamage as the mover's move lands (the mover from a
  -- useMove wrap); ours go through GoldA:recoil. Once per process.
  local recoilWrapped = rawget(Battle, "__ndxRecoil") ~= nil
  local rHub, rOwn = hubFor(Battle, "__ndxRecoil")
  if not recoilWrapped then
    local okE, Effects = pcall(deps.require, "src.battle.gen2.Effects")
    if okE and type(Effects) == "table" and type(Effects.recoilDamage) == "function" then
      local recoilDamage, useMove = Effects.recoilDamage, Battle.useMove
      Effects.recoilDamage = function(dealt, ...)
        local n = recoilDamage(dealt, ...)
        local m = rHub.mover
        if m and rHub.taken and tonumber(n) then pcall(rHub.taken, m[1], m[2], math.min(n, m[2].hp or 0)) end
        return n
      end
      Battle.useMove = function(self, attacker, ...)
        local was = rHub.mover
        rHub.mover = { self, attacker }
        local r = { pcall(useMove, self, attacker, ...) }
        rHub.mover = was
        if not r[1] then error(r[2], 0) end
        return (unpack or table.unpack)(r, 2)
      end
    end
  end
  -- a bind's damage each turn (core "trapDamage": Binding Band), Battle:tickWrap's 1/16 made more
  -- by the trapper's item; the damage event it emitted made to match. Once per process.
  local trapWrapped = rawget(Battle, "__ndxTrapHub") ~= nil
  local wHub, wOwn
  if trapWrapped or type(Battle.tickWrap) == "function" then wHub, wOwn = hubFor(Battle, "__ndxTrapHub") end
  if wHub and not trapWrapped then
    local tickWrap = Battle.tickWrap
    Battle.tickWrap = function(self, mon, ...)
      local before = type(mon) == "table" and mon.hp
      local r = tickWrap(self, mon, ...)
      if wHub.more and tonumber(before) and mon.hp < before and mon.hp > 0 then pcall(wHub.more, self, mon, before) end
      return r
    end
  end
  if wOwn then
    wOwn.more = function(battle, mon, before)
      if not core.hooks.trapDamage then return end
      local A = Gold.adapter(battle, deps)
      local dealt = before - mon.hp
      local want = math.floor(core:fold("trapDamage", dealt, A, A:foe(mon), mon))
      local extra = math.min(mon.hp, want - dealt)
      if extra <= 0 then return end
      mon.hp = mon.hp - extra
      local evs = battle.events
      for i = #(evs or {}), 1, -1 do
        local ev = evs[i]
        if type(ev) == "table" and ev.kind == "damage" and ev.side == battle:sideOf(mon) then
          ev.amount, ev.hp = (ev.amount or dealt) + extra, mon.hp
          break
        end
      end
    end
  end
  rOwn.taken = function(battle, mon, n)
    if type(mon) == "table" and (tonumber(n) or 0) > 0 and core.hooks.recoilTaken then
      core:fire("recoilTaken", Gold.adapter(battle, deps), mon, n)
    end
  end
  -- Illusion (GoldA:disguise): the name every line reads, and on the screen the picture and the
  -- HUD name of the Pokemon shown (the screen's shown Pokemon may be a stand-in over it). Once per
  -- process; nothing changes for a battle without a disguise.
  if not rawget(Battle, "__ndxIllusionHub") then
    local iHub = {}
    rawset(Battle, "__ndxIllusionHub", iHub)
    local monName = Battle.monName
    iHub.monName = monName
    Battle.monName = function(self, mon, ...)
      local d = type(self) == "table" and rawget(self, "__ndxIllusion")
      local e = d and mon and d[mon]
      if e and e.on then return e.name end
      return monName(self, mon, ...)
    end
    local okS, Screen = pcall(deps.require, "src.ui.gen2.BattleState")
    if okS and type(Screen) == "table" then
      -- the disguise for a Pokemon the screen draws (itself, or a stand-in made over it)
      local function entry(screen, mon)
        local d = type(screen) == "table" and type(screen.battle) == "table" and rawget(screen.battle, "__ndxIllusion")
        if not (d and type(mon) == "table") then return nil end
        local m = mon
        for _ = 1, 3 do
          local e = d[m]
          if e then return e.screen and e or nil end
          local mt = getmetatable(m)
          m = mt and type(mt.__index) == "table" and mt.__index or nil
          if not m then return nil end
        end
        return nil
      end
      local pic, name, advanceQueue = Screen.pic, Screen.name, Screen.advanceQueue
      Screen.pic = function(self, mon, ...)
        local e = entry(self, mon)
        if e then
          local p = e.pics[mon]
          if not p then
            p = setmetatable({ species = e.species, shiny = e.shiny }, { __index = mon })
            e.pics[mon] = p
          end
          mon = p
        end
        return pic(self, mon, ...)
      end
      Screen.name = function(self, mon, ...)
        local e = entry(self, mon)
        if e then return e.name end
        return name(self, mon, ...)
      end
      -- (the line saying the disguise is gone: the screen shows the Pokemon itself from it on)
      Screen.advanceQueue = function(self, ...)
        local ev = type(self.queue) == "table" and self.queue[1]
        if type(ev) == "table" and type(ev.ndxIllusionOff) == "table" then ev.ndxIllusionOff.screen = false end
        return advanceQueue(self, ...)
      end
    end
  end
  -- Entry abilities that waited for the player's answer to the switch offer (GoldA:foeComing,
  -- src/gen12/mech/arrival.lua) act once the turn has been shown and no switch follows, before
  -- the menu opens. Once per process; the hub also knows each battle's screen (weakly).
  local okA, ArrivalScreen = pcall(deps.require, "src.ui.gen2.BattleState")
  if okA and type(ArrivalScreen) == "table" and type(ArrivalScreen.advanceQueue) == "function" then
    local arrivalWrapped = rawget(ArrivalScreen, "__ndxArrival") ~= nil
    local aHub, aOwn = hubFor(ArrivalScreen, "__ndxArrival")
    if not arrivalWrapped then
      rawset(aHub, "screens", setmetatable({}, { __mode = "kv" }))
      local advanceQueue = ArrivalScreen.advanceQueue
      ArrivalScreen.advanceQueue = function(self, ...)
        local bt = self.battle
        if type(bt) == "table" then
          aHub.screens[bt] = self
          if aHub.settle and type(self.queue) == "table" and self.queue[1] == nil and not self.shiftSwitchIndex
              and not bt.over then
            local ok, acted = pcall(aHub.settle, bt)
            if ok and acted then self:pushAll(bt:takeEvents()) end
          end
        end
        return advanceQueue(self, ...)
      end
    end
    aOwn.settle = function(battle)
      return core.settleEntries and battle.player and battle.enemy and core.settleEntries(Gold.adapter(battle, deps))
    end
  end
  local GATE_STATUS = { burn = "BRN", paralyze = "PAR", poison = "PSN", toxic = "TOX", sleep = "SLP",
    freeze = "FRZ", confuse = "CONFUSION" }
  own.corrodes = function(battle, source)
    return core.hooks.corrodes and core:ask("corrodes", Gold.adapter(battle, deps), source) and true or false
  end
  -- the added status of a newer move goes by the Pokemon's own types (a burn and Fire, paralysis and Electric),
  -- where Gold's own moves go by the move's type
  local function newerMove(A)
    local m = A:field().moverMove
    return m ~= nil and core:isNew(m.id)
  end
  own.byNature = function(battle, mon, status)
    if status ~= "burn" and status ~= "freeze" then return nil end
    local A = Gold.adapter(battle, deps)
    if not newerMove(A) or (status == "freeze" and battle.weather == "sun") then return nil end
    return A:hasType(mon, core.AILMENT_PROOF[GATE_STATUS[status]])
  end
  own.gate = function(battle, mon, status, source, opts)
    local A = Gold.adapter(battle, deps)
    if status == "paralyze" and type(opts) == "table" and opts.moveType and A:hasType(mon, "ELECTRIC") and newerMove(A) then
      return true
    end
    -- poison from no move (Toxic Chain, Toxic Spikes, Synchronize: no type for Gold to check):
    -- a Steel or Poison type is spared, but by Corrosion
    if (status == "poison" or status == "toxic") and not (type(opts) == "table" and opts.moveType)
        and (A:hasType(mon, "STEEL") or A:hasType(mon, "POISON")) and not (source and hub.corrodes(battle, source)) then
      return true
    end
    if not core.hooks.blockStatus then return nil end
    local r = core:ask("blockStatus", A, mon, GATE_STATUS[status] or status, { from = source })
    if type(r) == "string" and r ~= "" then A:say(r) end
    return r
  end
  local okFx, GoldEffects = pcall(deps.require, "src.battle.gen2.Effects")
  local ON_HIT = okFx and type(GoldEffects) == "table" and GoldEffects.STAT_CHANGES_ON_HIT or {}
  own.added = function(battle, def, defender)
    if not core.noAdded then return nil end
    local A = Gold.adapter(battle, deps)
    local u = A:field().mover
    if not u then return nil end
    -- (Metal Claw, Ancientpower: the user's own stats, which no Shield Dust stops)
    local change = ON_HIT[def.effect]
    local own = def.effect == "EFFECT_ALL_UP_HIT" or (type(change) == "table" and change[3] == "self")
    if core.noAdded(A, u, not own and defender or nil, def) then return true end
    local scale = core:fold("chanceScale", 50, A, u, def) / 50
    if scale == 1 or scale <= 0 or not tonumber(def.effectChanceRaw) then return nil end
    return setmetatable({ effectChanceRaw = math.min(256, math.floor(def.effectChanceRaw * scale)) }, { __index = def })
  end
  own.trapped = function(battle, mon)
    if not core.hooks.trapped then return nil end
    return core:ask("trapped", Gold.adapter(battle, deps), mon)
  end
  own.before = function(battle, attacker, defender, moveId)
    if not core.hooks.beforeMove then return nil end
    local def = battle:moveDef(moveId)
    if not def then return nil end
    local A = Gold.adapter(battle, deps)
    local r = core:ask("beforeMove", A, attacker, defender, def, (battle.copyDepth or 0) > 0)
    if type(r) == "string" then core:fire("moveStopped", A, attacker, defender) end
    return r
  end
  own.cap = function(battle, attacker, defender, move, damage)
    if not core.hooks.damageCap then return nil end
    local A = Gold.adapter(battle, deps)
    if A:hasSub(defender) then return nil end
    return core:ask("damageCap", A, attacker, defender, move, damage)
  end
  own.thaws = function(battle, mon, moveId)
    local A = Gold.adapter(battle, deps)
    if core:ask("thawsUser", A, mon, moveId) then
      A:cure(mon)
      battle:emit({ kind = "status", side = A:sideName(mon), status = nil })
      A:say(A:text("%s thawed out!", A:name(mon)))
    end
  end
  -- what stops a move aimed at the other side as it lands, or nil. Not in the turn it only charges, nor with no PP
  -- left for it (the game says so)
  local okFx0, Fx0 = pcall(deps.require, "src.battle.gen2.Effects")
  own.block = function(battle, attacker, defender, moveId)
    if not core.hooks.blocks or attacker == defender or (defender.hp or 0) <= 0 then return nil end
    local def = battle:moveDef(moveId)
    if not def or not ((def.power or 0) > 0 or (core.aimedAtFoe and core.aimedAtFoe(def))) then return nil end
    local charging = battle:volatile(attacker).chargeMove == moveId
    if okFx0 and Fx0.CHARGE and Fx0.CHARGE[def.effect] and not charging then return nil end
    local known = battle:findMove(attacker, moveId)
    if known and (known.pp or 0) <= 0 and not charging and (battle.copyDepth or 0) == 0 then return nil end
    return core:ask("blocks", Gold.adapter(battle, deps), attacker, defender, def)
  end
  local Runtime = deps.require("src.mods.Runtime")
  own.announce = function(battle, attacker, defender, moveId, stop)
    local A, def = Gold.adapter(battle, deps), battle:moveDef(moveId)
    local state, called = battle:volatile(attacker), (battle.copyDepth or 0) > 0
    local known = battle:findMove(attacker, moveId)
    if state.chargeMove == moveId then state.chargeMove, state.vanished = nil, nil
    elseif known and not called then known.pp = math.max(0, (known.pp or 1) - 1) end
    if not called then state.lastMove = moveId end
    battle.moveEvent = battle:emit({ kind = "message", text = battle:usedMoveText(attacker, def.name or moveId) })
    if Runtime.wants("battle.move_used") then
      Runtime.emit("battle.move_used", { battle = battle, user = attacker, target = defender, move = def,
        isCalled = called, moveId = moveId, side = battle:sideOf(attacker) })
    end
    battle:markMissed()
    stop(A, attacker, defender, def)
  end
  own.endTurn = function(battle) core:fire("endTurn", Gold.adapter(battle, deps)) end
  own.noRecoil = function(battle, attacker)
    return core.hooks.noRecoil and core:ask("noRecoil", Gold.adapter(battle, deps), attacker) or false
  end
  own.afterMove = function(battle, attacker, defender, moveId)
    if core.hooks.afterMove then
      core:fire("afterMove", Gold.adapter(battle, deps), attacker, defender, moveId)
    end
  end

  -- the game's own end-of-turn damage, decided before it is dealt (it says and shows it as it
  -- goes): Magic Guard and Poison Heal take none, Heatproof half a burn's (worked out against
  -- half its HP); Leech Seed's drain meets Liquid Ooze, Heal Block and Big Root through the heal
  -- it calls (core "noIndirect", "drainReversed", "noHeal", "drainHeal")
  local residWrapped = rawget(Battle, "__ndxMechResid") ~= nil
  local gHub, gOwn = hubFor(Battle, "__ndxMechResid")
  if not residWrapped then
    local tickStatus, tickSeed = Battle.tickStatus, Battle.tickSeedAndCurse
    Battle.tickStatus = function(self, mon, ...)
      local ok, how = false, nil
      if gHub.statusPlan then ok, how = pcall(gHub.statusPlan, self, mon) end
      if ok and how == "skip" then return end
      if ok and how == "half" then
        local had = rawget(mon, "maxHp")
        local max = mon.maxHp or (mon.stats and mon.stats.hp) or 1
        mon.maxHp = math.max(1, math.floor(max / 2))
        local r = { pcall(tickStatus, self, mon, ...) }
        mon.maxHp = had
        if not r[1] then error(r[2], 0) end
        return (unpack or table.unpack)(r, 2)
      end
      return tickStatus(self, mon, ...)
    end
    Battle.tickSeedAndCurse = function(self, mon, ...)
      local ok, plan = false, nil
      if gHub.seedPlan then ok, plan = pcall(gHub.seedPlan, self, mon) end
      if ok and plan == "skip" then return end
      if ok and type(plan) == "function" then
        local had = rawget(self, "heal")
        self.heal = plan
        local r = { pcall(tickSeed, self, mon, ...) }
        self.heal = had
        if not r[1] then error(r[2], 0) end
        return (unpack or table.unpack)(r, 2)
      end
      return tickSeed(self, mon, ...)
    end
  end
  -- Gold's own Spikes and sandstorm: a Pokemon off the ground or immune takes none (Levitate,
  -- Air Balloon, Magnet Rise, Heavy-Duty Boots, Magic Guard; Overcoat, Safety Goggles, the sand
  -- abilities), and the layers laid past Gold's one (src/gen12/mech/field.lua) hit harder
  if not Battle.__ndxMechHazards then
    Battle.__ndxMechHazards = true
    local spikesDamage, tickWeather = Battle.spikesDamage, Battle.tickWeather
    Battle.spikesDamage = function(self, mon, ...)
      local ok, plan = false, nil
      if gHub.spikesPlan then ok, plan = pcall(gHub.spikesPlan, self, mon) end
      if ok and plan == "skip" then return end
      if ok and tonumber(plan) and plan > 1 and type(mon) == "table" then
        -- the game's eighth, worked out against a bigger max HP: a sixth, a quarter
        local had = rawget(mon, "maxHp")
        local max = mon.maxHp or (mon.stats and mon.stats.hp) or 8
        mon.maxHp = math.floor(max * 8 / (plan == 2 and 6 or 4))
        local r = { pcall(spikesDamage, self, mon, ...) }
        mon.maxHp = had
        if not r[1] then error(r[2], 0) end
        return (unpack or table.unpack)(r, 2)
      end
      return spikesDamage(self, mon, ...)
    end
    Battle.tickWeather = function(self, ...)
      local ok, immune = false, nil
      if gHub.sandImmune and self.weather == "sandstorm" then ok, immune = pcall(gHub.sandImmune, self) end
      if not (ok and immune and next(immune)) then return tickWeather(self, ...) end
      -- the game asks the types: an immune Pokemon reads as a Rock type for the one call
      local had = rawget(self, "battlerTypes")
      self.battlerTypes = function(s, m, ...)
        if immune[m] then return { "ROCK" } end
        return Battle.battlerTypes(s, m, ...)
      end
      local r = { pcall(tickWeather, self, ...) }
      self.battlerTypes = had
      if not r[1] then error(r[2], 0) end
      return (unpack or table.unpack)(r, 2)
    end
  end
  gOwn.spikesPlan = function(battle, mon)
    local A = Gold.adapter(battle, deps)
    if (core.grounded and not core.grounded(A, mon)) or (core.hooks.hazardImmune and core:ask("hazardImmune", A, mon))
        or (core.hooks.noIndirect and core:ask("noIndirect", A, mon)) then
      return "skip"
    end
    return A:side(mon).goldSpikes or 1
  end
  local SAND_PROOF = { SANDVEIL = true, SANDRUSH = true, SANDFORCE = true }
  gOwn.sandImmune = function(battle)
    local A = Gold.adapter(battle, deps)
    local out = {}
    for _, mon in ipairs({ battle.player, battle.enemy }) do
      if type(mon) == "table" then
        local id = core.abilityOf and core.abilityOf(A, mon)
        if SAND_PROOF[id or ""] or (core.hooks.weatherImmune and core:ask("weatherImmune", A, mon))
            or (core.hooks.noIndirect and core:ask("noIndirect", A, mon)) then
          out[mon] = true
        end
      end
    end
    return out
  end
  -- Gold's own 2-5 hit moves: Skill Link 5, Loaded Dice 4 or 5 (the count is rolled with no
  -- attacker named: the one moving now, from the before-move hook)
  local Effects2 = deps.require("src.battle.gen2.Effects")
  if not Effects2.__ndxMechMulti then
    Effects2.__ndxMechMulti = true
    local hitCount = Effects2.hitCount
    Effects2.hitCount = function(effect, random, ...)
      if effect == "EFFECT_MULTI_HIT" and gHub.multiHit then
        local ok, n = pcall(gHub.multiHit)
        if ok and n then return n end
      end
      return hitCount(effect, random, ...)
    end
  end
  gOwn.multiHit = function()
    local A = core.moverAdapter
    local u = A and A.gen == 2 and A:field().mover
    if not u then return nil end
    if core.hooks.skillLink and core:ask("skillLink", A, u) then return 5 end
    if core.hooks.loadedDice and core:ask("loadedDice", A, u) then return 4 + A:rng(2) end
    return nil
  end
  -- Gold's own Roar and Whirlwind: Suction Cups, Guard Dog, Ingrain hold on (core "noForceSwitch").
  -- The battle runs the merged record (data.gen2MoveEffects) its lookup hands back
  if not Battle.__ndxMechAnchor and type(Battle.moveEffectRecordFor) == "function" then
    Battle.__ndxMechAnchor = true
    local recordFor = Battle.moveEffectRecordFor
    Battle.moveEffectRecordFor = function(data, effect, ...)
      local rec = recordFor(data, effect, ...)
      if effect == "EFFECT_FORCE_SWITCH" and type(rec) == "table" and type(rec.run) == "function" and gHub.anchored then
        local run = rec.run
        return setmetatable({ run = function(self, attacker, defender, ...)
          if defender then
            local ok, yes = pcall(gHub.anchored, self, defender)
            if ok and yes then
              if self.markMissed then self:markMissed() end
              return
            end
          end
          return run(self, attacker, defender, ...)
        end }, { __index = rec })
      end
      return rec
    end
  end
  gOwn.anchored = function(battle, mon)
    local A = Gold.adapter(battle, deps)
    return core.hooks.noForceSwitch and core:ask("noForceSwitch", A, mon) or false
  end
  gOwn.statusPlan = function(battle, mon)
    local A = Gold.adapter(battle, deps)
    local s, id = A:status(mon), core.abilityOf and core.abilityOf(A, mon)
    if (core.hooks.noIndirect and core:ask("noIndirect", A, mon)) or (id == "POISONHEAL" and (s == "PSN" or s == "TOX")) then
      return "skip"
    end
    if id == "HEATPROOF" and s == "BRN" then return "half" end
    return nil
  end
  gOwn.seedPlan = function(battle, mon)
    local A = Gold.adapter(battle, deps)
    if core.hooks.noIndirect and core:ask("noIndirect", A, mon) then return "skip" end
    if not battle:volatile(mon).leechSeed then return nil end
    local other = mon == battle.player and battle.enemy or battle.player
    local ooze = core.hooks.drainReversed and core:ask("drainReversed", A, other, mon)
    local blocked = core.hooks.noHeal and core:ask("noHeal", A, other)
    local classHeal = Battle.heal
    return function(self, m, amount, ...)
      if m == other then
        if ooze then
          A:damage(other, math.max(1, math.floor(amount)), { text = A:text("%s sucked up the liquid ooze!", A:name(other)) })
          return 0
        end
        if blocked then return 0 end
        if core.hooks.drainHeal then amount = math.floor(core:fold("drainHeal", amount, A, other)) end
      end
      return classHeal(self, m, amount, ...)
    end
  end
end

return Gold
