-- Test stub for a translation mod (github.com/thibautbus/gen1recomp-translation-mod-generator):
-- its Gen 3 mods rename the game's species, moves and items with registry patches of `name`,
-- exactly these calls. The names are the official French ones, and Japanese for the three that
-- French keeps (the generator publishes Japanese too).
return function(mod)
  local species = { CHARIZARD = "DRACAUFEU", VENUSAUR = "FLORIZARRE", BLASTOISE = "TORTANK",
    GENGAR = "ECTOPLASMA", GYARADOS = "LEVIATOR", KYOGRE = "\u{30AB}\u{30A4}\u{30AA}\u{30FC}\u{30AC}",
    GROUDON = "\u{30B0}\u{30E9}\u{30FC}\u{30C9}\u{30F3}", PIKACHU = "\u{30D4}\u{30AB}\u{30C1}\u{30E5}\u{30A6}" }
  for id, value in pairs(species) do mod.content.pokemon:patch(id, { name = value }) end
  mod.content.moves:patch("TACKLE", { name = "CHARGE" })
  mod.content.items:patch("POTION", { name = "POTION" })
end
