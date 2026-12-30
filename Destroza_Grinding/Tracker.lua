-- Destroza Grinding - Tracker: small frame with the active spot and the values
-- the player chose; "-" shrinks it to one line
local _, ns = ...

local W

local T = {}
ns.Tracker = T

local frame, ticker

local function DB() return ns.db.tracker end

-- The values the player can choose: key, label, unit in the one-line version
T.VALUES = {
    { "run", "Time running", "running" }, { "rate", "XP per hour", "XP/h" }, { "gold", "Gold per hour", "/h" }, { "time", "Time to level", "to level" }, { "kills", "Kills to level", "kills to level" },
    { "xpkill", "XP per kill", "XP/kill" }, { "kph", "Kills per hour", "kills/h" }, { "left", "XP to level", "XP left" },
    { "progress", "Level progress", "of level" },
}

-- nil = not known yet (no kills so far)
local function Value(key)
    local S = ns.Session
    if key == "rate" or key == "kph" then
        local xp, kills = S.Rate()
        return xp and (key == "rate" and S.FormatXP(xp) or ("%d"):format(kills + 0.5))
    elseif key == "run" then
        local s = S.Running()
        return s and S.FormatClock(s)
    elseif key == "gold" then
        local copper = S.GoldRate()
        return copper and ns.Gold.Format(copper)
    elseif key == "time" then
        local s = S.ToLevel()
        return s and S.FormatTime(s)
    elseif key == "kills" then
        local n = S.KillsToLevel()
        return n and tostring(n)
    elseif key == "xpkill" then
        local xp = S.XPPerKill()
        return xp and S.FormatXP(xp)
    elseif key == "left" then
        return S.FormatXP(S.XPLeft())
    elseif key == "progress" then
        local max = UnitXPMax("player") or 0
        return max > 0 and ("%.1f%%"):format((UnitXP("player") or 0) / max * 100) or nil
    end
end

local function Place()
    frame:ClearAllPoints()
    local p = DB().pos
    if p then
        frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -140)
    end
end

local function Build()
    W = ns.W
    frame = CreateFrame("Frame", "Destroza_GrindingTracker", UIParent)
    frame:SetSize(270, 74)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) if not DB().locked then self:StartMoving() end end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local pt, _, rel, x, y = self:GetPoint(1)
        DB().pos = { pt, rel, x, y }
    end)
    W.Skin(frame, 0.9, 0.1)
    local r, g, b = W.Accent()
    local bar = frame:CreateTexture(nil, "ARTWORK")
    bar:SetColorTexture(r, g, b, 0.9)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(2)

    local function Mini(text, tip, onClick)
        local m = CreateFrame("Button", nil, frame)
        m:SetSize(18, 18)
        m.text = W.Text(m, 13, 0.6)
        m.text:SetPoint("CENTER")
        m.text:SetText(text)
        m:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1, 1) end)
        m:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1, 0.6) end)
        m:SetScript("OnClick", onClick)
        W.Tip(m, tip[1], tip[2])
        return m
    end
    local close = Mini("x", { "End this spot", "Removes the waypoint and hides this frame." }, function() ns.Stop() end)
    close:SetPoint("TOPRIGHT", -4, -4)
    local nxt = Mini(">", { "Next spot", "Goes to the stop of your route if one is due. Otherwise the next alternative of the list, when it is too crowded here." }, function() ns.GoNext() end)
    nxt:SetPoint("RIGHT", close, "LEFT", 0, 0)
    local size = Mini("-", { "Small / large", "Switches between one line with your values and the full frame." }, function()
        DB().mini = not DB().mini
        T.Update()
        ns.Refresh()
    end)
    -- left of the others, so it is not hit by accident
    local reset = Mini("", { "Restart measuring", "Starts XP, gold and kills per hour and the times and kills to level again. The values saved for each spot stay." },
        function() ns.Session.Restart() end)
    reset:SetPoint("RIGHT", size, "LEFT", 0, 0)
    local icon = reset:CreateTexture(nil, "ARTWORK")
    icon:SetSize(13, 13)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\AddOns\\Destroza_Grinding\\Media\\reset")
    icon:SetAlpha(0.6)
    reset:HookScript("OnEnter", function() icon:SetAlpha(1) end)
    reset:HookScript("OnLeave", function() icon:SetAlpha(0.6) end)
    frame.close, frame.nxt, frame.size = close, nxt, size

    frame.name = W.Text(frame, 12, 1)
    frame.name:SetPoint("TOPLEFT", 10, -8)
    frame.name:SetPoint("RIGHT", reset, "LEFT", -4, 0)
    frame.where = W.Text(frame, 11, 0.7)
    frame.where:SetPoint("TOPLEFT", 10, -28)
    frame.where:SetPoint("RIGHT", -8, 0)
    frame.rows = {}
    frame.line = W.Text(frame, 12, 0.9)   -- the one line of the small version
    frame.line:SetPoint("LEFT", 10, 0)
    frame:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then ns.Toggle("spots") end end)
    Place()
