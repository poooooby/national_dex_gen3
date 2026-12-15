-- Balls, training items and Charms on Red to Crystal (data/training.lua): their Bag items and what
-- the training ones do (src/training/core.lua). The Balls' catching is src/balls.lua, the Charms'
-- work src/charms.lua.
--
-- Here DVs decide a Pokemon's stats, nature, gender, shininess and ability, so they are never
-- written. The stat sums (Red Stats.calc, Gold Mon.stats) are handed a DV table and no Pokemon:
-- the wraps of src/gen12/mech/traits.lua ask core.markedFor(dvs) whose it is, and read that
-- Pokemon's marks. A stat trained is worked out with every DV at 15 and takes that sum's stat (so
-- Gold's HP, which is made of the other four DVs, moves only when HP itself is trained). These
-- games have one SPECIAL DV: it is trained as one stat.
--
--   G = Gen12.new(opts)   opts: { mod, generation, require, core = src/training/core.lua,
--                         data = data/training.lua, mech = fn -> the mechanics core,
--                         game = fn, fx = src/forms/fx_gb.lua, log }
--   G.register()  the items. G.install() the DV look-up. G.ableWith(id, mon)
local Gen12 = {}

Gen12.GEN1_EFFECT = "NATIONAL_DEX_GEN3_TRAINING"
local NO_EFFECT = "It won't have\nany effect."
local FEATHER_EXP = 256         -- the stat experience of one EV (a vitamin's 10 EVs are 2560)
local STAT_EXP = { hp = "hp", attack = "attack", defense = "defense", speed = "speed", spAtk = "special",
  spDef = "special" }

function Gen12.new(opts)
  local G = { items = {}, byId = {} }
  local gen, require, log, mod, Core = opts.generation, opts.require, opts.log, opts.mod, opts.core
  local function req(name)
    local ok, m = pcall(require, name)
    return ok and type(m) == "table" and m or nil
  end
  local function game() local ok, g = pcall(opts.game or function() end); return ok and g or nil end
  local function dataOf() local g = game(); return type(g) == "table" and g.data or nil end
  local function mechOf() local ok, c = pcall(opts.mech or function() end); return ok and c or nil end
  local function recordOf(mon)
    local data = dataOf()
    return data and data.pokemon and data.pokemon[mon.species] or nil
  end

  -- ---------------------------------------------------------------- whose DVs these are
  local byDvs, any = setmetatable({}, { __mode = "kv" }), false
  local function each(save, fn)
    if type(save) ~= "table" then return end
    local function list(t)
      for _, mon in pairs(type(t) == "table" and t or {}) do if type(mon) == "table" then fn(mon) end end
    end
    list(save.party)
    for _, box in pairs(type(save.boxes) == "table" and save.boxes or {}) do list(box) end
    if type(save.daycare) == "table" and type(save.daycare.mon) == "table" then fn(save.daycare.mon) end
    local dc = save.dayCare
    for _, side in ipairs({ "man", "lady" }) do
      local s = type(dc) == "table" and dc[side]
      if type(s) == "table" and type(s.mon) == "table" then fn(s.mon) end
    end
    local ours = type(save.modData) == "table" and save.modData[mod.id]
    local lady = type(ours) == "table" and type(ours.breeding) == "table" and ours.breeding.lady
    if type(lady) == "table" then fn(lady) end
  end
  local function track(mon)
    if Core.marked(mon) and type(mon.dvs) == "table" then
      byDvs[mon.dvs] = mon
      any = true
    end
  end
  G.track = track
  function G.markedFor(dvs)
    if type(dvs) ~= "table" then return nil end
    local mon = byDvs[dvs]
    if mon then return mon.dvs == dvs and mon or nil end
    local g = game()
    local save = type(g) == "table" and g.save
    if type(save) ~= "table" then return nil end
    -- (one that is not known yet: read from a save just now, copied by the PC)
    for _, m in ipairs(type(save.party) == "table" and save.party or {}) do
      if type(m) == "table" and m.dvs == dvs then track(m); return byDvs[dvs] end
    end
    if any then
      each(save, track)
      return byDvs[dvs]
    end
    return nil
  end
  function G.trackAll(save)
    local g = game()
    each(save or (type(g) == "table" and g.save), track)
  end

  -- ---------------------------------------------------------------- the host
  local host = { names = { hp = "HP", attack = "ATTACK", defense = "DEFENSE", speed = "SPEED", special = "SPECIAL",
      spAtk = "SPECIAL", spDef = "SPECIAL" },
    stats = { "hp", "attack", "defense", "speed", "special" } }
  local function dvsOf(mon) return type(mon.dvs) == "table" and mon.dvs or {} end
  local function dv(mon, stat)
    local d = dvsOf(mon)
    if stat == "hp" then
      local function bit(v) return (tonumber(v) or 0) % 2 end
      return bit(d.attack) * 8 + bit(d.defense) * 4 + bit(d.speed) * 2 + bit(d.special or d.specialAttack)
    end
    if stat == "special" then return tonumber(d.special or d.specialAttack) or 0 end
    return tonumber(d[stat]) or 0
  end
  function host.level(mon) return tonumber(mon.level) or 1 end
  function host.name(mon)
    local def = recordOf(mon)
    return mon.nickname or (def and def.name) or tostring(mon.species)
  end
  function host.nature(mon)
    local core = mechOf()
    return core and core.traits and core.traits.natureIndex(dvsOf(mon)) or nil
  end
  function host.perfect(mon, stat) return dv(mon, stat) >= 15 end
  function host.refresh(mon)
    track(mon)
    local hp = tonumber(mon.hp) or 0
    local max = tonumber(gen == 2 and mon.maxHp or (mon.stats and mon.stats.hp)) or hp
    local def, now = recordOf(mon), nil
    if gen == 1 then
      local Stats = req("src.pokemon.Stats")
      if not (Stats and def) then return end
      mon.stats = Stats.calc(def, mon.level or 1, dvsOf(mon), mon.statExp)
      now = mon.stats.hp
    else
      local Mon = req("src.battle.gen2.Mon")
      if not Mon then return end
      Mon.refreshStats(mon, dataOf())
      now = tonumber(mon.maxHp) or max
    end
    mon.hp = hp <= 0 and 0 or math.max(1, math.min(now, hp + now - max))
  end
  function host.switchAbility(mon, dry)
    local core = mechOf()
    if not (core and core.abilityPair) or core.patched(mon) then return nil end
    local a, b = core.abilityPair(recordOf(mon))
    if not b or a == b then return nil end
    local slot = core.abilitySlot(mon, dvsOf(mon))
    if not dry then Core.bag(mon, true).abilitySlot = 1 - slot end
    return core.abilityName(slot == 0 and b or a)
  end
  function host.feather(mon, stat, dry)
    local key = STAT_EXP[stat]
    local now = tonumber(type(mon.statExp) == "table" and mon.statExp[key]) or 0
    if now >= 65535 then return false end
    if not dry then
      if type(mon.statExp) ~= "table" then
        mon.statExp = { hp = 0, attack = 0, defense = 0, speed = 0, special = 0 }
      end
      mon.statExp[key] = math.min(65535, now + Core.FEATHER_EVS * FEATHER_EXP)
      host.refresh(mon)
      pcall(function()
        if gen == 2 then
          req("src.core.gen2.Happiness").change(mon, "USEDITEM")
        else
          req("src.world.PikachuFollower").modifyHappiness(game().save, "USEDITEM", mon)
        end
      end)
    end
    return true
  end
  G.T = Core.new(host)

  -- ---------------------------------------------------------------- the items
  local PULSE = { cap = { 0.80, 0.86, 0.96 }, goldCap = { 1.00, 0.84, 0.36 } }
  local function shine(mon, item, line)
    local X = opts.fx
    if not (X and X.scene) then return false end
    local ok, on = pcall(X.scene, mon.species, mon.species, { fx = { "pulse", colour = PULSE[item.kind] } }, true,
      { text = line, mon = mon })
    return ok and on == true
  end
  -- -> done, line, kept
  local function useItem(item, mon)
    if not (item and type(mon) == "table") then return false, NO_EFFECT end
    local done, line, choose = G.T.use(mon, item)
    if choose then
      if G.T.openChoice(opts.fx, mon, item, nil, function(text)
        local Bag, g = req("src.inventory.Bag"), game()
        if Bag and g and g.save then pcall(Bag.remove, g.save, item.id, 1, g.data) end
        shine(mon, item, text)
      end) then
        return true, "Which stat will\nit train?", true
      end
      done, line = G.T.use(mon, item, G.T.firstStat(mon))
    end
    if line == Core.NO_EFFECT then line = NO_EFFECT end
    return done, line or NO_EFFECT
  end
  local function gen1Use(ctx)
    local done, line, kept = useItem(G.byId[ctx and ctx.itemId], ctx and ctx.target)
    return done and (kept and "kept" or "consumed") or "failed", { line }
  end
  local function gen2Use(ctx)
    if not ctx or ctx.battle then return { used = false, text = NO_EFFECT } end
    local done, line, kept = useItem(G.byId[ctx.item], ctx.mon)
    return { used = done == true, keep = kept or nil, text = line }
  end

  local TRAINING = { mint = true, cap = true, goldCap = true, capsule = true, feather = true }
  function G.register()
    local items, effects = mod.content.items, mod.content.item_effects
    local firstError
    if gen == 1 then
      local ok, err = pcall(effects.register, effects, Gen12.GEN1_EFFECT,
        { use = gen1Use, needsTarget = true, battle = false })
      if not ok then firstError = tostring(err) end
    end
    for _, it in ipairs(opts.data.items or {}) do
      local training = TRAINING[it.kind] == true
      -- (Mints and the Ability Capsule have nothing to act on without the move mechanics' natures
      -- and abilities)
      local rec = { id = it.id, name = it.gen2Name or it.name, price = it.price or 0 }
      if gen == 1 then
        if training then rec.effect, rec.needsTarget = Gen12.GEN1_EFFECT, true end
        if it.kind == "charm" then rec.keyItem, rec.tossable = true, false end
      else
        rec.index = it.index
        rec.pocket = it.kind == "ball" and "BALL" or it.kind == "charm" and "KEY_ITEM" or "ITEM"
        rec.fieldMenu = training and "ITEMMENU_PARTY" or "ITEMMENU_NOUSE"
        rec.battleMenu = it.kind == "ball" and "ITEMMENU_CLOSE" or "ITEMMENU_NOUSE"
        rec.canToss, rec.canSelect = it.kind ~= "charm", false
        rec.heldEffect, rec.heldParameter = "HELD_NONE", 0
        rec.description = it.gen2Description
      end
      local ok, err = true, nil
      if items:get(it.id) == nil then
        ok, err = pcall(items.register, items, it.id, rec)
        if ok and gen == 2 and training then
          ok, err = pcall(effects.register, effects, it.id,
            { action = "train", field = true, needsTarget = true, use = gen2Use })
        end
      end
      if ok then
        G.items[#G.items + 1] = it.id
        G.byId[it.id] = it
      else
        firstError = firstError or (it.id .. ": " .. tostring(err))
      end
    end
    if firstError and log then log:warn("training items: %s", firstError) end
    return G.items
  end

  function G.ableWith(id, mon)
    local it = G.byId[id]
    if not (it and TRAINING[it.kind]) then return nil end
    return type(mon) == "table" and G.T.usable(mon, it) or false
  end

  -- the summary's line for a Pokemon a Mint was used on
  function G.note(mon)
    local n = Core.mint(mon)
    return n and Core.NATURES[n] .. " MINT" or nil
  end

  function G.install()
    local core = mechOf()
    if not core then return false end
    core.markedFor = G.markedFor
    core.trainingMarks = Core
    if mod.events then
      mod.events:on("save.loaded", function(ev)
        any = false
        pcall(G.trackAll, type(ev) == "table" and ev.game and ev.game.save or nil)
      end)
    end
    return true
  end

  return G
end

return Gen12
