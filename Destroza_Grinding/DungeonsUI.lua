-- Destroza Grinding - DungeonsUI: the Dungeons tab. Left the dungeons, in the
-- middle the map and the quest under the mouse, right the quests and their XP.
local _, ns = ...
local W, D = ns.W, ns.Dungeons

local U = {}
ns.DungeonsUI = U

local LEFT_W, RIGHT_W, GAP = 262, 448, 12
local ROW_H, DUN_H = 21, 21
local GREEN, GOLD, ORANGE, GREY = "|cff3dff5a", "|cffffd60a", "|cffff8c3c", "|cff8f8f8f"

local function Hex()
    local r, g, b = W.Accent()
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function K(n) return n >= 10000 and ("%.1fK"):format(n / 1000) or D.Num(n) end
local function Pct(n, max) return ("%d%%"):format(n / max * 100 + 0.5) end

-- "31-40", "33"
local function Lv(d) return d.lo == d.hi and tostring(d.lo) or d.lo .. "-" .. d.hi end

function U.Build(page, width, height)
    local who, dun, entry           -- for whom, the dungeon and the quest that are selected
    local hover                     -- the quest under the mouse
    local listed = {}               -- the lines on the right

    ---------------------------------------------------------------------------
    -- Left: whom it is for, and the dungeons
    ---------------------------------------------------------------------------
    local left = CreateFrame("Frame", nil, page)
    left:SetPoint("TOPLEFT", GAP, -GAP)
    left:SetSize(LEFT_W, height - 2 * GAP)
    local label = W.Text(left, 12, 0.6)
    label:SetPoint("TOPLEFT", 2, -5)
    label:SetText("For level")
    local level = W.Input(left, 40, 22)
    level:SetPoint("TOPLEFT", 62, 0)
    level:SetJustifyH("CENTER")
    level:SetNumeric(true)
    level:SetMaxLetters(2)
    W.Tip(level, "For level", "Yours by default. Type another level to look at it for a twink: then no quest counts as done. Enter applies it.")
    local function Apply()
        local n = tonumber(level:GetText())
        if n and n > 0 then D.SetLevel(n) end
        page:Refresh()
    end
    level:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    level:HookScript("OnEditFocusLost", Apply)
    local side = W.Button(left, "", 74, 22, ns.SwitchSide, "Whose quests are shown. Click for the other faction.")
    side:SetPoint("LEFT", level, "RIGHT", 6, 0)
    local mine = W.Button(left, "My level", 62, 22, function() D.SetLevel(nil) ns.viewSide = nil ns.Refresh() end, "Back to this character, with the quests you have done and those in your log.")
    mine:SetPoint("LEFT", side, "RIGHT", 6, 0)
    local head = W.Text(left, 10, 0.5)
    head:SetPoint("TOPLEFT", 2, -32)
    head:SetText("Dungeon")
    local head2 = W.Text(left, 10, 0.5)
    head2:SetPoint("TOPRIGHT", -44, -32)
    head2:SetText("quest XP of a run")

    local box = CreateFrame("Frame", nil, left)
    box:SetPoint("TOPLEFT", 0, -46)
    box:SetPoint("BOTTOMRIGHT")
    W.Skin(box, 0.25, 0.06, 0, 0, 0)
    W.ScrollPage(box)
    local buttons = {}
    local function Button(i)
        local b = buttons[i]
        if b then return b end
        b = CreateFrame("Button", nil, box.content)
        b:SetHeight(DUN_H)
        b:SetPoint("TOPLEFT", 1, -(i - 1) * DUN_H - 3)
        b:SetPoint("RIGHT", 0, 0)
        b.on = b:CreateTexture(nil, "BACKGROUND")
        b.on:SetAllPoints()
        b.bar = b:CreateTexture(nil, "ARTWORK")
        b.bar:SetPoint("TOPLEFT")
        b.bar:SetPoint("BOTTOMLEFT")
        b.bar:SetWidth(2)
        b.pct = W.Text(b, 11, 1)
        b.pct:SetPoint("RIGHT", -6, 0)
        b.pct:SetWidth(36)
        b.pct:SetJustifyH("RIGHT")
        b.xp = W.Text(b, 11, 0.9)
        b.xp:SetPoint("RIGHT", -44, 0)
        b.xp:SetWidth(46)
        b.xp:SetJustifyH("RIGHT")
        b.lv = W.Text(b, 10, 0.5)
        b.lv:SetPoint("LEFT", 8, 0)
        b.lv:SetWidth(34)
        b.name = W.Text(b, 11, 1)
        b.name:SetPoint("LEFT", 42, 0)
        b.name:SetPoint("RIGHT", b.xp, "LEFT", -2, 0)
        b:SetScript("OnClick", function(self)
            ns.db.dungeon, entry, hover = self.e.d.id, nil, nil
            page:Refresh()
        end)
        b:SetScript("OnEnter", function(self)
            if self.e.d ~= dun then self.on:SetColorTexture(1, 1, 1, 0.05) end
            local s = self.e.sum
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.e.d.n, 1, 1, 1)
            GameTooltip:AddLine(("Mobs %s, %s"):format(Lv(self.e.d), self.e.d.m and ns.ZoneName(self.e.d.m) or "?"), 0.7, 0.7, 0.7)
            local function Line(text, xp, n) if n > 0 then GameTooltip:AddDoubleLine(text .. " (" .. n .. ")", D.Num(xp) .. " XP", 0.85, 0.85, 0.85, 1, 1, 1) end end
            Line("Run now", s.now, s.nNow)
            Line("Quests needed before", s.pre, s.nPre)
            Line("More in the dungeon after them", s.more, s.nMore)
            Line("Follow-ups outside", s.after, s.nAfter)
            if s.nLow > 0 then GameTooltip:AddLine(("%d quests need a higher level, all from level %d on"):format(s.nLow, s.from), 0.6, 0.6, 0.6) end
            if s.nDone > 0 then GameTooltip:AddLine(("%d quests done"):format(s.nDone), 0.6, 0.6, 0.6) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self)
            if self.e.d ~= dun then self.on:SetColorTexture(1, 1, 1, 0) end
            GameTooltip_Hide()
        end)
        buttons[i] = b
        return b
    end

    ---------------------------------------------------------------------------
    -- Middle: the map and the quest
    ---------------------------------------------------------------------------
    local midW = width - LEFT_W - RIGHT_W - 4 * GAP
    local map = ns.MapView.Create(page, midW)
    map:SetPoint("TOPLEFT", GAP + LEFT_W + GAP, -GAP)
    local marks = {}
    local function Mark(i)
        local m = marks[i]
        if m then return m end
        m = CreateFrame("Frame", nil, map)
        m.tex = m:CreateTexture(nil, "OVERLAY")
        m.tex:SetAllPoints()
        m.bg = m:CreateTexture(nil, "ARTWORK")
        m.bg:SetColorTexture(0.05, 0.04, 0.03, 0.9)
        m.text = W.Text(m, 11, 1)
        m.bg:SetPoint("TOPLEFT", m.text, "TOPLEFT", -5, 3)
        m.bg:SetPoint("BOTTOMRIGHT", m.text, "BOTTOMRIGHT", 5, -3)
        marks[i] = m
        return m
    end
    local caption = W.Text(map, 12, 1)
    local capBg = map:CreateTexture(nil, "BACKGROUND")
    capBg:SetColorTexture(0.05, 0.04, 0.03, 0.85)
    local capFrame = CreateFrame("Frame", nil, map)
    capFrame:SetAllPoints()
    capFrame:SetFrameLevel(map:GetFrameLevel() + 45)
    caption:SetParent(capFrame)
    capBg:SetParent(capFrame)
    caption:SetPoint("TOPLEFT", 10, -9)
    capBg:SetPoint("TOPLEFT", caption, "TOPLEFT", -6, 4)
    capBg:SetPoint("BOTTOMRIGHT", caption, "BOTTOMRIGHT", 6, -4)

    local function DrawMap(e)
        local q = e and e.q
        -- the zone of the giver; inside the dungeon or without a place: the entrance
        local zone = q and q.m or dun.m
        if not zone then return end
        map:Draw(zone, {})
        local n, w, h = 0, map:GetWidth(), map:GetHeight()
        local function Put(x, y, size, lvl, text, paint)
            n = n + 1
            local m = Mark(n)
            m:SetSize(size, size)
            m:SetFrameLevel(map:GetFrameLevel() + lvl)
            m:ClearAllPoints()
            m:SetPoint("CENTER", map, "TOPLEFT", x / 100 * w, -y / 100 * h)
            paint(m.tex)
            m.text:SetText(text or "")
            m.bg:SetShown(text ~= nil)
            m.text:ClearAllPoints()
            if x > 55 then m.text:SetPoint("RIGHT", m, "LEFT", -6, 0) else m.text:SetPoint("LEFT", m, "RIGHT", 6, 0) end
            m:Show()
        end
        if dun.m == zone then
            Put(dun.x, dun.y, q and 15 or 20, 12, not (q and q.m) and dun.n or nil, function(t)
                t:SetTexture("Interface\\AddOns\\Destroza_Grinding\\Media\\toggle-knob")
                t:SetVertexColor(0.72, 0.42, 1, 1)
            end)
        end
        for _, o in ipairs(listed) do
            if o ~= e and o.q.m == zone and not (q and o.q.g == q.g) then
                Put(o.q.x, o.q.y, 15, 14, nil, function(t) ns.Quests.PaintIcon(t, o.state) end)
            end
        end
        if q and q.em == zone and (q.e ~= q.g or not q.m) then
            Put(q.ex_, q.ey, 22, 20, "Turn in: " .. q.e, function(t) ns.Quests.PaintIcon(t, "ready") end)
        end
        if q and q.m then
            Put(q.x, q.y, 30, 25, q.g, function(t) ns.Quests.PaintIcon(t, (e.state == "log" or e.state == "ready") and "open" or e.state) end)
        end
        for i = n + 1, #marks do marks[i]:Hide() end
        caption:SetText(ns.ZoneName(zone) .. (q and not q.m and (q.d and "  |cffb56bffstarts inside the dungeon|r" or q.i and "  |cffb56bffstarts with an item from inside|r") or ""))
    end

    local info = CreateFrame("Frame", nil, page)
    info:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -GAP)
    info:SetSize(midW, height - 3 * GAP - map:GetHeight())
    W.Skin(info, 0.25, 0.06, 0, 0, 0)
    info.icon = info:CreateTexture(nil, "ARTWORK")
    info.icon:SetSize(26, 26)
    info.icon:SetPoint("TOPLEFT", 10, -10)
    info.name = W.Text(info, 15, 1)
    info.name:SetPoint("TOPLEFT", 42, -11)
    info.xp = W.Text(info, 15, 1)
    info.xp:SetPoint("TOPRIGHT", -12, -11)
    info.xp:SetJustifyH("RIGHT")
    info.name:SetPoint("RIGHT", info.xp, "LEFT", -8, 0)
    info.sub = W.Text(info, 11, 0.65)
    info.sub:SetPoint("TOPLEFT", 42, -31)
    info.text = W.Text(info, 12, 0.95)
    info.text:SetPoint("TOPLEFT", 12, -52)
    info.text:SetWidth(midW - 24)
    info.text:SetJustifyH("LEFT")
    info.text:SetJustifyV("TOP")
    if info.text.SetWordWrap then info.text:SetWordWrap(true) end
    if info.text.SetSpacing then info.text:SetSpacing(3) end
    local function Place(id, m, x, y, name)
        local q = { name = name, map = m, x = x, y = y }
        ns.Print((ns.SetWaypoint(q) and "Waypoint set: " or "") .. ("%s - %s %.1f, %.1f"):format(name, ns.ZoneName(m), x, y))
    end
    local toGiver = W.Button(info, "Waypoint: quest giver", 150, 22, function()
        local q = entry and entry.q
        if q and q.m then Place(nil, q.m, q.x, q.y, q.g) end
    end, "Sets the game's waypoint to the one who gives you the selected quest.")
    toGiver:SetPoint("BOTTOMLEFT", 12, 10)
    local toEnd = W.Button(info, "Waypoint: turn in", 130, 22, function()
        local q = entry and entry.q
        if q and q.em then Place(nil, q.em, q.ex_, q.ey, q.e) end
    end, "Sets the game's waypoint to the one who takes the selected quest.")
    toEnd:SetPoint("LEFT", toGiver, "RIGHT", 6, 0)
    local toDoor = W.Button(info, "Waypoint: dungeon", 130, 22, function()
        if dun and dun.m then Place(nil, dun.m, dun.x, dun.y, dun.n) end
    end, "Sets the game's waypoint to the entrance of the dungeon.")
    toDoor:SetPoint("LEFT", toEnd, "RIGHT", 6, 0)

    local function Where(name, m, x, y, inside, item)
        if item then return "starts with an item: " .. item end
        if not name then return "not known" end
        if m then return ("%s - %s %.1f, %.1f"):format(name, ns.ZoneName(m), x, y) end
        return name .. (inside and " - |cffb56bffinside the dungeon|r" or "")
    end
    local function Names(ids)
        local t = {}
        for _, id in ipairs(ids or {}) do local q = ns.DQUESTS[id] if q then t[#t + 1] = q.n end end
        return table.concat(t, GREY .. "  >  |r")
    end
    local KIND = { run = "Dungeon quest", pre = "Needed before", lead = "Sends you there, optional", next = "Follow-up outside", near = "Without a run" }
    local function DrawInfo(e)
        toGiver:SetShown(entry ~= nil and entry.q.m ~= nil)
        toEnd:SetShown(entry ~= nil and entry.q.em ~= nil)
        toDoor:SetShown(dun.m ~= nil)
        toDoor:ClearAllPoints()
        if toEnd:IsShown() then toDoor:SetPoint("LEFT", toEnd, "RIGHT", 6, 0)
        elseif toGiver:IsShown() then toDoor:SetPoint("LEFT", toGiver, "RIGHT", 6, 0)
        else toDoor:SetPoint("BOTTOMLEFT", 12, 10) end
        if not e then
            info.icon:Hide()
            info.name:SetPoint("TOPLEFT", 12, -11)
            info.sub:SetPoint("TOPLEFT", 12, -31)
            info.name:SetText(dun.n)
            info.xp:SetText("")
            info.sub:SetText(("Mobs %s%s"):format(Lv(dun), dun.m and ", entrance in " .. ns.ZoneName(dun.m) or ""))
            local s = ns.Quests.TextIcon
            info.text:SetText("Point at a quest: the map shows who gives it and here stands what to do. Click it to keep it. The red cross or a right-click crosses it out, then it does not count.\n\n"
                .. s("open", 15) .. " you can take it    " .. s("later", 15) .. " another quest comes first    " .. s("low", 15) .. " your level is too low\n"
                .. s("log", 15) .. " in your log    " .. s("ready", 15) .. " ready to turn in\n\n"
                .. GREY .. "Only quests players have been seen with in WoW Forever. ~ = the XP is a guess. A quest gives less when you are 6 or more levels above it, that is taken off already.|r")
            return
        end
        local q = e.q
        info.icon:Show()
        info.name:SetPoint("TOPLEFT", 42, -11)
        info.sub:SetPoint("TOPLEFT", 42, -31)
        ns.Quests.PaintIcon(info.icon, e.state)
        info.name:SetText(q.n)
        info.xp:SetText(GOLD .. (e.est and "~" or "") .. D.Num(e.xp) .. " XP|r  " .. GREY .. Pct(e.xp, (D.Bar(who))) .. "|r")
        local share = D.Shareable(e.id, who)
        info.sub:SetText(("%s  -  Level %d, from level %d  -  %s"):format(KIND[e.kind], q.l, q.r,
            share and "|cff4fd1ffcan be shared|r" or share == false and "can not be shared" or "sharing not known"))
        local t = {}
        t[#t + 1] = Hex() .. "Task|r  " .. (q.t or "Talk to " .. (q.e or "the next one") .. ".")
        t[#t + 1] = Hex() .. "From|r  " .. Where(q.g, q.m, q.x, q.y, q.d, q.i)
        t[#t + 1] = Hex() .. "Turn in|r  " .. Where(q.e, q.em, q.ex_, q.ey, q.ed)
        if e.state == "low" then t[#t + 1] = ORANGE .. "From level " .. q.r .. " on|r" end
        if e.kind == "run" and #(e.pre or {}) > 0 then t[#t + 1] = ORANGE .. "First|r  " .. Names(e.pre)
        elseif e.state == "later" and e.first and ns.DQUESTS[e.first] then t[#t + 1] = ORANGE .. "First|r  " .. ns.DQUESTS[e.first].n end
        if e.same then t[#t + 1] = GREEN .. "Starts inside after that one: all in the same run|r" end
        if e.again then t[#t + 1] = ORANGE .. "Needs a second run: the quest before it is turned in outside|r" end
        if q.run and (#q.run > 1 or e.kind ~= "run") then
            local o = {}
            for _, id in ipairs(q.run) do if id ~= dun.id then for _, d in ipairs(ns.DUNGEONS) do if d.id == id then o[#o + 1] = d.n end end end end
            if #o > 0 then t[#t + 1] = ORANGE .. "Also needs|r  " .. table.concat(o, ", ") end
        end
        info.text:SetText(table.concat(t, "\n"))
    end

    local function Look() local e = hover or entry DrawMap(e) DrawInfo(e) end

    ---------------------------------------------------------------------------
    -- Right: is it worth it, and the quests
    ---------------------------------------------------------------------------
    local right = CreateFrame("Frame", nil, page)
    right:SetPoint("TOPRIGHT", -GAP, -GAP)
    right:SetSize(RIGHT_W, height - 2 * GAP)
    local top = CreateFrame("Frame", nil, right)
    top:SetPoint("TOPLEFT")
    top:SetSize(RIGHT_W, 138)
    W.Skin(top, 0.25, 0.06, 0, 0, 0)
    top.name = W.Text(top, 15, 1)
    top.name:SetPoint("TOPLEFT", 12, -10)
    top.big = W.Text(top, 20, 1)
    top.big:SetPoint("TOPRIGHT", -12, -8)
    top.big:SetJustifyH("RIGHT")
    top.reach = W.Text(top, 11, 0.7)
    top.reach:SetPoint("TOPRIGHT", -12, -33)
    top.reach:SetJustifyH("RIGHT")
    -- your level as a bar: what you have, and what each part adds
    top.track = top:CreateTexture(nil, "BORDER")
    top.track:SetColorTexture(1, 1, 1, 0.07)
    top.track:SetPoint("TOPLEFT", 12, -52)
    top.track:SetSize(RIGHT_W - 24, 9)
    local PARTS = {
        { "now", "nNow", "Run now", { 0.24, 0.9, 0.35 }, "Dungeon quests you have or can take right away." },
        { "pre", "nPre", "Quests before", { 1, 0.5, 0.15 }, "Outside, needed for more quests in the dungeon, or quests that send you there." },
        { "more", "nMore", "Opened by them", { 1, 0.84, 0.04 }, "Dungeon quests you only get after another quest." },
        { "after", "nAfter", "Follow-ups after", { 0.31, 0.75, 1 }, "Outside, open up when the dungeon quests are turned in." },
    }
    top.have = top:CreateTexture(nil, "ARTWORK")
    top.have:SetColorTexture(0.62, 0.36, 0.85, 0.9)
    for i, p in ipairs(PARTS) do
        p.seg = top:CreateTexture(nil, "ARTWORK")
        p.seg:SetColorTexture(p[4][1], p[4][2], p[4][3], 1)
        local f = CreateFrame("Frame", nil, top)
        f:SetPoint("TOPLEFT", 12, -51 - i * 16)
        f:SetSize(RIGHT_W - 24, 16)
        f:EnableMouse(true)
        W.Tip(f, p[3], p[5])
        p.dot = f:CreateTexture(nil, "ARTWORK")
        p.dot:SetColorTexture(p[4][1], p[4][2], p[4][3], 1)
        p.dot:SetSize(8, 8)
        p.dot:SetPoint("LEFT", 0, 0)
        p.l = W.Text(f, 11, 0.85)
        p.l:SetPoint("LEFT", 14, 0)
        p.pct = W.Text(f, 11, 0.7)
        p.pct:SetPoint("RIGHT", 0, 0)
        p.pct:SetWidth(44)
        p.pct:SetJustifyH("RIGHT")
        p.r = W.Text(f, 11, 1)
        p.r:SetPoint("RIGHT", -50, 0)
        p.r:SetJustifyH("RIGHT")
    end

    local lines = CreateFrame("Frame", nil, right)
    lines:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8)
    lines:SetPoint("BOTTOMRIGHT")
    W.Skin(lines, 0.25, 0.06, 0, 0, 0)
    W.ScrollPage(lines)
    local rows, heads = {}, {}
    local function Row(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, lines.content)
        r:SetHeight(ROW_H)
        r.on = r:CreateTexture(nil, "BACKGROUND")
        r.on:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.name = W.Text(r, 12, 1)
        r.pct = W.Text(r, 11, 0.55)
        r.pct:SetPoint("RIGHT", -6, 0)
        r.pct:SetWidth(34)
        r.pct:SetJustifyH("RIGHT")
        r.xp = W.Text(r, 12, 1)
        r.xp:SetPoint("RIGHT", -42, 0)
        r.xp:SetWidth(50)
        r.xp:SetJustifyH("RIGHT")
        r.tag = W.Text(r, 10, 0.9)
        r.tag:SetPoint("RIGHT", -96, 0)
        r.tag:SetJustifyH("RIGHT")
        r.strike = r:CreateTexture(nil, "OVERLAY")
        r.strike:SetColorTexture(1, 0.3, 0.25, 0.9)
        r.strike:SetHeight(1)
        -- under the mouse the sign turns into a red cross: cross the quest out
        local x = CreateFrame("Button", nil, r)
        x:SetSize(20, ROW_H)
        x:SetPoint("CENTER", r.icon, "CENTER")
        x:SetFrameLevel(r:GetFrameLevel() + 3)
        x.tex = x:CreateTexture(nil, "OVERLAY")
        x.tex:SetPoint("CENTER")
        x.tex:SetSize(16, 16)
        x:Hide()
        r.x = x
        local function Skip()
            local e = r.e
            if not e then return end
            GameTooltip_Hide()
            D.ToggleSkip(e, who)
            page:Refresh()
        end
        x:SetScript("OnClick", Skip)
        x:SetScript("OnEnter", function(self)
            r:GetScript("OnEnter")(r)
            self.tex:SetSize(20, 20)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(r.e.skip and "Take it back" or "Not doing this one", 1, 1, 1)
            GameTooltip:AddLine(r.e.skip and (r.e.hint and "Suggested: usually not worth the way. One click and it counts, with the ones it needs." or "The quest counts again, with the ones it needs.")
                or r.e.kind == "pre" and "Crosses it out. The dungeon quest that needs it falls out too, and the sum gets smaller."
                or "Crosses it out. It no longer counts in the sum.", 0.8, 0.8, 0.8, true)
            GameTooltip:AddLine("Right-click on the line does the same.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        x:SetScript("OnLeave", function(self)
            self.tex:SetSize(16, 16)
            GameTooltip_Hide()
            r:GetScript("OnLeave")(r)
        end)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnEnter", function(self)
            if not self.e then return end
            if self.e ~= entry then self.on:SetColorTexture(1, 1, 1, 0.06) end
            local back = self.e.skip
            self.x.tex:SetTexture("Interface\\AddOns\\Destroza_Grinding\\Media\\" .. (back and "reset" or "cross"))
            self.x.tex:SetVertexColor(back and 0.24 or 1, back and 1 or 0.2, back and 0.35 or 0.16, 1)
            self.icon:SetAlpha(0)
            self.x:Show()
            if hover == self.e then return end
            hover = self.e
            Look()
        end)
        r:SetScript("OnLeave", function(self)
            if self:IsMouseOver() then return end       -- only on the cross
            self.x:Hide()
            self.icon:SetAlpha(1)
            if self.e ~= entry then self.on:SetColorTexture(1, 1, 1, 0) end
            if hover == self.e then hover = nil Look() end
        end)
        r:SetScript("OnClick", function(self, button)
            if button == "RightButton" then return Skip() end
            entry = entry ~= self.e and self.e or nil
            page:Paint()
        end)
        rows[i] = r
        return r
    end
    local function Head(i)
        local h = heads[i]
        if not h then
            h = W.Text(lines.content, 10, 0.5)
            heads[i] = h
        end
        h:Show()
        return h
    end

    local PREFIX = { pre = "first: ", lead = "sends you there: ", next = "then: " }
    function page:Paint()
        local r, g, b = W.Accent()
        for _, x in ipairs(buttons) do
            local on = x.e and x.e.d == dun
            x.on:SetColorTexture(on and r or 1, on and g or 1, on and b or 1, on and 0.16 or 0)
            x.bar:SetColorTexture(r, g, b, on and 1 or 0)
        end
        for _, x in ipairs(rows) do
            local on = x.e and x.e == entry
            x.on:SetColorTexture(on and r or 1, on and g or 1, on and b or 1, on and 0.16 or 0)
        end
        Look()
    end

    local function DrawLines(list)
        listed = list
        local y, hn, max = -4, 0, (D.Bar(who))
        local group
        for i, e in ipairs(list) do
            local child = e.kind ~= "run" and e.kind ~= "near"
            local sect = not child and (e.kind == "run" and e.skip and "skip" or e.kind == "near" and "near" or e.state == "low" and "low" or "run") or group
            if sect ~= group then
                group = sect
                hn = hn + 1
                local h = Head(hn)
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 8, y - 6)
                h:SetText(sect == "run" and "DUNGEON QUESTS" or sect == "low" and "FROM A HIGHER LEVEL ON" or sect == "skip" and "CROSSED OUT (not in the sum)" or "AROUND THE DUNGEON, WITHOUT A RUN (not in the sum)")
                y = y - 22
            end
            local row = Row(i)
            row.e = e
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 1, y)
            row:SetPoint("RIGHT", 0, 0)
            local x = child and 30 or 6
            row.icon:SetSize(child and 13 or 18, child and 13 or 18)
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", x, 0)
            ns.Quests.PaintIcon(row.icon, e.state)
            local tag = e.hint and GREY .. "suggested|r" or e.also and ORANGE .. "other dungeons|r" or e.again and ORANGE .. "2nd run|r" or e.kind ~= "run" and e.q.run and ORANGE .. "other dungeon|r"
                or who.plan and (e.q.c or e.q.rc) and GREY .. (e.q.c and "class|r" or "race|r") or D.Shareable(e.id, who) and "|cff4fd1ffshare|r" or ""
            row.tag:SetText(tag)
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", x + (child and 17 or 22), 0)
            row.name:SetPoint("RIGHT", row.tag, "LEFT", -4, 0)
            row.name:SetText((child and GREY .. PREFIX[e.kind] .. "|r" or "") .. (e.state == "low" and ("|cff8f8f8f[from %d]|r "):format(e.q.r) or ("|cff8f8f8f[%d]|r "):format(e.q.l)) .. e.q.n)
            row.x:Hide()
            row.icon:SetAlpha(1)
            row.strike:SetShown(e.skip and true or false)
            if e.skip then
                row.strike:ClearAllPoints()
                row.strike:SetPoint("LEFT", row.name, "LEFT", -2, 0)
                row.strike:SetWidth(math.max(10, math.min(row.name:GetStringWidth() or 200, RIGHT_W - x - 150) + 4))
            end
            row.name:SetAlpha(e.skip and 0.45 or e.state == "low" and 0.55 or child and 0.8 or 1)
            row.xp:SetText(((e.skip or e.state == "low") and GREY or child and "|cffd9c36a" or GOLD) .. (e.est and "~" or "") .. D.Num(e.xp) .. "|r")
            row.pct:SetText(Pct(e.xp, max))
            row:Show()
            y = y - (child and ROW_H - 3 or ROW_H)
            row:SetHeight(child and ROW_H - 3 or ROW_H)
        end
        for i = #list + 1, #rows do rows[i]:Hide() rows[i].e = nil end
        hn = hn + 1
        if #list == 0 then
            local h = Head(hn)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 8, -10)
            h:SetText("No quests left here for this character.")
            hn = hn + 1
            y = -30
        end
        for i = hn, #heads do heads[i]:Hide() end
        lines.content:SetHeight(-y + 6)
        lines.ScrollPaint()
    end

    local function DrawTop(s)
        local max, have = D.Bar(who)
        local about = s.est and "~" or ""
        top.name:SetText(dun.n)
        top.big:SetText(GOLD .. about .. D.Num(s.total) .. " XP|r  " .. Pct(s.total, max))
        local lv, pct = D.Reach(who, s.total)
        top.reach:SetText(("Level %d, %d%%  >  |cffffffffLevel %d%s|r"):format(who.level, have / max * 100, lv, lv < ns.MaxLevel() and (", %d%%"):format(pct) or ""))
        local full = RIGHT_W - 24
        local x = 0
        local function Seg(tex, n)
            local w = math.min(full - x, n / max * full)
            tex:SetShown(w >= 0.5)
            if w < 0.5 then return end
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", top.track, "TOPLEFT", x, 0)
            tex:SetSize(w, 9)
            x = x + w
        end
        Seg(top.have, have)
        for _, p in ipairs(PARTS) do
            local n = s[p[2]]
            Seg(p.seg, s[p[1]])
            p.l:SetText(p[3] .. GREY .. "  " .. n .. (n == 1 and " quest" or " quests") .. "|r")
            p.r:SetText(n > 0 and D.Num(s[p[1]]) .. " XP" or GREY .. "-|r")
            p.pct:SetText(n > 0 and Pct(s[p[1]], max) or "")
        end
    end

    function page:Refresh()
        who = D.Who()
        local list = D.List(who)
        level:SetText(tostring(who.level))
        side.text:SetText(ns.SideText())
        mine:SetShown(who.plan)
        -- the three best runs stand out
        local best = {}
        for _, e in ipairs(list) do if e.sum.now > 0 then best[#best + 1] = e.sum.now end end
        table.sort(best, function(a, b) return a > b end)
        local pick, top1
        for _, e in ipairs(list) do
            if e.d.id == ns.db.dungeon then pick = e end
            if not top1 or e.sum.now > top1.sum.now then top1 = e end
        end
        pick = pick or top1
        dun = pick.d
        for i, e in ipairs(list) do
            local b = Button(i)
            b.e = e
            local s = e.sum
            b.lv:SetText(Lv(e.d))
            b.name:SetText(e.d.n)
            b.name:SetAlpha(s.ready == "all" and 1 or s.ready == "some" and 0.5 or 0.2)
            b.lv:SetAlpha(s.ready == "none" and 0.2 or 0.5)
            b.xp:SetText(s.now > 0 and K(s.now) or GREY .. "-|r")
            b.pct:SetText(s.now > 0 and ((best[3] or 0) <= s.now and GREEN or "|cffdddddd") .. Pct(s.now, s.max) .. "|r" or "")
            b:Show()
        end
        box.content:SetHeight(#list * DUN_H + 6)
        box.ScrollPaint()
        -- the lines are new tables: find the selected quest again
        local id = entry and entry.id
        entry, hover = nil, nil
        for _, e in ipairs(pick.list) do if e.id == id then entry = e end end
        DrawTop(pick.sum)
        DrawLines(pick.list)
        self:Paint()
    end
end
