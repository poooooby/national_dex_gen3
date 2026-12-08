-- Form changes on Red / Blue / Yellow and Gold / Silver / Crystal (src/forms/core.lua has the
-- rules; data/form_changes.lua lists them): the game's side, outside a battle.
--
--   local G = Gen12Forms.new(opts)   opts: { mod, generation, require, core, data, clock, log }
--   G.register()   while mods load: the form items (the Gracidea) and their Bag use
--   G.install()    while mods load too: what turns a form back
--   G.forms()      the core, once a game is running (it needs the game's species)
--
-- A species here is its id ("SHAYMIN", "SHAYMIN_SKY"), which is what a Pokemon's `species` holds,
-- so a kept form is the Pokemon's species and nothing of ours is saved with it. What ends it:
--   the PC      Red: every deposit ends in PikachuFollower.modifyHappiness(save, "DEPOSITED", mon)
--               (on all three versions; it only acts on Yellow); Gold: Boxes.enterBox, which every
--               way into a box calls
--   Day Care    Gold: Breeding.deposit; Red: the gentleman's and our Day Care Lady's Pokemon are
--               looked at with the party (their code is a map script / src/gen12/breeding_red.lua)
--   night       Red: the device's clock; Gold: its own (NITE). Checked on entering a map, on
--               loading, after a battle, when Gold's time of day turns, and every few steps while
--               a form that minds the night is in the party
--   a status    the same checks outside a battle; in one, src/forms/battle_red.lua / battle_gold.lua
--   saving      a sweep of the boxes and the Day Care
local Gen12Forms = {}

local STEP_EVERY = 8
local STATUS = { FRZ = "FRZ", FREEZE = "FRZ", SLP = "SLP", SLEEP = "SLP", PSN = "PSN", POISON = "PSN",
  TOX = "PSN", BRN = "BRN", BURN = "BRN", PAR = "PAR", PARALYZE = "PAR" }
Gen12Forms.GEN1_EFFECT = "NDX_FORM_ITEM"
Gen12Forms.NO_EFFECT = { [1] = "It won't have any\neffect.", [2] = "It won't have any\neffect." }

function Gen12Forms.statusOf(mon)
  local s = mon and mon.status
  return type(s) == "string" and STATUS[s:upper()] or nil
end

function Gen12Forms.new(opts)
  local mod, gen, require, log = opts.mod, opts.generation, opts.require, opts.log
  local G = { items = {}, watch = false }
  local live              -- the running game (game.ready hands it over)
  local F

  local function req(name)
    local ok, m = pcall(require, name)
    return ok and type(m) == "table" and m or nil
  end
  local function game() return live or mod.game end
  local function dataOf() local g = game(); return g and g.data end
  local function saveOf() local g = game(); return g and g.save end

  -- the Pokemon becomes that species: its stats, with HP following the max as an evolution's
  -- does; no Pokedex entry, no event. (A form shares its base's name.)
  function G.setSpecies(mon, id)
    local data = dataOf()
    local def = data and data.pokemon and data.pokemon[id]
    if not (def and type(mon) == "table") then return false end
    local oldHp = tonumber(mon.hp) or 0
    if gen == 1 then
      local Stats = req("src.pokemon.Stats")
      if not Stats then return false end
      local old = mon.stats
      mon.species = id
      mon.stats = Stats.calc(def, mon.level or 1, mon.dvs or {}, mon.statExp)
      local newMax, oldMax = mon.stats.hp, old and old.hp or mon.stats.hp
      mon.hp = oldHp > 0 and math.max(1, math.min(newMax, oldHp + math.max(0, newMax - oldMax))) or 0
    else
      local Mon = req("src.battle.gen2.Mon")
      if not Mon then return false end
      local oldMax = tonumber(mon.maxHp) or (mon.stats and mon.stats.hp) or 1
      mon.species = id
      Mon.refreshStats(mon, data)
      local newMax = tonumber(mon.maxHp) or oldMax
      mon.hp = oldHp > 0 and math.max(1, math.min(newMax, oldHp + math.max(0, newMax - oldMax))) or 0
    end
    return true
  end

  function G.isNight()
    if gen == 2 then
      local Palettes = req("src.world.gen2.Palettes")
      if Palettes and Palettes.clockDaytime then
        -- (the game's own hour: the device's through the time the player set)
        local GameClock, save = req("src.core.gen2.Clock"), saveOf()
        local okH, hour = pcall(function() return GameClock and save and GameClock.hour(save) end)
        local ok, now = pcall(Palettes.clockDaytime, okH and tonumber(hour) or nil)
        if ok and type(now) == "string" then return now == "NITE" or now == "NITE_F" end
      end
    end
    return opts.clock.isNight(nil, "device")
  end

  -- today as a day count (the device's date; only differences matter)
  function G.day()
    local ok, t = pcall(os.time)
    return ok and tonumber(t) and math.floor(t / 86400) or 0
  end

  function G.forms()
    if F then return F end
    local data = dataOf()
    if not (data and data.pokemon) then return nil end
    F = opts.core.new(opts.data, {
      keyOf = function(id) return data.pokemon[id] ~= nil and id or nil end,
      speciesOf = function(mon) return mon.species end,
      setSpecies = G.setSpecies,
      status = Gen12Forms.statusOf,
      isNight = function() return G.isNight() end,
      -- what it holds, as a rule's slug: Gold keeps it on the Pokemon, Red in our bag on it
      held = function(mon)
        local id
        if gen == 1 then
          local bag = type(mon.extra) == "table" and mon.extra[mod.id]
          id = type(bag) == "table" and bag.item or nil
        else
          id = mon.item
        end
        if type(id) ~= "string" or id == "" or id == "NO_ITEM" then return nil end
        return (id:lower():gsub("_", "-"))
      end,
      -- its moves, by National move number (only a move this game runs outright)
      knows = function(mon, n)
        local id = opts.moveId and opts.moveId(n)
        if not id then return false end
        for _, slot in ipairs(mon.moves or {}) do
          if slot.id == id then return true end
        end
        return false
      end,
      learn = function(mon, n)
        local id = opts.moveId and opts.moveId(n)
        local def = id and data.moves and data.moves[id]
        mon.moves = mon.moves or {}
        if not def or #mon.moves >= 4 then return false end
        for _, slot in ipairs(mon.moves) do if slot.id == id then return false end end
        local slot = { id = id, pp = def.pp or 0 }
        if gen == 2 then slot.maxPp = def.pp or 0 end
        mon.moves[#mon.moves + 1] = slot
        return true
      end,
      forget = function(mon, n)
        local id = opts.moveId and opts.moveId(n)
        for i, slot in ipairs(mon.moves or {}) do
          if id and slot.id == id then table.remove(mon.moves, i); return true end
        end
        return false
      end,
      replace = function(mon, from, to)
        local a, b = opts.moveId and opts.moveId(from), opts.moveId and opts.moveId(to)
        local def = b and data.moves and data.moves[b]
        if not (a and def) then return false end
        for _, slot in ipairs(mon.moves or {}) do
          if slot.id == a then
            slot.id, slot.pp, slot.ppUps = b, def.pp or 0, nil
            if gen == 2 or slot.maxPp ~= nil then slot.maxPp = def.pp or 0 end
            return true
          end
        end
        return false
      end,
      moveCount = function(mon) return #(mon.moves or {}) end,
      bag = function(mon, create)
        if type(mon.extra) ~= "table" then
          if not create then return nil end
          mon.extra = {}
        end
        local bag = mon.extra[mod.id]
        if type(bag) ~= "table" and create then
          bag = {}
          mon.extra[mod.id] = bag
        end
        return type(bag) == "table" and bag or nil
      end,
      day = function() return G.day() end,
      partyMax = 6,
      name = function(mon)
        local def = data.pokemon[mon.species]
        return mon.nickname or (def and def.name) or tostring(mon.species)
      end,
      changed = function(_, rule, toForm)
        local dex = saveOf() and saveOf().pokedex
        if not (toForm and type(dex) == "table") then return end
        for _, k in ipairs({ "seen", "owned", "caught" }) do
          if type(dex[k]) == "table" then dex[k][rule.formKey] = true end
        end
      end,
    })
    return F
  end

  local function cry(id)
    local Sound = req("src.core.Sound")
    local data = dataOf()
    if Sound and Sound.playCry and data then pcall(Sound.playCry, data, id) end
  end

  local bySlug = {}
  for _, it in ipairs(opts.data.items or {}) do bySlug[it.id] = it end

  -- Red: one effect for every form item; the item is ctx.itemId
  local function gen1Use(ctx)
    local forms, it = G.forms(), bySlug[ctx and ctx.itemId]
    local mon = ctx and ctx.target
    if not (forms and it and type(mon) == "table") then return "failed", { Gen12Forms.NO_EFFECT[1] } end
    local save = saveOf()
    local ok, text, rule, toForm = forms.use(mon, it.slug, { party = save and save.party })
    if not ok then return "failed", { Gen12Forms.NO_EFFECT[1] } end
    G.watch = true
    cry(toForm and rule.formKey or rule.baseKey)
    return rule.change.keep and "kept" or "consumed", { text }
  end
  -- Gold: the record of each item
  local function gen2Use(ctx)
    local forms, it = G.forms(), bySlug[ctx and ctx.item]
    local mon = ctx and ctx.mon
    if not (forms and it and type(mon) == "table") or ctx.battle then
      return { used = false, text = Gen12Forms.NO_EFFECT[2] }
    end
    local save = saveOf()
    local ok, text, rule, toForm = forms.use(mon, it.slug, { party = save and save.party })
    if not ok then return { used = false, text = Gen12Forms.NO_EFFECT[2] } end
    G.watch = true
    cry(toForm and rule.formKey or rule.baseKey)
    return { used = true, keep = rule.change.keep and true or nil, text = text }
  end
  G.gen1Use, G.gen2Use = gen1Use, gen2Use

  -- -> the ids registered
  function G.register()
    local items, effects = mod.content.items, mod.content.item_effects
    local firstError
    if gen == 1 then
      local ok, err = pcall(effects.register, effects, Gen12Forms.GEN1_EFFECT,
        { use = gen1Use, needsTarget = true, battle = false })
      if not ok then
        if log then log:warn("form items cannot be used: %s", tostring(err)) end
        return G.items
      end
    end
    for _, it in ipairs(opts.data.items or {}) do
      local rec = { id = it.id, name = it.name, price = it.price }
      if gen == 1 then
        rec.effect, rec.needsTarget = Gen12Forms.GEN1_EFFECT, true
      else
        rec.index, rec.pocket = it.gen2Index, "ITEM"
        rec.fieldMenu, rec.battleMenu = "ITEMMENU_PARTY", "ITEMMENU_NOUSE"
        rec.canToss, rec.canSelect = true, false
        rec.heldEffect, rec.heldParameter = "HELD_NONE", 0
        rec.description = it.gen2Description
      end
      local ok, err = true, nil
      if items:get(it.id) == nil then
        ok, err = pcall(items.register, items, it.id, rec)
        if not ok and rec.index then
          rec.index = nil
          ok, err = pcall(items.register, items, it.id, rec)
        end
        if ok and gen == 2 then
          ok, err = pcall(effects.register, effects, it.id,
            { action = "form", field = true, needsTarget = true, use = gen2Use })
        end
      end
      if ok then G.items[#G.items + 1] = it.id
      else firstError = firstError or (it.id .. ": " .. tostring(err)) end
    end
    if firstError and log then log:warn("form items: %s", firstError) end
    return G.items
  end

  -- the Day Care's Pokemon: Red's gentleman and our lady, Gold's couple
  local function dayCareMons(save)
    local out = {}
    if type(save) ~= "table" then return out end
    if type(save.daycare) == "table" and save.daycare.mon then out[#out + 1] = save.daycare.mon end
    local dc = save.dayCare
    if type(dc) == "table" then
      if dc.man and dc.man.mon then out[#out + 1] = dc.man.mon end
      if dc.lady and dc.lady.mon then out[#out + 1] = dc.lady.mon end
    end
    local ours = type(save.modData) == "table" and save.modData[mod.id]
    local breeding = type(ours) == "table" and ours.breeding
    if type(breeding) == "table" and type(breeding.lady) == "table" then out[#out + 1] = breeding.lady end
    return out
  end

  -- night and status for the party; the Day Care's Pokemon are no form the Day Care ends
  function G.tick()
    local forms, save = G.forms(), saveOf()
    if not (forms and type(save) == "table") then G.watch = false; return 0 end
    local n = forms.tickAll(save.party)
    n = n + forms.sweep(dayCareMons(save), "daycare")
    G.watch = forms.watching(save.party)
    return n
  end

  function G.sweepBoxes()
    local forms, save = G.forms(), saveOf()
    if not (forms and type(save) == "table") then return 0 end
    local n = forms.sweep(dayCareMons(save), "daycare")
    for _, box in pairs(type(save.boxes) == "table" and save.boxes or {}) do
      if type(box) == "table" then n = n + forms.sweep(box, "pc") end
    end
    return n
  end

  local function hubOf(module)
    local hub = rawget(module, "__ndxForms")
    if not hub then
      hub = {}
      rawset(module, "__ndxForms", hub)
    end
    return hub
  end

  function G.install()
    if gen == 1 then
      local Follower = req("src.world.PikachuFollower")
      if Follower and type(Follower.modifyHappiness) == "function" then
        local hub = hubOf(Follower)
        hub.deposited = function(mon)
          local forms = G.forms()
          return forms and forms.revert(mon, "pc")
        end
        if not hub.wrapped then
          hub.wrapped = true
          local orig = Follower.modifyHappiness
          Follower.modifyHappiness = function(save, reason, mon, ...)
            if reason == "DEPOSITED" and hub.deposited then pcall(hub.deposited, mon) end
            return orig(save, reason, mon, ...)
          end
        end
      elseif log then
        log:warn("form changes: the PC does not end a form")
      end
    else
      local Boxes = req("src.core.gen2.Boxes")
      if Boxes and type(Boxes.enterBox) == "function" then
        local hub = hubOf(Boxes)
        hub.enter = function(mon)
          local forms = G.forms()
          return forms and forms.revert(mon, "pc")
        end
        if not hub.wrapped then
          hub.wrapped = true
          local orig = Boxes.enterBox
          Boxes.enterBox = function(mon, ...)
            if hub.enter then pcall(hub.enter, mon) end
            return orig(mon, ...)
          end
        end
      elseif log then
        log:warn("form changes: the PC does not end a form")
      end
      local Breeding = req("src.core.gen2.Breeding")
      if Breeding and type(Breeding.deposit) == "function" then
        local hub = hubOf(Breeding)
        hub.deposit = function(save, partyIndex)
          local forms = G.forms()
          local mon = forms and type(save) == "table" and type(save.party) == "table" and save.party[partyIndex]
          return mon and forms.revert(mon, "daycare")
        end
        if not hub.wrapped then
          hub.wrapped = true
          local orig = Breeding.deposit
          Breeding.deposit = function(data, save, which, partyIndex, ...)
            if hub.deposit then pcall(hub.deposit, save, partyIndex) end
            return orig(data, save, which, partyIndex, ...)
          end
        end
      end
    end

    local steps = 0
    local function tick() pcall(G.tick) end
    mod.events:on("game.ready", function(ev)
      live = ev and ev.game or mod.game
      F = nil
      tick()
    end)
    mod.events:on("map.entered", tick)
    mod.events:on("save.loaded", tick)
    mod.events:on("battle.ended", tick)
    mod.events:on("pokemon.move_learned", tick)
    mod.events:on("world.tod_changed", tick)
    mod.events:on("world.stepped", function()
      if not G.watch then return end
      steps = steps + 1
      if steps >= STEP_EVERY then steps = 0; tick() end
    end)
    mod.events:on("save.writing", function() pcall(G.sweepBoxes) end)
    return true
  end

  return G
end

return Gen12Forms
