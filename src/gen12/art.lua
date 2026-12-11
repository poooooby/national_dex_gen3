-- Pictures, party icons and cries on Gen 1 / Gen 2.
--
-- Pictures: a species no sprite mod draws keeps the placeholder (src/gen12/project.lua). A sprite
-- mod draws through setArtProvider, the same call as on Gen 3:
--   provider(speciesId, side, slot, shiny, kind) -> PNG path or nil
-- (slot is the Gen 3 slot, dex + 64 / forms 1090+), asked from the pokemon.sprite hook, which
-- both games resolve every Pokemon picture through. An answer is drawn in its own colours
-- (ctx.trueColor), not the game's four shades.
-- Icons: each species gets its proxy's party icon (data `icon`: Red's icon kind, Gold's ICON_
-- sheet), through the `icons` registry.
-- Cries: each species gets its proxy's cry as a registered cry ({ base = proxy }), so every screen
-- that only plays a cry when the game has one plays it. Every species of ours has its own cry,
-- which a wrap of Sound.playCry plays instead: #387-1025 and the forms from assets/cries/cries.pak
-- (the Gen 3 path's, data/cries.lua), #152-386 from assets/cries/gen12.pak (data/gen12/cries.lua;
-- Gold's own #152-251 are not ours, so they keep the game's cry). Both are keyed by slot. The wrap is process-wide (Sound is never reloaded and
-- the player may switch games in one run) and asks the current load's handler, which only
-- answers for this mod's species.

local Art = {}

Art.CACHE_CAP = 32

-- At load. opts: { mod, generation, species = Species state, log }
function Art.register(opts)
  local mod, key, log = opts.mod, "gen" .. opts.generation, opts.log
  local icons, cries = mod.content.icons, mod.content.cries
  local counts = { icons = 0, cries = 0 }
  for id, entry in pairs(opts.species.byId) do
    local r = entry.data
    local icon = r.icon and r.icon[key]
    if icon and icons and icons:get(id) == nil then
      if pcall(icons.register, icons, id, icon) then counts.icons = counts.icons + 1 end
    end
    local proxy = r.proxy and r.proxy[key]
    if proxy and cries and cries:get(id) == nil and cries:get(proxy) ~= nil then
      if pcall(cries.register, cries, id, { base = proxy }) then counts.cries = counts.cries + 1 end
    end
  end
  return counts
end

