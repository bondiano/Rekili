local addon, ns = ...
local Hekili = _G[addon]
local L = ns.L
local AceGUI = LibStub("AceGUI-3.0")
local T, registry = ns.RotationEditorTheme, Hekili.Engine.Registry
local CreateFrame = ns.Facade.CreateFrame
local width, height, rail = 932, 612, 200
local window

local function label(parent, role, value)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    T.Type(fs, role)
    fs:SetJustifyH("LEFT")
    fs:SetText(value)
    return fs
end

local function openSettings()
    window:Hide()
    Hekili:OpenConfiguration()
end

local function tip(owner, text)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(text, 1, 1, 1, true)
    GameTooltip:Show()
end

local function makeRailItem(parent)
    local b = CreateFrame("Button", nil, parent)
    b.fill = b:CreateTexture(nil, "BACKGROUND")
    b.fill:SetAllPoints()
    b.hover = b:CreateTexture(nil, "HIGHLIGHT")
    b.hover:SetAllPoints()
    b.hover:SetColorTexture(0.56, 0.80, 0.74, 0.08)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("LEFT", 6, 0)
    b.icon:SetSize(17, 17)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.title = label(b, "label", "")
    b.title:SetPoint("RIGHT", -8, 0)
    b.title:SetWordWrap(true)
    b.title:SetMaxLines(2)
    b:SetScript("OnClick", function(self)
        if self.pack then Hekili:OpenRotationEditor(self.pack) end
    end)
    b:SetScript("OnEnter", function(self)
        if self.pack then tip(self, registry.PackLabel(self.pack)) end
    end)
    b:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    return b
end

local function buildRail(f, selected)
    local packs = Hekili.DB.profile.packs
    local names = {}
    for name, pack in pairs(packs) do
        if not pack.hidden and registry.Specs()[pack.spec] then names[#names + 1] = name end
    end
    table.sort(names, function(a, b)
        local sa, sb = packs[a].spec, packs[b].spec
        if sa ~= sb then
            local x, y = registry.Specs()[sa].slot or 0, registry.Specs()[sb].slot or 0
            if x ~= y then return x < y end
            return sa < sb
        end
        if packs[a].builtIn ~= packs[b].builtIn then return packs[a].builtIn == true end
        return a < b
    end)

    local i, y, previous, selectedTop = 0, 0, nil, nil
    local function item(packName, text, spec)
        i = i + 1
        local b = f.items[i] or makeRailItem(f.navContent)
        f.items[i] = b
        b.pack = packName
        local heading = packName == nil
        local h = heading and 30 or 29
        if heading and y > 0 then y = y + 9 end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -y)
        b:SetPoint("TOPRIGHT", 0, -y)
        b.title:ClearAllPoints()
        b.title:SetPoint("LEFT", heading and 29 or 12, 0)
        b.title:SetPoint("RIGHT", -6, 0)
        T.Type(b.title, heading and "small" or "label")
        b.title:SetWidth(rail - 33 - (heading and 29 or 12) - 6)
        b.title:SetText(text)
        if not heading then h = math.max(h, b.title:GetStringHeight() + 8) end
        b:SetHeight(h)
        b.icon:SetShown(heading)
        b:EnableMouse(not heading)
        if heading then b.icon:SetTexture(spec.texture) end
        if packName == selected then
            b.fill:SetColorTexture(unpack(T.colors.selected))
            b.title:SetTextColor(unpack(T.colors.teal))
            selectedTop = y
        else
            b.fill:SetColorTexture(0, 0, 0, 0)
        end
        b:Show()
        y = y + h
    end
    for _, name in ipairs(names) do
        local pack = packs[name]
        local spec = registry.Specs()[pack.spec]
        if pack.spec ~= previous then item(nil, spec.name, spec) end
        previous = pack.spec
        item(name, registry.PackLabel(name))
    end
    for j = i + 1, #f.items do f.items[j]:Hide() end
    f.navContent:SetHeight(math.max(y, 1))
    local visible = f.nav:GetHeight()
    local current = f.nav:GetVerticalScroll()
    local maxScroll = math.max(0, y - visible)
    if selectedTop and selectedTop < current then current = selectedTop end
    if selectedTop and selectedTop + 29 > current + visible then current = selectedTop + 29 - visible end
    f.nav:SetVerticalScroll(math.max(0, math.min(current, maxScroll)))
