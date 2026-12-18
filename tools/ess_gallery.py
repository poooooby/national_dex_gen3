#!/usr/bin/env python3
"""A review page for the Gen 9 Move Animation Project animations, from tests/drivers/ess_anims_probe.lua's
shots: one GIF per move and side.

    python tools/ess_gallery.py <SHOT_DIR> [--out <dir>] [--title <text>]   (default: tools/.cache/ess_gallery)

The shots may come from tests/drivers/gen12_ess_probe.lua too (Red, Gold).

    python tools/ess_gallery.py <AFTER_DIR> --before <BEFORE_DIR> [--stats <json>] [--crop x0,y0,x1,y1]

compares two runs of the driver (the same moves, before and after a change: the Gen 9 Move
Animation Project's animation against the Essen V22 Gen9 Animation Pack's, built with
tools/build_ess_anims.py --v22-all): one GIF a move, both versions side by side, the player's use
above the foe's, a box to tick for each to take, and the ticked list to copy (V22_TAKE in
tools/build_ess_anims.py). --stats: {MOVE: {old, new (bytes), oldCels, newCels, notes}}.

Writes <out>/index.html and <out>/gif/*.gif. Each shot is the game's window; the battle (its top
two thirds) is kept and halved.
"""
from __future__ import annotations

import argparse
import html
import re
from collections import defaultdict
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("shots", type=Path)
    ap.add_argument("--out", type=Path, default=ROOT / "tools" / ".cache" / "ess_gallery")
    ap.add_argument("--every", type=int, default=6, help="SHOT_EVERY the driver ran with (frames)")
    ap.add_argument("--title", default="Gen 9 Move Animation Project on Gen 3")
    ap.add_argument("--before", type=Path, help="the run to compare against (a comparison page)")
    ap.add_argument("--stats", type=Path)
    ap.add_argument("--crop", default="", help="the battle in each shot: x0,y0,x1,y1 (default: the top 73%%)")
    args = ap.parse_args()
    if args.before:
        return compare(args)
    groups = defaultdict(list)
    for p in sorted(args.shots.glob("*.png")):
        m = re.match(r"^(.+)_([pe])_(\d+)\.png$", p.name)
        if m:
            groups[(m.group(1), m.group(2))].append(p)
    gif = args.out / "gif"
    gif.mkdir(parents=True, exist_ok=True)
    moves = sorted({k[0] for k in groups})
    names = {}
    src = (ROOT / "data" / "moves.lua").read_text(encoding="utf-8")
    for i, full in re.findall(r'id = "(\w+)",.*?full = "([^"]+)"', src):
        names[i] = full
    for (move, side), files in groups.items():
        frames = []
        for f in files:
            im = Image.open(f).convert("RGB")
            w, h = im.size
            im = im.crop((0, 0, w, int(h * 0.73))).resize((w // 2, int(h * 0.73) // 2), Image.NEAREST)
            frames.append(im.convert("P", palette=Image.ADAPTIVE, colors=128))
        frames[0].save(gif / f"{move}_{side}.gif", save_all=True, append_images=frames[1:],
                       duration=max(20, round(args.every * 1000 / 60)), loop=0, optimize=True)
    rows = []
    for move in moves:
        cells = []
        for side, label in (("p", "player uses it"), ("e", "foe uses it")):
            if (move, side) in groups:
                cells.append(f'<figure><img src="gif/{move}_{side}.gif" loading="lazy" alt="{html.escape(move)} {label}">'
                             f"<figcaption>{label}</figcaption></figure>")
        rows.append(f'<section id="{move}"><h2>{html.escape(names.get(move, move))} <small>{move}</small></h2>'
                    f'<div class="row">{"".join(cells)}</div></section>')
    page = f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(args.title)}</title>
<style>
:root {{ --bg: #f4f4f1; --fg: #1d1d1b; --muted: #6b6b66; --card: #ffffff; }}
@media (prefers-color-scheme: dark) {{ :root {{ --bg: #161615; --fg: #ececea; --muted: #9a9a94; --card: #22221f; }} }}
body {{ background: var(--bg); color: var(--fg); font: 15px/1.4 system-ui, sans-serif; margin: 0; padding: 16px; }}
h1 {{ font-size: 20px; }} h2 {{ font-size: 16px; margin: 0 0 6px; }} small {{ color: var(--muted); font-weight: 400; }}
section {{ background: var(--card); border-radius: 8px; padding: 10px 12px; margin: 0 0 12px; }}
.row {{ display: flex; flex-wrap: wrap; gap: 10px; }}
figure {{ margin: 0; }} img {{ max-width: 100%; image-rendering: pixelated; display: block; }}
figcaption {{ color: var(--muted); font-size: 13px; }}
</style></head><body>
<h1>{html.escape(args.title)} ({len(moves)} moves)</h1>
{"".join(rows)}
</body></html>"""
    (args.out / "index.html").write_text(page, encoding="utf-8")
    print("%d moves -> %s" % (len(moves), args.out / "index.html"))


def shot_groups(folder: Path):
    groups = defaultdict(list)
    for p in sorted(folder.glob("*.png")):
        m = re.match(r"^(.+)_([pe])_(\d+)\.png$", p.name)
        if m:
            groups[(m.group(1), m.group(2))].append(p)
    return groups


def compare(args):
    import json
    before, after = shot_groups(args.before), shot_groups(args.shots)
    stats = json.loads(args.stats.read_text(encoding="utf-8")) if args.stats else {}
    crop = [int(v) for v in args.crop.split(",")] if args.crop else None
    gif = args.out / "gif"
    gif.mkdir(parents=True, exist_ok=True)
    names = {}
    src = (ROOT / "data" / "moves.lua").read_text(encoding="utf-8")
    for i, full in re.findall(r'id = "(\w+)",.*?full = "([^"]+)"', src):
        names[i] = full

    def cells(files):
        out = []
        for f in files:
            im = Image.open(f).convert("RGB")
            w, h = im.size
            box = crop or (0, 0, w, int(h * 0.73))
            im = im.crop(box)
            out.append(im.resize((im.width // 2, im.height // 2), Image.LANCZOS))
        return out

    moves = sorted({k[0] for k in after} & {k[0] for k in before})
    for move in moves:
        rows = []
        for side in ("p", "e"):
            a, b = cells(before.get((move, side), [])), cells(after.get((move, side), []))
            if a or b:
                rows.append((a, b))
        cw = max(im.width for r in rows for col in r for im in col)
        ch = max(im.height for r in rows for col in r for im in col)
        n = max(len(col) for r in rows for col in r)
        frames = []
        for i in range(n):
            fr = Image.new("RGB", (cw * 2 + 6, ch * len(rows) + 6 * (len(rows) - 1)), (40, 40, 40))
            for ri, r in enumerate(rows):
                for ci, col in enumerate(r):
                    if col:
                        fr.paste(col[min(i, len(col) - 1)], (ci * (cw + 6), ri * (ch + 6)))
            frames.append(fr.convert("P", palette=Image.ADAPTIVE, colors=192))
        frames[0].save(gif / f"{move}.gif", save_all=True, append_images=frames[1:],
                       duration=max(20, round(args.every * 1000 / 60)), loop=0, optimize=True)
    rows = []
    for move in moves:
        st = stats.get(move, {})
        facts = []
        if st:
            facts.append("data %.0f KB &rarr; %.0f KB" % (st.get("old", 0) / 1024, st.get("new", 0) / 1024))
            facts.append("most pieces a frame %s &rarr; %s" % (st.get("oldCels", "?"), st.get("newCels", "?")))
        for n in st.get("notes", []):
            facts.append(html.escape(n))
        rows.append(
            f'<section id="{move}"><header><label><input type="checkbox" value="{move}"> '
            f'<b>{html.escape(names.get(move, move.replace("_", " ").title()))}</b></label> <small>{move}</small></header>'
            f'<img src="gif/{move}.gif" loading="lazy" alt="{html.escape(move)}: now (left) and v22 (right)">'
            f'<p>{" &middot; ".join(facts)}</p></section>')
    page = f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(args.title)}</title>
<style>
:root {{ --bg: #f4f4f1; --fg: #1d1d1b; --muted: #6b6b66; --card: #ffffff; --line: #ddd; }}
@media (prefers-color-scheme: dark) {{ :root {{ --bg: #161615; --fg: #ececea; --muted: #9a9a94; --card: #22221f; --line: #333; }} }}
body {{ background: var(--bg); color: var(--fg); font: 15px/1.45 system-ui, sans-serif; margin: 0; padding: 16px; }}
h1 {{ font-size: 20px; margin: 0 0 4px; }} .lede {{ color: var(--muted); margin: 0 0 12px; max-width: 70ch; }}
.bar {{ position: sticky; top: 0; background: var(--bg); padding: 8px 0; border-bottom: 1px solid var(--line); z-index: 2; }}
.bar textarea {{ width: 100%; box-sizing: border-box; height: 3.2em; font: 13px ui-monospace, monospace; }}
.grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 520px), 1fr)); gap: 12px; margin-top: 12px; }}
section {{ background: var(--card); border-radius: 8px; padding: 10px 12px; min-width: 0; }}
header {{ margin-bottom: 6px; }} small, p {{ color: var(--muted); }} p {{ font-size: 13px; margin: 6px 0 0; }}
img {{ max-width: 100%; display: block; }}
</style></head><body>
<h1>{html.escape(args.title)} ({len(moves)} moves)</h1>
<p class="lede">Each move: what plays now on the left, the Essen V22 Gen9 Animation Pack's on the right; the player using it above, the foe below. Tick the ones to take.</p>
<div class="bar"><span id="count">0 ticked</span> <button id="copy" type="button">Copy the list</button>
<textarea id="list" readonly placeholder="the ticked moves, to paste back"></textarea></div>
<div class="grid">{"".join(rows)}</div>
<script>
const boxes = [...document.querySelectorAll('input[type=checkbox]')];
const list = document.getElementById('list'), count = document.getElementById('count');
function refresh() {{
  const on = boxes.filter(b => b.checked).map(b => b.value);
  list.value = on.join(', '); count.textContent = on.length + ' ticked';
  try {{ localStorage.setItem('v22pick', JSON.stringify(on)); }} catch (e) {{}}
}}
try {{ const saved = JSON.parse(localStorage.getItem('v22pick') || '[]'); boxes.forEach(b => b.checked = saved.includes(b.value)); }} catch (e) {{}}
boxes.forEach(b => b.addEventListener('change', refresh)); refresh();
document.getElementById('copy').addEventListener('click', () => {{
  navigator.clipboard.writeText(list.value).catch(() => {{ list.select(); }});
}});
</script>
</body></html>"""
    (args.out / "index.html").write_text(page, encoding="utf-8")
    print("%d moves -> %s" % (len(moves), args.out / "index.html"))


if __name__ == "__main__":
    main()
