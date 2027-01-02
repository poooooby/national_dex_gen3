// The spawn finder's engine (dev prototype): WoobleSpawns' own Lua (src/*.lua and
// tools/web/spawn_web.lua) running in wasmoon (Lua 5.4 in WebAssembly). Shared by the web
// page and by tools/web/parity.mjs, so what the parity test checks is exactly what the page runs.
//
//   const finder = await createFinder({ LuaFactory, wasmUri, readText })
//   const info = await finder.loadGame("emerald")   // reads the snapshot
//   finder.build({ seed, mode, generations, timeOfDay })
//   finder.where(period)  -> { [speciesId]: [{ map, name, method, time, chance, minLevel, maxLevel }] }
//   finder.lines(period, prefix) -> the parity text form
//
// wasmoon runs each doString on a Lua thread nothing anchors, so a garbage collection in the
// middle of one can free the running code ("memory access out of bounds", or _ENV turning nil;
// every wasmoon release to 2.0.0-next). So doString is only used at boot, with the collector
// stopped, to define the functions below; all work afterwards goes through those functions,
// which wasmoon calls safely (300 forced full collections in a row pass), and only strings
// cross between JavaScript and Lua.

// path of each file the engine needs, relative to the mod root
export const SOURCES = {
  Config: "src/config.lua",
  Rng: "src/rng.lua",
  MapContext: "src/map_context.lua",
  Generator: "src/generator.lua",
  Rates: "src/rates.lua",
  Web: "tools/web/spawn_web.lua",
};

const BOOT = String.raw`
local function chunk(text, name) return assert(load(text, "@" .. name))() end
local M = {}
for _, name in ipairs({ "Config", "Rng", "MapContext", "Generator", "Rates" }) do
  M[name] = chunk(__src[name], name)
end
local makeWeb = chunk(__src.Web, "spawn_web")
__src = nil

-- a small JSON writer for answers to JavaScript
local function json(v)
  local t = type(v)
  if t == "nil" then return "null" end
  if t == "boolean" then return tostring(v) end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if math.type(v) == "integer" then return tostring(v) end
    return string.format("%.17g", v)
  end
  if t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c)
      if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
      return string.format("\\u%04x", c:byte())
    end) .. '"'
  end
  local n = #v
  if n > 0 or next(v) == nil then
    local parts = {}
    for i = 1, n do parts[i] = json(v[i]) end
    return "[" .. table.concat(parts, ",") .. "]"
  end
  local parts = {}
  for k, x in pairs(v) do parts[#parts + 1] = json(tostring(k)) .. ":" .. json(x) end
  return "{" .. table.concat(parts, ",") .. "}"
end

local snap, Web, B
local function opt(s) if s == nil or s == "" then return nil end return s end

function finder_gc() collectgarbage("restart") return "" end

function finder_load(text)
  B, Web, snap = nil, nil, nil
  collectgarbage("collect")
  snap = assert(load(text, "@snapshot"))()
  Web = makeWeb(M, snap)
  local dex, forms, parent, special = {}, {}, {}, {}
  local REGION = { ALOLA = "Alolan", GALAR = "Galarian", HISUI = "Hisuian", PALDEA = "Paldean" }
  for _, c in ipairs(snap.pool) do
    dex[c.id] = c.dex
    if c.parent then parent[c.id] = c.parent end
    if c.special then special[c.id] = c.special end
    if type(c.form) == "string" then
      local region = c.form:match("^(%u+)")
      forms[c.id] = REGION[region] or (c.form:sub(1, 1) .. c.form:sub(2):lower():gsub("_", " "))
    end
  end
  local mapNames, mapSection = {}, {}
  for id, m in pairs(snap.maps) do
    mapNames[id] = m.name
    if m.section then mapSection[id] = m.section end
  end
  -- the region map: panels of cells, and sections as a list (JSON keeps no numeric keys);
  -- a route section whose wild maps all surf and none walk is drawn as sea
  local region
  local R = snap.region
  if R then
    local walks, surfs = {}, {}
    for _, m in pairs(snap.maps) do
      if m.section then
        for _, e in ipairs(m.tables or {}) do
          if e.kind == "land" or e.kind == "grass" then walks[m.section] = true end
          if e.kind == "water" then surfs[m.section] = true end
        end
      end
    end
    local list = {}
    for sec, s in pairs(R.sections) do
      list[#list + 1] = { id = sec, name = s.name, panel = s.panel, x = s.x, y = s.y, dungeon = s.dungeon == true,
                          kind = s.kind == "town" and "town" or (surfs[sec] and not walks[sec]) and "sea" or "land" }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    region = { name = R.name, panels = R.panels, sections = list }
  end
  return json({ game = snap.game, generation = snap.generation, modVersion = snap.modVersion, dexVersion = snap.dexVersion,
                maps = snap.mapList, mapNames = mapNames, mapSection = mapSection, region = region,
                names = snap.names, dex = dex, forms = forms, parent = parent, special = special,
                cases = snap.cases })
end

-- "" when built, else why not
function finder_build(seed, mode, gens, tod)
  B = nil
  collectgarbage("collect") -- the last world's tables, before the next is drawn
  local list = {}
  for g in tostring(gens):gmatch("%d+") do list[#list + 1] = tonumber(g) end
  local b, why = Web.build({ seed = seed, mode = mode, generations = list, timeOfDay = tod })
  B = b
  return b and "" or (why or "failed")
end

function finder_where(period) return json(B.where(opt(period))) end
function finder_encounters(mapId, period) return json(B.encounters(mapId, opt(period))) end
function finder_lines(period, prefix)
  return table.concat(Web.lines(B, opt(period), prefix or ""), "\n")
end
`;

export async function createFinder({ LuaFactory, wasmUri, readText }) {
  const factory = new LuaFactory(wasmUri);
  const lua = await factory.createEngine();
  await lua.doString('collectgarbage("stop"); __src = {}');
  for (const [name, path] of Object.entries(SOURCES)) {
    lua.global.set("__text", await readText(path));
    await lua.doString(`__src["${name}"] = __text; __text = nil`);
  }
  await lua.doString(BOOT);
  const fn = (name) => lua.global.get(name);
  const call = { gc: fn("finder_gc"), load: fn("finder_load"), build: fn("finder_build"),
                 where: fn("finder_where"), encounters: fn("finder_encounters"), lines: fn("finder_lines") };
  call.gc(); // the collector back on, now that only function calls run

  let built = false;
  const needBuilt = () => { if (!built) throw new Error("build first"); };
  return {
    lua,
    async loadGame(game, snapshotText) {
      const text = snapshotText ?? (await readText(`tools/web/out/${game}.lua`));
      built = false;
      return JSON.parse(call.load(text));
    },
    // settings: { seed, mode: "complete" | "randomized" | "seeded", generations: [1..9], timeOfDay: "off" | "prefer" | "strict" }
    build(settings) {
      const problem = call.build(String(settings.seed ?? ""), settings.mode,
        settings.generations.join(","), settings.timeOfDay || "off");
      built = problem === "";
      if (!built) throw new Error(problem);
    },
    where(period) { needBuilt(); return JSON.parse(call.where(period ?? "")); },
    encounters(mapId, period) { needBuilt(); return JSON.parse(call.encounters(mapId, period ?? "")); },
    lines(period, prefix) { needBuilt(); return call.lines(period ?? "", prefix ?? ""); },
  };
}
