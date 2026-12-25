local _, ns = ...
local AceGUI, K = LibStub("AceGUI-3.0"), ns.UIKit
local T = {}
ns.RotationEditorTheme = T

local function rgb(hex)
    return { math.floor(hex / 65536) / 255, math.floor(hex / 256) % 256 / 255, hex % 256 / 255 }
end
local c = {
    bronze = rgb(0xEDC782),
    teal = rgb(0x8FCCBD),
    selected = rgb(0x263B38),
    focus = rgb(0x5EE8D6),
    success = rgb(0x99D17A),
    alert = rgb(0xFF8F6B),
    base = rgb(0x1A1714),
    work = rgb(0x141310),
    card = rgb(0x1D1A17),
    control = rgb(0x25221D),
    hover = rgb(0x2E2B26),
    edge = rgb(0x4F473B),
    soft = rgb(0x332E26),
    divider = rgb(0x3B352E),
    text = rgb(0xF5EDDE),
    muted = rgb(0xBAB0A1),
}
T.colors = c

local sizes = { hero = 20, title = 15, body = 13, label = 12, small = 11, number = 12 }
local ink = { hero = c.bronze, title = c.text, body = c.text, label = c.text, small = c.muted, number = c.bronze }
local russian = { hero = "SemiBold", title = "SemiBold", small = "Regular" }
local media = "Interface\\AddOns\\Rekili\\Media\\"
local locale = _G.GetLocale()
local useClientFont = locale == "zhCN" or locale == "zhTW" or locale == "koKR"
local missingFont = {}
function T.Type(fs, role)
    local file = _G.GameFontHighlight:GetFont()
    if not useClientFont then
        local face = locale == "ruRU" and ("FiraSans-" .. (russian[role] or "Medium")) or "NotoSans-Regular"
        if not missingFont[face] then
            local ok, loaded = pcall(fs.SetFont, fs, media .. face .. ".ttf", sizes[role], "")
            missingFont[face] = not (ok and loaded)
        end
        if missingFont[face] then
            fs:SetFont(file, sizes[role], "")
        end
    else
        fs:SetFont(file, sizes[role], "")
    end
    fs:SetTextColor(unpack(ink[role]))
    return fs
end

-- Two regions on the owner keep flat edges behind the owner's text and children.
local function paint(frame, fill, border)
    local surface = frame.RekiliEditorSurface
    if not fill then
        if surface then
            surface.fill:Hide()
            surface.border:Hide()
        end
        return
    end
    if not surface then
        surface = {
            border = frame:CreateTexture(nil, "BACKGROUND", nil, -2),
            fill = frame:CreateTexture(nil, "BACKGROUND", nil, -1),
        }
        frame.RekiliEditorSurface = surface
        surface.border:SetAllPoints()
        surface.fill:SetPoint("TOPLEFT", 1, -1)
        surface.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    surface.border:SetColorTexture(unpack(border))
    surface.fill:SetColorTexture(unpack(fill))
    surface.fill:Show()
    surface.border:Show()
end

function T.Panel(frame, role)
    paint(frame, c[role], role == "selected" and c.teal or role == "base" and c.edge or c.soft)
end

local function updateButton(w)
    local fill = w.role == "primary" and c.selected or (w.role ~= "quiet" and c.control)
    local border = w.role == "primary" and c.teal or c.edge
    local text = w.role == "primary" and c.teal or w.role == "danger" and c.alert or c.text
    if w.disabled then
        text, border = c.muted, c.soft
    elseif w.pressed then
        fill = c.work
    elseif w.over then
        fill = c.hover
    end
    paint(w.frame, fill, border)
    w.label:SetTextColor(unpack(text))
    w.frame:SetAlpha(w.disabled and 0.65 or 1)
end

