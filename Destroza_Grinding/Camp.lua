-- Destroza Grinding - Camp: what your professions add to the consumables: the
-- campfire, the best camp buff you can place yourself, and Target Dummies
--
-- Camp buffs: values by level from the WoW Forever client (endgametools.com),
-- materials and rules from classicwowforever.com. Everybody places one camp
-- item an hour, and its buff lasts an hour (Legacy talent Permanence: longer).
-- The items of tier 2 and 3 give the same buff, so tier 1 is enough here.
local _, ns = ...

local P = ns.Prep
local COOKING, ENGINEERING = 185, 202

-- bands: from level, value, from level, value, ...
local BUFFS = {
    { id = 279944, n = "Sharpening Wheel", line = 164, stat = "str", bands = { 1, 6, 24, 11, 38, 20, 52, 34 }, mats = { 2835, 1, 2840, 1 }, no = "Strength of Earth Totem" },
    { id = 279960, n = "Lodestone", line = 186, stat = "ap", melee = true, bands = { 1, 12, 12, 20, 22, 32, 32, 49, 42, 67, 52, 90 }, mats = { 2835, 1, 2840, 1 }, no = "Blessing of Might" },
    { id = 279979, n = "Camp Chair", line = 393, stat = "crit", bands = { 1, 2 }, mats = { 2318, 3, 4470, 2 }, no = "the aura of Moonkin Form" },
    { id = 279967, n = "Fish Bowl", line = 356, stat = "all", bands = { 1, 8 }, mats = { 6291, 1, 3371, 1 }, no = "Blessing of Kings" },
    { id = 279968, n = "First Aid Kit", line = 129, stat = "sta", bands = { 1, 3, 12, 8, 24, 21, 36, 34, 48, 45, 60, 56 }, mats = { 1251, 3, 159, 1 }, no = "Power Word: Fortitude" },
    { id = 279976, n = "Enchanted Lute", line = 333, stat = "armor", bands = { 1, 28, 10, 71, 20, 114, 30, 163, 40, 211, 50, 260, 60, 308 },
        stats = { 1, 0, 10, 2, 20, 4, 30, 7, 40, 9, 50, 12, 60, 13 }, mats = { 4470, 1, 10940, 1 }, no = "Mark of the Wild" },
    { id = 279962, n = "Incense Candle", line = 182, stat = "int", bands = { 1, 2, 14, 6, 28, 12, 42, 18, 56, 25 }, mats = { 2447, 1, 765, 1 }, no = "Arcane Intellect" },
    { id = 279972, n = "Faction Banner", line = 197, stat = "spi", bands = { 1, 14, 40, 19, 50, 27, 60, 32 }, mats = { 2996, 1, 2320, 1 }, no = "Divine Spirit" },
    { id = 279956, n = "Mana Well", line = 171, stat = "mana", bands = { 1, 10, 24, 15, 34, 20, 44, 24, 54, 29 }, mats = { 2447, 1, 3371, 1 }, no = "Blessing of Wisdom" },
    { id = 279978, n = "Camp Tent", line = 165, text = "Rested XP up to 5% of a level", mats = { 2318, 5 } },
    { id = 279950, n = "Reagent Bot", line = 202, text = "Sells reagents", mats = { 4359, 1, 4361, 1 } },
}
local NEED_SKILL = 20
local FIRES = {
    { id = 279981, n = "Basic Campfire Kit", line = COOKING, skill = 1, text = "Room for 3 camp items", mats = { 4470, 1 } },
    { id = 279961, n = "Journeyman Campfire Kit", line = COOKING, skill = 90, text = "Room for 5 camp items, needs its blueprint", mats = { 11291, 1 } },
}
ns.CAMP_MATS = { [2835] = "Rough Stone", [2840] = "Copper Bar", [2318] = "Light Leather", [4470] = "Simple Wood", [6291] = "Raw Brilliant Smallfish",
    [3371] = "Empty Vial", [1251] = "Linen Bandage", [159] = "Refreshing Spring Water", [10940] = "Strange Dust", [2447] = "Peacebloom", [765] = "Silverleaf",
    [2996] = "Bolt of Linen Cloth", [2320] = "Coarse Thread", [4359] = "Handful of Copper Bolts", [4361] = "Copper Tube", [11291] = "Star Wood",
    [4363] = "Copper Modulator", [2841] = "Bronze Bar", [2592] = "Wool Cloth", [4387] = "Iron Strut", [4382] = "Bronze Framework", [4389] = "Gyrochronatom", [4234] = "Heavy Leather" }

