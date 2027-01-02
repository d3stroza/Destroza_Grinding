-- Destroza Grinding - Session: measured XP per hour, overall and per spot
-- Counts mob kills only (quest XP would falsify it). Time runs from the start
-- of the first fight, then from kill to kill; a gap of more than 3 minutes
-- (trip to town, break) is left out, the next fight starts the clock again.
-- "Real time" instead divides by everything since that first fight. Both are
-- counted all the time, so the option can be switched at any moment.
-- With an active spot only what you kill there: on the way nothing starts.
-- Only while the tracker is on screen: hidden, no event is listened to.
local _, ns = ...

local S = {}
ns.Session = S

local GAP = 180                 -- seconds without a kill = a break
local SHOW = 180                -- the values per hour are shown after 3 minutes: one pull says nothing
local MIN_TIME = 300            -- a spot's value is shown after 5 minutes ...
local ENOUGH = 1800             -- ... counts for points and pace after 30 ...
local FULL = 3600               -- ... and counts in full after an hour
local BLOCK, BLOCKS = 150, 24   -- a spot's pace in pieces of 2.5 minutes, the last hour of it
local EARLY = 600               -- a pace that hardly changes counts after 10 minutes ...
local EARLY_FULL = 1800         -- ... and in full after 30
local STEADY = 0.08             -- that is: the average is known this well (standard error)
local LAYERS = 20               -- so many layers are kept for the mobs per layer
local NEAR = 250                -- yards around a spot that count as "at the spot"

local cur = { xp = 0, base = 0, time = 0, kills = 0, loot = {} }
local all = { xp = 0, base = 0, kills = 0, loot = {} }    -- breaks included
S.TIME_MODES = { "Without long breaks", "Real time" }
local lastKill, lastSpot
local started                   -- start of the first fight with a kill since the last restart
local fight                     -- when you last got into combat
local ev, watching              -- watching: the tracker is on screen
local held                      -- the player's pause
local paused                    -- since when the clocks stand still, for one or the other
local visit = { kills = 0 }     -- what you killed at a spot since the last layer change
local lootTo = {}               -- the sums that get the loot of the last kill
local recent, RECENT = {}, 100  -- the last kills, fewer at the start: { XP, XP without the rested bonus }

-- Patterns from the client's own strings, so it works in every language
-- (same way as XP per Pull in Destroza QoL).
local function ToPattern(fmt)
    return "^" .. fmt:gsub("%%%d%$", "%%")
        :gsub("%%s", "\1"):gsub("%%d", "\2")
        :gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        :gsub("\1", "(.-)"):gsub("\2", "(%%d+)")
end

