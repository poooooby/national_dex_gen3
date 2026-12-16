-- The move menu's button for Mega Evolution, Ultra Burst and Z-Moves on a Gen 3 game: the Deluxe
-- Battle Kit's own button (its art: off, then lit when picked) over the move menu's top left
-- corner while the Pokemon choosing can, and R to pick it (or put it back). Backing out of the
-- move menu puts it back too. With Z-Power picked the menu shows the Z-Moves (and a doubles
-- battle's target choice works on them): a status move as "Z-" and its name, a move with no Z-Move
-- as "-", which A refuses.
--
--   U.install({ require, gimmicks = src/gimmicks/gen3.lua, fx = data/gimmick_fx.lua, image = fn(file) })
--
-- Max Raids' DYNAMAX button stands in the same place; src/gimmicks/gen3.lua offers nothing in a
-- battle where its Dynamax is allowed, so the two never show together. FireRed / LeafGreen open
-- their Help System on L or R: while our button shows, R is ours (L still opens it). A tap or a
-- click on the button picks it too (input.pointer, held only while the button shows). With OmniUI's
-- battle deck on (its overlay hides the game's move menu) the button stands over the deck's top
-- left corner at window resolution instead, drawn from its battle widget (src/omni.lua), and its
-- move cards show the Z-Moves (its move card provider, src/omni.lua, asks U.zCard).
local U = {}

U.BUTTON = { x = 2, y = 98, h = 15 }     -- in the game's 240 x 160, over the move menu
local state = {}
U._state = state

local function req(require, name)
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

local function activeBattler(Ui, State, st)
  if not st then return nil end
  if st.double then return State.battler(st, Ui._active or 0) end
  return st.player
end

-- the button's art for a change: its cell in the atlas (two halves: off, then on)
local CURSOR = { mega = "cursor_mega", ultra = "cursor_ultra", z = "cursor_zmove", tera = "cursor_tera" }

-- whether the button shows now, and for what: kind, picked
function U.shown()
  local Ui, State, G = state.Ui, state.State, state.G
  local st = Ui and Ui._st
  if not (st and Ui._mode == "moves" and G and G.allowed(st)) then return nil end
  local b = activeBattler(Ui, State, st)
  if not b or b.side ~= "player" then return nil end
  local picked = G.selected(b)
  if picked then return picked, true end
  local kind = G.offer(st, b)
  return kind, false
end

-- the button's page and its half's quad (off / on), or nil
local function buttonArt(kind, on)
  local fx = state.fx
  local name = CURSOR[kind]
  local c = name and fx and fx.cells and fx.cells[name]
  if not c then return end
  local page = state.pages[c.page]
  if page == nil then
    page = state.image(fx.pages[c.page].file) or false
    if page then page:setFilter("linear", "linear") end
    state.pages[c.page] = page
  end
  if not page then return end
  local half = c.h / 2
  local q = state.quad
  if not q then
    q = love.graphics.newQuad(0, 0, 1, 1, page:getDimensions())
    state.quad = q
  end
  q:setViewport(c.x, c.y + (on and half or 0), c.w, half, page:getDimensions())
  return page, q, c.w, half
end

local function drawButton(kind, on)
  local page, q, _, half = buttonArt(kind, on)
  if not page then return end
  local B = U.BUTTON
  local k = B.h / half
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(page, q, B.x, B.y, 0, k, k)
end

-- OmniUI's deck: the button over its top left corner (as Max Raids' DYNAMAX one), a game pixel two
-- window units grown with the display's scale, on whole screen pixels; where it went, for taps
U.OMNI_N = 2
local omniAt = { x = 0, y = 0, w = 0, h = 0, frame = -9 }
function U.omniDraw(layout)
  local deck = type(layout) == "table" and layout.deck
  if not (type(deck) == "table" and tonumber(deck.x) and tonumber(deck.y)) then return end
  local okS, kind, on = pcall(U.shown)
  if not (okS and kind) then return end
  local page, q, w, half = buttonArt(kind, on)
  if not page then return end
  local G = love.graphics
  local d = G.getDPIScale and G.getDPIScale() or 1
  if not (d and d > 0) then d = 1 end
  local n = math.max(1, math.floor(U.OMNI_N * d + 0.5)) / d
  local h = U.BUTTON.h * n
  local k = h / half
  local x = math.floor((deck.x + 10) * d + 0.5) / d
  local y = math.floor((deck.y - h - 6) * d + 0.5) / d
  omniAt.x, omniAt.y, omniAt.w, omniAt.h, omniAt.frame = x, y, w * k, h, state.frame or 0
  G.push("all")
  G.setColor(1, 1, 1, 1)
  G.draw(page, q, x, y, 0, k, k)
  G.pop()
  local slot = state.slot
  if slot then pcall(slot.on, slot) end
end
-- whether OmniUI drew the button lately (then the game's own UI leaves it out)
local function omniLive() return (state.frame or 0) - omniAt.frame <= 2 end
U.omniLive = omniLive

U.drawButton = function(kind, on) return drawButton(kind, on) end

-- OmniUI's move card for a slot (its deck, not the game's menu, shows the moves): the Z-Move's
-- while Z-Power is picked, else nil
function U.zCard(slot)
  local Ui, G = state.Ui, state.G
  local st = Ui and Ui._st
  local b = st and activeBattler(Ui, state.State, st)
  if not (b and G and G.selected(b) == "z") then return nil end
  return G.zCard(b, tonumber(slot))
end

-- a tap or click to the game's 240 x 160: where WoobleView put the UI (its uiMap, window units; the
-- button is below its split), else the game's own fit of the viewport
function U.toUi(ev)
  local okV, view = pcall(state.view)
  if okV and type(view) == "table" and type(view.features) == "table" and view.features.uiMap
    and type(view.uiMap) == "function" and type(view.isActive) == "function" and view.isActive() then
    local okM, map = pcall(view.uiMap)
    if okM and type(map) == "table" and (tonumber(map.sx) or 0) > 0 and (tonumber(map.sy) or 0) > 0 then
      return ((tonumber(ev.x) or -1) - map.x) / map.sx, ((tonumber(ev.y) or -1) - map.y) / map.sy
    end
  end
  local Viewport, Display = state.Viewport, state.Display
  if not (Viewport and Display and Viewport.dimensions and Display.fit and ev.insideGame) then return nil end
  local vw, vh = Viewport.dimensions()
  local a, ox, oy, _, _, f = Display.fit(vw, vh)
  if not (a and a > 0) then return nil end
  return ((tonumber(ev.gameX) or -1) - ox) / a, ((tonumber(ev.gameY) or -1) - oy) / (f or a)
