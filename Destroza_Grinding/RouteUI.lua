-- Destroza Grinding - RouteUI: the Route tab
local _, ns = ...
local W, R = ns.W, ns.Route

local U = {}
ns.RouteUI = U

local ROW_H = 44

local function Hex()
    local r, g, b = W.Accent()
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function MakeRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H - 4)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("RIGHT", -10, 0)
    W.Skin(row, 0.35, 0.06, 0, 0, 0)
    row.hl = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.05)
    row.hl:Hide()
    row:SetScript("OnEnter", function(self) self.hl:Show() end)
    row:SetScript("OnLeave", function(self) self.hl:Hide() end)
    row:SetScript("OnClick", function(self) ns.ShowSpot(self.e.spot, math.max(math.min(R.Start(), self.e.to), self.e.from)) end)

    local function Small(text, tip, onClick, w)
        return W.Button(row, text, w or 22, 22, function() onClick(row.e) end, tip)
    end
    local minus = Small("-", "Start one level earlier.", function(e) R.Step(e.stop, -1) end)
    minus:SetPoint("LEFT", 10, 0)
    row.from = W.Text(row, 14, 1)
    row.from:SetPoint("LEFT", minus, "RIGHT", 0, 0)
    row.from:SetWidth(64)
    row.from:SetJustifyH("CENTER")
    local plus = Small("+", "Start one level later.", function(e) R.Step(e.stop, 1) end)
    plus:SetPoint("LEFT", minus, "RIGHT", 64, 0)

    row.name = W.Text(row, 12, 1)
    row.name:SetPoint("TOPLEFT", 134, -6)
    row.name:SetWidth(370)
    row.sub = W.Text(row, 10, 0.6)
    row.sub:SetPoint("BOTTOMLEFT", 134, 6)
    row.sub:SetWidth(370)
    row.mobs = W.Text(row, 11, 0.9)
    row.mobs:SetPoint("LEFT", 514, 0)
    row.mobs:SetWidth(90)
    row.xp = W.Text(row, 11, 0.9)
    row.xp:SetPoint("LEFT", 608, 0)
    row.xp:SetWidth(100)

    local del = Small("x", "Take this spot off the route.", function(e) R.Remove(e.spot.id) end)
    del:SetPoint("RIGHT", -8, 0)
    row.down = Small("v", "Swap with the stop below. The levels stay where they are.", function(e) R.Move(e, 1) end)
    row.down:SetPoint("RIGHT", del, "LEFT", -4, 0)
    row.up = Small("^", "Swap with the stop above. The levels stay where they are.", function(e) R.Move(e, -1) end)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -4, 0)
    local go = Small("Go there", "Sets the waypoint and makes it your active spot.", function(e) ns.Go(e.spot) end, 76)
    go:SetPoint("RIGHT", row.up, "LEFT", -8, 0)
    return row
end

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

    local heads = {}
    for _, h in ipairs({ { "Levels", 14 + 42 }, { "Spot", 148 }, { "Mobs", 528 }, { "XP/h at the start", 622 } }) do
        local t = W.Text(page, 10, 0.5)
        t:SetPoint("TOPLEFT", h[2], -76)
        t:SetText(h[1])
        heads[#heads + 1] = t
    end
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", 14, -92)
    holder:SetPoint("BOTTOMRIGHT", -14, 14)
    local content = W.ScrollPage(holder)
    local rows = {}
    local empty = W.Text(holder, 12, 0.6)
    empty:SetPoint("TOPLEFT", 4, -14)
    empty:SetWidth(860)
    empty:SetWordWrap(true)

    function page:Refresh()
        local list, start = R.List(), R.Start()
        local due = R.Due(ns.Level())
        local hex = Hex()
        local r, g, b = W.Accent()
        if not level:HasFocus() then level:SetText(tostring(start)) end
        side.text:SetText(ns.SideText())
        how:Update()
        pick:Update()
        local saved = R.Saved()
        clear:SetShown(#list > 0)
        save:SetShown(#list > 0)
        as:SetShown(#list > 0 and saved ~= nil)
        rename:SetShown(saved ~= nil)
        delete:SetShown(saved ~= nil)
        export:SetShown(#list > 0)
        for _, t in ipairs(heads) do t:SetShown(#list > 0) end
        empty:SetShown(#list == 0)
        empty:SetText("No stops yet. Right-click a spot in the Spots tab and choose \"Add to route\", or let the addon suggest a route.\n\nPlanning for another character? Set its level and faction above, save the route here and load it there.\n\nWhen a level-up reaches the next stop, a line in the chat tells you, and > on the tracker takes you there.")
        local opt = { pace = ns.Engine.Pace(), plain = true }
        for i, e in ipairs(list) do
            local row = rows[i] or MakeRow(content, i)
            rows[i] = row
            row.e = e
            local s = e.spot
            row.from:SetText(e.from == e.to and tostring(e.from) or e.from .. "-" .. e.to)
            row.name:SetText((s.id == ns.cdb.active and hex .. "> |r" or "") .. s.name
                .. (ns.db.favs[s.id] and "  |cffffd200Favorite|r" or ""))
            row.sub:SetText(ns.ZoneName(s.map) .. (e.stop.auto and "   |cff888888suggested|r" or "")
                .. (s.side ~= "B" and ns.ViewSide() and s.side ~= ns.ViewSide() and "   |cffff7040other faction|r" or "")
                .. (due and due.stop == e.stop and "   " .. hex .. "now|r" or ""))
            row.mobs:SetText(("%d-%d"):format(s.lo, s.hi))
            local at = math.max(math.min(start, e.to), e.from)
            local sc, p = ns.Engine.Score(s, at, opt)
            local kind = ns.Engine.Fit(s, at)
            row.xp:SetText(sc <= 0 and "|cffff7040no XP|r" or ns.XPText(p) .. (kind == "hard" and " |cffff7040hard|r" or ""))
            row.up:SetAlpha(i > 1 and 1 or 0.3)
            row.down:SetAlpha(i < #list and 1 or 0.3)
            if due and due.stop == e.stop then W.SetBorder(row, r, g, b, 0.9) else W.SetBorder(row, 1, 1, 1, 0.06) end
            row:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, #list * ROW_H))
        holder.ScrollPaint()
    end
end
