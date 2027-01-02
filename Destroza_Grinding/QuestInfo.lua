-- Destroza Grinding - QuestInfo: the quests that want the mobs of a spot
local _, ns = ...

local Q = {}
ns.Quests = Q
Q.ROW_H = 18

local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }

local function Done(id) return C_QuestLog.IsQuestFlaggedCompleted(id) and true or false end
local function InLog(id) return C_QuestLog.IsOnQuest(id) and true or false end

local function NameOf(id)
    local q = ns.QUESTS[id]
    return q and q.n or ns.QUEST_NAMES[id] or "another quest"
end

-- The quest that has to be done first, nil when nothing is missing
local function Missing(q)
    for _, id in ipairs(q.all or {}) do
        if id > 0 and not Done(id) then return id end
    end
    if q.any then
        for _, id in ipairs(q.any) do if Done(id) then return nil end end
        return q.any[1]
    end
end

-- "log", "ready", "open", "later" (and the quest that comes first); nil = not for you
local function State(id, q, level)
    if InLog(id) then
        return C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) and "ready" or "log"
    end
    if Done(id) and not q.rep then return nil end
    local side = ns.Side()
    if side and q.s ~= "B" and q.s ~= side then return nil end
    if q.c then
        local _, class = UnitClass("player")
        local bit = CLASS_BIT[class]
        if not bit or math.floor(q.c / bit) % 2 == 0 then return nil end
    end
    if q.r > level or q.l <= level - ns.Engine.GreyDiff(level) then return nil end
    if q.nx and (Done(q.nx) or InLog(q.nx)) then return nil end
    for _, other in ipairs(q.ex or {}) do
        if Done(other) or InLog(other) then return nil end
    end
    if q.un and Done(q.un) or q.off and InLog(q.off) then return nil end
    if q.pa and not InLog(q.pa) then
        if Done(q.pa) then return nil end
        return "later", q.pa
    end
    if q.sw and not (InLog(q.sw) or Done(q.sw)) then return "later", q.sw end
    local first = Missing(q)
    if first then return "later", first end
    return "open"
end

-- Way from the spot to the quest giver: in the same zone?, yards (nil = unknown)
local function Way(spot, q)
    if q.m ~= spot.map then return false end
    local z = ns.ZONES[spot.map]
    if not (z and z[2]) then return true end
    return true, (((q.x - spot.x) * z[2]) ^ 2 + ((q.y - spot.y) * z[3]) ^ 2) ^ 0.5 / 100
end

local ORDER = { log = 1, open = 2, ready = 3, later = 4 }

