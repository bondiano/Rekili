-- Two views of one plan. The shopping tab can browse any spec. Raid follows
-- the live character and uses the same item state as the rotation indicator.
local _, ns = ...
local S, T, F = ns.Supplies, ns.Trackers, ns.Facade
local L = ns.L
local theme, gui = ns.RotationEditorTheme, LibStub("AceGUI-3.0")
local ui, ink, create = theme.controls, theme.colors, F.CreateFrame
local place, text, line, button, mark, tip = ui.place, ui.text, ui.line, ui.button, ui.mark, ui.tip
local width, height, pageSize = 804, 606, 8
local fmt, ceil, min, max = string.format, math.ceil, math.min, math.max
local window, refresh, setMode, setCompact
local statusNames = {
    active = L["In effect"],
    ready = L["Ready"],
    empty = L["Not in bags"],
    unknown = L["Unknown"],
    wait = L["Cooldown"],
    level = L["Level %d"],
    unusable = L["Unavailable"],
    skip = L["Skipped"],
}
local function duration(s)
    if not s then
        return ""
    end
    local seconds = ceil(s)
    if seconds >= 3600 then
        return fmt("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
    end
    return fmt("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function editBox(parent, x, y, w, h)
    local box = place(create("EditBox", nil, parent), x, y, w, h)
    box:SetAutoFocus(false)
    box:SetFontObject(_G.GameFontHighlight)
    box:SetTextInsets(5, 5, 0, 0)
    theme.Panel(box, "work")
    return box
end

-- WoW cannot write to the system clipboard. Offer an actual text selection.
local function showCopy(f, value)
    if not value or value == "" or F.InCombatLockdown() then
        return
    end
    f.copyPanel:Show()
    local box = f.copyPanel.box
    box:SetText(value)
    box:SetFocus()
    box:HighlightText()
end

local function buildCopy(f)
    local panel = create("Frame", nil, f)
    f.copyPanel = panel
    panel:SetAllPoints()
    panel:SetFrameLevel(f:GetFrameLevel() + 30)
    panel:EnableMouse(true)
    panel:Hide()
    local shade = panel:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.77)
    local card = place(create("Frame", nil, panel), 147, 104, 510, 386)
    theme.Panel(card, "base")
    text(card, "title", L["Copy with Ctrl+C or Cmd+C"], 20, 12, 465, 28)
    local box = editBox(card, 20, 47, 470, 277)
    box:SetMultiLine(true)
    box:SetTextInsets(12, 12, 10, 10)
    box:SetSpacing(3)
    box:SetScript("OnEscapePressed", function()
        panel:Hide()
    end)
    panel.box = box
    panel:SetScript("OnHide", function()
        box:ClearFocus()
    end)
    panel.close = button(card, L["Close"], 350, 339, 140, 30, function()
        panel:Hide()
    end)
end

local function displayCount(n, at)
    if at then
        return n
    end
    return n > 0 and (n .. "+") or "?"
end

local function quantities(data, alts)
    local stock = fmt(
        L["Bags %d   Bank %s   Mail %s"],
        data.bags,
        displayCount(data.bank, data.bankAt),
        displayCount(data.mail, data.mailAt)
    )
    if alts then
        stock = stock .. fmt("   " .. L["Alts %d"], data.alts)
    end
    return stock
end

local function change(f, b, n)
    if F.InCombatLockdown() then
        return
    end
    S.SetGoal(f.db, f.spec.key, b.data.row, n)
    refresh(f)
end

local function buildRow(f, index)
    local b = place(create("Button", nil, f.content), 12, 119 + (index - 1) * 48, 780, 48)
    ui.highlight(b)
    line(b, 0, 47, 780)
    b.portrait = S.ItemIcon(b, 36)
    b.portrait:SetPoint("LEFT", 5, 0)
    b.title = text(b, "body", "", 52, 4, 288, 21)
    b.detail = text(b, "small", "", 52, 24, 288, 17)
    b:SetScript("OnClick", function()
        showCopy(f, b.data.name)
    end)
    b:SetScript("OnEnter", function()
        local data = b.data
        if not data or F.InCombatLockdown() then
            return
        end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(data.row.id)
        GameTooltip:AddLine(S.Note(data.row, data.policy), unpack(ink.bronze))
        GameTooltip:AddLine(L["Click to copy the name for the auction house."], unpack(ink.teal))
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip:GetOwner() == b then
            GameTooltip:Hide()
        end
    end)

    local shop = create("Frame", nil, b)
    b.shop = shop
    shop:SetAllPoints()
    place(shop:CreateTexture(nil, "BACKGROUND"), 347, 20, 104, 8):SetColorTexture(unpack(ink.soft))
    b.fill = place(shop:CreateTexture(nil, "ARTWORK"), 347, 20, 104, 8)
    b.fraction = text(shop, "body", "", 454, 0, 74, 47, "RIGHT")
    b.minus = button(shop, "−", 548, 10, 28, 27, function()
        change(f, b, b.data.goal - 1)
    end)
    b.plus = button(shop, "+", 626, 10, 28, 27, function()
        change(f, b, b.data.goal + 1)
    end)
    local amount = editBox(shop, 578, 10, 46, 27)
    b.amount = amount
    amount:SetJustifyH("CENTER")
    amount:SetNumeric(true)
    amount:SetMaxLetters(3)
    amount:SetTextColor(unpack(ink.bronze))
    amount:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
    end)
    amount:SetScript("OnEnterPressed", function(self)
        local value = tonumber(self:GetText())
        self:ClearFocus()
        if value then
            change(f, b, value)
        end
    end)
    amount:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    amount:SetScript("OnEditFocusLost", function(self)
        if b.data then
            self:SetText(b.data.goal)
        end
    end)
    tip(amount, L["Enter a target and press Enter. Zero skips this item for this preset."])
    b.result = text(shop, "body", "", 656, 0, 117, 47, "RIGHT")

    local raid = create("Frame", nil, b)
    b.raid = raid
    raid:SetAllPoints()
    b.bags = text(raid, "body", "", 337, 0, 76, 47, "CENTER")
    b.status = text(raid, "body", "", 420, 0, 144, 47, "CENTER")
    b.time = text(raid, "number", "", 566, 0, 74, 47, "CENTER")
    b.skip = button(raid, "", 654, 10, 118, 27, function()
        change(f, b, b.data.goal == 0 and b.data.row.qty[f.db.hours] or 0)
    end)
    tip(b.skip, L["Skip for this duration or restore its default target."])
    return b
