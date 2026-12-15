-- The Move Updates option (`move_updates`, off by default, every game): the original moves with
-- today's power, accuracy and PP (data/move_updates.lua, tools/build_move_updates.py): Tackle 40 and
-- 100%, Leech Life 80, Surf 90, Recover 5 PP. Their types, effects and chances stay the game's, and
-- so do the species' stats.
--
-- The game's own move rows are written in place while the option is on and put back when it is off.
-- Left alone: a row with no fixed number (power 0 or 1, accuracy 0: a status move, Magnitude, a move
-- that can't miss) and, on Red to Yellow, the binding moves, which hold the foe still for every hit
-- there (Fire Spin at 35 would never let go).
--
-- Link battles keep the game's numbers, as the option isn't part of what two games agree on: the
-- rows are the game's own while one runs, and whenever a link fingerprint or Gen 3's host rules
-- block is made from them.
--
-- The originals are kept on an engine module (`Fingerprint.__ndxMoveUpdates`, weak by row), so a
-- second load of the mod in one run still knows them.
local Updates = {}

local FIELDS = { "power", "accuracy", "pp" }

-- opts: { data = data/move_updates.lua, require, log, generation, enabled() -> bool,
--         tables() -> list of { [number] = row } to write }
-- Returns { apply, on() -> bool, changed() -> rows changed, suspended(fn, ...) -> fn's results }
function Updates.install(opts)
  local require, data = opts.require, opts.data or {}
  local okF, Fingerprint = pcall(require, "src.link.Fingerprint")
  local home = okF and type(Fingerprint) == "table" and Fingerprint or {}
  local hub = rawget(home, "__ndxMoveUpdates")
  local fresh = hub == nil
  if fresh then
    hub = { was = setmetatable({}, { __mode = "k" }) }
    rawset(home, "__ndxMoveUpdates", hub)
  end
  local was = hub.was                    -- row -> its own { power, accuracy, pp, accuracyRaw }
  local held, linked, count = 0, false, 0

  local function write(row, n)
    local want = data[n]
    if not want then return false end
    local own = was[row]
    if not own then
      own = { power = row.power, accuracy = row.accuracy, pp = row.pp, accuracyRaw = row.accuracyRaw }
    end
    local bind = opts.generation == 1 and row.effect == "TRAPPING_EFFECT"
    local changed = false
    for i, field in ipairs(FIELDS) do
      local now, mine = want[i], tonumber(own[field]) or 0
      local fixed = (field == "power" and mine > 1) or (field ~= "power" and mine > 0)
      if now and fixed and now ~= mine and not (bind and field ~= "pp") then
        row[field] = now
        -- (Gold rolls against the byte, not the percent)
        if field == "accuracy" and own.accuracyRaw then row.accuracyRaw = math.floor(now * 255 / 100) end
        changed = true
      end
    end
    if changed then was[row] = own end
    return changed
  end
  local function restore(row)
    local own = was[row]
    if not own then return end
    for _, field in ipairs(FIELDS) do row[field] = own[field] end
    if own.accuracyRaw then row.accuracyRaw = own.accuracyRaw end
  end

  local function apply()
    local on = opts.enabled() and held == 0 and not linked
    count = 0
    local ok, tables = pcall(opts.tables)
    for _, rows in ipairs(ok and tables or {}) do
      for n in pairs(data) do
        local row = rows[n]
        if type(row) == "table" then
          if on then
            if write(row, n) then count = count + 1 end
          else
            restore(row)
          end
        end
      end
    end
    return count
  end

  local function suspended(fn, ...)
    held = held + 1
    if held == 1 then apply() end
    local r = { pcall(fn, ...) }
    held = held - 1
    if held == 0 then apply() end
    if not r[1] then error(r[2], 0) end
    return (unpack or table.unpack)(r, 2)
  end

  -- a battle's link state: the rows before its first move, and back after it
  local function setLinked(yes)
    if linked == yes then return end
    linked = yes
    apply()
  end

  local state = { apply = apply, suspended = suspended, setLinked = setLinked,
    on = function() return opts.enabled() and held == 0 and not linked end,
    changed = function() return count end }
  hub.state = state
  if fresh then
    -- (process-wide: the copy loaded last answers)
    local function around(holder, name)
      local fn = type(holder) == "table" and rawget(holder, name)
      if type(fn) ~= "function" then return end
      holder[name] = function(...)
        local s = hub.state
        if not (s and s.on()) then return fn(...) end
        return s.suspended(fn, ...)
      end
    end
    if okF then
      around(Fingerprint, "compute")
      around(Fingerprint, "records")
    end
    local okH, HostRules = pcall(require, "src.core.game3.link.host_rules")
    if okH then around(HostRules, "block") end
  end
  apply()
  if opts.log and count > 0 then opts.log:info("move updates: on (%d rows at today's numbers)", count) end
  return state
end

function Updates.isLink(battle)
  if type(battle) ~= "table" then return false end
  return (battle.kind == "link" or battle.linkBattle or battle.link
    or (type(battle.kinds) == "table" and battle.kinds.recordedLink)) and true or false
end

-- the events every game sends: the option, and a link battle starting and ending
function Updates.listen(mod, state, reread)
  mod.events:on("mod.options_changed", function(ev)
    if type(ev) == "table" and ev.mod == mod.id and ev.key == "move_updates" then
      reread()
      state.apply()
    end
  end)
  mod.events:on("battle.started", function(ev) state.setLinked(Updates.isLink(ev and ev.battle)) end, 1000)
  mod.events:on("battle.ended", function() state.setLinked(false) end)
end

return Updates
