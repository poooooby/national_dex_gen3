-- mod.exports: what other mods read from national_dex_gen3.
--
--   local dex = mod:find("national_dex_gen3")
--   if dex and (dex.exports.apiVersion or 0) >= 1 then ... end
--
-- Every return is a copy. apiVersion only goes up, and only when an existing
-- field changes meaning; check `>=`.

local function copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = copy(v) end
  return out
end

return function(mod, state)
  local exports = mod.exports
  local species = state.species or {}
  local bridges = state.bridges or {}
  -- The alternate forms are species of their own for the engine (a slot above
  -- the base range) but not Pokedex species: they are found by id or slot,
  -- never by dex number (a form's dex is its base's, and the base must keep
  -- answering for it), and listSpecies does not list them.
  local forms = state.forms or {}
  local byId, byDex, bySlot, formsOfBase = {}, {}, {}, {}
  for _, r in ipairs(species) do
    byId[r.id] = r
    byDex[r.dex] = r
    bySlot[r.slot] = r
  end
  for _, r in ipairs(forms) do
    byId[r.id] = r
    bySlot[r.slot] = r
    formsOfBase[r.baseSpecies] = formsOfBase[r.baseSpecies] or {}
    table.insert(formsOfBase[r.baseSpecies], r)
  end
  local everyone = {}
  for _, r in ipairs(species) do everyone[#everyone + 1] = r end
  for _, r in ipairs(forms) do everyone[#everyone + 1] = r end
  local function find(idOrDex)
    return byId[idOrDex] or byDex[tonumber(idOrDex) or -1]
  end

  -- Evolutions from the cart's own species (#1-386) into this mod's own
  -- (Magneton -> Magnezone, ...) never appear in `species`' own bookkeeping
  -- -- the source is not one of this mod's species -- so evolutionsOf reads
  -- them from `bridges` instead, indexed both ways. A bridge whose item
  -- hasn't resolved in this install (src/fixups.lua) is still listed here;
  -- this export does not say whether a step is currently live.
  local bridgeFrom, bridgeInto = {}, {}
  for _, b in ipairs(bridges) do
    bridgeFrom[b.species] = bridgeFrom[b.species]
      or { id = b.sourceId, methods = {} }
    table.insert(bridgeFrom[b.species].methods, { level = b.level, trigger = b.method })
    bridgeInto[b.sourceId] = bridgeInto[b.sourceId] or {}
    bridgeInto[b.sourceDex] = bridgeInto[b.sourceId]
    table.insert(bridgeInto[b.sourceId],
      { id = b.species, methods = { { level = b.level, trigger = b.method } } })
  end

  -- 2: adds listForms, formsOf, baseDexOf, idOfSlot (alternate forms). Nothing
  -- in version 1 changed meaning.
  -- 3: adds registerOwned and formLabel (for a Pokedex that opens in the game's place). Nothing in
  -- version 2 changed meaning.
  exports.apiVersion = 3

  -- Both are constants now, kept so a caller written against version 1 keeps working.
  exports.isActive = function() return true end
  exports.provider = function() return "national_dex_gen3" end

  -- { { dex, id, slot, name, legendary, mythical, ultraBeast }, ... } ascending by dex
  -- (ultraBeast: the 11 Ultra Beasts, true; nil on every other species)
  exports.listSpecies = function()
    local out = {}
    for i, r in ipairs(species) do
      out[i] = { dex = r.dex, id = r.id, slot = r.slot, name = r.name,
                 legendary = r.legendary, mythical = r.mythical, ultraBeast = r.ultraBeast }
    end
    return out
  end

  -- The running game's species slot for an id or dex number (this mod's species).
  exports.slotOf = function(idOrDex)
    local r = find(idOrDex)
    return r and r.slot or nil
  end

  -- Alternate forms (Wormadam-Sandy, Rotom-Heat, Galarian Darumaka, ...):
  -- { { id, slot, name, baseSpecies, form, baseDex }, ... } in slot order. Each
  -- is a species of its own in the engine, reporting its base's dex number.
  exports.listForms = function()
    local out = {}
    for i, r in ipairs(forms) do
      out[i] = { id = r.id, slot = r.slot, name = r.name, baseSpecies = r.baseSpecies,
                 form = r.form, baseDex = r.baseDex, dex = r.baseDex }
    end
    return out
  end

  -- The forms of one base species, by id or dex number: { { id, slot, form }, ... }
  exports.formsOf = function(idOrDex)
    local base = byId[idOrDex] or byDex[tonumber(idOrDex) or -1]
    local out = {}
    for _, r in ipairs(base and formsOfBase[base.id] or {}) do
      out[#out + 1] = { id = r.id, slot = r.slot, form = r.form }
    end
    return out
  end

  -- The National Dex number to DISPLAY for a slot, id or dex number: a form's
  -- is its base species'. nil for anything this mod does not register.
  exports.baseDexOf = function(slotOrIdOrDex)
    local r = byId[slotOrIdOrDex] or bySlot[tonumber(slotOrIdOrDex) or -1]
      or byDex[tonumber(slotOrIdOrDex) or -1]
    return r and (r.baseDex or r.dex) or nil
  end

  -- The id of the species (base or form) registered at a slot, or nil.
  exports.idOfSlot = function(slot)
    local r = bySlot[tonumber(slot) or -1]
    return r and r.id or nil
  end

  -- national_dex's evolutionsOf shape:
  --   { id, dex, evolvesFrom = { id, methods = { { level, trigger } } },
  --     evolvesInto = { { id, methods = {...} } } }
  -- Works for this mod's own species (#387-1025) and, evolvesInto only, for
  -- a cart species (#1-386) that gains a step into one of them -- so asking
  -- about vanilla RHYDON finds its new RHYPERIOR evolution even though this
  -- mod never registers RHYDON itself.
  -- What each species evolves from, worked out once (on the first call) instead of a scan of
  -- every species per call: target id -> { id, methods }; the last step naming a target wins.
  local fromOf
  local function evolvesFromOf(id)
    if not fromOf then
      fromOf = {}
      for _, other in ipairs(everyone) do
        for _, step in ipairs(other.evolutions or {}) do
          if step.species ~= nil then
            fromOf[step.species] = { id = other.id,
                                     methods = { { level = step.level, trigger = step.method } } }
          end
        end
      end
    end
    return fromOf[id]
  end
  exports.evolutionsOf = function(idOrDex)
    local r = find(idOrDex)
    if not r then
      local into = bridgeInto[idOrDex] or bridgeInto[tonumber(idOrDex) or -1]
      if not into then return nil end
      return copy({ id = idOrDex, evolvesInto = into })
    end
    local out = { id = r.id, dex = r.dex, evolvesInto = {} }
    for _, step in ipairs(r.evolutions or {}) do
      out.evolvesInto[#out.evolvesInto + 1] = {
        id = step.species, methods = { { level = step.level, trigger = step.method } } }
    end
    out.evolvesFrom = evolvesFromOf(r.id) or bridgeFrom[r.id]
    return copy(out)
  end

  -- Pokedex peek (src/dex_patch.lua): fn(speciesSlot) -> true lets that UNSEEN species open in a
  -- limited view (no name, picture, cry or size; its AREA page shows) on Ruby/Sapphire/Emerald
  -- and FireRed/LeafGreen, and runs the numerical list on to it. nil turns it off. Added in
  -- 0.7.0; test for it by presence. Returns false when the screens could not be patched.
  exports.setDexPeek = function(fn)
    local patch = state.dexPatch
    if not (patch and patch.setPeek) then return false end
    patch.setPeek(fn)
    return true
  end

  -- What a move newer than Gen 3 does besides its damage, as this mod carries it out
  -- (data/moves.lua `extra`, src/move_effects.lua): { kind = "status" | "hit", self = { stat = n },
  -- foe = { stat = n }, status, chance, drain, recoil, heal, ... } or nil (a Gen 3 move, or one
  -- with nothing extra). By id ("WORK_UP") or move number. A copy. For a mod that runs moves
  -- outside the engine's battle (max_raids). Added in 1.3.0; test for it by presence.
  local extraById, extraByNum = {}, {}
  for _, r in ipairs(state.moves or {}) do
    if type(r.extra) == "table" then
      extraById[r.id] = r.extra
      if r.index then extraByNum[r.index] = r.extra end
    end
  end
  exports.moveExtra = function(idOrNum)
    local e = extraById[idOrNum] or extraByNum[tonumber(idOrNum) or -1]
    return e and copy(e) or nil
  end

  -- The rule a newer move runs by (src/move_rules.lua, src/move_field.lua: "HEX", "STEALTH_ROCK",
  -- "TRICK_ROOM" ...) and its hit count (a number, or true for 2-5), by id or move number:
  -- rule, hits (nil, nil for a Gen 3 move or one with neither). For a mod that runs moves outside
  -- the engine's battle (max_raids). Added in 1.6.3; test for it by presence.
  local ruleById, ruleByNum = {}, {}
  for _, r in ipairs(state.moves or {}) do
    if r.rule or r.hits then
      local v = { rule = r.rule, hits = r.hits }
      ruleById[r.id] = v
      if r.index then ruleByNum[r.index] = v end
    end
  end
  exports.moveRule = function(idOrNum)
    local v = ruleById[idOrNum] or ruleByNum[tonumber(idOrNum) or -1]
    if not v then return nil, nil end
    return v.rule, v.hits
  end

  -- Dynamax (src/dynamax.lua): a Pokemon's Dynamax Level (0-10) and Gigantamax Factor, kept on
  -- the Pokemon (saved with it), and the items that change them. For a mod that Dynamaxes in its
  -- own battles (max_raids). Added in 1.4.0; test for it by presence.
  --   level(mon) -> 0..10 ; setLevel(mon, n) ; hasFactor(mon) ; setFactor(mon, on)
  --   canDynamax(monOrSlot)   false for Zacian, Zamazenta and Eternatus
  --   gmaxMoveOf(monOrSlot)   its species' G-Max Move id ("WILDFIRE") | nil (no Gigantamax form)
  --   canGigantamax(mon)      the factor and a species with the form
  --   hpMult(level)           HP x this while Dynamaxed (1.5 .. 2.0)
  --   raidStartLevel(stars, rng)   a Max Raid catch's starting level (Sword / Shield's roll)
  --   ids                     { DYNAMAX_CANDY = 955, MAX_MUSHROOMS = 956, MAX_HONEY = 957 }
  -- Every function here answers what its comment says, or its default when the call fails (a bad
  -- argument, a game that isn't up yet): it never throws into the caller's code.
  local function guarded(fn, default)
    return function(...)
      local ok, a, b = pcall(fn, ...)
      if ok then return a, b end
      return default
    end
  end
  local Dx = state.dynamax
  if Dx then
    exports.dynamax = {
      level = guarded(function(mon) return Dx.level(mon) end, 0),
      setLevel = guarded(function(mon, n) return Dx.setLevel(mon, n) end, false),
      hasFactor = guarded(function(mon) return Dx.hasFactor(mon) end, false),
      setFactor = guarded(function(mon, on) return Dx.setFactor(mon, on) end, false),
      canDynamax = guarded(function(x) return Dx.canDynamax(x) end, true),
      gmaxMoveOf = guarded(function(x) return Dx.gmaxMoveOf(x) end, nil),
      canGigantamax = guarded(function(mon) return Dx.canGigantamax(mon) end, false),
      hpMult = guarded(function(level) return Dx.hpMult(level) end, 1.5),
      raidStartLevel = guarded(function(stars, rng) return Dx.raidStartLevel(stars, rng) end, 1),
      ids = copy(Dx.ids),
    }
  end

  -- The battle's field, for a mod that runs moves of its own in the game's battles (max_raids'
  -- Max Moves and G-Max Moves). Added in 1.20.0; test for it by presence (and `version`). Each
  -- takes the engine's battle adapter (`ad`, its _st the battle) and says the game's own words.
  --   startTerrain(ad, kind, by)   "ELECTRIC" | "GRASSY" | "MISTY" | "PSYCHIC" for 5 turns (8 with a
  --                                Terrain Extender on `by`); false when that terrain is already up
  --   terrainOf(st)                the terrain up now, or nil
  --   startGravity(ad, turns)      Gravity (5 turns), a Pokemon in the air falling; false if it's up
  --   setHazard(ad, side, kind)    "stealthRock" | "toxicSpikes" | "stickyWeb" on a side (st.playerSide
  --                                / st.enemySide); false when it can't be laid
  --   clearHazards(side)           a side's entry hazards gone
  --   startAuroraVeil(ad, side, turns)   Aurora Veil on a side, hail or not; false when it's up
  --   addMoldMove(num)             a move (by number) that ignores the target's abilities
  --   setMoveClass(num, class)     the Move Split option's class for a move: "physical" | "special" |
  --                                nil (by its type, the game's way); moveClass(num) reads it
  --   setHpScaler(fn)              for a mod that scales a battler's HP for a while (Max Raids'
  --                                Dynamax): fn(battler) -> ownMax, ownHp, set while it scales that
  --                                battler's, else nil; set(newMax, newHp) puts the Pokemon's own
  --                                numbers in place, scaled again. Asked when a form with HP of its
  --                                own comes or goes (Zygarde's Complete Forme). One scaler; nil clears
  local MF, More = state.moveField, state.moreAbilities
  local function splitHub()
    local okT, Types = pcall(require, "src.core.game3.battle.types")
    return okT and type(Types) == "table" and Types.__ndxSplit or nil
  end
  exports.battle = {
    version = 1,
    startTerrain = guarded(function(ad, kind, by) return MF and MF.startTerrain(ad, kind, by) or false end, false),
    terrainOf = guarded(function(st) return MF and MF.terrainOf(st) or nil end, nil),
    startGravity = guarded(function(ad, turns) return MF and MF.startGravity(ad, turns) or false end, false),
    setHazard = guarded(function(ad, side, kind) return MF and MF.setHazard(ad, side, kind) or false end, false),
    clearHazards = guarded(function(side) if MF then MF.clearHazards(side) end return MF ~= nil end, false),
    startAuroraVeil = guarded(function(ad, side, turns)
      return MF and MF.startAuroraVeil(ad, side, turns) or false
    end, false),
    addMoldMove = guarded(function(num) return More and More.addMoldMove(num) or false end, false),
    setMoveClass = guarded(function(num, class)
      local hub = splitHub()
      num = tonumber(num)
      if not (hub and num) then return false end
      hub.classes = hub.classes or {}
      hub.classes[num] = class == "physical" and "p" or class == "special" and "s" or nil
      return true
    end, false),
    moveClass = guarded(function(num)
      local hub = splitHub()
      local c = hub and hub.classes and hub.classes[tonumber(num) or -1]
      return c == "p" and "physical" or c == "s" and "special" or nil
    end, nil),
    setHpScaler = guarded(function(fn)
      local okE, Engine = pcall(require, "src.core.game3.battle.engine")
      if not (okE and type(Engine) == "table") then return false end
      rawset(Engine, "__ndxHpScaler", type(fn) == "function" and fn or nil)
      return true
    end, false),
  }

  -- moveCategory(num, battle) -> "physical" | "special": the class a move has in `battle` (the engine's state,
  -- nil outside one) by the Move Split option ; nil with the option off, in a link battle, and for a move
  -- with no class of its own: its type's class then, the game's way.
  exports.moveCategory = guarded(function(num, battle)
    local hub = splitHub()
    return hub and hub.categoryOf and hub.categoryOf(num, battle) or nil
  end, nil)

  -- registerOwned(session) -> how many it looked at: the "Register Owned" option's step (every party
  -- and PC Pokemon marked caught), as it runs when the game's Pokedex opens; nothing while the option's
  -- off. For a mod whose Pokedex opens in the game's place (WoobOS).
  exports.registerOwned = function(session)
    if not state.registerOwned then return 0 end
    local ok, n = pcall(state.registerOwned, session)
    return ok and n or 0
  end
  -- formLabel(slot) -> a form's name as the FORMS page shows it ("GALARIAN", "RUBY CREAM") | nil
  exports.formLabel = function(slot)
    local r = bySlot[tonumber(slot) or -1]
    if not (r and r.baseSpecies and state.formLabel) then return nil end
    local ok, label = pcall(state.formLabel, r)
    return ok and label or nil
  end

  -- Art seam (src/art.lua): fn(speciesId, side, slot) -> PNG path | nil.
  exports.setArtProvider = function(fn)
    return state.art ~= nil and state.art.add(fn) or false
  end
end
