-- Destroza Grinding - VideoSpots: what Corealis measured on his way from 1 to
-- 60 by grinding only (127 hours played, about 16,300 kills, no skinning).
-- Video: https://youtu.be/tpdWCh2w6T8 by NOHITJEROME, numbers from its sheet.
--   xph = XP an hour, gph = gold an hour in copper, at = his levels there
-- Positions and mobs of the new spots: QuestieDB's WoW Forever spawns.
-- Respawn: Classic data. resp = 0: not known, or he walked around instead of
-- staying at one camp.
local _, ns = ...

-- spots the list already has
local MEASURED = {
  ["1426-425-550"] = { xph=11000, at={7,9} },
  ["1432-317-767"] = { xph=13000, gph=5100, at={12,13} },
  ["1436-301-498"] = { xph=21000, at={15,17} },
  ["1431-803-720"] = { xph=23000, gph=41400, at={23,24}, note="Corealis farmed skeletons in Duskwood at 23 to 24; the video does not name the exact camp." },
  ["1437-677-450"] = { gph=27000, at={23,23}, note="Corealis tried it at 23 and did not like this farm." },
  ["1437-140-300"] = { xph=29000, gph=54000, at={28,30}, quiet=true, note="The ships: his best XP before 30, and hardly anyone farms here." },
  ["1437-146-241"] = { xph=29000, gph=54000, at={28,30}, quiet=true, note="The ships: his best XP before 30, and hardly anyone farms here." },
  ["1434-471-152"] = { xph=27000, gph=87300, at={32,33} },
  ["1441-821-548"] = { xph=36000, gph=58500, at={34,35} },
  ["1417-619-573"] = { xph=37000, gph=101700, at={35,36} },
  ["1418-416-282"] = { xph=50000, gph=162000, at={42,43}, note="Angor Fortress. He farmed it at 42 to 43, but the mobs fit earlier too." },
  ["1444-391-131"] = { xph=63000, gph=180000, at={50,50} },
  ["1449-606-781"] = { xph=54000, gph=324000, at={49,50}, note="His gold includes herbs picked on the way." },
  ["1449-664-518"] = { xph=54000, gph=324000, at={49,50}, note="His gold includes herbs picked on the way." },
  ["1423-136-670"] = { xph=52000, gph=270000, at={54,55} },
}

