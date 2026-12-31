-- Black and White's own row for src/gen4/species.lua: file numbers, text banks and limits.
local floor = math.floor
local function u16(n) return string.char(n % 256, floor(n / 256) % 256) end

local Cartridge = {
  last = 649, personal = "a/0/1/6", learnsets = "a/0/1/8", names = 70, abilityNames = 182, abilities = 164,
  hidden = true, sizes = true, mixedCase = true, baseExp = 65535, width = 216,
  -- Origin Dialga, Therian Landorus, White-Striped Basculin and the like are newer: only these are its own
  ownForms = { [386] = true, [412] = true, [413] = true, [422] = true, [423] = true, [479] = true,
    [487] = true, [492] = true, [493] = true, [585] = true, [586] = true, [649] = true },
}

-- the moves of its 101 machines, in the order a species' bits have
function Cartridge.machines(cart)
  local bytes, out = cart:member("menu_tables", 1), {}
  for i = 1, 202, 2 do out[#out + 1] = bytes:byte(i) + 256 * bytes:byte(i + 1) end
  return out
end

-- level-up rows: the move, then the level
function Cartridge.decode(bytes)
  local rows = {}
  for i = 1, #bytes - 3, 4 do
    local a, b, c, d = bytes:byte(i, i + 3)
    if a + 256 * b == 65535 then break end
    rows[#rows + 1] = { level = c + 256 * d, move = a + 256 * b }
  end
  return rows
end
function Cartridge.encode(rows)
  local out = {}
  for _, row in ipairs(rows) do out[#out + 1] = u16(row.move) .. u16(row.level) end
  out[#out + 1] = u16(65535) .. u16(65535)
  return table.concat(out)
end

-- An evolution that asks for a newer move also takes one the cartridge has: Rage for Rage Fist, as on Red
-- to Crystal, and Psybeam / Take Down for Twin Beam / Hyper Drill (tools/form_list.py's own stand-ins).
local MOVES = { [889] = 99, [888] = 60, [887] = 36 }
local function known(list)
  local out = {}
  for _, n in ipairs(type(list) == "table" and list or { list }) do
    out[#out + 1] = n
    out[#out + 1] = MOVES[n]
  end
  return out
end
function Cartridge.when(when)
  if not (when and (when.knows or when.uses)) then return when end
  local out = {}
  for key, value in pairs(when) do out[key] = value end
  out.knows = when.knows and known(when.knows)
  out.uses = when.uses and { move = known(when.uses.move), count = when.uses.count }
  return out
end

return Cartridge
