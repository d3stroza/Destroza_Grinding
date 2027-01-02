#!/usr/bin/env python3
"""Builds Destroza_Grinding/LootData.lua: what the mobs of the spots drop.

  make-loot.py <ClassicDB .sql.gz> <folder from export-world.lua> <prices.tsv> <LootData.lua>

ClassicDB: https://github.com/cmangos/classic-db (Full_DB). prices.tsv: house, item id, lowest
price, median, number listed - from Naowh Forever's saved scans. The addon asks for live prices;
the ones here are only the yardstick against joke listings and the fallback without a scan.
"""
import collections, gzip, math, re, sys

sql = gzip.open(sys.argv[1], "rt", encoding="utf8", errors="replace").read()
folder, pricefile, target = sys.argv[2:5]


def rows(table):
    m = re.search(r"CREATE TABLE `%s` \((.*?)\n\) ENGINE" % table, sql, re.S)
    cols = re.findall(r"^  `(\w+)`", m.group(1), re.M)
    for ins in re.finditer(r"INSERT INTO `%s`[^V]*VALUES\s*(.*?);\n" % table, sql, re.S):
        s, i = ins.group(1), 0
        while i < len(s):
            if s[i] != "(":
                i += 1
                continue
            i += 1
            row = []
            while True:
                if s[i] == "'":
                    j, buf = i + 1, []
                    while s[j] != "'" or s[j + 1:j + 2] == "'":
                        if s[j] in "\\'":
                            buf.append(s[j + 1])
                            j += 2
                        else:
                            buf.append(s[j])
                            j += 1
                    row.append("".join(buf))
                    i = j + 1
                else:
                    j = i
                    while s[j] not in ",)":
                        j += 1
                    row.append(s[i:j].strip())
                    i = j
                i += 1
                if s[i - 1] == ")":
                    break
            yield dict(zip(cols, row))


def loot(table):
    d = collections.defaultdict(list)
    for r in rows(table):
        d[int(r["entry"])].append((int(r["item"]), float(r["ChanceOrQuestChance"]), int(r["groupid"]),
                                   int(r["mincountOrRef"]), int(r["maxcount"])))
    return d


mobs = {int(r["Entry"]): r for r in rows("creature_template")}
items = {int(r["entry"]): r for r in rows("item_template")}
drops, refs = loot("creature_loot_template"), loot("reference_loot_template")
memo = {}


def expect(table, entry, depth=0):
    """item -> average number per kill"""
    key = (table is refs, entry)
    if key not in memo:
        out, groups = collections.Counter(), collections.defaultdict(list)

        def add(item, p, lo, hi):
            if lo >= 0:
                out[item] += p * (lo + hi) / 2
            elif depth < 6:
                for k, v in expect(refs, -lo, depth + 1).items():
                    out[k] += v * p * max(1, hi)
        for item, chance, group, lo, hi in table.get(entry, []):
            if chance < 0:
                continue            # quest items
            if group:
                groups[group].append((item, chance, lo, hi))
            else:
                add(item, chance / 100, lo, hi)
        for es in groups.values():
            rest = max(0, 100 - sum(e[1] for e in es))
            even = sum(1 for e in es if e[1] == 0)
            for item, chance, lo, hi in es:
                add(item, (chance or rest / even) / 100, lo, hi)
        memo[key] = out
    return memo[key]


table = {i: expect(drops, int(m["LootId"])) for i, m in mobs.items() if int(m["LootId"])}
sources = collections.Counter(item for t in table.values() for item in t)
price = collections.defaultdict(list)
for line in open(pricefile):
    _, item, low, median, n = line.split("\t")
    price[int(item)].append((min(float(low), float(median)), int(n)))


def num(item, col):
    return int(items[item][col])


def reference(item):
    """auction price to reckon with, 0 = only the vendor buys it"""
    q, cls = num(item, "Quality"), num(item, "class")
    if q == 0 or num(item, "bonding") == 1:
        return 0
    if cls in (2, 4) and (q < 3 or sources[item] > 60):
        return 0                    # white and green gear hardly sells; world drops are the same everywhere
    if cls == 9 and sources[item] > 60:
        return 0
    seen = price.get(item, [])
    return min(p for p, _ in seen) if sum(n for _, n in seen) >= 6 else 0


