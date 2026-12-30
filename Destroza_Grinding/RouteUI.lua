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
    row:SetScript("OnClick", function(self) ns.ShowSpot(self.e.spot, math.max(ns.Level(), self.e.from)) end)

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

function U.Build(page)
    local suggest = W.Button(page, "Suggest route", 120, 22, R.Suggest,
        "Fills the levels up to the maximum with good spots, your favorites first. Stops you added or changed yourself stay, earlier suggestions are replaced.")
    suggest:SetPoint("TOPLEFT", 14, -11)
    local clear = W.Button(page, "Clear", 60, 22, function()
        W.Dialog({ title = "Clear the route", text = "Remove all stops of this character's route?", ok = "Clear", onOk = R.Clear })
    end, "Removes all stops.")
    clear:SetPoint("LEFT", suggest, "RIGHT", 6, 0)
    local hint = W.Text(page, 11, 0.6)
    hint:SetPoint("LEFT", clear, "RIGHT", 12, 0)
    hint:SetPoint("RIGHT", page, "RIGHT", -14, 0)

    local heads = {}
    for _, h in ipairs({ { "Levels", 14 + 42 }, { "Spot", 148 }, { "Mobs", 528 }, { "XP/h at the start", 622 } }) do
        local t = W.Text(page, 10, 0.5)
        t:SetPoint("TOPLEFT", h[2], -44)
        t:SetText(h[1])
        heads[#heads + 1] = t
    end
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", 14, -60)
    holder:SetPoint("BOTTOMRIGHT", -14, 14)
    local content = W.ScrollPage(holder)
    local rows = {}
    local empty = W.Text(holder, 12, 0.6)
    empty:SetPoint("TOPLEFT", 4, -14)
    empty:SetWidth(860)
    empty:SetWordWrap(true)

    function page:Refresh()
        local list, level = R.List(), ns.Level()
        local due = R.Due(level)
        local hex = Hex()
        local r, g, b = W.Accent()
        clear:SetShown(#list > 0)
        suggest:SetShown(level < ns.MaxLevel())
        hint:SetText(#list > 0 and "Saved for this character. Click a stop to see it on the map." or "")
        for _, t in ipairs(heads) do t:SetShown(#list > 0) end
        empty:SetShown(#list == 0)
        empty:SetText(level >= ns.MaxLevel() and "You are at the maximum level, there is nothing left to plan."
            or "No stops yet. Right-click a spot in the Spots tab and choose \"Add to route\", or let the addon suggest a route.\n\nWhen a level-up reaches the next stop, a line in the chat tells you, and > on the tracker takes you there.")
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
                .. (due and due.stop == e.stop and "   " .. hex .. "now|r" or ""))
            row.mobs:SetText(("%d-%d"):format(s.lo, s.hi))
            local at = math.max(math.min(level, e.to), e.from)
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
