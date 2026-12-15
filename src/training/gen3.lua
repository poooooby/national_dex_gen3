-- Balls, training items and Charms on FireRed to Emerald (data/training.lua): their Bag items and
-- what the training ones do (src/training/core.lua). The Balls' catching is src/balls.lua, the
-- Charms' work src/charms.lua.
--
-- The stat sums: the engine works every stat out in Pokemon.calcStats(species, level, ivs, evs,
-- personality), called by Pokemon.applyStats(mon) and, for a boxed Pokemon's summary on Ruby and
-- Sapphire, with a copy's own tables. The wraps hand it a trained stat's IV as 31 and a Mint's
-- nature in the personality's place (calcStats reads nothing else from it). The Pokemon's own IVs
-- and personality are never written.
--
--   G.register(opts)  while mods load: the items, and the stat wraps (a save's stats are worked
--                     out as it loads). opts: { mod, require, load = fn(path) -> a file of this mod,
--                     fx = src/forms/fx_gen3.lua, hidden = src/hidden_ability.lua, isNight = fn(session),
--                     reader = fn -> the Pokedex (src/charms.lua), log }
--   G.install(opts)   on game.ready. opts: { itemIndex = fn(slug), slots (src/wild_items.lua) }
--   G.icons() / G.ableWith(item, mon) / G.note(mon) / G.byId
--
-- Also here: a Bottle Cap now and then from Pickup, and what the newer species hold in the wild
-- (src/wild_items.lua).
local G = { items = {}, byIndex = {}, byId = {} }
local state = {}

local function req(name)
  local ok, m = pcall(state.require, name)
  return ok and type(m) == "table" and m or nil
end

local IV = { hp = "hp", attack = "atk", defense = "def", spAtk = "spa", spDef = "spd", speed = "spe" }
local ALL = { "hp", "attack", "defense", "spAtk", "spDef", "speed" }

-- ------------------------------------------------------------------ the stat sums
local function installStats(Core)
  local Pokemon = req("src.core.game3.pokemon")
  if not (Pokemon and type(Pokemon.calcStats) == "function" and type(Pokemon.applyStats) == "function") then return false end
  local hub = rawget(Pokemon, "__ndxTraining")
  if not hub then
    hub = { byIvs = setmetatable({}, { __mode = "kv" }) }
    rawset(Pokemon, "__ndxTraining", hub)
    local calc, apply = Pokemon.calcStats, Pokemon.applyStats
    local current
    Pokemon.calcStats = function(species, level, ivs, evs, personality, ...)
      local mon = current or (ivs ~= nil and hub.byIvs[ivs]) or nil
      current = nil
      if mon and hub.read then ivs, personality = hub.read(mon, ivs, personality) end
      return calc(species, level, ivs, evs, personality, ...)
    end
    Pokemon.applyStats = function(mon, ...)
      current = nil
      if type(mon) == "table" and hub.marked and hub.marked(mon) then
        current = mon
        if type(mon.ivs) == "table" then hub.byIvs[mon.ivs] = mon end
      end
      local ok, a, b = pcall(apply, mon, ...)
      current = nil
      if not ok then error(a, 0) end
      return a, b
    end
  end
  hub.marked = Core.marked
  hub.read = function(mon, ivs, personality)
    local t, mint = Core.trained(mon), Core.mint(mon)
    if t then
      local full = {}
      for k, v in pairs(type(ivs) == "table" and ivs or {}) do full[k] = v end
      for stat, key in pairs(IV) do if t[stat] then full[key] = 31 end end
      ivs = full
    end
    return ivs, mint or personality
  end
  return true
end

