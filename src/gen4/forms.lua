-- Items that change a Pokémon's form on HeartGold / SoulSilver and Black / White, by the rules of the other
-- games (data/form_changes.lua, src/forms/core.lua). A form is a species number of ours. The cartridge's own
-- forms (Shaymin, Rotom, Deoxys, Giratina...) stay with the engine.
--
-- Zacian and Zamazenta are in their Crowned forms for as long as they hold the sword or shield, not only in
-- a battle. The forms a battle makes last until it is over: Zygarde Complete, at half HP or less when a turn
-- ends and with the HP that Forme has (no Ability asked for, as on the other games), and those of
-- src/gen4/gimmicks.lua. The Pokémon of the party has the form's species number for that long, so the bench,
-- medicine and a new level all go by it; `settle` puts it back.
--
-- What a form needs to remember (the day it began, the Pokémon it is fused with) is kept in this mod's part
-- of the save by the Pokémon's personality, as src/gen4/dynamax.lua's marks are. A partner whose fused
-- Pokémon is gone from the save, by a trade for example, comes back when the game is loaded.
local Kept = {}
local KEY = "forms"
local floor = math.floor
-- their forms are the cartridge's
local OWN = { SHAYMIN = true, ROTOM = true, DEOXYS = true }
local SEASONS = { "spring", "summer", "autumn", "winter" }

-- KYUREM -> Kyurem, as Black and White write names
function Kept.plain(text)
  return (text:gsub("%u%u%u+", function(word) return word:sub(1, 1) .. word:sub(2):lower() end))
end

