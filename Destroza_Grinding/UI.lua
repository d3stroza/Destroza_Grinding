-- Destroza Grinding - main window (EllesmereUI look): Spots | Route | ... | Options | Profiles
local ADDON, ns = ...
local W = ns.W

local WIN_W, WIN_H = 940, 650
local LIST_W, ROW_H = 440, 46
local TABS = { { "spots", "Spots" }, { "route", "Route" }, { "consumables", "Consumables" }, { "enchants", "Enchants" }, { "options", "Options" }, { "profiles", "Profiles" } }

local frame
local pages, tabs = {}, {}
local viewLevel                 -- nil = your own level
local selected                  -- the spot shown on the right
local keep                      -- opened from the route: shown even if the list lacks it
local spotsPage

local function Hex()
    local r, g, b = W.Accent()
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function ShowPage()
    if not pages[ns.db.page] then ns.db.page = "spots" end
    local r, g, b = W.Accent()
    for key, p in pairs(pages) do
        local on = ns.db.page == key
        p:SetShown(on)
        tabs[key].text:SetTextColor(1, 1, 1, on and 1 or 0.6)
        tabs[key].under:SetColorTexture(r, g, b, 1)
        tabs[key].under:SetShown(on)
        if on and p.Refresh then p:Refresh() end
    end
end

