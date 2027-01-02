-- Builds Destroza_Grinding/DungeonSkips.lua: the quests that start crossed out.
--   lua make-skips.lua <Destroza_Grinding folder> <file> ...
-- file: a character's SavedVariables/Destroza_Grinding.lua, or the text of the
-- website's button. The suggestions there already stay, unless a file says no.
local folder = arg[1]
local ns = {}
assert(loadfile(folder .. "/DungeonSkips.lua"))("x", ns)
assert(loadfile(folder .. "/DungeonData.lua"))("x", ns)
ns.LoadDungeons()
local out = ns.DUNGEON_SKIPS
for i = 2, #arg do
    local text = io.open(arg[i]):read("*a")
    local list = text:match("destroza%-skip:([%d,%-]+)")
    if list then
        for sign, id in list:gmatch("(%-?)(%d+)") do out[tonumber(id)] = sign == "" or nil end
    else
        local box = {}
        setfenv(assert(loadstring(text)), box)()
        for id, v in pairs(box.Destroza_GrindingCharDB and box.Destroza_GrindingCharDB.skipQuests or {}) do out[id] = v or nil end
    end
end
local ids = {}
for id in pairs(out) do if ns.DQUESTS[id] then ids[#ids + 1] = id end end
table.sort(ids)
local head = io.open(folder .. "/DungeonSkips.lua"):read("*a"):match("^(.-ns%.DUNGEON_SKIPS = {\n)")
local f = io.open(folder .. "/DungeonSkips.lua", "wb")
f:write(head)
for _, id in ipairs(ids) do f:write(("[%d]=true,  -- %s\n"):format(id, ns.DQUESTS[id].n)) end
f:write("}\n")
f:close()
print(#ids, "suggested skips")
