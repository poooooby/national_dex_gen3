-- The Bigger PC option on the DS games: 42 Boxes in HeartGold (its list turns six at a time), 40 in Black.
--
-- The save a game writes stays one of its own 18 or 24 Boxes at every moment, so nothing in it is ever refused or lost
-- with the option off or the mod gone. The other Boxes are in this mod's part of the save (`boxes`) and join the
-- player's own only while the PC is open, when nothing can be saved: `merge` as it opens, `split` as it closes.
-- Once every Box of the game's own is full, the last one in them moves over, so there is always room for a catch or a gift.
local BigPc = {}
local KEY = "boxes"
BigPc.HEARTGOLD, BigPc.BLACK = 42, 40

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- the names, wallpapers and the open Box of those past `own`, from the player to the store (or back)
local function out(p, e, own)
  for field, kept in pairs({ boxNames = "names", boxWallpapers = "papers" }) do
    for box, value in pairs(p[field] or {}) do
      if tonumber(box) > own then
        e[kept] = e[kept] or {}
        e[kept][box], p[field][box] = value, nil
      end
    end
    if p[field] and not next(p[field]) then p[field] = nil end
  end
  if p.activeBox and p.activeBox > own then e.active, p.activeBox = p.activeBox, 1 end
end
local function back(p, e)
  for field, kept in pairs({ boxNames = "names", boxWallpapers = "papers" }) do
    for box, value in pairs(e[kept] or {}) do
      p[field] = p[field] or {}
      p[field][box] = value
    end
    e[kept] = nil
  end
  if e.active then p.activeBox, e.active = e.active, nil end
end

-- What both share. opts: mod, game, enabled(), hub, Storage (its `boxes` is the count), own, all, put(p, e), take(p, e),
-- full(p), last(p, e), each(e, visit), has(e).
local function controller(opts)
  local on, hub, mod = { all = opts.all, own = opts.own }, opts.hub, opts.mod
  local function store(create)
    local e = mod.save:get(KEY)
    if type(e) ~= "table" and create then
      e = {}
      mod.save:set(KEY, e)
    end
    return type(e) == "table" and e or nil
  end
  on.store, on.enabled = store, opts.enabled
  -- (an adventure that was left with its PC open is not this one)
  local function current()
    if hub.merged and hub.merged ~= opts.game.player then hub.merged, opts.Storage.boxes = nil, opts.own end
    return hub.merged
  end
  function on.merge()
    local p = opts.game.player
    if current() or not (p and opts.enabled()) then return false end
    local e = store(true)
    back(p, e)
    opts.put(p, e)
    hub.merged, opts.Storage.boxes = p, opts.all
    return true
  end
  function on.split()
    local p = current()
    if not p then return false end
    hub.merged, opts.Storage.boxes = nil, opts.own
    local e = store(true)
    out(p, e, opts.own)
    opts.take(p, e)
    if next(e) == nil then mod.save:set(KEY, nil) end
    on.room()
    return true
  end
  -- a write while they are together: as if it were closed
  function on.apart(write, ...)
    if not current() then return write(...) end
    on.split()
    local done = { pcall(write, ...) }
    on.merge()
    if not done[1] then error(done[2], 0) end
    return unpack(done, 2, table.maxn(done))
  end
  function on.room()
    local p = opts.game.player
    if current() or not (p and opts.enabled() and opts.full(p)) then return false end
    return opts.last(p, store(true))
  end
  -- every Pokémon that waits there, while the PC is shut
  function on.each(visit)
    local e = store()
    if e and not current() then opts.each(e, visit) end
  end
  for _, name in ipairs({ "save.loaded", "map.entered", "battle.started" }) do mod.events:on(name, on.room) end
  return on, function()
    if hub.on ~= on then return end
    on.split()
    hub.on = nil
  end
end

