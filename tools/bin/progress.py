#!/usr/bin/env python3
"""Regenerate progress.html from real artefacts on disk.
Run after every loop:  python3 tools/bin/progress.py
Reads progress/status.json, progress/results/*.json, progress/shots/*.png.
Nothing here is hand-written prose about how well things went - it reports what
the harness actually recorded.
"""
import json, os, glob, html, datetime, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

def rd(p, default=None):
    try:
        with open(p) as f:
            return json.load(f)
    except Exception:
        return default

status = rd(os.path.join(ROOT, "progress/status.json"), {"wave": "?", "pieces": []})

results = []
for p in sorted(glob.glob(os.path.join(ROOT, "progress/results/*.json"))):
    if os.path.basename(p) == "perf.json":
        continue
    d = rd(p)
    if d:
        d["_mtime"] = os.path.getmtime(p)
        results.append(d)
perf = rd(os.path.join(ROOT, "progress/results/perf.json"))

shots = sorted(glob.glob(os.path.join(ROOT, "progress/shots/*.png")), key=os.path.getmtime, reverse=True)
shots = [os.path.relpath(s, ROOT) for s in shots if not os.path.basename(s).startswith("_")]

total_pass = sum(len([c for c in r.get("checks", []) if c.get("ok")]) for r in results)
total_fail = sum(len([c for c in r.get("checks", []) if not c.get("ok")]) for r in results)

CONTRAPTIONS = [
    ("contraption_cart",    "4-wheel cart drives on number keys"),
    ("contraption_spinner", "Thruster-powered spinner"),
    ("contraption_balloon", "Balloon-lifted crate"),
]

SC = {"done": "#3fa66b", "loop": "#3db8f2", "queued": "#6b6f77", "blocked": "#c94f3d"}

def esc(s): return html.escape(str(s))

rows = []
for p in status.get("pieces", []):
    c = SC.get(p.get("status", "queued"), "#6b6f77")
    loop = p.get("loop", 0)
    rows.append(f"""<tr>
      <td><b>{esc(p.get('name'))}</b><div class=note>{esc(p.get('note',''))}</div></td>
      <td><span class=pill style="background:{c}22;color:{c};border-color:{c}66">{esc(p.get('status'))}</span></td>
      <td class=num>{'—' if not loop else 'loop ' + str(loop)}</td>
    </tr>""")

cont = []
for key, label in CONTRAPTIONS:
    r = next((x for x in results if x.get("scenario") == key), None)
    if r is None:
        st, col, det = "not built yet", "#6b6f77", ""
    elif r.get("failed", 1) == 0 and r.get("checks"):
        st, col = "PASS", "#3fa66b"
        det = f"{len(r['checks'])} checks"
    else:
        st, col = "FAIL", "#c94f3d"
        det = "; ".join(c["name"] for c in r.get("checks", []) if not c.get("ok"))[:160] or r.get("error", "")
    cont.append(f"""<tr><td>{esc(label)}</td>
      <td><span class=pill style="background:{col}22;color:{col};border-color:{col}66">{esc(st)}</span></td>
      <td class=note>{esc(det)}</td></tr>""")

sc_rows = []
for r in sorted(results, key=lambda x: -x.get("_mtime", 0)):
    f = r.get("failed", 0) or 0
    p_ = r.get("passed", 0) or 0
    col = "#c94f3d" if f else "#3fa66b"
    when = datetime.datetime.fromtimestamp(r.get("_mtime", 0)).strftime("%H:%M")
    bad = "; ".join(c["name"] for c in r.get("checks", []) if not c.get("ok"))
    err = r.get("error", "")
    sc_rows.append(f"""<tr><td><code>{esc(r.get('scenario'))}</code></td>
      <td class=num style="color:#3fa66b">{p_}</td>
      <td class=num style="color:{'#c94f3d' if f else '#6b6f77'}">{f}</td>
      <td class=num>{when}</td>
      <td class=note>{esc(err or bad)}</td></tr>""")

if perf:
    perf_html = f"""<div class=grid>
      <div class=stat><div class=k>{perf['avg_fps']:.0f}</div><div class=l>avg fps</div></div>
      <div class=stat><div class=k>{perf['avg_ms']:.1f}</div><div class=l>avg ms</div></div>
      <div class=stat><div class=k>{perf['p95_ms']:.1f}</div><div class=l>p95 ms</div></div>
      <div class=stat><div class=k>{perf['draw_calls']}</div><div class=l>draw calls</div></div>
      <div class=stat><div class=k>{perf['video_mem_mb']:.0f}</div><div class=l>vram MB</div></div>
    </div>"""
