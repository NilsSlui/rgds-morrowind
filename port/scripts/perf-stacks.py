#!/usr/bin/env python3
"""Aggregate `perf script -F tid,comm,ip,sym,dso` output (call-graph samples).

Usage: perf-stacks.py FILE[.gz] [TID] [--focus SYM] [--top N]
Prints, for one thread (default: busiest), self and inclusive time per
symbol, self per DSO, and with --focus the callees/callers of a symbol."""
import sys, gzip, re, collections, argparse

ap = argparse.ArgumentParser()
ap.add_argument("file"); ap.add_argument("tid", nargs="?", type=int)
ap.add_argument("--focus"); ap.add_argument("--top", type=int, default=40)
a = ap.parse_args()
op = gzip.open if a.file.endswith(".gz") else open
samples = []          # (tid, [(sym, dso), ...] leaf first)
cur = None
head = re.compile(r"^\s*(\S.*?)\s+(\d+)\s*$")
for line in op(a.file, "rt", errors="replace"):
    if not line.strip():
        if cur: samples.append(cur); cur = None
        continue
    if not line.startswith(("\t", " ")) or cur is None and head.match(line):
        m = head.match(line.rstrip())
        if m: cur = (int(m.group(2)), []); continue
    if cur is None: continue
    p = line.strip().split(None, 1)
    if len(p) < 2: continue
    rest = p[1]
    m = re.match(r"(.*?)\s+\((.*)\)$", rest)
    sym, dso = (m.group(1), m.group(2).rsplit("/", 1)[-1]) if m else (rest, "?")
    sym = re.sub(r"\+0x[0-9a-f]+$", "", sym)
    cur[1].append((sym, dso))
if cur: samples.append(cur)
bytid = collections.Counter(t for t, _ in samples)
tid = a.tid or bytid.most_common(1)[0][0]
print("threads:", bytid.most_common(6))
S = [st for t, st in samples if t == tid]; n = len(S)
print(f"tid {tid}: {n} samples")
def show(title, c, k=a.top):
    print(f"\n== {title}")
    for s, v in c.most_common(k): print(f"{100*v/n:6.1f}%  {s}")
selfc = collections.Counter(); dsoc = collections.Counter(); inc = collections.Counter()
for st in S:
    if not st: continue
    selfc[st[0][0] + "  [" + st[0][1] + "]"] += 1; dsoc[st[0][1]] += 1
    for s in set(x[0] for x in st): inc[s] += 1
show("self by DSO", dsoc, 15); show("self by symbol", selfc); show("inclusive", inc, 60)
if a.focus:
    callee = collections.Counter(); caller = collections.Counter()
    for st in S:
        for i, (s, d) in enumerate(st):
            if a.focus in s:
                callee[st[i-1][0] if i else "<self>"] += 1
                if i + 1 < len(st): caller[st[i+1][0]] += 1
                break
    show(f"callees of {a.focus}", callee); show(f"callers of {a.focus}", caller)
