# WoobleDex audit: TODO

Audit of `main.lua`, `options.lua`, `src/` and `tests/` (2026-12-10, branch `gen10-starters` at
`1a97736`). Four read-only passes: frame and battle hot paths; cross-generation, save and link
safety; data lookups and memory; dead code, duplication and test coverage. Nothing was changed.

How the findings were checked:

- **Verified:** read against the mod and engine source in the main session. These are the
  counters write-back, the link guards, the Stat Hints / OmniUI hubs, the per-frame item scans,
  the dex count copies, the Bag icon table, the OmniUI opts tables, the Stat Hints push/pop, the
  Gold clock split and the dead turn-order lookups.
- **Traced by an auditor:** the rest. Each has an exact location, but run the named test after
  fixing it.
- **Measurements:** byte and millisecond figures are estimates from counting allocations, or from
  a LuaJIT stand-in. They are not in-game measurements. Re-measure with
  `tests/drivers/garbage_probe.lua` after fixing.

**Status (2026-12-10, uncommitted):** every Critical and High item is fixed (marked **FIXED**
below), along with M7 and M10, which the same changes cover. DEVELOPMENT.md "Audit fixes" lists
the seams and tests. H8 is not measured on Android yet. Medium and Low items are open.

Rules that apply to every fix:

- Never edit the engine.
- Gen 3 behaviour must stay byte-identical unless the fix is meant to change it. Run
  `tests/gen3_fork_test.lua` and only re-record its fingerprint for a change made on purpose.
- Keep ids, slots and indices append-only.
- No table literals, closures or `require` on a per-frame path.

---

## Critical

### C1. Gen 3 evolution counters are written to the battle's throwaway copy *(verified)* **FIXED**

- **Where:** `src/counters.lua:73-80` (`ours()`), with writes at `:85`, `:92`, `:104-105`.
- **What's wrong:** `ours()` takes the mon from `st.playerParty[user.partyIndex]`. On Gen 3 that is
  `PartyView.fromSession`'s shallow copy (engine `battle/party_view.lua:26`). After the battle,
  `Party.applyBattleFields` (engine `party.lua:47-56`) copies back only a fixed list of fields,
  and `recoilTaken` and `moveUses` are not on it.
- **Impact:**
  - Primeape → Annihilape (20 uses of Rage Fist) and White-Striped Basculin → Basculegion (294
    recoil) only work if the whole count is reached inside one battle. In practice they are
    unreachable on all five Gen 3 games.
  - Rare Candy and level-up checks outside battle never see the counts.
  - `stepsAsLead` is fine: it is written to `session.party[1]`.
- **Why the tests miss it:** `tests/counters_test.lua:38` and `tests/gender_test.lua` pass the real
  mons in as `playerParty`.
- **Fix:** in `counters.lua`, write through to the real session mon (skip link battles):
  ```lua
  local function realMon(copy, st)
    if type(st) == "table" and (st.link or st.isLink) then return nil end
    local okR, Runtime = pcall(require, "src.core.game3.runtime")
    local session = (okR and Runtime.getSession and Runtime.getSession()) or (mod.game and mod.game.session)
    for _, m in ipairs(type(session) == "table" and session.party or {}) do
      if m == copy or (type(m) == "table" and m.personality == copy.personality and m.otId == copy.otId) then return m end
    end
  end
  ```
  - **Recoil** (after `:92`): `local real = realMon(mon, ev.battle); if real and real ~= mon then real.recoilTaken = mon.recoilTaken end`
  - **Uses** (replace `:104`): make the copy and the real mon share one table:
    `real.moveUses = type(real.moveUses)=="table" and real.moveUses or {}; mon.moveUses = real.moveUses`
  - First check the engine's real link flag name on the Gen 3 battle state.
- **Test:** add a case to `counters_test.lua` that builds the party through
  `PartyView.fromSession` (or a whole `battle_bridge` battle), fires `battle.move_used`, then
  runs the write-back. The session mon's `moveUses` must hold the count. Also check the
  Basculin, Gimmighoul and Pawmo counters.

### C2. Link battles desync on Red to Crystal with Modern Rules or Move Split *(verified)* **FIXED**

- **Where:**
  - `src/gen12/modern_rules.lua:53-62` (the `battle.started` ruleset swap) and `:64-93` (its own
    crit roll in `battle.damage`).
  - `src/gen12/mech/split.lua:15-20` (`core.moveCategory`), used at `src/gen12/battle/red.lua:204`,
    `:937` and `src/gen12/battle/gold.lua:186`, `:575`.
- **What's wrong:** link battles run in lockstep on a shared seed. The link fingerprint covers
  mod id@version, not mod options. Gen 3's `src/move_split.lua:77` already keeps the game's split
  in link battles; the Gen 1/2 code has no such guard.
- **Impact:** two players on the same WoobleDex version, one with Modern Rules off (default on) or
  Move Split on (default off). Damage, crits and RNG draws differ between the two games, and the
  engine ends the match: "Link desync!".
