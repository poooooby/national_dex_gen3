-- Standalone: luajit mods/national_dex_gen3/tests/schema_patch_test.lua [game] (from the gen1recomp
-- root; default firered, any imported Gen 3 cart).
--
-- src/schema_patch.lua runs a copy of the engine's src/mods/Schemas.lua with two exact-text
-- changes so an alternate form (a record with baseSpecies) never writes its display name into
-- P._byName nor its base's number into toSpecies (MEOWTH_GALAR shows "MEOWTH", dex 52). It must
-- patch the real engine source, keep the cart's own species on their names and numbers, keep each
-- form reachable by its own id, and do NOTHING (and not raise) when the source is unreadable or
-- not the expected one. A second install is a no-op.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.modkit")

local GAME = arg[1] or "firered"
local here = (arg[0]:gsub("\\", "/"):match("^(.*)/") or ".")
local H = dofile(here .. "/_gen3.lua")
local SchemaPatch = assert(loadfile(here .. "/../src/schema_patch.lua"))()

local function slurp(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local PATH = "src/mods/Schemas.lua"
local real = slurp(PATH)
T.check(real ~= nil, "the engine's Schemas source is readable")
local ANCHOR_PKG = 'return package.loaded[path or ""]'
local ANCHOR_NAMES = 'if normalized then byName[normalized:gsub("[^%w]", "")] = num end'
local ANCHOR_NATIONAL = 'if toSpecies then toSpecies[national] = num end'
if real then
  T.check(real:find(ANCHOR_PKG, 1, true) ~= nil, "the engine has the package.loaded line the patch reroutes")
  T.check(real:find(ANCHOR_NAMES, 1, true) ~= nil, "the engine has the display-name line the patch replaces")
  T.check(real:find(ANCHOR_NATIONAL, 1, true) ~= nil, "the engine has the toSpecies line the patch replaces")
end

-- ---------------------------------------------------------------- end to end, real engine text

local data = H.gen3Data(GAME)
local Schemas = require("src.mods.Schemas")
local P = require("src.core.game3.pokemon")
local stockWrite = Schemas.REGISTRIES.pokemon.gen3Write
local stockMoves = Schemas.REGISTRIES.moves.gen3Write
local stockItems = Schemas.REGISTRIES.items.gen3Write
local cartMeowth = P._byName.MEOWTH
local cartVulpix = P._byName.VULPIX
local cartNinetales = P._byName.NINETALES
T.check(type(cartMeowth) == "number", GAME .. ": the cart has MEOWTH (" .. tostring(cartMeowth) .. ")")
T.check(type(cartVulpix) == "number", GAME .. ": the cart has VULPIX (" .. tostring(cartVulpix) .. ")")
local toSpecies = P._national and P._national.toSpecies
T.check(type(toSpecies) == "table", "the cart has a National number -> slot map")
local cartDex52 = toSpecies and toSpecies[52]
local cartDex37 = toSpecies and toSpecies[37]
local cartDex38 = toSpecies and toSpecies[38]

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "the mod loads clean (" .. tostring(run.errors[1]) .. ")")
T.eq(Schemas.__nationalDexForms, true, "the patch installed on the real engine text")
T.check(Schemas.REGISTRIES.pokemon.gen3Write ~= stockWrite, "the pokemon spec runs the patched write")
T.check(Schemas.REGISTRIES.moves.gen3Write ~= stockMoves, "the moves spec runs the patched write")
T.check(Schemas.REGISTRIES.items.gen3Write ~= stockItems, "the items spec runs the patched write")
local derived = Schemas.shapeFor("pokemon", Schemas.REGISTRIES.pokemon, 3)
T.check(derived == Schemas.REGISTRIES.pokemon or derived.write == Schemas.REGISTRIES.pokemon.gen3Write,
  "the loader's cached derived spec writes through the patched write too")

local FORMS = {
  { base = "MEOWTH", cart = cartMeowth, dex = 52, cartDex = cartDex52, forms = { "MEOWTH_ALOLA", "MEOWTH_GALAR" } },
  { base = "VULPIX", cart = cartVulpix, dex = 37, cartDex = cartDex37, forms = { "VULPIX_ALOLA" } },
  { base = "NINETALES", cart = cartNinetales, dex = 38, cartDex = cartDex38, forms = { "NINETALES_ALOLA" } },
}

local api = run.loader.exports.national_dex_gen3
local function formSlot(id)
  return (api and api.slotOf and api.slotOf(id)) or P._byName[id]
end

