-- Three settings on the DS games: Move Updates (option move_updates), National Dex (unlock_national) and the WOOBLEDEX
-- row in the game's own OPTIONS (src/options_row.lua is the other games').
local Settings = {}

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("the engine has no " .. name, 0) end
  module[name] = build(original)
end

-- ------- Move Updates
-- The moves' records are read with today's power, accuracy and PP, wherever the game reads them. What src/move_updates.lua
-- leaves alone stays here too: a record with no fixed number (power 0 or 1, no accuracy, one that can't miss).
-- today: data/move_updates.lua (#1-354), api: data/gen12/api/moves.lua for the later ones.
function Settings.numbers(today, api, last)
  local out = {}
  for n, row in pairs(today) do out[n] = row end
  for _, row in ipairs(api) do
    if row.n > 354 and row.n <= last then
      out[row.n] = { (row.power or 0) > 1 and row.power or false, (row.accuracy or 0) > 0 and row.accuracy or false, row.pp or false }
    end
  end
  return out
end

-- opts: cart, path (the moves' archive), at = { power, accuracy, pp } (their bytes), rows (Settings.numbers), enabled(),
-- refresh(n) (forgets what the game keeps of move n), duel (the engine's Duel module), events.
-- Returns { apply, changed() }.
function Settings.moves(opts)
  local cart, at, rows = opts.cart, opts.at, opts.rows
  local own, linked, on = cart.member, false, false
  local cache, count = {}, 0
  local function today(n, body)
    local kept = cache[n]
    if kept and kept.from == body then return kept.to end
    local to = body
    for i, value in ipairs(rows[n]) do
      local mine = body:byte(at[i])
      if value and mine > (i == 1 and 1 or 0) and mine <= (i == 2 and 100 or 255) and value ~= mine then
        to = to:sub(1, at[i] - 1) .. string.char(value) .. to:sub(at[i] + 1)
      end
    end
    cache[n] = { from = body, to = to }
    return to
  end
  local function member(self, path, n, ...)
    local body = own(self, path, n, ...)
    if on and path == opts.path and rows[n] and type(body) == "string" then return today(n, body) end
    return body
  end
  local U = {}
  function U.apply()
    local now = opts.enabled() and not linked
    if now == on then return end
    on, count = now, 0
    for n in pairs(rows) do
      local body = own(cart, opts.path, n)
      if body and today(n, body) ~= body then
        count = count + (on and 1 or 0)
        opts.refresh(n)
      end
    end
  end
  function U.changed() return count end
  local raw = rawget(cart, "member")
  rawset(cart, "member", member)
  -- another player's game doesn't know of the option
  local hub = opts.duel.__ndxUpdates
  if not hub then
    hub = {}
    opts.duel.__ndxUpdates = hub
    for _, name in ipairs({ "entry", "record", "rival" }) do
      if opts.duel[name] then
        wrap(opts.duel, name, function(original)
          return function(...)
            if not hub.link or hub.busy then return original(...) end
            hub.busy = true
            hub.link(true)
            local ok, a, b = pcall(original, ...)
            hub.busy = nil
            hub.link(false)
            if not ok then error(a, 0) end
            return a, b
          end
        end)
      end
    end
    for _, name in ipairs({ "make", "options" }) do
      if opts.duel[name] then
        wrap(opts.duel, name, function(original)
          return function(...)
            if hub.link then hub.link(true) end
            return original(...)
          end
        end)
      end
    end
  end
  local function link(yes) linked = yes; U.apply() end
  hub.link = link
  opts.events:on("battle.ended", function() link(false) end)
  opts.events:on("session.ending", function()
    if hub.link == link then hub.link, hub.busy = nil, nil end
    if rawget(cart, "member") == member then rawset(cart, "member", raw) end
  end)
  U.apply()
  return U
end

-- ------- National Dex
-- The player's record answers for a National Pokedex it hasn't got yet. Nothing is written, so the save stays as it is,
-- and the story's own question (held(): its script command) gets the true answer.
-- opts: game, enabled(), script = { table, key } (the command's row or function), events.
function Settings.national(opts)
  local N, held = {}, false
  local answers = { __index = function(_, key)
    if key == "nationalDex" and not held and opts.enabled() then return true end
  end }
  function N.tick()
    local p = opts.game.player
    if type(p) ~= "table" or getmetatable(p) then return end
    if rawget(p, "nationalDex") == false then p.nationalDex = nil end
    setmetatable(p, answers)
  end
  local place, key = opts.script[1], opts.script[2]
  local original = place[key]
  local function quiet(...)
    held = true
    local ok, a = pcall(original, ...)
    held = false
    if not ok then error(a, 0) end
    return a
  end
  place[key] = quiet
  for _, name in ipairs({ "save.loaded", "map.entered" }) do opts.events:on(name, N.tick) end
  opts.events:on("session.ending", function()
    if place[key] == quiet then place[key] = original end
    local p = opts.game.player
    if type(p) == "table" and getmetatable(p) == answers then setmetatable(p, nil) end
  end)
  N.tick()
  return N
end

-- ------- the WOOBLEDEX row
-- Opens the page OPTIONS > MODS > WoobleDex opens, from the top level.
-- opts: require, id (this mod's), label, count, events.
function Settings.row(opts)
  local Screens, Pages = opts.require("src.mods.DSScreens"), opts.require("src.core.ds.ModSettings")
  local hub = Screens.__ndxRow
  if not hub then
    hub = {}
    Screens.__ndxRow = hub
    wrap(Screens, "optionRows", function(original)
      return function(game, rows)
        local out = original(game, rows)
        local on = hub.on
        if not on then return out end
        local list = {}
        for _, row in ipairs(out) do
          list[#list + 1] = row
          if row.id == "mods" then
            list[#list + 1] = { id = on.id .. ":options", label = on.label,
              value = function() return on.count .. " OPTIONS" end,
              activate = function(host)
                -- the page of mods, asked for its rows and not shown
                local page
                local all = Pages.row(game)
                if not all then return end
                all.activate(setmetatable({ stack = { push = function(_, p) page = p end } }, { __index = host }))
                for _, mod in ipairs(page and (page.view or page.rows) or {}) do
                  if mod.id == "mod:" .. on.id then return mod.activate(host) end
                end
              end }
          end
        end
        return list
      end
    end)
  end
  hub.on = opts
  opts.events:on("session.ending", function() if hub.on == opts then hub.on = nil end end)
end

return Settings
