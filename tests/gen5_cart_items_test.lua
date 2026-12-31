-- Standalone: luajit mods/national_dex_gen3/tests/gen5_cart_items_test.lua [black|white]
-- (from the gen1recomp root; needs that game imported under its own folder).
--
-- The cartridge's own held items on Black / White (src/gen5/cart_items.lua): every one is carried through a few turns
-- by both sides, and those the engine leaves without an effect do what they should.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local T = require("tests.modkit")
local H = dofile("mods/national_dex_gen3/tests/_gen5.lua")
local GAME = arg and arg[1] or "black"
H.boot(GAME)
local Rules = require("src.core.game5.battle.Rules")
local game = H.session(true)
local record = game.mods and game.mods.mods.national_dex_gen3
T.check(record and record.state == "loaded", "the mod loads (" .. tostring(record and (record.error or record.state)) .. ")")
local hub, data = Rules.__ndxMoves, game.battle.data
T.eq(hub.on.cart, true, "with the cartridge's own rules")

local TACKLE, SPLASH, EMBER, SURF, THUNDERBOLT, QUICK, HYPER_FANG = 33, 150, 52, 57, 85, 98, 158
local SNORLAX, LAPRAS, RATICATE, PIDGEOT, ALAKAZAM, GOLEM, GENGAR, CHANSEY = 143, 131, 20, 18, 65, 76, 94, 113
local NONE = 50 -- Run Away
local function mon(id, level, moves, more)
  local row = { id, level, moves, ability = NONE }
  for key, value in pairs(more or {}) do row[key] = value end
  return row
end
local function low(first, top) return top and first or 1 end
local function high(first, top) return top or first end
-- mine holds one item and theirs another; one turn
local function once(move, other, more)
  local b = H.duel(game, { mon(more.me or ALAKAZAM, more.level or 60, { move, SPLASH }, { item = more.mine, ability = more.ability }), mon(RATICATE, 50, { TACKLE }) },
    { mon(more.foe or SNORLAX, 60, { other, SPLASH }, { item = more.theirs }), mon(RATICATE, 50, { TACKLE }) }, { roll = more.roll, double = more.double })
  if more.set then more.set(b, b.hero, b.foe) end
  local hero, foe = b.hero, b.foe
  return b, H.turn(b, 1, 1), hero, foe
end
local function has(said, text, what) T.check(said:find(text, 1, true) ~= nil, what .. (said:find(text, 1, true) and "" or " -- " .. said)) end

