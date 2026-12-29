#!/usr/bin/env python3
"""Builds Destroza_Grinding/PrepData.lua (consumables and enchants).
usage: make-prep.py <items.tsv> <SavedVariables/Destroza_Upgrades.lua> <Naowh EnchantSlots.lua>
                    <Naowh RecipeReagents.lua> <out>
items.tsv: id, name, required level (from QuestieDB's WoW Forever items)
Enchant texts: written by the game client itself (/dupgrades enchantdump)."""
import re, sys
items_f, dump_f, slots_f, mats_f, out_f = sys.argv[1:6]
ITEM = {}
for l in open(items_f, encoding="utf-8"):
    i, n, r = l.rstrip("\n").split("\t"); ITEM[int(i)] = (n, int(r))

# ---- consumables: line -> ids; the tags say which stats an item raises -------
FOOD = {  # stat the food is for
 'str': [2681,2888,6890,3220,3726,2687,724,5480,2685,274976,250074,250065,20452,250071,250070],
 'agi': [2680,3662,2684,12209,3727,1017,3664,3728,13851,20074,12212,18045,250072,250069,238638],
 'ap': [787,6290,4592,8364,13927,13932,13934], 'int': [2682,12224,250079,1082,2683,263512,250077,5477,12210,4457,12216,250073,250076,18254,250067,250075,250066],
 'sp': [5095,21072,274971,21217,6887,13931,13935,13933], 'heal': [249865,249866,249867,249868,249869,249870],
 'spi': [249871,249872,249873,249874,249875,249876],
 'sta': [5474,5472,6888,5479,250080,12213,5527,12214,3729,3665,3666,3663,6038,12215,250078,12218,17222,250068,21023],
 'crit': [13928,13929], 'armor': [286152] }
ELIXIR = [ # id, tags
 (2454,'str'),(3391,'str'),(250349,'str'),(9206,'str'),(250351,'str'),(13453,'str sta'),(250350,'str agi'),
 (2457,'agi'),(3390,'agi'),(8949,'agi'),(9187,'agi'),(13452,'agi'),(250328,'agi int'),
 (12820,'ap'),(246948,'ap'),(247755,'phys'),
 (3383,'int'),(250353,'int'),(9179,'int'),(250354,'int'),(250337,'int'),(13447,'int spi'),
 (250344,'spi'),(250345,'spi'),(250346,'spi'),(250347,'spi'),(250348,'spi'),(250338,'spi'),
 (247754,'sp'),(250342,'sp'),(217398,'sp'),(9155,'sp'),(13454,'sp'),
 (250330,'heal'),(250331,'heal'),(250332,'heal'),(250333,'heal'),
 (250339,'mana'),(250340,'mana'),(20007,'mana'),(250341,'mana'),(250336,'mana regen'),
 (2458,'hp'),(3825,'hp'),(250334,'hp'),(250335,'hp'),(250329,'hp armor'),
 (5997,'armor'),(3389,'armor'),(8951,'armor'),(13445,'armor'),
 (3382,'regen'),(3388,'regen'),(3826,'regen'),(20004,'regen')]
SCHOOL = [(6373,'MAGE WARLOCK'),(21546,'MAGE WARLOCK'),(17708,'MAGE'),(9264,'WARLOCK PRIEST'),(250343,'SHAMAN DRUID')]
SCROLL = {'armor':[3013,1478,4421,10305],'spi':[1181,1712,4424,10306],'int':[955,2290,4419,10308],
 'sta':[1180,1711,4422,10307],'str':[954,2289,4426,10310],'agi':[3012,1477,4425,10309]}
WEAPON = {'sharp':[2862,2863,2871,7964,12404,18262],'blunt':[3239,3240,3241,7965,12643],
 'spelloil':[20744,20746,20750,20749],'manaoil':[20745,20747,20748]}
