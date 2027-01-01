-- Writes what make-loot.py and make-camps.py need from QuestieDB and the addon as text files.
-- Run inside a QuestieDB checkout (see make-quests.lua):
--   lua export-world.lua <path to Destroza_Grinding/> <output folder> <this tools folder>
local addon, dir, tools = arg[1], arg[2], arg[3]
local src = assert(io.open(tools .. "/make-quests.lua")):read("*a")
local head = src:match("^(.-)\nlocal quests, byMob")          -- its loaders: N, UiMap, ns
arg = { addon }
W_DIR = dir
assert(loadstring(head .. [[

local f = io.open(W_DIR .. "/spawns.tsv", "w")
for id, e in pairs(N) do
    for z, pts in pairs(type(e[7]) == "table" and e[7] or {}) do
        local m = UiMap(z)
        for _, p in ipairs(m and pts or {}) do
            if p[1] and p[1] > 0 then f:write(id, "\t", m, "\t", p[1], "\t", p[2], "\n") end
        end
    end
end
f:close()
f = io.open(W_DIR .. "/ores.tsv", "w")         -- ore veins: name, map, x, y
for _, e in pairs(O) do
    local n = tostring(e[1])
    if n:find(" Vein$") or n:find("^%a+ Deposit$") or n:find("^%a[%a ]* Iron Deposit$") or n:find("^Ooze Covered .* Deposit$") or n == "Lesser Bloodstone Deposit" then
        for z, pts in pairs(type(e[4]) == "table" and e[4] or {}) do
            local m = UiMap(z)
            for _, p in ipairs(m and pts or {}) do
                if p[1] and p[1] > 0 then f:write(n, "\t", m, "\t", p[1], "\t", p[2], "\n") end
            end
        end
    end
end
f:close()
f = io.open(W_DIR .. "/npc.tsv", "w")          -- id, name, levels, rank, side it is friendly to
for id, e in pairs(N) do
    f:write(id, "\t", tostring(e[1]), "\t", tostring(e[4]), "\t", tostring(e[5]), "\t", tostring(e[6]), "\t", tostring(e[13]), "\n")
end
f:close()
f = io.open(W_DIR .. "/seen.txt", "w")         -- mobs that players have really met in WoW Forever
for line in io.lines("src/corrections/Forever/traces/foreverNpcTraces.lua") do
    local id = line:match("^%s*%[(%d+)%] = {")
    if id then f:write(id, "\n") end
end
f:close()
f = io.open(W_DIR .. "/zones.tsv", "w")
for k, v in pairs(ns.ZONES) do f:write(k, "\t", tostring(v[1]), "\t", tostring(v[2]), "\t", tostring(v[3]), "\n") end
f:close()
f = io.open(W_DIR .. "/spots.tsv", "w")
for _, s in ipairs(ns.SPOTS) do
    local z = ns.ZONES[s.map] or {}
    f:write(s.id, "\t", s.map, "\t", s.x, "\t", s.y, "\t", tostring(z[2] or 3000), "\t", tostring(z[3] or 2000), "\t",
        table.concat(s.ids, ","), "\t", table.concat(s.mobs, ","), "\t", s.name, "\t", s.side, "\t", s.avg, "\n")
end
f:close()
f = io.open(W_DIR .. "/fields.tsv", "w")       -- everything merge-spots.py needs
for _, s in ipairs(ns.SPOTS) do
    local z, tags = ns.ZONES[s.map] or {}, {}
    for k, v in pairs(s.tags) do if v then tags[#tags + 1] = k end end
    table.sort(tags)
    f:write(table.concat({ s.id, s.map, s.x, s.y, tostring(z[2]), tostring(z[3]), s.side, s.lo, s.hi, s.avg, s.n, s.resp, s.kph,
        table.concat(s.ids, ","), table.concat(s.mobs, ","), s.name, table.concat(tags, ","), s.note or "",
        s.xph or "", s.gph or "", s.at and s.at[1] .. "," .. s.at[2] or "" }, "\t"), "\n")
end
f:close()
]]))(addon)
