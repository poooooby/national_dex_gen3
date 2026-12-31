-- Standalone: luajit mods/national_dex_gen3/tests/gear_test.lua [game] (from the gen1recomp root;
-- FireRed by default, needs that cart imported).
--
-- Kanto Gear (src/gear.lua): through a stand-in of the Gear's battleUi API (api 1), a battler's
-- types (a third type too) and its HP box's mark, its stat changes as chips, the Z-Moves on the move
-- cards while Z-Power is picked (a move with none refused), the type hint from the engine's own
-- damage sum, a move's class, and the move menu's button (its state and a press, as R); a second
-- install leaves one of each; while the Gear has the move menu, the game's own button still takes a tap.
-- The Gear's move screen (src/gear_screen.lua): asked for the picked change, and drawn for every
-- theme in both skins, Light and Dark, GEAR and FULL GEAR (a stand-in skin and graphics), with the
-- Gear's own strip, cards and button pieces called and nothing left on the graphics stack.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local H = dofile((arg[0]:gsub("\\", "/"):match("^(.*)/") or ".") .. "/_gen3.lua")
local GAME = arg[1] or "firered"

local data = H.gen3Data(GAME)
H.useCart(GAME)
data.gen3Moves = require("src.core.game3.battle.moves")
data.gen3Items = require("src.core.game3.items_data")

local run = T.sdk.loadMods({ "mods/national_dex_gen3" }, { data = data, generation = 3 })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")
pcall(require("src.mods.Gen3Compat").applyMerged, { mods = run.loader, data = data })

local session = { version = GAME, party = {} }
local Runtime = require("src.core.game3.runtime")
Runtime.getSession = function() return session end
run.loader.events:emit("game.ready", {})

local ItemsData = require("src.core.game3.items_data")
local Pokemon = require("src.core.game3.pokemon")
local State = require("src.core.game3.battle.state")
local Adapter = require("src.core.game3.battle.adapter")
local Engine = require("src.core.game3.battle.engine")
local Battle = require("src.core.game3.battle")
local BUi = require("src.core.game3.battle.ui")
local Types = require("src.core.game3.battle.types")
ItemsData.applyProfile(GAME)

local exports = run.loader.exports.national_dex_gen3
local G = exports._gimmicks
local hint = exports._typeHints
local uhub = rawget(BUi, "__ndxGimmickUi")
local U = uhub and uhub.U
T.check(G ~= nil and U ~= nil and hint ~= nil, "the gimmicks, their button and the type hints are in")
local ghub = rawget(Engine, "__ndxGimmicks")

-- ------- a stand-in of the Gear's battleUi (it refuses a second provider of a kind, as the Gear does)
local providers, buttons, screens, hosting, unregistered = {}, {}, {}, false, 0
local function add(kind)
  return function(id, fn)
    providers[kind] = providers[kind] or {}
    if providers[kind][id] then return nil, "already registered" end
    providers[kind][id] = fn
    return true
  end
end
local api = { api = 1,
  registerBattlerTypesProvider = add("types"), registerBattlerChipsProvider = add("chips"),
  registerMoveCardProvider = add("card"), registerEffectivenessProvider = add("effectiveness"),
  registerMoveCategoryProvider = add("category"), registerInputHold = add("hold"),
  registerActionButton = function(spec)
    if buttons[spec.id] then return nil, "already registered" end
    buttons[spec.id] = spec
    return true
  end,
  registerMoveScreen = function(spec)
    if screens[spec.id] then return nil, "already registered" end
    screens[spec.id] = spec
    return true
  end,
  unregister = function(id)
    unregistered = unregistered + 1
    for _, list in pairs(providers) do list[id] = nil end
    buttons[id], screens[id] = nil, nil
    return true
  end,
  hosting = function() return hosting end,
}

local Gear = dofile("mods/national_dex_gen3/src/gear.lua")
Gear.Screen = dofile("mods/national_dex_gen3/src/gear_screen.lua")
local SH = dofile("mods/national_dex_gen3/src/stat_hints.lua")
local opts = { require = require, chips = SH, hint = hint }
T.eq(Gear.install({ api = 2 }), false, "a Gear without api 1 is left alone")
T.eq(Gear.install(api, opts), true, "installs")
T.eq(Gear.install(api, opts), true, "a second install (a new game) takes back what it had first")
T.eq(unregistered, 2, "(each install unregistered first)")
local ID = Gear.ID
for _, kind in ipairs({ "types", "chips", "card", "effectiveness", "category" }) do
  T.check(providers[kind] and type(providers[kind][ID]) == "function", "its " .. kind .. " provider is in")
end
T.check(buttons[ID] and buttons[ID].order == 20, "its button is in, after Galar Rising's Dynamax (10)")
T.eq(type(rawget(BUi, "__ndxGearHost")), "function", "the Gear's ask is on the battle UI module")
T.check(screens[ID] and type(screens[ID].active) == "function" and type(screens[ID].draw) == "function",
  "its move screen is in")

