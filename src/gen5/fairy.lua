-- Room for the Fairy type on Black and White, whose engine has 17 types and takes no new one: its number,
-- name, icon and the colour of its move buttons. src/gen4/fairy.lua does the rest through the registries
-- (matchups, and who and what became Fairy), which only need the type to have a number.
--
-- An icon is file 34 + the type of the common archive, in 16 colours chosen by a list that ends at Dark.
-- Fairy's is a file of our own in 256 colours, which that list doesn't touch: 51, Hoenn's "Cool", which
-- nothing in Unova shows.
local Fairy = { NUMBER = 17 }
local floor = math.floor

local COMMON, BATTLE, NAMES = "a/0/8/3", "a/0/1/1", 199
local ICON, PALETTE = 34 + Fairy.NUMBER, 33
-- the Pokedex search's words, and a line of them past its own for ours
local SEARCH, LINE = 277, 0x1000
-- two places of that palette the game leaves empty (magenta), and its own shadow and white
local FILL, EDGE, SHADOW, WHITE = 40, 41, 46, 47
local COLOURS = { [FILL] = { 29, 18, 28 }, [EDGE] = { 19, 9, 18 } }
-- palettes of the battle archive: the plain button, Psychic's, and ours past its own
local PLAIN, PSYCHIC, PINK = 193, 199, 0x1000

local LETTERS = {
  { "ffff", "f...", "f...", "fff.", "f...", "f...", "f..." },
  { ".ff.", "f..f", "f..f", "ffff", "f..f", "f..f", "f..f" },
  { "f", "f", "f", "f", "f", "f", "f" },
  { "fff.", "f..f", "f..f", "fff.", "f.f.", "f..f", "f..f" },
  { "f...f", "f...f", ".f.f.", ".f.f.", "..f..", "..f..", "..f.." },
}

-- the icon, 32 x 16, as the game draws its own: a framed box with white letters and their shadow
local function icon()
  local white = {}
  local left = 5
  for _, rows in ipairs(LETTERS) do
    for y, row in ipairs(rows) do
      for x = 1, #row do if row:sub(x, x) == "f" then white[(y + 3) * 32 + left + x - 1] = true end end
    end
    left = left + #rows[1] + 1
  end
  return function(x, y)
    local at = y * 32 + x
    if y < 2 or y > 13 then return 0
    elseif white[at] then return WHITE
    elseif y == 2 or y == 13 or x == 0 or x == 31 then return EDGE
    elseif white[at - 1] or white[at - 32] or white[at - 33] then return SHADOW end
    return FILL
  end
end

local function u16(n) return string.char(n % 256, floor(n / 256) % 256) end