AceGUI:RegisterWidgetType("RekiliRotationButton", function()
    local w = K.NewWidget("RekiliRotationButton", {}, {
        OnAcquire = function(self)
            self:KitAcquire()
        end,
        OnRelease = function(self)
            self:KitRelease()
            self.raw, self.role, self.over, self.pressed, self.disabled = nil, nil, nil, nil, nil
        end,
        FitWidth = function(self)
            return self.natural
        end,
        MinWidth = function(self)
            return self.natural
        end,
        Measure = function()
            return 26
        end,
    }, "Button")
    local f = w.frame
    w.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    w.label:SetPoint("LEFT", 8, 0)
    w.label:SetPoint("RIGHT", -8, 0)
    w.label:SetJustifyH("CENTER")
    w.label:SetWordWrap(false)
    f:SetScript("OnEnter", function()
        w.over = true
        updateButton(w)
    end)
    f:SetScript("OnLeave", function()
        w.over, w.pressed = nil, nil
        updateButton(w)
    end)
    f:SetScript("OnMouseDown", function()
        w.pressed = true
        updateButton(w)
    end)
    f:SetScript("OnMouseUp", function()
        w.pressed = nil
        updateButton(w)
    end)
    f:SetScript("OnClick", function()
        w:Fire("OnClick")
    end)
    return w
end, 1)

function T.Button(parent, label, role, click, disabled)
    local w = AceGUI:Create("RekiliRotationButton")
    w.role, w.raw, w.disabled = role, label, disabled
    T.Type(w.label, "label")
    w.label:SetText(label)
    w.natural = math.ceil(w.label:GetUnboundedStringWidth()) + 18
    w.frame:SetEnabled(not disabled)
    w:SetCallback("OnClick", function(...)
        if not disabled then
            click(...)
        end
    end)
    updateButton(w)
    parent:AddChild(w)
    return w
end

