-- The form changes of src/gen4/forms.lua on Black and White, whose Pokémon carry their number as `id` and
-- their moves with the PP.
local Forms = {}

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- opts: Kept (src/gen4/forms.lua), Forms (src/forms/core.lua), data, mod, game, keyOf, items
-- (src/gen4/items.lua's), eachMon (src/gen5/items.lua's), events, require, log.
-- Returns Kept.new's table and a function that ends it.
function Forms.install(opts)
  local require, game = opts.require, opts.game
  local data = game.battle.data
  local Progression, Party = require("src.core.game5.Progression"), require("src.core.game5.Party")
  local Identity, Inventory = require("src.core.game5.Identity"), require("src.core.game5.Inventory")
  local Storage = require("src.core.game5.Storage")
  local hub = Progression.__ndxForms
  if not hub then
    hub = {}
    wrap(Inventory, "hold", function(original)
      return function(cart, p, index, id)
        local ok, words = original(cart, p, index, id)
        local mon = type(index) == "table" and index or p.party[index]
        if ok and hub.on and mon then hub.on.F.mute(hub.on.F.sync, mon) end
        return ok, words
      end
    end)
    local function packed(id) return id == 0 or id == "battle" end
    wrap(Storage, "move", function(original)
      return function(p, from, i, to, j)
        local ok, words, kind = original(p, from, i, to, j)
        if ok and hub.on then
          for _, id in ipairs({ from, to }) do if not packed(id) then hub.on.boxed(Storage.group(p, id)) end end
        end
        return ok, words, kind
      end
    end)
    -- the partner of a fused one takes its place
    wrap(Storage, "release", function(original)
      return function(p, id, slot)
        local group = Storage.group(p, id)
        local partner = hub.on and group and group[slot] and hub.on.leave(group[slot])
        local mon = original(p, id, slot)
        if partner then
          if packed(id) then table.insert(group, slot, partner) else group[slot] = partner end
        end
        return mon
      end
    end)
    Progression.__ndxForms = hub
  end
  local function at(mon, n)
    for i, move in ipairs(mon.moves or {}) do if move.id == n then return i end end
  end
  local function fresh(n) return { id = n, pp = data:move(n).pp } end
  local forms = opts.Kept.new({ Forms = opts.Forms, data = opts.data, mod = opts.mod, mixedCase = true,
    keyOf = opts.keyOf, name = function(mon) return game.battle:label(mon) end,
    player = function() return game.player end,
    speciesOf = function(mon) return mon.id end,
    setSpecies = function(mon, id)
      mon.id, mon.form, mon.ability = id, nil, nil
      if mon.pid then mon.abilitySlot = Identity.slot(data:personal(id), mon.pid, mon.abilitySlot == 3) end
      Progression.refresh(data, mon)
      return true
    end,
    changed = function(mon) Party.register(game.player, mon) end,
    held = function(mon)
      local item = opts.items.byNumber[mon.item]
      return item and item.slug
    end,
    moves = {
      knows = function(mon, n) return at(mon, n) ~= nil end,
      moveCount = function(mon) return #(mon.moves or {}) end,
      forget = function(mon, n)
        local i = at(mon, n)
        if i then table.remove(mon.moves, i) end
      end,
      learn = function(mon, n)
        if #mon.moves >= 4 then return false end
        mon.moves[#mon.moves + 1] = fresh(n)
        return true
      end,
      replace = function(mon, from, to)
        local i = at(mon, from)
        if i then mon.moves[i] = fresh(to) end
      end,
    },
    each = opts.eachMon, receive = function(p, mon) return (Storage.receive(p, mon)) end })
  local load = forms.loaded
  function forms.loaded(p)
    for _, box in pairs(p.boxes or {}) do forms.boxed(box) end
    load(p)
  end
  hub.on = forms
  opts.Kept.watch(forms, opts.events, opts.log)
  return forms, function() if hub.on == forms then hub.on = nil end end
end

return Forms
