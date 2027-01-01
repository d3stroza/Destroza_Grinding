-- Destroza Grinding - Engine: which spots suit a level, best first
--
-- Score of a spot = XP a mob of that level is worth to you
--                 x kills an hour: your pace (measured), faster or slower by
--                   how the mobs fight, but no more than the camp has. More
--                   than 250 an hour is no gain, nobody kills that fast.
--                   Where you measured yourself, your XP an hour counts instead
--                 x bonus for caves
--                 x effort: less if many mobs are 2 or more levels above you
-- Camps with mobs 3 or more levels above you are left out (filter "+ 3 levels").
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

-- Ore veins: how many places for them, and which ore; nil if there are hardly any
function E.Ore(spot)
    local o = ns.ORES and ns.ORES[spot.id]
    if o then return o[1], o[2] end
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

-- Mobs above your level, the same rule for everybody, for 0, 1, 2, ... levels.
-- CLEAR: what is left of your kills an hour - more health and armor, more
-- misses, parries and glancing blows, and more breaks (measured at the same
-- spot: 26% more kills one level and a bit later). Lower mobs die faster: FASTER for every
-- level below you, up to LOWEST levels (measured: 6 to 19% a level).
-- EASE: what a mob is worth for the points because of the effort: they hit
-- harder, you sit down more often. The XP an hour can still be good there, so
-- this changes only the points. 3 levels above is never a good idea.
local CLEAR = { [0] = 1, 0.91, 0.78, 0.63, 0.49, 0.38 }
local EASE = { [0] = 1, 0.97, 0.85, 0.55, 0.3, 0.15 }
local FASTER, LOWEST = 0.08, 3
local HIGH = 3                          -- levels above you that are too many
local FEW = 0.05                        -- part of the mobs that may be that high: single ones you can walk around
local function At(t, d)
    d = math.max(0, math.min(4.99, d))
    local n = math.floor(d)
    return t[n] + (t[n + 1] - t[n]) * (d - n)
end

local function Speed(d)
    return d < 0 and 1 + FASTER * math.min(LOWEST, -d) or At(CLEAR, d)
end

-- XP of a mob for somebody of this level
local function MobXP(level, mob)
    local d, grey = mob - level, GreyDiff(level)
    if d <= -grey then return 0 end
    return (level * 5 + 45) * (d >= 0 and 1 + 0.05 * d or 1 + d / (grey + 4))
end

