-- Destroza Grinding - Gold: what your loot is worth, for gold per hour
-- Session.lua keeps the time; this file only prices the loot. A sum holds
-- every price at once, so changing the options also changes what was measured:
--   coin = money, ven = items at the vendor, ah = items at the auction house,
--   gear = the part of ah - ven that comes from weapons and armor
local _, ns = ...

local G = {}
ns.Gold = G

G.AUCTION, G.VENDOR = "Auction house", "Vendor"
local AH_KEEPS = 0.95           -- the auction house takes 5%

-- Price of one item before the cut: Naowh Forever, else Auctionator
local function AuctionPrice(link, itemID)
    local nf = _G.NaowhForever
    if nf and nf.AuctionPrice then
        local ok, each = pcall(nf.AuctionPrice, itemID)
        if ok and type(each) == "number" and each > 0 then return each end
        return nil
    end
    local api = _G.Auctionator and Auctionator.API and Auctionator.API.v1
    if api and api.GetAuctionPriceByItemLink then
        local ok, each = pcall(api.GetAuctionPriceByItemLink, "Destroza_Grinding", link)
        if ok and type(each) == "number" and each > 0 then return each end
    end
end

-- "Naowh Forever", "Auctionator" or nil (no auction prices around)
function G.Source()
    if _G.NaowhForever and NaowhForever.AuctionPrice then return "Naowh Forever" end
    if _G.Auctionator and Auctionator.API and Auctionator.API.v1 then return "Auctionator" end
end

-- Vendor value, best value with the auction house, is it gear?
function G.Price(link, itemID)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local _, _, quality, _, _, _, _, _, _, _, sell, classID, _, bind = info(link)
    local ven = type(sell) == "number" and sell or 0
    local ah = ven
    -- grey, soulbound and quest items can't be sold there (or nobody buys them)
    if (quality or 0) > 0 and bind ~= 1 and bind ~= 4 then
        local each = AuctionPrice(link, itemID)
        if each then ah = math.max(ven, math.floor(each * AH_KEEPS)) end
    end
    return ven, ah, classID == 2 or classID == 4
end

function G.Value(s)
    local d = ns.db.gold
    local v = s.coin or 0
    if d.source == G.VENDOR then return v + (s.ven or 0) end
    return v + (s.ah or 0) - (d.gear and 0 or s.gear or 0)
end

function G.Format(copper)
    copper = math.floor(copper + 0.5)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g >= 100 then return ("%d|cffffd200g|r"):format(g) end
    if g > 0 then return ("%d|cffffd200g|r %d|cffc7c7cfs|r"):format(g, s) end
    if s > 0 then return ("%d|cffc7c7cfs|r %d|cffeda55fc|r"):format(s, c) end
    return ("%d|cffeda55fc|r"):format(c)
end

-------------------------------------------------------------------------------
-- Reading the loot messages (patterns from the client's own strings)
-------------------------------------------------------------------------------
local function Pattern(fmt)
    return (fmt:gsub("%%%d%$", "%%"):gsub("%%s", "\1"):gsub("%%d", "\2")
        :gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        :gsub("\1", "(.+)"):gsub("\2", "(%%d+)"))
end

local many, one, coins
local function Patterns()
    if many then return end
    many = "^" .. Pattern(LOOT_ITEM_SELF_MULTIPLE) .. "$"
    one = "^" .. Pattern(LOOT_ITEM_SELF) .. "$"
    coins = { { Pattern(GOLD_AMOUNT), 10000 }, { Pattern(SILVER_AMOUNT), 100 }, { Pattern(COPPER_AMOUNT), 1 } }
end

local function Coins(msg)
    Patterns()
    local sum = 0
    for _, c in ipairs(coins) do sum = sum + (tonumber(msg:match(c[1])) or 0) * c[2] end
    return sum
end

-- your own loot only: link, item id, count
local function Loot(msg)
    Patterns()
    local link, n = msg:match(many)
    if not link then link = msg:match(one) end
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then return link, id, tonumber(n) or 1 end
end

-------------------------------------------------------------------------------
-- Loot of your own Target Dummies (engineering) is material you paid for, not
-- income of the spot. The loot window tells which corpse an item comes from
-- (same way as in Destroza Crafts); the chat message follows right after.
-------------------------------------------------------------------------------
local DUMMIES = { [2673] = true, [2674] = true, [12426] = true }    -- Target Dummy, Advanced, Masterwork
local AFTER = 5                 -- seconds the messages may come after the window closed
local fromDummy = {}            -- [corpse] = { [item id] = amount still to come }
local closedAt

local function Plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

local function ReadWindow()
    if closedAt and GetTime() - closedAt > AFTER then wipe(fromDummy) end
    closedAt = nil
    if not GetLootSourceInfo then return end
    local now = {}
    for slot = 1, GetNumLootItems() do
        local src = { GetLootSourceInfo(slot) }
        for i = 1, #src, 2 do
            local guid, qty = src[i], src[i + 1]
            local npc = Plain(guid) and type(guid) == "string" and tonumber((select(6, strsplit("-", guid))))
            if npc and DUMMIES[npc] then
                now[guid] = now[guid] or {}
                local link = GetLootSlotLink(slot)
                local id = Plain(link) and tonumber(link:match("item:(%d+)"))
                if id then now[guid][id] = (now[guid][id] or 0) + (Plain(qty) and qty or 1) end
            end
        end
    end
    for guid, items in pairs(now) do fromDummy[guid] = items end
end

-- How many of these n items are real loot
local function WithoutDummies(id, n)
    if not next(fromDummy) then return n end
    if closedAt and GetTime() - closedAt > AFTER then wipe(fromDummy) return n end
    for _, items in pairs(fromDummy) do
        local take = math.min(n, items[id] or 0)
        if take > 0 then items[id], n = items[id] - take, n - take end
    end
    return n
end

-- targets() -> the sums this loot belongs to (none while you are not grinding)
function G.Init(targets)
    local function Add(sums, key, v)
        for _, s in ipairs(sums) do s[key] = (s[key] or 0) + v end
    end
    local ev = CreateFrame("Frame")
    function G.Watch(on)
        local set = on and ev.RegisterEvent or ev.UnregisterEvent
        set(ev, "CHAT_MSG_LOOT")
        set(ev, "CHAT_MSG_MONEY")
        for _, e in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED" }) do set(ev, e) end
    end
    ev:SetScript("OnEvent", function(_, event, msg)
        if event == "LOOT_READY" or event == "LOOT_OPENED" then pcall(ReadWindow) return end
        if event == "LOOT_CLOSED" then closedAt = GetTime() return end
        local sums = targets()
        if #sums == 0 then return end
        if event == "CHAT_MSG_MONEY" then
            local ok, copper = pcall(Coins, msg)
            if ok and copper > 0 then Add(sums, "coin", copper) end
            return
        end
        local ok, link, id, n = pcall(Loot, msg)
        if not (ok and link) then return end
        n = WithoutDummies(id, n)
        if n <= 0 then return end
        Item:CreateFromItemLink(link):ContinueOnItemLoad(function()
            local ven, ah, gear = G.Price(link, id)
            Add(sums, "ven", ven * n)
            Add(sums, "ah", ah * n)
            if gear then Add(sums, "gear", (ah - ven) * n) end
        end)
    end)
end
