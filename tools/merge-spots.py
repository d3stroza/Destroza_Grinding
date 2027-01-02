#!/usr/bin/env python3
"""Builds Destroza_Grinding/MergedSpots.lua: camps side by side are one spot.

  merge-spots.py <folder from export-world.lua, written without MergedSpots.lua> <Destroza_Grinding folder>

A spot takes in its neighbours with mobs of about the same level: up to 170 yards away, up to 250
when the same kind of mob stands there. The number of mobs is counted again for the joined area.
"""
import collections, math, re, sys

W, addon = sys.argv[1], sys.argv[2]
NEAR, FAMILY, LEVELS, RADIUS = 170, 250, 2.0, 60
# caves with other mobs on top of them: you can not pull both together
ALONE = {"1425-575-428"}        # Skulk Rock

seen = collections.defaultdict(lambda: collections.defaultdict(set))
raw = [l.split("\t") for l in open(W + "/spawns.tsv")]
KEYS = "id map x y w h side lo hi avg n resp kph ids mobs name tags note xph gph at".split()
spots = []
for line in open(W + "/fields.tsv"):
    s = dict(zip(KEYS, line.rstrip("\n").split("\t")))
    for k in ("x", "y", "avg"):
        s[k] = float(s[k])
    for k in ("map", "lo", "hi", "n", "resp", "kph"):
        s[k] = int(float(s[k]))
    s["ids"] = [int(i) for i in s["ids"].split(",") if i]
    s["mobs"], s["tags"] = s["mobs"].split(","), set(t for t in s["tags"].split(",") if t)
    if s["w"] != "nil":
        s["px"], s["py"] = s["x"] * float(s["w"]) / 100, s["y"] * float(s["h"]) / 100
    spots.append(s)
size = {s["map"]: (float(s["w"]), float(s["h"])) for s in spots if s["w"] != "nil"}
for i, m, x, y in raw:
    if int(m) in size:
        w, h = size[int(m)]
        x, y = float(x) * w / 100, float(y) * h / 100
        seen[int(m)][round(x / 2), round(y / 2)].add((x, y, int(i)))
points = {m: [(min(v)[0], min(v)[1], {p[2] for p in v}) for v in d.values()] for m, d in seen.items()}
friendly = {int(f[0]): f[5].strip() for f in (l.split("\t") for l in open(W + "/npc.tsv"))}
PLAIN = {"Young", "Lost", "Elder", "Trained", "Honey", "Dust", "Leper", "Savage", "Gray", "Mangy", "Dark", "Rabid", "Greater"}
OWN = re.compile(r" camp( \d+)?$|\(nearby\)")


def one_sided(s):
    """only one side can attack them (not just a low level spot in its zone)"""
    return any(friendly.get(i) in ("A", "H") for i in s["ids"])


def counted(group):
    ids = {i for s in group for i in s["ids"]}
    return [p for p in points.get(group[0]["map"], []) if p[2] & ids
            and any(math.hypot(p[0] - s["px"], p[1] - s["py"]) <= RADIUS for s in group)]


def together(a, b):
    if a["id"] in ALONE or b["id"] in ALONE:
        return False
    if "px" not in a or "px" not in b or a["map"] != b["map"] or ("group" in a["tags"]) != ("group" in b["tags"]):
        return False
    if a["side"] != b["side"] and ("B" not in (a["side"], b["side"]) or one_sided(a) or one_sided(b)):
        return False
    if abs(a["avg"] - b["avg"]) > LEVELS:
        return False
    d = math.hypot(a["px"] - b["px"], a["py"] - b["py"])
    kin = lambda s: {" ".join(m.split()[:-1]) or m for m in s["mobs"]} | set(s["mobs"])
    return d <= NEAR or d <= FAMILY and bool(kin(a) & kin(b))


def lua(s):
    return '"' + s.replace('"', '\\"') + '"'


