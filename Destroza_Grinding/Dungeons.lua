-- Destroza Grinding - Dungeons: is a run worth it for its quests? Someone who
-- gets boosted has no XP from the mobs, so only the quests count: those of the
-- dungeon, the ones needed before, and the follow-ups outside.
local _, ns = ...

local D = {}
ns.Dungeons = D

local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
-- XP from a level to the next in Classic, for levels you only plan for
local NEXT = { 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400, 21300, 23200,
    25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700,
    95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500, 153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800 }

local function Bit(mask, b) return math.floor(mask / b) % 2 == 1 end

-------------------------------------------------------------------------------
-- For whom: your character, or another level or side (then nothing is done yet)
-------------------------------------------------------------------------------
function D.Who()
    local me = ns.Level()
    local level = D.level or me
    local side = ns.ViewSide() or "H"
    return { level = level, side = side, plan = level ~= me or side ~= ns.Side() }
end

function D.SetLevel(n)
    n = n and math.max(1, math.min(ns.MaxLevel() - 1, n))
    D.level = n ~= ns.Level() and n or nil
end

-- XP from this level to the next, and how much of it you have
function D.Bar(who)
    if not (who.plan or who.fresh) then       -- fresh: the website, nobody's bar
        local max = UnitXPMax("player") or 0
        if max > 0 then return max, UnitXP("player") or 0 end
    end
    return NEXT[who.level] or NEXT[#NEXT], 0
end

-- Where this XP brings you: level and percent of it
function D.Reach(who, xp)
    local max, have = D.Bar(who)
    local level = who.level
    local left = have + xp
    while left >= max and level < ns.MaxLevel() do
        left, level = left - max, level + 1
        max = NEXT[level] or max
    end
    if level >= ns.MaxLevel() then return level, 0 end
    return level, left / max * 100
end

-------------------------------------------------------------------------------
-- One quest
-------------------------------------------------------------------------------
local function Done(id, who) return not who.plan and C_QuestLog.IsQuestFlaggedCompleted(id) and true or false end
local function InLog(id, who) return not who.plan and C_QuestLog.IsOnQuest(id) and true or false end

-- Can this character ever do it? For a planned one the class is open.
local function ForYou(q, who)
    if q.s ~= "B" and q.s ~= who.side then return false end
    if who.plan then return true end
    if q.c then
        local _, class = UnitClass("player")
        if not (CLASS_BIT[class] and Bit(q.c, CLASS_BIT[class])) then return false end
    end
    if q.rc and UnitRace then
        local _, _, race = UnitRace("player")
        if race and race <= 8 and not Bit(q.rc, 2 ^ (race - 1)) then return false end
    end
    return true
end

-- The quest to do first. Of several that open it, one you can do.
local function Missing(q, who)
    for _, id in ipairs(q.all or {}) do
        if id > 0 and not Done(id, who) then return id end
    end
    if q.any then
        local pick
        for _, id in ipairs(q.any) do
            if Done(id, who) then return nil end
            local p = ns.DQUESTS[id]
            if p and ForYou(p, who) and (not pick or InLog(id, who)) then pick = id end
        end
        return pick or (q.any[1] > 0 and q.any[1] or nil)
    end
end

-- "ready", "log", "open", "later" (and the quest that comes first), "low" (your
-- level), "done"; nil = not for you
function D.State(id, who)
    local q = ns.DQUESTS[id]
    if not q or not ForYou(q, who) then return nil end
    if InLog(id, who) then return C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) and "ready" or "log" end
    if Done(id, who) then return "done" end
    for _, other in ipairs(q.ex or {}) do if Done(other, who) or InLog(other, who) then return nil end end
    if q.nx and (Done(q.nx, who) or InLog(q.nx, who)) then return nil end
    if q.un and Done(q.un, who) or q.off and InLog(q.off, who) then return nil end
    if q.r > who.level then return "low" end
    if q.pa and not InLog(q.pa, who) then
        if Done(q.pa, who) then return nil end
        return "later", q.pa
    end
    if q.sw and not (InLog(q.sw, who) or Done(q.sw, who)) then return "later", q.sw end
    local first = Missing(q, who)
    if first then return "later", first end
    return "open"
end

-- XP for turning it in at this level: from 6 levels above the quest on it gets
-- less. In your log the game itself knows it.
function D.XP(id, who)
    local q = ns.DQUESTS[id]
    if InLog(id, who) and GetQuestLogRewardXP then
        local ok, xp = pcall(GetQuestLogRewardXP, id)
        if ok and type(xp) == "number" and xp > 0 then return xp, false end
    end
    if not q.xp then return 0, true end
    local over = who.level - q.l - 5
    local part = over <= 0 and 1 or over >= 5 and 0.1 or 1 - 0.2 * over
    return math.floor(q.xp * part / 5 + 0.5) * 5, q.est or false
end

