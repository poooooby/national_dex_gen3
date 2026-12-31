-- Standalone: luajit mods/national_dex_gen3/tests/gimmicks_core_test.lua (from the gen1recomp root;
-- no cart needed).
--
-- src/gimmicks/core.lua, the rules Gen 3 and Gen 1/2 share: who can Mega Evolve, Primal Revert,
-- Ultra Burst or use a Z-Move, the Z-Move's power, the Tera Type and Tera STAB, once a battle.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local ROOT = (arg[0]:gsub("\\", "/"):match("^(.*)/tests/") or ".")
local Core = dofile(ROOT .. "/src/gimmicks/core.lua")
local data = dofile(ROOT .. "/data/gimmicks.lua")

-- a Pokemon here: { id, base, held, knows = { national = true }, gender }
local host = {
  formId = function(m) return m.id end,
  baseId = function(id)
    return ({ FLOETTE_ETERNAL = "FLOETTE", ZYGARDE_COMPLETE = "ZYGARDE", NECROZMA_DUSK = "NECROZMA",
              RAICHU_ALOLA = "RAICHU", SLOWBRO_GALAR = "SLOWBRO", TATSUGIRI_DROOPY = "TATSUGIRI",
              OGERPON_WELLSPRING_MASK = "OGERPON" })[id] or id
  end,
  heldId = function(m) return m.held end,
  knows = function(m, n) return m.knows and m.knows[n] or false end,
  gender = function(m) return m.gender end,
  moveNational = function(move) return move end,     -- this host's moves are National numbers
}
local c = Core.new(data, host)

-- ------- Mega Evolution
local function megaOf(m) local r = c:mega(m); return r and r.form end
T.eq(megaOf({ id = "VENUSAUR", held = "VENUSAURITE" }), "VENUSAUR_MEGA", "Venusaur + Venusaurite")
T.eq(megaOf({ id = "VENUSAUR" }), nil, "no stone, no Mega")
T.eq(megaOf({ id = "VENUSAUR", held = "BLASTOISINITE" }), nil, "another's stone does nothing")
T.eq(megaOf({ id = "CHARIZARD", held = "CHARIZARDITE_Y" }), "CHARIZARD_MEGA_Y", "the stone picks X or Y")
T.eq(megaOf({ id = "SLOWBRO_GALAR", held = "SLOWBRONITE" }), nil, "a regional form has no Mega")
T.eq(megaOf({ id = "RAYQUAZA", knows = { [620] = true } }), "RAYQUAZA_MEGA", "Rayquaza knowing Dragon Ascent")
T.eq(megaOf({ id = "RAYQUAZA" }), nil, "Rayquaza without it")
T.eq(megaOf({ id = "RAYQUAZA", knows = { [620] = true }, held = "DRAGONIUM_Z" }), nil, "nor holding a Z-Crystal")
T.eq(megaOf({ id = "MEOWSTIC", held = "MEOWSTICITE", gender = "F" }), "MEOWSTIC_FEMALE_MEGA", "Meowstic by gender (F)")
T.eq(megaOf({ id = "MEOWSTIC", held = "MEOWSTICITE", gender = "M" }), "MEOWSTIC_MALE_MEGA", "and (M)")
T.eq(megaOf({ id = "FLOETTE", held = "FLOETTITE" }), nil, "Floette needs its Eternal Flower")
T.eq(megaOf({ id = "FLOETTE_ETERNAL", held = "FLOETTITE" }), "FLOETTE_MEGA", "Eternal Floette")
T.eq(megaOf({ id = "ZYGARDE", held = "ZYGARDITE" }), nil, "Zygarde before Power Construct")
T.eq(megaOf({ id = "ZYGARDE_COMPLETE", held = "ZYGARDITE" }), "ZYGARDE_MEGA", "Complete Zygarde")
T.eq(megaOf({ id = "TATSUGIRI", held = "TATSUGIRINITE" }), "TATSUGIRI_CURLY_MEGA", "Curly Tatsugiri")
T.eq(megaOf({ id = "TATSUGIRI_DROOPY", held = "TATSUGIRINITE" }), "TATSUGIRI_DROOPY_MEGA", "Droopy Tatsugiri")
T.eq(megaOf({ id = "MAGEARNA", held = "MAGEARNITE" }), "MAGEARNA_MEGA", "Magearna")

