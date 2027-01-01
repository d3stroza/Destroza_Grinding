#!/usr/bin/env python3
"""Builds Destroza_Grinding/AreaData.lua: the outline of every spot for the minimap and the world map.
  make-areas.py <folder from export-world.lua> <Destroza_Grinding folder>     (needs shapely)
Same dense part as on the website (dense() in web/app.js). Points in yards from the spot: east, south."""
import math, re, sys
from shapely.geometry import Point
from shapely.ops import unary_union

W, addon = sys.argv[1:3]
ROOM = 32            # yards around the mobs


def far(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def dense(pts, want):
    here = (0, 0)
    around = [p for p in pts if far(p, here) < 420]
    if not around:
        return []
    company = {p: sum(far(p, q) < 60 for q in around) for p in around}
    close = [p for p in around if far(p, here) < 110]
    seed = max(close, key=lambda p: company[p] - far(p, here) / 40) if close else min(around, key=lambda p: far(p, here))
    core = [seed] + [p for p in around if p != seed and (far(p, here) < 62 or far(p, seed) < 62)]
    have = set(core)
    for p in core:
        for q in around:
            if q not in have and far(p, q) < 50 and far(q, seed) < 150 and company[q] >= company[seed] * 0.5:
                have.add(q)
                core.append(q)
    while len(core) < want:
        best = min(((far(p, q), q) for q in around if q not in have and far(q, seed) < 150 for p in core), default=(99e9, None))
        if best[0] >= 100:
            break
        have.add(best[1])
        core.append(best[1])
    return core


# whole=true in the lists: a place where you walk through everything, so all its mobs and not only the dense part
whole = {m[1] for name in ("Data", "VideoSpots", "GoldSpots") for m in re.finditer(r'id="([\w-]+)"[^\n]*\bwhole=true', open("%s/%s.lua" % (addon, name)).read())}
spawns = {}
for line in open(W + "/spawns.tsv"):
    i, m, x, y = line.split("\t")
    spawns.setdefault((m, i), set()).add((round(float(x), 1), round(float(y), 1)))
parts = {m[1] for m in re.finditer(r'^\["([\w-]+)"\]=\{with=', open(addon + "/MergedSpots.lua").read(), re.M)}
out, none, corners, cores = [], [], 0, {}
for line in open(W + "/fields.tsv"):
    f = line.rstrip("\n").split("\t")
    sid, m, x, y, w, h, n = f[0], f[1], float(f[2]), float(f[3]), f[4], f[5], int(float(f[10]))
    if m == "2548":      # Riverglades: size from the client, QuestieDB has none
        w, h = 4850, 3233
    if w == "nil":
        none.append(f[15])
        continue
    w, h = float(w), float(h)
    pts = sorted({((a - x) / 100 * w, (b - y) / 100 * h) for i in f[13].split(",") for a, b in spawns.get((m, i), ())})
    core = [p for p in pts if far(p, (0, 0)) < 420] if sid in whole else dense(pts, 0 if sid in parts else n)
    if not core:
        none.append(f[15])
        continue
    core_ids = f[13].split(",")
    at = {((a - x) / 100 * w, (b - y) / 100 * h): k + 1 for k, i in reversed(list(enumerate(core_ids))) for a, b in spawns.get((m, i), ())}
    cores[sid] = [(a, b, at[a, b]) for a, b in core]
    # grow, then shrink: closes the gaps between the mobs
    shape = unary_union([Point(p).buffer(ROOM + 26) for p in core]).buffer(-26)
    if shape.geom_type != "Polygon":
        shape = unary_union([Point(p).buffer(ROOM + 60) for p in core]).buffer(-60)
    if shape.geom_type != "Polygon":
        shape = shape.convex_hull
    ring = list(shape.simplify(3).exterior.coords)[:-1]
    corners += len(ring)
    out.append('["%s"]="%s",' % (sid, ",".join("%d,%d" % (round(a), round(b)) for a, b in ring)))
with open(addon + "/AreaData.lua", "w") as o:
    o.write("-- Destroza Grinding - AreaData: the outline of the dense part of every spot,\n"
            "-- in yards from the spot: east, south, east, south, ... Made by tools/make-areas.py\n"
            "local _, ns = ...\n\nns.AREAS = {\n" + "\n".join(out) + "\n}\n")
print(len(out), "areas,", corners / len(out), "corners each, none:", none)
