-- Black / White's pictures as images of their own: a Pokémon's from the front, 96 pixels wide and high.
local Pictures = {}

function Pictures.new(game, require)
  local P, own = {}, nil
  local DSArt, Art = require("src.mods.DSArt"), require("src.core.game5.battle.Art")
  -- a picture of ours, `size` pixels wide and high
  function P.canvas(size, draw)
    local g = love.graphics
    local out = g.newCanvas(size, size, { dpiscale = 1 })
    g.push("all")
    g.reset()
    g.setCanvas(out)
    g.clear(0, 0, 0, 0)
    local ok, err = pcall(draw)
    g.pop()
    if not ok then error(err, 0) end
    out:setFilter("nearest", "nearest")
    return out
  end
  function P.art()
    own = game.battle.view and game.battle.view.art or own or Art.new(game.cart)
    return own
  end
  function P.pokemon(species, mon)
    mon = mon or {}
    local path, owner = DSArt.sprite(species, false, "battle", nil, mon.shiny)
    local ready = path and DSArt.image(path, owner)
    if ready then return ready.image end
    return P.canvas(96, function()
      P.art():still({ id = species, gender = mon.gender, shiny = mon.shiny, level = mon.level }, 48, 48, 1, false)
    end)
  end
  return P
end

return Pictures
