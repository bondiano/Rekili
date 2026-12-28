-- A pinned view of the current player's preparations. It stays up when the
-- planner closes and doesn't depend on a target, Primary or the Potions toggle.
local _, ns = ...
local S, F = ns.Supplies, ns.Facade
local L = ns.L
local theme, tips = ns.RotationEditorTheme, ns.UI.Tooltips
local ink = theme.colors
local columns, pitch, height, gripWidth = 8, 48, 50, 16
local panel
local labels = {
    active = L["In effect"],
    covered = L["Other buff"],
    eating = L["Eating"],
    missing = L["Missing"],
    unknown = L["Unknown"],
}

local function newCell(f, index)
    local cell = S.ItemIcon(f, 32)
    local col, row = (index - 1) % columns, math.floor((index - 1) / columns)
    cell:SetPoint("TOP", f, "TOPLEFT", gripWidth + (col + 0.5) * pitch, -5 - row * height)
    tips.Attach(cell)
    cell:SetMouseClickEnabled(false)
    cell:SetMouseMotionEnabled(true)
    cell.ring:SetDesaturated(true)
    cell.clock = theme.Type(cell:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), "number")
    cell.clock:SetPoint("TOP", cell, "BOTTOM", 0, -1)
    cell.cross = cell:CreateTexture(nil, "OVERLAY")
    cell.cross:SetTexture("Interface\\AddOns\\Rekili\\Textures\\RedX")
    cell.cross:SetSize(14, 14)
    cell.cross:SetPoint("TOP", cell, "BOTTOM", 0, -1)
    f.cells[index] = cell
    return cell
end

local function paint(cell, item, state, seconds)
    local missing, unknown, eating = state == "missing", state == "unknown", state == "eating"
    local warn = seconds and seconds <= 60
    local color = missing and ink.alert or unknown and ink.muted or (eating or warn) and ink.advanced or ink.success
    if cell.item ~= item or cell.state ~= state then
        cell.item, cell.state = item, state
        cell.icon:SetTexture(item.icon)
        cell.icon:SetDesaturated(missing or unknown)
        cell.cross:SetShown(missing)
        tips.Bind(cell, nil, item.id, S.Name(item), nil, nil, nil, labels[state])
    end
    if cell.color ~= color then
        cell.color = color
        theme.Vertex(cell.ring, color)
        theme.TextColor(cell.clock, color == ink.success and ink.text or color)
    end
    local text = missing and "" or unknown and "?" or eating and "..." or seconds and S.Duration(seconds) or "+"
    if cell.text ~= text then
        cell.text = text
        cell.clock:SetText(text)
    end
end

local function update(f)
    local spec = ns.Trackers.Current()
    local plan = spec and S.Plan(spec.key, Rekili.Engine.Output.status.packName)
    local db = Rekili.DB.profile.supplies
    if f.plan ~= plan or f.spec ~= spec or f.db ~= db or f.hours ~= db.hours then
        f.plan, f.spec, f.db, f.hours = plan, spec, db, db.hours
        table.wipe(f.seen)
    end
    local n = 0
    if plan then
        local now, level = F.GetTime(), F.UnitLevel("player")
        if F.issecretvalue(level) then
            level = nil
        end
        for _, family in ipairs(plan) do
            if S.Goal(db, spec.key, family) > 0 then
                local item, state, seconds = S.BuffState(family, now, level, f.seen[family])
                if item then
                    -- Keep the slot after the last optional bottle wears off.
                    if family.bagOnly and state == "active" then
                        f.seen[family] = item
                    end
                    n = n + 1
                    local cell = f.cells[n] or newCell(f, n)
                    paint(cell, item, state, seconds)
                    if n > f.count then
                        cell:Show()
                    end
                end
            else
                f.seen[family] = nil
            end
        end
    end
    if n ~= f.count then
        for i = n + 1, f.count do
            f.cells[i]:Hide()
        end
        f.count = n
        f:SetSize(gripWidth + math.min(n, columns) * pitch + 3, math.ceil(n / columns) * height + 5)
        theme.Panel(f, n > 0 and "base" or nil)
        f.grip:SetShown(n > 0)
    end
end

local function anchor(f, db)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOP", db.buffX or -286, db.buffY or -12)
end

local function stopDrag(f)
    if f.moving then
        f:StopMovingOrSizing()
        f.moving = nil
        local db = Rekili.DB.profile.supplies
        db.buffX, db.buffY = f:GetLeft() - UIParent:GetWidth() / 2, f:GetTop() - UIParent:GetHeight()
        anchor(f, db)
    end
end

local function build()
    local f = F.CreateFrame("Frame", "RekiliBuffPanel", UIParent)
    f.cells, f.seen, f.count = {}, {}, 0
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    local grip = F.CreateFrame("Button", nil, f)
    f.grip = grip
    grip:Hide()
    grip:SetPoint("TOPLEFT", 1, -1)
    grip:SetPoint("BOTTOMLEFT", 1, 1)
    grip:SetWidth(gripWidth)
    theme.controls.highlight(grip)
    for i = -1, 1 do
        local bar = grip:CreateTexture(nil, "ARTWORK")
        bar:SetPoint("CENTER", 0, i * 4)
        bar:SetSize(8, 2)
        theme.Texture(bar, ink.bronze)
    end
    theme.controls.tip(grip, L["Drag to move. Click to open the raid checklist."])
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function()
        if not F.InCombatLockdown() then
            f:StartMoving()
            f.moving = true
        end
    end)
    grip:SetScript("OnDragStop", function()
        stopDrag(f)
    end)
    grip:SetScript("OnClick", function()
        if not F.InCombatLockdown() then
            S.Open("raid")
        end
    end)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function(_, event)
        stopDrag(f)
        grip:SetMouseClickEnabled(event == "PLAYER_REGEN_ENABLED")
    end)
    f:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed >= 0.5 then
            self.elapsed = 0
            update(self)
        end
    end)
    return f
end

local function sync()
    local profile = Rekili.DB.profile
    local db = profile.supplies
    if panel and panel.moving and (panel.db ~= db or not db.buffPanel or not profile.enabled) then
        panel:StopMovingOrSizing()
        panel.moving = nil
    end
    if not profile.enabled or not db.buffPanel then
        if panel then
            panel:Hide()
            panel.plan = nil
        end
        return
    end
    panel = panel or build()
    if not panel.moving then
        anchor(panel, db)
    end
    panel.grip:SetMouseClickEnabled(not F.InCombatLockdown())
    panel.elapsed = 0
    update(panel)
    panel:Show()
end

function S.BuffPanelCommand(arg)
    local db = Rekili.DB.profile.supplies
    if arg == "reset" then
        db.buffX, db.buffY, db.buffPanel = nil, nil, true
    elseif arg == "on" or arg == "off" then
        db.buffPanel = arg == "on"
    elseif not arg then
        db.buffPanel = not db.buffPanel
    else
        Rekili:Print(L["/rek buffs [on|off|reset]"])
        return
    end
    Rekili:UpdateDisplayVisibility()
end

hooksecurefunc(Rekili, "UpdateDisplayVisibility", sync)