FLASK = [13510,13511,13512]
# Rough amounts, only to rank items while the client has not loaded their text.
# They are never shown. Foods by level tier, elixirs and scrolls one by one.
def tier(r, t): return [v for l, v in t if r >= l][-1]
STATFOOD = [(0,3),(15,5),(25,10),(35,15),(45,20),(55,25)]
def foodguess(t, r):
    if t == 'ap': return tier(r, [(0,6),(5,10),(25,20),(35,40)])
    if t == 'sp': return tier(r, [(0,2),(10,4),(25,14),(35,22),(45,28)])
    if t == 'heal': return tier(r, [(0,2),(5,7),(15,11),(25,22),(35,33),(45,44)])
    return {'crit': 1, 'armor': 150}.get(t) or tier(r, STATFOOD)
GUESS = {2454:4,3391:8,250349:18,9206:25,250351:27,13453:18,250350:18,2457:4,3390:8,8949:15,9187:25,13452:27,250328:18,12820:35,246948:35,
 247755:1,3383:6,250353:10,9179:25,250354:18,250337:27,13447:18,250344:4,250345:10,250346:18,250347:25,250348:27,250338:27,
 247754:4,250342:10,217398:14,9155:20,13454:35,250330:8,250331:18,250332:30,250333:40,250339:2,250340:5,20007:8,250341:12,250336:10,
 2458:27,3825:120,250334:250,250335:400,250329:400,5997:50,3389:150,8951:250,13445:450,3382:2,3388:6,3826:12,20004:20,
 6373:10,21546:40,17708:15,9264:40,250343:40,2862:2,2863:3,2871:4,7964:6,12404:8,18262:9,3239:2,3240:3,3241:4,7965:6,12643:8,
 20744:8,20746:16,20750:24,20749:36,20745:4,20747:8,20748:12,13510:3,13511:2,13512:2}
for t, l in SCROLL.items():
    for i, v in zip(l, (60,120,180,240) if t == 'armor' else (5,9,13,17)): GUESS[i] = v
rows = []
def add(i, kind, tags, mins, uses=1, extra=''):
    n, r = ITEM[i]
    extra += ',g=%d' % (foodguess(tags, r) if kind == 'food' else GUESS[i])
    rows.append('  {id=%d,n="%s",l=%d,k="%s",t={%s},m=%d%s%s},' % (i, n.replace('"','\\"'), r, kind,
        ','.join('%s=true' % t for t in tags.split()), mins, ',u=%d' % uses if uses > 1 else '', extra))
for t, l in FOOD.items():
    for i in l: add(i, 'food', t, 15)
for i, t in ELIXIR: add(i, 'elixir', t, 30 if i in (12820, 246948) else 60)
for i, c in SCHOOL: add(i, 'elixir', 'school', 60, 1, ',c={%s}' % ','.join('%s=true' % x for x in c.split()))
for t, l in SCROLL.items():
    for i in l: add(i, 'scroll', t, 30)
for t, l in WEAPON.items():
    for i in l: add(i, 'weapon', t, 30, 5 if 'oil' in t else 1)
# about 3 healing potions an hour, as in the grinding-only run (400 in 127 hours)
GUESS.update({118:80,858:160,929:320,1710:520,3928:800,13446:1400})
for i in (118,858,929,1710,3928,13446): add(i, 'potion', 'potion', 20)
for i in FLASK: add(i, 'flask', 'flask', 120)

# ---- enchants ---------------------------------------------------------------
s = open(dump_f, encoding="utf-8").read(); s = s[s.find('["enchantDump"]'):]
text = {}
for m in re.finditer(r'\[(\d+)\] = \{\s*((?:\["(?:name|desc|read)"\] = "(?:[^"\\]|\\.)*",\s*)+)\}', s):
    f = dict(re.findall(r'\["(name|desc)"\] = "((?:[^"\\]|\\.)*)"', m.group(2)))
    text[int(m.group(1))] = (f['name'], f['desc'].replace('\\n', ' '))
slots = {int(a): (int(b), int(c), int(d)) for a, b, c, d in
         re.findall(r'\[(\d+)\] = \{ (\d+), (\d+), (\d+) \}', open(slots_f).read())}
mats = {int(a): [int(x) for x in b.replace(' ', '').split(',') if x.isdigit()] for a, b in
        re.findall(r'\[(\d+)\] = \{ ([^}]*?)(?:, made = \d+)? \}', open(mats_f).read())}
