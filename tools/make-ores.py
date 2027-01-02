#!/usr/bin/env python3
"""Adds ns.ORES to Destroza_Grinding/AreaData.lua: which ore veins can stand inside the area of a spot.
  make-ores.py <folder from export-world.lua> <Destroza_Grinding folder> [list]      after make-areas.py
The veins come from QuestieDB (ores.tsv, written by export-world.lua). Only some of the places
have a vein at the same time."""
import collections, re, sys
from shapely.geometry import Point, Polygon

W, addon = sys.argv[1:3]
LEAST = 4            # places for veins that make it a mining spot
NEAR = 15            # yards around the area: veins stand at the walls
veins = collections.defaultdict(set)
for line in open(W + "/ores.tsv"):
    name, m, x, y = line.rstrip("\n").split("\t")
    veins[m].add((re.sub("^(Ooze Covered|Poor) ", "", name), round(float(x), 1), round(float(y), 1)))
text = open(addon + "/AreaData.lua").read().split("\n-- Ore veins")[0].rstrip("\n") + "\n"
areas = {m[1]: list(map(int, m[2].split(","))) for m in re.finditer(r'\["([\w-]+)"\]="([-\d,]+)"', text)}
rows = []
for line in open(W + "/fields.tsv"):
    f = line.rstrip("\n").split("\t")
    w, h = ("4850", "3233") if f[1] == "2548" else (f[4], f[5])
    if f[0] not in areas or w == "nil":
        continue
    a = areas[f[0]]
    shape = Polygon(list(zip(a[::2], a[1::2]))).buffer(NEAR)
    x, y, w, h = float(f[2]), float(f[3]), float(w), float(h)
    at = collections.defaultdict(set)
    for name, a, b in veins[f[1]]:
        p = Point((a - x) / 100 * w, (b - y) / 100 * h)
        if shape.contains(p):
            at[round(p.x / 4), round(p.y / 4)].add(name)        # one place, several kinds of ore
    if len(at) >= (1 if "list" in sys.argv else LEAST):
        kinds = collections.Counter(n for v in at.values() for n in v)
        # silver, gold and truesilver only replace a normal vein now and then: last
        order = sorted((n for n, k in kinds.items() if k >= 2 or len(kinds) == 1), key=lambda n: (bool(re.match("Silver|Gold|True", n)), -kinds[n], n))
        names = list(dict.fromkeys(re.sub("^(Small|Rich|Heavy) | (Mineral )?(Vein|Deposit)$", "", n) for n in order))[:3]
        rows.append((len(at), f[0], f[15], names or [kinds.most_common(1)[0][0].split()[0]], shape.area))
if "list" in sys.argv:
    for r in sorted(rows, reverse=True):
        print(r[0], r[1], r[2], r[3], round(r[4] / 1000))
    sys.exit()
with open(addon + "/AreaData.lua", "w") as o:
    o.write(text + "\n-- Ore veins: places inside the area where one can stand, and which. Made by tools/make-ores.py\nns.ORES = {\n"
            + "\n".join('["%s"]={%d,"%s"},' % (r[1], r[0], ", ".join(r[3])) for r in rows) + "\n}\n")
print(len(rows), "spots with ore")
