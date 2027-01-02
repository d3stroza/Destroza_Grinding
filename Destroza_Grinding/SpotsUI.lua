-- Destroza Grinding - Spots tab, laid out like the website: the list on the
-- left, the map in the middle, everything about the selected spot on the right.
local _, ns = ...
local W = ns.W

local U = {}
ns.SpotsUI = U

local LIST_W, SIDE_W, ROW_H = 306, 276, 44
local KNOB = "Interface\\AddOns\\Destroza_Grinding\\Media\\toggle-knob"
local viewLevel                 -- nil = your own level
local selected                  -- the spot shown on the right
local keep                      -- opened from elsewhere: shown even if the list lacks it
local fly                       -- the map goes to the selected spot

local function Hex()
    local r, g, b = W.Accent()
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function Select(s)
    selected, fly = s, true
end

-------------------------------------------------------------------------------
-- Tags of a spot: key, text, colour
-------------------------------------------------------------------------------
local TAGS = {
    { "melee", "Full melee", "7be59a" }, { "call", "Calls help", "7be59a" }, { "hyper", "Hyperspawn", "ffb070" }, { "fast", "Fast respawn", "ffdc55" },
    { "video", "Video", "ff8d86" }, { "tip", "Player tip", "ff8d86" }, { "cave", "Cave", "e0b080" }, { "gold", "Gold", "ffdc55" }, { "quiet", "Quiet", "7be59a" },
    { "group", "Elites - group", "ff8d86" }, { "slowed", "Slowed", "a9b5bb" },
    { "cloth", "Cloth", "c8c8c8" }, { "skin", "Skinning", "d0a880" }, { "ore", "Ore", "c9b0ff" }, { "approx", "Position approx.", "a9b5bb" },
}
local function Tags(spot)
    local out = {}
    if spot.custom then out[1] = { "Own spot", "a0a0ff" } end
    for _, t in ipairs(TAGS) do
        local has = spot.tags[t[1]]
        -- gold: what the loot tables say, or what was measured in the video
        if t[1] == "gold" and ns.Loot.Guess(spot) then has = ns.Loot.IsGood(spot) or has and spot.gph end
        local ore
        if t[1] == "ore" then has, ore = ns.Engine.Ore(spot) end
        if t[1] == "cave" then has = ns.Engine.IsCave(spot)
        elseif t[1] == "melee" then has = ns.Traits.Fight(spot).melee
        elseif t[1] == "call" then has = ns.Traits.Fight(spot).calls end
        if has then out[#out + 1] = { t[1] == "video" and spot.xph and "Video " .. ns.Session.FormatK(spot.xph) .. " XP/h" or ore and "Ore: " .. ore or t[2], t[3] } end
    end
    return out
end

-------------------------------------------------------------------------------
-- Points
-------------------------------------------------------------------------------
function ns.PointsHex(p)
    local r, g, b = ns.Atlas.PointsColor(p)
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function Short(xph)
    return xph >= 1000 and ("%.0fK"):format(xph / 1000) or ns.Session.FormatXP(xph)
end

-- XP an hour of a spot: yours in accent colour, "~" = estimate
function ns.XPText(p)
    if p.own and p.own.share >= 1 then return Hex() .. Short(p.xph) .. " XP/h|r" end
    return "~" .. Short(p.xph) .. " XP/h"
end

local function Percent(f) return ("%+d%%"):format(math.floor((f - 1) * 100 + 0.5)) end

-- Why a spot has its points: { text, value, indented }
local function Reasons(s, p)
    local out = {}
    local function Line(a, b, sub) out[#out + 1] = { a, b, sub } end
    Line("XP per kill at your level", ("%d"):format(p.xp + 0.5))
    if p.own then
        Line(("You measured here (%s)"):format(ns.Session.FormatTime(p.own.time)), ("%d kills/h"):format(p.own.kills + 0.5))
        if p.own.lasting < 0.995 then Line("more layer changes than an hour allows", Percent(p.own.lasting), true) end
    end
    if not p.own or p.own.share < 1 then
        local f = p.fight
        Line("Kills per hour", ("%d"):format(p.kills + 0.5))
        Line(p.aoe and "your pace at AoE spots" or "your pace", ("%d"):format(p.pace + 0.5), true)
        if p.clear < 0.995 then Line("slower against mobs above your level", Percent(p.clear), true)
        elseif p.clear > 1.005 then Line("faster against mobs below your level", Percent(p.clear), true) end
        if f.rangedF then
            if f.melee then Line("full melee", Percent(f.rangedF), true)
            elseif math.abs(f.rangedF - 1) >= 0.005 then
                Line((f.rangedF > 1 and "mostly melee (%d%% ranged)" or "ranged attackers (%d%% of the mobs)"):format(f.ranged * 100 + 0.5), Percent(f.rangedF), true)
            end
            if f.healF < 0.995 then Line("mobs that heal", Percent(f.healF), true) end
            if math.abs(f.toughF - 1) >= 0.005 then Line(f.toughF > 1 and "little health and armor" or "much health and armor", Percent(f.toughF), true) end
            if f.callF > 1.005 then Line("mobs call others for help", Percent(f.callF), true) end
            if f.way and math.abs(f.wayF - 1) >= 0.005 then Line((f.wayF > 1 and "dense: %d yards to the next mob" or "scattered: %d yards to the next mob"):format(f.way), Percent(f.wayF), true) end
        end
        Line("the camp has at most", p.full and "enough (250+)" or ("%d"):format(p.supply + 0.5), true)
        if p.layered >= 1 then Line(("of these by %d layer changes"):format(ns.Engine.Layers()), ("+%d"):format(p.layered + 0.5), true) end
    end
    Line(p.own and "XP per hour" or "XP per hour (estimate)", ns.Session.FormatXP(p.xph))
    if p.own and p.own.share < 1 then Line("your measurement counts so far", ("%d%%"):format(p.own.share * 100), true) end
    if p.ease < 0.975 then
        Line(p.high > 0 and ("Effort: %d%% of the mobs are 3+ levels above you"):format(p.high * 100 + 0.5)
            or p.above > 0 and ("Effort: %d%% of the mobs are 2 levels above you"):format(p.above * 100 + 0.5) or "Effort: mobs above your level", Percent(p.ease))
    end
    if p.cave > 1.005 then Line("Cave", Percent(p.cave)) end
    if math.abs(p.bonus / p.cave - 1) >= 0.005 then
        Line("Own spot", Percent(p.bonus / p.cave))
    end
    if p.quests > 0 then Line(("%d open quest%s here"):format(p.quests, p.quests == 1 and "" or "s"), "not counted") end
    return out
end

local function PointsTip(owner, e, s)
    local p, tt = e and e.parts, GameTooltip
    tt:SetOwner(owner, "ANCHOR_RIGHT")
    if not p then       -- a favorite or a search hit for another level
        tt:AddLine(s.name, 1, 1, 1)
        tt:AddLine(s.avg > (viewLevel or ns.Level()) and ("For later: good from level %d."):format(ns.Engine.StartLevel(s))
            or "Its mobs give no XP at this level any more.", 0.8, 0.8, 0.8, true)
        tt:Show()
        return
    end
    tt:AddLine(("%s - %d points"):format(s.name, e.points), 1, 1, 1)
    tt:AddLine("Compared with the best spot in this list (100).", 0.7, 0.7, 0.7)
    local _, fit, hex = ns.Engine.Fit(s, viewLevel or ns.Level())
    tt:AddLine("|cff" .. hex .. fit .. "|r")
    tt:AddLine(" ")
    for _, l in ipairs(Reasons(s, p)) do tt:AddDoubleLine((l[3] and "   " or "") .. l[1], l[2], 0.8, 0.8, 0.8, 1, 1, 1) end
    local bad = ns.Traits.Lines(s)
    if #bad > 0 then
        tt:AddLine(" ")
        for _, l in ipairs(bad) do tt:AddLine(l, 0.9, 0.9, 0.9, true) end
    end
    tt:AddLine(" ")
    tt:AddLine("Double-click: go there.  Right-click: favorite, route, cave, hide", 0.7, 0.7, 0.7)
    tt:Show()
end

function ns.SpotMenu(s, level)
    local stop = ns.Route.Has(s.id)
    ns.PrepUI.OpenMenu(s.name, {
        { text = ns.db.favs[s.id] and "Remove from favorites" or "Add to favorites", click = function() ns.ToggleFavorite(s) end },
        stop and { text = ("Take off the route (from level %d)"):format(stop.from), click = function() ns.Route.Remove(s.id) end }
            or { text = "Add to route", click = function() ns.Route.Add(s, level) end },
        { text = "Go there", click = function() ns.Go(s) end },
        { text = ns.Engine.IsCave(s) and "Not a cave" or "Mark as cave", click = function() ns.Engine.SetCave(s, not ns.Engine.IsCave(s)) end },
        { text = "Hide this spot", click = function() ns.Ignore(s) end },
    }, 230)
end

-------------------------------------------------------------------------------
-- Small parts
-------------------------------------------------------------------------------
-- Puts frames side by side and starts a new line at the edge. Returns the height.
local function Flow(list, parent, x, y, width, gap, rowH)
    local cx, cy = 0, 0
    for _, f in ipairs(list) do
        local fw = f:GetWidth()
        if cx > 0 and cx + fw > width then cx, cy = 0, cy + rowH end
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", parent, "TOPLEFT", x + cx, y - cy)
        cx = cx + fw + gap
    end
    return #list > 0 and cy + rowH or 0
end

-- An on/off button as wide as its text
-- color: when it is on, else the accent color
local function Chip(parent, label, get, set, tip, color)
    local b = W.Button(parent, label, 40, 20, function()
        set(not get())
        selected = nil
        ns.Refresh()
    end, tip)
    b:SetWidth(math.ceil(b.text:GetStringWidth()) + 14)
    function b:Paint()
        local on = get()
        local r, g, bl = W.Accent()
        if color then r, g, bl = color[1], color[2], color[3] end
        W.SetBorder(self, on and r or 1, on and g or 1, on and bl or 1, on and 0.8 or 0.13)
        if on then self._bg:SetColorTexture(r * 0.2, g * 0.2, bl * 0.2, 0.9) else self._bg:SetColorTexture(0.03, 0.025, 0.02, 0.6) end
        if on and color then self.text:SetTextColor(r * 0.6 + 0.4, g * 0.6 + 0.4, bl * 0.6 + 0.4, 1)
        else self.text:SetTextColor(1, 1, 1, on and 1 or color and 0.35 or 0.6) end
    end
    b:SetScript("OnLeave", function(self) GameTooltip_Hide(); self:Paint() end)
    return b
end

-------------------------------------------------------------------------------
-- The list on the left
-------------------------------------------------------------------------------
-- key, text, tip
local ONLY = {
    { "Skinning", "skin", "Only camps of beasts you can skin. Together with Mining or Cave: camps that fit one of them." },
    { "Mining", "mine", "Only camps with ore veins: at least 4 places inside the area where one can appear. Not all of them have a vein at the same time." },
    { "Cave", "cave", "Only camps in caves, mines and dens. A right-click on a spot adds or removes the cave mark." },
}
local ALSO = {
    { "+ 3 levels above", "high", "Also show camps with mobs 3 or more levels above you. Normally they are left out of the list and of suggested routes: slow fights, many breaks." },
    { "+ Elites", "group", "Also show camps of elites. These are for groups." },
}
local GREEN, RED = { 0.3, 0.85, 0.45 }, { 0.95, 0.35, 0.3 }

local function MakeRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H - 4)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("RIGHT", -8, 0)
    W.Skin(row, 0.01, 0, 0, 0, 0)
    row.stripe = row:CreateTexture(nil, "ARTWORK")      -- marks the active spot
    row.stripe:SetPoint("TOPLEFT")
    row.stripe:SetPoint("BOTTOMLEFT")
    row.stripe:SetWidth(3)
    row.points = W.Text(row, 16, 1)
    row.points:SetPoint("LEFT", 2, 0)
    row.points:SetWidth(38)
    row.points:SetJustifyH("CENTER")
    row.lv = W.Text(row, 12, 0.95)
    row.lv:SetPoint("TOPRIGHT", -8, -6)
    row.lv:SetJustifyH("RIGHT")
    row.right = W.Text(row, 10, 0.6)
    row.right:SetPoint("BOTTOMRIGHT", -8, 6)
    row.right:SetJustifyH("RIGHT")
    row.bad = W.Text(row, 11, 1)           -- icons of annoying mobs
    row.bad:SetPoint("TOPRIGHT", -52, -5)
    row.bad:SetJustifyH("RIGHT")
    row.name = W.Text(row, 12, 1)
    row.name:SetPoint("TOPLEFT", 46, -6)
    row.name:SetPoint("RIGHT", row.bad, "LEFT", -4, 0)
    row.sub = W.Text(row, 10, 0.55)
    row.sub:SetPoint("BOTTOMLEFT", 46, 6)
    row.sub:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    function row:Paint(hover)
        local on = self.spot == selected
        local r, g, b = W.Accent()
        local active = self.spot and self.spot.id == ns.cdb.active
        self.stripe:SetShown(active)
        self.stripe:SetColorTexture(r, g, b, 1)
        if active then self._bg:SetColorTexture(r, g, b, (on or hover) and 0.2 or 0.13)
        else self._bg:SetColorTexture(1, 1, 1, on and 0.06 or hover and 0.05 or 0) end
        W.SetBorder(self, on and r or 1, on and g or 1, on and b or 1, on and 0.9 or 0)
    end
    row:SetScript("OnEnter", function(self) self:Paint(true); PointsTip(self, self.entry, self.spot) end)
    row:SetScript("OnLeave", function(self) self:Paint(); GameTooltip_Hide() end)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then GameTooltip_Hide(); ns.SpotMenu(self.spot, viewLevel) else Select(self.spot); ns.RefreshWindow() end
    end)
    row:SetScript("OnDoubleClick", function(self, button) if button ~= "RightButton" then ns.Go(self.spot) end end)
    return row