-- true, false, nil = not known. In your log the game itself knows it.
function D.Shareable(id, who)
    if InLog(id, who) and C_QuestLog.IsPushableQuest then
        local ok, can = pcall(C_QuestLog.IsPushableQuest, id)
        if ok and can ~= nil then return can and true or false end
    end
    local sh = ns.DQUESTS[id].sh
    if sh then return sh == 1 end
end

-------------------------------------------------------------------------------
-- Quests you crossed out: not worth the way. Kept for this character; those
-- for a planned one apart. who.skip: the website brings its own. true = crossed
-- out, false = not, whatever is suggested (DungeonSkips.lua)
-------------------------------------------------------------------------------
function D.Skips(who)
    if who.skip then return who.skip end
    local db = who.plan and ns.db or ns.cdb
    db.skipQuests = db.skipQuests or {}
    return db.skipQuests
end

-- Is it crossed out? Second: only because it is suggested. Not for what you have
-- in the log already.
function D.Skipped(id, who)
    local v = D.Skips(who)[id]
    if v ~= nil then return v end
    if ns.DUNGEON_SKIPS[id] and not InLog(id, who) then return true, true end
    return false
end

-- Crosses a line out or takes it back. A line that fell out because of others
-- comes back with them.
function D.ToggleSkip(e, who)
    local skip = D.Skips(who)
    local function Set(id, v)
        local suggested = ns.DUNGEON_SKIPS[id] or false
        skip[id] = v
        if v == suggested then skip[id] = nil end
    end
    if not e.skip then return Set(e.id, true) end
    Set(e.id, false)
    for _, id in ipairs(e.why or {}) do Set(id, false) end
end

-------------------------------------------------------------------------------
-- One dungeon
-------------------------------------------------------------------------------
local function Has(t, v) for _, x in ipairs(t or {}) do if x == v then return true end end return false end

