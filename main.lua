-- WoobleDex (mod id national_dex_gen3): species #387-1025 for every Gen 3 game -- Pokémon
-- FireRed, LeafGreen, Ruby, Sapphire and Emerald. Red to Crystal take their own path
-- (src/gen12/main.lua) before anything below loads.
--
-- Data + framework only. The payload (data/species/*.lua, built from PokéAPI
-- by tools/build_species.py) is registered through the engine's own species
-- registry; no species artwork ships. A sprite mod supplies pictures
-- through mod.exports.setArtProvider (src/art.lua).
--
-- Module map: each src/ file's header says what it does; CLAUDE.md and DEVELOPMENT.md have the
-- overview.
--
-- Slot numbering: species dex + 64 (451..1089), above every ROM slot (the Generation X starters
-- #1026-1034 sit at 1301..1309, past the forms: tools/gen10.py), the
-- dex + 64 numbering, so a save's species numbers never move.

local function loadSibling(mod, name)
  local source = mod:read(name)
  if not source then
    mod.log:error("%s is missing -- reinstall the mod", name)
    return nil
  end
  local chunk, err = load(source, "@" .. mod.path .. "/" .. name)
  if not chunk then
    mod.log:error("%s failed to compile (%s) -- reinstall the mod", name, tostring(err))
    return nil
  end
  local ok, result = pcall(chunk)
  if not ok then
    mod.log:error("%s errored while loading (%s) -- reinstall the mod", name, tostring(result))
    return nil
  end
  return result
end

local function main(mod)
  -- Red/Blue/Yellow and Gold/Silver/Crystal take their own path (src/gen12/main.lua) before anything
  -- below loads: none of it runs on those games. Only an explicit 1 or 2 forks; a host that names no
  -- generation stays on the Gen 3 path, as it always has.
  if mod.generation == 1 or mod.generation == 2 then
    local Gen12 = loadSibling(mod, "src/gen12/main.lua")
    if Gen12 then return Gen12(mod, loadSibling) end
    return
  end

  -- the engine's Gen 3 registry write, adjusted so an alternate form never takes over its base's
  -- name or National number (src/schema_patch.lua); before anything registers
  local SchemaPatch = loadSibling(mod, "src/schema_patch.lua")
  if SchemaPatch then
    local okCap, errCap = pcall(SchemaPatch.install, { require = require, log = mod.log,
      generation = mod.generation })
    if not okCap then mod.log:warn("forms may shadow their base species: %s", tostring(errCap)) end
  end
  local Species = loadSibling(mod, "src/species.lua")
  local Fixups = loadSibling(mod, "src/fixups.lua")
  local Items = loadSibling(mod, "src/items.lua")
  local ItemArt = loadSibling(mod, "src/item_art.lua")
  -- Exp. Candies XS..XL (src/exp_candies.lua): items with their effect and Bag icons (optional)
  local ExpCandies = loadSibling(mod, "src/exp_candies.lua")
  -- Dynamax (src/dynamax.lua): a Pokemon's Dynamax Level and G-Max Factor, Dynamax Candy, Max
  -- Mushrooms and Max Honey, the marks on the summary (src/dynamax_summary.lua) (optional)
  local makeDynamax = loadSibling(mod, "src/dynamax.lua")
  local DynamaxSummary = loadSibling(mod, "src/dynamax_summary.lua")
  local CryArt = loadSibling(mod, "src/cry_art.lua")
  local Shops = loadSibling(mod, "src/shops.lua")
  local Art = loadSibling(mod, "src/art.lua")
  local ConditionalEvos = loadSibling(mod, "src/conditional_evos.lua")
  local Clock = loadSibling(mod, "src/clock.lua")
  local Counters = loadSibling(mod, "src/counters.lua")
  local Breeding = loadSibling(mod, "src/breeding.lua")
  local DexPatch = loadSibling(mod, "src/dex_patch.lua")
  local NationalUnlock = loadSibling(mod, "src/national_unlock.lua")
  local DexSync = loadSibling(mod, "src/dex_sync.lua")
  local DexRepeat = loadSibling(mod, "src/dex_repeat.lua")
  -- optional: without it the Pokedex has no FORMS page
  local DexForms = loadSibling(mod, "src/dex_forms.lua")
  -- optional: the continue screen's and Oak's Aides' Pokedex counts (src/dex_counts.lua)
  local DexCounts = loadSibling(mod, "src/dex_counts.lua")
  local Editor = loadSibling(mod, "src/editor.lua")
  local MonAnim = loadSibling(mod, "src/mon_anim.lua")
  -- optional: without it the game keeps Gen 3's 17 types
  local FairyTypes = loadSibling(mod, "src/types.lua")
  -- moves newer than Gen 3 that run on a Gen 3 effect; without it, the learnset rows that name
  -- one of them are left out
  local NewMoves = loadSibling(mod, "src/moves.lua")
  local TypeIcons = loadSibling(mod, "src/type_icons.lua")
  -- optional: the type badges beside the battle's HP boxes
  local TypeBadges = loadSibling(mod, "src/type_badges.lua")
  local StatHints = loadSibling(mod, "src/stat_hints.lua")
  local EffectHint = loadSibling(mod, "src/effect_hint.lua")
  -- optional: another mod's battle box pictures measured, so the badges and chips follow them
  local BoxShape = loadSibling(mod, "src/box_shape.lua")
  -- optional: the badges, chips and Dynamax marks through OmniUI's API, when it is installed
  local OmniBridge = loadSibling(mod, "src/omni.lua")
  -- optional: the button, Z-Moves, badges, chips and type hints in Kanto Gear's battle view
  local GearBridge = loadSibling(mod, "src/gear.lua")
  -- (its themed move screen for Kanto Gear: kept on the bridge, no upvalue of its own)
  if GearBridge then GearBridge.Screen = loadSibling(mod, "src/gear_screen.lua") end
  -- optional: without it every new move plays the cart animation named in data/moves.lua
  local MoveAnims = loadSibling(mod, "src/anims.lua")
  -- optional: without it the moves data/ess_anims.lua animates keep their cart look
  local EssAnims = loadSibling(mod, "src/ess_anims.lua")
  if EssAnims then EssAnims.Core = loadSibling(mod, "src/ess_core.lua") end
  -- the Modern Moves option: the original 386 also learn their newer moves
  local ModernLearnsets = loadSibling(mod, "src/modern_learnsets.lua")
  -- the Move Updates option: the original moves with today's power, accuracy and PP
  local MoveUpdates = loadSibling(mod, "src/move_updates.lua")
  -- optional: without it the newer moves have no TMs
  local Tms = loadSibling(mod, "src/tms.lua")
  -- optional: without it every newer ability stays the closest Gen 3 one
  local RealAbilities = loadSibling(mod, "src/abilities.lua")
  -- hidden abilities, the Ability Patch's (src/hidden_ability.lua)
  local HiddenAbility = loadSibling(mod, "src/hidden_ability.lua")
  -- optional: without it the moves with new mechanics are plain hits or do nothing
  local MoveEffects = loadSibling(mod, "src/move_effects.lua")
  local MoveRules = loadSibling(mod, "src/move_rules.lua")
  if MoveRules then MoveRules.hooks(mod) end
  local MoveField = loadSibling(mod, "src/move_field.lua")
  if MoveField then MoveField.hooks(mod) end
  if RealAbilities then RealAbilities.hooks(mod) end
  -- optional: without it the rest of the newer abilities stay the closest Gen 3 one in effect
  local MoreAbilities = RealAbilities and loadSibling(mod, "src/abilities_more.lua")
  if MoreAbilities then MoreAbilities.hooks(mod) end
  -- the Move Split option (physical / special by the move): without it, by type as Gen 3 does
  local MoveSplit = loadSibling(mod, "src/move_split.lua")
  local ModernRules = loadSibling(mod, "src/modern_rules.lua")
  if ModernRules then ModernRules.hooks(mod) end
  -- optional: without it the newer held items are not in the game (src/held/gen3.lua)
  local HeldItems = loadSibling(mod, "src/held/gen3.lua")
  if HeldItems then HeldItems.hooks(mod) end
  -- Honey (src/honey.lua, a row of the held items): used from the Bag, and Honey Gather
  local Honey = HeldItems and loadSibling(mod, "src/honey.lua")
  if Honey then pcall(Honey.hooks, mod, require) end
  -- optional: without it the overworld keeps the game's own look at every hour
  local DayNight = loadSibling(mod, "src/day_night.lua")
  -- optional: without it the PC keeps the game's 14 boxes
  local BigPc = loadSibling(mod, "src/big_pc.lua")
  -- optional: without them the vending machines (data/vending.lua) are not placed
  local makeVending = loadSibling(mod, "src/vending.lua")
  -- per-frame hooks held only while they have work (src/hook_slot.lua; without it, held for good)
  local HookSlot = loadSibling(mod, "src/hook_slot.lua")
  local makeVendingScreen = loadSibling(mod, "src/vending_screen.lua")
  local Api = loadSibling(mod, "src/api.lua")
  if not (Species and Fixups and Items and ItemArt and CryArt and Shops and Art and ConditionalEvos and Clock and Counters and Breeding and DexPatch and NationalUnlock and DexSync and DexRepeat and Editor and MonAnim and Api) then return end

  local read = function(path) return loadSibling(mod, path) end
  -- a data file every reader shares (each read compiles the file again): read the first time it is
  -- asked for and kept. Only for files no reader changes (data/types.lua is read fresh: fairyData
  -- adds to it)
  local readCache = {}
  local function readOnce(path)
    local v = readCache[path]
    if v == nil then
      v = read(path) or false
      readCache[path] = v
    end
    return v or nil
  end
  -- an option's value (options.lua): `default` when it is unset or cannot be read. No closure a
  -- call (Day & Night asks this often)
  local function opt(key, default)
    local options = mod.options
    if not options then return default end
    local ok, value = pcall(options.get, options, key)
    if not ok or value == nil then return default end
    return value
  end
  -- the player's clock choice, "game" | "device" (options.lua); "game" when not set
  local function clockSource() return opt("clock_source", "game") or "game" end
  -- the running cart ("firered", "emerald" ...) and its family, "frlg" | "rse" | "rs" | nil. Read
  -- live: a game sets its version before mods load, and so does the save editor (the save's cart)
  local function currentGame()
    local ok, GV = pcall(require, "src.core.GameVersion")
    return ok and GV and GV.current or nil
  end
  local function gameFamily()
    local game = tostring(currentGame() or "")
    if game:find("firered", 1, true) or game:find("leafgreen", 1, true) then return "frlg" end
    if game:find("emerald", 1, true) then return "rse" end
    if game:find("ruby", 1, true) or game:find("sapphire", 1, true) then return "rs" end
    return nil
  end
  -- src/moves.lua's summary texts: FireRed / LeafGreen's box, or Ruby / Sapphire / Emerald's
  local function movesFamily() return gameFamily() == "frlg" and "frlg" or "rse" end
  -- the item registry is frozen once mods.loaded is emitted: item lookups by slug read one table
  -- from then on (src/species.lua Species.itemIndex)
  mod.events:on("mods.loaded", function() Species.freeze(mod) end)

  local payload = Species.loadPayload(read)
  if not payload then
    mod.log:error("data/species is missing or empty -- reinstall the mod")
    return
  end

  -- before species registration, so Species.register's own eager item lookup
  -- (species.lua's evolutionRow, a load-time snapshot) sees these too, not
  -- only the live bookkeeping path fixups drives
  -- the save editor loads mods without starting a game (src/editor.lua): hand the dataset the
  -- move and item modules first, as a game does, so the registration below resolves moves
  local inEditor = Editor.detect(require)
  if inEditor then Editor.bindModules(require("src.core.Data"), require) end
  -- now, before the game builds its boot screen (it counts the Pokedex before game.ready)
  if DexCounts and not inEditor then pcall(DexCounts.watchBoot, gameFamily()) end

  local itemPayload = Items.loadPayload(read)
  local registeredItems = Items.register(mod, itemPayload)
  if ExpCandies then
    local okC, nC = pcall(ExpCandies.register, mod)
    if okC then mod.log:info("registered %d Exp. Candies", nC) else mod.log:warn("Exp. Candies not registered: %s", tostring(nC)) end
  end
  -- the EV-lowering berries' modern use on the carts without it (src/ev_berries.lua)
  local EvBerries = loadSibling(mod, "src/ev_berries.lua")
  if EvBerries then
    local okB, nB = pcall(EvBerries.register, mod, require)
    if not okB then mod.log:warn("the EV-lowering berries keep the game's own use: %s", tostring(nB)) end
  end
  -- form changes that are not evolutions (src/forms/): the form items now (the Gracidea), what
  -- ends a form on game.ready. `slotById` (species or form id -> slot) fills once the species
  -- register.
  local FormCore = loadSibling(mod, "src/forms/core.lua")
  local FormChanges = FormCore and loadSibling(mod, "src/forms/gen3.lua") or nil
  local FormBattle = FormChanges and loadSibling(mod, "src/forms/battle_gen3.lua") or nil
  -- how a change looks (src/forms/fx.lua), in a battle and over the screen outside one
  local FormFxCore = FormChanges and loadSibling(mod, "src/forms/fx.lua") or nil
  local FormFx = FormFxCore and loadSibling(mod, "src/forms/fx_gen3.lua") or nil
  local FormScene = FormFx and loadSibling(mod, "src/forms/scene.lua") or nil
  local slotById = {}
  -- data/moves.lua, read once: the new moves, the form moves' numbers, the vending screen's names
  local moveRows = read("data/moves.lua") or {}
  -- a National move number as this game's move: the cart's own to 354, ours after
  local moveIndexByApi, moveApiByIndex = {}, {}
  for _, row in ipairs(moveRows) do
    if row.api and row.index then moveIndexByApi[row.api], moveApiByIndex[row.index] = row.index, row.api end
  end
  -- and back: this game's move as its National number
  local function moveNational(i)
    i = tonumber(i)
    if not i then return nil end
    if i <= 354 then return i end
    return moveApiByIndex[i]
  end
  local function formMoveIndex(n)
    n = tonumber(n)
    if not n then return nil end
    if n <= 354 then return n end
    return moveIndexByApi[n]
  end
  if FormChanges then
    local okF, nF = pcall(FormChanges.register, { mod = mod, require = require, log = mod.log, core = FormCore,
      data = readOnce("data/form_changes.lua") or {}, slots = slotById, fx = FormFx, hidden = HiddenAbility,
      looks = readOnce("data/form_looks.lua"),
      -- the ground of the last battle: "plant" | "sandy" | "trash" (src/conditional_evos.lua)
      terrain = function() return ConditionalEvos and ConditionalEvos.terrain and ConditionalEvos.terrain() or nil end,
      itemIndex = function(slug) return Species.itemIndex(mod)(slug) end,
      moveIndex = function(n) return formMoveIndex(n) end,
      isNight = function(session) return Clock.isNight(session, clockSource()) end })
    if not okF then
      mod.log:warn("form changes are off: %s", tostring(nF))
      FormChanges = nil
    end
  end
  -- what the session's Pokedex has caught and seen, by National number and by form id (the
  -- achievements, the Charms); nil with no game loaded
  local function pokedexReader()
    local okR, Runtime = pcall(require, "src.core.game3.runtime")
    local session = okR and Runtime.getSession and Runtime.getSession() or nil
    local dex = type(session) == "table" and session.dex or nil
    if type(dex) ~= "table" then return nil end
    local Dex = require("src.core.game3.dex")
    local P = require("src.core.game3.pokemon")
    local function slotOf(n) return P.speciesFromNational(n) end
    return {
      caught = function(n) local s = slotOf(n); return s ~= nil and Dex.isCaught(dex, s) end,
      seen = function(n) local s = slotOf(n); return s ~= nil and Dex.isSeen(dex, s) end,
      formCaught = function(id) local s = slotById[id]; return s ~= nil and Dex.isCaught(dex, s) end,
    }
  end
  -- newer Balls, Mints, Bottle Caps, the Ability Capsule, feathers and the Charms (src/training/,
  -- src/balls.lua, src/charms.lua)
  local Training = loadSibling(mod, "src/training/gen3.lua")
  if Training then
    local okT, nT = pcall(Training.register, { mod = mod, require = require, load = read, fx = FormFx,
      hidden = HiddenAbility, reader = pokedexReader, log = mod.log,
      isNight = function(session) return Clock.isNight(session, clockSource()) end })
    if okT then
      mod.log:info("registered %d Balls, training items and Charms", nT)
    else
      mod.log:warn("the newer Balls and training items are off: %s", tostring(nT))
      Training = nil
    end
  end
  -- Mega Evolution, Primal Reversion and Ultra Burst (src/gimmicks/): their items while mods load,
  -- the battle on game.ready (battleGimmicks, at the end of installBattleScreens)
  local GimmickCore = loadSibling(mod, "src/gimmicks/core.lua")
  local Gimmicks = GimmickCore and loadSibling(mod, "src/gimmicks/gen3.lua") or nil
  local gimmickData = Gimmicks and readOnce("data/gimmicks.lua") or nil
  if Gimmicks and gimmickData then
    local okG, nG = pcall(Gimmicks.register, { mod = mod, data = gimmickData, log = mod.log })
    if okG then
      mod.log:info("registered %d Mega Stones, Z-Crystals, Tera Shards and key items", nG)
    else
      mod.log:warn("the battle gimmicks' items are off: %s", tostring(nG))
      Gimmicks = nil
    end
  end
  -- the Mega Ring, the Z-Ring and the Tera Orb, handed over by Gym Badges at the next step in the
  -- open (src/charms.lua's hand-over), each only while its option is on
  local gimmickKeys = nil
  if Gimmicks and gimmickData and not inEditor then
    local Charms = loadSibling(mod, "src/charms.lua")
    local rows, optionOf = {}, {}
    for kind, key in pairs(GimmickCore.KEY) do optionOf[key] = optionOf[key] or GimmickCore.OPTION[kind] end
    for _, it in ipairs(gimmickData.items or {}) do
      local need = GimmickCore.KEY_BADGES[it.id]
      if need then
        rows[#rows + 1] = { id = it.id, index = it.index, name = it.name, gen2Name = it.gen2Name, badges = need }
      end
    end
    table.sort(rows, function(a, b) return a.badges < b.badges end)
    gimmickKeys = Charms and Charms.new({ mod = mod, generation = 3, require = require, rows = rows, log = mod.log,
      itemIndex = function(id) return Species.itemIndex(mod)(id) end,
      state = function()
        local okR, Runtime = pcall(require, "src.core.game3.runtime")
        return okR and Runtime.getSession and Runtime.getSession() or nil
      end,
      badges = function()
        local okF, Flags = pcall(require, "src.core.game3.scripting.flags")
        local okS, Space = pcall(require, "src.core.game3.scripting.space")
        if not (okF and Flags.countBadges) then return nil end
        local store = okS and Space.store or nil
        if not store then
          local okR, Runtime = pcall(require, "src.core.game3.runtime")
          store = okR and Runtime.getSession and Runtime.getSession() or nil
        end
        return store and tonumber(Flags.countBadges(store)) or nil
      end,
      allowed = function(row) return opt(optionOf[row.id] or "", true) ~= false end }) or nil
    if gimmickKeys then
      gimmickKeys.watch()
      Gimmicks.keys = gimmickKeys
    end
  end
  -- (a form's id by its slot, filled once the forms are registered below)
  local formIdBySlot = {}
  local Dynamax = nil
  if makeDynamax then
    local okD, dx = pcall(makeDynamax, mod, { data = read("data/dynamax.lua") or {},
      formIdOf = function(slot) return formIdBySlot[tonumber(slot) or -1] end })
    if okD and type(dx) == "table" then
      Dynamax = dx
      local okI, nI = pcall(Dynamax.registerItems, mod)
      if okI then mod.log:info("registered %d Dynamax items", nI) else mod.log:warn("Dynamax items not registered: %s", tostring(nI)) end
    else
      mod.log:warn("Dynamax is off: %s", tostring(dx))
    end
  end
  -- moves newer than Gen 3 that run on a Gen 3 effect (src/moves.lua), before the species,
  -- whose learnsets name them
  local registeredMoves = NewMoves and NewMoves.register(mod, moveRows) or {}
  -- the Gen 9 Move Animation Project's animations (src/ess_anims.lua): the battle events that
  -- decode their sounds ahead of time now; the task on game.ready
  local essData = EssAnims and read("data/ess_anims.lua") or nil
  if essData then EssAnims.listen(mod, require) end
  -- TMs for the newer moves (src/tms.lua): items in the TM Case, after the moves they teach
  local moveRowById, moveNumById = {}, {}
  for _, r in ipairs(registeredMoves) do moveRowById[r.id], moveNumById[r.id] = r, r.index end
  -- (data/tms.lua, read once: the TMs, and the vending machines' stock)
  local tmRows = read("data/tms.lua") or {}
  local registeredTms = (Tms and NewMoves) and Tms.register(mod, tmRows, moveRowById, require) or {}
  -- the held items newer than this game (src/held/gen3.lua): registered now, their effects on game.ready
  local heldState
  if HeldItems then
    local okHe, st = pcall(HeldItems.register, { mod = mod, rows = read("data/held_items.lua") or {}, log = mod.log })
    if okHe then heldState = st else mod.log:warn("held items are off: %s", tostring(st)) end
  end

  local crossgen = Species.loadCrossGeneration(read)
  local forms = Species.loadForms(read)
  local registered, bridges, registeredForms = Species.register(mod, payload, crossgen, forms)
  for _, f in ipairs(registeredForms or {}) do
    if f.slot and f.id then formIdBySlot[f.slot] = f.id end
  end
  for _, r in ipairs(registered or {}) do if r.id and r.slot then slotById[r.id] = r.slot end end
  for _, f in ipairs(registeredForms or {}) do if f.id and f.slot then slotById[f.id] = f.slot end end
  -- a form's slot by its id (forms only: the abilities, TMs, Fairy typings, FORMS page and
  -- achievements look forms up by id; no reader changes it)
  local formSlotById = {}
  for _, f in ipairs(registeredForms or {}) do if f.id then formSlotById[f.id] = f.slot end end
  local fixups = Fixups.new(registered, Species.itemIndex(mod), bridges, mod.log, registeredForms)
  -- a bred Manaphy lays a Phione egg (src/breeding.lua)
  local manaphySlot, phioneSlot
  for _, r in ipairs(registered) do
    if r.id == "MANAPHY" then manaphySlot = r.slot elseif r.id == "PHIONE" then phioneSlot = r.slot end
  end
  -- the Fairy type's data (data/types.lua) plus this mod's own Fairy moves
  local function fairyData()
    local data = read("data/types.lua") or {}
    data.moves = data.moves or {}
    for _, id in ipairs(NewMoves and NewMoves.fairy(registeredMoves) or {}) do
      data.moves[#data.moves + 1] = id
    end
    return data
  end
  -- the Fairy type through the engine's type_chart, and every Fairy typing as a record patch
  -- (src/types.lua): after species, forms and moves are registered, before the registries freeze
  if FairyTypes then
    local okFairy, fairyErr = pcall(FairyTypes.register, { mod = mod, data = fairyData(), log = mod.log })
    if not okFairy then mod.log:warn("the Fairy type is off: %s", tostring(fairyErr)) end
  end

  -- the Modern Moves option (src/modern_learnsets.lua): after the repairs and the new moves'
  -- numbers; follows the option when it changes in the mod menu
  local applyModern
  local function bigPcOn() return opt("big_pc", true) ~= false end
  local function installModern()
    if not (ModernLearnsets and NewMoves) or applyModern then return end
    local okM, fn = pcall(ModernLearnsets.install, { data = read("data/species/modern.lua") or {},
      require = require, log = mod.log,
      -- (on unless switched off: the option's default, as on Red to Crystal)
      enabled = function() return opt("modern_moves", true) == true end })
    if okM then applyModern = fn else mod.log:warn("modern moves are off: %s", tostring(fn)) end
    -- the Move Reminder past a learnset's 20th row (this mod's species have longer ones too)
    pcall(ModernLearnsets.installRelearner, require)
  end
  -- the Move Updates option (src/move_updates.lua): the battle's move rows and the species module's
  -- own copy (the Summary, PP), again after either is loaded anew
  local function installMoveUpdates()
    if not MoveUpdates then return end
    local on = false
    local function read1() on = opt("move_updates", false) == true end
    read1()
    local okU, state = pcall(MoveUpdates.install, { data = read("data/move_updates.lua") or {}, require = require,
      log = mod.log, generation = 3, enabled = function() return on end,
      tables = function()
        local Moves = require("src.core.game3.battle.moves")
        local P = require("src.core.game3.pokemon")
        return { Moves._rom or Moves.romRows() or {}, P._battleMoves or {} }
      end })
    if not okU then mod.log:warn("move updates are off: %s", tostring(state)) return end
    MoveUpdates.listen(mod, state, read1)
    for _, name in ipairs({ "src.core.game3.battle.moves", "src.core.game3.pokemon" }) do
      local okR, M = pcall(require, name)
      if okR and type(M) == "table" and M.onReload then
        M.onReload(function() state.apply() end, "national_dex_gen3.move_updates")
      end
    end
    mod.exports._moveUpdates = state
  end
  local function installTms()
    if not (Tms and #registeredTms > 0) then return end
    local okT, errT = pcall(Tms.install, { list = registeredTms, moves = moveNumById, formSlots = formSlotById,
      require = require, log = mod.log })
    if not okT then mod.log:warn("new TMs are off: %s", tostring(errT)) end
  end
  mod.events:on("mod.options_changed", function(ev)
    if type(ev) == "table" and ev.mod == mod.id and ev.key == "modern_moves" and applyModern then
      pcall(applyModern)
    end
  end)

  -- in the save editor, do on mods.loaded what a game does before game.ready, plus this mod's
  -- own repairs, and list every species and form in the editor's picker
  if inEditor then
    mod.events:on("mods.loaded", function(ev)
      Editor.prepare(ev, require, function() fixups.install(nil) end, mod.log)
      -- the new moves: learnset numbers, names, texts (src/moves.lua)
      -- (the texts of the save's cart: the editor sets its version before loading mods)
      if NewMoves then pcall(NewMoves.install, { moves = registeredMoves, require = require, log = mod.log, family = movesFamily() }) end
      -- the Modern Moves option, as the player set it
      installModern()
      -- the new TMs: their moves, who learns them, the TM Case's size
      installTms()
      -- the Bigger PC option: 40 boxes in the editor too, boxes 15-40 read from and written to
      -- this mod's save data (src/big_pc.lua)
      if BigPc then
        local okPc, pcErr = pcall(BigPc.installEditor, { require = require, log = mod.log, enabled = bigPcOn })
        if not okPc then mod.log:warn("bigger PC is off in the save editor: %s", tostring(pcErr)) end
      end
      -- the real abilities' names, texts and ability pairs (src/abilities.lua)
      if RealAbilities then
        pcall(RealAbilities.install, { data = readOnce("data/abilities.lua") or {}, require = require, log = mod.log,
          formSlots = formSlotById })
      end
      local n = Editor.addToCatalog(ev and ev.data, registered, registeredForms, mod.content.pokemon)
      local items = Editor.addItems(ev and ev.data, registeredItems, require)
        + Editor.addItems(ev and ev.data, registeredTms, require)
        + Editor.addItems(ev and ev.data, heldState and heldState.registered or {}, require)
      local moves = Editor.addMoves(ev and ev.data, registeredMoves)
      -- the Fairy type (src/types.lua): species types, the chart and the type's name; the editor
      -- writes type names as text, so no badge art
      if FairyTypes then
        local okF, errF = pcall(function()
          local data = fairyData()
          FairyTypes.install({ data = data, require = require, log = mod.log, formSlots = formSlotById })
          local nums = {}
          for _, name in ipairs(data.moves) do nums[#nums + 1] = FairyTypes.moveNum(require, name) end
          Editor.retypeMoves(ev and ev.data, nums, "FAIRY")
        end)
        if not okF then mod.log:warn("save editor: the Fairy type is off (%s)", tostring(errF)) end
      end
      mod.log:info("save editor: %d species and forms, %d items, %d moves listed", n, items, moves)
    end)
  end

  -- in a game, the species tables hold the new moves' numbers from the moment mods finish
  -- loading (src/moves.lua repairs the registry's write); game.ready installs again
  if NewMoves and not inEditor then
    mod.events:on("mods.loaded", function()
      pcall(NewMoves.install, { moves = registeredMoves, require = require, log = mod.log, family = movesFamily() })
    end)
  end

  -- a form of a cart species (Hisuian Qwilfish) has no cry of its own: it plays its base's
  local cryAliases = {}
  do
    local okN, PokemonG3 = pcall(require, "src.core.game3.pokemon")
    local isRegistered = {}
    for _, r in ipairs(registered) do isRegistered[r.id] = true end
    local slotOf = {}
    for _, r in ipairs(registered) do slotOf[r.id] = r.slot or r.index end
    for _, f in ipairs(registeredForms) do
      if okN and not isRegistered[f.baseSpecies] then
        local base = PokemonG3.speciesFromName and PokemonG3.speciesFromName(f.baseSpecies)
        if base then cryAliases[f.slot] = base end
      elseif slotOf[f.baseSpecies] then
        -- a form of ours with no cry in the pack (the Megas): its base's
        cryAliases[f.slot] = slotOf[f.baseSpecies]
      end
    end
  end
  -- two parts of the game.ready steps below
  -- what ends a form (the PC, the Day Care, night, a freeze) and the battle's side of it
  local function installFormChanges()
    if not (FormChanges and not inEditor) then return end
    local okF, doneF, whyF = pcall(FormChanges.install)
    if not (okF and doneF) then mod.log:warn("form changes never turn back: %s", tostring(okF and whyF or doneF)) end
    if FormBattle then
      if FormFx then
        -- (Tera Shift's pictures, and the animation pack's sounds where it has them)
        local function packSound(id)
          local okT, AT = pcall(require, "src.core.game3.battle.anim_tasks")
          local st = okT and type(AT) == "table" and rawget(AT, "__ndxEss") or nil
          return st ~= nil and EssAnims ~= nil and EssAnims.playSound(st, id, require) or false
        end
        local okX, doneX, whyX = pcall(FormFx.install, { require = require, Fx = FormFxCore, reveal = FormBattle.reveal, log = mod.log,
          path = mod.path, tera = read("data/tera_fx.lua"), packSound = essData and packSound or nil })
        if not (okX and doneX) then
          mod.log:warn("form changes play no effect in battle: %s", tostring(okX and whyX or doneX))
        end
        if HookSlot and FormScene then pcall(FormFx.installScene, { mod = mod, Slot = HookSlot, Scene = FormScene }) end
      end
      local okB, doneB, whyB = pcall(FormBattle.install, { require = require, forms = FormChanges.forms, log = mod.log,
        fx = FormFx, moveIndex = formMoveIndex })
      if not (okB and doneB) then mod.log:warn("form changes in battle are off: %s", tostring(okB and whyB or doneB)) end
    end
  end
  -- the FORMS page (src/dex_forms.lua). Each form's picture is the Pokedex picture the game (or a
  -- sprite mod, g9-battle-sprites-gen3) gives its slot; this mod ships no Pokedex art of its own
  local function installDexForms()
    if not DexForms then return end
    local okForms, formsErr = pcall(function()
      local PokemonG3 = require("src.core.game3.pokemon")
      local function artFor(id)
        local slot = formSlotById[id]
        if not slot then return nil end
        local ok, entry = pcall(PokemonG3.frontPic, slot, 0, false, 0, "dex")
        return ok and type(entry) == "table" and entry.image and entry or nil
      end
      -- (how each changing form is reached: src/forms/core.lua Forms.hints)
      local hints, shortHints = nil, nil
      pcall(function()
        local rules = FormCore and FormCore.hints and readOnce("data/form_changes.lua")
        hints = rules and FormCore.hints(rules) or nil
        shortHints = rules and FormCore.hints(rules, true) or nil
      end)
      DexForms.install({ byDex = DexForms.byDex(registeredForms), artFor = artFor, log = mod.log, hints = hints,
        shortHints = shortHints }, require)
    end)
    if not okForms then mod.log:warn("the Pokedex FORMS page is off: %s", tostring(formsErr)) end
  end
  -- The game.ready install below, in steps run in this order (a Lua function can hold no more
  -- than 60 upvalues: each step names only the modules it installs; tests/upvalue_test.lua keeps
  -- every function well under the cap)
  -- game.ready, step 1: the new moves: their names and texts, animations, Modern Moves and the TMs
  local function installMoves(family)
    -- the new moves' names, texts, contest rows and animations (src/moves.lua); before the
    -- Fairy type, which retypes the Fairy ones by name
    if NewMoves then
      local okMoves, movesErr = pcall(NewMoves.install, { moves = registeredMoves, require = require, log = mod.log,
        family = family == "frlg" and "frlg" or "rse" })
      if not okMoves then mod.log:warn("the new moves are incomplete: %s", tostring(movesErr)) end
    end
    -- their battle animations from pokeemerald-expansion (src/anims.lua), outside src/moves.lua's
    if NewMoves and MoveAnims then
      local animData = read("data/anims.lua") or {}
      local okAn, anErr = pcall(MoveAnims.install, { data = animData, moves = registeredMoves,
        require = require, log = mod.log })
      if not okAn then mod.log:warn("new move animations are off: %s", tostring(anErr)) end
    end
    -- the Gen 9 Move Animation Project's, over those and the carts' own (src/ess_anims.lua)
    if essData then
      local okEss, essErr = pcall(EssAnims.install, { mod = mod, data = essData, read = read,
        moves = registeredMoves, require = require, log = mod.log })
      if not okEss then mod.log:warn("Gen 9 project move animations are off: %s", tostring(essErr)) end
    end
    installModern()
    installMoveUpdates()
    installTms()
  end
  -- game.ready, step 2: the battle: move mechanics and rules, abilities, field moves, held items, Move Split
  local function installBattle()
    -- the new moves' mechanics Gen 3 lacks (src/move_effects.lua)
    if MoveEffects then
      local okFx, fxErr = pcall(MoveEffects.install, { moves = registeredMoves, require = require, log = mod.log })
      if not okFx then mod.log:warn("new move mechanics are off: %s", tostring(fxErr)) end
    end
    -- moves whose power or outcome depends on the battle (src/move_rules.lua)
    if MoveRules then
      local formWeight, formIds = {}, {}
      for _, f in ipairs(registeredForms) do formWeight[f.slot], formIds[f.slot] = f.weight, f.id end
      local okRu, ruErr = pcall(MoveRules.install, { moves = registeredMoves, require = require, log = mod.log,
        formWeight = formWeight, formIds = formIds, abilities = RealAbilities })
      if not okRu then mod.log:warn("move rules are off: %s", tostring(ruErr)) end
    end
    -- real abilities (src/abilities.lua): after the repairs, so National numbers resolve
    if RealAbilities then
      local okAb, abErr = pcall(RealAbilities.install, { data = readOnce("data/abilities.lua") or {}, require = require,
        log = mod.log, formSlots = formSlotById })
      if not okAb then mod.log:warn("real abilities are off: %s", tostring(abErr)) end
      if HiddenAbility then
        local specials = {}
        for _, it in ipairs((readOnce("data/form_changes.lua") or {}).items or {}) do
          if type(it.special) == "table" then specials[it.special.ability] = it.special end
        end
        -- the battle gimmicks' forms keep their one ability (a patched Charizard's Mega X has
        -- Tough Claws, not Solar Power)
        local fixed = {}
        local gd = readOnce("data/gimmicks.lua") or {}
        for _, r in ipairs(gd.megas or {}) do if r.form and not r.keepsAbility then fixed[r.form] = true end end
        for _, r in ipairs(gd.primals or {}) do if r.form then fixed[r.form] = true end end
        if type(gd.ultra) == "table" and gd.ultra.form then fixed[gd.ultra.form] = true end
        for _, f in pairs(type(gd.tera) == "table" and gd.tera.forms or {}) do fixed[f] = true end
        -- (slotOf answers for forms; HiddenAbility finds a species by its name itself)
        local okH, errH = pcall(HiddenAbility.install, { mod = mod, require = require, log = mod.log,
          data = readOnce("data/abilities.lua") or {}, formIds = formIdBySlot, specials = specials,
          slotOf = function(id) return formSlotById[id] end, fixed = fixed })
        if okH then RealAbilities.hiddenKeyFor = HiddenAbility.keyFor
        else mod.log:warn("the Ability Patch is off: %s", tostring(errH)) end
      end
    end
    -- hazards, terrains, Tailwind / Trick Room and the moves that switch Pokemon out
    -- (src/move_field.lua); after the abilities, whose turn-order hook it feeds
    if MoveField then
      local okFi, fiErr = pcall(MoveField.install, { moves = registeredMoves, require = require, log = mod.log,
        abilities = RealAbilities })
      if not okFi then mod.log:warn("field moves are off: %s", tostring(fiErr)) end
    end
    -- the newer held items' effects (src/held/effects.lua through src/held/gen3.lua)
    if HeldItems and heldState then
      local okHe, heErr = pcall(HeldItems.install, { mod = mod, require = require, log = mod.log,
        state = heldState, effects = read("src/held/effects.lua"), Core = read("src/gen12/mech/core.lua"),
        flags = readOnce("data/move_flags.lua"), abilities = RealAbilities })
      if not okHe then mod.log:warn("held items have no effects: %s", tostring(heErr)) end
      mod.exports._held = { module = HeldItems, state = heldState }
      if Honey then
        local okHo, doneHo, whyHo = pcall(Honey.install, { mod = mod, require = require,
          keyOf = function(b) return RealAbilities and RealAbilities.keyOf and RealAbilities.keyOf(b) or nil end })
        if not (okHo and doneHo) then mod.log:warn("Honey Gather is off: %s", tostring(okHo and whyHo or doneHo)) end
      end
    end
    -- the rest of the newer abilities (src/abilities_more.lua): after the abilities, field moves
    -- and held items, whose wraps and hooks it adds to
    if MoreAbilities then
      local okMa, maErr = pcall(MoreAbilities.install, { data = readOnce("data/abilities.lua") or {}, require = require,
        log = mod.log, flags = readOnce("data/move_flags.lua"),
        abilityFlags = readOnce("data/ability_flags.lua"), abilities = RealAbilities, moveField = MoveField,
        moveEffects = MoveEffects, moveRules = MoveRules, held = HeldItems })
      if not okMa then mod.log:warn("the other newer abilities are off: %s", tostring(maErr)) end
    end
    -- the Modern Rules option (src/modern_rules.lua): today's critical hits, status problems,
    -- type immunities and weather, before Move Split so its wraps stay the outermost
    if ModernRules then
      local rulesOn = false
      local function readRules() rulesOn = opt("modern_rules", false) == true end
      readRules()
      mod.events:on("mod.options_changed", function(e)
        if type(e) == "table" and e.mod == mod.id and e.key == "modern_rules" then readRules() end
      end)
      local okMr, mrErr = pcall(ModernRules.install, { require = require, log = mod.log,
        enabled = function() return rulesOn end, flags = readOnce("data/move_flags.lua"), abilities = RealAbilities,
        -- the weather rocks' 8 turns (src/held/gen3.lua)
        lengthen = function(ad, b, st, before)
          local held = require("src.core.game3.battle.held_items").__ndxHeldHub
          if held and held.env and held.lengthen then held.lengthen(ad, b, nil, st, { nil, nil, nil, before }) end
        end })
      if not okMr then mod.log:warn("modern rules are off: %s", tostring(mrErr)) end
      mod.exports._modernRules = ModernRules
    end
    -- the Move Split option (src/move_split.lua): last of the battle's wraps, so the move rules,
    -- field moves, abilities and held items all ask inside the move. The option is read once and
    -- on a change (the engine asks on every hit).
    if MoveSplit then
      local splitOn = false
      local function readSplit() splitOn = opt("move_split", false) == true end
      readSplit()
      mod.events:on("mod.options_changed", function(e)
        if type(e) == "table" and e.mod == mod.id and e.key == "move_split" then readSplit() end
      end)
      local okSp, spErr = pcall(MoveSplit.install, { require = require, log = mod.log,
        classes = read("data/move_split.lua") or {}, enabled = function() return splitOn end })
      if not okSp then mod.log:warn("move split is off: %s", tostring(spErr)) end
    end
  end
  -- game.ready, step 3: the Fairy type, animations for every species, the Pokedex screens, breeding
  local function installTypesAndDex(family, game)
    -- the Fairy type (src/types.lua): after the repairs, so National numbers resolve to this
    -- mod's slots and its reload hook runs after theirs
    if FairyTypes then
      local okFairy, fairyErr = pcall(function()
        local frlgIcon
        if love and love.graphics and love.graphics.newImage then
          local okImg, img = pcall(love.graphics.newImage, mod.path .. "/assets/types/fairy_frlg.png")
          if okImg and img then
            if img.setFilter then img:setFilter("nearest", "nearest") end
            frlgIcon = img
          end
        end
        FairyTypes.install({ data = fairyData(), require = require, log = mod.log,
          formSlots = formSlotById, art = { frlg = frlgIcon } })
        -- Ruby/Sapphire/Emerald's summary icon draws through a local (src/type_icons.lua)
        local which = family ~= "frlg" and family or nil
        if TypeIcons and which then
          local rseIcon
          if love and love.graphics and love.graphics.newImage then
            local okImg, img = pcall(love.graphics.newImage, mod.path .. "/assets/types/fairy_rse.png")
            if okImg and img then
              if img.setFilter then img:setFilter("nearest", "nearest") end
              rseIcon = img
            end
          end
          TypeIcons.install({ which = which, icon = rseIcon, require = require, load = load, log = mod.log,
            read = function(path)
              local okB, Blob = pcall(require, "src.import.CacheBlob")
              return okB and Blob and Blob.readFs and Blob.readFs(path) or nil
            end })
        end
      end)
      if not okFairy then mod.log:warn("the Fairy type is off: %s", tostring(fairyErr)) end
    end
    -- every species and form gets a cart species' front animation (src/mon_anim.lua): without
    -- one, a trainer leading with it stops the battle
    do
      local PokemonG3 = require("src.core.game3.pokemon")
      local anim = { ours = {}, like = {}, dexOf = {} }
      local slotOfId = {}
      for _, r in ipairs(registered) do
        anim.ours[r.slot], anim.dexOf[r.slot], slotOfId[r.id] = true, r.dex, r.slot
      end
      for _, f in ipairs(registeredForms) do
        anim.ours[f.slot], anim.dexOf[f.slot] = true, f.baseDex or f.dex
        anim.like[f.slot] = slotOfId[f.baseSpecies]
          or (PokemonG3.speciesFromName and PokemonG3.speciesFromName(f.baseSpecies)) or nil
      end
      for _, b in ipairs(bridges) do
        if b.targetSlot and b.sourceSlot and not anim.like[b.targetSlot] then
          anim.like[b.targetSlot] = b.sourceSlot
        end
      end
      MonAnim.install(anim, require)
    end
    ConditionalEvos.installItemGender(bridges)
    NationalUnlock.install(function() return opt("unlock_national", false) == true end)
    -- the continue screen's count again and Oak's Aides (both need the option and form filter)
    if DexCounts and not inEditor then
      local okC, errC = pcall(DexCounts.install, game, family)
      if not okC then mod.log:warn("Pokedex counts: %s", tostring(errC)) end
    end
    -- the Pokedex screens (src/dex_patch.lua): RSE's list past #386, FRLG's blank screen after left
    local patchOpts = {
      read = function(path)
        local okB, Blob = pcall(require, "src.import.CacheBlob")
        return okB and Blob and Blob.readFs and Blob.readFs(path) or nil
      end,
      load = load, require = require, log = mod.log,
    }
    for _, b in ipairs(registered) do
      if (tonumber(b.dex) or 0) > DexPatch.TOP then DexPatch.TOP = b.dex end
    end
    if family == "frlg" then
      DexPatch.installFrlg(patchOpts)
    else
      DexPatch.install(patchOpts)
    end
    Breeding.install(manaphySlot, phioneSlot)
    -- (the Destiny Knot: whichever item holds that id here, ours or another mod's)
    Breeding.installKnot(function(m)
      local r = type(m) == "table" and heldState and heldState.byId and heldState.byId.DESTINY_KNOT
      local raw = type(m) == "table" and (m.item or m.heldItem)
      return r ~= nil and raw ~= nil and tonumber(raw) == tonumber(r.index)
    end)
  end
  -- game.ready, step 4: items, forms, the FORMS page, cries and shops
  local function installItemsAndForms()
    -- (one icon source for every item drawn here: ItemArt wraps the Bag once. It is asked on every
    -- item icon drawn, every frame of the Bag or a shop: the three sources each make their pictures
    -- once and keep them, so they are merged once too)
    local allIcons
    ItemArt.install(mod, read, function()
      if allIcons then return allIcons end
      local all = {}
      for k, v in pairs(ExpCandies and ExpCandies.icons() or {}) do all[k] = v end
      if Dynamax then for k, v in pairs(Dynamax.icons()) do all[k] = v end end
      if FormChanges then for k, v in pairs(FormChanges.icons()) do all[k] = v end end
      if Training then for k, v in pairs(Training.icons()) do all[k] = v end end
      if Gimmicks then for k, v in pairs(Gimmicks.icons()) do all[k] = v end end
      allIcons = all
      return all
    end)
    -- a form newer than the sprite packs shows its base's picture until a pack draws it
    if Art and Art.installLateForms then
      local baseOf = {}
      local okP, PokemonL = pcall(require, "src.core.game3.pokemon")
      for _, f in ipairs(registeredForms or {}) do
        -- (the base: one of ours, or the game's own species: Groudon for Primal Groudon)
        local base = f.baseSpecies and slotById[f.baseSpecies]
        if not base and f.baseSpecies and okP and PokemonL.speciesFromName then
          local okS, s2 = pcall(PokemonL.speciesFromName, f.baseSpecies)
          base = okS and tonumber(s2) or nil
        end
        if f.slot and f.slot >= Art.FIRST_LATE_FORM and base then baseOf[f.slot] = base end
      end
      pcall(Art.installLateForms, require, baseOf)
    end
    -- what ends a form (the PC, the Day Care, night, a freeze) and the battle's side of it
    installFormChanges()
    if Training then
      local okT, errT = pcall(Training.install, { itemIndex = Species.itemIndex(mod),
        slots = { species = registered, forms = registeredForms } })
      if not okT then mod.log:warn("the newer Balls and training items: %s", tostring(errT)) end
    end
    if ExpCandies then pcall(ExpCandies.installMenu) end
    -- after DexPatch, which replaces the RSE screen's functions (and its Host) with its copy's
    DexRepeat.install(require)
    -- the FORMS page: after DexPatch, whose patches it needs
    installDexForms()
    DexSync.install(function() return opt("register_owned", true) ~= false end, mod.log)
    CryArt.install(mod, read, cryAliases)
    Shops.install(read("data/shops.lua") or {}, Species.itemIndex(mod), currentGame, mod.log)
    -- the Mega Stones, Z-Crystals and Tera Shards in the Marts, each town by its Gym
    -- (src/gimmick_marts.lua, data/gimmick_marts.lua); an item nothing registered is not sold
    local okM, errM = pcall(function()
      local GimmickMarts = loadSibling(mod, "src/gimmick_marts.lua")
      local data = GimmickMarts and readOnce("data/gimmick_marts.lua")
      if not data then return end
      local game, name = tostring(currentGame() or ""), nil
      for _, g in ipairs({ "firered", "leafgreen", "ruby", "sapphire", "emerald" }) do
        if game:find(g, 1, true) then name = g end
      end
      local all, gates = GimmickMarts.fromMachine(read("data/vending.lua"))
      local plan = name and GimmickMarts.plan(data, name, all)
      if plan then
        GimmickMarts.installGen3({ require = require, plan = plan, where = data.where.gen3, gates = gates,
          idOf = Species.itemIndex(mod), log = mod.log })
      end
    end)
    if not okM then mod.log:warn("Mega Stones, Z-Crystals and Tera Shards are not in the Marts: %s", tostring(errM)) end
  end
  -- game.ready, step 5: the Summary's Dynamax marks, type badges, Stat Hints and OmniUI
  -- Mega Evolution, Primal Reversion, Z-Moves and Terastallization in battle (src/gimmicks/): the
  -- very end of installBattleScreens, so its wrap of Engine.resolveMove sees its own action first,
  -- ahead of this mod's others
  local function battleGimmicks()
    if not (Gimmicks and gimmickData and FormBattle and not inEditor) then return end
    local fx = readOnce("data/gimmick_fx.lua") or {}
    local function image(file)
      local ok, img = pcall(love.graphics.newImage, mod.path .. "/" .. tostring(file))
      return ok and img or nil
    end
    local function slotOf(id)
      if not id then return nil end
      local slot = slotById[id]
      if slot then return slot end
      local okP, P = pcall(require, "src.core.game3.pokemon")
      local okS, s2 = false, nil
      if okP and P.speciesFromName then okS, s2 = pcall(P.speciesFromName, id) end
      return okS and tonumber(s2) or nil
    end
    -- the cut-in scenes over the window (src/gimmicks/scene.lua)
    local scene = nil
    -- (the keys' caps on the button and the scenes' SKIP, as bound now: src/gimmicks/keycaps.lua)
    local Keycaps = loadSibling(mod, "src/gimmicks/keycaps.lua")
    if Keycaps then Keycaps.setRequire(require) end
    -- (the Terastal look, on the field and in the scenes: src/gimmicks/pattern.lua)
    local GPattern = loadSibling(mod, "src/gimmicks/pattern.lua")
    local GScene = HookSlot and loadSibling(mod, "src/gimmicks/scene.lua") or nil
    local GScenes = GScene and loadSibling(mod, "src/gimmicks/scenes.lua") or nil
    local GTimeline = GScenes and loadSibling(mod, "src/gimmicks/timeline.lua") or nil
    if GTimeline then
      local itemIcons = {}
      for _, it in ipairs(gimmickData.items or {}) do itemIcons[it.id] = it.icon end
      local soundState = { data = { soundFile = fx.soundFile, sounds = fx.sounds }, sources = {}, mod = mod,
        root = mod.path, log = mod.log }
      local bases = {}
      -- (the battle's screen modules, found once: the backdrop is drawn every frame of a scene)
      local Chrome, Bg
      local function chrome()
        if not Chrome then Chrome, Bg = require("src.ui.game3.battle_chrome"), require("src.core.game3.battle.bg") end
        return Chrome, Bg
      end
      scene = GScene.new({
        fx = fx, items = itemIcons, image = image, keys = Keycaps, pattern = GPattern,
        backdrop = function()
          local C2, B2 = chrome()
          C2.drawCleanBg(B2.sheetKey())
        end,
        -- (the foe's platform's colours, read off the battle's own once a ground)
        base = function()
          local C2, B2 = chrome()
          local key = B2.sheetKey()
          if bases[key] ~= nil then return bases[key] or nil end
          bases[key] = false
          local entry = C2.terrain(key)
          local img = entry and entry.enemyPlat
          if not img then return nil end
          local box = Gimmicks.measure(img)
          if box then bases[key] = { centre = box.centre, rim = box.rim or box.centre } end
          return bases[key] or nil
        end,
        trainer = function(spec)
          local TrainerPic = require("src.core.game3.trainer_pic")
          if spec.opposes then
            local pic = spec.picId ~= nil and TrainerPic.front(spec.picId)
            return pic and { img = pic.image, w = 64, h = 64 } or nil
          end
          local strip = TrainerPic.back(spec.gender)
          if not (strip and strip.image) then return nil end
          return { img = strip.image, quad = love.graphics.newQuad(0, 0, 64, 64, strip.image:getDimensions()),
            w = 64, h = 64, facing = true }
        end,
        picture = function(slot, mon)
          local P = require("src.core.game3.pokemon")
          local shiny = mon and P.isShiny and P.isShiny(mon) or false
          local ok, pic = pcall(P.frontPic, slot, 0, shiny, mon and mon.personality or 0, "dex")
          return ok and type(pic) == "table" and pic.image or nil
        end,
        sound = function(id) return EssAnims ~= nil and EssAnims.playSound(soundState, id, require) end,
        cry = function(slot)
          local Audio = require("src.core.game3.audio")
          if Audio.playCry then Audio.playCry(slot) end
        end,
      }, GScenes, GTimeline)
      scene.install(mod, HookSlot)
    end
    local formBase = {}
    for _, f in ipairs(registeredForms or {}) do if f.id and f.baseSpecies then formBase[f.id] = f.baseSpecies end end
    -- (its options read once and on a change: the move menu asks every frame)
    local optionCache = {}
    local function gimmickOption(key)
      local v = optionCache[key]
      if v == nil then
        if key == "gimmick_look" then v = opt(key, "cutin") or "cutin" else v = opt(key, true) ~= false end
        optionCache[key] = v
      end
      return v
    end
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id then
        for k in pairs(optionCache) do optionCache[k] = nil end
      end
    end)
    local okI, doneI, whyI = pcall(Gimmicks.install, { require = require, Core = GimmickCore, data = gimmickData,
      forms = FormBattle, slotOf = slotOf, formIds = formIdBySlot, formBase = formBase,
      itemIndex = function(id) return Species.itemIndex(mod)(id) end, moveIndex = formMoveIndex,
      moveNational = moveNational, abilities = RealAbilities, scene = scene, log = mod.log, formFx = FormFx,
      option = gimmickOption, look = function() return gimmickOption("gimmick_look") end })
    if not (okI and doneI) then
      mod.log:warn("Mega Evolution is off: %s", tostring(okI and whyI or doneI))
      return
    end
    local GimmickUi = loadSibling(mod, "src/gimmicks/gen3_ui.lua")
    if GimmickUi then
      local function view()
        local okF, found = pcall(function() return type(mod.find) == "function" and mod.find("gen3-hd-sprites") or nil end)
        return okF and type(found) == "table" and type(found.exports) == "table" and found.exports or nil
      end
      local okU, doneU, whyU = pcall(GimmickUi.install, { require = require, gimmicks = Gimmicks, fx = fx, image = image,
        view = view, mod = mod, Slot = HookSlot, log = mod.log, option = gimmickOption, summary = DynamaxSummary,
        keys = Keycaps, pattern = GPattern })
      if not (okU and doneU) then mod.log:warn("the Mega Evolution button is off: %s", tostring(okU and whyU or doneU)) end
    end
  end
  local function installBattleScreens(family)
    -- the Dynamax marks on the summary (src/dynamax_summary.lua): after TypeIcons, which rebuilds
    -- Emerald's and Ruby / Sapphire's summary draw
    if Dynamax and DynamaxSummary then
      local which = family
      -- (the Gigantamax Factor's mark: the Dynamax icon)
      local icon = nil
      pcall(function()
        local bytes = mod:read("assets/ui/icon_dynamax.png")
        if bytes then
          icon = love.graphics.newImage(love.image.newImageData(love.filesystem.newFileData(bytes, "icon_dynamax.png")))
          icon:setFilter("nearest", "nearest")
        end
      end)
      local okS, done, why = pcall(DynamaxSummary.install, { which = which, dynamax = Dynamax, require = require, icon = icon,
        -- (a form that ends by itself, a fused Pokemon: a line in the picture's frame)
        note = function(mon)
          local F = FormChanges and FormChanges.forms and FormChanges.forms()
          return F and F.noteText and F.noteText(mon) or Training and Training.note(mon) or nil
        end })
      if not (okS and done) then mod.log:warn("the summary's Dynamax marks are off: %s", tostring(okS and why or done)) end
    end
    -- the type badges beside the battle's HP boxes (src/type_badges.lua), option type_badges
    -- (read once and on a change: the boxes ask every frame)
    if TypeBadges then
      local badgesOn = true
      local function readBadges() badgesOn = opt("type_badges", true) ~= false end
      readBadges()
      mod.events:on("mod.options_changed", function(ev)
        if type(ev) == "table" and ev.mod == mod.id and ev.key == "type_badges" then readBadges() end
      end)
      pcall(TypeBadges.install, { require = require, log = mod.log, enabled = function() return badgesOn end,
        shape = BoxShape })
    end
    -- what the move being picked does to the foe (src/effect_hint.lua), option type_hints: a chip at
    -- the head of the foe's Stat Hints, and on OmniUI's cards
    local typeHints
    if EffectHint then
      local typeHintsOn = true
      local function readTypeHints() typeHintsOn = opt("type_hints", true) ~= false end
      readTypeHints()
      local okE, made = pcall(EffectHint.install, { require = require, log = mod.log,
        enabled = function() return typeHintsOn end })
      typeHints = okE and made or nil
      mod.events:on("mod.options_changed", function(ev)
        if type(ev) ~= "table" or ev.mod ~= mod.id then return end
        readTypeHints()
        if typeHints then typeHints.forget() end     -- (a rules option may have changed what a move does)
      end)
      mod.exports._typeHints = typeHints
    end
    -- the stat chips by the battle's HP boxes (src/stat_hints.lua), option stat_hints
    if StatHints then
      local hintsOn, hintsSmooth = true, true
      local hints
      local function readHints()
        hintsOn = opt("stat_hints", true) ~= false
        hintsSmooth = opt("stat_hints_look", "smooth") ~= "pixel"
      end
      readHints()
      mod.events:on("mod.options_changed", function(ev)
        if type(ev) == "table" and ev.mod == mod.id
          and (ev.key == "stat_hints" or ev.key == "stat_hints_look") then
          readHints()
          if hints and hints.resetHi then hints.resetHi() end
        end
      end)
      -- option stat_hints_look: "smooth" draws the chips at window resolution from render.hud (placed
      -- by WoobleView's uiMap when it moved the UI, else by the Renderer's own UI blits), "pixel" on
      -- the game's pixels
      local view
      local function wooble()
        if view == nil then
          local okF, found = pcall(function() return type(mod.find) == "function" and mod.find("gen3-hd-sprites") or nil end)
          view = okF and type(found) == "table" and type(found.exports) == "table" and found.exports or false
        end
        return view or nil
      end
      local okI, installed = pcall(StatHints.install, { require = require, log = mod.log,
        enabled = function() return hintsOn end, smooth = function() return hintsSmooth end,
        view = wooble, shape = BoxShape })
      hints = okI and installed or nil
      if type(hints) == "table" then hints.hint = typeHints and typeHints.forFoe or nil end
      if type(hints) == "table" and type(hints.hud) == "function" then
        -- render.hud draws the queued chips; held only while there are some (from the first chip
        -- queued to the first frame with none: src/hook_slot.lua)
        local function hud(nxt, game, viewport)
          local had = (StatHints.queued()) > 0
          pcall(hints.hud)
          local r = nxt(game, viewport)
          if not had and hints.hudSlot then hints.hudSlot:off() end
          return r
        end
        if HookSlot then
          hints.hudSlot = HookSlot.new(mod, "render.hud", hud)
          hints.wantHud = function() hints.hudSlot:on() end
        else
          mod.hooks:wrap("render.hud", hud)
        end
      end
    end
    -- OmniUI (optional): its overlay hides the HP boxes and redraws the Summary, so the badges,
    -- chips and Dynamax marks go through its API (src/omni.lua); it has loaded by game.ready
    if OmniBridge then
      local okO, err = pcall(function()
        local found = type(mod.find) == "function" and mod.find("omni_ui") or nil
        local api = type(found) == "table" and found.exports or nil
        if type(api) == "table" and OmniBridge.install(api, { require = require, log = mod.log,
            colors = TypeBadges and TypeBadges.COLORS, chips = StatHints, dynamax = Dynamax,
            hint = typeHints }) then
          mod.log:info("OmniUI: type badges, Stat Hints and the Dynamax tab on its screens")
        end
      end)
      if not okO then mod.log:warn("OmniUI hookup failed: %s", tostring(err)) end
    end
    -- what an HP box says, for a mod that draws the battle's boxes itself (WoobOS's Battle UI, which
    -- never calls the game's: the badges, chips and marks here aren't drawn then). Each nil for nothing
    -- to show, its option off too; a returned table is used again: read it, never keep it
    if GearBridge and GearBridge.reader then
      local okR, read = pcall(GearBridge.reader, { require = require, chips = StatHints })
      if okR and read then
        local function safe(fn)
          return function(b)
            local ok, v = pcall(fn, b)
            return ok and v or nil
          end
        end
        mod.exports.battleHud = { api = 1, types = safe(read.types), mark = safe(read.mark), chips = safe(read.chips),
          zPower = safe(function(b) return Gimmicks ~= nil and Gimmicks.zShownOn(b) end) }
      end
    end
    -- Kanto Gear (optional; its battleUi API, api 1, from 4.8.0): its GEAR / FULL GEAR battle view draws move
    -- cards and HP cards of its own, so the button, Z-Moves, badges, chips and type hints go through
    -- that API (src/gear.lua); a Gear without the API is left alone
    if GearBridge then
      local okK, err = pcall(function()
        local found = type(mod.find) == "function" and mod.find("kanto_gear") or nil
        local exports = type(found) == "table" and found.exports or nil
        local api = type(exports) == "table" and exports.battleUi or nil
        if type(api) == "table" and api.api == 1 and GearBridge.install(api, { require = require,
            log = mod.log, chips = StatHints, hint = typeHints }) then
          mod.log:info("Kanto Gear: the battle button, Z-Moves, type badges, Stat Hints and type hints in its battle view")
        end
      end)
      if not okK then mod.log:warn("Kanto Gear hookup failed: %s", tostring(err)) end
    end
    -- last of all (battleGimmicks, above)
    battleGimmicks()
  end
  -- Priority 1: before every game.ready listener at the default priority. A mod that snapshots
  -- game data on game.ready (Kanto Gear builds its species, move and type-name tables then,
  -- over 1..Dex.NATIONAL_MAX) must already see everything this mod changes: the National Dex
  -- repairs, the new moves' names, the Fairy type (Types.ID.FAIRY) and the real abilities.
  -- Gen3Compat applied the registries and registered its reload hook while mods loaded, before
  -- game.ready, so nothing here waits on it; a later reload is repaired by the hooks these
  -- installs register.
  mod.events:on("game.ready", function(ev)
    fixups.install(ev and ev.game or mod.game)
    -- "frlg" | "rse" | "rs" | nil: the screens patched below differ by family
    local family = gameFamily()
    installMoves(family)
    installBattle()
    installTypesAndDex(family, ev and ev.game or mod.game)
    installItemsAndForms()
    installBattleScreens(family)
  end, 1)

  -- art providers are asked about forms too, by their own id and slot
  local everySpecies = {}
  for _, r in ipairs(registered) do everySpecies[#everySpecies + 1] = r end
  for _, r in ipairs(registeredForms) do everySpecies[#everySpecies + 1] = r end
  local art = Art.install(mod, everySpecies)
  -- the options' schema (options.lua): each option's default, read through opt() above
  local okOptions, optionsSource = pcall(function() return mod:read("options.lua") end)
  if okOptions and optionsSource then
    local chunk = load(optionsSource, "@" .. mod.path .. "/options.lua")
    local okSchema, schema = pcall(chunk or function() end)
    if okSchema and type(schema) == "table" then
      pcall(function() mod.options:define(schema) end)
      -- a WOOBLEDEX row on the game's own OPTIONS menu, opening these settings (src/options_row.lua)
      local OptionsRow = not inEditor and loadSibling(mod, "src/options_row.lua") or nil
      if OptionsRow then
        local okRow, errRow = pcall(OptionsRow.install, mod, { generation = 3, count = #schema })
        if not okRow then mod.log:warn("WOOBLEDEX options row is off: %s", tostring(errRow)) end
      end
    end
  end
  -- what each species' evolutions count: slot -> { recoil, uses, steps, coins } (src/counters.lua)
  local needs = {}
  local function collect(slot, step)
    local when = step.when
    if not (slot and when) then return end
    if when.recoil or when.uses or when.steps or when.coins or when.crits then
      local need = needs[slot] or {}
      need.recoil, need.uses = when.recoil or need.recoil, when.uses or need.uses
      need.steps, need.coins = when.steps or need.steps, when.coins or need.coins
      need.crits = when.crits or need.crits
      needs[slot] = need
    end
  end
  for _, r in ipairs(everySpecies) do
    for _, step in ipairs(r.evolutions or {}) do collect(r.slot, step) end
  end
  for _, b in ipairs(bridges) do collect(b.sourceSlot, b) end
  Counters.install(mod, needs)
  ConditionalEvos.install(mod, everySpecies, Species.itemIndex(mod), {
    bridges = bridges,
    isNight = function(session) return Clock.isNight(session, clockSource()) end,
    isDusk = function(session) return Clock.isDusk(session, clockSource()) end,
  })
  -- day/night friendship and the Dawn Stone gender pair through the engine's evolution_methods
  -- (native-method overrides: the rows stay numeric for every reader)
  ConditionalEvos.registerMethods(mod, {
    isNight = function(session) return Clock.isNight(session, clockSource()) end, log = mod.log,
    itemIndex = Species.itemIndex(mod),
  })
  ConditionalEvos.installItemGender(bridges)
  -- the Bigger PC option (src/big_pc.lua): the box count is set now, while mods load, so a
  -- Continue already restores 40 boxes; boxes 15-40 travel in this mod's save data
  if BigPc and not inEditor then
    local okPc, pcErr = pcall(BigPc.installGame, { mod = mod, require = require, log = mod.log, enabled = bigPcOn })
    if not okPc then mod.log:warn("bigger PC is off: %s", tostring(pcErr)) end
  end
  -- the Bigger Bag option (src/bigger_bag.lua): more room in the Bag's pockets and the PC's item
  -- storage, set now so a Continue already loads every item; follows the option when it changes
  local BiggerBag = not inEditor and loadSibling(mod, "src/bigger_bag.lua") or nil
  if BiggerBag then
    local okBag, refreshBag = pcall(BiggerBag.install, { require = require, log = mod.log,
      enabled = function() return opt("bigger_bag", true) ~= false end })
    if not okBag then mod.log:warn("bigger bag is off: %s", tostring(refreshBag)) end
    if okBag and refreshBag then
      mod.events:on("mod.options_changed", function(ev)
        if type(ev) == "table" and ev.mod == mod.id and ev.key == "bigger_bag" then pcall(refreshBag) end
      end)
    end
  end
  -- the vending machines (src/vending.lua): their sprites now, while mods load; placed on entering
  -- their map; not in the save editor
  if makeVending and makeVendingScreen and not inEditor then
    local okV, vErr = pcall(function()
      local V = makeVending(mod, { require = require, log = mod.log, screen = makeVendingScreen, hookSlot = HookSlot,
        data = read("data/vending.lua") or {}, tms = tmRows, moves = moveRows,
        itemIndex = Species.itemIndex(mod), game = currentGame })
      V.registerSprites()
      V.install()
      mod.exports._vending = V
    end)
    if not okV then mod.log:warn("the vending machines are off: %s", tostring(vErr)) end
  end

  -- the overworld by time of day (src/day_night.lua, the "Day & Night" option): SuperVoxel69's
  -- hours, blended through the day, from the same clock as the evolutions (as an hour with its
  -- minutes); outdoors decided on entering an area; not in the save editor
  if DayNight and not inEditor then
    local function dayNightOn() return opt("day_night", true) ~= false end
    local function hoursNow()
      local okR, Runtime = pcall(require, "src.core.game3.runtime")
      local session = okR and Runtime.getSession and Runtime.getSession() or nil
      return Clock.exactHours(session, clockSource())
    end
    local installed = false
    mod.events:on("game.ready", function()
      local okD, errD = pcall(function()
        installed = DayNight.install({ require = require, log = mod.log, enabled = dayNightOn, hours = hoursNow })
      end)
      if not okD then mod.log:warn("day & night is off: %s", tostring(errD)) end
    end, -100)
    local function refresh(ev) if installed then pcall(DayNight.refresh, ev) end end
    mod.events:on("map.entered", refresh)
    mod.events:on("map.reloaded", function() refresh(nil) end)
    mod.events:on("save.loaded", function() refresh(nil) end)
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id and (ev.key == "day_night" or ev.key == "clock_source") then
        refresh(nil)
      end
    end)
    -- Papermon draws the whole field itself (Day & Night leaves such a world alone) and takes the
    -- hour from any mod through its exports.timeOfDay (api 1): ours, while Day & Night is on. It
    -- grades its field on the same hours. Asked once every mod has run, since it may load after us
    mod.events:on("mods.loaded", function()
      local okP, err = pcall(function()
        local found = type(mod.find) == "function" and mod.find("papermon") or nil
        local api = type(found) == "table" and type(found.exports) == "table" and found.exports.timeOfDay or nil
        if type(api) == "table" and api.api == 1 and type(api.register) == "function" then
          api.register(mod.id, function()
            if not dayNightOn() then return nil end
            return hoursNow()
          end)
          mod.log:info("Papermon: its field follows Day & Night's clock")
        end
      end)
      if not okP then mod.log:warn("Papermon hookup failed: %s", tostring(err)) end
    end)
  end
  Api(mod, { species = registered, forms = registeredForms, bridges = bridges, art = art, dexPatch = DexPatch,
    moves = registeredMoves, dynamax = Dynamax, moveField = MoveField, moreAbilities = MoreAbilities,
    -- (for a Pokedex of another mod's that opens in place of the game's: Register Owned as before the
    -- game's, and the FORMS page's names)
    registerOwned = function(session)
      if opt("register_owned", true) == false then return 0 end
      return DexSync.sync(session)
    end,
    formLabel = DexForms and DexForms.label or nil })
  -- mod.exports.artHeightOf / artHeights: each sprite's measured height, for height charts
  local ArtHeights = loadSibling(mod, "src/art_heights.lua")
  if ArtHeights then pcall(ArtHeights, mod, { read = read }) end
  -- optional: WoobleDex's achievements in Recomp Achievements (src/achievements.lua), counted from
  -- the session's Pokedex (keyed by species slot; a form has a slot of its own)
  local Achievements = not inEditor and loadSibling(mod, "src/achievements.lua") or nil
  local achievementRows = Achievements and read("data/achievements.lua")
  if Achievements and achievementRows then
    local okA, errA = pcall(Achievements.install, mod, { data = achievementRows, species = registered,
      forms = registeredForms, reader = pokedexReader, log = mod.log })
    if not okA then mod.log:warn("achievements are off: %s", tostring(errA)) end
  end
  -- (form changes, for this mod's own tests and drivers)
  mod.exports._forms = FormChanges
  mod.exports._formsBattle = FormBattle
  mod.exports._gimmicks = Gimmicks
  -- exports.gimmicks (src/gimmicks/api.lua): a Pokemon's Tera Type (and setting it), the Mega /
  -- Primal / Ultra Burst form its held item allows, the Z-Move a move becomes, the items. Answers
  -- once the game is up (the rules are made on game.ready).
  local GimmickApi = Gimmicks and gimmickData and loadSibling(mod, "src/gimmicks/api.lua") or nil
  if GimmickApi then
    mod.exports.gimmicks = GimmickApi.new({ data = gimmickData, Core = GimmickCore, bag = mod.id,
      core = function() return Gimmicks._state.core end,
      subject = function(mon) return { species = mon.species, mon = mon } end,
      teraTypeOf = function(mon) return Gimmicks.teraTypeOf(mon) end,
      facts = function(move) return Gimmicks.factsOf(move) end,
      changed = function(st, b) return Gimmicks.changedOf(st, b) end,
      foeAllowed = function(kind) return Gimmicks.foeAllowed(kind) end,
      setPlanner = function(fn) return Gimmicks.setPlanner(fn) end,
      moveId = function(num)
        local index = Gimmicks._state.moveIndex
        return index and index(num) or nil
      end })
  end
  mod.exports._formsFx = FormFx
  mod.exports._hiddenAbility = HiddenAbility
  mod.exports._training = Training
  -- For another mod's screens (a party screen, a summary):
  --   exports.forms.usable(item, mon) -> true | false, nil when the item is not a form item
  --   exports.forms.note(mon, short) -> "5 DAYS LEFT" | "WITH RESHIRAM" | nil
  if FormChanges then
    mod.exports.forms = {
      usable = function(item, mon)
        local able = FormChanges.ableWith(item, mon)
        if able == nil and Training then able = Training.ableWith(item, mon) end
        return able
      end,
      note = function(mon, short)
        local F = FormChanges.forms and FormChanges.forms()
        return F and F.noteText and F.noteText(mon, short) or nil
      end,
    }
    -- For another mod that shows a wild Pokemon before its battle: the species number it will be there
    -- (data/form_looks.lua), the same number where its personality changes nothing.
    mod.exports.lookOf = function(species, personality)
      local F, p = FormChanges.forms and FormChanges.forms(), tonumber(personality)
      if not (F and p) then return species end
      local ok, look = pcall(F.born, species, { species = species, personality = p })
      return ok and look or species
    end
  end
  -- The Shiny Charm's extra tries for a wild Pokemon, 0 without it. A mod that rolls its own as it shows one
  -- adds them there and starts the battle with shinyRolled = true on the encounter: no second roll here.
  mod.exports.shinyTries = function()
    local charms = Training and Training.charms
    return charms and charms.shinyTries() or 0
  end
  -- For another mod that hands out a Pokemon (a prize): its hidden ability, or Battle Bond on a
  -- Greninja, set on the Pokemon's own table before or after it is given.
  --   exports.abilities.patch(mon) -> done, line        the Ability Patch's toggle
  --   exports.abilities.giveBattleBond(mon) -> done     Battle Bond ON (a Greninja; idempotent)
  --   exports.abilities.hasBattleBond(mon) / hasHidden(mon)
  if HiddenAbility then
    mod.exports.abilities = {
      patch = function(mon) return HiddenAbility.toggle(mon) end,
      hasHidden = function(mon) return HiddenAbility.has(mon) end,
      -- (Battle Bond is its ability now: its hidden ability is Battle Bond, and is switched on)
      hasBattleBond = function(mon) return HiddenAbility.hasSpecial(mon, "battle-bond") and HiddenAbility.has(mon) end,
      -- (its hidden ability becomes Battle Bond, switched on)
      giveBattleBond = function(mon)
        if not HiddenAbility.hasSpecial(mon, "battle-bond") then
          return (HiddenAbility.giveSpecial(mon, "battle-bond")) == true
        end
        if not HiddenAbility.has(mon) then HiddenAbility.toggle(mon) end
        return true
      end,
    }
  end
  -- the Exp. Candies' item indexes, for a mod that gives them (Dynamax Raids): { EXP_CANDY_XS = 950, ... }
  if ExpCandies then mod.exports.expCandies = ExpCandies.ids end
  -- the CLOCK SOURCE option, "game" | "device", for a mod whose days follow the same clock (Galar
  -- Rising's dens): another mod's options are not readable through the mod API
  mod.exports.clockSource = clockSource
end

return function(mod)
  -- HeartGold and SoulSilver (beta): their own path (src/gen4/main.lua), on mod API 3
  if mod.generation == 4 then
    local Gen4 = loadSibling(mod, "src/gen4/main.lua")
    if Gen4 then return Gen4(mod, loadSibling) end
    return
  end
  -- Black and White (beta): theirs is src/gen5/main.lua
  if mod.generation == 5 then
    local Gen5 = loadSibling(mod, "src/gen5/main.lua")
    if Gen5 then return Gen5(mod, loadSibling) end
    return
  end
  -- Red to Emerald: API 3, with the few services it can't carry named in src/api3.lua
  local Api3 = loadSibling(mod, "src/api3.lua")
  if not Api3 then return end
  local wooble, why = Api3.new(mod, require)
  if not wooble then error("WoobleDex cannot run on this engine version: " .. tostring(why), 0) end
  main(wooble)
end
