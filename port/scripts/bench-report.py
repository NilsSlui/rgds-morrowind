#!/usr/bin/env python3
"""Summarize one bench.sh run directory."""
import re
import statistics
import sys
from pathlib import Path

d = Path(sys.argv[1])
start = (d / "bench-start.txt").read_text().strip()
end = (d / "bench-end.txt").read_text().strip()

fps = []
for line in (d / "bench-log.txt").read_text(errors="replace").splitlines():
    m = re.match(r"\[(\d\d:\d\d:\d\d)\.\d+ .\] OpenMW FPS: ([\d.]+)", line)
    if m and start <= m.group(1) <= end:
        fps.append(float(m.group(2)))

times = {}
stats = d / "osgstats.txt"
if stats.exists():
    lines = stats.read_text(errors="replace").splitlines()
    # keep the last ~third of frames (sampling window) to skip loading
    tail = lines[len(lines) * 2 // 3:]
    for line in tail:
        m = re.match(r"\s*(.+?) time taken\t([\d.]+)\s*$", line)
        if m:
            times.setdefault(m.group(1).strip(), []).append(float(m.group(2)))

names = dict(l.split(maxsplit=1) for l in (d / "bench-threads.txt").read_text().splitlines() if l.strip())
main_tid = min(names, key=int)
names = {t: ("main" if t == main_tid else f"{n}#{t}") for t, n in names.items()}
top = (d / "bench-top.txt").read_text().splitlines()
last = max(i for i, l in enumerate(top) if l.startswith("top -"))
threads = []
for l in top[last:]:
    p = l.split()
    if p and p[0].isdigit() and p[0] in names:
        threads.append((float(p[6]) if len(p) > 6 else 0.0, p[0], names[p[0]]))
threads.sort(reverse=True)

gpu = [int(l.split("@")[0]) for l in (d / "bench-gpu.txt").read_text().split() if "@" in l]

print(f"== {d.name}")
if fps:
    print(f"FPS     median {statistics.median(fps):.1f}  min {min(fps):.1f}  max {max(fps):.1f}  ({len(fps)} samples)")
else:
    print("FPS     no samples in window")
print(f"GPU     load avg {statistics.mean(gpu):.0f}%  max {max(gpu)}%" if gpu else "GPU     n/a")
print("Threads " + ", ".join(f"{n}:{c:.0f}%" for c, t, n in threads[:4]))
for k, v in sorted(times.items(), key=lambda kv: -statistics.mean(kv[1])):
    if statistics.mean(v) > 0.0005:
        print(f"  {k:40s} {statistics.mean(v) * 1000:7.2f} ms")
print((d / "bench-mem.txt").read_text().strip().replace("\n", "  "))
