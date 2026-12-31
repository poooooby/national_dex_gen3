-- The Fairy type on HeartGold / SoulSilver, through the engine's type_chart registry: the type, today's
-- matchups (Steel no longer resists Ghost and Dark, as this mod has it on the other games), and the
-- cartridge's own Pokemon and moves that became Fairy. Our own records name it themselves.
local Fairy = { INDEX = 18, ICON = "assets/types/fairy.png" }

-- opts: content (mod.content), ids (the engine's names), data (data/types.lua), last (the cartridge's last
-- species), path (this mod's folder), known (the type has its number), log. Returns the type's number, or nil when the engine has no room for it.
function Fairy.install(opts)
  local chart, ids, data, log = opts.content.type_chart, opts.ids, opts.data, opts.log
  -- (on Black the type is there already: src/gen5/fairy.lua)
  local ok, done, why = true, opts.known, nil
  if not opts.known then ok, done, why = pcall(chart.register, chart, "FAIRY", { name = "FAIRY", index = Fairy.INDEX, icon = opts.path .. "/" .. Fairy.ICON }) end
  if not (ok and done) then
    log:warn("Gen 4 beta: no Fairy type: %s", tostring(ok and why or done))
    return nil
  end
  local refused = 0
  local function try(registry, verb, id, record)
    local fine, result, reason = pcall(registry[verb], registry, id, record)
    if fine and result then return end
    refused = refused + 1
    if refused <= 3 then log:warn("Gen 4 beta: Fairy, %s: %s", id, tostring(fine and reason or result)) end
  end
  for target, multiplier in pairs(data.offense) do
    try(chart, "register", "FAIRY>" .. target, { multiplier = multiplier })
  end
  for source, multiplier in pairs(data.defense) do
    try(chart, "register", source .. ">FAIRY", { multiplier = multiplier })
  end
  for _, source in ipairs({ "GHOST", "DARK" }) do try(chart, "patch", source .. ">STEEL", { multiplier = 10 }) end
  for dex, types in pairs(data.species) do
    if dex <= opts.last then try(opts.content.pokemon, "patch", ids:name("species", dex), { types = types }) end
  end
  for _, id in ipairs(data.moves) do try(opts.content.moves, "patch", id, { type = "FAIRY" }) end
  return Fairy.INDEX
end

return Fairy