-- ------- a battle: Charmander (Ember, Tackle) holding a Firium Z, against Chansey
local itemOf = {}
for _, it in ipairs(H.module("data/gimmicks.lua").items) do itemOf[it.id] = ItemsData.toNumericId(it.id) or it.index end
local function mon(id, extra)
  local slot = Pokemon.speciesFromName(id)
  local m = { species = slot, speciesId = slot, level = 50, personality = 8, otId = 1, nickname = "",
    ivs = { hp = 31, atk = 31, def = 31, spe = 31, spa = 31, spd = 31 },
    evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 }, moves = { 33 }, pp = { 35 }, maxPp = { 35 } }
  for k, v in pairs(extra or {}) do m[k] = v end
  Pokemon.applyStats(m)
  m.hp = m.hp or m.maxHp
  return m
end
Battle._st = nil
local st = State.new({ wild = true, playerName = "RED", foeMon = mon("CHANSEY"),
  playerParty = { mon("CHARMANDER", { item = itemOf.FIRIUM_Z, moves = { 52, 33 }, pp = { 25, 35 }, maxPp = { 25, 35 } }) } })
st.turn = 1
local ad = Adapter.new(st, function() end)
Battle._adapter, Battle._st = ad, st
if ghub and ghub.reset then ghub.reset() end
G.testKeys({ Z_RING = true })
local oldSt, oldMode = BUi._st, BUi._mode
BUi._st, BUi._mode = st, "moves"
local ctx = { generation = 3, raw = st, battler = st.player, battlerId = st.player.id, target = st.enemy, prompt = "moves" }

-- types and the mark
local FIRE, FAIRY = Types.ID.FIRE, Types.ID.FAIRY
local a = providers.types[ID](st.player, ctx)
T.check(a and a.types and a.types[1] == FIRE and a.types[2] == nil, "Charmander: Fire alone")
T.eq(a and a.mark, nil, "(no mark yet)")
st.player.__ndxType3 = FAIRY
a = providers.types[ID](st.player, ctx)
T.check(a and a.types[2] == FAIRY, "a third type follows (Forest's Curse, Trick-or-Treat)")
st.player.__ndxType3 = nil
st.player.__ndxTera = "FIRE"
a = providers.types[ID](st.player, ctx)
T.check(a and a.mark and a.mark.label == "TERA" and a.mark.type == "FIRE", "a Terastallized battler: its mark and type")
st.player.__ndxTera = nil

-- chips
T.eq(providers.chips[ID](st.player, ctx), nil, "no stat changes, no chips")
st.player.stages = st.player.stages or {}
st.player.stages.attack = 2
local chips = providers.chips[ID](st.player, ctx)
T.check(chips and chips[1] and chips[1].text:find("ATK", 1, true) and chips[1].up == true,
  "a rise is a chip (" .. tostring(chips and chips[1] and chips[1].text) .. ")")
st.player.stages.attack = 0

-- the button: unlit, a press picks Z-Power (as R), the cards show the Z-Moves
local button = buttons[ID]
local s = button.state(ctx)
T.check(s and s.label == "Z-MOVE" and s.armed == false, "the button offers Z-Power, unlit")
T.eq(providers.card[ID](1, ctx), nil, "no Z-Move cards before it is picked")
T.eq(button.press(ctx), true, "a press picks it")
T.eq(G.selected(st.player), "z", "Z-Power is picked")
T.eq(button.state(ctx).armed, true, "the button is lit")
local card = providers.card[ID](1, ctx)
T.eq(card and card.name, "Inferno Overdrive", "Ember's card: Inferno Overdrive")
T.eq(card and card.power, 100, "(at its power)")
local none = providers.card[ID](2, ctx)
T.check(none and none.name == "-" and none.disabled == true and none.disabledLabel == Gear.NO_Z,
  "Tackle has no Z-Move with a Firium Z: refused")
button.press(ctx)
T.eq(G.selected(st.player), nil, "a press again puts it back")

-- the type hint and the class
local fx = providers.effectiveness[ID](1, st.enemy, ctx)
T.eq(fx, 1, "Ember on Chansey: the engine's own sum, 1x")
T.eq(providers.effectiveness[ID](1, nil, ctx), nil, "no target, no hint")
T.eq(providers.category[ID]("EMBER", ctx, 1), "SPECIAL", "Ember is special")
T.eq(providers.category[ID]("TACKLE", ctx, 2), "PHYSICAL", "Tackle is physical")

