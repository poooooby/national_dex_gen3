-- The themed Marts on the DS games: which store sells which Mega Stones, Z-Crystals and Tera Shards is
-- data/gimmick_marts.lua's (Johto and Kanto) and data/ds_marts.lua's; src/gimmick_marts.lua decides what is on the shelf.
-- The list is a copy made each time a clerk is asked, so a Badge shows at the next visit.
local Marts = {}

-- opts: rule (src/gimmick_marts.lua), towns (data/gimmick_marts.lua), data (data/ds_marts.lua), vending (data/vending.lua),
-- items (what the power-up counters sell), version, game, require. Returns the state and a function that ends it.
function Marts.install(opts)
  local require, game, rule, data = opts.require, opts.game, opts.rule, opts.data
  local platform = data.platforms[opts.version][1]
  local five = platform == "black"
  local regions = {}
  for _, from in ipairs({ opts.towns, data }) do for name, region in pairs(from.regions) do regions[name] = region end end
  local all, gates = rule.fromMachine(opts.vending)
  local plan = rule.plan({ platforms = data.platforms, regions = regions, where = data.where }, opts.version, all)
  local ids = {}
  for _, item in ipairs(opts.items) do if item.id then ids[item.id:lower():gsub("_", "-")] = item.index end end

  local count, has
  if five then
    function count() local n = 0 for _, got in pairs(game.player.badges or {}) do if got then n = n + 1 end end return n end
    function has(_, n) return (game.player.badges or {})[n] end
  else
    local Profile = require("src.core.game4.Profile")
    function count() return game.player.badges or 0 end
    function has(region, n) return Profile.hasBadge(game.player, n - 1 + (region == "kanto" and 8 or 0)) end
  end
  local state = rule._state({ plan = plan, gates = gates, has = has, count = count, idOf = function(slug) return ids[slug] end })
  local byMap, byClerk = {}, {}
  for key, at in pairs(data.where[platform]) do
    if at.map then byMap[at.map] = key else byClerk[at.clerk] = key end
  end
  -- first: the clerk every Mart has
  function state.add(p, clerk, first, list)
    if p ~= game.player then return list end
    local key
    if first then key = byMap[p.map] else key = byClerk[clerk] end
    if not key then return list end
    local out, there = {}, {}
    for i, id in ipairs(list) do out[i], there[id] = id, true end
    for _, id in ipairs(state.ids(key)) do if not there[id] then out[#out + 1] = id end end
    return out
  end

  local module, name = require(five and "src.core.game5.script.Shops" or "src.core.game4.Mart"), five and "offer" or "stock"
  local hub = module.__ndxTowns
  if not hub then
    hub = {}
    local original = module[name]
    if type(original) ~= "function" then error("no " .. name, 0) end
    if five then
      module.offer = function(g, shop)
        local offer = original(g, shop)
        if hub.on and not offer.prices then offer.items = hub.on.add(g.player, shop, shop == 0xff, offer.items) end
        return offer
      end
    else
      module.stock = function(p, clerk)
        local list = original(p, clerk)
        if not hub.on or clerk == "early" or p.map == 68 then return list end
        return hub.on.add(p, clerk, type(clerk) ~= "number", list)
      end
    end
    module.__ndxTowns = hub
  end
  hub.on = state
  state.plan = plan
  return state, function() if hub.on == state then hub.on = nil end end
end

return Marts
