-- Destroza Grinding - PrepUI: the Consumables and Enchants tabs
local _, ns = ...
local W, P = ns.W, ns.Prep

local U = {}
ns.PrepUI = U

local ROW_H = 38
local PAGE_W = 1300
local X_NAME, X_MORE = 210, 590         -- columns of a row: name, what stands beside it

local function Hex()
    local r, g, b = W.Accent()
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function Cost(copper, unknown)
    if not copper or copper <= 0 then return "|cff888888no price|r" end
    return ns.Gold.Format(copper) .. (unknown and "|cff888888 + ?|r" or "")
end

-------------------------------------------------------------------------------
-- Popup with the alternatives of a row
-------------------------------------------------------------------------------
local menu
local MENU_W, MENU_ROW, MENU_MAX = 420, 20, 18

-- items = { { text, right, on, tip = function(row), click = function }, ... }
local function OpenMenu(title, items, width)
    if not menu then
        menu = CreateFrame("Frame", "Destroza_GrindingMenu", UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        W.Skin(menu, 0.98, 0.15)
        W.CloseOnOutsideClick(menu)
        tinsert(UISpecialFrames, menu:GetName())
        menu.title = W.Text(menu, 11, 0.6)
        menu.title:SetPoint("TOPLEFT", 10, -8)
        menu.rows = {}
    end
    menu:Hide()
    menu.title:SetText(title)
    local n = math.min(#items, MENU_MAX)
    for i = 1, n do
        local r = menu.rows[i]
        if not r then
            r = CreateFrame("Button", nil, menu)
            r:SetHeight(MENU_ROW)
            r:SetPoint("TOPLEFT", 1, -24 - (i - 1) * MENU_ROW)
            r:SetPoint("RIGHT", -1, 0)
            r.hl = r:CreateTexture(nil, "BACKGROUND")
            r.hl:SetAllPoints()
            r.hl:SetColorTexture(1, 1, 1, 0.06)
            r.hl:Hide()
            r.right = W.Text(r, 11, 0.9)
            r.right:SetPoint("RIGHT", -10, 0)
            r.right:SetJustifyH("RIGHT")
            r.text = W.Text(r, 11, 0.9)
            r.text:SetPoint("LEFT", 10, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
            r:SetScript("OnEnter", function(self) self.hl:Show(); if self.item.tip then self.item.tip(self) end end)
            r:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip_Hide() end)
            r:SetScript("OnClick", function(self) menu:Hide(); self.item.click() end)
            menu.rows[i] = r
        end
        local it = items[i]
        r.item = it
        r.text:SetText(it.text)
        r.right:SetText(it.right or "")
        if it.on then r.text:SetTextColor(W.Accent()) else r.text:SetTextColor(1, 1, 1, 0.9) end
        r:Show()
    end
    for i = n + 1, #menu.rows do menu.rows[i]:Hide() end
    menu:SetSize(width or MENU_W, 30 + n * MENU_ROW)
    W.AtCursor(menu)
    menu:Show()
end
U.OpenMenu = OpenMenu

-------------------------------------------------------------------------------
-- Shared parts of both tabs
-------------------------------------------------------------------------------
local function Label(page, text, x, y)
    local l = W.Text(page, 11, 0.6)
    l:SetPoint("TOPLEFT", x, y)
    l:SetText(text)
    return l
end

local function Drop(page, x, w, label, tip, items, get, set)
    Label(page, label, x, -10)
    local d = W.Dropdown(page, w, items, get, set)
    d:SetPoint("TOPLEFT", x, -24)
    W.Tip(d, label, tip)
    return d
end

local function RoleDrop(page, x, refresh)
    return Drop(page, x, 130, "Role", "What the items are ranked for. Saved for each character.",
        function() local t = {} for i, r in ipairs(P.ROLES) do t[i] = r.name end return t end,
        function() return P.Role().name end,
        function(v)
            for _, r in ipairs(P.ROLES) do if r.name == v then P.Char().role = r.key end end
            refresh()
        end)
end

-- Level with - and +; get() -> level shown
local function LevelStep(page, x, state, refresh)
    Label(page, "Level", x, -10)
    local minus = W.Button(page, "-", 22, 22, function() state.Step(-1) end, "Look at a lower level.")
    minus:SetPoint("TOPLEFT", x, -24)
    local lv = W.Text(page, 14, 1)
    lv:SetPoint("LEFT", minus, "RIGHT", 0, 0)
    lv:SetWidth(34)
    lv:SetJustifyH("CENTER")
    local plus = W.Button(page, "+", 22, 22, function() state.Step(1) end, "What can you use at the next levels?")
    plus:SetPoint("LEFT", minus, "RIGHT", 34, 0)
    local mine = W.Button(page, "Mine", 44, 22, function() state.view = nil; refresh() end, "Back to your level.")
    mine:SetPoint("LEFT", plus, "RIGHT", 4, 0)
    function state.Step(n)
        local own = ns.Level()
        local v = math.max(1, math.min(ns.MaxLevel(), (state.view or own) + n))
        state.view = v ~= own and v or nil
        refresh()
    end
    function state.Level() return state.view or ns.Level() end
    function state.Paint()
        lv:SetText(tostring(state.Level()))
        mine:SetAlpha(state.view and 1 or 0.4)
    end
end

-- A row: checkbox, icon, two lines on the left, two on the right
local function MakeRow(parent, i, onCheck, onClick, onTip)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H - 4)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:SetPoint("RIGHT", -8, 0)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    W.Skin(row, 0.35, 0.06, 0, 0, 0)
    row.hl = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.05)
    row.hl:Hide()
    local box = CreateFrame("Button", nil, row)
    box:SetSize(16, 16)
    box:SetPoint("LEFT", 10, 0)
    W.Skin(box, 0.6, 0.3, 0.03, 0.025, 0.02)
    box.mark = box:CreateTexture(nil, "ARTWORK")
    box.mark:SetPoint("TOPLEFT", 3, -3)
    box.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    box:SetScript("OnClick", function() onCheck(row.data) end)
    W.Tip(box, "On the list", "Only checked rows count for the total and go on the Shopping List.")
    row.box = box
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(26, 26)
    row.icon:SetPoint("LEFT", 36, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.kind = W.Text(row, 11, 0.55)
    row.kind:SetPoint("LEFT", 72, 0)
    row.kind:SetWidth(132)
    row.cost = W.Text(row, 12, 0.95)
    row.cost:SetPoint("RIGHT", -12, 0)
    row.cost:SetWidth(110)
    row.cost:SetJustifyH("RIGHT")
    row.note = W.Text(row, 11, 0.7)
    row.note:SetPoint("RIGHT", -140, 0)
    row.note:SetWidth(190)
    row.note:SetJustifyH("RIGHT")
    row.name = W.Text(row, 12, 1)
    row.name:SetPoint("TOPLEFT", X_NAME, -5)
    row.name:SetWidth(X_MORE - X_NAME - 16)
    row.sub = W.Text(row, 10, 0.65)
    row.sub:SetPoint("BOTTOMLEFT", X_NAME, 5)
    row.sub:SetWidth(X_MORE - X_NAME - 16)
    row.more = W.Text(row, 11, 0.9)
    row.more:SetPoint("TOPLEFT", X_MORE, -5)
    row.more:SetWidth(360)
    row.more2 = W.Text(row, 10, 0.6)
    row.more2:SetPoint("BOTTOMLEFT", X_MORE, 5)
    row.more2:SetWidth(360)
    row:SetScript("OnEnter", function(self) self.hl:Show(); onTip(self, self.data) end)
    row:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip_Hide() end)
    row:SetScript("OnClick", function(self) onClick(self.data) end)
    function row:Check(on)
        local r, g, b = W.Accent()
        self.box.mark:SetColorTexture(r, g, b, 1)
        self.box.mark:SetShown(on)
        self:SetAlpha(on and 1 or 0.55)
    end
    return row