- **Fix:**
  - `modern_rules.lua:55`: `if not battle or battle.kind == "link" or battle.linkBattle then return end`
  - `modern_rules.lua:65`: also `return nextFn(c)` when `c.battle.kind == "link" or c.battle.linkBattle`.
  - `split.lua`: `function core.moveCategory(m, battle) if not (m and on()) or (type(battle)=="table" and (battle.kind=="link" or battle.linkBattle)) then return nil end ...`
    and pass the battle at the four call sites (`self.battle` in `RedA:category` / `GoldA:category`,
    `c.battle` at `red.lua:937` / `gold.lua:575`).
  - First confirm the field names in the engine's `src/link/LinkBattle.lua` and `LinkBattle2.lua`.
- **Test:** `gen12_mech_test.lua`: with both options on and a battle flagged as link, the
  ruleset is unchanged, no extra crit roll happens, and `moveCategory` returns nil.

### C3. Party screen with an evolution stone selected: full item scans per slot, every frame *(verified)* **FIXED**

- **Where:** `src/conditional_evos.lua:326-341` (`itemName`) and `:343-348` (`sameItem`); also
  `:379-391` (`linkingCord` → `Species.itemIndex("linking-cord")`, `src/species.lua:337-354`).
- **How often:** the engine's `party_menu.lua` `draw_filled_slot` → `slot_description` →
  `Evolution.itemCheck` (`party_menu.lua:3007-3009`) runs for all six slots every frame.
  - Each EVO_ITEM row that doesn't match (Eevee, Gloom, Poliwhirl...) calls `itemName` twice.
    That is two `items:each()` passes over about 780 items, each item behind a pcall.
  - Each trade row (Kadabra, Graveler...) runs a full `itemIndex` scan, with `upper`/`gsub` on
    every item.
- **Impact:** an estimated 3-6 ms and 300-500 KB of garbage a frame while that screen is open.
  That means hitches and stutter, and it is worse on Android.
