-- Form changes on Red / Blue / Yellow and Gold / Silver / Crystal (src/forms/core.lua has the
-- rules; data/form_changes.lua lists them): the game's side, outside a battle.
--
--   local G = Gen12Forms.new(opts)   opts: { mod, generation, require, core, data, clock, clockSource, log }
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
    -- (Clock Source: Gold's own clock unless the player picked the device's)
    if gen == 2 and not (opts.clockSource and opts.clockSource() == "device") then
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

  -- The ground under the player, as Burmy's cloaks count it: "plant" | "sandy" | "trash".
  -- Gold names each map's environment; Red is told by the map's tileset.
  local GOLD_GROUND = { CAVE = "sandy", DUNGEON = "sandy", INDOOR = "trash", GATE = "trash", TOWN = "plant",
    ROUTE = "plant" }
  local RED_OUTDOORS = { OVERWORLD = true, FOREST = true, PLATEAU = true }
  function G.ground()
    local g = game()
    if type(g) ~= "table" then return nil end
    if gen == 2 then
      local map = type(g.world) == "table" and g.world.map
      local env = type(map) == "table" and type(map.def) == "table" and map.def.environment
      return env and GOLD_GROUND[tostring(env):upper()] or nil
    end
    local ow = g.overworld
    local map = type(ow) == "table" and (ow.map or (type(ow.world) == "table" and ow.world.map)) or g.map
    local tileset = type(map) == "table" and type(map.def) == "table" and map.def.tileset
    if not tileset then return nil end
    tileset = tostring(tileset):upper()
    if RED_OUTDOORS[tileset] then return "plant" end
    if tileset == "CAVERN" then return "sandy" end
    return "trash"
  end

  -- the season: a season a month, as the games that have them count (January is spring)
  function G.season()
    local ok, t = pcall(os.date, "*t")
    local month = ok and type(t) == "table" and tonumber(t.month) or 1
    return ({ "spring", "summer", "autumn", "winter" })[(month - 1) % 4 + 1]
  end

  local function dvValue(mon)
    local dvs = type(mon.dvs) == "table" and mon.dvs or {}
    return (dvs.attack or 0) * 4096 + (dvs.defense or 0) * 256 + (dvs.speed or 0) * 16
      + (dvs.special or dvs.specialAttack or 0)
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
      season = function() return G.season() end,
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
      -- the looks (data/form_looks.lua): the DVs decide them, as the evolutions read them
      -- (src/gen12/evolutions.lua: the DVs as one number, its nature that % 25, Gold's gender)
      personality = function(mon) return dvValue(mon) * 65536 end,
      nature = function(mon) return dvValue(mon) % 25 end,
      female = function(mon, ratio)
        local dvs = type(mon.dvs) == "table" and mon.dvs or {}
        return ((dvs.attack or 0) * 16 + (dvs.speed or 0)) <= ratio
      end,
      looked = function(mon, id)
        local dex = G.ownLook and saveOf() and saveOf().pokedex
        if type(dex) ~= "table" then return end
        for _, k in ipairs({ "seen", "owned", "caught" }) do
          if type(dex[k]) == "table" then dex[k][id] = true end
        end
      end,
    }, opts.looks)
    return F
  end

  local function cry(id)
    local Sound = req("src.core.Sound")
    local data = dataOf()
    if Sound and Sound.playCry and data then pcall(Sound.playCry, data, id) end
  end

  local bySlug = {}
  for _, it in ipairs(opts.data.items or {}) do bySlug[it.id] = it end

  -- The change's effect over the screen (src/forms/fx_gb.lua X.scene), for a change the player
  -- made outside a battle: from species `was` to the Pokemon's own now. -> true when it plays
  -- (it plays the cry itself, as the picture changes)
  function G.playScene(was, mon, text, onDone)
    local X, forms = opts.fx, G.forms()
    local now = type(mon) == "table" and mon.species
    if not (X and X.scene and forms and was and now) or was == now then return false end
    local rule, toForm = forms.byForm[now], true
    if not rule then rule, toForm = forms.byForm[was], false end
    if not rule then return false end
    -- (text false: no line of the scene's own)
    if text == nil then
      local okT, line = pcall(forms.line, rule, toForm, mon)
      text = okT and line or nil
    end
    local ok, played = pcall(X.scene, was, now, rule, toForm, { cry = now, text = text or nil, mon = mon, onDone = onDone })
    return ok and played == true
  end
  G.game = game

  -- A form's own move (Rotom's Overheat, Dusk Mane's Sunsteel Strike) that found no free slot as
  -- the form was taken: the game's own "delete an older move?" prompt, once the change has been
  -- shown. -> the function that offers it, or nil when there is nothing to offer
  local function offer(mon, rule, toForm)
    local id = toForm and rule and rule.learn and opts.moveId and opts.moveId(rule.learn)
    local data = dataOf()
    if not (id and data and data.moves and data.moves[id]) then return nil end
    for _, slot in ipairs(mon.moves or {}) do if slot.id == id then return nil end end
    return function()
      local g = game()
      if not g then return end
      if gen == 1 then
        local Screens = req("src.ui.Screens")
        if Screens and Screens.push then pcall(Screens.push, g, "MoveLearnMenu", mon, id, function() end) end
      elseif type(g.learnMoveOn) == "function" then
        pcall(g.learnMoveOn, g, mon, id, function() end)
      end
    end
  end
  G.offer = offer

  -- The list an item with `choose` shows for this Pokemon (the Rotom Catalog, the Grooming Clippers),
  -- where the game can show one. -> opened, the line the item's own message shows meanwhile
  local function chooseForm(mon, it)
    local X, forms = opts.fx, G.forms()
    local spec = it and it.choose
    local choices = spec and X and X.choose and forms and forms.choices(mon, it.slug)
    if not choices then return false end
    local options = {}
    for _, c in ipairs(choices) do
      options[#options + 1] = { label = c.rule and (c.rule.label or c.rule.form) or spec.base or "Its own form",
        note = c.rule and c.rule.note or spec.baseNote, current = c.current, rule = c.rule, page = c.rule and c.rule.page or spec.basePage,
        key = c.rule and c.rule.formKey or forms.baseKeyOf(mon) }
    end
    local ok, opened = pcall(X.choose, { title = spec.title, style = spec.style, heading = spec.heading,
      kicker = spec.kicker, folio = spec.folio, mon = mon, options = options, onPick = function(o)
      if not o or o.current then return end
      local was = mon.species
      local done, text, rule, toForm = forms.choose(mon, it.slug, o.rule)
      if not done then return end
      G.watch = true
      local after = offer(mon, rule, toForm)
      if not G.playScene(was, mon, text, after) then
        cry(toForm and rule.formKey or rule.baseKey)
        if after then after() end
      end
    end })
    return ok and opened == true, spec.prompt or (it.name .. "...")
  end
  G.chooseForm = chooseForm

  -- The Ability Patch: the Pokemon's hidden ability instead of its own, and back with another.
  -- -> done, the line
  local function patch(mon)
    local mech = mod.exports and mod.exports._mech
    local core, data = mech and mech.core, dataOf()
    if not (core and core.hiddenFor and data and type(mon) == "table") or mon.isEgg then return false end
    local record = data.pokemon and data.pokemon[mon.species]
    local hidden = (core.special and core.special(mon)) or core.hiddenFor(record)
    if not hidden then return false end
    mon.extra = type(mon.extra) == "table" and mon.extra or {}
    local bag = mon.extra[mod.id]
    if type(bag) ~= "table" then bag = {}; mon.extra[mod.id] = bag end
    bag.hiddenAbility = not (bag.hiddenAbility == true) or nil
    local now = core.abilityForMon(record, mon.dvs, mon)
    local def = data.pokemon[mon.species]
    local name = mon.nickname or (def and def.name) or tostring(mon.species)
    return true, ("%s's ability became %s!"):format(name, core.abilityName(now))
  end
  G.patch = patch

  -- An item that puts an ability no species has on a Pokemon (Ash's Cap: Battle Bond on a
  -- Greninja), and takes it off again. -> done, the line
  local function giveSpecial(mon, spec, on)
    local mech = mod.exports and mod.exports._mech
    local core, data = mech and mech.core, dataOf()
    if not (core and core.special and data and type(mon) == "table" and type(spec) == "table") or mon.isEgg then return false end
    local base = tostring(spec.base)
    local species = tostring(mon.species or "")
    if species ~= base and species:sub(1, #base + 1) ~= base .. "_" then return false end
    mon.extra = type(mon.extra) == "table" and mon.extra or {}
    local bag = mon.extra[mod.id]
    if type(bag) ~= "table" then bag = {}; mon.extra[mod.id] = bag end
    -- (for good: its hidden ability is this one from now on, and is switched on. A second one
    -- has nothing to do, unless the caller asks for it on again: `on`)
    if bag.specialAbility == spec.ability and not on then return false end
    bag.specialAbility, bag.hiddenAbility = spec.ability, true
    local now = core.abilityForMon(data.pokemon and data.pokemon[mon.species], mon.dvs, mon)
    local def = data.pokemon and data.pokemon[mon.species]
    local name = mon.nickname or (def and def.name) or tostring(mon.species)
    return true, ("%s's ability became %s!"):format(name, core.abilityName(now))
  end
  G.giveSpecial = giveSpecial

  -- Red: one effect for every form item; the item is ctx.itemId
  local function gen1Use(ctx)
    local forms, it = G.forms(), bySlug[ctx and ctx.itemId]
    local mon = ctx and ctx.target
    if it and it.special then
      local done, line = giveSpecial(mon, it.special)
      if not done then return "failed", { Gen12Forms.NO_EFFECT[1] } end
      return "consumed", { line }
    end
    if it and it.patch then
      local done, line = patch(mon)
      if not done then return "failed", { Gen12Forms.NO_EFFECT[1] } end
      return "consumed", { line }
    end
    if not (forms and it and type(mon) == "table") then return "failed", { Gen12Forms.NO_EFFECT[1] } end
    local save = saveOf()
    local was = mon.species
    local opened, prompt = chooseForm(mon, it)
    if opened then return "kept", { prompt } end
    local ok, text, rule, toForm = forms.use(mon, it.slug, { party = save and save.party })
    -- (said with its reason when there is one: night, a full party, a partner missing)
    if not ok then return "failed", { text ~= opts.core.NO_EFFECT and text or Gen12Forms.NO_EFFECT[1] } end
    G.watch = true
    local after = offer(mon, rule, toForm)
    -- (the game shows the item's line itself: the scene shows none, so it is not there twice)
    if not G.playScene(was, mon, false, after) then
      cry(toForm and rule.formKey or rule.baseKey)
      if after then after() end
    end
    return rule.change.keep and "kept" or "consumed", { text }
  end
  -- Gold: the record of each item
  local function gen2Use(ctx)
    local forms, it = G.forms(), bySlug[ctx and ctx.item]
    local mon = ctx and ctx.mon
    if it and it.special and not (ctx and ctx.battle) then
      local done, line = giveSpecial(mon, it.special)
      if not done then return { used = false, text = Gen12Forms.NO_EFFECT[2] } end
      return { used = true, text = line }
    end
    if it and it.patch and not (ctx and ctx.battle) then
      local done, line = patch(mon)
      if not done then return { used = false, text = Gen12Forms.NO_EFFECT[2] } end
      return { used = true, text = line }
    end
    if not (forms and it and type(mon) == "table") or ctx.battle then
      return { used = false, text = Gen12Forms.NO_EFFECT[2] }
    end
    local save = saveOf()
    local was = mon.species
    local opened, prompt = chooseForm(mon, it)
    if opened then return { used = true, keep = true, text = prompt } end
    local ok, text, rule, toForm = forms.use(mon, it.slug, { party = save and save.party })
    if not ok then return { used = false, text = text ~= opts.core.NO_EFFECT and text or Gen12Forms.NO_EFFECT[2] } end
    G.watch = true
    local after = offer(mon, rule, toForm)
    if not G.playScene(was, mon, false, after) then
      cry(toForm and rule.formKey or rule.baseKey)
      if after then after() end
    end
    return { used = true, keep = rule.change.keep and true or nil, text = text }
  end
  G.gen1Use, G.gen2Use = gen1Use, gen2Use

  -- Would this item (its id) do something to the Pokemon now? Nothing changes. -> true | false,
  -- or nil for an item that is not one of these
  function G.ableWith(id, mon)
    local forms, it = G.forms(), bySlug[id]
    if not it then return nil end
    if type(mon) ~= "table" or mon.isEgg then return false end
    local mech = mod.exports and mod.exports._mech
    local core, data = mech and mech.core, dataOf()
    if it.special then
      local base, species = tostring(it.special.base), tostring(mon.species or "")
      if species ~= base and species:sub(1, #base + 1) ~= base .. "_" then return false end
      local bag = type(mon.extra) == "table" and mon.extra[mod.id]
      return not (type(bag) == "table" and bag.specialAbility == it.special.ability)
    end
    if it.patch then
      if not (core and core.hiddenFor and data) then return false end
      local record = data.pokemon and data.pokemon[mon.species]
      return ((core.special and core.special(mon)) or core.hiddenFor(record)) ~= nil
    end
    if not forms then return false end
    local save = saveOf()
    return forms.usable(mon, it.slug, { party = save and save.party }) == true
  end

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
    G.ownLook = true
    local n = forms.lookAll(save.party)
    G.ownLook = nil
    n = n + forms.tickAll(save.party)
    n = n + forms.sweep(dayCareMons(save), "daycare")
    G.watch = forms.watching(save.party)
    G.partyN = type(save.party) == "table" and #save.party or 0
    return n
  end

  -- A form that changed with nobody showing it (night fell, three days passed, it went into the
  -- PC or the Day Care, what it holds at a save's load): the player is told, with the change's
  -- effect and line, at their next step in the open (the overworld on top: no battle, no menu).
  function G.tellChanges()
    local forms, g = G.forms(), game()
    if not forms or #forms.notices == 0 then return 0 end
    local stack = g and g.stack
    if not (stack and stack.top) then return 0 end
    -- (in the open: Red's overworld is the state on top; Gold's world is not on the stack, so
    -- nothing is)
    local top = stack:top()
    if gen == 1 then
      if not (g.overworld and top == g.overworld) then return 0 end
    elseif top ~= nil or g.phase ~= "play" then
      return 0
    end
    local n = 0
    for _, note in ipairs(forms.takeNotices()) do
      if type(note.mon) == "table" and note.mon.species == note.now then
        local okT, line = pcall(forms.line, note.rule, note.toForm, note.mon)
        if G.playScene(note.was, note.mon, okT and line or nil) then n = n + 1 end
      end
    end
    return n
  end

  -- A saved Pokemon in a form only a battle makes goes back to its base: the party and the Day
  -- Care. Only where no battle can be running (a save loaded, a map entered): Gold's battle
  -- forms are on the battling Pokemon itself until it leaves.
  function G.settle()
    local forms, save = G.forms(), saveOf()
    if not (forms and type(save) == "table") then return 0 end
    return forms.settleAll(save.party) + forms.settleAll(dayCareMons(save))
  end

  -- a fusion's partner, back with the player: the party, else the first box with room
  local function giveBack(save, partner)
    save.party = save.party or {}
    if #save.party < 6 then
      save.party[#save.party + 1] = partner
      return "party"
    end
    local first
    for _, box in pairs(type(save.boxes) == "table" and save.boxes or {}) do
      if type(box) == "table" then
        first = first or box
        if #box < 20 then
          box[#box + 1] = partner
          return "box"
        end
      end
    end
    if first then first[#first + 1] = partner return "box" end
    save.party[#save.party + 1] = partner
    return "party"
  end
  local function isFused(mon)
    local forms = G.forms()
    return forms ~= nil and forms.fused(mon) ~= nil
  end

  function G.sweepBoxes()
    local forms, save = G.forms(), saveOf()
    if not (forms and type(save) == "table") then return 0 end
    local n = forms.sweep(dayCareMons(save), "daycare")
    -- (no form the PC ends, none only a battle makes, and the form each one's held item decides)
    G.ownLook = true
    for _, box in pairs(type(save.boxes) == "table" and save.boxes or {}) do
      if type(box) == "table" then n = n + forms.keep(box) end
    end
    G.ownLook = nil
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

  -- A wild Pokemon takes its look as its battle is made (data/form_looks.lua): the battle, the
  -- Pokedex and a catch all have it. Red: newWild made it with its DVs (the battler is made again
  -- as the look; a link battle's stand-in is replaced by the partner's own anyway). Gold: the
  -- Pokemon handed to Battle.new as `wild` (never a trainer's, nor a link partner's).
  function G.installWild()
    local module = gen == 1 and req("src.battle.BattleState") or req("src.battle.gen2.Battle")
    local name = gen == 1 and "newWild" or "new"
    if not (module and type(module[name]) == "function") then return false end
    local hub = rawget(module, "__ndxLooks")
    if not hub then
      hub = {}
      rawset(module, "__ndxLooks", hub)
      local orig = module[name]
      if gen == 1 then
        module[name] = function(g, ...)
          local made = orig(g, ...)
          if hub.after then pcall(hub.after, made, g) end
          return made
        end
      else
        module[name] = function(o, ...)
          if hub.before and type(o) == "table" and type(o.wild) == "table" then pcall(hub.before, o.wild) end
          return orig(o, ...)
        end
      end
    end
    local function seen(id)
      local save = saveOf()
      local dex = type(save) == "table" and save.pokedex
      if type(dex) == "table" and type(dex.seen) == "table" then dex.seen[id] = true end
    end
    hub.before = function(mon)
      local forms = G.forms()
      if forms and forms.look(mon) then seen(mon.species) end
    end
    hub.after = function(made, g)
      local forms = G.forms()
      local b = type(made) == "table" and made.enemy
      local mon = type(b) == "table" and b.mon
      if not (forms and type(mon) == "table" and forms.look(mon)) then return end
      local data = type(g) == "table" and g.data or dataOf()
      local ok, nb = pcall(module.makeBattler, data, mon, false)
      if ok and type(nb) == "table" then made.enemy = nb end
      seen(mon.species)
    end
    return true
  end

  function G.install()
    if not G.installWild() and log then log:warn("form looks: a wild Pokemon takes its look once caught") end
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

    -- A fused Pokemon does not leave the save without its partner. The PC refuses to release it:
    -- Gold through Boxes.release / releaseFromParty (its screen shows the reason), Red through
    -- the release list's choice (BoxMenu's list is a ListMenu of kind "pc_box_release").
    if gen == 1 then
      local ListMenu, RedBoxes, TextBox = req("src.ui.ListMenu"), req("src.pokemon.Boxes"), req("src.render.TextBox")
      if ListMenu and RedBoxes and TextBox and type(ListMenu.new) == "function" then
        local hub = hubOf(ListMenu)
        hub.fused = isFused
        hub.text = function() return opts.core.FUSED_STAYS end
        if not hub.wrapped then
          hub.wrapped = true
          local new = ListMenu.new
          ListMenu.new = function(g, title, items, o, ...)
            if type(o) == "table" and o.kind == "pc_box_release" and type(o.onChoose) == "function" then
              local choose = o.onChoose
              o.onChoose = function(item, list, ...)
                local box = g and g.save and RedBoxes.active(g.save)
                local mon = not (item and item.cancel) and type(box) == "table" and list and box[list.index]
                if mon and hub.fused and hub.fused(mon) then
                  g.stack:push(TextBox.new(g, hub.text()))
                  return
                end
                return choose(item, list, ...)
              end
            end
            return new(g, title, items, o, ...)
          end
        end
      end
    else
      local Boxes2 = req("src.core.gen2.Boxes")
      if Boxes2 then
        local hub = hubOf(Boxes2)
        hub.fused = isFused
        hub.text = function() return opts.core.FUSED_STAYS end
        if not hub.releaseWrapped then
          hub.releaseWrapped = true
          local release, fromParty = Boxes2.release, Boxes2.releaseFromParty
          if type(release) == "function" then
            Boxes2.release = function(save, boxIndex, slot, ...)
              local box = Boxes2.box(save, boxIndex)
              if hub.fused and hub.fused(box and box[slot]) then return false, hub.text() end
              return release(save, boxIndex, slot, ...)
            end
          end
          if type(fromParty) == "function" then
            Boxes2.releaseFromParty = function(save, slot, ...)
              local party = save and save.party
              if hub.fused and hub.fused(party and party[slot]) then return false, hub.text() end
              return fromParty(save, slot, ...)
            end
          end
        end
      end
    end
    -- A trade cannot be refused from here (the cable's and the online trade's screens are the
    -- engine's): the partner of a fused Pokemon traded away comes back to the player, and one
    -- received carries none (it splits into its base alone). No partner is lost or doubled.
    mod.events:on("trade.completed", function(ev)
      local forms, save = G.forms(), saveOf()
      local sent = type(ev) == "table" and ev.sent
      local partner = forms and type(sent) == "table" and forms.fused(sent)
      if not (partner and type(save) == "table") then return end
      sent.extra[mod.id].fused = nil
      local where = giveBack(save, partner)
      if log then log:info("form changes: a traded fused Pokemon's partner went back to the %s", where) end
    end)
    mod.events:on("pokemon.received", function(ev)
      local mon = type(ev) == "table" and ev.mon
      local bag = type(mon) == "table" and type(mon.extra) == "table" and mon.extra[mod.id]
      if type(bag) == "table" then bag.fused = nil end
    end)

    local steps = 0
    local function tick() pcall(G.tick) end
    local function settled() pcall(G.settle); tick() end
    mod.events:on("game.ready", function(ev)
      live = ev and ev.game or mod.game
      F = nil
      settled()
    end)
    mod.events:on("map.entered", settled)
    mod.events:on("save.loaded", settled)
    -- (a save's PC: the looks it holds, a female Indeedee kept from before she had one)
    mod.events:on("save.loaded", function() pcall(G.sweepBoxes) end)
    -- Burmy's cloak: the ground of a battle it took part in. These games have no battle ground
    -- of their own, so it is read off the map the battle starts on: a cave gives the Sandy
    -- Cloak, a building the Trash Cloak, anywhere outdoors the Plant Cloak.
    local sent, ground
    local function monOf(b) return type(b) == "table" and (b.mon or b) or nil end
    mod.events:on("battle.started", function(ev)
      sent = setmetatable({}, { __mode = "k" })
      ground = G.ground()
      local battle = type(ev) == "table" and ev.battle
      local lead = type(battle) == "table" and monOf(battle.player)
      if lead then sent[lead] = true end
    end)
    mod.events:on("battle.battler_switched", function(ev)
      local m = type(ev) == "table" and monOf(ev.battler)
      if sent and m then sent[m] = true end
    end)
    mod.events:on("battle.ended", function()
      local forms, save = G.forms(), saveOf()
      if forms and sent and ground and type(save) == "table" then
        for _, mon in pairs(save.party or {}) do
          if type(mon) == "table" and sent[mon] then pcall(forms.cloak, mon, ground) end
        end
      end
      sent, ground = nil, nil
      tick()
    end)
    mod.events:on("pokemon.move_learned", tick)
    mod.events:on("world.tod_changed", tick)
    -- (Clock Source changed: Gold's own clock or the device's may say night now)
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id and ev.key == "clock_source" then tick() end
    end)
    mod.events:on("world.stepped", function()
      pcall(G.tellChanges)
      -- (a Pokemon just taken out of the PC is checked at once: what it holds decides its form)
      local save = saveOf()
      local party = type(save) == "table" and save.party
      if type(party) == "table" and #party ~= (G.partyN or #party) then steps = 0; tick() return end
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
