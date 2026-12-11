-- Honey used from the Bag on Red / Blue / Yellow and Gold / Silver / Crystal (the item itself is a
-- held item of data/held_items.lua, registered by src/held/gen12.lua; Honey Gather is
-- src/gen12/mech/abilities_more.lua's). Outside a battle it works as the Sweet Scent field move:
-- the Bag closes, the item's line ("<PLAYER> used HONEY!"), and a wild Pokemon comes out where
-- they live (grass, water while surfing, caves), the game's "nothing here" elsewhere. One is used.
--   Gold   the game's own Sweet Scent ending, World:sweetScentEncounter (its gates, swarms,
--          roamers and Bug-Catching Contest), the Pack's own exit and _ItemUsedText.
--   Red    which has no Sweet Scent: the encounter a step there would roll, sure to find one (the
--          map's rate set aside), through OverworldState:rollEncounter (the encounter hooks see
--          it as a step's) and the step's own battle start.
-- In a battle it does nothing (the game's own answer).
local Honey = {}

Honey.ID = "HONEY"
-- Red's line when nothing lives here (Gold's own is _SweetScentNothingText)
Honey.NOTHING = "Looks like there's\nnothing here..."

local function req(require, name)
  local ok, m = pcall(require, name)
  return ok and type(m) == "table" and m or nil
end

-- Red: "<PLAYER> used\n<ITEM>!" as the game words a Repel (ItemUseText001 / 002)
local function usedLine(data, save, name)
  local text = data and data.text
  local a, b = text and text._ItemUseText001, text and text._ItemUseText002
  if type(a) ~= "string" or type(b) ~= "string" then return name .. " was used!" end
  local user = (save and save.player and save.player.name) or "RED"
  a = a:gsub("{DONE}$", ""):gsub("{PLAYER}", function() return user end)
  b = b:gsub("{DONE}$", ""):gsub("{RAM:wStringBuffer}", function() return name end)
  return a .. "\n" .. b
end

-- Red: the encounter a step on this cell would roll, sure to find one -> { species, level } | nil
function Honey.redRoll(ow, data)
  local p, map = ow.player, ow.map
  if not (p and map) then return nil end
  local encDef = data.encounters and data.encounters[map.id]
  local function sure(t)
    if type(t) ~= "table" or not t.rate or t.rate <= 0 then return nil end
    return { grass = setmetatable({ rate = 256 }, { __index = t }) }
  end
  if map:isGrassCell(p.cellX, p.cellY) then
    local def = sure(encDef and encDef.grass)
    return def and ow:rollEncounter(def, "grass")
  elseif p.surfing and map:isWaterCell(p.cellX, p.cellY) then
    local def = sure(encDef and encDef.water)
    return def and ow:rollEncounter(def, "water")
  elseif ow.rollsIndoorEncounters and ow.rollsIndoorEncounters(map.def, data.field and data.field.indoorEncounters) then
    local def = sure(encDef and encDef.grass)
    return def and ow:rollEncounter(def, "indoor")
  end
  return nil
end

local function useRed(require, game, list)
  local ow = game and game.overworld
  local Bag, TextBox = req(require, "src.inventory.Bag"), req(require, "src.render.TextBox")
  local BattleState = req(require, "src.battle.BattleState")
  if not (ow and ow.rollEncounter and Bag and TextBox and BattleState and game.stack) then return false end
  local data, save = game.data, game.save
  local def = data.items and data.items[Honey.ID]
  local line = usedLine(data, save, (def and def.name) or Honey.ID)
  if list then
    list:close()
    if list.closeStartMenu then list.closeStartMenu() end
  end
  Bag.remove(save, Honey.ID, 1, data)
  game.stack:push(TextBox.new(game, line, function()
    local enc = Honey.redRoll(ow, data)
    if not enc then
      game.stack:push(TextBox.new(game, Honey.NOTHING))
      return
    end
    local battle = BattleState.newWild(game, enc.species, enc.level)
    battle.checkpointOrigin = { kind = "wild_encounter", map = ow.map.id }
    -- (as a step's battle there would be: the Tower's ghosts, the Safari Zone's menu)
    local Map = req(require, "src.world.Map")
    if Map then
      local ghost = Map.ghostBattles and Map.ghostBattles(ow.map.def)
      if ghost and not (ghost.unlessItem and save.inventory and save.inventory[ghost.unlessItem]) then battle:makeGhost() end
      if save.safari and Map.inRegion and Map.inRegion(ow.map.def, "SAFARI", "SAFARI_ZONE") then battle:makeSafari(save.safari) end
    end
    battle.onFinish = function(result) ow:afterBattle(result, battle) end
    ow:pushBattle(battle)
  end))
  return true
end

local function useGold(require, game, pack)
  local world = pack and pack.world
  local Bag = req(require, "src.inventory.Bag")
  if not (world and world.sweetScentEncounter and world.showText and Bag and pack.exitToField) then return false end
  local data = game and game.data or pack.game and pack.game.data
  local def = data and data.items and data.items[Honey.ID]
  local name = (def and def.name) or Honey.ID
  local okL, line = pcall(pack.romText, pack, "_ItemUsedText", name)
  if not okL or type(line) ~= "string" or line == "" then line = name .. " was used!" end
  pack:exitToField()
  Bag.remove(pack.save or (game and game.save), Honey.ID, 1, data)
  world:showText(line, function()
    if world:sweetScentEncounter() then return end
    local okN, nothing = pcall(world.romLine, world, "_SweetScentNothingText")
    world:showText(okN and type(nothing) == "string" and nothing or Honey.NOTHING)
  end)
  return true
end

-- opts: { mod, generation, require }
function Honey.install(opts)
  local mod, gen, require = opts.mod, opts.generation, opts.require
  mod.hooks:wrap("item.use", function(nextFn, game, battle, id, ...)
    if id == Honey.ID and not battle then
      local a, b = ...
      -- (Red hands target, list, ...; Gold target, pack)
      local ok, done
      if gen == 1 then ok, done = pcall(useRed, require, game, b)
      else ok, done = pcall(useGold, require, game, b) end
      if ok and done then return end
      if not ok and mod.log then mod.log:warn("Honey: %s", tostring(done)) end
    end
    return nextFn(game, battle, id, ...)
  end)
  return true
end

return Honey