-- A palette file with some colours changed: change(index, r, g, b) -> r, g, b in 0-31, or nil to leave it.
function Fairy.recolour(bytes, change)
  local at = bytes:find("TTLP", 1, true)
  if not at then error("no palette", 0) end
  local out, first = { bytes:sub(1, at + 23) }, at + 24
  for i = 0, floor((#bytes - first + 1) / 2) - 1 do
    local lo, hi = bytes:byte(first + 2 * i, first + 2 * i + 1)
    local value = lo + 256 * hi
    local r, g, b = change(i, value % 32, floor(value / 32) % 32, floor(value / 1024) % 32)
    out[#out + 1] = u16(r and r + 32 * g + 1024 * b or value)
  end
  return table.concat(out)
end

-- Psychic's colours, turned from red pink to purple pink; its greys stay
local function pink(_, r, g, b)
  if math.max(r, g, b) - math.min(r, g, b) < 5 then return r, g, b end
  return floor(r * 0.9), math.min(31, floor(g * 1.15 + 1)), math.min(31, floor(b * 1.3 + 2))
end

-- opts: game, require, tiles (dot(x, y), width, height -> a tile file). Returns a function that ends it,
-- or nil where the engine has the type already.
function Fairy.open(opts)
  local require, cart = opts.require, opts.game.cart
  local Records = require("src.world.game5.Records")
  if Records.types[Fairy.NUMBER] then return nil end
  local Lz = require("src.import.gen5.Lz")
  local Controls, Panel = require("src.core.game5.battle.Controls"), require("src.core.game5.battle.BattlePanel")
  local function put(path, index, bytes)
    cart.edits = cart.edits or {}
    cart.edits[path] = cart.edits[path] or {}
    cart.edits[path][index] = bytes
  end
  Records.types[Fairy.NUMBER] = "FAIRY"
  cart.words = cart.words or {}
  cart.words[NAMES] = cart.words[NAMES] or {}
  cart.words[NAMES][Fairy.NUMBER] = "Fairy"
  cart.words[SEARCH] = cart.words[SEARCH] or {}
  cart.words[SEARCH][LINE] = "Fairy"
  put(COMMON, ICON, opts.tiles(icon(), 32, 16))
  put(COMMON, PALETTE, Fairy.recolour(Lz.decode(cart:member(COMMON, PALETTE)), function(i)
    if COLOURS[i] then return unpack(COLOURS[i]) end
  end))

  put(BATTLE, PINK, Fairy.recolour(Lz.decode(cart:member(BATTLE, PSYCHIC)), pink))

  -- ------- the buttons of the moves: an unknown type has the plain button of an empty place
  local hub = Controls.__ndxFairy
  if not hub then
    hub = {}
    Controls.__ndxFairy = hub
    local movePanel, moves, move = Controls.movePanel, Controls.moves, Panel.move
    if not (movePanel and moves and move) then error("the move buttons have changed", 0) end
    function Controls:movePanel(kind)
      if kind ~= Fairy.NUMBER or not hub.on then return movePanel(self, kind) end
      if not self.ndxFairy then
        -- made as the plain one is, while that has our colours
        local files, plain = self.cart.edits[BATTLE], self.panels[PLAIN]
        local file = files[PLAIN]
        files[PLAIN], self.panels[PLAIN] = files[PINK], nil
        local ok, panel = pcall(movePanel, self, kind)
        files[PLAIN], self.panels[PLAIN] = file, plain
        if not ok then error(panel, 0) end
        self.ndxFairy = panel
      end
      return self.ndxFairy
    end
    -- on one screen the button is told its palette only: the n-th one drawn is the n-th move's
    function Controls:moves(b, dual)
      hub.battle, hub.place = b, 0
      local ok, err = pcall(moves, self, b, dual)
      hub.battle = nil
      if not ok then error(err, 0) end
    end
    function Panel.move(ctrl, x, y, id, width)
      local b = hub.battle
      if b then
        hub.place = hub.place + 1
        local own = b.hero and b.hero.moves[hub.place]
        if hub.on and id == PLAIN and own and b:move(own.id).kind == Fairy.NUMBER then id = PINK end
      end
      return move(ctrl, x, y, id, width)
    end
  end
  -- ------- the Pokedex search: its list of types is seen only while it is open. It is told of one more,
  -- whose name it looks up from the first line on, as in its other lists.
  local Search = require("src.core.game5.menu.DexSearch")
  if not hub.search then
    local update = Search.update
    if not update then error("the Pokedex search has changed", 0) end
    function Search.update(g)
      update(g)
      local list = hub.on and g.dex and g.dex.list
      local kind = list and list.kind
      if kind and kind.field == "type1" and kind.count == Fairy.NUMBER then
        kind.count, kind.first, hub.search = Fairy.NUMBER + 1, LINE - Fairy.NUMBER, kind
      end
    end
    hub.search = {}
  end
  hub.on = true
  return function()
    if hub.search.count then hub.search.count, hub.search.first = Fairy.NUMBER, nil end
    if Records.types[Fairy.NUMBER] == "FAIRY" then Records.types[Fairy.NUMBER] = nil end
    hub.on = nil
  end
end

return Fairy
