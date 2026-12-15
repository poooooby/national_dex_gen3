-- OmniUI on Red / Blue / Yellow and Gold / Silver / Crystal (optional; src/omni.lua is Gen 3's).
-- OmniUI draws its own battle cards over the game's HUDs, so what WoobleDex puts by the HUDs goes
-- on its cards through its public API:
--   registerBattlerBadge          each card's types as coloured pills (option type_badges), then the
--                                 Stat Hints chips (option stat_hints), laid out as on Gen 3 (under
--                                 a foe's card, above yours). The chips are src/gen12/stat_hints.lua's
--                                 (state.chipsFor): cause, then effect, as by the HUDs.
--   registerBattleWidget          the type hint (src/gen12/effect_hint.lua) as a tag on each move card;
--                                 the chosen move's heads the foe's row too
--   registerMoveCategoryProvider  a damaging move's PHYSICAL / SPECIAL as this game's battle has it
--                                 (the Move Split option, else by type with this mod's types: Steel
--                                 and Fairy on Red, Fairy on Gold).
-- OmniUI's registries outlive a game switch, so the renders are registered once per OmniUI
-- (GameVersion.__ndxOmni12, keyed by its register function) and call through a hub the latest
-- install refills; each checks it is running on Gen 1 / 2 (the Gen 3 bridge checks Gen 3).

local Omni12 = {}

Omni12.IDS = { enemy = "woobledex12_enemy", player = "woobledex12_player" }

-- opts: { require, generation, layout = src/omni.lua (Omni.TYPE_NAMES, flow, flowBeside, sizes),
-- badges = src/gen12/type_badges.lua, colors = src/type_badges.lua COLORS, chips = src/stat_hints.lua,
-- hints = fn() -> the Gen 1/2 Stat Hints state (or nil), option = fn(key) -> value, game = fn() ->
-- the running game, mech = fn() -> mod.exports._mech, hint = src/gen12/effect_hint.lua's state
-- (optional) }. api: OmniUI's exports.
function Omni12.install(api, opts)
  if type(api) ~= "table" or type(api.registerBattlerBadge) ~= "function" then return false end
  local require, gen, L = opts.require, opts.generation, opts.layout
  local okGV, GV = pcall(require, "src.core.GameVersion")
  if not (okGV and type(GV) == "table") then return false end
  local hub = rawget(GV, "__ndxOmni12")
  if not hub then
    hub = { registered = setmetatable({}, { __mode = "k" }) }
    GV.__ndxOmni12 = hub
  end
  local function here()
    if not GV.generation then return true end
    local ok, g = pcall(GV.generation)
    return ok and (g == 1 or g == 2)
  end
  local function option(key)
    local ok, v = pcall(opts.option, key)
    return not ok or v ~= false
  end

  local Layout = api.Layout
  local fills, rims = {}, {}
  local function hex(h)
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, 1 }
  end
  for id, h in pairs(opts.colors or {}) do
    local c = hex(h)
    fills[id] = c
    rims[id] = { c[1] * 0.6, c[2] * 0.6, c[3] * 0.6, 1 }
  end
  local WHITE = { 1, 1, 1, 1 }
  local widths = {}
  local function width(text)
    local w = widths[text]
    if not w then
      local ok, tw = pcall(Layout.textWidth, text, "tiny")
      w = (ok and tonumber(tw) or #text * 7) + 2 * L.PAD
      widths[text] = w
    end
    return w
  end

  -- the battle on the stack: Red's BattleState; Gold's screen (its model is screen.battle)
  local GS
  if gen == 2 then
    local okS, mod2 = pcall(require, "src.ui.gen2.BattleState")
    GS = okS and type(mod2) == "table" and mod2 or nil
  end
  local function activeBattle()
    local game = opts.game()
    local states = game and game.stack and game.stack.states
    if type(states) ~= "table" then return nil end
    for i = #states, 1, -1 do
      local s = states[i]
      if type(s) == "table" and ((gen == 1 and s.isBattleState)
          or (GS and s.activeMon == GS.activeMon and type(s.battle) == "table")) then
        return s
      end
    end
    return nil
  end
  -- the live battler behind a side's card, the battle the mechanics layer keys it by, and whether
  -- a turn is playing back
  local function liveSide(side)
    local s = activeBattle()
    if not s then return nil end
    if gen == 1 then
      local hints = opts.hints and opts.hints()
      local playing = hints and hints.playing and hints.playing(s) or false
      return s[side], s, playing
    end
    local model = type(s.battle) == "table" and s.battle or nil
    if not model then return nil end
    local mon
    if type(s.activeMon) == "function" then
      local ok, m = pcall(s.activeMon, s, side)
      if ok then mon = m end
    end
    return mon or model[side], model, s.phase == "resolving"
  end

  local items, typeIds, chipList = {}, {}, {}
  for i = 1, 12 do items[i] = { w = 0 } end
  local function collect(side, slot)
    local n = 0
    if opts.hint and side == "enemy" then
      local text, up = opts.hint.forFoe(activeBattle())
      if text then
        n = 1
        local it = items[1]
        it.kind, it.text, it.up, it.w = "hint", text, up, width(text)
      end
    end
    if option("type_badges") and opts.badges then
      local ids = opts.badges.ids(slot.types, typeIds)
      for k = 1, #ids do
        local name = L.TYPE_NAMES[ids[k]]
        if name and n < #items then
          n = n + 1
          local it = items[n]
          it.kind, it.type, it.text, it.w = "type", ids[k], name, width(name)
        end
      end
    end
    local hints = opts.hints and opts.hints()
    if option("stat_hints") and hints and hints.chipsFor then
      local battler, battle, playing = liveSide(side)
      if battler then
        local ok, chips = pcall(hints.chipsFor, battle, battler, side, playing, chipList)
        if ok and type(chips) == "table" then
          for i = 1, #chips do
            if n >= #items then break end
            n = n + 1
            local it = items[n]
            it.kind, it.text, it.up, it.w = "chip", chips[i].text, chips[i].up, width(chips[i].text)
          end
        end
      end
    end
    return n
  end

  -- (drawn every frame on each card: the badges' options are two tables filled in place, never
  -- made per pill; OmniUI's drawBadge and its themes only read them)
  local drawTheme
  local GREEN, RED, NOC = { 0.3, 0.8, 0.4, 1 }, { 0.9, 0.3, 0.3, 1 }, {}
  local typeOpts = { font = "tiny", height = L.H, width = 0, textColor = WHITE }
  local chipOpts = { font = "tiny", height = L.H, width = 0 }
  local function place(i, x, y)
    local it = items[i]
    local C = drawTheme and (drawTheme.colors or drawTheme) or NOC
    if it.kind == "type" then
      typeOpts.width, typeOpts.color, typeOpts.borderColor = it.w, fills[it.type], rims[it.type]
      Layout.drawBadge(x, y, it.text, typeOpts)
    elseif it.kind == "hint" then
      local c = opts.chips.color(it.up)
      typeOpts.width, typeOpts.color, typeOpts.borderColor = it.w, c, c
      Layout.drawBadge(x, y, it.text, typeOpts)
    else
      local ink = it.up and (C.hpGreen or GREEN) or (C.hpRed or RED)
      chipOpts.width, chipOpts.color, chipOpts.textColor, chipOpts.borderColor = it.w, C.surfaceHigh or C.surface, ink, ink
      Layout.drawBadge(x, y, it.text, chipOpts)
    end
  end

  hub.render = function(side, slot, x, y, theme, w, h)
    if not (here() and type(slot) == "table" and slot.active ~= false) then return end
    local n = collect(side, slot)
    if n == 0 then return end
    local vw = 800
    if love and love.graphics and love.graphics.getDimensions then vw = love.graphics.getDimensions() end
    local cw, ch = tonumber(w), tonumber(h)
    if not (cw and ch) then
      local ctx = Layout.getContext and Layout.getContext(vw, 600) or {}
      cw, ch = L.cardSize(side, vw, ctx.isUltraCompact)
    end
    drawTheme = theme
    if side == "enemy" then
      L.flow(items, n, x, y + ch + L.MARGIN, cw, false, place)
    else
      L.flow(items, n, x, y - L.MARGIN, cw, true, place)
    end
    drawTheme = nil
  end
  -- each move card's tag
  local cardScreen
  local function card(i) return opts.hint.card(cardScreen, i) end
  hub.cards = opts.hint and function(layout)
    local rects = type(layout) == "table" and layout.moveRects
    cardScreen = type(rects) == "table" and here() and activeBattle() or nil
    if cardScreen then L.drawTags(Layout, rects, card, width, opts.chips) end
  end or nil
  if type(api.registerBattleWidget) == "function" and not hub.registered[api.registerBattleWidget] then
    hub.registered[api.registerBattleWidget] = true
    api.registerBattleWidget({ id = "woobledex12_type_hints", render = function(_, layout)
      local f = hub.cards
      if f then f(layout) end
    end })
  end
  if not hub.registered[api.registerBattlerBadge] then
    hub.registered[api.registerBattlerBadge] = true
    for _, side in ipairs({ "enemy", "player" }) do
      api.registerBattlerBadge({ id = Omni12.IDS[side], side = side,
        render = function(slot, x, y, theme, w, h)
          local r = hub.render
          if r then r(side, slot, x, y, theme, w, h) end
        end })
    end
  end

  -- ------- a move's PHYSICAL / SPECIAL, as the running battle has it (OmniUI asks for every move it
  -- draws, every frame: the engine modules are looked up once)
  local engineMods = {}
  local function engine(name)
    local m = engineMods[name]
    if m == nil then
      local ok, r = pcall(require, name)
      m = ok and type(r) == "table" and r or false
      engineMods[name] = m
    end
    return m or nil
  end
  local function category(moveId, moveDef, game)
    if not here() then return nil end
    game = game or opts.game()
    local moves = game and game.data and game.data.moves
    local move = type(moves) == "table" and type(moveId) == "string" and moves[moveId] or nil
    if type(move) ~= "table" then return nil end
    if (tonumber(move.power) or 0) <= 0 then return nil end
    local mech = opts.mech and opts.mech()
    local core = mech and mech.core
    local by = core and core.moveCategory and core.moveCategory(move)
    if not by then
      if gen == 1 then
        local TypeChart = engine("src.battle.TypeChart")
        local c = move.category or (TypeChart and TypeChart.category and TypeChart.category(move.type))
        by = c == "special" and "special" or "physical"
      else
        local Damage = engine("src.battle.gen2.Damage")
        if not (Damage and Damage.isPhysical) then return nil end
        local chart = game.data.type_chart
        local okP, physical = pcall(Damage.isPhysical, move.type, chart and chart.types)
        if not okP then return nil end
        by = physical and "physical" or "special"
      end
    end
    return by == "special" and "SPECIAL" or "PHYSICAL"
  end
  hub.category = category
  if type(api.registerMoveCategoryProvider) == "function" and not hub.registered[api.registerMoveCategoryProvider] then
    hub.registered[api.registerMoveCategoryProvider] = true
    api.registerMoveCategoryProvider(function(moveId, moveDef, game)
      local c = hub.category
      if c then return c(moveId, moveDef, game) end
    end)
  end
  return true
end

return Omni12