-- the rules a DS game can follow
function Kept.rules(data, mixedCase)
  local out = { items = data.items, rules = {} }
  for _, rule in ipairs(data.rules) do
    if not OWN[rule.base] and ((rule.scope or "kept") == "kept" or (rule.change or {}).held) then
      local copy = {}
      for key, value in pairs(rule) do copy[key] = value end
      copy.scope = "kept"
      if mixedCase and rule.text then
        copy.text = {}
        for key, line in pairs(rule.text) do copy.text[key] = Kept.plain(line) end
      end
      out.rules[#out.rules + 1] = copy
    end
  end
  return out
end

-- The Bag items as src/gen4/items.lua registers them. opts: data (data/form_changes.lua), effects (the
-- registry of item effects), path (this mod's folder), use(slug, ctx) -> result, lines.
function Kept.items(opts)
  local used, out = {}, {}
  for _, rule in ipairs(opts.data.rules) do
    local item = not OWN[rule.base] and (rule.change or {}).item
    if item then used[item] = true end
  end
  for _, row in ipairs(opts.data.items) do
    if used[row.slug] then
      opts.effects:register(row.id, { use = function(ctx) return opts.use(row.slug, ctx) end,
        needsTarget = true, field = true, battle = false })
      out[#out + 1] = { id = row.id, slug = row.slug, index = row.index, price = row.price, base = "PROTECTOR",
        effect = row.id, description = row.description, image = function()
          local cell = love.image.newImageData(24, 24)
          cell:paste(love.image.newImageData(opts.path .. "/assets/items/forms.png"), 0, 0, row.icon * 24, 0, 24, 24)
          return cell
        end }
    end
  end
  return out
end

-- opts: Forms (src/forms/core.lua), data, mod, mixedCase, keyOf(id) -> species number, speciesOf(mon),
-- setSpecies(mon, number), changed(mon), name(mon), held(mon) -> slug, moves = { knows, forget, learn,
-- replace, moveCount }, turn(mon, number) for a species and its highest HP and nothing else, sweep(p, visit)
-- (every list of Pokémon in the Boxes), looks (data/form_looks.lua), nature(mon), gender(mon, number) (it is of
-- that species now), battle (the number of a form only a battle makes -> its base's), player(), each(p, visit) (every Pokémon of a save), receive(p, mon) -> it had room.
-- Returns the core's rules and calls, with:
--   use(slug, ctx)    for the item effects        tick()       the party, now and then
--   boxed(list)       Pokémon in a Box            leave(mon)   the partner of one that is released
--   loaded(p)         after a save was read       locked(mon, slug)  it can't lose what it holds
function Kept.new(opts)
  local mod, out = opts.mod, {}
  local function keyOf(mon)
    local pid = type(mon) == "table" and tonumber(mon.pid)
    return pid and pid > 0 and ("%d"):format(pid) or nil
  end
  local function store(create)
    local all = mod.save:get(KEY)
    if type(all) ~= "table" then
      all = {}
      if create then mod.save:set(KEY, all) end
    end
    return all
  end
  local function date() return (out.now or function() return os.date("*t") end)() end
  local host = { keyOf = opts.keyOf, setSpecies = opts.setSpecies, name = opts.name, held = opts.held, partyMax = 6,
    -- an Egg has no form to change
    speciesOf = function(mon) if not mon.egg then return opts.speciesOf(mon) end end,
    speciesName = opts.name, changed = opts.changed,
    able = function(mon) return not mon.egg and (tonumber(mon.hp) or 0) > 0 end,
    status = function() end, isNight = function() return false end,
    day = function()
      local now = date()
      return floor(os.time({ year = now.year, month = now.month, day = now.day, hour = 12 }) / 86400)
    end,
    season = function() return SEASONS[(date().month - 1) % 4 + 1] end,
    bag = function(mon, create)
      local key = keyOf(mon)
      if not key then return create and {} or nil end
      local all = store(create)
      if type(all[key]) ~= "table" then
        if not create then return nil end
        all[key] = {}
      end
      return all[key]
    end }
  for name, call in pairs(opts.moves) do host[name] = call end
  -- the looks one is born with, by its own personality
  function host.personality(mon) return mon.pid end
  function host.female(mon, ratio) return mon.pid % 256 < ratio end
  host.nature = opts.nature
  function host.looked(mon, number)
    if opts.gender then opts.gender(mon, number) end
    opts.changed(mon)
  end
  local F = opts.Forms.new(Kept.rules(opts.data, opts.mixedCase), host, opts.looks)
  -- what one of `species` with these facts (a `pid`, and its `nature` on Black) is
  function out.born(species, facts)
    local entry = F.lookBy[species]
    if not entry or entry.rule.battle or not facts.pid or species ~= entry.baseKey and not entry.rule.gender then return species end
    facts.species, facts.id = species, species
    return F.lookKey(facts) or species
  end
  out.F = F
  local kept = {}
  for _, rule in ipairs(F.rules) do if rule.change.item and rule.change.keep then kept[rule.change.item] = true end end

  -- The forms a battle makes. homes: what each one was before the first of them
  local BASE, TEN, WHOLE = opts.keyOf("ZYGARDE"), opts.keyOf("ZYGARDE_10"), opts.keyOf("ZYGARDE_COMPLETE")
  local homes, turned, battle = setmetatable({}, { __mode = "k" }), {}, {}
  for form, base in pairs(opts.battle or {}) do battle[form] = base end
  if WHOLE then battle[WHOLE] = BASE end
  -- the number a species takes, if it is one that completes itself
  function out.completes(species)
    return species ~= nil and (species == BASE or species == TEN) and WHOLE or nil
  end
  -- mon: the one of the party or a team; nil for a foe that is gone with the battle, unless it was caught.
  -- keeps: it keeps its Ability (else a number of its own must not hide the form's)
  function out.turns(mon, was, keeps)
    if mon then
      homes[mon] = homes[mon] or { species = was, ability = mon.ability }
      if not keeps then mon.ability = nil end
      turned[#turned + 1] = mon
    end
    out.dirty = true
  end
  local function settle(mon)
    local base, home = battle[opts.speciesOf(mon)], homes[mon]
    homes[mon] = nil
    if not base then return end
    local hp = tonumber(mon.hp)
    if home then mon.ability = home.ability end
    opts.turn(mon, home and home.species or base)
    if hp and mon.maxHp then mon.hp = math.min(hp, mon.maxHp) end
  end
  -- once a battle is over, the one that was caught in it too
  local function settleAll(p, boxes)
    for _, mon in ipairs(turned) do settle(mon) end
    for _, mon in ipairs(p.party) do settle(mon) end
    if boxes or out.dirty then
      opts.sweep(p, function(list) for _, mon in pairs(list) do if type(mon) == "table" then settle(mon) end end end)
    end
    turned, out.dirty = {}, nil
  end

  -- pick: src/gen4/pick.lua's, where the player chooses among several looks
  local function choose(mon, slug, spec)
    local options = {}
    for _, c in ipairs(F.choices(mon, slug) or {}) do
      options[#options + 1] = { label = c.rule and (c.rule.label or c.rule.form) or spec.base or "Its own form",
        note = c.rule and c.rule.note or spec.baseNote, current = c.current, rule = c.rule,
        page = c.rule and c.rule.page or spec.basePage, key = c.rule and c.rule.formKey or F.baseKeyOf(mon) }
    end
    if not options[1] then return false end
    return out.pick.list({ title = spec.title, style = spec.style, heading = spec.heading, kicker = spec.kicker,
      folio = spec.folio, mon = mon, options = options })
  end
  function out.use(slug, ctx)
    local mon = ctx.target
    if not keyOf(mon) then return "failed", { opts.Forms.NO_EFFECT } end
    local was, item, ok, text, shown, taken = opts.speciesOf(mon), F.items[slug] or {}, nil, nil, false, nil
    if out.pick and item.choose then shown, taken = choose(mon, slug, item.choose) end
    if shown then
      if not taken or taken.current then return "failed", { "It stays as it is." } end
      ok, text = F.choose(mon, slug, taken.rule)
    else ok, text = F.use(mon, slug, { party = ctx.game.player.party }) end
    if not ok then return "failed", { opts.mixedCase and text:find("^It needs") and Kept.plain(text) or text } end
    if out.used then out.used(ctx, mon) end
    local now = opts.speciesOf(mon)
    if out.pick and now ~= was then
      local rule = F.byForm[now]
      out.pick.show(was, now, rule or F.byForm[was], rule ~= nil, { mon = mon, cry = now })
    end
    return kept[slug] and "kept" or "consumed", { text }
  end
  -- a row with nothing left in it goes
  local function tidy()
    local all = store()
    for key, row in pairs(all) do if type(row) ~= "table" or next(row) == nil then all[key] = nil end end
  end
  function out.tick()
    local p = opts.player()
    if not (p and p.party) then return 0 end
    settleAll(p)
    F.lookAll(p.party)
    return F.mute(F.tickAll, p.party)
  end
  function out.reload()
    local p = opts.player()
    if p and p.party then out.loaded(p) end
  end
  function out.boxed(list) return F.keep(list or {}) end
  function out.leave(mon)
    local partner = F.fused(mon)
    if partner then
      host.bag(mon).fused = nil
      tidy()
    end
    return partner
  end
  function out.locked(mon, slug)
    local base = slug and F.baseKeyOf(mon)
    for _, rule in ipairs(base and F.byBase[base] or {}) do
      if rule.change.held == slug then return true end
    end
    return false
  end
  function out.loaded(p)
    settleAll(p, true)
    opts.sweep(p, out.boxed)
    local fused, waiting = {}, false
    for _, row in pairs(store()) do waiting = waiting or type(row) == "table" and row.fused ~= nil end
    if waiting then
      opts.each(p, function(mon)
        local rule = F.formRule(mon)
        if rule and rule.change.fuse and keyOf(mon) then fused[keyOf(mon)] = true end
      end)
      for key, row in pairs(store()) do
        if type(row) == "table" and type(row.fused) == "table" and not fused[key] and opts.receive(p, row.fused) then
          row.fused = nil
        end
      end
    end
    tidy()
    out.tick()
  end
  return out
end

-- the party every few steps, and wherever something may have changed. events: this mod's.
function Kept.watch(forms, events, log)
  local steps, offs = 0, {}
  local function on(name, run)
    offs[#offs + 1] = events:on(name, function(ev)
      local ok, err = pcall(run, ev)
      if not ok then log:warn("form changes: %s: %s", name, tostring(err)) end
    end)
  end
  on("save.loaded", forms.reload)
  for _, name in ipairs({ "map.entered", "battle.ended" }) do on(name, forms.tick) end
  on("world.stepped", function()
    steps = steps + 1
    if steps % 4 == 0 then forms.tick() end
  end)
end

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- HeartGold / SoulSilver. opts: Forms, data, mod, game, keyOf, battle, name, items (src/gen4/items.lua's), events,
-- require, log. Returns Kept.new's table, a function that ends it, and the hub: `asks`, what may change someone
-- before the battle goes on, and `become`.
function Kept.install(opts)
  local require, game = opts.require, opts.game
  local cart = game.cart
  local Evolution, Forms = require("src.core.game4.Evolution"), require("src.core.game4.Forms")
  local Storage, Holding = require("src.core.game4.boxes.Storage"), require("src.core.game4.battle.Holding")
  local Roster, Treat = require("src.core.game4.battle.Roster"), require("src.core.game4.field.Treat")
  local Entry, Residual = require("src.core.game4.battle.Entry"), require("src.core.game4.battle.Residual")
  local Data, Stats = require("src.core.game4.battle.Data"), require("src.core.game4.battle.Stats")
  local Identity = require("src.core.game4.Identity")
  local hub = Forms.__ndxForms
  if not hub then
    hub = { asks = {} }
    -- called wherever a Pokémon gets another item or loses it
    wrap(Forms, "held", function(original)
      return function(cart, record)
        local scene = original(cart, record)
        if hub.on then hub.on.F.mute(hub.on.F.sync, record) end
        return scene
      end
    end)
    wrap(Storage, "move", function(original)
      return function(self, ...)
        local result = original(self, ...)
        if hub.on then hub.on.boxed(self.p.box) end
        return result
      end
    end)
    -- the partner of a fused one takes its place
    wrap(Storage, "release", function(original)
      return function(self, place)
        local partner = hub.on and self:at(place) and hub.on.leave(self:at(place))
        local result = original(self, place)
        if partner then
          if place >= Storage.party then
            table.insert(self.p.party, math.min(place - Storage.party + 1, #self.p.party + 1), partner)
          else
            local at = self.active * Storage.capacity + place + 1
            Storage.rest(self, partner)
            partner.pcSlot, self.slots[at] = at, partner
            table.insert(self.p.box, partner)
          end
          hub.sync(self.p)
        end
        return result
      end
    end)
    -- a wild one comes in the look its personality gives it
    wrap(require("src.core.game4.battle.Modes"), "wild", function(original)
      return function(cart, player, species, level, onEnd, how)
        if hub.on and player and hub.on.F.lookBy[species] then
          local id = how and how.id or require("src.core.game4.battle.Shiny").identity(cart, player, species, nil, not (how and how.shiny))
          local look, with = hub.on.born(species, { pid = id.pid }), {}
          for key, value in pairs(how or {}) do with[key] = value end
          with.id = id
          if look ~= species then species, id.gender = look, Identity.gender(cart, look, id.pid) end
          how = with
        end
        return original(cart, player, species, level, onEnd, how)
      end
    end)
    wrap(Holding, "fixed", function(original)
      return function(mon, id) return original(mon, id) or hub.on and hub.on.holds(mon, id) or false end
    end)
    -- Zygarde completes itself after a turn's end, once nobody is busy, with the engine's own change of shape
    wrap(Residual, "steps", function(original)
      return function(b)
        local steps = original(b)
        return function()
          local event = steps()
          if event == nil and hub.on then
            for _, mon in ipairs(b:mons()) do
              mon.volatile.ndxWhole = mon.hp > 0 and mon.hp * 2 <= mon.maxHp and not mon.volatile.original
                and hub.on.completes(mon.species) or nil
            end
          end
          return event
        end
      end
    end)
    wrap(Entry, "steps", function(original)
      -- An ask puts what it wants done in a list, as functions that do it and return the event to show (or
      -- nothing). The list may be thrown away unread, so asking changes nothing.
      return function(b)
        local waiting, steps = {}, nil
        if hub.on then for _, ask in ipairs(hub.asks) do ask(b, waiting) end end
        if not waiting[1] then return original(b) end
        return function()
          while waiting[1] do
            local event = table.remove(waiting, 1)()
            if event then return event end
          end
          -- the Ability of what somebody has become counts
          steps = steps or original(b)
          return steps()
        end
      end
    end)
    wrap(Treat, "run", function(original)
      return function(self)
        hub.treat = self
        return original(self)
      end
    end)
    Forms.__ndxForms = hub
  end
  hub.sync = Roster.sync
  function hub.who(b, mon)
    return (b:isAlly(mon) and "" or b.trainer and "The foe’s " or "The wild ") .. mon.name
  end
  -- mon: one in a battle, which becomes `species` for the rest of it. keeps: it keeps its types and Ability,
  -- or "ability", only that. -> what it looked like until now
  function hub.become(b, mon, species, keeps)
    local was, look = mon.species, Forms.look(mon.species, Forms.of(mon))
    local side, slot = b:position(mon)
    local record = side == 1 and b:controls(1, slot) == "player" and b:recordAt(1, slot)
    local fresh = Data.mon(cart, species, 1, nil, {}, 0)
    mon.species, mon.form, mon.weight = species, nil, fresh.weight
    if keeps ~= true and not mon.ndxTera then
      mon.primary, mon.secondary, mon.volatile.born = fresh.primary, fresh.secondary, nil
    end
    if not keeps then
      mon.ability, mon.secondAbility = fresh.ability, fresh.secondAbility
      mon.volatile.known, mon.volatile.ndxEntered = nil, nil
    end
    local hp, max = mon.hp, mon.maxHp
    Stats.count(cart, mon, mon.ivs or mon.iv, mon.evs, Identity.nature(mon))
    if mon.tricked then mon.attack, mon.defense = mon.defense, mon.attack end -- Power Trick
    mon.hp = hp + mon.maxHp - max
    hub.on.turns(record or nil, was, keeps)
    return look
  end
  local function forget(record, i)
    local key = tostring(record.moves[i])
    if record.pp then record.pp[key] = nil end
    if record.ppUps then record.ppUps[key] = nil end
  end
  local function at(record, n)
    for i, id in ipairs(record.moves or {}) do if id == n then return i end end
  end
  local function put(record, i, n)
    record.moves[i], record.pp = n, record.pp or {}
    record.pp[tostring(n)] = cart:member("a/0/1/1", n):byte(7)
  end
  local forms = Kept.new({ Forms = opts.Forms, data = opts.data, mod = opts.mod, name = opts.name, keyOf = opts.keyOf, battle = opts.battle,
    player = function() return game.player end,
    speciesOf = function(record) return record.species end,
    setSpecies = function(record, species)
      record.form = nil
      Evolution.change(cart, game.player, record, species)
      return true
    end,
    turn = function(record, species)
      record.species = species
      if record.maxHp then record.maxHp = Roster.mon(cart, record).maxHp end
    end,
    sweep = function(p, visit)
      visit(p.box or {})
      if opts.more then opts.more(function(record) visit({ record }) end) end
    end,
    changed = function(record) Evolution.register(game.player, record.species, record) end,
    looks = opts.looks, gender = function(record, species) record.gender = Identity.gender(cart, species, record.pid) end,
    held = function(record)
      local item = opts.items.byNumber[record.item]
      return item and item.slug
    end,
    moves = {
      knows = function(record, n) return at(record, n) ~= nil end,
      moveCount = function(record) return #(record.moves or {}) end,
      forget = function(record, n)
        local i = at(record, n)
        if i then forget(record, i); table.remove(record.moves, i) end
      end,
      learn = function(record, n)
        if #record.moves >= 4 then return false end
        put(record, #record.moves + 1, n)
        return true
      end,
      replace = function(record, from, to)
        local i = at(record, from)
        if i then forget(record, i); put(record, i, to) end
      end,
    },
    each = function(p, visit)
      local seen = {}
      local function walk(t)
        if seen[t] then return end
        seen[t] = true
        if type(t.species) == "number" and t.pid then return visit(t) end
        for _, value in pairs(t) do if type(value) == "table" then walk(value) end end
      end
      for key, value in pairs(p) do
        if key ~= "modData" and key ~= "meta" and type(value) == "table" then walk(value) end
      end
    end,
    receive = function(p, record)
      if #p.party < 6 then p.party[#p.party + 1] = record
      elseif #p.box < 540 then
        record.pcSlot = nil
        Storage.rest({ cart = cart, p = p }, record)
        p.box[#p.box + 1] = record
      else return false end
      Roster.sync(p)
      return true
    end })
  function forms.holds(mon, id)
    local item = opts.items.byNumber[id]
    return item ~= nil and item.slug ~= nil and forms.locked({ species = mon.species }, item.slug)
  end
  -- a partner that left the party moved the others up: the menu follows the one it is about
  function forms.used(_, record)
    local treat = hub.treat
    if not (treat and treat.record == record and treat.party) then return end
    for i, other in ipairs(game.player.party) do
      if other == record then treat.index, treat.party.cursor = i, i end
    end
    treat.party:refresh()
  end
  hub.asks = { function(b, waiting)
    for _, mon in ipairs(b:mons()) do
      if mon.volatile.ndxWhole and mon.hp > 0 then
        waiting[#waiting + 1] = function() return { mon = mon, message = { text = "You sense the presence of many!" } } end
        waiting[#waiting + 1] = function()
          local species = mon.volatile.ndxWhole
          mon.volatile.ndxWhole = nil
          return { mon = mon, value = hub.become(b, mon, species, true),
            message = { id = 721, text = hub.who(b, mon) .. " transformed into its Complete Forme!" } }
        end
      end
    end
  end }
  hub.on = forms
  Kept.watch(forms, opts.events, opts.log)
  return forms, function() if hub.on == forms then hub.on, hub.treat, hub.asks = nil, nil, {} end end, hub
end

return Kept
