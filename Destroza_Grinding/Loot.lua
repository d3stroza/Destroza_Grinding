-- Destroza Grinding - Loot: gold an hour a spot should give, from its loot tables
-- Average loot of the camp's mobs (LootData.lua) x prices x kills an hour. A
-- rare expensive drop counts with its average, so a real hour is often lower
-- and now and then much higher. Not in it: green and white gear above its
-- vendor price, world drops, ore, herbs, chests and skinning.
local _, ns = ...

local L = {}
ns.Loot = L

local CUT = 0.95                -- the auction house takes 5%
local JOKE = 3                  -- a price above 3x the usual one is a joke listing
local LUCKY = 0.01              -- drops under 1% are luck, not income
local KILLS = 125               -- what one player really kills in a good hour (Corealis: 128 over 127 hours)
local UNKNOWN = 180             -- camp with unknown respawn

local cache, stamp = {}, nil

-- Value of one item: at the auction house if it sells there, else at a vendor
local function Value(id, auction)
    local item = ns.LOOT_ITEMS[id]
    local sell, usual = item[2], item[3]
    if not auction or usual == 0 then return sell, false end
    local each
    local nf = _G.NaowhForever
    if nf and nf.AuctionPrice then
        local ok, p = pcall(nf.AuctionPrice, id)
        if ok and type(p) == "number" and p > 0 then each = p end
    end
    local ah = math.min(each or usual, usual * JOKE) * CUT
    if ah > sell then return ah, true end
    return sell, false
end

local function KillsAnHour(spot)
    local camp = spot.kph and spot.kph > 0 and spot.kph or (spot.n or 0) > 0 and spot.n * 12 or UNKNOWN
    camp = camp + ns.Engine.Layers() * (spot.n or 0)
    return KILLS * (1 - math.exp(-camp / KILLS))
end

-- { gold (copper an hour), lucky (part from drops under 1%), kills, perKill,
--   top = { { name, rate, each, share (copper an hour), auction }, ... } } or nil
local function Guess(spot)
    local auction = ns.db.gold.source ~= ns.Gold.VENDOR
    local mix = ns.CAMP_MIX[spot.id]
    local weight, sum, lucky, parts = 0, 0, 0, {}
    for i, mob in ipairs(spot.ids or {}) do
        local loot, w = ns.LOOT[mob], mix and mix[i] or 1
        if loot and w > 0 then
            weight, sum = weight + w, sum + w * loot[1]
            for k = 2, #loot, 2 do
                local id, rate = loot[k], loot[k + 1]
                local p = parts[id]
                if not p then
                    local each, ah = Value(id, auction)
                    p = { id = id, name = ns.LOOT_ITEMS[id][1], rate = 0, each = each, auction = ah }
                    parts[id] = p
                end
                p.rate = p.rate + w * rate
            end
        end
    end
    if weight == 0 then return nil end
    local kills, top = KillsAnHour(spot), {}
    sum = sum / weight
    for _, p in pairs(parts) do
        p.rate = p.rate / weight
        local v = p.rate * p.each
        p.share = v * kills
        sum = sum + v
        if p.rate < LUCKY then lucky = lucky + p.share end
        top[#top + 1] = p
    end
    table.sort(top, function(a, b) if a.share ~= b.share then return a.share > b.share end return a.id < b.id end)
    return { gold = sum * kills, lucky = lucky, kills = kills, perKill = sum, top = top }
end

function L.Guess(spot)
    local nf = _G.NaowhForever
    local at = nf and nf.AuctionScanTime and select(2, pcall(nf.AuctionScanTime))
    local key = ns.db.gold.source .. tostring(at) .. ns.Engine.Layers()
    if key ~= stamp then cache, stamp = {}, key end
    if cache[spot] == nil then cache[spot] = Guess(spot) or false end
    return cache[spot] or nil
end

-- What to compare spots by: luck counts at most as much as the steady loot, so
-- a 0.7% drop worth hundreds of gold does not beat everything else
local function Fair(g)
    local steady = g.gold - g.lucky
    return steady + math.min(g.lucky, steady)
end

-- Gold an hour to sort by. Where the mobs are new in Forever and their loot is
-- not known: what the video showed.
function L.Gold(spot)
    local g = L.Guess(spot)
    return g and Fair(g) or spot.gph or 0
end

-- Is this one of the best gold spots near its level? Clearly above the middle
-- of all spots within 3 levels, and worth mentioning at all.
local ABOVE, ENOUGH = 1.25, 30000
local good, goodStamp = {}, nil
function L.IsGood(spot)
    local g = L.Guess(spot)
    if goodStamp ~= stamp then good, goodStamp = {}, stamp end
    if not g then return false end
    if good[spot] == nil then
        local near = {}
        for _, s in ipairs(ns.SPOTS) do
            if math.abs(s.avg - spot.avg) <= 3 and not s.tags.group then
                local o = L.Guess(s)
                if o then near[#near + 1] = Fair(o) end
            end
        end
        table.sort(near)
        good[spot] = #near > 3 and Fair(g) >= math.max(ENOUGH, ABOVE * near[math.ceil(#near / 2)])
    end
    return good[spot]
end
