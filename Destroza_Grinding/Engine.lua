-- Destroza Grinding - Engine: which spots suit a level, best first
--
-- Score of a spot = XP a mob of that level is worth to you
--                 x kills an hour the camp can feed you (levels off: one
--                   character can't kill 500 mobs an hour)
--                 x small bonus for reported fast respawns and video spots
--                 x small bonus for quests you can do there on the side
-- Points = score in % of the best spot in the list (best = 100).
-- It only ranks spots against each other. It is no XP-per-hour promise -
-- that is what the measured value of each spot is for (Session.lua).
local _, ns = ...

local E = {}
ns.Engine = E

local KILL_CAP = 170
local QUEST_BONUS, QUEST_MAX = 0.04, 5     -- per open quest, at most 5 count

-- Levels below you at which a mob turns grey (no XP)
local function GreyDiff(level)
    if level < 10 then return 5 elseif level < 20 then return 6 elseif level < 30 then return 7
    elseif level < 40 then return 8 elseif level < 45 then return 10 elseif level < 50 then return 11
    elseif level < 55 then return 12 end
    return 13
end

E.GreyDiff = GreyDiff

local function MobValue(level, mob)
    local d = mob - level
    local grey = GreyDiff(level)
    if d <= -grey or d > 3.4 then return 0 end
    local xp = (level * 5 + 45) * (d >= 0 and (1 + 0.05 * d) or (1 + d / (grey + 4)))
    -- mobs above you resist, dodge and live longer
    local ease = d <= 0.75 and 1 or d <= 1.75 and 0.85 or d <= 2.75 and 0.65 or 0.4
    return xp * ease, xp, ease
end

-- The score and what it is made of (for the tooltip)
function E.Score(spot, level)
    local t = spot.tags or {}
    local kills = spot.kph and spot.kph > 0 and spot.kph or 150
    local bonus = t.video and 1.25 or (t.hyper or t.fast or t.tip) and 1.15 or t.slowed and 0.8 or 1
    if spot.custom then bonus = 1.25 end
    -- XP an hour measured in a video: better farms get more than weaker ones
    local measured = ns.VideoFactor(spot)
    if measured then bonus = 1.25 * measured end
    -- a good name does not help a camp you have outgrown
    if bonus > 1 and spot.avg < level - 5 then bonus = 1 end
    local value, xp, ease = MobValue(level, spot.avg)
    if value <= 0 then return 0 end
    local perHour = KILL_CAP * (1 - math.exp(-kills / KILL_CAP))
    local quests = ns.Quests.Count(spot, level)
    local extra = 1 + QUEST_BONUS * math.min(quests, QUEST_MAX)
    return value * perHour * bonus * extra,
        { xp = xp, ease = ease, kills = perHour, bonus = bonus, measured = measured, quests = quests, questBonus = extra }
end

-- Too low, fitting or too high for this level?
function E.Fit(spot, level)
    local d = spot.avg - level
    if d > 1.75 then return "hard", "Hard for you" end
    if d < -4 then return "low", "Low XP soon" end
    return "good", "Good level"
end

local function Allowed(spot, side, f)
    if side and spot.side ~= "B" and spot.side ~= side then return false end
    local t = spot.tags or {}
    if t.group and not f.group then return false end
    if f.aoe and not t.aoe then return false end
    if f.hyper and not (t.hyper or t.fast) then return false end
    if f.video and not (t.video or t.tip) then return false end
    if f.cloth and not t.cloth then return false end
    if f.skin and not t.skin then return false end
    return true
end

local byId
function E.Find(id)
    if not id then return nil end
    if not byId then
        byId = {}
        for _, s in ipairs(ns.SPOTS) do byId[s.id] = s end
    end
    if byId[id] then return byId[id] end
    for _, s in ipairs(ns.db.custom) do if s.id == id then return s end end
end

-- { { spot, score, pct (of the best), dist (yards or nil) }, ... }
function E.Rank(level, side)
    level = level or ns.Level()
    side = side or ns.Side()
    local list = {}
    local function Take(spots)
        for _, s in ipairs(spots) do
            if Allowed(s, side, ns.db.filters) then
                local sc, parts = E.Score(s, level)
                if sc > 0 then list[#list + 1] = { spot = s, score = sc, parts = parts } end
            end
        end
    end
    Take(ns.SPOTS)
    Take(ns.db.custom)
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.spot.id < b.spot.id
    end)
    local top = list[1] and list[1].score or 1
    -- small rich camps feed fewer kills: the gold list goes further down
    local floor = ns.db.sort == "Gold" and 0.3 or 0.45
    local out = {}
    for _, e in ipairs(list) do
        e.pct = e.score / top
        e.points = math.floor(e.pct * 100 + 0.5)
        if e.pct >= floor or #out < 3 then out[#out + 1] = e end
        if #out >= 40 and ns.db.sort ~= "Gold" then break end
    end
    for _, e in ipairs(out) do e.dist, e.why = ns.Distance(e.spot) end
    if ns.db.sort == "Gold" then
        table.sort(out, function(a, b)
            local ga, gb = ns.Loot.Gold(a.spot), ns.Loot.Gold(b.spot)
            if ga ~= gb then return ga > gb end
            return a.spot.id < b.spot.id
        end)
        for i = #out, 41, -1 do out[i] = nil end
    elseif ns.db.sort == "Nearest" then
        table.sort(out, function(a, b)
            local da, db = a.dist or math.huge, b.dist or math.huge
            if da ~= db then return da < db end
            if a.score ~= b.score then return a.score > b.score end
            return a.spot.id < b.spot.id
        end)
    end
    return out
end

-- The flight master of your side closest to the spot, in the same zone
function E.Flight(spot, side)
    side = side or ns.Side()
    local z = ns.ZONES[spot.map]
    local w, h = z and z[2] or 3, z and z[3] or 2
    local best, bestD
    for _, f in ipairs(ns.FLIGHTS) do
        if f.map == spot.map and (f.side == "B" or not side or f.side == side) then
            local d = (((f.x - spot.x) * w) ^ 2 + ((f.y - spot.y) * h) ^ 2) ^ 0.5 / 100
            if not bestD or d < bestD then best, bestD = f, d end
        end
    end
    return best, z and z[2] and bestD or nil
end
