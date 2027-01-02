# Changelog

All notable changes to this mod are documented here, in
[keep a changelog](https://keepachangelog.com/en/1.1.0/) format.

## [2.1.3] - 2027-01-02

### Fixed

- **HeartGold, SoulSilver, Black and White (beta): menu icons without a sprite mod.** A new Pokémon's icon is the game's
  question mark, no longer another Pokémon's. Forms keep the icon of their own Pokémon.
- **Black and White (beta): an added Pokémon's AREA page** no longer shows another Pokémon's habitat.
- **Red to Crystal: Abilities act on the Pokémon coming in.** When you switch as a trainer sends out the next Pokémon,
  Intimidate, Download and other Abilities that act on entering hit the one leaving. When both faint at once, both
  Abilities act, the faster Pokémon's first; that's also the order as a battle starts.
- **Red, Blue and Yellow:** those Abilities, hazards and Primal Reversion show after the Pokémon is sent out.
- **FireRed to Emerald:** Download, Frisk, Anticipation, Forewarn, Supersweet Syrup and Imposter no longer go missing when you
  switch as a trainer sends out the next Pokémon, or when both faint at once.

## [2.1.2] - 2027-01-01

### Changed

- **Mega Starmie** is now as it is in Legends: Z-A. It no longer has Huge Power: a Starmie keeps its own Ability,
  Illuminate, Natural Cure or Analytic, when it Mega Evolves.

## [2.1.1] - 2027-01-01

Catch rates, growth and level-up moves now match Scarlet and Violet.

### Added

- For other mods: `moveCategory(move, battle)` says whether a move is physical or special with Move Split on (Red to
  Emerald). WoobOS shows it on the move buttons.

### Fixed

- **Catch rates** now match Scarlet and Violet. Necrozma, Cosmog, Cosmoem, Solgaleo and Lunala are as hard to catch as
  other Legendary Pokémon, and so is Rayquaza on Generations 1 and 2. Kleavor, Ursaluna, Sneasler, Wyrdeer, Basculegion
  and Overqwil are harder to catch, and Basculin is easier.
- **Growth:** Dipplin levels up at the same pace as Applin and Hydrapple. Poltchageist and Sinistcha need less EXP, and
  their Eggs hatch sooner. Pokémon you already have don't lose levels.
- **Level-up moves:** Clauncher, Clawitzer, Crabrawler, Regidrago and Klawf learn Vice Grip. Noctowl learns Defog at level
  15 on Generations 1 and 2, and with Modern Moves on Generation 3. Hisuian Zorua no longer learns Spite at level 28.
- **Mega Starmie** has the 140 Attack it has in Legends: Z-A.

## [2.1.0] - 2027-01-01

Newer moves and Abilities now follow today's rules more closely: those of Generation 9, or of the last games that had them.

### Fixed

- **Red, Blue and Yellow**
  - Protect, and other moves that last one turn, could carry over when a turn was spent on an item, a switch or a failed
    escape.
  - Added effects of newer moves happen as often as they should: Inferno and Dynamic Punch always, Nuzzle always, Play
    Rough and Flash Cannon one time in ten.
- **Generations 1 and 2, Abilities**
  - Many boosted every move or worked all the time. Iron Fist, Reckless, Sheer Force, Analytic, Tinted Lens, Filter,
    Multiscale, Defeatist, Mega Launcher, Sharpness, Strong Jaw, Tough Claws and others now work only when they should.
  - Volt Absorb, Motor Drive, Lightning Rod, Flash Fire and Sap Sipper take in status moves too.
  - Super Luck, Cute Charm, Flower Gift and Dry Skin do what they say, and Mold Breaker goes past every Ability it should.
  - Skill Swap, Role Play, Trace, Entrainment, Worry Seed and Gastro Acid leave alone the Abilities that can't change.
  - Triage hurries healing moves only, Merciless needs a poisoned target, and Shadow Shield halves instead of quartering.
  - Stance Change comes before the attack, not after it. Gorilla Tactics holds its Pokémon to one move.
  - Armor Tail, Dazzling and Queenly Majesty stop moves that Prankster or Gale Wings made faster, and no longer stop
    the foe's own Protect. Prankster's status moves do nothing to Dark types.
  - Sturdy stops one-hit KO moves, and Disguise takes a Seismic Toss.
  - Wind Rider takes no wind moves. Ice Face comes back in hail or snow. Intrepid Sword, Dauntless Shield and Supersweet
    Syrup work once a battle.
  - Snore, Sleep Talk and Dream Eater work with Comatose. Opportunist and Soul-Heart notice what happens outside a
    move, and a wild Pokémon with Wimp Out or Emergency Exit flees.
- **Generations 1 and 2, moves**
  - **Chilling Water** is a real move now. Pokémon learned another one in its place.
  - Triple Dive, Dragon Darts, Scale Shot and Population Bomb hit as many times as they should.
  - Electro Shot charges first, except in the rain. Solar Blade doesn't charge in the sun. Blood Moon can't be used twice
    in a row.
  - Hyper Drill, Mighty Cleave, Hyperspace Hole and Hyperspace Fury go through Protect, and King's Shield lets status
    moves through.
  - Sound moves go through a Substitute. Yawn, Will-O-Wisp, Mean Look on Red, Soak and other newer status moves don't.
  - Psychic Terrain stops priority moves on Gold, Silver and Crystal too. Hydro Steam is stronger in the sun, Psyblade on
    Electric Terrain.
  - Ivy Cudgel, Raging Bull and Multi-Attack take the type of their user's form.
  - Scald and its kin thaw a frozen Pokémon, Beak Blast burns whoever touches its user first, and Axe Kick hurts its user
    when it fails.
  - Tidy Up, Defog, Mortal Spin and Court Change take every hazard and screen along, the game's own too. Shore Up, Floral
    Healing, Take Heart and Healing Wish do all they should.
  - Freeze Shock and Ice Burn charge for a turn. Sky Drop, Telekinesis and Embargo have their effects.
  - Binding moves such as Whirlpool and Infestation hold on for 4 or 5 turns, Uproar for 3, and Perish Song on Red counts
    the right number of turns.
  - Hurricane, Thunder and Blizzard go by the weather, and Gravity makes moves more accurate and grounds what flies.
  - Fling's power and effect go by the item thrown. Thousand Arrows hits a Pokémon holding an Air Balloon.
  - Brick Break and Psychic Fangs break screens only when they hit.
- **Generations 1 and 2, Z-Moves:** Extreme Evoboost raises every stat, Guardian of Alola takes three quarters of the HP, and
  Stoked Sparksurfer, Clangorous Soulblaze, Genesis Supernova and Splintered Stormshards have their added effects.
- **Ruby, Sapphire, Emerald, FireRed and LeafGreen, moves**
  - Revival Blessing lets you choose which fainted Pokémon comes back.
  - Sound moves, Hyperspace Hole, Hyperspace Fury, Spectral Thief and Parting Shot go through a Substitute.
    Trick-or-Treat, Strength Sap, Tar Shot and other newer status moves don't.
  - Electro Shot raises Sp. Atk as it charges, Syrup Bomb lowers Speed for three turns, and Tidy Up clears every hazard
    and Substitute.
  - Thousand Arrows hits Pokémon with Levitate, those in the air and those holding an Air Balloon. Smack Down and Hurricane
    hit in the air too.
  - Only Darkrai can use Dark Void, and only Morpeko Aura Wheel. Gigaton Hammer and Blood Moon can't be picked twice in a
    row.
  - Quick Guard, Wide Guard and Psychic Terrain stop every move they should. The newer shields fail more often when used
    in a row.
  - Infestation, Snap Trap and Thunder Cage hold on for 4 or 5 turns. Scald and its kin thaw a frozen target.
  - Shell Side Arm, Psyblade, Grav Apple, Payback, Avalanche, Metal Burst, Gyro Ball and Electro Ball have the strength they
    should, and Fling goes by the item thrown.
  - Chloroblast costs HP only when it hits. Autotomize makes its user lighter.
  - In double battles, Clanging Scales, Make It Rain and Diamond Storm change their user's stats once, and Dragon Darts hits
    each foe once.
- **Ruby, Sapphire, Emerald, FireRed and LeafGreen, Z-Moves and Terastallizing**
  - Guardian of Alola and Extreme Evoboost work. Genesis Supernova sets Psychic Terrain, and Splintered Stormshards
    clears the terrain.
  - Tera Blast and Tera Starstorm follow the Stellar type.
- **Ruby, Sapphire, Emerald, FireRed and LeafGreen, Abilities**
  - Prankster's status moves do nothing to Dark types. Infiltrator goes past Substitute, Safeguard and Mist.
  - Stamina, Weak Armor, Justified and others answer every hit of a move. Gooey, Cotton Down, Toxic Debris and others still
    work when their Pokémon is knocked out.
  - Magic Bounce sends back Spikes and Taunt as well.
  - Sheer Force, Analytic, Protosynthesis, Quark Drive, Electromorphosis, Comatose, Cud Chew, Harvest and Unburden follow
    today's rules.
  - Trace, Skill Swap, Role Play, Mummy and the like leave alone the Abilities that can't change.
  - Intimidate and the like work again as soon as Neutralizing Gas is gone.
  - Wind Rider gains Attack when it comes in under a Tailwind.
- **HeartGold, SoulSilver, Black and White**
  - Disarming Voice, Smart Strike, Flower Trick, Tachyon Cutter and the others that never miss never miss.
  - Hurricane and the storms of the Forces of Nature can't miss in the rain.
  - Cursed Body and Mummy still work when their Pokémon is knocked out by the hit. On Black and White so do Static, Flame
    Body, Poison Point and Effect Spore.
  - Sheer Force no longer strengthens Bind, Wrap or Fire Spin. Mummy, Trace, Skill Swap and Entrainment follow today's lists.
  - Telekinesis can't lift Diglett or Dugtrio.
  - Snowscape and Chilly Reception bring snow instead of hail: it hurts nobody, and Ice types have half as much Defense
    again.
  - Wave Crash has its recoil. Chloroblast costs HP only when it hits, and Mind Blown costs none when Damp stops it.
  - Aqua Cutter, Esper Wing, Triple Arrows and Ivy Cudgel land critical hits more often.
  - Boomburst, Disarming Voice, Noble Roar, Parting Shot, Hyperspace Hole, Spectral Thief and others go through a
    Substitute.
  - Sheer Force also takes away what Torch Song, Ceaseless Edge, Stone Axe, Mortal Spin and the like do for their user.
  - Beast Boost raises the stat that is really highest. Wind Rider gains Attack when it comes in under a Tailwind, and
    Guard Dog can't be thrown out by Dragon Tail or Circle Throw.
  - Nature Power, Secret Power and Camouflage go by the terrain, and Defog clears it.
  - Syrup Bomb lowers Speed once a turn, Strength Sap hurts its user when the target has Liquid Ooze, Octolock fails on
    Ghost types, Hex is doubled against Comatose, and only Morpeko can use Aura Wheel.
  - Stomping Tantrum is doubled after a move that had no effect, but not after one the target protected itself from.
- **HeartGold and SoulSilver**
  - Sleep Talk and Nature Power did nothing at all. They work again.
  - Hurricane and Smack Down hit Pokémon in the air, and Autotomize makes its user lighter.
  - Beak Blast burns whoever touches its user while it heats up. Infestation, Snap Trap and Thunder Cage hold on for 4 or 5
    turns.
  - Shield Dust, Covert Cloak and Sheer Force stop the added effects of Salt Cure, Throat Chop, Spirit Shackle, Anchor Shot
    and Eerie Spell.
  - King's Shield and the other newer shields fail more often when used in a row, and so does Ally Switch.
  - The charge from Electromorphosis and Wind Power lasts until the next Electric move.
  - Rage Powder doesn't draw Grass types, Overcoat or Safety Goggles. Incinerate also burns Gems.
  - Sleep Talk, Snore and Dream Eater work with Comatose.
- **Black and White**
  - Mortal Spin poisons.
  - Steam Eruption, Hydro Steam and Matcha Gotcha thaw a frozen Pokémon, and a frozen one can thaw itself with them.
  - Thousand Arrows hits Pokémon in the air, Aurora Veil lasts 8 turns with Light Clay, Grav Apple is stronger under
    Gravity, and Flying Press is sure to hit a Pokémon that used Minimize, twice as hard.
  - Infiltrator also gets past Mist and Safeguard. Reckless strengthens Axe Kick.
  - Nature Power, Secret Power and Camouflage know all kinds of ground, such as caves, snow, marshes and sand.
  - Skill Swap, Heart Swap, Attract, Miracle Eye and Defog get past a Substitute. Mind Reader, Lock-On, Quash,
    Trick-or-Treat and Forest's Curse don't.
  - Chatter confuses. Reckless strengthens Jump Kick and High Jump Kick, Unaware ignores accuracy and evasion too, and
    Serene Grace helps Tri Attack and Ancient Power.
  - Anticipation and Forewarn notice one-hit KO moves.
- Take Heart has 15 PP.

## [2.0.1] - 2026-12-31

### Fixed

- **Generations 1 and 2, Bigger PC beside another mod that adds PC Boxes, such as Kanto-Reforged:** Pokémon in Boxes past
  the game's own could disappear with Bigger PC off, or after turning it off. Every Box is now kept, and with Bigger PC
  off the other mod's Boxes stay in your PC.
- **Black and White:** once Gen1Recomp carries out one of the game's own moves itself, WoobleDex leaves that move to it.

## [2.0.0] - 2026-12-31

WoobleDex comes to the DS games: HeartGold, SoulSilver, Black and White, in beta. They can change and break
while Gen1Recomp is still building those games, so keep a copy of any save you care about.

### Added

- **HeartGold and SoulSilver (beta).** Best on Gen1Recomp 0.4.31 or later.
  - **Pokémon:** every one from #494 up and 253 forms, with their own stats, types, Abilities, cries, evolutions and
    Pokédex entries. They borrow a similar Pokémon's picture until a sprite mod brings theirs. WoobleSpawns can put them
    in the wild.
  - **Moves:** 331 from later games with their effects and animations, 93 TMs, and today's level-up moves for #1-493.
    An Egg can inherit a move its father could have learned from a newer TM.
  - **Items:** 28 evolution items and 64 held items with their effects, form-change items, training items, Exp. Candies
    and the Dream and Beast Balls, sold in the Department Stores. The four Charms come as your Pokédex fills up.
  - **Battles:** the Fairy type, all 97 Mega Evolutions and Primal Reversion, all 34 Z-Moves and Ultra Burst,
    Terastallizing, forms that change during a battle, Illusion and Commander, and Zygarde's Complete Forme.
  - **On screen:** Type Badges, Stat Hints and Type Hints, our forms on the Pokédex's FORMS page, and the choice pages and
    form scenes of the other games.
  - **The rest:** themed Marts, 42 PC Boxes, looks of their own, what wild Pokémon hold, Dynamax Levels and the G-Max
    Factor, a Destiny Knot that passes on five IVs, and the Modern Rules, Move Updates and National Dex settings.
- **Black and White (beta).** Needs Gen1Recomp 0.4.31 or later.
  - **Pokémon:** every one from #650 up and 244 forms, with all of the above for them.
  - **Moves and items:** 243 moves from later games, 82 TMs, today's level-up moves for #1-649, 28 evolution items and 37
    held items, sold at Driftveil Market, Shopping Mall Nine and in Nimbasa City. Gimmighoul evolves for 19,980, since
    these games have no Coin Case.
  - **The game's own moves:** more than 120 that Gen1Recomp doesn't carry out there yet do what they should, such as
    Transform, Memento, Follow Me, Attract, Wish, Sucker Punch, Rollout and Sky Drop.
  - **The game's own held items:** about 70 do too, such as the Berries eaten at low HP, the weather rocks, King's Rock,
    Rocky Helmet, Red Card and Eject Button. A sandstorm raises a Rock type's Sp. Def.
  - **Abilities** Gen1Recomp lacks there work for everyone: Intimidate, Speed Boost, Drizzle, Static, Illusion and more.
  - **Battles and the rest** as on HeartGold: the Fairy type, Mega Evolution, Z-Moves, Terastallizing, forms, hints,
    themed Marts and settings, with 40 PC Boxes.
- **For other mods:** the power-ups and their button, forms, Abilities, battle marks, terrain and hazards can be read and
  used on the DS games too.

### Changed

- **Needs Gen1Recomp 0.4.22 or later.** WoobleDex runs on its mod API 3 on every game.
- FireRed to Emerald, and the HeartGold, SoulSilver, Black and White betas: new rules for the power-ups.
  - Mega Evolution and Terastallizing come last. A Pokémon that has done either can't use a Z-Move any more;
    use it on an earlier turn. Ultra Necrozma keeps its Z-Move, and so do Primal Groudon and Kyogre.
  - In a double battle each of your two places has its own Mega Evolution, Z-Move and so on, so both of your
    Pokémon can use one. Before, the two shared one of each.
  - With the next Galar Rising, Dynamax is on the same button, in the same battles. One Pokémon can Dynamax,
    use a Z-Move later and finish with a Mega Evolution or by Terastallizing. Primal Pokémon can Dynamax too.

### Fixed

- After a power-up, the next one that Pokémon may use was offered a turn late: Ultra Necrozma's Z-Move on
  every game, and whatever follows a Z-Move on FireRed to Emerald. It is offered on the very next turn.
- **Power-up scenes.** The burst of light fills the whole window, a Terastallized Pokémon wears its
  type's pattern as it comes out of the crystal, and SKIP leaves the screen in an upright window.
- FireRed and LeafGreen: Stat Hints, Type Hints and the power-up button no longer show over the Help
  screen when it is opened in a battle.
- A Charm earned by hatching an Egg is handed over right away, not at the next map.
- Shorter freezes at the start of a battle, most of all on phones, while the move sounds load.

## [1.27.7] - 2026-12-30

### Added

- FireRed to Emerald: works with WoobOS's Battle UI (from its 1.6.0 betas). With it on, WoobOS's HP
  boxes show the types, stat changes, Mega Evolution, Terastallization and Z-Power.

## [1.27.6] - 2026-12-29

### Fixed

- FireRed and LeafGreen: the vending machines show in Papermon's 3D world. They were there and
  could be used, but not seen.

## [1.27.5] - 2026-12-29

### Fixed

- Gold, Silver and Crystal: catching a regional form (or any other form) for the first time no
  longer crashes the game. Its Pokédex page opens, with its base's number and words.
- Red, Blue and Yellow: a form's Pokédex page after catching it shows its base's number, words and
  size, not a number past 20000 and question marks.

## [1.27.4] - 2026-12-28

### Fixed

- Mega Evolution, Ultra Burst and Terastallization work in double battles: picking one for either of
  your Pokémon did nothing. The change also comes before that Pokémon's own move when it is the
  fastest. Z-Moves and the foe's power-ups were not affected.

## [1.27.3] - 2026-12-27

### Fixed

- Mega Evolution, Primal Reversion and the Pokémon-only Z-Crystals (Pikanium Z and the like) work
  with a translation mod that renames the Pokémon, such as the French, German, Spanish or Japanese
  ones: a translated Charizard holding Charizardite X is offered its Mega again. Only the original
  386 Pokémon were affected, and only on FireRed to Emerald.

## [1.27.2] - 2026-12-22

### Changed

- Day & Night follows SuperVoxel69's hours: dawn around 6:00, the game's own look from 7:30, a
  golden afternoon, sunset at 18:00, a violet twilight and night from 19:30 to 4:30. The tint blends
  slowly through the day instead of changing as you enter an area, and the night is a cooler blue.
- The Mega / Z-Move / Tera button, the Z-Moves, type badges, Stat Hints, Type Hints and the themed move
  screen come to Kanto Gear itself from 4.8.0, whose battle screens now carry the hooks they need.
  Gear Link, the Kanto Gear build they were first made with, is no longer needed or looked for.

### Added

- Papermon's 3D field follows Day & Night: the same hours, the same clock (Clock Source), and the
  windows light up at sunset. Needs Papermon 1.10.7 or newer.

### Fixed

- Fairy moves (Moonblast, Play Rough, the Fairy-type Charm...) show as FAIRY, in Fairy pink, on Kanto
  Gear's battle screens before 4.8.0 instead of a grey STATUS (4.8.0 gets it right on its own).

## [1.27.1] - 2026-12-21

### Added

- **Themed Marts for Mega Stones, Z-Crystals and Tera Shards**, on every game. Beat a town's Gym
  and its Mart stocks that type's stones, crystals and shards (Water at Cerulean, Electric at
  Mauville, Dragon at Blackthorn...), plus a local favourite or two: Gyaradosite at Mahogany Town
  by the Lake of Rage, the Red and Blue Orbs at Sootopolis, Mewtwonite at Cerulean, Steven's
  Metagrossite at Mossdeep. Towns without a Gym have their own theme (Ghosts at Lavender, Grass at
  Lavaridge's Herb Shop, Fairies at Verdanturf, Dragons at Fallarbor, Ice at Four Island), and the
  Pokémon League's Mart sells whatever fits no town. Each item still waits for the badges POWER
  EXPRESS asks for it, and POWER EXPRESS keeps selling all of them.

## [1.27.0] - 2026-12-21 (beta)

### Added

- **110 more forms, 414 in all**, on every game. **Looks a Pokémon is born with**: every Vivillon
  has its own wing pattern (twenty), Squawkabilly its plumage, Tatsugiri its look, Indeedee is male
  or female (the female with her own stats), Toxtricity Amped or Low Key by its nature, and rare
  looks turn up: Spiky-eared Pichu, Original Color Magearna, Dada Zarude and Roaming Gimmighoul (one
  in fifty to a hundred). A wild one shows its look in battle and keeps it when caught; a hatched
  one has it from the egg; Pokémon already in a save take theirs on the next load (a female
  Indeedee becomes the female form). On Red to Crystal the DVs decide it.
- **Evolutions give the matching look**: Spewpa becomes its own Vivillon, Toxel a Low Key
  Toxtricity by nature, Tandemaus rarely the Family of Three and Dunsparce rarely the Three-Segment
  Dudunsparce, and **Alcremie wears the sweet it held**: 63 Alcremie, nine creams by seven sweets.
- **Deoxys's Formes, Pikachu's costumes and Ash's caps**: the **Meteorite** turns Deoxys into its
  Attack, Defense or Speed Forme; the **Costume Trunk** dresses Pikachu as Cosplay Pikachu, Rock
  Star, Belle, Pop Star, Ph.D. or Libre (each learning its move); the **Cap Case** gives it one of
  Ash's eight caps. Each opens a list to pick from, and is sold with the other form items.
- **Xerneas battles in Active Mode**, and **Minior's Core is its own colour** (one of seven) when
  Shields Down breaks its shell.
- **The Ultra Beasts have a category of their own** beside Legendary and Mythical, on every game:
  WoobleDex marks Nihilego, Buzzwole, Pheromosa, Xurkitree, Celesteela, Kartana, Guzzlord,
  Poipole, Naganadel, Stakataka and Blacephalon as Ultra Beasts, and other mods can read it
  (`listSpecies`' `ultraBeast`). With WoobleSpawns they are kept out of the wild and trainer teams
  like the legendaries, and turn up rarely with its LEGENDARIES option.
- **Gear Link's move screen in the look of your power-up** (Gen 3; a Gear Link build with
  `registerMoveScreen`): once Mega Evolution, Ultra Burst, Z-Power or Terastallization (or Max
  Raids' Dynamax) is picked, the GEAR and FULL GEAR move screens take on its theme, in Pokégear or
  C-Gear, Light or Dark: a rainbow keystone swirl and a gleam over the cards for Mega, prism rays and
  light running round the cards for Ultra Burst, gold rays and a gold frame for the Z-Moves, the Tera
  Type's crystal facets for Terastallization, red clouds for Dynamax. The cards keep their type
  colours, and the button over VS shows the power-up's icon, moving (still with the Gear's motion
  off).

### Changed

- **The Pokédex FORMS page leaves out Alcremie's sweet toppings**, so its nine creams keep
  pictures big enough to see. The online Pokédex lists every one.

### Fixed

- **The power-up button no longer floats over the field** when Kanto Gear's GEAR view hides the
  game's battle bar: it stands on the bottom edge of the game screen instead. With Gear Link it
  shows there too (it stood down while the Gear had the move menu), beside the Gear's own.

## [1.26.1] - 2026-12-19

### Added

- **Kanto Gear's battle view** (Gen 3; a Gear with its `battleUi` API, such as the Gear Link build):
  in GEAR and FULL GEAR the Gear's own screen now shows the Mega / Ultra Burst / Z-Move / Tera
  button, the Z-Moves on its move cards (a move with none is refused), each battler's types (a third
  type and Fairy too) and its Tera / Mega / Primal / Ultra mark, the Stat Hints' chips, the type hint
  worked out by the battle itself, and the Move Split's class. The game's own button stands down
  while the Gear has the move menu.
