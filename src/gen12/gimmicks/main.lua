-- Mega Evolution, Primal Reversion, Z-Moves and Terastallization on Red to Crystal: the part
-- outside the battle (the battle is src/gen12/gimmicks/battle.lua over the same core,
-- src/gimmicks/core.lua).
--
--   G = Main.new(opts)   opts: { mod, generation, require, Core, data = data/gimmicks.lua, log,
--                                game = fn -> the running game (save, data, stack),
--                                national = fn(move id) -> National number, formBase = { [form] = base } }
--   G.register()         the items (key items, Mega Stones, orbs, Z-Crystals, Tera Shards), while
--                        mods load; a Tera Shard is used on a Pokemon from the Bag
--   G.teraTypeOf(mon)    its Tera Type: the saved one (mon.extra.national_dex_gen3.teraType), else
--                        one of its own types picked by its DVs (nothing written)
--   G.useShard(it, mon)  -> done, line, kept
--   G.has(id)            the item is in the Bag
--   G.badges()           the Gym Badges earned (Red: Badges.count; Gold: Johto + Kanto)
--   G.typeName(t)        a cart type id -> the modern name ("PSYCHIC_TYPE" -> "PSYCHIC")
--
-- Items keep their Gen 3 numbers on Gold (data/gimmicks.lua `index`); Red's items have none.

local Main = {}

Main.GEN1_SHARD = "NATIONAL_DEX_GEN3_TERA_SHARD"
local NO_EFFECT = "It won't have any\neffect."
local NAMES = { PSYCHIC_TYPE = "PSYCHIC" }