end

local function ItemIcon(id)
    return C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400
end

local function ItemName(id)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    return info and (info(id))
end

-- Page body: scrolling rows above a footer line. titles: of the columns
local function Body(page, titles, onCheck, onClick, onTip)
    for i, x in ipairs({ 72, X_NAME, X_MORE }) do Label(page, titles[i], 14 + x, -56) end
    for i, x in ipairs({ -164, -36 }) do
        local l = Label(page, titles[i + 3], 0, 0)
        l:ClearAllPoints()
        l:SetPoint("TOPRIGHT", x, -56)
    end
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", 14, -74)
    holder:SetPoint("BOTTOMRIGHT", -10, 48)
    local content = W.ScrollPage(holder)
    local rows = {}
    return function(list, paint)
        for i, d in ipairs(list) do
            local row = rows[i] or MakeRow(content, i, onCheck, onClick, onTip)
            rows[i] = row
            row.data = d
            paint(row, d)
            row:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, #list * ROW_H))
        holder.ScrollPaint()
    end, holder
end

local function Footer(page, onShop, tip)
    local total = W.Text(page, 13, 1)
    total:SetPoint("BOTTOMLEFT", 16, 24)
    local hint = W.Text(page, 10, 0.5)
    hint:SetPoint("BOTTOMLEFT", 16, 9)
    hint:SetWidth(PAGE_W - 200)
    local shop = W.Button(page, "Shopping List", 130, 26, onShop, tip)
    shop:SetPoint("BOTTOMRIGHT", -16, 12)
    return total, hint
end

-- repaint when bags or gear change and when item texts arrive
local function Live(page)
    local waiting
    local function Soon()
        if waiting or not page:IsVisible() then return end
        waiting = true
        C_Timer.After(0.3, function() waiting = nil; if page:IsVisible() then page:Refresh() end end)
    end
    page:SetScript("OnEvent", Soon)
    page:SetScript("OnShow", function(self)
        self:RegisterEvent("BAG_UPDATE_DELAYED")
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        pcall(self.RegisterEvent, self, "TRAIT_CONFIG_UPDATED")     -- Legacy talents
        P.OnLoaded(Soon)
    end)
    page:SetScript("OnHide", function(self) self:UnregisterAllEvents(); if menu then menu:Hide() end end)
end