-- ------------------------------------------------------------------ the host
local function newHost()
  local host = { stats = ALL, names = { hp = "HP", attack = "ATTACK", defense = "DEFENSE", spAtk = "SP. ATK",
    spDef = "SP. DEF", speed = "SPEED" } }
  function host.level(mon) return tonumber(mon.level) or 1 end
  function host.name(mon)
    local P = req("src.core.game3.pokemon")
    local ok, n = pcall(function() return P.displayMonName(mon) end)
    return ok and n or mon.nickname or mon.name or "It"
  end
  function host.nature(mon)
    local P = req("src.core.game3.pokemon")
    return P and P.natureId(mon.personality) or nil
  end
  function host.perfect(mon, stat)
    return (tonumber(type(mon.ivs) == "table" and mon.ivs[IV[stat]]) or 0) >= 31
  end
  function host.refresh(mon)
    local P = req("src.core.game3.pokemon")
    local hp, max = tonumber(mon.hp) or 0, tonumber(mon.maxHp) or 0
    P.applyStats(mon)
    local now = tonumber(mon.maxHp) or max
    mon.hp = hp <= 0 and 0 or math.max(1, math.min(now, hp + now - max))
  end
  -- its species' other ability (never over a hidden one: the Ability Patch takes that off)
  function host.switchAbility(mon, dry)
    local P = req("src.core.game3.pokemon")
    if not P or (state.hidden and state.hidden.has(mon)) then return nil end
    local slot = P.speciesOf(mon)
    local pair = P.abilities(slot)
    local a, b = tonumber(pair[1]) or 0, tonumber(pair[2]) or 0
    if b == 0 or a == b then return nil end
    local num = tonumber(mon.abilityNum)
    if num ~= 0 and num ~= 1 then num = (tonumber(mon.personality) or 0) % 2 end
    local now = num == 0 and b or a
    if not dry then
      mon.abilityNum = 1 - num
      mon.ability, mon.abilityId = now, now
    end
    local ok, name = pcall(P.abilityName, now)
    return ok and name or "another"
  end
  function host.feather(mon, stat, dry)
    local P = req("src.core.game3.pokemon")
    local evs, key = P.evsOf(mon), IV[stat]
    local now = tonumber(evs[key]) or 0
    local add = math.min(state.core.FEATHER_EVS, (P.MAX_PER_STAT_EVS or 255) - now,
      (P.MAX_TOTAL_EVS or 510) - P.evCount(mon))
    if add <= 0 then return false end
    if not dry then
      evs[key] = now + add
      host.refresh(mon)
      pcall(P.itemFriendship, mon, { 3, 2, 1 })
    end
    return true
  end
  return host
end

-- ------------------------------------------------------------------ the items
local PULSE = { cap = { 0.80, 0.86, 0.96 }, goldCap = { 1.00, 0.84, 0.36 } }
-- a Bottle Cap's shine over the Pokemon, with its line. -> playing
local function shine(mon, item, line)
  local X, P = state.fx, req("src.core.game3.pokemon")
  if not (X and X.scene and P) then return false end
  local slot = P.speciesOf(mon)
  local okS, shiny = pcall(P.isShiny, mon)
  local ok, on = pcall(X.scene, slot, slot, { fx = { "pulse", colour = PULSE[item.kind] } }, true,
    { shiny = okS and shiny or false, text = line })
  return ok and on == true
end

local function useOf(item)
  return function(ctx)
    local T, mon = G.T, ctx and ctx.target
    if not (T and type(mon) == "table") then return "failed", { state.core.NO_EFFECT } end
    local done, line, choose = T.use(mon, item)
    if choose then
      local session = ctx.session
      if T.openChoice(state.fx, mon, item, nil, function(text)
        local Bag = req("src.core.game3.bag")
        local bag = session and session.bag or ctx.bag
        if Bag and Bag.remove and bag then pcall(Bag.remove, bag, item.index, 1) end
        shine(mon, item, text)
      end) then
        return "kept", { "Which stat will it train?" }
      end
      done, line = T.use(mon, item, T.firstStat(mon))
    end
    if not done then return "failed", { line or state.core.NO_EFFECT } end
    return "consumed", { line }
  end
end

local function sessionOf()
  local R = req("src.core.game3.runtime")
  local ok, s = pcall(function() return R and R.getSession and R.getSession() end)
  return ok and type(s) == "table" and s or nil
end

