-- Hidden abilities on a Gen 3 game: the Ability Patch.
--
-- A Gen 3 Pokemon has one of its species' two abilities, picked by its personality, and the
-- species tables have no third slot. A hidden ability is therefore the POKEMON's, not the
-- species': the engine reads an explicit `mon.ability` before the species' pair (battle
-- state, the summaries), so a patched Pokemon carries
--     mon.extra.national_dex_gen3.hiddenAbility = true     (saved with it, kept in the PC)
--     mon.ability = mon.abilityId = its species' hidden ability
-- and the second is put right again whenever its species changes (an evolution, a form change):
-- H.apply. Nothing is written to a species, the cart's included.
--
-- Which ability: data/abilities.lua `hidden` (by National number, every species) and
-- `hiddenForms` (by form id), each { PokeAPI slug, Gen 3 fallback id }. A slug this mod gives a
-- real effect (`defs`) is that ability; any other is the closest cart ability, as a regular slot's
-- is (tools/ability_map.py). A species with none (0) cannot be patched.
--
--   H.install(opts)       opts: { mod, require, data, formIds = { [slot] = form id }, log }
--   H.entry(slot)         -> ability id, its real key (nil for a cart ability), or nil
--   H.has(mon)            -> an Ability Patch has been used on it
--   H.toggle(mon)         -> done, the line: the hidden ability, or (used again) its own back
--   H.apply(mon)          its hidden ability for the species it is now
--   H.canToggle(mon) / H.canGive(mon, slug)   would the item do something (nothing changes)
--   H.keyFor(battler)     -> patched?, the real key: for src/abilities.lua, which names a
--                            battler's ability by its species and slot
local H = {}

local state = {}
local KEY = "national_dex_gen3"

local function req(name)
  local ok, m = pcall(state.require, name)
  return ok and type(m) == "table" and m or nil
end

local function bag(mon, create)
  if type(mon) ~= "table" then return nil end
  if type(mon.extra) ~= "table" then
    if not create then return nil end
    mon.extra = {}
  end
  local b = mon.extra[KEY]
  if type(b) ~= "table" and create then
    b = {}
    mon.extra[KEY] = b
  end
  return type(b) == "table" and b or nil
end

function H.has(mon)
  local b = bag(mon, false)
  return b ~= nil and b.hiddenAbility == true
end

-- An ability no species has (Battle Bond) becomes ONE Pokemon's hidden ability, for good, by
-- an item of its own (data/form_changes.lua `special = { base, ability }`: Ash's Cap on a
-- Greninja, in place of Protean):
--     mon.extra.national_dex_gen3.specialAbility = "battle-bond"
-- The item also switches the hidden ability on; the Ability Patch flips between it and the
-- Pokemon's own as for any hidden ability. It counts while the Pokemon is that species (or a
-- form of it).
--   H.special(mon, slot)      -> that hidden ability's id, its key, or nil
--   H.hasSpecial(mon, slug)   -> its hidden ability was changed to that one
--   H.giveSpecial(mon, slug)  -> done, the line (false when it already was)
-- a species id as this game's slot: a form's (opts.slotOf), else the species' by its name
local function slotOf(id)
  local s = state.slotOf and state.slotOf(id)
  if s then return tonumber(s) end
  local Pokemon = req("src.core.game3.pokemon")
  if Pokemon and Pokemon.speciesFromName then
    local ok, n = pcall(Pokemon.speciesFromName, id)
    if ok and n then return tonumber(n) end
  end
  return nil
end

local function family(slot, base)
  slot, base = tonumber(slot), tonumber(base)
  if not (slot and base) then return false end
  if slot == base then return true end
  local Pokemon = req("src.core.game3.pokemon")
  local formId = state.formIds and state.formIds[slot]
  if not (formId and Pokemon and Pokemon.national) then return false end
  local okA, a = pcall(Pokemon.national, slot)
  local okB, b = pcall(Pokemon.national, base)
  return okA and okB and a ~= nil and a == b
end
function H.special(mon, slot)
  local b = bag(mon, false)
  local slug = b and b.specialAbility
  local spec = slug and state.specials and state.specials[slug]
  local def = slug and state.bySlug[slug]
  if not (spec and def) then return nil end
  local base = slotOf(spec.base)
  if not family(slot or (mon.species or mon.speciesId), base) then return nil end
  return def.id, def.key
end
function H.hasSpecial(mon, slug)
  local b = bag(mon, false)
  return b ~= nil and b.specialAbility ~= nil and (slug == nil or b.specialAbility == slug)
end