-------------------------------------------------------------------------------
-- Consumables
-------------------------------------------------------------------------------
local KIND = { food = "Food", elixir = "Elixir", scroll = "Scroll", weapon = "Weapon buff", flask = "Flask", potion = "Potion",
    fire = "Camping", camp = "Camping", dummy = "Engineering" }

-- One colour per buff, the same as in Raid Prep of Destroza Crafts
local COLOR = {
    food = { 0.74, 0.53, 0.32 }, weapon = { 0.82, 0.84, 0.88 }, str = { 1.00, 0.82, 0.20 }, agi = { 0.36, 0.86, 0.36 },
    ap = { 1.00, 0.42, 0.22 }, phys = { 0.80, 0.56, 0.34 }, sp = { 0.52, 0.50, 1.00 }, school = { 0.58, 0.42, 0.80 },
    heal = { 1.00, 0.95, 0.62 }, int = { 0.36, 0.60, 1.00 }, spi = { 0.76, 0.90, 1.00 }, mana = { 0.25, 0.85, 0.95 },
    hp = { 1.00, 0.62, 0.18 }, armor = { 0.66, 0.70, 0.76 }, sta = { 0.86, 0.79, 0.60 }, regen = { 0.95, 0.45, 0.55 },
    flask = { 0.86, 0.42, 0.95 }, potion = { 0.92, 0.28, 0.28 }, fire = { 0.98, 0.40, 0.12 }, camp = { 0.30, 0.82, 0.70 },
    dummy = { 0.88, 0.56, 0.30 },
}
local GROUPS = {
    { "Food & Camp", { food = true, camp = true, fire = true } },
    { "Weapon", { weapon = true } },
    { "Elixirs & Scrolls" },                -- everything else
    { "Backup & Extras", { potion = true, dummy = true } },
}
local function GroupOf(line)
    for i, g in ipairs(GROUPS) do if g[2] and g[2][line] then return i end end
    return 3
end

-- what Target Dummies bring after their cost
local function Signed(n) return (n < 0 and "|cffff6a5a-" or "|cff5fd97a+") .. ns.Gold.Format(math.abs(n)) .. "|r" end
local function Hourly(e) return (e.hour < 0 and "-" or "+") .. ns.Gold.Format(math.abs(e.hour)) .. " an hour" end

local function BuffTip(owner, e, row)
    local c = e.c
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(c.id) else GameTooltip:AddLine(c.n, 1, 1, 1) end
    GameTooltip:AddLine(" ")
    if c.k == "fire" or c.k == "camp" then
        GameTooltip:AddLine(("%d for %s hours: resting at the camp lasts %d min"):format(e.plain or e.need, ns.db.prep.hours, c.m), 0.8, 0.8, 0.8)
        if c.k == "camp" then
            GameTooltip:AddLine("Only what your professions let you place, best for your role first. You can place one camp item an hour. Sit at the fire for a minute to get the buff.", 0.8, 0.8, 0.8, true)
            if c.no then GameTooltip:AddLine("Does not stack with " .. c.no .. ".", 1, 0.6, 0.2, true) end
        end
    elseif c.k == "dummy" then
        GameTooltip:AddLine(("%d for %s hours: one every 2 minutes"):format(e.plain or e.need, ns.db.prep.hours), 0.8, 0.8, 0.8)
        GameTooltip:AddLine(("Loot of one: %s on average (%s)"):format(ns.Gold.Format(e.worth), e.own and "your own " .. e.own .. " dummies" or "estimate"), 0.8, 0.8, 0.8, true)
        if e.wiring then
            GameTooltip:AddLine(("Fused Wiring is in %.1f%% of them, at %s each. Below %s a dummy no longer brings its cost back."):format(e.rate * 100, ns.Gold.Format(e.wiring), ns.Gold.Format(e.even)), 0.8, 0.8, 0.8, true)
        end
        if e.hour then GameTooltip:AddLine("After its cost: " .. (e.hour < 0 and "-" or "+") .. ns.Gold.Format(math.abs(e.hour)) .. " an hour on the side", 0.4, 0.88, 0.44) end
        if e.buy and e.make then
            GameTooltip:AddLine(("Finished %s, materials %s each. Finished ones are bought up to 25%% above the materials."):format(ns.Gold.Format(e.buy), ns.Gold.Format(e.make)), 0.8, 0.8, 0.8, true)
        end
        GameTooltip:AddLine("This loot is not part of the gold per hour of a spot.", 0.7, 0.7, 0.7, true)
    elseif c.k == "potion" then
        GameTooltip:AddLine("A backup for emergencies. How many stacks you carry is set at the top, the play time does not matter.", 0.8, 0.8, 0.8, true)
    else
        GameTooltip:AddLine(("%d for %s hours (lasts %d min%s)"):format(e.plain or e.need, ns.db.prep.hours, P.Minutes(c),
            c.u and (", %d uses"):format(c.u) or ""), 0.8, 0.8, 0.8)
    end
    if c.k == "food" and P.Gourmand() > 0 then
        GameTooltip:AddLine(("Legacy talent Gourmand %d/3: %d instead of %d min"):format(P.Gourmand(), P.Minutes(c), c.m), 0.4, 0.88, 0.44)
    end
    if c.k == "elixir" and (P.HasCrit(e)) then GameTooltip:AddLine("The crit of two elixirs does not add up. The list has it only once, on the elixir that makes the whole cheaper.", 0.8, 0.8, 0.8, true) end
    if c.k == "food" then GameTooltip:AddLine("Being well fed also gives 5% more XP from kills.", 0.8, 0.8, 0.8, true) end
    if e.bought then
        GameTooltip:AddLine("Goes on the Shopping List as a finished item.", 0.6, 0.6, 0.6)
    elseif c.mats then
        for i = 1, #c.mats, 2 do GameTooltip:AddLine(("%dx %s"):format(c.mats[i + 1], ns.CAMP_MATS[c.mats[i]] or c.mats[i]), 0.6, 0.6, 0.6) end
    end
    if row and row.soon and ns.db.prep.stacks then GameTooltip:AddLine("Not raised to full stacks, because something better comes soon.", 1, 0.6, 0.2, true) end
    if e.plain and e.need > e.plain then GameTooltip:AddLine(("Raised to full stacks: %d"):format(e.need), 0.8, 0.8, 0.8) end
    if e.each then GameTooltip:AddLine("Price: " .. ns.Gold.Format(e.each) .. " each", 0.8, 0.8, 0.8) end
    if row and row.next then
        local n = row.next
        local gain = n.e.text or P.Effect(n.e.st)
        GameTooltip:AddLine(("Level %d: %s%s"):format(n.level, n.e.c.n, gain ~= "" and "  " .. gain or ""), 1, 0.82, 0.29, true)
    end
    if row and row.covered then GameTooltip:AddLine(row.covered .. " already gives this. Two of them don't stack.", 1, 0.6, 0.2, true) end
    if row then GameTooltip:AddLine(row.chip and not row.on and "Click: put this buff on the list" or "Click: other items for this buff", 0.6, 0.8, 1) end
    GameTooltip:Show()
