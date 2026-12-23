-- Optional EllesmereUI plugin. The host owns drag, snap, keyboard nudges and
-- the save prompt. Rekili owns the same profile coordinates in both editors.
local addon, ns = ...
local E, T, UI, F = ns.EllesmereUI, ns.Trackers, ns.UI, ns.Facade
local L = ns.L
local entries, registered, sent = {}, {}, 0
local primary, group, session, sample
local rows = {}

local function config(e, profile)
    if not e.id then
        return profile.notifications
    end
    return rawget(profile.displays, e.id)
end

local function live(e)
    if not e.id then
        return UI.Notification
    end
    return UI.Displays[e.id]
end

local function tracking(e)
    local d = UI.Displays.Primary
    return e.id == "Primary" and d and d.style == T.Style and not d.buildFailed and d.styleFrames.trackers
end

local function frame(e)
    if tracking(e) then
        return e.handle
    end
    if not e.part then
        return live(e)
    end
end

local function follows(e, parent)
    return parent and e.parent and (e.parent == parent or e.parent.parent == parent)
end

local function hidden(e)
    local profile, d = Rekili.DB.profile, live(e)
    local conf = config(e, profile)
    if not d or not conf or not conf.enabled or d.buildFailed or d:IsAnchoringRestricted() then
        return true
    end
    if session and (session.invalid or follows(e, session.moving)) then
        return true
    end
    if session and session.scope == "trackers" and not tracking(e) then
        return true
    end
    if session and session.scope == "displays" and tracking(e) then
        return true
    end
    if e.part then
        return not tracking(e) or not e.visible
    end
    -- Unused queues sit on top of the tracker by default.
    if e.id and e.id ~= "Primary" and not (session and session.scope == "displays") then
        return not Rekili:IsDisplayActive(e.id, true)
    end
    return false
end

local function position(f, target, x, y)
    f:ClearAllPoints()
    f:SetPoint("CENTER", target, "CENTER", x, y)
end

-- The host moves unscaled frames, in UIParent units. An attached child follows
-- its parent through SetPoint until the player drags that child independently.
local function place(e, w, h, x, y, parent, dx, dy)
    e.parent = parent
    e.dx, e.dy = dx or 0, dy or 0
    e.x, e.y = x + e.dx, y + e.dy
    e.handle:SetSize(w, h)
    if parent then
        position(e.handle, parent.handle, e.x - parent.x, e.y - parent.y)
    else
        position(e.handle, UIParent, e.x, e.y)
    end
end

-- Unlock Mode caches a screen position for each overlay. While moving a group,
-- show its contents without the child overlays, then let the host measure the
-- rows at their new positions. Re-register only at the two ends of the drag.
local function restoreChildren()
    if not session or not session.moving then
        return
    end
    if session.busy then
        session.busy = nil
        C_Timer.After(0.05, restoreChildren)
        return
    end
    session.moving = nil
    E.api:RegisterUnlockElements(session.children, addon)
end

