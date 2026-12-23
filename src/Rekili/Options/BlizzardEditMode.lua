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
    preview.draft = nil
    if d.row then
        d.frame.editModeRowMovers = nil
        return
    elseif d.owner then
        d.frame.editModeEffectsMover = nil
        return
    end
    d.frame.editModeMover = nil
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
    if d.row then
        if not (dirty.x or dirty.y or dirty.scale or d.pinned and d.owner.dirty.scale) then return end
        local p = d.owner.tracker
        p.rows = p.rows or {}
        local settings = p.rows[d.row] or {}
        local row = d.owner.preview.sample.rows[d.row]
        local effective = d.owner.scale * d.scale / 10000
        settings.x = d.pinned and d.x - row.dx * effective or nil
        settings.y = d.pinned and d.y - row.dy * effective or nil
        settings.dockScale = d.dockScale
        if dirty.scale then settings.scale = d.scale / 100 end
        p.rows[d.row] = next(settings) and settings or nil
        return
    elseif d.owner then
        if dirty.x or dirty.y then
            local p = d.owner.tracker
            p.effectsX, p.effectsY = d.dockWidth and d.x or nil, d.dockWidth and d.y or nil
            p.dockWidth = d.dockWidth
        end
        return
    end
    if dirty.x then conf.x = d.x end
    if dirty.y then conf.y = d.y end
    if dirty.enabled then conf.enabled = d.enabled end
    if dirty.timeline then d.tracker.timeline = d.timeline end
    if dirty.mainSize then d.tracker.mainSize = d.mainSize end
    if dirty.nextSize then d.tracker.nextSize = d.nextSize end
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
    if d.row and d.preview.outline.Label then d.preview.outline.Label:SetAlpha(1) end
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

local function placeMover(d, width, height, anchor)
    local preview = d.preview
    preview:SetSize(width, height)
    local minX, maxX, minY, maxY = limits(preview, d.frame, width, height)
    if d.companion and preview.sample.freeWidth then
        local sample = preview.sample
        local scale = d.scale / 100
        maxX = math.floor((UIParent:GetWidth() - width) / 2 + sample.freeWidth * scale)
        maxY = math.floor((UIParent:GetHeight() - sample.actionHeight * scale) / 2)
        minY = -maxY
    end
    local owner = d.owner or d
    local x = math.max(minX, math.min(maxX, d.x))
    local y = math.max(minY, math.min(maxY, d.y))
    if not anchor and (owner.dirty.scale or d.dirty.scale or owner.dirty.timeline
        or owner.dirty.mainSize or owner.dirty.nextSize or d.dirty.attach) then
        if x ~= d.x then d.dirty.x = true end
        if y ~= d.y then d.dirty.y = true end
    end
    d.x, d.y = x, y
    if anchor then
        preview:ClearAllPoints()
        preview:SetPoint("CENTER", anchor.preview, "CENTER", d.x - anchor.x, d.y - anchor.y)
    else
        position(preview, d.x, d.y)
    end
    -- Keep Blizzard's selection instructions clear of both spell icons.
    local title = preview.outline.Label
    if title and (preview.sample or d.owner) then
        title:ClearAllPoints()
        if d.tracker or d.owner then
            title:SetWidth(math.max(180, preview.outline:GetWidth()))
            if d.row then
                -- The selected row is already named in the dropdown.
                title:SetAlpha(session.selected == d and 0 or 1)
                title:SetWidth(180)
                if UIParent:GetWidth() / 2 - x - width / 2 > 190 then
                    title:SetJustifyH("LEFT")
                    title:SetPoint("LEFT", preview.outline, "RIGHT", 6, 0)
                else
                    title:SetJustifyH("RIGHT")
                    title:SetPoint("RIGHT", preview.outline, "LEFT", -6, 0)
                end
            elseif y > maxY - 24 then
                title:SetPoint("TOP", preview.outline, "BOTTOM", 0, -5)
            else
                title:SetPoint("BOTTOM", preview.outline, "TOP", 0, 5)
            end
        else
            title:SetAllPoints(preview.outline)
        end
    end
    if session.selected ~= d then return end
    panel.loading = true
    if d.row then
        setSlider(panel.scale, d.scale, T.rowScale.min, T.rowScale.max, "%")
    else
        setSlider(panel.scale, owner.scale, 60, 150, "%")
    end
    setSlider(panel.x, ns.round(d.x), minX, maxX)
    setSlider(panel.y, ns.round(d.y), minY, maxY)
    if d.companion then
        setSlider(panel.mainSize, d.mainSize)
        setSlider(panel.nextSize, d.nextSize)
    end
    panel.enabled:SetChecked(owner.enabled)
    panel.timeline:SetChecked(owner.timeline == true)
    panel.loading = false
