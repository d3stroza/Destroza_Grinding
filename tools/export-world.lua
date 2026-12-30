-- Writes what make-loot.py needs from QuestieDB and the addon as text files.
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
f = io.open(W_DIR .. "/spots.tsv", "w")
for _, s in ipairs(ns.SPOTS) do
    local z = ns.ZONES[s.map] or {}
    f:write(s.id, "\t", s.map, "\t", s.x, "\t", s.y, "\t", tostring(z[2] or 3000), "\t", tostring(z[3] or 2000), "\t",
        table.concat(s.ids, ","), "\t", table.concat(s.mobs, ","), "\t", s.name, "\n")
end
f:close()
]]))(addon)
