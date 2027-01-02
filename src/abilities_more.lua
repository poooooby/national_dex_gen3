-- The rest of the newer abilities on Gen 3 (data/abilities.lua ids 130+; src/abilities.lua names
-- them, sets the species' ability pairs and answers `abilityOf`, as for its own 52).
--
-- Every one acts through a wrap of the battle's own functions or a battle hook, the way
-- src/abilities.lua's do. Battle state lives on the battlers and the battle (fields `__ndxAb*`),
-- never on the party Pokemon (it would be saved). The process-wide wraps read the newest install
-- through a hub (`Abilities.__ndxMoreHub`: games switch in-process).
--   hooks (at load)
--     battle.damage      power and damage: Sheer Force, the type and move-kind boosters, the Ruin
--                        four, the auras, Stakeout, Supreme Overlord, Fur Coat, Punk Rock, Water
--                        Bubble, Purifying Salt, Shadow Shield, Disguise, Ice Face, Anger Point,
--                        Analytic, Flare / Toxic Boost, Solar Power, the partner boosters (Battery,
--                        Power Spot, Steely Spirit, Friend Guard), Ice Scales, Grass Pelt, Tera Shell
--     battle.crit        Merciless          battle.accuracy   Victory Star, Tangled Feet, Wonder
--                                                              Skin, No Guard
--     battle.turn_order  Quick Draw, Mycelium Might (Triage, Gale Wings: RealAbilities.priorityOf)
--     battle.fainted     Soul-Heart, Receiver, Power of Alchemy, Commander's release
--     battle.ball_thrown Ball Fetch
--   engine wraps (on game.ready)
--     Adapter.new        abilityOf (Neutralizing Gas, Mold Breaker & co.), canApplyStatus (the
--                        status guards, Corrosion), applyHpLoss / sayText (Magic Guard, Overcoat,
--                        Poison Heal, Magic Bounce's line)
--     Damage.calc        Unaware, Scrappy / Mind's Eye, Infiltrator's screens, Refrigerate /
--                        Galvanize / Pixilate, Liquid Voice, Aura Wheel in Hangry Mode
--     Hit.run            Sheer Force, Skill Link, Infiltrator, Unseen Fist, the priority blockers,
--                        Telepathy, Protean / Libero, Long Reach, Stance Change, Gulp Missile,
--                        Disguise's break, Dancer
--     Effects.run        the priority blockers, Good as Gold, Aroma Veil, Overcoat's powder,
--                        Corrosion, Stance Change, Protean / Libero, Dancer
--     Ctx.accuracyCheck  No Guard, Unaware / Mind's Eye (accuracy and evasion stages)
--     Ab.switchIn        the entry abilities (Download, Forewarn, the surges, Intrepid Sword,
--                        Imposter, Tera Shift, Costar, Curious Medicine, Hospitality, Commander...)
--     Ab.absorb          Well-Baked Body, Earth Eater, Wind Rider
--     Ab.onDamage        the abilities a hit sets off (on either side; Perish Body, Illusion's
--                        break), Long Reach's no-contact
--     Ab.endTurn         Bad Dreams, Slow Start, Hunger Switch, Cud Chew, the form checks, Solar
--                        Power, Moody, Harvest, Healer
--     Ab.switchOut       Zero to Hero
--     Ab.runIntimidate   Scrappy, Guard Dog, Full Metal Body, Contrary, Simple, Mirror Armor
--     Secondary.changeStat / set   Contrary, Simple, Full Metal Body, Mind's Eye,
--                        Opportunist, Mirror Armor; Sheer Force
--     HeldItems.of / has / normal         Klutz, Unnerve, Gluttony, Gorilla Tactics; Ripen,
--                        Cheek Pouch, Cud Chew, Harvest, Symbiosis
--     Engine.resolveMove Steadfast, Magic Bounce (the cart's Magic Coat), Commander, the mover
--                        (Mirror Armor)       Engine.selfHit   (Magic Guard lets confusion hurt)
--     Engine.resolveTarget                 Stalwart, Propeller Tail, Snipe Shot, Rage Powder
--     Engine.canSwitch                     Commander     Ab.soundproofBlocks   Comatose's Sleep Talk
--     Hit.dealDamage                       the abilities each hit of several sets off
--     State.makeBattler / new / displayName, Ui.draw      Illusion (looks and name only)
--     RealAbilities.speedModifiers / priorityOf   Unburden, Slow Start, Surge Surfer, Quick Feet;
--                        Triage, Gale Wings
--     the held items' core (src/held/gen3.lua)    Klutz, Unnerve, Gluttony, Ripen, Cheek
--                        Pouch, Magic Guard for the newer items
-- Forms that change in battle (Stance Change, Schooling, Shields Down, Zero to Hero, Ice Face)
-- keep their picture: their stats go on `__ndxStat`, which src/move_rules.lua's damage and
-- RealAbilities' turn order already read. Everything runs protected: an error leaves the game's
-- own result.

local More = {}

local function set(list)
  local t = {}
  for _, k in ipairs(list) do t[k] = true end
  return t
end

local function letters(s) return (tostring(s or ""):upper():gsub("[^%w]", "")) end

-- What other abilities and moves may do to an ability is in data/ability_flags.lua, asked through
-- C.abFlag(list, key): breakable (Mold Breaker sets it aside), cantsuppress (Neutralizing Gas,
-- Gastro Acid, Worry Seed, Mummy... leave it), noreceiver, notrace, failroleplay, noentrain,
-- failskillswap.
-- the -ate abilities: Normal moves of another type, 1.2x
local ATE = { REFRIGERATE = "ICE", GALVANIZE = "ELECTRIC", PIXILATE = "FAIRY", AERILATE = "FLYING",
  DRAGONIZE = "DRAGON" }

-- the strong weathers (Primal Groudon / Kyogre, Mega Rayquaza): the weather they bring, lasting
-- while one of them is out (st.__ndxAbStrong = { kind = ability, weather }); the words for each
local STRONG = {
  PRIMORDIAL_SEA = { weather = "RAIN", start = "A heavy rain began to fall!", anim = "RAIN_CONTINUES",
    stays = "There is no relief from this heavy rain!", ends = "The heavy rain has lifted!" },
  DESOLATE_LAND = { weather = "SUN", start = "The sunlight turned extremely harsh!", anim = "SUN_CONTINUES",
    stays = "The extremely harsh sunlight was not lessened at all!", ends = "The harsh sunlight faded!" },
  DELTA_STREAM = { weather = "STRONG_WINDS", start = "Mysterious strong winds are protecting FLYING-type POKeMON!",
    stays = "The mysterious strong winds blow on regardless!", ends = "The mysterious strong winds have dissipated!" },
}
-- the weather moves a strong weather stops (the cart's effect ids)
local WEATHER_MOVES = { EXP_WEATHER_SUNNY = true, EXP_WEATHER_RAINY = true, EXP_WEATHER_SANDSTORM = true,
  EXP_WEATHER_HAIL = true }
-- Parental Bond: never a second hit for these (multi-hit, charging, fixed damage, self-KO...)
local NO_BOND = { "MULTI_HIT", "DOUBLE_HIT", "TWINEEDLE", "TRIPLE_KICK", "EXPLOSION", "RAZOR_WIND", "SOLAR_BEAM",
  "SKY_ATTACK", "SKULL_BASH", "SEMI_INVULNERABLE", "FUTURE_SIGHT", "ROLLOUT", "FURY_CUTTER", "BIDE", "UPROAR",
  "RAMPAGE", "DRAGON_RAGE", "SONICBOOM", "LEVEL_DAMAGE", "SUPER_FANG", "PSYWAVE", "ENDEAVOR", "COUNTER",
  "MIRROR_COAT", "OHKO", "SPIT_UP", "BEAT_UP", "FOCUS_PUNCH", "SNORE", "PURSUIT"}
local DONDOZO = 977 + 64                       -- Commander's partner, by its slot (dex + 64)
local MOLD = set{ "MOLD_BREAKER", "TURBOBLAZE", "TERAVOLT", "MYCELIUM_MIGHT" }
local MOLD_MOVES = set{ "SUNSTEELSTRIKE", "MOONGEISTBEAM", "PHOTONGEYSER", "MENACINGMOONRAZEMAELSTROM",
  "LIGHTTHATBURNSTHESKY", "SEARINGSUNRAZESMASH" }
-- another mod's moves that ignore abilities, by number (More.addMoldMove: G-Max Drum Solo ...)
local MOLD_NUMS = {}
local REVENGE = set{ "METALBURST", "COMEUPPANCE" }        -- pay the damage back (Forewarn)
local PRIORITY_BLOCK = set{ "QUEENLY_MAJESTY", "DAZZLING", "ARMOR_TAIL" }
local MENTAL = set{ "TAUNT", "TORMENT", "ENCORE", "DISABLE", "HEALBLOCK", "ATTRACT" }
-- Sheer Force: the added-effect kinds it takes from the cart's own moves (EffectIds.SECONDARY's
-- `eff`; the newer moves are on data/move_flags.lua's `secondary` list), and the newer moves it only
-- makes stronger
local SHEER_BOOST = set{ "ELECTROSHOT", "ORDERUP" }
local SHEER = set{ "POISON", "BURN", "FREEZE", "PARALYSIS", "FLINCH", "TRI_ATTACK", "ATK_MINUS_1",
  "DEF_MINUS_1", "SPD_MINUS_1", "SP_ATK_MINUS_1", "SP_DEF_MINUS_1", "ACC_MINUS_1", "CONFUSION",
  "DEF_PLUS_1", "ATK_PLUS_1", "ALL_STATS_UP", "TOXIC" }
-- the in-battle forms' base stats (attack, defense, spAtk, spDef, speed)
local FORM = {
  BLADE = { atk = 140, def = 50, spa = 140, spd = 50, spe = 60 },      -- Aegislash
  SHIELD = { atk = 50, def = 140, spa = 50, spd = 140, spe = 60 },
  SCHOOL = { atk = 140, def = 130, spa = 140, spd = 135, spe = 30 },   -- Wishiwashi
  CORE = { atk = 100, def = 60, spa = 100, spd = 60, spe = 120 },      -- Minior
  HERO = { atk = 160, def = 97, spa = 106, spd = 87, spe = 100 },      -- Palafin
  NOICE = { atk = 80, def = 70, spa = 65, spd = 50, spe = 130 },       -- Eiscue
  TERASTAL = { atk = 95, def = 110, spa = 105, spd = 110, spe = 85 },  -- Terapagos
}
-- Minior's Core: its own colour for life, by its personality (the MINIOR look in
-- data/form_looks.lua: bucket n of 7, as the evolutions' `pick` counts)
local MINIOR_CORES = { [0] = "MINIOR_RED", "MINIOR_ORANGE", "MINIOR_YELLOW", "MINIOR_GREEN", "MINIOR_BLUE",
  "MINIOR_INDIGO", "MINIOR_VIOLET" }
local function miniorCore(mon)
  local p = tonumber(type(mon) == "table" and mon.personality) or 0
  return MINIOR_CORES[(math.floor(p / 65536) % 65536) % 7]
end
local INDIRECT_BEFORE = set{ "STRINGID_PKMNBUFFETEDBYSANDSTORM", "STRINGID_PKMNPELTEDBYHAIL",
  "STRINGID_PKMNHURTBYPOISON", "STRINGID_PKMNHURTBYBURN", "STRINGID_PKMNLOCKEDINNIGHTMARE",
  "STRINGID_PKMNAFFLICTEDBYCURSE", "STRINGID_PKMNHURTBY", "STRINGID_PKMNCRASHED" }
local INDIRECT_AFTER = set{ "STRINGID_PKMNHITWITHRECOIL", "STRINGID_PKMNHURTBYSPIKES",
  "STRINGID_PKMNSAPPEDBYLEECHSEED", "STRINGID_ITSUCKEDLIQUIDOOZE", "STRINGID_PKMNHURTSWITH" }
-- the weather's damage, and the abilities besides Magic Guard it passes by (the cart's Sand Veil is
-- the engine's own)
local WEATHER_CHIP = {
  STRINGID_PKMNBUFFETEDBYSANDSTORM = set{ "OVERCOAT", "SAND_RUSH", "SAND_FORCE" },
  STRINGID_PKMNPELTEDBYHAIL = set{ "OVERCOAT", "SNOW_CLOAK", "ICE_BODY" },
}

local function safe(fn, ...)
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  return nil
end

local function wrapText(s)
  local out, line = {}, ""
  for word in tostring(s):gmatch("%S+") do
    if line == "" then line = word
    elseif #line + 1 + #word <= 26 then line = line .. " " .. word
    else out[#out + 1] = line; line = word end
  end
  if line ~= "" then out[#out + 1] = line end
  return table.concat(out, "\n")
end

local function contact(move) return ((tonumber(move and move.flags) or 0) % 2) == 1 end
-- what lasts for a Pokemon through the battle, past its switches (a battler is built anew each
-- time it comes in): kept on the battle, by the party mon, never on the mon (it would be saved)
local function monState(ad, b)
  local st = ad and ad._st
  if not (st and type(b) == "table") then return {} end
  st.__ndxAbMonState = st.__ndxAbMonState or setmetatable({}, { __mode = "k" })
  local mon = b.mon or b
  st.__ndxAbMonState[mon] = st.__ndxAbMonState[mon] or {}
  return st.__ndxAbMonState[mon]
end
-- the kind of held item a battler holds (src/held/gen3.lua's hub): Loaded Dice, Float Stone,
-- Safety Goggles ride on the abilities' seams below
local function heldKind(b)
  local ok, HI = pcall(require, "src.core.game3.battle.held_items")
  local h = ok and type(HI) == "table" and HI.__ndxHeldHub
  return h and h.kindOf and h.kindOf(b) or nil
end

-- ------------------------------------------------------------------ the context
-- Built by install(); the hooks and wraps read it through the hub.
local function newContext(opts)
  local require, log = opts.require, opts.log
  local C = { require = require, log = log, names = {}, flags = opts.flags or {}, RA = opts.abilities,
    MoveField = opts.moveField, MoveEffects = opts.moveEffects, MoveRules = opts.moveRules }
  for _, d in ipairs((opts.data or {}).defs or {}) do C.names[d.key] = d.name end
  local function req(name) local ok, m = pcall(require, name); return ok and m or nil end
  C.Types = req("src.core.game3.battle.types")
  C.ID = (C.Types and C.Types.ID) or {}
  C.Secondary = req("src.core.game3.battle.effects.secondary")
  C.State = req("src.core.game3.battle.state")
  C.Moves = req("src.core.game3.battle.moves")
  C.HeldItems = req("src.core.game3.battle.held_items")
  C.ItemsData = req("src.core.game3.items_data")
  C.Pokemon = req("src.core.game3.pokemon")
  C.Engine = req("src.core.game3.battle.engine")
  C.Ab = req("src.core.game3.battle.abilities")
  C.EffectIds = req("src.core.game3.battle.effect_ids")

  function C.ab(ad, b)
    if not (ad and b) then return nil end
    local ok, n = pcall(ad.abilityOf, ad, b)
    return ok and n or nil
  end
  function C.nameOf(key)
    if C.names[key] then return C.names[key] end
    local ok, n = pcall(C.Ab.name, key)
    return ok and n or tostring(key or ""):gsub("_", " ")
  end
  function C.who(ad, b)
    if C.State and C.State.prefixedName then
      local ok, n = pcall(C.State.prefixedName, ad._st, b)
      if ok and n then return n end
    end
    return (ad.displayName and ad:displayName(b)) or "POKeMON"
  end
  function C.say(ad, fmt, ...) ad:say(wrapText(string.format(fmt, ...))) end
  function C.stat(ad, b, stat, delta, flags)
    if not (C.Secondary and b and b.stages) then return nil end
    return safe(C.Secondary.changeStat, ad, b, stat, delta, flags or {})
  end
  function C.hasType(b, t) return b ~= nil and t ~= nil and (b.type1 == t or b.type2 == t) end
  -- a move's number and letters-only name ("WATERPULSE"), from a move record or a number
  function C.moveNum(move, num)
    num = tonumber(num)
    if num then return num end
    if type(move) == "table" then
      num = tonumber(move.numId) or tonumber(move.num) or tonumber(move.index)
      if not num and move.id and C.Moves and C.Moves.numForName then num = safe(C.Moves.numForName, move.id) end
    elseif move ~= nil then
      num = tonumber(move)
      if not num and C.Moves and C.Moves.numForName then num = safe(C.Moves.numForName, move) end
    end
    return num
  end
  function C.moveKey(move, num)
    num = C.moveNum(move, num)
    local name = num and C.Moves and C.Moves.constName and safe(C.Moves.constName, num)
    if not name and type(move) == "table" then name = move.id end
    return letters(name)
  end
  function C.flag(kind, move, num)
    local list = C.flags[kind]
    return list ~= nil and list[C.moveKey(move, num)] == true
  end
  -- data/ability_flags.lua's lists, by the battle's name for an ability (the answers are kept)
  local abFlags = {}
  for kind, list in pairs(opts.abilityFlags or {}) do
    abFlags[kind] = setmetatable({}, { __index = function(t, key)
      local yes = list[letters(key)] == true
      rawset(t, key, yes)
      return yes
    end })
  end
  function C.abFlag(kind, key)
    local list = abFlags[kind]
    return list ~= nil and key ~= nil and list[key]
  end
  function C.moveRec(num)
    return num and C.Moves and safe(C.Moves.get, num) or nil
  end
  function C.isStatusMove(move) return (tonumber(move and move.power) or 0) == 0 end
  function C.physical(mtype) return C.Types and C.Types.isPhysical and C.Types.isPhysical(tonumber(mtype) or 0) or false end
  function C.weather(ad)
    local st = ad and ad._st
    if not st then return nil end
    local okR, Rules = pcall(require, "src.core.game3.battle.rules")
    if okR and Rules.weather and Rules.weather.effective then
      local ok, w = pcall(Rules.weather.effective, st, ad)
      if ok then return w end
    end
    return st.weather
  end
  function C.terrain(ad)
    local f = ad and ad._st and ad._st.__ndxField
    return f and (f.terrainTurns or 0) > 0 and f.terrain or nil
  end
  -- b's standing foes (both in a double battle; none fainted) and its standing partner (nil in a
  -- single battle): src/abilities.lua's, the one copy
  function C.foes(ad, b) return C.RA and C.RA.foesOf(ad, b) or {} end
  function C.partner(ad, b) return C.RA and C.RA.partnerOf(ad, b) or nil end
  function C.anyActive(ad, key, except)
    for _, x in ipairs(ad:activeBattlers() or {}) do
      if x ~= except and ad:hp(x) > 0 and C.ab(ad, x) == key then return x end
    end
    return nil
  end
  function C.item(b) return tonumber(b and b.item) or 0 end
  -- the cart's Berries and the newer ones (src/move_rules.lua's, the one copy)
  function C.isBerry(item)
    return item > 0 and C.MoveRules ~= nil and C.MoveRules.isBerry(item) or false
  end
  function C.setItem(b, item)
    b.item = item
    if item == 0 then b.expUsedHeldItem = nil end
    if C.Secondary and C.Secondary.persistItem then pcall(C.Secondary.persistItem, b, item) end
  end
  function C.itemName(item)
    local ok, n = pcall(function() return C.ItemsData.displayName(item) end)
    return ok and n and tostring(n):upper() or "ITEM"
  end
  -- an ability the battle treats as its own (Skill Swap's slot: the engine's traced ability)
  function C.setAbility(b, key)
    b.expTracedAbility = key
    b.expAbilitySuppressed = nil
  end
  -- a form's stats from its base stats and the Pokemon's own IVs, EVs, level and nature
  function C.formStats(b, base)
    local mon = b.mon or {}
    local level = tonumber(mon.level) or 50
    local ivs, evs = mon.ivs or {}, mon.evs or {}
    local nature = (tonumber(mon.personality) or 0) % 25
    local up, down = math.floor(nature / 5), nature % 5
    local order = { "atk", "def", "spe", "spa", "spd" }
    local out = {}
    for i, k in ipairs(order) do
      local n = math.floor(((2 * base[k] + (tonumber(ivs[k]) or 0) + math.floor((tonumber(evs[k]) or 0) / 4)) * level) / 100) + 5
      local mul = 1
      if up ~= down then
        if up == i - 1 then mul = 1.1 elseif down == i - 1 then mul = 0.9 end
      end
      out[k] = math.floor(n * mul)
    end
    return { attack = out.atk, defense = out.def, speed = out.spe, spAtk = out.spa, spDef = out.spd }
  end
  function C.setForm(b, base)
    b.__ndxStat = base and C.formStats(b, base) or nil
  end
  -- A form with its own picture, types and stats (src/forms/battle_gen3.lua, reached through the
  -- engine's hub): the battler becomes form `id` from `text`'s line on; id nil puts it back.
  -- scope "active" (gone when it switches out) or "battle" (put back on when it returns).
  -- Without the presenter, or for a Pokemon that is not that form's base, only the stats change
  -- (`base`, as before) and the line is said.
  function C.form(ad, b, id, base, text, scope)
    local FB = C.Engine and rawget(C.Engine, "__ndxFormsBattle")
    local done = false
    if FB and FB.show and FB.restore then
      if id then
        local slot, rule = nil, nil
        if FB.fits then slot, rule = FB.fits(b, id) end
        if slot then
          done = FB.show(ad, b, slot, text, { scope = scope or "active", keepAbility = true, hp = rule and rule.hp }) == true
        end
      else
        done = FB.restore(ad, b, text) == true
      end
    end
    if not done then
      C.setForm(b, base)
      if text then C.say(ad, "%s", text) end
    end
    return done
  end
  -- switching a Pokemon out (the player picks the next one; the foe takes its best)
  function C.switchOut(ad, b)
    local E, st = C.Engine, ad._st
    if not (E and st) then return nil end
    if st.wild and b.side == "enemy" then
      ad:pushEvent({ kind = "switch_out", side = b.side, reason = "flee" })
      st.over, st.result, st.endReason = true, "run", "fled"
      ad:pushEvent({ kind = "end", result = "run", reason = "fled" })
      C.say(ad, "%s fled from battle!", C.who(ad, b))
      return nil
    end
    local who = st.double and b.id or b.side
    local candidates = E.switchCandidates(st, who)
    if #candidates == 0 then return nil end
    local slot = candidates[1]
    if type(st.batonPassChooser) == "function" then
      local ok, v = pcall(st.batonPassChooser, b.side, candidates)
      for _, c in ipairs(candidates) do if ok and c == tonumber(v) then slot = c end end
    elseif (st.link or b.side == "player") and st.interactiveChoices and coroutine.running() then
      local v = tonumber(coroutine.yield({ kind = "baton_pass", side = b.side, battler = b.id, candidates = candidates }))
      for _, c in ipairs(candidates) do if c == v then slot = c end end
    elseif b.side == "enemy" then
      local pick = E.mostSuitableMon(st, ad, st.double and b.id or "enemy")
      for _, c in ipairs(candidates) do if c == pick then slot = c end end
    end
    local nb = E.performSwitch(st, ad, who, slot, { reason = "switch" })
    if nb then
      local okS, SwitchSeq = pcall(require, "src.core.game3.battle.switch_seq")
      local okT, BattleText = pcall(require, "src.core.game3.battle.battle_text")
      if okS and okT then
        local fill = SwitchSeq.switchInFill(st, nb)
        local text = BattleText.get(BattleText.SWITCHINMON, fill)
        ad:pushEvent({ kind = "msg", text = text, wait = 0, id = (BattleText.key(BattleText.SWITCHINMON, fill)) })
        ad._say(text)
      end
      E.switchInEffects(st, ad, nb, { spikes = true, deferIntimidate = true, midTurn = true })
    end
    return nb
  end
  return C
end

-- ------------------------------------------------------------------ hooks (at load)
function More.hooks(mod)
  More._mod = mod
  local function ctx() return More._ctx end
  local Battle
  local function adapter()
    if not Battle then
      local C = ctx()
      local ok, B = pcall(C and C.require or require, "src.core.game3.battle")
      Battle = ok and B or nil
    end
    return Battle and Battle._adapter
  end

  -- damage: the final number
  mod.hooks:wrap("battle.damage", function(nextFn, c)
    local C = ctx()
    local dmg, info = nextFn(c)
    if not (C and type(c) == "table" and type(info) == "table" and type(c.user) == "table"
        and type(c.target) == "table") then return dmg, info end
    local ok, d = pcall(More.damage, C, adapter(), c, tonumber(dmg) or 0, info)
    if ok and d then return d, info end
    return dmg, info
  end)

  mod.hooks:wrap("battle.crit", function(nextFn, c)
    local C = ctx()
    if C and type(c) == "table" and type(c.attacker) == "table" and type(c.target) == "table" then
      local ad = adapter()
      if C.ab(ad, c.attacker) == "MERCILESS" and ad then
        local s = ad:status(c.target)
        if s == "PSN" or s == "TOX" then return true end
      end
    end
    return nextFn(c)
  end)

  mod.hooks:wrap("battle.accuracy", function(nextFn, c)
    local C = ctx()
    if C and type(c) == "table" and tonumber(c.accuracy) and type(c.user) == "table" then
      local ad = adapter()
      local ua, ta = C.ab(ad, c.user), C.ab(ad, c.target)
      if ua == "NO_GUARD" or ta == "NO_GUARD" then
        c.accuracy = 100
      else
        -- Victory Star: the holder's moves and its partner's
        if ua == "VICTORY_STAR" then c.accuracy = math.floor(c.accuracy * 11 / 10) end
        if C.ab(ad, C.partner(ad, c.user)) == "VICTORY_STAR" then c.accuracy = math.floor(c.accuracy * 11 / 10) end
        if ta == "TANGLED_FEET" and c.target and (c.target.confusionTurns or 0) > 0 then
          c.accuracy = math.floor(c.accuracy / 2)
        end
        -- Wonder Skin: a status move's own accuracy counts as 50 (the stages stay worked in)
        local base = tonumber(c.move and c.move.accuracy) or 0
        if ta == "WONDER_SKIN" and base > 50 and c.target ~= c.user and C.isStatusMove(c.move) then
          c.accuracy = math.floor(c.accuracy * 50 / base)
        end
      end
    end
    return nextFn(c)
  end)

  -- turn order inside a priority bracket: Quick Draw first, Mycelium Might's status moves last
  mod.hooks:wrap("battle.turn_order", function(nextFn, a, aMove, b, bMove, tctx)
    local C = ctx()
    if not (C and a and b and aMove and bMove) then return nextFn(a, aMove, b, bMove, tctx) end
    local ok, decided = pcall(function()
      local ad = adapter()
      local RA = C.RA
      local pa = RA and RA.priorityOf and RA.priorityOf(ad, a, aMove) or tonumber(aMove.priority) or 0
      local pb = RA and RA.priorityOf and RA.priorityOf(ad, b, bMove) or tonumber(bMove.priority) or 0
      if pa ~= pb then return nil end
      local st = ad and ad._st
      local turn = st and st.turn or 0
      local function drew(x, mv)
        if C.ab(ad, x) ~= "QUICK_DRAW" or C.isStatusMove(mv) then return false end
        local q = x.__ndxAbQuickDraw
        if not (q and q.turn == turn) then
          q = { turn = turn, yes = ad:roll(1, 100) <= 30 }
          x.__ndxAbQuickDraw = q
          if q.yes then C.say(ad, "%s's QUICK DRAW let it move first!", C.who(ad, x)) end
        end
        return q.yes
      end
      local qa, qb = drew(a, aMove), drew(b, bMove)
      if qa ~= qb then return qa end
      local ma = C.ab(ad, a) == "MYCELIUM_MIGHT" and C.isStatusMove(aMove)
      local mb = C.ab(ad, b) == "MYCELIUM_MIGHT" and C.isStatusMove(bMove)
      if ma ~= mb then return mb end
      return nil
    end)
    if ok and decided ~= nil then return decided end
    return nextFn(a, aMove, b, bMove, tctx)
  end)

  -- Soul-Heart: any faint; Receiver / Power of Alchemy: the partner's
  mod.events:on("battle.fainted", function(ev)
    local C = ctx()
    local ad = adapter()
    if not (C and ad and type(ev) == "table" and type(ev.battler) == "table") then return end
    pcall(function()
      for _, x in ipairs(ad:activeBattlers() or {}) do
        if x ~= ev.battler and ad:hp(x) > 0 and C.ab(ad, x) == "SOUL_HEART" then C.stat(ad, x, "spAtk", 1) end
      end
    end)
    pcall(More.partnerFainted, C, ad, ev.battler)
    pcall(More.gasGone, C, ad, ev.battler)
    pcall(More.strongCheck, C, ad, ev.battler)
  end)

  -- Ball Fetch: the first Poke Ball that fails, picked up by a Pokemon holding nothing
  mod.events:on("battle.ball_thrown", function(ev)
    local C = ctx()
    local ad = adapter()
    if not (C and ad and ad._st and type(ev) == "table") or ev.caught then return end
    pcall(function()
      local st = ad._st
      local ball = tonumber(ev.ballId) or 0
      if st.__ndxAbFetched or ball <= 0 then return end
      for _, x in ipairs(ad:activeBattlers() or {}) do
        if x.side == "player" and ad:hp(x) > 0 and C.ab(ad, x) == "BALL_FETCH" and C.item(x) == 0 then
          st.__ndxAbFetched = true
          C.setItem(x, ball)
          C.say(ad, "%s found a %s!", C.who(ad, x), C.itemName(ball))
          return
        end
      end
    end)
  end)
end

-- a partner fainted: Receiver and Power of Alchemy take its ability; Commander lets go
function More.partnerFainted(C, ad, fainted)
  local p = C.partner(ad, fainted)
  if not p then return end
  if p.__ndxAbCommanding == fainted then
    p.__ndxAbCommanding, p.semiInvulnerable = nil, nil
  end
  local k = C.ab(ad, p)
  if k ~= "RECEIVER" and k ~= "POWER_OF_ALCHEMY" then return end
  local raw = ad.__ndxRawAbility
  local gone = raw and raw(ad, fainted) or C.ab(ad, fainted)
  if not gone or C.abFlag("noreceiver", gone) then return end
  C.setAbility(p, gone)
  C.say(ad, "%s's %s took on %s!", C.who(ad, p), C.nameOf(k), C.nameOf(gone))
end

-- The last Neutralizing Gas leaves (switched out or fainted): the abilities it kept quiet work
-- again, those that act on entry at once
function More.gasGone(C, ad, leaving)
  local st, raw = ad and ad._st, ad and ad.__ndxRawAbility
  if not (st and st.__ndxAbGas and raw) or raw(ad, leaving) ~= "NEUTRALIZING_GAS" then return end
  for _, x in ipairs(ad:activeBattlers() or {}) do
    if x ~= leaving and ad:hp(x) > 0 and raw(ad, x) == "NEUTRALIZING_GAS" then return end
  end
  st.__ndxAbGas = nil
  C.say(ad, "The effects of the neutralizing gas wore off!")
  -- (the one leaving is out of Intimidate's reach, as behind a Substitute)
  local sub = leaving.substituteHP
  leaving.substituteHP = 1
  pcall(function()
    for _, x in ipairs(ad:activeBattlers() or {}) do
      local k = x ~= leaving and ad:hp(x) > 0 and raw(ad, x)
      if k and not C.abFlag("cantsuppress", k) and heldKind(x) ~= "abilityShield" then
        x.expIntimidated = nil
        C.Ab.switchIn(ad, x)
      end
    end
    for _ = 1, 4 do if not C.Ab.runIntimidate(ad) then break end end
    C.Ab.runTrace(ad)
  end)
  leaving.substituteHP = sub
end

-- ------------------------------------------------------------------ the strong weathers
-- Cloud Nine / Air Lock out: no weather counts
function More.weatherQuiet(C, ad)
  for _, x in ipairs(ad:activeBattlers() or {}) do
    local k = C.ab(ad, x)
    if (k == "CLOUD_NINE" or k == "AIR_LOCK") and ad:hp(x) > 0 then return true end
  end
  return false
end

-- Parental Bond's second hit: not for a move that hits more than once already, charges, does
-- fixed damage or knocks its user out, nor one that hits two Pokemon in a double battle
function More.bondable(C, M)
  local eff = tonumber(M.effect) or 0
  local E = C.EffectIds
  if E then
    for _, n in ipairs(NO_BOND) do
      if E[n] ~= nil and E[n] == eff then return false end
    end
  end
  local st = M.adapter and M.adapter._st
  local tg = tonumber(M.move and M.move.target) or 0
  if st and st.double and (tg == 8 or tg == 32) then return false end
  return true
end

-- one of the three comes in: its weather, until it leaves
function More.startStrong(C, ad, b, k)
  local s = STRONG[k]
  local st = ad._st
  if not (s and st) then return false end
  local cur = st.__ndxAbStrong
  if cur and cur.kind == k and st.weather == s.weather then return false end
  st.__ndxAbStrong = { kind = k, weather = s.weather }
  st.weather, st.weatherTurns = s.weather, 0
  C.say(ad, s.start)
  if s.anim then pcall(ad.playAnim, ad, "general", s.anim, nil, nil) end
  return true
end

-- after anything that may have changed the weather (an entry ability, Orichalcum Pulse): a strong
-- weather's holder still out keeps it; none out any more, it ends
function More.strongCheck(C, ad, leaving)
  local st = ad and ad._st
  local cur = st and st.__ndxAbStrong
  if not cur then return false end
  local s = STRONG[cur.kind]
  local holder = false
  for _, x in ipairs(ad:activeBattlers() or {}) do
    if x ~= leaving and ad:hp(x) > 0 and C.ab(ad, x) == cur.kind then holder = true break end
  end
  if not holder then
    st.__ndxAbStrong = nil
    if st.weather == cur.weather then st.weather, st.weatherTurns = nil, 0 end
    C.say(ad, s.ends)
    return true
  end
  if st.weather ~= cur.weather then
    st.weather, st.weatherTurns = cur.weather, 0
    C.say(ad, s.stays)
    return true
  end
  return false
end

-- whether everyone else on the field has had their turn (Analytic)
function More.movesLast(C, ad, b)
  local willMove = C.MoveRules and C.MoveRules.willMove
  if not willMove then return false end
  for _, x in ipairs(ad:activeBattlers() or {}) do
    if x ~= b and ad:hp(x) > 0 and willMove(ad._st, x) then return false end
  end
  return true
end

-- whether Slow Start still holds its Pokemon back: five turns from coming in, or from the moment it
-- got the ability (Skill Swap, Trace...)
local function slowStart(b)
  if b.__ndxAbSlowStart == nil then b.__ndxAbSlowStart = 5 end
  return b.__ndxAbSlowStart > 0
end

-- ------------------------------------------------------------------ the damage hook
-- c: the battle.damage call (user, target, move view, moveNum); info: the engine's result
function More.damage(C, ad, c, dmg, info)
  local u, t = c.user, c.target
  local ua, ta = C.ab(ad, u), C.ab(ad, t)
  local num = tonumber(c.moveNum)
  -- Disguise / Ice Face: the first (physical) hit is taken by the disguise
  if dmg > 0 and t ~= u then
    if ta == "DISGUISE" and not monState(ad, t).busted and (tonumber(info.effectiveness) or 1) > 0 then
      monState(ad, t).busted, t.__ndxAbBustNow = true, true
      return 0
    end
    if ta == "ICE_FACE" and not monState(ad, t).noice and info.physical and (tonumber(info.effectiveness) or 1) > 0 then
      monState(ad, t).noice, t.__ndxAbIceBreak = true, true
      return 0
    end
  end
  if dmg <= 0 or info.fixed or info.setDamage or (tonumber(info.effectiveness) or 1) <= 0 then return dmg end
  local ID = C.ID
  local mt = tonumber(info.moveType) or tonumber(c.move and c.move.type) or 0
  local phys = info.physical
  if phys == nil then phys = C.physical(mt) end
  local m = 1
  -- the attacker's
  if u.__ndxAbSheer then m = m * 1.3 end
  if ua == "MEGA_LAUNCHER" and C.flag("pulse", c.move, num) then m = m * 1.5 end
  if ua == "SHARPNESS" and C.flag("slicing", c.move, num) then m = m * 1.5 end
  if ua == "PUNK_ROCK" and C.flag("sound", c.move, num) then m = m * 1.3 end
  if ua == "STEELWORKER" and mt == ID.STEEL then m = m * 1.5 end
  if ua == "TRANSISTOR" and mt == ID.ELECTRIC then m = m * 1.3 end
  if ua == "DRAGONS_MAW" and mt == ID.DRAGON then m = m * 1.5 end
  if ua == "FIRE_MANE" and mt == ID.FIRE then m = m * 1.5 end
  if ua == "NEUROFORCE" and (tonumber(info.effectiveness) or 1) > 1 then m = m * 1.25 end
  -- Parental Bond's second hit: a quarter (u.__ndxAbBond counts this move's hits)
  if u.__ndxAbBond then
    u.__ndxAbBond = u.__ndxAbBond + 1
    if u.__ndxAbBond >= 2 then m = m * 0.25 end
  end
  -- Piercing Drill: through Protect, for a quarter
  if u.__ndxAbPierce == t then m = m * 0.25 end
  if ua == "WATER_BUBBLE" and mt == ID.WATER then m = m * 2 end
  if ATE[ua or ""] and u.__ndxAbRefrigerated then m = m * 1.2 end
  if ua == "ROCKY_PAYLOAD" and mt == ID.ROCK then m = m * 1.5 end
  if ua == "FLARE_BOOST" and not phys and ad:status(u) == "BRN" then m = m * 1.5 end
  if ua == "TOXIC_BOOST" and phys and (ad:status(u) == "PSN" or ad:status(u) == "TOX") then m = m * 1.5 end
  if ua == "SOLAR_POWER" and not phys and C.weather(ad) == "SUN" then m = m * 1.5 end
  if ua == "ANALYTIC" and t ~= u and More.movesLast(C, ad, u) then m = m * 1.3 end
  -- the partner's: Steely Spirit (its own too), Power Spot, Battery
  local up = C.partner(ad, u)
  local pa = up and C.ab(ad, up)
  if mt == ID.STEEL and (ua == "STEELY_SPIRIT" or pa == "STEELY_SPIRIT") then m = m * 1.5 end
  if pa == "POWER_SPOT" then m = m * 1.3 end
  if pa == "BATTERY" and not phys then m = m * 1.3 end
  if ua == "GORILLA_TACTICS" and phys then m = m * 1.5 end
  if ua == "DEFEATIST" and ad:hp(u) * 2 <= ad:maxHp(u) then m = m * 0.5 end
  if ua == "SLOW_START" and phys and slowStart(u) then m = m * 0.5 end
  -- Flower Gift in the sun: the holder's and its partner's Attack
  if phys and (ua == "FLOWER_GIFT" or C.ab(ad, C.partner(ad, u)) == "FLOWER_GIFT") and C.weather(ad) == "SUN" then
    m = m * 1.5
  end
  if ua == "ORICHALCUM_PULSE" and phys and C.weather(ad) == "SUN" then m = m * 4 / 3 end
  if ua == "HADRON_ENGINE" and not phys and C.terrain(ad) == "ELECTRIC" then m = m * 4 / 3 end
  if ua == "STAKEOUT" and ad._st and t.__ndxAbEntered == ad._st.turn then m = m * 2 end
  if ua == "SUPREME_OVERLORD" then
    local n = 0
    for _, mon in ipairs(ad:partyMons(u) or {}) do
      if type(mon) == "table" and (tonumber(mon.hp) or 1) <= 0 and mon ~= u.mon then n = n + 1 end
    end
    m = m * (1 + 0.1 * math.min(5, n))
  end
  -- the field's: the Ruin four, the auras
  if phys then
    if C.anyActive(ad, "TABLETS_OF_RUIN", u) then m = m * 0.75 end
    if C.anyActive(ad, "SWORD_OF_RUIN", t) then m = m / 0.75 end
  else
    if C.anyActive(ad, "VESSEL_OF_RUIN", u) then m = m * 0.75 end
    if C.anyActive(ad, "BEADS_OF_RUIN", t) then m = m / 0.75 end
  end
  if (mt == ID.FAIRY and C.anyActive(ad, "FAIRY_AURA")) or (mt == ID.DARK and C.anyActive(ad, "DARK_AURA")) then
    m = m * (C.anyActive(ad, "AURA_BREAK") and 0.75 or 4 / 3)
  end
  -- the target's
  if t ~= u then
    if ta == "FUR_COAT" and phys then m = m * 0.5 end
    if ta == "AURA_GUARD" and (contact(c.move) or C.flag("contact", c.move, num)) then m = m * 0.5 end
    -- Delta Stream's strong winds: what would hit a Flying type super effectively for being
    -- Flying (Electric, Ice, Rock) hits it normally
    local strong = ad._st and ad._st.__ndxAbStrong
    if strong and strong.kind == "DELTA_STREAM" and (tonumber(info.effectiveness) or 1) > 1
        and (mt == ID.ELECTRIC or mt == ID.ICE or mt == ID.ROCK) and ad:hasType(t, ID.FLYING)
        and not More.weatherQuiet(C, ad) then
      m = m * 0.5
      t.__ndxAbWinds = num or true
    end
    if ta == "PUNK_ROCK" and C.flag("sound", c.move, num) then m = m * 0.5 end
    if ta == "WATER_BUBBLE" and mt == ID.FIRE then m = m * 0.5 end
    if ta == "PURIFYING_SALT" and mt == ID.GHOST then m = m * 0.5 end
    if ta == "SHADOW_SHIELD" and ad:hp(t) >= ad:maxHp(t) then m = m * 0.5 end
    if ta == "ICE_SCALES" and not phys then m = m * 0.5 end
    if ta == "GRASS_PELT" and phys and C.terrain(ad) == "GRASSY" then m = m / 1.5 end
    if C.ab(ad, C.partner(ad, t)) == "FRIEND_GUARD" then m = m * 0.75 end
    -- Tera Shell (Terastal Terapagos, after Tera Shift; without the form's slot it keeps Tera
    -- Shift's name): every hit at full HP is not very effective
    if (ta == "TERA_SHELL" or (ta == "TERA_SHIFT" and t.__ndxAbTeraShell)) and ad:hp(t) >= ad:maxHp(t)
        and (tonumber(info.effectiveness) or 1) > 0.5 then
      m = m * 0.5 / (tonumber(info.effectiveness) or 1)
    end
    if not phys and (ta == "FLOWER_GIFT" or C.ab(ad, C.partner(ad, t)) == "FLOWER_GIFT")
        and C.weather(ad) == "SUN" then
      m = m / 1.5                                   -- and its Sp. Def (the partner's too)
    end
    if ta == "ANGER_POINT" and info.critical and (t.substituteHP or 0) <= 0 then t.__ndxAbCritTaken = true end
  end
  if m == 1 then return dmg end
  return math.max(1, math.floor(dmg * m))
end

-- ------------------------------------------------------------------ install (game.ready)
-- opts: { data = data/abilities.lua, require, log, flags = data/move_flags.lua, abilityFlags =
-- data/ability_flags.lua, abilities = RealAbilities, moveField, moveEffects, moveRules, held =
-- src/held/gen3.lua's module }
function More.install(opts)
  local C = newContext(opts)
  local require, log = opts.require, opts.log
  -- the foes / partner helpers (src/abilities.lua's) for src/move_rules.lua, which is not handed
  -- them (first: they serve its moves even when the rest of this module stays off)
  if C.MoveRules and C.RA and C.MoveRules.abilities == nil then C.MoveRules.abilities = C.RA end
  -- the field moves and the move rules ask each other; the field moves ask the move lists
  if C.MoveRules and C.MoveField then
    C.MoveRules.field, C.MoveField.moveRules, C.MoveField.flag = C.MoveField, C.MoveRules, C.flag
  end
  if C.MoveRules then C.MoveRules.gimmickItem = More.gimmickItem end
  -- what src/abilities.lua asks: the move lists, held items by kind, whose move it is
  if C.RA then
    local A = C.Ab
    C.RA.flags, C.RA.heldKind = C.flags, heldKind
    C.RA.moverOf = function()
      local h = A and rawget(A, "__ndxMoreHub")
      return h and h.mover
    end
  end
  local Ab, Secondary, Engine, HeldItems = C.Ab, C.Secondary, C.Engine, C.HeldItems
  local okA, Adapter = pcall(require, "src.core.game3.battle.adapter")
  local okD, Damage = pcall(require, "src.core.game3.battle.damage")
  local okH, Hit = pcall(require, "src.core.game3.battle.effects.hit")
  local okE, Effects = pcall(require, "src.core.game3.battle.effects")
  if not (okA and okD and okH and okE and Ab and Secondary and Engine) then
    if log then log:warn("the other newer abilities are off: the battle engine's functions were not found") end
    return false
  end
  local hub = Ab.__ndxMoreHub or {}
  Ab.__ndxMoreHub = hub
  hub.C = C
  More._ctx = C
  local ID = C.ID
  local ab, who, say, stat = C.ab, C.who, C.say, C.stat

  -- ---------------------------------------------------------------- Mega Sol
  -- its own move resolves as in harsh sunlight (Solar Beam's charge, Synthesis, Weather Ball,
  -- the Fire / Water power): the weather reads SUN while it moves (st.__ndxAbSol, set by the
  -- Engine.resolveMove wrap), unless Cloud Nine or Air Lock is out
  local okR, Rules = pcall(require, "src.core.game3.battle.rules")
  if okR and type(Rules) == "table" and type(Rules.weather) == "table"
      and type(Rules.weather.effective) == "function" and not Rules.weather.__ndxAbSol then
    Rules.weather.__ndxAbSol = true
    local effective = Rules.weather.effective
    Rules.weather.effective = function(st, adapter, ...)
      local w = effective(st, adapter, ...)
      local by = type(st) == "table" and rawget(st, "__ndxAbSol")
      if by and w ~= "SUN" and hub.C and not (adapter and More.weatherQuiet(hub.C, adapter)) then return "SUN" end
      return w
    end
  end

  -- ---------------------------------------------------------------- the adapter
  if not Adapter.__ndxAbMore then
    Adapter.__ndxAbMore = true
    local new = Adapter.new
    Adapter.new = function(...)
      local a = new(...)
      if type(a) ~= "table" then return a end
      -- whose ability counts: Neutralizing Gas quiets the rest, Mold Breaker's target has none
      local of = a.abilityOf
      local function raw(self, b) return of(self, b) end
      a.__ndxRawAbility = raw
      a.abilityOf = function(self, b)
        local name = of(self, b)
        local X = hub.C
        if not (X and name and b) then return name end
        -- Stalwart / Propeller Tail: no Lightning Rod draws their move
        if hub.noRod and name == "LIGHTNING_ROD" then return nil end
        -- a move Pressure doesn't count for (Sticky Web)
        if hub.noPressure and name == "PRESSURE" then return nil end
        local st = self._st
        if st then
          -- Mold Breaker: the abilities it can set aside, of anyone but its user
          local mb = st.__ndxAbMold
          if mb and mb.user ~= b and X.abFlag("breakable", name) and heldKind(b) ~= "abilityShield" then return nil end
          -- Neutralizing Gas: not itself, nor what can't be suppressed, nor an Ability Shield's
          -- holder, nor Tatsugiri inside Dondozo's mouth
          if st.__ndxAbGas and name ~= "NEUTRALIZING_GAS" and not X.abFlag("cantsuppress", name)
              and not b.__ndxAbCommanding and heldKind(b) ~= "abilityShield" then
            for _, x in ipairs(self:activeBattlers() or {}) do
              if x ~= b and self:hp(x) > 0 and of(self, x) == "NEUTRALIZING_GAS" then return nil end
            end
          end
        end
        return name
      end
      -- status: the guards, and Corrosion's poison on any type
      local can = a.canApplyStatus
      a.canApplyStatus = function(self, b, status, source, o)
        local X = hub.C
        if X and b then
          local guard = More.statusGuard(X, self, b, status)
          if guard then return false, "ability" end
        end
        local ok, why = can(self, b, status, source, o)
        if not ok and why == "type" and X and (status == "PSN" or status == "TOX") and source ~= b
            and type(source) == "table" and X.ab(self, source) == "CORROSION" then
          local o2 = {}
          for k, v in pairs(o or {}) do o2[k] = v end
          local t1, t2 = b.type1, b.type2
          b.type1, b.type2 = ID.NORMAL or 0, nil
          local ok2, why2 = can(self, b, status, source, o2)
          b.type1, b.type2 = t1, t2
          return ok2, why2
        end
        return ok, why
      end
      -- Comatose: counts as asleep while a move that asks for sleep runs (b.__ndxAbAsleep)
      local status = a.status
      a.status = function(self, b, ...)
        local s = status(self, b, ...)
        if s == nil and type(b) == "table" and b.__ndxAbAsleep then return "SLP" end
        return s
      end
      -- Magic Guard / Overcoat: no indirect damage, nor its message; Heatproof: half a burn's
      local loss, sayText = a.applyHpLoss, a.sayText
      a.applyHpLoss = function(self, b, amount, o)
        if hub.C and type(b) == "table" and not (o and o.hit) then
          if b.__ndxAbSkipLoss then
            b.__ndxAbSkipLoss = nil
            return 0
          end
          if not b.__ndxAbAllowLoss and not hub.allowLoss and hub.C.ab(self, b) == "MAGIC_GUARD" then
            b.__ndxAbBlocked = true
            return 0
          end
          b.__ndxAbAllowLoss = nil
          if b.__ndxAbHalfLoss then
            b.__ndxAbHalfLoss = nil
            amount = math.max(1, math.floor((tonumber(amount) or 0) / 2))
          end
        end
        return loss(self, b, amount, o)
      end
      a.sayText = function(self, id, fill)
        local X = hub.C
        -- a critical hit of a move with several: what the hit sets off comes after this line
        local due = id == "STRINGID_CRITICALHIT" and hub.hitDue
        if due then
          hub.hitDue = nil
          local r = sayText(self, id, fill)
          if X then More.betweenHits(X, due) end
          return r
        end
        if X and type(fill) == "table" then
          local b = fill.atk or fill.scrActive
          if type(b) == "table" then
            local k = X.ab(self, b)
            local chip = WEATHER_CHIP[id]
            local goggles = chip and heldKind(b) == "safetyGoggles"
            -- snow (Snowscape, Chilly Reception, Snow Warning) is the cart's hail without the chip
            if id == "STRINGID_PKMNPELTEDBYHAIL" and self._st and self._st.__ndxSnow then goggles = true end
            -- Poison Heal: poison restores 1/8 of its HP instead
            if id == "STRINGID_PKMNHURTBYPOISON" and k == "POISON_HEAL" and not hub.allowLoss then
              b.__ndxAbSkipLoss = true
              if self:hp(b) > 0 and self:hp(b) < self:maxHp(b) then
                self:heal(b, math.max(1, math.floor(self:maxHp(b) / 8)))
                X.say(self, "%s's POISON HEAL restored its HP a little!", X.who(self, b))
              end
              return nil
            end
            if id == "STRINGID_PKMNHURTBYBURN" and k == "HEATPROOF" then b.__ndxAbHalfLoss = true end
            if INDIRECT_BEFORE[id] and (k == "MAGIC_GUARD" or (chip and (chip[k or ""] or goggles))) and not hub.allowLoss then
              b.__ndxAbSkipLoss = true
              return nil
            end
            if INDIRECT_AFTER[id] and b.__ndxAbBlocked then
              b.__ndxAbBlocked = nil
              return nil
            end
            if id == "STRINGID_PKMNPERISHCOUNTFELL" then b.__ndxAbAllowLoss = true end
          end
          -- Magic Bounce's bounce, said as the ability's
          local by = hub.bounceBy
          if id == "STRINGID_PKMNMOVEBOUNCED" and type(by) == "table" and by.expMagicCoat == nil then
            hub.bounceBy = nil
            X.say(self, "%s bounced the %s back!", X.who(self, by), tostring(fill.currentMove or "move"))
            return nil
          end
        end
        return sayText(self, id, fill)
      end
      return a
    end
  end
  -- confusion and Destiny Bond still hurt a Magic Guard Pokemon
  if type(Engine.selfHit) == "function" and not Engine.__ndxAbMore then
    Engine.__ndxAbMore = true
    local selfHit = Engine.selfHit
    Engine.selfHit = function(...)
      hub.allowLoss = true
      local r = { pcall(selfHit, ...) }
      hub.allowLoss = nil
      if not r[1] then error(r[2], 0) end
      return (unpack or table.unpack)(r, 2)
    end
    -- Mold Breaker & co.: the others' abilities are set aside for the whole move (Mycelium Might:
    -- for its status moves); Steadfast: a flinch raises SPEED
    local resolve = Engine.resolveMove
    Engine.resolveMove = function(user, target, moveId, slot, ad, st, out, o, ...)
      local X = hub.C
      if not (X and type(ad) == "table" and type(st) == "table") then
        return resolve(user, target, moveId, slot, ad, st, out, o, ...)
      end
      -- the battler the engine will resolve (a game passes a side or slot, as resolveMove takes)
      local who = user
      if type(who) ~= "table" and X.State and X.State.occupant then who = safe(X.State.occupant, st, user) end
      if type(who) ~= "table" then return resolve(user, target, moveId, slot, ad, st, out, o, ...) end
      -- Commander: Tatsugiri inside Dondozo's mouth does nothing
      if who.__ndxAbCommanding and ad:hp(who.__ndxAbCommanding) > 0 and not (o and o.called) then return nil end
      local flinched = who.flinched
      who.__ndxAbAsleep = nil
      local rec0 = X.moveRec(X.moveNum(moveId))
      local key0 = rec0 and X.moveKey(rec0, X.moveNum(moveId)) or ""
      local prevPressure = hub.noPressure
      hub.noPressure = key0 == "STICKYWEB" or nil
      local prev = st.__ndxAbMold
      local k = X.ab(ad, who)
      if MOLD[k or ""] then
        local rec = X.moveRec(X.moveNum(moveId))
        if k ~= "MYCELIUM_MIGHT" or X.isStatusMove(rec) then st.__ndxAbMold = { user = who } end
      else
        -- the moves that ignore abilities on their own
        local okK, key, num = pcall(function()
          local n = X.moveNum(moveId)
          return n and X.moveKey(X.moveRec(n), n) or nil, n
        end)
        if okK and ((key and MOLD_MOVES[key]) or (num and MOLD_NUMS[num])) then st.__ndxAbMold = { user = who } end
      end
      -- Magic Bounce: the cart's Magic Coat, standing ready for this move; it sends back more of the
      -- cart's moves than Magic Coat does (Spikes, Roar, Taunt...), marked for this one move
      local bouncer, marked
      pcall(function()
        local tgt = target
        -- (a side or slot, as for the user)
        if type(tgt) ~= "table" and tgt ~= nil and X.State and X.State.occupant then tgt = safe(X.State.occupant, st, tgt) end
        if type(tgt) ~= "table" and tonumber(tgt) and X.State and X.State.battler then tgt = X.State.battler(st, tonumber(tgt)) end
        if type(tgt) == "table" and tgt ~= who and tgt.side ~= who.side and not tgt.expMagicCoat
            and ad:hp(tgt) > 0 and X.ab(ad, tgt) == "MAGIC_BOUNCE" then
          tgt.expMagicCoat, bouncer = true, tgt
          -- (the engine makes a new record of the move each time: the mark goes on the row it is made from)
          local n = X.moveNum(moveId)
          local row = n and ((X.Moves._linkRows and X.Moves._linkRows[n]) or (X.Moves._rom and X.Moves._rom[n]))
          local flags = tonumber(row and row.flags) or 0
          if row and math.floor(flags / 4) % 2 == 0 and X.flag("reflectable", rec0, n) then
            marked = row
            row.flags = flags + 4
          end
        end
      end)
      local prevBounce, prevMover = hub.bounceBy, hub.mover
      hub.bounceBy, hub.mover = bouncer or prevBounce, who
      local prevSol = st.__ndxAbSol
      if k == "MEGA_SOL" then st.__ndxAbSol = who end
      local r = { pcall(resolve, user, target, moveId, slot, ad, st, out, o, ...) }
      st.__ndxAbSol = prevSol
      st.__ndxAbMold = prev
      hub.mover, hub.noPressure = prevMover, prevPressure
      if marked then marked.flags = marked.flags - 4 end
      who.__ndxAbAsleep = nil
      if not (o and o.called) then who.__ndxTurnDone = st.turn end
      -- Electromorphosis, Wind Power: an Electric move used the charge up
      if who.__ndxAbChargeUsed then
        who.expCharged, who.chargedUp, who.__ndxAbCharge, who.__ndxAbChargeUsed = nil, nil, nil, nil
      end
      pcall(More.fieldWatch, X, ad)
      if bouncer then
        if bouncer.expMagicCoat == true then bouncer.expMagicCoat = nil end
        hub.bounceBy = prevBounce
      end
      if not r[1] then error(r[2], 0) end
      if flinched and not who.flinched and ad:hp(who) > 0 and X.ab(ad, who) == "STEADFAST" then
        pcall(X.stat, ad, who, "speed", 1)
      end
      return (unpack or table.unpack)(r, 2)
    end
  end

  -- Stalwart, Propeller Tail, Snipe Shot: the move goes where it was aimed (no Follow Me, no
  -- Lightning Rod; src/abilities.lua's Storm Drain already lets them be). Rage Powder (the side
  -- keeps who used it: side.__ndxRagePowder) draws no Grass type, Overcoat or Safety Goggles
  if type(Engine.resolveTarget) == "function" and not Engine.__ndxAbMoreTarget then
    Engine.__ndxAbMoreTarget = true
    local resolveTarget = Engine.resolveTarget
    Engine.resolveTarget = function(st, ad, attacker, moveId, chosenId, info, ...)
      local X = hub.C
      if not (X and type(ad) == "table" and type(attacker) == "table" and st and st.double) then
        return resolveTarget(st, ad, attacker, moveId, chosenId, info, ...)
      end
      local k = X.ab(ad, attacker)
      local side = ad:foeSide(attacker)
      local straight = k == "STALWART" or k == "PROPELLER_TAIL" or X.moveKey(nil, X.moveNum(moveId)) == "SNIPESHOT"
      local powder = side and side.__ndxRagePowder and side.expFollowMeId ~= nil
        and (ad:hasType(attacker, ID.GRASS) or k == "OVERCOAT" or heldKind(attacker) == "safetyGoggles")
      if not (straight or powder) then
        return resolveTarget(st, ad, attacker, moveId, chosenId, info, ...)
      end
      local fmId, fm
      if side then
        fmId, fm = side.expFollowMeId, side.expFollowMe
        side.expFollowMeId, side.expFollowMe = nil, nil
      end
      local noRod = hub.noRod
      hub.noRod = straight or noRod
      local r = { pcall(resolveTarget, st, ad, attacker, moveId, chosenId, info, ...) }
      hub.noRod = noRod
      if side then side.expFollowMeId, side.expFollowMe = fmId, fm end
      if not r[1] then error(r[2], 0) end
      return (unpack or table.unpack)(r, 2)
    end
  end

  -- ---------------------------------------------------------------- Damage.calc
  if not Damage.__ndxAbMore then
    Damage.__ndxAbMore = true
    local calc = Damage.calc
    Damage.calc = function(attacker, defender, moveId, o, ...)
      local X = hub.C
      local ad = type(o) == "table" and o.adapter
      if not (X and ad and type(attacker) == "table" and type(defender) == "table") then
        return calc(attacker, defender, moveId, o, ...)
      end
      local saved, o2 = {}, nil
      local function put(tbl, key, value)
        saved[#saved + 1] = { tbl, key, tbl[key] }
        tbl[key] = value
      end
      local function opt(key, value)
        if not o2 then
          o2 = {}
          for k, v in pairs(o) do o2[k] = v end
        end
        o2[key] = value
      end
      local okP = pcall(function()
        local ua, da = X.ab(ad, attacker), X.ab(ad, defender)
        local move = type(moveId) == "table" and moveId or X.moveRec(tonumber(moveId))
        local mtype = tonumber(o.moveType) or tonumber(move and move.type) or 0
        attacker.__ndxAbRefrigerated = nil
        -- Unaware: the other side's stages
        if ua == "UNAWARE" and defender.stages then
          put(defender.stages, "defense", 0)
          put(defender.stages, "spDef", 0)
        end
        if da == "UNAWARE" and attacker.stages and attacker ~= defender then
          put(attacker.stages, "attack", 0)
          put(attacker.stages, "spAtk", 0)
        end
        -- Scrappy / Mind's Eye: Normal and Fighting hit Ghost
        if (ua == "SCRAPPY" or ua == "MINDS_EYE") and (mtype == ID.NORMAL or mtype == ID.FIGHTING) then
          opt("foresight", true)
        end
        -- Infiltrator: no screens
        if ua == "INFILTRATOR" then
          opt("reflect", false)
          opt("lightScreen", false)
        end
        -- Refrigerate, Galvanize, Pixilate: Normal moves become Ice / Electric / Fairy
        local ate = ATE[ua or ""] and ID[ATE[ua]]
        if ate and mtype == ID.NORMAL and (tonumber(move and move.power) or 0) > 0 then
          opt("moveType", ate)
          attacker.__ndxAbRefrigerated = true
        end
        -- Liquid Voice: sound moves become Water
        if ua == "LIQUID_VOICE" and ID.WATER and X.flag("sound", move, tonumber(moveId)) then opt("moveType", ID.WATER) end
        -- Aura Wheel in Hangry Mode
        if attacker.__ndxAbHangry and X.moveKey(move) == "AURAWHEEL" then opt("moveType", ID.DARK) end
      end)
      if not okP then o2 = nil end
      local r = { pcall(calc, attacker, defender, moveId, o2 or o, ...) }
      for i = #saved, 1, -1 do
        local s = saved[i]
        s[1][s[2]] = s[3]
      end
      if not r[1] then error(r[2], 0) end
      return (unpack or table.unpack)(r, 2)
    end
  end

  -- ---------------------------------------------------------------- around a move
  local function adNow()
    local ok, B = pcall(require, "src.core.game3.battle")
    return ok and B and B._adapter
  end
  -- Light Metal / Heavy Metal: the weight Low Kick and Grass Knot read
  if type(Damage.lowKickPower) == "function" and not Damage.__ndxAbMetal then
    Damage.__ndxAbMetal = true
    local lowKick = Damage.lowKickPower
    Damage.lowKickPower = function(dMon, defender, ...)
      local X, ad = hub.C, adNow()
      local k = X and ad and type(defender) == "table" and X.ab(ad, defender)
      if k == "LIGHT_METAL" or k == "HEAVY_METAL" then
        local w = tonumber(dMon and dMon.weight)
        if not w and X.Pokemon and X.Pokemon.dexEntry then
          local e = safe(X.Pokemon.dexEntry, tonumber(defender.species or (dMon and dMon.species)))
          w = e and tonumber(e.weight)
        end
        if w then
          local copy = {}
          for kk, v in pairs(dMon or {}) do copy[kk] = v end
          copy.weight = math.max(1, math.floor(w * (k == "LIGHT_METAL" and 0.5 or 2)))
          return lowKick(copy, defender, ...)
        end
      end
      return lowKick(dMon, defender, ...)
    end
  end

  -- whether Sheer Force takes a move's added effects (true) or only makes it stronger ("boost"). A
  -- newer move by the lists; one of the cart's by the effect it has there, a sure one too (Fake Out,
  -- the second turn of Sky Attack and Bounce, Secret Power)
  local function sheerMove(M)
    local num = tonumber(M.mnum) or 0
    if num > 354 then
      if C.flag("secondary", M.move, num) then return true end
      return SHEER_BOOST[C.moveKey(M.move, num)] and "boost" or false
    end
    local ids = C.EffectIds or {}
    local eff = tonumber(M.effect) or tonumber(M.move and M.move.effect) or 0
    local spec = type(M.extraEffect) == "table" and M.extraEffect or ids.SECONDARY and ids.SECONDARY[eff]
    return eff == ids.SECRET_POWER or (spec ~= nil and SHEER[spec.eff] == true)
  end
  -- a move aimed at the foe (the cart's move targets: selected, depends, random, both foes, foes
  -- and ally). In singles the engine names the foe as the target of every move, the user's own
  -- Swords Dance or Protect included, so the guards below ask the move itself.
  local AIMED = { [0] = true, [1] = true, [4] = true, [8] = true, [32] = true }
  local function aimed(move) return AIMED[tonumber(move and move.target) or 0] == true end
  -- the target's priority guard: a foe's move with raised priority fails
  local function priorityBlocked(ad, user, target, move)
    if not (target and target ~= user and user.side ~= target.side and aimed(move)) then return false end
    local blocker
    for _, x in ipairs(ad:activeBattlers() or {}) do
      if x.side == target.side and ad:hp(x) > 0 and PRIORITY_BLOCK[ab(ad, x) or ""] then blocker = x end
    end
    if not blocker then return false end
    local RA = C.RA
    local p = RA and RA.priorityOf and RA.priorityOf(ad, user, move) or tonumber(move and move.priority) or 0
    if p <= 0 then return false end
    say(ad, "%s's %s makes the move fail!", who(ad, blocker), C.nameOf(ab(ad, blocker)))
    return true
  end
  -- Stance Change: Blade Forme to attack, Shield Forme for King's Shield
  local function stance(ad, user, move, num)
    if ab(ad, user) ~= "STANCE_CHANGE" then return end
    local key = C.moveKey(move, num)
    if key == "KINGSSHIELD" and user.__ndxAbBlade then
      user.__ndxAbBlade = nil
      C.form(ad, user, nil, FORM.SHIELD, "Changed to Shield Forme!")
    elseif not C.isStatusMove(move) and not user.__ndxAbBlade then
      user.__ndxAbBlade = true
      C.form(ad, user, "AEGISLASH_BLADE", FORM.BLADE, "Changed to Blade Forme!")
    end
  end
  -- Protean / Libero: the user becomes its move's type, once each time it comes in
  local function protean(ad, user, move, mtype)
    local k = ab(ad, user)
    if (k ~= "PROTEAN" and k ~= "LIBERO") or user.__ndxAbProtean or user.transformed then return end
    mtype = tonumber(mtype) or tonumber(move and move.type)
    if not mtype or (user.type1 == mtype and (user.type2 == nil or user.type2 == mtype)) then return end
    user.__ndxAbProtean = true
    user.type1, user.type2 = mtype, nil
    local okN, tn = pcall(C.Types.name, mtype)
    say(ad, "%s transformed into the %s type!", who(ad, user), okN and tn and tostring(tn):upper() or "NEW")
  end
  -- Telepathy: its partner's attacks miss it
  local function telepathy(ad, user, target, move)
    if not (target and target ~= user and target.side == user.side and not C.isStatusMove(move)) then return false end
    if ab(ad, target) ~= "TELEPATHY" then return false end
    say(ad, "%s avoids attacks by its ally Pokemon!", who(ad, target))
    return true
  end
  -- Dancer: another Pokemon's dance, danced again
  local function dance(ad, user, num, M)
    if hub.dancing or not (C.flag("dance", nil, num)) then return end
    for _, x in ipairs(ad:activeBattlers() or {}) do
      if x ~= user and ad:hp(x) > 0 and ab(ad, x) == "DANCER" and ad:hp(user) >= 0 then
        hub.dancing = true
        local target = ad:foeOf(x)
        local rec = C.moveRec(num)
        if rec and tonumber(rec.target) == 16 then target = x end
        say(ad, "%s joined in the dance!", who(ad, x))
        pcall(Engine.resolveMove, x, target, num, nil, ad, ad._st, M and M.out or {},
          { called = true, anim = M and M.anim, calledBy = num })
        hub.dancing = nil
      end
    end
  end
  -- the Ctx methods: No Guard, Unaware / Mind's Eye, Miracle Eye in the accuracy check; Unseen Fist
  local function patchCtx(M)
    local mt = getmetatable(M)
    local Ctx = mt and mt.__index
    if type(Ctx) ~= "table" or Ctx.__ndxAbMore or type(Ctx.accuracyCheck) ~= "function" then return end
    Ctx.__ndxAbMore = true
    local check, isProtected = Ctx.accuracyCheck, Ctx.isProtected
    Ctx.isProtected = function(self, ...)
      local X = hub.C
      if X and self.user and self.target and self.target ~= self.user and X.ab(self.adapter, self.user) == "UNSEEN_FIST"
          and contact(self.move) then return false end
      local r = isProtected(self, ...)
      -- Piercing Drill: its contact moves get through for a quarter (the damage hook, afterHit's line)
      if r and X and self.user and self.target and self.target ~= self.user and contact(self.move)
          and X.ab(self.adapter, self.user) == "PIERCING_DRILL" then
        self.user.__ndxAbPierce = self.target
        return false
      end
      return r
    end
    Ctx.accuracyCheck = function(self, mode, printFail, ...)
      local X = hub.C
      if not (X and self.user and self.target and mode == "normal") then return check(self, mode, printFail, ...) end
      local ad, u, t = self.adapter, self.user, self.target
      local ua, ta = X.ab(ad, u), X.ab(ad, t)
      if (ua == "NO_GUARD" or ta == "NO_GUARD") and not self:isProtected() then return not self:absorbed() end
      local saved = {}
      if ta == "UNAWARE" and u.stages and (u.stages.accuracy or 0) ~= 0 then
        saved[#saved + 1] = { u.stages, "accuracy", u.stages.accuracy }
        u.stages.accuracy = 0
      end
      if t.stages and ((ua == "UNAWARE" and (t.stages.evasion or 0) ~= 0)
          or ((ua == "MINDS_EYE" or t.__ndxMiracleEye) and (t.stages.evasion or 0) > 0)) then
        saved[#saved + 1] = { t.stages, "evasion", t.stages.evasion }
        t.stages.evasion = 0
      end
      local r = { pcall(check, self, mode, printFail, ...) }
      for i = #saved, 1, -1 do saved[i][1][saved[i][2]] = saved[i][3] end
      if not r[1] then error(r[2], 0) end
      return (unpack or table.unpack)(r, 2)
    end
  end

  -- What a move gets past: a Substitute for Infiltrator's moves and the newer ones the games let
  -- through (sound, Hyperspace Hole...: data/move_flags.lua `bypasssub`), Safeguard and Mist for
  -- Infiltrator's. They are put away for the move (b.__ndxSubUp: the Substitute meanwhile); the
  -- returned function puts them back. nil: nothing in the way, or the move doesn't get past it
  local function getPast(X, ad, user, target, move, num)
    if not (type(target) == "table" and target ~= user) then return nil end
    local key = X.moveKey(move, num)
    local slips = X.ab(ad, user) == "INFILTRATOR" and key ~= "TRANSFORM"
    local sub = target.substituteHP or 0
    if sub > 0 and not (slips or ((num or 0) > 354 and X.flag("bypasssub", move, num))) then sub = 0 end
    -- (Defog blows Safeguard and Mist away: it has to see them)
    local side = slips and key ~= "DEFOG" and target.side ~= user.side and ad:ownSide(target) or nil
    local guard, mist = side and side.expSafeguardTurns, side and side.expMistTurns
    if sub <= 0 and not guard and not mist then return nil end
    if sub > 0 then target.substituteHP, target.__ndxSubUp = 0, sub end
    if side then side.expSafeguardTurns, side.expMistTurns = nil, nil end
    return function()
      if sub > 0 and target.__ndxSubUp then
        if (target.substituteHP or 0) == 0 then target.substituteHP = target.__ndxSubUp end
        target.__ndxSubUp = nil
      end
      if side then
        side.expSafeguardTurns = side.expSafeguardTurns or guard
        side.expMistTurns = side.expMistTurns or mist
      end
    end
  end

  if not Hit.__ndxAbMore then
    Hit.__ndxAbMore = true
    -- A move of several hits: the abilities a hit sets off (Stamina, Gooey, Iron Barbs...) act after
    -- each one, a critical hit's after its line (the adapter's sayText above). Ruby and Sapphire end
    -- each hit themselves. The last one's are then done (M.__ndxReacted) when the move ends
    local E = C.EffectIds or {}
    local okBp, BattleProfile = pcall(require, "src.core.game3.battle.profile")
    local deal = Hit.dealDamage
    Hit.dealDamage = function(M, dmg, info, ...)
      local dealt = deal(M, dmg, info, ...)
      local X = hub.C
      if not (X and type(M) == "table" and type(M.move) == "table" and M.target and M.user) then return dealt end
      local eff, n = tonumber(M.effect) or -1, M.move.hits
      if (type(n) == "table" or (tonumber(n) or 1) > 1 or eff == E.MULTI_HIT or eff == E.DOUBLE_HIT
            or eff == E.TWINEEDLE or eff == E.TRIPLE_KICK)
          and not M.hitSubstitute and (tonumber(dealt) or 0) > 0 and M.adapter:hp(M.target) > 0
          and not (okBp and BattleProfile.rule and BattleProfile.rule(M.st, "multiHitMoveEnd")) then
        if type(info) == "table" and info.critical then hub.hitDue = M else More.betweenHits(X, M) end
      end
      return dealt
    end
    local run = Hit.run
    Hit.run = function(M, ...)
      local X = hub.C
      if not (X and type(M) == "table" and M.adapter and M.user) then return run(M, ...) end
      local ad, user, target = M.adapter, M.user, M.target
      pcall(patchCtx, M)
      local num = tonumber(M.mnum)
      local ua = X.ab(ad, user)
      local okB, blocked = pcall(priorityBlocked, ad, user, target, M.move)
      if not (okB and blocked) then
        okB, blocked = pcall(telepathy, ad, user, target, M.move)
      end
      -- heavy rain puts out Fire moves, extremely harsh sunlight dries up Water moves
      if not (okB and blocked) then
        okB, blocked = pcall(function()
          local strong = ad._st and ad._st.__ndxAbStrong
          if not strong or (tonumber(M.move and M.move.power) or 0) <= 0 or More.weatherQuiet(X, ad) then return false end
          local mt = tonumber(M.moveType or (M.move and M.move.type)) or 0
          if strong.kind == "PRIMORDIAL_SEA" and mt == ID.FIRE then
            if M.attackString then M:attackString() end
            say(ad, "The FIRE-type attack fizzled out in the heavy rain!")
            if M.ppReduce then M:ppReduce() end
            return true
          elseif strong.kind == "DESOLATE_LAND" and mt == ID.WATER then
            if M.attackString then M:attackString() end
            say(ad, "The WATER-type attack evaporated in the extremely harsh sunlight!")
            if M.ppReduce then M:ppReduce() end
            return true
          end
          return false
        end)
        if okB and blocked then
          M.failed, M.noEffect = true, true
          if M.anim then M.anim.missed = true end
          return
        end
      end
      if okB and blocked then
        if M.attackString then M:attackString() end
        if M.ppReduce then M:ppReduce() end
        M.failed, M.noEffect = true, true
        if M.anim then M.anim.missed = true end
        return
      end
      pcall(stance, ad, user, M.move, num)
      pcall(protean, ad, user, M.move, M.moveType)
      local st = ad._st
      local restore = {}
      user.__ndxAbPierce, M.__ndxReacted = nil, nil
      pcall(function()
        -- Parental Bond: a damaging move that hits once, at one Pokemon, hits twice (the second
        -- a quarter: the damage hook counts them)
        if ua == "PARENTAL_BOND" and type(M.move) == "table" and (tonumber(M.move.power) or 0) > 0
            and M.move.hits == nil and not (X.MoveRules and X.MoveRules._hits and X.MoveRules._hits[num or -1])
            and target and target ~= user and More.bondable(X, M) then
          local mv = M.move
          local copy = {}
          for k, v in pairs(mv) do copy[k] = v end
          copy.hits = 2
          M.move = copy
          user.__ndxAbBond = 0
          restore[#restore + 1] = function()
            if M.move == copy then M.move = mv end
            user.__ndxAbBond = nil
          end
        end
        -- this move's Sheer Force, kept to its next move: Life Orb asks after the move ends
        user.__ndxAbSheerUsed = nil
        local sheer = ua == "SHEER_FORCE" and sheerMove(M)
        if sheer then user.__ndxAbSheer, user.__ndxAbSheerUsed = sheer, true end
        if sheer == true then
          local specs = X.MoveEffects and X.MoveEffects._specs
          local spec = specs and specs[num or -1]
          if spec then
            local copy = {}
            for k, v in pairs(spec) do copy[k] = v end
            copy.foe, copy.ailment, copy.flinch = nil, nil, nil
            local keep = nil
            for st, d in pairs(spec.self or {}) do
              if (tonumber(d) or 0) < 0 then keep = keep or {}; keep[st] = d end
            end
            copy.self = keep
            specs[num] = copy
            restore[#restore + 1] = function() specs[num] = spec end
          end
        end
        -- Skill Link: 2-5 hits are 5
        local eff = tonumber(M.effect) or 0
        -- Loaded Dice: 4 or 5
        local dice = ua ~= "SKILL_LINK" and heldKind(user) == "loadedDice"
        if (ua == "SKILL_LINK" or dice) and type(M.move) == "table" then
          -- (src/move_rules.lua gives the newer moves their count: M.__ndxHits is its answer)
          local multi = X.EffectIds and eff == X.EffectIds.MULTI_HIT
          local newer = X.MoveRules and X.MoveRules._hits and X.MoveRules._hits[num or -1] == true
          if multi or newer or type(M.move.hits) == "table" then
            local mv, e0 = M.move, M.effect
            local copy = {}
            for k, v in pairs(mv) do copy[k] = v end
            copy.hits = dice and (ad:roll(0, 1) == 0 and 4 or 5) or 5
            M.move, M.__ndxHits = copy, copy.hits
            if multi then M.effect = X.EffectIds.HIT or 0 end
            restore[#restore + 1] = function() M.move, M.effect = mv, e0 end
          end
        end
        -- Shell Side Arm touches its target when it hits by Attack (to the end of the move)
        if X.moveKey(M.move, num) == "SHELLSIDEARM" and target and X.MoveRules and X.MoveRules.sideArm and not contact(M.move)
            and X.MoveRules.sideArm(user, target) then
          local copy = {}
          for k, v in pairs(M.move) do copy[k] = v end
          copy.flags = (tonumber(M.move.flags) or 0) + 1
          M.move = copy
        end
        -- Long Reach: its moves make no contact
        if ua == "LONG_REACH" and type(M.move) == "table" and contact(M.move) then
          local mv = M.move
          local copy = {}
          for k, v in pairs(mv) do copy[k] = v end
          copy.flags = (tonumber(mv.flags) or 0) - 1
          M.move = copy
          restore[#restore + 1] = function() if M.move == copy then M.move = mv end end
        end
        restore[#restore + 1] = getPast(X, ad, user, target, M.move, num)
        -- Comatose: asleep for its own Snore, and for a Dream Eater aimed at it
        local ids = X.EffectIds or {}
        local asleep = eff == ids.SNORE and user or eff == ids.DREAM_EATER and target or nil
        if asleep and X.ab(ad, asleep) == "COMATOSE" then
          asleep.__ndxAbAsleep = true
          restore[#restore + 1] = function() asleep.__ndxAbAsleep = nil end
        end
        -- a charge (Electromorphosis, Wind Power) goes with this move if it is Electric
        if user.__ndxAbCharge and tonumber(M.move and M.move.type) == ID.ELECTRIC then user.__ndxAbChargeUsed = true end
        -- Innards Out / the half-HP abilities: the HP before the hit
        if target then
          target.__ndxAbHpBefore = ad:hp(target)
          target.__ndxAbStatusBefore = ad:status(target) or false
        end
      end)
      local r = { pcall(run, M, ...) }
      for i = #restore, 1, -1 do pcall(restore[i]) end
      user.__ndxAbSheer, hub.hitDue = nil, nil
      if not r[1] then error(r[2], 0) end
      -- after the hit: Disguise and Ice Face broke, Gulp Missile's catch, the dance
      pcall(function()
        if target and target.__ndxAbBustNow then
          target.__ndxAbBustNow = nil
          say(ad, "Its disguise served it as a decoy!")
          if ad:hp(target) > 0 then
            hub.allowLoss = true
            ad:applyHpLoss(target, math.max(1, math.floor(ad:maxHp(target) / 8)))
            hub.allowLoss = nil
            C.form(ad, target, "MIMIKYU_BUSTED", nil, ("%s's disguise was busted!"):format(who(ad, target)), "battle")
          end
        end
        if target and target.__ndxAbIceBreak then
          target.__ndxAbIceBreak = nil
          ad._st.__ndxAbHailSeen = X.weather(ad) == "HAIL"     -- only a new snowfall restores it
          C.form(ad, target, "EISCUE_NOICE", FORM.NOICE, ("%s's ICE FACE broke!"):format(who(ad, target)), "battle")
        end
        local key = X.moveKey(M.move, num)
        if ua == "GULP_MISSILE" and (key == "SURF" or key == "DIVE") and ad:hp(user) > 0 then
          user.__ndxAbGulp = ad:hp(user) * 2 > ad:maxHp(user) and "arrokuda" or "pikachu"
          C.form(ad, user, user.__ndxAbGulp == "arrokuda" and "CRAMORANT_GULPING" or "CRAMORANT_GORGING")
        end
        -- Relic Song: Meloetta's other Forme, once a move that hit
        if key == "RELICSONG" and not M.__ndxRelicDone and not M.failed and not M.noEffect
            and (M.hitsLanded or 0) > 0 and ad:hp(user) > 0 then
          M.__ndxRelicDone = true
          if user.__ndxPirouette then
            user.__ndxPirouette = nil
            C.form(ad, user, nil, nil, ("%s changed Forme!"):format(who(ad, user)))
          elseif C.form(ad, user, "MELOETTA_PIROUETTE", nil, nil) then
            user.__ndxPirouette = true
            say(ad, "%s changed Forme!", who(ad, user))
          end
        end
        if not M.failed and not M.noEffect then dance(ad, user, num, M) end
      end)
      return (unpack or table.unpack)(r, 2)
    end
  end

  -- Sheer Force: the engine's own added effects, a sure one too
  if type(Secondary.set) == "function" and not Secondary.__ndxAbMore then
    Secondary.__ndxAbMore = true
    local setEffect = Secondary.set
    Secondary.set = function(M, eff, primary, ...)
      if hub.C and not primary and type(M) == "table" and M.user and M.user.__ndxAbSheer == true and SHEER[eff or ""] then
        return false
      end
      return setEffect(M, eff, primary, ...)
    end
    -- stat changes: Contrary, Simple, Full Metal Body, Mind's Eye, Opportunist
    local changeStat = Secondary.changeStat
    local busy = false
    Secondary.changeStat = function(ad, b, statName, delta, flags, ...)
      local X = hub.C
      flags = flags or {}
      if not (X and ad and type(b) == "table" and tonumber(delta)) or busy then
        return changeStat(ad, b, statName, delta, flags, ...)
      end
      local k = X.ab(ad, b)
      if k == "CONTRARY" then delta = -delta end
      if k == "SIMPLE" then delta = math.max(-6, math.min(6, delta * 2)) end
      -- a foe's drop, a 100% added one (Icy Wind: the cart's "certain") included; not the user's own
      if delta < 0 and not flags.user then
        if k == "FULL_METAL_BODY" or (k == "MINDS_EYE" and statName == "accuracy") then
          if flags.allowPtr then say(ad, "%s's %s prevents stat loss!", X.who(ad, b), X.nameOf(k)) end
          return "blocked"
        end
        -- Mirror Armor: the drop goes back to the Pokemon whose move it was
        local mover = hub.mover
        if k == "MIRROR_ARMOR" and type(mover) == "table" and mover ~= b and mover.side ~= b.side and ad:hp(mover) > 0 then
          say(ad, "%s's MIRROR ARMOR reflected the stat drop!", X.who(ad, b))
          busy = true
          local okM, res = pcall(changeStat, ad, mover, statName, delta, { allowPtr = true })
          busy = false
          return okM and res or "blocked"
        end
      end
      local res = changeStat(ad, b, statName, delta, flags, ...)
      if res == "worked" and delta > 0 and not busy then
        for _, x in ipairs(ad:activeBattlers() or {}) do
          if x.side ~= b.side and ad:hp(x) > 0 and X.ab(ad, x) == "OPPORTUNIST" then
            busy = true
            pcall(changeStat, ad, x, statName, delta, { user = true })
            busy = false
          end
        end
      end
      return res
    end
  end

  -- status moves
  if not Effects.__ndxAbMore then
    Effects.__ndxAbMore = true
    local run = Effects.run
    local POWDER_FAIL = function(ad, target, key)
      say(ad, "It doesn't affect %s...", who(ad, target))
      return true
    end
    Effects.run = function(id, ad, user, target, move, moveId, moveCtx, ...)
      local X = hub.C
      local M = type(moveCtx) == "table" and moveCtx or nil
      -- once for each target (a move may run a second effect inside: Shed Tail's Substitute)
      if not (X and type(ad) == "table" and type(user) == "table") or (M and M.__ndxAbRan == (target or true)) then
        return run(id, ad, user, target, move, moveId, moveCtx, ...)
      end
      if M then M.__ndxAbRan = target or true end
      local num = tonumber(M and M.mnum) or tonumber(moveId)
      local mv = type(move) == "table" and move or X.moveRec(num)
      local key = X.moveKey(mv, num)
      local strong = ad._st and ad._st.__ndxAbStrong
      if strong and WEATHER_MOVES[id] then
        if M and M.attackString then M:attackString() end
        if M and M.ppReduce then M:ppReduce() end
        say(ad, STRONG[strong.kind].stays)
        if M then M.failed = true end
        return true
      end
      if type(target) == "table" and target ~= user and target.side ~= user.side and aimed(mv) then
        local ta = X.ab(ad, target)
        local blocked
        local okB, pb = pcall(priorityBlocked, ad, user, target, mv)
        if okB and pb then blocked = true
        elseif X.isStatusMove(mv) and not (M and M.opts and M.opts.bounced) and X.ab(ad, user) == "PRANKSTER"
            and ad:hasType(target, ID.DARK) then
          -- a status move Prankster speeds up does nothing to a foe of the Dark type
          say(ad, "It doesn't affect %s...", who(ad, target)); blocked = true
        elseif ta == "GOOD_AS_GOLD" and X.isStatusMove(mv) then
          say(ad, "It doesn't affect %s...", who(ad, target)); blocked = true
        elseif (id == "EXP_ROLE_PLAY_EFFECT" or id == "EXP_SKILL_SWAP_EFFECT")
            and More.abilityGuard(X, ad, user, target, id == "EXP_ROLE_PLAY_EFFECT" and "copy" or "swap") then
          ad:sayFail(); blocked = true
        elseif ta == "GUARD_DOG" and id == "EXP_ROAR_EFFECT" then
          say(ad, "%s anchors itself with %s!", who(ad, target), X.nameOf(ta)); blocked = true
        elseif MENTAL[key] and (ta == "AROMA_VEIL" or X.ab(ad, X.partner(ad, target)) == "AROMA_VEIL") then
          -- the holder and its partner
          say(ad, "%s is protected by an aromatic veil!", who(ad, target)); blocked = true
        elseif ta == "OVERCOAT" and X.flag("powder", mv, num) then
          blocked = POWDER_FAIL(ad, target)
        end
        if blocked then
          if M then M.failed = true end
          return true
        end
      end
      local okPast, back = pcall(getPast, X, ad, user, target, mv, num)
      if not okPast then back = nil end
      -- a Substitute stops the newer status moves that don't get past it (the cart's own ask for it)
      if id == X.MoveEffects.EFFECT_ID and type(target) == "table" and target ~= user
          and (target.substituteHP or 0) > 0 and aimed(mv) then
        if M then M.failed = true end
        ad:sayFail()
        if back then back() end
        return true
      end
      pcall(stance, ad, user, mv, num)
      if X.isStatusMove(mv) then pcall(protean, ad, user, mv) end
      if user.__ndxAbCharge and key ~= "CHARGE" and tonumber(mv and mv.type) == ID.ELECTRIC then user.__ndxAbChargeUsed = true end
      local hadStatus = type(target) == "table" and ad:status(target) ~= nil
      -- self costs (Substitute, Belly Drum, Curse) still hurt a Magic Guard Pokemon
      local allow = hub.allowLoss
      hub.allowLoss = true
      -- Corrosion: a poison move works on Steel and Poison types
      local types
      if (id == "EXP_POISON_EFFECT" or id == "EXP_TOXIC_EFFECT") and type(target) == "table" and target ~= user
          and X.ab(ad, user) == "CORROSION" and (X.hasType(target, ID.POISON) or X.hasType(target, ID.STEEL)) then
        types = { target.type1, target.type2 }
        target.type1, target.type2 = ID.NORMAL or 0, nil
      end
      local r = { pcall(run, id, ad, user, target, move, moveId, moveCtx, ...) }
      if types then target.type1, target.type2 = types[1], types[2] end
      hub.allowLoss = allow
      if back then back() end
      if not r[1] then error(r[2], 0) end
      pcall(function()
        if type(target) == "table" and target ~= user and not hadStatus then More.puppeteer(X, ad, user, target) end
        -- whom a side's foes are drawn to: by Rage Powder or by Follow Me
        if (key == "RAGEPOWDER" or key == "FOLLOWME") and not (M and M.failed) then
          local side = ad:ownSide(user)
          if side then side.__ndxRagePowder = key == "RAGEPOWDER" or nil end
        end
        if M and not M.failed and r[2] ~= false and not M.__ndxDanced then
          M.__ndxDanced = true
          dance(ad, user, num, M)
        end
      end)
      return (unpack or table.unpack)(r, 2)
    end
  end
  -- the sleep guards (Status.cantMakeAsleep: Sleep Powder, Spore, Yawn)
  local okSt, Status = pcall(require, "src.core.game3.battle.effects.status")
  if okSt and type(Status.cantMakeAsleep) == "function" and not Status.__ndxAbMore then
    Status.__ndxAbMore = true
    local sleepCheck = Status.cantMakeAsleep
    Status.cantMakeAsleep = function(ctx, target, ...)
      local X = hub.C
      if X and ctx and ctx.adapter and target then
        local k = More.statusGuard(X, ctx.adapter, target, "SLP")
        if k then
          say(ctx.adapter, "%s is protected by %s!", who(ctx.adapter, target), X.nameOf(k))
          return true
        end
      end
      return sleepCheck(ctx, target, ...)
    end
  end
  -- abilities that pass on a status (Static, Synchronize): the guards too
  if type(Ab.applyStatus) == "function" and not Ab.__ndxAbMoreStatus then
    Ab.__ndxAbMoreStatus = true
    local applyStatus = Ab.applyStatus
    Ab.applyStatus = function(ad, holder, victim, status, primary, M, ...)
      local X = hub.C
      if X and ad and type(victim) == "table" and More.statusGuard(X, ad, victim, status) then return false end
      -- Effect Spore is a powder: Overcoat and Safety Goggles keep it off
      if X and ad and type(victim) == "table" and type(holder) == "table" and X.ab(ad, holder) == "EFFECT_SPORE"
          and (X.ab(ad, victim) == "OVERCOAT" or heldKind(victim) == "safetyGoggles") then
        return false
      end
      return applyStatus(ad, holder, victim, status, primary, M, ...)
    end
  end

  -- ---------------------------------------------------------------- entering battle
  -- An ability that reads or changes the foe as its Pokemon comes in waits while no foe stands but
  -- one is to follow (both sides went down, or the player took the offer to switch: the player's
  -- Pokemon is sent out first), and acts once that one is in. One that comes in in the middle of
  -- a turn (midTurn: U-turn and the like) after its foe went down has nobody to act on.
  if type(Engine.switchInEffects) == "function" and not Engine.__ndxAbMoreSwitch then
    Engine.__ndxAbMoreSwitch = true
    local WAITS = { DOWNLOAD = true, FRISK = true, ANTICIPATION = true, FOREWARN = true, SUPERSWEET_SYRUP = true,
      IMPOSTER = true }
    local switchIn = Engine.switchInEffects
    Engine.switchInEffects = function(st, ad, b, o, ...)
      local X = hub.C
      if X and type(b) == "table" and st then
        b.__ndxAbEntered = st.turn
        b.__ndxAbItemAtEntry = tonumber(b.item) or 0
      end
      local r = switchIn(st, ad, b, o, ...)
      if X and type(b) == "table" and ad and not ad:isFainted(b) then
        pcall(function()
          b.__ndxAbWaits = WAITS[X.ab(ad, b)] and not (o and o.midTurn) and #X.foes(ad, b) == 0 or nil
          for _, x in ipairs(X.foes(ad, b)) do
            if x.__ndxAbWaits then
              x.__ndxAbWaits = nil
              if Ab.switchIn(ad, x) then r = true end
            end
          end
        end)
      end
      return r
    end
  end
  -- Illusion: it comes in looking like the last Pokemon in its party that can battle, under that
  -- one's name. Only what is SHOWN changes: the battler keeps its own species (its stats, Exp.,
  -- items and ability go by it); its name comes from State.displayName and its picture's species
  -- is lent for the battle screen's draw. A damaging hit ends it (More.afterHit).
  local State = C.State
  if State and type(State.makeBattler) == "function" and type(State.new) == "function" and not State.__ndxAbIllusion then
    State.__ndxAbIllusion = true
    local function keyOf(b)
      local X = hub.C
      local RA = X and X.RA
      if RA and RA.keyOf then
        local ok, k = pcall(RA.keyOf, b)
        if ok and k then return k end
      end
      local a = b.ability or (b.mon and b.mon.ability)
      if type(a) == "string" and a ~= "" then return (a:upper():gsub("%s+", "_")) end
      local id = tonumber(a)
      return id and Adapter.ABILITY_BY_ID and Adapter.ABILITY_BY_ID[id] or nil
    end
    local function disguise(st, b)
      if not (hub.on and type(st) == "table" and type(b) == "table" and b.mon) or b.__ndxAbIllusion ~= nil then return end
      if keyOf(b) ~= "ILLUSION" then return end
      local party = b.side == "player" and st.playerParty or st.foeParty
      if type(party) ~= "table" then return end
      for i = #party, 1, -1 do
        local m = party[i]
        if type(m) == "table" and (tonumber(m.hp) or 0) > 0 and not m.isEgg then
          if i == (tonumber(b.partyIndex) or 1) then return end
          local sp = tonumber(m.species or m.speciesId)
          if not sp then return end
          local name = m.nickname
          if not name or name == "" then
            local okN, n = pcall(C.Pokemon.name, sp)
            name = okN and n or "POKeMON"
          end
          b.__ndxAbIllusion = { species = sp, name = name }
          st.__ndxAbIllusionOn = true
          return
        end
      end
    end
    local okBattle, Battle = pcall(require, "src.core.game3.battle")
    local make, newState = State.makeBattler, State.new
    State.makeBattler = function(mon, side, o, ...)
      local b = make(mon, side, o, ...)
      if hub.on then
        local st = type(o) == "table" and o.st or nil
        if not st then
          -- in a running battle: its state, if this Pokemon is from its party
          local cur = okBattle and Battle._adapter and Battle._adapter._st
          local party = cur and (side == "player" and cur.playerParty or cur.foeParty)
          if type(party) == "table" and type(o) == "table" and party[tonumber(o.partyIndex) or 0] == mon then st = cur end
        end
        if st then pcall(disguise, st, b) end
      end
      return b
    end
    State.new = function(...)
      local st = newState(...)
      if hub.on and type(st) == "table" then
        pcall(disguise, st, st.player)
        pcall(disguise, st, st.enemy)
        if type(st.battlers) == "table" then
          for i = 0, 3 do pcall(disguise, st, st.battlers[i]) end
        end
      end
      return st
    end
    local displayName = State.displayName
    State.displayName = function(b, ...)
      local ill = type(b) == "table" and b.__ndxAbIllusion
      if ill then return ill.name end
      return displayName(b, ...)
    end
    -- the picture: the disguise's species while the battle screen draws (no garbage per frame:
    -- nothing to do unless this battle has an illusion)
    local okUi, Ui = pcall(require, "src.core.game3.battle.ui")
    if okUi and type(Ui) == "table" then More._ui = Ui end
    if okUi and type(Ui) == "table" and type(Ui.draw) == "function" then
      local draw = Ui.draw
      local saved = {}
      local okAnim, A = pcall(require, "src.core.game3.battle.anim")
      if not okAnim then A = nil end
      local function lend(b)
        local ill = type(b) == "table" and b.__ndxAbIllusion
        if ill and saved[b] == nil and not b.expTransform then
          saved[b] = b.species
          b.species = ill.species
        end
      end
      Ui.draw = function(...)
        local ad = okBattle and Battle._adapter
        local st = ad and ad._st
        if not (st and st.__ndxAbIllusionOn) then return draw(...) end
        lend(st.player)
        lend(st.enemy)
        local bs = st.battlers
        if type(bs) == "table" then for i = 0, 3 do lend(bs[i]) end end
        local pres = A and A._present
        if type(pres) == "table" then for _, p in pairs(pres) do lend(type(p) == "table" and p.shown or nil) end end
        local ok, e = pcall(draw, ...)
        for b, sp in pairs(saved) do
          b.species = sp
          saved[b] = nil
        end
        if not ok then error(e, 0) end
      end
    end
  end

  -- Trace: what can't be copied isn't seen (the cart copies anything but Wonder Guard)
  if type(Ab.runTrace) == "function" and not Ab.__ndxAbMoreTrace then
    Ab.__ndxAbMoreTrace = true
    local runTrace = Ab.runTrace
    Ab.runTrace = function(ad, ...)
      if not (hub.C and type(ad) == "table" and type(ad.abilityOf) == "function") then return runTrace(ad, ...) end
      local of = ad.abilityOf
      ad.abilityOf = function(self, b)
        local n = of(self, b)
        if n and n ~= "TRACE" and hub.C.abFlag("notrace", n) then return nil end
        return n
      end
      local r = { pcall(runTrace, ad, ...) }
      ad.abilityOf = of
      if not r[1] then error(r[2], 0) end
      return (unpack or table.unpack)(r, 2)
    end
  end
  if type(Ab.switchIn) == "function" and not Ab.__ndxAbMoreSwitchIn then
    Ab.__ndxAbMoreSwitchIn = true
    local switchIn = Ab.switchIn
    Ab.switchIn = function(ad, b, ...)
      -- a lead comes in through the battle's start, not Engine.switchInEffects: its item on entry
      -- (Unburden) is stamped here
      if type(b) == "table" and b.__ndxAbItemAtEntry == nil then b.__ndxAbItemAtEntry = tonumber(b.item) or 0 end
      -- Ice Face broken earlier in the battle: back in as Noice, or whole again in hail or snow
      if type(b) == "table" and hub.C and hub.C.ab(ad, b) == "ICE_FACE" and monState(ad, b).noice then
        if hub.C.weather(ad) == "HAIL" then pcall(More.iceFaceBack, hub.C, ad, b)
        else pcall(hub.C.form, ad, b, "EISCUE_NOICE", FORM.NOICE, nil, "battle") end
      end
      local r = switchIn(ad, b, ...)
      local X = hub.C
      if not X or not b or ad:isFainted(b) then return r end
      if r then
        pcall(More.strongCheck, X, ad)
        pcall(More.fieldWatch, X, ad)
        return r
      end
      local ok, acted = pcall(More.onEntry, X, ad, b)
      pcall(More.strongCheck, X, ad)
      pcall(More.fieldWatch, X, ad)
      if ok then return acted or r end
      return r
    end
  end
  -- Intimidate: Scrappy, Guard Dog, Full Metal Body block it; Contrary, Simple, Defiant and
  -- Competitive react to it
  if type(Ab.runIntimidate) == "function" and not Ab.__ndxAbMoreIntimidate then
    Ab.__ndxAbMoreIntimidate = true
    local runIntimidate = Ab.runIntimidate
    Ab.runIntimidate = function(ad, ...)
      local X = hub.C
      if not X then return runIntimidate(ad, ...) end
      local before, guarded = {}, {}
      local pending
      for _, b in ipairs(ad:activeBattlers() or {}) do
        if b.expIntimidatePending and ab(ad, b) == "INTIMIDATE" then pending = pending or b end
      end
      for _, b in ipairs(ad:activeBattlers() or {}) do
        if b.stages then before[b] = b.stages.attack or 0 end
        local k = ab(ad, b)
        if pending and b.side ~= pending.side and (k == "SCRAPPY" or k == "GUARD_DOG" or k == "FULL_METAL_BODY") then
          guarded[b] = k
        end
      end
      local r = runIntimidate(ad, ...)
      pcall(function()
        for b, was in pairs(before) do
          local now = b.stages and b.stages.attack or 0
          if now == was - 1 then
            local k = guarded[b] or ab(ad, b)
            if k == "SCRAPPY" or k == "FULL_METAL_BODY" then
              b.stages.attack = was
              say(ad, "%s's %s kept its ATTACK from dropping!", who(ad, b), X.nameOf(k))
            elseif k == "GUARD_DOG" then
              b.stages.attack = was
              stat(ad, b, "attack", 1, { user = true })
            elseif k == "CONTRARY" then
              b.stages.attack = was
              stat(ad, b, "attack", 1, { user = true })
            elseif k == "SIMPLE" then
              b.stages.attack = math.max(-6, was - 2)
            elseif k == "DEFIANT" then
              stat(ad, b, "attack", 2, { user = true })
            elseif k == "COMPETITIVE" then
              stat(ad, b, "spAtk", 2, { user = true })
            elseif k == "RATTLED" then
              stat(ad, b, "speed", 1, { user = true })
            elseif k == "MIRROR_ARMOR" and pending and pending ~= b and ad:hp(pending) > 0 then
              b.stages.attack = was
              say(ad, "%s's MIRROR ARMOR reflected the stat drop!", who(ad, b))
              stat(ad, pending, "attack", -1, { allowPtr = true })
            end
          end
        end
      end)
      return r
    end
  end

  -- ---------------------------------------------------------------- absorbing a move's type
  if type(Ab.absorb) == "function" and not Ab.__ndxAbMoreAbsorb then
    Ab.__ndxAbMoreAbsorb = true
    local absorb = Ab.absorb
    Ab.absorb = function(M, ...)
      local r = absorb(M, ...)
      local X = hub.C
      if r or not X or type(M) ~= "table" then return r end
      local ad, user, target = M.adapter, M.user, M.target
      if not (ad and target and target ~= user) or M.__ndxAbAbsorbChecked then return r end
      M.__ndxAbAbsorbChecked = true
      local ok, acted = pcall(function()
        local k = X.ab(ad, target)
        local mt = tonumber(M.moveType or (M.move and M.move.type)) or 0
        local kind
        if k == "WELL_BAKED_BODY" and mt == ID.FIRE then kind = "def"
        elseif k == "EARTH_EATER" and mt == ID.GROUND then kind = "heal"
        elseif k == "EELEVATE" and mt == ID.GROUND and not target.__ndxGrounded then kind = "float"
        elseif k == "WIND_RIDER" and X.flag("wind", M.move, M.mnum) then kind = "atk"
        end
        if not kind then return false end
        if M.attackString then M:attackString() end
        M.absorbed, M.noEffect = true, true
        if M.anim then M.anim.missed = true end
        if kind == "float" then
          say(ad, "It doesn't affect %s...", who(ad, target))
        elseif kind == "heal" then
          if ad:hp(target) < ad:maxHp(target) then
            ad:heal(target, math.max(1, math.floor(ad:maxHp(target) / 4)))
            say(ad, "%s restored HP using its %s!", who(ad, target), X.nameOf(k))
          else
            say(ad, "%s's %s made the move useless!", who(ad, target), X.nameOf(k))
          end
        else
          local res = stat(ad, target, kind == "def" and "defense" or "attack", kind == "def" and 2 or 1, {})
          if res ~= "worked" then say(ad, "%s's %s made the move useless!", who(ad, target), X.nameOf(k)) end
        end
        return true
      end)
      if ok then return acted or r end
      return r
    end
  end

  -- ---------------------------------------------------------------- after a hit lands
  if type(Ab.onDamage) == "function" and not Ab.__ndxAbMoreOnDamage then
    Ab.__ndxAbMoreOnDamage = true
    local onDamage = Ab.onDamage
    Ab.onDamage = function(M, ...)
      local X = hub.C
      -- the target's ability reacts to the hit even against a Mold Breaker
      local st = type(M) == "table" and M.adapter and M.adapter._st
      local mold = st and st.__ndxAbMold
      if mold then st.__ndxAbMold = nil end
      -- Long Reach: no contact for the abilities that react to it (Rough Skin, Static...)
      local back = X and type(M) == "table" and More.untouched(X, M) or nil
      local okR, r = pcall(onDamage, M, ...)
      if not okR or not X or type(M) ~= "table" then
        if back then back() end
        if mold then st.__ndxAbMold = mold end
        if not okR then error(r, 0) end
        return r
      end
      local okM, acted = pcall(More.afterHit, X, M)
      if back then back() end
      if mold then st.__ndxAbMold = mold end
      if okM then return acted or r end
      return r
    end
  end

  -- ---------------------------------------------------------------- the end of the turn
  if type(Ab.endTurn) == "function" and not Ab.__ndxAbMoreEndTurn then
    Ab.__ndxAbMoreEndTurn = true
    local endTurn = Ab.endTurn
    Ab.endTurn = function(ad, b, ...)
      local r = endTurn(ad, b, ...)
      local X = hub.C
      if not X or not b or ad:hp(b) <= 0 then return r end
      local ok, acted = pcall(More.endOfTurn, X, ad, b)
      if ok then return acted or r end
      return r
    end
  end
  if type(Ab.switchOut) == "function" and not Ab.__ndxAbMoreSwitchOut then
    Ab.__ndxAbMoreSwitchOut = true
    local switchOut = Ab.switchOut
    Ab.switchOut = function(ad, b, ...)
      local r = switchOut(ad, b, ...)
      local X = hub.C
      if X and b then
        pcall(More.strongCheck, X, ad, b)
        pcall(More.gasGone, X, ad, b)
      end
      if X and b and b.mon then
        pcall(function()
          if ab(ad, b) == "ZERO_TO_HERO" and ad:hp(b) > 0 then
            local st = ad._st
            st.__ndxAbHero = st.__ndxAbHero or setmetatable({}, { __mode = "k" })
            st.__ndxAbHero[b.mon] = true
          end
        end)
      end
      return r
    end
  end

  -- Commander: neither Dondozo nor the Tatsugiri in its mouth can be switched out
  if type(Engine.canSwitch) == "function" and not Engine.__ndxAbMoreStay then
    Engine.__ndxAbMoreStay = true
    local canSwitch = Engine.canSwitch
    Engine.canSwitch = function(st, ad, b, ...)
      local x = b or (st and st.player)
      local other = hub.C and type(ad) == "table" and type(x) == "table" and (x.__ndxAbCommanded or x.__ndxAbCommanding)
      if other and ad:hp(other) > 0 then
        return false, wrapText(string.format("%s can't be switched out!", who(ad, x)))
      end
      return canSwitch(st, ad, b, ...)
    end
  end
  -- Comatose counts as asleep for Sleep Talk: from here on, past the check that keeps a sleeping
  -- Pokemon from moving
  if type(Ab.soundproofBlocks) == "function" and not Ab.__ndxAbMoreAsleep then
    Ab.__ndxAbMoreAsleep = true
    local blocks = Ab.soundproofBlocks
    Ab.soundproofBlocks = function(M, ...)
      local X = hub.C
      if X and X.EffectIds and type(M) == "table" and M.user and M.move
          and tonumber(M.move.effect) == X.EffectIds.SLEEP_TALK and X.ab(M.adapter, M.user) == "COMATOSE" then
        M.user.__ndxAbAsleep = true
      end
      return blocks(M, ...)
    end
  end

  -- ---------------------------------------------------------------- held items
  if HeldItems and type(HeldItems.of) == "function" and not HeldItems.__ndxAbMore then
    HeldItems.__ndxAbMore = true
    local of, has = HeldItems.of, HeldItems.has
    local H = HeldItems.HOLD or {}
    local PINCH = {}
    for _, k in ipairs({ "ATTACK_UP", "DEFENSE_UP", "SPEED_UP", "SP_ATTACK_UP", "SP_DEFENSE_UP", "CRITICAL_UP",
      "RANDOM_STAT_UP" }) do if H[k] then PINCH[H[k]] = true end end
    HeldItems.of = function(b, trigger, st, ...)
      local he, param, item, hooked = of(b, trigger, st, ...)
      local X = hub.C
      if not (X and type(b) == "table" and he ~= 0) then return he, param, item, hooked end
      local ad
      do
        local okB, B = pcall(require, "src.core.game3.battle")
        ad = okB and B and B._adapter
      end
      if not (ad and ad._st) then return he, param, item, hooked end
      local k = X.ab(ad, b)
      if k == "KLUTZ" then return 0, 0, item end
      if X.isBerry(tonumber(item) or 0) then
        -- (a Berry a move makes it eat, Teatime's, is eaten under Unnerve: src/move_rules.lua)
        local forced = X.MoveRules and X.MoveRules._forceEat
        for _, x in ipairs(forced and {} or X.foes(ad, b)) do
          local fk = X.ab(ad, x)
          if fk == "UNNERVE" or fk == "AS_ONE_GLASTRIER" or fk == "AS_ONE_SPECTRIER" then return 0, 0, item end
        end
        if k == "GLUTTONY" and PINCH[he] and (tonumber(param) or 0) > 2 then param = 2 end
      end
      return he, param, item, hooked
    end
    -- Gorilla Tactics: the Choice Band's lock without the band
    HeldItems.has = function(b, he, trigger, st, ...)
      local X = hub.C
      if X and he == H.CHOICE_BAND and trigger == "check" and type(b) == "table" then
        local okB, B = pcall(require, "src.core.game3.battle")
        local ad = okB and B and B._adapter
        if ad and X.ab(ad, b) == "GORILLA_TACTICS" then return true end
      end
      return has(b, he, trigger, st, ...)
    end
    -- Ripen, Cheek Pouch, Cud Chew: after a berry is eaten
    if type(HeldItems.normal) == "function" then
      local normal = HeldItems.normal
      HeldItems.normal = function(ad, b, ...)
        local X = hub.C
        if not (X and ad and type(b) == "table") then return normal(ad, b, ...) end
        local item = tonumber(b.item) or 0
        local hp0 = ad:hp(b)
        local stages0 = {}
        for k2, v in pairs(b.stages or {}) do stages0[k2] = v end
        local r = normal(ad, b, ...)
        pcall(More.ateBerry, X, ad, b, item, hp0, stages0)
        return r
      end
    end
  end

  -- the newer held items' own core (src/held/gen3.lua): the same abilities answer there
  local Held = opts.held
  local core = Held and Held._core
  if core and core.on then
    local function A_ab(A, b) return A and A.ad and ab(A.ad, b) end
    core:on("itemSuppressed", function(A, b)
      local k = A_ab(A, b)
      if k == "KLUTZ" then return true end
    end)
    core:on("gluttony", function(A, b) return A_ab(A, b) == "GLUTTONY" or nil end)
    core:on("ripen", function(A, b) return A_ab(A, b) == "RIPEN" or nil end)
    core:on("noIndirect", function(A, b) return A_ab(A, b) == "MAGIC_GUARD" or nil end)
    core:on("ateBerry", function(A, b, id)
      local k = A_ab(A, b)
      local env = core.env or (HeldItems.__ndxHeldHub and HeldItems.__ndxHeldHub.env)
      local row = env and env.byId and env.byId[id]
      if row and A.ad and A.ad._st then
        if k == "HARVEST" then b.__ndxAbHarvest = tonumber(row.index)
        elseif k == "CUD_CHEW" then b.__ndxAbCud = { item = tonumber(row.index), turn = A.ad._st.turn or 0 } end
      end
      if k == "CHEEK_POUCH" and A:hp(b) > 0 and A:hp(b) < A:maxHp(b) then
        A:heal(b, math.floor(A:maxHp(b) / 3))
        say(A.ad, "%s's CHEEK POUCH restored its HP!", who(A.ad, b))
      end
      if A and A.ad and type(b) == "table" then pcall(More.symbiosis, C, A.ad, b) end
    end)
  end

  -- ---------------------------------------------------------------- speed and priority
  local RA = C.RA
  if type(RA) == "table" and type(RA.speedModifiers) == "table" then
    RA.speedModifiers.moreAbilities = function(ad, b)
      local X = hub.C
      if not (X and ad and b) then return 1 end
      local k = X.ab(ad, b)
      if k == "UNBURDEN" then
        -- an item it had, on entry or since, is gone
        local item = tonumber(b.item) or 0
        if item > 0 then b.__ndxAbItemAtEntry = item
        elseif (b.__ndxAbItemAtEntry or 0) > 0 then return 2 end
      end
      if k == "SLOW_START" and slowStart(b) then return 0.5 end
      if k == "SURGE_SURFER" and X.terrain(ad) == "ELECTRIC" then return 2 end
      -- Quick Feet: 1.5x with a status problem, and paralysis doesn't slow it (the cart's Speed
      -- already took the quarter off)
      if k == "QUICK_FEET" and ad:status(b) then return ad:status(b) == "PAR" and 6 or 1.5 end
      return 1
    end
    if type(RA.priorityOf) == "function" and not RA.__ndxAbMoreTriage then
      RA.__ndxAbMoreTriage = true
      local priorityOf = RA.priorityOf
      RA.priorityOf = function(ad, b, mv)
        local p = priorityOf(ad, b, mv)
        local X = hub.C
        if X and ad and b then
          local k = X.ab(ad, b)
          if k == "TRIAGE" and X.flag("heal", mv) then p = p + 3 end
          -- Gale Wings: Flying moves first while at full HP
          if k == "GALE_WINGS" and tonumber(mv and mv.type) == ID.FLYING and ad:hp(b) >= ad:maxHp(b) then p = p + 1 end
        end
        return p
      end
    end
  end

  -- Light Metal / Heavy Metal for Heavy Slam and Heat Crash (src/move_rules.lua reads this)
  if C.MoveRules then
    C.MoveRules.weightScale = function(b)
      local X, ad = hub.C, adNow()
      local k = X and ad and X.ab(ad, b)
      local float = heldKind(b) == "floatStone" and 0.5 or 1          -- Float Stone halves it
      if k == "LIGHT_METAL" then return 0.5 * float elseif k == "HEAVY_METAL" then return 2 * float end
      return float
    end
  end
  -- Judgment's type: the Plate its user holds (src/move_rules.lua asks)
  if C.MoveRules then
    C.MoveRules.plateTypeOf = function(ad, b)
      local X = hub.C
      if not (X and ad and b) then return nil end
      return More.plateOf(X, b)
    end
  end
  -- the ability moves' guard (src/move_rules.lua asks: Gastro Acid, Worry Seed, Simple Beam,
  -- Entrainment, Doodle, Core Enforcer)
  if C.MoveRules then
    C.MoveRules.abilityGuard = function(ad, user, target, how)
      local X = hub.C
      return X and More.abilityGuard(X, ad, user, target, how) or false
    end
  end
  -- what keeps a Pokemon awake against Yawn (src/move_field.lua asks: the move, the drowsy turn)
  if C.MoveField then
    C.MoveField.otherSleepGuard = function(ad, b)
      local X = hub.C
      local k = X and More.statusGuard(X, ad, b, "SLP")
      if k then return string.format("%s is protected by %s!", X.who(ad, b), X.nameOf(k)) end
      return nil
    end
  end
  -- Magic Guard: no Stealth Rock damage (src/move_field.lua asks)
  if C.MoveField then
    C.MoveField.noIndirect = function(ad, b)
      local X = hub.C
      return X ~= nil and X.ab(ad, b) == "MAGIC_GUARD"
    end
  end

  hub.on = true
  if log then log:info("the other newer abilities: on") end
  return true
end

-- ------------------------------------------------------------------ the pieces
-- the status a guard keeps off this Pokemon (its ability's key), or nil
-- whether an ability move must fail on `target` (its user: `user`). how:
--   "suppress"  Gastro Acid, Core Enforcer       the target's ability can't be
--   "replace"   Worry Seed, Simple Beam (the target's is overwritten)
--   "entrain"   Entrainment (the user's is given, the target's overwritten)
--   "copy"      Role Play, Doodle (the target's is copied; the user's overwritten)
--   "swap"      Skill Swap
-- Ability Shield keeps its holder's ability from being suppressed or changed.
function More.abilityGuard(C, ad, user, target, how)
  local raw = ad.__ndxRawAbility
  local function abOf(b) if raw then return raw(ad, b) end return ad:abilityOf(b) end
  local t = target and abOf(target)
  local u = user and abOf(user)
  local tShield = target and heldKind(target) == "abilityShield"
  local uShield = user and heldKind(user) == "abilityShield"
  local flag = C.abFlag
  if how == "suppress" then return tShield or flag("cantsuppress", t) or false end
  if how == "replace" or how == "entrain" then
    if how == "entrain" and (not u or flag("noentrain", u)) then return true end
    return tShield or t == "TRUANT" or flag("cantsuppress", t) or false
  end
  if how == "copy" then return uShield or not t or flag("failroleplay", t) or flag("cantsuppress", u) or false end
  if how == "swap" then
    return tShield or uShield or flag("failskillswap", t) or flag("failskillswap", u) or not (t or u)
  end
  return false
end

function More.statusGuard(C, ad, b, status)
  status = tostring(status or ""):upper()
  -- a partner's Pastel Veil keeps poison off it too
  if (status == "PSN" or status == "TOX") and C.partner and C.ab(ad, C.partner(ad, b)) == "PASTEL_VEIL" then
    return "PASTEL_VEIL"
  end
  local k = C.ab(ad, b)
  if not k then
    -- Sweet Veil / Flower Veil on a partner (src/abilities.lua)
    local RA = C.RA
    return RA and RA.guarded and RA.guarded(ad, b, status) or nil
  end
  if k == "PURIFYING_SALT" or k == "COMATOSE" then return k end
  if k == "SHIELDS_DOWN" and ad:hp(b) * 2 > ad:maxHp(b) then return k end
  if k == "PASTEL_VEIL" and (status == "PSN" or status == "TOX") then return k end
  if (k == "WATER_BUBBLE" or k == "THERMAL_EXCHANGE") and status == "BRN" then return k end
  -- Leaf Guard in the sun, Sweet Veil against sleep, Flower Veil on a Grass type (src/abilities.lua)
  local RA = C.RA
  if RA and RA.guarded then
    local g = RA.guarded(ad, b, status)
    if g then return g end
  end
  return nil
end

-- entering battle
function More.onEntry(C, ad, b)
  local k = C.ab(ad, b)
  local st = ad._st
  local foe = ad:foeOf(b)
  local who, say, stat = C.who, C.say, C.stat
  local function once(tag)
    st.__ndxAbOnce = st.__ndxAbOnce or setmetatable({}, { __mode = "k" })
    local mon = b.mon or b
    st.__ndxAbOnce[mon] = st.__ndxAbOnce[mon] or {}
    if st.__ndxAbOnce[mon][tag] then return false end
    st.__ndxAbOnce[mon][tag] = true
    return true
  end
  -- a form that comes back changed
  if k == "ZERO_TO_HERO" and st.__ndxAbHero and st.__ndxAbHero[b.mon] then
    C.form(ad, b, "PALAFIN_HERO", FORM.HERO,
      once("hero") and ("%s underwent a heroic transformation!"):format(who(ad, b)) or nil, "battle")
  end
  if k == "SCHOOLING" or k == "SHIELDS_DOWN" then More.formCheck(C, ad, b) end
  if k == "FLOWER_GIFT" then More.flowerForm(C, ad, b) end
  if k == "MULTITYPE" then More.plateType(C, ad, b) end
  if k == "MIMICRY" then More.mimicry(C, ad, b) end
  if k == "IMPOSTER" and foe and ad:hp(foe) > 0 and not b.transformed and not foe.transformed
      and not foe.semiInvulnerable and (foe.substituteHP or 0) <= 0 and not foe.__ndxAbIllusion then
    local okS, Special = pcall(C.require, "src.core.game3.battle.effects.special")
    if okS and Special.transform then
      local ok = pcall(Special.transform, { adapter = ad, user = b, target = foe })
      return ok
    end
  end
  if STRONG[k] then return More.startStrong(C, ad, b, k) end
  -- Ogerpon Terastallized: its mask's stat (data/gimmicks.lua tera.aspect by form)
  if k == "EMBODY_ASPECT" then
    local h = C.Ab and rawget(C.Ab, "__ndxMoreHub")
    local s = h and h.aspect and h.aspect(b)
    if s then
      say(ad, "The mask worn by %s shone brilliantly!", who(ad, b))
      return stat(ad, b, s, 1, { user = true }) == "worked"
    end
  end
  -- Terapagos's Stellar Form: the weather and any terrain gone, once
  if k == "TERAFORM_ZERO" and once("teraform") then
    local f = st.__ndxField
    local any = st.weather ~= nil or (f and (f.terrainTurns or 0) > 0)
    st.weather, st.weatherTurns, st.__ndxAbStrong = nil, 0, nil
    if f then f.terrain, f.terrainTurns = nil, 0 end
    if any then say(ad, "%s's TERAFORM ZERO cleared the field!", who(ad, b)) end
    return any
  end
  if k == "TERA_SHIFT" and not b.__ndxAbTeraShell then
    -- Terapagos' Terastal Form (slot TERAPAGOS_TERASTAL: picture, stats, HP, Tera Shell) for the
    -- rest of the battle; the line once (a battle form comes back on with it when it returns)
    b.__ndxAbTeraShell = true
    C.form(ad, b, "TERAPAGOS_TERASTAL", FORM.TERASTAL,
      once("tera") and ("%s transformed into its Terastal Form!"):format(who(ad, b)) or nil, "battle")
    return true
  end
  local partner = C.partner(ad, b)
  if partner and k == "COSTAR" then
    local any = false
    for s, v in pairs(partner.stages or {}) do
      if b.stages and b.stages[s] ~= v then b.stages[s] = v; any = true end
    end
    if any then say(ad, "%s copied its partner's stat changes!", who(ad, b)) end
    return any
  end
  if partner and k == "CURIOUS_MEDICINE" then
    local any = false
    for s, v in pairs(partner.stages or {}) do
      if v ~= 0 then partner.stages[s] = 0; any = true end
    end
    if any then say(ad, "%s's stat changes were removed!", who(ad, partner)) end
    return any
  end
  if partner and k == "HOSPITALITY" and ad:hp(partner) < ad:maxHp(partner) then
    ad:heal(partner, math.max(1, math.floor(ad:maxHp(partner) / 4)))
    say(ad, "%s drank down all the matcha that %s made!", who(ad, partner), who(ad, b))
    return true
  end
  -- Commander: Tatsugiri beside a Dondozo (either one coming in) goes into its mouth
  if partner then
    local tatsu, dozo
    if k == "COMMANDER" and tonumber(partner.species) == DONDOZO then tatsu, dozo = b, partner
    elseif tonumber(b.species) == DONDOZO and C.ab(ad, partner) == "COMMANDER" then tatsu, dozo = partner, b end
    if tatsu and not dozo.__ndxAbCommanded and not tatsu.__ndxAbCommanding then
      -- Dondozo's stats rise two stages each; Tatsugiri can't be hit or act while it stands
      dozo.__ndxAbCommanded = tatsu
      tatsu.__ndxAbCommanding, tatsu.semiInvulnerable = dozo, "VANISHED"
      say(ad, "%s was swallowed by %s and became its commander!", who(ad, tatsu), who(ad, dozo))
      for _, s in ipairs({ "attack", "defense", "spAtk", "spDef", "speed" }) do stat(ad, dozo, s, 2, { user = true }) end
      return true
    end
  end
  if k == "SLOW_START" then
    b.__ndxAbSlowStart = 5
    say(ad, "%s can't get it going!", who(ad, b))
    return true
  end
  -- Wind Rider, coming in with a Tailwind on its side (src/move_field.lua raises it when one starts)
  if k == "WIND_RIDER" then
    local field = C.MoveField and C.MoveField._on and (ad:ownSide(b) or {}).__ndx
    if field and (field.tailwind or 0) > 0 then return stat(ad, b, "attack", 1, { user = true }) == "worked" end
  end
  if k == "INTREPID_SWORD" and once("sword") then return stat(ad, b, "attack", 1, { user = true }) == "worked" end
  if k == "DAUNTLESS_SHIELD" and once("shield") then return stat(ad, b, "defense", 1, { user = true }) == "worked" end
  -- every standing foe (both in a double battle)
  local foes = C.foes(ad, b)
  if k == "SUPERSWEET_SYRUP" and #foes > 0 and once("syrup") then
    say(ad, "A supersweet aroma is wafting from %s!", who(ad, b))
    for _, f in ipairs(foes) do stat(ad, f, "evasion", -1, { allowPtr = true }) end
    return true
  end
  if k == "DOWNLOAD" and #foes > 0 then
    -- the foes' Defense and Sp. Def added up, their stat changes counted: Attack only against the
    -- lower Defense
    local okD, Damage = pcall(C.require, "src.core.game3.battle.damage")
    local function now(f, key)
      local v = tonumber(f.__ndxStat and f.__ndxStat[key]) or tonumber(f.mon and f.mon[key]) or 0
      return okD and Damage.applyStage and Damage.applyStage(v, f.stages and f.stages[key] or 0) or v
    end
    local d, s = 0, 0
    for _, f in ipairs(foes) do d, s = d + now(f, "defense"), s + now(f, "spDef") end
    return stat(ad, b, d < s and "attack" or "spAtk", 1, { user = true }) == "worked"
  end
  if k == "PASTEL_VEIL" then
    -- a poisoned partner is cured as it comes in
    local p = C.partner(ad, b)
    local s = p and ad:status(p)
    if s == "PSN" or s == "TOX" then
      ad:clearStatus(p)
      say(ad, "%s was cured of its poisoning!", who(ad, p))
      return true
    end
  end
  if k == "FOREWARN" and #foes > 0 then
    -- the strongest move any foe knows, one of them at random on a tie: a one-hit KO move counts
    -- as 150, those that pay damage back as 120, others without a power of their own as 80
    local best, power = {}, 0
    for _, f in ipairs(foes) do
      for _, mv in ipairs(f.mon and f.mon.moves or {}) do
        local n = type(mv) == "table" and tonumber(mv.id or mv.move) or tonumber(mv)
        local rec = n and n > 0 and C.moveRec(n)
        local p = rec and (tonumber(rec.power) or 0) or 0
        local eff, ids = rec and tonumber(rec.effect), C.EffectIds or {}
        if p > 0 then
          if eff == ids.OHKO then p = 150
          elseif eff == ids.COUNTER or eff == ids.MIRROR_COAT or REVENGE[C.moveKey(rec, n)] then p = 120
          elseif p == 1 then p = 80 end
        end
        if p > power then best, power = { n }, p elseif p > 0 and p == power then best[#best + 1] = n end
      end
    end
    best = #best > 1 and best[ad:roll(1, #best)] or best[1]
    if best then
      local okN, nm = pcall(C.Moves.displayName, best)
      say(ad, "%s's FOREWARN alerted it to %s!", who(ad, b), okN and nm or "a move")
      return true
    end
  end
  if k == "SCREEN_CLEANER" then
    local any = false
    for _, side in ipairs({ st.playerSide, st.enemySide }) do
      if side and ((side.expReflectTurns or 0) > 0 or (side.expLightScreenTurns or 0) > 0
          or (side.__ndx and side.__ndx.auroraVeil)) then
        side.expReflectTurns, side.expLightScreenTurns = nil, nil
        if side.__ndx then side.__ndx.auroraVeil = nil end
        any = true
      end
    end
    if any then say(ad, "All screens on the field were cleansed!") end
    return any
  end
  if k == "UNNERVE" or k == "AS_ONE_GLASTRIER" or k == "AS_ONE_SPECTRIER" then
    say(ad, "The opposing team is too nervous to eat Berries!")
    return true
  end
  if k == "NEUTRALIZING_GAS" then
    st.__ndxAbGas = true
    say(ad, "Neutralizing gas filled the area!")
    return true
  end
  if MOLD[k] and k ~= "MYCELIUM_MIGHT" then
    local line = ({ MOLD_BREAKER = "%s breaks the mold!", TURBOBLAZE = "%s is radiating a blazing aura!",
      TERAVOLT = "%s is radiating a bursting aura!" })[k]
    say(ad, line, who(ad, b))
    return true
  end
  if k == "FAIRY_AURA" or k == "DARK_AURA" then
    say(ad, "%s is radiating a %s aura!", who(ad, b), k == "FAIRY_AURA" and "fairy" or "dark")
    return true
  end
  if k == "AURA_BREAK" then
    say(ad, "%s reversed all other Pokemon's auras!", who(ad, b))
    return true
  end
  if k == "COMATOSE" then
    say(ad, "%s is drowsing!", who(ad, b))
    return true
  end
  if k == "TABLETS_OF_RUIN" or k == "SWORD_OF_RUIN" or k == "VESSEL_OF_RUIN" or k == "BEADS_OF_RUIN" then
    local what = ({ TABLETS_OF_RUIN = "ATTACK", SWORD_OF_RUIN = "DEFENSE", VESSEL_OF_RUIN = "SP. ATK",
      BEADS_OF_RUIN = "SP. DEF" })[k]
    say(ad, "%s's %s weakened the %s of all surrounding Pokemon!", who(ad, b), C.nameOf(k), what)
    return true
  end
  local surge = ({ ELECTRIC_SURGE = "ELECTRIC", PSYCHIC_SURGE = "PSYCHIC", GRASSY_SURGE = "GRASSY",
    MISTY_SURGE = "MISTY", HADRON_ENGINE = "ELECTRIC" })[k]
  if surge then return More.startTerrain(C, ad, surge, b) end
  if k == "ORICHALCUM_PULSE" then
    local okR, Rules = pcall(C.require, "src.core.game3.battle.rules")
    local kind = okR and Rules.weather.kind(st.weather) or st.weather
    if kind ~= "SUN" then
      st.weather, st.weatherTurns = "SUN", 5
      say(ad, "%s turned the sunlight harsh, sending its ancient pulse into a frenzy!", who(ad, b))
      pcall(ad.playAnim, ad, "general", "SUN_CONTINUES", nil, nil)
      return true
    end
  end
  return false
end

-- a terrain on the field for 5 turns, 8 with `by` holding a Terrain Extender (src/move_field.lua
-- keeps and ends it)
function More.startTerrain(C, ad, kind, by)
  local MF = C.MoveField
  if MF and MF.startTerrain then return MF.startTerrain(ad, kind, by) and true or false end
  local st = ad._st
  st.__ndxField = st.__ndxField or {}
  local f = st.__ndxField
  if (f.terrainTurns or 0) > 0 and f.terrain == kind then return false end
  f.terrain, f.terrainTurns = kind, 5
  return true
end

-- Multitype: the Plate's type
local PLATE = { FLAME_PLATE = "FIRE", SPLASH_PLATE = "WATER", ZAP_PLATE = "ELECTRIC", MEADOW_PLATE = "GRASS",
  ICICLE_PLATE = "ICE", FIST_PLATE = "FIGHTING", TOXIC_PLATE = "POISON", EARTH_PLATE = "GROUND",
  SKY_PLATE = "FLYING", MIND_PLATE = "PSYCHIC", INSECT_PLATE = "BUG", STONE_PLATE = "ROCK", SPOOKY_PLATE = "GHOST",
  DRACO_PLATE = "DRAGON", DREAD_PLATE = "DARK", IRON_PLATE = "STEEL", PIXIE_PLATE = "FAIRY" }
-- the type of the Plate b holds, or nil: by the held item's own id (src/held/gen3.lua), else its name
function More.plateOf(C, b)
  local item = tonumber(b and b.item) or 0
  if item <= 0 then return nil end
  local okHI, HI = pcall(require, "src.core.game3.battle.held_items")
  local env = okHI and type(HI) == "table" and HI.__ndxHeldHub and HI.__ndxHeldHub.env
  local row = env and env.byIndex and env.byIndex[item]
  local tn = row and PLATE[row.id]
  if not tn then
    local okN, name = pcall(C.itemName, item)
    tn = okN and name and PLATE[tostring(name):gsub("[^%w]+", "_")] or nil
  end
  return tn and C.ID[tn] or nil
end
-- Multitype: its type is its Plate's
function More.plateType(C, ad, b)
  b.type1, b.type2 = More.plateOf(C, b) or C.ID.NORMAL or 0, nil
end

-- Mimicry: the terrain's type
function More.mimicry(C, ad, b)
  local t = ({ ELECTRIC = C.ID.ELECTRIC, GRASSY = C.ID.GRASS, MISTY = C.ID.FAIRY, PSYCHIC = C.ID.PSYCHIC })[C.terrain(ad) or ""]
  if t then
    if not b.__ndxAbOwnTypes then b.__ndxAbOwnTypes = { b.type1, b.type2 } end
    if b.type1 ~= t or b.type2 then
      b.type1, b.type2 = t, nil
      return true
    end
  elseif b.__ndxAbOwnTypes then
    b.type1, b.type2 = b.__ndxAbOwnTypes[1], b.__ndxAbOwnTypes[2]
    b.__ndxAbOwnTypes = nil
    return true
  end
  return false
end

-- Schooling and Shields Down: the form for the Pokemon's HP
function More.formCheck(C, ad, b)
  local k = C.ab(ad, b)
  if k == "SCHOOLING" then
    local school = (tonumber(b.mon and b.mon.level) or 1) >= 20 and ad:hp(b) * 4 > ad:maxHp(b)
    if school and not b.__ndxAbSchool then
      b.__ndxAbSchool = true
      C.form(ad, b, "WISHIWASHI_SCHOOL", FORM.SCHOOL, ("%s formed a school!"):format(C.who(ad, b)))
      return true
    elseif not school and b.__ndxAbSchool then
      b.__ndxAbSchool = nil
      C.form(ad, b, nil, nil, ("%s stopped schooling!"):format(C.who(ad, b)))
      return true
    end
  elseif k == "SHIELDS_DOWN" then
    local core = ad:hp(b) * 2 <= ad:maxHp(b)
    if core and not b.__ndxAbCore then
      b.__ndxAbCore = true
      C.form(ad, b, miniorCore(b.mon), FORM.CORE, "Shields Down activated!")
      return true
    elseif not core and b.__ndxAbCore then
      b.__ndxAbCore = nil
      C.form(ad, b, nil, nil, "Shields Down deactivated!")
      return true
    end
  end
  return false
end

-- Mimicry and Ice Face follow the field: after every move, entry and turn
function More.fieldWatch(C, ad)
  local st = ad and ad._st
  if not st then return end
  local terrain, hail = C.terrain(ad), C.weather(ad) == "HAIL"
  if terrain ~= st.__ndxAbTerrainSeen then
    st.__ndxAbTerrainSeen = terrain
    for _, x in ipairs(ad:activeBattlers() or {}) do
      if ad:hp(x) > 0 and C.ab(ad, x) == "MIMICRY" then More.mimicry(C, ad, x) end
    end
  end
  if hail ~= (st.__ndxAbHailSeen or false) then
    st.__ndxAbHailSeen = hail
    if hail then
      for _, x in ipairs(ad:activeBattlers() or {}) do
        if ad:hp(x) > 0 and C.ab(ad, x) == "ICE_FACE" and monState(ad, x).noice then More.iceFaceBack(C, ad, x) end
      end
    end
  end
end

-- Ice Face: whole again, when hail or snow begins or its holder comes into it
function More.iceFaceBack(C, ad, b)
  monState(ad, b).noice = nil
  C.form(ad, b, nil, nil, ("%s's ICE FACE was restored!"):format(C.who(ad, b)))
end

-- Poison Puppeteer: `target`, just poisoned by `user`'s move, is confused too
function More.puppeteer(C, ad, user, target)
  local s = ad:status(target)
  if C.ab(ad, user) ~= "POISON_PUPPETEER" or ad:hp(target) <= 0 or not (s == "PSN" or s == "TOX")
      or (target.confusionTurns or 0) > 0 or not ad:applyConfusion(target) then
    return false
  end
  ad:sayText("STRINGID_PKMNWASCONFUSED", { eff = target })
  return true
end

-- whether `item` is a Z-Crystal, or the Mega Stone or the orb that changes a's or b's species
-- (src/gimmicks/core.lua's tables, through our own exports: made after this module is installed)
function More.gimmickItem(item, a, b)
  local exports = More._mod and More._mod.exports
  local G = type(exports) == "table" and exports._gimmicks
  local core = type(G) == "table" and G._state and G._state.core
  if not core then return false end
  local ok, bound = pcall(function()
    local id = core.host.heldId({ mon = { item = item } })
    if not id then return false end
    if core.crystals[id] then return true end
    for _, x in ipairs({ a, b }) do
      local base = core.host.baseId(core.host.formId(x))
      for _, m in ipairs(core.megas[base] or {}) do
        if m.stone == id then return true end
      end
      if core.primals[base] and core.primals[base].orb == id then return true end
    end
    return false
  end)
  return ok and bound or false
end

-- whether `taker` may take the item b holds (Magician, Pickpocket): not through Sticky Hold, not
-- Mail, the Enigma Berry or an item that decides the form of one of the two
function More.takeable(C, ad, b, taker)
  local item = C.item(b)
  if item <= 0 or (ad:hp(b) > 0 and C.ab(ad, b) == "STICKY_HOLD") then return false end
  if item == 175 or (C.Secondary and C.Secondary.isMail and C.Secondary.isMail(item)) then return false end
  return not (C.MoveRules and C.MoveRules.formBound and C.MoveRules.formBound(item, b, taker))
end

-- Long Reach, Protective Pads: M's move without its contact; the returned function gives it back
function More.untouched(C, M)
  local mv = M.move
  if not (type(mv) == "table" and contact(mv) and M.user)
      or not (C.ab(M.adapter, M.user) == "LONG_REACH" or heldKind(M.user) == "protectivePads") then return nil end
  local copy = {}
  for k, v in pairs(mv) do copy[k] = v end
  copy.flags = (tonumber(mv.flags) or 0) - 1
  M.move = copy
  return function() if M.move == copy then M.move = mv end end
end

-- what one hit of a move with several sets off, before the next one lands
function More.betweenHits(C, M)
  local st = M.adapter and M.adapter._st
  local mold = st and st.__ndxAbMold
  if mold then st.__ndxAbMold = nil end
  local back = More.untouched(C, M)
  if C.RA and C.RA.reactToHit then pcall(C.RA.reactToHit, M) end
  pcall(More.afterHit, C, M, true)
  if back then back() end
  if mold then st.__ndxAbMold = mold end
  M.__ndxReacted = M.hitsLanded
  M.target.__ndxAbHpHit = M.adapter:hp(M.target)
end

-- after a hit lands: the target's ability, then the user's (Ab.onDamage; `mid`: between the hits
-- of one move, where what belongs to the whole move still waits)
function More.afterHit(C, M, mid)
  local ad, user, target = M.adapter, M.user, M.target
  if not (ad and user and target) or target == user or M.noEffect or not M.targetDamaged then return false end
  local who, say, stat = C.who, C.say, C.stat
  local ta, ua = C.ab(ad, target), C.ab(ad, user)
  local num = tonumber(M.mnum)
  local mt = tonumber(M.moveType or (M.move and M.move.type)) or 0
  local touched = contact(M.move)
  local tUp, uUp = ad:hp(target) > 0, ad:hp(user) > 0
  local hp0 = tonumber(target.__ndxAbHpBefore) or ad:hp(target)
  -- the last hit's own were done as it landed (More.betweenHits)
  local done = not mid and M.__ndxReacted ~= nil and M.__ndxReacted == M.hitsLanded
  local half = ad:maxHp(target) / 2
  local crossed = tUp and hp0 > half and ad:hp(target) <= half
  local did = false
  local ID = C.ID
  if user.__ndxAbPierce == target then
    user.__ndxAbPierce = nil
    say(ad, "%s couldn't fully protect itself and got hurt!", who(ad, target))
  end
  if target.__ndxAbWinds and (target.__ndxAbWinds == true or target.__ndxAbWinds == num) then
    target.__ndxAbWinds = nil
    say(ad, "The mysterious strong winds weakened the attack!")
  end
  -- the target's
  if ta == "SPICY_SPRAY" and not done and uUp and not ad:status(user) and ad:canApplyStatus(user, "BRN", target, {}) then
    ad:applyStatus(user, "BRN", target, { force = true })
    say(ad, "%s was burned by %s's SPICY SPRAY!", who(ad, user), who(ad, target))
    did = true
  end
  if target.__ndxAbIllusion then
    -- a damaging hit breaks the illusion
    More.illusionOff(target)
    if tUp then say(ad, "%s's illusion wore off!", who(ad, target)) end
    did = true
  end
  if ta == "PERISH_BODY" and touched and uUp and tUp and not user.expPerishTurns then
    user.expPerishTurns, user.perishSong = 3, true
    if not target.expPerishTurns then target.expPerishTurns, target.perishSong = 3, true end
    say(ad, "Both Pokemon will faint in three turns!")
    did = true
  end
  if ta == "INNARDS_OUT" and not tUp and uUp then
    ad:applyHpLoss(user, math.max(1, tonumber(target.__ndxAbHpHit) or hp0))
    say(ad, "%s was hurt by %s's INNARDS OUT!", who(ad, user), who(ad, target))
    if M.tryFaintUser then M:tryFaintUser() end
    did = true
  end
  if not done then
    -- while it stands
    if tUp and ta == "ANGER_POINT" and target.__ndxAbCritTaken then
      target.__ndxAbCritTaken = nil
      if target.stages and (target.stages.attack or 0) < 6 then
        target.stages.attack = 6
        say(ad, "%s maxed its ATTACK!", who(ad, target))
        did = true
      end
    elseif tUp and ta == "STEAM_ENGINE" and (mt == ID.FIRE or mt == ID.WATER) then
      did = stat(ad, target, "speed", 6) == "worked"
    elseif tUp and ta == "THERMAL_EXCHANGE" and mt == ID.FIRE then
      did = stat(ad, target, "attack", 1) == "worked"
    elseif tUp and ta == "WATER_COMPACTION" and mt == ID.WATER then
      did = stat(ad, target, "defense", 2) == "worked"
    elseif tUp and ((ta == "WIND_POWER" and C.flag("wind", M.move, num)) or ta == "ELECTROMORPHOSIS") then
      -- charged until its next Electric move, however many turns that takes (Engine.resolveMove
      -- ends it)
      target.expCharged, target.chargedUp, target.__ndxAbCharge = 99, true, true
      say(ad, "Being hit by %s charged %s with power!", M.moveName or "the move", who(ad, target))
      did = true
    -- knocked out by the hit too
    elseif ta == "COTTON_DOWN" then
      -- every other Pokemon on the field, its own partner too
      say(ad, "%s's COTTON DOWN scattered!", who(ad, target))
      for _, x in ipairs(ad:activeBattlers() or {}) do
        if x ~= target and ad:hp(x) > 0 then stat(ad, x, "speed", -1, { allowPtr = true }) end
      end
      did = true
    elseif (ta == "GOOEY" or ta == "TANGLING_HAIR") and touched and uUp then
      stat(ad, user, "speed", -1, { allowPtr = true })
      did = true
    elseif ta == "SAND_SPIT" then
      local st = ad._st
      if st.weather ~= "SAND" then
        st.weather, st.weatherTurns = "SAND", 5
        say(ad, "A sandstorm kicked up!")
        pcall(ad.playAnim, ad, "general", "SANDSTORM_CONTINUES", nil, nil)
        did = true
      end
    elseif ta == "SEED_SOWER" then
      did = More.startTerrain(C, ad, "GRASSY", target)
    elseif ta == "TOXIC_DEBRIS" and C.physical(mt) then
      local side = ad:ownSide(user)
      if side then
        side.__ndx = side.__ndx or {}
        if (side.__ndx.toxicSpikes or 0) < 2 then
          side.__ndx.toxicSpikes = (side.__ndx.toxicSpikes or 0) + 1
          say(ad, "Poison spikes were scattered around %s's feet!", who(ad, user))
          did = true
        end
      end
    elseif ta == "CURSED_BODY" and uUp and num and num ~= 165 and not user.expDisabledMove
        and tonumber(M.effect) ~= (C.EffectIds or {}).FUTURE_SIGHT
        and C.ab(ad, user) ~= "AROMA_VEIL" and C.ab(ad, C.partner(ad, user)) ~= "AROMA_VEIL"
        and ad:roll(1, 100) <= 30 then
      user.expDisabledMove, user.expDisableTurns = num, 4
      say(ad, "%s's %s was disabled by %s's CURSED BODY!", who(ad, user), M.moveName or "move", who(ad, target))
      did = true
    elseif (ta == "MUMMY" or ta == "LINGERING_AROMA") and touched and uUp then
      local k = C.ab(ad, user)
      if k ~= "MUMMY" and k ~= "LINGERING_AROMA" and not C.abFlag("cantsuppress", k)
          and heldKind(user) ~= "abilityShield" then
        C.setAbility(user, ta)
        say(ad, "%s's ability became %s!", who(ad, user), C.nameOf(ta))
        did = true
      end
    elseif ta == "WANDERING_SPIRIT" and touched and uUp then
      local k = C.ab(ad, user)
      if k and not C.abFlag("failskillswap", k) and heldKind(user) ~= "abilityShield"
          and heldKind(target) ~= "abilityShield" then
        C.setAbility(user, "WANDERING_SPIRIT")
        C.setAbility(target, k)
        say(ad, "%s swapped abilities with its target!", who(ad, target))
        did = true
      end
    elseif ta == "GULP_MISSILE" and target.__ndxAbGulp and uUp then
      local prey = target.__ndxAbGulp
      target.__ndxAbGulp = nil
      ad:applyHpLoss(user, math.max(1, math.floor(ad:maxHp(user) / 4)))
      local line = ("%s spat out its catch!"):format(who(ad, target))
      if tUp then C.form(ad, target, nil, nil, line) else say(ad, "%s", line) end
      if prey == "pikachu" then
        if ad:canApplyStatus(user, "PAR", target, {}) then
          ad:applyStatus(user, "PAR", target, { force = true })
          ad:sayText("STRINGID_PKMNWASPARALYZED", { eff = user })
        end
      else
        stat(ad, user, "defense", -1, { allowPtr = true })
      end
      if M.tryFaintUser then M:tryFaintUser() end
      did = true
    end
  end
  if tUp and not mid then
    if ta == "PICKPOCKET" and touched and uUp and C.item(target) == 0 and More.takeable(C, ad, user, target) then
      local item = C.item(user)
      C.setItem(user, 0)
      C.setItem(target, item)
      say(ad, "%s stole %s's %s!", who(ad, target), who(ad, user), C.itemName(item))
      did = true
    end
    if crossed then
      if ta == "BERSERK" then did = stat(ad, target, "spAtk", 1) == "worked" or did
      elseif ta == "ANGER_SHELL" then
        say(ad, "%s's ANGER SHELL activated!", who(ad, target))
        for _, s in ipairs({ "attack", "spAtk", "speed" }) do stat(ad, target, s, 1, { user = true }) end
        for _, s in ipairs({ "defense", "spDef" }) do stat(ad, target, s, -1, { user = true, certain = true }) end
        did = true
      elseif ta == "WIMP_OUT" or ta == "EMERGENCY_EXIT" then
        C.switchOut(ad, target)
        did = true
      end
    end
  end
  if not mid then target.__ndxAbHpBefore, target.__ndxAbHpHit = nil, nil end
  -- the user's
  if not uUp then return did end
  local key = C.moveKey(M.move, num)
  if ua == "MAGICIAN" and not mid and C.item(user) == 0 and not M.hitSubstitute and key ~= "FLING"
      and key ~= "NATURALGIFT" and tonumber(M.effect) ~= (C.EffectIds or {}).FUTURE_SIGHT
      and More.takeable(C, ad, target, user) then
    local item = C.item(target)
    C.setItem(target, 0)
    C.setItem(user, item)
    say(ad, "%s stole %s's %s!", who(ad, user), who(ad, target), C.itemName(item))
    did = true
  end
  if tUp and not done and not M.hitSubstitute and not ad:status(target) then
    if ua == "TOXIC_CHAIN" and not (C.RA and C.RA.sparedAdded and C.RA.sparedAdded(ad, target))
        and ad:roll(1, 100) <= 30 and ad:canApplyStatus(target, "TOX", user, {}) then
      ad:applyStatus(target, "TOX", user, { force = true })
      ad:statusAnim(target, "TOX")
      ad:sayText("STRINGID_PKMNBADLYPOISONED", { eff = target })
      did = true
    end
  end
  if mid then return did end
  if target.__ndxAbStatusBefore == false then did = More.puppeteer(C, ad, user, target) or did end
  target.__ndxAbStatusBefore = nil
  -- Order Up with Tatsugiri in Dondozo's mouth: a stat by Tatsugiri's form (Sheer Force leaves it)
  if key == "ORDERUP" and user.__ndxAbCommanded then
    local form = (C.MoveRules and C.MoveRules._formIds or {})[tonumber(user.__ndxAbCommanded.species) or -1]
    did = stat(ad, user, form == "TATSUGIRI_DROOPY" and "defense" or form == "TATSUGIRI_STRETCHY" and "speed"
      or "attack", 1, { user = true }) == "worked" or did
  end
  if not tUp then
    local k = ua
    if k == "AS_ONE_GLASTRIER" or k == "CHILLING_NEIGH" then did = stat(ad, user, "attack", 1) == "worked" or did
    elseif k == "AS_ONE_SPECTRIER" or k == "GRIM_NEIGH" then did = stat(ad, user, "spAtk", 1) == "worked" or did end
  end
  return did
end

-- the end of the turn, per battler
-- Flower Gift: Cherrim's Sunshine Form while the sun is out
function More.flowerForm(C, ad, b)
  local sun = C.weather(ad) == "SUN"
  if sun and not b.__ndxAbSunshine then
    if C.form(ad, b, "CHERRIM_SUNSHINE", nil, nil) then b.__ndxAbSunshine = true end
  elseif not sun and b.__ndxAbSunshine then
    b.__ndxAbSunshine = nil
    C.form(ad, b, nil, nil, nil)
  end
end

function More.endOfTurn(C, ad, b)
  local k = C.ab(ad, b)
  local who, say = C.who, C.say
  More.fieldWatch(C, ad)
  -- Zygarde at half HP or less: Complete Forme for the rest of the battle (Power Construct)
  if not b.__ndxComplete and ad:hp(b) > 0 and ad:hp(b) * 2 <= ad:maxHp(b) then
    local FB = C.Engine and rawget(C.Engine, "__ndxFormsBattle")
    if FB and FB.fits and FB.fits(b, "ZYGARDE_COMPLETE") then
      b.__ndxComplete = true
      say(ad, "You sense the presence of many!")
      C.form(ad, b, "ZYGARDE_COMPLETE", nil, ("%s transformed into its Complete Forme!"):format(who(ad, b)), "battle")
      return true
    end
  end
  -- Commander: Tatsugiri stays hidden while its Dondozo stands
  if b.__ndxAbCommanding then
    local dozo, here = b.__ndxAbCommanding, false
    for _, x in ipairs(ad:activeBattlers() or {}) do if x == dozo and ad:hp(x) > 0 then here = true end end
    if here then b.semiInvulnerable = "VANISHED" else b.__ndxAbCommanding, b.semiInvulnerable = nil, nil end
  end
  if k == "FLOWER_GIFT" then More.flowerForm(C, ad, b) end
  if k == "SOLAR_POWER" and C.weather(ad) == "SUN" then
    ad:applyHpLoss(b, math.max(1, math.floor(ad:maxHp(b) / 8)))
    say(ad, "%s was hurt by its SOLAR POWER!", who(ad, b))
    return true
  end
  if k == "MOODY" and b.stages then
    -- one stat (not accuracy or evasion) up two stages, another down one
    local STATS = { "attack", "defense", "spAtk", "spDef", "speed" }
    local ups, downs = {}, {}
    for _, s in ipairs(STATS) do
      if (b.stages[s] or 0) < 6 then ups[#ups + 1] = s end
      if (b.stages[s] or 0) > -6 then downs[#downs + 1] = s end
    end
    local up = #ups > 0 and ups[ad:roll(1, #ups)] or nil
    if up then C.stat(ad, b, up, 2, { user = true }) end
    local left = {}
    for _, s in ipairs(downs) do if s ~= up then left[#left + 1] = s end end
    if #left > 0 then C.stat(ad, b, left[ad:roll(1, #left)], -1, { user = true, certain = true }) end
    return up ~= nil or #left > 0
  end
  if k == "HARVEST" and b.__ndxAbHarvest and C.item(b) == 0 and (C.weather(ad) == "SUN" or ad:roll(1, 2) == 1) then
    local item = b.__ndxAbHarvest
    b.__ndxAbHarvest = nil
    C.setItem(b, item)
    say(ad, "%s harvested one %s!", who(ad, b), C.itemName(item))
    return true
  end
  if k == "HEALER" then
    local p = C.partner(ad, b)
    if p and ad:status(p) and ad:roll(1, 10) <= 3 then
      ad:clearStatus(p)
      if C.State and C.State.partyMon then
        local pm = safe(C.State.partyMon, p)
        if pm then pm.status = nil end
      end
      say(ad, "%s's HEALER cured %s's status problem!", who(ad, b), who(ad, p))
      return true
    end
  end
  if k == "BAD_DREAMS" then
    local any = false
    for _, x in ipairs(C.foes(ad, b)) do
      if ad:status(x) == "SLP" or C.ab(ad, x) == "COMATOSE" then
        ad:applyHpLoss(x, math.max(1, math.floor(ad:maxHp(x) / 8)))
        say(ad, "%s is tormented!", who(ad, x))
        any = true
      end
    end
    return any
  end
  if k == "SLOW_START" and slowStart(b) then
    b.__ndxAbSlowStart = b.__ndxAbSlowStart - 1
    if b.__ndxAbSlowStart == 0 then
      say(ad, "%s finally got its act together!", who(ad, b))
      return true
    end
    return false
  end
  -- Zen Mode (Darmanitan's hidden ability): at half HP or less it takes Zen Mode for as long as
  -- it is out, and goes back above half
  if k == "ZEN_MODE" and ad:hp(b) > 0 then
    local low = ad:hp(b) * 2 <= ad:maxHp(b)
    if low and not b.__ndxAbZen then
      local FB = C.Engine and rawget(C.Engine, "__ndxFormsBattle")
      for _, id in ipairs({ "DARMANITAN_ZEN", "DARMANITAN_GALAR_ZEN" }) do
        if FB and FB.fits and FB.fits(b, id) then
          b.__ndxAbZen = true
          C.form(ad, b, id, nil, ("%s transformed into Zen Mode!"):format(who(ad, b)))
          return true
        end
      end
    elseif not low and b.__ndxAbZen then
      b.__ndxAbZen = nil
      C.form(ad, b, nil, nil, ("%s left Zen Mode!"):format(who(ad, b)))
      return true
    end
    return false
  end
  if k == "HUNGER_SWITCH" then
    b.__ndxAbHangry = not b.__ndxAbHangry or nil
    if b.__ndxAbHangry then C.form(ad, b, "MORPEKO_HANGRY") else C.form(ad, b, nil) end
    return false
  end
  if k == "SCHOOLING" or k == "SHIELDS_DOWN" then return More.formCheck(C, ad, b) end
  if k == "MIMICRY" then return More.mimicry(C, ad, b) end
  if k == "CUD_CHEW" then
    -- the Berry of the turn before, eaten again whatever its holder's HP; what it holds stays
    local c = b.__ndxAbCud
    local st = ad._st
    if c and st and c.turn < (st.turn or 0) then
      local held = C.item(b)
      b.item = c.item
      if C.MoveRules and C.MoveRules.eatBerry then pcall(C.MoveRules.eatBerry, ad, b) end
      C.setItem(b, held)
      b.__ndxAbCud = nil
      return true
    end
  end
  return false
end

-- after the cart's berry code ran (HeldItems.normal): Ripen, Cheek Pouch, Cud Chew
function More.ateBerry(C, ad, b, item, hp0, stages0)
  if item == 0 or (tonumber(b.item) or 0) ~= 0 then return end
  b.__ndxAbItemAtEntry = item                      -- (Unburden: it held one, if only for a moment)
  -- any held item used up: a Symbiosis partner hands over its own
  More.symbiosis(C, ad, b)
  if not C.isBerry(item) then return end
  local k = C.ab(ad, b)
  if k == "HARVEST" then b.__ndxAbHarvest = item end
  if k == "RIPEN" then
    local healed = ad:hp(b) - hp0
    if healed > 0 then ad:heal(b, healed) end
    for s, v in pairs(b.stages or {}) do
      local d = v - (stages0[s] or 0)
      if d > 0 then b.stages[s] = math.min(6, v + d) end
    end
  elseif k == "CHEEK_POUCH" and ad:hp(b) > 0 and ad:hp(b) < ad:maxHp(b) then
    ad:heal(b, math.floor(ad:maxHp(b) / 3))
    C.say(ad, "%s's CHEEK POUCH restored its HP!", C.who(ad, b))
  elseif k == "CUD_CHEW" and not b.__ndxAbCud and ad._st then
    b.__ndxAbCud = { item = item, turn = ad._st.turn or 0 }
  end
end

-- Illusion: the disguise ends (for the rest of this time in battle)
function More.illusionOff(b)
  b.__ndxAbIllusion = false
  -- the battle menu's "What will ... do?" is kept per Pokemon: ask for it anew
  local Ui = More._ui
  if type(Ui) == "table" then Ui._promptFor, Ui._promptText = nil, nil end
end

-- Symbiosis: b's item was used up; a partner with Symbiosis passes it its own
function More.symbiosis(C, ad, b)
  if ad:hp(b) <= 0 or C.item(b) ~= 0 then return false end
  local p = C.partner(ad, b)
  if not (p and C.ab(ad, p) == "SYMBIOSIS" and C.item(p) > 0) then return false end
  local item = C.item(p)
  C.setItem(p, 0)
  C.setItem(b, item)
  C.say(ad, "%s shared its %s with %s using SYMBIOSIS!", C.who(ad, p), C.itemName(item), C.who(ad, b))
  return true
end

-- a move of another mod's that ignores the target's abilities (as Sunsteel Strike), by its number
function More.addMoldMove(num)
  num = tonumber(num)
  if not num then return false end
  MOLD_NUMS[num] = true
  return true
end

return More
