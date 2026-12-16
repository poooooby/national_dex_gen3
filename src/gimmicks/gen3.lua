-- Mega Evolution, Primal Reversion and Ultra Burst in a Gen 3 battle (FireRed, LeafGreen, Ruby,
-- Sapphire, Emerald). src/gimmicks/core.lua has the rules; this is the game's side.
--
--   G.register(opts)  while mods load: the items (data/gimmicks.lua): the Mega Ring, the stones...
--   G.install(opts)   on game.ready: the battle's seams, below
--   G.select(st, b, kind) / G.selected(b) / G.can(st, b, kind)   for the move menu
--     (src/gimmicks/gen3_ui.lua)
--
-- The seams (Max Raids' Dynamax showed them):
--   Commands.playerAction       the move chosen while Mega Evolution (or Ultra Burst) is picked:
--                               the action marked
--   Engine.planTurnFromActions  the change, an action of its own before the turn's first move
--   / planTurnActions           (after switches and items, as the games have it)
--   Engine.resolveMove          that action: its line, its scene (src/gimmicks/scene.lua) or the
--                               animation pack's look in place, the form through the form
--                               presenter (src/forms/battle_gen3.lua, scope "battle": on the battle,
--                               never on the Pokemon, so nothing of it is saved), then the rest of
--                               the turn in order of the new Speed (Generation VII on)
--   Abilities.switchIn          Primal Reversion, as Groudon or Kyogre holding its orb comes in
--
-- Only the player's side, and never where the game's own rules must hold (a link battle, the
-- Frontier and other facilities, the Safari, the tutorials). Once a battle each, a Pokemon never
-- two in one turn (Core.ready).
local G = {}

-- the action row's move: a real one, never played (the engine looks every row's move up before the
-- turn: Focus Punch's warning), told apart by the row's own mark (ndxGimmick)
local MARK = 150                    -- Splash
local ANIM = "NDX_GIMMICK:"         -- the general animation that plays it (":<n>")
local state = { sel = {}, queue = {}, seq = 0, scripts = {} }
G._state = state
G.MARK, G.ANIM = MARK, ANIM

local function req(require, name)
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

local E = {}
local function engine()
  if E.Engine then return E end
  local require = state.require
  E.Engine = req(require, "src.core.game3.battle.engine")
  E.State = req(require, "src.core.game3.battle.state")
  E.Commands = req(require, "src.core.game3.battle.commands")
  E.Moves = req(require, "src.core.game3.battle.moves")
  E.Battle = req(require, "src.core.game3.battle")
  E.Anim = req(require, "src.core.game3.battle.anim")
  E.AnimTasks = req(require, "src.core.game3.battle.anim_tasks")
  E.Ab = req(require, "src.core.game3.battle.abilities")
  E.Kinds = req(require, "src.core.game3.battle.kinds")
  E.Pokemon = req(require, "src.core.game3.pokemon")
  E.Bag = req(require, "src.core.game3.bag")
  E.Runtime = req(require, "src.core.game3.runtime")
  E.Font = req(require, "src.ui.game3.frlg_font")
  state.ItemsData = req(require, "src.core.game3.items_data")
  return E
end
G.E = E

-- ------------------------------------------------------------------ items

-- opts: { mod, data = data/gimmicks.lua, log } -> how many registered
function G.register(opts)
  local mod, data = opts.mod, opts.data or {}
  local items = mod.content and mod.content.items
  state.items, state.mod, state.log = {}, mod, opts.log
  if not items then return 0 end
  local n, failed, first = 0, 0, nil
  for _, it in ipairs(data.items or {}) do
    local rec = { id = it.id, name = it.name, index = it.index, price = it.price or 0, pocket = "ITEMS",
      description = it.description }
    if it.kind == "key" then rec.pocket, rec.importance = "KEY_ITEMS", 1 end
    local ok, err = pcall(function() items:register(it.id, rec) end)
    if ok then
      n = n + 1
      state.items[#state.items + 1] = it
    else
      failed = failed + 1
      first = first or tostring(err)
    end
  end
  if failed > 0 and opts.log then opts.log:warn("%d battle gimmick item(s) not registered; first: %s", failed, first) end
  return n
end

-- their Bag icons, cut from assets/items/gimmicks.png once: { [item index] = Image } (src/item_art.lua)
function G.icons()
  if state.iconSet then return state.iconSet end
  local out = {}
  state.iconSet = out
  if not (state.mod and love and love.image and love.graphics) then return out end
  local ok, sheet = pcall(love.image.newImageData, state.mod.path .. "/assets/items/gimmicks.png")
  if not (ok and sheet) then
    if state.log then state.log:warn("could not load assets/items/gimmicks.png: %s", tostring(sheet)) end
    return out
  end
  for _, it in ipairs(state.items or {}) do
    local okI, img = pcall(function()
      local d = love.image.newImageData(24, 24)
      d:paste(sheet, 0, 0, (it.icon % 16) * 24, math.floor(it.icon / 16) * 24, 24, 24)
      local im = love.graphics.newImage(d)
      im:setFilter("nearest", "nearest")
      return im
    end)
    if okI then out[it.index] = img end
  end
  return out
end

-- the box round a picture's opaque pixels { x0, y0, x1, y1, centre = rgb, rim = rgb }, read back
-- off a canvas of its own (no file read): once a picture, never in a draw
function G.measure(img)
  local ok, box = pcall(function()
    local Gr = love.graphics
    local w, h = img:getDimensions()
    local cv = Gr.newCanvas(w, h, { dpiscale = 1 })
    Gr.push("all")
    Gr.setCanvas(cv)
    Gr.clear(0, 0, 0, 0)
    Gr.origin()
    Gr.setShader()
    Gr.setColor(1, 1, 1, 1)
    Gr.draw(img, 0, 0)
    Gr.pop()
    local d = cv:newImageData()
    local x0, y0, x1, y1 = w, h, -1, -1
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local _, _, _, a = d:getPixel(x, y)
        if a > 0.05 then
          if x < x0 then x0 = x end
          if x > x1 then x1 = x end
          if y < y0 then y0 = y end
          if y > y1 then y1 = y end
        end
      end
    end
    if x1 < x0 then
      d:release()
      cv:release()
      return nil
    end
    -- (its colours on the middle row: the middle's, and the rim's, its first opaque pixel)
    local my = math.floor((y0 + y1) / 2)
    local r, g, b = d:getPixel(math.floor((x0 + x1) / 2), my)
    local out = { x0, y0, x1 + 1, y1 + 1, centre = { r, g, b } }
    for x = x0, x1 do
      local rr, gg, bb, a = d:getPixel(x, my)
      if a > 0.05 then out.rim = { rr, gg, bb } break end
    end
    d:release()
    cv:release()
    return out
  end)
  return ok and box or nil
end

-- ------------------------------------------------------------------ who may

-- battles that keep the game's own rules (no table, closure or string made: the move menu asks
-- every frame)
local SPECIAL_KINDS = { "tutorial", "recordedLink", "frontier", "pyramid", "pike" }
local function special(st)
  if type(st) ~= "table" then return true end
  if st.link or st.spectate or st.safari or st.ghostBattle or st.pokedude or st.oldManTutorial or st.firstBattle
      or st.facility or st.trainerTower or st.battleTower or st.eReader then
    return true
  end
  -- (the engine's kinds asked once a battle: a battle's kind never changes, and asking makes garbage)
  local known = st.__ndxGimmickKinds
  if known ~= nil then return known end
  known = false
  local K = E.Kinds
  if K and K.has then
    for _, k in ipairs(SPECIAL_KINDS) do
      local ok, yes = pcall(K.has, st, k)
      if ok and yes then known = true break end
    end
  end
  st.__ndxGimmickKinds = known
  return known
end
G.special = special

local function usesOf(st)
  local u = st.__ndxGimmick
  if not u then
    u = state.Core.newUses()
    st.__ndxGimmick = u
  end
  return u
end

-- the field session, or nil
local function session()
  local Runtime = E.Runtime
  if not (Runtime and Runtime.getSession) then return nil end
  local ok, s = pcall(Runtime.getSession)
  return ok and type(s) == "table" and s or nil
end

-- the key item in the Bag (or put away in the PC)
local ownsKey
state.keys = state.keys or {}
local function hasKey(id)
  if state.testKeys then return state.testKeys[id] == true end
  local it = state.byId and state.byId[id]
  local s = session()
  if not (it and s) then return false end
  -- (asked once a battle and Bag: the engine's Bag.get makes garbage, and the move menu asks every
  -- frame; no key item comes or goes mid-battle)
  local known = state.keys
  if known.bag ~= s.bag then
    for k in pairs(known) do known[k] = nil end
    known.bag = s.bag
  end
  local have = known[id]
  if have == nil then
    have = ownsKey(s, it)
    known[id] = have
  end
  return have
end

-- the key item in this Bag (or put away in the PC), asked of the engine
function ownsKey(s, it)
  local Bag = E.Bag
  if Bag and Bag.has and s.bag then
    local ok, yes = pcall(Bag.has, s.bag, it.index, 1)
    if ok and yes then return true end
  end
  local stored = type(s.storage) == "table" and s.storage.items
  if type(stored) ~= "table" then return false end
  for _, row in pairs(stored) do
    if type(row) == "table" and tonumber(row.id or row.item or row.itemId) == it.index then return true end
  end
  return false
end
G.hasKey = hasKey

local function ctxOf(st, b)
  local ctx = state.ctx
  ctx.side = b.side == "player" and 0 or 1
  ctx.player = b.side == "player"
  ctx.link = special(st)
  ctx.key = tonumber(b.partyIndex) or b.id
  ctx.turn = tonumber(st.turn) or 0
  return ctx
end

-- the change this battler can make now -> its row (data.megas / data.ultra) and the form's slot
function G.can(st, b, kind)
  engine()
  if not (state.Core and type(st) == "table" and type(b) == "table" and b.mon) then return nil end
  if b.transformed or b.__ndxGimmicked or b.__mrDmax or b.fainted then return nil end
  if not G.allowed(st) then return nil end
  local ok = state.Core.ready(usesOf(st), kind, ctxOf(st, b))
  if not ok then return nil end
  local row
  if kind == "mega" then row = state.core:mega(b)
  elseif kind == "ultra" then row = state.core:ultra(b) end
  local slot = row and state.slotOf(row.form)
  if not slot or slot == b.species then return nil end
  return row, slot
end

-- Max Raids' DYNAMAX button stands where ours does: it can show in a battle its rules allow
-- Dynamax in, with its Dynamax Band in the Bag (until it reads our hub, the button is its there)
local function dynamaxButton(st)
  if not (st.__mr and st.__mr.allowed) then return false end
  if state.testBand ~= nil then return state.testBand end
  local band = state.band
  if band == nil then
    -- (looked up once: the move menu asks every frame)
    local ItemsData = state.ItemsData
    band = ItemsData and ItemsData.toNumericId and ItemsData.toNumericId("DYNAMAX_BAND") or false
    state.band = band
  end
  local Bag = E.Bag
  local s = session()
  if not (band and s and s.bag and Bag) then return false end
  local ok, yes = pcall(Bag.has, s.bag, band, 1)
  return ok and yes and true or false
end

-- whether this battle offers any
function G.allowed(st)
  if type(st) ~= "table" or special(st) then return false end
  if dynamaxButton(st) then return false end
  return true
end

-- what the move menu has picked for a battler: "mega" | "ultra" | nil
function G.selected(b)
  local id = b and b.id
  return id ~= nil and state.sel[id] or nil
end
-- pick (or put back) a change for the battler -> what is picked now
function G.select(st, b, kind)
  local id = b and b.id
  if id == nil then return nil end
  if kind and G.can(st, b, kind) then state.sel[id] = kind else state.sel[id] = nil end
  return state.sel[id]
end
-- the first change this battler can make, for the button
local OFFERS = { "mega", "ultra" }
function G.offer(st, b)
  for _, kind in ipairs(OFFERS) do
    if G.can(st, b, kind) then return kind end
  end
  return nil
end

-- ------------------------------------------------------------------ words

local function nameOf(ad, st, b)
  local ok, n = pcall(E.State.prefixedName, st, b)
  if ok and n then return n end
  local ok2, n2 = pcall(ad.displayName, ad, b)
  return ok2 and n2 or "It"
end

local function itemName(id)
  local it = state.byId and state.byId[id]
  return it and it.name or tostring(id)
end

-- broken at the spaces into the battle box's lines (the game's font measured), two a page
G.BOX_W = 200
local function widthOf(s)
  local Font = E.Font
  if Font and Font.measure then
    local ok, w = pcall(Font.measure, s)
    if ok and tonumber(w) then return tonumber(w) end
  end
  return #s * 7.7
