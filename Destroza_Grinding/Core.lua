-- Destroza Grinding - Core: saved variables, startup, level-ups
local ADDON, ns = ...

ns.PREFIX = "|cff0cd29fDestroza Grinding:|r "
ns.MIN_LEVEL = 5

local DEFAULTS = {
    filters = { skin = false, mine = false, fav = false, group = false, high = false },      -- group, high: also show elite spots, spots with mobs 3+ levels above you
    sort = "Best",              -- "Best", "Gold" or "Nearest"
    autoSpot = true,            -- mobs killed in the area of a spot make it the active one (Waypoint.lua)
    levelUp = true,             -- chat hint when a level-up makes another spot better
    -- small frame while a spot is active (pos = where moved to); mini = one line,
    -- always = also without an active spot, show = which values (Tracker.lua)
    tracker = { enabled = true, locked = false, mini = false, always = false, big = "rate",
        show = { run = true, rate = true, gold = true, time = true, kills = true, xpkill = false, kph = false, left = false, progress = false } },
    gold = { source = "Auction house", gear = true }, -- prices for gold per hour (Gold.lua); gear: also at auction prices
    -- Consumables and Enchants tabs (Prep.lua)
    prep = { hours = 2, deaths = 0, buffLimit = "2g", enchLimit = "5g", setup = "My gear", scrolls = true },
    timeMode = "Without long breaks", -- time behind the values per hour (Session.lua)
    openMap = false,            -- "Go there" also opens the world map
    custom = {},                -- own spots (account data, not part of the profiles)
    minimap = { hide = false, minimapPos = 215 },
    area = { minimap = true, map = true }, -- the active spot as an area (Area.lua)
    bonus = {},                 -- [key] = false: does not count for the points (E.BONUS in Engine.lua)
    layers = { on = false, perHour = 10 }, -- plan with layer changes that refill the camp
    favs = {}, ignored = {},    -- [spot id] = true, for all characters
    routes = {},                -- saved routes: { id, name, side, stops } (Route.lua)
    mobHealth = {},             -- [mob id] = health in the game / in the Classic data (Traits.lua)
    caves = {},                 -- [spot id] = true / false, where you corrected the list
    page = "spots",
}

