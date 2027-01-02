-- The habitat page of Black and White's own Pokédex, for the species this mod adds: the cartridge has a habitat file for
-- its own species only, and the engine reads the one of the species an added one borrows its files from. Such a page
-- says the habitat is unknown, unless another mod has answered with places of its own (`placedBy`, WoobleSpawns).
local Area = {}

-- Returns the function that ends it.
function Area.install(require)
  local Page, Species = require("src.core.game5.menu.DexArea"), require("src.core.game5.Species")
  local hub = Page.__ndxArea
  if not hub then
    local original = Page.read
    if type(original) ~= "function" then error("the engine has no read", 0) end
    hub = {}
    Page.__ndxArea = hub
    Page.read = function(cart, species, ...)
      local area = original(cart, species, ...)
      if not hub.on or not Species.added(species) or area.placedBy then return area end
      local nowhere = { seasonal = false }
      for season = 1, 4 do
        nowhere[season] = { known = false, places = {} }
        for place = 1, #area[season].places do nowhere[season].places[place] = 0 end
      end
      return nowhere
    end
  end
  local mine = {}
  hub.on = mine
  return function() if hub.on == mine then hub.on = nil end end
end

return Area
