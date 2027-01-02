// The WoobleDex Pokédex's MAP tab: where one Pokémon lives in the player's game with
// WoobleSpawns, on the region map. The Pokédex imports this file only when the tab is opened:
//
//   const { mapTab } = await import("../spawns/maptab.js");
//   pane.appendChild(mapTab({ key: "vulpix-alola", dex: 37, form: true, name: "Alolan Vulpix",
//                             wild: true, gameHint: "g3" | "rby" | "gsc" }));
//
// The seed and options are the ones the full finder page uses (shared in localStorage).
import * as W from "./spawns.js";
const { el } = W;

const HINT_GAME = { rby: "red", gsc: "crystal", g3: "emerald" };

export function mapTab(mon) {
  W.ensureCss();
  const s = W.loadSettings();
  if (!W.hasStored() && HINT_GAME[mon.gameHint]) s.game = HINT_GAME[mon.gameHint];
  const root = el("div", "ws ws-tab");
  const statusEl = el("div", "status"); statusEl.setAttribute("role", "status"); statusEl.setAttribute("aria-live", "polite");
  const out = el("div", "ws-out"); out.style.marginTop = "16px";
  const versions = el("div", "versions"); versions.style.marginTop = "14px";
  const card = W.settingsCard(s, { onChange: () => fill() });
  root.append(W.introBox("tab"), card.node, statusEl, out, versions);

  const status = (text, kind) => { statusEl.textContent = text || ""; statusEl.className = "status" + (kind ? " " + kind : ""); };
  const finderLink = (extra) => {
    const q = new URLSearchParams({ game: s.game });
    if (s.seed) q.set("seed", s.seed);
    if (W.MODE_LINK[s.mode]) q.set("mode", W.MODE_LINK[s.mode]);
    if (s.gen === "custom") q.set("gen", s.custom.slice().sort((a, b) => a - b).join(",") || "0"); else if (s.gen !== "9") q.set("gen", s.gen);
    if (s.genx) q.set("genx", "1");
    if (s.tod !== "off") { q.set("tod", s.tod); if (s.period === "night") q.set("period", "night"); }
    for (const [k, v] of Object.entries(extra || {})) q.set(k, v);
    return W.PATHS.finder + "?" + q.toString();
  };

  let ticket = 0;
  async function fill() {
    const mine = ++ticket;
    out.textContent = "";
    if (!s.seed) {
      status("");
      out.appendChild(el("div", "waiting", "Type your seed above and this Pokémon's spots in Pokémon " + W.GAME_NAME[s.game] + " appear here."));
      // warm the engine up while the player finds their seed
      W.gameInfo(s.game).then((G) => { if (mine === ticket) versions.textContent = W.versionsText(G); }, () => {});
      return;
    }
    let r;
    try {
      r = await W.whereFor(s, (text) => { if (mine === ticket) status(text, "busy"); });
    } catch (e) {
      if (mine === ticket) status("Couldn't draw this seed: " + e.message, "bad");
      return;
    }
    if (mine !== ticket) return;
    status("");
    versions.textContent = W.versionsText(r.G);
    render(r.G, r.where);
  }

  function render(G, where) {
    const gameName = "Pokémon " + W.GAME_NAME[s.game];
    const when = s.tod === "off" ? "" : s.period === "night" ? " at night" : " by day";
    let id = W.speciesFor(G, mon.key, mon.dex, mon.form);
    let lead = null;
    // a look (Flabébé's colours) or a form that never appears in the wild: the base's places
    if (!id && mon.form) {
      const base = W.speciesFor(G, null, mon.dex, false);
      if (base) {
        lead = mon.wild
          ? ["Wild ", W.named("span", null, W.monName(G, base)), " can be this one: it turns up wherever ", W.named("span", null, W.monName(G, base)), " does."]
          : ["This form isn't found in the wild: catch ", W.named("span", null, W.monName(G, base)), " and see FORMS for how it changes."];
        id = base;
      }
    }
    if (!id) {
      out.appendChild(el("p", "empty", "This Pokémon isn't in " + gameName + "'s wild with WoobleSpawns."));
      return;
    }
    const places = where[id] || [];
    const head = el("div", "ws-head"); const h = el("div");
    const n = new Set(places.map((p) => p.map)).size;
    const h3 = el("h3"); h3.append(W.named("span", null, W.monName(G, id)), " in " + gameName);
    h.append(h3,
             el("div", "sub", (n ? n + (n === 1 ? " place" : " places") : "Not in the wild with these settings") + when +
                              " · seed " + s.seed));
    head.appendChild(h); out.appendChild(head);
    if (lead) { const box = el("div", "evolve"); box.append(...lead); out.appendChild(box); }
    if (places.length) {
      out.appendChild(W.placesView(G, places, { onRow: (p) => { location.href = finderLink({ area: p.map }); } }));
    } else {
      explainMissing(G, where, id);
    }
    const more = el("p", "more");
    const a = el("a", null, "Open the spawn finder ›"); a.href = finderLink({ mon: id });
    more.append(a, " to see every Pokémon and every area of your game.");
    out.appendChild(more);
  }

  // why it isn't there, and where to get it instead
  function explainMissing(G, where, id) {
    const gen = W.generationOfDex(G.info.dex[id]);
    const gens = W.generationsOf(s);
    // (parts: text, or a name kept from translation)
    const say = (...parts) => { const box = el("div", "evolve"); box.append(...parts); out.appendChild(box); };
    if (G.info.special[id]) {
      say("Legendary and mythical Pokémon and the Ultra Beasts never fill a wild slot. With LEGENDARIES on, each one can turn up very rarely in its home areas once you've entered the Hall of Fame.");
      return;
    }
    if (gen === 10 && !s.genx) { say("Generation X Pokémon join the wild only with GENERATION X on. Turn it on in your WoobleSpawns options, and here."); return; }
    if (gen && gen <= 9 && !gens.includes(gen)) { say("Gen " + gen + " is left out by your GENERATIONS option (" + W.genLabel(s) + ")."); return; }
    const up = W.wildAncestor(G, where, id);
    if (up) {
      say("Catch ", W.named("span", null, W.monName(G, up.id)), " and evolve it. ", W.named("span", null, W.monName(G, up.id)), "'s places:");
      out.appendChild(W.placesView(G, up.places, { onRow: (p) => { location.href = finderLink({ area: p.map }); } }));
      return;
    }
    say(s.mode === "seeded"
      ? "LIMITED keeps each map to a few Pokémon, so not every one is in the wild. COMPLETE puts every Pokémon somewhere."
      : "It isn't in the wild with these settings.");
  }

  fill();
  return root;
}
