local addon, ns = ...
local Rekili = _G[addon]
local AceGUI = LibStub("AceGUI-3.0")
local K, E, C = ns.UIKit, ns.RotationEditor, ns.RotationConditions
local T = ns.RotationEditorTheme
local L = ns.L
local registry = Rekili.Engine.Registry
local render, renderRows

local function plain(s)
    return (s:gsub("|T.-|t%s*", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|cn[%w_]+:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function displayText(s)
    return (s:gsub("|", "||"))
end

local function sortedKeys(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        local an, bn = plain(map[a]):lower(), plain(map[b]):lower()
        if an == bn then return a < b end
        return an < bn
    end)
    return keys
end

-- Only editor-owned panels carry this surface through the AceGUI pool.
AceGUI:RegisterWidgetType("RekiliRotationPanel", function()
    return K.NewContainer("RekiliRotationPanel", "container", {
        layout = "stack", direction = "row", justify = "start", align = "center", gap = 6, wrap = true,
    }, {
        OnAcquire = function(self) self:KitAcquire() end,
        OnRelease = function(self)
            self:KitRelease()
            T.Panel(self.frame, nil)
        end,
    })
end, 1)

local function group(parent, style, role)
    local w = AceGUI:Create("RekiliRotationPanel")
    if style then w:SetStyle(style) end
    if role then T.Panel(w.frame, role) end
    parent:AddChild(w)
    return w
end

local function tint(fs, color)
    local c = T.colors[color]
    fs:SetTextColor(c[1], c[2], c[3])
end

local function text(parent, label, color, role)
    local w = AceGUI:Create("RekiliKitText")
    w:SetText(label)
    T.Type(w.fs, role or "body")
    tint(w.fs, color or "text")
    w.fs:SetJustifyH("LEFT")
    parent:AddChild(w)
    return w
end

local function button(parent, label, click, disabled, role)
    return T.Button(parent, label, role or "action", click, disabled)
end

local function choice(parent, label, values, order, value, width, changed)
    local w = AceGUI:Create("Dropdown")
    w:SetLabel(label)
    w:SetWidth(width)
    w.width = width -- retain the preferred width while the AceConfig host is first measured
    w:SetList(values, order)
    w:SetValue(value)
    w:SetCallback("OnValueChanged", function(_, _, key) changed(key) end)
    T.Field(w)
    parent:AddChild(w)
    return w
end

local function input(parent, label, value, width, changed)
    local w = AceGUI:Create("EditBox")
    w:SetLabel(label)
    w:SetWidth(width)
    w.width = width -- retain the preferred width while the AceConfig host is first measured
    w:DisableButton(true)
    w:SetText(value)
    w:SetCallback("OnTextChanged", function(_, _, s) changed(s) end)
    T.Field(w)
    parent:AddChild(w)
    return w
end

local function fill(frame, layer, token)
    local t = frame:CreateTexture(nil, layer)
    local c = T.colors[token]
    t:SetColorTexture(c[1], c[2], c[3], 1)
    return t
end

-- Show the spellbook until the list has its first rule.
AceGUI:RegisterWidgetType("RekiliRotationSpellbook", function()
    local w = K.NewWidget("RekiliRotationSpellbook", {}, {
        OnAcquire = function(self) self:KitAcquire() end,
        OnRelease = function(self) self:KitRelease() end,
        Measure = function() return 46 end,
        MinWidth = function() return 46 end,
    })
    local frame = w.frame
    fill(frame, "BACKGROUND", "edge"):SetAllPoints()
    local art = frame:CreateTexture(nil, "ARTWORK")
    art:SetPoint("TOPLEFT", 1, -1)
    art:SetPoint("BOTTOMRIGHT", -1, 1)
    art:SetTexture(ns.MenuIcon("Abilities"))
    art:SetTexCoord(.07, .93, .07, .93)
    return w
end, 1)

local function line(parent)
    local w = AceGUI:Create("RekiliRotationDivider")
    parent:AddChild(w)
end

AceGUI:RegisterWidgetType("RekiliRotationDivider", function()
    local w = K.NewWidget("RekiliRotationDivider", {}, {
        OnAcquire = function(self) self:KitAcquire() end,
        OnRelease = function(self) self:KitRelease() end,
        Measure = function() return 1 end,
    })
    fill(w.frame, "BACKGROUND", "divider"):SetAllPoints()
    return w
end, 1)

local function label(frame, role, color)
    local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    T.Type(fs, role)
    tint(fs, color)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

AceGUI:RegisterWidgetType("RekiliRotationRule", function()
    local w = K.NewWidget("RekiliRotationRule", {}, {
        OnAcquire = function(self) self:KitAcquire() end,
        OnRelease = function(self)
            self:KitRelease()
            self.summary = nil
        end,
        Measure = function() return 52 end,
        SetRule = function(self, index, name, icon, summary, enabled, selected)
            self.summary = summary
            self.rank:SetText(("%02d"):format(index))
            self.title:SetText(name)
            self.caption:SetText(summary)
            self.icon:SetTexture(icon)
            self.icon:SetDesaturated(not enabled)
            tint(self.title, enabled and "text" or "muted")
            tint(self.rank, selected and "teal" or "bronze")
            self.selected:SetShown(selected)
            self.rail:SetShown(selected)
        end,
    }, "Button")
    local f = w.frame
    w.selected = fill(f, "BACKGROUND", "selected")
    w.selected:SetAllPoints()
    local hover = fill(f, "HIGHLIGHT", "hover")
    hover:SetAllPoints()
    hover:SetAlpha(0.45)
    w.rail = fill(f, "ARTWORK", "teal")
    w.rail:SetPoint("TOPLEFT")
    w.rail:SetPoint("BOTTOMLEFT")
    w.rail:SetWidth(3)

    w.rank = label(f, "number", "bronze")
    w.rank:SetPoint("LEFT", 7, 0)
    w.rank:SetWidth(30)
    w.rank:SetJustifyH("CENTER")
    local rim = fill(f, "ARTWORK", "edge")
    rim:SetPoint("LEFT", 43, 0)
    rim:SetSize(36, 36)
    w.icon = f:CreateTexture(nil, "OVERLAY")
    w.icon:SetPoint("TOPLEFT", rim, "TOPLEFT", 1, -1)
    w.icon:SetPoint("BOTTOMRIGHT", rim, "BOTTOMRIGHT", -1, 1)
    w.icon:SetTexCoord(.07, .93, .07, .93)
    w.title = label(f, "body", "text")
    w.title:SetPoint("TOPLEFT", 90, -7)
    w.title:SetPoint("TOPRIGHT", -8, -7)
    w.caption = label(f, "small", "muted")
    w.caption:SetPoint("BOTTOMLEFT", 90, 7)
    w.caption:SetPoint("BOTTOMRIGHT", -8, 7)
    local divider = fill(f, "BORDER", "divider")
    divider:SetPoint("BOTTOMLEFT")
    divider:SetPoint("BOTTOMRIGHT")
    divider:SetHeight(1)
    f:SetScript("OnClick", function() w:Fire("OnClick") end)
    f:SetScript("OnEnter", function()
        if w.summary then
            GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
            GameTooltip:SetText(w.title:GetText())
            GameTooltip:AddLine(w.summary, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip:GetOwner() == f then GameTooltip:Hide() end
    end)
    return w
end, 1)

local function clearDetail(page)
    page.draft, page.check, page.picker, page.confirmRemove, page.error, page.options = nil, nil, nil, nil, nil, nil
end

local function save(page, method, ...)
    method(page.name, ...)
    clearDetail(page)
    render(page)
end

local function abilityPicker(page, parent, accept)
    local actions = page.actions
    local picker
    local bar = group(parent)
    input(bar, L["Find an ability"], "", 155, function(query)
        local matches = {}
        query = query:lower()
        for key, label in pairs(actions) do
            if key:lower():find(query, 1, true) or plain(label):lower():find(query, 1, true) then
                matches[key] = label
            end
        end
        picker:SetList(matches, sortedKeys(matches))
        picker:SetValue(nil)
        picker:SetText(next(matches) and L["Choose an ability"] or L["No matching abilities"])
    end)
    picker = choice(bar, L["Ability"], actions, sortedKeys(actions), nil, 215, accept)
    picker:SetText(L["Choose an ability"])
    button(bar, L["Cancel"], function()
        page.picker = nil
        render(page)
    end)
end

local function startPicker(page, mode)
    page.picker, page.confirmRemove = mode, nil
    render(page)
end

local function conditionDraft(page, entry)
    local raw = entry.criteria or ""
    if page.draft and page.draft.entry == entry and page.draft.saved == raw then return page.draft end
    local parts = C.Read(raw)
    local draft = {
        entry = entry, saved = raw, raw = raw, parts = parts or { op = ">=", value = "1" },
        mode = parts and parts.kind or (raw == "" and "always" or "raw"),
        rawOnly = raw ~= "" and not parts,
    }
    page.draft = draft
    return draft
end

local function subjects(kind, spec, current)
    local values = {}
    if kind == "resource" then
        local registered = registry.Specs()[spec]
        for key in pairs(registered and registered.resources or {}) do
            if type(key) == "string" then
                local name = _G[key:upper()] or key
                values[key .. ".current"] = name
                values[key .. ".pct"] = string.format(L["%s (percent)"], name)
            end
        end
    else
        local labels = registry.AuraList()
        for key in pairs(registry.Auras()) do
            if type(key) == "string" then values[key] = labels[key] or key end
        end
    end
    if current and not values[current] then values[current] = current end
    return values
end

local function conditionForm(page, body, pack, list, index, entry)
    local draft = conditionDraft(page, entry)
    local parts = draft.parts
    local kinds = {
        always = L["Always"], buff = L["Buff stacks"], debuff = L["Debuff stacks"],
        targets = L["Enemy count"], resource = L["Resource"], raw = L["APL expression"],
    }
    local fields
    if not draft.rawOnly then
        fields = group(body)
        choice(fields, L["Condition"], kinds, { "always", "buff", "debuff", "targets", "resource", "raw" },
            draft.mode, 135, function(kind)
                if kind == draft.mode then return end
                if kind == "raw" then
                    if not draft.rawEdited then
                        draft.raw = draft.mode == "always" and "" or C.Build(parts) or draft.saved
                    end
                elseif kind ~= "always" and kind ~= parts.kind then
                    parts.kind, parts.key = kind, kind == "targets" and "active_enemies" or nil
                end
                draft.mode, page.error = kind, nil
                render(page)
            end)
        if draft.mode ~= "always" and draft.mode ~= "raw" and draft.mode ~= "targets" then
            local options = subjects(draft.mode, pack.spec, parts.key)
            choice(fields, draft.mode == "resource" and L["Resource"] or L["Aura"], options,
                sortedKeys(options), parts.key, 165, function(key) parts.key = key end)
        end
    end

    if draft.mode == "raw" then
        -- The rule list already scrolls. Only nest a scrolling editor for expressions with line breaks.
        local box = AceGUI:Create(draft.raw:find("[\r\n]") and "MultiLineEditBox" or "EditBox")
        box:SetLabel(L["APL expression"])
        box:DisableButton(true)
        box:SetText(draft.raw)
        box:SetCallback("OnTextChanged", function(_, _, raw) draft.raw, draft.rawEdited = raw, true end)
        T.Field(box)
        body:AddChild(box)
        button(group(body), L["Apply condition"], function()
            local raw = box:GetText()
            AceGUI:ClearFocus()
            save(page, E.SetCriteria, list, index, raw)
        end)
    elseif draft.mode ~= "always" then
        local ops = { ["="] = "=", [">="] = ">=", ["<="] = "<=", [">"] = ">", ["<"] = "<" }
        choice(fields, L["Comparison"], ops, { "=", ">=", "<=", ">", "<" }, parts.op, 91,
            function(op) parts.op = op end)
        input(fields, L["Value"], tostring(parts.value), 66, function(value) parts.value = value end)
        button(fields, L["Apply condition"], function()
            local value, err = C.Build(parts)
            if value then
                save(page, E.SetCriteria, list, index, value)
            else
                page.error = err
                render(page)
            end
        end)
    elseif draft.saved ~= "" then
        button(body, L["Clear condition"], function() save(page, E.SetCriteria, list, index, "") end)
    end
    if page.error then text(body, page.error, "alert") end
    local previous = E.Original(entry)
    if previous ~= nil and previous ~= (entry.criteria or "") then
        local undo = group(body)
        text(undo, string.format(L["Original condition: %s"], displayText(C.Describe(previous))), "muted", "small")
        button(undo, L["Restore original condition"], function() save(page, E.ResetCriteria, list, index) end, false, "quiet")
    end
end

-- A separate disclosure keeps the check quieter than a rule command. The chevron
-- follows the expanded state, including in fonts without disclosure glyphs.
AceGUI:RegisterWidgetType("RekiliRotationDisclosure", function()
    local w = K.NewWidget("RekiliRotationDisclosure", {}, {
        OnAcquire = function(self) self:KitAcquire() end,
        OnRelease = function(self) self:KitRelease() end,
        Measure = function() return 26 end,
        SetOpen = function(self, open)
            self.raw = open and L["Hide check"] or L["Check condition"]
            self.label:SetText(self.raw)
            for i, pixel in ipairs(self.arrow) do
                local length = 10 - 2 * i
                pixel:ClearAllPoints()
                if open then
                    pixel:SetSize(length, 2)
                    pixel:SetPoint("LEFT", self.frame, "LEFT", 3 + i, 4 - 2 * i)
                else
                    pixel:SetSize(2, length)
                    pixel:SetPoint("LEFT", self.frame, "LEFT", 2 + 2 * i, 0)
                end
            end
        end,
    }, "Button")
    w.label = label(w.frame, "label", "muted")
    w.label:SetPoint("LEFT", 21, 0)
    w.label:SetPoint("RIGHT", -4, 0)
    w.arrow = {}
    for i = 1, 4 do
        w.arrow[i] = fill(w.frame, "ARTWORK", "teal")
    end
    w.frame:SetScript("OnEnter", function() tint(w.label, "teal") end)
    w.frame:SetScript("OnLeave", function() tint(w.label, "muted") end)
    w.frame:SetScript("OnClick", function() w:Fire("OnClick") end)
    return w
end, 1)

local function ruleCheck(page, body, list, index, entry)
    line(body)
    local toggle = AceGUI:Create("RekiliRotationDisclosure")
    toggle:SetOpen(page.check ~= nil)
    toggle:SetCallback("OnClick", function()
        if page.check then page.check = nil else page.check = C.Check(page.name, list, index) end
        render(page)
    end)
    body:AddChild(toggle)
    if not page.check then return end
    text(body, displayText(page.check))
    local parts = C.Read(entry.criteria)
    if parts then
        local fields = group(body)
        local result
        local function update(value)
            local _, message = C.Example(E.Rows(page.name, list), index, value)
            result:SetText(displayText(message))
        end
        input(fields, L["Example value"], parts.value, 120, update)
        result = text(body, "", "muted", "small")
        update(parts.value)
    end
end

local function ruleDetail(page, parent, pack, list, index, entry)
    local body = group(parent, { direction = "column", align = "stretch", padding = {8, 14, 4, 14}, gap = 4 }, "card")
    if pack.builtIn then
        if entry.criteria and entry.criteria ~= "" then
            text(body, displayText(entry.criteria), "muted", "small")
        end
        local bar = group(body)
        button(bar, L["Edit a copy"], function() E.Copy(page.name) end, false, "action")
    else
        conditionForm(page, body, pack, list, index, entry)
        local bar = group(body)
        local enabled = AceGUI:Create("CheckBox")
        enabled:SetWidth(90)
        enabled.width = 90
        enabled:SetLabel(L["Enabled"])
        enabled:SetValue(entry.enabled)
        enabled:SetCallback("OnValueChanged", function(_, _, on)
            save(page, E.SetEnabled, list, index, on)
        end)
        T.Field(enabled)
        bar:AddChild(enabled)
        button(bar, L["Insert above"], function() startPicker(page, "before") end)
        button(bar, L["Move up"], function() save(page, E.Move, list, index, -1) end, index == 1, "quiet")
        button(bar, L["Move down"], function() save(page, E.Move, list, index, 1) end,
            index == #E.Rows(page.name, list), "quiet")
        button(bar, L["Rule options"], function()
            page.options = not page.options
            page.confirmRemove = nil
            render(page)
        end, false, "quiet")
        if page.options then
            local options = group(body)
            button(options, L["Change ability"], function() startPicker(page, "replace") end)
            button(options, L["Advanced entry options"], function() E.Advanced(page.name, list, index) end)
            button(options, L["Remove rule"], function()
                page.confirmRemove = true
                render(page)
            end, false, "danger")
        end
        if page.picker == "before" or page.picker == "replace" then
            local mode = page.picker
            abilityPicker(page, body, function(key)
                save(page, mode == "before" and E.Insert or E.SetAction, list, index, key)
            end)
        end
        if page.confirmRemove then
            local confirm = group(body)
            text(confirm, L["Remove this rule?"])
            button(confirm, L["Remove"], function() save(page, E.Remove, list, index) end, false, "danger")
            button(confirm, L["Cancel"], function()
                page.confirmRemove = nil
                render(page)
            end)
        end
    end
    ruleCheck(page, body, list, index, entry)
end

-- AceConfig finishes arranging its scroll container on the next frame after selecting a tab.
local function revealSelection(page)
    local name, row = page.name, page.selectedRule
    if not row then return end
    C_Timer.After(0, function()
        if page.name ~= name or page.selectedRule ~= row or not row.frame:IsShown() then return end
        local host = page.parent
        while host and host.type ~= "ScrollFrame" do host = host.parent end
        if not host or not host.scrollBarShown then return end
        local viewport, y = host.scrollframe, row.frame:GetTop()
        if not y or not viewport:GetTop() or not viewport:GetBottom() then return end
        if y > viewport:GetTop() or y < viewport:GetBottom() + row.frame:GetHeight() then
            local range = host.content:GetHeight() - viewport:GetHeight()
            if range > 0 then
                local offset = host.content:GetTop() - y - 45
                host.scrollbar:SetValue(math.max(0, math.min(1000, 1000 * offset / range)))
            end
        end
    end)
end

local function showRow(page, pack, list, index, entry, selected, title, icon, summary)
    local w = AceGUI:Create("RekiliRotationRule")
    w:SetRule(index, title, icon, summary, entry.enabled, selected)
    w:SetCallback("OnClick", function()
        local searched = page.query ~= ""
        clearDetail(page)
        page.closed = selected and not searched and entry or nil
        page.query = ""
        E.Select(page.name, list, index)
        render(page)
        if searched then revealSelection(page) end
    end)
    page.results:AddChild(w)
    if selected then
        page.selectedRule = w
        ruleDetail(page, page.results, pack, list, index, entry)
    end
end

function renderRows(page)
    local area = page.results
    local pack, list, selected = E.Context(page.name)
    page.selectedRule = nil
    area:PauseLayout()
    area:ReleaseChildren()
    local query, count = page.query:lower(), 0
    local lists = query ~= "" and page.listOrder or { list }
    for _, key in ipairs(lists) do
        local header
        for index, entry in ipairs(E.Rows(page.name, key)) do
            local action = entry.action or ""
            local title = page.actions[action]
            local name = title and plain(title)
            if not name or name == "[Unknown]" or name == "[" .. (_G.UNKNOWN or "Unknown") .. "]" then
                local label = action ~= "" and action:gsub("_", " "):gsub("^%l", string.upper) or L["Unassigned"]
                title = (title and title:match("^(|T.-|t)") or "|T134400:0|t") .. " " .. displayText(label)
            end
            local icon = title:match("|T([^:|]+)")
            icon = tonumber(icon) or icon or ns.MenuIcon("Editor")
            title = plain(title)
            local detail = entry.list_name or entry.var_name or entry.window_name
            if detail then title = title .. " · " .. displayText(detail) end
            local summary = C.Describe(entry.criteria or "")
            local match = query == "" or
                (key .. " " .. action .. " " .. plain(title) .. " " .. summary .. " " .. (entry.criteria or "")):lower():find(query, 1, true)
            if match then
                if query ~= "" and not header then
                    text(area, displayText(key), "bronze")
                    header = true
                end
                if not entry.enabled then title = string.format(L["%s (disabled)"], title) end
                showRow(page, pack, key, index, entry, key == list and index == selected and page.closed ~= entry,
                    title, icon, displayText(summary))
                count = count + 1
            end
        end
    end
    if query ~= "" then
        if count == 0 then text(area, L["No matching rules"], "muted", "small") end
    elseif not pack.builtIn then
        local add = group(area, { direction = "column", align = "stretch", padding = count == 0 and 24 or 8, gap = 6 })
        if count == 0 then
            local welcome = group(add, { gap = 12 })
            welcome:AddChild(AceGUI:Create("RekiliRotationSpellbook"))
            local copy = group(welcome, { direction = "column", align = "stretch", gap = 3, grow = 1 })
            text(copy, L["No rules yet"], "text", "title")
            text(copy, L["Choose the ability to use when no higher rule applies."], "muted", "body")
        end
        if page.picker == "append" then
            abilityPicker(page, add, function(key) save(page, E.Insert, list, nil, key) end)
        else
            local toolbar = group(add)
            button(toolbar, count == 0 and L["Add base ability"] or L["Add rule at end"], function()
                startPicker(page, "append")
            end, false, count == 0 and "primary" or "action")
        end
    elseif count == 0 then
        text(area, L["No rules in this list"], "muted", "small")
    end
    area:ResumeLayout()
    K.RequestLayout(area)
end

function render(page)
    local pack, list = E.Context(page.name)
    page:PauseLayout()
    page:ReleaseChildren()
    if pack then
        page.actions = E.Actions()
        local count = #E.Rows(page.name, list)
        local lists, hasRules = {}, count > 0
        for key in pairs(pack.lists) do
            lists[key] = displayText(key)
            hasRules = hasRules or #E.Rows(page.name, key) > 0
        end
        local registered = registry.Specs()[pack.spec]
        local context = (registered and registered.name or "") .. "  ·  " .. L["Rules: %d"]:format(count)
        local heading = group(page, { justify = "between", align = "center", gap = 8 })
        local info = group(heading, { direction = "column", align = "stretch", gap = 2, grow = 1 })
        text(info, displayText(registry.PackLabel(page.name)), "bronze", "hero")
        text(info, displayText(context), "muted", "small")
        local commands = group(heading, { wrap = false, gap = 4 })
        local spec = Rekili.DB.profile.specs[pack.spec]
        local active = spec and spec.package == page.name
        if not pack.builtIn then
            if hasRules or active then
                button(commands, active and L["Active"] or L["Activate"], function()
                    E.Activate(page.name)
                    render(page)
                end, active, "primary")
            end
        end
        if pack.builtIn or hasRules then
            button(commands, L["Edit a copy"], function() E.Copy(page.name) end, false, pack.builtIn and "primary" or "quiet")
            button(commands, L["Start from scratch"], function() E.New(page.name) end, false, "quiet")
        end
        line(page)
        page.listOrder = sortedKeys(lists)
        local filters = group(page)
        choice(filters, L["Action List"], lists, page.listOrder, list, 160, function(key)
            clearDetail(page)
            page.closed, page.query = nil, ""
            E.Select(page.name, key, nil)
            render(page)
        end)
        input(filters, L["Search rules"], page.query, 190, function(query)
            page.query = query
            renderRows(page)
        end)
        page.results = group(page, { direction = "column", align = "stretch", gap = 0, padding = 1 }, "work")
        renderRows(page)
    end
    page:ResumeLayout()
    K.RequestLayout(page)
end

AceGUI:RegisterWidgetType("RekiliRotationEditor", function()
    return K.NewContainer("RekiliRotationEditor", "container", { layout = "stack", gap = 10, padding = 14 }, {
        OnAcquire = function(self)
            self:KitAcquire()
            T.Panel(self.frame, "base")
            self.query = ""
        end,
        OnRelease = function(self)
            self:KitRelease()
            clearDetail(self)
            self.name, self.query, self.closed, self.results, self.actions, self.listOrder = nil, nil, nil, nil, nil, nil
        end,
        SetText = function() end,
        SetFontObject = function() end,
        SetCustomData = function(self, name)
            if self.name ~= name then
                clearDetail(self)
                self.closed, self.query = nil, ""
            end
            self.name = name
            render(self)
            revealSelection(self)
        end,
    })
end, 1)
