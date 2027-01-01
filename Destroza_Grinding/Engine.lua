-- Destroza Grinding - Engine: which spots suit a level, best first
--
-- Score of a spot = XP a mob of that level is worth to you
--                 x kills an hour: your pace (measured), faster or slower by
--                   how the mobs fight, but no more than the camp has. More
--                   than 250 an hour is no gain, nobody kills that fast.
--                   Where you measured yourself, your XP an hour counts instead
--                 x small bonus for caves and spots named by others
-- Points = score in % of the best spot in the list (best = 100).
-- Quests you can do there on the side are only shown, they do not count.
-- The XP an hour next to them is an estimate until you have measured a spot.
local _, ns = ...

local E = {}
ns.Engine = E

local CAVE_BONUS = 1.25

-- Camps inside a cave, mine or den. The spawn data does not know this: by
-- place name, mobs and coordinates; camps that are only partly inside are left
-- out. A right-click on a spot changes it (ns.db.caves).
local CAVES = {
    ["1429-391-826"] = true, ["1429-610-492"] = true,       -- Fargodeep Mine, Jasperlode Mine
    ["1426-425-550"] = true, ["1438-530-503"] = true,       -- Wendigo cave, Fel Rock
    ["1438-448-587"] = true, ["1438-440-611"] = true,       -- Ban'ethil Barrow Den
    ["1412-618-456"] = true, ["1411-525-92"] = true,        -- Venture Co. Mine, Skull Rock
    ["1413-603-36"] = true, ["1442-726-612"] = true,        -- Boulder Lode Mine, Windshear Mine
    ["1440-409-328"] = true, ["1424-296-553"] = true,       -- Thistlefur Hold, Azurelode Mine
    ["1424-440-302"] = true, ["1441-274-510"] = true,       -- Yeti cave, Roguefeather Den
    ["1431-657-682"] = true, ["1434-474-66"] = true,        -- Roland's Doom, Kurzen's Stockpile
    ["1445-311-217"] = true, ["1434-434-481"] = true,       -- Darkmist Cavern, Ironjaw Basilisk cave
    ["1445-326-653"] = true,                                -- Bloodfen Burrow
    ["2548-296-740"] = true, ["1425-575-428"] = true,       -- Cinder Scale Cave, Skulk Rock
}
E.CAVES = CAVES

-- A cave next to other camps gives its name to the spot, else the bigger part decides
function E.IsCave(spot)
    local own = ns.db.caves[spot.id]
    if own ~= nil then return own end
    return CAVES[spot.id] == true
end

function E.SetCave(spot, on)
    ns.db.caves[spot.id] = on
    if on == (CAVES[spot.id] == true) then ns.db.caves[spot.id] = nil end
    ns.Refresh()
end

-- Levels below you at which a mob turns grey (no XP)
local function GreyDiff(level)
    if level < 10 then return 5 elseif level < 20 then return 6 elseif level < 30 then return 7
    elseif level < 40 then return 8 elseif level < 45 then return 10 elseif level < 50 then return 11
    elseif level < 55 then return 12 end
    return 13
end

E.GreyDiff = GreyDiff

-- How well you handle mobs above your level, chosen in the Options for each
-- character: levels above you up to which a mob counts how much, because of
-- breaks and deaths. The slower fights come on top (CLEAR). "hard" from
E.STRENGTH = { "Careful", "Normal", "Strong" }
local STRENGTH = {
    Careful = { { 0.25, 1 }, { 0.75, 0.95 }, { 1.75, 0.75 }, { 2.75, 0.55 }, hard = 1.25, start = 0.5 },
    Normal  = { { 0.75, 1 }, { 1.75, 0.92 }, { 2.75, 0.78 }, { 3.4, 0.55 }, hard = 1.75, start = 1 },
    Strong  = { { 2.75, 1 }, { 3.75, 0.9 }, { 4.9, 0.75 }, hard = 2.75, start = 2 },
}
local function Strength() return STRENGTH[ns.cdb.strength] or STRENGTH.Normal end

-- Clear speed against mobs above your level, for everybody: about 7% more
-- health and armor a level, and more misses, parries and glancing blows (40%
-- of your white hits at 3 levels, for much less damage). Kills an hour at 0, 1,
-- 2, ... levels above you; a part of the time is not fighting.
local CLEAR = { [0] = 1, 0.93, 0.82, 0.68, 0.54, 0.42 }
local function Clear(level, mob)
    local d = math.max(0, math.min(4.99, mob - level))
    local n = math.floor(d)
    return CLEAR[n] + (CLEAR[n + 1] - CLEAR[n]) * (d - n)