-- (`mon`: the Pokemon itself: one whose hidden ability an item changed has that one)
function H.entry(slot, mon)
  local data, Pokemon = state.data, req("src.core.game3.pokemon")
  slot = tonumber(slot)
  if not (data and Pokemon and slot) then return nil end
  local formId = state.formIds and state.formIds[slot]
  -- a Mega, a Primal, Ultra Necrozma, a Terastal form: its one ability, patched or not
  if formId and state.fixed and state.fixed[formId] then return nil end
  if mon then
    local sid, skey = H.special(mon, slot)
    if sid then return sid, skey end
  end
  local e = formId and type(data.hiddenForms) == "table" and data.hiddenForms[formId] or nil
  if not e and type(data.hidden) == "table" then
    -- (a species, or a form with no hidden ability of its own: its National number's)
    local ok, dex = pcall(Pokemon.national, slot)
    e = ok and data.hidden[tonumber(dex) or -1] or nil
  end
  if type(e) ~= "table" then return nil end
  local def = state.bySlug[e[1]]
  local id = def and def.id or tonumber(e[2]) or 0
  if id <= 0 then return nil end
  return id, def and def.key or nil
end

local function speciesOf(mon)
  local Pokemon = req("src.core.game3.pokemon")
  if Pokemon and Pokemon.speciesOf then
    local ok, sp = pcall(Pokemon.speciesOf, mon)
    if ok and sp then return tonumber(sp) end
  end
  return tonumber(mon.species or mon.speciesId)
end

-- the ability its personality picks from its species' pair
local function ownAbility(mon)
  local Pokemon = req("src.core.game3.pokemon")
  if not Pokemon then return nil end
  local slot = speciesOf(mon)
  local pair = Pokemon.abilities(slot)
  local num = tonumber(mon.abilityNum)
  local id = num and pair[num + 1]
  if not id or id == 0 then id = Pokemon.abilityId(slot, mon.personality or 0) end
  return id
end

function H.apply(mon)
  if not H.has(mon) then return false end
  local id = H.entry(speciesOf(mon), mon)
  -- (a species with no hidden ability, reached by evolving: its own, the patch kept for later)
  id = id or ownAbility(mon)
  if not id then return false end
  mon.ability, mon.abilityId = id, id
  return true
end

function H.toggle(mon)
  if type(mon) ~= "table" or mon.isEgg then return false end
  local Pokemon = req("src.core.game3.pokemon")
  local id = H.entry(speciesOf(mon), mon)
  if not (Pokemon and id) then return false end
  local now
  if H.has(mon) then
    bag(mon, true).hiddenAbility = nil
    now = ownAbility(mon)
    mon.ability, mon.abilityId = now, now
  else
    bag(mon, true).hiddenAbility = true
    H.apply(mon)
    now = id
  end
  local okN, name = pcall(function() return Pokemon.displayMonName(mon) end)
  local okA, ability = pcall(Pokemon.abilityName, now)
  return true, ("%s's ability became %s!"):format(okN and name or "It", okA and ability or "another")
end

function H.giveSpecial(mon, slug)
  if type(mon) ~= "table" or mon.isEgg then return false end
  local Pokemon = req("src.core.game3.pokemon")
  local spec, def = state.specials and state.specials[slug], state.bySlug[slug]
  local base = spec and slotOf(spec.base)
  if not (Pokemon and def and family(speciesOf(mon), base)) then return false end
  -- (for good: a second one has nothing to do)
  if H.hasSpecial(mon, slug) then return false end
  local b = bag(mon, true)
  b.specialAbility, b.hiddenAbility = slug, true
  H.apply(mon)
  local now = def.id
  local okN, name = pcall(function() return Pokemon.displayMonName(mon) end)
  local okA, ability = pcall(Pokemon.abilityName, now)
  return true, ("%s's ability became %s!"):format(okN and name or "It", okA and ability or "another")
end

-- would the Ability Patch / the item giving `slug` do something to it (the party screen's ABLE)?
function H.canToggle(mon)
  if type(mon) ~= "table" or mon.isEgg then return false end
  return H.entry(speciesOf(mon), mon) ~= nil
end
function H.canGive(mon, slug)
  if type(mon) ~= "table" or mon.isEgg then return false end
  local spec, def = state.specials and state.specials[slug], state.bySlug[slug]
  local base = spec and slotOf(spec.base)
  return def ~= nil and family(speciesOf(mon), base) and not H.hasSpecial(mon, slug)
end

function H.keyFor(b)
  local mon = type(b) == "table" and b.mon
  if not H.has(mon) then return false end
  local id, key = H.entry(tonumber(b.species) or speciesOf(mon), mon)
  if not id then return false end
  return true, key
end

-- opts.specials: { [slug] = { base = species id } } (the items' `special`); opts.slotOf(id);
-- opts.fixed: { [form id] = true } for forms whose ability never changes (the battle gimmicks')
function H.install(opts)
  state.require, state.data, state.formIds, state.log = opts.require, opts.data or {}, opts.formIds, opts.log
  state.fixed = opts.fixed
  state.specials, state.slotOf = opts.specials or {}, opts.slotOf
  state.bySlug = {}
  for _, d in ipairs(type(state.data.defs) == "table" and state.data.defs or {}) do state.bySlug[d.slug] = d end
  local mod = opts.mod
  if mod and mod.events and not state.listening then
    state.listening = true
    -- an evolution writes the new species' ability onto the Pokemon: a patched one's hidden one
    mod.events:on("pokemon.evolved", function(ev)
      local mon = type(ev) == "table" and ev.mon
      if mon then pcall(H.apply, mon) end
    end)
    -- a save from before a hidden ability became real (Charmander's Solar Power was Chlorophyll):
    -- its patched Pokemon get the one they have now
    mod.events:on("save.loaded", function() pcall(H.refreshAll) end)
  end
  return true
end

-- every patched Pokemon in the party and the PC, put right (H.apply)
function H.refreshAll()
  local Runtime = req("src.core.game3.runtime")
  local ok, s = pcall(function() return Runtime and Runtime.getSession and Runtime.getSession() end)
  if not (ok and type(s) == "table") then return 0 end
  local n = 0
  local function each(list)
    for _, mon in pairs(type(list) == "table" and list or {}) do
      if type(mon) == "table" and H.has(mon) and H.apply(mon) then n = n + 1 end
    end
  end
  each(s.party)
  local boxes = type(s.storage) == "table" and s.storage.boxes
  for _, box in pairs(type(boxes) == "table" and boxes or {}) do
    if type(box) == "table" then each(box.mons) end
  end
  return n
end

H._state = state
return H
