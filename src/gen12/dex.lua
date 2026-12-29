-- The Pokedex on Gen 1 / Gen 2.
--
-- Red/Blue/Yellow: the list runs to constants.dexSize (the cart's 151, derived before mods load)
-- and prints constants.dexDigits; both are raised to 1034 (the Generation X starters, #1026-1034,
-- tools/gen10.py) and 4 digits. Forms carry dex numbers
-- of 20000 and up (src/gen12/project.lua), so they stay off the list.
-- Gold/Silver/Crystal: its own code adds every registered species with a dex number to
-- data.gen2Pokedex (src/core/gen2/PokedexText.lua, once, before game.ready), forms included; on
-- game.ready they are taken back out of its entries and of the New and A-Z orders. A form's entry
-- still answers when asked for by its id (Dex.removeForms): a first catch opens it, and the
-- battle stops the game when there is none.
-- Both: a form seen or caught counts its base as seen or caught (save.pokedex seen and owned on
-- Red, seen and caught on Gold), and the form's own mark moves to WoobleDex's save data,
-- save.modData.national_dex_gen3.formDex = { seen = { [id] = true }, caught = { ... } } (by the
-- form's id, VULPIX_ALOLA, the same on Red and Gold). Red and Gold count the Pokedex by walking
-- those tables (the continue screen, the save panel, the trainer card, Oak's Aides, the PC
-- rating, the Hall of Fame, the diplomas), so a form left there counted as a Pokemon of its own.
-- While a battle runs the marks are back in the tables, where the battle asks whether this
-- Pokemon was caught before (Red's new Pokedex data page, Gold's caught mark); they move out
-- again when it ends, and after anything else that can mark one (a catch, an evolution, a hatch,
-- a trade, a load, a save, a map change). Red's tables can also hold `false` entries, which its
-- counts took for marks: those are dropped.

local Dex = {}

Dex.SIZE = 1034
Dex.DIGITS = 4

function Dex.register(mod, gen)
  if gen ~= 1 then return true end
  local constants = mod.content.constants
  local ok = pcall(constants.override, constants, "dexSize", Dex.SIZE)
  return ok and pcall(constants.override, constants, "dexDigits", Dex.DIGITS)
end

-- Gold: forms out of the Pokedex. Returns how many were taken out. The lists walk the entries
-- (pairs) and the orders, so a form is in neither; its entry -- its base's number, words and
-- size, a form having none of its own (the Gen 3 games' Pokedex shows the same) -- is read through
-- the entries' metatable by whoever asks for that one: the battle (openDexEntry errors on a
-- species with no entry; the Heavy Ball's weight) and the new entry's page (src/gen12/dex_forms.lua).
function Dex.removeForms(data, forms)
  local dex = data and data.gen2Pokedex
  if not (dex and dex.entries) then return 0 end
  local entries = dex.entries
  local mt = getmetatable(entries) or {}
  local hidden = type(mt.__index) == "table" and mt.__index or {}
  local isForm, n = {}, 0
  for _, entry in ipairs(forms) do
    isForm[entry.id] = true
    local e = rawget(entries, entry.id)
    if e then
      local base = entry.base and rawget(entries, entry.base)
      if base then
        e.dex = base.dex or e.dex
        if (e.text or "") == "" then e.text, e.text2 = base.text, base.text2 end
        if (e.kind or "") == "" then e.kind = base.kind end
        for _, k in ipairs({ "height", "weight", "heightM", "weightKg" }) do
          if (e[k] or 0) == 0 then e[k] = base[k] end
        end
      end
      hidden[entry.id] = e
      entries[entry.id] = nil
      n = n + 1
    end
  end
  mt.__index = hidden
  setmetatable(entries, mt)
  for _, key in ipairs({ "newOrder", "alphabeticalOrder" }) do
    local list = dex[key]
    if type(list) == "table" then
      local kept = {}
      for _, id in ipairs(list) do if not isForm[id] then kept[#kept + 1] = id end end
      for i = #list, 1, -1 do list[i] = nil end
      for i, id in ipairs(kept) do list[i] = id end
    end
  end
  return n
end

-- the form marks kept in the save's mod data (created on first use when `create`)
function Dex.formMarks(save, create)
  if type(save) ~= "table" then return nil end
  local all = save.modData
  if type(all) ~= "table" then
    if not create then return nil end
    all = {}
    save.modData = all
  end
  local bag = all.national_dex_gen3
  if type(bag) ~= "table" then
    if not create then return nil end
    bag = {}
    all.national_dex_gen3 = bag
  end
  local marks = bag.formDex
  if type(marks) ~= "table" then
    if not create then return nil end
    marks = {}
    bag.formDex = marks
  end
  marks.seen = type(marks.seen) == "table" and marks.seen or {}
  marks.caught = type(marks.caught) == "table" and marks.caught or {}
  return marks
end

local function tables(save, gen)
  local p = type(save) == "table" and save.pokedex
  if type(p) ~= "table" then return nil end
  local own = p[gen == 1 and "owned" or "caught"]
  return type(p.seen) == "table" and p.seen or nil, type(own) == "table" and own or nil
end

local function marked(v) return v ~= nil and v ~= false and v ~= 0 end

-- drop `false` entries (a count walking the table took them for marks)
local function dropFalse(t)
  if not t then return end
  for k, v in pairs(t) do
    if not marked(v) then t[k] = nil end
  end
end

-- A form seen or caught marks its base, and its own mark moves to the mod data. Returns how many
-- marks moved.
function Dex.sync(save, gen, forms)
  local seen, owned = tables(save, gen)
  if not (seen or owned) then return 0 end
  dropFalse(seen)
  dropFalse(owned)
  local marks, n = nil, 0
  for _, entry in ipairs(forms) do
    local id, base = entry.id, entry.base
    if seen and seen[id] ~= nil then
      marks = marks or Dex.formMarks(save, true)
      marks.seen[id] = true
      if base then seen[base] = true end
      seen[id] = nil
      n = n + 1
    end
    if owned and owned[id] ~= nil then
      marks = marks or Dex.formMarks(save, true)
      marks.caught[id] = true
      if base then owned[base] = true end
      owned[id] = nil
      n = n + 1
    end
  end
  return n
end

-- for a battle: the form marks back in the save's tables. Returns how many went back.
function Dex.restore(save, gen)
  local seen, owned = tables(save, gen)
  local marks = Dex.formMarks(save, false)
  if not (marks and (seen or owned)) then return 0 end
  local n = 0
  if seen then for id in pairs(marks.seen) do seen[id] = true; n = n + 1 end end
  if owned then for id in pairs(marks.caught) do owned[id] = true; n = n + 1 end end
  return n
end

-- is this form caught (its mark in the mod data, or back in the table for a battle)?
function Dex.formCaught(save, gen, id)
  local marks = Dex.formMarks(save, false)
  if marks and marks.caught[id] then return true end
  local _, owned = tables(save, gen)
  return owned ~= nil and marked(owned[id])
end

function Dex.install(mod, gen, forms)
  local inBattle = false
  local function save()
    local game = mod.game
    return game and game.save
  end
  local function sync()
    if not inBattle then Dex.sync(save(), gen, forms) end
  end
  mod.events:on("battle.started", function()
    inBattle = true
    Dex.restore(save(), gen)
  end)
  mod.events:on("battle.ended", function()
    inBattle = false
    Dex.sync(save(), gen, forms)
  end)
  -- (no battle runs across a load or a map change: one that ended without its event is over)
  for _, name in ipairs({ "save.loaded", "map.entered" }) do
    mod.events:on(name, function()
      inBattle = false
      Dex.sync(save(), gen, forms)
    end)
  end
  for _, name in ipairs({ "pokemon.caught", "pokemon.evolved", "pokemon.received",
      "egg.hatched", "trade.completed", "save.writing" }) do
    mod.events:on(name, sync)
  end
  if gen == 2 then
    mod.events:on("game.ready", function(ev)
      local game = ev and ev.game or mod.game
      Dex.removeForms(game and game.data, forms)
      sync()
    end, 1)
  end
end

return Dex