local function checkNames(when)
  for _, row in ipairs(FORMS) do
    T.eq(P._byName[row.base], row.cart, when .. ": _byName." .. row.base .. " is still the cart's slot")
    T.eq(P._national.toSpecies[row.dex], row.cartDex,
      when .. ": toSpecies[" .. row.dex .. "] is still the cart's " .. row.base)
    for _, id in ipairs(row.forms) do
      local slot = formSlot(id)
      T.check(type(slot) == "number" and slot >= 1090, when .. ": " .. id .. " has a form slot (" .. tostring(slot) .. ")")
      if type(slot) == "number" then
        T.check(slot ~= row.cart, when .. ": " .. id .. " is not the cart's " .. row.base)
        T.check(P._byName[row.base] ~= slot, when .. ": _byName." .. row.base .. " is not " .. id)
        T.check(P._national.toSpecies[row.dex] ~= slot, when .. ": toSpecies[" .. row.dex .. "] is not " .. id)
        T.eq(P._national.toNational[slot], row.dex, when .. ": toNational[" .. id .. "] is its base's number")
      end
    end
  end
end

-- registries are applied while mods load: the patch alone must already hold here, before the
-- mod's own game.ready fixups touch the name maps
checkNames("after load")
-- the form is still reachable by its own id in the live name map (the write's id key is
-- normalized the same way as the display name: punctuation stripped)
local galar = formSlot("MEOWTH_GALAR")
local idKeyed = false
for key, slot in pairs(P._byName) do
  if slot == galar and type(key) == "string" and key:upper():find("MEOWTH_?GALAR") then idKeyed = true end
end
T.check(idKeyed, "after load: MEOWTH_GALAR is in _byName under its own id")

run.loader.events:emit("game.ready", {})
checkNames("after game.ready")
-- the registry write keys a species by its id with punctuation stripped (MEOWTHGALAR); name
-- lookups normalize the same way
T.eq(P._byName.MEOWTHGALAR, galar, "after game.ready: _byName.MEOWTHGALAR is the Galarian form's slot")
T.eq(P.speciesFromName("MEOWTH_GALAR"), galar, "speciesFromName(MEOWTH_GALAR) is the Galarian form")
T.eq(P.speciesFromName("VULPIX_ALOLA"), formSlot("VULPIX_ALOLA"), "speciesFromName(VULPIX_ALOLA) is the Alolan form")
T.eq(P.speciesFromName("MEOWTH"), cartMeowth, "speciesFromName(MEOWTH) is the cart's Meowth")
T.eq(P.speciesFromName("VULPIX"), cartVulpix, "speciesFromName(VULPIX) is the cart's Vulpix")
if api and api.baseDexOf then
  T.eq(api.baseDexOf("MEOWTH_GALAR"), 52, "the API still counts MEOWTH_GALAR as #52")
end

-- a second install (another load, an editor pass) neither re-reads nor re-wraps
local patchedWrite = Schemas.REGISTRIES.pokemon.gen3Write
local patchedPreindex = Schemas.gen3View.preindex
local again = SchemaPatch.install({ require = require, generation = 3 })
T.eq(again, true, "installing again reports installed")
T.eq(Schemas.REGISTRIES.pokemon.gen3Write, patchedWrite, "and leaves the same write (no double wrap)")
T.eq(Schemas.gen3View.preindex, patchedPreindex, "and the same Gen 3 view")
run.release()

-- ---------------------------------------------------------------- unit: a stand-in Schemas

