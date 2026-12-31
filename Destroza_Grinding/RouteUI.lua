-- Destroza Grinding - RouteUI: the Route tab. A bar with the levels up to the
-- maximum; click a part of it and choose the spot for these levels below.
local _, ns = ...
local W, R = ns.W, ns.Route

local U = {}
ns.RouteUI = U

local BAR_W, BAR_H = 912, 46
local LIST_W, ROW_H = 520, 44

local function Hex()
    local r, g, b = W.Accent()
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function Levels(p) return p.from == p.to and tostring(p.from) or p.from .. "-" .. p.to end

-- Asks for a name until save(name) has nothing to complain about
local function AskName(title, text, default, save)
    W.Dialog({ title = title, text = text, input = default, ok = "Save", onOk = function(t)
        local why = save(t)
        if why then AskName(title, why, t, save) end
    end })
end

local HOW = { "AoE pulls", "One by one" }

function U.Build(page)
    -- line 1: whom the route is for, and the suggestion
    local label = W.Text(page, 12, 0.6)
    label:SetPoint("TOPLEFT", 14, -16)
    label:SetText("Plan from level")
    local level = W.Input(page, 40, 22)
    level:SetPoint("TOPLEFT", 112, -11)
    level:SetJustifyH("CENTER")
    level:SetNumeric(true)
    level:SetMaxLetters(2)
    W.Tip(level, "Plan from level", "The first level of the route. Yours by default; type another one to plan for a different character. Enter applies it.")
    local function Apply()
        local n = tonumber(level:GetText())
        if n and n ~= R.Start() then R.SetStart(n) else level:SetText(tostring(R.Start())) end
    end
    level:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    level:HookScript("OnEditFocusLost", Apply)
    level:SetScript("OnEscapePressed", function(self) self:SetText(tostring(R.Start())); self:ClearFocus() end)
    local side = W.Button(page, "", 74, 22, ns.SwitchSide,
        "The side the route is for. Click to plan for a character of the other faction; the Spots tab shows its spots too.")
    side:SetPoint("LEFT", level, "RIGHT", 6, 0)
    local how = W.Dropdown(page, 100, function() return HOW end,
        function() return ns.Engine.Pace().aoe and HOW[1] or HOW[2] end,
        function(v) ns.cdb.aoe = v == HOW[1]; ns.Refresh() end)
    W.Tip(how, "How the mobs are killed", "AoE pulls: spots for pulling many mobs rank higher. Same switch as in the Options, saved for this character.")
    how:SetPoint("LEFT", side, "RIGHT", 6, 0)
    local suggest = W.Button(page, "Suggest route", 110, 22, R.Suggest,
        "Fills the levels up to the maximum with good spots, your favorites first. Stops you added or changed yourself stay, earlier suggestions are replaced.")
    suggest:SetPoint("LEFT", how, "RIGHT", 16, 0)
    local clear = W.Button(page, "Clear", 60, 22, function()
        W.Dialog({ title = "Clear the route", text = "Remove all stops from this character? Saved routes stay.", ok = "Clear", onOk = R.Clear })
    end, "Starts with an empty route. Saved routes stay.")
    clear:SetPoint("LEFT", suggest, "RIGHT", 6, 0)

    -- line 2: saved routes
    local label2 = W.Text(page, 12, 0.6)
    label2:SetPoint("TOPLEFT", 14, -46)
    label2:SetText("Saved routes")
    local function Load(name)
        if not R.Unsaved() then return R.Load(name) end
        W.Dialog({ title = "Load a route", text = ("The route shown here has changes that are not saved. Replace it with \"%s\"?"):format(name),
            ok = "Load", onOk = function() R.Load(name) end })
    end
    local pick = W.Dropdown(page, 220, R.Names, function()
        local r = R.Saved()
        return r and (r.name .. (R.Unsaved() and "  |cff888888(changed)|r" or ""))
    end, Load, "none loaded")
    pick:SetPoint("TOPLEFT", 112, -41)
    W.Tip(pick, "Saved routes", "Loads a route on this character. All characters of this account share the list.")
    local function SaveAs()
        AskName("Save the route", "Name of the route. All your characters can load it.", "", R.Save)
    end
    local save = W.Button(page, "Save", 56, 22, function() if R.Saved() then R.Save() else SaveAs() end end,
        "Saves the stops below. A loaded route is overwritten, a new one gets a name first.")
    save:SetPoint("LEFT", pick, "RIGHT", 6, 0)
    local as = W.Button(page, "Save as...", 74, 22, SaveAs, "Saves the stops below as a new route.")
    as:SetPoint("LEFT", save, "RIGHT", 6, 0)
    local rename = W.Button(page, "Rename", 64, 22, function()
        local r = R.Saved()
        if r then AskName("Rename the route", "New name of the route.", r.name, R.Rename) end
    end, "Gives the loaded route another name.")
    rename:SetPoint("LEFT", as, "RIGHT", 6, 0)
    local delete = W.Button(page, "Delete", 58, 22, function()
        local r = R.Saved()
        if r then
            W.Dialog({ title = "Delete a saved route", text = ("Delete \"%s\" for all your characters? The stops on this character stay."):format(r.name),
                ok = "Delete", onOk = R.Delete })
        end
    end, "Deletes the loaded route from the list.")
    delete:SetPoint("LEFT", rename, "RIGHT", 6, 0)
    local import = W.Button(page, "Import", 60, 22, function()
        local function Ask(text)
            W.Dialog({ title = "Import a route", text = text, input = "", ok = "Import", onOk = function(t)
                local name, why = R.Import(t)
                if name then ns.Refresh(); Load(name) else Ask(why) end
            end })
        end
        Ask("Paste the text of a route (Ctrl+V).")
    end, "Adds a route from the text of another account or a friend.")
    import:SetPoint("TOPRIGHT", -14, -41)
    local export = W.Button(page, "Export", 60, 22, function()
        local text, left = R.Export()
        W.Dialog({ title = "Export the route", text = "Copy this text with Ctrl+C."
            .. (left > 0 and (" %d own spots are left out, they only exist on this account."):format(left) or ""), input = text, ok = "Close" })
    end, "The route as text, for your other WoW account or a friend.")
    export:SetPoint("RIGHT", import, "LEFT", -6, 0)

    -- the plan as a bar: one part for each stop, as wide as its levels
    local chosen                            -- a level inside the selected part
    local shown                             -- the spot on the map
    local bar = CreateFrame("Frame", nil, page)
    bar:SetPoint("TOPLEFT", 14, -76)
    bar:SetSize(BAR_W, BAR_H)
    local parts, grips = {}, {}
    local function X(level) return (level - R.Start()) * BAR_W / (ns.MaxLevel() - R.Start()) end

    local function Part(i)
        if parts[i] then return parts[i] end
        local b = CreateFrame("Button", nil, bar)
        b:SetHeight(BAR_H)
        W.Skin(b, 0.6, 0.15, 0.03, 0.025, 0.02)
        b.fill = b:CreateTexture(nil, "BACKGROUND", nil, 1)
        b.fill:SetPoint("TOPLEFT", 1, -1)
        b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
        b.lv = W.Text(b, 12, 1)
        b.lv:SetPoint("TOPLEFT", 6, -7)
        b.lv:SetPoint("RIGHT", -2, 0)
        b.name = W.Text(b, 10, 0.75)
        b.name:SetPoint("BOTTOMLEFT", 6, 7)
        b.name:SetPoint("RIGHT", -3, 0)
        b:SetScript("OnClick", function(self) chosen, shown = self.p.from, nil; page:Refresh() end)
        b:SetScript("OnEnter", function(self)
            local p = self.p
            self.fill:SetAlpha(1)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Level " .. Levels(p), 1, 1, 1)
            if p.good then
                GameTooltip:AddLine(("%s, %s (mobs %d-%d)"):format(p.spot.name, ns.ZoneName(p.spot.map), p.spot.lo, p.spot.hi), 0.85, 0.85, 0.85, true)
                if p.stop.auto then GameTooltip:AddLine("Suggested by the addon", 0.6, 0.6, 0.6) end
            elseif p.spot then
                GameTooltip:AddLine(("Open: %s gives too little XP here."):format(p.spot.name), 1, 0.6, 0.4, true)
            else
                GameTooltip:AddLine("Open: no spot chosen yet.", 1, 0.6, 0.4)
            end
            GameTooltip:AddLine("Click to choose the spot", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self) self.fill:SetAlpha(self.on and 1 or 0.75); GameTooltip_Hide() end)
        parts[i] = b
        return b
    end

    -- grips between two parts: drag to move the change. Applied on release.
    local mark = CreateFrame("Frame", nil, bar)
    mark:SetSize(2, BAR_H + 10)
    mark:SetFrameLevel(bar:GetFrameLevel() + 30)
    mark.tex = mark:CreateTexture(nil, "OVERLAY")
    mark.tex:SetAllPoints()
    mark.text = W.Text(mark, 12, 1)
    mark.text:SetPoint("BOTTOM", mark, "TOP", 0, 1)
    mark:Hide()
    local function LevelAtCursor()
        local x = GetCursorPosition() / bar:GetEffectiveScale() - (bar:GetLeft() or 0)
        local n = math.floor(x / BAR_W * (ns.MaxLevel() - R.Start()) + 0.5) + R.Start()
        return math.max(R.Start(), math.min(ns.MaxLevel() - 1, n))
    end
    local function Grip(i)
        if grips[i] then return grips[i] end
        local g = CreateFrame("Button", nil, bar)
        g:SetSize(10, BAR_H)
        g:SetFrameLevel(bar:GetFrameLevel() + 20)
        g.tex = g:CreateTexture(nil, "OVERLAY")
        g.tex:SetPoint("CENTER")
        g.tex:SetSize(2, BAR_H - 14)
        g.tex:SetColorTexture(1, 1, 1, 0.35)
        local function Done(self, apply)
            self:SetScript("OnUpdate", nil)
            mark:Hide()
            if apply and self.level then R.SetFrom(self.stop, self.level) end
            self.level = nil
        end
        g:SetScript("OnMouseDown", function(self)
            local r, gg, b = W.Accent()
            mark.tex:SetColorTexture(r, gg, b, 1)
            GameTooltip_Hide()
            self:SetScript("OnUpdate", function()
                self.level = LevelAtCursor()
                mark:ClearAllPoints()
                mark:SetPoint("CENTER", bar, "LEFT", X(self.level), 0)
                mark.text:SetText(tostring(self.level))
                mark:Show()
            end)
        end)
        g:SetScript("OnMouseUp", function(self) Done(self, true) end)
        g:SetScript("OnHide", function(self) Done(self) end)
        g:SetScript("OnEnter", function(self) self.tex:SetColorTexture(1, 1, 1, 0.9) end)
        g:SetScript("OnLeave", function(self) self.tex:SetColorTexture(1, 1, 1, 0.35) end)
        W.Tip(g, "Move the change", "Drag to the level at which you want to go to the next spot.")
        grips[i] = g
        return g
    end

    -- the selected part: heading and its levels
    local head = W.Text(page, 13, 1)
    head:SetPoint("TOPLEFT", 14, -138)
    head:SetWidth(LIST_W)
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", 14, -160)
    holder:SetPoint("BOTTOMLEFT", 14, 14)
    holder:SetWidth(LIST_W)
    local content = W.ScrollPage(holder)
    local rows = {}
    local current                           -- the selected part

    local right = CreateFrame("Frame", nil, page)
    right:SetPoint("TOPLEFT", LIST_W + 30, -138)
    right:SetPoint("BOTTOMRIGHT", -14, 14)
    local mapW = 940 - LIST_W - 30 - 14
    local map = ns.MapView.Create(right, mapW)
    map:SetPoint("TOPLEFT")
    local name = W.Text(right, 13, 1)
    name:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -10)
    name:SetWidth(mapW)
    local info = W.Text(right, 11, 0.8)
    info:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -5)
    info:SetWidth(mapW)
    info:SetWordWrap(true)
    if info.SetSpacing then info:SetSpacing(3) end
    local use = W.Button(right, "Use this spot", 110, 24, function() if current and shown then R.Use(shown, current) end end,
        "Takes this spot for the selected levels.")
    use:SetPoint("BOTTOMLEFT")
    local go = W.Button(right, "Go there", 80, 24, function() if shown then ns.Go(shown) end end, "Sets the waypoint and makes it your active spot.")
    go:SetPoint("LEFT", use, "RIGHT", 6, 0)
    local more = W.Button(right, "Details", 70, 24, function() if shown then ns.ShowSpot(shown, current and current.from) end end,
        "Opens the Spots tab with loot, quests and everything else about this spot.")
    more:SetPoint("LEFT", go, "RIGHT", 6, 0)
    local off = W.Button(right, "Remove", 70, 24, function() if current and current.stop then R.Remove(current.stop.id) end end,
        "Takes the stop of the selected levels off the route.")
    off:SetPoint("BOTTOMRIGHT")

    local function Row(i)
        if rows[i] then return rows[i] end
        local row = CreateFrame("Button", nil, content)
        row:SetHeight(ROW_H - 4)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        row:SetPoint("RIGHT", -8, 0)
        W.Skin(row, 0.35, 0.06, 0, 0, 0)
        row.hl = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 1, 1, 0.05)
        row.hl:Hide()
        row.points = W.Text(row, 15, 1)
        row.points:SetPoint("LEFT", 0, 0)
        row.points:SetWidth(42)
        row.points:SetJustifyH("CENTER")
        row.use = W.Button(row, "Use", 54, 22, function() R.Use(row.spot, current) end, "Takes this spot for the selected levels.")
        row.use:SetPoint("RIGHT", -8, 0)
        row.is = W.Text(row, 11, 1)
        row.is:SetPoint("RIGHT", -10, 0)
        row.xp = W.Text(row, 11, 0.9)
        row.xp:SetPoint("RIGHT", -74, 0)
        row.xp:SetJustifyH("RIGHT")
        row.name = W.Text(row, 12, 1)
        row.name:SetPoint("TOPLEFT", 46, -6)
        row.name:SetPoint("RIGHT", row.xp, "LEFT", -6, 0)
        row.sub = W.Text(row, 10, 0.6)
        row.sub:SetPoint("BOTTOMLEFT", 46, 6)
        row.sub:SetPoint("RIGHT", row.xp, "LEFT", -6, 0)
        row:SetScript("OnEnter", function(self) self.hl:Show() end)
        row:SetScript("OnLeave", function(self) self.hl:Hide() end)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" then ns.SpotMenu(self.spot, current and current.from) else shown = self.spot; page:Refresh() end
        end)
        row:SetScript("OnDoubleClick", function(self, button) if button ~= "RightButton" then R.Use(self.spot, current) end end)
        rows[i] = row
        return row
    end

    function page:Refresh()
        local start, hex = R.Start(), Hex()
        local r, g, b = W.Accent()
        if not level:HasFocus() then level:SetText(tostring(start)) end
        side.text:SetText(ns.SideText())
        how:Update()
        pick:Update()
        local saved, list = R.Saved(), R.List()
        clear:SetShown(#list > 0)
        save:SetShown(#list > 0)
        as:SetShown(#list > 0 and saved ~= nil)
        rename:SetShown(saved ~= nil)
        delete:SetShown(saved ~= nil)
        export:SetShown(#list > 0)

        -- the bar
        local pieces = R.Pieces()
        current = pieces[1]
        for _, p in ipairs(pieces) do if chosen and p.from <= chosen and chosen <= p.to then current = p end end
        chosen = current and current.from
        local n = 0
        for i, p in ipairs(pieces) do
            local f = Part(i)
            f.p, f.on = p, p == current
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", X(p.from), 0)
            f:SetWidth(math.max(8, X(p.to + 1) - X(p.from) - 2))
            f.lv:SetText(Levels(p))
            f.name:SetText(p.good and p.spot.name or "open")
            if p == current then f.fill:SetColorTexture(r, g, b, 0.45)
            elseif p.good then f.fill:SetColorTexture(1, 1, 1, 0.09)
            else f.fill:SetColorTexture(0.8, 0.25, 0.15, 0.22) end
            f.fill:SetAlpha(f.on and 1 or 0.75)
            f.name:SetTextColor(1, p.good and 1 or 0.6, p.good and 1 or 0.45, 0.8)
            if p == current then W.SetBorder(f, r, g, b, 0.95) elseif p.good then W.SetBorder(f, 1, 1, 1, 0.12) else W.SetBorder(f, 0.8, 0.35, 0.25, 0.6) end
            f:Show()
        end
        for i = #pieces + 1, #parts do parts[i]:Hide() end
        for _, e in ipairs(list) do
            if e.from > start then
                n = n + 1
                local k = Grip(n)
                k.stop = e.stop
                k:ClearAllPoints()
                k:SetPoint("CENTER", bar, "LEFT", X(e.from) - 1, 0)
                k:Show()
            end
        end
        for i = n + 1, #grips do grips[i]:Hide() end

        -- the spots for the selected part
        local choices = current and R.Choices(current) or {}
        local found
        for _, c in ipairs(choices) do if c.spot == shown then found = true end end
        if not found then shown = current and current.good and current.spot or choices[1] and choices[1].spot end
        head:SetText(current and ("%sLevel %s|r   |cffaaaaaa%s|r"):format(hex, Levels(current),
            current.good and "Another spot? Use takes it." or current.spot and current.spot.name .. " gives too little XP here. Choose the next spot."
            or "Choose a spot. It starts at level " .. current.from .. ".") or "")
        local before
        for _, e in ipairs(list) do if current and e.from < current.from and e.stop ~= current.stop then before = e.spot end end
        if current and not current.good and current.spot then before = current.spot end
        local land = before and ns.Continent(before)
        local opt = { pace = ns.Engine.Pace(), plain = true }
        wipe(map.entries)
        for i, c in ipairs(choices) do
            local row, s = Row(i), c.spot
            row.spot = s
            local at = current.from
            local sc, p = ns.Engine.Score(s, at, opt)
            map.entries[s] = { points = c.points, parts = p, rank = i }
            local taken = current.good and s == current.spot
            local stop = ns.Route.Has(s.id)
            row.points:SetText((c.points >= 90 and "|cff40e070" or c.points >= 75 and "|cffb4e04c" or c.points >= 60 and "|cffffd200" or "|cff999999") .. c.points .. "|r")
            local bad = ns.Traits.Annoying(s)
            row.name:SetText((ns.db.favs[s.id] and "|cffffd200*|r " or "") .. s.name .. (bad and "  " .. bad or ""))
            local there = land and ns.Continent(s)
            row.sub:SetText(("%s   %d-%d"):format(ns.ZoneName(s.map), s.lo, s.hi)
                .. (ns.Engine.Fit(s, at) == "hard" and "   |cffff7040hard at " .. at .. "|r" or "")
                .. (there and there ~= land and "   other continent" or "")
                .. (stop and not taken and ("   %son route from %d|r"):format(hex, stop.from) or ""))
            row.xp:SetText(sc > 0 and ns.XPText(p) or "|cffff7040no XP yet|r")
            row.use:SetShown(not taken)
            row.is:SetText(taken and hex .. "chosen|r" or "")
            if s == shown then W.SetBorder(row, r, g, b, 0.9) else W.SetBorder(row, 1, 1, 1, 0.06) end
            row:Show()
        end
        for i = #choices + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, #choices * ROW_H))
        holder.ScrollPaint()

        -- the shown spot
        local taken = current and current.good and shown == current.spot
        for _, w in ipairs({ map, name, info, go, more }) do w:SetShown(shown ~= nil) end
        use:SetShown(shown ~= nil and not taken)
        go:ClearAllPoints()
        if taken then go:SetPoint("BOTTOMLEFT") else go:SetPoint("LEFT", use, "RIGHT", 6, 0) end
        off:SetShown(current ~= nil and current.good)
        if shown then
            map:Show_(shown.map, { shown }, shown)
            name:SetText(shown.name)
            local L = { ("%s %.1f, %.1f   |cffaaaaaa%s|r"):format(ns.ZoneName(shown.map), shown.x, shown.y, ns.FormatDistance(ns.Distance(shown))),
                ("Mobs %d-%d: %s"):format(shown.lo, shown.hi, table.concat(shown.mobs, ", ")) }
            for _, l in ipairs(ns.Traits.Lines(shown)) do L[#L + 1] = l end
            info:SetText(table.concat(L, "\n"))
        end
    end
end