end

local function paintShop(b, data, alts)
    local skip, done = data.goal == 0, data.need == 0
    local tone = skip and ink.muted or done and ink.success or ink.bronze
    b.detail:SetText(quantities(data, alts))
    b.fill:SetShown(not skip and data.have > 0)
    b.fill:SetWidth(max(1, 104 * min(1, data.have / max(1, data.goal))))
    b.fill:SetColorTexture(unpack(tone))
    b.fraction:SetText(data.have .. " / " .. data.goal)
    b.amount:SetText(data.goal)
    b.result:SetText(skip and L["Skipped"] or done and L["Stocked"] or fmt(L["Buy %d"], data.need))
    b.result:SetTextColor(unpack(tone))
    return tone
end

local function paintRaid(b, data, item)
    local status = data.status
    local active = status == "active" or status == "ready" and item.action
    local tone = active and ink.success
        or status == "skip" and ink.muted
        or status == "empty" and ink.alert
        or ink.bronze
    b.detail:SetText(S.Note(data.row, data.policy))
    b.bags:SetText(data.bags or "?")
    b.status:SetText(
        status == "level" and fmt(statusNames.level, item.level)
            or status == "ready" and not item.action and L["Apply before pull"]
            or statusNames[status]
    )
    b.status:SetTextColor(unpack(tone))
    b.time:SetText(duration(data.seconds))
    b.skip.label:SetText(status == "skip" and L["Restore"] or L["Skip"])
    return tone
end

local function paintRow(f, b, data)
    b.amount:ClearFocus()
    b.data = data
    b:SetShown(data ~= nil)
    if not data then
        return
    end
    local shop, item = f.mode == "shop", S.items[data.row.id]
    b.shop:SetShown(shop)
    b.raid:SetShown(not shop)
    b.title:SetText(data.name)
    b.portrait.icon:SetTexture(item.icon)
    b.portrait.icon:SetDesaturated(data.goal == 0 or data.status == "empty")
    local color = shop and paintShop(b, data, f.db.includeAlts) or paintRaid(b, data, item)
    b.portrait.ring:SetDesaturated(true)
    b.portrait.ring:SetVertexColor(unpack(color))
end

local function fit(f)
    local scale = min(1, (UIParent:GetWidth() - 24) / width, (UIParent:GetHeight() - 32) / height)
    f:SetScale(scale)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "CENTER", f.db.x or -width / 2, f.db.y or height / 2)
end

local function page(f, n)
    f.page = max(1, min(f.pages, f.page + n))
    refresh(f)
end

local function packTitle(name)
    return (name:gsub(" %(wowsims%.com%)$", ""))
