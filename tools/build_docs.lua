-- Builds the player reference in docs/ from the mod's own data, so it cannot
-- drift from what the game does:
--   docs/Item-Guide.md            the added items: price, where to buy, what evolves with them
--   docs/TM-Guide.md              the added TMs: move, price, where to buy, how many Pokemon learn it
--   docs/Move-Guide.md            physical / special with and without Move Split (the original moves
--                            that change), then the added moves: type, power, accuracy, PP, what they do
--   docs/Ability-Guide.md        the added abilities and what they do
--   docs/Fairy-Guide.md            every Fairy-type Pokemon, original, added and forms
--   docs/Pokemon-Guide.md          index of the added Pokemon
--   docs/pokemon/genN.md     every added species of one generation: types, its
--                            Gen 3 ability, and its level-up learnset
--   docs/pokedex/learnsets.js   the online Pokedex's moves, stats and abilities
--   docs/pokedex/evolutions.js  its evolutions (tools/build_evolutions.lua)
--   docs/pokedex/forms.js       its forms: how each is reached, items, stores, notes, pictures
--
-- Run from the mod root (names come from an imported cart):
--   luajit tools/build_docs.lua [<cart>/data/generated/gba/pokemon]
-- Default cart: ../gen1recomp/firered/data/generated/gba/pokemon

local cart = arg[1] or "../gen1recomp/firered/data/generated/gba/pokemon"

local function load(path)
  local f = assert(loadfile(path), path)
  return f()
end

local abilityNames = load(cart .. "/ability_names.lua")
local moveNames = load(cart .. "/move_names.lua")
local speciesNames = load(cart .. "/names.lua")
local national = load(cart .. "/national.lua")

-- "ROCK HEAD" -> "Rock Head", "DOUBLE-EDGE" -> "Double-Edge", "MR. MIME" -> "Mr. Mime"
local function title(s)
  s = tostring(s):lower():gsub("\226\128\153", "'")   -- a curly apostrophe is a plain one
  s = s:gsub("\195\137", "\195\169")                    -- lower() leaves UTF-8 alone: FLABÉBÉ
  return (s:gsub("(%a)([%w'\128-\255]*)", function(a, b) return a:upper() .. b end))
end

-- ---- data

