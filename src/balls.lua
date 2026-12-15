-- The Balls of data/training.lua (kind "ball"): what each one's catching does, on every game.
--
--   HEAL_BALL   as a Poke Ball; the Pokemon caught is healed (HP, status, PP)
--   DUSK_BALL   x3 at night or in a cave
--   QUICK_BALL  x5 on the battle's first turn
--   DREAM_BALL  x4 on a sleeping Pokemon
--   BEAST_BALL  x5 on an Ultra Beast, x0.1 on anything else
-- (Scarlet / Violet's numbers.)
--
--   Balls.rate(id, facts) -> the multiplier. facts: { night, cave, firstTurn, asleep, dex }
--   Balls.gen3(opts)  Balls.red(opts)  Balls.gold(opts)
--     opts: { mod, require, items = data/training.lua's rows, isNight = fn, inCave = fn, log }
local Balls = {}

-- Nihilego to Guzzlord, Poipole to Blacephalon (Necrozma is none)
function Balls.isUltraBeast(dex)
  dex = tonumber(dex) or 0
  return (dex >= 793 and dex <= 799) or (dex >= 803 and dex <= 806)
end

function Balls.rate(id, f)
  if id == "DUSK_BALL" then return (f.night or f.cave) and 3 or 1 end
  if id == "QUICK_BALL" then return f.firstTurn and 5 or 1 end
  if id == "DREAM_BALL" then return f.asleep and 4 or 1 end
  if id == "BEAST_BALL" then return Balls.isUltraBeast(f.dex) and 5 or 0.1 end
  return 1
end

local function ask(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn, ...)
  return ok and v and true or false
end

local function ballRows(opts)
  local out = {}
  for _, it in ipairs(opts.items or {}) do if it.kind == "ball" then out[#out + 1] = it end end
  return out
end

local function register(opts, record)
  local balls = opts.mod.content and opts.mod.content.balls
  local n = 0
  for _, it in ipairs(ballRows(opts)) do
    local ok, err = pcall(function() balls:register(it.id, record(it)) end)
    if ok then n = n + 1 elseif opts.log then opts.log:warn("%s cannot catch: %s", it.id, tostring(err)) end
  end
  return n
end

-- ------------------------------------------------------------------ FireRed to Emerald
-- The engine's own multiplier table knows a mod's Ball as one fixed number: the conditions come
-- in through Catching.ballMultiplier (the bonus x 10).
--
-- The picture: a Pokemon keeps its Ball's item number, and BallOpen.ballIdForItem turns it into
-- the cart's picture 0-11 (anything else is a Poke Ball: what a save shows without this mod).
-- Ours answer CUSTOM + their column in assets/items/balls.png, which Ui.ballQuad is taught. The
-- burst it opens with has tables for 0-11 only, so BallOpen.start / startParticles are handed the
-- cart Ball whose burst it borrows.
Balls.CUSTOM = 100

function Balls.gen3(opts)
  local require, mod, log = opts.require, opts.mod, opts.log
  local byIndex, byColumn = {}, {}
  for _, it in ipairs(ballRows(opts)) do byIndex[it.index], byColumn[it.ball] = it, it end
  local out = { registered = register(opts, function() return { multiplier = 10 } end) }

  local function facts(foe, st, session)
    local Pokemon = require("src.core.game3.pokemon")
    local mon = foe and foe.mon
    local species = foe and (foe.species or (mon and mon.species))
    local status = tostring(foe and (foe.status or (mon and mon.status)) or ""):upper()
    local okD, dex = pcall(Pokemon.national, species)
    return { night = ask(opts.isNight, session), cave = (st and st.terrain == "cave") or ask(opts.inCave),
      firstTurn = (tonumber(st and st.turn) or 1) <= 1, asleep = status:find("^SL") ~= nil,
      dex = okD and dex or nil }
  end
  out.facts = facts

  function out.install()
    local okC, Catching = pcall(require, "src.core.game3.battle.catching")
    local okI, ItemsData = pcall(require, "src.core.game3.items_data")
    if okC and okI and type(Catching.ballMultiplier) == "function" then
      local hub = rawget(Catching, "__ndxBalls")
      if not hub then
        hub = {}
        rawset(Catching, "__ndxBalls", hub)
        local base = Catching.ballMultiplier
        Catching.ballMultiplier = function(itemId, foe, st, session, ...)
          local x = hub.multiplier and hub.multiplier(itemId, foe, st, session)
          if x then return x end
          return base(itemId, foe, st, session, ...)
        end
      end
      hub.multiplier = function(itemId, foe, st, session)
        local it = byIndex[ItemsData.toNumericId(itemId) or tonumber(itemId) or -1]
        if not it then return nil end
        return math.floor(Balls.rate(it.id, facts(foe, st, session)) * 10 + 0.5)
      end
    elseif log then
      log:warn("the new Balls catch as a Poke Ball does")
    end

    local okB, BallOpen = pcall(require, "src.core.game3.battle.ball_open")
    local okU, Ui = pcall(require, "src.core.game3.battle.ui")
    if not (okB and okU and type(BallOpen.ballIdForItem) == "function" and type(Ui.ballQuad) == "function") then
      return false
    end
    local hub = rawget(BallOpen, "__ndxBalls")
    if not hub then
      hub = {}
      rawset(BallOpen, "__ndxBalls", hub)
      local idFor, quad = BallOpen.ballIdForItem, Ui.ballQuad
      BallOpen.ballIdForItem = function(item, ...)
        local it = hub.byIndex[tonumber(item) or -1]
        -- (no picture to draw, headless or a broken install: a Poke Ball)
        if it and hub.sheet() then return Balls.CUSTOM + it.ball end
        return idFor(item, ...)
      end
      Ui.ballQuad = function(ballId, frame, ...)
        local n = tonumber(ballId) or 0
        if n >= Balls.CUSTOM then
          local img, q = hub.quad(n - Balls.CUSTOM, frame)
          if img then return img, q, n end
          ballId = 0
        end
        return quad(ballId, frame, ...)
      end
      for name, at in pairs({ start = 4, startParticles = 3 }) do
        local base = BallOpen[name]
        if type(base) == "function" then
          BallOpen[name] = function(...)
            local a = { n = select("#", ...), ... }
            local it = hub.byIndex[tonumber(a[at]) or -1]
            if it then a[at] = it.burst end
            return base(unpack(a, 1, math.max(a.n, at)))
          end
        end
      end
    end
    hub.byIndex = byIndex
    local sheet, quads
    hub.sheet = function()
      if sheet ~= nil then return sheet end
      sheet, quads = false, {}
      local ok, img = pcall(function()
        local im = love.graphics.newImage(love.image.newImageData(mod.path .. "/assets/items/balls.png"))
        im:setFilter("nearest", "nearest")
        return im
      end)
      if ok and img then sheet = img
      elseif log then log:warn("could not load assets/items/balls.png: %s", tostring(img)) end
      return sheet
    end
    hub.quad = function(column, frame)
      local img = hub.sheet()
      if not (img and byColumn[column]) then return nil end
      local f = math.max(0, math.min(2, math.floor(tonumber(frame) or 0)))
      local key = column * 3 + f
      if not quads[key] then
        quads[key] = love.graphics.newQuad(column * 16, f * 16, 16, 16, img:getDimensions())
      end
      return img, quads[key]
    end
    return true
  end

  mod.events:on("pokemon.caught", function(ev)
    local it = type(ev) == "table" and byIndex[tonumber(ev.ballId) or -1]
    local mon = it and it.id == "HEAL_BALL" and ev.mon
    if type(mon) ~= "table" then return end
    mon.hp, mon.status, mon.sleepTurns = mon.maxHp or mon.hp, nil, nil
    for i, max in pairs(type(mon.maxPp) == "table" and type(mon.pp) == "table" and mon.maxPp or {}) do mon.pp[i] = max end
  end)
  return out
end

-- ------------------------------------------------------------------ Red, Blue, Yellow
function Balls.red(opts)
  local require, mod = opts.require, opts.mod
  local out = {}
  -- (a thrown Ball is a turn of its own that the battle's turn count leaves out: a turn has been
  -- played once one has ended)
  local played = setmetatable({}, { __mode = "k" })
  mod.events:on("battle.turn_ended", function(ev)
    if type(ev) == "table" and type(ev.battle) == "table" then played[ev.battle] = true end
  end)
  out.registered = register(opts, function(it)
    return { randMax = 255, hpFactor = 12, wobbleFactor = 255, tossAnim = "TOSS_ANIM",
      attempt = function(ctx)
        local mon, def = ctx.targetMon or {}, ctx.targetDef or {}
        local battle = ctx.battle
        local k = Balls.rate(it.id, { night = ask(opts.isNight), cave = ask(opts.inCave),
          firstTurn = not (battle and played[battle]), asleep = mon.status == "SLP", dex = def.baseDex or def.dex })
        local rate = tonumber(ctx.rateOverride or def.catchRate) or 45
        ctx.rateOverride = math.max(1, math.min(255, math.floor(rate * k)))
        return ctx.vanillaAttempt()
      end }
  end)
  -- (what the Bag asks to tell a Ball from any other item)
  local ok, ItemEffects = pcall(require, "src.inventory.ItemEffects")
  if ok and type(ItemEffects) == "table" and type(ItemEffects.BALLS) == "table" then
    for _, it in ipairs(ballRows(opts)) do ItemEffects.BALLS[it.id] = true end
  end
  mod.events:on("pokemon.caught", function(ev)
    local mon = type(ev) == "table" and ev.ball == "HEAL_BALL" and ev.mon
    if type(mon) ~= "table" then return end
    mon.hp, mon.status, mon.sleepTurns = mon.stats and mon.stats.hp or mon.hp, nil, nil
    local moves = ev.battle and ev.battle.data and ev.battle.data.moves
    for _, mv in ipairs(moves and mon.moves or {}) do
      local pp = moves[mv.id] and tonumber(moves[mv.id].pp)
      if pp then mv.pp = pp + (tonumber(mv.ppUps) or 0) * math.floor(pp / 5) end
    end
  end)
  return out
end

-- ------------------------------------------------------------------ Gold, Silver, Crystal
Balls.COLOURS = { HEAL_BALL = "PAL_BATTLE_OB_RED", DUSK_BALL = "PAL_BATTLE_OB_GREEN",
  QUICK_BALL = "PAL_BATTLE_OB_YELLOW", DREAM_BALL = "PAL_BATTLE_OB_RED", BEAST_BALL = "PAL_BATTLE_OB_BLUE" }

function Balls.gold(opts)
  local require, mod = opts.require, opts.mod
  local out = {}
  out.registered = register(opts, function(it)
    return { randMax = 255, specialty = function(rate, o)
      local battle, mon, def = o.battle or {}, o.mon or {}, o.def or {}
      local k = Balls.rate(it.id, { night = ask(opts.isNight), cave = ask(opts.inCave),
        firstTurn = (tonumber(battle.turn) or 0) == 0, asleep = (o.status or mon.status) == "sleep",
        dex = def.baseDex or def.dex })
      return math.max(1, math.min(255, math.floor(rate * k)))
    end }
  end)
  -- the colour it is thrown in (the battle screen loads with the game: on game.ready)
  function out.install()
    local ok, BS = pcall(require, "src.ui.gen2.BattleState")
    if not (ok and type(BS) == "table" and type(BS.ballPalette) == "function") then return false end
    if not rawget(BS, "__ndxBalls") then
      rawset(BS, "__ndxBalls", true)
      local base = BS.ballPalette
      BS.ballPalette = function(self, itemId, ...) return Balls.COLOURS[itemId] or base(self, itemId, ...) end
    end
    return true
  end
  mod.events:on("pokemon.caught", function(ev)
    local mon = type(ev) == "table" and ev.ball == "HEAL_BALL" and ev.mon
    if type(mon) ~= "table" then return end
    mon.hp, mon.status, mon.sleepTurns = mon.maxHp or (mon.stats and mon.stats.hp) or mon.hp, nil, nil
    for _, mv in ipairs(type(mon.moves) == "table" and mon.moves or {}) do mv.pp = mv.maxPp or mv.pp end
  end)
  return out
end

return Balls
