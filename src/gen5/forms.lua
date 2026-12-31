-- The form changes of src/gen4/forms.lua on Black and White, whose Pokémon carry their number as `id` and
-- their moves with the PP.
local Forms = {}

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- opts: Kept (src/gen4/forms.lua), Forms (src/forms/core.lua), data, mod, game, keyOf, items
-- (src/gen4/items.lua's), eachMon (src/gen5/items.lua's), battle (a battle's own form -> its base), events,
-- require, log.
-- Returns Kept.new's table, a function that ends it, and the hub (`become`).
function Forms.install(opts)
  local require, game = opts.require, opts.game
  local data = game.battle.data
  local Progression, Party = require("src.core.game5.Progression"), require("src.core.game5.Party")
  local Identity, Inventory = require("src.core.game5.Identity"), require("src.core.game5.Inventory")
  local Storage, Rules = require("src.core.game5.Storage"), require("src.core.game5.battle.Rules")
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
    -- a wild one comes in the look its personality gives it
    wrap(Identity, "wild", function(original)
      return function(b, p, id, ...)
        local mon = original(b, p, id, ...)
        local look = hub.on and hub.on.born(id, { pid = mon.pid, nature = mon.nature }) or id
        if look == id then return mon end
        local other = b.data:mon(look, mon.level, nil, nil, mon.pid)
        other.iv, other.ivs, other.nature, other.item, other.shiny = mon.iv, mon.ivs, mon.nature, mon.item, mon.shiny
        other.abilitySlot = Identity.slot(b.data:personal(look), mon.pid, mon.abilitySlot == 3)
        other.maxHp = b.data:stat(other, 1)
        other.hp = other.maxHp
        return other
      end
    end)
    -- mon: one in a battle, which becomes `species` for the rest of it. keeps: it keeps its Ability
    function hub.become(b, mon, species, keeps)
      local was, max, s = mon.id, mon.maxHp, b.stages[mon]
      hub.on.turns(mon, was, keeps)
      mon.id = species
      mon.maxHp = b.data:stat(mon, 1)
      mon.hp = mon.hp + mon.maxHp - max
      if not keeps and s then s.ndxAbility, s.ndxEntered = nil, nil end
    end
    -- Zygarde completes itself as a turn ends, while there is still somebody to fight
    local function complete(b, mon)
      local id, s = hub.on.completes(mon.id), b.stages[mon]
      if not id or mon.hp <= 0 or mon.hp * 2 > mon.maxHp or s and s.transformed then return end
      local moves = Rules.__ndxMoves and Rules.__ndxMoves.on
      local name = moves and moves.K.called(b, mon) or b:label(mon)
      b:say("You sense the presence of many!")
      hub.become(b, mon, id, true)
      if b.audio then b.audio:cry(id) end
      b:say(name .. " transformed into its Complete Forme!", { kind = "status", target = mon, up = true, changed = true })
    end
    wrap(Rules, "tick", function(original)
      return function(b)
        original(b)
        if not hub.on or b.result then return end
        local sides = (b.format or 0) ~= 0 and { b.allies, b.enemies } or { { b.hero }, { b.foe } }
        for i, side in ipairs(sides) do
          local left = false
          for _, team in ipairs({ side, i == 2 and b.foes or b.p.party }) do
            for _, mon in ipairs(team) do left = left or not mon.egg and mon.hp > 0 end
          end
          if not left then return end
        end
        for _, side in ipairs(sides) do
          for _, mon in ipairs({ unpack(side) }) do complete(b, mon) end
        end
      end
    end)
    Progression.__ndxForms = hub
  end
  local function at(mon, n)
    for i, move in ipairs(mon.moves or {}) do if move.id == n then return i end end
  end
  local function fresh(n) return { id = n, pp = data:move(n).pp } end
  local forms = opts.Kept.new({ Forms = opts.Forms, data = opts.data, mod = opts.mod, mixedCase = true, battle = opts.battle,
    keyOf = opts.keyOf, name = function(mon) return game.battle:label(mon) end,
    player = function() return game.player end,
    speciesOf = function(mon) return mon.id end,
    setSpecies = function(mon, id)
      mon.id, mon.form, mon.ability = id, nil, nil
      if mon.pid then mon.abilitySlot = Identity.slot(data:personal(id), mon.pid, mon.abilitySlot == 3) end
      Progression.refresh(data, mon)
      return true
    end,
    turn = function(mon, id)
      mon.id = id
      if mon.maxHp then mon.maxHp = data:stat(mon, 1) end
    end,
    sweep = function(p, visit)
      for _, box in pairs(p.boxes or {}) do visit(box) end
      if opts.more then opts.more(function(mon) visit({ mon }) end) end
    end,
    changed = function(mon) Party.register(game.player, mon) end,
    looks = opts.looks, nature = function(mon) return mon.nature end,
    gender = function(mon, id)
      local ratio = data:personal(id).genderRatio or 0
      mon.gender = ratio ~= 255 and ((ratio == 254 or ratio > 0 and mon.pid % 256 < ratio) and 1 or 0) or nil
    end,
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
  hub.on = forms
  opts.Kept.watch(forms, opts.events, opts.log)
  return forms, function() if hub.on == forms then hub.on = nil end end, hub
end

return Forms
