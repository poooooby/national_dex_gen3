-- What gen4_forms_test.lua and gen5_forms_test.lua share: the form-changing items on a DS game. `G` is the
-- game's side: game, T, mon(id, moves, level) -> a party member, moves(mon) -> move numbers, id(mon) -> its
-- species number, item(id), give(mon, item id | nil), forms (Kept.new's table), box(list) / unbox().
return function(G)
  local T, game, forms = G.T, G.game, G.forms
  local slotOf, content = G.slotOf, game.mods.content
  local function party(...) game.player.party = { ... } return ... end
  local function use(mon, id)
    for i, other in ipairs(game.player.party) do
      if other == mon then
        local result, texts = require("src.mods.DSMechanics").useItem(G.item(id), { target = mon, slot = i })
        return result, texts[1]
      end
    end
    error("not in the party", 2)
  end
  local function is(mon, id, what) T.eq(G.id(mon), slotOf(id), what) end
  local function has(mon, n)
    for _, id in ipairs(G.moves(mon)) do if id == n then return true end end
    return false
  end

  -- ------- the items
  local ITEMS = { REVEAL_GLASS = 971, ZYGARDE_CUBE = 972, PRISON_BOTTLE = 973, RED_NECTAR = 974, YELLOW_NECTAR = 975,
    PINK_NECTAR = 976, PURPLE_NECTAR = 977, DNA_SPLICERS = 979, N_SOLARIZER = 980, N_LUNARIZER = 981, REINS_OF_UNITY = 982,
    GROOMING_CLIPPERS = 983, COSTUME_TRUNK = 987, CAP_CASE = 988, RUSTED_SWORD = 1482, RUSTED_SHIELD = 1483 }
  local wrong
  for id, number in pairs(ITEMS) do
    local record = content.items:get(id)
    if not record or G.item(id) ~= number or record.price < 300 or #record.description < 10
      or record.description:find("POK") then wrong = wrong or id end
  end
  T.eq(wrong, nil, "each item with its number, price and words")
  for _, id in ipairs({ "ROTOM_CATALOG", "SPACE_METEORITE", "ABILITY_PATCH", "ASHS_CAP" }) do
    T.eq(content.items:get(id), nil, id .. " has nothing to do here")
  end

  -- ------- used from the Bag
  local a, b = party(G.mon("TORNADUS"), G.mon("ORICORIO"))
  local result, line = use(a, "REVEAL_GLASS")
  T.eq(result, "kept", "the Reveal Glass stays") is(a, "TORNADUS_THERIAN", "Tornadus in its Therian Forme")
  T.check(line:find("changed Forme!") ~= nil, "and it says so (" .. tostring(line) .. ")")
  T.check(G.dex(slotOf("TORNADUS_THERIAN")), "it is in the Pokédex")
  use(a, "REVEAL_GLASS") is(a, "TORNADUS", "and back")
  result, line = use(b, "REVEAL_GLASS")
  T.eq(result, false, "nothing for an Oricorio") T.eq(line, "It won't have any effect.", "as it says")
  T.eq(use(b, "PINK_NECTAR"), "consumed", "a nectar is used up") is(b, "ORICORIO_PAU", "Pa'u Style")
  use(b, "PURPLE_NECTAR") is(b, "ORICORIO_SENSU", "from one style to another")
  use(b, "RED_NECTAR") is(b, "ORICORIO", "Baile Style again")
  T.eq(use(b, "RED_NECTAR"), false, "which it already is")

  local z = party(G.mon("ZYGARDE"))
  z.hp = z.maxHp - 10
  local max = z.maxHp
  use(z, "ZYGARDE_CUBE") is(z, "ZYGARDE_10", "Zygarde 10%")
  T.check(z.maxHp < max and z.hp == z.maxHp - 10 or z.hp == z.maxHp, "its HP go with the highest value")
  use(z, "ZYGARDE_CUBE") T.eq(z.maxHp, max, "and come back")

  local f = party(G.mon("FURFROU"))
  local trims = {}
  for i = 1, 10 do use(f, "GROOMING_CLIPPERS") trims[i] = G.id(f) end
  T.eq(trims[1], slotOf("FURFROU_HEART"), "the first trim") T.eq(trims[9], slotOf("FURFROU_PHARAOH"), "the last")
  T.eq(trims[10], slotOf("FURFROU"), "and its natural coat")

  -- ------- moves that come with a form
  local pika = party(G.mon("PIKACHU", { 84, 98 }))
  use(pika, "COSTUME_TRUNK") use(pika, "COSTUME_TRUNK") is(pika, "PIKACHU_ROCK_STAR", "Pikachu Rock Star")
  T.check(has(pika, 309), "knows Meteor Mash")
  use(pika, "COSTUME_TRUNK") T.check(not has(pika, 309) and has(pika, 556), "Belle: Icicle Crash in its place")
  T.eq(use(pika, "CAP_CASE"), false, "no cap over a costume")

  -- ------- fusions
  local k, r, m = party(G.mon("KYUREM", { 184, 549, 33 }), G.mon("RESHIRAM"), G.mon("SNORLAX"))
  r.nickname = "Blaze"
  T.eq(use(k, "DNA_SPLICERS"), "kept", "the DNA Splicers stay") is(k, "KYUREM_WHITE", "White Kyurem")
  T.eq(#game.player.party, 2, "Reshiram left the party") T.eq(game.player.party[2], m, "only Reshiram")
  T.check(has(k, 558) and has(k, 554) and not has(k, 184), "Fusion Flare and Ice Burn")
  T.eq(forms.F.fused(k), r, "it is with Kyurem")
  use(k, "DNA_SPLICERS") is(k, "KYUREM", "split again") T.eq(game.player.party[3], r, "with Reshiram back")
  T.check(has(k, 184) and has(k, 549), "and its own moves")
  party(k, r)
  T.eq(use(k, "DNA_SPLICERS"), "kept", "Kyurem itself can battle")
  use(k, "DNA_SPLICERS") k.hp = 0
  result, line = use(k, "DNA_SPLICERS")
  T.eq(result, false, "one that can battle must stay") T.eq(#game.player.party, 2, "nobody left")
  k.hp = k.maxHp
  party(k)
  result, line = use(k, "DNA_SPLICERS")
  T.check(result == false and line:upper():find("RESHIRAM OR ZEKROM") ~= nil, "it says whom it needs (" .. tostring(line) .. ")")
  local n = party(G.mon("NECROZMA", { 1, 2, 3 }), G.mon("LUNALA"))
  use(n, "N_LUNARIZER") is(n, "NECROZMA_DAWN", "Dawn Wings") T.check(has(n, 714), "with Moongeist Beam")
  use(n, "N_LUNARIZER") T.check(not has(n, 714), "which goes again")

  -- ------- what they hold and know
  local s = party(G.mon("SILVALLY"), G.mon("SNORLAX"))
  for _, kind in ipairs({ "FIRE", "WATER", "FAIRY" }) do
    G.give(s, kind .. "_MEMORY") is(s, "SILVALLY_" .. kind, "Silvally with the " .. kind .. " Memory")
  end
  T.check(forms.locked(s, "fairy-memory"), "which nobody takes from it in a battle")
  G.give(s, nil) is(s, "SILVALLY", "without one")
  G.give(game.player.party[2], "FIRE_MEMORY") is(game.player.party[2], "SNORLAX", "nothing for a Snorlax")
  T.check(not forms.locked(game.player.party[2], "fire-memory"), "it can lose it")
  local wolf = party(G.mon("ZACIAN", { 442, 1 }))
  G.give(wolf, "RUSTED_SWORD") is(wolf, "ZACIAN_CROWNED", "Zacian with the Rusted Sword")
  T.check(has(wolf, 781) and not has(wolf, 442), "Behemoth Blade for Iron Head")
  G.give(wolf, nil) T.check(has(wolf, 442) and not has(wolf, 781), "and back")
  local d = party(G.mon("DIALGA"))
  G.give(d, "ADAMANT_CRYSTAL") is(d, "DIALGA_ORIGIN", "Dialga with the Adamant Crystal") G.give(d, nil) is(d, "DIALGA", "without")
  local o = party(G.mon("OGERPON"))
  G.give(o, "WELLSPRING_MASK") is(o, "OGERPON_WELLSPRING_MASK", "Ogerpon behind the Wellspring Mask")
  local kel = party(G.mon("KELDEO", { 548, 1 }))
  forms.tick() is(kel, "KELDEO_RESOLUTE", "Keldeo with Secret Sword")

  -- ------- days, the Boxes
  local h = party(G.mon("HOOPA"), G.mon("SNORLAX"), G.mon("FURFROU"))
  local now = { year = 2026, month = 12, day = 30, hour = 20 }
  forms.now = function() return now end
  use(h, "PRISON_BOTTLE") is(h, "HOOPA_UNBOUND", "Hoopa Unbound")
  now = { year = 2027, month = 1, day = 1, hour = 1 }
  forms.tick() is(h, "HOOPA_UNBOUND", "two days later")
  result, line = use(h, "PRISON_BOTTLE")
  T.check(result == false and line:find("1 day%.") ~= nil, "it says how long (" .. tostring(line) .. ")")
  now.day = 2
  forms.tick() is(h, "HOOPA", "Confined on the third")
  use(h, "PRISON_BOTTLE")
  G.box(1) is(h, "HOOPA", "and at once in a Box")
  forms.now = nil

  -- ------- nobody is lost
  local function fuse()
    k, r, m = party(G.mon("KYUREM", { 1 }), G.mon("ZEKROM"), G.mon("SNORLAX"))
    use(k, "DNA_SPLICERS") is(k, "KYUREM_BLACK", "Black Kyurem")
  end
  fuse()
  G.release(1)
  T.eq(#game.player.party, 2, "released, Kyurem leaves") T.eq(game.player.party[1], r, "Zekrom in its place")
  fuse()
  G.box(1) G.releaseBox()
  T.eq(G.boxed(), r, "from a Box too")
  G.empty()
  fuse()
  -- traded away, or lost by any other way
  table.remove(game.player.party, 1)
  forms.loaded(game.player)
  T.eq(#game.player.party, 2, "gone from the save") T.eq(game.player.party[2], r, "its partner is back once it is loaded")
  fuse()
  forms.loaded(game.player)
  T.eq(#game.player.party, 2, "one that is there keeps its own") T.eq(forms.F.fused(k), r, "with it")
  return { party = party, use = use, is = is, has = has }
end