end

-- "Auto: 3/3", or "Auto: ?" when the talent can't be read
local function Auto()
    local _, read = P.Gourmand()
    return "Auto: " .. (read and read .. "/3" or "?")
end

local CARD_W, CARD_H, GAP, COLS, HEAD, CHIP_H = 244, 112, 10, 5, 22, 26
local RED, YELLOW, GREEN = { 1, 0.42, 0.35 }, { 1, 0.82, 0.29 }, { 0.37, 0.85, 0.48 }

local function Bar(parent, h)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetHeight(h)
    return t
end

local function MakeCard(parent, onCheck, onClick, onTip)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(CARD_W, CARD_H)
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    W.Skin(card, 0.35, 0.08, 0, 0, 0)
    card.tint = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    card.tint:SetAllPoints()
    card.top = Bar(card, 3)
    card.top:SetPoint("TOPLEFT")
    card.top:SetPoint("TOPRIGHT")
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(32, 32)
    card.icon:SetPoint("TOPLEFT", 10, -12)
    card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.kind = W.Text(card, 11, 1)
    card.kind:SetPoint("TOPLEFT", 50, -12)
    card.kind:SetWidth(CARD_W - 82)
    card.name = W.Text(card, 12, 1)
    card.name:SetPoint("TOPLEFT", 50, -28)
    card.name:SetWidth(CARD_W - 60)
    card.sub = W.Text(card, 10, 0.65)
    card.sub:SetPoint("TOPLEFT", 10, -50)
    card.sub:SetWidth(CARD_W - 20)
    card.track = Bar(card, 4)
    card.track:SetPoint("TOPLEFT", 10, -67)
    card.track:SetPoint("TOPRIGHT", -10, -67)
    card.track:SetColorTexture(1, 1, 1, 0.1)
    card.fill = card:CreateTexture(nil, "ARTWORK", nil, 1)
    card.fill:SetHeight(4)
    card.fill:SetPoint("TOPLEFT", 10, -67)
    card.note = W.Text(card, 11, 1)
    card.note:SetPoint("TOPLEFT", 10, -76)
    card.cost = W.Text(card, 11, 0.95)
    card.cost:SetPoint("TOPRIGHT", -10, -76)
    card.cost:SetJustifyH("RIGHT")
    card.more = W.Text(card, 10, 0.9)
    card.more:SetPoint("TOPLEFT", 10, -94)
    card.more:SetWidth(CARD_W - 20)
    for _, k in ipairs({ "kind", "name", "sub", "more" }) do if card[k].SetWordWrap then card[k]:SetWordWrap(false) end end
    local box = CreateFrame("Button", nil, card)
    box:SetSize(16, 16)
    box:SetPoint("TOPRIGHT", -9, -11)
    W.Skin(box, 0.6, 0.3, 0.03, 0.025, 0.02)
    box.mark = box:CreateTexture(nil, "ARTWORK")
    box.mark:SetPoint("TOPLEFT", 3, -3)
    box.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    box:SetScript("OnClick", function() onCheck(card.data) end)
    W.Tip(box, "On the list", "Uncheck it and the buff moves down to Off. It no longer counts for the total and the Shopping List.")
    function card:Paint(hover)
        local c = self.color
        self.tint:SetColorTexture(c[1], c[2], c[3], hover and 0.2 or 0.08)
    end
    card:SetScript("OnEnter", function(self) self:Paint(true); onTip(self, self.data) end)
    card:SetScript("OnLeave", function(self) self:Paint(); GameTooltip_Hide() end)
    card:SetScript("OnClick", function(self) onClick(self.data) end)
    card.box = box
    return card
