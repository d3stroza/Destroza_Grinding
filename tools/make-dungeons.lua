-- Builds Destroza_Grinding/DungeonData.lua: the quests of every dungeon, what has
-- to be done before them and what follows outside. Run inside a checkout of
-- https://github.com/Questie/QuestieDB, like make-quests.lua:
--   lua <this file> <path to Destroza_Grinding/> <file from make-share.py> [list]
-- Only quests players have been seen with in WoW Forever.
local out, share = assert(arg[1]), assert(arg[2])
local C = "src/corrections/Forever/combined/forever%sDB.lua"
local Q, N, I, O = dofile(C:format("Quest")), dofile(C:format("Npc")), dofile(C:format("Item")), dofile(C:format("Object"))
local mods, keys = {}, setmetatable({}, { __index = function(_, k) return k end })
QuestieLoader = {}
function QuestieLoader:ImportModule(n) mods[n] = mods[n] or { private = {}, correctionKeys = keys } return mods[n] end
QuestieLoader.CreateModule = QuestieLoader.ImportModule
function UnitFactionGroup() return "Horde" end
local E = QuestieLoader:ImportModule("Expansions")
E.Current, E.Era, E.Tbc, E.Wotlk, E.Cata, E.MoP = 1, 1, 2, 3, 4, 5
local S = "support/Forever/"
for _, f in ipairs({ "Zones/areaIdToUiMapId", "Zones/subZoneToParentZone", "QuestXP/xpDB-classic", "QuestXP/xpDB-traces" }) do dofile(S .. f .. ".lua") end
local function T(s) return type(s) == "string" and assert(loadstring(s))() or s end
local Z, XP = mods.ZoneDB.private, mods.QuestXP.db
local mapO, map = T(Z.areaIdToUiMapIdOverride), T(Z.areaIdToUiMapId)
local subO, sub = T(Z.subZoneToParentZoneOverride), T(Z.subZoneToParentZone)
local seen, shared = {}, {}
for line in io.lines("src/corrections/Forever/traces/foreverQuestTraces.lua") do
    local id = line:match("^        %[(%d+)%] = {")
    if id then seen[tonumber(id)] = true end
end
for line in io.lines(share) do local id, s = line:match("(%d+) (%d)") shared[tonumber(id)] = tonumber(s) end

-- the dungeons with their entrances
local src = io.open(S .. "Zones/dungeons.lua"):read("*a")
local ALL = assert(loadstring("local isHorde = true return " .. src:match("local dungeons = (%b{})")))()
local IDS = { 2437, 1581, 718, 209, 717, 719, 721, 491, 722, 796, 1337, 1176, 1477, 2100, 1584, 1583, 2017, 2057, 2557,
    16544, 16550, 16554, 16611, 16620, 16667, 16732, 16842, 16871, 16919 }
local OF = {}       -- area -> dungeon
for _, d in ipairs(IDS) do OF[d] = d for _, a in ipairs(ALL[d][2] or {}) do OF[a] = d end end
for d, l in pairs({ [1584] = { 17803 }, [1583] = { 17804 }, [16544] = { 16558, 16559, 16560, 16562 }, [16732] = { 16877, 16878, 16879, 16880 }, [16611] = { 16612, 16614, 16615, 16617 } }) do
    for _, a in ipairs(l) do OF[a] = d end
end
local function UiMap(area)
    local m = mapO[area] or map[area]
    if not m then local p = subO[area] or sub[area] m = p and (mapO[p] or map[p]) end
    return m and m > 0 and m or nil
end

-- adds the dungeons among these spawns to a set; true when some are outside
local function Spots(spawns, set)
    local outside = false
    for z in pairs(type(spawns) == "table" and spawns or {}) do if OF[z] then set[OF[z]] = true else outside = true end end
    return outside
end
local function Spawns(kind, id) local e = (kind == 1 and N or O)[id] return e and (kind == 1 and e[7] or kind == 2 and e[4]) or nil, e end

