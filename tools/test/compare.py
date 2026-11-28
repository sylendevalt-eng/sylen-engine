#!/usr/bin/env python3
"""Side-by-side comparison of two sets of screenshots (e.g. before/after a change).
usage: compare.py <dirA> <prefixA> <dirB> <prefixB> name... -> /tmp/ce-compare.png"""
import sys
from PIL import Image
a_dir, a_pre, b_dir, b_pre, names = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5:]
rows = []
for n in names:
    a = Image.open(f"{a_dir}/{a_pre}_{n}.png").resize((480, 270)); b = Image.open(f"{b_dir}/{b_pre}_{n}.png").resize((480, 270))
    r = Image.new("RGB", (960, 270)); r.paste(a, (0, 0)); r.paste(b, (480, 0)); rows.append(r)
out = Image.new("RGB", (960, 270 * len(rows)))
for i, r in enumerate(rows): out.paste(r, (0, 270 * i))
out.save("/tmp/ce-compare.png"); print("/tmp/ce-compare.png")
