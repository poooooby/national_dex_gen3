-- HeartGold and SoulSilver (beta), on mod API 3. main.lua hands over here before anything of the
-- other games loads; none of it runs on a DS game. DEVELOPMENT.md "HeartGold and SoulSilver".
-- the types by the cartridge's numbers; 9 is its "???"
local TYPES = { [0] = "NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL",
  [10] = "FIRE", [11] = "WATER", [12] = "GRASS", [13] = "ELECTRIC", [14] = "PSYCHIC", [15] = "ICE", [16] = "DRAGON",
  [17] = "DARK" }
return function(mod, loadSibling)
  local Species = loadSibling(mod, "src/gen4/species.lua")
  local Saves = loadSibling(mod, "src/gen4/saves.lua")
  local Moves, MoveEffects = loadSibling(mod, "src/gen4/moves.lua"), loadSibling(mod, "src/gen4/move_effects.lua")
  local Abilities = loadSibling(mod, "src/gen4/abilities.lua")
  local BattleRules, Held = loadSibling(mod, "src/gen4/battle_rules.lua"), loadSibling(mod, "src/gen4/held.lua")
  local Looks = loadSibling(mod, "src/gen4/looks.lua")
  local Fairy, Items = loadSibling(mod, "src/gen4/fairy.lua"), loadSibling(mod, "src/gen4/items.lua")
  local Evolutions = loadSibling(mod, "src/gen4/evolutions.lua")
  local Api, Exports = loadSibling(mod, "src/api.lua"), loadSibling(mod, "src/gen4/exports.lua")
  local BattleUi = loadSibling(mod, "src/gen4/battle_ui.lua")
  local Badges, Hints = loadSibling(mod, "src/type_badges.lua"), loadSibling(mod, "src/stat_hints.lua")
  local CryArt = loadSibling(mod, "src/cry_art.lua")
  local game = mod.game
  -- the options that do something here; the DS games show them in the launcher and under OPTIONS > MODS
  local WORKING = { modern_moves = true, type_badges = true, stat_hints = true, megas = true, z_moves = true, terastal = true, gimmick_look = true,
    register_owned = true, type_hints = true,
    modern_rules = true, move_updates = true, unlock_national = true, big_pc = true }
  local rows = {}
  for _, row in ipairs(loadSibling(mod, "options.lua") or {}) do
    -- (as many Boxes as each of these games shows)
    if row.key == "big_pc" then
      row.description = "42 PC Boxes (1260 Pokemon) instead of 18. Turning it off hides Boxes 19-42; the Pokemon in them are kept in your save and come back when you turn it on again."
    end
    if WORKING[row.key] then rows[#rows + 1] = row end
  end
  pcall(function() mod.options:define(rows) end)
  local function on(key) return mod.options:get(key) ~= false end
  local powers -- (the power-ups, once the session has them)
  if not (Species and Saves and Looks and game and game.cart) then
    mod.log:error("the Gen 4 beta could not start")
    return
  end
  local okEngine, Rules, Ids, Machines = pcall(function()
    -- the engine that takes them, 0.4.27
    if not require("src.core.game4.Species").FIRST then error("it takes no new species", 0) end
    return require("src.core.game4.battle.Rules"), require("src.mods.gen4.Ids"), require("src.core.game4.Machines")
  end)
  if not okEngine then
    mod.log:error("the Gen 4 beta needs a newer engine: %s", tostring(Rules))
    return
  end
  -- Now, not once every mod is loaded: a mod that loads after this one finds them in the registry.
  local registry
  local badges, hints, typeHints = on("type_badges"), on("stat_hints"), on("type_hints")
  local modern, unlocked, updates = on("modern_rules"), on("unlock_national"), nil
  local function read(path) return loadSibling(mod, path) end
  local font = require("src.core.game4.Font").new(game.cart, 1)
  local function wrap(text, width) return font:wrap(text, width) end
  local ids, itemNames, items = Ids.of(game.cart), {}, nil
  for _, id in pairs(ids.names.item) do itemNames[(id:gsub("_", ""))] = id end
  local fairy = Fairy.install({ content = mod.content, ids = ids, data = read("data/types.lua"),
    last = Species.HEARTGOLD.last, path = mod.path, log = mod.log })
  local function monName(record)
    if record.nickname and record.nickname ~= "" then return record.nickname end
    return Rules.message(game.cart, 237, record.species) or "It"
  end
  -- the Dynamax marks and items, and the Exp. Candies: what Max Raids gives
  local Marks, Candies, ExpCandies = read("src/gen4/dynamax.lua"), read("src/gen4/exp_candies.lua"), read("src/exp_candies.lua")
  local more, dynamax = {}, nil
  local okMore, moreErr = pcall(function()
    dynamax = Marks.new({ Dynamax = read("src/dynamax.lua"), data = read("data/dynamax.lua"), mod = mod, name = monName,
      row = function(slot)
        local row = registry and registry.bySlot[slot]
        return row and { id = row.id, baseDex = row.baseDex or row.dex, form = row.baseSpecies ~= nil }
      end })
    for _, item in ipairs(Marks.items(dynamax, { Inventory = require("src.core.game4.Inventory"),
      effects = mod.content.item_effects, path = mod.path })) do
      item.sold = item.id ~= "DYNAMAX_CRYSTAL"
      more[#more + 1] = item
    end
    for _, item in ipairs(Candies.items(ExpCandies)) do more[#more + 1] = item end
    mod.events:on("session.ending", Candies.install({ list = ExpCandies.LIST, require = require, name = monName }))
    mod.events:on("session.ending", Marks.install(dynamax, { require = require, path = mod.path,
      Look = read("src/dynamax_summary.lua"),
      tera = function(record, x, y) if powers and on("terastal") then powers.teraIcon(record, x, y) end end }))
  end)
  -- the items that change a form; what they do is known once the species are
  local Kept, changes, forms = read("src/gen4/forms.lua"), read("data/form_changes.lua"), nil
  local okForms, formsErr = pcall(function()
    for _, item in ipairs(Kept.items({ data = changes, effects = mod.content.item_effects, path = mod.path,
      use = function(slug, ctx) return forms.use(slug, ctx) end })) do more[#more + 1] = item end
  end)
  -- the Mega Stones and what goes with them
  local Gimmicks, power = read("src/gen4/gimmicks.lua"), read("data/gimmicks.lua")
  local function speciesNumber(id) return registry.byId[id] and registry.byId[id].slot or ids:id("species", id) end
  if okForms then
    local badgesOf = {}
    for _, machine in ipairs(read("data/vending.lua")) do if machine.id == "power" then badgesOf = machine.badges end end
    local zNames = {}
    for _, row in ipairs(read("data/gen12/api/moves.lua")) do zNames[row.n] = row.name end
    for _, item in ipairs(Gimmicks.items({ data = power, path = mod.path, badges = badgesOf,
      move = function(n) return zNames[n] end, effects = mod.content.item_effects,
      shard = function(item, ctx)
        local p, Bag = ctx.game.player, require("src.core.game4.Inventory")
        return powers.useShard(ctx.target, item, Bag.count(p, item.index), function(n) Bag.remove(p, item.index, n) end)
      end,
      name = function(id) return id:gsub("_.*", "") end })) do more[#more + 1] = item end
  end
  -- the training items, the same way
  local Training, trainingData, training = read("src/gen4/training.lua"), read("data/training.lua"), nil
  local okTraining, trainingErr = pcall(function()
    for _, item in ipairs(Training.items({ data = trainingData, forms = changes, vending = read("data/vending.lua"),
      effects = mod.content.item_effects, path = mod.path,
      use = function(item, ctx) return training.use(item, ctx) end })) do more[#more + 1] = item end
  end)
  -- the Balls and the Charms
  local Balls, Charms = read("src/gen4/balls.lua"), read("src/gen4/charms.lua")
  for _, item in ipairs(Balls.items({ data = trainingData, vending = read("data/vending.lua"), path = mod.path })) do more[#more + 1] = item end
  for _, item in ipairs(Charms.items({ data = trainingData, path = mod.path })) do more[#more + 1] = item end
  if not okMore then mod.log:error("the Gen 4 beta could not start its Dynamax marks and Exp. Candies: %s", tostring(moreErr)) end
  local okItems, itemsErr = pcall(function()
    items = Items.register({ items = mod.content.items, names = itemNames, rows = read("data/items.lua"),
      held = read("data/held_items.lua"), more = more,
      vending = read("data/vending.lua"), wrap = wrap, log = mod.log })
    mod.events:on("session.ending", Items.install({ items = items, cells = read("data/item_icons.lua"),
      path = mod.path, require = require, log = mod.log }))
    mod.log:info("Gen 4 beta: %d evolution items, %d held items", #items.list, #items.held)
  end)
  if not okItems then mod.log:error("the Gen 4 beta could not add its items: %s", tostring(itemsErr)) end
  if okItems then
    local okTowns, townsErr = pcall(function()
      local _, close = read("src/gen4/marts.lua").install({ rule = read("src/gimmick_marts.lua"),
        towns = read("data/gimmick_marts.lua"), data = read("data/ds_marts.lua"), vending = read("data/vending.lua"),
        items = items.soldPower, version = game.version, game = game, require = require })
      mod.events:on("session.ending", close)
    end)
    if not okTowns then mod.log:error("the Gen 4 beta could not stock the towns' Marts: %s", tostring(townsErr)) end
  end
  -- the moves before the species, whose learnsets name them
  local engine
  local okMoves, movesErr = pcall(function()
    local types = {}
    for n, name in pairs(TYPES) do types[name] = n end
    types.FAIRY = fairy
    engine = BattleRules.engine(require, function(id) return registry and registry.byId[id] and registry.byId[id].slot end,
      types.FAIRY or types.NORMAL)
    engine.facts = read("src/gen4/move_facts.lua")
    local moves = Moves.install({ cart = game.cart, ids = ids, moves = mod.content.moves, read = read,
      log = mod.log, wrap = wrap, types = types, engine = engine, Effects = MoveEffects })
    mod.events:on("session.ending", BattleRules.install(engine, moves.on))
    engine.types, engine.effects, engine.berries, engine.moves = types, moves.on.effects, {}, moves.on
    mod.log:info("Gen 4 beta: %d moves", #moves.list)
    local okLook, lookErr = pcall(function()
      local player, close = read("src/gen4/ess_anims.lua").heartgold({ Core = read("src/ess_core.lua"), data = read("data/ess_anims.lua"), read = read, mod = mod,
        log = mod.log, game = game, require = require, byNumber = moves.byNumber, zmoves = read("data/gimmicks.lua").zmoves })
      engine.anims = player
      mod.events:on("session.ending", close)
    end)
    if not okLook then mod.log:error("the Gen 4 beta could not start its move animations: %s", tostring(lookErr)) end
    if not items then return end
    local on, rows, evolving = moves.on, Held.rows(read("data/held_items.lua"), items), {}
    for id, row in pairs(rows) do engine.berries[id] = row.berry or nil end
    local okHeld, heldErr = pcall(Held.install, engine, { byNumber = rows, types = types, effects = on.effects,
      ours = moves.byNumber, punch = on.punch, powder = on.powder, fixed = on.fixed, paradox = read("src/gen4/paradox.lua"),
      sound = function(n) return on.sound[n] or on.cartSound[n] end,
      dexOf = function(slot)
        local row = registry and registry.bySlot[slot]
        return row and (row.baseDex or row.dex) or slot
      end,
      -- whether a species can still evolve: a row of the engine's list with a method
      evolves = function(slot)
        if evolving[slot] == nil then
          evolving[slot] = false
          local data = game.cart:member("a/0/3/4", slot)
          for at = 1, math.min(#data, 42) - 5, 6 do
            if data:byte(at) + data:byte(at + 1) > 0 and data:byte(at + 4) + data:byte(at + 5) > 0 then evolving[slot] = true end
          end
        end
        return evolving[slot]
      end }, require("src.core.game4.battle.Battle"))
    if okHeld then mod.events:on("session.ending", heldErr)
    else mod.log:error("the Gen 4 beta could not start its held items: %s", tostring(heldErr)) end
  end)
  if not okMoves then mod.log:error("the Gen 4 beta could not add its moves: %s", tostring(movesErr)) end
  local ok, err = pcall(function()
    registry = Species.install({ cartridge = Species.HEARTGOLD, cart = game.cart, ids = ids, machines = Machines,
      fairy = fairy ~= nil, itemNames = itemNames, wildItems = read("data/wild_items.lua"),
      pokemon = mod.content.pokemon, modern = on("modern_moves"), log = mod.log,
      read = read, wrap = wrap,
      message = function(bank, line) return Rules.message(game.cart, bank, line) end })
    mod.events:on("save.loading", function(ev) Saves.migrate(ev.raw, registry) end)
    Looks.words(game.cart, registry)
    local pack = CryArt and CryArt.pack(mod, function(path) return loadSibling(mod, path) end)
    mod.events:on("session.ending", Looks.install(registry, pack, require, mod.log))
  end)
  if ok and okMoves then
    local okAbilities, abilitiesErr = pcall(function()
      local rows, facts, flags = read("data/gen12/api/moves.lua"), read("data/abilities.lua"), read("data/move_flags.lua")
      local R = read("src/gen4/ability_rules.lua")({ api = read("data/gen12/api/abilities.lua"), defs = facts.defs,
        moves = rows, flags = flags, traits = read("data/ability_flags.lua"), native = {} })
      engine.abilityRules = R
      for n, key in pairs(R.key) do if n <= Species.HEARTGOLD.abilities then R.native[key] = true end end
      Abilities.words(game.cart, R, { 720, 722 }, Species.HEARTGOLD.abilities, wrap, 240)
      local own = registry.abilities(R)
      local names = {}
      for name, n in pairs(engine.types) do if n ~= engine.types.NORMAL or name == "NORMAL" then names[n] = name end end
      engine.abilityOn = { R = R, own = function(slot) return own[slot] end,
        types = engine.types, typeNames = names, effects = engine.effects, added = Abilities.added(rows, flags),
        reflects = Abilities.flagged(rows, "reflectable"),
        berry = function(id) return engine.berries[id] == true end }
      mod.events:on("session.ending", Abilities.install(engine, engine.abilityOn, require("src.core.game4.battle.Battle")))
    end)
    if not okAbilities then mod.log:error("the Gen 4 beta could not start the newer abilities: %s", tostring(abilitiesErr)) end
  end
  local pick, dex, boxes
  if ok then
    local okBoxes, boxesErr = pcall(function()
      local close
      boxes, close = read("src/gen4/big_pc.lua").heartgold({ mod = mod, game = game, require = require,
        enabled = function() return on("big_pc") end })
      mod.events:on("session.ending", close)
    end)
    if not okBoxes then mod.log:error("the Gen 4 beta could not start the Bigger PC: %s", tostring(boxesErr)) end
  end
  if ok and items and okTraining then
    okTraining, trainingErr = pcall(function()
      local Portrait, close = require("src.core.game4.battle.Portrait"), nil
      pick, close = read("src/gen4/pick.lua").new({ mod = mod, read = read, game = game, require = require, generation = 4,
        picture = function(species, mon)
          return Portrait.get(game.cart, species, false, 1, mon and mon.gender == 1 or false,
            mon ~= nil and require("src.core.game4.battle.Shiny").of(game.player, mon), "battle", mon)
        end,
        cry = function(species) if game.audio then game.audio:cry(species) end end,
        sound = function() require("src.core.game4.field.Sound").effect(game, 1510) end })
      mod.events:on("session.ending", close)
      local R = engine and engine.abilityRules
      training, close = Training.heartgold({ Core = read("src/training/core.lua"), mod = mod, forms = changes, pick = pick,
        game = game, name = monName, require = require, R = R, hidden = R and registry.hidden(R) or function() end,
        numberOf = speciesNumber })
      mod.events:on("session.ending", close)
      mod.events:on("save.loaded", function() if game.player then training.loaded(game.player) end end)
    end)
  end
  if not okTraining then mod.log:error("the Gen 4 beta could not start its training items: %s", tostring(trainingErr)) end
  if ok then
    local okDex, dexErr = pcall(function()
      local Seen, Numbers = require("src.core.game4.dex.Seen"), require("src.core.game4.Species")
      dex = read("src/gen4/dex.lua").new({ game = game, reg = registry, last = Species.HEARTGOLD.last, key = Numbers.key,
        species = function(record) return record.species end, register = Seen.catch, events = mod.events,
        enabled = function() return on("register_owned") end,
        each = function(p, visit)
          for _, record in ipairs(p.party or {}) do visit(record) end
          for _, record in ipairs(p.box or {}) do visit(record) end
          if boxes then boxes.each(visit) end
        end })
      if not items then return end
      mod.events:on("session.ending", Balls.install({ Balls = read("src/balls.lua"), items = items, require = require,
        generation = 4, baseOf = function(id) return ids:id("item", id) end,
        dexOf = function(slot)
          local row = registry.bySlot[slot]
          return row and (row.baseDex or row.dex) or slot
        end }))
      local charms, close = Charms.install({ Charms = read("src/charms.lua"), data = trainingData, items = items, mod = mod,
        game = game, require = require, generation = 4, count = dex.count })
      mod.events:on("session.ending", close)
      Gimmicks.watch(charms, { mod = mod, game = game, free = function() return game:roaming() end })
      mod.events:on("session.ending", read("src/gen4/spoils.lua").heartgold({ game = game, require = require, random = math.random }))
    end)
    if not okDex then mod.log:error("the Gen 4 beta could not start its Balls and Charms: %s", tostring(dexErr)) end
  end
  if ok and items and okForms then
    okForms, formsErr = pcall(function()
      local close, hub, battle = nil, nil, {}
      for _, row in ipairs(registry.battle) do battle[row.slot] = speciesNumber(row.baseSpecies) end
      forms, close, hub = Kept.install({ Forms = read("src/forms/core.lua"), data = changes, mod = mod, game = game,
        name = monName, items = items, events = mod.events, require = require, log = mod.log, battle = battle,
        looks = read("data/form_looks.lua"), keyOf = speciesNumber,
        more = function(visit) if boxes then boxes.each(visit) end end })
      mod.events:on("session.ending", close)
      forms.pick = pick
      mod.log:info("Gen 4 beta: %d form changes", #forms.F.rules)
      if engine and engine.abilityOn then
        local own, R = engine.abilityOn, engine.abilityRules
        own.shapes, own.turn = R.shapes(changes.rules, speciesNumber), hub.become
        own.arms, own.riders, own.dondozo = R.arms(changes.rules, speciesNumber), R.riders(speciesNumber), speciesNumber("DONDOZO")
        own.illusion, close = read("src/gen4/illusion.lua").heartgold(require, { has = function(mon)
          return engine.Abilities.__ndxAbilities.key(mon) == "ILLUSION"
        end })
        mod.events:on("session.ending", close)
      end
      local typeNames = {}
      for name, n in pairs(engine and engine.types or {}) do if name ~= "FAIRY" or n ~= engine.types.NORMAL then typeNames[n] = name end end
      local okPower, powerErr = pcall(function()
        powers, close = read("src/gen4/power_ups.lua").start({ Gimmicks = Gimmicks, data = power, hub = hub, game = game,
          mod = mod, read = read, option = on, look = function() return mod.options:get("gimmick_look") end, anims = engine and engine.anims,
          idOf = function(n) return registry.bySlot[n] and registry.bySlot[n].id or ids:name("species", n) end,
          baseOf = function(id) return registry.byId[id] and registry.byId[id].baseSpecies or id end,
          numberOf = speciesNumber, types = typeNames, nameOf = monName, tera = dynamax.tera, setTera = dynamax.setTera,
          typeNumber = function(name) return engine.types[name] end,
          named = function(n) return Rules.message(game.cart, 750, n) end,
          name = function(id) return Rules.message(game.cart, 237, speciesNumber(id)) or id end })
        mod.events:on("session.ending", close)
        for form, stat in pairs(power.tera.aspect) do
          engine.abilityRules.aspects[speciesNumber(form)] = stat
        end
        mod.log:info("Gen 4 beta: %d Mega Evolutions", #power.megas)
      end)
      if not okPower then mod.log:error("the Gen 4 beta could not start Mega Evolution: %s", tostring(powerErr)) end
    end)
  end
  if not okForms then mod.log:error("the Gen 4 beta could not add its form changes: %s", tostring(formsErr)) end
  if ok and items and okMoves then
    local okTms, tmsErr = pcall(function()
      local tms, close = read("src/gen4/tms.lua").install({ list = read("data/tms.lua"),
        vending = read("data/vending.lua"), moveRows = read("data/gen12/moves.lua"), plain = Moves.plain,
        moves = mod.content.moves, items = mod.content.items, ids = ids, reg = registry, wrap = wrap, require = require,
        log = mod.log })
      mod.events:on("session.ending", close)
      items.soldTms = tms.list
      mod.log:info("Gen 4 beta: %d TMs", #tms.list)
    end)
    if not okTms then mod.log:error("the Gen 4 beta could not add its TMs: %s", tostring(tmsErr)) end
  end
  if ok then
    local okEvos, evosErr = pcall(function()
      local Conditional = read("src/conditional_evos.lua")
      local function item(slug)
        local id = itemNames[(slug:upper():gsub("%W", ""))]
        return id and ids:id("item", id)
      end
      local evos = Evolutions.register({ content = mod.content, reg = registry, sources = registry.sources,
        plain = registry.plain, Conditional = Conditional, log = mod.log,
        slotOf = function(id) return registry.byId[id] and registry.byId[id].slot or ids:id("species", id) end,
        cartRows = function(slot)
          if slot > Species.HEARTGOLD.last then return {} end
          return mod.content.pokemon:get(ids:name("species", slot)).evolutions
        end })
      mod.events:on("session.ending", Evolutions.install({ evos = evos, game = game, item = item,
        cord = item("linking-cord"), Conditional = Conditional, events = mod.events, require = require, log = mod.log }))
      mod.log:info("Gen 4 beta: %d conditional evolutions", #evos.steps)
    end)
    if not okEvos then mod.log:error("the Gen 4 beta could not add its evolutions: %s", tostring(evosErr)) end
  end
  -- a change under OPTIONS > MODS counts at once
  mod.events:on("mod.options_changed", function(ev)
    if ev.mod ~= mod.id then return end
    badges, hints, typeHints = on("type_badges"), on("stat_hints"), on("type_hints")
    modern, unlocked = on("modern_rules"), on("unlock_national")
    if updates then updates.apply() end
    if registry then registry.setModern(on("modern_moves")) end
  end)
  local okPage, pageErr = pcall(function()
    local Page = read("src/gen4/dex_forms.lua")
    mod.events:on("session.ending", Page.heartgold(require, Page.list({ DexForms = read("src/dex_forms.lua"), reg = registry,
      last = Species.HEARTGOLD.last, megas = read("data/gimmicks.lua").megas, hints = read("src/forms/core.lua").hints(read("data/form_changes.lua"), false, true) })))
  end)
  if not okPage then mod.log:error("the Gen 4 beta could not add its forms to the Pokédex: %s", tostring(pageErr)) end
  -- after every other wrap of ours
  if okMoves then
    local okRules, rulesErr = pcall(function()
      mod.events:on("session.ending", read("src/gen4/modern_rules.lua").heartgold(engine, {
        enabled = function() return modern end, powder = engine.moves.powder, refuse = engine.effects.refuse }))
    end)
    if not okRules then mod.log:error("the Gen 4 beta could not start Modern Rules: %s", tostring(rulesErr)) end
  end
  local okSettings, settingsErr = pcall(function()
    local Settings = read("src/gen4/settings.lua")
    local Estimate, Data = require("src.core.game4.battle.Estimate"), require("src.core.game4.battle.Data")
    updates = Settings.moves({ cart = game.cart, path = "a/0/1/1", at = { 4, 6, 7 }, events = mod.events,
      rows = Settings.numbers(read("data/move_updates.lua"), read("data/gen12/api/moves.lua"), 467),
      duel = require("src.core.game4.battle.Duel"), enabled = function() return on("move_updates") end,
      refresh = function(n)
        local kept, now = Estimate.move(game.cart, n), Data.move(game.cart, n, {})
        kept.power, kept.accuracy, kept.maxPP = now.power, now.accuracy, now.maxPP
      end })
    Settings.national({ game = game, events = mod.events, enabled = function() return unlocked end,
      script = { require("src.core.game4.field.ops.Common").ops[477], "run" } })
    Settings.row({ require = require, id = mod.id, label = "WOOBLEDEX", count = #rows, events = mod.events })
  end)
  if not okSettings then mod.log:error("the Gen 4 beta could not add its settings: %s", tostring(settingsErr)) end
  -- on its own: a battle screen that changed must not take the species with it
  local okUi, uiErr = pcall(function()
    local typeNames = {}
    for name, n in pairs(engine and engine.types or {}) do if name ~= "FAIRY" or n ~= engine.types.NORMAL then typeNames[n] = name end end
    local typeHint = okMoves and read("src/gen4/type_hint.lua").heartgold({ require = require, on = engine.moves, R = engine.abilityRules,
      types = engine.types, typeNames = typeNames, words = read("src/effect_hint.lua").words,
      enabled = function() return typeHints end })
    mod.events:on("session.ending", BattleUi.install({ Badges = Badges, Hints = Hints, require = require,
      badges = function() return badges end, hints = function() return hints end,
      typeHint = typeHint and typeHint.forFoe, mark = powers and powers.mark }))
  end)
  if not okUi then mod.log:warn("Gen 4 beta: no type badges or Stat Hints: %s", tostring(uiErr)) end
  if not ok then
    mod.log:error("the Gen 4 beta could not add its species: %s", tostring(err))
    return
  end
  if Api then
    Api(mod, { species = Species.records(registry, registry.sorted),
      forms = Species.records(registry, registry.forms), bridges = Species.bridges(registry), dynamax = dynamax,
      moves = Exports.moves(read("data/moves.lua")), formLabel = read("src/dex_forms.lua").label,
      registerOwned = function() return dex and dex.sweep() or 0 end })
    mod.exports.expCandies = okItems and ExpCandies.ids or nil
    -- the calls that have nothing behind them here (a caller tests by presence)
    local KEEP = { apiVersion = true, isActive = true, provider = true, listSpecies = true, slotOf = true,
      idOfSlot = true, baseDexOf = true, listForms = true, formsOf = true, evolutionsOf = true,
      dynamax = true, expCandies = true, moveExtra = true, moveRule = true, registerOwned = true, formLabel = true }
    for name in pairs(mod.exports) do if not KEEP[name] then mod.exports[name] = nil end end
    mod.exports.generation = function() return 4 end
    -- what exists in a battle only (Mega Evolutions and the like): { { id, slot, baseSpecies }, ... }. The registry
    -- lists them as species, so whoever picks from it leaves these out.
    mod.exports.listBattleForms = function() return Species.battleForms(registry) end
    local Roster, Widgets = require("src.core.game4.battle.Roster"), require("src.core.game4.battle.Widgets")
    local PowerBattle = require("src.core.game4.battle.Battle")
    Exports.add(mod.exports, { Api = powers and read("src/gimmicks/api.lua"), Core = read("src/gimmicks/core.lua"), data = power,
      powers = function() return powers end, party = function() return game.player and game.player.party end,
      power = powers and function() return PowerBattle.__ndxPower end,
      battler = function(mon)
        if mon.volatile then return mon end
        return not mon.egg and Roster.mon(game.cart, mon) or nil
      end,
      facts = function(n) return powers.opts.move(nil, Rules.move(game.cart, n, {})) end,
      setTera = function(mon, kind) return dynamax.setTera(mon, kind) end,
      formItems = changes.items, trainingItems = trainingData.items, forms = forms, training = training, boxes = boxes,
      hud = function() return Widgets.__ndxBattle end, battle = function() return game.battle end,
      field = engine and Exports.heartgoldField(engine, engine.effects.TERRAINS) })
  end
  local okAch, achErr = pcall(function()
    read("src/gen4/achievements.lua").install({ mod = mod, Achievements = read("src/achievements.lua"),
      data = read("data/achievements.lua"), all = read("data/species/forms.lua"), reg = registry,
      last = Species.HEARTGOLD.last, key = require("src.core.game4.Species").key, game = game })
  end)
  if not okAch then mod.log:warn("Gen 4 beta: achievements are off: %s", tostring(achErr)) end
  mod.log:info("Gen 4 beta: %d species, %d forms", #registry.sorted, #registry.forms)
end