-- Target Dummies break after 15 seconds and can be looted: parts and, with some
-- luck, Fused Wiring. loot = pieces per dummy: for the small one counted by the
-- author (189 dummies), for the big one from the Classic loot tables. Your own
-- count from Destroza Crafts is used from OWN_FROM dummies on.
local OWN_FROM, PER_HOUR = 50, 30       -- 2 minutes cooldown, shared by all of them
local DUMMIES = {
    { id = 4366, n = "Target Dummy", skill = 85, mats = { 4363, 1, 4359, 2, 2841, 1, 2592, 1 },
        loot = { [7191] = 0.116, [2589] = 0.72, [4359] = 0.79, [4363] = 0.32, [2841] = 0.52 } },
    { id = 4392, n = "Advanced Target Dummy", skill = 185, mats = { 4387, 1, 4382, 1, 4389, 1, 4234, 4 },
        loot = { [7191] = 0.1, [4234] = 1.8, [4382] = 0.7, [4389] = 0.6, [4387] = 0.6 } },
    { id = 16023, n = "Masterwork Target Dummy", skill = 275 },
}

-------------------------------------------------------------------------------
-- Your professions: [skill line] = skill
-------------------------------------------------------------------------------
function P.Skills()
    local out = {}
    if not (GetProfessions and GetProfessionInfo) then return out end
    local list = { GetProfessions() }
    for i = 1, 6 do
        if list[i] then
            local _, _, rank, _, _, _, line = GetProfessionInfo(list[i])
            if line and type(rank) == "number" then out[line] = rank end
        end
    end
    return out
end

local function Band(bands, level)
    local v = bands[2]
    for i = 1, #bands, 2 do if level >= bands[i] then v = bands[i + 1] end end
    return v
end

-- 8% of all stats in points of a role
local function AllStats(percent, w)
    local sum = 0
    for i, key in ipairs({ "str", "agi", "sta", "int", "spi" }) do
        local ok, n = pcall(UnitStat, "player", i)
        if ok and type(n) == "number" and not (issecretvalue and issecretvalue(n)) then sum = sum + n * percent / 100 * (w[key] or 0) end
    end
    return sum
end

-- What the materials cost; nil if one has no price
local function MatCost(mats)
    local sum, unknown = P.MatCost({ m = mats })
    return not unknown and sum or nil
end

-- minutes a stay at the camp lasts
function P.CampMinutes()
    return 60 * (1 + 0.5 * (P.LegacyRank("Permanence", 2) or 0))
end

local function Entry(b, kind, times)
    local e = { c = { id = b.id, n = b.n, k = kind, l = 1, m = P.CampMinutes(), mats = b.mats, no = b.no, t = {} }, pts = 0, need = times, text = b.text }
    -- campfire kits and camp items are bought finished, never made from materials
    e.bought, e.each = true, P.BuyPrice(b.id)
    return e
end

local function Done(e)
    e.cost = e.each and e.each * e.need
    return e
end

