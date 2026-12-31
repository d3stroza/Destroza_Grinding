-- Destroza Grinding - GoldSpots: camps whose mobs drop far more gold than is
-- usual at their level. Found by pricing the loot tables of every camp of 8 or
-- more normal mobs in the open world (tools/make-loot.py); names and places
-- from QuestieDB's WoW Forever spawns, respawn times from cmangos classic-db.
local _, ns = ...

local NEW = {
  { id="1434-359-130", map=1434, x=35.9, y=13.0, side="B", lo=30, hi=33, avg=30.9, n=9, resp=300, kph=108, name="Young Stranglethorn Tigers", mobs={"Young Stranglethorn Tiger", "Stranglethorn Tiger"}, ids={681, 682}, tags={skin=true},
    note="Tigers and panthers stand all along the north of Stranglethorn, so keep moving. Tiger Meat to the auction house, the grey whiskers and claws to a vendor." },
  { id="1417-520-506", map=1417, x=52.0, y=50.6, side="B", lo=38, hi=39, avg=38.5, n=10, resp=400, kph=90, name="Thundering Exiles", mobs={"Thundering Exile"}, ids={2762}, tags={},
    note="Circle of Outer Binding. Players report an Elemental Air every 3 to 4 kills. Quest spot for the Whirlwind weapon, so expect company." },
  { id="1417-666-300", map=1417, x=66.6, y=30.0, side="B", lo=38, hi=39, avg=38.5, n=13, resp=400, kph=117, name="Cresting Exiles", mobs={"Cresting Exile"}, ids={2761}, tags={},
    note="Every second one drops a Cresting Charm - Warriors buy them for the Whirlwind weapon." },
  { id="1417-253-303", map=1417, x=25.3, y=30.3, side="B", lo=38, hi=39, avg=38.5, n=11, resp=400, kph=99, name="Burning Exiles", mobs={"Burning Exile"}, ids={2760}, tags={},
    note="Burning Charms for the Whirlwind weapon and Elemental Fire." },
  { id="1435-754-284", map=1435, x=75.4, y=28.4, side="B", lo=39, hi=41, avg=39.6, n=17, resp=300, kph=204, name="Shadow Panthers", mobs={"Shadow Panther", "Tangled Horror"}, ids={768, 766}, tags={},
    note="Steady grey loot for the vendor." },
  { id="1418-148-881", map=1418, x=14.8, y=88.1, side="B", lo=42, hi=44, avg=43.0, n=9, resp=300, kph=108, name="Greater Rock Elementals", mobs={"Greater Rock Elemental"}, ids={2736}, tags={},
    note="Elemental Earth and valuable grey stones. No cloth, no coins." },
  { id="1422-618-354", map=1422, x=61.8, y=35.4, side="B", lo=55, hi=57, avg=55.7, n=13, resp=315, kph=148, name="Rotting Behemoths", mobs={"Rotting Behemoth", "Devouring Ooze", "Decaying Horror"}, ids={1812, 1808, 1813}, tags={},
    note="Living Essence, rare but worth many gold." },
  { id="1451-214-269", map=1451, x=21.4, y=26.9, side="B", lo=55, hi=57, avg=56.0, n=18, resp=300, kph=216, name="Dust Stormers", mobs={"Dust Stormer"}, ids={11744}, tags={},
    note="Elemental Air, and now and then Essence of Air." },
  { id="1422-549-235", map=1422, x=54.9, y=23.5, side="B", lo=56, hi=58, avg=57.3, n=9, resp=315, kph=102, name="Scarlet Spellbinders", mobs={"Scarlet Spellbinder", "Scarlet Avenger"}, ids={4494, 4493}, tags={cloth=true},
    note="The only mobs with Formula: Enchant Weapon - Crusader (under 1%). Casters - and most hours go without the drop." },
  { id="1445-402-737", map=1445, x=40.2, y=73.7, side="B", lo=41, hi=43, avg=41.9, n=20, resp=350, kph=200, name="Dustwallow whelps (west)", mobs={"Searing Hatchling", "Searing Whelp", "Firemane Scout", "Firemane Ash Tail"}, ids={4323, 4324, 4329, 4331}, tags={skin=true},
    note="Small Flame Sacs for Dragonbreath Chili, about 13% on every whelp. Whelps stand all over the south around Onyxia's Lair, so keep moving." },
  { id="1445-463-832", map=1445, x=46.3, y=83.2, side="B", lo=41, hi=43, avg=42.0, n=16, resp=360, kph=160, name="Dustwallow whelps (south)", mobs={"Searing Hatchling", "Searing Whelp"}, ids={4323, 4324}, tags={skin=true},
    note="Small Flame Sacs for Dragonbreath Chili, about 13% on every whelp. The highest share of whelps around Onyxia's Lair." },
  { id="1445-483-671", map=1445, x=48.3, y=67.1, side="B", lo=41, hi=43, avg=42.0, n=20, resp=360, kph=200, name="Dustwallow whelps (north-east)", mobs={"Searing Hatchling", "Searing Whelp"}, ids={4323, 4324}, tags={skin=true},
    note="Small Flame Sacs for Dragonbreath Chili, about 13% on every whelp." },
  { id="1418-835-306", map=1418, x=83.5, y=30.6, side="B", lo=41, hi=43, avg=42.0, n=11, resp=300, kph=132, name="Scalding Whelps", mobs={"Scalding Whelp"}, ids={2725}, tags={skin=true},
    note="Small Flame Sacs for Dragonbreath Chili, about 13% on every whelp. Nothing but whelps here, also around (75, 65)." },
  { id="1435-143-612", map=1435, x=14.3, y=61.2, side="B", lo=34, hi=37, avg=35.3, n=10, resp=300, kph=120, name="Swamp of Sorrows whelps", mobs={"Adolescent Whelp", "Dreaming Whelp", "Swamp Jaguar"}, ids={740, 741, 767}, tags={skin=true},
    note="Small Flame Sacs for Dragonbreath Chili, about 10% on the green whelps. Tiny Emerald Whelpling as a rare pet drop." },
}
for _, s in ipairs(NEW) do
    s.tags.gold = true
    ns.SPOTS[#ns.SPOTS + 1] = s
end