-- while the Gear has the move menu: the game's own button still shows and takes a tap
do
  local fake = { features = { uiMap = true }, isActive = function() return true end,
    uiMap = function() return { x = 10, y = 20, sx = 4, sy = 4 } end }
  U._state.view = function() return fake end
  local passed = 0
  local function nxt() passed = passed + 1 return false end
  local B = U.BUTTON
  local tap = { phase = "pressed", x = 10 + (B.x + 4) * 4, y = 20 + (B.y + 4) * 4 }
  hosting = true
  T.eq(U.gearHosted(), true, "the Gear has the move menu")
  T.eq(U.pointer(nxt, nil, tap), true, "the game's own button takes the tap")
  T.eq(passed, 0, "(the tap goes no further)")
  T.eq(G.selected(st.player), "z", "(and picks)")
  G.select(st, st.player, nil)
  hosting = false
  T.eq(U.gearHosted(), false, "the Gear has let it go")
  T.eq(U.pointer(nxt, nil, tap), true, "the game's own button takes the tap as before")
  T.eq(G.selected(st.player), "z", "(and picks)")
  G.select(st, st.player, nil)
  U._state.view = function() return nil end
end

-- ------- the battle's bar hidden by a Gear with no battle API: the button on the screen's bottom edge
do
  local hidden = false
  local fakeUi = { bottomUIVisible = function() return not hidden end }
  local seen = U.watchBar(fakeUi)
  T.check(seen and seen.shown == true, "the bar watch starts with the bar shown")
  T.eq(U.watchBar(fakeUi), seen, "one watch however often it installs")
  local saved = U._state.barSeen
  U._state.barSeen = seen
  local normal = U.buttonY()
  hidden = true
  fakeUi.bottomUIVisible()
  T.eq(seen.shown, false, "the battle's draw asking sees the bar hidden")
  T.eq(U.buttonY(), U.BUTTON.y + 160 - U.BAR_TOP, "the button stands on the game screen's bottom edge")
  fakeUi.bottomUIVisible({ other = true })
  T.eq(seen.shown, false, "(a question about another battler's state leaves it)")
  hidden = false
  fakeUi.bottomUIVisible()
  T.eq(U.buttonY(), normal, "the bar back: the button over it again")
  U._state.barSeen = saved
end

-- ------- The Gear's move screen: themed while a change is picked
local screen = screens[ID]
T.eq(screen.active(ctx), nil, "no move screen while nothing is picked")
button.press(ctx)
T.eq(screen.active(ctx), "z", "Z-Power picked: the Z theme")
button.press(ctx)
T.eq(screen.active(ctx), nil, "put back: the Gear's own screen")
G.testKeys({ Z_RING = true, TERA_ORB = true })
if G.can(st, st.player, "tera") then
  G.select(st, st.player, "tera")
  local key = screen.active(ctx)
  T.check(type(key) == "string" and key:match("^tera:%u+$") ~= nil, "Terastallize picked: its type's theme (" .. tostring(key) .. ")")
  G.select(st, st.player, nil)
end
G.testKeys({ Z_RING = true })
BUi._mode = "menu"
button.press(ctx)
T.eq(screen.active(ctx), nil, "outside the move menu: none")
BUi._mode = "moves"
G.select(st, st.player, nil)

