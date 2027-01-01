-- Destroza Grinding - Waypoint: distances, map waypoint, the active spot
local _, ns = ...

local HERE = 130                -- yards: closer than this you are at the spot
ns.HERE = HERE

-- World position of a map point: continent, x, y (yards)
local function World(map, x, y)
    if not (C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not ok or not cont or not pos then return nil end
    local px, py = pos:GetXY()
    return cont, px, py
end

function ns.Continent(spot) return (World(spot.map, spot.x / 100, spot.y / 100)) end

function ns.PlayerPos()
    local map = C_Map.GetBestMapForUnit("player")
    if not map then return nil end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return map end
    local x, y = pos:GetXY()
    return map, x, y
end

-- Yards to the spot; nil (and why) on another continent, inside an
-- instance, or when the client can't measure across zones
function ns.Distance(spot)
    local map, x, y = ns.PlayerPos()
    if not (map and x) then return nil end
    local c1, x1, y1 = World(map, x, y)
    local c2, x2, y2 = World(spot.map, spot.x / 100, spot.y / 100)
    if c1 and c2 then
        if c1 ~= c2 then return nil, "other continent" end
        return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2)
    end
    local z = ns.ZONES[spot.map]
    if map ~= spot.map or not (z and z[2]) then return nil, map ~= spot.map and "other zone" or nil end
    return math.sqrt(((x - spot.x / 100) * z[2]) ^ 2 + ((y - spot.y / 100) * z[3]) ^ 2)
end

function ns.FormatDistance(d, why)
    if not d then return why or "distance unknown" end
    if d < HERE then return "you are here" end
    if d < 1000 then return ("%d yd"):format(d) end
    return ("%.1fk yd"):format(d / 1000)
end

-- true when the game took the waypoint
function ns.SetWaypoint(spot)
    if not (C_Map.SetUserWaypoint and UiMapPoint) then return false end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(spot.map) then return false end
    local ok = pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(spot.map, spot.x / 100, spot.y / 100))
    end)
    if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
    return ok
end

local function ClearWaypoint()
    if C_Map.ClearUserWaypoint then C_Map.ClearUserWaypoint() end
end

function ns.ShowOnMap(spot)
    ns.SetWaypoint(spot)
    ns.Area.Look(spot)
    if InCombatLockdown() then ns.Print("The map can be opened after the fight.") return end
    if OpenWorldMap then
        OpenWorldMap(spot.map)
    elseif WorldMapFrame then
        if not WorldMapFrame:IsShown() then ToggleWorldMap() end
        WorldMapFrame:SetMapID(spot.map)
    end
end

-------------------------------------------------------------------------------
-- The active spot
-------------------------------------------------------------------------------
function ns.ActiveSpot() return ns.Engine.Find(ns.cdb.active) end

function ns.Go(spot)
    ns.cdb.active = spot.id
    if ns.Route.Has(spot.id) then ns.cdb.routeSeen = spot.id end
    local ok = ns.SetWaypoint(spot)
    ns.Print(("%s |cffffffff%s|r - %s %.1f, %.1f (mobs %d-%d)"):format(
        ok and "Waypoint set:" or "Your spot (the game allows no waypoint on this map):",
        spot.name, ns.ZoneName(spot.map), spot.x, spot.y, spot.lo, spot.hi))
    if ns.db.openMap then ns.ShowOnMap(spot) end
    ns.Refresh()
end

function ns.Stop()
    if ns.cdb.active then ClearWaypoint() end
    ns.cdb.active = nil
    ns.Refresh()
end

local function NothingHere()
    if ns.Level() < ns.MIN_LEVEL then
        ns.Print(("Do the first quests up to level %d - grinding starts after that."):format(ns.MIN_LEVEL))
    elseif ns.Level() >= ns.MaxLevel() then
        ns.Print("You are at the maximum level. Well done!")
    else
        ns.Print("No spot fits your filters - switch some off in the window.")
    end
end

function ns.GoBest()
    local best = ns.Level() < ns.MaxLevel() and ns.Engine.Rank()[1]
    if best then ns.Go(best.spot) else NothingHere() end
end

-- The stop of your route if one is due, else the alternative after the active
-- one (camp full, someone was faster ...)
function ns.GoNext()
    local due = ns.Route.Waiting()
    if due then return ns.Go(due.spot) end
    local list = ns.Level() < ns.MaxLevel() and ns.Engine.Rank() or {}
    if #list == 0 then return NothingHere() end
    local at = 0
    for i, e in ipairs(list) do if e.spot.id == ns.cdb.active then at = i end end
    ns.Go(list[at % #list + 1].spot)
end

-------------------------------------------------------------------------------
-- Own spots
-------------------------------------------------------------------------------
function ns.AddSpotHere(name)
    local map, x, y = ns.PlayerPos()
    if not (map and x) then ns.Print("Your position is not available here.") return end
    local lv = ns.Level()
    local lo, hi, mob = lv, lv, nil
    -- a targeted mob gives level and name
    if UnitExists("target") and not UnitIsPlayer("target") and UnitCanAttack("player", "target") then
        local ok, tl, tn = pcall(function() return UnitLevel("target") + 0, UnitName("target") .. "" end)
        if ok and tl > 0 then lo, hi, mob = tl, tl, tn end
    end
    name = (name or ""):match("^%s*(.-)%s*$")
    if name == "" then name = mob and (mob .. " camp") or "My spot" end
    ns.db.customCount = (ns.db.customCount or 0) + 1
    local s = {
        id = "own-" .. ns.db.customCount, custom = true, map = map,
        x = math.floor(x * 1000 + 0.5) / 10, y = math.floor(y * 1000 + 0.5) / 10,
        side = ns.Side() or "B", lo = lo, hi = hi, avg = (lo + hi) / 2, n = 0, resp = 0, kph = 0,
        name = name, mobs = { mob }, tags = {}, note = "Your own spot.",
    }
    table.insert(ns.db.custom, s)
    ns.Print(("Saved: |cffffffff%s|r - %s %.1f, %.1f"):format(s.name, ns.ZoneName(map), s.x, s.y))
    ns.Refresh()
    return s
end

function ns.ToggleFavorite(spot)
    ns.db.favs[spot.id] = not ns.db.favs[spot.id] or nil
    ns.Refresh()
end

function ns.Ignore(spot)
    ns.db.ignored[spot.id] = true
    ns.Print(("%s is hidden now. Options has a button that brings hidden spots back."):format(spot.name))
    ns.Refresh()
end

function ns.RemoveSpot(spot)
    for i, s in ipairs(ns.db.custom) do
        if s.id == spot.id then table.remove(ns.db.custom, i) break end
    end
    if ns.cdb.active == spot.id then ns.Stop() end
    ns.cdb.stats[spot.id], ns.db.favs[spot.id], ns.db.ignored[spot.id], ns.db.caves[spot.id] = nil, nil, nil, nil
    ns.Route.Remove(spot.id)
    ns.Refresh()
end
