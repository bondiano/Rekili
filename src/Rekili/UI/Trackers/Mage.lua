-- The crystals on the casting ring mirror observed stacks of one class
-- effect. They never read the forecast or decide whether to light an action.
local _, ns = ...
local T = ns.Trackers
local art = "Interface\\AddOns\\Rekili\\Textures\\"
local schools = {
    arcane = { key = "arcane_blast", color = { 0.76, 0.38, 1 } },
    fire = { key = "heating_up", color = { 1, 0.49, 0.06 } },
    frost = { key = "fingers_of_frost", color = { 0.38, 0.83, 1 } },
}

local function socket(parent)
    local gem = ns.Facade.CreateFrame("Frame", nil, parent)
    gem:EnableMouse(false)
    local mask = gem:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints()
    local facet = gem:CreateTexture(nil, "BACKGROUND")
    facet:SetTexture(art .. "MAGE")
    facet:SetTexCoord(0.20, 0.80, 0.14, 0.86)
    facet:SetDesaturated(true)
    facet:SetAllPoints()
    facet:AddMaskTexture(mask)
    gem.facet = facet
    local tint = gem:CreateTexture(nil, "ARTWORK")
    tint:SetAllPoints()
    tint:AddMaskTexture(mask)
    tint:SetBlendMode("ADD")
    gem.tint = tint
    local rim = gem:CreateTexture(nil, "OVERLAY")
    rim:SetTexture(art .. "GoldRing")
    rim:SetAllPoints()
    gem.rim = rim
    return gem
end

local function create(f)
    local m = { gems = {}, trim = {} }
    local function ornament(parent, file, level)
        local t = parent:CreateTexture(nil, "OVERLAY", nil, level)
        t:SetTexture(art .. file)
        m.trim[#m.trim + 1] = t
        return t
    end
    m.ring = ornament(f.main, "GoldRing", 2)
    m.ring:SetPoint("CENTER")
    m.arc = ornament(f.main, "MonoCircle2", 3)
    m.arc:SetPoint("CENTER")
    m.arc:SetBlendMode("ADD")
    m.silver = ornament(f.next, "GoldRing", 2)
    m.silver:SetPoint("CENTER")
    m.silver:SetDesaturated(true)
    for i = 1, 4 do
        m.gems[i] = socket(f.main)
    end
    local bar = f.resource
    m.top = ornament(bar, "GoldFrame", 0)
    m.top:SetTexCoord(0.2, 0.8, 0, 0.19)
    m.top:SetPoint("CENTER", bar, "TOP")
    m.bottom = ornament(bar, "GoldFrame", 0)
    m.bottom:SetTexCoord(0.2, 0.8, 0.81, 1)
    m.bottom:SetPoint("CENTER", bar, "BOTTOM")
    m.crystal = socket(bar)
    m.crystal:SetSize(19, 19)
    m.crystal:SetPoint("CENTER", bar, "LEFT", 3, 0)
    m.trim[#m.trim + 1] = m.crystal
    return m
end

function T.ConfigureMage(f)
    local school = f.spec.class == "MAGE" and schools[f.spec.spec]
    if not school and not f.mage then
        return
    end
    local m = f.mage or create(f)
    f.mage = m
    m.row, m.count = nil, nil
    for _, t in ipairs(m.trim) do
        t:SetShown(f.theme == "rekili" and not not school)
    end
    for _, gem in ipairs(m.gems) do
        gem:Hide()
    end
    if not school then
        return
    end
    for i = 1, f.n do
        local r = f.cells[i]
        if r.e.key == school.key and not r.c.hidden then
            m.row = r
            break
        end
    end
    local color = m.row and m.row.c.color or school.color
    local size = f.main.diameter
    m.ring:SetSize(size * 1.04, size * 1.04)
    m.silver:SetSize(f.next.diameter * 1.03, f.next.diameter * 1.03)
    m.silver:SetAlpha(0.62)
    m.arc:SetSize(size * 0.84, size * 0.84)
    m.arc:SetVertexColor(unpack(color))
    m.crystal.tint:SetColorTexture(color[1], color[2], color[3], 0.7)
    m.top:SetSize(f.stripWidth, 6)
    m.bottom:SetSize(f.stripWidth, 6)
    if m.row then
        for i = 1, m.row.e.max do
            local gem = m.gems[i]
            gem:ClearAllPoints()
            gem.rim:SetDesaturated(f.theme ~= "rekili")
            local offset = i - (m.row.e.max + 1) / 2
            if f.main.round then
                local angle = math.rad(195 + offset * 30)
                gem:SetSize(size * 0.225, size * 0.225)
                gem:SetPoint("CENTER", f.main, "CENTER", math.cos(angle) * size * 0.45, math.sin(angle) * size * 0.45)
            else
                gem:SetSize(size * 0.17, size * 0.17)
                gem:SetPoint("CENTER", f.main, "LEFT", 1, -offset * size * 0.19)
            end
            gem.tint:SetColorTexture(color[1], color[2], color[3], 0.68)
            gem:Show()
        end
    end
end

function T.PaintMage(f)
    local m = f.mage
    if not m or not m.row then
        return
    end
    local count = m.row.visible and m.row.amount or 0
    if m.count == count then
        return
    end
    m.count = count
    for i = 1, m.row.e.max do
        local gem = m.gems[i]
        gem.tint:SetShown(i <= count)
        local intensity = i <= count and 1 or 0.22
        gem.facet:SetVertexColor(intensity, intensity, intensity)
    end
end