spots.sort(key=lambda s: (not s["xph"], "video" not in s["tags"], bool(OWN.search(s["name"])), -s["n"], s["id"]))
used, out, final = set(), [], []
for s in spots:
    if s["id"] in used:
        continue
    used.add(s["id"])
    group = [s] + [o for o in spots if o["id"] not in used and together(s, o)]
    used |= {o["id"] for o in group}
    if len(group) == 1:
        final.append((s, None))
        continue
    all_, single = len(counted(group)), sum(len(counted([o])) for o in group)
    ratio = min(1, all_ / single) if single else 1
    new = dict(s)
    known = [o for o in group if o["n"]]
    new["n"] = round(sum(o["n"] for o in known) * ratio)
    timed = [o for o in known if o["resp"] and o["kph"]]
    new["kph"] = max(round(sum(o["kph"] for o in known) * ratio), max(o["kph"] for o in group))
    new["resp"] = round(sum(o["resp"] * o["n"] for o in timed) / sum(o["n"] for o in timed)) if timed else 0
    weight = [max(o["n"], 1) for o in group]
    new["avg"] = round(sum(o["avg"] * w for o, w in zip(group, weight)) / sum(weight), 1)
    new["lo"], new["hi"] = min(o["lo"] for o in group), max(o["hi"] for o in group)
    names, number = {}, collections.Counter()
    for p in counted(group):
        number.update(p[2])
    for o in group:
        for i, name in zip(o["ids"], o["mobs"]):
            names.setdefault(i, name)
    ids, have = [], set()
    for i in sorted(names, key=lambda i: (i not in s["ids"][:1], -number[i], i)):
        if names[i] not in have and len(ids) < 8:
            ids.append(i)
            have.add(names[i])
    new["ids"], new["mobs"] = ids, [names[i] for i in ids]
    most = lambda tag: sum(w for o, w in zip(group, weight) if tag in o["tags"]) * 2 >= sum(weight)
    new["tags"] = {t for t in ("aoe", "cloth", "skin") if most(t)} | {t for o in group for t in o["tags"] if t not in ("aoe", "cloth", "skin")}
    notes = []
    for o in group:
        for part in re.split(r"(?<=[.!?]) (?=[A-Z])", o["note"]):
            if part and part not in notes:
                notes.append(part)
    new["note"] = " ".join(notes)
    if OWN.search(s["name"]) and "(nearby)" not in s["name"]:
        heads = [m.split() for o in group for m in o["mobs"][:1]]
        k = 0
        while all(len(h) > k + 1 and h[k] == heads[0][k] for h in heads):
            k += 1
        if all(h == heads[0] for h in heads):
            new["name"] = " ".join(heads[0]) + " camp"
        elif k > 1 or k and heads[0][0] not in PLAIN:       # a clan or tribe
            new["name"] = " ".join(heads[0][:k]) + " camp"
    new["parts"] = len(group)
    # how far around the spot kills belong to it
    new["reach"] = max(250, round(max(math.hypot(o["px"] - s["px"], o["py"] - s["py"]) for o in group)) + 100)
    final.append((new, group[1:]))

# names: one number for each camp of the same name in a zone, by level
rename, groups = {}, collections.defaultdict(list)
for s, _ in final:
    groups[s["map"], re.sub(r"( camp) \d+$", r"\1", s["name"])].append(s)
for (_, base), l in groups.items():
    if base.endswith(" camp"):
        for k, s in enumerate(sorted(l, key=lambda s: (s["avg"], s["id"]))):
            s["name"] = base if k == 0 else "%s %d" % (base, k + 1)
before = {s["id"]: s["name"] for s in spots}
lines = []
for s, rest in sorted(final, key=lambda e: e[0]["id"]):
    if rest is None:
        continue
    lines.append('[%s]={with={%s},parts=%d,reach=%d,name=%s,side="%s",lo=%d,hi=%d,avg=%.1f,n=%d,resp=%d,kph=%d,mobs={%s},ids={%s},tags={%s}%s},' % (
        lua(s["id"]), ",".join(lua(o["id"]) for o in rest), s["parts"], s["reach"], lua(s["name"]), s["side"], s["lo"], s["hi"], s["avg"], s["n"], s["resp"], s["kph"],
        ",".join(lua(m) for m in s["mobs"]), ",".join(map(str, s["ids"])), ",".join(t + "=true" for t in sorted(s["tags"])),
        ",note=" + lua(s["note"]) if s["note"] else ""))
fields = {l.split("\t")[0]: l.rstrip("\n").split("\t")[15] for l in open(W + "/fields.tsv")}
renamed = ['[%s]=%s,' % (lua(s["id"]), lua(s["name"])) for s, rest in sorted(final, key=lambda e: e[0]["id"]) if rest is None and s["name"] != fields[s["id"]]]
with open(addon + "/MergedSpots.lua", "w", newline="\n") as f:
    f.write("-- Destroza Grinding - MergedSpots: camps side by side are one spot. GENERATED by tools/merge-spots.py.\n"
            "-- with = the camps it takes in; the rest replaces the fields of the spot.\n"
            "local _, ns = ...\n\nlocal MERGE = {\n" + "\n".join(lines) + "\n}\nlocal NAMES = {\n" + "\n".join(renamed) + """
}

ns.MERGED = {}          -- [id of a camp that was taken in] = id of its spot
for id, m in pairs(MERGE) do for _, o in ipairs(m.with) do ns.MERGED[o] = id end end
local list = {}
for _, s in ipairs(ns.SPOTS) do
    if not ns.MERGED[s.id] then
        for k, v in pairs(MERGE[s.id] or {}) do if k ~= "with" then s[k] = v end end
        s.name = NAMES[s.id] or s.name
        list[#list + 1] = s
    end
end
ns.SPOTS = list
""")
print(len(spots), "camps ->", len(final), "spots;", len(lines), "joined, biggest", max(len(r or []) + 1 for _, r in final))