local patterns
local function Patterns()
    if patterns then return patterns end
    patterns = {}
    for key, fmt in pairs(_G) do
        if type(key) == "string" and type(fmt) == "string"
            and key:find("^COMBATLOG_XPGAIN_FIRSTPERSON") and not key:find("UNNAMED") then
            patterns[#patterns + 1] = ToPattern(fmt)
        end
    end
    table.sort(patterns, function(a, b) return #a > #b end)
    return patterns
end

local function KillXP(msg)
    for _, pat in ipairs(Patterns()) do
        local name, xp = msg:match(pat)
        xp = tonumber(xp)
        if name and xp and xp > 0 then return xp, name end
    end
end
S.KillXP = KillXP

local function RestedLeft()
    return GetXPExhaustion and GetXPExhaustion() or 0
end

-- The part of a kill's XP that is the rested bonus. The message names it:
-- "... you gain 200 experience. (+100 exp Rested bonus)"
local restedPattern
local function Bonus(msg, xp)
    local fmt = _G.COMBATLOG_XPGAIN_EXHAUSTION1
    if type(fmt) ~= "string" then return RestedLeft() > 0 and xp / 2 or 0 end
    restedPattern = restedPattern or ToPattern(fmt)
    local _, _, bonus = msg:match(restedPattern)
    bonus = bonus and tonumber((bonus:gsub("%D", ""))) or 0
    return bonus < xp and bonus or 0
end

local function Near(spot)
    local d = ns.Distance(spot)
    -- some areas reach further than that
    return d ~= nil and d <= math.max(spot.reach or NEAR, ns.Area and ns.Area.Shape(spot).far or 0)
end

-- Does this kill belong to your active spot? One of its mobs around there, or
-- any mob inside its area. What you kill on the way does not. Without an
-- active spot everything counts.
local function Belongs(name)
    local spot = ns.ActiveSpot()
    if not spot then return true end
    if not Near(spot) then return false end
    if spot.custom then return true end
    for _, mob in ipairs(spot.mobs or {}) do if mob == name then return true end end
    return ns.InArea(spot)
end

-- The spot you are standing at: the active one first, else the closest
local function SpotHere()
    local active = ns.ActiveSpot()
    if active and Near(active) then return active end
    local map = C_Map.GetBestMapForUnit("player")
    local best, bestD
    for _, list in ipairs({ ns.db.custom, ns.SPOTS }) do
        for _, s in ipairs(list) do
            if s.map == map then
                local d = ns.Distance(s)
                if d and d <= (s.reach or NEAR) and (not bestD or d < bestD) then best, bestD = s, d end
            end
        end
    end
    return best
end

-- base = the XP without the rested bonus
function S.OnKill(xp, base, now)
    base = base or xp
    now = now or GetTime()
    -- the time of a pull counts from its start, not from its first kill: else
    -- the other mobs of an AoE pull would die in no time
    local pull = fight and now >= fight and now - fight <= GAP and fight or nil
    started = started or pull or now
    recent[#recent + 1] = { xp, base }
    if #recent > RECENT then table.remove(recent, 1) end
    local spot = SpotHere()
    local dt = lastKill and now - lastKill
    local first = (not dt or dt > GAP) and pull
    if first then dt = now - pull end
    lootTo = {}
    -- without a known start of the fight the first kill only starts the clock
    if lastKill or first then
        all.xp, all.base, all.kills = all.xp + xp, all.base + base, all.kills + 1
        lootTo[1] = all.loot
    end
    -- the same after a break
    if dt and dt <= GAP then
        cur.xp, cur.base, cur.time, cur.kills = cur.xp + xp, cur.base + base, cur.time + dt, cur.kills + 1
        lootTo[#lootTo + 1] = cur.loot
        if spot and (first or lastSpot == spot.id) then
            -- stored without the rested bonus, so spots stay comparable
            local st = ns.cdb.stats[spot.id] or { xp = 0, time = 0, kills = 0 }
            ns.cdb.stats[spot.id] = st
            st.xp, st.time, st.kills = st.xp + base, st.time + dt, st.kills + 1
            st.level = ns.Level()
            st.lt = (st.lt or 0) + st.level * dt     -- for the average level
            -- and each level for itself: what you do today says more than last week
            st.by = st.by or {}
            local b = st.by[st.level] or { xp = 0, time = 0, kills = 0 }
            st.by[st.level] = b
            b.xp, b.time, b.kills = b.xp + base, b.time + dt, b.kills + 1
            -- and in pieces, to see how steady it is
            st.bt, st.bk = (st.bt or 0) + dt, (st.bk or 0) + 1
            st.changes = st.changes or { n = 0, time = 0 }
            st.changes.time = st.changes.time + dt
            if st.bt >= BLOCK then
                st.blocks = st.blocks or {}
                table.insert(st.blocks, math.floor(st.bk / st.bt * 3600 + 0.5))
                if #st.blocks > BLOCKS then table.remove(st.blocks, 1) end
                st.bt, st.bk = nil, nil
            end
            -- loot has its own clock: older values were measured without it
            st.loot = st.loot or { time = 0 }
            st.loot.time = st.loot.time + dt
            lootTo[#lootTo + 1] = st.loot
        end
    end
    lastKill, lastSpot = now, spot and spot.id
    if visit.id ~= lastSpot then visit.id, visit.kills = lastSpot, 0 end
    visit.kills = visit.kills + 1
end

-- The game moved you to another layer: that many mobs were there for you
function S.LayerChanged(now)
    local id, kills = visit.id, visit.kills
    visit.kills = 0
    local st = id and ns.cdb.stats[id]
    if not st or paused or not lastKill or (now or GetTime()) - lastKill > GAP or kills < 3 then return end
    if st.changes then st.changes.n = st.changes.n + 1 end
    st.layers = st.layers or {}
    table.insert(st.layers, kills)
    if #st.layers > LAYERS then table.remove(st.layers, 1) end
end

-- Layer changes an hour while you were at a spot, nil in the first 5 minutes
function S.ChangeRate(st)
    local c = st.changes
    if c and c.time >= MIN_TIME then return c.n / c.time * 3600 end
end

-- Mobs per layer at a spot on average, and of how many layers
function S.PerLayer(spot)
    local l = ns.cdb.stats[spot.id] and ns.cdb.stats[spot.id].layers
    if not l or #l == 0 then return nil end
    local sum = 0
    for _, n in ipairs(l) do sum = sum + n end
    return sum / #l, #l
end

-- Stops or starts the clocks. The time in between counts nowhere.
local function Clock()
    local stop = not watching or held or false
    if stop == (paused ~= nil) then return end
    if stop then
        paused = GetTime()
    else
        local gap = GetTime() - paused
        started = started and started + gap
        lastKill = lastKill and lastKill + gap
        fight = fight and fight + gap
        paused = nil
    end
end

function S.Paused() return held == true end

-- The pause button: kills, loot and time do not count until the next click
local reminded
function S.Pause()
    held = not held
    reminded = nil
    Clock()
    ns.Refresh()
end

function S.Reset()
    held = nil
    Clock()
    cur.xp, cur.base, cur.time, cur.kills = 0, 0, 0, 0
    all.xp, all.base, all.kills = 0, 0, 0
    cur.loot, all.loot, lootTo = {}, {}, {}
    lastKill, lastSpot, started = nil, nil, nil
    fight = UnitAffectingCombat and UnitAffectingCombat("player") and GetTime() or nil
    visit.id, visit.kills = nil, 0
    wipe(recent)
    ns.Refresh()
end

-- The restart buttons (tracker and options)
function S.Restart()
    S.Reset()
    ns.Print("Measuring starts again. The values saved for each spot stay.")
end

-- Seconds since the first fight after a restart, breaks included
function S.Running()
    return started and (paused or GetTime()) - started
end

-- The sums and the seconds the values per hour are made of, nil in the first 3 minutes
local function Counted()
    if ns.db.timeMode == S.TIME_MODES[2] then
        local time = S.Running()
        if not time or time < SHOW or all.kills == 0 then return nil end
        return all, time
    end
    if cur.time < SHOW then return nil end
    return cur, cur.time
end

-- XP an hour of this session without the rested bonus, kills an hour, XP an
-- hour with the bonus (nil if there was none)
function S.Rate()
    local c, time = Counted()
    if not c then return nil end
    return c.base / time * 3600, c.kills / time * 3600, c.xp > c.base * 1.005 and c.xp / time * 3600 or nil
end

-- Gold an hour of this session in copper (nil in the first 3 minutes)
function S.GoldRate()
    local c, time = Counted()
    if not c then return nil end
    return ns.Gold.Value(c.loot) / time * 3600
end

-- Average XP of your last kills without the rested bonus, nil before the first
function S.XPPerKill()
    if #recent == 0 then return nil end
    local sum = 0
    for _, k in ipairs(recent) do sum = sum + k[2] end
    return sum / #recent
end

function S.XPLeft()
    return math.max(0, (UnitXPMax("player") or 0) - (UnitXP("player") or 0))
end

-- What is left to the next level, as XP without rested bonus: the rested
-- part goes twice as fast, and ends when the rested XP is used up
local function BaseLeft()
    local left = S.XPLeft()
    return left - math.min(left, RestedLeft()) / 2
end

-- Kills to the next level, from your last kills
function S.KillsToLevel()
    if #recent == 0 then return nil end
    local sum = 0
    for _, k in ipairs(recent) do sum = sum + k[2] end
    return sum > 0 and math.ceil(BaseLeft() / (sum / #recent)) or nil
end

-- Seconds to the next level at the pace of this session
function S.ToLevel()
    local c, time = Counted()
    if not c or c.base <= 0 then return nil end
    return BaseLeft() / (c.base / time)
end

-- Is the pace at a spot much the same all the time?
local function Steady(st)
    local b = st.blocks
    if not b or #b < 4 then return false end
    local sum, dev = 0, 0
    for _, v in ipairs(b) do sum = sum + v end
    local mean = sum / #b
    for _, v in ipairs(b) do dev = dev + (v - mean) ^ 2 end
    return mean > 0 and math.sqrt(dev / (#b - 1) / #b) / mean <= STEADY
end

-- What was measured at a spot, once it is enough to count, and how much it
-- counts: half after 30 minutes, in full after an hour. A steady pace: a third
-- after 10 minutes, in full after 30.
function S.Measured(id)
    local st = ns.cdb.stats[id]
    if not st or st.kills == 0 then return nil end
    if st.time >= EARLY and Steady(st) then return st, math.min(1, st.time / EARLY_FULL) end
    if st.time >= ENOUGH then return st, math.min(1, st.time / FULL) end
end

-- A measurement level by level: { { level, xp, time, kills }, ... }. What was
-- measured before 1.36.1 is one entry with its average level.
function S.Parts(st)
    local out, xp, time, kills, lt = {}, st.xp, st.time, st.kills, st.lt
    for level, b in pairs(st.by or {}) do
        if b.time > 0 and b.kills > 0 then out[#out + 1] = { level = level, xp = b.xp, time = b.time, kills = b.kills } end
        xp, time, kills, lt = xp - b.xp, time - b.time, kills - b.kills, lt - level * b.time
    end
    if time > 1 and kills > 0 then out[#out + 1] = { level = lt / time, xp = xp, time = time, kills = kills } end
    return out
end

-- Measured XP an hour at a spot without rested bonus, kills an hour, level and
-- the minutes until it counts
function S.SpotRate(spot)
    local st = ns.cdb.stats[spot.id]
    if not st or st.time < MIN_TIME then return nil end
    return st.xp / st.time * 3600, st.kills / st.time * 3600, st.level, not S.Measured(spot.id) and math.max(1, math.ceil((ENOUGH - st.time) / 60)) or nil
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

function S.FormatK(n)
    return n % 1000 == 0 and ("%dK"):format(n / 1000) or S.FormatXP(n)
end

function S.FormatTime(s)
    if s >= 3600 then return ("%dh %02dm"):format(math.floor(s / 3600), math.floor(s / 60) % 60) end
    return ("%dm"):format(math.max(1, math.floor(s / 60 + 0.5)))
end

-- Loot counts while you are grinding: up to 3 minutes after a kill
local function LootTargets()
    if paused or not lastKill or GetTime() - lastKill > GAP then return {} end
    return lootTo
end

-- A running clock: 12:05, 1:12:05
function S.FormatClock(s)
    s = math.floor(s)
    if s >= 3600 then return ("%d:%02d:%02d"):format(math.floor(s / 3600), math.floor(s / 60) % 60, s % 60) end
    return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

-- Measuring on / off, follows the tracker
function S.Watch(on)
    on = on and true or false
    if not ev or on == watching then return end
    watching = on
    ns.Gold.Watch(on)
    if on then
        ev:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
        ev:RegisterEvent("PLAYER_TARGET_CHANGED")
        ev:RegisterEvent("PLAYER_REGEN_DISABLED")
        pcall(ev.RegisterEvent, ev, "SHARD_TRANSFER")       -- only WoW Forever has it
    else
        ev:UnregisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
        ev:UnregisterEvent("PLAYER_TARGET_CHANGED")
        ev:UnregisterEvent("PLAYER_REGEN_DISABLED")
        pcall(ev.UnregisterEvent, ev, "SHARD_TRANSFER")
        visit.id, visit.kills = nil, 0
        lastKill, lastSpot, fight, lootTo = nil, nil, nil, {}
    end
    Clock()
end

-- Values from before 1.14.0 only know the level at the end. The XP gained
-- there tells how many levels it took.
local function AddAverageLevel()
    local max = UnitXPMax("player") or 0
    for _, st in pairs(ns.cdb.stats) do
        if not st.lt then
            local back = max > 0 and math.min(3, st.xp / max) / 2 or 0
            st.level = st.level or ns.Level()
            st.lt = (st.level - back) * st.time
        end
    end
end

function S.Init()
    AddAverageLevel()
    ns.Gold.Init(LootTargets)
    ev = CreateFrame("Frame")
    ev:SetScript("OnEvent", function(_, event, msg)
        if event == "PLAYER_TARGET_CHANGED" then return ns.Traits.Look() end
        if event == "PLAYER_REGEN_DISABLED" then fight = GetTime() return end
        if event == "SHARD_TRANSFER" then return S.LayerChanged() end
        -- the client may hide chat text in some fights: then this kill is skipped
        local ok, xp, name = pcall(KillXP, msg)
        if not (ok and xp) then return end
        if not Belongs(name) then lootTo = {} return end
        if held then
            if not reminded then ns.Print("Measuring is paused, kills do not count. The button on the tracker goes on.") end
            reminded = true
            return
        end
        local read, bonus = pcall(Bonus, msg, xp)
        S.OnKill(xp, xp - (read and bonus or 0))
    end)
end
