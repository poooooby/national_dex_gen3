-- The Mega Stones, Z-Crystals and Tera Shards the Marts sell (data/gimmick_marts.lua): each town's
-- Mart its own theme, the League's Mart what fits no town. A town's items appear once its Gym is
-- beaten, and each item no sooner than the POWER EXPRESS machine sells it (its badge count).
--
-- The shelf is decided each time a Mart opens, so a badge won mid-game shows at the next visit:
--   Gen 3: a wrap of Marts.itemsFor (src.core.game3.marts), which hands out the store's list;
--          the list keeps its identity (shop_menu finds a store by it), so ours are taken off and
--          put back on it in place. A store is known by its original stock (`where.gen3`).
--   Red:   a wrap of ShopMenu.new (src.ui.ShopMenu): the clerk's stock, copied with ours, by the
--          map the clerk stands on.
--   Gold:  a wrap of MartMenu.inventory (src.ui.gen2.MartMenu): the store's list, copied with
--          ours, by the start of its stock.
-- Each wrap is made once a process (games switch in-process) and asks the copy the last install
-- left on its hub, which knows the running game.
--
-- M.plan is engine-free (tests/gimmick_marts_test.lua).

local M = {}

-- What each store of `game` sells: { platform, stores = { key = { region, badge, items } },
-- order = { keys } } or nil for a game the data does not cover. `all` is every gimmick item on
-- sale, in the machine's order (the League's list keeps that order).
function M.plan(data, game, all)
  local plat = data.platforms and data.platforms[game]
  if not plat then return nil end
  local platform = plat[1]
  local where = data.where[platform] or {}
  local plan = { platform = platform, stores = {}, order = {} }
  for i = 2, #plat do
    local regionName = plat[i]
    local region = data.regions[regionName]
    local placed = {}
    for _, s in ipairs(region.stores) do
      if where[s.key] then
        plan.stores[s.key] = { region = regionName, badge = s.badge, items = s.items }
        plan.order[#plan.order + 1] = s.key
        if not s.extra then
          for _, slug in ipairs(s.items) do placed[slug] = true end
        end
      end
    end
    -- the game's League (its first region's): whatever no store of that region sells
    if i == 2 and where[region.league] then
      local rest = {}
      for _, slug in ipairs(all) do
        if not placed[slug] then rest[#rest + 1] = slug end
      end
      plan.stores[region.league] = { region = regionName, items = rest, league = true }
      plan.order[#plan.order + 1] = region.league
    end
  end
  return plan
end

-- The slugs `key` sells now. has(region, n): the player holds that region's Gym badge n;
-- count(): badges held; gates[slug]: the machine's badge count for that item.
function M.shelf(plan, key, has, count, gates)
  local store = plan and plan.stores[key]
  if not store then return {} end
  if store.badge and not has(store.region, store.badge) then return {} end
  local n, out = count(), {}
  for _, slug in ipairs(store.items) do
    if n >= (gates[slug] or 0) then out[#out + 1] = slug end
  end
  return out
end

-- Every slug on the POWER EXPRESS machine, in its order, and its badge gates.
function M.fromMachine(machines)
  for _, m in ipairs(machines or {}) do
    if m.id == "power" then
      local all = {}
      for _, tab in ipairs(m.tabs or {}) do
        for _, slug in ipairs(tab.add or {}) do all[#all + 1] = slug end
      end
      return all, m.badges or {}
    end
  end
  return {}, {}
end

local function sameList(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do
    if tonumber(a[i]) ~= tonumber(b[i]) then return false end
  end
  return true
end

local function startsWith(list, prefix)
  if #list < #prefix then return false end
  for i = 1, #prefix do
    if list[i] ~= prefix[i] then return false end
  end
  return true
end

local function contains(list, id)
  for _, v in ipairs(list) do
    if v == id then return true end
  end
  return false
end

-- A store's list copied, with `ids` after it (none twice).
local function withIds(list, ids)
  if #ids == 0 then return list end
  local out = {}
  for i, v in ipairs(list) do out[i] = v end
  for _, id in ipairs(ids) do
    if not contains(out, id) then out[#out + 1] = id end
  end
  return out
end

-- The state every install leaves on its hub.
-- opts: plan, gates, idOf(slug) -> this game's item id or nil, has(region, n), count()
local function state(opts)
  local st = {}
  -- this game's ids for what `key` sells now
  function st.ids(key)
    local okH, slugs = pcall(M.shelf, opts.plan, key, opts.has, opts.count, opts.gates)
    local out = {}
    if not okH then return out end
    for _, slug in ipairs(slugs) do
      local id = opts.idOf(slug)
      if id ~= nil then out[#out + 1] = id end
    end
    return out
  end
  -- every id any store here may sell (Gen 3 takes these off a list before restocking it)
  function st.allIds()
    if st._all then return st._all end
    local set = {}
    for _, key in ipairs(opts.plan.order) do
      for _, slug in ipairs(opts.plan.stores[key].items) do
        local id = opts.idOf(slug)
        if id ~= nil then set[id] = true end
      end
    end
    st._all = set
    return set
  end
  return st
end
M._state = state

-- ------------------------------------------------------------------------------------- Gen 3

-- opts: require, plan, where (data.where.gen3), gates, idOf, log
function M.installGen3(opts)
  local okM, Marts = pcall(opts.require, "src.core.game3.marts")
  if not (okM and type(Marts) == "table" and type(Marts.itemsFor) == "function") then return false end
  local engine = function(name)
    local ok, m = pcall(opts.require, name)
    return ok and m or nil
  end
  local function store()
    local Space = engine("src.core.game3.scripting.space")
    if Space and Space.store then return Space.store end
    local Runtime = engine("src.core.game3.runtime")
    return Runtime and Runtime.getSession and Runtime.getSession() or nil
  end
  local st = state({ plan = opts.plan, gates = opts.gates, idOf = opts.idOf,
    count = function()
      local Flags = engine("src.core.game3.scripting.flags")
      return Flags and Flags.countBadges and tonumber(Flags.countBadges(store())) or 0
    end,
    has = function(_, n)
      local Flags = engine("src.core.game3.scripting.flags")
      local mask = Flags and Flags.getBadgesMask and tonumber(Flags.getBadgesMask(store())) or 0
      return math.floor(mask / 2 ^ (n - 1)) % 2 == 1
    end })
  -- which store a list is (its stock with none of ours)
  function st.match(list)
    local ours, raw = st.allIds(), {}
    for _, v in ipairs(list) do
      if not ours[tonumber(v)] then raw[#raw + 1] = v end
    end
    for _, key in ipairs(opts.plan.order) do
      for _, stock in ipairs(opts.where[key] or {}) do
        if sameList(raw, stock) then return key end
      end
    end
    return false
  end
  -- the list in place: ours off, today's back on
  function st.restock(list, key)
    local ours, keep = st.allIds(), {}
    for _, v in ipairs(list) do
      if not ours[tonumber(v)] then keep[#keep + 1] = v end
    end
    for _, id in ipairs(st.ids(key)) do
      if not contains(keep, id) then keep[#keep + 1] = id end
    end
    for i = #list, 1, -1 do list[i] = nil end
    for i, v in ipairs(keep) do list[i] = v end
  end
  st.keyOf = setmetatable({}, { __mode = "k" })

  local hub = Marts.__ndxGimmickMarts
  if not hub then
    hub = {}
    Marts.__ndxGimmickMarts = hub
    local orig = Marts.itemsFor
    Marts.itemsFor = function(key)
      local items, entry = orig(key)
      local cur = hub.state
      if cur and type(items) == "table" then
        local ok, err = pcall(function()
          local k = cur.keyOf[items]
          if k == nil then
            k = cur.match(items)
            cur.keyOf[items] = k
          end
          if k then cur.restock(items, k) end
        end)
        if not ok and hub.log then hub.log:warn("Mart stock: %s", tostring(err)) end
      end
      return items, entry
    end
  end
  hub.state, hub.log = st, opts.log
  return true
end

-- ------------------------------------------------------------------------------ Red / Gold

-- opts: require, generation, plan, where (data.where.gen1 / gen2), gates, idOf, game() -> the
-- live game, log
function M.installGen12(opts)
  local engine = function(name)
    local ok, m = pcall(opts.require, name)
    return ok and m or nil
  end
  local function save()
    local g = opts.game()
    return type(g) == "table" and g.save or nil
  end
  local has, count
  if opts.generation == 1 then
    local Badges = engine("src.inventory.Badges")
    if not Badges then return false end
    local function list()
      local g = opts.game()
      return Badges.list(type(g) == "table" and g.data or nil)
    end
    has = function(_, n)
      local s, entry = save(), list()[n]
      local inv = s and s.inventory
      return (inv and entry and inv[Badges.itemFor(entry)]) and true or false
    end
    count = function()
      local g = opts.game()
      local ok, n = pcall(Badges.count, type(g) == "table" and g.data or nil, save())
      return ok and tonumber(n) or 0
    end
  else
    local function owned(region)
      local s = save()
      local p = s and s.player or {}
      return (region == "kanto" and p.kantoBadges or p.badges) or {}
    end
    -- (Gold keeps a won badge by name, save.player.badges.ZEPHYR; an old save by number)
    local FieldMoves = engine("src.world.gen2.FieldMoves") or {}
    local NAMES = {
      johto = FieldMoves.JOHTO_BADGES or { "ZEPHYR", "HIVE", "PLAIN", "FOG", "MINERAL", "STORM", "GLACIER", "RISING" },
      kanto = FieldMoves.KANTO_BADGES or { "BOULDER", "CASCADE", "THUNDER", "RAINBOW", "SOUL", "MARSH", "VOLCANO", "EARTH" },
    }
    has = function(region, n)
      local list = owned(region)
      local name = (NAMES[region] or {})[n]
      return (name and list[name] == true) or list[n] == true
    end
    count = function()
      local n = 0
      for _, region in ipairs({ "johto", "kanto" }) do
        for _, v in pairs(owned(region)) do if v then n = n + 1 end end
      end
      return n
    end
  end
  local st = state({ plan = opts.plan, gates = opts.gates, idOf = opts.idOf, has = has, count = count })

  if opts.generation == 1 then
    local ShopMenu = engine("src.ui.ShopMenu")
    if not (ShopMenu and type(ShopMenu.new) == "function") then return false end
    -- the store: by the map the clerk stands on (and an item its stock holds, where a map has two)
    function st.keyFor(stock)
      local g = opts.game()
      local ow = type(g) == "table" and g.overworld or nil
      local label = ow and ow.map and ow.map.def and ow.map.def.label
      if not label then return nil end
      for _, key in ipairs(opts.plan.order) do
        local w = opts.where[key]
        if w and w.map == label and (not w.has or contains(stock, w.has)) then return key end
      end
      return nil
    end
    local hub = ShopMenu.__ndxGimmickMarts
    if not hub then
      hub = {}
      ShopMenu.__ndxGimmickMarts = hub
      local orig = ShopMenu.new
      ShopMenu.new = function(game, stock, ...)
        local cur = hub.state
        if cur and type(stock) == "table" then
          local ok, more = pcall(function()
            local key = cur.keyFor(stock)
            return key and withIds(stock, cur.ids(key)) or stock
          end)
          if ok then stock = more elseif hub.log then hub.log:warn("Mart stock: %s", tostring(more)) end
        end
        return orig(game, stock, ...)
      end
    end
    hub.state, hub.log = st, opts.log
    return true
  end

  local MartMenu = engine("src.ui.gen2.MartMenu")
  if not (MartMenu and type(MartMenu.inventory) == "function") then return false end
  -- the store: by the start of its stock
  function st.keyFor(list)
    for _, key in ipairs(opts.plan.order) do
      local w = opts.where[key]
      if w and startsWith(list, w) then return key end
    end
    return nil
  end
  local hub = MartMenu.__ndxGimmickMarts
  if not hub then
    hub = {}
    MartMenu.__ndxGimmickMarts = hub
    local orig = MartMenu.inventory
    MartMenu.inventory = function(marts, martId, ...)
      local list = orig(marts, martId, ...)
      local cur = hub.state
      if cur and type(list) == "table" then
        local ok, more = pcall(function()
          local key = cur.keyFor(list)
          return key and withIds(list, cur.ids(key)) or list
        end)
        if ok then return more end
        if hub.log then hub.log:warn("Mart stock: %s", tostring(more)) end
      end
      return list
    end
  end
  hub.state, hub.log = st, opts.log
  return true
end

return M
