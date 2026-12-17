-- Pokedex counts the game still took as vanilla (FireRed to Emerald).
--
-- The continue screen: FireRed / LeafGreen work out its POKeDEX count while the game starts
-- (core/Game3.lua Boot.setContinueInfo), BEFORE game.ready, so the National Dex option
-- (src/national_unlock.lua) and the form filter (fixups installFormDex) were not in yet: Kanto
-- only, forms counted. Ruby / Sapphire and Emerald count with a national check of their own that
-- skips Dex.nationalEnabled, so the option never reached them. Every screen's number becomes
-- Dex.summaryCount, the one the save window and the trainer card already use.
--
-- Oak's Aides (FireRed / LeafGreen): their scripts set 0x8004 = 0 (Kanto) and ask the
-- GetPokedexCount special, then compare the caught count with 10 ... 50, so only #1-151 counted.
-- An Aide counts every species caught instead (forms once, through the form filter). An Aide is
-- told apart by the op right after the call: it prints the caught count at once
-- (buffernumberstring 2, 0x8006), where Oak's National Dex check and the PC rating copy the seen
-- count first; those keep the Kanto count. Specials are bound into Natives.ALLOW at bind time and
-- no hook overrides one, so Natives.special is wrapped (once; the wrap asks the hub
-- Natives.__ndxDexCounts). Space's two script VMs share one script table, which ctx.pc indexes.

local DexCounts = {}

local VAR_MODE, VAR_SEEN, VAR_CAUGHT = 0x8004, 0x8005, 0x8006
DexCounts.SPECIAL = "GetPokedexCount"

local function req(name)
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

-- shared by every install in this process (modules are not reloaded between games)
local hub = { ready = false, names = {}, boundGame = nil }
DexCounts.hub = hub

local function summary(save)
  local Dex = req("src.core.game3.dex")
  if not (Dex and Dex.summaryCount) then return nil end
  local ok, n = pcall(Dex.summaryCount, save)
  return ok and tonumber(n) or nil
end

local function nationalOn(save)
  local Dex = req("src.core.game3.dex")
  if not (Dex and Dex.nationalEnabled) then return false end
  local ok, on = pcall(Dex.nationalEnabled, save)
  return ok and on == true
end

-- FireRed / LeafGreen's boot screen: remember the save counted before game.ready
local function wrapBoot()
  local Boot = req("src.ui.game3.boot")
  if not (Boot and type(Boot.continueInfoFromSave) == "function") or Boot.__ndxDexCounts then return end
  Boot.__ndxDexCounts = true
  local original = Boot.continueInfoFromSave
  Boot.continueInfoFromSave = function(save, ...)
    local info = original(save, ...)
    if not hub.ready and type(info) == "table" and type(save) == "table" then
      hub.bootInfo, hub.bootSave = info, save
    end
    return info
  end
end

-- Ruby / Sapphire and Emerald: their own count, kept unless the National Dex is on
local function wrapRse(name)
  local Menu = req(name)
  if not (Menu and type(Menu.continueInfoFromSave) == "function") or Menu.__ndxDexCounts then return end
  Menu.__ndxDexCounts = true
  local original = Menu.continueInfoFromSave
  Menu.continueInfoFromSave = function(save, ...)
    local info = original(save, ...)
    if hub.ready and type(info) == "table" and type(save) == "table" and nationalOn(save) then
      info.dexCount = summary(save) or info.dexCount
    end
    return info
  end
end

-- At LOAD (before the game builds its boot screen). family: "frlg" | "rse" | "rs" | nil.
function DexCounts.watchBoot(family)
  wrapBoot()
  if family == "rse" then wrapRse("src.ui.game3.rse.main_menu_rse")
  elseif family == "rs" then wrapRse("src.ui.game3.rs.main_menu") end
end

