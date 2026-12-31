-- Kanto Gear (optional; its battleUi API, api 1, from 4.8.0): the Gear's GEAR and FULL GEAR
-- battle views hide the game's move menu and HP boxes and draw cards of their own, so the Mega
-- Evolution / Ultra Burst / Z-Move / Terastallization button, the Z-Move cards, the type badges, the
-- Stat Hints and the type hint would not show. Through its API instead:
--   registerBattlerTypesProvider: a battler's types as the badges show them (a third type, the
--     types held until their line), and its HP box's mark (Tera and its type, Mega, Primal, Ultra)
--   registerBattlerChipsProvider: its stat changes as chips ("ATK 2x"), the Stat Hints' own
--   registerMoveCardProvider: the Z-Moves while Z-Power is picked (a move with none is "-" and
--     refused), Tera Blast's type once Terastallized (src/gimmicks/gen3_ui.lua's U.zCard)
--   registerEffectivenessProvider: the type hint, from the engine's own damage sum
--     (src/effect_hint.lua), so Hidden Power, Weather Ball, Tera Blast and the rest are right
--   registerMoveCategoryProvider: PHYSICAL / SPECIAL by the Move Split option, else by type
--   registerActionButton: the move menu's button (U.shown / U.toggle, as R and a tap)
--   registerMoveScreen (when the Gear has it): the move screen in the picked change's theme
--     (src/gear_screen.lua)
-- While the Gear has the move menu (its hosting()) the game's own button still shows: the ask is left
-- on the battle UI module (Ui.__ndxGearHost) for src/gimmicks/gen3_ui.lua. The Gear asks only while
-- a Gen 3 battle is on, and copies every answer.
--
-- Installed on game.ready after OmniUI's hookup and before the battle gimmicks' (main.lua), so the
-- gimmicks' modules are looked up when asked, never kept.
local Gear = {}

Gear.ID = "national_dex_gen3"
Gear.BUTTON_ORDER = 20
-- the button's words for each change, and the HP box mark's
Gear.LABELS = { mega = "MEGA", ultra = "ULTRA", z = "Z-MOVE", tera = "TERA", dynamax = "DYNAMAX" }
Gear.MARKS = { mega = "MEGA", ultra = "ULTRA", primal = "PRIMAL", tera = "TERA" }
Gear.NO_Z = "NO Z-MOVE"
Gear.MYSTERY = 9