-- AceGUI shares these controls with the rest of the options dialog. Keep their native
-- input handling and return every modified region to its original state on release.
function T.Field(w)
    if w.RekiliFieldUndo then
        return w
    end
    local undo = {}
    w.RekiliFieldUndo = undo
    local function font(fs, role)
        if not fs then
            return
        end
        local file, size, flags = fs:GetFont()
        local object = fs:GetFontObject()
        local r, g, b, a = fs:GetTextColor()
        undo[#undo + 1] = function()
            if object then
                fs:SetFontObject(object)
            end
            if file then
                fs:SetFont(file, size, flags)
            end
            fs:SetTextColor(r, g, b, a)
        end
        T.Type(fs, role)
    end
    local function conceal(region)
        if region and region:IsShown() then
            region:Hide()
            undo[#undo + 1] = function()
                region:Show()
            end
        end
    end
    local box = w.RekiliEditorBox
    if not box then
        box = ns.Facade.CreateFrame("Frame", nil, w.frame)
        box:SetFrameLevel(w.frame:GetFrameLevel())
        w.RekiliEditorBox = box
    end
    box:ClearAllPoints()
    -- Style labels only. Restoring an EditBox with SetFontObject on row selection can overflow the client stack.
    font(w.label, "small")
    if w.type == "Dropdown" then
        font(w.text, "label")
        local justify, opacity = w.text:GetJustifyH(), w.button:GetAlpha()
        w.text:SetJustifyH("LEFT")
        w.button:SetAlpha(0)
        if not box.arrow then
            box.arrow = {}
            for i = 1, 4 do
                local segment = box:CreateTexture(nil, "ARTWORK")
                segment:SetColorTexture(unpack(c.teal))
                segment:SetSize(10 - 2 * i, 1)
                segment:SetPoint("RIGHT", -8 - i, 3 - i)
                box.arrow[i] = segment
            end
        end
        undo[#undo + 1] = function()
            w.button:SetAlpha(opacity)
            w.text:SetJustifyH(justify)
        end
        for _, suffix in ipairs({ "Left", "Middle", "Right" }) do
            conceal(_G[w.dropdown:GetName() .. suffix])
        end
        box:SetPoint("TOPLEFT", w.button_cover)
        box:SetPoint("BOTTOMRIGHT", w.button_cover)
    elseif w.type == "EditBox" then
        for _, region in ipairs({ w.editbox:GetRegions() }) do
            if region:IsObjectType("Texture") then
                conceal(region)
            end
        end
        box:SetPoint("TOPLEFT", w.editbox, "TOPLEFT", -5, 0)
        box:SetPoint("BOTTOMRIGHT", w.editbox)
    elseif w.type == "MultiLineEditBox" then
        box:SetAllPoints(w.scrollBG)
        local backdrop = w.scrollBG:GetBackdrop()
        local fill, border = { w.scrollBG:GetBackdropColor() }, { w.scrollBG:GetBackdropBorderColor() }
        w.scrollBG:SetBackdrop(nil)
        undo[#undo + 1] = function()
            w.scrollBG:SetBackdrop(backdrop)
            w.scrollBG:SetBackdropColor(unpack(fill))
            w.scrollBG:SetBackdropBorderColor(unpack(border))
        end
    elseif w.type == "CheckBox" then
        font(w.text, "label")
        -- The native check and hover art stay in front of this inset surface.
        box:SetPoint("CENTER", w.checkbg)
        box:SetSize(17, 17)
        box:SetFrameLevel(math.max(0, w.frame:GetFrameLevel() - 1))
        conceal(w.checkbg)
    end
    paint(box, c.control, c.edge)
    box:Show()
    local release = w.OnRelease
    function w:OnRelease()
        box:Hide()
        for i = #undo, 1, -1 do
            undo[i]()
        end
        self.RekiliFieldUndo, self.OnRelease = nil, release
        if release then
            release(self)
        end
    end
    return w
end

-- Fixed-position controls shared by the tracker workshop and supply planner.
local F, theme, gui = ns.Facade, T, AceGUI
local create = F.CreateFrame
local function place(obj, x, y, w, h)
    obj:SetPoint("TOPLEFT", x, -y)
    obj:SetSize(w, h)
    return obj
end

local function text(parent, role, value, x, y, w, h, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    theme.Type(fs, role)
    fs:SetText(value)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return place(fs, x, y, w, h)
end

local function image(parent, texture, x, y, size)
    local t = place(parent:CreateTexture(nil, "ARTWORK"), x, y, size, size)
    t:SetTexture(texture)
    t:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    return t
end

local function line(parent, x, y, w)
    place(parent:CreateTexture(nil, "BACKGROUND"), x, y, w, 1):SetColorTexture(unpack(c.divider))
end

local function highlight(b)
    local t = b:CreateTexture(nil, "HIGHLIGHT")
    t:SetAllPoints()
    t:SetColorTexture(0.56, 0.8, 0.74, 0.13)
end

local function mark(b, on)
    theme.Panel(b, on and "selected" or "control")
    if b.label then
        b.label:SetTextColor(unpack(on and c.teal or c.text))
    end
end

local function button(parent, title, x, y, w, h, click)
    local b = place(create("Button", nil, parent), x, y, w, h)
    if title then
        b.label = text(b, "label", title, 4, 0, w - 8, h, "CENTER")
    end
    highlight(b)
    mark(b, false)
    b:SetScript("OnClick", function(self)
        if not F.InCombatLockdown() then
            click(self)
        end
    end)
    return b
end

local function tip(owner, value)
    owner.tip = value
    owner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)
end

local function dropdown(parent, x, y, w, change)
    local d = theme.Field(gui:Create("Dropdown"))
    d.frame:SetParent(parent)
    d.frame:ClearAllPoints()
    d.frame:SetPoint("TOPLEFT", x, -y)
    d:SetWidth(w)
    d:SetCallback("OnValueChanged", function(_, _, key)
        if not F.InCombatLockdown() then
            change(key)
        end
    end)
    d.frame:Show()
    return d
end

T.controls = {
    place = place,
    text = text,
    image = image,
    line = line,
    highlight = highlight,
    mark = mark,
    button = button,
    tip = tip,
    dropdown = dropdown,
}

-- Share the planner controls with the optional class companion.
Rekili.PlannerTheme = T
