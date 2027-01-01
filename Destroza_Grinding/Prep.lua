-- Destroza Grinding - Prep: which consumables and enchants fit your level and
-- role, how many you need, what they cost, and Naowh's Shopping List
local _, ns = ...

local P = {}
ns.Prep = P

P.HOURS = { 1, 2, 3, 4, 8 }
P.DEATHS = { 0, 1, 2, 5 }
P.LIMITS = { { "No limit" }, { "50s", 5000 }, { "1g", 10000 }, { "2g", 20000 }, { "5g", 50000 }, { "10g", 100000 }, { "25g", 250000 }, { "50g", 500000 } }

-- What one point of a stat is worth per role. These are estimates to rank
-- items against each other, not measured values.
--   wd = weapon damage per hit, sd = scope damage per shot (both by speed),
--   dps = flat damage per second, move / crit / haste / block in percent
P.ROLES = {
    { key = "str", name = "Melee (Strength)", w = { str = 2, agi = 1.2, ap = 1, crit = 20, dps = 14, sta = 0.6, hp = 0.05, armor = 0.03, regen = 0.5, haste = 8, move = 3, phys = 5 },
        lines = { food = 1, weapon = 1, str = 1, agi = 1, ap = 1, phys = 1, hp = 0, armor = 0, sta = 0, regen = 0, flask = 0, potion = 1 } },
    { key = "agi", name = "Melee (Agility)", w = { str = 1, agi = 2, ap = 1, crit = 20, dps = 14, sta = 0.6, hp = 0.05, armor = 0.03, regen = 0.5, haste = 8, move = 3, phys = 5 },
        lines = { food = 1, weapon = 1, str = 1, agi = 1, ap = 1, phys = 1, hp = 0, armor = 0, sta = 0, regen = 0, flask = 0, potion = 1 } },
    { key = "tank", name = "Tank", w = { str = 1.5, agi = 1.2, ap = 0.8, crit = 14, dps = 11, sta = 1.6, hp = 0.12, armor = 0.08, regen = 1.5, haste = 6, move = 2.5, def = 1.5, block = 6, phys = 4 },
        lines = { food = 1, weapon = 1, str = 1, agi = 0, ap = 0, phys = 1, hp = 1, armor = 1, sta = 1, regen = 1, flask = 0, potion = 0 } },
    { key = "ranged", name = "Ranged", w = { agi = 2, ap = 1, crit = 20, int = 0.4, sta = 0.5, hp = 0.04, armor = 0.02, mana = 1, regen = 0.4, haste = 6, move = 3 },
        lines = { food = 1, agi = 1, ap = 1, int = 0, mana = 0, hp = 0, armor = 0, sta = 0, regen = 0, flask = 0, potion = 1 } },
    { key = "caster", name = "Caster", w = { sp = 1, int = 1, spi = 0.5, sta = 0.5, crit = 14, mana = 2, hp = 0.04, armor = 0.03, regen = 0.4, haste = 6, move = 3 },
        lines = { food = 1, weapon = 1, sp = 1, school = 0, int = 1, spi = 0, mana = 0, hp = 0, armor = 0, sta = 0, regen = 0, flask = 0, potion = 0 } },
    { key = "healer", name = "Healer", w = { heal = 0.55, sp = 0.2, int = 1, spi = 0.8, sta = 0.5, crit = 8, mana = 2.5, hp = 0.04, armor = 0.03, regen = 0.4, haste = 6, move = 3 },
        lines = { food = 1, weapon = 1, heal = 1, int = 1, spi = 1, mana = 1, hp = 0, armor = 0, sta = 0, regen = 0, flask = 0, potion = 0 } },
}
-- order and names of the buff lines; one item per line, since two items with
-- the same stat don't stack
P.LINES = {
    { "food", "Food" }, { "weapon", "Weapon" }, { "str", "Strength" }, { "agi", "Agility" }, { "ap", "Attack Power" }, { "phys", "Weapon Damage" },
    { "sp", "Spell Power" }, { "school", "School Damage" }, { "heal", "Healing" }, { "int", "Intellect" }, { "spi", "Spirit" }, { "mana", "Mana Regen" },
    { "hp", "Health" }, { "armor", "Armor" }, { "sta", "Stamina" }, { "regen", "Health Regen" }, { "flask", "Flask" }, { "potion", "Healing Potion (backup)" },
}
local CLASS_ROLE = { WARRIOR = "str", PALADIN = "str", SHAMAN = "str", DRUID = "agi", ROGUE = "agi", HUNTER = "ranged",
    MAGE = "caster", WARLOCK = "caster", PRIEST = "caster" }

