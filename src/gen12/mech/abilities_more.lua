-- The abilities data/gen12/abilities.lua has no behaviour block for, written out (after
-- src/gen12/mech/abilities.lua, whose abilityOf already answers Neutralizing Gas and a Mold
-- Breaker's target). Today's rules, singles only; the state on A:vol / A:side / A:field.
--
-- Before a move (beforeMove): the move's mover (Serene Grace's chances), a Mold Breaker's target,
-- a snapshot of both sides' stages, statuses and HP; Truant, Damp, status moves the target shrugs off
-- (Good as Gold, Soundproof, Bulletproof, Overcoat), Cursed Body's disabled move.
-- After it (afterMove): what the snapshot shows changed: stat drops (Clear Body and kin, Mirror
-- Armor, Defiant, Competitive), Contrary, Opportunist, Synchronize, Poison Puppeteer, the HP lines
-- (Anger Shell, Berserk, Emergency Exit, Wimp Out), knock-outs (Beast Boost, the Neighs, As One,
-- Innards Out), contact (Mummy, Lingering Aroma, Wandering Spirit, Pickpocket), a hit
-- (Color Change, Cursed Body, Gulp Missile, Sand Spit, Toxic Debris, Magician, Toxic Chain),
-- Pressure's PP, Dancer.
-- Elsewhere: the damage multipliers (the Ruin four, Supreme Overlord, Punk Rock, Sniper, the -ate
-- abilities and Normalize, Protosynthesis / Quark Drive, Aura Break), Disguise and Ice Face,
-- immunities, No Guard, Wonder Skin, Scrappy / Mind's Eye, the trappers, Stall / Quick Draw /
-- Mycelium Might, Unburden, Unaware, Infiltrator, Unseen Fist, Suction Cups / Guard Dog, Sticky
-- Hold, Klutz, the berry ones (Gluttony, Ripen, Cheek Pouch, Cud Chew, Unnerve), Magic Guard, Rock
-- Head, Liquid Ooze, Air Lock / Cloud Nine, Heavy / Light Metal, Serene Grace, Shield Dust, Skill
-- Link, Early Bird, Bad Dreams, the entry ones (Trace, Download, Frisk, Anticipation, Forewarn,
-- Screen Cleaner, Pressure's and Mold Breaker's lines, Zero to Hero), Forecast, Mimicry,
-- Multitype, Hunger Switch, Schooling, Pickup, Honey Gather, Ball Fetch, Run Away, Corrosion
-- (core "corrodes", asked by the games' status code: src/gen12/battle/red.lua / gold.lua),
-- Imposter (the game's own Transform as it comes in), Illusion (named and shown as the party's
-- last Pokemon till a hit: A:disguise / A:undisguise).
-- Also the hidden ones a Pokemon can come by through Skill Swap, Trace or Role Play: Protean,
-- Libero, Magic Bounce, Aroma Veil, Moody, Harvest, Long Reach, Perish Body, Zen Mode.
-- The partner abilities and those with nothing to act on here (Battery, Power Spot, Friend Guard,
-- Hospitality, Healer, Plus, Minus, Commander, Receiver, Telepathy, Curious Medicine, Propeller
-- Tail, Stalwart, Symbiosis, Costar, Power of Alchemy) never reach a battle: abilities.lua
-- (core.ABILITY_SWAP) gives the Pokemon a working one in their place.

return function(core, opts)
  local ab = core.abilityOf
  local raw = core.rawAbility
  local nameOf = core.abilityName or function(id) return tostring(id) end
  local function say(A, fmt, ...) A:say(A:text(fmt, ...)) end
  local function flag(k, m) return core.moveFlag ~= nil and core.moveFlag(k, m) or false end
  local STATS = { "attack", "defense", "spAtk", "spDef", "speed", "accuracy", "evasion" }
  local FIVE = { "attack", "defense", "spAtk", "spDef", "speed" }

  -- what each move aims at (PokeAPI's target, from data/gen12/api/moves.lua), by id letters only
  local TARGET, CLASS, MULTI = {}, {}, {}
  for _, r in ipairs((opts.load and opts.load("data/gen12/api/moves.lua")) or {}) do
    if r.strippedId then TARGET[r.strippedId], CLASS[r.strippedId] = r.target, r.damageClass end
    if r.strippedId and r.minHits then MULTI[r.strippedId] = true end
  end
  local SELF_TARGET = { user = true, ["users-field"] = true, ["user-and-allies"] = true, ["entire-field"] = true,
    ["all-allies"] = true, ["opponents-field"] = true, ["user-or-ally"] = true }
  local function letters(id) return (tostring(id or ""):gsub("[^%w]", ""):upper()) end
  local function aimedAtFoe(m)
    local t = TARGET[letters(m.id)]
    return t == nil or not SELF_TARGET[t]
  end
  -- the moves a guard, a Substitute or a terrain on the other side can stop
  local AIMED = { ["selected-pokemon"] = true, ["all-opponents"] = true, ["random-opponent"] = true,
    ["all-other-pokemon"] = true, ["selected-pokemon-me-first"] = true }
  function core.aimedAtFoe(m) return AIMED[TARGET[letters(m.id)] or ""] == true end
  -- a status move (PokeAPI's damage class: Red and Gold class moves by type)
  local function isStatus(A, m)
    local c = CLASS[letters(m.id)]
    if c then return c == "status" end
    return (m.power or 0) == 0
  end
  core.isStatusMove = isStatus

  -- ------------------------------------------------------------------ the strong weathers
  -- Primal Kyogre's heavy rain, Primal Groudon's extremely harsh sunlight, Mega Rayquaza's strong
  -- winds: they last while one of them is out (A:field().strong = { kind = ability }), and no
  -- other weather (move or ability) takes their place
  local STRONG = {
    PRIMORDIALSEA = { weather = "rain", start = "A heavy rain began to fall!",
      stays = "There is no relief from this heavy rain!", ends = "The heavy rain has lifted!" },
    DESOLATELAND = { weather = "sun", start = "The sunlight turned extremely harsh!",
      stays = "The extremely harsh sunlight was not lessened at all!", ends = "The harsh sunlight faded!" },
    DELTASTREAM = { start = "Mysterious strong winds are protecting Flying-type Pokemon!",
      stays = "The mysterious strong winds blow on regardless!", ends = "The mysterious strong winds have dissipated!" },
  }
  core.STRONG = STRONG
  local LASTING = 250              -- a strong weather's turns, topped up while it holds
  core.strongWeather = function(A) return A:field().strong ~= nil end
  core.strongStays = function(A)
    local s = A:field().strong
    if not s then return false end
    say(A, STRONG[s.kind].stays)
    return true
  end
  local function startStrong(A, b, id)
    local row, f = STRONG[id], A:field()
    if f.strong and f.strong.kind == id then return end
    f.strong = { kind = id }
    if row.weather then
      A:setWeather(row.weather, LASTING, A:text(row.start))
    else
      if A:weather() then A:clearWeather() end
      say(A, row.start)
    end
  end
  -- ends once no Pokemon with that ability is out (`leaving`: the one going now)
  local function strongCheck(A, leaving)
    local f = A:field()
    local s = f.strong
    if not s then return end
    for _, x in ipairs({ A:battlers() }) do
      if x and x ~= leaving and A:hp(x) > 0 and ab(A, x) == s.kind then
        local w = f.weather
        if w and w.turns then w.turns = LASTING end
        if A.gen == 2 and type(A.battle) == "table" and A.battle.weather then A.battle.weatherTurns = LASTING end
        return
      end
    end
    f.strong = nil
    if STRONG[s.kind].weather then A:clearWeather() end
    say(A, STRONG[s.kind].ends)
  end
  core.strongCheck = strongCheck
  local WEATHER_MOVE = { RAINDANCE = true, SUNNYDAY = true, SANDSTORM = true, HAIL = true, SNOWSCAPE = true,
    CHILLYRECEPTION = true }
  -- Parental Bond: never a second hit for these (charging, fixed damage, self-KO ...) nor the
  -- multi-hit ones (MULTI)
  local NO_BOND = {}
  for _, id in ipairs({ "EXPLOSION", "SELFDESTRUCT", "MISTYEXPLOSION", "FLING", "ENDEAVOR", "SOLARBEAM", "SOLARBLADE",
    "SKYATTACK", "RAZORWIND", "SKULLBASH", "FLY", "DIG", "DIVE", "BOUNCE", "PHANTOMFORCE", "SHADOWFORCE", "METEORBEAM",
    "FUTURESIGHT", "DOOMDESIRE", "ROLLOUT", "ICEBALL", "UPROAR", "OUTRAGE", "THRASH", "PETALDANCE", "RAGINGFURY",
    "DRAGONRAGE", "SONICBOOM", "SEISMICTOSS", "NIGHTSHADE", "SUPERFANG", "RUINATION", "NATURESMADNESS", "PSYWAVE",
    "COUNTER", "MIRRORCOAT", "METALBURST", "COMEUPPANCE", "FISSURE", "GUILLOTINE", "HORNDRILL", "SHEERCOLD", "SPITUP",
    "BEATUP", "FOCUSPUNCH", "BIDE", "FINALGAMBIT", "HYPERBEAM", "GIGAIMPACT" }) do NO_BOND[id] = true end
  -- Ogerpon Terastallized: its mask's stat (data/gimmicks.lua tera.aspect, by form)
  local ASPECT = {}
  pcall(function()
    local g = opts.load and opts.load("data/gimmicks.lua")
    for k, v in pairs(type(g) == "table" and g.tera and g.tera.aspect or {}) do ASPECT[k] = v end
  end)
  local function formIdOf(A, b)
    local fid = type(b) == "table" and rawget(b, "__ndxFormId")
    if fid then return fid end
    local r = A:record(b)
    return r and r.id or nil
  end
  -- a protected target a Piercing Drill contact move went through (its quarter damage)
  local function pierced(A, u, t) local v = A:vol(u); return v.pierced == t and v.piercedTurn == A:turn() end

  local function partyFainted(A, b)
    local n = 0
    for _, mon in ipairs(A:party(b) or {}) do
      if type(mon) == "table" and (mon.hp or 0) <= 0 and not mon.isEgg then n = n + 1 end
    end
    return n
  end

  -- a battle-only stat block from a form's base stats (Stance Change, Zero to Hero, Schooling):
  -- Gen 1/2's formula with the Pokemon's DVs, stat experience and nature
  local function formStats(A, b, base)
    local dvs, mon = A:dvs(b) or {}, A:mon(b) or {}
    local exp, lvl = mon.statExp or {}, A:level(b) or 50
    local DV = { attack = "attack", defense = "defense", spAtk = "special", spDef = "special", speed = "speed" }
    local mods = core.traits and core.traits.mods and core.traits.mods(dvs) or {}
    local out = {}
    for k, dvKey in pairs(DV) do
      local e = math.floor(math.min(255, math.ceil(math.sqrt(exp[dvKey] or 0))) / 4)
      local v = math.floor(((base[k] + (dvs[dvKey] or 0)) * 2 + e) * lvl / 100) + 5
      if mods[k] then v = math.floor(v * mods[k]) end
      out[k] = v
    end
    return out
  end
  core.formStats = formStats
  -- A form with its own picture, types and stats (src/forms/battle_red.lua / battle_gold.lua,
  -- which the mod exports once the forms are set up): the battler becomes form `id` with `text`;
  -- id nil puts it back. scope "active" (gone when it switches out) or "battle" (back on when
  -- it returns). Only for the form's own base species; otherwise, and without the presenter,
  -- the line alone is said (the caller's stat block still applies). -> shown
  local function form(A, b, id, text, scope)
    local done = false
    pcall(function()
      local ex = opts.mod and opts.mod.exports
      local P, host = ex and ex._formsBattle, ex and ex._forms
      local F = host and host.forms and host.forms()
      if not (P and F and A.battle and b) then return end
      if id == nil then
        done = P.restore(A.battle, b, text) == true
        return
      end
      local rule = F.byId[id]
      if not rule then return end
      local own
      if A.gen == 1 then
        own = b.mon and b.mon.species
      else
        local pre = type(b.volatile) == "table" and b.volatile.preTransform
        own = type(pre) == "table" and pre.species or b.species
      end
      local kept = F.byForm[own]
      if own ~= rule.baseKey and not (kept and kept.baseKey == rule.baseKey) then return end
      done = P.show(A.battle, b, rule.formKey, text, { scope = scope or "active" }) == true
    end)
    if not done and text then A:say(text) end
    return done
  end
  core.showForm = form
  local FORM = {
    BLADE = { attack = 140, defense = 50, spAtk = 140, spDef = 50, speed = 60 },        -- Aegislash
    HERO = { attack = 160, defense = 97, spAtk = 106, spDef = 87, speed = 100 },        -- Palafin
    SCHOOL = { attack = 140, defense = 130, spAtk = 140, spDef = 135, speed = 30 },      -- Wishiwashi
    ZEN = { attack = 30, defense = 105, spAtk = 140, spDef = 105, speed = 55 },          -- Darmanitan
    TERASTAL = { attack = 95, defense = 110, spAtk = 105, spDef = 110, speed = 85 },     -- Terapagos
  }

  -- ------------------------------------------------------------------ stat drops
  local BLOCK_ALL = { CLEARBODY = true, WHITESMOKE = true, FULLMETALBODY = true }
  local BLOCK_ONE = { HYPERCUTTER = "attack", BIGPECKS = "defense", KEENEYE = "accuracy", ILLUMINATE = "accuracy",
    MINDSEYE = "accuracy" }
  -- drops: { stat = negative change } that a foe (source) just made; undone where the ability
  -- forbids it, then Defiant / Competitive answer what is left
  function core.reactToDrops(A, t, drops, source)
    local id = ab(A, t)
    if not id or A:hp(t) <= 0 then return end
    local all = BLOCK_ALL[id] or id == "MIRRORARMOR" or (id == "FLOWERVEIL" and A:hasType(t, "GRASS"))
    local undone, any = {}, false
    for st, d in pairs(drops) do
      if all or BLOCK_ONE[id] == st then
        A:setStage(t, st, A:stage(t, st) - d)
        undone[st], any = d, true
        drops[st] = nil
      end
    end
    if any then
      say(A, "%s's %s prevents its stats from being lowered!", A:name(t), nameOf(id))
      if id == "MIRRORARMOR" and source and A:hp(source) > 0 then A:stages(source, undone, { from = t }) end
    end
    if next(drops) then
      if id == "DEFIANT" then say(A, "%s's %s!", A:name(t), nameOf(id)); A:stages(t, { attack = 2 })
      elseif id == "COMPETITIVE" then say(A, "%s's %s!", A:name(t), nameOf(id)); A:stages(t, { spAtk = 2 }) end
    end
  end

  -- ------------------------------------------------------------------ before a move
  local MOLD = { MOLDBREAKER = true, TERAVOLT = true, TURBOBLAZE = true }
  local EXPLODE = { SELFDESTRUCT = true, EXPLOSION = true, MINDBLOWN = true, MISTYEXPLOSION = true }
  -- (the moves that take no notice of the target's ability)
  local THROUGH_ABILITY = { SUNSTEELSTRIKE = true, MOONGEISTBEAM = true, PHOTONGEYSER = true, SEARINGSUNRAZESMASH = true,
    MENACINGMOONRAZEMAELSTROM = true, LIGHTTHATBURNSTHESKY = true }
  local OBLIVIOUS_TO = { ATTRACT = true, CAPTIVATE = true, TAUNT = true }
  -- behind a Protect of its own this turn
  local function shielded(A, b)
    if A:vol(b).protect == A:turn() then return true end
    local bt = A.battle
    if type(bt) ~= "table" or type(bt.volatile) ~= "function" then return false end
    local ok, v = pcall(bt.volatile, bt, b)
    return ok and type(v) == "table" and v.protect and true or false
  end
  local MENTAL = { TAUNT = true, TORMENT = true, ENCORE = true, DISABLE = true, HEALBLOCK = true, ATTRACT = true }
  -- the games' own draining moves (their heal is the cart's, past the drain hooks)
  local CART_DRAIN = { ABSORB = true, MEGA_DRAIN = true, GIGA_DRAIN = true, LEECH_LIFE = true, DREAM_EATER = true }
  -- confusion where each game keeps it (Red: the battler's turns; Gold: the volatile count)
  local function confusedOf(A, b)
    if b.confusedTurns then return true end
    local bt = A.battle
    if type(bt) == "table" and type(bt.volatile) == "function" then
      local ok, v = pcall(bt.volatile, bt, b)
      if ok and type(v) == "table" and v.confuseCount then return true end
    end
    return false
  end
  local function unconfuse(A, b)
    b.confusedTurns = nil
    local bt = A.battle
    if type(bt) == "table" and type(bt.volatile) == "function" then
      local ok, v = pcall(bt.volatile, bt, b)
      if ok and type(v) == "table" then v.confuseCount = nil end
    end
  end
  -- a flinch where each game keeps it (Red: the battler; Gold: the volatile state)
  local function flinchedOf(A, b)
    if b.flinched then return true end
    local bt = A.battle
    if type(bt) == "table" and type(bt.volatile) == "function" then
      local ok, v = pcall(bt.volatile, bt, b)
      if ok and type(v) == "table" and v.flinched then return true end
    end
    return false
  end
  local function unflinch(A, b)
    b.flinched = nil
    local bt = A.battle
    if type(bt) == "table" and type(bt.volatile) == "function" then
      local ok, v = pcall(bt.volatile, bt, b)
      if ok and type(v) == "table" then v.flinched = nil end
    end
  end
  local function snap(A, b)
    if not b then return nil end
    local s = { hp = A:hp(b), status = A:status(b), stages = {}, confused = confusedOf(A, b),
      flinched = flinchedOf(A, b) }
    for _, st in ipairs(STATS) do s.stages[st] = A:stage(b, st) end
    return s
  end
  core:on("beforeMove", function(A, u, t, m, isCalled)
    local f = A:field()
    f.mover, f.moverMove = u, m
    core.moverAdapter = A                -- the battle moving now (Gold's own hit count asks it)
    f.abSnap = { user = u, target = t, [u] = snap(A, u), [t or u] = snap(A, t or u) }
    local id = raw(A, u)
    if t and t ~= u and (MOLD[id] or (id == "MYCELIUMMIGHT" and m and isStatus(A, m))
        or (m and THROUGH_ABILITY[letters(m.id)])) then
      f.moldBreaking = { user = u, target = t, turn = A:turn() }
    else
      f.moldBreaking = nil
    end
    return nil
  end)
  core:on("beforeMove", function(A, u, t, m, isCalled)
    if not m then return nil end
    local v = A:vol(u)
    -- Truant: every other turn
    if ab(A, u) == "TRUANT" and not isCalled then
      if v.truantLoaf then
        v.truantLoaf = false
        return A:text("%s is loafing around!", A:name(u))
      end
      v.truantLoaf = true
    end
    -- Cursed Body's disabled move
    local cb = v.cursedBody
    if cb and cb.id == m.id and A:turn() <= cb.untilTurn and not isCalled then
      return A:text("%s's %s is disabled!", A:name(u), m.name or m.id)
    end
    -- Damp: no explosions while it is out
    if EXPLODE[letters(m.id)] then
      for _, x in ipairs({ A:battlers() }) do
        if x and A:hp(x) > 0 and ab(A, x) == "DAMP" then
          return A:text("%s's %s prevents %s from using %s!", A:name(x), nameOf("DAMP"), A:name(u), m.name or m.id)
        end
      end
    end
    -- the heavy rain puts out Fire moves, the extremely harsh sunlight dries up Water ones; no
    -- weather move takes a strong weather's place (Gold's own Rain Dance and Sunny Day too)
    local strong = A:field().strong
    if strong and WEATHER_MOVE[letters(m.id)] then return A:text(STRONG[strong.kind].stays) end
    if strong and (m.power or 0) > 0 and not isStatus(A, m) and not core:ask("noWeather", A) then
      local mt = A:moveType(m)
      if strong.kind == "PRIMORDIALSEA" and mt == "FIRE" then
        return A:text("The Fire-type attack fizzled out in the heavy rain!")
      elseif strong.kind == "DESOLATELAND" and mt == "WATER" then
        return A:text("The Water-type attack evaporated in the harsh sunlight!")
      end
    end
    -- Protean / Libero: the user becomes the move's type, once each time it comes in
    local uid = ab(A, u)
    if (uid == "PROTEAN" or uid == "LIBERO") and not v.protean then
      local mt = A:moveType(m)
      if mt ~= "" and not (A:hasType(u, mt) and #A:types(u) == 1) then
        v.protean = true
        A:setTypes(u, { mt })
        say(A, "%s's %s made it the %s type!", A:name(u), nameOf(uid), mt)
      end
    end
    if t and t ~= u and A:hp(t) > 0 then
      local tid = ab(A, t)
      if tid == "AROMAVEIL" and MENTAL[letters(m.id)] then
        return A:text("%s is protected by an aromatic veil!", A:name(t))
      end
      -- Magic Bounce: a status move aimed at it or laid on its side goes back to its user
      if tid == "MAGICBOUNCE" and flag("reflectable", m) and not A:field().bouncing and not shielded(A, t) then
        local f = A:field()
        f.bouncing = true
        say(A, "%s bounced the %s back!", A:name(t), m.name or m.id)
        pcall(A.callMove, A, t, u, m.id)
        f.bouncing = nil
        return ""
      end
      -- Oblivious: no infatuation, no Taunt
      if tid == "OBLIVIOUS" and OBLIVIOUS_TO[letters(m.id)] then return A:text("It doesn't affect %s...", A:name(t)) end
      if isStatus(A, m) and aimedAtFoe(m) then
        if not shielded(A, t) and core.absorbsStatus(A, u, t, m) then
          return A:text("It doesn't affect %s...", A:name(t))
        end
        if tid == "GOODASGOLD" or (tid == "SOUNDPROOF" and flag("sound", m))
            or (tid == "OVERCOAT" and flag("powder", m)) or (tid == "BULLETPROOF" and flag("bullet", m)) then
          return A:text("It doesn't affect %s...", A:name(t))
        end
      end
    end
    return nil
  end)

  -- ------------------------------------------------------------------ after a move
  local NEIGH = { CHILLINGNEIGH = "attack", ASONEGLASTRIER = "attack", GRIMNEIGH = "spAtk", ASONESPECTRIER = "spAtk" }
  local CONTACT_SWAP = { MUMMY = true, LINGERINGAROMA = true, WANDERINGSPIRIT = true }
  local function bestStat(A, b)
    local best, val = "attack", -1
    for _, st in ipairs(FIVE) do
      local x = A:stat(b, st)
      if x > val then best, val = st, x end
    end
    return best
  end
  core:on("afterMove", function(A, u, t, moveId)
    local f = A:field()
    local s = f.abSnap
    f.abSnap, f.mover, f.moverMove = nil, nil, nil
    f.moldBreaking = nil
    if not s or s.user ~= u then return end
    local m = A:moveDef(moveId) or { id = moveId }
    local hitT = t and t ~= u and s[t] and A:hp(t) < s[t].hp
    local contact = hitT and flag("contact", m) and not core:ask("noContact", A, u)
    local uid0, tid0 = ab(A, u), t and ab(A, t)
    if hitT and pierced(A, u, t) then
      say(A, "%s couldn't fully protect itself and got hurt!", A:name(t))
    end
    A:vol(u).pierced = nil
    local strong = f.strong
    if hitT and strong and strong.kind == "DELTASTREAM" and A:hasType(t, "FLYING") then
      local mt = A:moveType(m)
      if mt == "ELECTRIC" or mt == "ICE" or mt == "ROCK" then
        say(A, "The mysterious strong winds weakened the attack!")
      end
    end
    -- Parental Bond: a move that hits once hits again, for a quarter (the damage the first did)
    local key = letters(m.id)
    if uid0 == "PARENTALBOND" and hitT and A:hp(t) > 0 and A:hp(u) > 0 and (m.power or 0) > 0
        and not MULTI[key] and not NO_BOND[key] then
      local dealt = s[t].hp - A:hp(t)
      A:damage(t, math.max(1, math.floor(dealt / 4)))
      say(A, "Hit 2 times!")
    end
    -- Spicy Spray: a damaging hit burns the one that dealt it
    if tid0 == "SPICYSPRAY" and hitT and A:hp(u) > 0 and not A:status(u) then
      say(A, "%s's %s!", A:name(t), nameOf(tid0))
      A:ailment(u, "BURN", { from = t })
    end
    -- stage changes, both sides
    for _, b in ipairs({ u, t }) do
      local before = b and s[b]
      if before and A:hp(b) > 0 then
        local id = ab(A, b)
        local rose, fell, any = {}, {}, false
        for _, st in ipairs(STATS) do
          local d = A:stage(b, st) - (before.stages[st] or 0)
          if d > 0 then rose[st] = d; any = true elseif d < 0 then fell[st] = d; any = true end
        end
        if any and id == "CONTRARY" then
          for _, st in ipairs(STATS) do
            local d = A:stage(b, st) - (before.stages[st] or 0)
            if d ~= 0 then A:setStage(b, st, (before.stages[st] or 0) - d) end
          end
          say(A, "%s's %s turned its stat changes around!", A:name(b), nameOf(id))
        elseif any and id == "SIMPLE" then
          -- Simple: every change counts twice
          for _, st in ipairs(STATS) do
            local was = before.stages[st] or 0
            local d = A:stage(b, st) - was
            if d ~= 0 then A:setStage(b, st, math.max(-6, math.min(6, was + 2 * d))) end
          end
          if b ~= u and next(fell) then core.reactToDrops(A, b, fell, u) end
        elseif b ~= u and next(fell) then
          core.reactToDrops(A, b, fell, u)
        end
        -- Opportunist: the foe's boosts, copied
        local o = A:foe(b)
        if next(rose) and o and A:hp(o) > 0 and ab(A, o) == "OPPORTUNIST" and b ~= o then
          say(A, "%s's %s!", A:name(o), nameOf("OPPORTUNIST"))
          A:stages(o, rose)
        end
      end
    end
    -- confusion this move gave (the games' Confuse Ray, Supersonic, Thrash / Outrage fatigue write
    -- it past blockStatus): taken back where an ability or Safeguard stops it, else told as a
    -- status given (Persim, Lum Berry)
    for _, b in ipairs({ u, t }) do
      local before = b and s[b]
      if before and not before.confused and A:hp(b) > 0 and confusedOf(A, b) then
        local r = core.hooks.blockStatus and core:ask("blockStatus", A, b, "CONFUSION", { from = b ~= u and u or nil })
        if r then
          unconfuse(A, b)
          if type(r) == "string" and r ~= "" then A:say(r) end
        else
          core:fire("statusInflicted", A, { target = b, status = "CONFUSION" })
        end
      end
      if b == t then break end
    end
    -- the games' own draining moves heal past the drain hooks: Liquid Ooze turns what was taken
    -- into damage, Heal Block takes it back, Big Root adds to it
    if CART_DRAIN[moveId] and t and t ~= u and s[u] and A:hp(u) > 0 then
      local gained = A:hp(u) - s[u].hp
      if gained > 0 then
        if core.hooks.drainReversed and core:ask("drainReversed", A, u, t) then
          A:damage(u, gained * 2, { text = A:text("%s sucked up the liquid ooze!", A:name(u)) })
        elseif core.hooks.noHeal and core:ask("noHeal", A, u) then
          A:damage(u, gained)
        elseif core.hooks.drainHeal then
          local more = math.floor(core:fold("drainHeal", gained, A, u)) - gained
          if more > 0 then A:heal(u, more) end
        end
      end
    end
    -- a flinch this move gave (the games' Headbutt, Bite, King's Rock set it past noFlinch):
    -- taken back for Inner Focus, Shield Dust, Covert Cloak; Steadfast's Speed when it stays
    if t and t ~= u and s[t] and not s[t].flinched and A:hp(t) > 0 and flinchedOf(A, t) then
      if core.hooks.noFlinch and core:ask("noFlinch", A, t) then
        unflinch(A, t)
      elseif ab(A, t) == "STEADFAST" then
        say(A, "%s's %s!", A:name(t), nameOf("STEADFAST"))
        A:stages(t, { speed = 1 })
      end
    end
    -- statuses this move gave
    if t and t ~= u and s[t] and not s[t].status and A:hp(t) > 0 then
      local now = A:status(t)
      if now then
        local tid = ab(A, t)
        if tid == "SYNCHRONIZE" and (now == "PSN" or now == "TOX" or now == "BRN" or now == "PAR") and A:hp(u) > 0 then
          say(A, "%s's %s!", A:name(t), nameOf(tid))
          A:ailment(u, ({ PSN = "POISON", TOX = "TOXIC", BRN = "BURN", PAR = "PARALYSIS" })[now], { from = t })
        end
        if ab(A, u) == "POISONPUPPETEER" and (now == "PSN" or now == "TOX") then A:confuse(t, { from = u }) end
      end
    end
    -- the HP lines a hit crossed, and knock-outs
    if t and t ~= u and s[t] then
      local before, now, max = s[t].hp, A:hp(t), A:maxHp(t)
      local tid = ab(A, t)
      if now <= 0 and before > 0 then
        local uid = ab(A, u)
        if A:hp(u) > 0 then
          if uid == "BEASTBOOST" or uid == "EELEVATE" then say(A, "%s's %s!", A:name(u), nameOf(uid)); A:stages(u, { [bestStat(A, u)] = 1 })
          elseif NEIGH[uid] then say(A, "%s's %s!", A:name(u), nameOf(uid)); A:stages(u, { [NEIGH[uid]] = 1 })
          elseif uid == "MOXIE" then say(A, "%s's %s!", A:name(u), nameOf(uid)); A:stages(u, { attack = 1 })
          elseif uid == "BATTLEBOND" and not A:vol(u).bonded and A:replacement(t) then
            -- Ash-Greninja for the rest of the battle. As in the games it comes from, not when
            -- the knock-out ends the battle: only while the other side has a Pokemon to send in.
            A:vol(u).bonded = true
            form(A, u, "GRENINJA_ASH", A:text("%s became Ash-Greninja!", A:name(u)), "battle")
          end
        end
        if tid == "INNARDSOUT" and A:hp(u) > 0 and not core:ask("noIndirect", A, u) then
          A:damage(u, before, { text = A:text("%s was hurt by %s's %s!", A:name(u), A:name(t), nameOf(tid)) })
        end
      elseif now > 0 and before * 2 > max and now * 2 <= max then
        if tid == "ANGERSHELL" then
          say(A, "%s's %s!", A:name(t), nameOf(tid))
          A:stages(t, { attack = 1, spAtk = 1, speed = 1, defense = -1, spDef = -1 })
        elseif tid == "BERSERK" then
          A:stages(t, { spAtk = 1 })
        elseif tid == "EMERGENCYEXIT" or tid == "WIMPOUT" then
          if A:replacement(t) then
            say(A, "%s's %s!", A:name(t), nameOf(tid))
            A:switchOut(t, {})
          elseif A:isWild() and A:sideName(t) == "enemy" then
            say(A, "%s's %s!", A:name(t), nameOf(tid))
            A:fleeWild(t)
          end
        end
      end
    end
    -- Illusion: a damaging hit shows the Pokemon as it is
    if hitT and (m.power or 0) > 0 and A:vol(t).illusionOn and A.undisguise then
      A:vol(t).illusionOn = nil
      A:undisguise(t, "%s's illusion wore off!")
    end
    -- what a hit or a contact does back
    if hitT and A:hp(u) > 0 then
      local tid = ab(A, t)
      if contact and CONTACT_SWAP[tid] then
        local uid = raw(A, u)
        if uid and uid ~= tid and not core.fixedAbility(A, u)
            and not (tid == "WANDERINGSPIRIT" and core.abilityFlag("failskillswap", uid)) then
          if tid == "WANDERINGSPIRIT" then
            core.setAbility(A, u, tid); core.setAbility(A, t, uid)
            say(A, "%s swapped Abilities with its target!", A:name(t))
          else
            core.setAbility(A, u, tid)
            say(A, "%s's Ability became %s!", A:name(u), nameOf(tid))
          end
        end
      end
      if contact and tid == "PERISHBODY" and A:hp(t) > 0 then
        local vu, vt = A:vol(u), A:vol(t)
        if not vu.perish then
          vu.perish = 4
          if not vt.perish then vt.perish = 4 end
          say(A, "Both Pokemon will faint in three turns!")
        end
      end
      if contact and tid == "PICKPOCKET" and A:hp(t) > 0 and not A:item(t) and A:item(u)
          and not core:ask("itemLocked", A, u) then
        local id = A:item(u)
        A:setItem(u, nil); A:setItem(t, id)
        say(A, "%s stole %s's %s!", A:name(t), A:name(u), A:itemName(id))
      end
      if A:hp(t) > 0 then
        if tid == "COLORCHANGE" then
          local mt = A:moveType(m)
          if mt ~= "" and not A:hasType(t, mt) then
            A:setTypes(t, { mt })
            say(A, "%s's %s made it the %s type!", A:name(t), nameOf(tid), mt)
          end
        elseif tid == "CURSEDBODY" and A:rng(10) < 3 then
          A:vol(u).cursedBody = { id = moveId, untilTurn = A:turn() + 3 }
          say(A, "%s's %s was disabled by %s's %s!", A:name(u), m.name or moveId, A:name(t), nameOf(tid))
        elseif tid == "SANDSPIT" and A:weather() ~= "sand" then
          A:setWeather("sand", core:fold("weatherTurns", 5, A, t, "sand"), A:text("A sandstorm kicked up!"))
        elseif tid == "TOXICDEBRIS" and A:category(m) == "physical" then
          local h = A:side(u)
          h.hazards = h.hazards or {}
          if (h.hazards.toxic or 0) < 2 then
            h.hazards.toxic = (h.hazards.toxic or 0) + 1
            say(A, "Poison spikes were scattered around %s's feet!", A:name(u))
          end
        end
        if tid == "GULPMISSILE" and A:vol(t).gulp then
          local prey = A:vol(t).gulp
          A:vol(t).gulp = nil
          form(A, t, nil)
          if not core:ask("noIndirect", A, u) then
            A:damage(u, math.max(1, math.floor(A:maxHp(u) / 4)),
              { text = A:text("%s was hit by %s's catch!", A:name(u), A:name(t)) })
          end
          if prey == "PIKACHU" then A:ailment(u, "PARALYSIS", { from = t, secondary = true })
          else A:stages(u, { defense = -1 }, { from = t }) end
        end
      end
      local uid = ab(A, u)
      if uid == "MAGICIAN" and not A:item(u) and A:item(t) and not core:ask("itemLocked", A, t) then
        local id = A:item(t)
        A:setItem(t, nil); A:setItem(u, id)
        say(A, "%s stole %s's %s!", A:name(u), A:name(t), A:itemName(id))
      end
      if uid == "TOXICCHAIN" and A:hp(t) > 0 and not A:status(t) and A:rng(10) < 3 then
        A:ailment(t, "TOXIC", { from = u, secondary = true })
      end
    end
    -- Gulp Missile: Surf or Dive catches prey (an Arrokuda above half HP, else a Pikachu)
    if ab(A, u) == "GULPMISSILE" and (moveId == "SURF" or moveId == "DIVE") and A:hp(u) > 0 then
      A:vol(u).gulp = (A:hp(u) * 2 > A:maxHp(u)) and "ARROKUDA" or "PIKACHU"
      form(A, u, A:vol(u).gulp == "ARROKUDA" and "CRAMORANT_GULPING" or "CRAMORANT_GORGING")
    end
    -- Relic Song: Meloetta's other Forme
    if moveId == "RELIC_SONG" and A:hp(u) > 0 then
      local v = A:vol(u)
      if v.pirouette then
        v.pirouette = nil
        form(A, u, nil, A:text("%s changed Forme!", A:name(u)))
      elseif form(A, u, "MELOETTA_PIROUETTE") then
        v.pirouette = true
        say(A, "%s changed Forme!", A:name(u))
      end
    end
    -- Pressure: a foe's move costs one PP more, aimed at it, at the whole field, or one of the few
    -- that say so (Spikes, Imprison)
    if t and t ~= u and ab(A, t) == "PRESSURE"
        and (aimedAtFoe(m) or TARGET[letters(moveId)] == "entire-field" or flag("mustpressure", m)) then
      for _, mv in ipairs(A:moves(u)) do
        if mv.id == moveId and (mv.pp or 0) > 0 then mv.pp = mv.pp - 1 break end
      end
    end
    -- Dancer: a dance move used is danced back
    if flag("dance", m) and not f.dancing then
      local d = A:foe(u)
      if d and A:hp(d) > 0 and ab(A, d) == "DANCER" then
        f.dancing = true
        pcall(A.callMove, A, d, u, moveId)
        f.dancing = nil
      end
    end
  end)
  -- Stance Change, as a move begins (src/gen12/mech/today.lua asks it once nothing stopped the move): an attack
  -- is the Blade Forme, King's Shield the Shield Forme
  function core.stanceChange(A, u, m)
    if ab(A, u) ~= "STANCECHANGE" or A:hp(u) <= 0 then return end
    local v = A:vol(u)
    if m.id == "KINGS_SHIELD" and v.blade then
      v.blade, v.statOver = nil, nil
      form(A, u, nil, A:text("%s changed to Shield Forme!", A:name(u)))
    elseif not isStatus(A, m) and not v.blade then
      v.blade = true
      v.statOver = formStats(A, u, FORM.BLADE)
      form(A, u, "AEGISLASH_BLADE", A:text("%s changed to Blade Forme!", A:name(u)))
    end
  end

  -- ------------------------------------------------------------------ damage
  local ATE = { REFRIGERATE = "ICE", PIXILATE = "FAIRY", AERILATE = "FLYING", GALVANIZE = "ELECTRIC", DRAGONIZE = "DRAGON" }
  local PLATE_TYPE = { FLAME_PLATE = "FIRE", SPLASH_PLATE = "WATER", ZAP_PLATE = "ELECTRIC", MEADOW_PLATE = "GRASS",
    ICICLE_PLATE = "ICE", FIST_PLATE = "FIGHTING", TOXIC_PLATE = "POISON", EARTH_PLATE = "GROUND", SKY_PLATE = "FLYING",
    MIND_PLATE = "PSYCHIC", INSECT_PLATE = "BUG", STONE_PLATE = "ROCK", SPOOKY_PLATE = "GHOST", DRACO_PLATE = "DRAGON",
    DREAD_PLATE = "DARK", IRON_PLATE = "STEEL", PIXIE_PLATE = "FAIRY" }
  core:on("moveType", function(A, u, m)
    local id = ab(A, u)
    if id == "NORMALIZE" then return "NORMAL" end
    if ATE[id] and A:moveType(m) == "NORMAL" then return ATE[id] end
    if id == "LIQUIDVOICE" and flag("sound", m) then return "WATER" end
    if id == "MULTITYPE" and m.id == "JUDGMENT" then return PLATE_TYPE[A:item(u) or ""] end
    if m.id == "AURA_WHEEL" and A:vol(u).hangry then return "DARK" end
  end)
  local function boosted(A, b)
    local id = ab(A, b)
    if id ~= "PROTOSYNTHESIS" and id ~= "QUARKDRIVE" then return nil end
    if A:vol(b).booster then return bestStat(A, b) end
    if id == "PROTOSYNTHESIS" and A:weather() == "sun" then return bestStat(A, b) end
    if id == "QUARKDRIVE" and core.terrain and core.terrain(A) == "ELECTRIC" then return bestStat(A, b) end
    return nil
  end
  core.boosterReady = function(A, b)
    local id = ab(A, b)
    return (id == "PROTOSYNTHESIS" or id == "QUARKDRIVE") and not A:vol(b).booster and boosted(A, b) == nil
  end
  local function onField(A, id)
    for _, x in ipairs({ A:battlers() }) do
      if x and A:hp(x) > 0 and ab(A, x) == id then return true end
    end
    return false
  end
  core:on("damageMult", function(k, A, u, t, m, info)
    local uid, tid = ab(A, u), ab(A, t)
    local cat, mt = A:category(m), A:moveType(m)
    if uid == "SWORDOFRUIN" and cat == "physical" and tid ~= "SWORDOFRUIN" then k = k * 4 / 3 end
    if uid == "BEADSOFRUIN" and cat == "special" and tid ~= "BEADSOFRUIN" then k = k * 4 / 3 end
    if tid == "TABLETSOFRUIN" and cat == "physical" and uid ~= "TABLETSOFRUIN" then k = k * 0.75 end
    if tid == "VESSELOFRUIN" and cat == "special" and uid ~= "VESSELOFRUIN" then k = k * 0.75 end
    if uid == "SUPREMEOVERLORD" then k = k * (1 + 0.1 * math.min(5, partyFainted(A, u))) end
    if uid == "PUNKROCK" and flag("sound", m) then k = k * 1.3 end
    if tid == "PUNKROCK" and flag("sound", m) then k = k * 0.5 end
    if uid == "SNIPER" and info and (info.crit or info.critical) then k = k * 1.5 end
    -- (`ndxType`: a hit's own type, once the ability has changed it)
    if (uid == "NORMALIZE" or (ATE[uid] and (mt == "NORMAL" or (m.ndxType == "NORMAL" and mt == ATE[uid]))))
        and (m.power or 0) > 0 then
      k = k * 1.2
    end
    if uid == "FIREMANE" and mt == "FIRE" then k = k * 1.5 end
    if tid == "AURAGUARD" and u ~= t and flag("contact", m) then k = k * 0.5 end
    if pierced(A, u, t) then k = k * 0.25 end
    -- Mega Sol: its moves as in harsh sunlight, whatever the weather (rain's own factor undone)
    if uid == "MEGASOL" and not core:ask("noWeather", A) then
      local w = A:weather()
      if w ~= "sun" then
        if mt == "FIRE" then k = k * 1.5 * (w == "rain" and 2 or 1)
        elseif mt == "WATER" then k = k * 0.5 / (w == "rain" and 1.5 or 1) end
      end
    end
    -- the strong winds: what would hit a Flying type hard does not
    local strong = A:field().strong
    if strong and strong.kind == "DELTASTREAM" and t and A:hasType(t, "FLYING") and not core:ask("noWeather", A)
        and (mt == "ELECTRIC" or mt == "ICE" or mt == "ROCK") then
      k = k * 0.5
    end
    local ub, tb = boosted(A, u), boosted(A, t)
    if ub and ((ub == "attack" and cat == "physical") or (ub == "spAtk" and cat == "special")) then k = k * 1.3 end
    if tb and ((tb == "defense" and cat == "physical") or (tb == "spDef" and cat == "special")) then k = k / 1.3 end
    if onField(A, "AURABREAK") and ((mt == "FAIRY" and onField(A, "FAIRYAURA")) or (mt == "DARK" and onField(A, "DARKAURA"))) then
      k = k / (4 / 3) * 0.75
    end
    return k
  end)
  -- Disguise, Ice Face: the first hit (Ice Face: physical) does nothing
  core:on("damageCap", function(A, u, t, m, dmg)
    local id = ab(A, t)
    if u == t or (id ~= "DISGUISE" and id ~= "ICEFACE") then return nil end
    local f = A:field()
    f.busted = f.busted or setmetatable({}, { __mode = "k" })
    local mon = A:mon(t)
    if f.busted[mon] or (id == "ICEFACE" and A:category(m) ~= "physical") then return nil end
    f.busted[mon] = true
    if id == "DISGUISE" then
      say(A, "Its disguise served it as a decoy!")
      if not core:ask("noIndirect", A, t) then A:damage(t, math.max(1, math.floor(A:maxHp(t) / 8))) end
      form(A, t, "MIMIKYU_BUSTED", A:text("%s's disguise was busted!", A:name(t)), "battle")
    else
      form(A, t, "EISCUE_NOICE", A:text("%s's %s!", A:name(t), nameOf(id)), "battle")
    end
    return 0
  end)

  -- ------------------------------------------------------------------ immunities and guards
  core:on("immune", function(A, u, t, m)
    if u == t then return nil end
    local tid = ab(A, t)
    if tid == "EELEVATE" and A:moveType(m) == "GROUND" and (m.power or 0) > 0 then return true end
    if (tid == "BULLETPROOF" and flag("bullet", m)) or (tid == "SOUNDPROOF" and flag("sound", m))
        or (tid == "OVERCOAT" and flag("powder", m)) then
      return true
    end
  end)
  core:on("accuracy", function(A, u, t)
    if ab(A, u) == "NOGUARD" or (t and ab(A, t) == "NOGUARD") then return true end
  end)
  core:on("accuracyScale", function(k, A, u, t, m)
    if t and t ~= u and ab(A, t) == "WONDERSKIN" and m and isStatus(A, m) and aimedAtFoe(m) then
      -- (half the time, whatever its own accuracy)
      local own = tonumber(m.accuracy) or 100
      return k * 50 / math.max(1, own)
    end
    return k
  end)
  core:on("dropTypes", function(A, u, t, m)
    local uid = ab(A, u)
    local mt = A:moveType(m)
    if (uid == "SCRAPPY" or uid == "MINDSEYE") and (mt == "NORMAL" or mt == "FIGHTING") and A:hasType(t, "GHOST") then
      return { GHOST = true }
    end
  end)
  core:on("trapped", function(A, b)
    local o = A:foe(b)
    if not o or A:hp(o) <= 0 or A:hasType(b, "GHOST") then return nil end
    local oid = ab(A, o)
    if (oid == "SHADOWTAG" and ab(A, b) ~= "SHADOWTAG")
        or (oid == "ARENATRAP" and (not core.grounded or core.grounded(A, b)))
        or (oid == "MAGNETPULL" and A:hasType(b, "STEEL")) then
      return A:text("%s can't escape!", A:name(b))
    end
  end)
  core:on("priority", function(p, A, b, m)
    local id = ab(A, b)
    if id == "STALL" or (id == "MYCELIUMMIGHT" and m and isStatus(A, m)) then return p - 0.5 end
    if id == "QUICKDRAW" then
      local v = A:vol(b)
      if v.quickDrawTurn ~= A:turn() then
        v.quickDrawTurn, v.quickDraw = A:turn(), A:rng(10) < 3
        if v.quickDraw then say(A, "%s's %s let it move first!", A:name(b), nameOf(id)) end
      end
      if v.quickDraw then return p + 0.4 end
    end
    return p
  end)
  core:on("speed", function(s, A, b)
    local v = A:vol(b)
    local id = ab(A, b)
    -- Unburden: it had an item, and it's gone however it went
    if A:item(b) then v.hadItem = true
    elseif id == "UNBURDEN" and (v.hadItem or v.consumed) then s = s * 2 end
    -- Quick Feet: paralysis doesn't slow it (the games' quarter put back; its 1.5x is the data's)
    if id == "QUICKFEET" and A:status(b) == "PAR" then s = s * 4 end
    if boosted(A, b) == "speed" then s = s * 1.5 end
    if v.statOver and v.statOver.speed then s = s * v.statOver.speed / math.max(1, A:stat(b, "speed")) end
    return s
  end)
  core:on("ignoreStages", function(A, holder) if ab(A, holder) == "UNAWARE" then return true end end)
  core:on("infiltrates", function(A, u) if ab(A, u) == "INFILTRATOR" then return true end end)
  core:on("bypassProtect", function(A, u, t, m)
    local id = ab(A, u)
    if id == "UNSEENFIST" and flag("contact", m) then return true end
    -- Piercing Drill: through, for a quarter of the damage
    if id == "PIERCINGDRILL" and flag("contact", m) and (m.power or 0) > 0 then
      local v = A:vol(u)
      v.pierced, v.piercedTurn = t, A:turn()
      return true
    end
  end)
  -- Mega Sol: Solar Beam and Solar Blade need no charge
  core:on("skipCharge", function(A, u, m)
    if ab(A, u) == "MEGASOL" and m and (letters(m.id) == "SOLARBEAM" or letters(m.id) == "SOLARBLADE") then return true end
  end)
  core:on("noForceSwitch", function(A, t)
    local id = ab(A, t)
    if id == "SUCTIONCUPS" or id == "GUARDDOG" then
      say(A, "%s anchors itself with %s!", A:name(t), nameOf(id))
      return true
    end
    if A:vol(t).ingrain then
      say(A, "%s anchored itself with its roots!", A:name(t))
      return true
    end
  end)
  core:on("itemLocked", function(A, b)
    if ab(A, b) == "STICKYHOLD" then
      say(A, "%s's item cannot be removed!", A:name(b))
      return true
    end
  end)
  core:on("itemSuppressed", function(A, b) if ab(A, b) == "KLUTZ" then return true end end)
  core:on("gluttony", function(A, b) if ab(A, b) == "GLUTTONY" then return true end end)
  core:on("ripen", function(A, b) if ab(A, b) == "RIPEN" then return true end end)
  core:on("ateBerry", function(A, b, id)
    local aid = ab(A, b)
    if aid == "CHEEKPOUCH" and A:hp(b) > 0 and A:hp(b) < A:maxHp(b) then
      A:heal(b, math.max(1, math.floor(A:maxHp(b) / 3)), { text = A:text("%s's %s restored its HP!", A:name(b), nameOf(aid)) })
    end
    if aid == "CUDCHEW" then A:vol(b).cud = { id = id, turn = A:turn() } end
  end)
  core:on("noIndirect", function(A, b) if ab(A, b) == "MAGICGUARD" then return true end end)
  core:on("noContact", function(A, u) if ab(A, u) == "LONGREACH" then return true end end)
  core:on("noRecoil", function(A, b)
    local id = ab(A, b)
    if id == "ROCKHEAD" or id == "MAGICGUARD" then return true end
  end)
  local WEATHER_PROOF = { sand = { SANDVEIL = true, SANDRUSH = true, SANDFORCE = true },
    hail = { ICEBODY = true, SNOWCLOAK = true } }
  core:on("weatherImmune", function(A, b)
    local id = ab(A, b)
    if id == "MAGICGUARD" or id == "OVERCOAT" then return true end
    local proof = WEATHER_PROOF[A:weather() or ""]
    if id and proof and proof[id] then return true end
  end)
  core:on("hazardImmune", function(A, b) if ab(A, b) == "MAGICGUARD" then return true end end)
  core:on("drainReversed", function(A, u, t) if t and ab(A, t) == "LIQUIDOOZE" then return true end end)
  core:on("noWeather", function(A)
    for _, x in ipairs({ A:battlers() }) do
      if x and A:hp(x) > 0 then
        local id = raw(A, x)
        if id == "AIRLOCK" or id == "CLOUDNINE" then return true end
      end
    end
  end)
  core:on("weight", function(w, A, b)
    local id = ab(A, b)
    if id == "HEAVYMETAL" then return w * 2 end
    if id == "LIGHTMETAL" then return math.max(1, math.floor(w / 2)) end
    return w
  end)
  core:on("noFlinch", function(A, b) local k = ab(A, b); if k == "SHIELDDUST" or k == "INNERFOCUS" then return true end end)
  core:on("blockStatus", function(A, b, s, o)
    local id = ab(A, b)
    if o and o.secondary and id == "SHIELDDUST" then return "" end
    if id == "FLOWERVEIL" and A:hasType(b, "GRASS") and o and o.from and o.from ~= b then
      return A:text("%s surrounded itself with a veil of petals!", A:name(b))
    end
  end)
  core:on("skillLink", function(A, u) if ab(A, u) == "SKILLLINK" then return true end end)
  -- Corrosion: poisons a Steel or Poison type (the games' status code asks, the giver in hand)
  core:on("corrodes", function(A, u) if u and ab(A, u) == "CORROSION" then return true end end)
  core:on("statusInflicted", function(A, ev)
    local b = ev.target
    if not (b and A:status(b) == "SLP" and ab(A, b) == "EARLYBIRD") then return end
    if A.gen == 1 then
      if b.sleepTurns then b.sleepTurns = math.max(1, math.ceil(b.sleepTurns / 2)) end
      local mon = A:mon(b)
      if mon and mon.sleepTurns then mon.sleepTurns = math.max(1, math.ceil(mon.sleepTurns / 2)) end
    else
      local mon = A:mon(b)
      if mon and mon.statusTurns then mon.statusTurns = math.max(1, math.ceil(mon.statusTurns / 2)) end
    end
  end)

  -- ------------------------------------------------------------------ the field's look on a type
  local function retype(A, b)
    local id = ab(A, b)
    if id == "FORECAST" then
      local w = A:weather()
      local t = ({ rain = "WATER", sun = "FIRE", hail = "ICE", snow = "ICE" })[w or ""] or "NORMAL"
      if not A:hasType(b, t) then A:setTypes(b, { t }); say(A, "%s transformed!", A:name(b)) end
    elseif id == "MIMICRY" then
      local t = ({ ELECTRIC = "ELECTRIC", GRASSY = "GRASS", MISTY = "FAIRY", PSYCHIC = "PSYCHIC" })[(core.terrain and core.terrain(A)) or ""]
      local v = A:vol(b)
      if t and not A:hasType(b, t) then
        v.mimicryTypes = v.mimicryTypes or A:types(b)
        A:setTypes(b, { t })
        say(A, "%s's type changed to %s!", A:name(b), t)
      elseif not t and v.mimicryTypes then
        A:setTypes(b, v.mimicryTypes)
        v.mimicryTypes = nil
        say(A, "%s returned to its original type!", A:name(b))
      end
    elseif id == "MULTITYPE" then
      local t = PLATE_TYPE[A:item(b) or ""]
      if t and not A:hasType(b, t) then A:setTypes(b, { t }) end
    elseif id == "ZENMODE" then
      local v = A:vol(b)
      local zen = A:hp(b) * 2 <= A:maxHp(b)
      if zen and not v.zen then
        v.zen, v.zenTypes, v.statOver = true, A:types(b), formStats(A, b, FORM.ZEN)
        local line = A:text("%s transformed!", A:name(b))
        if form(A, b, "DARMANITAN_ZEN") or form(A, b, "DARMANITAN_GALAR_ZEN") then
          v.zenShown, v.statOver = true, nil
          A:say(line)
        else
          A:setTypes(b, { "FIRE", "PSYCHIC" })
          A:say(line)
        end
      elseif not zen and v.zen then
        if v.zenShown then form(A, b, nil) else A:setTypes(b, v.zenTypes or { "FIRE" }) end
        v.zen, v.zenTypes, v.statOver, v.zenShown = nil, nil, nil, nil
        say(A, "%s transformed!", A:name(b))
      end
    elseif id == "SCHOOLING" then
      local v = A:vol(b)
      local school = (A:level(b) or 1) >= 20 and A:hp(b) * 4 > A:maxHp(b)
      if school and not v.school then
        v.school, v.statOver = true, formStats(A, b, FORM.SCHOOL)
        form(A, b, "WISHIWASHI_SCHOOL", A:text("%s formed a school!", A:name(b)))
      elseif not school and v.school then
        v.school, v.statOver = nil, nil
        form(A, b, nil, A:text("%s stopped schooling!", A:name(b)))
      end
    elseif id == "SHIELDSDOWN" then
      -- Minior: its Core at half HP or less
      local v = A:vol(b)
      local core2 = A:hp(b) * 2 <= A:maxHp(b)
      if core2 and not v.coreShown then
        -- (its Core's colour, its own for life: the MINIOR look in data/form_looks.lua, by the
        -- DVs as one number, bucket n of 7)
        local d = A:dvs(b) or {}
        local dv = (d.attack or 0) * 4096 + (d.defense or 0) * 256 + (d.speed or 0) * 16 + (d.special or d.specialAttack or 0)
        local cores = { [0] = "MINIOR_RED", "MINIOR_ORANGE", "MINIOR_YELLOW", "MINIOR_GREEN", "MINIOR_BLUE",
          "MINIOR_INDIGO", "MINIOR_VIOLET" }
        if form(A, b, cores[dv % 7]) then v.coreShown = true; say(A, "Shields Down activated!") end
      elseif not core2 and v.coreShown then
        v.coreShown = nil
        form(A, b, nil, A:text("Shields Down deactivated!"))
      end
    elseif id == "FLOWERGIFT" then
      -- Cherrim: Sunshine Form while the sun is out
      local v = A:vol(b)
      local sun = A:weather() == "sun"
      if sun and not v.sunshine then
        if form(A, b, "CHERRIM_SUNSHINE") then v.sunshine = true end
      elseif not sun and v.sunshine then
        v.sunshine = nil
        form(A, b, nil)
      end
    end
    -- Zygarde at half HP or less: Complete Forme for the rest of the battle
    if A:hp(b) > 0 and A:hp(b) * 2 <= A:maxHp(b) and not A:vol(b).complete then
      A:vol(b).complete = true
      if form(A, b, "ZYGARDE_COMPLETE", nil, "battle") then
        say(A, "You sense the presence of many!")
        say(A, "%s transformed into its Complete Forme!", A:name(b))
      end
    end
  end

  -- ------------------------------------------------------------------ switching in
  local ENTRY_LINE = { PRESSURE = "%s is exerting its pressure!", MOLDBREAKER = "%s breaks the mold!",
    TERAVOLT = "%s is radiating a bursting aura!", TURBOBLAZE = "%s is radiating a blazing aura!",
    AIRLOCK = "The effects of the weather disappeared.", CLOUDNINE = "The effects of the weather disappeared.",
    NEUTRALIZINGGAS = "Neutralizing gas filled the area!", UNNERVE = "%s's team is too nervous to eat Berries!",
    ASONEGLASTRIER = "%s's team is too nervous to eat Berries!", ASONESPECTRIER = "%s's team is too nervous to eat Berries!" }
  local UNNERVING = { UNNERVE = true, ASONEGLASTRIER = true, ASONESPECTRIER = true }
  -- Illusion: named and shown as the party's last Pokemon that can battle (none when that is
  -- itself: a wild one, or the last of its team)
  local function disguised(A, b)
    if not b or not A.disguise or A:hp(b) <= 0 or ab(A, b) ~= "ILLUSION" or A:vol(b).illusionOn then return end
    local party, me, last = A:party(b) or {}, A:mon(b), nil
    for i = #party, 1, -1 do
      local x = party[i]
      if type(x) == "table" and (x.hp or 0) > 0 and not x.isEgg then last = x break end
    end
    if last and last ~= me and last.species ~= me.species and A:disguise(b, last) then A:vol(b).illusionOn = true end
  end
  core:on("arriving", function(A, ev) disguised(A, ev.battler) end)
  -- what coming in does at once: the end of what the one before it held up, a form its item
  -- gives, a disguise
  local function arrives(A, ev)
    local prev = ev.previous
    local f = A:field()
    if prev then
      local pid = raw(A, prev)
      if pid == "ZEROTOHERO" then
        f.heroes = f.heroes or setmetatable({}, { __mode = "k" })
        f.heroes[A:mon(prev)] = true
      end
      if UNNERVING[pid] then local o = A:foe(prev); if o then A:vol(o).unnerved = nil end end
    end
    local b = ev.battler
    -- a form a held item gives for the battle (Zacian's Rusted Sword)
    pcall(function()
      local ex = opts.mod and opts.mod.exports
      local host = ex and ex._forms
      local F = host and host.forms and host.forms()
      local rule = F and b and F.enterRule(A:mon(b))
      -- (shown as it comes in, with its line: "ZACIAN became the Crowned Sword!")
      if rule then form(A, b, rule.form, F.line(rule, true, A:mon(b)), "battle") end
    end)
    disguised(A, b)
  end
  -- what its ability does as it comes in, to the Pokemon that faces it
  local function acts(A, b)
    if not b or A:hp(b) <= 0 then return end
    local id = ab(A, b)
    if not id then return end
    local f, o = A:field(), A:foe(b)
    if id == "NEUTRALIZINGGAS" then f.gasOn = true end
    if ENTRY_LINE[id] then
      local who = (id == "UNNERVE" or UNNERVING[id]) and (o and A:name(o) or "The foe") or A:name(b)
      say(A, ENTRY_LINE[id], who)
    end
    if UNNERVING[id] and o then A:vol(o).unnerved = true end
    if STRONG[id] then startStrong(A, b, id) end
    if id == "EMBODYASPECT" then
      local stat = ASPECT[formIdOf(A, b) or ""]
      if stat then
        say(A, "The mask worn by %s shone brilliantly!", A:name(b))
        A:stages(b, { [stat] = 1 })
      end
    end
    -- Terapagos's Stellar Form: the weather and any terrain gone, once a battle
    if id == "TERAFORMZERO" then
      f.teraform = f.teraform or setmetatable({}, { __mode = "k" })
      local mon = A:mon(b)
      if not f.teraform[mon] then
        f.teraform[mon] = true
        local any = A:weather() ~= nil or f.terrain ~= nil or f.strong ~= nil
        if A:weather() or f.strong then A:clearWeather() end
        f.terrain, f.strong = nil, nil
        if any then say(A, "%s's %s cleared the field!", A:name(b), nameOf(id)) end
      end
    end
    -- (up: the foe it reads or changes still stands)
    local up = o ~= nil and A:hp(o) > 0
    local oid = up and ab(A, o) or nil
    if id == "TRACE" and oid and not core.abilityFlag("notrace", oid) and not core.fixedAbility(A, b) then
      core.setAbility(A, b, oid)
      say(A, "%s traced %s's %s!", A:name(b), A:name(o), nameOf(oid))
      if core.abilityEntered then core.abilityEntered(A, b) end
    elseif id == "DOWNLOAD" and up then
      local def, spd = A:stat(o, "defense"), A:stat(o, "spDef")
      say(A, "%s's %s!", A:name(b), nameOf(id))
      A:stages(b, def < spd and { attack = 1 } or { spAtk = 1 })
    elseif id == "FRISK" and up and A:item(o) then
      say(A, "%s frisked %s and found its %s!", A:name(b), A:name(o), A:itemName(A:item(o)))
    elseif id == "ANTICIPATION" and up then
      for _, mv in ipairs(A:moves(o)) do
        local d = A:moveDef(mv.id)
        if d and (d.power or 0) > 0 and (A:effectiveness(A:moveType(d), b) or 10) > 10 then
          say(A, "%s shuddered!", A:name(b))
          break
        end
      end
    elseif id == "FOREWARN" and up then
      local best, bp = nil, -1
      for _, mv in ipairs(A:moves(o)) do
        local d = A:moveDef(mv.id)
        if d and (d.power or 0) > bp then best, bp = d, d.power or 0 end
      end
      if best then say(A, "%s was alerted to %s!", A:name(b), best.name or best.id) end
    elseif id == "SCREENCLEANER" then
      for _, x in ipairs({ b, o }) do
        A:side(x).auroraVeil = nil
        if A.gen == 1 then x.reflect, x.lightScreen = nil, nil
        else
          local scr = A.battle.screens and A.battle.screens[A:sideName(x)]
          if scr then scr.reflect, scr.lightScreen = 0, 0 end
        end
      end
      say(A, "All screens on the field were cleansed!")
    elseif id == "TERASHIFT" then
      -- Terapagos' Terastal Form (picture, stats, HP, Tera Shell) for the rest of the battle; its
      -- line once (the form comes back on with it when it returns)
      local v = A:vol(b)
      f.tera = f.tera or setmetatable({}, { __mode = "k" })
      local mon = A:mon(b)
      v.teraShell = true
      local text = not f.tera[mon] and A:text("%s transformed into its Terastal Form!", A:name(b)) or nil
      f.tera[mon] = true
      if form(A, b, "TERAPAGOS_TERASTAL", text, "battle") then
        -- (the form's ability: on Red the battler's record stays the Pokemon's own)
        v.ability = "TERASHELL"
      else
        v.statOver = formStats(A, b, FORM.TERASTAL)
      end
    elseif id == "IMPOSTER" and up and A.canTransform and A:canTransform(b, o) then
      -- Imposter: the game's own Transform onto the foe facing it (held while the battle is being
      -- made, as a form's change is: src/forms/battle_gold.lua B.during)
      local ex = opts.mod and opts.mod.exports
      local P = ex and ex._formsBattle
      if P and P.during then P.during(A.battle, b, function() A:transform(b, o) end) else A:transform(b, o) end
    elseif id == "ZEROTOHERO" and f.heroes and f.heroes[A:mon(b)] then
      A:vol(b).statOver = formStats(A, b, FORM.HERO)
      form(A, b, "PALAFIN_HERO", A:text("%s underwent a heroic transformation!", A:name(b)), "battle")
    end
    retype(A, b)
  end
  core.entryActs = acts
  -- a Pokemon comes in: by a switch, or as one of the two a battle starts with (below). One whose
  -- entry waits (entryHeld, src/gen12/mech/arrival.lua) only takes the form and type it has
  local function cameIn(A, ev)
    arrives(A, ev)
    local b = ev.battler
    if not (b and A:vol(b).entryHeld) then acts(A, b)
    elseif A:hp(b) > 0 and ab(A, b) then retype(A, b) end
  end
  core:on("switchedIn", function(A, ev)
    local v = ev.battler and A:vol(ev.battler)
    if v then v.moreEntered = true end
    strongCheck(A, ev.previous)
    cameIn(A, ev)
  end)
  -- (abilities.lua core.reenter: its ability changed as it stood there)
  core.moreEntered = function(A, b) cameIn(A, { battler = b }) end
  core:on("endTurn", function(A) strongCheck(A) end)
  -- The two Pokemon a battle starts with come in too: its event, else the first turn's (a battle
  -- that began without one), once each. Without this a form taken on entering (a school, a
  -- Crowned Zacian) and an entry line only came at the end of the first turn.
  local function firstIn(A)
    for _, b in ipairs(core:entryOrder(A)) do
      if b and A:hp(b) > 0 then
        local v = A:vol(b)
        if not v.moreEntered then
          v.moreEntered = true
          cameIn(A, { battler = b })
        end
      end
    end
  end
  core:on("battleStarted", firstIn)
  core:on("turnStarted", firstIn)

  -- ------------------------------------------------------------------ the end of the turn
  core:on("endTurn", function(A)
    for _, b in ipairs({ A:battlers() }) do
      if b and A:hp(b) > 0 then
        local id = ab(A, b)
        local o = A:foe(b)
        if id == "BADDREAMS" and o and A:hp(o) > 0 and core.asleep(A, o) and not core:ask("noIndirect", A, o) then
          A:damage(o, math.max(1, math.floor(A:maxHp(o) / 8)), { text = A:text("%s is tormented!", A:name(o)) })
        elseif id == "MOODY" then
          local up, down = {}, {}
          for _, st in ipairs(FIVE) do
            if A:stage(b, st) < 6 then up[#up + 1] = st end
            if A:stage(b, st) > -6 then down[#down + 1] = st end
          end
          local change = {}
          if #up > 0 then change[up[A:rng(#up) + 1]] = 2 end
          local others = {}
          for _, st in ipairs(down) do if not change[st] then others[#others + 1] = st end end
          if #others > 0 then change[others[A:rng(#others) + 1]] = -1 end
          if next(change) then say(A, "%s's %s!", A:name(b), nameOf(id)); A:stages(b, change) end
        elseif id == "HARVEST" then
          local v = A:vol(b)
          local id2 = v.consumed
          if id2 and tostring(id2):find("BERRY") and not A:item(b) and (A:weather() == "sun" or A:rng(2) == 0) then
            A:setItem(b, id2)
            v.consumed = nil
            say(A, "%s harvested one %s!", A:name(b), A:itemName(id2))
          end
        elseif id == "HUNGERSWITCH" then
          local v = A:vol(b)
          v.hangry = not v.hangry
          if v.hangry then form(A, b, "MORPEKO_HANGRY") else form(A, b, nil) end
        elseif id == "CUDCHEW" then
          local v = A:vol(b)
          if v.cud and v.cud.turn < A:turn() and not A:item(b) and core.heldBerry then
            local berry = v.cud.id
            v.cud = nil
            A:setItem(b, berry)
            say(A, "%s's %s!", A:name(b), nameOf(id))
            pcall(core.heldBerry, A, b)
            if A:item(b) == berry then A:setItem(b, nil) end
          end
        end
        retype(A, b)
      end
    end
  end)

  -- ------------------------------------------------------------------ after the battle, and running
  local PICKUP = { "ORAN_BERRY", "SITRUS_BERRY", "LUM_BERRY", "LEPPA_BERRY", "CHESTO_BERRY", "PERSIM_BERRY" }
  core:on("battleEnded", function(A, ev)
    local p = A.battle and A.battle.player
    if not p then return end
    local items = A.battle.data and A.battle.data.items
    local lost = type(ev) == "table" and ev.result == "lose"
    for _, mon in ipairs(A:party(p) or {}) do
      if type(mon) == "table" and not mon.isEgg then
        local r = A.battle.data and A.battle.data.pokemon and A.battle.data.pokemon[mon.species]
        local id = core.abilityForMon and core.abilityForMon(r, mon.dvs, mon)
        local held = A.gen == 1 and (mon.extra and mon.extra.national_dex_gen3 and mon.extra.national_dex_gen3.item) or mon.item
        if id == "PICKUP" and (mon.hp or 0) > 0 and not held and A:rng(10) == 0 then
          local pick = PICKUP[A:rng(#PICKUP) + 1]
          if items and items[pick] then A:setItem(mon, pick) end
        elseif id == "HONEYGATHER" and not lost and not held and items and items.HONEY
            and A:rng(100) < math.ceil(math.max(1, math.min(100, mon.level or 1)) / 10) * 5 then
          -- Honey Gather: Honey after a battle not lost, fainted too (5% a ten levels)
          A:setItem(mon, "HONEY")
        end
      end
    end
  end)
  -- Ball Fetch: the first Poke Ball that misses in a battle, picked up at the end of that turn by
  -- your Pokemon with Ball Fetch holding nothing
  if opts.mod and opts.mod.events then
    opts.mod.events:on("battle.ball_thrown", function(ev)
      local A = core.lastAdapter
      if not (type(ev) == "table" and A and A.battle == ev.battle and not ev.caught and ev.ball) then return end
      local f = A:field()
      if f.ballFetched or ev.ball == "SAFARI_BALL" then return end
      local p = A.battle.player
      if p and A:hp(p) > 0 and ab(A, p) == "BALLFETCH" and not A:item(p) then
        f.ballFetched, f.fetch = true, ev.ball
      end
    end)
  end
  core:on("endTurn", function(A)
    local f = A:field()
    local ball = f.fetch
    if not ball then return end
    f.fetch = nil
    local p = A.battle.player
    if p and A:hp(p) > 0 and not A:item(p) then
      A:setItem(p, ball)
      say(A, "%s found a %s!", A:name(p), A:itemName(ball))
    end
  end)
  if opts.mod and opts.mod.hooks then
    pcall(function()
      opts.mod.hooks:wrap("battle.run", function(nextFn, c, ...)
        local A = core.lastAdapter
        local battle = type(c) == "table" and (c.battle or c) or nil
        local p = A and battle and A.battle == battle and A.battle.player or nil
        if p and ab(A, p) == "RUNAWAY" then return true end
        -- a trapped Pokemon can't run (Shadow Tag, Arena Trap, Magnet Pull, Ingrain, Block, Jaw
        -- Lock, Octolock...: core "trapped", asked till now only for switching); a Ghost type can
        if p and core.hooks.trapped and core:ask("trapped", A, p) and not A:hasType(p, "GHOST") then
          return false
        end
        return nextFn(c, ...)
      end)
    end)
  end
end
