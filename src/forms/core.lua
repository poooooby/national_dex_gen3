-- Form changes that are not evolutions (data/form_changes.lua): the rules, for every game. A form
-- is a species of its own in this mod (a slot with its stats, types, ability, picture and cry),
-- and a change moves one Pokemon between its base and that form.
--
-- Nothing here knows an engine. The game's side (src/forms/gen3.lua, gen12.lua) hands a `host`:
--   keyOf(id)            what mon.species holds for this species id, nil when the game lacks it
--   speciesOf(mon)       the mon's species, as keyOf spells it
--   setSpecies(mon, key) the mon becomes that species: stats, types, ability; HP follows the
--                        max HP as an evolution's does. No Pokedex entry, no rename, no event.
--   status(mon)          "FRZ" | "SLP" | "PSN" | "BRN" | "PAR" | nil
--   isNight()            src/clock.lua's night
--   name(mon)            the name a message shows
--   changed(mon, rule, toForm)   optional: after a change (the Pokedex, the cry)
-- and, for the rules that need them (each optional; a rule that needs a missing one never fires):
--   held(mon)            the slug of the item it holds ("griseous-orb"), or nil
--   knows(mon, n) / forget(mon, n) / learn(mon, n) -> learned / replace(mon, from, to) /
--   moveCount(mon)       its moves, by National move number (learn only fills a free slot)
--   bag(mon, create)     a table saved with the Pokemon (the timer's day, a fusion's partner)
--   day()                today, as a day count
--   partyMax             how many a party holds (6)
--
--   local F = Forms.new(data, host)
--   F.use(mon, slug, ctx) -> ok, text, rule, toForm   an item used on it from the Bag
--                                                     (ctx.party: the party, for a fusion)
--   F.sync(mon) -> changed, text          what it holds / knows decides its form
--   F.revert(mon, event) -> done, text    event: "night" | "status" | "pc" | "daycare" | "timer"
--   F.tick(mon) -> done, text             night, status, timer and sync (outside a battle)
--   F.sweep(list, event) / F.tickAll(list) -> how many changed
--   F.watching(list) -> something in the list needs the periodic check
--   F.formRule(mon) -> the rule of the kept form it is in, or nil
--   F.baseKeyOf(mon) -> its base species, when a rule knows its family
--   F.battleRule(baseKey, formId) / F.enterRule(mon)   for the battle presenters
local Forms = {}

Forms.NO_EFFECT = "It won't have any effect."
Forms.CHANGED = "%s changed Forme!"
Forms.NO_ROOM = "The party is full!"

local function listOf(v)
  if v == nil then return {} end
  return type(v) == "table" and v or { v }
end

