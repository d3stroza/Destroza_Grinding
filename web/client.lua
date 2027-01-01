-- Destroza Grinding website - client: just enough of the game for the addon's
-- own files to run in the browser (Lua 5.1). Windows are never built here.
WEB = { level = 30, class = "WARRIOR", faction = "Horde", zones = {}, prices = {} }

local function Dummy()
    return setmetatable({}, { __index = function(_, k)
        if k:match("^Create") then return Dummy end
        if k:match("^Get") then return function() return 100 end end
        return function() end
    end })
end
local events = {}
function CreateFrame()
    local f = Dummy()
    rawset(f, "SetScript", function(s, e, fn) if e == "OnEvent" then rawset(s, "fire", fn) end end)
    events[#events + 1] = f
    return f
end
UIParent, Minimap, GameTooltip = Dummy(), Dummy(), Dummy()
UISpecialFrames, SlashCmdList, STANDARD_TEXT_FONT = {}, {}, "x"
tinsert, tremove = table.insert, table.remove
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function GameTooltip_Hide() end
function UnitLevel() return WEB.level end
function UnitClass() return WEB.class, WEB.class end
function UnitFactionGroup() return WEB.faction end
function UnitXP() return 0 end
function UnitXPMax() return 100 end
function UnitGUID() end
function GetTime() return 0 end
function InCombatLockdown() return false end
function GetInventoryItemID() end
function GetInventoryItemLink() end
function hooksecurefunc() end
function print() end
C_Timer = { After = function() end, NewTicker = Dummy }
C_AddOns = { GetAddOnMetadata = function() return "web" end }
C_Item = { GetItemCount = function() return 0 end, GetItemSpell = function() end, GetItemInfo = function() end, GetItemInfoInstant = function() end }
C_Traits = {}
C_QuestLog = { IsQuestFlaggedCompleted = function() return false end, IsOnQuest = function() return false end, IsComplete = function() return false end }
function CreateVector2D(x, y) return { x = x, y = y } end
C_Map = {
    GetBestMapForUnit = function() end,
    GetPlayerMapPosition = function() end,
    GetMapInfo = function(m) return WEB.zones[m] and { name = WEB.zones[m].name } end,
    GetWorldPosFromMapPos = function(m, v)
        local z = WEB.zones[m]
        if z and z.c then return z.c, { GetXY = function() return z.t - v.y * z.h, z.l - v.x * z.w end } end
    end,
}
-- prices for the gold estimate and the shopping lists
NaowhForever = { AuctionPrice = function(id) return WEB.prices[id] end }
DestrozaProfiles = { Init = function() end }

-- Runs one of the addon's files. All share one table, as in the game.
local ns = {}
WEB.ns = ns
function WEB.run(name, source)
    return assert(loadstring(source, "@" .. name))("Destroza_Grinding", ns)
end

-- Windows, frames and events the site does not load
function WEB.start()
    local quiet = setmetatable({}, { __index = function() return function() end end })
    for _, k in ipairs({ "W", "Tracker", "MapView" }) do ns[k] = ns[k] or quiet end
    setmetatable(ns, { __index = function(_, k)
        if k == "UpdateMinimapButton" or k == "CreateMinimapButton" or k == "Toggle" or k == "InitMinimap" then return function() end end
    end })
    Destroza_GrindingDB, Destroza_GrindingCharDB = {}, {}
    for _, f in ipairs(events) do
        if rawget(f, "fire") then f.fire(f, "ADDON_LOADED", "Destroza_Grinding") end
    end
    for _, f in ipairs(events) do
        if rawget(f, "fire") then pcall(f.fire, f, "PLAYER_LOGIN") end
    end
    assert(ns.db and ns.cdb, "the addon did not start")
end