-- opts: mod, game, require, enabled(). Returns the controller and a function that ends it.
function BigPc.heartgold(opts)
  local require, OWN, ALL = opts.require, 18, BigPc.HEARTGOLD
  local PC, Storage = require("src.core.game4.field.PC"), require("src.core.game4.boxes.Storage")
  local Roster, Species = require("src.core.game4.battle.Roster"), require("src.core.game4.Species")
  local Game4 = require("src.core.Game4")
  local hub = PC.__ndxBoxes
  if not hub then
    hub = {}
    wrap(PC, "new", function(original)
      return function(game, onClose, mode)
        local on = hub.on
        if not (on and on.merge()) then return original(game, onClose, mode) end
        local ok, pc = pcall(original, game, function(...)
          on.split()
          return onClose(...)
        end, mode)
        if ok then return pc end
        on.split()
        error(pc, 0)
      end
    end)
    -- the engine's, for all of them
    wrap(Roster, "boxSlots", function(original)
      return function(p)
        if hub.merged ~= p then return original(p) end
        local slots, most, box = {}, ALL * 30, p.activeBox
        if type(box) ~= "number" or box % 1 ~= 0 or box < 1 or box > ALL then box = 1 end
        for _, record in ipairs(p.box) do
          local at = record.pcSlot
          if type(at) == "number" and at % 1 == 0 and at >= 1 and at <= most and not slots[at] then slots[at] = record
          else record.pcSlot = nil end
        end
        local cursor = (box - 1) * 30 + 1
        for _, record in ipairs(p.box) do
          if not record.pcSlot then
            while slots[cursor] do cursor = cursor % most + 1 end
            record.pcSlot, slots[cursor] = cursor, record
          end
        end
        return slots, box
      end
    end)
    wrap(Storage, "firstEmpty", function(original)
      return function(self)
        if hub.merged ~= self.p then return original(self) end
        for i = 0, ALL * 30 - 1 do
          local slot = (self.active * 30 + i) % (ALL * 30)
          if not self.slots[slot + 1] then return math.floor(slot / 30), slot % 30 end
        end
      end
    end)
    wrap(Storage, "name", function(original)
      return function(self, box, words)
        local own = self.p.boxNames and self.p.boxNames[tostring(box + 1)]
        return own or box >= OWN and ("BOX %d"):format(box + 1) or original(self, box, words)
      end
    end)
    -- the hand steps to the next row of Boxes by the game's own count
    wrap(PC, "input", function(original)
      return function(self, ...)
        local was, arrow = self.store.trayBox, self.arrow
        local a, b, c = original(self, ...)
        local now = self.store.trayBox
        if hub.merged == self.player and self.arrow ~= arrow and self.arrow and now ~= was then
          local way = self.arrow[1] == "next" and 1 or -1
          for _, by in ipairs({ way, 6 * way }) do
            if now == (was + by) % OWN then
              self.store.trayBox = (was + by) % ALL
              break
            end
          end
        end
        return a, b, c
      end
    end)
    wrap(Game4, "write", function(original)
      return function(self, ...)
        if hub.on and hub.merged then return hub.on.apart(original, self, ...) end
        return original(self, ...)
      end
    end)
    PC.__ndxBoxes = hub
  end
  local LAST = OWN * 30
  local on, close = controller({ mod = opts.mod, game = opts.game, enabled = opts.enabled, hub = hub, Storage = Storage, own = OWN, all = ALL,
    -- (one of a mod that is off waits)
    put = function(p, e)
      local left = {}
      for _, record in ipairs(e.mons or {}) do
        if Species.known(record.species) then p.box[#p.box + 1] = record else left[#left + 1] = record end
      end
      e.mons = #left > 0 and left or nil
    end,
    take = function(p, e)
      local mons, own = e.mons or {}, {}
      for _, record in ipairs(p.box) do
        local list = (record.pcSlot or 0) > LAST and mons or own
        list[#list + 1] = record
      end
      -- (the list itself stays the game's)
      for i = math.max(#p.box, #own), 1, -1 do p.box[i] = own[i] end
      e.mons = #mons > 0 and mons or nil
    end,
    full = function(p) return p.box ~= nil and #p.box >= LAST end,
    last = function(p, e)
      local taken, at = {}, nil
      for _, record in ipairs(e.mons or {}) do taken[record.pcSlot or 0] = true end
      for i, record in ipairs(p.box) do if not at or (record.pcSlot or LAST) > (p.box[at].pcSlot or LAST) then at = i end end
      for cell = LAST + 1, ALL * 30 do
        if not taken[cell] then
          local record = table.remove(p.box, at)
          record.pcSlot, e.mons = cell, e.mons or {}
          e.mons[#e.mons + 1] = record
          return true
        end
      end
      return false
    end,
    each = function(e, visit) for _, record in ipairs(e.mons or {}) do visit(record) end end })
  hub.on = on
  return on, close
end

function BigPc.black(opts)
  local require, OWN, ALL = opts.require, 24, BigPc.BLACK
  local Boxes, View = require("src.core.game5.menu.Boxes"), require("src.core.game5.menu.BoxView")
  local Storage, Persistence = require("src.core.game5.Storage"), require("src.core.game5.Persistence")
  local Species = require("src.core.game5.Species")
  local hub = Boxes.__ndxBoxes
  if not hub then
    hub = {}
    wrap(Boxes, "open", function(original)
      return function(g, mode)
        local on = hub.on
        if not (on and on.merge()) then return original(g, mode) end
        -- (all of them, unless the save has yet to be given some of its own)
        local p = g.player
        local count = p.boxCount
        if count == OWN then p.boxCount = nil end
        local ok, result, s = pcall(original, g, mode)
        if p.boxCount == nil then p.boxCount = count end
        on.split()
        if not ok then error(result, 0) end
        return result, s
      end
    end)
    wrap(View, "name", function(original)
      return function(g, box)
        local own = g.player.boxNames
        return box > OWN and (own and own[tostring(box)] or ("BOX %d"):format(box)) or original(g, box)
      end
    end)
    wrap(Persistence, "write", function(original)
      return function(...)
        if hub.on and hub.merged then return hub.on.apart(original, ...) end
        return original(...)
      end
    end)
    Boxes.__ndxBoxes = hub
  end
  local function free(boxes, from, to)
    for box = from, to do for slot = 1, 30 do if not (boxes[box] and boxes[box][slot]) then return box, slot end end end
  end
  -- there by name, as a save writes them best
  local function lay(e, box, slot, mon)
    e.mons = e.mons or {}
    box, slot = tostring(box), tostring(slot)
    e.mons[box] = e.mons[box] or {}
    e.mons[box][slot] = mon
  end
  local function each(e, visit)
    for box, slots in pairs(e.mons or {}) do for slot, mon in pairs(slots) do visit(mon, tonumber(box), tonumber(slot)) end end
  end
  local on, close = controller({ mod = opts.mod, game = opts.game, enabled = opts.enabled, hub = hub, Storage = Storage, own = OWN, all = ALL,
    put = function(p, e)
      local left = {}
      each(e, function(mon, box, slot)
        if Species.known(mon.id) then
          p.boxes[box] = p.boxes[box] or {}
          p.boxes[box][slot] = mon
        else lay(left, box, slot, mon) end
      end)
      e.mons = left.mons
    end,
    take = function(p, e)
      for box = OWN + 1, ALL do
        for slot, mon in pairs(p.boxes[box] or {}) do
          -- (where one of a mod that is off waits, the next free place)
          if e.mons and e.mons[tostring(box)] and e.mons[tostring(box)][tostring(slot)] then
            for n = 1, (ALL - OWN) * 30 do
              local b, s = tostring(OWN + math.ceil(n / 30)), tostring((n - 1) % 30 + 1)
              local there = p.boxes[tonumber(b)]
              if not (e.mons[b] and e.mons[b][s]) and not (there and there[tonumber(s)]) then lay(e, b, s, mon) mon = nil break end
            end
          end
          if mon then lay(e, box, slot, mon) end
        end
        p.boxes[box] = nil
      end
    end,
    full = function(p) return p.boxes ~= nil and not p.boxCount and free(p.boxes, 1, OWN) == nil end,
    last = function(p, e)
      for box = OWN + 1, ALL do for slot = 1, 30 do
        local there = e.mons and e.mons[tostring(box)]
        if not (there and there[tostring(slot)]) then
          lay(e, box, slot, p.boxes[OWN][30])
          p.boxes[OWN][30] = nil
          return true
        end
      end end
      return false
    end,
    each = each })
  hub.on = on
  return on, close
end

return BigPc
