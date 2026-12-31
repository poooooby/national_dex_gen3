-- The save's Pokédex on the DS games: how many kinds of today's #1-1025 were caught (what the Charms ask), and the
-- Register Owned option, which counts what is in the party and the Boxes and never went through a catch.
local Dex = {}
Dex.LAST = 1025

-- opts: game, reg (species.lua's), last (the cartridge's own species), key(number) -> its place in the save's lists,
-- each(p, visit), species(mon), register(p, mon), enabled() (the option), events.
function Dex.new(opts)
  local D, keys = {}, {}
  for n = 1, Dex.LAST do
    local slot = n <= opts.last and n or opts.reg.byDex[n] and opts.reg.byDex[n].slot
    keys[n] = slot and opts.key(slot) or false
  end
  function D.caught(n)
    local p = opts.game.player
    return p ~= nil and p.caught ~= nil and keys[n] and p.caught[keys[n]] == true or false
  end
  function D.count()
    local n = 0
    for dex = 1, Dex.LAST do if D.caught(dex) then n = n + 1 end end
    return n
  end
  function D.sweep()
    local p, n = opts.game.player, 0
    if not (p and p.caught and opts.enabled()) then return 0 end
    opts.each(p, function(mon)
      local species = opts.species(mon)
      if not mon.egg and species and not p.caught[opts.key(species)] then
        opts.register(p, mon)
        n = n + 1
      end
    end)
    return n
  end
  for _, name in ipairs({ "save.loaded", "map.entered" }) do opts.events:on(name, D.sweep) end
  return D
end

return Dex
