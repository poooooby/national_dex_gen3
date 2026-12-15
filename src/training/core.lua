-- What the training items do to a Pokemon (data/training.lua): Mints, Bottle Caps, the Ability
-- Capsule and the feathers. Engine-free; each game hands over a host (src/training/gen3.lua,
-- src/training/gen12.lua).
--
-- As in the newer games nothing the Pokemon was born with changes: its nature, its IVs or DVs
-- (so its shininess, gender, Hidden Power and what it breeds) stay as they are. What an item did
-- is a mark in the mod's own bag on the Pokemon, saved with it, and the game's stat sums read it:
--
--   mon.extra.national_dex_gen3 = {
--     mint = 0-24          the nature its stats grow by (its own stays its nature)
--     trained = { hp = true, attack = true ... }   stats worked out with a perfect IV / DV
--     abilitySlot = 0 | 1  Red to Crystal only: which of its species' two abilities it has
--                          (a Gen 3 Pokemon has `abilityNum` for it)
--   }
--
--   T = Core.new(host)
--   T.use(mon, item, stat) -> done, line, choose    `choose`: the Bottle Cap needs a stat picked
--                                                   first (T.choices), then call again with it
--   T.usable(mon, item)    -> would it do anything (nothing changes)
--   T.mint(mon) / T.trained(mon)                    the marks, for the stat sums
--
-- host: { stats = { "hp", ... } the game's own, in order; names = { hp = "HP", ... };
--   level(mon), name(mon), nature(mon) its own nature's number, perfect(mon, stat) its IV / DV is
--   the best already, refresh(mon) the stats worked out again (HP moved by the difference),
--   switchAbility(mon, dry) -> the new ability's name or nil, feather(mon, stat, dry) -> done }

local Core = {}

Core.KEY = "national_dex_gen3"
Core.MIN_LEVEL = 50             -- Bottle Caps, as in Scarlet / Violet
Core.FEATHER_EVS = 4            -- one feather: 4 EVs, a point of the stat at Lv. 100
Core.NO_EFFECT = "It won't have any effect."
Core.NATURES = { [0] = "HARDY", "LONELY", "BRAVE", "ADAMANT", "NAUGHTY", "BOLD", "DOCILE", "RELAXED",
  "IMPISH", "LAX", "TIMID", "HASTY", "SERIOUS", "JOLLY", "NAIVE", "MODEST", "MILD", "QUIET",
  "BASHFUL", "RASH", "CALM", "GENTLE", "SASSY", "CAREFUL", "QUIRKY" }

function Core.bag(mon, create)
  if type(mon) ~= "table" then return nil end
  local extra = mon.extra
  if type(extra) ~= "table" then
    if not create then return nil end
    extra = {}
    mon.extra = extra
  end
  local b = extra[Core.KEY]
  if type(b) ~= "table" and create then
    b = {}
    extra[Core.KEY] = b
  end
  return type(b) == "table" and b or nil
end

function Core.mint(mon)
  local b = Core.bag(mon)
  local n = b and tonumber(b.mint)
  return n and n >= 0 and n < 25 and math.floor(n) or nil
end
function Core.trained(mon)
  local b = Core.bag(mon)
  local t = b and b.trained
  return type(t) == "table" and next(t) ~= nil and t or nil
end
-- anything for the stat sums?
function Core.marked(mon) return Core.mint(mon) ~= nil or Core.trained(mon) ~= nil end

-- a nature raises and lowers the same stats: the five neutral ones are one
local function effect(n)
  local up, down = math.floor(n / 5), n % 5
  return up == down and -1 or n
end

function Core.new(host)
  local T = { host = host }

  local function live(mon) return type(mon) == "table" and not (mon.isEgg or mon.egg) end
  local function trainable(mon, stat)
    local t = Core.trained(mon)
    return not (t and t[stat]) and not host.perfect(mon, stat)
  end

  -- the stats a Bottle Cap can be used on now
  function T.choices(mon)
    local out = {}
    for _, stat in ipairs(host.stats) do
      out[#out + 1] = { stat = stat, label = host.names[stat], done = not trainable(mon, stat) }
    end
    return out
  end

  local function capTakes(mon)
    if (tonumber(host.level(mon)) or 0) < Core.MIN_LEVEL then return false, "level" end
    for _, stat in ipairs(host.stats) do if trainable(mon, stat) then return true end end
    return false
  end

  function T.usable(mon, item)
    if not live(mon) then return false end
    if item.kind == "mint" then
      local now = Core.mint(mon) or host.nature(mon)
      return now ~= nil and effect(now) ~= effect(item.nature)
    elseif item.kind == "cap" or item.kind == "goldCap" then
      return (capTakes(mon))
    elseif item.kind == "capsule" then
      return host.switchAbility(mon, true) ~= nil
    elseif item.kind == "feather" then
      return host.feather(mon, item.stat, true) == true
    end
    return false
  end

  function T.use(mon, item, stat)
    if not T.usable(mon, item) then
      if live(mon) and (item.kind == "cap" or item.kind == "goldCap") then
        local _, why = capTakes(mon)
        if why == "level" then return false, ("It must be at least\nLv. %d."):format(Core.MIN_LEVEL) end
      end
      return false, Core.NO_EFFECT
    end
    local name = host.name(mon)
    if item.kind == "mint" then
      local own = host.nature(mon)
      -- (its own nature's Mint is no mark at all: its stats grow as they did)
      Core.bag(mon, true).mint = own ~= nil and effect(own) ~= effect(item.nature) and item.nature or nil
      host.refresh(mon)
      return true, ("%s's stats grow\nlike %s %s one's!"):format(name,
        Core.NATURES[item.nature]:find("^[AEIOU]") and "an" or "a", Core.NATURES[item.nature])
    elseif item.kind == "goldCap" then
      local b = Core.bag(mon, true)
      b.trained = type(b.trained) == "table" and b.trained or {}
      for _, s in ipairs(host.stats) do if trainable(mon, s) then b.trained[s] = true end end
      host.refresh(mon)
      return true, ("%s's stats are\nall at their best!"):format(name)
    elseif item.kind == "cap" then
      if not stat then return false, nil, true end
      if not trainable(mon, stat) then return false, Core.NO_EFFECT end
      local b = Core.bag(mon, true)
      b.trained = type(b.trained) == "table" and b.trained or {}
      b.trained[stat] = true
      host.refresh(mon)
      return true, ("%s's %s\nis at its best!"):format(name, host.names[stat])
    elseif item.kind == "capsule" then
      return true, ("%s's ability\nbecame %s!"):format(name, host.switchAbility(mon))
    elseif item.kind == "feather" then
      host.feather(mon, item.stat)
      return true, ("%s's base\n%s rose a bit!"):format(name, host.names[item.stat] or "stat")
    end
    return false, Core.NO_EFFECT
  end

  -- the stat a Bottle Cap picks where no list can be shown (headless): the first it can train
  function T.firstStat(mon)
    for _, s in ipairs(host.stats) do if trainable(mon, s) then return s end end
    return nil
  end

  -- The Bottle Cap's list over the screen (X: src/forms/fx_gen3.lua or fx_gb.lua, whose scene
  -- draws it). onDone(line) once a stat was trained. -> opened
  function T.openChoice(X, mon, item, title, onDone)
    if not (X and X.choose) then return false end
    local options = {}
    for _, c in ipairs(T.choices(mon)) do
      options[#options + 1] = { label = c.label, note = c.done and "At its best already" or "Train it to its best",
        stat = c.stat, done = c.done }
    end
    local ok, opened = pcall(X.choose, { title = title or "Train which stat?", mon = mon, options = options,
      onPick = function(o)
        if not o or o.done then return end
        local done, line = T.use(mon, item, o.stat)
        if done then onDone(line) end
      end })
    return ok and opened == true
  end

  return T
end

return Core