end

-- One line: only the values
local function DrawMini(hex, keys)
    local parts = {}
    for _, v in ipairs(keys) do
        parts[#parts + 1] = ("%s%s|r %s"):format(hex, Value(v[1]) or "--", v[3])
    end
    frame.line:SetText(#parts > 0 and table.concat(parts, "  |cff666666-|r  ") 
        or ns.Level() >= ns.MaxLevel() and "|cff888888Max level - no XP to measure|r" or "|cff888888No values chosen (Options)|r")
    -- in steps, so that the frame does not twitch with every digit
    frame:SetSize(math.ceil((frame.line:GetStringWidth() + 56) / 10) * 10, 24)
    frame.size:SetPoint("RIGHT", -4, 0)
end

local function DrawFull(hex, keys, spot)
    if spot then
        frame.name:SetText(spot.name)
        local d, why = ns.Distance(spot)
        frame.where:SetText(("%s %.1f, %.1f  -  %s%s|r"):format(ns.ZoneName(spot.map), spot.x, spot.y,
            d and d < ns.HERE and hex or "|cffffffff", ns.FormatDistance(d, why)))
        frame.size:SetPoint("RIGHT", frame.nxt, "LEFT", 0, 0)
    else
        frame.name:SetText("Grinding")
        frame.where:SetText("|cff888888No active spot - right-click to choose one|r")
        frame.size:SetPoint("TOPRIGHT", -4, -4)
    end
    local y = -48
    for i, v in ipairs(keys) do
        local row = frame.rows[i]
        if not row then
            row = { l = W.Text(frame, 11, 0.6), r = W.Text(frame, 11, 1) }
            row.l:SetPoint("TOPLEFT", 10, y)
            row.r:SetPoint("TOPRIGHT", -10, y)
            frame.rows[i] = row
        end
        row.l:SetText(v[2])
        row.r:SetText(Value(v[1]) and hex .. Value(v[1]) .. "|r" or "|cff888888--|r")
        row.l:Show()
        row.r:Show()
        y = y - 16
    end
    frame:SetSize(270, #keys > 0 and 8 - y or 50)
end

function T.Update()
    local spot = ns.ActiveSpot()
    if not DB().enabled or not (spot or DB().always) then
        if ticker then ticker:Cancel(); ticker = nil end
        if frame then frame:Hide() end
        ns.Session.Watch(false)
        return
    end
    ns.Session.Watch(true)
    if not frame then Build() end
    local r, g, b = W.Accent()
    local hex = ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
    local keys = {}
    if ns.Level() < ns.MaxLevel() then
        for _, v in ipairs(T.VALUES) do
            if DB().show[v[1]] then keys[#keys + 1] = v end
        end
    end
    local mini = DB().mini
    frame.size:ClearAllPoints()
    frame.size.text:SetText(mini and "+" or "-")
    frame.name:SetShown(not mini)
    frame.where:SetShown(not mini)
    frame.line:SetShown(mini)
    frame.close:SetShown(not mini and spot ~= nil)
    frame.nxt:SetShown(not mini and spot ~= nil)
    for i, row in ipairs(frame.rows) do
        row.l:SetShown(not mini and i <= #keys)
        row.r:SetShown(not mini and i <= #keys)
    end
    if mini then DrawMini(hex, keys) else DrawFull(hex, keys, spot) end
    frame:Show()
    if not ticker then ticker = C_Timer.NewTicker(1, T.Update) end
end

function T.IsShown() return frame ~= nil and frame:IsShown() end

-- Right-click on the minimap button
function T.Toggle()
    if T.IsShown() then
        DB().enabled = false
    else
        DB().enabled = true
        if not ns.ActiveSpot() then DB().always = true end
        ns.HideWindow()
    end
    ns.Refresh()
end

function T.ResetPos()
    DB().pos = nil
    if frame then Place() end
end

function T.Init() T.Update() end