local items = load("data/items.lua")
local shops = load("data/shops.lua")
-- the vending machines (data/vending.lua) are stores too: each one's tabs as one list
-- (one per place it stands); `gates` the Gym Badges a machine wants for an item (by slug, or a
-- TM's move)
local gates = {}
-- Red to Crystal: the same machines in the Celadon / Goldenrod Dept. Stores (src/gen12/vending.lua),
-- and the Exp. Candies sold with the vitamins (src/gen12/exp_candies.lua)
local GEN12_GAMES = { { "red", "blue", "yellow" }, { "gold", "silver", "crystal" } }
local gen12Places = load("src/gen12/vending.lua").PLACES
for _, m in ipairs(load("data/vending.lua")) do
  for key, n in pairs(m.badges or {}) do gates[key] = n end
  local add = {}
  for _, tab in ipairs(m.tabs) do
    for _, slug in ipairs(tab.add) do add[#add + 1] = slug end
  end
  for _, place in ipairs(m.places) do
    shops[#shops + 1] = { games = place.games, store = place.store, add = add }
  end
  local kind = m.places[1] and m.places[1].store:match("%((.-)%)$")
  for gen, games in ipairs(GEN12_GAMES) do
    local place = gen12Places[m.id] and gen12Places[m.id][gen]
    if place then
      shops[#shops + 1] = { games = games, store = place.store .. (kind and (" (" .. kind .. ")") or ""),
        add = add, machine = m.id }
    end
  end
end
do
  local candies = {}
  for _, c in ipairs(load("src/gen12/exp_candies.lua").LIST) do candies[#candies + 1] = (c.id:lower():gsub("_", "-")) end
  shops[#shops + 1] = { games = GEN12_GAMES[1], store = "Celadon Dept. Store 5F (vitamins)", add = candies }
  shops[#shops + 1] = { games = GEN12_GAMES[2], store = "Goldenrod Dept. Store 4F (vitamins)", add = candies }
end
local crossgen = load("data/species/crossgen.lua")
local forms = load("data/species/forms.lua")
-- the Fairy type (src/types.lua): species by National number and forms by id, modern typing
local fairy = load("data/types.lua")
-- moves newer than Gen 3 that are real moves (src/moves.lua): their names in learnsets
local newMoves = load("data/moves.lua")
for _, m in ipairs(newMoves) do moveNames[m.index] = m.full or m.name end
local index = load("data/species/index.lua")
local species = {}
for _, shard in ipairs(index.shards) do
  for _, r in ipairs(load("data/species/" .. shard)) do species[#species + 1] = r end
end
table.sort(species, function(a, b) return a.dex < b.dex end)

local byDex = {}
for _, r in ipairs(species) do byDex[r.dex] = title(r.name) end
-- cart species by national number
for internal, name in pairs(speciesNames) do
  local dex = national.toNational and national.toNational[internal]
  if dex and dex <= 386 and not byDex[dex] and name ~= "??????????" then byDex[dex] = title(name) end
end

local function out(path, lines)
  local f = assert(io.open(path, "wb"))
  f:write(table.concat(lines, "\n"), "\n")
  f:close()
end

-- ---- Item-Guide.md

-- the groups of games a store list covers, in the order the tables show them
local GROUPS = {
  { key = "frlg", first = "firered", label = "FireRed / LeafGreen" },
  { key = "rse", first = "ruby", label = "Ruby / Sapphire / Emerald" },
  { key = "rby", first = "red", label = "Red / Blue / Yellow", gen12 = true },
  { key = "gsc", first = "gold", label = "Gold / Silver / Crystal", gen12 = true },
}
local function groupOf(rule)
  for _, g in ipairs(rule.games) do
    for _, grp in ipairs(GROUPS) do
      if g == grp.first then return grp.key end
    end
  end
end

-- slug -> { frlg = { store, ... }, rse = { ... }, rby = { ... }, gsc = { ... } }
local sold = {}
local function soldAt(slug)
  return sold[slug] or { frlg = {}, rse = {}, rby = {}, gsc = {} }
end
for _, rule in ipairs(shops) do
  local g = groupOf(rule)
  for _, slug in ipairs(rule.add) do
    sold[slug] = soldAt(slug)
    table.insert(sold[slug][g], rule.store)
  end
end
-- "store; store" for one group of games, "not sold", or (an item only FireRed to Emerald have)
-- "not in these games"
local function where(slug, grp, gen3Only)
  if gen3Only and grp.gen12 then return "not in these games" end
  local list = soldAt(slug)[grp.key]
  return #list > 0 and table.concat(list, "; ") or "not sold"
end
-- the table header cells and the row cells for the store columns
local function groupHeads()
  local h, d = {}, {}
  for _, grp in ipairs(GROUPS) do h[#h + 1] = grp.label; d[#d + 1] = "---" end
  return table.concat(h, " | "), table.concat(d, "|")
end
local function groupCells(slug, gen3Only)
  local c = {}
  for _, grp in ipairs(GROUPS) do c[#c + 1] = where(slug, grp, gen3Only) end
  return table.concat(c, " | ")
end

-- slug -> list of "Source -> Target (how)"
local uses = {}
local METHOD = { EVO_ITEM = "use it on", EVO_TRADE_ITEM = "trade holding it",
                 EVO_TRADE = "use it on, in place of a trade" }
local function addUse(slug, source, target, method, note)
  uses[slug] = uses[slug] or {}
  table.insert(uses[slug], string.format("%s → %s (%s%s)", source, target, METHOD[method] or method,
    note and (", " .. note) or ""))
end
-- a level-up that needs a held item (src/conditional_evos.lua: Dusk Lycanroc, Alcremie)
local seenHold = {}
local function addHoldUse(slug, r, e)
  -- r: the source species record, or a { name = ... } stand-in for a cart species
  local base = e.target and byDex[e.target]
  local form
  if e.targetForm then
    for _, f in ipairs(forms) do
      if f.id == e.targetForm then base, form = byDex[f.baseDex], f.form break end
    end
  end
  base = base or ("#" .. tostring(e.target))
  -- one outcome of several (the held item alone picks it): name the form; when any of a
  -- list of items will do, the evolution is just Source -> Species
  local label = (form and type(e.when.hold) == "string") and
    (base .. " (" .. title((form:gsub("_", " "))) .. ")") or base
  local when = e.when and e.when.time and (e.when.time == "night" and ", at night" or ", by day") or ""
  local text = string.format("%s → %s (hold it while it levels up%s)", title(r.name), label, when)
  if not seenHold[slug .. text] then
    seenHold[slug .. text] = true
    uses[slug] = uses[slug] or {}
    table.insert(uses[slug], text)
  end
end
for _, r in ipairs(species) do
  for _, e in ipairs(r.evolutions or {}) do
    if e.item then
      local target = e.target and (byDex[e.target] or ("#" .. e.target)) or "?"
      if e.targetForm then
        for _, f in ipairs(forms) do
          if f.id == e.targetForm then
            target = (byDex[f.baseDex] or "?") .. " (" .. title((f.form:gsub("_", " "))) .. ")"
          end
        end
      end
      addUse(e.item, title(r.name), target, e.method)
    end
    local hold = e.when and e.when.hold
    if type(hold) == "string" then addHoldUse(hold, r, e)
    elseif type(hold) == "table" then
      for _, slug in ipairs(hold) do addHoldUse(slug, r, e) end
    end
  end
end
-- a form's own label: "Slowpoke (Galar)"
local formById = {}
for _, f in ipairs(forms) do formById[f.id] = f end
local function formLabel(f)
  return string.format("%s (%s)", title(f.name or f.baseSpecies:gsub("_", " ")), title((tostring(f.form):gsub("_", " "))))
end
local function stepTarget(e)
  if e.targetForm and formById[e.targetForm] then return formLabel(formById[e.targetForm]) end
  return e.target and (byDex[e.target] or ("#" .. e.target)) or "?"
end
for _, f in ipairs(forms) do
  for _, e in ipairs(f.evolutions or {}) do
    if e.item then addUse(e.item, formLabel(f), stepTarget(e), e.method) end
    local hold = e.when and e.when.hold
    if type(hold) == "string" then
      local when = e.when.time and (e.when.time == "night" and ", at night" or ", by day") or ""
      local text = string.format("%s → %s (hold it while it levels up%s)", formLabel(f), stepTarget(e), when)
      if not seenHold[hold .. text] then
        seenHold[hold .. text] = true
        uses[hold] = uses[hold] or {}
        table.insert(uses[hold], text)
      end
    end
  end
end
for _, e in ipairs(crossgen) do
  if e.item then
    addUse(e.item, byDex[e.source] or ("#" .. e.source), byDex[e.target] or ("#" .. e.target), e.method,
      e.gender == "M" and "male only" or e.gender == "F" and "female only" or nil)
  end
  local hold = e.when and e.when.hold
  if type(hold) == "string" then
    addHoldUse(hold, { name = byDex[e.source] or ("#" .. e.source) }, e)
  end
end

-- the Linking Cord (src/conditional_evos.lua): used in place of any trade, so it evolves the cart's
-- trade evolutions and every EVO_TRADE / EVO_TRADE_ITEM row of this mod's species, forms and the
-- cart species' new evolutions; a held-item trade still needs its item held (and uses it up)
local CART_TRADES = {  -- source dex, target dex, held item (nil: a plain trade)
  { 64, 65 }, { 67, 68 }, { 75, 76 }, { 93, 94 },                    -- Kadabra, Machoke, Graveler, Haunter
  { 61, 186, "King's Rock" }, { 79, 199, "King's Rock" }, { 95, 208, "Metal Coat" },
  { 123, 212, "Metal Coat" }, { 117, 230, "Dragon Scale" }, { 137, 233, "Up-Grade" },
  { 366, 367, "Deep Sea Tooth" }, { 366, 368, "Deep Sea Scale" },
}
local itemTitle = {}
for _, it in ipairs(items) do itemTitle[it.slug] = title(it.name) end
local function cordUse(source, target, slug)
  addUse("linking-cord", source, target, "EVO_TRADE",
    slug and ("while it holds " .. (itemTitle[slug] or title((slug:gsub("-", " "))))) or nil)
end
for _, p in ipairs(CART_TRADES) do
  addUse("linking-cord", byDex[p[1]], byDex[p[2]], "EVO_TRADE", p[3] and ("while it holds " .. p[3]) or nil)
end
for _, r in ipairs(species) do
  for _, e in ipairs(r.evolutions or {}) do
    if e.method == "EVO_TRADE" or e.method == "EVO_TRADE_ITEM" then cordUse(title(r.name), stepTarget(e), e.item) end
  end
end
for _, f in ipairs(forms) do
  for _, e in ipairs(f.evolutions or {}) do
    if e.method == "EVO_TRADE" or e.method == "EVO_TRADE_ITEM" then cordUse(formLabel(f), stepTarget(e), e.item) end
  end
end
for _, e in ipairs(crossgen) do
  if e.method == "EVO_TRADE" or e.method == "EVO_TRADE_ITEM" then
    cordUse(byDex[e.source] or ("#" .. e.source), byDex[e.target] or ("#" .. e.target), e.item)
  end
end

-- the items that are not for evolving, from the modules that register them: Exp. Candies
-- (src/exp_candies.lua) and the Dynamax items (src/dynamax.lua); slug as data/shops.lua spells it
local others = {}
local function slugOf(id) return (id:lower():gsub("_", "-")) end
for _, c in ipairs(load("src/exp_candies.lua").LIST) do
  others[#others + 1] = { slug = slugOf(c.id), name = c.name, price = c.price,
    use = "Use it on a Pokémon from the Bag: " .. c.amount .. " Exp. Points, with any level-ups, new moves "
      .. "and evolution a Rare Candy would give. Not sold on FireRed to Emerald: Dynamax Raids gives them "
      .. "as rewards. On Red to Crystal they are sold with the vitamins." }
end
local DYNAMAX_USE = {
  DYNAMAX_CANDY = "Use it on a Pokémon from the Bag: its Dynamax Level rises by 1, up to 10 (not Zacian, "
    .. "Zamazenta or Eternatus).",
  MAX_MUSHROOMS = "Use it on a Pokémon that has a Gigantamax form, with 3 in the Bag: they make a Max Soup "
    .. "that gives it the Gigantamax Factor, or takes the factor away if it has it (never Melmetal).",
  MAX_HONEY = "Not used on its own: Urshifu's Max Soup takes 1 Max Honey along with the 3 Max Mushrooms.",
  DYNAMAX_CRYSTAL = "No use from the Bag: Dynamax Raids spends one at a den for a legendary or mythical "
    .. "Pokémon's raid.",
}
do
  local okD, Dx = pcall(load("src/dynamax.lua"), { log = { info = function() end, warn = function() end } },
    { data = load("data/dynamax.lua") })
  for _, it in ipairs(okD and Dx.ITEMS or {}) do
    others[#others + 1] = { slug = slugOf(it.id), name = it.name, price = it.price, use = DYNAMAX_USE[it.id],
      gen3Only = true }
  end
end

-- the form items (data/form_changes.lua): what changes a Pokemon's form without evolving it
local FORM_USE = {
  gracidea = "Use it on Shaymin from the Bag, by day: it becomes Sky Forme (Grass / Flying, much faster). "
    .. "It is not used up. It does nothing at night or while Shaymin is frozen. Sky Forme turns back to "
    .. "Land Forme at night, when it is frozen, when it is put in the PC and when it is left at the Day Care.",
  ["reveal-glass"] = "Use it on Tornadus, Thundurus, Landorus or Enamorus: Incarnate Forme becomes Therian Forme, "
    .. "and the other way round. It is not used up.",
  ["zygarde-cube"] = "Use it on Zygarde: 50% Forme becomes 10% Forme, and the other way round. It is not used up.",
  ["prison-bottle"] = "Use it on Hoopa: it becomes Hoopa Unbound for three days, or until it is put in the PC. "
    .. "It is not used up.",
  ["red-nectar"] = "Use it on Oricorio in any other style: it becomes Baile Style. Used up.",
  ["yellow-nectar"] = "Use it on Oricorio in any other style: it becomes Pom-Pom Style. Used up.",
  ["pink-nectar"] = "Use it on Oricorio in any other style: it becomes Pa'u Style. Used up.",
  ["purple-nectar"] = "Use it on Oricorio in any other style: it becomes Sensu Style. Used up.",
  ["rotom-catalog"] = "Use it on Rotom: it enters the next appliance (Heat, Wash, Frost, Fan, Mow, then plain "
    .. "Rotom again), learning that appliance's move and forgetting the last one's. It is not used up.",
  ["dna-splicers"] = "Use it on Kyurem with Reshiram or Zekrom in the party: they fuse into White or Black Kyurem. "
    .. "Use it on the fused Kyurem to split them again. It is not used up.",
  ["n-solarizer"] = "Use it on Necrozma with Solgaleo in the party: they fuse into Dusk Mane Necrozma. "
    .. "Use it again to split them. It is not used up.",
  ["n-lunarizer"] = "Use it on Necrozma with Lunala in the party: they fuse into Dawn Wings Necrozma. "
    .. "Use it again to split them. It is not used up.",
  ["reins-of-unity"] = "Use it on Calyrex with Glastrier or Spectrier in the party: they join into Ice Rider or "
    .. "Shadow Rider Calyrex. Use it again to part them. It is not used up.",
  ["ability-patch"] = "Use it on a Pokemon: its ability becomes its species' hidden ability. Use another on it to get "
    .. "its own ability back. It stays with the Pokemon through evolution and form changes. It is used up.",
  ["ashs-cap"] = "Use it on a Greninja: Battle Bond becomes that Greninja's hidden ability for good (in place of "
    .. "Protean) and is switched on. After it knocks a foe out it is Ash-Greninja for the rest of the battle. An "
    .. "Ability Patch switches it back to its own ability, and to Battle Bond again. It is used up.",
  ["grooming-clippers"] = "Use it on Furfrou: it gets the next trim (Heart, Star, Diamond, Debutante, Matron, Dandy, "
    .. "La Reine, Kabuki, Pharaoh, then its natural coat). The fur grows back after five days, or in the PC. "
    .. "It is not used up.",
  ["space-meteorite"] = "Use it on Deoxys: it takes the next Forme (Attack, Defense, Speed, then Normal again), "
    .. "or pick one from the list. It is not used up. (Not the game's own Meteorite, a story item.)",
  ["costume-trunk"] = "Use it on Pikachu: it puts on a costume (Cosplay Pikachu, then Rock Star, Belle, Pop Star, "
    .. "Ph.D. and Libre, each learning its own move: Meteor Mash, Icicle Crash, Draining Kiss, Electric Terrain, "
    .. "Flying Press), or takes it off again. A Pikachu in costume does not evolve. It is not used up.",
  ["cap-case"] = "Use it on Pikachu: it puts on one of Ash's eight caps (Original, Hoenn, Sinnoh, Unova, Kalos, "
    .. "Alola, Partner, World), or takes it off again. A Pikachu in a cap does not evolve. It is not used up.",
}
for _, it in ipairs(load("data/form_changes.lua").items) do
  others[#others + 1] = { slug = it.slug, name = it.name, price = it.price, use = FORM_USE[it.slug] }
end

local function join(list, sep) return table.concat(list, sep) end

-- the Balls, training items and Charms (data/training.lua; src/balls.lua, src/training/core.lua,
-- src/charms.lua), sold by TRAINER EXPRESS but the Charms, which the Pokedex gives
do
  local STAT = { hp = "HP", attack = "Attack", defense = "Defense", spAtk = "Sp. Atk", spDef = "Sp. Def",
    speed = "Speed" }
  local NATURES = { "Hardy", "Lonely", "Brave", "Adamant", "Naughty", "Bold", "Docile", "Relaxed", "Impish",
    "Lax", "Timid", "Hasty", "Serious", "Jolly", "Naive", "Modest", "Mild", "Quiet", "Bashful", "Rash", "Calm",
    "Gentle", "Sassy", "Careful", "Quirky" }
  local BALL = {
    HEAL_BALL = "A Ball that catches as well as a Poké Ball and heals the Pokémon it catches (HP, status and PP).",
    DUSK_BALL = "x3 at night (8 p.m. to 4 a.m.) or in a cave; x1 otherwise.",
    QUICK_BALL = "x5 on a battle's first turn; x1 after it.",
    DREAM_BALL = "x4 on a sleeping Pokémon; x1 otherwise.",
    BEAST_BALL = "x5 on an Ultra Beast; x0.1 on any other Pokémon.",
  }
  local CHARM = {
    exp = "Your Pokémon get 1.5x the Exp. Points from battles.",
    catching = "Every Ball catches 1.2x as well.",
    oval = "The Day Care finds Eggs more often.",
    shiny = "Three times the chance of a shiny Pokémon, wild or from an Egg.",
  }
  local KIND = {
    mint = function(r)
      return "Use it on a Pokémon from the Bag: its stats grow as a " .. NATURES[r.nature + 1] .. " Pokémon's would. "
        .. "Its own nature stays (as do its shininess, gender and Hidden Power). Used up."
    end,
    cap = function() return "Use it on a Pokémon of Lv. 50 or higher: one stat you choose is trained to its best, "
      .. "as if its IV were 31 (on Red to Crystal, its DV 15). Its own IVs stay. Used up." end,
    goldCap = function() return "Use it on a Pokémon of Lv. 50 or higher: every stat is trained to its best. Used up." end,
    capsule = function() return "Use it on a Pokémon whose species has two abilities: it switches to the other one. Used up." end,
    feather = function(r) return "Use it on a Pokémon: 4 effort points in " .. STAT[r.stat] .. " (stat experience on "
      .. "Red to Crystal), within the usual limits, and a little friendship. Used up." end,
  }
  for _, r in ipairs(load("data/training.lua").items) do
    local use
    if r.kind == "ball" then use = BALL[r.id]
    elseif r.kind == "charm" then
      use = "Not sold: given when your Pokédex has " .. r.species .. " Pokémon caught. " .. CHARM[r.charm]
        .. " It works for as long as you have it."
    elseif KIND[r.kind] then use = KIND[r.kind](r) end
    others[#others + 1] = { slug = r.slug, name = r.name, price = r.price, use = use }
  end
end

-- the older evolution items the Red to Crystal machine sells as well (data/gen12/items.lua rows
-- that are not this mod's own items): { name, price }
local older = {}
do
  local ours = {}
  for _, it in ipairs(items) do ours[it.slug] = true end
  local NAME = { ["kings-rock"] = "King's Rock", ["up-grade"] = "Up-Grade", ["thunder-stone"] = "Thunder Stone" }
  for _, r in ipairs(load("data/gen12/items.lua")) do
    if not ours[r.slug] then
      older[#older + 1] = { name = NAME[r.slug] or title((r.slug:gsub("-", " "))), price = r.price }
    end
  end
  table.sort(older, function(a, b) return a.name < b.name end)
end
local function gen12Older()
  local names = {}
  for _, o in ipairs(older) do names[#names + 1] = o.name end
  return "the " .. #older .. " older evolution items (" .. join(names, ", ") .. ")"
end

local L = {
  "# Added items",
  "",
  "WoobleDex adds " .. #items .. " evolution items that the original games don't have, so the Pokémon",
  "that need them can evolve. They are all sold by the EVO EXPRESS vending machine: Celadon Dept.",
  "Store 4F in FireRed / LeafGreen and Red / Blue / Yellow, Lilycove Dept. Store 2F in Ruby /",
  "Sapphire / Emerald, Goldenrod Dept. Store 4F in Gold / Silver / Crystal. On Red to Crystal the",
  "machine also sells " .. gen12Older() .. ".",
  "",
  "Further down: [other items](#other-items), the Exp. Candies and the Dynamax items, and the",
  "[held items](#held-items).",
  "",
  "*Generated from `data/items.lua`, `data/shops.lua`, `data/vending.lua`, the Exp. Candy and Dynamax item lists by",
  "`tools/build_docs.lua`.*",
  "",
  "## Summary",
  "",
}
do
  local heads, dashes = groupHeads()
  L[#L + 1] = "| Item | Price | Badges | " .. heads .. " |"
  L[#L + 1] = "|---|---|---|" .. dashes .. "|"
end
for _, it in ipairs(items) do
  L[#L + 1] = string.format("| %s | ₽%d | %d | %s |", it.name, it.price, gates[it.slug] or 0, groupCells(it.slug))
end

L[#L + 1] = ""
L[#L + 1] = "Prices are what a store charges; it buys the item back at half. They come from Bulbapedia"
L[#L + 1] = "(twice the sell price listed for the earliest game that has one), or ₽2100, the Gen 3"
L[#L + 1] = "evolution stone price, where there is none. See [CREDITS](../CREDITS.md)."
L[#L + 1] = ""
L[#L + 1] = "Badges is how many Gym Badges the machine wants before it sells the item, after where the"
L[#L + 1] = "item turns up in the newest game that has Gym Badges; post-game finds need all 8."
L[#L + 1] = ""
L[#L + 1] = "## What each item is for"
L[#L + 1] = ""
L[#L + 1] = "On Red, Blue and Yellow, an item a Pokémon would hold to evolve can also be used on it, like a"
L[#L + 1] = "stone (the only way for a trade item there); see the"
L[#L + 1] = "[evolution guide](Evolution-Guide.md#on-red-blue-yellow-gold-silver-and-crystal)."
L[#L + 1] = ""
for _, it in ipairs(items) do
  L[#L + 1] = "### " .. it.name
  L[#L + 1] = ""
  L[#L + 1] = "- Price: ₽" .. it.price
  if (gates[it.slug] or 0) > 0 then L[#L + 1] = "- Needs " .. gates[it.slug] .. " Gym Badge" .. (gates[it.slug] == 1 and "" or "s") end
  for _, grp in ipairs(GROUPS) do L[#L + 1] = "- " .. grp.label .. ": " .. where(it.slug, grp) end
  local u = uses[it.slug]
  if u then
    table.sort(u)
    L[#L + 1] = "- Evolves: " .. join(u, "; ")
  end
  L[#L + 1] = ""
end

if #others > 0 then
  L[#L + 1] = "## Other items"
  L[#L + 1] = ""
  L[#L + 1] = "Not for evolving: the Exp. Candies, the Dynamax items for a Pokémon's Dynamax Level and"
  L[#L + 1] = "Gigantamax Factor (shown on its summary and in the PC; FireRed to Emerald only), the form items,"
  L[#L + 1] = "and the newer Balls and training items sold by the TRAINER EXPRESS vending machine (Celadon Dept."
  L[#L + 1] = "Store 2F in FireRed / LeafGreen and Red / Blue / Yellow, Lilycove Dept. Store 2F in Ruby /"
  L[#L + 1] = "Sapphire / Emerald, Goldenrod Dept. Store 5F in Gold / Silver / Crystal). The Charms are not"
  L[#L + 1] = "sold: the Pokédex gives them."
  L[#L + 1] = ""
  local heads, dashes = groupHeads()
  L[#L + 1] = "| Item | Price | " .. heads .. " |"
  L[#L + 1] = "|---|---|" .. dashes .. "|"
  for _, it in ipairs(others) do
    L[#L + 1] = string.format("| %s | %s | %s |", it.name, it.price > 0 and ("₽" .. it.price) or "not sold",
      groupCells(it.slug, it.gen3Only))
  end
  L[#L + 1] = ""
  for _, it in ipairs(others) do
    L[#L + 1] = "### " .. it.name
    L[#L + 1] = ""
    L[#L + 1] = it.price > 0 and ("- Price: ₽" .. it.price) or "- Not sold"
    if it.use then L[#L + 1] = "- " .. it.use end
    L[#L + 1] = ""
  end
end

-- the held items (data/held_items.lua): the first 36 are Generation 3's, which FireRed to
-- Emerald have of their own; the rest are new on every game
do
  local held = load("data/held_items.lua")
  local heldGates = {}
  for _, m in ipairs(load("data/vending.lua")) do if m.id == "held" then heldGates = m.badges or {} end end
  L[#L + 1] = "## Held items"
  L[#L + 1] = ""
  L[#L + 1] = "Items a Pokémon holds in battle, sold by the HELD EXPRESS vending machine (beside EVO EXPRESS:"
  L[#L + 1] = "Celadon Dept. Store 4F in FireRed / LeafGreen and Red / Blue / Yellow, Lilycove Dept. Store 2F"
  L[#L + 1] = "in Ruby / Sapphire / Emerald, Goldenrod Dept. Store 4F in Gold / Silver / Crystal). The ones"
  L[#L + 1] = "marked *Gen 3* are FireRed to Emerald's own and new only on Red to Crystal; the machine sells"
  L[#L + 1] = "a game's own held items too."
  L[#L + 1] = ""
  L[#L + 1] = "| Item | Price | Badges | What it does |"
  L[#L + 1] = "|---|---|---|---|"
  for i, r in ipairs(held) do
    L[#L + 1] = string.format("| %s%s | ₽%d | %d | %s |", title(r.name), i <= 36 and " *(Gen 3)*" or "",
      r.price, heldGates[r.slug] or 0, (r.desc:gsub("\n", " ")))
  end
  L[#L + 1] = ""
end

-- stores
local stores = {}
for _, rule in ipairs(shops) do stores[#stores + 1] = rule end
L[#L + 1] = "## By store"
L[#L + 1] = ""
for _, grp in ipairs(GROUPS) do
  local g = grp.key
  L[#L + 1] = "### " .. grp.label
  L[#L + 1] = ""
  for _, rule in ipairs(stores) do
    if groupOf(rule) == g then
      local names = {}
      for _, slug in ipairs(rule.add) do
        for _, list in ipairs({ items, others }) do
          for _, it in ipairs(list) do
            if it.slug == slug then names[#names + 1] = string.format("%s (₽%d)", it.name, it.price) end
          end
        end
      end
      if rule.machine == "evo" then
        for _, o in ipairs(older) do names[#names + 1] = string.format("%s (₽%d)", o.name:upper(), o.price) end
      end
      if #names > 0 then L[#L + 1] = "- **" .. rule.store .. "**: " .. join(names, ", ") end
    end
  end
  L[#L + 1] = ""
end
out("docs/Item-Guide.md", L)

-- ---- pokemon

local GEN = {
  ["generation-iv"] = 4, ["generation-v"] = 5, ["generation-vi"] = 6,
  ["generation-vii"] = 7, ["generation-viii"] = 8, ["generation-ix"] = 9,
  ["generation-x"] = 10,       -- the Generation X starters (tools/gen10.py)
}
local byGen = {}
for _, r in ipairs(species) do
  local g = GEN[r.generation] or 0
  byGen[g] = byGen[g] or {}
  table.insert(byGen[g], r)
end

-- real abilities newer than Gen 3 (src/abilities.lua): a slot whose ability is one of them shows
-- it; every other slot the closest Gen 3 ability, as in the game
local realAbilities = load("data/abilities.lua")
local realBySlug = {}
for _, d in ipairs(realAbilities.defs or {}) do realBySlug[d.slug] = d end
-- an added ability's name in full: the game's own spelling unless the summary screen's 12 letters
-- shortened it ("ROCKYPAYLOAD", "POWER CONST."), then the name spelled out from its slug
local function abilityTitle(d)
  local function words(x) return (tostring(x):lower():gsub("-", " "):gsub("[^%a ]", ""):gsub("%s+", " ")) end
  if words(d.name) == words(d.slug) then return title(d.name) end
  return (title((d.slug:gsub("-", " "))):gsub(" Of ", " of "))
end

local function abilityText(r)
  local names, seen = {}, {}
  local slots = r.baseSpecies and realAbilities.forms[r.id] or (not r.baseSpecies and realAbilities.species[r.dex])
  local anyReal = false
  for _, s in ipairs(slots or {}) do if realBySlug[s[1]] then anyReal = true end end
  if anyReal then
    for _, s in ipairs(slots) do
      local d = realBySlug[s[1]]
      local n = d and abilityTitle(d) or (abilityNames[s[2]] and title(abilityNames[s[2]]))
      if n and not seen[n] then seen[n] = true; names[#names + 1] = n end
    end
    return join(names, " / ")
  end
  for _, id in ipairs(r.abilities or {}) do
    local n = abilityNames[id]
    if n and not seen[n] then seen[n] = true; names[#names + 1] = title(n) end
  end
  return #names > 0 and join(names, " / ") or "none"
end

-- the hidden ability (the Ability Patch's): by form id, else the National number's
local function hiddenText(dex, formId)
  local e = formId and realAbilities.hiddenForms and realAbilities.hiddenForms[formId]
  e = e or (realAbilities.hidden and realAbilities.hidden[dex])
  if not e then return nil end
  local d = realBySlug[e[1]]
  if d then return abilityTitle(d) end
  local stand = (tonumber(e[2]) or 0) > 0 and abilityNames[e[2]] and title(abilityNames[e[2]]) or nil
  -- a newer ability FireRed to Emerald don't run (Solar Power): its own name, and the closest Gen 3
  -- ability the Ability Patch gives there (Red to Crystal run them all)
  local own = tostring(e[1]):gsub("-", " "):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)
    :gsub(" Of ", " of ")
  if stand and own:lower():gsub("[^%a]", "") ~= stand:lower():gsub("[^%a]", "") then return own .. " (" .. stand .. " on FireRed to Emerald)" end
  return stand or (own .. " (Red to Crystal only)")
end
-- the battle gimmicks' forms have one ability, which no Ability Patch changes
local FIXED = {}
do
  local gd = load("data/gimmicks.lua") or {}
  for _, x in ipairs(gd.megas or {}) do if x.form then FIXED[x.form] = true end end
  for _, x in ipairs(gd.primals or {}) do if x.form then FIXED[x.form] = true end end
  if type(gd.ultra) == "table" and gd.ultra.form then FIXED[gd.ultra.form] = true end
  for _, f in pairs(type(gd.tera) == "table" and gd.tera.forms or {}) do FIXED[f] = true end
end
local function hiddenOf(r)
  if r.baseSpecies and FIXED[r.id] then return nil end
  return hiddenText(r.baseDex or r.dex, r.baseSpecies and r.id or nil)
end

local function learnsetText(r)
  local parts = {}
  for _, row in ipairs(r.learnset or {}) do
    parts[#parts + 1] = string.format("%d %s", row[1], title(moveNames[row[2]] or ("Move " .. row[2])))
  end
  return join(parts, " · ")
end

local function typesText(r)
  local list = (r.baseSpecies and fairy.forms[r.id]) or (not r.baseSpecies and fairy.species[r.dex]) or r.types or {}
  local t = {}
  for i, ty in ipairs(list) do
    if i == 1 or ty ~= list[1] then t[#t + 1] = title(ty) end
  end
  return join(t, " / ")
end

os.execute("mkdir docs\\pokemon 2> nul")
local I = {
  "# Added Pokémon",
  "",
  "WoobleDex adds " .. #species .. " species, National Dex #387–1034 (Generations 4–9 and the nine",
  "Generation X starters), to FireRed, LeafGreen, Ruby, Sapphire and Emerald. Red, Blue and Yellow",
  "also get #152–386, and Gold, Silver and Crystal #252–386, so every game has all 1025 and the",
  "Generation X starters. Each entry below lists the typing, the abilities it has on FireRed to",
  "Emerald, and its level-up learnset (`level move`).",
  "",
  "**[Open the WoobleDex Pokédex](https://poooooby.github.io/national_dex_gen3/pokedex/)** for every Pokémon,",
  "the originals and forms included: moves, evolutions, forms and how to get them, with a link to share.",
  "",
  "*Generated from `data/species/` by `tools/build_docs.lua`.*",
  "",
  "## How to read the entries",
  "",
  "- **Ability.** " .. #(realAbilities.defs or {}) .. " newer abilities work for real ([the list](Ability-Guide.md));",
  "  any other is the closest Gen 3 ability (for example Simple becomes Own Tempo), which the",
  "  Pokémon shows and acts like. A second name is its second ability slot.",
  "- **Hidden ability.** The one an Ability Patch gives it ([Item Guide](Item-Guide.md)).",
  "- **Typing.** The modern typing, Fairy included (Gen 6's type chart).",
  "- **Learnset.** The same moves at the same levels as in the modern games. Newer moves work for",
  "  real ([the list](Move-Guide.md)); the few that can't are replaced, at the same level, by the closest",
  "  older move.",
  "- TM, HM, tutor and egg moves are not listed here.",
  "",
  "## Generations",
  "",
}
for g = 4, 10 do
  local list = byGen[g] or {}
  if #list > 0 then
    I[#I + 1] = string.format("- [Generation %d](pokemon/gen%d.md): #%d–%d, %d Pokémon", g, g,
      list[1].dex, list[#list].dex, #list)
  end
end
I[#I + 1] = ""
I[#I + 1] = "## Alternate forms"
I[#I + 1] = ""
I[#I + 1] = "- [Forms](Form-Guide.md): Alolan, Galarian, Hisuian and Paldean forms, Wormadam's cloaks, the Rotom appliances,"
I[#I + 1] = "  the Therian and Origin forms and more, each a Pokémon of its own."
I[#I + 1] = ""
I[#I + 1] = "## By type"
I[#I + 1] = ""
I[#I + 1] = "- [Fairy](Fairy-Guide.md): every Fairy-type Pokémon, the originals that became part Fairy included."
out("docs/Pokemon-Guide.md", I)

for g = 4, 10 do
  local list = byGen[g]
  if list and #list > 0 then
    local P = {
      string.format("# Generation %d Pokémon", g),
      "",
      string.format("%d Pokémon, #%d–%d. [Back to the index](../Pokemon-Guide.md).", #list, list[1].dex, list[#list].dex),
      "",
    }
    if g == 10 then
      P[#P + 1] = "The Generation X starters. Only the first three have been shown so far: their evolutions,"
      P[#P + 1] = "stats, moves, sizes and Pokédex entries are WoobleDex's own."
      P[#P + 1] = ""
    end
    for _, r in ipairs(list) do
      P[#P + 1] = string.format("### #%d %s", r.dex, title(r.name))
      P[#P + 1] = ""
      P[#P + 1] = "- Type: " .. typesText(r)
      P[#P + 1] = "- Ability: " .. abilityText(r)
      if hiddenOf(r) then P[#P + 1] = "- Hidden ability: " .. hiddenOf(r) end
      P[#P + 1] = "- Learnset: " .. learnsetText(r)
      P[#P + 1] = ""
    end
    out(string.format("docs/pokemon/gen%d.md", g), P)
  end
end

-- ---- forms

-- (forms is loaded with the other data above)
-- the item's full name (the in-game one may be abbreviated to fit 14 characters)
local FULL_NAME = { ["leaders-crest"] = "Leader's Crest", ["scroll-of-darkness"] = "Scroll of Darkness",
                    ["scroll-of-waters"] = "Scroll of Waters" }
local function itemText(slug) return FULL_NAME[slug] or title((slug:gsub("-", " "))) end
-- how a form evolves, in words: "into Sandslash (Alola) with an Ice Stone"
local function evolvesText(r)
  local parts = {}
  for _, e in ipairs(r.evolutions or {}) do
    local how
    if e.method == "EVO_ITEM" then how = "use " .. itemText(e.item)
    elseif e.method == "EVO_TRADE" then how = "trade"
    elseif e.method == "EVO_TRADE_ITEM" then how = "trade holding " .. itemText(e.item)
    elseif e.method == "EVO_FRIENDSHIP" then how = "high friendship"
    else
      local w = e.when or {}
      local bits = {}
      if (e.level or 1) > 1 then bits[#bits + 1] = "level " .. e.level end
      if w.hold then bits[#bits + 1] = "holding " .. itemText(type(w.hold) == "string" and w.hold or w.hold[1]) end
      if w.crits then bits[#bits + 1] = "after " .. w.crits .. " critical hits in one battle" end
      if w.hpLost then bits[#bits + 1] = "leveling up " .. w.hpLost .. "+ HP down" end
      if w.recoil then bits[#bits + 1] = "after " .. w.recoil .. " recoil damage" end
      if w.gender then bits[#bits + 1] = (w.gender == "F" and "female" or "male") end
      if w.time == "night" then bits[#bits + 1] = "at night" elseif w.time == "day" then bits[#bits + 1] = "by day" end
      how = #bits > 0 and table.concat(bits, ", ") or "level up"
    end
    parts[#parts + 1] = string.format("into %s (%s)", stepTarget(e), how)
  end
  return #parts > 0 and table.concat(parts, "; ") or nil
end

local function formName(r)
  local label = tostring(r.form):gsub("_", " ")
  return string.format("%s (%s)", title(r.name or r.baseSpecies:gsub("_", " ")), title(label))
end
local F = {
  "# Alternate forms",
  "",
  "WoobleDex adds " .. #forms .. " alternate forms. Each is a Pokémon of its own with its own",
  "stats, typing, ability and moves, and shows its base Pokémon's Pokédex number. Seeing or catching a",
  "form also counts the base Pokémon in your Pokédex.",
  "",
  "*Generated from `data/species/forms.lua` by `tools/build_docs.lua`.*",
  "",
  "## How to read the entries",
  "",
  "- **Where do they come from?** A spawn mod puts the ones that are wild in the real games in the wild",
  "  ([WoobleSpawns](https://github.com/poooooby/g1r_modern_spawns) does), and many evolve from another form:",
  "  see each form's *Evolves* line and the [evolution and forms guide](Evolution-Guide.md). Any form",
  "  can also be made with the save editor.",
  "- Ability, typing and moves follow the same rules as the other Pokémon (see the [index](Pokemon-Guide.md)).",
  "- **Looks a Pokémon is born with** (Vivillon's pattern, Squawkabilly's plumage, Tatsugiri's look, the",
  "  female Indeedee, Low Key Toxtricity, and the rare Spiky-eared Pichu, Original Color Magearna, Dada",
  "  Zarude and Roaming Gimmighoul): a wild or hatched one takes its look as it appears and keeps it for",
  "  life, and an evolution gives the matching look.",
  "- Left out: Gigantamax forms and gender differences (those use the same Pokémon with a different picture).",
  "",
}
local group = {}
for _, r in ipairs(forms) do
  local key = r.baseSpecies
  if not group[key] then group[key] = {}; group[#group + 1] = key end
  table.insert(group[key], r)
end
for _, base in ipairs(group) do
  for _, r in ipairs(group[base]) do
    F[#F + 1] = string.format("### %s — #%d", formName(r), r.baseDex)
    F[#F + 1] = ""
    F[#F + 1] = "- Type: " .. typesText(r)
    F[#F + 1] = "- Ability: " .. abilityText(r)
    if hiddenOf(r) then F[#F + 1] = "- Hidden ability: " .. hiddenOf(r) end
    F[#F + 1] = "- Learnset: " .. learnsetText(r)
    local evo = evolvesText(r)
    if evo then F[#F + 1] = "- Evolves: " .. evo end
    F[#F + 1] = ""
  end
end
out("docs/Form-Guide.md", F)

-- ---- Fairy-Guide.md: every Fairy-type Pokemon (data/types.lua is the typing the game uses)

-- GitHub's heading anchor: lower case, punctuation dropped, spaces to hyphens
local function anchor(text)
  local a = text:gsub("\226\128\148", ""):lower()
  return (a:gsub("[^%w%- \128-\255]", ""):gsub(" ", "-"))
end
local function hasFairy(list)
  for _, ty in ipairs(list or {}) do if ty == "FAIRY" then return true end end
  return false
end
local recordByDex = {}
for _, r in ipairs(species) do recordByDex[r.dex] = r end
local FY = {
  "# Fairy-type Pokémon",
  "",
  "Every Pokémon that is part Fairy in this mod, with its typing as the game uses it. Fairy beats",
  "Dragon, Dark and Fighting; Fire, Poison and Steel resist it; Dragon moves can't touch it, and",
  "Poison and Steel moves hit it hard. [Back to the index](Pokemon-Guide.md).",
  "",
  "*Generated from `data/types.lua` by `tools/build_docs.lua`.*",
  "",
  "## Pokémon",
  "",
  "| # | Pokémon | Type | |",
  "|---|---|---|---|",
}
local dexes, originals = {}, 0
for dex, list in pairs(fairy.species or {}) do if hasFairy(list) then dexes[#dexes + 1] = dex end end
table.sort(dexes)
for _, dex in ipairs(dexes) do
  local r = recordByDex[dex]
  local name = byDex[dex] or ("#" .. dex)
  local typed = typesText(r or { dex = dex })
  local where
  if r then
    local g = GEN[r.generation] or 0
    where = string.format("[Generation %d](pokemon/gen%d.md#%s)", g, g, anchor(string.format("#%d %s", dex, title(r.name))))
  else
    originals = originals + 1
    where = "Gen 1–3 original"
  end
  FY[#FY + 1] = string.format("| %d | %s | %s | %s |", dex, name, typed, where)
end
local fairyForms = {}
for _, f in ipairs(forms) do
  if hasFairy(fairy.forms and fairy.forms[f.id]) then fairyForms[#fairyForms + 1] = f end
end
table.sort(fairyForms, function(a, b)
  if a.baseDex ~= b.baseDex then return a.baseDex < b.baseDex end
  return a.slot < b.slot
end)
if #fairyForms > 0 then
  FY[#FY + 1] = ""
  FY[#FY + 1] = "## Forms"
  FY[#FY + 1] = ""
  FY[#FY + 1] = "| # | Form | Type |"
  FY[#FY + 1] = "|---|---|---|"
  for _, f in ipairs(fairyForms) do
    local heading = string.format("%s — #%d", formName(f), f.baseDex)
    FY[#FY + 1] = string.format("| %d | [%s](Form-Guide.md#%s) | %s |", f.baseDex, formName(f), anchor(heading), typesText(f))
  end
end
FY[#FY + 1] = ""
FY[#FY + 1] = string.format("%d Pokémon (%d of them originals from #1–386) and %d forms.", #dexes, originals, #fairyForms)
out("docs/Fairy-Guide.md", FY)

-- ---- moves

local physical = { NORMAL = true, FIGHTING = true, FLYING = true, POISON = true, GROUND = true,
                   ROCK = true, BUG = true, GHOST = true, STEEL = true }
local split = load("data/move_split.lua")
-- the cart's own moves whose class changes with Move Split (FireRed's table: the five Gen 3
-- games share it; Red to Crystal use the same modern typing, data/gen12/cart.lua)
local CART_TYPES = { [0] = "NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL",
                     "MYSTERY", "FIRE", "WATER", "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK" }
local BY_ITS_TYPE = { [237] = true, [311] = true }   -- Hidden Power, Weather Ball: their type varies
local cartMoves = load(cart .. "/battle_moves.lua").moves
local changed = {}
for num = 1, 354 do
  local m, class = cartMoves[num], split[num]
  if m and class and m.power > 0 then
    local t = CART_TYPES[m.type] or "NORMAL"
    local kind = BY_ITS_TYPE[num] and "By its type" or (physical[t] and "Physical" or "Special")
    local today = class == "p" and "Physical" or "Special"
    if kind ~= today then
      changed[#changed + 1] = { name = title(moveNames[num] or tostring(num)), type = BY_ITS_TYPE[num] and "Varies" or title(t), kind = kind,
                                today = today, power = m.power }
    end
  end
end
table.sort(changed, function(a, b) return a.name < b.name end)

local M = {
  "# Moves",
  "",
  "## Physical and special",
  "",
  "In the original games a move's **type** decides whether it is physical or special: Normal,",
  "Fighting, Flying, Poison, Ground, Rock, Bug, Ghost and Steel moves are physical, every other",
  "type (Fairy included) is special. Physical moves hit with Attack against Defense, special ones",
  "with Sp. Atk against Sp. Def.",
  "",
  "Turn on the **Move Split** option and the **move itself** decides, as in today's games: Shadow",
  "Ball and Moonblast are special, Crunch, Shadow Claw and Fire Punch physical. It works on every",
  "game, Red to Emerald, and changes everything that cares: which stats hit, burns halving",
  "physical damage, Reflect and Light Screen, and what Counter and Mirror Coat hit back. Link",
  "battles on FireRed to Emerald always use the game's own rule, so both players' games agree.",
  "",
  "### Original moves that change",
  "",
  "The " .. #changed .. " moves from Red to Emerald that change with Move Split. Every other original",
  "move stays as it is. A **—** for power is a move whose damage is worked out another way.",
  "",
  "| Move | Type | Without Move Split | With Move Split | Power |",
  "|---|---|---|---|---|",
}
for _, c in ipairs(changed) do
  M[#M + 1] = string.format("| %s | %s | %s | %s | %s |", c.name, c.type, c.kind, c.today,
    c.power > 1 and tostring(c.power) or "—")
end
for _, line in ipairs({
  "",
  "## Added moves",
  "",
  "The " .. #newMoves .. " moves from later generations that work in battle here. Pokémon learn them by",
  "level-up, as egg moves or from [TMs](TM-Guide.md). The few left (moves that need a partner to act out",
  "of turn, such as After You and Instruct) are swapped for the closest original move. **Kind** is",
  "physical or special by the move's type, as these games do; **Move Split** is what the move is",
  "with that option on.",
  "",
  "| Move | Type | Kind | Move Split | Power | Accuracy | PP | What it does |",
  "|---|---|---|---|---|---|---|---|",
}) do M[#M + 1] = line end
local sortedMoves = {}
for _, m in ipairs(newMoves) do sortedMoves[#sortedMoves + 1] = m end
table.sort(sortedMoves, function(a, b) return (a.full or a.name) < (b.full or b.name) end)
for _, m in ipairs(sortedMoves) do
  local kind = m.power == 0 and "Status" or (physical[m.type] and "Physical" or "Special")
  local today = m.power == 0 and "Status" or ({ p = "Physical", s = "Special" })[split[m.index]] or kind
  local text = (m.rse or m.frlg or ""):gsub("%c", " ")
  M[#M + 1] = string.format("| %s | %s | %s | %s | %s | %s | %d | %s |", m.full or title(m.name), title(m.type), kind, today,
    m.power > 1 and tostring(m.power) or "—", m.accuracy > 0 and tostring(m.accuracy) or "—", m.pp, text)
end
out("docs/Move-Guide.md", M)

-- ---- abilities

local A = {
  "# Added Abilities",
  "",
  "Abilities from later generations that work here: every one a Pokémon in these games can have. The",
  "ones that act on a partner (Battery, Power Spot, Friend Guard, Commander, Receiver, Hospitality,",
  "Healer...) work in double battles, and Honey Gather finds Honey after a battle.",
  "The summary screen has room for one short line, so **What it does** below is the full effect, with",
  "every number and anything that works differently from the newer games. These games decide physical",
  "or special by a move's type, unless the **Move Split** option is on.",
  "",
  "| Ability | Summary screen | What it does |",
  "|---|---|---|",
}
local sortedAbilities = {}
for _, d in ipairs(realAbilities.defs or {}) do sortedAbilities[#sortedAbilities + 1] = d end
table.sort(sortedAbilities, function(a, b) return a.name < b.name end)
for _, d in ipairs(sortedAbilities) do
  A[#A + 1] = string.format("| %s | %s | %s |", abilityTitle(d), d.text, d.detail or d.text)
end
out("docs/Ability-Guide.md", A)

-- ---- tms

local tms = load("data/tms.lua")
local moveById = {}
for _, m in ipairs(newMoves) do moveById[m.id] = m end
local TM = {
  "# Added TMs",
  "",
  "TMs for the newer moves, numbered after the games' own 50, on every game from Red to Emerald:",
  "every move that is a TM in Scarlet / Violet or Sword / Shield and works in battle here. They go",
  "in the TM Case on FireRed to Emerald and in the Bag's TM pocket on Red to Crystal (both made",
  "bigger to hold them all), are used up when taught like the games' own TMs, and a Pokémon can",
  "learn one if it learns that move by TM in any of the main games. Badges is how many Gym Badges",
  "the TM machine wants before it sells one, after where the TM turns up in its newest game;",
  "post-game finds need all 8.",
  "",
  "*Generated from `data/tms.lua`, `data/shops.lua` and `data/vending.lua` by `tools/build_docs.lua`.*",
  "",
}
do
  local heads, dashes = groupHeads()
  TM[#TM + 1] = "| TM | Move | Type | Price | Badges | " .. heads .. " | Pokémon |"
  TM[#TM + 1] = "|---|---|---|---|---|" .. dashes .. "|---|"
end
for _, t in ipairs(tms) do
  local m = moveById[t.move] or {}
  TM[#TM + 1] = string.format("| TM%d | %s | %s | ₽%d | %d | %s | %d |", t.number, m.full or title(t.move:gsub("_", " ")),
    title(m.type or "?"), t.price, gates[t.move] or 0, groupCells(t.id:lower()), #t.dex + #t.forms)
end
out("docs/TM-Guide.md", TM)

-- ---- learnsets: docs/learnsets/data.js for the searchable page (docs/learnsets/index.html, on
-- GitHub Pages): every Pokemon #1-1025 and every form, with its level-up moves, TMs / HMs, tutor
-- moves (FireRed / LeafGreen's and Emerald's) and egg moves. The originals' level-up and egg lists
-- are given twice: with Modern Moves (src/modern_learnsets.lua's merge, the default) and the
-- game's own (lv0 / egg0).
local learnsetCount
do
  local bit = require("bit")
  local cartLearnsets = load(cart .. "/learnsets.lua")
  local cartEggs = load(cart .. "/egg_moves.lua")
  local cartTypes = load(cart .. "/types.lua")
  local cartAbilities = load(cart .. "/abilities.lua")
  local cartStats = load(cart .. "/stats.lua")
  local tmhm = load(cart .. "/tmhm.lua")
  local modern = load("data/species/modern.lua")
  local descriptions = load(cart .. "/descriptions.lua").MOVES or {}
  local okE, emTutor = pcall(load, (cart:gsub("firered", "emerald")) .. "/tutor.lua")
  local tutors = { frlg = load(cart .. "/tutor.lua"), em = okE and emTutor or nil }

  -- moves: id -> { name, type, power, accuracy, pp, kind by type, kind with Move Split, text }
  local fairyMoves = {}
  for _, id in ipairs(fairy.moves or {}) do fairyMoves[(id:gsub("_", " "))] = true end
  local function kinds(num, t, power)
    if power == 0 then return "-", "-" end
    local byType = BY_ITS_TYPE[num] and "v" or (physical[t] and "p" or "s")
    return byType, split[num] or byType
  end
  local moves = {}
  for num = 1, 354 do
    local m = cartMoves[num]
    local name = moveNames[num]
    if m and name then
      local t = fairyMoves[name] and "FAIRY" or (CART_TYPES[m.type] or "NORMAL")
      if t == "MYSTERY" then t = "???" end
      local byType, today = kinds(num, t, m.power)
      -- (the ROM's text keys drop a hyphen: MOVE_DOUBLEEDGE, MOVE_WILLOWISP)
      local desc = descriptions["MOVE_" .. name:gsub(" ", "_"):gsub("%-", "")] or ""
      moves[num] = { title(name), title(t), m.power, m.accuracy, m.pp, byType, today, (desc:gsub("%s*\n%s*", " ")) }
    end
  end
  for _, m in ipairs(newMoves) do
    local byType, today = kinds(m.index, m.type, m.power)
    moves[m.index] = { m.full or title(m.name), title(m.type), m.power, m.accuracy, m.pp, byType, today,
                       ((m.rse or m.frlg or ""):gsub("%s*\n%s*", " ")) }
  end

  -- machines: move id -> "TM01" .. "HM08", then the added TM51+
  local machines, machineOf = {}, {}
  for i = 0, 57 do
    local mv = tmhm.machines[i]
    if mv then
      machineOf[mv] = i < 50 and string.format("TM%02d", i + 1) or string.format("HM%02d", i - 49)
      machines[#machines + 1] = mv
    end
  end
  local addedTms = {}   -- { move index, dex set, form set }
  for _, t in ipairs(tms) do
    local m = moveById[t.move]
    if m then
      machineOf[m.index] = "TM" .. t.number
      local dexSet, formSet = {}, {}
      for _, d in ipairs(t.dex or {}) do dexSet[d] = true end
      for _, f in ipairs(t.forms or {}) do formSet[f] = true end
      addedTms[#addedTms + 1] = { m.index, dexSet, formSet }
    end
  end
  local function tutorMoves(tut)
    local list = {}
    if not tut then return list end
    for i = 0, 63 do if tut.moves[i] then list[#list + 1] = tut.moves[i] end end
    return list
  end
  local tutorList = { frlg = tutorMoves(tutors.frlg), em = tutorMoves(tutors.em) }
  -- who teaches each tutor move, by the cart's tutor number (tutor.lua `moves` order). Traced
  -- 2026-11-21 from the carts' own scripts: the map whose person sets VAR_0x8005 to that number
  -- before ChooseMonForMoveTutor; Emerald's other 20 are Battle Frontier Lounge 7's two tutors,
  -- for the Battle Points each move's script sets (VAR_0x8008). Every other tutor teaches once
  -- (all of FireRed / LeafGreen's: the page says so once).
  local WHERE = {
    frlg = {
      [0] = "Route 4", "Seven Island", "Route 4", "Four Island, in a house",
      "Victory Road 2F", "Celadon Dept. Store 3F", "Pewter Museum of Science",
      "Copycat's house 2F, Saffron City", "Pokémon Lab, Cinnabar Island",
      "Celadon City", "Viridian City", "Silph Co. 2F", "Mt. Ember",
      "Rock Tunnel B1F", "Fuchsia City",
    },
    em = {
      [0] = "Battle Frontier, Lounge 7: 24 BP", "Battle Frontier, Lounge 7: 48 BP",
      "Battle Frontier, Lounge 7: 48 BP", "Battle Frontier, Lounge 7: 48 BP",
      "Sootopolis City Pokémon Center (once)", "Battle Frontier, Lounge 7: 48 BP",
      "Battle Frontier, Lounge 7: 24 BP", "Lavaridge Town, in a house (once)",
      "Fallarbor Town Poké Mart (once)", "Battle Frontier, Lounge 7: 16 BP",
      "Battle Frontier, Lounge 7: 24 BP", "Battle Frontier, Lounge 7: 48 BP",
      "Pacifidlog Town Pokémon Center (once)", "Battle Frontier, Lounge 7: 48 BP",
      "Lilycove Dept. Store rooftop (once)", "Mossdeep City (once)", "Mauville City (once)",
      "Battle Frontier, Lounge 7: 48 BP", "Battle Frontier, Lounge 7: 24 BP",
      "Battle Frontier, Lounge 7: 24 BP", "Battle Frontier, Lounge 7: 48 BP",
      "Battle Frontier, Lounge 7: 24 BP", "Battle Frontier, Lounge 7: 48 BP",
      "Slateport City, Pokémon Fan Club (once)", "Fortree City, in a house (once)",
      "Battle Frontier, Lounge 7: 24 BP", "Battle Frontier, Lounge 7: 16 BP",
      "Battle Frontier, Lounge 7: 48 BP", "Battle Frontier, Lounge 7: 48 BP",
      "Verdanturf Town Pokémon Center (once)",
    },
  }
  -- the move each place teaches (the order above is the carts'; checked against tutor.lua)
  local EXPECT = {
    frlg = { [0] = 5, 14, 25, 34, 38, 68, 69, 102, 118, 135, 138, 86, 153, 157, 164 },
    em = { [0] = 5, 14, 25, 34, 38, 68, 69, 102, 118, 135, 138, 86, 153, 157, 164, 223, 205, 244, 173, 196,
           203, 189, 8, 207, 214, 129, 111, 9, 7, 210 },
  }
  local tutorWhere = { frlg = {}, em = {} }
  for g, list in pairs(WHERE) do
    local tut = tutors[g]
    if tut then
      for i = 0, #list do
        assert(tut.moves[i] == EXPECT[g][i], g .. " tutor " .. i .. " is no longer the move this list names")
        tutorWhere[g][tostring(tut.moves[i])] = list[i]
      end
    end
  end

  local function machineOrder(list)
    table.sort(list, function(a, b)
      local x, y = machineOf[a], machineOf[b]
      local hx, hy = x:sub(1, 2) == "HM", y:sub(1, 2) == "HM"
      if hx ~= hy then return hy end
      return tonumber(x:sub(3)) < tonumber(y:sub(3))
    end)
    return list
  end
  local function addedTmsFor(dex, formId, out)
    for _, t in ipairs(addedTms) do
      if (formId and t[3][formId]) or (not formId and t[2][dex]) then out[#out + 1] = t[1] end
    end
  end
  -- ours: `teach` is every move learnable by a TM, HM or tutor in some main game
  local function teachSplit(r, formId)
    local set = {}
    for _, mv in ipairs(r.teach or {}) do set[mv] = true end
    local tm, tf, te = {}, {}, {}
    for _, mv in ipairs(machines) do if set[mv] then tm[#tm + 1] = mv end end
    addedTmsFor(r.dex, formId, tm)
    for _, mv in ipairs(tutorList.frlg) do if set[mv] then tf[#tf + 1] = mv end end
    for _, mv in ipairs(tutorList.em) do if set[mv] then te[#te + 1] = mv end end
    return machineOrder(tm), tf, te
  end
  local function rows(list)
    local out = {}
    for i, row in ipairs(list or {}) do out[i] = { row[1], row[2] } end
    return out
  end
  -- src/modern_learnsets.lua's merged(): the cart's rows plus today's, a move in both at the earlier level
  local function merged(base, extra)
    local out, at = {}, {}
    for i, row in ipairs(base) do
      out[i] = row
      local j = at[row[2]]
      if j == nil or row[1] < out[j][1] then at[row[2]] = i end
    end
    for _, row in ipairs(extra) do
      local j = at[row[2]]
      if j == nil then
        out[#out + 1] = { row[1], row[2] }
        at[row[2]] = #out
      elseif row[1] < out[j][1] then
        out[j] = { row[1], row[2] }
      end
    end
    local order = {}
    for i, row in ipairs(out) do order[row] = i end
    table.sort(out, function(a, b)
      if a[1] ~= b[1] then return a[1] < b[1] end
      return order[a] < order[b]
    end)
    return out
  end
  local function key(name)
    local s = name:lower():gsub("\226\153\128", "-f"):gsub("\226\153\130", "-m"):gsub("\195\169", "e")
    s = s:gsub("[%.'’:]", ""):gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
    return s
  end
  local function statsOf(b)
    return { b.hp, b.attack, b.defense, b.specialAttack, b.specialDefense, b.speed }
  end
  local function typeList(r)
    local list = (r.baseSpecies and fairy.forms[r.id]) or (not r.baseSpecies and fairy.species[r.dex]) or r.types or {}
    local t = {}
    for i, ty in ipairs(list) do if i == 1 or ty ~= list[1] then t[#t + 1] = title(ty) end end
    return t
  end

  local mons = {}
  -- the originals, by National number
  local internalOf = {}
  for internal, dex in pairs(national.toNational) do
    if dex >= 1 and dex <= 386 and not internalOf[dex] then internalOf[dex] = internal end
  end
  for dex = 1, 386 do
    local sp = internalOf[dex]
    if sp then
      local name = title(speciesNames[sp])
      local tl = {}
      for i, id in ipairs(cartTypes[sp] or {}) do
        local t = CART_TYPES[id]
        if t and (i == 1 or id ~= cartTypes[sp][1]) then tl[#tl + 1] = title(t) end
      end
      if fairy.species[dex] then tl = typeList({ dex = dex }) end
      local an, seen = {}, {}
      for _, id in ipairs(cartAbilities[sp] or {}) do
        local n = id > 0 and abilityNames[id]
        if n and not seen[n] then seen[n] = true; an[#an + 1] = title(n) end
      end
      local st = cartStats[sp] or {}
      local own = rows(cartLearnsets[sp])
      local add = modern[dex] or {}
      local lv = merged(rows(cartLearnsets[sp]), add.learnset or {})
      local egg0 = cartEggs[sp]
      local egg = egg0
      if egg0 and add.eggMoves then
        egg = {}
        local have = {}
        for i, mv in ipairs(egg0) do egg[i] = mv; have[mv] = true end
        for _, mv in ipairs(add.eggMoves) do if not have[mv] then egg[#egg + 1] = mv end end
      end
      local tm = {}
      local set = tmhm.learnsets[sp] or { lo = 0, hi = 0 }
      for i, mv in ipairs(machines) do
        local idx = i - 1
        local word = idx < 32 and set.lo or set.hi
        if bit.band(bit.tobit(word), bit.lshift(1, idx % 32)) ~= 0 then tm[#tm + 1] = mv end
      end
      addedTmsFor(dex, nil, tm)
      local function tutorFor(g)
        local tut, out = tutors[g], {}
        if not tut then return out end
        local mask = tut.learnsets[sp] or 0
        for i = 0, 63 do
          local mv = tut.moves[i]
          if mv and math.floor(mask / 2 ^ i) % 2 == 1 then out[#out + 1] = mv end
        end
        return out
      end
      mons[#mons + 1] = { k = key(name), n = name, d = dex, t = tl, a = table.concat(an, " / "), h = hiddenText(dex),
        s = { st.hp, st.atk, st.def, st.spa, st.spd, st.spe }, lv = lv, lv0 = own, tm = machineOrder(tm),
        tf = tutorFor("frlg"), te = tutorFor("em"), egg = egg or {}, egg0 = egg0 or {} }
    end
  end
  for _, r in ipairs(species) do
    local tm, tf, te = teachSplit(r)
    local name = title(r.name)
    mons[#mons + 1] = { k = key(name), n = name, d = r.dex, t = typeList(r), a = abilityText(r), h = hiddenOf(r),
      s = statsOf(r.baseStats), lv = rows(r.learnset), tm = tm, tf = tf, te = te, egg = r.eggMoves or {} }
  end
  for _, r in ipairs(forms) do
    local tm, tf, te = teachSplit(r, r.id)
    mons[#mons + 1] = { k = key((r.id:gsub("_", "-"))), n = formName(r), d = r.baseDex, f = true, t = typeList(r),
      a = abilityText(r), h = hiddenOf(r), s = statsOf(r.baseStats), lv = rows(r.learnset), tm = tm, tf = tf, te = te,
      egg = r.eggMoves or {} }
  end
  table.sort(mons, function(a, b)
    if a.d ~= b.d then return a.d < b.d end
    if (a.f or false) ~= (b.f or false) then return not a.f end
    return a.n < b.n
  end)
  -- every move a list names must have a row (a missing one would show as a number)
  for _, m in ipairs(mons) do
    for _, field in ipairs({ "lv", "lv0" }) do
      for _, row in ipairs(m[field] or {}) do assert(moves[row[2]], m.n .. ": no move " .. row[2]) end
    end
    for _, field in ipairs({ "tm", "tf", "te", "egg", "egg0" }) do
      for _, mv in ipairs(m[field] or {}) do assert(moves[mv], m.n .. ": no move " .. mv) end
    end
  end
  local seenKey = {}
  for _, m in ipairs(mons) do
    assert(not seenKey[m.k], "two Pokemon share the link " .. m.k)
    seenKey[m.k] = true
  end

  -- compact JSON
  local function enc(v)
    local t = type(v)
    if t == "string" then
      return '"' .. v:gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return " " end
        return string.format("\\u%04x", c:byte())
      end) .. '"'
    elseif t == "number" then return tostring(v)
    elseif t == "boolean" then return v and "true" or "false"
    elseif t == "nil" then return "null"
    end
    if v[1] ~= nil or next(v) == nil then
      local parts = {}
      for i = 1, #v do parts[i] = enc(v[i]) end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = enc(tostring(k)) .. ":" .. enc(v[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  local moveRows = {}
  for num, row in pairs(moves) do moveRows[tostring(num)] = row end
  local machineRows = {}
  for num, label in pairs(machineOf) do machineRows[tostring(num)] = label end
  local monLines = {}
  for i, m in ipairs(mons) do monLines[i] = enc(m) end
  os.execute("mkdir docs\\pokedex 2> nul")
  local f = assert(io.open("docs/pokedex/learnsets.js", "wb"))
  f:write("// Generated by tools/build_docs.lua from the mod's data. Do not edit by hand.\n")
  f:write("window.LEARNSETS = {\n")
  f:write('"moves":' .. enc(moveRows) .. ",\n")
  f:write('"machines":' .. enc(machineRows) .. ",\n")
  f:write('"tutors":' .. enc(tutorWhere) .. ",\n")
  f:write('"mons":[\n' .. table.concat(monLines, ",\n") .. "\n]};\n")
  f:close()
  learnsetCount = #mons
end

-- the evolutions (docs/pokedex/evolutions.js)
assert(loadfile("tools/build_evolutions.lua"))(cart)

-- ---- the online Pokedex's forms (docs/pokedex/forms.js): for every form, what kind it is, how
-- it is reached and what turns it back (data/form_changes.lua, data/species/forms.lua and
-- WoobleSpawns' own list of wild forms), the items those name with their price and stores, a few
-- words per species condensed from docs/Evolution-Guide.md, two in-game screenshots, and the
-- picture of each form (tools/pokedex_art.lua: PokeAPI's open-source sprites, linked by the page).
-- docs/pokedex/index.html joins this to learnsets.js and evolutions.js by each Pokemon's key.
local formsCount
do
  local function encJson(v)
    local t = type(v)
    if t == "string" then
      return '"' .. v:gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return " " end
        return string.format("\\u%04x", c:byte())
      end) .. '"'
    elseif t == "number" then return tostring(v)
    elseif t == "boolean" then return v and "true" or "false"
    elseif t == "nil" then return "null"
    end
    if v[1] ~= nil or next(v) == nil then
      local parts = {}
      for i = 1, #v do parts[i] = encJson(v[i]) end
      return "[" .. table.concat(parts, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = encJson(tostring(k)) .. ":" .. encJson(v[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  local FC = load("data/form_changes.lua")
  local held = load("data/held_items.lua")
  local art = load("tools/pokedex_art.lua")
  local function keyOf(id) return (id:lower():gsub("_", "-")) end

  -- move names by National number (1-354 are the cart's own numbers)
  local nationalMove = {}
  for num = 1, 354 do if moveNames[num] then nationalMove[num] = title(moveNames[num]) end end
  for _, m in ipairs(newMoves) do
    if m.api then nationalMove[m.api] = nationalMove[m.api] or m.full or title(m.name) end
  end
  local function moveName(n) return assert(nationalMove[n], "no name for National move " .. tostring(n)) end

  -- items: slug -> { n = name, p = price, u = what it does, s = stores by group of games }
  local ITEM_NAME = { ["n-solarizer"] = "N-Solarizer", ["n-lunarizer"] = "N-Lunarizer", ["dna-splicers"] = "DNA Splicers",
    ["ashs-cap"] = "Ash's Cap", ["kings-rock"] = "King's Rock", ["up-grade"] = "Up-Grade" }
  local function iname(slug) return ITEM_NAME[slug] or itemText(slug) end
  local itemRows = {}
  local function addItem(slug, price, use)
    if itemRows[slug] then return end
    local s = soldAt(slug)
    itemRows[slug] = { n = iname(slug), p = price, u = use, s = { frlg = s.frlg, rse = s.rse, rby = s.rby, gsc = s.gsc } }
  end
  for _, it in ipairs(items) do addItem(it.slug, it.price) end
  for _, it in ipairs(FC.items) do addItem(it.slug, it.price, FORM_USE[it.slug]) end
  local heldBySlug = {}
  for _, h in ipairs(held) do heldBySlug[h.slug] = h end
  local function heldItem(slug)
    local h = heldBySlug[slug]
    addItem(slug, h and h.price or nil)
    return slug
  end

  -- the forms WoobleSpawns puts in the wild on FireRed to Emerald (its src/species_pool.lua lists
  -- REGIONAL and LOOKS; read from the checkout beside this one, else the copy below)
  local wild = {}
  do
    local f = io.open("../g1r_modern_spawns/src/species_pool.lua", "rb")
    local src = f and f:read("*a")
    if f then f:close() end
    local found = 0
    if src then
      for _, name in ipairs({ "REGIONAL", "LOOKS" }) do
        local body = src:match("local " .. name .. " = set%(%{(.-)%}%)")
        for id in (body or ""):gmatch('"([%u%d_]+)"') do wild[id] = true; found = found + 1 end
      end
    end
    assert(found > 50, "WoobleSpawns' wild form list (../g1r_modern_spawns/src/species_pool.lua) was not found")
  end

  local SEASON = { summer = "summer (February, June and October)", autumn = "autumn (March, July and November)",
    winter = "winter (April, August and December)" }
  -- battle forms: when the change happens and when it ends (docs/Evolution-Guide.md, "Forms that
  -- only happen in battle")
  local BATTLE = {
    AEGISLASH_BLADE = { "In battle, when it uses an attacking move (Stance Change)", "when it uses King's Shield, or switches out" },
    WISHIWASHI_SCHOOL = { "In battle, at level 20 or more while above a quarter of its HP (Schooling)", "at a quarter of its HP or less, or when it switches out" },
    MINIOR_RED = { "In battle, at half its HP or less: its shell breaks (Shields Down)", "above half its HP, or when it switches out" },
    DARMANITAN_ZEN = { "In battle, at half its HP or less at the end of a turn, with its hidden ability Zen Mode (an Ability Patch gives it)", "above half its HP, or when it switches out" },
    DARMANITAN_GALAR_ZEN = { "In battle, at half its HP or less at the end of a turn, with its hidden ability Zen Mode (an Ability Patch gives it)", "above half its HP, or when it switches out" },
    MORPEKO_HANGRY = { "In battle, every other turn (Hunger Switch)", "the next turn, or when it switches out" },
    CRAMORANT_GULPING = { "In battle, when it uses Surf or Dive (Gulp Missile)", "when it is hit and spits its catch out" },
    CRAMORANT_GORGING = { "In battle, when it uses Surf or Dive (Gulp Missile)", "when it is hit and spits its catch out" },
    CHERRIM_SUNSHINE = { "In battle, while the sun is out (Flower Gift)", "when the sun ends, or it switches out" },
    MELOETTA_PIROUETTE = { "In battle, when it uses Relic Song", "Relic Song again, or when it switches out" },
    PALAFIN_HERO = { "In battle, when it comes back in after switching out (Zero to Hero)", "when the battle ends" },
    EISCUE_NOICE = { "In battle, when a physical move hits it (Ice Face)", "hail restores it (FireRed to Emerald), or the battle ends" },
    MIMIKYU_BUSTED = { "In battle, when a move hits its disguise (Disguise)", "when the battle ends" },
    ZYGARDE_COMPLETE = { "In battle, at half its HP or less at the end of a turn (Power Construct), with Complete Forme's much higher HP on FireRed to Emerald", "when the battle ends" },
    GRENINJA_ASH = { "In battle: a Greninja given Ash's Cap (Battle Bond) that knocks a foe out while the battle goes on (never against a wild Pokémon). Its Water Shuriken then has 20 power and hits three times", "when the battle ends" },
    TERAPAGOS_TERASTAL = { "In battle, as soon as it comes in (Tera Shift), in a burst of crystal; its HP rises too and its ability becomes Tera Shell", "when the battle ends" },
  }
  local function list(words, last)
    if #words <= 1 then return words[1] or "" end
    return table.concat(words, ", ", 1, #words - 1) .. " " .. (last or "and") .. " " .. words[#words]
  end
  local function aOr(slugs)
    local names = {}
    for i, s in ipairs(slugs) do
      local n = iname(heldItem(s))
      names[i] = (n:match("^[AEIOUaeiou]") and "an " or "a ") .. n
    end
    return list(names, "or")
  end

  -- one rule's words: how (list), back (list), item slugs (list), flavour (string)
  local function ruleText(r, baseName)
    local c, how, back, its = r.change or {}, {}, {}, {}
    if c.item then
      its[#its + 1] = c.item
      local s = "Use the " .. iname(c.item) .. " on " .. baseName .. " from the Bag"
      if c.fuse then s = s .. " while " .. title(c.fuse) .. " is in your party: " .. title(c.fuse) .. " joins it and leaves the party" end
      if c.cycle then s = s .. ", and pick this look from its list" end
      if c.any then s = s .. ", from any other style" end
      local no = {}
      if c.unless and c.unless.night then no[#no + 1] = "at night" end
      if c.unless and c.unless.status == "FRZ" then no[#no + 1] = "while it is frozen" end
      if #no > 0 then s = s .. ", but not " .. list(no, "or") end
      how[#how + 1] = s .. (c.keep and " (the item is kept)" or " (the item is used up)")
      if c.toggle then back[#back + 1] = "the " .. iname(c.item) .. " again" end
      if c.fuse then back[#back + 1] = "the " .. iname(c.item) .. " again splits them (it needs a free party slot)" end
      if c.cycle then back[#back + 1] = "the " .. iname(c.item) .. ": pick " .. baseName .. "'s own look" end
    end
    if c.held then
      local slugs = type(c.held) == "string" and { c.held } or c.held
      for _, s in ipairs(slugs) do its[#its + 1] = s end
      how[#how + 1] = (r.scope == "battle" and "In battle, while it holds " or "While it holds ") .. aOr(slugs)
      if r.scope ~= "battle" then back[#back + 1] = "take the item away" end
    end
    if c.knows then how[#how + 1] = "While it knows " .. moveName(c.knows) end
    if c.knows then back[#back + 1] = "when it forgets " .. moveName(c.knows) end
    if c.season then
      how[#how + 1] = "In " .. SEASON[c.season] .. ", by your device's date"
      back[#back + 1] = "when the season turns"
    end
    if c.terrain == "sandy" then how[#how + 1] = "After a battle on sand or in a cave (Red to Crystal: a battle in a cave)" end
    if c.terrain == "trash" then how[#how + 1] = "After a battle in a building" end
    if c.terrain then back[#back + 1] = "a battle on grass gives it the Plant Cloak again" end
    local b = BATTLE[r.form]
    if b then how[#how + 1] = b[1]; back[#back + 1] = b[2] end
    local rv = r.revert or {}
    if rv.night then back[#back + 1] = "at night (8 pm to 4 am)" end
    if rv.status == "FRZ" then back[#back + 1] = "when it is frozen, in battle too" end
    if rv.days then back[#back + 1] = rv.days .. " days later" end
    if rv.pc then back[#back + 1] = "when it is put in the PC" end
    if rv.daycare then back[#back + 1] = "when it is left at the Day Care" end
    if r.learn then how[#how + 1] = "It learns " .. moveName(r.learn) .. " if a move slot is free, and forgets it on changing back" end
    for _, sw in ipairs(r.swap or {}) do
      how[#how + 1] = moveName(sw[1]) .. " becomes " .. moveName(sw[2]) .. (r.scope == "battle" and " in battle" or ", and back")
    end
    if r.form == "ZACIAN_CROWNED" or r.form == "ZAMAZENTA_CROWNED" then back[#back + 1] = "when the battle ends" end
    local pg = r.page or {}
    local flavour = table.concat((function()
      local t = {}
      for _, w in ipairs({ r.label, pg.tagline, r.note, pg.copy }) do if w and w ~= "" then t[#t + 1] = w end end
      return t
    end)(), " · ")
    return how, back, its, flavour ~= "" and flavour or nil
  end

  local nameOf = {}
  for _, r in ipairs(species) do nameOf[r.id] = title(r.name) end
  for _, f in ipairs(forms) do nameOf[f.id] = formName(f) end
  local function baseNameOf(id)
    if nameOf[id] then return nameOf[id] end
    return title((id:gsub("_", " ")))
  end

  local REGION = { ALOLA = "Alola", GALAR = "Galar", HISUI = "Hisui", PALDEA = "Paldea" }
  local rows = {}
  for _, r in ipairs(FC.rules) do
    if r.form ~= r.base then
      local how, back, its, flavour = ruleText(r, baseNameOf(r.base))
      local battle = r.scope ~= "kept"
      rows[keyOf(r.form)] = { kind = battle and "Battle form" or "Form change", how = how, back = back, items = its,
        tag = flavour, battle = battle or nil }
    end
  end
  -- the way back to a base by an item of its own (Oricorio's Red Nectar)
  local bases = {}
  for _, r in ipairs(FC.rules) do
    if r.form == r.base and r.change and r.change.item then
      bases[keyOf(r.base)] = { how = { "Use the " .. iname(r.change.item) .. " on " .. baseNameOf(r.base) .. " in any other style (the item is used up)" },
        items = { r.change.item } }
    end
  end
  for _, f in ipairs(forms) do
    local k = keyOf(f.id)
    local row = rows[k]
    if not row then
      local region
      for tag, label in pairs(REGION) do if f.id:find("_" .. tag, 1, true) then region = label end end
      row = { kind = region and "Regional form" or (f.battleOnly and "Battle form" or "Alternate form"), how = {}, items = {},
        region = region, battle = f.battleOnly or nil }
      rows[k] = row
    end
    if wild[f.id] then row.wild = true end
    row.art = art[k]
    if #row.items == 0 then row.items = nil end
    if row.back and #row.back == 0 then row.back = nil end
  end
  for k, row in pairs(rows) do assert(row.art or not row.kind, "no picture for " .. k) end
  for _, row in pairs(rows) do for _, s in ipairs(row.items or {}) do assert(itemRows[s], "no item row for " .. s) end end

  -- a few words per species, condensed from docs/Evolution-Guide.md
  local NOTES = {
    shaymin = "Night is 8 pm to 4 am by the clock the game reads (Gold, Silver and Crystal: their own night). Once your Pokédex has seen Sky Forme, the FORMS page counts it as caught.",
    rotom = "Each appliance has its move: Overheat, Hydro Pump, Blizzard, Air Slash, Leaf Storm. Rotom learns it on entering the appliance if a move slot is free, and forgets it on leaving; with no move left it learns Thunder Shock. With four moves already, the game asks which to forget (on FireRed to Emerald, ask the Move Reminder).",
    furfrou = "The Grooming Clippers are WoobleDex's own item: in the newer games a stylist trims Furfrou. The summary shows how many days the trim has left.",
    hoopa = "Using the Prison Bottle on Hoopa Unbound tells you how many days it has left.",
    kyurem = "A fusion needs another Pokémon that can battle left in your party. A fused Pokémon cannot be released; on FireRed to Emerald it cannot be traded either, and on Red to Crystal its partner comes back if you trade it away. With both partners in the party, Kyurem fuses with Reshiram.",
    necrozma = "A fusion needs another Pokémon that can battle left in your party. A fused Pokémon cannot be released or traded (on Red to Crystal its partner comes back if you trade it away).",
    calyrex = "A fusion needs another Pokémon that can battle left in your party. With both steeds in the party, Calyrex joins Glastrier.",
    zacian = "Crowned Sword only lasts the battle, and only while it holds the Rusted Sword.",
    zamazenta = "Crowned Shield only lasts the battle, and only while it holds the Rusted Shield.",
    greninja = "Ash's Cap (EVO EXPRESS, FORMS tab) makes Battle Bond that Greninja's hidden ability for good, in place of Protean. An Ability Patch switches it back, and to Battle Bond again. Ash's Cap is WoobleDex's own item.",
    darmanitan = "Zen Mode is Darmanitan's hidden ability: an Ability Patch gives it.",
    arceus = "Its Judgment takes the Plate's type.",
    silvally = "Multi-Attack takes the Memory's type on FireRed to Emerald.",
    genesect = "Techno Blast takes the Drive's type on FireRed to Emerald.",
    keldeo = "Resolute Form while it knows Secret Sword; back to its Ordinary Form when it forgets it.",
    deerling = "One season a month by your device's date: January, May and September are spring (the usual look). A Deerling evolves into the Sawsbuck of its season.",
    sawsbuck = "One season a month by your device's date: January, May and September are spring (the usual look).",
    burmy = "Its cloak is the ground of the last battle it took part in. A Burmy that stayed in the party keeps its cloak. A female evolves into the Wormadam of her cloak.",
    oricorio = "Each Nectar is used up. Baile Style (the Red Nectar) is Oricorio's usual look.",
    zygarde = "The Zygarde Cube switches between 50% and 10% Forme. Complete Forme only happens in battle.",
  }
  local SHOTS = {
    rotom = { src = "../images/forms/rotom-catalog.png", cap = "The Rotom Catalog: pick an appliance, see its type and move, and order it." },
    furfrou = { src = "../images/forms/lafurfrou.png", cap = "LaFurfrou magazine: the Grooming Clippers open the trims to pick from." },
  }

  local formsOut = {}
  for k, row in pairs(rows) do
    formsOut[k] = { k = row.kind, h = row.how, b = row.back, i = row.items, t = row.tag, w = row.wild or nil,
      r = row.region, x = row.battle and 1 or nil, a = row.art }
  end
  local f = assert(io.open("docs/pokedex/forms.js", "wb"))
  f:write("// Generated by tools/build_docs.lua from the mod's data. Do not edit by hand.\n")
  f:write("window.DEXFORMS = {\n")
  local function line(name, v, last) f:write('"' .. name .. '":' .. encJson(v) .. (last and "\n" or ",\n")) end
  line("forms", formsOut)
  line("bases", bases)
  line("items", itemRows)
  line("notes", NOTES)
  line("shots", SHOTS, true)
  f:write("};\n")
  f:close()
  formsCount = 0
  for _ in pairs(formsOut) do formsCount = formsCount + 1 end
end

print(string.format("docs: %d items, %d TMs, %d moves, %d abilities, %d species, %d forms (%d on the Pokedex)", #items,
  #tms, #newMoves, #(realAbilities.defs or {}), #species, #forms, formsCount or 0))