- **Animations from the Essen V22 Gen9 Animation Pack** (Hazy Crazy, Maruno, Dawn Bronze, Clara),
  on every game the move animations play on: Fake Out and Memento (they played the cart's own),
  Terastallizing's in-place look (a plain glow in the Tera Type's colour before), and newer takes
  on 115 moves: Absorb, Acid Armor, Acrobatics, Air Cutter, Aqua Ring, Aqua Tail, Astonish, Aura
  Sphere, Belly Drum, Bind, Bite, Body Press, Bubble, Bug Bite, Bug Buzz, Bulk Up, Calm Mind,
  Charge, Cotton Guard, Crabhammer, Crunch, Crush Claw, Dark Pulse, Double Kick, Double Slap,
  Dragon Claw, Dragon Pulse, Dragon Rage, Dynamic Punch, Ember, Extreme Speed, Feint Attack, Fickle
  Beam, Fire Punch, First Impression, Fissure, Flamethrower, Fly, Follow Me, Foresight, Fury
  Cutter, Fury Swipes, Glare, Grudge, Gust, Hail, Harden, Haze, Heal Bell, Hone Claws, Howl, Ice
  Beam, Ice Punch, Icy Wind, Incinerate, Karate Chop, Knock Off, Leer, Lick, Mach Punch, Mean Look,
  Megahorn, Mega Drain, Metal Sound, Moonlight, Mud Sport, Peck, Pin Missile, Poison Sting, Power
  Gem, Protect, Psychic, Quick Attack, Quiver Dance, Rain Dance, Razor Leaf, Rock Polish, Rock
  Slide, Rock Smash, Roost, Sandstorm, Sand Tomb, Scald, Scary Face, Scratch, Shadow Ball, Shadow
  Claw, Sludge, Snowscape, Soak, Sonic Boom, Spikes, Strength, String Shot, Struggle, Struggle Bug,
  Sunny Day, Surf, Sweet Kiss, Swift, Tackle, Tailwind, Tail Glow, Teleport, Thunder Punch, Thunder
  Shock, Thunder Wave, Toxic Spikes, Twineedle, Vine Whip, Vital Throw, Waterfall, Water Gun, Water
  Pulse, Wing Attack, X-Scissor and Zen Headbutt. Their screen-wide effects (Surf's water, the
  weather skies) fill a wide screen with WoobleView's Fill Screen.
- **The power-up button picks or cycles** (FireRed to Emerald): R picks what the button shows or
  puts it back, so a Pokémon no longer has to use a change at once, and when it has more than one
  (a Z-Crystal holder that can also Terastallize) L, or a tap on **CYCLE** beside the button, moves
  on to the next. The keys are drawn on it as caps, read from your bindings and the device you last
  used: the key on the keyboard, the shoulder button on a controller, the touch pad's own button on
  a touch screen. The cut-in scenes' SKIP shows the key that skips them the same way (every game).
- **Galar Rising's DYNAMAX button** takes the same look as the power-up buttons when both mods are
  installed (Galar Rising 1.2.5 or newer).
- **Terastallized Pokémon glint** (FireRed to Emerald): little four-point stars flash across the
  Tera Type's crystal pattern while it battles.
- **OmniUI's battle cards** (FireRed to Emerald) wear the Mega Evolution, Primal Reversion, Ultra
  Burst or Tera Type mark on the corner while a Pokémon is in that state, where Galar Rising puts
  its Dynamax mark.

### Fixed

- **The Mega / Ultra Burst / Z-Move / Tera button** (FireRed to Emerald) says what R does
  (MEGA EVOLVE, ULTRA BURST, Z-MOVE, TERASTALLIZE, then the Tera Type once picked) instead of the
  kit's "ACTION", is drawn sharp at the screen's resolution, and sits on WoobleView's Battle Text
  Box bar instead of floating above it.
- **The Mega Evolution, Z-Move and Terastallizing cut-ins** for your own Pokémon show it alone:
  your trainer's back picture was cut off at the waist, and its key item rose with the stone. A foe
  trainer's Mega Evolution opens with only their Mega Ring raised, no stone over the Pokémon at the
  same time; the Mega mark over it at the end stays.
- **The Mega / Primal / Ultra Burst / Tera marks on the HP boxes** are drawn sharp at the
  screen's resolution with WoobleView (FireRed to Emerald), instead of in the game's pixels.
- **Sketch** plays the Gen 9 Move Animation Project's animation; it was missed (as was Fake Out)
  because the cart lists those two moves by count instead of by number.
- **The Mega Evolution / Primal Reversion / Ultra Burst / Z-Move / Tera cut-in** fills the whole
  screen with WoobleView's Fill Screen: the battle's ground, without the black band under it.

## [1.26.0] - 2026-12-17

### Added

- **Mega Evolution** on every game: all 97 Megas (X and Y, Omega Ruby and Alpha Sapphire, Legends:
  Z-A and Mega Dimension). Give a Pokémon its Mega Stone, carry the Mega Ring and press R in the
  move menu (START on Red to Crystal). It changes before anyone moves and its new Speed counts that
  turn. Rayquaza needs no stone, only Dragon Ascent, which it learns at level 1 with Modern Moves.
- **Primal Reversion**: Groudon holding the Red Orb and Kyogre holding the Blue Orb take their Primal
  forms as they come in.
- **Z-Moves**: a Z-Crystal, the Z-Ring and R turn a move into its Z-Move, which breaks through Protect
  for a quarter of its damage; status moves get their Z-Power bonus first. Signature Z-Moves for the
  right Pokémon, and Necrozma's Ultra Burst with Ultranecrozium Z.
- **Terastallizing**: with the Tera Orb a Pokémon becomes its Tera Type for the battle, with today's
  bonus for moves of that type and a 60 power floor. Ogerpon and Terapagos take their Terastal
  forms, Tera Blast takes the Tera Type, and Stellar works as in Scarlet and Violet. Every Pokémon's
  Tera Type shows on its Summary (and in the PC on FireRed to Emerald); 50 Tera Shards of a type
  change it.
- Each once a battle, for your side only, and one change a Pokémon (Ultra Necrozma may still use its
  Z-Move). Link battles and the Battle Frontier keep the game's rules.
- **The Deluxe Battle Kit's scenes** for each change, or the animations right on the battlefield
  (new option **Power-Up Look**). A Terastallized Pokémon wears its type's crystal pattern, and your
  HP box shows a mark for each change.
- **The Mega Ring, Z-Ring and Tera Orb** come with the 2nd, 4th and 6th Gym Badges.
- **POWER EXPRESS**, a vending machine for Mega Stones, the orbs, Z-Crystals and Tera Shards (Lilycove
  Dept. Store 4F, Celadon Dept. Store rooftop, Goldenrod Dept. Store 6F), unlocking with badges.
- New abilities, on every game: Aerilate, Parental Bond, Primordial Sea, Desolate Land, Delta Stream,
  Neuroforce, Embody Aspect, Teraform Zero, Piercing Drill, Dragonize, Mega Sol, Spicy Spray,
  Eelevate, Fire Mane and Aura Guard. The heavy rain, extremely harsh sunlight and strong winds last
  while their Pokémon is out, and no other weather replaces them.
- New options **Mega Evolution**, **Z-Moves** and **Terastallize** (all on) and **Power-Up Look**.
- With OmniUI, the button sits over its battle deck and its move cards show the Z-Moves. With Max
  Raids, its Dynamax button comes first where Dynamax can be used.
- For other mods: `exports.gimmicks` (Tera Types, the Mega / Primal / Ultra form a Pokémon would
  take, its Z-Move, the items) and, for trainer mods, a planner that gives one boss's Pokémon a
  Mega Evolution, Z-Move or Terastallization (once a battle, never before you own its key item).
  WoobleSpawns' BOSS POWER-UPS uses it: the foe's change plays its own scene, with its trainer.

- **The online Pokédex** has a MAP tab on every Pokémon: where WoobleSpawns puts it in your game,
  for your seed, on the region map, with a link to the full spawn finder.

### Changed

- The manifest names where WoobleSpritePack and Recomp Achievements are downloaded from, so the mod
  launcher knows.
- Oak's Aides on FireRed and LeafGreen count every kind of Pokémon you've caught, not only the
  first 151, toward their gifts at 10, 20, 30, 40 and 50.

### Fixed

- The continue screen's Pokédex count on FireRed to Emerald: it counted only the first 151 (Kanto) or
  the Hoenn Pokédex when the **National Dex** option was on, and counted alternate forms as Pokémon
  of their own the first time the game started.
- Red to Crystal counted an alternate form you'd caught as a second Pokémon on the continue screen,
  the save and trainer card, Oak's Aides, Professor Oak's PC rating, the Hall of Fame and the Celadon
  diplomas. Each form now counts once, through its base species, everywhere. Saves are tidied when
  loaded; nothing about your Pokédex is lost.
- Red to Crystal's diplomas, Professor Oak's rating and the Hall of Fame tally took any 150 (or 249)
  Pokémon as a complete Pokédex. They count the game's own Pokédex (#1-151 on Red, Blue and Yellow,
  #1-251 on Gold, Silver and Crystal) again, and Yellow's printed diploma shows Mew once all 151 are
  caught. Counts of 1,000 or more fit the continue screen, the save panel and Gold's trainer card.

## [1.25.0] - 2026-12-14 (beta)

### Added

- **Type Hints** (on by default, every game): while you pick a move, the foe's HP box says what it
  will do: "SUPER 2x", "NOT VERY 0.5x" or "NO EFFECT". It goes by the foe's types in this battle and
  the type the move will really have (Hidden Power, Weather Ball, Judgment...). In a double battle
  each foe has its own, also while you pick the target. It follows WoobleView's Fill Screen and Battle
  Text Box, Facets' boxes and Stat Hint Look, and works with Stat Hints off. With OmniUI the hint
  sits on the foe's card and every move card shows its number. Abilities like Levitate are not
  given away.
- **Modern Rules on FireRed to Emerald and Gold to Crystal** (off by default there, a switch away):
  critical hits 1 in 24 for 1.5x damage, burns take 1/16, paralysis halves Speed and never affects
  Electric types, powders don't affect Grass types, nothing traps a Ghost, Toxic never misses from a
  Poison type, sleep lasts 1 to 3 turns, confusion hits itself 1 time in 3, binding moves take 1/8,
  and Explosion no longer halves Defense. FireRed to Emerald also get 5-turn ability weather (8 with
  its rock), the sandstorm Sp. Def boost for Rock types and 75% spread moves. Red, Blue and Yellow
  gain the shared rules too. Link battles keep the game's rules.
- **Move Updates** (off by default, every game): the original moves get today's power, accuracy and
  PP (Tackle 40 and 100%, Leech Life 80, Surf 90, Recover 5 PP). Types and effects stay the game's.
  Link battles keep the game's numbers.
- **Newer Poké Balls** on every game: the Heal Ball (heals what it catches), Dusk Ball (x3 at night
  or in a cave), Quick Ball (x5 on the first turn), Dream Ball (x4 on a sleeping Pokémon) and Beast
  Ball (x5 on an Ultra Beast, x0.1 on anything else).
- **Mints, Bottle Caps, the Ability Capsule and feathers** on every game. A Mint makes a Pokémon's
  stats grow as another nature's would, a Bottle Cap trains one stat to its best from Lv. 50 (a Gold
  Bottle Cap all of them), the Ability Capsule switches to the species' other ability, and a feather
  adds a little effort to one stat. Nothing the Pokémon was born with changes, so its shininess,
  gender and Hidden Power stay as they are.
- **TRAINER EXPRESS**, a fourth vending machine selling the Balls, Mints and training items, gated by
  badges like the others: Lilycove Dept. Store 2F, Celadon Dept. Store 2F (FireRed, LeafGreen, Red,
  Blue, Yellow) and Goldenrod Dept. Store 5F.
- **Charms for the Pokédex** on every game, handed over as you catch enough: the Exp. Charm (150
  caught, x1.5 Exp.), Catching Charm (300, better catches), Oval Charm (500, Eggs found more often)
  and Shiny Charm (all 1025, three times the shiny chance).
- **Wild Pokémon of the newer species hold items** on FireRed to Emerald and Gold to Crystal, as in
  their own games, and Pickup now and then finds a Bottle Cap for a Pokémon of Lv. 50 or higher on
  FireRed to Emerald.

### Changed

- **The vending machines show what they sell** in their front window: Leftovers on HELD EXPRESS, a
  Fire Stone on EVO EXPRESS and a Poké Ball on TRAINER EXPRESS (TM EXPRESS keeps its disc).

### Fixed

- **Freeze-Dry is super effective on Water types on Red to Crystal.**
- **A Pokémon given a single new type on Red, Blue and Yellow** (Soak, Burn Up, Protean, Color
  Change...) no longer has its matchups counted twice.
- **Status chips draw in front of the Pokémon** on Red to Crystal with WoobleSpritePack, not behind
  it.

## [1.24.0] - 2026-12-11

### Added

- **Terapagos's Terastal Form on Red to Crystal.** Tera Shift works there as it does on FireRed to
  Emerald: Terapagos takes the form as it comes into battle, in the same crystals and sounds, with
  its own HP and Tera Shell.