-- ------- every one of them
if not (arg and arg[2] == "rules") then
  local broken, count = {}, 0
  for id = 1, 638 do
    local ok, item = pcall(data.item, data, id)
    if ok and item and (item.effect or 0) > 0 then
      count = count + 1
      local fine, err = pcall(function()
        local b = H.duel(game, { mon(ALAKAZAM, 60, { TACKLE, EMBER }, { item = id }), mon(RATICATE, 50, { TACKLE }) },
          { mon(SNORLAX, 60, { TACKLE, SURF }, { item = id }), mon(RATICATE, 50, { TACKLE }) })
        for turn = 1, 5 do
          if b.result then break end
          local said, ended = H.turn(b, 1 + turn % 2, 1 + turn % 2)
          if not ended then error("stuck: " .. said) end
        end
        H.over(b)
      end)
      if not fine then broken[#broken + 1] = id .. ": " .. tostring(err) end
    end
  end
  for i = 1, math.min(12, #broken) do print("   " .. broken[i]:sub(1, 400)) end
  T.eq(#broken, 0, count .. " held items can be carried by both sides")
  T.check(count > 180, "that is " .. count .. " of them")
end

local function hurt(part) return function(_, hero) hero.hp = math.floor(hero.maxHp * part) end end
do -- Berries for a pinch
  for id, i in pairs({ [201] = 2, [202] = 3, [203] = 4, [204] = 5, [205] = 6 }) do
    local b, said, hero = once(SPLASH, SPLASH, { mine = id, set = hurt(0.25) })
    T.eq((b.stages[hero][i] or 0) .. "/" .. (hero.item or 0), "1/0", game.text:get(54, id) .. " raises its stat")
  end
  local b, said, hero = once(SPLASH, SPLASH, { mine = 201, set = hurt(0.4) })
  T.eq(hero.item, 201, "not before a quarter of the HP is left")
  b, said, hero = once(SPLASH, SPLASH, { mine = 201, ability = 82, set = hurt(0.4) })
  T.eq(hero.item or 0, 0, "with Gluttony at half")
  b, said, hero = once(SPLASH, SPLASH, { mine = 206, set = hurt(0.2) })
  T.eq(b.stages[hero].focus, true, "Lansat Berry")
  b, said, hero = once(SPLASH, SPLASH, { mine = 159, set = hurt(0.4) })
  T.eq(hero.hp, math.floor(hero.maxHp * 0.4) + math.floor(hero.maxHp / 8), "Figy Berry heals an eighth")
  b, said, hero = once(SPLASH, SPLASH, { mine = 154, set = function(_, hero) hero.moves[2].pp = 0 end })
  T.eq(hero.moves[2].pp, 10, "Leppa Berry")
  b, said, hero = once(SPLASH, TACKLE, { mine = 210, me = SNORLAX, foe = ALAKAZAM, set = hurt(0.2) })
  has(said, "to move sooner", "Custap Berry")
  T.check(said:find("Snorlax used Splash", 1, true) < said:find("used Tackle", 1, true), "and it is first")
  local foe
  b, said, hero, foe = once(EMBER, SPLASH, { theirs = 184, foe = CHANSEY })
  T.eq(foe.item, 184, "an Occa Berry waits for a strong hit")
  local function dealt(item) local _, _, _, foe = once(EMBER, SPLASH, { theirs = item, foe = 1 }) return foe.maxHp - foe.hp, foe.item end
  local full, half, left = dealt(nil), dealt(184)
  T.check(half <= full / 2 + 2 and half > 0 and not left, "and halves that (" .. full .. " -> " .. half .. ")")
  b, said, hero, foe = once(TACKLE, SPLASH, { theirs = 211 })
  T.eq(hero.maxHp - hero.hp, math.floor(hero.maxHp / 8), "Jaboca Berry")
  b, said, hero, foe = once(EMBER, SPLASH, { theirs = 208, foe = 1 })
  T.eq(foe.item or 0, 0, "Enigma Berry after a strong hit")
end
do -- herbs
  local b, said, hero = once(SPLASH, 45, { mine = 214 })
  T.eq((b.stages[hero][2] or 0) .. "/" .. (hero.item or 0), "0/0", "White Herb")
  b, said, hero = once(SPLASH, 269, { mine = 219 })
  T.eq(tostring(b.stages[hero].taunt) .. "/" .. (hero.item or 0), "nil/0", "Mental Herb")
end
do -- after a hit
  local b, said, hero, foe = once(TACKLE, SPLASH, { theirs = 540 })
  T.eq(hero.maxHp - hero.hp, math.floor(hero.maxHp / 6), "Rocky Helmet")
  b, said, hero, foe = once(TACKLE, SPLASH, { theirs = 547 })
  T.eq(b.foe.id, RATICATE, "Eject Button")
  T.eq(foe.item or 0, 0, "is spent")
  b, said, hero, foe = once(TACKLE, SPLASH, { theirs = 542 })
  T.eq(b.hero.id, RATICATE, "Red Card")
  b, said, hero, foe = once(SURF, SPLASH, { theirs = 545 })
  T.eq((b.stages[foe][5] or 0) .. "/" .. (foe.item or 0), "1/0", "Absorb Bulb")
  b, said, hero, foe = once(THUNDERBOLT, SPLASH, { theirs = 546 })
  T.eq((b.stages[foe][2] or 0) .. "/" .. (foe.item or 0), "1/0", "Cell Battery")
  b, said, hero, foe = once(SURF, SPLASH, { mine = 253, set = hurt(0.5) })
  T.eq(hero.hp, math.floor(hero.maxHp * 0.5) + math.max(1, math.floor((foe.maxHp - foe.hp) / 8)), "Shell Bell")
  b, said, hero, foe = once(TACKLE, TACKLE, { mine = 221, roll = low })
  has(said, "flinched", "King's Rock")
  b, said, hero, foe = once(TACKLE, SPLASH, { theirs = 288 })
  T.eq((hero.item or 0) .. "/" .. (foe.item or 0), "288/0", "Sticky Barb changes hands")
  b, said, hero, foe = once(HYPER_FANG, SPLASH, { theirs = 230, level = 100, roll = low, set = function(_, _, foe) foe.hp = 10 end })
  T.eq(foe.hp, 1, "Focus Band")
  has(said, "hung on using its Focus Band", "and says so")
end
do -- how sure, how often
  local function sharp(item, me) local b, _, hero = once(SPLASH, SPLASH, { mine = item, me = me }) return hub.sharp(b, hero) end
  T.eq(sharp(232) .. sharp(326) .. sharp(256) .. sharp(256, CHANSEY) .. sharp(259, 83), "11022", "Scope Lens, Razor Claw, Lucky Punch, Stick")
  local b, said, hero, foe = once(SPLASH, SPLASH, { theirs = 213 })
  -- 100 of 100 with BrightPowder is 90
  local at
  H.roll = function(first, top) if not top then first, top = 1, first end if top == 100 then return at end return first end
  at = 91
  T.eq(Rules.accurate(b, hero, foe, data:move(TACKLE)), false, "BrightPowder: one of ten misses")
  at = 90
  T.eq(Rules.accurate(b, hero, foe, data:move(TACKLE)), true, "and no more")
  b, said, hero, foe = once(SPLASH, SPLASH, { mine = 265 })
  H.roll = function(first, top) if not top then first, top = 1, first end if top == 100 then return at end return first end
  local hypnosis = data:move(95).accuracy
  at = math.floor(hypnosis * 1.1)
  T.eq(Rules.accurate(b, hero, foe, data:move(95)), true, "Wide Lens: " .. hypnosis .. " is " .. at)
  at = at + 1
  T.eq(Rules.accurate(b, hero, foe, data:move(95)), false, "and no more")
end
do -- the weather and the screens
  local b = once(240, SPLASH, { mine = 285 })
  T.eq(b.weather .. b.weatherTurns, "rain7", "Damp Rock: eight turns")
  b = once(240, SPLASH, {})
  T.eq(b.weatherTurns, 4, "without it five")
  b = once(115, SPLASH, { mine = 269 })
  T.eq(b.sides[1].reflect, 7, "Light Clay")
  b = once(SPLASH, SPLASH, { foe = GOLEM })
  local plain, mine = Rules.stat(b, b.foe, 6), Rules.stat(b, b.hero, 6)
  b.weather = "sand"
  T.eq(Rules.stat(b, b.foe, 6), math.floor(plain * 1.5), "sandstorm: Sp. Def of a Rock type")
  T.eq(Rules.stat(b, b.hero, 6), mine, "and nobody else's")
end
do -- the end of a turn, the order
  local b, said, hero = once(SPLASH, SPLASH, { mine = 281, set = hurt(0.5) })
  T.eq(hero.hp, math.floor(hero.maxHp * 0.5) - math.floor(hero.maxHp / 8), "Black Sludge hurts")
  b, said, hero = once(SPLASH, SPLASH, { me = GENGAR, mine = 281, set = hurt(0.5) })
  T.eq(hero.hp, math.floor(hero.maxHp * 0.5) + math.floor(hero.maxHp / 16), "but not a Poison type")
  b, said = once(SPLASH, SPLASH, { mine = 279 })
  T.check(said:find("Snorlax used", 1, true) < said:find("Alakazam used", 1, true), "Lagging Tail goes last")
  local foe
  b, said, hero, foe = once(35, SPLASH, { mine = 544 })
  T.eq(foe.maxHp - foe.hp >= 2 * math.floor(foe.maxHp / 16), true, "Binding Band")
  b, said, hero, foe = once(35, SPLASH, { mine = 286 })
  T.eq(b.stages[foe].bind, 5, "Grip Claw holds for seven")
  b, said, hero, foe = once(202, SPLASH, { mine = 296, set = hurt(0.3) })
  local big = hero.hp
  b, said, hero, foe = once(202, SPLASH, { set = hurt(0.3) })
  T.eq(big > hero.hp, true, "Big Root")
  b = once(SPLASH, 335, { mine = 295 })
  T.eq(Rules.trapped(b, b.hero), false, "Shed Shell")
  b, said, hero, foe = once(TACKLE, SPLASH, { mine = 277 })
  local first = foe.maxHp - foe.hp
  local was = foe.hp
  H.turn(b, 1, 1)
  T.eq(was - foe.hp > first, true, "Metronome: more each time")
  b, said, hero, foe = once(94, SPLASH, { theirs = 543, foe = 197 })
  T.eq(foe.hp < foe.maxHp, true, "Ring Target: Psychic reaches a Dark type")
  b, said, hero, foe = once(89, SPLASH, { theirs = 278, foe = 18 })
  T.check(foe.hp < foe.maxHp and not said:find("effective", 1, true), "Iron Ball: Earthquake reaches a Flying type (" .. said .. ")")
  b, said, hero, foe = once(89, SPLASH, { theirs = 278, foe = 18, set = function(battle, _, other) battle.stages[other].ndxEmbargo = 5 end })
  T.eq(foe.hp, foe.maxHp, "not under an Embargo")
  b, said, hero, foe = once(89, SPLASH, { theirs = 278, foe = 94, set = function(_, _, other) other.ability = 26 end })
  T.check(said:find("super effective", 1, true), "Iron Ball: nor does Levitate help (" .. said .. ")")
end
T.finish("national_dex_gen3 " .. GAME .. " cartridge items")