function Forms.new(data, host)
  local F = { host = host, rules = {}, byForm = {}, byBase = {}, items = {}, byId = {} }
  for _, it in ipairs(type(data) == "table" and data.items or {}) do F.items[it.slug] = it end
  for _, r in ipairs(type(data) == "table" and data.rules or {}) do
    local baseKey, formKey = host.keyOf(r.base), host.keyOf(r.form)
    if baseKey ~= nil and formKey ~= nil then
      local rule = { base = r.base, form = r.form, baseKey = baseKey, formKey = formKey,
        scope = r.scope or "kept", change = r.change or {}, revert = r.revert or {}, text = r.text or {},
        learn = r.learn, swap = r.swap, fallback = r.fallback, hp = r.hp, fx = r.fx, toBase = formKey == baseKey }
      F.rules[#F.rules + 1] = rule
      F.byId[r.form] = rule
      if not rule.toBase then F.byForm[formKey] = rule end
      local list = F.byBase[baseKey] or {}
      list[#list + 1] = rule
      F.byBase[baseKey] = list
    end
  end

  local function say(rule, which, mon)
    return (rule.text[which] or rule.text.change or Forms.CHANGED):format(host.name(mon) or "It")
  end
  -- a rule's line for this Pokemon: the change's, or (toForm false) the way back's
  function F.line(rule, toForm, mon)
    return say(rule, toForm == false and "revert" or "change", mon)
  end

  -- the base species of this Pokemon's family, when a rule knows it
  function F.baseKeyOf(mon)
    if type(mon) ~= "table" then return nil end
    local sp = host.speciesOf(mon)
    if F.byBase[sp] then return sp end
    local rule = F.byForm[sp]
    return rule and rule.baseKey or nil
  end

  -- the rule of the form this Pokemon is in (a kept form: the only kind a saved Pokemon holds)
  function F.formRule(mon)
    if type(mon) ~= "table" then return nil end
    local rule = F.byForm[host.speciesOf(mon)]
    return rule and rule.scope == "kept" and rule or nil
  end

  -- the rule an item used on this Pokemon (in its base form) starts
  function F.itemRule(mon, slug)
    if type(mon) ~= "table" then return nil end
    for _, rule in ipairs(F.byBase[host.speciesOf(mon)] or {}) do
      if rule.change.item == slug and not rule.toBase then return rule end
    end
    return nil
  end

  -- what refuses a change now: "night" | "status" | nil
  function F.refused(rule, mon)
    local unless = rule.change.unless
    if not unless then return nil end
    if unless.night and host.isNight() then return "night" end
    if unless.status and host.status(mon) == unless.status then return "status" end
    return nil
  end

  -- ---- the moves a form brings
  local function leaveMoves(mon, rule)
    if not host.knows then return end
    for _, pair in ipairs(rule.swap or {}) do
      if host.knows(mon, pair[2]) then
        if host.knows(mon, pair[1]) then host.forget(mon, pair[2]) else host.replace(mon, pair[2], pair[1]) end
      end
    end
    if rule.learn and host.knows(mon, rule.learn) then host.forget(mon, rule.learn) end
  end
  local function enterMoves(mon, rule)
    if not host.knows then return end
    for _, pair in ipairs(rule.swap or {}) do
      if host.knows(mon, pair[1]) and not host.knows(mon, pair[2]) then host.replace(mon, pair[1], pair[2]) end
    end
    if rule.learn and not host.knows(mon, rule.learn) then host.learn(mon, rule.learn) end
  end

  -- the Pokemon goes from the form of `from` (nil: its base) to that of `to` (nil: its base)
  local function set(mon, from, to, baseKey)
    local fallback = (from and from.fallback) or (to and to.fallback)
    if from then
      leaveMoves(mon, from)
      local bag = host.bag and host.bag(mon, false)
      if bag then bag.formDay = nil end
    end
    host.setSpecies(mon, to and to.formKey or baseKey)
    if to then
      enterMoves(mon, to)
      if to.revert.days and host.bag and host.day then host.bag(mon, true).formDay = host.day() end
    end
    if fallback and host.moveCount and host.moveCount(mon) == 0 then host.learn(mon, fallback) end
    if host.changed then host.changed(mon, to or from, to ~= nil) end
  end

  -- ---- fusions: the partner is kept with the fused Pokemon
  local function partnerIn(party, rule, mon)
    local key = host.keyOf(rule.change.fuse)
    if key == nil or type(party) ~= "table" then return nil end
    for i, other in ipairs(party) do
      if other ~= mon and type(other) == "table" and not other.isEgg and host.speciesOf(other) == key then
        return i
      end
    end
    return nil
  end

  -- an item used from the Bag -> true, the line, the rule, became a form | false, why not
  function F.use(mon, slug, ctx)
    if type(mon) ~= "table" or mon.isEgg then return false, Forms.NO_EFFECT end
    local baseKey = F.baseKeyOf(mon)
    if not baseKey then return false, Forms.NO_EFFECT end
    local cur = F.formRule(mon)
    local party = type(ctx) == "table" and ctx.party or nil
    local list = F.byBase[baseKey]

    -- on the form itself: the same item ends it (a toggle, a fusion split apart)
    if cur and cur.change.item == slug and (cur.change.toggle or cur.change.fuse) then
      if cur.change.fuse then
        local bag = host.bag and host.bag(mon, false)
        local partner = bag and bag.fused
        if type(partner) == "table" then
          if type(party) ~= "table" or #party >= (host.partyMax or 6) then return false, Forms.NO_ROOM end
          bag.fused = nil
          party[#party + 1] = partner
        end
      end
      set(mon, cur, nil, baseKey)
      return true, say(cur, "revert", mon), cur, false
    end

    -- the item steps through the species' forms and back to the base
    local cycle = {}
    for _, rule in ipairs(list) do
      if rule.change.item == slug and rule.change.cycle and rule.scope == "kept" then cycle[#cycle + 1] = rule end
    end
    if #cycle > 0 then
      local at = 0
      for i, rule in ipairs(cycle) do if rule == cur then at = i end end
      if cur and at == 0 then return false, Forms.NO_EFFECT end
      local to = cycle[at + 1]
      set(mon, cur, to, baseKey)
      return true, say(to or cur, to and "change" or "revert", mon), to or cur, to ~= nil
    end

    for _, rule in ipairs(list) do
      local c = rule.change
      if c.item == slug and rule.scope == "kept" and rule ~= cur and (cur == nil or c.any) then
        if rule.toBase then
          if cur then
            set(mon, cur, nil, baseKey)
            return true, say(rule, "change", mon), rule, false
          end
        elseif not F.refused(rule, mon) then
          local at
          if c.fuse then
            at = partnerIn(party, rule, mon)
            if not (at and host.bag) then at = false end
          end
          if at ~= false then
            if at then host.bag(mon, true).fused = table.remove(party, at) end
            set(mon, cur, rule, baseKey)
            return true, say(rule, "change", mon), rule, true
          end
        end
      end
    end
    return false, Forms.NO_EFFECT
  end

  -- ---- what it holds or knows decides its form
  local function holds(mon, held)
    local slug = host.held and host.held(mon)
    if not slug then return false end
    for _, want in ipairs(listOf(held)) do
      if want == slug then return true end
    end
    return false
  end
  local function syncRule(rule)
    return rule.scope == "kept" and (rule.change.held ~= nil or rule.change.knows ~= nil)
  end
  -- -> the family has such rules, the rule it should be in (nil: the base)
  local function wanted(mon, baseKey)
    local has = false
    for _, rule in ipairs(F.byBase[baseKey] or {}) do
      if syncRule(rule) then
        has = true
        local c = rule.change
        if c.held ~= nil and holds(mon, c.held) then return true, rule end
        if c.knows ~= nil and host.knows and host.knows(mon, c.knows) then return true, rule end
      end
    end
    return has, nil
  end
  function F.sync(mon)
    if type(mon) ~= "table" or mon.isEgg then return false end
    local baseKey = F.baseKeyOf(mon)
    if not baseKey then return false end
    local has, want = wanted(mon, baseKey)
    if not has then return false end
    local cur = F.formRule(mon)
    if cur == want or (cur and not syncRule(cur)) then return false end
    set(mon, cur, want, baseKey)
    return true, say(want or cur, want and "change" or "revert", mon), want or cur
  end

  -- the rule that changes this Pokemon as it enters a battle (Zacian's Rusted Sword), or nil
  function F.enterRule(mon)
    if type(mon) ~= "table" then return nil end
    for _, rule in ipairs(F.byBase[host.speciesOf(mon)] or {}) do
      if rule.scope ~= "kept" and rule.change.held ~= nil and holds(mon, rule.change.held) then return rule end
    end
    return nil
  end
  -- a battle form of this base species, by the form's id
  function F.battleRule(baseKey, formId)
    for _, rule in ipairs(F.byBase[baseKey] or {}) do
      if rule.form == formId then return rule end
    end
    return nil
  end

  -- does this event end the form the Pokemon is in?
  function F.ends(mon, event)
    local rule = F.formRule(mon)
    if not rule then return nil end
    local revert = rule.revert
    if event == "night" then return revert.night and host.isNight() and rule or nil end
    if event == "status" then return revert.status and host.status(mon) == revert.status and rule or nil end
    if event == "timer" then
      if not (revert.days and host.bag and host.day) then return nil end
      local bag = host.bag(mon, false)
      local since = bag and tonumber(bag.formDay)
      return since and host.day() - since >= revert.days and rule or nil
    end
    return revert[event] and rule or nil
  end

  function F.revert(mon, event)
    local rule = F.ends(mon, event)
    if not rule then return false end
    set(mon, rule, nil, rule.baseKey)
    return true, say(rule, "revert", mon), rule
  end

  function F.tick(mon)
    for _, event in ipairs({ "night", "status", "timer" }) do
      local done, text, rule = F.revert(mon, event)
      if done then return done, text, rule end
    end
    return F.sync(mon)
  end

  local function each(list, fn)
    local n = 0
    if type(list) ~= "table" then return 0 end
    for _, mon in pairs(list) do
      if type(mon) == "table" and fn(mon) then n = n + 1 end
    end
    return n
  end
  function F.sweep(list, event) return each(list, function(mon) return F.revert(mon, event) end) end
  function F.tickAll(list) return each(list, F.tick) end
  function F.syncAll(list) return each(list, F.sync) end

  -- a battle form of this Pokemon's family changes its HP (Zygarde Complete): the game's side
  -- puts its own max HP back after a battle
  function F.battleHp(mon)
    for _, rule in ipairs(F.byBase[F.baseKeyOf(mon) or false] or {}) do
      if rule.hp then return true end
    end
    return false
  end

  function F.watching(list)
    if type(list) ~= "table" then return false end
    for _, mon in pairs(list) do
      if type(mon) == "table" then
        local rule = F.formRule(mon)
        if rule and (rule.revert.night or rule.revert.status or rule.revert.days) then return true end
        local baseKey = F.baseKeyOf(mon)
        if baseKey and (wanted(mon, baseKey)) then return true end
      end
    end
    return false
  end

  return F
end

return Forms
