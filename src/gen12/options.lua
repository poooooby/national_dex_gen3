-- The Mod Manager options on Gen 1 / Gen 2 (the manifest's options_schema is Gen 3's). The keys
-- are the Gen 3 ones, so an option means the same thing on every game. Labels: 14 characters.
-- Options.forGeneration(gen) -> the list this game shows (Day & Night is Red / Blue / Yellow's
-- only: Gold / Silver / Crystal have their own day and night; Clock Source is on both, Red's
-- always the device's). A row's `byGeneration` replaces
-- fields for one generation (the Bigger PC's box count).

local Options = {}

Options.ROWS = {
  {
    key = "clock_source",
    label = "Clock Source",
    type = "choice",
    default = "game",
    choices = {
      { "In-game", "game" },
      { "Device", "device" },
    },
    description = "Which clock the time of day comes from for the time-of-day evolutions (Midnight Lycanroc, the night and day Alcremie creams, Budew, Riolu, Chingling and Snom) and the forms that change at night. Red, Blue and Yellow have no clock of their own and always use the real time on your device, as does Day & Night.",
    byGeneration = { [2] = {
      description = "Which clock the time of day comes from for the time-of-day evolutions (Midnight Lycanroc, the night and day Alcremie creams, Budew, Riolu, Chingling and Snom) and the forms that change at night. In-game is the game's own clock, the one you set; Device is the real time on your device. The game's own day and night look always follows its clock.",
    } },
  },
  {
    key = "modern_moves",
    label = "Modern Moves",
    type = "toggle",
    default = true,
    description = "Let the game's own Pokemon learn their moves as in today's games, at today's levels (Squirtle gets Water Gun at 3), newer moves included, plus their newer egg moves (Gold, Silver, Crystal). Only moves this game can do are added; their own moves stay and are never learned later than before. Moves a Pokemon already knows are kept when you turn this off.",
  },
  {
    key = "register_owned",
    label = "Register Owned",
    type = "toggle",
    default = true,
    description = "When you open the Pokedex, count every Pokemon in your party and PC as seen and caught. Pokemon added with a save editor never went through a catch, so the game never registered them. Eggs are skipped.",
  },
  {
    key = "day_night",
    label = "Day & Night",
    type = "toggle",
    default = true,
    generations = { [1] = true },
    description = "Tints the outdoors by your device's time of day, blending slowly from one look to the next: dawn around 6:00, the game's own look 7:30-15:00, a golden afternoon, sunset at 18:00, a violet twilight and night 19:30-4:30. Indoors, caves, battles and menus are never tinted.",
  },
  {
    key = "big_pc",
    label = "Bigger PC",
    type = "toggle",
    default = true,
    description = "40 PC boxes (800 Pokemon) instead of 12. Turning it off hides boxes 13-40; the Pokemon in them are kept in your save and come back when you turn it on again.",
    byGeneration = { [2] = {
      description = "40 PC boxes (800 Pokemon) instead of 14. Turning it off hides boxes 15-40; the Pokemon in them are kept in your save and come back when you turn it on again.",
    } },
  },
  {
    key = "bigger_bag",
    label = "Bigger Bag",
    type = "toggle",
    default = true,
    description = "Room for the new items: the Bag holds up to 300 different items (instead of 20), and the PC stores 300 kinds instead of 50. Turning it off loses nothing: a Bag or PC holding more keeps it all, and only takes new items once it is back under the game's own limit.",
    byGeneration = { [2] = {
      description = "Room for the new items: the Items pocket holds up to 300 different items (instead of 20), Key Items 60, the Ball pocket 30, and the PC stores 300 kinds instead of 50. Turning it off loses nothing: a pocket or PC holding more keeps it all, and only takes new items once it is back under the game's own limit.",
    } },
  },
  {
    key = "type_badges",
    label = "Type Badges",
    type = "toggle",
    default = true,
    description = "Show each Pokemon's types as small badges beside its HP box in battle: right of a foe's name and HP bar, left of yours. They follow the battle: a Pokemon that used Conversion or Transform shows its new type.",
  },
  {
    key = "type_hints",
    label = "Type Hints",
    type = "toggle",
    default = true,
    description = "While you pick a move, show what it will do to the foe by its HP box: SUPER 2x, NOT VERY 0.5x or NO EFFECT. It goes by the foe's types as they are in this battle and the type the move will really have, Hidden Power's included. With OmniUI, every move card shows its number too.",
  },
  {
    key = "stat_hints",
    label = "Stat Hints",
    type = "toggle",
    default = true,
    description = "Show every stat a Pokemon has raised or lowered in battle by its HP box, with what it multiplies by: ATK 2x after Swords Dance, SPA 0.5x after two drops. They update once each move has played. Green for a rise, red for a drop.",
  },
  {
    key = "modern_rules",
    label = "Modern Rules",
    type = "toggle",
    default = true,
    description = "Battle by today's rules: no 1-in-256 misses, Focus Energy works, Hyper Beam always needs a rest, foes use up PP, critical hits come 1 in 24 for 1.5x damage, paralysis halves Speed and never affects Electric types, powders don't affect Grass types, nothing traps a Ghost, sleep is 1 to 3 turns and confusion 1 in 3. Off: the game's own Gen 1 rules, bugs and all.",
    byGeneration = { [2] = {
      default = false,
      description = "Battle by today's rules: critical hits are 1 in 24 for 1.5x damage, burns take 1/16, paralysis halves Speed and never affects Electric types, powders don't affect Grass types, nothing traps a Ghost, sleep is 1 to 3 turns, confusion is 1 in 3 and binding moves take 1/8. Link battles keep the game's rules.",
    } },
  },
  {
    key = "move_updates",
    label = "Move Updates",
    type = "toggle",
    default = false,
    description = "Give the original moves today's power, accuracy and PP: Tackle 40 power and 100% accuracy, Leech Life 80, Surf 90, Recover 5 PP. Their types and effects stay the game's. A Pokemon's PP fits the new limit after its next heal. Link battles keep the game's numbers.",
  },
  {
    key = "megas",
    label = "Mega Evolution",
    type = "toggle",
    default = true,
    description = "Let your Pokemon Mega Evolve in battle: give one its Mega Stone, carry the Mega Ring and press START in the move menu. Once a battle. Groudon and Kyogre holding the Red Orb or Blue Orb return to their Primal forms as they come in. Link battles keep the game's rules.",
  },
  {
    key = "z_moves",
    label = "Z-Moves",
    type = "toggle",
    default = true,
    description = "Let your Pokemon unleash a Z-Move: give one a Z-Crystal, carry the Z-Ring and press START in the move menu. Once a battle. Necrozma's Ultra Burst too. Link battles keep the game's rules.",
  },
  {
    key = "terastal",
    label = "Terastallize",
    type = "toggle",
    default = true,
    description = "Let your Pokemon Terastallize: carry the Tera Orb and press START in the move menu. Once a battle. Fifty Tera Shards of a type change a Pokemon's Tera Type. Link battles keep the game's rules.",
  },
  {
    key = "gimmick_look",
    label = "Power-Up Look",
    type = "choice",
    default = "cutin",
    choices = {
      { "Cut-in", "cutin" },
      { "In place", "inplace" },
    },
    description = "How Mega Evolution, Primal Reversion, Ultra Burst, Z-Moves and Terastallizing look. Cut-in shows a scene of its own over the battle, your trainer and the Pokemon on a stage (A or B skips it). In place plays the change on the battlefield.",
  },
  {
    key = "move_split",
    label = "Move Split",
    type = "toggle",
    default = false,
    description = "Decide whether a move is physical or special by the move itself, as in today's games (Shadow Ball special, Crunch and Fire Punch physical), instead of by its type as these games do. It changes how the game's own moves hit too.",
  },
}

function Options.forGeneration(gen)
  local out = {}
  for _, row in ipairs(Options.ROWS) do
    if not row.generations or row.generations[gen] then
      local copy = {}
      for k, v in pairs(row) do
        if k ~= "generations" and k ~= "byGeneration" then copy[k] = v end
      end
      for k, v in pairs(row.byGeneration and row.byGeneration[gen] or {}) do copy[k] = v end
      out[#out + 1] = copy
    end
  end
  return out
end

return Options