-- Quests that are still missing before this one, the first one first
local function Chain(id, who, out, seen)
    local q = ns.DQUESTS[id]
    local function One(p)
        if p <= 0 or seen[p] or Done(p, who) or not ns.DQUESTS[p] then return end
        seen[p] = true
        Chain(p, who, out, seen)
        out[#out + 1] = p
    end
    for _, p in ipairs(q.all or {}) do One(p) end
    if q.any then local p = Missing({ any = q.any }, who) if p then One(p) end end
    if q.pa then One(q.pa) end
    if q.sw then One(q.sw) end
    return out
end

-- The quests of a dungeon as lines: { id, q, kind, state, xp, est, parent }.
-- kind: run = in the dungeon, pre = needed before, lead = sends you there,
-- next = follow-up outside, near = no run needed.
-- And the sums: now = what one run gives with the quests you can have right
-- away, pre = the quests before, more = the dungeon quests they open, after =
-- follow-ups, total = all of it, near = extra
function D.Quests(d, who)
    if ns.LoadDungeons then ns.LoadDungeons() end
    local list, sum = {}, { now = 0, pre = 0, more = 0, after = 0, near = 0, nNow = 0, nPre = 0, nMore = 0, nAfter = 0, nNear = 0, nLow = 0, nSkip = 0, nDone = 0, from = 0, est = false }
    local shown, twin, runs = {}, {}, {}
    local function Entry(id, kind, parent)
        local state, first = D.State(id, who)
        local xp, est = D.XP(id, who)
        shown[id] = true
        return { id = id, q = ns.DQUESTS[id], kind = kind, state = state or "later", first = first, xp = xp, est = est, parent = parent }
    end
    local function Count(key, n, e)
        sum[key], sum[n] = sum[key] + e.xp, sum[n] + 1
        if e.est then sum.est = true end
    end
    local function Uncounted(q) return who.plan and (q.c or q.rc) end
    for _, id in ipairs(d.run) do
        local state = D.State(id, who)
        local q = ns.DQUESTS[id]
        -- the same quest under several numbers: one is enough
        local key = q.n .. q.l .. (q.t or "") .. (q.c or "")
        if state == "done" then sum.nDone = sum.nDone + 1
        elseif state and not twin[key] then
            twin[key] = true
            runs[#runs + 1] = Entry(id, "run")
        end
    end
    local skips = setmetatable({}, { __index = function(_, id) return (D.Skipped(id, who)) end })
    local inRun = {}
    for _, id in ipairs(d.run) do inRun[id] = true end
    local ORDER = { ready = 1, log = 2, open = 2, later = 3, low = 4 }
    for _, e in ipairs(runs) do
        -- same: waits for another quest of this run and starts inside, so it
        -- comes with it. again: the one before is turned in outside, a second run
        local pre = Chain(e.id, who, {}, {})
        e.pre, e.same = {}, e.state == "later" and e.q.d == d.id
        for _, p in ipairs(pre) do
            if not inRun[p] then e.pre[#e.pre + 1] = p e.same = false end
        end
        for _, p in ipairs(pre) do if inRun[p] and not e.same then e.again = true end end
        -- a quest of its chain your level is too low for
        for _, p in ipairs(pre) do if ns.DQUESTS[p].r > who.level and not InLog(p, who) then e.low = true end end
        e.also = e.q.run and #e.q.run > 1
        -- crossed out itself, or one it needs: then it can not be had
        e.why = {}
        if skips[e.id] then e.why[1] = e.id end
        for _, p in ipairs(pre) do if skips[p] then e.why[#e.why + 1] = p end end
        e.skip = #e.why > 0
    end
    table.sort(runs, function(a, b)
        if a.skip ~= b.skip then return b.skip end
        local x, y = ORDER[a.same and "open" or a.state], ORDER[b.same and "open" or b.state]
        if x ~= y then return x < y end
        if a.xp ~= b.xp then return a.xp > b.xp end
        return a.id < b.id
    end)
    for _, e in ipairs(runs) do
        list[#list + 1] = e
        local off = Uncounted(e.q) or e.also and e.state ~= "ready"
        e.off = off
        -- the level from which on all of them can be had
        if not e.skip then
            sum.from = math.max(sum.from, e.q.r)
            for _, p in ipairs(e.pre) do sum.from = math.max(sum.from, ns.DQUESTS[p].r) end
        end
        if e.skip then sum.nSkip = sum.nSkip + 1
        elseif e.state == "low" or e.low then sum.nLow = sum.nLow + 1
        elseif off then
        elseif e.state ~= "later" or e.same then Count("now", "nNow", e)
        else Count("more", "nMore", e) end
        for _, l in ipairs(e.q.lead or {}) do
            local state = D.State(l, who)
            if not shown[l] and e.state ~= "log" and e.state ~= "ready" and (state == "open" or state == "log" or state == "ready") then
                local le = Entry(l, "lead", e)
                list[#list + 1] = le
                le.skip, le.why = e.skip or skips[l] or false, e.skip and e.why or nil
                if not (le.skip or off or e.low or e.state == "low" or Uncounted(le.q)) then Count("pre", "nPre", le) end
            end
        end
        for _, p in ipairs(e.pre) do
            if not shown[p] then
                local pe = Entry(p, "pre", e)
                list[#list + 1] = pe
                pe.skip, pe.why = e.skip, e.why
                if not (pe.skip or off or e.low or e.state == "low") then Count("pre", "nPre", pe) end
            end
        end
        local function Follow(id, depth, out)
            for _, n in ipairs(ns.DQUESTS[id].next or {}) do
                local state = D.State(n, who)
                if not shown[n] and state and state ~= "done" and depth <= 3 then
                    local ne = Entry(n, "next", e)
                    list[#list + 1] = ne
                    local own = skips[n] and { n } or nil
                    ne.why = out or own
                    ne.skip = ne.why ~= nil
                    if not (ne.skip or off or e.low or e.state == "low" or state == "low" or Uncounted(ne.q)) then Count("after", "nAfter", ne) end
                    Follow(n, depth + 1, ne.why)
                end
            end
        end
        Follow(e.id, 1, e.skip and e.why or nil)
    end
    -- what is left: around the dungeon, done without a run
    local near = {}
    for _, id in ipairs(d.near) do
        local state = D.State(id, who)
        if state and state ~= "done" and state ~= "low" and not shown[id] then
            near[#near + 1] = Entry(id, "near")
        end
    end
    table.sort(near, function(a, b) if a.xp ~= b.xp then return a.xp > b.xp end return a.id < b.id end)
    for _, e in ipairs(near) do
        list[#list + 1] = e
        e.skip = skips[e.id] or false
        if not (e.skip or Uncounted(e.q)) then Count("near", "nNear", e) end
    end
    for _, e in ipairs(list) do
        if e.skip then
            e.hint = true                   -- crossed out only by suggestion
            for _, id in ipairs(e.why or { e.id }) do e.hint = e.hint and select(2, D.Skipped(id, who)) or false end
        end
    end
    -- all = none is missing for your level, some = a few are, none = nothing for you now
    sum.ready = sum.nNow + sum.nMore == 0 and "none" or sum.nLow > 0 and "some" or "all"
    sum.total = sum.now + sum.pre + sum.more + sum.after
    sum.max = D.Bar(who)
    return list, sum
end

-- All dungeons with quests, by level: { d, sum, fits }
function D.List(who)
    if ns.LoadDungeons then ns.LoadDungeons() end
    local out = {}
    for _, d in ipairs(ns.DUNGEONS) do
        local list, sum = D.Quests(d, who)
        out[#out + 1] = { d = d, sum = sum, list = list }
    end
    table.sort(out, function(a, b)
        if a.d.lo ~= b.d.lo then return a.d.lo < b.d.lo end
        return a.d.id < b.d.id
    end)
    return out
end

function D.Num(n)
    local s = tostring(math.floor(n + 0.5))
    while true do local k s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") if k == 0 then return s end end
end
