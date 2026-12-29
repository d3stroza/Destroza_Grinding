-- Destroza Grinding - Session: measured XP per hour, overall and per spot
-- Counts mob kills only (quest XP would falsify it). Time runs from kill to
-- kill; a gap of more than 3 minutes (trip to town, break) is left out.
local _, ns = ...

local S = {}
ns.Session = S

local GAP = 180                 -- seconds without a kill = a break
local MIN_TIME = 300            -- a spot's value is shown after 5 minutes
local NEAR = 250                -- yards around a spot that count as "at the spot"

local cur = { xp = 0, time = 0, kills = 0, loot = {} }
local lastKill, lastSpot
local lootTo = {}               -- the sums that get the loot of the last kill
local recent, RECENT = {}, 10   -- XP of the last kills, for "kills to level"

-- Patterns from the client's own strings, so it works in every language
-- (same way as XP per Pull in Destroza QoL).
local patterns
local function Patterns()
    if patterns then return patterns end
    patterns = {}
    for key, fmt in pairs(_G) do
        if type(key) == "string" and type(fmt) == "string"
            and key:find("^COMBATLOG_XPGAIN_FIRSTPERSON") and not key:find("UNNAMED") then
            local pat = fmt:gsub("%%%d%$", "%%")
                :gsub("%%s", "\1"):gsub("%%d", "\2")
                :gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
                :gsub("\1", "(.-)"):gsub("\2", "(%%d+)")
            patterns[#patterns + 1] = "^" .. pat
        end
    end
    table.sort(patterns, function(a, b) return #a > #b end)
    return patterns
end

local function KillXP(msg)
    for _, pat in ipairs(Patterns()) do
        local name, xp = msg:match(pat)
        xp = tonumber(xp)
        if name and xp and xp > 0 then return xp end
    end
end

-- The spot you are standing at: the active one first, else the closest
local function SpotHere()
    local active = ns.ActiveSpot()
    if active then
        local d = ns.Distance(active)
        if d and d <= NEAR then return active end
    end
    local map = C_Map.GetBestMapForUnit("player")
    local best, bestD
    for _, list in ipairs({ ns.db.custom, ns.SPOTS }) do
        for _, s in ipairs(list) do
            if s.map == map then
                local d = ns.Distance(s)
                if d and d <= NEAR and (not bestD or d < bestD) then best, bestD = s, d end
            end
        end
    end
    return best
end

function S.OnKill(xp, now)
    now = now or GetTime()
    recent[#recent + 1] = xp
    if #recent > RECENT then table.remove(recent, 1) end
    local spot = SpotHere()
    local dt = lastKill and now - lastKill
    lootTo = {}
    -- the first kill after a break only starts the clock
    if dt and dt <= GAP then
        cur.xp, cur.time, cur.kills = cur.xp + xp, cur.time + dt, cur.kills + 1
        lootTo[1] = cur.loot
        if spot and lastSpot == spot.id then
            -- stored without the rested bonus, so spots stay comparable
            local rested = GetXPExhaustion and (GetXPExhaustion() or 0) > 0
            local st = ns.cdb.stats[spot.id] or { xp = 0, time = 0, kills = 0 }
            ns.cdb.stats[spot.id] = st
            st.xp, st.time, st.kills = st.xp + (rested and xp / 2 or xp), st.time + dt, st.kills + 1
            st.level = ns.Level()
            -- loot has its own clock: older values were measured without it
            st.loot = st.loot or { time = 0 }
            st.loot.time = st.loot.time + dt
            lootTo[2] = st.loot
        end
    end
    lastKill, lastSpot = now, spot and spot.id
end

function S.Reset()
    cur.xp, cur.time, cur.kills = 0, 0, 0
    cur.loot, lootTo = {}, {}
    lastKill, lastSpot = nil, nil
    wipe(recent)
    ns.Refresh()
end

-- The restart buttons (tracker and options)
function S.Restart()
    S.Reset()
    ns.Print("Measuring starts again. The values saved for each spot stay.")
end

-- XP an hour of this session, kills an hour (nil in the first minute)
function S.Rate()
    if cur.time < 60 then return nil end
    return cur.xp / cur.time * 3600, cur.kills / cur.time * 3600
end

-- Gold an hour of this session in copper (nil in the first minute)
function S.GoldRate()
    if cur.time < 60 then return nil end
    return ns.Gold.Value(cur.loot) / cur.time * 3600
end

-- Average XP of your last kills (rested bonus included), nil before the first
function S.XPPerKill()
    if #recent == 0 then return nil end
    local sum = 0
    for _, xp in ipairs(recent) do sum = sum + xp end
    return sum / #recent
end

function S.XPLeft()
    return math.max(0, (UnitXPMax("player") or 0) - (UnitXP("player") or 0))
end

-- Kills to the next level at the XP of your last kills
function S.KillsToLevel()
    local per = S.XPPerKill()
    return per and math.ceil(S.XPLeft() / per) or nil
end

-- Seconds to the next level at the current rate
function S.ToLevel()
    local rate = S.Rate()
    if not rate or rate <= 0 then return nil end
    return S.XPLeft() / rate * 3600
end

-- Measured XP an hour at a spot without rested bonus, kills an hour, level
function S.SpotRate(spot)
    local st = ns.cdb.stats[spot.id]
    if not st or st.time < MIN_TIME then return nil end
    return st.xp / st.time * 3600, st.kills / st.time * 3600, st.level
end

-- Measured gold an hour at a spot in copper
function S.SpotGold(spot)
    local st = ns.cdb.stats[spot.id]
    local loot = st and st.loot
    if not loot or loot.time < MIN_TIME then return nil end
    return ns.Gold.Value(loot) / loot.time * 3600
end

function S.FormatXP(n)
    if n >= 10000 then return ("%.1fK"):format(n / 1000) end
    return tostring(math.floor(n + 0.5))
end

function S.FormatTime(s)
    if s >= 3600 then return ("%dh %02dm"):format(math.floor(s / 3600), math.floor(s / 60) % 60) end
    return ("%dm"):format(math.max(1, math.floor(s / 60 + 0.5)))
end

-- Loot counts while you are grinding: up to 3 minutes after a kill
local function LootTargets()
    if not lastKill or GetTime() - lastKill > GAP then return {} end
    return lootTo
end

function S.Init()
    ns.Gold.Init(LootTargets)
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
    ev:SetScript("OnEvent", function(_, _, msg)
        -- the client may hide chat text in some fights: then this kill is skipped
        local ok, xp = pcall(KillXP, msg)
        if ok and xp then S.OnKill(xp) end
    end)
end
