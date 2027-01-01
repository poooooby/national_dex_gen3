-- Builds docs/pokedex/evolutions.js, the evolutions of the online Pokedex (docs/pokedex/index.html,
-- on GitHub Pages): every Pokemon #1-1025 and every form, and every evolution step in words, for
-- the three groups of games, which evolve differently:
--   g3   FireRed, LeafGreen, Ruby, Sapphire, Emerald: the cart's own table (#1-386), this mod's
--        species and forms (data/species), the cart species' newer evolutions (crossgen.lua),
--        with Gen 3's stand-in moves
--   rby  Red, Blue, Yellow: the cart's own (#1-151), the rest from data/gen12 as
--        src/gen12/evolutions.lua converts it (held items also used like a stone, trade items used)
--   gsc  Gold, Silver, Crystal: the cart's own (#1-251), the rest from data/gen12
-- Run from the mod root (tools/build_docs.lua runs it too):
--   luajit tools/build_evolutions.lua [<cart>/data/generated/gba/pokemon]

local cart = (...) or (arg and arg[1]) or "../../gen1recomp/firered/data/generated/gba/pokemon"

local function load(path)
  local f = assert(loadfile(path), path)
  return f()
end

local function title(s)
  s = tostring(s):lower():gsub("\226\128\153", "'")
  s = s:gsub("\195\137", "\195\169")
  return (s:gsub("(%a)([%w'\128-\255]*)", function(a, b) return a:upper() .. b end))
end

-- ---- names

local speciesNames = load(cart .. "/names.lua")
local national = load(cart .. "/national.lua")
local moveNames = load(cart .. "/move_names.lua")
local cartEvos = load(cart .. "/evolutions.lua")
local cartItems = load((cart:gsub("/pokemon$", "")) .. "/items/pack.lua")

local newMoves = load("data/moves.lua")
local gen3Move, byApi = {}, {}
-- the carts squeeze some names to fit; the page spells them as today's games do
local SPELLED = {
  ANCIENTPOWER = "Ancient Power", DRAGONBREATH = "Dragon Breath", DYNAMICPUNCH = "Dynamic Punch",
  EXTREMESPEED = "Extreme Speed", FEATHERDANCE = "Feather Dance", GRASSWHISTLE = "Grass Whistle",
  POISONPOWDER = "Poison Powder", SOLARBEAM = "Solar Beam", THUNDERSHOCK = "Thunder Shock",
  THUNDERPUNCH = "Thunder Punch", DOUBLESLAP = "Double Slap", SELFDESTRUCT = "Self-Destruct",
  SMOKESCREEN = "Smokescreen", SOFTBOILED = "Soft-Boiled", SONICBOOM = "Sonic Boom",
  BUBBLEBEAM = "Bubble Beam", ["HI JUMP KICK"] = "High Jump Kick", ["FAINT ATTACK"] = "Feint Attack",
  ["SAND-ATTACK"] = "Sand Attack", VICEGRIP = "Vise Grip",
}
local function moveTitle(name) return SPELLED[name] or title(name) end
for num, name in pairs(moveNames) do gen3Move[num] = moveTitle(name) end
for _, m in ipairs(newMoves) do
  gen3Move[m.index] = m.full or title(m.name)
  if m.api then byApi[m.api] = m.full or title(m.name) end
