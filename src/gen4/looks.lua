-- Where HeartGold / SoulSilver looks a species up in tables of its own size: the Pokemon that walks
-- behind the player, cries, party and Box icons, the Pokedex. Ours answer with their own data where
-- the mod has it (cries, the Pokedex) and their stand-in's where it doesn't.
--
-- The wraps are on modules that outlive a session: they ask `hub.reg`, set only while one is open.
local Looks = {}

-- the Pokedex's National lists: by number, then those its search sorts by
local NATIONAL = { [11] = true, [13] = true, [14] = true, [15] = true, [16] = true, [17] = true }
local CATEGORY = 816
local TEXTS, HEIGHT_TEXTS, WEIGHT_TEXTS = { 803, 804 }, { 814, 815 }, { 812, 813 }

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

-- the texts of an entry, in the cartridge's own banks
function Looks.words(cart, reg)
  local function put(bank, slot, text)
    cart.words[bank] = cart.words[bank] or {}
    cart.words[bank][slot] = text
  end
  for slot, row in pairs(reg.bySlot) do
    local entry = row.dexEntry or {}
    local kind = (entry.kind or "?????"):lower():gsub("^%l", string.upper)
    local text = entry.text
    if type(text) == "table" then text = table.concat(text, " ") end
    put(CATEGORY, slot, kind .. " Pokémon")
    for _, bank in ipairs(TEXTS) do put(bank, slot, (tostring(text or ""):gsub("%s+", " "))) end
    for _, bank in ipairs(HEIGHT_TEXTS) do put(bank, slot, Looks.height(entry.height or 0)) end
    for _, bank in ipairs(WEIGHT_TEXTS) do put(bank, slot, Looks.weight(entry.weight or 0)) end
  end
end

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- pack: src/cry_art.lua's (sound(slot) -> SoundData), or nil. Returns a function that ends it.
function Looks.install(reg, pack, require, log)
  local Actors = require("src.core.game4.Actors")
  local hub = Actors.__ndxLooks
  if not hub then
    hub = {}
    Actors.__ndxLooks = hub
    local function ours(species) return hub.reg and hub.reg.bySlot[species] end
    local function seam(what, install)
      local ok, err = pcall(install)
      if not ok then log:warn("Gen 4 beta: %s: %s", what, tostring(err)) end
    end

    seam("followers", function()
      wrap(Actors, "follower", function(original)
        return function(species, form, gender)
          local row = ours(species)
          if row then return original(row.standIn, 0, gender) end
          return original(species, form, gender)
        end
      end)
    end)

    seam("cries", function()
      wrap(require("src.core.game4.Audio"), "cry", function(original)
        return function(self, species, pattern, level, side)
          local row = ours(species)
          if not row then return original(self, species, pattern, level, side) end
          if not self.archive or self.paused or self.sfxGain == 0 then return false end
          local sound = hub.pack and hub.pack.sound(row.slot)
          if not sound then return original(self, row.standIn, pattern, level, side) end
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
          source:setVolume(self.sfxGain)
          -- the cartridge lowers a fainted or weak Pokemon's cry
          local pitch = (pattern == true or pattern == "faint" or pattern == "weak") and 0.85 or 1
          source:setPitch(pitch)
          if source:play() == false then return false end
          self.lastCry = source
          self.voices[source] = self.elapsed + self.durations[key] / pitch
          return true
        end
      end)
    end)

    seam("icons", function()
      local DSArt = require("src.mods.DSArt")
      wrap(require("src.core.game4.battle.Widgets"), "icon", function(original)
        return function(self, mon, x, y, time)
          local row = type(mon) == "table" and not mon.egg and ours(mon.species)
          if not row then return original(self, mon, x, y, time) end
          -- a sprite mod's icon comes first; the stand-in's keeps its own colours
          if DSArt.icon(mon.species, mon, math.floor(time * 4) % 2, x, y) then return end
          hub.shown = hub.shown or {}
          hub.shown.species = row.standIn
          return original(self, hub.shown, x, y, time)
        end
      end)
    end)

    -- The Summary prints the slot as the National number, and without the National Dex reads
    -- Johto's table past its end. Its lower half asks johto() instead, for ours: through a player
    -- without the National Dex, never by changing the real one.
    seam("the Summary's number", function()
      wrap(require("src.core.game4.Summary"), "johto", function(original)
        return function(self, species)
          local row = ours(species)
          if row then return hub.national and row.dex or 0 end
          return original(self, species)
        end
      end)
      local views = setmetatable({}, { __mode = "k" })
      wrap(require("src.core.game4.summary.Page"), "lower", function(original)
        return function(self, kit)
          if not (self.mon and ours(self.mon.species)) then return original(self, kit) end
          local player = self.player
          local view = views[player]
          if not view then
            view = setmetatable({ nationalDex = false }, { __index = player })
            views[player] = view
          end
          hub.national, self.player = player.nationalDex == true, view
          local ok, err = pcall(original, self, kit)
          self.player, hub.national = player, nil
          if not ok then error(err, 0) end
        end
      end)
      wrap(require("src.core.game4.boxes.Info"), "number", function(original)
        return function(self, species)
          local row = ours(species)
          if row then return self.player.nationalDex and row.dex or 0 end
          return original(self, species)
        end
      end)
    end)

    seam("the Pokedex", function()
      local Data = require("src.core.game4.dex.Data")
      wrap(Data, "order", function(original)
        return function(self, index)
          local list = original(self, index)
          if hub.reg and NATIONAL[index] and list.__ndx ~= hub.reg then
            for _, row in ipairs(hub.reg.sorted) do list[#list + 1] = row.slot end
            list.__ndx = hub.reg
          end
          return list
        end
      end)
      wrap(Data, "number", function(original)
        return function(self, national, species)
          local row = ours(species)
          if row then return national and row.dex or 0 end
          return original(self, national, species)
        end
      end)
      wrap(Data, "measure", function(original)
        return function(self, name, species)
          local row = ours(species)
          if row then return row.dexEntry and row.dexEntry[name] or 0 end
          return original(self, name, species)
        end
      end)
      wrap(Data, "areas", function(original)
        return function(self, species, time, region)
          if ours(species) then return {} end
          return original(self, species, time, region)
        end
      end)
    end)
  end
  hub.reg, hub.pack = reg, pack
  return function() if hub.reg == reg then hub.reg, hub.pack = nil, nil end end
end

return Looks