end
local function wrap(text)
  text = tostring(text or "")
  if text:find("\n", 1, true) then return text end
  local lines, line = {}, ""
  for word in text:gmatch("%S+") do
    local try = line == "" and word or (line .. " " .. word)
    if line ~= "" and widthOf(try) > G.BOX_W then lines[#lines + 1] = line; line = word else line = try end
  end
  if line ~= "" then lines[#lines + 1] = line end
  local out = ""
  for i, l in ipairs(lines) do
    if i == 1 then out = l elseif i % 2 == 0 then out = out .. "\n" .. l else out = out .. "\\p" .. l end
  end
  return out
end
G.wrap = wrap

local function speciesName(slot)
  local ok, n = pcall(E.Pokemon.name, slot)
  return ok and n or "?"
end

-- "MEGA CHARIZARD X" for CHARIZARD_MEGA_X
local function megaName(row)
  local base = state.slotOf(row.base)
  local suffix = tostring(row.form):match("_MEGA_([A-Z])$")
  return "MEGA " .. speciesName(base) .. (suffix and (" " .. suffix) or "")
end

-- ------------------------------------------------------------------ the look

-- the animation that plays a change: the cut-in scene (option gimmick_look "cutin"), else the
-- animation pack's look in place. -> its number
local function queue(entry)
  state.seq = state.seq + 1
  state.queue[state.seq] = entry
  return state.seq
end

local function playLook(ad, b, entry)
  local n = queue(entry)
  pcall(ad.playAnim, ad, "general", ANIM .. n, b, b)
  return n
end

-- the Pokemon's pictures and the scene's words for the cut-in
local function sceneSpec(st, b, kind, row, slot)
  local mon = b.mon
  return { kind = kind, battler = b.id, old = b.species, new = slot, mon = mon, opposes = b.side ~= "player",
    wild = b.side ~= "player" and not st.trainer, item = row and (row.stone or row.orb or row.item) or nil,
    ring = state.Core.KEY[kind], primal = row and row.base or nil, gender = tonumber(st.playerGender) or 0,
    picId = st.trainerPicId }
end

-- ------------------------------------------------------------------ the changes

-- the change itself, inside its action (or a switch-in): words, look, form
local function change(ad, st, b, kind, row, slot)
  local B = state.forms
  local who = nameOf(ad, st, b)
  local look = state.look and state.look() or "cutin"
  local inplace = look == "inplace"
  local trainer = tostring(st.playerName or "")
  if kind == "mega" then
    if row.message == "wish" then
      ad:say(wrap(("%s's fervent wish has reached %s!"):format(trainer, who)))
    else
      ad:say(wrap(("%s's %s is reacting to %s's %s!"):format(who, itemName(row.stone), trainer, itemName("MEGA_RING"))))
    end
  elseif kind == "ultra" then
    ad:say(wrap(("Bright light is about to burst out of %s!"):format(who)))
  end
  local common = kind == "mega" and "MEGA_EVOLUTION" or kind == "ultra" and "ULTRA_BURST"
    or (row.base == "GROUDON" and "PRIMAL_GROUDON" or "PRIMAL_KYOGRE")
  local spec = sceneSpec(st, b, kind == "primal" and "primal" or kind, row, slot)
  playLook(ad, b, { inplace = inplace, common = common, spec = spec })
  local text
  if kind == "mega" then
    text = ("%s has Mega Evolved into %s!"):format(who, megaName(row))
  elseif kind == "ultra" then
    text = ("%s regained its true power through Ultra Burst!"):format(who)
  else
    text = ("%s's Primal Reversion! It reverted to its primal form!"):format(who)
  end
  -- (the cut-in plays the new form's cry itself; in place, the line does)
  B.show(ad, b, slot, wrap(text), { scope = "battle", cry = inplace })
  if inplace then playLook(ad, b, { inplace = true, common = common .. "_2" }) end
  b.__ndxGimmicked = kind
  state.Core.use(usesOf(st), kind, ctxOf(st, b))
  if state.changed then pcall(state.changed, b, kind, slot) end
end
G.change = change

-- the rest of the turn's moves in order of Speed again (Generation VII: a Mega's new Speed counts
-- the turn it changes)
local function resort(st, ad)
  local Battle = E.Battle
  local list, from = Battle and Battle._actions, Battle and tonumber(Battle._actionI)
  local RA = state.abilities
  if type(list) ~= "table" or not from or not (RA and RA.effectiveSpeed) then return end
  local idx, rows = {}, {}
  for i = from, #list do
    local a = list[i]
    if type(a) == "table" and a.kind == "move" and not a.ndxGimmick and not a.mrDynamax and not a.done then
      idx[#idx + 1], rows[#rows + 1] = i, a
    end
  end
  if #rows < 2 then return end
  local key = {}
  local reverse = RA.reverseSpeed and RA.reverseSpeed(st) or false
  for i, a in ipairs(rows) do
    local u = a.user or a.battler
    local b = type(u) == "table" and u or (type(u) == "number" and E.State.battler(st, u)) or (type(u) == "string" and st[u]) or nil
    local okM, mv = pcall(E.Moves.get, a.move)
    local pri = 0
    if RA.priorityOf and b then pri = RA.priorityOf(ad, b, okM and mv or nil) else pri = tonumber(okM and mv and mv.priority) or 0 end
    local okS, sp = pcall(RA.effectiveSpeed, ad, b)
    sp = (okS and tonumber(sp)) or 0
    key[a] = { pri, reverse and -sp or sp, i }
  end
  table.sort(rows, function(x, y)
    local a, c = key[x], key[y]
    if a[1] ~= c[1] then return a[1] > c[1] end
    if a[2] ~= c[2] then return a[2] > c[2] end
    return a[3] < c[3]
  end)
  for i, a in ipairs(rows) do list[idx[i]] = a end
end
G.resort = resort

-- the change's own action
local function gimmickAction(user, ad, st, out, kind)
  out = out or {}
  local b = user
  if type(b) == "number" then b = E.State.battler(st, b) elseif type(b) == "string" then b = st[b] end
  if type(b) == "table" then b = E.State.occupant(st, b) or b end
  local prevSay = ad._say
  local mark = ad:eventMark()
  ad._say = function(text) out[#out + 1] = text end
  local anim = { moveId = 0, user = b, target = b, hits = {}, heals = {}, faints = {}, missed = false, statusOnly = true }
  if type(b) == "table" and not E.State.isFainted(b) and not st.over then
    local row, slot = G.can(st, b, kind)
    if row then
      local ok, err = pcall(change, ad, st, b, kind, row, slot)
      if not ok and state.log then state.log:warn("battle gimmick: %s", tostring(err)) end
      pcall(resort, st, ad)
    end
  end
  return E.Engine.finishResolve(ad, st, out, anim, mark, prevSay, true)
end

local function insertAction(actions, b, id, kind)
  if type(actions) ~= "table" then return end
  local row = { kind = "move", user = b, target = b, battler = id, move = MARK, slot = nil, ndxGimmick = kind }
  for i, a in ipairs(actions) do
    if a.kind == "move" and not a.ndxGimmick and not a.mrDynamax then table.insert(actions, i, row) return end
  end
  actions[#actions + 1] = row
end

-- ------------------------------------------------------------------ Primal Reversion

local function primal(ad, b)
  local st = ad and (ad._st or ad.st)
  if not (type(st) == "table" and type(b) == "table" and b.mon) or b.transformed or not G.allowed(st) then return end
  if b.side ~= "player" and not state.trainers then return end
  if state.option and not state.option(state.Core.OPTION.primal) then return end
  local row = state.core:primal(b)
  local slot = row and state.slotOf(row.form)
  if not slot or b.species == slot then return end
  change(ad, st, b, "primal", row, slot)
end
G.primal = primal

-- ------------------------------------------------------------------ the look's animation

local function script(entry)
  if entry and entry.inplace then
    local Anim = E.Anim
    local ok, s = pcall(Anim.tableScript, "gimmick", entry.common)
    if ok and type(s) == "table" then return s end
    return { { op = "end" } }
  end
  return {
    { op = "createvisualtask", task = "NdxGimmick", priority = 2, args = { entry and entry.name or "" } },
    { op = "waitforvisualfinish" },
    { op = "end" },
  }
end

-- the cut-in's task: the scene over the screen (src/gimmicks/scene.lua) for as long as it plays
local function task(t)
  local s = t._ndxGimmick
  if not s then
    local n = tonumber(tostring(t.data and t.data[0] or ""):match(":(%d+)$"))
    local entry = n and state.queue[n]
    if n then state.queue[n] = nil end
    local Scene = state.scene
    if not (entry and Scene) or E.Anim._headless then E.AnimTasks.destroy(t) return end
    local ok, handle = pcall(Scene.play, entry.spec)
    if not (ok and handle) then
      if not ok and state.log then state.log:warn("battle gimmick scene: %s", tostring(handle)) end
      E.AnimTasks.destroy(t)
      return
    end
    s = { handle = handle }
    t._ndxGimmick = s
  end
  if state.scene and state.scene.watchdog then state.scene.watchdog() end
  if s.handle.done then
    t._ndxGimmick = nil
    E.AnimTasks.destroy(t)
  end
end

-- ------------------------------------------------------------------ install

-- opts: { require, Core = src/gimmicks/core.lua, data = data/gimmicks.lua, forms = src/forms/battle_gen3.lua,
--         slotOf = fn(id) -> slot, formIds = { [slot] = id }, formBase = { [formId] = baseId },
--         itemIndex = fn(id) -> index, moveIndex = fn(National) -> index, abilities = RealAbilities,
--         option = fn(key) -> bool, look = fn() -> "cutin" | "inplace", scene = src/gimmicks/scene.lua
--         (started), log }
function G.install(opts)
  state.require, state.log = opts.require, opts.log
  for k in pairs(E) do E[k] = nil end
  engine()
  local Engine, Commands, Battle, Anim, AnimTasks = E.Engine, E.Commands, E.Battle, E.Anim, E.AnimTasks
  if not (Engine and Commands and Battle and Anim and AnimTasks and E.State and E.Pokemon and opts.forms) then
    return false, "no battle engine"
  end
  state.Core, state.forms, state.abilities = opts.Core, opts.forms, opts.abilities
  state.option, state.look, state.scene, state.slotOf = opts.option, opts.look, opts.scene, opts.slotOf
  state.ctx = { option = opts.option, hasKey = hasKey }
  state.byId, state.byIndex, state.band, state.keys = {}, nil, nil, {}
  for _, it in ipairs((opts.data or {}).items or {}) do state.byId[it.id] = it end
  local Pokemon = E.Pokemon
  local formIds, formBase = opts.formIds or {}, opts.formBase or {}
  local keyNames = {}
  local function heldId(b)
    local item = tonumber(b.mon and (b.mon.item or b.mon.heldItem)) or 0
    if item <= 0 then return nil end
    if not state.byIndex then
      state.byIndex = {}
      for id, it in pairs(state.byId) do
        local index = opts.itemIndex and opts.itemIndex(id) or it.index
        if index then state.byIndex[index] = id end
      end
    end
    return state.byIndex[item]
  end
  state.core = opts.Core.new(opts.data, {
    formId = function(b)
      local s = b.species
      local id = formIds[s] or keyNames[s]
      if id == nil then
        -- (the game's own species' name, made once each: the move menu asks every frame)
        id = Pokemon.keyName(s) or false
        if s then keyNames[s] = id end
      end
      return id or nil
    end,
    baseId = function(id) return formBase[id] or id end,
    heldId = heldId,
    knows = function(b, n)
      local id = opts.moveIndex and opts.moveIndex(n)
      return id ~= nil and Pokemon.knowsMove(b.mon, id) == true
    end,
    gender = function(b)
      local mon = b.mon
      local ok, g = pcall(Pokemon.gender, mon.species, mon.personality)
      return ok and g or nil
    end,
    moveNational = function(move) return move end,
  })

  -- one set of wraps for the run (the engine's modules outlive a game); each asks the copy
  -- installed last
  local hub = rawget(Engine, "__ndxGimmicks")
  if not hub then
    hub = {}
    rawset(Engine, "__ndxGimmicks", hub)
    local start = Battle.start
    Battle.start = function(...)
      if hub.reset then pcall(hub.reset) end
      return start(...)
    end
    local playerAction = Commands.playerAction
    Commands.playerAction = function(st, menuIndex, moveSlot, battlerId, targetId, ...)
      local act = playerAction(st, menuIndex, moveSlot, battlerId, targetId, ...)
      if hub.mark then pcall(hub.mark, st, act, battlerId) end
      return act
    end
    local planFrom = Engine.planTurnFromActions
    Engine.planTurnFromActions = function(st, ad, playerAct, enemyAct, ...)
      local actions, x = planFrom(st, ad, playerAct, enemyAct, ...)
      if hub.planSingle then pcall(hub.planSingle, st, actions, playerAct) end
      return actions, x
    end
    local planActions = Engine.planTurnActions
    if planActions then
      Engine.planTurnActions = function(st, ad, chosen, ...)
        local actions, x = planActions(st, ad, chosen, ...)
        if hub.planDouble then pcall(hub.planDouble, st, actions, chosen) end
        return actions, x
      end
    end
    local resolve = Engine.resolveMove
    Engine.resolveMove = function(user, target, moveId, slot, ad, st, out, opts2, ...)
      if moveId == MARK and hub.action and not opts2 then
        -- (the row running now: both the single and the double battle's step count past it first)
        local row = Battle._actions and Battle._actions[(tonumber(Battle._actionI) or 1) - 1]
        if type(row) == "table" and row.move == MARK and row.ndxGimmick then
          return hub.action(user, ad, st, out, row.ndxGimmick)
        end
      end
      return resolve(user, target, moveId, slot, ad, st, out, opts2, ...)
    end
    local Ab = E.Ab
    if Ab and type(Ab.switchIn) == "function" then
      local switchIn = Ab.switchIn
      Ab.switchIn = function(ad, b, ...)
        if hub.entered and type(ad) == "table" and type(b) == "table" then pcall(hub.entered, ad, b) end
        return switchIn(ad, b, ...)
      end
    end
    local tableScript = Anim.tableScript
    Anim.tableScript = function(kind, which, ...)
      if kind == "general" and type(which) == "string" and which:sub(1, #ANIM) == ANIM and hub.script then
        return hub.script(which), 0
      end
      return tableScript(kind, which, ...)
    end
  end
  hub.reset = function()
    for k in pairs(state.sel) do state.sel[k] = nil end
    if state.keys then for k in pairs(state.keys) do state.keys[k] = nil end end
    state.queue, state.scripts = {}, {}
  end
  hub.mark = function(st, act, battlerId)
    if type(st) ~= "table" or type(act) ~= "table" or act.kind ~= "move" then return end
    local id = battlerId ~= nil and battlerId or 0
    local kind = state.sel[id]
    if kind then act.ndxGimmick = kind end
  end
  hub.planSingle = function(st, actions, playerAct)
    if st.double or type(playerAct) ~= "table" or not playerAct.ndxGimmick then return end
    local b = st.player
    if b and G.can(st, b, playerAct.ndxGimmick) then insertAction(actions, b, 0, playerAct.ndxGimmick) end
    state.sel[0] = nil
  end
  hub.planDouble = function(st, actions, chosen)
    if type(chosen) ~= "table" then return end
    for id = 0, 3 do
      local act = chosen[id]
      local kind = type(act) == "table" and act.kind == "move" and act.ndxGimmick
      local b = kind and E.State.battler(st, id)
      if b and G.can(st, b, kind) then
        -- (one a side a battle: the first picked)
        local taken = false
        for _, a in ipairs(actions) do
          if a.ndxGimmick == kind and a.user and a.user.side == b.side then taken = true end
        end
        if not taken then insertAction(actions, b, id, kind) end
      end
      state.sel[id] = nil
    end
  end
  hub.action = gimmickAction
  hub.entered = primal
  hub.script = function(which)
    local s = state.scripts[which]
    if s then return s end
    local n = tonumber(which:match(":(%d+)$"))
    local entry = n and state.queue[n]
    if entry then entry.name = which end
    s = script(entry)
    -- (an in-place look is done with its entry; the cut-in's task takes its own)
    if entry and entry.inplace then state.queue[n] = nil end
    state.scripts[which] = s
    return s
  end
  AnimTasks.REGISTRY.NdxGimmick = task
  return true
end

-- (tests: the key items as if in the Bag; Max Raids' Dynamax Band, true / false / nil = the Bag's)
function G.testKeys(t) state.testKeys = t end
function G.testBand(v) state.testBand = v end

return G