end

local function MobValue(level, mob)
    local d = mob - level
    local grey = GreyDiff(level)
    local ease
    for _, s in ipairs(Strength()) do if d <= s[1] then ease = s[2] break end end
    if d <= -grey or not ease then return 0 end
    local xp = (level * 5 + 45) * (d >= 0 and (1 + 0.05 * d) or (1 + d / (grey + 4)))
    return xp * ease, xp, ease
end

-------------------------------------------------------------------------------
-- Kills an hour: your pace, as long as the camp has enough mobs
-------------------------------------------------------------------------------
local MOST = 250                        -- kills an hour, faster is not possible
local USUAL, USUAL_AOE = 150, 180       -- your pace as long as you have not measured any
local ENOUGH = 1800                     -- seconds of a usual pace mixed into yours
local AOE_CLASS = { MAGE = true, PALADIN = true, WARLOCK = true }

-- What the camp has in an hour
local function Supply(spot)
    local n = spot.kph and spot.kph > 0 and spot.kph or 150
    local t = spot.tags or {}
    if t.hyper or t.fast then n = n * 1.5 elseif t.slowed then n = n * 0.7 end
    return math.min(MOST, n)
end

-- Which bonuses and penalties count: the buttons above the list. A profile from
-- before 1.28.0 does not have them: all count.
function E.Counts(key) return not ns.db.bonus or ns.db.bonus[key] ~= false end

-- Layer changes an hour you plan with, 0 = off
function E.Layers()
    local l = ns.db.layers
    return l and l.on and (l.perHour or 10) or 0
end

