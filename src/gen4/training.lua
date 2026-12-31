-- Mints, Bottle Caps, feathers, the Ability Capsule and Patch and Ash's Cap on the DS games: the rules of
-- src/training/core.lua and src/hidden_ability.lua (data/training.lua, data/form_changes.lua). As there,
-- nothing a Pokémon was born with changes. What an item did is a mark, kept in this mod's part of the save by the
-- Pokémon's personality as src/gen4/dynamax.lua's are, and read where the game works out a stat:
--   { mint, trained, abilitySlot = 0 | 1 (HeartGold), hiddenAbility (HeartGold), specialAbility = slug }
-- Black has a place of its own for which Ability a Pokémon has, the hidden one too, and its own feathers.
local Training = {}
local KEY = "training"
local ALL = { "hp", "attack", "defense", "spAtk", "spDef", "speed" }
-- the order of a Pokémon's IVs and effort values, on both
Training.INDEX = { hp = 1, attack = 2, defense = 3, speed = 4, spAtk = 5, spDef = 6 }
local NAMES = { hp = "HP", attack = "Attack", defense = "Defense", spAtk = "Sp. Atk", spDef = "Sp. Def", speed = "Speed" }
-- as this game's lists have room for them
local TITLES = { ["gold-bottle-cap"] = "Gold Btl Cap", ["ability-capsule"] = "Abil.Capsule", ["ability-patch"] = "AbilityPatch",
  ["ashs-cap"] = "Ash's Cap" }