end

local function fit(f)
    f:SetScale(math.min(1, (UIParent:GetWidth() - 24) / width, (UIParent:GetHeight() - 36) / height))
end

local function createWindow()
    local f = CreateFrame("Frame", "ReliliRotationEditor", UIParent)
    f:Hide()
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    T.Panel(f, "base")
    table.insert(_G.UISpecialFrames, f:GetName())

    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", 2, -2)
    header:SetPoint("TOPRIGHT", -2, -2)
    header:SetHeight(46)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f:StartMoving() end)
    header:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    local trim = header:CreateTexture(nil, "BACKGROUND")
    trim:SetAllPoints()
    trim:SetTexture("Interface\\AddOns\\Hekili\\Media\\WorkshopTrim.tga")
    trim:SetAlpha(0.72)
    local mark = header:CreateTexture(nil, "ARTWORK")
    mark:SetSize(30, 30)
    mark:SetPoint("LEFT", 13, 0)
    mark:SetTexture("Interface\\AddOns\\Hekili\\Textures\\HekiliForever")
    local brand = label(header, "title", ns.Facade.C_AddOns.GetAddOnMetadata(addon, "Title"))
    brand:SetPoint("LEFT", mark, "RIGHT", 9, 0)
    local title = label(header, "body", L["Rotation Editor"])
    title:SetPoint("LEFT", brand, "RIGHT", 16, 0)
    local close = CreateFrame("Button", nil, header, "UIPanelCloseButton")
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", -8, 0)
    close:SetScript("OnClick", function() f:Hide() end)

    local navTitle = label(f, "title", L["Priorities"])
    navTitle:SetPoint("TOPLEFT", 17, -63)
    local nav = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    nav:SetPoint("TOPLEFT", 9, -91)
    nav:SetPoint("BOTTOMLEFT", 9, 54)
    nav:SetWidth(rail - 33)
    local content = CreateFrame("Frame", nil, nav)
    content:SetSize(rail - 33, 1)
    nav:SetScrollChild(content)
    f.nav, f.navContent, f.items = nav, content, {}

    local options = CreateFrame("Button", nil, f)
    options:SetPoint("BOTTOMLEFT", 10, 10)
    options:SetSize(rail - 24, 30)
    local optText = label(options, "label", L["Open Addon Settings"])
    optText:SetPoint("LEFT", 7, 0)
    local highlight = options:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(0.56, 0.80, 0.74, 0.12)
    options:SetScript("OnClick", openSettings)

    local work = CreateFrame("Frame", nil, f)
    work:SetPoint("TOPLEFT", rail, -49)
    work:SetPoint("BOTTOMRIGHT", -2, 2)
    T.Panel(work, "work")
    local scroll = AceGUI:Create("ScrollFrame")
    scroll.frame:SetParent(work)
    scroll.frame:SetPoint("TOPLEFT", 14, -14)
    scroll:SetWidth(width - rail - 30)
    scroll:SetHeight(height - 79)
    scroll:SetLayout("List")
    scroll.frame:Show()
    f.scroll = scroll
    f:SetScript("OnHide", function()
        AceGUI:ClearFocus()
        scroll:ReleaseChildren()
        f.editor = nil
    end)
    f:RegisterEvent("UI_SCALE_CHANGED")
    f:RegisterEvent("DISPLAY_SIZE_CHANGED")
    f:SetScript("OnEvent", fit)
    return f
end

function ns.ShowRotationWindow(name)
    window = window or createWindow()
    fit(window)
    window:Show()
    window:Raise()
    buildRail(window, name)
    local page = window.editor
    if not page then
        page = AceGUI:Create("HekiliRotationEditor")
        T.Panel(page.frame, nil) -- the standalone window already provides the work surface
        page:SetFullWidth(true)
        window.scroll:AddChild(page)
        window.editor = page
    end
    if page.name ~= name then window.scroll:SetScroll(0) end
    page:SetCustomData(name)
    window.scroll:DoLayout()
end

function ns.HideRotationWindow()
    if window then window:Hide() end
end

hooksecurefunc(ns, "StartConfiguration", ns.HideRotationWindow)

hooksecurefunc(Hekili, "ProfileChanged", function()
    if window and window:IsShown() then
        window:Hide()
        Hekili:OpenRotationEditor()
    end
end)