-- Which levels stand at a spot: { level, part of the mobs, ... }
local levelsOf = setmetatable({}, { __mode = "k" })
local function Levels(spot)
    if levelsOf[spot] then return levelsOf[spot] end
    local count, sum, mix = {}, 0, ns.CAMP_MIX[spot.id]
    local function Add(lo, hi, w)
        for l = lo, hi do count[l] = (count[l] or 0) + w / (hi - lo + 1) end
        sum = sum + w
    end
    for i, id in ipairs(spot.ids or {}) do
        local m, w = ns.MOB_INFO[id], mix and mix[i] or 1
        if m and w > 0 then Add(m[1], m[2], w) end
    end
    if sum == 0 then Add(spot.lo, spot.hi, 1) end
    local out = {}
    for l, w in pairs(count) do out[#out + 1] = l; out[#out + 1] = w / sum end
    levelsOf[spot] = out
    return out
end

-- A spot for somebody of this level: XP per kill (0 if it makes no sense),
-- what is left of the kills an hour, effort (1 = none), part of the mobs that
-- is 3 or more levels above you, part that is 2
local function Look(spot, level)
    local l, xp, time, ease, high, above = Levels(spot), 0, 0, 0, 0, 0
    for i = 1, #l, 2 do
        local d, part = l[i] - level, l[i + 1]
        xp = xp + part * MobXP(level, l[i])
        time = time + part / Speed(d)           -- every mob is killed once
        ease = ease + part * At(EASE, d)
        if d >= HIGH then high = high + part elseif d >= HIGH - 1 then above = above + part end
    end
    return high > 0.5 and 0 or xp, 1 / time, ease, high, above
end
E.Look = Look

-------------------------------------------------------------------------------
-- Kills an hour: your pace, as long as the camp has enough mobs
-------------------------------------------------------------------------------
local MOST = 250                        -- kills an hour of mobs of your level, faster is not possible
local USUAL, USUAL_AOE = 150, 180       -- your pace as long as you have not measured any
local ENOUGH = 1800                     -- seconds of a usual pace mixed into yours
local AOE_CLASS = { MAGE = true, PALADIN = true, WARLOCK = true }

-- How many mobs stand at a spot and the kills an hour its respawn gives: from
-- the lists, or what you found per layer if that is less
local FOUND = 3                         -- layers it takes to believe that
function E.Camp(spot)
    local n, kph = spot.n or 0, spot.kph or 0
    local per, layers = ns.Session.PerLayer(spot)
    if per and layers >= FOUND and n > 0 and per < n then return math.floor(per + 0.5), kph * per / n end
    return n, kph
end

-- What the camp has in an hour
local function Supply(spot)
    local _, n = E.Camp(spot)
    if n <= 0 then n = 150 end
    local t = spot.tags or {}
    if t.hyper or t.fast then n = n * 1.5 elseif t.slowed then n = n * 0.7 end
    return math.min(MOST * (1 + FASTER * LOWEST), n)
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
    local out = { E.Layers() }
    for _, b in ipairs(E.BONUS) do out[#out + 1] = E.Counts(b[2]) and 1 or 0 end
    return table.concat(out, ",")
end

-- The buttons: text, key, tip, true = bonus / false = penalty
E.BONUS = {
    { "Melee +25%", "melee", "Nobody attacks from range: 25% more kills an hour. With a few ranged attackers it fades out.", true },
    { "Calls +25%", "calls", "Mobs that call others for help: up to 25% more kills an hour.", true },
    { "Cave +25%", "cave", "Caves, mines and dens: 25% more.", true },
    { "Dense +15%", "dense", "Many mobs in a small place: up to 15% more kills an hour, because the way to the next one is short.", true },
    { "Squishy +25%", "squishy", "Mobs with little health and armor: up to 25% more kills an hour.", true },
    { "Ranged -50%", "ranged", "Ranged attackers: fewer kills an hour, half their part of the camp. 50% ranged mobs mean 25% less, only ranged ones 50%.", false },
    { "Heals -25%", "heals", "Mobs that heal: up to 25% fewer kills an hour.", false },
    { "Scattered -15%", "wide", "Mobs far apart: up to 15% fewer kills an hour, because of the way to the next one.", false },
    { "Tanky -25%", "tough", "Mobs with much health and armor: up to 25% fewer kills an hour.", false },
}

-- The way to the next mob: seconds of a usual kill, yards between the mobs of
-- a usual camp, yards you run in a second, and the most it can change
local CYCLE, USUAL_WAY, RUN, WAY_MOST = 15, 27, 7, 0.15
local function Way(spot)
    local d = ns.WAYS and ns.WAYS[spot.id]
    if not d then return 1 end
    local f = CYCLE / (CYCLE + (d - USUAL_WAY) / RUN)
    f = math.max(1 - WAY_MOST, math.min(1 + WAY_MOST, f))
    return E.Counts(f > 1 and "dense" or "wide") and f or 1, d
end

-- How the mobs fight: full melee and calls for help are faster, casters and
-- heals slower, squishy mobs faster than tanky ones (Traits.lua)
local function Fight(spot)
    local t = ns.Traits.Fight(spot)
    local f = { melee = t.melee, ranged = t.ranged,
        rangedF = (E.Counts("melee") and t.meleeF or 1) * (E.Counts("ranged") and t.shootF or 1),
        healF = E.Counts("heals") and t.healF or 1,
        callF = E.Counts("calls") and t.callF or 1,
        toughF = E.Counts(t.toughF > 1 and "squishy" or "tough") and t.toughF or 1 }
    f.wayF, f.way = Way(spot)
    f.factor = f.rangedF * f.healF * f.callF * f.toughF * f.wayF
    return f
end

-- Kills an hour at this speed. Each layer change is a full camp at once, and
-- you change as soon as it is empty. When the changes are used up, the rest of
-- the hour lives on the respawn.
-- clear: slower against higher mobs and faster against lower ones, so the most
-- you can kill changes with it too
local function Has(spot, speed)
    local supply = Supply(spot)
    if supply < MOST then supply = supply * 0.95 end    -- some are always missed: on the way, or taken by others
    local gain, n = 0, E.Camp(spot)
    local fresh = math.min(speed, E.Layers() * n * 0.95)
    if supply < speed and fresh > 0 then
        gain = fresh * (1 - supply / speed)
        supply = supply + gain
    end
    return supply, gain
end
local function Kills(spot, speed, clear)
    speed = math.min(MOST, speed) * clear
    local supply, gain = Has(spot, speed)
    return math.min(speed, supply), supply, gain
end
-- The most kills an hour a spot allows, with your layer changes
function E.Most(spot) return (Has(spot, math.huge)) end

-- You changed the layer more often than a whole hour allows: for the rest of
-- it only the respawn is left. Returns what stays of your pace.
local LIMIT = 10                        -- changes an hour and zone the game allows
local function Lasting(spot, st, kills)
    local rate = ns.Session.ChangeRate(st)
    local most = E.Layers() > 0 and E.Layers() or LIMIT
    if not rate or rate <= most or kills <= 0 then return 1 end
    local part = most / rate
    return part + (1 - part) * math.min(1, Supply(spot) * 0.95 / kills)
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
            local t, factor = sum[spot.tags.aoe == true], Fight(spot).factor
            for _, m in ipairs(ns.Session.Parts(st)) do
                -- what you did many levels ago says less about you today. So do
                -- camps full of casters.
                local w = math.min(1, factor) * m.time * share * math.exp(-math.abs(level - m.level) / 5)
                -- as if the camp were an average one: no gain or loss by how its mobs fight
                local xp, clear = Look(spot, m.level)
                t[1], t[2] = t[1] + w * math.min(MOST, m.kills / m.time * 3600 / factor / clear), t[2] + w
                t[3] = t[3] + w * m.kills / m.time * 3600       -- as measured
                if xp > 0 and not spot.custom then
                    xpSum, xpTime = xpSum + w * math.max(0.8, math.min(1.25, m.xp / m.kills / xp)), xpTime + w
                end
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
    local xp, clear, ease, high, above = Look(spot, level)
    if xp <= 0 or high > FEW and not ns.db.filters.high and not spot.custom then return 0 end
    local pace = opt and opt.pace or E.Pace()
    local fight, speed = Fight(spot), t.aoe and pace.fast or pace.slow
    local kills, supply, layered = Kills(spot, speed * fight.factor, clear)
    local perHour = xp * pace.xp * kills

    -- a cave: short ways between many mobs, corners to pull casters around
    local cave = E.Counts("cave") and E.IsCave(spot) and CAVE_BONUS or 1
    local bonus = (spot.custom and 1.25 or 1) * cave
    -- a cave does not help a camp you have outgrown
    if bonus > 1 and spot.avg < level - 5 then bonus, cave = 1, 1 end

    -- your own value beats all of that, more and more up to an hour
    local own
    local st, share = ns.Session.Measured(spot.id)
    if st then
        -- each level you measured at, converted to this one; the closer, the
        -- more it counts
        local sum, time = 0, 0
        for _, m in ipairs(ns.Session.Parts(st)) do
            local was, then_ = Look(spot, m.level)
            if was > 0 then
                local w = m.time * math.exp(-math.abs(level - m.level))
                sum, time = sum + w * m.xp / m.time * 3600 * xp / was * clear / then_, time + w
            end
        end
        if time > 0 then
            own = { share = share, time = st.time, kills = st.kills / st.time * 3600 }
            own.lasting = Lasting(spot, st, own.kills)
            own.xph = sum / time * own.lasting
            bonus = 1 + (bonus - 1) * (1 - share)
            cave = 1 + (cave - 1) * (1 - share)
            perHour = share * own.xph + (1 - share) * perHour
        end
    end
    local quests, open = 0, 0
    if not (opt and opt.plain) then quests, open = ns.Quests.Count(spot, level) end
    return perHour * bonus * ease,
        { xp = xp * pace.xp, ease = ease, high = high, above = above, kills = kills, bonus = bonus, cave = cave, fight = fight, quests = quests, questsOpen = open, pace = speed, clear = clear, supply = supply, full = supply >= MOST, layered = layered,
          xph = perHour, own = own, aoe = t.aoe and pace.aoe, paced = pace.measured }
end

-- The first level a spot is good at: nobody there is 3 levels above you
function E.StartLevel(spot)
    for level = math.max(ns.MIN_LEVEL, spot.lo - 2), spot.hi do
        local xp, _, ease, high = Look(spot, level)
        if xp > 0 and high <= FEW and ease >= 0.9 then return math.min(ns.MaxLevel() - 1, level) end
    end
    return math.max(ns.MIN_LEVEL, math.min(ns.MaxLevel() - 1, spot.hi))
end

-- How much effort a spot is at this level: key, text, colour
function E.Fit(spot, level)
    local xp, _, ease, high, above = Look(spot, level)
    if high > FEW or xp <= 0 and spot.avg > level then return "hard", "Hard: mobs 3+ levels above you", "ff7040" end
    if spot.avg - level < -4 then return "low", "Easy, but low XP soon", "aaaaaa" end
    if ease < 0.9 then return "breaks", "Some breaks: mobs 2 levels above you", "ffc040" end
    return "good", "Relaxed", "60d080"
end

function E.Allowed(spot, side, f)
    if ns.db.ignored[spot.id] then return false end
    if f.fav and not ns.db.favs[spot.id] then return false end
    if side and spot.side ~= "B" and spot.side ~= side then return false end
    local t = spot.tags or {}
    if t.group and not f.group then return false end
    -- Skinning, Mining and Cave together: one of them is enough
    if (f.skin or f.mine or f.cave) and not (f.skin and t.skin or f.mine and E.Ore(spot) or f.cave and E.IsCave(spot)) then return false end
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
