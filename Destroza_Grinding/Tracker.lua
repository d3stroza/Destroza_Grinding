-- Destroza Grinding - Tracker: small frame with one big value and the others the
-- player chose next to it; "-" shrinks it to one line. The buttons show up
-- when the mouse is over it.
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

-- XP an hour with the rested bonus, while there is one
local function Rested()
    local _, _, xp = ns.Session.Rate()
    return xp and ns.Session.FormatXP(xp)
end

local SHORT = { run = "running", rate = "XP/h", gold = "gold/h", time = "to level", kills = "kills to level", xpkill = "XP/kill", kph = "kills/h", left = "XP left", progress = "of level", rested = "with rested" }

-- The labels for the option "Big value"
function T.Labels()
    local t = {}
    for i, v in ipairs(T.VALUES) do t[i] = v[2] end
    return t
end
function T.Big() for _, v in ipairs(T.VALUES) do if v[1] == DB().big then return v end end return T.VALUES[2] end
function T.SetBig(label) for _, v in ipairs(T.VALUES) do if v[2] == label then DB().big = v[1] end end T.Update() end

local function Hover()
    local on = frame:IsMouseOver()
    local a = on and 1 or DB().mini and 0.35 or 0
    local held = ns.Session.Paused()
    for _, b in ipairs(frame.buttons) do b:SetAlpha(held and b == frame.pause and 1 or a) end
    -- a long name makes room for them
    if frame.name then frame.name:SetPoint("RIGHT", frame, "RIGHT", (on or held) and -100 or -10, 0) end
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
        m:SetSize(20, 20)
        W.Skin(m, 1, 0.45, 0.17, 0.16, 0.15)
        m.text = W.Text(m, 14, 1)
        m.text:SetPoint("CENTER")
        m.text:SetText(text)
        m:SetScript("OnEnter", function(self) W.SetBorder(self, r, g, b, 1); self._bg:SetColorTexture(r * 0.45, g * 0.45, b * 0.45, 1); Hover() end)
        m:SetScript("OnLeave", function(self) W.SetBorder(self, 1, 1, 1, 0.45); self._bg:SetColorTexture(0.17, 0.16, 0.15, 1); Hover() end)
        m:SetScript("OnClick", onClick)
        W.Tip(m, tip[1], tip[2])
        return m
    end
    local close = Mini("x", { "End this spot", "Removes the waypoint and hides this frame." }, function() ns.Stop() end)
    close:SetPoint("TOPRIGHT", -4, -4)
    local size = Mini("-", { "Small / large", "Switches between one line with your values and the full frame." }, function()
        DB().mini = not DB().mini
        T.Update()
        ns.Refresh()
    end)
    -- left of the others, so it is not hit by accident
    local reset = Mini("", { "Restart measuring", "Starts XP, gold and kills per hour and the times and kills to level again. The values saved for each spot stay." },
        function() ns.Session.Restart() end)
    reset:SetPoint("RIGHT", size, "LEFT", -3, 0)
    local icon = reset:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\AddOns\\Destroza_Grinding\\Media\\reset")
    local pause = Mini("", { "Pause", "Stops the time: nothing counts until you click again. In a macro: /dgrind pause" },
        function() ns.Session.Pause() end)
    pause:SetPoint("RIGHT", reset, "LEFT", -3, 0)
    -- two bars, or a triangle while it is paused
    local function Bar(x, w, h)
        local t = pause:CreateTexture(nil, "ARTWORK")
        t:SetSize(w, h)
        t:SetPoint("LEFT", pause, "CENTER", x, 0)
        return t
    end
    local bars, arrow = { Bar(-4, 3, 10), Bar(1, 3, 10) }, {}
    for i = 0, 4 do arrow[i + 1] = Bar(-4 + i * 2, 2, 10 - i * 2) end
    function pause:Draw()
        local held = ns.Session.Paused()
        for _, t in ipairs(bars) do t:SetColorTexture(1, 1, 1, 1); t:SetShown(not held) end
        for _, t in ipairs(arrow) do t:SetColorTexture(1, 0.69, 0.25, 1); t:SetShown(held) end
    end
    frame.close, frame.size, frame.pause = close, size, pause
    frame.buttons = { close, size, reset, pause }

    frame.name = W.Text(frame, 11, 0.75)
    frame.name:SetPoint("TOPLEFT", 12, -8)
    frame.name:SetPoint("RIGHT", frame, "RIGHT", -10, 0)
    frame.big = W.Text(frame, 28, 1)
    frame.bigLabel = W.Text(frame, 11, 0.55)
    frame.rested = W.Text(frame, 11, 0.55)
    frame.rested:SetPoint("TOPLEFT", frame.bigLabel, "BOTTOMLEFT", 0, -3)
    frame.line2 = frame:CreateTexture(nil, "ARTWORK")
    frame.line2:SetColorTexture(1, 1, 1, 0.12)
    frame.line2:SetWidth(1)
    frame:SetScript("OnEnter", Hover)
    frame:SetScript("OnLeave", Hover)
    frame.rows = {}
    frame.line = W.Text(frame, 12, 0.9)   -- the one line of the small version
    frame.line:SetPoint("LEFT", 10, 0)
    frame:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then ns.Toggle("spots") end end)
    -- a click on the name opens the window to choose a spot; dragging still moves the tracker
    local pick = CreateFrame("Button", nil, frame)
    pick:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pick:RegisterForDrag("LeftButton")
    pick:SetScript("OnDragStart", function() frame:GetScript("OnDragStart")(frame) end)
    pick:SetScript("OnDragStop", function() frame:GetScript("OnDragStop")(frame) end)
    pick:SetScript("OnClick", function()
        local spot = ns.ActiveSpot()
        if spot then ns.ShowSpot(spot, ns.Level()) else ns.Toggle("spots") end
    end)
    pick:SetScript("OnEnter", function() frame.name:SetTextColor(W.Accent()); Hover() end)
    pick:SetScript("OnLeave", function() frame.name:SetTextColor(1, 1, 1, 0.75); Hover() end)
    W.Tip(pick, "Choose a spot", "Opens the window with all spots.")
    frame.pick = pick
    Place()
