-- What the summary screens show of the parity systems (src/gen12/mech/traits.lua, abilities.lua,
-- held_red.lua):
--   Red   a third page after the moves: the first page's header (picture, name, level, HP),
--         then NATURE, ABILITY, ITEM (held), SP.DEF and gender in place of the stats box. A and B
--         step through it as through the other two (SummaryMenu.update / draw wrapped once a
--         process). The first page's SPECIAL is labelled SP.ATK, which it is now.
--   Gold  the nature and ability under OT on the third page (the stats page), whose left column
--         has four free rows (SummaryMenu.drawPanel wrapped once a process).
-- Both show a line about the Pokemon's form when there is one (hub.note(mon, short), set by
-- src/gen12/main.lua once the form changes are in): a form that ends by itself, a fused Pokemon.
-- And its Tera Type (opts.tera(mon) -> a type name, nil while Terastallizing is off): TERA and
-- the type's badge (src/gen12/type_badges.lua), Red beside SP.DEF, Gold beside IDNo.

local Summary = {}

-- opts: { require, generation, core, data = fn() -> game data, tera = fn(mon) -> type | nil,
--   badges = src/gen12/type_badges.lua, glyphs = src/type_badges.lua }
function Summary.install(opts)
  local require, gen, core = opts.require, opts.generation, opts.core
  local Font = require("src.render.Font")
  local Strings = require("src.core.Strings")
  -- the Tera Type: worked out once a screen and Pokemon (a shard used since shows the next time the
  -- screen opens); its badge made once a type (Stellar: the Tera jewel)
  local teraScreen, teraMon, teraType = nil, nil, nil
  local teraBadges = {}
  local function teraOf(screen, mon)
    if screen ~= teraScreen or mon ~= teraMon then
      teraScreen, teraMon, teraType = screen, mon, nil
      if opts.tera then
        local ok, t = pcall(opts.tera, mon)
        teraType = ok and type(t) == "string" and t or nil
      end
    end
    return teraType
  end
  local function teraBadge(t)
    local img = teraBadges[t]
    if img == nil then
      img = false
      local B = opts.badges
      if B and opts.glyphs and love and love.image and love.image.newImageData then
        local id = B.idOf(t)
        if id == nil then id = "tera" end
        local ok, d = pcall(B.imageData, opts.glyphs, id)
        if ok and d then
          local okI, im = pcall(love.graphics.newImage, d)
          if okI and im then im:setFilter("nearest", "nearest"); img = im end
        end
      end
      teraBadges[t] = img
    end
    return img or nil
  end
  -- TERA at (x, y), the badge after it
  local function drawTera(screen, mon, x, y)
    local t = teraOf(screen, mon)
    if not t then return end
    local g = love.graphics
    g.setColor(0, 0, 0, 1)
    Font.draw(Strings("TERA"), x, y)
    local img = teraBadge(t)
    if img then
      g.setColor(1, 1, 1, 1)
      g.draw(img, x + 34, y - 1)
      g.setColor(0, 0, 0, 1)
    end
  end
  -- the traits as exports.traitsOf reads them (src/gen12/traits_api.lua)
  local Tr = opts.traits
  local natureOf, genderOf = Tr.nature, Tr.gender
  local function abilityOf(data, mon)
    local id = Tr.ability(data, mon)
    return id and core.abilityName(id) or nil
  end
  -- the screens draw every frame: what they print is worked out once per value (no string, table
  -- or closure made a frame)
  local spdText = {}                     -- Sp. Def -> "%3d"
  local function spdOf(n)
    local s = spdText[n]
    if not s then s = ("%3d"):format(n); spdText[n] = s end
    return s
  end
  local splits = {}                      -- a long ability name -> { first line, rest } (Gold)
  local function splitOf(name)
    local s = splits[name]
    if not s then
      s = { name, false }
      if #name > 9 then
        local cut = name:sub(1, 10):match("^.*() ")
        if cut and cut > 1 then s[1], s[2] = name:sub(1, cut - 1), name:sub(cut + 1) end
      end
      splits[name] = s
    end
    return s[1], s[2] or nil
  end

  if gen == 1 then
    local SummaryMenu = require("src.ui.SummaryMenu")
    local hub = SummaryMenu.__ndxInfo
    if not hub then
      hub = {}
      SummaryMenu.__ndxInfo = hub
      local update, draw = SummaryMenu.update, SummaryMenu.draw
      SummaryMenu.update = function(self, dt, ...)
        local input = self.game and self.game.input
        if hub.on and not self.closing and not (self.whiteHold and self.whiteHold > 0) and self.page == 2
            and input and (input:wasPressed("a") or input:wasPressed("b")) then
          self.page = 3
          return
        end
        return update(self, dt, ...)
      end
      SummaryMenu.draw = function(self, ...)
        if self.page == 1 and hub.on and hub.relabel then
          local a, b = draw(self, ...)
          pcall(hub.relabel, self)
          return a, b
        end
        if self.page ~= 3 or not hub.on then return draw(self, ...) end
        self.page = 1
        local ok, err = pcall(draw, self, ...)
        self.page = 3
        if not ok then error(err, 0) end
        pcall(hub.drawInfo, self)
      end
    end
    -- the battle boxes: the gender sign after the level, as Gold prints it
    local BattleState = require("src.battle.BattleState")
    local bHub = BattleState.__ndxGender
    if not bHub then
      bHub = {}
      BattleState.__ndxGender = bHub
      local drawHUDs = BattleState.drawHUDs
      BattleState.drawHUDs = function(self, slide, ...)
        local a, b = drawHUDs(self, slide, ...)
        if bHub.draw and (slide or 0) == 0 then pcall(bHub.draw, self) end
        return a, b
      end
    end
    bHub.draw = function(self)
      if self.fieldCleared or not self:statusHUDVisible() then return end
      local data = self.data
      love.graphics.setColor(0, 0, 0, 1)
      local e, p = self.enemy, self.player
      if e and e.mon and not e.fainted and not self.showEnemyTrainer and not self.enemySendingOut
          and not self.enemyHudPending and not e.shownStatus then
        local g = genderOf(data, e.mon)
        if g then Font.draw(g == "F" and "♀" or "♂", 40 + 8 * #tostring(e.mon.level or 1), 8) end
      end
      if p and p.mon and not p.fainted and not self.showPlayerBack and not p.shownStatus
          and not (self.safari or self.demo) then
        local g = genderOf(data, p.mon)
        if g then Font.draw(g == "F" and "♀" or "♂", 120 + 8 * #tostring(p.mon.level or 1), 64) end
      end
    end
    hub.on = true
    -- its form's line, if any: hub.note is set later (src/gen12/main.lua, once the form changes are in)
    local function noteOf(mon, short) return hub.note and hub.note(mon, short) end
    -- the first page: SPECIAL is the Sp. Atk now, and a shiny Pokemon has a star under its picture
    hub.relabel = function(self)
      local g = love.graphics
      if core.spDefOf then
        g.setColor(1, 1, 1, 1)
        g.rectangle("fill", 8, 120, 56, 8)
        g.setColor(0, 0, 0, 1)
        Font.draw(Strings("SP.ATK"), 8, 120)
      end
      if opts.shiny and opts.shiny(self.mon) then
        g.setColor(0, 0, 0, 1)
        local x, y = 60, 48
        g.rectangle("fill", x - 3, y, 7, 1)
        g.rectangle("fill", x, y - 3, 1, 7)
        g.rectangle("fill", x - 1, y - 1, 3, 3)
      end
    end
    hub.drawInfo = function(self)
      local mon, data = self.mon, self.game.data
      local g = love.graphics
      g.setColor(1, 1, 1, 1)
      g.rectangle("fill", 0, 64, 160, 80)
      g.setColor(0, 0, 0, 1)
      local held = mon.extra and mon.extra.national_dex_gen3 and mon.extra.national_dex_gen3.item
      local itemDef = held and data.items[held]
      local gender = genderOf(data, mon)
      Font.draw(Strings("NATURE/"), 8, 72)
      Font.draw(natureOf(mon) or "-", 72, 72)
      Font.draw(Strings("ABILITY/"), 8, 84)
      Font.draw(abilityOf(data, mon) or "-", 24, 92)
      Font.draw(Strings("ITEM/"), 8, 104)
      Font.draw(itemDef and itemDef.name or (held and tostring(held)) or Strings("NONE"), 24, 112)
      local spd = core.traits and core.traits.spDef and core.traits.spDef(mon, data)
      if spd then
        Font.draw(Strings("SP.DEF"), 8, 124)
        Font.draw(spdOf(spd), 72, 124)
      end
      if gender then Font.draw(gender == "F" and "♀" or "♂", 144, 72) end
      drawTera(self, mon, 112, 124)
      -- (its form: "5 DAYS LEFT", "WITH RESHIRAM"; src/forms/core.lua F.noteText)
      local okN, note = pcall(noteOf, mon)
      if okN and note then Font.draw(note, 8, 136) end
    end
    return hub
  end

  local SummaryMenu = require("src.ui.gen2.SummaryMenu")
  local hub = SummaryMenu.__ndxInfo
  if not hub then
    hub = {}
    SummaryMenu.__ndxInfo = hub
    -- both draw and drawWidescreen paint through drawPanel
    local drawPanel = SummaryMenu.drawPanel
    SummaryMenu.drawPanel = function(self, ...)
      local a, b = drawPanel(self, ...)
      if hub.on and self.page == 3 then pcall(hub.drawInfo, self) end
      return a, b
    end
  end
  hub.on = true
  local function noteOf(mon, short) return hub.note and hub.note(mon, short) end
  hub.drawInfo = function(self)
    local party = self.party
    local mon = self.mon or (party and party[self.index or 1])
    local game = self.game
    local data = (game and game.data) or (opts.data and opts.data())
    if not (mon and data and mon.species) or mon.isEgg then return end
    love.graphics.setColor(0, 0, 0, 1)
    -- (its form's line takes the last row: the nature and ability move up one, under the OT)
    local okN, note = pcall(noteOf, mon, true)
    note = okN and note or nil
    local y = note and 112 or 120
    Font.draw(natureOf(mon) or "-", 0, y)
    local first, rest = splitOf(abilityOf(data, mon) or "-")
    Font.draw(first, 0, y + 8)
    if rest then Font.draw(rest, 8, y + 16) end
    if note then Font.draw(note, 0, 136) end
    drawTera(self, mon, 32, 80)
  end
  return hub
end

return Summary
