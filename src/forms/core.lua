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
--   season()             "spring" | "summer" | "autumn" | "winter"
--   partyMax             how many a party holds (6)
--   personality(mon)     its personality (Gen 1/2: the DVs as one number x 65536), for the looks
--   nature(mon)          its own nature, 0-24 (never a Mint's); personality % 25 when missing
--   female(mon, ratio)   would it be female at that gender ratio (Gen 3's scale)
--
--   local F = Forms.new(data, host, looks)          looks: data/form_looks.lua (optional)
--   F.use(mon, slug, ctx) -> ok, text, rule, toForm   an item used on it from the Bag
--                                                     (ctx.party: the party, for a fusion)
--   F.usable(mon, slug, ctx) -> bool, why not        would F.use do something now (nothing changes)
--   F.note(mon) -> "days", n | "fused", name       what its summary says about its form
--   F.sync(mon) -> changed, text          what it holds / knows, or the season, decides its form
--   F.cloak(mon, terrain) -> changed, text  the ground of a battle decides its form (Burmy)
--   F.revert(mon, event) -> done, text    event: "night" | "status" | "pc" | "daycare" | "timer"
--   F.tick(mon) -> done, text             night, status, timer and sync (outside a battle)
--   F.sweep(list, event) / F.tickAll(list) -> how many changed
--   F.settle(mon) -> done                 a SAVED Pokemon in a form only a battle makes (made in
--                                         a save editor, handed out by slot) goes back to its base.
--                                         Never during a battle: Gold's battle forms are on the
--                                         battling Pokemon itself until it leaves.
--   F.keep(list) -> how many changed      what a PC box holds: no form the PC ends, none a battle
--                                         makes, and the form its held item / moves decide
--   F.fused(mon) -> its partner           the Pokemon kept with a fused one, or nil
--   F.watching(list) -> something in the list needs the periodic check
--   F.formRule(mon) -> the rule of the kept form it is in, or nil
--   F.baseKeyOf(mon) -> its base species, when a rule knows its family
--   F.enterRule(mon)                     for the battle presenters
--   F.look(mon) -> changed               the look it was born with (data/form_looks.lua): a
--                                        Vivillon of the base pattern becomes its own pattern
--   F.lookAll(list) -> how many changed
--   F.born(species, facts) -> species     the one a new Pokemon of `species` is, before there is one:
--                                        facts = a table with what the host reads a look from
--   F.lookKey(mon) -> key | nil          the look its facts give (also a battle-only one: Minior's Core)
local Forms = {}

Forms.NO_EFFECT = "It won't have any effect."
Forms.CHANGED = "%s changed Forme!"
Forms.NO_ROOM = "The party is full!"
Forms.AT_NIGHT = "It won't change at night."
Forms.IN_ITS_STATE = "It can't change the way it is now."
Forms.NEEDS_PARTNER = "It needs %s in the party."
Forms.DAYS_LEFT = "%s will turn back in %d day%s."
Forms.NEEDS_HEALTHY = "One that can battle must stay in the party."
Forms.FUSED_STAYS = "It is fused. Split it apart first."

-- How each changing form is reached, in a few words for the Pokedex FORMS page: { [form id] =
-- "GRACIDEA" | "HOLD GRISEOUS ORB" | "IN BATTLE" | ... }, from the rules alone (a rule's `hint`
-- says it in its own words). Forms reached by evolving, or caught as they are, have none.
-- `short`: for a narrow column: an item by its short name (its `hint`: "CATALOG"), a held item
-- without the HOLD. `verbs`: "USE GRACIDEA", for a page where an item alone would read as a name.
function Forms.hints(data, short, verbs)
  local brief = {}
  for _, it in ipairs(type(data) == "table" and data.items or {}) do
    if it.slug and it.hint then brief[it.slug] = it.hint end
  end
  local function words(slug)
    if short and brief[slug] then return brief[slug] end
    return (tostring(slug):upper():gsub("%-", " "))
  end
  local out = {}
  for _, r in ipairs(type(data) == "table" and data.rules or {}) do
    if r.form and r.form ~= r.base and not out[r.form] then
      local c, t = r.change or {}, nil
      if r.hint then t = short and r.shortHint or r.hint
      elseif c.item then t = (verbs and "USE " or "") .. words(c.item)
      elseif c.held then t = (short and "" or "HOLD ") .. words(type(c.held) == "table" and c.held[1] or c.held)
      elseif c.season then t = "IN " .. tostring(c.season):upper()
      elseif c.terrain then
        if short then t = c.terrain == "sandy" and "IN A CAVE" or "INDOORS"
        else t = c.terrain == "sandy" and "BATTLE IN A CAVE" or "BATTLE INDOORS" end
      elseif c.ability or r.scope ~= "kept" then t = "IN BATTLE" end
      out[r.form] = t
    end
  end
  return out
end

local function listOf(v)
  if v == nil then return {} end
  return type(v) == "table" and v or { v }
end

-- the bucket of n a personality falls in (the evolutions' `pick`: its upper half)
function Forms.bucket(personality, n)
  return (math.floor((tonumber(personality) or 0) / 65536) % 65536) % n
end

function Forms.new(data, host, looks)
  local F = { host = host, rules = {}, byForm = {}, byBase = {}, items = {}, byId = {}, notices = {}, muted = 0 }
  for _, it in ipairs(type(data) == "table" and data.items or {}) do F.items[it.slug] = it end
  for _, r in ipairs(type(data) == "table" and data.rules or {}) do
    local baseKey, formKey = host.keyOf(r.base), host.keyOf(r.form)
    if baseKey ~= nil and formKey ~= nil then
      local rule = { base = r.base, form = r.form, baseKey = baseKey, formKey = formKey, label = r.label, note = r.note, page = r.page,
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
    local was = host.speciesOf(mon)
    host.setSpecies(mon, to and to.formKey or baseKey)
    -- (a change nobody showed: the game's side tells the player when it next can)
    if F.muted == 0 and was ~= host.speciesOf(mon) then
      F.notices[#F.notices + 1] = { mon = mon, was = was, now = host.speciesOf(mon), rule = to or from, toForm = to ~= nil }
    end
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

  -- can it battle (not an Egg, not fainted)?
  local function able(mon)
    if host.able then return host.able(mon) == true end
    return type(mon) == "table" and not mon.isEgg and (tonumber(mon.hp) or 1) > 0
  end

  function F.fused(mon)
    local bag = type(mon) == "table" and host.bag and host.bag(mon, false)
    local partner = bag and bag.fused
    return type(partner) == "table" and partner or nil
  end

  function F.settle(mon)
    if type(mon) ~= "table" or mon.isEgg then return false end
    local rule = F.byForm[host.speciesOf(mon)]
    if not rule or rule.scope == "kept" then return false end
    host.setSpecies(mon, rule.baseKey)
    return true
  end

  -- ---- changes nobody showed. Every change is noted (F.notices: { mon, was, now, rule,
  -- toForm }) unless it is made inside F.mute: an item's use (its caller shows it), a change a
  -- battle shows, the save's quiet upkeep. F.takeNotices() hands them over and empties the list.
  function F.mute(fn, ...)
    F.muted = F.muted + 1
    local out = { pcall(fn, ...) }
    F.muted = F.muted - 1
    if not out[1] then error(out[2], 0) end
    return unpack(out, 2, table.maxn(out))
  end
  function F.takeNotices()
    local list = F.notices
    F.notices = {}
    return list
  end

  -- an item used from the Bag -> true, the line, the rule, became a form | false, why not
  -- (dry: only whether it would do something now; nothing is changed)
  local function use(mon, slug, ctx, dry)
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
          if dry then return true end
          bag.fused = nil
          party[#party + 1] = partner
        end
      end
      if dry then return true end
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
      if dry then return true end
      set(mon, cur, to, baseKey)
      return true, say(to or cur, to and "change" or "revert", mon), to or cur, to ~= nil
    end

    -- (an item that fuses with one of several partners takes the one standing first in the
    -- party: with Reshiram ahead of Zekrom, the DNA Splicers make White Kyurem)
    local ordered = list
    if type(party) == "table" then
      local at, others = {}, {}
      for _, rule in ipairs(list) do
        local i = rule.change.item == slug and rule.change.fuse and partnerIn(party, rule, mon)
        if i then at[#at + 1] = { i, rule } else others[#others + 1] = rule end
      end
      if #at > 1 then
        table.sort(at, function(a, b) return a[1] < b[1] end)
        ordered = {}
        for _, row in ipairs(at) do ordered[#ordered + 1] = row[2] end
        for _, rule in ipairs(others) do ordered[#ordered + 1] = rule end
      end
    end
    local why, needs = nil, {}
    for _, rule in ipairs(ordered) do
      local c = rule.change
      if c.item == slug and rule.scope == "kept" and rule ~= cur and (cur == nil or c.any) then
        if rule.toBase then
          if cur then
            if dry then return true end
            set(mon, cur, nil, baseKey)
            return true, say(rule, "change", mon), rule, false
          end
        elseif F.refused(rule, mon) then
          -- (why not, for the player: the first reason found is the one said)
          why = why or (F.refused(rule, mon) == "night" and Forms.AT_NIGHT or Forms.IN_ITS_STATE)
        else
          local at
          if c.fuse then
            at = partnerIn(party, rule, mon)
            if not (at and host.bag) then
              at = false
              needs[#needs + 1] = tostring(c.fuse)
            end
            -- the partner leaves the party: one that can battle must be left in it
            if at then
              local left = false
              for i, other in ipairs(party) do
                if i ~= at and able(other) then left = true end
              end
              if not left then return false, Forms.NEEDS_HEALTHY end
            end
          end
          if at ~= false then
            if dry then return true end
            if at then host.bag(mon, true).fused = table.remove(party, at) end
            set(mon, cur, rule, baseKey)
            return true, say(rule, "change", mon), rule, true
          end
        end
      end
    end
    if not why and #needs > 0 then why = Forms.NEEDS_PARTNER:format(table.concat(needs, " or ")) end
    -- its own item on a form that ends by itself: how long it has left
    if not why and cur and cur.change.item == slug and cur.revert.days and host.bag and host.day then
      local bag = host.bag(mon, false)
      local since = bag and tonumber(bag.formDay)
      local left = since and math.max(1, cur.revert.days - (host.day() - since)) or cur.revert.days
      why = Forms.DAYS_LEFT:format(host.name(mon) or "It", left, left == 1 and "" or "s")
    end
    return false, why or Forms.NO_EFFECT
  end

  function F.use(mon, slug, ctx) return F.mute(use, mon, slug, ctx) end

  -- What a Pokemon's summary says about the form it is in: how long a form that ends by itself
  -- has left, the Pokemon a fused one holds. -> kind ("days" | "fused"), the number of days or
  -- the partner's name; nil when there is nothing to say
  function F.note(mon)
    if type(mon) ~= "table" or mon.isEgg then return nil end
    local partner = F.fused(mon)
    if partner then return "fused", host.speciesName and host.speciesName(partner) or host.name(partner) end
    local cur = F.formRule(mon)
    if cur and cur.revert and cur.revert.days and host.bag and host.day then
      local bag = host.bag(mon, false)
      local since = bag and tonumber(bag.formDay)
      local left = since and math.max(1, cur.revert.days - (host.day() - since)) or cur.revert.days
      return "days", left
    end
    return nil
  end
  -- (the same in words, upper case: "5 DAYS LEFT", "WITH RESHIRAM"; short for a column ten
  -- letters wide: "5D LEFT", "W/RESHIRAM")
  -- the Summary asks every frame: each text is made once per value
  local noteCache = { [true] = { days = {}, fused = {} }, [false] = { days = {}, fused = {} } }
  function F.noteText(mon, short)
    local kind, v = F.note(mon)
    if kind ~= "days" and kind ~= "fused" then return nil end
    short = short and true or false
    local cache, key = noteCache[short][kind], v == nil and "?" or v
    local text = cache[key]
    if text then return text end
    if kind == "days" then
      text = short and ("%dD LEFT"):format(v) or ("%d DAY%s LEFT"):format(v, v == 1 and "" or "S")
    else
      local name = tostring(v or "?"):upper()
      text = short and ("W/" .. name):sub(1, 10) or ("WITH " .. name)
    end
    cache[key] = text
    return text
  end
  -- would the item do something to it now (the party screen's ABLE / NOT ABLE)? -> bool, why not
  function F.usable(mon, slug, ctx)
    if F.choices(mon, slug) then return true end
    local ok, why = use(mon, slug, ctx, true)
    return ok == true, why
  end

  -- An item that steps through a species' forms (`cycle`: the Rotom Catalog, the Grooming Clippers) lets
  -- the player choose instead, where the game can show a list:
  --   F.choices(mon, slug) -> { { rule = the form's rule | false (its own form), current = bool } },
  --                           or nil when the item is not such an item for this Pokemon
  --   F.choose(mon, slug, rule | false) -> ok, the line, the rule, became a form
  function F.choices(mon, slug)
    if type(mon) ~= "table" or mon.isEgg then return nil end
    local baseKey = F.baseKeyOf(mon)
    if not baseKey then return nil end
    local cur = F.formRule(mon)
    local out = {}
    for _, rule in ipairs(F.byBase[baseKey] or {}) do
      if rule.change.item == slug and rule.change.cycle and rule.scope == "kept" then
        out[#out + 1] = { rule = rule, current = rule == cur }
      end
    end
    if #out == 0 then return nil end
    -- (in another form of the species that this item does not make: not this item's to change)
    local mine = cur == nil
    for _, o in ipairs(out) do if o.current then mine = true end end
    if not mine then return nil end
    table.insert(out, 1, { rule = false, current = cur == nil })
    return out
  end
  function F.choose(mon, slug, rule)
    local list = F.choices(mon, slug)
    if not list then return false, Forms.NO_EFFECT end
    local cur = F.formRule(mon)
    local want = rule or nil
    if want == cur then return false, Forms.NO_EFFECT end
    local found = want == nil
    for _, o in ipairs(list) do if o.rule == want then found = true end end
    if not found then return false, Forms.NO_EFFECT end
    F.mute(set, mon, cur, want, F.baseKeyOf(mon))
    return true, say(want or cur, want and "change" or "revert", mon), want or cur, want ~= nil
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
    return rule.scope == "kept" and (rule.change.held ~= nil or rule.change.knows ~= nil or rule.change.season ~= nil)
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
        if c.season ~= nil then
          -- (a game that cannot tell the season leaves the Pokemon as it is)
          if not host.season then return false, nil end
          if host.season() == c.season then return true, rule end
        end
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

  -- The ground a battle was fought on decides a form (Burmy's cloak): `terrain` is "plant",
  -- "sandy" or "trash". -> changed, the line, the rule
  function F.cloak(mon, terrain)
    if type(mon) ~= "table" or mon.isEgg or not terrain then return false end
    local baseKey = F.baseKeyOf(mon)
    if not baseKey then return false end
    local has, want = false, nil
    for _, rule in ipairs(F.byBase[baseKey] or {}) do
      if rule.scope == "kept" and rule.change.terrain ~= nil then
        has = true
        if rule.change.terrain == terrain then want = rule end
      end
    end
    if not has then return false end
    local cur = F.formRule(mon)
    if cur == want or (cur and cur.change.terrain == nil) then return false end
    -- (only the three grounds a cloak is made of: anywhere else it keeps the one it has)
    if not want and terrain ~= "plant" then return false end
    set(mon, cur, want, baseKey)
    return true, say(want or cur, want and "change" or "revert", mon), want or cur
  end

  -- the rule that changes this Pokemon as it enters a battle (Zacian's Rusted Sword), or nil
  function F.enterRule(mon)
    if type(mon) ~= "table" then return nil end
    for _, rule in ipairs(F.byBase[host.speciesOf(mon)] or {}) do
      if rule.scope ~= "kept" and rule.change.held ~= nil and holds(mon, rule.change.held) then return rule end
      -- (one it always takes: Xerneas' Active Mode)
      if rule.scope ~= "kept" and rule.change.enter then return rule end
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
      if not since then
        -- a form with no day on record (it was in this form before the rule was): its days
        -- count from the first time it is looked at
        host.bag(mon, true).formDay = host.day()
        return nil
      end
      return host.day() - since >= revert.days and rule or nil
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
  function F.settleAll(list) return each(list, F.settle) end
  function F.keep(list)
    return F.mute(each, list, function(mon)
      local a = F.revert(mon, "pc")
      local b = F.settle(mon)
      local c = F.sync(mon)
      local d = F.look(mon)
      return a or b or c or d
    end)
  end
  function F.tickAll(list) return each(list, F.tick) end

  -- a battle form of this Pokemon's family changes its HP (Zygarde Complete): the game's side
  -- puts its own max HP back after a battle
  function F.battleHp(mon)
    for _, rule in ipairs(F.byBase[F.baseKeyOf(mon) or false] or {}) do
      if rule.hp then return true end
    end
    return false
  end

  -- The looks (data/form_looks.lua), by every species key they cover: the base and its looks
  local lookBy = {}
  for id, l in pairs(type(looks) == "table" and looks or {}) do
    local baseKey = host.keyOf(id)
    if baseKey ~= nil then
      local entry = { rule = l, baseKey = baseKey, keys = {} }
      local function key(formId)
        if not formId then return nil end
        local k = host.keyOf(formId)
        if k ~= nil then entry.keys[formId] = k end
        return k
      end
      key(l.form)
      for _, f in pairs(l.looks or {}) do key(f) end
      for _, f in pairs(l.gender or {}) do key(f) end
      for _, k in pairs(entry.keys) do lookBy[k] = entry end
      lookBy[baseKey] = entry
    end
  end
  F.lookBy = lookBy

  -- the look its facts give: the key of that look (the base's for the base look), or nil when
  -- no look is for it (or the game can't tell)
  function F.lookKey(mon)
    if type(mon) ~= "table" then return nil end
    local entry = lookBy[host.speciesOf(mon)]
    local p = entry and host.personality and tonumber(host.personality(mon))
    if not p then return nil end
    local l, want = entry.rule, nil
    if l.gender then
      if not host.female then return nil end
      want = host.female(mon, l.ratio or 127) and l.gender.F or l.gender.M
    elseif l.nature then
      local n = host.nature and tonumber(host.nature(mon)) or p % 25
      for _, v in ipairs(l.nature) do
        if v == n then want = l.form break end
      end
    elseif l.pick then
      want = (l.looks or {})[Forms.bucket(p, l.pick)]
    end
    if not want then return entry.baseKey end
    return entry.keys[want] or entry.baseKey
  end

  -- it takes the look it was born with: only from its base (a look is never taken away), except a
  -- look by gender, which follows its gender both ways
  function F.look(mon)
    if type(mon) ~= "table" then return false end
    local sp = host.speciesOf(mon)
    local entry = lookBy[sp]
    if not entry or entry.rule.battle then return false end
    if sp ~= entry.baseKey and not entry.rule.gender then return false end
    local want = F.lookKey(mon)
    if want == nil or want == sp then return false end
    if not host.setSpecies(mon, want) then return false end
    if host.looked then pcall(host.looked, mon, want) end
    return true
  end
  function F.lookAll(list) return each(list, F.look) end
  function F.born(species, facts)
    local entry = lookBy[species]
    if not entry or entry.rule.battle or species ~= entry.baseKey and not entry.rule.gender then return species end
    return F.lookKey(facts) or species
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