SLOT = {1: 'head', 2: 'neck', 5: 'chest', 8: 'feet', 9: 'wrist', 10: 'hands', 14: 'shield', 16: 'back', 23: 'held'}
def slot(v):
    c, inv, sub = v
    if c == 2: return 'twohand' if sub % 2 == 0 else 'weapon'
    if inv == 0: return 'shield'
    n = 0
    while inv % 2 == 0: inv //= 2; n += 1
    return SLOT.get(n)
STAT = {'strength': 'str', 'agility': 'agi', 'stamina': 'sta', 'intellect': 'int', 'spirit': 'spi', 'spell power': 'sp',
        'armor': 'armor', 'defense': 'def', 'defense skill': 'def'}
def stats(d):
    d = d.lower(); r = {}
    m = re.search(r'\+(\d+) to all stats', d)
    if m: return {k: int(m[1]) for k in ('str', 'agi', 'sta', 'int', 'spi')}
    m = re.search(r'heal\w*[^.]*?(?:by )?up to (\d+)[^.]*?damage[^.]*?up to (\d+)', d) or re.search(r'up to (\d+) points of healing[^.]*?up to (\d+)', d)
    if m: return {'heal': int(m[1]), 'sp': int(m[2])}
    m = re.search(r'(?:damage and healing|spell damage and healing) by up to (\d+)', d) or re.search(r'add up to (\d+) damage to spells', d)
    if m: return {'sp': int(m[1])}
    m = re.search(r'do \+?(\d+) (?:additional points? of )?damage', d)
    if m and 'against' not in d and not re.search(r'damage to \w+s\.', d): return {'wd': int(m[1])}
    m = re.search(r'(\d+) mana every 5', d)
    if m: return {'mana': int(m[1])}
    m = re.search(r'movement speed by (\d+)%', d)
    if m: return {'move': int(m[1])}
    m = re.search(r'\+(\d+)% attack and casting speed', d)
    if m: return {'haste': int(m[1])}
    m = re.search(r'\+(\d+)% chance to block', d)
    if m: return {'block': int(m[1])}
    m = re.search(r'(\d+)% critical strike chance', d)
    if m: return {'crit': int(m[1])}
    m = re.search(r'(\d+) additional armor', d) or re.search(r'armor by (\d+)', d)
    if m: return {'armor': int(m[1])}
    if 'resist' in d: return {}
    for name, k in STAT.items():
        m = (re.search(r'\+?(\d+) (?:to )?%s\b' % name, d) or re.search(r'%s(?: skill)?(?: of the (?:wearer|bearer))?(?: is increased)? by (\d+)' % name, d)
             or re.search(r'add (\d+) (?:to )?%s\b' % name, d))
        if m: r[k] = int(m[1])
    return r
# effects without a plain number: measured or estimated averages, see README
SPECIAL = {
 13898: ('dps=4.6', 'often 40 Fire damage', ''), 20034: ('str=25', '+100 Strength for 15 sec, heals', ',up={40,80}'),
 1248760: ('', 'heals 5% health when parried or dodged', ',p={tank=80},from=40'),
 1248805: ('', 'more spell crits', ',p={caster=36}'), 1248757: ('', '+100% Spirit for 10 sec', ',p={healer=36,caster=30}'),
 21931: ('sp=15', '+15 Frost damage', ',c={MAGE=true}'),
 1231164: ('', 'often mana and +70 Spell Power', ',p={caster=0,healer=0}'),
 20032: ('', 'often steals life', ',p={str=0,agi=0,tank=0}'), 20033: ('', 'often weakens the target', ',p={str=0,agi=0,tank=0}'), 20029: ('', 'often slows the target', ',p={str=0,agi=0,tank=0}'),
 1213622: ('sp=20', '+20 Holy damage', ',c={PALADIN=true,PRIEST=true}'), 1213626: ('sp=20', '+20 Arcane damage', ',c={MAGE=true}'),
 25078: ('sp=20', '+20 Fire damage', ',c={MAGE=true,WARLOCK=true}'), 25073: ('sp=20', '+20 Shadow damage', ',c={WARLOCK=true,PRIEST=true}'),
 25074: ('sp=20', '+20 Frost damage', ',c={MAGE=true}'), 1248645: ('sp=20', '+20 Nature damage', ',c={SHAMAN=true,DRUID=true}') }
