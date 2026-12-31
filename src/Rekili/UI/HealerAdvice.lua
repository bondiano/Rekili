-- The independent healer cue must work with a friendly target, even on a
-- tracker-only tree. This frame is informational and never handles input.
local _, ns = ...
local F, H = ns.Facade, ns.HealerAdvice
local driver, panel
local function create()
    local f = F.CreateFrame("Frame", nil, UIParent)
    f:SetSize(354, 46)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -202)
    f:EnableMouse(false)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.025, 0.045, 0.075, 0.9)
    for i = 1, 2 do
        local line = f:CreateFontString(nil, "OVERLAY", i == 1 and "GameFontNormal" or "GameFontNormalSmall")
        line:SetPoint("CENTER", 0, i == 1 and 9 or -9)
        line:SetWidth(344)
        line:SetWordWrap(false)
        f[i] = line
    end
    f[2]:SetTextColor(0.85, 0.9, 1)
    return f
end

local function update()
    local title, detail, spell = H.Current()
    if not title then
        if panel then
            panel:Hide()
        end
        return
    end
    panel = panel or create()
    panel[1]:SetText(title)
    panel[1]:SetTextColor(spell and 0.39 or 1, spell and 1 or 0.82, spell and 0.75 or 0.35)
    panel[2]:SetText(detail)
    panel:Show()
end

ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if driver then
        return
    end
    driver = F.CreateFrame("Frame")
    local left = 0
    driver:SetScript("OnUpdate", function(_, dt)
        left = left - dt
        if left <= 0 then
            left = 0.25
            update()
        end
    end)
end)