- **Me First, Bestow and Teatime work for real on FireRed to Emerald**, with their Gen 9 Move
  Animation Project animations on every game. Me First uses the foe's chosen attack first at 1.5x,
  Bestow hands the user's item to a foe holding none, and Teatime has every Pokémon in battle eat its
  Berry. The Pokémon that learn them (Buizel, Croagunk, Pachirisu, Pidove, Polteageist and others)
  now learn them instead of a stand-in.
- **Honey on Red to Crystal**: Honey Gather finds it after a battle and using it from the Bag draws
  out a wild Pokémon, as on FireRed to Emerald.
- **Five more real abilities on Red to Crystal**: Illusion (the Pokémon looks like the last one in its
  party until a hit breaks it), Imposter, Corrosion, Ball Fetch and Honey Gather, in place of a
  stand-in.
- **Basculin evolves into Basculegion on Red to Crystal** after taking 294 recoil damage, as today.
- **Manaphy lays a Phione Egg on Gold, Silver and Crystal**, and a parent holding a **Destiny Knot**
  passes on more of its stats there and on FireRed to Emerald (five IVs instead of three).
- **More held items do their job everywhere**: the Binding Band powers up binding moves on every
  game, the Grip Claw makes them last longer on Red, Blue and Yellow, the Amulet Coin (sold there) and
  the Luck Incense double a trainer's prize money on Red, Blue and Yellow, and the Power items add 8
  effort points to their stat on FireRed to Emerald instead of doubling them all like the Macho Brace.
- **OmniUI on Red to Crystal**: type badges and Stat Hints sit on its battle cards, and its move
  labels follow Move Split and the Fairy type, as on FireRed to Emerald.

### Changed

- **Zygarde's Complete Forme and Silvally keep their own abilities on Red to Crystal** (Power
  Construct and RKS System), not Pressure.
- **Clock Source works on Gold, Silver and Crystal too**: time-of-day evolutions and night-time forms
  follow the game's own clock or your device's, as you choose. The setting is shared with Ruby,
  Sapphire and Emerald.

### Fixed

- **Forms with HP of their own get it on Red to Crystal too.** Zygarde's Complete Forme raises its max
  HP and its HP as it changes, and both go back after the battle.
- **A form taken as a battle starts comes after "Go!" on Red to Crystal.** Terapagos, a schooling
  Wishiwashi or a Crowned Zacian came out of its Poké Ball already changed (Gold) or changed before
  it was sent out (Red); now it comes out as itself and changes in front of you.
- **Booster Energy says "Quark Drive"** for a Quark Drive Pokémon on Red to Crystal, not
  "Protosynthesis".
- **Annihilape and Basculegion can be reached on FireRed to Emerald.** Primeape's Rage Fist uses
  and Basculin's recoil damage were counted during a battle and then forgotten when it ended, so
  neither ever evolved. They now carry over from battle to battle.
- **Link battles on Red to Crystal no longer fall out of step** when the two players have Move Split
  or Modern Rules set differently: both are left out of link battles, which follow the cartridge's
  rules on both sides.
- **Time-of-day evolutions on Gold, Silver and Crystal follow the game's clock** when Clock Source
  is set to the game: a Sneasel holding a Razor Claw evolves at night on the game's clock, whatever
  the time on your device, and dusk is the game's 7 p.m. Night-time forms change back as soon as
  you switch the setting.
- **Smoother menus and battles**: the party screen and the Pokédex no longer stutter from counting
  forms, an evolution check no longer looks through every item each time, and OmniUI's battle cards
  and Dynamax tab do much less work each frame.
- **Stat Hints and OmniUI after switching games**: the multipliers are placed and drawn once again
  after you go from one game to another in the same session (they could vanish or show twice), and
  a drawing error in Stat Hints, the battle animations or the FORMS page can no longer leave the
  screen in the wrong colours or clipped.
- **Less memory held**: the cries and the battle animations' sounds are let go when they have not
  been needed for a while (about 20 MB), and read again the next time.
- **Bestow can't hand over an item that decides a Pokémon's form** (a Griseous Orb, a Plate, a
  Drive, a Memory, the Rusted Sword or Shield and the rest) to or from the Pokémon it belongs to,
  as in today's games.
- **Teatime's Berries work even when a foe has Unnerve**, as in today's games.
- **Me First fails against a foe that is charging a two-turn move**, instead of leaving your
  Pokémon charging that move itself.
- **The save editor shows the newer moves' descriptions in Ruby, Sapphire and Emerald's own
  wording** on those games' saves, not FireRed's.
- **The first look at the Pokédex's A to Z, weight and height lists no longer stutters**; the order
  is the same.
- **Smoother screens**: the Summary and PC with Dynamax marks, the vending machines, the Rotom
  Catalog and Grooming Clippers pages, the FORMS page, and on Red to Crystal the Summary, the
  battle boxes and form-change effects all do much less work each frame. Achievements only recount
  your Pokédex when something in it changed.

## [1.23.2] - 2026-12-10

### Added

