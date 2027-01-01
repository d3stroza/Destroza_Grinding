-- Destroza Grinding - Area: the place of the active spot drawn as an area on
-- the minimap and on the world map: the game's own one or Forever World Map.
-- The outlines come from AreaData.lua; spots without one get a circle.
local _, ns = ...

local A = {}
ns.Area = A

local GOLD = { 1, 0.81, 0.36 }
local FILL, EDGE = 0.2, 0.95
local SIZE = { [2548] = { 4850, 3233 } }        -- yards, zones that Data.lua has no size for
local CIRCLE = 60                       -- yards, for spots without an outline
local API_OWNER = "Destroza_Grinding"

local function Zone(map)
    local z = ns.ZONES[map]
    if SIZE[map] then return SIZE[map][1], SIZE[map][2] end
    if z then return z[2], z[3] end
end

local function Plain(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) ~= "number" or issecretvalue and issecretvalue(v) then return false end
    end
    return true
end

-------------------------------------------------------------------------------
-- The outline of a spot: { x1, y1, x2, y2, ... } yards east and south of it
-------------------------------------------------------------------------------
local shapes = {}

function A.Shape(spot)
    local s = shapes[spot.id]
    if s then return s end
    s = { far = 0 }
    for v in (ns.AREAS[spot.id] or ""):gmatch("-?%d+") do s[#s + 1] = tonumber(v) end
    if #s < 6 then
        for i = 0, 23 do
            s[#s + 1] = math.cos(i / 12 * math.pi) * CIRCLE
            s[#s + 1] = math.sin(i / 12 * math.pi) * CIRCLE
        end
    end
    for i = 1, #s, 2 do s.far = math.max(s.far, math.sqrt(s[i] ^ 2 + s[i + 1] ^ 2)) end
    shapes[spot.id] = s
    return s
end

-------------------------------------------------------------------------------
-- Drawing: thin stripes for the inside, lines for the edge
-------------------------------------------------------------------------------
-- The part of a line inside the circle (round) or the box of half w and h
local function Clip(x1, y1, x2, y2, box)
    local dx, dy, t0, t1 = x2 - x1, y2 - y1, 0, 1
    if box.round then
        local a = dx * dx + dy * dy
        local b, c = x1 * dx + y1 * dy, x1 * x1 + y1 * y1 - box.w * box.w
        local d = b * b - a * c
        if a == 0 or d <= 0 then return nil end
        d = math.sqrt(d)
        t0, t1 = math.max(0, (-b - d) / a), math.min(1, (-b + d) / a)
    else
        for _, e in ipairs({ { -dx, x1 + box.w }, { dx, box.w - x1 }, { -dy, y1 + box.h }, { dy, box.h - y1 } }) do
            if e[1] == 0 then
                if e[2] < 0 then return nil end
            elseif e[1] < 0 then
                t0 = math.max(t0, e[2] / e[1])
            else
                t1 = math.min(t1, e[2] / e[1])
            end
        end
    end
    if t0 >= t1 then return nil end
    return x1 + dx * t0, y1 + dy * t0, x1 + dx * t1, y1 + dy * t1
end
A.Clip = Clip

local function Painter(frame, fill)
    local P = { stripes = {}, lines = {} }
    local crossings = {}

    local function Stripe(i)
        local t = P.stripes[i]
        if not t then
            t = frame:CreateTexture(nil, "ARTWORK")
            t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], fill or FILL)
            if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
            P.stripes[i] = t
        end
        return t
    end

    -- each piece of the edge: a dark line below a golden one
    local function Edge(i, x1, y1, x2, y2, thick)
        local pair = P.lines[i]
        if not pair then
            pair = { frame:CreateLine(nil, "ARTWORK", nil, 2), frame:CreateLine(nil, "ARTWORK", nil, 3) }
            pair[1]:SetColorTexture(0, 0, 0, 0.55)
            pair[2]:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], EDGE)
            P.lines[i] = pair
        end
        for k = 1, 2 do
            pair[k]:SetThickness(k == 1 and thick * 2 or thick)
            pair[k]:SetStartPoint("CENTER", frame, x1, y1)
            pair[k]:SetEndPoint("CENTER", frame, x2, y2)
            pair[k]:Show()
        end
    end

    local function Hide(stripes, lines)
        for i = stripes + 1, #P.stripes do P.stripes[i]:Hide() end
        for i = lines + 1, #P.lines do P.lines[i][1]:Hide(); P.lines[i][2]:Hide() end
    end
    function P:Clear() Hide(0, 0) end

    -- pts: x, y from the middle of the frame, y up. box: what may be seen of it,
    -- { w, h, round } or nil. Returns true if something is drawn.
    function P:Draw(pts, box, thick)
        local n, lo, hi = #pts, math.huge, -math.huge
        for i = 2, n, 2 do lo, hi = math.min(lo, pts[i]), math.max(hi, pts[i]) end
        if box then
            lo, hi = math.max(lo, -box.h), math.min(hi, box.h)
        end
        local stripes, lines = 0, 0
        if hi > lo then
            local step = math.max(thick * 1.5, (hi - lo) / 80)
            local rows = math.ceil((hi - lo) / step)
            step = (hi - lo) / rows
            for r = 1, rows do
                local y, c = lo + (r - 0.5) * step, 0
                local x1, y1 = pts[n - 1], pts[n]
                for i = 1, n, 2 do
                    local x2, y2 = pts[i], pts[i + 1]
                    if (y1 > y) ~= (y2 > y) then
                        c = c + 1
                        crossings[c] = x1 + (y - y1) / (y2 - y1) * (x2 - x1)
                    end
                    x1, y1 = x2, y2
                end
                for i = #crossings, c + 1, -1 do crossings[i] = nil end
                table.sort(crossings)
                local most = box and (box.round and math.sqrt(math.max(0, box.w * box.w - y * y)) or box.w) or math.huge
                for i = 1, c - 1, 2 do
                    local a, b = math.max(crossings[i], -most), math.min(crossings[i + 1], most)
                    if b > a then
                        stripes = stripes + 1
                        local t = Stripe(stripes)
                        t:ClearAllPoints()
                        t:SetPoint("BOTTOMLEFT", frame, "CENTER", a, lo + (r - 1) * step)
                        t:SetSize(b - a, step)
                        t:Show()
                    end
                end
            end
        end
        local x1, y1 = pts[n - 1], pts[n]
        for i = 1, n, 2 do
            local x2, y2 = pts[i], pts[i + 1]
            local a, b, c, d = x1, y1, x2, y2
            if box then a, b, c, d = Clip(x1, y1, x2, y2, box) end
            if a then
                lines = lines + 1
                Edge(lines, a, b, c, d, thick)
            end
            x1, y1 = x2, y2
        end
        Hide(stripes, lines)
        return stripes + lines > 0
    end
    return P