local function moved(e)
    if not session or session.invalid or not tracking(e) then
        return
    end
    if session.moving == e then
        session.busy = true
        return
    end
    if session.moving then
        session.busy = nil
        restoreChildren()
    end
    e.parent = nil
    local children = {}
    for _, child in ipairs(entries) do
        local parent = child.parent
        if follows(child, e) then
            -- Combat resume re-centers every handle on UIParent.
            if select(2, child.handle:GetPoint()) ~= parent.handle then
                position(child.handle, parent.handle, child.x - parent.x, child.y - parent.y)
            end
            children[#children + 1] = child.element
        end
    end
    if #children > 0 then
        session.moving, session.children = e, children
        E.api:RegisterUnlockElements(children, addon)
        C_Timer.After(0.05, restoreChildren)
    end
end

local function attach(panel, host)
    local scale = panel.settings.scale or 1
    local grip = panel.spec.trackerOnly and primary or group
    local hostScale = host == panel and scale or 1
    position(host, primary.handle, -primary.dx / hostScale, -primary.dy / hostScale)
    position(panel.effects, grip.handle, 0, -grip.dy / scale)
    for key, e in pairs(rows) do
        position(panel.rows[key], e.handle, 0, 0)
    end
end

local function layout(d)
    local panel = tracking(primary)
    if not panel or session then
        return
    end
    local p, conf = panel.settings, Rekili.DB.profile.displays.Primary
    local scale, only = p.scale or 1, panel.spec.trackerOnly
    local x, y = conf.x or 0, conf.y or -225
    local detached = not only and p.effectsX and p.effectsY
    local cx = detached and p.effectsX or x + panel.stripX * scale
    local cy = detached and p.effectsY or y
    local grip = only and primary or group
    -- Keep the group grip clear of the individual rows, including enlarged rows.
    local top, bottom = -math.huge, math.huge
    for key, row in pairs(panel.rows) do
        local saved = p.rows and p.rows[key]
        if row.active and not (saved and saved.x and saved.y) then
            local half = row.height * row.factor / 2
            top = math.max(top, row.y + half)
            bottom = math.min(bottom, row.y - half)
        end
    end
    local offset = 0
    if panel.attached then
        offset = top * scale + 16
        if cy + offset + 11 > UIParent:GetHeight() / 2 then
            offset = bottom * scale - 16
        end
    end
    group.visible = not only and panel.attached
    if not only then
        -- Primary stores the center of the original combined panel, even
        -- when the player has moved the entire right column elsewhere.
        place(
            primary,
            panel.actionWidth * scale,
            panel.actionHeight * scale,
            x,
            y,
            nil,
            (panel.actionWidth - panel.width) * scale / 2
        )
    end
    local parent
    if not only and not detached then
        parent = primary
    end
    place(grip, 112, 22, cx, cy, parent, 0, offset)
    for key, e in pairs(rows) do
        local row, saved = panel.rows[key], p.rows and p.rows[key]
        local factor = row.factor * scale
        local dx, dy = row.dx * factor, row.dy * factor
        e.visible = row.active
        if saved and saved.x and saved.y then
            place(e, row.width * factor, row.height * factor, saved.x, saved.y, nil, dx, dy)
        else
            place(
                e,
                row.width * factor,
                row.height * factor,
                cx + row.x * scale - dx,
                cy + row.y * scale - dy,
                grip,
                dx,
                dy
            )
        end
    end
    attach(panel, d)
end

local function load(e)
    local conf = config(e, Rekili.DB.profile)
    if not conf then
        return
    end
    local x, y
    if tracking(e) then
        x, y = e.x, e.y
    elseif not e.part then
        x, y = conf.x or 0, conf.y or -225
    end
    if x and y then
        return { point = "CENTER", relPoint = "CENTER", x = x, y = y }
    end
end

local function commit(e, pos)
    local profile = Rekili.DB.profile
    local conf, panel = config(e, profile), tracking(e)
    if not conf or (e.part and not panel) then
        return
    end
    local x, y
    if pos then
        x, y = pos.x, pos.y
        if panel then
            x, y = x - e.dx, y - e.dy
        end
    end
    if e == group then
        local p = panel.settings
        p.effectsX, p.effectsY = x, y
        p.dockWidth = pos and (p.dockWidth or panel.effectsWidth) or nil
    elseif e.part then
        local p = panel.settings
        p.rows = p.rows or {}
        local r = p.rows[e.part] or {}
        if pos and not r.x and e.part == "cooldowns" and T.RowScale(r) > 1 then
            r.dockScale = T.RowScale(r)
        elseif not pos then
            r.dockScale = nil
        end
        r.x, r.y = x, y
        p.rows[e.part] = next(r) and r or nil
    else
        if not pos then
            local default = config(e, Rekili:GetDefaults().profile)
            x, y = default and default.x or 0, default and default.y or -225
        end
        conf.x, conf.y = x, y
    end
end

local function apply(e)
    if session then
        return
    end
    local d, conf = live(e), config(e, Rekili.DB.profile)
    if not d or not conf or d:IsAnchoringRestricted() then
        return
    end
    if tracking(e) then
        layout(d)
    elseif not e.part then
        UI.PositionDisplay(d, conf)
    end
end

-- Reverting also calls savePos with the original absolute coordinates.
-- Stage those writes too, so a cancelled drag cannot detach a docked row.
local function save(e, pos)
    if session then
        session.changes[e] = pos or false
    elseif not F.InCombatLockdown() then
        commit(e, pos)
        if tracking(e) then
            T.Style.Build(UI.Displays.Primary)
        else
            apply(e)
        end
    end
end

local function stopPreview()
    if not session then
        return
    end
    if sample then
        sample:Hide()
    end
    local d = UI.Displays.Primary
    if d and d.editModePreview then
        d.editModePreview, d.NewRecommendations = nil, true
    end
end

local function valid()
    if not session or session.invalid then
        return false
    end
    local d = UI.Displays.Primary
    if session.profile ~= Rekili.DB.profile or session.spec ~= T.Current() or not d or session.style ~= d.style then
        session.invalid = true
        stopPreview()
        return false
    end
    return true
end

local function preview()
    if not valid() or F.InCombatLockdown() or hidden(primary) then
        return
    end
    local panel = tracking(primary)
    if not panel or panel.spec ~= session.spec then
        return
    end
    local d = UI.Displays.Primary
    d.editModePreview = true
    T.Style.Clear(d)
    sample = sample or T.NewPanel(UIParent)
    local p = panel.settings
    T.ConfigurePanel(sample, panel.spec, p, "edit")
    sample:SetScale(p.scale or 1)
    sample:SetWidth(panel.width)
    attach(sample, sample)
    T.Paint(sample, 0, nil, 0)
end

local function unlock(active, action)
    if active then
        if session then
            return
        end
        T.StopDemo()
        local d = UI.Displays.Primary
        session =
            { profile = Rekili.DB.profile, spec = T.Current(), style = d and d.style, changes = {}, scope = E.scope }
        preview()
    elseif session then
        if action == "save" and valid() and not F.InCombatLockdown() then
            for e, pos in pairs(session.changes) do
                commit(e, pos)
            end
        end
        stopPreview()
        session = nil
        if not F.InCombatLockdown() then
            Rekili:BuildUI()
            Rekili:UpdateDisplayVisibility()
        end
    end
end

local function element(e)
    local api = E.api
    if e.id == "Primary" and not e.handle then
        e.handle = F.CreateFrame("Frame", nil, UIParent)
        e.handle:EnableMouse(false)
    end
    local function getSize()
        local f = frame(e)
        if f then
            return f:GetSize()
        end
        return 1, 1
    end
    e.options = {
        module = E.module,
        page = (e.part or (e == primary and E.CanMoveTrackers())) and E.hud or E.displays,
        sectionName = e.part and E.layout or nil,
    }
    return api.MakeUnlockElement({
        key = e.key,
        -- Unlock Mode's text filter matches labels, even within a group.
        label = e.title .. " · " .. addon,
        group = addon,
        order = e.order,
        noInitHook = true,
        noSpecLayout = true,
        onLiveMove = function()
            moved(e)
        end,
        getFrame = function()
            return frame(e)
        end,
        getSize = getSize,
        isHidden = function()
            return not E.active or hidden(e)
        end,
        loadPos = function()
            return load(e)
        end,
        savePos = function(_, _, _, x, y)
            save(e, { x = x, y = y })
        end,
        clearPos = function()
            save(e, nil)
        end,
        applyPos = function()
            apply(e)
        end,
        elementOptions = e.options,
    })
end

local function registerElements()
    local function add(e, name)
        e.key = addon .. "_" .. name
        if registered[e.key] then
            return
        end
        e.order = #entries + 1
        registered[e.key] = e
        entries[e.order] = e
    end
    for _, e in ipairs(E.Displays()) do
        add(e, e.id and "Display_" .. e.id or "Notifications")
        if e.id == "Primary" and not primary then
            primary = e
            group = { id = "Primary", part = "effects", title = L["Effects"] }
            add(group, "Effects")
            for _, key in ipairs(T.rowKeys) do
                local child = { id = "Primary", part = key, title = E.rowNames[key] }
                rows[key] = child
                add(child, key)
            end
        end
    end
    if sent < #entries then
        local batch = {}
        for i = sent + 1, #entries do
            local e = entries[i]
            e.element = assert(element(e))
            batch[#batch + 1] = e.element
        end
        if E.api:RegisterUnlockElements(batch, addon) == false then
            return false
        end
        sent = #entries
    end
    return true
end

local function resized()
    local notify = E.api.NotifyElementResized
    if not notify or session then
        return
    end
    for _, e in ipairs(entries) do
        local f = frame(e)
        if f then
            local w, h = f:GetSize()
            local scale = f:GetScale()
            if e.width ~= w or e.height ~= h or e.scale ~= scale then
                e.width, e.height, e.scale = w, h, scale
                notify(e.key)
            end
        end
    end
end

local function refreshTheme()
    if not session and T.Enabled() and not F.InCombatLockdown() then
        T.Changed(T.Current())
    end
end

local lastProfile, lastSpec, lastSettings, lastCount
local function sync()
    if session then
        valid()
    end
    local profile, spec = Rekili.DB.profile, T.Current()
    primary.options.page = E.CanMoveTrackers() and E.hud or E.displays
    local p = spec and profile.trackers.profiles[spec.key]
    local count = p and p.custom and #p.custom or 0
    if profile ~= lastProfile or spec ~= lastSpec or p ~= lastSettings or count ~= lastCount then
        lastProfile, lastSpec, lastSettings, lastCount = profile, spec, p, count
        local api = E.api
        if api.InvalidateModulePageCache then
            api:InvalidateModulePageCache(E.module)
        end
        if api.GetActiveModule and api:GetActiveModule() == E.module then
            api:RefreshPage(true)
        end
    end
end

local function register(api)
    -- A failed batch or listener may be retried after the host finishes
    -- loading. Do not register the same plugin or movers a second time.
    if E.api ~= api then
        if not api.RegisterPlugin(addon, E.plugin) then
            return false
        end
        E.api = api
    end
    E.module = api.GetPluginModuleKey(addon, "HUD")
    if not E.module or not registerElements() then
        return false
    end
    return api:RegisterUnlockModeListener(addon, unlock) ~= false
end

local function connect()
    local api = rawget(_G, "EllesmereUI")
    if E.active or type(api) ~= "table" or rawget(_G, "EUI_CLIENT_BLOCKED") then
        return
    end
    -- Version 9 documents the row widgets and font helpers we use. Do not
    -- load EllesmereUIOptions ourselves. It is intentionally load-on-demand.
    if
        (tonumber(api.PLUGIN_API_VERSION) or 0) < 9
        or not api.RegisterPlugin
        or not api.GetPluginModuleKey
        or not api.OpenPlugin
        or not api.IsSearchPrebuild
        or not api.MakeUnlockElement
        or not api.RegisterUnlockElements
        or not api.RegisterUnlockModeListener
    then
        return
    end
    local ok, ready = pcall(register, api)
    if not ok then
        Rekili:Error("EllesmereUI: %s", tostring(ready))
        return
    end
    if not ready then
        return
    end
    E.active = true
    hooksecurefunc(T.Style, "Build", layout)
    hooksecurefunc(Rekili, "BuildUI", function()
        registerElements()
        resized()
    end)
    hooksecurefunc(Rekili, "UpdateDisplayVisibility", sync)
    hooksecurefunc(T, "Changed", resized)
    ns.RegisterEvent("PLAYER_REGEN_DISABLED", stopPreview)
    ns.RegisterEvent("PLAYER_REGEN_ENABLED", preview)
    if api.RegAccent then
        api.RegAccent({ type = "callback", fn = refreshTheme })
    end
    if api.RegisterOnHide then
        api:RegisterOnHide(function()
            Rekili:ButtonsChanged()
            refreshTheme()
        end)
    end
    if UI.Displays.Primary then
        refreshTheme()
    end
end

hooksecurefunc(Rekili, "InitializeProfile", connect)
ns.RegisterEvent("ADDON_LOADED", function(_, name)
    if name == "EllesmereUI" or name == "EllesmereUIOptions" then
        connect()
    end
end)
