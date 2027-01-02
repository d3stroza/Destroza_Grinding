#!/usr/bin/env python3
"""Builds web/data.json for the website: where the zones lie on the continents,
pictures of the mobs and a price list.
  make-web.py <ClassicDB .sql.gz> <folder from export-world.lua> <areas.tsv: area id, map id> <prices.tsv> <repo> [OpenMap checkout]
Zones: both the spawn list (percent of the zone map) and the Classic database
(world yards) know the same mobs, so the corner of a zone is the value most
pairs of them agree on."""
import collections, gzip, json, re, sys

sql, W, areas, prices, repo = sys.argv[1:6]
openmap = sys.argv[6] if len(sys.argv) > 6 else None
addon = repo + "/Destroza_Grinding"
text = gzip.open(sql, "rt", errors="replace").read()


def rows(table):
    i = text.index("CREATE TABLE `%s` (" % table)
    cols = re.findall(r"^  `(\w+)`", text[i:text.index("\n)", i)], re.M)
    for m in re.finditer(r"INSERT INTO `%s` VALUES (.*?);\n" % table, text, re.S):
        for r in re.findall(r"\(((?:'(?:[^'\\]|\\.)*'|[^()'])*)\)", m[1]):
            yield dict(zip(cols, [v.strip("'") for v in re.findall(r"'(?:[^'\\]|\\.)*'|[^,]+", r)]))


size = {}
for line in open(W + "/zones.tsv"):
    a, b, c, d = line.rstrip("\n").split("\t")
    if c != "nil":
        size[int(a)] = (b, float(c), float(d))
pct = collections.defaultdict(lambda: collections.defaultdict(list))
for line in open(W + "/spawns.tsv"):
    i, m, x, y = line.split("\t")
    pct[int(m)][int(i)].append((float(x), float(y)))
world = collections.defaultdict(list)
for r in rows("creature"):
    if r["map"] in "01" and r["id"] != "0":
        world[int(r["id"])].append((int(r["map"]), float(r["position_x"]), float(r["position_y"])))
area = {}
for line in open(areas):
    a, m = map(int, line.split())
    area.setdefault(m, a)
# the lowest id is a place inside these zones, not the zone
area.update({1429: 12, 1436: 40, 1434: 33, 1428: 46})

