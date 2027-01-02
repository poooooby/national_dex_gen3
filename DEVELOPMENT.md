# WoobleDex: developer guide

For mod authors and contributors. Players only need the [README](README.md).

Try it (from a gen1recomp checkout, with this repo linked as `mods/national_dex_gen3`):

```bash
luajit mods/national_dex_gen3/tests/register_test.lua   # needs FireRed imported (the test fixture; the mod itself isn't FireRed-only)
luajit mods/national_dex_gen3/tests/first_move_test.lua # no cart needed: every species and form knows a move at level 1
python tools/modkit.py lint mods/national_dex_gen3
# launch any Gen 3 game; species #387-1025 exist for other mods to use
```

Keep [README.md](README.md) describing the mod as it is now (players read it); what changed
goes in [CHANGELOG.md](CHANGELOG.md).

## What gets registered

Each species is registered through the running game's own species registry (one schema shared
by FireRed, LeafGreen, Ruby, Sapphire and Emerald) at slot **dex + 64** (451–1089). That's above
every slot the cart uses, and the same numbering throughout, so a save's species numbers never
move. Forms are registered as species of their own, each reporting its base species' dex number.

| Field | Source |
|---|---|
| Name, dex number, base stats, catch rate, base experience (capped at 255), growth rate, gender ratio, egg cycles, friendship, Pokédex kind/height/weight | PokéAPI |
| Types | PokéAPI. The species shards keep the Gen V typing (Fairy dropped, pure Fairy → Normal); `data/types.lua` carries the modern Fairy typings, which `src/types.lua` patches onto the records through the engine's `type_chart` (FAIRY = type 18) |
| Learnset | The level-up list from the newest game that has one, at its full length. A move Gen 3 lacks is replaced, at the same level, by the closest Gen 3 move the species doesn't already learn (`tools/move_map.py`: same type, then similar power, accuracy, priority and effect). Move names are read from the running game's own move registry |
| TM/HM compatibility | Every TM or HM (the same 58 machines in all five games) whose move the species can be taught by machine or tutor in any game (636 species; 37 of 58 machines on average) |
| Move tutors | Whichever tutors the running game has (FireRed/LeafGreen's 15, Ruby/Sapphire's none, or Emerald's own larger set) whose move the species can be taught in any game |
| Egg moves | Egg moves Gen 3 has (315 species) |
| Abilities | The cart's own are kept; every newer one a Pokemon has is real since 2026-12-10 (221 in `data/abilities.lua`, ids 78-298, `src/abilities.lua` + `src/abilities_more.lua`, see Abilities below; partner abilities work in doubles). Only one that fails to install falls back to the closest Gen 3 one (`tools/ability_map.py`), which saves and species records still carry |
| Evolutions | Level, item, friendship and trade steps between species 1–1025, plus steps from the cart's own species into new ones (Magneton → Magnezone, Nosepass → Probopass ...) |

**Shops** (`data/shops.lua`): the Marts sell only Dynamax Candy, Max Mushrooms and Max Honey,
beside the vitamins (Celadon Dept. Store 5F, Lilycove Dept. Store); the evolution items and the new
TMs are sold by the vending machines, below.

**Vending machines** (`data/vending.lua`, `src/vending.lua`, `src/vending_screen.lua`): stationary
NPCs placed with `mod.world:spawnNpc` on entering their map (runtime objects: never saved), with
16 x 32 sprites registered in `content.sprites` (anchor row 28: the bottom half stands on the
tile). Each live object also gets `foreign` + `draw` (`dress` in `V.ensure`, again on every map
entry, since the engine makes a new object then): Papermon's 3D field draws a mod's actor only that
way, never by its sprite's name (2026-12-29). A on one (the `world.talk` hook) pushes a layer on the Gen 3 UI stack (it takes the
buttons and holds the field) and opens a touch screen drawn from `render.hud` over the whole
window (its safe area), laid out for its shape by `S.layout`: landscape is a page 160 units tall
and up to 380 wide (more grid columns beside the card), portrait 180 wide (the card under the
grid, more rows). Taps and clicks come from `input.pointer`, the wheel from `input.wheel`, and
the on-screen touch pad is put away while it is up. Up from the grid's top row focuses the tabs.
Opening plays a boot (`S.BOOT`: black, a tube line, the W logo `S.drawLogo` with a loading bar,
the reveal); until the reveal only the close button answers, and any button or tap skips to it.
The screen is drawn every frame, so its draw makes next to no garbage: colours are derived once
(`mix` memoised; gradient meshes kept by those colour tables), rectangles and hit records come from
pools refilled each frame, per-item text is worked out once, item icons are painted once into 24 x 24
canvases (the engine's icon draw allocates), and the Bag is asked only when the card's item, amount
or money changes. `vending_probe.lua` meters the draw in the engine (under 0.5 KB a frame). The bezel's colours are
in each machine's data, read off its sprite. Stock is by item slug, resolved live through
`Species.itemIndex` (names, prices and descriptions from the running game's items; a TM's move,
type, power, accuracy and PP from its battle row). Buying takes the money and fills the Bag
through `src.core.game3.bag`, as the Mart does. Each machine has a `place` per group of carts (`V.placeIn`):
EVO EXPRESS at Celadon Dept. Store 4F (9,5) and TM EXPRESS at 2F (9,5) in FireRed / LeafGreen
(LeafGreen's maps are FireRed's); EVO EXPRESS at Lilycove Dept. Store 2F (5,2) and TM EXPRESS at 4F
(8,2) in Ruby / Sapphire / Emerald. Tests: `tests/vending_test.lua [game]` (headless: the
data, the stock, a purchase by buttons and one by taps, the tabs by D-pad, seven window shapes),
`tests/drivers/vending_probe.lua` (in the engine: both machines, buttons, then the mouse, then
16:9, portrait and 21:9 windows).

Prices are twice the sell price Bulbapedia lists for the earliest game that has one (2,100 for
most; Ice Stone and Metal Alloy 3,000; Black Augurite and Peat Block 1,000). A store is found by
its original stock, so each entry covers every game with that list.

**Evolution items.** The mod registers the 19 items its evolutions need at indices 900–918
(Items pocket, no other use), with Bag icons in `assets/items/`. A step whose item doesn't exist
yet is never dropped: the item registry is checked again whenever the engine loads its species
tables, so an item another mod registers makes the evolution live with no changes to either mod.

When the engine reloads its species tables, the mod also repairs evolution targets (the
registry write can point them at slot 0) and name / National Dex number lookup, and adds tutor
compatibility to the engine's tutor data.

## TMs

`data/tms.lua` (`python tools/build_tms.py`, after `tools/build_moves.py`): `ORDER` is
append-only (item index 1100 + position, TM number 51 + position; both are in saves), each with
its price, item texts wrapped for the FRLG (19x4) and RSE (19x3) boxes (`TEXT` for hand-written
ones) and who learns it (National numbers and form ids with the PokeAPI "machine" method in any
version group). `src/tms.lua`: `Tms.register` (load: raises `Schemas.REGISTRIES.items.gen3Fields.index`
to 2047, registers `pocket = "TM_CASE"` items) and `Tms.install` (game.ready and the editor's
mods.loaded: wraps `Pokemon.moveFromTmItem`, `Pokemon.canLearnTmItem`, `ItemsData.isTm`,
`ItemsData.tmNumber`; adds the TM count to every game profile's `bag.capacity.TM_CASE`, which
`ItemsData.CAPACITY` is refilled from; Bag icons via both `bag_chrome.drawItemIcon`; the FRLG
`tm_case_chrome.drawDisc` clamp and Fairy tint). The engine's species TM row is 64 bits with 58
used and the registry drops unknown TM moves, so compatibility lives in the mod. Not covered:
breeding's father TM moves, link checks and the Apprentice loop over the cart's 58 machines, and
the R/S Bag draws three-digit numbers into the name (fixed positions in a local). Tests:
`tests/tms_test.lua [game]`, `tests/tm_case_test.lua` (a 900+ TM Case item through a save).

## Modern Moves (option)

`data/species/modern.lua` (`python tools/build_modern_learnsets.py`, after `tools/build_moves.py`):
for National #1-386, the level-up rows of the newest game that lists the species
(`build_species.VERSION_GROUPS`) whose move Gen 3 has (1-354) or is a real newer move here, and
the egg moves that are real newer moves. `src/modern_learnsets.lua` replaces each cart list with
a merged copy while `modern_moves` is on: a move in both lists is learned at the EARLIER of its
two levels (the cart's row copied with today's level, never edited in place; Squirtle's Water Gun
13 -> 3, so a Lv 5 starter from `Party` / `movesAtLevel` knows it), a move only today's list has
is added, a cart-only move stays. Before 1.15.3 only newer moves were added, so a starter missed
moves today's games teach earlier (player report, 2026-11-17). The swap (weak-keyed `ours[list]`
remembers the cart's list, so turning it off restores it and a reload re-applies), on
`game.ready`, `mod.options_changed` and, in the save editor, `mods.loaded`. Egg moves only go to
species that already have a cart egg-move list. `ModernLearnsets.installRelearner` (always on)
wraps `MoveLearn.relearnableMoves`, whose local cap of 20 rows would hide the rest of a modern
learnset. Test: `tests/modern_learnsets_test.lua`; the editor half is in `editor_stock_test.lua`.

## Bigger Bag (option `bigger_bag`)

Every limit is read live, so nothing is edited, only wrapped (process-wide, guarded on the
module; a reload hands over the new `enabled`):

- Gen 3 (`src/bigger_bag.lua`): `ItemsData.applyProfile` re-raises `ItemsData.CAPACITY` after each
  refill from the profile's `bag.capacity` (ITEMS 300, KEY_ITEMS 60, POKE_BALLS 30, BERRY_POUCH 60;
  a pocket already bigger keeps its size: the TM Case src/tms.lua grows); `Storage.pcItemsCount`
  answers 300; `Storage.restore` lifts the PC limit while it runs (its legacy shapes trim to the
  limit; the Bag never trims on load). `mod.options_changed` re-raises. Not in the editor.
- Gen 1/2 (`src/gen12/bigger_bag.lua`): `Bag.capacity(data, pocket)` (shared `src.inventory.Bag`,
  every add asks it; ITEM / nil 300, BALL 30, KEY_ITEM 60, TM_HM left to src/gen12/tms.lua);
  `data.field.pcItemCap` = 300 on the live game's data (Red's PlayerPC and Gold's Mom read it;
  cleared on off only if we wrote it); Gold's `ItemPcMenu.pcAdd` overridden (its 50 is a file
  local) with the same 99-a-stack count.
- Off loses nothing: saves never trim, so a fuller pocket / PC keeps its items and refuses new
  kinds. Cartridge .sav: Red's export keeps the first 20 / 50, Gold's refuses an over-full Bag
  (Gen2Save `refuse`).

Test: `tests/bigger_bag_test.lua [game]` (both halves).

## Move Split on Gen 3 (option `move_split`, `src/move_split.lua`)

The same key as Red to Crystal's (`src/gen12/mech/split.lua`), default off. The Gen 3 engine
asks one function for every physical / special decision: `Types.isPhysical(moveType)`
(`src/core/game3/battle/types.lua`), from the damage formula (stats, stages, burn, screens, type
boosting items), `Hit.dealDamage` (`lastPhysicalDamageTaken` / `lastSpecialDamageTaken`, what
Counter and Mirror Coat read), Hustle's accuracy, and this mod's move rules and abilities. So
`Types.isPhysical` is wrapped to answer by the move being resolved, when there is one:

- **Which move:** a stack per coroutine (`coroutine.running()`, weak-keyed; the engine runs a move
  in a coroutine that can pause for a prompt), pushed by wraps of `Damage.calc` (the battle and
  the AI's estimate), `Hit.run` (`M.mnum`) and `Hit.dealDamage` (whose `info.physical`, computed
  by the engine from the type for its own fixed-damage calls, is corrected too). A move with no
  class pushes NATIVE, so a typeless hit inside another move gets the game's answer. `Effects.run`
  is wrapped too: Future Sight and Doom Desire work out their damage in their effect script
  (`Setup.futureSight`, `Damage.base`); an effect with no move of its own keeps the move around
  it. A called move (Metronome, Sleep Talk, Mirror Move, Assist) is its own `Engine.resolveMove`,
  so it pushes its own class.
- **Link battles** (`st.link`, `st.kinds.recordedLink`) keep the game's split: both games must
  work out the same damage, and `src/link/Fingerprint.lua` compares `Types.PHYSICAL`, not this
  option.
- **Other mods:** `exports.moveCategory(move, battle)` -> "physical" / "special", on Gen 1 to 3 (the
  move's number on Gen 3, its id on Gen 1 and 2; `battle` is the engine's state, nil outside one).
  Nil with the option off, in a link battle and for a move with no class: go by its type then.
- **Code that classifies a move itself:** `hub.categoryOf(num, st)`. The held items' Gen 3
  adapter (`src/held/gen3.lua` `GA:category`) asks it, since its move views carry the category
  `Moves.get` worked out by type at load (Choice Specs, Muscle Band, Wise Glasses, the
  category berries).
- **Classes:** `data/move_split.lua` by Gen 3 index (`tools/build_move_split.py`: the cart's
  1-354 are National numbers, ours carry `api`; damage classes from `data/gen12/api/moves.lua`).
- **Order:** installed last of the battle's wraps on game.ready (after MoreAbilities), so it is
  the outermost on `Damage.calc` and `Hit.run` and every other wrap asks inside the move (move
  rules' stat swaps put Body Press's Defense into the slot the move's class reads). Process-wide
  (`Types.__ndxSplit`); a later install only refreshes the classes and the option reader.
- The option is read once and on `mod.options_changed` (the engine asks on every hit).
- Test: `tests/move_split_test.lua [game]` (all five carts).

## EV-lowering berries (`src/ev_berries.lua`)

Pomeg, Kelpsy, Qualot, Hondew, Grepa and Tamato (cart items 153-158) lower an EV in Emerald by its
own item data (the engine's `ItemUse.useVitamin` -> `ev_berry` / `use_ev_berry`, after
`ItemUseCB_ReduceEV`); FireRed, LeafGreen, Ruby and Sapphire's data has no EV change, so the Bag
said "It won't have any effect". Each berry is patched at load with an `item_effects` record
(`items:patch(id, { effect = "EV_<ID>" })`; Schemas `itemWrite` keeps the ROM effect bytes beside
the mod effect, so `fieldUseKind` answers `"mod"`). The effect: EVs -10 (never below 0),
`Pokemon.itemFriendship(mon, { 10, 5, 2 })`, Emerald's three messages, "It won't have any effect"
when neither changes. Where the cart's own bytes already lower the EV (Emerald), it hands the use
to `ItemUse.useVitamin`, so Emerald is unchanged. Test: `tests/ev_berries_test.lua [game]` (all
five carts).

## Day & Night (option)

`src/day_night.lua`, option `day_night` (default on), on SuperVoxel69's hours (2026-12-22, owner:
match its cycle, blend, the same hours as Papermon): `DayNight.DIAL` in hours from 6:00 = dawn 6:00,
day 7:30-15:00, golden 16:30, dusk 18:00, violet 18:45, night 19:30-4:30, violet 5:15, each look
blending straight into the next (`DayNight.lookAt(hours, out)`, no tables made). `DayNight.LOOKS`:
gain = SuperVoxel69's `TINTS` / 255; sat / lift fitted so a 2D frame measures as its 3D world does
(night 0.48 / 0.54 / 0.76 of noon). The hour comes from `opts.hours()` = `Clock.exactHours`
(minutes as a fraction; Clock Source), read every `TICK` (1 s, real time) from the endFrame step.
Outdoors (map types 1, 2, 3, 5, 6, `DayNight.OUTDOOR`) is decided on `map.entered` (eased over
`EASE` seconds when `via == "connection"`), `map.reloaded`, `save.loaded`, `game.ready` and
`mod.options_changed` (day_night, clock_source). By day the grade is identity and draws nothing.
The evolutions keep their own hours (`Clock.isNight`, 20:00-04:00).

A world another mod draws whole (`Renderer.worldOverride`) is never graded. Papermon (Nexhas28/papermon,
FireRed) grades its own 3D field: main.lua registers our clock with its `exports.timeOfDay` (api 1,
`register(id, fn, priority)`, fn -> hour or nil) on `mods.loaded`, answering nil while Day & Night is
off. Its `timeofday.lua` (our PR, 2026-12-22) uses the same dial, drives its `dusk` light and grades
the field outdoors; its looks are fitted to measure as ours within 0.02 of noon at every hour
(scratchpad probe: Pallet Town at each dial hour, Papermon on / off, `Rtc.setFixed`, waiting in REAL
time: with vsync off the 2D game runs hundreds of frames a second, so a frame count is shorter than
`TICK`).

Seam: Gen 3's world (tiles, people, weather, Flash) is the Renderer's world canvas, the menus its
UI canvas. The wrap of `Renderer.blitCanvas` redirects the world blit into a window-size scratch
canvas and draws that through the shader. gen3-hd-sprites draws its HD overworld sprites inside
the same blit (its own `blitCanvas` wrap), so ours has to be outermost: the `Renderer.endFrame`
wrap re-wraps if anything wrapped `blitCanvas` after us (an inner copy passes through on `busy`).
Tilt mode draws the world without `blitCanvas`, so there (and with no shader) a multiply + add
overlay goes on the view just before the UI blit. Battles and full-screen menus never open a
world pass. Test: `tests/day_night_test.lua` (stubbed `love.graphics` and Renderer).

## Engine registry write (schema patch)

`src/schema_patch.lua`, run first in the entry (game and editor). The API 3 engine writes Gen 3
species/moves/items through a local `prepareNativeWrite` + per-registry `gen3Write` closures
(`src/mods/Schemas.lua`). They record each species' DISPLAY name in `P._byName` (last wins) and
set `toSpecies[dex] = slot` for every record, so a form (named and numbered like its base) took
its base over. The module reads the engine source (CacheBlob in a game, `tests.fs_io` headless),
makes those two writes skip records with a `baseSpecies` (and other display names first-wins),
runs the copy (its one `package.loaded` read goes through require), and installs the fresh
`gen3Write` closures on `Schemas.REGISTRIES[name]`, on the `shapeFor`-cached derived specs the
loader already holds, and the whole `Schemas.gen3View` (preindex shares the name-index cache).
On a build from before bryanthaboi's cap fix (79ea62f4, 1023 -> 65535) it also raises the two
cap literals to 2047. Exact-match failures log once and leave stock. Retire it if the engine
skips forms in `updateNativeNames` / `writeMon`.

## Bigger PC (option)

`src/big_pc.lua`, option `big_pc` (default on). The engine reads one field for the box count,
`Storage.TOTAL_BOXES_COUNT` (src/core/game3/storage.lua), set while mods load (before a Continue's
`fromSaveTable`) and on `save.loading`. Boxes 15-40 never stay in the save's own `storage`: with a
14 count the engine skips them on load and the next save loses them (option off, mod removed),
the Box tool refuses such a save, and .sav export keeps 14. So `save.writing` moves them into
`save.modData.national_dex_gen3.pc` (only boxes with a Pokemon, a name or a non-default
wallpaper, plus `currentBox` when > 14) and `save.loading` puts them back into the raw save before
the engine restores it. `modData` is the session's own table (`toSaveTable`), carried whole by
the engine. The menu toggle moves them live (`BigPc.toggleLive`). Boxes 15+ default to the 16
cart wallpapers (`Storage.defaultWallpaper` wrapped). Save editor (on `mods.loaded`):
`Gen.boxCount`, `Game3Adapter.ensureStorage` (a copy with the count for its 14) and the Gen 3
deposit replaced; `hydrate`/`export` merge and split. Only boxes 1-14: RS lottery
(`natives_rs.lua:345`), RS PokéNav condition search (`condition_data.lua:44`), online team
picking, the Box tool, .sav export. FireRed/LeafGreen page boxes with L/R only in Button Mode LR,
as on the cart; the box-name header switches in every mode. Test: `tests/big_pc_test.lua [game]`.

## Move animations

`src/anims.lua` wraps `Anim.scriptForMove` (outside `src/moves.lua`'s, which plays the cart move
named in `look`). `data/anims.lua`, built by `tools/build_anims.py` from RHH's pokeemerald-expansion
(1.17.2; credit it as its README asks), holds:

- `moves`: 134 moves whose expansion script uses only templates, graphics tags, tasks and opcodes
  the engine and the imported carts already have, expanded (macros, constants, `.if`) into the
  rows the animation VM runs. Calls are inlined, since the VM (like the cart) keeps one return
  address and expansion's subroutines call others; a branching one (a background by side) stays
  a real call if nothing it reaches calls again. Sounds (`"SE_M_X"`, `"SE:"` in arguments) and
  graphics tags in arguments (`"TAG:X"`) stay names, resolved against the running cart, and a
  template takes the cart's own tag, palette, callback and size; the script then starts with the
  `loadspritegfx` rows its tags need (expansion loads graphics implicitly). Any piece missing on
  the running cart falls back to the `look`.
- `looks`: for 108 others, the cart move whose expansion animation shares the most with the
  move's (weighted by rarity), when clearly closer than `look`; `REJECT`/`HAND` in the tool
  hold the reviewed exceptions.

Rebuild with `python tools/build_anims.py` (needs luajit and an imported cart under the engine
root; `tools/anim_known.lua` lists what the engine and carts offer). The report
(`tools/.cache/anims_report.txt`) lists what each left-out move lacks: mostly expansion's own
sprite templates (215), then tasks (32) and its newer backgrounds (24). Test:
`tests/anims_test.lua [game]` resolves and plays every script headlessly on that cart.

### Gen 9 Move Animation Project (`src/ess_anims.lua`)

In battle, every move the [Gen 9 Move Animation Project](https://eeveeexpo.com/resources/1480/) names
plays its animation: all 424 newer moves (over the expansion scripts and borrowed looks above, which
stay as the fallback and play in contests) and 344 of the carts' own Gen 1-3 moves; so do the cart's
status, weather, trap, Leech Seed and Focus Punch animations it has a "Common:" one for. It is a
Pokémon Essentials v21.1 pack (credited in CREDITS.md and LICENSE). `tools/build_ess_anims.py`
reads its `Data/PkmnAnimations.rxdata` with a small Ruby Marshal reader (`tools/ess_marshal.py`; no
Ruby needed), matches `Move:` / `OppMove:` names to `data/moves.lua`'s ids and the carts' move
constants (pokeemerald-expansion's `include/constants/moves.h`, 1-354), keeps those that are real
(more than one frame, something visible), and writes:

- `data/ess/<NAME>.lua`: the frames, each a list of cels (pattern, x, y, focus, zoom x/y, angle,
  opacity, blend, mirror, priority, colour rgba, tone rgb+gray; trailing defaults dropped; pattern
  -1 / -2 the user / the target themselves, -3 / -4 a copy of their picture), and the
  timings (sounds; background and foreground set/change). `opp` is the foe's version when the pack
  has one; `charge` / `charge_opp` a two-turn move's charging turn ("Fly charging", "Common:Dig
  charging"...). `C_<NAME>` files are the common animations. Loaded the first time one plays.
- `assets/ess/cels_N.png` and `bgs_N.png`, the atlas: only the 192 px cels used, shrunk to `SCALE`
  0.375 (Essentials' user -> target line is 286 px, Gen 3's 111) with their colours weighted by alpha
  and alpha raised 1.4x (a thin stroke would fade to nothing), each trimmed to what it draws; and the
  background pictures, scaled to 240 x 160. Pages are at most 1024 a side (`CEL_PAGE`, `BG_PAGE`;
  Android GPUs all take 2048), filled one at a time with the pictures in hue order (each page's own
  shelf-packed tallest first, 1 px apart), and saved as 256-colour PNGs: `tools/ess_quant.py` refines
  Pillow's octree palette with k-means over the drawn pixels (premultiplied, so faint edges don't
  take entries from what shows); the octree alone bands gradients. About ten files, 1.2 MB.
- `assets/ess/sounds.ogg`: the pack's sounds, mono 22 kHz, one per volume/pitch used, each a whole
  ogg, end to end in one file (a chained Ogg; converted one by one into `tools/.cache/ess_se`, which
  `--no-sounds` reuses). Every game plays the pack's own recordings (owner, 2026-11-20). Until then a
  `PRSFX- <Move>N` recording of a Gen 1-3 move played that move's Nth Gen 3 cart sound instead, but
  a cart sound often lost its timing: Dragon Breath's Flame Wheel crackle, which the cart loops,
  played twice in five frames and the hit cut it off. Now only a recording the pack lacks (Baton
  Pass's) falls back to the cart sound (from pokeemerald-expansion's scripts), on Gen 3 only.
- `data/ess_anims.lua`: the atlas `pages`; each sheet's cels as rects on them (`r`: page, x, y, w, h
  and where the rect sat in its 72 px cell, 7 numbers a cel); each background as one rect (drawn
  repeated by hand to cover the screen, as Essentials' plane does: a rect of an atlas can't wrap);
  `soundFile` and `sounds` (each one's byte offset and length in it); `commonSounds` (the common
  animations'); `moves` (frame counts, `num` for a cart move, `turns` for a two-turn one, `from` for
  a borrowed one, `se` the pack sounds it plays); `commons` (`Anim.tableScript` kind -> cart name ->
  file) and `trap`.

The pack's sounds play through the mod, not the engine's sound registry (which plays a mod sound only
from a file of its own): `EssAnims.soundSource` decodes one from its bytes (`mod:read` of the file,
once), widens it to stereo as the engine's `widenMono` does and keeps the Source;
`EssAnims.playSound` plays it as the engine plays a mod sound (0.8 x `Audio._sfxVolume`, the sound
volume option; pitch `Sound.rate()`; nothing while `ChipAudio.isSuspended()`). The first play would
decode (about 1.3 ms on a desktop, measured over all 796), so `EssAnims.listen` (main.lua, at load)
decodes ahead on the engine's warm queue (`src/core/game3/warm.lua`, 2 ms a frame): `battle.started`
queues every move of both parties plus `commonSounds`, `battle.move_used` the move about to animate
(priority 1); `battle.ended` drops them all (memory stays a battle's worth).

The tool's tables: `SKIP` (vetoes), `CART_KEEPS` (Curse and Bide: the cart picks their version by
the turn number; Transform and Substitute: the cart's animation changes the user's picture for good), `BORROW` (Ivy Cudgel, which the pack lacks, plays Wood Hammer's), `TWO_TURN_CART`
and `TWO_TURN_EFFECTS` (`charge`: Razor Wind, Solar Beam, Skull Bash, Sky Attack and the newer moves
on those effects; `hide`: Fly, Dig, Dive, Bounce), `COMMONS` and `TRAP`.

`EssAnims.install` (after `src/anims.lua`'s, on game.ready) maps the running game's move numbers to
names and wraps, once per process (`Anim.__ndxEss`, asking the current install's state):

- `Anim.scriptForMove`: a move with an animation answers `createvisualtask NdxEss { "ESS:" .. NAME,
  mode }` (mode 1 for `charge`: its charging animation on an even turn, as the cart's
  `choosetwoturnanim`; a `hide` move answers `choosetwoturnanim` between the cart's own script,
  which hides the user, and mode 2, which shows it again: `present.invisible = false`).
- `Anim.tableScript`: the `commons`; `TURN_TRAP` keeps the cart's first row (its
  `GetTrappedMoveAnimId` task sets argument 0) and then `"ESS:@TRAP"`, which picks from `trap`; Bind and
  Wrap (the cart gives both 0) jump back to the cart's own script, so neither borrows the other's.
- `Anim.launchMove`: a move launched outside a battle (a contest) plays what lies underneath.

The `NdxEss` task plays the frames as Essentials' `PBAnimationPlayerX` does, at 20 a second (3
ticks each): focus 1/2 cels offset from the target's/user's centre times 0.375, focus 3 by
Essentials' per-axis line transform onto the attacker -> target centres (mirrored when the line runs
right to left), focus 4 on the screen; a line or screen cel is grown by that axis's scale over 0.375
(1.08 across the line, 1.25 / 1.11 on the screen), so tiled pieces still meet. A foe's move plays
the `opp` version with the roles swapped. A move on its user (`MOVE_TARGET_USER`, 16: Minimize, Swords Dance; the
carts' move rows, `user` in the index for the newer ones) plays with the user as its target too, as
Essentials plays it, whatever target the battle names: the third task argument. Such a move has no
target in Essentials (`pbFindTargets` names none for `:User` / side / field targets, so the player's
target sprite is nil): its cel 1 is skipped (`stage.onUser`); the pack animates both cels alike for
most, but Meditate, Work Up, Endure and 35 others move only cel 0, which cel 1 used to put back. A
common animation on one battler (`pbCommonAnimation`: `target || user`) applies both, cel 1 last. Cels 0 and 1 move, zoom, turn and fade the battlers
through their `present` fields; tone and colour become the battle's `palAffine` (each channel times
1 - alpha plus tone and colour: exact, gray aside); all put back at the end. One task draws only at
one z, so `NdxEss` (z 50: background, back cels, cels behind the enemy) spawns two `NdxEssLayer`
helpers (z 150 between the battlers, z 500 in front, with the foreground). The background and
foreground start as Essentials' colour planes, black at opacity 0, so a timing that only fades one
in (Future Sight) darkens the screen. Add blends add; subtract
draws the cel's inverse over the screen (the battle's canvas holds no backdrop to subtract from,
and a colour mask misdraws there).

A free cel showing a copy of a battler's picture (pattern -3 the user's, -4 the target's: Quick
Attack's afterimages, Foul Play's and Psychic's doubles, 54 animations) draws that battler's picture
as the battle shows it (`Ui.battlerPic`, 64 px), placed, zoomed, turned, tinted and blended like any
cel. A sound with no name is the attacker's cry (Essentials plays its user's: the attacker, whichever
version plays), through `Audio.playCry` with the species the cart's own cry tasks use
(`vm:speciesForSide`, else the battle's record), panned to the attacker; Gen 3's cries have no free
pitch, so the pack's pitch is not kept.

Not done: the cart's stat-change, item and switch animations (no exact counterpart), Double Team, Memento, Nature Power and Secret Power (the
pack has no real one).

The generation-neutral part lives in `src/ess_core.lua` (main.lua sets it as `EssAnims.Core`): loading
a data/ess file, the atlas pages and shaders, `Core.start(state, anim, stage)` (a stage is where the
user and target stand, the screen's size, the scale, and the generation's hooks `setMon`, `play`,
`copyPic` / `drawCopy`), `place`, `layerOf`, `step` / `timings`, `monPose`, `drawCels`, `drawPlane`,
`drawLayer`, and the pack sounds (`soundSource`, `prewarm` with the generation's queue, `moveSounds`,
`playSound` at a level and rate it is given, `dropSounds`). `src/ess_anims.lua` is the Gen 3 glue
(the VM task, `present`, the wraps) and `src/gen12/ess_anims.lua` the Gen 1/2 one.

#### The Essen V22 Gen9 Animation Pack (`tools/ess22.py`)

A few animations come instead from the [Essen V22 Gen9 Animation Pack](https://github.com/HazyCrazy/Essen-V22-Gen9-Animation-Pack)
(Pokémon Essentials v22; credited in CREDITS.md / LICENSE / README; the owner: fine with credit,
2026-12-18): `V22_TAKE` in `tools/build_ess_anims.py`: Fake Out, Memento, `C_TERASTALLIZE`
(the in-place Terastallizing, `src/gimmicks/gen3.lua` `teraChange`, falling back to the forms'
`tera` effect when the data has none) and the 115 moves the owner picked from the comparison
gallery over the Gen 9 Move Animation Project's (2026-12-18). v22 animations are not frames: they are particles with
keyframed properties (`SetX` / `MoveX = frame, duration, value, easing`), emitters (rates, spawn
areas, speeds, gravity, helix / polar motion, randomness), foci (user, target, the line, the screen,
sides), second layers, tiled pictures and colours / tones / invert. Owner (2026-12-18): one player,
nothing new per frame. So `tools/ess22.py` reads the PBS files and plays each animation offline the
way v22's `AnimationPlayer` does (followed line by line: Maruno17/pokemon-essentials `44bb2d25`,
`007_BattleAnimationPlayer.rb`, `022_Animation.rb`; random numbers seeded by the move's name, so a
build is the same every time), samples it at 20 frames a second and writes each sprite as a cel:

- The layout is fixed: the bottom battler's centre at (128, 224), the top one's at (384, 96)
  (the v21 cels' FOCUSUSER / FOCUSTARGET), feet 96 below. A cel follows what its particle followed:
  focus 2 the bottom battler, 1 the top one, 3 the line, 4 the screen; sides and "positions" are the
  battler with the feet offset.
- Both versions are baked: `move` with the user at the bottom, `opp` with it at the top (the pack's
  OppMove, else the Move with its FoeInvert / FoeFlip flags). The bottom battler is always the cels'
  "user" (-1 / -3), which is the swap `src/ess_anims.lua` already makes for an OppMove.
- Depth: v22's z against the battlers' (bottom 1100, top 900) gives priority 1 (in front of both),
  4 (between them; new in `Core.layerOf`) or 0 (behind both).
- A battler's picture (the User / Target particles, and copies of it) zooms and turns about its feet
  in v22: the cel carries the picture's centre instead. A picture mirrored about an origin that isn't
  its middle is moved, since LÖVE mirrors about the origin.
- `SetInvertColor` is cel field 20, drawn with the subtract shader and the cel's own blend.
- A screen-sized picture (at least 512 x 288) on a side focus (Surf's water, on the user's side) goes
  by the screen, focus 4 (`focus_of`): a battler-focused cel follows where Gen 3 draws that battler,
  a few pixels off Essentials' place scaled down, so the picture missed the battle's edge.
- Full screen (owner, 2026-12-18: Surf stopped at the 240 x 160 battle under WoobleView's Fill
  Screen): WoobleView spreads a draw that covers the whole battle over the screen, and draws a move
  animation's pieces that cross or lie just past the battle's sides uncut (`freeDraw`, `hd.inAnim`:
  our task draws inside `Anim.drawParticles`). A picture as wide as the screen that doesn't cover the
  battle's height (Surf's rising water) got neither, so `beside` adds a mirrored copy either side of
  it (mirrored: each meets it without a seam). On a plain screen they draw past the canvas: nothing
  shows. Only Surf and Aura Sphere have one today. Particles past the sides (rain, sand) already
  show; covering backgrounds already fill it. Check with `PROBE_WIN=1280x720` on
  `tests/drivers/ess_anims_probe.lua` and WoobleView's Fill Screen on (NaviPlay off: its panel takes
  half the window).
- Every (picture, frame, origin) used is one cel of one shared sheet, `v22` (`cell = 0`: the rect's
  ox / oy are from the sprite's origin), shrunk by `SCALE` like the v21 cels and packed after them, so
  the v21 pages stay as they were. Sounds are `NDX_V22_<folder>_<name>` in the same sounds.ogg.
- Not baked, and reported by the build: a particle's mask (`MaskGraphic`: Harden, Iron Defense, Night
  Daze, the stat commons) and the scripts that tone or shake the battle's background (`darkpulse`,
  `earthquake`, `bulldoze`; the player doesn't draw the background). `protect`, `roost`, `swift`
  and `toxicspikes` are baked.

Cost: v22 emitters make many cels. With the owner's picks data/ess is 14.3 MB (was 7.5), 1.8 MB
zipped (was 1.1); Water Gun alone is 358 KB, 145 cels in a frame. A file loads only when its move
plays. The pack lacks one sound its Snowscape names (`Ice/Snowscape`): that cue is silent.
To compare: `python tools/build_ess_anims.py --no-sounds --v22-all` (never ship it), run
`tests/drivers/ess_anims_probe.lua` on both builds (`MOVES=...`, `FOE=1`) and
`python tools/ess_gallery.py <after> --before <before> --crop 90,210,560,520` (one GIF a move, both
side by side, a box to tick each). The pack's clone: `../../1SpriteReferences/Essen V22 Gen9 Animation Pack`.
Its Heart Stamp, Pounce, Toxic Thread and Trailblaze are of no use: those moves play as cart moves
here (`tools/move_map.py`).

#### On Gen 1 / Gen 2 (`src/gen12/ess_anims.lua`)