- **The WoobleDex Pokédex** online (https://poooooby.github.io/national_dex_gen3/pokedex/): one
  page for every Pokémon and form, with its stats, abilities, moves, evolution family and forms.
  Each form says how to get it (the item, held item, time, season or battle that changes it), what
  turns it back, where its item is sold and for how much, and whether it turns up in the wild;
  Rotom and Furfrou show their catalogue and magazine. The Learnsets and Evolutions pages now open
  it, and the README starts with it.
- **The last 40 newer abilities work on FireRed to Emerald**, so every Pokémon has its own ability
  and hidden ability there instead of a Gen 3 stand-in. Charmander's hidden ability is Solar Power, not
  Chlorophyll. The list: Analytic, Ball Fetch, Battery, Commander, Costar, Curious Medicine, Flare Boost,
  Friend Guard, Gale Wings, Galvanize, Grass Pelt, Harvest, Hospitality, Ice Scales, Illusion,
  Imposter, Libero, Liquid Voice, Long Reach, Magic Bounce, Mirror Armor, Moody, Perish Body,
  Pixilate, Poison Heal, Power Construct, Power of Alchemy, Power Spot, Propeller Tail, Protean, Quick
  Feet, Receiver, RKS System, Rocky Payload, Solar Power, Stalwart, Steely Spirit, Symbiosis, Tera
  Shift and Toxic Boost. Healer and Telepathy now work in double battles. A Pokémon given its hidden
  ability with an Ability Patch before this update gets the real one the next time the save loads.
- **Honey** on FireRed to Emerald. A Pokémon with Honey Gather that holds nothing may find one
  after a won battle (a 5% chance per 10 levels), and using it from the Bag draws out a wild Pokémon,
  as Sweet Scent does.
- **Terapagos's Terastal Form** on FireRed to Emerald. Tera Shift turns Terapagos into it as it enters
  battle, with an effect from Lucidious89's [DBK] Terastallization plugin: the Tera jewel, three
  crystal clusters closing round it, a flash, then the new form in a rainbow shine. It has its own
  stats (HP 95) and the Tera Shell ability, which makes every hit "not very effective" at full HP. It
  goes back to its Normal Form when the battle ends. Terastallization itself is not added.

### Changed

- **Ability names on the Pokédex pages are spelled out in full** (Rocky Payload, Water Compaction),
  not cut to the 12 letters the summary screen has room for.

### Fixed

- **A form with HP of its own (Zygarde's Complete Forme, Terapagos's Terastal Form) shows its new HP
  in the HP box as it changes**, not the old numbers until the next hit.
- **The evolution guide no longer lists Rotom's appliances among the wild forms**: Rotom changes
  appliance with the Rotom Catalog.

## [1.23.1] - 2026-12-10

### Fixed

- **OmniUI's Summary on Emerald turns past MOVES again**, so its DETAILS and DYNAMAX tabs can be
  reached with Left / Right. WoobleDex's FAIRY type icon for the game's own Summary was undoing
  OmniUI's controls for that screen; the icon still shows.

## [1.23.0] - 2026-12-09

### Added

- **The Generation X starters**, #1026-1034, on every game: **Browt** (Grass), **Pombon** (Fire) and
  **Gecqua** (Water), with evolutions of WoobleDex's own at 16 and 36: Brumpeak and Bushawk
  (Grass / Ground), Bonshin and Baronguard (Fire / Fairy), Tailash and Shengong (Water / Psychic).
  Overgrow, Blaze and Torrent, with Chlorophyll, Guard Dog and Prankster as hidden abilities. Their
  stats, moves and Pokédex entries are made up until the real ones are shown; they borrow the cries
  of Rowlet's line, Fidough, Dachsbun and Boltund, and Sobble's line. The Pokédex runs to #1034.
  Pictures come from your sprite pack. They appear in the wild only with WoobleSpawns' GENERATION X
  option on (off by default).
- **A secret achievement** with Recomp Achievements, for registering one of the Generation X starters.
- **Form changes, starting with Shaymin.** The new **Gracidea** (EVO EXPRESS machine, FORMS tab)
  turns Shaymin into Sky Forme when used from the Bag by day, and is not used up. It does nothing
  at night or on a frozen Shaymin. Sky Forme goes back to Land Forme at night, when frozen (in a
  battle too, with its picture changing as the line plays), in the PC and at the Day Care. On
  every game, Red to Emerald.
- **Many more form changes**, on every game ([guide](docs/Evolution-Guide.md#form-changes)):
  - Bag items (EVO EXPRESS machine, FORMS tab): the **Reveal Glass** (Therian Formes), **Zygarde
    Cube** (10% Forme), **Prison Bottle** (Hoopa Unbound, for three days), the four **Nectars**
    (Oricorio's styles) and the **Rotom Catalog** (the appliances in turn, each with its move).
  - Fusions: **DNA Splicers** (White / Black Kyurem), **N-Solarizer** and **N-Lunarizer** (Dusk Mane
    / Dawn Wings Necrozma) and the **Reins of Unity** (Ice / Shadow Rider Calyrex). The partner
    stays with the fused Pokémon and comes back when they are split.
  - Held items (HELD EXPRESS machine, FORMS tab): Giratina, Dialga and Palkia's Origin Formes
    (Griseous Orb / Core, Adamant Crystal, Lustrous Globe), Ogerpon's three masks, Genesect's four
    Drives, **Arceus's 17 Plate types** and **Silvally's 17 Memory types** (the Memories are new
    items). Zacian and Zamazenta are Crowned in battle with the Rusted Sword / Shield. Keldeo is
    Resolute while it knows Secret Sword.
  - Battle forms now change the picture, type and every stat, not only some stats: Aegislash's
    Blade Forme, Wishiwashi's School, Minior's Core, Palafin's Hero Form, Eiscue's Noice Face,
    Mimikyu's Busted Form, Morpeko's Hangry Mode, Cramorant's catch, Cherrim's Sunshine Form,
    Meloetta's Pirouette Forme (Relic Song) and Zygarde's Complete Forme (at half HP).
- 52 new form slots (1218-1269) for the forms above. They are not goals of the form achievements.
- Form changes never lose or strand a Pokémon:
  - A fusion is refused if it would leave no Pokémon that can battle in the party.
  - A fused Pokémon cannot be released. On Ruby to LeafGreen a trade refuses it; on Red to
    Crystal the partner of one traded away comes back to you.
  - A Pokémon saved in a form only a battle makes (Blade Aegislash, a school) turns back to its
    base, and the save editor no longer lists those forms on Ruby to LeafGreen.
  - A Pokémon in a PC box follows its held item as one in the party does: take Giratina's
    Griseous Orb in the box and it is Altered Forme at once.
- **Forms that follow the world**, with 17 more form slots (1270-1286):
  - **Deerling and Sawsbuck** change with the season, one a month by the device's date.
  - **Burmy** wears the ground of its last battle (Plant, Sandy or Trash Cloak) and evolves into
    that Wormadam.
  - **Furfrou's nine trims**, from the new **Grooming Clippers** (EVO EXPRESS machine, FORMS tab; this
    mod's own item). The fur grows back after five days, or in the PC.
- **A form that changes on its own is shown**: when night, the days, the season, the PC or the
  Day Care change a form, the game plays the change and its line at your next step.
- Zacian and Zamazenta become the Crowned Sword / Shield as they come in, with their effect and
  line. **Behemoth Blade** and **Behemoth Bash** are real moves on every game (Steel, 100 power):
  a Crowned one's Iron Head becomes its Behemoth move for the battle, and is Iron Head again after.
- Hyperspace Fury can only be used by Hoopa Unbound.
- With both partners in the party, a fusion takes the one standing first.
- A form's own move (Rotom's, Necrozma's, Calyrex's) that finds no free slot is offered through
  the game's own "forget a move?" prompt on Red to Crystal.
- A Pokémon on a battle's first turn now takes its entry form at once on Red to Crystal
  (Wishiwashi schools as the battle starts, not at the end of the first turn).
- **Hidden abilities**: the new **Ability Patch** (EVO EXPRESS machine, FORMS tab) gives a Pokémon
  its species' hidden ability, and its own back when used again, on every game. It stays through
  evolution and form changes.
- **Ash-Greninja**: the new **Ash's Cap** (this mod's own item; EVO EXPRESS machine, FORMS tab)
  makes Battle Bond one Greninja's hidden ability for good. When it knocks a foe out and the
  battle goes on (not against a wild Pokémon), it becomes Ash-Greninja for the rest of the battle, and its Water Shuriken hits harder (20 power,
  always three hits). On every game. One more form slot (1287).
- **Water Shuriken** hits 2 to 5 times and strikes first on Red to Crystal, as on the other games
  (it was a single hit there).
- **The party screen says who an item is for** on Ruby to LeafGreen: picking a form item, the
  Ability Patch or Ash's Cap shows ABLE / NOT ABLE by each Pokémon, as a TM does.
- **The summary says how long a form lasts**: "5 DAYS LEFT" for a trimmed Furfrou or an unbound
  Hoopa, "WITH RESHIRAM" for a fused Pokémon, on every game.
- **The Pokédex FORMS page says how each changing form is reached** ("GRACIDEA", "HOLD RUSTED
  SWORD", "IN BATTLE", "IN SUMMER"), on every game. On Red, Blue and Yellow the page shows a
  sprite pack's pictures of the forms instead of a placeholder.
- The learnsets page and the Pokémon guides list each Pokémon's **hidden ability**.
- For other mods' screens: `exports.forms.usable(item, mon)` and `exports.forms.note(mon, short)`.
- Battle size factors for the 70 newer form pictures (`artHeightOf`), Ash-Greninja's among them.
- **Zen Mode** is a real ability on Ruby to LeafGreen too: Darmanitan's hidden ability, it takes
  Zen Mode at half HP.
- **Burmy's cloak** changes only for a Burmy that took part in the battle, as in the newer games,
  and on Red to Crystal too (a cave, a building or outdoors, by the map).
- The **Rotom Catalog** opens as a store's appliance catalogue page and the **Grooming Clippers** as a page of *LaFurfrou Magazine*: the choice under the cursor is featured large with its selling points, beside small pictures of all of them.
- The **Rotom Catalog** and the **Grooming Clippers** open a list to choose from (each appliance with its
  type and move), instead of stepping to the next form.
- Each effect has a **sound**, from the game's own sound effects.
- A form item that does nothing says **why** (night, frozen, a missing partner, a full party),
  and the Prison Bottle on Hoopa Unbound says how many days are left.
- **Form-change effects** on every game. Each change plays an
  effect of its own as the picture changes, in a battle and when an item changes a form outside
  one: Hoopa turns into a pink glowing silhouette that swells into Unbound, Aegislash swaps stance
  in one quick step, Wishiwashi's school gathers out of a blue glow, the fusions shake into white,
  Rotom flickers, Meloetta and Oricorio spin, Eiscue and Minior shatter, Giratina sinks into
  shadow, and a Plate, Memory, Drive or mask pulses in its colour. Outside a battle the game
  holds still until the change is done, with its line shown under the picture. On Red to Crystal
  the glow is a ball of light over the picture.

### Changed

- **OmniUI 0.5.2** (FireRed to Emerald): the type badges and Stat Hints follow its new battle
  cards: both of yours in doubles, beside each card where it stacks them, sized to the card on a
  phone. Its PC shows the **G-MAX** mark, and the PHYS / SPEC label on its move cards follows the
  Move Split option (a Fairy attack no longer reads as a status move).
- **Galar Rising:** a Dynamaxed Zygarde that turns Complete gets Complete Forme's extra HP, on top
  of the Dynamax (needs a Galar Rising that has its half of this).

## [1.22.4] - 2026-12-09

### Fixed

- **A wild Crabrawler below level 5 no longer stops the game** ("species 803 has no moves at level
  3"). Its moves from Scarlet / Violet start at Rock Smash (level 5), so it now starts with Bubble at
  level 1, as in Sun / Moon. On every game; every other Pokémon and form already had a level-1 move.

## [1.22.3] - 2026-12-05

### Added

- **[Evolutions search page](https://poooooby.github.io/national_dex_gen3/evolutions/):** search a
  Pokémon, item, move or method ("Razor Fang", "trade", "night") and see each evolution family and
  how every step happens, on FireRed to Emerald, Red to Yellow or Gold to Crystal. The learnsets
  page links to it.

### Fixed

- **Eevee on Red, Blue and Yellow** evolves into Espeon (by day) and Umbreon (at night) with high
  friendship, as on the other games. It couldn't before.

## [1.22.2] - 2026-12-05

### Fixed

- **Aipom on Red to Crystal** evolves into Ambipom when it levels up knowing Double Hit, as the
  Evolution Guide says. It wanted Bolt Strike instead.

## [1.22.1] - 2026-12-05

### Fixed

- **Held evolution items on Red, Blue and Yellow:** a Pokémon that levels up holding the item
  now evolves, as on the other games: Gligar holding a Razor Fang at night becomes Gliscor,
  Sneasel holding a Razor Claw at night becomes Weavile, Happiny holding an Oval Stone by day
  becomes Chansey, and the item is used up. Using the item on it still works too.

## [1.22.0] - 2026-12-05

### Added

- **Shedinja on Red to Crystal:** when Nincada evolves into Ninjask with a free party slot and a
  Poké Ball in the Bag, a Shedinja joins the party and the ball is used up, as in the newer
  games. Shedinja always has 1 HP there, however it was caught or raised.

### Changed

- **The player guides cover Red to Crystal:** where each item, TM and Exp. Candy is sold on Red,
  Blue, Yellow, Gold, Silver and Crystal (and which items are FireRed to Emerald only), the
  Linking Cord and "level up knowing a move" evolutions there, and which options apply to which
  games.

## [1.21.0] - 2026-12-03

### Added

- **`traitsOf` for other mods on Red to Crystal:** a Pokemon's nature (and the stats it raises and
  lowers), ability (with its name and short effect), gender, and on Red / Blue / Yellow its held
  item and Sp. Def, as WoobleDex's summary page shows them. WoobOS's summary reads it.

## [1.20.3] - 2026-11-25

### Fixed

- **Life Dew on Red to Crystal:** heals the user by a quarter of its HP again. Since 1.19.4 it
  played as a stand-in move there.

## [1.20.2] - 2026-11-24

### Fixed

- **FireRed to Emerald after the save editor:** a game started after the save editor had been
  opened in the same run was taken for the editor, and played without the new moves, the Bigger
  PC, the bigger bag, day and night, the vending machines and achievements until the game was
  restarted.

## [1.20.1] - 2026-11-24

### Changed

- **Mod Manager description:** it names every game WoobleDex covers, Red to Emerald, instead of
  FireRed to Emerald only.

## [1.20.0] - 2026-11-23

### Fixed

- **Cries on Red to Crystal:** Pokémon #152–386 play their own cry instead of borrowing one from
  a Pokémon the game has (Spinarak sounded like Staryu). On Gold, Silver and Crystal that is
  #252–386; #152–251 keep the game's own cries. Hisuian Qwilfish uses Qwilfish's.

## [1.19.6] - 2026-11-22

### Added

- **OmniUI** (FireRed to Emerald): with OmniUI's look on, the type badges and Stat Hints show on its
  battle cards (under a foe's, above yours) instead of disappearing with the game's own HP boxes, and
  its Summary gets a **Dynamax** tab: the Dynamax Level, the HP it gives and the G-Max Factor.

## [1.19.5] - 2026-11-22

### Added

- **Stat Hint Look** (FireRed to Emerald): **Smooth**, the default, draws the Stat Hints in small,
  sharp text at your screen's resolution, with or without WoobleView (it used to need WoobleView);
  **Pixel** keeps the game's pixel letters.

### Fixed

- The Stat Hints option's description: green for a rise and red for a drop, as they are drawn.

## [1.19.4] - 2026-11-22

### Fixed

- **Double battles:** effects that should reach both foes, the partner or everyone around now do.
  - Both foes: Supersweet Syrup lowers both foes' evasiveness; Frisk finds both foes' items;
    Anticipation and Forewarn read both foes' moves; Download adds up both foes' Defense and
    Sp. Def; one Intimidate sets off both foes' Adrenaline Orbs; Mirror Herb copies boosts from
    either foe; Matcha Gotcha hits both foes; Expanding Force hits both foes on Psychic Terrain.
  - The partner too: Sweet Veil, Flower Veil, Aroma Veil and Pastel Veil protect the partner (and
    Pastel Veil cures a poisoned partner as it comes in); Flower Gift raises the partner's Attack
    and Sp. Def in the sun; Life Dew heals the partner; Storm Drain draws a Water move aimed at
    another Pokemon to itself.
  - Everyone around: Cotton Down slows every other Pokemon on the field, not just the attacker.
  - Mind Blown costs half the user's HP once; in a double battle it used to cost half for every
    Pokemon it hit, so the user always fainted.
- **Anticipation** works: it never made its Pokemon shudder, in any battle.

## [1.19.3] - 2026-11-22

### Added

- **For other mods:** `exports.battle` lets a mod's own moves in the game's battles use WoobleDex's
  field: terrains, Gravity, entry hazards, Aurora Veil, moves that ignore abilities, and each
  move's Move Split class. Galar Rising's Max Moves and G-Max Moves use it.

### Changed

- **Sturdier exports:** the Dynamax functions answer a safe default instead of failing when a call
  goes wrong.

## [1.19.2] - 2026-11-22

### Changed

- **Less memory churn every frame, so fewer garbage-collection hitches:**
  - In the overworld, WoobleDex makes nothing a frame on any game, where it made 3-3.5 KB a frame.
  - In battle it makes 3.5-5 KB a frame less on Red, Gold and Emerald, and the Gen 9 animations
    4-5.5 KB less while they play.

- **The [Learnsets](https://poooooby.github.io/national_dex_gen3/learnsets/) page says where each move tutor
  is:** the town or building on FireRed / LeafGreen and Emerald, and the Battle Points the Battle
  Frontier's tutors ask.

## [1.19.1] - 2026-11-21

### Added

- **[Learnsets](https://poooooby.github.io/national_dex_gen3/learnsets/)**, a page to search any
  Pokémon, the originals and forms included, and see every move it learns: by level, TM or HM, move
  tutor and egg, with each move's type, power, physical or special, and what it does. Switches match
  the Modern Moves and Move Split options, and every Pokémon has a link to share.

### Changed

- **The move guide explains physical and special:** how the original games decide it, what the
  **Move Split** option changes, and the 54 original moves that change with it (Shadow Ball,
  Crunch, Fire Punch...).

### Fixed

- **Learnsets come from the newest game for every Pokémon.** Pokémon whose newest moves are from
  Brilliant Diamond / Shining Pearl (Bidoof, Burmy, Wormadam, Glameow, Chatot, Carnivine and their
  evolutions) learned Ultra Sun / Ultra Moon's moves instead; so did Pidgey, Rattata, Spearow,
  Ledyba, Skitty, Spinda, Kecleon and Clamperl's families with **Modern Moves** on.

## [1.19.0] - 2026-11-20

### Added

- **The Gen 9 Move Animation Project's animations on Red, Blue, Yellow, Gold, Silver and Crystal**:
  the same animations as FireRed to Emerald, with their sounds, sized for the Game Boy screen. Every
  newer move and every original move the project animates plays its animation, and so do being
  poisoned, burned, asleep or confused (and, on Gold, Silver and Crystal, the sandstorm and Leech
  Seed's drain). Fly, Dig and the other two-turn moves keep the game's own first turn. Bide, Curse,
  Transform, Substitute and Beat Up keep the game's animations. Both battle layouts are covered.

### Changed

- **The Gen 9 Move Animation Project's own sounds on FireRed to Emerald too.** Its animations used to
  play the game's own sound for an original move, but those sounds were made for the game's
  animations and often got cut short: Dragon Breath's was all but silent. Every animation now plays
  the sounds made for it.

### Fixed

- **Moves used on oneself move their user again** in the Gen 9 Move Animation Project's animations:
  Meditate, Agility, Bulk Up, Dragon Dance, Minimize, Withdraw, Work Up and about 30 others left
  their user standing still. **Future Sight and the other animations that darken the screen** now
  do.

## [1.18.0] - 2026-11-19

### Added

- **Battle animations from the Gen 9 Move Animation Project** (https://eeveeexpo.com/resources/1480/)
  on FireRed, LeafGreen, Ruby, Sapphire and Emerald: every move the project animates now plays its
  animation in battle, with its own effects, backgrounds and sounds, sized for the Gen 3 screen.
  That is all 419 newer moves (Axe Kick, Make It Rain, Tera Starstorm...) and 344 of the original
  moves (Thunderbolt, Surf, Hyper Beam...), plus being poisoned, burned, asleep, paralyzed, frozen,
  confused, in love or cursed, rain, sun, sandstorm, hail, Leech Seed's drain, Focus Punch's
  tightening and Fire Spin, Whirlpool, Clamp and Sand Tomb's turns. An original move only plays the
  animation the project made for that very move; the others keep the game's own. A foe's move plays the version made for the foe's side;
  two-turn moves charge with their own charging animation (Fly, Dig, Dive and Bounce keep the
  game's own first turn). Contests, Curse, Bide, Transform and Substitute keep the game's animations. Credited in
  CREDITS.md and the README. The pictures ship as ten 256-colour sheets and the sounds as one file,
  rather than hundreds of loose files; each battle readies its moves' sounds while it starts, so a
  sound's first play doesn't stall the animation.

### Removed

- The pixelfx effects that 20 newer moves used: the Gen 9 Move Animation Project animates them now.
  On Red, Blue, Yellow, Gold, Silver and Crystal those 18 moves go back to the animation they
  borrow.

## [1.17.0] - 2026-11-19

### Added

- **Move Split on FireRed, LeafGreen, Ruby, Sapphire and Emerald** (option, off): a move is
  physical or special by the move itself, as in today's games (Shadow Ball and Moonblast special;
  Crunch, Shadow Claw and Fire Punch physical), instead of by its type. It covers the damage, burn,
  Reflect and Light Screen, what Counter and Mirror Coat answer, and the newer moves' and
  abilities' own checks, the newer held items (Choice Specs, Muscle Band, Wise Glasses, the
  Kee, Maranga, Jaboca and Rowap Berries) and Doom Desire. Link battles keep the game's own rule,
  so both players' games agree. Red to Crystal already had it; one setting covers every game.
- **EV-lowering berries on FireRed, LeafGreen, Ruby and Sapphire:** Pomeg, Kelpsy, Qualot, Hondew,
  Grepa and Tamato, used from the Bag, lower one stat's EVs by 10 and raise friendship, as Emerald
  and today's games do. Before, these games said they had no effect.
- **Measured sprite heights for other mods** (`artHeightOf`, `artHeights`), on every game: how tall
  each WoobleSprite front picture really stands, in metres, for a Pokédex height chart (the
  same measurements WoobleView sizes battles by).

### Changed

- **A shorter README**: short feature bullets that link to the player guides for the details.
  The moves guide shows each move's class with Move Split on.

## [1.16.0] - 2026-11-17

### Added

- **Bigger Bag** (option, on): room for all the new items, on every game. FireRed to Emerald's
  Items pocket holds 300 different items, Key Items 60, Poké Balls 30 and Berries 60; Red to
  Crystal's Bag holds 300 (Gold, Silver and Crystal: Key Items 60, Balls 30); the PC stores 300
  kinds of items everywhere. Turning it off never loses an item.

## [1.15.3] - 2026-11-17

### Fixed

- **Modern Moves teaches moves at today's levels.** The game's own Pokémon only gained moves newer
  than their game, so a move they already knew how to learn stayed at its old level: a starter
  Squirtle had no Water Gun until level 13 in FireRed (8 in Red, 15 in Gold), where today it
  learns it at 3. Every move from today's list the game can do is now learned at today's level
  when that is earlier, and moves today's games added for them (like Squirtle's Rapid Spin) are
  learned too. Their own moves are never learned later than before. A Pokémon you already have can
  pick up a move it skipped at the Move Reminder.

## [1.15.2] - 2026-11-17

### Added

- **A WOOBLEDEX row in the OPTIONS menu**, on every game. It opens WoobleDex's settings straight
  away, with each one's description, instead of going through MODS; B returns to OPTIONS.

## [1.15.1] - 2026-11-17

### Changed

- **Stat Hints wait for the move.** A tag used to appear the moment a move was chosen, before its
  animation and text had played. Now it appears once the move that caused it has finished
  playing, so you see Swords Dance, read "Attack sharply rose!", and then get ATK 2x. On Red to
  Crystal too.

### Fixed

- **Type badges and Stat Hints on high-DPI screens (most Android phones).** The badges sat far off
  to the right of the foe's box and on top of yours, and the foe's tags dropped down by your
  Pokémon. They now sit beside their boxes at any screen density.

## [1.15.0] - 2026-11-16

### Changed

- **Type badges and Stat Hints follow Facets' battle boxes.** With one of Facets' BATTLE UI box
  sets (XY, DP, HGSS, BW and the rest) the badges and tags go by that set's own box, row by row,
  so they no longer sit on a box that is wider, taller or slanted (DP's arrow, HGSS's sides); in
  doubles they also keep clear of the partner's box, which some sets make taller. On Red to
  Crystal the same holds for Facets' boxes in wide battles (on Red they were missing there, since
  Facets hides the game's own boxes). The game's own boxes, and sets that only recolour them, keep
  exactly the places they had.

### Fixed

- **Phantom Force, Shadow Force and Geomancy on Gold, Silver and Crystal** with gen1recomp 0.4.6
  or later: their charge turn ("vanished instantly!", "is absorbing power!") stopped the battle
  with an error. They work again, on older engines too.

## [1.14.0] - 2026-11-16

### Added

- **Stat Hints, every game** (option **Stat Hints**, on by default): small tags by each battle HP
  box name every stat a Pokémon has raised or lowered and what it multiplies by, as a decimal
  ("ATK 2x", "SPA 0.5x", "ACC 1.33x"), green for a rise and red for a drop. They are read from the
  battle each time the box is drawn, so they follow every move: two Swords Dances read ATK 3x, a
  Growl after it ATK 2.5x. The foe's sit under its box, yours beside your box; in doubles each
  Pokémon's keep to its own box's rows and never cover another box or tag, even with seven
  changes. On FireRed to Emerald with WoobleView 0.8.6 or later they are drawn at the window's
  full resolution in a smooth font and follow Fill Screen's layout (portrait included); without
  it, and on Red to Crystal, they are drawn on the game's own pixels.

## [1.13.0] - 2026-11-16

### Fixed

- **Terrains, every game:** Rest fails on a grounded Pokémon on Electric or Misty Terrain, Yawn
  fails on one the terrain keeps awake, and Nature Power calls the terrain's move (Thunderbolt,
  Energy Ball, Moonblast, Psychic).
- **Terrains on FireRed to Emerald:** a Pokémon made drowsy before Electric or Misty Terrain came
  up no longer falls asleep on it, Effect Spore and the like can't pass on a status the terrain
  blocks, a Terrain Extender makes a terrain last 8 turns, an Air Balloon holder floats above
  it, and the "...disappeared from the battlefield" message shows when a terrain runs out.
  Secret Power's added effect (paralysis, sleep, lower Sp. Atk, lower Speed) and Camouflage's
  type (Electric, Grass, Fairy, Psychic) follow the terrain, as on Red to Crystal.
- **FireRed to Emerald:** Infestation, Snap Trap, Thunder Cage and Magma Storm no longer stop the
  battle when they trap; Play Nice, Defog, Purify, Topsy-Turvy and Miracle Eye no longer always
  miss; Good as Gold, Queenly Majesty, Dazzling and Armor Tail only stop moves aimed at their
  holder (the foe's own Swords Dance or Protect works again); Electromorphosis and Wind Power's
  charge wears off like Charge's.
- **Red to Crystal abilities:** Flash Fire powers up only after taking in a Fire move;
  Electromorphosis and Wind Power charge only when hit; Slow Start ends after five turns; Cotton
  Down slows the attacker, not its holder; Anger Point needs a critical hit; Weak Armor only
  physical hits; Stamina, Thermal Exchange, Seed Sower, Moxie, Simple, Stench, Poison Touch,
  Hydration, Dry Skin and Solar Power (in the sun) now act; Rivalry applies one factor by gender;
  Fluffy halves only contact moves; Tangled Feet only when confused. Poison, burn and Leech Seed
  damage now respect Magic Guard, Poison Heal (which heals only while poisoned), Heatproof,
  Liquid Ooze, Big Root and Heal Block. Rest fails on Insomnia, Vital Spirit, Comatose and the
  like, and a held Chesto, Lum, Mint or MiracleBerry wakes the Pokémon right after it. Own Tempo
  and Safeguard stop Confuse Ray, Supersonic and Thrash / Outrage's confusion, and Persim and Lum
  Berry cure confusion at once (on Gold they never did). Inner Focus, Shield Dust and Covert
  Cloak stop the flinch from Headbutt, Bite and King's Rock, and Steadfast's Speed rises when a
  flinch stands. Absorb, Mega Drain, Giga Drain, Leech Life and Dream Eater meet Liquid Ooze, Big
  Root and Heal Block. Shadow Tag, Arena Trap, Magnet Pull, Ingrain, Block and the other traps
  stop you running from a wild battle (Run Away and Ghost types still can). On Gold, Silver and
  Crystal, Spikes skip Levitate, Air Balloon, Magnet Rise, Heavy-Duty Boots and Magic Guard and
  stack to three layers, and the sandstorm spares Overcoat, Magic Guard, Safety Goggles and the
  sand abilities; Cloud Nine, Air Lock and Utility Umbrella take back their own rain and sun boosts.
  Skill Link and Loaded Dice reach the games' own 2-5 hit moves (Fury Attack, Pin Missile...).
  Unseen Fist punches through Gold's own Protect and Detect, and Infiltrator gets past a
  Substitute and Gold's own Reflect and Light Screen. Suction Cups, Guard Dog and Ingrain hold on
  against Gold's own Roar and Whirlwind, and Light Clay stretches Gold's own Reflect and Light
  Screen to 8 turns. On Red, Blue and Yellow, Wrap's follow-up hits and Bide's release meet
  Sturdy, Focus Sash, Disguise and Rocky Helmet. Rattled reacts to Bug, Ghost and Dark hits and
  to Intimidate. Hadron Engine and Orichalcum Pulse boost only while their Electric Terrain or sun
  lasts.
- **Held items on FireRed to Emerald:** Light Clay, the weather rocks, Safety Goggles in a
  sandstorm or hail, Ring Target, Iron Ball against Ground moves, Covert Cloak, Protective Pads,
  Big Root, Float Stone and Loaded Dice now work, and Utility Umbrella in rain or sun. The
  newer draining moves heal through Big Root, hurt on Liquid Ooze, and their added effects
  respect Serene Grace, Shield Dust and Covert Cloak.
- **Abilities that keep a status off, FireRed to Emerald:** Comatose, Purifying Salt, Leaf Guard
  (in the sun), Sweet Veil and Flower Veil also stop Yawn, Toxic Spikes, Flame and Toxic Orb and
  the statuses abilities pass on (Static, Effect Spore...); Overcoat and Safety Goggles keep
  Effect Spore off.
- **More abilities on FireRed to Emerald:** Full Metal Body, Big Pecks, Mind's Eye and Flower Veil
  stop a move's sure stat drop too (Icy Wind); Unburden works for the Pokémon that starts the
  battle; a busted Disguise or broken Ice Face stays that way after a switch; Triage and Gale
  Wings change who moves first; with Tailwind, Trick Room or a Speed item in play the turn order
  keeps Swift Swim, Chlorophyll, badge boosts, Macho Brace and Quick Claw; Sheer Force cancels
  Life Orb's recoil and covers sure added effects (Flame Charge); Infiltrator goes through
  Aurora Veil; Guard Dog can't be forced out by Roar, Whirlwind or Dragon Tail; Tailwind raises
  Wind Rider's Attack and charges Wind Power; Bulletproof stops Rock Blast and Syrup Bomb.
- **Abilities that can't be taken away, FireRed to Emerald:** Gastro Acid, Worry Seed, Simple Beam,
  Entrainment, Doodle, Core Enforcer, Skill Swap, Role Play, Trace, Mummy and Wandering Spirit
  leave Comatose, Disguise, Multitype, Stance Change and the other permanent abilities alone, and
  an Ability Shield protects its holder; Mold Breaker gets through Disguise and Ice Face, and
  Neutralizing Gas quiets Shadow Shield, Prism Armor and Full Metal Body.
- **Moves on FireRed to Emerald:** Freeze-Dry is super effective on Water; Noble Roar, Tearful
  Look, Confide, Eerie Impulse, Spicy Extract, the Split and Swap moves, Reflect Type and
  Electrify stop at Protect and can miss a Pokémon that flew or dug; Judgment takes its Plate's
  type, Raging Bull its Paldean Tauros breed's and Ivy Cudgel Ogerpon's mask's; Aurora Veil doesn't
  stack with Reflect or Light Screen, and Brick Break, Psychic Fangs and Raging Bull shatter it;
  Lunar Dance restores PP, and Healing Wish and Lunar Dance wait for a Pokémon that needs them;
  Gravity keeps Fly, Bounce, Jump Kick, High Jump Kick, Splash and Flying Press off; Freeze Shock,
  Ice Burn and Electro Shot lose Sky Attack's high critical-hit ratio and charge with their own
  words (Solar Blade too), and Snipe Shot and Dire Claw land critical hits more often; Blood Moon
  can't be used twice in a row; Roost takes away the Flying type for the rest of the turn; Copycat
  copies the last move anyone used (it acted as Mirror Move); Chilly Reception from the last Pokémon
  still brings the weather; Double Iron Bash can flinch; Axe Kick's miss costs half the user's HP;
  Obstruct and Silk Trap let status moves through; Octolock ends when its user leaves; Flare Blitz,
  Scald and the other fiery moves thaw a frozen user; Sunsteel Strike, Moongeist Beam and Photon
  Geyser ignore abilities, and Photon Geyser uses the higher of Attack and Sp. Atk; Avalanche
  doubles after its user is hit; Snowscape, Chilly Reception and Snow Warning bring snow (no
  chip damage, and Ice types take less from physical hits) where they brought hail.

## [1.12.1] - 2026-11-14

### Fixed

- **Save editor on Red to Crystal:** forms are listed by name with their base's number
  ("VULPIX (ALOLAN) #037"), as on the Gen 3 games, instead of looking like a second Vulpix with
  a number in the twenty-thousands.

## [1.12.0] - 2026-11-14

### Added

- **Achievements, with Recomp Achievements installed:** 33 of WoobleDex's own on every game,
  each with its progress shown. Catch all 1025, see all 1025, or catch all 1025 and every form;
  catch 100, 250, 500 and 750 species; complete each generation; collect the 27 starters, the
  Legendaries, the Mythicals, the Ultra Beasts, the Paradox, fossil and baby Pokémon; catch the
  Alolan, Galarian, Hisuian and Paldean forms (and all 57); Eevee's evolutions, Alcremie's
  creams, Rotom's appliances, the Lycanroc and Oricorio forms. Counted from the Pokédex, so a
  save's earlier catches are credited when it loads.

## [1.11.2] - 2026-11-14

### Added

- **For other mods (API 3):** `registerOwned(session)` runs Register Owned as the game's Pokedex does
  when it opens, and `formLabel(slot)` gives a form's name as the FORMS page shows it, for a mod
  whose Pokedex opens in the game's place (WoobOS).

## [1.11.1] - 2026-11-13

### Changed

- **Day & Night:** nights are a little darker (about 15% dimmer, with deeper shadows), on the
  Generation 3 games and in Red, Blue and Yellow.

## [1.11.0] - 2026-11-13

### Added

- **Red, Blue and Yellow get everything from Generations 2 to 9, and Gold, Silver and Crystal
  everything from Generations 3 to 9, with today's rules,** as the Generation 3 games have:
  - **Every newer move is real** with its modern effect: weather and terrains, Protect and its
    kin, entry hazards, screens, Trick Room, switching moves, trapping, two-turn moves, variable
    power (Rage Fist, Eruption, Gyro Ball...), item moves. Only the ten moves that need a partner
    in a double battle keep a stand-in.
  - **Abilities** for every Pokémon, picked from its species' own and kept for good.
  - **Natures** on both games, raising one stat and lowering another.
  - **Red, Blue and Yellow:** Gold's held items (give and take with ITEM on the party menu, sold
    at the Celadon Dept. Store 4F), gender by Gold's rule shown in battle, and breeding through
    the Day Care Lady in the Route 5 Day Care.
  - **The summary** shows nature, ability and (Red, Blue, Yellow) held item.
- **Move Split** option for Red to Crystal (off by default): physical or special by the move, as
  in today's games.
- **Today's held items on every game:** 138 newer ones on FireRed to Emerald (Choice Scarf and
  Specs, Life Orb, Focus Sash, Assault Vest, Eviolite, Rocky Helmet, Air Balloon, Weakness
  Policy, Heavy-Duty Boots, the Plates and Gems, the type-resist berries, Booster Energy...), and
  every held item from Gold's to today's on Red to Crystal, with Exp. Share, Lucky Egg, Macho
  Brace, the Power items, Soothe Bell and the incenses outside battle. A third vending machine,
  **HELD EXPRESS**, sells them beside EVO EXPRESS on every game.
- **Red, Blue and Yellow:**
  - the **Modern Rules** option (on by default): no 1-in-256 misses, a working Focus Energy, a
    Hyper Beam that always rests, foes that use up PP, and today's critical hits (1 in 24, 1.5x);
  - a **Sp. Def** for every Pokémon, worked out from its species: the SPECIAL is its Sp. Atk;
  - **shiny Pokémon** (Gold's rule) sparkle as they come out and wear a star on the summary;
  - today's whole type chart: Ghost hits Psychic, Bug and Poison no longer beat each other.

### Changed

- Red to Crystal have all 114 new TMs (TM51-TM164), the same as the Generation 3 games.
- **Only Rage Fist evolves Primeape** into Annihilape, on every game: uses of Rage no longer
  count towards the 20 (Red to Crystal have Rage Fist too now).
- Gold, Silver and Crystal's summary and Pack describe every newer move and held item in the
  games' own style.

- **FireRed, LeafGreen, Ruby, Sapphire and Emerald: every newer ability does what it does today.**
  The 126 that were still the closest Gen 3 ability are real now: Mold Breaker, Teravolt and
  Turboblaze, Neutralizing Gas, Magic Guard, Overcoat, Unaware, Sheer Force, Skill Link, Contrary,
  Simple, Disguise, Ice Face, Stance Change, Schooling, Shields Down, Zero to Hero, the four
  Surges, Orichalcum Pulse, Hadron Engine, the Ruin four, the auras, Unburden, Gluttony, Ripen,
  Cheek Pouch, Cud Chew, Klutz, Unnerve, Dancer, Wimp Out, Emergency Exit, Innards Out, Mummy,
  Wandering Spirit, Pickpocket, Magician, Corrosion, Good as Gold, the priority blockers and the
  rest. Only the twelve that need a partner beside you or act on nothing these games have keep
  their Gen 3 stand-in.
- **Red to Crystal: the partner abilities are swapped for a working one** (Battery is Static,
  Power Spot is Rocky Payload, Friend Guard is Shell Armor, Plus is Lightning Rod, Commander is
  Storm Drain...): they used to boost the holder itself or do nothing.
- **Red to Crystal: nearly every ability does what it does today,** the ~140 that were only a
  name before among them: Clear Body, Mold Breaker, Unaware, Magic Guard, Neutralizing Gas,
  Protean, Magic Bounce, Disguise, Stance Change, Trace, Download, Shadow Tag, the Ruin four,
  Protosynthesis and Quark Drive (with Booster Energy), Sniper, Skill Link, Pressure and the
  rest. Only the partner abilities and a few with nothing to act on in these battles stay names.

### Fixed

- Protosynthesis and Quark Drive's descriptions and the README no longer say Booster Energy does
  nothing: it starts them on every game.
- Gold, Silver and Crystal: the new Pokémon keep their colours (two taken from their picture)
  while a move animation plays, instead of turning grey.
- Red to Crystal: Leaf Guard works only in the sun, Surge Surfer and Grass Pelt only on their
  terrain (they were always on); Compound Eyes, Victory Star and Hustle change accuracy, and
  Regenerator heals as its Pokémon switches out.

## [1.10.1] - 2026-11-13

### Changed

- On Red to Crystal the type badges sit beside each HP box, as on the Gen 3 games: to the right
  of the foe's name and HP bar, to the left of yours, a second type under the first. They used
  to sit in the gap between the two boxes.

### Fixed

- **Primeape evolves into Annihilape after using Rage Fist 20 times** (from level 35, on its
  next level-up). Only Rage was counted, a stand-in from before WoobleDex had Rage Fist; uses of
  Rage still count towards the 20. On Red to Crystal, which have no Rage Fist, Rage is the move.
- On Red, Blue and Yellow the type badges stay beside the HP boxes when the battle is scaled to
  fill the window (gen3-hd-sprites' Battle Fit). They used to drift up, over the foe's HP bar and
  above your box.

## [1.10.0] - 2026-11-13

### Added

- **Battle and stats mods made for the original National Dex can read WoobleDex** on Red, Blue,
  Yellow, Gold, Silver and Crystal. They get the same answers about Pokémon, moves, abilities,
  items and evolutions: moves with their flags, abilities described as data, items with their
  facts, and every species' stats, abilities, EV yield and full learnsets. Those mods still ask
  for the original by name, so they run on WoobleDex once they also accept it.

### Changed

- On Gold, Silver and Crystal the evolution items have item numbers of their own, so they no
  longer take numbers another mod has fixed for its own items.

## [1.9.0] - 2026-11-12

### Added

- **Red, Blue, Yellow, Gold, Silver and Crystal.** WoobleDex now runs on the Generation 1 and 2
  games too, with every Pokémon the game lacks (#152–1025 on Red / Blue / Yellow, #252–1025 on
  Gold / Silver / Crystal) and the 128 alternate forms:
  - their stats, modern typing, level-up and TM moves, Pokédex entries fitted to each game's
    page, party icons and cries (their own for #387 on, a similar Pokémon's for the rest), and a
    grey "?" picture until a sprite mod draws them (`setArtProvider` works there as on Gen 3);
  - Fairy on both games and Dark and Steel on Red / Blue / Yellow, with today's matchups, and
    the originals' modern typing (Magnemite Electric / Steel, Clefairy Fairy, Bite Dark);
  - 182 (Red) and 172 (Gold) newer moves that run on the game's own battle code, each with the
    animation of a similar move; the rest are swapped for the closest move the game has;
  - evolutions of every kind, including the originals' newer ones (Golbat into Crobat on Red,
    Eevee into Leafeon / Glaceon / Sylveon), a hidden friendship on Red / Blue / Yellow, and the
    evolution items each game lacks, sold at the Celadon Dept. Store 4F (Red / Blue / Yellow)
    and the Goldenrod Dept. Store 4F (Gold / Silver / Crystal); with no held items in Red /
    Blue / Yellow, trade and held items are used like stones there;
  - the Pokédex to #1025 in four digits, forms counting their base;
  - the same exports as on Gen 3 (listSpecies, evolutionsOf, setArtProvider, ...), so
    WoobleSpawns spawns them there.
  The original National Dex mod and WoobleDex can't run together on these games; with both on,
  WoobleDex steps aside.
- **Gen 3 extras on Red to Crystal:** the Linking Cord (a trade evolution on the spot; in Gold,
  Silver and Crystal a held trade item is needed and used up), Modern Moves (the game's own
  Pokémon learn their newer moves, while the option is on), Register Owned, and Day & Night on
  Red / Blue / Yellow by the device's clock (Gold / Silver / Crystal keep their own). Each is an
  option shared with the Gen 3 games.
- **More Gen 3 extras on Red to Crystal:**
  - 43 new TMs (the Gen 3 TMs whose move runs there, same numbers: TM74 Zen Headbutt), taught by
    the game's own TM code with ABLE / NOT ABLE, sold at Celadon Dept. Store 2F / Goldenrod
    Dept. Store 5F; Gold's TM pocket grows to hold them, sorted between TM50 and HM01;
  - Exp. Candies XS to XL through each game's Rare Candy flow (stats, every move of the levels
    gained, evolution), sold with the vitamins (Celadon 5F / Goldenrod 4F), and
    `exports.expCandies` on these games too;
  - Type Badges by the battle HP boxes (a foe's under its box, yours over your name);
  - Bigger PC: 40 boxes; the boxes past the game's 12 / 14 are written to the mod's part of the
    save, so the save stays a normal one without the mod or the option.
- **The last Gen 3 extras on Red to Crystal:**
  - new move mechanics: the 88 newer moves described completely as data (stat changes on either
    side, a status or flinch chance, drain, recoil, healing: Close Combat, Fire Fang, Nasty Plot,
    Shell Smash, Draining Kiss, Flare Blitz...) are real moves there too, on each game's own
    effect helpers and texts, instead of stand-ins (270 newer moves on Red, 260 on Gold);
  - 18 of them play their own pixelfx effects (Aura Sphere, Night Slash, Flash Cannon...), timed
    by an animation of the game's own;
  - the Pokédex FORMS page: after an entry's last page on Red, the third PAGE on Gold;
  - the EVO EXPRESS and TM EXPRESS vending machines in the Celadon / Goldenrod Dept. Stores, the
    Gen 3 machines' screen, which now sell the evolution items and the new TMs instead of the
    Marts.

### Fixed

- **Day & Night no longer tints another game** after a Gen 3 game in the same run: its renderer
  wraps are installed once and grade only the games the running copy was installed for.
- **The clock and Lycanroc tests** set the clock option they test instead of reading the
  player's own setting; the Gen 1/2 evolution test allows for the dusk hour (19:00-20:00).

## [1.8.1] - 2026-11-09

### Changed

- **Syrup Bomb looks like a bomb**: it lobs a blob that splats over the foe (Sludge's animation)
  instead of Giga Drain's, which drew energy out of the foe rather than hitting it.
- **Infestation swarms the foe** (Sand Tomb's animation) instead of biting and draining it with
  Leech Life's: it traps, it doesn't drain.

## [1.8.0] - 2026-11-05

### Added

- **Type badges beside the battle HP boxes** (option Type Badges, on by default): a small
  badge for each of a Pokémon's types, to the right of the foe's box and to the left of yours.
  They show the battler's current types (Soak, Roost, Transform, Forest's Curse), ride along as
  the boxes slide in and bounce, work in doubles, and move with WoobleView's Fill Screen.

## [1.7.0] - 2026-11-02

### Added

- **20 newer moves get animations drawn for them** with pixelfx's effects
  (https://github.com/patch-gg/pixelfx, MIT), recoloured for their type, where expansion's own
  needs graphics no Gen 3 game has: Dragon Pulse, Flash Cannon and Charge Beam fire a beam; Aura
  Sphere, Focus Blast and Energy Ball an orb that bursts; Dark Pulse, Hex, Stone Edge, Bulldoze,
  Hurricane, Bolt Strike, Icicle Crash, Ice Shard, Night Slash, Shadow Claw, Gunk Shot, Lava
  Plume, Mystical Fire and Giga Impact their own effect. Before, each borrowed a Gen 3 move's.

## [1.6.3] - 2026-11-01

### Added

- **`exports.moveRule(idOrNum)`**: the rule a newer move runs by ("HEX", "STEALTH_ROCK",
  "TRICK_ROOM" ...) and its hit count, for a mod that runs moves outside the engine's battle
  (Galar Rising's raids).

### Fixed

- **A battle with no turn number turned every move Electric.** The Electrify and Ion Deluge check
  matched an unset mark against an unset turn; it now needs both. The engine's own battles always
  have a turn number, so only another mod's battle (Galar Rising's raids) was affected.

## [1.6.2] - 2026-10-31

### Fixed

- **The Exp. Candies and the Dynamax items are named in capitals**, like every other item in the
  Bag (EXP. CANDY XS, DYNAMAX CANDY, MAX MUSHROOMS, MAX HONEY; the Dynamax Crystal is DYNAMAX
  CRYSTL, to fit the games' 14-letter item names).

## [1.6.1] - 2026-10-31

### Added

- **The vending machines sell by Gym Badges.** Each evolution item and TM unlocks with the badges
  it matches in the newest game that has them (Scarlet / Violet, else Sword / Shield or Legends:
  Arceus): Ice Fang, Stealth Rock and Tailwind from the start, Dusk Stone at 2, Protector and Volt
  Switch at 3, Razor Claw at 4, post-game finds like Scald, Close Combat and Metal Alloy at 8.
  Items the player can't buy yet stay on the machine, faded, with the badges they need.

## [1.6.0] - 2026-10-31

### Added

- **Vending machines.** Two touch-screen machines: EVO EXPRESS sells all 39 evolution items, TM
  EXPRESS all 114 new TMs. In FireRed and LeafGreen they stand in the Celadon Dept. Store (EVO
  EXPRESS on 4F, TM EXPRESS on 2F); in Ruby, Sapphire and Emerald in the Lilycove Dept. Store
  (EVO EXPRESS on 2F, TM EXPRESS on 4F). Browse by tab (TMs by move type), read each item's
  description and a TM's type, power, accuracy and PP, choose how many, and buy. Buttons alone work (the D-pad reaches the tabs), and
  so do touch and the mouse. The screen fills the window: more columns on a wide screen, the card
  under the items and more rows on a phone held upright. The screen boots up with a W logo first;
  any button or a tap skips it.

### Changed

- **The evolution items and the new TMs are sold by the vending machines only.** They're no
  longer in the Celadon Dept. Store's counters or the Six Island Mart (FireRed / LeafGreen), or the
  Lilycove, Mossdeep, Sootopolis and Ever Grande Marts (Ruby / Sapphire / Emerald). Dynamax Candy,
  Max Mushrooms and Max Honey stay beside the vitamins (Celadon 5F, Lilycove).

- **The mod is called WoobleDex** (it was National Dex Gen 3): its name in the mods list, the
  README and the player guides. Its id stays `national_dex_gen3`, so it updates in place and saves,
  settings, Bigger PC boxes, Dynamax marks and every mod that depends on it are untouched.

## [1.5.5] - 2026-10-29

### Added

- **Other mods can follow the Clock Source setting.** National Dex Gen 3 now shares it with other
  mods, so their daily features turn over on the same clock as its day and night. Galar Rising's
  dens use it: with Clock Source set to Device, they reset at your device's midnight.

## [1.5.4] - 2026-10-29

### Fixed

- **Weather now affects the newer moves the way it should** (the Gen 3 battle engine only knew
  its own: Thunder, Solar Beam...):
  - Hurricane, Bleakwind Storm, Wildbolt Storm and Sandsear Storm never miss in rain; Hurricane's
    accuracy drops to 50% in sun.
  - Solar Blade needs no charging turn in sun, and is halved in rain, sandstorm and hail as Solar
    Beam is; Electro Shot needs no charging turn in rain.
  - Hydro Steam is 1.5x stronger in sun instead of halved like other Water moves.
- **Weather checks agree with the engine's**: Aurora Veil, Shore Up's extra healing in a
  sandstorm, Protosynthesis, Snow Cloak, Sand Force, Leaf Guard and the weather speed abilities now
  read the battle's weather the engine's way, so Cloud Nine and Air Lock switch them off, and the
  engine's other names for a weather (SNOWY for hail, DOWNPOUR for rain) count.

## [1.5.3] - 2026-10-28

### Fixed

- **Flower Trick always missed**, and so did the other newer attacks that never miss: Clear Smog,
  Hyperspace Hole, Hyperspace Fury, Tachyon Cutter and Trump Card. They are stored with accuracy 0
  ("never misses"), but the Gen 3 battle engine skips the accuracy roll only for its own
  always-hit effect (Swift's) and read 0 as a 0% chance. The battle's accuracy hook now lets them
  hit (still not a Pokemon in the middle of Fly or Dig, as with Swift). Flower Trick is a critical
  hit every time, as before: in game, 10 uses, 10 hits, 10 critical hits.

## [1.5.2] - 2026-10-28

### Fixed

- **Event Distributions could not hand out any gift** ("Modified species data: delivery
  blocked."): it checks that a species' data matches the ROM before delivering, and this mod wrote
  a Safari Zone flee rate into the species data of every cart species that is not a Safari native
  (387 of 411 in FireRed). The rate is now given when a Safari battle starts (a wrap of
  `Rules.safari.newState`) and the cart's species data stays exactly as the ROM has it; Safari
  battles behave the same. `tests/cart_untouched_test.lua` checks every cart species on each game.
- `tests/linking_cord_test.lua` had shipped inside the 1.5.0 and 1.5.1 downloads; tests stay out of
  the package again.

## [1.5.1] - 2026-10-28

### Changed

- **The Linking Cord stands in for any trade**, a held-item one too: used on a Pokemon holding
  its trade item (Porygon2 + Dubious Disc, Onix + Metal Coat, Rhydon + Protector, Seadra + Dragon
  Scale...) it evolves, and the held item is used up as the trade uses it. The wrong item, or none,
  does nothing. An override of the native EVO_TRADE_ITEM method; real trades are unchanged.

## [1.5.0] - 2026-10-28

### Added

- **Linking Cord** (Legends: Arceus's, item 938, ₽2100, Bag icon from the Gen 9 Pack): used on
  a Pokemon that evolves by a plain trade (Kadabra, Machoke, Graveler, Haunter; Boldore, Gurdurr,
  Phantump, Pumpkaboo, Alolan Graveler) it evolves at once; not a stand-in for a held-item trade.
  Sold beside the stones (Celadon Dept. Store 4F, Lilycove Dept. Store). An override of the
  native EVO_TRADE method (evolution_methods), so trades still work and rows stay numeric.

### Fixed

- **This mod's stones and other used evolution items could not be used from the Bag**: the Bag
  only knows an item is used on a Pokemon by its `fieldUse` (or "STONE" in a cart item's name),
  and these were registered without one, so Dawn / Dusk / Shiny / Ice Stone, the apples, armors,
  pots, teacups, scrolls, Galarica items, Black Augurite, Metal Alloy and Peat Block offered no
  USE on the party. They now register `fieldUse = "evo"` (held items are unchanged).

## [1.4.2] - 2026-10-28

### Fixed

- The mod reports the version it was released as (manifest.json was left at 1.4.0 in 1.4.1's
  source).

## [1.4.1] - 2026-10-28

### Fixed

- **Regional forms took over their base species again** on the gen1recomp update of Oct 23:
  the engine's schema module now requires a Gen 2 module (src.core.gen2.Phone, for Gen 2 phone
  contacts), which a mod's require refuses on a Gen 3 game, so the form-safe copy of the species
  write failed to build and the stock write ran. Picking Rattata in the save editor gave an
  Alolan Rattata (also Raticate, Meowth, Vulpix...), and in game a form could take its base's
  National number. The copy now gets a stand-in for another generation's engine modules (never
  used by the Gen 3 writes; it errors if anything reads it).

## [1.4.0] - 2026-10-27

### Added

- **Dynamax marks** (Sword / Shield's): every Pokemon now has a **Dynamax Level** (0-10) and can
  carry the **Gigantamax Factor**, kept on the Pokemon (saved with it, through the PC and evolution;
  not sent by a cable trade). A wild or hatched Pokemon starts at Level 0 with no factor. Battles do
  not Dynamax: a mod does that in its own battles (Dynamax Raids).
- **The summary shows them**: the **DYNAMAX LV** gauge of ten on the info page with the **Dynamax
  icon** beside it for the Gigantamax Factor (a species with a Gigantamax form), the icon by the
  picture on the other pages; the gauge moves into the picture frame while a status takes its place
  on Ruby / Sapphire / Emerald. FireRed / LeafGreen, Emerald and Ruby / Sapphire's summaries alike. No
  gauge for Zacian, Zamazenta or Eternatus, which can never Dynamax. The PC shows the icon on the
  Pokemon under the hand.
- **Dynamax Candy** (item 955): a Dynamax Level up, to 10 (not on Zacian, Zamazenta, Eternatus or an
  egg). **Max Mushrooms** (956): three make a Max Soup that gives a Pokemon with a Gigantamax form the
  factor, or takes it away from one that has it (never Melmetal; Urshifu's soup takes a **Max Honey**,
  957, too). All three sold beside the vitamins (Celadon Dept. Store 5F, Lilycove Dept. Store).
  **Dynamax Crystal** (958): no use from the Bag; Dynamax Raids spends one at a den for a legendary or
  mythical Pokemon's raid. Bag icons from the pokesprite project.
- **`exports.dynamax`**: `level`, `setLevel`, `hasFactor`, `setFactor`, `canDynamax`, `gmaxMoveOf`,
  `canGigantamax`, `hpMult`, `raidStartLevel`, `ids` (the four items), for a mod that Dynamaxes.
  `apiVersion` stays 2.

## [1.3.0] - 2026-10-27

### Added

- **`exports.moveExtra(idOrNum)`**: what a newer move does besides its damage (the `extra` this
  mod carries out: stat changes, a status, drain, recoil, healing), a copy, for mods that run
  moves outside the engine's battle (Max Raids). Nothing existing changed; `apiVersion` stays 2.
- **Exp. Candies XS, S, M, L and XL** (Sword / Shield's): items 950-954 in the Items pocket, used on
  a Pokemon from the Bag for 100 / 800 / 3,000 / 10,000 / 30,000 Exp. Points (not at Lv 100, not on a
  fainted Pokemon). A candy that levels a Pokemon up then plays the Rare Candy's own steps in the
  Party menu: the stat growth, each new level's moves (the forget prompt), a level evolution. Bag
  icons drawn by the mod (crystals: a pyramid, a cube, a diamond, two cut gems). Nothing gives them
  in the base games; `exports.expCandies` lists their item numbers for a mod that does (Max Raids).

## [1.2.0] - 2026-10-20

### Fixed

- **Dawn Stone with PlayNav (Super Training) installed.** PlayNav registers its own "Dawn Stone"
  (ST_DAWN_STONE, item 409). The engine indexes items by display name, lowest number first, so
  each reload re-wrote Kirlia's and Snorunt's Dawn Stone rows to 409, and this mod's Dawn Stone
  (900) then did nothing, depending on timing. The Dawn Stone/Shiny Stone/Dusk Stone check now
  accepts either same-named stone (gender still decides), and item lookups prefer an exact id
  over another item's display name.
- **Requires gen1recomp 0.3.95 or newer** (manifest `game_version`): the first release with
  both the API 3 registry write and the raised native index cap. Older engines keep 1.1.4.
- **Works again on the updated engine (API 3, Oct 20).** The engine's API 3 update broke the
  mod; its index cap was fixed upstream (bryanthaboi 79ea62f4: native slots up to 65535), and
  the rest is handled here:
  - The new Gen 3 registry write records each species' display name in `P._byName` and maps
    its National number back to its slot. A form shares its base's name and number, so it took
    the base over: MEOWTH resolved to the Galarian form and Modern Moves' rows for #211 landed
    on Hisuian Qwilfish. `src/schema_patch.lua` re-runs the engine's own write (dex_patch-style
    source patch) with forms kept to their own id key and out of `toSpecies`, as this mod's
    fixups always did. On a build from before the cap fix it also raises the 1023 ceiling to
    2047 so the species still register.
  - The species and item caps this mod sets (`gen3Fields.index`) are only ever raised now, so
    they no longer pull the engine's 65535 back down for other mods.
  - **Fairy through the engine's `type_chart` registry.** The engine now rebuilds the Gen 3 type
    chart from that registry on every mods load, which wiped the chart this mod rebuilt by hand
    (Fairy moves went neutral after a second load in one run, e.g. a hot reload) and crashed the
    engine's seeding on Fairy rows. FAIRY is now content: the type (index 18, special), its
    matchups from `data/types.lua`, the two Gen 6 Steel removals, and record patches for every
    Fairy typing (cart species, forms, Charm/Sweet Kiss/Moonlight); this mod's own Fairy species
    and moves register FAIRY directly. Removed: the chart rebuild, the `Types.effectiveness` /
    `Types.name` wraps and the live retyping with its reload hooks. Kept: gTypeNames[18], the
    Battle Factory count, the FRLG badges, the RSE summary icon. `fairy_test.lua` now also checks
    a second mods load in one process.
  - The rewritten battle moves module caches move names per table: `src/moves.lua` hands it a
    fresh name table after adding the new moves', or the editor dropped learnset rows naming one.
  - **Engine work no longer duplicated** (engine 0.3.95+ does it): `src/moves.lua` drops its
    repair layer (learnset/egg-move numbers, the `Moves.constName`/`numForName` wraps, re-writing
    rows into `Moves._rom` / `P._battleMoves` / `P._moveNames` after reloads); the species and TM
    index-cap raises and `schema_patch`'s 1023 branch go (it keeps only the form rules);
    `src/fixups.lua` stops writing `_byName` keys and `_national` maps and matching slot-0
    evolution targets. Kept: "used MOVE!" count, move descriptions, contest rows, animations,
    late-item / conditional evolution rows, Safari flee rates, tutors, the Pokedex data.
  - **Magic Room** keeps held items held: only their effects stop (`HeldItems.of`), so Knock Off,
    Trick, Thief and Fling still see the item, as in the real games (it used to hide the item).
    A plain wrap rather than the engine's `held_item.trigger` hook, which would make every
    held-item check in every battle copy the item's info table. In game on Emerald: no Leftovers
    heal while the room is up, the item stays held, Leftovers heals again once it ends.
  - **One animation hookup.** `src/anims.lua`'s `Anim.scriptForMove` wrap now answers every new
    move (its own script, a closer cart look, or data/moves.lua's `look`); `src/moves.lua`'s
    second wrap is gone. The engine's `battle_anims` registry was considered and not used: it
    takes one fixed script per move at load, with no per-cart resolution, no pack labels and no
    "borrow another move's animation". `anims_test.lua` covers the look-only case; in game the
    four driver animations play on Emerald and FireRed.
  - **Evolutions through the engine's `evolution_methods` registry**: overrides of the native
    `EVO_FRIENDSHIP_DAY` / `_NIGHT` (friendship 220+, day or night from this mod's clock) and
    `EVO_ITEM` (the engine's item check plus the Dawn Stone gender pair). Overrides keep every
    evolution row numeric, so other readers (Kanto Gear, Modern Spawns, the Pokedex) see the same
    tables. Removed: the `Evolution.targetSpecies` wrap and the friendship branch of the
    `evolution.check` hook (which keeps the conditional `when` steps). In game on Emerald and
    FireRed: Dawn Stone evolves male Kirlia only (use and the Bag check), Budew by day only.
  - **Art providers hear `shiny` and `kind`**: `setArtProvider(fn)` providers are now called as
    `fn(speciesId, side, slot, shiny, kind)` from the engine's sprite ctx, so a sprite mod can
    give the new species shiny pictures (providers taking three arguments are unaffected).
  - Cries stay in `cries.pak` with this mod's player: the engine's `cries` registry was
    considered and not used (one decoded source per species kept for the whole session instead
    of this mod's small cache, 639 files instead of one pack, and our player already follows the
    sound-effect volume).
  - README: a cartridge .sav export leaves Hall of Fame entries past slot 511 out (engine).
  - Test harness: `H.useCart` points the engine's dataset cache at the imported cart and the tests
    bind the live move module and run `Gen3Compat.applyMerged`, as a game does, instead of
    hand-loading move packs and names.

## [1.1.4] - 2026-10-20

### Added

- **Bigger PC** (option `big_pc`, on by default): 40 boxes (1200 Pokemon) on every Gen 3 game and
  in the save editor (`src/big_pc.lua`). `Storage.TOTAL_BOXES_COUNT` is set while mods load, so a
  Continue restores 40 boxes; every storage function, the box screen and catching read it live.
  Boxes 15-40 are saved in `modData.national_dex_gen3.pc` (moved out on `save.writing`, back in on
  `save.loading`), never in the save's own storage, so the core save stays a 14-box save:
  option off, mod removed, the Box tool and .sav export keep them. Toggling in the menu moves them
  live. `Storage.defaultWallpaper` gives boxes 15+ the 16 cart wallpapers in turn. Save editor:
  `Gen.boxCount`, `Game3Adapter.ensureStorage` (its own 14) and the Gen 3 deposit replaced,
  `hydrate`/`export` merge and split the save data. Tests: `big_pc_test.lua` (FireRed, Emerald,
  Ruby), `editor_stock_test.lua`; in game: box 1 <-> 40 wrap and boxes 37/40 on FireRed,
  Emerald, Ruby.

## [1.1.3] - 2026-10-16

### Fixed

- **Kanto Gear also gets the Fairy typing, new move names and ability texts.** 1.1.2 moved only
  the National Dex repairs ahead of Kanto Gear's game.ready snapshot; the Fairy type, the new
  moves' names and the real abilities still installed after it, so its party screen showed a
  Fairy Pokemon's pre-Fairy typing (Sylveon as Normal). The whole game.ready install now runs at
  priority 1, in its old internal order. Alternate forms still show a slot number there: Kanto
  Gear lists species by National number and a form has none of its own. Test:
  `register_test.lua` (the default-priority listener also sees Types.ID.FAIRY, Sylveon's Fairy
  typing and a new move's name).

## [1.1.2] - 2026-10-16

### Fixed

- **Kanto Gear shows the new Pokemon's names.** Kanto Gear (checked on 4.0.5 and 4.2.0) builds its species list on
  `game.ready` at the default priority, over `1..Dex.NATIONAL_MAX` with
  `Pokemon.speciesFromNational`, which ran before this mod's repairs (priority -100): it saw
  #1-386 only, and its party screen showed a bare number for every newer Pokemon without a
  nickname. The National Dex repairs (`fixups.install`) now run at priority 1, before it,
  instead of -100 (Gen3Compat has applied the registries before game.ready, and later reloads
  go through fixups' own reload hook). Test: `register_test.lua` (a default-priority listener sees #387-1025).

## [1.1.1] - 2026-10-16

### Fixed

- The package no longer includes `docs/Fairy-Guide.md` (a developer-side docs page; `.modkitignore`).

## [1.1.0] - 2026-10-15

### Added

- **Day & Night** (option `day_night`, on by default): outdoor maps (town, city, route, ocean
  route, underwater) get a colour grade by time of day: morning 4-10, afternoon 10-17 (the
  game's own look), evening 17-20, night 20-4 (`Clock.phase`, same clock as the time-of-day
  evolutions). Decided on `map.entered` / load / option change, eased over 1 s on a walking route
  change. `src/day_night.lua` wraps `Renderer.blitCanvas` and draws the world blit (with
  gen3-hd-sprites' HD sprites, drawn inside it) into a scratch canvas, then through a
  gain / saturation / lift shader; `Renderer.endFrame` keeps the wrap outermost. Tilt mode, or a
  shader that fails to compile, gets a multiply + add overlay instead. Battles and full-screen
  menus have no world pass and are never graded. Test: `day_night_test.lua`; in-game on FireRed
  and Emerald at 07/13/18/22.

### Changed

- **Ability descriptions:** `docs/Ability-Guide.md` gives each added ability's full effect (every
  number, and what works differently from the newer games: Fluffy's double Fire damage, Sand
  Force not blocking sandstorm, Leaf Guard not stopping added effects...) beside the one-line
  summary text, from a `DETAILS` table in `tools/build_abilities.py` (`detail` in
  `data/abilities.lua`). Clearer summary texts for Fluffy, Weak Armor, Rattled and Rivalry;
  Healer, Telepathy and Honey Gather say they have no effect here. `abilities_test.lua` checks
  Fluffy's Fire doubling.

## [1.0.1] - 2026-10-15 (prerelease)

### Changed

- **Modern Moves is on by default** (`options.lua`): a player who never set it gets the newer
  moves on the original 386; turning it off in the mod menu still puts the cart's learnsets back.
  `modern_learnsets_test.lua` checks the default.

## [1.0.0] - 2026-10-15 (prerelease)

### Added

- **114 new TMs (TM51-TM164)** for every newer move that is a TM in Scarlet/Violet or
  Sword/Shield and real here, in Scarlet/Violet's TM order (then the Sword/Shield-only TMs and
  TRs) (`data/tms.lua` from `tools/build_tms.py`; items 1100-1213,
  append-only, item index cap raised to 2047 like the species cap). Compatibility: every species
  and form that learns the move by TM in any main game (16408 pairs). `src/tms.lua` wraps
  `Pokemon.moveFromTmItem` / `canLearnTmItem` and `ItemsData.isTm` / `tmNumber`, grows the TM
  Case by 114 on every game profile, draws a cart TM icon of the same type in the Bag, and in the
  FRLG TM Case keeps the disc on the rack (pink Normal disc for Fairy). Sold at Celadon Dept.
  Store 2F and Lilycove's two TM counters; item texts re-wrapped to the Bag box. Save editor:
  listed like the other items, same wraps and TM Case size. Tests: `tms_test.lua`,
  `editor_stock_test.lua`; in-game: taught from the TM Case / Bag on FireRed, Emerald, Sapphire.
- **Modern Moves option** (off by default; on from 1.0.1): the original 386 also learn the newer moves they
  learn today (`data/species/modern.lua` from `tools/build_modern_learnsets.py`: the real newer
  moves of the newest game listing the species, 1307 level-up rows on 374 species, and newer
  egg moves). `src/modern_learnsets.lua` swaps each cart list for a merged copy while the option
  is on and puts the cart's own back when it's off, live on `mod.options_changed`; the save
  editor applies it on `mods.loaded` from the player's saved options. Test:
  `modern_learnsets_test.lua`, `editor_stock_test.lua`.
- **The Move Reminder past 20 rows:** the engine reads only a learnset's first 20 rows (as the cart
  does); a wrap of `MoveLearn.relearnableMoves` lists every row up to the level for longer ones
  (many of this mod's species, and the 386 with Modern Moves on).
- **Move animations from pokeemerald-expansion.** 134 newer moves play their modern-style
  animation, translated from RHH's pokeemerald-expansion 1.17.2 (credited in README, CREDITS.md,
  LICENSE) by `tools/build_anims.py` into `data/anims.lua`: only scripts built from the templates,
  graphics, tasks and opcodes the engine and the carts already have (no graphics copied); sounds
  and tags resolved per cart, calls inlined (the VM keeps one return address). `src/anims.lua`
  wraps `Anim.scriptForMove`; a missing piece falls back to the move's `look`. 108 others borrow
  a closer cart animation (`looks`: the cart move whose expansion animation is most alike, plus a
  reviewed `REJECT`/`HAND` list; Trick Room no longer plays Rest). Test: `anims_test.lua`, all 134
  on FireRed, LeafGreen, Ruby, Sapphire and Emerald; in-game Moonblast, Psychic Fangs, Bulldoze
  and Trick Room on Emerald, FireRed and Sapphire.
- **Save editor: the Fairy type.** On `mods.loaded` the editor installs `src/types.lua` as a game
  does on `game.ready` (species typings, the chart, the type's name), and `Editor.retypeMoves`
  retypes the editor's own rows for Charm, Sweet Kiss and Moonlight, built before mods load. The
  real abilities and the 419 moves were already there. Test: `editor_stock_test.lua` (Ambipom's
  Technician in the ability picker and the legality check, Sylveon/Clefairy Fairy, Moonblast and
  Charm Fairy moves).
- **The last 94 newer moves as real moves** (419 in all, 4482 learnset/egg uses; 7 left: After
  You, Quash, Instruct, Me First, Ally Switch, Bestow, Teatime, which need a battler to act out
  of turn or swap places). `src/move_field.lua`: the protection variants (Spiky Shield, King's
  Shield, Baneful Bunker, Obstruct, Silk Trap, Burning Bulwark: `expProtected` + a streak stamp of
  this mod's, the punishment on `M.missReason == "protected"`), Feint, Hyperspace Hole, Phantom
  Force / Shadow Force (a `"VANISHED"` semi-invulnerable kind), Geomancy, Wide / Quick Guard and
  Crafty Shield, Gravity, Wonder Room, Magic Room (`HeldItems.itemOf`), Fairy Lock (`canSwitch` /
  `canRun`), Aurora Veil, Lucky Chant (`battle.crit`), Court Change, Mortal Spin, Ceaseless Edge,
  Stone Axe, Healing Wish / Lunar Dance (a side flag read on entry), Shed Tail (the cart's
  Substitute by id, then the switch), Chilly Reception, Revival Blessing, Purify, Jungle Healing /
  Lunar Blessing, Pollen Puff (heals a partner), Jaw Lock, Thousand Waves, Spirit Shackle, Anchor
  Shot, Octolock, Salt Cure, Heal Block (the adapter's `heal`), Throat Chop (`soundproofBlocks`,
  `selectionError`, `moveLimitations`), Magnet Rise, Smack Down, Thousand Arrows, Spectral Thief.
  `src/move_rules.lua`: Worry Seed, Entrainment, Simple Beam, Gastro Acid, Core Enforcer, Doodle,
  Soak, Magic Powder, Reflect Type, Trick-or-Treat, Forest's Curse (a third type honoured by the
  damage wrap), Tar Shot, Electrify, Ion Deluge, Plasma Fists, Power / Guard Split, Power / Guard
  / Heart / Speed Swap, Power Trick (stat overrides on the battler, never the saved mon),
  Topsy-Turvy, Strength Sap, Venom Drench, Captivate, Acupressure, Clangorous Soul, No Retreat,
  Fillet Away, Gear Up, Magnetic Flux, Rototiller, Flower Shield, Decorate, Aromatic Mist, Fling,
  Natural Gift, Bug Bite, Pluck, Incinerate, Belch, Stuff Cheeks, Powder, Shell Trap, Eerie Spell,
  Psycho Shift, Miracle Eye, Beak Blast. Doubles-only moves fail in singles and work on the
  partner in doubles. Tests: `tests/move_field_test.lua` (107), `tests/move_rules_test.lua` (125).
- **Field moves and the rest of the attacks: 68 more real moves** (325 in all, 3659 learnset/egg
  uses; 101 still substituted). `src/move_field.lua` keeps battle state Gen 3 never had, on the
  engine's own side/field tables (`side.__ndx`, `st.__ndxField`), through exported seams only:
  - **entry hazards** Stealth Rock, Toxic Spikes, Sticky Web (a wrap of `Engine.switchInEffects`,
    before the cart's Spikes; the cart's Rapid Spin clears them, Defog clears both sides and the
    foe's screens);
  - **turn counters** Tailwind, Trick Room, the four Terrains (a residual phase of this mod's,
    `ndx_field`, inserted in `Rules.FIELD_PHASES_ORDER`) with the terrain boosts in `Damage.calc`,
    the status guards in the adapter's `canApplyStatus`, Grassy healing in the `ingrain` phase,
    Psychic Terrain's priority block in `Hit.run`; Terrain Pulse, Rising Voltage, Expanding Force,
    Steel Roller, Ice Spinner; Aqua Ring;
  - **turn order** Tailwind and Trick Room through the real abilities' `battle.turn_order` hook
    (`RealAbilities.effectiveSpeed` / `speedModifiers` / `reverseSpeed`, new exports);
  - **switching** U-turn, Volt Switch, Flip Turn, Parting Shot (the cart's Baton Pass choice:
    `Engine.switchCandidates` -> the `baton_pass` party prompt / `mostSuitableMon` ->
    `Engine.performSwitch` -> `switchInEffects`), Dragon Tail and Circle Throw (a wild battle
    ends, a trainer's Pokemon is dragged out).
  `src/move_rules.lua` adds the stateless ones: multi-hit (`hits` on the row: Water Shuriken,
  Surging Strikes, Triple Dive, Dragon Darts, Scale Shot, Population Bomb), Stomping Tantrum,
  Rage Fist, Last Respects, Metal Burst, Comeuppance, Burn Up, Double Shock, Revelation Dance,
  Flying Press, Synchronoise, Fusion Flare/Bolt, Glaive Rush, Gigaton Hammer, Fickle Beam, Laser
  Focus, Dire Claw, Take Heart; and plain hits / cart effects / extras for Sunsteel Strike,
  Moongeist Beam, Dynamax Cannon, Tera Starstorm, Techno Blast, Judgment, Multi-Attack, Snipe
  Shot, Round, Flame Burst, Freeze Shock, Ice Burn, Electro Shot, Axe Kick, Esper Wing, Triple
  Arrows, Shell Smash, Syrup Bomb and the four Storm moves. MANUAL may now set a move's `target`
  (PokeAPI's "all-allies") and `hits`; a rule on a status move runs on effect byte 250.
  Driver-verified on Emerald, FireRed and Sapphire: Trick Room's order, Stealth Rock's entry
  damage, U-turn through the real party prompt, Dragon Tail ending a wild battle. Tests:
  `tests/move_field_test.lua`, `tests/move_rules_test.lua`.
- **Form weights** (`data/species/forms.lua` `weight`, from PokeAPI): Heavy Slam, Heat Crash, Low
  Kick and Grass Knot read them (a form has no Pokedex entry to read).

### Fixed

- **Poipole evolves again.** Its Naganadel step asked for Outrage, a stand-in from when Dragon
  Pulse was swapped out; with Dragon Pulse real, nothing taught Poipole Outrage. The step now asks
  for Dragon Pulse (363), as in the real games (`tools/form_list.py`). `known_move_test.lua` checks
  each of this mod's species learns the move its evolution needs.
- Ten move texts were cut off at an abbreviation ("The user boosts the Sp.": Aromatic Mist, Work
  Up, Shell Smash, Decorate, Geomancy, Gear Up, Fillet Away, Double Hit) or said only "The user
  faints." (Healing Wish, Lunar Dance); hand-written texts now, and `build_moves.py` no longer
  splits a sentence after "Sp." or "etc.".
- **Quark Drive works** on Electric Terrain (the best stat x1.3, SPEED x1.5), as Protosynthesis does
  in sun (`src/abilities.lua` `boosterOn`). Test: `move_field_test.lua`.
- Player docs: the Pokémon, move and ability pages describe real abilities, real moves and the
  Fairy type (`tools/build_docs.lua`).
- Retaliate counts any faint on the user's side last turn (`battle.fainted`), not only one from
  a hit; Sacred Sword, Darkest Lariat and Chip Away ignore evasion as well as the defensive
  stages; Damp stops Mind Blown and Chloroblast.
- **Move rules: 87 more real moves** (257 in all, 3142 learnset/egg uses; `src/move_rules.lua`).
  Newer attacks whose power, stats or outcome depend on the battle are set by hand in
  `tools/build_moves.py` `MANUAL` (`rule`, `like`, `effect`, `extra`) and carried out by wraps of
  `Damage.calc` (which the AI's estimate uses too) and `Hit.run`, with `battle.move_used` /
  `battle.damage_dealt` keeping who moved and who fainted this turn:
  - power: Hex, Infernal Parade, Venoshock, Barb Barrage, Brine, Acrobatics, Assurance, Payback,
    Bolt Beak, Fishious Rend, Retaliate, Wake-Up Slap, Stored Power, Power Trip, Punishment, Heavy
    Slam, Heat Crash, Gyro Ball, Electro Ball, Wring Out, Crush Grip, Trump Card, Echoed Voice;
    the variable-power ones are power 1 to the cart, like Flail
  - stats: Foul Play, Body Press, Secret Sword, Psyshock (the real move's stat goes into whichever
    one Gen 3's type-based split reads); Sacred Sword, Darkest Lariat, Chip Away ignore Defense
    boosts
  - always a critical hit: Frost Breath, Storm Throw, Wicked Blow, Flower Trick; Final Gambit
    deals the user's HP; Electro Drift and Collision Course hit 1.33x harder when super effective
  - can fail: Sucker Punch and Thunderclap (the foe must be about to attack), First Impression
    (first turn only), Last Resort (every other move used first)
  - after the hit: Clear Smog, Fell Stinger (+3 Attack on a knockout), Final Gambit, Chloroblast,
    Mind Blown, Sparkling Aria, Wake-Up Slap
  - and existing Gen 3 effects or descriptions: Boomburst, Petal Blizzard, Jet Punch, Grass Knot,
    Nature's Madness, Snowscape, Aqua Cutter, Wave Crash, Raging Fury, Twin Beam, Head
    Smash, Bitter Blade, Spin Out, Armor Cannon, Torch Song, Aqua Step, Lumina Crash, Shelter,
    Victory Dance and more.
  Hand-written summary texts and 12-letter names where the official ones don't fit.
  Tests: `tests/move_rules_test.lua`.
- **New move mechanics: 52 more real moves** (170 in all, 2377 learnset/egg uses;
  `src/move_effects.lua`). A newer move whose effect Gen 3 lacks but which PokeAPI's move `meta`
  describes completely (stat changes on the user or the foe, a status or flinch chance, drain or
  recoil, healing) is built with that description (`tools/build_moves.py` `generic_extra`). Status
  moves (Nasty Plot, Hone Claws, Work Up, Quiver Dance, Noble Roar, Shore Up ...) run on effect byte
  250, which the cart never uses, mapped in the engine's effect table to this mod's handler (a
  wrap of `Effects.run`); attacks (Close Combat, Flame Charge, Lunge, Fire Fang, Flare Blitz,
  Draining Kiss ...) are plain hits whose extra a wrap of `Hit.run` applies once the hit lands,
  through the engine's own stat-change and status functions. Moves with a condition or a
  mechanic the description leaves out (Captivate, Parting Shot, Geomancy ...) keep a substitute.
  Tests: `tests/move_effects_test.lua`.
- **52 newer abilities as real abilities** (`src/abilities.lua`, data from
  `tools/build_abilities.py` -> `data/abilities.lua`): ids from 78 (append-only), names in the
  adapter's id table, the species module and the battle's id lookups, summary texts; a species'
  ability pair is set live from its real slots (a slot without one keeps the closest Gen 3
  ability) and the adapter's `abilityOf` answers from species + ability slot, so Pokemon in saves
  get them. Effects through `Damage.base`, the `battle.damage` / `battle.crit` /
  `battle.accuracy` / `battle.turn_order` hooks and wraps of the ability, stat-change and effect
  functions; each needs only its own target and falls back to the Gen 3 ability without it.
  Known limits: Leaf Guard / Sweet Veil / Flower Veil don't stop a move's secondary status, Super
  Luck doesn't stack with high-crit moves, Ice Body / Snow Cloak don't block hail damage.
  `docs/Ability-Guide.md` lists them. Tests: `tests/abilities_test.lua`.
- **118 newer moves as real moves** (`src/moves.lua`, data from `tools/build_moves.py` ->
  `data/moves.lua`): a newer move whose effect is one Gen 3 already has (matched by PokeAPI's
  effect description against the cart's own moves, attacks only onto attacking effects) is
  registered at its own index (append-only from 355) with today's power, accuracy, PP, priority,
  target, flags (Pokemon Showdown's data), contest category/appeal and a summary text for each
  box; learnsets and egg moves use it instead of a substitute (1705 uses). The battle's move-name
  index, "used MOVE!" text, summary text, Ruby/Sapphire/Emerald contest rows and the battle
  animation (the closest cart move's) answer for them; Fairy ones are Fairy. The other 308 newer
  moves keep their substitutes. Works around a registry fault that writes a new move into the
  move index by name (learnsets and, after a reload, the move rows end up under the name): the
  numbers are put back after every write. Save editor: the moves are in its move list.
  `docs/Move-Guide.md` lists them. Tests: `tests/moves_test.lua`.
- **The Fairy type** (Gen 6+) as a real type, id 18 (`src/types.lua`, data from
  `tools/build_types.py` -> `data/types.lua`):
  - the Gen 6 type chart: Fairy's 12 matchups, inserted before the chart's Foresight sentinel, and
    Steel no longer resisting Ghost and Dark; the AI's own effectiveness check reads the same chart
  - every species and form that is Fairy today gets its modern typing (64 species, the cart's
    Clefairy/Jigglypuff/Togepi/Snubbull/Marill/Mr. Mime/Ralts/Mawile lines included, and 26 forms),
    set on the live tables after every reload; STAB follows automatically
  - Charm, Sweet Kiss and Moonlight are Fairy moves
  - the name FAIRY, and an original Fairy type icon (`tools/build_type_icons.py`) laid out like the
    cart's: FireRed/LeafGreen badges through the summary and Pokedex chrome, Ruby/Sapphire/Emerald
    summary icons through a patched copy of the summary screen (`src/type_icons.lua`; contest icons
    unchanged); any mismatch leaves the stock screen
  - Emerald's Battle Factory type count reads a Fairy half as the Pokemon's other type
  - tests: `tests/fairy_test.lua` (FireRed, Emerald, Ruby)

### Fixed

- Pokemon met in the FireRed / LeafGreen Safari Zone that don't belong there (a spawn mod such as
  Modern Spawns can put any species there, new or not) run away like the Safari Zone's own. The
  game only gives its Safari species a flee rate, so every other species had none and almost
  never ran. Each now gets the rate its catch rate's band has in FireRed's own Safari table: 50
  for easy-to-catch species (catch rate 150 and up), 75 for middling ones (60-149), 125 for rare
  ones (under 60). The Safari Zone's own species keep their rates.

## [0.8.3] - 2026-10-13

### Fixed

- An egg's summary screen on Ruby and Sapphire is no longer blank: the cart draws the egg from a
  picture slot with no name (412), and the sprite hook asked for one, the same fault 0.8.2 fixed
  for Unown's letters. That slot now answers EGG.
- The Pokedex FORMS page names Alolan and Paldean forms the way it names Galarian and Hisuian
  ones ("ALOLAN", "PALDEAN AQUA BREED"), not "ALOLA" / "PALDEA".

## [0.8.2] - 2026-10-13

### Fixed

- The game no longer stops when an Unown other than A appears (for example a wild Unown N):
  the cart's Unown letter slots have no name of their own, and the sprite hook asked for one.
  They now answer as Unown.

## [0.8.0] - 2026-10-10

### Added

- **43 regional forms of the original Pokemon** (128 forms in all, slots 1175-1217; the form slot
  cap is now 1300): Alolan Rattata, Raticate, Raichu, Sandshrew, Sandslash, Vulpix, Ninetales,
  Diglett, Dugtrio, Meowth, Persian, Geodude, Graveler, Golem, Grimer, Muk, Exeggutor and Marowak;
  Galarian Meowth, Ponyta, Rapidash, Slowpoke, Slowbro, Slowking, Farfetch'd, Weezing, Mr. Mime,
  Articuno, Zapdos, Moltres, Corsola, Zigzagoon and Linoone; Hisuian Growlithe, Arcanine, Voltorb,
  Electrode, Typhlosion and Sneasel; Paldean Wooper and the three Tauros breeds. Each evolves into
  its own region's form (Alolan Sandshrew -> Alolan Sandslash) or into the species only that form
  becomes: Perrserker, Sirfetch'd, Mr. Rime, Cursola, Obstagoon, Runerigus (Galarian Yamask, now
  live), Sneasler, Clodsire. The original Pokemon are unchanged.
- New `when` keys: `crits` (critical hits landed in one battle, counted by `src/counters.lua`)
  and `hpLost` (HP down when it levels up).
- **Galarica Cuff and Galarica Wreath** (38 items), sold with the apples.
- Test: `regional_test.lua`.

### Fixed

- **A trainer leading with a Gen 4+ Pokemon no longer stops the battle** (Emerald: "mon_anim: no
  port for anim function nil"). The cart's front-animation table ends at its own species, so
  `src/mon_anim.lua` gives every species and form a cart species' entrance animation: a regional
  form moves like its base, a new evolution of a cart species like that species (Rhyperior like
  Rhydon), and the rest like a cart species of their primary type. Test: `mon_anim_test.lua`.
- A form of an original Pokemon no longer takes that Pokemon's name in the species lookup (the
  Galarian Mr. Mime answered for `MR_MIME`).

- **Save editor support** on stock gen1recomp (`src/editor.lua`): when the save editor is the host,
  the mod hands the dataset the move and item modules before registering, and on `mods.loaded`
  applies the registries to the live tables and runs its own repairs (what a game does before and
  on `game.ready`), then lists every species and form in the editor's picker (a form labelled, e.g.
  "DARUMAKA (GALAR)") and its 36 items in the item list. New Pokemon can be picked, keep their names and get their moves; pictures
  come from G9 Battle Sprites. No engine patch needed. Test: `editor_stock_test.lua` (replaces the
  fork-only `editor_learnset_test.lua` and `editor_sprite_box_test.lua`).

## [0.7.0] - 2026-10-09

### Added

- **A FORMS page in the Pokédex.** A species with alternate forms shows each one's picture with
  its name underneath (Galarian, Wash, Ruby Cream, ...), the pictures shrinking to fit as there
  are more (Alcremie's 8 fit on one page). On Ruby/Sapphire/Emerald the entry's CANCEL tab reads
  FORMS for those species: A on it opens the page, A or B closes it, and B still leaves the entry
  as before. On FireRed/LeafGreen it is a third page after the size/area one: A goes on to it, B
  steps back. Never offered on an undiscovered entry.

- **Fast scrolling in the Pokédex.** Hold Up, Down, Left or Right to keep moving instead of
  pressing again for every step: after a quarter of a second it repeats about 14 times a second,
  and about 33 once held for over a second. On FireRed/LeafGreen this covers the lists, the
  habitat pages and stepping between entries; on Ruby/Sapphire/Emerald (whose list already
  scrolls while Up/Down is held) the Left/Right page jumps and stepping between entries.

- **Undiscovered Pokédex entries can be opened, for another mod to show where they live.** A new
  export, `setDexPeek(fn)`: when `fn(speciesSlot)` answers true for an unseen species, its entry
  opens in a limited view on Ruby/Sapphire/Emerald and FireRed/LeafGreen. The number shows; the
  name is dashes, the picture is the cart's "?" one, no cry plays, and the Cry and Size pages stay
  closed (category, height, weight and description were already owned-only), but the AREA page
  shows. Up/down on the entry steps to the next entry that can be opened, and the numerical list
  runs on to the last one. With no fn registered nothing changes. Modern Spawns registers one for
  every species it places under the current settings.
- **FireRed/LeafGreen AREA page draws the Sevii Islands.** The engine drew only the Kanto map, so
  a Pokémon found only on the islands read AREA UNKNOWN, cart species included. The page now draws
  each island the species lives on in the cart's own layout (pokefirered: island windows beside
  and below Kanto, everything shifted up when islands 4-7 are shown) with its markers. The cart
  shows the islands you have unlocked; the engine does not track that, so the islands where the
  species has a marker are shown.
  Each island map has its name (ONE to SEVEN) above it, since the cart's island art is just a
  route line and they are hard to tell apart.
- These are more text patches on the engine's own Pokédex screens, applied the same way as the
  list fix (`src/dex_patch.lua`). They are a separate set: if the engine's screen has changed and
  they no longer match exactly, only this feature is skipped, with one warning; the list fix still
  goes in.

## [0.6.2] - 2026-10-09

### Added

- **Item descriptions** for the 36 evolution items, shown in the marts and the Bag: what the item is,
  in the cart's style, within the mart's 3 lines of about 21 characters.

### Changed

- **Item names** are in capitals like the cart's, and the long ones are abbreviated to the cart's 14
  characters (UNREMARK. CUP, MASTERPC. CUP, AUSPIC. ARMOR, MALIC. ARMOR, STRAWBRY SWEET, DARK SCROLL,
  WATER SCROLL).
- **Item icons** are no longer resampled (a smoothing filter left ghosting at the edges): the art is
  cropped and centred in its 24x24 cell, and only larger art is scaled, with nearest neighbour.

## [0.6.1] - 2026-10-09

### Added

- **Evolutions Gen 3 could not express**, decided by the `evolution.check` hook
  (`src/conditional_evos.lua`) with new `when` keys: `knows` (a move; real, or a TM / level-up
  stand-in the Pokemon can already learn), `party` (a species or a type), `weather` (rain),
  `uses` (Rage x20), `steps` (1000 as lead), `coins` (999, spent on evolving). Covers Lickitung,
  Piloswine, Tangela, Yanma, Aipom, Girafarig, Dunsparce, Bonsly, Mime Jr., Steenee, Clobbopus,
  Poipole, Dipplin, Eevee -> Sylveon, Mantyke, Pancham, Sliggoo, Primeape, Pawmo, Bramblin,
  Rellor, Gimmighoul, Sneasel, Gligar, Happiny and Bisharp. Cart species gain steps through
  `data/species/crossgen.lua`; no cart learnset changes.
- **Plain level-ups** for Stantler (31), Meltan (40), Karrablast and Shelmet (37), Toxel, Tandemaus,
  Inkay and Finizen.
- **6 items** (36 in all, indices 930-935): Razor Claw, Razor Fang, Oval Stone, Leader's Crest,
  Scroll of Darkness, Scroll of Waters, sold in the same stores as the other held and trade items.
  Kubfu -> Urshifu with a scroll (Waters gives Rapid Strike).
- **Qwilfish (Hisui)** form (`QWILFISH_HISUI`, slot 1174; 85 forms) evolving into Overqwil at 28.
- **Manaphy lays a Phione egg** (`src/breeding.lua`).
- `src/counters.lua` replaces `src/recoil.lua` (recoil, Rage uses, steps as lead, coins).
- Tests: `known_move_test.lua`, `counters_test.lua`.
- **National Dex option**: turns the National Pokedex on without the story unlock (`src/national_unlock.lua`).
  Nothing is written to the save.
- **Register Owned option** (on by default): opening the Pokedex marks every party and PC Pokemon as seen and
  caught, so Pokemon added with a save editor register (`src/dex_sync.lua`).
- **Pokedex summaries** for every added species (newest English PokeAPI entry that fits the Gen 3 text box)
  on FireRed, LeafGreen, Ruby, Sapphire and Emerald, plus category, height and weight on FRLG.
- **Pokedex on Ruby/Sapphire/Emerald scrolls past #386.** `fixups.installRseDexOrders` extends the cart's
  National / A-Z / weight / height orders; `src/dex_patch.lua` swaps the two literal `386`s in the
  engine's own `rse/pokedex.lua` (read as source) and merges a patched copy into the live module.
  Silent fallback to the stock Pokedex if the source is unreadable or different, with a logged
  warning. The A-Z, weight and height lists include the added species on all five games. Test:
  `rse_dex_patch_test.lua`.
- **FireRed / LeafGreen Pokedex**: left and right page the list instead of switching between the Kanto and
  National lists, which left the screen blank after pressing left (`DexPatch.installFrlg`).

## [0.6.0] - 2026-10-08

### Removed

- **1025Dex compatibility.** 1025Dex is now a manifest conflict, so this mod no longer checks
  for it and no longer steps aside; `isActive()` is always `true` and `provider()` always
  `"national_dex_gen3"`.

### Added

- **The tea set looks**: 4 forms (`SINISTEA_ANTIQUE`, `POLTEAGEIST_ANTIQUE`,
  `POLTCHAGEIST_ARTISAN`, `SINISTCHA_MASTERPIECE`, slots 1170-1173; 84 forms in all) and the item
  rule now matches the real games: Cracked Pot evolves the normal Sinistea, Chipped Pot the
  Antique one, Unremarkable Teacup the normal Poltchageist and Masterpiece Teacup the Artisan one,
  each into the same look. Before, either item of a pair worked on either look.
- **Basculin -> Basculegion by recoil** (`src/recoil.lua`): the recoil damage a Pokemon takes
  (a quarter or a third of a recoil move's damage, from the `battle.damage_dealt` event; none
  with Rock Head) is added to a `recoilTaken` total on the party Pokemon, saved with it. At
  294 the white-striped Basculin (new form `BASCULIN_WHITE_STRIPED`) is marked for the
  end-of-battle evolution check and becomes Basculegion (male) or the new
  `BASCULEGION_FEMALE` form. 80 forms now, slots 1090-1169.
- **More form-dependent evolutions.** 14 new forms (`tools/form_list.py`, slots 1154-1167):
  the east-sea Shellos and Gastrodon, and Flabébé, Floette and Florges in yellow, orange,
  blue and white; each evolves into its own kind (Shellos 30, Flabébé 19, Floette with a Shiny
  Stone). Pumpkaboo (average) now trades into Gourgeist (average) like the other sizes. Deerling
  -> Sawsbuck (spring), Scatterbug -> Spewpa -> Vivillon (base) now evolve. A female Burmy's
  Wormadam cloak follows the terrain of its last battle (`when.terrain`: grass / water Plant,
  sand / mountain / cave Sandy, buildings Trash, from `src.core.game3.battle.bg`).
  Meowstic and Oinkologne have a female look in the sprite mod only.
- **Gender-dependent evolutions** (`when.gender` in `src/conditional_evos.lua`): only female
  Combee -> Vespiquen and Salandit -> Salazzle; Burmy -> Wormadam (female, Plant Cloak) or
  Mothim (male); male Kirlia -> Gallade and female Snorunt -> Froslass with a Dawn Stone
  (item evolutions have no hook, so `Evolution.targetSpecies` is wrapped to veto the wrong
  gender); Espurr -> Meowstic and Lechonk -> Oinkologne, which reach the same species for
  both genders. Before, gender was ignored and either gender evolved.
- **Device clock for time-of-day evolutions** (`src/clock.lua`, `options.lua`). FireRed
  and LeafGreen, which have no clock, now use the device's; Ruby, Sapphire and Emerald get a
  **Clock Source** option (In-game, the default, or Device). Night is 20:00-04:00, dusk is
  19:00-20:00 and day is every other hour (dusk counts as day). The friendship day/night evolutions (Budew, Riolu, Chingling, Snom, and
  Eevee where the cart has them) are decided by this clock too, so they now work on
  FireRed and LeafGreen and use these hours instead of the engine's noon/midnight split.
- **Evolution and forms guide** (`docs/Evolution-Guide.md`, written by hand) for players,
  and `docs/Item-Guide.md` now lists held-item evolutions (Dusk Lycanroc, Alcremie) under their items.
- Cracked Pot and Chipped Pot cost 3000 (Bulbapedia's buy price).
- **Tea evolutions**: Cracked Pot / Chipped Pot (Sinistea -> Polteageist) and
  Unremarkable Teacup / Masterpiece Teacup (Poltchageist -> Sinistcha) are registered
  as items (indices 919-922, with Bag icons; see the tea set looks entry above for which goes with which). Item steps
  now ignore PokéAPI's form tags, which also gives Floette -> Florges (Shiny Stone)
  and Eevee -> Leafeon / Glaceon (Leaf / Ice Stone).
- **Milcery -> Alcremie** at level 25 while holding any of seven new sweets
  (Strawberry, Berry, Love, Star, Clover, Flower, Ribbon; items 923-929, with Bag
  icons): one of four creams by day (Vanilla, Ruby, Matcha, Mint) or four by night
  (Lemon, Salted, Ruby Swirl, Caramel Swirl), each 1 in 4 from the Pokemon's personality,
  or Rainbow Swirl at dusk (19:00-20:00). Day is 04:00-20:00 (see the
  clock entry above). The sweet is not consumed.
- The tea and sweet items are sold at the Gen 8-9 marts (Six Island, Mossdeep, Sootopolis).
- **Rockruff -> Lycanroc by the clock** (`src/conditional_evos.lua`,
  wrapping the `evolution.check` hook): at level 25 it becomes Midday Lycanroc,
  Midnight Lycanroc at night (20:00-04:00) or Dusk Lycanroc at dusk (19:00-20:00);
  no held item is needed.
- **64 alternate forms** (`tools/form_list.py`; see the entry above for the 14 added later), each registered as a species of its
  own at slots 1090-1153 (`SLOT_CAP` is now 1200), using the original `national_dex`
  mod's ids (`WORMADAM_SANDY`, `DARUMAKA_GALAR`, ...) so the sprite pack and other
  mods keyed to national_dex link up: 13 Galarian/Hisuian forms, 19 permanent forms
  (Wormadam cloaks, Rotom appliances, Oricorio styles, Pumpkaboo/Gourgeist sizes,
  Lycanroc Midnight/Dusk, Urshifu Rapid Strike) and 24 legendary item/fusion forms
  (Origin, Therian, Black/White Kyurem, Crowned, ...) and Alcremie's eight other creams. Megas, Gigantamax and
  in-battle/cosmetic forms are out. A form's slot is saved in player saves, so the
  list is append-only. Native saves are safe (a species is a plain number); a save
  holding a form still needs this mod on, as it already does for the 639.
  - A form reports its base's National number and never takes the base's place in
    the number map or its Pokédex entry. Marking a form seen/caught also marks its
    base, and the Pokédex counts skip form slots (otherwise each form would count as
    a species).
  - Records carry `baseSpecies`, `form` and `baseDex`; Modern Spawns skips such
    records, so forms never spawn by accident.
  - Form-to-form evolutions Gen 3 can express: Darumaka-Galar -> Darmanitan-Galar
    (Ice Stone), Zorua-Hisui -> Zoroark-Hisui (30), Pumpkaboo -> Gourgeist by trade.
  - API version 2: `listForms()`, `formsOf()`, `baseDexOf()`, `idOfSlot()`;
    `listSpecies()` still lists the 639 base species only.
  - Cries for each form (shared with the base where the pack has none).
  - Six abilities that appear only on forms are mapped (Gorilla Tactics, Mimicry,
    As One x2, Mind's Eye, Power Construct).
- `docs/`: a player reference, generated from the mod's own data. `Item-Guide.md`
  lists every added item with its price, where it is sold in FireRed /
  LeafGreen and Ruby / Sapphire / Emerald, and what evolves with it;
  `Pokemon-Guide.md` and `pokemon/gen4.md`-`gen9.md` list all 639 species with
  typing, Gen 3 ability and level-up learnset.
- The 19 evolution items are now sold, by item type and progression:
  stones and Sachet/Whipped Dream on Celadon Dept. Store 4F (FRLG) and the
  Lilycove supplements floor (RSE, which has no stone floor); the held trade
  items on the battle-item floors; the Gen 8-9 items in late marts (Six
  Island; Mossdeep, Sootopolis and the Ever Grande League mart). There is no
  shop registry, so `src/shops.lua` wraps `Marts.itemsFor`. Stores are found
  by their original stock, so one entry covers every game with that list.
- Real prices instead of 0 (which would have sold them for free): twice the
  earliest sell price Bulbapedia lists, else 2,100. Bulbapedia is credited in
  CREDITS.md.

### Changed

- Level-up learnsets keep their full modern length. A move Gen 3 lacks (3,047
  of 9,302 learnset moves, 382 distinct moves) is replaced at the same level
  by the closest Gen 3 move the species doesn't already learn
  (`tools/move_map.py`, scored against the cart's move table and PokéAPI:
  type first, then power, accuracy, priority and effect). 99% of attacks keep
  their type; the 4 that couldn't are listed in the build report.
- Togekiss is Normal/Flying again: the builder used today's typing and lost
  its Fairy half to pure Flying, ignoring PokéAPI's pre-Fairy typing
  (`past_types`). It was the only species affected.

## [0.5.1] - 2026-10-08

### Fixed

- On Emerald, every species past #386 was still missing from Kanto Gear's
  wild-encounter guide after 0.4.0, and its species cache could fail
  outright: it walks every National number and asserts a Pokédex entry
  exists for each, and Emerald's entries end at slot 411. This mod now
  answers `Mapsec.readLua("pokemon/pokedex/entries.lua")` with an entry
  (category, height, weight from PokéAPI; blank flavor text) for every
  species it registers. Other games fall back to a blank entry on their own
  and are untouched.

## [0.5.0] - 2026-10-07

### Added

- Registers the 19 evolution items no Gen 3 game has (Dusk Stone, Protector,
  Black Augurite, ...) at indices 900-918, so every evolution this mod
  generates is live with no companion item mod. Rhydon -> Rhyperior,
  Scyther -> Kleavor and the other 13 cart-species steps, and the new
  species' own item steps, no longer wait. Another mod registering one of
  the same items still works: whichever loads first (lower manifest
  priority number) keeps the slot, and the evolution resolves either way.
- Bag icons for all 19 (`assets/items/icons.png`, 24x24, from the
  third-party pokesprite pack), drawn on FireRed/LeafGreen and
  Ruby/Sapphire/Emerald by wrapping the Bag's icon draw. Not yet verified
  in-game. Six Gen 9 items missing from the pack (Auspicious/Malicious Armor,
  Black Augurite, Metal Alloy, Peat Block, Syrupy Apple) were added by hand.

- Cries for all 639 species (`assets/cries/cries.pak`, 10 MB, every Ogg packed into
  one file; `data/cries.lua` indexes it), played by wrapping `Audio.playCry`.
  Not yet verified in-game; the cart's pitch/pan modes and the music duck
  while a cry plays are not reproduced.

### Changed

- Species with no Gen 3 ability (277 of 639, e.g. Bidoof, Eiscue, Drifloon)
  now have one: every newer ability is mapped to the closest ability the
  cart has (`tools/ability_map.py`, 201 entries, each with a reason). The
  Gen 3 battle engine hard-codes abilities by name and a mod cannot add
  one, so a species shows and behaves like the Gen 3 ability it was given.
  Also fixes Air Lock, which was mapped onto the cart's unused Cacophony
  slot (PokéAPI 76 vs the cart's 77), and gives species whose Gen 4+ regular
  ability maps (e.g. Solid Rock on Rhyperior) a second slot.
- This is a deliberate exception to the mod's "never ship artwork" rule,
  scoped to these item icons; species art is still a sprite mod's job.
- `tests/register_test.lua` and `tests/companion_item_test.lua` updated for
  items no longer waiting.

## [0.4.0] - 2026-10-07

### Changed

- Raises the engine's `Dex.NATIONAL_MAX` from 386 to 1025 once this mod has
  registered its species (never when 1025Dex provides them, never lowered).
  Kanto Gear's wild-encounter guide builds its species cache over
  `1..Dex.NATIONAL_MAX`, so every species past #386 was silently missing
  from it and Modern Spawns' generated rows for them vanished from the
  guide. Side effect, accepted: the native National Pokédex list uses the
  same bound and now lists #387-1025, without art unless a sprite mod
  provides it. Seen/caught counting already handled species past the old
  bound and is unaffected.

## [0.3.2] - 2026-10-05

### Added

- `tests/rse_test.lua`, which actually proves 0.3.1's claim rather than
  just asserting it: loads this mod against real imported Emerald, Ruby
  and Sapphire carts and checks registration, reload repairs, TM/HM and
  egg-move compatibility, tutor compatibility (present on Emerald, and
  correctly absent with no error on Ruby/Sapphire), and the Magneton ->
  Magnezone cross-generation evolution -- the same checks `register_test.lua`
  already makes on FireRed, confirming they hold on the other three carts
  too. `tests/_gen3.lua`'s `H.gen3Data()` now takes a `game` argument (still
  defaulting to `"firered"`) and tolerates a cart with no `tutor.lua` at all
  (Ruby/Sapphire), the same way the real engine's own `MoveLearn` already
  does. No production code changed.

## [0.3.1] - 2026-10-05

### Changed

- Documented Ruby, Sapphire and Emerald as explicitly supported alongside
  FireRed and LeafGreen. `manifest.json` already targeted `games: ["gen3"]`
  (all five versions) and nothing under `src/` was ever tied to FireRed's
  own registries -- moves, items and species are always resolved against
  whichever game is running -- so this is a documentation and comment
  correction, not a behavior change. Docs that cited FireRed/LeafGreen-only
  facts (15 move tutors, which evolution items are present) now say so
  explicitly, since those numbers differ on Ruby/Sapphire (no tutors) and
  Emerald (its own larger tutor set).

## [0.3.0] - 2026-09-25

### Changed

- An evolution step whose item FireRed doesn't have is no longer dropped
  permanently. It now waits and is re-checked against the item registry
  every time the engine loads its species tables (boot and every reload),
  so it activates automatically the moment any installed mod registers a
  matching item — before or after this mod loads, this session or a later
  one — with no change to either mod. A one-line log summarizes what's
  waiting, if anything is.
- `evolutionsOf` now also answers for a cart species (#1–386) that gains a
  step into a new one (e.g. `evolutionsOf("RHYDON")`), not only for
  #387–1025.

## [0.2.0] - 2026-09-25

### Added

- TM/HM compatibility: every FireRed TM or HM whose move a species can be
  taught by machine or tutor in any game.
- Move tutors: FireRed's 15 tutors, added to the engine's tutor data whenever
  it loads.
- Egg moves limited to FireRed's moves.
- Evolutions from FireRed's own species into new ones where FireRed has the
  item (Magneton → Magnezone, Nosepass → Probopass).

## [0.1.0] - 2026-09-24

### Added

- National Dex species #387–1025 registered on FireRed and LeafGreen at slot
  dex + 64, with PokéAPI stats, Gen 3 typing, learnsets limited to FireRed's
  moves, Gen 3 abilities and evolutions.
- Reload repairs for evolution targets, name lookup and National Dex number
  lookup.
- An art seam (`setArtProvider`) for sprite mods. No art ships.
- Steps aside when 1025Dex is installed.