local function Class() local _, c = UnitClass("player") return c end

function P.Load() if ns.LoadPrep then ns.LoadPrep() end end

function P.Char()
    local c = ns.cdb.prep or {}
    ns.cdb.prep = c
    c.on, c.pick, c.ench, c.enchPick = c.on or {}, c.pick or {}, c.ench or {}, c.enchPick or {}
    return c
end

function P.Role()
    local key = P.Char().role or CLASS_ROLE[Class()] or "str"
    for _, r in ipairs(P.ROLES) do if r.key == key then return r end end
    return P.ROLES[1]
end

-------------------------------------------------------------------------------
-- Prices (what you pay) and what you have
-------------------------------------------------------------------------------
local function Shop()
    local nf = _G.NaowhForever
    local shop = nf and nf.Professions and nf.Professions.Shopping
    return shop and shop.AddItem and shop or nil
end

function P.BuyPrice(id)
    local shop, nf = Shop(), _G.NaowhForever
    local fn = shop and shop.BuyPrice or nf and nf.AuctionPrice
    if fn then
        local ok, each = pcall(fn, id)
        if ok and type(each) == "number" and each > 0 then return each end
        return nil
    end
    local api = _G.Auctionator and Auctionator.API and Auctionator.API.v1
    if api and api.GetAuctionPriceByItemID then
        local ok, each = pcall(api.GetAuctionPriceByItemID, "Destroza_Grinding", id)
        if ok and type(each) == "number" and each > 0 then return each end
    end
end

function P.Have(id)
    local fn = C_Item and C_Item.GetItemCount or GetItemCount
    return fn and fn(id) or 0
end

-------------------------------------------------------------------------------
-- What an item gives, read from the game's own text ("Increases Strength by 8
-- for 1 hour."), so it fits the current patch
-------------------------------------------------------------------------------
local WORDS = {
    { "attack power", "ap" }, { "spell power", "sp" }, { "strength", "str" }, { "agility", "agi" }, { "stamina", "sta" },
    { "intellect", "int" }, { "spirit", "spi" }, { "armor", "armor" },
}
function P.Parse(text)
    local d = text:lower():gsub("(%d),(%d%d%d)", "%1%2")
    -- food: only what being well fed gives, not the health it restores
    local fed = d:find("well fed", 1, true)
    if fed then d = d:sub(fed) end
    local st = {}
    local heal, dmg = d:match("heal[^.]-by up to (%d+)"), nil
    if not heal then heal = d:match("(%d+) healing") end
    if heal then st.heal = tonumber(heal) end
    dmg = d:match("damage[^.]-by up to (%d+)") or d:match("(%d+) spell damage")
    if dmg then st.sp = tonumber(dmg) end
    for _, w in ipairs(WORDS) do
        if not st[w[2]] then
            local n = d:match(w[1] .. " by up to (%d+)") or d:match(w[1] .. " by (%d+)") or d:match("(%d+) " .. w[1])
            if n then st[w[2]] = tonumber(n) end
        end
    end
    local both = d:match("(%a+) and %a+ by (%d+)")      -- "Strength and Agility by 18"
    if both then
        local a, b, n = d:match("(%a+) and (%a+) by (%d+)")
        for _, w in ipairs(WORDS) do if w[1] == a or w[1] == b then st[w[2]] = tonumber(n) end end
    end
    local n = d:match("maximum health by (%d+)") or d:match("max health by (%d+)") or d:match("(%d+) maximum health") or d:match("health by (%d+)")
    if n then st.hp = tonumber(n) end
    n = d:match("(%d+) health every (%d+)") or d:match("(%d+) health per (%d+)")
    if n then st.regen = tonumber(n) end
    n = d:match("(%d+) mana every") or d:match("(%d+) mana per")
    if n then st.mana = tonumber(n) end
    n = d:match("critical[^.]-by (%d+)%%") or d:match("(%d+)%% critical") or d:match("(%d+)%%[^.]-critical")
    if n then st.crit = tonumber(n) end
    if not next(st) then
        n = d:match("damage by (%d+)") or d:match("(%d+) additional damage") or d:match("(%d+) damage")
        if n then st.wd = tonumber(n) end
    end
    return st
end

