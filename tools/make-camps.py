#!/usr/bin/env python3
"""Builds Destroza_Grinding/CampSpots.lua and MobTraits.lua.

  make-camps.py <ClassicDB .sql.gz> <folder from export-world.lua> <Destroza_Grinding folder>

CampSpots: dense camps in the spawn data that the hand-picked lists (Data, VideoSpots, GoldSpots) lack.
MobTraits: which mobs use crowd control, curses, diseases or poisons, fight from range, heal, sneak, run away or call for help,
and how much damage they take compared with the usual mob of their level.
Spawns, levels and sides: QuestieDB (WoW Forever). Respawn, loot kind and spells: cmangos classic-db.
Order: delete MergedSpots.lua, export-world.lua, check-spots.py ... write, export-world.lua, make-camps.py, export-world.lua, merge-spots.py,
export-world.lua, make-quests.lua, make-loot.py, make-areas.py, make-ores.py, make-web.py,
make-mobs.py.
"""
import collections, gzip, math, os, re, sys

sql = gzip.open(sys.argv[1], "rt", encoding="utf8", errors="replace").read()
W, addon = sys.argv[2], sys.argv[3]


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


C = {int(r["Entry"]): r for r in rows("creature_template")}
S = {int(r["Id"]): r for r in rows("spell_template")}
byname = collections.defaultdict(list)
for i, c in C.items():
    byname[c["Name"]].append(i)

# ---------------------------------------------------------------- spells
spells, lists = collections.defaultdict(set), collections.defaultdict(set)
shooters, calls, flees = set(), {}, {}
for r in rows("creature_template_spells"):
    for k in range(1, 11):
        spells[int(r["entry"])].add(int(r["spell%d" % k]))
for r in rows("creature_ai_scripts"):
    when = re.search(r"Flee at (\d+)% HP", r["comment"] or "")
    if when:
        flees[int(r["creature_id"])] = "at %s%% health" % when[1]
    for k in (1, 2, 3):
        if r["action%d_type" % k] == "11":
            spells[int(r["creature_id"])].add(int(r["action%d_param1" % k]))
        elif r["action%d_type" % k] == "57" and int(r["action%d_param1" % k]) > 0:
            shooters.add(int(r["creature_id"]))         # stays at range
        elif r["action%d_type" % k] == "39":
            when = re.search(r"at (\d+)% HP", r["comment"] or "")
            calls[int(r["creature_id"])] = "at %s%% health" % when[1] if when else "when the fight starts"
for r in rows("creature_spell_list"):
    lists[int(r["Id"])].add(int(r["SpellId"]))
for i, c in C.items():
    spells[i] |= lists.get(int(c["SpellList"]), set())
for r in rows("creature_template_addon"):
    spells[int(r["entry"])] |= {int(a) for a in re.findall(r"\d+", r["auras"] or "")}

# mobs that sneak or are invisible: from their spells, or because most of their spawns have the aura
HIDDEN = {16, 18}
FRIENDLY = {1, 5, 20, 21, 27, 30, 31, 33, 35, 37, 38, 45, 57}     # spells on itself, its pet or friends
per_spawn, spawns_of = collections.Counter(), collections.Counter()
guid_auras = {r["guid"]: {int(a) for a in re.findall(r"\d+", r["auras"] or "")} for r in rows("creature_addon")}


def hides(spell):
    r = S.get(spell)
    return r is not None and any(int(r["Effect%d" % k]) in (6, 27, 35) and int(r["EffectApplyAuraName%d" % k]) in HIDDEN
                                 and int(r["EffectImplicitTargetA%d" % k]) in FRIENDLY | {0} for k in (1, 2, 3))


for r in rows("creature"):
    spawns_of[int(r["id"])] += 1
    per_spawn[int(r["id"])] += any(hides(a) for a in guid_auras.get(r["guid"], ()))