-- ------- Primal Reversion, Ultra Burst
T.eq((c:primal({ id = "GROUDON", held = "RED_ORB" }) or {}).form, "GROUDON_PRIMAL", "Groudon + Red Orb")
T.eq(c:primal({ id = "GROUDON", held = "BLUE_ORB" }), nil, "Groudon + Blue Orb: nothing")
T.eq((c:primal({ id = "KYOGRE", held = "BLUE_ORB" }) or {}).form, "KYOGRE_PRIMAL", "Kyogre + Blue Orb")
T.eq((c:ultra({ id = "NECROZMA_DUSK", held = "ULTRANECROZIUM_Z" }) or {}).form, "NECROZMA_ULTRA", "Dusk Mane Ultra Bursts")
T.eq(c:ultra({ id = "NECROZMA", held = "ULTRANECROZIUM_Z" }), nil, "plain Necrozma does not")

-- ------- Z-Moves
local tbolt = { type = "ELECTRIC", category = "special", power = 90 }
local z = c:zMove({ id = "PIKACHU", held = "ELECTRIUM_Z" }, 85, tbolt)
T.eq(z and z.id, "GIGAVOLT_HAVOC", "Thunderbolt + Electrium Z -> Gigavolt Havoc")
T.eq(z and z.power, 175, "at 175")
T.eq(z and z.category, "special", "and special, as Thunderbolt")
T.eq(c:zMove({ id = "PIKACHU", held = "ELECTRIUM_Z" }, 33, { type = "NORMAL", category = "physical", power = 40 }), nil,
  "a Normal move with Electrium Z: no Z-Move")
local mega = c:zMove({ id = "VENUSAUR", held = "GRASSIUM_Z" }, 72, { type = "GRASS", category = "special", power = 40 })
T.eq(mega and mega.power, 120, "Mega Drain's own Z power (120, not the table's 100)")
local zr = c:zMove({ id = "RAICHU_ALOLA", held = "ALORAICHIUM_Z" }, 85, tbolt)
T.eq(zr and zr.id, "STOKED_SPARKSURFER", "Alolan Raichu's own Z-Move")
T.eq(zr and zr.signature, true, "a signature one")
T.eq(c:zMove({ id = "RAICHU", held = "ALORAICHIUM_Z" }, 85, tbolt), nil, "plain Raichu can't")
local zs = c:zMove({ id = "SCYTHER", held = "NORMALIUM_Z" }, 14, { type = "NORMAL", category = "status", power = 0 })
T.eq(zs and zs.category, "status", "Swords Dance + Normalium Z stays a status move")
T.eq(zs and zs.status and zs.status.effect, "clearnegativeboost", "with its Z-effect")
local growth = c:zMove({ id = "ODDISH", held = "NORMALIUM_Z" }, 74, { type = "NORMAL", category = "status", power = 0 })
T.eq(growth and growth.status.boost and growth.status.boost.spa, 1, "Z-Growth: +1 Sp. Atk")
T.eq(Core.zPower({}, 9999, 120), 190, "the table: 120 power -> 190")
T.eq(Core.zPower({}, 9999, 50), 100, "50 -> 100")

-- ------- Terastallization
T.eq(c:teraType({ id = "PIKACHU" }, { "ELECTRIC" }, 7), "ELECTRIC", "one type: that type")
T.eq(c:teraType({ id = "BULBASAUR" }, { "GRASS", "POISON" }, 0), "GRASS", "two types: picked by the number")
T.eq(c:teraType({ id = "BULBASAUR" }, { "GRASS", "POISON" }, 1), "POISON", "the other")
T.eq(c:teraType({ id = "BULBASAUR" }, { "GRASS", "POISON" }, 1, "FIRE"), "FIRE", "a shard's choice wins")
T.eq(c:teraType({ id = "OGERPON_WELLSPRING_MASK" }, { "GRASS", "WATER" }, 0), "WATER", "Ogerpon's mask decides")
T.eq(c:teraType({ id = "TERAPAGOS" }, { "NORMAL" }, 0), "STELLAR", "Terapagos is Stellar")
T.eq(c:teraForm({ id = "OGERPON_WELLSPRING_MASK" }), "OGERPON_WELLSPRING_MASK_TERA", "Ogerpon's Tera form")
T.eq(c:teraForm({ id = "PIKACHU" }), nil, "most have none")

