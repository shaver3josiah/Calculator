"""macOS `sample` report -> self-contained HTML flame graph.  flame.py in.txt out.html "title"
Waiting threads are dropped, so width = time spent actually working."""
import html, json, re, sys

LINE = re.compile(r"^([ +!:|]*)(\d+) (.+?)(?:  \(in ([^)]+)\).*)?$")
WAIT = re.compile(r"mach_msg|workq_kernreturn|kevent|psynch_|semaphore_|ulock_wait|start_wqthread|nanosleep|semwait|__select|sigsuspend")

# The test robot runs inside the app; its work is not hers.
ROBOT = re.compile(r"XCT|XCUI|AXCore|AXRuntime|Accessibility")

def parse(text):
    root = {"n": "all", "m": "", "v": 0, "c": []}
    stack = [(-1, root)]
    on = False
    for line in text.splitlines():
        if line.startswith("Call graph:"):
            on = True; continue
        if not on: continue
        m = LINE.match(line)
        if not m: break                         # blank line ends the call graph
        depth = len(m[1])
        name = re.sub(r"^Thread_\w+", "Thread", m[3]).strip()
        node = {"n": name, "m": m[4] or "", "v": int(m[2]), "c": []}
        while stack[-1][0] >= depth: stack.pop()
        stack[-1][1]["c"].append(node)
        stack.append((depth, node))
    return root

def work(node):
    """Recount from self time, with waiting removed; merge same-named siblings."""
    own = 0 if WAIT.search(node["n"]) or node["n"].startswith(("Thread", "all")) \
        else max(node["v"] - sum(c["v"] for c in node["c"]), 0)
    merged = {}
    for c in map(work, (c for c in node["c"] if not ROBOT.search(c["m"]))):
        if not c["v"]: continue
        k = (c["n"], c["m"])
        if k in merged: merge(merged[k], c)
        else: merged[k] = c
    kids = sorted(merged.values(), key=lambda c: -c["v"])
    return {"n": node["n"], "m": node["m"], "v": own + sum(c["v"] for c in kids), "c": kids}

def merge(a, b):
    a["v"] += b["v"]
    for c in b["c"]:
        hit = next((x for x in a["c"] if (x["n"], x["m"]) == (c["n"], c["m"])), None)
        if hit: merge(hit, c)
        else: a["c"].append(c)

def totals(root):
    """Inclusive samples per function, counted once per stack."""
    out = {}
    def go(n, seen):
        k = (n["n"], n["m"])
        if k not in seen: out[k] = out.get(k, 0) + n["v"]
        for c in n["c"]: go(c, seen | {k})
    go(root, frozenset())
    return sorted(out.items(), key=lambda kv: -kv[1])

PAGE = """<!doctype html><meta charset=utf-8><title>%s</title><style>
body{font:13px system-ui;margin:16px;background:#fff;color:#222}#g{position:relative}
#g div{position:absolute;height:17px;line-height:17px;overflow:hidden;white-space:nowrap;font-size:11px;
box-sizing:border-box;border-right:1px solid #fff;padding-left:3px;cursor:pointer}</style>
<h2>%s</h2><p>Wider = more time working. Pink is the app's own code. Click to zoom, click the bottom bar to go back.
<input id=q placeholder="Find a function"></p><p id=i>&nbsp;</p><div id=g></div><script>
const D=%s,g=document.getElementById('g'),i=document.getElementById('i'),q=document.getElementById('q');let Z=D;
const deep=n=>1+Math.max(0,...n.c.map(deep));
function draw(){g.innerHTML='';const W=g.clientWidth,H=deep(Z)*18;g.style.height=H+'px';
(function go(n,x,d){const w=n.v/Z.v*W;if(w<1.5)return;const e=document.createElement('div');
e.style.cssText=`left:${x}px;width:${w}px;top:${H-18*(d+1)}px;background:`+(q.value&&n.n.toLowerCase().includes(q.value.toLowerCase())?'#7c5cff':n.m=='Bloom'?'#f58fb8':/SwiftUI|AttributeGraph/.test(n.m)?'#ffd9a0':'#dfe5ea');
e.textContent=n.n;e.onmouseenter=()=>i.textContent=`${n.n}  (${n.m})  ${n.v} samples, ${(100*n.v/D.v).toFixed(1)}%%`;
e.onclick=()=>{Z=(n===Z?D:n);draw()};g.append(e);let cx=x;for(const c of n.c){go(c,cx,d+1);cx+=c.v/Z.v*W}})(Z,0,0)}
q.oninput=draw;onresize=draw;draw()</script>"""

def main(src, dst, title):
    root = work(parse(open(src, encoding="utf-8", errors="replace").read()))
    t = html.escape(title)
    data = json.dumps(root, separators=(",", ":")).replace("</", "<\\/")
    open(dst, "w", encoding="utf-8").write(PAGE % (t, t, data))
    print(f"== {title}: {root['v']} working samples")
    for label, only in (("app code", lambda m: m == "Bloom"), ("everything", lambda m: bool(m))):
        print(f"-- top inclusive, {label}")
        for (n, m), v in [kv for kv in totals(root) if only(kv[0][1])][:25]:
            print(f"{100*v/max(root['v'],1):5.1f}%  {n[:150]}  ({m})")

def demo():
    r = work(parse("""junk
Call graph:
    100 Thread_12   DispatchQueue_1: com.apple.main-thread  (serial)
    + 100 start  (in dyld) + 10  [0x1]
    +   60 mach_msg2_trap  (in libsystem_kernel.dylib) + 8  [0x2]
    +   40 draw  (in Bloom) + 4  [0x3]
    +   ! 30 hex  (in Bloom) + 4  [0x4]
    50 Thread_13
      50 __workq_kernreturn  (in libsystem_kernel.dylib) + 8  [0x5]

Total number in stack
"""))
    assert r["v"] == 40, r
    t = {k[0]: v for k, v in totals(r)}
    assert t["draw"] == 40 and t["hex"] == 30 and "mach_msg2_trap" not in t, t

if __name__ == "__main__":
    demo()
    if len(sys.argv) == 4: main(*sys.argv[1:])
