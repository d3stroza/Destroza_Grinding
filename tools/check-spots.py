#!/usr/bin/env python3
"""Finds mobs that stand in a camp but are missing in its line, and adds them.
  check-spots.py <ClassicDB .sql.gz> <folder from export-world.lua, written without MergedSpots.lua> <Destroza_Grinding folder> [write]
A kind of mob belongs to a spot if it makes up 8% of the mobs within 60 yards (and 3 of them, or 2 in a small camp) and is
within 3 levels; mobs that are new in Forever from 5 sightings on. Single named mobs do not. Also replaces ids that do not stand there by the id of the same name that does.
Afterwards build everything again (order: see make-camps.py)."""
import collections, math, os, re, sys

sql, W, addon = sys.argv[1:4]
write = sys.argv[4:] == ["write"]
here = os.path.dirname(os.path.abspath(__file__))
src = open(here + "/make-camps.py").read()
base = {"__name__": "camps"}
argv, sys.argv = sys.argv, ["make-camps.py", sql, W, addon]
exec(src[:src.index("\ntarget = ")], base)               # its loaders: N, G, classic, respawn
sys.argv = argv
N, G, classic, respawn, Z = base["N"], base["G"], base["classic"], base["respawn"], base["Z"]
SINGLE = re.compile(r"Jailor Borhuin|Farmer Getz|Krom'Grul|Prospector Khazgorm|Headsplitter|Captain Beld|Lord Melenas|Spectral Attendant|Baron Vardus")
NOT_HERE = {("1424-296-553", "Giant Moss Creeper")}       # above the mine, not in it
SIZE = {2548: (4850, 3233)}

raw = collections.defaultdict(set)
for line in open(W + "/spawns.tsv"):
    i, m, x, y = line.split("\t")
    if int(i) in N:
        raw[int(m)].add((int(i), float(x), float(y)))
changed = 0
for name in ("Data", "VideoSpots", "GoldSpots") + (() if write else ("CampSpots",)):      # make-camps.py does it itself
    path = "%s/%s.lua" % (addon, name)
    text = open(path, newline="").read()

    def fix(match):
        global changed
        line = match[0]
        get = lambda k, t=float: t(re.search(r"\b%s=([-\d.]+)" % k, line)[1])
        ids = [int(i) for i in re.search(r"\bids=\{([^}]*)\}", line)[1].split(",") if i.strip()] if "ids={" in line else []
        if not ids or not re.search(r"\bn=\d", line):
            return line
        mobs = re.findall(r'"([^"]*)"', re.search(r"\bmobs=\{([^}]*)\}", line)[1])
        m, side = int(get("map")), re.search(r'side="(\w)"', line)[1]
        w, h = SIZE.get(m) or (Z[m][1:] if m in Z else (None, None))
        if not w or len(ids) != len(mobs):
            return line
        sid = re.search(r'id="([\w-]+)"', line)[1]
        x0, y0, avg, n = get("x"), get("y"), get("avg"), int(get("n"))
        spots = collections.defaultdict(set)              # mob -> places within 60 yards
        for i, x, y in raw[m]:
            dx, dy = (x - x0) * w / 100, (y - y0) * h / 100
            if math.hypot(dx, dy) <= 60:
                spots[i].add((round(dx / 2), round(dy / 2)))
        say, new = [], list(ids)
        for k, i in enumerate(ids):                     # the same mob under another id
            twin = max((j for j in spots if j not in new and N[j][0] == mobs[k] and G.get(j)), key=lambda j: len(spots[j]), default=None)
            if twin and len(spots[twin]) > 2 * len(spots.get(i, ())):
                say.append("%s %d -> %d" % (mobs[k], i, twin))
                new[k] = twin
        own = set().union(*(spots.get(i, set()) for i in new))
        fits = lambda i: G.get(i) and (N[i][4] == "nil" or (side, N[i][4]) in (("H", "A"), ("A", "H")))
        others = {i: p for i, p in spots.items() if i not in new and fits(i) and N[i][0] not in mobs and not SINGLE.search(N[i][0]) and (sid, N[i][0]) not in NOT_HERE
                  and abs((N[i][1] + N[i][2]) / 2 - avg) <= 3}
        total = sum(len(p) for p in others.values()) + sum(len(spots.get(i, ())) for i in new)
        add = sorted((i for i, p in others.items() if len(p) >= (5 if classic(i) is None else 3 if total >= 15 else 2) and len(p) >= total * 0.08), key=lambda i: -len(others[i]))
        add = add[:max(0, 8 - len(new))]
        if len(own) < 5 and len(add) and sum(len(others[i]) for i in add) > 2 * len(own):
            add = [] if not own else add                  # the camp itself lies somewhere else
        if not add and not say:
            return line
        more = set()
        for i in add:
            say.append("+ %s %d-%d x%d" % (N[i][0], N[i][1], N[i][2], len(others[i])))
            if classic(i) == i:                           # points of new mobs are sightings, they say nothing about the number
                more |= others[i] - own
        new += add
        mobs = mobs + [N[i][0] for i in add]
        line = re.sub(r"\bids=\{[^}]*\}", lambda _: "ids={%s}" % ", ".join(map(str, new)), line)
        line = re.sub(r"\bmobs=\{[^}]*\}", lambda _: "mobs={%s}" % ", ".join('"%s"' % b for b in mobs), line)
        if add:
            lo, hi = min([int(get("lo"))] + [N[i][1] for i in add]), max([int(get("hi"))] + [N[i][2] for i in add])
            k = {i: len(others[i]) for i in add}
            a = (avg * max(len(own), n, 1) + sum((N[i][1] + N[i][2]) / 2 * c for i, c in k.items())) / (max(len(own), n, 1) + sum(k.values()))
            line = re.sub(r"\blo=\d+", "lo=%d" % lo, line)
            line = re.sub(r"\bhi=\d+", "hi=%d" % hi, line)
            line = re.sub(r"\bavg=[\d.]+", "avg=%.1f" % a, line)
        if more and n:
            resp, kph = get("resp"), get("kph")
            times = [(respawn[i], len(others[i])) for i in add if i in respawn]
            both = n + len(more)
            r2 = (resp * n + sum(t * c for t, c in times) / sum(c for _, c in times) * len(more)) / both if resp and times else resp
            k2 = round(kph * n / max(n, 1) + sum(3600 / t * c for t, c in times) * len(more) / max(1, sum(c for _, c in times))) if resp and times else round(kph * both / n)
            say.append("n %d -> %d, kph %d -> %d" % (n, both, kph, k2))
            line = re.sub(r"\bn=\d+", "n=%d" % both, line)
            line = re.sub(r"\bresp=\d+", "resp=%d" % round(r2), line)
            line = re.sub(r"\bkph=\d+", "kph=%d" % k2, line)
        changed += 1
        print("%-10s %-14s %-38s %s" % (name, sid, re.search(r'name="([^"]*)"', line)[1], "; ".join(say)))
        return line

    text = re.sub(r'\{ ?id="[^\n]*', fix, text)
    if write:
        open(path, "w", newline="").write(text)
print(changed, "spots")