end

local PAUSED = "|cffffb040Paused|r"

-- One line: only the values
local function DrawMini(hex, keys)
    local parts = {}
    for _, v in ipairs(keys) do
        local more = v[1] == "rate" and Rested()
        parts[#parts + 1] = ("%s%s|r %s%s"):format(hex, Value(v[1]) or "--", v[3], more and " |cff888888(" .. more .. " rested)|r" or "")
    end
    frame.line:SetText((ns.Session.Paused() and PAUSED .. "  " or "") .. (#parts > 0 and table.concat(parts, "  |cff666666-|r  ") 
        or ns.Level() >= ns.MaxLevel() and "|cff888888Max level - no XP to measure|r" or "|cff888888No values chosen (Options)|r"))
    -- in steps, so that the frame does not twitch with every digit
    frame:SetSize(math.ceil((frame.line:GetStringWidth() + 90) / 10) * 10, 24)
    frame.size:SetPoint("RIGHT", -4, 0)
end

-- One big value on the left, the others small on the right
local TOP, ROW, LEFT, SIDE = 28, 16, 104, 138
local function DrawFull(hex, keys, spot)
    local held = ns.Session.Paused() and PAUSED .. "  " or ""
    if spot then
        frame.name:SetText(held .. spot.name)
        frame.size:SetPoint("RIGHT", frame.close, "LEFT", -3, 0)
    else
        frame.name:SetText(held .. "No spot - click to choose")
        frame.size:SetPoint("TOPRIGHT", -4, -4)
    end
    local top = ns.Level() >= ns.MaxLevel()
    local big = T.Big()
    local text = not top and Value(big[1])
    frame.big:SetText(top and "|cff888888Max|r" or text and hex .. text .. "|r" or "|cff888888--|r")
    frame.bigLabel:SetText(top and "no XP to measure" or SHORT[big[1]])
    -- with the rested bonus: small, below the value that tells how good the spot is
    local more = not top and Rested()
    local below = more and big[1] == "rate"
    frame.rested:SetText(below and more .. " with rested" or "")
    -- in steps, so that the frame does not twitch with every digit
    local left = math.max(LEFT, math.ceil((math.max(frame.big:GetStringWidth(), below and frame.rested:GetStringWidth() or 0) + 28) / 12) * 12)
    local rest = {}
    for _, v in ipairs(keys) do
        if v[1] ~= big[1] then
            rest[#rest + 1] = v
            if v[1] == "rate" and more then rest[#rest + 1] = { "rested" } end
        end
    end
    local body = math.max(below and 60 or 46, #rest * ROW)
    frame.big:ClearAllPoints()
    frame.big:SetPoint("LEFT", frame, "TOPLEFT", 12, -TOP - body / 2 + (below and 13 or 7))
    frame.bigLabel:ClearAllPoints()
    frame.bigLabel:SetPoint("TOPLEFT", frame.big, "BOTTOMLEFT", 0, -2)
    frame.line2:ClearAllPoints()
    frame.line2:SetPoint("TOPLEFT", left, -TOP)
    frame.line2:SetHeight(body)
    frame.line2:SetShown(#rest > 0)
    local y = -TOP - (body - #rest * ROW) / 2 - 2
    for i, v in ipairs(rest) do
        local row = frame.rows[i]
        if not row then
            row = { l = W.Text(frame, 11, 0.55), r = W.Text(frame, 12, 1) }
            row.r:SetJustifyH("RIGHT")
            frame.rows[i] = row
        end
        row.l:ClearAllPoints()
        row.l:SetPoint("TOPLEFT", left + 12, y)
        row.r:ClearAllPoints()
        row.r:SetPoint("TOPRIGHT", -12, y + 1)
        row.l:SetText(SHORT[v[1]])
        row.r:SetText(v[1] == "rested" and "|cff888888" .. more .. "|r" or Value(v[1]) or "|cff888888--|r")
        row.l:Show()
        row.r:Show()
        y = y - ROW
    end
    for i = #rest + 1, #frame.rows do frame.rows[i].l:Hide(); frame.rows[i].r:Hide() end
    frame:SetSize(#rest > 0 and left + SIDE or math.max(left, 170), TOP + body + 12)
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
    local hex = ns.Session.Paused() and "|cffffb040" or ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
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
    frame.big:SetShown(not mini)
    frame.bigLabel:SetShown(not mini)
    frame.rested:SetShown(not mini)
    frame.pick:ClearAllPoints()
    frame.pick:SetPoint("TOPLEFT", 2, 0)
    frame.pick:SetPoint("BOTTOMRIGHT", mini and frame.line or frame, mini and "BOTTOMRIGHT" or "TOPRIGHT", mini and 0 or -80, mini and -4 or -26)
    if mini then frame.line2:Hide() end
    frame.line:SetShown(mini)
    frame.close:SetShown(not mini and spot ~= nil)
    if mini then for _, row in ipairs(frame.rows) do row.l:Hide(); row.r:Hide() end end
    if mini then DrawMini(hex, keys) else DrawFull(hex, keys, spot) end
    frame:Show()
    frame.pause:Draw()
    Hover()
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
