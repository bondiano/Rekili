local _, ns = ...
local AceGUI, K = LibStub("AceGUI-3.0"), ns.UIKit
local T = ns.RotationEditorTheme
local c, paint = T.colors, T.Paint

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
    T.TextColor(w.label, text)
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
            return self:MinWidth()
        end,
        MinWidth = function(self)
            return math.ceil(self.label:GetUnboundedStringWidth()) + 18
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
function T.Unfield(w)
    local undo = w.RekiliFieldUndo
    if not undo then return end
    for i = #undo, 1, -1 do undo[i]() end
    w.RekiliFieldUndo, w.OnRelease = nil, undo.release
end

local function caret(parent, point, x, direction, color)
    if parent.RekiliCaret then return end
    for i = 1, 4 do
        local segment = parent:CreateTexture(nil, "ARTWORK")
        T.Texture(segment, color)
        segment:SetSize(10 - 2 * i, 1)
        segment:SetPoint("CENTER", parent, point, x, (3 - i) * direction)
    end
    parent.RekiliCaret = true
end

-- Keep the stock slider (and therefore its hit box and scrolling behavior).
function T.ScrollBar(bar)
    if not bar.GetThumbTexture then return end
    local thumb = bar:GetThumbTexture()
    if not thumb then return end
    local alpha = thumb:GetAlpha()
    local up, down = bar.ScrollUpButton, bar.ScrollDownButton
    local undo = {}
    if type(up) == "table" and type(down) == "table" then
        T.AceButton(undo, up)
        T.AceButton(undo, down)
        caret(up.RekiliPlate, "CENTER", 0, -1, c.muted)
        caret(down.RekiliPlate, "CENTER", 0, 1, c.muted)
    end
    local strip = bar.RekiliScrollThumb
    if not strip then
        strip = bar:CreateTexture(nil, "OVERLAY")
        strip:SetWidth(4)
        strip:SetPoint("TOP", thumb, "TOP")
        strip:SetPoint("BOTTOM", thumb, "BOTTOM")
        T.Texture(strip, c.muted, 0.65)
        bar.RekiliScrollThumb = strip
    end
    thumb:SetAlpha(0)
    strip:Show()
    return function()
        thumb:SetAlpha(alpha)
        for i = #undo, 1, -1 do undo[i]() end
        strip:Hide()
    end
end