function Main.new(opts)
  local mod, gen, Core, data, log = opts.mod, opts.generation, opts.Core, opts.data or {}, opts.log
  local G = { items = {}, byId = {}, data = data, Core = Core }

  local function req(name)
    local ok, m = pcall(opts.require, name)
    return ok and type(m) == "table" and m or nil
  end
  local function game()
    local ok, g = pcall(opts.game or function() end)
    return ok and type(g) == "table" and g or nil
  end

  function G.typeName(t)
    if t == nil then return nil end
    return NAMES[t] or tostring(t)
  end

  -- the shared rules (src/gimmicks/core.lua) over a party Pokemon: its form id is its species id
  -- (forms are species of their own here), its base the form's base species
  local formBase = opts.formBase or {}
  G.core = Core.new(data, {
    formId = function(mon) return type(mon) == "table" and mon.species or nil end,
    baseId = function(id) return formBase[id] or id end,
    knows = function(mon, national)
      local list = type(mon) == "table" and mon.moves or {}
      for _, e in ipairs(list) do
        local id = type(e) == "table" and (e.id or e.move) or e
        if id and opts.national and opts.national(id) == national then return true end
      end
      return false
    end,
    moveNational = function(id) return opts.national and opts.national(id) or nil end,
    heldId = function(mon)
      if gen == 1 then
        local x = type(mon) == "table" and type(mon.extra) == "table" and mon.extra.national_dex_gen3
        return type(x) == "table" and x.item or nil
      end
      return type(mon) == "table" and mon.item or nil
    end,
  })

  local function ownTypes(mon)
    local g = game()
    local rec = g and g.data and g.data.pokemon and g.data.pokemon[mon.species]
    local ts = type(mon.types) == "table" and mon.types or (rec and rec.types) or {}
    local out = {}
    out[1] = G.typeName(ts[1])
    if ts[2] and ts[2] ~= ts[1] then out[2] = G.typeName(ts[2]) end
    return out
  end
  local function seedOf(mon)
    local d = type(mon.dvs) == "table" and mon.dvs or {}
    return (tonumber(d.attack or d.atk) or 0) + (tonumber(d.defense or d.def) or 0)
      + (tonumber(d.speed or d.spe) or 0) + (tonumber(d.special or d.spc) or 0)
  end

  function G.teraTypeOf(mon)
    if type(mon) ~= "table" then return nil end
    local x = type(mon.extra) == "table" and mon.extra.national_dex_gen3
    local saved = type(x) == "table" and x.teraType or nil
    local own = ownTypes(mon)
    local ok, t = pcall(G.core.teraType, G.core, mon, own, seedOf(mon), saved)
    return ok and t or own[1]
  end

  function G.badges()
    local g = game()
    local s = g and g.save
    if not s then return nil end
    if gen == 1 then
      local B = req("src.inventory.Badges")
      if B and B.count then
        local ok, n = pcall(B.count, g.data, s)
        if ok and tonumber(n) then return tonumber(n) end
      end
      return 0
    end
    local n, p = 0, s.player or {}
    for _, list in ipairs({ p.badges or {}, p.kantoBadges or {} }) do
      for _, v in pairs(list) do if v then n = n + 1 end end
    end
    return n
  end

  local function bagCount(id)
    local g, Bag = game(), req("src.inventory.Bag")
    if not (g and g.save and Bag and Bag.rows) then return 0 end
    local n = 0
    local ok, rows = pcall(Bag.rows, g.save, g.data)
    for _, r in ipairs(ok and rows or {}) do
      if r.id == id then n = n + (tonumber(r.count) or 0) end
    end
    return n
  end
  -- a key item in the Bag or put away in the PC (save.pcItems, by id), as the hand-over counts it
  -- (src/charms.lua C.has)
  function G.has(id)
    if bagCount(id) > 0 then return true end
    local g = game()
    local pc = g and type(g.save) == "table" and g.save.pcItems
    local n = type(pc) == "table" and pc[id]
    return n == true or (tonumber(n) or 0) > 0
  end
  G.bagCount = bagCount

  local function monName(mon)
    local n = mon.nickname
    if type(n) == "string" and n ~= "" then return n end
    local g = game()
    local rec = g and g.data and g.data.pokemon and g.data.pokemon[mon.species]
    return (rec and rec.name) or tostring(mon.species or "It")
  end

  -- -> done, line, kept (the effect takes the one used; the rest are taken here)
  function G.useShard(it, mon)
    if not (it and type(mon) == "table") then return false, NO_EFFECT end
    local have = bagCount(it.id)
    local ok, done, t = pcall(G.core.useShard, G.core, mon, it.type, have, G.teraTypeOf(mon))
    if not ok then return false, NO_EFFECT end
    local lines = Core.SHARD_LINES or {}
    if not done then
      local why = t
      local line = lines[why] or NO_EFFECT
      if why == "few" then line = line:format((data.tera or {}).shardsNeeded or 50) end
      return false, line
    end
    mon.extra = type(mon.extra) == "table" and mon.extra or {}
    local x = type(mon.extra.national_dex_gen3) == "table" and mon.extra.national_dex_gen3 or {}
    mon.extra.national_dex_gen3 = x
    x.teraType = t
    local need = tonumber((data.tera or {}).shardsNeeded) or 50
    local g, Bag = game(), req("src.inventory.Bag")
    if need > 1 and g and g.save and Bag then pcall(Bag.remove, g.save, it.id, need - 1, g.data) end
    return true, (lines.done or "%s's TERA TYPE\nis now %s!"):format(monName(mon), t)
  end

  local function gen1Use(ctx)
    local done, line = G.useShard(G.byId[ctx and ctx.itemId], ctx and ctx.target)
    return done and "consumed" or "failed", { line }
  end
  local function gen2Use(ctx)
    if not ctx or ctx.battle then return { used = false, text = NO_EFFECT } end
    local done, line = G.useShard(G.byId[ctx.item], ctx.mon)
    return { used = done == true, text = line }
  end

  function G.register()
    local items, effects = mod.content.items, mod.content.item_effects
    if not items then return 0 end
    local firstError, failed = nil, 0
    if gen == 1 and effects then
      local ok, err = pcall(effects.register, effects, Main.GEN1_SHARD,
        { use = gen1Use, needsTarget = true, battle = false })
      if not ok then firstError = tostring(err) end
    end
    for _, it in ipairs(data.items or {}) do
      local shard, key = it.kind == "teraShard", it.kind == "key"
      local rec = { id = it.id, name = it.gen2Name or it.name, price = it.price or 0 }
      if gen == 1 then
        if shard then rec.effect, rec.needsTarget = Main.GEN1_SHARD, true end
        if key then rec.keyItem, rec.tossable = true, false end
      else
        rec.index = it.index
        rec.pocket = key and "KEY_ITEM" or "ITEM"
        rec.fieldMenu = shard and "ITEMMENU_PARTY" or "ITEMMENU_NOUSE"
        rec.battleMenu = "ITEMMENU_NOUSE"
        rec.canToss, rec.canSelect = not key, false
        rec.heldEffect, rec.heldParameter = "HELD_NONE", 0
        rec.description = it.gen2Description
      end
      local ok, err = true, nil
      if items:get(it.id) == nil then
        ok, err = pcall(items.register, items, it.id, rec)
        if ok and gen == 2 and shard and effects then
          ok, err = pcall(effects.register, effects, it.id,
            { action = "train", field = true, needsTarget = true, use = gen2Use })
        end
      end
      if ok then
        G.items[#G.items + 1] = it.id
        G.byId[it.id] = it
      else
        failed = failed + 1
        firstError = firstError or (it.id .. ": " .. tostring(err))
      end
    end
    if firstError and log then log:warn("%d battle gimmick item(s) not registered; first: %s", failed, firstError) end
    return #G.items
  end

  return G
end

return Main