local statsOf, asked = {}, {}
local onLoaded
function P.OnLoaded(fn) onLoaded = fn end

-- stats, or nil while the client is still loading the text
function P.Stats(id)
    if statsOf[id] then return statsOf[id] end
    local ok, _, spell = pcall(C_Item.GetItemSpell or GetItemSpell, id)
    local text
    if ok and spell then
        local get = C_Spell and C_Spell.GetSpellDescription or GetSpellDescription
        text = get and get(spell)
    end
    if text and text ~= "" then
        statsOf[id] = P.Parse(text)
        return statsOf[id]
    end
    if not asked[id] then
        asked[id] = true
        pcall(function()
            Item:CreateFromItemID(id):ContinueOnItemLoad(function()
                local _, sp = (C_Item.GetItemSpell or GetItemSpell)(id)
                if not sp then return end
                Spell:CreateFromSpellID(sp):ContinueOnSpellLoad(function() if onLoaded then onLoaded() end end)
            end)
        end)
    end
end

local NAMES = { { "str", "Strength" }, { "agi", "Agility" }, { "sta", "Stamina" }, { "int", "Intellect" }, { "spi", "Spirit" }, { "ap", "Attack Power" },
    { "sp", "Spell Power" }, { "heal", "Healing" }, { "hp", "Health" }, { "armor", "Armor" }, { "def", "Defense" }, { "mana", "Mana per 5 sec" },
    { "regen", "Health regen" }, { "wd", "Weapon Damage" }, { "sd", "Damage" } }