end

-- A buff that is off: a small button at the bottom
local function MakeChip(parent, onCheck, onClick, onTip)
    local chip = CreateFrame("Button", nil, parent)
    chip:SetHeight(CHIP_H)
    W.Skin(chip, 0.35, 0.08, 0, 0, 0)
    chip.bar = chip:CreateTexture(nil, "ARTWORK")
    chip.bar:SetPoint("TOPLEFT")
    chip.bar:SetPoint("BOTTOMLEFT")
    chip.bar:SetWidth(3)
    chip.text = W.Text(chip, 11, 0.75)
    chip.text:SetPoint("LEFT", 12, 0)
    chip:SetScript("OnEnter", function(self) W.SetBorder(self, 1, 1, 1, 0.4); onTip(self, self.data) end)
    chip:SetScript("OnLeave", function(self) W.SetBorder(self, 1, 1, 1, 0.08); GameTooltip_Hide() end)
    -- a covered buff is on already: choose another item instead
    chip:SetScript("OnClick", function(self) if self.data.on then onClick(self.data) else onCheck(self.data) end end)
    return chip
end

-- The page: groups of cards side by side, below them what is off
local function Cards(page, onCheck, onClick, onTip)
    local holder = CreateFrame("Frame", nil, page)
    holder:SetPoint("TOPLEFT", 14, -58)
    holder:SetPoint("BOTTOMRIGHT", -10, 48)
    local content = W.ScrollPage(holder)
    local cards, chips, heads = {}, {}, {}
    local function Head(i, x, y, text, sum)
        local h = heads[i]
        if not h then
            h = W.Text(content, 12, 0.85)
            h.sum = W.Text(content, 11, 0.6)
            h.sum:SetPoint("LEFT", h, "RIGHT", 10, 0)
            heads[i] = h
        end
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", x, -y - 2)
        h:SetText(text)
        h.sum:SetText(sum or "")
        h:Show(); h.sum:Show()
    end
    return function(list, paint)
        local groups, off = { {}, {}, {}, {} }, {}
        for _, d in ipairs(list) do
            d.chip = not d.on or d.covered ~= nil and d.covered ~= false
            local g = d.chip and off or groups[GroupOf(d.line)]
            g[#g + 1] = d
        end
        local nc, nh, col, y = 0, 0, 0, 0
        for gi, g in ipairs(groups) do
            if #g > 0 then
                -- a group that does not fit beside the one before starts a new line
                if col > 0 and col + #g > COLS then col, y = 0, y + HEAD + CARD_H + GAP end
                nh = nh + 1
                local sum = 0
                for _, d in ipairs(g) do if d.active and d.e.cost then sum = sum + d.e.each * d.e.need end end
                Head(nh, col * (CARD_W + GAP), y, GROUPS[gi][1], sum > 0 and ns.Gold.Format(sum) or "")
                for i, d in ipairs(g) do
                    if col == COLS then col, y = 0, y + HEAD + CARD_H + GAP end
                    nc = nc + 1
                    local c = cards[nc] or MakeCard(content, onCheck, onClick, onTip)
                    cards[nc] = c
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", col * (CARD_W + GAP), -y - HEAD)
                    c.data, c.color = d, COLOR[d.line] or COLOR.weapon
                    c.top:SetColorTexture(c.color[1], c.color[2], c.color[3], 1)
                    c.kind:SetTextColor(c.color[1], c.color[2], c.color[3], 1)
                    c:Paint()
                    paint(c, d)
                    c:Show()
                    col = col + 1
                end
            end
        end
        if nc > 0 then y = y + HEAD + CARD_H + GAP end
        if #off > 0 then
            nh = nh + 1
            Head(nh, 0, y, "Off", "click to add")
            y = y + HEAD
            local x, most = 0, COLS * (CARD_W + GAP) - GAP
            for i, d in ipairs(off) do
                local c = chips[i] or MakeChip(content, onCheck, onClick, onTip)
                chips[i] = c
                c.data = d
                local k = COLOR[d.line] or COLOR.weapon
                c.bar:SetColorTexture(k[1], k[2], k[3], d.on and 0.4 or 0.8)
                c.text:SetText(d.name .. (d.on and d.covered and "  |cffff9040in " .. d.covered .. "|r" or ""))
                local w = math.ceil(c.text:GetStringWidth() or 80) + 24
                if x > 0 and x + w > most then x, y = 0, y + CHIP_H + 6 end
                c:SetWidth(w)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", x, -y)
                c:Show()
                x = x + w + 8
            end
            y = y + CHIP_H
        end
        for i = nc + 1, #cards do cards[i]:Hide() end
        for i = #off + 1, #chips do chips[i]:Hide() end
        for i = nh + 1, #heads do heads[i]:Hide(); heads[i].sum:Hide() end
        content:SetHeight(math.max(1, y))
        holder.ScrollPaint()
    end
end

function U.BuildConsumables(page)
    local list = {}
    local state = {}
    local function Refresh() page:Refresh() end
    LevelStep(page, 14, state, Refresh)
    local drops = {
        RoleDrop(page, 166, Refresh),
        Drop(page, 320, 100, "Play time", "How long the buffs should last. 2 hours is as long as your world buffs.",
            function() local t = {} for i, h in ipairs(P.HOURS) do t[i] = h .. (h == 1 and " hour" or " hours") end return t end,
            function() local h = ns.db.prep.hours return h .. (h == 1 and " hour" or " hours") end,
            function(v) ns.db.prep.hours = tonumber(v:match("%d+")); Refresh() end),
        Drop(page, 436, 70, "Deaths", "Food, elixirs and scrolls are gone when you die. This adds one more of each per death.",
            function() local t = {} for i, d in ipairs(P.DEATHS) do t[i] = tostring(d) end return t end,
            function() return tostring(ns.db.prep.deaths) end,
            function(v) ns.db.prep.deaths = tonumber(v); Refresh() end),
        Drop(page, 522, 110, "Limit per buff", "The best item that costs no more than this for the whole play time is picked. Full stacks may cost more.",
            function() local t = {} for i, l in ipairs(P.LIMITS) do t[i] = l[1] end return t end,
            function() return ns.db.prep.buffLimit end,
            function(v) ns.db.prep.buffLimit = v; Refresh() end),
        Drop(page, 648, 120, "Gourmand", "The Legacy talent makes food buffs last longer. Automatic reads it from this character. "
            .. "Choose a rank to shop for another character.",
            function() return { Auto(), "Rank 0", "Rank 1", "Rank 2", "Rank 3" } end,
            function() local r = P.Char().gourmand return r and "Rank " .. r or Auto() end,
            function(v) P.Char().gourmand = tonumber(v:match("^Rank (%d)")); Refresh() end),
        Drop(page, 1000, 100, "Healing potions", "How many stacks you carry as a backup.",
            function() local t = {} for i, n in ipairs(P.POTIONS) do t[i] = n .. (n == 1 and " stack" or " stacks") end return t end,
            function() local n = ns.db.prep.potions or 1 return n .. (n == 1 and " stack" or " stacks") end,
            function(v) ns.db.prep.potions = tonumber(v:match("%d+")); Refresh() end),
    }
    local reset = W.Button(page, "Reset choices", 110, 22, function()
        local c = P.Char()
        wipe(c.on); wipe(c.pick)
        Refresh()
    end, "Forgets your checkmarks and the items you picked. The addon chooses again.")
    reset:SetPoint("TOPRIGHT", -16, -24)
    local scrolls = W.Button(page, "", 80, 22, function()
        ns.db.prep.scrolls = ns.db.prep.scrolls == false
        Refresh()
    end, "Off: scrolls are left out everywhere here, and the next best elixir is picked instead. A buff that only scrolls give disappears from the list.")
    scrolls:SetPoint("TOPLEFT", 784, -24)
    function scrolls:Paint()
        local on = ns.db.prep.scrolls ~= false      -- profiles from before 1.21.0 don't have it
        local r, g, b = W.Accent()
        self.text:SetText(on and "Scrolls: on" or "Scrolls: off")
        if on then W.SetBorder(self, r, g, b, 0.9) else W.SetBorder(self, 1, 1, 1, 0.15) end
        self.text:SetTextColor(on and r or 1, on and g or 1, on and b or 1, on and 1 or 0.6)
    end
    scrolls:SetScript("OnLeave", function(self) GameTooltip_Hide(); self:Paint() end)

    local stacks = W.Button(page, "", 112, 22, function()
        ns.db.prep.stacks = not ns.db.prep.stacks
        Refresh()
    end, "On: every amount is raised to full stacks, as big as the item allows. So 4 food for 2 hours become 20.")
    stacks:SetPoint("LEFT", scrolls, "RIGHT", 8, 0)
    function stacks:Paint()
        local on = ns.db.prep.stacks
        local r, g, b = W.Accent()
        self.text:SetText(on and "Full stacks: on" or "Full stacks: off")
        if on then W.SetBorder(self, r, g, b, 0.9) else W.SetBorder(self, 1, 1, 1, 0.15) end
        self.text:SetTextColor(on and r or 1, on and g or 1, on and b or 1, on and 1 or 0.6)
    end
    stacks:SetScript("OnLeave", function(self) GameTooltip_Hide(); self:Paint() end)

    local Draw = Cards(page,
        function(d) P.Char().on[d.key] = not d.on; Refresh() end,
        function(d)
            local pick = P.Char().pick
            local items = { { text = "Best one automatically", on = not d.picked, click = function() pick[d.key] = nil; Refresh() end } }
            for _, e in ipairs(d.options) do
                local effect = e.text or e.hour and Hourly(e) or P.Effect(e.st)
                items[#items + 1] = { text = ("%s |cff999999%s%s|r"):format(e.c.n, KIND[e.c.k] ~= "Camping" and e.c.k ~= "dummy" and "[" .. e.c.l .. "]" or "", effect ~= "" and "  " .. effect or ""),
                    right = ("%dx  %s"):format(e.need, Cost(e.cost)), on = d.picked and d.e == e,
                    tip = function(r) BuffTip(r, e) end,
                    click = function() pick[d.key] = e.c.id; P.Char().on[d.key] = true; Refresh() end }
            end
            OpenMenu(d.name, items)
        end,
        function(row, d) BuffTip(row, d.e, d) end)
    local total, hint = Footer(page, function() P.ShopConsumables(list) end,
        "Puts what is missing in your bags on Naowh's Shopping List. Nothing is added twice.")
    hint:SetText("Click a card for other items. Two items with the same stat don't stack, so there is one per buff.")
    Live(page)

    function page:Refresh()
        state.Paint()
        for _, d in ipairs(drops) do d:Update() end
        scrolls:Paint()
        stacks:Paint()
        list = P.Consumables(state.Level())
        local hex, sum, open, unknown = Hex(), 0, 0, false
        for _, d in ipairs(list) do
            if d.active then
                if d.e.cost then sum = sum + d.e.each * d.e.need; open = open + d.e.each * d.missing else unknown = true end
            end
        end
        local r, g, b = W.Accent()
        Draw(list, function(card, d)
            local e = d.e
            card.box.mark:SetColorTexture(r, g, b, 1)
            card.icon:SetTexture(ItemIcon(e.c.id))
            card.kind:SetText(d.name .. (d.picked and "  " .. hex .. "your choice|r" or ""))
            card.name:SetText(e.c.n)
            local effect = e.text or e.hour and Hourly(e) or P.Effect(e.st)
            card.sub:SetText(KIND[e.c.k] .. (KIND[e.c.k] ~= "Camping" and e.c.k ~= "dummy" and ", level " .. e.c.l or "") .. (effect ~= "" and "  |cffffffff" .. effect .. "|r" or "")
                .. (e.c.k == "food" and P.Gourmand() > 0 and ("  %s%d min|r"):format(hex, P.Minutes(e.c)) or ""))
            -- red: nothing there, yellow: some, green: enough
            local c = d.have >= e.need and GREEN or d.have > 0 and YELLOW or RED
            local part = e.need > 0 and math.min(1, d.have / e.need) or 1
            card.fill:SetShown(part > 0 and not d.tooDear)
            card.fill:SetWidth(math.max(1, (CARD_W - 20) * part))
            card.fill:SetColorTexture(c[1], c[2], c[3], 1)
            card.note:SetTextColor(c[1], c[2], c[3], 1)
            card.note:SetText(d.tooDear and "|cffff9040over your limit|r" or ("%d / %d"):format(d.have, e.need))
            card.cost:SetText((e.hour and "|cff999999all cost|r " or "") .. Cost(e.cost))
            if e.hour then card.sub:SetText(("Profit %s each, %s an hour"):format(Signed(e.worth - e.each), Signed(e.hour))) end
            local n = d.next
            if n then
                local left = n.level - state.Level()
                card.more:SetText(("%sin %d level%s|r  %s"):format(left <= 2 and "|cffff9040" or left <= 5 and "|cffffd24a" or "|cffaaaaaa", left, left == 1 and "" or "s",
                    n.same and "gets stronger" or n.e.c.n))
            else
                card.more:SetText(e.wiring and ("|cffaaaaaaFused Wiring|r %s|cffaaaaaa, pays off above|r %s"):format(ns.Gold.Format(e.wiring), ns.Gold.Format(e.even))
                    or (d.line == "fire" or d.line == "dummy" or state.Level() >= ns.MaxLevel()) and "" or "|cff888888" .. (d.nextDear and "Better ones are over your limit" or "Best up to level " .. ns.MaxLevel()) .. "|r")
            end
        end)
        total:SetText(("%s: %s   |cff999999still to buy:|r %s"):format(ns.db.prep.stacks and "Full stacks" or ns.db.prep.hours .. " hours", Cost(sum, unknown),
            open > 0 and ns.Gold.Format(open) or unknown and "?" or hex .. "nothing|r"))
    end
end

-------------------------------------------------------------------------------
-- Enchants
-------------------------------------------------------------------------------
local function EnchantTip(owner, o, row)
    local e = o.e
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if e.id and GameTooltip.SetItemByID then GameTooltip:SetItemByID(e.id)
    else
        GameTooltip:AddLine(e.n, 1, 0.82, 0)
        local get = C_Spell and C_Spell.GetSpellDescription or GetSpellDescription
        local text = e.s and get and get(e.s)
        GameTooltip:AddLine(text and text ~= "" and text or o.text, 1, 1, 1, true)
    end
    if (e.il or 0) > 0 then GameTooltip:AddLine(("Only on gear with item level %d or more"):format(e.il), 1, 0.6, 0.2) end
    if e.s then
        GameTooltip:AddLine(" ")
        for i = 1, #e.m, 2 do
            local id, n = e.m[i], e.m[i + 1]
            local each = P.BuyPrice(id)
            GameTooltip:AddDoubleLine(("%dx %s"):format(n, ns.MAT_NAMES[id] or id), Cost(each and each * n), 0.85, 0.85, 0.85, 1, 1, 1)
        end
    end
    if row and row.has then GameTooltip:AddLine("Your item already has an enchant. A new one replaces it.", 1, 0.6, 0.2, true) end
    if row then GameTooltip:AddLine("Click: other enchants for this slot", 0.6, 0.8, 1) end
    GameTooltip:Show()
end

function U.BuildEnchants(page)
    local list = {}
    local state = {}
    local function Refresh() page:Refresh() end
    LevelStep(page, 14, state, Refresh)
    local drops = {
        RoleDrop(page, 166, Refresh),
        Drop(page, 308, 180, "Gear", "My gear looks at what you wear. The others show every slot, to prepare gear for an alt.",
            function() return P.SETUPS end,
            function() return ns.db.prep.setup end,
            function(v) ns.db.prep.setup = v; Refresh() end),
        Drop(page, 500, 110, "Limit per enchant", "The best enchant whose materials cost no more than this is picked.",
            function() local t = {} for i, l in ipairs(P.LIMITS) do t[i] = l[1] end return t end,
            function() return ns.db.prep.enchLimit end,
            function(v) ns.db.prep.enchLimit = v; Refresh() end),
    }
    local reset = W.Button(page, "Reset choices", 100, 22, function()
        local c = P.Char()
        wipe(c.ench); wipe(c.enchPick)
        Refresh()
    end, "Forgets your checkmarks and the enchants you picked. The addon chooses again.")
    reset:SetPoint("TOPRIGHT", -16, -24)

    local Draw = Body(page, { "Slot", "Enchant", "Materials", "", "Price" },
        function(d) P.Char().ench[d.key] = not d.on; Refresh() end,
        function(d)
            local pick = P.Char().enchPick
            local items = { { text = "Best one automatically", on = not d.picked, click = function() pick[d.key] = nil; Refresh() end } }
            for _, o in ipairs(d.options) do
                items[#items + 1] = { text = ("%s  |cff999999%s|r"):format(o.e.n, o.text), right = Cost(o.cost, o.unknown),
                    on = d.picked and d.o == o, tip = function(r) EnchantTip(r, o) end,
                    click = function() pick[d.key] = o.e.s or o.e.id; P.Char().ench[d.key] = true; Refresh() end }
            end
            OpenMenu(d.name, items)
        end,
        function(row, d) EnchantTip(row, d.o, d) end)
    local total, hint = Footer(page, function() P.ShopEnchants(list) end,
        "Puts the materials of the checked enchants on Naowh's Shopping List, minus what is in your bags. Nothing is added twice.")
    hint:SetText("Click a row for other enchants. For an alt: gear without \"Binds when equipped\" can still be mailed after enchanting.")
    local empty = W.Text(page, 12, 0.6)
    empty:SetPoint("TOPLEFT", 20, -76)
    empty:SetText("Nothing you wear can be enchanted. Choose an alt setup under Gear.")
    Live(page)

    function page:Refresh()
        state.Paint()
        for _, d in ipairs(drops) do d:Update() end
        list = P.Enchants(state.Level())
        empty:SetShown(#list == 0)
        local hex, sum, unknown = Hex(), 0, false
        Draw(list, function(row, d)
            local o = d.o
            row:Check(d.active)
            local icon = o.e.id and ItemIcon(o.e.id)
                or d.link and C_Item.GetItemIconByID and C_Item.GetItemIconByID(tonumber(d.link:match("item:(%d+)")) or 0)
            row.icon:SetTexture(icon or "Interface\\Icons\\Spell_Holy_GreaterHeal")
            row.kind:SetText(d.name)
            row.name:SetText(o.e.n .. (d.picked and "  " .. hex .. "your choice|r" or ""))
            row.sub:SetText("|cffffffff" .. o.text .. "|r" .. ((o.e.l or 0) > 1 and "  level " .. o.e.l or ""))
            row.cost:SetText(Cost(o.cost, o.unknown))
            row.note:SetText(d.tooDear and "|cffff9040nothing within your limit|r" or d.has and hex .. "already enchanted|r"
                or not d.link and ns.db.prep.setup == P.SETUPS[1] and "nothing equipped" or "")
            local mats = {}
            for i = 1, #(o.e.m or {}), 2 do mats[#mats + 1] = ("%dx %s"):format(o.e.m[i + 1], ns.MAT_NAMES[o.e.m[i]] or ItemName(o.e.m[i]) or o.e.n) end
            row.more:SetText(mats[1] and table.concat(mats, ", ", 1, math.min(2, #mats)) .. (mats[3] and "," or "") or "")
            row.more2:SetText(mats[3] and table.concat(mats, ", ", 3) or "")
            row.more2:SetTextColor(1, 1, 1, 0.9)
            row.more:ClearAllPoints()
            if mats[3] then row.more:SetPoint("TOPLEFT", X_MORE, -5) else row.more:SetPoint("LEFT", X_MORE, 0) end
            if d.active then
                sum = sum + o.cost
                unknown = unknown or o.unknown
            end
        end)
        total:SetText("Materials: " .. Cost(sum, unknown))
    end
end