-------------------------------------------------------------------------------
-- Tags of a spot as short coloured words
-------------------------------------------------------------------------------
local TAGS = {
    { "hyper", "Hyperspawn", "ff8c1a" }, { "fast", "Fast respawn", "ffd200" }, { "video", "Video", "ff5a5a" },
    { "melee", "Melee", "60d080" }, { "call", "Calls help", "60d080" }, { "cave", "Cave", "d9a066" }, { "tip", "Player tip", "ff8080" }, { "quiet", "Quiet", "6fe08a" },
    { "group", "Elites - group", "ff5050" }, { "slowed", "Slowed", "999999" }, { "aoe", "AoE", "69ccf0" },
    { "gold", "Gold", "ffd200" }, { "cloth", "Cloth", "c8c8c8" }, { "skin", "Skinning", "c79c6e" },
    { "approx", "Position approx.", "999999" },
}
local function TagText(spot, max)
    local out = {}
    if spot.custom then out[1] = "|cffa0a0ffOwn spot|r" end
    for _, t in ipairs(TAGS) do
        local has = spot.tags[t[1]]
        -- gold: what the loot tables say, or what was measured in the video
        if t[1] == "gold" and ns.Loot.Guess(spot) then has = ns.Loot.IsGood(spot) or has and spot.gph end
        if t[1] == "cave" then has = ns.Engine.IsCave(spot)
        elseif t[1] == "melee" then has = ns.Traits.Fight(spot).melee
        elseif t[1] == "call" then has = ns.Traits.Fight(spot).calls end
        if has and #out < max then
            local text = t[1] == "video" and spot.xph and "Video " .. ns.Session.FormatK(spot.xph) .. " XP/h" or t[2]
            out[#out + 1] = "|cff" .. t[3] .. text .. "|r"
        end
    end
    return table.concat(out, "  ")
end

-------------------------------------------------------------------------------
-- Spots page
-------------------------------------------------------------------------------
local function PointsHex(p)
    return p >= 90 and "|cff40e070" or p >= 75 and "|cffb4e04c" or p >= 60 and "|cffffd200" or "|cff999999"
end
ns.PointsHex = PointsHex

-- XP an hour of a spot: yours in accent colour, "~" = estimate
function ns.XPText(p)
    local text = ns.Session.FormatXP(p.xph)
    if p.xph >= 1000 then text = ("%.0fK"):format(p.xph / 1000) end
    if p.own and p.own.share >= 1 then return Hex() .. text .. " XP/h|r" end
    return "~" .. text .. " XP/h"
end

local function Percent(f) return ("%+d%%"):format(math.floor((f - 1) * 100 + 0.5)) end

-- Why a spot has its points
local function PointsTip(row)
    local e = row.entry
    local s, p = e.spot, e.parts
    local tt = GameTooltip
    local function Line(a, b) tt:AddDoubleLine(a, b, 0.8, 0.8, 0.8, 1, 1, 1) end
    tt:SetOwner(row, "ANCHOR_RIGHT")
    if not p then       -- a favorite for another level
        tt:AddLine(s.name, 1, 1, 1)
        tt:AddLine(s.avg > ns.Level() and ("Favorite for later, good from level %d."):format(ns.Engine.StartLevel(s))
            or "Its mobs give no XP at this level any more.", 0.8, 0.8, 0.8, true)
        tt:Show()
        return
    end
    tt:AddLine(("%s - %d points"):format(s.name, e.points), 1, 1, 1)
    tt:AddLine("Compared with the best spot in this list (100).", 0.7, 0.7, 0.7)
    tt:AddLine(" ")
    Line("XP per kill at your level", ("%d"):format(p.xp + 0.5))
    if p.ease < 1 then Line(("   risk above your level (%s)"):format((ns.cdb.strength or "Normal"):lower()), Percent(p.ease)) end
    if p.own then
        Line(("You measured here (%s)"):format(ns.Session.FormatTime(p.own.time)), ("%d kills/h"):format(p.own.kills + 0.5))
    end
    if not p.own or p.own.share < 1 then
        local f = p.fight
        Line("Kills per hour", ("%d"):format(p.kills + 0.5))
        Line(p.aoe and "   your pace at AoE spots" or "   your pace", ("%d"):format(p.pace + 0.5))
        if p.clear < 0.995 then Line("   slower fights: mobs above your level", Percent(p.clear)) end
        if f.rangedF then
            if f.melee then Line("   full melee", Percent(f.rangedF))
            elseif math.abs(f.rangedF - 1) >= 0.005 then
                Line((f.rangedF > 1 and "   mostly melee (%d%% ranged)" or "   ranged attackers (%d%% of the mobs)"):format(f.ranged * 100 + 0.5), Percent(f.rangedF))
            end
            if f.healF < 0.995 then Line("   mobs that heal", Percent(f.healF)) end
            if math.abs(f.toughF - 1) >= 0.005 then Line(f.toughF > 1 and "   little health and armor" or "   much health and armor", Percent(f.toughF)) end
            if f.callF > 1.005 then Line("   mobs call others for help", Percent(f.callF)) end
        end
        Line("   the camp has at most", p.full and "enough (250+)" or ("%d"):format(p.supply + 0.5))
        if p.layered >= 1 then Line(("   of these by %d layer changes"):format(ns.Engine.Layers()), ("+%d"):format(p.layered + 0.5)) end
    end
    Line(p.own and "XP per hour" or "XP per hour (estimate)", ns.Session.FormatXP(p.xph))
    if p.own and p.own.share < 1 then Line("   your measurement counts so far", ("%d%%"):format(p.own.share * 100)) end
    if p.cave > 1.005 then Line("Cave", Percent(p.cave)) end
    if math.abs(p.bonus / p.cave - 1) >= 0.005 then
        Line(s.custom and "Own spot" or p.measured and "Measured in a video" or s.tags.tip and "Player tip" or "Named in a video", Percent(p.bonus / p.cave))
    end
    if p.quests > 0 then
        Line(("%d open quest%s here"):format(p.quests, p.quests == 1 and "" or "s"), "not counted")
    end
    local bad = ns.Traits.Lines(s)
    if #bad > 0 then
        tt:AddLine(" ")
        for _, l in ipairs(bad) do tt:AddLine(l, 0.9, 0.9, 0.9, true) end
    end
    tt:AddLine(" ")
    tt:AddLine((p.own and "Your own value counts here instead of the estimate. "
        or p.paced and "Kills per hour follow the pace you measured at other spots. "
        or "Kills per hour follow your own pace once you have measured a spot for 30 minutes. ") .. "Not counted: distance, gold and quests.", 0.7, 0.7, 0.7, true)
    tt:AddLine("Right-click: favorite, route, cave, hide", 0.7, 0.7, 0.7)
    tt:Show()
end

-- Estimated gold of a spot: an hour, what brings it, what is luck
local function GoldLines(s)
    local g = ns.Loot.Guess(s)
    if not g then return {} end
    local steady, luck, out = {}, {}, {}
    for _, p in ipairs(g.top) do
        local list = p.rate >= 0.01 and steady or luck
        if #list < 4 and p.share >= g.gold * 0.04 then
            local r = p.rate * 100
            list[#list + 1] = ("%s |cffaaaaaa%s, %s%s|r"):format(p.name,
                r > 100 and ("%.1fx"):format(p.rate) or (r < 1 and "%.2f%%" or r < 10 and "%.1f%%" or "%.0f%%"):format(r),
                ns.Gold.Format(p.each), p.auction and "" or " vendor")
        end
    end
    out[1] = ("|cffffd200Gold:|r about |cffffffff%s|r an hour from normal loot (estimate, %d kills)"):format(
        ns.Gold.Format(g.gold - g.lucky), math.floor(g.kills + 0.5))
        .. (ns.Loot.IsGood(s) and "  |cffffd200very good for this level|r" or "")
    if #steady > 0 then out[2] = "   " .. table.concat(steady, " - ") end
    if g.lucky >= 5000 and g.lucky >= g.gold * 0.1 then
        out[#out + 1] = ("   Rare drops: on average |cffffffff%s|r more an hour, but most hours bring none"):format(ns.Gold.Format(g.lucky))
        if #luck > 0 then out[#out + 1] = "   " .. table.concat(luck, " - ") end
    end
    return out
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

local function MakeRow(parent, i, onClick)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H - 4)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("RIGHT", -8, 0)
    W.Skin(row, 0.35, 0.06, 0, 0, 0)
    row.hl = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.05)
    row.hl:Hide()
    row.points = W.Text(row, 15, 1)
    row.points:SetPoint("TOPLEFT", 0, -6)
    row.points:SetWidth(42)
    row.points:SetJustifyH("CENTER")
    row.rank = W.Text(row, 9, 0.5)
    row.rank:SetPoint("BOTTOMLEFT", 0, 6)
    row.rank:SetWidth(42)
    row.rank:SetJustifyH("CENTER")
    row.right = W.Text(row, 10, 0.6)
    row.right:SetPoint("BOTTOMRIGHT", -8, 7)
    row.right:SetJustifyH("RIGHT")
    row.lv = W.Text(row, 12, 0.95)
    row.lv:SetPoint("TOPRIGHT", -8, -7)
    row.lv:SetJustifyH("RIGHT")
    row.name = W.Text(row, 12, 1)
    row.name:SetPoint("TOPLEFT", 46, -7)
    row.bad = W.Text(row, 11, 1)           -- icons of annoying mobs
    row.bad:SetPoint("TOPRIGHT", -80, -6)
    row.bad:SetJustifyH("RIGHT")
    row.name:SetPoint("RIGHT", row.bad, "LEFT", -4, 0)
    row.sub = W.Text(row, 10, 0.6)
    row.sub:SetPoint("BOTTOMLEFT", 46, 7)
    row.sub:SetPoint("RIGHT", row, "RIGHT", -126, 0)
    local star = CreateFrame("Button", nil, row)
    star:SetSize(20, 20)
    star:SetPoint("TOPRIGHT", -58, -3)
    star.tex = star:CreateTexture(nil, "ARTWORK")
    star.tex:SetSize(13, 13)
    star.tex:SetPoint("CENTER")
    star.tex:SetTexture("Interface\\AddOns\\Destroza_Grinding\\Media\\star")
    star:SetScript("OnClick", function() ns.ToggleFavorite(row.spot) end)
    W.Tip(star, "Favorite", "Marks this spot for all your characters. The Favorites button above lists only these, also the ones for later levels.")
    row.star = star
    row:SetScript("OnEnter", function(self) self.hl:Show(); PointsTip(self) end)
    row:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip_Hide() end)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then GameTooltip_Hide(); ns.SpotMenu(self.spot, viewLevel) else onClick(self.spot) end
    end)
    row:SetScript("OnDoubleClick", function(self, button) if button ~= "RightButton" then ns.Go(self.spot) end end)
    return row