end

-- The group has a narrow handle above its rows. Its hit area must not cover
-- an individual row, even when the group is selected from the dropdown.
local function placeRows(d, sample, scale)
    local group = d.companion or d
    local top, bottom = -math.huge, math.huge
    for _, child in ipairs(d.rows) do
        local row, mover = sample.rows[child.row], child.preview
        local width, height = row.width * row.factor * scale, row.height * row.factor * scale
        if child.restore then
            -- The drag target is centered over the visible content, which can
            -- be offset from the saved anchor by individual effect settings.
            child.x = child.x + row.dx * row.factor * scale
            child.y = child.y + row.dy * row.factor * scale
            child.restore = nil
        elseif not child.pinned then
            child.x, child.y = group.x + row.x * scale, group.y + row.y * scale
            if row.active then
                top = math.max(top, row.y * scale + height / 2)
                bottom = math.min(bottom, row.y * scale - height / 2)
            end
        end
        mover.outline:SetSize(math.max(16, width - 4), math.max(16, height - 2))
        mover.outline:SetPoint("CENTER")
        placeMover(child, width, height, not child.pinned and group)
        row:ClearAllPoints()
        row:SetPoint("CENTER", mover, "CENTER")
        mover:SetShown(row.active)
    end
    local outline = group.preview.outline
    outline:ClearAllPoints()
    outline:SetSize(112, 22)
    if sample.attached and group.y + top + 28 > UIParent:GetHeight() / 2 then
        outline:SetPoint("TOP", group.preview, "CENTER", 0, bottom - 4)
    else
        outline:SetPoint("BOTTOM", group.preview, "CENTER", 0, sample.attached and top + 4 or 0)
    end
    outline:SetShown(sample.attached or not d.companion or session.selected == group)
end

local function refresh(d)
    d = d.owner or d
    local preview, scale = d.preview, d.scale / 100
    if not d.tracker then
        local width, height = d.frame:GetSize()
        d.frame:SetScale(scale)
        placeMover(d, width * scale, height * scale)
        return
    end
    local sample, effects = preview.sample, d.companion
    local settings = sample.settings
    local changed = settings.timeline ~= d.timeline or settings.mainSize ~= d.mainSize or settings.nextSize ~= d.nextSize
    for _, child in ipairs(d.rows) do
        local config = settings.rows[child.row]
        if config.scale ~= child.scale / 100 or config.dockScale ~= child.dockScale
            or (config.x ~= nil) ~= child.pinned then
            config.scale, config.dockScale = child.scale / 100, child.dockScale
            config.x, config.y = child.pinned and child.x or nil, child.pinned and child.y or nil
            changed = true
        end
    end
    if changed then
        settings.timeline, settings.mainSize, settings.nextSize = d.timeline, d.mainSize, d.nextSize
        T.ConfigurePanel(sample, session.spec, settings, "edit")
    end
    sample:SetScale(scale)
    T.ClampPanel(sample, preview, scale, effects and effects.dockWidth)
    if effects then
        preview.outline:SetSize((sample.actionWidth - 2) * scale, sample.actionHeight * scale)
        sample.effects:ClearAllPoints()
        sample.effects:SetPoint("CENTER", effects.preview, "CENTER")
    end
    placeMover(d, sample.width * scale, sample.height * scale)
    if effects then
        if not effects.dockWidth then
            effects.x, effects.y = d.x + sample.stripX * scale, d.y
        end
        placeMover(effects, sample.effectsWidth * scale, sample.effectsHeight * scale, not effects.dockWidth and d)
    end
    placeRows(d, sample, scale)
    T.Paint(sample, 0, nil, 0)
end

local function detach(d)
    if d.row then
        if d.row == "cooldowns" and not d.pinned and d.scale > 100 then
            d.dockScale = d.scale / 100
        end
        d.pinned = true
    elseif d.owner then
        d.dockWidth = d.dockWidth or d.owner.preview.sample.effectsWidth
    end
end

local function change(key, value)
    if not session or not session.selected or panel.loading or F.InCombatLockdown() then return end
    local d = session.selected
    if key == "x" or key == "y" then
        detach(d)
    elseif d.owner and key == "timeline" then
        d = d.owner
    end
    d[key], d.dirty[key], session.pending = value, true, true
    refresh(d)
