-- WoobleDex's achievements (src/achievements.lua) on the DS games, counted from the save's own Pokédex. They are
-- there once Recomp Achievements runs on these games: without it nothing happens, as everywhere.
--
-- The cartridge's Pokédex marks its own forms (Rotom's) by their species alone, so an achievement about such a
-- family is left out here; one about every form asks for the ones that can be told apart.
local Own = {}

-- data: data/achievements.lua. all: data/species/forms.lua's rows, forms: those registered here.
function Own.fitting(data, all, forms)
  local has, short, list = {}, {}, {}
  for _, form in ipairs(forms) do has[form.id] = true end
  for _, form in ipairs(all) do if not has[form.id] then short[form.baseSpecies] = true end end
  for _, row in ipairs(data.list) do if not (row.family and short[row.family]) then list[#list + 1] = row end end
  return setmetatable({ list = list }, { __index = data })
end

-- opts: mod, Achievements (src/achievements.lua), data, all, reg (species.lua's), last (the cartridge's own
-- species), key(slot) -> its place in the save's lists, game.
function Own.install(opts)
  local reg = opts.reg
  local function marked(list, slot) return list ~= nil and slot ~= nil and list[opts.key(slot)] == true end
  local function slotOf(n) return n <= opts.last and n or reg.byDex[n] and reg.byDex[n].slot end
  local forms = {}
  for _, row in ipairs(reg.forms) do
    forms[#forms + 1] = { id = row.id, form = row.form, baseSpecies = row.baseSpecies, baseDex = row.baseDex, slot = row.slot }
  end
  return opts.Achievements.install(opts.mod, { data = Own.fitting(opts.data, opts.all, forms), species = reg.sorted,
    forms = forms, log = opts.mod.log, reader = function()
      local p = opts.game.player
      if not (p and p.caught) then return nil end
      return { caught = function(n) return marked(p.caught, slotOf(n)) end,
        seen = function(n) return marked(p.seen, slotOf(n)) end,
        formCaught = function(id) return reg.byId[id] ~= nil and marked(p.caught, reg.byId[id].slot) end }
    end })
end

return Own