AURA = {12: "Stun", 7: "Fear", 5: "Confuse", 6: "Charm", 27: "Silence", 26: "Root", 67: "Disarm", 25: "Pacify", 60: "Silence"}
MECHANIC = {1: "Charm", 3: "Disarm", 5: "Fear", 7: "Root", 9: "Silence", 10: "Sleep", 12: "Stun", 13: "Stun", 14: "Stun",
            17: "Polymorph", 18: "Banish", 24: "Fear"}
DISPEL = {2: "Curse", 3: "Disease", 4: "Poison"}


LONG = {3, 4, 5, 6, 9, 10, 34, 35, 96, 114, 137}       # range index: 20 yards and more


def fights(i, out):
    """fights from range, heals, calls for help"""
    bolts, heals = set(), set()
    for s in spells.get(i, ()):
        r = S.get(s)
        if not r:
            continue
        effects = [(int(r["Effect%d" % k]), int(r["EffectApplyAuraName%d" % k])) for k in (1, 2, 3)]
        if any(e == 10 or e in (6, 27, 35) and a == 8 for e, a in effects):
            heals.add(r["SpellName"])
        elif re.match(r"Shoot|Throw", r["SpellName"]):
            bolts.add(r["SpellName"])
        elif int(r["RangeIndex"]) in LONG and r["SpellName"] != "Attack" and any(e in (2, 17, 58) for e, _ in effects):
            if i in shooters or int(r["CastingTimeIndex"]) != 1:
                bolts.add(r["SpellName"])
    if bolts or i in shooters or C[i]["UnitClass"] == "8":
        out["Ranged"] |= bolts or {"spells or shots"}
    if heals:
        out["Heal"] |= heals
    if i in calls:
        out["Call"].add(calls[i])
    if i in flees:
        out["Flee"].add(flees[i])


STAT = {0: "Str", 1: "Agi", 2: "Sta", 3: "Int", 4: "Spi", -1: "all stats"}


def ailment(r, c):
    """What a curse, disease or poison does: (who feels it, text).
    Weaker hits (attack power, weapon damage, strength, agility), less healing
    and thorns do not count for "P": the author's choice as a warrior.
    Who: "P" fights with weapons, "M" uses mana, "PM" everybody, "" nobody.
    Felt = at least 10% of what somebody of the mob's level usually has, damage
    over time at least 15% of what the mob's own hits do."""
    lv = (int(c["MinLevel"]) + int(c["MaxLevel"])) / 2
    hit = (float(c["MinMeleeDmg"]) + float(c["MaxMeleeDmg"])) / 2
    dps = hit / max(1, float(c["MeleeBaseAttackTime"])) * 1000
    stat, armor = 20 + 2.2 * lv, 30 * lv + 100
    who, text = set(), []
    stacks = max(1, int(r["StackAmount"]))
    for k in (1, 2, 3):
        e, a, target, misc = (int(r[n % k]) for n in ("Effect%d", "EffectApplyAuraName%d", "EffectImplicitTargetA%d", "EffectMiscValue%d"))
        if e not in (6, 27, 35) or target in FRIENDLY:
            continue
        top = int(r["MaxLevel"]) or 99
        v = int(r["EffectBasePoints%d" % k]) + (int(r["EffectBaseDice%d" % k]) + max(1, int(r["EffectDieSides%d" % k]))) / 2
        v += float(r["EffectRealPointsPerLevel%d" % k]) * (max(int(r["BaseLevel"]), min(lv, top)) - int(r["SpellLevel"]))
        n, x = round(v * stacks), abs(v * stacks)
        if a == 3 or a == 89:
            t = max(1, int(r["EffectAmplitude%d" % k])) / 1000
            text.append("%d damage every %g sec" % (n, t))
            who |= set("PM") if x / t >= 0.15 * dps else set()
        elif a == 29:
            text.append("%+d %s" % (n, STAT[misc]))
            if x >= 0.1 * stat:
                who |= set({0: "", 1: "", 3: "M", 4: "M"}.get(misc, "PM"))
        elif a == 137:
            text.append("%+d%% %s" % (n, STAT[misc]))
            who |= set("PM") if x >= 10 else set()
        elif a == 138:
            text.append("%+d%% attack speed" % n)
            who |= set("P") if x >= 10 else set()
        elif a == 54:
            text.append("%+d%% chance to hit" % n)
            who |= set("P") if x >= 5 else set()
        elif a == 99:
            text.append("%+d attack power" % n)
        elif a == 13 and misc & 1:
            text.append("%+d weapon damage" % n)
        elif a == 14:
            text.append("%+d damage taken per hit" % n)
            who |= set("PM") if x >= 0.1 * hit else set()
        elif a == 87:
            text.append("%+d%% damage taken" % n)
            who |= set("PM") if x >= 10 else set()
        elif a == 22 and misc & 1:
            text.append("%+d armor" % n)
            who |= set("PM") if x >= 0.1 * armor else set()
        elif a == 33:
            text.append("%+d%% movement speed" % n)
            who |= set("PM")
        elif a == 65:
            text.append("%+d%% casting speed" % n)
            who |= set("M")
        elif a == 64:
            text.append("drains mana")
            who |= set("M")
        elif a == 118:
            text.append("%+d%% healing taken" % n)
            who |= set("M")
        elif a == 88:
            text.append("%+d%% health regeneration" % n)
        elif a == 42:
            t = S.get(int(r["EffectTriggerSpell%d" % k]))
            does = {int(t["Effect%d" % j]) for j in (1, 2, 3)} if t else set()
            if 10 in does:
                text.append("your hits can heal the mob")
                who |= set("P")
            elif 2 in does:
                text.append("your hits can hurt you")
    return "".join(sorted(who, reverse=True)), ", ".join(text)


