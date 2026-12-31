local _, addon = ...
local core = addon.core
if not core then
    return
end
local F, theme = core.Client, core.PlannerTheme
local windows, buttons = {}, {}
local classic, rim = false, nil

-- Keep the optional artwork local to Jasnah. Never replace the display style
-- or adjust the size, anchors or click targets of Rekili controls.
local function stone(parent, edge)
    local f = F.CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetFrameLevel(math.max(0, parent:GetFrameLevel() - 1))
    f:SetBackdrop({
        bgFile = "Interface\\FrameGeneral\\UI-Background-Rock",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
        edgeSize = edge,
        tile = true,
        tileSize = 128,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.35, 0.32, 0.29, 1)
    return f
end

local function paintWindow(f)
    if classic and not f.mageStone then
        local layer = stone(f, 24)
        layer:SetPoint("TOPLEFT", -7, 7)
        layer:SetPoint("BOTTOMRIGHT", 7, -7)
        f.mageStone = layer
    end
    if f.mageStone then
        f.mageStone:SetShown(classic)
        f.RekiliShell:SetShown(not classic)
    end
end
function addon.StyleWindow(f)
    theme.Window(f)
    windows[#windows + 1] = f
    paintWindow(f)
end

local function paintButton(b)
    if classic and not b.mageArt then
        local art = b:CreateTexture(nil, "ARTWORK", nil, -1)
        art:SetAllPoints()
        art:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
        art:SetTexCoord(0, 0.625, 0, 0.6875)
        b.mageArt = art
    end
    if b.mageArt then
        b.mageArt:SetShown(classic)
        if classic then
            if b.rekiliSelected then
                b.mageArt:SetColorTexture(0.68, 0.43, 0.08, 1)
                b.label:SetTextColor(1, 1, 1)
            else
                b.mageArt:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
                b.label:SetTextColor(1, 0.82, 0)
            end
        end
    end
end
function addon.StyleButton(b)
    buttons[#buttons + 1] = b
    paintButton(b)
    return b
end
function addon.MarkButton(b, selected)
    theme.controls.mark(b, selected)
    if classic then
        paintButton(b)
    end
end

function addon.RefreshAppearance()
    if addon.fighting or F.InCombatLockdown() then
        return
    end
    local nextStyle = addon.Character().display.style == "classic"
    if nextStyle ~= classic then
        classic = nextStyle
        for _, frame in ipairs(windows) do
            paintWindow(frame)
        end
        for _, button in ipairs(buttons) do
            theme.controls.mark(button, button.rekiliSelected)
            paintButton(button)
        end
    end
    local d = core.DisplayPool and core.DisplayPool.Primary
    if classic and d and not rim then
        rim = stone(d, 16)
        rim:Hide()
    end
    addon.PaintMageStyle(d)
end

-- The primary frame alone can be smaller than its queue. Use the actual
-- displayed buttons so leftward and vertical queues keep their full size.
function addon.PaintMageStyle(d)
    if not rim or not classic and not rim:IsShown() then
        return
    end
    local left, top, right, bottom
    if classic and d and d.Active and d.Buttons and not d.editModePreview and addon.ByName[core:GetActivePack()] then
        for _, button in ipairs(d.Buttons) do
            if button.recIndex and button.recIndex > 0 and button:IsShown() then
                local x, y = button:GetLeft(), button:GetTop()
                if x and y then
                    left = math.min(left or x, x)
                    top = math.max(top or y, y)
                    right = math.max(right or x, button:GetRight())
                    bottom = math.min(bottom or y, button:GetBottom())
                end
            end
        end
    end
    if not left or not d:GetLeft() then
        rim:Hide()
        return
    end
    local x, y = left - d:GetLeft(), top - d:GetTop()
    local w, h = right - left, top - bottom
    if x ~= rim.x or y ~= rim.y or w ~= rim.w or h ~= rim.h then
        rim.x, rim.y, rim.w, rim.h = x, y, w, h
        rim:SetPoint("TOPLEFT", d, "TOPLEFT", x - 7, y + 7)
        rim:SetSize(w + 14, h + 14)
    end
    rim:Show()
end