end

local function BuildList(page, height)
    local L = { rows = {}, typed = "" }
    local side = CreateFrame("Frame", nil, page)
    side:SetPoint("TOPLEFT")
    side:SetSize(LIST_W, height)
    local inner = LIST_W - 28

    -- level and faction
    local lvLabel = W.Text(side, 12, 0.6)
    lvLabel:SetPoint("TOPLEFT", 14, -16)
    lvLabel:SetText("Level")
    local function Step(n)
        viewLevel = math.max(ns.MIN_LEVEL, math.min(ns.MaxLevel() - 1, (viewLevel or ns.Level()) + n))
        if viewLevel == ns.Level() then viewLevel = nil end
        selected = nil
        page:Refresh()
    end
    local minus = W.Button(side, "-", 24, 22, function() Step(-1) end, "Look at a lower level.")
    minus:SetPoint("TOPLEFT", 52, -11)
    L.lv = W.Text(side, 18, 1)
    L.lv:SetPoint("LEFT", minus, "RIGHT", 0, 0)
    L.lv:SetWidth(40)
    L.lv:SetJustifyH("CENTER")
    local plus = W.Button(side, "+", 24, 22, function() Step(1) end, "Plan ahead: what comes at the next levels?")
    plus:SetPoint("LEFT", minus, "RIGHT", 40, 0)
    L.who = W.Button(side, "Horde", 64, 22, function() selected = nil; ns.SwitchSide() end, "Click to look at the spots of the other faction, to plan for another character.")
    L.who:SetPoint("TOPRIGHT", -14, -11)
    L.mine = W.Button(side, "My level", 62, 22, function() viewLevel, selected, ns.viewSide = nil, nil, nil; page:Refresh() end,
        "Back to your own level and faction. The list then follows your level-ups by itself.")
    L.mine:SetPoint("RIGHT", L.who, "LEFT", -4, 0)

    -- search
    local search = W.Input(side, inner, 24)
    search:SetPoint("TOPLEFT", 14, -42)
    search:SetTextInsets(7, 24, 0, 0)
    local hint = W.Text(search, 11, 0.4)
    hint:SetPoint("LEFT", 8, 0)
    hint:SetText("Search: spot, mob or zone")
    local clear = CreateFrame("Button", nil, search)
    clear:SetSize(22, 22)
    clear:SetPoint("RIGHT")
    clear.text = W.Text(clear, 12, 0.6)
    clear.text:SetPoint("CENTER")
    clear.text:SetText("x")
    clear:SetScript("OnClick", function() search:SetText(""); search:ClearFocus() end)
    clear:Hide()
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        clear:SetShown(text ~= "")
        if text == L.typed then return end
        L.typed, selected = text, nil
        page:Refresh()
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    W.Tip(search, "Search", "Finds spots by name, mob or zone, for all levels and whatever the filters say. Escape clears it.")

    -- filters: folded away until needed
    local fold = CreateFrame("Button", nil, side)
    fold:SetSize(inner, 20)
    fold:SetPoint("TOPLEFT", 14, -72)
    fold.text = W.Text(fold, 11, 0.75)
    fold.text:SetPoint("LEFT")
    fold:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1, 1) end)
    fold:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1, 0.75) end)
    fold:SetScript("OnClick", function() ns.db.showFilters = not ns.db.showFilters; page:Refresh() end)
    local box = CreateFrame("Frame", nil, side)
    box:SetPoint("TOPLEFT", 14, -94)
    box:SetWidth(inner)
    local chips, y = {}, 0
    local function Group(title, list, get, set, color)
        local head, row = W.Text(box, 10, 0.5), {}
        head:SetPoint("TOPLEFT", 0, y)
        head:SetText(title)
        for _, f in ipairs(list) do
            row[#row + 1] = Chip(box, f[1], function() return get(f[2]) end, function(v) set(f[2], v) end, f[3], color)
            chips[#chips + 1] = row[#row]
        end
        y = y - 16 - Flow(row, box, 0, y - 16, inner, 4, 24) - 4
    end
    local function Filter(key) return ns.db.filters[key] end
    local function SetFilter(key, v) ns.db.filters[key] = v end
    local function SetBonus(key, v)
        ns.db.bonus = ns.db.bonus or {}
        ns.db.bonus[key] = v
    end
    local plus, minus_ = {}, {}
    for _, f in ipairs(ns.Engine.BONUS) do
        local t = f[4] and plus or minus_
        t[#t + 1] = { f[1], f[2], f[3] .. "\n\nGrey: does not count. Where you measured yourself, your own value counts instead." }
    end
    Group("Show only", ONLY, Filter, SetFilter)
    Group("Also show", ALSO, Filter, SetFilter)
    Group("Bonus for the points", plus, ns.Engine.Counts, SetBonus, GREEN)
    Group("Penalty for the points", minus_, ns.Engine.Counts, SetBonus, RED)
    box:SetHeight(-y)

    -- number of spots and order
    L.count = W.Text(side, 11, 0.55)
    L.sort = W.Dropdown(side, 110, function() return { "Best", "Gold", "Nearest", "Favorites" } end,
        function() return ns.db.filters.fav and "Favorites" or ns.db.sort end,
        function(v)
            ns.db.filters.fav = v == "Favorites"
            if v ~= "Favorites" then ns.db.sort = v end
            selected = nil
            ns.Refresh()
        end)
    W.Tip(L.sort, "Sort the list", "Best: XP for your level (points).\nGold: estimated gold an hour from the mobs' loot, among spots that still give decent XP.\nNearest: distance to you.\nFavorites: only the spots you marked with the star, also those for other levels.")

    local holder = CreateFrame("Frame", nil, side)
    holder:SetPoint("BOTTOMLEFT", 10, 10)
    holder:SetWidth(LIST_W - 16)
    local content = W.ScrollPage(holder)
    L.empty = W.Text(holder, 12, 0.6)
    L.empty:SetPoint("TOPLEFT", 6, -20)
    L.empty:SetWidth(LIST_W - 50)
    L.empty:SetWordWrap(true)

    function L:Refresh(list, level)
        self.lv:SetText(tostring(level))
        self.who.text:SetText(ns.SideText())
        self.mine:SetAlpha((viewLevel or ns.viewSide) and 1 or 0.4)
        self.sort:Update()
        local on, off = 0, 0
        for _, b in ipairs(chips) do b:Paint() end
        for _, t in ipairs({ ONLY, ALSO }) do for _, f in ipairs(t) do if ns.db.filters[f[2]] then on = on + 1 end end end
        for _, f in ipairs(ns.Engine.BONUS) do if not ns.Engine.Counts(f[2]) then off = off + 1 end end
        local open = ns.db.showFilters
        fold.text:SetText((open and "-" or "+") .. "  Filters and bonus" .. (on + off > 0 and ("   %s%d changed|r"):format(Hex(), on + off) or ""))
        box:SetShown(open)
        local top = open and -94 - box:GetHeight() - 8 or -96
        self.count:ClearAllPoints()
        self.count:SetPoint("TOPLEFT", 14, top - 5)
        self.count:SetText(#list == 1 and "1 spot" or #list .. " spots")
        self.sort:ClearAllPoints()
        self.sort:SetPoint("TOPRIGHT", -14, top)
        holder:SetPoint("TOPLEFT", 10, top - 28)
        self.empty:SetShown(#list == 0)
        local hex = Hex()
        for i, e in ipairs(list) do
            local row, s = self.rows[i], e.spot
            if not row then row = MakeRow(content, i); self.rows[i] = row end
            row.spot, row.entry = s, e
            row.points:SetText(e.parts and ns.PointsHex(e.points) .. e.points .. "|r" or "|cff888888-|r")
            row.bad:SetText((ns.db.favs[s.id] and "|TInterface\\AddOns\\Destroza_Grinding\\Media\\star:12:12:0:0:32:32:0:32:0:32:255:210:0|t " or "") .. (ns.Traits.Annoying(s) or ""))
            row.name:SetText(s.name)
            row.lv:SetText(s.lo == s.hi and tostring(s.lo) or ("%d-%d"):format(s.lo, s.hi))
            local stop = ns.Route.Has(s.id)
            local quests, open = e.parts and e.parts.quests or 0, e.parts and e.parts.questsOpen or 0
            row.sub:SetText((s.id == ns.cdb.active and hex .. "Active|r  " or "") .. ns.ZoneName(s.map) .. (stop and ("  %sroute %d+|r"):format(hex, stop.from) or "")
                .. (open > 0 and ("  %s|cffffd200%d|r"):format(ns.Quests.TextIcon("open", 14), open) or "") .. (quests > open and ("  |cffaaaaaa%d in log|r"):format(quests - open) or ""))
            local guess = ns.db.sort == "Gold" and ns.Loot.Gold(s) or 0
            row.right:SetText(guess > 0 and "|cffffd200~|r" .. ns.Gold.Format(guess) .. "/h"
                or not e.parts and (s.avg > level and "from level " .. ns.Engine.StartLevel(s) or "no XP any more")
                or ns.db.sort == "Nearest" and (e.why == "other continent" and "overseas" or ns.FormatDistance(e.dist, e.why))
                or ns.XPText(e.parts))
            row:Paint()
            row:Show()
        end
        for i = #list + 1, #self.rows do self.rows[i]:Hide() end
        content:SetHeight(math.max(1, #list * ROW_H))
        holder.ScrollPaint()
    end
    return L
end

-------------------------------------------------------------------------------
-- The details on the right
-------------------------------------------------------------------------------
local function BuildDetail(page, height, map)
    local D = {}
    local side = CreateFrame("Frame", nil, page)
    side:SetPoint("TOPRIGHT")
    side:SetSize(SIDE_W, height)
    local width = SIDE_W - 32

    -- what never scrolls away
    local foot = CreateFrame("Frame", nil, side)
    foot:SetPoint("BOTTOMLEFT", 12, 10)
    foot:SetPoint("BOTTOMRIGHT", -12, 10)
    foot:SetHeight(22)
    D.onMap = W.Button(foot, "Map", 44, 22, function() if selected then ns.ShowOnMap(selected) end end,
        "Opens the world map at this spot, with its area.")
    D.onMap:SetPoint("LEFT")
    D.stop = W.Button(foot, "Stop", 44, 22, function() ns.Stop() end, "Ends the active spot and removes the waypoint.")
    D.stop:SetPoint("LEFT", D.onMap, "RIGHT", 4, 0)
    local add = W.Button(foot, "+ Save place", 86, 22, function()
        W.Dialog({ title = "Save this place as your own spot",
            text = "Target one of the mobs first: its level and name are taken over. The spot is then part of the list on all your characters.",
            input = "", ok = "Save",
            onOk = function(t) local s = ns.AddSpotHere(t); if s then Select(s); keep = s end; ns.RefreshWindow() end })
    end, "Found a good camp yourself? Save where you are standing.")
    add:SetPoint("RIGHT")
    D.del = W.Button(foot, "Delete", 50, 22, function()
        local s = selected
        if s and s.custom then
            W.Dialog({ title = "Delete your spot", text = ("Delete \"%s\"?"):format(s.name), ok = "Delete",
                onOk = function() selected = nil; ns.RemoveSpot(s) end })
        end
    end, "Deletes this spot of yours.")
    D.del:SetPoint("RIGHT", add, "LEFT", -4, 0)

    local holder = CreateFrame("Frame", nil, side)
    holder:SetPoint("TOPLEFT", 12, -10)
    holder:SetPoint("BOTTOMRIGHT", -6, 40)
    local c = W.ScrollPage(holder)

    local function Para(size, alpha)
        local t = W.Text(c, size, alpha)
        t:SetWidth(width)
        t:SetWordWrap(true)
        t:SetJustifyV("TOP")
        if t.SetSpacing then t:SetSpacing(2) end
        return t
    end
    local function Head(text)
        local t = W.Text(c, 12, 1)
        t:SetText(text)
        return t
    end

    -- head
    local tile = CreateFrame("Frame", nil, c)
    tile:SetSize(44, 44)
    tile:SetPoint("TOPLEFT")
    W.Skin(tile, 1, 0, 0.1, 0.1, 0.1)
    tile.n = W.Text(tile, 18, 1)
    tile.n:SetPoint("CENTER", 0, 5)
    tile.l = W.Text(tile, 9, 0.6)
    tile.l:SetPoint("CENTER", 0, -14)
    tile.l:SetText("points")
    local name = W.Text(c, 14, 1)
    name:SetPoint("TOPLEFT", 52, 0)
    name:SetWidth(width - 52)
    local place = W.Text(c, 10, 0.6)
    place:SetPoint("TOPLEFT", 52, -18)
    place:SetWidth(width - 52)
    local fit = W.Text(c, 10, 1)
    fit:SetPoint("TOPLEFT", 52, -32)
    fit:SetWidth(width - 52)

    -- tags
    local chips = {}
    local function Tag(i)
        local f = chips[i]
        if not f then
            f = CreateFrame("Frame", nil, c)
            f:SetHeight(18)
            W.Skin(f, 1, 0, 0.1, 0.11, 0.12)
            f.text = W.Text(f, 10, 1)
            f.text:SetPoint("CENTER")
            chips[i] = f
        end
        return f
    end

    -- four values
    local facts = CreateFrame("Frame", nil, c)
    facts:SetSize(width, 44)
    W.Skin(facts, 1, 0.1, 0.09, 0.1, 0.105)
    local values = {}
    for i, label in ipairs({ "XP/h", "gold/h", "mobs", "respawn" }) do
        local t = { v = W.Text(facts, 13, 1), l = W.Text(facts, 10, 0.5) }
        t.v:SetPoint("TOP", facts, "TOPLEFT", (i - 0.5) * width / 4, -7)
        t.l:SetPoint("TOP", facts, "TOPLEFT", (i - 0.5) * width / 4, -26)
        t.l:SetText(label)
        if i > 1 then
            local line = facts:CreateTexture(nil, "ARTWORK")
            line:SetColorTexture(1, 1, 1, 0.1)
            line:SetSize(1, 44)
            line:SetPoint("TOPLEFT", (i - 1) * width / 4, 0)
        end
        values[i] = t
    end

    -- actions
    local acts = CreateFrame("Frame", nil, c)
    acts:SetSize(width, 26)
    local go = W.Button(acts, "Go there", width - 136, 26, function() if selected then ns.Go(selected) end end,
        "Makes it your active spot: waypoint, area on the minimap and the world map, and the small tracker with XP an hour.")
    go:SetPoint("LEFT")
    go.text:SetTextColor(1, 1, 1, 1)
    local function PaintGo(on)
        local r, g, b = W.Accent()
        go._bg:SetColorTexture(r * (on and 0.75 or 0.6), g * (on and 0.75 or 0.6), b * (on and 0.75 or 0.6), 1)
        W.SetBorder(go, r, g, b, 0.9)
    end
    go:HookScript("OnEnter", function() PaintGo(true) end)
    go:HookScript("OnLeave", function() PaintGo() end)
    local plan = W.Button(acts, "Add to route", 98, 26, function()
        if not selected then return end
        if ns.Route.Has(selected.id) then ns.Toggle("route") else ns.Route.Add(selected, viewLevel) end
    end, "Plans this spot for the level shown on the left, or for the first level it is good at. Change the level in the Route tab.")
    plan:SetPoint("LEFT", go, "RIGHT", 6, 0)
    local star = W.Button(acts, "", 26, 26, function() if selected then ns.ToggleFavorite(selected) end end)
    W.Tip(star, "Favorite", "Marks this spot for all your characters.")
    star:SetPoint("LEFT", plan, "RIGHT", 6, 0)
    star.tex = star:CreateTexture(nil, "ARTWORK")
    star.tex:SetSize(14, 14)
    star.tex:SetPoint("CENTER")
    star.tex:SetTexture("Interface\\AddOns\\Destroza_Grinding\\Media\\star")

    -- note
    local note = CreateFrame("Frame", nil, c)
    note:SetWidth(width)
    W.Skin(note, 1, 0, 0.19, 0.15, 0.06)
    note.text = W.Text(note, 11, 1)
    note.text:SetTextColor(1, 0.89, 0.6, 1)
    note.text:SetPoint("TOPLEFT", 10, -8)
    note.text:SetWidth(width - 20)
    note.text:SetWordWrap(true)
    if note.text.SetSpacing then note.text:SetSpacing(2) end

    -- mobs: a small model per line, big beside the panel while the mouse is on it
    local mobHead = Head("Mobs")
    local faces, FACE = {}, 36
    local function Model(parent)
        local ok, model = pcall(CreateFrame, "PlayerModel", nil, parent)
        if not ok or not model then return end
        model:SetPoint("TOPLEFT", 1, -1)
        model:SetPoint("BOTTOMRIGHT", -1, 1)
        model:EnableMouse(false)
        return model
    end
    local function ShowMob(model, id, portrait)
        local info, done = id and ns.MOB_INFO[id], false
        model:ClearModel()
        if info and info[3] and model.SetDisplayInfo then done = pcall(model.SetDisplayInfo, model, info[3])
        elseif id and model.SetCreature then done = pcall(model.SetCreature, model, id) end
        model:SetShown(done)
        if done then
            if model.SetPortraitZoom then model:SetPortraitZoom(portrait and 0.9 or 0) end
            if model.SetCamDistanceScale then model:SetCamDistanceScale(portrait and 1 or 0.8) end
            model:SetFacing(-0.45)
        end
        return done
    end
    local big = CreateFrame("Frame", nil, side)
    big:SetSize(190, 190)
    big:SetFrameLevel(side:GetFrameLevel() + 60)
    W.Skin(big, 1, 0.25, 0.1, 0.11, 0.12)
    big.model = Model(big)
    big:Hide()
    local turn = 0
    big:SetScript("OnUpdate", function(self, dt) turn = turn + dt * 0.9; if self.model then self.model:SetFacing(turn) end end)
    local function Face(i)
        local f = faces[i]
        if f then return f end
        f = CreateFrame("Frame", nil, c)
        f:SetSize(width, FACE)
        f:EnableMouse(true)
        f.back = CreateFrame("Frame", nil, f)
        f.back:SetPoint("TOPLEFT")
        f.back:SetSize(FACE, FACE)
        W.Skin(f.back, 1, 0.1, 0.16, 0.18, 0.19)
        f.none = W.Text(f.back, 16, 0.25)
        f.none:SetPoint("CENTER")
        f.none:SetText("?")
        f.model = Model(f.back)
        f.dot = f:CreateTexture(nil, "OVERLAY")
        f.dot:SetTexture(KNOB)
        f.dot:SetSize(8, 8)
        f.dot:SetPoint("TOPLEFT", FACE + 8, -7)
        local color = ns.Atlas.COLORS[(i - 1) % #ns.Atlas.COLORS + 1]
        f.dot:SetVertexColor(color[1], color[2], color[3], 1)
        f.share = W.Text(f, 11, 0.6)
        f.share:SetPoint("RIGHT")
        f.share:SetJustifyH("RIGHT")
        f.name = W.Text(f, 11, 1)
        f.name:SetPoint("TOPLEFT", FACE + 20, -5)
        f.name:SetWidth(width - FACE - 20 - 36)
        f.sub = W.Text(f, 10, 0.5)
        f.sub:SetPoint("TOPLEFT", FACE + 20, -20)
        f:SetScript("OnEnter", function(self)
            big:ClearAllPoints()
            big:SetPoint("TOPRIGHT", self, "TOPLEFT", -18, 0)
            big:Show()
            turn = -0.45
            if not (big.model and ShowMob(big.model, self.id)) then big:Hide() end
        end)
        f:SetScript("OnLeave", function() big:Hide() end)
        f:SetScript("OnHide", function(self)
            big:Hide()
            self.shownMob = nil         -- hidden models forget their mob: set again next time
        end)
        faces[i] = f
        return f
    end

    local fightHead, fight = Head("How they fight"), Para(11, 0.85)
    local mineHead, mine = Head("You"), Para(11, 0.85)

    -- loot
    local lootHead = Head("")
    local loot = {}
    local function LootRow(i)
        local row = loot[i]
        if row then return row end
        row = CreateFrame("Frame", nil, c)
        row:SetSize(width, 23)
        row:EnableMouse(true)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT", 0, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.gold = W.Text(row, 11, 1)
        row.gold:SetPoint("RIGHT")
        row.gold:SetJustifyH("RIGHT")
        row.rate = W.Text(row, 11, 0.5)
        row.rate:SetPoint("RIGHT", -62, 0)
        row.rate:SetJustifyH("RIGHT")
        row.name = W.Text(row, 11, 1)
        row.name:SetPoint("LEFT", 28, 0)
        row.name:SetPoint("RIGHT", row.rate, "LEFT", -6, 0)
        local line = row:CreateTexture(nil, "BACKGROUND")
        line:SetColorTexture(1, 1, 1, 0.07)
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetHeight(1)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if not (GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, self.item)) then GameTooltip:AddLine(self.itemName, 1, 1, 1) end
            GameTooltip:AddLine(self.source, 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        loot[i] = row
        return row
    end
    local lootNote = Para(10, 0.55)

    local questHead = Head("Quests for these mobs")
    local questRows = {}

    -- the sum behind the points, folded
    local why = CreateFrame("Button", nil, c)
    why:SetSize(width, 20)
    why.text = W.Text(why, 12, 1)
    why.text:SetPoint("LEFT")
    why:SetScript("OnClick", function() D.open = not D.open; D:Refresh() end)
    why:SetScript("OnEnter", function(self) self.text:SetTextColor(W.Accent()) end)
    why:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1, 1) end)
    local sums = {}
    local flight = Para(11, 0.6)

    local shown
    function D:Refresh(e, level)
        if level then self.e, self.level = e, level end
        e, level = self.e, self.level
        local s = selected
        holder:SetShown(s ~= nil)
        self.onMap:SetShown(s ~= nil)
        self.del:SetShown(s ~= nil and s.custom == true)
        self.stop:SetShown(ns.cdb.active ~= nil)
        if not s then return end
        local p = e and e.parts
        if not p then local _; _, p = ns.Engine.Score(s, level) end
        local y = -54
        -- puts something at the next free place
        local function Put(f, h, x)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", c, "TOPLEFT", x or 0, y)
            f:Show()
            y = y - h
        end

        local r, g, b = ns.Atlas.PointsColor(e and e.parts and e.points or 0)
        tile._bg:SetColorTexture(r * 0.2, g * 0.2, b * 0.2, 1)
        tile.n:SetText(e and e.parts and e.points or "-")
        tile.n:SetTextColor(r, g, b, 1)
        name:SetText(s.name)
        self:Place()
        local _, text, hex = ns.Engine.Fit(s, level)
        if not p then text = s.avg < level and "No XP any more" or "Too high - good from level " .. ns.Engine.StartLevel(s) end
        fit:SetText("|cff" .. hex .. text .. "|r")

        local tags = Tags(s)
        local list = {}
        for i, t in ipairs(tags) do
            local f = Tag(i)
            f.text:SetText("|cff" .. t[2] .. t[1] .. "|r")
            f:SetWidth(math.ceil(f.text:GetStringWidth()) + 14)
            f:Show()
            list[i] = f
        end
        for i = #tags + 1, #chips do chips[i]:Hide() end
        y = y - Flow(list, c, 0, y, width, 5, 22) - 6

        local guess = ns.Loot.Guess(s)
        values[1].v:SetText(p and (p.own and p.own.share >= 1 and Hex() .. Short(p.xph) .. "|r" or "~" .. Short(p.xph)) or "-")
        values[2].v:SetText(guess and ns.Gold.Format(guess.gold - guess.lucky) or s.gph and ns.Gold.Format(s.gph) or "-")
        local there = ns.Engine.Camp(s)
        values[3].v:SetText(there > 0 and tostring(there) or "-")
        values[4].v:SetText(s.resp > 0 and (s.resp >= 60 and ("%.1f min"):format(s.resp / 60):gsub("%.0 ", " ") or s.resp .. " s") or "-")
        Put(facts, 54)
        Put(acts, 36)
        PaintGo()
        local stop = ns.Route.Has(s.id)
        plan.text:SetText(stop and ("Route: %d+"):format(stop.from) or "Add to route")
        local fav = ns.db.favs[s.id]
        star.tex:SetVertexColor(1, fav and 0.82 or 1, fav and 0 or 1, fav and 1 or 0.5)

        local video
        if s.xph or s.gph then
            local got = {}
            if s.xph then got[1] = ns.Session.FormatK(s.xph) .. " XP" end
            if s.gph then got[#got + 1] = ns.Gold.Format(s.gph) end
            video = ("Video: Corealis made %s an hour here at level %s."):format(table.concat(got, " and "),
                s.at[1] == s.at[2] and s.at[1] or s.at[1] .. "-" .. s.at[2])
        end
        if s.note or video then
            note.text:SetText((video and video .. (s.note and "\n" or "") or "") .. (s.note or ""))
            local h = note.text:GetStringHeight() + 16
            note:SetHeight(h)
            Put(note, h + 12)
        else
            note:Hide()
        end

        -- mobs
        mobHead:SetShown(#s.mobs > 0)
        local many = math.min(#s.mobs, 8)
        if many > 0 then
            Put(mobHead, 20)
            local mix, sum = ns.CAMP_MIX[s.id], 0
            for i in ipairs(s.ids or {}) do sum = sum + (mix and mix[i] or 1) end
            for i = 1, many do
                local f, id = Face(i), s.ids and s.ids[i]
                local info = id and ns.MOB_INFO[id]
                local part = id and sum > 0 and (mix and mix[i] or 1) / sum
                f.id = id
                f.name:SetText(s.mobs[i])
                f.dot:SetShown(ns.SPAWNS[s.id] ~= nil)
                local lv = info and (info[1] == info[2] and tostring(info[1]) or info[1] .. "-" .. info[2])
                f.sub:SetText(lv and "Level " .. lv or "")
                f.share:SetText(part and #s.mobs > 1 and ("%d%%"):format(part * 100 + 0.5) or "")
                if f.model and f.shownMob ~= (id or 0) then
                    f.shownMob = id or 0
                    ShowMob(f.model, id, true)
                end
                Put(f, FACE + 4)
            end
            y = y - 8
        end
        for i = many + 1, #faces do faces[i]:Hide() end

        local lines = {}                -- what hardly matters for you is only in the tooltip of the list
        for _, l in ipairs(ns.Traits.Lines(s)) do if not l:find("Hardly matters", 1, true) and not l:find("Harmless here", 1, true) then lines[#lines + 1] = l end end
        fightHead:SetShown(#lines > 0)
        fight:SetShown(#lines > 0)
        if #lines > 0 then
            fight:SetText(table.concat(lines, "\n"))
            Put(fightHead, 18)
            Put(fight, fight:GetStringHeight() + 14)
        end

        -- your own values
        local own = {}
        local rate, kills, at, left = ns.Session.SpotRate(s)
        if rate then
            own[1] = ("%s%s XP/h|r measured here (%d kills/h, level %d, without rested bonus)"):format(Hex(),
                ns.Session.FormatXP(rate), math.floor(kills + 0.5), at or 0)
            if p and p.own and math.abs(p.own.xph / rate - 1) > 0.03 then
                own[#own + 1] = ("At level %d that is about |cffffffff%s XP/h|r."):format(level, ns.Session.FormatXP(p.own.xph))
            end
        end
        -- level by level, as soon as there is something to compare
        local each = {}
        for _, m in ipairs(rate and ns.Session.Parts(ns.cdb.stats[s.id]) or {}) do if m.time >= 600 then each[#each + 1] = m end end
        if #each > 1 then
            table.sort(each, function(a, b) return a.level < b.level end)
            for _, m in ipairs(each) do
                own[#own + 1] = ("|cffaaaaaaLevel %d:|r %s XP/h, %d kills/h |cffaaaaaa(%s)|r"):format(m.level + 0.5,
                    ns.Session.FormatXP(m.xp / m.time * 3600), m.kills / m.time * 3600 + 0.5, ns.Session.FormatTime(m.time))
            end
        end
        if left then own[#own + 1] = ("|cffaaaaaaCounts for the points after 10 minutes at a steady pace, else after 30: %d more to go at most.|r"):format(left) end
        local per, layers = ns.Session.PerLayer(s)
        if per then own[#own + 1] = ("You found |cffffffff%d mobs|r per layer |cffaaaaaa(average of %d layer%s)|r"):format(per + 0.5, layers, layers == 1 and "" or "s") end
        local got = ns.Session.SpotGold(s)
        if got then
            own[#own + 1] = ("Your loot: |cffffffff%s|r an hour (%s)"):format(ns.Gold.Format(got),
                ns.db.gold.source == ns.Gold.VENDOR and "vendor prices" or "auction prices")
        end
        mineHead:SetShown(#own > 0)
        mine:SetShown(#own > 0)
        if #own > 0 then
            mine:SetText(table.concat(own, "\n"))
            Put(mineHead, 18)
            Put(mine, mine:GetStringHeight() + 14)
        end

        -- loot
        local n = 0
        lootHead:SetShown(guess ~= nil)
        lootNote:Hide()
        if guess then
            lootHead:SetText(("Loot  |cff808890at %d kills/h|r"):format(guess.kills + 0.5))
            Put(lootHead, 20)
            for _, l in ipairs(guess.top) do
                if n < 5 and l.share >= guess.gold * 0.02 then
                    n = n + 1
                    local row = LootRow(n)
                    row.item, row.itemName, row.source = l.id, l.name, l.auction and "Auction house price" or "Vendor price"
                    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(l.id) or 134400
                    row.icon:SetTexture(icon)
                    row.name:SetText(l.name)
                    local q = l.rate * 100
                    row.rate:SetText(q > 100 and ("%.1fx"):format(l.rate) or (q < 1 and "%.2f%%" or q < 10 and "%.1f%%" or "%.0f%%"):format(q))
                    row.gold:SetText(ns.Gold.Format(l.each))
                    Put(row, 23)
                end
            end
            if guess.lucky >= 5000 and guess.lucky >= guess.gold * 0.1 then
                lootNote:SetText(("Rare drops bring %s more an hour on average, but most hours bring none."):format(ns.Gold.Format(guess.lucky)))
                y = y - 6
                Put(lootNote, lootNote:GetStringHeight())
            end
            y = y - 14
        end
        for i = n + 1, #loot do loot[i]:Hide() end

        -- quests
        local quests = ns.Quests.ForSpot(s, level)
        questHead:SetShown(#quests > 0)
        if #quests > 0 then Put(questHead, 18) end
        for i, q in ipairs(quests) do
            local row = questRows[i]
            if not row then
                row = ns.Quests.Row(c, map)
                row:SetWidth(width)
                questRows[i] = row
            end
            row:Set(q)
            Put(row, ns.Quests.ROW_H)
        end
        for i = #quests + 1, #questRows do questRows[i]:Hide() end
        if #quests > 0 then y = y - 12 end

        -- how the points come about
        n = 0
        why:SetShown(p ~= nil)
        if p then
            why.text:SetText((self.open and "-" or "+") .. "  Why these points")
            Put(why, 22)
            if self.open then
                for _, l in ipairs(Reasons(s, p)) do
                    n = n + 1
                    local row = sums[n]
                    if not row then
                        row = { W.Text(c, 11, 1), W.Text(c, 11, 1) }
                        row[2]:SetJustifyH("RIGHT")
                        row[1]:SetWidth(width - 70)
                        sums[n] = row
                    end
                    row[1]:SetText(l[1])
                    row[1]:SetTextColor(1, 1, 1, l[3] and 0.5 or 0.85)
                    row[2]:SetText(l[2])
                    row[2]:ClearAllPoints()
                    row[2]:SetPoint("TOPRIGHT", c, "TOPLEFT", width, y)
                    row[2]:Show()
                    Put(row[1], 17, l[3] and 12 or 0)
                end
                y = y - 8
            end
        end
        for i = n + 1, #sums do sums[i][1]:Hide(); sums[i][2]:Hide() end

        local f, d = ns.Engine.Flight(s, ns.ViewSide())
        flight:SetText(f and ("Flight master: |cffffffff%s|r %.1f, %.1f%s"):format(f.name, f.x, f.y,
                d and (" (%s from the spot)"):format(d < 1000 and ("%d yd"):format(d) or ("%.1fk yd"):format(d / 1000)) or "")
            or not s.custom and s.map ~= 2548 and "No known flight master of your side in this zone." or "")
        Put(flight, flight:GetStringHeight() + 6)

        c:SetHeight(-y)
        if shown ~= s then shown = s; holder.scroll:SetVerticalScroll(0) end
        holder.ScrollPaint()
    end

    -- also every half second: you may be running there
    function D:Place()
        local s = selected
        if not s then return end
        place:SetText(("%s %.1f, %.1f   %s"):format(ns.ZoneName(s.map), s.x, s.y, ns.FormatDistance(ns.Distance(s))))
    end
    return D
end

-------------------------------------------------------------------------------
function U.Build(page, width, height)
    local list = BuildList(page, height)
    local atlas = ns.Atlas.Create(page, width - LIST_W - SIDE_W, height - 1)
    atlas:SetPoint("TOPLEFT", LIST_W, 0)
    atlas.onPick = function(s) Select(s); page:Refresh() end
    atlas.onHover = function(pin, e, s) PointsTip(pin, e, s) end
    local detail = BuildDetail(page, height, atlas)
    for _, x in ipairs({ LIST_W, width - SIDE_W }) do
        local line = page:CreateTexture(nil, "BORDER")
        line:SetColorTexture(1, 1, 1, 0.1)
        line:SetPoint("TOPLEFT", x, 0)
        line:SetPoint("BOTTOMLEFT", x, 1)
        line:SetWidth(1)
    end

    function page:Refresh()
        local level = viewLevel or ns.Level()
        local found = {}
        if level < ns.MIN_LEVEL then
            list.empty:SetText(("Do the first quests of your starting zone up to level %d. Grinding pays off after that - use + to look ahead."):format(ns.MIN_LEVEL))
        elseif level >= ns.MaxLevel() then
            list.empty:SetText("You are at the maximum level. Use - to look at the spots of lower levels.")
        else
            found = ns.Engine.Rank(level, ns.ViewSide(), list.typed)
            list.empty:SetText(list.typed:find("%w") and "No spot, mob or zone with this name." or ns.db.filters.fav and "No favorites with these filters. Mark a spot with the star on the right or a right-click."
                or "No spot fits these filters. Switch some off.")
        end
        local mine
        for i, e in ipairs(found) do
            e.rank = i
            if e.spot == selected then mine = e end
        end
        if not mine and not (selected and selected == keep) then
            mine = found[1]
            if selected ~= (mine and mine.spot) then fly = true end
            selected = mine and mine.spot
        end
        list:Refresh(found, level)
        detail:Refresh(mine or false, level)
        atlas:Set(found, selected, level, fly)
        fly = nil
    end

    -- quests taken or turned in while the window is open
    local pending
    page:SetScript("OnEvent", function()
        if pending then return end
        pending = true
        C_Timer.After(0.5, function() pending = nil; if page:IsVisible() then page:Refresh() end end)
    end)
    page:SetScript("OnShow", function(self) self:RegisterEvent("QUEST_LOG_UPDATE") end)
    page:SetScript("OnHide", function(self) self:UnregisterEvent("QUEST_LOG_UPDATE") end)

    -- your arrow on the map and the distance follow you while the window is open
    local wait = 0
    page:SetScript("OnUpdate", function(_, dt)
        wait = wait + dt
        if wait < 0.5 then return end
        wait = 0
        atlas:UpdateMe()
        detail:Place()
    end)
end

-- This spot, seen from this level
function U.Show(spot, level)
    viewLevel = level and level ~= ns.Level() and level or nil
    Select(spot)
    keep = spot
end
