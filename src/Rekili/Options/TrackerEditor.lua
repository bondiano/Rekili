-- One non-combat workshop for all five classes. Browsing another tree only
-- changes the preview. The selected character's talents and pack stay put.
local _, ns = ...
local T, theme = ns.Trackers, ns.RotationEditorTheme
local L = ns.L
local F, gui = ns.Facade, LibStub("AceGUI-3.0")
local create, ink = F.CreateFrame, theme.colors
local width, height, rail = 980, 658, 264
local pageSize = 8
local window, selectSpec, refresh
local kinds =
    { buff = L["Buff"], debuff = L["Debuff"], cooldown = L["Cooldown"], proc = L["Proc"], resource = L["Resource"] }
local palette = {
    { 1, 0.79, 0.29 },
    { 1, 0.42, 0.2 },
    { 1, 0.35, 0.41 },
    { 0.97, 0.53, 0.82 },
    { 0.71, 0.55, 1 },
    { 0.38, 0.72, 1 },
    { 0.31, 0.87, 0.76 },
    { 0.66, 0.9, 0.36 },
    { 1, 0.97, 0.88 },
}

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
    place(parent:CreateTexture(nil, "BACKGROUND"), x, y, w, 1):SetColorTexture(unpack(ink.divider))
end

local function highlight(b)
    local t = b:CreateTexture(nil, "HIGHLIGHT")
    t:SetAllPoints()
    t:SetColorTexture(0.56, 0.8, 0.74, 0.13)
end

local function mark(b, on)
    theme.Panel(b, on and "selected" or "control")
    if b.label then
        b.label:SetTextColor(unpack(on and ink.teal or ink.text))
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

local function current(f)
    local p = T.Settings(f.db, f.spec)
    local e = T.Effect(f.spec, p, f.index)
    return p, e, p.effects[e.key]
end

local function changed(f, key, value, profile)
    if f.loading or F.InCombatLockdown() then
        return
    end
    local p, e, c = current(f)
    if profile then
        p[key] = value
    else
        if not c then
            c = {}
            p.effects[e.key] = c
        end
        c[key] = value
    end
    T.Changed(f.spec)
    refresh(f)
end

local function className(spec)
    return LOCALIZED_CLASS_NAMES_MALE[spec.class] or spec.class
end

-- A visible numeric value and mouse wheel steps make small offsets adjustable
-- even when the editor has been scaled down for a narrow screen.
local function field(f, key, title, x, y, w, low, high, step)
    local s = place(create("Slider", nil, f), x, y + 20, w, 20)
    s.caption = text(f, "label", title, x, y, w - 43, 18)
    s.number = text(f, "number", "", x + w - 44, y, 44, 18, "RIGHT")
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(low, high)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s:EnableMouseWheel(true)
    local bar = place(s:CreateTexture(nil, "BACKGROUND"), 0, 9, w, 3)
    bar:SetColorTexture(unpack(ink.edge))
    local fill = place(s:CreateTexture(nil, "BORDER"), 0, 9, w, 3)
    fill:SetColorTexture(unpack(ink.teal))
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetScript("OnMouseWheel", function(self, delta)
        if self.enabled then
            self:SetValue(self:GetValue() + delta * step)
        end
    end)
    s:SetScript("OnValueChanged", function(_, v)
        if s.enabled and not f.loading then
            local value = math.floor(v + 0.5)
            changed(f, key, key == "scale" and value / 100 or value, key == "scale")
        end
    end)
    function s:Sync(value, enabled, maximum)
        self.enabled = enabled ~= false
        self:EnableMouse(self.enabled)
        self:EnableMouseWheel(self.enabled)
        local alpha = self.enabled and 1 or 0.4
        self:SetAlpha(alpha)
        self.caption:SetAlpha(alpha)
        if maximum then
            high = maximum
            self:SetMinMaxValues(low, high)
        end
        self:SetValue(value)
        fill:SetWidth(math.max(0.01, w * (value - low) / (high - low)))
        self.number:SetText(self.enabled and (value .. (key == "scale" and "%" or "")) or "")
    end
    f.fields[key] = s