-- the dungeons an objective can be done in. Done outside as well: no run needed for it
local function Places(q)
    local need, can = {}, {}
    local function One(set, outside)
        local n = 0
        for d in pairs(set) do n = n + 1 can[d] = true end
        if n > 0 and not outside then need[#need + 1] = set end
    end
    local ob = q[10] or {}
    for k = 1, 2 do for _, c in ipairs(ob[k] or {}) do local s = {} One(s, Spots(Spawns(k, c[1]), s)) end end
    for _, c in ipairs(ob[5] or {}) do
        local s, o = {}, false
        for _, m in ipairs(c[1]) do o = Spots(Spawns(1, m), s) or o end
        One(s, o)
    end
    local items = {}
    for _, c in ipairs(ob[3] or {}) do items[#items + 1] = c[1] end
    for _, i in ipairs((q[2] or {})[3] or {}) do items[#items + 1] = i end         -- the item that starts it
    local zone = OF[q[17] or 0]
    for _, i in ipairs(items) do
        local it = I[i]
        if it and it[12] == 12 or it and zone then
            local s, o = {}, it[14] and #it[14] > 0
            for k = 1, 2 do for _, id in ipairs(it[k + 1] or {}) do o = Spots(Spawns(k, id), s) or o end end
            -- nobody knows where it comes from: a quest of this dungeon is done there
            if zone and not o and not next(s) and not (it[14] and #it[14] > 0) then s[zone] = true end
            One(s, o)
        end
    end
    if q[9] and type(q[9][2]) == "table" then local s = {} One(s, Spots(q[9][2], s)) end
    return need, can
end

-- who starts or ends it: name, place outside, or the dungeon he stands in
local function Who(list)
    local first, inside
    for k = 1, 2 do
        for _, id in ipairs(list and list[k] or {}) do
            local sp, e = Spawns(k, id)
            if e then
                first = first or { g = e[1], f = k == 1 and e[13] }
                local zones = {}
                for z in pairs(type(sp) == "table" and sp or {}) do zones[#zones + 1] = z end
                table.sort(zones)
                for _, z in ipairs(zones) do
                    local p, m = sp[z][1], UiMap(z)
                    if OF[z] then inside = inside or { g = e[1], d = OF[z] }
                    elseif m and p and p[1] and p[1] > 0 then return { g = e[1], m = m, x = p[1], y = p[2], f = k == 1 and e[13] } end
                end
            end
        end
    end
    return inside or first
end

local A, H = { 1, 4, 8, 64, 4294967296 }, { 2, 16, 32, 128, 8589934592 }
local function Count(mask, list) local n = 0 for _, b in ipairs(list) do if math.floor(mask / b) % 2 == 1 then n = n + 1 end end return n end
local EVENT = { [-22] = 1, [-364] = 1, [-370] = 1, [-366] = 1, [-369] = 1, [-374] = 1, [-375] = 1, [-376] = 1 }

local function Usable(id)
    local q = Q[id]
    return q and seen[id] and not (q[18] or q[35]) and not (q[19] or q[20]) and not EVENT[q[17] or 0]
        and (q[24] or 0) % 2 == 0 and (q[5] or 0) >= 1 and (q[4] or 0) < 60 and not q[1]:find("DEPRECATED")
end

-- pass 1: the quests that need a run
local run, near = {}, {}        -- quest -> { dungeon = true }, quest -> dungeon
for id, q in pairs(Q) do
    if Usable(id) then
        local need, can = Places(q)
        local zone = OF[q[17] or 0]
        local from, to = Who(q[2]) or {}, Who(q[3]) or {}
        local set = {}
        for _, s in ipairs(need) do
            local pick = zone and s[zone] and zone
            if zone then pick = zone end       -- its own dungeon, whatever the places say
            if pick then set[pick] = true
            else local n = 0 for d in pairs(s) do n = n + 1 end if n == 1 then for d in pairs(s) do set[d] = true end end end
        end
        if to.d then set[to.d] = true end
        -- its mobs are at the entrance too: most of them are inside
        if not next(set) and zone and can[zone] then set[zone] = true end
        if not next(set) and from.d and zone == from.d and next(q[10] or {}) then set[zone] = true end
        if next(set) then run[id] = set elseif zone then near[id] = zone end
    end
end

-- pass 2: what comes before and after
local all = {}                  -- every quest that gets written
local function List(t) return t and #t > 0 and t or nil end
local function Before(id, depth)
    local q = Q[id]
    for _, k in ipairs({ 12, 13 }) do
        for _, p in ipairs(q[k] or {}) do
            if p > 0 and Q[p] and not all[p] and depth < 25 then all[p] = true Before(p, depth + 1) end
        end
    end
    for _, k in ipairs({ 25, 34 }) do
        local p = q[k]
        if (p or 0) > 0 and Q[p] and not all[p] then all[p] = true Before(p, depth + 1) end
    end
end
local after, lead = {}, {}
local function Add(t, a, b) t[a] = t[a] or {} for _, v in ipairs(t[a]) do if v == b then return end end table.insert(t[a], b) end
for id, q in pairs(Q) do
    if Usable(id) then
        for _, k in ipairs({ 12, 13 }) do for _, p in ipairs(q[k] or {}) do if p > 0 then Add(after, p, id) end end end
    end
end
for id, q in pairs(Q) do
    local n = q[22]
    if n and n > 0 and Usable(id) and Usable(n) then
        local needs = false
        for _, k in ipairs({ 12, 13 }) do for _, p in ipairs(Q[n][k] or {}) do if p == id then needs = true end end end
        if run[id] then Add(after, id, n) elseif not needs and run[n] then Add(lead, n, id) end
    end
end
for id in pairs(run) do all[id] = true Before(id, 0) end
for id in pairs(near) do all[id] = true Before(id, 0) end
for id in pairs(run) do
    for _, l in ipairs(lead[id] or {}) do all[l] = true Before(l, 0) end
    local function Follow(p, depth)
        for _, n in ipairs(after[p] or {}) do
            if not run[n] and not all[n] then all[n] = true if depth < 3 then Follow(n, depth + 1) end end
        end
    end
    Follow(id, 1)
end

-- unknown XP: what most quests of that level give
local function Median(t) table.sort(t) return t[math.floor((#t + 1) / 2)] end
local known = { run = {}, rest = {} }
for id in pairs(Q) do
    if Usable(id) and XP[id] and XP[id][2] > 0 then
        local t = known[run[id] and "run" or "rest"]
        t[XP[id][1]] = t[XP[id][1]] or {}
        table.insert(t[XP[id][1]], XP[id][2])
    end
end
local function Guess(id)
    local t, l = known[run[id] and "run" or "rest"], Q[id][5]
    for d = 1, 5 do
        local v, top = {}, 0
        for k = l - d, l + d do for _, x in ipairs(t[k] or {}) do v[#v + 1] = x top = math.max(top, x) end end
        -- without the ones that only send you to somebody
        local w = {}
        for _, x in ipairs(v) do if x >= top / 2 then w[#w + 1] = x end end
        if #w >= 3 then return math.floor(Median(w) / 10 + 0.5) * 10 end
    end
end

-- the levels of the mobs inside
local levels = {}
for _, e in pairs(N) do
    local s = {}
    if type(e[7]) == "table" and not Spots(e[7], s) and (e[4] or 0) > 4 and (e[5] or 0) < 64 then
        for d in pairs(s) do levels[d] = levels[d] or {} table.insert(levels[d], e[4]) table.insert(levels[d], e[5] or e[4]) end
    end
end

local function Str(s) return string.format("%q", (s:gsub("\n", " "))) end
local function Sorted(t) local r = {} for k in pairs(t) do r[#r + 1] = k end table.sort(r) return r end
local f = assert(io.open(out .. "/DungeonData.lua", "wb"))
local function W(...) f:write(string.format(...)) end
W([[
-- Destroza Grinding - DungeonData: the quests of every dungeon.
-- GENERATED by tools/make-dungeons.lua from QuestieDB's WoW Forever data
-- (https://github.com/Questie/QuestieDB). Only quests players have been seen with.
-- DUNGEONS: id, n name, lo/hi levels of its mobs, m/x/y entrance, run = quests
--   that need it, near = quests around it that do not
-- DQUESTS[id]: the fields of QUESTS (Quests.lua) and: est = XP is a guess, rc
--   races (bits), d = starts in this dungeon, e/em/ex_/ey who takes it and where
--   (ed = inside that dungeon), sh 1 = can be shared, 0 = can not, nil = unknown,
--   also = other dungeons it needs, lead = quests that lead there, next = follow-ups
local _, ns = ...

-- built when the tab is opened for the first time, not at login
function ns.LoadDungeons()
ns.LoadDungeons = nil
ns.DUNGEONS = {
]])
local count = 0
for _, d in ipairs(IDS) do
    local r, n = {}, {}
    for id, s in pairs(run) do if s[d] then r[#r + 1] = id end end
    for id, z in pairs(near) do
        -- part of a chain of a dungeon quest: shown there
        if z == d then n[#n + 1] = id end
    end
    table.sort(r) table.sort(n)
    if #r > 0 then
    local l = levels[d] or {}
    local top = 0.9
    if #l < 6 then top = 0.8 l = {} for _, id in ipairs(r) do l[#l + 1] = Q[id][5] end end        -- new dungeons: the levels of its quests
    table.sort(l)
    local e = ALL[d][4][1]
    W("  {id=%d,n=%s,lo=%d,hi=%d,m=%s,x=%.1f,y=%.1f,run={%s},near={%s}},\n", d, Str((ALL[d][1]:gsub("^The Temple", "Temple"))), l[math.ceil(#l * 0.1)] or 0, l[math.ceil(#l * top)] or 0,
        tostring(UiMap(e[1])), e[2], e[3], table.concat(r, ","), table.concat(n, ","))
    if arg[3] then
        print(("== %s %s-%s"):format(ALL[d][1], tostring(l[math.ceil(#l * 0.1)]), tostring(l[math.ceil(#l * top)])))
        for k, t in ipairs({ r, n }) do for _, id in ipairs(t) do local q = Q[id] print(k == 1 and " run " or " near", id, q[1], "L" .. q[5], "r" .. tostring(q[4]), XP[id] and XP[id][2] or "~" .. tostring(Guess(id)), (q[8] or {})[1] and q[8][1]:sub(1, 110)) end end
    end
    end
end
W("}\nns.DQUESTS = {\n")
for _, id in ipairs(Sorted(all)) do
    local q = Q[id]
    count = count + 1
    local mask, class = q[6] or 0, q[7] or 0
    local from, to = Who(q[2]), Who(q[3])
    local a, h = Count(mask, A), Count(mask, H)
    if mask == 0 then
        a, h = 5, 5
        for _, w in ipairs({ from or {}, to or {} }) do if w.f == "A" then h = 0 elseif w.f == "H" then a = 0 end end
    end
    W("  [%d]={n=%s,l=%d,r=%d,s=%q", id, Str(q[1]), q[5] or 1, q[4] or 0, a > 0 and h > 0 and "B" or a > 0 and "A" or "H")
    if (a > 0 and a < 4) or (h > 0 and h < 4) then W(",rc=%.0f", mask) end
    if class > 0 and class ~= 1503 then W(",c=%d", class) end
    if XP[id] and XP[id][2] > 0 then W(",xp=%d", XP[id][2]) elseif Guess(id) then W(",xp=%d,est=true", Guess(id)) end
    if from then
        W(",g=%s", Str(from.g))
        if from.m then W(",m=%d,x=%.1f,y=%.1f", from.m, from.x, from.y) elseif from.d then W(",d=%d", from.d) end
    end
    local item = ((q[2] or {})[3] or {})[1]
    if not from and item and I[item] then W(",i=%s", Str(I[item][1])) end
    if to then
        W(",e=%s", Str(to.g))
        if to.m then W(",em=%d,ex_=%.1f,ey=%.1f", to.m, to.x, to.y) elseif to.d then W(",ed=%d", to.d) end
    end
    if q[8] and q[8][1] then W(",t=%s", Str(table.concat(q[8], " "))) end
    local sh = q[23] and math.floor(q[23] / 8) % 2 or shared[id]
    if sh then W(",sh=%d", sh) end
    for key, k in pairs({ all = 12, any = 13, ex = 16 }) do if List(q[k]) then W(",%s={%s}", key, table.concat(q[k], ",")) end end
    for key, k in pairs({ nx = 22, pa = 25, sw = 34, un = 33, off = 36 }) do if (q[k] or 0) > 0 then W(",%s=%d", key, q[k]) end end
    if run[id] then
        local o = {}
        for d in pairs(run[id]) do o[#o + 1] = d end
        table.sort(o)
        W(",run={%s}", table.concat(o, ","))
        if lead[id] then W(",lead={%s}", table.concat(lead[id], ",")) end
    end
    local n = {}
    for _, v in ipairs(after[id] or {}) do if all[v] and not run[v] then n[#n + 1] = v end end
    table.sort(n)
    if #n > 0 then W(",next={%s}", table.concat(n, ",")) end
    W("},\n")
end
W("}\nend\n")
f:close()
print(count .. " dungeon quests and their chains")
