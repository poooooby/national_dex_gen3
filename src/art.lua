-- The art seam. This mod ships no pictures; a sprite mod supplies them:
--
--   local dex = mod:find("national_dex_gen3")
--   if dex then
--     dex.exports.setArtProvider(function(speciesId, side, slot, shiny, kind)
--       return mod.assets:path("front/" .. speciesId .. ".png")   -- or nil
--     end)
--   end
--
-- `side` is "front" or "back"; `shiny` is true for a shiny Pokemon's picture and
-- `kind` says where it is drawn ("battle", "dex", ...), both from the engine's
-- sprite ctx (providers written for three arguments simply ignore them). Return
-- a PNG path (any size; the engine centres and crops it to 64x64) or nil to let
-- the next provider answer.
-- Only this mod's species are asked about; the cart's own 386 are untouched.
--
-- Wired through the Gen 3 pokemon.sprite hook (src/mods/Gen3Compat.lua), whose
-- ctx carries the species slot as gen3Species; a returned `.rgba` path is
-- ignored by the engine, so providers must return an image file.

local Art = {}

-- The forms from this slot on were added after the sprite packs were built (Arceus's types,
-- Aegislash's Blade Forme...). Until a pack draws one, it shows its base's picture.
Art.FIRST_LATE_FORM = 1218

-- Sprite mods that draw through the engine's own picture functions (g9-battle-sprites-gen3 wraps
-- Pokemon.frontPic / backPic / icon for the species its atlas has, and hands the rest on): this
-- wrap sits INSIDE theirs (it goes in on the priority-1 game.ready, before they install), so it
-- is only reached for a picture nobody drew. A late form then asks again as its base species,
-- from the top, so the pack answers with the base's picture instead of the engine's blank one.
-- baseOf: { [form slot] = base slot }.
function Art.installLateForms(require, baseOf)
  local ok, Pokemon = pcall(require, "src.core.game3.pokemon")
  if not (ok and type(Pokemon) == "table") then return false end
  local hub = rawget(Pokemon, "__ndxLateForms")
  if not hub then
    hub = {}
    rawset(Pokemon, "__ndxLateForms", hub)
    for _, name in ipairs({ "frontPic", "backPic", "icon" }) do
      local orig = Pokemon[name]
      if type(orig) == "function" then
        Pokemon[name] = function(species, ...)
          local base = hub.baseOf and hub.baseOf[tonumber(species)]
          if base then return Pokemon[name](base, ...) end
          return orig(species, ...)
        end
      end
    end
  end
  hub.baseOf = baseOf
  return true
end

function Art.install(mod, registered)
  local bySlot, byId = {}, {}
  for _, r in ipairs(registered) do bySlot[r.slot] = r; if r.id then byId[r.id] = r end end
  local providers = {}

  mod.hooks:wrap("pokemon.sprite", function(nextFn, path, ctx)
    local out = nextFn(path, ctx)
    local slot = type(ctx) == "table" and tonumber(ctx.gen3Species) or nil
    local record = slot and bySlot[slot]
    if not record then return out end
    for _, provider in ipairs(providers) do
      local ok, result = pcall(provider, record.id, ctx.side, slot, ctx.shiny == true, ctx.kind)
      if ok and type(result) == "string" and result ~= ""
        and not result:lower():find("%.rgba$") then
        return result
      end
    end
    -- a form added after the sprite packs were built (Art.FIRST_LATE_FORM on) that none of them
    -- draws yet: its base's picture
    local base = slot >= Art.FIRST_LATE_FORM and record.baseSpecies and byId[record.baseSpecies]
    if base then
      for _, provider in ipairs(providers) do
        local ok, result = pcall(provider, base.id, ctx.side, base.slot, ctx.shiny == true, ctx.kind)
        if ok and type(result) == "string" and result ~= ""
          and not result:lower():find("%.rgba$") then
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

return Art