-- The sprite providers (setArtProvider). Returns { add, count }.
function Art.installPictures(mod, species)
  local byId = species.byId
  local providers = {}
  mod.hooks:wrap("pokemon.sprite", function(nextFn, path, ctx)
    local out = nextFn(path, ctx)
    local entry = type(ctx) == "table" and byId[ctx.species]
    if not entry or #providers == 0 then return out end
    for _, provider in ipairs(providers) do
      local ok, result = pcall(provider, entry.id, ctx.side, entry.data.slot, ctx.shiny == true, ctx.kind)
      if ok and type(result) == "string" and result ~= "" then
        ctx.trueColor = true
        return result
      end
    end
    -- a form added after the sprite packs were built (slots 1218+: Arceus's types, Blade Forme...)
    -- that none of them draws yet: its base's picture, not the placeholder
    local base = (tonumber(entry.data.slot) or 0) >= 1218 and entry.data.baseSpecies and byId[entry.data.baseSpecies]
    if base then
      for _, provider in ipairs(providers) do
        local ok, result = pcall(provider, base.id, ctx.side, base.data.slot, ctx.shiny == true, ctx.kind)
        if ok and type(result) == "string" and result ~= "" then
          ctx.trueColor = true
          return result
        end
      end
    end
    return out
  end)
  return {
    add = function(fn)
      if type(fn) ~= "function" then return false end
      providers[#providers + 1] = fn
      return true
    end,
    count = function() return #providers end,
  }
end

-- The cries in one pack file (default assets/cries/cries.pak), by slot:
-- { has(slot), sound(slot) -> SoundData or nil, held() }. idle: an src/cry_idle.lua tracker; the
-- pack's bytes go after a quiet spell and are read again on the next cry not decoded yet.
function Art.pack(mod, index, log, file, idle)
  file = file or "assets/cries/cries.pak"
  local pak, failed, decodeFailed = nil, false, false
  local cache, order = {}, {}
  if idle then
    idle.release = function()
      local had = pak ~= nil
      pak = nil
      return had
    end
  end
  local function bytes()
    if idle then idle.used() end
    if pak or failed then return pak end
    local ok, data = pcall(function() return mod:read(file) end)
    if ok and type(data) == "string" and data:sub(1, 4) == "OggS" then pak = data
    else
      failed = true
      if log then log:warn("could not read %s: those species borrow cries", file) end
    end
    return pak
  end
  local function sound(slot)
    local hit = cache[slot]
    if hit then return hit end
    local row = index[slot]
    local all = row and bytes()
    if not all then return nil end
    local ok, sd = pcall(function()
      local fd = love.filesystem.newFileData(all:sub(row[1] + 1, row[1] + row[2]), "cry.ogg")
      return love.sound.newSoundData(fd)
    end)
    if not ok then
      if not decodeFailed and log then
        decodeFailed = true
        log:warn("could not decode a cry (%s): the new species borrow cries", tostring(sd))
      end
      return nil
    end
    cache[slot] = sd
    order[#order + 1] = slot
    if #order > Art.CACHE_CAP then cache[table.remove(order, 1)] = nil end
    return sd
  end
  return { has = function(slot) return index[slot] ~= nil end, sound = sound,
    held = function() return pak ~= nil end }
end

-- The process-wide wrap over Sound.playCry; this load's handler plays our species' own cries.
function Art.installCries(opts)
  local req, species = opts.require or require, opts.species
  local ok, Sound = pcall(req, "src.core.Sound")
  if not (ok and type(Sound) == "table" and type(Sound.playCry) == "function") then return false end
  local hook = Sound.__ndxGen12Cry
  if not hook then
    -- each load's handler (its species, its packs) is held here weakly, newest last, and kept
    -- alive by that load's own listener: a load that is gone (another game, a closed editor)
    -- goes with its packs, and hook.handler is the newest one still here
    local loads = setmetatable({}, { __mode = "v" })
    hook = setmetatable({ orig = Sound.playCry, origVolume = Sound.setVolumeLevel, scale = 1,
      loads = loads, top = 0 }, { __index = function(self, k)
        if k ~= "handler" then return nil end
        for i = rawget(self, "top"), 1, -1 do
          local h = loads[i]
          if h then return h end
        end
        return nil
      end })
    Sound.__ndxGen12Cry = hook
    Sound.playCry = function(data, sp, pikaClip)
      local handler = hook.handler
      if handler then
        local okH, src = pcall(handler, data, sp)
        if okH and src then return src end
      end
      return hook.orig(data, sp, pikaClip)
    end
    if type(hook.origVolume) == "function" then
      Sound.setVolumeLevel = function(level, ...)
        hook.scale = math.max(0, math.min(7, level or 7)) / 7
        return hook.origVolume(level, ...)
      end
    end
  end
  -- opts.packs: { { index, file }, ... }; opts.index alone is the one cries.pak
  local packs, Idle = {}, opts.idle
  if Idle then Idle.listen(opts.mod, req) end
  for _, p in ipairs(opts.packs or { { opts.index, nil } }) do
    if type(p[1]) == "table" then
      packs[#packs + 1] = Art.pack(opts.mod, p[1], opts.log, p[2], Idle and Idle.track(req) or nil)
    end
  end
  local byId = species.byId
  local function handler(_, sp)
    local entry = byId[sp]
    local slot = entry and entry.data.slot
    if not (slot and love and love.audio) then return nil end
    local pack
    for _ = 1, 2 do
      for i = 1, #packs do
        if packs[i].has(slot) then pack = packs[i]; break end
      end
      -- a form with no recording of its own (Qwilfish's Hisuian form) borrows its base's
      local base = not pack and entry.data.baseSpecies and byId[entry.data.baseSpecies]
      if not base then break end
      slot = base.data.slot
    end
    if not pack then return nil end
    local sd = pack.sound(slot)
    if not sd then return nil end
    if hook.playing then pcall(hook.playing.stop, hook.playing) end
    local src = love.audio.newSource(sd, "static")
    src:setVolume(0.8 * hook.scale)
    src:play()
    hook.playing = src
    return src
  end
  local top = hook.top + 1
  hook.top = top
  hook.loads[top] = handler
  local mod = opts.mod
  if type(mod) == "table" and mod.events and mod.events.on then
    -- (the strong reference: this load's own listener, gone with its event bus)
    mod.events:on("game.ready", function() local _ = handler end)
  else
    rawset(hook, "kept", handler)        -- (no event bus to keep it: held for good, as before)
  end
  return true
end

-- Gold: the two colours a species' picture is drawn in where the game paints it with its palette
-- (a move animation's field, the summary on some layouts). Gold keeps one pair per species
-- (Palettes.monColors); a newer species has none, so it came out grey. Here a species of ours with
-- no pair gets one taken from its picture (whatever answers the pokemon.sprite hook: a sprite mod,
-- else the placeholder): the average of its lighter half of colours and of its darker half,
-- leaving out white, black and the clear background. Worked out once per species and shininess,
-- and the same four rows handed out each time (the callers only read them); the wrap is
-- process-wide (`Palettes.__ndxColors`) and asks this load's handler.
function Art.installPalettes(mod, require, species)
  local okP, Palettes = pcall(require, "src.world.gen2.Palettes")
  if not (okP and type(Palettes) == "table" and type(Palettes.monColors) == "function") then return false end
  local Runtime = require("src.mods.Runtime")
  local byId = species.byId
  local cache = { [true] = {}, [false] = {} }
  local function colorsFor(id, shiny)
    local c = cache[shiny][id]
    if c ~= nil then return c or nil end
    c = false
    local entry = byId[id]
    if entry then
      local path = Runtime.call("pokemon.sprite", function(p) return p end,
        entry.data.spriteFront or (mod.path .. "/assets/gen12/front.png"),
        { species = id, side = "front", kind = "battle", shiny = shiny, data = mod.game and mod.game.data })
      local okI, img = pcall(love.image.newImageData, path)
      if okI and img then
        local px = {}
        img:mapPixel(function(_, _, r, g, b, a)
          if a > 0.5 then
            local l = 0.299 * r + 0.587 * g + 0.114 * b
            if l > 0.08 and l < 0.94 then px[#px + 1] = { r, g, b, l } end
          end
          return r, g, b, a
        end)
        if #px >= 8 then
          table.sort(px, function(x, y) return x[4] > y[4] end)
          local half = math.floor(#px / 2)
          local function avg(i, j)
            local s = { 0, 0, 0 }
            for k = i, j do for n = 1, 3 do s[n] = s[n] + px[k][n] end end
            local cnt = j - i + 1
            return { math.floor(s[1] / cnt * 255 + 0.5), math.floor(s[2] / cnt * 255 + 0.5), math.floor(s[3] / cnt * 255 + 0.5) }
          end
          -- (the four rows Palettes.monColors answers, made once: every screen of the game only
          -- reads them, and Gold's own battle screens already keep one answer per species)
          c = { { 255, 255, 255 }, avg(1, half), avg(half + 1, #px), { 0, 0, 0 } }
        end
      end
    end
    cache[shiny][id] = c
    return c or nil
  end
  local hub = Palettes.__ndxColors
  if not hub then
    hub = {}
    Palettes.__ndxColors = hub
    local monColors = Palettes.monColors
    Palettes.monColors = function(data, speciesId, shiny, ...)
      local out = monColors(data, speciesId, shiny, ...)
      if out or not hub.colorsFor or speciesId == nil then return out end
      local ok, colors = pcall(hub.colorsFor, speciesId, shiny and true or false)
      if not (ok and colors) then return out end
      return colors
    end
  end
  hub.colorsFor = colorsFor
  return true
end

return Art
