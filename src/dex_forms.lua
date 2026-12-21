-- The Pokedex FORMS page: every alternate form of a species this mod registers, each as its
-- (animated) dex picture with the form's name under it.
--
--   Ruby/Sapphire/Emerald  the entry's CANCEL tab reads FORMS on a species that has forms; A on
--                          it opens the page over the entry, A or B closes it (B on the entry
--                          still exits, as it always has)
--   FireRed/LeafGreen      a third data page after the size/area one: A on page 2 goes on to it,
--                          B steps back, A on it exits, up/down steps entries as on any page
--
-- The entry screens gate on code that is local to them, so src/dex_patch.lua patches those few
-- spots to ask the module-table functions set here (__formsAvailable, __formsOpen, __formsTab,
-- __page2Controls); the page itself is drawn from wraps of the screens' public draw. An entry
-- opened without being seen (src/dex_patch.lua's peek) never offers FORMS.
--
-- The top half (formsByDex, label, layout) is pure, for tests.

local DexForms = {}

-- { [baseDex] = { { id, form }, ... } } from the forms this mod registers, in slot order.
-- Alcremie's sweet toppings (ALCREMIE_LEMON_CREAM_RIBBON_SWEET, ALCREMIE_STAR_SWEET): 54 looks
-- the page leaves out, so its nine creams keep pictures big enough to see
function DexForms.topping(id)
  return type(id) == "string" and id:match("^ALCREMIE_.*_SWEET$") ~= nil
end

function DexForms.byDex(forms)
  local out = {}
  for _, r in ipairs(forms or {}) do
    local dex = tonumber(r.baseDex or r.dex)
    if dex and r.id and not DexForms.topping(r.id) then
      out[dex] = out[dex] or {}
      table.insert(out[dex], { id = r.id, form = r.form, slot = r.slot })
    end
  end
  return out
end

local WORDS = { ALOLA = "ALOLAN", GALAR = "GALARIAN", HISUI = "HISUIAN", PALDEA = "PALDEAN", ["10"] = "10%" }
local DROP = { STANDARD = true, MASK = true }

-- The name under a form's picture: its form, in words ("GALAR_STANDARD" -> "GALARIAN",
-- "WELLSPRING_MASK" -> "WELLSPRING", "RUBY_CREAM" -> "RUBY CREAM").
function DexForms.label(form)
  local words = {}
  for w in tostring(form.form or form.id or ""):gmatch("[^_]+") do
    if not DROP[w] then words[#words + 1] = WORDS[w] or w end
  end
  return table.concat(words, " ")
end

-- Where `n` pictures go inside `area` { x, y, w, h }: { size, cols, rows, cells = { { x, y,
-- cx, colW } } } -- (x, y) a picture's top-left, cx the centre of its column (for its name),
-- colW the room its name has. Pictures shrink as there are more: 64 px for 1-2, 48 for 3-4,
-- 32 for 5-15 (4 or 5 to a row), 24 beyond.
-- A second, greyer line under a name says how the form is reached ("GRACIDEA", "IN BATTLE":
-- src/forms/core.lua Forms.hints), where the pictures stay at least HINT_MIN px with it.
DexForms.NAME_H = 10
DexForms.HINT_H, DexForms.HINT_MIN = 8, 24
DexForms.HINT_INK = { 0.36, 0.38, 0.46, 1 }
function DexForms.layout(n, area, lines)
  local nameH = DexForms.NAME_H + ((lines or 1) > 1 and DexForms.HINT_H or 0)
  local size, cols
  if n <= 2 then size, cols = 64, math.max(1, n)
  elseif n <= 4 then size, cols = 48, n
  elseif n <= 8 then size, cols = 32, 4
  elseif n <= 15 then size, cols = 32, 5
  else size, cols = 24, 6 end
  local rows = math.max(1, math.ceil(n / cols))
  -- never taller than the page: shrink until every row and its names fit
  size = math.max(8, math.min(size, math.floor(area.h / rows) - nameH))
  local rowH = size + nameH
  local colW = math.floor(area.w / cols)
  local top = area.y + math.floor((area.h - rows * rowH) / 2)
  local cells = {}
  for i = 1, n do
    local r, c = math.floor((i - 1) / cols), (i - 1) % cols
    local inRow = math.min(cols, n - r * cols)            -- a short last row is centred
    local left = area.x + math.floor((area.w - inRow * colW) / 2)
    local cx = left + c * colW + math.floor(colW / 2)
    cells[i] = { x = cx - math.floor(size / 2), y = top + r * rowH, cx = cx, colW = colW }
  end
  return { size = size, cols = cols, rows = rows, cells = cells }
end

-- ------- drawing (LOVE)

local function shorten(FrlgFont, text, maxW, opts)
  if FrlgFont.measure(text, opts) <= maxW then return text end
  while #text > 1 and FrlgFont.measure(text .. ".", opts) > maxW do text = text:sub(1, -2) end
  return text .. "."
end

-- What drawGrid draws for one list of forms: the layout, each name and hint as shortened and
-- where it goes, the text options. Worked out once (the page draws every frame) and kept while the
-- forms, the area, the hints and the font are the same.
local plans = setmetatable({}, { __mode = "k" })
local function gridPlan(forms, area, colors, FrlgFont, hints, shortHints)
  local P = plans[forms]
  if P and P.ax == area.x and P.ay == area.y and P.aw == area.w and P.ah == area.h and P.colors == colors
      and P.font == FrlgFont and P.hints == hints and P.shortHints == shortHints and P.n == #forms then
    return P
  end
  local any = false
  for _, f in ipairs(forms) do if hints and hints[f.id] then any = true end end
  local L = any and DexForms.layout(#forms, area, 2) or nil
  if not L or L.size < DexForms.HINT_MIN then L, any = DexForms.layout(#forms, area), false end
  local small = { small = true, colors = colors }
  local grey = any and { small = true, colors = { fg = DexForms.HINT_INK, shadow = colors and colors.shadow } } or nil
  P = { ax = area.x, ay = area.y, aw = area.w, ah = area.h, colors = colors, font = FrlgFont, hints = hints,
    shortHints = shortHints, n = #forms, L = L, small = small, grey = grey,
    names = {}, nameX = {}, hintText = {}, hintX = {} }
  for i, f in ipairs(forms) do
    local c = L.cells[i]
    local name = shorten(FrlgFont, DexForms.label(f), c.colW - 2, small)
    local w = FrlgFont.measure(name, small)
    P.names[i], P.nameX[i] = name, c.cx - math.floor(w / 2)
    local hint = any and hints[f.id]
    if hint then
      -- (the short words where the column is too narrow for the full ones)
      local brief = shortHints and shortHints[f.id]
      if brief and FrlgFont.measure(hint, grey) > c.colW - 2 then hint = brief end
      hint = shorten(FrlgFont, hint, c.colW - 2, grey)
      local hw = FrlgFont.measure(hint, grey)
      P.hintText[i], P.hintX[i] = hint, c.cx - math.floor(hw / 2)
    end
  end
  plans[forms] = P
  return P
end

-- The pictures and names of `forms` inside `area`. artFor(id) -> { image } or nil.
function DexForms.drawGrid(forms, area, artFor, colors, require, hints, shortHints)
  local FrlgFont = require("src.ui.game3.frlg_font")
  local P = gridPlan(forms, area, colors, FrlgFont, hints, shortHints)
  local L, small, grey = P.L, P.small, P.grey
  for i, f in ipairs(forms) do
    local c = L.cells[i]
    local pic = artFor(f.id)
    if pic and pic.image then
      love.graphics.setColor(1, 1, 1, 1)
      love.graphics.draw(pic.image, c.x, c.y, 0, L.size / 64, L.size / 64)
    end
    FrlgFont.draw(P.names[i], P.nameX[i], c.y + L.size + 1, small)
    local hint = P.hintText[i]
    if hint then
      FrlgFont.draw(hint, P.hintX[i], c.y + L.size + DexForms.NAME_H, grey)
    end
  end
end

-- ------- FireRed / LeafGreen

local FRLG_TEXT = { fg = { 0, 0, 0, 1 }, shadow = { 230 / 255, 222 / 255, 197 / 255, 1 } }
local FRLG_SMALL = { small = true, colors = FRLG_TEXT }
local FRLG_PLAIN = { colors = FRLG_TEXT }
local FRLG_AREA = { x = 4, y = 32, w = 232, h = 110 }
local NO_FORMS = {}                                   -- (read only)
-- "No" and the number, as each page shows it: made once a number
local numberTexts = {}
local function numberText(fmt, nat)
  local byNat = numberTexts[fmt]
  if not byNat then byNat = {}; numberTexts[fmt] = byNat end
  local s = byNat[nat]
  if not s then s = string.format(fmt, nat); byNat[nat] = s end
  return s
end

local function installFrlg(st, require)
  local okP, Pokedex = pcall(require, "src.ui.game3.pokedex")
  if not (okP and type(Pokedex) == "table" and Pokedex.__nationalDexFrlgForms) then return end
  local Pokemon = require("src.core.game3.pokemon")
  local Dex = require("src.core.game3.dex")

  Pokedex.__nationalDexFormsState = st         -- the draw wrap reads the newest load's
  local function formsOf(sp)
    local cur = Pokedex.__nationalDexFormsState
    local ok, n = pcall(Pokemon.national, sp)
    return ok and cur.byDex[tonumber(n) or -1] or nil
  end
  Pokedex.__formsAvailable = function(sp)
    return formsOf(sp) ~= nil and Dex.isSeen(Pokedex._dex, sp) == true
  end
  -- page 2's hint when A goes on to FORMS: the cart's "A NEXT DATA" and "B PREVIOUS DATA" halves
  -- (asked every frame of page 2: joined once for the cart's two texts)
  local hintRomText, hintNext, hintPrev, hintOut
  Pokedex.__page2Controls = function(sp)
    if not Pokedex.__formsAvailable(sp) then return nil end
    hintRomText = hintRomText or require("src.core.game3.rom_text")
    local nextData = hintRomText.plain("gText_NextDataCancel")
    local prevData = hintRomText.plain("gText_CancelPreviousData")
    if nextData ~= hintNext or prevData ~= hintPrev then
      local a = nextData:find("{B_BUTTON}", 1, true)
      local b = prevData:find("{B_BUTTON}", 1, true)
      hintNext, hintPrev = nextData, prevData
      hintOut = (a and b) and (nextData:sub(1, a - 1) .. prevData:sub(b)) or nil
    end
    return hintOut
  end

  if Pokedex.__nationalDexFormsDraw then return end
  Pokedex.__nationalDexFormsDraw = true
  -- (the page, drawn every frame it is up: the modules looked up once, a named function for pcall)
  local Chrome, FrlgFont, RomText
  local function drawPage()
    Chrome = Chrome or require("src.ui.game3.pokedex_chrome")
    FrlgFont = FrlgFont or require("src.ui.game3.frlg_font")
    RomText = RomText or require("src.core.game3.rom_text")
    local sp = Pokedex._regSpecies or Pokedex.selectedSpecies
    Chrome.drawPaperBg()
    Chrome.drawHeader(RomText.plain("gText_PokemonListNoColor"), nil, 2)
    local nat = Pokemon.national(sp) or 0
    FrlgFont.draw(numberText("№%03d", nat), 8, 20, FRLG_SMALL)
    FrlgFont.draw(Pokemon.name(sp) or "", 40, 18, FRLG_PLAIN)
    local cur = Pokedex.__nationalDexFormsState
    DexForms.drawGrid(formsOf(sp) or NO_FORMS, FRLG_AREA, cur.artFor, FRLG_TEXT, require, cur.hints, cur.shortHints)
    Chrome.drawControlInfoLeft(RomText.plain("gText_Cry"), 8, 146)
    Chrome.drawControlInfo(RomText.plain("gText_CancelPreviousData"), 236, 146)
  end
  local original = Pokedex.draw
  Pokedex.draw = function(...)
    if not (Pokedex.open and Pokedex.screen == "data" and Pokedex.dataPage == 3) then
      return original(...)
    end
    local ok, err = pcall(drawPage)
    if not ok then
      Pokedex.dataPage = 2                 -- never leave the player on a page that cannot draw
      local log = Pokedex.__nationalDexFormsState.log
      if log and log.warn then log:warn("the FORMS page could not draw: %s", tostring(err)) end
      return original(...)
    end
  end
end

-- ------- Ruby / Sapphire / Emerald

local PANEL = { 248 / 255, 248 / 255, 240 / 255 }
local EDGE = { 140 / 255, 136 / 255, 120 / 255 }
local RSE_TEXT = { fg = { 64 / 255, 64 / 255, 64 / 255, 1 }, shadow = { 216 / 255, 216 / 255, 200 / 255, 1 } }
local RSE_PLAIN = { colors = RSE_TEXT }
local RSE_AREA = { x = 4, y = 38, w = 232, h = 118 }

-- Emerald's tab bar, as the cart draws it (graphics/pokedex/menu tiles, select_main tilemap):
-- 4 tabs of 7 tiles (56 px) from x = 8, 16 px tall, in palette bank 2 when selected and 4 when
-- not. AREA, CRY and SIZE share one body -- border 6, fill C, letters F with a D shadow one
-- pixel right and below -- while CANCEL has a red/pink body of its own. So FORMS is the AREA
-- body, label cleared, with FORMS lettered in the same strokes: R and S as the cart draws them,
-- F = its E without the foot, O = its C closed on the right, M drawn to match.
local TAB_X, TAB_W, TAB_H = 8 + 3 * 56, 56, 16

local TAB_BODY = {
  "77777777777777777777777777777777777777777777777777777777",
  "77777777777777777777777777777777777777777777777777777777",
  "77777766666666666666666666666666666666666666666666777777",
  "777776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC677777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "77776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC67777",
  "777776CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC677777",
  "77777766666666666666666666666666666666666666666666777777",
}

-- 5 x 9 strokes (rows 4-12 of the tab); "#" is a stroke pixel
local GLYPHS = {
  F = { "#####", "#....", "#....", "#....", "####.", "#....", "#....", "#....", "#...." },
  O = { ".###.", "#...#", "#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###." },
  R = { "####.", "#...#", "#...#", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#" },
  M = { "#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#", "#...#", "#...#" },
  S = { ".###.", "#...#", "#....", "#....", ".###.", "....#", "....#", "#...#", ".###." },
}

-- The FORMS tab as palette indices: rows of 56 numbers (0 = transparent). Pure.
function DexForms.formsTabIndices(word)
  word = word or "FORMS"
  local grid = {}
  for y = 1, TAB_H do
    grid[y] = {}
    local row = TAB_BODY[y]
    for x = 1, TAB_W do grid[y][x] = tonumber(row:sub(x, x), 16) end
  end
  local width = #word * 6 - 1
  local left = math.floor((TAB_W - width) / 2)          -- 0-based column of the first stroke
  local strokes = {}
  for i = 1, #word do
    local g = GLYPHS[word:sub(i, i)]
    for r = 1, #g do
      for c = 1, 5 do
        if g[r]:sub(c, c) == "#" then
          strokes[(4 + r - 1) * 100 + left + (i - 1) * 6 + c - 1] = true
        end
      end
    end
  end
  local function at(x, y) return strokes[y * 100 + x] end
  for y = 4, 13 do
    for x = 6, TAB_W - 7 do
      if at(x, y) then
        grid[y + 1][x + 1] = 0xF
      elseif at(x - 1, y) or at(x, y - 1) or at(x - 1, y - 1) then
        grid[y + 1][x + 1] = 0xD
      end
    end
  end
  return grid
end

local tabImages = {}

-- The bar image with its 4th tab (CANCEL) replaced by FORMS, coloured from the bar's own
-- palette (`pal`, the engine's 256-entry BGR555 table) in the bank the cart would use.
local function formsTab(img, selected, pal, require)
  local Gfx = require("src.ui.game3.rse.pokedex_gfx")
  local bank = selected == 3 and 2 or 4
  local sig = { bank }
  for v = 0, 15 do sig[#sig + 1] = pal[bank * 16 + v] or 0 end
  sig = table.concat(sig, ",")
  local tab = tabImages[sig]
  if not tab then
    local grid = DexForms.formsTabIndices()
    local data = love.image.newImageData(TAB_W, TAB_H)
    for y = 1, TAB_H do
      for x = 1, TAB_W do
        local v = grid[y][x]
        if v ~= 0 then
          local r, g, b = Gfx.rgb8(pal[bank * 16 + v] or 0)
          data:setPixel(x - 1, y - 1, r, g, b, 1)
        end
      end
    end
    tab = love.graphics.newImage(data)
    tab:setFilter("nearest", "nearest")
    tabImages[sig] = tab
  end
  local w, h = img:getDimensions()
  local canvas = love.graphics.newCanvas(w, h)
  canvas:setFilter("nearest", "nearest")
  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.origin()
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(img, 0, 0)
  love.graphics.setBlendMode("replace")
  love.graphics.draw(tab, TAB_X, 0)
  love.graphics.pop()
  return canvas
end

local function installRse(st, require)
  local okR, live = pcall(require, "src.ui.game3.rse.pokedex")
  if not (okR and type(live) == "table" and live.__nationalDexRseForms) then return end
  local Pokedex = live.__nationalDexCopy or live      -- the copy's functions read their own table
  local Pokemon = require("src.core.game3.pokemon")

  Pokedex.__nationalDexFormsState = st
  local function formsFor(s)
    if type(s) ~= "table" or type(s.info) ~= "table" or s.peeking then return nil end
    return Pokedex.__nationalDexFormsState.byDex[tonumber(s.info.dexNum) or -1]
  end
  Pokedex.__formsTab = function(s, img, submenu, selected, pal)
    if submenu or type(pal) ~= "table" or not formsFor(s) then return nil end
    local ok, out = pcall(formsTab, img, selected, pal, require)
    return ok and out or nil
  end
  Pokedex.__formsOpen = function(s)
    local forms = formsFor(s)
    if not forms then return false end
    s.nationalDexForms = forms
    s.fn = "nationalDexForms"
    return true
  end
  local tasks = Pokedex.tasks or live.tasks
  if type(tasks) == "table" then
    tasks.nationalDexForms = function(s, inp)
      local new = inp and inp.new or {}
      if new.a or new.b then
        s.nationalDexForms = nil
        s.fn = "infoInput"
      end
    end
  end

  if Pokedex.__nationalDexFormsDraw then return end
  Pokedex.__nationalDexFormsDraw = true
  -- (the page, drawn every frame it is up: the font looked up once, the heading made once a
  -- Pokemon, a named function for pcall)
  local FrlgFont
  local headNat, headName, headText
  local function drawPage(s)
    love.graphics.setColor(EDGE[1], EDGE[2], EDGE[3], 1)
    love.graphics.rectangle("fill", 0, 16, 240, 144)
    love.graphics.setColor(PANEL[1], PANEL[2], PANEL[3], 1)
    love.graphics.rectangle("fill", 2, 18, 236, 140)
    FrlgFont = FrlgFont or require("src.ui.game3.frlg_font")
    local nat = tonumber(s.info.dexNum) or 0
    local sp = Pokedex.speciesOf and Pokedex.speciesOf(nat) or nat
    local name = Pokemon.name(sp) or ""
    if nat ~= headNat or name ~= headName then
      headNat, headName, headText = nat, name, string.format("No%03d  %s", nat, name)
    end
    FrlgFont.draw(headText, 8, 22, RSE_PLAIN)
    local cur = Pokedex.__nationalDexFormsState
    DexForms.drawGrid(s.nationalDexForms, RSE_AREA, cur.artFor, RSE_TEXT, require, cur.hints, cur.shortHints)
  end
  local original = Pokedex.draw
  Pokedex.draw = function(s, ...)
    local out = original(s, ...)
    local PAGE = Pokedex.PAGE
    local info = nil
    if PAGE then info = PAGE.INFO end
    if type(s) == "table" and s.nationalDexForms and s.page == info then
      -- (the push and the pop outside the pcall: an error mid-draw still pops)
      love.graphics.push("all")
      local ok, err = pcall(drawPage, s)
      love.graphics.pop()
      if not ok then
        s.nationalDexForms = nil
        if s.fn == "nationalDexForms" then s.fn = "infoInput" end
        local log = Pokedex.__nationalDexFormsState.log
        if log and log.warn then log:warn("the FORMS page could not draw: %s", tostring(err)) end
      end
    end
    return out
  end
end

-- st: { byDex, artFor(id) -> picture, log, hints = { [form id] = words } | nil, shortHints (the
-- same for a narrow column) }. Installed after src/dex_patch.lua.
function DexForms.install(st, require)
  require = require or _G.require
  installFrlg(st, require)
  installRse(st, require)
end

return DexForms