The same data plays on Red/Blue/Yellow and Gold/Silver/Crystal (owner, 2026-11-19: the same scope as
Gen 3, the pack's own recordings, full colour). Neither game runs a mod's code inside a move
animation, so `Ess12.register` (at load, after the moves have their looks) gives every move the pack
animates a cart animation that only takes its time:

- **Red:** `battle_anims:override(id, { seq = ceil(ticks / 10) x { effect = "SE_DELAY_ANIMATION_10" } })`
  (no `sound`), ending with the cart record's lasting picture rows (`Ess12.LASTING`: Minimize's blob,
  Explosion's hide) and, for Fly / Dig, `SE_SHOW_MON_PIC`. A cart record that swaps a picture
  (`SE_TRANSFORM_MON`, `SE_SUBSTITUTE_MON`) keeps the cart's. Status: `BURN_PSN_ANIM` (burn or
  poison by the battler's status when it plays), `SLP_ANIM` / `SLP_PLAYER_ANIM`, `CONF_ANIM` /
  `CONF_PLAYER_ANIM` (`Ess12.RED_COMMONS`).
- **Gold:** `scripts["ndx:<id>"] = { { "wait", ticks - 1 }, { "ret" } }` and `moves[id]`; a two-turn
  move's script starts `{ "if_param_equal", 1, <the cart's script> }`, so its first turn is the
  cart's. A cart script with a picture-swap op (`transform`, `raisesub`, `dropsub`, `minimizeopp`,
  `beatup`, through `call` / `jump`) keeps the cart's: Beat Up (and Gold's Minimize; Crystal's has
  none). `ids`: `ANIM_PSN`, `ANIM_BRN`, `ANIM_IN_SANDSTORM`, `ANIM_SAP` (`Ess12.GOLD_COMMONS`).
- A newer move's borrowed look no longer matters (`opts.newer`, the ids this mod registered).
  Curse, Bide, Transform and Substitute keep the cart's (`Ess12.KEEP`). Names: the pack's, else
  `Ess12.ALIASES` (PSYCHIC_M, HI_JUMP_KICK, FAINT_ATTACK, VICEGRIP), else the same name without
  underscores (THUNDERSHOCK, DOUBLESLAP, SOLARBEAM...).

`Ess12.install` (on game.ready) wraps the battle screen once per process (hub `BS.__ndxEss` on
`src.battle.BattleState` / `src.ui.gen2.BattleState`). `hub.current(b)` finds what plays (Red:
`animPlaying`, `animName`, `animAttackerIsPlayer`, `animPlayer.elapsed`; Gold: the script key
`startAnim` tagged on the runner, `anim.frames`, `env.battleTurn`, the param it started with) and
steps every Essentials frame since the last draw (3 ticks each), so a fast game speed keeps its
sounds. A two-turn move's first turn (param 1) draws nothing.

- **Drawing:** Red's `drawPicsLayer` and Gold's `drawPics` are wrapped: the background and the cels
  behind the enemy, the pictures (the band between them just before your mon's), then the front cels
  and the foreground. The field above the text box is all there is: Red's pictures are scissored to
  it, Gold's text box is drawn after. On Gold the cels are inside the panel the animation view bakes,
  so the cart's own scanline shakes move them too. Stage: centres `Ess12.CENTRE` (Red: foe 124,28,
  you 36,68; Gold: you 40,72), screen 160 x 144, cels at `CEL_SCALE` 0.9 of Gen 3's (the line is ~90%
  as long); planes scale by 160 / 240.
- **Battlers:** Red's `drawBattlerPic` runs under a transform about the picture's centre (offset,
  scale, turn) with the cel's opacity as the colour (Red draws a picture with the colour it is given);
  Gold's `drawPic` under the same transform, but Gold forces full opacity, so a battler under half
  opacity is not drawn. A frame without the battler's cel hides it, as Essentials does. Copies
  (patterns -3 / -4) draw the picture again at the cel (Red: with the arguments it was last drawn
  with). Fly / Dig's attack turn shows its user from the start (Red: the picture's `hidden`; Gold: the
  vanish latch `picHidden` / `vanishReveal`), as Gen 3 does.
- **Wide layouts:** Gold's draws `drawPics` inside its shifted field, so nothing changes. Red's
  (`WideBattle.lua`) draws each side in a clipped region of a 304-wide field: the stage moves each
  side by `Ess12.WIDE` (you +20,+8, the foe +136,0); the poses apply in the regions; the back band is
  drawn from your side's region (drawn first) with its offset and clip undone, and the rest from
  `battle.overlay` (`Ess12.overlayHook`, wrapped at load), scissored to the field (rows above 104).
- **Sounds:** the pack's recordings (a Gen 3 cart sound, Baton Pass's fallback, is skipped); a
  nameless one the attacker's cry (Red `Sound.playMoveCry`, Gold `Sound.playCry`). The level is the
  game's `sfxVol` (Red `game.save.options`, Gold `game.options`), the rate `Sound.rate()`. Decoded
  ahead on a queue of the hub's, stepped 2 ms a frame from the draw wraps: `battle.started` queues
  both parties' moves (`se`) and `commonSounds`, `battle.move_used` the move first; `battle.ended`
  drops them.
- **Known:** on Red's classic layout a background covers the HP boxes while it shows (they are drawn
  before the pictures, on the same canvas as the field).

Tests: `tests/gen12_ess_test.lua [version]` (every move resolves; each record / script takes its
animation's time; Fly, Dig, Minimize; the status animations; Beat Up kept; every pack sound ships; the hub
steps with the clock, poses the user, and lets go). Driver `tests/drivers/gen12_ess_probe.lua`
(`MOVES`, `FOE=1`, `WIDE=1`, `SHOT_EVERY`) in the shadow engine folder; 2026-11-19: Red classic and
wide, Gold classic and wide, Night Slash, Axe Kick, Surf, Dark Pulse, Ice Beam, Fly, Dig, Swords
Dance, Thunder, Poison Sting from both sides.

Rebuild with `python tools/build_ess_anims.py [--pack <dir>]` (Pillow, numpy, ffmpeg, and
pokeemerald-expansion beside this repo; `--no-sounds` keeps the converted sounds). Tests:
`tests/ess_anims_test.lua [game]` checks every file, sheet, cel, background and sound, resolves and
plays every move from both sides headlessly, the two-turn ones, the table animations, Curse and a
contest; `tests/drivers/ess_anims_probe.lua` plays them in a real battle (`MOVES=`, `FOE=1`,
`TURN=0`) and `tools/ess_gallery.py <shots>` turns the shots into a review page of GIFs.

## Type badges (option)

`src/type_badges.lua` draws a 12 x 12 badge per type beside each battle HP box: right of a foe's,
left of the player's, the second and third types 8 px down and out (corners touching). Every box
goes through the engine's `Healthbox.draw` (looked up on the module at call time), which skips a
hidden box, applies the slide-in and bounce, and hands the top left to `BattleChrome.drawEnemyBox`
/ `drawPlayerBox` / `drawDoublesBox`. Those are wrapped to note the box (only inside
`Healthbox.draw`; the Safari box is not noted), and `Healthbox.draw` to draw the badges after it.

- Placement uses `TypeBadges.EDGES`, where the box frames are in their top 8 rows (the shadow tail
  runs on below them, right of a foe's box and left of the player's): a foe's ends at x 92, the
  player's starts at x 9, both at row 2; the badges keep 2 px clear on either side. Measured
  from every cart's `pokemon/battle/healthbox_*.rgba`, singles and doubles: the same on all five,
  within a pixel. (Mod code may not read the ROM-derived cache files; see "Other mods' battle
  boxes" below for the pictures it does measure.)
- Types: the battler's `type1`, `type2` and `__ndxType3` (Forest's Curse), as numbers or names;
  a repeat is dropped, and `???` (9) only shows alone.
- The badges are on the battle's own UI canvas in their box's rows, so WoobleView's Fill Screen
  (which moves the UI's rows above y 66 up and docks the rest) carries them with their box.
  FRLG_VOXEL keeps its own reference to `Healthbox.draw`, so its battles show none.
- The wraps are process-wide (`Healthbox.__ndxBadges`); the option is read once and on
  `mod.options_changed`, never per frame. The badges' own code makes no garbage; LOVE's four draw
  calls make about 35 bytes a frame.

Tests: `tests/type_badges_test.lua [game]` (a stand-in `Healthbox.draw`: placement, slide-in,
hidden box, doubles, types, option), driver `tests/drivers/type_badges_probe.lua` (a real battle:
the badges' positions from the cart's box pictures, shots, garbage).

## Stat Hints (option `stat_hints`)

`src/stat_hints.lua` puts a chip per raised or lowered stat by each battle HP box: the label and the
stage's multiplier as a decimal rounded to hundredths (`(2+n)/2` or `2/(2-n)`; accuracy and evasion
`(3+n)/3` or `3/(3-n)`), green for a rise, red for a drop, in a rounded outline on white at 75%.
Every chip's text is built once (`TEXT[label][stage]`); a frame makes no string, table or closure.
It wraps `Healthbox.draw` and the three `BattleChrome` box draws the same way the type badges do
(process-wide on `Healthbox.__ndxStatHints`; `state.drawChip(text, up, x, y, w, h)` is the test
seam) and reads the battler's `stages` each draw, so the chips follow every move.

- Cause, then effect (`StatHints.holder`): every engine works a move out before playing it, so a
  stage is already changed while the move's animation and lines play. While a turn plays back the
  chips read a HOLD, a copy of the stages per battler (Gen 1/2: per side, with the battler it was
  taken for; another battler on that side shows nothing until it catches up). The hold is taken
  on every box drawn while nothing plays, and at these points while a turn plays:
  - **Gen 3:** "playing" is `AnimSeq.busy()`. Each action is worked out and played as its own
    sequence, and so is the end of the turn. A wrap of `AnimSeq.update`
    (`AnimSeq.__ndxStatHintsHold`) takes every battler on `Battle._st` when it returns true, which
    is before `after_anim_sequence` works out the next action.
  - **Red:** "playing" is queued rows, `current` or `animPlaying`. Each action is worked out when
    its queued row runs, so wraps of `BattleState:executeAction` and `:endOfTurn` (`hub.act`) take
    the hold first.
  - **Gold:** "playing" is the screen's `phase == "resolving"`. The whole turn is worked out first.
    A wrap of `Battle:useMove` (outermost call only) reads both sides' stages before the move and
    keeps them, weakly, on the first event the move makes (`state.marks`). A wrap of the screen's
    `advanceQueue` takes them into the hold when that event comes up.
  - **Tests:** `tests/stat_hints_test.lua` and `tests/gen12_extras_test.lua`. The probes
    (`stat_hints_probe.lua`, `gen12_stat_hints_probe.lua`) check in game that the new chip is not
    drawn before its move's "ATTACK ... rose" line has played.

- Placement (`state.spot`, `StatHints.layout`, game pixels): a foe's in rows under its box, from its
  left, 120 wide (`FRAME.enemy.rows`); yours in columns left of your box, past its type badges
  (`BADGES`), from y + 3 (a foe's third row ends on y + 2) to the text box (`TEXT_TOP` 112).
  Doubles: each box takes the band of rows whose top is nearest its own
  (`FRAME.doubles.bands`: the foes' at 0 and 29, 29 tall; yours at 66 and 89, 23 tall), columns
  outward of its badges, held on the screen (`spot.right`). No chip crosses `SPLIT` (row 66),
  where WoobleView's Battle Fit splits the UI in singles; in doubles its split is row 58, between
  the foes' bands and yours.
- Two ways to draw, picked by option `stat_hints_look` (`smooth` default, `pixel`; main.lua passes
  `opts.smooth`, `state.hiWanted()`). Smooth: the chips are measured in LOVE's own font
  (`StatHints.HI`: 6 tall, size 5, pad 1), queued while the boxes draw (`StatHints.enqueue`, slots
  reused), and drawn from `render.hud` (main.lua's hook, `state.hud`) at window resolution: where
  WoobleView's `exports.uiMap()` (gen3-hd-sprites 0.8.6+, `exports.features.uiMap`, found with
  `mod.find`) says it put the UI canvas this frame (banded: a chip above `map.split` goes with the
  top band, clipped to `topBox`), else by the Renderer's own UI canvas blits, noted by a
  `Renderer:blitCanvas` wrap (`Renderer.__ndxStatHintsBlit`) -- WoobleView or not. Fonts are cached
  by pixel size. Three `render.hud` calls in a row with chips but no map and no blit (a mod that
  presents the UI its own way), or a full queue (no `render.hud`), set `state.hiBroken`: pixel chips
  until an option change (`state.resetHi`). Pixel: a 3 x 5 font of our own, each chip an image
  made on the CPU once per text (`StatHints.PIXEL`: 9 tall), drawn on the UI canvas.
- Red to Crystal (`src/gen12/stat_hints.lua`) use the pixel chips by their HUDs (`CLASSIC`,
  `WIDE1`): a foe's under its HUD from (8, 33), yours in rows ending at x 152 above your HUD
  (row 47), 64 wide (clear of the foe's chips), further rows above. Stages come from the
  mechanics layer's `A:stage` (Red's Sp. Def is ours). Red draws with the HUDs (`drawHUDs` +
  `drawZonePass` hub `BS.__ndxStatHints`) or from `battle.overlay` in the wide layout; Gold after
  `drawEnemyHud` / `drawPlayerHud` (`GS.__ndxStatHints`).

Tests: `tests/stat_hints_test.lua [game]` (text, every move redrawn, singles and doubles placement,
seven changes on all four doubles boxes, the split row, the window-resolution path by the
Renderer's blit and through a stub WoobleView, the fall back to pixels, both options, garbage), drivers `tests/drivers/stat_hints_probe.lua` (Emerald: Swords
Dance twice through the battle's menu, singles and doubles, every chip clear of every box) and
`tests/drivers/gen12_stat_hints_probe.lua` (Red / Gold: Shell Smash, then Swords Dance).

## Other mods' battle boxes (Facets)

Facets' BATTLE UI box sets (XY, DP, HGSS, BW, B2W2, GAIA, PLATINUM, the ZEKE recolours...) swap their
own healthbox pictures onto `BattleChrome` (`_enemyBox`, `_playerBox`, `_doublesOpponentBox`,
`_doublesPlayerBox`) for the length of each `Healthbox.draw`, at the same 128 x 32 / 128 x 64 sizes
and top left, but with their own frames: DP's foe box runs to x 99 with an arrow out to 105,
HGSS's sides slant, BW and B2W2 start at row 4. On Red / Gold (its `classic_hud.lua`) it draws a
Gen 3 box in place of each HUD in the wide layout only: Gold from `drawEnemyHud` / `drawPlayerHud`,
Red from `battle.overlay`, hiding Red's own HUD through `battle.status_hud_visible`.

- `src/box_shape.lua` measures a box picture once (weak cache by picture): each row's first and
  last drawn column. A LOVE Image is drawn onto a small canvas of its own and read back
  (`push("all")`, `newImageData`); ImageData (and test stubs with `getPixel`) is read as it is.
  Nothing is saved or shipped and no file is read. The canvas is made with `{ dpiscale = 1 }`.
  LOVE's default is the screen's DPI scale (2.625 on many Android phones), which read every edge
  back 2.625× too far out. That was 1.15.0's Android bug: badges far right of the foe's box and on
  yours, the foe's chips down by your Pokémon. A read-back larger than the picture is still
  sampled at each picture pixel, so the shape is always in the picture's own pixels.
- Gen 3: the badges' and chips' box wraps note the picture on `BattleChrome` as the box draws
  (whichever side of our wraps the swap happens, so a second game in the same run, where Facets'
  wrap ends up outside ours, still works). `Shape.likeGame` keeps `EDGES` / `FRAME` for a picture
  whose top 8 rows end where the game's do (the game's own on all five carts, measured: 20 of 20,
  and the recolour-only sets); any other goes by `Shape.badgeSpot`, which clears the frame on each
  badge's own rows, and `StatHints.spotByShape` (chips outward of the badges, under the foe's box
  past `max(bottom + 2, badge rows)`). In doubles the partner's box (same picture, offset from
  `Healthbox.CENTERS`) counts too: the taller sets' boxes reach into each other's rows.
- Gen 1/2: `Shape.watch(fn, ...)` runs the HUD draw (Gold's hub wraps) or the overlay's `next`
  (Red's overlay hooks, now at priority 1 so they run outside Facets' priority-0 wrap) with
  `love.graphics.draw` swapped for a recorder of 128-wide box pictures (`Shape.seen.enemy` /
  `.player`: picture, x, y; nested watches share the outer's notes; the draw is put back on an
  error). The badges then stack beside that box (`badgeSpot` with dx 0), the foe's chips start
  under it and yours end at its right edge above it; on Red a seen box counts as shown even though
  `statusHUDVisible()` says no.

Tests: `tests/box_shape_test.lua [game]` (Facets' DP and HGSS rows as stubs: shapes, badge spots,
the watch, the badges and chips by a swapped set in singles and doubles, a recolour kept in place,
a swap outside our wraps), `tests/gen12_extras_test.lua` (Red's overlay and Gold's HUD calls with
a mod's boxes drawn). In game: `tests/drivers/stat_hints_probe.lua` checks every chip and badge
against the picture actually drawn when it is a mod's (`WANT_MOD_BOXES=1` fails a run where the
set did not apply); run with Facets on and `gbcHud` set to a set (DP and HGSS: 0 failures on
Emerald, 2026-11-16), and `gen12_stat_hints_probe.lua` on Red / Gold with Facets' boxes and
`battleLayout = "wide"` (0 failures).

## OmniUI (`src/omni.lua`, Gen 3)

OmniUI (1Jamie's `omni_ui`, optional; checked against 0.5.2, 2026-12-09) hides the battle's own HP
boxes (`battle.status_hud_visible` false: `Healthbox.draw` is never called, so neither the badges nor
the chips draw) and redraws the Summary and the PC. Its public API (`mod.find("omni_ui").exports`, a
copy of `PublicApi`) is used instead, installed at the end of main.lua's priority-1 `game.ready`
(OmniUI loads after us, priority 100). 0.5.1 answered our issue (1Jamie/omni_ui#1): Fairy on Gen 3,
the Pokedex to `Dex.NATIONAL_MAX`, the card's size and battler handed to badges, a second player
card, a category provider, a PC badge hook. Each call below is used only when the API has it, so
0.5.0 still works as before.

- `registerBattlerBadge` (one per side): `render(slot, x, y, theme, w, h, raw)`: OmniUI's battler
  info, the card's top left, and from 0.5.1 its size and the live battler (`slot.raw`). On 0.5.0
  (no `w`) the size is its old formula (`Omni.cardSize`: width clamp(0.44 x window, 160, 260);
  height 62 / 52 a foe's, 76 / 64 yours) and the battler is found as its Gen 3 adapter fills its
  cards (a foe's from `st.enemy`, the second foe's from `battlers[3]`, matched by species and level;
  yours from `st.player`). Items: the types (as TypeBadges reads them) as pills in
  `TypeBadges.COLORS`, then the Stat Hints chips (the hold while a move plays, as the HP boxes'
  chips), each `Layout.drawBadge` in the "tiny" font, 16 tall, flowing at the card's width: under a
  foe's card, upward above yours. In doubles OmniUI stacks a side's two cards 4 px apart (32 / 38
  tall), so a card that short (`Omni.STACKED`, OmniUI's own compact test) gets its rows BESIDE it
  (`Omni.flowBeside`): toward the middle of the window, up to two cards wide, two rows at most
  (what does not fit is left out, never drawn over the next card). The options are the badges' and
  the hints' own `enabled` (`Healthbox.__ndxBadges` / `__ndxStatHints`).
- `registerMoveCategoryProvider` (0.5.1+): `hub.category(moveId)` -> "PHYSICAL" / "SPECIAL" / nil.
  OmniUI names a move by its display name in capitals with "_" for spaces (its battle cards also
  drop punctuation), so the number comes from a map of `Pokemon._moveNames` keyed the same way.
  Move Split on: `Types.__ndxSplit.categoryOf(num, st)`; else the engine's own split by type
  (`Types.isPhysical(row.type)` for a row with power), which also fixes a Fairy attack reading as
  a status move (OmniUI's own table ends at Dark). Rows are read from `Pokemon._battleMoves`
  directly: `Pokemon.battleMove` tries to load them where there are none (headless). OmniUI asks
  its providers in turn and ours registers first (priority 1), so a card that states its own class
  is skipped: Galar Rising's Max Move cards carry the base move's as `mrClass`, which its own
  provider answers (by type the Max Move would read as its own type, not its base move's class).
- `registerStorageBadge` (0.5.1+): `render(mon, rightX, infoY, rightW, bodyH, theme, game)` on the
  PC's inspector (landscape only): a G-MAX badge in the picture frame's top left for a Pokemon that
  can Gigantamax (`mon.raw`), as `DS.installPc` marks the game's own PC.
- `registerSummaryTab` `woobledex_dynamax`: `draw(game, mon, rx, ry, rw, rh, theme)`, `mon.raw` is the
  party mon: Dynamax Level gauge, HP multiplier, G-Max Factor and its move; "can't Dynamax".
- OmniUI's registries outlive a game switch: one badge per OmniUI (`Healthbox.__ndxOmni.registered`,
  keyed by its `registerBattlerBadge`), renders asking the hub (the newest install's), every render
  checking `GameVersion.generation() == 3`; src/gen12/main.lua takes the tab off on Gen 1 / 2.

Gap left on OmniUI's side (its API cannot reach it): its Pokedex has no FORMS page. Max Raids'
Dynamax mark on these cards is Max Raids' own (it still sizes the card by the 0.5.0 formula).

Tests: `tests/omni_test.lua [game]` (a stand-in API, both call shapes: places, wrapping, the handed
size and battler, stacked cards, the options, the hold, the move labels, the PC mark, one
registration, Gen 1 draws nothing, the tab). In game: `stat_hints_probe.lua` with
`national_dex_gen3,omni_ui` (shots; its own checks fail, they watch the game's HP boxes): singles
and doubles on Emerald with OmniUI 0.5.2, 2026-12-09, plus a scratch driver for the labels (Fire
Punch, Moonblast, Growl through `MoveDatabase.getCategory`) and the PC mark (`BoxStorageUI.show`).

## Kanto Gear (`src/gear.lua`, `src/gear_screen.lua`, Gen 3)

Kanto Gear's GEAR and FULL GEAR battle views hide the game's move menu and HP boxes and draw cards
of their own. A Gear with the `battleUi` API (api 1, Kanto Gear 4.8.0 on; our PR
AverageConsumer/kanto-gear#59, first in 4.8.0 Preview 2; `main.lua` asks `mod.find("kanto_gear")`)
is told what we add to those (`src/gear.lua`, installed on `game.ready` after OmniUI's hookup): a battler's
types and mark, the Stat Hints' chips, the Z-Move cards, the type hint, the move class, and the
power-up button (its state and press). `Ui.__ndxGearHost` (the Gear's `hosting()`, `U.gearHosted`)
says when the Gear has the move menu; the game's own button still shows then (owner, 2026-12-20),
on the game screen's bottom edge since the Gear hides the bar (`U.watchBar` / `U.buttonY`).

The themed move screen (`src/gear_screen.lua`, 2026-12-20; the Gear's `registerMoveScreen`, feature
detected): while a power-up is picked (`U.card()` picked: Mega, Ultra Burst, Z-Power, Terastallize,
or Max Raids' Dynamax) `active()` answers a key (`mega`, `ultra`, `z`, `tera:<TYPE>`, `dynamax`)
and the Gear calls `draw(screen)` in place of its own move screen, on its 240 x 216 canvas. The draw
lays a backdrop of the change (mixed with the skin's `colors.bg`, Light or Dark; Pokégear's stripes
or C-Gear's hex dots on top), then the Gear's own pieces (`screen:drawStatus()`, `screen:drawCard(slot)`
at `screen.cards`, its taps' fixed rects), a glow under and a trim over each live card (moved with
the Gear's press when `H:isPressed`), and the button at `screen.actionRect` with the change's icon
moving (the gimmicks' atlas through `U.pageOf`; Tera through `U.drawTeraIcon`; Dynamax's
`assets/ui/icon_dynamax.png`). It asks the Gear to repaint (`H:wantAmbient(S.HOLD, S.FAST)`), which
does nothing with the Gear's UI motion off: then it is a still picture. The Gear protects the draw
(a failure falls back to its own screen and switches ours off until the next game). Per draw: no
tables or closures of ours (the Gear's own helpers allocate); `tests/gear_test.lua` measures it
with the JIT off (a trace being compiled counts as memory too).

The Gear's side lives in its repo (`runtime/battle_extensions.lua` `registerMoveScreen`
/ `drawMoveScreen`, `runtime/battle_views.lua`'s `moveScreen` table). In game:
`tests/drivers/gear_screen_probe.lua` (Kanto Gear 4.8.0+ on, display combined and stacked; OmniUI, WoobleOS,
Max Raids off): every theme Mega / Z / Tera in both skins, Light and Dark, GEAR and FULL GEAR, and
a Gear without the API (the button on the bottom edge). 0 failures on Emerald, 2026-12-20 (Gear
Link, the fork the API was built on) and 2026-12-22 (Kanto Gear 4.8.0 Preview 2). With
OmniUI on, the Gear did not take the panel in that run (OmniUI's deck stays, our button on it).

## Art

Pictures (battle, summary and Pokédex) come from a sprite mod:

```lua
local dex = mod:find("national_dex_gen3")
if dex then
  dex.exports.setArtProvider(function(speciesId, side, slot, shiny, kind)
    return mod.assets:path(side .. "/" .. speciesId .. ".png")  -- or nil
  end)