-- the boot screen's count again, now that the wraps it needs are in
function DexCounts.refreshBoot(game)
  local info, save = hub.bootInfo, hub.bootSave
  hub.bootInfo, hub.bootSave = nil, nil
  local boot = type(game) == "table" and game.boot or nil
  if not (info and save and type(boot) == "table" and boot.continueInfo == info) then return false end
  local n = summary(save)
  if not n then return false end
  info.dexCount = n
  return true
end

local function specialName(Natives, id)
  if hub.boundGame ~= Natives.boundGame then
    hub.boundGame = Natives.boundGame
    for k in pairs(hub.names) do hub.names[k] = nil end
  end
  local name = hub.names[id]
  if name == nil then
    local ok, n = pcall(Natives.specialName, id)
    name = ok and n or false
    hub.names[id] = name
  end
  return name
end

-- the op after this special call in the running script
local function nextOp(ctx)
  local pc = type(ctx) == "table" and ctx.pc
  local Space = req("src.core.game3.scripting.space")
  local vm = Space and Space.vm
  local list = pc and vm and type(vm.scripts) == "table" and vm.scripts[pc.listKey]
  return type(list) == "table" and list[pc.index] or nil
end

local function storeOf()
  local Space = req("src.core.game3.scripting.space")
  if Space and Space.store then return Space.store end
  local Runtime = req("src.core.game3.runtime")
  local session = Runtime and Runtime.getSession and Runtime.getSession()
  return session and session.store or nil
end

-- is this call an Oak's Aide asking for the Kanto count?
function DexCounts.isAide(ctx, id, Natives)
  Natives = Natives or req("src.core.game3.scripting.natives")
  if Natives and Natives.ensureBound then pcall(Natives.ensureBound) end
  if not Natives or specialName(Natives, tonumber(id) or 0) ~= DexCounts.SPECIAL then return false end
  local Flags = req("src.core.game3.scripting.flags")
  if not Flags or tonumber(Flags.getVar(storeOf(), ctx, VAR_MODE)) ~= 0 then return false end
  local row = nextOp(ctx)
  return type(row) == "table" and row.op == "buffernumberstring" and row[1] == 2 and row[2] == VAR_CAUGHT
end

-- every species seen and caught, into the variables the Aide reads
function DexCounts.recount(ctx)
  local Dex, Flags = req("src.core.game3.dex"), req("src.core.game3.scripting.flags")
  local Runtime = req("src.core.game3.runtime")
  local session = Runtime and Runtime.getSession and Runtime.getSession()
  local dex = session and session.dex
  if not (Dex and Flags and type(dex) == "table") then return false end
  local store = storeOf()
  Flags.setVar(store, ctx, VAR_SEEN, Dex.countSeen(dex, "national"))
  Flags.setVar(store, ctx, VAR_CAUGHT, Dex.countCaught(dex, "national"))
  return true
end

local function wrapSpecial()
  local Natives = req("src.core.game3.scripting.natives")
  if not (Natives and type(Natives.special) == "function") then return false end
  Natives.__ndxDexCounts = hub
  if Natives.__ndxDexCountsWrapped then return true end
  Natives.__ndxDexCountsWrapped = true
  local original = Natives.special
  Natives.special = function(ctx, specialId, adapters)
    local h = Natives.__ndxDexCounts
    if not (h and h.aides) then return original(ctx, specialId, adapters) end
    local okA, aide = pcall(DexCounts.isAide, ctx, specialId, Natives)
    local yield, value, known = original(ctx, specialId, adapters)
    if okA and aide then pcall(DexCounts.recount, ctx) end
    return yield, value, known
  end
  return true
end

-- On game.ready, after the National Dex option and the form filter are in.
function DexCounts.install(game, family)
  hub.ready = true
  hub.aides = family == "frlg"
  local refreshed = DexCounts.refreshBoot(game)
  local wrapped = wrapSpecial()
  return { boot = refreshed, aides = wrapped and hub.aides }
end

return DexCounts
