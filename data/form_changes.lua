-- Form changes that are not evolutions (src/forms/): a Pokemon that turns into another form of
-- itself and back. Hand-written; the same file for every game.
--
-- items  the Bag items this mod registers for them. `index` is the Gen 3 item number and
--        `gen2Index` Gold's (both are in saves: never change one); Red keys its items by id.
--        `icon` is the item's cell in assets/items/forms.png (tools/build_form_items.py).
--        The HELD items a rule names (Plates, Memories, the Griseous Orb...) are held items like
--        any other: data/held_items.lua.
-- rules  one per form:
--   base, form   the two species ids (data/species, data/species/forms.lua). A rule whose form
--                IS its base is the way back to the base for an item (the Red Nectar).
--   scope        where the form lives, which decides what it lasts through:
--                  "kept"    on the Pokemon itself: saved, kept through battles, fainting,
--                            switching and healing, until one of `revert` holds
--                  "battle"  for one battle, the bench included; never on the saved Pokemon
--                  "active"  while it stays in battle: gone when it switches out or faints
--   change       what turns the base into the form:
--                  item    used on it from the Bag (an `items` slug); `keep` = not used up
--                    toggle  used on the form, the same item turns it back
--                    any     works on any other form of the species too (Oricorio's Nectars)
--                    cycle   each use moves on to the next `cycle` form of the species, then
--                            back to the base (Rotom's appliances)
--                    fuse    the species that must be in the party: it is taken out of the party
--                            and kept with the Pokemon; the item on the form gives it back
--                    unless  what refuses the change: night, status = "FRZ"
--                  held    while it holds this item (a held item's slug, or a list of them);
--                          it turns back when the item is gone
--                  knows   while it knows this move (a National move number)
--                  enter   as it comes into a battle, always (Xerneas' Active Mode; scope battle)
--                  season  while it is this season ("summer", "autumn", "winter"; the base is
--                          spring): the month of the device's date, a season a month
--                  terrain the ground of the last battle it took part in ("sandy", "trash"; the
--                          base is "plant"). Gen 3 reads the battle's ground; Red to Crystal the
--                          map the battle starts on (a cave, a building, outdoors).
--                  ability the ability that changes it in a battle (the abilities' own code
--                          decides when: src/abilities_more.lua, src/gen12/mech/)
--   revert       what turns a kept form back:
--                  night   during the night (src/clock.lua: 20:00-04:00)
--                  status  while it has this status ("FRZ")
--                  pc      when it is put in a PC box
--                  daycare when it is left at the Day Care
--                  days    this many days after the change
--   learn        a move (National number) the form learns on changing, where a move slot is
--                free or the form it left gave one up; forgotten when it leaves the form
--   swap         { { base's move, form's move }, ... } exchanged on changing, and back
--   fallback     the move it learns if a change leaves it with none
--   hp           a battle form whose HP is the form's too (Zygarde Complete)
--   text         change / revert lines (%s = the Pokemon's name)
--   hint         how the form is reached, for the Pokedex FORMS page, where the rule's own
--                words would not say it (src/forms/core.lua Forms.hints); shortHint the same for
--                a narrow column. An item's `hint` is its short name there ("CATALOG").
--   label, note  what a rule's form is called in a list to choose from, and a line about it
--                (an item with `choose` shows such a list where the game can; else it steps on)
--   fx           how the change looks (src/forms/fx.lua): { kind, colour = { r, g, b } | "TYPE"
--                (the form's type), grow = 1 | -1 (the form is the bigger / smaller one), turns,
--                sparks }; the way back plays the same with `grow` turned round
local PLATES = { FIGHTING = "fist", FLYING = "sky", POISON = "toxic", GROUND = "earth", ROCK = "stone",
  BUG = "insect", GHOST = "spooky", STEEL = "iron", FIRE = "flame", WATER = "splash", GRASS = "meadow",
  ELECTRIC = "zap", PSYCHIC = "mind", ICE = "icicle", DRAGON = "draco", DARK = "dread", FAIRY = "pixie" }
local TYPES = { "FIGHTING", "FLYING", "POISON", "GROUND", "ROCK", "BUG", "GHOST", "STEEL", "FIRE",
  "WATER", "GRASS", "ELECTRIC", "PSYCHIC", "ICE", "DRAGON", "DARK", "FAIRY" }

local rules = {
  -- Shaymin: the Gracidea, by day and not while frozen; back to Land Forme at night, when
  -- frozen, in the PC and at the Day Care
  { base = "SHAYMIN", form = "SHAYMIN_SKY", scope = "kept", fx = { "bloom", colour = { 1.00, 0.74, 0.84 } },
    change = { item = "gracidea", keep = true, unless = { night = true, status = "FRZ" } },
    revert = { night = true, status = "FRZ", pc = true, daycare = true } },

  -- The Forces of Nature: the Reveal Glass, either way; nothing turns them back
  { base = "TORNADUS", form = "TORNADUS_THERIAN", scope = "kept", fx = { "spin", colour = { 0.80, 0.95, 1.00 } }, change = { item = "reveal-glass", keep = true, toggle = true } },
  { base = "THUNDURUS", form = "THUNDURUS_THERIAN", scope = "kept", fx = { "spin", colour = { 0.80, 0.95, 1.00 } }, change = { item = "reveal-glass", keep = true, toggle = true } },
  { base = "LANDORUS", form = "LANDORUS_THERIAN", scope = "kept", fx = { "spin", colour = { 0.80, 0.95, 1.00 } }, change = { item = "reveal-glass", keep = true, toggle = true } },
  { base = "ENAMORUS", form = "ENAMORUS_THERIAN", scope = "kept", fx = { "spin", colour = { 0.80, 0.95, 1.00 } }, change = { item = "reveal-glass", keep = true, toggle = true } },

  -- Zygarde: the Cube between 50% and 10%; Power Construct makes either Complete for a battle
  { base = "ZYGARDE", form = "ZYGARDE_10", scope = "kept", fx = { "glow", colour = { 0.40, 0.92, 0.45 }, grow = -1, sparks = "out" }, change = { item = "zygarde-cube", keep = true, toggle = true } },
  { base = "ZYGARDE", form = "ZYGARDE_COMPLETE", scope = "battle", fx = { "glow", colour = { 0.40, 0.92, 0.45 } }, change = { ability = "POWER_CONSTRUCT" }, hp = true },

  -- Hoopa: the Prison Bottle; Confined again three days later, or in the PC
  { base = "HOOPA", form = "HOOPA_UNBOUND", scope = "kept", fx = { "glow", colour = { 1.00, 0.36, 0.76 }, grow = 1 }, change = { item = "prison-bottle", keep = true },
    revert = { days = 3, pc = true } },

  -- Oricorio: a Nectar for each style, used up
  { base = "ORICORIO", form = "ORICORIO", scope = "kept", fx = { "spin", colour = { 1.00, 0.36, 0.30 }, turns = 2 }, change = { item = "red-nectar", any = true },
    text = { change = "%s changed form!" } },
  { base = "ORICORIO", form = "ORICORIO_POM_POM", scope = "kept", fx = { "spin", colour = { 1.00, 0.88, 0.30 }, turns = 2 }, change = { item = "yellow-nectar", any = true },
    text = { change = "%s changed form!" } },
  { base = "ORICORIO", form = "ORICORIO_PAU", scope = "kept", fx = { "spin", colour = { 1.00, 0.62, 0.82 }, turns = 2 }, change = { item = "pink-nectar", any = true },
    text = { change = "%s changed form!" } },
  { base = "ORICORIO", form = "ORICORIO_SENSU", scope = "kept", fx = { "spin", colour = { 0.66, 0.46, 0.90 }, turns = 2 }, change = { item = "purple-nectar", any = true },
    text = { change = "%s changed form!" } },

  -- Rotom: the Catalog steps through the appliances and back to the light bulb. Each has its
  -- move, given up on leaving it; Thunder Shock if that leaves it with none.
  { base = "ROTOM", form = "ROTOM_HEAT", scope = "kept", page = { tagline = "Microwave oven", features = { "Fire-type power", "Learns Overheat", "Dinner hot in seconds" }, tint = { 0.97, 0.50, 0.24 } }, label = "Heat Rotom", note = "Electric / Fire. Learns Overheat.", fx = { "zap", colour = { 1.00, 0.62, 0.22 } }, change = { item = "rotom-catalog", keep = true, cycle = true },
    learn = 315, fallback = 84, text = { change = "%s entered the microwave oven!", revert = "%s left the appliance!" } },
  { base = "ROTOM", form = "ROTOM_WASH", scope = "kept", page = { tagline = "Washing machine", features = { "Water-type power", "Learns Hydro Pump", "Whiter whites, every cycle" }, tint = { 0.36, 0.62, 0.95 } }, label = "Wash Rotom", note = "Electric / Water. Learns Hydro Pump.", fx = { "zap", colour = { 1.00, 0.62, 0.22 } }, change = { item = "rotom-catalog", keep = true, cycle = true },
    learn = 56, fallback = 84, text = { change = "%s entered the washing machine!", revert = "%s left the appliance!" } },
  { base = "ROTOM", form = "ROTOM_FROST", scope = "kept", page = { tagline = "Refrigerator", features = { "Ice-type power", "Learns Blizzard", "Keeps Berries crisp for weeks" }, tint = { 0.72, 0.62, 0.95 } }, label = "Frost Rotom", note = "Electric / Ice. Learns Blizzard.", fx = { "zap", colour = { 1.00, 0.62, 0.22 } }, change = { item = "rotom-catalog", keep = true, cycle = true },
    learn = 59, fallback = 84, text = { change = "%s entered the refrigerator!", revert = "%s left the appliance!" } },
  { base = "ROTOM", form = "ROTOM_FAN", scope = "kept", page = { tagline = "Electric fan", features = { "Flying-type power", "Learns Air Slash", "Three breezy speeds" }, tint = { 0.99, 0.84, 0.30 } }, label = "Fan Rotom", note = "Electric / Flying. Learns Air Slash.", fx = { "zap", colour = { 1.00, 0.62, 0.22 } }, change = { item = "rotom-catalog", keep = true, cycle = true },
    learn = 403, fallback = 84, text = { change = "%s entered the electric fan!", revert = "%s left the appliance!" } },
  { base = "ROTOM", form = "ROTOM_MOW", scope = "kept", page = { tagline = "Lawn mower", features = { "Grass-type power", "Learns Leaf Storm", "A tidy lawn in no time" }, tint = { 0.45, 0.80, 0.36 } }, label = "Mow Rotom", note = "Electric / Grass. Learns Leaf Storm.", fx = { "zap", colour = { 1.00, 0.62, 0.22 } }, change = { item = "rotom-catalog", keep = true, cycle = true },
    learn = 437, fallback = 84, text = { change = "%s entered the lawn mower!", revert = "%s left the appliance!" } },

  -- The creation trio: Origin Forme while holding its item
  { base = "GIRATINA", form = "GIRATINA_ORIGIN", scope = "kept", fx = { "sink", colour = { 0.20, 0.10, 0.32 } }, change = { held = { "griseous-orb", "griseous-core" } } },
  { base = "DIALGA", form = "DIALGA_ORIGIN", scope = "kept", fx = { "glow", colour = { 0.45, 0.66, 1.00 }, grow = 1 }, change = { held = "adamant-crystal" } },
  { base = "PALKIA", form = "PALKIA_ORIGIN", scope = "kept", fx = { "glow", colour = { 1.00, 0.62, 0.88 }, grow = 1 }, change = { held = "lustrous-globe" } },

  -- Ogerpon: the mask it holds
  { base = "OGERPON", form = "OGERPON_WELLSPRING_MASK", scope = "kept", fx = { "pulse", colour = { 0.36, 0.60, 1.00 } }, change = { held = "wellspring-mask" } },
  { base = "OGERPON", form = "OGERPON_HEARTHFLAME_MASK", scope = "kept", fx = { "pulse", colour = { 1.00, 0.52, 0.20 } }, change = { held = "hearthflame-mask" } },
  { base = "OGERPON", form = "OGERPON_CORNERSTONE_MASK", scope = "kept", fx = { "pulse", colour = { 0.74, 0.70, 0.62 } }, change = { held = "cornerstone-mask" } },

  -- Genesect: the Drive it holds
  { base = "GENESECT", form = "GENESECT_SHOCK", scope = "kept", fx = { "pulse", colour = { 1.00, 0.86, 0.22 } }, change = { held = "shock-drive" } },
  { base = "GENESECT", form = "GENESECT_BURN", scope = "kept", fx = { "pulse", colour = { 1.00, 0.52, 0.20 } }, change = { held = "burn-drive" } },
  { base = "GENESECT", form = "GENESECT_CHILL", scope = "kept", fx = { "pulse", colour = { 0.62, 0.90, 0.92 } }, change = { held = "chill-drive" } },
  { base = "GENESECT", form = "GENESECT_DOUSE", scope = "kept", fx = { "pulse", colour = { 0.36, 0.60, 1.00 } }, change = { held = "douse-drive" } },

  -- Keldeo: Resolute while it knows Secret Sword
  { base = "KELDEO", form = "KELDEO_RESOLUTE", scope = "kept", fx = { "glow", colour = { 0.45, 0.72, 1.00 } }, change = { knows = 548 }, hint = "KNOWS SECRET SWORD", shortHint = "SECRET SWORD" },

  -- Fusions. The partner leaves the party and stays with the fused Pokemon until the item is
  -- used on it again.
  { base = "KYUREM", form = "KYUREM_WHITE", scope = "kept", fx = { "fuse", colour = { 1.00, 0.95, 0.86 } }, change = { item = "dna-splicers", keep = true, fuse = "RESHIRAM" },
    swap = { { 184, 558 }, { 549, 554 } }, text = { change = "%s fused with RESHIRAM!", revert = "%s split apart!" } },
  { base = "KYUREM", form = "KYUREM_BLACK", scope = "kept", fx = { "fuse", colour = { 0.40, 0.80, 1.00 } }, change = { item = "dna-splicers", keep = true, fuse = "ZEKROM" },
    swap = { { 184, 559 }, { 549, 553 } }, text = { change = "%s fused with ZEKROM!", revert = "%s split apart!" } },
  { base = "NECROZMA", form = "NECROZMA_DUSK", scope = "kept", fx = { "fuse", colour = { 1.00, 0.78, 0.32 } }, change = { item = "n-solarizer", keep = true, fuse = "SOLGALEO" },
    learn = 713, text = { change = "%s fused with SOLGALEO!", revert = "%s split apart!" } },
  { base = "NECROZMA", form = "NECROZMA_DAWN", scope = "kept", fx = { "fuse", colour = { 0.66, 0.66, 1.00 } }, change = { item = "n-lunarizer", keep = true, fuse = "LUNALA" },
    learn = 714, text = { change = "%s fused with LUNALA!", revert = "%s split apart!" } },
  { base = "CALYREX", form = "CALYREX_ICE", scope = "kept", fx = { "fuse", colour = { 0.74, 0.95, 1.00 } }, change = { item = "reins-of-unity", keep = true, fuse = "GLASTRIER" },
    learn = 824, text = { change = "%s fused with GLASTRIER!", revert = "%s split apart!" } },
  { base = "CALYREX", form = "CALYREX_SHADOW", scope = "kept", fx = { "fuse", colour = { 0.52, 0.32, 0.72 } }, change = { item = "reins-of-unity", keep = true, fuse = "SPECTRIER" },
    learn = 825, text = { change = "%s fused with SPECTRIER!", revert = "%s split apart!" } },

  -- Zacian and Zamazenta: Crowned for a battle while holding the Rusted Sword / Shield; their Iron
  -- Head is Behemoth Blade / Behemoth Bash for as long (the battler's moves only)
  { base = "ZACIAN", form = "ZACIAN_CROWNED", scope = "battle", fx = { "glow", colour = { 1.00, 0.86, 0.36 } }, change = { held = "rusted-sword" },
    swap = { { 442, 781 } }, text = { change = "%s became the Crowned Sword!" } },
  { base = "ZAMAZENTA", form = "ZAMAZENTA_CROWNED", scope = "battle", fx = { "glow", colour = { 1.00, 0.86, 0.36 } }, change = { held = "rusted-shield" },
    swap = { { 442, 782 } }, text = { change = "%s became the Crowned Shield!" } },
  -- Xerneas: in Active Mode whenever it battles (its Neutral Mode is the one outside)
  { base = "XERNEAS", form = "XERNEAS_ACTIVE", scope = "battle", fx = { "glow", colour = { 0.56, 0.78, 1.00 } }, change = { enter = true },
    text = { change = "%s entered Active Mode!" } },

  -- Forms an ability makes during a battle
  { base = "AEGISLASH", form = "AEGISLASH_BLADE", scope = "active", fx = { "swipe", colour = { 1.00, 0.90, 0.50 } }, change = { ability = "STANCE_CHANGE" } },
  { base = "WISHIWASHI", form = "WISHIWASHI_SCHOOL", scope = "active", fx = { "glow", colour = { 0.32, 0.56, 1.00 }, grow = 1 }, change = { ability = "SCHOOLING" } },
  -- (Minior's Core is one of seven colours, its own for life: the MINIOR look in
  -- data/form_looks.lua, read by Shields Down)
  { base = "MINIOR", form = "MINIOR_RED", scope = "active", fx = { "shatter", colour = { 0.80, 0.72, 0.60 } }, change = { ability = "SHIELDS_DOWN" } },
  { base = "MINIOR", form = "MINIOR_ORANGE", scope = "active", fx = { "shatter", colour = { 0.80, 0.72, 0.60 } }, change = { ability = "SHIELDS_DOWN" } },
  { base = "MINIOR", form = "MINIOR_YELLOW", scope = "active", fx = { "shatter", colour = { 0.80, 0.72, 0.60 } }, change = { ability = "SHIELDS_DOWN" } },
  { base = "MINIOR", form = "MINIOR_GREEN", scope = "active", fx = { "shatter", colour = { 0.80, 0.72, 0.60 } }, change = { ability = "SHIELDS_DOWN" } },
  { base = "MINIOR", form = "MINIOR_BLUE", scope = "active", fx = { "shatter", colour = { 0.80, 0.72, 0.60 } }, change = { ability = "SHIELDS_DOWN" } },
  { base = "MINIOR", form = "MINIOR_INDIGO", scope = "active", fx = { "shatter", colour = { 0.80, 0.72, 0.60 } }, change = { ability = "SHIELDS_DOWN" } },
  { base = "MINIOR", form = "MINIOR_VIOLET", scope = "active", fx = { "shatter", colour = { 0.80, 0.72, 0.60 } }, change = { ability = "SHIELDS_DOWN" } },
  { base = "DARMANITAN", form = "DARMANITAN_ZEN", scope = "active", fx = { "rage", colour = { 0.50, 0.66, 0.90 } }, change = { ability = "ZEN_MODE" } },
  { base = "DARMANITAN_GALAR_STANDARD", form = "DARMANITAN_GALAR_ZEN", scope = "active", fx = { "rage", colour = { 1.00, 0.50, 0.16 } }, change = { ability = "ZEN_MODE" } },
  { base = "MORPEKO", form = "MORPEKO_HANGRY", scope = "active", fx = { "rage", colour = { 0.44, 0.12, 0.54 } }, change = { ability = "HUNGER_SWITCH" } },
  { base = "CRAMORANT", form = "CRAMORANT_GULPING", scope = "active", fx = { "gulp" }, change = { ability = "GULP_MISSILE" } },
  { base = "CRAMORANT", form = "CRAMORANT_GORGING", scope = "active", fx = { "gulp" }, change = { ability = "GULP_MISSILE" } },
  { base = "CHERRIM", form = "CHERRIM_SUNSHINE", scope = "active", fx = { "bloom", colour = { 1.00, 0.70, 0.78 } }, change = { ability = "FLOWER_GIFT" } },
  { base = "MELOETTA", form = "MELOETTA_PIROUETTE", scope = "active", fx = { "spin", colour = { 1.00, 0.62, 0.30 }, turns = 2 }, change = { move = 547 } },
  -- Ash-Greninja: a Greninja with Battle Bond (Ash's Cap gives it) that knocks a foe out
  -- (the same size as Greninja: it glows and changes where it stands, with no swell or shrink)
  { base = "GRENINJA", form = "GRENINJA_ASH", scope = "battle", fx = { "glow", colour = { 0.30, 0.62, 1.00 } },
    change = { ability = "BATTLE_BOND" }, text = { change = "%s became Ash-Greninja!" } },
  { base = "PALAFIN", form = "PALAFIN_HERO", scope = "battle", fx = { "glow", colour = { 0.32, 0.62, 1.00 }, grow = 1 }, change = { ability = "ZERO_TO_HERO" } },
  { base = "EISCUE", form = "EISCUE_NOICE", scope = "battle", fx = { "shatter", colour = { 0.78, 0.95, 1.00 } }, change = { ability = "ICE_FACE" } },
  { base = "MIMIKYU", form = "MIMIKYU_BUSTED", scope = "battle", fx = { "snap" }, change = { ability = "DISGUISE" } },
  -- (crystals close round it, burst, and it stands in a rainbow shine: src/forms/fx.lua "tera")
  { base = "TERAPAGOS", form = "TERAPAGOS_TERASTAL", scope = "battle", fx = { "tera" }, change = { ability = "TERA_SHIFT" }, hp = true },
}

-- Burmy: its cloak is made of the ground it last battled on
rules[#rules + 1] = { base = "BURMY", form = "BURMY_SANDY", scope = "kept", fx = { "spin", colour = { 0.84, 0.72, 0.48 } },
  change = { terrain = "sandy" }, text = { change = "%s changed its cloak!", revert = "%s changed its cloak!" } }
rules[#rules + 1] = { base = "BURMY", form = "BURMY_TRASH", scope = "kept", fx = { "spin", colour = { 0.96, 0.62, 0.78 } },
  change = { terrain = "trash" }, text = { change = "%s changed its cloak!", revert = "%s changed its cloak!" } }

-- Deerling and Sawsbuck: the season
local SEASON_COLOUR = { SUMMER = { 0.42, 0.84, 0.36 }, AUTUMN = { 1.00, 0.56, 0.22 }, WINTER = { 0.78, 0.92, 1.00 } }
for _, base in ipairs({ "DEERLING", "SAWSBUCK" }) do
  for _, s in ipairs({ "SUMMER", "AUTUMN", "WINTER" }) do
    rules[#rules + 1] = { base = base, form = base .. "_" .. s, scope = "kept",
      fx = { "bloom", colour = SEASON_COLOUR[s] }, change = { season = s:lower() },
      text = { change = "%s changed with the season!", revert = "%s changed with the season!" } }
  end
end

-- Furfrou: the Grooming Clippers give the next trim; its fur grows back five days later, or in the PC
-- (then the magazine page's words for the look: its caption, its advertisement, its colour;
-- src/forms/scene.lua)
local TRIMS = { { "HEART", "Heart", "Sweet and playful.", "Pink puffs and a heart on the tail. For the romantic.", { 0.99, 0.80, 0.86 } }, { "STAR", "Star", "Born for the stage.", "Blue stars from ear to tail. Made for the spotlight.", { 0.80, 0.90, 0.99 } },
  { "DIAMOND", "Diamond", "Sharp and precious.", "Clean lines, bold orange. A cut above the rest.", { 0.99, 0.88, 0.76 } }, { "DEBUTANTE", "Debutante", "Ready for the ball.", "A wide sun hat and soft yellow. First ball of the season.", { 0.99, 0.95, 0.78 } },
  { "MATRON", "Matron", "Graceful and calm.", "Rose curls, set with care. Elegance that never hurries.", { 0.95, 0.82, 0.92 } }, { "DANDY", "Dandy", "Dapper and proper.", "Top hat, green cuffs. The best-dressed on the avenue.", { 0.84, 0.95, 0.82 } },
  { "LA_REINE", "La Reine", "Fit for a queen.", "Teal ringlets, worn high. The court is watching.", { 0.80, 0.95, 0.95 } }, { "KABUKI", "Kabuki", "Bold and dramatic.", "Red crests, strong lines. Every entrance an event.", { 0.99, 0.82, 0.80 } },
  { "PHARAOH", "Pharaoh", "Royal and ancient.", "Blue and white bands. A look three thousand years young.", { 0.82, 0.86, 0.99 } } }
for _, trim in ipairs(TRIMS) do
  rules[#rules + 1] = { base = "FURFROU", form = "FURFROU_" .. trim[1], scope = "kept", label = trim[2] .. " Trim", note = trim[3], page = { copy = trim[4], tint = trim[5] },
    fx = { "spin", colour = { 1.00, 0.96, 0.90 }, turns = 2 },
    change = { item = "grooming-clippers", keep = true, cycle = true }, revert = { days = 5, pc = true },
    text = { change = "%s got the " .. trim[2] .. " Trim!", revert = "%s's fur grew back!" } }
end

-- Deoxys: the Meteorite steps through its Formes and back to Normal (Omega Ruby / Alpha Sapphire's
-- way, on every game). Nothing turns it back on its own.
for _, f in ipairs({ { "ATTACK", "Attack", "Huge Attack and Sp. Atk, very frail." },
    { "DEFENSE", "Defense", "Huge Defense and Sp. Def." }, { "SPEED", "Speed", "The fastest of the four." } }) do
  rules[#rules + 1] = { base = "DEOXYS", form = "DEOXYS_" .. f[1], scope = "kept", label = f[2] .. " Forme", note = f[3],
    fx = { "pulse", colour = { 1.00, 0.46, 0.30 } }, change = { item = "space-meteorite", keep = true, cycle = true } }
end

-- Pikachu in costume: the Costume Trunk dresses it (Cosplay Pikachu, Omega Ruby / Alpha Sapphire)
-- and takes the costume off again. Each costume has its move, given up on leaving it; Thunder
-- Shock if that leaves it with none. A Pikachu in costume does not evolve.
local COSTUMES = {
  { "COSPLAY", "Cosplay Pikachu", "A frilly dress, ready for any stage." },
  { "ROCK_STAR", "Pikachu Rock Star", "Learns Meteor Mash.", 309 },
  { "BELLE", "Pikachu Belle", "Learns Icicle Crash.", 556 },
  { "POP_STAR", "Pikachu Pop Star", "Learns Draining Kiss.", 577 },
  { "PHD", "Pikachu, Ph.D.", "Learns Electric Terrain.", 604 },
  { "LIBRE", "Pikachu Libre", "Learns Flying Press.", 560 },
}
for _, c in ipairs(COSTUMES) do
  rules[#rules + 1] = { base = "PIKACHU", form = "PIKACHU_" .. c[1], scope = "kept", label = c[2], note = c[3],
    fx = { "spin", colour = { 1.00, 0.86, 0.40 }, turns = 2 }, change = { item = "costume-trunk", keep = true, cycle = true },
    learn = c[4], fallback = c[4] and 84 or nil,
    text = { change = "%s put on a costume!", revert = "%s took off its costume!" } }
end

-- Pikachu in a cap: the Cap Case puts one of Ash's caps on it, and takes it off again. A
-- Pikachu in a cap does not evolve.
for _, c in ipairs({ { "ORIGINAL", "Original Cap", "From the very start of the journey." },
    { "HOENN", "Hoenn Cap", "Worn across Hoenn." }, { "SINNOH", "Sinnoh Cap", "Worn across Sinnoh." },
    { "UNOVA", "Unova Cap", "Worn across Unova." }, { "KALOS", "Kalos Cap", "Worn across Kalos." },
    { "ALOLA", "Alola Cap", "Worn across Alola." }, { "PARTNER", "Partner Cap", "The cap of a promise." },
    { "WORLD", "World Cap", "For a trip around the world." } }) do
  rules[#rules + 1] = { base = "PIKACHU", form = "PIKACHU_" .. c[1] .. "_CAP", scope = "kept", label = c[2], note = c[3],
    fx = { "spin", colour = { 0.96, 0.30, 0.26 }, turns = 1 }, change = { item = "cap-case", keep = true, cycle = true },
    text = { change = "%s put on the " .. c[2] .. "!", revert = "%s took off its cap!" } }
end

-- Arceus's Plates and Silvally's Memories: the type of what it holds
for _, t in ipairs(TYPES) do
  rules[#rules + 1] = { base = "ARCEUS", form = "ARCEUS_" .. t, scope = "kept", fx = { "pulse", colour = "TYPE" },
    change = { held = PLATES[t] .. "-plate" } }
end
for _, t in ipairs(TYPES) do
  rules[#rules + 1] = { base = "SILVALLY", form = "SILVALLY_" .. t, scope = "kept", fx = { "pulse", colour = "TYPE" },
    change = { held = t:lower() .. "-memory" } }
end

return {
  items = {
    { slug = "gracidea", id = "GRACIDEA", name = "GRACIDEA", index = 970, gen2Index = 940, price = 3000,
      icon = 0, description = "A flower sometimes\nbundled in bouquets\nto show gratitude.",
      gen2Description = "A flower given to<NEXT>show gratitude." },
    { slug = "reveal-glass", id = "REVEAL_GLASS", name = "REVEAL GLASS", index = 971, gen2Index = 941, price = 5000,
      icon = 1, description = "A glass that shows\nthe truth. It turns a\nFORCE OF NATURE.",
      gen2Description = "Changes a FORCE<NEXT>OF NATURE's form." },
    { slug = "zygarde-cube", id = "ZYGARDE_CUBE", name = "ZYGARDE CUBE", index = 972, gen2Index = 942, price = 5000,
      icon = 2, description = "Holds ZYGARDE's\nCells. It changes\nZYGARDE's Forme.",
      gen2Description = "Changes ZYGARDE's<NEXT>Forme." },
    { slug = "prison-bottle", id = "PRISON_BOTTLE", name = "PRISONBOTTLE", index = 973, gen2Index = 943, price = 5000,
      icon = 3, description = "A bottle said to\nseal away HOOPA's\npower. Unbinds it.",
      gen2Description = "Unbinds HOOPA for<NEXT>three days." },
    { slug = "red-nectar", id = "RED_NECTAR", name = "RED NECTAR", index = 974, gen2Index = 944, price = 300,
      icon = 4, description = "A flower nectar.\nIt makes ORICORIO\nBaile Style.",
      gen2Description = "Makes ORICORIO<NEXT>Baile Style." },
    { slug = "yellow-nectar", id = "YELLOW_NECTAR", name = "YELLO NECTAR", index = 975, gen2Index = 945, price = 300,
      icon = 5, description = "A flower nectar.\nIt makes ORICORIO\nPom-Pom Style.",
      gen2Description = "Makes ORICORIO<NEXT>Pom-Pom Style." },
    { slug = "pink-nectar", id = "PINK_NECTAR", name = "PINK NECTAR", index = 976, gen2Index = 946, price = 300,
      icon = 6, description = "A flower nectar.\nIt makes ORICORIO\nPa'u Style.",
      gen2Description = "Makes ORICORIO<NEXT>Pa'u Style." },
    { slug = "purple-nectar", id = "PURPLE_NECTAR", name = "PURPL NECTAR", index = 977, gen2Index = 947, price = 300,
      icon = 7, description = "A flower nectar.\nIt makes ORICORIO\nSensu Style.",
      gen2Description = "Makes ORICORIO<NEXT>Sensu Style." },
    { slug = "rotom-catalog", id = "ROTOM_CATALOG", name = "ROTOMCATALOG", hint = "CATALOG", index = 978, gen2Index = 948, price = 5000,
      icon = 8, description = "A catalog of\nappliances. ROTOM\nenters the next.",
      choose = { title = "Which appliance?", prompt = "ROTOM looks through the catalog.", base = "Rotom",
        style = "catalog", heading = "ROTOM CATALOG", kicker = "5 NEW\nMODELS!", folio = 479,
        basePage = { tagline = "No appliance", features = { "Electric / Ghost, as it came", "Returns the appliance's move", "Free to roam the wiring" },
          tint = { 0.45, 0.85, 0.85 } },
        baseNote = "Electric / Ghost. No appliance." },
      gen2Description = "ROTOM enters the<NEXT>next appliance." },
    { slug = "dna-splicers", id = "DNA_SPLICERS", name = "DNA SPLICERS", index = 979, gen2Index = 949, price = 8000,
      icon = 9, description = "Fuses KYUREM with\nRESHIRAM or ZEKROM,\nand splits them.",
      gen2Description = "Fuses KYUREM, or<NEXT>splits it again." },
    { slug = "n-solarizer", id = "N_SOLARIZER", name = "N-SOLARIZER", index = 980, gen2Index = 950, price = 8000,
      icon = 10, description = "Fuses NECROZMA with\nSOLGALEO, and\nsplits them.",
      gen2Description = "Fuses NECROZMA and<NEXT>SOLGALEO." },
    { slug = "n-lunarizer", id = "N_LUNARIZER", name = "N-LUNARIZER", index = 981, gen2Index = 951, price = 8000,
      icon = 11, description = "Fuses NECROZMA with\nLUNALA, and\nsplits them.",
      gen2Description = "Fuses NECROZMA and<NEXT>LUNALA." },
    { slug = "reins-of-unity", id = "REINS_OF_UNITY", name = "UNITY REINS", index = 982, gen2Index = 952, price = 8000,
      icon = 12, description = "Joins CALYREX with\nits steed, and\nparts them.",
      gen2Description = "Joins CALYREX and<NEXT>its steed." },
    -- The Ability Patch: not a form item, but registered with them. Used on a Pokemon, it gives
    -- its species' hidden ability; used again, its own ability back (src/hidden_ability.lua on
    -- Gen 3, src/gen12/mech/abilities.lua on Red to Crystal). Used up.
    { slug = "ability-patch", id = "ABILITY_PATCH", name = "ABILITYPATCH", index = 984, gen2Index = 954, price = 10000,
      icon = 14, patch = true, description = "A patch that gives\na POKeMON its\nhidden ABILITY.",
      gen2Description = "Gives a hidden<NEXT>ABILITY." },
    -- Ash's Cap: this mod's own item. Battle Bond is no species' ability, hidden or not: only one
    -- special Greninja has it. The Cap makes it the hidden ability of the Greninja it is used
    -- on, for good (in place of Protean), and switches it on (`special`: the species and the
    -- ability's PokeAPI slug). The Ability Patch then flips between it and the Greninja's own.
    -- Used up; a second one on the same Greninja does nothing.
    { slug = "ashs-cap", id = "ASHS_CAP", name = "ASH'S CAP", index = 985, gen2Index = 955, price = 10000,
      icon = 15, special = { base = "GRENINJA", ability = "battle-bond" },
      description = "A trainer's cap.\nGRENINJA's hidden\nABILITY: BATTLE BOND.",
      gen2Description = "GRENINJA's hidden<NEXT>ABILITY: BATTLE BOND." },
    -- (not an item of the newer games: there a stylist trims Furfrou)
    { slug = "grooming-clippers", id = "GROOMING_CLIPPERS", name = "CLIPPERS", hint = "CLIPPERS", index = 983, gen2Index = 953, price = 3000,
      icon = 13, description = "Clippers and combs.\nGives FURFROU its\nnext trim.",
      choose = { title = "Which trim?", prompt = "FURFROU waits for its trim.", base = "Natural coat",
        baseNote = "Fluffy, as it grows.", style = "magazine", heading = "LaFurfrou", kicker = "The Trim Issue",
        basePage = { copy = "No stylist, no fuss. The coat every look begins with.", tint = { 0.95, 0.93, 0.88 } },
        folio = 676 },
      gen2Description = "Gives FURFROU its<NEXT>next trim." },
    -- (every Gen 3 cart has a METEORITE of its own, a story key item: this one is ours)
    { slug = "space-meteorite", id = "SPACE_METEORITE", name = "METEORITE", index = 986, gen2Index = 956, price = 5000,
      icon = 16, description = "A rock from space.\nIt changes DEOXYS's\nForme.",
      choose = { title = "Which Forme?", prompt = "DEOXYS reacts to the METEORITE.", base = "Normal Forme",
        baseNote = "Balanced Attack and Sp. Atk." },
      gen2Description = "Changes DEOXYS's<NEXT>Forme." },
    -- (not an item of the newer games: there a dressing room or an event gives them)
    { slug = "costume-trunk", id = "COSTUME_TRUNK", name = "COSTUMETRUNK", hint = "TRUNK", index = 987, gen2Index = 957, price = 3000,
      icon = 17, description = "Stage costumes.\nPIKACHU puts one\non, or takes it off.",
      choose = { title = "Which costume?", prompt = "PIKACHU looks through the trunk.", base = "No costume",
        baseNote = "Just PIKACHU. It can evolve." },
      gen2Description = "Dresses PIKACHU<NEXT>for the stage." },
    { slug = "cap-case", id = "CAP_CASE", name = "CAP CASE", hint = "CAPS", index = 988, gen2Index = 958, price = 3000,
      icon = 18, description = "Eight caps from\na long journey.\nPIKACHU wears one.",
      choose = { title = "Which cap?", prompt = "PIKACHU looks at the caps.", base = "No cap",
        baseNote = "Just PIKACHU. It can evolve." },
      gen2Description = "Puts a cap on<NEXT>PIKACHU." },
  },
  rules = rules,
}
