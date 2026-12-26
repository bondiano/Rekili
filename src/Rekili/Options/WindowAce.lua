-- Only dress the widgets AceConfig lent us. Its OnRelease event already belongs
-- to the dialog; run our undo list before the widget's own reset instead.
local addon, ns = ...
local T = ns.RotationEditorTheme
local c, status = T.colors, _G[addon].Engine.Output.status

local function lease(w)
    local undo, release = {}, w.OnRelease
    w.RekiliWindowUndo = undo
    function w:OnRelease()
        for i = #undo, 1, -1 do undo[i]() end
        self.RekiliWindowUndo, self.OnRelease = nil, release
        if release then release(self) end
    end
    return undo
end

local function fade(undo, region)
    if not region then return end
    local alpha = region:GetAlpha()
    region:SetAlpha(0)
    undo[#undo + 1] = function() region:SetAlpha(alpha) end
end

local function window(w, undo)
    local frame = w.frame
    T.AcePanel(undo, frame)
    -- The host permanently tracks skinned frames and fades their textures.
    -- Give it a private, reusable underlay, never the pooled Ace frame.
    if not frame.RekiliShell then T.Window(frame) end
    frame.RekiliShell:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
    frame.RekiliShell:Show()
    undo[#undo + 1] = function() frame.RekiliShell:Hide() end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" and region:GetTexture() == w.titlebg:GetTexture() then
            fade(undo, region)
        end
    end
    local title = w.titletext:GetParent()
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT")
    title:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, -26)
    local point, parent, relative, x, y = w.titletext:GetPoint(1)
    w.titletext:ClearAllPoints()
    w.titletext:SetPoint("LEFT", title, "LEFT", 10, 0)
    w.titletext:SetPoint("RIGHT", title, "RIGHT", -10, 0)
    undo[#undo + 1] = function()
        title:ClearAllPoints()
        title:SetAllPoints(w.titlebg)
        w.titletext:ClearAllPoints()
        w.titletext:SetPoint(point, parent, relative, x, y)
    end
    T.AceFont(undo, w.titletext, "title", c.bronze)
    T.AceFont(undo, w.statustext, "label", c.muted)
    local statusFrame = w.statustext:GetParent()
    T.AcePanel(undo, statusFrame, "work")
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.obj == w and child ~= statusFrame and child:IsObjectType("Button") then
            T.AceButton(undo, child, child:GetFontString())
        end
    end
end

-- Ace resets button fonts as the tree scrolls or a tab's state changes.
-- Retain its own label for measurements, tooltips and keyboard navigation.
local function navigation(undo, b, original, tab)
    if not undo[b] then
        fade(undo, original)
        fade(undo, b:GetHighlightTexture())
        if tab then
            for _, key in ipairs({ "Left", "Middle", "Right", "LeftDisabled", "MiddleDisabled", "RightDisabled" }) do
                fade(undo, b[key])
            end
        else
            -- The original toggle keeps its click handler and hit area.
            fade(undo, b.toggle)
        end
        if not b.RekiliNav then
            local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetWordWrap(false)
            fs:SetJustifyH(tab and "CENTER" or "LEFT")
            local fill = b:CreateTexture(nil, "BACKGROUND")
            local hover = b:CreateTexture(nil, "HIGHLIGHT")
            local inset = tab and 6 or 1
            fill:SetPoint("TOPLEFT", inset, tab and -3 or 0)
            fill:SetPoint("BOTTOMRIGHT", -inset, 0)
            hover:SetAllPoints(fill)
            T.Texture(hover, c.teal, 0.10)
            b.RekiliNav = { text = fs, fill = fill, hover = hover }
            if not tab then
                local toggle = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                toggle:SetPoint("CENTER", b.toggle)
                b.RekiliNav.toggle = T.Type(toggle, "body")
            end
        end
        local n = b.RekiliNav
        n.text:Show()
        n.hover:Show()
        undo[b] = n
        undo[#undo + 1] = function()
            n.text:Hide()
            n.fill:Hide()
            n.hover:Hide()
            if n.toggle then n.toggle:Hide() end
        end
    end
    local n = undo[b]
    local label = (original:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    n.text:SetText(label)
    n.fill:SetShown(b.selected or tab or false)
    T.Texture(n.fill, b.selected and c.selected or c.control)
    return n.text
end

local function treeRows(w)
    local key = status.specKey and ("packs\001" .. status.specKey)
    for _, b in ipairs(w.buttons) do
        local active = key and b:IsShown() and b.uniquevalue == key
        if active and not b.rekiliActive then
            local mark = b:CreateTexture(nil, "BACKGROUND")
            mark:SetPoint("TOP", b, "TOP", 0, 0)
            mark:SetPoint("BOTTOM", b, "BOTTOM", 0, 0)
            mark:SetPoint("LEFT", w.treeframe, "LEFT", 1, 0)
            mark:SetPoint("RIGHT", w.treeframe, "RIGHT", -1, 0)
            b.rekiliActive = mark
        end
        if b.rekiliActive then
            if active then b.rekiliActive:Show() else b.rekiliActive:Hide() end
        end
        if b:IsShown() and b.text then
            local fs = navigation(w.RekiliWindowUndo, b, b.text)
            local line = b.treeline
            local toggle = b.RekiliNav.toggle
            toggle:SetShown(b.toggle:IsShown())
            toggle:SetText((w.status or w.localstatus).groups[b.uniquevalue] and "−" or "+")
            -- Some Forever clients return a nil name from Ace's spec node.
            if not line.text and line.parent and line.parent.value == "packs" then
                local kit = _G[addon].Engine.Registry.Kit()
                local spec = kit and kit.specs[line.value]
                if spec then fs:SetText(spec.name) end
            end
            fs:SetPoint("LEFT", 8 * b.level + (line.icon and 20 or 0), 0)
            fs:SetPoint("RIGHT", b.toggle:IsShown() and -23 or -6, 0)
            T.Type(fs, b.level == 1 and "label" or "small")
            T.TextColor(fs, line.disabled and c.muted or b.selected and c.teal or active and c.bronze or c.text)
            if active then T.Texture(b.rekiliActive, c.bronze, 0.12) end
        end
    end
end

local function tabs(w)
    for _, b in ipairs(w.tabs) do
        if b:IsShown() then
            local fs = navigation(w.RekiliWindowUndo, b, b.Text, true)
            fs:SetPoint("TOPLEFT", 7, -3)
            fs:SetPoint("BOTTOMRIGHT", -7, 0)
            T.Type(fs, "label")
            T.TextColor(fs, b.disabled and c.muted or b.selected and c.teal or c.text)
        end
    end
end

local fields = { Button = true, CheckBox = true, Dropdown = true, EditBox = true, MultiLineEditBox = true, Slider = true }
local groups = { Frame = true, ScrollFrame = true, SimpleGroup = true, InlineGroup = true, TreeGroup = true, TabGroup = true, DropdownGroup = true }

local function style(w, undo)
    local kind = w.type
    if w.scrollbar then undo[#undo + 1] = T.ScrollBar(w.scrollbar) end
    if kind == "Frame" then
        window(w, undo)
    elseif kind == "TreeGroup" then
        T.AcePanel(undo, w.treeframe, "card")
        T.AcePanel(undo, w.border, "work")
        local refresh = w.RefreshTree
        function w:RefreshTree(...)
            refresh(self, ...)
            treeRows(self)
        end
        undo[#undo + 1] = function()
            w.RefreshTree = refresh
            for _, b in ipairs(w.buttons) do
                if b.rekiliActive then b.rekiliActive:Hide() end
            end
        end
        treeRows(w)
    elseif kind == "InlineGroup" or kind == "TabGroup" or kind == "DropdownGroup" then
        T.AcePanel(undo, w.border or w.content:GetParent(), "card")
        T.AceFont(undo, w.titletext, "body", c.bronze)
        if kind == "DropdownGroup" then
            -- Held across group releases instead of returned to the dropdown pool.
            T.Field(w.dropdown)
            undo[#undo + 1] = function() T.Unfield(w.dropdown) end
        end
    elseif kind == "Heading" then
        fade(undo, w.left)
        fade(undo, w.right)
        T.AceFont(undo, w.label, "body", c.bronze)
    elseif kind == "Label" or kind == "InteractiveLabel" then
        T.AceFont(undo, w.label, "label", w.disabled and c.muted or c.text)
        w:OnWidthSet(w.frame:GetWidth())
    elseif kind == "Keybinding" or kind == "RekiliCustomEditor" then
        T.AceButton(undo, w.button, w.button:GetFontString(), w.disabled)
        T.AceFont(undo, w.label, "small")
        T.AcePanel(undo, w.scrollBG or w.msgframe, "control")
        if w.scrollBar then undo[#undo + 1] = T.ScrollBar(w.scrollBar) end
    elseif kind == "ColorPicker" then
        T.AceFont(undo, w.text, "label", w.disabled and c.muted or c.text)
    end
end

-- AceConfig feeds a selected subtree again without rebuilding its ancestors.
-- Stop at Rekili's custom containers: their leaf widgets have their own owners.
function T.Ace(w)
    if fields[w.type] then return T.Field(w) end
    if not groups[w.type] and w.type ~= "Heading" and w.type ~= "Label" and w.type ~= "InteractiveLabel"
        and w.type ~= "ColorPicker" and w.type ~= "Keybinding" and w.type ~= "RekiliCustomEditor" then return end
    if not w.RekiliWindowUndo then style(w, lease(w)) end
    if w.type == "TabGroup" then tabs(w) end
    if groups[w.type] then
        for _, child in ipairs(w.children) do T.Ace(child) end
    end
end