end

local function clearNotice(f)
    f.confirm = nil
    f.notice:SetText("")
    f.copy.label:SetText(L["Copy"])
    f.remove.label:SetText(L["Remove"])
end

local function confirm(f, b, message)
    if f.confirm == b then
        return true
    end
    clearNotice(f)
    f.confirm = b
    b.label:SetText(L["Confirm"])
    f.notice:SetText(message)
    return false
end

local function addEffect(f)
    if F.InCombatLockdown() then
        return
    end
    local p, id = current(f), tonumber(f.id:GetText())
    local info = id and id > 0 and id <= 2147483647 and id == math.floor(id) and F.C_Spell.GetSpellInfo(id)
    if not info or not info.name or info.name == "" then
        f.feedback:SetText(L["Enter a valid spell ID."])
        return
    end
    if #p.custom >= T.limit then
        f.feedback:SetText(L["Remove a custom effect to add another."])
        return
    end
    local e = T.Add(p, f.spec, id, f.kind:GetValue())
    if not e then
        f.feedback:SetText(L["This effect is already tracked."])
        return
    end
    f.index = #f.spec.effects + #p.custom
    f.id:ClearFocus()
    f.id:SetText("")
    f.feedback:SetText("")
    T.Changed(f.spec, true)
    refresh(f)
end

local function buildRail(f)
    f.classes, f.rows = {}, {}
    local x = 15
    for _, spec in ipairs(T.catalog) do
        if not f.classes[spec.class] then
            local b = button(f, nil, x, 63, 42, 42, function()
                selectSpec(f, spec)
            end)
            image(b, ns.MenuIcon(spec.class), 4, 4, 34)
            tip(b, className(spec))
            f.classes[spec.class] = b
            x = x + 48
        end
    end
    f.tree = dropdown(f, 15, 115, 234, function(key)
        selectSpec(f, T.byKey[key])
    end)
    text(f, "title", L["Effects"], 16, 153, 125, 24)
    f.page = text(f, "small", "", 137, 154, 49, 22, "CENTER")
    for sign = -1, 1, 2 do
        local b = button(f, nil, sign < 0 and 192 or 222, 152, 26, 24, function()
            local page = math.floor((f.index - 1) / pageSize)
            f.index = (page + sign) * pageSize + 1
            refresh(f)
        end)
        local arrow = image(b, ns.MenuIcon("WhiteRight"), 6, 5, 14)
        if sign < 0 then
            arrow:SetTexCoord(1, 0, 0, 1)
        end
        if sign < 0 then
            f.prev = b
        else
            f.next = b
        end
    end
    for i = 1, pageSize do
        local b = button(f, nil, 12, 185 + (i - 1) * 39, 240, 38, function(self)
            f.index = self.index
            refresh(f)
        end)
        b.icon = image(b, nil, 7, 6, 26)
        b.nameText = text(b, "label", "", 43, 0, 170, 38)
        b.nameText:SetWordWrap(true)
        b.nameText:SetMaxLines(2)
        b.visibility = place(create("Button", nil, b), 210, 3, 29, 32)
        b.eye = image(b.visibility, ns.MenuIcon("WhiteEye"), 8, 9, 14)
        highlight(b.visibility)
        b.visibility:SetScript("OnClick", function()
            if F.InCombatLockdown() then
                return
            end
            f.index = b.index
            local _, _, c = current(f)
            changed(f, "hidden", not (c and c.hidden))
        end)
        ns.UI.Tooltips.Attach(b)
        f.rows[i] = b
    end
    line(f, 15, 509, 234)
    text(f, "title", L["Custom effect"], 16, 518, 213, 23)
    text(f, "small", L["Spell ID"], 16, 546, 88, 17)
    text(f, "small", L["Type"], 116, 546, 123, 17)
    local box = place(create("Frame", nil, f), 15, 566, 92, 26)
    theme.Panel(box, "control")
    local id = place(create("EditBox", nil, box), 6, 1, 80, 24)
    id:SetFontObject("GameFontHighlight")
    id:SetAutoFocus(false)
    id:SetNumeric(true)
    id:SetMaxLetters(10)
    id:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    id:SetScript("OnEnterPressed", function()
        addEffect(f)
    end)
    id:SetScript("OnTextChanged", function()
        f.feedback:SetText("")
    end)
    f.id = id
    f.kind = dropdown(f, 115, 565, 134, function()
        f.feedback:SetText("")
    end)
    f.kind:SetList(kinds, { "buff", "debuff", "cooldown" })
    f.kind:SetValue("buff")
    f.add = button(f, L["Add effect"], 15, 600, 234, 27, function()
        addEffect(f)
    end)
    f.feedback = text(f, "small", "", 15, 628, 236, 26, "CENTER")
    f.feedback:SetTextColor(unpack(ink.alert))
    f.feedback:SetWordWrap(true)
