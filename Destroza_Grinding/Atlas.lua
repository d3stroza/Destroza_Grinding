-- Destroza Grinding - Atlas: the big map in the middle of the Spots tab. Wheel
-- zooms, dragging moves it. Zoomed out it shows the continent with the best
-- spots, zoomed in on a zone its map, with the area and the mobs of the
-- selected spot. It draws only when something moves.
local _, ns = ...

local A = {}
ns.Atlas = A

local BW, BH = 1002, 668                -- size of a map picture
local MOST = 4.5                        -- closest zoom
local KNOB = "Interface\\AddOns\\Destroza_Grinding\\Media\\toggle-knob"
local CONTINENTS = { 1414, 1415 }       -- Kalimdor, Eastern Kingdoms
local SEEN_FROM = 60                    -- points from which a spot is on the continent
local COLORS = { { 1, 0.71, 0.33 }, { 0.35, 0.76, 1 }, { 0.82, 0.65, 1 }, { 0.5, 0.85, 0.38 }, { 0.94, 0.44, 0.47 }, { 0.58, 0.9, 0.8 }, { 1, 0.82, 0.45 }, { 0.9, 0.73, 0.78 } }
A.COLORS = COLORS

function A.PointsColor(p)
    if p >= 90 then return 0.25, 0.88, 0.44 elseif p >= 75 then return 0.7, 0.88, 0.3
    elseif p >= 60 then return 1, 0.82, 0 end
    return 0.6, 0.63, 0.66
end

-------------------------------------------------------------------------------
-- Where the zones lie on the continents: { left, top, width, height }, 0 to 1
-------------------------------------------------------------------------------
local rects = {}
local function Rect(zone, continent)
    local key = zone * 10000 + continent
    if rects[key] == nil then
        rects[key] = false
        if C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D then
            local function Corner(x, y)
                local cont, pos = C_Map.GetWorldPosFromMapPos(zone, CreateVector2D(x, y))
                local own = C_Map.GetWorldPosFromMapPos(continent, CreateVector2D(0.5, 0.5))
                if not (cont and pos and own == cont) then return nil end
                local _, there = C_Map.GetMapPosFromWorldPos(cont, pos, continent)
                if there then return there:GetXY() end
            end
            local ok, x1, y1 = pcall(Corner, 0, 0)
            local ok2, x2, y2 = pcall(Corner, 1, 1)
            if ok and ok2 and x1 and x2 and x2 > x1 and y2 > y1 then rects[key] = { x1, y1, x2 - x1, y2 - y1 } end
        end
    end
    return rects[key] or nil
end

local function ContinentOf(zone)
    for _, c in ipairs(CONTINENTS) do if Rect(zone, c) then return c end end
end

-- Lowest and highest mobs of the spots of a zone, for its name on the continent
local ranges
local function Range(zone)
    if not ranges then
        ranges = {}
        for _, s in ipairs(ns.SPOTS) do
            local r = ranges[s.map] or { 99, 0 }
            ranges[s.map] = r
            r[1], r[2] = math.min(r[1], s.lo), math.max(r[2], s.hi)
        end
    end
    return ranges[zone]
end