end
A.Painter = Painter

-------------------------------------------------------------------------------
-- Minimap
-------------------------------------------------------------------------------
local mini, miniPaint
local spot, shape, home             -- home: { continent, north, west } of the spot
local seen = {}                     -- what the picture was drawn for
local pts = {}

-- Where the spot is in the world, in yards
local function Home(s)
    if not (C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, cont, pos = pcall(C_Map.GetWorldPosFromMapPos, s.map, CreateVector2D(s.x / 100, s.y / 100))
    if not (ok and cont and pos) then return nil end
    local north, west = pos:GetXY()
    if Plain(cont, north, west) then return { cont, north, west } end
end

local function MiniClear()
    if not seen.none then
        miniPaint:Clear()
        wipe(seen)
        seen.none = true
    end
end

-- Returns how long to wait until the next look
local function MiniDraw()
    local north, west, _, cont = UnitPosition("player")
    local radius = C_Minimap.GetViewRadius()
    if not Plain(north, west, cont, radius) or radius <= 0 or cont ~= home[1] then MiniClear() return 0.5 end
    local east, south = north and west - home[3], north - home[2]    -- from you to the spot
    local away = math.sqrt(east * east + south * south) - shape.far
    if away > radius * 1.45 then MiniClear() return away > radius * 3 and 1 or 0.2 end
    local face = 0
    if GetCVar("rotateMinimap") == "1" then
        face = GetPlayerFacing()
        if not Plain(face) then MiniClear() return 0.5 end
    end
    local width = Minimap:GetWidth()
    if math.abs((seen.e or 1e9) - east) < 0.05 and math.abs(seen.s - south) < 0.05 and seen.r == radius
        and seen.f == face and seen.w == width then return 0 end
    wipe(seen)
    seen.e, seen.s, seen.r, seen.f, seen.w = east, south, radius, face, width
    local half = width / 2
    local k, sin, cos = half / radius, math.sin(face), math.cos(face)
    for i = 1, #shape, 2 do
        local x, y = east + shape[i], -(south + shape[i + 1])
        pts[i], pts[i + 1] = (x * cos + y * sin) * k, (y * cos - x * sin) * k
    end
    for i = #pts, #shape + 1, -1 do pts[i] = nil end
    local round = not (GetMinimapShape and GetMinimapShape() == "SQUARE")
    -- EllesmereUI crops a rectangular minimap and keeps the cut in its hit rect
    local crop = 0
    if not round and Minimap.GetHitRectInsets then
        local _, _, top = Minimap:GetHitRectInsets()
        if Plain(top) and top > 0 and top < half then crop = top end
    end
    miniPaint:Draw(pts, { w = half - 1, h = half - 1 - crop, round = round }, 1.3)
    return 0
end
A.MiniDraw = MiniDraw

local function MiniUpdate()
    local on = spot and ns.db.area.minimap and home and UnitPosition and C_Minimap and C_Minimap.GetViewRadius
    if not on then
        if mini then mini:Hide() end
        return
    end
    if not mini then
        mini = CreateFrame("Frame", nil, Minimap)
        mini:SetAllPoints()
        mini:SetFrameLevel(Minimap:GetFrameLevel() + 1)
        miniPaint = Painter(mini, 0.14)         -- the dots of the minimap are below it
        local wait = 0
        mini:SetScript("OnUpdate", function(_, dt)
            wait = wait - dt
            if wait > 0 then return end
            wait = MiniDraw()
        end)
        mini.Now = function() wait = 0 end
    end
    wipe(seen)
    mini.Now()
    mini:Show()
end

-------------------------------------------------------------------------------
-- The game's world map: a frame on its canvas. It looks by itself which zone
-- is shown, nothing of the map is hooked or changed.
-------------------------------------------------------------------------------
local big, bigPaint, looked         -- looked: a spot opened with "World map" that is not active

-- The outline on a picture of the zone, w x h big, seen from the point x0, y0
-- of the picture (right, down)
local function OnZone(s, w, h, x0, y0)
    local zw, zh = Zone(s.map)
    local o, out = A.Shape(s), {}
    if not zw then return nil end
    for i = 1, #o, 2 do
        out[i] = (s.x / 100 + o[i] / zw) * w - x0
        out[i + 1] = y0 - (s.y / 100 + o[i + 1] / zh) * h
    end
    return out
end
A.OnZone = OnZone
A.ZoneSize = Zone

local function BigSpot() return ns.db.area.map and (looked or spot) or nil end

local function BigDraw(self)
    local s, map = BigSpot(), WorldMapFrame:GetMapID()
    local canvas = WorldMapFrame:GetCanvas()
    local w, h = canvas:GetSize()
    local scale = WorldMapFrame.GetCanvasScale and WorldMapFrame:GetCanvasScale() or 1
    if not Plain(w, h, scale) or w <= 0 or scale <= 0 then return end
    local key = (s and s.id or "") .. ":" .. tostring(map) .. ":" .. w .. ":" .. scale
    if self.key == key then return end
    self.key = key
    local out = s and s.map == map and OnZone(s, w, h, w / 2, h / 2)
    if out then bigPaint:Draw(out, nil, 1.6 / scale) else bigPaint:Clear() end
end

local function BigUpdate()
    if big then big.key = nil return end
    if not (BigSpot() and WorldMapFrame and WorldMapFrame.GetCanvas) then return end
    local canvas = WorldMapFrame:GetCanvas()
    if not canvas then return end
    big = CreateFrame("Frame", nil, canvas)
    big:SetAllPoints(canvas)
    big:SetFrameLevel(math.min(9000, canvas:GetFrameLevel() + 2100))     -- above the map pictures
    bigPaint = Painter(big)
    big:SetScript("OnUpdate", BigDraw)
    big:SetScript("OnHide", function() looked = nil end)
end

-------------------------------------------------------------------------------
-- Forever World Map: its API takes pins, not areas. Invisible pins on the
-- outline tell where the zone is in its window; the area is drawn between them.
-- Should it change one day, the pins are shown as dots instead.
-------------------------------------------------------------------------------
local fwm, fwmPaint, fwmFrames, fwmSpot, fwmDots
local fwmMisses = 0
local ANCHORS = 24

local function FwmPins(s, dots)
    local api = ForeverWorldMapAPI
    api.ClearPins(API_OWNER)
    fwmFrames, fwmSpot, fwmDots = nil, s, dots
    if not s then return end
    local zw, zh = Zone(s.map)
    local o = A.Shape(s)
    if not zw then return end
    local corners, n = #o / 2, 0
    local every = math.max(1, math.ceil(corners / ANCHORS))
    for c = 1, corners, dots and 1 or every do
        local x, y = s.x / 100 + o[c * 2 - 1] / zw, s.y / 100 + o[c * 2] / zh
        if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            n = n + 1
            api.AddPin(API_OWNER, c, { uiMapID = s.map, x = x, y = y, size = 8, round = true, alwaysShow = true,
                icon = "Interface\\Buttons\\WHITE8X8", color = { GOLD[1], GOLD[2], GOLD[3], dots and 0.9 or 0 } })
        end
    end
end

-- Our pins among the frames of its window: [corner] = frame
local function FindPins(frame, depth, out, state)
    for _, f in ipairs({ frame:GetChildren() }) do
        local e = type(f) == "table" and rawget(f, "entry")
        if type(e) == "table" then
            state.pins = true
            local id = type(e.id) == "string" and e.id:match("^" .. API_OWNER .. "%z[ns]:(%d+)$")
            if id and f:IsShown() then out[tonumber(id)] = f end
        elseif depth > 0 and f.GetChildren then
            FindPins(f, depth - 1, out, state)
        end
    end
    return out
end

local function Centre(f)
    local x, y = f:GetCenter()
    local scale = f:GetEffectiveScale()
    if Plain(x, y, scale) then return x * scale, y * scale end
end

local function FwmDraw(self, dt)
    local window = ForeverWorldMapWindow
    if not (window and window:IsShown()) or not fwmSpot or fwmDots then
        if self.drawn then fwmPaint:Clear(); self.drawn = nil end
        return
    end
    -- the pins change hands when the map moves: look for them again now and then
    self.wait = (self.wait or 0) - dt
    local bad = not fwmFrames
    for c, f in pairs(fwmFrames or {}) do
        local e = rawget(f, "entry")
        if not (f:IsShown() and e and e.id and e.id:sub(-#tostring(c) - 1) == ":" .. c) then bad = true break end
    end
    if bad or self.wait <= 0 then
        if bad and self.wait > 0 and self.wait < 0.95 and not fwmFrames then return end
        self.wait = 1
        local state = {}
        fwmFrames = FindPins(window, 3, {}, state)
        if not next(fwmFrames) then
            fwmFrames = nil
            -- its window shows our zone for a while without a single pin we can read
            fwmMisses = not state.pins and ForeverWorldMapAPI.GetShownMapID() == fwmSpot.map and fwmMisses + 1 or 0
            if fwmMisses >= 4 then FwmPins(fwmSpot, true) end
        end
    end
    -- the two that are farthest apart
    local o, a, b, most = A.Shape(fwmSpot), nil, nil, 0
    for c in pairs(fwmFrames or {}) do
        for d in pairs(fwmFrames) do
            local gap = (o[c * 2 - 1] - o[d * 2 - 1]) ^ 2 + (o[c * 2] - o[d * 2]) ^ 2
            if gap > most then a, b, most = c, d, gap end
        end
    end
    if not a or not fwmFrames[a]:GetParent() then
        if self.drawn then fwmPaint:Clear(); self.drawn = nil end
        return
    end
    local layer = fwmFrames[a]:GetParent()
    if fwm.host ~= layer then
        fwm.host = layer
        fwm:SetParent(layer)
        fwm:ClearAllPoints()
        fwm:SetAllPoints(layer)
        fwm:SetFrameLevel(layer:GetFrameLevel())
    end
    local ax, ay = Centre(fwmFrames[a])
    local bx, by = Centre(fwmFrames[b])
    local cx, cy = Centre(fwm)
    if not (ax and bx and cx) then return end
    local s = fwm:GetEffectiveScale()
    local k = math.sqrt(((ax - bx) ^ 2 + (ay - by) ^ 2) / most) / s
    local x0, y0 = (ax - cx) / s - o[a * 2 - 1] * k, (ay - cy) / s + o[a * 2] * k
    if self.drawn and math.abs(self.x0 - x0) < 0.1 and math.abs(self.y0 - y0) < 0.1 and math.abs(self.k / k - 1) < 0.001 then return end
    self.x0, self.y0, self.k = x0, y0, k
    local out = {}
    for i = 1, #o, 2 do out[i], out[i + 1] = x0 + o[i] * k, y0 - o[i + 1] * k end
    self.drawn = fwmPaint:Draw(out, { w = fwm:GetWidth() / 2, h = fwm:GetHeight() / 2 }, 1.6)
end
A.FwmDraw = FwmDraw

local function FwmUpdate()
    if not (type(ForeverWorldMapAPI) == "table" and ForeverWorldMapAPI.AddPin and ForeverWorldMapAPI.OnMapChanged) then return end
    local s = BigSpot()
    if s == fwmSpot then return end
    if not fwm then
        fwm = CreateFrame("Frame", nil, UIParent)
        fwmPaint = Painter(fwm)
        local watch = CreateFrame("Frame")
        A.fwmWatch = watch
        watch:Hide()
        watch:SetScript("OnUpdate", FwmDraw)
        watch:SetShown(ForeverWorldMapAPI.IsShown())
        ForeverWorldMapAPI.OnMapChanged(API_OWNER, function(_, shown)
            watch:SetShown(shown)
            if not shown and looked then looked = nil; A.Update() end
        end)
    end
    fwmPaint:Clear()
    A.fwmWatch.drawn = nil
    FwmPins(s)
end

-------------------------------------------------------------------------------
-- After every change of the active spot or the options
function A.Update()
    local now = ns.ActiveSpot()
    if now ~= spot or now and not home then
        spot, shape, home = now, now and A.Shape(now), now and Home(now)
    end
    for _, part in ipairs({ MiniUpdate, BigUpdate, FwmUpdate }) do
        local ok, err = pcall(part)
        if not ok and not A.told then
            A.told = true
            ns.Print("The area could not be drawn - please send this to the author:")
            print("|cffff5555" .. tostring(err) .. "|r")
        end
    end
end

-- "World map" for a spot that is not the active one: its area until the map is closed
function A.Look(s)
    looked = s ~= spot and s or nil
    A.Update()
end