end

local function buildControls(f)
    local x, w = rail + 20, width - rail - 40
    local work = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    place(work, rail, 49, width - rail - 2, height - 51):SetColorTexture(unpack(ink.work))
    f.specName = text(f, "hero", "", x, 61, 425, 31)
    f.demo = button(f, L["Try in game · 10 s"], x + w - 164, 61, 164, 30, function()
        f:Hide()
        T.Demo(f.spec)
    end)
    mark(f.demo, true)
    f.preview = place(create("Frame", nil, f), x, 102, w, 185)
    theme.Panel(f.preview, "card")
    f.preview:SetClipsChildren(true)
    text(f.preview, "small", L["Live preview"], 11, 6, 125, 19)
    f.mode = text(f.preview, "small", "", w - 173, 6, 161, 19, "RIGHT")

    f.toggle = button(f, "", x, 302, 162, 28, function()
        changed(f, "enabled", not T.On(f.db, f.spec), true)
    end)
    f.timeline = button(f, "", x + 172, 302, 191, 28, function()
        local p = current(f)
        changed(f, "timeline", p.timeline == false, true)
    end)
    field(f, "scale", L["HUD scale"], x + 401, 297, w - 401, 60, 150, 5)
    line(f, x, 348, w)
    f.icon = image(f, nil, x, 364, 37)
    f.title = text(f, "title", "", x + 49, 362, 316, 22)
    f.meta = text(f, "small", "", x + 49, 383, 316, 19)
    f.remove = button(f, L["Remove"], x + w - 292, 368, 92, 28, function(self)
        if not confirm(f, self, L["Remove this custom effect and its settings?"]) then
            return
        end
        local p, e = current(f)
        T.Remove(p, e.key)
        f.index = math.min(f.index, #f.spec.effects + #p.custom)
        T.Changed(f.spec, true)
        refresh(f)
    end)
    f.remove.label:SetTextColor(unpack(ink.alert))
    f.reset = button(f, L["Reset"], x + w - 192, 368, 84, 28, function()
        local p, e = current(f)
        p.effects[e.key] = nil
        T.Changed(f.spec)
        refresh(f)
    end)
    tip(f.reset, L["Reset only this effect to its original settings."])
    f.visible = button(f, "", x + w - 100, 368, 100, 28, function()
        local _, _, c = current(f)
        changed(f, "hidden", not (c and c.hidden))
    end)

    field(f, "size", L["Icon size"], x, 421, 208, 24, 72, 1)
    field(f, "x", L["Horizontal offset"], x + 234, 421, 208, -100, 100, 1)
    field(f, "y", L["Vertical offset"], x + 468, 421, 208, -100, 100, 1)
    text(f, "label", L["Color"], x, 474, 72, 26)
    f.swatches = {}
    for i, rgb in ipairs(palette) do
        local b = button(f, nil, x + 69 + (i - 1) * 29, 474, 25, 25, function()
            changed(f, "color", { unpack(rgb) })
        end)
        local swatch = place(b:CreateTexture(nil, "ARTWORK"), 4, 4, 17, 17)
        swatch:SetColorTexture(unpack(rgb))
        f.swatches[i] = b
    end
    f.auto = button(f, L["Default"], x + 336, 474, 85, 25, function()
        changed(f, "color", nil)
    end)
    text(f, "label", L["Target"], x + 468, 473, 71, 27)
    f.target = dropdown(f, x + 533, 473, 143, function(key)
        changed(f, "target", key)
    end)
    f.target:SetList({ any = L["Any target"], ally = L["Friendly"], enemy = L["Hostile"] }, { "any", "ally", "enemy" })
    field(f, "urgent", L["Warn at (s)"], x, 517, 208, 0, 30, 1)
    field(f, "stacks", L["Min. stacks"], x + 234, 517, 208, 0, 10, 1)
    field(f, "seconds", L["Max. time left (s)"], x + 468, 517, 208, 0, 120, 1)
    text(f, "small", L["Zero disables a threshold. All active conditions must match."], x, 558, w, 24)
    line(f, x, 590, w)
    text(f, "label", L["Copy from"], x, 604, 109, 26)
    f.source = dropdown(f, x + 112, 603, 321, function()
        clearNotice(f)
    end)
    f.copy = button(f, L["Copy"], x + 442, 603, 100, 27, function(self)
        local src = T.byKey[f.source:GetValue()]
        if not src or src == f.spec then
            return
        end
        if not confirm(f, self, L["Replace the layout and custom effects? Your rotation stays the same."]) then
            return
        end
        T.Copy(f.db, src, f.spec)
        f.index = 1
        T.Changed(f.spec, true)
        refresh(f)
        f.notice:SetText(L["Layout copied."])
    end)
    f.notice = text(f, "number", "", x, 631, w, 21)
    f.saved = text(f, "small", L["Auto-saved"], x + 547, 603, 129, 26, "RIGHT")
end

refresh = function(f)
    f.loading = true
    clearNotice(f)
    local p, e, c = current(f)
    c = c or {}
    local total = #f.spec.effects + #p.custom
    local page, pages = math.ceil(f.index / pageSize), math.ceil(total / pageSize)
    local offset = (page - 1) * pageSize
    f.page:SetText(pages > 1 and (page .. " / " .. pages) or "")
    f.prev:SetShown(pages > 1)
    f.next:SetShown(pages > 1)
    f.prev:SetEnabled(page > 1)
    f.next:SetEnabled(page < pages)
    f.prev:SetAlpha(page > 1 and 1 or 0.35)
    f.next:SetAlpha(page < pages and 1 or 0.35)
    for i, b in ipairs(f.rows) do
        local row = T.Effect(f.spec, p, offset + i)
        b:SetShown(row ~= nil)
        if row then
            local settings = p.effects[row.key]
            local hidden = settings and settings.hidden
            local title = T.Title(row)
            b.index = offset + i
            b.nameText:SetText(title)
            b.icon:SetTexture(T.Icon(row))
            b.icon:SetDesaturated(hidden == true)
            b.eye:SetAlpha(hidden and 0.12 or 0.64)
            ns.UI.Tooltips.Effect(b, row, title)
            theme.Panel(b, row == e and "selected" or nil)
            b.nameText:SetTextColor(unpack(row == e and ink.teal or hidden and ink.muted or ink.text))
        end
    end
    local enabled = T.On(f.db, f.spec)
    f.theme:SetValue(p.theme or "auto")
    f.toggle.label:SetText(enabled and L["Class HUD on"] or L["Class HUD off"])
    f.timeline.label:SetText(p.timeline == false and L["Timeline off"] or L["Timeline on"])
    f.visible.label:SetText(c.hidden and L["Hidden"] or L["Visible"])
    mark(f.toggle, enabled)
    mark(f.timeline, p.timeline ~= false)
    mark(f.visible, not c.hidden)
    f.icon:SetTexture(T.Icon(e))
    f.title:SetText(T.Title(e))
    f.meta:SetText(kinds[e.kind] .. "  ·  " .. (e.kind == "resource" and L["Player"] or "ID " .. e.id))
    f.remove:SetShown(e.custom == true)
    local fields = f.fields
    fields.scale:Sync(math.floor((p.scale or 1) * 100 + 0.5))
    fields.size:Sync(c.size or T.Size(e))
    fields.x:Sync(c.x or 0)
    fields.y:Sync(c.y or 0)
    fields.urgent:Sync(c.urgent or 3, e.kind ~= "resource")
    fields.stacks.caption:SetText(e.kind == "resource" and L["Min. resource"] or L["Min. stacks"])
    fields.stacks:Sync(c.stacks or 0, e.kind ~= "cooldown", e.max or 20)
    fields.seconds:Sync(c.seconds or 0, e.kind ~= "resource")
    f.target:SetValue(c.target or "any")
    mark(f.auto, c.color == nil)
    for i, b in ipairs(f.swatches) do
        local rgb = palette[i]
        mark(b, c.color and c.color[1] == rgb[1] and c.color[2] == rgb[2] and c.color[3] == rgb[3])
    end
    f.loading = false
    T.Preview(f.preview, f.spec, e.key)
end

selectSpec = function(f, spec)
    f.spec, f.index = spec, 1
    f.id:ClearFocus()
    f.id:SetText("")
    f.feedback:SetText("")
    for class, b in pairs(f.classes) do
        mark(b, class == spec.class)
    end
    local names, trees, sources = {}, {}, {}
    for _, other in ipairs(T.catalog) do
        names[other.key] = className(other) .. "  /  " .. T.Title(other)
        if other.class == spec.class then
            trees[#trees + 1] = other.key
        end
        if other ~= spec then
            sources[#sources + 1] = other.key
        end
    end
    f.tree:SetList(names, trees)
    f.tree:SetValue(spec.key)
    f.source:SetList(names, sources)
    f.source:SetValue(sources[1])
    f.specName:SetText(names[spec.key])
    f.mode:SetText(spec.trackerOnly and L["Trackers only"] or spec == T.Current() and L["Active specialization"] or "")
    refresh(f)
end

local function fit(f)
    f:SetScale(math.min(1, (UIParent:GetWidth() - 24) / width, (UIParent:GetHeight() - 36) / height))
end

local function createEditor()
    local f = create("Frame", "RekiliTrackerEditor", UIParent)
    f:Hide()
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    theme.Panel(f, "base")
    table.insert(_G.UISpecialFrames, f:GetName())
    local header = place(create("Frame", nil, f), 2, 2, width - 4, 46)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        f:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
    end)
    local trim = header:CreateTexture(nil, "BACKGROUND")
    trim:SetAllPoints()
    trim:SetTexture("Interface\\AddOns\\Rekili\\Media\\WorkshopTrim.tga")
    trim:SetAlpha(0.72)
    image(header, ns.MenuIcon("Rekili"), 12, 8, 30)
    text(header, "title", "Rekili", 51, 0, 64, 46) -- l10n: verbatim
    text(header, "body", L["Class trackers"], 116, 0, 420, 46)
    text(header, "label", L["HUD theme"], 552, 0, 170, 46, "RIGHT")
    f.theme = dropdown(header, 732, 10, 186, function(key)
        changed(f, "theme", key, true)
    end)
    f.theme:SetList(T.themeNames, T.themeOrder)
    local close = create("Button", nil, header, "UIPanelCloseButton")
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", -8, 0)
    close:SetScript("OnClick", function()
        f:Hide()
    end)
    f.fields = {}
    buildRail(f)
    buildControls(f)
    f:RegisterEvent("UI_SCALE_CHANGED")
    f:RegisterEvent("DISPLAY_SIZE_CHANGED")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            self:Hide()
        else
            fit(self)
        end
    end)
    f:SetScript("OnHide", function()
        f.id:ClearFocus()
        gui:ClearFocus()
        f:StopMovingOrSizing()
    end)
    return f
end

function T.Open(spec)
    if F.InCombatLockdown() then
        Rekili:Print(L["Edit trackers after combat."])
        return
    end
    window = window or createEditor()
    window.db = Rekili.DB.profile.trackers
    fit(window)
    window:Show()
    window:Raise()
    selectSpec(window, spec or T.Current() or T.catalog[1])
end

hooksecurefunc(Rekili, "ProfileChanged", function()
    if window and window:IsShown() then
        window:Hide()
    end
end)
