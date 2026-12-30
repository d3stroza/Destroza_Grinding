-- Destroza Grinding - Route: the spots you plan to visit, one after the other
-- Saved for each character: { { id, from = level, auto = suggested }, ... },
-- always in the order of the levels. "Suggest route" only replaces its own
-- stops; the ones you added or changed stay.
-- Saved routes are shared by all characters of the account. A character works
-- on a copy; cdb.routeId tells which saved route it came from.
local _, ns = ...

local R = {}
ns.Route = R

local WEAK = 0.8                -- a stop is left when it gives less than this of the best spot
local FAVORITE, NEAR = 1.3, 1.1 -- advantage of favorites and of staying on the continent
local AHEAD = 2                 -- a stop is picked for its first level and this many more

local function Stops()
    ns.cdb.route = ns.cdb.route or {}
    return ns.cdb.route
end

local function Sort()
    local t = Stops()
    for i, s in ipairs(t) do s.n = i end        -- table.sort is not stable
    table.sort(t, function(a, b) if a.from ~= b.from then return a.from < b.from end return a.n < b.n end)
    for _, s in ipairs(t) do s.n = nil end
end

local function Clamp(level) return math.max(ns.MIN_LEVEL, math.min(ns.MaxLevel() - 1, level)) end

-- First level of the plan: yours, or the one chosen for another character
function R.Start()
    local own = ns.Level()
    return R.start or own < ns.MaxLevel() and math.max(ns.MIN_LEVEL, own) or ns.MIN_LEVEL
end

function R.SetStart(level)
    R.start = level and Clamp(math.floor(level)) or nil
    ns.Refresh()
end