local NEW = {
  { id="1432-359-247", map=1432, x=35.9, y=24.7, side="A", lo=10, hi=14, avg=12.4, n=35, resp=300, kph=420, name="Tunnel Rat kobolds", mobs={"Tunnel Rat Digger", "Tunnel Rat Geomancer", "Tunnel Rat Forager", "Tunnel Rat Surveyor"}, ids={1175, 1174, 1176, 1177}, tags={cloth=true},
    xph=14000, at={10,14}, note="Kobolds in the north of Loch Modan, level 10 to 12 and again at 13 to 14." },
  { id="1433-475-414", map=1433, x=47.5, y=41.4, side="A", lo=18, hi=19, avg=18.5, n=26, resp=0, kph=0, name="Redridge tarantulas", mobs={"Greater Tarantula"}, ids={271898}, tags={aoe=true},
    xph=23000, at={19,19} },
  { id="1431-669-203", map=1431, x=66.9, y=20.3, side="B", lo=18, hi=22, avg=20.2, n=15, resp=300, kph=180, name="Duskwood wildlife", mobs={"Green Recluse", "Venom Web Spider", "Rabid Dire Wolf", "Pygmy Venom Web Spider"}, ids={569, 217, 565, 539}, tags={},
    xph=23000, at={21,22} },
  { id="1442-305-626", map=1442, x=30.5, y=62.6, side="B", lo=23, hi=25, avg=24.4, n=12, resp=0, kph=0, name="Charred Vale harpies", mobs={"Bloodfury Windcaller", "Bloodfury Ambusher"}, ids={4026, 4025}, tags={hyper=true, gold=true},
    xph=25000, gph=89200, at={25,27}, note="Hyperspawns like crazy, says the video. The camp further south (27, 69) has higher harpies." },
  { id="1442-270-695", map=1442, x=27.0, y=69.5, side="B", lo=25, hi=27, avg=26.3, n=9, resp=0, kph=0, name="Charred Vale harpies (south)", mobs={"Bloodfury Storm Witch", "Bloodfury Slayer"}, ids={4027, 4024}, tags={hyper=true, gold=true},
    at={27,28}, note="The higher harpies, right after the first camp." },
  { id="1431-657-682", map=1431, x=65.7, y=68.2, side="B", lo=27, hi=29, avg=28.2, n=19, resp=300, kph=228, name="Roland's Doom worgen", mobs={"Nightbane Dark Runner", "Nightbane Shadow Weaver"}, ids={205, 533}, tags={},
    xph=31000, gph=63000, at={30,31}, note="Worgen mine in Duskwood." },
  { id="1443-753-235", map=1443, x=75.3, y=23.5, side="B", lo=31, hi=33, avg=32.0, n=9, resp=0, kph=0, name="Hatefury satyrs", mobs={"Hatefury Rogue", "Hatefury Hellcaller", "Hatefury Shadowstalker"}, ids={4670, 4675, 4674}, tags={cloth=true},
    xph=29000, gph=86000, at={31,32} },
  { id="1445-311-217", map=1445, x=31.1, y=21.7, side="B", lo=35, hi=39, avg=37.3, n=28, resp=360, kph=280, name="Darkmist Cavern spiders", mobs={"Darkmist Silkspinner", "Darkmist Lurker", "Darkmist Spider", "Darkmist Recluse"}, ids={4379, 4377, 4376, 4378}, tags={gold=true, quiet=true},
    xph=46000, gph=225000, at={38,40}, note="10 out of 10 for him: lots of XP without competition, plus ore, chests and a rare spawn." },
  { id="2548-484-486", map=2548, x=48.4, y=48.6, side="B", lo=37, hi=41, avg=39.0, n=0, resp=0, kph=300, name="Twilight mobs (Riverglades)", mobs={"Twilight Brute", "Twilight Ritualist", "Twilight Shadowmancer", "Twilight Neophyte", "Twilight Raider", "Twilight Worg", "Empowered Brute"}, ids={261710, 262169, 254560, 256798, 256952, 257017, 261711}, tags={cloth=true, quiet=true},
    xph=61000, gph=160200, at={40,42}, note="One of his two best farms: up to 300 kills an hour, over 70K XP at times. Very large area. The camp in the west (28, 41) has elites." },
  { id="1434-434-481", map=1434, x=43.4, y=48.1, side="B", lo=43, hi=44, avg=43.5, n=12, resp=0, kph=0, name="Ironjaw Basilisk cave", mobs={"Ironjaw Basilisk"}, ids={1551}, tags={gold=true, skin=true},
    xph=45000, gph=225000, at={43,47}, note="Excellent gold, mining nodes about once a minute. The basilisks stun and hit hard." },
  { id="1446-416-633", map=1446, x=41.6, y=63.3, side="B", lo=47, hi=49, avg=47.8, n=8, resp=0, kph=0, name="Tanaris wildlife", mobs={"Rabid Blisterpaw", "Searing Roc"}, ids={5427, 5430}, tags={skin=true},
    xph=58000, gph=144000, at={48,49}, note="The video does not name the exact place; here the fitting beasts stand closest together." },
  { id="1447-411-522", map=1447, x=41.1, y=52.2, side="B", lo=48, hi=52, avg=50.0, n=11, resp=0, kph=0, name="Spitelash naga", mobs={"Spitelash Serpent Guard", "Spitelash Myrmidon", "Spitelash Siren"}, ids={6194, 6196, 6195}, tags={cloth=true},
    xph=54000, at={49,50} },
  { id="1447-442-267", map=1447, x=44.2, y=26.7, side="B", lo=49, hi=52, avg=50.5, n=39, resp=0, kph=0, name="Blackmaw furbolgs", mobs={"Blackmaw Shaman", "Blackmaw Ursa", "Blackmaw Den Watcher"}, ids={237736, 237738, 237733}, tags={cloth=true, quiet=true},
    xph=56000, gph=243000, at={50,52}, note="Kills ruin your Timbermaw Hold reputation! That is why nearly nobody farms here." },
  { id="1422-560-514", map=1422, x=56.0, y=51.4, side="B", lo=54, hi=56, avg=55.0, n=4, resp=0, kph=0, name="Plaguelands spiders", mobs={"Plague Lurker", "Diseased Grizzly"}, ids={1824, 1816}, tags={},
    xph=59000, at={53,54}, note="He ran loops through the zone: spiders and undead, with herbs and ore on the way." },
  { id="1452-563-439", map=1452, x=56.3, y=43.9, side="B", lo=54, hi=56, avg=55.0, n=8, resp=0, kph=0, name="Lake Kel'Theril ghosts", mobs={"Suffering Highborne", "Anguished Highborne"}, ids={7523, 7524}, tags={gold=true},
    xph=54000, gph=450000, at={54,54}, note="The best gold of his whole route." },
  { id="1422-451-688", map=1422, x=45.1, y=68.8, side="B", lo=53, hi=56, avg=54.6, n=24, resp=315, kph=274, name="Andorhal ghouls", mobs={"Skeletal Executioner", "Searing Ghoul", "Soulless Ghoul", "Skeletal Acolyte"}, ids={1787, 1795, 1794, 1789}, tags={gold=true},
    xph=74000, gph=270000, at={55,57}, note="The best farm of the whole route, 80 to 90K XP at times. Skeletal Warlords are elite, and an elite boss stands in the middle of the town." },
  { id="1451-300-446", map=1451, x=30.0, y=44.6, side="B", lo=57, hi=58, avg=57.5, n=6, resp=0, kph=0, name="Dredge Crushers", mobs={"Dredge Crusher"}, ids={11741}, tags={quiet=true},
    xph=54000, gph=207000, at={58,59}, note="No competition, but boring, he says." },
}