local PULSE = { cap = { 0.80, 0.86, 0.96 }, goldCap = { 1.00, 0.84, 0.36 } }

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- The items as src/gen4/items.lua registers them. opts: data (data/training.lua), forms (data/form_changes.lua),
-- vending, effects, path, use(item, ctx) -> result, lines, skip (kinds this game doesn't get).
function Training.items(opts)
  local out, badges, order = {}, {}, {}
  for _, machine in ipairs(opts.vending) do
    if machine.id == "gear" then
      badges = machine.badges
      for _, tab in ipairs(machine.tabs) do for _, slug in ipairs(tab.add) do order[slug] = true end end
    end
  end
  local function add(item, sheet, need)
    opts.effects:register(item.id, { use = function(ctx) return opts.use(item, ctx) end,
      needsTarget = true, field = true, battle = false })
    out[#out + 1] = { id = item.id, slug = item.slug, index = item.index, price = item.price, base = "PROTECTOR", effect = item.id,
      name = TITLES[item.slug] or item.kind == "feather" and item.gen2Name:gsub("(%a)(%a*)", function(a, b) return a .. b:lower() end)
        or nil,
      description = item.description, badges = need, sold = true, image = function()
        local cell = love.image.newImageData(24, 24)
        cell:paste(love.image.newImageData(opts.path .. sheet), 0, 0, item.icon % 16 * 24, math.floor(item.icon / 16) * 24, 24, 24)
        return cell
      end }
  end
  for _, item in ipairs(opts.data.items) do
    if item.kind ~= "ball" and item.kind ~= "charm" and not (opts.skip and opts.skip[item.kind]) then
      add(item, "/assets/items/training.png", badges[item.slug])
    end
  end
  for _, item in ipairs(opts.forms.items) do
    if item.patch or item.special then add(item, "/assets/items/forms.png") end
  end
  return out
end

-- opts: Core (src/training/core.lua, a copy of its own), mod, forms, each(p, visit) (the Pokémon whose HP a save has),
-- pick (src/gen4/pick.lua's), speciesOf(mon), name(mon), and the game's side:
--   nature(mon), iv(mon, i), refresh(mon), evs(mon) -> a list of its six
--   ability(mon) -> the number it has, named(number), pair(mon) -> first, second, hidden, swap(mon, 0 | 1 | "hidden" | "own")
--   which(mon) -> 0 | 1 | "hidden", special = { [slug] = number }, family(mon, base id)
-- Returns { use(item, ctx), marks(mon), loaded(p), stats(mon) -> mint, trained }.
function Training.new(opts)
  local Core, mod, host = opts.Core, opts.mod, { stats = ALL, names = NAMES }
  local keys = setmetatable({}, { __mode = "k" })
  local T = {}
  local function row(mon, create)
    local pid = type(mon) == "table" and mon.pid
    if not pid or pid <= 0 then return create and {} or nil end
    local all = mod.save:get(KEY)
    if type(all) ~= "table" then
      if not create then return nil end
      all = {}
      mod.save:set(KEY, all)
    end
    local known = keys[mon]
    if not known or known.pid ~= pid then
      known = { pid = pid, key = ("%d"):format(pid) }
      keys[mon] = known
    end
    if type(all[known.key]) ~= "table" and create then all[known.key] = {} end
    return type(all[known.key]) == "table" and all[known.key] or nil
  end
  T.marks = row
  -- (the marks go where Core looks for its own)
  Core.bag = row
  for n, name in pairs(Core.NATURES) do Core.NATURES[n] = name:sub(1, 1) .. name:sub(2):lower() end
  -- (only what a mark says; a table without one costs a look)
  function T.mint(mon) local r = row(mon) return r and r.mint end
  function T.trained(mon) local r = row(mon) return r and r.trained end

  function host.level(mon) return mon.level end
  host.name, host.nature, host.refresh = opts.name, opts.nature, opts.refresh
  function host.perfect(mon, stat) return (opts.iv(mon, Training.INDEX[stat]) or 0) >= 31 end
  function host.switchAbility(mon, dry)
    local first, second = opts.pair(mon)
    if opts.which(mon) == "hidden" or not second or second == 0 or first == second then return nil end
    local to = opts.which(mon) == 0 and 1 or 0
    if not dry then opts.swap(mon, to) end
    return opts.named(to == 1 and second or first)
  end
  function host.feather(mon, stat, dry)
    local evs, i, total = opts.evs(mon), Training.INDEX[stat], 0
    for n = 1, 6 do total = total + evs[n] end
    local add = math.min(Core.FEATHER_EVS, 255 - evs[i], 510 - total)
    if add <= 0 then return false end
    if not dry then
      evs[i] = evs[i] + add
      mon.evs = evs
      opts.refresh(mon)
    end
    return true
  end
  local rules = Core.new(host)
  T.rules = rules

  local function became(mon) return true, ("%s's Ability became %s!"):format(opts.name(mon), opts.named(opts.ability(mon))) end
  local function patch(mon)
    if opts.which(mon) == "hidden" then
      opts.swap(mon, "own")
      return became(mon)
    end
    local _, _, hidden = opts.pair(mon)
    if not (hidden or T.special(mon)) then return false end
    opts.swap(mon, "hidden")
    return became(mon)
  end
  -- Battle Bond for one Greninja, for good, in place of its hidden Ability
  local bases = {}
  for _, item in ipairs(opts.forms.items) do if item.special then bases[item.special.ability] = item.special.base end end
  function T.special(mon)
    local r = row(mon)
    local slug = r and r.specialAbility
    return slug and bases[slug] and opts.special[slug] and opts.family(mon, bases[slug]) and opts.special[slug] or nil
  end
  local function give(mon, special)
    local r = row(mon)
    if not (opts.special[special.ability] and opts.family(mon, special.base)) or r and r.specialAbility then return false end
    row(mon, true).specialAbility = special.ability
    if opts.which(mon) ~= "hidden" then opts.swap(mon, "hidden") end
    return became(mon)
  end
  T.patch, T.give, T.which = patch, give, opts.which
  -- whether an item would do anything for one (nothing changes)
  function T.usable(item, mon)
    if type(mon) ~= "table" or mon.egg or not mon.pid then return false end
    if item.patch then
      local _, _, hidden = opts.pair(mon)
      return opts.which(mon) == "hidden" or hidden ~= nil or T.special(mon) ~= nil
    elseif item.special then
      local r = row(mon)
      return opts.special[item.special.ability] ~= nil and opts.family(mon, item.special.base) and not (r and r.specialAbility)
    end
    return rules.usable(mon, item) and true or false
  end

  local function apply(item, mon)
    if item.patch then return patch(mon) end
    if item.special then return give(mon, item.special) end
    local done, line, choose = rules.use(mon, item)
    if not choose then return done, line end
    local options = {}
    for _, c in ipairs(rules.choices(mon)) do
      options[#options + 1] = { label = c.label, note = c.done and "At its best already" or "Train it to its best", stat = c.stat,
        done = c.done }
    end
    local shown, taken = opts.pick.list({ title = "Train which stat?", mon = mon, options = options })
    if shown and not taken then return false, "It was not trained." end
    if shown and taken.done then return false end
    return rules.use(mon, item, shown and taken.stat or rules.firstStat(mon))
  end
  function T.use(item, ctx)
    local mon = ctx.target
    if type(mon) ~= "table" or mon.egg or not mon.pid then return "failed", { Core.NO_EFFECT } end
    local done, line = apply(item, mon)
    if not done then return "failed", { ((line or Core.NO_EFFECT):gsub("\n", " ")) } end
    if PULSE[item.kind] then
      local n = opts.speciesOf(mon)
      opts.pick.show(n, n, { fx = { "pulse", colour = PULSE[item.kind] } }, true, { mon = mon })
    end
    return "consumed", { (line:gsub("\n", " ")) }
  end
  -- what a game works out before it knows the marks, put right
  function T.loaded(p)
    opts.each(p, function(mon)
      local trained = T.trained(mon)
      if trained and trained.hp and mon.maxHp then opts.refresh(mon) end
    end)
  end
  return T
end

local FULL = {}
-- HeartGold / SoulSilver. opts: Core, mod, forms, pick, game, name, require, R (ability_rules.lua's), hidden(species) ->
-- number, numberOf(id), events. Returns the training and a function that ends it.
function Training.heartgold(opts)
  local require, cart = opts.require, opts.game.cart
  local Roster, Stats = require("src.core.game4.battle.Roster"), require("src.core.game4.battle.Stats")
  local Data, Rules = require("src.core.game4.battle.Data"), require("src.core.game4.battle.Rules")
  local Identity = require("src.core.game4.Identity")
  local hub = Roster.__ndxTraining
  if not hub then
    hub = {}
    wrap(Stats, "count", function(original)
      return function(cart_, mon, iv, evs, nature)
        local on = hub.on
        local trained = on and on.trained(mon)
        if trained then
          local list = type(iv) == "table" and iv or nil
          for name, i in pairs(Training.INDEX) do
            FULL[i] = trained[name] and 31 or list and (list[i] or 15) or not list and (iv or 15)
          end
          iv = FULL
        end
        return original(cart_, mon, iv, evs, on and on.mint(mon) or nature)
      end
    end)
    wrap(Roster, "mon", function(original)
      return function(cart_, record)
        local mon = original(cart_, record)
        local own = hub.on and hub.on.own(record)
        if own then mon.ability = own end
        return mon
      end
    end)
    Roster.__ndxTraining = hub
  end
  local function plain(record)
    local mon = Data.mon(cart, record.species, 1, nil, {}, 0, nil, record.form)
    return mon.ability, mon.secondAbility, opts.hidden(record.species)
  end
  local T
  T = Training.new({ Core = opts.Core, mod = opts.mod, forms = opts.forms, pick = opts.pick, name = opts.name,
    each = function(p, visit) for _, mon in ipairs(p.party or {}) do visit(mon) end end,
    speciesOf = function(mon) return mon.species end,
    nature = Identity.nature,
    iv = function(record, i) return type(record.ivs) == "table" and record.ivs[i] or not record.ivs and record.iv or 15 end,
    refresh = function(record) Roster.recount(cart, record) end,
    evs = function(record)
      local out = {}
      for i = 1, 6 do out[i] = record.evs and record.evs[i] or 0 end
      return out
    end,
    pair = plain, ability = function(record) return Roster.mon(cart, record).ability end,
    named = function(n) return Rules.message(cart, 720, n) end,
    which = function(record)
      local r = T.marks(record)
      if r and r.hiddenAbility then return "hidden" end
      if r and r.abilitySlot then return r.abilitySlot end
      local first, second = plain(record)
      if record.ability and record.ability > 0 then return record.ability == second and second ~= first and 1 or 0 end
      return second ~= 0 and record.pid % 2 or 0
    end,
    swap = function(record, to)
      local r = T.marks(record, true)
      if to == "hidden" then r.hiddenAbility = true elseif to == "own" then r.hiddenAbility = nil else r.abilitySlot = to end
    end,
    special = { ["battle-bond"] = opts.R and opts.R.number.BATTLE_BOND },
    family = function(record, base) return record.species == opts.numberOf(base) end })
  -- the Ability its marks give it; nil: what the game says
  function T.own(record)
    local r = T.marks(record)
    if not r or record.egg then return nil end
    if r.hiddenAbility then
      local n = T.special(record) or opts.hidden(record.species)
      if n then return n end
    end
    if r.abilitySlot then
      local first, second = plain(record)
      return r.abilitySlot == 1 and second ~= 0 and second or first
    end
  end
  hub.on = T
  return T, function() if hub.on == T then hub.on = nil end end
end

-- Black / White: what every Pokémon's stats and Ability go through, once in a process and before anything of ours
-- looks at them.
function Training.hub(require)
  local Data, Gear = require("src.core.game5.battle.Data"), require("src.core.game5.battle.Gear")
  local hub = Data.__ndxTraining
  if hub then return hub end
  hub = {}
  -- the one that is asked about, with what the marks say in place of its own
  local copy, ivs = {}, {}
  wrap(Data, "stat", function(original)
    return function(self, mon, index)
      local on = hub.on
      local mint, trained = on and on.mint(mon), on and on.trained(mon)
      if not (mint or trained) then return original(self, mon, index) end
      copy.id, copy.form, copy.level, copy.evs, copy.nature = mon.id, mon.form, mon.level, mon.evs, mint or mon.nature
      copy.iv, copy.ivs = mon.iv, mon.ivs
      if trained then
        for name, i in pairs(Training.INDEX) do ivs[i] = trained[name] and 31 or mon.ivs and mon.ivs[i] or mon.iv end
        copy.iv, copy.ivs = ivs[1], ivs
      end
      return original(self, copy, index)
    end
  end)
  wrap(Gear, "ability", function(original)
    return function(b, mon)
      return hub.on and mon.abilitySlot == 3 and hub.on.special(mon) or original(b, mon)
    end
  end)
  Data.__ndxTraining = hub
  return hub
end

-- opts: as heartgold's, without hidden; each (src/gen5/items.lua's eachMon).
function Training.black(opts)
  local require, game = opts.require, opts.game
  local data, hub = game.battle.data, Training.hub(require)
  local Progression, Identity = require("src.core.game5.Progression"), require("src.core.game5.Identity")
  local Gear = require("src.core.game5.battle.Gear")
  local function pair(mon)
    local list = data:personal(mon.id, mon.form).abilities
    return list[1], list[2] ~= 0 and list[2] or nil, list[3] ~= 0 and list[3] ~= nil and list[3] or nil
  end
  local T = Training.new({ Core = opts.Core, mod = opts.mod, forms = opts.forms, pick = opts.pick, name = opts.name,
    each = opts.each,
    speciesOf = function(mon) return mon.id end,
    nature = function(mon) return mon.nature or 0 end,
    iv = function(mon, i) return mon.ivs and mon.ivs[i] or mon.iv end,
    refresh = function(mon) Progression.refresh(data, mon) end,
    evs = function(mon)
      local out = {}
      for i = 1, 6 do out[i] = mon.evs and mon.evs[i] or 0 end
      return out
    end,
    pair = pair, ability = function(mon) return Gear.ability(game.battle, mon) end,
    named = function(n) return game.text:get(182, n) end,
    which = function(mon) return mon.abilitySlot == 3 and "hidden" or mon.abilitySlot == 2 and 1 or 0 end,
    swap = function(mon, to)
      mon.ability = nil
      if to == "hidden" then mon.abilitySlot = 3
      elseif to == "own" then mon.abilitySlot = Identity.slot(data:personal(mon.id), mon.pid)
      else mon.abilitySlot = to + 1 end
      Identity.formless(data, mon)
    end,
    special = { ["battle-bond"] = opts.R and opts.R.number.BATTLE_BOND },
    family = function(mon, base) return mon.id == opts.numberOf(base) end })
  hub.on = T
  return T, function() if hub.on == T then hub.on = nil end end
end

return Training