-- Only what you can place yourself, best first
function P.CampBuffs(level)
    local skills, w, out = P.Skills(), P.Role().w, {}
    local times = math.ceil(ns.db.prep.hours * 60 / P.CampMinutes())
    for _, b in ipairs(BUFFS) do
        if (skills[b.line] or 0) >= NEED_SKILL then
            local e = Done(Entry(b, "camp", times))
            if b.stat then
                local v = Band(b.bands, level)
                if b.stat == "all" then
                    e.text, e.pts = ("+%d%% all stats"):format(v), AllStats(v, w)
                else
                    e.st = { [b.stat] = v }
                    e.pts = v * (b.melee and P.Role().key ~= "str" and P.Role().key ~= "agi" and P.Role().key ~= "tank" and 0 or w[b.stat] or 0)
                    local more = b.stats and Band(b.stats, level) or 0
                    if more > 0 then
                        for _, k in ipairs({ "str", "agi", "sta", "int", "spi" }) do e.pts = e.pts + more * (w[k] or 0) end
                        e.text = ("+%d Armor, +%d all stats"):format(v, more)
                    end
                end
            end
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b) if a.pts ~= b.pts then return a.pts > b.pts end return a.c.id < b.c.id end)
    return out
end

function P.Campfires()
    local skill, out = P.Skills()[COOKING] or 0, {}
    local times = math.ceil(ns.db.prep.hours * 60 / P.CampMinutes())
    for _, f in ipairs(FIRES) do if skill >= f.skill then out[#out + 1] = Done(Entry(f, "fire", times)) end end
    return out
end

-------------------------------------------------------------------------------
-- Target Dummies: what they bring while you grind anyway
-------------------------------------------------------------------------------
-- What an item brings when you sell it (auction house minus its cut, or vendor)
local function Brings(id)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local sell = info and select(11, info(id))
    local ven = type(sell) == "number" and sell or 0
    if ns.db.gold.source == ns.Gold.VENDOR then return ven end
    local each = P.BuyPrice(id)
    return math.max(ven, each and math.floor(each * 0.95) or 0)
end

local WIRING = 7191              -- Fused Wiring: most of what a dummy is worth
local WORTH_BUYING = 1.25        -- finished ones may cost this much more than the materials: crafting takes long
function P.DummyOptions()
    local skill, out = P.Skills()[ENGINEERING] or 0, {}
    local crafts = _G.Destroza_VendorCraftsDB
    local counted = type(crafts) == "table" and type(crafts.dummies) == "table" and crafts.dummies or {}
    for _, d in ipairs(DUMMIES) do
        local st = counted[d.id]
        local own = st and (st.n or 0) >= OWN_FROM and st.items
        if skill >= d.skill and (own or d.loot) then
            local e = { c = { id = d.id, n = d.n, k = "dummy", l = 1, m = 2, mats = d.mats, t = {} }, need = PER_HOUR * ns.db.prep.hours, own = own and st.n or nil }
            local worth, rate = 0, 0
            for id, n in pairs(own or d.loot) do
                n = own and n / st.n or n
                worth = worth + Brings(id) * n
                if id == WIRING then rate = n end
            end
            -- bought, unless making them is clearly cheaper
            local buy, make = P.BuyPrice(d.id), d.mats and MatCost(d.mats)
            e.bought = buy ~= nil and (not make or buy <= make * WORTH_BUYING)
            e.each = e.bought and buy or make
            e.buy, e.make = buy, make
            e.worth = worth
            -- the price of Fused Wiring at which a dummy only brings its cost back
            local price = P.BuyPrice(WIRING)
            if e.each and price and rate > 0 and ns.db.gold.source ~= ns.Gold.VENDOR then
                e.wiring, e.rate = price, rate
                e.even = math.max(0, (e.each - (worth - Brings(WIRING) * rate)) / (rate * 0.95))
            end
            Done(e)
            e.hour = e.each and (worth - e.each) * PER_HOUR
            e.pts = e.hour or -math.huge
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b) if a.pts ~= b.pts then return a.pts > b.pts end return a.c.id < b.c.id end)
    return out
end

-- The rows for the consumables list: { line, name, options, default on? }
function P.ProfessionRows(level)
    return {
        { "fire", "Campfire", P.Campfires(), true },
        { "camp", "Camp buff", P.CampBuffs(level), true },
        { "dummy", "Target Dummies", P.DummyOptions(), false },
    }
end
