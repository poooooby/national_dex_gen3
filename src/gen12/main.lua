-- WoobleDex on Gen 1 (Red, Blue, Yellow) and Gen 2 (Gold, Silver, Crystal).
--
-- main.lua hands over here (mod.generation 1 or 2) before anything Gen 3 loads, so no module in
-- src/ outside src/gen12/ runs on these games. Everything Gen 1/2 lives in src/gen12/ and
-- data/gen12/; the few Gen 3 modules that are pure (src/conditional_evos.lua's rules,
-- src/clock.lua's hours, src/api.lua) are loaded as they are, never edited for this path.
--
-- The records here are the engine's own Gen 1 / Gen 2 shapes (Schemas.shapeFor, api 2): Gen 1
-- one Special stat, level1Moves + learnset, evolutions -> species; Gen 2 split specials,
-- levelMoves, evolutions -> into.

return function(mod, loadSibling)
  local generation = mod.generation

  -- The manifest's options_schema is Gen 3's. This path declares its own list (src/gen12/options.lua:
  -- Modern Moves, Register Owned, and Day & Night on Red / Blue / Yellow), same keys.
  local Options = loadSibling(mod, "src/gen12/options.lua")
  local optionRows = Options and Options.forGeneration(generation) or {}
  pcall(function() mod.options:define(optionRows) end)
  -- a WOOBLEDEX row on the game's own OPTIONS menu, opening these settings (src/options_row.lua)
  local OptionsRow = loadSibling(mod, "src/options_row.lua")
  if OptionsRow then
    local okRow, errRow = pcall(OptionsRow.install, mod, { generation = generation, count = #optionRows })
    if not okRow then mod.log:warn("WOOBLEDEX options row is off: %s", tostring(errRow)) end
  end
  -- (no closure a call)
  local options = mod.options
  local function option(key)
    local ok, value = pcall(options.get, options, key)
    return not ok or value ~= false
  end
  -- the switches asked every frame (the badges, the chips, Day & Night, OmniUI's cards): read once
  -- and again on a change (mod.options:get scans the schema for a key never set)
  local shownCache = {}
  local function shown(key)
    local v = shownCache[key]
    if v == nil then
      v = option(key)
      shownCache[key] = v
    end
    return v
  end
  -- (first of the listeners: the others read the new value)
  mod.events:on("mod.options_changed", function(ev)
    if type(ev) ~= "table" or ev.mod ~= mod.id then return end
    if ev.key ~= nil then shownCache[ev.key] = nil
    else for k in pairs(shownCache) do shownCache[k] = nil end end
  end, 1000)
  -- Clock Source: "game" (Gold's own clock) or "device"; Red has no clock and always uses the device
  local function clockSource()
    local ok, value = pcall(options.get, options, "clock_source")
    return ok and value == "device" and "device" or "game"
  end
  -- (the readers, for the tests: shown = the cached switches)
  mod.exports._options = { shown = shown, option = option, clockSource = clockSource }
  -- a data file read once and shared by everything below that needs it (each read compiles it
  -- again); none of them changes it. Let go of at the end of the load.
  local shared = {}
  local function readData(path)
    local v = shared and shared[path]
    if v == nil then
      v = loadSibling(mod, path) or false
      if shared then shared[path] = v end
    end
    return v or nil
  end
  -- per-frame hooks held only while they have work (src/hook_slot.lua; without it, held for good)
  local HookSlot = loadSibling(mod, "src/hook_slot.lua")
  -- Red's battle.overlay: one wrap per priority for all of WoobleDex's draws there (the engine's call
  -- into each wrap makes garbage every battle frame). overlay(priority)(hook) adds a hook-style
  -- function (nextFn, battle, ...); they run in the order added, each one's nextFn the next one's
  -- (made once), the last one's the wrap's own.
  local overlayHubs = {}
  local function overlay(priority)
    local hub = overlayHubs[priority]
    if not hub then
      local links, nexts, outer = {}, {}, nil
      local function call(k, ...)
        local f = links[k]
        if not f then return outer(...) end
        return f(nexts[k], ...)
      end
      hub = function(hook)
        local k = #links + 1
        links[k] = hook
        nexts[k] = function(...) return call(k + 1, ...) end
        if k == 1 then
          pcall(function()
            mod.hooks:wrap("battle.overlay", function(nextFn, ...)
              local saved = outer
              outer = nextFn
              local ok, a, b = pcall(call, 1, ...)
              outer = saved
              if not ok then error(a, 0) end
              return a, b
            end, priority)
          end)
        end
      end
      overlayHubs[priority] = hub
    end
    return hub
  end

  -- Dark / Steel / Fairy, the modern typing of the cart's species and moves, and the two
  -- newer growth curves; first, so every record registered after can name them
  local Types = loadSibling(mod, "src/gen12/types.lua")
  local cart = loadSibling(mod, "data/gen12/cart.lua")
  if Types and cart then
    local c = Types.register({ mod = mod, cart = cart, generation = generation, log = mod.log })
    mod.log:info("types: %d new, %d matchup rows, %d removed; retyped %d species, %d moves; "
      .. "%d growth rates", c.types, c.rows, c.removed, c.species, c.moves, c.growth)
  end

  -- the newer moves that run on an effect this game has, each with a cart move's animation;
  -- `resolveMove(n, taken)` turns any National move number into a move this game has
  local Moves = loadSibling(mod, "src/gen12/moves.lua")
  local moveRows = loadSibling(mod, "data/gen12/moves.lua")
  local moveState, resolveMove, directMove
  if Types and Moves and moveRows then
    Moves.ownFacts(moveRows, generation, loadSibling(mod, "data/gen12/api/moves.lua"))
    moveState = Moves.register({ mod = mod, rows = moveRows, generation = generation, types = Types,
      log = mod.log })
    -- every other newer move: the mechanics layer (src/gen12/mech/core.lua), run by this game's
    -- battle through its adapter (src/gen12/battle/red.lua / gold.lua)
    local Core = loadSibling(mod, "src/gen12/mech/core.lua")
    local Install = Core and loadSibling(mod, "src/gen12/mech/install.lua")
    local Adapter = Install and loadSibling(mod, generation == 1 and "src/gen12/battle/red.lua"
      or "src/gen12/battle/gold.lua")
    local gen3Moves = Adapter and readData("data/moves.lua")
    if Core and Install and Adapter and gen3Moves then
      local core = Core.new({ generation = generation, gen3 = gen3Moves, log = mod.log,
        facts = readData("data/gen12/battle.lua") })
      for _, path in ipairs(Core.FAMILIES or {}) do
        local family = loadSibling(mod, path)
        if type(family) == "function" then
          local okF, errF = pcall(family, core, { generation = generation, require = require, mod = mod,
            load = function(p) return loadSibling(mod, p) end,
            option = function(key) return mod.options:get(key) end })
          if not okF then mod.log:warn("move mechanics %s failed to load: %s", path, tostring(errF)) end
        end
      end
      -- the newer held items (src/held/gen12.lua registers the ones this game lacks; their
      -- battle effects are src/held/effects.lua's, a family like the others)
      local HeldModern = loadSibling(mod, "src/held/gen12.lua")
      local heldRows = HeldModern and readData("data/held_items.lua")
      local heldFx = heldRows and loadSibling(mod, "src/held/effects.lua")
      if HeldModern and heldRows and type(heldFx) == "function" then
        local okH, held = pcall(HeldModern.register, { mod = mod, generation = generation, rows = heldRows,
          log = mod.log })
        if okH then
          local okE, errE = pcall(heldFx, core, { generation = generation, byId = held.byId,
            flags = loadSibling(mod, "data/move_flags.lua") })
          if not okE then mod.log:warn("held items have no effects: %s", tostring(errE)) end
          mod.exports._heldModern = held
          local Outside = loadSibling(mod, "src/held/outside.lua")
          if Outside then pcall(Outside.install, { mod = mod, generation = generation, log = mod.log }) end
          -- Honey from the Bag: Sweet Scent's encounter (src/gen12/honey.lua)
          local HoneyUse = held.byId.HONEY and loadSibling(mod, "src/gen12/honey.lua")
          if HoneyUse then
            local okY, errY = pcall(HoneyUse.install, { mod = mod, generation = generation, require = require })
            if not okY then mod.log:warn("Honey cannot be used: %s", tostring(errY)) end
          end
          mod.log:info("held items: %d newer ones registered", #held.registered)
        else
          mod.log:warn("held items are off: %s", tostring(held))
        end
      end
      core.moveState = moveState
      local seams = { require = require, core = core, types = Types }
      local okS, errS = pcall(Adapter.installSeams, mod, seams)
      if not okS then mod.log:warn("move mechanics: a battle seam failed: %s", tostring(errS)) end
      pcall(core.listen, core, mod, Adapter, seams)
      local fx = Install.register({ mod = mod, generation = generation, rows = moveRows, core = core,
        adapter = Adapter, types = Types, state = moveState, require = require, log = mod.log })
      moveState.registered = moveState.registered + fx.registered
      moveState.mechanics = fx.registered
      moveState.looks = fx.looks
      moveState.core, moveState.missingMechanics = core, fx.missing
      mod.exports._mech = { core = core, adapter = Adapter, deps = seams, missing = fx.missing,
        specs = fx.specs }
      -- a Pokemon's nature, ability, gender (and Red's held item, Sp. Def): the summary's and
      -- exports.traitsOf's (src/gen12/traits_api.lua)
      local TraitsApi = loadSibling(mod, "src/gen12/traits_api.lua")
      moveState.traits = TraitsApi and TraitsApi.new(core, generation) or nil
      -- the summary screens: nature, ability, held item (src/gen12/summary.lua)
      local Summary = loadSibling(mod, "src/gen12/summary.lua")
      if Summary then
        local ShinyRed = generation == 1 and loadSibling(mod, "src/gen12/shiny_red.lua") or nil
        if ShinyRed then
          local okZ, errZ = pcall(ShinyRed.install, { mod = mod, require = require, overlay = overlay(0) })
          if not okZ then mod.log:warn("the shiny sparkle is off: %s", tostring(errZ)) end
        end
        -- (the Tera Type and its badge: src/gen12/gimmicks/, src/gen12/type_badges.lua)
        local SumBadges = loadSibling(mod, "src/gen12/type_badges.lua")
        local okY, errY = pcall(Summary.install, { require = require, generation = generation, core = core,
          traits = moveState.traits,
          shiny = ShinyRed and function(mon) return ShinyRed.isShiny(require, mon) end or nil,
          tera = function(mon)
            local G = mod.exports._gimmicks12
            if not (G and shown("terastal")) or type(mon) ~= "table" or mon.isEgg then return nil end
            return G.teraTypeOf(mon)
          end,
          badges = SumBadges, glyphs = SumBadges and loadSibling(mod, "src/type_badges.lua") or nil })
        if not okY then mod.log:warn("summary additions are off: %s", tostring(errY)) end
      end
      mod.log:info("move mechanics: %d moves run on them, %d without one yet (stand-ins)", fx.registered,
        #fx.missing)
    end
    local cartMoves = {}
    for id, rec in mod.content.moves:each() do cartMoves[id] = rec end
    resolveMove, directMove = Moves.resolver(moveState, cartMoves)
    mod.log:info("moves: %d newer moves registered, %d already there", moveState.registered,
      moveState.borrowed)
    if #moveState.highCrit > 0 then
      mod.events:on("game.ready", function(ev)
        local game = ev and ev.game or mod.game
        Moves.installHighCrit(moveState, game and game.data)
      end, 1)
    end
  end

  -- the Gen 9 Move Animation Project's animations (src/gen12/ess_anims.lua over src/ess_core.lua),
  -- over the borrowed looks and the carts' own: their timing animations now, the drawing on game.ready
  do
    local Ess12 = loadSibling(mod, "src/gen12/ess_anims.lua")
    local EssCore = Ess12 and loadSibling(mod, "src/ess_core.lua")
    local essData = EssCore and loadSibling(mod, "data/ess_anims.lua")
    if Ess12 and EssCore and type(essData) == "table" then
      -- (the newer moves this mod registered: what their borrowed look does no longer matters)
      local newer = {}
      for _, id in pairs(moveState and moveState.byNumber or {}) do newer[id] = true end
      local okE, essState = pcall(Ess12.register, { mod = mod, generation = generation, data = essData,
        read = function(path) return loadSibling(mod, path) end, Core = EssCore, require = require,
        newer = newer, log = mod.log })
      if okE and essState.count > 0 then
        mod.exports._ess = essState
        if generation == 1 then
          overlay(0)(Ess12.overlayHook(require))
        end
        mod.events:on("game.ready", function()
          local okI, errI = pcall(Ess12.install, { state = essState, Core = EssCore, require = require,
            mod = mod, log = mod.log })
          if not okI then mod.log:warn("Gen 9 project animations are off: %s", tostring(errI)) end
        end, 1)
      elseif not okE then
        mod.log:warn("Gen 9 project animations are off: %s", tostring(essState))
      end
    end
  end

  -- today's battle rules and critical hits (src/gen12/modern_rules.lua, option modern_rules)
  do
    local ModernRules = loadSibling(mod, "src/gen12/modern_rules.lua")
    if ModernRules then
      local okR, errR = pcall(ModernRules.install, { mod = mod, require = require, option = option,
        generation = generation, mech = function() return mod.exports._mech end })
      if okR then mod.exports._modernRules = ModernRules
      else mod.log:warn("modern rules are off: %s", tostring(errR)) end
    end
  end

  -- Red: Gold's held items (src/gen12/held_red.lua): registered, sold, given from the party menu
  if generation == 1 then
    local HeldRed = loadSibling(mod, "src/gen12/held_red.lua")
    local heldRows = HeldRed and loadSibling(mod, "data/gen12/held.lua")
    if HeldRed and heldRows then
      local okH, heldState = pcall(HeldRed.install, { mod = mod, rows = heldRows, require = require, log = mod.log })
      if okH then
        mod.log:info("held items: %d on Red", #heldState.registered)
        mod.exports._held = heldState
      else
        mod.log:warn("held items are off: %s", tostring(heldState))
      end
    end
  end

  -- species #152+ (Red) / #252+ (Gold) and the 128 forms, with the placeholder pictures
  local Project = loadSibling(mod, "src/gen12/project.lua")
  local Species = loadSibling(mod, "src/gen12/species.lua")
  local index = loadSibling(mod, "data/gen12/species/index.lua")
  local forms = loadSibling(mod, "data/gen12/forms.lua")
  local speciesState
  if Project and Species and index and forms and resolveMove then
    local records = {}
    for _, shard in ipairs(index.shards) do
      for _, r in ipairs(loadSibling(mod, "data/gen12/species/" .. shard) or {}) do
        records[#records + 1] = r
      end
    end
    local assets = mod.path .. "/assets/gen12/"
    speciesState = Species.register({ mod = mod, generation = generation, project = Project,
      types = Types, resolve = resolveMove, direct = directMove, species = records, forms = forms,
      pictures = { front = assets .. "front.png", back = assets .. "back_gen" .. generation .. ".png" },
      log = mod.log })
    mod.log:info("species: %d registered (%d forms), %d left to another mod",
      speciesState.registered, #speciesState.forms, speciesState.kept)

    -- Red: breeding by Gold's rules (src/gen12/breeding_red.lua), a second Day Care slot and eggs
    if generation == 1 and directMove then
      local Breeding = loadSibling(mod, "src/gen12/breeding_red.lua")
      local facts = readData("data/gen12/battle.lua")
      local modernRows = readData("data/gen12/modern.lua") or {}
      if Breeding and facts then
        local eggByDex = {}
        for _, r in ipairs(modernRows) do eggByDex[r.dex] = r.eggMoves end
        for _, r in ipairs(records) do if r.dex then eggByDex[r.dex] = r.eggMoves end end
        local function genderOf(record, dvs)
          local dex = record and (record.baseDex or record.dex)
          local rate = dex and facts.genderRates and facts.genderRates[dex]
          local ratio = (rate == nil or rate < 0) and 255 or (rate == 0 and 0) or (rate == 8 and 254)
            or rate * 32 - 1
          if ratio == 255 then return nil end
          if ratio == 0 then return "M" end
          if ratio == 254 then return "F" end
          return ((dvs.attack or 0) * 16 + (dvs.speed or 0)) <= ratio and "F" or "M"
        end
        local okB, errB = pcall(Breeding.install, { mod = mod, require = require, facts = facts,
          gender = genderOf, direct = directMove, eggMoves = function(dex) return eggByDex[dex] end,
          oval = function(chance)
            local training = mod.exports._training
            return training and training.charms and training.charms.oval(chance) or chance
          end,
          log = mod.log, hookSlot = HookSlot })
        if okB then mod.exports._breeding = Breeding
        else mod.log:warn("breeding is off: %s", tostring(errB)) end
      end
    end
    -- Gold: Manaphy's Phione EGG and the Destiny Knot (src/gen12/breeding_gold.lua)
    if generation == 2 then
      local BreedGold = loadSibling(mod, "src/gen12/breeding_gold.lua")
      if BreedGold then
        local okG, errG = pcall(BreedGold.install, { require = require })
        if not okG then mod.log:warn("Gold breeding extras are off: %s", tostring(errG)) end
      end
    end
  end

  -- the evolution items the cart lacks (sold in one shop), then every evolution: this mod's
  -- species and forms, and the newer ones of the cart's own species
  local Items = loadSibling(mod, "src/gen12/items.lua")
  local Evolutions = loadSibling(mod, "src/gen12/evolutions.lua")
  local itemRows = loadSibling(mod, "data/gen12/items.lua")
  local crossgen = loadSibling(mod, "data/gen12/crossgen.lua")
  local Conditional = loadSibling(mod, "src/conditional_evos.lua")
  local Clock = loadSibling(mod, "src/clock.lua")
  local evoState, itemState
  -- the vending machines (src/gen12/vending.lua over src/vending_screen.lua and data/vending.lua):
  -- when they are here, they sell the evolution items and the new TMs instead of the Marts
  local Vending = loadSibling(mod, "src/gen12/vending.lua")
  local vendingData = Vending and loadSibling(mod, "data/vending.lua")
  local vendingScreen = vendingData and loadSibling(mod, "src/vending_screen.lua")
  local vendingOn = (Vending and vendingData and vendingScreen and mod.content.sprites) and true or false
  if speciesState and Items and Evolutions and itemRows and crossgen and Conditional and Clock then
    itemState = Items.register({ mod = mod, generation = generation, rows = itemRows,
      log = mod.log, use = function(c)
        if not evoState then return nil end
        if generation == 1 then return evoState.useGen1(c) end
        return evoState.useGen2(c)
      end })
    evoState = Evolutions.install({ mod = mod, generation = generation, require = require,
      conditional = Conditional, clock = Clock, clockSource = clockSource, species = speciesState, crossgen = crossgen,
      cartIdOf = speciesState.cartIdOf, itemId = itemState.id, direct = directMove,
      core = mod.exports._mech and mod.exports._mech.core, log = mod.log })
    local shop = vendingOn and "the EVO EXPRESS machine" or Items.stock(mod, generation, itemState, mod.log)
    mod.log:info("evolutions: %d rows (%d steps not possible here); %d items, sold at %s",
      evoState.added, evoState.dropped, #itemState.registered, tostring(shop))
  end
  -- Nincada's Shedinja (a free party slot and a Poke Ball), and Shedinja's 1 HP
  local Shedinja = speciesState and loadSibling(mod, "src/gen12/shedinja.lua")
  if Shedinja then
    local okS, errS = pcall(Shedinja.install, { mod = mod, generation = generation, require = require,
      species = speciesState, log = mod.log })
    if not okS then mod.log:warn("Shedinja is off: %s", tostring(errS)) end
  end

  -- party icons and cries (each species' own, else its proxy's), sprite
  -- mods' pictures over the placeholder, and the Pokedex
  local Art = loadSibling(mod, "src/gen12/art.lua")
  local Dex = loadSibling(mod, "src/gen12/dex.lua")
  local pictures
  if speciesState and Art then
    local c = Art.register({ mod = mod, generation = generation, species = speciesState, log = mod.log })
    pictures = Art.installPictures(mod, speciesState)
    if generation == 2 then pcall(Art.installPalettes, mod, require, speciesState) end
    local cries = Art.installCries({ mod = mod, require = require, species = speciesState,
      idle = loadSibling(mod, "src/cry_idle.lua"),
      packs = { { loadSibling(mod, "data/cries.lua") },
                { loadSibling(mod, "data/gen12/cries.lua"), "assets/cries/gen12.pak" } },
      log = mod.log })
    mod.log:info("art: %d icons, %d borrowed cries%s", c.icons, c.cries,
      cries and ", own cries for every species" or "")
  end
  if speciesState and Dex then
    if not Dex.register(mod, generation) then
      mod.log:warn("the Pokedex stays at the cart's size")
    end
    Dex.install(mod, generation, speciesState.forms)
    -- completion checks (diplomas, Oak's rating, Hall of Fame) count the game's own Pokedex
    local Targets = loadSibling(mod, "src/gen12/dex_targets.lua")
    if Targets then
      local okT, errT = pcall(Targets.install, { mod = mod, generation = generation, require = require })
      if not okT then mod.log:warn("Pokedex targets stay the game's: %s", tostring(errT)) end
      local okR, talks = pcall(Targets.registerTalks, mod, require, generation)
      if not okR then mod.log:warn("Celadon Mansion counts every species: %s", tostring(talks)) end
    end
  end

  -- the Pokedex FORMS page (src/gen12/dex_forms.lua; the form names from src/dex_forms.lua)
  local DexForms = loadSibling(mod, "src/gen12/dex_forms.lua")
  local Labels = DexForms and loadSibling(mod, "src/dex_forms.lua")
  if DexForms and Labels and speciesState and #speciesState.forms > 0 then
    -- (how each changing form is reached: src/forms/core.lua Forms.hints, from the rules alone)
    local formHints
    do
      local Core, rules = loadSibling(mod, "src/forms/core.lua"), readData("data/form_changes.lua")
      local okH, h = pcall(function() return Core and Core.hints and rules and Core.hints(rules) or nil end)
      formHints = okH and h or nil
    end
    mod.events:on("game.ready", function(ev)
      local game = ev and ev.game or mod.game
      local ok, err = pcall(DexForms.install, { require = require, generation = generation,
        forms = speciesState.forms, label = Labels.label, data = game and game.data,
        hints = formHints,
        -- (a sprite mod's own picture of a form: the `frontArt` export of the WoobleSprite packs)
        art = function(id)
          if not mod.find then return nil end
          for _, name in ipairs({ "g9-battle-sprites-gen3", "g9-battle-sprites" }) do
            local okF, found = pcall(mod.find, name)
            local ex = okF and type(found) == "table" and type(found.exports) == "table" and found.exports or nil
            if ex and type(ex.frontArt) == "function" then
              local okA, img = pcall(ex.frontArt, { species = id })
              if okA and img then return img end
            end
          end
          return nil
        end })
      if not ok then mod.log:warn("the Pokedex FORMS page is off: %s", tostring(err)) end
    end, 1)
  end

  -- the save editor's species list: a form as "VULPIX (ALOLAN)" with its base's number (src/gen12/editor.lua)
  local Editor12 = Labels and speciesState and #speciesState.forms > 0
    and loadSibling(mod, "src/gen12/editor.lua")
  if Editor12 then
    Editor12.install({ mod = mod, require = require, forms = speciesState.forms, label = Labels.label,
      log = mod.log })
  end

  -- Register Owned: opening the Pokedex counts the party and the PC (src/gen12/dex_sync.lua)
  -- (the achievements' state, set at the end: a Pokedex written with no event of its own marks
  -- them to recount at the next map change)
  local achievementState
  local DexSync = loadSibling(mod, "src/gen12/dex_sync.lua")
  if DexSync and Dex and speciesState then
    DexSync.install({ require = require, generation = generation, forms = speciesState.forms,
      syncForms = function(save, gen, forms)
        Dex.sync(save, gen, forms)
        if achievementState then achievementState.markDirty() end
      end,
      enabled = function() return option("register_owned") end, log = mod.log })
  end

  -- Modern Moves: the cart's own species' newer moves, swapped in while the option is on
  local Modern = loadSibling(mod, "src/gen12/modern_moves.lua")
  local modernRows = readData("data/gen12/modern.lua")
  if Modern and modernRows and speciesState and directMove then
    local modern = Modern.install({ generation = generation, rows = modernRows, direct = directMove,
      cartIdOf = speciesState.cartIdOf })
    local readyGame                      -- the game game.ready handed over: the live one
    local function applyModern(game)
      local g = game or readyGame or mod.game
      local okA, changed, added = pcall(modern.apply, g and g.data, option("modern_moves"))
      if okA and changed > 0 then
        mod.log:info("modern moves: on (%d species, %d moves)", changed, added)
      end
    end
    mod.events:on("game.ready", function(ev)
      readyGame = ev and ev.game or mod.game
      applyModern(readyGame)
    end, 1)
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id and ev.key == "modern_moves" then applyModern(nil) end
    end)
  end

  -- Move Updates: the game's own moves with today's power, accuracy and PP while the option is on
  local MoveUpdates = loadSibling(mod, "src/move_updates.lua")
  local updateRows = MoveUpdates and readData("data/move_updates.lua")
  if MoveUpdates and updateRows then
    local last = generation == 1 and 165 or 251
    local on, state, readyGame = false, nil, nil
    local function reread() on = option("move_updates") == true end
    mod.events:on("game.ready", function(ev)
      readyGame = ev and ev.game or mod.game
      reread()
      if state then state.apply() return end
      local okU, made = pcall(MoveUpdates.install, { data = updateRows, require = require, log = mod.log,
        generation = generation, enabled = function() return on end,
        tables = function()
          local byNumber = {}
          for _, row in pairs(readyGame and readyGame.data and readyGame.data.moves or {}) do
            local n = type(row) == "table" and tonumber(row.index)
            if n and n <= last then byNumber[n] = row end
          end
          return { byNumber }
        end })
      if not okU then mod.log:warn("move updates are off: %s", tostring(made)) return end
      state = made
      MoveUpdates.listen(mod, state, reread)
      mod.exports._moveUpdates = state
    end, 1)
  end

  -- Day & Night on Red / Blue / Yellow (src/day_night.lua, as on Gen 3): the outdoors (Red's
  -- OVERWORLD, PLATEAU and FOREST tilesets) by the device's clock. Gold has its own day and night.
  local DayNight = generation == 1 and loadSibling(mod, "src/day_night.lua") or nil
  if DayNight and Clock then
    local OUTDOOR = { OVERWORLD = true, PLATEAU = true, FOREST = true }
    local function outdoor(ev)
      local g = mod.game
      local maps = g and g.data and g.data.maps
      local id = ev and ev.mapId
      if not id then
        local ow = g and g.overworld
        id = ow and ow.map and (ow.map.id or ow.map.mapId)
      end
      local def = maps and id and maps[id]
      return type(def) == "table" and OUTDOOR[def.tileset] == true
    end
    local installed = false
    mod.events:on("game.ready", function()
      local okD, errD = pcall(function()
        installed = DayNight.install({ require = require, log = mod.log, generations = { [1] = true },
          enabled = function() return shown("day_night") end, outdoor = outdoor,
          hours = function() return Clock.exactHours(nil, "device") end })
      end)
      if not okD then mod.log:warn("day & night is off: %s", tostring(errD)) end
    end, -100)
    local function refresh(ev) if installed then pcall(DayNight.refresh, ev) end end
    mod.exports._dayNight = { module = DayNight, outdoor = outdoor, refresh = refresh,
      hours = function() return Clock.exactHours(nil, "device") end }
    mod.events:on("map.entered", refresh)
    mod.events:on("save.loaded", function() refresh(nil) end)
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id and ev.key == "day_night" then refresh(nil) end
    end)
  end

  -- new TMs (Gen 3's TM51+ for the moves that run here) and Exp. Candies, sold at the game's TM
  -- counter and with the vitamins (src/gen12/tms.lua, exp_candies.lua, shops.lua)
  local Shops = loadSibling(mod, "src/gen12/shops.lua")
  local function sell(where, ids, what)
    if not Shops then return nil end
    local ok, n = pcall(Shops.add, mod, generation, where, ids)
    if not ok then mod.log:warn("%s are not sold: %s", what, tostring(n)) end
    return ok and n or nil
  end
  local Tms = loadSibling(mod, "src/gen12/tms.lua")
  local tmRows = loadSibling(mod, "data/tms.lua")
  local tmState
  if Tms and tmRows and moveRows and speciesState and directMove then
    local list = Tms.select(tmRows, moveRows, generation, directMove)
    tmState = Tms.register({ mod = mod, generation = generation, list = list,
      species = speciesState, log = mod.log })
    Tms.install(require, tmState.ids)
    local stores = vendingOn and "the TM EXPRESS machine"
      or ((sell(generation == 1 and Tms.GEN1_SHOP or Tms.GEN2_SHOP, tmState.registered, "new TMs") or 0)
        .. " store(s)")
    mod.log:info("TMs: %d new (%d species can learn them), sold at %s", #tmState.registered,
      tmState.compatible, tostring(stores or 0))
  end
  local Candies = loadSibling(mod, "src/gen12/exp_candies.lua")
  local candyState
  if Candies then
    candyState = Candies.register({ mod = mod, generation = generation, require = require,
      onLevels = evoState and evoState.leveledUp, log = mod.log })
    sell(generation == 1 and Candies.GEN1_SHOP or Candies.GEN2_SHOP, candyState.registered, "Exp. Candies")
    mod.log:info("Exp. Candies: %d", #candyState.registered)
  end

  -- form changes that are not evolutions (src/forms/): the form items (the Gracidea) and what
  -- turns a form back; the battle's side is src/forms/battle_red.lua / battle_gold.lua
  local FormCore = loadSibling(mod, "src/forms/core.lua")
  local FormHost = FormCore and loadSibling(mod, "src/forms/gen12.lua")
  local formData = FormHost and readData("data/form_changes.lua")
  local formState
  if formData and speciesState and Clock then
    local okF, errF = pcall(function()
      -- how a change looks (src/forms/fx.lua): in a battle and over the screen outside one
      local FormFxCore = loadSibling(mod, "src/forms/fx.lua")
      local FormFx = FormFxCore and loadSibling(mod, "src/forms/fx_gb.lua") or nil
      local FormScene = FormFx and loadSibling(mod, "src/forms/scene.lua") or nil
      formState = FormHost.new({ mod = mod, generation = generation, require = require, core = FormCore,
        data = formData, clock = Clock, clockSource = clockSource, log = mod.log, moveId = directMove, fx = FormFx,
        looks = readData("data/form_looks.lua") })
      formState.register()
      formState.install()
      if FormFx then
        -- (Tera Shift's pictures, and the animation pack's sounds where it has them, at the
        -- game's sound volume)
        local EssCore = loadSibling(mod, "src/ess_core.lua")
        local function packSound(id)
          local st = mod.exports._ess
          if not (EssCore and st) then return false end
          local g = formState.game and formState.game()
          local o = g and (generation == 1 and g.save and g.save.options or g.options)
          local level = math.max(0, math.min(7, tonumber(o and o.sfxVol) or 7)) / 7
          local okR, Sound = pcall(require, "src.core.Sound")
          local rate = okR and type(Sound) == "table" and Sound.rate and tonumber(Sound.rate()) or 1
          return EssCore.playSound(st, id, level, rate, false)
        end
        pcall(FormFx.install, { mod = mod, require = require, Fx = FormFxCore, generation = generation, log = mod.log,
          game = formState.game, path = mod.path, tera = loadSibling(mod, "data/tera_fx.lua"), packSound = packSound })
        if HookSlot and FormScene then
          pcall(FormFx.installScene, { mod = mod, Slot = HookSlot, Scene = FormScene, game = formState.game })
        end
        mod.exports._formsFx = FormFx
      end
      local FormBattle = loadSibling(mod, generation == 1 and "src/forms/battle_red.lua" or "src/forms/battle_gold.lua")
      if FormBattle then
        FormBattle.install({ mod = mod, require = require, forms = formState.forms, log = mod.log, fx = FormFx,
          moveId = directMove })
      end
      mod.exports._forms, mod.exports._formsBattle = formState, FormBattle
      -- For another mod's screens (a party screen, a summary):
      --   exports.forms.usable(itemId, mon) -> true | false, nil when the item is not a form item
      --   exports.forms.note(mon, short) -> "5 DAYS LEFT" | "WITH RESHIRAM" | nil
      local function formNote(mon, short)
        local F = formState.forms()
        return F and F.noteText and F.noteText(mon, short) or nil
      end
      mod.exports.forms = {
        usable = function(id, mon)
          local able = formState.ableWith(id, mon)
          local training = mod.exports._training
          if able == nil and training then able = training.ableWith(id, mon) end
          return able
        end,
        note = formNote,
      }
      -- the species id a Pokemon of this one with these DVs is (data/form_looks.lua)
      mod.exports.lookOf = function(species, dvs)
        local F = formState.forms()
        if not (F and type(dvs) == "table") then return species end
        local ok, look = pcall(F.born, species, { species = species, dvs = dvs })
        return ok and look or species
      end
      -- (the summary's own line: src/gen12/summary.lua)
      local okM, SM = pcall(require, generation == 1 and "src.ui.SummaryMenu" or "src.ui.gen2.SummaryMenu")
      if okM and type(SM) == "table" and type(SM.__ndxInfo) == "table" then SM.__ndxInfo.note = formNote end
      -- For another mod that hands out a Pokemon (a prize): the same calls as on Gen 3
      mod.exports.abilities = {
        patch = function(mon) return formState.patch(mon) end,
        hasHidden = function(mon)
          local bag = type(mon) == "table" and type(mon.extra) == "table" and mon.extra[mod.id]
          return type(bag) == "table" and bag.hiddenAbility == true
        end,
        -- (Battle Bond is its ability now: its hidden ability is Battle Bond, and is switched on)
        hasBattleBond = function(mon)
          local bag = type(mon) == "table" and type(mon.extra) == "table" and mon.extra[mod.id]
          return type(bag) == "table" and bag.specialAbility == "battle-bond" and bag.hiddenAbility == true
        end,
        giveBattleBond = function(mon)
          return (formState.giveSpecial(mon, { base = "GRENINJA", ability = "battle-bond" }, true)) == true
        end,
      }
    end)
    if okF then mod.log:info("form changes: %d rule(s), %d item(s)", #(formData.rules or {}), #formState.items)
    else mod.log:warn("form changes are off: %s", tostring(errF)); formState = nil end
  end

  -- the game game.ready handed over (the live one), and its Pokedex by National number: the
  -- achievements and the Charms count it (Red owned, Gold caught, both keyed by species id)
  local liveGame
  mod.events:on("game.ready", function(ev) liveGame = ev and ev.game or mod.game end, 2)
  local function theGame() return liveGame or mod.game end
  local idsFor, idByDex = nil, {}
  local function pokedexReader()
    local game = theGame()
    local save = type(game) == "table" and game.save or nil
    local p = type(save) == "table" and save.pokedex or nil
    if type(p) ~= "table" then return nil end
    local owned = (generation == 1 and p.owned or p.caught) or {}
    local seen = p.seen or {}
    local data = game.data
    if idsFor ~= data then             -- National number -> species id, once per dataset
      idsFor, idByDex = data, {}
      for id, def in pairs(type(data) == "table" and data.pokemon or {}) do
        local n = type(def) == "table" and tonumber(def.dex) or nil
        if n and n >= 1 and n <= 1034 then idByDex[n] = id end   -- (to the Generation X starters)
      end
    end
    return {
      caught = function(n) local id = idByDex[n]; return id ~= nil and owned[id] and true or false end,
      seen = function(n) local id = idByDex[n]; return id ~= nil and seen[id] and true or false end,
      -- (a form's mark is kept in the mod data, src/gen12/dex.lua)
      formCaught = function(id)
        if Dex then return Dex.formCaught(save, generation, id) end
        return owned[id] and true or false
      end,
    }
  end
  -- an item slug -> this game's id: the evolution items, else any other item in its registry (ours,
  -- or the game's own of that name: Gold's LEFTOVERS, BLACKGLASSES)
  local function itemId(slug)
    local id = itemState and itemState.id(slug)
    if id then return id end
    local items = mod.content.items
    for _, c in ipairs({ slug:upper():gsub("%-", "_"), (slug:upper():gsub("%-", "")),
        (slug:upper():gsub("%-", "_"):gsub("_I$", "")) }) do
      local ok, rec = pcall(items.get, items, c)
      if ok and rec ~= nil then return c end
    end
    return nil
  end

  -- the newer Balls, the training items (Mints, Bottle Caps, the Ability Capsule, feathers) and the
  -- Charms (src/training/, src/balls.lua, src/charms.lua), and what wild newer species hold
  local TrainingCore = loadSibling(mod, "src/training/core.lua")
  local TrainingHost = TrainingCore and loadSibling(mod, "src/training/gen12.lua")
  local trainingData = TrainingHost and readData("data/training.lua")
  local trainingState
  if trainingData then
    local okT, errT = pcall(function()
      trainingState = TrainingHost.new({ mod = mod, generation = generation, require = require,
        core = TrainingCore, data = trainingData, game = theGame, fx = mod.exports._formsFx, log = mod.log,
        mech = function() return mod.exports._mech and mod.exports._mech.core end })
      trainingState.register()
      trainingState.install()
      local Balls = loadSibling(mod, "src/balls.lua")
      local balls = Balls and (generation == 1 and Balls.red or Balls.gold)({ mod = mod, require = require,
        items = trainingData.items, log = mod.log,
        isNight = function() return formState ~= nil and formState.isNight() end,
        inCave = function() return formState ~= nil and formState.ground() == "sandy" end }) or nil
      trainingState.balls = balls
      local Charms = loadSibling(mod, "src/charms.lua")
      local charms = Charms and Charms.new({ mod = mod, generation = generation, require = require,
        items = trainingData.items, reader = pokedexReader, state = theGame, log = mod.log }) or nil
      if charms then
        charms.hooks()
        charms.oval = function(chance)
          return charms.has("OVAL_CHARM") and Charms.ovalPercent(chance) or chance
        end
        trainingState.charms = charms
      end
      local Wild = generation == 2 and loadSibling(mod, "src/wild_items.lua") or nil
      local wildRows = Wild and readData("data/wild_items.lua")
      mod.events:on("game.ready", function()
        if balls and balls.install then pcall(balls.install) end
        if charms then charms.install() end
        local game = theGame()
        if wildRows and speciesState and game and game.data then
          local ids = { species = {}, forms = {} }
          for dex, entry in pairs(speciesState.byDex) do ids.species[dex] = entry.id end
          for _, entry in ipairs(speciesState.forms) do ids.forms[#ids.forms + 1] = entry.id end
          local okW, n = pcall(Wild.gold, game.data.pokemon or {}, wildRows, itemId, ids)
          if okW then trainingState.wild = n else mod.log:warn("wild held items: %s", tostring(n)) end
        end
      end, 1)
      -- the summary's line: what a form says, else the Mint
      local okM, SM = pcall(require, generation == 1 and "src.ui.SummaryMenu" or "src.ui.gen2.SummaryMenu")
      local info = okM and type(SM) == "table" and SM.__ndxInfo
      if type(info) == "table" then
        local formNote = info.note
        info.note = function(mon, short)
          return formNote and formNote(mon, short) or trainingState.note(mon)
        end
      end
    end)
    if okT then
      mod.exports._training = trainingState
      mod.log:info("Balls, training items and Charms: %d", #trainingState.items)
    else
      mod.log:warn("the newer Balls and training items are off: %s", tostring(errT))
      trainingState = nil
    end
  end

  -- Mega Evolution, Primal Reversion, Z-Moves and Terastallization (src/gen12/gimmicks/ over
  -- src/gimmicks/core.lua): their items while mods load, the battle's seams, the Mega Ring, Z-Ring
  -- and Tera Orb handed over by Gym Badges (src/charms.lua's hand-over)
  do
    local GCore = loadSibling(mod, "src/gimmicks/core.lua")
    local GMain = GCore and loadSibling(mod, "src/gen12/gimmicks/main.lua")
    local GBattle = GMain and loadSibling(mod, "src/gen12/gimmicks/battle.lua")
    local gData = GBattle and readData("data/gimmicks.lua")
    if gData then
      local okG, errG = pcall(function()
        local formBase = {}
        for _, f in ipairs(forms or {}) do if f.id and f.baseSpecies then formBase[f.id] = f.baseSpecies end end
        -- a move id -> its National number (the carts' own numbers, then the registered moves')
        local national
        local function nationalOf(id)
          if not national then
            national = {}
            local maxMove = generation == 1 and 165 or 251
            for mid, rec in mod.content.moves:each() do
              local n = type(rec) == "table" and tonumber(rec.index)
              if n and n >= 1 and n <= maxMove then national[mid] = n end
            end
            for n, mid in pairs(moveState and moveState.byNumber or {}) do national[mid] = n end
          end
          return national[id]
        end
        local G = GMain.new({ mod = mod, generation = generation, require = require, Core = GCore, data = gData,
          log = mod.log, game = theGame, national = nationalOf, formBase = formBase })
        G.register()
        -- how a change looks (option gimmick_look): the cut-in scenes over the window, else the form
        -- effects on the battler (src/gen12/gimmicks/look.lua)
        local lookCache = nil
        mod.events:on("mod.options_changed", function(ev)
          if type(ev) == "table" and ev.mod == mod.id then lookCache = nil end
        end)
        local function lookOption()
          if lookCache == nil then
            local okL, v = pcall(options.get, options, "gimmick_look")
            lookCache = okL and v == "inplace" and "inplace" or "cutin"
          end
          return lookCache
        end
        local GLook = loadSibling(mod, "src/gen12/gimmicks/look.lua")
        local GScene = HookSlot and loadSibling(mod, "src/gimmicks/scene.lua") or nil
        local look = GLook and GLook.new({ mod = mod, generation = generation, require = require,
          Scene = GScene, Scenes = GScene and loadSibling(mod, "src/gimmicks/scenes.lua") or nil,
          Timeline = GScene and loadSibling(mod, "src/gimmicks/timeline.lua") or nil, Slot = HookSlot,
          fx = readData("data/gimmick_fx.lua"), data = gData, formsFx = function() return mod.exports._formsFx end,
          Ess = loadSibling(mod, "src/ess_core.lua"), KEY = GCore.KEY, look = lookOption, game = theGame,
          log = mod.log, keys = loadSibling(mod, "src/gimmicks/keycaps.lua"),
          pattern = loadSibling(mod, "src/gimmicks/pattern.lua") }) or nil
        if look then
          local okL, errL = pcall(look.install)
          if not okL then mod.log:warn("the battle gimmicks' scenes are off: %s", tostring(errL)) end
        end
        local Bt = GBattle.new({ mod = mod, generation = generation, require = require, Core = GCore, data = gData,
          G = G, forms = function() return mod.exports._formsBattle end,
          mech = function() return mod.exports._mech end, option = shown, moveId = directMove, log = mod.log,
          look = look and look.play or nil })
        Bt.install()
        G.battle, G.look = Bt, look
        local GUi = loadSibling(mod, "src/gen12/gimmicks/ui.lua")
        if GUi then
          local okU, errU = pcall(GUi.install, { generation = generation, require = require, battle = Bt })
          if not okU then mod.log:warn("the battle gimmicks' move menu is off: %s", tostring(errU)) end
        end
        local Charms = loadSibling(mod, "src/charms.lua")
        local rows, optionOf = {}, {}
        for kind, key in pairs(GCore.KEY) do optionOf[key] = optionOf[key] or GCore.OPTION[kind] end
        for _, it in ipairs(gData.items or {}) do
          local need = GCore.KEY_BADGES[it.id]
          if need then
            rows[#rows + 1] = { id = it.id, index = it.index, name = it.name, gen2Name = it.gen2Name, badges = need }
          end
        end
        table.sort(rows, function(a, b) return a.badges < b.badges end)
        local keys = Charms and Charms.new({ mod = mod, generation = generation, require = require, rows = rows,
          log = mod.log, state = theGame, badges = G.badges,
          allowed = function(row) return option(optionOf[row.id] or "") end }) or nil
        if keys then
          keys.watch()
          G.keys = keys
        end
        G.look = look
        mod.exports._gimmicks12 = G
        -- exports.gimmicks: the same calls as on Gen 3 (src/gimmicks/api.lua)
        local GApi = loadSibling(mod, "src/gimmicks/api.lua")
        if GApi then
          -- (a move's class by its type, the Gen 1-3 split, unless Move Split's data says)
          local SPECIAL = { FIRE = true, WATER = true, GRASS = true, ELECTRIC = true, PSYCHIC = true, ICE = true,
                            DRAGON = true, DARK = true }
          mod.exports.gimmicks = GApi.new({ data = gData, Core = GCore, bag = mod.id,
            core = function() return G.core end,
            teraTypeOf = function(mon) return G.teraTypeOf(mon) end,
            facts = function(id)
              local g = theGame()
              local def = g and g.data and g.data.moves and g.data.moves[id]
              if type(def) ~= "table" then return nil end
              local t = (tostring(def.type or ""):gsub("_TYPE$", ""))
              local power = tonumber(def.power) or 0
              local cat = power <= 0 and "status" or def.category or (SPECIAL[t] and "special" or "physical")
              return { type = t, category = cat, power = power }
            end,
            moveId = function(num) return directMove and directMove(num) or nil end,
            foeAllowed = function(kind) return Bt.foeAllowed(kind) end,
            setPlanner = function(fn) return Bt.setPlanner(fn) end })
        end
        mod.log:info("battle gimmicks: %d items", #G.items)
      end)
      if not okG then mod.log:warn("the battle gimmicks are off: %s", tostring(errG)) end
    end
  end

  if vendingOn and itemState then
    local okV, err = pcall(function()
      local BadgeIds = loadSibling(mod, "src/gen12/type_badges.lua")
      local heldRows = readData("data/held_items.lua") or {}
      local V = Vending.new({ mod = mod, generation = generation, require = require, log = mod.log,
        machines = vendingData, screen = vendingScreen, items = itemRows, itemId = itemId, held = heldRows,
        tms = tmState and tmRows or {}, moves = readData("data/moves.lua"),
        gen3Items = loadSibling(mod, "data/items.lua"), icons = loadSibling(mod, "data/item_icons.lua"),
        formItems = formState and formData.items or nil,
        training = trainingState and trainingData.items or nil,
        gimmicks = mod.exports._gimmicks12 and (readData("data/gimmicks.lua") or {}).items or nil,
        typeId = BadgeIds and BadgeIds.idOf, hookSlot = HookSlot })
      V.registerSprites()
      V.install()
      mod.exports._vending = V
      mod.log:info("vending machines: %d", #V.machines)
    end)
    if not okV then mod.log:warn("the vending machines are off: %s", tostring(err)) end
  end

  -- the Mega Stones, Z-Crystals and Tera Shards in the Marts, each town by its Gym
  -- (src/gimmick_marts.lua, data/gimmick_marts.lua); only where the battle gimmicks registered
  if mod.exports._gimmicks12 then
    local okM, errM = pcall(function()
      local GimmickMarts = loadSibling(mod, "src/gimmick_marts.lua")
      local data = GimmickMarts and readData("data/gimmick_marts.lua")
      if not data then return end
      -- (Red, Blue and Yellow share their stores, as Gold, Silver and Crystal do)
      local all, gates = GimmickMarts.fromMachine(readData("data/vending.lua"))
      local plan = GimmickMarts.plan(data, generation == 1 and "red" or "gold", all)
      if plan then
        GimmickMarts.installGen12({ require = require, generation = generation, plan = plan,
          where = data.where[plan.platform], gates = gates, idOf = itemId, game = theGame, log = mod.log })
      end
    end)
    if not okM then mod.log:warn("Mega Stones, Z-Crystals and Tera Shards are not in the Marts: %s", tostring(errM)) end
  end

  -- Type Badges (src/gen12/type_badges.lua, the Gen 3 badges' colours and symbols)
  local Badges = loadSibling(mod, "src/gen12/type_badges.lua")
  local Glyphs = Badges and loadSibling(mod, "src/type_badges.lua")
  -- a mod's Gen 3 boxes in wide battles (Facets' BATTLE UI), measured so badges and chips follow them
  local BoxShape = loadSibling(mod, "src/box_shape.lua")
  -- the badges and the chips over the Pokemon's pictures
  local Front = loadSibling(mod, "src/gen12/front.lua")
  -- (Red's overlay draws: outside a box mod's own, at priority 0, so its boxes are drawn first)
  local OVERLAY_PRIORITY = 1
  if Badges and Glyphs then
    -- a battler's power-up mark under its badges (src/gen12/gimmicks/battle.lua's markOf)
    local function gimmickMark(battle, b)
      local G = mod.exports._gimmicks12
      local Bt = G and G.battle
      if not (Bt and battle and b) then return nil end
      local kind = Bt.markOf(battle, b)
      if kind == "primal" then
        local id = generation == 1 and (b.__ndxFormId or (b.mon and b.mon.species)) or b.species
        return tostring(id):find("KYOGRE", 1, true) and "primal_blue" or "primal_red"
      end
      return kind
    end
    local function badgeOpts(data)
      return { require = require, generation = generation, glyphs = Glyphs, data = data,
        enabled = function() return shown("type_badges") end, log = mod.log, shape = BoxShape, front = Front,
        mark = gimmickMark }
    end
    if generation == 1 then
      local badges = Badges.install(badgeOpts(nil))
      if badges then
        overlay(OVERLAY_PRIORITY)(Badges.overlayHook(badges))
      end
    else
      mod.events:on("game.ready", function(ev)
        local game = ev and ev.game or mod.game
        pcall(Badges.install, badgeOpts(game and game.data))
      end, 1)
    end
  end

  -- Stat Hints (src/gen12/stat_hints.lua, src/stat_hints.lua's chips): the stages as the mechanics
  -- layer keeps them (its adapter is cached on the battle)
  local Hints = loadSibling(mod, "src/gen12/stat_hints.lua")
  local HintCore = Hints and loadSibling(mod, "src/stat_hints.lua")
  -- Type Hints (src/gen12/effect_hint.lua): what the move being picked does to the foe, at the head
  -- of its Stat Hints chips
  local HintWords = HintCore and loadSibling(mod, "src/effect_hint.lua")
  local Hint12 = HintWords and loadSibling(mod, "src/gen12/effect_hint.lua")
  local typeHints = Hint12 and Hint12.new({ require = require, generation = generation, words = HintWords,
    enabled = function() return shown("type_hints") end, mech = function() return mod.exports._mech end,
    log = mod.log }) or nil
  mod.exports._typeHints = typeHints
  local hintState                        -- the live Stat Hints state (OmniUI's cards read it)
  if Hints and HintCore then
    local function stage(battle, battler, key)
      local mech = mod.exports._mech
      if not (mech and mech.adapter and battle and battler) then return 0 end
      local A = mech.adapter.adapter(battle, mech.deps)
      -- Red with one Special (no Sp. Def of ours): it shows once, as SPA
      if generation == 1 and key == "spDef" and not (mech.core and mech.core.spDefOf) then return 0 end
      return A:stage(battler, key)
    end
    local function hintOpts(data)
      return { require = require, generation = generation, core = HintCore, stage = stage, data = data,
        enabled = function() return shown("stat_hints") end, log = mod.log, shape = BoxShape, front = Front }
    end
    if generation == 1 then
      local hints = Hints.install(hintOpts(nil))
      hintState = hints
      if hints then
        hints.hint = typeHints and typeHints.forFoe or nil
        overlay(OVERLAY_PRIORITY)(Hints.overlayHook(hints))
      end
    else
      mod.events:on("game.ready", function(ev)
        local game = ev and ev.game or mod.game
        local ok, st = pcall(Hints.install, hintOpts(game and game.data))
        if ok and st then
          hintState = st
          st.hint = typeHints and typeHints.forFoe or nil
        end
      end, 1)
    end
  end

  -- OmniUI (optional): its registries outlive a game switch, so the Gen 3 DYNAMAX Summary tab
  -- (src/omni.lua) comes off here; the type badges, Stat Hints and move classes go on its battle
  -- cards (src/gen12/omni.lua)
  local OmniBridge = loadSibling(mod, "src/omni.lua")
  local Omni12 = OmniBridge and loadSibling(mod, "src/gen12/omni.lua")
  if OmniBridge then
    local readyGame
    mod.events:on("game.ready", function(ev)
      readyGame = ev and ev.game or readyGame
      pcall(function()
        local found = type(mod.find) == "function" and mod.find("omni_ui") or nil
        local api = type(found) == "table" and found.exports or nil
        OmniBridge.uninstallTab(api)
        if Omni12 and api then
          local ok, err = pcall(Omni12.install, api, { require = require, generation = generation,
            layout = OmniBridge, badges = Badges, colors = Glyphs and Glyphs.COLORS, chips = HintCore,
            hints = function() return hintState end, option = shown,
            game = function() return readyGame or mod.game end,
            mech = function() return mod.exports._mech end, hint = typeHints })
          if not ok then mod.log:warn("OmniUI cards: %s", tostring(err)) end
        end
      end)
    end)
  end

  -- Bigger PC: 40 boxes; those past the cart's count are kept in this mod's save data on disk
  local BigPc = loadSibling(mod, "src/gen12/big_pc.lua")
  local pc = BigPc and BigPc.install({ require = require, generation = generation,
    enabled = function() return option("big_pc") end, log = mod.log })
  if pc then
    local pcGame                         -- the game game.ready handed over: the live one
    mod.events:on("game.ready", function(ev) pcGame = ev and ev.game or mod.game end, 1)
    mod.events:on("save.loading", function(ev) pcall(pc.loading, ev and ev.raw) end)
    mod.events:on("session.ending", function() pcall(pc.ending) end)
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id and ev.key == "big_pc" then
        local g = pcGame or mod.game
        pcall(pc.toggle, g and g.save)
      end
    end)
  end

  -- Bigger Bag: more room in the Bag and the PC's item storage (src/gen12/bigger_bag.lua)
  local BiggerBag = loadSibling(mod, "src/gen12/bigger_bag.lua")
  local bigBag = BiggerBag and BiggerBag.install({ require = require, generation = generation,
    enabled = function() return option("bigger_bag") end, log = mod.log })
  if bigBag then
    local bagGame                        -- the game game.ready handed over: the live one
    mod.events:on("game.ready", function(ev)
      bagGame = ev and ev.game or mod.game
      pcall(bigBag.apply, bagGame and bagGame.data)
    end, 1)
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id and ev.key == "bigger_bag" then
        local g = bagGame or mod.game
        pcall(bigBag.apply, g and g.data)
      end
    end)
  end

  -- mod.exports: src/api.lua (the Gen 3 path's, as it is) over this path's species
  local Api = loadSibling(mod, "src/api.lua")
  local GenApi = loadSibling(mod, "src/gen12/api.lua")
  if Api and GenApi and speciesState then
    GenApi(mod, { api = Api, species = speciesState, evolutions = evoState, generation = generation,
      art = pictures, clockSource = clockSource, formLabel = Labels and Labels.label or nil })
    -- the read API a battle or stats mod expects of a National Dex (apiVersion 9: moveById,
    -- moveFlags, abilityById, statsBySpecies, ...), over the exports above
    local DexApi = loadSibling(mod, "src/gen12/dex_api.lua")
    if DexApi and Types then
      local ok, err = pcall(DexApi, mod, { generation = generation, types = Types, species = speciesState,
        direct = directMove, evolutions = evoState,
        load = function(path) return loadSibling(mod, path) end })
      if not ok then mod.log:warn("read API: %s", tostring(err)) end
    end
    -- a Pokemon's traits for another mod's summary (src/gen12/traits_api.lua): traitsOf(mon [, data])
    -- -> { nature, natureName, raises, lowers, ability, abilityName, abilityText, gender, item, spDef }
    -- or nil (an Egg, or the move mechanics off); data defaults to the running game's
    local traits = moveState and moveState.traits
    if traits then
      local exports = mod.exports
      exports.traitsOf = function(mon, data)
        if data == nil then data = mod.game and mod.game.data end
        local ok, out = pcall(traits.of, mon, data, exports.abilityById)
        return ok and out or nil
      end
    end
    -- moveCategory(id, battle) -> "physical" | "special": a move's class in `battle` (nil outside one) by
    -- the Move Split option ; nil with the option off, in a link battle, and for a move with no class of
    -- its own: its type's class then, the game's way. In place of src/api.lua's, which asks Gen 3's engine
    local core = moveState and moveState.core
    mod.exports.moveCategory = function(id, battle)
      if not (core and core.moveCategory) then return nil end
      local ok, by = pcall(core.moveCategory, { id = id }, battle)
      return ok and by or nil
    end
    -- each sprite's measured height, for height charts (src/art_heights.lua, as on Gen 3)
    local ArtHeights = loadSibling(mod, "src/art_heights.lua")
    if ArtHeights then
      pcall(ArtHeights, mod, { read = function(path) return loadSibling(mod, path) end })
    end
    -- the candies' ids, as on Gen 3 (a reward mod can give them)
    if candyState and #candyState.registered > 0 then
      local ids = {}
      for k, v in pairs(Candies.ids) do ids[k] = v end
      mod.exports.expCandies = ids
    end
  else
    -- the bare minimum, so a caller can still tell the mod is here
    local exports = mod.exports
    exports.apiVersion = 2
    exports.isActive = function() return true end
    exports.provider = function() return "national_dex_gen3" end
    exports.generation = function() return generation end
  end

  -- optional: WoobleDex's achievements in Recomp Achievements (src/achievements.lua), counted from
  -- save.pokedex (Red seen / owned, Gold seen / caught, keyed by species id; a form by its own id)
  local Achievements = loadSibling(mod, "src/achievements.lua")
  local achievementRows = Achievements and loadSibling(mod, "data/achievements.lua")
  if Achievements and achievementRows and speciesState then
    local species, forms = {}, {}
    for dex, entry in pairs(speciesState.byDex) do
      species[#species + 1] = { dex = dex, legendary = entry.data.legendary, mythical = entry.data.mythical }
    end
    for _, entry in ipairs(speciesState.forms) do
      local r = entry.data
      forms[#forms + 1] = { id = entry.id, form = r.form, baseSpecies = entry.base or r.baseSpecies,
        baseDex = r.baseDex, slot = r.slot }
    end
    local okA, errA = pcall(Achievements.install, mod, { data = achievementRows, species = species,
      forms = forms, reader = pokedexReader, log = mod.log })
    if not okA then mod.log:warn("achievements are off: %s", tostring(errA))
    elseif type(errA) == "table" and type(errA.markDirty) == "function" then
      achievementState = errA
      mod.exports._achievements = errA
      -- (src/gen12/dex.lua marks a form's base on these events, maybe after the achievements
      -- counted: they count again at the next map change)
      for _, name in ipairs({ "pokemon.caught", "pokemon.evolved", "pokemon.received", "battle.ended",
          "save.loaded" }) do
        mod.events:on(name, function() achievementState.markDirty() end, -10)
      end
    end
  end

  shared = nil                           -- (each user keeps what it needs of the shared files)
  mod.log:info("Gen %d path loaded", generation)
end