local own = { "GRASS", "POISON" }
T.eq(Core.stab("GRASS", { types = own }), 1.5, "own type: 1.5")
T.eq(Core.stab("GRASS", { types = own, adaptability = true }), 2, "Adaptability: 2")
T.eq(Core.stab("GRASS", { types = own, tera = "GRASS" }), 2, "Tera Type also its own: 2")
T.eq(Core.stab("GRASS", { types = own, tera = "GRASS", adaptability = true }), 2.25, "with Adaptability 2.25")
T.eq(Core.stab("FIRE", { types = own, tera = "FIRE" }), 1.5, "a new Tera Type: 1.5")
T.eq(Core.stab("POISON", { types = own, tera = "FIRE" }), 1.5, "the other own type keeps 1.5")
T.eq(Core.stab("WATER", { types = own, tera = "FIRE" }), 1, "anything else: 1")
T.eq(Core.stab("GRASS", { types = own, tera = "STELLAR", stellarFresh = true }), 2, "Stellar, own type, first: 2")
T.eq(Core.stab("GRASS", { types = own, tera = "STELLAR" }), 1.5, "then 1.5")
T.eq(Core.stab("FIRE", { types = own, tera = "STELLAR", stellarFresh = true }), 4915 / 4096, "Stellar, other type, first: 1.2")
T.eq(Core.teraPower(40, "FIRE", "FIRE"), 60, "a 40-power Tera Type move hits at 60")
T.eq(Core.teraPower(40, "FIRE", "FIRE", { priority = 1 }), 40, "not a priority move")
T.eq(Core.teraPower(25, "FIRE", "FIRE", { multihit = true }), 25, "nor a multi-hit one")
T.eq(Core.teraPower(40, "FIRE", nil), 40, "nor without Terastallizing")
local tb = Core.teraBlast("FIRE", 120, 100)
T.eq(tb.type .. "/" .. tb.category, "FIRE/physical", "Tera Blast: the Tera Type, physical when Attack is higher")
T.eq(Core.teraBlast("STELLAR", 90, 100).power, 100, "Stellar Tera Blast: 100 power")
T.eq(Core.teraBlast(nil, 1, 2), nil, "not Terastallized: the move as it is")

-- ------- once a battle, one a turn
local uses = Core.newUses()
local yes = function() return true end
local ctx = { side = 0, player = true, hasKey = yes, option = yes, key = "p1", turn = 1 }
T.eq((Core.ready(uses, "mega", ctx)), true, "the player can Mega Evolve")
Core.use(uses, "mega", ctx)
T.eq(select(2, Core.ready(uses, "mega", { side = 0, player = true, hasKey = yes, option = yes, key = "p2", turn = 2 })), "used",
  "once a battle for the side")
T.eq(select(2, Core.ready(uses, "tera", ctx)), "turn", "and the same Pokemon can't Terastallize that turn")
T.eq((Core.ready(uses, "tera", { side = 0, player = true, hasKey = yes, option = yes, key = "p1", turn = 2 })), true,
  "but can the next")
-- with places (a double battle): each place its own set, each Pokemon its own too
do
  local u, one, two = Core.newUses(), {}, {}
  local function at(place, user, turn)
    return { side = 0, player = true, hasKey = yes, option = yes, key = user, turn = turn, place = place, user = user }
  end
  Core.use(u, "z", at(0, one, 1))
  T.eq(select(2, Core.ready(u, "z", at(0, one, 2))), "used", "a place's Z-Move: once")
  T.eq(select(2, Core.ready(u, "z", at(0, two, 2))), "used", "whoever stands there next")
  T.eq(select(2, Core.ready(u, "z", at(2, one, 2))), "used", "nor the same Pokemon in the other place")
  T.eq((Core.ready(u, "z", at(2, two, 1))), true, "the other place's own, the same turn too")
  T.eq((Core.ready(u, "z", { side = 1, trainers = true, key = "f", turn = 1 })), true, "the foe's side its own")
end
-- what may follow a change
do
  local want = { mega = "", tera = "", ultra = "z", primal = "z dynamax", ["nil"] = "mega ultra z tera dynamax" }
  for was, list in pairs(want) do
    local out = {}
    for _, k in ipairs({ "mega", "ultra", "z", "tera", "dynamax" }) do
      if Core.after(was ~= "nil" and was or nil, k) then out[#out + 1] = k end
    end
    T.eq(table.concat(out, " "), list, "after " .. was)
  end
end
T.eq(select(2, Core.ready(uses, "z", { side = 1, player = false })), "player", "the foe can't (player only)")
T.eq((Core.ready(uses, "z", { side = 1, trainers = true, key = "f1", turn = 1 })), true, "unless the API lets a trainer")
T.eq(select(2, Core.ready(uses, "z", { side = 0, player = true, link = true })), "link", "never in a link battle")
T.eq(select(2, Core.ready(uses, "z", { side = 0, player = true, hasKey = function() return false end })), "key",
  "the player needs the Z-Ring")
T.eq(select(2, Core.ready(uses, "tera", { side = 0, player = true, option = function(k) return k ~= "terastal" end })), "off",
  "and the option on")

T.finish("national_dex_gen3 gimmick rules")