end
```

`side` is `"front"` or `"back"`; `shiny` is true for a shiny Pokémon's picture and `kind` says
where it is drawn (`"battle"`, `"dex"`, ...), both from the engine's `pokemon.sprite` ctx (a
provider written for three arguments ignores them). Return a PNG path (the engine centres and
crops it to 64×64), or nil to let the next provider answer.

## Pokédex counts the game took as vanilla (`src/dex_counts.lua`, 2026-12-17)

The owner's report: the continue screen and Oak's Aides showed vanilla counts. FireRed to Emerald
only; the whole sweep of the engine's other counts (Red to Crystal's form double counting, the
#386 completion checks) is in TODO.md.

- **Continue screen.** `core/Game3.lua` builds FireRed / LeafGreen's boot screen with
  `Boot.continueInfoFromSave` (`Dex.summaryCount`) BEFORE emitting `game.ready`, so neither the
  National Dex option (`src/national_unlock.lua`) nor the form filter (`fixups.installFormDex`)
  was in. `DexCounts.watchBoot(family)` runs at LOAD (mods load before the boot screen is made) and
  wraps `Boot.continueInfoFromSave` to remember the save it counted; `DexCounts.install` (in
  `installTypesAndDex`, after `NationalUnlock.install`) counts it again into the same
  `boot.continueInfo`. Emerald (`rse/main_menu_rse.lua`) and Ruby / Sapphire (`rs/main_menu.lua`)
  count with their own local national check, which skips `Dex.nationalEnabled`: their
  `continueInfoFromSave` is wrapped so that, once the National Dex is on (story or option), the
  number is `Dex.summaryCount`. Without it the game's own Hoenn count is kept. The launcher's
  save list (`SaveData.slotSummary`) runs with no mod loaded and is left as it is.
- **Oak's Aides** (FireRed / LeafGreen, 10 / 20 / 30 / 40 / 50 caught): the cart's scripts
  `setvar 0x8004, 0` and `specialvar 0x800D, GetPokedexCount` (special 212), then compare 0x8006.
  Specials are copied into `Natives.ALLOW` at `Natives.bind` and no hook overrides one, so
  `Natives.special` is wrapped once (hub `Natives.__ndxDexCounts`). A call is an Aide's when the
  mode is Kanto and the op after it (`Space.vm.scripts[ctx.pc.listKey][ctx.pc.index]`; both of
  Space's VMs share that table) is `buffernumberstring 2, 0x8006`; Oak's National Dex check
  (60 Kanto) and the PC rating copy 0x8005 first and keep the Kanto count. On both carts that
  matches exactly the five Aides. The Aide then gets `Dex.countSeen` / `countCaught` in National
  mode (forms once, through the form filter) in 0x8005 / 0x8006, which live in
  `ctx.specialVars`, not the store.
- Test: `tests/dex_counts_test.lua [game]` (all five carts).

### Red to Crystal: targets (`src/gen12/dex_targets.lua`)

Red and Gold count by walking `save.pokedex`, where every species is. A count that only shows a
number keeps every kind (continue screen, save panel, trainer card, Oak's Aides); a check of a
COMPLETE Pokédex counts the game's own species, those whose `dex` is 1..151 (Gen 1) or 1..251
(Gen 2) in the running game's species table (`Targets.CART`). Wraps, made once per process (hub
`GameVersion.__ndxDexTargets`, re-pointed at the running mod's game on install):

- Red / Blue / Yellow: `OverworldState.dexRating` (Oak's PC and lab rating) and `Diploma.renderPrint`
  (Yellow's printed diploma, Mew picture at exactly 151) run under `Targets.withOriginals` (the
  tables swapped for copies of the game's own species for the one synchronous call, put back even
  on an error); `HallOfFame.dexSeenOwned` answers the counts; the Celadon Mansion 3F game designer
  and Yellow's graphic artist count through a local function, so `map_scripts` talk records (at
  load) run the base script (`data.scripts.flavor.celadon_mansion_3f`) under the swap.
- Gold / Silver / Crystal: `World.readVar` for VAR_DEXCAUGHT (0x05; the only script reading it is
  the game designer, `ifgreater 248`), `Specials.dexCounts` (Oak's PC menu) and the
  `ProfOaksPCBoot` special (both `Specials.ALL`, which the VM calls, and `Specials.HANDLERS`, which a
  later `Specials.merge` copies into ALL).
- Four digits: Red's continue (128, 104) and save panel (128, 48) print `%3d` ending on the box's
  edge, so a `Font.draw` wrap starts a four-digit number at x 120 there (the Pokédex screen
  right-aligns its counts, never at 128). Gold: `Chrome.printThrough` moves a four-digit number one
  tile left while `MainMenu:drawSavePanel`, `SaveMenu:drawPanel` or `TrainerCard:drawCard` draws
  (hours too).
- Test: `tests/gen12_dex_targets_test.lua [version]`.

## The WOOBLEDEX options row (`src/options_row.lua`)

A `ui.options.rows` wrap appends one row (`id = "national_dex_gen3:options"`, value "N OPTIONS", the
count of the schema this game defined) to the game's own OPTIONS list on every game: Red's and
Gold's `OptionsMenu` and Gen 3's three option screens all raise the hook, and a row in no group
lands after the engine's ordered rows (after MODS). A opens the mod manager and moves it onto this
mod's settings page through the manager's own steps, since no API opens one mod's page:

- Gen 3: `src.ui.game3.mod_manager` `show({ game })`, then its `_mgr` (a `ManagerState`);
- Gen 1/2: `Screens.push(game, "ManagerState")` (the stack's push runs `enter`, which fills `byId`);
- then `m:openOptions(m.byId[mod.id])` and `m.backStack = {}`, so B (`goBack`) pops the manager
  straight back to OPTIONS instead of to the mod list.

Values go through the manager's `setOption` (save options, the loader's copy, the file and
`mod.options_changed`), so nothing here stores a setting. Any step failing leaves the manager on
its list, as MODS does. Not wired in the Gen 3 save editor. Test: `tests/options_row_test.lua [game]`
(the real Gen 3 manager and the real `StateStack`; 84 checks over seven games).

## API (`mod.exports`)

| Export | Returns |
|---|---|
| `isActive()` | always `true` |
| `provider()` | always `"national_dex_gen3"` |
| `listSpecies()` | `{ { dex, id, slot, name, legendary, mythical, ultraBeast } }` (`ultraBeast`: true on the 11 Ultra Beasts, which PokéAPI flags neither legendary nor mythical; `ULTRA_BEASTS` in tools/build_species.py, written only where true) |
| `slotOf(idOrDex)` | the running game's slot |
| `idOfSlot(slot)` / `listForms()` | (apiVersion 2) a slot's species id, and the registered forms (a form has `baseSpecies`) |
| `evolutionsOf(idOrDex)` | `{ id, dex, evolvesFrom = { id, methods }, evolvesInto = { … } }`, also for a cart species that gains a step into a new one, e.g. `evolutionsOf("RHYDON")` |
| `registerOwned(session)` / `formLabel(slot)` | (apiVersion 3) Register Owned's step as the game's Pokédex runs it on opening (every party and PC Pokémon marked caught; `0` while the option is off), and a form's name as the FORMS page shows it (`"GALARIAN"`, `"RUBY CREAM"`; `nil` for a base species). For a Pokédex that opens in the game's place (WoobOS) |
| `gimmicks` | (every game) Mega Evolution, Primal Reversion, Ultra Burst, Z-Moves and Terastallization: see "Battle gimmicks" below |
| `setArtProvider(fn)` | registers an art provider |
| `battleHud` | (Gen 3, by presence) `{ api = 1, types(b), mark(b), chips(b), zPower(b) }`: what a battler's HP box says, for a mod that draws the boxes itself (WoobOS's Battle UI): its types as the badges show them (engine type ids), its mark `{ label = "MEGA" / "ULTRA" / "PRIMAL" / "TERA", type }`, its Stat Hints `{ text, up }`, whether its Z-Power shows. `nil` for nothing to show or that option off; the tables are used again, so copy what's kept (`Gear.reader`, src/gear.lua) |
| `setDexPeek(fn)` | `fn(speciesSlot) -> true` lets that unseen species open in the Pokédex in a limited view (number shown, name dashed, "?" picture, no cry, only the AREA page). `nil` turns it off. Modern Spawns uses it |
| `artHeightOf(idOrDex)` / `artHeights()` | (1.17.0, by presence; every game) each WoobleSprite front picture's measured size in metres, for height charts (WoobleOS's Pokédex): `{ id, dex, slot, pokedex, standing, art, width, long }`. `standing` is the resting picture feet to top (the height to draw beside a person), `art` feet to the top over the whole animation (WoobleView's battle size), `long` when the Pokédex number is a length. A string is a sprite id (`"VULPIX_ALOLA"`, `"MEOWSTIC_FEMALE"`), a number the base species' National number. `src/art_heights.lua`, `data/art_heights.lua` |

## Achievements (`src/achievements.lua`, `data/achievements.lua`)

34 achievements in Recomp Achievements (its provider API 1.x, `docs/PROVIDER_API.md` in that mod;
`optional_dependencies` keeps it loading first). Without that mod, `mod.find` returns nil and
nothing runs. Ids are saved by that mod (`mod:national_dex_gen3:<id>`): never change or reuse one.

- **Every one is a progress achievement counted from the Pokédex**, never from our own
  counters: nothing of ours is saved, a save from before this is credited when it loads, and
  catching, evolving, hatching, trading and Register Owned all count the same way.
- **The definitions** in `data/achievements.lua` combine `range`, `dex` (a group name or a list),
  `flag` (legendary / mythical: the cart's 386 from `groups`, the newer species from their own
  flags), `forms` (`"all"`, or `"regional"` with an optional `region`: a form whose `form` starts
  with ALOLA / GALAR / HISUI / PALDEA), `family` (a base species id plus its forms) and `goal`
  (a milestone). `Achievements.build` turns them into National numbers plus form ids; the goal
  is the group's size, worked out at load. `hidden = true` makes it a secret ("???" in that mod's
  list until earned): `gen10_starter`, any one of Browt, Pombon or Gecqua registered.
  `Achievements.NATIONAL_MAX` (1034) is only the bound a definition may name; the National Dex
  ones name #1-1025 themselves.
- **The reader** each path hands over: Gen 3 reads the session's Pokédex by species slot
  (`P.speciesFromNational`, a form's own slot; fixups' form wrap marks the base too), Red and Gold
  read `save.pokedex` (Red `owned`, Gold `caught`) by species id, a form by its own id, the
  National number from `data.pokemon[id].dex`.
- **Progress is written only when it changed**, on the achievements mod's `ready` event,
  `save.loaded` (both reset the cache), and after a catch, evolution, trade, battle, map change or
  closed screen. A refresh is one pass over 1025 numbers and 128 forms. Reaching the goal unlocks
  it; the record then keeps no count.
- Test: `tests/achievements_test.lua [game ...]` loads the real Recomp Achievements beside this
  mod (FireRed, Red and Crystal by default) and attaches a save through `save.loaded`.

## The games' own paths (gap audit, 2026-11-16)

An audit of moves, abilities and held items on both families found the same two causes behind
most gaps; keep to these when adding a mechanic:

- **A hook only counts where something asks it.** The shared held-item family
  (`src/held/effects.lua`) registers hooks every game must consult. Gen 3's core asks them at its
  seams in `src/held/gen3.lua` (`battle.damage` for `dropTypes`, `Effects.run` for
  `screenTurns` / `weatherTurns` via `hub.lengthen`, `Secondary.set` for Covert Cloak, Hit.run /
  `Engine.moveEndEffects` for Protective Pads, an `Adapter.new` heal wrap bracketed around the
  drains for Big Root); `src/move_field.lua` asks `terrainTurns` / `ungrounded` through
  `heldHook`. Other Gen 3 modules reach a battler's item through `HeldItems.__ndxHeldHub.kindOf`.
  The Gen 3 adapter's `weather()` goes through `Rules.weather.kind` (Rain Dance's weather is
  "RAINY").
- **A guard on one seam misses the game's other paths.** Gen 3 forces statuses past
  `canApplyStatus` (Rest, the drowsy turn, `Abilities.applyStatus`): `terrainGuard` and
  `More.statusGuard` (which includes `RealAbilities.guarded`) are asked at each. On Red to
  Crystal the games write confusion, flinches, Rest's sleep, drains, residual damage, multi-hit
  counts, Protect, Roar and their own Spikes / sandstorm directly: the before-move snapshot
  (`src/gen12/mech/abilities_more.lua` `snap`) notes confusion and flinches and the after-move
  corrects them (blockStatus, noFlinch, statusInflicted, the drain hooks); the adapters wrap
  `Status.residualStatus` / `residualSeed` (Red: corrected after, they return their lines) and
  `Battle.tickStatus` / `tickSeedAndCurse` / `spikesDamage` / `tickWeather` (Gold: decided before,
  they emit as they go), Red's `effectRecord` and Gold's `Effects.hitCount` (Skill Link),
  `Battle.moveEffectRecordFor` (Gold's Roar: the battle runs the merged record), and the field
  puts Protect / Substitute / Gold's screens aside for one move (Unseen Fist, Infiltrator).
- **Data the runner can't act on is not an effect.** `src/gen12/mech/abilities.lua`'s `BY_HAND`
  skips a kind for abilities written out (Flash Fire after absorbing, the charge abilities, Hadron
  Engine / Orichalcum Pulse under their terrain / sun); `gen12_mech_test`'s coverage counts an
  ability only when every effect's trigger and kind are ones the runner handles, or it is named
  in the code.
- **Tests that run whole moves.** `tests/move_gaps_test.lua [game]` resolves real moves through
  `Engine.resolveMove` (the real accuracy check and hit; a text sink that fails on a nil id),
  `tests/gen12_gaps_test.lua [version ...]` runs Red / Gold through `H.sim` and the games' own
  residual ticks. Compare damage inside one battle or through `damageMult`: a fresh battle rolls
  new stats and abilities, and Gold's simulator lifts every fourth roll.

## Abilities (Gen 3)

- `tools/build_abilities.py` `IMPLEMENTED` (append-only: a Pokemon's ability pair is by id) writes
  `data/abilities.lua`. Run it onto a COPY of the shipped file (`--out <copy>`, then compare every
  id): a fresh `--out` renumbers saved ids. The ids run 78-298 (298 Tera Shell, a form's only). Past 255 is safe where they live:
  the live species pairs (`P._abilities`, set by src/abilities.lua) and a Pokemon's own `ability`
  (the Ability Patch) are Lua numbers in saves that serialize the mon tables whole. The engine's
  species schema caps a record's `abilities` at 255, which is why the REGISTERED records keep the
  Gen 3 fallback ids. Every newer ability a Pokemon here has is real since 2026-12-10, Honey
  Gather included (`src/honey.lua`, below); `hidden_ability.lua` refreshes patched Pokemon on `save.loaded`, so an
  old save's stand-in becomes the real one.
  `src/abilities.lua` gives each its number, name, text and the species' pairs, answers
  `abilityOf` by species and slot (`RealAbilities.keyOf(b)`: the same without an adapter), and acts
  for its 52 (header).
- `src/abilities_more.lua` acts for the other 166, on the same seams plus a few more (its header
  lists them): `battle.damage` / `battle.crit` / `battle.accuracy` / `battle.turn_order` hooks
  at load; on game.ready wraps of `Adapter.new` (abilityOf for Neutralizing Gas and Mold
  Breaker's whole move, canApplyStatus guards and Corrosion, applyHpLoss + sayText for Magic
  Guard / Overcoat: a known indirect-damage message id with that battler as subject drops the
  loss and the message), `Damage.calc` (Unaware, Scrappy, Infiltrator, Refrigerate), `Hit.run`,
  `Effects.run`, the move context's `accuracyCheck` / `isProtected` (patched on its metatable),
  `Engine.resolveMove` / `selfHit` / `switchInEffects`, `Ab.switchIn` / `absorb` / `onDamage` /
  `endTurn` / `switchOut` / `runIntimidate`, `Secondary.changeStat` / `set`,
  `HeldItems.of` / `has` / `normal`, `RealAbilities.speedModifiers` / `priorityOf`, and the held
  items' core (`itemSuppressed`, `gluttony`, `ripen`, `ateBerry`, `noIndirect`). Process-wide
  wraps read the newest install through `Abilities.__ndxMoreHub`. It also sets
  `MoveField.startTerrain` / `MoveField.noIndirect` (Stealth Rock) and `MoveRules.weightScale`.
- The last forty (2026-12-10), where they sit: Magic Bounce sets the cart's `expMagicCoat` on its
  holder for the one move (resolveMove wrap; the bounce line is swapped in sayText); Mirror Armor
  sends a drop to `hub.mover` (the battler whose move is resolving) and turns Intimidate back in
  the runIntimidate wrap; Poison Heal is the poison chip's message id (heal, then drop the loss);
  Stalwart / Propeller Tail wrap `Engine.resolveTarget` with the foe side's Follow Me cleared and
  `hub.noRod` making Lightning Rod answer nil; Commander hides Tatsugiri with
  `semiInvulnerable = "VANISHED"` (re-set each end of turn) and skips its moves in resolveMove;
  Imposter calls the cart's `Special.transform`; Tera Shift is a real form change (`C.form` to
  `TERAPAGOS_TERASTAL`, slot 1288, battle-only, rule scope `battle`, `hp = true`, effect `tera`)
  marked `__ndxAbTeraShell` so it runs once; the form's ability is TERA_SHELL (forms table of
  data/abilities.lua), the damage check takes TERA_SHELL or a marked TERA_SHIFT; Receiver / Power of Alchemy and Commander's release ride
  `battle.fainted`, Ball Fetch `battle.ball_thrown`.
- Honey (`src/honey.lua`, held item 1505 HONEY, kind `plain` in tools/build_held.py, price 300 by
  `PRICE_OVERRIDES`): Honey Gather wraps `Prize.pickup` once per run (hub `Prize.__ndxHoney`, the
  newest install's `gather`), after the cart's Pickup, skipped where `rules.noPickup` (Battle Pike):
  each Pokemon with HONEY_GATHER (`RealAbilities.keyOf`) holding nothing finds it at
  ceil(level / 10) x 5 %. Use from the Bag: an `item.use` wrap (at load) answers HONEY with
  `ItemUse.setUpOnFieldCallback` + `"on_field"`, so the Bag closes and the field plays Sweet Scent
  (`FieldEffects.startSweetScent` -> `Field.finishSweetScent`). Gen 1/2: the item exists (Gold text
  in tools/gold_text.json) but does nothing, and Honey Gather is swapped for Pickup. Tera Shift is
  real there (2026-12-10): `cameIn` in src/gen12/mech/abilities_more.lua shows the form (scope
  `battle`, the line once a battle by `f.tera[mon]`), `v.ability = "TERASHELL"` (Red's battler record
  stays the Pokemon's own), `v.teraShell` for the damage rule when no form can be shown. Test
  `tests/honey_test.lua [game]`.
- Illusion changes only what is shown. `State.makeBattler` / `State.new` wraps set
  `b.__ndxAbIllusion = { species, name }` (the last party member that can battle, never itself),
  `State.displayName` answers the name, and a `Ui.draw` wrap lends the disguise's species to the
  battlers for the draw (nothing done unless the battle has an illusion: no per-frame garbage).
  The battler's own species stays for everything else (Exp., items, `abilityOf`). A damaging hit
  sets it `false` and clears the battle menu's cached "What will ... do?" (`Ui._promptFor`). Pictures
  another mod draws outside `Ui.draw` show the real Pokemon. Driver `tests/drivers/illusion_probe.lua`
  (Zoroark leading a Bulbasaur; Emerald and FireRed 0 failures 2026-12-10).
- Forms that change in battle have no registered slot: their stats go on `__ndxStat` (computed
  from hand-written base stats with the Pokemon's IVs, EVs, level and nature), which move_rules'
  Damage.calc wrap and `RealAbilities.effectiveSpeed` read; the picture stays.
- Tests: `tests/abilities_test.lua`, `tests/abilities_more_test.lua [game]` (whole moves through
  `Engine.resolveMove`: `ad.roll` low, `st.rng` high for the damage and critical rolls). Driver
  `tests/drivers/abilities_probe.lua` (a real battle: Intrepid Sword on entry, Mold Breaker's
  Earthquake on a Levitate Gastly, Disguise; Emerald and FireRed 0 failures 2026-11-13). The game
  hands `Engine.resolveMove` a side or slot, not a battler: resolve it with `State.occupant`.
  A species of this mod answers its own ability ahead of a battler's `ability` field: give one
  by `expTracedAbility`, as Skill Swap does.
- **Today's rules on Gen 3:** `tests/rules_today_test.lua [game]` has a case for each one that needed work, through whole
  moves. Moves and abilities are asked about through `C.flag` (data/move_flags.lua) and `C.abFlag`
  (data/ability_flags.lua), never through lists in the code.
  - `Moves.get` makes a new record at every call. A mark for the engine's own copy of a move goes on its row in
    `Moves._rom` / `Moves._linkRows` and comes off after the move (Magic Bounce).
  - The abilities a hit sets off act between the hits of one move too (`More.betweenHits`, from a wrap of
    `Hit.dealDamage`); Ruby and Sapphire end each hit themselves.
  - Revival Blessing asks for the Pokémon through the Baton Pass prompt (`chooseFainted`); while `st.__ndxRevive` is set,
    the wrap of `Commands.switchError` takes the fainted ones only. The menu says SEND OUT. WoobOS's party page goes by the
    same check. A link battle takes the first fainted one.
  - Simplified on purpose: Shed Tail's cost, Beak Blast's burn, Shell Trap's order, Grassy Terrain and Earthquake, Misty
    Terrain and confusion, Psychic Terrain and status moves, Population Bomb's accuracy, Foul Play and Body Press by
    type, Fairy Lock and forced switches, After You, Quash, Instruct, Ally Switch, Battle Bond. Magic Bounce doesn't send back a
    cart move called through Metronome.

## Garbage each frame (`tests/drivers/garbage_probe.lua`)

Anything that runs every frame (a per-frame hook, a draw wrap, the overworld's renderer wraps) should
make no Lua garbage of its own. The probe measures bytes made a frame in the real game: the
overworld standing still, a battle's menu with stat changes on both sides, and Gen 9 animations
playing. It holds the collector still while it measures. The engine steps the collector every frame
(`Game3.stepGC`, Gen 1/2 every fourth frame), and a `"step"` collects even while the collector is
stopped, so it swaps the global `collectgarbage` for one that ignores `"step"` / `"collect"`. Without
that, a small heap reads ~0. Run it with only WoobleDex in the game's mod list, and once with
WoobleDex off for the baseline. `PROFILE=1` charges each frame's garbage to the function that made
it (a call / return hook), plus the hook or event the engine was calling and the nearest WoobleDex
line on the stack. `JITV=1` writes the JIT's trace aborts by line.

What it found (2026-11-21):

- **The engine's call into a wrapped hook makes garbage on every call**, whatever the wrap does:
  argument packs and per-link closures in `Hooks:call`, and on Gen 3 the record views of
  `UnifiedCallbacks`. That's about 1 KB a frame per per-frame hook on Red / Gold and 3.5 KB on
  Emerald. So a per-frame hook (`input.step`, `render.hud`) is held only while it has work, through
  `src/hook_slot.lua`:
  - the vending machines' and the Day Care lady's `input.step` until they are placed (again on
    `map.entered` / `save.loaded`);
  - the vending screen's `render.hud` / `input.pointer` / `input.wheel` from `V.open` until the
    screen is closed;
  - Stat Hints' `render.hud` (WoobleView's window-resolution chips) from the first chip queued to
    the first frame with none.

  A slot is unwrapped from inside its own callback only after its `next()` has returned: the engine
  walks the chain by position.
- **Red's `battle.overlay` is one wrap per priority** (`overlay(priority)(hook)` in
  `src/gen12/main.lua`): the animations and the shiny sparkle at 0, the type badges and Stat Hints at
  1. Each keeps its hook shape; the links are made once.
- **A function on the frame's path that LuaJIT cannot compile** (one that makes a closure closes its
  upvalues on every return: "NYI: bytecode") leaves the engine's frame code around it interpreted.
  Day & Night's `ensureOutermost` ran every frame and made its wrap closure inline; the closure is
  made in `wrapBlit` now.
- **Our own draws make no tables:**
  - `src/ess_core.lua` reuses the layer lists and the shaders' colour tables.
  - Gen 3's battler tint (`palAffine`), Gen 1/2's poses and Red's picture records are filled in place.
  - Gold's both-pictures draw is a function of its own, not a closure.
  - Red's wide overlay looks `BattleState` up once.
  - The Gen 1/2 badges fill one id list.
  - Stat Hints keep the chip tables in `out.pool`: both boxes share one list.
  - Gen 1/2 `option()` reads with no closure.
- **Left as they are:**
  - `pokemon.sprite`, which the engine asks for each battler picture every frame: about 2.4 KB a frame
    in Gold / Emerald battles through our art link. Every player has a sprite pack that wraps it too.
  - Red's two overlay wraps in the classic layout: about 1.8 KB a frame, nothing to draw there unless
    a shiny comes out.

Figures, bytes a frame (WoobleDex off in brackets):

| Game | Overworld | Battle menu | Animations |
|---|---|---|---|
| Red | 6749 → 3383 (3494) | 15996 → 10718 (8591) | ~16.2K → ~10.8K |
| Gold | 6958 → 3913 (4103) | 14184 → 10390 (7489) | ~12.6K → ~8.6K |
| Emerald | 10640 → 7198 (7200) | 18763 → 15236 (12008) | ~19.3K → ~15.5K (the cart's own ~13.3K) |

## Technical limits

- Without an art provider, battles show whatever the engine decodes for an unknown slot.
- Cries come from `assets/cries/cries.pak` (the Gen 9 pack) by wrapping `Audio.playCry`; the
  cart's pitch/pan modes and the music duck are not reproduced.
- The mod raises the engine's `Dex.NATIONAL_MAX` (386) to 1025, because a mod enumerating species
  up to that bound (Kanto Gear's guide) would otherwise never see the new ones. On Emerald it
  also supplies a Pokédex entry (category and size, no flavour text) for each new species.
- Gen 3's evolution methods are a closed list of six on every Gen 3 game (the engine turns the
  `evolution_methods` registry off on Gen 3), so conditions like a held item at a time of day,
  a location, a known move or gender have no trigger to attach to; the mod adds stand-in
  conditions where it can (see the player guide).
- Level-up learnsets keep their modern length (9,302 rows across 639 species). Newer moves are
  real where `tools/build_moves.py` could build them (424 moves: 422 learnable plus the two
  battle-only form moves, Behemoth Blade and Behemoth Bash); the other 4 are swapped for the
  closest cart move (`tools/.cache/move_substitutions.txt`).
  TM/HM and tutor moves are Gen 3's own.

## Rough areas

Things that work but not exactly as in today's games, or are only partly verified.

- In-game (driver) checks cover Moonblast, Nasty Plot, Close Combat, Snow Warning, Wicked Blow,
  Heavy Slam, Mind Blown, Trick Room's turn order, Stealth Rock damage on entry, U-turn (through
  the real party prompt), Dragon Tail, Spiky Shield's and King's Shield's punishment and Soak, on
  Emerald, FireRed and Sapphire. Everything else is checked headlessly only (`tests/moves_test.lua`,
  `move_effects_test.lua`, `move_rules_test.lua`, `move_field_test.lua`, `abilities_test.lua`).
- Double battles: `tests/doubles_test.lua [game]` runs whole moves in a headless doubles state
  (battler ids 0 / 2 the player's, 1 / 3 the foe's): the entry abilities that read every foe
  (`C.foes` in abilities_more, `foesOf` in abilities.lua), the partner guards (Sweet / Flower /
  Aroma / Pastel Veil, Flower Gift; `C.partner`, `partnerOf`), Cotton Down on everyone around,
  Mind Blown's half paid once a move (`M.__ndxHalfPaid`: Hit.run runs per target), Life Dew,
  Matcha Gotcha, Expanding Force (an `Engine.forEachTarget` wrap runs the move as MOVE_TARGET_BOTH
  for the one use on Psychic Terrain), Storm Drain (an `Engine.resolveTarget` wrap, as the cart's
  Lightning Rod), and the held items' `A:foes` (Adrenaline Orb, Mirror Herb; an adapter without
  `foes`, Gen 1/2's, keeps the one foe). Anything aimed at more than one Pokemon: never
  `ad:foeOf` (one foe), use the foes / partner helpers. The turn stamps (Sucker Punch, Payback, Bolt Beak, Fusion Flare/Bolt) and the switch-out moves
  were written with singles in mind.
- Protection variants keep their own "used last turn" streak; the cart's Protect after one of
  them doesn't see it (and vice versa). Shed Tail makes the cart's Substitute (a quarter of HP,
  not half). Phantom Force / Shadow Force vanish with a kind of their own (`"VANISHED"`): only
  this mod's wraps make attacks miss them, so a cart status move can still reach them.
- Ability changes write `expTracedAbility` (+ `ability` for the AI); Simple Beam gives "SIMPLE",
  which nothing in the cart's battle engine implements, so it works as "no ability". Power Split
  / Guard Split / Power Trick / Speed Swap keep their numbers on the battler (`__ndxStat`, read by
  this mod's damage wrap and turn order only); the cart's own speed ties and the AI's estimates
  read the real stats.
- Wonder Room swaps DEFENSE and SP. DEF in this mod's damage wrap only; Magic Room hides items
  from `HeldItems.itemOf` (the battle's reads), not from the Bag. Fairy Lock uses `canSwitch` /
  `canRun`, so a Roar-style forced switch still works.
- Fling's powers cover the items Gen 3 has (a berry is 10, an unlisted item 30) and the item is
  used up (as in the real games); Natural Gift uses the Gen 6+ 80/90/100 table. Bug Bite / Pluck
  remove the foe's berry without eating its effect; Belch remembers a berry eaten since the
  battler came in (`expUsedHeldItem`). Beak Blast is a plain hit (no burn on contact); Shell Trap
  needs a physical hit taken this turn but doesn't go last.
- Gen 3 splits physical/special by type: Foul Play (Dark) is a special hit with the foe's Attack
  standing in for Sp. Atk; Body Press / Secret Sword / Psyshock swap into the stat the move's
  type reads; Dragon Tail is special.
- Trump Card: the AI's damage estimate reads PP before this use's PP comes off.
- Population Bomb is 10 hits on one accuracy roll; Scale Shot's stat change applies once.
- Rage Fist's count is kept on the battle, keyed by the party mon (survives switches, never
  saved); Last Respects counts the user's side's faints this battle.
- Hazards: Defog clears both sides' hazards and the foe's screens; the cart's Rapid Spin clears
  its user's side. Toxic Spikes ignore Safeguard (as in the real games); Misty Terrain's guard
  applies.
- Terrains boost 1.3x (Gen 8+). Psychic Terrain blocks priority attacks, not priority status
  moves; Grassy Terrain does not halve Earthquake; Misty Terrain does not block confusion.
- Terrain guards (`terrainGuard`: Misty every status, Electric sleep) also cover what the cart
  forces past `canApplyStatus`: `Status.cantMakeAsleep` (Rest, the sleep moves), the Yawn move
  (`EXP_YAWN_EFFECT` in the `Effects.run` wrap), a drowsy Pokemon (battler phase
  `ndx_yawn_guard` before the cart's `yawn`) and `Abilities.applyStatus` (Effect Spore, Static).
  Turns and grounding ask the held items' core through `HeldItems.__ndxHeldHub` (Terrain
  Extender's `terrainTurns`, Air Balloon's `ungrounded`). Nature Power: `Engine.NATURE_POWER_MOVES`
  is a lookup table that answers the running battle's terrain (`Battle._adapter`) before the
  background. Secret Power / Camouflage: `Engine.terrainOf` answers ids 101-104 on a terrain,
  added to `EffectIds.SECRET_POWER_BY_TERRAIN` and `Setup.TERRAIN_TYPE`; Ruby / Sapphire's
  `effect_chance_rs.prepare` is wrapped (its table is local). Red to Crystal: Rest fails through `beforeMove` (`mech/field.lua`), Yawn asks
  `blockStatus`, Nature Power picks by terrain (`mech/power.lua`). Tests: `move_field_test`,
  `gen12_mech_test`.
- Tailwind and Trick Room order the two battlers the engine compares; ties keep the cart's coin
  flip. Both go through the real abilities' turn-order hook, so they need the abilities on.
- Evolution item icons are not verified in-game.
- `clock_test` / `lycanroc_test` fail when the local `options.lua` sets `clock_source = "device"`.

**Messages.** Lines Gen 3 has no string for are English text in code (hazards, terrains, Clear
Smog, Sparkling Aria, Mind Blown, several abilities). 12-letter names and both-box summary texts
are hand-written where the official ones don't fit; animations are borrowed from the closest
cart move (`look`); contest data for the newest moves is basic.

**Abilities.** Leaf Guard / Sweet Veil / Flower Veil don't stop a move's secondary status; Super
Luck doesn't stack with high-crit moves; Ice Body / Snow Cloak don't block hail damage;
Adaptability is approximated through the `battle.damage` hook.

**Engine-side** (not this mod's to fix; worth reporting upstream):
- The registry writes a new move's/species'/item's NAME into the index where the number belongs
  (`Schemas` `index.num[id] = id`); `src/moves.lua` puts numbers back after every write.
- Facade, Revenge and SmellingSalt never double through `Hit.run`: `calc_opts` passes
  `dmgMultiplier = 1` and damage.lua only doubles when that field is falsy. Confirmed headlessly:
  a burned Facade deals 17 where a healthy one deals 34 (the burn halves it, nothing doubles it).
- Removing the mod from a save whose Pokemon know its moves breaks that battle (`Moves.get`
  errors on an unknown number); the same holds for its species.
- Link play: the Fairy type changes the type chart fingerprint; cross-gen online has no type 18.
- Source patches (`dex_patch.lua`, `type_icons.lua`) match engine text exactly and fall back to
  the stock behaviour (logged once) when an engine update changes it.
- Re-running a screen's source on its live module redefines every function on it, so any wrap
  another mod put there first is lost (and a mod that wraps once behind a flag never wraps
  again). Load order can't prevent it: the loader puts the player's own saved order ahead of
  `priority`. `type_icons.lua` therefore keeps only `draw` from the copy and puts every other
  function back as it was, and the copy shares the screen's state (Emerald's
  `RseSummary._st`, Ruby/Sapphire's fields on the module). Up to 1.23.0 it replaced the lot on
  game.ready: OmniUI's Emerald Summary wraps (input, page, detail) were gone and its tabs stopped
  at MOVES, so DETAILS and DYNAMAX could not be reached. Test `tests/type_icons_test.lua`.

## Moves still substituted (4)

`tools/.cache/moves_new.txt` lists them. The engine fixes the turn order once per turn and has
no way to make a battler act out of turn or repeat a move mid-turn, and nothing lets a mod swap
two battlers' positions: After You, Quash, Instruct, Ally Switch. (Me First, Bestow and Teatime
are real since 2026-12-10, see "Parity gaps closed".)

## Gen 1 and Gen 2

Red/Blue/Yellow and Gold/Silver/Crystal get their own path. `main.lua` hands over to
`src/gen12/main.lua` when `mod.generation` is 1 or 2, before any Gen 3 module loads. A host that
names no generation stays on the Gen 3 path; the SDK's `loadMods` defaults to 1, so every Gen 3
test passes `generation = 3`.

- **Where things live:** Gen 1/2 code is in `src/gen12/` and data in `data/gen12/`. The existing
  `src/*.lua` and `data/**` files are not edited for this path.
- **Proof Gen 3 is untouched:** `tests/gen3_fork_test.lua [firered|emerald]` compares a fingerprint
  of everything a Gen 3 game gets from the mod with the one recorded before the fork
  (`tests/fixtures/gen3_fork_<game>.lua`).
- **Conflicts:** `manifest.json` lists `national_dex` in `conflicts`. The loader skips mods made for
  other games before it weighs conflicts (`Loader:_gateGeneration`, then `_enforceConflicts`), so the
  conflict only matters on Gen 1/2. There, WoobleDex is the one that steps aside.
- **Options:** the manifest's `options_schema` is Gen 3's. The Gen 1/2 path declares its own list
  with `mod.options:define`, which the Mod Manager reads first.
- **Tests:** `tests/_gen12.lua` builds a Red/Yellow (Gen 1: every generated module plus
  `Data.seedDefaults`) or Gold/Crystal (Gen 2: the keys `Game2` builds) dataset from the imported
  cart. The `tests/gen12_*_test.lua` suites (load, data, types, moves, battle, species,
  evolutions, art, api, extras) run on red, yellow, gold and crystal (name others on the command
  line).

### The Gen 1/2 data (`tools/build_gen12.py` -> `data/gen12/`)

Generation-neutral: `src/gen12/` shapes it for the running game. Red has species #1-151 and
moves #1-165, Gold #1-251 of each; the data covers everything past that.

- **`species/NNN.lua`** (#152-1025, 80 per shard) and **`forms.lua`** (the 128 of
  `tools/form_list.py`):
  - **Typing and stats:** modern typing, with Fairy, and Dark/Steel on Red.
  - **Names and Pokédex text:** names and kinds fit in 10 characters. The 33 longer names and 52
    longer kinds are shortened by hand (`NAMES`, `KINDS`); any other two-word kind just drops its
    space. Pokédex text is reflowed to 2 pages of 3 lines of 18 characters, with over-long words
    broken at a hyphen.
  - **Moves:** listed by National move number: the newest full level-up list, moves #1-251 any
    game teaches by machine or tutor, and egg moves.
  - **Evolutions:** tools/build_species.py's steps, plus `EXTRA_EVOLUTIONS` (Tyrogue by stats,
    Wurmple by a 1-in-2 pick). A Gold species' conditional steps are its own record's too, so they
    work on Red, where it is new.
  - **`proxy`:** per generation, the cart's own species id (Gold spells some its way: `MR__MIME`)
    whose party icon and cry the species borrows. That is the nearest relative in its evolution
    family, else the same body shape and type at the closest stat total.
  - **Keys:** ids and slots equal the Gen 3 path's (the test checks this).
- **`moves.lua`:** every move past #165 that some list names.
  - **A real move or a stand-in:** a move runs natively on a game (`gen1`/`gen2` =
    `{ effect, chance }`) when its Gen 3 effect (FireRed's table, or `data/moves.lua` for #355+,
    with rules and extras excluded) is also the effect of a cart move on that game. The cart's
    effect for that move is then used: the family most such moves share, then the Red variant
    closest in chance (Red's own odds are replaced by the move's in battle, `RedA:chance`). Dizzy Punch confuses only from Gen 3, so it must not outvote Psybeam.
  - **Gen 2 priority:** Gold orders moves by effect, so a plain hit with priority becomes
    `EFFECT_PRIORITY_HIT`, and an effect whose priority sign differs is refused.
  - **Stand-ins:** every other move gets `subs[genN]`, the 8 closest moves (tools/move_map.py,
    with Fairy kept). The candidates are the cart's moves plus the newer moves that run natively
    there, minus `STAND_IN_EXCLUDED`. The mod takes the first stand-in the species does not
    already learn.
  - **`look`:** per generation, for each real move, the cart move whose battle animation it
    borrows: the Gen 3 path's pick (`data/anims.lua` `looks`, then `data/moves.lua` `look`) when
    that cart has the move, else the closest cart move by type, class and power.
  - **Report:** `tools/.cache/gen12_moves.txt`.
- **`crossgen.lua`:** evolutions from species #1-251 into newer ones. The mod keeps the steps whose
  source the running cart has and whose target it lacks. A `knows` condition names the real move;
  Gen 3's stand-ins are replaced through `REAL_KNOWS`.
- **`cart.lua`:** per generation:
  - the cart species and moves whose modern typing differs. Red: 7 species and 4 moves (Bite,
    Gust, Karate Chop, Sand-Attack). Gold: 13 species and 3 moves;
  - the types the game gains (`types`) and the matchup rows that make every pair with Dark, Steel
    or Fairy read as today's chart. These are computed from PokéAPI's damage relations against the
    cart's own rows: `add` (Red 38, Gold 12), `change` (none today) and `remove` (Gold's Ghost and
    Dark rows against Steel). The cart's other rows stay as the game has them, so Red keeps Ghost
    doing nothing to Psychic.
  - Type names are the modern spellings (`PSYCHIC`); the mod turns them into cart ids.
- `tools/gen12_cart.lua` is the build tool's only window into the carts (it prints them as JSON);
  the mod never reads cart files.

### Types and growth rates (`src/gen12/types.lua`)

Registered at load, first, so every record after can name them.

- **Types:** the `type_chart` registry owns the whole chart on these games (the engine registers
  the cart's records and rows first; the merge rebuilds `types` and `matchups`), so the new types
  are plain registrations: Red gets DARK, STEEL and FAIRY, Gold FAIRY. Categories are Steel
  physical and Dark special (as Gold), Fairy special (as the Gen 3 path). Gen 2 types also need an
  `index` (Present and Conversion2 read it), so FAIRY takes 28, after Gold's 0-9 and 19-27.
- **Rows:** `cart.lua`'s `add`/`change`/`remove`, turned into cart ids (`PSYCHIC_TYPE`).
- **Typing:** the cart's species and moves are patched (a patch replaces a list whole).
  `Types.forCart` writes a single type twice on Gen 2, as Gold does.
- **Growth rates:** ERRATIC and FLUCTUATING (`GROWTH_` prefix on Gen 2), pret's formulas with level
  1 = 1 Exp. Gen 1 reads them through `Growth.expForLevel(..., data.growth_rates)`, Gen 2 through
  `Mon.growthFor`. A few engine paths call Growth without the registry (link trade's level check,
  box migration) and fall back to Medium Fast for these two.
- **Known limit:** exporting a `.sav` writes a fresh Gen 1 Pokémon's type bytes from the species'
  types, and Red has no byte for Steel or Fairy (0 = Normal). Only cart species retyped by this
  mod are affected (new species are refused by the export anyway).
- **Test:** `tests/gen12_types_test.lua`: the chart, categories, typing and curves through the
  engine's own Gen 1 and Gen 2 code, and both curves equal to the Gen 3 tables at every level.

### Moves (`src/gen12/moves.lua`)

- **Real moves:** every `moves.lua` row with `gen1`/`gen2` is registered on that game (Red 182,
  Gold 172):
  - the cart's effect; Gold also gets `effectChance`, which the registry write turns into the
    `effectChanceRaw` byte the battle rolls against;
  - an accuracy of 0 (PokéAPI's "never misses" for status moves) becomes 100, as the carts store
    them;
  - Red reads `priority` and `highCrit` off the move. Gold orders moves by effect (Aqua Jet runs
    on `EFFECT_PRIORITY_HIT`) and keeps its high-critical list in
    `type_chart.battleRules.highCriticalMoves`, outside any registry, so `Moves.installHighCrit`
    adds ours to the live table on `game.ready`;
  - Gold's moves keep their National number as `index`. If that number is taken, the engine picks
    one.
  - An id another mod already registered is used as it is (`borrowed`).
- **Animations:**
  - Red: `battle_anims:register(id, <look's moveAnims record>)`, plus the look's `anim` (the
    move's sound) on the record.
  - Gold: one `battle_anims:patch("moves", { [id] = <look's script pointer> })`.
- **The resolver:** `Moves.resolver(state, cartMoves)` returns `resolve(n, taken)`. It gives the
  cart's move for #1-165 (Red) or #1-251 (Gold), else the registered move, else the first
  stand-in the game has that is not in `taken`. Every learnset goes through it (`project.lua`).
- **No index on Red:** Red's battle, Metronome and saves work by move id, so a registered move
  needs no `index` there. A `.sav` export writes a move it has no number for as 0, an empty slot
  (`GenSave.lua`, `movesIndex[id] or 0`). Gold's #252+ do not fit the cart's move byte either.
  The README says so.
- **Tests:**
  - `tests/gen12_moves_test.lua`: every row registered as the data says, animations, Gold's
    index and high-crit list, and the resolver over every number.
  - `tests/gen12_battle_test.lua`: fires every registered move in a fresh wild battle in Red's
    `BattleState` (`performMove`) and Gold's `Battle` (`useMove`), both directions, and checks
    that type matchups reach the damage (Night Slash on Abra).

### Species and forms (`src/gen12/species.lua`, `src/gen12/project.lua`)

- **What is registered:** every data species past the cart's own (Red 874, Gold 774) and all
  128 forms. An id the registry already has (another mod's) is left alone (`kept`).
- **`project.lua`** is pure: data record + what the game supplies -> the engine's own record.
  - **Both games:**
    - types through `Types.forCart`, growth through `Types.growthId`;
    - evolutions left empty (`evolutions.lua` fills them);
    - extra top-level fields: `slot` (the Gen 3 slot, the stable key), `legendary`/`mythical`,
      and `spAttack`/`spDefense` (modern_spawns reads them on Gen 1);
    - forms carry `baseSpecies` (the running game's own id for that dex: Gold spells
      Farfetch'd `FARFETCH_D`), `form` and `baseDex`.
  - **Moves:** the level-up list goes through the resolver.
    - A stand-in is never a move the species learns for real anywhere in its list.
    - Each move appears once.
    - The first move is always at level 1 (Crabrawler's comes at 5, and a Pokémon with no move
      cannot battle).
    - Machine and egg moves are never substituted (as on Gen 3): only moves the game has, and
      machines only from the game's own TM/HM set. That set is the union of the cart species'
      `tmhm` lists, since Gold keeps its machine list outside any registry; on Crystal it takes
      in the three tutor moves.
  - **Gen 1:**
    - `special` = Special Attack;
    - `level1Moves` = the last four level-1 moves, `learnset` = the rest;
    - height in ft/in and weight in tenths of a pound (plus `heightM`/`weightKg`);
    - the entry `text` is a label: Red's Pokédex reads `data.text[label]`, pages split by ``.
      `species.lua` registers one `text` record per species (`_national_dex_gen3_<ID>`), ending
      in `{DONE}` so the Pokédex adds no period of its own.
  - **Gen 2:**
    - split specials, `levelMoves`;
    - a single type and a single egg group written twice;
    - `eggSteps` = egg cycles;
    - the entry inline (`<NEXT>` between lines, `text2` the second page), which Gold's
      `PokedexText.apply` merges into its Pokédex;
    - `index` = 1000 + dex for species and 1000 + slot for forms: past every cart index, never
      255, never shared. On a collision the engine picks one.
  - **Forms** get dex `20000 + n` (n = place in `forms.lua`): Red's Pokédex lists species with
    `pairs`, so a form sharing its base's number would randomly stand in for it.
- **Save editor** (`src/gen12/editor.lua`): the stock editor lists `data.pokemon` as it is, so a
  form read "VULPIX #20091". While the editor loads mods (`Gen` and `App` requirable,
  `App.getState()` a session with no `mods`/`cat` yet; a Gen 1 `mod.game` is never nil, so the
  Gen 3 check can't be used), a `mods.loaded` listener at priority -1000 relabels every form
  "VULPIX (ALOLAN)" (`src/dex_forms.lua` `label`) with its base's number, as the Gen 3 editor
  does. Nothing reaches a game: none runs there, Gold rewrites a mon's copied `name` on every
  save load (`Mon.syncSaveIdentity`), and a game after the editor closes builds fresh records
  (`App.unload` drops the session). Test: `tests/gen12_editor_test.lua` (the real Gen / App /
  Catalog modules, only the session faked).
- **Placeholder pictures** (`assets/gen12/`, drawn by `tools/build_placeholder.py`, our own art):
  a grey ball with a "?" (front 56x56, `frontSize`/`picSize` 7) and the ball from behind (32x32
  on Red, 48x48 on Gold). They use the carts' four shades on transparent white, so each game
  tints them as it tints its own. Stage 7 lets sprite mods draw over them.
- **Test:** `tests/gen12_species_test.lua`. It checks every record's shape, that every move
  exists, the pictures, Red's entry labels (lines of 18) and Gold's Pokédex merge, and Gold's
  indices. Then each game's own code builds every species and form at Lv 5 and 50, and a wild
  Garchomp uses its moves in each battle.

### Evolutions and items (`src/gen12/evolutions.lua`, `src/gen12/items.lua`)

- **Rows:** every registered species and form gets its evolutions. Each cart species gets the
  newer ones it lacks from `crossgen.lua` (source on the cart, target not), added after its own
  rows. Data steps become the game's own rows:
  - **Gold:** `EVOLVE_LEVEL`, `_ITEM`, `_TRADE` (+ held item), `_HAPPINESS` (+ `MORNDAY`/`NITE`)
    and `_STAT` (+ `comparison`).
  - **Red:** `LEVEL`, `ITEM`, `TRADE`, plus `FRIENDSHIP`, which this mod registers in
    `evolution_methods` (Red's registry takes mod methods; `describe` says "Friendship"). Red has
    no held items of its own, so trade and held items become `ITEM` rows: the item is used on the
    Pokémon. A held-item level-up also gets a `LEVEL` row with the same `hold` condition, read
    from Red's held item (`mon.extra.national_dex_gen3.item`, src/gen12/held_red.lua); the
    `pokemon.evolved` listener takes that item off when `via == "LEVEL"` (a used item is gone
    already).
- **Conditions:** rows are strict records, so a step's `when` (the keys of
  `src/conditional_evos.lua`, whose pure `qualifies` decides them) lives in a side table keyed by
  `source>target#method`.
  - A wrap of `evolution.check` lets a row through only when its conditions hold. Both games run
    every row through it (Red: `game, mon, row, trigger`; Gold: `data, mon, row, ctx`) and take
    the first row that passes.
  - A species' rows with conditions come first, highest `priority` first, so a plain row at the
    same level (Midday Lycanroc) fires only when none of them does.
  - **Facts:** time (Red: the device clock through `src/clock.lua`; Gold: its own `timeOfDay`
    when the check has one); friendship (Red: the counter below; Gold: `happiness`); the held
    item (Gold) or the item being used (Red); gender, by Gold's own rule from the Attack and Speed
    DVs on both games (`Evolutions.gender`, inlined because Red's sandbox cannot require Gold
    modules); a stable 1-in-n pick from the DVs; the moves known; the party (`mod.game.save`);
    and coins (Red `save.coins`, Gold `save.player.coins`).
  - **Counters** on the Pokémon (`mon.extra.national_dex_gen3`): `stepsAsLead`
    (`world.stepped`), `moveUses` (`battle.move_used`) and `crits` (`battle.damage_dealt`, reset
    by `battle.started`). They are kept only for species with such a condition.
  - **What these games cannot know:** rain and the battle's terrain are left out (Burmy's female
    cloak is Plant; the Sandy and Trash steps are dropped). Recoil taken is replaced by level 36
    (White-Striped Basculin). A `knows` move the game lacks makes the step a plain level-up.
  - **On `pokemon.evolved`:** a held item that a level-up step asked for is used up (Gold), and
    Gimmighoul's 999 coins are spent.
- **Shedinja** (`src/gen12/shedinja.lua`): a `pokemon.evolved` listener for Nincada -> Ninjask
  (both games emit it from `Evolution.apply` with the same keys; Gold's party slot still holds
  the old record then, so the count is right). With fewer than 6 in `save.party` and a
  `POKE_BALL` in `save.inventory`, a deep copy of the evolved record becomes Shedinja (no
  nickname, held item (Gold `item`, Red's in the mod bag) or status; stats rebuilt; Gold
  `Mon.refreshStats`), is appended to the party and marked in the Pokédex, and one ball is
  taken with `Bag.remove`. Shedinja's 1 HP: a wrap of Red `Stats.calc` / Gold `Mon.stats`
  (hubs `__ndxShedinja`, per version) sets the HP of a base-HP-1 result to 1. Test
  `tests/gen12_shedinja_test.lua [version]`.
- **Red's friendship:** a hidden counter, `mon.extra.national_dex_gen3.friendship` (Red saves and
  trades keep `mon.extra`). It starts at the species' base friendship (data, 70 for the cart's).
  It rises by 5/3/2 per level-up below 100/200/after (`pokemon.level_up`, battle levels only:
  the Rare Candy emits none) and by 1 per 256 steps for the whole party, Gold's own rates.
  Evolution needs 220. Vitamins and fainting do not change it (no event for either).
- **Items** (`data/gen12/items.lua`, from `tools/build_gen12.py`): every item a step names or
  wants held, with a 12-column name, a price and its kind (stone, trade or hold). The cart's own
  id is used where the cart has the item; otherwise it is registered.
  - **Red:** every new item carries one `item_effects` record (`Items.GEN1_EFFECT`), which picks
    the first `ITEM` row naming it (or listing it as the held item) whose conditions hold, and
    returns `"consumed", nil, { evolveTo }` so the Bag plays the evolution. The cart's own stones
    keep the cart's code, which evolves any `ITEM` row naming them.
  - **Gold:** an item to hold (pocket `ITEM`). A stone also gets an `item_effects` record of its
    own id with `action = "stone"`, whose `use` runs `Evolution.checkMon(..., { force = true,
    item })` as Gold's stones do.
- **Shops:** Red's Celadon Dept. Store 4F clerk (`text_pointers` `mart`, a deep registry, so the
  patch appends) and Gold's Goldenrod Dept. Store 4F, found by its own stock (the vitamins), so
  the list number never matters.
- **Test:** `tests/gen12_evolutions_test.lua` drives each game's own code (Red
  `Evolution.pendingFor` and `ItemEffects.use`; Gold `Evolution.checkMon`, its item records and
  `Evolution.apply`). It covers level, friendship, stat, 1-in-2, gender, a known move, the party,
  steps and coins, new and cart items, trade and held items, a held item used up, and both shops.

### Pictures, icons, cries and the Pokédex (`src/gen12/art.lua`, `src/gen12/dex.lua`)

- **Pictures:** a species no sprite mod draws keeps the placeholder. `exports.setArtProvider(fn)`
  is the Gen 3 contract, `fn(speciesId, side, slot, shiny, kind) -> PNG path or nil`, asked
  from a `pokemon.sprite` wrap. Both games resolve every Pokémon picture through that hook
  (Red `Sprites.path`/`Sprites.pic`, Gold `BattleState` via `Sprites.pic`), and `ctx.species`
  is the id. An answer sets `ctx.trueColor`, so it is drawn in its own colours, not the game's
  four shades. Only this mod's species are asked about.
- **Icons:** each species borrows its proxy's party icon (the builder writes `icon = { gen1 =
  <Red icon kind>, gen2 = <Gold ICON_ sheet> }`), registered through `icons` (Red
  `icons.bySpecies`, Gold `gen2Icons.species`).
- **Palettes:** Gold has none for the new species, so the placeholder draws in plain greys
  (`Palettes.monColors` -> nil). That is deliberate.
- **Cries:**
  - Each species registers `{ base = <proxy> }` in `cries`, which `Sound` resolves to the
    proxy's chip program (`resolveCry`). Gold's screens play a cry only when
    `audio.cries[species]` exists.
  - Species #387-1025 and their forms also have their own cry in `assets/cries/cries.pak` (the
    Gen 3 path's, indexed by slot in `data/cries.lua`, read here, never edited).
  - Species #152-386 have theirs in `assets/cries/gen12.pak` (`data/gen12/cries.lua`, same slot
    key), packed by `python tools/build_cries.py --cries <Gen 9 Pack>/Audio/SE/Cries --stems
    <g9-battle-sprites>/data/dbk_data.lua --gen12` (Gen 3 has these species, so its pak never
    carries them). Gold's own #152-251 are not this mod's species, so the handler never answers
    for them. A form with no recording of its own (QWILFISH_HISUI) plays its base species'.
  - A wrap of `Sound.playCry` plays that one (`installCries` `packs`: each `{ index, file }`,
    first pack with the slot wins). The wrap is process-wide on
    `Sound.__ndxGen12Cry` (Sound is never reloaded, and the player may switch games in one run)
    and asks the current load's handler, which only answers for this mod's species.
  - It also wraps `Sound.setVolumeLevel` to follow the player's volume. Its scale is private to
    Sound.
- **Red's Pokédex:** the list runs to `constants.dexSize` (151, derived before mods load) in
  `dexDigits`; both are overridden to 1025 and 4. Forms (dex 20000+) stay off.
- **Gold's Pokédex:** `PokedexText.apply` adds every registered species with a dex number,
  forms included, once at boot. On `game.ready` (priority 1) the forms come out of `entries`,
  `newOrder` and `alphabeticalOrder`. Catching a form then skips the new-entry page
  (`openDexEntry` needs an entry).
- **Seen and caught:** a form marks its base (Red `seen`/`owned`, Gold `seen`/`caught`), and its
  own mark moves out of `save.pokedex` into
  `save.modData.national_dex_gen3.formDex = { seen, caught }`, keyed by the form's id
  (`VULPIX_ALOLA`, the same on both games) (2026-12-17, owner: the cleaner of the two fixes).
  Why: Red and Gold count the Pokédex by walking those tables wherever a count is shown
  (TitleState, StartMenu, `core/gen2/Save.summary`, TrainerCard, Oak's Aides in
  `data/scripts/story4.lua`, the PC ratings, HallOfFame, the Celadon diplomas,
  `VAR.DEXCAUGHT`), so a form left there counted as a second Pokémon. Those are loops inside
  engine functions, which no wrap reaches. The only engine reads of ONE species' mark are in
  battle (Red `caughtMarkerVisible` and the catch's `isNew`; Gold's caught mark and `knew`), so
  `battle.started` puts the marks back (`Dex.restore`) and `battle.ended` moves them out again.
  Out of battle they move on `pokemon.caught` / `evolved` / `received`, `egg.hatched`,
  `trade.completed`, `save.writing`, `save.loaded` and `map.entered` (Gold marks a hatch,
  an in-game trade and an evolution AFTER its event; the next of these catches them). Red's
  `false` entries are dropped (its counts took them for marks). `Dex.formCaught` answers the
  achievements. Removing WoobleDex leaves a plain Pokédex: the engine's load scrub already drops
  unknown ids. Test: `tests/gen12_form_marks_test.lua`.
- **Test:** `tests/gen12_art_test.lua`. It checks the pak's rows; that every new species has a
  cart icon and a cry that resolves; the provider through the engine's own `Sprites.pic` (and
  the cart's species untouched); Red's list (#1-1025 once each, no form); Gold's after
  `game.ready`; and the form-to-base marking. Audio cannot be decoded headless, so the pak's
  cries are heard only in game (the probe below).

### Exports and modern_spawns (`src/gen12/api.lua`)

- **Exports:** the same `src/api.lua` as Gen 3, loaded as it is and handed this path's lists in
  its shape:
  - `species` (`byDex`, sorted) and `forms` (`baseSpecies` is the running game's own id), each
    with `evolutions` as `{ species, method, level }` from the rows `evolutions.lua` wrote;
  - `bridges`: the steps added to cart species, recorded by `Evolutions.install`, so
    `evolutionsOf("GOLBAT")` finds Crobat on Red.
- **What is published:** `apiVersion` 3 (9 with the read API below), `isActive`, `provider`, `listSpecies`, `slotOf`,
  `listForms`, `formsOf`, `baseDexOf`, `idOfSlot`, `evolutionsOf`, `setArtProvider`,
  `registerOwned` / `formLabel` (Gen 3 only: `0` / `nil` here), and
  `clockSource` (Red `"device"`, Gold `"game"`: the clocks the time-of-day evolutions read), plus
  `generation`.
  - The slot is the Gen 3 slot (dex + 64, forms 1090+), the key shared by every game.
  - Method names are the running game's own (Red `LEVEL`/`ITEM`/`TRADE`/`FRIENDSHIP`, Gold
    `EVOLVE_*`); modern_spawns reads `LEVEL` and `EVOLVE_LEVEL` as levels.
  - `src/api.lua` also defines `setDexPeek`, `moveExtra` and `moveRule`, which answer nothing
    here, so they are removed again; callers test for them by presence.
- **modern_spawns** (`runtime.lua` looks for `national_dex` and then `national_dex_gen3`) reads
  the live records plus `evolutionsOf`. 785 of Red's 874 new species and 691 of Gold's 774 are
  spawn candidates (the rest are legendary or mythical, kept out unless asked for).
- **Test:** `tests/gen12_api_test.lua` covers the exports (lists, slots, forms, evolutions both
  ways, a cart species' bridge, the clock, no Gen 3 extras). It then loads `mods/modern_spawns`
  beside the mod and checks the candidate count, Turtwig's family and stages, a bridge in one
  family, and Red's Route 1 rolling only species the game has.

### The National Dex read API on Gen 1/2 (`src/gen12/dex_api.lua`, `data/gen12/api/`)

The g9 battle mods (g9-battle-engine, g9-Battle-Scene, g9-battle-sample) and battle_forms read a
National Dex through `mod.find("national_dex").exports`. The Gen 1/2 exports answer every call
they make (`apiVersion` 9), worked out from those mods' calls and national_dex's own README,
INSTRUCTION and CHANGELOG. National_dex's code and data were never opened. The engine resolves
`mod.find` and hard `dependencies` by exact id, so those mods only use WoobleDex once they look
for `national_dex_gen3` too.

- **Moves.**
  - `moveById(id)`: PokéAPI's facts for a move, found by the id this game registers it under
    (`AQUA_JET`, `PSYCHIC_M`), its separator-free spelling (`AQUAJET`) or its number.
    - Fields: `type` is this game's own id; `accuracy` 0 means it never misses; `damageClass`,
      `target`, `category`, `drain`, `healing`, `ailment`, `statChanges` and the hit counts are
      PokéAPI's words; `meta` keeps PokéAPI's shape.
    - `engineMove` is true for the cart's own moves.
    - `effectModeled` / `gen1EffectModeled` / `gen2EffectModeled`: whether the move runs as
      itself. The other generation's flag is only true when this game runs the move too. g9
      reads `isGen2 and gen2 or gen1`, which falls through to the Gen 1 flag.
  - `listMoves()`: only ids registered here. g9 patches each one.
  - `moveFlags(id)`: Showdown's flags as a set.
- **Abilities.** `abilityById(id)`: name, effect text, `effectChanges`, and a `behaviour` block
  written by hand in `tools/ability_behaviour.py`.
  - Ids are upper case with only letters and digits; names are plain ASCII, so `mon.ability`
    strips back to the id.
  - `behaviour` has `trigger`, `scope` and `chance`, plus `effects` from a small vocabulary:
    `stat_multiplier`, `damage_dealt_multiplier`, `type_immunity`, `heal`, `stat_change`,
    `set_weather` and others.
  - g9 lists the abilities each of its handlers takes and reads only the numbers from here.
  - `moveType` is stored modern and handed out as this game's id (`PSYCHIC_TYPE`).
- **Items.** `itemById` covers every PokéAPI item, retried with `HELD` on the end.
  `itemFlags` returns Showdown's facts (fling, natural gift, berry, plate type, holder).
- **Species.**
  - `statsBySpecies` / `statsByDex`: a deep copy of the registered record plus a normalised view:
    - `stats`, with Red's `special` and the split specials;
    - `abilities` (`{ name, slot, hidden }`) and `evYield` (all six keys);
    - `movesFull` (`{ level, move = separator-free id }`), the newest level-up list;
    - `movesByMethod` (machine, tutor, egg, other);
    - breeding facts, and `forms` on a base.
  - `listSpecies()` here covers all 1,025 species, the cart's included. g9 patches every listed
    species' learnset from `movesFull`, keeping the moves it can use.
- **Evolutions.**
  - `evolutionsOf`: PokéAPI's chain (`chainId`, `chain`, `stage`, methods with `trigger`,
    `item`, `heldItem`, `minHappiness`, ... and `text`).
  - The game's own rows fill in forms and any step the chain lacks. A row's engine method is
    kept as `method`, and `trigger` is PokéAPI's.
  - modern_spawns reads only ids and levels.
- **`patch(kind, id, partial)`.**
  - Overlay kinds: species, move, ability, item, moveFlags, evolution, itemFlags. Maps merge and
    lists replace.
  - Species and move fields the registered record has also go to the registry. That only lands
    while mods load.
  - The engine kinds (`typeChart`, `moveEffect`, ...) go to their registries whole.
- **Data:** `python tools/build_api.py`. It reads PokéAPI from `tools/.cache` and Showdown's
  `moves.ts` / `items.ts` at a pinned commit, cached under `tools/.cache/showdown/`. Output is
  2.5 MB of Lua in `data/gen12/api/`, loaded lazily on the first call that needs each file.
- **Gold item numbers:** the evolution items have fixed indices 850–901 in `data/gen12/items.lua`'s
  order (`Items.GEN2_FIRST_INDEX`).
  - Before, the engine numbered them from 251 in load order, which took battle_forms' fixed
    TM171 number (252).
  - Gold's save keeps the bag by id, so nothing saved changes.
- **Tests:**
  - `tests/gen12_dex_api_test.lua` makes the calls the way those mods do: every species' ability
    names find their record, every listed move answers with itself, replies are copies, patch.
  - g9-battle-engine itself, loaded headless beside WoobleDex from a copy that asks for
    `national_dex_gen3`, boots 148/148 subsystems on Red and 147/148 on Gold. The one failure
    is g9's own: it needs a Gen 1-only battle module.
  - battle_forms loads clean on Red. On Gold it fails at its own TM171 (fixed index 252),
    which its own Dynamax Band, numbered automatically, has already taken.

### Gen 3 extras on Gen 1/2 (Phase A: `options.lua`, `dex_sync.lua`, `modern_moves.lua`, Day & Night)

The owner asked for the Gen 3 extras on Gen 1/2 (2026-11-12). Phase A is the four small ones.

- **Options** (`src/gen12/options.lua`): this path declares Modern Moves, Register Owned and, on
  Gen 1 only, Day & Night, with the Gen 3 keys. A mod's option values are one bucket per mod
  (`options.lua` `modOptions.national_dex_gen3`), so a setting holds on every game it shows on.
- **Linking Cord** (`data/gen12/items.lua` kind `cord`, `items.lua`, `evolutions.lua`):
  - Red: the Bag effect returns `evolveTo` for the first `TRADE` row whose conditions hold. Red's
    trade-item steps are `ITEM` rows (the item is used), so the cord never stands in for them.
  - Gold: an `item_effects` record with `action = "stone"` whose use runs
    `Evolution.checkMon(data, mon, { link = true })`. Gold's own TRADE check then asks for the
    held item, and Gold's `Evolution.apply` drops it (`heldItem = nil` for a TRADE row with an
    item).
- **Register Owned** (`src/gen12/dex_sync.lua`): a wrap of `PokedexMenu.new` (Red
  `src.ui.PokedexMenu`, Gold `src.ui.gen2.PokedexMenu`), installed once per run on the module
  (`__ndxGen12Sync`), asking the current load's handler. It marks party, `save.box` (Red) and
  every `save.boxes` list; eggs (`isEgg`) are skipped; forms mark their base (`Dex.sync`).
- **Modern Moves** (`src/gen12/modern_moves.lua`, `data/gen12/modern.lua`):
  - The cart species' newest lists (#1-251) are added to `used` in the builder, so their moves
    get rows too.
  - At runtime only moves the game has outright (`direct`) are added, at their level; each move
    appears once and the cart's own rows come first at a level. A move the cart already teaches
    is learned at the earlier of its own level and today's (Squirtle's Water Gun: Red 8 / Gold
    15 -> 3); a Red `level1Moves` move is left alone. Same rule as Gen 3.
  - Records are frozen, so `apply(data, on)` swaps the live `learnset`/`levelMoves` (and Gold's
    `eggMoves`) on `game.ready` and `mod.options_changed`, keeping the originals.
  - It applies to the game `game.ready` handed over: in a headless run `mod.game` on Gen 1 is
    the engine's `Game` singleton with another dataset.
- **Day & Night** (`src/day_night.lua`, shared with Gen 3):
  - The renderer wraps are installed once per run (`Renderer.__ndxDayNightHub`) and ask the copy
    that installed last (`hub.impl`).
  - A copy grades only its `opts.generations` (Gen 3 by default, `{ [1] = true }` here) and
    decides outdoors with `opts.outdoor(ev)`: Red's map `tileset` OVERWORLD, PLATEAU or FOREST.
  - The phase is the device's (`Clock.phase(nil, "device")`). `POKEPORT_RTC` does not reach
    Red's sandbox, so it is the real time.
  - `mod.exports._dayNight` is for the probe.
- **Tests:** `tests/gen12_extras_test.lua` (all four through each game's own code) and
  `tests/day_night_test.lua` (the hub: a second copy for Red takes over, grades Red, never
  Emerald or Gold, with one end-of-frame wrap).
- **In game** (2026-11-12, probe 0 failures on Red and Gold): Route 1 in the evening is tinted
  and Red's house is not. Gold loads no Day & Night. A saved `day_night = false` turns it off on
  Red too (the shared bucket), so the probe's options switch it on for the run.

### Gen 3 extras on Gen 1/2 (Phase B: `tms.lua`, `exp_candies.lua`, `type_badges.lua`, `big_pc.lua`, `shops.lua`)

- **New TMs** (`src/gen12/tms.lua`): `data/tms.lua` (the Gen 3 list) filtered to moves that run
  natively here (`row[gen1|gen2]`, resolved through `directMove`): 43 on both games, same ids and
  numbers (TM51+). Both engines teach from data alone: Red's item `machine = { kind, move,
  number }` (`ItemEffects.use` -> `"learn"`, BagMenu's TM flow, PartyMenu's ABLE column), Gold's
  `teaches` in the `TM_HM` pocket (`PackMenu:openTeachParty`, `PartyMenu:tmhmAble`); both read
  the species' `tmhm`, which gets `{ __append = moves }` patches (cart species via `cartIdOf`,
  ours and forms via the species state). Gold's `tmNumber` only sorts the pocket and is
  `50 + number / 1000`, because `Gen2Save`'s `tmNumbers` maps whole numbers 1-57 (TM57 would
  become HM07 on import/export). Two process-wide wraps act on our ids only: `Bag.capacity`
  (`TM_HM` + each of our TMs in `data.items`) and Red's `GenSave.crosswalks` (drops our ids: a
  machine with no index exports as 200 + number, which passes 255 from TM55). Shops:
  `src/gen12/shops.lua` (Red: deep `text_pointers` patch of Celadon 2F clerk 2; Gold: every
  `marts` list that STARTS with the store's stock, so Goldenrod 5F's four lists and a list another
  addition already grew).
- **Exp. Candies** (`src/gen12/exp_candies.lua`, ids and Gold indices 950-954 as on Gen 3):
  Red: one `item_effects` record the five items name; `use` adds the Exp. (`Growth.levelForExp`,
  `Stats.calc`, HP by the max's rise, Pikachu's happiness, our friendship via
  `evoState.leveledUp`) and returns `"consumed", text, { leveledTo }`, which BagMenu turns into the
  Rare Candy's text, StatBox, moves and evolution. `Experience.movesLearnedAt` is wrapped
  (process-wide, one-shot `pending = { def, from, to }`) so every level gained is offered;
  `keepsPartyMenuOpen` / `usesMedicineMenu` / `notTimeInBattle` answer true for our ids. Gold: a
  record per item with `action = "candy"` over `Mon.gainExperience` (stats, `pokemon.level_up`
  per level, every move in `(from, to]`); `Game2:afterRareCandy` does the moves and
  `Evolution.checkMon`. Sold with the vitamins (Celadon 5F clerk 2 / Goldenrod 4F).
- **Type badges** (`src/gen12/type_badges.lua`): `src/type_badges.lua`'s `COLORS` / `GLYPHS`
  (loaded as it is), 10 x 10 (rim + 8 x 8 glyph), Gen 3 badge ids by type name (`_TYPE` stripped,
  `BIRD` = Flying, `CURSE` = ???). Placed as on Gen 3 (owner, 2026-11-13): beside each box, level
  with its name and HP lines. The foe's at x 89, y 2: its name and HP bar end at x 87 and its
  picture starts at x 96. Yours at x 69, y 57: your name and HP bar start at x 80 and the back
  picture ends at x 64. The same on Red and Gold. A second type sits 11 rows under the first.
  Gen 3's diagonal step would cover the Pokemon in these 8 px gutters.
  Red, classic layout: drawn WITH the boxes, never from `battle.overlay`. gen3-hd-sprites' Battle
  Fit draws the field (pictures, animations, the overlay hook) zoomed to the window and the boxes
  plus text box on a canvas of its own at another scale. Badges drawn from the overlay drifted
  off the boxes (seen in Red 2026-11-13). So `BattleState.drawHUDs` and `drawZonePass` are wrapped
  once per process (`BattleState.__ndxBadges` hub, the last install's state). On the flat path the
  badges are drawn right after drawHUDs. On the coloured path drawHUDs only marks the battle, and
  the next `drawZonePass` (the one that composites the boxes' gray canvas) draws them after itself,
  so the shade shader never recolours them and they follow the window shake. A drawHUDs shadowed
  on the instance (Battle Fit's field pass) never reaches the wrap, so that frame's field gets
  none. The enemy row follows `fx.hudShakeX`. The tests are the same as drawHUDs'. The wide layout
  (WideBattle's local panels, no seam) stays on `mod.hooks:wrap("battle.overlay")` with
  `Badges.WIDE1` (panels at (0,0) and (184,56)). Gold: `BattleState.drawEnemyHud` / `drawPlayerHud` wrapped once per process
  (`GS.__ndxBadges` hub, the last install's state; badges only in the battle of the game whose
  data that install got at game.ready), gated by `showEnemyHud` / `showPlayerHud`,
  `statusHUDVisible`, `hudCleared`; types from `battle:battlerTypes(activeMon)`.
- **Bigger PC** (`src/gen12/big_pc.lua`): `Boxes.COUNT` (Red) / `Boxes.NUM_BOXES` (Gold) = 40.
  The save writers (Red `SaveData.save`, which Gen 3 shares, so only for a save of this
  generation; Gold `Save.save`) are wrapped once per process: for the write only,
  `BigPc.split` moves boxes (and Gold names) past 12 / 14 into
  `save.modData.national_dex_gen3.pc = { boxes, names, currentBox }` and sets the current box to
  1, then `unsplit` restores the live save exactly. `save.writing` was not enough: it hands over
  the live save and some writes skip it. `save.loading` (raw) merges them back; the option moves
  them live. Another mod can raise the count and make empty boxes of its own (Kanto-Reforged: 24),
  so a stored box leaves the save data only by moving into the PC, a box that holds Pokemon is
  never replaced (the stored one takes a free number, past 40 if none is left), and with the
  option off the count and the boxes up to it are the game's or that mod's. `session.ending` puts
  the count back. Red only: `Boxes.ensure` is wrapped to fill boxes 13-40 of an older save, and
  `BoxMenu.new` to hand the CHANGE BOX row to our scrolling copy of the cart's list (`Menu`
  `maxVisible = 12`, wraps; our own CPU-drawn ball, since modkit lint bans the cart's tile).
  Gold's list already scrolls.
- **Tests:** `tests/gen12_extras_test.lua` (218 checks over Red, Yellow, Gold, Crystal: the save
  writers are stubbed before the mod loads, so nothing is written).
- **In game** (2026-11-12, probe 0 failures on Red and Gold): an Exp. Candy L took Lucario from
  30 to 33 through Red's Bag and Gold's party-item flow; TM74's party screen shows ABLE / NOT
  ABLE; Gold's TM pocket reads 01, 74, 98, H1; both box lists reach BOX40; a Pokemon in box 30
  saves into the mod's data with a 12 / 14-box file and stays in the live save. The driver
  can't open Gold's pack submenu with A (it never reacts), so it starts the candy at
  `Game2:usePartyItem` and the TM at `PackMenu:openTeachParty`, the calls the pack makes.

### Gen 3 extras on Gen 1/2 (Phase C: `move_fx.lua`, `dex_forms.lua`, `vending.lua`)

- **Move mechanics** (`src/gen12/move_fx.lua`, since folded into the mechanics layer below; this is
  the history): every `data/gen12/moves.lua` row that has no
  native effect here but a Gen 3 `extra` (data/moves.lua) becomes a real move, registered right
  after `Moves.register` and before the species (it fills `moveState.byNumber`, so the resolver
  and learnsets name it): 88 on both games. Red: one `move_effects` record per move
  (`NDX_FX_<id>`): status kind = `"primary"` (`accuracyChecked` when it aims at the foe; returns
  the messages, `failed`, `hpBarFirst`), hit kind = `"full"` with `afterDamage` (user stats,
  drain via `drainNext` + `_SuckedHealthText`, recoil via `applyRecoil`) and `run` (foe stats,
  `ctx.inflict` with `secondary`, flinch; skipped behind a Substitute). Red's single SPECIAL
  takes Sp. Atk's change, else Sp. Def's (`MoveFx.changes`). Gold: an attack is
  `EFFECT_NORMAL_HIT` and `Battle.useMove` is wrapped once per process (`Battle.__ndxMoveFx`,
  specs by move id): after the hit's own events, if the foe's HP or Substitute went down, the
  extra runs with `changeStage` / `changeStageAgainstMist`, `applyStatus(..., {secondary})`,
  `flinch`, `heal` and the cart's "energy was drained" / "is hit with recoil" texts. A status
  move gets a `move_effects` record (`run(self, a, d, def, id, sureHit)`, its own accuracy roll
  when aimed); self-only ones join `Effects.NO_CHECKHIT` (Protect lets them through, as Gold's
  stat-ups). Chances roll 0-255 on the battle's RNG. Animation: the first stand-in that is a cart
  move. Hex and Mystical Fire (Gen 3 rules) stay stand-ins.
- **Animations**: the Gen 9 Move Animation Project's (`src/gen12/ess_anims.lua`, "On Gen 1 / Gen 2"
  above), over the cart animation each newer move borrows (`look`), which stays for the moves the
  pack lacks. (Until 2026-11-19 18 of them drew pixelfx effects over a timing-only animation from
  the `battle.overlay` hook.)
- **FORMS page** (`src/gen12/dex_forms.lua`): Red wraps `DexEntryMenu.update`: on the last page
  with the cry done, A pushes our page (one form at a time: picture via `Sprites.path`, the form's
  words via `src/dex_forms.lua`'s `label`, types, "FORM n/m"; `sgbPalettes` colours the picture),
  only when the state under the entry is the Pokédex list (`getmetatable == PokedexMenu`), never
  after a catch. Gold wraps `PokedexMenu.update` (PAGE on page 2 -> page 3; Up / Down step) and
  `drawEntryBody` (page 1 drawn, then the form's picture in its own or its base's colours, height /
  weight and text blanked, the form, types and count written); not in `newEntry` mode.
- **Vending** (`src/gen12/vending.lua`): `data/vending.lua`'s machines and `src/vending_screen.lua`
  as they are, with Gen 1/2 places (`Vending.PLACES`: Red CELADON_MART_4F / _2F (19,2), Gold
  GOLDENROD_DEPT_STORE_4F (10,1) / _5F (4,1)). `spawnNpc` is the game's own (`src/api3.lua` `WORLD`); a spawned object stays in its map for the run, so `input.step` asks
  `mod.world:npc(map, name)` before `spawnNpc` (and retries while the map loads). Talk: Red's
  `world.talk` hook, Gold's `world.interacted` event (no talk hook there). The screen's deps: a
  session proxy (Red `save.money`, Gold `save.player.money`), `Bag.add` (a refusal tried on a copy
  first), badges (Red `Badges.count`, Gold Johto + Kanto), each game's sounds, item icons from
  `assets/items/icons.png` by the slug's Gen 3 index. A state of ours on `game.stack` takes the
  buttons; `render.hud` draws the screen; `input.pointer` / `input.wheel` while open; the touch
  pad's `active` off. With the machines on, `Items.stock` and the TM Mart stock are skipped.
- **Tests:** `tests/gen12_mechanics_test.lua`, `gen12_forms_page_test.lua`, `gen12_ess_test.lua`,
  `gen12_vending_test.lua`.
- **In game** (2026-11-12, probe 0 failures on Red and Gold): Night Slash plays its slash (57
  frames on Red, 76 on Gold), Close Combat lowers the user's defences by one each, Alcremie's
  FORMS page shows 8 creams, the machines stand in the stores, open, and lock gated items with no
  badges. (Gold showed the new species grey during move animations then; `Art.installPalettes`
  gives them palettes from their pictures since, and they keep their colours: checked in game
  2026-12-10 with `tests/drivers/gen12_colour_probe.lua`.)

### Gen 2-9 parity (`src/gen12/mech/`, `src/gen12/battle/`, the systems; branch gen12-modern)

The goal: Red gets everything from Gens 2-9 and Gold everything from Gens 3-9, with today's
rules, as Gen 3 has. Every newer move is real on both games except the ten doubles-only moves
(Follow Me, Helping Hand, Rage Powder, After You, Ally Switch, Quash, Aromatic Mist, Spotlight,
Instruct, Decorate), which keep stand-ins. Neither the engine nor any Gen 3 file was edited.

- **Arriving together.** `src/gen12/mech/arrival.lua` holds an entry ability back (`A:vol(b).entryHeld`) until the Pokémon it
  will face is in; the adapters answer `A:foeComing(b, ev)`. On Red `switchedIn` runs in a queue row after the send-out line,
  and `arriving` at the event itself. On Gen 2 the wrap of `BattleState.advanceQueue` also adds events when the queue is
  empty, before the menu opens. Tests: `tests/gen12_arrival_test.lua`, `tests/arrival_test.lua`.
- **One mechanics layer, two adapters.** `src/gen12/mech/core.lua` describes a move as a spec
  (`kind = "hit"`: `fail`, `sureHit`, `power`, `fixed`, `crit`, `highCrit`, `hits`, `stats`,
  `type`, `mult`, `cap`, `after`, `secondary`, `onMiss`, `charge`, `ignoresProtect`;
  `kind = "status"`: `aimed`, `selfOnly`, `run`) and finds one per row with `specFor`: by move,
  then `mech.rule`, `extra`, `g3`, `api`. It also keeps a hook bus (`core:on` / `fire` / `ask` /
  `fold`: damageMult, damageCap, speed, priority, trickRoom, accuracy, immune, moveType,
  blockStatus, blocks, beforeMove, endTurn, afterMove, switchedIn, fainted, gender, nature,
  ability, noHeal ...) that the families and abilities share. `src/gen12/battle/red.lua` and
  `gold.lua` give every spec the same adapter (who / where: `foe`, `side`, `field`, `vol`; facts:
  `hp`, `stat`, `stage`, `types`, `status`, `item`, `dvs`, `chosen`, `category`; actions:
  `damage`, `heal`, `stages`, `ailment`, `callMove`, `switchOut`, `setWeather`, `say`, `rng`).
  State is on the battle's tables (`battler.__ndx` / `volatile(mon).__ndx`,
  `battle.__ndxSides[side]`, `battle.__ndxField`), never the party mon.
- **Families** (`Core.FAMILIES`, loaded in order, each `function(core, opts)`): `track`
  (turn facts the moves read: hits taken for Rage Fist, faints, last moves, the chosen moves),
  `meta` (PokeAPI meta: stat moves, ailments, flinch, drain, recoil, multi-hit), `power`
  (variable power, stat swaps, crits, fixed damage, conditional failure), `field` (weather, the
  Protect family, hazards, screens, terrains, rooms, Tailwind), `volatile` (Taunt to Perish Song,
  type changes, two-turn moves, callers), `switching` (U-turn and kin, Dragon Tail, trapping),
  `traits` (natures, gender), `held` (Red's held items in battle, the item moves on both),
  `abilities`, `split`, `own` (moves with a rule nobody else has: Bounce, Sky Drop, Telekinesis,
  Embargo, the binding moves, Population Bomb, accuracy by weather and under Gravity), `today` (rules of Gen 6 to
  9 that cut across the others: what stops a move as it lands, thawing, Minimize, Wind Rider, the end of
  Neutralizing Gas, and moves such as Electro Shot, Syrup Bomb and Ivy Cudgel). `today` is installed last: its
  `beforeMove` runs after every rule that could have stopped the move.
- **Which rules:** a newer move or ability follows Gen 9, or the last generation that had it. The
  tests are `gen12_own_rules_test.lua`, `gen12_ability_rules_test.lua` and `gen12_today_test.lua`, on Gen 3
  `rules_today_test.lua`, on the DS games
  `gen4_rules_test.lua` and `gen5_rules_test.lua`. The cart's own moves keep the cart's rules: `core:isNew(id)` tells
  them apart.
- **Hooks around a move:** `blocks(A, u, t, m)` is asked on both games as the move lands (Gold through `own.block` in
  `useMove`, which pays the PP and says "X used Y!" itself). A function it returns runs instead of the move; if that
  returns `"protected"`, the move counts as a miss but not as a failure. `moveStopped` fires when `beforeMove` stopped
  a move: whatever a rule set aside in `beforeMove` must go back there as well as in `afterMove`. `skipCharge` is asked
  on both games, `damageCap` for every strike, whatever set its damage. `weatherSet`, `tailwindSet` and `statsRose` fire
  whatever the cause. `thawsUser` lets a frozen Pokemon use the move.
- **Helpers:** `core:priorityOf(A, u, m)` (with Prankster and the like), `core:typeNow(A, u, m)`, `core:neverMisses(id)`,
  `core.asleep(A, b)` (Comatose too), `core.aimedAtFoe(m)`, `core.bornAbility(A, b)` (before `SWAP`),
  `core.sweep(A, b)` (every hazard on a side, the game's own Spikes too), `core.endTerrain(A)`.
- **`spec.struck(A, u, t, m)`** runs when a hit lands, before its damage (Brick Break, Spectral
  Thief). A string it returns stops the move and is said; `""` stops it without a word.
- **Rounds on Red:** the engine's `turnCount` stands still when a turn goes to an item, a switch or a
  failed escape. `own.round` counts those (`battle.__ndxRounds`), and `RedA:turn()` is the sum.
  Ask the adapter for the turn, never `turnCount`.
- **Registration** (`mech/install.lua`): each row with no cart effect gets a `move_effects`
  record `NDX_M_<id>` the adapter builds, before the species (the learnsets name them).
  `mod.exports._mech` exposes the core, the adapter and the moves still missing a mechanic
  (none).
- **Seams** (process-wide hubs, `__ndxMech`): the `battle.damage` / `crit` / `accuracy` /
  `turn_order` / `charge_required` hooks; Red `performMove`, an `effectRecord` proxy whose
  `perform` stops a protected move, `statusInterrupt`, `resolveSwitch`, `executeAction` (a round
  without a choice); Gold `movePriority`, `effectChanceFailed` (the odds of Gold's own added effects),
  `battlerTypes`, `betweenTurnEffects`, `useMove`, `applyStatus` / `applyConfusion`,
  `switchLocked`.
- **Swapped abilities** (`mech/abilities.lua` `SWAP`, `core.ABILITY_SWAP`): the partner abilities
  and the ones with nothing to act on (Battery, Power Spot, Friend Guard, Hospitality, Healer,
  Plus, Minus, Commander, Receiver, Telepathy, Ball Fetch...) are answered as a working one by
  `rawAbility` and `abilityForMon`, so the battle and the summary agree. The test checks every
  ability works or has a working stand-in.
- **The other abilities** (`mech/abilities_more.lua`, after `abilities.lua`): every ability without
  a `b` block, written out on the hooks (the file's header lists them). `abilities.lua` `abilityOf`
  answers Neutralizing Gas (`A:field().gasOn` + a scan) and a Mold Breaker's target
  (`A:field().moldBreaking`, set in beforeMove for that move); `core.rawAbility` ignores both.
  beforeMove snapshots both sides (stages, status, HP) and afterMove compares (`core.reactToDrops`
  is also called by Intimidate). New hooks the adapters ask: `weight`, `noWeather`, `chanceScale`
  (Serene Grace; `A:field().mover`), `noFlinch`, `noRecoil` (Red's `applyRecoil` wrapped; Gold's
  recoil moves run as a plain hit via a swapped move record), `drainReversed`, `ignoreStages`
  (Unaware, in both damage wraps), `infiltrates`, `bypassProtect`, `noForceSwitch`, `itemLocked`,
  `itemSuppressed`, `gluttony`, `ripen`, `ateBerry`, `noIndirect`, `skillLink`, `loadedDice`.
  Forms that change stats in battle (Stance Change, Zero to Hero, Schooling, Zen Mode) use
  `A:vol(b).statOver` from hand-written form base stats. The test checks every ability has a
  `b` block, is named in the code, or is on the names-only list.
- **Natures and abilities** come from the DVs (`traits.natureIndex`, the ability slot), so
  nothing is saved; natures apply in Red `Stats.calc` and Gold `Mon.stats` (Red's SPECIAL is the
  Sp. Atk and takes Sp. Atk's factor). Abilities run `data/gen12/abilities.lua`'s `b` behaviour
  (`tools/ability_behaviour.py`), plus hand code for the rest.
- **Red systems:** `src/gen12/held_red.lua` (`data/gen12/held.lua`, hand-written and kept by the
  build: Gold's held set as Red items, `mon.extra.national_dex_gen3.item`, the party ITEM submenu,
  Everstone through `evolution.check`, Smoke Ball through `battle.run`, sold at Celadon 4F);
  `src/gen12/breeding_red.lua` (the Day Care Lady at DAYCARE, `save.modData.national_dex_gen3
  .breeding`, eggs carried and hatched on `world.stepped`, babies from `battle.lua` `baby`);
  gender by Gold's rule; Destiny Knot passes three of the four DVs to an Egg.
- **Red's Sp. Def** (`mech/traits.lua` `Traits.spDef`, `core.spDefOf`): base Sp. Def from
  `battle.lua` `spDef` / `formSpDef` by dex / form id, the Special DV and stat experience in
  Gen 1's formula, Sp. Def's nature factor; never saved. Its stage is `A:vol(b).spDefStage`
  (`RedA:stage/setStage/stages`, `RedA:spDefStage` texts; Haze clears it on `moveUsed`). Red's
  battle.damage wrap swaps the target's `curStats.special` / `stages.special` for a special move
  (before `statOver` and `ndxStats`, which may override it). The summary relabels SPECIAL as
  SP.ATK (`hub.relabel`) and prints SP.DEF on the third page.
- **Modern Rules** (`src/gen12/modern_rules.lua`, option `modern_rules`, Red only, default on): a
  hidden `rulesets` record `national_dex_gen3_modern` (modern_clean's switches plus stages kept on
  a crit, badge boosts once, end-of-round residuals) put on the battle at `battle.started`; a
  battle.damage wrap rolls today's crits (1/24, 1/8, 1/2, always by stage: highCrit +1, Focus
  Energy +2; core noCrit / forceCrit first), runs the formula with `forceCrit = false`
  (`screens = false` on a crit) and scales by 1.5. An always-crit move (`forceCrit = true`) takes
  the same path.
- **Shiny on Red** (`src/gen12/shiny_red.lua`): the engine's `Stats.isShiny` (Gold's rule);
  battle.overlay sparkle while `drawPicsLayer`'s pictures show (classic layout only, `seen` per
  battler table), the summary star in `hub.relabel`. The engine already passes `shiny` to
  pokemon.sprite.
- **Gold's colours for newer species** (`src/gen12/art.lua` `installPalettes`): a process-wide
  wrap of `src.world.gen2.Palettes.monColors` (`__ndxColors`) answers a species of ours with no
  pair from its picture (the pokemon.sprite chain's answer, `love.image.newImageData`): opaque
  pixels between near-white and near-black sorted by luminance, the lighter half's and the darker
  half's averages. Once per species and shininess.
- **Summary** (`src/gen12/summary.lua`): Red's third page (`SummaryMenu.update` / `draw`,
  `__ndxInfo`), Red's HUD gender sign (`BattleState.drawHUDs`, `__ndxGender`); Gold's page 3 via
  `drawPanel`. What it shows comes from `src/gen12/traits_api.lua` (`TraitsApi.new(core, gen)`:
  `nature`, `ability`, `gender`, `of`), the same one `exports.traitsOf` answers from.
- **`exports.traitsOf(mon [, data])`** (`src/gen12/main.lua`, after the read API; no apiVersion step:
  nothing changed meaning): a Pokemon's traits for another mod's summary (WoobOS's), a new table each
  call: `nature` ("ADAMANT"), `natureName` ("Adamant"), `raises` / `lowers` (`attack` / `defense` /
  `speed` / `spAtk` / `spDef`; nil for the five neutral natures), `ability` (its id), `abilityName`
  and `abilityText` (`abilityById`'s name and short effect), `gender` ("M" / "F" / nil), and on Red
  `item` (the held item's id) and `spDef`. nil for an Egg; absent while the move mechanics didn't
  load. `data` defaults to the running game's. Test: `tests/gen12_dex_api_test.lua`.
- **Move Split** (`mech/split.lua`, option `move_split`, default off): `battle.lua` `split` by
  move id; Red's damage reads the move's `category`, Gold picks by type, so the stats are
  swapped for the call.
- **TMs:** all 114 (`tms.lua` keeps every `direct(row.n)`).
- **Type chart:** `tools/build_gen12.py` `chart_changes` compares every cart row with today's
  chart (`modern_rows` over all 18 types): Red's Ghost > Psychic, Bug > Poison, Poison > Bug, and
  Gold's Steel resisting Ghost and Dark.
- **Gold's texts:** `tools/gold_text.json` (moves, items) is read by `build_gen12.py` and
  `build_held.py` before any official text; every line at most 18 characters.
- **Tests:** `tests/gen12_mech_test.lua` (a battle sim per family on red / yellow / gold /
  crystal, `H.sim` in `tests/_gen12.lua`), plus the existing gen12 suites. In game:
  `tests/drivers/gen12_modern_probe.lua` (summary pages, five turns of new moves, the Day Care
  Lady) ran with 0 failures on Red and Gold 2026-11-13.

### Held items on every game (`src/held/`, `data/held_items.lua`)

- **Data:** `tools/build_held.py` -> `data/held_items.lua` (176 rows: slug, id, `index` 1300+
  append-only, name of at most 12, price, Gen 3 Bag text `desc`, Gold's `desc2`, `effect` written
  by hand in the tool's HELD table, `icon` cell) and `assets/items/held_icons.png` (pokesprite, or
  the Gen 9 Pack's Graphics/Items for the newest; 16 cells a row). Also `data/move_flags.lua`
  (contact, punch, sound, powder ... from `data/gen12/api/moves.lua`; `secondary` and `recoil` from
  Showdown: what Sheer Force, Serene Grace and Reckless go by; `bypasssub` and `noprotect`: what goes through a
  Substitute and through Protect) and `data/ability_flags.lua`
  (`breakable`, `failroleplay`, `notrace`, `noentrain`, `failskillswap`, `noreceiver`,
  `cantsuppress`: which abilities Mold Breaker passes and which a move may copy, swap or take away).
  Every game reads these two lists; add a new ability or move there, by `--flags-only`, not in code.
- **Registration:** a game registers the rows it has no item for (by id or normalized name), so
  Emerald keeps its own Choice Band and Gold its Exp. Share. Gen 1/2: `src/held/gen12.lua` (Gold:
  ITEM pocket, HELD_NONE, `desc2`, the row's index). Gen 3: `src/held/gen3.lua` `register` at load
  (ITEMS pocket, `desc`; Choice Scarf / Specs carry hold effect 29 for the cart's lock; Luck
  Incense 32, Pure Incense 33, the Power items 24 (the Macho Brace's): the cart's own effects).
  Razor Claw / Fang are the evolution items: Gen 1/2 adds the effect to them, Gen 3 patches them
  to Scope Lens's / King's Rock's hold effect.
- **Effects:** `src/held/effects.lua`, a mechanics family on the core hook bus, the same file on
  every game. Red and Gold load it with the families (`src/gen12/main.lua`). Gen 3:
  `src/held/gen3.lua` builds a core of its own (`src/gen12/mech/core.lua`) and an adapter over the
  Gen 3 battle adapter (`GA`: the adapter calls the family uses), and fires the hooks from
  battle.damage / battle.accuracy / battle.crit / battle.charge_required (`Held.hooks`, at load),
  and from process-wide wraps of `Hit.run`, `Effects.run`, `HeldItems.of`,
  `Engine.switchInEffects`, `Engine.canSwitch`, a Residuals field phase `ndx_held` and
  `RealAbilities.speedModifiers.heldModern` (a hub on `HeldItems.__ndxHeldHub`, so a reload's
  state is the one asked). Red gained an `afterMove` hook (its performMove wrap) and both adapters
  a `missed` hook; field.lua / abilities.lua fold `weatherTurns`, `screenTurns`,
  `terrainTurns` and ask `hazardImmune`, `weatherImmune`, `ignoresWeather`, `noContact`,
  `abilityLocked`; the adapters' drain folds `drainHeal`. Gen 3's Protosynthesis / Quark Drive
  read `b.__ndxBooster` (Booster Energy) through `boosterOn(ad, ab, b)` in `src/abilities.lua`.
- **Outside battle:** `src/held/outside.lua` (Red / Gold): exp.gain (Red's Lucky Egg, Macho Brace
  and Power items' stat experience), battle.exp_award (Red's Exp. Share), happiness.changed
  (Gold's Soothe Bell; Red's is in `Evolutions.addFriendship`), encounter.roll (Pure Incense).
- **Not modelled:** Binding Band; Grip Claw on Red; Booster Energy on Red / Gold; Amulet Coin and
  Luck Incense on Red; Mental Herb against the games' own Disable / Encore; Loaded Dice on the
  carts' own multi-strike moves; Power items as anything but the Macho Brace on Gen 3.
- **Selling:** the HELD EXPRESS machine (`data/vending.lua` `held`; `assets/shop/HELDvendor2.png`
  is EVOvendor2 recoloured): Celadon 4F (8,5) / Lilycove 2F (6,2), Red Celadon 4F (18,2), Gold
  Goldenrod 4F (11,1). Gen 1/2 vending resolves a held slug to this game's id (ours or the game's
  own of that name) and draws its icon from the held atlas; Gen 3 draws the Bag's icon, which
  `src/item_art.lua` now answers from the held atlas too.
- **Tests:** `tests/held_items_test.lua [game]` (Gen 3), the held checks in
  `tests/gen12_mech_test.lua`, `tests/gen12_vending_test.lua`.

### In the real engine (`tests/drivers/gen12_probe.lua`)

One driver for both games: a party of new species (long names, #1000), the party and summary
screens, our own and a borrowed cry, a wild battle against a new species (Night Slash, then a
catch, with the type badges up), the Pokédex list near #1025 and Gholdengo's entry (it waits for
the cry, which plays in real time while the driver runs faster), a stone and a level evolution
through each game's own screens, an Exp. Candy, a new TM's party screen, the PC's box list, and a
save and reload (Red: the hidden friendship survives; box 30 lands in the mod's save data).

```bash
# from the gen1recomp root; SHOT_DIR gets the shots and driver.log
SHOT_DIR=/tmp/ndx-red  POKEPORT_VERSION=red  POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_probe.lua love .
SHOT_DIR=/tmp/ndx-gold POKEPORT_VERSION=gold POKEPORT_DRIVER=mods/national_dex_gen3/tests/drivers/gen12_probe.lua love .
```

- **Driver timing (gen1recomp 0.4.6+):** a driver's frames run far faster than 60 a second
  (about 300 measured), so anything on the clock (the vending screen's boot, cries, animations)
  needs a wait on its own state, not a frame count. `U.wait(240)` is under a second now.
- **Headless Gold / Crystal data (0.4.6+):** Gen 2's UI text, landmarks and swarms are required
  cache reads with no hand-typed fallback, and battle lines are ROM text by label. A built
  `game.data` needs the real `rom_text` (as `data.text`), `text`, `landmarks`, `encounters` and
  `events` (`tests/_gen12.lua` `GEN2_KEYS`). Battle text is the cart's own wording, capitals
  included ("PROTECTED itself!"): match it without regard to case.
- **Portable mode:** a checkout with `portable.txt` keeps its saves and `options.lua` in the
  checkout itself, and `POKEPORT_IDENTITY` does not move them. The probe starts a new game in the
  active slot and saves it, and the game rewrites `options.lua`, up to about 10 seconds after
  the driver's last line while it shuts down. Copy `options.lua` first, wait until no
  `love`/`lovec` process is left, then put it back and check its md5. The headless tests read
  `options.lua` too (their filesystem root is the checkout), so a probe's mod switches left in
  it make `tests/gen12_load_test.lua` fail.
- **Which mods load** comes from `options.lua`'s `modsByVersion[<version>]`, not the Mod
  Manager's `modProfiles`. For a clean run, set `red` and `gold` there to every mod off but
  this one. The original `national_dex` blocks this mod on these games (a manifest conflict).
- **Checked 2026-11-12 on Red and Gold: 0 failures.** Night Slash took Garchomp from 105 to 60
  HP. The entry pages show ft/in and pounds as the carts do: a Red record that carries
  `heightM` is drawn metric, so the projector only writes metres on a metric cart. Gold's
  summary prints `No.1000:L50` with no gap (the engine's layout), which the README notes.

Engine facts the design rests on (checked against the source, 2026-11-11):

- **Pictures:** `spriteFront`/`spriteBack` are required on Gen 1/2 records (`Schemas.lua`), and a
  missing file crashes the image load. New species point at our own placeholder pictures through
  `mod.path .. "/assets/..."`, as the engine's `example_mini_conversion` does.
- **New types in Gen 1 battle:** Gen 1 splits physical/special by type through
  `TypeChart.category`, which reads the merged `type_chart` records (`Damage.isSpecial`). A
  registered DARK/STEEL/FAIRY with a category works.
- **Extra fields on a Pokémon:** a Gen 1 save deep-copies the save tree whole (`SaveSerializer`),
  `scrubKnownMon` keeps unknown fields, and link trades carry `mon.extra` (`Protocol.lua`). So
  `mon.extra.national_dex_gen3` survives, which is where the Gen 1 friendship counter lives.
- **Evolution items, Gen 1:** a registered `item_effects` record's `use` runs before the cart's own
  item code (`ItemEffects.use`). Returning `"consumed", nil, { evolveTo = species }` makes the Bag
  play the evolution (`BagMenu`). The cart's stones are a fixed table (`STONES`), so new stones need
  this.
- **Evolution items, Gen 2:** `gen2ItemEffects[itemId]` with `action = "stone"` (top-level records
  keep unknown fields) and a `use` that calls `Evolution.checkMon(data, mon, { force = true, item })`.
  `Game2` then plays the evolution exactly as for a cart stone.
- **Gen 2 indices:** automatic species indices can hand out 255, the `.sav` list terminator, so the
  Gen 2 records set their own.
- **Gen 2 saves:** they have no orphan quarantine (`Gen2Compat.lua`), so removing the mod strands its
  species in a Gen 2 save. The README says to keep it installed.

## Regenerating the data

```bash
python -m pip install requests
python tools/build_species.py            # PokéAPI responses cached in tools/.cache
python tools/build_gen12.py              # data/gen12 (needs red, gold and firered imported, luajit)
python tools/build_api.py                # data/gen12/api (the read API's reference data)
python tools/build_move_split.py         # data/move_split.lua (Move Split's classes, from data/gen12/api)
python tools/build_art_heights.py        # data/art_heights.lua (from ../../poke-scale-realism/data/scale.json)
python tools/build_placeholder.py        # assets/gen12 (the Gen 1/2 placeholder pictures)
```

`build_species.py` empties `data/species/` before it writes, which takes `modern.lua` with it
(`tools/build_modern_learnsets.py` writes that one): rerun that tool afterwards, or restore the file.

### Where PokéAPI differs from the games (`tools/corrections.py`)

`build_species.API.get` passes every answer through `corrections.amend`: catch rates, growth rates,
egg cycles and level-up moves that PokéAPI has differently from Scarlet / Violet (checked against
PKHeX's copy of the games' tables, 2027-01-01). The newer Megas follow Legends: Z-A, not Pokémon
Champions, whose values PokéAPI mixes in: Mega Starmie has 140 Attack and Starmie's own Abilities, and a
Starmie keeps the one it has (`keepsAbility` in `data/gimmicks.lua`; every other Mega takes its form's
one Ability). Z-A has no working Abilities, so the other new Megas' are still Champions'. Add a wrong value there, not in a generated table.
Some generated files hold later edits by hand (`data/gen12/abilities.lua`, `battle.lua`, `moves.lua`,
`api/abilities.lua`, `api/species/008.lua`): run the builder with `--out` into a scratch folder
before and after a change, and carry over only the lines that differ between the two.

### Item icons: one folder

Every item picture the three icon sheets are built from sits in one folder, each as `<slug>.png`
(258 files: 39 evolution items, 16 form items, 205 held items, two shared). It is third-party art
(pokesprite, the Gen 9 Pack), so it lives OUTSIDE the mod, beside the other references:
`../../1SpriteReferences/WoobleDex Item Icons`.

```bash
python tools/build_items.py      --icons "../../1SpriteReferences/WoobleDex Item Icons"   # assets/items/icons.png
python tools/build_form_items.py --icons "../../1SpriteReferences/WoobleDex Item Icons"   # assets/items/forms.png
python tools/build_held.py       --icons "../../1SpriteReferences/WoobleDex Item Icons"   # assets/items/held_icons.png
```

Each builder takes `<folder>/<slug>.png` before anything else, so a new or better picture is one
file dropped in under the item's slug. The Grooming Clippers' and Ash's Cap's pictures
(`grooming-clippers.png`, `ashs-cap.png`) are Wooble's own and exist only in this folder: no pack
has them, so the collector leaves them as they are. `tools/collect_item_icons.py --pokesprite <pokesprite>/icons --gen9
"<Gen 9 Pack>/Graphics/Items" --to <folder>` refills the folder from the packs, finding each
picture as its builder would (form items from pokesprite's `items` folder first: `icons` has no
Reins of Unity or Ability Patch). It overwrites a pack picture replaced by hand. All three sheets built from the folder match the shipped ones pixel for pixel (2026-12-08).

Learnsets come from `build_species.VERSION_GROUPS`, newest first, by PokéAPI's version-group names
exactly (`brilliant-diamond-shining-pearl`, no "and": a misspelt group never matches, and its
Pokémon fall back to an older game). `build_gen12.py` keeps every move `data/gen12/moves.lua`
already has (a saved Pokémon may know it), so its move list only grows.

### The Generation X starters (`tools/gen10.py`)

#1026-1034 are not in PokéAPI: only Browt, Pombon and Gecqua have been shown, so every number for
the nine (stats, moves, sizes, Pokédex text, the evolutions' names are the owner's) is written by
hand in `tools/gen10.py`, the one source. `build_species.API.get` asks `gen10.serve(api, url)`
first: for `/pokemon-species/<dex>`, `/pokemon/<dex>` and `/evolution-chain/<90001+n>` it builds a
record in PokéAPI's shape (deep copies of Sprigatito's line's records for the fields not set,
move and ability ids looked up by slug), and `gen10.amend` adds the Fire / Fairy ones to
`/type/fairy`. Every builder shares that client, so `build_species.py`, `build_gen12.py`,
`build_tms.py`, `build_types.py`, `build_abilities.py` and `build_cries.py` take the nine through
their usual path; `LAST_DEX` is `gen10.LAST_DEX` in each.

- **Slots 1301-1309** (`gen10.slot_of`, `build_species.slot_of`): dex + 64 would put #1026 on 1090,
  the first form. Forms stay below `form_list.SLOT_CAP` (1300). Gold's index is still 1000 + dex.
- **Cries:** `cry` in each record is a National number; `build_cries.py` points the slot at that
  species' cry (Rowlet's line, Fidough, Dachsbun, Boltund, Sobble's line). A real `<ID>.ogg` in the
  pack would be taken first.
- **Rebuilding:** every existing file must come out byte-identical (2026-12-09: true for
  `data/species`, `data/types.lua`, `data/abilities.lua`). `data/tms.lua`'s `forms` lists drift
  (the form-change slots are not in them yet): keep the shipped lists, take only the new `dex`
  numbers. `data/gen12/moves.lua` is never copied from a rebuild: only the CHILLING_WATER row the
  nine need was added. `build_gen12.py`'s `KINDS` gives Red to Crystal their short categories.
- **Bounds:** the top National number is the highest registered (`fixups` `DEX_TOP`,
  `DexPatch.TOP`), Red's Pokédex `Dex.SIZE` 1034. The achievements stay at #1025, and so does the
  read API (`src/gen12/dex_api.lua`, `data/gen12/api`: no Showdown data for them).
- **Pictures** are the sprite pack's: third-party art for the three first stages is in
  `../../1SpriteReferences/gen10` (its `credits.txt`).

Tests: `tests/gen10_test.lua [game]`, `tests/gen12_gen10_test.lua`.

## The online Pokédex (GitHub Pages)

`docs/pokedex/index.html` (hand-written: one page, no build step, no library) joins three data
files by each Pokémon's link key (`garchomp`, `vulpix-alola`, `nidoran-f`), all written by
`luajit tools/build_docs.lua` with the other guides:

- **`learnsets.js`** (`window.LEARNSETS`): every Pokémon #1-1034 and every form, with typing,
  abilities, base stats, level-up (the originals twice: Modern Moves' merge, `lv`, and the cart's
  own, `lv0`), TM / HM (the cart's 58 and the added TM51+), FireRed / LeafGreen and Emerald tutors,
  and egg moves; each move's type, power, accuracy, PP, kind by type and with Move Split, and its
  text. Each tutor move says who teaches it (`WHERE` in the builder, by the cart's tutor number,
  traced 2026-11-21 from the carts' scripts: the map whose person sets VAR_0x8005 before
  ChooseMonForMoveTutor; Emerald's other 20 are Battle Frontier Lounge 7's, at the Battle Points
  each script puts in VAR_0x8008; the build stops if a cart's tutor order ever differs from
  `EXPECT`). The builder asserts every key is unique and every listed move has a row.
- **`evolutions.js`** (`window.EVOLUTIONS`), from `tools/build_evolutions.lua` (`build_docs.lua`
  runs it): every evolution step in words for three groups of games, which evolve differently:
  `g3` (the FireRed cart's own table for #1-386, `data/species`, forms, `crossgen.lua`, Gen 3's
  stand-in moves), `rby` and `gsc` (the cart's own rows up to #151 / #251, the rest from
  `data/gen12` the way `src/gen12/evolutions.lua` converts it: held items also used on Red, trade
  items used on Red, no rain, Plant cloak only, recoil -> level 36; Shedinja's Poké Ball).
  `describe()` is the one place a step becomes words; a new `when` key needs a line there. The
  generator asserts every target resolves and every key is unique.
- **`forms.js`** (`window.DEXFORMS`), from the forms block at the end of `build_docs.lua`: per
  form its kind (`Form change`, `Battle form`, `Regional form`, `Alternate form`), how it is
  reached and what turns it back (`ruleText` over `data/form_changes.lua`; battle forms from the
  `BATTLE` table there), its items, region, whether WoobleSpawns puts it in the wild (read from
  `../modern_spawns/src/species_pool.lua`'s REGIONAL and LOOKS sets: keep that checkout next
  to this one), the PokeAPI picture file (`tools/pokedex_art.lua`, from
  `python tools/build_pokedex_art.py`, rerun when forms are added); per base the hand-written
  `NOTES` and `SHOTS` (the Rotom Catalog and LaFurfrou pictures in `docs/images/forms/`, from
  `tests/drivers/forms_pages_probe.lua`); and every item with its price and stores (`soldAt`, as
  the item guide). A form with no rule, no evolution into it and no wild spot says the save editor
  makes it.

Pictures are linked from PokeAPI/sprites on GitHub (never copied into the repo); #1026-1034 have
none and show a drawn Poké Ball. Search matches a Pokémon's name or number, or the words its name
doesn't cover against one of its own evolution steps or its form's ways in ("eevee stone",
"gracidea"). Links are `#<key>`, `#<key>/<tab>` (overview, evolution, forms, moves, map) or `#<dex>`;
`?game=rby|gsc` picks the evolutions' game (also remembered). `docs/learnsets/` and
`docs/evolutions/` are redirects that keep the key and the game. Pages serves `docs/` from `main`
(`docs/.nojekyll`; `docs/index.html` redirects to the page):
https://poooooby.github.io/national_dex_gen3/pokedex/. Check a change in a browser at a desktop
width and at 400 px (headless Chrome won't go below about 500, so shoot a page holding a 400 px
iframe). None of it ships in the mod (`.modkitignore`).

**MAP tab and `docs/spawns/` (WoobleSpawns' spawn finder).** The `map` tab shows where the
Pokémon lives in the player's game with WoobleSpawns, for their seed. Its code, the engine (the
WoobleSpawns mod's own Lua in wasmoon), each game's snapshot and the full finder page live in
`docs/spawns/`, which is **not edited here**: WoobleSpawns' `tools/web/publish.mjs` rewrites it
whole and lists its files in a managed block of `.modkitignore` (see WoobleSpawns'
DEVELOPMENT.md "Web spawn finder"). The page itself only adds the tab, imports
`../spawns/maptab.js` when the tab opens (`mapTab()` above `// ---- the entry`), passes the
Pokémon's key, dex number, form flag and the evolutions game, and links SPAWN FINDER in the
header. Republish from WoobleSpawns whenever either mod's species or spawns change.

## Form changes (`src/forms/`, `data/form_changes.lua`)

A change between a Pokémon's base and one of its forms that is not an evolution (Shaymin and the
Gracidea is the first rule). A form is a species slot here, so the system only decides *where the
form lives*, by the rule's `scope`:

| Scope | Lives on | Ends |
|---|---|---|
| `kept` (Shaymin) | the Pokémon's own species: saved, kept through battles, fainting, switching | its rule's `revert` (night, a status, the PC, the Day Care) |
| `battle` | the battle's state, by party Pokémon; put back on when it comes in again | the battle's end |
| `active` | the battler only | a switch, a faint, the battle's end |

Nothing of ours is saved: a kept form's base is its rule's `base`, and the other two never reach
the party Pokémon. Only `kept` has a rule today; `battle` and `active` are the presenter's API for
the battle forms to come (they are tested, and nothing calls them yet).

- **`src/forms/core.lua`** (every game, no engine): rules, `use(mon, slug)`, `revert(mon, event)`,
  `tick` (night + status), `sweep`, `watching`. The game's side hands it a `host` (`keyOf`,
  `speciesOf`, `setSpecies`, `status`, `isNight`, `name`, `changed`).
- **Gen 3, `src/forms/gen3.lua`.** `setSpecies` is an evolution's steps without the Pokédex
  entry, rename, Shedinja and `pokemon.evolved`. The Gracidea is item 970 (`data/form_changes.lua`
  `items`; 970-999 are the form items' numbers), an `item_effects` record that returns `"kept"`;
  its icon is a cell of `assets/items/forms.png` (`tools/build_form_items.py`), handed to
  ItemArt's one `extra`. The PC: every way into a box calls `Storage.fullHealMon`, but so does the
  Hall of Fame for the PARTY, so the wrap only acts while one of Storage's own storing calls runs
  (`deposit`, `moveMon`, `placeHeldMon`, `restoreHeldMon`, `sendMonToPC`, each wrapped to count
  depth) or when the caller has no game session (the launcher's box records). The Day Care:
  `Daycare.boxify`. Night and status outside battle: `map.entered`, `save.loaded`,
  `battle.ended`, and every 8th `world.stepped` only while a form that minds them is in the party.
  `save.writing` sweeps the boxes as a net.
- **Gen 3 battle, `src/forms/battle_gen3.lua`.** `B.show(ad, b, slot, text, opts)` sets the
  battler's species (picture, cry, weight and real ability follow), types, ability and, for
  `active` / `battle`, `__ndxStat`. The engine works a turn out before it plays it and draws
  pictures from live state, so the old picture is held as the display's stand-in
  (`Anim.setShown`, what the engine does for a switch-out) and released when the form's line is
  pushed: the line's message id is `NDX_FORM:<battler>[:<cry slot>]`, read and stripped by a wrap
  of the `pushMsg` handed to `AnimSeq.begin` / `beginEvents`. Kept forms: a wrap of
  `Engine.afterAction` turns back a battler whose status rule holds, on the battle's COPY of the
  Pokémon (the engine writes species and stats back at the battle's end). A transformed battler
  is skipped (its `mon` is a stand-in carrying the copied species). `battle` scope:
  `st.__ndxForms`, re-applied in a `State.makeBattler` wrap (the one seam every way in uses).
  The stand-in also carries the types as they were (`__ndxHeldTypes`), which the type badges and
  OmniUI's cards ask for through `Healthbox.__ndxHeldTypes`, so a badge changes with the picture.
  The party screen's icons are rebuilt after a change only while that screen is open
  (`PartyMenu.isOpen`): `PartyMenu.reloadSprites` makes the screen's ball and icon sprites
  whether it is open or not, and made with it closed they stay on screen (two Poké Balls over
  the next battle's boxes, found 2026-12-07).
- **Red / Gold, `src/forms/gen12.lua`.** A species is its id. Red PC: every deposit ends in
  `PikachuFollower.modifyHappiness(save, "DEPOSITED", mon)` (all three versions call it). Gold PC:
  `Boxes.enterBox`. Gold Day Care: `Breeding.deposit`; Red's gentleman (`save.daycare.mon`) and
  our lady (`save.modData.national_dex_gen3.breeding.lady`) are looked at with the party. Gold's
  night is its own clock's NITE (`Clock.hour(save)` through `Palettes.clockDaytime`); Red's is the
  device's. Gold item index 940.
- **Red battle, `src/forms/battle_red.lua`.** The battler's `def`, `curStats`, `curTypes`, `name`
  and `sprite`, queued with `actNext` + `sayNext` while the battle plays its rows (Transform's
  pattern), at once while it waits on the player. A kept form's status is checked on
  `battle.turn_ended`. The picture: a kept form's is built as the engine builds a battler's; a
  form on the battler only takes `battle:speciesSprite(id, isPlayer)`, Transform's "looks like
  this species now" picture, because a sprite mod reads the species from the party Pokémon and
  that call is how g9-battle-sprites-gen3 learns a battler shows another one (it maps the
  returned picture to the species). `B.restore` builds the battler's own picture afresh for the
  same reason. The cry and the Super Game Boy palette follow too: the battle plays every cry
  and picks each picture's palette by the party Pokémon's species, so `Sound.playCry` /
  `playMoveCry` and `BattleState.sgbBattlePals` are wrapped (hubs `Sound.__ndxFormCry`,
  `BattleState.__ndxFormPals`) and answer with `battler.__ndxFormId` while a form is shown.
- **Gold battle, `src/forms/battle_gold.lua`.** The Pokémon's own identity goes into
  `volatile.preTransform`, which the engine puts back on every way out (`Battle:untransform`), and
  a `transform` event swaps the picture when the screen reads it. A kept form's status: a wrap of
  `Battle.applyStatus`.
- Tests: `tests/forms_change_test.lua [game]`, `tests/gen12_forms_change_test.lua`; drivers
  `tests/drivers/forms_probe.lua` (Emerald, FireRed) and `gen12_forms_probe.lua` (Red, Gold), 0
  failures 2026-12-07, pictures checked by eye on all four with g9-battle-sprites-gen3. For a
  Red / Gold run the shadow options need every other mod set `= false` by name (a mod the list
  does not name loads), and the third-party `g9-battle-sprites` OFF: it conflicts with
  g9-battle-sprites-gen3, and with it on the shots show no pictures at all.

### The other rules (2026-12-07)

`data/form_changes.lua` now holds a rule for every form a Pokémon changes into. What the core
(`src/forms/core.lua`) added for them, all engine-free and tested on every cart:

| Rule key | Meaning | Used by |
|---|---|---|
| `change.toggle` | the item on the form turns it back | Therians, Zygarde 10% |
| `change.any` | usable from any other form of the species; a rule whose `form` is its `base` is the way back | Oricorio's Nectars |
| `change.cycle` | each use steps to the next `cycle` rule, then the base | Rotom Catalog (a menu on three engines was not worth its risk) |
| `change.fuse` | the partner species leaves `ctx.party` into the Pokémon's mod bag (`extra.national_dex_gen3.fused`, the whole Pokémon table); the item on the form puts it back (needs a free slot) | Kyurem, Necrozma, Calyrex |
| `change.held` | `F.sync(mon)`: the form follows the held item's slug | Giratina, Dialga, Palkia, Ogerpon, Genesect, Arceus, Silvally |
| `change.knows` | `F.sync(mon)`: while it knows the move (National number) | Keldeo |
| `revert.days` | the day of the change is `bag.formDay`; `F.revert(mon, "timer")` | Hoopa |
| `learn`, `swap`, `fallback` | moves by National number through the host's `knows/learn/forget/replace` | Rotom, fusions |
| `scope = "battle"` + `change.held` | `F.enterRule(mon)`: applied by the presenter as the battler is made | Zacian, Zamazenta |
| `hp` | a battle form with its own HP; Gen 3 only (`F.battleHp`, `G.tickParty` puts the max back). While another mod scales the battler's HP (Max Raids' Dynamax), the rise is worked out on the Pokemon's own max and handed back to that mod to scale again: `exports.battle.setHpScaler(fn)`, `fn(battler) -> ownMax, ownHp, set(newMax, newHp)` or nil, kept on `Engine.__ndxHpScaler` and asked by `ownHp` in src/forms/battle_gen3.lua when the form comes and when it goes | Zygarde Complete |

Hosts. Gen 3: `held` maps item index -> slug through `Species.itemIndex` (live registry), wraps
`ItemUse.giveHeld / switchHeld / giveToMon / takeFromMon` to sync at once, and ticks on
`pokemon.move_learned`. Gen 1/2: the held item is `mon.item` (Gold) or the mod bag's `item` (Red),
synced on the usual ticks only (within 8 steps); moves resolve with `directMove` (never a
stand-in). The day is the device's date on every game (`G.day`, overridable in tests).

Battle forms. The triggers stay where they were (the abilities' code); what changed is that they
call the presenter:
- Gen 3 `C.form(ad, b, id, base, text, scope)` in `src/abilities_more.lua` reaches
  `src/forms/battle_gen3.lua` through `Engine.__ndxFormsBattle` (`show`, `restore`, `fits`).
  `fits` only lets a form onto its own base species (a Pikachu given Stance Change keeps the old
  stat-only behaviour, which is also the fallback when the presenter is missing). `keepAbility`
  stops the form's slot from replacing the ability that made it.
- Gen 1/2 `form(A, b, id, text, scope)` in `src/gen12/mech/abilities_more.lua` calls
  `mod.exports._formsBattle` (`battle_red.lua` / `battle_gold.lua`). Red applies queued rows, so a
  headless test flushes after a move.
- New triggers: Relic Song (Meloetta), Flower Gift's form, Minior's Core and Zen Mode's picture on
  Gen 1/2, Zygarde Complete at half HP (no ability check: plain Zygarde has Aura Break only),
  Zacian / Zamazenta on entry.

Data. The 52 new slots are 1218-1269 (`tools/form_list.py`: `TYPE_FORMS`, `FORM_TYPES`,
`BATTLE_ONLY`). `build_species.py`, `build_gen12.py`, `build_api.py`, `build_abilities.py` and
`build_types.py` were each run to a scratch folder and only the files that gained rows were
copied in (`data/gen12/moves.lua` differed in one unrelated row and was left alone). The 29 new
held items are 1476-1504 (`tools/build_held.py`, kind `form`). Form achievements count slots to
1217 only (`src/achievements.lua` `LAST_GOAL_FORM`). `MULTI_ATTACK` / `TECHNO_BLAST` take the
form's type in `src/move_rules.lua` `FORM_TYPE` (Gen 3).

Not built: Greninja's Ash form (ordinary Greninja has no Battle Bond), Burmy's cloaks, Deerling /
Sawsbuck seasons, Furfrou trims, Behemoth Blade / Bash, Hyperspace Fury's Unbound-only rule,
Zen Mode on Gen 3 (hidden abilities are not there), Complete Forme's HP on Gen 1/2. Not verified:
that a Gen 1/2 save keeps a fused partner inside the mod bag (Gen 3 saves keep Pokémon tables
whole), and none of this was run in a live game yet.

### How a change looks (2026-12-08)

- `src/forms/fx.lua` is engine-free: twelve kinds (glow, bloom, fuse, swipe, spin, zap, pulse,
  shatter, snap, rage, gulp, sink). `Fx.spec(rule, toForm, typeName)` reads the rule's `fx`
  (`{ kind, colour = { r, g, b } | "TYPE", grow = 1 | -1, turns, sparks }`; the way back turns
  `grow` round; no `fx` = a white glow), `Fx.pose(spec, frame, out)` gives the picture's offset,
  scale, turn, opacity and `tint` (0 = its colours, 1 = a flat silhouette), `Fx.spark` the sparks.
  The picture changes at `spec.swapFrame`, where the kind hides it best.
- Gen 3 battle (`src/forms/fx_gen3.lua`): `B.show` / `B.restore` queue an effect (`X.queue`) and
  put `anim general "NDX_FORM_FX:<n>"` in front of the line; a wrap of `Anim.tableScript` (hub
  `Anim.__ndxFormFx`) answers that name with a script starting the visual task `NdxFormFx`. The
  task poses the battler through its `present` (ox, oy, sx, sy, rotation, alpha, `palAffine`),
  calls the presenter's reveal (with the cry) at the swap, draws the sparks (`t.draw`, z FRONT)
  and puts the fields back. The line's mark is `NDX_FORM:<battler>:<cry>:<n>`: when the battle
  skipped the animation (a Substitute, a semi-invulnerable battler, headless) the line reveals
  the picture and plays the cry as before; `X.played(n)` stops a second cry.
- Gen 3 outside a battle: `X.scene(from, to, rule, toForm, { shiny, cry })` draws the same effect
  on the Pokedex picture (`Pokemon.frontPic(slot, 0, shiny, 0, "dex")`) in the middle of the window
  from `render.hud`, held through `src/hook_slot.lua` only while it plays (14 frames lead, 22
  tail). Both pictures fill one box, so `Fx.rest` stands the bigger form bigger and a glow's new
  picture starts at the size the old one swelled to (`spec.newStart`). Started by the Bag items'
  use (`G.playScene` in `useOf`) and by the held-item wraps (party species before / after). The
  change's line (`F.line(rule, toForm, mon)`, or the item's own text) shows in a bar under the
  picture from the swap on. While it plays, a layer `national_dex_gen3_form_fx` is on the Gen 3 UI
  stack (`hideBelow = false`, nothing drawn, every button taken): `Hud.isMenuOpen()` is true, so
  the player does not walk and no wild or trainer battle starts under it; it is popped when the
  scene ends, and `Layer.update` ends it half a second late should the drawing ever stop. The
  scene runs on the clock, not on frames. Its `render.hud` wrap has priority 1000 (the highest
  runs first and draws last): at 0, WoobleSpritePack's party screen, drawn from its own `render.hud` wrap,
  covered the whole scene. Night, PC and Day Care reverts play nothing.
- `tera` (2026-12-10, Tera Shift only): pictures from Lucidious89's [DBK] Terastallization plugin,
  packed by `tools/build_tera_fx.py --pack <plugin folder>` into `assets/forms/tera.png` (half
  size) + `data/tera_fx.lua` (cells, Essentials offsets). `Fx.TERA` holds the frame marks (jewel,
  three crystal pops, closed, flash, shards, shine, pulse, sound cues); `Fx.teraLayers` /
  `Fx.teraShard` give each layer's size and opacity. fx_gen3 draws them at `X.TERA_SCALE` (0.14:
  Essentials pixels against the battle's) round the battler, the shine with ordinary alpha (added
  light washed the field out); sounds are the packed ESS recordings (`state.packSound`, main.lua)
  with cart SEs as the fallback. Driver `tests/drivers/tera_probe.lua` (Emerald, FireRed 0
  failures, frames looked at). The HP box draws the battle's display copy
  (`Anim.present(id).displayHp` / `displayMaxHp`), so `setOwnHp` marks the battler and `B.reveal`
  copies its new numbers there at the swap (any `hp = true` form, either way).
  Red to Crystal (2026-12-10): fx_gb draws the same layers round the picture's middle at
  `X.TERA_SCALE` 0.1225 (Gen 3's for 56 px pictures) over its ball of light, the flash a rectangle
  over the screen, the cues through the pack's sounds (`packSound` in src/gen12/main.lua, the game's
  sound volume; the jewel falls back to `Fx.SOUNDS`). A form's own HP: battle_red raises
  `mon.stats.hp` / `mon.hp` in the swap row and syncs `shownHP` / `shownPx`; battle_gold raises
  `maxHp` / `stats.hp` (preTransform keeps the own max, a `Battle.untransform` wrap keeps HP no
  higher) and emits a `heal` event for the bar; both keep the own max in `state.hpHome` (raised
  once a battle) and put it back on `battle.ended`. At a battle's start: Red's rows go after the
  intro when `nextInsert` is nil (no row run yet); Gold's events made inside `Battle.new` wait in
  `battle.__ndxHeld` and the screen shows the Pokemon as it was (`battle.started` of the screen sets
  `shownMon` / `shownHp`) until the player's `startSendOut`, which lets them go (`B.flush`,
  `pushFront`). Driver `tests/drivers/gen12_tera_probe.lua` (Red, Gold 0 failures, frames looked
  at).
- Not built: a form put on at the battle's start without a line on Gen 3 (Crowned Zacian, a battle
  form coming back in).
- Tests: the last section of `tests/forms_change_test.lua`; driver `tests/drivers/forms_fx_probe.lua`
  films Hoopa's bottle, Arceus's Plate, Aegislash's stances and Wishiwashi's school (Emerald, 0
  failures 2026-12-08, frames looked at).

### Nothing lost, nothing stuck (2026-12-08)

- Fusion: `F.use` refuses (`Forms.NEEDS_HEALTHY`) when no other party Pokemon than the partner
  can battle (`able`: not an Egg, hp > 0; a host may give `host.able`).
- A fused Pokemon (`F.fused(mon)` -> its partner) does not leave without it. Gen 3: a wrap of
  `ReleaseSeq.start` puts `Forms.FUSED_STAYS` in the PC's message box and starts nothing; a wrap
  of `Family.canTradeSelectedMon` answers `CANT_TRADE_INVALID_MON` (cable and online trades both
  ask it); a wrap of `Storage.releaseMon` is the net (another screen, a script): the partner goes
  to the PC. Gold: `Boxes.release` / `releaseFromParty` return `false, FUSED_STAYS` (the screen
  shows the reason). Red: the release list is a `ListMenu` of kind `pc_box_release`; a wrap of
  `ListMenu.new` wraps its `onChoose`. Red / Gold trades cannot be refused from a mod (the
  screens are the engine's): on `trade.completed` the sent Pokemon's partner goes back to the
  party, else a box with room; on `pokemon.received` a received Pokemon's partner is dropped. No
  partner lost, none doubled.
- `F.settle(mon)`: a saved Pokemon whose species is a form of scope `battle` / `active` goes back
  to its base. Party and Day Care on save.loaded / map.entered / game.ready only (never where a
  battle may run: Gold's battle forms are on the battling Pokemon itself); boxes in the
  save.writing sweep. `Editor.addToCatalog` skips `battleOnly` forms (Gen 3 editor; the Gen 1/2
  editor lists the registry's species and still shows them).
- Boxes: the save.writing sweep is `F.keep(list)` = PC revert + settle + `F.sync`. Gen 3 also
  wraps `Storage.detachHeldItem` (sync at once) and `Storage.withdraw` (the party's check).
  Gen 1/2: `world.stepped` ticks at once when the party's size changed (a withdrawal).
- Tests: "nothing is lost, nothing is stuck" in `tests/forms_change_test.lua`, the fusion block
  of `tests/gen12_forms_change_test.lua`.

### Left to cover, covered (2026-12-08)

- **Red to Crystal effects** (`src/forms/fx_gb.lua`). The picture cannot be recoloured there, so
  the motion is a transform round the game's own draw and `tint` is a ball of light over it.
  Red: `battle_red.lua` inserts rows after the running one (start, `{ wait = swapFrame }`, the
  swap + cry, wait, stop, the line); `BattleState.drawBattlerPic` wrapped (hub
  `BS.__ndxFormFx`). Gold: `battle_gold.lua` emits `{ kind = "ndx_form_fx", moveAnim =
  "NDX_FORM_<KIND>", animParam = n }` before the `transform` event; the move animation is a
  battle_anims script that only waits to the swap frame (`ndx:form:<kind>`), `startAnim` wrapped
  starts effect `n`, `drawPic` wrapped poses it; BATTLE SCENE off = no effect. Outside battle:
  `src/forms/scene.lua` (now shared; hosts in fx_gen3 / fx_gb), pictures from a sprite mod's
  `frontArt(mon)` export (the new species' file is a placeholder), a state on `game.stack` holds
  the game. With no picture at all the scene plays as light. Drivers
  `tests/drivers/gen12_forms_fx_probe.lua` (Red, Gold: 0 failures 2026-12-08).
- **Entry on the first turn (Gen 1/2)**: `src/gen12/mech/abilities_more.lua` ran its entry
  handler only on `switchedIn`; `battleStarted` / `turnStarted` now run it once for each of the
  two a battle starts with (`v.moreEntered`).
- **Notices** (`F.notices`, `F.mute`, `F.takeNotices`): every change is noted unless made inside
  `F.mute` (an item's use, a battle's own status revert, the save's box upkeep, the give / take
  wraps that show it at once). Hosts flush on `world.stepped` when nothing is in the way
  (`G.tellChanges`: Gen 3 no battle + `Hud.isMenuOpen()` false; Gen 1/2 the overworld on top of
  the stack) through the scene, which queues (`S.queue`).
- **Crowned on entry (Gen 3)**: a wrap of `Abilities.switchIn` (hub.entered) shows the held
  `enterRule` with `B.show(..., { scope = "battle" })`; coming in again it is put back on
  silently by `State.makeBattler` as any battle form. Gen 1/2 passes the line to `form()`.
- **World forms** (slots 1270-1286): `change.season` is part of `F.sync` (`host.season()`: a
  season a month, January spring; Gen 3 from `Rtc.hostInfo`, Gen 1/2 `os.date`);
  `change.terrain` is `F.cloak(mon, terrain)`, called for the party on `battle.ended` (Gen 3
  only: `opts.terrain` = `ConditionalEvos.terrain`; every Burmy in the party, the battle does
  not say who fought). Furfrou: `cycle` item `grooming-clippers` (983 / Gold 953; an item of ours, its
  icon by Wooble), `revert = { days = 5, pc = true }`.
- **Moves a form decides**: `HYPERSPACE_FURY` and `IRON_HEAD` -> `BEHEMOTH` in
  `src/move_rules.lua` `BY_ID_RULE`; Gen 1/2 a `beforeMove` and a `damageMult` hook at the end of
  `src/gen12/mech/power.lua`. Behemoth Blade / Bash are not moves here: Iron Head's power.
- **Blocked, not built**: Zen Mode and Battle Bond (Ash-Greninja) are hidden abilities, and no
  game here ever gives a hidden ability (`tools/ability_map.py`: hidden only when no regular slot
  maps; Gen 1/2 never picks it). They need a way to get one first.
- Timer with no start day: `F.ends(mon, "timer")` stamps today. Fusion: the partner standing
  first in the party. Gen 1/2 `offer()`: the form's move through `Screens.push(g,
  "MoveLearnMenu", ...)` (Red) / `game:learnMoveOn` (Gold) once the scene ends (`opts.onDone`).

### UX pass (2026-12-08)

- **A list to choose from** (`S.choose` / `S.input` in `src/forms/scene.lua`; `F.choices`,
  `F.choose` in the core): an item with `choose = { title, prompt, base, baseNote }` in
  `data/form_changes.lua` (the Rotom Catalog, the Grooming Clippers) shows its `cycle` rules' `label` /
  `note` and the base. The item's use returns "kept" with `prompt` as its message; the pick is
  made in `onPick` (with its scene). Without a screen (headless, `X.choose` nil) the item steps
  to the next form as before: the unit tests switch the list off to test stepping, and test the
  list through `onPick`. Input: Gen 3 `Layer.handleInput`, Gen 1/2 the layer's `update` with
  `game.input`. The list sizes itself to the window (ten trims on the Game Boy's 144 rows).
- **One hold**: `hold()` / `release()` in the scene count nothing but are idempotent (`S.held`).
  A pick's scene used to push Red / Gold's layer a second time and pop it once: the game stayed
  frozen. Found by the Gold driver.
- **The list was first drawn before it was defined** (a forward reference), which only a real
  draw shows: the headless tests cannot. The hud wrap now pops only what its own draw pushed
  (`getStackDepth`), never another mod's.
- **Sounds**: `Fx.KINDS[kind].sound` is a cue, `Fx.SOUNDS.gen3 / gen1 / gen2` its sound by the
  engine's own name (Gen 3 through `se_ids`: a name a game lacks plays nothing).
- **Why not**: `F.use` returns `AT_NIGHT`, `IN_ITS_STATE`, `NEEDS_PARTNER` (the partners named),
  `NEEDS_HEALTHY`, `NO_ROOM`, `DAYS_LEFT`; Gen 1/2 passes them on instead of its "no effect".
- **One line**: with the party screen up (Gen 3 `PartyMenu.isOpen()`; Gen 1/2 always, an item is
  used from it) the scene shows no line of its own (`text = false`): the game's message carries it.
- **Not built**: "ABLE / NOT ABLE" on the party screen (the Bag decides eligibility inside the
  engine); a Summary line for the days left or the partner; an in-game hint for the FORMS tab.
- In-game, 2026-12-08: `forms_fx_probe.lua` on Emerald, FireRed, Ruby and
  `gen12_forms_fx_probe.lua` on Red, Gold: 0 failures each; `forms_more_probe.lua` (Emerald) and
  `gen12_forms_more_probe.lua` (Red, Gold): 0 failures.

### Hidden abilities and Burmy, as the games do (2026-12-08)

- **Ability Patch** (item 984 / Gold 954, registered with the form items, `patch = true`).
  Data: `tools/build_abilities.py` writes `hidden` (every species, 1-1025) and `hiddenForms` to
  `data/abilities.lua`. REBUILD ONTO A COPY OF THE SHIPPED FILE: `existing_ids` reads the `--out`
  path, and a fresh path renumbers every ability (ids are saved in Pokemon).
  - Gen 3 (`src/hidden_ability.lua`): a hidden ability is the Pokemon's, not the species':
    `mon.extra.national_dex_gen3.hiddenAbility = true` plus an explicit `mon.ability` /
    `mon.abilityId`, which the engine reads before the species' pair (`State.makeBattler`, the
    summaries). `H.apply` puts it right on `pokemon.evolved` and in `G.setSpecies`.
    `RealAbilities.hiddenKeyFor` lets `src/abilities.lua`'s species-and-slot naming answer the
    hidden key. No species table is written (`cart_untouched_test`).
  - Gen 1/2: `data/gen12/battle.lua` already had the hidden ability as each list's third entry;
    `rawAbility` / `core.abilityForMon(record, dvs, mon)` return it for a patched Pokemon
    (`core.patched`, the same flag). `G.patch(mon)` in `src/forms/gen12.lua`.
- **Zen Mode** on Gen 3: def id 256 (`zen-mode`), `More.endOfTurn` (`b.__ndxAbZen`): half HP ->
  `C.form(DARMANITAN_ZEN | DARMANITAN_GALAR_ZEN)`, above half back.
- **Battle Bond** is not a hidden ability (Greninja's is Protean): see "Ash's Cap and Battle Bond".
- **Burmy**: only a Burmy sent out changes. Gen 3 notes the party SLOT of every player battler
  made (`hub.sent[b.partyIndex]` in `State.makeBattler`'s wrap: the battle works on copies, so
  identity does not find the party Pokemon; found by the Emerald driver). Gen 1/2: the Pokemon
  itself, from `battle.started` / `battle.battler_switched`; the ground is `G.ground()` at
  `battle.started` (Gold `map.def.environment`, Red `map.def.tileset`).
- In-game 2026-12-08: Emerald (Patch from the party screen, Zen Mode at half HP in a battle,
  Burmy lead / bench), Red and Gold (Patch, ground): 0 failures.

### Ash's Cap and Battle Bond (2026-12-08)

- Battle Bond is no species' ability (Greninja's hidden one is Protean), so it is put on ONE
  Pokemon: item `ashs-cap` (985 / Gold 955, `special = { base = "GRENINJA", ability =
  "battle-bond" }`) sets `mon.extra.national_dex_gen3.specialAbility = "battle-bond"`. It
  stands before a hidden ability and counts only while the Pokemon is that species or a form of
  it. Gen 3: `H.special` / `H.giveSpecial` in `src/hidden_ability.lua` (def id 257,
  `BATTLE_BOND`); Gen 1/2: `core.special` in `src/gen12/mech/abilities.lua` (`BATTLEBOND`).
- The form: `GRENINJA_ASH`, slot 1287, battle-only, rule scope `battle`. Gen 3: the user's
  knock-out branch in `src/abilities.lua` (`BATTLE_BOND = "onDamage"`) shows it through the
  presenter's hub; Gen 1/2: the knock-out branch in `mech/abilities_more.lua`.
- For other mods (a prize Greninja): `exports.abilities` on every game:
  `giveBattleBond(mon) -> done` (idempotent; a Greninja only), `hasBattleBond(mon)`,
  `patch(mon) -> done, line` (the Ability Patch's toggle), `hasHidden(mon)`. They act on the
  Pokemon's own table, before or after it is given.
- The Cap is for good (2026-12-08, later): `specialAbility` is the Pokemon's HIDDEN ability from
  then on (`H.entry(slot, mon)`; Gen 1/2 `core.special` under `core.patched`), and the Cap also
  sets `hiddenAbility`. The Ability Patch flips it as any hidden ability; a second Cap fails.
  `exports.abilities.hasBattleBond` = changed AND switched on.
- Battle Bond only when the battle goes on (2026-12-08, owner saw it after the last foe fainted):
  Gen 3 another Pokemon with HP in the target's side's party (`st.foeParty` / `st.playerParty`,
  not the target's own `partyIndex`); Gen 1/2 `A:replacement(t)`. Never in a wild battle. Its
  effect has no `grow` (the two are the same size); what still jumps at the swap is the two
  back pictures' own poses (the pack normalises Greninja's crouch 1.167, Ash's 1.029).
- Water Shuriken as Ash-Greninja: Gen 3 rule `WATER_SHURIKEN` (power 20 in `prepare`, `M.move.hits
  = 3` in the `Hit.run` wrap); Gen 1/2 a 4/3 `damageMult` only (its hit count is the cart effect's).
- In-game 2026-12-08: Emerald, Red, Gold: the Cap, the knock-out, Greninja again after (0 failures).

### What the screens say, and the last moves (2026-12-08)

- **ABLE / NOT ABLE** (Gen 3): `F.usable(mon, slug, ctx)` is `use` run dry (the `dry` argument
  returns at each point where a change would be made; nothing is written). `G.ableWith(item, mon)`
  answers for the form items, the Ability Patch (`H.canToggle`) and Ash's Cap (`H.canGive`), `nil`
  for any other item. The party screen has one public seam for a label column,
  `PartyMenu._minigameEligible(slot, mon)`, read only by its labels: a wrap of `PartyMenu.show`
  (hub `PartyMenu.__ndxFormsAble`) sets it after the engine's own reset when the screen opens in
  `mode = "use"` with one of our items. Red to Crystal have no such seam (Red's column is keyed to
  TM and stone data), so there the refusal line says why.
- **The summary's line**: `F.note(mon)` -> `"days", n` | `"fused", name`; `F.noteText(mon, short)`
  -> "5 DAYS LEFT" / "WITH RESHIRAM" (short, ten letters: "5D LEFT" / "W/RESHIRAM"). Gen 3:
  `DS.note` + `spot.note` in `src/dynamax_summary.lua` (a plate at the top of the picture frame,
  every page; the 3 x 5 font has the whole alphabet now). Red: row 136 of the info page. Gold: the
  last row of the stats page's left column, the nature and ability moved up one (`hub.note`, set
  by `src/gen12/main.lua` once the forms are in).
- **FORMS page hints**: `Forms.hints(data, short)` (module level, no host) -> `{ [form id] =
  words }` from each rule's `change` (a rule's `hint` / `shortHint` and an item's `hint` say it in
  their own words). Gen 3's grid draws a second, greyer line when the pictures stay at least
  `HINT_MIN` (24) px, the short words where the column is too narrow. Red and Gold show the full
  words on a row of their own. Red's page asks a sprite pack's `frontArt` export first
  (`opts.art`): this mod's file for a new species is one placeholder, which a sprite mod only
  replaces in pictures the game draws itself.
- **Behemoth Blade / Bash** are moves 778 / 779 (Gen 3), National 781 / 782 (Gold's index), hand
  added to both move files and kept by the builders (`FORM_MOVES` in `build_moves.py`: no
  learnset names them). A rule's `swap` on a battle-scope form is made on the battle's side only:
  Gen 3 `State.ensureBattleMoves` (Mimic's battle-only list; the slot marked not permanent, so
  neither the move nor its PP is written back), Red a `curMoves` list of its own (the other
  entries the Pokemon's own tables), Gold `mon.moves` replaced after `preTransform` kept the
  original (the engine's untransform puts it back). The pack has no animation for them: they play
  Sacred Sword's and Iron Head's (`EssAnims.ALIASES`, `Ess12.ALIASES`).
- **Water Shuriken on Red to Crystal** runs on the mechanics (`mech = { g3 = "HIT" }` with
  `minHits` / `maxHits`; `FORCE_MECH` in `build_gen12.py`), because no cart effect is both a
  priority hit and a multi-hit. `core:move("WATER_SHURIKEN", ...)` in `mech/power.lua` makes
  Ash-Greninja's three.
- **Sizes**: the 70 form pictures the pack gained had no row in poke-scale-realism's dataset.
  They were measured with its own code without writing to that repo, the rows added to the
  pack's `data/sprite_scale.lua` and to `data/art_heights.lua` by hand. Recolours stand as their
  base does; Mimikyu Busted, Palafin Hero and Minior's core take the Pokedex height (their
  measurement could not be trusted). A full `python -m psr` followed by `build_art_heights.py`
  replaces these rows with the dataset's own.
- `exports.forms = { usable(item, mon), note(mon, short) }` on every game, for another mod's party
  screen or summary (WoobleOS draws its own).
- `exports.lookOf(species, personality, nature)` -> the species number a wild one will be in its battle and
  once caught (`data/form_looks.lua`), the same number where nothing changes; for a mod that shows it on the
  map first. `nature` only counts on Black / White. Red to Crystal: `lookOf(id, dvs)` -> id.
- `exports.shinyTries()` (Ruby to Emerald) -> 2 with the Shiny Charm, else 0. A mod that rolls the shiny itself
  adds them there and puts `shinyRolled = true` on the ENCOUNTER it hands `startWild` (the engine does not pass
  unknown `opts` on to the battle), so the Charm is not rolled a second time.
- Drivers: `tests/drivers/forms_notes_probe.lua` (Gen 3: the labels, the notes, the grid drawn to
  h_*.png, a Zacian battle), `gen12_forms_notes_probe.lua` (Red / Gold). Emerald, FireRed, Red
  and Gold: 0 failures.

## Parity gaps closed (2026-12-10)

The owner asked for the gaps between the games to be closed: nine on Red to Crystal, then the ones
left on FireRed to Emerald.

### Red to Crystal

- **Honey** (`src/gen12/honey.lua`): the item is a held item (src/held/gen12.lua registers it);
  Bag use outside a battle is Sweet Scent. Gold ends through its own `World:sweetScentEncounter`
  (gates, swarms, roamers, the Bug-Catching Contest all apply) and the Pack's own exit; Red has no
  Sweet Scent, so the encounter a step would roll is forced through `OverworldState:rollEncounter`
  (the encounter hooks see it as a step's). Honey Gather is real in `mech/abilities_more.lua`.
- **Illusion, Imposter, Corrosion, Ball Fetch** are real in `mech/abilities_more.lua` (no
  stand-in). Illusion lends the last party member's looks and name until a damaging hit.
- **Basculegion** by recoil: the battles tell recoil taken as the core event `recoilTaken`
  (src/gen12/battle/red.lua / gold.lua), kept on the mon's bag (`recoilTaken`) and read by
  src/gen12/evolutions.lua's `recoil` condition.
- **Gold Day Care** (`src/gen12/breeding_gold.lua`, hub `Breeding.__ndxBreeding`): Manaphy lays a
  Phione EGG (`Breeding.eggSpecies`); a Destiny Knot on either parent makes three of the EGG's four
  DVs come from the parents (`Breeding.makeEgg`; its HP DV and stats are worked out again).
- **OmniUI** (`src/gen12/omni.lua`, `Omni12.install(api, opts)`): the same three things as Gen 3's
  bridge minus the Dynamax tab. `registerBattlerBadge`'s `raw` on Gen 1/2 is the slot itself
  (`.types` are names: `TypeBadges.ids`); the live battler for the chips is found on the game's
  stack (Red `s.isBattleState`, Gold `s.activeMon == GS.activeMon`). The chips come from
  `src/gen12/stat_hints.lua`'s `state.chipsFor(battle, battler, who, playing, out)`, so OmniUI's
  cards show cause then effect as the HUD chips do. `registerMoveCategoryProvider` answers a
  damaging move only: `core.moveCategory` first (Move Split), else Red's `move.category` /
  `TypeChart.category`, Gold's `Damage.isPhysical` (in a pcall: it errors without chart
  categories). OmniUI's registries outlive a game switch, so one registration per OmniUI
  (`GameVersion.__ndxOmni12`) calls a hub the latest install refills. Test
  `tests/gen12_omni_test.lua` (a stand-in API).
- **Red held items**: Grip Claw (binding lasts its longest), Binding Band (the bind's chip x4/3,
  `trapDamage` fold in `src/held/effects.lua`), Booster Energy, and prize money. Red pays
  `self.trainer.baseMoney * level` (BattleState), so `core.doublePrize(A)` (mech/held.lua) swaps
  `battle.trainer` for a copy with `baseMoney` doubled, once per battle (`__ndxPrizeDoubled`),
  when a player's Pokemon holding a `money` item (Amulet Coin, Luck Incense) comes in. Gold has
  its own `battle.amuletCoin`.
- **Clock Source** is one row on every game (options share one bucket per mod); on Red to Yellow
  its words say the device is always used.

### FireRed to Emerald

- **Binding Band** (`src/held/gen3.lua`): `Rules.partialTrap.chipAmount(maxHp)` is given no
  battler, so two battler phases, `ndx_bind_on` / `ndx_bind_off`, are put around
  `partial_trap_chip` in `Rules.BATTLER_PHASES_ORDER` to say whose chip it is; the wrap then folds
  it through `hub.bindFold(n, bound.expTrapSource, bound)` (x4/3 when the binder holds the band).
  Guard `Rules.__ndxBindingBand`.
- **Power items** carry the Macho Brace's holdEffect (24), which `Pokemon.gainEVs` doubles. The
  wrap (`Pokemon.__ndxPowerItems`, `hub.powerGain`) blanks the item for the original call, then
  adds `Held.POWER_GAIN` (8, twice with Pokerus) to `Held.POWER_EV[stat]`, within 510 / 255.
- **Destiny Knot** (`Breeding.installKnot(isKnot)` in src/breeding.lua, wired in main.lua):
  wraps `Engine.inheritIVs` once (`_nationalDexKnotWrapped`); with a knot on either parent,
  `Breeding.KNOT_IVS` (5) distinct IVs each come from a random parent.
- **Me First, Bestow, Teatime** are real moves 780-782 (`tools/build_moves.py` MANUAL + words;
  the rows were copied BY HAND into data/moves.lua from a scratch build, as always, and the egg
  moves / Polteageist's level-1 Teatime into the species shards and data/species/modern.lua the
  same way). Me First (`like` Mirror Move, effect 9) goes through move_field's
  `Engine.resolveMove` wrap: `MoveField.chosenAttack(st, foe)` is the foe's chosen damaging move
  this turn (none once it has moved, none for Me First itself or a move Copycat may not copy),
  set as `expLastTakenMove` for the one resolve; `__ndxMeFirst = st.turn` makes the Damage.calc
  wrap multiply by 1.5. Bestow and Teatime are `statusRule`s in src/move_rules.lua; Teatime runs
  `MoveRules.eatBerry(ad, b)` on everyone holding a Berry (by hold effect: HP, the five
  confusion Berries, stat Berries, cures). Their animations are the Gen 9 project's (a rebuild
  of `tools/build_ess_anims.py --no-sounds` picked them up). The Gen 3 fork fingerprint was
  re-recorded for learnsets / egg moves only.
- Writing Lua through a Bash heredoc into Python: this shell turns `\\` into `\` even in a quoted
  heredoc, so a Lua `"\n"` written that way becomes a real line break. Write such scripts with an
  editor (or the Write tool) and check the result with `luajit -bl`.

## Audit fixes (2026-12-10)

The Critical and High findings of the 2026-12-10 audit (AUDIT_TODO.md, as committed in
71e7c54; the open Medium and Low items are kept locally, not in the repo), fixed and each checked with its test failing
without the fix.

- **Counters on battle copies** (`src/counters.lua`): the Gen 3 battle works on shallow copies of
  the party (`PartyView.fromSession`) and `Party.applyBattleFields` copies back a fixed field list
  that has none of ours. `keep(index, copy)` writes `recoilTaken` and shares `moveUses` with the
  session's party mon (`sessionMon`: same table, or same `personality` + `otId`). Test:
  `tests/counters_test.lua` (Primeape and Basculin through PartyView over two battles).
- **Link battles** (`src/gen12/mech/split.lua`, `src/gen12/modern_rules.lua`): `split.isLink(battle)`
  (Red `kind == "link"`, Gold `linkBattle`) turns Move Split and Modern Rules off for the battle;
  the link fingerprint covers mod id@version, not options. Test: `tests/gen12_mech_test.lua`.
- **Item lookups after the freeze** (`Species.freeze`, `src/species.lua`; `ConditionalEvos`'
  `itemName`): from `mods.loaded` the registries are frozen (Loader emits it after freezing), so
  `Species.itemIndex` answers from a memo built in one pass (first id / name wins, as the scan
  did). Before it, the live scan. Test: `tests/item_index_test.lua [game]` (same answers, 0 walks).
- **Dex counts** (`src/fixups.lua` `installFormDex`): the count wraps fill scratch views instead
  of building three tables per call (`busy` falls back to fresh tables when nested). Test: the
  garbage check in `tests/forms_test.lua`.
- **Stat Hints** (`src/stat_hints.lua`): the Renderer wrap is a hub (`Renderer.__ndxStatHintsBlit`)
  whose `note` each install replaces, so a second load after a game switch places chips again;
  `drawQueue` runs under `push("all")` / `pcall` / `pop()`. `Core.drawLayer` (ess) and the RSE
  FORMS page restore the graphics state on an error the same way.
- **OmniUI** (`src/omni.lua`): the hub lives on GameVersion (`__ndxOmni3`), which survives the
  session flush that drops Healthbox, so a game switch never registers twice; the badge, chip and
  Dynamax tab options are built once (OmniUI's themes only read them).
- **Gold's clock** (`src/gen12/evolutions.lua`, `src/forms/gen12.lua`): with Clock Source on the
  game, the evolution check reads `GameClock.hour(save)` and hands it to
  `Palettes.clockDaytime(hour)` (no argument means the host clock); dusk is game hour 19. Forms
  re-check night on `mod.options_changed` for `clock_source`. Test: `tests/gen12_evolutions_test.lua`.
- **Memory** (`src/cry_idle.lua`): a mod reads a file whole (no ranged reads), so a cry pack (about
  10 MB) lets its bytes go after `Idle.SECONDS` (180) with no cry needing them; the decoded cries
  stay cached. Trackers sit in a weak set on GameVersion and any load's `map.entered` sweeps them,
  so a Gen 1/2 pack held by `Sound.__ndxGen12Cry` after a switch to Gen 3 goes too.
  `Core.dropSounds` drops the ess sound file's string at the battle's end. Not measured on
  Android yet. Test: `tests/cry_idle_test.lua`.
- **New tests for untested paths**: `tests/hook_slot_test.lua` (against the engine's Hooks chain,
  then nothing per frame held after game.ready), `tests/exp_candies_test.lua [game]`,
  `tests/schema_patch_test.lua [game]`, and the Bigger PC option event in `tests/big_pc_test.lua`.
  The schema patch test found `SchemaPatch.install` could leave the pokemon write patched when a
  later spec had no write; it now checks every spec before swapping any.

### The Medium items (2026-12-11)

- **main.lua** (the Gen 3 entry): one `opt(key, default)` for option reads (a nil `modern_moves`
  reads ON, as on Gen 1/2); one live `gameFamily()` ("frlg" | "rse" | "rs" | nil, also used by the
  save editor, which sets GameVersion before it loads mods) with `currentGame()` /
  `movesFamily()`; `slotById` (species and forms) and one forms-only `formSlotById`; data files read
  once (`moveRows`, `tmRows`, `readOnce` for abilities / form_changes / move_flags; `fairyData()`
  stays a fresh read because it writes into the moves). The `game.ready` handler is five steps
  (`installMoves`, `installBattle`, `installTypesAndDex`, `installItemsAndForms`,
  `installBattleScreens`), each a named function above it, run in that order; it had reached 59 of
  LuaJIT's 60 upvalues as one body. New work goes into the step it belongs to.
  `tests/upvalue_test.lua` fails when any function in main.lua, options.lua, src/ or data/ holds
  more than 50 (the most today: the vending screen's draw, 49).
- **Moves' summary texts** (`src/moves.lua`): the `SummaryData.moveDescription` wrap reads
  `SummaryData.__ndxMovesHub` (rows + family), which every install refreshes.
- **Foes and partner** (`src/abilities.lua`): `RealAbilities.foesOf(ad, b)` / `partnerOf(ad, b)`
  are the one helper; abilities_more, move_field (`MoveField._abilities`), move_rules
  (`MoveRules.abilities`, from `install` or handed over by abilities_more), held/gen3 (`GA:foes`)
  and held/effects use them. A fainted foe is never in the list.
- **Move fixes found by the edge-case tests**: Bestow fails on a form-deciding item
  (`formBound` in move_rules.lua, the `held` rules of data/form_changes.lua); Teatime forces the
  eat past Unnerve (`MoveRules._forceEat`); Me First fails against a foe mid-charge.
- **Achievements** (`src/achievements.lua`): a dirty flag; map.entered / screen.popped refresh only
  when dirty. Gen 3 marks it through `Dex.__ndxMarks` (bumped by the fixups setSeen / setCaught
  wraps); Gen 1/2 calls `state.markDirty()` from Register Owned and on catch / evolve / gift /
  battle end / load.
- **Hubs that let an old load go**: Day & Night (`hub.ref`, weak), Red's mechanics hubs
  (`liveHub` in src/gen12/battle/red.lua: `StatusRegistry`, `BattleState`, `Status`), Gold's
  `Sound.__ndxGen12Cry`, Gold's battle hubs (`Gold._liveHub` in src/gen12/battle/gold.lua:
  `Battle.__ndxMech`, `__ndxRecoil`, `__ndxTrapHub`, `__ndxMechResid`; per-call state `from` /
  `mover` stays on the hub). Not yet: `SummaryMenu.__ndxInfo` (src/gen12/summary.lua).
- **Per frame**: Dynamax marks (`pcMark`, `moduleOf`), the vending screen's input, the choice pages
  (layout kept as `c.sheet` per window size / theme / count; texts per value), the FORMS page
  (`drawPage`, `drawGrid` laid out once per list), `F.noteText` cached per value, Gen 1/2 Summary
  (`noteOf`, `spdOf`, `splitOf`), form effects on Gen 1/2 (`posed` takes the draw and its
  arguments), Gold palettes (one table per species), Gen 1/2 per-frame options (`shown(key)`,
  dropped on `mod.options_changed` at priority 1000).
- **Gen 1/2 `exports.clockSource`** follows the Clock Source option on Gold to Crystal.
- **Tests added**: item_art, gen12_summary; option events in type_badges / day_night /
  forms_change / gen12_extras; Pokedex order equality in forms_test; edge cases in move_gaps /
  doubles / held_items; editor_stock takes `[game]`. Tests that leave an option unset read the
  player's own gen1recomp/options.lua: set every value a check depends on.
- `honey_test` on Emerald / Ruby: the control item with no party reaches the cart's "There is no
  Pokemon" line, which a headless Ruby / Emerald has no ROM text for; the test counts that error
  as the cart's path (it passes on all three carts). `tms_test` on Ruby / Sapphire the same way:
  the game words the TM's lines in the cart's font (`RS native font manifest missing` headless), so
  the test checks what was decided (the move taught, the TM used up, Magikarp's refusal through
  `canLearnTmItem`) when only the wording fails.

## Newer items, rules and hints (2026-12-14, branch `modern-items`)

What pokeemerald-expansion has that WoobleDex lacked, minus the Apricorn Balls (owner's call).

### Balls, training items and Charms (`data/training.lua`, `src/training/`, `src/balls.lua`, `src/charms.lua`)

- `data/training.lua` is hand-written. Item numbers are the same on Gold to Crystal and FireRed to
  Emerald and are saved (a Ball's is on every Pokemon caught in it): 1600-1619 Balls, 1620-1659
  training, 1660-1669 Charms, append-only. Icons: `tools/build_training.py` ->
  `assets/items/training.png` (CELLS append-only) and `assets/items/balls.png` (the Balls' battle
  pictures, one column each).
- `src/training/core.lua` is engine-free: Mints, Bottle Caps, the Ability Capsule and feathers. Nothing
  the Pokemon was born with is written (nature, IVs, DVs, personality: shininess, gender, Hidden Power
  and breeding follow them). What an item did is a mark on `mon.extra.national_dex_gen3`: `mint`
  (0-24), `trained` (stat -> true) and on Red to Crystal `abilitySlot`. The stat sums read the marks:
  Gen 3 wraps `Pokemon.calcStats` (31 for a trained IV, the Mint's nature in the personality's place);
  Red `Stats.calc` / Gold `Mon.stats` get a DV table and no Pokemon, so `core.markedFor(dvs)` finds
  whose it is (`src/gen12/mech/traits.lua`). Gen 1/2's one SPECIAL DV trains as one stat. Feathers add
  EVs (stat exp. on Red to Crystal) through each game's own rules.
- `src/balls.lua`: `Balls.rate(id, facts)` is shared (Scarlet / Violet's numbers). Gen 3 goes through
  `Catching.ballMultiplier` and teaches `BallOpen.ballIdForItem` / `Ui.ballQuad` the new pictures (the
  burst borrows a cart Ball's, `burst` in the data). A save without the mod shows a Poke Ball.
- `src/charms.lua`: given at the next outdoor step once the Pokedex counts enough (150 / 300 / 500 /
  1025), never sold, nothing saved but the item. The Pokedex is only recounted after something may
  have changed it.
- `src/wild_items.lua` + `data/wild_items.lua` (`tools/build_wild_items.py`, from pokeemerald-expansion,
  credited): only this mod's species and forms get wild items (Gen 3 meta `itemCommon`/`itemRare`,
  Gold the record's two items). Red to Yellow have none.
- Pickup: 1 in 100 for a Lv. 50+ Pokemon that found nothing else gets a Bottle Cap (Gen 3, a
  `Prize.pickup` wrap).
- Machine fronts: `tools/build_vending_fronts.py` draws each window's picture (EVO a Fire Stone, HELD
  Leftovers, GEAR a Poke Ball; TM keeps its disc); `build_training.py` calls it after recolouring HELD.
- TRAINER EXPRESS (`data/vending.lua` id `gear`, `assets/shop/GEARvendor2.png`): Lilycove 2F (7, 2),
  Celadon 2F (8, 5) on Gen 3; Celadon Mart 2F (8, 2) on Red to Yellow, Goldenrod 5F (5, 1) on Gold to
  Crystal (`src/gen12/vending.lua` PLACES).
- Tests: `tests/training_test.lua [game]`, `tests/gen12_training_test.lua`; drivers
  `tests/drivers/training_probe.lua`, `gen12_training_probe.lua`.

### Modern Rules everywhere (`src/modern_rules.lua`, `src/gen12/modern_rules.lua`)

One key, `modern_rules`. Default on for Red / Blue / Yellow (`byGeneration` in
`src/gen12/options.lua`), off on Gold to Emerald. Never in a link battle.

- Gen 3: process-wide wraps installed once (hub `Rules.__ndxModern`), before Move Split, whose
  `Damage.calc` / `Hit.run` wraps stay outermost. Critical stages 1/24, 1/8, 1/2, always, x1.5; burn
  1/16; paralysis Speed x0.5 and no Electric; sleep 1-3; confusion 1/3; powders and Effect Spore vs
  Grass; Toxic from a Poison type; Ghosts never trapped (the keeper hidden while the engine asks);
  ability weather 5 turns (8 with the rock); sandstorm Rock Sp. Def x1.5; binding 1/8; Explosion keeps
  Defense; spread moves 75%.
- Red: the hidden ruleset plus a `battle.damage` crit wrap (as before). Gold: a `battle.crit` wrap,
  burn 1/16, binding 1/8. Both: `ModernRules.mechanics` on the mechanics layer's hooks for the shared
  rules (paralysis, powders, Ghosts, Toxic, sleep, confusion, Explosion).
- Tests: `tests/modern_rules_test.lua [game]`, `tests/gen12_modern_rules_test.lua`; drivers `tests/drivers/rules_probe.lua`, `gen12_rules_probe.lua` (Modern Rules and Move
  Updates as the options set them: Tackle's row and a burn over one real turn; run them both ways).

### Move Updates (`src/move_updates.lua`, `data/move_updates.lua`)

Option `move_updates`, off by default, every game. `tools/build_move_updates.py` writes today's power,
accuracy and PP for the original moves. The game's own rows are written in place while on and put back
when off; the originals live on `Fingerprint.__ndxMoveUpdates` (weak by row) so a second mod load
knows them. Left alone: rows with no fixed number (power 0/1, accuracy 0) and Red's binding moves.
Link battles and link fingerprints see the game's numbers (`suspended(fn)`). PP fits the new limit at
the next heal. Test: `tests/move_updates_test.lua [game]`.

### Type Hints (`src/effect_hint.lua`, `src/gen12/effect_hint.lua`)

Option `type_hints`, on by default, every game. A filled chip at the head of the foe's Stat Hints row
(`state.hint` in `src/stat_hints.lua`, the 7th `drawChip` argument `solid`; Gen 1/2's `drawChip(text,
up, x, y, solid)`), so it goes wherever Stat Hints go (WoobleView's uiMap, Facets' boxes, smooth and
pixel looks, doubles), and is drawn with Stat Hints off. The foe's spot was chosen because WoobleView's
Battle Text Box moves the move menu into its own bar and Ruby / Sapphire's PP box has no room.

- Gen 3 numbers: the wrapped `Damage.calc` with `noRandom`, `noCrit`, `forceCrit = false`, a steady
  rng and the adapter's `roll` shadowed for the one call (no battle dice: link safe). Cached per foe
  and slot, asked again on a change of move, types, turn or `state.forget()` (options changed).
  Nothing for 1x, status moves, Struggle, Future Sight / Doom Desire, Beat Up; fixed damage only ever
  says NO EFFECT. Abilities (Levitate) and held items are not given away.
- Gen 1/2 numbers: the mechanics layer as the damage sum asks it (core "moveType", "dropTypes",
  `spec.type`, `spec.typed` mult: Freeze-Dry, Flying Press). Red `phase == "moveSelect"`, Gold
  `phase == "moves"`, `screen.moveIndex`.
- OmniUI: the chip heads the foe's card row; each move card gets a tag ("2x", doubles "2x / 0.5x",
  upper foe first) through `registerBattleWidget` with `lastLayout.moveRects` (`Omni.drawTags`; widget
  ids `woobledex_type_hints`, `woobledex12_type_hints`).
- Found on the way, fixed: Freeze-Dry was not x4 on Water on Red to Crystal (`power.lua`); Red's
  `RedA:setTypes` stored a single new type twice, doubling its matchups.
- Tests: `tests/type_hints_test.lua [game]`, `tests/gen12_type_hints_test.lua`; drivers
  `tests/drivers/type_hints_probe.lua` (singles: the four answers through the real menu; doubles:
  both foes, moves and target prompt), `gen12_type_hints_probe.lua`.
## More forms and the looks a Pokémon is born with (2026-12-20, branch `more-forms`)

The owner's calls: the caps and Cosplay Pikachu come from items of ours; the event looks (Spiky-eared
Pichu, Original Color Magearna, Dada Zarude, Roaming Gimmighoul) are rare wild variants; Vivillon is
random per Pokémon; every wild or hatched Pokémon of several looks gets one "as it appears"; Deoxys
steps through its Formes with a Meteorite (ORAS's way) on every game.

**Slots.** 110 forms in `tools/form_list.py` `MORE_FORMS`, appended to `LATE_FORMS` at 1415-1524
(append-only; `LATE_SLOT_CAP` 1600; 414 forms). Only `XERNEAS_ACTIVE` and Minior's six other Cores
are battle-only (`BATTLE_ONLY` is computed before `MORE_FORMS` is added). Ids follow WoobleSpritePack's
`dbk_data.lua` where it names one; ours (`XERNEAS_ACTIVE`, `PICHU_SPIKY_EARED`, `VIVILLON_<pattern>`,
the Alcremie sweet ids from `alcremie_id(cream, sweet)`) are mapped in WoobleSpritePack 1.13.0's
`STEM_OVERRIDES` / `DEX_FRONT_DIRS` / `DEX_FRONT_RECOLOURS` (a form the pack can't place falls back
to the base's picture). PokeAPI has varieties for most; the rest borrow the
base's data. `FORM_GENDER` / `SPECIES_GENDER` make the base Indeedee male-only (0) and
`INDEEDEE_FEMALE` female-only (254), in both builders.

**Evolutions** (`CONDITIONAL_EVOLUTIONS`): Milcery 63 rows (cream by time and `pick` bucket x the held
sweet, Rainbow Swirl at dusk, priority 2); Spewpa `pick = { i + 1, 20 }` per pattern; Toxel a new
`when.nature` (a list, the Pokémon's own nature: Gen 3 `personality % 25`, Gen 1/2 the DVs' number
% 25, never a Mint's; `src/conditional_evos.lua`); Tandemaus and Dunsparce `pick = { 99, 100 }` (the
LAST bucket, so a personality of 0 is the usual one). Dunsparce's is a `CONDITIONAL_CROSSGEN` bridge
into a form (`targetForm`): `Species.crossGeneration` now hands `formById` to `evolutionStep` (it was
dropped before on Gen 3); `build_gen12.py` `FORM_DEX` gives REAL_KNOWS its dex.

**The looks** (`data/form_looks.lua`, hand-written; `src/forms/core.lua` `Forms.new(data, host, looks)`):
`F.lookKey(mon)` (by `gender` at `ratio`, `nature`, or `pick` = `Forms.bucket(personality, n)`, the
evolutions' bucket), `F.look(mon)` (only from the base: a look is never taken away; a look by gender
both ways; `battle` looks never outside one), `F.lookAll`; `F.keep` (the PC sweep) looks too. Host
additions: `personality`, `nature`, `female(mon, ratio)`, `looked(mon, key)` (the Pokédex, only for
the player's own: `state.ownLook` / `G.ownLook`). Gen 3 (`src/forms/gen3.lua`): the party in
`G.tickParty`, boxes in `G.sweepBoxes` (save.writing, save.loaded, install), `egg.hatched`
(`ev.mon` before the hatching scene), wild foes in a `State.new` wrap when `opts.wild` (hub
`State.__ndxLooks`; the battle's `foeMon` IS the Pokémon a catch stores, so the look sticks; never a
trainer's, never a link). Gen 1/2 (`src/forms/gen12.lua`): personality = the DVs' number x 65536,
female = Gold's rule; Gold wraps `Battle.new` (`opts.wild`), Red wraps `BattleState.newWild` and
rebuilds `made.enemy` with `BattleState.makeBattler` (Red's link battle makes its stand-in through
newWild too and replaces it). Minior's Core: `miniorCore(b.mon)` in `src/abilities_more.lua`, the
DVs in `src/gen12/mech/abilities_more.lua` (both keep to the MINIOR look's buckets).

**Rules and items** (`data/form_changes.lua`): `change.enter` (taken as it comes into a battle:
`F.enterRule`; Xerneas), Minior's seven Core rules, Deoxys `cycle` on `space-meteorite` (986 / Gold
956: every Gen 3 cart has a story key item `METEORITE`, so ours is `SPACE_METEORITE`, shown as
METEORITE), Pikachu's costumes on `costume-trunk` (987 / 957; `learn` the costume move, `fallback`
Thunder Shock) and caps on `cap-case` (988 / 958). All `choose` lists (plain), sold in the evo
machine's FORMS tab, 0 badges. Icons: cells 16-18 of `assets/items/forms.png` (pokesprite's
Meteorite; the Costume Trunk and the Cap Case are Wooble's, made with Sprite Fusion in the style
of the other Wooble icons, `costume-trunk.png` / `cap-case.png` in the icons folder; the trunk came
back 26 px and was taken to 24 by dropping the two rows and columns most like their neighbours,
since `fit_cell`'s nearest-neighbour scale cut its outline). Rebuilding the strip changed cells 3
and 12 (the icons folder's pictures differ from the ones the strip was built from): the shipped
cells were kept, and only cells 16-18 were pasted in.

**The FORMS page** leaves out Alcremie's 54 sweet toppings (`DexForms.topping`; Gen 1/2
`Forms.byBase`), or the Gen 3 grid's pictures fall to 8 px.

Tests: `tests/form_looks_test.lua [game]` (FireRed, Emerald, Ruby), `tests/gen12_form_looks_test.lua`
(red, yellow, gold, crystal); counts moved to 414 in forms_test, regional_test, editor_stock_test,
gen12_data_test, gen12_api_test, gen12_editor_test, gimmicks_data_test; Milcery's 63 rows in
lycanroc_test; gen3_fork fixtures re-recorded. Not run in game yet.

## Battle gimmicks (2026-12-16, branch `battle-gimmicks`)

Mega Evolution, Primal Reversion, Z-Moves, Ultra Burst and Terastallization on every game, from
Lucidious89's Deluxe Battle Kit v21.1 and its [DBK] Z-Power / [DBK] Terastallization plugins (the
owner's calls: every Mega, the player's side only, once a battle (who counts: "Who may use what" below), Primal Reversion automatic,
the DBK cut-in by default). Never in a link battle; on Gen 3 not in the Battle Frontier, Safari,
tutorial or other facility battles either.

### Data (`tools/build_gimmicks.py` -> `data/gimmicks.lua`; `tools/build_gimmick_fx.py`)

- Forms: 105 battle-only slots 1310-1414 (`tools/form_list.py`, append-only): 97 Megas (X / Y,
  ORAS, Legends: Z-A, Mega Dimension, from Essentials PBS and the Gen 9 Pack), Primal Groudon /
  Kyogre, Ultra Necrozma, Ogerpon's four Tera forms, Stellar Terapagos. Achievements still count
  forms <= 1217 only. Gen 1/2 copies of the forms, abilities and battle rows live in `data/gen12/`.
- Abilities 299-313 (`data/abilities.lua`, appended onto a copy): Aerilate, Parental Bond,
  Primordial Sea, Desolate Land, Delta Stream, Neuroforce, Embody Aspect, Teraform Zero, Piercing
  Drill, Dragonize, Mega Sol, Spicy Spray, Eelevate, Fire Mane, Aura Guard (below).
- Moves: 34 Z-Moves 783-816, Dragon Ascent 817, Tera Blast 818 (hand-added rows; Gen 1/2 rows
  hand-added to `data/gen12/moves.lua`). Rayquaza learns Dragon Ascent at 1 (Modern Moves); the
  Gen 3 Move Reminder offers it while Megas are on.
- Items 1700-1929, the same numbers on Gold (Red's have none): MEGA_RING 1700, Z_RING 1701, TERA_ORB
  1702, the orbs 1710 / 1711, Mega Stones 1720+, Z-Crystals 1850+, Tera Shards 1900+. Icons
  `assets/items/gimmicks.png`. Emerald's own Red / Blue Orbs are patched into the ITEMS pocket.
- `data/gimmicks.lua` also carries the Z power table, the 248 status moves' Z-Power effects (DBK
  `moves.txt`), signature Z-Moves, the Tera data (`shardsNeeded` 50, forced Tera Types, Tera forms,
  `aspect` per Ogerpon Tera form).
- Pictures and sounds: `assets/gimmicks/*.png` (pages <= 1024 px) + `data/gimmick_fx.lua` (cells,
  the 35 Z title cards, the 19 Tera patterns, the button art, the databox marks),
  `assets/gimmicks/sounds.ogg` in the EssAnims sound format. The Gen 9 Move Animation Project's
  Z-Moves, Dragon Ascent, Tera Blast and the Commons (MegaEvolution, Primal*, UltraBurst, ZPower,
  HeavyRain, HarshSun, StrongWinds) through `tools/build_ess_anims.py`.

### The rules (`src/gimmicks/core.lua`, engine-free)

`Core.new(data, host)`; host: `formId`, `baseId`, `heldId`, `knows`, `gender`, `moveNational`.
`:mega`, `:primal`, `:ultra`, `:zMove(mon, move, info)`, `:teraType(mon, ownTypes, seed, saved)`,
`:useShard`, `:teraForm`, `Core.stab`, `Core.ready` / `Core.use` / `Core.after` ("Who may use what"), `Core.KEY`,
`Core.KEY_BADGES` (Mega Ring 2, Z-Ring 4, Tera Orb 6), `Core.OPTION`. A Tera Type is the saved
`mon.extra.national_dex_gen3.teraType`, else one of the Pokemon's own types picked by its
personality / DVs (nothing written until a shard changes it). Tests `tests/gimmicks_core_test.lua`,
`tests/gimmicks_data_test.lua`.

### Who may use what (2026-12-31, the owner's rule; FireRed to Emerald and the DS games)

- Each kind (`mega`, `z`, `ultra`, `tera`, `dynamax`) once a battle, one a turn a Pokemon. The player's count
  goes by place on the field AND by Pokemon (`ctx.place`, `ctx.user` -> `uses.places`, `uses.users`): a switch
  refills neither. Places: Gen 3 the battler id, HGSS the slot, B/W the lane (one in a rotation battle). A
  foe's side has one of each (no `place`), and so has Red to Crystal, which keeps its first rule (a changed
  Pokemon may still use a Z-Move).
- `Core.after(changed, kind)`: nothing after `mega` or `tera`; after `ultra` only `z`; after `primal`, which
  nobody chooses, `z` and `dynamax`.
- Dynamax is Galar Rising's (`exports.dynamaxButton` api 2: `can(st, b)`, `picked(b)`, `pick(st, b, on)`,
  `active(b)`, `host(fn)`). It keeps the pick and the count; we read `picked`, call `pick(.., false)` when the
  button moves on, offer nothing while `active`, and make the sound. While `host`'s fn says our button is up
  theirs is neither drawn nor pressed. Gen 3: `U.dynamaxApi` -> `G.setDynamax`; DS: `Gimmicks.dynamax`, asked as
  a battle begins. It asks us `exports.gimmicks.changed(battle, battler)` (version 3).

### Gen 3 (`src/gimmicks/gen3.lua`, `gen3_ui.lua`, `scene.lua`, `scenes.lua`, `timeline.lua`)

- Seams (Max Raids' Dynamax showed them): `Commands.playerAction`, `Engine.planTurnFromActions` /
  `planTurnActions` (the change is an action before the turn's first move, the turn re-sorted by the
  new Speed), `Engine.resolveMove`, `Abilities.switchIn` (Primal Reversion), `Engine.forEachTarget`
  (a Z-Move's lines, scene and status effect before "used"), `Hit.run` / `Damage.calc` (a quarter
  through Protect, Tera STAB, the 60 power floor, Stellar).
- The form goes through `src/forms/battle_gen3.lua` with scope `battle`: never on the Pokemon, never
  saved. After a Mega / Ultra Burst / a Tera form the new ability enters (`entryAbility`, Mega
  Charizard Y's Drought); a Mega switched back in keeps its own.
- One change a Pokemon a battle: kept by party Pokemon on the battle (`st.__ndxChanged`, `changedOf`),
  never only on the battler (a new one is made at each switch-in); a Z-Move may still follow one
  (Ultra Necrozma). The default Tera Type comes from the species' types, as the Summary shows it,
  never from types Protean / Conversion changed in battle.
- Tera STAB: the game's own 1.5 (`info.stab`) divided out after the call, then `Core.stab`; the
  battler's types are never touched, so every wrap inside sees them. Stellar Tera Blast is Normal,
  called with Foresight and its resistances divided out (never ???: the game sets a ??? move's damage
  to 0). After a Z-Move the battle's last-move fields (`lastMove`, `expLastPrinted`,
  `expLastTakenMove`...) name the base move, so Sketch never keeps a Z-Move.
- The key items are looked for by their number in the running game (`G.liveIndex`, the charms'
  `opts.itemIndex`): another mod's item of the same id, if it kept the slot.
- The button (`gen3_ui.lua`): DBK's art over the move menu; Z-Power shows the Z-Moves in the menu.
  R (or a tap on the card) ACTIVATES what it shows: picks it, or puts it back (`U.toggle`). L (or a
  tap on the CYCLE chip) moves it on to the next change the Pokemon can make, round to the first,
  unpicked (`U.cycle`; the shown one is `focus[b.id]`, cleared with each new battle state); CYCLE
  shows for two or more (`U.offers`). L is ignored while it presses A too (FireRed / LeafGreen's L=A
  mode, `input.aliases.l == "a"`: tap only, no L cap). FireRed / LeafGreen's Help System leaves R
  alone while the button shows, and L while it cycles. Kanto Gear's `src/gear.lua` calls `U.shown` /
  `U.toggle` (activate only). With the battle's bar hidden by another mod (any Kanto Gear's GEAR view,
  which a Gear without the battleUi API does without telling us) the button stands on the game
  screen's bottom edge instead of over a bar that isn't there: `U.watchBar` wraps
  `Ui.bottomUIVisible` once (hub `Ui.__ndxBarSeen`) and keeps the answer the battle's own draw asked
  for each frame, so `U.buttonY` asks nothing more.
- The keys' caps (`src/gimmicks/keycaps.lua`, shared with the cut-in's SKIP and Red to Crystal's
  scenes): what is bound to R / L / A NOW, on the device last pressed with (the engine's
  `Input.keypressed` / `gamepadpressed` / `joystickpressed` / `overlayPressed` wrapped once a run, hub
  `Input.__ndxKeyDev`; before any press: touch on a phone, a pad if one is plugged in, else keys).
  Bindings come from the game's Input (`setInput`, from the battle's `handleInput`): a player's own
  binding first, then the engine's defaults (E / right Ctrl, Q / left Ctrl, Z / Enter / Space).
  Keyboard: a key cap; controller: a pill; touch: the engine's `assets/touch/*.png`. Drivers set the
  device with `K.setDevice`. Drawn with LOVE at window resolution, nothing made per frame (labels and
  fonts memoised).
- The card: the art cut at column `FACE` (14: past its rounded corner, where the icon starts), the
  band column (56: border, rim and face, no word) stretched under the R cap, the rest moved right;
  the CYCLE chip past its right edge, its corners round the L cap's own. Hit rects are written while
  drawing (`hudAt` / `omniAt`, window units). OmniUI: the card stands on its deck's top edge (the art's
  foot is open), as big as the game's own UI draws it (WoobleView's uiMap `sy`, else window height /
  160), never under the art's own 46. Z-Moves on its move cards.
- Galar Rising with `dynamaxButton` api 2 or later: Dynamax is one more kind ("Who may use what"). With api 1
  its DYNAMAX button is drawn as one of ours (`U.card`): its `exports.dynamaxButton`
  (api 1: shown, picked, toggle, host) found with `mod.find("max_raids")`; `host(fn)` makes its own
  stand down (`U.cardHosted` in its dmax_ui.lua) while ours draws. Mega Evolution's unlit art, darker
  until picked, the icon painted over with the band and `assets/ui/icon_dynamax.png` drawn there. R /
  START stay Galar Rising's; a tap on our card calls its `toggle`. Nothing of ours is offered where
  its Dynamax is allowed (`G.allowed`), so the two never compete.
- The cut-in's SKIP button: the plugin's ACTION key is painted over with the button's own column
  (`P.SKIP_KEY`, `src/gimmicks/scene.lua`) and the cap for A drawn there (`host.keys`).
- What of a scene goes by the window, not the 512 x 384 stage: the backdrop, the fades, the burst
  (`spec.fill`, scaled to cover, unstretched) and SKIP (the window's bottom left corner). Test
  `tests/gimmicks_scene_test.lua` (a stand-in `love.graphics`).
- The Terastal pattern and glints are `src/gimmicks/pattern.lua` (shader, `PATTERN`, `GLINT`), one
  instance for the field (`U._pat`) and one for the scene (`spec.pattern` on the new look's middle
  picture, Red to Crystal too).
- The look (option `gimmick_look`): `cutin` = the DBK scenes, written out close to line for line on
  a PictureEx-like timeline and drawn from `render.hud` at window resolution through `hook_slot`;
  `inplace` = the animation pack's Commons. The Terastal pattern is a second pass of the battler's
  picture (`U.catch` in `Ui.draw`), with glints of its own in the same shader (`GLINT`: a square
  `CELL` pixels wide has a star with chance `CHANCE`, lit `LIT` of each `PERIOD` seconds; each pixel
  looks at its own square and the eight round it, so an arm is never cut at a square's edge). The
  HP box gets DBK's databox mark (`Healthbox.__ndxBoxMark` in `src/type_badges.lua`): with
  WoobleView placing the UI (`uiMap`, `isActive`) `U.boxMark` only queues it (`U._marks`, at most
  `MARKS_MAX`, preallocated) and `state.markHud` (a `hook_slot` on `render.hud`, held while marks are
  queued) draws it at window resolution through the map (band, scissor); otherwise in game pixels.
- The scenes' trainer: only the FOE's trainer slides in (`trainer = ctx.opposes and not ctx.wild` in
  mega / zmove / tera; `sc.trainer` likewise in scene.lua): the player's is a back picture, cut at
  its waist. A foe trainer's Mega raises only the ring at first (no stone over the Pokemon); the
  `mega_icon` over it at the end stays.
- Outside battle: the key items come with the badges (`src/charms.lua`'s hand-over), Tera Shards are
  item effects (50 of a type), the Tera Type shows on the Summary and the PC beside the G-MAX mark.
- Tests `tests/gimmicks_test.lua [game]`; driver `tests/drivers/gimmicks_probe.lua`.

### Red to Crystal (`src/gen12/gimmicks/`)

`main.lua` (items, badges, shards, the Tera Type), `battle.lua` (Mega, Ultra, Z, Tera as the player's
move is chosen on `battle.turn_started`; Primal Reversion as the player's Groudon / Kyogre come in; the forms
through `src/forms/battle_red.lua` / `battle_gold.lua`), `mech.lua` (a mechanics family: `Z_MOVE`,
`TERA_BLAST`, Tera STAB by `damageMult`), `ui.lua` (START, or R on a keyboard, in the move list; a
box over the TYPE box), `look.lua` (the same cut-ins: Red a `ui` row in the turn's rows, Gold an event
read through a `BattleState:advanceQueue` wrap; in place: `src/forms/fx_gb.lua`). After a change,
`core.reenter` (src/gen12/mech/abilities.lua) runs the new form's ability as if it had just come in.
On Red the battler's record stays the base's, so `speciesList` reads `b.__ndxFormId` first, and the
Z-Move is asked of a view with the form's id (`zMonOf`). A key item counts in the Bag or the PC. After
a Z-Move, Red's `lastMove` and Gold's `volatile.lastMove` / `usedMoves` name the base move. Tests
`tests/gen12_gimmicks_test.lua`; driver `tests/drivers/gen12_gimmicks_probe.lua`.

### The new abilities

| Ability | Gen 3 (`src/abilities_more.lua`) | Red to Crystal (`src/gen12/mech/abilities_more.lua`) |
|---|---|---|
| Aerilate, Dragonize | the -ate table (`ATE`) | `ATE` |
| Parental Bond | the move copied with `hits = 2`, the second at a quarter (`u.__ndxAbBond`) | a second hit for a quarter of the first's damage, after the move; never multi-hit / fixed-damage / charging moves (`NO_BOND`, `MULTI` from the api move data) |
| Primordial Sea, Desolate Land, Delta Stream | `More.startStrong` / `strongCheck`: `st.__ndxAbStrong`, weather that lasts while a holder is out, weather moves and other abilities fail, Fire / Water moves fizzle | `A:field().strong`, the same; `core.strongWeather` / `strongStays` for the weather moves and abilities |
| Neuroforce, Fire Mane, Aura Guard | `More.damage` (x1.25 super effective, x1.5 Fire, x0.5 contact taken) | `damageMult` |
| Piercing Drill | contact moves through Protect (`Ctx.isProtected`), a quarter | `bypassProtect` + `damageMult` (`vol.pierced`) |
| Mega Sol | `Rules.weather.effective` answers SUN for its moves | `damageMult` as in sun, `skipCharge` for Solar Beam / Blade |
| Spicy Spray | burns the attacker | the same, in `afterMove` |
| Eelevate | Levitate's grounding and Ground immunity, Beast Boost on a KO | `ungrounded` / `immune` / the KO branch |
| Embody Aspect | +1 by `data/gimmicks.lua` `tera.aspect` (`More.aspect` from gen3.lua) | the same table, `formIdOf` |
| Teraform Zero | weather and terrain cleared, once | the same |

Tests: `tests/abilities_more_test.lua [game]`, `tests/gen12_mech_test.lua`.

### The Marts (`src/gimmick_marts.lua`, `data/gimmick_marts.lua`, 2026-12-21)

Owner: the stones, crystals and shards also in the Marts, themed by the town and its Gym, the
League's Mart taking what fits no town; a town's items appear once its Gym is beaten. POWER
EXPRESS keeps selling everything.

- **Data** (hand-written): `regions.<kanto|johto|hoenn>.stores` = `{ key, badge, items }`. `badge`
  is the Gym badge's number in that region's own order (Kanto Boulder 1 .. Earth 8, Johto Zephyr 1
  .. Rising 8 with Mineral 5 = Olivine and Storm 6 = Cianwood, Hoenn Stone 1 .. Rain 8); none =
  only the item's own gate. `extra` (Four Island) does not take its items off the League.
  `platforms[game]` = platform + regions; Gold, Silver and Crystal sell Johto's and Kanto's, and
  their League is Johto's complement (so Psychic is at the Indigo Plateau and at Saffron).
- **The gate**: a store's badge, then each item's POWER EXPRESS badge count (`M.fromMachine` reads
  the `power` machine's tabs and `badges` from data/vending.lua, so the two never disagree).
- **Finding a store**: Gen 3 by its exact original stock (`where.gen3`; Rustboro and Petalburg
  have two lists each), Red by the clerk's map label (+ `has` for Celadon 5F's two clerks), Gold by
  the start of its stock (long enough to be one list: Blackthorn and Saffron need six items).
- **The shelf is decided at every opening**, so a badge won shows at the next visit. Gen 3 wraps
  `Marts.itemsFor` and restocks the list IN PLACE (shop_menu finds a store by the table): every
  gimmick id off, today's back on, the store's own and other mods' items kept. Red wraps
  `ShopMenu.new` and Gold `MartMenu.inventory`, both handed a copy. One wrap a process on a hub
  (`__ndxGimmickMarts` on each module), which asks the last install's state.
- Wired at the end of `installItemsAndForms` (Gen 3) and after the vending machines in
  src/gen12/main.lua (only when the battle gimmicks registered: `mod.exports._gimmicks12`).
- Test `tests/gimmick_marts_test.lua`: the data whole (every machine item has a store in every
  game; no item in two town stores of a region), every store found once in all 11 carts, the
  gates, the three wraps on stand-ins, and the real mod on Red and Gold. `tests/vending_test.lua
  [game]` opens the Electric town's Mart on a real Gen 3 cart with the game's badge flags.

### For other mods: `exports.gimmicks` (`src/gimmicks/api.lua`)

On every game, version 2 (2: the trainer calls). Every call is guarded (a bad argument or a game
not up returns the default) and returns copies.

| Call | Returns |
|---|---|
| `teraType(mon)` / `setTeraType(mon, type)` | its Tera Type; `true`, or `false` + `"type"` / `"forced"` / `"egg"` (`nil` resets to its own) |
| `megaFormOf(mon)` / `primalFormOf(mon)` / `ultraFormOf(mon)` | the form id it would take with what it holds and knows, or `nil` |
| `zMoveFor(mon, move)` | `{ id, name, type, category, power, crystal, signature, moveId }` or `{ status = true, ... }` |
| `items()` | the items (stones and orbs with `base` / `form`) |
| `keyItems` / `keyBadges` (tables) | `{ mega = "MEGA_RING", z = "Z_RING", tera = "TERA_ORB" }` and the badges that bring each |
| `foeAllowed(kind)` | whether trainers may use `"mega"` / `"z"` / `"tera"` now: its option on and the player owns its key item |
| `setTrainerPlanner(fn)` | one planner (`nil` removes it); `true`, or `false` for a non-function |
| `megaStonesFor(id)` / `zCrystalFor(type)` | `{ { stone, form, move, gender } }`; the type's own crystal id or `nil` |

**The foe's side (2026-12-17, branch `boss-power-ups`; owner: bosses answer the player's power-ups,
WoobleSpawns plans them).** WoobleDex asks the planner once a trainer battle (not wild, not link /
Frontier / special), as the battle plans its first turn: `fn(battle)` with `{ trainerId,
trainerIdB, className, name, double }` (Gen 3) or `{ trainerClass, trainerId, className, name,
double = false }` (Red: `oppClass` / `partyIndex`; Gold: the hook's class / member id), and gets `{
slot = party index, kind, teraType }` or nil. The plan is kept on the battle (Gen 3
`st.__ndxFoePower`, Gen 1/2 `__ndxGim.foePlan`) and dropped unless `foeAllowed(kind)`.
`foeAllowed` reads the Bag itself (Gen 3 `hasKey(id, true)`): WoobleSpawns asks while the team is
made, before `Battle.start` resets the move menu's per-battle key cache, so a key item got since the
last battle counts.
- `G.can` / `can()` let a foe through only for the plan's kind on the plan's party Pokemon; the
  rules' ctx is then `{ side = 1, player = false, trainers = true }` (one a side, one change a
  Pokemon). Its Tera Type is the plan's, kept with the plan (never on the Pokemon), except where the
  species' own never changes (`Core:teraFixed`: Ogerpon, Terapagos).
- When: Mega / Tera on the first turn that Pokemon is out and attacks (a gimmick row like the
  player's, inserted after it); a Z-Move on the first turn its chosen move (the slot's own, not an
  Encore / lock: Gen 3 `row.move == G.ownMove`, Gen 1/2 `Bt.lockedIn`, Red `lockedAction`, Gold
  the volatile's charge / rampage / Rollout / Bide / Encore / recharge) has a damaging Z-Move the
  target isn't immune to (Gen 3 `Types.effectiveness`, the row's target id resolved through
  `State.battler` in doubles, singles the player; Gen 1/2 `A:effectiveness`). Gen 3: the `planTurnFromActions` / `planTurnActions` wraps
  (`foeTurn(st, actions, id)`, ids 1 and 3); Gen 1/2: `battle.turn_started`'s `enemyAction` after
  the player's change. Gen 1/2's waiting Z-Moves are per Pokemon (`g.zs[mon]`: both sides the same
  turn).
- Words: `trainerOf` / `trainerName` (Gen 3 "LEADER ROXANNE", Red / Gold the trainer's name); the
  cut-in's `opposes` brings the foe trainer's front picture, `wild` only in a wild battle (Gen 3
  `G.sceneSpec`: `st.wild`; Gen 1/2 `L.specFor`: `A:sideName` / `A:isWild`, the picture Red
  `trainerPic`, Gold `enemyTrainerImage`, `L.trainerImage`).
- The once-a-turn key is per side (Gen 3 `side * 100 + partyIndex`: both first Pokemon may change
  the same turn).
- With an older Galar Rising (`dynamaxButton` api 1), where it allows Dynamax (band in the Bag) `G.allowed`
  is false for both sides: Dynamax comes first.
- Tests: the foe sections of `gimmicks_test [game]` and `gen12_gimmicks_test [game]`.

## Mod API 3 on Red to Emerald

`src/api3.lua` wraps the engine's own API 3 object (`Api3.new(mod, require)`, called once in main.lua).
The portable services are the default. Four short lists name what goes to the engine's own buses and
registries instead, because the portable layer hands out copies or refuses fields we need:

- `LIVE`: events and hooks whose Pokemon, battlers or moves we change or match by identity.
- `EVERY_FRAME`: `input.step`, `render.hud` and the like, where a copied payload would be garbage
  every frame.
- `RECORDS`: registries with fields the portable schema has no word for (`gen3Species`, `forms`, a
  move's target, `holdEffect`, an item effect's `action`, a sprite's `anchorX`, ruleset switches).
  A registry the portable layer marks `available == false` (Gold's cries) goes there too.
- `WORLD`: `spawnNpc`. The portable one waits until the player stands still, so a machine would pop
  into view after the door's fade, or never arrive when asked from `input.step` on Gold.

Everything else is portable: a new event, hook or registry starts there, and goes on a list only with
a reason. A portable write the game can't take returns `nil, reason` without a word, so every refusal
is logged: `[national_dex_gen3] <registry> <verb> ...`. None is expected on any game. The engine's own
registries are reached through `loader:_contentApi`, private engine code: if an update renames it the
mod stops with an error that says so. The `RECORDS` fields are gaps an engine PR could close.

Test: `tests/api3_test.lua` (each list against the engine's real names; a payload on `LIVE` is live).
Count refusals over a whole suite run too.

## HeartGold and SoulSilver (beta)

Branch `gen4-beta`. One mod for every game: the engine runs only API 3 mods on the DS games, so the
manifest is API 3 and the whole mod runs on it (previous section). A beta: it may break along the way,
Red to Emerald may not. Needs engine 0.4.31 for all of it (`Species.FIRST` in the entry asks for 0.4.27, the first
that takes new species).

- `src/gen4/main.lua`: the entry, on API 3. Nothing else of the mod runs on a DS game.
- `src/gen4/species.lua`: #494-1034 and 253 forms through `mod.content.pokemon:register` (our PR #3248).
  `index` is this mod's slot on every game and is what a save holds, so it never changes. `base` is the
  stand-in (`proxy` in data/gen12/species), or the cartridge's own species for a form of one: it gives the
  picture and follower, and a form its icon (looks.lua). Battle-only forms are left out, and so are the forms the cartridge has
  itself (`OWN_FORMS`: Rotom, Deoxys, Shellos...). Evolutions go in by a `patch` once every species is
  there (evolutions.lua). An ability this game lacks becomes the
  closest one (data/species, the Gen 3 mapping; its 77 is Air Lock, here 76). Effort values have no field
  in the registry: they are written in the bytes the record starts from (`cart.edits`). `Species.records`
  feeds src/api.lua (`KEEP` in src/gen4/main.lua). Everything in the entry runs at load, so a mod loading
  after this one sees them.
  A learnset entry has nine bits for the move, so a move from 512 up is written as move 0 with its number in the next word.
- `src/gen4/fairy.lua`: the type (number 18), its plate (`assets/types/fairy.png`, 32 x 16), today's matchups and
  the cartridge's own Pokemon and moves that became Fairy. Installed first: a record can only name a type
  that is there.
- `src/gen4/items.lua`: the evolution items the cartridge lacks, at data/items.lua's numbers. `base` SUN_STONE
  for one used on a Pokemon, PROTECTOR (does nothing) for one that is held. Names at most 72 dots wide.
  Sold through a wrap of `Mart.stock` at counters 5 and 22 (Goldenrod, Celadon), by the badges in
  data/vending.lua. Pictures through a wrap of `Inventory.icon`.
- Held items: `items.lua` also registers the 64 of data/held_items.lua the cartridge lacks (and those of kind `form`,
  which are forms.lua's), sold at the vitamin counters 6 and 23
  by HELD EXPRESS's badges. `src/gen4/held.lua` is what they do: wraps of the engine's own questions
  (`HeldItems.power / defense / soothes / after / look`, `Types.multiplier`, `Field.*`, `Carry.divert`...), hub
  `HeldItems.__ndxHeld`, written for this engine instead of adapting src/held/effects.lua: every line has to go
  through the attack's own `say` to be shown in order. What is only known once a move is over is added to
  the lines after `Rules.attack`; a Pokemon that has to leave goes through `b.ndxThrown` / `b.ndxLeaves` and a
  wrap of `Battle._force`. An Eject Pack also answers Intimidate and a sticky web as somebody comes out, before the
  next command (a wrap of `Battle._settle`; `b.ndxWere` holds the stages from before). Booster Energy: the DS engines take no new ability, so
  `src/gen4/paradox.lua` (both DS games) goes by the species (National number -> Protosynthesis / Quark Drive);
  the boosted stat is `mon.volatile.ndxBooster`, and neither sun nor Electric Terrain does anything alone. Test `tests/gen4_held_test.lua [heartgold|soulsilver]` (each kind, and every
  item in single and double battles), window `tests/drivers/gen4_held_probe.lua`.
- Abilities: `src/gen4/ability_rules.lua` is the rules both DS games share, with no engine in it (`R.key`, `R.name`,
  tables such as `GUARD`, `ENTRY`), `src/gen4/abilities.lua` plays them on HeartGold (hub wraps of the attack's questions,
  `Entry.steps`, `Residual`...), `src/gen5/abilities.lua` on Black. An ability has its PokeAPI number (124-314), a
  battle keeps it on its own Pokemon, and a record holds only the slot. Names and words are lines of the text banks
  720 / 722 (182 / 183 on Black, 148 px wide there). `Data.mon` (`Data.personal`'s `abilities` on Black) says
  what a species of ours has. `R.native` is what the cartridge's engine does by itself. `R.settles(move, mine, theirs)` says whether Skill Swap,
  Role Play, Gastro Acid and the like may touch two abilities. Not there yet: the ones that need a form in battle
  (Stance Change, Disguise, Schooling...), Illusion, Commander and Ball Fetch.
  Test `tests/gen4_abilities_test.lua [heartgold|soulsilver]`, window `tests/drivers/gen4_abilities_probe.lua`.
- `src/gen4/dynamax.lua`: src/dynamax.lua's rules, items (955-958) and words. This engine's records have no
  mod bag, so the marks are in `mod.save` under `dynamaxMarks`, by personality: a record and a battle's copy
  (`pid`) and a raid's (`personality`) share them. `exports.dynamax` is the same API as on Gen 3. The Summary's
  marks are a wrap of `summary/Page.upper` (hub `Page.__ndxDynamax`).
- `src/gen4/exp_candies.lua`: items 950-954 with the Rare Candy as `base`, so the party menu's own steps run
  (numbers, moves, evolution). Wraps of `Inventory.candy` (Exp. Points over as many levels as they are worth),
  `Roster.newMoves` (every level's moves, asked once after a candy) and `Treat.run` (the "gained" line).
  Test `tests/gen4_dynamax_test.lua [heartgold|soulsilver]`, window `tests/drivers/gen4_dynamax_probe.lua`.
- `src/gen4/tms.lua`: the rows of data/tms.lua whose move no TM or HM of the cartridge teaches, at their item
  numbers of the other games (1100 up). Their TM numbers go on from the cartridge's own TM92, in the order of the
  list (append-only), so Fire Fang is TM93 here and TM51 on Gen 3: find one
  by its item number, never by its id. The registry takes
  no machine as a base, so `around` swaps the base for a TM of a move of the same type while the item is added;
  its pocket, use and disc are then that one's (Fairy's disc is Normal's with a pink palette, `Tms.pink`). Who
  learns it is `out.learns(slot, item)`, from the list's `dex` and `forms`. Wraps of `Inventory.move`, `canTeach`,
  `space`, `icon` and `Bag.drawNumber`, hub `Inventory.__ndxTms`. Sold at the TM counters 7 and 20 by TM EXPRESS's
  badges. A text longer than the Bag's three lines gives way to data/gen12/moves.lua's. An Egg
  takes its father's moves by these TMs too: the engine goes through its own list, so ours are appended to it only while
  `DayCare.give` makes the Egg (with `Forms.personal` answering their bits), then taken out. Test
  `tests/gen4_tms_test.lua [heartgold|soulsilver]`, window `tests/drivers/gen4_tms_probe.lua`.
- `src/gen4/forms.lua`: data/form_changes.lua by src/forms/core.lua, for HeartGold and Black. `Kept.items` registers the
  Bag items (971-988) that have a form to make here: the cartridge has the Gracidea, and the forms of Rotom, Deoxys and
  Shaymin (`OWN`), so none of theirs. `Kept.rules` keeps the rules a DS game can follow. Zacian's and Zamazenta's
  battle rule is a kept one here: Crowned for as long as they hold it. Zygarde Complete isn't one of its
  rules: `completes` / `turns` / `settle` in `Kept.new`, see "Black and White" below.
  `Kept.new` is the core's host. What a form remembers (`formDay`, the `fused` partner) is
  `mod.save`'s `forms`, by personality: a trade, a release or anything else that takes the fused Pokemon out of the
  save leaves the partner there, and `loaded` puts it back in the party or a Box. `Kept.watch` looks at the party every
  fourth step, on map.entered, battle.ended and save.loaded. An item with several forms steps through them; there is no
  list to choose from. `Kept.install` is HeartGold's side, hub `Forms.__ndxForms`: wraps of `Forms.held` (called wherever a held item
  changes), `Storage.move` (a Box ends Hoopa's and Furfrou's forms), `Storage.release` (the partner takes the
  place), `Holding.fixed` (Trick and Thief) and `Treat.run` (the party menu follows a Pokemon that moved up). Seasons go by
  the month, as Black's. Test `tests/gen4_forms_test.lua [heartgold|soulsilver]` (shared part `tests/_ds_forms.lua`),
  window `tests/drivers/gen4_forms_probe.lua`.
- `src/gen4/evolutions.lua`: src/conditional_evos.lua's `when` steps as rows of a method of ours, `NDX_STEP`,
  whose param is the step's place in a list. A species has room for seven rows: steps past those (Vivillon,
  Alcremie, Eevee's Sylveon) and the Linking Cord come from a wrap of `Evolution.target`, and `Cart.baby` is told
  whose Egg they hatch from. Counters (steps, move uses, recoil, critical hits) are `record.ndx`.
- `src/gen4/moves.lua`: 331 moves past #467 through `mod.content.moves:register`, before the species. The
  index a save holds is the National move number and never changes. `base` is the cartridge move whose
  animation it plays (`LOOKS`, else by type and power). Range, flags, category, effect number and chance
  have no field that fits every move: they are written in the bytes the record starts from
  (`cart.edits["a/0/1/1"]`). Z-Moves are added apart. Ally Switch changes places only once its line has been
  read (`b.ndxPlaces`, a wrap of `Battle._casualties`): allies, party numbers and who gets experience.
- `src/gen4/move_effects.lua`: what each does. `M.NATIVE` run on an effect number the cartridge has; the rest
  are entries for the engine's move rules. `src/gen4/battle_rules.lua` holds the wraps they need (shields,
  terrains, rooms, guards, landing hazards, end of turn, forced switches), one hub per process
  (`Rules.__ndxMoves`), on only while a session is open. `Rules` re-exports other modules' functions under
  names of its own: `wrap` replaces those too. Expanding Force hits one foe in doubles.
- `src/gen4/move_facts.lua` is read by both DS games. Its `CRITICAL` and `RECOIL` hold what neither the API rows nor
  data/moves.lua say about a move. An entry's `through` (a Substitute doesn't stop it) comes from the flag `bypasssub`, for
  newer moves only; on Black also `thaws`, from `defrost`.
- Snow on the DS games is the engine's hail with a mark, `b.field.ndxSnow` (HeartGold) or `b.ndxField.snow` (Black): it
  keeps hail's picture, Blizzard, Ice Body and Aurora Veil. Snow Warning brings hail, as on the cartridge.
- `src/gen4/saves.lua`: only moves what the beta's first builds kept in
  `modData.national_dex_gen3.gen4` into the save, on `save.loading`. The engine keeps our Pokemon
  itself: without the mod they wait in `save.orphaned` and return to the Boxes, and it sets a Hall of
  Fame with one of ours aside until the mod is back.
- `src/gen4/looks.lua`: cries (ours, src/cry_art.lua's pack), sizes in the Pokedex, and the menu icon without a sprite
  mod: the game's question mark (file 7 of the icons, palette 0), through a wrap of `Forms.icon`. A form of the
  cartridge's own species keeps that one's. Asked for an Egg or for the Pokedex the answer is the engine's: that
  caller goes by `DSArt.icon`, where a sprite mod answers.
- `src/gen4/battle_ui.lua`: type badges and Stat Hints. The HP box is a local function of the
  engine's View; `Widgets:level(mon, x, y, "battle.player" / "battle.enemy")` is called inside it, so
  that call gives the box's place (`SPOTS`, `PAD`). While a turn plays the chips read a copy of the
  stages taken as `Battle:_advance` starts a new step, keyed by the `stages` table (a switch makes
  another, Baton Pass keeps it). Pixel chips only.
- Modern Moves (`Species.modernLearnset`): #1-493 get today's level-up moves the cartridge has, from
  data/gen12/modern.lua (#1-251) and the species shards (#252-493).
- Only the options that work are defined there (`WORKING` in src/gen4/main.lua); a change under
  OPTIONS > MODS counts at once (`mod.options_changed`).
- Every wrap is process-wide and passes through once the session ends.
- Test: `tests/gen4_test.lua [heartgold|soulsilver]` (real loader, save code and cartridge; files in memory). Window:
  `tests/drivers/gen4_probe.lua`, `tests/drivers/gen4_boxes_probe.lua` (HP boxes, singles and doubles).
- Items, Fairy, evolutions: `tests/gen4_evolutions_test.lua [heartgold|soulsilver]`, window
  `tests/drivers/gen4_items_probe.lua`.
- Moves: `tests/gen4_moves_test.lua [heartgold|soulsilver]` (every move, both sides, singles and doubles; harness
  `tests/_gen4.lua`). Window: `tests/drivers/gen4_moves_probe.lua` (`PART=1/2`, `ONLY=`, `SHOTS=`).
- When running tests side by side give each worker its own engine folder: they share files.
- Under API 3 `battle.move_used` and `battle.damage_dealt` hand over copies: `ev.user` has `side`, `id` and
  `partyIndex`, `ev.move` has `num`, and nothing of the engine's own (no ability, effect or drain). Look the live
  ones up by those. An event test needs `b.game = game`, or the engine sends nothing.

## Black and White (beta)

`src/gen5/`, on the same branch; `main.lua` hands over when `mod.generation == 5`. The engine (0.4.31) takes
new species there and nothing else: no moves, items or types. Those are our own patches, below.

- `src/gen5/cartridge.lua`: Black's row for `src/gen4/species.lua` (file numbers, text banks, limits, its own
  forms, the learnset format; `Species.HEARTGOLD` is the other one). Same slots as on every game, #650 = 714 up;
  the engine allows 712-2047. The third ability
  is the hidden one, names are mixed case and in full where the HP box has 62 pixels for them.
  `Cartridge.when` lets a cartridge move count beside the newer one an evolution asks for: Rage for Rage
  Fist, Psybeam for Twin Beam, Take Down for Hyper Drill.
- `src/gen5/evolutions.lua`: the running side of the conditional evolutions; `src/gen4/evolutions.lua`
  registers them. Wraps `Progression.target` / `transform` and `Breeding.create` (hub `Progression.__ndx`).
  Black's battles use the party's own records, so the counters go straight on them. There is no
  Coin Case: a step that needs Coins costs `Evolutions.COIN` (20, the Game Corner's price) in money for each. The Linking Cord takes the first trade evolution of the cartridge's rows (`hub.traded`).
- `src/gen5/items.lua`: new items, which the engine refuses on Black (`cartridge has no room`), patched in at
  run time. `Items.open` gives the engine's `items` codec `add` / `drop` / `ids`, so
  `mod.content.items:register` works as on HeartGold (`base`, `index` 627-4095); with an engine that has
  `add` it does nothing. Hub `Content.items.__ndxItems`; ended on `session.ending`.
  - Wraps, all public functions: `Records.lookup/name/number`, `Species.member/line` (an added number reads its
    base's record and lines), `Inventory.info/add/remove/list/icon`, `Shops.offer`, `Data.valid`,
    `Profile.valid`, `Persistence.write`, `DSContent.fields`.
  - **Saves.** The engine refuses a save with an item past #626, with or without us. While it writes, our Bag
    items are in `modData.national_dex_gen3.bag` and a held one is `mon.ndxItem` (`Items.park`); `save.loaded`
    puts them back (`Items.unpark`). A Pokémon given another item while the mod was off keeps it, and ours goes
    to the Bag. Never write one of our numbers into the engine's fields by another way.
  - Pictures are files the game's own reader takes: `Items.encode` makes 256-colour tiles and a palette, kept in
    `cart.edits["a/0/2/5"]` from 0x2000 up. A mod may not require `src.core.game4.UiArt` on Black.
  - Counters: `Shops.offer`'s 15 (Driftveil Market's incenses) and 19 (Shopping Mall Nine's vitamins), by Badges
    as the vending machine. Found from the scripts: common event 10110 with the shop in var 0x8000.
- `src/gen5/fairy.lua`: room for Fairy as type 17 (18 in the shared chart): `Records.types[17]`, its name in text
  bank 199, its icon as file 51 of `a/0/8/3` (34 + the type; Hoenn's "Cool" there, unused in Unova) in 256
  colours, since the engine picks a 16-colour bank from lists that end at Dark, and a move button palette
  (`Controls.movePanel` / `moves`, `BattlePanel.move`; hub `Controls.__ndxFairy`). The matchups, species and moves
  are `src/gen4/fairy.lua`'s (`known = true`).
  The Pokedex search's list of types is local to `DexSearch`: a wrap of `Search.update` raises the open list's
  `count` to 18 and gives it a `first`, so that its name comes from our line of text bank 277.
- `src/gen5/moves.lua`: 243 newer moves (no Z-Moves; Ally Switch is the cartridge's own, cart_moves.lua's), numbered by National number, through
  `add` / `drop` / `ids` given to the engine's `moves` codec (hub `Content.moves.__ndxMoves`; nothing with an
  engine that has `add`). `Moves.record` writes the 36 bytes this game keeps for a move, which the engine plays
  by itself: ailment, flinch, drain, recoil, number of hits, the target's stats. The animation and sound are the base's
  (`cart.words.moveAnims`); `data/gen12/api/moves.lua`, `src/gen4/move_facts.lua` and `Moves.look` (src/gen4/moves.lua) are shared.
  - **Saves.** The engine refuses a move past #559. While it writes, ours are in `mon.ndxMoves` with their
    places, and Tackle stands in for a Pokémon that knows nothing else (`Moves.park` / `unpark`); a Hall of Fame entry, which
    allows no extra field, has its list in `modData.national_dex_gen3.fame`.
- `src/gen5/move_effects.lua`: what the bytes can't say, an entry a move (the header lists its functions).
  `src/gen5/battle_rules.lua`: calls them, and has terrains, shields and changed types count for every move (hub
  `Rules.__ndxMoves`). State is on `b.stages[mon].ndx*`, `Rules.side(b, mon).ndx*` and `b.ndxField`, never on the
  Pokémon. A line on the screen suspends the battle's coroutine: never say one while a value waits to be put
  back or inside a damage calculation. In a single battle `target` is the foe even for a move on the user;
  `move.target == 7` tells.
- `src/gen5/held.lua`: the 37 held items of data/held_items.lua the cartridge lacks (it has Eviolite, Rocky Helmet,
  the other Gems and so on itself), registered by `src/gen4/items.lua` and sold at counter 13 (Shopping Mall Nine's
  X Attack) by HELD EXPRESS's badges. Booster Energy as on HeartGold (`b.stages[mon].ndxBooster`, the engine's
  stat number). `Held.build` wraps the engine's questions before battle_rules.lua does, on the same hub;
  `Held.new` (`K.held`, `hub.on.held`) is what battle_rules.lua asks at its moments. An item used up while damage
  is worked out (the Gem, the Roseli Berry) is told after the hit. A forced switch is `b.switching = { mon = mon }`.
- Abilities: `src/gen5/abilities.lua` (rules shared with HeartGold, above). Black's engine plays only the ones in
  `A.NATIVE`; the rest of the cartridge's own (Static, Drizzle, Speed Boost, Shadow Tag...) are ours too, for every
  Pokémon. **An engine that gets one of its own needs it added to `A.NATIVE`**, or it counts twice. A line can't be said in
  the middle of a calculation: `later(b, fn)` says it after the blow, and `between(b)` runs what happens on coming
  out. No Imposter: the engine has no Transform. Test `tests/gen5_abilities_test.lua [black|white]`, window
  `tests/drivers/gen5_abilities_probe.lua`.
- Intimidate: battle_rules.lua's `Rules.enter` wrap does it, for everybody. Whoever comes out (`ndxStares`) waits until the other side stands there too (`ndxHere`):
  at the start one side enters first. The Adrenaline Orb and the Clear Amulet answer it. An engine that gets
  an Intimidate of its own needs ours taken out (`gen5_held_test.lua` would see Attack fall twice).
- Dynamax marks: `src/gen4/dynamax.lua`'s `Marks.new` / `items` (by personality, in `mod.save`; `speciesOf` reads
  Black's `id`), drawn by `src/gen5/summary.lua` (wraps of `SummaryView.upper` / `draw`, which the Summary keeps under
  its own names too). `exports.dynamax` and `exports.expCandies` as on Gen 3. Sold at counter 13.
- `src/gen5/exp_candies.lua`: the candies' base is the Rare Candy, so the Bag plays its steps: wraps of
  `Inventory.use` (the points), `Evolution.moves` (the moves of every level gained, by one swapped answer of
  `data:personal`) and `Progression.target` (no new level, no evolution). Installed after the evolutions, whose
  own wrap of `target` never asks the one inside it when it has an answer.
- `src/gen5/tms.lua`: the TMs, listed by `src/gen4/tms.lua`'s `Tms.register` (TM96 up here, items 1100 up) on
  `src/gen5/items.lua`'s patch, which takes a machine as a base for the numbers in `hub.machines`. Wraps of
  `Inventory.info` (the move), `learns`, `add` (one of each), `icon`, `Shop.number`, and of `Bag.draw` with
  `Text.get`: the Bag works the number out from the item's, so its line is given ours while it draws. Never used
  up, as the cartridge's own. Sold at counters 4 (Nimbasa City) and 17 (Shopping Mall Nine). Eggs: a wrap of `Breeding.create` gives
  ours the numbers of machines the cartridge has (`PLACES`) while the engine looks.
- `src/gen5/forms.lua`: src/gen4/forms.lua's form changes with Black's records, hub `Progression.__ndxForms`: wraps of
  `Inventory.hold`, `Storage.move` and `Storage.release`. Genesect's, Deerling's and Sawsbuck's forms are the
  cartridge's own. An item moved between two Pokemon in the Boxes counts from the next step or move there.
- `src/gen5/battle_ui.lua`: badges and chips from a wrap of `Gauge.draw`. A chip follows its stage once the
  message announcing it is printed.
- Cries: `Looks.cries` (src/gen4/looks.lua) on Black's Audio. Icons: `Looks.icons`, the same file, on `Icons.find` (hub
  `Icons.__ndxLooks`): the question mark for a new species, its own Pokemon's for a form of the cartridge's.
- Zygarde Complete (both DS games; `Kept.new`'s `completes` / `turns`, and each install's wraps): at half HP or less
  when a turn ends. HeartGold: `Residual.steps` marks it, `Entry.steps` tells it, with message 721, which is the engine's
  own change of shape (`Animation.morph`). Black: a wrap of `Rules.tick`. The party's own record has the Complete Forme's
  number until the battle is over, so that the bench, medicine and a new level go by it; `settleAll` puts it back
  on battle.ended, the next steps and save.loaded (the Boxes too, for one caught in that Forme), its HP no higher than its own.
- A form's size: Black takes it in a `dexEntry` without words, HeartGold from its text banks (`Looks.words`). A battle
  reads the weight there (Low Kick, Heavy Slam).
- Tests: `tests/gen5_test.lua`, `gen5_items_test.lua`, `gen5_fairy_test.lua`, `gen5_moves_test.lua`,
  `gen5_held_test.lua`, `gen5_dynamax_test.lua`, `gen5_tms_test.lua`, `gen5_forms_test.lua [black|white]` (harness `tests/_gen5.lua`; `H.duel` / `H.turn` play a real battle); windows `tests/drivers/gen5_probe.lua`,
  `gen5_items_probe.lua`, `gen5_fairy_probe.lua`, `gen5_moves_probe.lua`, `gen5_held_probe.lua`, `gen5_dynamax_probe.lua`,
  `gen5_tms_probe.lua`, `gen5_forms_probe.lua`.

### Black's own moves and held items (`src/gen5/cart_moves.lua`, `cart_rules.lua`, `cart_items.lua`)

The engine shows every move and item of the cartridge, but has no rule for many: about 125 moves and 70 held items did
nothing, or only their damage.
- `cart_moves.lua`: an entry a move, by its number, written as move_effects.lua's. `CartMoves.gaps` asks the engine's own
  source for each effect number, so a move the engine learns leaves our list by itself.
- `cart_rules.lua`: what they need between two moves (`CartRules.extend`: questions; `CartRules.build`: wraps, inside
  battle_rules.lua's). State is on the battle's tables only.
- `cart_items.lua`: by item, as the ones it covers share one hold number (147).
- `PLACES` in cart_rules.lua is what the ground (`b.place.terrain`, 0-15) makes of Nature Power, Secret Power and
  Camouflage: the cartridge's grounds with today's moves.
- Transform copies moves on the party's own record, since Black's battles use those: `b.ndxMoves[mon].own` goes back at every
  way out of the battle. The look is illusion.lua's mask with `ndxCopy`, which keeps the name and sex on the HP box.
- `b.ndxUsed[mon]` is who used up which item in which turn (Pickup, Recycle, Harvest).
- An Eject Pack answers Intimidate and a sticky web before the next command. In singles there is no `b.allies`, so
  `Formation.replacement` can't be used: `relieve` asks by itself. A foe replaced that way still moves that turn.
- Tests `tests/gen5_cart_moves_test.lua`, `tests/gen5_cart_items_test.lua [black|white]`; window
  `tests/drivers/gen5_cart_moves_probe.lua`, and `gen4_ally_switch_probe.lua` for HeartGold's Ally Switch and Eject Pack.

### Achievements on the DS games (`src/gen4/achievements.lua`)

src/achievements.lua's list, read from the DS Pokédex. Recomp Achievements doesn't run on these games yet, so nothing
shows: `tests/ds_achievements_test.lua [heartgold|soulsilver|black|white]` uses a stand-in with its API. Rotom's family is
left out: the cartridge's Pokédex marks its forms by species alone.

### Mega Evolution on the DS games (`src/gen4/gimmicks.lua`, `power_look.lua`, `power_ups.lua`; `src/gen5/power_ups.lua`)

The rules, data and pictures are the other games' (`src/gimmicks/`, `data/gimmicks.lua`), on both DS engines:

- `src/gen4/gimmicks.lua` (both games, engine-free): the items, the Mega Ring by Badges, and `Gimmicks.new(host)`: who can
  change now (`can`, `primal`), what the player picked (`shown`, `toggle`, `cycle`, `commit`, `recall`, `reset`), a trainer
  mod's plan (`setPlanner`), what is `due` before the next move, the words. Its state is `b.ndxPower`, never saved. The
  cartridges have key items called Red Orb and Blue Orb, so ours are `PRIMAL_RED_ORB` / `PRIMAL_BLUE_ORB`.
- `src/gen4/power_look.lua` (both): the button (`gen3_ui.lua`'s `paintButton`), the mark on the HP box (`drawMark`) and the
  cut-ins (`scene.lua` over `render.hud`). `play` runs `after` once the scene is over; `busy` holds the battle until then.
- `src/gen4/power_ups.lua`: HeartGold. The change is an event before the first action of a turn, through the `asks` of
  forms.lua's `Entry.steps` wrap (at the first of a turn `b.phase` still says "choose"). An ask may be thrown away
  unread: it must change nothing until its functions run. Link battles, lessons, the Safari Zone, contests and the
  recorded Battle Frontier battles are left out.
- `src/gen5/power_ups.lua`: Black. The battle is one coroutine, so the change just runs inside `Events.turnStarted`; a
  cut-in waits in the engine's own "wait" mode (`b.ndxCutIn`). The engine asks who is faster after that in single
  battles; elsewhere the queue is sorted once more. Primal Reversion comes from abilities.lua's `between`, before the
  Ability shows (`hub.on.arrives`). `Items.open` takes a Key Item as a base now.
- The form itself is `hub.become(b, mon, species, keeps)` of each forms.lua: the 127 battle-only forms are species of the
  registry (`reg.battle`, not in `exports.listForms`), and `turns` / `settleAll` put the home species and Ability back
  after the battle, also for one that was caught.
- Tests: `tests/gen4_gimmicks_test.lua [heartgold|soulsilver]`, `tests/gen5_gimmicks_test.lua [black|white]`; windows
  `tests/drivers/gen4_gimmicks_probe.lua`, `gen5_gimmicks_probe.lua` (the scene goes by the clock: wait in seconds).
- `exports.listBattleForms()` (DS games only): those 127, `{ id, slot, baseSpecies }`. The engine's registry lists them as
  species, so a mod that picks from it has to leave them out.

### Z-Moves on the DS games (the same files, and `move_effects.lua` / `moves.lua` of each)

- The 34 Z-Moves are moves of the registry (their National numbers, no learnset names one), registered with their full
  names. An attack `pierces`: a quarter of its damage through Protect and the like, with the line for it.
- `G.can(b, mon, "z")` answers `{ moves = { [a move it has] = its Z-Move } }`. What was picked is `waiting` until the turn
  starts, then `arm`ed for the move chosen; `armed` answers while it still holds the crystal. `spent` once it is said.
  A Pokémon that changed may still use one, on a later turn.
- HeartGold: the action itself is changed before the first move (`arm` in power_ups.lua: a Z-Move of its own with the power
  and category of this one, `alreadySpent`, no `moveSlot`, or the engine puts the old move back), so the order, the
  targets and the damage are the engine's. `Battle._useMove` does the engine's checks first (`_held`, disobedience), then
  the Z-Power, the PP of the move it came from, and goes on. Encore, a lost crystal or no PP put the old move back.
  `b.turns` goes up as a turn begins, so while someone chooses the host counts one more.
- Black: `Rules.priority` reads the Z-Move, and `Rules.prepare` does `canAct`, `canUse` and the PP by hand and hands the
  engine the Z-Move as a called move, which skips those.
- The menu: HeartGold draws a list of stand-ins while `b.moves` is swapped, in the regular font; Black asks `b.move` for the
  names. `MENU` in gimmicks.lua shortens the names that no button has room for (110 pixels).
- Tests: `tests/gen4_zmoves_test.lua [heartgold|soulsilver]`, `tests/gen5_zmoves_test.lua [black|white]`; the windows above
  with `KIND=z`.

### Terastallization on the DS games (the same files)

- `G.teraType(mon, planned)`: Ogerpon's and Terapagos's own type first, then a trainer mod's plan, the type a shard gave
  (`Dx.setTera`, kept with the Dynamax marks), else one of its own types by its personality. `G.tera(b, mon)` is the
  change of one that has Terastallized, `G.teraStab` its bonus (Stellar once a type, Terapagos always).
- HeartGold: `mon.ndxTera` (`.number` nil for Stellar, `.from` the types it had) and `mon.primary` / `secondary`. Black:
  `row.kinds` / `row.number` on `b.stages[mon]`. Whatever changes types (Soak, Protean, Color Change, Conversion,
  Transform, Mimicry) leaves such a Pokémon alone. A Stellar Tera Blast is a Normal-type move marked `ndxStellar`.
- The pattern: `L.over` catches the one `love.graphics.draw` of the battler's picture, and only on the canvas
  the battle is drawn on: a sprite mod puts its picture together meanwhile and keeps it, so a pattern laid there would
  stay in it. HeartGold's move animations get a copy of the picture with the pattern in it (`L.glowing`).
- PokéAPI gives Ogerpon's `*_TERA` forms their old Abilities: `reg.abilities` in src/gen4/species.lua says Embody Aspect.
- Tera Starstorm hits one foe in a double battle.
- Tests: `tests/gen4_tera_test.lua [heartgold|soulsilver]`, `tests/gen5_tera_test.lua [black|white]`; the windows above with
  `KIND=tera` (`TYPE=`, `SPECIES=`), and the Summary's icon in `gen4_dynamax_probe.lua` / `gen5_dynamax_probe.lua`.

### Forms during a battle on the DS games (`src/gen4/ability_rules.lua`, `abilities.lua` of each)

- When a form comes and goes is in ability_rules.lua, once for both engines: `R.readies` (before a move: Stance Change),
  `R.soaks` / `R.broken` (Disguise, Ice Face: a `DSHooks.damage` wrap says what the hit takes instead), `R.struck` (after
  one: Gulp Missile, Relic Song), `R.comes`, `R.leaves` (Zero to Hero) and the entries in `R.ENTRY` / `R.ENDS`.
- `R.shapes` reads data/form_changes.lua: scope `active` ends as the Pokémon leaves (`e.slip`), `battle` lasts
  (forms.lua's `settleAll` ends it). Only Terapagos takes the form's Ability and HP (`whole`).
- `e.form(mon, id, text)`: Black changes it on the spot. HeartGold works a whole attack out before it shows any of it, so
  a change asked for in one waits in `b.ndxLater` for the next `Entry.steps`, where message 721 dissolves the picture;
  Stance Change comes ahead of its move there, or during it (`now`) when something may still stop the move.
- Castform's forms are the cartridge's (`mon.form`): HeartGold's engine changes them, on Black `forecast` does.
- Test: `tests/ds_battle_forms_test.lua [heartgold|soulsilver|black|white]`; the windows above with `KIND=form`
  (`SPECIES=`).

### Illusion, Commander and the rest (the same files, `src/gen4/illusion.lua`)

- `illusion.lua` lends only looks: `masks[mon]` is whom it looks like, asked by wraps of what draws, names and cries
  on each engine (the party's screen says who it is). HeartGold has no one place for names, so `mon.name` is the
  other's until `drop`. `e.unmask` (abilities.lua) takes it off: after a hit, or once the Ability is another.
- Commander: `ndxCommands` on Tatsugiri, `ndxCommander` on Dondozo; `commanded(b, mon)` asks that both still stand.
  HeartGold passes it over where a command is asked for; Black "forces" a move that does nothing (`IDLE`).
- Wild Wimp Out ends the battle; Sheer Force drops what Life Orb costs; Ball Fetch listens to `DSHooks.ballThrown`.
- Iron Head becomes Behemoth Blade / Bash (`R.arms`) in the battle's copy on HeartGold. Black fights with the party's
  own records, so `A.disarm` puts the move's number back as it leaves or the battle ends.
- Test: `tests/ds_last_abilities_test.lua [game]`; the windows with `KIND=form SPECIES=ZOROARK`.

### Training items, choice pages and scenes on the DS games (`src/gen4/training.lua`, `pick.lua`)

- The marks (`{ mint, trained, abilitySlot, hiddenAbility, specialAbility }`) are in `mod.save` `training` by the
  Pokémon's personality; nothing it was born with is written. HeartGold reads them in `Stats.count` and `Roster.mon`,
  Black in `Data.stat` and `Gear.ability` (`Training.hub`, installed before anything of ours wraps those two).
- Black has a place of its own for the Ability (`abilitySlot` 1-3) and its own Wings, so neither is a mark there.
- `pick.lua` opens src/forms/scene.lua's list and scenes from an item's `use`, which both engines run in a coroutine:
  it yields until the choice is made. The game hears no buttons meanwhile (`Input.__ndxPick`). Black's script is resumed
  from the `Input.step` wrap. With no window or no coroutine it answers false and the first choice is taken.
- Test: `tests/ds_training_test.lua [heartgold|soulsilver|black|white]`, driver `tests/drivers/ds_training_probe.lua`.

### Balls, Charms, the Pokédex and looks on the DS games (`src/gen4/balls.lua`, `charms.lua`, `dex.lua`, `forms.lua`)

- **What a portable hook or event hands over is a copy** (`mon`, `egg`, `opts` of `catch.rate`): a change to it never
  reaches the game. Only what it returns counts. So the Exp. and Oval Charms are hooks, and the Catching and Shiny
  Charms wrap `DSHooks.catchRate` / `eggCreated` and the makers of a wild one (`Shiny.identity`, `Identity.wild`).
- A shiny from the Charm is one by its personality (HeartGold's `Own.twin` keeps Gender, Ability and nature), so it
  stays one with no mod. `C.random` is the seam for tests: the sandbox has a `math` of its own.
- Balls answer `DSMechanics.ball` with a multiplier for this foe. A caught one is saved in the Ball ours is modelled on.
- Wild held items are in the species' record (`itemCommon` / `itemRare`), so the games roll them themselves.
- Looks: `forms.born(species, facts)`; HeartGold decides the identity before `Modes.wild` does, Black makes the
  other species around the same facts. What is owned follows on `tick` / `loaded`.
- Recomp Achievements doesn't run on the DS games, so our achievements aren't there.
- Tests: `tests/ds_charms_test.lua`, `tests/ds_looks_test.lua` `[heartgold|soulsilver|black|white]`.

### Type Hints on the DS games (`src/gen4/type_hint.lua`)

- One side for each engine, `heartgold` and `black`; the words are `src/effect_hint.lua`'s. `forFoe(b, mon)` is asked by
  the HP box wraps (`hub.typeHint`) and answers only while a move or its target is picked; the chip goes first in the row
  (`Hints.lead`, drawn solid) and shows with Stat Hints off too.
- The answer is kept per foe until the move, its user, the turn or the foe's types change.
- The foe is asked about through a stand-in with no Ability (so Levitate is not given away) and with the types of its
  disguise. An entry whose `before` sets the move's type is marked in `M.TYPED` of `move_effects.lua`: a new one goes there.
- Test: `tests/ds_type_hints_test.lua [heartgold|soulsilver|black|white]`.

### Settings on the DS games (`src/gen4/modern_rules.lua`, `src/gen4/settings.lua`)

- **Modern Rules** (hub `Rules.__ndxModern`): off by default, never in a battle with another player. `heartgold(E, on)`
  and `black(require, on)`; `lasts(b)` is the weather's turns, `barred(b, target, move)` a type's immunity (powder,
  Prankster), `runs(b)` a Ghost's sure escape. Abilities and moves of ours ask the hub instead of repeating a rule.
- **Move Updates** changes the bytes the game reads (`cart.member` of the moves' archive: `a/0/1/1` bytes 4, 6, 7 on
  HeartGold, `a/0/2/1` bytes 4, 5, 6 on Black), so the Summary, the AI and the battle agree. Back to the cart's own in a
  battle with another player.
- **National Dex** answers `game.player.nationalDex` through a metatable while the setting is on. Nothing is written, and
  the story's own check (script command 477 / 0x01d1) gets the true answer.
- **The WOOBLEDEX row** opens our page of the engine's OPTIONS > MODS (hub `DSScreens.__ndxRow`).
- Bigger Bag has none either: those games keep no count of the kinds of items.
- Stat Hint Look has no meaning there: the games draw on a fixed 512x384 canvas, so the chips are always the pixel ones.
- Test: `tests/ds_settings_test.lua [heartgold|soulsilver|black|white]`.

### What other mods read on the DS games (`src/gen4/exports.lua`)

`Exports.add` puts these beside the read API on all four games. Every call is guarded: a failure answers its default.

| Export | What |
|---|---|
| `gimmicks` | `src/gimmicks/api.lua` version 3 (`changed(b, mon)`), the trainer side (`foeAllowed`, `setTrainerPlanner`) included |
| `forms` | `usable(item, mon)`, `note(mon, short)` |
| `abilities` | `patch`, `hasHidden`, `hasBattleBond`, `giveBattleBond` |
| `battleHud` | `api = 1`: `types(mon)`, `mark(mon)`, `chips(mon)`, `hint(mon)`, for a mod that draws its own HP boxes |
| `battle` | `version = 1`: `terrainOf(b)`, `startTerrain(b, kind, by, turns)`, `endTerrain(b)`, `setHazard(b, side, "spikes"/"toxicSpikes"/"stealthRock"/"stickyWeb")`, `clearHazards(b, side)`, `startAuroraVeil(b, side, turns)`. Side 1 is the player's |
| `boxes` | the Bigger PC, for a PC of another mod's own: `count()`, `open()`, `close()` |
| `registerOwned`, `formLabel`, `moveExtra`, `moveRule` | as on the other games |

The `battle` calls change the battle and **return the words to say, or false**: the DS games say a line by yielding, so the
caller has to. Test: `tests/ds_exports_test.lua [heartgold|soulsilver|black|white]`.

### What a battle, the Day Care and the Marts give on the DS games

- `src/gen4/spoils.lua` (hub `DSHooks.__ndxSpoils`): Destiny Knot = a wrap of `DSHooks.eggCreated` that decides the six IVs
  anew (both engines call it with the real Egg and parents); Power items = `Roster.train` / `Rewards.effort` plus 4 more;
  Black's Pickup and Honey Gather on `battle.ended` after a win (its engine has neither). Test `tests/ds_spoils_test.lua`.
- `src/gen4/marts.lua` + `data/ds_marts.lua`: the themed Marts. `src/gimmick_marts.lua` decides the shelf (`plan`, `shelf`);
  Johto and Kanto are data/gimmick_marts.lua's towns, Unova is its own. A store is a map's first clerk (`map`: a Mart, or
  Black's Pokemon Center) or a counter's number (`clerk`). Test `tests/ds_marts_test.lua` checks each against the cartridge.

### Bigger PC on the DS games (`src/gen4/big_pc.lua`)

- 42 Boxes in HeartGold (its lists turn six at a time), 40 in Black. The save a game writes is one of its own 18 / 24
  Boxes at every moment: the others live in our part of the save (`mod.save` key `boxes`: `mons`, `names`, `papers`,
  `active`) and join the player's own only while the PC is open (`merge` / `split`, around `PC.new` + its `onClose` and
  `Boxes.open`). A write in between (`Game4.write`, `Persistence.write`) goes through `apart`: split, write, merge.
- Room: with every Box of the game's own full, the Pokemon in the last one moves over (`room`, on save.loaded,
  map.entered, battle.started and as the PC closes), so catches and gifts always find a place.
- A Pokemon of a species nobody registers (its mod is off) stays in the store and never reaches the PC. Option off: all
  of them stay there.
- HeartGold has its 18 as a number in `Roster.boxSlots`, `Storage.firstEmpty` and Grid's local `step`; the first two are
  answered for the merged player, the last is put right after `PC.input`.
- Whatever walks every Pokemon must ask `boxes.each(visit)` too (forms' sweeps, Register Owned).
- Test `tests/ds_big_pc_test.lua [heartgold|soulsilver|black|white]`, driver `tests/drivers/ds_boxes_probe.lua` (every Box
  filled, the pages, a save and back).

### Move animations on the DS games (`src/gen4/ess_anims.lua`)

- `src/ess_core.lua` plays the pack for our moves and Z-Moves only (`E.names`: number -> data/ess id); the cartridge's
  moves, the first turn of a two-turn move and a move the pack lacks keep what the engine shows. 20 frames a second:
  1.5 ticks a frame on HeartGold, 3 on Black. `st.planeScale` = 1.2: a 240 x 160 backdrop covers 256 x 192.
- **HeartGold** (hub `Show.__ndxEss`): `Show.new` runs for the borrowed move, whose first record is everyone at rest; every
  tick then answers with that record and `Draw.frame` draws ours over it (its own drawing is the fallback).
- **Black** (hub `MoveScene.__ndxEss`): `MoveScene.open`'s scene keeps its slots and loses its cues; the three layers go where
  `MoveStage` shows particles, `Motion.actor` moves the Pokémon. A place is known once there is a camera, so `E.start` waits
  for the first draw.
- Sounds are decoded one a frame before they are needed (HeartGold's negative ticks, Black's `scene:load`).
- **Power-Up Look, In place**: `E.inPlace(b, mon, row, turn)` plays the pack's commons and calls `turn` before the last one.
  On HeartGold both shows are built at once (each keeps the picture it was made with) and `Animation.ahead`, which a line
  with message id 619 asks for, plays them; on Black each is a `say("", { kind = "move", ndxFound = ... })`. Terastallizing
  hides the crystal look until its white frame (`E.veiled`).
- On a battle painted wider than the 256 x 192 (WoobleView's Fill Screen; `FieldLayer.bounds`) `E.layer` covers all of it:
  `Core.drawWide` repeats the backdrop past the picture, every other copy turned over unless that sheet slides (`st.bgSlides`, `st.fgSlides`).
  `Core.spread` does the same with a cel as wide as the picture (a flash, a tint), and with the pieces of one cut up
  (`DsEss.TILED`), unless its own copies lie beside it. The area is in `st.wx` to `st.wh`, nil on a battle no wider;
  the layer is moved 0.07 of a dot, or two copies meet on a pixel's middle and neither paints it. Check with
  `PROBE_WIN=1280x720` on `ds_ess_probe.lua` and `ds_power_order_probe.lua` (`LOOK=inplace`, `SHOTS`, `STEP`).
- Test `tests/ds_ess_anims_test.lua [heartgold|soulsilver|black|white]`; driver `tests/drivers/ds_ess_probe.lua` (sheets of
  six moments a move from both sides, `DOUBLE=1`, then every move drawn once), and the gimmicks probes with `LOOK=inplace`.

### The power-up button for another menu (`exports.powerButton`)

For a mod that draws the moves menu itself (WoobOS), on the four DS games; `api = 1`, nothing allocated per call.
- `shown()` -> kind (`mega` / `z` / `ultra` / `tera`, and `dynamax` with Galar Rising), picked, how many kinds, its Tera Type; nil when there is nothing
  to pick now. (Primal Reversion is automatic, so never a choice.)
- `toggle()`, `cycle()` -> something changed: R's and L's work, with the sound.
- `moveName(i)` -> the name of move i while its Z-Move is picked, and its type; a Tera Blast gives nil and its type.
- `host(fn)`: while `fn()` is true ours is neither drawn nor tapped. R and L stay ours.
- `scene()` -> a cut-in plays over the window; `skip()`. An in-place change is an ordinary battle animation: false.

### Our forms in the DS Pokédex (`src/gen4/dex_forms.lua`)

- The games' own FORMS page gets an entry per form, numbered 100000 + its species. `Page.list` decides which (a form of a
  Pokémon seen, no Alcremie toppings); the hint under it says how it is reached (`Forms.hints`
  with `verbs`: "Use Gracidea", "Hold Charizardite X").
- The save's `dexShown` never keeps one of ours: the game would not know it with the mod gone.
- Test: `tests/ds_dex_forms_test.lua`, driver `tests/drivers/ds_pages_probe.lua` (the page, the Type Hint chip, OPTIONS).
