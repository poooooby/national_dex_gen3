-- Standalone: luajit mods/national_dex_gen3/tests/gen5_fairy_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The Fairy type on Black and White, whose engine has room for 17 types: who has it, what it does in the
-- battle's own damage, its name, icon and button, and that nothing of it is left once the session ends.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local Records, Rules = require("src.world.game5.Records"), require("src.core.game5.battle.Rules")
local Graphics, Lz = require("src.import.gen5.Graphics"), require("src.import.gen5.Lz")
local Controls = require("src.core.game5.battle.Controls")

local vanilla = H.cart()
local game = H.session(true)
local record = game.mods and game.mods.mods.national_dex_gen3
T.check(record and record.state == "loaded", "the mod loads (" .. tostring(record and (record.error or record.state)) .. ")")
T.eq(game.mods and #game.mods.errors or -1, 0, "with no errors (" .. tostring(game.mods and game.mods.errors[1]) .. ")")
local content, exports, data = game.mods.content, game.mods.exports.national_dex_gen3, game.battle.data
local types = dofile("mods/national_dex_gen3/data/types.lua")

-- ------- who and what
local function typesOf(id) return table.concat(content.pokemon:get(id).types, " ") end
T.eq(typesOf("CLEFABLE") .. ", " .. typesOf("GARDEVOIR") .. ", " .. typesOf("AZUMARILL"), "FAIRY, PSYCHIC FAIRY, WATER FAIRY",
  "the cartridge's own that became Fairy")
T.eq(typesOf("SYLVEON") .. ", " .. typesOf("GRIMMSNARL") .. ", " .. typesOf("NINETALES_ALOLA"), "FAIRY, DARK FAIRY, ICE FAIRY", "and the new ones")
do
  local wrong, count = nil, 0
  for dex, own in pairs(types.species) do
    if dex <= 649 then
      count = count + 1
      if typesOf(Records.name(game, "species", dex)) ~= table.concat(own, " ") then wrong = wrong or dex end
    end
  end
  T.eq(wrong, nil, count .. " of #1-649")
  for _, id in ipairs(types.moves) do if content.moves:get(id).type ~= "FAIRY" then wrong = wrong or id end end
  T.eq(wrong, nil, #types.moves .. " moves")
  for n = 1, 649 do
    if not types.species[n] and game.cart:member("a/0/1/6", n):sub(7, 8) ~= vanilla:member("a/0/1/6", n):sub(7, 8) then wrong = wrong or n end
  end
  T.eq(wrong, nil, "and nobody else")
end
local charm = Records.number(game, "move", "CHARM")
T.eq(data:move(charm).typeName, "Fairy", "Charm's type has its name")

-- ------- matchups, through the battle's own function
local p = H.player(game)
local function slotOf(id) return exports.slotOf(id) or Records.number(game, "species", id) end
local function mon(id) return data:mon(slotOf(id), 50, 20) end
local function against(kind, id)
  local target, user = mon(id), mon("SNIVY")
  local b = setmetatable({ data = data, stages = { [target] = {}, [user] = {} } }, { __index = game.battle })
  return Rules.multiplier(b, { kind = kind }, target, user)
end
local number = {}
for n, name in pairs(Records.types) do number[name] = n end
T.eq(number.FAIRY, 17, "the type has the number after Dark")
T.eq(against(17, "HAXORUS") .. " " .. against(17, "HYDREIGON") .. " " .. against(17, "PIGNITE"), "2 4 1", "Fairy on Dragon, Dark Dragon and Fire Fighting")
T.eq(against(17, "KLINK") .. " " .. against(17, "SNIVY"), "0.5 1", "on Steel and Grass")
T.eq(against(number.DRAGON, "CLEFABLE"), 0, "Dragon does nothing to Clefable")
T.eq(against(number.POISON, "CLEFABLE") .. " " .. against(number.STEEL, "CLEFABLE") .. " " .. against(number.DARK, "CLEFABLE"), "2 2 0.5", "Poison, Steel and Dark do")
T.eq(against(number.GHOST, "KLINK") .. " " .. against(number.DARK, "KLINK"), "1 1", "Steel no longer resists Ghost and Dark")
do
  local wrong, INDEX = nil, { "NORMAL", "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL", "FIRE", "WATER",
    "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK", "FAIRY" }
  for _, name in ipairs(INDEX) do
    local out = content.type_chart:get("FAIRY>" .. name)
    local back = content.type_chart:get(name .. ">FAIRY")
    if (out and out.multiplier or 10) ~= (types.offense[name] or 10) then wrong = wrong or "FAIRY>" .. name end
    if name ~= "FAIRY" and (back and back.multiplier or 10) ~= (types.defense[name] or 10) then wrong = wrong or name .. ">FAIRY" end
  end
  T.eq(wrong, nil, "all of today's matchups")
end

-- ------- the icon and the button
do
  local tiles = Graphics.ncgr(Lz.decode(game.cart:member("a/0/8/3", 51)))
  local colours = Graphics.nclr(Lz.decode(game.cart:member("a/0/8/3", 33))).colors
  local own = Graphics.nclr(Lz.decode(vanilla:member("a/0/8/3", 33))).colors
  T.eq(tiles.tileCount .. " " .. tiles.bpp, "8 8", "an icon of 32 x 16")
  T.eq(tiles:getPixel(4, 0, 0) .. " " .. tiles:getPixel(0, 5, 4), "41 47", "framed, with white letters")
  local changed = {}
  for i = 1, #own do if own[i].r ~= colours[i].r or own[i].g ~= colours[i].g or own[i].b ~= colours[i].b then changed[#changed + 1] = i - 1 end end
  T.eq(table.concat(changed, " "), "40 41", "two empty colours of the palette are used, no other changes")
  T.eq(own[41].r .. own[41].g .. own[41].b .. " " .. own[42].r .. own[42].g .. own[42].b, "2550255 2550255", "both were empty")
  local psychic = Graphics.nclr(Lz.decode(game.cart:member("a/0/1/1", 199))).colors
  local fairy = Graphics.nclr(Lz.decode(game.cart:member("a/0/1/1", 0x1000))).colors
  local differs = 0
  for i = 1, #psychic do if psychic[i].b ~= fairy[i].b then differs = differs + 1 end end
  T.eq(#fairy, #psychic, "a button palette")
  T.check(differs > 3, differs .. " of its colours are Fairy's own")
end
do
  -- the one drawn for an empty place is never ours, nor kept as ours
  require("src.core.game4.UiArt").screen = function(cart) return { cart:member("a/0/1/1", 193) } end
  local fake = setmetatable({ cart = game.cart, panels = {} }, { __index = Controls })
  local ok, one = pcall(function() return fake:movePanel(17) end)
  local plain = ok and fake:movePanel(nil)
  T.check(ok and one and plain and one ~= plain, "Fairy's button and the plain one are two (" .. tostring(ok or one) .. ")")
  T.eq(ok and fake:movePanel(17), one, "each made once")
  T.check(ok and one[1] ~= plain[1] and plain[1] == vanilla:member("a/0/1/1", 193), "each in its own colours")
  T.eq(game.cart.edits["a/0/1/1"][193], nil, "the plain button's palette is the cartridge's")
end

-- ------- the Pokedex search
local list
do
  local Search = require("src.core.game5.menu.DexSearch")
  local g, sylveon = game, exports.slotOf("SYLVEON")
  local function wait(n) for _ = 1, n do g.time = g.time + 1 / 60; Search.update(g) end end
  g.time, g.national, g.regional = g.time or 0, true, { 35, 143, 282, sylveon }
  g.audio = g.audio or { effect = function() end }
  g.player = H.player(g)
  g.player.dexUpgrade, g.player.seen, g.player.caught = true, {}, {}
  for _, id in ipairs(g.regional) do g.player.seen[tostring(id)], g.player.caught[tostring(id)] = 1, true end
  Search.open(g)
  Search.enter(g)
  g.dex.row = 3
  Search.press(g, "a")
  wait(20)
  list = g.dex.list
  T.eq(list.kind.field .. " " .. list.kind.count, "type1 18", "eighteen types to look for")
  T.eq(g.text:get(277, 31) .. " " .. g.text:get(277, list.kind.first + 17), "Dark Fairy", "Fairy after Dark")
  for _ = 1, 17 do Search.press(g, "down"); wait(30) end
  T.eq(list.cursor .. " " .. list.top, "18 12", "the list goes down to it")
  Search.press(g, "a")
  T.eq(g.dex.filters.type1, 17, "and it can be picked")
  local found = {}
  for _, id in ipairs((Search.find(g))) do found[id] = true end
  T.check(found[35] and found[282] and found[sylveon] and not found[143], "it finds the Fairy types only")
end

H.close(game)
T.eq(list.kind.count .. " " .. tostring(list.kind.first), "17 nil", "the search has its own seventeen again")
T.eq(Records.types[17], nil, "a session that ends takes the type with it")
game = H.session(false)
T.eq(game.cart:member("a/0/1/6", 36):sub(7, 8), vanilla:member("a/0/1/6", 36):sub(7, 8), "Clefable is Normal without the mod")
T.finish("national_dex_gen3 Fairy " .. GAME)
