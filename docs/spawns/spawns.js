// The WoobleSpawns spawn finder's shared parts, used by the full finder page (index.html) and by
// the WoobleDex Pokédex's MAP tab (maptab.js): the player's settings (kept in localStorage, so a
// seed typed on one page is there on the other), the explanation and settings card, the engine
// (finder.js: WoobleSpawns' own Lua in wasmoon), and the region map.
import { createFinder } from "./finder.js";
import { PATHS } from "./paths.js";

export { PATHS };

// every game WoobleSpawns runs on
export const GAMES = [["red", "Red"], ["blue", "Blue"], ["yellow", "Yellow"], ["gold", "Gold"], ["silver", "Silver"],
                      ["crystal", "Crystal"], ["firered", "FireRed"], ["leafgreen", "LeafGreen"], ["ruby", "Ruby"],
                      ["sapphire", "Sapphire"], ["emerald", "Emerald"]];
export const GAME_NAME = Object.fromEntries(GAMES);
export const SPR = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/";
export const METHOD = { grass: "Grass", cave: "Cave", surf: "Surfing", old: "Old Rod", good: "Good Rod",
                        super: "Super Rod", rock: "Rock Smash" };
export const VANILLA = { old: true, rock: true }; // the game's own: WoobleSpawns leaves them alone
export const MOD_URL = "https://github.com/poooooby/g1r_modern_spawns";

export const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
// A name a browser's translation must leave alone (Pokémon, places: the games show them in English).
export const keep = (e) => { e.setAttribute("translate", "no"); e.classList.add("notranslate"); return e; };
export const named = (tag, cls, text) => keep(el(tag, cls, text));
// Search: every word typed must start a word of the name, in any order, accents and case
// ignored ("alola vulpix", "vulpix alolan", "flabebe", "mr mime"); a number matches the Pokédex
// number. `query` turns the typed text into words once, `matches` checks one name.
const fold = (s) => String(s).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
  .replace(/♀/g, " f").replace(/♂/g, " m");
