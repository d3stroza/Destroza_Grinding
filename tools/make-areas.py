#!/usr/bin/env python3
"""Builds Destroza_Grinding/AreaData.lua: the outline of every spot for the minimap, the world map and the website.
  make-areas.py <folder from export-world.lua> <Destroza_Grinding folder>     (needs shapely)
The whole connected group of mobs at a spot (group()), or its dense part where the mobs stand
too far apart to form one (dense()). Points in yards from the spot: east, south."""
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


WIDEST = 450         # yards: a group that is larger gets cut where its mobs stand thinnest


def group(pts, taken):
    """All mobs that stand together with those at the spot. Separate patches stay out, and so do
    the mobs that another spot is made of (taken)."""
    near = [p for p in pts if far(p, (0, 0)) < 420 and p not in taken]
    for link in (45, 40, 35, 30, 25):
        beside = {p: [q for q in near if q != p and far(p, q) < link] for p in near}
        best, left = [], set(near)
        for start in sorted(near, key=lambda p: -len(beside[p])):
            if start not in left:
                continue
            left.discard(start)
            part = [start]
            for p in part:
                if len(beside[p]) >= 3:             # a thin row of mobs does not connect two groups
                    for q in beside[p]:
                        if q in left:
                            left.discard(q)
                            part.append(q)
            if len(part) > len(best) and min(far(p, (0, 0)) for p in part) < 110:
                best = part
        if max((far(p, q) for p in best for q in best), default=0) <= WIDEST:
            return best
    return []


def walk(pts):
    """Yards from one mob to the next on the way through all of them, always to the nearest one left"""
    left, at, way = set(pts[1:]), pts[0], 0
    while left:
        to = min(left, key=lambda p: far(at, p))
        way, at = way + far(at, to), to
        left.discard(to)
    return way / (len(pts) - 1)


# whole=true in the lists: a place where you walk through everything, so all its mobs and not only the dense part
whole = {m[1] for name in ("Data", "VideoSpots", "GoldSpots") for m in re.finditer(r'id="([\w-]+)"[^\n]*\bwhole=true', open("%s/%s.lua" % (addon, name)).read())}
# area=150: everything within so many yards, for a part of a place that is full of the same mobs
part_of = {m[1]: int(m[2]) for name in ("Data", "VideoSpots", "GoldSpots") for m in re.finditer(r'id="([\w-]+)"[^\n]*\barea=(\d+)', open("%s/%s.lua" % (addon, name)).read())}
spawns = {}
for line in open(W + "/spawns.tsv"):
    i, m, x, y = line.split("\t")
    spawns.setdefault((m, i), set()).add((round(float(x), 1), round(float(y), 1)))
parts = {m[1] for m in re.finditer(r'^\["([\w-]+)"\]=\{with=', open(addon + "/MergedSpots.lua").read(), re.M)}
out, none, corners, cores, counts, ways, spots = [], [], 0, {}, [], [], []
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
    core = [p for p in pts if far(p, (0, 0)) < part_of.get(sid, 420)] if sid in whole or sid in part_of else dense(pts, 0 if sid in parts else n)
    spots.append((sid, m, x, y, w, h, n, f, pts, core))
# what each spot is made of, as places on the map
made = {}
for sid, m, x, y, w, h, n, f, pts, core in spots:
    for a, b in core:
        made.setdefault((m, round(a / w * 100 + x, 1), round(b / h * 100 + y, 1)), set()).add(sid)
for sid, m, x, y, w, h, n, f, pts, core in spots:
    if sid not in whole and sid not in part_of:
        own = set(core)
        taken = {(a, b) for a, b in pts if (a, b) not in own and made.get((m, round(a / w * 100 + x, 1), round(b / h * 100 + y, 1)))}
        all_of_it = group(pts, taken)
        if len(all_of_it) >= len(core):
            core = all_of_it
    if not core:
        none.append(f[15])
        continue
    if len(core) > n > 0 and m != "2548":
        counts.append('["%s"]=%d,' % (sid, len(core)))
    if len(core) >= 5 and n > 0 and m != "2548":     # n = 0 and the Riverglades: sightings by players, the same mob at many places
        ways.append('["%s"]=%d,' % (sid, round(walk(core))))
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
if __name__ == "__main__":          # make-mobs.py only wants the mobs of each spot
    with open(addon + "/AreaData.lua", "w") as o:
        o.write("-- Destroza Grinding - AreaData: the outline of the connected mobs of every spot,\n"
                "-- in yards from the spot: east, south, east, south, ... Made by tools/make-areas.py\n"
                "local _, ns = ...\n\nns.AREAS = {\n" + "\n".join(out) + "\n}\n\n"
                "-- How many mobs stand in there, where that is more than the lists say. The camp\n"
                "-- then has that many more kills in an hour too.\n"
                "local MOBS = {\n" + "\n".join(counts) + "\n}\n"
                "for _, s in ipairs(ns.SPOTS) do\n"
                "    local n = MOBS[s.id]\n"
                "    if n and not s.real and (s.n or 0) > 0 and n > s.n then s.kph, s.n = s.kph and math.floor(s.kph * n / s.n + 0.5), n end\n"
                "end\n\n"
                "-- Yards from one mob to the next\n"
                "ns.WAYS = {\n" + "\n".join(ways) + "\n}\n")
    print(len(out), "areas,", corners / len(out), "corners each, none:", none)