en, left = [], []
for sp in sorted(slots):
    if sp not in text: left.append((sp, 'no text')); continue
    name, d = text[sp]; k = slot(slots[sp]); short = name.split(' - ')[-1]
    if sp in SPECIAL: st, eff, extra = SPECIAL[sp]
    else:
        r = stats(d); st = ','.join('%s=%d' % x for x in r.items()); eff = extra = ''
        if not r: left.append((sp, name)); continue
    if sp not in mats or not k: left.append((sp, name + ' no mats/slot')); continue
    m = mats[sp]
    en.append('  {s=%d,n="%s",k="%s",st={%s}%s%s,m={%s}},' % (sp, short, k, st, ',e="%s"' % eff if eff else '', extra, ','.join(map(str, m))))
# kits and scopes: item, level, item level of the gear (values: nohitjerome.com, 29 Dec 2026)
KIT = [(2304,0,'sta=1,armor=8'),(2313,0,'sta=2,armor=16'),(252437,0,'ap=4,armor=16'),(252436,0,'sp=2,armor=16'),(4265,15,'sta=3,armor=24'),
 (252453,15,'ap=6,armor=24'),(252452,15,'sp=4,armor=24'),(8173,25,'sta=4,armor=32'),(252463,25,'ap=8,armor=32'),(252462,25,'sp=5,armor=32'),(15564,35,'sta=5,armor=40')]
for i, il, st in KIT: en.append('  {id=%d,n="%s",k="kit",l=%d,il=%d,st={%s},m={%d,1}},' % (i, ITEM[i][0], ITEM[i][1], il, st, i))
for i, v in ((4405,1),(4406,2),(4407,3)): en.append('  {id=%d,n="%s",k="ranged",l=%d,il=0,st={sd=%d},m={%d,1}},' % (i, ITEM[i][0], ITEM[i][1], v, i))
for i in (10546, 10548): en.append('  {id=%d,n="%s",k="ranged",l=%d,il=0,m={%d,1}},' % (i, ITEM[i][0], ITEM[i][1], i))
# a spike always ranks above the shield enchants (chosen for grinding: many attackers)
for i, p, d in ((6042,60,'8-12'),(7967,70,'16-20'),(12645,80,'20-30')): en.append('  {id=%d,n="%s",k="shield",l=0,il=0,st={},e="%s damage to attackers per block",p={tank=%d,str=%d,agi=%d},m={%d,1}},' % (i, ITEM[i][0], d, p, p, p, i))
used = sorted({int(x) for l in en for x in re.search(r'm=\{([\d,]*)\}', l)[1].split(',')[::2]})
with open(out_f, 'w', encoding='utf-8', newline='\n') as f:
    f.write('''-- Destroza Grinding - PrepData: consumables and enchants for leveling.
-- GENERATED by tools/make-prep.py. Built when a tab first needs it.
-- CONSUMABLES: id, n name, l level, k kind, t stats it is for, m minutes it
--   lasts, u uses per item, c only these classes, g rough amount for
--   ranking until the game's text is loaded (never shown). How much it gives is read
--   from the game, so it always fits the current patch.
-- ENCHANTS: s spell or id item (kits, scopes), n name, k slot, st stats,
--   e effect as text, p points per role, from = from this level on, up = { level, points }
--   for melee from that level on,
--   l level, il item level the gear needs, m = materials { item, count, ... }
local _, ns = ...

function ns.LoadPrep()
ns.LoadPrep = nil
ns.CONSUMABLES = {
''' + '\n'.join(rows) + '\n}\n\nns.ENCHANTS = {\n' + '\n'.join(en) + '\n}\n\nns.MAT_NAMES = {\n' +
 '\n'.join('  [%d]="%s",' % (i, ITEM[i][0].replace('"','\\"')) for i in used if i in ITEM) + '\n}\nend\n')
print(len(rows), 'consumables', len(en), 'enchants'); print('left out:', left)
print('mats without name', [i for i in used if i not in ITEM])