-------------------------------------------------------------------------------
function A.Create(parent, w, h)
    local W = ns.W
    local v = CreateFrame("Frame", nil, parent)
    v:SetSize(w, h)
    v:SetClipsChildren(true)
    v:EnableMouse(true)
    v:EnableMouseWheel(true)
    local back = v:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.045, 0.055, 0.06, 1)

    -- the pictures sit on a canvas that is scaled as a whole
    local canvas = CreateFrame("Frame", nil, v)
    canvas:SetSize(BW, BH)
    canvas.base = ns.MapView.Pool(canvas, "ARTWORK", 0)
    canvas.explored = ns.MapView.Pool(canvas, "ARTWORK", 1)
    canvas.explored.pow2 = true
    local none = W.Text(v, 12, 0.5)
    none:SetPoint("CENTER")
    none:SetText("No map picture for this zone")
    none:Hide()

    local function Layer(level)
        local f = CreateFrame("Frame", nil, v)
        f:SetAllPoints()
        f:SetFrameLevel(v:GetFrameLevel() + level)
        return f
    end
    local areaLayer, dotLayer, nameLayer, pinLayer, top = Layer(5), Layer(6), Layer(7), Layer(8), Layer(40)
    local area = ns.Area.Painter(areaLayer)

    v.entries = {}                      -- the list: { spot, points, parts, rank }
    v.spot = nil                        -- the selected spot
    v.map, v.z, v.ox, v.oy = nil, 1, 0, 0       -- zone or continent, zoom, place of its top left corner (right, down)
    local isContinent = false

    local fit = math.min(w / BW, h / BH)
    local function Keep(z, ox, oy)
        z = math.max(fit, math.min(MOST, z))
        local pw, ph = BW * z, BH * z
        ox = pw <= w and (w - pw) / 2 or math.max(w - pw, math.min(0, ox))
        oy = ph <= h and (h - ph) / 2 or math.max(h - ph, math.min(0, oy))
        return z, ox, oy
    end

    -- Where a spot is on the shown map, 0 to 1
    local function Spot01(s)
        if s.map == v.map then return s.x / 100, s.y / 100 end
        local r = isContinent and Rect(s.map, v.map)
        if r then return r[1] + s.x / 100 * r[3], r[2] + s.y / 100 * r[4] end
    end
    local function OnView(x, y) return v.ox + x * BW * v.z, v.oy + y * BH * v.z end

    ---------------------------------------------------------------------------
    -- Pins
    ---------------------------------------------------------------------------
    local pins = {}
    local function Pin(i)
        local p = pins[i]
        if p then return p end
        p = CreateFrame("Button", nil, pinLayer)
        p:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        p.shade = p:CreateTexture(nil, "BACKGROUND")
        p.shade:SetPoint("TOPLEFT", -2, 2)
        p.shade:SetPoint("BOTTOMRIGHT", 2, -2)
        p.shade:SetTexture(KNOB)
        p.ring = p:CreateTexture(nil, "ARTWORK")
        p.ring:SetAllPoints()
        p.ring:SetTexture(KNOB)
        p.fill = p:CreateTexture(nil, "ARTWORK", nil, 1)
        p.fill:SetPoint("TOPLEFT", 2, -2)
        p.fill:SetPoint("BOTTOMRIGHT", -2, 2)
        p.fill:SetTexture(KNOB)
        p.text = W.Text(p, 10, 1)
        p.text:SetPoint("CENTER")
        function p:Paint(hover)
            local r, g, b = A.PointsColor(self.points)
            local on = self.on or hover
            self.shade:SetVertexColor(on and 1 or 0, on and 1 or 0, on and 1 or 0, self.on and 0.45 or 0.5)
            self.ring:SetVertexColor(r, g, b, 1)
            self.fill:SetVertexColor(on and r or 0.05, on and g or 0.07, on and b or 0.08, 1)
            self.text:SetTextColor(on and 0.05 or r, on and 0.06 or g, on and 0.07 or b, 1)
        end
        p:SetScript("OnEnter", function(self)
            self:Paint(true)
            if v.onHover then v.onHover(self, self.entry, self.spot) end
        end)
        p:SetScript("OnLeave", function(self) self:Paint(); GameTooltip_Hide() end)
        p:SetScript("OnClick", function(self, button)
            if button == "RightButton" then GameTooltip_Hide(); ns.SpotMenu(self.spot, v.level)
            elseif v.onPick then v.onPick(self.spot) end
        end)
        pins[i] = p
        return p
    end

    local function DrawPins()
        local n, placed = 0, {}
        local function Put(e, s, on)
            local x, y = Spot01(s)
            if not x then return end
            x, y = OnView(x, y)
            local size = on and 30 or 22
            -- above the area, so that it hides no mobs
            if on and v.areaTop then x, y = v.areaMid, v.areaTop - 13 end
            if on then
                x, y = math.max(16, math.min(w - 16, x)), math.max(16, math.min(h - 16, y))
            elseif x < 0 or x > w or y < 0 or y > h then
                return
            elseif isContinent then         -- the better one of two that overlap
                for _, o in ipairs(placed) do if math.abs(o[1] - x) < 16 and math.abs(o[2] - y) < 16 then return end end
            end
            placed[#placed + 1] = { x, y }
            n = n + 1
            local p = Pin(n)
            p.spot, p.entry, p.points, p.on = s, e, e and e.parts and e.points or 0, on
            p:SetSize(size, size)
            p:SetFrameLevel(pinLayer:GetFrameLevel() + (on and 20 or 1))
            p.text:SetText(e and e.parts and e.points or "-")
            p:ClearAllPoints()
            p:SetPoint("CENTER", v, "TOPLEFT", x, -y)
            p:Paint()
            p:Show()
        end
        local mine
        for _, e in ipairs(v.entries) do if e.spot == v.spot then mine = e end end
        if v.spot and (not isContinent or ContinentOf(v.spot.map) == v.map) and (isContinent or v.spot.map == v.map) then Put(mine, v.spot, true) end
        for _, e in ipairs(v.entries) do
            if e.spot ~= v.spot and (not isContinent or e.parts and e.points >= SEEN_FROM) then Put(e, e.spot, false) end
        end
        for i = n + 1, #pins do pins[i]:Hide() end
    end

    ---------------------------------------------------------------------------
    -- The area of the selected spot and its mobs
    ---------------------------------------------------------------------------
    local dots = {}
    local function DrawArea()
        v.areaTop = nil
        local s, n = v.spot, 0
        local pts = s and s.map == v.map and ns.Area.OnZone(s, BW * v.z, BH * v.z, w / 2 - v.ox, h / 2 - v.oy)
        if not pts then
            area:Clear()
        else
            area:Draw(pts, { w = w / 2, h = h / 2 }, 1.6)
            local hi, lo, left, right = -math.huge, math.huge, math.huge, -math.huge
            for i = 1, #pts, 2 do
                left, right = math.min(left, pts[i]), math.max(right, pts[i])
                lo, hi = math.min(lo, pts[i + 1]), math.max(hi, pts[i + 1])
            end
            v.areaTop, v.areaMid = h / 2 - hi, w / 2 + (left + right) / 2
            local zw = ns.Area.ZoneSize(s.map)
            local k = BW * v.z / (zw or 5000)           -- pixels a yard
            local cx, cy = OnView(s.x / 100, s.y / 100)
            if k > 0.16 then
                for mob, x, y in (ns.SPAWNS[s.id] or ""):gmatch("(%d+),(-?%d+),(-?%d+)") do
                    local px, py = cx + x * k, cy + y * k
                    if px > 0 and px < w and py > 0 and py < h then
                        n = n + 1
                        local d = dots[n]
                        if not d then
                            d = { dotLayer:CreateTexture(nil, "ARTWORK", nil, 0), dotLayer:CreateTexture(nil, "ARTWORK", nil, 1) }
                            d[1]:SetTexture(KNOB)
                            d[1]:SetVertexColor(0, 0, 0, 0.8)
                            d[2]:SetTexture(KNOB)
                            dots[n] = d
                        end
                        local c = COLORS[(tonumber(mob) - 1) % #COLORS + 1]
                        local size = math.max(4, math.min(9, 2 + 14 * k))
                        d[2]:SetVertexColor(c[1], c[2], c[3], 1)
                        for i = 1, 2 do
                            d[i]:SetSize(i == 1 and size + 2 or size, i == 1 and size + 2 or size)
                            d[i]:ClearAllPoints()
                            d[i]:SetPoint("CENTER", dotLayer, "TOPLEFT", px, -py)
                            d[i]:Show()
                        end
                    end
                end
            end
        end
        for i = n + 1, #dots do dots[i][1]:Hide(); dots[i][2]:Hide() end
    end

    ---------------------------------------------------------------------------
    -- Names of the zones on the continent
    ---------------------------------------------------------------------------
    local names = {}
    local function DrawNames()
        local n = 0
        if isContinent then
            local taken, zones = {}, {}         -- a name that would cover another one waits until you zoom in
            for zone in pairs(ns.ZONES) do if Rect(zone, v.map) and Range(zone) then zones[#zones + 1] = zone end end
            table.sort(zones, function(a, b)
                local ra, rb = Rect(a, v.map), Rect(b, v.map)
                return ra[3] * ra[4] > rb[3] * rb[4]
            end)
            local function Free(x, y, half)
                for _, t in ipairs(taken) do if math.abs(t[1] - x) < t[3] + half and math.abs(t[2] - y) < 24 then return false end end
                return true
            end
            for _, zone in ipairs(zones) do
                local r, range = Rect(zone, v.map), Range(zone)
                do
                    local x, y = OnView(r[1] + r[3] / 2, r[2] + r[4] / 2)
                    local half = #ns.ZoneName(zone) * 3
                    if x > 0 and x < w and y > 0 and y < h and Free(x, y, half) then
                        taken[#taken + 1] = { x, y, half }
                        n = n + 1
                        local t = names[n]
                        if not t then
                            t = W.Text(nameLayer, 10, 0.95)
                            t:SetJustifyH("CENTER")
                            t:SetTextColor(1, 0.91, 0.72, 0.95)
                            if t.SetShadowColor then t:SetShadowColor(0, 0, 0, 1); t:SetShadowOffset(1, -1) end
                            names[n] = t
                        end
                        t:SetText(ns.ZoneName(zone) .. "\n|cffd8ccb0" .. range[1] .. "-" .. range[2] .. "|r")
                        t:ClearAllPoints()
                        t:SetPoint("CENTER", nameLayer, "TOPLEFT", x, -y)
                        t:Show()
                    end
                end
            end
        end
        for i = n + 1, #names do names[i]:Hide() end
    end

    ---------------------------------------------------------------------------
    -- You, and the quest giver of the quest under the mouse
    ---------------------------------------------------------------------------
    local me = CreateFrame("Frame", nil, top)
    me:SetSize(20, 20)
    me.tex = me:CreateTexture(nil, "OVERLAY")
    me.tex:SetAllPoints()
    me.tex:SetTexture("Interface\\Minimap\\MinimapArrow")
    me:Hide()
    function v:UpdateMe()
        local map, x, y = ns.PlayerPos()
        if x and isContinent and map then
            local r = Rect(map, self.map)
            if r then map, x, y = self.map, r[1] + x * r[3], r[2] + y * r[4] end
        end
        local on = x and map == self.map
        if on then x, y = OnView(x, y) end
        on = on and x > 0 and x < w and y > 0 and y < h
        me:SetShown(on and true or false)
        if not on then return end
        me:ClearAllPoints()
        me:SetPoint("CENTER", top, "TOPLEFT", x, -y)
        local face = GetPlayerFacing and GetPlayerFacing()
        if face then pcall(me.tex.SetRotation, me.tex, face) end
    end

    local giver = CreateFrame("Frame", nil, top)
    giver:SetSize(22, 22)
    giver.tex = giver:CreateTexture(nil, "OVERLAY")
    giver.tex:SetAllPoints()
    giver.tex:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    giver.bg = giver:CreateTexture(nil, "ARTWORK")
    giver.bg:SetColorTexture(0.05, 0.04, 0.03, 0.85)
    giver.text = W.Text(giver, 11, 1)
    giver.bg:SetPoint("TOPLEFT", giver.text, "TOPLEFT", -5, 3)
    giver.bg:SetPoint("BOTTOMRIGHT", giver.text, "BOTTOMRIGHT", 5, -3)
    giver:Hide()
    local function DrawGiver()
        local q = giver.q
        giver:SetShown(q ~= nil)
        if not q then return end
        local x, y = OnView(q.x / 100, q.y / 100)
        giver:ClearAllPoints()
        giver:SetPoint("CENTER", top, "TOPLEFT", x, -y)
        giver.text:ClearAllPoints()
        if x > w / 2 then giver.text:SetPoint("RIGHT", giver, "LEFT", -6, 0) else giver.text:SetPoint("LEFT", giver, "RIGHT", 6, 0) end
    end

    ---------------------------------------------------------------------------
    -- Moving
    ---------------------------------------------------------------------------
    local title = W.Text(top, 15, 1)
    title:SetPoint("TOP", 0, -12)
    title:SetJustifyH("CENTER")
    if title.SetShadowColor then title:SetShadowColor(0, 0, 0, 1); title:SetShadowOffset(1, -1) end

    local function Place()
        canvas:SetScale(v.z)
        canvas:ClearAllPoints()
        canvas:SetPoint("TOPLEFT", v, "TOPLEFT", v.ox / v.z, -v.oy / v.z)
        DrawArea()
        DrawPins()
        DrawNames()
        DrawGiver()
        v:UpdateMe()
    end

    local function SetMap(map)
        if v.map == map then return end
        v.map = map
        isContinent = map == CONTINENTS[1] or map == CONTINENTS[2]
        canvas.base:Reset()
        canvas.explored:Reset()
        local ok, drawn = pcall(ns.MapView.DrawArt, canvas, map)
        none:SetShown(not (ok and drawn))
        title:SetText(isContinent and "" or ns.ZoneName(map))
        v:PaintTabs()
    end

    local goal                          -- a flight: { z, ox, oy, start values, time }
    local function MoveTo(z, ox, oy, at_once)
        z, ox, oy = Keep(z, ox, oy)
        if at_once or not v:IsVisible() then
            goal = nil
            v.z, v.ox, v.oy = z, ox, oy
            Place()
        else
            goal = { z = z, ox = ox, oy = oy, z0 = v.z, ox0 = v.ox, oy0 = v.oy, t = 0 }
        end
    end

    -- Zoom z with this point of the picture (0 to 1) in the middle of the view
    local function Centred(z, x, y) return z, w / 2 - x * BW * z, h / 2 - y * BH * z end

    -- The whole zone, or the whole continent
    function v:Open(map)
        SetMap(map)
        MoveTo(fit, 0, 0, true)
    end

    -- The spot with its area, big enough to see where to stand
    function v:Fly(s)
        local new = self.map ~= s.map
        SetMap(s.map)
        -- always the same zoom: most of the zone around it, the area and its mobs still readable
        local z = fit * 2
        if new then self.z, self.ox, self.oy = Keep(Centred(z * 0.7, s.x / 100, s.y / 100)) end
        MoveTo(Centred(z, s.x / 100, s.y / 100))
    end

    local function Out()                -- from the zone to its continent
        local c = not isContinent and ContinentOf(v.map)
        if not c then return end
        local r = Rect(v.map, c)
        SetMap(c)
        v.z, v.ox, v.oy = Keep(Centred(math.min(MOST, fit * 2.4), r[1] + r[3] / 2, r[2] + r[4] / 2))
        MoveTo(Centred(fit * 1.5, r[1] + r[3] / 2, r[2] + r[4] / 2))
    end

    local function ZoneAt(x, y)
        if C_Map.GetMapInfoAtPosition then
            local ok, info = pcall(C_Map.GetMapInfoAtPosition, v.map, x, y)
            if ok and info and info.mapID ~= v.map and ns.ZONES[info.mapID] and Rect(info.mapID, v.map) then return info.mapID end
        end
        local best, near
        for zone in pairs(ns.ZONES) do
            local r = Rect(zone, v.map)
            if r and x > r[1] and x < r[1] + r[3] and y > r[2] and y < r[2] + r[4] then
                local d = (x - r[1] - r[3] / 2) ^ 2 + (y - r[2] - r[4] / 2) ^ 2
                if not near or d < near then best, near = zone, d end
            end
        end
        return best
    end

    local function In(zone, x, y)       -- from the continent into a zone, towards this point
        local r = Rect(zone, v.map)
        local px, py = (x - r[1]) / r[3], (y - r[2]) / r[4]
        SetMap(zone)
        v.z, v.ox, v.oy = Keep(Centred(fit, 0.5, 0.5))
        MoveTo(Centred(fit * 1.4, math.max(0, math.min(1, px)), math.max(0, math.min(1, py))))
    end

    local function Mouse()
        local x, y = GetCursorPosition()
        local s = v:GetEffectiveScale()
        return x / s - v:GetLeft(), v:GetTop() - y / s
    end
    local function Point(mx, my) return (mx - v.ox) / (BW * v.z), (my - v.oy) / (BH * v.z) end

    local function Zoom(step, mx, my)
        local from = goal and goal.z or v.z
        local z = from * 1.3 ^ step
        local x, y = Point(mx, my)
        if step < 0 and from <= fit * 1.01 and not isContinent then return Out() end
        if step > 0 and isContinent and z > fit * 3 then
            local zone = ZoneAt(x, y)
            if zone then return In(zone, x, y) end
        end
        z = math.max(fit, math.min(isContinent and fit * 3 or MOST, z))
        MoveTo(z, mx - x * BW * z, my - y * BH * z)
    end
    v:SetScript("OnMouseWheel", function(_, d) Zoom(d, Mouse()) end)

    local drag
    v:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        local x, y = Mouse()
        goal, drag = nil, { x = x, y = y, ox = v.ox, oy = v.oy, moved = false }
    end)
    v:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then return Out() end
        local d = drag
        drag = nil
        if d and not d.moved and isContinent then
            local x, y = Point(Mouse())
            local zone = ZoneAt(x, y)
            if zone then v:Open(zone) end
        end
    end)
    v:SetScript("OnHide", function() drag, goal = nil, nil end)
    v:SetScript("OnUpdate", function(_, dt)
        if drag then
            local x, y = Mouse()
            if drag.moved or math.abs(x - drag.x) + math.abs(y - drag.y) > 4 then
                local z, ox, oy = Keep(v.z, drag.ox + x - drag.x, drag.oy + y - drag.y)
                if not drag.moved or ox ~= v.ox or oy ~= v.oy then
                    drag.moved = true
                    v.ox, v.oy = ox, oy
                    Place()
                end
            end
        elseif goal then
            goal.t = math.min(1, goal.t + dt / 0.28)
            local k = 1 - (1 - goal.t) ^ 3
            local z = goal.z0 * (goal.z / goal.z0) ^ k
            -- the same share of the way in the picture, so that it flies straight
            local q = math.abs(goal.z - goal.z0) < 1e-4 and k or (z - goal.z0) / (goal.z - goal.z0)
            v.z, v.ox, v.oy = z, goal.ox0 + (goal.ox - goal.ox0) * q, goal.oy0 + (goal.oy - goal.oy0) * q
            if goal.t >= 1 then goal = nil end
            Place()
        end
    end)

    ---------------------------------------------------------------------------
    -- Buttons on the map
    ---------------------------------------------------------------------------
    local tabs, left = {}, 10
    for _, c in ipairs(CONTINENTS) do
        local b = W.Button(top, c == 1414 and "Kalimdor" or "Eastern Kingdoms", c == 1414 and 70 or 116, 22, function() v:Open(c) end,
            "The whole continent with its best spots. Click a zone to open it. The wheel zooms, dragging moves the map, a right-click zooms out.")
        b:SetPoint("TOPLEFT", left, -10)
        left = left + b:GetWidth() + 4
        tabs[c] = b
    end
    function v:PaintTabs()
        local on = isContinent and self.map or nil
        for c, b in pairs(tabs) do
            local r, g, bl = W.Accent()
            b.text:SetTextColor(c == on and r or 1, c == on and g or 1, c == on and bl or 1, c == on and 1 or 0.9)
        end
    end
    local plus = W.Button(top, "+", 24, 24, function() Zoom(1, w / 2, h / 2) end, "Zoom in")
    plus:SetPoint("BOTTOMRIGHT", -10, 36)
    local minus = W.Button(top, "-", 24, 24, function() Zoom(-1, w / 2, h / 2) end, "Zoom out")
    minus:SetPoint("BOTTOMRIGHT", -10, 10)

    local legend = CreateFrame("Frame", nil, top)
    legend:SetHeight(22)
    legend:SetPoint("BOTTOMLEFT", 10, 10)
    W.Skin(legend, 0.85, 0.12, 0.05, 0.06, 0.07)
    local lx = 8
    for _, e in ipairs({ { 90, "90+" }, { 75, "75+" }, { 60, "60+" }, { 0, "below" } }) do
        local dot = legend:CreateTexture(nil, "ARTWORK")
        dot:SetTexture(KNOB)
        dot:SetVertexColor(A.PointsColor(e[1]))
        dot:SetSize(9, 9)
        dot:SetPoint("LEFT", lx, 0)
        local t = W.Text(legend, 10, 0.85)
        t:SetPoint("LEFT", lx + 13, 0)
        t:SetText(e[2])
        lx = lx + 13 + math.ceil(t:GetStringWidth()) + 10
    end
    legend:SetWidth(lx)

    ---------------------------------------------------------------------------
    -- Called by the page
    ---------------------------------------------------------------------------
    -- list: E.Rank; level: of the page; fly: the selected spot changed
    function v:Set(list, spot, level, fly)
        self.entries, self.level = list, level
        local changed = self.spot ~= spot
        self.spot = spot
        if spot and (fly or not self.map) then return self:Fly(spot) end
        if not self.map then return self:Open(CONTINENTS[1]) end
        if changed or not goal then Place() end
    end

    function v:ShowGiver(q, state)
        if not giver.q then giver.back = { self.map, self.z, self.ox, self.oy } end
        giver.q = q
        ns.Quests.PaintIcon(giver.tex, state == "later" and state or "open")
        giver.text:SetText(q.g .. (q.m ~= giver.back[1] and "  |cffffd200" .. ns.ZoneName(q.m) .. "|r" or ""))
        local z = fit * 1.1
        if q.m == self.map and giver.back[1] == q.m then z = math.min(self.z, fit * 2) end
        SetMap(q.m)
        MoveTo(z, w / 2 - q.x / 100 * BW * z, h / 2 - q.y / 100 * BH * z, true)
    end
    function v:HideGiver()
        local b = giver.back
        if not giver.q then return end
        giver.q, giver.back = nil, nil
        SetMap(b[1])
        MoveTo(b[2], b[3], b[4], true)
    end
    return v
end