export const query = (text) => fold(text).split(/[^a-z0-9]+/).filter(Boolean);
export const matches = (words, name, dex) => {
  if (!words.length) return true;
  const have = fold(name).split(/[^a-z0-9]+/).filter(Boolean);
  return words.every((w) => (dex != null && /^\d+$/.test(w) && Number(w) === dex) || have.some((h) => h.startsWith(w)));
};
export const title = (s) => String(s).toLowerCase().replace(/(^|[\s\-.(])([a-zà-ÿ])/g, (m, a, b) => a + b.toUpperCase());
export const placeName = (s) => title(s).replace(/\bRoute(\d)/g, "Route $1").replace(/\b(b?\d+[fr])\b/gi, (m) => m.toUpperCase());
export const pct = (c) => c >= 10 ? c.toFixed(0) + "%" : c >= 1 ? c.toFixed(1).replace(/\.0$/, "") + "%" : c.toFixed(2) + "%";
export const levels = (a, b) => a === b ? "Lv " + a : "Lv " + a + "–" + b;
export const monName = (G, id) => (G.info.forms[id] ? G.info.forms[id] + " " : "") + title(G.info.names[id] || id);

// ---------------------------------------------------------------- settings
// The options a seed's spawns depend on, named as WoobleSpawns' own options are.
const STORE = "woobspawns.settings";
export const DEFAULTS = { game: "emerald", seed: "", mode: "complete", gen: "9", custom: [1, 2, 3, 4, 5, 6, 7, 8, 9],
                          genx: false, tod: "off", period: "day" };
const MODE_NAME = { complete: "COMPLETE", randomized: "RANDOM", seeded: "LIMITED" };
// (as a link names them: ?mode=limited)
export const MODE_LINK = { randomized: "random", seeded: "limited" };
function clean(s) {
  const o = { ...DEFAULTS, ...s };
  if (!GAME_NAME[o.game]) o.game = DEFAULTS.game;
  o.seed = String(o.seed || "").trim().slice(0, 10);
  if (!MODE_NAME[o.mode]) o.mode = "complete";
  if (!(o.gen === "custom" || (Number(o.gen) >= 1 && Number(o.gen) <= 9))) o.gen = "9";
  o.gen = String(o.gen);
  o.custom = Array.isArray(o.custom) ? o.custom.map(Number).filter((g) => g >= 1 && g <= 9) : DEFAULTS.custom.slice();
  o.genx = o.genx === true;
  if (!["off", "prefer", "strict"].includes(o.tod)) o.tod = "off";
  if (o.period !== "night") o.period = "day";
  return o;
}
export function loadSettings() {
  try { return clean(JSON.parse(localStorage.getItem(STORE) || "{}")); } catch (e) { return clean({}); }
}
export function saveSettings(s) { try { localStorage.setItem(STORE, JSON.stringify(clean(s))); } catch (e) { /* private mode */ } }
export function hasStored() { try { return localStorage.getItem(STORE) != null; } catch (e) { return false; } }

export function generationsOf(s) {
  const list = s.gen === "custom" ? [...new Set(s.custom)].sort((a, b) => a - b)
                                  : Array.from({ length: Number(s.gen) }, (_, i) => i + 1);
  if (s.genx) list.push(10);
  return list;
}
export function genLabel(s) {
  const base = s.gen === "custom" ? (s.custom.length ? "GEN " + [...s.custom].sort((a, b) => a - b).join(", ") : "NO GENERATION")
                                  : s.gen === "1" ? "GEN 1" : "GEN 1-" + s.gen;
  return base + (s.genx ? " + GEN X" : "");
}
export function optionsLabel(s) {
  return [MODE_NAME[s.mode], genLabel(s), "TIME OF DAY " + s.tod.toUpperCase() + (s.tod !== "off" ? (s.period === "night" ? " · NIGHT" : " · DAY") : "")].join(" · ");
}
const buildKey = (s) => [s.game, s.seed, s.mode, generationsOf(s).join(","), s.tod].join("|");
const periodOf = (s) => s.tod === "off" ? "" : s.period;

// The explanation at the top: what the map is, where the seed is, and that it needs WoobleSpawns.
export function introBox(kind) {
  const box = el("div", "ws-intro");
  if (kind === "tab") {
    box.append(el("h4", null, "Where to catch it in your game"));
    const p = el("p");
    p.append("These spots come from ", link(MOD_URL, "WoobleSpawns"), ", which mixes every Pokémon into the wild of all 11 games. " +
             "Each save draws its own wild Pokémon from its seed, so type your save's seed below to see where this Pokémon lives for you.");
    box.append(p);
  } else {
    box.append(el("h4", null, "Find any Pokémon in your game"));
    const p = el("p");
    p.append(link(MOD_URL, "WoobleSpawns"), " mixes every Pokémon into the wild of all 11 games, and each save draws its own wild Pokémon from its seed. " +
             "Type your save's seed below to see where every Pokémon lives, or pick an area to see what lives there.");
    box.append(p);
  }
  const need = el("div", "ws-need");
  const p2 = el("span");
  p2.append("This needs the ", link(MOD_URL, "WoobleSpawns"), " mod. Without it your game keeps its original wild Pokémon, and this map doesn't apply. " +
            "Your seed is in the game under OPTIONS → WOOBLESPAWNS → SEED.");
  need.append(el("b", null, "⚠ WOOBLESPAWNS"), p2);
  box.append(need);
  return box;
}
function link(href, text) { const a = el("a", null, text); a.href = href; a.target = "_blank"; a.rel = "noopener"; return a; }

// The settings card: GAME, SEED (red until one is typed), and the WoobleSpawns options the
// seed's spawns depend on, folded away under one line unless `open`.
// onChange(settings) runs after every change (the seed after a short pause in typing).
export function settingsCard(s, { onChange, open = false, stack = false } = {}) {
  const box = el("div", "ws-settings" + (stack ? " stack" : ""));
  const gameF = el("label", "field"); gameF.append(el("span", null, "GAME"));
  const game = el("select"); game.setAttribute("aria-label", "Game");
  for (const [id, name] of GAMES) { const o = el("option", null, "Pokémon " + name); o.value = id; game.appendChild(o); }
  gameF.append(game);

  const seedF = el("label", "field seed-field");
  const seedL = el("span", null, "SEED"); const req = el("i", "req"); seedL.append(req);
  const seed = el("input", "seed"); seed.type = "text"; seed.maxLength = 10; seed.autocomplete = "off"; seed.spellcheck = false;
  seed.placeholder = "Type your save's seed"; seed.setAttribute("aria-label", "Your WoobleSpawns seed");
  seedF.append(seedL, seed, el("p", "hint", "In your game: OPTIONS → WOOBLESPAWNS → SEED."));

  const opts = el("details", "opts"); opts.open = open;
  const sum = el("summary"); const cur = el("span", "cur");
  sum.append("YOUR WOOBLESPAWNS OPTIONS", cur); opts.append(sum);
  const body = el("div", "body");
  const segOf = (label, key, values, hint) => {
    const f = el("div"); f.append(el("span", "lbl", label));
    const g = el("div", "seg"); g.setAttribute("role", "group"); g.setAttribute("aria-label", label);
    for (const [v, text] of values) {
      const b = el("button", null, text); b.type = "button"; b.dataset.v = v;
      b.addEventListener("click", () => { s[key] = v; changed(); });
      g.appendChild(b);
    }
    f.append(g); if (hint) f.append(el("p", "hint", hint));
    return [f, g];
  };
  const [modeF, modeG] = segOf("SPAWN MODE", "mode", ["complete", "randomized", "seeded"].map((m) => [m, MODE_NAME[m]]),
                               "EVERY MAP and CHAOS draw new Pokémon as you play, so a seed can't show them.");
  const genF = el("div"); genF.append(el("span", "lbl", "GENERATIONS"));
  const gen = el("select"); gen.setAttribute("aria-label", "Generations");
  for (let g = 1; g <= 9; g++) { const o = el("option", null, g === 1 ? "GEN 1" : "GEN 1-" + g); o.value = String(g); gen.appendChild(o); }
  { const o = el("option", null, "CUSTOM"); o.value = "custom"; gen.appendChild(o); }
  const chips = el("div", "chips"); chips.setAttribute("aria-label", "Custom generations");
  const REGIONS = ["KANTO", "JOHTO", "HOENN", "SINNOH", "UNOVA", "KALOS", "ALOLA", "GALAR", "PALDEA"];
  for (let g = 1; g <= 9; g++) {
    const b = el("button", null, "GEN " + g); b.type = "button"; b.dataset.g = g; b.title = "Gen " + g + " (" + title(REGIONS[g - 1]) + ")";
    b.addEventListener("click", () => {
      s.custom = s.custom.includes(g) ? s.custom.filter((x) => x !== g) : [...s.custom, g];
      changed();
    });
    chips.appendChild(b);
  }
  const xg = el("div", "chips");
  const xb = el("button", null, "GENERATION X"); xb.type = "button"; xb.title = "WoobleDex's fan-made #1026-1034";
  xb.addEventListener("click", () => { s.genx = !s.genx; changed(); });
  xg.appendChild(xb);
  gen.addEventListener("change", () => { s.gen = gen.value; changed(); });
  genF.append(gen, chips, xg);
  const [todF, todG] = segOf("TIME OF DAY SPAWNS", "tod", [["off", "OFF"], ["prefer", "PREFER"], ["strict", "STRICT"]]);
  const perG = el("div", "seg"); perG.style.marginTop = "8px"; perG.setAttribute("aria-label", "Day or night");
  for (const [v, text] of [["day", "☀ DAY"], ["night", "☾ NIGHT"]]) {
    const b = el("button", null, text); b.type = "button"; b.dataset.v = v;
    b.addEventListener("click", () => { s.period = v; changed(); });
    perG.appendChild(b);
  }
  todF.append(perG);
  body.append(modeF, genF, todF); opts.append(body);
  box.append(gameF, seedF, opts);

  game.addEventListener("change", () => { s.game = game.value; changed(); });
  let typing;
  seed.addEventListener("input", () => {
    seedF.classList.toggle("need", !seed.value.trim());
    clearTimeout(typing);
    typing = setTimeout(() => { s.seed = seed.value.trim(); changed(); }, 450);
  });
  seed.addEventListener("keydown", (e) => { if (e.key === "Enter") { clearTimeout(typing); s.seed = seed.value.trim(); changed(); } });

  function sync() {
    game.value = s.game;
    if (document.activeElement !== seed) seed.value = s.seed;
    seedF.classList.toggle("need", !seed.value.trim());
    req.textContent = seed.value.trim() ? "✓" : "· REQUIRED";
    for (const b of modeG.children) b.setAttribute("aria-pressed", String(b.dataset.v === s.mode));
    for (const b of todG.children) b.setAttribute("aria-pressed", String(b.dataset.v === s.tod));
    for (const b of perG.children) b.setAttribute("aria-pressed", String(b.dataset.v === s.period));
    perG.hidden = s.tod === "off";
    gen.value = s.gen;
    chips.hidden = s.gen !== "custom";
    for (const b of chips.children) b.setAttribute("aria-pressed", String(s.custom.includes(Number(b.dataset.g))));
    xb.setAttribute("aria-pressed", String(s.genx));
    cur.textContent = optionsLabel(s);
  }
  let last = JSON.stringify(s);
  function changed() {
    sync();
    const now = JSON.stringify(s);
    if (now === last) return;
    last = now;
    saveSettings(s);
    if (onChange) onChange(s);
  }
  sync();
  return { node: box, sync, seedInput: seed };
}

// ---------------------------------------------------------------- the engine
// One engine for the page; it holds one game's snapshot at a time. Every call goes through a
// queue, so a game switch never lands in the middle of a build.
let enginePromise = null, finder = null, loaded = null;
const gamesCache = {}, whereCache = new Map();
let queue = Promise.resolve();
const serial = (fn) => { const p = queue.then(fn, fn); queue = p.catch(() => {}); return p; };

function loadScript(url) {
  return new Promise((ok, fail) => {
    const sc = document.createElement("script");
    sc.src = String(url); sc.onload = ok; sc.onerror = () => fail(new Error("couldn't load " + url));
    document.head.appendChild(sc);
  });
}
export function ensureCss() {
  if (document.querySelector("link[data-woobspawns]")) return;
  const l = document.createElement("link"); l.rel = "stylesheet"; l.href = String(PATHS.spawnsCss); l.dataset.woobspawns = "1";
  document.head.appendChild(l);
}
async function engine() {
  if (!enginePromise) {
    enginePromise = (async () => {
      if (!window.wasmoon) await loadScript(PATHS.wasmoonJs);
      finder = await createFinder({
        LuaFactory: window.wasmoon.LuaFactory, wasmUri: String(PATHS.wasmoonWasm),
        readText: async (p) => { const r = await fetch(new URL(p, PATHS.engineRoot)); if (!r.ok) throw new Error(p + ": " + r.status); return r.text(); },
      });
      return finder;
    })();
    enginePromise.catch(() => { enginePromise = null; });
  }
  return enginePromise;
}

// a game: its snapshot loaded into the engine, and what the page needs from it
async function useGame(game) {
  await engine();
  if (loaded === game) return gamesCache[game];
  let G = gamesCache[game];
  const r = await fetch(PATHS.snapshot(game));
  if (!r.ok) throw new Error("no data for " + GAME_NAME[game] + " (" + r.status + ")");
  const info = finder.loadGame(game, await r.text());
  loaded = game; G && (G.built = null);
  if (!G) {
    G = { game, info: await info, sectionById: {}, mapsOfSection: {}, layout: null, built: null, byKey: {}, baseOf: {} };
    for (const s of (G.info.region ? G.info.region.sections : [])) G.sectionById[s.id] = s;
    for (const id of G.info.maps) {
      const sec = G.info.mapSection[id];
      if (sec != null) (G.mapsOfSection[sec] = G.mapsOfSection[sec] || []).push(id);
    }
    for (const id of Object.keys(G.info.dex)) {
      if (G.info.forms[id]) G.byKey[id.toLowerCase().replace(/_/g, "-")] = id;
      else if (!G.baseOf[G.info.dex[id]]) G.baseOf[G.info.dex[id]] = id;
    }
    gamesCache[game] = G;
  } else await info;
  return G;
}

// the engine with the settings' wild drawn; onBusy(text) before the slow part
async function ensureBuilt(s, onBusy) {
  const G = await useGame(s.game);
  const key = buildKey(s);
  if (G.built !== key) {
    const gens = generationsOf(s);
    if (!gens.length) throw new Error("pick at least one generation");
    if (onBusy) { onBusy("Drawing the wild for " + s.seed + "…"); await new Promise((r) => setTimeout(r, 30)); }
    finder.build({ seed: s.seed, mode: s.mode, generations: gens, timeOfDay: s.tod });
    G.built = key;
  }
  return G;
}

// game info only (the list of areas, names, the region map), no seed needed
export const gameInfo = (game, onBusy) => serial(async () => {
  if (onBusy && !gamesCache[game]) onBusy("Loading " + GAME_NAME[game] + "…");
  return useGame(game);
});

// where every species lives with these settings: { G, where: { [id]: places }, period }
export const whereFor = (s, onBusy) => serial(async () => {
  if (onBusy && !enginePromise) onBusy("Loading WoobleSpawns…");
  const key = buildKey(s) + "|" + periodOf(s);
  if (whereCache.has(key) && gamesCache[s.game]) return { G: gamesCache[s.game], where: whereCache.get(key), period: periodOf(s) };
  if (onBusy && !gamesCache[s.game]) onBusy("Loading " + GAME_NAME[s.game] + "…");
  const G = await ensureBuilt(s, onBusy);
  const where = finder.where(periodOf(s));
  whereCache.set(key, where);
  if (whereCache.size > 24) whereCache.delete(whereCache.keys().next().value);
  return { G, where, period: periodOf(s) };
});

// one map's wild Pokémon with these settings
export const encountersFor = (s, mapId, onBusy) => serial(async () => {
  await ensureBuilt(s, onBusy);
  return finder.encounters(mapId, periodOf(s));
});

export const versionsText = (G) => "Matches WoobleSpawns " + G.info.modVersion + " with WoobleDex " + G.info.dexVersion +
  ". Another version can place Pokémon differently.";

// ---------------------------------------------------------------- species
// the finder's species for a Pokédex page: a form by its link key (vulpix-alola), else the base
export function speciesFor(G, key, dex, isForm) {
  if (isForm) return G.byKey[key] || null;
  return G.baseOf[dex] || null;
}
// a National Dex number's generation (Config.GENERATION_DEX_END; 10 is WoobleDex's Generation X)
const DEX_END = [151, 251, 386, 493, 649, 721, 809, 905, 1025, 1034];
export const generationOfDex = (dex) => { const i = DEX_END.findIndex((last) => dex <= last); return i < 0 ? null : i + 1; };
// the Pokédex page of a finder species
export function pokedexHref(G, id) {
  return PATHS.pokedex + "#" + (G.info.forms[id] ? id.toLowerCase().replace(/_/g, "-") : G.info.dex[id]);
}
// the nearest earlier stage that is in the wild: [{ id, places }] from the closest up
export function wildAncestor(G, where, id) {
  const seen = new Set();
  for (let p = G.info.parent[id]; p && !seen.has(p); p = G.info.parent[p]) {
    seen.add(p);
    if (where[p] && where[p].length) return { id: p, places: where[p] };
  }
  return null;
}

// ---------------------------------------------------------------- the places list
// Gen 2 grass has a list per time of day: one row per place and method, its times named
// ("any time" for all three), the best chance shown and each time's under it when they differ
const TIME_NAME = { MORN: "morning", DAY: "day", NITE: "night" };
export function mergeTimes(places) {
  const out = [], byKey = {};
  for (const p of places) {
    if (!p.time) { out.push({ ...p }); continue; }
    const key = p.map + "|" + p.method;
    let row = byKey[key];
    if (!row) { row = byKey[key] = { ...p, times: [] }; out.push(row); }
    row.times.push([p.time, p.chance]);
    row.chance = Math.max(row.chance, p.chance);
    row.minLevel = Math.min(row.minLevel, p.minLevel); row.maxLevel = Math.max(row.maxLevel, p.maxLevel);
  }
  for (const row of out) {
    if (!row.times) continue;
    const order = ["MORN", "DAY", "NITE"];
    row.times.sort((a, b) => order.indexOf(a[0]) - order.indexOf(b[0]));
    row.time = row.times.length === 3 ? "ANY" : row.times.map((t) => t[0]).join("+");
    if (new Set(row.times.map((t) => pct(t[1]))).size > 1)
      row.byTime = row.times.map(([t, c]) => TIME_NAME[t] + " " + pct(c)).join(" · ");
  }
  out.sort((a, b) => b.chance - a.chance || String(a.name).localeCompare(String(b.name)));
  return out;
}
export function chanceCell(c) {
  const td = el("td", "num", pct(c));
  const bar = el("span", "bar-chance"); bar.style.width = Math.max(2, Math.round(c * 0.6)) + "px";
  td.appendChild(bar); return td;
}
export function methodTag(m, time) {
  const s = el("span", "method m-" + m, METHOD[m] || m);
  const NAME = { MORN: "Morning", DAY: "Day", NITE: "Night", ANY: "Any time" };
  if (time) s.textContent += " · " + time.split("+").map((t) => NAME[t] || t).join(" & ");
  return s;
}
function highlight(scope, n, on) {
  for (const e of (scope || document).querySelectorAll(`[data-marker="${n}"]`)) e.classList.toggle("on", on);
}

// A species' places: the region map with a numbered pin per place (best chance first), then
// the table. onRow(place) runs when a row is clicked.
export function placesView(G, rawPlaces, { onRow } = {}) {
  const frag = document.createDocumentFragment();
  const places = mergeTimes(rawPlaces);
  const markerOf = {}, markers = [];
  for (const p of places) {
    const sec = G.info.mapSection[p.map];
    if (sec == null || !G.sectionById[sec]) continue;
    if (!markerOf[sec]) { markerOf[sec] = markers.length + 1; markers.push({ n: markers.length + 1, sec, best: p }); }
  }
  const map = regionMap(G, markers);
  if (map) frag.appendChild(map);
  const t = el("table", "places"); const hr = el("tr");
  for (const x of ["", "AREA", "HOW", "CHANCE", "LEVELS"]) hr.appendChild(el("th", null, x));
  t.appendChild(hr);
  for (const p of places) {
    const n = markerOf[G.info.mapSection[p.map]];
    const tr = el("tr", onRow ? "click" : "");
    if (n) tr.dataset.marker = n;
    const pin = el("td"); if (n) pin.appendChild(el("span", "pin-no", String(n)));
    const how = el("td"); how.appendChild(methodTag(p.method, p.time));
    const chance = chanceCell(p.chance);
    if (p.byTime) chance.appendChild(el("div", "by-time", p.byTime));
    tr.append(pin, named("td", null, placeName(p.name)), how, chance, el("td", "num", levels(p.minLevel, p.maxLevel)));
    if (onRow) tr.addEventListener("click", () => onRow(p));
    if (n) {
      tr.addEventListener("mouseenter", () => highlight(tr.closest(".ws"), n, true));
      tr.addEventListener("mouseleave", () => highlight(tr.closest(".ws"), n, false));
    }
    t.appendChild(tr);
  }
  frag.appendChild(t);
  return frag;
}

// ---------------------------------------------------------------- the region map
// Drawn here from the region map's grid (which place covers each cell), never the game's
// own picture: towns, land routes, sea routes, caves and other dungeons, then the markers.
// A region can have several panels (Johto and Kanto; Kanto and the Sevii Islands).
const CELL = 16, NONE = -1;
const SVG = "http://www.w3.org/2000/svg";
let svgIds = 0;
function svgEl(tag, attrs, text) {
  const e = document.createElementNS(SVG, tag);
  for (const [k, v] of Object.entries(attrs || {})) e.setAttribute(k, v);
  if (text != null) e.textContent = text;
  return e;
}

// The panels cropped to what they show and placed in rows, every section's cells and marker
// spot in map units, and the dungeon diamonds nudged apart: worked out once per game.
function regionLayout(G) {
  if (G.layout) return G.layout;
  const R = G.info.region;
  const boxes = R.panels.map((p, i) => {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    const grow = (x, y) => { x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x + 1); y1 = Math.max(y1, y + 1); };
    p.layout.forEach((row, y) => row.forEach((sec, x) => { if (sec !== NONE) grow(x, y); }));
    for (const s of R.sections) if (s.panel === i + 1 && s.dungeon) grow(Math.floor(s.x), Math.floor(s.y));
    return x0 === Infinity ? null : { p, x0: x0 - 1, y0: y0 - 1, w: x1 - x0 + 2, h: y1 - y0 + 2 };
  });
  const shown = boxes.filter(Boolean);
  // two panels a row at most (Johto | Kanto; Kanto | Sevii 1-3 over Sevii 4-5 | 6-7)
  const widest = Math.max(...shown.map((b) => b.w));
  const maxW = Math.max(40, 2 * widest + 1);
  let x = 0, y = 0, rowH = 0, W = 0;
  for (const b of shown) {
    if (x > 0 && x + b.w > maxW) { x = 0; y += rowH + 1; rowH = 0; }
    b.left = x; b.top = y; b.ox = x - b.x0; b.oy = y - b.y0;
    x += b.w + 1; rowH = Math.max(rowH, b.h); W = Math.max(W, b.left + b.w);
  }
  const H = y + rowH;
  const cells = {}, spot = {};
  boxes.forEach((b) => {
    if (!b) return;
    b.p.layout.forEach((row, yy) => row.forEach((sec, xx) => {
      if (sec !== NONE) (cells[sec] = cells[sec] || []).push([(xx + b.ox) * CELL, (yy + b.oy) * CELL]);
    }));
  });
  const taken = [];
  for (const s of R.sections) {
    const b = boxes[s.panel - 1];
    if (!b) continue;
    let px = (s.x + b.ox) * CELL, py = (s.y + b.oy) * CELL;
    if (s.dungeon) { [px, py] = nudge(px, py, 15, taken, W * CELL, H * CELL); taken.push([px, py]); }
    spot[s.id] = [px, py];
  }
  G.layout = { W: W * CELL, H: H * CELL, boxes: shown, cells, spot };
  return G.layout;
}

