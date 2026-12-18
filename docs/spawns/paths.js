// Where the spawn finder's files are on the WoobleDex site. Written by WoobleSpawns'
// tools/web/publish.mjs (WoobleSpawns 0.21.1); don't edit here, publish again.
const here = new URL(".", import.meta.url);

export const PATHS = {
  engineRoot: new URL("./engine/", here),
  snapshot: (game) => new URL(`./games/${game}.txt`, here),
  wasmoonJs: new URL("./vendor/wasmoon.js", here),
  wasmoonWasm: new URL("./vendor/glue.wasm", here),
  finder: new URL("./", here).href,
  pokedex: new URL("../pokedex/", here).href,
  spawnsCss: new URL("./spawns.css", here),
};
