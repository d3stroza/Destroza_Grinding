-- Builds Destroza_Grinding/Quests.lua: which quests want the mobs of the spots.
-- Needs a checkout of https://github.com/Questie/QuestieDB. Run inside it:
--   ./tools/lua-binary/linux-x64/lua tools/export-forever.lua --include-authored
--   ./tools/lua-binary/linux-x64/lua <this file> <path to Destroza_Grinding/>
local out = assert(arg[1], "path to the addon folder missing")
local C = "src/corrections/Forever/combined/forever%sDB.lua"
local Q, N, I, O = dofile(C:format("Quest")), dofile(C:format("Npc")), dofile(C:format("Item")), dofile(C:format("Object"))

-- the "modules" of the support files
local mods = {}
local keys = setmetatable({}, { __index = function(_, k) return k end })
QuestieLoader = {}
function QuestieLoader:ImportModule(n)
    mods[n] = mods[n] or { private = {}, correctionKeys = keys }
    return mods[n]
end
QuestieLoader.CreateModule = QuestieLoader.ImportModule
local S = "support/Forever/"
dofile(S .. "DropTables/classicItemDrops.lua")
dofile(S .. "DropTables/itemDropCorrections.lua")
dofile(S .. "Zones/areaIdToUiMapId.lua")
dofile(S .. "Zones/subZoneToParentZone.lua")
dofile(S .. "QuestXP/xpDB-classic.lua")
dofile(S .. "QuestXP/xpDB-traces.lua")
local function T(s) return type(s) == "string" and assert(loadstring(s))() or s end
local wow, cm = T(mods.QuestieClassicItemDrops.wowheadData), T(mods.QuestieClassicItemDrops.cmangosData)
local fix = mods.QuestieItemDropCorrections.Era or {}
local Z = mods.ZoneDB.private
local mapO, map = T(Z.areaIdToUiMapIdOverride), T(Z.areaIdToUiMapId)
local subO, sub = T(Z.subZoneToParentZoneOverride), T(Z.subZoneToParentZone)
local XP = mods.QuestXP.db

-- quests that players have really been seen with in WoW Forever
local seen = {}
for line in io.lines("src/corrections/Forever/traces/foreverQuestTraces.lua") do
    local id = line:match("^        %[(%d+)%] = {")
    if id then seen[tonumber(id)] = true end
end

local function UiMap(area)
    local m = mapO[area] or map[area]
    if not m then
        local p = subO[area] or sub[area]
        m = p and (mapO[p] or map[p])
    end
    return m and m > 0 and m or nil
end

local ns = {}
assert(loadfile(out .. "/Data.lua"))("x", ns)
assert(loadfile(out .. "/VideoSpots.lua"))("x", ns)
assert(loadfile(out .. "/GoldSpots.lua"))("x", ns)
local camps = loadfile(out .. "/CampSpots.lua")
if camps then camps("x", ns) end
local merged = loadfile(out .. "/MergedSpots.lua")
if merged then merged("x", ns) end
local used = {}
for _, s in ipairs(ns.SPOTS) do for _, id in ipairs(s.ids) do used[id] = true end end

local function Rate(item, npc)
    local f = fix[item] and fix[item][npc]
    if type(f) == "number" then return f end
    if f == "CMANGOS" then return cm[item] and cm[item][npc] end
    return (wow[item] and wow[item][npc]) or (cm[item] and cm[item][npc])
end

local A, H = { 1, 4, 8, 64, 4294967296 }, { 2, 16, 32, 128, 8589934592 }
local function Has(mask, list)
    for _, b in ipairs(list) do if math.floor(mask / b) % 2 == 1 then return true end end
end

