-- The Charms (data/training.lua, kind "charm"): given for the Pokedex, never sold, and at work for
-- as long as the player owns them. On every game:
--
--   EXP_CHARM       150 species caught   x1.5 Exp. Points from battles
--   CATCHING_CHARM  300                  x1.2 on every Ball's catch rate
--   OVAL_CHARM      500                  Eggs found more often at the Day Care
--   SHINY_CHARM     1025                 three tries at a shiny in place of one, wild and from Eggs
--
-- A Charm is handed over with a line at the player's next step in the open once the Pokedex is full
-- enough (a save from before this gets the ones it has earned). The Pokedex is counted only after
-- something may have changed it. Nothing is saved but the item itself.
--
--   C = Charms.new(opts)   opts: { mod, generation, require, items = data/training.lua's rows,
--                          reader = fn -> { caught = fn(national) } | nil,
--                          state = fn -> Gen 3: the session; Red to Crystal: the game, log }
--   C.hooks()   while mods load: Exp. and Eggs     C.install()   on game.ready: catching, shinies
--   C.has(id)   C.count()   C.tell() -> the Charm handed over now, or nil
--
-- The same hand-over serves other key items earned along the way (src/gimmicks/: the Mega Ring, the
-- Z-Ring and the Tera Orb by Gym Badges): opts.rows = the rows themselves, each with `badges` (the
-- Gym Badges it needs; opts.badges = fn -> the player's count) or `species`; opts.allowed(row) ->
-- false holds one back (its option off); then C.watch() in place of C.hooks(). opts.itemIndex =
-- fn(id) -> the item's index in the running game (Gen 3), else each row's own `index`.
local Charms = {}

Charms.NATIONAL = 1025
Charms.TRIES = 2                -- the Shiny Charm's extra tries
Charms.CATCH, Charms.EXP = 1.2, 1.5

-- Eggs: the pair's compatibility one step up (the engines' own values; 0 and 255 refuse a pair)
function Charms.oval(value, generation)
  value = tonumber(value)
  if not value or value <= 0 or value >= 255 then return value end
  if generation == 3 then return value < 70 and 128 or 254 end
  if value < 110 then return 128 end
  if value < 170 then return 177 end
  return 254
end
-- Red's Day Care Lady's, in percent
function Charms.ovalPercent(p)
  if p <= 0 then return p end
  return p <= 20 and 40 or p <= 50 and 80 or 88
end

