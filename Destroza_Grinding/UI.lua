-- Destroza Grinding - main window (EllesmereUI look): Spots | Route | ... | Options | Profiles
local ADDON, ns = ...
local W = ns.W

local WIN_W, WIN_H = 1300, 740
local PAGE_W = 940               -- Route, Options and Profiles are narrower and stand in the middle
local TABS = { { "spots", "Spots" }, { "dungeons", "Dungeons" }, { "route", "Route" }, { "consumables", "Consumables" }, { "enchants", "Enchants" }, { "options", "Options" }, { "profiles", "Profiles" } }

local frame
local pages, tabs = {}, {}

local function Hex()
    local r, g, b = W.Accent()
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function ShowPage()
    if not pages[ns.db.page] then ns.db.page = "spots" end
    local r, g, b = W.Accent()
    for key, p in pairs(pages) do
        local on = ns.db.page == key
        p:SetShown(on)
        tabs[key].text:SetTextColor(1, 1, 1, on and 1 or 0.6)
        tabs[key].under:SetColorTexture(r, g, b, 1)
        tabs[key].under:SetShown(on)
        if on and p.Refresh then p:Refresh() end
    end
end

-------------------------------------------------------------------------------
-- Options page
-------------------------------------------------------------------------------
local function BuildOptions(page)
    local checks = {}
    local function Column(x)
        local col = CreateFrame("Frame", nil, page)
        col:SetPoint("TOPLEFT", x, -8)
        col:SetSize(452, 540)
        W.Skin(col, 0.25, 0.06, 0, 0, 0)
        local y = -12
        local C = {}
        function C.Head(text) if y < -20 then y = y - 12 end
            local s = W.Section(col, text); s:SetPoint("TOPLEFT", 12, y); y = y - 20 end
        function C.Check(label, get, set, tip)
            local c = W.Check(col, label, get, set, tip)
            c:SetPoint("TOPLEFT", 12, y)
            c:SetPoint("RIGHT", col, "RIGHT", -12, 0)
            y = y - W.CHECK_ROW
            checks[#checks + 1] = c
            return c
        end
        function C.Dropdown(label, w, items, get, set, tip)
            local l = W.Text(col, 12, 0.85)
            l:SetPoint("TOPLEFT", 12, y - 5)
            l:SetText(label)
            local d = W.Dropdown(col, w, items, get, set)
            d:SetPoint("TOPRIGHT", col, "TOPRIGHT", -12, y)
            d:HookScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(label, 1, 1, 1)
                GameTooltip:AddLine(tip(), 0.85, 0.85, 0.85, true)
                GameTooltip:Show()
            end)
            d:HookScript("OnLeave", GameTooltip_Hide)
            y = y - 28
            checks[#checks + 1] = d
        end
        function C.Button(label, w, onClick, tip)
            y = y - 4
            local b = W.Button(col, label, w, 22, onClick, tip)
            b:SetPoint("TOPLEFT", 12, y)
            y = y - 28
        end
        return C
    end
    local a = Column(8)
    a.Head("Tracker")
    a.Check("Show the tracker while a spot is active", function() return ns.db.tracker.enabled end,
        function(v) ns.db.tracker.enabled = v; ns.Tracker.Update() end,
        "Small frame with the values you choose below. Right-click on it opens this window, right-click on the minimap button shows or hides it.\nXP and gold are only measured while it is on screen; hidden, the addon does nothing in the background.")
    a.Check("Also without an active spot", function() return ns.db.tracker.always end,
        function(v) ns.db.tracker.always = v; ns.Tracker.Update() end, "Shows your values wherever you grind.")
    a.Check("Lock its position", function() return ns.db.tracker.locked end,
        function(v) ns.db.tracker.locked = v end, "The tracker can't be dragged any more.")
    a.Button("Reset position", 120, function() ns.Tracker.ResetPos() end, "Back to the top of the screen.")
    a.Head("Values on the tracker")
    a.Dropdown("Big value", 150, ns.Tracker.Labels, function() return ns.Tracker.Big()[2] end, ns.Tracker.SetBig,
        function() return "This value is shown large on the left of the tracker, the ones switched on below stand small next to it." end)
    local TIPS = {
        run = "Since your first fight after a restart, breaks included.",
        rate = "Measured from your kills, without the rested bonus: shows how good the spot really is. With rested XP the value with the bonus stands small below it. Shows after 3 minutes.",
        gold = "Money and items you looted, over the same time as the XP. Loot of your own Target Dummies does not count. Shows after 3 minutes. Prices: see Gold per hour on the right.",
        time = "At the pace of this session. Knows when your rested XP runs out.",
        kills = "How many mobs are left, from the average of your last 100 kills. Jumps at the start and gets steadier with every kill. Knows when your rested XP runs out.",
        xpkill = "Average of your last 100 kills, without the rested bonus.",
    }
    for _, v in ipairs(ns.Tracker.VALUES) do
        a.Check(v[2], function() return ns.db.tracker.show[v[1]] end,
            function(on) ns.db.tracker.show[v[1]] = on; ns.Tracker.Update() end, TIPS[v[1]])
    end
    a.Head("Area of the active spot")
    a.Check("On the minimap", function() return ns.db.area.minimap end,
        function(v) ns.db.area.minimap = v; ns.Area.Update() end, "Shows where the mobs of your spot stand as a golden area. \"Go there\" makes a spot the active one.")
    a.Check("On the world map", function() return ns.db.area.map end,
        function(v) ns.db.area.map = v; ns.Area.Update() end, "On the game's map and on Forever World Map. The button \"World map\" shows the area of any spot until you close the map.")
    local c = Column(468)
    c.Head("Measuring")
    c.Dropdown("Time for the values per hour", 150, function() return ns.Session.TIME_MODES end,
        function() return ns.db.timeMode end,
        function(v) ns.db.timeMode = v; ns.Tracker.Update() end, function()
            return "Without long breaks: breaks of more than 3 minutes between two kills are left out. Shows how good the spot is.\n"
                .. "Real time: everything since your first fight counts, also vendor trips and deaths. Shows how fast you level.\n"
                .. "For XP, gold and kills per hour and time to level. The values saved for each spot never contain long breaks."
        end)
    c.Button("Restart measuring", 130, ns.Session.Restart,
        "Starts all measured values of this session again, same as the round arrow on the tracker. The values saved for each spot stay.")
    c.Button("Delete values of all spots", 180, function()
        W.Dialog({ title = "Delete measured values", text = "Delete the XP and gold per hour you measured at every spot on this character?",
            ok = "Delete", onOk = function() wipe(ns.cdb.stats); ns.Refresh() end })
    end, "Deletes the XP and gold per hour measured at each spot on this character.")
    c.Button("Delete only the gold of all spots", 210, function()
        W.Dialog({ title = "Delete measured gold", text = "Delete the gold per hour you measured at every spot on this character? XP and kills stay.",
            ok = "Delete", onOk = function() for _, st in pairs(ns.cdb.stats) do st.loot = nil end ns.Refresh() end })
    end, "Useful when something wrong was counted, for example the loot of Target Dummies before version 1.17.0. XP and kills per hour stay.")
    c.Head("Points of the spots")
    c.Check("I pull several mobs at once (AoE)", function() return ns.Engine.Pace().aoe end,
        function(v) ns.cdb.aoe = v; ns.Refresh() end,
        "On: dense spots with few casters count with your AoE pace, all others with your single-target pace. Off: one pace everywhere.\nThe pace comes from what you measured at your spots. Saved for each character; until you choose, the addon goes by your class and your measured kills.")
    c.Dropdown("Layer changes an hour", 60, function() return { "Off", "4", "6", "8", "10", "12", "15", "20" } end,
        function() return ns.Engine.Layers() > 0 and tostring(ns.Engine.Layers()) or "Off" end,
        function(v)
            ns.db.layers = { on = v ~= "Off", perHour = tonumber(v) or 10 }
            ns.Refresh()
        end, function() return "Only if you change the layer on purpose. Each change is a full camp at once, so camps with many mobs gain most. The rest of the hour counts with the respawn." end)
    c.Button("Bring back hidden spots", 160, function() wipe(ns.db.ignored); ns.Refresh() end,
        "Shows the spots again that you hid with a right-click.")
    c.Head("General")
    c.Check("Find the spot by itself", function() return ns.db.autoSpot ~= false end,
        function(v) ns.db.autoSpot = v end, "When you kill 3 mobs of a spot inside its area while this window or the tracker is open, it becomes your active spot. On the way to a spot you chose it takes 8. Off in dungeons, raids and battlegrounds.")
    c.Check("Tell me when a level-up makes another spot better", function() return ns.db.levelUp end,
        function(v) ns.db.levelUp = v end, "One line in the chat, only while a spot is active and only when the other one is clearly better.")
    c.Check("\"Go there\" also opens the world map", function() return ns.db.openMap end,
        function(v) ns.db.openMap = v end)
    c.Check("Minimap button", function() return not ns.db.minimap.hide end,
        function(v) ns.db.minimap.hide = not v; ns.UpdateMinimapButton() end, "Without it: /dgrind opens the window.")
    c.Head("Gold per hour")
    local gear
    c.Dropdown("Prices for your loot", 130, function() return { ns.Gold.AUCTION, ns.Gold.VENDOR } end,
        function() return ns.db.gold.source end,
        function(v)
            ns.db.gold.source = v
            gear:SetShown(v == ns.Gold.AUCTION)
            ns.Tracker.Update()
        end, function()
            local from = ns.Gold.Source()
            return "Auction house: your last scan (" .. (from or "no price addon found, so vendor prices are used")
                .. "), minus the 5% cut. Items that sell better at the vendor, grey and soulbound items count with the vendor price. "
                .. "Changing it also converts what you have measured."
        end)
    gear = c.Check("Weapons and armor at auction prices too", function() return ns.db.gold.gear end,
        function(v) ns.db.gold.gear = v; ns.Tracker.Update() end,
        "Off: they count with the vendor price. Useful when a single overpriced auction makes your gold per hour look too good.")
    function page:Refresh()
        W.UpdateAll(checks)
        gear:SetShown(ns.db.gold.source == ns.Gold.AUCTION)
    end
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------
local function Build()
    frame = CreateFrame("Frame", "Destroza_GrindingFrame", UIParent)
    ns.frame = frame
    frame:SetSize(WIN_W, WIN_H)
    frame:SetPoint("CENTER")
    -- on a small screen (or with a big UI scale) smaller instead of cut off
    local room = math.min((UIParent:GetWidth() - 20) / WIN_W, (UIParent:GetHeight() - 20) / WIN_H)
    if room < 1 and room > 0.3 then frame:SetScale(room) end
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    W.Skin(frame, 0.96, 0.08)
    tinsert(UISpecialFrames, frame:GetName())

    local title = W.Text(frame, 14, 1)
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText(Hex() .. "Destroza|r Grinding")

    local x = 170
    for _, t in ipairs(TABS) do
        local key = t[1]
        local tb = CreateFrame("Button", nil, frame)
        tb:SetHeight(30)
        tb:SetPoint("TOPLEFT", x, -5)
        tb.text = W.Text(tb, 13, 1)
        tb.text:SetPoint("CENTER")
        tb.text:SetText(t[2])
        tb:SetWidth(math.ceil(tb.text:GetStringWidth()) + 22)
        tb.under = tb:CreateTexture(nil, "OVERLAY")
        tb.under:SetPoint("BOTTOMLEFT", 10, 0)
        tb.under:SetPoint("BOTTOMRIGHT", -10, 0)
        tb.under:SetHeight(2)
        tb:SetScript("OnClick", function() ns.db.page = key; ShowPage() end)
        tabs[key] = tb
        x = x + tb:GetWidth()
    end

    local close = CreateFrame("Button", nil, frame)
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", -6, -6)
    close.text = W.Text(close, 16, 0.6)
    close.text:SetPoint("CENTER")
    close.text:SetText("x")
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1, 1) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1, 0.6) end)
    close:SetScript("OnClick", function() frame:Hide() end)

    local ver = W.Text(frame, 10, W.DIM_A)
    ver:SetPoint("RIGHT", close, "LEFT", -8, 0)
    ver:SetJustifyH("RIGHT")
    ver:SetText("v" .. (((C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata)(ADDON, "Version") or "?"))

    local line = frame:CreateTexture(nil, "BORDER")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetPoint("TOPLEFT", 1, -38)
    line:SetPoint("TOPRIGHT", -1, -38)
    line:SetHeight(1)

    for _, t in ipairs(TABS) do
        local p = CreateFrame("Frame", nil, frame)
        if t[1] == "spots" or t[1] == "dungeons" or t[1] == "consumables" or t[1] == "enchants" then
            p:SetPoint("TOPLEFT", 0, -38)
            p:SetPoint("BOTTOMRIGHT")
        else
            p:SetPoint("TOP", 0, -38)
            p:SetPoint("BOTTOM")
            p:SetWidth(PAGE_W)
        end
        p:Hide()
        pages[t[1]] = p
    end
    ns.SpotsUI.Build(pages.spots, WIN_W, WIN_H - 38)
    ns.DungeonsUI.Build(pages.dungeons, WIN_W, WIN_H - 38)
    ns.RouteUI.Build(pages.route)
    ns.PrepUI.BuildConsumables(pages.consumables)
    ns.PrepUI.BuildEnchants(pages.enchants)
    BuildOptions(pages.options)
    if DestrozaProfiles.Embed then DestrozaProfiles.Embed(pages.profiles, "grinding") end

    frame:SetScript("OnShow", ShowPage)
    frame:Hide()
end

function ns.Toggle(page)
    if not frame then Build() end
    if page then
        ns.db.page = page
        if frame:IsShown() then ShowPage() else frame:Show() end
        return
    end
    frame:SetShown(not frame:IsShown())
end

-- Opens the Spots tab at this spot, seen from this level
function ns.ShowSpot(spot, level)
    ns.SpotsUI.Show(spot, level)
    ns.Toggle("spots")
end

function ns.WindowShown() return frame ~= nil and frame:IsShown() end

function ns.HideWindow()
    if frame then frame:Hide() end
end

function ns.RefreshWindow()
    if frame and frame:IsShown() then ShowPage() end
end