-- the cave the player stands in (map type 4, underground): the Dusk Ball's
local function inCave()
  local Map = req("src.core.game3.map")
  local def = Map and Map.currentDef and Map.currentDef()
  return type(def) == "table" and tonumber(def.mapType) == 4
end

function G.register(opts)
  opts.core, opts.data = opts.load("src/training/core.lua"), opts.load("data/training.lua") or {}
  state.require, state.core, state.fx, state.hidden, state.mod = opts.require, opts.core, opts.fx, opts.hidden, opts.mod
  state.log, state.load = opts.log, opts.load
  G.items, G.byIndex, G.byId = {}, {}, {}
  G.T = opts.core.new(newHost())
  local mod = opts.mod
  local items, effects = mod.content and mod.content.items, mod.content and mod.content.item_effects
  if not items then return 0 end
  for _, it in ipairs(opts.data.items or {}) do
    local rec = { id = it.id, name = it.name, index = it.index, price = it.price or 0, pocket = "ITEMS",
      description = it.description }
    if it.kind == "ball" then
      rec.pocket, rec.fieldUse = "POKE_BALLS", "battle"
    elseif it.kind == "charm" then
      rec.pocket, rec.importance = "KEY_ITEMS", 1
    else
      local okE = effects and pcall(function()
        effects:register(it.id, { use = useOf(it), needsTarget = true, field = true, battle = false })
      end)
      rec.effect = okE and it.id or nil
    end
    local ok, err = pcall(function() items:register(it.id, rec) end)
    if ok then
      G.items[#G.items + 1] = it
      G.byIndex[it.index], G.byId[it.id] = it, it
    elseif opts.log then
      opts.log:warn("%s not registered: %s", it.id, tostring(err))
    end
  end
  local Balls = opts.load("src/balls.lua")
  if Balls then
    G.Balls = Balls
    G.balls = Balls.gen3({ mod = mod, require = opts.require, items = G.items, log = opts.log,
      isNight = function(session) return opts.isNight and opts.isNight(session or sessionOf()) end, inCave = inCave })
  end
  local Charms = opts.load("src/charms.lua")
  if Charms then
    G.Charms = Charms
    G.charms = Charms.new({ mod = mod, generation = 3, require = opts.require, items = G.items, log = opts.log,
      reader = opts.reader, state = sessionOf })
    G.charms.hooks()
  end
  local okS, did = pcall(installStats, opts.core)
  if not (okS and did) and opts.log then opts.log:warn("Mints and Bottle Caps change no stats: %s", tostring(did)) end
  return #G.items
end

-- the party and the boxes: every marked Pokemon's stats, worked out again
function G.refreshAll()
  local s, P = sessionOf(), req("src.core.game3.pokemon")
  if not (s and P) then return 0 end
  local n = 0
  local function each(list)
    for _, mon in pairs(type(list) == "table" and list or {}) do
      if type(mon) == "table" and state.core.marked(mon) and pcall(P.applyStats, mon) then n = n + 1 end
    end
  end
  each(s.party)
  for _, box in pairs(type(s.storage) == "table" and type(s.storage.boxes) == "table" and s.storage.boxes or {}) do
    if type(box) == "table" then each(box.mons) end
  end
  return n
end

-- the party screen's ABLE / NOT ABLE (src/forms/gen3.lua asks, for an item it does not know)
function G.ableWith(item, mon)
  local it = G.byIndex[tonumber(item) or -1] or G.byId[item]
  if not it or it.kind == "ball" or it.kind == "charm" then return nil end
  if mon == nil then return true end
  return G.T.usable(mon, it)
end

-- "ADAMANT MINT" for the summary, which shows the nature it was born with
function G.note(mon)
  local n = state.core and state.core.mint(mon)
  return n and (state.core.NATURES[n] .. " MINT") or nil
end

-- Pickup: 1 in 100 for a Lv. 50 or higher Pokemon that found nothing else (Scarlet / Violet's
-- rare find). A wrap of the engine's own step, after it.
local function empty(v) return v == nil or v == 0 or v == "" or v == "NONE" or v == "ITEM_NONE" end
function G.pickup(party, random)
  local cap = G.byId.BOTTLE_CAP
  local Prize, P = req("src.core.game3.battle.prize"), req("src.core.game3.pokemon")
  if not (cap and Prize and P and type(party) == "table") then return 0 end
  local n = 0
  for i = 1, 6 do
    local mon = party[i]
    if type(mon) == "table" and not (mon.isEgg or mon.egg) and (tonumber(mon.level) or 0) >= 50
        and empty(mon.item) and empty(mon.heldItem) then
      local ability = tonumber(mon.abilityId) or tonumber(mon.ability) or P.abilityId(P.speciesOf(mon), mon.personality or 0)
      if ability == (Prize.ABILITY_PICKUP or 53) and random() % 100 == 0 then
        mon.item, mon.heldItem = cap.index, cap.index
        n = n + 1
      end
    end
  end
  return n
end
local function installPickup()
  local Prize = req("src.core.game3.battle.prize")
  if not (Prize and type(Prize.pickup) == "function") then return false end
  local hub = rawget(Prize, "__ndxTraining")
  if not hub then
    hub = {}
    rawset(Prize, "__ndxTraining", hub)
    local pickup = Prize.pickup
    Prize.pickup = function(party, random, rules, ...)
      local picked = pickup(party, random, rules, ...)
      if hub.find and not (rules and (rules.pickup == false or rules.noPickup or rules.pyramidSession)) then
        pcall(hub.find, party, random)
      end
      return picked
    end
  end
  hub.find = function(party, random)
    local rng = random or (req("src.core.game3.rng") or {}).Random
    if type(rng) == "function" then G.pickup(party, rng) end
  end
  return true
end

local function installWild(opts)
  local W, rows, P = state.load("src/wild_items.lua"), state.load("data/wild_items.lua"), req("src.core.game3.pokemon")
  if not (W and rows and P and opts and opts.itemIndex and opts.slots) then return 0 end
  local function apply(mod)
    local meta = type(mod) == "table" and mod._speciesMeta or P._speciesMeta
    if type(meta) ~= "table" then return 0 end
    return W.gen3(meta, rows, opts.itemIndex, opts.slots)
  end
  if type(P.onReload) == "function" then P.onReload(function(mod) pcall(apply, mod or P) end, "national_dex_gen3_wild") end
  return apply(P)
end

function G.install(opts)
  pcall(installStats, state.core)
  if G.balls then
    local ok, err = pcall(G.balls.install)
    if not ok and state.log then state.log:warn("the new Balls' pictures: %s", tostring(err)) end
  end
  if G.charms then G.charms.install() end
  pcall(installPickup)
  local okW, n = pcall(installWild, opts)
  if not okW and state.log then state.log:warn("wild held items: %s", tostring(n)) end
  G.wild = okW and n or 0
  if not state.listening and state.mod and state.mod.events then
    state.listening = true
    state.mod.events:on("save.loaded", function() pcall(G.refreshAll) end)
  end
  return true
end

-- the Bag icons: assets/items/training.png, 16 cells of 24 x 24 a row
function G.icons()
  if state.iconSet then return state.iconSet end
  local out = {}
  state.iconSet = out
  if not (state.mod and love and love.image and love.graphics) then return out end
  local ok, sheet = pcall(love.image.newImageData, state.mod.path .. "/assets/items/training.png")
  if not (ok and sheet) then
    if state.log then state.log:warn("could not load assets/items/training.png: %s", tostring(sheet)) end
    return out
  end
  for _, it in ipairs(G.items) do
    local okI, img = pcall(function()
      local d = love.image.newImageData(24, 24)
      d:paste(sheet, 0, 0, (it.icon % 16) * 24, math.floor(it.icon / 16) * 24, 24, 24)
      local im = love.graphics.newImage(d)
      im:setFilter("nearest", "nearest")
      return im
    end)
    if okI then out[it.index] = img end
  end
  return out
end

G._state = state
return G
