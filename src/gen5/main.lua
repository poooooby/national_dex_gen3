-- Black and White (beta), on mod API 3. main.lua hands over here before anything of the other games
-- loads. The species, their evolutions and the public calls are HeartGold's own files (src/gen4/) with
-- Black's numbers (cartridge.lua). The engine takes new species on Black and nothing else: new items, the
-- Fairy type and new moves come through patches of ours (items.lua, fairy.lua, moves.lua with
-- move_effects.lua and battle_rules.lua). DEVELOPMENT.md "Black and White".
return function(mod, loadSibling)
  local function read(path) return loadSibling(mod, path) end
  local Species, Cartridge = read("src/gen4/species.lua"), read("src/gen5/cartridge.lua")
  local game = mod.game
  -- the options that do something here
  local WORKING = { modern_moves = true, type_badges = true, stat_hints = true, megas = true,
    z_moves = true, terastal = true, gimmick_look = true, register_owned = true, type_hints = true,
    modern_rules = true, move_updates = true, unlock_national = true, big_pc = true }
  local rows = {}
  for _, row in ipairs(read("options.lua") or {}) do
    -- (as many Boxes as each of these games shows)
    if row.key == "big_pc" then
      row.description = "40 PC Boxes (1200 Pokemon) instead of 24. Turning it off hides Boxes 25-40; the Pokemon in them are kept in your save and come back when you turn it on again."
    end
    if WORKING[row.key] then rows[#rows + 1] = row end
  end
  pcall(function() mod.options:define(rows) end)
  local function on(key) return mod.options:get(key) ~= false end
  local powers -- (the power-ups, once the session has them)
  if not (Species and Cartridge and game and game.cart) then
    mod.log:error("the Black and White beta could not start")
    return
  end
  local okEngine, Records = pcall(function()
    -- the engine that takes new species there, 0.4.31
    if not require("src.core.game5.Species").FIRST then error("it takes no new species", 0) end
    return require("src.world.game5.Records")
  end)
  if not okEngine then
    mod.log:error("the Black and White beta needs a newer engine: %s", tostring(Records))
    return
  end
  local badges, hints, typeHints = on("type_badges"), on("stat_hints"), on("type_hints")
  local modern, unlocked, updates = on("modern_rules"), on("unlock_national"), nil
  -- a part that fails must not take the others with it
  local function part(what, run)
    local ok, err = pcall(run)
    if not ok then mod.log:error("the Black and White beta has no %s: %s", what, tostring(err)) end
    return ok
  end

  local ids, itemNames = {}, {}
  function ids:name(kind, n) return Records.name(game, kind, n) end
  function ids:id(kind, id) return Records.number(game, kind, id) end
  for n = 1, 626 do
    local id = ids:name("item", n)
    if id then itemNames[(id:gsub("_", ""))] = itemNames[(id:gsub("_", ""))] or id end
  end
  -- the items the cartridge lacks, before the species whose evolutions name them
  local items, itemsHub, registry
  -- the Dynamax marks and items, and the Exp. Candies: what Max Raids gives
  local more, dynamax, ExpCandies = {}, nil, read("src/exp_candies.lua")
  part("Dynamax marks", function()
    local Marks, Candies = read("src/gen4/dynamax.lua"), read("src/gen4/exp_candies.lua")
    local list, own = {}, nil
    own = Marks.new({ Dynamax = read("src/dynamax.lua"), data = read("data/dynamax.lua"), mod = mod,
      name = function(mon) return game.battle:label(mon) end,
      speciesOf = function(mon) return type(mon.id) == "number" and mon.id or mon.species end,
      row = function(slot)
        local row = registry and registry.bySlot[slot]
        return row and { id = row.id, baseDex = row.baseDex or row.dex, form = row.baseSpecies ~= nil }
      end })
    for _, item in ipairs(Marks.items(own, { Inventory = require("src.core.game5.Inventory"),
      effects = mod.content.item_effects, path = mod.path })) do
      item.sold = item.id ~= "DYNAMAX_CRYSTAL"
      list[#list + 1] = item
    end
    for _, item in ipairs(Candies.items(ExpCandies)) do list[#list + 1] = item end
    mod.events:on("session.ending", read("src/gen5/summary.lua").install({ Dynamax = own, path = mod.path,
      Look = read("src/dynamax_summary.lua"), require = require,
      tera = function(mon, x, y) if powers and on("terastal") then powers.teraIcon(mon, x, y) end end }))
    more, dynamax = list, own
  end)
  -- the items that change a form; what they do is known once the species are
  local Kept, changes, forms = read("src/gen4/forms.lua"), read("data/form_changes.lua"), nil
  part("form items", function()
    local list = Kept.items({ data = changes, effects = mod.content.item_effects, path = mod.path,
      use = function(slug, ctx) return forms.use(slug, ctx) end })
    for _, item in ipairs(list) do more[#more + 1] = item end
  end)
  -- the Mega Stones and what goes with them
  local Gimmicks, power = read("src/gen4/gimmicks.lua"), read("data/gimmicks.lua")
  part("Mega Stones", function()
    local badgesOf = {}
    for _, machine in ipairs(read("data/vending.lua")) do if machine.id == "power" then badgesOf = machine.badges end end
    local zNames = {}
    for _, row in ipairs(read("data/gen12/api/moves.lua")) do zNames[row.n] = row.name end
    for _, item in ipairs(Gimmicks.items({ data = power, path = mod.path, badges = badgesOf,
      move = function(n) return zNames[n] end, effects = mod.content.item_effects,
      shard = function(item, ctx)
        local p, Bag = ctx.game.player, require("src.core.game5.Inventory")
        return powers.useShard(ctx.target, item, Bag.count(p, item.index), function(n) Bag.remove(p, item.index, n) end)
      end,
      name = function(id) return Gimmicks.title((id:gsub("_.*", ""))) end })) do more[#more + 1] = item end
  end)
  -- the training items, the same way (the feathers are the cartridge's own)
  local Training, training, pick = read("src/gen4/training.lua"), nil, nil
  part("training items", function()
    Training.hub(require)
    for _, item in ipairs(Training.items({ data = read("data/training.lua"), forms = changes, vending = read("data/vending.lua"),
      effects = mod.content.item_effects, path = mod.path, skip = { feather = true },
      use = function(item, ctx) return training.use(item, ctx) end })) do more[#more + 1] = item end
  end)
  -- the Beast Ball and the Charms (the Dream Ball is the cartridge's own)
  local Balls, Charms = read("src/gen4/balls.lua"), read("src/gen4/charms.lua")
  part("Balls and Charms", function()
    local data = read("data/training.lua")
    for _, item in ipairs(Balls.items({ data = data, vending = read("data/vending.lua"), path = mod.path })) do more[#more + 1] = item end
    for _, item in ipairs(Charms.items({ data = data, path = mod.path })) do more[#more + 1] = item end
  end)
  local Held = read("src/gen5/held.lua")
  part("newer items", function()
    local List = read("src/gen4/items.lua")
    local hub, close = read("src/gen5/items.lua").open({ owner = mod.id, game = game, events = mod.events,
      require = require })
    if not hub then return end
    mod.events:on("session.ending", close)
    local font = require("src.core.game5.Font").new(game.cart)
    items = List.register({ items = mod.content.items, names = itemNames, rows = read("data/items.lua"),
      held = read("data/held_items.lua"), more = more, plain = Kept.plain,
      vending = read("data/vending.lua"), wrap = function(text, width) return font:wrap(text, width) end, log = mod.log })
    hub.sold, hub.soldHeld, hub.soldPower, itemsHub = items.sold, items.soldHeld, items.soldPower, hub
    hub.paint = List.painter({ items = items, cells = read("data/item_icons.lua"), path = mod.path, log = mod.log })
    mod.log:info("Black and White beta: %d evolution items, %d held items", #items.list, #items.held)
  end)
  part("themed Marts", function()
    if not items then return end
    local _, close = read("src/gen4/marts.lua").install({ rule = read("src/gimmick_marts.lua"),
        towns = read("data/gimmick_marts.lua"), data = read("data/ds_marts.lua"), vending = read("data/vending.lua"),
        items = items.soldPower, version = game.version, game = game, require = require })
    mod.events:on("session.ending", close)
  end)
  local fairy
  part("Fairy type", function()
    local Type = read("src/gen5/fairy.lua")
    mod.events:on("session.ending", Type.open({ game = game, require = require, tiles = read("src/gen5/items.lua").tiles })
      or function() end)
    fairy = read("src/gen4/fairy.lua").install({ content = mod.content, ids = ids, data = read("data/types.lua"),
      last = Cartridge.last, path = mod.path, known = true, log = mod.log })
  end)
  local battle -- what the newer abilities need of the moves
  -- the moves before the species, whose learnsets name them
  part("newer moves", function()
    local Moves, BattleRules = read("src/gen5/moves.lua"), read("src/gen5/battle_rules.lua")
    local hub, close = Moves.open({ owner = mod.id, game = game, events = mod.events, require = require,
      eachMon = read("src/gen5/items.lua").eachMon })
    if not hub then return end
    mod.events:on("session.ending", close)
    local types = {}
    for n, name in pairs(Records.types) do types[name] = n end
    if not fairy then types.FAIRY = nil end
    local Font = require("src.core.game5.Font")
    local font, small = Font.new(game.cart), Font.new(game.cart, 2)
    local K = BattleRules.questions({ require = require, fairy = types.FAIRY or types.NORMAL,
      STAT = Moves.STAT, STATS = Moves.STATS,
      slotOf = function(id) return registry and registry.byId[id] and registry.byId[id].slot end })
    local effects = read("src/gen5/move_effects.lua")(K)
    local moves = Moves.install({ cart = game.cart, ids = ids, moves = mod.content.moves, read = read, log = mod.log,
      wrap = function(text, width) return font:wrap(text, width) end, width = function(text) return small:width(text) end,
      types = types, entry = effects.entry, facts = read("src/gen4/move_facts.lua"), look = read("src/gen4/moves.lua").look,
      plain = read("src/gen4/moves.lua").plain })
    moves.on.K, moves.on.effects = K, effects
    -- the cartridge's own moves and items that the engine shows but doesn't do
    local CartRules, CartItems, CartMoves = read("src/gen5/cart_rules.lua"), read("src/gen5/cart_items.lua"), read("src/gen5/cart_moves.lua")
    part("the cartridge's own moves", function()
      CartRules.extend(K, { require = require, battle = function() return game.battle end, snatch = moves.on.snatch, gravity = moves.on.gravity,
        settles = function(...) local on = moves.on.abilities return on == nil or on.R.settles(...) end })
      CartItems.extend(K)
      local entries, left = CartMoves.gaps(CartMoves.entries(K, effects, { count = Moves.LAST,
          known = function(n) return n <= Moves.LAST or moves.byNumber[n] ~= nil end, sharp = CartMoves.sharp(game.cart, Moves.LAST) }),
        function(n) return game.battle:move(n).effect end, CartMoves.source(require))
      for n, entry in pairs(entries) do moves.on.entries[n] = moves.on.entries[n] or entry end
      moves.on.cart = true
      mod.events:on("battle.ended", function() require("src.core.game5.battle.Rules").__ndxMoves.over(game.battle) end)
      if left > 0 then mod.log:info("Black and White beta: %d of the cartridge's moves are the engine's by now", left) end
    end)
    local okLook, lookErr = pcall(function()
      local player, close = read("src/gen4/ess_anims.lua").black({ Core = read("src/ess_core.lua"), data = read("data/ess_anims.lua"), read = read, mod = mod,
        log = mod.log, game = game, require = require, byNumber = moves.byNumber, zmoves = read("data/gimmicks.lua").zmoves })
      K.anims = player
      mod.events:on("session.ending", close)
    end)
    if not okLook then mod.log:error("the Black and White beta could not start its move animations: %s", tostring(lookErr)) end
    if items then
      K.held = Held.new({ K = K, rows = read("data/held_items.lua"), byNumber = items.byNumber, types = types,
        sound = moves.on.sound, punch = moves.on.punch, powder = moves.on.powder, paradox = read("src/gen4/paradox.lua"),
        dexOf = function(slot)
          local row = registry and registry.bySlot[slot]
          return row and (row.baseDex or row.dex) or slot
        end })
      moves.on.held = K.held
    end
    local Abilities = read("src/gen5/abilities.lua")
    mod.events:on("session.ending", BattleRules.install(require, moves.on, function(hub, need, wrap)
      Held.build(hub, need, wrap)
      CartRules.build(hub, need, wrap)
      CartItems.build(hub, need, wrap)
    end, Abilities.build))
    K.floats = require("src.core.game5.battle.Rules").__ndxMoves.floats
    battle = { Abilities = Abilities, on = moves.on, types = types }
    mod.log:info("Black and White beta: %d moves", #moves.list)
  end)
  local ok = part("species", function()
    local Font = require("src.core.game5.Font")
    local font, small = Font.new(game.cart), Font.new(game.cart, 2)
    registry = Species.install({ cartridge = Cartridge, cart = game.cart, ids = ids,
      machines = Cartridge.machines(game.cart), itemNames = itemNames, pokemon = mod.content.pokemon, wildItems = read("data/wild_items.lua"),
      fairy = fairy ~= nil,
      modern = on("modern_moves"), log = mod.log, read = read,
      -- the HP box has 64 pixels up to the gender sign
      fits = function(name) return small:width(name) <= 62 end,
      wrap = function(text, width) return font:wrap(text, width) end,
      message = function(bank, line) return game.text:get(bank, line) end })
  end)
  if not ok then return end
  part("newer abilities", function()
    if not battle then return end
    local Shared, Abilities = read("src/gen4/abilities.lua"), battle.Abilities
    local rows, font = read("data/gen12/api/moves.lua"), require("src.core.game5.Font").new(game.cart)
    local flags = read("data/move_flags.lua")
    local R = Abilities.trim(read("src/gen4/ability_rules.lua")({ api = read("data/gen12/api/abilities.lua"),
      defs = read("data/abilities.lua").defs, moves = rows, flags = flags,
      traits = read("data/ability_flags.lua"), native = Abilities.NATIVE }))
    Shared.words(game.cart, R, { 182, 183 }, Cartridge.abilities, function(text, width) return font:wrap(text, width) end, 148)
    local own, names = registry.abilities(R), {}
    for name, n in pairs(battle.types) do if name ~= "FAIRY" or n ~= battle.types.NORMAL then names[n] = name end end
    battle.on.abilities = { R = R, own = function(id) return own[id] end, types = battle.types, typeNames = names,
      added = Shared.added(rows, flags), reflects = Shared.flagged(rows, "reflectable") }
    for id in pairs(game.battle.data.species) do game.battle.data.species[id] = nil end
    mod.events:on("battle.ended", function() Abilities.over(game.battle) end)
  end)
  local function speciesNumber(id) return registry.byId[id] and registry.byId[id].slot or ids:id("species", id) end
  part("training", function()
    if not items then return end
    local close
    local picture = read("src/gen5/pictures.lua").new(game, require)
    pick, close = read("src/gen4/pick.lua").new({ mod = mod, read = read, game = game, require = require, generation = 5,
      picture = picture.pokemon, cry = function(species) if game.audio then game.audio:cry(species) end end })
    mod.events:on("session.ending", close)
    training, close = Training.black({ Core = read("src/training/core.lua"), mod = mod, forms = changes, pick = pick, game = game,
      name = function(mon) return game.battle:label(mon) end, require = require, numberOf = speciesNumber,
      R = battle and battle.on.abilities and battle.on.abilities.R, each = read("src/gen5/items.lua").eachMon })
    mod.events:on("session.ending", close)
    mod.events:on("save.loaded", function() if game.player then training.loaded(game.player) end end)
  end)
  local dex, boxes
  part("Bigger PC", function()
    local close
    boxes, close = read("src/gen4/big_pc.lua").black({ mod = mod, game = game, require = require,
      enabled = function() return on("big_pc") end })
    mod.events:on("session.ending", close)
  end)
  part("Balls, Charms or Register Owned", function()
    dex = read("src/gen4/dex.lua").new({ game = game, reg = registry, last = Cartridge.last,
      key = require("src.core.game5.Species").key, species = function(mon) return mon.id end,
      register = require("src.core.game5.Party").register, events = mod.events,
      each = function(p, visit)
        read("src/gen5/items.lua").eachMon(p, visit)
        if boxes then boxes.each(visit) end
      end,
      enabled = function() return on("register_owned") end })
    if not items then return end
    mod.events:on("session.ending", Balls.install({ Balls = read("src/balls.lua"), items = items, require = require,
      generation = 5, baseOf = function(id) return ids:id("item", id) end,
      dexOf = function(slot)
        local row = registry.bySlot[slot]
        return row and (row.baseDex or row.dex) or slot
      end }))
    local charms, close = Charms.install({ Charms = read("src/charms.lua"), data = read("data/training.lua"), items = items,
      mod = mod, game = game, require = require, generation = 5, count = dex.count })
    mod.events:on("session.ending", close)
    Gimmicks.watch(charms, { mod = mod, game = game, free = function()
      return game.mode == "field" and not game.script and not game.motion
    end })
  end)
  part("breeding and what a battle leaves", function()
    mod.events:on("session.ending", read("src/gen4/spoils.lua").black({ game = game, require = require, random = math.random, events = mod.events }))
  end)
  part("form changes", function()
    if not items then return end
    local close, hub
    local own = {}
    for _, row in ipairs(registry.battle) do own[row.slot] = speciesNumber(row.baseSpecies) end
    forms, close, hub = read("src/gen5/forms.lua").install({ Kept = Kept, Forms = read("src/forms/core.lua"), data = changes,
      mod = mod, game = game, items = items, eachMon = read("src/gen5/items.lua").eachMon, events = mod.events,
      require = require, log = mod.log, battle = own, keyOf = speciesNumber,
      looks = read("data/form_looks.lua"), more = function(visit) if boxes then boxes.each(visit) end end })
    mod.events:on("session.ending", close)
    forms.pick = pick
    mod.log:info("Black and White beta: %d form changes", #forms.F.rules)
    if not battle then return end
    local abilities = battle.on.abilities
    if abilities then
      local R = abilities.R
      abilities.shapes, abilities.turn = R.shapes(changes.rules, speciesNumber), hub.become
      abilities.arms, abilities.riders, abilities.dondozo = R.arms(changes.rules, speciesNumber), R.riders(speciesNumber), speciesNumber("DONDOZO")
      abilities.illusion, close = read("src/gen4/illusion.lua").black(require, {
        party = function(b, mon) return battle.on.K.party(b, mon) end,
        has = function(b, mon) return b.ndxField ~= nil and require("src.core.game5.battle.Rules").__ndxMoves.keyOf(b, mon) == "ILLUSION" end })
      mod.events:on("session.ending", close)
    end
    part("Mega Evolution", function()
      local typeNames = {}
      for name, n in pairs(battle.types) do if name ~= "FAIRY" or n ~= battle.types.NORMAL then typeNames[n] = name end end
      powers, close = read("src/gen5/power_ups.lua").start({ Gimmicks = Gimmicks, data = power, become = hub.become,
        rules = battle.on, game = game, mod = mod, read = read, require = require, option = on,
        look = function() return mod.options:get("gimmick_look") end, anims = battle.on.K and battle.on.K.anims,
        idOf = function(n) return registry.bySlot[n] and registry.bySlot[n].id or ids:name("species", n) end,
        baseOf = function(id) return registry.byId[id] and registry.byId[id].baseSpecies or id end,
        numberOf = speciesNumber, types = typeNames, nameOf = function(mon) return game.battle:label(mon) end,
        tera = dynamax.tera, setTera = dynamax.setTera, typeNumber = function(name) return battle.types[name] end,
        named = function(n) return game.battle:move(n).name end, name = function(id) return game.battle:name(speciesNumber(id)) end })
      mod.events:on("session.ending", close)
      if battle.on.abilities then
        for form, stat in pairs(power.tera.aspect) do battle.on.abilities.R.aspects[speciesNumber(form)] = stat end
      end
      mod.log:info("Black and White beta: %d Mega Evolutions", #power.megas)
    end)
  end)
  part("TMs", function()
    if not itemsHub then return end
    local font = require("src.core.game5.Font").new(game.cart)
    local tms, close = read("src/gen5/tms.lua").install({ Tms = read("src/gen4/tms.lua"), hub = itemsHub,
      list = read("data/tms.lua"),
      vending = read("data/vending.lua"), moveRows = read("data/gen12/moves.lua"),
      plain = read("src/gen4/moves.lua").plain, moves = mod.content.moves,
      items = mod.content.items, ids = ids, reg = registry, last5 = Cartridge.last, game = game, require = require,
      wrap = function(text, width) return font:wrap(text, width) end, log = mod.log })
    mod.events:on("session.ending", close)
    itemsHub.soldTms = tms.list
    mod.log:info("Black and White beta: %d TMs", #tms.list)
  end)
  part("cries", function()
    local CryArt, Looks = read("src/cry_art.lua"), read("src/gen4/looks.lua")
    local Audio = require("src.core.game5.Audio")
    local hub = Audio.__ndxLooks
    if not hub then
      hub = {}
      Looks.cries(Audio, hub, 0.85)
      Audio.__ndxLooks = hub
    end
    hub.reg, hub.pack = registry, CryArt.pack(mod, read)
    mod.events:on("session.ending", function() if hub.reg == registry then hub.reg, hub.pack = nil, nil end end)
  end)
  part("icons", function()
    local Icons = require("src.core.game5.Icons")
    local hub = Icons.__ndxLooks
    if not hub then
      hub = {}
      read("src/gen4/looks.lua").icons(Icons, "find", hub, Cartridge.last, function(_, mon) return not mon.egg and mon.id end)
      Icons.__ndxLooks = hub
    end
    hub.reg = registry
    mod.events:on("session.ending", function() if hub.reg == registry then hub.reg = nil end end)
  end)
  part("evolutions", function()
    local Conditional = read("src/conditional_evos.lua")
    local evos = read("src/gen4/evolutions.lua").register({ content = mod.content, reg = registry,
      sources = registry.sources, plain = registry.plain, Conditional = Conditional, log = mod.log,
      when = Cartridge.when, slotOf = function(id) return registry.byId[id] and registry.byId[id].slot or ids:id("species", id) end,
      cartRows = function(slot)
        if slot > Cartridge.last then return {} end
        return mod.content.pokemon:get(ids:name("species", slot)).evolutions
      end })
    mod.events:on("session.ending", read("src/gen5/evolutions.lua").install({ evos = evos, game = game,
      item = function(slug)
        local id = itemNames[(slug:upper():gsub("%W", ""))]
        return id and ids:id("item", id)
      end,
      cord = itemNames.LINKINGCORD and ids:id("item", itemNames.LINKINGCORD),
      Conditional = Conditional, events = mod.events, require = require, log = mod.log }))
    mod.log:info("Black and White beta: %d conditional evolutions", #evos.steps)
  end)
  -- after the evolutions, so that a candy is asked first whether there is one
  part("Exp. Candies", function()
    mod.events:on("session.ending", read("src/gen5/exp_candies.lua").install({ list = ExpCandies.LIST, require = require }))
  end)
  -- a change of the settings counts at once
  mod.events:on("mod.options_changed", function(ev)
    if ev.mod ~= mod.id then return end
    badges, hints, typeHints = on("type_badges"), on("stat_hints"), on("type_hints")
    modern, unlocked = on("modern_rules"), on("unlock_national")
    if updates then updates.apply() end
    registry.setModern(on("modern_moves"))
    for id in pairs(game.battle.data.species) do game.battle.data.species[id] = nil end
  end)
  part("the Pokédex's forms", function()
    local Page = read("src/gen4/dex_forms.lua")
    mod.events:on("session.ending", Page.black(require, Page.list({ DexForms = read("src/dex_forms.lua"), reg = registry,
      last = Cartridge.last, megas = read("data/gimmicks.lua").megas, hints = read("src/forms/core.lua").hints(read("data/form_changes.lua"), false, true) })))
  end)
  part("the Pokédex's habitats", function()
    mod.events:on("session.ending", read("src/gen5/dex_area.lua").install(require))
  end)
  -- after every other wrap of ours
  part("Modern Rules", function()
    if not battle then return end
    mod.events:on("session.ending", read("src/gen4/modern_rules.lua").black(require, {
      enabled = function() return modern end, powder = battle.on.powder, K = battle.on.K }))
  end)
  part("settings", function()
    local Settings, data = read("src/gen4/settings.lua"), game.battle.data
    updates = Settings.moves({ cart = game.cart, path = "a/0/2/1", at = { 4, 5, 6 }, events = mod.events,
      rows = Settings.numbers(read("data/move_updates.lua"), read("data/gen12/api/moves.lua"), 559),
      duel = require("src.core.game5.battle.Duel"), enabled = function() return on("move_updates") end,
      refresh = function(n) data.moves[n] = nil end })
    Settings.national({ game = game, events = mod.events, enabled = function() return unlocked end,
      script = { require("src.core.game5.script.Commands"), 0x01d1 } })
    Settings.row({ require = require, id = mod.id, label = "WOOBLEDEX", count = #rows, events = mod.events })
  end)
  part("type badges or Stat Hints", function()
    local typeNames, typeHint = {}, nil
    if battle then
      for name, n in pairs(battle.types) do if name ~= "FAIRY" or n ~= battle.types.NORMAL then typeNames[n] = name end end
      typeHint = read("src/gen4/type_hint.lua").black({ require = require, on = battle.on, types = battle.types, typeNames = typeNames,
        R = battle.on.abilities and battle.on.abilities.R, words = read("src/effect_hint.lua").words,
        enabled = function() return typeHints end })
    end
    mod.events:on("session.ending", read("src/gen5/battle_ui.lua").install({ require = require,
      Badges = read("src/type_badges.lua"), Hints = read("src/stat_hints.lua"),
      badges = function() return badges end, hints = function() return hints end,
      typeHint = typeHint and typeHint.forFoe, mark = powers and powers.mark }))
  end)
  part("API", function()
    local Exports, Gauge = read("src/gen4/exports.lua"), require("src.core.game5.battle.Gauge")
    read("src/api.lua")(mod, { moves = Exports.moves(read("data/moves.lua")), formLabel = read("src/dex_forms.lua").label,
      registerOwned = function() return dex and dex.sweep() or 0 end,
       species = Species.records(registry, registry.sorted),
      forms = Species.records(registry, registry.forms), bridges = Species.bridges(registry), dynamax = dynamax })
    mod.exports.expCandies = items and items.byNumber[ExpCandies.ids.EXP_CANDY_XS] and ExpCandies.ids or nil
    -- the calls that have nothing behind them here (a caller tests by presence)
    local KEEP = { apiVersion = true, isActive = true, provider = true, listSpecies = true, slotOf = true,
      idOfSlot = true, baseDexOf = true, listForms = true, formsOf = true, evolutionsOf = true,
      dynamax = true, expCandies = true, moveExtra = true, moveRule = true, registerOwned = true, formLabel = true }
    for name in pairs(mod.exports) do if not KEEP[name] then mod.exports[name] = nil end end
    mod.exports.generation = function() return 5 end
    -- what exists in a battle only (Mega Evolutions and the like): { { id, slot, baseSpecies }, ... }. The registry
    -- lists them as species, so whoever picks from it leaves these out.
    mod.exports.listBattleForms = function() return Species.battleForms(registry) end
    local PowerBattle = require("src.core.game5.Battle")
    Exports.add(mod.exports, { Api = powers and read("src/gimmicks/api.lua"), Core = read("src/gimmicks/core.lua"), data = power,
      powers = function() return powers end, party = function() return game.player and game.player.party end,
      power = powers and function() return PowerBattle.__ndxPower end,
      battler = function(mon) return not mon.egg and mon or nil end,
      facts = function(n) return powers.opts.move(game.battle, { id = n }) end,
      setTera = function(mon, kind) return dynamax.setTera(mon, kind) end,
      formItems = changes.items, trainingItems = read("data/training.lua").items, forms = forms, training = training, boxes = boxes,
      hud = function() return Gauge.__ndxBattle end, battle = function() return game.battle end,
      field = battle and Exports.blackField(battle.on.K, battle.on.effects.TERRAINS) })
  end)
  part("achievements", function()
    read("src/gen4/achievements.lua").install({ mod = mod, Achievements = read("src/achievements.lua"),
      data = read("data/achievements.lua"), all = read("data/species/forms.lua"), reg = registry,
      last = Cartridge.last, key = require("src.core.game5.Species").key, game = game })
  end)
  mod.log:info("Black and White beta: %d species, %d forms", #registry.sorted, #registry.forms)
end