-- { { id, q, state, first, mobs = { { name, drop, item }, ... } }, ... }
function Q.ForSpot(spot, level)
    if ns.LoadQuests then ns.LoadQuests() end
    local list, byId = {}, {}
    for i, mob in ipairs(spot.ids or {}) do
        for _, m in ipairs(ns.MOB_QUESTS[mob] or {}) do
            local id = m[1]
            local e = byId[id]
            if e == nil then
                local q = ns.QUESTS[id]
                local state, first = State(id, q, level)
                e = state and { id = id, q = q, state = state, first = first, mobs = {} } or false
                byId[id] = e
                if e then
                    e.near, e.yards = Way(spot, q)
                    list[#list + 1] = e
                end
            end
            if e then e.mobs[#e.mobs + 1] = { spot.mobs[i] or "?", m[2], m[3] } end
        end
    end
    table.sort(list, function(a, b)
        if a.state ~= b.state then return ORDER[a.state] < ORDER[b.state] end
        if a.state == "open" and a.near ~= b.near then return a.near end
        if a.q.l ~= b.q.l then return a.q.l < b.q.l end
        return a.id < b.id
    end)
    return list
end

-- Quests you can work on here: in your log or available; and only the available ones
function Q.Count(spot, level)
    local n, open = 0, 0
    for _, e in ipairs(Q.ForSpot(spot, level)) do
        if e.state == "log" or e.state == "open" then n = n + 1 end
        if e.state == "open" then open = open + 1 end
    end
    return n, open
end

-- Signs in strong colors: yellow ! = you can take it, orange ! = another quest
-- comes first, blue ? = in your log, green ? = ready to turn in, grey ! = your
-- level is too low
local MEDIA = "Interface\\AddOns\\Destroza_Grinding\\Media\\"
Q.SIGN = { open = { 1, 0.84, 0.04 }, later = { 1, 0.43, 0.12 }, log = { 0.31, 0.75, 1 }, ready = { 0.24, 1, 0.35 }, low = { 0.6, 0.6, 0.6 } }
function Q.PaintIcon(tex, state)
    local c = Q.SIGN[state] or Q.SIGN.open
    tex:SetTexture(MEDIA .. ((state == "log" or state == "ready") and "questin" or "quest"))
    tex:SetVertexColor(c[1], c[2], c[3], 1)
end
-- the same inside a text
function Q.TextIcon(state, size)
    local c = Q.SIGN[state]
    return ("|T%s%s:%d:%d:0:0:64:64:0:64:0:64:%d:%d:%d|t"):format(MEDIA, (state == "log" or state == "ready") and "questin" or "quest",
        size, size, c[1] * 255, c[2] * 255, c[3] * 255)
end

-------------------------------------------------------------------------------
-- One line in the window
-------------------------------------------------------------------------------
-- From the spot to the quest giver; another zone by its name
local function WhereText(e)
    if e.q.i then return "|cffffffffdrops here|r" end
    if not e.q.m then return nil end
    if not e.near then return "|cffff9040" .. ns.ZoneName(e.q.m) .. "|r" end
    if not e.yards then return "|cffffffffthis zone|r" end
    return "|cffffffff" .. (e.yards < 1000 and ("%d yd"):format(e.yards) or ("%.1fk yd"):format(e.yards / 1000)) .. "|r"
end

-- parts of a chain often share one name
local function Before(e)
    local name = NameOf(e.first)
    if e.first == e.q.pa then return "Only with: " .. name end
    if name ~= e.q.n then return "After: " .. name end
    local prev = ns.QUESTS[e.first]
    return "After its previous part" .. (prev and (" [%d]"):format(prev.l) or "")
end

-- The sign in front says the rest
local function StateText(e)
    if e.state == "log" then return "|cffaaaaaain your log|r"
    elseif e.state == "ready" then return "|cffffd200turn in|r"
    elseif e.state == "open" then return WhereText(e) or "" end
    return ""
end

local STATE = { log = "In your log", ready = "Ready to turn in", open = "Available", later = "Not yet available" }

local function Starter(q)
    if q.i then return "Starts with an item that drops here: " .. q.i end
    if not q.g then return nil end
    return q.m and ("%s - %s %.1f, %.1f"):format(q.g, ns.ZoneName(q.m), q.x, q.y) or q.g
end

local function CanGo(e) return e.state == "open" and e.q.m ~= nil end

local function ShowTip(row)
    local e = row.e
    local q = e.q
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(q.n, 1, 0.82, 0)
    if e.state == "later" then GameTooltip:AddLine(STATE.later .. ". " .. Before(e), 1, 0.6, 0.2, true)
    else GameTooltip:AddLine(STATE[e.state], 1, 1, 1) end
    GameTooltip:AddLine(("Level %d, from level %d%s%s"):format(q.l, q.r,
        q.xp and (", about %d XP"):format(q.xp) or "", q.rep and ", repeatable" or ""), 0.7, 0.7, 0.7)
    if q.t then GameTooltip:AddLine(q.t, 1, 1, 1, true) end
    GameTooltip:AddLine(" ")
    for _, m in ipairs(e.mobs) do
        local what = "kill"
        if m[3] then
            what = (ns.QUEST_ITEMS[m[3]] or "item") .. (m[2] > 0 and (" %d%%"):format(m[2]) or "")
        end
        GameTooltip:AddDoubleLine(m[1], what, 0.85, 0.85, 0.85, 0.85, 0.85, 0.85)
    end
    local from = Starter(q)
    if from then GameTooltip:AddLine(from, 0.7, 0.7, 0.7, true) end
    if e.q.m then GameTooltip:AddLine("From the spot to the quest giver: " .. (e.near and WhereText(e) or "|cffff9040other zone|r"), 0.7, 0.7, 0.7) end
    if CanGo(e) then GameTooltip:AddLine("Click: waypoint to the quest giver", 0.6, 0.8, 1) end
    GameTooltip:Show()
end

-- map: a MapView that shows the quest giver while the mouse is on the row
function Q.Row(parent, map)
    local W = ns.W
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(Q.ROW_H)
    row.hl = row:CreateTexture(nil, "BACKGROUND")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.05)
    row.hl:Hide()
    row.state = W.Text(row, 11, 0.9)
    row.state:SetPoint("RIGHT", -2, 0)
    row.state:SetJustifyH("RIGHT")
    row.name = W.Text(row, 11, 0.95)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 0, 0)
    row.name:SetPoint("LEFT", 20, 0)
    row.name:SetPoint("RIGHT", row.state, "LEFT", -6, 0)
    row:SetScript("OnEnter", function(self)
        self.hl:Show()
        ShowTip(self)
        if map and self.e.q.m and self.e.q.g then map:ShowGiver(self.e.q, self.e.state) end
    end)
    local function Leave(self)
        self.hl:Hide()
        if map then map:HideGiver() end
    end
    row:SetScript("OnLeave", function(self) Leave(self); GameTooltip_Hide() end)
    row:SetScript("OnHide", Leave)
    row:SetScript("OnClick", function(self)
        local q = self.e.q
        if not CanGo(self.e) then return end
        local text = ("%s: %s"):format(q.n, Starter(q))
        ns.Print(ns.SetWaypoint(q) and "Waypoint set. " .. text or text)
    end)
    function row:Set(e)
        self.e = e
        self.name:SetText(("|cff999999[%d]|r %s"):format(e.q.l, e.q.n))
        self.name:SetAlpha(e.state == "later" and 0.6 or 1)
        self.state:SetText(StateText(e))
        Q.PaintIcon(self.icon, e.state)
    end
    return row
end