end

local function pickSpec(f, spec, requested)
    f.spec, f.page = spec, 1
    local names, order, choices = {}, {}, {}
    local packs = S.rotations[spec.key]
    local active = requested or Rekili.Engine.Output.status.packName
    f.pack = packs and (packs[active] and active or packs[1])
    local selected = spec.key
    for _, other in ipairs(T.catalog) do
        if other.class == spec.class then
            local key = other.key
            names[key] = T.Title(other)
            order[#order + 1] = key
            local list = S.rotations[key]
            if list and #list > 1 then
                for i, name in ipairs(list) do
                    local choice = i == 1 and key or key .. "/" .. i
                    choices[choice] = { spec = other, pack = name }
                    names[choice] = i == 1 and T.Title(other) or packTitle(name)
                    if i > 1 then
                        order[#order + 1] = choice
                    end
                    if other == spec and f.pack == name then
                        selected = choice
                    end
                end
            end
        end
    end
    f.choices = choices
    f.class:SetValue(spec.class)
    f.tree:SetList(names, order)
    f.tree:SetValue(selected)
    refresh(f)
end

local function current()
    return T.Current() or T.first[Rekili.Engine.Registry.ClassFile()] or T.catalog[1]
end

setMode = function(f, mode, spec)
    if f.mode == "shop" then
        f.last, f.lastPack = f.spec, f.pack
    end
    f.mode, f.filter = mode, false
    pickSpec(f, mode == "raid" and current() or spec or f.last or current(), mode == "shop" and not spec and f.lastPack)
end

setCompact = function(f, compact)
    f.copyPanel:Hide()
    f.compact = compact
    f.content:SetShown(not compact)
    f.badge:SetShown(compact)
    f:SetSize(compact and 265 or width, compact and 40 or height)
    refresh(f)
end

refresh = function(f)
    local db, spec = f.db, f.spec
    local shop = f.mode == "shop"
    local rows, count, kinds, export
    if shop then
        rows, count, kinds, export = S.Shopping(db, spec.key, f.filter, f.pack)
    else
        rows, count = S.Raid(db, spec.key, F.GetTime(), f.filter)
    end
    local summary = shop and fmt(L["Buy %d items across %d types"], count, kinds) or fmt(L["%d to prepare"], count)
    if f.compact then
        f.badge.label:SetText(summary)
        return
    end
    f.summary:SetText(summary)
    f.export = export
    f.copy:SetShown(shop and count > 0)
    f.plan:SetShown(not shop)
    f.pages = max(1, ceil(#rows / pageSize))
    f.page = min(f.page, f.pages)
    f.counter:SetText(f.page .. " / " .. f.pages)
    f.prev:SetShown(f.page > 1)
    f.next:SetShown(f.page < f.pages)
    for i, b in ipairs(f.rows) do
        paintRow(f, b, rows[(f.page - 1) * pageSize + i])
    end
    f.empty:SetShown(#rows == 0)
    f.empty:SetText(shop and L["Nothing to buy."] or L["All set for the raid."])
    for i, b in ipairs(f.hours) do
        mark(b, db.hours == i)
    end
    mark(f.shop, shop)
    mark(f.raid, not shop)
    f.shoppingCols:SetShown(shop)
    f.raidCols:SetShown(not shop)
    f.class.frame:SetShown(shop)
    f.tree.frame:SetShown(shop)
    f.active:SetShown(not shop)
    local live = Rekili.Engine.Output.status.packName
    local title = S.rotations[spec.key] and S.rotations[spec.key][live] and packTitle(live) or T.Title(spec)
    f.active:SetText((LOCALIZED_CLASS_NAMES_MALE[spec.class] or spec.class) .. "  /  " .. title)
    f.alts:SetShown(shop)
    f.legend:SetShown(not shop)
    mark(f.alts, db.includeAlts)
    f.alts.label:SetText(db.includeAlts and L["Alts included"] or L["Include alts"])
    mark(f.filterBtn, f.filter)
    f.filterBtn.label:SetText(shop and L["Missing only"] or L["Needs attention"])
    local on = Rekili.DB.profile.toggles.potions.value
    mark(f.potions, on)
    f.potions.label:SetText(on and L["Potions on"] or L["Potions off"])
    mark(f.auction, db.auction)
    f.auction.label:SetText(db.auction and L["Auto-open at AH on"] or L["Auto-open at AH off"])
    mark(f.lock, db.locked)
    f.lock.label:SetText(db.locked and L["Unlock"] or L["Lock"])
    f.help:SetText(
        shop and L["?  Open your bank or mail to update saved counts."]
            or L["Only items in your bags are available in combat."]
    )
end

local function drag(f, bar)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function()
        if not f.db.locked and not F.InCombatLockdown() then
            f:StartMoving()
            f.moving = true
        end
    end)
    bar:SetScript("OnDragStop", function()
        if not f.moving then
            return
        end
        f:StopMovingOrSizing()
        f.moving = false
        local x, y = UIParent:GetCenter()
        f.db.x, f.db.y = f:GetLeft() - x / f:GetScale(), f:GetTop() - y / f:GetScale()
        fit(f)
    end)
end

local function buildHeader(f)
    local header = place(create("Frame", nil, f.content), 2, 2, width - 4, 43)
    drag(f, header)
    local trim = header:CreateTexture(nil, "BACKGROUND")
    trim:SetAllPoints()
    trim:SetTexture("Interface\\AddOns\\Rekili\\Media\\WorkshopTrim.tga")
    trim:SetAlpha(0.7)
    ui.image(header, ns.MenuIcon("Rekili"), 12, 7, 29)
    text(header, "title", L["Consumables"], 50, 0, 157, 43)
    f.hours = {}
    for hour = 1, 3 do
        f.hours[hour] = button(header, fmt(L["%d h"], hour), 214 + (hour - 1) * 47, 8, 43, 27, function()
            f.db.hours, f.page = hour, 1
            refresh(f)
        end)
    end
    f.raid = button(header, L["Raid"], 399, 8, 92, 27, function()
        setMode(f, "raid")
    end)
    f.shop = button(header, L["Shopping"], 493, 8, 107, 27, function()
        setMode(f, "shop")
    end)
    f.lock = button(header, "", 624, 8, 95, 27, function()
        f.db.locked = not f.db.locked
        refresh(f)
    end)
    f.minimize = button(header, "−", 728, 8, 28, 27, function()
        setCompact(f, true)
    end)
    local close = create("Button", nil, header, "UIPanelCloseButton")
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", -7, 0)
    close:SetScript("OnClick", function()
        f:Hide()
    end)
    f.badge = button(f, "", 2, 2, 261, 36, function()
        setCompact(f, false)
    end)
    drag(f, f.badge)
end

local function buildToolbar(f)
    local p = f.content
    local classes, order = {}, {}
    for _, spec in ipairs(T.catalog) do
        if not classes[spec.class] then
            classes[spec.class] = LOCALIZED_CLASS_NAMES_MALE[spec.class] or spec.class
            order[#order + 1] = spec.class
        end
    end
    f.class = ui.dropdown(p, 14, 55, 153, function(key)
        pickSpec(f, T.first[key])
    end)
    f.class:SetList(classes, order)
    f.tree = ui.dropdown(p, 175, 55, 194, function(key)
        local choice = f.choices[key]
        pickSpec(f, choice and choice.spec or T.byKey[key], choice and choice.pack)
    end)
    f.active = text(p, "title", "", 18, 54, 350, 28)
    f.legend = text(p, "small", L["Current specialization"], 380, 54, 148, 28, "CENTER")
    f.alts = button(p, "", 386, 55, 142, 27, function()
        f.db.includeAlts = not f.db.includeAlts
        refresh(f)
    end)
    tip(f.alts, L["Include the last saved counts for other characters of the same faction on this realm."])
    f.filterBtn = button(p, "", 536, 55, 147, 27, function()
        f.filter, f.page = not f.filter, 1
        refresh(f)
    end)
    f.reset = button(p, L["Reset"], 691, 55, 98, 27, function()
        S.Reset(f.db, f.spec.key)
        refresh(f)
    end)
    tip(f.reset, L["Restore targets for this specialization and duration."])
    local shop = place(create("Frame", nil, p), 12, 92, 780, 26)
    f.shoppingCols = shop
    theme.Panel(shop, "work")
    text(shop, "small", L["Item and location"], 9, 0, 305, 26)
    text(shop, "small", L["Stock / target"], 347, 0, 181, 26, "CENTER")
    text(shop, "small", L["Target"], 548, 0, 106, 26, "CENTER")
    text(shop, "small", L["To buy"], 656, 0, 117, 26, "RIGHT")
    local raid = place(create("Frame", nil, p), 12, 92, 780, 26)
    f.raidCols = raid
    theme.Panel(raid, "work")
    text(raid, "small", L["Item and timing"], 9, 0, 310, 26)
    text(raid, "small", L["Bags"], 337, 0, 76, 26, "CENTER")
    text(raid, "small", L["Status"], 420, 0, 144, 26, "CENTER")
    text(raid, "small", L["Time left"], 566, 0, 74, 26, "CENTER")
    text(raid, "small", L["Tracking"], 654, 0, 118, 26, "CENTER")
end

local function buildFooter(f)
    local p = f.content
    f.summary = text(p, "title", "", 19, 512, 310, 32)
    f.summary:SetTextColor(unpack(ink.bronze))
    f.prev = button(p, nil, 342, 514, 30, 27, function()
        page(f, -1)
    end)
    ui.image(f.prev, ns.MenuIcon("WhiteRight"), 7, 6, 15):SetTexCoord(1, 0, 0, 1)
    f.next = button(p, nil, 432, 514, 30, 27, function()
        page(f, 1)
    end)
    ui.image(f.next, ns.MenuIcon("WhiteRight"), 7, 6, 15)
    f.counter = text(p, "body", "", 372, 512, 60, 32, "CENTER")
    f.copy = button(p, L["Copy list"], 606, 512, 182, 32, function()
        showCopy(f, f.export)
    end)
    mark(f.copy, true)
    f.plan = button(p, L["Encounter plan"], 606, 512, 182, 32, function()
        f:Hide()
        S.OpenStrategy()
    end)
    mark(f.plan, true)
    line(p, 12, 553, width - 24)
    f.potions = button(p, "", 15, 565, 135, 28, function()
        Rekili:FireToggle("potions")
        refresh(f)
    end)
    tip(f.potions, L["Show preparation and combat item hints beside the rotation. Healing uses Defensives."])
    f.auction = button(p, "", 157, 565, 195, 28, function()
        f.db.auction = not f.db.auction
        refresh(f)
    end)
    f.help = text(p, "small", "", 361, 564, 423, 30, "RIGHT")
end

local function build()
    local f = create("Frame", "RekiliSupplyPlanner", UIParent)
    f:Hide()
    f:SetSize(width, height)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:EnableMouseWheel(true)
    theme.Panel(f, "base")
    table.insert(_G.UISpecialFrames, f:GetName())
    f.content = create("Frame", nil, f)
    f.content:SetAllPoints()
    buildHeader(f)
    buildToolbar(f)
    buildFooter(f)
    f.rows = {}
    for i = 1, pageSize do
        f.rows[i] = buildRow(f, i)
    end
    f.empty = text(f.content, "title", "", 20, 287, width - 40, 35, "CENTER")
    buildCopy(f)
    f:SetScript("OnMouseWheel", function(_, delta)
        if not F.InCombatLockdown() and not f.compact and not f.copyPanel:IsShown() then
            page(f, delta > 0 and -1 or 1)
        end
    end)
    f:SetScript("OnHide", function()
        f.copyPanel:Hide()
        gui:ClearFocus()
        f:StopMovingOrSizing()
        f.moving, f.auto = nil, nil
    end)
    f:RegisterEvent("UI_SCALE_CHANGED")
    f:RegisterEvent("DISPLAY_SIZE_CHANGED")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(_, event)
        if not f:IsShown() then
            return
        end
        if event == "PLAYER_REGEN_DISABLED" then
            f:Hide()
        else
            fit(f)
        end
    end)
    f:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = (self.elapsed or 0) + elapsed
        if self.elapsed >= 1 then
            self.elapsed = 0
            if self.mode == "raid" then
                if current() ~= self.spec then
                    pickSpec(self, current())
                else
                    refresh(self)
                end
            end
        end
    end)
    return f
end

function S.Open(mode, spec)
    if F.InCombatLockdown() then
        Rekili:Print(L["Open the supply planner after combat."])
        return
    end
    S.RefreshStock()
    window = window or build()
    local f = window
    f.db = Rekili.DB.profile.supplies
    fit(f)
    setMode(f, mode == "raid" and "raid" or "shop", spec or current())
    setCompact(f, false)
    f:Show()
    f:Raise()
    return f
end

function S.OnStockChanged()
    if window and window:IsShown() and not F.InCombatLockdown() then
        window.copyPanel:Hide()
        refresh(window)
    end
end

hooksecurefunc(Rekili, "ProfileChanged", function()
    if window then
        window:Hide()
    end
end)
ns.RegisterEvent("AUCTION_HOUSE_SHOW", function()
    if Rekili.DB.profile.supplies.auction and not (window and window:IsShown()) then
        local f = S.Open("shop")
        if f then
            f.auto = true
        end
    end
end)
ns.RegisterEvent("AUCTION_HOUSE_CLOSED", function()
    if window and window.auto then
        window:Hide()
    end
end)
