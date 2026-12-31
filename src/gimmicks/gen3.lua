-- Mega Evolution, Primal Reversion, Ultra Burst, Z-Moves and Terastallization in a Gen 3 battle
-- (FireRed, LeafGreen, Ruby, Sapphire, Emerald). src/gimmicks/core.lua has the rules; this is the game's side.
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
--   Abilities.switchIn          Primal Reversion, as Groudon or Kyogre holding its orb comes in;
--                               the Pokemon a Z-Memento / Z-Parting Shot made way for, healed
--
-- A Z-Move is no action of its own: the move's row carries it (ndxZ = { base, slot, z }), its move
-- the Z-Move's row in data/moves.lua (a status move stays itself), its PP the slot's. Then:
--   Engine.resolveMove          the Z-Move pending for that one resolution (a called move is not)
--   Engine.forEachTarget        before "used": the DBK lines, the cut-in (or Common:ZPower in place),
--                               a status move's Z-Power effect, the power from the move's own
--   Hit.run / Damage.calc       through Protect for a quarter, and its line
--   Move Split's classes        the Z-Move strikes as its move's class, lent for the one use
--
-- Terastallization is an action of its own, as Mega Evolution. Its Tera Type is the Pokemon's
-- saved one (mon.extra.national_dex_gen3.teraType, a Tera Shard's) or one of its own types picked
-- by its personality (Core:teraType): nothing is written until a shard changes it. The battler
-- takes the type (G.teraOn; Stellar keeps its own) and keeps it on the battle by party Pokemon
-- (st.__ndxTera), for as long as the battle lasts; Ogerpon and Terapagos take their Terastal form
-- through the form presenter. What is drawn (its types, the pattern, the HP box's mark) waits for
-- its line: the presenter's held picture, a stand-in not yet Terastallized (G.heldOf). Then:
--   Hit.run                     Tera Blast's type, class and Stellar power and drop; the 60 power
--                               floor for a weak move of the Tera Type; a Stellar type's boost spent
--   Damage.calc                 the STAB of Core.stab (2 on a Tera Type it had, Stellar's once a
--                               type) over the game's own, Stellar Tera Blast on a Terastallized
--                               foe (info.teraStab: src/abilities.lua's Adaptability leaves it be)
--   State.makeBattler           back in after a switch: Terastallized still
--
-- Only the player's side, and never where the game's own rules must hold (a link battle, the
-- Frontier and other facilities, the Safari, the tutorials). Once a battle each, a Pokemon never
-- two in one turn (Core.ready).
local G = {}

-- the action row's move: a real one, never played (the engine looks every row's move up before the
-- turn: Focus Punch's warning), told apart by the row's own mark (ndxGimmick)
local MARK = 150                    -- Splash
local ANIM = "NDX_GIMMICK:"         -- the general animation that plays it (":<n>")
local state = { sel = {}, queue = {}, seq = 0, scripts = {}, zViews = setmetatable({}, { __mode = "k" }),
  teraRows = setmetatable({}, { __mode = "k" }) }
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
  E.ItemsData = req(require, "src.core.game3.items_data")
  E.Runtime = req(require, "src.core.game3.runtime")
  E.Font = req(require, "src.ui.game3.frlg_font")
  E.Types = req(require, "src.core.game3.battle.types")
  E.Hit = req(require, "src.core.game3.battle.effects.hit")
  E.Damage = req(require, "src.core.game3.battle.damage")
  E.Secondary = req(require, "src.core.game3.battle.effects.secondary")
  E.SummaryData = req(require, "src.core.game3.summary_data")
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
  local effects = mod.content.item_effects
  for _, it in ipairs(data.items or {}) do
    local rec = { id = it.id, name = it.name, index = it.index, price = it.price or 0, pocket = "ITEMS",
      description = it.description }
    if it.kind == "key" then rec.pocket, rec.importance = "KEY_ITEMS", 1 end
    -- (a Tera Shard is used on a Pokemon from the Bag: G.useShard)
    if it.kind == "teraShard" and effects then
      local row = it
      local okE = pcall(function()
        effects:register(it.id, { use = function(ctx) return G.useShard(ctx, row) end, needsTarget = true,
          field = true, battle = false })
      end)
      if okE then rec.effect = it.id end
    end
    local ok, err = pcall(function() items:register(it.id, rec) end)
    -- (Emerald has the Red and Blue Orbs already, as key items no Pokemon can hold: made holdable,
    -- as Omega Ruby / Alpha Sapphire have them)
    if not ok and it.kind == "orb" and items.patch then
      ok = pcall(items.patch, items, it.id, { pocket = "ITEMS", importance = 0, price = it.price or 0,
        description = it.description })
    end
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

-- ------------------------------------------------------------------ outside battle

-- a Pokemon's Tera Type (its saved one, else one of its own types by its personality: Core:teraType)
function G.teraTypeOf(mon)
  if type(mon) ~= "table" or not (state.core and E.Pokemon) then return nil end
  local x = type(mon.extra) == "table" and mon.extra.national_dex_gen3
  local saved = type(x) == "table" and x.teraType or nil
  local own = {}
  local okT, ts = pcall(E.Pokemon.types, mon.species)
  if okT and type(ts) == "table" then
    own[1] = G.typeName(ts[1])
    if ts[2] ~= ts[1] then own[2] = G.typeName(ts[2]) end
  end
  local ok, t = pcall(state.core.teraType, state.core, mon, own, tonumber(mon.personality) or 0, saved)
  return ok and t or own[1]
end

local function monName(mon)
  local P = E.Pokemon
  local ok, n = pcall(P and (P.displayMonName or P.displayName) or error, mon)
  return ok and type(n) == "string" and n or "It"
end

-- a Tera Shard used from the Bag: 50 of a type (the one used and 49 more) make it the Pokemon's Tera
-- Type, kept on the Pokemon (mon.extra.national_dex_gen3.teraType, saved with it)
function G.useShard(ctx, it)
  local mon = ctx and ctx.target
  local L = state.Core and state.Core.SHARD_LINES or {}
  if not (state.core and type(mon) == "table") then return "failed", { L.egg or "It won't have any\neffect." } end
  local Bag, bag = E.Bag, ctx.session and ctx.session.bag
  local index = G.liveIndex(it)
  if index == it.index and E.ItemsData and E.ItemsData.toNumericId then
    index = E.ItemsData.toNumericId(it.id) or index
  end
  local have = 0
  if Bag and bag and Bag.get then
    local okC, n = pcall(Bag.get, bag, index)
    have = okC and tonumber(n) or 0
  end
  local need = (state.data and state.data.tera and state.data.tera.shardsNeeded) or 50
  local ok, why = state.core:useShard(mon, it.type, have, G.teraTypeOf(mon))
  if not ok then
    local line = L[why] or L.egg
    return "failed", { why == "few" and line:format(need) or line }
  end
  mon.extra = type(mon.extra) == "table" and mon.extra or {}
  local x = type(mon.extra.national_dex_gen3) == "table" and mon.extra.national_dex_gen3 or {}
  mon.extra.national_dex_gen3 = x
  x.teraType = it.type
  -- (the one used goes as the effect is consumed; the rest here)
  if Bag and bag and need > 1 then pcall(Bag.remove, bag, index, need - 1) end
  return "consumed", { L.done:format(monName(mon), it.type) }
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
local function hasKey(id, fresh)
  if state.testKeys then return state.testKeys[id] == true end
  local it = state.byId and state.byId[id]
  local s = session()
  if not (it and s) then return false end
  -- (fresh: read the Bag itself, once, for a question asked before the battle starts)
  if fresh then
    local have = ownsKey(s, it)
    if state.keys and state.keys.bag == s.bag then state.keys[id] = have end
    return have
  end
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

-- an item's index in the running game: the registry's (another mod's of the same slug, if it
-- registered first and kept the slot), else ours
local function liveIndex(it)
  local n = state.itemIndex and state.itemIndex(it.id)
  return tonumber(n) or it.index
end
G.liveIndex = liveIndex

-- the key item in this Bag (or put away in the PC), asked of the engine
function ownsKey(s, it)
  local index = liveIndex(it)
  local Bag = E.Bag
  if Bag and Bag.has and s.bag then
    local ok, yes = pcall(Bag.has, s.bag, index, 1)
    if ok and yes then return true end
  end
  local stored = type(s.storage) == "table" and s.storage.items
  if type(stored) ~= "table" then return false end
  for _, row in pairs(stored) do
    if type(row) == "table" and tonumber(row.id or row.item or row.itemId) == index then return true end
  end
  return false
end
G.hasKey = hasKey

-- the battle's own record of a party Pokemon (the battle works on copies)
local function partyMon(b)
  return b and (rawget(b, "_partyMon") or b.mon)
end

-- (acting: it is happening, in the turn being played)
local function ctxOf(st, b, acting)
  local ctx = state.ctx
  ctx.side = b.side == "player" and 0 or 1
  ctx.player = b.side == "player"
  -- (a foe reaches here only with a trainer mod's plan for it: G.can asks foePlan first)
  ctx.trainers = b.side ~= "player"
  ctx.link = special(st)
  -- (a party Pokemon of its side: both sides' first Pokemon may change the same turn)
  ctx.key = ctx.side * 100 + (tonumber(b.partyIndex) or (50 + (tonumber(b.id) or 0)))
  -- (the game counts a turn once its moves are chosen: what the menu asks about is for the next one)
  ctx.turn = (tonumber(st.turn) or 0) + (not acting and E.Battle and E.Battle._phase == "command" and 1 or 0)
  -- (each of the player's places on the field has its own set; a foe's side shares one)
  ctx.place = ctx.player and (tonumber(b.id) or 0) or nil
  ctx.user = ctx.player and partyMon(b) or nil
  return ctx
end

-- ------------------------------------------------------------------ Z-Moves: what each move becomes

-- a move's facts for the core, { type = "FIRE", category, power }, read off the game's own row
-- (no copy) and kept by move number until the next battle (the move menu asks every frame)
local moveFacts, typeNames = {}, nil
-- a type's name by its id ("FIRE"), or nil
local function typeName(id)
  if id == nil then return nil end
  if not typeNames then
    local Types = E.Types
    if not (Types and Types.ID) then return nil end
    typeNames = {}
    for name, n in pairs(Types.ID) do typeNames[n] = name end
  end
  return typeNames[id]
end
G.typeName = typeName

-- Move Split's hub (src/move_split.lua), or nil
local function splitHub()
  local Types = E.Types
  return Types and rawget(Types, "__ndxSplit") or nil
end
local function factsOf(move)
  local n = tonumber(move)
  if not n or n <= 0 then return nil end
  local f = moveFacts[n]
  if f ~= nil then return f or nil end
  local Moves, Types = E.Moves, E.Types
  if Moves and Moves.romReady then pcall(Moves.romReady) end
  local row = Moves and Moves._rom and Moves._rom[n]
  if not (row and Types and Types.ID) then
    moveFacts[n] = false
    return nil
  end
  local power = tonumber(row.power) or 0
  local cat = "status"
  if power > 0 then
    local hub = splitHub()
    local ok, c = false, nil
    if hub and hub.categoryOf then ok, c = pcall(hub.categoryOf, n, nil) end
    if ok and c then cat = c else cat = Types.isPhysical(row.type) and "physical" or "special" end
  end
  f = { type = typeName(row.type), category = cat, power = power }
  moveFacts[n] = f
  return f
end
G.factsOf = factsOf

-- While the move menu shows the Z-Moves (src/gimmicks/gen3_ui.lua swaps them into the Pokemon's
-- four for its draw and input), the Pokemon's own four are here.
local swapped = { mon = nil, saved = {} }
local function ownMoves(mon)
  if swapped.mon == mon then return swapped.saved end
  return mon.moves
end

-- a battler's four as Z-Power has them: z[i] = the core's row or false, idx[i] = the move to run (the
-- Z-Move's, or a status move itself; a move with none, itself), label[i] = the move menu's name for
-- a status move's ("Z-" and its own) or a move with none ("-"), else nil; any = whether one has a
-- Z-Move. Kept a battler until its moves, held item or species change.
local function zView(b)
  local mon = b and b.mon
  if not (mon and type(mon.moves) == "table") then return nil end
  local views = state.zViews
  local v = views[b]
  if not v then
    v = { moves = {}, z = {}, idx = {}, label = {}, any = false }
    views[b] = v
  end
  local moves = ownMoves(mon)
  local item = mon.item or mon.heldItem
  local same = v.mon == mon and v.item == item and v.species == b.species
  if same then
    for i = 1, 4 do if v.moves[i] ~= moves[i] then same = false break end end
  end
  if not same then
    v.mon, v.item, v.species, v.any, v.cards = mon, item, b.species, false, nil
    for i = 1, 4 do
      local mv = moves[i]
      v.moves[i] = mv
      local f = factsOf(mv)
      local z = nil
      if f then
        local ok, r = pcall(state.core.zMove, state.core, b, mv, f)
        z = ok and r or nil
      end
      local idx = z and (z.status and tonumber(mv) or (state.moveIndex and state.moveIndex(z.num))) or nil
      if not idx then z = nil end
      v.z[i], v.idx[i], v.label[i] = z or false, idx or mv, nil
      if z then v.any = true end
      if z and z.status then
        local Moves = E.Moves
        local ok, name = pcall(Moves.displayName, mv)
        v.label[i] = "Z-" .. tostring(ok and name or "")
      elseif not z and mv and mv ~= 0 and mv ~= "" then
        v.label[i] = "-"
      end
    end
  end
  return v
end
G.zView = zView

-- the move menu's swap: the Z-Moves in the Pokemon's four (0 for a move without one), and back
function G.zSwapIn(b)
  local v = zView(b)
  local mon = b and b.mon
  if not (v and mon) or swapped.mon then return false end
  swapped.mon, swapped.view = mon, v
  for i = 1, 4 do
    swapped.saved[i] = mon.moves[i]
    mon.moves[i] = v.idx[i]
  end
  return true
end
function G.zSwapOut(b)
  local mon = swapped.mon
  if not mon then return end
  for i = 1, 4 do mon.moves[i] = swapped.saved[i] end
  swapped.mon, swapped.view = nil, nil
end
-- the move menu's name for a move while the Z-Moves show, or nil (the move's own)
function G.zLabel(mv)
  local v = swapped.view
  if not v then return nil end
  for i = 1, 4 do
    if v.idx[i] == mv then return v.label[i] end
  end
  return nil
end
-- whether the slot has a Z-Move (the move menu's A)
function G.zSlot(b, slot)
  local v = b and state.zViews[b]
  return v and slot and v.z[slot] and true or false
end

-- a status move's Z-Power in words, for OmniUI's move card
local Z_NOTE = { heal = "Z-Power first restores its HP.", crit2 = "Z-Power first raises its critical-hit ratio.",
  clearnegativeboost = "Z-Power first returns its lowered stats to normal.",
  redirect = "Z-Power first makes it the center of attention.", curse = "Z-Power first restores a Ghost type's HP.",
  healreplacement = "Z-Power heals the Pokemon that comes in next." }
local Z_NOTE_WORDS = { atk = "Attack", def = "Defense", spa = "Sp. Atk", spd = "Sp. Def", spe = "Speed",
  accuracy = "accuracy", evasion = "evasiveness" }
local function zNote(z)
  local zs = z.status or {}
  if zs.boost then
    local words, top = {}, 0
    for _, k in ipairs({ "atk", "def", "spa", "spd", "spe", "accuracy", "evasion" }) do
      local n = tonumber(zs.boost[k])
      if n and n > 0 then
        words[#words + 1] = Z_NOTE_WORDS[k]
        if n > top then top = n end
      end
    end
    if #words == 0 then return nil end
    local by = top >= 2 and (" by " .. top .. " stages") or ""
    return ("Z-Power first raises its %s%s."):format(table.concat(words, ", "), by)
  end
  return Z_NOTE[zs.effect]
end

local function describe(move)
  local SD = E.SummaryData
  if not (SD and SD.moveDescription) then return nil end
  local ok, d = pcall(SD.moveDescription, move)
  if not (ok and type(d) == "string" and d ~= "") then return nil end
  return (d:gsub("%s+", " "))
end

-- OmniUI's move card for a slot while the Z-Moves show (fields over its own), made once a view
function G.zCard(b, slot)
  local v = b and state.zViews[b]
  if not (v and slot and v.moves[slot]) then return nil end
  v.cards = v.cards or {}
  local c = v.cards[slot]
  if c ~= nil then return c or nil end
  local z = v.z[slot]
  if z and z.status then
    local note, own = zNote(z), describe(v.moves[slot])
    c = { name = v.label[slot], desc = note and own and (note .. " " .. own) or note or own }
  elseif z then
    c = { id = z.id, name = (state.zFull and state.zFull[z.id]) or z.name, type = z.type, power = z.power,
      accuracy = 0, category = z.category, desc = describe(v.idx[slot]) }
  elseif v.label[slot] then
    c = { name = "-", power = 0, accuracy = 0, desc = "No Z-Move: its Z-Crystal is of another type." }
  end
  -- (OmniUI reads description before desc)
  if c then c.description = c.desc end
  v.cards[slot] = c or false
  return c
end
-- the move in a slot as the Pokemon has it (the menu may be showing its Z-Move)
function G.ownMove(b, slot)
  local mon = b and b.mon
  return mon and ownMoves(mon)[slot] or nil
end

-- ------------------------------------------------------------------ Terastallization: who, what

-- the Tera Orb button's rows and the type icons: Gen 3's types by id, then Fairy and Stellar
local TERA_ORDER = { "NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL",
  "MYSTERY", "FIRE", "WATER", "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK", "FAIRY", "STELLAR" }
local TERA_ROW = {}
for i, t in ipairs(TERA_ORDER) do TERA_ROW[t] = i - 1 end
G.TERA_ROW = TERA_ROW

-- the change a Pokemon made this battle ("mega" | "ultra" | "primal" | "tera"), kept by party
-- Pokemon on the battle (a battler is made new at each switch-in, its fields with it), or nil
local function changedOf(st, b)
  local k = type(st) == "table" and st.__ndxChanged
  local kind = k and k[partyMon(b)]
  if kind then return kind end
  if b.__ndxGimmicked then return b.__ndxGimmicked end
  if b.__ndxTera then return "tera" end
  local tera = type(st) == "table" and st.__ndxTera
  return tera and tera[partyMon(b)] and "tera" or nil
end
local function noteChange(st, b, kind)
  b.__ndxGimmicked = b.__ndxGimmicked or kind
  if type(st) ~= "table" then return end
  st.__ndxChanged = st.__ndxChanged or setmetatable({}, { __mode = "k" })
  local key = partyMon(b)
  if key then st.__ndxChanged[key] = st.__ndxChanged[key] or kind end
end
G.changedOf = changedOf

-- a battler's Tera: { type = "FIRE", form = "OGERPON_TERA" | nil } (its saved Tera Type, else its
-- species', else one of its species' types by its personality, as its Summary shows it, whatever
-- Protean or Conversion made of it in battle: src/gimmicks/core.lua), kept a battler
local function teraOf(b)
  local mon = b and b.mon
  if not (mon and state.core) then return nil end
  local x = type(mon.extra) == "table" and mon.extra.national_dex_gen3
  local saved = type(x) == "table" and x.teraType or nil
  local c = state.teraRows[b]
  if c and c.mon == mon and c.species == b.species and c.saved == saved then return c end
  c = c or { own = {} }
  state.teraRows[b] = c
  c.mon, c.species, c.saved = mon, b.species, saved
  local own = c.own
  own[1], own[2] = nil, nil
  local P = E.Pokemon
  local okS, ts = false, nil
  if P and P.types then okS, ts = pcall(P.types, mon.species) end
  if okS and type(ts) == "table" and ts[1] ~= nil then
    own[1] = typeName(ts[1])
    if ts[2] ~= ts[1] then own[2] = typeName(ts[2]) end
  else
    local t1, t2 = b.type1, b.type2
    local home = b.__ndxTeraOwn
    if home then t1, t2 = home[1], home[2] end
    own[1], own[2] = typeName(t1), (t2 ~= t1) and typeName(t2) or nil
  end
  local okT, t = pcall(state.core.teraType, state.core, b, own, tonumber(mon.personality) or 0, saved)
  c.type = okT and t or own[1] or "NORMAL"
  local okF, form = pcall(state.core.teraForm, state.core, b)
  c.form = okF and form or nil
  return c
end
G.teraOf = teraOf

-- Galar Rising's Dynamax among ours: its exports.dynamaxButton, api 2 or later (src/gimmicks/gen3_ui.lua
-- finds it); nil with an older one or without that mod. It keeps its own pick and its own count.
function G.setDynamax(dx) state.dx = dx end
local DYNAMAX = { kind = "dynamax" }
local function dynamaxPicked(b)
  local dx = state.dx
  if not (dx and type(b) == "table" and b.side == "player") then return false end
  local ok, on = pcall(dx.picked, b)
  return ok and on == true
end
local function dynamaxFor(st, b)
  local dx = state.dx
  if not dx or b.side ~= "player" then return nil end
  local ok, yes = pcall(dx.can, st, b)
  return ok and yes == true and DYNAMAX or nil
end

-- ------------------------------------------------------------------ the foe's: a trainer mod's plan

-- A trainer mod (WoobleSpawns) plans one change for one boss's Pokemon through the API
-- (setTrainerPlanner): asked once a battle, kept on the battle, never on a Pokemon. A foe never
-- has a change before the player could: its option on and the player's own key item in the Bag.
local FOE_KINDS = { mega = true, z = true, tera = true }
function G.foeAllowed(kind)
  engine()
  if not (state.Core and FOE_KINDS[kind]) then return false end
  if state.option and not state.option(state.Core.OPTION[kind]) then return false end
  -- (asked as a trainer's team is made, before the battle's own cache is reset: a key item got
  -- since the last battle counts)
  return hasKey(state.Core.KEY[kind], true) == true
end
function G.setPlanner(fn)
  state.planner = type(fn) == "function" and fn or nil
end

-- the plan for this battle's foe side: { kind, slot = its party index, teraType } or nil
local function foePlan(st)
  local p = st.__ndxFoePower
  if p ~= nil then return p or nil end
  p = false
  local fn = state.planner
  if fn and not st.wild and st.trainerId and not special(st) then
    local ok, r = pcall(fn, { trainerId = tonumber(st.trainerId), trainerIdB = tonumber(st.trainerIdB),
      className = st.trainerClassName, name = st.trainerName, double = st.double and true or false })
    if not ok then
      if state.log then state.log:warn("trainer planner: %s", tostring(r)) end
    elseif type(r) == "table" and FOE_KINDS[r.kind] and tonumber(r.slot) and G.foeAllowed(r.kind) then
      local t = state.teraTypes[r.teraType] and r.teraType or nil
      p = { kind = r.kind, slot = tonumber(r.slot), teraType = t }
    end
  end
  st.__ndxFoePower = p
  return p or nil
end
G.foePlan = foePlan

-- the trainer whose Pokemon changes, by name ("ROXANNE" -> "LEADER ROXANNE"; the player's own)
local function trainerOf(st, b)
  if b.side == "player" then return tostring(st.playerName or "") end
  local class, name = st.trainerClassName, st.trainerName
  if class and class ~= "" and name and name ~= "" then return tostring(class) .. " " .. tostring(name) end
  return tostring(name or class or "")
end

-- the change this battler can make now -> its row (data.megas / data.ultra) and the form's slot;
-- for Z-Power, its four as Z-Power has them (zView); for Dynamax, that it can
function G.can(st, b, kind)
  engine()
  if not (state.Core and type(st) == "table" and type(b) == "table" and b.mon) then return nil end
  if b.__mrDmax or b.fainted then return nil end
  local plan
  if b.side ~= "player" then
    plan = foePlan(st)
    if not (plan and plan.kind == kind and plan.slot == tonumber(b.partyIndex)) then return nil end
  end
  if not state.Core.after(changedOf(st, b), kind) then return nil end
  if kind == "dynamax" then return dynamaxFor(st, b) end
  if kind == "z" then
    if not G.allowed(st) then return nil end
    if not state.Core.ready(usesOf(st), "z", ctxOf(st, b)) then return nil end
    local v = zView(b)
    if not (v and v.any) then return nil end
    return v
  end
  if kind == "tera" then
    -- (a Transform does, to its own)
    if not G.allowed(st) then return nil end
    if not state.Core.ready(usesOf(st), "tera", ctxOf(st, b)) then return nil end
    local row = teraOf(b)
    if not (row and row.type) then return nil end
    if plan and plan.teraType and not state.core:teraFixed(b) then
      -- (the trainer's pick: kept with the plan, the Pokemon's own left alone; Ogerpon and
      -- Terapagos keep theirs)
      plan.row = plan.row or { type = plan.teraType, form = row.form }
      row = plan.row
    end
    return row, (row.form and state.slotOf(row.form)) or b.species
  end
  if b.transformed then return nil end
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

-- An older Galar Rising's DYNAMAX button stands where ours does: it can show in a battle its rules allow
-- Dynamax in, with its Dynamax Band in the Bag (since its api 2, Dynamax is one of ours: G.setDynamax)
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
  if not state.dx and dynamaxButton(st) then return false end
  return true
end

-- what the move menu has picked for a battler: "mega" | "ultra" | "z" | "tera" | "dynamax" | nil
function G.selected(b)
  if dynamaxPicked(b) then return "dynamax" end
  local id = b and b.id
  return id ~= nil and state.sel[id] or nil
end
-- pick (or put back) a change for the battler -> what is picked now
function G.select(st, b, kind)
  local id = b and b.id
  if id == nil then return nil end
  local able = kind and G.can(st, b, kind)
  if kind ~= "dynamax" and dynamaxPicked(b) then pcall(state.dx.pick, st, b, false) end
  state.sel[id] = able and kind ~= "dynamax" and kind or nil
  if able and kind == "dynamax" then pcall(state.dx.pick, st, b, true) end
  return G.selected(b)
end
-- the first change this battler can make, for the button
local OFFERS = { "mega", "ultra", "z", "tera", "dynamax" }
function G.offer(st, b)
  for _, kind in ipairs(OFFERS) do
    if G.can(st, b, kind) then return kind end
  end
  return nil
end
-- what R picks after `kind` (nil: the first): the next this battler can, or nil (back to none)
function G.nextOffer(st, b, kind)
  local past = kind == nil
  for _, k in ipairs(OFFERS) do
    if past and G.can(st, b, k) then return k end
    if k == kind then past = true end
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
    wild = b.side ~= "player" and st.wild == true, item = row and (row.stone or row.orb or row.item) or nil,
    ring = state.Core.KEY[kind], primal = row and row.base or nil, gender = tonumber(st.playerGender) or 0,
    picId = st.trainerPicId }
end
G.sceneSpec = sceneSpec

-- ------------------------------------------------------------------ the changes

-- the change itself, inside its action (or a switch-in): words, look, form
-- Terastallization: the look, the form (Ogerpon's, Terapagos'), the Tera Type on the battler (Stellar
-- keeps its own types), the line; remembered for the battle by party Pokemon
-- the stand-in drawn for a battler while its old look is held (src/forms/battle_gen3.lua's), or nil
local function heldOf(b)
  local Anim = E.Anim
  local present = Anim and rawget(Anim, "_present")
  local p = type(present) == "table" and type(b) == "table" and rawget(present, b.id)
  return p and p.shown or nil
end
G.heldOf = heldOf
-- a battler whose Z-Power shows: from its Z-Power's look to the next choice of commands
function G.zShownOn(b)
  if state.zShown == nil then return false end
  if E.Battle and E.Battle._phase == "command" then state.zShown = nil end
  return type(b) == "table" and state.zShown ~= nil and b.id ~= nil and state.zShown[b.id] == true
end

-- hold a battler's look (types and all) until its Tera line
local function holdTera(b)
  local Anim = E.Anim
  if not (Anim and Anim.present and Anim.setShown) or Anim._headless or heldOf(b) then return end
  pcall(Anim.setShown, b.id, setmetatable({ species = b.species, __ndxTera = false,
    __ndxHeldTypes = { b.type1, b.type2 or false } }, { __index = b }))
end

-- the new form's ability as it takes over (Mega Charizard Y's Drought, Mega Manectric's Intimidate,
-- Ogerpon's Embody Aspect, Terapagos's Teraform Zero): the battle's own entry abilities
local function entryAbility(ad, b)
  local Ab = E.Ab
  if Ab and type(Ab.switchIn) == "function" and type(b) == "table" and not b.fainted then pcall(Ab.switchIn, ad, b) end
end

local function teraChange(ad, st, b, row, slot)
  local B = state.forms
  local who = nameOf(ad, st, b)
  local inplace = (state.look and state.look() or "cutin") == "inplace"
  local t = row.type
  if inplace then
    ad:say(wrap(("%s is reacting to %s's %s!"):format(who, trainerOf(st, b), itemName("TERA_ORB"))))
    -- the pack's Terastallize (the Essen V22 Gen9 Animation Pack's, data/ess), else the form
    -- effects' Tera in the type's colour (src/forms/fx_gen3.lua)
    local Anim = E.Anim
    local ok, s = pcall(Anim.tableScript, "gimmick", "TERASTALLIZE")
    if ok and type(s) == "table" then
      playLook(ad, b, { inplace = true, common = "TERASTALLIZE" })
    else
      local X = state.formFx
      local n = X and X.queue and X.queue(b.id, { form = "TERA_" .. t, fx = { "tera", colour = "TYPE" } }, true, nil)
      if n then pcall(ad.playAnim, ad, "general", X.name(n), b, b) end
    end
  else
    local spec = sceneSpec(st, b, "tera", nil, slot)
    spec.type = t
    playLook(ad, b, { inplace = false, spec = spec })
  end
  -- (what is drawn stays as it was until the line: the form presenter's held picture, a stand-in
  -- not yet Terastallized; the line's NDX_FORM mark lets the battler through, Tera look and all)
  local line = wrap(("%s Terastallized into the %s-type!"):format(who, t))
  local shown = slot and slot ~= b.species and B and B.show(ad, b, slot, line, { scope = "battle", cry = false })
  if not shown then holdTera(b) end
  local held = heldOf(b)
  if held then rawset(held, "__ndxTera", false) end
  G.teraOn(b, t)
  st.__ndxTera = st.__ndxTera or setmetatable({}, { __mode = "k" })
  st.__ndxTera[partyMon(b)] = t
  noteChange(st, b, "tera")
  if not shown then ad:say(line, "NDX_FORM:" .. tostring(b.id) .. ":") end
  if shown then entryAbility(ad, b) end
  state.Core.use(usesOf(st), "tera", ctxOf(st, b, true))
  if state.changed then pcall(state.changed, b, "tera", slot) end
end

-- the Tera Type on a battler: its own types kept aside (a Stellar Tera keeps them on)
function G.teraOn(b, t)
  if b.__ndxTera then return end
  b.__ndxTeraOwn = { b.type1, b.type2, b.__ndxType3 }
  b.__ndxTera = t
  local Types = E.Types
  local id = t ~= "STELLAR" and Types and Types.ID and Types.ID[t]
  if id then b.type1, b.type2, b.__ndxType3 = id, id, nil end
end

local function change(ad, st, b, kind, row, slot)
  if kind == "tera" then return teraChange(ad, st, b, row, slot) end
  local B = state.forms
  local who = nameOf(ad, st, b)
  local look = state.look and state.look() or "cutin"
  local inplace = look == "inplace"
  local trainer = trainerOf(st, b)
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
  noteChange(st, b, kind)
  -- (Primal Reversion comes as it enters: its ability's entry follows by itself)
  if kind ~= "primal" then entryAbility(ad, b) end
  state.Core.use(usesOf(st), kind, ctxOf(st, b, true))
  if state.changed then pcall(state.changed, b, kind, slot) end
end
G.change = change

-- what a battler's HP box marks (the Deluxe Battle Kit's databox icon): "tera" and its Tera Type,
-- "mega" / "ultra" / "primal" and the form (from its slot, so a switch back in keeps it), or nil
local function markOf(b)
  if type(b) ~= "table" then return nil end
  if b.__ndxTera then return "tera", b.__ndxTera end
  local kinds = state.formKinds
  if not kinds then
    kinds = {}
    local data, slotOf = state.data or {}, state.slotOf
    if slotOf then
      for _, m in ipairs(data.megas or {}) do
        local sl = m.form and slotOf(m.form)
        if sl then kinds[sl] = { "mega", m.form } end
      end
      for _, p in ipairs(data.primals or {}) do
        local sl = p.form and slotOf(p.form)
        if sl then kinds[sl] = { "primal", p.base } end
      end
      local u = data.ultra
      local sl = u and u.form and slotOf(u.form)
      if sl then kinds[sl] = { "ultra", u.form } end
    end
    state.formKinds = kinds
  end
  local k = kinds[b.species]
  if k then return k[1], k[2] end
  return nil
end
G.markOf = markOf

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
  local row = { kind = "move", user = b, target = b, battler = id, move = MARK, slot = nil, ndxGimmick = kind,
    ndxChange = true }
  for i, a in ipairs(actions) do
    -- (before the first move: a picked Pokemon's own move row carries its pick, and still counts)
    if a.kind == "move" and not a.ndxChange and not a.mrDynamax then table.insert(actions, i, row) return end
  end
  actions[#actions + 1] = row
end

-- whether a foe's Z-Move is worth its once a battle: a damaging one the target isn't immune to.
-- The move row's target is a battler id in doubles (resolved through the battle), none in singles
-- (the player's Pokemon)
local function zWorth(st, b, target, z)
  if z.status then return false end
  if type(target) == "number" then
    target = E.State and E.State.battler(st, target)
  elseif target == nil and not (st and st.battlers) then
    target = st and st.player
  end
  local Types = E.Types
  if type(target) ~= "table" or target.fainted or not (Types and Types.ID and Types.effectiveness) then return true end
  local t = Types.ID[z.type]
  if not t then return true end
  local ok, m = pcall(Types.effectiveness, t, target.type1, target.type2)
  return not (ok and tonumber(m) == 0)
end

-- the foe's turn with its trainer's plan: a Mega Evolution or Terastallization as soon as its
-- Pokemon is out and attacks (Deluxe Battle Kit's and Scarlet / Violet's trainers), a Z-Move the first
-- turn its chosen move has one worth using. The row is the battle's own move row for the battler.
local function foeTurn(st, actions, id)
  local p = foePlan(st)
  if not (p and type(actions) == "table") then return end
  local b = E.State.battler(st, id)
  if type(b) ~= "table" or b.side == "player" or b.fainted or p.slot ~= tonumber(b.partyIndex) then return end
  local row
  for _, a in ipairs(actions) do
    if a.battler == id and a.kind == "move" and not a.ndxGimmick and not a.mrDynamax then row = a break end
  end
  if not row then return end
  for _, a in ipairs(actions) do
    -- (one a side: the partner's, or already planned)
    if a.ndxGimmick and type(a.user) == "table" and a.user.side == b.side then return end
  end
  if p.kind == "z" then
    local v = G.can(st, b, "z")
    local slot = tonumber(row.slot)
    local z = v and slot and v.z[slot]
    local base = slot and G.ownMove(b, slot)
    -- (a move the game forced, Encore or a lock, is not the slot's: no Z-Move)
    if not (z and base and row.move == base and zWorth(st, b, row.target, z)) then return end
    row.ndxGimmick, row.ndxZ, row.move = "z", { base = base, slot = slot, z = z }, v.idx[slot]
  elseif G.can(st, b, p.kind) then
    insertAction(actions, b, id, p.kind)
  end
end
G.foeTurn = foeTurn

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

-- ------------------------------------------------------------------ Z-Moves in the battle

-- the Z-Power status effects' stats (data/gimmicks.lua zstatus boost keys -> the battle's stages)
local Z_STATS = { atk = "attack", def = "defense", spa = "spAtk", spd = "spDef", spe = "speed",
  accuracy = "accuracy", evasion = "evasion" }
local Z_ORDER = { "atk", "def", "spa", "spd", "spe", "accuracy", "evasion" }
local Z_WORDS = { atk = "Attack", def = "Defense", spa = "Sp. Atk", spd = "Sp. Def", spe = "Speed",
  accuracy = "accuracy", evasion = "evasiveness" }

local function isGhost(b)
  local Types = E.Types
  local g = Types and Types.ID and Types.ID.GHOST
  if not g then return false end
  local t1, t2 = b.type1, b.type2
  if b.expTransform then t1, t2 = b.expTransform.type1 or t1, b.expTransform.type2 or t2 end
  return t1 == g or t2 == g or b.__ndxType3 == g
end

-- a status move's Z-Power effect, before the move (DBK Z-Power pbUseZPowerStatusEffect)
local function zStatusEffect(ad, st, b, z, who)
  local zs = z.status or {}
  local effect = zs.effect
  if effect == "curse" then effect = isGhost(b) and "heal" or nil end
  if zs.boost then
    local Secondary = E.Secondary
    local list, top = {}, 0
    for _, k in ipairs(Z_ORDER) do
      local n = tonumber(zs.boost[k])
      local stat = Z_STATS[k]
      if n and n > 0 and stat and Secondary then
        local ok, r = pcall(Secondary.changeStat, ad, b, stat, n, { noMsg = true, user = true, certain = true })
        if ok and r == "worked" then
          list[#list + 1] = Z_WORDS[k]
          if n > top then top = n end
        end
      end
    end
    if #list > 0 then
      local words = #list == 1 and list[1] or "stats"
      local how = top >= 3 and " drastically" or top == 2 and " sharply" or ""
      ad:say(wrap(("%s boosted its %s%s using its Z-Power!"):format(who, words, how)))
    end
  elseif effect == "heal" then
    local hp, max = tonumber(b.mon.hp) or 0, tonumber(b.mon.maxHp) or 0
    if hp < max then
      ad:heal(b, max - hp)
      ad:say(wrap(("%s restored its HP using its Z-Power!"):format(who)))
    end
  elseif effect == "crit2" then
    if not b.expFocusEnergy then
      b.expFocusEnergy = true
      ad:say(wrap(("%s boosted its critical hit ratio using its Z-Power!"):format(who)))
    end
  elseif effect == "clearnegativeboost" then
    local any = false
    for _, stat in pairs(Z_STATS) do
      if (tonumber(b.stages and b.stages[stat]) or 0) < 0 then
        b.stages[stat] = 0
        any = true
      end
    end
    if any then ad:say(wrap(("%s returned its decreased stats to normal using its Z-Power!"):format(who))) end
  elseif effect == "redirect" then
    local side = ad.ownSide and ad:ownSide(b)
    if side then
      side.expFollowMe, side.expFollowMeId = b, b.id
      ad:say(wrap(("%s became the center of attention using its Z-Power!"):format(who)))
    end
  elseif effect == "healreplacement" then
    -- (Memento, Parting Shot: the Pokemon that comes in is healed, in hub.entered)
    st.__ndxZHeal = st.__ndxZHeal or {}
    st.__ndxZHeal[b.side] = true
  end
end

-- the Z-Move about to run: its words, look and Z-Power, once, before "used"
local function zBegin(M, p)
  local ad, st, b, z = M.adapter, p.st, p.user, p.z
  p.done = true
  if not (ad and st and b and z) or b.fainted then return end
  local who = nameOf(ad, st, b)
  ad:say(wrap(("%s surrounded itself with its Z-Power!"):format(who)))
  local inplace = (state.look and state.look() or "cutin") == "inplace"
  local spec = sceneSpec(st, b, "zmove", nil, b.species)
  spec.item, spec.type = z.crystal, z.type
  spec.zmove = not z.status and z.id or nil
  playLook(ad, b, { inplace = inplace, common = "Z_POWER", spec = spec, battler = b.id })
  if z.status then pcall(zStatusEffect, ad, st, b, z, who) end
  ad:say(wrap(("%s unleashed its full force Z-Move!"):format(who)))
  state.Core.use(usesOf(st), "z", ctxOf(st, b, true))
  M.__ndxZ = z
  if not z.status and M.move then M.move.power = z.power end
  if state.changed then pcall(state.changed, b, "z", b.species) end
end

-- after a Z-Move, the battle remembers its base move (Ultra Sun / Moon): what Sketch, Mimic,
-- Encore, Disable and Mirror Move read is never the Z-Move's own index (Sketch would keep it)
local USED_FIELDS = { "lastMoveId", "lastMove", "expLastResulting", "expLastPrinted" }
local TAKEN_FIELDS = { "expLastTakenMove", "expLastLandedMove" }
local function zForget(st, b, zIdx, base)
  if not (zIdx and base) or tonumber(base) == zIdx then return end
  for _, k in ipairs(USED_FIELDS) do
    if tonumber(b[k]) == zIdx then b[k] = base end
  end
  local State = E.State
  for id = 0, 3 do
    local ok, o = pcall(State.battler, st, id)
    if ok and type(o) == "table" then
      for _, k in ipairs(TAKEN_FIELDS) do
        if tonumber(o[k]) == zIdx then o[k] = base end
      end
    end
  end
end

-- run a Z-Move's resolution: the pending Z-Move noted for the forEachTarget wrap, the class lent
local function zResolve(resolve, row, user, target, moveId, slot, ad, st, out, ...)
  local z = row.ndxZ
  local b = type(user) == "table" and user or nil
  if type(user) == "number" then b = E.State.battler(st, user) elseif type(user) == "string" then b = st[user] end
  if type(b) == "table" then b = E.State.occupant(st, b) or b end
  row.ndxZ, row.ndxGimmick = nil, nil
  if not (type(b) == "table" and G.can(st, b, "z")) then
    -- (it can't now: the base move as it is)
    return resolve(user, target, z.base, slot, ad, st, out, nil, ...)
  end
  local p = state.zPending
  p.user, p.st, p.z, p.done = b, st, z.z, false
  local hub = splitHub()
  local zIdx, lent, old = tonumber(moveId), false, nil
  if hub and hub.classes and zIdx and not z.z.status then
    old, lent = hub.classes[zIdx], true
    local class = hub.classes[tonumber(z.base)]
    if z.z.id == "LIGHT_THAT_BURNS_THE_SKY" then
      -- (as Photon Geyser: physical when the user's Attack is the higher)
      local mon = b.mon
      local own = b.__ndxStat or mon
      local atk = tonumber(own.attack or mon.attack) or 0
      local spa = tonumber(own.spAtk or mon.spAtk or mon.spa) or 0
      class = atk > spa and "p" or "s"
    end
    hub.classes[zIdx] = class
  end
  local ok, a, x, c, d = pcall(resolve, user, target, moveId, slot, ad, st, out, nil, ...)
  if lent then hub.classes[zIdx] = old end
  p.user, p.st, p.z = nil, nil, nil
  pcall(zForget, st, b, zIdx, z.base)
  if not ok then error(a, 0) end
  return a, x, c, d
end

-- the Pokemon a Memento / Parting Shot Z-Move left the way for: healed as it comes in
local function zHealIn(ad, st, b)
  local heal = st.__ndxZHeal
  if not (heal and heal[b.side]) or b.fainted then return end
  heal[b.side] = nil
  local hp, max = tonumber(b.mon.hp) or 0, tonumber(b.mon.maxHp) or 0
  if hp >= max then return end
  ad:heal(b, max - hp)
  ad:say(wrap(("The Z-Power healed %s!"):format(nameOf(ad, st, b))))
end

-- ------------------------------------------------------------------ Terastallization in the battle

-- Gen 3's multi-hit move effects (no 60 power floor for them)
local MULTI_HIT = { [29] = true, [44] = true, [77] = true, [104] = true, [154] = true }

local function isTeraBlast(move, moveId)
  local tb = state.teraBlast
  if not tb then return false end
  if tonumber(moveId) == tb then return true end
  return type(move) == "table" and (tonumber(move.numId) == tb or move.id == "TERA_BLAST")
end

-- whether Stellar still boosts a type for this Pokemon (Terapagos: always)
local function stellarFresh(st, b, t)
  if state.terapagos and (b.species == state.terapagos[1] or b.species == state.terapagos[2]) then return true end
  local spent = st and st.__ndxStellar and st.__ndxStellar[partyMon(b)]
  return not (spent and spent[t])
end

-- a Terastallized Pokemon's move hit: Tera Blast's type, power and class; the 60 power floor; after
-- it, Stellar's boost of that type spent and Stellar Tera Blast's cost
local function teraHit(hitRun, M, ...)
  local u, mv = M.user, M.move
  local t = u.__ndxTera
  local Types = E.Types
  local teraId = t ~= "STELLAR" and Types.ID[t] or nil
  local tb = isTeraBlast(mv, M.moveId)
  local hub, idx, old, lent = nil, nil, nil, false
  if tb and type(mv) == "table" then
    -- (Stellar's is a type of its own, neutral on every type: Normal here, its type chart left out
    -- in teraCalc; never ???, whose damage the game sets to 0)
    mv.type = teraId or Types.ID.NORMAL
    if t == "STELLAR" then mv.power = 100 end
    hub = splitHub()
    if hub and hub.classes then
      idx, old, lent = state.teraBlast, hub.classes[state.teraBlast], true
      local mon = u.mon
      local own = u.__ndxStat or mon
      local atk = tonumber(own.attack or mon.attack) or 0
      local spa = tonumber(own.spAtk or mon.spAtk or mon.spa) or 0
      hub.classes[idx] = atk > spa and "p" or "s"
    end
  elseif teraId and type(mv) == "table" and tonumber(mv.type) == teraId then
    local power = tonumber(mv.power) or 0
    mv.power = state.Core.teraPower(power, t, t, { priority = tonumber(mv.priority) or 0,
      multihit = MULTI_HIT[tonumber(mv.effect) or -1] or false, variable = power <= 1 })
  end
  local ok, r = pcall(hitRun, M, ...)
  if lent then hub.classes[idx] = old end
  if not ok then error(r, 0) end
  if t == "STELLAR" and (M.hitsLanded or 0) > 0 and type(mv) == "table" then
    local st = M.adapter and M.adapter._st
    local tn = tb and "STELLAR" or typeName(mv.type)
    if st and tn then
      st.__ndxStellar = st.__ndxStellar or setmetatable({}, { __mode = "k" })
      local key = partyMon(u)
      st.__ndxStellar[key] = st.__ndxStellar[key] or {}
      st.__ndxStellar[key][tn] = true
    end
    if tb and E.Secondary then
      pcall(E.Secondary.changeStat, M.adapter, u, "attack", -1, { user = true, certain = true })
      pcall(E.Secondary.changeStat, M.adapter, u, "spAtk", -1, { user = true, certain = true })
    end
  end
  return r
end

-- a Terastallized attacker's damage: the game's own STAB (info.stab) swapped for Scarlet / Violet's
-- (src/gimmicks/core.lua Core.stab) once the call is done, the battler's types left as they are for
-- every wrap inside; Stellar Tera Blast is neutral on every type (its chart's Normal resistances
-- taken back out, Ghost reached as Foresight does) and super effective on a Terastallized target
local stabScratch = { types = {} }
local function teraCalc(calc, att, def, moveId, o, ...)
  local t = att.__ndxTera
  local stellarBlast = t == "STELLAR" and isTeraBlast(type(o) == "table" and o.move or nil, moveId)
  local ok, dmg, info, sawForesight
  if stellarBlast then
    o = type(o) == "table" and o or {}
    sawForesight = o.foresight
    o.foresight = true
    ok, dmg, info = pcall(calc, att, def, moveId, o, ...)
    o.foresight = sawForesight
  else
    ok, dmg, info = pcall(calc, att, def, moveId, o, ...)
  end
  if not ok then error(dmg, 0) end
  if not (type(dmg) == "number" and dmg > 0 and type(info) == "table") or info.fixed then return dmg, info end
  if info.typeFlags and info.typeFlags.immune then return dmg, info end
  local move = info.move
  if type(move) == "table" and (move.id == "STRUGGLE" or tonumber(move.numId) == 165) then return dmg, info end
  stellarBlast = stellarBlast or (t == "STELLAR" and isTeraBlast(move, moveId))
  local mt = stellarBlast and "STELLAR" or typeName(info.moveType)
  if not mt then return dmg, info end
  local scale = 1
  if stellarBlast then
    local eff = tonumber(info.effectiveness) or 1
    if eff > 0 and eff ~= 1 then scale = 1 / eff end
    info.effectiveness = 1
    if info.typeFlags then info.typeFlags.super, info.typeFlags.notVery = false, false end
  end
  local own = att.__ndxTeraOwn or {}
  local s = stabScratch
  local list = s.types
  for i = #list, 1, -1 do list[i] = nil end
  for i = 1, 3 do
    local n = typeName(own[i])
    if n and n ~= "MYSTERY" then list[#list + 1] = n end
  end
  s.tera = t
  local ad = E.Battle and E.Battle._adapter
  local okA, ab = false, nil
  if ad and ad.abilityOf then okA, ab = pcall(ad.abilityOf, ad, att) end
  s.adaptability = t ~= "STELLAR" and okA and ab == "ADAPTABILITY" or false
  s.stellarFresh = t == "STELLAR" and stellarFresh(ad and ad._st, att, mt) or false
  local m = state.Core.stab(mt, s)
  local cart = tonumber(info.stab) or 1
  scale = scale * m / (cart > 0 and cart or 1)
  if scale ~= 1 then dmg = math.max(1, math.floor(dmg * scale)) end
  info.stab = m
  -- (src/abilities.lua's Adaptability leaves a STAB of ours alone)
  info.teraStab = true
  if stellarBlast and type(def) == "table" and def.__ndxTera then
    dmg = dmg * 2
    if info.typeFlags then info.typeFlags.super = true end
  end
  return dmg, info
end

-- a battler made (sent out, or back in): its Tera of this battle back on
local function teraEnter(b, o)
  if type(b) ~= "table" or b.__ndxTera then return end
  local st = type(o) == "table" and o.st or (E.Battle and E.Battle._st)
  local t = type(st) == "table" and st.__ndxTera and st.__ndxTera[partyMon(b)]
  if t then G.teraOn(b, t) end
end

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
  state.moveIndex, state.itemIndex = opts.moveIndex, opts.itemIndex
  state.formFx = opts.formFx
  state.data, state.formKinds = opts.data, nil
  local tera = (opts.data or {}).tera or {}
  state.teraBlast = opts.moveIndex and opts.moveIndex(tera.teraBlast or 851) or nil
  state.terapagos = { opts.slotOf and opts.slotOf("TERAPAGOS_STELLAR") or false,
    opts.slotOf and opts.slotOf("TERAPAGOS_TERASTAL") or false }
  state.zFull = {}
  for _, z in ipairs((opts.data or {}).zmoves or {}) do
    if z.id and z.full then state.zFull[z.id] = z.full end
  end
  state.ctx = { option = opts.option, hasKey = hasKey }
  state.byId, state.byIndex, state.band, state.keys = {}, nil, nil, {}
  state.stableIds = nil
  state.teraTypes = {}
  for _, t in ipairs(tera.types or {}) do state.teraTypes[t] = true end
  for _, it in ipairs((opts.data or {}).items or {}) do state.byId[it.id] = it end
  local Pokemon = E.Pokemon
  local formIds, formBase = opts.formIds or {}, opts.formBase or {}
  local keyNames = {}
  -- The species ids the rules name (CHARIZARD, KYOGRE, PIKACHU...) by slot, looked up by id. Never
  -- from the shown name alone: a translation mod renames CHARIZARD to DRACAUFEU, and
  -- Pokemon.keyName follows the shown name, so no Mega Stone matched (a player's report).
  local function stableIds()
    local data, ids = opts.data or {}, {}
    local function add(id)
      if type(id) ~= "string" then return end
      local ok, s = pcall(Pokemon.speciesFromName, id)
      s = ok and tonumber(s) or nil
      if s and not formIds[s] and ids[s] == nil then ids[s] = id end
    end
    for _, m in ipairs(data.megas or {}) do add(m.base) end
    for _, p in ipairs(data.primals or {}) do add(p.base) end
    for _, it in ipairs(data.items or {}) do
      for _, u in ipairs(it.users or {}) do add(u) end
    end
    local tera = data.tera or {}
    for id in pairs(tera.forced or {}) do add(id) end
    for id in pairs(tera.forms or {}) do add(id) end
    return ids
  end
  state.speciesId = function(s)
    s = tonumber(s)
    if not s then return nil end
    local id = formIds[s] or keyNames[s]
    if id == nil then
      -- (made once each: the move menu asks every frame)
      if not state.stableIds then state.stableIds = stableIds() end
      id = state.stableIds[s] or Pokemon.keyName(s) or false
      keyNames[s] = id
    end
    return id or nil
  end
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
    formId = function(b) return state.speciesId(b.species) end,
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
    moveNational = function(move)
      if opts.moveNational then return opts.moveNational(move) end
      return tonumber(move)
    end,
  })
  for k in pairs(moveFacts) do moveFacts[k] = nil end
  typeNames = nil
  state.zPending = { user = nil, st = nil, z = nil, done = true }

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
        if type(row) == "table" and row.move == MARK and row.ndxChange and row.ndxGimmick then
          return hub.action(user, ad, st, out, row.ndxGimmick)
        end
      end
      if hub.zResolve and not opts2 then
        local row = Battle._actions and Battle._actions[(tonumber(Battle._actionI) or 1) - 1]
        if type(row) == "table" and row.ndxZ and row.ndxGimmick == "z" then
          return hub.zResolve(resolve, row, user, target, moveId, slot, ad, st, out, ...)
        end
      end
      return resolve(user, target, moveId, slot, ad, st, out, opts2, ...)
    end
    local Ab = E.Ab
    if Ab and type(Ab.switchIn) == "function" then
      local switchIn = Ab.switchIn
      Ab.switchIn = function(ad, b, ...)
        if hub.entered and type(ad) == "table" and type(b) == "table" then pcall(hub.entered, ad, b) end
        if hub.healIn and type(ad) == "table" and type(b) == "table" then pcall(hub.healIn, ad, b) end
        return switchIn(ad, b, ...)
      end
    end
    local forEach = Engine.forEachTarget
    Engine.forEachTarget = function(M, body, ...)
      if hub.zBegin and type(M) == "table" then
        local p = state.zPending
        if p and p.user and not p.done and M.user == p.user then hub.zBegin(M, p) end
      end
      return forEach(M, body, ...)
    end
    local Hit = E.Hit
    if Hit and type(Hit.run) == "function" then
      local hitRun = Hit.run
      local function teraRun(M, ...)
        local u = M.user
        if hub.teraHit and type(u) == "table" and u.__ndxTera then return hub.teraHit(hitRun, M, ...) end
        return hitRun(M, ...)
      end
      Hit.run = function(M, ...)
        if type(M) ~= "table" then return hitRun(M, ...) end
        if hub.zHit and M.__ndxZ then return hub.zHit(teraRun, M, ...) end
        return teraRun(M, ...)
      end
    end
    local Damage = E.Damage
    if Damage and type(Damage.calc) == "function" then
      local calc = Damage.calc
      local function quartered(att, def, moveId, o, ...)
        if not hub.quarter then return calc(att, def, moveId, o, ...) end
        local dmg, info = calc(att, def, moveId, o, ...)
        if type(dmg) == "number" and dmg > 0 then dmg = math.max(1, math.floor(dmg / 4)) end
        return dmg, info
      end
      Damage.calc = function(att, def, moveId, o, ...)
        if hub.teraCalc and type(att) == "table" and att.__ndxTera then
          return hub.teraCalc(quartered, att, def, moveId, o, ...)
        end
        return quartered(att, def, moveId, o, ...)
      end
    end
    local State = E.State
    local make = State.makeBattler
    State.makeBattler = function(mon, side, o, ...)
      local b = make(mon, side, o, ...)
      if hub.teraEnter then pcall(hub.teraEnter, b, o) end
      return b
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
    state.queue, state.scripts, state.zShown = {}, {}, nil
    for k in pairs(moveFacts) do moveFacts[k] = nil end
  end
  hub.mark = function(st, act, battlerId)
    if type(st) ~= "table" or type(act) ~= "table" or act.kind ~= "move" then return end
    local id = battlerId ~= nil and battlerId or 0
    local kind = state.sel[id]
    -- (Dynamax picked elsewhere than on our button: one a turn)
    if kind and dynamaxPicked(E.State.battler(st, id) or st.player) then kind, state.sel[id] = nil, nil end
    if kind == "z" then
      local b = E.State.battler(st, id) or st.player
      local slot = tonumber(act.slot)
      local base = slot and G.ownMove(b, slot)
      local v = base and G.can(st, b, "z")
      local z = v and v.z[slot]
      -- (the move menu may have been showing the Z-Moves: the action's move is the slot's own)
      if base then act.move = base end
      if z then
        act.ndxGimmick, act.ndxZ = "z", { base = base, slot = slot, z = z }
        act.move = v.idx[slot]
      end
    elseif kind then
      act.ndxGimmick = kind
    end
  end
  -- (the player's change first, then the foe's: each goes before the turn's first move)
  local function playerSingle(st, actions, playerAct)
    if type(playerAct) ~= "table" or not playerAct.ndxGimmick then return end
    if playerAct.ndxGimmick == "z" then
      state.sel[0] = nil
      for _, a in ipairs(actions or {}) do
        if a.kind == "move" and a.battler == 0 and not a.ndxGimmick and not a.mrDynamax then
          -- (a move the game forced instead: Encore, Outrage's lock, a Choice item)
          if a.move == playerAct.move then a.ndxGimmick, a.ndxZ = "z", playerAct.ndxZ end
          return
        end
      end
      return
    end
    local b = st.player
    if b and G.can(st, b, playerAct.ndxGimmick) then insertAction(actions, b, 0, playerAct.ndxGimmick) end
    state.sel[0] = nil
  end
  hub.planSingle = function(st, actions, playerAct)
    if st.double then return end
    playerSingle(st, actions, playerAct)
    foeTurn(st, actions, 1)
  end
  hub.planDouble = function(st, actions, chosen)
    if type(chosen) ~= "table" then return end
    for id = 0, 3 do
      local act = chosen[id]
      local kind = type(act) == "table" and act.kind == "move" and act.ndxGimmick
      local b = kind and E.State.battler(st, id)
      if kind == "z" then
        -- (the move row carries it, copied from the action; not a move the game forced instead)
        for _, a in ipairs(actions) do
          if a.battler == id and a.ndxZ and a.move ~= act.move then a.ndxGimmick, a.ndxZ = nil, nil end
        end
      elseif b and G.can(st, b, kind) then
        -- (each of the player's two places has its own)
        insertAction(actions, b, id, kind)
      end
      state.sel[id] = nil
    end
    -- (the foes' after the player's: one a side, the plan's Pokemon only)
    foeTurn(st, actions, 1)
    foeTurn(st, actions, 3)
  end
  hub.action = gimmickAction
  hub.entered = primal
  -- Embody Aspect's stat (src/abilities_more.lua asks through the abilities' hub): by the
  -- Terastallized Ogerpon's form (data/gimmicks.lua tera.aspect)
  local aspect = tera.aspect or {}
  local More = E.Ab and rawget(E.Ab, "__ndxMoreHub")
  if type(More) == "table" then
    More.aspect = function(b)
      local f = state.core and state.core.host.formId(b)
      return f and aspect[f] or nil
    end
  end
  hub.zResolve = zResolve
  hub.teraHit, hub.teraCalc, hub.teraEnter = teraHit, teraCalc, teraEnter
  hub.zBegin = zBegin
  hub.healIn = function(ad, b)
    local st = ad._st or ad.st
    if type(st) == "table" then zHealIn(ad, st, b) end
  end
  -- a damaging Z-Move: through Protect for a quarter (DBK: Z-Moves strike through protection)
  hub.zHit = function(hitRun, M, ...)
    local t = M.target
    local protected = t and t ~= M.user and t.expProtected and true or false
    hub.quarter = protected
    local ok, r = pcall(hitRun, M, ...)
    hub.quarter = false
    if not ok then error(r, 0) end
    if protected and (M.hitsLanded or 0) > 0 then
      M.adapter:say(wrap(("%s couldn't fully protect itself and got hurt!"):format(nameOf(M.adapter, M.adapter._st, t))))
    end
    return r
  end
  hub.script = function(which)
    local s = state.scripts[which]
    if s then return s end
    local n = tonumber(which:match(":(%d+)$"))
    local entry = n and state.queue[n]
    if entry then entry.name = which end
    if entry and entry.common == "Z_POWER" and entry.battler ~= nil then
      state.zShown = state.zShown or {}
      state.zShown[entry.battler] = true
    end
    s = script(entry)
    -- (an in-place look is done with its entry; the cut-in's task takes its own)
    if entry and entry.inplace then state.queue[n] = nil end
    state.scripts[which] = s
    return s
  end
  AnimTasks.REGISTRY.NdxGimmick = task
  G.installReminder()
  return true
end

-- A Mega Evolution made by a move (Rayquaza's Dragon Ascent) needs that move, which no Gen 3
-- game teaches: the Move Reminder offers it, as in Omega Ruby / Alpha Sapphire, while Megas are on.
-- One wrap for the run (hub on the module), asking the copy installed last.
function G.reminderMoves(mon, moves)
  if state.option and not state.option(state.Core.OPTION.mega) then return end
  local Pokemon, keyName = E.Pokemon, nil
  for _, m in ipairs((state.data or {}).megas or {}) do
    if m.move then
      keyName = keyName or (state.speciesId and state.speciesId(mon.species)) or false
      local id = keyName == m.base and state.moveIndex and state.moveIndex(m.move)
      if id and not Pokemon.knowsMove(mon, id) then
        local have = false
        for _, mv in ipairs(moves) do if mv == id then have = true end end
        if not have then table.insert(moves, 1, id) end
      end
    end
  end
end

function G.installReminder()
  local MoveLearn = req(state.require, "src.core.game3.move_learn")
  if not (MoveLearn and type(MoveLearn.relearnableMoves) == "function") then return false end
  local hub = rawget(MoveLearn, "__ndxGimmickReminder")
  if not hub then
    hub = {}
    rawset(MoveLearn, "__ndxGimmickReminder", hub)
    local orig = MoveLearn.relearnableMoves
    MoveLearn.relearnableMoves = function(mon, ...)
      local moves = orig(mon, ...)
      if hub.extra and type(moves) == "table" and type(mon) == "table" then pcall(hub.extra, mon, moves) end
      return moves
    end
  end
  hub.extra = G.reminderMoves
  return true
end

-- (tests: the key items as if in the Bag; Max Raids' Dynamax Band, true / false / nil = the Bag's)
function G.testKeys(t) state.testKeys = t end
function G.testBand(v) state.testBand = v end

return G