else:
    perf_html = "<p class=note>No profiler capture yet — run <code>tools/bin/scenario.sh &lt;name&gt; --perf=10</code>.</p>"

shot_html = "".join(
    f'<figure><a href="{esc(s)}" target="_blank"><img src="{esc(s)}" loading="lazy"></a>'
    f'<figcaption>{esc(os.path.basename(s)[:-4])}</figcaption></figure>' for s in shots[:60]
) or "<p class=note>No frames captured yet.</p>"

now = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
doc = f"""<!doctype html><html><head><meta charset=utf-8>
<meta name=viewport content="width=device-width,initial-scale=1">
<title>The Yard — build progress</title>
<style>
:root{{color-scheme:dark}}
*{{box-sizing:border-box}}
body{{margin:0;padding:20px;background:#1f2126;color:#e8eaed;
 font:14px/1.5 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif}}
h1{{font-size:20px;margin:0 0 4px}} h2{{font-size:16px;margin:28px 0 10px;color:#b9bec6}}
.sub{{color:#8b9098;font-size:12px;margin-bottom:20px}}
.card{{background:#2b2e33e6;border:1px solid #3f434a;border-radius:6px;padding:14px;margin-bottom:14px}}
table{{width:100%;border-collapse:collapse}}
td,th{{padding:8px 6px;border-bottom:1px solid #3f434a;vertical-align:top;text-align:left}}
th{{color:#8b9098;font-weight:600;font-size:12px;text-transform:uppercase;letter-spacing:.5px}}
td.num{{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap;color:#b9bec6}}
.note{{color:#8b9098;font-size:12px}}
.pill{{display:inline-block;padding:2px 9px;border-radius:99px;border:1px solid;font-size:12px;font-weight:600}}
code{{background:#1f2126;padding:1px 5px;border-radius:3px;font-size:12px;color:#3db8f2}}
.grid{{display:flex;flex-wrap:wrap;gap:10px}}
.stat{{background:#1f2126;border:1px solid #3f434a;border-radius:6px;padding:10px 16px;min-width:92px}}
.stat .k{{font-size:22px;font-weight:600;font-variant-numeric:tabular-nums}}
.stat .l{{font-size:11px;color:#8b9098;text-transform:uppercase;letter-spacing:.5px}}
.shots{{display:grid;grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:10px}}
figure{{margin:0}} figure img{{width:100%;border-radius:4px;border:1px solid #3f434a;display:block;background:#000}}
figcaption{{font-size:11px;color:#8b9098;margin-top:4px;word-break:break-all}}
.big{{font-size:26px;font-weight:600}}
a{{color:#3db8f2}}
</style></head><body>
<h1>The Yard <span class=note>— physics sandbox build</span></h1>
<div class=sub>{esc(status.get('wave'))} · generated {now}</div>

<div class=card>
  <div class=grid>
    <div class=stat><div class=k style="color:#3fa66b">{total_pass}</div><div class=l>checks passing</div></div>
    <div class=stat><div class=k style="color:{'#c94f3d' if total_fail else '#6b6f77'}">{total_fail}</div><div class=l>failing</div></div>
    <div class=stat><div class=k>{len(results)}</div><div class=l>scenarios</div></div>
    <div class=stat><div class=k>{len(shots)}</div><div class=l>frames captured</div></div>
  </div>
</div>

<h2>Feel test — the three contraptions</h2>
<div class=card><table><tr><th>Contraption</th><th>Result</th><th>Detail</th></tr>{''.join(cont)}</table></div>

<h2>Loop status per piece</h2>
<div class=card><table><tr><th>Piece</th><th>Status</th><th>Loops</th></tr>{''.join(rows)}</table></div>

<h2>Frame times (Godot profiler)</h2>
<div class=card>{perf_html}</div>

<h2>Test suite</h2>
<div class=card><table><tr><th>Scenario</th><th>Pass</th><th>Fail</th><th>Run</th><th>Failing checks</th></tr>{''.join(sc_rows) or '<tr><td colspan=5 class=note>No scenarios run yet.</td></tr>'}</table></div>

<h2>Frames from the running game <span class=note>(newest first)</span></h2>
<div class="card shots">{shot_html}</div>
</body></html>"""

out = os.path.join(ROOT, "progress.html")
with open(out, "w") as f:
    f.write(doc)
print("wrote", out, f"({total_pass} pass / {total_fail} fail, {len(shots)} shots)")
