-- Form changes on FireRed, LeafGreen, Ruby, Sapphire and Emerald (src/forms/core.lua has the
-- rules; data/form_changes.lua lists them): the game's side.
--
--   G.register(opts)  while mods load: the form items (the Gracidea), with their Bag use
--   G.install(opts)   on game.ready: what turns a form back
--   G.icons()         { [item index] = Image } for src/item_art.lua
--   G.forms()         the core, for this game
--
-- A kept form is the Pokemon's species slot, so nothing of ours is saved with it. What ends it:
--   the PC      Storage.fullHealMon, which every way into a box calls (deposit, a drag, a caught
--               Pokemon sent to the PC), counted only while one of Storage's own calls runs: the
--               Hall of Fame heals the PARTY through the same function
--   Day Care    Daycare.boxify (both Day Cares store through it)
--   night       checked on entering a map, loading, after a battle, and every few steps while a
--               form that minds the night is in the party (no engine has a clock event)
--   a status    the same checks outside a battle; in one, after each action (src/forms/battle_gen3.lua)
--   saving      a sweep of the boxes, so a way into the PC these wraps miss still saves the base
local G = {}

local STEP_EVERY = 8          -- steps between night checks while a form is watched
local state = { items = {}, byIndex = {} }

local function req(require, name)
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

local function session(require)
  local Runtime = req(require, "src.core.game3.runtime")
  local ok, s = pcall(function() return Runtime and Runtime.getSession and Runtime.getSession() end)
  return ok and type(s) == "table" and s or nil
end