-- first starter with a known place: name, uiMap, x, y
local function Giver(q)
    local st = q[2] or {}
    for i, DB in ipairs({ N, O }) do
        for _, id in ipairs(st[i] or {}) do
            local e = DB[id]
            local spawns = e and (i == 1 and e[7] or i == 2 and e[4])
            if type(spawns) == "table" then
                local zones = {}
                for z in pairs(spawns) do zones[#zones + 1] = z end
                table.sort(zones)
                for _, z in ipairs(zones) do
                    local m, p = UiMap(z), spawns[z][1]
                    if m and p and p[1] and p[1] > 0 then return e[1], m, p[1], p[2], i == 1 and e[13] end
                end
            end
        end
    end
    for i, DB in ipairs({ N, O }) do
        local id = (st[i] or {})[1]
        if id and DB[id] then return DB[id][1], nil, nil, nil, i == 1 and DB[id][13] end
    end
end

local quests, byMob, items, why = {}, {}, {}, {}
local function Skip(r) why[r] = (why[r] or 0) + 1 end
for id, q in pairs(Q) do
    local hits = {}         -- mob -> { drop %, item }
    local ob = q[10] or {}
    for _, c in ipairs(ob[1] or {}) do if used[c[1]] then hits[c[1]] = { 0 } end end
    for _, c in ipairs(ob[5] or {}) do
        for _, m in ipairs(c[1]) do if used[m] then hits[m] = { 0 } end end
    end
    for _, c in ipairs(ob[3] or {}) do
        local it = I[c[1]]
        local drops = it and it[2]
        -- cloth, meat and other everyday loot is not "a quest for these mobs"
        if drops and (it[12] == 12 or #drops <= 40) and not (it[14] and #it[14] > 0) then
            for _, m in ipairs(drops) do
                if used[m] and not hits[m] then
                    local r = Rate(c[1], m)
                    if not r or r >= 3 then hits[m] = { r and math.floor(r + 0.5) or -1, c[1] } end
                end
            end
        end
    end
    -- quests that start with an item these mobs drop
    local startItem
    for _, item in ipairs((q[2] or {})[3] or {}) do
        for _, m in ipairs(I[item] and I[item][2] or {}) do
            if used[m] then startItem = item end
        end
    end
    if next(hits) then
        local mask, class = q[6] or 0, q[7] or 0
        local name, m, x, y, friend = Giver(q)
        local a, h = Has(mask, A), Has(mask, H)
        if mask == 0 then
            a, h = true, true
            if friend == "A" then h = false elseif friend == "H" then a = false end
        end
        if not seen[id] then Skip("not seen in Forever")
        elseif q[18] or q[35] then Skip("profession")
        elseif q[19] or q[20] then Skip("reputation")
        elseif (q[5] or 0) < 1 or (q[4] or 0) >= 60 then Skip("level")
        elseif not (name or startItem) then Skip("no starter")
        elseif (q[17] or 0) < 0 and ({ [-22] = 1, [-364] = 1, [-370] = 1, [-366] = 1, [-369] = 1, [-374] = 1, [-375] = 1, [-376] = 1 })[q[17]] then Skip("event")
        else
            quests[id] = { q = q, side = a and h and "B" or a and "A" or "H", class = class, g = name, m = m, x = x, y = y,
                item = startItem and I[startItem][1], rep = (q[24] or 0) % 2 == 1 }
            for mob, d in pairs(hits) do
                byMob[mob] = byMob[mob] or {}
                table.insert(byMob[mob], { id, d[1], d[2] })
                if d[2] then items[d[2]] = I[d[2]][1] end
            end
        end
    end
end

local f = assert(io.open(out .. "/Quests.lua", "wb"))
local function W(...) f:write(string.format(...)) end
local function Str(s) return string.format("%q", (s:gsub("\n", " "))) end
local function Ids(t) local r = {} for _, v in ipairs(t) do r[#r + 1] = v end return "{" .. table.concat(r, ",") .. "}" end
local function Sorted(t) local r = {} for k in pairs(t) do r[#r + 1] = k end table.sort(r) return r end
W([[
-- Destroza Grinding - Quests: quests that want the mobs of the spots.
-- GENERATED by tools/make-quests.lua from QuestieDB's WoW Forever data
-- (https://github.com/Questie/QuestieDB). Only quests players have been seen with.
-- QUESTS[id]: n name, l quest level, r required level, s side, c class mask,
--   xp, g giver, m/x/y its place, i starts with this item (drops from mobs),
--   t objective, rep repeatable, all/any = quests needed before,
--   ex = not together with these, nx = next in chain, pa = only while this one
--   is active, sw = this one active or done, un = until this one is done,
--   off = not while this one is active
-- MOB_QUESTS[npc] = { { quest, drop %% (0 = kill, -1 = unknown), item }, ... }
local _, ns = ...

-- built when the window first needs it, not at login
function ns.LoadQuests()
ns.LoadQuests = nil
ns.QUESTS = {
]])
local names, count = {}, 0
for _, id in ipairs(Sorted(quests)) do
    local e = quests[id]
    local q = e.q
    count = count + 1
    W("  [%d]={n=%s,l=%d,r=%d,s=%q", id, Str(q[1]), q[5], q[4] or 0, e.side)
    if e.class > 0 and e.class ~= 1503 then W(",c=%d", e.class) end
    if XP[id] and XP[id][2] > 0 then W(",xp=%d", XP[id][2]) end
    if e.g then W(",g=%s", Str(e.g)) end
    if e.m then W(",m=%d,x=%.1f,y=%.1f", e.m, e.x, e.y) end
    if e.item then W(",i=%s", Str(e.item)) end
    if e.rep then W(",rep=true") end
    if q[8] and q[8][1] then W(",t=%s", Str(table.concat(q[8], " "))) end
    if q[12] and #q[12] > 0 then W(",all=%s", Ids(q[12])) for _, p in ipairs(q[12]) do names[math.abs(p)] = true end end
    if q[13] and #q[13] > 0 then W(",any=%s", Ids(q[13])) for _, p in ipairs(q[13]) do names[math.abs(p)] = true end end
    if q[16] and #q[16] > 0 then W(",ex=%s", Ids(q[16])) end
    if q[22] and q[22] > 0 then W(",nx=%d", q[22]) end
    for key, i in pairs({ pa = 25, sw = 34 }) do
        if (q[i] or 0) > 0 then W(",%s=%d", key, q[i]) names[q[i]] = true end
    end
    if (q[33] or 0) > 0 then W(",un=%d", q[33]) end
    if (q[36] or 0) > 0 then W(",off=%d", q[36]) end
    W("},\n")
end
W("}\n\n-- names of quests that come before\nns.QUEST_NAMES = {\n")
for _, id in ipairs(Sorted(names)) do
    if Q[id] and not quests[id] then W("  [%d]=%s,\n", id, Str(Q[id][1])) end
end
W("}\n\nns.QUEST_ITEMS = {\n")
for _, id in ipairs(Sorted(items)) do W("  [%d]=%s,\n", id, Str(items[id])) end
W("}\n\nns.MOB_QUESTS = {\n")
for _, mob in ipairs(Sorted(byMob)) do
    table.sort(byMob[mob], function(a, b) return a[1] < b[1] end)
    local r = {}
    for _, d in ipairs(byMob[mob]) do r[#r + 1] = d[3] and ("{%d,%d,%d}"):format(d[1], d[2], d[3]) or ("{%d,0}"):format(d[1]) end
    W("  [%d]={%s},\n", mob, table.concat(r, ","))
end
W("}\nend\n")
f:close()
print(count .. " quests")
for k, v in pairs(why) do print("skipped", k, v) end
local with = 0
for _, s in ipairs(ns.SPOTS) do
    for _, m in ipairs(s.ids) do if byMob[m] then with = with + 1 break end end
end
print("spots with quests", with, #ns.SPOTS)
