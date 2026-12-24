-- Share appearance only. Import never adds watched IDs, changes filters or moves a detached row.
local _, ns = ...
local L = ns.L
local T, F, theme = ns.Trackers, ns.Facade, ns.RotationEditorTheme
local ui = theme.controls
local themes, densities = T.themeNames, { detailed = true, raid = true, minimal = true }
local motions = { off = true, subtle = true, full = true }
local limit = 4096

local function valid(n, low, high)
    return type(n) == "number" and n >= low and n <= high
end

local function style(c)
    local data = {}
    if valid(c.x, -100, 100) then data.x = c.x end
    if valid(c.y, -100, 100) then data.y = c.y end
    if valid(c.size, 24, 72) then data.size = c.size end
    if type(c.pinned) == "boolean" then data.pinned = c.pinned end
    local rgb = c.color
    if type(rgb) == "table" and valid(rgb[1], 0, 1) and valid(rgb[2], 0, 1) and valid(rgb[3], 0, 1) then
        data.color = { rgb[1], rgb[2], rgb[3] }
    end
    return data
end

function T.ExportLook(spec, p)
    local data = {
        theme = p.theme or "auto", density = p.density or "detailed", motion = p.motion or "subtle",
        showCost = p.showCost ~= false, scale = p.scale or 1,
        mainSize = T.IconSize(p, "mainSize"), nextSize = T.IconSize(p, "nextSize"),
        rows = {}, effects = {},
    }
    for _, key in ipairs(T.rowKeys) do
        data.rows[key] = T.RowScale(p.rows and p.rows[key])
    end
    for i = 1, #spec.effects + #p.custom do
        local e = T.Effect(spec, p, i)
        local c = style(p.effects[e.key] or {})
        if next(c) then
            c.id = e.id
            data.effects[e.key] = c
        end
    end
    return ns.EncodeLook(data)
end

function T.ImportLook(spec, p, code)
    if type(code) ~= "string" or #code > limit or F.InCombatLockdown() then return false end
    local ok, data = pcall(ns.DecodeLook, code:trim())
    if not ok or type(data) ~= "table" or not themes[data.theme] or not densities[data.density]
        or not motions[data.motion] or type(data.showCost) ~= "boolean" or not valid(data.scale, 0.6, 1.5)
        or not valid(data.mainSize, 40, 112) or not valid(data.nextSize, 32, 96)
        or type(data.rows) ~= "table" or type(data.effects) ~= "table" then
        return false
    end
    for _, key in ipairs(T.rowKeys) do
        if not valid(data.rows[key], 0.5, 2) then return false end
    end
    local updates = {}
    for i = 1, #spec.effects + #p.custom do
        local e = T.Effect(spec, p, i)
        local c = data.effects[e.key]
        if c ~= nil and (type(c) ~= "table" or c.id ~= e.id) then return false end
        local parsed = style(c or {})
        if c then
            for field in pairs(c) do
                if field ~= "id" and parsed[field] == nil then return false end
            end
        end
        updates[e.key] = parsed
    end
    p.theme, p.density, p.motion, p.showCost = data.theme, data.density, data.motion, data.showCost
    p.scale, p.mainSize, p.nextSize = data.scale, data.mainSize, data.nextSize
    p.rows = p.rows or {}
    for _, key in ipairs(T.rowKeys) do
        local row = p.rows[key] or {}
        row.scale = data.rows[key]
        p.rows[key] = row
    end
    for key, v in pairs(updates) do
        local c = p.effects[key] or {}
        c.x, c.y, c.size, c.color, c.pinned = v.x, v.y, v.size, v.color, v.pinned
        p.effects[key] = next(c) and c or nil
    end
    return true
end

local function input(parent, x, y, w, h, maximum)
    local box = ui.place(F.CreateFrame("Frame", nil, parent), x, y, w, h)
    theme.Panel(box, "control")
    local edit = ui.place(F.CreateFrame("EditBox", nil, box), 8, 2, w - 16, h - 4)
    edit:SetFontObject("GameFontHighlight")
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(maximum)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return edit
end

local function build(f, apply)
    local a = F.CreateFrame("Frame", nil, f)
    a:SetFrameLevel(f:GetFrameLevel() + 40)
    a:SetAllPoints()
    a:EnableMouse(true)
    local shade = a:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.72)
    local card = F.CreateFrame("Frame", nil, a)
    card:SetSize(526, 318)
    card:SetPoint("CENTER")
    theme.Panel(card, "base")
    ui.text(card, "title", L["HUD library"], 20, 12, 340, 26)
    a.close = ui.button(card, L["Close"], 412, 12, 94, 26, function() a:Hide() end)
    ui.text(card, "label", L["Save this look"], 20, 51, 166, 29)
    a.name = input(card, 192, 51, 193, 28, 32)
    a.save = ui.button(card, L["Save"], 393, 51, 113, 28, function()
        local key = a.name:GetText():trim()
        if key == "" or key:find("|", 1, true) or a.saved[key] then
            a.status:SetText(L["Choose a new name."])
            return
        end
        a.saved[key] = a.original
        a:Select(key)
        a.name:SetText("")
    end)
    ui.text(card, "label", L["Saved looks"], 20, 89, 166, 28)
    a.list = ui.dropdown(card, 192, 88, 193, function(key) a:Select(key) end)
    a.delete = ui.button(card, L["Remove"], 393, 89, 113, 28, function()
        if a.key and a.confirm == a.key then
            a.saved[a.key] = nil
            a:Select()
        elseif a.key then
            a.confirm = a.key
            a.delete.label:SetText(L["Confirm"])
        end
    end)
    ui.line(card, 20, 131, 486)
    ui.text(card, "label", L["Copy this code or paste a shared look."], 20, 141, 486, 23)
    a.code = input(card, 20, 171, 486, 32, limit + 1)
    a.code:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    a.status = ui.text(card, "small", "", 20, 209, 486, 43)
    a.status:SetWordWrap(true)
    a.apply = ui.button(card, L["Apply appearance"], 270, 264, 236, 32, function()
        if apply(a.code:GetText()) then
            a:Hide()
        else
            a.status:SetText(L["Invalid HUD code. Your settings are unchanged."])
        end
    end)
    ui.mark(a.apply, true)
    ui.button(card, L["Current look"], 20, 264, 196, 32, function() a:Select() end)
    function a:Select(key)
        self.confirm, self.key = nil, key
        self.delete.label:SetText(L["Remove"])
        self.delete:SetEnabled(key ~= nil)
        self.delete:SetAlpha(key and 1 or 0.45)
        local names, order = {}, {}
        for name in pairs(self.saved) do
            names[name] = name
            order[#order + 1] = name
        end
        table.sort(order)
        self.list:SetList(names, order)
        self.list:SetValue(key)
        self.code:SetText(self.saved[key] or self.original)
        self.code:SetCursorPosition(0)
        self.code:HighlightText()
        self.status:SetText(L["Keeps your rotation, custom IDs, visibility, filters and row positions."])
    end
    a:SetScript("OnHide", function()
        a.name:ClearFocus()
        a.code:ClearFocus()
    end)
    return a
end

function T.OpenLooks(f, apply)
    f.library = f.library or build(f, apply)
    local a = f.library
    f.db.looks = f.db.looks or {}
    a.saved = f.db.looks
    a.original = T.ExportLook(f.spec, T.Settings(f.db, f.spec))
    a.name:SetText("")
    a:Show()
    a:Select()
    a.code:SetFocus()
    a.code:HighlightText()
end