-- What a battler's HP box says, for a mod with a battle display of its own (the Gear's, below;
-- exports.battleHud, main.lua). opts: { require, chips = src/stat_hints.lua }. -> { types(b), mark(b),
-- chips(b), both(b) } or nil without the engine's battle; each answers nil for nothing to show, in a
-- table of its own used again at the next call.
function Gear.reader(opts)
  local require = opts.require
  local function need(name)
    local ok, m = pcall(require, name)
    return ok and type(m) == "table" and m or nil
  end
  local Healthbox, Ui = need("src.core.game3.battle.healthbox"), need("src.core.game3.battle.ui")
  if not (Healthbox and Ui) then return nil end
  local Types, SH = need("src.core.game3.battle.types"), opts.chips
  local function gimmicks()
    local hub = rawget(Ui, "__ndxGimmickUi")
    local U = type(hub) == "table" and hub.U or nil
    return U and U._state and U._state.G or nil
  end
  local function on(hub)
    if not (hub and hub.enabled) then return true end
    local ok, v = pcall(hub.enabled)
    return not (ok and v == false)
  end
  local function typeId(v)
    if type(v) == "number" then return v end
    if type(v) == "string" and Types and Types.ID then return Types.ID[v:upper()] end
    return nil
  end

  -- ------- types and mark (as src/omni.lua's badges: held types first, ??? only alone)
  local typeOut = {}
  local function types(b)
    if not on(Healthbox.__ndxBadges) then return nil end
    local held = Healthbox.__ndxHeldTypes and Healthbox.__ndxHeldTypes(b)
    local t1 = typeId(held and held[1] or b.type1)
    local t2 = typeId((held and (held[2] or nil)) or (not held and b.type2) or nil)
    local t3 = typeId(b.__ndxType3)
    if t2 == t1 then t2 = nil end
    if t3 == t1 or t3 == t2 then t3 = nil end
    if t1 == Gear.MYSTERY and t2 then t1, t2 = t2, nil end
    if t2 == Gear.MYSTERY then t2 = nil end
    if t3 == Gear.MYSTERY then t3 = nil end
    for k = #typeOut, 1, -1 do typeOut[k] = nil end
    -- (each in turn: any of them may be nil, a third type with no second among them)
    if t1 then typeOut[#typeOut + 1] = t1 end
    if t2 then typeOut[#typeOut + 1] = t2 end
    if t3 then typeOut[#typeOut + 1] = t3 end
    return #typeOut > 0 and typeOut or nil
  end
  local markOut = {}
  local function mark(b)
    local G = gimmicks()
    if not (G and G.markOf) then return nil end
    local shown = G.heldOf and G.heldOf(b) or b
    local kind, what = G.markOf(shown)
    local label = kind and Gear.MARKS[kind]
    if not label then return nil end
    markOut.label, markOut.type = label, kind == "tera" and what or nil
    return markOut
  end
  local answer = {}
  local function typesAndMark(b)
    if type(b) ~= "table" then return nil end
    answer.types, answer.mark = types(b), mark(b)
    if not (answer.types or answer.mark) then return nil end
    return answer
  end

  -- ------- stat chips (the Stat Hints' own words; the cause-then-effect hold while a move plays)
  local chipList = {}
  local function stageOf(battler, k)
    local s = battler.stages
    return type(s) == "table" and s[k] or 0
  end
  local function chips(b)
    local hints = Healthbox.__ndxStatHints
    if not (SH and type(b) == "table" and on(hints)) then return nil end
    local hold = hints and hints.hold
    local list
    if hold and hints.playing and hints.playing() then
      list = SH.chips(hold.read, b, chipList)
    else
      if hold then hold.take(b, stageOf, b) end
      list = SH.chips(stageOf, b, chipList)
    end
    return list and #list > 0 and list or nil
  end
  return { types = types, mark = mark, chips = chips, both = typesAndMark }
end

-- api: the Gear's exports.battleUi; opts: { require, log, chips = src/stat_hints.lua,
-- hint = src/effect_hint.lua's state, screen = src/gear_screen.lua (else Gear.Screen, which main.lua
-- sets) }. -> whether it is in.
function Gear.install(api, opts)
  if type(api) ~= "table" or api.api ~= 1 or type(api.registerActionButton) ~= "function" then return false end
  local require = opts.require
  local function need(name)
    local ok, m = pcall(require, name)
    return ok and type(m) == "table" and m or nil
  end
  local Healthbox, Ui = need("src.core.game3.battle.healthbox"), need("src.core.game3.battle.ui")
  if not (Healthbox and Ui) then return false end
  local Types, Pokemon = need("src.core.game3.battle.types"), need("src.core.game3.pokemon")
  local hint = opts.hint

  -- the move menu's button and the gimmicks (src/gimmicks/gen3_ui.lua, installed after this)
  local function gimmickUi()
    local hub = rawget(Ui, "__ndxGimmickUi")
    return type(hub) == "table" and hub.U or nil
  end
  local read = Gear.reader(opts)
  if not read then return false end

  -- ------- move cards: the Z-Moves, Tera Blast's type
  local noZ = {}
  local function card(slot)
    local U = gimmickUi()
    local c = U and U.zCard and U.zCard(slot)
    if type(c) ~= "table" then return nil end
    if c.name == "-" then
      noZ.name, noZ.type, noZ.power, noZ.accuracy = "-", c.type, 0, 0
      noZ.description, noZ.disabled, noZ.disabledLabel = c.description or c.desc, true, Gear.NO_Z
      return noZ
    end
    return c
  end

  -- ------- the type hint against the Gear's target (nil in a double battle until one is picked)
  local function effectiveness(slot, target)
    if not (hint and hint.against and type(target) == "table") then return nil end
    return hint.against(slot, target)
  end

  -- ------- a move's class: Move Split's, else Gen 3's by type
  local function category(_, ctx, slot)
    local b = type(ctx) == "table" and ctx.battler
    local mon = type(b) == "table" and b.mon
    local num = type(mon) == "table" and type(mon.moves) == "table" and tonumber(mon.moves[slot]) or nil
    if not num then return nil end
    local split = Types and rawget(Types, "__ndxSplit")
    if split and split.categoryOf then
      local class = split.categoryOf(num, ctx.raw)
      if class == "physical" then return "PHYSICAL" elseif class == "special" then return "SPECIAL" end
    end
    local rows = Pokemon and rawget(Pokemon, "_battleMoves")
    local row = type(rows) == "table" and rows[num] or nil
    if type(row) == "table" and (tonumber(row.power) or 0) > 0 and tonumber(row.type) and Types and Types.isPhysical then
      return Types.isPhysical(row.type) and "PHYSICAL" or "SPECIAL"
    end
    return nil
  end

  -- ------- the button
  local buttonOut = {}
  local function buttonState()
    local U = gimmickUi()
    if not (U and U.shown) then return nil end
    local kind, picked, teraType = U.shown()
    local label = kind and Gear.LABELS[kind]
    if not label then return nil end
    buttonOut.label, buttonOut.armed = label, picked and true or false
    buttonOut.type = kind == "tera" and teraType or nil
    return buttonOut
  end
  local function press()
    local U = gimmickUi()
    return U and U.toggle and U.toggle() or false
  end

  -- (a new game binds again: what this mod had is taken back first, so the Gear keeps one of each)
  api.unregister(Gear.ID)
  local okAll = api.registerBattlerTypesProvider(Gear.ID, read.both)
  okAll = api.registerBattlerChipsProvider(Gear.ID, read.chips) and okAll
  okAll = api.registerMoveCardProvider(Gear.ID, card) and okAll
  okAll = api.registerEffectivenessProvider(Gear.ID, effectiveness) and okAll
  okAll = api.registerMoveCategoryProvider(Gear.ID, category) and okAll
  okAll = api.registerActionButton({ id = Gear.ID, order = Gear.BUTTON_ORDER, state = buttonState, press = press })
    and okAll
  -- (asked by src/gimmicks/gen3_ui.lua; the game's own button shows beside the Gear's)
  rawset(Ui, "__ndxGearHost", function() return api.hosting() == true end)
  -- (a Gear with registerMoveScreen: its move screen themed while a change is picked)
  local screen = opts.screen or Gear.Screen
  if screen then pcall(screen.install, api, Ui, Gear.ID) end
  return okAll and true or false
end

return Gear