local function Fill(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            Fill(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function ns.Print(msg) print(ns.PREFIX .. msg) end

-------------------------------------------------------------------------------
-- The character
-------------------------------------------------------------------------------
function ns.Level() return ns.levelNow or UnitLevel("player") or 1 end

function ns.MaxLevel()
    return (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
end

-- "A", "H" or nil (a character that has not chosen a side yet)
function ns.Side()
    local f = UnitFactionGroup("player")
    return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

-- The side the Spots and Route tabs show: yours, or the one you plan for
function ns.ViewSide() return ns.viewSide or ns.Side() end

function ns.SwitchSide()
    local now = ns.ViewSide()
    ns.viewSide = now == "H" and "A" or "H"
    if ns.viewSide == ns.Side() then ns.viewSide = nil end
    ns.Refresh()
end

function ns.SideText()
    local side = ns.ViewSide()
    return side == "A" and "|cff4a9effAlliance|r" or side == "H" and "|cffff4a4aHorde|r" or "No side"
end

function ns.ZoneName(map)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    local z = ns.ZONES[map]
    return (info and info.name) or (z and z[1]) or "?"
end

-------------------------------------------------------------------------------
-- Startup
-------------------------------------------------------------------------------
local function OnLevelUp(level)
    ns.levelNow = level         -- UnitLevel can lag behind the event
    C_Timer.After(1, function()
        ns.levelNow = nil
        ns.Refresh()
        if not ns.db.levelUp or level < ns.MIN_LEVEL or level >= ns.MaxLevel() then return end
        local due = ns.Route.Due(level)
        if due and due.from == level then
            ns.Print(("Level %d - next stop on your route: |cffffffff%s|r (%s, mobs %d-%d). Type /dgrind next or click Go there in the window."):format(
                level, due.spot.name, ns.ZoneName(due.spot.map), due.spot.lo, due.spot.hi))
            return
        end
        local active = ns.ActiveSpot()
        if not active then return end
        if due and due.spot.id == active.id then return end     -- your plan
        local best = ns.Engine.Rank()[1]
        if not best or best.spot.id == active.id then return end
        -- only when it is clearly better: moving costs time
        if ns.Engine.Score(active, level) < best.score * 0.7 then
            ns.Print(("Level %d - %s is getting weak. Better now: |cffffffff%s|r (%s, mobs %d-%d). Type /dgrind go or choose it in the window."):format(
                level, active.name, best.spot.name, ns.ZoneName(best.spot.map), best.spot.lo, best.spot.hi))
        end
    end)
end

function ns.Refresh()
    if ns.RefreshWindow then ns.RefreshWindow() end
    if ns.Tracker then ns.Tracker.Update() end
    if ns.Area then ns.Area.Update() end
end

-- Favorites, routes and values of camps that are part of another spot now
local function MoveMerged(db, cdb)
    local M = ns.MERGED
    for _, key in ipairs({ "favs", "caves", "ignored" }) do
        for id, v in pairs(db[key]) do
            if M[id] then
                -- hiding one part does not hide the whole spot
                if key == "favs" then db.favs[M[id]] = v end
                db[key][id] = nil
                return MoveMerged(db, cdb)          -- the table changed: start again
            end
        end
    end
    for id, st in pairs(cdb.stats) do
        local to = M[id]
        if to then
            cdb.stats[id] = nil
            local o = cdb.stats[to]
            if not o then
                cdb.stats[to] = st
            else
                for _, k in ipairs({ "xp", "time", "kills" }) do o[k] = o[k] + st[k] end
                o.lt = o.lt and st.lt and o.lt + st.lt or nil
                o.level = math.max(o.level or 0, st.level or 0)
                for level, b in pairs(st.by or {}) do
                    o.by = o.by or {}
                    local t = o.by[level] or { xp = 0, time = 0, kills = 0 }
                    o.by[level] = t
                    for _, k in ipairs({ "xp", "time", "kills" }) do t[k] = t[k] + b[k] end
                end
                for k, v in pairs(st.loot or {}) do o.loot = o.loot or {}; o.loot[k] = (o.loot[k] or 0) + v end
            end
            return MoveMerged(db, cdb)
        end
    end
    local routes = { cdb.route }
    for _, r in ipairs(db.routes) do routes[#routes + 1] = r.stops end
    for _, stops in pairs(routes) do
        local have = {}
        for i = 1, #stops do stops[i].id = M[stops[i].id] or stops[i].id end
        for i = #stops, 1, -1 do have[stops[i].id] = i end          -- the first one stays
        for i = #stops, 1, -1 do if have[stops[i].id] ~= i then table.remove(stops, i) end end
    end
    cdb.active, cdb.routeSeen = M[cdb.active] or cdb.active, M[cdb.routeSeen] or cdb.routeSeen
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        Destroza_GrindingDB = Destroza_GrindingDB or {}
        DestrozaProfiles.Init({
            id = "grinding", title = "Destroza Grinding", addon = ADDON,
            keys = { "filters", "sort", "levelUp", "tracker", "gold", "prep", "timeMode", "bonus", "layers", "openMap", "autoSpot", "minimap", "area" },
        }, Destroza_GrindingDB)
        local db = Destroza_GrindingDB
        -- the two switches from before 1.28.0
        if not db.bonus then
            db.bonus = {}
            if db.caveBonus == false then db.bonus.cave = false end
            if db.fightBonus == false then for _, k in ipairs({ "melee", "calls", "ranged", "heals", "tough" }) do db.bonus[k] = false end end
        end
        db.caveBonus, db.fightBonus = nil, nil
        -- squishy and tanky mobs were one switch before 1.36.0
        if db.bonus.tough == false and db.bonus.squishy == nil then db.bonus.squishy = false end
        Fill(Destroza_GrindingDB, DEFAULTS)
        ns.db = Destroza_GrindingDB
        Destroza_GrindingCharDB = Destroza_GrindingCharDB or {}
        ns.cdb = Destroza_GrindingCharDB
        ns.cdb.stats = ns.cdb.stats or {}
        MoveMerged(ns.db, ns.cdb)
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        self:RegisterEvent("PLAYER_LEVEL_UP")
        -- every module starts on its own: one that fails can't stop the rest
        for _, m in ipairs({ { "Session", ns.Session.Init }, { "Tracker", ns.Tracker.Init }, { "Minimap", ns.InitMinimap }, { "Area", ns.Area.Update } }) do
            local ok, err = pcall(m[2])
            if not ok then
                ns.Print(m[1] .. " could not start - please send this to the author:")
                print("|cffff5555" .. tostring(err) .. "|r")
            end
        end
    elseif event == "PLAYER_LEVEL_UP" then
        OnLevelUp(tonumber(arg1) or ns.Level())
    end
end)

SLASH_DESTROZAGRINDING1 = "/dgrind"
SLASH_DESTROZAGRINDING2 = "/grinding"
SlashCmdList.DESTROZAGRINDING = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "go" then ns.GoBest()
    elseif msg == "next" then ns.GoNext()
    elseif msg == "stop" then ns.Stop()
    elseif msg == "pause" then ns.Session.Pause()
    elseif msg == "help" then
        ns.Print("/dgrind - window, /dgrind go - best spot, /dgrind next - next alternative, /dgrind stop - end the current spot, /dgrind pause - pause measuring")
    else ns.Toggle() end
end