def scan(spell, out, mob, seen=()):
    r = S.get(spell)
    if not r or spell in seen or len(seen) > 3:
        return
    for k in (1, 2, 3):
        effect, target, aura = (int(r[c % k]) for c in ("Effect%d", "EffectImplicitTargetA%d", "EffectApplyAuraName%d"))
        if not effect:
            continue
        scan(int(r["EffectTriggerSpell%d" % k]), out, mob, seen + (spell,))
        if target in FRIENDLY:
            continue
        if effect in (6, 27, 35):
            if aura in AURA:
                kind = MECHANIC.get(int(r["Mechanic"])) or MECHANIC.get(int(r["EffectMechanic%d" % k])) or AURA[aura]
                out[kind].add(r["SpellName"])
            if int(r["Dispel"]) in DISPEL:
                who, text = ailment(r, mob)
                # "Disease": everybody feels it, "Disease-P", "Disease-M": some, "Disease-": nobody
                key = DISPEL[int(r["Dispel"])] + ("" if who == "PM" else "-" + who)
                out[key].add(r["SpellName"] + (": " + text if text else ""))
        elif effect == 98:
            out["Knockback"].add(r["SpellName"])


# ---------------------------------------------------------------- world
N = {}
for line in open(W + "/npc.tsv"):
    f = line.rstrip("\n").split("\t")
    if f[2].isdigit() and f[3].isdigit():
        N[int(f[0])] = (f[1], int(f[2]), int(f[3]), int(f[4]) if f[4].isdigit() else 0, f[5])
Z = {}
for line in open(W + "/zones.tsv"):
    a, b, c, d = line.rstrip("\n").split("\t")
    if c != "nil":
        Z[int(a)] = (b, float(c), float(d))
SEEN = {int(l) for l in open(W + "/seen.txt")}      # the data also holds Season of Discovery mobs that do not exist here
CITIES = {"Stormwind City", "Ironforge", "Darnassus", "Orgrimmar", "Thunder Bluff", "Undercity"}


def classic(i):
    """the Classic mob: same id, or same name for ids that are new in Forever"""
    return i if i in C else (byname.get(N[i][0]) or [None])[0]