function T.AcePanel(undo, frame, role)
    local original = frame:GetBackdrop()
    local fill, border = { frame:GetBackdropColor() }, { frame:GetBackdropBorderColor() }
    frame:SetBackdrop(nil)
    if role then T.Panel(frame, role) end
    undo[#undo + 1] = function()
        if role then T.Panel(frame, nil) end
        if original then
            frame:SetBackdrop(original)
            frame:SetBackdropColor(unpack(fill))
            frame:SetBackdropBorderColor(unpack(border))
        end
    end
end

function T.AceFont(undo, fs, role, color)
    if not fs then
        return
    end
    local file, size, flags = fs:GetFont()
    local object = fs:GetFontObject()
    local r, g, b, a = fs:GetTextColor()
    undo[#undo + 1] = function()
        T.Unbind(fs)
        if object then
            fs:SetFontObject(object)
        end
        if file and size then
            fs:SetFont(file, size, flags)
        end
        fs:SetTextColor(r, g, b, a)
    end
    T.Type(fs, role)
    if color then T.TextColor(fs, color) end
end

function T.AceButton(undo, b, text, disabled)
    T.AceFont(undo, text, "label", disabled and c.muted)
    for _, tex in ipairs({ b:GetRegions() }) do
        if tex:GetObjectType() == "Texture" and tex ~= b.RekiliHover then
            local alpha = tex:GetAlpha()
            tex:SetAlpha(0)
            undo[#undo + 1] = function() tex:SetAlpha(alpha) end
        end
    end
    if not b.RekiliHover then
        local plate = ns.Facade.CreateFrame("Frame", nil, b)
        plate:SetAllPoints()
        b.RekiliPlate = plate
        b.RekiliHover = b:CreateTexture(nil, "HIGHLIGHT")
        b.RekiliHover:SetAllPoints()
        T.Texture(b.RekiliHover, c.teal, 0.12)
    end
    b.RekiliPlate:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
    T.Panel(b.RekiliPlate, "control")
    b.RekiliPlate:Show()
    b.RekiliHover:Show()
    undo[#undo + 1] = function()
        b.RekiliHover:Hide()
        b.RekiliPlate:Hide()
    end
end

local function accent(undo, tex)
    local r, g, b, a = tex:GetVertexColor()
    T.Vertex(tex, c.teal)
    undo[#undo + 1] = function()
        T.Unbind(tex)
        tex:SetVertexColor(r, g, b, a)
    end
end

-- A pullout owns its items only until the next SetList. Borrow each item's
-- label while it is actually in the menu so Clear can safely recycle it.
local function pullout(w, undo)
    -- Menus float over text, so keep the surface opaque even with translucent controls.
    T.AcePanel(undo, w.frame, "base")
    T.AcePanel(undo, w.slider)
    undo[#undo + 1] = T.ScrollBar(w.slider)
    local open = w.Open
    function w:Open(...)
        for _, item in self:IterateItems() do
            if item.type == "Dropdown-Item-Toggle" or item.type == "Dropdown-Item-Execute" then
                T.Field(item)
            end
        end
        return open(self, ...)
    end
    undo[#undo + 1] = function()
        w.Open = open
        for _, item in w:IterateItems() do T.Unfield(item) end
    end
end

function T.Field(w)
    if w.RekiliFieldUndo then
        return w
    end
    local undo = { release = w.OnRelease }
    w.RekiliFieldUndo = undo
    local function font(fs, role)
        T.AceFont(undo, fs, role, w.disabled and c.muted)
    end
    local function conceal(region)
        if region and region:IsShown() then
            region:Hide()
            undo[#undo + 1] = function()
                region:Show()
            end
        end
    end
    function w:OnRelease()
        T.Unfield(self)
        if self.OnRelease then self:OnRelease() end
    end
    if w.type == "Button" then
        T.AceButton(undo, w.frame, w.text, w.disabled)
        return w
    elseif w.type == "Dropdown-Pullout" then
        pullout(w, undo)
        return w
    elseif w.type == "Dropdown-Item-Toggle" or w.type == "Dropdown-Item-Execute" then
        font(w.text, "small")
        if w.check then accent(undo, w.check) end
        return w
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
    if w.type == "Slider" then
        font(w.lowtext, "small")
        font(w.hightext, "small")
        local s = w.slider
        local thumb = s:GetThumbTexture()
        T.AcePanel(undo, s)
        T.Slider(s)
        undo[#undo + 1] = function()
            s:SetThumbTexture(thumb)
            s.RekiliThumb:Hide()
            s.RekiliFill:Hide()
            s.RekiliTrack:Hide()
        end
        box:SetAllPoints(w.editbox)
    elseif w.type == "Dropdown" then
        if w.pullout then
            T.Field(w.pullout)
            undo[#undo + 1] = function() T.Unfield(w.pullout) end
        end
        font(w.text, "label")
        local justify, opacity = w.text:GetJustifyH(), w.button:GetAlpha()
        w.text:SetJustifyH("LEFT")
        w.button:SetAlpha(0)
        caret(box, "RIGHT", -13, 1, c.teal)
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
        if w.button then T.AceButton(undo, w.button, w.button:GetFontString(), w.disabled) end
        for _, region in ipairs({ w.editbox:GetRegions() }) do
            if region:IsObjectType("Texture") then
                conceal(region)
            end
        end
        box:SetPoint("TOPLEFT", w.editbox, "TOPLEFT", -5, 0)
        box:SetPoint("BOTTOMRIGHT", w.editbox)
    elseif w.type == "MultiLineEditBox" then
        box:SetAllPoints(w.scrollBG)
        T.AcePanel(undo, w.scrollBG)
        if w.scrollBar then undo[#undo + 1] = T.ScrollBar(w.scrollBar) end
        if w.button then T.AceButton(undo, w.button, w.button:GetFontString(), w.disabled) end
    elseif w.type == "CheckBox" then
        font(w.text, "label")
        font(w.desc, "small")
        accent(undo, w.check)
        -- The native check and hover art stay in front of this inset surface.
        box:SetPoint("CENTER", w.checkbg)
        box:SetSize(17, 17)
        box:SetFrameLevel(math.max(0, w.frame:GetFrameLevel() - 1))
        conceal(w.checkbg)
    end
    paint(box, c.control, c.edge)
    box:Show()
    undo[#undo + 1] = function() box:Hide() end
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
    T.Texture(place(parent:CreateTexture(nil, "BACKGROUND"), x, y, w, 1), c.divider)
end

local function highlight(b)
    local t = b:CreateTexture(nil, "HIGHLIGHT")
    t:SetAllPoints()
    T.Texture(t, c.teal, 0.13)
end

local function mark(b, on)
    if b.RekiliSelection then
        b.RekiliSelection:SetShown(on)
    elseif b.rekiliTab and T.skin and T.skin.SetTabSelection and T.skin.Tab then
        T.skin.SetTabSelection(b, on)
    else
        theme.Panel(b, on and "selected" or "control")
    end
    if b.RekiliIndicator then b.RekiliIndicator:SetShown(on) end
    b.rekiliSelected = on
    if b.label then
        T.TextColor(b.label, on and c.teal or c.text)
    end
end

local function button(parent, title, x, y, w, h, click, kind)
    local b = place(create("Button", nil, parent), x, y, w, h)
    if title then
        b.label = text(b, "label", title, 4, 0, w - 8, h, "CENTER")
    end
    highlight(b)
    if kind == "toggle" then
        local marker = place(b:CreateTexture(nil, "ARTWORK"), 5, 7, 3, h - 14)
        b.RekiliIndicator = T.Texture(marker, c.teal)
    end
    if title then
        b.rekiliTab = kind == "tab"
        T.Widget(b, b.rekiliTab and "Tab" or "Button")
    end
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
    tab = function(parent, title, x, y, w, h, click)
        return button(parent, title, x, y, w, h, click, "tab")
    end,
    pageArrow = function(b, nextPage)
        local arrow = image(b, ns.MenuIcon("WhiteRight"), (b:GetWidth() - 14) / 2, (b:GetHeight() - 14) / 2, 14)
        if not nextPage then arrow:SetTexCoord(1, 0, 0, 1) end
        b.RekiliPageArrow = arrow
        T.Widget(b, nextPage and "Next" or "Previous")
    end,
    tip = tip,
    dropdown = dropdown,
}

-- Share the planner controls with the optional class companion.
Rekili.PlannerTheme = T