-- the Pokemon becomes that species: an evolution's steps without its Pokedex entry, rename,
-- Shedinja and event (a form shares its base's name, so the name stays as it is)
function G.setSpecies(require, mon, slot)
  local Pokemon = req(require, "src.core.game3.pokemon")
  slot = tonumber(slot)
  if not (Pokemon and slot and type(mon) == "table") then return false end
  local oldMax = tonumber(mon.maxHp) or 1
  local oldHp = tonumber(mon.hp) or oldMax
  mon.species, mon.speciesId = slot, slot
  if Pokemon.tagNumbering then pcall(Pokemon.tagNumbering, mon, Pokemon.NUMBERING_INTERNAL) end
  local pair = Pokemon.abilities(slot)
  local num = tonumber(mon.abilityNum)
  local ability = num and pair[num + 1]
  if not ability or ability == 0 then ability = Pokemon.abilityId(slot, mon.personality) end
  mon.ability, mon.abilityId = ability, ability
  -- (a Pokemon an Ability Patch was used on keeps a hidden ability: the new species' own)
  local Hd = state.opts and state.opts.hidden
  if Hd and Hd.apply then pcall(Hd.apply, mon) end
  Pokemon.applyStats(mon)
  local newMax = tonumber(mon.maxHp) or oldMax
  mon.hp = oldHp > 0 and math.min(newMax, oldHp + math.max(0, newMax - oldMax)) or 0
  return true
end

-- today as a day count (the device's date; only differences matter)
function G.day(require)
  local Rtc = req(require, "src.core.game3.rtc")
  local ok, info = pcall(function() return Rtc and Rtc.hostInfo and Rtc.hostInfo(nil) end)
  if ok and type(info) == "table" then
    local y, m, d = tonumber(info.year) or 0, tonumber(info.month) or 1, tonumber(info.day) or 1
    -- days since 2000-03-01 (the civil-date count; exact across months and leap years)
    y = y + 2000
    if m <= 2 then y, m = y - 1, m + 12 end
    return 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
      + math.floor((153 * (m - 3) + 2) / 5) + d
  end
  return 0
end

-- the season: a season a month, as the games that have them count (January is spring)
local SEASONS = { "spring", "summer", "autumn", "winter" }
function G.season(require)
  local Rtc = req(require, "src.core.game3.rtc")
  local ok, info = pcall(function() return Rtc and Rtc.hostInfo and Rtc.hostInfo(nil) end)
  local month = ok and type(info) == "table" and tonumber(info.month) or 1
  return SEASONS[(month - 1) % 4 + 1]
end

local STATUS_BITS = { { 0x20, "FRZ" }, { 0x10, "BRN" }, { 0x40, "PAR" }, { 0x08, "PSN" }, { 0x80, "PSN" } }
function G.statusOf(mon)
  local s = mon and mon.status
  if type(s) == "string" then
    s = s:upper()
    return s == "TOX" and "PSN" or (s ~= "" and s or nil)
  end
  s = tonumber(s)
  if not s or s == 0 then return nil end
  for _, row in ipairs(STATUS_BITS) do
    if s % (row[1] * 2) >= row[1] then return row[2] end
  end
  return s % 8 ~= 0 and "SLP" or nil
end

-- opts: { require, core = src/forms/core.lua, data = data/form_changes.lua, slots = { [id] = slot },
--         isNight = function(session), log }
function G.forms()
  if state.F then return state.F end
  local opts = state.opts
  if not opts then return nil end
  local require = opts.require
  local Pokemon = req(require, "src.core.game3.pokemon")
  local host = {
    keyOf = function(id)
      local slot = opts.slots and opts.slots[id]
      if not slot and Pokemon and Pokemon.speciesFromName then
        local ok, s = pcall(Pokemon.speciesFromName, id)
        slot = ok and tonumber(s) or nil
      end
      return slot
    end,
    speciesOf = function(mon)
      return Pokemon and Pokemon.speciesOf and Pokemon.speciesOf(mon) or tonumber(mon.species or mon.speciesId)
    end,
    setSpecies = function(mon, slot) return G.setSpecies(require, mon, slot) end,
    status = G.statusOf,
    -- what it holds, as the slug a rule names: the rules' items looked up in the running game's
    -- item registry (ours, or another mod's item of that name)
    held = function(mon)
      local item = tonumber(mon.item or mon.heldItem) or 0
      if item <= 0 then return nil end
      if not state.heldSlug then
        state.heldSlug = {}
        for _, r in ipairs(opts.data.rules or {}) do
          local held = r.change and r.change.held
          for _, slug in ipairs(type(held) == "table" and held or { held }) do
            local index = opts.itemIndex and opts.itemIndex(slug)
            if index then state.heldSlug[index] = slug end
          end
        end
      end
      return state.heldSlug[item]
    end,
    -- its moves, by National move number
    knows = function(mon, n)
      local id = opts.moveIndex and opts.moveIndex(n)
      return id ~= nil and Pokemon.knowsMove(mon, id) == true
    end,
    learn = function(mon, n)
      local id = opts.moveIndex and opts.moveIndex(n)
      return id ~= nil and (Pokemon.teachMove(mon, id)) == true
    end,
    forget = function(mon, n)
      local id = opts.moveIndex and opts.moveIndex(n)
      local MoveLearn = req(require, "src.core.game3.move_learn")
      if not (id and MoveLearn) then return false end
      for i = 1, 4 do
        if Pokemon.moveIdAt(mon, i) == id then return MoveLearn.forgetMove(mon, i - 1) == true end
      end
      return false
    end,
    replace = function(mon, from, to)
      local a, b = opts.moveIndex and opts.moveIndex(from), opts.moveIndex and opts.moveIndex(to)
      if not (a and b) then return false end
      for i = 1, 4 do
        if Pokemon.moveIdAt(mon, i) == a then
          -- (not Pokemon.replaceMove: it refuses an HM move, and none of these is one)
          mon.moves[i] = b
          local row = Pokemon.battleMove and Pokemon.battleMove(b)
          local pp = row and tonumber(row.pp) or 5
          mon.pp = mon.pp or {}
          mon.maxPp = mon.maxPp or {}
          mon.pp[i], mon.maxPp[i] = pp, pp
          return true
        end
      end
      return false
    end,
    moveCount = function(mon)
      local n = 0
      for i = 1, 4 do
        local id = Pokemon.moveIdAt(mon, i)
        if id and id > 0 then n = n + 1 end
      end
      return n
    end,
    -- the engine's mod bag on the Pokemon: saved with it, kept through the PC
    bag = function(mon, create)
      if type(mon.extra) ~= "table" then
        if not create then return nil end
        mon.extra = {}
      end
      local bag = mon.extra.national_dex_gen3
      if type(bag) ~= "table" and create then
        bag = {}
        mon.extra.national_dex_gen3 = bag
      end
      return type(bag) == "table" and bag or nil
    end,
    day = function() return G.day(require) end,
    season = function() return G.season(require) end,
    partyMax = 6,
    isNight = function() return opts.isNight(session(require)) == true end,
    name = function(mon)
      local ok, n = pcall(function() return Pokemon.displayMonName(mon) end)
      return ok and n or "It"
    end,
    -- the Pokedex knows the form once the Pokemon has been it (src/fixups.lua marks its base too)
    changed = function(_, rule, toForm)
      local s = session(require)
      local Dex = req(require, "src.core.game3.dex")
      if not (toForm and s and type(s.dex) == "table" and Dex) then return end
      pcall(Dex.setSeen, s.dex, rule.formKey)
      pcall(Dex.setCaught, s.dex, rule.formKey)
    end,
    -- the looks (data/form_looks.lua): its own personality decides them
    personality = function(mon) return tonumber(mon.personality) or 0 end,
    female = function(mon, ratio) return (tonumber(mon.personality) or 0) % 256 < ratio end,
    -- (a look one of the player's own takes is caught; a wild one's is seen as it comes in)
    looked = function(mon, slot)
      if not state.ownLook then return end
      local s = session(require)
      local Dex = req(require, "src.core.game3.dex")
      if not (s and type(s.dex) == "table" and Dex) then return end
      pcall(Dex.setSeen, s.dex, slot)
      pcall(Dex.setCaught, s.dex, slot)
    end,
  }
  state.F = opts.core.new(opts.data, host, opts.looks)
  return state.F
end

-- The change's effect over the screen (src/forms/fx_gen3.lua X.scene), for a change the player
-- made outside a battle. -> true when it plays
function G.playScene(was, now, mon, cry, text)
  local X, F = state.opts and state.opts.fx, G.forms()
  if not (X and X.scene and F and was and now) or was == now then return false end
  local rule, toForm = F.byForm[now], true
  if not rule then rule, toForm = F.byForm[was], false end
  if not rule then return false end
  local Pokemon = req(state.opts.require, "src.core.game3.pokemon")
  local shiny = false
  if Pokemon and Pokemon.isShiny then
    local okS, s = pcall(Pokemon.isShiny, mon)
    shiny = okS and s and true or false
  end
  -- (text false: no line of the scene's own)
  if text == nil then
    local okT, line = pcall(F.line, rule, toForm, mon)
    text = okT and line or nil
  end
  local ok, played = pcall(X.scene, was, now, rule, toForm, { shiny = shiny, cry = cry, text = text or nil })
  return ok and played == true
end

-- The list an item with `choose` shows for this Pokemon (the Rotom Catalog's appliances, the Trim
-- Kit's trims), where the game can show one. The pick is made when the player chooses, with its
-- scene. -> opened, the line the item's own message shows meanwhile
function G.chooseForm(mon, slug)
  local X, F = state.opts and state.opts.fx, G.forms()
  local it = F and F.items[slug]
  local spec = it and it.choose
  local choices = spec and X and X.choose and F.choices(mon, slug)
  if not choices then return false end
  local require = state.opts.require
  local options = {}
  for _, c in ipairs(choices) do
    options[#options + 1] = { label = c.rule and (c.rule.label or c.rule.form) or spec.base or "Its own form",
      note = c.rule and c.rule.note or spec.baseNote, current = c.current, rule = c.rule, page = c.rule and c.rule.page or spec.basePage,
      key = c.rule and c.rule.formKey or F.baseKeyOf(mon) }
  end
  local shiny = false
  do
    local Pokemon = req(require, "src.core.game3.pokemon")
    if Pokemon and Pokemon.isShiny then
      local okS, s = pcall(Pokemon.isShiny, mon)
      shiny = okS and s and true or false
    end
  end
  local ok, opened = pcall(X.choose, { title = spec.title, style = spec.style, heading = spec.heading,
    kicker = spec.kicker, folio = spec.folio, shiny = shiny, mon = mon, options = options, onPick = function(o)
    if not o or o.current then return end
    local Pokemon = req(require, "src.core.game3.pokemon")
    local was = Pokemon and Pokemon.speciesOf(mon)
    local done, text, rule, toForm = F.choose(mon, slug, o.rule)
    if not done then return end
    state.watch = true
    G.refreshParty(require)
    local now = Pokemon and Pokemon.speciesOf(mon)
    if not G.playScene(was, now, mon, now, text) then
      local Audio = req(require, "src.core.game3.audio")
      if Audio and Audio.playCry then pcall(Audio.playCry, toForm and rule.formKey or rule.baseKey) end
    end
  end })
  return ok and opened == true, spec.prompt or (it.name .. "...")
end

local function useOf(item, require)
  return function(ctx)
    local F = G.forms()
    local mon = ctx and ctx.target
    if not (F and type(mon) == "table") then return "failed", { state.opts.core.NO_EFFECT } end
    local s = session(require)
    local Pokemon = req(require, "src.core.game3.pokemon")
    local was = Pokemon and Pokemon.speciesOf(mon)
    -- an item that steps through forms (the Rotom Catalog, the Grooming Clippers): a list to choose from
    local opened, prompt = G.chooseForm(mon, item.slug)
    if opened then return "kept", { prompt } end
    local ok, text, rule, toForm = F.use(mon, item.slug, { party = s and s.party })
    if not ok then return "failed", { text } end
    state.watch = true
    -- the party's icons (a fusion changes who is in it) and the cry are the new form's
    G.refreshParty(require)
    local now = Pokemon and Pokemon.speciesOf(mon)
    -- (the change's effect over the screen plays the cry itself, as the picture changes. With the
    -- party screen up, the screen's own message carries the line once the effect is over: the
    -- scene shows none of its own, so it is not there twice)
    local PM = req(require, "src.ui.game3.party_menu")
    local okO, partyUp = pcall(function() return PM and PM.isOpen and PM.isOpen() end)
    if not G.playScene(was, now, mon, now, not (okO and partyUp) and text or false) then
      local Audio = req(require, "src.core.game3.audio")
      if Audio and Audio.playCry then pcall(Audio.playCry, toForm and rule.formKey or rule.baseKey) end
    end
    return (rule.change.keep and "kept" or "consumed"), { text }
  end
end

-- the form items, while mods load. -> how many
function G.register(opts)
  state.opts, state.F = opts, nil
  state.items, state.byIndex = {}, {}
  local mod = opts.mod
  local items, effects = mod.content and mod.content.items, mod.content and mod.content.item_effects
  if not items then return 0 end
  local n = 0
  -- the Ability Patch (registered with the form items): the hidden ability, or its own back
  local function patchUse(ctx)
    local Hd = opts.hidden
    local mon = ctx and ctx.target
    local done, line
    if Hd and type(mon) == "table" then done, line = Hd.toggle(mon) end
    if not done then return "failed", { opts.core.NO_EFFECT } end
    return "consumed", { line }
  end
  -- an item that puts an ability no species has on a Pokemon (Ash's Cap: Battle Bond)
  local function specialUse(it)
    return function(ctx)
      local Hd = opts.hidden
      local mon = ctx and ctx.target
      local done, line
      if Hd and Hd.giveSpecial and type(mon) == "table" then done, line = Hd.giveSpecial(mon, it.special.ability) end
      if not done then return "failed", { opts.core.NO_EFFECT } end
      return "consumed", { line }
    end
  end
  for _, it in ipairs(opts.data.items or {}) do
    local use = it.patch and patchUse or (it.special and specialUse(it)) or useOf(it, opts.require)
    local okE = effects and pcall(function()
      effects:register(it.id, { use = use, needsTarget = true, field = true, battle = false })
    end)
    local ok, err = pcall(function()
      items:register(it.id, { id = it.id, name = it.name, index = it.index, price = it.price or 0,
        pocket = "ITEMS", description = it.description, effect = okE and it.id or nil })
    end)
    if ok then
      n = n + 1
      state.items[#state.items + 1] = it
      state.byIndex[it.index] = it
    elseif opts.log then
      opts.log:warn("%s not registered: %s", it.id, tostring(err))
    end
  end
  return n
end

-- the Bag icons: cells of assets/items/forms.png, 24 x 24 each, left to right
function G.icons()
  if state.iconSet then return state.iconSet end
  local out = {}
  state.iconSet = out
  local opts = state.opts
  if not (opts and love and love.image and love.graphics) then return out end
  local ok, sheet = pcall(love.image.newImageData, opts.mod.path .. "/assets/items/forms.png")
  if not (ok and sheet) then
    if opts.log then opts.log:warn("could not load assets/items/forms.png: %s", tostring(sheet)) end
    return out
  end
  for _, it in ipairs(state.items) do
    local cell = tonumber(it.icon)
    if cell and (cell + 1) * 24 <= sheet:getWidth() then
      local okI, img = pcall(function()
        local data = love.image.newImageData(24, 24)
        data:paste(sheet, 0, 0, cell * 24, 0, 24, 24)
        local image = love.graphics.newImage(data)
        image:setFilter("nearest", "nearest")
        return image
      end)
      if okI then out[it.index] = img end
    end
  end
  return out
end

-- The party screen's icons, rebuilt for the new form, only while that screen is up: the engine's
-- reload makes the screen's ball and icon sprites whether it is open or not, and made with it
-- closed they stay on screen over whatever comes next.
local function refreshParty(require)
  local PM = req(require, "src.ui.game3.party_menu")
  if not (PM and PM.reloadSprites and PM.isOpen) then return end
  local ok, open = pcall(PM.isOpen)
  if ok and open then pcall(PM.reloadSprites) end
end
G.refreshParty = refreshParty

-- one hub on the engine's modules: games switch in-process and mods reload, the wraps stay
local function hubOf(module)
  local hub = rawget(module, "__ndxForms")
  if not hub then
    hub = { depth = 0 }
    rawset(module, "__ndxForms", hub)
  end
  return hub
end

local function installStorage(require)
  local Storage = req(require, "src.core.game3.storage")
  if not Storage then return false end
  local hub = hubOf(Storage)
  hub.revert = function(mon)
    local F = G.forms()
    return F and F.revert(mon, "pc")
  end
  if hub.wrapped then return true end
  hub.wrapped = true
  -- Storage's own ways into a box; a heal while one runs is a Pokemon landing in the PC
  for _, name in ipairs({ "deposit", "moveMon", "placeHeldMon", "restoreHeldMon", "sendMonToPC", "depositCaught" }) do
    local orig = Storage[name]
    if type(orig) == "function" then
      Storage[name] = function(...)
        hub.depth = hub.depth + 1
        local out = { pcall(orig, ...) }
        hub.depth = hub.depth - 1
        if not out[1] then error(out[2], 0) end
        return unpack(out, 2, table.maxn(out))
      end
    end
  end
  -- an item taken from a Pokemon in a box changes the form that follows it, at once
  hub.sync = function(mon)
    local F = G.forms()
    return F and F.sync(mon)
  end
  local detach = Storage.detachHeldItem
  if type(detach) == "function" then
    Storage.detachHeldItem = function(s, mon, ...)
      local out = { detach(s, mon, ...) }
      if out[1] and hub.sync and type(mon) == "table" then pcall(hub.sync, mon) end
      return unpack(out, 1, table.maxn(out))
    end
  end
  -- one taken out of a box is checked as the party is (what it holds, the hour)
  hub.withdrawn = function() return G.tickParty() end
  local withdraw = Storage.withdraw
  if type(withdraw) == "function" then
    Storage.withdraw = function(...)
      local out = { withdraw(...) }
      if hub.withdrawn then pcall(hub.withdrawn) end
      return unpack(out, 1, table.maxn(out))
    end
  end
  -- a fused Pokemon released all the same (another mod's screen, a script): its partner is not
  -- lost with it, it goes to the PC
  hub.released = function(s, mon)
    local F = G.forms()
    local partner = F and F.fused(mon)
    if not partner then return end
    mon.extra.national_dex_gen3.fused = nil
    pcall(Storage.sendMonToPC, s, partner)
  end
  local release = Storage.releaseMon
  if type(release) == "function" then
    Storage.releaseMon = function(s, ...)
      local mon, why = release(s, ...)
      if type(mon) == "table" and hub.released then pcall(hub.released, s, mon) end
      return mon, why
    end
  end
  local heal = Storage.fullHealMon
  Storage.fullHealMon = function(mon, s, ...)
    -- (another caller with no game session, the launcher's box records, stores too)
    local storing = hub.depth > 0 or not (type(s) == "table" and s.party)
    if storing and hub.revert then pcall(hub.revert, mon) end
    return heal(mon, s, ...)
  end
  return true
end

local function installDaycare(require)
  local Daycare = req(require, "src.core.game3.daycare")
  if not (Daycare and type(Daycare.boxify) == "function") then return false end
  local hub = hubOf(Daycare)
  hub.revert = function(mon)
    local F = G.forms()
    return F and F.revert(mon, "daycare")
  end
  if hub.wrapped then return true end
  hub.wrapped = true
  local boxify = Daycare.boxify
  Daycare.boxify = function(s, mon, ...)
    if hub.revert then pcall(hub.revert, mon) end
    return boxify(s, mon, ...)
  end
  return true
end

-- A fused Pokemon does not leave the save without its partner: the PC refuses to release it and
-- a trade refuses it (a cable trade keeps none of what a mod stores with a Pokemon).
local function installFused(require)
  local function fused(mon)
    local F = G.forms()
    return F and F.fused(mon) ~= nil
  end
  local ReleaseSeq = req(require, "src.ui.game3.release_seq")
  if ReleaseSeq and type(ReleaseSeq.start) == "function" then
    local hub = hubOf(ReleaseSeq)
    hub.fused = fused
    if not hub.wrapped then
      hub.wrapped = true
      local start = ReleaseSeq.start
      ReleaseSeq.start = function(o, ...)
        if type(o) == "table" and hub.fused and hub.fused(o.mon) then
          -- (the PC's own message box, as when it refuses anything else)
          local UI = req(require, "src.ui.game3.box_storage_ui")
          if UI then
            UI._status = state.opts.core.FUSED_STAYS
            UI.mode = "message"
          end
          return false
        end
        return start(o, ...)
      end
    end
  end
  local Family = req(require, "src.core.game3.link.family")
  if Family and type(Family.canTradeSelectedMon) == "function" then
    local hub = hubOf(Family)
    hub.fused = fused
    if not hub.wrapped then
      hub.wrapped = true
      local can = Family.canTradeSelectedMon
      Family.canTradeSelectedMon = function(version, party, monIdx, ...)
        local mon = type(party) == "table" and party[(tonumber(monIdx) or -1) + 1]
        if mon and hub.fused and hub.fused(mon) then return Family.CANT_TRADE_INVALID_MON or 4 end
        return can(version, party, monIdx, ...)
      end
    end
  end
  return true
end

-- Giving or taking a held item changes a form that follows it (Giratina's Orb, a Plate) at once
local function installHeld(require)
  local ItemUse = req(require, "src.core.game3.item_use")
  if not ItemUse then return false end
  local hub = hubOf(ItemUse)
  -- (the party's species before the item moved, to show the change it made)
  hub.snap = function()
    local s, Pokemon = session(require), req(require, "src.core.game3.pokemon")
    local out = {}
    if s and Pokemon then
      for i, mon in ipairs(s.party or {}) do out[i] = { mon, Pokemon.speciesOf(mon) } end
    end
    return out
  end
  hub.sync = function(snap)
    -- (shown here, at once: not a change to tell the player about later)
    local F = G.forms()
    if F then pcall(F.mute, G.tickParty) else G.tickParty() end
    local Pokemon = req(require, "src.core.game3.pokemon")
    for _, row in ipairs(Pokemon and snap or {}) do
      local now = Pokemon.speciesOf(row[1])
      if now ~= row[2] then
        G.playScene(row[2], now, row[1], now)
        break
      end
    end
  end
  if hub.wrapped then return true end
  hub.wrapped = true
  for _, name in ipairs({ "giveHeld", "switchHeld", "giveToMon", "takeFromMon" }) do
    local orig = ItemUse[name]
    if type(orig) == "function" then
      ItemUse[name] = function(...)
        local okS, snap = pcall(hub.snap or function() end)
        local out = { orig(...) }
        if hub.sync then pcall(hub.sync, okS and snap or nil) end
        return unpack(out, 1, table.maxn(out))
      end
    end
  end
  return true
end

-- A form's own move (Rotom's Overheat, Dusk Mane's Sunsteel Strike) is only learned on changing
-- where a move slot is free. With four moves it is offered by the Move Reminder instead, for as
-- long as the Pokemon is in the form.
local function installReminder(require)
  local MoveLearn = req(require, "src.core.game3.move_learn")
  if not (MoveLearn and type(MoveLearn.relearnableMoves) == "function") then return false end
  local hub = hubOf(MoveLearn)
  hub.extra = function(mon, moves)
    local F = G.forms()
    local rule = F and F.formRule(mon)
    local id = rule and rule.learn and state.opts.moveIndex and state.opts.moveIndex(rule.learn)
    local Pokemon = req(require, "src.core.game3.pokemon")
    if not (id and Pokemon) or Pokemon.knowsMove(mon, id) then return end
    for _, mv in ipairs(moves) do if mv == id then return end end
    table.insert(moves, 1, id)
  end
  if hub.wrapped then return true end
  hub.wrapped = true
  local orig = MoveLearn.relearnableMoves
  MoveLearn.relearnableMoves = function(mon, ...)
    local moves = orig(mon, ...)
    if hub.extra and type(moves) == "table" and type(mon) == "table" then pcall(hub.extra, mon, moves) end
    return moves
  end
  return true
end

-- night and status, for the party (outside a battle)
function G.tickParty()
  local F = G.forms()
  local s = F and session(state.opts.require)
  if not (s and type(s.party) == "table") then state.watch = false; return 0 end
  state.ownLook = true
  local looked = F.lookAll(s.party)
  state.ownLook = nil
  local n = F.tickAll(s.party)
  -- a battle form with its own HP (Zygarde Complete) ends with the battle: the Pokemon's own max
  local Pokemon = req(state.opts.require, "src.core.game3.pokemon")
  for _, mon in pairs(s.party) do
    if type(mon) == "table" and Pokemon and F.battleHp(mon) then
      local hp = tonumber(mon.hp) or 0
      local okS = pcall(Pokemon.applyStats, mon)
      if okS then mon.hp = math.min(hp, tonumber(mon.maxHp) or hp) end
    end
  end
  state.watch = F.watching(s.party)
  if n + looked > 0 then refreshParty(state.opts.require) end
  return n
end

-- the boxes hold no form the PC ends, none only a battle makes, and the form each Pokemon's
-- held item decides (the safety net behind the wraps)
function G.sweepBoxes()
  local F = G.forms()
  local s = F and session(state.opts.require)
  local boxes = s and type(s.storage) == "table" and s.storage.boxes
  if type(boxes) ~= "table" then return 0 end
  local n = 0
  state.ownLook = true
  for _, box in pairs(boxes) do
    if type(box) == "table" then n = n + F.keep(box.mons) end
  end
  state.ownLook = nil
  return n
end

-- A wild Pokemon takes its look as the battle is made (data/form_looks.lua): the battle, the
-- Pokedex's seen mark and a catch all have it. Wild battles only (never a link partner's
-- Pokemon, nor a trainer's); the Pokemon the battle is handed is the one a catch keeps.
local function installWild(require)
  local State = req(require, "src.core.game3.battle.state")
  if not (State and type(State.new) == "function") then return false end
  local hub = rawget(State, "__ndxLooks")
  if not hub then
    hub = {}
    rawset(State, "__ndxLooks", hub)
    local orig = State.new
    State.new = function(o, ...)
      if type(o) == "table" and o.wild and hub.look then pcall(hub.look, o) end
      return orig(o, ...)
    end
  end
  hub.look = function(o)
    local F = G.forms()
    if not F then return end
    local done = {}
    for _, mon in pairs(type(o.foeParty) == "table" and o.foeParty or {}) do
      if type(mon) == "table" and not done[mon] then done[mon] = true; F.look(mon) end
    end
    if type(o.foeMon) == "table" and not done[o.foeMon] then F.look(o.foeMon) end
  end
  return true
end

-- A form that changed with nobody showing it (night fell, three days passed, it went into the PC
-- or the Day Care, what it holds at a save's load): the player is told, with the change's effect
-- and line, at their next step in the open (no battle, no menu, no message up). One after
-- another when there are several.
function G.tellChanges()
  local F = G.forms()
  if not F or #F.notices == 0 then return 0 end
  local require = state.opts.require
  local Battle, Hud = req(require, "src.core.game3.battle"), req(require, "src.ui.game3.hud")
  local Pokemon = req(require, "src.core.game3.pokemon")
  if not Pokemon or (Battle and Battle.isActive and Battle.isActive()) then return 0 end
  if Hud and Hud.isMenuOpen then
    local ok, open = pcall(Hud.isMenuOpen)
    if ok and open then return 0 end
  end
  local n = 0
  for _, note in ipairs(F.takeNotices()) do
    -- (still what it turned into: a second change since then is the one that is told)
    if Pokemon.speciesOf(note.mon) == note.now then
      local okT, line = pcall(F.line, note.rule, note.toForm, note.mon)
      if G.playScene(note.was, note.now, note.mon, note.now, okT and line or nil) then n = n + 1 end
    end
  end
  return n
end

-- After a battle, the Burmy that took part in it wear the ground it was fought on, as in the
-- games it comes from: one that stayed in the party keeps its cloak. Who was out is noted as
-- each battler is made (src/forms/battle_gen3.lua hub.sent, by party slot).
function G.cloakParty()
  local F = G.forms()
  local s = F and session(state.opts.require)
  local terrain = state.opts.terrain and state.opts.terrain()
  local Engine = req(state.opts.require, "src.core.game3.battle.engine")
  local hub = Engine and rawget(Engine, "__ndxFormsBattle")
  local sent = hub and hub.sent
  if hub then hub.sent = nil end
  if not (s and type(s.party) == "table" and terrain and sent) then return 0 end
  local n = 0
  for i, mon in ipairs(s.party) do
    if type(mon) == "table" and sent[i] and F.cloak(mon, terrain) then n = n + 1 end
  end
  if n > 0 then refreshParty(state.opts.require) end
  return n
end

-- A saved Pokemon in a form only a battle makes goes back to its base: the party and the Day
-- Care. Only where no battle can be running (a save loaded, a map entered).
function G.settleParty()
  local F = G.forms()
  local s = F and session(state.opts.require)
  if not (s and type(s.party) == "table") then return 0 end
  local n = F.settleAll(s.party)
  if n > 0 then refreshParty(state.opts.require) end
  return n
end

-- on game.ready (not in the save editor)
-- The party screen, opened to use one of these items, says ABLE / NOT ABLE by each Pokemon, as it
-- does for a TM: PartyMenu's own eligibility column (`_minigameEligible`, read only by the
-- screen's labels), set after its `show` when the item is ours.
function G.ableWith(item, mon)
  local it = item and (state.byIndex[tonumber(item) or -1])
  if not it then
    for _, row in ipairs(state.items or {}) do if row.id == item then it = row end end
  end
  if not it then return nil end
  local Hd = state.opts and state.opts.hidden
  if it.patch then return Hd ~= nil and Hd.canToggle ~= nil and Hd.canToggle(mon) == true end
  if it.special then return Hd ~= nil and Hd.canGive ~= nil and Hd.canGive(mon, it.special.ability) == true end
  local F = G.forms()
  if not F then return nil end
  local s = session(state.opts.require)
  return F.usable(mon, it.slug, { party = s and s.party }) == true
end

local function installAble(require)
  local PM = req(require, "src.ui.game3.party_menu")
  if not (PM and type(PM.show) == "function") then return false end
  local hub = PM.__ndxFormsAble
  if not hub then
    hub = {}
    PM.__ndxFormsAble = hub
    local show = PM.show
    PM.show = function(...)
      local a, b, c = show(...)
      if hub.ask and PM._minigameEligible == nil and PM._item ~= nil and not PM._battle
          and (PM.mode == "use") then
        local item = PM._item
        local ok, known = pcall(hub.ask, item, nil)
        if ok and known ~= nil then
          PM._minigameEligible = function(_, mon)
            local okA, able = pcall(hub.ask, item, mon)
            return okA and able == true
          end
        end
      end
      return a, b, c
    end
  end
  -- (asked with no Pokemon: is the item one of ours?)
  local T = state.opts.mod and state.opts.mod.exports and state.opts.mod.exports._training
  hub.ask = function(item, mon)
    -- (the Mints, Bottle Caps and feathers: src/training/gen3.lua)
    local ours = T and T.ableWith(item, mon)
    if ours ~= nil then return ours end
    if mon == nil then
      local it = state.byIndex[tonumber(item) or -1]
      if not it then
        for _, row in ipairs(state.items or {}) do if row.id == item then it = row end end
      end
      return it and true or nil
    end
    return G.ableWith(item, mon)
  end
  return true
end

function G.install(opts)
  if opts then state.opts, state.F = opts, nil end
  opts = state.opts
  local mod, require, log = opts.mod, opts.require, opts.log
  if not G.forms() then return false, "no rules" end
  if not installStorage(require) and log then log:warn("form changes: the PC does not end a form") end
  if not installDaycare(require) and log then log:warn("form changes: the Day Care does not end a form") end
  installReminder(require)
  pcall(installAble, require)
  pcall(installFused, require)
  if not installWild(require) and log then log:warn("form looks: a wild Pokemon takes its look once caught") end
  if not installHeld(require) and log then log:warn("form changes: a held item changes a form only on the next check") end
  if not state.listening then
    state.listening = true
    local steps = 0
    local function tick() pcall(G.tickParty) end
    local function settled() pcall(G.settleParty); tick() end
    mod.events:on("map.entered", settled)
    mod.events:on("save.loaded", settled)
    -- (the ground the battle was fought on makes Burmy's cloak; told at the next step)
    mod.events:on("battle.ended", function()
      pcall(G.cloakParty)
      tick()
    end)
    mod.events:on("pokemon.move_learned", tick)
    mod.events:on("mod.options_changed", function(ev)
      if type(ev) == "table" and ev.mod == mod.id and ev.key == "clock_source" then tick() end
    end)
    mod.events:on("world.stepped", function()
      pcall(G.tellChanges)
      if not state.watch then return end
      steps = steps + 1
      if steps >= STEP_EVERY then steps = 0; tick() end
    end)
    mod.events:on("save.writing", function() pcall(G.sweepBoxes) end)
    -- (the look an egg's Pokemon is born with, before the hatching shows it)
    mod.events:on("egg.hatched", function(ev)
      local F = G.forms()
      if F and type(ev) == "table" and type(ev.mon) == "table" then
        state.ownLook = true
        pcall(F.look, ev.mon)
        state.ownLook = nil
      end
    end)
    -- (a save's PC: the looks it holds, a female Indeedee kept from before she had one)
    mod.events:on("save.loaded", function() pcall(G.sweepBoxes) end)
  end
  pcall(G.settleParty)
  pcall(G.tickParty)
  pcall(G.sweepBoxes)
  return true
end

G._state = state
return G
