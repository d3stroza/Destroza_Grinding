#!/usr/bin/env python3
"""Writes which quests could be shared in 1.12: "<quest> <0 or 1>" per line.
  make-share.py <ClassicDB .sql.gz> <output file>        for make-dungeons.lua"""
import gzip, re, sys

text = gzip.open(sys.argv[1], "rt", errors="replace").read()
cols = re.findall(r"^\s*`(\w+)`", re.search(r"CREATE TABLE `quest_template` \((.*?)\n\)", text, re.S)[1], re.M)
flags = cols.index("QuestFlags")
n = 0
with open(sys.argv[2], "w") as out:
    for ins in re.finditer(r"INSERT INTO `quest_template`[^(]*?(?:\([^)]*`[^)]*\) )?VALUES\s*(.*?);\n", text, re.S):
        for row in re.finditer(r"\(((?:'(?:[^'\\]|\\.|'')*'|[^'()])*)\)", ins[1]):
            f = re.findall(r"'(?:[^'\\]|\\.|'')*'|[^,]+", row[1])
            if len(f) == len(cols):
                out.write("%s %d\n" % (f[0], int(f[flags]) >> 3 & 1)); n += 1
print(n, "quests with flags")
