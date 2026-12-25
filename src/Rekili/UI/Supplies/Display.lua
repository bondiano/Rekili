-- Share Primary's existing update and visibility across all display styles.
local _, ns = ...
local S, T, F = ns.Supplies, ns.Trackers, ns.Facade

function S.ItemIcon(parent, size)
    local f = F.CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f:EnableMouse(false)
    local mask = f:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints()
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    f.icon:SetAllPoints()
    f.icon:AddMaskTexture(mask)
    f.ring = f:CreateTexture(nil, "OVERLAY")
    f.ring:SetTexture("Interface\\AddOns\\Rekili\\Textures\\GoldRing")
    f.ring:SetAllPoints()
    return f
end

local function create(d)
    local f = S.ItemIcon(d, 40)
    f:SetPoint("RIGHT", d, "LEFT", -10, 0)
    f:SetClampedToScreen(true)
    f.count = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.count:SetPoint("BOTTOMRIGHT", 1, 0)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -2)
    d.supplyHint = f
    return f
end

function S.Tick(d, out, now)
    local f = d.supplyHint
    if not d.Active or d.alpha == 0 or d.editModePreview or d.demoAlpha or Rekili.Pause then
        if f then
            f:Hide()
        end
        return
    end
    if now < (d.supplyNext or 0) and (not f or not f:IsShown() or out.version == d.supplyVersion) then
        return
    end
    d.supplyNext, d.supplyVersion = now + 0.25, out.version
    local item, label, count = S.Advice(T.Current(), now, out)
    if item then
        f = f or create(d)
        if f.texture ~= item.icon then
            f.texture = item.icon
            f.icon:SetTexture(item.icon)
        end
        if f.quantity ~= count then
            f.quantity = count
            f.count:SetText(count)
        end
        if f.reason ~= label then
            f.reason = label
            f.label:SetText(label)
        end
        f:Show()
    elseif f then
        f:Hide()
    end
end
