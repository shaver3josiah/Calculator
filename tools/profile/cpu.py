"""cpu.py <label> <seconds> : CPU used by every process on the machine, so work moved elsewhere still shows."""
import subprocess, sys, time

def snap():
    out = {}
    for line in subprocess.check_output(["ps", "-axo", "pid=,cputime=,comm="], text=True).splitlines():
        pid, t, name = line.split(None, 2)
        s = 0.0
        for part in t.replace("-", ":").split(":"): s = s * 60 + float(part)
        out[pid, name.rsplit("/", 1)[-1]] = s
    return out

label, secs = sys.argv[1], float(sys.argv[2])
a, t = snap(), time.time()
time.sleep(secs)
b, dt = snap(), time.time() - t
use = {}
for k, v in b.items(): use[k[1]] = use.get(k[1], 0) + 100 * (v - a.get(k, 0)) / dt
top = sorted(use.items(), key=lambda kv: -kv[1])[:9]
app = use.get("Bloom", 0)
draw = {n: v for n, v in use.items() if n in ("backboardd", "SimRenderServer", "SimMetalHost", "SpringBoard", "WindowServer")}
print(f"IDLE {label:18} app {app:6.2f}%  drawing helpers {sum(draw.values()):6.2f}%  | " + ", ".join(f"{n} {v:.2f}" for n, v in top))