entries, respawn = collections.defaultdict(set), collections.defaultdict(list)
for r in rows("creature_spawn_entry"):
    entries[r["guid"]].add(int(r["entry"]))
for r in rows("creature"):
    if int(r["map"]) < 2:
        t = (int(r["spawntimesecsmin"]) + int(r["spawntimesecsmax"])) / 2
        for e in ([int(r["id"])] if r["id"] != "0" else entries.get(r["guid"], ())):
            respawn[e].append(t)
respawn = {k: sorted(v)[len(v) // 2] for k, v in respawn.items()}
CLOTH = {2589, 2592, 4306, 4338, 14047}
cloth = {int(r["entry"]) for r in rows("creature_loot_template") if int(r["item"]) in CLOTH}
GUARD = re.compile(r"Guard|Sentry|Sentinel|Watcher$|Bluffwatcher|Deathguard|Defender$|Peacekeeper|Protector|Bruiser|Civilian|Totem|Trigger|Dummy|Spirit Healer")


# mobs the data has, but nobody finds in the game
# mobs inside a cave that is a spot of its own: not part of the camps on top of it
CAVED = {2655, 2656}   # Skulk Rock, The Hinterlands
MISSING = {768}      # Shadow Panther, Swamp of Sorrows: not a single one there (January 2027)


def farmable(i):
    if i in MISSING or i in CAVED:
        return False
    if i not in N or i not in SEEN or N[i][4] == "AH" or N[i][3] or N[i][1] < 5:
        return False
    m = classic(i)
    if m is None:
        return i > 200000 and not GUARD.search(N[i][0])
    c = C[m]
    if int(c["Rank"]) or int(c["NpcFlags"]) or int(c["CreatureType"]) in (0, 8, 11) or int(c["Civilian"]):
        return False
    if float(c["ExperienceMultiplier"]) <= 0 or int(c["UnitFlags"]) & 0x2000102 or int(c["ExtraFlags"]) & 0x40:
        return False
    return not GUARD.search(N[i][0]) or N[i][4] == "nil"


def unique(i):
    """a single named mob that players saw at many places, not a camp"""
    return classic(i) is None and (N[i][1] == N[i][2] or re.search(r"^(Lord|Lady|Captain|Commander) | the ", N[i][0]))


G = {i: farmable(i) and not unique(i) for i in N}
places = collections.defaultdict(lambda: collections.defaultdict(list))
for line in open(W + "/spawns.tsv"):
    i, m, x, y = line.split("\t")
    i, m = int(i), int(m)
    if m in Z and Z[m][0] not in CITIES and i in N:
        x, y = float(x) * Z[m][1] / 100, float(y) * Z[m][2] / 100
        places[m][round(x / 2), round(y / 2)].append((x, y, i))
# one point where one of several mobs appears counts once: (x, y, ids)
points = {m: [(v[0][0], v[0][1], sorted({p[2] for p in v})) for v in d.values()] for m, d in places.items()}

target = addon + "/CampSpots.lua"
mine = set(re.findall(r'id="([\d-]+)"', open(target).read())) if os.path.exists(target) else set()
known, names, spotmobs = collections.defaultdict(list), collections.Counter(), {}
home = collections.defaultdict(set)      # zone -> sides of the hand-picked low level spots
for line in open(W + "/spots.tsv"):
    f = line.rstrip("\n").split("\t")
    if f[0] in mine:
        continue
    m = int(f[1])
    names[m, f[8]] += 1
    if float(f[10]) < 20:
        home[m].add(f[9])
    if m in Z:
        known[m].append((float(f[2]) * Z[m][1] / 100, float(f[3]) * Z[m][2] / 100))
    for i, n in zip(f[6].split(","), f[7].split(",")):
        if i:
            spotmobs[int(i)] = n

MIN, RADIUS = 12, 60
SAME = 3                                # camps of the same mob in one zone
camps = []
for m, ps in sorted(points.items()):
    for side in "BHA":
        def ok(i):
            return G[i] and (N[i][4] == "nil" or (side, N[i][4]) in (("H", "A"), ("A", "H")))
        q = [(x, y, [i for i in ids if ok(i)]) for x, y, ids in ps]
        q = [p for p in q if p[2]]
        grid = collections.defaultdict(list)
        for p in q:
            grid[int(p[0] // RADIUS), int(p[1] // RADIUS)].append(p)

        def near(x, y):
            a, b = int(x // RADIUS), int(y // RADIUS)
            return [p for i in (-1, 0, 1) for j in (-1, 0, 1) for p in grid[a + i, b + j] if math.hypot(p[0] - x, p[1] - y) <= RADIUS]
        found = []
        for p in q:
            n = near(p[0], p[1])
            if len(n) < MIN:
                continue
            x, y = sum(o[0] for o in n) / len(n), sum(o[1] for o in n) / len(n)
            n = near(x, y)
            if len(n) < MIN:
                continue
            ids = collections.Counter()
            for o in n:
                for i in o[2]:
                    ids[i] += 1 / len(o[2])
            if side != "B" and sum(c for i, c in ids.items() if N[i][4] != "nil") < len(n) * 0.4:
                continue
            level = {i: (N[i][1] + N[i][2]) / 2 for i in ids}
            avg = sum(level[i] * c for i, c in ids.items()) / len(n)
            if (sum((level[i] - avg) ** 2 * c for i, c in ids.items()) / len(n)) ** 0.5 > 2.6:
                continue
            times = [(respawn[classic(i)], c) for i, c in ids.items() if classic(i) in respawn]
            seen = sum(c for _, c in times)
            resp = sum(t * c for t, c in times) / seen if seen >= len(n) / 2 else 0
            kph = len(n) * 3600 / resp if resp else len(n) * 12
            if resp and kph < 110:
                continue
            # mobs that are new in Forever: the points are sightings by players, not spawns
            new = sum(c for i, c in ids.items() if classic(i) is None) >= len(n) * 0.3
            if new:
                kph, resp = 150, 0
                if len(n) < 15:
                    continue
            found.append((kph, x, y, 0 if new else len(n), ids, avg, resp, collections.Counter(i for o in n for i in o[2])))
        found.sort(key=lambda c: (-c[0], c[1]))
        taken = []
        for kph, x, y, n, ids, avg, resp, count in found:
            if any(math.hypot(o[0] - x, o[1] - y) < 110 for o in known[m]) or any(math.hypot(o[0] - x, o[1] - y) < 130 for o in taken):
                continue
            around = [i for px, py, l in ps if math.hypot(px - x, py - y) <= 75 for i in l]
            people = sum(1 for i in around if classic(i) and int(C[classic(i)]["NpcFlags"]) and N[i][4] != "nil")
            elites = [i for i in around if N[i][3] in (1, 2, 3)]
            if people >= 2 or len(elites) >= 4:
                continue                    # a settlement, or too dangerous
            taken.append((x, y))
            if not any(c["m"] == m and math.hypot(c["x"] - x, c["y"] - y) < 110 for c in camps):
                camps.append(dict(m=m, x=x, y=y, n=n, ids=ids, avg=avg, resp=resp, kph=kph, side=side, elites=elites, raw=count))


per, few = collections.Counter(), []
for c in sorted(camps, key=lambda c: (-c["kph"], c["m"], c["x"])):
    key = c["m"], c["ids"].most_common(1)[0][0]
    per[key] += 1
    if per[key] <= SAME:
        few.append(c)
camps = few


def quote(s):
    return '"' + s.replace('"', '\\"') + '"'


# starting zones: nobody travels to the other side's for low level mobs
for c in camps:
    if c["side"] == "B" and c["avg"] < 20 and len(home[c["m"]]) == 1:
        c["side"], c["zone"] = home[c["m"]].copy().pop(), True

lines = []
for c in sorted(camps, key=lambda c: (c["avg"], c["m"], c["x"])):
    m, n = c["m"], sum(c["ids"].values())
    # the same name can belong to two ids
    ids, shown = [], set()
    # also mobs that take turns with others at the same places
    for i, k in sorted(c["ids"].items(), key=lambda t: -t[1]):
        if (k >= n * 0.08 or c["raw"][i] >= max(3, n * 0.15) or not ids) and N[i][0] not in shown and len(ids) < 8:
            ids.append(i)
            shown.add(N[i][0])
    for i in ids:
        spotmobs[i] = N[i][0]
    base = N[ids[0]][0] + " camp"
    names[m, base] += 1
    name = base if names[m, base] == 1 else "%s %d" % (base, names[m, base])
    share = lambda test: sum(k for i, k in c["ids"].items() if classic(i) and test(C[classic(i)])) / n
    tags = []
    if c["n"] >= 15 and share(lambda t: t["UnitClass"] == "8") <= 0.2:
        tags.append("aoe=true")
    if share(lambda t: int(t["Entry"]) in cloth) >= 0.5:
        tags.append("cloth=true")
    if share(lambda t: int(t["SkinningLootId"]) > 0) >= 0.5:
        tags.append("skin=true")
    note = [] if c["n"] else ["New mobs in WoW Forever: the place comes from sightings by players, how many stand here and how fast they respawn is not known."]
    if c["side"] != "B" and "zone" not in c:
        note.append("These belong to the other faction - killing them can flag you for PvP.")
    if c["elites"]:
        e = max(c["elites"], key=lambda i: N[i][2])
        note.append("Careful: %s (%s, %d) is close by." % (N[e][0], "rare elite" if N[e][3] == 2 else "elite", N[e][2]))
    x, y = c["x"] / Z[m][1] * 100, c["y"] / Z[m][2] * 100
    lines.append('  { id="%d-%d-%d", map=%d, x=%.1f, y=%.1f, side="%s", lo=%d, hi=%d, avg=%.1f, n=%d, resp=%d, kph=%d, name=%s, mobs={%s}, ids={%s}, tags={%s}%s },'
                 % (m, round(x * 10), round(y * 10), m, x, y, c["side"], min(N[i][1] for i in ids), max(N[i][2] for i in ids), c["avg"], c["n"],
                    round(c["resp"]), round(c["kph"]), quote(name), ", ".join(quote(N[i][0]) for i in ids), ", ".join(map(str, ids)),
                    ", ".join(tags), ", note=" + quote(" ".join(note)) if note else ""))
with open(target, "w", newline="\n") as f:
    f.write("-- Destroza Grinding - CampSpots: more dense camps from the spawn data. GENERATED by tools/make-camps.py.\n"
            "-- Same fields as in Data.lua. Nobody has reported on these, so they carry no bonus.\n"
            "local _, ns = ...\n\nfor _, s in ipairs({\n" + "\n".join(lines) + "\n}) do ns.SPOTS[#ns.SPOTS + 1] = s end\n")

def harmless(name):
    """A new mob whose relatives (same last word: Duskbat, Leopard) all fight hand to hand without tricks"""
    kin = [i for i, c in C.items() if c["Name"].split()[-1:] == name.split()[-1:] and c["Rank"] == "0"]
    seen = collections.defaultdict(set)
    for i in kin:
        fights(i, seen)
    return len(kin) >= 2 and not seen["Ranged"] and not seen["Heal"]


# new mobs of WoW Forever that somebody met in the game
# Twilight mobs of the Riverglades, from a combat log of 300 kills
MET = {
    256952: {"Slow": "Piercing Howl", "Root": "Net"},                      # Raider
    256798: {},                                                            # Neophyte: comes to you, Flame Shock only now and then
    254560: {"Ranged": "Shadow Bolt", "Curse": "Curse of Agony"},          # Shadowmancer
    262169: {"Ranged": "Shadow Bolt"},                                     # Ritualist
    257017: {"Slow": "Tendon Rip"},                                        # Worg
}
# health, armor and level of the same mobs
WEIGHED = {256952: (1981, 1980, 40), 256798: (1814, 1396, 38), 254560: (1981, 1009, 40), 262169: (1981, 1009, 40), 257017: (1814, 1724, 38), 261710: (2377, 1980, 40)}


with open(addon + "/MobTraits.lua", "w", newline="\n") as f:
    f.write("-- Destroza Grinding - MobTraits: how the mobs fight. GENERATED by tools/make-camps.py.\n"
            "-- Spells from cmangos classic-db (Classic). { kind, spell, kind, spell, ... }; false = mob not known there.\n"
            "-- Curse, Disease and Poison: everybody feels it, -P only who fights with weapons, -M only who uses mana, - nobody.\n"
            "local _, ns = ...\n\nns.MOB_TRAITS = {\n")
    known_, none = 0, 0
    for i in sorted(spotmobs):
        m = i if i in C else (byname.get(spotmobs[i]) or [None])[0]
        if m is None and harmless(spotmobs[i]):
            continue
        if m is None and i in MET:
            f.write("[%d]={%s},\n" % (i, ",".join('"%s",%s' % (k, quote(v)) for k, v in sorted(MET[i].items()))))
            continue
        if m is None:
            f.write("[%d]=false,\n" % i)
            none += 1
            continue
        out = collections.defaultdict(set)
        for s in sorted(spells.get(m, ())):
            scan(s, out, C[m])
        fights(m, out)
        out["Stealth"] |= {S[s]["SpellName"] for s in spells.get(m, ()) if hides(s)}
        if not out["Stealth"] and per_spawn[m] * 2 >= max(1, spawns_of[m]):
            out["Stealth"].add("Stealth")
        if not out["Stealth"]:
            del out["Stealth"]
        if out:
            known_ += 1
            f.write("[%d]={%s},\n" % (i, ",".join('"%s",%s' % (k, quote("/".join(sorted(out[k])))) for k in sorted(out))))
    f.write("}\n")

    # Damage a mob takes before it dies = health / (1 - armor reduction against
    # a player of its level), compared with the usual mob: the weighted median
    # of all normal mobs within 3 levels, brought to the same level.
    def stats(c):
        lv = (int(c["MinLevel"]) + int(c["MaxLevel"])) / 2
        hp, armor = (float(c["MinLevelHealth"]) + float(c["MaxLevelHealth"])) / 2, float(c["Armor"])
        return lv, hp, hp * (1 + armor / (400 + 85 * lv))
    normal = [stats(c) for c in C.values() if c["Rank"] == "0" and c["CreatureType"] not in ("0", "8", "12") and int(c["MaxLevel"]) <= 63]
    normal = sorted((lv, takes) for lv, hp, takes in normal if hp > 40)
    def usual(lv):
        near = sorted((t * 1.07 ** (lv - l), 1 - abs(lv - l) / 3) for l, t in normal if abs(lv - l) < 3)
        half, total = sum(w for _, w in near) / 2, 0
        for t, w in near:
            total += w
            if total >= half:
                return t
    f.write("\n-- [mob] = { damage it takes in % of the usual mob of its level (health and armor), health, level }\nns.MOB_TOUGH = {\n")
    for i in sorted(spotmobs):
        m = i if i in C else (byname.get(spotmobs[i]) or [None])[0]
        if i in WEIGHED:
            hp, armor, lv = WEIGHED[i]
            f.write("[%d]={%d,%d,%g},\n" % (i, round(hp * (1 + armor / (400 + 85 * lv)) / usual(lv) * 100), hp, lv))
        elif m:
            lv, hp, takes = stats(C[m])
            if hp > 40:
                f.write("[%d]={%d,%d,%g},\n" % (i, round(takes / usual(lv) * 100), round(hp), lv))
    f.write("}\n")
print(len(lines), "camps;", len(spotmobs), "mobs,", known_, "with something to know,", none, "unknown")