-- { { spot, from, to, stop, index }, ... }
function R.List()
    local out = {}
    for i, s in ipairs(Stops()) do
        local spot = ns.Engine.Find(s.id)
        if spot then out[#out + 1] = { spot = spot, from = s.from, stop = s, index = i } end
    end
    for i, e in ipairs(out) do e.to = math.max(e.from, (out[i + 1] and out[i + 1].from or ns.MaxLevel()) - 1) end
    return out
end

function R.Has(id)
    for _, s in ipairs(Stops()) do if s.id == id then return s end end
end

function R.Add(spot, from)
    if R.Has(spot.id) then return end
    table.insert(Stops(), { id = spot.id, from = Clamp(from or math.max(R.Start(), ns.Engine.StartLevel(spot))) })
    Sort()
    ns.Refresh()
end

function R.Remove(id)
    local t = Stops()
    for i = #t, 1, -1 do if t[i].id == id then table.remove(t, i) end end
    ns.Refresh()
end

function R.Step(stop, n)
    stop.from, stop.auto = Clamp(stop.from + n), nil
    Sort()
    ns.Refresh()
end

-- Swap places with the neighbour; the levels stay where they are
function R.Move(e, dir)
    local list = R.List()
    local at
    for i, o in ipairs(list) do if o.stop == e.stop then at = i end end
    local other = at and list[at + dir]
    if not other then return end
    local a, b = e.stop, other.stop
    a.id, b.id = b.id, a.id
    a.auto, b.auto = nil, nil
    ns.Refresh()
end

function R.Clear()
    ns.cdb.route, ns.cdb.routeSeen, ns.cdb.routeId = {}, nil, nil
    ns.Refresh()
end

-- The stop for a level: the last one that has started. And the one after it.
function R.Due(level)
    if level >= ns.MaxLevel() then return end
    local due, after
    for _, e in ipairs(R.List()) do
        if e.from <= level then due = e elseif not after then after = e end
    end
    return due, after
end

-- The stop for your level, as long as you have not been sent there yet
function R.Waiting()
    local due = R.Due(ns.Level())
    if due and due.spot.id ~= ns.cdb.active and ns.cdb.routeSeen ~= due.spot.id then return due end
end

-------------------------------------------------------------------------------
-- Fill the gaps up to the maximum level
-------------------------------------------------------------------------------
function R.Suggest()
    local first, last = R.Start(), ns.MaxLevel() - 1
    local E, side = ns.Engine, ns.ViewSide()
    local keep, fixed, used = {}, {}, {}
    for _, s in ipairs(Stops()) do
        if not s.auto and E.Find(s.id) then
            keep[#keep + 1] = s
            used[s.id] = true
            fixed[math.max(first, s.from)] = E.Find(s.id)
        end
    end
    local pool = {}
    for _, list in ipairs({ ns.SPOTS, ns.db.custom }) do
        for _, s in ipairs(list) do if E.Allowed(s, side, {}) then pool[#pool + 1] = s end end
    end
    local opt = { pace = E.Pace(), plain = true }       -- open quests change until then
    local memo = {}
    local function Score(s, level)
        local m = memo[s] or {}
        memo[s] = m
        m[level] = m[level] or (E.Score(s, level, opt))
        return m[level]
    end
    local cur
    for level = first, last do
        if fixed[level] then
            cur = fixed[level]
        elseif not fixed[level + 1] then        -- not for a single level before your own stop
            local top = 0
            for _, s in ipairs(pool) do top = math.max(top, Score(s, level)) end
            if not cur or Score(cur, level) < WEAK * top or cur.avg < level - 5 then
                local best, bestV
                local here = cur and ns.Continent(cur)
                for _, s in ipairs(pool) do
                    local now = Score(s, level)
                    if not used[s.id] and now >= 0.6 * top and now > 0 and E.Fit(s, level) ~= "hard" then
                        local v = 0
                        for l = level, math.min(last, level + AHEAD) do v = v + Score(s, l) end
                        if ns.db.favs[s.id] then v = v * FAVORITE end
                        if here and ns.Continent(s) == here then v = v * NEAR end
                        if not bestV or v > bestV then best, bestV = s, v end
                    end
                end
                if best and best ~= cur then
                    keep[#keep + 1] = { id = best.id, from = level, auto = true }
                    used[best.id] = true
                    cur = best
                end
            end
        end
    end
    ns.cdb.route = keep
    Sort()
    ns.Refresh()
end

-------------------------------------------------------------------------------
-- Saved routes
-------------------------------------------------------------------------------
local function Copy(stops)
    local out = {}
    for i, s in ipairs(stops) do out[i] = { id = s.id, from = s.from, auto = s.auto } end
    return out
end

local function ByName(name)
    for _, r in ipairs(ns.db.routes) do if r.name:lower() == name:lower() then return r end end
end

local function Clean(name)
    name = (name or ""):gsub("[|;\r\n]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
    return name:sub(1, 40)
end

function R.Names()
    local out = {}
    for i, r in ipairs(ns.db.routes) do out[i] = r.name end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end

-- The saved route this character works on
function R.Saved()
    for _, r in ipairs(ns.db.routes) do if r.id == ns.cdb.routeId then return r end end
end

-- Would loading another route lose something?
function R.Unsaved()
    local now, saved = Stops(), R.Saved()
    if #now == 0 and not saved then return false end
    if not saved or #saved.stops ~= #now then return true end
    for i, s in ipairs(now) do
        local o = saved.stops[i]
        if o.id ~= s.id or o.from ~= s.from or (o.auto or false) ~= (s.auto or false) then return true end
    end
    return false
end

local function Create(name, side, stops)
    local top = 0
    for _, r in ipairs(ns.db.routes) do top = math.max(top, r.id) end
    ns.db.routes[#ns.db.routes + 1] = { id = top + 1, name = name, side = side, stops = stops }
    return ns.db.routes[#ns.db.routes]
end

-- Save under the name it has (nil), or as a new route. Returns why it failed.
function R.Save(name)
    local saved = R.Saved()
    if name then
        name = Clean(name)
        if name == "" then return "The route needs a name." end
        if ByName(name) then return ("There already is a route called \"%s\"."):format(name) end
        saved = Create(name, nil, {})
        ns.cdb.routeId = saved.id
    end
    if not saved then return "The route needs a name." end
    saved.stops, saved.side = Copy(Stops()), ns.ViewSide()
    ns.Print(("Route \"%s\" saved for all your characters."):format(saved.name))
    ns.Refresh()
end

function R.Rename(name)
    local saved = R.Saved()
    name = Clean(name)
    if not saved or name == saved.name then return end
    if name == "" then return "The route needs a name." end
    local other = ByName(name)
    if other and other ~= saved then return ("There already is a route called \"%s\"."):format(name) end
    saved.name = name
    ns.Refresh()
end

function R.Load(name)
    local r = ByName(name)
    if not r then return end
    ns.cdb.route, ns.cdb.routeId, ns.cdb.routeSeen = Copy(r.stops), r.id, nil
    if r.side and ns.Side() and r.side ~= ns.ViewSide() then
        ns.viewSide = r.side ~= ns.Side() and r.side or nil
    end
    ns.Refresh()
end

-- The stops on this character stay
function R.Delete()
    for i, r in ipairs(ns.db.routes) do
        if r.id == ns.cdb.routeId then table.remove(ns.db.routes, i) break end
    end
    ns.cdb.routeId = nil
    ns.Refresh()
end

-- As text, for another account or a friend. Own spots only exist here.
function R.Export()
    local parts, left = {}, 0
    for _, e in ipairs(R.List()) do
        if e.spot.custom then left = left + 1
        else parts[#parts + 1] = e.spot.id .. "@" .. e.from .. (e.stop.auto and "a" or "") end
    end
    local saved = R.Saved()
    return ("DGR1;%s;%s;%s"):format(saved and saved.name or "Route", ns.ViewSide() or "B", table.concat(parts, ",")), left
end

-- Adds the route to the saved ones. Returns its name, or nil and why not.
function R.Import(text)
    local name, side, list = (text or ""):match("^%s*DGR1;([^;]*);([ABH]);([%w%-@,]+)%s*$")
    if not name then return nil, "This is not a route from Destroza Grinding." end
    local stops, seen, lost = {}, {}, 0
    for id, from, auto in list:gmatch("([%d%-]+)@(%d+)(a?)") do
        if ns.Engine.Find(id) and not seen[id] then
            seen[id] = true
            stops[#stops + 1] = { id = id, from = Clamp(tonumber(from)), auto = auto == "a" or nil }
        else
            lost = lost + 1
        end
    end
    if #stops == 0 then return nil, "None of the spots in this route are known here." end
    table.sort(stops, function(a, b) if a.from ~= b.from then return a.from < b.from end return a.id < b.id end)
    name = Clean(name)
    if name == "" then name = "Route" end
    local base, n = name, 2
    while ByName(name) do name, n = base:sub(1, 36) .. " " .. n, n + 1 end
    Create(name, side ~= "B" and side or nil, stops)
    if lost > 0 then ns.Print(("%d stops of the imported route are not known here and were left out."):format(lost)) end
    return name
end