CUT = 0.95
data, used, by_name = {}, set(), {m["Name"]: i for i, m in mobs.items() if i in table}
spots = [l.rstrip("\n").split("\t") for l in open(folder + "/spots.tsv")]
spawns = collections.defaultdict(list)
for line in open(folder + "/spawns.tsv"):
    i, m, x, y = line.split("\t")
    spawns[int(m)].append((float(x), float(y), int(i)))

# counted in a combat log instead of player sightings
COUNTED = {"2548-484-486": {256798: 113, 254560: 89, 257017: 28, 262169: 23, 256952: 122, 261710: 11}}
DOUBTFUL = {(8525, 12808)}      # 85% Essence of Undeath, 7% on every other undead: too few kills behind it
for s in spots:
    for i, name in zip([int(x) for x in s[6].split(",") if x], s[7].split(",")):
        src = i if i in table else by_name.get(name)      # new Forever ids of a Classic mob
        if src is None or i in data:
            continue
        base, listed = (int(mobs[src]["MinLootGold"]) + int(mobs[src]["MaxLootGold"])) / 2, []
        for item, r in table[src].items():
            if (src, item) in DOUBTFUL or item not in items or num(item, "class") == 12 or num(item, "bonding") == 4:
                continue
            sell, ref = num(item, "SellPrice"), reference(item)
            if ref * CUT > sell and ref * CUT * r >= 3:
                listed.append((ref * CUT * r, item, r))
            elif sell * r >= 25:
                listed.append((sell * r, item, r))
            else:
                base += sell * r
        listed.sort(reverse=True)
        for _, item, r in listed[14:]:
            base += num(item, "SellPrice") * r
        data[i] = (base, listed[:14])
        used.update(item for _, item, _ in listed[:14])

with open(target, "w", newline="\n") as f:
    f.write("-- Destroza Grinding - LootData: what the mobs of the spots drop. GENERATED by tools/make-loot.py.\n"
            "-- Drop rates: cmangos classic-db (Classic; checked against Wowhead's WoW Forever counts).\n"
            "--   LOOT_ITEMS[item] = { name, vendor price, auction price to reckon with (0 = vendor only) }\n"
            "--   LOOT[mob] = { coins + small vendor loot per kill in copper, item, number per kill, ... }\n"
            "--   CAMP_MIX[spot] = how many of each of its mobs stand there, in the order of its ids\n"
            "local _, ns = ...\n\nns.LOOT_ITEMS = {\n")
    for i in sorted(used):
        f.write('[%d]={"%s",%d,%d},\n' % (i, items[i]["name"].replace('"', '\\"'), num(i, "SellPrice"), round(reference(i))))
    f.write("}\n\nns.LOOT = {\n")
    for i in sorted(data):
        base, ls = data[i]
        f.write("[%d]={%d%s},\n" % (i, round(base), "".join(",%d,%s" % (item, ("%.5f" % r).rstrip("0").lstrip("0")) for _, item, r in ls)))
    f.write("}\n\nns.CAMP_MIX = {\n")
    # joined camps: count around every one of them
    import os
    folder, place, parts = os.path.dirname(target), {}, {}
    for name in ("Data", "VideoSpots", "GoldSpots", "CampSpots"):
        for m in re.finditer(r'id="([\w-]+)"[^\n]*?\bx=([\d.]+), *y=([\d.]+)', open("%s/%s.lua" % (folder, name)).read()):
            place[m[1]] = (float(m[2]), float(m[3]))
    for m in re.finditer(r'^\["([\w-]+)"\]=\{with=\{([^}]*)\}', open(folder + "/MergedSpots.lua").read(), re.M):
        parts[m[1]] = re.findall(r'"([\w-]+)"', m[2])
    for s in spots:
        ids = [int(x) for x in s[6].split(",") if x]
        if len(ids) < 2:
            continue
        x, y, w, h = map(float, s[2:6])
        middles = [(x, y)] + [place[o] for o in parts.get(s[0], ()) if o in place]
        near = collections.Counter(i for px, py, i in spawns[int(s[1])]
                                   if any(math.hypot((px - a) * w / 100, (py - b) * h / 100) <= 75 for a, b in middles))
        near = COUNTED.get(s[0]) and collections.Counter(COUNTED[s[0]]) or near
        if any(near[i] for i in ids):
            f.write('["%s"]={%s},\n' % (s[0], ",".join(str(near[i]) for i in ids)))
    f.write("}\n")
print(len(data), "mobs,", len(used), "items; without loot:", [s[8] for s in spots if s[6] and not any(int(i) in data for i in s[6].split(","))])