end

-- the button's width in the game's pixels (its art's)
local function buttonW(kind)
  local c = state.fx and state.fx.cells and state.fx.cells[CURSOR[kind] or ""]
  if not c then return 0 end
  return c.w * U.BUTTON.h / (c.h / 2)
end

-- pick the button (or put it back) for the Pokemon choosing: R or a tap
function U.toggle()
  local Ui, G = state.Ui, state.G
  local st = Ui and Ui._st
  local b = st and activeBattler(Ui, state.State, st)
  local kind, picked = U.shown()
  if not (b and kind) then return false end
  G.select(st, b, (not picked) and kind or nil)
  if state.Audio and state.Audio.playSe and state.Se and state.Se.SE_SELECT then pcall(state.Audio.playSe, state.Se.SE_SELECT) end
  return true
end

-- input.pointer: a press on the button
function U.pointer(nxt, game, ev)
  if type(ev) == "table" and ev.phase == "pressed" then
    local kind = U.shown()
    if kind and omniLive() then
      local x, y = tonumber(ev.x) or -1, tonumber(ev.y) or -1
      local A = omniAt
      if x >= A.x and y >= A.y and x <= A.x + A.w and y <= A.y + A.h and U.toggle() then return true end
    elseif kind then
      local x, y = U.toUi(ev)
      local B = U.BUTTON
      if x and x >= B.x and y >= B.y and x <= B.x + buttonW(kind) and y <= B.y + B.h then
        if U.toggle() then return true end
      end
    end
  end
  return nxt(game, ev)
end

function U.install(opts)
  local require = opts.require
  state.Ui = req(require, "src.core.game3.battle.ui")
  state.State = req(require, "src.core.game3.battle.state")
  state.Audio = req(require, "src.core.game3.audio")
  state.Se = req(require, "src.core.game3.se_ids")
  state.Moves = req(require, "src.core.game3.battle.moves")
  state.G, state.fx, state.image = opts.gimmicks, opts.fx, opts.image
  state.view = opts.view or function() return nil end
  state.Viewport = req(require, "src.render.GameViewport")
  state.Display = req(require, "src.core.game3.display")
  state.pages = {}
  -- (the tap: held while the button shows)
  if state.slot then state.slot:off() end
  state.slot = (opts.Slot and opts.mod) and opts.Slot.new(opts.mod, "input.pointer",
    function(nxt, game, ev) return U.pointer(nxt, game, ev) end) or nil
  local Ui = state.Ui
  if not (Ui and state.State and state.G) then return false, "no battle UI" end
  -- (OmniUI's battle widget, src/omni.lua's, draws the button on its deck when it is there)
  local GV = req(require, "src.core.GameVersion")
  local ohub = GV and rawget(GV, "__ndxOmni3")
  if type(ohub) == "table" then
    ohub.gimmick = function(layout) return U.omniDraw(layout) end
    ohub.zCard = function(slot) return U.zCard(slot) end
  end
  local hub = rawget(Ui, "__ndxGimmickUi")
  if hub then
    hub.U = U
    return true
  end
  hub = { U = U }
  rawset(Ui, "__ndxGimmickUi", hub)

  -- the move menu's names while the Z-Moves show
  local Moves = state.Moves
  if Moves and type(Moves.displayName) == "function" then
    local displayName = Moves.displayName
    Moves.displayName = function(mv, ...)
      local u = hub.U
      if u and u._state.labels then
        local label = u._state.G.zLabel(mv)
        if label then return label end
      end
      return displayName(mv, ...)
    end
  end

  -- R picks it; leaving the move menu puts it back; with Z-Power picked, the menu on the Z-Moves
  local handleInput = Ui.handleInput
  Ui.handleInput = function(input, ...)
    local u = hub.U
    local st = Ui._st
    local mode = Ui._mode
    if not (u and input and st and (mode == "moves" or mode == "target")) then return handleInput(input, ...) end
    local s = u._state
    local G = s.G
    local b = activeBattler(Ui, s.State, st)
    if b and mode == "moves" and input:wasPressed("r") and not input:wasPressed("l") and u.toggle() then return true end
    local z = b and G.selected(b) == "z"
    if z and mode == "moves" and input:wasPressed("a") and not G.zSlot(b, Ui._moveIndex) then
      if s.Audio and s.Audio.playSe and s.Se and s.Se.SE_FAILURE then pcall(s.Audio.playSe, s.Se.SE_FAILURE) end
      return true
    end
    local swapped = z and G.zSwapIn(b)
    local ok, r = pcall(handleInput, input, ...)
    if swapped then G.zSwapOut(b) end
    if not ok then error(r, 0) end
    if b and Ui._mode == "menu" and G.selected(b) then G.select(st, b, nil) end
    return r
  end

  local draw = Ui.draw
  Ui.draw = function(w, h, ...)
    local u = hub.U
    local s = u and u._state
    local swapped, b = false, nil
    local mode = Ui._mode
    local st = Ui._st
    if s and st and (mode == "moves" or mode == "target") then
      b = activeBattler(Ui, s.State, st)
      if b and s.G.selected(b) == "z" then
        swapped = s.G.zSwapIn(b)
        s.labels = swapped
      end
    end
    local ok, a, b2, c = pcall(draw, w, h, ...)
    if swapped then
      s.G.zSwapOut(b)
      s.labels = false
    end
    if not ok then error(a, 0) end
    if u and love and love.graphics then
      local s = u._state
      s.frame = (s.frame or 0) + 1
      local okS, kind, on = pcall(u.shown)
      if okS and kind and not u.omniLive() then pcall(u.drawButton, kind, on) end
      local slot = s.slot
      if slot then
        if okS and kind then pcall(slot.on, slot) elseif slot:held() then slot:off() end
      end
    end
    return a, b2, c
  end

  local Help = req(require, "src.ui.game3.help_system")
  if Help and type(Help.update) == "function" then
    local helpUpdate = Help.update
    Help.update = function(game, ...)
      local input = type(game) == "table" and game.input or nil
      local u = hub.U
      if u and not Help.open and input and input.wasPressed and input:wasPressed("r") and not input:wasPressed("l") then
        local ok, kind = pcall(u.shown)
        if ok and kind then return false end
      end
      return helpUpdate(game, ...)
    end
  end
  return true
end

return U
