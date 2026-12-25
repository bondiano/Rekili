-- One non-combat workshop for all classes. Browsing another tree only
-- changes the preview. The selected character's talents and pack stay put.
local _, ns = ...
local T, theme = ns.Trackers, ns.RotationEditorTheme
local L = ns.L
local F, gui = ns.Facade, LibStub("AceGUI-3.0")
local create, ink = F.CreateFrame, theme.colors
local width, height, rail = 980, 702, 264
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

local controls = theme.controls
local place, text, image, line = controls.place, controls.text, controls.image, controls.line
local highlight, mark, button, tip, dropdown =
    controls.highlight, controls.mark, controls.button, controls.tip, controls.dropdown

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
    -- Center five class emblems above four within the existing sidebar.
    local index = 0
    for _, spec in ipairs(T.catalog) do
        if not f.classes[spec.class] then
            local x = (index < 5 and 17 or 41) + index % 5 * 48
            local y = index < 5 and 57 or 99
            local b = button(f, nil, x, y, 38, 38, function()
                selectSpec(f, spec)
            end)
            image(b, ns.MenuIcon(spec.class), 3, 3, 32)
            tip(b, className(spec))
            f.classes[spec.class] = b
            index = index + 1
        end
    end
    f.tree = dropdown(f, 15, 145, 234, function(key)
        selectSpec(f, T.byKey[key])
    end)
    text(f, "title", L["Effects"], 16, 183, 125, 24)
    f.page = text(f, "small", "", 137, 184, 49, 22, "CENTER")
    for sign = -1, 1, 2 do
        local b = button(f, nil, sign < 0 and 192 or 222, 182, 26, 24, function()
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
        local b = button(f, nil, 12, 214 + (i - 1) * 36, 240, 35, function(self)
            f.index = self.index
            refresh(f)
        end)
        b.icon = image(b, nil, 7, 4, 26)
        b.nameText = text(b, "label", "", 43, 0, 167, 35)
        b.nameText:SetWordWrap(true)
        b.nameText:SetMaxLines(2)
        b.visibility = place(create("Button", nil, b), 210, 1, 29, 32)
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
    local hint = text(f, "small", L["Drag an effect in the preview to move it."], 17, 656, 230, 41)
    hint:SetWordWrap(true)
end

local function buildControls(f)
    local x, w = rail + 20, width - rail - 40
    local work = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    place(work, rail, 49, width - rail - 2, height - 51):SetColorTexture(unpack(ink.work))
    f.specName = text(f, "hero", "", x, 61, 354, 31)
    f.demo = button(f, L["Try in game · 10 s"], x + w - 164, 61, 164, 30, function()
        f:Hide()
        T.Demo(f.spec)
    end)
    mark(f.demo, true)
    f.share = button(f, L["HUD library"], x + w - 312, 61, 138, 30, function()
        T.OpenLooks(f, function(code)
            if not T.ImportLook(f.spec, current(f), code) then return false end
            T.Changed(f.spec)
            refresh(f)
            return true
        end)
    end)
    f.preview = place(create("Frame", nil, f), x, 102, w, 185)
    theme.Panel(f.preview, "card")
    f.preview:SetClipsChildren(true)
    text(f.preview, "small", L["Live preview"], 11, 6, 125, 19)
    f.crystalName = text(f.preview, "small", "", 137, 6, w - 312, 19, "CENTER")
    f.mode = text(f.preview, "small", "", w - 173, 6, 161, 19, "RIGHT")

    f.toggle = button(f, "", x, 302, 162, 28, function()
        changed(f, "enabled", not T.On(f.db, f.spec), true)
    end)
    f.timeline = button(f, "", x + 172, 302, 191, 28, function()
        local p = current(f)
        changed(f, "timeline", p.timeline == false, true)
    end)
    field(f, "scale", L["HUD scale"], x + 401, 297, w - 401, 60, 150, 5)
    f.density = dropdown(f, x, 348, 162, function(key)
        changed(f, "density", key, true)
    end)
    f.density:SetList({
        detailed = L["HUD · Detailed"], raid = L["HUD · Raid"], minimal = L["HUD · Minimal"],
    }, { "detailed", "raid", "minimal" })
    f.motion = dropdown(f, x + 172, 348, 191, function(key)
        changed(f, "motion", key, true)
    end)
    f.motion:SetList({
        subtle = L["Motion · Subtle"], full = L["Motion · Full"], off = L["Motion · Off"],
    }, { "subtle", "full", "off" })
    f.cost = button(f, L["Spell cost"], x + 376, 348, 139, 28, function()
        local p = current(f)
        changed(f, "showCost", p.showCost == false, true)
    end)
    tip(f.cost, L["Shade the cost of the current spell on the resource bar when known."])
    f.pin = button(f, L["Pin in Raid"], x + 525, 348, w - 525, 28, function()
        local cell = f.preview.trackerPreview.cells[f.index]
        changed(f, "pinned", not (cell.pinned or cell.c.pinned))
    end)
    tip(f.pin, L["Reserve a fixed place for the selected effect in Raid. Reset restores automatic pins."])
    line(f, x, 392, w)
    f.icon = image(f, nil, x, 408, 37)
    f.title = text(f, "title", "", x + 49, 406, 316, 22)
    f.meta = text(f, "small", "", x + 49, 427, 316, 19)
    f.remove = button(f, L["Remove"], x + w - 292, 412, 92, 28, function(self)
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
    f.reset = button(f, L["Reset"], x + w - 192, 412, 84, 28, function()
        local p, e = current(f)
        p.effects[e.key] = nil
        T.Changed(f.spec)
        refresh(f)
    end)
    tip(f.reset, L["Reset only this effect to its original settings."])
    f.visible = button(f, "", x + w - 100, 412, 100, 28, function()
        local _, _, c = current(f)
        changed(f, "hidden", not (c and c.hidden))
    end)

    field(f, "size", L["Icon size"], x, 465, 208, 24, 72, 1)
    field(f, "x", L["Horizontal offset"], x + 234, 465, 208, -100, 100, 1)
    field(f, "y", L["Vertical offset"], x + 468, 465, 208, -100, 100, 1)
    text(f, "label", L["Color"], x, 518, 72, 26)
    f.swatches = {}
    for i, rgb in ipairs(palette) do
        local b = button(f, nil, x + 69 + (i - 1) * 29, 518, 25, 25, function()
            changed(f, "color", { unpack(rgb) })
        end)
        local swatch = place(b:CreateTexture(nil, "ARTWORK"), 4, 4, 17, 17)
        swatch:SetColorTexture(unpack(rgb))
        f.swatches[i] = b
    end
    f.auto = button(f, L["Default"], x + 336, 518, 85, 25, function()
        changed(f, "color", nil)
    end)
    text(f, "label", L["Target"], x + 468, 517, 71, 27)
    f.target = dropdown(f, x + 533, 517, 143, function(key)
        changed(f, "target", key)
    end)
    f.target:SetList({ any = L["Any target"], ally = L["Friendly"], enemy = L["Hostile"] }, { "any", "ally", "enemy" })
    field(f, "urgent", L["Warn at (s)"], x, 561, 208, 0, 30, 1)
    field(f, "stacks", L["Min. stacks"], x + 234, 561, 208, 0, 10, 1)
    field(f, "seconds", L["Max. time left (s)"], x + 468, 561, 208, 0, 120, 1)
    text(f, "small", L["Zero disables a threshold. All active conditions must match."], x, 602, w, 24)
    line(f, x, 634, w)
    text(f, "label", L["Copy from"], x, 648, 109, 26)
    f.source = dropdown(f, x + 112, 647, 321, function()
        clearNotice(f)
    end)
    f.copy = button(f, L["Copy"], x + 442, 647, 100, 27, function(self)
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
    f.notice = text(f, "number", "", x, 675, w, 21)
    f.saved = text(f, "small", L["Auto-saved"], x + 547, 647, 129, 26, "RIGHT")
end

-- Drag a copy in the row's coordinate space. The real widgets are pooled and keep
-- their anchors. Freeze just this preview until release or cancellation.
local function finishDrag(f, save)
    local b = f.dragging
    if not b then return end
    local panel, ghost = f.preview.trackerPreview, f.dragIcon
    f.dragging = nil
    ghost:StopMovingOrSizing()
    local x, y = ghost:GetCenter()
    ghost:Hide()
    panel:SetScript("OnUpdate", f.animate)
    if not save or F.InCombatLockdown() or not (x and y and f.dragX and f.dragY) then return end
    for i = 1, panel.n do
        local cell = panel.cells[i]
        if cell.e == b.tipEffect then
            local function offset(v)
                return math.max(-100, math.min(100, math.floor(v + 0.5)))
            end
            local p = panel.settings
            local c = p.effects[cell.e.key] or {}
            c.x = offset((c.x or 0) + x - f.dragX)
            c.y = offset((c.y or 0) + y - f.dragY)
            p.effects[cell.e.key] = c
            f.index = i
            T.Changed(f.spec)
            refresh(f)
            break
        end
    end
end

local function allowDrag(f, panel, b)
    if b.workshopDrag then return end
    b.workshopDrag = true
    b:SetMouseClickEnabled(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function()
        if F.InCombatLockdown() or f.dragging or not b.tipEffect then return end
        local ghost = f.dragIcon
        if not ghost then
            ghost = create("Frame", nil, b:GetParent())
            ghost:SetMovable(true)
            ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
            ghost.icon:SetAllPoints()
            ghost.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
            ghost:SetAlpha(0.84)
            f.dragIcon = ghost
        end
        ghost:SetParent(b:GetParent())
        ghost:SetFrameLevel(b:GetFrameLevel() + 10)
        ghost:SetSize(b:GetWidth(), b:GetHeight())
        ghost.icon:SetTexture(T.Icon(b.tipEffect))
        ghost:ClearAllPoints()
        ghost:SetPoint("CENTER", b)
        ghost:Show()
        f.dragging, f.animate = b, panel:GetScript("OnUpdate")
        f.dragX, f.dragY = ghost:GetCenter()
        panel:SetScript("OnUpdate", nil)
        ghost:StartMoving()
    end)
    b:SetScript("OnDragStop", function() finishDrag(f, true) end)
end

refresh = function(f)
    finishDrag(f, false)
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
    f.density:SetValue(p.density or "detailed")
    f.motion:SetValue(p.motion or "subtle")
    mark(f.cost, p.showCost ~= false and not f.spec.trackerOnly)
    f.cost:SetEnabled(not f.spec.trackerOnly)
    f.cost:SetAlpha(f.spec.trackerOnly and 0.4 or 1)
    local minimal = p.density == "minimal"
    f.timeline:SetEnabled(not minimal)
    f.timeline:SetAlpha(minimal and 0.45 or 1)
    f.toggle.label:SetText(enabled and L["Class HUD on"] or L["Class HUD off"])
    f.timeline.label:SetText((minimal or p.timeline == false) and L["Timeline off"] or L["Timeline on"])
    f.visible.label:SetText(c.hidden and L["Hidden"] or L["Visible"])
    mark(f.toggle, enabled)
    mark(f.timeline, not minimal and p.timeline ~= false)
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
    local panel = f.preview.trackerPreview
    local cell = panel.cells[f.index]
    local canPin = not cell.lane and not cell.meter and not c.hidden
    f.pin:SetEnabled(canPin)
    f.pin:SetAlpha(canPin and 1 or 0.4)
    mark(f.pin, canPin and (cell.pinned or c.pinned))
    for _, b in ipairs(panel.orbs) do allowDrag(f, panel, b) end
    for _, b in ipairs(panel.timers) do allowDrag(f, panel, b) end
    local crystal = panel.crystals.row
    f.crystalName:SetText(crystal and (L["Crystals"] .. " · " .. crystal.title) or "")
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
    text(header, "body", L["Class trackers"], 116, 0, 230, 46)
    button(header, L["Consumables"], 352, 10, 148, 26, function()
        f:Hide()
        ns.Supplies.Open("shop", f.spec)
    end)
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
        finishDrag(f, false)
        if f.library then f.library:Hide() end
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
