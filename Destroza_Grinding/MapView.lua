-- Destroza Grinding - MapView: the zone map inside the window with the spots
-- as pins. Uses the client's own map art. The parts you have not explored are
-- shown too if Naowh Forever is there: it knows where their pictures belong.
local _, ns = ...

local M = {}
ns.MapView = M

local function Pool(parent, layer, sub)
    local p = { all = {}, n = 0 }
    function p:Next()
        self.n = self.n + 1
        local t = self.all[self.n]
        if not t then
            t = parent:CreateTexture(nil, layer, nil, sub)
            self.all[self.n] = t
        end
        t:Show()
        return t
    end
    function p:Reset()
        for _, t in ipairs(self.all) do t:Hide() end
        self.n = 0
    end
    return p
end

-- One texture grid (map or explored part), cropped at the right and bottom edge
local function Tiles(view, pool, files, x0, y0, width, height, tw, th, scale)
    local cols, rows = math.ceil(width / tw), math.ceil(height / th)
    for row = 0, rows - 1 do
        for col = 0, cols - 1 do
            local file = files[row * cols + col + 1]
            if file then
                local w, h = math.min(tw, width - col * tw), math.min(th, height - row * th)
                local t = pool:Next()
                t:SetTexture(file)
                -- edge tiles are stored in the next power of two
                local fw, fh = tw, th
                if pool.pow2 then
                    if w < tw then fw = 16; while fw < w do fw = fw * 2 end end
                    if h < th then fh = 16; while fh < h do fh = fh * 2 end end
                end
                t:SetTexCoord(0, w / fw, 0, h / fh)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", view, "TOPLEFT", (x0 + col * tw) * scale, -(y0 + row * th) * scale)
                t:SetSize(w * scale, h * scale)
            end
        end
    end
end

