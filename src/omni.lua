-- OmniUI (1Jamie's omni_ui, optional): its overlay hides the battle's own HP boxes and redraws the
-- Summary and the PC, so the type badges, the Stat Hints and the Dynamax marks (which draw beside the
-- game's own boxes and on its own screens) would not show. Through OmniUI's public API instead:
--   registerBattlerBadge: on each of OmniUI's battler cards, the battler's types as coloured pills
--     and its stat changes as chips ("ATK 2x"), in OmniUI's own badge style: a row under a foe's
--     card, above yours (OmniUI's deck is under it), wrapping at the card's width. In doubles
--     OmniUI stacks a side's two cards, so the rows go beside each card instead (two at most).
--     OmniUI 0.5.1+ hands the card's size and the live battler; 0.5.0 gave neither, so there the
--     size is its formula and the battler is matched by species and level.
--     The type hint (src/effect_hint.lua) heads a foe's row while a move is picked.
--   registerBattleWidget: the type hint on each move card, a tag on its top right corner, and the
--     Mega Evolution button over its deck (hub.gimmick, set by src/gimmicks/gen3_ui.lua).
--   registerSummaryTab: a DYNAMAX tab (Dynamax Level, G-Max Factor and its G-Max Move).
--   registerMoveCategoryProvider (0.5.1+): a move's PHYS / SPEC label follows the Move Split option.
--   registerStorageBadge (0.5.1+): the G-MAX mark on the PC's picture, as on the game's own PC.
-- Nothing changes without OmniUI, or with its overlay off (it draws no cards then, and the game's own
-- boxes carry the badges as always). Gen 3 only: the renders check the running generation.
--
-- OmniUI loads after this mod (priority 100), so this is installed on game.ready, and its registries
-- outlive a game switch: one badge per OmniUI (the hub GameVersion.__ndxOmni3, keyed by its register
-- function), whose render asks the hub, so a later install's options and modules are the ones used.
-- (The hub lives on GameVersion, which a game switch keeps: the game3 modules, Healthbox among
-- them, are dropped when a session ends, and a hub on one registered everything again.)
local Omni = {}

Omni.TAB_ID = "woobledex_dynamax"

-- type id (src/core/game3/battle/types.lua; FAIRY 18) -> the pill's label
Omni.TYPE_NAMES = {
  [0] = "NORMAL", [1] = "FIGHTING", [2] = "FLYING", [3] = "POISON", [4] = "GROUND", [5] = "ROCK",
  [6] = "BUG", [7] = "GHOST", [8] = "STEEL", [9] = "???", [10] = "FIRE", [11] = "WATER", [12] = "GRASS",
  [13] = "ELECTRIC", [14] = "PSYCHIC", [15] = "ICE", [16] = "DRAGON", [17] = "DARK", [18] = "FAIRY",
}

-- a pill's and a chip's size in OmniUI's units (window px), and the gaps
Omni.H, Omni.GAP, Omni.PAD, Omni.MARGIN = 16, 4, 6, 4

-- the PC's G-MAX mark: the picture frame's height, the mark's inset in it, its colours (the
-- Dynamax red of the Summary's gauge)
Omni.PC_FRAME, Omni.PC_INSET = 124, 6
Omni.GMAX_FILL, Omni.GMAX_RIM = { 0.80, 0.16, 0.30, 1 }, { 0.48, 0.10, 0.18, 1 }

-- a card this short is one of a stacked pair (OmniUI's own test for its compact card)
Omni.STACKED = { enemy = 42, player = 46 }
Omni.STACK_ROWS = 2

-- OmniUI 0.5.0's battler card sizes (renderers/BattleRenderer.lua draw): width from the view, height
-- by side. Later versions hand the size to the render.
function Omni.cardSize(side, vw, ultraCompact)
  local w = math.min(260, math.max(160, math.floor(vw * 0.44)))
  if side == "enemy" then return w, ultraCompact and 52 or 62 end
  return w, ultraCompact and 64 or 76
end

-- rows of items (each { w }) from (x, y): rightward, wrapping at `limit` wide; up = the rows go upward
-- from y (the first row nearest the card). place(i, x, y) for each; nothing is made.
function Omni.flow(items, n, x, y, limit, up, place)
  local H, G = Omni.H, Omni.GAP
  local cx, row = x, 0
  for i = 1, n do
    local w = items[i].w
    if cx > x and cx + w > x + limit then cx, row = x, row + 1 end
    local ry = up and (y - H - row * (H + G)) or (y + row * (H + G))
    place(i, cx, ry)
    cx = cx + w + G
  end
end

-- rows beside a card, downward from y, each at most `limit` wide and `rows` of them (what does not
-- fit is left out: the next card is right under); left = the rows end at x (a card's left edge),
-- else they start at x. place(i, x, y) for each; nothing is made.
function Omni.flowBeside(items, n, x, y, limit, left, rows, place)
  local H, G = Omni.H, Omni.GAP
  local i, row = 1, 0
  while i <= n and row < rows do
    local j, rw = i, items[i].w
    while j < n and rw + G + items[j + 1].w <= limit do
      j = j + 1
      rw = rw + G + items[j].w
    end
    local cx = left and (x - rw) or x
    for k = i, j do
      place(k, cx, y + row * (H + G))
      cx = cx + items[k].w + G
    end
    i, row = j + 1, row + 1
  end
end

-- the type hints on OmniUI's move cards: a tag over each card's top edge, at its right, with what
-- the move multiplies by ("2x"; two numbers in a double battle). rects: OmniUI's card rectangles
-- (getBattleLayout().moveRects); card(i) -> text, up; filled in place, nothing made per frame
Omni.TAG_H, Omni.TAG_INSET = 16, 10
local tagOpts = { font = "tiny", height = Omni.TAG_H, width = 0, textColor = { 1, 1, 1, 1 } }
function Omni.drawTags(Layout, rects, card, width, SH)
  for i = 1, 4 do
    local r = rects[i]
    if type(r) == "table" and r.w then
      local text, up = card(i)
      if text then
        local w = width(text)
        local c = SH.color(up)
        tagOpts.width, tagOpts.color, tagOpts.borderColor = w, c, c
        Layout.drawBadge(r.x + r.w - w - Omni.TAG_INSET, r.y - math.floor(Omni.TAG_H / 2), text, tagOpts)
      end
    end
  end
end

local function hex(h)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, 1 }
end

-- opts: { require, log, colors = TypeBadges.COLORS, chips = StatHints module, dynamax = Dx (optional),
-- hint = src/effect_hint.lua's state (optional) }
-- api: OmniUI's exports (mod.find("omni_ui").exports). True when something was registered.
function Omni.install(api, opts)
  if type(api) ~= "table" or type(api.registerBattlerBadge) ~= "function" then return false end
  local require = opts.require
  local okH, Healthbox = pcall(require, "src.core.game3.battle.healthbox")
  if not (okH and type(Healthbox) == "table") then return false end
  local okGV, GV = pcall(require, "src.core.GameVersion")
  local home = (okGV and type(GV) == "table") and GV or Healthbox
  local hub = rawget(home, "__ndxOmni3")
  if not hub then
    hub = { registered = setmetatable({}, { __mode = "k" }) }
    rawset(home, "__ndxOmni3", hub)
  end

  local Layout = api.Layout
  local SH = opts.chips
  local function gen3()
    if not (okGV and GV and GV.generation) then return true end
    local ok, g = pcall(GV.generation)
    return not ok or g == 3
  end
  local okB, Battle = pcall(require, "src.core.game3.battle")
  if not (okB and type(Battle) == "table") then Battle = nil end
  local okT, Types = pcall(require, "src.core.game3.battle.types")
  if not okT then Types = nil end

  -- the pills' colours (fill, rim), made once
  local fills, rims = {}, {}
  for id, h in pairs(opts.colors or {}) do
    local c = hex(h)
    fills[id] = c
    rims[id] = { c[1] * 0.6, c[2] * 0.6, c[3] * 0.6, 1 }
  end
  local WHITE = { 1, 1, 1, 1 }

  -- widths by text, measured once in OmniUI's "tiny" font
  local widths = {}
  local function width(text)
    local w = widths[text]
    if not w then
      local ok, tw = pcall(Layout.textWidth, text, "tiny")
      w = (ok and tonumber(tw) or #text * 7) + 2 * Omni.PAD
      widths[text] = w
    end
    return w
  end

  local function typeId(v)
    if type(v) == "number" then return v end
    if type(v) == "string" and Types and Types.ID then return Types.ID[v:upper()] end
    return nil
  end

  -- the live battler behind one of OmniUI's cards: its adapter fills a foe's card from st.enemy and
  -- the second foe's from battlers[3]; yours from st.player
  local function matches(b, slot)
    local mon = type(b) == "table" and (b.mon or b.pokemon)
    return type(mon) == "table" and mon.species == slot.species and (mon.level or 1) == (slot.level or 1)
  end
  local function battlerFor(side, slot)
    if not Battle then return nil end
    local st = Battle.getState and Battle.getState() or rawget(Battle, "_st")
    if type(st) ~= "table" then return nil end
    local bs = rawget(st, "battlers")
    local a, b
    if side == "enemy" then
      a = st.enemy or (type(bs) == "table" and bs[1])
      b = type(bs) == "table" and bs[3] or nil
    else
      a = st.player or (type(bs) == "table" and bs[0])
      b = type(bs) == "table" and bs[2] or nil
    end
    if b and b ~= a and matches(b, slot) and not matches(a, slot) then return b end
    return a
  end

  local function stageOf(battler, k)
    local s = battler.stages
    return type(s) == "table" and s[k] or 0
  end

  -- this card's items (types, then chips), kept from frame to frame
  local items, chipList = {}, {}
  for i = 1, 12 do items[i] = { w = 0 } end
  local function collect(battler, side)
    local n = 0
    local TH = hub.hint
    if TH and side == "enemy" then
      local text, up = TH.forFoe(battler)
      if text then
        n = 1
        local it = items[1]
        it.kind, it.text, it.up, it.w = "hint", text, up, width(text)
      end
    end
    local badges = Healthbox.__ndxBadges
    local okOn, on = true, true
    if badges and badges.enabled then okOn, on = pcall(badges.enabled) end
    if not (okOn and on == false) then
      local held = Healthbox.__ndxHeldTypes and Healthbox.__ndxHeldTypes(battler)
      local t1, t2, t3 = typeId(held and held[1] or battler.type1),
        typeId((held and (held[2] or nil)) or (not held and battler.type2) or nil), typeId(battler.__ndxType3)
      if t2 == t1 then t2 = nil end
      if t3 == t1 or t3 == t2 then t3 = nil end
      if t1 == 9 and t2 then t1, t2 = t2, nil end
      if t2 == 9 then t2 = nil end
      if t3 == 9 then t3 = nil end
      for k = 1, 3 do
        local t = (k == 1 and t1) or (k == 2 and t2) or (k == 3 and t3) or nil
        local name = t and Omni.TYPE_NAMES[t]
        if name and n < #items then
          n = n + 1
          local it = items[n]
          it.kind, it.type, it.text, it.w = "type", t, name, width(name)
        end
      end
    end
    local hints = Healthbox.__ndxStatHints
    okOn, on = true, true
    if hints and hints.enabled then okOn, on = pcall(hints.enabled) end
    if SH and not (okOn and on == false) then
      local chips
      local hold = hints and hints.hold
      if hold and hints.playing and hints.playing() then
        chips = SH.chips(hold.read, battler, chipList)
      else
        if hold then hold.take(battler, stageOf, battler) end
        chips = SH.chips(stageOf, battler, chipList)
      end
      for i = 1, #chips do
        if n >= #items then break end
        n = n + 1
        local it = items[n]
        it.kind, it.text, it.up, it.w = "chip", chips[i].text, chips[i].up, width(chips[i].text)
      end
    end
    return n
  end

  -- (drawn every frame on each card: the badges' options are two tables filled in place, never
  -- made per pill; OmniUI's drawBadge and its themes only read them)
  local drawTheme
  local GREEN, RED, NOC = { 0.3, 0.8, 0.4, 1 }, { 0.9, 0.3, 0.3, 1 }, {}
  local typeOpts = { font = "tiny", height = Omni.H, width = 0, textColor = WHITE }
  local chipOpts = { font = "tiny", height = Omni.H, width = 0 }
  local function place(i, x, y)
    local it = items[i]
    local C = drawTheme and (drawTheme.colors or drawTheme) or NOC
    if it.kind == "type" then
      typeOpts.width, typeOpts.color, typeOpts.borderColor = it.w, fills[it.type], rims[it.type]
      Layout.drawBadge(x, y, it.text, typeOpts)
    elseif it.kind == "hint" then
      local c = SH.color(it.up)
      typeOpts.width, typeOpts.color, typeOpts.borderColor = it.w, c, c
      Layout.drawBadge(x, y, it.text, typeOpts)
    else
      local ink = it.up and (C.hpGreen or GREEN) or (C.hpRed or RED)
      chipOpts.width, chipOpts.color, chipOpts.textColor, chipOpts.borderColor = it.w, C.surfaceHigh or C.surface, ink, ink
      Layout.drawBadge(x, y, it.text, chipOpts)
    end
  end

  hub.hint = SH and opts.hint or nil
  hub.cards = function(layout)
    local TH = hub.hint
    local rects = type(layout) == "table" and layout.moveRects
    if TH and type(rects) == "table" and gen3() then Omni.drawTags(Layout, rects, TH.card, width, SH) end
    -- (the Mega Evolution / Ultra Burst button over its deck: src/gimmicks/gen3_ui.lua)
    local g = hub.gimmick
    if g and gen3() then pcall(g, layout) end
  end
  if type(api.registerBattleWidget) == "function" and not hub.registered[api.registerBattleWidget] then
    hub.registered[api.registerBattleWidget] = true
    api.registerBattleWidget({ id = "woobledex_type_hints", render = function(_, layout)
      local f = hub.cards
      if f then f(layout) end
    end })
  end

  -- OmniUI's badge render for one card (slot: OmniUI's battler info; x, y: the card's top left;
  -- w, h: its size and raw: the live battler, both from OmniUI 0.5.1 on)
  hub.render = function(side, slot, x, y, theme, w, h, raw)
    if not (gen3() and type(slot) == "table" and slot.active ~= false) then return end
    local battler = type(raw) == "table" and type(raw.mon or raw.pokemon) == "table" and raw or battlerFor(side, slot)
    if type(battler) ~= "table" then return end
    local vw, vh = 800, 600
    if love and love.graphics and love.graphics.getDimensions then vw, vh = love.graphics.getDimensions() end
    local cw, ch = tonumber(w), tonumber(h)
    if not (cw and ch) then
      local ctx = Layout.getContext and Layout.getContext(vw, vh) or {}
      cw, ch = Omni.cardSize(side, vw, ctx.isUltraCompact)
    end
    -- (a Mega's, Primal's, Ultra Burst's or Terastallized Pokemon's mark on the card's corner:
    -- src/gimmicks/gen3_ui.lua)
    local mark = hub.mark
    if mark then pcall(mark, battler, x, y, cw) end
    local n = collect(battler, side)
    if n == 0 then return end
    drawTheme = theme
    if w and ch <= Omni.STACKED[side] then
      -- one of a stacked pair: beside it, toward the middle of the window, up to two cards wide
      -- (two types and five chips fit its two rows)
      local M = Omni.MARGIN
      if x + cw / 2 <= vw / 2 then
        Omni.flowBeside(items, n, x + cw + M, y, math.min(2 * cw, vw - (x + cw) - 2 * M), false, Omni.STACK_ROWS, place)
      else
        Omni.flowBeside(items, n, x - M, y, math.min(2 * cw, x - 2 * M), true, Omni.STACK_ROWS, place)
      end
    elseif side == "enemy" then
      Omni.flow(items, n, x, y + ch + Omni.MARGIN, cw, false, place)
    else
      Omni.flow(items, n, x, y - Omni.MARGIN, cw, true, place)
    end
    drawTheme = nil
  end

  if not hub.registered[api.registerBattlerBadge] then
    hub.registered[api.registerBattlerBadge] = true
    api.registerBattlerBadge({ id = "woobledex_enemy", side = "enemy",
      render = function(slot, x, y, theme, w, h, raw)
        local r = hub.render
        if r then r("enemy", slot, x, y, theme, w, h, raw) end
      end })
    api.registerBattlerBadge({ id = "woobledex_player", side = "player",
      render = function(slot, x, y, theme, w, h, raw)
        local r = hub.render
        if r then r("player", slot, x, y, theme, w, h, raw) end
      end })
  end

  -- ------- a move's PHYS / SPEC label: by the Move Split option (src/move_split.lua's hub) while it
  -- is on, else the game's own way by type (OmniUI's own table ends at Dark, so a Fairy attack
  -- read as a status move). OmniUI names a move by its name in capitals, words joined by "_" (its
  -- battle cards drop the punctuation too); the engine wants its number.
  local okP, Pokemon = pcall(require, "src.core.game3.pokemon")
  if not (okP and type(Pokemon) == "table") then Pokemon = nil end
  local keys, numbers, numbersFor = {}, nil, nil
  local function keyOf(id)
    local k = keys[id]
    if not k then
      k = id:upper():gsub("%s+", "_"):gsub("[^%w_]", "")
      keys[id] = k
    end
    return k
  end
  local function moveNumber(id)
    if not (Pokemon and Pokemon.moveName) then return nil end
    local names = rawget(Pokemon, "_moveNames")
    if type(names) ~= "table" then
      pcall(Pokemon.moveName, 1)                      -- (the engine fills its tables at the first ask)
      names = rawget(Pokemon, "_moveNames")
      if type(names) ~= "table" then return nil end
    end
    if numbersFor ~= names then
      numbers, numbersFor = {}, names
      for num, name in pairs(names) do
        if type(num) == "number" and type(name) == "string" and name ~= "" and name ~= "-------" then
          local k = keyOf(name)
          -- (of two moves spelled alike, the lower number is the one kept)
          if not numbers[k] or num < numbers[k] then numbers[k] = num end
        end
      end
    end
    return numbers[keyOf(id)]
  end
  -- (a card that states its own class is left to the mod that made it: Galar Rising's Max Move
  -- cards carry the base move's, `mrClass`; OmniUI asks every provider in turn, ours first)
  hub.category = function(moveId, moveDef)
    if not gen3() then return nil end
    if type(moveDef) == "table" and moveDef.mrClass ~= nil then return nil end
    local num = tonumber(moveId) or (type(moveId) == "string" and moveNumber(moveId)) or nil
    if not num then return nil end
    local split = Types and rawget(Types, "__ndxSplit")
    if split and split.categoryOf then
      local st = Battle and (Battle.getState and Battle.getState() or rawget(Battle, "_st")) or nil
      local class = split.categoryOf(num, st)
      if class == "physical" then return "PHYSICAL" elseif class == "special" then return "SPECIAL" end
    end
    -- (the engine's rows as they stand: asking Pokemon.battleMove would load them where there are none)
    local rows = Pokemon and rawget(Pokemon, "_battleMoves")
    local row = type(rows) == "table" and rows[num] or nil
    if type(row) == "table" and (tonumber(row.power) or 0) > 0 and tonumber(row.type) and Types and Types.isPhysical then
      return Types.isPhysical(row.type) and "PHYSICAL" or "SPECIAL"
    end
    return nil
  end
  -- (the Z-Moves on its move cards while Z-Power is picked: src/gimmicks/gen3_ui.lua sets hub.zCard)
  if type(api.registerMoveCardProvider) == "function" and not hub.registered[api.registerMoveCardProvider] then
    hub.registered[api.registerMoveCardProvider] = true
    api.registerMoveCardProvider(function(_, slot)
      local f = hub.zCard
      if f and gen3() then return f(slot) end
    end)
  end
  if type(api.registerMoveCategoryProvider) == "function" and not hub.registered[api.registerMoveCategoryProvider] then
    hub.registered[api.registerMoveCategoryProvider] = true
    api.registerMoveCategoryProvider(function(moveId, moveDef)
      local c = hub.category
      if c then return c(moveId, moveDef) end
    end)
  end

  -- ------- the Summary's DYNAMAX tab
  local Dx = opts.dynamax
  -- "VINE_LASH" -> "G-Max Vine Lash", made once a move
  local gmaxNames = {}
  local function gmaxName(move)
    local s = gmaxNames[move]
    if not s then
      s = "G-Max " .. tostring(move):lower():gsub("_", " "):gsub("(%a)(%w*)", function(a, b) return a:upper() .. b end)
      gmaxNames[move] = s
    end
    return s
  end
  if Dx and type(api.registerSummaryTab) == "function" then
    -- (drawn every frame while the tab is up: the text options are filled in place and each line is
    -- worked out once per value)
    local GAUGE_ON, GAUGE_OFF = { 0.9, 0.3, 0.3, 1 }, { 0.3, 0.3, 0.3, 1 }
    local headline = { font = "headline", color = WHITE, bold = true }
    local bodyBold = { font = "body", color = WHITE, bold = true }
    local body = { font = "body", color = WHITE }
    local caption = { font = "caption", color = WHITE }
    local yesOpts, noOpts = { kind = "good", font = "tiny" }, { kind = "ghost", font = "tiny" }
    local levelLines, multLines, gmaxLines = {}, {}, { [true] = {}, [false] = {} }
    local function levelLine(level, max)
      local key = level * 100 + max
      local s = levelLines[key]
      if not s then s = ("DYNAMAX LEVEL  %d / %d"):format(level, max); levelLines[key] = s end
      return s
    end
    local function multLine(level)
      local s = multLines[level]
      if not s then
        local mult = ("%.2f"):format(Dx.hpMult(level)):gsub("0+$", ""):gsub("%.$", "")
        s = "HP while Dynamaxed: x" .. mult
        multLines[level] = s
      end
      return s
    end
    local function gmaxLine(move, has)
      local t = gmaxLines[has and true or false]
      local s = t[move]
      if not s then
        local name = gmaxName(move)
        s = has and ("Gigantamaxes, with " .. name .. ".") or ("Max Soup would let it use " .. name .. ".")
        t[move] = s
      end
      return s
    end
    hub.tab = function(game, mon, rx, ry, rw, rh, theme)
      local C = type(theme) == "table" and (theme.colors or theme) or NOC
      local heading, dim = C.heading or WHITE, C.textDim or C.text or WHITE
      headline.color, bodyBold.color, body.color, caption.color = heading, heading, dim, dim
      local x, y = rx + 24, ry + 18
      Layout.drawText("DYNAMAX", x, y, headline)
      y = y + 34
      local raw = type(mon) == "table" and (mon.raw or mon) or nil
      if not gen3() or type(raw) ~= "table" then
        Layout.drawText("Dynamax is part of FireRed to Emerald.", x, y, caption)
        return
      end
      if not Dx.canDynamax(raw) then
        Layout.drawText("This Pokemon can't Dynamax.", x, y, body)
        return
      end
      local level = Dx.level(raw)
      local max = (Dx.data and Dx.data.MAX_LEVEL) or 10
      Layout.drawText(levelLine(level, max), x, y, bodyBold)
      y = y + 24
      -- the gauge: one segment a level
      local segW = math.max(6, math.floor((math.min(rw - 48, 320) - (max - 1) * 3) / max))
      for i = 1, max do
        local on = i <= level
        local col = on and (C.hpRed or GAUGE_ON) or (C.surfaceHigh or C.surface or GAUGE_OFF)
        love.graphics.setColor(col[1], col[2], col[3], col[4] or 1)
        love.graphics.rectangle("fill", x + (i - 1) * (segW + 3), y, segW, 10, 2, 2)
      end
      y = y + 22
      Layout.drawText(multLine(level), x, y, caption)
      y = y + 30
      local move = Dx.gmaxMoveOf(raw)
      if not move then
        Layout.drawText("No Gigantamax form.", x, y, body)
        return
      end
      local has = Dx.hasFactor(raw)
      Layout.drawText("G-MAX FACTOR", x, y, bodyBold)
      Layout.drawBadge(x + 140, y - 1, has and "YES" or "NO", has and yesOpts or noOpts)
      y = y + 26
      Layout.drawText(gmaxLine(move, has), x, y, caption)
    end
    api.registerSummaryTab({ id = Omni.TAB_ID, label = "DYNAMAX",
      draw = function(...) local t = hub.tab; if t then return t(...) end end })
  end

  -- ------- the PC: the G-MAX mark on the selected Pokemon's picture (its frame starts 16 in from the
  -- panel's left and ends 8 above the name's line, 124 tall: renderers/StorageRenderer.lua)
  if Dx and type(api.registerStorageBadge) == "function" then
    local gmaxOpts = { font = "tiny", height = Omni.H, color = Omni.GMAX_FILL, textColor = WHITE, borderColor = Omni.GMAX_RIM }
    hub.pcMark = function(mon, rightX, infoY, rightW, bodyH, theme)
      local raw = type(mon) == "table" and (mon.raw or mon) or nil
      if not gen3() or type(raw) ~= "table" or mon.isEgg or not Dx.canGigantamax(raw) then return end
      Layout.drawBadge(rightX + 16 + Omni.PC_INSET, infoY - 8 - Omni.PC_FRAME + Omni.PC_INSET, "G-MAX", gmaxOpts)
    end
    if not hub.registered[api.registerStorageBadge] then
      hub.registered[api.registerStorageBadge] = true
      api.registerStorageBadge({ id = "woobledex_gmax",
        render = function(...) local m = hub.pcMark; if m then return m(...) end end })
    end
  end
  return true
end

-- Gen 1 / 2 (src/gen12/main.lua): the DYNAMAX tab off the Summary there (OmniUI's registry outlives a
-- game switch); the badges check the generation themselves
function Omni.uninstallTab(api)
  if type(api) == "table" and type(api.summaryTabs) == "table" then api.summaryTabs[Omni.TAB_ID] = nil end
end

return Omni