local byId = {}
for _, s in ipairs(ns.SPOTS) do byId[s.id] = s end
for id, m in pairs(MEASURED) do
    local s = byId[id]
    if s then
        s.xph, s.gph, s.at = m.xph, m.gph, m.at
        s.tags.video = m.xph and true or s.tags.video
        if m.quiet then s.tags.quiet = true end
        if m.note then s.note = (s.note and s.note .. " " or "") .. m.note end
    end
end
for _, s in ipairs(NEW) do
    s.tags.video = true
    ns.SPOTS[#ns.SPOTS + 1] = s
end

-- What a good farm gave him per level (K XP an hour): the yardstick for how
-- much better or worse a spot is
local TYPICAL = { { 7, 11 }, { 12, 13 }, { 16, 20 }, { 20, 23 }, { 26, 26 }, { 30, 30 }, { 35, 36 }, { 40, 46 }, { 46, 48 }, { 50, 55 }, { 60, 54 } }
local function Typical(level)
    local a = TYPICAL[1]
    for _, b in ipairs(TYPICAL) do
        if level <= b[1] then
            if b == a then return b[2] end
            return a[2] + (b[2] - a[2]) * (level - a[1]) / (b[1] - a[1])
        end
        a = b
    end
    return a[2]
end

-- 1 = as good as a usual farm at that level; nil = not measured
function ns.VideoFactor(spot)
    if not spot.xph then return nil end
    local f = spot.xph / 1000 / Typical((spot.at[1] + spot.at[2]) / 2)
    return math.max(0.8, math.min(1.4, f))
end