-- DVs a shiny has (Gold's rule)
local SHINY_ATTACK = { 2, 3, 6, 7, 10, 11, 14, 15 }
function Charms.shinyDvs(dvs, random)
  dvs.attack = SHINY_ATTACK[random(8)]
  dvs.defense, dvs.speed, dvs.special = 10, 10, 10
  dvs.hp = (dvs.attack % 2) * 8
  return dvs
end

-- A personality with the same low half (so the same gender and ability) that is shiny for this
-- trainer, with the same nature when one of the eight has it
function Charms.shinyPersonality(p, tid, sid, bxor, random)
  local low = p % 65536
  local base = bxor(bxor(tid % 65536, sid % 65536), low)
  local from = random(8) - 1
  local first
  for i = 0, 7 do
    local q = bxor(base, (from + i) % 8) * 65536 + low
    first = first or q
    if q % 25 == p % 25 then return q end
  end
  return first
end

function Charms.new(opts)
  local C = { rows = {} }
  local mod, require, gen, log = opts.mod, opts.require, opts.generation, opts.log
  if opts.rows then
    for _, it in ipairs(opts.rows) do C.rows[#C.rows + 1] = it end
  else
    for _, it in ipairs(opts.items or {}) do if it.kind == "charm" then C.rows[#C.rows + 1] = it end end
  end
  local byId = {}
  for _, it in ipairs(C.rows) do byId[it.id] = it end
  local function req(name)
    local ok, m = pcall(require, name)
    return ok and type(m) == "table" and m or nil
  end
  local function state() local ok, s = pcall(opts.state); return ok and type(s) == "table" and s or nil end
  local function random(n) return love and love.math and love.math.random(n) or math.random(n) end
  -- Gen 3: an item's index in the running game (opts.itemIndex = fn(id) -> the registry's, so
  -- another mod's item of the same id if it kept the slot), else the row's
  local function indexOf(it)
    local ok, n = pcall(function() return opts.itemIndex and opts.itemIndex(it.id) end)
    return ok and tonumber(n) or it.index
  end

  -- in the Bag, or put away in the PC
  function C.has(id)
    local it, s = byId[id], state()
    if not (it and s) then return false end
    if gen == 3 then
      local Bag = req("src.core.game3.bag")
      local index = indexOf(it)
      local ok, yes = pcall(function() return Bag and s.bag and Bag.has(s.bag, index, 1) end)
      if ok and yes then return true end
      local stored = type(s.storage) == "table" and s.storage.items
      for _, row in pairs(type(stored) == "table" and stored or {}) do
        if type(row) == "table" and tonumber(row.id or row.item or row.itemId) == index then return true end
      end
      return false
    end
    local save = s.save
    if type(save) ~= "table" then return false end
    for _, store in ipairs({ save.inventory or {}, save.pcItems or {} }) do
      local n = type(store) == "table" and store[id]
      if n == true or (tonumber(n) or 0) > 0 then return true end
    end
    return false
  end

  function C.count()
    local ok, r = pcall(opts.reader)
    if not (ok and type(r) == "table" and r.caught) then return nil end
    local n = 0
    for dex = 1, Charms.NATIONAL do
      local okC, yes = pcall(r.caught, dex)
      if okC and yes then n = n + 1 end
    end
    return n
  end

  -- ---------------------------------------------------------------- handing one over
  local dirty = true
  function C.markDirty() dirty = true end
  local function give(it, s)
    if gen == 3 then
      local Bag = req("src.core.game3.bag")
      local ok, added = pcall(function() return Bag and s.bag and Bag.add(s.bag, indexOf(it), 1) end)
      return ok and added == true
    end
    local Bag = req("src.inventory.Bag")
    local ok, added = pcall(function() return Bag and Bag.add(s.save, it.id, 1, s.data) end)
    return ok and added == true
  end
  -- the overworld with nothing on it
  local function open(s)
    if gen == 3 then
      local Battle, Hud = req("src.core.game3.battle"), req("src.ui.game3.hud")
      local Field, Message = req("src.core.game3.field"), req("src.ui.game3.message")
      if Battle and Battle.isActive and Battle.isActive() then return false end
      if Hud and Hud.isMenuOpen and Hud.isMenuOpen() then return false end
      if Field and Field.locked then return false end
      return Message ~= nil and not (Message.isOpen and Message.isOpen())
    end
    local stack = s.stack
    if not (stack and stack.top) then return false end
    local top = stack:top()
    if gen == 1 then return s.overworld ~= nil and top == s.overworld end
    return top == nil and s.phase == "play" and type(s.world) == "table"
  end
  local function say(s, text)
    if gen == 3 then
      local Message = req("src.ui.game3.message")
      local Audio, Ids = req("src.core.game3.audio"), req("src.core.game3.se_ids")
      if Audio and Audio.playSe and Ids and Ids.SE_SUCCESS then pcall(Audio.playSe, Ids.SE_SUCCESS) end
      return pcall(Message.show, text, { session = s, done = function() Message.close() end })
    elseif gen == 2 then
      return pcall(s.world.showText, s.world, text)
    end
    local TextBox = req("src.render.TextBox")
    return pcall(function() s.stack:push(TextBox.new(s, text)) end)
  end
  function C.line(it)
    local name = gen == 3 and it.name or it.gen2Name or it.name
    if it.badges then
      return ("You have earned\n%d Gym BADGES!\fYou received the\n%s!"):format(it.badges, name)
    end
    return ("You have caught\n%d species!\fYou received the\n%s!"):format(it.species, name)
  end

  function C.tell()
    if not dirty then return nil end
    local s = state()
    if not s then return nil end
    local okO, clear = pcall(open, s)
    if not (okO and clear) then return nil end
    local n, b
    for _, it in ipairs(C.rows) do
      local okA, allowed = true, true
      if opts.allowed then okA, allowed = pcall(opts.allowed, it) end
      if okA and allowed ~= false and not C.has(it.id) then
        local have, need
        if it.badges then
          if b == nil then
            local okB, count = pcall(opts.badges or function() return nil end)
            b = okB and tonumber(count) or false
          end
          have, need = b or nil, it.badges
        else
          n = n or C.count()
          have, need = n, it.species
        end
        if not have then return nil end
        if have >= need and give(it, s) then
          say(s, C.line(it))
          return it                     -- (the next one at the next step)
        end
      end
    end
    dirty = false
    return nil
  end

  -- the hand-over alone: something that may have changed the count, then the player's next step
  function C.watch()
    if not mod.events then return end
    for _, name in ipairs({ "save.loaded", "pokemon.caught", "pokemon.evolved", "pokemon.received",
        "trade.completed", "egg.hatched", "map.entered", "battle.ended", "mod.options_changed" }) do
      mod.events:on(name, function() dirty = true end)
    end
    mod.events:on("world.stepped", function() if dirty then pcall(C.tell) end end)
  end

  -- ---------------------------------------------------------------- Exp. and Eggs
  function C.hooks()
    if mod.hooks and mod.hooks.wrap then
      mod.hooks:wrap("exp.gain", function(nextFn, ctx, ...)
        local amount = nextFn(ctx, ...)
        if type(amount) == "number" and C.has("EXP_CHARM") then return math.floor(amount * Charms.EXP) end
        return amount
      end)
      if gen ~= 1 then
        mod.hooks:wrap("breeding.compatibility", function(nextFn, ctx, ...)
          local value = nextFn(ctx, ...)
          if C.has("OVAL_CHARM") then return Charms.oval(value, gen) end
          return value
        end)
      end
    end
    if mod.events then
      for _, name in ipairs({ "save.loaded", "pokemon.caught", "pokemon.evolved", "pokemon.received",
          "trade.completed", "egg.hatched", "map.entered" }) do
        mod.events:on(name, function() dirty = true end)
      end
      mod.events:on("world.stepped", function() if dirty then pcall(C.tell) end end)
    end
  end

  -- ---------------------------------------------------------------- catching and shinies
  -- one wrap a run on each shared engine module; it asks the copy installed last
  local function hubOn(module, key, wrap)
    if type(module) ~= "table" then return nil end
    local hub = rawget(module, key)
    if not hub then
      hub = {}
      rawset(module, key, hub)
      wrap(hub)
    end
    hub.has = C.has
    return hub
  end
  local function luck()
    for _ = 1, Charms.TRIES do if random(8192) == 1 then return true end end
    return false
  end
  C.luck = luck
  function C.shinyTries() return C.has("SHINY_CHARM") and Charms.TRIES or 0 end

  local function installRed()
    hubOn(req("src.battle.BattleState"), "__ndxCharms", function(hub)
      local BS = req("src.battle.BattleState")
      for _, name in ipairs({ "catchAttempt", "catchChance" }) do
        local base = BS[name]
        if type(base) == "function" then
          BS[name] = function(self, ball, rateOverride, ...)
            if hub.has("CATCHING_CHARM") then
              local rate = tonumber(rateOverride or (self.enemy and self.enemy.def and self.enemy.def.catchRate))
              if rate then rateOverride = math.min(255, math.floor(rate * Charms.CATCH)) end
            end
            return base(self, ball, rateOverride, ...)
          end
        end
      end
    end)
    local hub = hubOn(req("src.pokemon.Stats"), "__ndxCharms", function(hub)
      local Stats = req("src.pokemon.Stats")
      local base = Stats.randomDVs
      Stats.randomDVs = function(...)
        local dvs = base(...)
        if hub.has("SHINY_CHARM") and hub.luck() then return Charms.shinyDvs(dvs, hub.random) end
        return dvs
      end
    end)
    if hub then hub.luck, hub.random = function() return C.luck() end, random end
  end

  local function installGold()
    hubOn(req("src.ui.gen2.BattleState"), "__ndxCharms", function(hub)
      local BS = req("src.ui.gen2.BattleState")
      local base = BS.catchOptions
      if type(base) ~= "function" then return end
      BS.catchOptions = function(...)
        local o = base(...)
        if type(o) == "table" and tonumber(o.catchRate) and hub.has("CATCHING_CHARM") then
          o.catchRate = math.min(255, math.floor(o.catchRate * Charms.CATCH))
        end
        return o
      end
    end)
    local Mon = req("src.battle.gen2.Mon")
    local hub = hubOn(Mon, "__ndxCharms", function(hub)
      local base = Mon.randomDVs
      Mon.randomDVs = function(...)
        local dvs = base(...)
        if hub.has("SHINY_CHARM") and hub.luck() then return Charms.shinyDvs(dvs, hub.random) end
        return dvs
      end
      -- (an Egg rolls DVs of its own, and takes some from a parent)
      local Breeding = req("src.core.gen2.Breeding")
      if Breeding and type(Breeding.makeEgg) == "function" then
        local make = Breeding.makeEgg
        Breeding.makeEgg = function(data, ...)
          local egg = make(data, ...)
          if type(egg) == "table" and type(egg.dvs) == "table" and hub.has("SHINY_CHARM") and hub.luck() then
            Charms.shinyDvs(egg.dvs, hub.random)
            egg.shiny = true
            local hp = egg.hp
            pcall(Mon.refreshStats, egg, data)
            egg.hp = hp
          end
          return egg
        end
      end
    end)
    if hub then hub.luck, hub.random = function() return C.luck() end, random end
  end

  local UNOWN = 201
  local function reroll(p, session)
    local bitlib = req("bit") or rawget(_G, "bit")
    local Pokemon = req("src.core.game3.pokemon")
    local tid = tonumber(session.trainerId or session.id or session.playerId)
    if not (bitlib and Pokemon and tid) then return nil end
    local okS, sid = pcall(Pokemon.playerSecretId, session)
    local function bxor(a, b) return bitlib.bxor(a, b) % 65536 end
    return Charms.shinyPersonality(p, tid, okS and tonumber(sid) or 0, bxor, random)
  end
  C.reroll = reroll

  local function installGen3()
    local Catching = req("src.core.game3.battle.catching")
    hubOn(Catching, "__ndxCharms", function(hub)
      local base = Catching.ballMultiplier
      if type(base) ~= "function" then return end
      Catching.ballMultiplier = function(...)
        local m = base(...)
        if type(m) == "number" and m < 255 and hub.has("CATCHING_CHARM") then
          return math.min(254, m * Charms.CATCH)
        end
        return m
      end
    end)
    local Battle = req("src.core.game3.battle")
    local hub = hubOn(Battle, "__ndxCharms", function(hub)
      local start = Battle.start
      if type(start) ~= "function" then return end
      Battle.start = function(o, ...)
        if type(o) == "table" and hub.wild then pcall(hub.wild, o) end
        return start(o, ...)
      end
    end)
    if hub then
      -- a wild Pokemon of the usual kind: no roamer, nothing with a trainer or stats of its own
      hub.wild = function(o)
        local foe = o.foe
        if not (o.wild and type(foe) == "table") or o.link or foe.link or foe.roamer or foe.otId ~= nil
            or foe.hp ~= nil or foe.maxHp ~= nil or foe.isShiny ~= nil or foe.ghost
            or foe.shinyRolled then return end      -- (a mod that made the Charm's tries itself: exports.shinyTries)
        local species = tonumber(foe.species or foe.id)
        if not species or species == UNOWN or not C.has("SHINY_CHARM") or not C.luck() then return end
        local s = type(o.session) == "table" and o.session or state()
        local p = tonumber(foe.personality)
        if not p then
          local Rng = req("src.core.game3.rng")
          p = Rng and Rng.Random32()
        end
        local q = p and s and reroll(p, s)
        if not q then return end
        local copy = {}
        for k, v in pairs(foe) do copy[k] = v end
        copy.personality, copy.nature = q, nil
        o.foe = copy
      end
    end
    local Breeding = req("src.core.game3.breeding")
    local eggs = hubOn(Breeding, "__ndxCharms", function(hub2)
      local make = Breeding.setInitialEggData
      if type(make) ~= "function" then return end
      Breeding.setInitialEggData = function(session, ...)
        local egg = make(session, ...)
        if type(egg) == "table" and hub2.egg then pcall(hub2.egg, egg, session) end
        return egg
      end
    end)
    if eggs then
      eggs.egg = function(egg, session)
        if not (C.has("SHINY_CHARM") and C.luck()) then return end
        local Pokemon = req("src.core.game3.pokemon")
        local p = tonumber(egg.personality)
        local q = p and reroll(p, type(session) == "table" and session or state())
        if not q then return end
        egg.personality, egg.nature = q, Pokemon.natureId(q)
        Pokemon.applyStats(egg)
      end
    end
  end

  function C.install()
    dirty = true
    local ok, err = pcall(gen == 3 and installGen3 or gen == 2 and installGold or installRed)
    if not ok and log then log:warn("the Charms: %s", tostring(err)) end
    return ok
  end
  return C
end

return Charms