end

local function resetPosition()
    if not session or not session.selected or F.InCombatLockdown() then return end
    local d = session.selected
    if d.owner then
        d.dockWidth, d.dockScale, d.pinned = nil, nil, false
        d.dirty.x, d.dirty.y, session.pending = true, true, true
        d.owner.dirty.attach = true
        refresh(d)
        return
    end
    local defaults = Rekili:GetDefaults().profile
    local conf = d.id == notifications and defaults.notifications or defaults.displays[d.id]
    d.x, d.dirty.x = conf and conf.x or 0, true
    change("y", conf and conf.y or -225)
end

local function layoutSettings(d)
    local timeline = d.tracker ~= nil or d.owner ~= nil and (not d.row or d.row == "cooldowns")
    local offset = d.companion and 44 or d.row and (timeline and 0 or -30) or d.owner and -44 or 0
    panel:SetHeight(282 + offset)
    panel.enabled:SetShown(not d.owner)
    panel.timeline:SetShown(timeline)
    panel.timeline:SetPoint("TOPLEFT", d.owner and 18 or 140, -71)
    panel.scale:SetShown(not d.owner or d.row ~= nil)
    panel.scale.title:SetText(d.row and L["Row scale"] or L["HUD scale"])
    panel.scale:SetPoint("LEFT", panel, "TOPLEFT", 23, d.row and not timeline and -98 or -128)
    panel.mainSize:SetShown(d.companion ~= nil)
    panel.nextSize:SetShown(d.companion ~= nil)
    panel.x:SetPoint("LEFT", panel, "TOPLEFT", 42, -155 - offset)
    panel.y:SetPoint("LEFT", panel, "TOPLEFT", 42, -182 - offset)
    panel.reset:SetPoint("TOPLEFT", 20, -204 - offset)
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
        outline:SetFrameLevel(session.front)
    end
    outline:ShowSelected()
    layoutSettings(d)
    refresh(d)
    -- Place the window once, so moving a slider never moves it under the cursor.
    local left, right = outline:GetLeft(), outline:GetRight()
    local space = panel:GetWidth() + 16
    local y = (outline:GetTop() + outline:GetBottom()) / 2
    panel:ClearAllPoints()
    local preferLeft = d.companion and d.companion.x > d.x or d.row and d.x < d.owner.x
    if d.owner then
        -- Leave room to enlarge the selected row without sliding the controls
        -- away from the mouse. Use the far side of the spell pair if possible.
        local spells = d.owner.preview.outline
        local outerLeft, outerRight = math.min(left, spells:GetLeft()), math.max(right, spells:GetRight())
        if outerLeft >= space then
            left, preferLeft = outerLeft, true
        elseif outerRight + space <= UIParent:GetWidth() then
            right, preferLeft = outerRight, false
        end
    end
    if (not preferLeft and right + space <= UIParent:GetWidth()) or left < space then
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
        detach(d)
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
    preview.draft = d
    if d.row then
        frame.editModeRowMovers = d.owner.preview.rowMovers
    elseif d.owner then
        frame.editModeEffectsMover = preview
    else
        frame.editModeMover = preview
    end
    if not d.owner then outline:ClearAllPoints() end
    -- Default optional queue positions overlap the rows and their group grip.
    -- A selection from the list can always bring a covered queue to the front.
    d.level = firstLevel + index + (d.owner and #session.displays or 0)
    outline:SetFrameLevel(session.raised == d and session.front or d.level)
    local handle = not d.row and (d.owner or d.tracker and not d.companion)
    if handle and not outline.grip then
        outline.grip = outline:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        outline.grip:SetPoint("CENTER")
        outline.grip:SetText(L["Effects"])
    end
    if outline.grip then outline.grip:SetShown(not not handle) end
    if d.tracker then
        frame.editModePreview = true
        T.Style.Clear(frame)
        preview.sample = preview.sample or T.NewPanel(preview)
        local rows = {}
        for _, child in ipairs(d.rows) do
            rows[child.row] = {
                scale = child.scale / 100, dockScale = child.dockScale,
                x = child.pinned and child.x or nil, y = child.pinned and child.y or nil,
            }
        end
        T.ConfigurePanel(preview.sample, session.spec, {
            effects = d.tracker.effects, custom = d.tracker.custom, theme = d.tracker.theme, timeline = d.timeline,
            mainSize = d.mainSize, nextSize = d.nextSize, rows = rows,
        }, "edit")
        if d.companion then
            outline:SetPoint("LEFT", preview, "LEFT")
        else
            outline:SetAllPoints(preview)
        end
    elseif not d.owner then
        if preview.sample then preview:SetClampRectInsets(0, 0, 0, 0) end
        if d.id == notifications then
            outline:SetAllPoints(preview)
        else
            UI.AnchorOutline(outline, frame)
        end
        position(preview, d.x, d.y)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", preview, "CENTER")
    end
    if not d.owner then refresh(d) end
    if session.selected == d then outline:ShowSelected() else outline:ShowHighlighted() end
    -- Preserve the native border and make the sample underneath readable.
    if outline.Center then
        local queue = session.style == T.Style and d.id ~= notifications
        outline.Center:SetAlpha((d.tracker or d.owner) and 0.22 or queue and 0.08 or 1)
    end
    if not d.row then preview:Show() end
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

local function addTrackerMovers(d, index)
    local p, preview = d.tracker, d.preview
    if not session.spec.trackerOnly then
        d.mainSize, d.nextSize = T.IconSize(p, "mainSize"), T.IconSize(p, "nextSize")
        preview.effectsMover = preview.effectsMover or createMover()
        d.companion = {
            owner = d, title = L["Effects"], frame = d.frame, preview = preview.effectsMover, dirty = {},
            x = p.effectsX, y = p.effectsY,
            dockWidth = p.effectsX and p.effectsY and (p.dockWidth or d.frame.styleFrames.trackers.effectsWidth),
        }
        index = index + 1
        table.insert(session.displays, index, d.companion)
    end

    -- One sample renders the whole HUD. Only the handles capture the mouse.
    local titles = { buffs = L["Buffs"], cooldowns = L["Cooldown timeline"], resource = L["Resource"] }
    for _, e in ipairs(session.spec.effects) do
        if e.kind == "resource" and e.power ~= 4 then
            titles.resource = e.power == 0 and L["Mana bar"] or T.Title(e)
            break
        end
    end
    preview.rowMovers = preview.rowMovers or {}
    d.rows = {}
    for i, key in ipairs(T.rowKeys) do
        local saved = p.rows and p.rows[key] or {}
        local mover = preview.rowMovers[key] or createMover()
        preview.rowMovers[key] = mover
        local child = {
            owner = d, row = key, title = titles[key], frame = d.frame, preview = mover, dirty = {},
            x = saved.x, y = saved.y, pinned = saved.x ~= nil and saved.y ~= nil,
            scale = ns.round(T.RowScale(saved) * 100), dockScale = saved.dockScale,
        }
        child.restore = child.pinned
        d.rows[i] = child
        table.insert(session.displays, index + i, child)
    end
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
    for i, d in ipairs(session.displays) do
        if d.tracker then
            addTrackerMovers(d, i)
            break
        end
    end
    addDisplay(notifications, UI.Notification, profile.notifications)
    session.front = firstLevel + 2 * #session.displays + 1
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

local function slider(key, title, y, step, column)
    local s = create("Slider", nil, panel, "MinimalSliderTemplate")
    local inline = key == "x" or key == "y"
    s:SetPoint("LEFT", panel, "TOPLEFT", column or (inline and 42 or 23), -y)
    s:SetWidth(column and 116 or inline and 181 or 246)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s.title = label(s, title)
    s.title:SetPoint("LEFT", s, "LEFT", inline and -19 or 0, inline and 0 or 18)
    s.value = label(s, "")
    s.value:SetPoint("RIGHT", s, "RIGHT", inline and 46 or 0, inline and 0 or 18)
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
    slider("mainSize", L["Current icon"], 172, 1, 23)
    slider("nextSize", L["Next icon"], 172, 1, 153)
    for key, range in pairs(T.iconSizes) do
        panel[key]:SetMinMaxValues(range.min, range.max)
    end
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
    if ns.EllesmereUI and ns.EllesmereUI.active then return end
    local manager = _G.EditModeManagerFrame
    if session or not manager or not UI.Notification or Rekili.Config or F.InCombatLockdown() then return end
    if not panel then buildPanel(manager) end
    begin()
end

registry:RegisterCallback("EditMode.Enter", enter, UI)
registry:RegisterCallback("EditMode.Exit", close, UI)
-- The optional host may finish loading after the player has entered Edit Mode.
ns.RegisterEvent("ADDON_LOADED", function(_, name)
    if name == "EllesmereUI" and ns.EllesmereUI.active then close() end
end)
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