do
  -- a stand-in of LOVE's graphics: counts what is drawn, keeps the stack depth and the scissor
  local calls, depth, scissor = {}, 0, false
  local function count(name) return function() calls[name] = (calls[name] or 0) + 1 end end
  local img = { getDimensions = function() return 1024, 1024 end, setFilter = function() end }
  local Gr = setmetatable({
    push = function() depth = depth + 1 end,
    pop = function() depth = depth - 1 end,
    setScissor = function(x) scissor = x ~= nil end,
    transformPoint = function(x, y) return x, y end,
    newQuad = function() return { setViewport = function() end } end,
  }, { __index = function(t, k) local f = count(k); rawset(t, k, f); return f end })
  local oldLove = rawget(_G, "love")
  _G.love = { graphics = Gr }
  local Ustate = U._state
  local oldPages, oldImage = Ustate.pages, Ustate.image
  Ustate.pages = setmetatable({}, { __index = function() return img end })
  Ustate.image = function() return img end

  -- a stand-in of the Gear's skin (the calls the screen makes of it)
  local clock = 0
  local Hs = { colors = { bg = { 0.8, 0.9, 0.85, 1 } }, v4 = { rampOf = function(c) return { M = c, L = c, D = c, Hi = c } end } }
  local presses, ends, ambient = 0, 0, 0
  function Hs:clock() clock = clock + 0.04 return clock end
  function Hs:wantAmbient() ambient = ambient + 1 end
  function Hs:beginPress() presses = presses + 1 return false end
  function Hs:endPress() ends = ends + 1 end
  function Hs:isPressed() return false end
  function Hs:v4Button() return 0 end
  local typeTone = { 0.9, 0.4, 0.2, 1 }
  function Hs:typeColor() return typeTone end
  local mv = { available = true, name = "EMBER", type = "FIRE" }
  local off = { available = true, name = "-", disabled = true }
  local view = { moves = { mv, mv, off, { available = false } }, actionButton = { label = "MEGA", armed = true } }
  local pieces = {}
  local rects = { { x = 6, y = 33, w = 112, h = 80 }, { x = 122, y = 33, w = 112, h = 80 },
    { x = 6, y = 118, w = 112, h = 80 }, { x = 122, y = 118, w = 112, h = 80 } }
  local sc = { H = Hs, mon = view, cards = rects, actionRect = { x = 94, y = 5, w = 42, h = 21 } }
  function sc:drawStatus() pieces.status = (pieces.status or 0) + 1 end
  function sc:drawCard(slot) pieces[slot] = (pieces[slot] or 0) + 1 end
  function sc:drawActionButton() pieces.button = (pieces.button or 0) + 1 end
  local okAll, why, n = true, nil, 0
  for _, key in ipairs({ "mega", "ultra", "z", "tera:FIRE", "tera:STELLAR", "dynamax" }) do
    for _, skin in ipairs({ "pokegear", "cgear" }) do
      for _, dark in ipairs({ false, true }) do
        for _, full in ipairs({ false, true }) do
          Hs.skinName, Hs.dark, sc.full, sc.key = skin, dark, full, key
          for k in pairs(pieces) do pieces[k] = nil end
          local ok, err = pcall(screen.draw, sc)
          n = n + 1
          if not ok then okAll, why = false, key .. "/" .. skin .. ": " .. tostring(err) end
          -- (an empty slot is the Gear's to leave out, as its own screen does)
          if pieces.status ~= 1 or pieces[1] ~= 1 or pieces[2] ~= 1 or pieces[3] ~= 1 or pieces[4] ~= nil then
            okAll, why = false, key .. ": the Gear's pieces were not each drawn once"
          end
          if depth ~= 0 or scissor then okAll, why = false, key .. ": the stack or the scissor was left" end
        end
      end
    end
  end
  T.check(okAll, "every theme draws in both skins, Light and Dark, GEAR and FULL GEAR (" .. n .. " draws) " .. tostring(why or ""))
  T.eq(presses, ends, "every press it began is ended")
  T.check(ambient >= n, "it asks the Gear to keep repainting while it animates")
  T.check((calls.polygon or 0) > 0 and (calls.draw or 0) > 0, "it draws shapes and the gimmicks' pictures")
  -- (no garbage worth the name: the Gear may repaint 24 times a second while it moves)
  -- (measured with the JIT off: a trace being compiled is memory too, but not garbage a draw makes)
  local worst, worstKey = 0, nil
  if jit then jit.off() end
  for _, key in ipairs({ "mega", "ultra", "z", "tera:WATER", "dynamax" }) do
    sc.key = key
    for _ = 1, 20 do screen.draw(sc) end
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 100 do screen.draw(sc) end
    local kb = collectgarbage("count") - before
    collectgarbage("restart")
    if kb > worst then worst, worstKey = kb, key end
  end
  if jit then jit.on() end
  T.check(worst < 4, ("100 draws make at most %.1f KB of garbage (%s)"):format(worst, tostring(worstKey)))

  Ustate.pages, Ustate.image = oldPages, oldImage
  _G.love = oldLove
end

-- ------- the same, asked by a mod that draws the HP boxes itself (exports.battleHud)
do
  local hud = exports.battleHud
  T.check(hud ~= nil and hud.api == 1, "exports.battleHud is there")
  local b = { id = 0, side = "player", type1 = 10, type2 = 10, stages = { attack = 2, defense = -1 }, mon = {} }
  local ty = hud.types(b)
  T.check(ty and #ty == 1 and ty[1] == 10, "a battler's one type, once")
  local c = hud.chips(b)
  T.check(c and #c == 2 and c[1].text == "ATK 2x" and c[1].up == true and c[2].up == false, "its stat changes")
  T.eq(hud.mark(b), nil, "no gimmick, no mark")
  T.check(not hud.zPower(b), "no Z-Power")
  G._state.zShown = { [0] = true }
  T.check(hud.zPower(b) == true, "its Z-Power shown")
  Battle._phase, G._state.was = "command", Battle._phase
  T.check(not hud.zPower(b), "gone at the next choice of commands")
  Battle._phase, G._state.was = G._state.was, nil
  T.check(hud.types(nil) == nil and hud.chips(nil) == nil, "nothing for nobody")
end

BUi._st, BUi._mode = oldSt, oldMode
Battle._st, Battle._adapter = nil, nil
G.testKeys(nil)
T.finish("national_dex_gen3 Kanto Gear battle view (" .. GAME .. ")")