-- a stand-in engine module: the three writes are sentinels, shapeFor answers one cached derived
-- spec per registry (as the loader's), the Gen 3 view is a table of its own
local function fakeSchemas()
  local S = { REGISTRIES = {}, gen3View = { preindex = "stock" }, derived = {} }
  for _, name in ipairs({ "pokemon", "moves", "items" }) do
    local write = function() return "stock " .. name end
    S.REGISTRIES[name] = { gen3Write = write, stock = write }
    S.derived[name] = { write = write }
  end
  S.shapeFor = function(name) return S.derived[name] end
  return S
end

local function logger()
  local l = { warns = 0, infos = 0, last = nil }
  function l:warn(fmt, ...) self.warns = self.warns + 1; self.last = fmt:format(...) end
  function l:info() self.infos = self.infos + 1 end
  return l
end

-- source: the text CacheBlob.readFs answers (nil = unreadable); tests.fs_io (the headless
-- fallback reader) is refused so the stand-in reader is the only one
local function opts(S, source, log, extra)
  local reads = 0
  local o = {
    log = log, generation = 3,
    require = function(name)
      if name == "src.mods.Schemas" then
        if S == nil then error("module 'src.mods.Schemas' not found") end
        return S
      end
      if name == "src.import.CacheBlob" then
        return { readFs = function(path)
          reads = reads + 1
          T.eq(path, PATH, "the patch reads the engine's Schemas source")
          if type(source) == "function" then return source() end
          return source
        end }
      end
      if name == "tests.fs_io" then error("no fallback reader here") end
      return require(name)
    end,
  }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o, function() return reads end
end

local function stock(S, label)
  for _, name in ipairs({ "pokemon", "moves", "items" }) do
    T.eq(S.REGISTRIES[name].gen3Write, S.REGISTRIES[name].stock, label .. ": " .. name .. " keeps the stock write")
    T.eq(S.derived[name].write, S.REGISTRIES[name].stock, label .. ": " .. name .. "'s derived spec keeps the stock write")
  end
  T.eq(S.gen3View.preindex, "stock", label .. ": the Gen 3 view is untouched")
  T.eq(S.__nationalDexForms, nil, label .. ": not marked installed")
end

if real then
  -- the real text against the stand-in: every spec, every derived spec and the view are swapped
  local S, log = fakeSchemas(), logger()
  local o, reads = opts(S, real, log)
  T.eq(SchemaPatch.install(o), true, "stand-in: the real engine text installs")
  for _, name in ipairs({ "pokemon", "moves", "items" }) do
    local w = S.REGISTRIES[name].gen3Write
    T.check(type(w) == "function" and w ~= S.REGISTRIES[name].stock, "stand-in: " .. name .. " runs the patched write")
    T.eq(S.derived[name].write, w, "stand-in: " .. name .. "'s derived spec runs the same patched write")
  end
  T.check(type(S.gen3View.preindex) == "function", "stand-in: the Gen 3 view is the patched copy's")
  T.eq(S.__nationalDexForms, true, "stand-in: marked installed")
  T.eq(log.warns, 0, "stand-in: nothing logged as a failure")
  T.eq(log.infos, 1, "stand-in: one line says it is installed")
  local w1 = S.REGISTRIES.pokemon.gen3Write
  T.eq(SchemaPatch.install(o), true, "stand-in: a second install reports installed")
  T.eq(reads(), 1, "stand-in: and does not read the source again")
  T.eq(S.REGISTRIES.pokemon.gen3Write, w1, "stand-in: and does not wrap the write again")

  -- a derived spec that IS the base spec (Gen 3 shapeFor may hand it back) is not given `write`
  local S2 = fakeSchemas()
  S2.shapeFor = function(name, spec) return spec end
  T.eq(SchemaPatch.install((opts(S2, real, logger()))), true, "stand-in: shapeFor answering the base spec is fine")
  T.eq(S2.REGISTRIES.pokemon.write, nil, "stand-in: and the base spec gets no stray `write`")

  -- every failure: false, one warning, nothing swapped, nothing raised
  local function untouched(label, source, mutate)
    local S3, l3 = fakeSchemas(), logger()
    if mutate then mutate(S3) end
    local ok, installed = pcall(SchemaPatch.install, (opts(S3, source, l3)))
    T.check(ok, label .. ": does not raise (" .. tostring(installed) .. ")")
    T.eq(installed, false, label .. ": reports no patch (" .. tostring(l3.last) .. ")")
    T.eq(l3.warns, 1, label .. ": logs once")
    if not mutate then stock(S3, label) end
    return S3
  end
  local function without(anchor, text)
    local s, e = real:find(anchor, 1, true)
    return real:sub(1, s - 1) .. text .. real:sub(e + 1)
  end
  untouched("no source", nil)
  untouched("an empty source", "")
  untouched("a reader that raises", function() error("no disk") end)
  untouched("a different source", "return {}")
  untouched("the package.loaded line changed", without(ANCHOR_PKG, 'return package.loaded[path]'))
  untouched("the display-name line changed",
    without(ANCHOR_NAMES, 'if normalized then byName[normalized:gsub("%W", "")] = num end'))
  untouched("the toSpecies line changed",
    without(ANCHOR_NATIONAL, 'if toSpecies ~= nil then toSpecies[national] = num end'))
  untouched("the display-name line twice", real .. "\n-- " .. ANCHOR_NAMES .. "\n")
  untouched("the toSpecies line twice", real .. "\n-- " .. ANCHOR_NATIONAL .. "\n")
  untouched("a source that does not compile", real .. "\nthis is not lua\n")
  untouched("a chunk that errors", (real:gsub("return Schemas%s*$", "error('boom')")))
  untouched("a chunk that returns no module", (real:gsub("return Schemas%s*$", "return 5")))
  untouched("no gen3 view in the engine", real, function(S3) S3.gen3View = nil end)

  -- a spec missing its write is refused; the specs before it in the list must not be left
  -- half-installed (pokemon swapped, moves not)
  local S4 = untouched("the moves spec has no write", real, function(S3)
    S3.REGISTRIES.moves.gen3Write = nil
  end)
  T.eq(S4.REGISTRIES.pokemon.gen3Write, S4.REGISTRIES.pokemon.stock,
    "the moves spec has no write: pokemon is not left half-installed on the patched write")
  T.eq(S4.__nationalDexForms, nil, "the moves spec has no write: not marked installed")

  -- no Schemas module at all
  local l5 = logger()
  local ok5, r5 = pcall(SchemaPatch.install, (opts(nil, real, l5)))
  T.check(ok5 and r5 == false, "a missing Schemas module reports no patch without raising")
  T.eq(l5.warns, 1, "and logs once")
  -- no log handed in: failures stay quiet
  local S6 = fakeSchemas()
  local ok6, r6 = pcall(SchemaPatch.install, (opts(S6, nil, nil)))
  T.check(ok6 and r6 == false, "a failure without a logger is quiet")
  stock(S6, "no logger")
end

T.finish("national_dex_gen3 Schemas patch (" .. GAME .. ")")
