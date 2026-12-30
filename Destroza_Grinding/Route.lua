-- Destroza Grinding - Route: the spots you plan to visit, one after the other
-- Saved for each character: { { id, from = level, auto = suggested }, ... },
-- always in the order of the levels. "Suggest route" only replaces its own
-- stops; the ones you added or changed stay.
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
    table.insert(Stops(), { id = spot.id, from = Clamp(from or math.max(ns.Level(), ns.Engine.StartLevel(spot))) })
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
    ns.cdb.route, ns.cdb.routeSeen = {}, nil
    ns.Refresh()
end

-- The stop for a level: the last one that has started. And the one after it.
function R.Due(level)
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
    local first, last = math.max(ns.MIN_LEVEL, ns.Level()), ns.MaxLevel() - 1
    if first > last then return end
    local E, side = ns.Engine, ns.Side()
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
