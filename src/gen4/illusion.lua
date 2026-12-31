-- Illusion on the DS games: a Pokemon comes out looking like the last of its party that can battle. Only the
-- looks are lent (picture, shadow, name, sex, shine and cry): every rule still sees the Pokemon itself.
-- masks[mon] is whom it looks like; nothing of it is saved. What takes it off is abilities.lua's affair.
local I = {}

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("the engine has no " .. name, 0) end
  module[name] = build(original)
end
local function weak() return setmetatable({}, { __mode = "k" }) end

-- the last of `party` that can battle, unless it is `mon` itself
local function last(party, mon, index)
  for i = #party, 1, -1 do
    local other = party[i]
    if (other.hp or 0) > 0 and not other.egg then
      if i == index or other == mon then return nil end
      return other
    end
  end
end

-- HeartGold and SoulSilver. on: has(mon) (its Ability is Illusion). -> the hub, a function that ends it
function I.heartgold(require, on)
  local Battle = require("src.core.game4.battle.Battle")
  local hub = Battle.__ndxIllusion
  if not hub then
    hub = { masks = weak(), names = weak() }
    local masks, names = hub.masks, hub.names
    local Roster, Forms = require("src.core.game4.battle.Roster"), require("src.core.game4.Forms")
    local Animation, Pages = require("src.core.game4.battle.Animation"), require("src.core.game4.battle.Pages")
    local Portrait, Shiny = require("src.core.game4.battle.Portrait"), require("src.core.game4.battle.Shiny")
    local Panels = require("src.core.game4.battle.Panels")
    local Widgets, Lifecycle = require("src.core.game4.battle.Widgets"), require("src.core.game4.Lifecycle")
    function hub.look(mon) return Portrait.of(masks[mon] or mon) end
    function hub.drop(mon)
      if not masks[mon] then return end
      mon.name = names[mon] or mon.name
      masks[mon], names[mon] = nil, nil
    end
    -- it has just come out
    function hub.set(b, mon)
      local v = hub.on and mon and mon.hp > 0 and not mon.egg and mon.volatile
      if not v or v.ndxSeemed then return end
      v.ndxSeemed = true
      if not hub.on.has(mon) then return end
      local party, index = b:partyOf(mon)
      local other = last(party, mon, index)
      if not other then return end
      if not other.volatile then other = Roster.mon(b.cart, other) end
      masks[mon], names[mon] = other, mon.name
      mon.name = names[other] or other.name
    end
    local function all(b) for _, mon in ipairs(b.sides and b:mons() or {}) do hub.set(b, mon) end end

    wrap(Battle, "put", function(original)
      return function(b, side, slot, mon, index)
        local result = original(b, side, slot, mon, index)
        hub.set(b, mon)
        return result
      end
    end)
    wrap(Lifecycle, "battleStarted", function(original)
      return function(b)
        if hub.on then all(b) end
        return original(b)
      end
    end)
    wrap(Battle, "_ready", function(original)
      return function(b)
        if hub.on then all(b) end
        return original(b)
      end
    end)
    wrap(Battle, "_leave", function(original)
      return function(b, mon)
        local result = original(b, mon)
        hub.drop(mon)
        return result
      end
    end)
    wrap(Lifecycle, "fainted", function(original)
      return function(b, mon)
        hub.drop(mon)
        return original(b, mon)
      end
    end)
    -- what is drawn, and heard. A move's pictures go by what was there before it.
    wrap(Animation, "body", function(original)
      return function(b, mon)
        local body = original(b, mon)
        return body == mon and masks[mon] or body
      end
    end)
    wrap(Pages, "look", function(original)
      return function(b)
        local out = original(b)
        for mon, row in pairs(out) do
          local other = masks[mon]
          if other then
            row.body = { species = other.species, female = other.female, form = Forms.of(other),
              pid = other.volatile and other.volatile.spots or other.pid }
          end
        end
        return out
      end
    end)
    wrap(Portrait, "get", function(original)
      return function(cart, look, back, frame, female, shiny, kind, mon)
        return original(cart, look, back, frame, female, shiny, kind, masks[mon or false] or mon)
      end
    end)
    wrap(Shiny, "of", function(original)
      return function(player, mon) return original(player, masks[mon or false] or mon) end
    end)
    wrap(Forms, "voice", function(original) return function(mon) return original(masks[mon or false] or mon) end end)
    -- (the party's screen says who it is)
    local plain = false
    wrap(Panels, "draw", function(original)
      return function(...)
        plain = true
        original(...)
        plain = false
      end
    end)
    wrap(Widgets, "gender", function(original) return function(mon) return original(not plain and masks[mon or false] or mon) end end)
    wrap(Widgets, "species", function(original)
      return function(self, mon) return original(self, not plain and masks[mon or false] or mon) end
    end)
    Battle.__ndxIllusion = hub
  end
  hub.on = on
  return hub, function() if hub.on == on then hub.on = nil end end
end

-- Black and White. on: has(b, mon), party(b, mon) (its own team)
function I.black(require, on)
  local Battle = require("src.core.game5.Battle")
  local hub = Battle.__ndxIllusion
  if not hub then
    hub = { masks = weak() }
    local masks = hub.masks
    local Events, Art = require("src.core.game5.BattleEvents"), require("src.core.game5.battle.Art")
    local Gauge, Party = require("src.core.game5.battle.Gauge"), require("src.core.game5.battle.BattleParty")
    local Audio = require("src.core.game5.Audio")
    function hub.drop(mon) masks[mon] = nil end
    function hub.over() for mon in pairs(masks) do masks[mon] = nil end end
    function hub.set(b, mon)
      local s = hub.on and mon and mon.hp > 0 and not mon.egg and b.stages and b.stages[mon]
      if not s or s.ndxSeemed then return end
      s.ndxSeemed = true
      if hub.on.has(b, mon) then masks[mon] = last(hub.on.party(b, mon), mon) end
    end
    wrap(Events, "switched", function(original)
      return function(b, mon, ...)
        hub.drop(mon)
        hub.set(b, mon)
        return original(b, mon, ...)
      end
    end)
    wrap(Events, "leaving", function(original)
      return function(b, mon)
        local result = original(b, mon)
        if mon then hub.drop(mon) end
        return result
      end
    end)
    wrap(Battle, "begin", function(original)
      return function(b, ...)
        hub.over()
        local result = original(b, ...)
        if hub.on then
          for _, side in ipairs((b.format or 0) ~= 0 and { b.allies or {}, b.enemies or {} } or { { b.hero } }) do
            for _, mon in ipairs(side) do hub.set(b, mon) end
          end
        end
        return result
      end
    end)
    -- the party's own screen says who it is
    local plain = false
    wrap(Party, "draw", function(original)
      return function(...)
        plain = true
        original(...)
        plain = false
      end
    end)
    wrap(Battle, "label", function(original)
      -- (one that has transformed keeps its name)
      return function(b, mon) return original(b, not plain and masks[mon] and not masks[mon].ndxCopy and masks[mon] or mon) end
    end)
    for _, name in ipairs({ "pose", "shadow", "sprite", "lean", "still" }) do
      wrap(Art, name, function(original)
        return function(art, id, ...) return original(art, masks[id] or id, ...) end
      end)
    end
    -- its box: the sex, and whether there is one
    wrap(Gauge, "draw", function(original)
      return function(gauge, b, mon, ...)
        local other = masks[mon]
        if not other or other.ndxCopy then return original(gauge, b, mon, ...) end
        local id, sex = mon.id, mon.gender
        mon.id, mon.gender = other.id, other.gender
        original(gauge, b, mon, ...)
        mon.id, mon.gender = id, sex
      end
    end)
    -- a cry is asked for by its species alone
    wrap(Audio, "cry", function(original)
      return function(audio, species, ...)
        for mon, other in pairs(masks) do if mon.id == species then species = other.id break end end
        return original(audio, species, ...)
      end
    end)
    Battle.__ndxIllusion = hub
  end
  hub.on = on
  return hub, function() if hub.on == on then hub.on = nil hub.over() end end
end

return I