zones = {}
for m, mobs in pct.items():
    if m not in size:
        continue
    name, w, h = size[m]
    votes = collections.Counter()
    for i, pts in mobs.items():
        if len(pts) > 60:
            continue
        for c, wx, wy in world.get(i, ()):
            for x, y in pts:       # left edge = world y at 0 %, top edge = world x at 0 %
                votes[c, round((wy + x / 100 * w) / 20), round((wx + y / 100 * h) / 20)] += 1
    if not votes:
        continue
    (c, l, t), n = votes.most_common(1)[0]
    near = [(wy + x / 100 * w, wx + y / 100 * h) for i, pts in mobs.items() if len(pts) <= 60 for k, wx, wy in world.get(i, ()) if k == c
            for x, y in pts if abs((wy + x / 100 * w) / 20 - l) < 2 and abs((wx + y / 100 * h) / 20 - t) < 2]
    left, top = (sorted(v)[len(v) // 2] for v in zip(*near))
    zones[m] = {"name": name, "area": area.get(m), "c": c, "l": round(left), "t": round(top), "w": w, "h": h, "votes": len(near)}

# new in Forever: from the client's UiMapAssignment
zones[2548] = {"name": "Riverglades", "area": 16591, "c": 0, "l": -1892, "t": -6467, "w": 4850, "h": 3233}

C = {int(r["Entry"]): r for r in rows("creature_template")}
byname = {}
for i, r in C.items():
    byname.setdefault(r["Name"].replace("\\'", "'"), i)
npc = {l.split("\t")[0]: l.split("\t")[1] for l in open(W + "/npc.tsv")}
mobs = {}
ids = set()
for f in ("Data", "VideoSpots", "GoldSpots", "CampSpots", "MergedSpots"):
    for m in re.finditer(r"\bids=\{([\d, ]+)\}", open("%s/%s.lua" % (addon, f)).read()):
        ids |= {int(x) for x in m[1].split(",")}
for i in sorted(ids):
    k = i if i in C else byname.get(npc.get(str(i)))
    if k and int(C[k]["ModelId1"]):
        mobs[i] = int(C[k]["ModelId1"])

# every spawn point of the mobs of the spots: { map: { mob: [x, y, ...] } } in 1/10 %
spawn = collections.defaultdict(dict)
n = 0
for m, by in pct.items():
    for i, pts in by.items():
        if i in ids:
            flat = [round(v * 10) for p in sorted({(round(x, 1), round(y, 1)) for x, y in pts}) for v in p]
            spawn[m][i] = flat
            n += len(flat) // 2
json.dump(spawn, open(repo + "/web/spawns.json", "w"), separators=(",", ":"))
print(n, "spawn points")

want = {int(x) for x in re.findall(r"^\[(\d+)\]=\{\"", open(addon + "/LootData.lua").read(), re.M)}
prep = open(addon + "/PrepData.lua").read()
want |= {int(x) for x in re.findall(r"\bid=(\d+)", prep)}
for m in re.finditer(r"\bm=\{([\d, ]+)\}", prep):
    want |= {int(x) for x in m[1].split(",")[::2]}
seen = collections.defaultdict(list)
for line in open(prices):
    f = line.split("\t")
    if int(f[1]) in want:
        seen[int(f[1])].append(int(f[2]))
price = {i: sorted(v)[len(v) // 2] for i, v in sorted(seen.items())}
json.dump({"zones": zones, "mobs": mobs, "prices": price}, open(repo + "/web/data.json", "w"), separators=(",", ":"))
# Seamless zones: how far each zone map reaches, traced by OpenMap
# (https://github.com/openmap-world/openmap, MIT). Wowhead has no picture of
# Riverglades, so that one is cut out of OpenMap's tiles of the world.
if openmap:
    import os
    from PIL import Image
    tex = openmap + "/OpenMap/Media/Textures/Forever/"
    os.makedirs(repo + "/web/masks", exist_ok=True)
    for f in os.listdir(tex + "MapTerritory"):
        if f.endswith(".tga"):
            im = Image.open(tex + "MapTerritory/" + f).convert("RGBA").getchannel("A").resize((400, 267), Image.LANCZOS)
            out = Image.new("LA", im.size, 255)
            out.putalpha(im)
            out.save("%s/web/masks/%s.png" % (repo, f[:-4]), optimize=True)
    # cities: for the givers of the dungeon quests. Darnassus has no outline there
    from PIL import ImageDraw, ImageFilter
    for m in range(1453, 1459):
        f = "%sMapCityMask/%d.tga" % (tex, m)
        if os.path.exists(f):
            a = Image.open(f).convert("RGBA").getchannel("A").resize((400, 267), Image.LANCZOS)
        else:
            a = Image.new("L", (400, 267), 0)
            ImageDraw.Draw(a).rounded_rectangle((28, 12, 372, 255), 30, fill=255)
            a = a.filter(ImageFilter.GaussianBlur(7))
        out = Image.new("LA", a.size, 255)
        out.putalpha(a)
        out.save("%s/web/masks/%d.png" % (repo, m), optimize=True)
    # bounds on the client's world map (947) and in the world: UiMapAssignment
    z = zones[2548]
    scale = 16
    x = (0.5505 + (8000 - z["l"]) / 15466.7 * 0.3461) * 1002 * scale
    y = (0.0994 + (6933.3 - z["t"]) / 22933.3 * 0.7697) * 668 * scale
    w, h = z["w"] / 15466.7 * 0.3461 * 1002 * scale, z["h"] / 22933.3 * 0.7697 * 668 * scale
    big = Image.new("RGB", (round(w), round(h)), (60, 66, 52))
    for i in range(int(x // 510), int((x + w) // 510) + 1):
        for j in range(int(y // 510), int((y + h) // 510) + 1):
            f = tex + "MapZones/%d_%d.blp" % (i, j)
            if os.path.exists(f):
                t = Image.open(f).convert("RGBA")
                big.paste(t, (round(i * 510 - x), round(j * 510 - y)), t)
    big.resize((1200, 800), Image.LANCZOS).save(repo + "/web/2548.jpg", quality=86)
for m, z in sorted(zones.items()):
    print(m, z)
print(len(mobs), "of", len(ids), "mobs with a picture;", len(price), "of", len(want), "prices")
