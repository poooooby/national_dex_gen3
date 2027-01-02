-- Red / Blue / Yellow's side of the mechanics layer (src/gen12/mech/core.lua): the adapter a
-- mechanic talks to, and the move_effects record a mechanic becomes.
--
-- Red's battle is src/battle/BattleState.lua: battlers are tables { mon, stages, curTypes,
-- curStats, isPlayer, name, substituteHP, ... } made afresh at every send-out, its text goes into
-- a queue (sayNext), HP bars animate off drainNext, and a move runs through the merged
-- move_effects record (src/battle/EffectRegistry.lua's staged pipeline for a damaging move:
-- gate -> hitCount -> accuracy -> chooseDamage -> afterDamage -> run). Red has one SPECIAL: an Sp.
-- Atk effect is its Special when it attacks, an Sp. Def one when it defends (A:stages maps a
-- change of either to SPECIAL, Sp. Atk's first).
--
-- Our state lives on the battle's own tables, never the party mon (it would be saved): a
-- battler's in battler.__ndx (gone with the battler at a switch), a side's in
-- battle.__ndxSides[side], the field's in battle.__ndxField.

local Red = {}

local RedA = {}
RedA.__index = RedA

local STAGE = { attack = "attack", defense = "defense", speed = "speed", spAtk = "special",
  spDef = "special", special = "special", accuracy = "accuracy", evasion = "evasion" }
local STATUS_OUT = { BRN = "BRN", PAR = "PAR", SLP = "SLP", FRZ = "FRZ" }
local AILMENT = { BURN = "BRN", PARALYSIS = "PAR", POISON = "PSN", TOXIC = "PSN", SLEEP = "SLP",
  FREEZE = "FRZ" }
local WIDTH = 18

-- an 18-column battle text: each line of `text` broken at spaces (Red does not wrap)
function Red.wrap(text)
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
function Red.adapter(battle, deps)
  local A = rawget(battle, "__ndxA")
  if A and A.core == deps.core then return A end
  A = setmetatable({ battle = battle, gen = 1, core = deps.core, deps = deps,
    Strings = deps.require("src.core.Strings"), romText = deps.require("src.core.RomText"),
    MoveEffects = deps.require("src.battle.MoveEffects"),
    StatusRegistry = deps.require("src.battle.StatusRegistry"),
    TypeChart = deps.require("src.battle.TypeChart") }, RedA)
  battle.__ndxA = A
  return A
end

-- ------------------------------------------------------------------ who and where
function RedA:name(b) return b.isPlayer and b.name or self.Strings("Enemy %s", b.name) end
function RedA:foe(b) local bt = self.battle; return b == bt.player and bt.enemy or bt.player end
function RedA:sideName(b) return b.isPlayer and "player" or "enemy" end
function RedA:side(b)
  local name = type(b) == "string" and b or self:sideName(b)
  local sides = rawget(self.battle, "__ndxSides")
  if not sides then sides = { player = {}, enemy = {} }; self.battle.__ndxSides = sides end
  return sides[name]
end
function RedA:field()
  local f = rawget(self.battle, "__ndxField")
  if not f then f = {}; self.battle.__ndxField = f end
  return f
end
function RedA:vol(b)
  local v = rawget(b, "__ndx")
  if not v then v = {}; b.__ndx = v end
  return v
end
function RedA:battlers() return self.battle.player, self.battle.enemy end
function RedA:isWild() return self.battle.kind == "wild" end

-- ------------------------------------------------------------------ facts
function RedA:hp(b) return b.mon.hp or 0 end
function RedA:maxHp(b) return (b.mon.stats and b.mon.stats.hp) or b.mon.hp or 1 end
function RedA:level(b) return b.mon.level or 1 end
function RedA:species(b) return b.mon.species end
function RedA:mon(b) return b.mon end
-- a battle stat before stages: attack / defense / speed / spAtk (the SPECIAL) / spDef (worked out
-- from the species' Sp. Def: core.spDefOf, src/gen12/mech/traits.lua; its stage is ours, kept on
-- the battler, so the SPECIAL's stage is Sp. Atk's)
function RedA:stat(b, s)
  if s == "spDef" and self.core.spDefOf then
    local v = self.core.spDefOf(self, b)
    if v then return v end
  end
  local cur = b.curStats or b.mon.stats or {}
  return cur[STAGE[s] or s] or 1
end
function RedA:stage(b, s)
  if s == "spDef" and self.core.spDefOf then return self:vol(b).spDefStage or 0 end
  return (b.stages and b.stages[STAGE[s] or s]) or 0
end
function RedA:setStage(b, s, v)
  if s == "spDef" and self.core.spDefOf then
    self:vol(b).spDefStage = math.max(-6, math.min(6, v))
    return
  end
  b.stages[STAGE[s] or s] = math.max(-6, math.min(6, v))
end
-- the battler's types now, in modern names (PSYCHIC_TYPE -> PSYCHIC, BIRD -> FLYING)
function RedA:types(b)
  local out = {}
  for _, t in ipairs(b.curTypes or {}) do
    local name = tostring(t):gsub("_TYPE$", "")
    if name == "BIRD" then name = "FLYING" end
    local seen = false
    for _, x in ipairs(out) do if x == name then seen = true end end
    if not seen then out[#out + 1] = name end
  end
  return out
end
function RedA:hasType(b, name)
  for _, t in ipairs(self:types(b)) do if t == name then return true end end
  return false
end
function RedA:setTypes(b, list)
  local Types = self.deps.types
  local out = {}
  for i, t in ipairs(list) do out[i] = Types and Types.cartId(t) or t end
  -- (a single type once, as the species records have it: twice, the chart would count it twice)
  if out[2] == out[1] then out[2] = nil end
  b.curTypes = out
end
-- BRN / PAR / PSN / TOX / SLP / FRZ, or nil
function RedA:status(b)
  local s = b.mon.status
  if s == "PSN" then return b.toxicCounter and "TOX" or "PSN" end
  return STATUS_OUT[s]
end
function RedA:hasSub(b) return b.substituteHP ~= nil end
-- the two-turn move it is in the middle of, or nil
function RedA:charging(b) return b.charging and b.charging.id or nil end
-- (Red counts a turn only when both sides chose a move; the rounds an item, a switch or a failed
-- escape took are counted beside it, `own.round` below)
function RedA:turn() return (self.battle.turnCount or 0) + (rawget(self.battle, "__ndxRounds") or 0) end
function RedA:speed(b) return self.deps.require("src.battle.TurnOrder").effectiveSpeed(b) end
function RedA:record(b) return self.battle.data.pokemon[b.mon.species] end
function RedA:dex(b) local r = self:record(b); return r and (r.baseDex or r.dex) end
function RedA:weight(b)
  local w = self.core:weight(self:record(b), b.mon.species)
  if w and self.core.hooks.weight then w = self.core:fold("weight", w, self, b) end
  return w
end
-- Red's hidden friendship (src/gen12/evolutions.lua keeps it on the mon), else 70
function RedA:friendship(b)
  local bag = b.mon.extra and b.mon.extra.national_dex_gen3
  return (bag and bag.friendship) or 70
end
function RedA:item(b)
  local bag = b.mon.extra and b.mon.extra.national_dex_gen3
  return bag and bag.item or nil
end
-- Red's held item: kept in the mon's mod bag (src/gen12/held_red.lua gives and takes it)
function RedA:setItem(b, id)
  local mon = b.mon or b
  mon.extra = mon.extra or {}
  local bag = mon.extra.national_dex_gen3
  if not bag then bag = {}; mon.extra.national_dex_gen3 = bag end
  bag.item = id
end
function RedA:itemName(id)
  local d = id and self.battle.data.items[id]
  return (d and d.name) or (id and tostring(id):gsub("_", " ")) or ""
end
function RedA:dvs(b) return b.mon.dvs or {} end
-- the battler's moves: { id, pp }
function RedA:moves(b) return b.curMoves or b.mon.moves or {} end
-- the weather (rain / sun / sand / hail / snow): Red has none of its own, so it is all ours
function RedA:weather()
  if self.core.hooks.noWeather and self.core:ask("noWeather", self) then return nil end
  local w = self:field().weather
  return w and w.kind or nil
end
function RedA:setWeather(kind, turns, text)
  self:field().weather = { kind = kind, turns = turns or 5 }
  if text then self:say(text) end
  if self.core.hooks.weatherSet then self.core:fire("weatherSet", self, kind) end
end
function RedA:clearWeather() self:field().weather = nil end
-- does the game run this weather itself (its damage, its turns)?
function RedA:nativeWeather() return false end
-- a move record's priority as Red orders it (src/battle/TurnOrder.lua)
function RedA:basePriority(move)
  if not move then return 0 end
  if move.priority then return move.priority end
  return (move.id == "QUICK_ATTACK" and 1) or (move.id == "COUNTER" and -1) or 0
end
-- one type against another (modern names): x10
function RedA:typeEff(attackType, defendType)
  local Types = self.deps.types
  local a = Types and Types.cartId(attackType) or attackType
  local d = Types and Types.cartId(defendType) or defendType
  return self.TypeChart.effectiveness(a, { d })
end
-- a type (modern name) against the battler: x10 (0, 5, 10, 20 ...)
function RedA:effectiveness(typeName, b)
  local Types = self.deps.types
  local t = Types and Types.cartId(typeName) or typeName
  return self.TypeChart.effectiveness(t, b.curTypes)
end
-- "physical" / "special" (Red: by the move's own category, else its type's)
function RedA:category(move)
  local by = self.core.moveCategory and self.core.moveCategory(move, self.battle)
  if by then return by end
  local c = move.category or self.TypeChart.category(move.type)
  return c == "special" and "special" or "physical"
end
-- another move, used by this one (Nature Power, Assist)
function RedA:callMove(u, t, id) self.battle:performMove(u, t, { id = id, pp = 1 }, true) end
-- the battler's party (mon tables)
function RedA:party(b)
  if b.isPlayer then return self.battle:playerPartyView() or { b.mon } end
  return self.battle.enemyParty or { b.mon }
end
-- the party Pokemon that could come in for this battler (index, mon), or nil
function RedA:replacement(b, random)
  local bt = self.battle
  local party, current
  if b.isPlayer then party, current = bt:playerPartyView() or {}, b.mon
  else
    if bt.kind ~= "trainer" and bt.kind ~= "link" then return nil end
    party, current = bt.enemyParty or {}, b.mon
  end
  local pool = {}
  for i, mon in ipairs(party) do
    if mon ~= current and (mon.hp or 0) > 0 and not mon.isEgg then pool[#pool + 1] = i end
  end
  if #pool == 0 then return nil end
  local i = random and pool[self:rng(#pool) + 1] or pool[1]
  return i, party[i]
end

-- switch this battler out mid-turn for the first (or a random) healthy party Pokemon, Red's way:
-- the withdraw line and animation, then the new battler sent out. opts: random, carry (Baton
-- Pass: stages, Substitute, confusion and our lasting state go with it). Returns whether it did.
local CARRY = { "aquaRing", "ingrain", "magnetRise", "perish", "cursed", "trapped", "statOver" }
function RedA:switchOut(b, opts)
  opts = opts or {}
  local bt = self.battle
  local i, mon = self:replacement(b, opts.random)
  if not mon then return false end
  local BattleState = self.deps.require("src.battle.BattleState")
  local Timing = self.deps.require("src.core.Timing")
  local Runtime = self.deps.require("src.mods.Runtime")
  local carry = opts.carry and {
    stages = b.stages, sub = b.substituteHP, confused = b.confusedTurns,
    ndx = rawget(b, "__ndx") } or nil
  if b.isPlayer then
    bt:sayNextAuto(bt:withdrawText(b.name), Timing.SWITCH_PLAYER_MON)
    bt:queueRetreatAnim()
  else
    bt:sayNext(self:text("%s was withdrawn!", self:name(b)))
  end
  bt:actNext(function()
    local previous = b.isPlayer and bt.player or bt.enemy
    if b.isPlayer then
      bt:restoreMimicked(bt.player)
      bt.player = BattleState.makeBattler(bt.data, mon, true, bt.game.save)
    else
      bt.enemyIndex = i
      bt.enemy = BattleState.makeBattler(bt.data, mon, false)
      bt.participants = {}
    end
    local now = b.isPlayer and bt.player or bt.enemy
    if carry then
      for k, v in pairs(carry.stages or {}) do now.stages[k] = v end
      now.substituteHP, now.confusedTurns = carry.sub, carry.confused
      if carry.ndx then
        local v = self:vol(now)
        for _, key in ipairs(CARRY) do v[key] = carry.ndx[key] end
      end
    end
    local foe = b.isPlayer and bt.enemy or bt.player
    if foe then foe.trappingTurns, foe.trapMove = nil, nil end
    bt:syncSides()
    Runtime.emit("battle.battler_switched", { battle = bt, side = b.isPlayer and bt.sides[1] or bt.sides[2],
      battler = now, previous = previous })
    bt:markParticipant()
    if now.isPlayer then
      bt.sendingOut = true
      bt:sayNextAuto(bt:sendOutText(now.name))
      bt:queueSendOutAnim(false)
    else
      bt:sayNext(self:text("%s sent out %s!", (bt.trainer and bt.trainer.name) or "The foe", now.name))
      bt:startGrowIn(now)
    end
  end)
  return true
end

-- `run` once a Pokemon that comes in is out (`ev`: battle.battler_switched, which Red gives before
-- its "sent out" line): a row behind the rows the switch queues, in the order asked for. A
-- trainer's next Pokemon after a knock-out: behind the player's own switch too, the row after it.
function RedA:afterSendOut(ev, run)
  local bt, b = self.battle, ev.battler
  local queue, v = bt.queue, self:vol(b)
  if v.arriving then v.arriving[#v.arriving + 1] = run return end
  if type(queue) ~= "table" then return run() end
  local list = { run }
  v.arriving = list
  local at = math.min(bt.nextInsert or 0, #queue) + 1
  local prev = ev.previous
  if bt.kind == "trainer" and not b.isPlayer and prev and self:hp(prev) <= 0 and queue[at] and queue[at].fn then at = at + 1 end
  table.insert(queue, at, { fn = function()
    v.arriving = nil
    for i = 1, #list do list[i]() end
  end })
end
-- as b comes in (`ev`): is the Pokemon facing it about to be replaced, or not out yet itself
function RedA:foeComing(b, ev)
  local o, prev = self:foe(b), ev.previous
  if not o then return false end
  if self:vol(o).arriving then return true end
  return self:hp(o) <= 0 and prev ~= nil and self:hp(prev) <= 0 and self:replacement(o) ~= nil
end

-- the move this battler chose this turn (battle.turn_started), or nil
function RedA:chosen(b)
  local c = self:field().chosen
  return c and c[self:sideName(b)] or nil
end
function RedA:lastMove(b) return b.lastMove end
function RedA:moveDef(id) return self.battle.data.moves[id] end
function RedA:moveType(m) return (tostring(m.type or ""):gsub("_TYPE$", "")) end

-- ------------------------------------------------------------------ chance
function RedA:rng(n) return self.battle.rng(0, (n or 256) - 1) end
function RedA:chance(pct)
  pct = tonumber(pct) or 100
  local f = self:field()
  if f.mover and self.core.hooks.chanceScale then pct = self.core:fold("chanceScale", pct, self, f.mover, f.moverMove) end
  if pct >= 100 then return true end
  return self.battle.rng(0, 255) < math.floor(pct * 256 / 100)
end

-- ------------------------------------------------------------------ text
function RedA:text(fmt, ...) return Red.wrap(self.Strings(fmt, ...)) end
-- a line of battle text: into the record's collected messages while one is being built, else
-- straight onto the queue (after the current row; while the battle's opening rows are still
-- queued and none has run, after them: "Go! X!" first, then the entry lines)
function RedA:say(text)
  local sink = rawget(self, "sinkList")
  if sink then sink[#sink + 1] = text
  elseif self.battle.nextInsert == nil and type(self.battle.queue) == "table" then
    table.insert(self.battle.queue, { text = text })
  else self.battle:sayNext(text) end
end
function RedA:sink() self.sinkList = {} end
function RedA:unsink() local s = self.sinkList or {}; self.sinkList = nil; return s end
function RedA:failText() return self.romText(self.battle.data, "_ButItFailedText", "But, it failed!") end

-- ------------------------------------------------------------------ changes
-- stat changes { attack = 1, spAtk = 2, ... } (the Gen 3 `extra` names); opts.from: the foe
-- causing them (Mist and Substitute stop those). Returns whether any landed.
function RedA:stages(b, t, opts)
  opts = opts or {}
  local list = {}
  local split = self.core.spDefOf ~= nil
  local special = (t.spAtk and t.spAtk ~= 0) and t.spAtk or (not split and t.spDef) or nil
  for _, s in ipairs({ "attack", "defense", "speed" }) do
    if t[s] and t[s] ~= 0 then list[#list + 1] = { s, t[s] } end
  end
  if special and special ~= 0 then list[#list + 1] = { "special", special } end
  if split and t.spDef and t.spDef ~= 0 then list[#list + 1] = { "spDef", t.spDef } end
  for _, s in ipairs({ "accuracy", "evasion" }) do
    if t[s] and t[s] ~= 0 then list[#list + 1] = { s, t[s] } end
  end
  local fromFoe = opts.from ~= nil and opts.from ~= b
  local any, rose = false, nil
  for _, c in ipairs(list) do
    local msgs = c[1] == "spDef" and self:spDefStage(b, c[2], fromFoe)
      or self.MoveEffects.changeStage(self.battle, b, c[1], c[2], fromFoe) or {}
    if not msgs.failed then
      any = true
      if c[2] > 0 then rose = rose or {}; rose[c[1] == "special" and "spAtk" or c[1]] = c[2] end
    end
    if not (opts.secondary and msgs.failed) then
      for _, m in ipairs(msgs) do self:say(m) end
    end
  end
  if rose and self.core.hooks.statsRose then self.core:fire("statsRose", self, b, rose) end
  return any
end

-- Sp. Def's own stage (Red's MoveEffects.changeStage knows only the SPECIAL): its lines as the
-- game words a stat change, Mist and a Substitute stopping a foe's drop
function RedA:spDefStage(b, delta, fromFoe)
  local v = self:vol(b)
  local now = v.spDefStage or 0
  local name = self:name(b)
  if fromFoe and delta < 0 and (b.substituteHP or b.mist) then return { failed = true } end
  if (delta > 0 and now >= 6) or (delta < 0 and now <= -6) then
    return { self.Strings("Nothing happened!"), failed = true }
  end
  v.spDefStage = math.max(-6, math.min(6, now + delta))
  local how = delta >= 2 and "greatly rose!" or delta > 0 and "rose!" or delta <= -2 and "greatly fell!" or "fell!"
  return { self.Strings("%s's\nSP. DEF " .. how, name) }
end

-- a status in the `extra` names (BURN, PARALYSIS, POISON, TOXIC, SLEEP, FREEZE, CONFUSION);
-- opts: from, secondary, moveType. Returns whether it landed.
function RedA:ailment(b, name, opts)
  opts = opts or {}
  if name == "CONFUSION" then return self:confuse(b, opts) end
  local s = AILMENT[name]
  if not s then return false end
  -- (the type a status never takes, whatever type the move has: a burn a Fire type's, paralysis an Electric
  -- type's, freezing an Ice type's)
  local proof = self.core.AILMENT_PROOF[s]
  if proof and self:hasType(b, proof) then return false end
  local msgs = self.StatusRegistry.inflict(self.battle, b, s, { secondary = opts.secondary,
    moveType = not proof and opts.moveType or nil, source = opts.source, toxic = name == "TOXIC" or nil,
    from = opts.from or false }) or {}
  for _, m in ipairs(msgs) do self:say(m) end
  if name == "TOXIC" and #msgs > 0 and not b.toxicCounter then b.toxicCounter = 0 end
  return #msgs > 0
end
function RedA:confuse(b, opts)
  if b.confusedTurns or (b.substituteHP and opts and opts.from) then return false end
  if self.core.hooks.blockStatus then
    local r = self.core:ask("blockStatus", self, b, "CONFUSION", opts or {})
    if r then
      if type(r) == "string" and r ~= "" and not (opts and opts.secondary) then self:say(r) end
      return false
    end
  end
  b.confusedTurns = self.battle.rng(2, 5)
  self:say(self.romText(self.battle.data, "_BecameConfusedText", "%s\nbecame confused!", self:name(b)))
  return true
end
function RedA:cure(b) b.mon.status = nil; b.toxicCounter = nil end
function RedA:flinch(b)
  if self.core.hooks.noFlinch and self.core:ask("noFlinch", self, b) then return end
  b.flinched = true
end

-- HP lost to anything but the move's own hit (recoil, hazards, the weather): past a Substitute
function RedA:damage(b, n, opts)
  local mon = b.mon
  n = math.max(0, math.floor(n))
  local dealt = math.min(n, mon.hp)
  mon.hp = mon.hp - dealt
  if dealt > 0 then self.battle:drainNext(b, mon.hp) end
  if opts and opts.text then self:say(opts.text) end
  if mon.hp <= 0 then self.battle:onFaint(b) end
  return dealt
end
function RedA:heal(b, n, opts)
  if self.core.hooks.noHeal and self.core:ask("noHeal", self, b) then return 0 end
  local mon = b.mon
  local before = mon.hp
  mon.hp = math.min(self:maxHp(b), mon.hp + math.max(0, math.floor(n)))
  if mon.hp ~= before then self.battle:drainNext(b, mon.hp) end
  if opts and opts.text then
    self:say(type(opts.text) == "string" and opts.text
      or self.romText(self.battle.data, "_RegainedHealthText", "%s\nregained health!", self:name(b)))
  end
  return mon.hp - before
end
function RedA:drain(u, t, n)
  if self.core.hooks.drainReversed and self.core:ask("drainReversed", self, u, t) then
    self:damage(u, math.max(1, math.floor(n)), { text = self:text("%s sucked up the liquid ooze!", self:name(u)) })
    return 0
  end
  if self:hp(u) >= self:maxHp(u) then return 0 end
  if self.core.hooks.drainHeal then n = self.core:fold("drainHeal", n, self, u) end
  local healed = self:heal(u, n)
  if healed <= 0 then return 0 end
  self:say(self.romText(self.battle.data, "_SuckedHealthText", "Sucked health from\n%s!", self:name(t)))
  return healed
end
function RedA:recoil(u, n)
  if self.core.hooks.noRecoil and self.core:ask("noRecoil", self, u) then return end
  self.battle:applyRecoil(u, math.max(1, math.floor(n)))
end
-- a wild Pokemon leaves the battle (Emergency Exit, Wimp Out)
function RedA:fleeWild(b)
  local bt = self.battle
  if bt.kind ~= "wild" or b.isPlayer then return false end
  self:say(self:text("%s fled!", self:name(b)))
  bt.result, bt.afterQueue = "run", "finish"
  return true
end
-- become a copy of the target as Transform makes it (Imposter): Red's own, picture swap and line
-- queued after the row running (while the battle's opening rows are still queued, after them).
-- Whether it could: not onto a Substitute, nor a copy onto a copy
function RedA:canTransform(u, t)
  return not (t.substituteHP or t.invulnerable or self:vol(t).transformed or self:vol(u).transformed)
end
function RedA:transform(u, t)
  local bt = self.battle
  local opening = bt.nextInsert == nil and type(bt.queue) == "table"
  if opening then bt.nextInsert = #bt.queue end
  local ok, lines = pcall(self.MoveEffects.primary.TRANSFORM_EFFECT, bt, u, t)
  if opening then bt.nextInsert = nil end
  if not ok then error(lines, 0) end
  self:vol(u).transformed = true
  for _, line in ipairs(lines or {}) do self:say(line) end
  return true
end
-- Illusion: the battler shown and named as another party Pokemon (`as`) until undisguise. The
-- name is the battler's own (b.name: every line and the HUD read it), the picture its sprite;
-- the battle's opening rows, queued with the real name, are reworded
local function plain(s) return (s:gsub("[%%%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")) end
function RedA:disguise(b, as)
  local v = self:vol(b)
  local bt = self.battle
  local def = type(as) == "table" and bt.data.pokemon[as.species]
  if v.illusion or not def then return false end
  local name = as.nickname or def.name or tostring(as.species)
  local real = b.name
  v.illusion = { sprite = b.sprite, name = real }
  b.name = name
  b.sprite = bt:speciesSprite(as.species, b.isPlayer) or b.sprite
  if bt.nextInsert == nil and type(bt.queue) == "table" and type(real) == "string" and real ~= "" then
    for _, row in ipairs(bt.queue) do
      if type(row.text) == "string" then row.text = row.text:gsub(plain(real), (name:gsub("%%", "%%%%"))) end
    end
  end
  return true
end
-- the disguise off: the real name now, the picture as the line `fmt` (its %s the real name) shows
function RedA:undisguise(b, fmt)
  local v = self:vol(b)
  local was = v.illusion
  if not was then return false end
  v.illusion = nil
  b.name = was.name
  local bt = self.battle
  if bt.nextInsert ~= nil then bt:actNext(function() b.sprite = was.sprite end) else b.sprite = was.sprite end
  if fmt then self:say(self:text(fmt, self:name(b))) end
  return true
end

-- ------------------------------------------------------------------ the record a mechanic becomes
-- Red runs a status move's record as a "primary" (its messages returned), a damaging one as a
-- "full" record on EffectRegistry.runDamaging's stages.
function Red.record(spec, deps)
  local function adapter(ctx) return Red.adapter(ctx.battle, deps) end
  -- a turn of charging first (Geomancy; Phantom Force vanishes)
  local charge = spec.charge and { invulnerable = spec.charge.vanish or nil } or nil
  if spec.kind == "status" then
    return {
      kind = "primary", accuracyChecked = spec.aimed or nil, charge = charge,
      run = function(ctx)
        local A = adapter(ctx)
        A:sink()
        local okRun, result = pcall(spec.run, A, ctx.user, ctx.target, ctx.move)
        local msgs = A:unsink()
        if not okRun then error(result, 0) end
        if result == false or (result == nil and #msgs == 0) then
          if #msgs == 0 then msgs[1] = A:failText() end
          msgs.failed = true
          if deps.core.track then deps.core.track.failed(A, ctx.user, true) end
        end
        return msgs
      end,
    }
  end

  local record = { kind = "full", charge = charge }
  if spec.fail then
    -- true: "But, it failed!"; a string: that text instead ("" for none)
    record.gate = function(ctx)
      local A = adapter(ctx)
      local r = spec.fail(A, ctx.user, ctx.target, ctx.move)
      if not r then return true end
      if type(r) == "string" then return false, r ~= "" and r or nil end
      return false, A:failText()
    end
  end
  if spec.sureHit then record.neverMiss = true end
  if spec.hits then
    record.hitCount = function(ctx)
      if type(spec.hits) == "number" then return spec.hits end
      return spec.hits(adapter(ctx), ctx.user, ctx.target, ctx.move) or 1
    end
  end
  if spec.fixed or spec.power or spec.crit or spec.stats or spec.type or spec.mult or spec.cap
      or spec.struck then
    record.chooseDamage = function(ctx)
      local A, battle = adapter(ctx), ctx.battle
      local move = ctx.move
      -- it lands: what comes before the damage (the screens broken); a line instead stops it there
      if spec.struck and (A:effectiveness(A:moveType(move), ctx.target) or 10) > 0 then
        local r = spec.struck(A, ctx.user, ctx.target, move)
        if type(r) == "string" then return nil, r ~= "" and r or nil end
      end
      if spec.fixed then
        local mult = A.TypeChart.effectiveness(move.type, ctx.target.curTypes)
        if mult == 0 then return 0, { crit = false, typeMult = 0 } end
        local n = spec.fixed(A, ctx.user, ctx.target, move)
        if not n then return nil, A:failText() end
        return math.max(1, math.floor(n)), { crit = false, typeMult = 10 }
      end
      local m = move
      if spec.power or spec.type then
        m = {}
        for k, v in pairs(move) do m[k] = v end
        if spec.power then
          m.power = math.max(1, math.floor(spec.power(A, ctx.user, ctx.target, move) or move.power))
        end
        if spec.type then
          local t = spec.type(A, ctx.user, ctx.target, move)
          if t then m.type = deps.types and deps.types.cartId(t) or t end
        end
      end
      local crit = spec.crit
      if type(crit) == "function" then crit = crit(A, ctx.user, ctx.target, move) end
      local stats = spec.stats
      if type(stats) == "function" then stats = stats(A, ctx.user, ctx.target, m) end
      local dmg, info = battle:computeDamage(ctx.user, ctx.target, m, { rng = battle.rng,
        forceCrit = crit and true or nil, ndxStats = stats })
      if spec.mult and dmg and dmg > 0 and info and (info.typeMult or 10) > 0 then
        local k = spec.mult(A, ctx.user, ctx.target, m, info)
        if k and k ~= 1 then
          dmg = math.max(1, math.floor(dmg * k))
          -- (a type matchup of the move's own: the battle's "super effective" goes by it)
          if spec.typed then info.typeMult = math.floor((info.typeMult or 10) * k) end
        end
      end
      if spec.cap and dmg and dmg > 0 and not ctx.target.substituteHP then
        local most = spec.cap(A, ctx.user, ctx.target, m)
        if most then dmg = math.max(0, math.min(dmg, most)) end
      end
      return dmg, info
    end
  end
  if spec.onMiss then
    record.onMiss = function(ctx, why) spec.onMiss(adapter(ctx), ctx.user, ctx.target, ctx.move, why) end
  end
  if spec.after then
    record.afterDamage = function(ctx, dealt)
      spec.after(adapter(ctx), ctx.user, ctx.target, ctx.move, tonumber(dealt) or 0)
    end
  end
  if spec.secondary then
    record.run = function(ctx)
      local A = adapter(ctx)
      if ctx.target.substituteHP or ctx.brokeSub then return {} end
      if deps.core.noAdded and deps.core.noAdded(A, ctx.user, ctx.target, ctx.move) then return {} end
      A:sink()
      local ok, err = pcall(spec.secondary, A, ctx.user, ctx.target, ctx.move, ctx.totalDealt or 0)
      local msgs = A:unsink()
      if not ok then error(err, 0) end
      return msgs
    end
  end
  return record
end

-- A process-wide hub (the game's battle classes outlive a load, so their wraps are made once a
-- process) answering for the newest load still here. Each load's part (`own`, the handlers that
-- hold its mechanics core) is held weakly, newest last; the load keeps it alive itself (`keep`,
-- held by its own event listener), so a load that is gone (another game, a closed editor) is not
-- kept alive by the battle classes, and the load before it answers again. Reads go through the
-- hub (hub.gate); a load writes its handlers into `own`.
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
Red._liveHub = liveHub

-- ------------------------------------------------------------------ seams (once per mod load)
-- battle.damage: `ndxStats` (Psyshock, Body Press, Foul Play) puts the stats the move reads into
-- the slots Red's formula reads (the move's category picks SPECIAL or ATTACK / DEFENSE), for the
-- one call.
function Red.installSeams(mod, deps)
  local TypeChart = deps.require("src.battle.TypeChart")
  local core = deps.core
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

  -- every hit: the multipliers the field, abilities and items put on it (core "damageMult"); the most a
  -- strike may take (core "damageCap": Endure, Sturdy) is asked as it lands, in applyDamage below
  mod.hooks:wrap("battle.damage", function(nextFn, c)
    -- a burn that doesn't cut Attack (core "noBurnCut": Guts, Facade), for this one hit
    local u = c and c.user
    local whole = u and c.battle and u.mon and u.mon.status == "BRN" and not (c.opts and c.opts.typeless) and core.hooks.noBurnCut
      and core:ask("noBurnCut", Red.adapter(c.battle, deps), u, c.move)
    local stacks = u and u.statusPenaltyStacks
    if whole then u.statusPenaltyStacks = {} end
    local ran, dmg, info = pcall(nextFn, c)
    if whole then u.statusPenaltyStacks = stacks end
    if not ran then error(dmg, 0) end
    if not (c and c.battle) or (c.opts and c.opts.typeless) then return dmg, info end
    if dmg and dmg > 0 and info and (info.typeMult or 10) > 0 then
      local A = Red.adapter(c.battle, deps)
      if core.hooks.damageMult then
        local k = core:fold("damageMult", 1, A, c.user, c.target, c.move, info)
        if k ~= 1 then dmg = math.max(1, math.floor(dmg * k)) end
      end
    end
    return dmg, info
  end)

  -- a critical hit the field forbids (core "noCrit": Lucky Chant); Red's crit ctx names only the
  -- attacker, so the battle is the one whose turn it is
  mod.hooks:wrap("battle.crit", function(nextFn, c)
    local A = core.lastAdapter
    if A and A.gen == 1 and c and c.attacker then
      if core.hooks.noCrit and core:ask("noCrit", A, c.attacker, A:foe(c.attacker)) then return false end
      if core.hooks.forceCrit and core:ask("forceCrit", A, c.attacker) then return true end
    end
    return nextFn(c)
  end)

  -- a charge turn the field skips (core "skipCharge": Solar Beam in the sun)
  mod.hooks:wrap("battle.charge_required", function(nextFn, c)
    if c and c.battle and core.hooks.skipCharge then
      if core:ask("skipCharge", Red.adapter(c.battle, deps), c.user, c.move) then return false end
    end
    return nextFn(c)
  end)

  -- a status the field or an ability stops (core "blockStatus" -> true or a line to say)
  local StatusRegistry = deps.require("src.battle.StatusRegistry")
  local wrapped = rawget(StatusRegistry, "__ndxMech") ~= nil
  local sHub, sOwn = hubFor(StatusRegistry, "__ndxMech")
  if not wrapped then
    local inflict = StatusRegistry.inflict
    StatusRegistry.inflict = function(battle, target, status, opts)
      if sHub.gate and battle and target and not target.mon.status then
        local ok, r = pcall(sHub.gate, battle, target, status, opts or {})
        if ok and r then return {} end
      end
      -- (the types the game's own checks see for this one call: Corrosion poisons a Poison type)
      local types = sHub.typesFor and battle and target and not target.mon.status
        and select(2, pcall(sHub.typesFor, battle, target, status, opts or {})) or nil
      if type(types) == "table" then
        local had = target.curTypes
        target.curTypes = types
        local r = { pcall(inflict, battle, target, status, opts) }
        target.curTypes = had
        if not r[1] then error(r[2], 0) end
        return r[2]
      end
      return inflict(battle, target, status, opts)
    end
  end
  -- who is giving the status: opts.from, else (Red's own moves name no source) the battler whose
  -- move is landing on this one; false = nobody
  local function sourceOf(battle, target, opts)
    if opts.from ~= nil then return opts.from or nil end
    local cur = rawget(battle, "__ndxCur")
    if cur and cur.target == target and cur.user ~= target then return cur.user end
    return nil
  end
  local function corrodes(A, src) return src and core.hooks.corrodes and core:ask("corrodes", A, src) and true or false end
  sOwn.gate = function(battle, target, status, opts)
    local A = Red.adapter(battle, deps)
    local src = sourceOf(battle, target, opts)
    -- a Steel type is never poisoned (Red's own poison knows only the Poison type; refused as it
    -- refuses a Poison type), but by Corrosion
    if status == "PSN" and A:hasType(target, "STEEL") and not corrodes(A, src) then return true end
    if not core.hooks.blockStatus then return nil end
    local s = (status == "PSN" and opts.toxic) and "TOX" or status
    if opts.from == nil and src then
      local o = {}
      for k, v in pairs(opts) do o[k] = v end
      o.from, opts = src, o
    end
    local r = core:ask("blockStatus", A, target, s, opts)
    if type(r) == "string" and r ~= "" and not opts.secondary then A:say(r) end
    return r
  end
  sOwn.typesFor = function(battle, target, status, opts)
    if status ~= "PSN" then return nil end
    local A = Red.adapter(battle, deps)
    if not (A:hasType(target, "POISON") and corrodes(A, sourceOf(battle, target, opts))) then return nil end
    local Types = deps.types
    local poison = Types and Types.cartId("POISON") or "POISON"
    local out = {}
    for _, t in ipairs(target.curTypes or {}) do
      if t ~= poison and t ~= "POISON" then out[#out + 1] = t end
    end
    if #out == 0 then out[1] = "NORMAL" end
    return out
  end

  -- who moves first: priority and Speed as the field and abilities change them (Core:order)
  mod.hooks:wrap("battle.turn_order", function(nextFn, a, aMove, b, bMove, c)
    local A = core.lastAdapter
    if A and A.gen == 1 and A.battle.player == a then
      local first = core:order(A, a, aMove, b, bMove)
      if first ~= nil then return first end
    end
    return nextFn(a, aMove, b, bMove, c)
  end)

  -- once per process: the end of the turn (core "endTurn", before the field residuals), and a
  -- move stopped before it lands (core "blocks": Protect) through a record whose `perform`
  -- replaces the move's own resolution right after "X used Y!"
  local BattleState = deps.require("src.battle.BattleState")
  local wrappedBS = rawget(BattleState, "__ndxMech") ~= nil
  local hub, own = hubFor(BattleState, "__ndxMech")
  if not wrappedBS then
    local applyFieldResiduals, performMove, effectRecord, applyDamage =
      BattleState.applyFieldResiduals, BattleState.performMove, BattleState.effectRecord, BattleState.applyDamage
    -- a strike of the move running, whatever set its damage (the formula, a fixed amount, a one-hit KO)
    BattleState.applyDamage = function(self, target, dmg, ...)
      local cur = rawget(self, "__ndxCur")
      if hub.followUp and cur and cur.target == target and cur.user ~= target and not target.substituteHP
          and (tonumber(dmg) or 0) > 0 then
        local ok, d = pcall(hub.followUp, self, cur.user, target, cur.moveInst and cur.moveInst.id, dmg)
        if ok and tonumber(d) then dmg = math.max(0, math.min(dmg, d)) end
      end
      return applyDamage(self, target, dmg, ...)
    end
    BattleState.applyFieldResiduals = function(self, ...)
      if hub.endTurn then
        local ok, err = pcall(hub.endTurn, self)
        if not ok and hub.log then hub.log:warn("move mechanics: end of turn failed: %s", tostring(err)) end
      end
      return applyFieldResiduals(self, ...)
    end
    BattleState.performMove = function(self, user, target, moveInst, isCalled)
      -- before the move (core "beforeMove"): stopped with a line (Taunt, Heal Block), or turned
      -- into another (Encore)
      if hub.before and moveInst then
        local okB, r = pcall(hub.before, self, user, target, moveInst, isCalled)
        if okB and type(r) == "table" then
          if r.stop then
            if r.stop ~= "" then self:sayNext(r.stop) end
            return
          end
          if r.inst then moveInst = r.inst end
          if r.user then user, target = r.user, r.target end
        end
      end
      local prev = rawget(self, "__ndxCur")
      self.__ndxCur = { user = user, target = target, moveInst = moveInst, isCalled = isCalled }
      local ok, err = pcall(performMove, self, user, target, moveInst, isCalled)
      self.__ndxCur = prev
      if not ok then error(err, 0) end
      -- after the move (core "afterMove", as Gold's): held items that act once it is over
      if hub.afterMove and moveInst and not isCalled then
        local okA, errA = pcall(hub.afterMove, self, user, target, moveInst.id)
        if not okA and hub.log then hub.log:warn("move mechanics: after a move failed: %s", tostring(errA)) end
      end
    end
    -- a switch the player chose that the field or a move forbids (core "trapped": Mean Look,
    -- Ingrain, No Retreat, Fairy Lock): refused with a line, back to the menu
    -- the foe's free move (an item, a switch, a failed escape) opens a round of its own
    local executeAction = BattleState.executeAction
    if type(executeAction) == "function" then
      BattleState.executeAction = function(self, ...)
        if hub.round then pcall(hub.round, self) end
        return executeAction(self, ...)
      end
    end
    local resolveSwitch = BattleState.resolveSwitch
    BattleState.resolveSwitch = function(self, newMon, ...)
      if hub.trapped and self.player then
        local ok, why = pcall(hub.trapped, self, self.player)
        if ok and why then
          self.phase = "messages"
          self.afterQueue = "menu"
          self:say(why)
          return
        end
      end
      if hub.round then pcall(hub.round, self) end
      return resolveSwitch(self, newMon, ...)
    end
    -- a move that works while its user sleeps (Sleep Talk, Snore): the sleep turn is spent as
    -- usual, then the move runs
    local statusInterrupt = BattleState.statusInterrupt
    BattleState.statusInterrupt = function(self, user, target, selectedId, ...)
      if hub.thaws and user.mon.status == "FRZ" and selectedId then pcall(hub.thaws, self, user, selectedId) end
      local interrupted = statusInterrupt(self, user, target, selectedId, ...)
      if interrupted and hub.sleepMove and user.mon.status == "SLP" and selectedId
          and hub.sleepMove(self, user, selectedId) then
        return false
      end
      return interrupted
    end
    BattleState.effectRecord = function(self, effect)
      local rec = effectRecord(self, effect)
      local cur = rawget(self, "__ndxCur")
      -- Red's own 2-5 hit moves (Fury Attack, Pin Missile...): Skill Link 5, Loaded Dice 4 or 5
      if effect == "TWO_TO_FIVE_ATTACKS_EFFECT" and hub.multiHit and cur and cur.user and rec ~= nil then
        local ok, n = pcall(hub.multiHit, self, cur.user)
        if ok and n then rec = setmetatable({ hitCount = function() return n end }, { __index = rec }) end
      end
      -- Red's own added effects (BURN_SIDE_EFFECT1 ...): none (Sheer Force, Shield Dust), or at
      -- other odds (Serene Grace)
      if hub.added and cur and cur.user and rec ~= nil and rec.run and type(effect) == "string"
          and (effect:find("_SIDE_EFFECT", 1, true) or effect == "TWINEEDLE_EFFECT") then
        local ok, run = pcall(hub.added, self, cur, rec)
        if ok and run then rec = setmetatable({ run = run }, { __index = rec }) end
      end
      if hub.block and cur and rec ~= nil then
        local ok, perform = pcall(hub.block, self, cur, rec)
        if ok and perform then
          return setmetatable({ perform = perform, callsMove = false }, { __index = rec })
        end
      end
      return rec
    end
  end
  own.log = core.log
  -- Red's own follow-up hits (Wrap's turns, Bide's release) go straight to applyDamage: capped
  -- through "damageCap" (Sturdy, Focus Sash, Disguise) and told as "damageDealt" (Rocky Helmet,
  -- the berries), as a move's own hit is
  if not BattleState.__ndxMechFollow then
    BattleState.__ndxMechFollow = true
    for _, name in ipairs({ "continueTrapping", "continueBide" }) do
      local orig = BattleState[name]
      if type(orig) == "function" then
        BattleState[name] = function(self, user, target, ...)
          if not (hub.followUp and type(target) == "table" and target.mon) then return orig(self, user, target, ...) end
          local moveId = name == "continueBide" and "BIDE" or user.trapMove
          local had = rawget(self, "applyDamage")
          local hp0 = target.mon.hp
          self.applyDamage = function(s, t, dmg, ...)
            if t == target then
              local ok, d = pcall(hub.followUp, s, user, target, moveId, dmg)
              if ok and tonumber(d) then dmg = d end
            end
            return BattleState.applyDamage(s, t, dmg, ...)
          end
          local r = { pcall(orig, self, user, target, ...) }
          self.applyDamage = had
          if not r[1] then error(r[2], 0) end
          local dealt = hp0 - (target.mon.hp or 0)
          if dealt > 0 and hub.dealt then pcall(hub.dealt, self, user, target, moveId, dealt) end
          return (unpack or table.unpack)(r, 2)
        end
      end
    end
  end
  own.dealt = function(battle, user, target, moveId, dealt)
    if not core.hooks.damageDealt then return end
    local A = Red.adapter(battle, deps)
    local m = battle.data.moves[moveId] or { id = moveId }
    core:fire("damageDealt", A, { user = user, target = target, move = m, damage = dealt })
  end
  own.followUp = function(battle, user, target, moveId, dmg)
    if not core.hooks.damageCap then return nil end
    local A = Red.adapter(battle, deps)
    local m = battle.data.moves[moveId] or { id = moveId }
    return core:ask("damageCap", A, user, target, m, dmg)
  end
  local function nothing() return {} end
  own.added = function(battle, cur, rec)
    local m = battle.data.moves[cur.moveInst.id]
    if not (m and core.noAdded) then return nil end
    local A = Red.adapter(battle, deps)
    if core.noAdded(A, cur.user, cur.target, m) then return nothing end
    local scale = core:fold("chanceScale", 50, A, cur.user, m) / 50
    if scale == 1 or scale <= 0 then return nil end
    -- (the effect rolls 0-255 and wants a low number: the roll divided is the chance multiplied)
    return function(ctx)
      local rng = battle.rng
      battle.rng = function(a, b, ...)
        local r = rng(a, b, ...)
        if a == 0 and b == 255 then return math.floor(r / scale) end
        return r
      end
      local r = { pcall(rec.run, ctx) }
      battle.rng = rng
      if not r[1] then error(r[2], 0) end
      return r[2]
    end
  end
  own.round = function(battle)
    local A = Red.adapter(battle, deps)
    if A:field().roundOpen then return end
    battle.__ndxRounds = (rawget(battle, "__ndxRounds") or 0) + 1
    core.track.openRound(A)
  end
  own.multiHit = function(battle, user)
    local A = Red.adapter(battle, deps)
    if core.hooks.skillLink and core:ask("skillLink", A, user) then return 5 end
    if core.hooks.loadedDice and core:ask("loadedDice", A, user) then return 4 + A:rng(2) end
    return nil
  end
  -- Red's own recoil (Take Down, Double-Edge, Submission): none for Rock Head / Magic Guard
  local wrappedRecoil = rawget(BattleState, "__ndxRecoil") ~= nil
  local rHub, rOwn = hubFor(BattleState, "__ndxRecoil")
  if not wrappedRecoil then
    local applyRecoil = BattleState.applyRecoil
    BattleState.applyRecoil = function(self, user, recoil, ...)
      if rHub.skip then
        local ok, yes = pcall(rHub.skip, self, user)
        if ok and yes then return end
      end
      local before = type(user) == "table" and type(user.mon) == "table" and user.mon.hp
      local r = applyRecoil(self, user, recoil, ...)
      if rHub.taken and tonumber(before) then pcall(rHub.taken, self, user, before - (user.mon.hp or 0)) end
      return r
    end
  end
  rOwn.skip = function(battle, user)
    return core.hooks.noRecoil and core:ask("noRecoil", Red.adapter(battle, deps), user) or false
  end
  -- the recoil a Pokemon took (core "recoilTaken": White-Striped Basculin counts it)
  rOwn.taken = function(battle, user, n)
    if n > 0 and core.hooks.recoilTaken then core:fire("recoilTaken", Red.adapter(battle, deps), user, n) end
  end
  own.afterMove = function(battle, user, target, moveId)
    if core.hooks.afterMove then core:fire("afterMove", Red.adapter(battle, deps), user, target, moveId) end
  end
  own.before = function(battle, user, target, moveInst, isCalled)
    if not core.hooks.beforeMove then return nil end
    local move = battle.data.moves[moveInst.id]
    if not move then return nil end
    local A = Red.adapter(battle, deps)
    local r = core:ask("beforeMove", A, user, target, move, isCalled)
    if type(r) == "string" then
      core:fire("moveStopped", A, user, target)
      return { stop = r }
    end
    if type(r) == "table" and r.user then
      return { user = r.user, target = r.target, inst = { id = r.id or moveInst.id, pp = 1 } }
    end
    if type(r) == "table" and r.id then
      for _, mv in ipairs(A:moves(user)) do
        if mv.id == r.id then return { inst = mv } end
      end
      return { inst = { id = r.id, pp = 1 } }
    end
    return nil
  end
  own.trapped = function(battle, b)
    if not core.hooks.trapped then return nil end
    local A = Red.adapter(battle, deps)
    local r = core:ask("trapped", A, b)
    if r then return type(r) == "string" and r or A:text("%s can't be switched out!", A:name(b)) end
  end
  own.sleepMove = function(battle, user, id)
    return core:ask("sleepMove", Red.adapter(battle, deps), user, id) and true or false
  end
  -- a frozen Pokemon using a move that thaws it (core "thawsUser") is free before it acts
  own.thaws = function(battle, user, id)
    local A = Red.adapter(battle, deps)
    if core:ask("thawsUser", A, user, id) then
      A:cure(user)
      A:say(A:text("%s thawed out!", A:name(user)))
    end
  end
  own.endTurn = function(battle) core:fire("endTurn", Red.adapter(battle, deps)) end
  own.block = function(battle, cur, rec)
    if not core.hooks.blocks or rec.callsMove then return nil end
    local move = battle.data.moves[cur.moveInst.id]
    if not move or cur.user == cur.target then return nil end
    local aimed = (move.power or 0) > 0 or rec.accuracyChecked or rec.kind == "full"
    if not aimed then return nil end
    local A = Red.adapter(battle, deps)
    local handler = core:ask("blocks", A, cur.user, cur.target, move)
    if not handler then return nil end
    return function(ctx)
      battle:cancelMoveAnim()
      -- ("protected": Protect turned it aside, which is a miss for the move: a crash, half its HP)
      if handler(A, cur.user, cur.target, move) == "protected" then
        core.track.failed(A, cur.user, false)
        if rec.onMiss then rec.onMiss(ctx, "accuracy") end
      end
    end
  end
  local function slotOf(move)
    local category = move.category or TypeChart.category(move.type)
    return category == "special" and "special" or "attack", category == "special" and "special" or "defense"
  end
  -- before the formula, for the one call: an immunity the field gives (core "immune": Magnet
  -- Rise), types a hit ignores (core "dropTypes": Foresight, Smack Down), the move's type this
  -- time (core "moveType": Electrify, Ion Deluge), a battler's stats as moves left them
  -- (A:vol(b).statOver: Power Split, Power Trick), and the stats a move reads (`ndxStats`)
  mod.hooks:wrap("battle.damage", function(nextFn, c)
    if not (c and c.battle) or (c.opts and c.opts.typeless) then return nextFn(c) end
    local want = c.opts and c.opts.ndxStats
    local user, target = c.user, c.target
    local A = Red.adapter(c.battle, deps)
    -- the type it has this time first: what is immune to it goes by that (`ndxType`: the move's own)
    if core.hooks.moveType then
      local t = core:ask("moveType", A, user, c.move)
      if t then
        local m = {}
        for k, v in pairs(c.move) do m[k] = v end
        m.ndxType = A:moveType(c.move)
        m.type = deps.types and deps.types.cartId(t) or t
        c.move = m
      end
    end
    if core.hooks.immune and core:ask("immune", A, user, target, c.move) then
      return 0, { crit = false, typeMult = 0 }
    end
    -- physical / special by the move (option move_split): Red reads the move's own category
    local by = core.moveCategory and core.moveCategory(c.move, c.battle)
    if by and c.move.category ~= by then
      local m = {}
      for k, v in pairs(c.move) do m[k] = v end
      m.category = by
      c.move = m
    end
    local atkSlot, defSlot = slotOf(c.move)
    local saved, types = {}, nil
    local function put(who, slot, from, stat)
      local value = from.curStats[STAGE[stat] or stat]
      if stat == "spDef" and core.spDefOf then value = core.spDefOf(A, from) or value end
      local stage = A:stage(from, stat)
      saved[#saved + 1] = { who, slot, who.curStats[slot], who.stages[slot] }
      who.curStats[slot] = value
      who.stages[slot] = stage
    end
    local function over(who, slot, stat)
      local o = rawget(who, "__ndx") and who.__ndx.statOver
      local v = o and o[stat]
      if v then
        saved[#saved + 1] = { who, slot, who.curStats[slot], who.stages[slot] }
        who.curStats[slot] = v
      end
    end
    -- Infiltrator: the target's screens do not count (Red reads them through opts.screens)
    if core.hooks.infiltrates and core:ask("infiltrates", A, user, target) then
      local o2 = {}
      for k, v in pairs(c.opts or {}) do o2[k] = v end
      o2.screens = false
      c.opts = o2
    end
    local ok, a, b = pcall(function()
      -- a special move meets the target's Sp. Def and Sp. Def stage, not its SPECIAL
      if defSlot == "special" and core.spDefOf then
        local v = core.spDefOf(A, target)
        if v then
          saved[#saved + 1] = { target, "special", target.curStats.special, target.stages.special }
          target.curStats.special = v
          target.stages.special = A:stage(target, "spDef")
        end
      end
      -- Unaware: the other side's stages do not count for this hit
      if core.hooks.ignoreStages then
        if core:ask("ignoreStages", A, target, user) then
          saved[#saved + 1] = { user, atkSlot, user.curStats[atkSlot], user.stages[atkSlot] }
          user.stages[atkSlot] = 0
        end
        if core:ask("ignoreStages", A, user, target) then
          saved[#saved + 1] = { target, defSlot, target.curStats[defSlot], target.stages[defSlot] }
          target.stages[defSlot] = 0
        end
      end
      over(user, atkSlot, atkSlot == "special" and "spAtk" or "attack")
      over(target, defSlot, defSlot == "special" and "spDef" or "defense")
      if want then
        if want.attack then put(user, atkSlot, want.from == "target" and target or user, want.attack) end
        if want.defense then put(target, defSlot, target, want.defense) end
        if want.ignoreDefenseStages then
          saved[#saved + 1] = { target, defSlot, target.curStats[defSlot], target.stages[defSlot] }
          target.stages[defSlot] = 0
        end
      end
      if core.hooks.dropTypes then
        local drop = core:ask("dropTypes", A, user, target, c.move)
        if drop then
          types = target.curTypes
          local keep = {}
          for _, t in ipairs(types or {}) do
            local name = tostring(t):gsub("_TYPE$", "")
            if name == "BIRD" then name = "FLYING" end
            if not drop[name] then keep[#keep + 1] = t end
          end
          if #keep == 0 then keep[1] = deps.types and deps.types.cartId("NORMAL") or "NORMAL" end
          target.curTypes = keep
        end
      end
      return nextFn(c)
    end)
    if types then target.curTypes = types end
    for i = #saved, 1, -1 do
      local s = saved[i]
      s[1].curStats[s[2]], s[1].stages[s[2]] = s[3], s[4]
    end
    if not ok then error(a, 0) end
    return a, b
  end)

  -- a move that never misses this time (core "accuracy" -> true / false: Lock-On)
  -- core "accuracyScale" (Compound Eyes, Hustle) scales the game's own threshold
  local Damage = deps.require("src.battle.Damage")
  local roll
  function roll(nextFn, c)
    if c and c.battle and core.hooks.accuracy then
      local r = core:ask("accuracy", Red.adapter(c.battle, deps), c.user, c.target, c.move)
      if r ~= nil then return r end
    end
    -- the stages this roll takes no notice of (Foresight, Sacred Sword, Unaware), put back after it
    if c and c.battle and not c.__ndxStages and c.user and c.target and c.user.stages and c.target.stages then
      local A = Red.adapter(c.battle, deps)
      local ua, te = c.user.stages.accuracy or 0, c.target.stages.evasion or 0
      local noAcc = ua ~= 0 and core:ask("ignoreStages", A, c.target, c.user)
      local noEva = te ~= 0 and (core:ask("ignoreStages", A, c.user, c.target)
        or (te > 0 and core:ask("ignoreEvasion", A, c.user, c.target, c.move)))
      if noAcc or noEva then
        c.__ndxStages = true
        if noAcc then c.user.stages.accuracy = 0 end
        if noEva then c.target.stages.evasion = 0 end
        local ok, r = pcall(roll, nextFn, c)
        c.user.stages.accuracy, c.target.stages.evasion, c.__ndxStages = ua, te, nil
        if not ok then error(r, 0) end
        return r
      end
    end
    if c and c.battle and core.hooks.accuracyScale and Damage.accuracyThreshold then
      local k = core:fold("accuracyScale", 1, Red.adapter(c.battle, deps), c.user, c.target, c.move)
      if k ~= 1 then
        local acc = Damage.accuracyThreshold(c.ruleset, c.move, c.user, c.target)
        if acc == 256 then return true end
        acc = math.max(0, math.min(256, math.floor(acc * k)))
        if acc >= 256 then return true end
        return (c.rng or love.math.random)(0, 255) < acc
      end
    end
    return nextFn(c)
  end
  -- core "missed" (Blunder Policy) when the roll fails
  mod.hooks:wrap("battle.accuracy", function(nextFn, c)
    local hit = roll(nextFn, c)
    if hit == false and c and c.battle and core.hooks.missed then
      pcall(core.fire, core, "missed", Red.adapter(c.battle, deps), c.user, c.target, c.move)
    end
    return hit
  end)

  -- the game's own end-of-turn damage, put right after it is dealt (it returns its lines, so they
  -- can be taken back): Magic Guard and Poison Heal take none, Heatproof half a burn's; Leech
  -- Seed's drain meets Liquid Ooze, Heal Block and Big Root (core "noIndirect", "drainReversed",
  -- "noHeal", "drainHeal")
  local Status = deps.require("src.battle.Status")
  local wrappedStatus = rawget(Status, "__ndxMech") ~= nil
  local rHub, rOwn = hubFor(Status, "__ndxMech")
  if not wrappedStatus then
    local residualStatus, residualSeed = Status.residualStatus, Status.residualSeed
    Status.residualStatus = function(b, opp, battle, ...)
      local hp0 = type(b) == "table" and b.mon and b.mon.hp
      local msgs = residualStatus(b, opp, battle, ...)
      if rHub.afterStatus and hp0 then
        local ok, r = pcall(rHub.afterStatus, battle, b, hp0)
        if ok and r then return r end
      end
      return msgs
    end
    Status.residualSeed = function(b, opp, battle, ...)
      local hp0 = type(b) == "table" and b.mon and b.mon.hp
      local o0 = type(opp) == "table" and opp.mon and opp.mon.hp
      local msgs = residualSeed(b, opp, battle, ...)
      if rHub.afterSeed and hp0 and o0 then
        local ok, r = pcall(rHub.afterSeed, battle, b, opp, hp0, o0, msgs)
        if ok and r then return r end
      end
      return msgs
    end
  end
  rOwn.afterStatus = function(battle, b, hp0)
    local lost = hp0 - (b.mon.hp or 0)
    if lost <= 0 then return nil end
    local A = Red.adapter(battle, deps)
    local s, id = A:status(b), core.abilityOf and core.abilityOf(A, b)
    if (core.hooks.noIndirect and core:ask("noIndirect", A, b)) or (id == "POISONHEAL" and (s == "PSN" or s == "TOX")) then
      b.mon.hp = hp0
      return {}
    end
    if id == "HEATPROOF" and s == "BRN" then b.mon.hp = hp0 - math.floor(lost / 2) end
    return nil
  end
  rOwn.afterSeed = function(battle, b, opp, hp0, o0, msgs)
    local lost = hp0 - (b.mon.hp or 0)
    if lost <= 0 then return nil end
    local A = Red.adapter(battle, deps)
    if core.hooks.noIndirect and core:ask("noIndirect", A, b) then
      b.mon.hp, opp.mon.hp = hp0, o0
      return {}
    end
    if core.hooks.drainReversed and core:ask("drainReversed", A, opp, b) then
      opp.mon.hp = math.max(0, o0 - lost)
      msgs[#msgs + 1] = A:text("%s sucked up the liquid ooze!", A:name(opp))
      return msgs
    end
    if core.hooks.noHeal and core:ask("noHeal", A, opp) then
      opp.mon.hp = o0
      return msgs
    end
    if core.hooks.drainHeal then
      local want = math.floor(core:fold("drainHeal", lost, A, opp))
      if want > lost then opp.mon.hp = math.min(A:maxHp(opp), opp.mon.hp + (want - lost)) end
    end
    return nil
  end
end

return Red
