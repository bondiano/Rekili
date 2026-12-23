-- Use the host's widgets, search and undo. All values belong to Rekili's
-- current profile, exactly as they do in the standalone tracker workshop.
local addon, ns = ...
local T, F, UI = ns.Trackers, ns.Facade, ns.UI
local L = ns.L
local E = {
    hud = L["Class trackers"], effects = L["Effects"], displays = L["Displays"],
    layout = L["Position and scale"],
    rowNames = { buffs = L["Buffs"], cooldowns = L["Cooldown timeline"], resource = L["Resource"] },
}
ns.EllesmereUI = E

function E.Displays()
    local items = {}
    for id, conf in pairs(Rekili.DB.profile.displays) do
        items[#items + 1] = { id = id, title = UI.DisplayNames[id] or id, order = conf.order or 99 }
    end
    table.sort(items, function(a, b)
        if a.order == b.order then return a.id < b.id end
        return a.order < b.order
    end)
    items[#items + 1] = { title = L["Notifications"] }
    return items
end

function E.Open()
    if not E.active or F.InCombatLockdown() then return false end
    return E.api.OpenPlugin(addon, "HUD", T.Current() and E.hud or E.displays)
end

function E.CanMoveTrackers()
    local d = UI.Displays.Primary
    return T.Enabled() and Rekili.DB.profile.displays.Primary.enabled and d and d.style == T.Style and not d.buildFailed
end

function E.Unlock(scope)
    if not E.active or F.InCombatLockdown() then return false end
    if E.api.OpenUnlockMode then
        E.scope = scope or (E.CanMoveTrackers() and "trackers" or "displays")
        E.api:OpenUnlockMode()
        E.scope = nil
        return true
    end
    return E.Open()
end

local function button(text, fn, disabled)
    return {
        type = "button", text = text, disabled = disabled,
        onClick = function()
            if not F.InCombatLockdown() then fn() end
        end,
    }
end

local function toggle(text, get, set)
    return { type = "toggle", text = text, getValue = get, setValue = set }
end

local function slider(text, min, max, step, get, set)
    return { type = "slider", text = text, min = min, max = max, step = step, getValue = get, setValue = set }
end

-- EllesmereUI caches each tab and its header independently.
local previews = {}
local function updatePreview(page)
    local box, spec = previews[page], T.Current()
    if box and spec and box:IsVisible() then
        T.Preview(box, spec)
    end
end

local function header(page)
    if page == E.displays or not T.Current() or E.api.IsSearchPrebuild() then return end
    return function(parent, width)
        local box = previews[page]
        if not box then
            box = F.CreateFrame("Frame", nil, parent)
            previews[page] = box
            box:SetClipsChildren(true)
            box:SetScript("OnShow", function() updatePreview(page) end)
            box.caption = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            box.caption:SetPoint("TOPLEFT", 42, -16)
            box.caption:SetTextColor(0.82, 0.81, 0.78)
            box.caption:SetText(L["Live preview"])
        end
        if E.api.ApplyModuleFont then E.api.ApplyModuleFont(box.caption, nil, 12) end
        box:SetParent(parent)
        box:ClearAllPoints()
        box:SetPoint("TOP", parent, "TOP")
        box:SetSize(width, 152)
        box:Show()
        updatePreview(page)
        return 152
    end
end

local function workshop()
    E.api:Hide()
    T.Open(T.Current())
end

local function buildPage(page, parent, y)
    local api, profile, spec = E.api, Rekili.DB.profile, T.Current()
    local W = api.Widgets
    local function section(title)
        local _, h = W:SectionHeader(parent, title, y)
        y = y - h
    end
    local function row(left, right)
        local _, h = W:DualRow(parent, y, left, right)
        y = y - h
    end
    local function editable()
        return not F.InCombatLockdown() and profile == Rekili.DB.profile and spec == T.Current()
    end
    local move = button(L["Move trackers"], function() E.Unlock() end, function() return not E.CanMoveTrackers() end)
    local moveDisplays = button(L["Move displays"], function() E.Unlock("displays") end)
    local edit = button(L["Tracker workshop"], workshop)

    if page == E.displays then
        section(E.layout)
        for _, item in ipairs(E.Displays()) do
            local conf = item.id and profile.displays[item.id] or profile.notifications
            local function change(key, value)
                if not editable() then return end
                conf[key] = value
                Rekili:BuildUI()
                Rekili:UpdateDisplayVisibility()
            end
            local scale = slider(L["Scale (%)"], 60, 150, 5,
                function() return ns.round(UI.DisplayScale(conf) * 100) end,
                function(v) change("displayScale", v / 100) end)
            if item.id == "Primary" then
                scale.disabled = T.Enabled
                scale.disabledTooltip = L["Adjust the HUD scale on the Class trackers tab."]
            end
            row(toggle(item.title, function() return conf.enabled end, function(v) change("enabled", v) end), scale)
        end
        row(moveDisplays, button(L["Open Addon Settings"], function()
            api:Hide()
            Rekili:OpenConfiguration()
        end))
        return math.abs(y)
    end

    if not spec then
        section(L["No class trackers for this specialization"])
        row(edit, moveDisplays)
        return math.abs(y)
    end

    -- Global search builds pages with stub widgets. It must not create even
    -- an empty saved profile while it indexes an unseen specialization.
    local db = profile.trackers
    local p = api.IsSearchPrebuild() and (db.profiles[spec.key] or { custom = {}, effects = {} }) or T.Settings(db, spec)
    -- On a cold page EllesmereUI expects the builder to supply the header.
    -- getHeaderBuilder supplies the same content for subsequent restores.
    local buildHeader = header(page)
    if buildHeader and api.SetContentHeader then api:SetContentHeader(buildHeader) end
    local function change(target, key, value)
        if not editable() or db.profiles[spec.key] ~= p then return end
        target[key] = value
        T.Changed(spec)
        api:RefreshPage()
        updatePreview(page)
    end
    section(T.Title(spec))
    if page == E.effects then
        for i = 1, #spec.effects + #p.custom do
            local effect = T.Effect(spec, p, i)
            local function set(key, v)
                if not editable() then return end
                local c = p.effects[effect.key] or {}
                p.effects[effect.key] = c
                change(c, key, v)
            end
            row(toggle(T.Title(effect), function()
                local c = p.effects[effect.key]
                return not (c and c.hidden)
            end, function(v) set("hidden", not v) end),
            slider(L["Size"], 24, 72, 1, function()
                local c = p.effects[effect.key]
                return c and c.size or T.Size(effect)
            end, function(v) set("size", v) end))
        end
        row(edit, move)
        return math.abs(y)
    end

    row(toggle(L["Class trackers"], function() return T.On(db, spec) end, function(v) change(p, "enabled", v) end),
        toggle(L["Cooldown timeline"], function() return p.timeline ~= false end, function(v) change(p, "timeline", v) end))
    row({
        type = "dropdown", text = L["HUD theme"], values = T.themeNames, order = T.themeOrder,
        tooltip = L["Automatic uses the EllesmereUI accent and font when available and Rekili orbs otherwise."],
        getValue = function() return p.theme or "auto" end,
        setValue = function(key) if T.themeNames[key] then change(p, "theme", key) end end,
    }, slider(L["HUD scale (%)"], 60, 150, 5,
        function() return ns.round((p.scale or 1) * 100) end, function(v) change(p, "scale", v / 100) end))
    if not spec.trackerOnly then
        local function icon(key, title)
            local range = T.iconSizes[key]
            return slider(title, range.min, range.max, 1, function() return T.IconSize(p, key) end,
                function(v) change(p, key, v) end)
        end
        row(icon("mainSize", L["Current spell size"]), icon("nextSize", L["Next spell size"]))
    end
    row(move, button(L["Try in game · 10 s"], function()
        api:Hide()
        T.Demo(spec)
    end))
    section(E.layout)
    for _, key in ipairs(T.rowKeys) do
        local function settings() return p.rows and p.rows[key] end
        row(slider(E.rowNames[key] .. " (%)", T.rowScale.min, T.rowScale.max, 5,
            function() return ns.round(T.RowScale(settings()) * 100) end,
            function(v)
                if not editable() then return end
                p.rows = p.rows or {}
                p.rows[key] = p.rows[key] or {}
                change(p.rows[key], "scale", v / 100)
            end),
            button(L["Reattach row"], function()
                local r = settings()
                if r and editable() then
                    r.y, r.dockScale = nil, nil
                    change(r, "x", nil)
                end
            end, function() return not (settings() and settings().x) end))
    end
    if not spec.trackerOnly then
        row(button(L["Reattach effects"], function()
            if not editable() then return end
            p.effectsY, p.dockWidth = nil, nil
            change(p, "effectsX", nil)
        end, function() return p.effectsX == nil end), edit)
    end
    return math.abs(y)
end

E.plugin = {
    label = addon,
    modules = { {
        key = "HUD", title = addon .. " · " .. L["Combat displays"],
        description = L["Choose a theme, adjust the spell icons and move your displays in Unlock Mode."],
        pages = { E.hud, E.effects, E.displays },
        buildPage = buildPage, getHeaderBuilder = header, onPageCacheRestore = updatePreview,
    } },
}