// the nearest free spot to (x, y) at least `gap` from every one taken
const NUDGE = [[0, 0], [1, 0], [-1, 0], [0, -1], [0, 1], [1, -1], [-1, -1], [1, 1], [-1, 1], [2, 0], [-2, 0], [0, 2], [0, -2]];
function nudge(x, y, gap, taken, W, H) {
  for (const [dx, dy] of NUDGE) {
    const px = Math.min(W - 6, Math.max(6, x + dx * gap)), py = Math.min(H - 6, Math.max(6, y + dy * gap));
    if (taken.every(([qx, qy]) => Math.hypot(px - qx, py - qy) >= gap - 1)) return [px, py];
  }
  return [x, y];
}

// markers (a species' places): [{ n, sec, best }], numbered pins and their places lit.
// pick (an area): { sel: section id or null, onPick(sec) }: every place with wild Pokémon
// is clickable (its cells, or a dungeon's diamond), and the chosen one is marked.
export function regionMap(G, markers, pick) {
  const R = G.info.region;
  if (!R) return null;
  const { sectionById, mapsOfSection } = G;
  const L = regionLayout(G), W = L.W, H = L.H, PAD = 10;
  const wrap = el("figure", "region");
  const svg = svgEl("svg", { viewBox: `${-PAD} ${-PAD} ${W + 2 * PAD} ${H + 2 * PAD}`, role: "img",
    "aria-label": `Map of ${title(R.name)} with ${markers.length} marked ${markers.length === 1 ? "place" : "places"}` });
  const defs = svgEl("defs"), wid = "ws-waves-" + (++svgIds);
  const waves = svgEl("pattern", { id: wid, width: 16, height: 8, patternUnits: "userSpaceOnUse" });
  waves.append(svgEl("path", { d: "M0 6 q4 -3 8 0 t8 0", class: "wave" }));
  defs.appendChild(waves); svg.appendChild(defs);
  svg.append(svgEl("rect", { x: -PAD, y: -PAD, width: W + 2 * PAD, height: H + 2 * PAD, class: "sea" }),
             svgEl("rect", { x: -PAD, y: -PAD, width: W + 2 * PAD, height: H + 2 * PAD, fill: `url(#${wid})` }));

  const frames = svgEl("g", { class: "frame" }), shore = svgEl("g", { class: "shore" }), land = svgEl("g", { class: "land" }),
        lanes = svgEl("g", { class: "lane" }), towns = svgEl("g", { class: "town" }), labels = svgEl("g");
  const several = L.boxes.length > 1;
  for (const b of L.boxes) {
    if (several) frames.appendChild(svgEl("rect", { x: b.left * CELL + 2, y: b.top * CELL + 2, width: b.w * CELL - 4, height: b.h * CELL - 4, rx: 6 }));
    labels.appendChild(svgEl("text", { x: (b.left + b.w) * CELL - 6, y: (b.top + b.h) * CELL - 6, class: "region-name", "text-anchor": "end" },
                             several ? b.p.name : R.name));
  }
  for (const [sec, list] of Object.entries(L.cells)) {
    const k = sectionById[sec] ? sectionById[sec].kind : "land";
    for (const [px, py] of list) {
      if (k === "sea") { lanes.appendChild(svgEl("rect", { x: px + 1, y: py + 1, width: CELL - 2, height: CELL - 2 })); continue; }
      shore.appendChild(svgEl("rect", { x: px - 5, y: py - 5, width: CELL + 10, height: CELL + 10, rx: 7 }));
      land.appendChild(svgEl("rect", { x: px, y: py, width: CELL, height: CELL }));
      if (k === "town") towns.appendChild(svgEl("rect", { x: px + 3, y: py + 3, width: CELL - 6, height: CELL - 6 }));
    }
  }
  svg.append(frames, shore, lanes, land, towns, labels);

  const nameOf = (sec) => title(sectionById[sec] ? sectionById[sec].name : mapsOfSection[sec][0]);
  const clickable = (g, sec) => {
    if (!pick) return g;
    g.classList.add("spot");
    g.setAttribute("tabindex", 0); g.setAttribute("role", "button"); g.setAttribute("aria-label", nameOf(sec));
    g.appendChild(svgEl("title", null, nameOf(sec)));
    g.addEventListener("click", () => pick.onPick(Number(sec)));
    g.addEventListener("keydown", (e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); pick.onPick(Number(sec)); } });
    return g;
  };
  const areas = svgEl("g"), dungeons = svgEl("g"), pins = svgEl("g");
  // a place with squares of its own (towns, routes) is clicked square by square; a cave or
  // other dungeon has none (it sits inside a route's), so it is a diamond on its spot
  for (const s of R.sections) {
    if (!s.dungeon || !mapsOfSection[s.id] || !L.spot[s.id]) continue;
    const [cx, cy] = L.spot[s.id];
    const g = clickable(svgEl("g", { class: "dungeon", transform: `translate(${cx} ${cy})` }), s.id);
    g.appendChild(svgEl("rect", { x: -5.5, y: -5.5, width: 11, height: 11, transform: "rotate(45)" }));
    dungeons.appendChild(g);
  }
  if (pick) {
    for (const [sec, list] of Object.entries(L.cells)) {
      if (!mapsOfSection[sec]) continue;
      const g = clickable(svgEl("g", { class: "cells" }), sec);
      for (const [px, py] of list) g.appendChild(svgEl("rect", { x: px, y: py, width: CELL, height: CELL }));
      areas.appendChild(g);
    }
    const at = pick.sel != null && L.spot[pick.sel];
    if (at) {
      for (const [px, py] of L.cells[pick.sel] || []) areas.appendChild(svgEl("rect", { x: px, y: py, width: CELL, height: CELL, class: "area" }));
      const g = svgEl("g", { class: "pin here", transform: `translate(${at[0]} ${at[1]})` });
      g.append(svgEl("circle", { r: 9 }), svgEl("circle", { r: 3, class: "dot" }));
      pins.appendChild(g);
    }
  }
  // numbered pins, in list order; a pin that would cover one already placed (Fiery Path,
  // Jagged Pass and Route 112 meet at one corner) takes the nearest free spot beside it
  const placed = [];
  for (const m of markers) {
    const s = sectionById[m.sec], at = L.spot[m.sec];
    if (!s || !at) continue;
    const [cx, cy] = nudge(at[0], at[1], 19, placed, W, H);
    placed.push([cx, cy]);
    for (const [px, py] of L.cells[m.sec] || []) areas.appendChild(svgEl("rect", { x: px, y: py, width: CELL, height: CELL, class: "area", "data-marker": m.n }));
    const g = svgEl("g", { class: "pin", "data-marker": m.n, tabindex: 0, transform: `translate(${cx} ${cy})` });
    g.append(svgEl("title", null, `${m.n}. ${title(s.name)}: ${pct(m.best.chance)} (${METHOD[m.best.method] || m.best.method})`),
             svgEl("circle", { r: 9 }), svgEl("text", { y: 3.5, "text-anchor": "middle" }, String(m.n)));
    const show = (on) => highlight(wrap.closest(".ws"), m.n, on);
    g.addEventListener("mouseenter", () => show(true));
    g.addEventListener("mouseleave", () => show(false));
    g.addEventListener("focus", () => show(true));
    g.addEventListener("blur", () => show(false));
    g.addEventListener("click", () => {
      const row = (wrap.closest(".ws") || document).querySelector(`table.places tr[data-marker="${m.n}"]`);
      if (row) row.scrollIntoView({ block: "nearest", behavior: "smooth" });
      show(true);
    });
    pins.appendChild(g);
  }
  svg.append(areas, dungeons, pins);
  wrap.appendChild(svg);
  const legend = el("figcaption", "legend");
  const keys = [["k-town", "Town"], ["k-land", "Land"], ["k-sea", "Sea route"], ["k-cave", "Cave / dungeon"],
                ["k-pin", pick ? "Chosen area" : "Found here"]];
  for (const [cls, label] of keys) {
    const item = el("span"); item.append(el("i", cls), document.createTextNode(label)); legend.appendChild(item);
  }
  wrap.appendChild(legend);
  if (pick) wrap.appendChild(el("p", "map-hint", "Click a place on the map, or search for one, to see its wild Pokémon."));
  return wrap;
}
