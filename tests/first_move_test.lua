-- Every species and form knows a move at level 1, on FireRed to Emerald (data/species) and
-- Red to Crystal (data/gen12). The Gen 3 battle builds a wild Pokemon's moves from its
-- learnset and stops the game on none ("species 803 has no moves at level 3": Scarlet /
-- Violet's Crabrawler starts at Rock Smash 5; tools/build_species.py with_first_move).
-- Engine-free; run from the gen1recomp root or the mod folder:
--   luajit mods/national_dex_gen3/tests/first_move_test.lua
local here = (arg and arg[0] or ""):match("^(.*)[/\\]tests[/\\][^/\\]+$") or "."

local failures, checked = 0, 0

local function check(where, rec)
  checked = checked + 1
  local first = math.huge
  for _, row in ipairs(rec.learnset or {}) do
    first = math.min(first, row[1])
  end
  if first > 1 then
    failures = failures + 1
    print(string.format("FAIL %s %s (slot %s): first move at level %s",
      where, tostring(rec.id or rec.name), tostring(rec.slot), tostring(first)))
  end
end

local function shards(dir, where)
  local index = dofile(here .. "/" .. dir .. "/index.lua")
  local seen = 0
  for i = 1, 99 do
    local path = string.format("%s/%s/%03d.lua", here, dir, i)
    local f = io.open(path, "r")
    if not f then break end
    f:close()
    local shard = dofile(path)
    for _, rec in ipairs(shard.species or shard) do
      check(where, rec)
      seen = seen + 1
    end
  end
  local want = type(index) == "table" and (index.count or index.total) or nil
  if want and seen ~= want then
    failures = failures + 1
    print(string.format("FAIL %s: read %d species, index says %d", where, seen, want))
  end
end

shards("data/species", "Gen 3")
shards("data/gen12/species", "Gen 1/2")
for _, set in ipairs({ { "data/species/forms.lua", "Gen 3 form" }, { "data/gen12/forms.lua", "Gen 1/2 form" } }) do
  local forms = dofile(here .. "/" .. set[1])
  for _, rec in ipairs(forms.forms or forms) do check(set[2], rec) end
end

print(string.format("%d checked, %d failures", checked, failures))
if failures > 0 then os.exit(1) end
