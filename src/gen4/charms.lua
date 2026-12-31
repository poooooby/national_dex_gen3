-- The Charms of data/training.lua on the DS games: key items that come with the Pokédex (150, 300, 500 and 1025
-- kinds caught), at work for as long as they are in the Bag. What they do is src/charms.lua's: x1.5 Exp. Points,
-- x1.2 on every Ball, Eggs sooner, and two more tries at a shiny, wild or from an Egg.
-- A shiny is so by its own personality, as the games' own are, and stays one without this mod.
local Own = {}
local floor = math.floor

local TEXT = { exp = "A charm that raises the Exp. Points your Pokémon get from battles.",
  catching = "A charm that makes wild Pokémon easier to catch.",
  oval = "A charm that makes Eggs turn up more often at the Day Care.",
  shiny = "A charm that makes shiny Pokémon turn up more often, in the wild and from Eggs." }
local NAMES = { exp = "Exp. Charm", catching = "Catch. Charm", oval = "Oval Charm", shiny = "Shiny Charm" }
Own.TITLES = { exp = "Exp. Charm", catching = "Catching Charm", oval = "Oval Charm", shiny = "Shiny Charm" }
-- one in this many are shiny
local ODDS = 8192

local function wrap(module, name, build)
  local original = module[name]
  if type(original) ~= "function" then error("no " .. name, 0) end
  module[name] = build(original)
end

-- The items as src/gen4/items.lua registers them. opts: data (data/training.lua), path.
function Own.items(opts)
  local out = {}
  for _, item in ipairs(opts.data.items) do
    if item.kind == "charm" then
      out[#out + 1] = { id = item.id, slug = item.slug, index = item.index, price = 0, base = "LOCK_CAPSULE",
        name = NAMES[item.charm], description = TEXT[item.charm], image = function()
          local cell = love.image.newImageData(24, 24)
          cell:paste(love.image.newImageData(opts.path .. "/assets/items/training.png"), 0, 0,
            item.icon % 16 * 24, floor(item.icon / 16) * 24, 24, 24)
          return cell
        end }
    end
  end
  return out
end

-- A personality of the same Gender, Ability and nature that is shiny for the Trainer (HeartGold's rule), or the
-- same one where none turns up.
function Own.twin(pid, trainer, secret, bxor, random)
  local low, owner = pid % 65536, bxor(trainer % 65536, secret % 65536)
  for _ = 1, 400 do
    local other = low % 256 + random(0, 255) * 256
    local twin = bxor(bxor(owner, other), random(0, 7)) * 65536 + other
    if twin % 25 == pid % 25 and twin > 0 then return twin end
  end
  return pid
end

-- opts: Charms (src/charms.lua), data, items (items.lua's), mod, game, require, generation,
-- count() -> how many kinds were caught.
-- Returns { has(kind), hand() -> the one that came now }, and a function that ends it.
function Own.install(opts)
  local require, Charms, mod, game = opts.require, opts.Charms, opts.mod, opts.game
  local black = opts.generation == 5
  local Bag = require(black and "src.core.game5.Inventory" or "src.core.game4.Inventory")
  local C, rows, live, dirty = { random = math.random }, {}, true, true
  local function random(low, high) return C.random(low, high) end
  for _, item in ipairs(opts.data.items) do
    if item.kind == "charm" and opts.items.byId[item.id] then rows[item.charm], rows[#rows + 1] = item, item end
  end
  function C.has(kind)
    local p = game.player
    return live and p ~= nil and rows[kind] ~= nil and Bag.count(p, rows[kind].index) > 0
  end
  function C.plays(p) return p ~= nil and p == game.player end
  -- one more try at a shiny, and another
  function C.lucky()
    if not C.has("shiny") then return false end
    for _ = 1, Charms.TRIES do if random(1, ODDS) == 1 then return true end end
    return false
  end
  function C.hand()
    if not (live and dirty and game.player) then return nil end
    local n
    for _, item in ipairs(rows) do
      if not C.has(item.charm) then
        n = n or opts.count()
        if n >= item.species and Bag.add(game.player, item.index, 1) then return { name = Own.TITLES[item.charm] } end
      end
    end
    dirty = false
  end
  for _, name in ipairs({ "pokemon.caught", "pokemon.evolved", "egg.hatched", "save.loaded", "map.entered" }) do
    mod.events:on(name, function() dirty = true end)
  end
  function C.markDirty() dirty = true end

  mod.hooks:wrap("exp.gain", function(next, ctx)
    local amount = next(ctx)
    return C.has("exp") and type(amount) == "number" and floor(amount * Charms.EXP) or amount
  end)
  mod.hooks:wrap("breeding.compatibility", function(next, ctx)
    local value = next(ctx)
    return ctx.dayCare and C.has("oval") and Charms.oval(value, 3) or value
  end)

  -- a Ball's catch rate, whatever another mod made of it
  function C.rate(b, foe, rate)
    if not C.has("catching") then return rate end
    rate = rate or (black and b.data:personal(foe.id, foe.form).catch or foe.catchRate)
    return rate and math.min(255, floor(rate * Charms.CATCH))
  end

  -- ------- shinies (what a mod hears of an Egg or a Ball are copies, so these are the engine's own calls)
  local Identity = black and require("src.core.game5.Identity") or require("src.core.game4.battle.Shiny")
  local hub = Identity.__ndxCharms
  if not hub then
    hub = {}
    if black then
      wrap(Identity, "wild", function(original)
        return function(b, p, id, level, form, o)
          local mon = original(b, p, id, level, form, o)
          if hub.on and not (o and o.plain) and not mon.shiny and hub.on.lucky() then hub.on.shine(p, mon) end
          return mon
        end
      end)
    else
      wrap(Identity, "identity", function(original)
        return function(cart, player, species, rng, plain, tries)
          local id = original(cart, player, species, rng, plain, tries)
          if plain and hub.on and hub.on.plays(player) and hub.on.lucky() then
            return original(cart, player, species, rng)
          end
          return id
        end
      end)
    end
    local Hooks = require("src.mods.DSHooks")
    wrap(Hooks, "catchRate", function(original)
      return function(b, ball, foe, roll)
        return original(b, ball, foe, function(id, rate) return roll(id, hub.on and hub.on.rate(b, foe, rate) or rate) end)
      end
    end)
    wrap(Hooks, "eggCreated", function(original)
      return function(p, egg, ...)
        if hub.on and hub.on.plays(p) then hub.on.laid(p, egg) end
        return original(p, egg, ...)
      end
    end)
    Identity.__ndxCharms = hub
  end
  if black then
    -- of the same Gender and Ability; its nature is not in the number there
    function C.shine(p, mon)
      local ratio = game.battle.data:personal(mon.id, mon.form).genderRatio or 0
      local slot = floor(mon.pid / 65536) % 2
      mon.pid = Identity.roll(Identity.owner(p), ratio, mon.gender or 2, slot, 1)
      Identity.shine(p, mon)
    end
  else
    local bxor = require("bit").bxor
    function C.shine(p, mon) mon.pid = Own.twin(mon.pid, p.trainerId or 0, p.secretId or 0, bxor, random) end
  end
  function C.laid(p, egg)
    local shiny
    if black then shiny = egg.shiny else shiny = Identity.of(p, egg) end
    if egg.pid and not shiny and C.lucky() then C.shine(p, egg) end
  end
  hub.on = C
  return C, function()
    live = false
    if hub.on == C then hub.on = nil end
  end
end

return Own
