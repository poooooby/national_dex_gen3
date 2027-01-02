-- What a new species has on HeartGold / SoulSilver beyond its record: its own cry, and its own size in
-- the Pokedex. Picture and follower are its stand-in's, or a sprite mod's; its icon is the game's
-- question mark until a sprite mod has one. Looks.cries and Looks.icons are Black and White's too.
--
-- The wraps are on modules that outlive a session: they ask `hub.reg`, set only while one is open.
local Looks = {}

local HEIGHT_TEXTS, WEIGHT_TEXTS = { 814, 815 }, { 812, 813 }
local LAST = 493 -- (HeartGold's last species of its own)

-- decimetres as 2'04" and hectograms as pounds, as the cartridge writes them
function Looks.height(dm)
  local inches = math.floor(dm * 3.937008 + 0.5)
  return Looks.pad(("%d’%02d”"):format(math.floor(inches / 12), inches % 12), 3 - #tostring(math.floor(inches / 12)))
end
function Looks.weight(hg)
  local pounds = ("%.1f"):format(hg * 0.22046226)
  return Looks.pad(pounds .. " lbs.", 6 - #pounds)
end
-- lined up with thin spaces, as the cartridge does
function Looks.pad(text, n) return ("\226\128\137"):rep(math.max(0, n)) .. text end

-- the size of an entry, in the cartridge's own banks: what a battle takes the weight from as well. A form
-- shows its base's page, but weighs what it does.
function Looks.words(cart, reg)
  cart.words = cart.words or {}
  local function put(banks, slot, text)
    for _, bank in ipairs(banks) do
      cart.words[bank] = cart.words[bank] or {}
      cart.words[bank][slot] = text
    end
  end
  for _, list in ipairs({ reg.sorted, reg.forms, reg.battle }) do
    for _, row in ipairs(list) do
      local entry = row.dexEntry or row
      put(HEIGHT_TEXTS, row.slot, Looks.height(entry.height or 0))
      put(WEIGHT_TEXTS, row.slot, Looks.weight(entry.weight or 0))
    end
  end
end

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- An Audio's cry(): ours have a sound of their own. hub.reg / hub.pack are set while a session is open;
-- gain is how loud the engine plays a cry beside its own sounds.
function Looks.cries(Audio, hub, gain)
  -- a form without a cry of its own has its base's
  local function soundOf(row)
    if not hub.pack then return nil end
    if hub.pack.has(row.slot) then return hub.pack.sound(row.slot) end
    local base = row.baseSpecies and hub.reg.byId[row.baseSpecies]
    return base and hub.pack.sound(base.slot)
  end
  wrap(Audio, "cry", function(original)
    return function(self, species, pattern, level, side)
      local row = hub.reg and hub.reg.bySlot[species]
      if not row or not self.archive or self.paused or self.sfxGain == 0 then
        return original(self, species, pattern, level, side)
      end
      local sound = soundOf(row)
      if not sound then return original(self, species, pattern, level, side) end
      local key = "ndxcry" .. species
      local source = self.effects[key]
      if not source then
        source = love.audio.newSource(sound, "static")
        self.effects[key], self.durations[key] = source, sound:getDuration()
      end
      if self.lastCry and self.voices[self.lastCry] then
        self.lastCry:stop()
        self.voices[self.lastCry] = nil
      end
      source:stop()
      source:setVolume(self.sfxGain * gain)
      -- the cartridge lowers a fainted or weak Pokemon's cry
      local pitch = (pattern == true or pattern == "faint" or pattern == "weak") and 0.85 or 1
      source:setPitch(pitch)
      if source:play() == false then return false end
      self.lastCry = source
      self.voices[source] = self.elapsed + self.durations[key] / pitch
      return true
    end
  end)
end

-- The icon of the games' "no Pokemon": a question mark, file 7 of the icons with their first palette.
local QUESTION, PALETTE = 7, 0

-- The icon the cartridge draws for a Pokemon: module[name](...) -> file, palette. species(...) gives the
-- number asked about, or nil where the answer isn't ours to change. A form of a Pokemon the cartridge has
-- (row.baseDex up to `last`) keeps that one's.
function Looks.icons(module, name, hub, last, species)
  wrap(module, name, function(original)
    return function(...)
      local row = hub.reg and hub.reg.bySlot[species(...) or 0]
      if row and not (row.baseSpecies and row.baseDex <= last) then return QUESTION, PALETTE end
      return original(...)
    end
  end)
end

-- pack: src/cry_art.lua's (sound(slot) -> SoundData), or nil. Returns a function that ends it.
function Looks.install(reg, pack, require, log)
  local Audio = require("src.core.game4.Audio")
  local hub = Audio.__ndxLooks
  if not hub then
    hub = {}
    Audio.__ndxLooks = hub
    local function seam(what, install)
      local ok, err = pcall(install)
      if not ok then log:warn("Gen 4 beta: %s: %s", what, tostring(err)) end
    end

    seam("cries", function() Looks.cries(Audio, hub, 1) end)

    -- (asked for the Pokedex it leaves the palette out, and that goes by the sprite mods' way)
    seam("icons", function()
      Looks.icons(require("src.core.game4.Forms"), "icon", hub, LAST, function(species, _, dex, egg)
        return not (dex or egg) and species
      end)
    end)

    seam("sizes", function()
      wrap(require("src.core.game4.dex.Data"), "measure", function(original)
        return function(self, name, species)
          local row = hub.reg and hub.reg.bySlot[species]
          local entry = row and (row.dexEntry or (hub.reg.byId[row.baseSpecies or ""] or {}).dexEntry)
          return entry and entry[name] or original(self, name, species)
        end
      end)
    end)
  end
  hub.reg, hub.pack = reg, pack
  return function() if hub.reg == reg then hub.reg, hub.pack = nil, nil end end
end

return Looks