- **Fix (owner decision: this touches the CLAUDE.md rule "Never resolve an evolution item once
  and cache the answer"):**
  - The item registry is frozen after load (engine `Registry.lua:38-39, 289`: "content is frozen
    after load"). After the freeze the answer cannot change within a session, so a memo built
    after it gives exactly the answer the live scan would.
  - Add `Species.freeze()`, called at the top of main.lua's priority-1 `game.ready` and on the
    editor's `mods.loaded`.
  - Once frozen, `Species.itemIndex` builds `byKey[normalize(id)]` and, first wins,
    `byName[normalize(name)]` in one pass, and answers `byKey[k] or byName[k]`. That keeps the
    rule that an exact id beats a name.
  - In `conditional_evos.lua`, build `nameOfNum` (number → normalized name) and `cordIndex`
    lazily after the freeze.
  - Before the freeze, keep the live scan, so the "any load order" behaviour is untouched.
  - Update the CLAUDE.md rule to say "live until the registry freezes".
  - The same memo also fixes H6 and M10.
- **Test:** `linking_cord_test.lua` / `companion_item_test.lua` must pass in both load orders.
  Add a timing guard: 100 `Evolution.itemCheck` calls on a party must make no item-registry
  `each()` calls once frozen.

### C4. FireRed/LeafGreen Pokédex menu and Save menu: the dex counts copy whole dex tables every frame *(verified)* **FIXED**

- **Where:** `src/fixups.lua:349-382`. `withoutForms` copies the dex plus every `seen` /
  `caught` / `owned` table, inside the `countSeen` / `countCaught` / `countOwned` and
  `summaryCount` wraps.
- **How often:** the engine's `ui/game3/pokedex.lua:693-697` calls four counts per frame, and
  `save_menu.lua:54,63` calls them too. The copy happens once any form slot is seen, which is
  normal by mid-game.
- **Impact:** roughly 100-150 KB a call, so about 0.5 MB of garbage a frame on the FRLG Pokédex
  menu. That means GC stalls.
- **Fix (no allocation):** form slots (1090+) are past `Dex.NATIONAL_MAX`, so only the national
  `pairs` count can see them.
  - In each count wrap: `if mode ~= "national" then return original(dex, mode) end`.
  - Otherwise `return original(dex, mode) - formsMarked(dex[key])`. `formsMarked` walks a
    precomputed array of form slots and their string keys (199 entries), counting numeric and
    string keys the same way the engine does.
  - `summaryCount`: cache the view per dex in a weak-keyed table, stamped from the
    `setSeen` / `setCaught` wraps at `:317-328`.
- **Test:** `forms_test.lua`: the counts with forms seen match the old `withoutForms` results in
  both modes. Assert no new tables, using `collectgarbage("count")` around 100 calls.

---

## High

### H1. Stat Hints "Smooth" falls back to pixel chips after an in-process game switch *(verified)* **FIXED**

- **Where:** `src/stat_hints.lua:476-489`.
- **What's wrong:** the `Renderer.blitCanvas` wrap is guarded by
  `Renderer.__ndxStatHintsBlit = true`. The Renderer survives game switches; Healthbox is
  flushed (engine `SessionLifecycle.endMountedSession`). The wrap keeps the first instance's
  `queued` / `blits` / `nBlits`, so a later Gen 3 session's `nBlits` stays 0.
- **Impact:**
  - Without WoobleView's `uiMap`: after 3 misses the chips switch to pixel for the rest of the
    session.
  - The first mod instance is also kept alive.
- **Fix:** a hub that each install refills:
  ```lua
  local rhub = rawget(Renderer, "__ndxStatHintsBlit")
  if type(rhub) ~= "table" then
    rhub = {}; local blitCanvas = Renderer.blitCanvas; Renderer.__ndxStatHintsBlit = rhub
    Renderer.blitCanvas = function(self, canvas, sx, sy, zl, zsx, zsy, bx, by, boxX, boxY, boxW, boxH, ...)
      local note = rhub.note
      if note and canvas == self.canvas then note(bx, by, sx, sy, boxX, boxY, boxW, boxH) end
      return blitCanvas(self, canvas, sx, sy, zl, zsx, zsy, bx, by, boxX, boxY, boxW, boxH, ...)
    end
  end
  rhub.note = noteBlit   -- one function per install, made at install time
  ```
- **Test:** `stat_hints_test.lua`: install twice (simulating a switch) against one Renderer
  table. The second instance's `nBlits` fills and `state.misses` stays 0.

### H2. Gen 3 OmniUI bridge registers again on every Gen 3 session; the old copies keep stale options *(verified)* **FIXED**

- **Where:** `src/omni.lua:94-100` (hub on `Healthbox.__ndxOmni`), and the registrations at
  `:266-278`, `:336-342`, `:414-418`.
- **What's wrong:** Healthbox is dropped at session end, but OmniUI's registries are not. Its
  `registerBadge` / `registerCategoryProvider` / storage badge append to arrays.
- **Impact:** after FireRed → LeafGreen, or Emerald → Red → Emerald, in one run:
  - Duplicate pills and chips appear on the cards.
  - The old copy reads frozen `badgesOn` / `hintsOn` / `splitOn`, so turning Type Badges or Stat
    Hints off leaves pills behind.
  - The old category provider answers first, so Move Split changes stop showing.
  - The whole old module graph is kept alive.
- **Fix:** keep the hub where `src/gen12/omni.lua:26-32` already keeps its own, on a module that
  survives switches:
  ```lua
  local okGV, GV = pcall(require, "src.core.GameVersion")
  local home = (okGV and type(GV) == "table") and GV or Healthbox
  local hub = rawget(home, "__ndxOmni3")
  if not hub then hub = { registered = setmetatable({}, { __mode = "k" }) }; rawset(home, "__ndxOmni3", hub) end
  ```
  Refresh `hub.render` / `hub.category` / `hub.storage` on every install, as Omni12 does.
- **Test:** `omni_test.lua`: install twice against one stand-in API with a fresh Healthbox in
  between. Exactly one registration of each kind, and the second install's options win.

### H3. Stat Hints `drawQueue` can leave `love.graphics.push("all")` unpopped *(verified)* **FIXED**

- **Where:** `src/stat_hints.lua:294` (push) and `:314` (pop). The body runs inside the pcall at
  `:500`.
- **Impact:** an error mid-draw skips `G.pop()`. One way: a `uiMap` with no `box` / `topBox`, so
  `b[1]` errors at `:304`. Each frame then leaks origin / scissor / shader / blend state to the
  HUD draws after it, and pushes one more stack level, until LÖVE's stack overflow.
- **Fix:** split the body into a local `drawQueueBody(G, map, blits, nBlits)`, then:
  `G.push("all"); local ok, err = pcall(drawQueueBody, G, map, blits, nBlits); G.pop(); if not ok then error(err, 0) end`.
  Guard `b` too: `if b then G.setScissor(b[1], b[2], b[3], b[4]) else G.setScissor() end`.
- **Same pattern elsewhere:**
  - `src/dex_forms.lua:341`: RSE FORMS page `push("all")` inside a pcall, popped at `:354`.
  - `src/ess_core.lua:386-409`: shader / blend not reset when a cel draw errors. The Gen 3 caller
    clears the task; the Gen 1/2 `drawLayer` (`src/gen12/ess_anims.lua:425-433`) resets only the
    colour. Fix: `love.graphics.setShader(); love.graphics.setBlendMode("alpha","alphamultiply")`
    in both error branches.

### H4. The Bag icon source builds a merged table on every icon draw *(verified)* **FIXED**

- **Where:** `main.lua:595-601` (the `extra` function), called through `pcall(extra)` in
  `src/item_art.lua:160` (`quadFor`).
- **How often:** every `drawItemIcon`, for every item, every frame. That covers the Bag, shops,
  item PC, Berry Pouch, Pyramid Bag and Berry Crush.
- **Impact:** about 1-2.5 KB a frame (a 20-50 entry hash table) on every item screen. The
  project budget is about 0.3 KB a frame.
- **Fix:** each source (`C.icons`, `Dx.icons`, `G.icons`) already caches its own table, so cache
  the merged one:
  `local merged; ItemArt.install(mod, read, function() if not merged then merged = {} ... end return merged end)`.
  In `item_art.lua`, call `extra()` once into an upvalue on first use, not on every `quadFor`.

### H5. OmniUI cards: table literals per pill and chip, every frame *(verified)* **FIXED**

- **Where:**
  - `src/omni.lua:222` (`or {}`), `:224-225`, `:227` (fallback colour literals), `:228-229`.
  - Gen 1/2: `src/gen12/omni.lua:140, 142-147`.
- **How often:** OmniUI's `BattleRenderer` `drawOpponentHud` / `drawPlayerHud` call these every
  frame. That is 4-10 tables a frame in every battle with OmniUI.
- **Impact:** about 1-2 KB a frame.
- **Fix:**
  - Hoist two opts tables to install scope: `typeOpts = { font="tiny", height=Omni.H, textColor=WHITE }`
    and `chipOpts = { font="tiny", height=Omni.H }`.
  - Set `width` / `color` / `borderColor` / `textColor` in place before each `Layout.drawBadge`.
  - Make module constants `GREEN = {0.3,0.8,0.4,1}`, `RED = {0.9,0.3,0.3,1}` and `NOC = {}`.
  - OmniUI's `Layout.drawBadge` (`core/Layout.lua:742-811`) only reads `opts`. Check its themes'
    `drawBadge` overrides before relying on that.
- **Also:**
  - The DYNAMAX tab (`src/omni.lua:357-400`): about 8 literals, `format` and `gsub` a frame while
    shown. Hoist the tables and cache the strings by level / move.
  - The PC mark (`:411-412`): use a constant `GMAX_OPTS`.

### H6. Opening a vending machine runs one full item-registry scan per stock entry **FIXED**

- **Where:** `src/vending.lua:306-311` (`V.open` → `V.stock`, `:118-134` → `V.entry`, `:78-80` →
  `deps.itemIndex(slug)`).
- **Impact:** the TM machine has 114 entries, so about 114 scans of about 780 items: an estimated
  60 ms and 8 MB of garbage on desktop per open, several times that on Android. HELD EXPRESS has
  about 100 entries.
- **Fix:** the post-freeze `Species.itemIndex` memo from C3. Without that decision: take one
  `itemIndex` scan's result table per `V.open`, keyed by slug, and drop it on close.

### H7. Gold / Silver / Crystal decide night two ways *(verified)* **FIXED**

- **Where:** `src/gen12/evolutions.lua:347-351` calls `Palettes.clockDaytime()` with **no hour**,
  so it gets the device time (engine `Palettes.lua:73-76`). Dusk at `:357-361` uses the game hour.
  `src/forms/gen12.lua:74-88` passes `GameClock.hour(save)`.
- **Impact:** with Clock Source = In-game on Gold:
  - A stone-triggered evolution check (no `timeOfDay`) decides night by the device but dusk by
    the game clock.
  - Forms (Shaymin) use the game clock for both.
  - Gold's NITE is 18:00-04:00, while `src/clock.lua`'s night is 20:00-04:00, so flipping Clock
    Source moves night by two hours.
- **Fix:**
  - Add a Gen 1/2-only `src/gen12/gold_clock.lua` with `hour(save)` and
    `daytime(save) = Palettes.clockDaytime(hour(save))`.
  - Use it in both files.
  - Decide whether night on Gold is the game's NITE (18:00) or WoobleDex's 20:00, and write it
    down in DEVELOPMENT.md.
  - Add the `mod.options_changed` → `tick()` handler for `clock_source` to `src/forms/gen12.lua`
    (Gen 3 has it at `src/forms/gen3.lua:783-785`).
- **Test:** `gen12_evolutions_test.lua` (crystal), with `clock_source = "game"`: set the save's
  clock so the game hour is 22 while the device says noon. A stone check with no `timeOfDay`
  agrees with `forms/gen12`'s `G.isNight()`. Dusk is true only at game hour 19.

### H8. About 20 MB of sound and cry pack bytes stay resident as Lua strings **FIXED**

- **Where:**
  - `src/ess_core.lua:434-449`: `state.soundBytes`, all of `assets/ess/sounds.ogg`, about 9 MB.
    `Core.dropSounds` at `:528-533` keeps the string.
  - `src/cry_art.lua:22-36`: the whole `cries.pak`, about 10.6 MB, from the first new cry on.
  - `src/gen12/art.lua:87-96`: `cries.pak` + `gen12.pak`. They outlive a switch to Gen 3 through
    `Sound.__ndxGen12Cry`.
- **Impact:** memory pressure on Android, the platform with the least RAM.
- **Fix:**
  - `dropSounds`: add `state.soundBytes = nil`. The next battle's warm queue reads the file once
    again.
  - Cries: release `pak` after an idle timeout (for example 30 s with no cry, checked on
    `map.entered` / `battle.ended`), or use ranged reads if the sandbox's file API allows them.
  - The trade-off is a 9-10 MB read per battle or cry burst against 20 MB held for good. Measure
    on Android before choosing.

### H9. Test gaps on critical paths **FIXED**

1. **C1 path:** no test builds the Gen 3 battle party through `PartyView`. Add it, as described
   under C1.
2. **`src/exp_candies.lua` (Gen 3): no test.** Add `tests/exp_candies_test.lua [game]` modelled on
   `dynamax_test.lua` (`H.gen3Data` + `loadMods{generation=3}`, bind
   `data.gen3Items = ItemsData`, `Gen3Compat.applyMerged`). Cover:
   - XS on Lv 5 gives +100 Exp.
   - XL on Lv 99 stops at Lv 100.
   - Lv 100 or fainted gives "failed".
   - Lv 14 → 20 emits six `pokemon.level_up` and leaves `pending.levels == 6`.
3. **`src/schema_patch.lua`: no direct test.** If it fails silently, forms take their base's
   `_byName` / `toSpecies`, which shows in saves. Add `tests/schema_patch_test.lua`, modelled on
   `rse_dex_patch_test.lua:34-106`:
   - Altered engine text: install returns false.
   - Real text: `P._byName.MEOWTH` is still the cart slot, and `toSpecies[52]` is not the Galar
     form.
4. **`src/hook_slot.lua`: no test**, though every per-frame hook relies on it. Add
   `tests/hook_slot_test.lua`, then a loadMods pass (Emerald) checking that `render.hud` is held
   only while a chip is queued. Cover:
   - `on()` twice wraps once.
   - `off()` then `on()` wraps again.
   - A wrap with no remover: `off()` does nothing.
   - `off()` called inside the callback after `next()` leaves the chain intact.
5. **Gen 3 Bigger PC through the option event:** `big_pc_test.lua:101,105` calls
   `BigPc.toggleLive` directly, so the event path (`src/big_pc.lua:148-152`) never runs.
   - Emit `mod.options_changed {mod, key="big_pc"}` off, then on, with a session holding mons in
     box 20.
   - Box 20 is kept in modData, comes back, and `currentBox` > 14 is restored.

---

## Medium

### Per-frame garbage (rarer screens)

| # | Where | Per frame | Fix |
|---|---|---|---|
| M1 | `src/dynamax_summary.lua:194` (PC left panel wrap) | `pcall(function() ... end)` closure while the PC shows a Pokémon (FNEW stops the JIT) | module-level `local function pcMark(mon, req)`; `pcall(pcMark, mon, req)` |
| M2 | `src/dynamax_summary.lua:143, :165, :237` | `pcall(req, ...)` through the sandbox require, every frame of a Summary | resolve each module once into an install-scope upvalue |
| M3 | `src/vending_screen.lua:374` (`local p = {}`), `:376` (`pressed` closure), `:369` (10-string list during the boot) | while the machine is open | factory-level `P` cleared in place; `pressed(input, k)` at factory level; a constant key list |
| M4 | `src/vending.lua:32-40` `engine()` | stores `nil` for a missing module, so `pcall(require)` runs again every frame (`TouchControls`, `:140`) | cache `false` (`src/gen12/vending.lua:64` already does) |
| M5 | `src/forms/scene.lua` choice pages: `:308` layout `L`, `:241` / `:257-258` burst points / lines, `:347`, `:527` `or {}`, `:404`, `:477` format, `:426` `{ o.note }`, `Font:getWrap` (`:434`, `:596`, `:603`, `:606`), `label:upper()` (`:414`...), `:644` gsub, `:735` concatenation, closures at `:791`, `:796` | only while the Rotom Catalog / Grooming Clippers page is open | cache per `(c.index, w, h)`: layout, upper-case labels, formatted numbers, wraps, burst points; constants at module level; `pressed(input, k)` at factory level. Run the fx drivers afterwards (CLAUDE.md) |
| M6 | `src/forms/fx_gb.lua:213`, `:255` (draw-wrap closures), `:97` (`cell` closure in `drawTera`) | every picture, while a Gen 1/2 form effect plays (0.4-2 s) | `posed(e, cx, fy, w, h, canFade, fn, ...)` calls `pcall(fn, ...)` and is handed the original and its arguments; `cell` at module level with explicit parameters |
| M7 **FIXED** | `src/gen12/omni.lua:194` / `:198` | `pcall(require, ...)` per move drawn, every frame, with Move Split off (the default) | look up `TypeChart` / `Damage` once in `Omni12.install` |
| M8 | `src/gen12/summary.lua:126`, `:154` (closures), `:122` (format), `:161-162` (sub / match) | every frame of a Gen 1/2 Summary | install-scope `noteOf(mon, short)`; `pcall(noteOf, mon, true)`; cache strings by value |
| M9 | `src/gen12/art.lua:237` (`Palettes.monColors` wrap) | 5 tables a call; per frame in Gold's `BoxMenu:panelColors` and `HallOfFame` | build the 4-row table once in `pairFor` and return it (first check the engine never mutates it) |
| M9b | `src/dex_forms.lua:156` (FRLG), `:340` (RSE) | closure + 3 requires + format + 2 option tables every frame on the FORMS page | hoist the requires and constants; named function |
| M9c | `src/gen12/main.lua:28-31` `option()` | `mod.options:get` (a schema `ipairs` scan when unset) per HUD per frame | cache and refresh on `mod.options_changed`, as Gen 3 `main.lua:698-728` does |

### Data and memory

- **M10 (FIXED). `fixups.apply` runs about 54 full item scans per pass** (`src/fixups.lua:122`, `:192` via
  `resolveParam` `:38-42`). It runs on `game.ready` and every `Pokemon.onReload`: an estimated
  40-60 ms and 4 MB of garbage a pass. Also `src/conditional_evos.lua:80-87` `holds()` scans once
  per slug at level-ups. **Fix:** the C3 memo. Both run after the freeze.
- **M11. The same data file is compiled several times.** Each read recompiles the file.

  | File | Gen 3 `main.lua` | Gen 1/2 `src/gen12/main.lua` |
  |---|---|---|
  | `data/abilities.lua` | `:345`, `:446`, `:455`, `:482`; two copies kept (`abilities.lua:395-398`, `hidden_ability.lua:215`) | — |
  | `data/moves.lua` | `:206` (`formMoveIndex`, mid-game), `:244`, `:861`; vending keeps about 511 KB | `:99`, `:588` (kept) |
  | `data/tms.lua` | `:252`, `:860` | — |
  | `data/form_changes.lua` | `:214`, `:451`, `:655` | `:366`, `:495` |
  | `data/move_flags.lua` | `:470`, `:483` | — |
  | `data/held_items.lua` | — | `:115`, `:574` |
  | `data/gen12/battle.lua` | — | `:102`, `:262` (about 319 KB each, both kept) |
  | `data/gen12/modern.lua` | — | `:263`, `:403` |

  **Fix:**
  - Read each file once per scope into a local and share it.
  - Vending: pass `registeredMoves` / `registeredTms`, or nil the deps after building the maps.
  - `formMoveIndex`: build `api → index` from `registeredMoves` at load.
  - `fairyData()` mutates `data.moves`, so keep it a fresh read or a copy.
- **M12. The first Pokédex open runs O(N·M) name lookups** (`src/fixups.lua:418-430` RSE orders,
  `:479-493` FRLG). It recomputes `key(slotOfNat(c[i]))` (a pcall'd `Pokemon.name` + `upper`) on
  every comparison, about 2×10^5 times: an estimated 0.1-0.3 s hitch. **Fix:** precompute the
  keys array `ck` per list, `table.insert(ck, at, k)` alongside `c`, and compare keys only.
- **M13. Achievements recount everything on every map change, battle end and screen pop**
  (`src/achievements.lua:156-188`): about 2-3k pcalls an event. **Fix:** a dirty flag, set on
  `save.loaded`, `pokemon.caught` / `received` / `evolved`, `trade.completed` and the dex
  `setSeen` / `setCaught` wraps. Skip the refresh when it is clean.
- **M14. `exports.evolutionsOf` scans every species on each call** (`src/api.lua:143-150`). That is
  O(N²) for a consumer building a guide. **Fix:** build a `fromOf[target] = {id, level, trigger}`
  map once in the factory (last one wins, as today).
- **M15. Process-wide hubs keep a dead instance alive:**
  - `src/day_night.lua:310-321` (scratch canvas, opts; its `endFrame` runs in every game).
  - `src/gen12/battle/red.lua:644-668` (`StatusRegistry.__ndxMech`: the whole mechanics core).
  - `src/gen12/art.lua:127-152` (H8).

  Each holds one instance only, so memory does not keep growing. **Fix:** hold the per-instance
  part weakly (`hub.ref = setmetatable({}, {__mode="v"})`), with the strong reference kept by the
  instance's own event listeners.

### Code health

- **M16. Dead turn-order lookups** *(verified)*.
  - **Where:** `src/abilities.lua:229`
    `local aa, ba = abilityOf(ad, a), abilityOf(ad, b)` is never used.
  - **Cost:** two pcall'd ability lookups, through every `abilityOf` wrap, on every turn-order
    comparison.
  - **Fix:** delete the line, then run `abilities_test`, `doubles_test` and `gen3_fork_test`.
- **M17. Foes / partner helpers: five copies, already diverged.**
  - **Copies:**
    - `src/abilities.lua:88` `partnerOf`, `:108` `foesOf`
    - `src/abilities_more.lua:240` `C.foes`, `:248` `C.partner`
    - `src/move_field.lua:303`
    - `src/move_rules.lua:609`
    - `src/held/gen3.lua:232` `GA:foes`, plus `src/held/effects.lua:56`
  - **Divergence:** with every foe fainted, `foesOf` returns `{}`, but `GA:foes` falls back to
    `ad:foeOf(b)` and returns the fainted foe. So an end-of-turn held-item effect can act on a
    foe that an ability effect skips.
  - **Fix:**
    - Export `RealAbilities.foesOf` / `partnerOf`, the way `effectiveSpeed` is exported, and
      point the other copies at them.
    - Decide the fainted-foe case on purpose.
    - Rerun `held_items_test`, `doubles_test` and `gen3_fork_test`.
- **M18. Option reads: about 14 `pcall(function() return mod.options:get(k) end)` closures in
  `main.lua`, with one divergence.**
  - **Where:** `:220, 295, 303, 493, 566, 665, 701, 716, 718, 798, 845, 876, 906`.
  - **Divergence:** Gen 3 reads `modern_moves` as `== true` (`:304`), Gen 1/2 as `~= false`. A nil
    read (the schema not defined yet) means OFF on Gen 3 and ON on Gen 1/2.
  - **Fix:** one
    `local function opt(k, default) local ok, v = pcall(mod.options.get, mod.options, k); if not ok or v == nil then return default end return v end`,
    with `opt("modern_moves", true) == true`. Move `clockSource()` (`:797`) above `:213`.
- **M19. The game family is worked out in seven places** (`main.lua:375-378, 405-409, 521-524,
  570-582, 669-671, 676-678, 863-866`; `src/tms.lua:23-25`; `src/vending.lua:159`).
  - **Divergence:** the save editor hardcodes `family = "frlg"` (`main.lua:330`), so an Emerald
    save shows FRLG move texts there.
  - **Fix:** one live `gameFamily()` returning `"frlg" | "rse" | "rs" | nil`, also used at `:330`.
- **M20. The form id → slot map is built 7 times and shadows the outer one.**
  - **Where:** `main.lua:312, 343, 357, 444, 508, 644, 920`.
  - The outer `formSlots` at `:197` also holds base species.
  - The `slotOf` closure at `:456` captures a forms-only shadow and relies on HiddenAbility's
    `speciesFromName` fallback for base species.
  - **Fix:** one `formSlotById` (forms only) after `:267`; rename the outer map `slotById`.
- **M21. `src/schema_patch.lua:97`, `:108` write globals** (`__nationalDexRequire`,
  `__nationalDexPkgLoaded`). They land in the mod's sandbox env, and in the real `_G` under
  unsandboxed test hosts. **Fix:** prepend `local __nationalDexRequire, __nationalDexPkgLoaded = ...\n`
  to the patched source, make both locals, and `pcall(chunk, requireFn, pkgLoadedFn)` at `:117`.
- **M22. Dead code** (grep the whole repo for the name before deleting each):
  - `src/forms/core.lua:498` `F.battleRule`
  - `src/forms/core.lua:561` `F.syncAll`
  - `src/stat_hints.lua:263` `StatHints.clearQueue`
  - `src/gen12/tms.lua:27` `Tms.TM_POCKET`
  - `src/held/gen3.lua:501` unused `Damage` require
  - `src/gen12/mech/field.lua:17` `foeSide`
  - `src/gen12/mech/abilities_more.lua:42` `STAT_NAME`
  - `src/held/outside.lua:29-35` `Outside.friendshipBoost`: unused, while
    `src/gen12/evolutions.lua:178` inlines the same formula. Call it from there, or delete it and
    correct the header at `:7-8`.
  - Test seams no test reads:
    - `MoveAnims._resolve` / `_missing`
    - `ConditionalEvos._cordTrades` / `_heldNumber`
    - `EssAnims._moveData`
    - `Fixups._METHOD`
    - `MonAnim._cartSlotFor`
    - `Shops._sameList`
    - `Species._normalize` / `_toRecord`
- **M23. Stale docs** (DEVELOPMENT.md and CLAUDE.md are developer docs; fix in place):
  - `DEVELOPMENT.md:981-986` "Moves still substituted (7)" still lists Me First, Bestow and
    Teatime. Change it to "(4)": After You, Quash, Instruct, Ally Switch. Drop "hand an item over
    with the Bag's bookkeeping".
  - `DEVELOPMENT.md:881-883` "419 moves ... the other 7": change to 422 learnable plus 2
    battle-only form moves, and 4 swapped.
  - `DEVELOPMENT.md:260`, `CLAUDE.md:63` "all 419 newer moves": change to 424.
  - `CLAUDE.md` Gen 1/2 Phase C note still describes `src/gen12/move_fx.lua` and the 18 pixelfx
    animations as current. Mark both as removed.
  - `DEVELOPMENT.md:32` "178 newer ones are real ... The other twelve ... closest Gen 3 one" is
    out of date since 2026-12-10 (every newer ability is real on Gen 3).
- **M24. Misplaced comments in `main.lua`:**
  - `:274` (the Hisuian Qwilfish cry) belongs at `:382`.
  - `:440-441` (MoveField) sits above the RealAbilities block.
  - `:831-832` (Day & Night) sits above Bigger PC.
  - `:10-36` module map lists about 15 of 60 modules. Trim it to "see CLAUDE.md".

### Tests

- **M25.** `mod.options_changed` is never emitted in a test for these keys:
  - Gen 3: `type_badges`, `day_night`, `clock_source` (`main.lua:705`, `:895`;
    `src/forms/gen3.lua:783`).
  - Gen 1/2: `stat_hints`, `day_night`, `modern_rules`, `move_split`, `clock_source`.

  Add each to `type_badges_test.lua`, `day_night_test.lua` and `gen12_extras_test.lua` (its
  `setOption` helper), asserting the cached flag flips.
- **M26.** `src/item_art.lua` and `src/cry_art.lua` have no test.
  - Add `tests/item_art_test.lua` with a stubbed `bag_chrome.drawItemIcon`:
    - 900 draws from the atlas.
    - 950 draws from `extra`.
    - An unknown id falls through.
    - A second install adds no wrap.
  - Add to `register_test`: the Hisuian Qwilfish slot plays the cart Qwilfish's cry.
- **M27.** Me First / Bestow / Teatime edge cases (`move_gaps_test.lua`, `doubles_test.lua`):
  - Bestow of a form item (Griseous Orb).
  - Teatime under Unnerve / Magic Room and in doubles (all four eat).
  - Me First against a charging two-turn move (fails) and in doubles.
- **M28.** `src/gen12/summary.lua` has drivers only. Add a headless `gen12_summary_test.lua`
  modelled on `gen12_forms_page_test.lua`.

---

## Low

- `src/art.lua:68`, `:79`: `result:lower():find("%.rgba$")` makes a string per answer. Use
  `result:find("%.[Rr][Gg][Bb][Aa]$")`.
- `"crystal" .. i` every frame during Tera: `src/forms/fx_gen3.lua:148`, `src/forms/fx_gb.lua:106`.
  Use a constant `{"crystal1","crystal2","crystal3"}`.
- `src/gen12/ess_anims.lua:527`: `picImage` and the args are filled for every Red picture, every
  frame, even with no animation. Gate on `h.st`.
- `src/gen12/shiny_red.lua:59`: `pairs(ShinyRed.CENTER)` every battle frame. Use a two-entry array.
- `src/gen12/type_badges.lua:45`: `upper():gsub()` per type per frame. Memoize by name.
- `src/mon_anim.lua:65-72`: Fairy-first species (no cart group) flatten and sort about 411 slots
  per call. Memoize next to `byType`.
- `src/fixups.lua:99-109` `baseSlotOf`: O(forms × species) at load. Build `slotById` first.
- Per-call normalization (`upper` + `gsub`) on move paths: `src/abilities_more.lua:211-220`
  (`dance()` at `:995` on every move), `src/held/effects.lua:29-33`, and
  `src/gen12/mech/abilities.lua:195-219` (`whenHolds` builds an `ipairs({...})` literal per hit).
  Memo `flagByNum[kind][num]`; pre-parse `e.when` at load.
- `src/forms/gen3.lua:729-741`: `_minigameEligible` runs `F.usable` per slot per frame on the party
  screen. Memoize per (item, mon) inside the `show` wrap.
- `src/dex_forms.lua:81-85` `shorten` is O(L²) `FrlgFont.measure` per label per frame. Cache by
  label.
- `src/big_pc.lua:60-61`: `split` overwrites `mine.pc` instead of starting from the stored copy,
  as `src/gen12/big_pc.lua:58-61` does. Not reachable today (every Gen 3 load emits
  `save.loading`). Harden it anyway.
- `data/abilities.lua` `detail` strings (docs only) stay in every kept copy. Move them to a
  docs-only file in `tools/build_abilities.py`.
- Duplicated Gen 1/2 helpers. All Gen 1/2 files, so consolidation is allowed:
  - Gender rule: four copies (`src/gen12/main.lua:268-277`, `src/gen12/evolutions.lua:186`,
    `mech/traits.lua:152-169`, `traits_api.lua:26-36`).
  - "The game game.ready handed over": tracked four times in `src/gen12/main.lua` (`:407`, `:664`,
    `:688`, `:704`, `:769`).
- `normalize` / `letters` copies: `src/held/gen3.lua:38`, `src/held/gen12.lua:13`,
  `src/abilities_more.lua:65`, `src/gen12/mech/abilities_more.lua:52`.
- National top worked out three ways: `src/fixups.lua:234-236`, `main.lua:579-581`, and hardcoded
  1034 in `src/gen12/dex.lua:15` / `src/achievements.lua:16`.
- Icons are loaded two ways in `main.lua`:
  - `:511-517` and `:527-533` use `love.graphics.newImage(mod.path..)`.
  - `:682-686` uses `mod:read` + `newFileData`, which works through the sandbox.

  Use one `iconFrom(path)` helper with the `mod:read` form.

---

## Checked and found fine

- **Per frame:**
  - Gen 3 type badges.
  - Stat Hints chip pools and layout.
  - `main.lua`'s cached Gen 3 options and the `render.hud` slot.
  - `box_shape` (one weak cache per picture; balanced push / pop).
  - Day & Night (no allocation; state restored).
  - Gen 3 and Gen 1/2 ESS task draws.
  - `anims.lua`.
  - `forms/fx.lua` and `fx_gen3` poses.
  - Item quads; `tms.lua` / `types.lua` icon wraps.
  - Gen 1/2 badges and Stat Hints; the Red overlay hub.
  - The Illusion draw lend.
- **Safety:**
  - Day & Night generation gating.
  - The Gen 3 wraps on `game3` modules (flushed with their guards).
  - Gen 1/2 hubs (refreshed per install).
  - Gen 1/2 Bigger PC write / split / unsplit / merge.
  - Gen 3 Bigger PC serialize / merge / editor.
  - Bigger Bag never trims.
  - Modern Moves restore.
  - Battle RNG (Gen 1/2 uses `battle.rng`; no `math.random` in Gen 3 battle code).
  - Gen 3 Move Split's link guard.
  - Bestow's persistence.
  - Zygarde's HP after battle.
  - Fused-form trade / release.
  - Companion mods: Recomp Achievements, WoobleView, sprite-pack `frontArt`, older OmniUI APIs,
    the Max Raids HP scaler. All pcall'd or type-checked.
- **Lookups:**
  - TMs, held items, abilities, `MoveRules` tables, forms `byBase`.
  - Gen 1/2 items / evolutions / dex_api memos.
  - `omni.lua`'s move-number memo.
  - Art and cry decode caches; vending icon canvases.
  - `counters` `needs`, `modern_learnsets`, `api` byId / byDex / bySlot.
- **Code health:**
  - The globals scan: no stray global reads anywhere; the only global writes are M21's two.
  - Every option key is read.
  - Every export has a consumer.

## Suggested order

1. **C1, C2:** player-visible bugs, small fixes.
2. **H3, H1, H2:** state leaks and broken features after a switch.
3. **C4, H4, H5:** per-frame garbage, mechanical fixes.
4. **C3 + H6 + M10:** decide the post-freeze `itemIndex` memo (a CLAUDE.md rule change), then one
   change fixes all three.
5. **H7:** the Gold clock.
6. **H9:** the tests.
7. **Medium**, then **Low**, batched by file.