local function DrawArt(view, map)
    local layers = C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(map)
    local l = layers and layers[1]
    local files = l and C_Map.GetMapArtLayerTextures(map, 1)
    if not (l and files and #files > 0) then return false end
    local scale = view:GetWidth() / l.layerWidth
    Tiles(view, view.base, files, 0, 0, l.layerWidth, l.layerHeight, l.tileWidth, l.tileHeight, scale)
    local seen = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
        and C_MapExplorationInfo.GetExploredMapTextures(map)
    -- { width, height, x, y, file, file, ... } for every part of the map
    local nf, drawn = _G.NaowhForever, {}
    local all = type(nf) == "table" and type(nf.MapOverlays) == "table" and nf.MapOverlays[map]
    for _, a in ipairs(type(all) == "table" and all or {}) do
        drawn[table.concat({ a[1], a[2], a[3], a[4] }, ":")] = true
        Tiles(view, view.explored, { unpack(a, 5) }, a[3], a[4], a[1], a[2], l.tileWidth, l.tileHeight, scale)
    end
    for _, e in ipairs(seen or {}) do
        if not drawn[table.concat({ e.textureWidth, e.textureHeight, e.offsetX, e.offsetY }, ":")] then Tiles(view, view.explored, e.fileDataIDs, e.offsetX, e.offsetY, e.textureWidth, e.textureHeight,
            l.tileWidth, l.tileHeight, scale) end
    end
    return true
end

M.Pool, M.DrawArt = Pool, DrawArt

function M.Create(parent, width)
    local W = ns.W
    local v = CreateFrame("Frame", nil, parent)
    v:SetSize(width, math.floor(width * 668 / 1002 + 0.5))
    if v.SetClipsChildren then v:SetClipsChildren(true) end
    W.Skin(v, 0.6, 0.15, 0.03, 0.025, 0.02)
    v.base = Pool(v, "ARTWORK", 0)
    v.explored = Pool(v, "ARTWORK", 1)
    v.explored.pow2 = true
    v.none = W.Text(v, 11, 0.5)
    v.none:SetPoint("CENTER")
    v.none:SetText("No map picture for this zone")
    v.pins = {}
    v.entries = {}          -- [spot] = { points, parts, rank } for the tooltips, filled by the page
    v.me = CreateFrame("Frame", nil, v)
    v.me:SetSize(16, 16)
    v.me:SetFrameLevel(v:GetFrameLevel() + 30)
    v.me.tex = v.me:CreateTexture(nil, "OVERLAY")
    v.me.tex:SetAllPoints()
    v.me.tex:SetTexture("Interface\\Minimap\\MinimapArrow")
    v.me:Hide()

    local function Pin(i)
        local p = v.pins[i]
        if p then return p end
        p = CreateFrame("Button", nil, v)
        p.edge = p:CreateTexture(nil, "ARTWORK")
        p.edge:SetAllPoints()
        p.edge:SetTexture("Interface\\AddOns\\Destroza_Grinding\\Media\\toggle-knob")
        p.edge:SetVertexColor(0, 0, 0, 0.9)
        p.dot = p:CreateTexture(nil, "OVERLAY")
        p.dot:SetPoint("TOPLEFT", 2, -2)
        p.dot:SetPoint("BOTTOMRIGHT", -2, 2)
        p.dot:SetTexture("Interface\\AddOns\\Destroza_Grinding\\Media\\toggle-knob")
        p:SetScript("OnClick", function(self) if v.onPick then v.onPick(self.spot) end end)
        p:SetScript("OnEnter", function(self)
            local s = self.spot
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(s.name, 1, 1, 1)
            GameTooltip:AddLine(("Mobs %d-%d   %.1f, %.1f"):format(s.lo, s.hi, s.x, s.y), 0.85, 0.85, 0.85)
            local e = v.entries[s]
            if e and e.parts then
                GameTooltip:AddLine(ns.PointsHex(e.points) .. e.points .. " points|r"
                    .. (e.rank and "  |cffaaaaaa#" .. e.rank .. "|r" or "") .. "   " .. ns.XPText(e.parts), 0.85, 0.85, 0.85)
            end
            GameTooltip:Show()
        end)
        p:SetScript("OnLeave", GameTooltip_Hide)
        v.pins[i] = p
        return p
    end

    -- spots: pins of the same zone (the selected one is drawn big, in accent)
    function v:Show_(map, spots, selected)
        self.last = { map, spots, selected }
        -- another zone is shown for a quest giver: come back to this when it is over
        if self.guest and self.guest ~= map then return end
        self:Draw(map, spots, selected)
    end

    function v:Draw(map, spots, selected)
        if self.map ~= map then
            self.map = map
            self.base:Reset()
            self.explored:Reset()
            local ok, drawn = pcall(DrawArt, self, map)
            self.none:SetShown(not (ok and drawn))
        end
        for _, p in ipairs(self.pins) do p:Hide() end
        local r, g, b = W.Accent()
        local n = 0
        for _, s in ipairs(spots) do
            if s.map == map then
                n = n + 1
                local p, on = Pin(n), s == selected
                p.spot = s
                p:SetSize(on and 18 or 11, on and 18 or 11)
                p:SetFrameLevel(self:GetFrameLevel() + (on and 20 or 10))
                p.dot:SetVertexColor(on and r or 1, on and g or 1, on and b or 1, on and 1 or 0.85)
                p:ClearAllPoints()
                p:SetPoint("CENTER", self, "TOPLEFT", s.x / 100 * self:GetWidth(), -s.y / 100 * self:GetHeight())
                p:Show()
            end
        end
        self:UpdateMe()
    end

    -- The quest giver of the quest under the mouse: { m, x, y, g = name }. In
    -- another zone the map changes to it for that time.
    function v:ShowGiver(q)
        if not self.giver then
            local f = CreateFrame("Frame", nil, self)
            f:SetSize(22, 22)
            f:SetFrameLevel(self:GetFrameLevel() + 40)
            f.tex = f:CreateTexture(nil, "OVERLAY")
            f.tex:SetAllPoints()
            f.tex:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
            f.bg = f:CreateTexture(nil, "ARTWORK")
            f.bg:SetColorTexture(0.05, 0.04, 0.03, 0.85)
            f.text = W.Text(f, 11, 1)
            f.bg:SetPoint("TOPLEFT", f.text, "TOPLEFT", -5, 3)
            f.bg:SetPoint("BOTTOMRIGHT", f.text, "BOTTOMRIGHT", 5, -3)
            self.giver = f
        end
        self.guest = q.m
        local away = not self.last or self.last[1] ~= q.m
        if away then self:Draw(q.m, {}) end
        local f, w, h = self.giver, self:GetWidth(), self:GetHeight()
        f:ClearAllPoints()
        f:SetPoint("CENTER", self, "TOPLEFT", q.x / 100 * w, -q.y / 100 * h)
        f.text:SetText(q.g .. (away and "  |cffffd200" .. ns.ZoneName(q.m) .. "|r" or ""))
        -- the name on the side with more room
        f.text:ClearAllPoints()
        if q.x > 55 then f.text:SetPoint("RIGHT", f, "LEFT", -6, 0) else f.text:SetPoint("LEFT", f, "RIGHT", 6, 0) end
        f:Show()
    end

    function v:HideGiver()
        if not self.guest then return end
        self.guest = nil
        self.giver:Hide()
        if self.last and self.last[1] ~= self.map then self:Draw(unpack(self.last, 1, 3)) end
    end

    function v:UpdateMe()
        local map, x, y = ns.PlayerPos()
        local on = map == self.map and x
        self.me:SetShown(on and true or false)
        if not on then return end
        self.me:ClearAllPoints()
        self.me:SetPoint("CENTER", self, "TOPLEFT", x * self:GetWidth(), -y * self:GetHeight())
        local face = GetPlayerFacing and GetPlayerFacing()
        if face then pcall(self.me.tex.SetRotation, self.me.tex, face) end
    end
    return v
end
