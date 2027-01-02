-- Mega Evolution, Ultra Burst, Z-Moves, Terastallization and Primal Reversion in a Red to Crystal
-- battle, over the mechanics layer's adapter (src/gen12/battle/red.lua / gold.lua: the same calls
-- on both games) and the form presenters (src/forms/battle_red.lua / battle_gold.lua).
--
--   Bt = Battle.new(opts)  opts: { mod, generation, require, Core, data = data/gimmicks.lua,
--                                  G = src/gen12/gimmicks/main.lua's, forms = fn -> FormBattle,
--                                  mech = fn -> { core, adapter, deps }, option = fn(key) -> bool,
--                                  moveId = fn(National) -> move id, look = fn(A, b, kind, info)
--                                  -> the form presenter's effect rule | false | nil
--                                  (src/gen12/gimmicks/look.lua), log }
--   Bt.install()           the seams (once a run: hubs on the engine's modules)
--   Bt.offers(battle)      what the player's battler can do this turn: { kind = true }
--   Bt.pending(battle)     the one picked in the move menu (nil: none)
--   Bt.toggle(battle, slot) the next one on offer for that move slot, then none
--   Bt.shown(battle)       what the move menu shows: kind, picked (once a turn: no garbage a frame)
--   Bt.zFor(battle, slot)  the Z-Move that slot becomes, or nil
--   Bt.markOf(battle, b)   "mega" | "ultra" | "primal" | "tera", and the Tera Type
--   Bt.setPlanner(fn)      a trainer mod's planner (exports.gimmicks.setTrainerPlanner)
--   Bt.foeAllowed(kind)    whether trainers may use `kind` now
--
-- The seams: battle.turn_started (the player's move is chosen, neither has moved: the change, its
-- line and look go before both), Red's BattleState.moveDef / Gold's Battle.useMove (the Z-Move in
-- the move's place for that turn; the move's own PP is spent), battle.started and
-- battle.battler_switched (Primal Reversion as Groudon or Kyogre comes in; a Terastallized
-- Pokemon keeps its Tera Type when it comes back in). Never in a link battle: the game sends only
-- the move slot to the other side.
--
-- Turn order: Red orders the turn before the change is made (Gen 6's way: the Mega Evolved speed
-- counts from the next turn); Gold changes the stats at once (Gen 7's way).
local Battle = {}

local OFFERS = { "mega", "ultra", "z", "tera" }
local Z_STATS = { atk = "attack", def = "defense", spa = "spAtk", spd = "spDef", spe = "speed",
  accuracy = "accuracy", evasion = "evasion" }
local Z_ORDER = { "atk", "def", "spa", "spd", "spe", "accuracy", "evasion" }
-- a call's results, kept to hand back after a step of our own
local function packed(...) return { n = select("#", ...), ... } end

function Battle.new(opts)
  local gen, Core, data, G = opts.generation, opts.Core, opts.data or {}, opts.G
  local Bt = {}
  local core = G.core

  local function req(name)
    local ok, m = pcall(opts.require, name)
    return ok and type(m) == "table" and m or nil
  end
  local function mech()
    local ok, m = pcall(opts.mech or function() end)
    return ok and type(m) == "table" and m or nil
  end
  local function adapter(battle)
    local m = mech()
    if not (m and m.adapter and battle) then return nil end
    local ok, A = pcall(m.adapter.adapter, battle, m.deps)
    return ok and A or nil
  end

  -- ---------------------------------------------------------------- the battle's own record
  function Bt.gim(battle)
    local g = rawget(battle, "__ndxGim")
    if not g then
      g = { uses = Core.newUses(), tera = setmetatable({}, { __mode = "k" }),
        own = setmetatable({}, { __mode = "k" }), done = setmetatable({}, { __mode = "k" }) }
      rawset(battle, "__ndxGim", g)
    end
    return g
  end
  local function isLink(battle)
    if gen == 1 then return battle.kind == "link" end
    return battle.linkBattle == true
  end
  local function monOf(b) if gen == 1 then return b and b.mon end return b end
  -- the Pokemon as its Z-Move is asked for: Red keeps the party species on a battler in a battle
  -- form (b.__ndxFormId), so Ultra Necrozma is read through a view with the form's id (kept on the
  -- battler: the fight menu asks each frame)
  local function zMonOf(b)
    local mon = monOf(b)
    if gen ~= 1 or type(b) ~= "table" or type(mon) ~= "table" then return mon end
    local fid = rawget(b, "__ndxFormId")
    if not fid or fid == mon.species then return mon end
    local v = rawget(b, "__ndxGimView")
    if not (v and v.species == fid and getmetatable(v).__index == mon) then
      v = setmetatable({ species = fid }, { __index = mon })
      rawset(b, "__ndxGimView", v)
    end
    return v
  end
  local function playerOf(battle) return battle.player end
  local function playerName(battle)
    if gen == 1 then
      local g = battle.game
      local p = g and g.save and g.save.player
      return p and p.name or ""
    end
    local ok, n = pcall(battle.playerName, battle)
    return ok and n or ""
  end
  local function itemName(id)
    local it = G.byId[id]
    return it and (it.gen2Name or it.name) or tostring(id)
  end
  local function speciesName(battle, id)
    local d = battle.data and battle.data.pokemon and battle.data.pokemon[id]
    return d and d.name or tostring(id)
  end
  local function opt(key) return not opts.option or opts.option(key) ~= false end

  -- (acting: the turn being played. The game counts a turn once its moves are chosen, so what the menu asks
  -- about is for the next one)
  local function ctxOf(battle, A, b, acting)
    local mine = b == playerOf(battle)
    -- (a foe reaches here only with a trainer mod's plan for it: can() asks foePlan first)
    return { side = mine and 0 or 1, player = mine, trainers = not mine, link = isLink(battle), hasKey = G.has,
      option = opt, key = monOf(b), turn = (A and A:turn() or 0) + (acting and 0 or 1) }
  end

  -- ---------------------------------------------------------------- the foe's: a trainer mod's plan
  -- (as on Gen 3, src/gimmicks/gen3.lua: one change for the foe's side, on the plan's Pokemon,
  -- never before the player owns its key item; asked once a battle, kept on the battle)
  local FOE_KINDS = { mega = true, z = true, tera = true }
  local TERA = {}
  for _, t in ipairs((data.tera or {}).types or {}) do TERA[t] = true end
  local planner = nil
  function Bt.setPlanner(fn) planner = type(fn) == "function" and fn or nil end
  function Bt.foeAllowed(kind)
    if not FOE_KINDS[kind] or not opt(Core.OPTION[kind]) then return false end
    return G.has(Core.KEY[kind]) == true
  end
  local function trainerBattle(battle)
    if gen == 1 then return battle.kind == "trainer" end
    return battle.wild == false and type(battle.trainer) == "table"
  end
  local function foePlan(battle)
    local g = Bt.gim(battle)
    if g.foePlan ~= nil then return g.foePlan or nil end
    g.foePlan = false
    if not (planner and trainerBattle(battle)) or isLink(battle) then return nil end
    local tr = battle.trainer or {}
    local info
    if gen == 1 then
      info = { trainerClass = battle.oppClass, trainerId = tonumber(battle.partyIndex) or 1,
        className = tr.className or tr.name, name = tr.personalName or tr.name, double = false }
    else
      info = { trainerClass = tr.classId or tr.class, trainerId = tr.memberId or tr.index or 1,
        className = tr.className, name = tr.name, double = false }
    end
    local ok, r = pcall(planner, info)
    if not ok then
      if opts.log then opts.log:warn("trainer planner: %s", tostring(r)) end
    elseif type(r) == "table" and FOE_KINDS[r.kind] and tonumber(r.slot) and Bt.foeAllowed(r.kind) then
      g.foePlan = { kind = r.kind, slot = tonumber(r.slot), teraType = TERA[r.teraType] and r.teraType or nil }
    end
    return g.foePlan or nil
  end
  Bt.foePlan = foePlan
  -- the foe battler's place in its trainer's party
  local function foeSlot(battle, b)
    local mon = monOf(b)
    for i, m in ipairs(battle.enemyParty or {}) do if m == mon then return i end end
    if gen == 1 and b == battle.enemy then return tonumber(battle.enemyIndex) end
    return nil
  end
  local function trainerName(battle, b)
    if b == playerOf(battle) then return playerName(battle) end
    local tr = battle.trainer or {}
    return tostring(tr.name or "")
  end

  -- the move in a slot: its id and what the core wants to know of it
  local function slotMove(A, b, slot)
    local list = A:moves(b) or {}
    local entry = list[slot]
    local id = type(entry) == "table" and (entry.id or entry.move) or entry
    if not id then return nil end
    local def = A:moveDef(id)
    if not def then return nil end
    local category = (tonumber(def.power) or 0) <= 0 and "status" or (A:category(def) or "physical")
    return id, { type = A:moveType(def), category = category, power = def.power }, entry
  end

  -- ---------------------------------------------------------------- who can
  local function can(battle, A, b, kind, slot, acting)
    if not (b and A) or A:hp(b) <= 0 then return false end
    if b ~= playerOf(battle) then
      local plan = foePlan(battle)
      if not (plan and plan.kind == kind and plan.slot == foeSlot(battle, b)) then return false end
    end
    local g = Bt.gim(battle)
    local mon = monOf(b)
    -- (one change a Pokemon; a Z-Move may still follow one, as on Gen 3: Ultra Necrozma's Light
    -- That Burns the Sky)
    local done = g.done[mon]
    if done and not (kind == "z" and done ~= "z") then return false end
    if not Core.ready(g.uses, kind, ctxOf(battle, A, b, acting)) then return false end
    if kind == "mega" then return core:mega(mon) ~= nil end
    if kind == "ultra" then return core:ultra(mon) ~= nil end
    if kind == "tera" then return true end
    if kind == "z" then
      if slot then
        local id, info = slotMove(A, b, slot)
        return id ~= nil and core:zMove(zMonOf(b), id, info) ~= nil
      end
      for s = 1, 4 do
        local id, info = slotMove(A, b, s)
        if id and core:zMove(zMonOf(b), id, info) then return true end
      end
    end
    return false
  end

  function Bt.offers(battle)
    local A = adapter(battle)
    local b = A and playerOf(battle)
    local out = {}
    if not b or isLink(battle) then return out end
    for _, k in ipairs(OFFERS) do if can(battle, A, b, k) then out[k] = true end end
    return out
  end
  function Bt.pending(battle) return battle and rawget(battle, "__ndxGim") and battle.__ndxGim.pending or nil end
  function Bt.toggle(battle, slot)
    local A = adapter(battle)
    local b = A and playerOf(battle)
    if not b then return nil end
    local g = Bt.gim(battle)
    local past = g.pending == nil
    local nextKind = nil
    for _, k in ipairs(OFFERS) do
      if past and can(battle, A, b, k, k == "z" and slot or nil) then nextKind = k break end
      if k == g.pending then past = true end
    end
    g.pending, g.shownTurn = nextKind, nil
    return nextKind
  end
  -- what the move menu shows (asked every frame: worked out once a turn) -> kind, picked
  function Bt.shown(battle)
    if not battle or isLink(battle) then return nil end
    local g = Bt.gim(battle)
    if g.pending then return g.pending, true end
    local A = adapter(battle)
    local b = A and playerOf(battle)
    if not b then return nil end
    local turn = A:turn()
    if g.shownTurn ~= turn or g.shownFor ~= b then
      g.shownTurn, g.shownFor, g.shownKind = turn, b, false
      for _, k in ipairs(OFFERS) do
        if can(battle, A, b, k) then g.shownKind = k break end
      end
    end
    return g.shownKind or nil, false
  end
  function Bt.zFor(battle, slot)
    local A = adapter(battle)
    local b = A and playerOf(battle)
    if not b then return nil end
    local id, info = slotMove(A, b, slot)
    if not id then return nil end
    local z = core:zMove(zMonOf(b), id, info)
    if z and not z.status and z.id then z.moveId = opts.moveId and opts.moveId(z.num) or z.id end
    return z
  end
  function Bt.markOf(battle, b)
    local g = battle and rawget(battle, "__ndxGim")
    local mon = monOf(b)
    if not (g and mon) then return nil end
    if g.tera[mon] then return "tera", g.tera[mon] end
    return g.done[mon]
  end

  -- ---------------------------------------------------------------- the changes
  -- the form presenter's show, its rows queued in turn order (Red queues only while its rows
  -- play: the turn's are about to)
  local function show(battle, b, id, text, fx)
    local FB = opts.forms and opts.forms()
    if not FB then return false end
    local was = battle.phase
    if gen == 1 then battle.phase = "messages" end
    local ok, r = pcall(FB.show, battle, gen == 1 and b or monOf(b), id, text, { scope = "battle", fx = fx })
    if gen == 1 then battle.phase = was end
    return ok and r
  end
  -- the change's look (cut-in or in place): -> the effect the form presenter plays, false, nil
  local function look(A, b, kind, info)
    if not opts.look then return nil end
    local ok, fx = pcall(opts.look, A, b, kind, info)
    if not ok then
      if opts.log then opts.log:warn("battle gimmick look: %s", tostring(fx)) end
      return nil
    end
    return fx
  end

  -- the new form's ability, as if it had just come in (Mega Charizard Y's Drought, Primal
  -- Kyogre's Primordial Sea): src/gen12/mech/abilities.lua core.reenter
  local function reenter(A, b)
    local m = mech()
    local mc = m and m.core
    if mc and mc.reenter then pcall(mc.reenter, A, b) end
  end
  local function teraTypes(A, b, t)
    if t ~= "STELLAR" then A:setTypes(b, { t }) end
  end

  local function change(battle, A, b, kind, slot)
    local mon = monOf(b)
    local who = A:name(b)
    local trainer = trainerName(battle, b)
    local g = Bt.gim(battle)
    if kind == "tera" then
      local plan = b ~= playerOf(battle) and foePlan(battle) or nil
      -- (the trainer's pick, unless the species' own never changes: Ogerpon, Terapagos)
      local t = (plan and plan.teraType and not core:teraFixed(mon) and plan.teraType)
        or G.teraTypeOf(mon) or "NORMAL"
      A:say(A:text("%s is reacting to %s's %s!", who, trainer, itemName("TERA_ORB")))
      local form = core:teraForm(mon)
      local fx = look(A, b, "tera", { type = t, form = form, item = "TERA_ORB" })
      g.own[mon] = A:types(b)
      g.tera[mon] = t
      local line = A:text("%s Terastallized into the %s-type!", who, t)
      if form then show(battle, b, form, line, fx) else A:say(line) end
      teraTypes(A, b, t)
      if form then reenter(A, b) end
    elseif kind == "z" then
      local id, info = slotMove(A, b, slot)
      local z = id and core:zMove(zMonOf(b), id, info)
      if not z then return false end
      A:say(A:text("%s surrounded itself with its Z-Power!", who))
      look(A, b, "z", { type = z.type, item = z.crystal, zmove = not z.status and z.id or nil })
      if z.status then Bt.zStatus(A, b, z, who) end
      A:say(A:text("%s unleashed its full force Z-Move!", who))
      if not z.status then
        local zid = opts.moveId and opts.moveId(z.num) or z.id
        -- (one a side: both sides' Z-Moves may wait the same turn)
        g.zs = g.zs or {}
        g.zs[mon] = { mon = mon, base = id, zid = zid, power = z.power, entry = select(3, slotMove(A, b, slot)) }
      end
    else
      local row = kind == "mega" and core:mega(mon) or core:ultra(mon)
      if not row then return false end
      if kind == "mega" then
        if row.message == "wish" then
          A:say(A:text("%s's fervent wish has reached %s!", trainer, who))
        else
          A:say(A:text("%s's %s is reacting to %s's %s!", who, itemName(row.stone), trainer, itemName("MEGA_RING")))
        end
      else
        A:say(A:text("Bright light is about to burst out of %s!", who))
      end
      local fx = look(A, b, kind, { form = row.form, item = row.stone or row.item })
      local text
      if kind == "mega" then
        local suffix = tostring(row.form):match("_MEGA_([A-Z])$")
        text = A:text("%s has Mega Evolved into MEGA %s%s!", who, speciesName(battle, row.base), suffix and (" " .. suffix) or "")
      else
        text = A:text("%s regained its true power through Ultra Burst!", who)
      end
      show(battle, b, row.form, text, fx)
      reenter(A, b)
    end
    g.done[mon] = kind
    Core.use(g.uses, kind, ctxOf(battle, A, b, true))
    return true
  end
  Bt.change = change

  -- a status move's Z-Power effect, before the move
  function Bt.zStatus(A, b, z, who)
    local zs = z.status or {}
    local effect = zs.effect
    if effect == "curse" then effect = A:hasType(b, "GHOST") and "heal" or nil end
    if zs.boost then
      -- (the game's own lines: "CHARIZARD's ATTACK rose!")
      local t, any = {}, false
      for _, k in ipairs(Z_ORDER) do
        local n = tonumber(zs.boost[k])
        if n and n > 0 and Z_STATS[k] then t[Z_STATS[k]] = n; any = true end
      end
      if any then A:stages(b, t) end
    elseif effect == "heal" then
      local hp, max = A:hp(b), A:maxHp(b)
      if hp < max then
        A:heal(b, max - hp)
        A:say(A:text("%s restored its HP using its Z-Power!", who))
      end
    elseif effect == "crit2" then
      A:vol(b).zCrit = true
      A:say(A:text("%s boosted its critical-hit ratio using its Z-Power!", who))
    elseif effect == "clearnegativeboost" then
      local any = false
      for _, s in pairs(Z_STATS) do
        if (A:stage(b, s) or 0) < 0 then A:setStage(b, s, 0); any = true end
      end
      if any then A:say(A:text("%s returned its decreased stats to normal using its Z-Power!", who)) end
    elseif effect == "healreplacement" then
      Bt.gim(A.battle).zHeal = true
    end
  end

  -- ---------------------------------------------------------------- the turn
  local function chosenSlot(battle, A, b, action)
    if type(action) ~= "table" then return nil end
    local id
    if gen == 1 then
      if action.kind ~= nil then return nil end
      id = action.id
    else
      if action.kind ~= "move" then return nil end
      id = action.move
    end
    if not id then return nil end
    for i, e in ipairs(A:moves(b) or {}) do
      if e == action or (type(e) == "table" and (e.id or e.move) == id) or e == id then return i end
    end
    return nil
  end

  -- whether a foe's Z-Move is worth its once a battle: a damaging one the target isn't immune to
  local function zWorth(A, b, slot)
    local id, info = slotMove(A, b, slot)
    local z = id and core:zMove(zMonOf(b), id, info)
    if not z or z.status then return false end
    local target = b == A.battle.enemy and playerOf(A.battle) or A.battle.enemy
    local ok, m = pcall(A.effectiveness, A, z.type, target)
    return not (ok and tonumber(m) == 0)
  end

  -- whether the battler's move this turn was not its choice: a two-turn move's second turn, a
  -- rampage, Rollout, Bide, Rage, Encore, a recharge (Red `lockedAction`, read only; Gold the
  -- volatile `vanillaEnemyMove` reads). Such a move is never turned into a Z-Move.
  local function lockedIn(battle, b)
    if gen == 1 then
      if type(battle.lockedAction) ~= "function" then return false end
      local ok, locked = pcall(battle.lockedAction, battle, b)
      return ok and locked ~= nil
    end
    if type(battle.volatile) ~= "function" then return false end
    local ok, v = pcall(battle.volatile, battle, b)
    if not (ok and type(v) == "table") then return false end
    return v.chargeMove ~= nil or v.bideTurns ~= nil or (tonumber(v.encoreTurns) or 0) > 0
      or (tonumber(v.rampageTurns) or 0) > 0 or v.rampageMove ~= nil or (v.rolloutLock ~= nil and v.rolloutLock ~= false)
      or (v.recharge ~= nil and v.recharge ~= false)
  end
  Bt.lockedIn = lockedIn

  -- the foe's turn with its trainer's plan: a Mega Evolution or Terastallization as soon as its
  -- Pokemon is out and attacks, a Z-Move the first turn its chosen move has one worth using (and
  -- chosen: not one the battle made it use)
  local function foeTurn(battle, A, action)
    local plan = foePlan(battle)
    local b = plan and battle.enemy
    if not b then return end
    local slot = chosenSlot(battle, A, b, action)
    if not slot then return end
    local kind = plan.kind
    if kind == "z" and (lockedIn(battle, b) or not zWorth(A, b, slot)) then return end
    if not can(battle, A, b, kind, kind == "z" and slot or nil, true) then return end
    local ok, err = pcall(change, battle, A, b, kind, slot)
    if not ok and opts.log then opts.log:warn("battle gimmick (foe) %s failed: %s", kind, tostring(err)) end
  end

  function Bt.turnStarted(ev)
    local battle = type(ev) == "table" and ev.battle
    if not battle or isLink(battle) then return end
    local A = adapter(battle)
    if not A then return end
    -- (the player's change first, then the foe's)
    local g = rawget(battle, "__ndxGim")
    local kind = g and g.pending
    local b = playerOf(battle)
    if kind and b then
      g.pending = nil
      local slot = chosenSlot(battle, A, b, ev.playerAction)
      if slot and can(battle, A, b, kind, kind == "z" and slot or nil, true) then
        local ok, err = pcall(change, battle, A, b, kind, slot)
        if not ok and opts.log then opts.log:warn("battle gimmick %s failed: %s", kind, tostring(err)) end
      end
    end
    if planner and trainerBattle(battle) then foeTurn(battle, A, ev.enemyAction) end
  end

  -- Primal Reversion (the player's side, as on Gen 3), the Tera Type kept, a Z-Memento's heal: as a
  -- Pokemon comes in
  function Bt.entered(battle, b)
    if not (battle and b) or isLink(battle) then return end
    local A = adapter(battle)
    if not A then return end
    local g = Bt.gim(battle)
    local mon = monOf(b)
    if g.tera[mon] then teraTypes(A, b, g.tera[mon]) end
    if b == playerOf(battle) and g.zHeal then
      g.zHeal = nil
      if A:hp(b) > 0 and A:hp(b) < A:maxHp(b) then
        A:heal(b, A:maxHp(b) - A:hp(b))
        A:say(A:text("The Z-Power healed %s!", A:name(b)))
      end
    end
    if not opt(Core.OPTION.primal) or g.done[mon] then return end
    if b ~= playerOf(battle) and not opts.trainers then return end
    local row = core:primal(mon)
    if not row then return end
    g.done[mon] = "primal"
    local fx = look(A, b, "primal", { form = row.form, item = row.orb, primal = row.base })
    show(battle, b, row.form, A:text("%s's Primal Reversion! It reverted to its primal form!", A:name(b)), fx)
    reenter(A, b)
  end

  -- ---------------------------------------------------------------- the seams
  function Bt.install()
    local mod = opts.mod
    mod.events:on("battle.turn_started", function(ev) Bt.turnStarted(ev) end)
    mod.events:on("battle.started", function(ev)
      local battle = type(ev) == "table" and ev.battle
      if not battle then return end
      rawset(battle, "__ndxGim", nil)
      Bt.entered(battle, battle.player)
      Bt.entered(battle, battle.enemy)
    end)
    mod.events:on("battle.battler_switched", function(ev)
      if type(ev) ~= "table" or not ev.battle then return end
      local b = ev.battler
      if type(b) ~= "table" then
        local side = ev.side
        b = (side == "player" or side == ev.battle.player) and ev.battle.player or ev.battle.enemy
      end
      -- (Red gives the event before its "sent out" line: once the Pokemon is out)
      local A = adapter(ev.battle)
      if A and A.afterSendOut and b == ev.battler then
        A:afterSendOut(ev, function() Bt.entered(ev.battle, b) end)
      else
        Bt.entered(ev.battle, b)
      end
    end)
    mod.events:on("battle.turn_ended", function(ev)
      local g = type(ev) == "table" and ev.battle and rawget(ev.battle, "__ndxGim")
      if g then g.zs = nil end
    end)

    if gen == 1 then
      local BS = req("src.battle.BattleState")
      if BS and not rawget(BS, "__ndxGimmicks") then
        local hub = {}
        rawset(BS, "__ndxGimmicks", hub)
        local moveDef = BS.moveDef
        BS.moveDef = function(self, inst, ...)
          local swap = hub.swap
          if swap then
            local r = swap(self, inst)
            if r then return r end
          end
          return moveDef(self, inst, ...)
        end
        -- (after a Z-Move the battle remembers its base move: Mimic and Mirror Move read it)
        local performMove = BS.performMove
        if type(performMove) == "function" then
          BS.performMove = function(self, user, target, inst, ...)
            local after = hub.after
            if not after then return performMove(self, user, target, inst, ...) end
            local r = packed(performMove(self, user, target, inst, ...))
            pcall(after, self, user, inst)
            return unpack(r, 1, r.n)
          end
        end
      end
      local hub = BS and rawget(BS, "__ndxGimmicks")
      if hub then
        -- (the waiting Z-Move whose move entry this is)
        local function zFor(battle, inst)
          local g = rawget(battle, "__ndxGim")
          if not (g and g.zs and inst ~= nil) then return nil end
          for _, z in pairs(g.zs) do
            if z.entry == inst then return z end
          end
          return nil
        end
        hub.swap = function(battle, inst)
          local z = zFor(battle, inst)
          if not (z and battle.data and battle.data.moves) then return nil end
          return battle.data.moves[z.zid]
        end
        hub.after = function(battle, user, inst)
          local z = zFor(battle, inst)
          if not (z and type(user) == "table") then return end
          local def = battle.data and battle.data.moves and battle.data.moves[z.zid]
          local last = user.lastMove
          if last ~= nil and (last == z.zid or (def and last == def.id)) then user.lastMove = z.base end
        end
      end
    else
      local B2 = req("src.battle.gen2.Battle")
      if B2 and not rawget(B2, "__ndxGimmicks") then
        local hub = {}
        rawset(B2, "__ndxGimmicks", hub)
        local useMove = B2.useMove
        B2.useMove = function(self, attacker, defender, moveId, ...)
          local swap = hub.swap
          if swap then
            local zid = swap(self, attacker, moveId)
            if zid then
              -- (after a Z-Move the battle remembers its base move: Sketch, Mimic, Encore,
              -- Disable and Mirror Move read it)
              local r = packed(useMove(self, attacker, defender, zid, ...))
              if hub.after then pcall(hub.after, self, attacker, zid, moveId) end
              return unpack(r, 1, r.n)
            end
          end
          return useMove(self, attacker, defender, moveId, ...)
        end
      end
      local hub = B2 and rawget(B2, "__ndxGimmicks")
      if hub then
        hub.swap = function(battle, attacker, moveId)
          local g = rawget(battle, "__ndxGim")
          local z = g and g.zs and g.zs[attacker]
          if not (z and not z.used and z.base == moveId) then return nil end
          z.used = true
          -- (the move's own PP: the Z-Move is not in its list, so the game spends none)
          for _, e in ipairs(attacker.moves or {}) do
            if type(e) == "table" and (e.id or e.move) == moveId then
              e.pp = math.max(0, (tonumber(e.pp) or 1) - 1)
              break
            end
          end
          return z.zid
        end
        hub.after = function(battle, attacker, zid, base)
          local okV, v = pcall(battle.volatile, battle, attacker)
          if not (okV and type(v) == "table") then return end
          if v.lastMove == zid then v.lastMove = base end
          if v.lastMoveKept == zid then v.lastMoveKept = base end
          local used = v.usedMoves
          if type(used) == "table" then
            local has = false
            for _, id in ipairs(used) do if id == base then has = true end end
            for i = #used, 1, -1 do
              if used[i] == zid then
                if has then table.remove(used, i) else used[i], has = base, true end
              end
            end
          end
        end
      end
    end
    return true
  end

  return Bt
end

return Battle