end

-- A small on/off button
local function Switch(parent, label, w, get, set, tip)
    local b = W.Button(parent, label, w, 20, function()
        set(not get())
        selected = nil
        ns.Refresh()
    end, tip)
    function b:Paint()
        local on = get()
        local r, g, bl = W.Accent()
        if on then W.SetBorder(self, r, g, bl, 0.9) else W.SetBorder(self, 1, 1, 1, 0.15) end
        self.text:SetTextColor(on and r or 1, on and g or 1, on and bl or 1, on and 1 or 0.6)
    end
    b:SetScript("OnLeave", function(self) GameTooltip_Hide(); self:Paint() end)
    return b
end

local function FilterButton(parent, label, key, tip, w)
    return Switch(parent, label, w, function() return ns.db.filters[key] end, function(v) ns.db.filters[key] = v end, tip)
end

local function BuildSpots(page)
    spotsPage = page
    -- line 1: level
    local lvLabel = W.Text(page, 12, 0.6)
    lvLabel:SetPoint("TOPLEFT", 14, -16)
    lvLabel:SetText("Level")
    local function Step(n)
        viewLevel = math.max(ns.MIN_LEVEL, math.min(ns.MaxLevel() - 1, (viewLevel or ns.Level()) + n))
        if viewLevel == ns.Level() then viewLevel = nil end
        selected = nil
        page:Refresh()
    end
    local minus = W.Button(page, "-", 24, 22, function() Step(-1) end, "Look at a lower level.")
    minus:SetPoint("TOPLEFT", 56, -11)
    local lv = W.Text(page, 15, 1)
    lv:SetPoint("LEFT", minus, "RIGHT", 0, 0)
    lv:SetWidth(40)
    lv:SetJustifyH("CENTER")
    local plus = W.Button(page, "+", 24, 22, function() Step(1) end, "Plan ahead: what comes at the next levels?")
    plus:SetPoint("LEFT", minus, "RIGHT", 40, 0)
    local mine = W.Button(page, "My level", 70, 22, function() viewLevel, selected, ns.viewSide = nil, nil, nil; page:Refresh() end,
        "Back to your own level and faction. The list then follows your level-ups by itself.")
    mine:SetPoint("LEFT", plus, "RIGHT", 8, 0)
    local who = CreateFrame("Button", nil, page)
    who:SetSize(50, 22)
    who:SetPoint("LEFT", mine, "RIGHT", 3, 0)
    who.text = W.Text(who, 11, 0.8)
    who.text:SetPoint("CENTER")
    who:SetScript("OnClick", function() selected = nil; ns.SwitchSide() end)
    W.Tip(who, "Faction", "Click to look at the spots of the other faction, to plan for another character.")

    local sort = W.Dropdown(page, 100, function() return { "Best", "Gold", "Nearest" } end,
        function() return ns.db.sort end,
        function(v) ns.db.sort = v; selected = nil; ns.Refresh() end)
    sort:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Sort the list", 1, 1, 1)
        GameTooltip:AddLine("Best: XP for your level (points).\nGold: estimated gold an hour from the mobs' loot, among spots that still give decent XP.\nNearest: distance to you.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    sort:HookScript("OnLeave", GameTooltip_Hide)
    sort:SetPoint("TOPRIGHT", page, "TOPLEFT", LIST_W + 6, -11)
    local favs = FilterButton(page, "Favorites", "fav", "Only your favorites, also those for other levels. Mark a spot with the star or a right-click.", 64)
    favs:SetHeight(22)
    favs:SetPoint("RIGHT", sort, "LEFT", -6, 0)

    -- line 2: filters
    local filters, x = { favs }, 14
    for _, f in ipairs({
        { "AoE", "aoe", "Only dense camps with few or no casters - good for Mages, Paladins and Warlocks.", 38 },
        { "Melee", "melee", "Only camps where nobody attacks from range. They come to you by themselves.", 44 },
        { "Hyper", "hyper", "Only camps with reported hyperspawns or a faster respawn.", 48 },
        { "Cloth", "cloth", "Only camps of humanoids.", 44 },
        { "Skin", "skin", "Only camps of beasts for skinning.", 38 },
        { "Video", "video", "Only spots named in WoW Forever videos or by players in the comments. With XP/h where it was measured.", 44 },
        { "Cave", "cave", "Only camps inside caves, mines and dens. A right-click on a spot adds or removes the mark.", 42 },
        { "Easy", "easy", "Hides camps where at least every fifth mob attacks from range, heals, or uses crowd control, or curses, diseases and poisons that matter for your class. Webs and nets do not count where all mobs are melee and nobody runs away.", 40 },
        { "+ Elites", "group", "Also show camps of elites. These are for groups.", 56 },
    }) do
        local b = FilterButton(page, f[1], f[2], f[3], f[4])
        b:SetPoint("TOPLEFT", x, -42)
        x = x + f[4] + 4
        filters[#filters + 1] = b
    end

    -- line 3: what counts for the points
    local bonusLabel = W.Text(page, 11, 0.6)
    bonusLabel:SetPoint("TOPLEFT", 14, -75)
    bonusLabel:SetText("Bonus")
    x = 54
    for _, f in ipairs(ns.Engine.BONUS) do
        local b = Switch(page, f[1], f[4], function() return ns.Engine.Counts(f[2]) end, function(v)
            ns.db.bonus = ns.db.bonus or {}
            ns.db.bonus[f[2]] = v
        end, f[3] .. "\n\nLit: counts for the points. Where you measured yourself, your own value counts instead.")
        b:SetPoint("TOPLEFT", x, -70)
        x = x + f[4] + 4
        filters[#filters + 1] = b
    end
    local layers = Switch(page, "Layers", 50, function() return ns.Engine.Layers() > 0 end, function(v)
        ns.db.layers = ns.db.layers or { perHour = 10 }
        ns.db.layers.on = v
    end, "Plan with layer changes: each one gives you the full camp again at once. Helps camps with few mobs or a slow respawn. "
        .. "How many an hour: Options, Points of the spots.")
    layers:SetPoint("TOPLEFT", x + 6, -70)
    filters[#filters + 1] = layers

    -- line 4: search
    local search = W.Input(page, LIST_W - 8, 22)
    search:SetPoint("TOPLEFT", 14, -98)
    search:SetTextInsets(6, 24, 0, 0)
    local hint = W.Text(search, 11, 0.4)
    hint:SetPoint("LEFT", 7, 0)
    hint:SetText("Search: spot, mob or zone")
    local clear = CreateFrame("Button", nil, search)
    clear:SetSize(22, 22)
    clear:SetPoint("RIGHT")
    clear.text = W.Text(clear, 12, 0.6)
    clear.text:SetPoint("CENTER")
    clear.text:SetText("x")
    clear:SetScript("OnClick", function() search:SetText(""); search:ClearFocus() end)
    clear:Hide()
    local typed = ""
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        clear:SetShown(text ~= "")
        if text == typed then return end
        typed, selected = text, nil
        page:Refresh()
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    W.Tip(search, "Search", "Finds spots by name, mob or zone, for all levels and whatever the filters say. Escape clears it.")

    -- the list
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", 14, -128)
    holder:SetPoint("BOTTOMLEFT", 14, 14)
    holder:SetWidth(LIST_W - 8)
    local content = W.ScrollPage(holder)
    local rows = {}
    local empty = W.Text(holder, 12, 0.6)
    empty:SetPoint("TOPLEFT", 4, -20)
    empty:SetWidth(LIST_W - 40)
    empty:SetWordWrap(true)

    -- right side: map and details
    local right = CreateFrame("Frame", nil, page)
    right:SetPoint("TOPLEFT", LIST_W + 18, -11)
    right:SetPoint("BOTTOMRIGHT", -14, 14)
    local mapW = WIN_W - LIST_W - 18 - 14
    local map = ns.MapView.Create(right, mapW)
    map:SetPoint("TOPLEFT")
    map.onPick = function(s) selected = s; page:Refresh() end

    local name = W.Text(right, 15, 1)
    name:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -12)
    name:SetWidth(mapW - 90)
    local fit = W.Text(right, 11, 1)
    fit:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", 0, -15)
    fit:SetJustifyH("RIGHT")
    local place = W.Text(right, 11, 0.75)
    place:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -5)
    place:SetWidth(mapW - 130)
    local plan = W.Button(right, "Add to route", 124, 18, function()
        if not selected then return end
        if ns.Route.Has(selected.id) then ns.Toggle("route") else ns.Route.Add(selected, viewLevel) end
    end, "Plans this spot for the level shown on the left, or for the first level it is good at. Change the level in the Route tab.")
    plan:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", 0, -31)
    -- details and quests share one scrollable area
    local body = CreateFrame("Frame", nil, right)
    body:SetPoint("TOPLEFT", place, "BOTTOMLEFT", 0, -8)
    body:SetPoint("BOTTOMRIGHT", 0, 34)
    local inner = W.ScrollPage(body)
    local info = W.Text(inner, 11, 0.85)
    info:SetPoint("TOPLEFT", 0, 0)
    info:SetWidth(mapW - 12)
    info:SetWordWrap(true)
    info:SetJustifyV("TOP")
    if info.SetSpacing then info:SetSpacing(3) end

    local go = W.Button(right, "Go there", 110, 26, function() if selected then ns.Go(selected) end end,
        "Sets the map waypoint and shows the small tracker with XP an hour and time to level.")
    go:SetPoint("BOTTOMLEFT")
    local onMap = W.Button(right, "World map", 90, 26, function() if selected then ns.ShowOnMap(selected) end end,
        "Opens the world map at this spot.")
    onMap:SetPoint("LEFT", go, "RIGHT", 6, 0)
    local stop = W.Button(right, "Stop", 60, 26, function() ns.Stop() end, "Ends the active spot and removes the waypoint.")
    stop:SetPoint("LEFT", onMap, "RIGHT", 6, 0)
    local add = W.Button(right, "+ Save my place", 120, 26, function()
        W.Dialog({ title = "Save this place as your own spot",
            text = "Target one of the mobs first: its level and name are taken over. The spot is then part of the list on all your characters.",
            input = "", ok = "Save",
            onOk = function(t) selected = ns.AddSpotHere(t) or selected; ns.RefreshWindow() end })
    end, "Found a good camp yourself? Save where you are standing.")
    add:SetPoint("BOTTOMRIGHT")
    local del = W.Button(right, "Delete", 60, 26, function()
        local s = selected
        if s and s.custom then
            W.Dialog({ title = "Delete your spot", text = ("Delete \"%s\"?"):format(s.name), ok = "Delete",
                onOk = function() selected = nil; ns.RemoveSpot(s) end })
        end
    end, "Deletes this spot of yours.")
    del:SetPoint("RIGHT", add, "LEFT", -6, 0)

    local questHead = W.Section(inner, "Quests for these mobs")
    local questRows, bodySpot = {}, nil
    local function Quests(s, level)
        local list = ns.Quests.ForSpot(s, level)
        questHead:SetShown(#list > 0)
        questHead:ClearAllPoints()
        questHead:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -10)
        for i, e in ipairs(list) do
            local row = questRows[i]
            if not row then
                row = ns.Quests.Row(inner, map)
                row:SetPoint("TOPLEFT", questHead, "BOTTOMLEFT", 0, -4 - (i - 1) * ns.Quests.ROW_H)
                row:SetPoint("RIGHT", inner, "RIGHT", -8, 0)
                questRows[i] = row
            end
            row:Set(e)
            row:Show()
        end
        for i = #list + 1, #questRows do questRows[i]:Hide() end
        inner:SetHeight(info:GetStringHeight() + (#list > 0 and 28 + #list * ns.Quests.ROW_H or 0) + 4)
        if bodySpot ~= s then bodySpot = s; body.scroll:SetVerticalScroll(0) end
        body.ScrollPaint()
    end

    local function Detail(level, inZone)
        local s = selected
        for _, w in ipairs({ name, fit, place, body, go, onMap, plan }) do w:SetShown(s ~= nil) end
        del:SetShown(s ~= nil and s.custom == true)
        stop:SetShown(ns.cdb.active ~= nil)
        map:SetShown(s ~= nil)
        if not s then return end
        map:Show_(s.map, inZone, s)
        local hex = Hex()
        name:SetText(s.name)
        local stop_ = ns.Route.Has(s.id)
        plan.text:SetText(stop_ and ("On route from %d"):format(stop_.from) or "Add to route")
        local kind, text = ns.Engine.Fit(s, level)
        fit:SetText((kind == "good" and hex or kind == "hard" and "|cffff7040" or "|cffaaaaaa") .. text .. "|r")
        place:SetText(("%s  |cffffffff%.1f, %.1f|r   %s"):format(ns.ZoneName(s.map), s.x, s.y,
            ns.FormatDistance(ns.Distance(s))))
        local L = {}
        L[#L + 1] = ("Mobs |cffffffff%d-%d|r: %s"):format(s.lo, s.hi, #s.mobs > 0 and table.concat(s.mobs, ", ") or "?")
        if s.n > 0 then
            L[#L + 1] = (s.parts and ("|cffffffff%d|r mobs in %d camps side by side"):format(s.n, s.parts)
                or ("|cffffffff%d|r mobs within 60 yards"):format(s.n)) .. (s.resp > 0
                and (", respawn about |cffffffff%s|r (Classic value)"):format(
                    s.resp >= 120 and ("%.1f min"):format(s.resp / 60) or s.resp .. " s") or "")
        end
        local tags = TagText(s, 9)
        if tags ~= "" then L[#L + 1] = tags end
        for _, line in ipairs(ns.Traits.Lines(s)) do L[#L + 1] = line end
        if s.xph or s.gph then
            local got = {}
            if s.xph then got[1] = "|cffffffff" .. ns.Session.FormatK(s.xph) .. " XP|r" end
            if s.gph then got[#got + 1] = "|cffffffff" .. ns.Gold.Format(s.gph) .. "|r" end
            L[#L + 1] = ("|cffff5a5aVideo:|r Corealis made %s an hour here at level %s"):format(table.concat(got, " and "),
                s.at[1] == s.at[2] and s.at[1] or s.at[1] .. "-" .. s.at[2])
        end
        local rate, kills, at, left = ns.Session.SpotRate(s)
        if rate then
            L[#L + 1] = ("%sYou measured %s XP/h|r here (%d kills/h, level %d, without rested bonus)"):format(hex,
                ns.Session.FormatXP(rate), math.floor(kills + 0.5), at or 0)
            local _, p = ns.Engine.Score(s, level)
            if p and p.own and math.abs(p.own.xph / rate - 1) > 0.03 then
                L[#L] = L[#L] .. ("\n   At level %d that is about |cffffffff%s XP/h|r"):format(level, ns.Session.FormatXP(p.own.xph))
            end
        end
        if left then L[#L + 1] = ("   |cffaaaaaaCounts for the points from 30 minutes on: %d more to go|r"):format(left) end
        local gold = ns.Session.SpotGold(s)
        if gold then
            L[#L + 1] = ("Your loot here: |cffffffff%s|r an hour (%s)"):format(ns.Gold.Format(gold),
                ns.db.gold.source == ns.Gold.VENDOR and "vendor prices" or "auction prices")
        end
        for _, line in ipairs(GoldLines(s)) do L[#L + 1] = line end
        local f, d = ns.Engine.Flight(s, ns.ViewSide())
        if f then
            L[#L + 1] = ("Flight master: |cffffffff%s|r %.1f, %.1f%s"):format(f.name, f.x, f.y,
                d and (" (%s from the spot)"):format(d < 1000 and ("%d yd"):format(d) or ("%.1fk yd"):format(d / 1000)) or "")
        elseif not s.custom and s.map ~= 2548 then
            L[#L + 1] = "|cffaaaaaaNo known flight master of your side in this zone.|r"
        end
        if s.note then L[#L + 1] = "|cffffd200" .. s.note .. "|r" end
        info:SetText(table.concat(L, "\n"))
        Quests(s, level)
    end

    function page:Refresh()
        local own = ns.Level()
        local level = viewLevel or own
        lv:SetText(tostring(level))
        who.text:SetText(ns.SideText())
        mine:SetAlpha((viewLevel or ns.viewSide) and 1 or 0.4)
        sort:Update()
        for _, b in ipairs(filters) do b:Paint() end

        local list = {}
        if level < ns.MIN_LEVEL then
            empty:SetText(("Do the first quests of your starting zone up to level %d. Grinding pays off after that - use + to look ahead."):format(ns.MIN_LEVEL))
        elseif level >= ns.MaxLevel() then
            empty:SetText("You are at the maximum level. Use - to look at the spots of lower levels.")
        else
            list = ns.Engine.Rank(level, ns.ViewSide(), typed)
            empty:SetText(typed:find("%w") and "No spot, mob or zone with this name." or ns.db.filters.fav and "No favorites with these filters. Click the star of a spot to mark it."
                or "No spot fits these filters. Switch some off.")
        end
        empty:SetShown(#list == 0)

        local inList, zone = false, {}
        wipe(map.entries)
        for i, e in ipairs(list) do
            zone[i], e.rank = e.spot, i
            map.entries[e.spot] = e
            if e.spot == selected then inList = true end
        end
        if not inList and not (selected and selected == keep) then selected = list[1] and list[1].spot end

        local hex = Hex()
        local r, g, b = W.Accent()
        for i, e in ipairs(list) do
            local row = rows[i]
            if not row then
                row = MakeRow(content, i, function(s) selected = s; page:Refresh() end)
                rows[i] = row
            end
            local s = e.spot
            row.spot, row.entry = s, e
            row.points:SetText(e.parts and PointsHex(e.points) .. e.points .. "|r" or "|cff888888--|r")
            local fav = ns.db.favs[s.id]
            row.star.tex:SetVertexColor(1, fav and 0.82 or 1, fav and 0 or 1, fav and 1 or 0.18)
            row.rank:SetText("#" .. i)
            row.bad:SetText(ns.Traits.Annoying(s) or "")
            row.name:SetText((s.id == ns.cdb.active and hex .. "> |r" or "") .. s.name)
            row.lv:SetText(("%d-%d"):format(s.lo, s.hi))
            local stop_ = ns.Route.Has(s.id)
            local tags = TagText(s, stop_ and 1 or 2)
            local quests = e.parts and e.parts.quests or 0
            row.sub:SetText(ns.ZoneName(s.map) .. (stop_ and ("   %sRoute %d+|r"):format(hex, stop_.from) or "")
                .. (quests > 0 and ("   |cffffd200%d quest%s|r"):format(quests, quests == 1 and "" or "s") or "")
                .. (tags ~= "" and "   " .. tags or ""))
            local far = e.why == "other continent" and "overseas" or ns.FormatDistance(e.dist, e.why)
            local guess = ns.db.sort == "Gold" and ns.Loot.Gold(s) or 0
            row.right:SetText(guess > 0 and "|cffffd200~|r" .. ns.Gold.Format(guess) .. "/h"
                or not e.parts and (s.avg > level and "from level " .. ns.Engine.StartLevel(s) or "no XP any more")
                or ns.XPText(e.parts) .. "   " .. far)
            if s == selected then W.SetBorder(row, r, g, b, 0.9) else W.SetBorder(row, 1, 1, 1, 0.06) end
            row:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, #list * ROW_H))
        holder.ScrollPaint()
        Detail(level, zone)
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
        if selected then
            map:UpdateMe()
            place:SetText(("%s  |cffffffff%.1f, %.1f|r   %s"):format(ns.ZoneName(selected.map), selected.x, selected.y,
                ns.FormatDistance(ns.Distance(selected))))
        end
    end)
end

-------------------------------------------------------------------------------
-- Options page
-------------------------------------------------------------------------------
local function BuildOptions(page)
    local checks = {}
    local function Column(x)
        local col = CreateFrame("Frame", nil, page)
        col:SetPoint("TOPLEFT", x, -8)
        col:SetSize(452, 540)
        W.Skin(col, 0.25, 0.06, 0, 0, 0)
        local y = -12
        local C = {}
        function C.Head(text) if y < -20 then y = y - 12 end
            local s = W.Section(col, text); s:SetPoint("TOPLEFT", 12, y); y = y - 20 end
        function C.Check(label, get, set, tip)
            local c = W.Check(col, label, get, set, tip)
            c:SetPoint("TOPLEFT", 12, y)
            c:SetPoint("RIGHT", col, "RIGHT", -12, 0)
            y = y - W.CHECK_ROW
            checks[#checks + 1] = c
            return c
        end
        function C.Dropdown(label, w, items, get, set, tip)
            local l = W.Text(col, 12, 0.85)
            l:SetPoint("TOPLEFT", 12, y - 5)
            l:SetText(label)
            local d = W.Dropdown(col, w, items, get, set)
            d:SetPoint("TOPRIGHT", col, "TOPRIGHT", -12, y)
            d:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(label, 1, 1, 1)
                GameTooltip:AddLine(tip(), 0.85, 0.85, 0.85, true)
                GameTooltip:Show()
            end)
            d:HookScript("OnLeave", GameTooltip_Hide)
            y = y - 28
            checks[#checks + 1] = d
        end
        function C.Button(label, w, onClick, tip)
            y = y - 4
            local b = W.Button(col, label, w, 22, onClick, tip)
            b:SetPoint("TOPLEFT", 12, y)
            y = y - 28
        end
        return C
    end
    local a = Column(8)
    a.Head("Tracker")
    a.Check("Show the tracker while a spot is active", function() return ns.db.tracker.enabled end,
        function(v) ns.db.tracker.enabled = v; ns.Tracker.Update() end,
        "Small frame with the values you choose below. Right-click on it opens this window, right-click on the minimap button shows or hides it.\nXP and gold are only measured while it is on screen; hidden, the addon does nothing in the background.")
    a.Check("Also without an active spot", function() return ns.db.tracker.always end,
        function(v) ns.db.tracker.always = v; ns.Tracker.Update() end, "Shows your values wherever you grind.")
    a.Check("Small version: one line with your values", function() return ns.db.tracker.mini end,
        function(v) ns.db.tracker.mini = v; ns.Tracker.Update() end, "The - and + on the tracker switch it as well.")
    a.Check("Lock its position", function() return ns.db.tracker.locked end,
        function(v) ns.db.tracker.locked = v end, "The tracker can't be dragged any more.")
    a.Button("Reset position", 120, function() ns.Tracker.ResetPos() end, "Back to the top of the screen.")
    a.Head("Values on the tracker")
    a.Dropdown("Big value", 150, ns.Tracker.Labels, function() return ns.Tracker.Big()[2] end, ns.Tracker.SetBig,
        function() return "This value is shown large on the left of the tracker, the ones switched on below stand small next to it." end)
    local TIPS = {
        run = "Since your first kill after a restart, breaks included.",
        rate = "Measured from your kills, without the rested bonus: shows how good the spot really is. With rested XP the value with the bonus stands small below it. Shows after a minute.",
        gold = "Money and items you looted, over the same time as the XP. Loot of your own Target Dummies does not count. Shows after a minute. Prices: see Gold per hour on the right.",
        time = "At the pace of this session. Knows when your rested XP runs out.",
        kills = "How many mobs are left, from the average of your last 100 kills. Jumps at the start and gets steadier with every kill. Knows when your rested XP runs out.",
        xpkill = "Average of your last 100 kills, without the rested bonus.",
    }
    for _, v in ipairs(ns.Tracker.VALUES) do
        a.Check(v[2], function() return ns.db.tracker.show[v[1]] end,
            function(on) ns.db.tracker.show[v[1]] = on; ns.Tracker.Update() end, TIPS[v[1]])
    end
    a.Head("Area of the active spot")
    a.Check("On the minimap", function() return ns.db.area.minimap end,
        function(v) ns.db.area.minimap = v; ns.Area.Update() end, "Shows where the mobs of your spot stand as a golden area. \"Go there\" makes a spot the active one.")
    a.Check("On the world map", function() return ns.db.area.map end,
        function(v) ns.db.area.map = v; ns.Area.Update() end, "On the game's map and on Forever World Map. The button \"World map\" shows the area of any spot until you close the map.")
    local c = Column(468)
    c.Head("Measuring")
    c.Dropdown("Time for the values per hour", 150, function() return ns.Session.TIME_MODES end,
        function() return ns.db.timeMode end,
        function(v) ns.db.timeMode = v; ns.Tracker.Update() end, function()
            return "Without long breaks: breaks of more than 3 minutes between two kills are left out. Shows how good the spot is.\n"
                .. "Real time: everything since your first kill counts, also vendor trips and deaths. Shows how fast you level.\n"
                .. "For XP, gold and kills per hour and time to level. The values saved for each spot never contain long breaks."
        end)
    c.Button("Restart measuring", 130, ns.Session.Restart,
        "Starts all measured values of this session again, same as the round arrow on the tracker. The values saved for each spot stay.")
    c.Button("Delete values of all spots", 180, function()
        W.Dialog({ title = "Delete measured values", text = "Delete the XP and gold per hour you measured at every spot on this character?",
            ok = "Delete", onOk = function() wipe(ns.cdb.stats); ns.Refresh() end })
    end, "Deletes the XP and gold per hour measured at each spot on this character.")
    c.Button("Delete only the gold of all spots", 210, function()
        W.Dialog({ title = "Delete measured gold", text = "Delete the gold per hour you measured at every spot on this character? XP and kills stay.",
            ok = "Delete", onOk = function() for _, st in pairs(ns.cdb.stats) do st.loot = nil end ns.Refresh() end })
    end, "Useful when something wrong was counted, for example the loot of Target Dummies before version 1.17.0. XP and kills per hour stay.")
    c.Head("Points of the spots")
    c.Dropdown("Mobs above your level", 100, function() return ns.Engine.STRENGTH end,
        function() return ns.cdb.strength or "Normal" end,
        function(v) ns.cdb.strength = v; ns.Refresh() end, function()
            return "How safely this character handles mobs above its level.\nCareful: they cost points from the first level on, up to nearly 3 levels above you.\n"
                .. "Normal: fewer points from 1 level above you, up to 3 levels.\nStrong: no risk up to nearly 3 levels above you, spots up to nearly 5 levels.\nSlower fights count in every case: 7% fewer kills an hour at 1 level above you, 18% at 2, 32% at 3.\nSaved for each character."
        end)
    c.Check("I pull several mobs at once (AoE)", function() return ns.Engine.Pace().aoe end,
        function(v) ns.cdb.aoe = v; ns.Refresh() end,
        "On: spots marked AoE count with your AoE pace, all others with your single-target pace. Off: one pace everywhere.\nThe pace comes from what you measured at your spots. Saved for each character; until you choose, the addon goes by your class and your measured kills.")
    c.Dropdown("Layer changes an hour", 60, function() return { "4", "6", "8", "10", "12", "15", "20" } end,
        function() return tostring(ns.db.layers and ns.db.layers.perHour or 10) end,
        function(v)
            ns.db.layers = ns.db.layers or { on = false }
            ns.db.layers.perHour = tonumber(v)
            ns.Refresh()
        end, function() return "For the button Layers above the list of spots. Each change counts as one full camp." end)
    c.Button("Bring back hidden spots", 160, function() wipe(ns.db.ignored); ns.Refresh() end,
        "Shows the spots again that you hid with a right-click.")
    c.Head("General")
    c.Check("Tell me when a level-up makes another spot better", function() return ns.db.levelUp end,
        function(v) ns.db.levelUp = v end, "One line in the chat, only while a spot is active and only when the other one is clearly better.")
    c.Check("\"Go there\" also opens the world map", function() return ns.db.openMap end,
        function(v) ns.db.openMap = v end)
    c.Check("Minimap button", function() return not ns.db.minimap.hide end,
        function(v) ns.db.minimap.hide = not v; ns.UpdateMinimapButton() end, "Without it: /dgrind opens the window.")
    c.Head("Gold per hour")
    local gear
    c.Dropdown("Prices for your loot", 130, function() return { ns.Gold.AUCTION, ns.Gold.VENDOR } end,
        function() return ns.db.gold.source end,
        function(v)
            ns.db.gold.source = v
            gear:SetShown(v == ns.Gold.AUCTION)
            ns.Tracker.Update()
        end, function()
            local from = ns.Gold.Source()
            return "Auction house: your last scan (" .. (from or "no price addon found, so vendor prices are used")
                .. "), minus the 5% cut. Items that sell better at the vendor, grey and soulbound items count with the vendor price. "
                .. "Changing it also converts what you have measured."
        end)
    gear = c.Check("Weapons and armor at auction prices too", function() return ns.db.gold.gear end,
        function(v) ns.db.gold.gear = v; ns.Tracker.Update() end,
        "Off: they count with the vendor price. Useful when a single overpriced auction makes your gold per hour look too good.")
    function page:Refresh()
        W.UpdateAll(checks)
        gear:SetShown(ns.db.gold.source == ns.Gold.AUCTION)
    end
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------
local function Build()
    frame = CreateFrame("Frame", "Destroza_GrindingFrame", UIParent)
    ns.frame = frame
    frame:SetSize(WIN_W, WIN_H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    W.Skin(frame, 0.96, 0.08)
    tinsert(UISpecialFrames, frame:GetName())

    local title = W.Text(frame, 14, 1)
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText(Hex() .. "Destroza|r Grinding")

    local x = 170
    for _, t in ipairs(TABS) do
        local key = t[1]
        local tb = CreateFrame("Button", nil, frame)
        tb:SetHeight(30)
        tb:SetPoint("TOPLEFT", x, -5)
        tb.text = W.Text(tb, 13, 1)
        tb.text:SetPoint("CENTER")
        tb.text:SetText(t[2])
        tb:SetWidth(math.ceil(tb.text:GetStringWidth()) + 22)
        tb.under = tb:CreateTexture(nil, "OVERLAY")
        tb.under:SetPoint("BOTTOMLEFT", 10, 0)
        tb.under:SetPoint("BOTTOMRIGHT", -10, 0)
        tb.under:SetHeight(2)
        tb:SetScript("OnClick", function() ns.db.page = key; ShowPage() end)
        tabs[key] = tb
        x = x + tb:GetWidth()
    end

    local close = CreateFrame("Button", nil, frame)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -6, -6)
    close.text = W.Text(close, 16, 0.6)
    close.text:SetPoint("CENTER")
    close.text:SetText("x")
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1, 1) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1, 0.6) end)
    close:SetScript("OnClick", function() frame:Hide() end)

    local ver = W.Text(frame, 10, W.DIM_A)
    ver:SetPoint("RIGHT", close, "LEFT", -8, 0)
    ver:SetJustifyH("RIGHT")
    ver:SetText("v" .. (((C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata)(ADDON, "Version") or "?"))

    local line = frame:CreateTexture(nil, "BORDER")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetPoint("TOPLEFT", 1, -38)
    line:SetPoint("TOPRIGHT", -1, -38)
    line:SetHeight(1)

    for _, t in ipairs(TABS) do
        local p = CreateFrame("Frame", nil, frame)
        p:SetPoint("TOPLEFT", 0, -38)
        p:SetPoint("BOTTOMRIGHT")
        p:Hide()
        pages[t[1]] = p
    end
    BuildSpots(pages.spots)
    ns.RouteUI.Build(pages.route)
    ns.PrepUI.BuildConsumables(pages.consumables)
    ns.PrepUI.BuildEnchants(pages.enchants)
    BuildOptions(pages.options)
    if DestrozaProfiles.Embed then DestrozaProfiles.Embed(pages.profiles, "grinding") end

    frame:SetScript("OnShow", ShowPage)
    frame:Hide()
end

function ns.Toggle(page)
    if not frame then Build() end
    if page then
        ns.db.page = page
        if frame:IsShown() then ShowPage() else frame:Show() end
        return
    end
    frame:SetShown(not frame:IsShown())
end

-- Opens the Spots tab at this spot, seen from this level
function ns.ShowSpot(spot, level)
    viewLevel = level ~= ns.Level() and level or nil
    selected, keep = spot, spot
    ns.Toggle("spots")
end

function ns.HideWindow()
    if frame then frame:Hide() end
end

function ns.RefreshWindow()
    if frame and frame:IsShown() then ShowPage() end
end