end
local gen12Moves = {}
for _, m in ipairs(load("data/gen12/moves.lua")) do if m.n then gen12Moves[m.n] = moveTitle(m.name) end end
-- a National move number (Gen 1/2's `knows` / `uses`): the cart's 1-354 are National numbers too
local function nationalMove(n) return byApi[n] or (n <= 354 and gen3Move[n]) or gen12Moves[n] or ("move " .. n) end

-- item slugs -> names; the in-game names are cut to 12-14 letters, so these come from the slug
local ITEM_NAMES = {
  ["kings-rock"] = "King's Rock", ["up-grade"] = "Up-Grade", ["leaders-crest"] = "Leader's Crest",
  ["scroll-of-darkness"] = "Scroll of Darkness", ["scroll-of-waters"] = "Scroll of Waters",
  ["thunderstone"] = "Thunder Stone",
}
local function itemName(slug) return ITEM_NAMES[slug] or title((slug:gsub("-", " "))) end
-- the cart's item numbers (its own evolution table) -> slugs
local cartItemSlug = {}
for num, it in pairs(cartItems.items or cartItems) do
  if type(it) == "table" and it.name then
    cartItemSlug[num] = it.name:lower():gsub("'", ""):gsub("%s+", "-")
  end
end

-- the same link keys as the learnsets page (tools/build_docs.lua)
local function key(name)
  local s = name:lower():gsub("\226\153\128", "-f"):gsub("\226\153\130", "-m"):gsub("\195\169", "e")
  s = s:gsub("[%.'’:]", ""):gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  return s
end
local function formName(r)
  local label = tostring(r.form):gsub("_", " ")
  return string.format("%s (%s)", title(r.name or r.baseSpecies:gsub("_", " ")), title(label))
end

-- ---- the Pokemon

local index = load("data/species/index.lua")
local species = {}
for _, shard in ipairs(index.shards) do
  for _, r in ipairs(load("data/species/" .. shard)) do species[#species + 1] = r end
end
local forms = load("data/species/forms.lua")

local mons, byDex, byForm, nameOfId = {}, {}, {}, {}
local internalOf = {}
for internal, dex in pairs(national.toNational) do
  if dex >= 1 and dex <= 386 and (not internalOf[dex] or internal < internalOf[dex]) then internalOf[dex] = internal end
end
for dex = 1, 386 do
  local sp = internalOf[dex]
  if sp then
    local name = title(speciesNames[sp])
    mons[#mons + 1] = { k = key(name), n = name, d = dex }
  end
end
for _, r in ipairs(species) do
  local name = title(r.name)
  mons[#mons + 1] = { k = key(name), n = name, d = r.dex }
  if r.id then nameOfId[r.id] = name end
end
for _, r in ipairs(forms) do
  mons[#mons + 1] = { k = key((r.id:gsub("_", "-"))), n = formName(r), d = r.baseDex, f = true, id = r.id }
end
table.sort(mons, function(a, b)
  if a.d ~= b.d then return a.d < b.d end
  if (a.f or false) ~= (b.f or false) then return not a.f end
  return a.n < b.n
end)
local seenKey = {}
for i, m in ipairs(mons) do
  assert(not seenKey[m.k], "two Pokemon share the link " .. m.k)
  seenKey[m.k] = true
  m.i = i - 1
  if m.f then byForm[m.id] = m else byDex[m.d] = byDex[m.d] or m end
  if not m.f then nameOfId[(m.n:upper():gsub("[^%w]", "_"))] = nameOfId[(m.n:upper():gsub("[^%w]", "_"))] or m.n end
end
local function speciesName(id) return nameOfId[id] or title((tostring(id):gsub("_", " "))) end

-- ---- describing a step
--
-- A step: { method = "EVO_*", level, item (slug), gender, comparison, when, special } (the data's
-- own shape; the cart's rows are turned into it). `grp` is g3, rby or gsc.

local TYPE_NAMES = { DARK = "Dark", FAIRY = "Fairy" }
local function article(word) return (word:match("^[AEIOUaeiou]") and "an " or "a ") .. word end
local function list(names, word)
  if #names <= 1 then return names[1] or "" end
  return table.concat(names, ", ", 1, #names - 1) .. " " .. word .. " " .. names[#names]
end
local function holdText(hold)
  local slugs = type(hold) == "table" and hold or { hold }
  local names = {}
  for i, s in ipairs(slugs) do names[i] = itemName(s) end
  local sweets = #names > 2
  for _, n in ipairs(names) do if not n:match(" Sweet$") then sweets = false end end
  if sweets then
    local kinds = {}
    for i, n in ipairs(names) do kinds[i] = (n:gsub(" Sweet$", "")) end
    return article(list(kinds, "or") .. " Sweet"), "one"
  end
  return list((function() local t = {} for i, n in ipairs(names) do t[i] = article(n) end return t end)(), "or"),
    article(names[1])
end
local TERRAIN = {
  plant = "after a battle on grass or water",
  sandy = "after a battle on sand, a mountain or in a cave",
  trash = "after a battle in a building",
}
local STAT = { ATK_GT_DEF = "Attack higher than Defense", ATK_LT_DEF = "Attack lower than Defense",
               ATK_EQ_DEF = "Attack equal to Defense" }

local function describe(s, grp, otherwise)
  local w = s.when or {}
  local gen12 = grp ~= "g3"
  if s.special == "shedinja" then
    return gen12 and "Joins your party when Nincada evolves into Ninjask, if the party has a free slot "
      .. "and the Bag a Poké Ball (a plain one, used up)"
      or "Joins your party when Nincada evolves into Ninjask, if the party has a free slot"
  elseif s.special == "beauty" then
    return "Level up with high Beauty (170 or more)"
  end
  local m, conds = s.method, {}
  local base
  local hasWhen = next(w) ~= nil
  if m == "EVO_LEVEL" then
    local lv = s.level or 1
    if w.recoil and gen12 then lv = math.max(lv, 36) end
    local real = {}
    for k in pairs(w) do
      -- a condition that can wait past the level (the personality and gender never change)
      if k ~= "priority" and k ~= "pick" and k ~= "gender"
          and not (gen12 and (k == "weather" or k == "recoil" or k == "terrain")) then
        real[#real + 1] = k
      end
    end
    if lv > 1 and #real > 0 then base = "Level up at level " .. lv .. " or higher"
    elseif lv > 1 then base = "Level " .. lv
    else base = "Level up" end
  elseif m == "EVO_STAT" then
    base = "Level " .. (s.level or 1) .. ", with " .. (STAT[s.comparison] or s.comparison)
  elseif m == "EVO_FRIENDSHIP" or m == "EVO_FRIENDSHIP_DAY" or m == "EVO_FRIENDSHIP_NIGHT" then
    base = "Level up with high friendship"
    if m == "EVO_FRIENDSHIP_DAY" then conds[#conds + 1] = "by day" end
    if m == "EVO_FRIENDSHIP_NIGHT" then conds[#conds + 1] = "at night" end
  elseif m == "EVO_ITEM" then
    base = "Use " .. article(itemName(s.item)) .. " on it"
  elseif m == "EVO_TRADE" then
    base = "Trade it (or use a Linking Cord)"
  elseif m == "EVO_TRADE_ITEM" then
    local it = article(itemName(s.item))
    if grp == "rby" then base = "Use " .. it .. " on it"
    else base = "Trade it holding " .. it .. " (or use a Linking Cord while it holds it)" end
  else
    base = m
  end

  if w.hold then
    local full, one = holdText(w.hold)
    if grp == "rby" then conds[#conds + 1] = "holding " .. full .. " (or use " .. one .. " on it)"
    else conds[#conds + 1] = "holding " .. full end
  end
  if w.knows then
    local names = {}
    for i, n in ipairs(w.knows) do names[i] = gen12 and nationalMove(n) or (gen3Move[n] or ("move " .. n)) end
    conds[#conds + 1] = "knowing " .. list(names, "or")
  end
  if w.party then
    if w.party.species then conds[#conds + 1] = "with " .. article(speciesName(w.party.species)) .. " in the party" end
    if w.party.type then conds[#conds + 1] = "with " .. article((TYPE_NAMES[w.party.type] or title(w.party.type)) .. "-type")
      .. " Pokémon in the party" end
  end
  if w.weather == "rain" and not gen12 then conds[#conds + 1] = "while it's raining" end
  if w.uses then
    local mv = type(w.uses.move) == "table" and w.uses.move or { w.uses.move }
    local names = {}
    for i, n in ipairs(mv) do names[i] = gen12 and nationalMove(n) or (gen3Move[n] or ("move " .. n)) end
    conds[#conds + 1] = "after using " .. list(names, "or") .. " " .. w.uses.count .. " times in battle"
  end
  if w.steps then conds[#conds + 1] = "after walking " .. w.steps .. " steps first in the party" end
  if w.coins then conds[#conds + 1] = "with " .. w.coins .. " coins in the Coin Case (spent)" end
  if w.time == "night" then conds[#conds + 1] = "at night"
  elseif w.time == "day" then conds[#conds + 1] = "by day"
  elseif w.time == "dusk" then conds[#conds + 1] = "at dusk (7 to 8 pm)" end
  if w.friendship and not base:find("friendship") then conds[#conds + 1] = "with high friendship" end
  if w.crits then conds[#conds + 1] = "after landing " .. w.crits .. " critical hits in one battle" end
  if w.hpLost then conds[#conds + 1] = "while down " .. w.hpLost .. " HP or more" end
  if w.recoil and not gen12 then conds[#conds + 1] = "after taking " .. w.recoil .. " recoil damage in all" end
  if w.terrain and not gen12 then conds[#conds + 1] = TERRAIN[w.terrain] end
  if w.pick then conds[#conds + 1] = "decided by the Pokémon itself (1 in " .. w.pick[2] .. ")" end

  local text = base
  if #conds > 0 then text = text .. ", " .. table.concat(conds, ", ") end
  local gender = s.gender or w.gender
  if gender then text = text .. (gender == "F" and " (female only)" or " (male only)") end
  if otherwise and not hasWhen then text = text .. " (when none of the others applies)" end
  return text
end

-- ---- the steps of each group of games

local CART_METHOD = {
  [1] = "EVO_FRIENDSHIP", [2] = "EVO_FRIENDSHIP_DAY", [3] = "EVO_FRIENDSHIP_NIGHT", [4] = "EVO_LEVEL",
  [5] = "EVO_TRADE", [6] = "EVO_TRADE_ITEM", [7] = "EVO_ITEM", [8] = "EVO_STAT", [9] = "EVO_STAT",
  [10] = "EVO_STAT", [11] = "EVO_LEVEL", [12] = "EVO_LEVEL", [13] = "EVO_LEVEL", [14] = "SHEDINJA",
  [15] = "BEAUTY",
}
local CART_STAT = { [8] = "ATK_GT_DEF", [9] = "ATK_EQ_DEF", [10] = "ATK_LT_DEF" }
-- the cart's own rows as { source dex, step }; `maxDex` the last species of that cart
local function cartSteps(maxDex)
  local out = {}
  for internal, rows in pairs(cartEvos) do
    local src = national.toNational[internal]
    if src and src <= maxDex then
      for _, row in ipairs(rows) do
        local dst = national.toNational[row.target]
        local method = CART_METHOD[row.method]
        assert(method, "cart evolution method " .. tostring(row.method))
        if dst and dst <= maxDex then
          local s = { method = method, target = dst }
          if method == "EVO_LEVEL" or method == "EVO_STAT" then s.level = row.param end
          if method == "EVO_STAT" then s.comparison = CART_STAT[row.method] end
          if row.method == 11 or row.method == 12 then s.when = { pick = { 0, 2 } } end
          if method == "EVO_ITEM" or method == "EVO_TRADE_ITEM" then
            s.item = assert(cartItemSlug[row.param], "cart item " .. row.param)
          end
          if method == "SHEDINJA" then s.special = "shedinja"; s.method = "EVO_LEVEL" end
          if method == "BEAUTY" then s.special = "beauty"; s.method = "EVO_LEVEL" end
          out[#out + 1] = { src, s }
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if a[1] ~= b[1] then return a[1] < b[1] end
    return (a[2].target or 0) < (b[2].target or 0)
  end)
  return out
end

local function shardsOf(dir)
  local idx = load(dir .. "/index.lua")
  local out = {}
  for _, shard in ipairs(idx.shards) do
    for _, r in ipairs(load(dir .. "/" .. shard)) do out[#out + 1] = r end
  end
  table.sort(out, function(a, b) return a.dex < b.dex end)
  return out
end

local function targetOf(s)
  if s.targetForm then return assert(byForm[s.targetForm], "no form " .. s.targetForm) end
  return assert(byDex[s.target], "no Pokemon #" .. tostring(s.target))
end

local groups = {}
local function build(grp, sources)
  -- sources: list of { from (mon), step }; steps from the same Pokemon side by side, so a plain
  -- row beside conditional ones (Midday Lycanroc) reads "when none of the others applies"
  local bySource, order = {}, {}
  for _, e in ipairs(sources) do
    local from = e[1]
    if not bySource[from] then bySource[from] = {}; order[#order + 1] = from end
    table.insert(bySource[from], e[2])
  end
  local rows = {}
  for _, from in ipairs(order) do
    local steps = bySource[from]
    local conditional = false
    for _, s in ipairs(steps) do if s.when and next(s.when) and s.method == "EVO_LEVEL" then conditional = true end end
    local seen = {}
    for _, s in ipairs(steps) do
      local to = targetOf(s)
      local otherwise = conditional and s.method == "EVO_LEVEL" and not (s.when and next(s.when)) and not s.special
      local text = describe(s, grp, otherwise)
      local id = to.i .. "|" .. text
      if not seen[id] then
        seen[id] = true
        rows[#rows + 1] = { from.i, to.i, text }
      end
    end
  end
  groups[grp] = rows
end

-- FireRed to Emerald
do
  local src = {}
  for _, e in ipairs(cartSteps(386)) do src[#src + 1] = { byDex[e[1]], e[2] } end
  for _, r in ipairs(species) do
    for _, s in ipairs(r.evolutions or {}) do src[#src + 1] = { byDex[r.dex], s } end
  end
  for _, r in ipairs(forms) do
    for _, s in ipairs(r.evolutions or {}) do src[#src + 1] = { byForm[r.id], s } end
  end
  for _, s in ipairs(load("data/species/crossgen.lua")) do src[#src + 1] = { byDex[s.source], s } end
  build("g3", src)
end

-- Red to Crystal (src/gen12/evolutions.lua's convert: a battle-ground step other than Plant
-- cannot happen there)
local gen12Species = shardsOf("data/gen12/species")
local gen12Forms = load("data/gen12/forms.lua")
local gen12Cross = load("data/gen12/crossgen.lua")
local function gen12Ok(s) return not (s.when and s.when.terrain and s.when.terrain ~= "plant") end
for grp, maxDex in pairs({ rby = 151, gsc = 251 }) do
  local src = {}
  for _, e in ipairs(cartSteps(maxDex)) do src[#src + 1] = { byDex[e[1]], e[2] } end
  for _, r in ipairs(gen12Species) do
    if r.dex > maxDex then
      for _, s in ipairs(r.evolutions or {}) do
        if gen12Ok(s) then src[#src + 1] = { byDex[r.dex], s } end
      end
    end
  end
  for _, r in ipairs(gen12Forms) do
    for _, s in ipairs(r.evolutions or {}) do
      if gen12Ok(s) then src[#src + 1] = { assert(byForm[r.id], "no form " .. r.id), s } end
    end
  end
  for _, s in ipairs(gen12Cross) do
    if s.source <= maxDex and (s.targetForm or (s.target and s.target > maxDex)) and gen12Ok(s) then
      src[#src + 1] = { byDex[s.source], s }
    end
  end
  -- Shedinja (src/gen12/shedinja.lua)
  src[#src + 1] = { byDex[290], { method = "EVO_LEVEL", target = 292, special = "shedinja" } }
  build(grp, src)
end

-- ---- write

local function enc(v)
  local t = type(v)
  if t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c)
      if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
      return string.format("\\u%04x", c:byte())
    end) .. '"'
  elseif t == "number" then return tostring(v)
  elseif t == "boolean" then return v and "true" or "false"
  end
  local parts = {}
  for i = 1, #v do parts[i] = enc(v[i]) end
  return "[" .. table.concat(parts, ",") .. "]"
end

local monLines = {}
for i, m in ipairs(mons) do
  monLines[i] = enc(m.f and { m.k, m.n, m.d, 1 } or { m.k, m.n, m.d })
end
local function stepLines(rows)
  local out = {}
  for i, r in ipairs(rows) do out[i] = enc(r) end
  return table.concat(out, ",\n")
end
os.execute("mkdir docs\\pokedex 2> nul")
local f = assert(io.open("docs/pokedex/evolutions.js", "wb"))
f:write("// Generated by tools/build_evolutions.lua from the mod's data. Do not edit by hand.\n")
f:write("window.EVOLUTIONS = {\n")
f:write('"mons":[\n' .. table.concat(monLines, ",\n") .. "\n],\n")
for _, grp in ipairs({ "g3", "rby", "gsc" }) do
  f:write('"' .. grp .. '":[\n' .. stepLines(groups[grp]) .. "\n]" .. (grp ~= "gsc" and "," or "") .. "\n")
end
f:write("};\n")
f:close()
print(string.format("evolutions page: %d Pokemon and forms; steps: FireRed to Emerald %d, Red to Yellow %d, "
  .. "Gold to Crystal %d", #mons, #groups.g3, #groups.rby, #groups.gsc))