local PERCENT = { { "crit", "Crit" }, { "haste", "Attack and casting speed" }, { "block", "Block" }, { "move", "Run speed" } }
function P.Effect(st)
    if not st then return "" end
    if st.str and st.str == st.agi and st.str == st.int and st.str == st.spi then return "+" .. st.str .. " all stats" end
    local out = {}
    for _, n in ipairs(NAMES) do if st[n[1]] then out[#out + 1] = "+" .. st[n[1]] .. " " .. n[2] end end
    for _, n in ipairs(PERCENT) do if st[n[1]] then out[#out + 1] = "+" .. st[n[1]] .. "% " .. n[2] end end
    return table.concat(out, ", ")
end

local function Points(st, w, twohand)
    local sum = 0
    for k, v in pairs(st) do
        if k == "wd" then sum = sum + v / (twohand and 3.4 or 2.6) * (w.dps or 0)
        elseif k == "sd" then sum = sum + v / 2.8 * 14
        else sum = sum + v * (w[k] or 0) end
    end
    return sum
end

-------------------------------------------------------------------------------
-- Consumables
-------------------------------------------------------------------------------
-- Which weapons need a stone: { "sharp" or "blunt", ... } (main, off hand)
local BLUNT = { [4] = true, [5] = true, [10] = true }   -- maces, staves
local function Hands()
    local out = {}
    for _, slot in ipairs({ 16, 17 }) do
        local id = GetInventoryItemID("player", slot)
        if id then
            local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
            if class == 2 then out[#out + 1] = BLUNT[sub] and "blunt" or "sharp" end
        end
    end
    if #out == 0 then out[1] = "sharp" end
    return out
end

-------------------------------------------------------------------------------
-- Legacy talent Gourmand: food buffs last 33 / 66 / 100% longer. The Legacy
-- trees are ordinary trait trees, readable without opening their window
-- (same way as in Destroza Crafts).
-------------------------------------------------------------------------------
local GOURMAND, GOURMAND_MAX = 1225499, 3
local FOOD_MINUTES = { [0] = 15, 20, 25, 30 }
local gourmandNode

local function ReadGourmand()
    local tree = Constants and Constants.LegacyConsts and Constants.LegacyConsts.LEGACY_TREE_PROGRESSION_ID or 1189
    local config = C_Traits.GetConfigIDByTreeID(tree)
    if not config then return nil end
    if not gourmandNode then
        for _, node in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
            local info = C_Traits.GetNodeInfo(config, node)
            for _, entry in ipairs(info and info.entryIDs or {}) do
                local e = C_Traits.GetEntryInfo(config, entry)
                local def = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
                if def and def.spellID == GOURMAND then gourmandNode = node end
            end
        end
    end
    local info = gourmandNode and C_Traits.GetNodeInfo(config, gourmandNode)
    local rank = info and (info.activeRank or info.currentRank)
    if type(rank) ~= "number" or issecretvalue and issecretvalue(rank) then return nil end
    return math.max(0, math.min(GOURMAND_MAX, rank))
end

-- Rank of a Legacy talent by its English name, nil = not readable
local legacyNode = {}
local function ReadLegacy(name, most)
    local tree = Constants and Constants.LegacyConsts and Constants.LegacyConsts.LEGACY_TREE_PROGRESSION_ID or 1189
    local config = C_Traits.GetConfigIDByTreeID(tree)
    if not config then return nil end
    if not legacyNode[name] then
        for _, node in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
            local info = C_Traits.GetNodeInfo(config, node)
            for _, entry in ipairs(info and info.entryIDs or {}) do
                local e = C_Traits.GetEntryInfo(config, entry)
                local def = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
                if def and def.spellID and C_Spell.GetSpellName(def.spellID) == name then legacyNode[name] = node end
            end
        end
    end
    local info = legacyNode[name] and C_Traits.GetNodeInfo(config, legacyNode[name])
    local rank = info and (info.activeRank or info.currentRank)
    if type(rank) ~= "number" or issecretvalue and issecretvalue(rank) then return nil end
    return math.max(0, math.min(most, rank))
end
function P.LegacyRank(name, most)
    local ok, rank = pcall(ReadLegacy, name, most)
    return ok and rank or nil
end

-- rank that counts, and the one read from this character (nil = not readable)
function P.Gourmand()
    local ok, read = pcall(ReadGourmand)
    if not ok then read = nil end
    return P.Char().gourmand or read or 0, read
end

-- How long one use lasts on this character
function P.Minutes(c)
    return c.k == "food" and FOOD_MINUTES[P.Gourmand()] or c.m
end

local function InLine(c, line, role, hand)
    if line == "food" or line == "flask" or line == "potion" then return c.k == line end
    if line == "weapon" then
        if c.k ~= "weapon" then return false end
        if role.key == "caster" then return c.t.spelloil or c.t.manaoil end
        if role.key == "healer" then return c.t.manaoil or c.t.spelloil end
        return c.t[hand]
    end
    return (c.k == "elixir" or c.k == "scroll") and c.t[line] == true
end

P.POTIONS = { 1, 2, 3, 4, 6, 8 }         -- stacks of healing potions
local POTION_STACK = 5                  -- until the client knows the item

function P.Uses(c)
    local d = ns.db.prep
    -- only a backup, so the play time does not matter
    if c.k == "potion" then return (d.potions or 1) * (P.Stack(c.id) or POTION_STACK) end
    local n = math.ceil(d.hours * 60 / P.Minutes(c))
    -- food, elixirs and scrolls are lost when you die
    if c.k == "food" or c.k == "elixir" or c.k == "scroll" then n = n + d.deaths end
    return n
end

function P.Limit(key)
    local want = ns.db.prep[key]
    for _, l in ipairs(P.LIMITS) do if l[1] == want then return l[2] end end
end

local function Usable(c, level)
    if c.k == "scroll" and ns.db.prep.scrolls == false then return false end
    return c.l <= level and (not c.c or c.c[Class()])
end

-- every usable item of a line, best first: { { c, st, pts, need, each, cost }, ... }
function P.Options(line, level, hand)
    P.Load()
    local role, out, known = P.Role(), {}, true
    for _, c in ipairs(ns.CONSUMABLES) do
        if Usable(c, level) and InLine(c, line, role, hand) then
            local st = P.Stats(c.id)
            local e = { c = c, st = st, pts = st and Points(st, role.w) or 0 }
            if not st or not next(st) then known = false end
            e.need = math.ceil(P.Uses(c) / (c.u or 1))
            e.each = P.BuyPrice(c.id)
            e.cost = e.each and e.each * e.need
            out[#out + 1] = e
        end
    end
    -- without the game's text: rough amounts (only for the order)
    if not known then
        for _, e in ipairs(out) do
            local best = 0
            for tag in pairs(e.c.t) do
                local w = (tag == "sharp" or tag == "blunt" or tag == "phys") and 1 or tag == "spelloil" and role.w.sp
                    or tag == "manaoil" and role.w.mana or (tag == "school" or tag == "flask" or tag == "potion") and 1 or role.w[tag]
                best = math.max(best, w or 0)
            end
            e.guess = best * e.c.g
        end
    end
    local function Key(e) return e.guess or e.pts end
    table.sort(out, function(a, b)
        if Key(a) ~= Key(b) then return Key(a) > Key(b) end
        if (a.cost or math.huge) ~= (b.cost or math.huge) then return (a.cost or math.huge) < (b.cost or math.huge) end
        return a.c.id < b.c.id
    end)
    return out
end

-- Biggest stack of an item, nil while the client is still loading it
function P.Stack(id)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local n = info and select(8, info(id))
    if type(n) == "number" and n > 0 then return n end
    if not asked[-id] then
        asked[-id] = true
        pcall(function() Item:CreateFromItemID(id):ContinueOnItemLoad(function() if onLoaded then onLoaded() end end) end)
    end
end

local function RoundUp(n, stack) return stack and math.ceil(n / stack) * stack or n end

-- Every amount up to full stacks. Two weapons with the same stone share them.
-- Something better comes within SOON levels: then only what the play time needs
local SOON = 2
local function FullStacks(rows, level)
    local first = {}
    for _, row in ipairs(rows) do
        for _, e in ipairs(row.options) do
            e.plain = e.need
            row.soon = row.next ~= nil and not row.next.same and row.next.level - level <= SOON
            if not (row.soon and e == row.e) then e.need = RoundUp(e.need, P.Stack(e.c.id)) end
        end
        local other = row.active and first[row.e.c.id]
        if other then
            local sum = other.e.plain + row.e.plain
            if not row.soon then sum = RoundUp(sum, P.Stack(row.e.c.id)) end
            other.e.need = math.ceil(sum / 2)
            row.e.need = sum - other.e.need
        elseif row.active then first[row.e.c.id] = row end
    end
    for _, row in ipairs(rows) do
        for _, e in ipairs(row.options) do e.cost = e.each and e.each * e.need end
    end
end

-- Elixirs with 2% crit besides their stat: Mongoose, Grizzly (Owl and Whale
-- are not in the list). The crit of two elixirs does not add up, and elixirs
-- with two stats can replace two single ones. So there are several ways to
-- cover the same lines; the cheapest of the good ones is taken.
local CRIT = { [13452] = true, [250351] = true }
local GOOD = 0.85                       -- part of the best way's value that a cheaper one needs
local ALONE = { food = true, weapon = true, flask = true, potion = true }
local function HasCrit(e) return e.c.k == "elixir" and (CRIT[e.c.id] or e.st ~= nil and e.st.crit ~= nil) end

P.HasCrit = HasCrit

-- What an item is worth when the crit comes from another elixir or not
local function Worth(e, crit)
    local v = e.guess or e.pts
    if crit or not HasCrit(e) then return v end
    if e.guess then return v * (e.c.g - 2) / e.c.g end
    return v - (e.st and e.st.crit or 0) * (P.Role().w.crit or 0)
end

-- Does it raise two stats the role wants by default?
local function Double(e, wanted)
    local n = 0
    for tag in pairs(e.c.t) do if wanted[tag] then n = n + 1 end end
    return n > 1
end

-- The next level at which something better than the chosen item can be used:
-- { level, e, same = it is the same item, only stronger }; nil and true = there
-- is something better, but only above the limit
function P.NextUpgrade(row, level, taken)
    local most = ns.MaxLevel()
    if row.line == "camp" then
        for l = level + 1, most do
            for _, e in ipairs(P.CampBuffs(l)) do
                if e.c.id == row.e.c.id and e.pts > row.e.pts * 1.001 then return { level = l, e = e, same = true } end
            end
        end
        return nil
    elseif row.line == "fire" or row.line == "dummy" then return nil end
    -- the crit counts here unless another elixir on the list has it
    local function Key(e) return Worth(e, not taken.crit or taken.crit == row.line) end
    local limit, now, best, dear = P.Limit("buffLimit"), nil, nil, false
    local list = P.Options(row.line, most, row.hand or nil)
    for _, e in ipairs(list) do if e.c.id == row.e.c.id then now = Key(e) end end
    if not now then return nil end
    for _, e in ipairs(list) do
        if e.c.l > level and Key(e) > now * 1.001 then
            local free = true
            if row.line ~= "food" and row.line ~= "weapon" and row.line ~= "flask" and row.line ~= "potion" then
                -- it must not raise a stat that another row covers
                for tag in pairs(e.c.t) do if taken[tag] and taken[tag] ~= row.e.c.n then free = false end end
            end
            if free then
                if limit and e.cost and e.cost > limit then dear = true
                -- the first one you reach; of two at the same level the better one
                elseif not best or e.c.l < best.c.l then best = e end
            end
        end
    end
    if best then return { level = best.c.l, e = best } end
    return nil, dear
end

-- The whole list for a level: one row per buff line
--   { line, name, hand, on, e (chosen), options, picked, covered, tooDear }
function P.Consumables(level)
    local role, char, limit = P.Role(), P.Char(), P.Limit("buffLimit")
    local cache, wanted = {}, {}
    for _, l in ipairs(P.LINES) do
        local on = char.on[role.key .. ":" .. l[1]]
        if on == nil then on = role.lines[l[1]] == 1 end
        wanted[l[1]] = on and not ALONE[l[1]] or nil
    end
    local function Options(line, hand, i)       -- i: both weapons have a list of their own
        local key = line .. tostring(i or 1)
        cache[key] = cache[key] or P.Options(line, level, hand)
        return cache[key]
    end
    -- One way to cover the lines. crit: the line whose elixir may have it,
    -- double: the one elixir with two wanted stats that may be used
    local function Way(crit, double)
        local rows, taken, value, cost = {}, {}, 0, 0
    for _, l in ipairs(P.LINES) do
        local line = l[1]
        local default = role.lines[line]
        if default then
            local hands = { false }
            if line == "weapon" then
                hands = (role.key == "caster" or role.key == "healer") and { "oil" } or Hands()
            end
            for i, hand in ipairs(hands) do
                local options = Options(line, hand or nil, i)
                if #options > 0 then
                    local key = role.key .. ":" .. line .. (i > 1 and i or "")
                    local row = { key = key, line = line, hand = hand, name = l[2] .. (#hands > 1 and (i == 1 and " (main hand)" or " (off hand)") or ""), options = options }
                    row.on = char.on[key]
                    if row.on == nil then row.on = default == 1 end
                    row.covered = taken[line]
                    -- an item must not raise a stat that is already covered
                    local function Free(e)
                        if ALONE[line] then return true end
                        if e.c.id ~= double and Double(e, wanted) then return false end
                        for tag in pairs(e.c.t) do if taken[tag] then return false end end
                        return true
                    end
                    local priced = false
                    for _, e in ipairs(options) do if e.cost then priced = true end end
                    for _, e in ipairs(options) do
                        if char.pick[key] == e.c.id then row.e, row.picked = e, true end
                    end
                    if not row.e then
                        local most, price
                        for _, e in ipairs(options) do
                            if Free(e) and (e.cost or not priced) and not (limit and e.cost and e.cost > limit) then
                                local v, c = Worth(e, crit == line), e.cost or math.huge
                                if not most or v > most * 1.001 or v > most * 0.999 and c < price then row.e, most, price = e, v, c end
                            end
                        end
                    end
                    if not row.e then
                        row.e = options[1]
                        row.tooDear = not row.covered
                    end
                    row.active = row.on and not row.covered and not row.tooDear
                    if row.active and not ALONE[line] then
                        for tag in pairs(row.e.c.t) do taken[tag] = row.e.c.n end
                        local has = HasCrit(row.e)
                        value = value + Worth(row.e, has and not taken.crit)
                        cost = cost + (row.e.cost or 1e9)
                        if has then taken.crit = taken.crit or line end
                    end
                    rows[#rows + 1] = row
                end
            end
        end
    end
    return { rows = rows, taken = taken, value = value, cost = cost }
    end
    local ways, critLines, doubles = {}, { false }, { false }
    for _, l in ipairs(P.LINES) do
        if wanted[l[1]] then
            for _, e in ipairs(Options(l[1])) do
                if HasCrit(e) and critLines[#critLines] ~= l[1] then critLines[#critLines + 1] = l[1] end
                if Double(e, wanted) and doubles[#doubles] ~= e.c.id and not doubles[e.c.id] then
                    doubles[#doubles + 1], doubles[e.c.id] = e.c.id, true
                end
            end
        end
    end
    local top = 0
    for _, c in ipairs(critLines) do
        for _, d in ipairs(doubles) do
            local way = Way(c, d)
            ways[#ways + 1], top = way, math.max(top, way.value)
        end
    end
    local pick
    for _, way in ipairs(ways) do
        if way.value >= top * GOOD and (not pick or way.cost < pick.cost or way.cost == pick.cost and way.value > pick.value) then pick = way end
    end
    local rows, taken = pick.rows, pick.taken
    -- what your professions add: campfire, camp buff, Target Dummies
    for _, r in ipairs(P.ProfessionRows(level)) do
        local line, options = r[1], r[3]
        if #options > 0 then
            local key = role.key .. ":" .. line
            local row = { key = key, line = line, name = r[2], options = options, on = char.on[key], e = options[1] }
            if row.on == nil then row.on = r[4] end
            for _, e in ipairs(options) do if char.pick[key] == e.c.id then row.e, row.picked = e, true end end
            row.active = row.on
            rows[#rows + 1] = row
        end
    end
    if level < ns.MaxLevel() then
        for _, row in ipairs(rows) do row.next, row.nextDear = P.NextUpgrade(row, level, taken) end
    end
    if ns.db.prep.stacks then FullStacks(rows, level) end
    -- the same item twice (two weapons): what you have is shared
    local left = {}
    for _, row in ipairs(rows) do
        local id = row.e.c.id
        left[id] = left[id] or P.Have(id)
        row.have = math.min(left[id], row.e.need)
        row.missing = row.e.need - row.have
        if row.active then left[id] = left[id] - row.have end
    end
    return rows
end

-------------------------------------------------------------------------------
-- Enchants
-------------------------------------------------------------------------------
P.SETUPS = { "My gear", "Alt: two-hander", "Alt: one-hander + shield", "Alt: dual wield" }
local SLOTS = {
    { 16, "Main Hand" }, { 17, "Off Hand" }, { 18, "Ranged" }, { 2, "Neck", "neck" }, { 5, "Chest", "chest", true }, { 7, "Legs", nil, true },
    { 8, "Feet", "feet", true }, { 9, "Wrist", "wrist" }, { 10, "Hands", "hands", true }, { 15, "Back", "back" },
}
local TWOHAND = { [1] = true, [5] = true, [6] = true, [8] = true, [10] = true }
local GUNS = { [2] = true, [3] = true, [18] = true }

-- What can go on a slot: a set of kinds, item link, item level
local function Kinds(slot, setup)
    local id, kinds = slot[1], {}
    local alt = setup ~= P.SETUPS[1]
    local link = not alt and GetInventoryItemLink("player", id) or nil
    local class, sub, loc
    if link then _, _, _, loc, _, class, sub = C_Item.GetItemInfoInstant(link) end
    if id == 16 then
        kinds.weapon = true
        if alt then kinds.twohand = setup == P.SETUPS[2] or nil
        else kinds.twohand = class == 2 and TWOHAND[sub] or nil end
    elseif id == 17 then
        if alt then
            if setup == P.SETUPS[3] then kinds.shield = true elseif setup == P.SETUPS[4] then kinds.weapon = true end
        elseif class == 2 then kinds.weapon = true
        elseif loc == "INVTYPE_SHIELD" then kinds.shield = true
        elseif loc == "INVTYPE_HOLDABLE" then kinds.held = true end
    elseif id == 18 then
        if P.Role().key == "ranged" and (alt or class == 2 and GUNS[sub]) then kinds.ranged = true end
    else
        if slot[3] then kinds[slot[3]] = true end
        if slot[4] then kinds.kit = true end
    end
    return next(kinds) and kinds or nil, link
end

function P.MatCost(e)
    local sum, unknown = 0, false
    for i = 1, #e.m, 2 do
        local each = P.BuyPrice(e.m[i])
        if each then sum = sum + each * e.m[i + 1] else unknown = true end
    end
    return sum, unknown
end

-- One row per slot of the gear:
--   { slot, name, link, has (enchant on it), on, e, cost, unknown, options, picked, tooDear }
function P.Enchants(level)
    P.Load()
    local role, char, limit = P.Role(), P.Char(), P.Limit("enchLimit")
    local setup, class = ns.db.prep.setup, Class()
    local alt = setup ~= P.SETUPS[1]
    local rows = {}
    for _, slot in ipairs(SLOTS) do
        local kinds, link = Kinds(slot, setup)
        if kinds then
            local ilvl = link and C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link)
            local options = {}
            for _, e in ipairs(ns.ENCHANTS) do
                local fits = kinds[e.k] and (e.l or 0) <= level and (not e.from or e.from <= level)
                    and (not e.c or alt or e.c[class]) and not (ilvl and (e.il or 0) > ilvl)
                if fits then
                    local st = e.st or P.Stats(e.id)
                    if e.k == "ranged" and not e.st and st then st = { sd = st.sd or st.wd } end
                    local pts
                    if e.p then pts = e.p[role.key] else pts = st and Points(st, role.w, kinds.twohand) or 0 end
                    if e.up and level >= e.up[1] and (role.key == "str" or role.key == "agi") then pts = e.up[2] end
                    if pts and (pts > 0 or e.p) then
                        local cost, unknown = P.MatCost(e)
                        options[#options + 1] = { e = e, st = st, pts = pts, cost = cost, unknown = unknown,
                            text = e.e or P.Effect(st) }
                    end
                end
            end
            table.sort(options, function(a, b)
                if a.pts ~= b.pts then return a.pts > b.pts end
                if a.cost ~= b.cost then return a.cost < b.cost end
                return (a.e.s or a.e.id) < (b.e.s or b.e.id)
            end)
            if #options > 0 then
                local key = role.key .. ":" .. setup .. ":" .. slot[1]
                local row = { key = key, slot = slot[1], name = kinds.shield and "Shield" or slot[2], link = link, options = options }
                row.has = link and (link:match("item:%d+:(%d+)") or "0") ~= "0" or false
                for _, o in ipairs(options) do
                    if char.enchPick[key] == (o.e.s or o.e.id) then row.o, row.picked = o, true end
                end
                if not row.o then
                    for _, o in ipairs(options) do
                        if o.pts > 0 and not (limit and (o.unknown or o.cost > limit)) then row.o = o break end
                    end
                end
                if not row.o then row.o, row.tooDear = options[1], true end
                row.on = char.ench[key]
                if row.on == nil then row.on = (alt or link ~= nil) and not row.has end
                row.active = row.on and not row.tooDear
                rows[#rows + 1] = row
            end
        end
    end
    return rows
end

-------------------------------------------------------------------------------
-- Naowh's Shopping List
-------------------------------------------------------------------------------
-- want = { [item] = how many are missing }. The list never gets the same
-- things twice: it is only filled up to what is missing.
function P.Shop(want, names)
    local shop = Shop()
    if not shop then
        ns.Print("Naowh Forever's Shopping List is not available. You need:")
        for id, n in pairs(want) do print(("  %dx %s"):format(n, names[id] or ("item " .. id))) end
        return
    end
    local lines, there, vendor = 0, 0, {}
    for id, n in pairs(want) do
        if shop.BuyFromVendor and shop.BuyFromVendor(id) then
            vendor[#vendor + 1] = ("%dx %s"):format(n, names[id] or id)
        elseif shop.AddToQuantity then
            if shop.AddToQuantity(id, n) > 0 then lines = lines + 1 else there = there + 1 end
        else
            shop.AddItem(id, n)
            lines = lines + 1
        end
    end
    if lines > 0 then ns.Print(("%d lines added to Naowh's Shopping List."):format(lines)) end
    if there > 0 then ns.Print(("%d lines are on the Shopping List already."):format(there)) end
    if #vendor > 0 then ns.Print("Buy at a vendor: " .. table.concat(vendor, ", ")) end
    if lines + there + #vendor == 0 then ns.Print("Nothing to buy - you have it all.") end
end

function P.ShopConsumables(rows)
    local want, names = {}, {}
    for _, r in ipairs(rows) do
        local mats = r.e.c.mats
        if r.active and r.missing > 0 and mats and not r.e.bought then
            -- you make it yourself: the materials
            for i = 1, #mats, 2 do want[mats[i]] = (want[mats[i]] or 0) + r.missing * mats[i + 1]; names[mats[i]] = ns.CAMP_MATS[mats[i]] end
        elseif r.active and r.missing > 0 then
            want[r.e.c.id] = (want[r.e.c.id] or 0) + r.missing
            names[r.e.c.id] = r.e.c.n
        end
    end
    for id, n in pairs(want) do
        if ns.CAMP_MATS[id] then want[id] = n > P.Have(id) and n - P.Have(id) or nil end
    end
    P.Shop(want, names)
end

function P.EnchantMats(rows)
    local need = {}
    for _, r in ipairs(rows) do
        if r.active then
            local m = r.o.e.m
            for i = 1, #m, 2 do need[m[i]] = (need[m[i]] or 0) + m[i + 1] end
        end
    end
    return need
end

function P.ShopEnchants(rows)
    local want = {}
    for id, n in pairs(P.EnchantMats(rows)) do
        local missing = n - P.Have(id)
        if missing > 0 then want[id] = missing end
    end
    P.Shop(want, ns.MAT_NAMES)
end
