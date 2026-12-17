-- Pokedex targets on Red to Crystal.
--
-- Red and Gold count the Pokedex by walking save.pokedex, and with WoobleDex every species is in
-- there. A count that shows how many you have keeps counting every kind (the continue screen,
-- the save panel, the trainer card, Oak's Aides). A count that decides whether the Pokedex is
-- COMPLETE counts the game's own Pokedex only (Red / Blue / Yellow #1-151, Gold / Silver /
-- Crystal #1-251), so 150 of any kinds no longer earns the diploma:
--   Red / Blue / Yellow: Prof. Oak's rating (his PC and his lab, OverworldState.dexRating), the
--     Hall of Fame tally (HallOfFame:dexSeenOwned), the Celadon Mansion game designer's diploma
--     and Yellow's graphic artist (map_scripts talk over the base scripts), Yellow's printed
--     diploma (its Mew picture wants exactly 151, Diploma.renderPrint).
--   Gold / Silver / Crystal: the game designer (the only script reading VAR_DEXCAUGHT,
--     World:readVar), Prof. Oak's rating (special ProfOaksPCBoot, Specials.dexCounts for the PC).
-- The game's own Pokedex = species whose National number is 1..151 (or 251), read from the
-- species table the running game has.
-- A count of 1,000 or more is drawn one tile further left where the game has room for three
-- digits only (Red's continue and save panels, Gold's continue and save panels, trainer card).
--
-- Everything is a wrap of an engine module, made once per process (`hub`, on GameVersion); a
-- later install only points the hub at the running game.

local T = {}

T.CART = { [1] = 151, [2] = 251 }
T.CAUGHT = { [1] = "owned", [2] = "caught" }

local function pack(...) return { n = select("#", ...), ... } end

local function marked(v) return v ~= nil and v ~= false and v ~= 0 end

-- is `id` one of the game's own species?
function T.isOriginal(data, id, max)
  local defs = data and data.pokemon
  local def = defs and defs[id]
  local n = type(def) == "table" and tonumber(def.dex)
  return n ~= nil and n >= 1 and n <= max
end

-- how many of the game's own species are marked in `flags`
function T.count(data, flags, max)
  local n = 0
  for id, v in pairs(flags or {}) do
    if marked(v) and T.isOriginal(data, id, max) then n = n + 1 end
  end
  return n
end

-- a copy of `flags` with only the game's own species
function T.view(data, flags, max)
  local out = {}
  for id, v in pairs(flags or {}) do
    if marked(v) and T.isOriginal(data, id, max) then out[id] = v end
  end
  return out
end

-- seen, caught of the game's own species
function T.counts(data, save, gen)
  local dex = type(save) == "table" and save.pokedex
  if type(dex) ~= "table" then return 0, 0 end
  local max = T.CART[gen]
  return T.count(data, dex.seen, max), T.count(data, dex[T.CAUGHT[gen]], max)
end

-- runs fn(...) while save.pokedex holds the game's own species only, then puts the tables back
function T.withOriginals(data, save, gen, fn, ...)
  local dex = type(save) == "table" and save.pokedex
  if type(dex) ~= "table" or not data then return fn(...) end
  local key, max = T.CAUGHT[gen], T.CART[gen]
  local seen, caught = dex.seen, dex[key]
  dex.seen, dex[key] = T.view(data, seen, max), T.view(data, caught, max)
  local res = pack(pcall(fn, ...))
  -- the call may have replaced a table: keep its new marks, else restore ours
  if dex.seen ~= nil then
    for id, v in pairs(dex.seen) do if seen then seen[id] = v end end
  end
  if dex[key] ~= nil then
    for id, v in pairs(dex[key]) do if caught then caught[id] = v end end
  end
  dex.seen, dex[key] = seen, caught
  if not res[1] then error(res[2], 0) end
  return unpack(res, 2, res.n)
end

-- a four-digit count
local function wide(text)
  return type(text) == "string" and #text == 4 and text:find("^%d%d%d%d$") ~= nil
end
T.wide = wide

local function gameOf(hub)
  local game = hub.game and hub.game()
  return type(game) == "table" and game or nil
end

local function install1(hub, req)
  local function on() return hub.on and hub.gen == 1 end
  local ok, OW = pcall(req, "src.world.OverworldController")
  if ok and type(OW) == "table" and type(OW.dexRating) == "function" and not OW.__ndxDexTargets then
    OW.__ndxDexTargets = true
    local orig = OW.dexRating
    OW.dexRating = function(self, onDone)
      local game = on() and gameOf(hub)
      if not game then return orig(self, onDone) end
      return T.withOriginals(game.data, game.save, 1, orig, self, onDone)
    end
  end
  local okH, HoF = pcall(req, "src.ui.HallOfFame")
  if okH and type(HoF) == "table" and type(HoF.dexSeenOwned) == "function" and not HoF.__ndxDexTargets then
    HoF.__ndxDexTargets = true
    local orig = HoF.dexSeenOwned
    HoF.dexSeenOwned = function(self)
      local game = on() and (self.game or gameOf(hub))
      if not (game and game.data) then return orig(self) end
      return T.counts(game.data, game.save, 1)
    end
  end
  local okD, Diploma = pcall(req, "src.ui.Diploma")
  if okD and type(Diploma) == "table" and type(Diploma.renderPrint) == "function"
      and not Diploma.__ndxDexTargets then
    Diploma.__ndxDexTargets = true
    local orig = Diploma.renderPrint
    Diploma.renderPrint = function(game, ...)
      if not (on() and type(game) == "table") then return orig(game, ...) end
      return T.withOriginals(game.data, game.save, 1, orig, game, ...)
    end
  end
  -- Red's continue panel (128, 104) and save panel (128, 48) print the count in three columns
  -- ending on the box's right edge; four digits start a column earlier
  local okF, Font = pcall(req, "src.render.Font")
  if okF and type(Font) == "table" and type(Font.draw) == "function" and not Font.__ndxDexTargets then
    Font.__ndxDexTargets = true
    local orig = Font.draw
    Font.draw = function(text, x, y)
      if x == 128 and (y == 104 or y == 48) and hub.on and wide(text) then x = 120 end
      return orig(text, x, y)
    end
  end
end

local function install2(hub, req)
  local function on() return hub.on and hub.gen == 2 end
  local ok, World = pcall(req, "src.world.gen2.World")
  if ok and type(World) == "table" and type(World.readVar) == "function" and not World.__ndxDexTargets then
    World.__ndxDexTargets = true
    local orig = World.readVar
    local DEXCAUGHT = 0x05
    World.readVar = function(self, varId)
      if varId == DEXCAUGHT and on() then
        local game = (self and self.game) or gameOf(hub)
        if game and game.data then
          local _, caught = T.counts(game.data, game.save, 2)
          return caught
        end
      end
      return orig(self, varId)
    end
  end
  local okS, Specials = pcall(req, "src.script.gen2.Specials")
  if okS and type(Specials) == "table" and not Specials.__ndxDexTargets then
    Specials.__ndxDexTargets = true
    if type(Specials.dexCounts) == "function" then
      local orig = Specials.dexCounts
      Specials.dexCounts = function(record)
        local game = on() and gameOf(hub)
        if not (game and game.data) then return orig(record) end
        return T.counts(game.data, record, 2)
      end
    end
    local boot = (Specials.ALL and Specials.ALL.ProfOaksPCBoot)
      or (Specials.HANDLERS and Specials.HANDLERS.ProfOaksPCBoot)
    if type(boot) == "function" then
      local function rated(vm)
        local game = on() and gameOf(hub)
        local h = type(vm) == "table" and vm.hooks
        local save = (h and h.save and h.save()) or (game and game.save)
        local data = (h and h.data and h.data()) or (game and game.data)
        if not (game and data) then return boot(vm) end
        return T.withOriginals(data, save, 2, boot, vm)
      end
      -- ALL is what the VM calls; HANDLERS is what a later Specials.merge copies into ALL
      if Specials.HANDLERS then Specials.HANDLERS.ProfOaksPCBoot = rated end
      if Specials.ALL then Specials.ALL.ProfOaksPCBoot = rated end
    end
  end
  -- four-digit counts on the panels that leave three columns for them
  local okC, Chrome = pcall(req, "src.ui.gen2.Chrome")
  if okC and type(Chrome) == "table" and type(Chrome.printThrough) == "function"
      and not Chrome.__ndxDexTargets then
    Chrome.__ndxDexTargets = true
    local orig = Chrome.printThrough
    Chrome.printThrough = function(text, tx, ty, palette, invert, raw)
      if hub.panel > 0 and not hub.busy and wide(text) then
        hub.busy = true
        local okP, w = pcall(orig, text, tx - 1, ty, palette, invert, raw)
        hub.busy = false
        if not okP then error(w, 0) end
        return w
      end
      return orig(text, tx, ty, palette, invert, raw)
    end
    local function panel(modName, method)
      local okM, M = pcall(req, modName)
      if not (okM and type(M) == "table" and type(M[method]) == "function") then return end
      local origDraw = M[method]
      M[method] = function(self, ...)
        if not hub.on then return origDraw(self, ...) end
        hub.panel = hub.panel + 1
        local okR, err = pcall(origDraw, self, ...)
        hub.panel = hub.panel - 1
        if not okR then error(err, 0) end
      end
    end
    panel("src.ui.gen2.MainMenu", "drawSavePanel")
    panel("src.ui.gen2.SaveMenu", "drawPanel")
    panel("src.ui.gen2.TrainerCard", "drawCard")
  end
end

-- Red / Blue / Yellow: the game designer and Yellow's graphic artist count through their own
-- local function, so their talk scripts are replaced by ones running the base script over the
-- game's own species. Registered while the mod loads (the registries freeze after).
T.TALKS = {
  CELADON_MANSION_3F = { "TEXT_CELADONMANSION3F_GAME_DESIGNER", "TEXT_CELADONMANSION3F_GRAPHIC_ARTIST" },
}
T.TALK_MODULE = "data.scripts.flavor.celadon_mansion_3f"

function T.registerTalks(mod, req, gen)
  if gen ~= 1 then return 0 end
  local reg = mod.content and mod.content.map_scripts
  if not reg then return 0 end
  local ok, base = pcall(req, T.TALK_MODULE)
  if not (ok and type(base) == "table") then return 0 end
  local n = 0
  for mapId, keys in pairs(T.TALKS) do
    local talk = base[mapId] and base[mapId].talk
    local ours = {}
    for _, key in ipairs(keys) do
      local fn = talk and talk[key]
      if type(fn) == "function" then
        ours[key] = function(game, ...)
          if type(game) ~= "table" then return fn(game, ...) end
          return T.withOriginals(game.data, game.save, 1, fn, game, ...)
        end
        n = n + 1
      end
    end
    if next(ours) then
      local okR = pcall(reg.register, reg, mapId, { talk = ours })
      if not okR then n = 0 end
    end
  end
  return n
end

-- opts: { mod, generation, require }
function T.install(opts)
  local req, gen = opts.require, opts.generation
  local GameVersion = req("src.core.GameVersion")
  local hub = GameVersion.__ndxDexTargets
  if not hub then
    hub = { panel = 0, busy = false }
    GameVersion.__ndxDexTargets = hub
  end
  hub.on, hub.gen = true, gen
  hub.game = function() return opts.mod.game end
  hub.panel, hub.busy = 0, false
  if gen == 1 then install1(hub, req) elseif gen == 2 then install2(hub, req) end
  return hub
end

return T
