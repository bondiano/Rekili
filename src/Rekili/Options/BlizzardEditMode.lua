-- Blizzard tracks changes only for its own systems. Keep the preview and Save/Cancel
-- local to Rekili so moving an addon display never dirties the player's HUD layout.
local addon, ns = ...
local Rekili = _G[addon]
local registry = rawget(_G, "EventRegistry")
if not registry or not registry.RegisterCallback then
    return
end

local L = ns.L
local F, UI, T = ns.Facade, ns.UI, ns.Trackers
local create = F.CreateFrame
local panel, actions, session
local movers = {} -- Reuse one mover per live frame, including after a profile change.
local notifications = {} -- distinct from any user-defined display name
local firstLevel = 1000 -- Blizzard Edit Mode selection level

local function position(frame, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function stopDrag(preview)
    if preview.dragging then
        preview:StopMovingOrSizing()
        preview.dragging = nil
    end
end

local function releasePreview(d)
    local preview = d.preview
    stopDrag(preview)
    preview:Hide()
    preview.draft, d.frame.editModeMover = nil, nil
    if d.tracker then
        d.frame.editModePreview = nil
        d.frame.NewRecommendations = true
        preview.sample:Hide()
    else
        local profile = Rekili.DB.profile
        local conf = d.id == notifications and profile.notifications or rawget(profile.displays, d.id)
        if conf then UI.PositionDisplay(d.frame, conf) end
    end
end

-- Some Blizzard dialogs temporarily hide the manager without ending Edit Mode.
local function suspend()
    if not session or session.suspended then return end
    session.suspended = true
    for _, d in ipairs(session.displays) do releasePreview(d) end
    panel:Hide()
    actions:Hide()
end

local function close()
    if not session then return end
    suspend()
    panel.preview = nil
    session = nil
end

local function checkSession()
    if not session then return false end
    local primary = UI.Displays.Primary
    if session.profile ~= Rekili.DB.profile or session.spec ~= T.Current()
        or session.style ~= (primary and primary.style) then
        close()
        return false
    end
    return true
end

local function commit(d)
    local dirty, conf = d.dirty, d.conf
    if dirty.x then conf.x = d.x end
    if dirty.y then conf.y = d.y end
    if dirty.enabled then conf.enabled = d.enabled end
    if dirty.timeline then d.tracker.timeline = d.timeline end
    if dirty.scale then
        if d.tracker then
            d.tracker.scale = d.scale / 100
        else
            conf.displayScale = d.scale / 100
        end
    end
end

-- A drag needs a way to save even when the settings window has never been opened.
local function updateActions()
    local selected = session.selected
    actions:ClearAllPoints()
    actions:SetParent(selected and panel or UIParent)
    if selected then
        actions:SetPoint("BOTTOM", panel, "BOTTOM")
    else
        actions:SetPoint("TOPLEFT", _G.EditModeManagerFrame, "TOPRIGHT", 6, 0)
    end
    actions.border:SetShown(not selected)
    actions.title:SetShown(not selected)
    actions:SetShown(selected ~= nil or session.pending)
end

local function deselect()
    if not session or not session.selected or session.suspended then return end
    local d = session.selected
    d.preview.outline:SetFrameLevel(d.level)
    d.preview.outline:ShowHighlighted()
    session.selected, session.raised, panel.preview = nil, nil, nil
    panel:Hide()
    updateActions()
end

local function setSlider(slider, value, low, high, suffix)
    if low then slider:SetMinMaxValues(low, high) end
    slider:SetValue(value)
    slider.value:SetText(value .. (suffix or ""))
end

local function limits(preview, frame, width, height)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    -- Classic anchors the first icon. The rest of the queue may extend in any direction.
    if frame.style == UI.Styles.classic then
        local x, y = preview:GetCenter()
        local left, bottom, fullWidth, fullHeight = preview.outline:GetRect()
        if x and y and left and bottom and fullWidth <= w and fullHeight <= h then
            local dx, dy = x - left, y - bottom
            return math.ceil(dx - w / 2), math.floor(dx + w / 2 - fullWidth),
                math.ceil(dy - h / 2), math.floor(dy + h / 2 - fullHeight)
        end
    end
    local limitX = math.max(0, math.floor((w - width) / 2))
    local limitY = math.max(0, math.floor((h - height) / 2))
    return -limitX, limitX, -limitY, limitY
end

local function refresh(d)
    local preview = d.preview
    local scale = d.scale / 100
    local width, height = d.frame:GetSize()
    if d.tracker then
        local sample = preview.sample
        if sample.settings.timeline ~= d.timeline then
            sample.settings.timeline = d.timeline
            T.ConfigurePanel(sample, session.spec, sample.settings)
        end
        width, height = sample:GetSize()
        sample:SetScale(scale)
        T.Paint(sample, 0, nil, 0)
    else
        d.frame:SetScale(scale)
    end
    width, height = width * scale, height * scale
    preview:SetSize(width, height)
    local minX, maxX, minY, maxY = limits(preview, d.frame, width, height)
    local x = math.max(minX, math.min(maxX, d.x))
    local y = math.max(minY, math.min(maxY, d.y))
    if d.dirty.scale or d.dirty.timeline then
        if x ~= d.x then d.dirty.x = true end
        if y ~= d.y then d.dirty.y = true end
    end
    d.x, d.y = x, y
    position(preview, d.x, d.y)
    -- Keep Blizzard's selection instructions clear of both spell icons.
    local title = preview.outline.Label
    if title and preview.sample then
        title:ClearAllPoints()
        if d.tracker then
            title:SetWidth(width)
            if y > maxY - 24 then
                title:SetPoint("TOP", preview, "BOTTOM", 0, -5)
            else
                title:SetPoint("BOTTOM", preview, "TOP", 0, 5)
            end
        else
            title:SetAllPoints(preview.outline)
        end
    end
    if session.selected ~= d then return end
    panel.loading = true
    setSlider(panel.scale, d.scale, nil, nil, "%")
    setSlider(panel.x, d.x, minX, maxX)
    setSlider(panel.y, d.y, minY, maxY)
    panel.enabled:SetChecked(d.enabled)
    panel.timeline:SetShown(d.tracker ~= nil)
    panel.timeline:SetChecked(d.timeline == true)
    panel.loading = false
end

local function change(key, value)
    if not session or not session.selected or panel.loading or F.InCombatLockdown() then return end
    local d = session.selected
    d[key], d.dirty[key], session.pending = value, true, true
    refresh(d)
end

local function resetPosition()
    if not session or not session.selected or F.InCombatLockdown() then return end
    local d = session.selected
    local defaults = Rekili:GetDefaults().profile
    local conf = d.id == notifications and defaults.notifications or defaults.displays[d.id]
    d.x, d.dirty.x = conf and conf.x or 0, true
    change("y", conf and conf.y or -225)
end

local function selectDisplay(d, raise)
    if F.InCombatLockdown() or not checkSession() or session.suspended or d.preview.draft ~= d then return end
    local dialog = _G.EditModeSystemSettingsDialog
    if dialog and dialog:IsShown() then _G.EditModeManagerFrame:ClearSelectedSystem() end
    deselect()
    session.selected, panel.preview = d, d.preview
    local outline = d.preview.outline
    -- Reach a covered display via the list. A normal click keeps smaller queues on top.
    if raise then
        session.raised = d
        outline:SetFrameLevel(firstLevel + #session.displays + 1)
    end
    outline:ShowSelected()
    refresh(d)
    -- Place the window once, so moving a slider never moves it under the cursor.
    local left, right = outline:GetLeft(), outline:GetRight()
    local space = panel:GetWidth() + 16
    local y = (outline:GetTop() + outline:GetBottom()) / 2
    panel:ClearAllPoints()
    if right + space <= UIParent:GetWidth() or left < space then
        panel:SetPoint("LEFT", UIParent, "BOTTOMLEFT", right + 16, y)
    else
        panel:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", left - 16, y)
    end
    panel:Show()
    panel:Raise()
    updateActions()
end

local function isSelected(d)
    return session and session.selected == d
end

local function selectFromList(d)
    selectDisplay(d, true)
end

-- Keep the selector as a fallback for completely overlapping displays.
local function populate(_, root)
    if not session then return end
    for _, d in ipairs(session.displays) do
        root:CreateRadio(d.title, isSelected, selectFromList, d)
    end
end

local function clickDisplay(outline)
    local d = outline:GetParent().draft
    if not d then return end
    selectDisplay(d)
    panel.dropdown:SetupMenu(populate)
end

local function startDrag(outline)
    local preview = outline:GetParent()
    if not preview.draft or F.InCombatLockdown() then return end
    deselect()
    actions:Hide()
    preview.dragging = true
    preview:StartMoving()
end

local function finishDrag(preview)
    if not preview.dragging then return end
    stopDrag(preview)
    local d = preview.draft
    if not d or F.InCombatLockdown() then return end
    local x, y = preview:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if x and y and cx and cy then
        d.x, d.y = ns.round(x - cx), ns.round(y - cy)
        d.dirty.x, d.dirty.y, session.pending = true, true, true
    end
    refresh(d)
    updateActions()
end

local function createMover()
    local preview = create("Frame", nil, UIParent)
    preview:SetFrameStrata("HIGH")
    preview:SetMovable(true)
    preview:SetClampedToScreen(true)
    preview:SetDontSavePosition(true)
    preview:SetScript("OnDragStop", finishDrag)
    function preview:GetSystemName()
        return addon .. "  ·  " .. self.draft.title
    end

    -- Use Blizzard's selection art and hover instructions, with our own input handlers.
    -- The manager's registered systems and layout tables remain entirely Blizzard-owned.
    local outline = create("Button", nil, preview, "EditModeSystemSelectionTemplate")
    preview.outline = outline
    outline:SetSystem(preview)
    outline:SetToplevel(false)
    outline:SetFrameStrata("HIGH")
    outline:SetScript("OnMouseDown", nil)
    outline:SetScript("OnClick", clickDisplay)
    outline:RegisterForDrag("LeftButton")
    outline:SetScript("OnDragStart", startDrag)
    outline:SetScript("OnDragStop", function(self) finishDrag(self:GetParent()) end)
    return preview
end

local function bindPreview(d, index)
    local preview, frame = d.preview, d.frame
    local outline = preview.outline
    frame.editModeMover, preview.draft = preview, d
    outline:ClearAllPoints()
    -- Keep the small optional queues reachable over the larger class tracker.
    d.level = firstLevel + index
    outline:SetFrameLevel(session.raised == d and firstLevel + #session.displays + 1 or d.level)
    if d.tracker then
        frame.editModePreview = true
        T.Style.Clear(frame)
        preview.sample = preview.sample or T.NewPanel(preview)
        T.ConfigurePanel(preview.sample, session.spec, {
            effects = d.tracker.effects, custom = d.tracker.custom, timeline = d.timeline,
        })
        outline:SetAllPoints(preview)
    else
        if d.id == notifications then
            outline:SetAllPoints(preview)
        else
            UI.AnchorOutline(outline, frame)
        end
        position(preview, d.x, d.y)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", preview, "CENTER")
    end
    refresh(d)
    if session.selected == d then outline:ShowSelected() else outline:ShowHighlighted() end
    -- Preserve the native border and make the sample underneath readable.
    if outline.Center and preview.sample then
        outline.Center:SetAlpha(d.tracker and 0.3 or 1)
    end
    preview:Show()
end

local function resume()
    if F.InCombatLockdown() or not checkSession() or not session.suspended then return end
    session.suspended = false
    for i, d in ipairs(session.displays) do bindPreview(d, i) end
    panel:SetShown(session.selected ~= nil)
    updateActions()
end

local function addDisplay(id, frame, conf)
    if not frame or frame.buildFailed or frame:IsAnchoringRestricted() then return end
    local tracker = frame.style == T.Style and T.Settings(session.profile.trackers, session.spec) or nil
    local scale = tracker and (tracker.scale or 1) or UI.DisplayScale(conf)
    movers[frame] = movers[frame] or createMover()
    table.insert(session.displays, {
        id = id, title = id == notifications and L["Notifications"] or UI.DisplayNames[id] or id,
        preview = movers[frame], frame = frame, conf = conf, tracker = tracker, dirty = {},
        enabled = conf.enabled, x = ns.round(conf.x or 0), y = ns.round(conf.y or -225),
        scale = ns.round(scale * 100), timeline = tracker and tracker.timeline ~= false,
    })
end

local function begin()
    T.StopDemo()
    local profile, primary = Rekili.DB.profile, UI.Displays.Primary
    session = { profile = profile, spec = T.Current(), style = primary and primary.style,
        displays = {}, suspended = true, pending = false }
    for id, conf in pairs(profile.displays) do addDisplay(id, UI.Displays[id], conf) end
    table.sort(session.displays, function(a, b)
        local x, y = a.conf.order or 99, b.conf.order or 99
        if x == y then return a.id < b.id end
        return x < y
    end)
    addDisplay(notifications, UI.Notification, profile.notifications)
    resume()
end

local function finish(save)
    if F.InCombatLockdown() or not checkSession() or session.suspended then return end
    if save then
        for _, d in ipairs(session.displays) do commit(d) end
    end
    close()
    if save then
        Rekili:BuildUI()
        Rekili:UpdateDisplayVisibility()
    end
    -- Saving or cancelling Rekili does not end Blizzard Edit Mode.
    begin()
end

local function label(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetText(text)
    return fs
end

local function action(parent, text, width, click)
    local b = create("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(text)
    b:SetScript("OnClick", click)
    return b
end

local function checkbox(key, title, x)
    local check = create("CheckButton", nil, panel, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("TOPLEFT", x, -71)
    check:SetHitRectInsets(0, -94, 0, 0)
    check:RegisterForClicks("LeftButtonUp")
    label(check, title):SetPoint("LEFT", check, "RIGHT", 1, 0)
    check:SetScript("OnClick", function(self) change(key, self:GetChecked()) end)
    panel[key] = check
end

local function slider(key, title, y, step)
    local s = create("Slider", nil, panel, "MinimalSliderTemplate")
    local scale = key == "scale"
    s:SetPoint("LEFT", panel, "TOPLEFT", scale and 23 or 42, -y)
    s:SetWidth(scale and 246 or 181)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    local labelY = scale and 18 - y or -y
    label(panel, title):SetPoint("LEFT", panel, "TOPLEFT", 23, labelY)
    s.value = label(panel, "")
    s.value:SetPoint("RIGHT", panel, "TOPRIGHT", -23, labelY)
    s.value:SetTextColor(1, 0.82, 0)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + delta * step) end)
    s:SetScript("OnValueChanged", function(_, value) change(key, ns.round(value)) end)
    panel[key] = s
end

local function buildPanel(manager)
    panel = create("Frame", "RekiliEditModePanel", UIParent)
    panel:Hide()
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetSize(292, 282)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    create("Frame", nil, panel, "DialogBorderOpaqueTemplate"):SetAllPoints(panel)
    label(panel, addon):SetPoint("TOP", 0, -17)
    panel.close = create("Button", nil, panel, "UIPanelCloseButton")
    panel.close:SetPoint("TOPRIGHT", -1, -1)
    panel.close:SetScript("OnClick", deselect)
    panel.dropdown = create("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    panel.dropdown:SetPoint("TOPLEFT", 20, -38)
    panel.dropdown:SetWidth(252)
    checkbox("enabled", L["Enabled"], 18)
    checkbox("timeline", L["Timeline"], 140)
    slider("scale", L["HUD scale"], 128, 5)
    panel.scale:SetMinMaxValues(60, 150)
    slider("x", L["X"], 155, 1)
    slider("y", L["Y"], 182, 1)
    panel.reset = action(panel, L["Reset position"], 252, resetPosition)
    panel.reset:SetPoint("TOPLEFT", 20, -204)

    actions = create("Frame", "RekiliEditModeActions", UIParent)
    actions:Hide()
    actions:SetFrameStrata("DIALOG")
    actions:SetClampedToScreen(true)
    actions:SetSize(292, 84)
    actions.border = create("Frame", nil, actions, "DialogBorderTranslucentTemplate")
    actions.border:SetAllPoints(actions)
    actions.title = label(actions, addon)
    actions.title:SetPoint("TOP", 0, -19)
    panel.save = action(actions, L["Save"], 122, function() finish(true) end)
    panel.save:SetPoint("BOTTOMLEFT", 20, 20)
    panel.cancel = action(actions, L["Cancel"], 122, function() finish(false) end)
    panel.cancel:SetPoint("BOTTOMRIGHT", -20, 20)

    manager:HookScript("OnHide", suspend)
    manager:HookScript("OnShow", resume)
    local dialog = _G.EditModeSystemSettingsDialog
    if dialog then dialog:HookScript("OnShow", deselect) end
    -- Let popups and menus handle Escape first, then close just our settings before the manager exits.
    local priorities = _G.GameMenuEscPriority
    if priorities and priorities.FrameworkPre and _G.RegisterGameMenuEscHandler then
        _G.RegisterGameMenuEscHandler(priorities.FrameworkPre, function()
            if panel:IsVisible() then
                deselect()
                return true
            end
        end)
    end
end

local function enter()
    local manager = _G.EditModeManagerFrame
    if session or not manager or not UI.Notification or Rekili.Config or F.InCombatLockdown() then return end
    if not panel then buildPanel(manager) end
    begin()
end

registry:RegisterCallback("EditMode.Enter", enter, UI)
registry:RegisterCallback("EditMode.Exit", close, UI)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", close)
hooksecurefunc(ns, "StartConfiguration", close)
hooksecurefunc(T, "Command", close)
hooksecurefunc(Rekili, "ProfileChanged", close)
hooksecurefunc(Rekili, "UpdateDisplayVisibility", checkSession)
hooksecurefunc(Rekili, "BuildUI", function()
    if checkSession() and not session.suspended then
        suspend()
        resume()
    end
end)
