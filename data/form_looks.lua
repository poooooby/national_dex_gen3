-- The look a Pokemon is born with, where one species comes in several (2026-12-20, owner: "picked
-- as it appears"; the event looks rare in the wild). The Pokemon's own facts decide it, so a look
-- never changes, a wild one keeps it when caught, and it agrees with the evolution rules of
-- tools/form_list.py (Spewpa -> Vivillon, Tandemaus -> Maushold, Dunsparce -> Dudunsparce, Toxel ->
-- Toxtricity use the same buckets). src/forms/looks.lua reads this; every game uses it.
--
--   gender = { F = form }   by its gender, read off the personality at `ratio` (Gen 3's scale: the
--                           base is male-only now that the female look is a form of her own)
--   nature = { ... }, form  by its own nature (personality % 25; on Gen 1/2 its DVs), never a Mint's
--   pick = n, looks         the personality's upper half % n, as the evolutions' `pick`: the look of
--                           that bucket, or the base look for a bucket with none. The rare looks sit
--                           in the LAST bucket, so a personality of 0 gets the usual one
--   migrate = true          a Pokemon of the base already in a save takes its look too (the female
--                           Indeedee was the base species before she had a form)
--   battle = true           only in battle (Minior's Core, when its shell breaks)
return {
  INDEEDEE = { gender = { F = "INDEEDEE_FEMALE" }, ratio = 127, migrate = true },
  TOXTRICITY = { form = "TOXTRICITY_LOW_KEY",          -- Lonely, Bold, Relaxed, Timid, Serious, Modest,
    nature = { 1, 5, 7, 10, 12, 15, 16, 17, 18, 20, 21, 23 } },   -- Mild, Quiet, Bashful, Calm, Gentle, Careful
  VIVILLON = { pick = 20, looks = {                     -- bucket 0: the Meadow Pattern (the base)
    "VIVILLON_ICY_SNOW", "VIVILLON_POLAR", "VIVILLON_TUNDRA", "VIVILLON_CONTINENTAL",
    "VIVILLON_GARDEN", "VIVILLON_ELEGANT", "VIVILLON_MODERN", "VIVILLON_MARINE",
    "VIVILLON_ARCHIPELAGO", "VIVILLON_HIGH_PLAINS", "VIVILLON_SANDSTORM", "VIVILLON_RIVER",
    "VIVILLON_MONSOON", "VIVILLON_SAVANNA", "VIVILLON_SUN", "VIVILLON_OCEAN", "VIVILLON_JUNGLE",
    "VIVILLON_FANCY", "VIVILLON_POKE_BALL" } },
  SQUAWKABILLY = { pick = 4, looks = {                  -- bucket 0: Green Plumage (the base)
    "SQUAWKABILLY_BLUE_PLUMAGE", "SQUAWKABILLY_YELLOW_PLUMAGE", "SQUAWKABILLY_WHITE_PLUMAGE" } },
  TATSUGIRI = { pick = 3, looks = { "TATSUGIRI_DROOPY", "TATSUGIRI_STRETCHY" } },   -- 0: Curly
  DUDUNSPARCE = { pick = 100, looks = { [99] = "DUDUNSPARCE_THREE_SEGMENT" } },
  MAUSHOLD = { pick = 100, looks = { [99] = "MAUSHOLD_FAMILY_OF_THREE" } },
  -- event looks, rare in the wild
  PICHU = { pick = 100, looks = { [99] = "PICHU_SPIKY_EARED" } },
  MAGEARNA = { pick = 50, looks = { [49] = "MAGEARNA_ORIGINAL" } },
  ZARUDE = { pick = 50, looks = { [49] = "ZARUDE_DADA" } },
  GIMMIGHOUL = { pick = 50, looks = { [49] = "GIMMIGHOUL_ROAMING" } },
  -- the Core under Minior's shell (MINIOR_RED is bucket 0)
  MINIOR = { pick = 7, battle = true, looks = { [0] = "MINIOR_RED",
    "MINIOR_ORANGE", "MINIOR_YELLOW", "MINIOR_GREEN", "MINIOR_BLUE", "MINIOR_INDIGO", "MINIOR_VIOLET" } },
}
