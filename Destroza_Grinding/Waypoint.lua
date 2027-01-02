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
    local map = spot.map or spot.m      -- a quest has m
    if not (C_Map.SetUserWaypoint and UiMapPoint) then return false end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(map) then return false end
    local ok = pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, spot.x / 100, spot.y / 100))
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

local reached                   -- the active spot was reached: mobs of it were killed
local stopped                   -- ended by hand: do not start it again by itself

function ns.Go(spot)
    ns.cdb.active = spot.id
    reached, stopped = false, nil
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
    stopped = ns.cdb.active
    ns.cdb.active = nil
    ns.Refresh()
end

-------------------------------------------------------------------------------
-- Finds the spot by itself: you kill its mobs inside its area while the window
-- or the tracker is open
-------------------------------------------------------------------------------
local KILLS, KILLS_ON_WAY = 3, 8        -- more while you are on the way to a spot you chose
local EDGE, BREAK = 45, 180             -- yards around the area that still count; seconds that end a row of kills
local byMob
local guess = { n = 0, at = 0 }

local function SpotsWith(name)
    if not byMob then
        byMob = {}
        for _, s in ipairs(ns.SPOTS) do
            for _, mob in ipairs(s.mobs or {}) do
                byMob[mob] = byMob[mob] or {}
                table.insert(byMob[mob], s)
            end
        end
    end
    return byMob[name] or {}
end

-- Yards you stand east and south of a spot, nil on another continent
local function Offset(spot)
    local map, x, y = ns.PlayerPos()
    if not (map and x) then return nil end
    local c1, x1, y1 = World(map, x, y)
    local c2, x2, y2 = World(spot.map, spot.x / 100, spot.y / 100)
    if c1 and c2 then
        if c1 ~= c2 then return nil end
        return y2 - y1, x2 - x1         -- world x grows to the north, y to the west
    end
    local w, h = ns.Area.ZoneSize(spot.map)
    if map ~= spot.map or not w then return nil end
    return (x - spot.x / 100) * w, (y - spot.y / 100) * h
end

-- How far outside its area you stand: 0 = inside, nil = not near
local function Outside(spot)
    local e, s = Offset(spot)
    if not e then return nil end
    local p = ns.Area.Shape(spot)
    if math.sqrt(e * e + s * s) > p.far + EDGE then return nil end
    local inside, best = false, math.huge
    local x1, y1 = p[#p - 1], p[#p]
    for i = 1, #p, 2 do
        local x2, y2 = p[i], p[i + 1]
        if (y1 > s) ~= (y2 > s) and e < (x2 - x1) * (s - y1) / (y2 - y1) + x1 then inside = not inside end
        local dx, dy = x2 - x1, y2 - y1
        local len = dx * dx + dy * dy
        local t = len > 0 and math.max(0, math.min(1, ((e - x1) * dx + (s - y1) * dy) / len)) or 0
        best = math.min(best, math.sqrt((e - x1 - t * dx) ^ 2 + (s - y1 - t * dy) ^ 2))
        x1, y1 = x2, y2
    end
    return inside and 0 or best <= EDGE and best or nil, math.sqrt(e * e + s * s)
end

function ns.InArea(spot) return Outside(spot) == 0 end

-- The spot whose mob you just killed
local function SpotOfKill(name)
    local active, best, bestOut, bestD = ns.ActiveSpot(), nil, nil, nil
    local function Try(s)
        if ns.db.ignored[s.id] then return end
        local out, d = Outside(s)
        -- the active one wins where two areas meet
        if out and (not best or s == active or best ~= active and (out < bestOut or out == bestOut and d < bestD)) then best, bestOut, bestD = s, out, d end
    end
    for _, s in ipairs(SpotsWith(name)) do Try(s) end
    for _, s in ipairs(ns.db.custom) do
        for _, mob in ipairs(s.mobs or {}) do if mob == name then Try(s) end end
    end
    return best
end

function ns.DetectSpot(name, now)
    if ns.db.autoSpot == false or not (ns.Tracker.IsShown() or ns.WindowShown()) then return end
    local spot = SpotOfKill(name)
    if not spot then return end
    if spot.id ~= stopped then stopped = nil end
    if spot.id == ns.cdb.active then
        reached, guess.id = true, nil
        return
    elseif stopped then return end
    if guess.id ~= spot.id or now - guess.at > BREAK then guess.id, guess.n = spot.id, 0 end
    guess.n, guess.at = guess.n + 1, now
    if guess.n < ((not ns.cdb.active or reached ~= false) and KILLS or KILLS_ON_WAY) then return end
    if ns.cdb.active then ClearWaypoint() end
    ns.cdb.active, reached, guess.id = spot.id, true, nil
    if ns.Route.Has(spot.id) then ns.cdb.routeSeen = spot.id end
    ns.Print(("You are grinding at |cffffffff%s|r, it is your active spot now."):format(spot.name))
    ns.Refresh()
end

-- Not in dungeons, raids and battlegrounds: there it does not listen at all
local kills = CreateFrame("Frame")
kills:RegisterEvent("PLAYER_ENTERING_WORLD")
kills:SetScript("OnEvent", function(self, event, msg)
    if event == "PLAYER_ENTERING_WORLD" then
        if IsInInstance and IsInInstance() then
            self:UnregisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
            guess.id = nil
        else
            self:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
        end
        return
    end
    -- the client may hide chat text in some fights: then this kill is skipped
    local ok, xp, name = pcall(ns.Session.KillXP, msg)
    if ok and xp and ns.cdb then ns.DetectSpot(name, GetTime()) end
end)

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