-- Text that changes with every setting the score depends on
function E.Settings()
    local out = { ns.cdb.strength or "", E.Layers() }
    for _, b in ipairs(E.BONUS) do out[#out + 1] = E.Counts(b[2]) and 1 or 0 end
    return table.concat(out, ",")
end

-- key, tip and width of the buttons
E.BONUS = {
    { "Melee", "melee", "Full melee camps: 25% more kills an hour.", 42 },
    { "Calls", "calls", "Mobs that call others for help: 25% more kills an hour.", 38 },
    { "Ranged", "ranged", "Ranged attackers: fewer kills an hour, half their part of the camp. 50% ranged mobs mean 25% less.", 48 },
    { "Heals", "heals", "Mobs that heal: 25% fewer kills an hour.", 40 },
    { "Tanky", "tough", "Health and armor: up to 25% more kills an hour for squishy mobs, up to 25% less for tanky ones.", 40 },
    { "Cave", "cave", "Caves, mines and dens: 25% more.", 38 },
    { "Video", "video", "Spots named in videos or by players: 10% more. Where the video shows XP per hour: 20% less to 40% more, depending on how good that was for the level.", 40 },
}

-- How the mobs fight: full melee and calls for help are faster, casters and
-- heals slower, squishy mobs faster than tanky ones (Traits.lua)
local function Fight(spot)
    local t = ns.Traits.Fight(spot)
    local f = { melee = t.melee, ranged = t.ranged,
        rangedF = (E.Counts("melee") and t.meleeF or 1) * (E.Counts("ranged") and t.shootF or 1),
        healF = E.Counts("heals") and t.healF or 1,
        callF = E.Counts("calls") and t.callF or 1,
        toughF = E.Counts("tough") and t.toughF or 1 }
    f.factor = f.rangedF * f.healF * f.callF * f.toughF
    return f
end

-- Kills an hour at this speed. With layer changes: each one is a full camp at
-- once. When they are used up, the rest of the hour lives on the respawn.
-- clear: slower against higher mobs, so the most you can kill is less there too
local function Kills(spot, speed, clear)
    speed = math.min(MOST, speed) * clear
    local supply = Supply(spot)
    if supply < MOST then supply = supply * 0.95 end    -- some are always missed: on the way, or taken by others
    local fresh = math.min(speed, E.Layers() * (spot.n or 0))
    local gain = 0
    if supply < speed and fresh > 0 then
        gain = fresh * (1 - supply / speed)
        supply = supply + gain
    end
    return math.min(speed, supply), supply, gain
end

-- { aoe = pull several mobs?, fast = pace at AoE spots, slow = everywhere
--   else, xp = your XP per kill compared with the formula }
function E.Pace()
    local sum = { [true] = { 0, 0, 0 }, [false] = { 0, 0, 0 } }
    local xpSum, xpTime, level = 0, 0, ns.Level()
    for id, st in pairs(ns.cdb.stats) do
        local counts, share = ns.Session.Measured(id)
        local spot = counts and E.Find(id)
        if spot then
            -- what you did many levels ago says less about you today. So do
            -- camps full of casters.
            local w = math.min(1, Fight(spot).factor) * st.time * share * math.exp(-math.abs(level - st.level) / 5)
            local t = sum[spot.tags.aoe == true]
            -- as if the camp were an average one: no gain or loss by how its mobs fight
            t[1], t[2] = t[1] + w * math.min(MOST, st.kills / st.time * 3600 / Fight(spot).factor / Clear(st.lt / st.time, spot.avg)), t[2] + w
            t[3] = t[3] + w * st.kills / st.time * 3600       -- as measured
            local _, xp = MobValue(st.lt / st.time, spot.avg)
            if xp and not spot.custom then
                xpSum, xpTime = xpSum + w * math.max(0.8, math.min(1.25, st.xp / st.kills / xp)), xpTime + w
            end
        end
    end
    -- half an hour of a usual pace is mixed in, so that a short test does not
    -- decide everything
    local function Mean(usual, ...)
        local n, w = usual * ENOUGH, ENOUGH
        for _, key in ipairs({ ... }) do n, w = n + sum[key][1], w + sum[key][2] end
        return n / w
    end
    local many = sum[true][2] > 0 and sum[true][3] / sum[true][2] or 0
    local aoe = ns.cdb.aoe
    if aoe == nil then      -- not chosen: by class, or because you clearly do it
        aoe = AOE_CLASS[select(2, UnitClass("player"))] or many > USUAL_AOE
    end
    local p = { aoe = aoe, xp = xpTime > 0 and xpSum / xpTime or 1, measured = sum[true][2] + sum[false][2] > 0 }
    if aoe then
        p.fast, p.slow = Mean(USUAL_AOE, true), Mean(USUAL, false)
    else
        p.fast = Mean(USUAL, true, false)
        p.slow = p.fast
    end
    return p
end

-- The score and what it is made of (for the tooltip)
-- opt.pace: result of E.Pace (for many spots in a row), opt.plain: without quests
function E.Score(spot, level, opt)
    local t = spot.tags or {}
    local pace = opt and opt.pace or E.Pace()
    local value, xp, ease = MobValue(level, spot.avg)
    if value <= 0 then return 0 end
    local fight, speed = Fight(spot), t.aoe and pace.fast or pace.slow
    local kills, supply, layered = Kills(spot, speed * fight.factor, Clear(level, spot.avg))
    local perHour = value * pace.xp * kills

    local video = E.Counts("video")
    local bonus = video and (t.video or t.tip) and 1.1 or 1
    if spot.custom then bonus = 1.25 end
    -- XP an hour measured in a video: better farms get more than weaker ones
    local measured = video and ns.VideoFactor(spot) or nil
    -- what the respawn allowed him says little about a camp you refill
    if measured and measured < 1 and layered > 0 then measured, bonus = nil, 1.1 end
    if measured then bonus = measured end
    -- a cave: short ways between many mobs, corners to pull casters around. A
    -- measured value has that in it already.
    local cave = not measured and E.Counts("cave") and E.IsCave(spot) and CAVE_BONUS or 1
    bonus = bonus * cave
    -- a good name does not help a camp you have outgrown
    if bonus > 1 and spot.avg < level - 5 then bonus, cave = 1, 1 end

    -- your own value beats all of that, more and more up to an hour
    local own
    local st, share = ns.Session.Measured(spot.id)
    if st then
        local _, was = MobValue(st.lt / st.time, spot.avg)
        if was and was > 0 then
            own = { share = share, time = st.time, kills = st.kills / st.time * 3600,
                xph = st.xp / st.time * 3600 * xp / was * Clear(level, spot.avg) / Clear(st.lt / st.time, spot.avg) }
            bonus = 1 + (bonus - 1) * (1 - share)
            cave = 1 + (cave - 1) * (1 - share)
            perHour = share * own.xph + (1 - share) * perHour
        end
    end
    local quests = opt and opt.plain and 0 or ns.Quests.Count(spot, level)
    return perHour * bonus,
        { xp = xp * pace.xp, ease = ease, kills = kills, bonus = bonus, cave = cave, fight = fight, measured = measured, quests = quests, pace = speed, clear = Clear(level, spot.avg), supply = supply, full = supply >= MOST, layered = layered,
          xph = perHour, own = own, aoe = t.aoe and pace.aoe, paced = pace.measured }
end

-- The first level a spot is good at: its mobs at most one level above you
function E.StartLevel(spot)
    return math.max(ns.MIN_LEVEL, math.min(ns.MaxLevel() - 1, math.ceil(spot.avg - Strength().start)))
end

-- Too low, fitting or too high for this level?
function E.Fit(spot, level)
    local d = spot.avg - level
    if d > Strength().hard then return "hard", "Hard for you" end
    if d < -4 then return "low", "Low XP soon" end
    return "good", "Good level"
end

function E.Allowed(spot, side, f)
    if ns.db.ignored[spot.id] then return false end
    if f.fav and not ns.db.favs[spot.id] then return false end
    if side and spot.side ~= "B" and spot.side ~= side then return false end
    local t = spot.tags or {}
    if t.group and not f.group then return false end
    if f.aoe and not t.aoe then return false end
    if f.hyper and not (t.hyper or t.fast) then return false end
    if f.melee and not ns.Traits.Fight(spot).melee then return false end
    if f.easy and ns.Traits.Annoying(spot) then return false end
    if f.cave and not E.IsCave(spot) then return false end
    if f.video and not (t.video or t.tip) then return false end
    if f.cloth and not t.cloth then return false end
    if f.skin and not t.skin then return false end
    return true
end

local byId
function E.Find(id)
    if not id then return nil end
    id = ns.MERGED[id] or id
    if not byId then
        byId = {}
        for _, s in ipairs(ns.SPOTS) do byId[s.id] = s end
    end
    if byId[id] then return byId[id] end
    for _, s in ipairs(ns.db.custom) do if s.id == id then return s end end
end

-- Does the typed text fit the name, zone or mobs of a spot?
local hay = {}
local function Found(spot, words)
    if not hay[spot] then
        hay[spot] = ns.W.SearchPrep(spot.name .. " " .. ns.ZoneName(spot.map) .. " " .. table.concat(spot.mobs or {}, " "))
    end
    return ns.W.SearchMatch(words, hay[spot]) ~= nil
end

-- { { spot, score, pct (of the best), dist (yards or nil) }, ... }
-- find: typed text. Then every spot that fits it, whatever the filters say and
-- for all levels. The points still compare with the best spot of the list.
function E.Rank(level, side, find)
    level = level or ns.Level()
    side = side or ns.Side()
    -- planning for the other side: this character's quests say nothing there
    local list, f, opt = {}, ns.db.filters, { pace = E.Pace(), plain = side ~= ns.Side() }
    local words = find and ns.W.SearchWords(find) or {}
    find = #words > 0
    local best = 0
    local function Take(spots)
        for _, s in ipairs(spots) do
            local ok, hit = E.Allowed(s, side, f), false
            if find then hit = not ns.db.ignored[s.id] and (not side or s.side == "B" or s.side == side) and Found(s, words) end
            if ok or hit then
                local sc, parts = E.Score(s, level, opt)
                if ok and sc > best then best = sc end
                -- favorites for other levels are listed too, at the end
                if find and hit or not find and (sc > 0 or f.fav) then list[#list + 1] = { spot = s, score = sc, parts = parts } end
            end
        end
    end
    Take(ns.SPOTS)
    Take(ns.db.custom)
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.score == 0 and a.spot.avg ~= b.spot.avg then return a.spot.avg < b.spot.avg end
        return a.spot.id < b.spot.id
    end)
    local top = best > 0 and best or list[1] and list[1].score > 0 and list[1].score or 1
    -- small rich camps feed fewer kills: the gold list goes further down
    local floor = (f.fav or find) and 0 or ns.db.sort == "Gold" and 0.3 or 0.45
    local out = {}
    for _, e in ipairs(list) do
        e.pct = math.min(1, e.score / top)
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
