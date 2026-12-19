-- Standalone: luajit mods/national_dex_gen3/tests/gear_test.lua [game] (from the gen1recomp root;
-- FireRed by default, needs that cart imported).
--
-- Kanto Gear (src/gear.lua): through a stand-in of the Gear's battleUi API (api 1), a battler's
-- types (a third type too) and its HP box's mark, its stat changes as chips, the Z-Moves on the move
-- cards while Z-Power is picked (a move with none refused), the type hint from the engine's own
-- damage sum, a move's class, and the move menu's button (its state and a press, as R); a second
-- install leaves one of each; while the Gear has the move menu, the game's own button lets a tap by.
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
local providers, buttons, hosting, unregistered = {}, {}, false, 0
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
  unregister = function(id)
    unregistered = unregistered + 1
    for _, list in pairs(providers) do list[id] = nil end
    buttons[id] = nil
    return true
  end,
  hosting = function() return hosting end,
}

local Gear = dofile("mods/national_dex_gen3/src/gear.lua")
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

-- while the Gear has the move menu: a tap on the game's own button goes by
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
  U.pointer(nxt, nil, tap)
  T.eq(passed, 1, "a tap where the game's button was goes on")
  T.eq(G.selected(st.player), nil, "(and picks nothing)")
  hosting = false
  T.eq(U.gearHosted(), false, "the Gear has let it go")
  T.eq(U.pointer(nxt, nil, tap), true, "the game's own button takes the tap again")
  T.eq(G.selected(st.player), "z", "(and picks)")
  G.select(st, st.player, nil)
  U._state.view = function() return nil end
end

BUi._st, BUi._mode = oldSt, oldMode
Battle._st, Battle._adapter = nil, nil
G.testKeys(nil)
T.finish("national_dex_gen3 Kanto Gear battle view (" .. GAME .. ")")
