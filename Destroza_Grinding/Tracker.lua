-- Destroza Grinding - Tracker: small frame while a spot is active
local _, ns = ...

local W

local T = {}
ns.Tracker = T

local frame, ticker

local function DB() return ns.db.tracker end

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
    local nxt = Mini(">", { "Next alternative", "Too crowded here? Sets the waypoint to the next spot of the list." }, function() ns.GoNext() end)
    nxt:SetPoint("RIGHT", close, "LEFT", 0, 0)

    frame.name = W.Text(frame, 12, 1)
    frame.name:SetPoint("TOPLEFT", 10, -8)
    frame.name:SetPoint("RIGHT", nxt, "LEFT", -4, 0)
    frame.where = W.Text(frame, 11, 0.7)
    frame.where:SetPoint("TOPLEFT", 10, -28)
    frame.where:SetPoint("RIGHT", -8, 0)
    frame.rate = W.Text(frame, 11, 0.9)
    frame.rate:SetPoint("TOPLEFT", 10, -50)
    frame.rate:SetPoint("RIGHT", -8, 0)
    frame:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then ns.Toggle("spots") end end)
    Place()
end

function T.Update()
    local spot = DB().enabled and ns.ActiveSpot()
    if not spot then
        if ticker then ticker:Cancel(); ticker = nil end
        if frame then frame:Hide() end
        return
    end
    if not frame then Build() end
    local r, g, b = W.Accent()
    local hex = ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
    frame.name:SetText(spot.name)
    local d, why = ns.Distance(spot)
    frame.where:SetText(("%s %.1f, %.1f  -  %s%s|r"):format(ns.ZoneName(spot.map), spot.x, spot.y,
        d and d < ns.HERE and hex or "|cffffffff", ns.FormatDistance(d, why)))
    local rate = ns.Session.Rate()
    if ns.Level() >= ns.MaxLevel() then
        frame.rate:SetText("Maximum level reached")
    elseif rate then
        frame.rate:SetText(("%s%s|r XP/h  -  level in %s%s|r"):format(hex, ns.Session.FormatXP(rate), hex,
            ns.Session.FormatTime(ns.Session.ToLevel() or 0)))
    else
        frame.rate:SetText(("|cff888888Mobs %d-%d - XP/h shows after a minute of kills|r"):format(spot.lo, spot.hi))
    end
    frame:Show()
    if not ticker then ticker = C_Timer.NewTicker(1, T.Update) end
end

function T.ResetPos()
    DB().pos = nil
    if frame then Place() end
end

function T.Init() T.Update() end
