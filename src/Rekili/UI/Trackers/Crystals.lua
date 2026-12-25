-- The crystals on the casting ring mirror observed stacks of one class
-- effect. They never read the forecast or decide whether to light an action.
local _, ns = ...
local T = ns.Trackers
local art = "Interface\\AddOns\\Rekili\\Textures\\"
-- Tracker-only trees use the same class emblem and accent on the resource bar.
-- A single socket signals a binary proc. Other counts come from the catalog.
local styles = {
    ["MAGE:arcane"] = { key = "arcane_blast", color = { 0.76, 0.38, 1 } },
    ["MAGE:fire"] = { key = "heating_up", color = { 1, 0.49, 0.06 } },
    ["MAGE:frost"] = { key = "fingers_of_frost", color = { 0.38, 0.83, 1 } },

    ["PRIEST:discipline"] = { color = { 0.64, 0.83, 1 } },
    ["PRIEST:holy"] = { color = { 1, 0.91, 0.54 } },
    ["PRIEST:shadow"] = { key = "shadow_weaving", color = { 0.65, 0.32, 1 } },

    ["DRUID:balance"] = { key = "eclipse", color = { 0.37, 0.75, 1 } },
    ["DRUID:feral"] = { key = "combo_points", color = { 1, 0.55, 0.13 } },
    ["DRUID:guardian"] = { key = "lacerate", color = { 1, 0.29, 0.14 } },
    ["DRUID:restoration"] = { color = { 0.4, 0.96, 0.39 } },

    ["ROGUE:assassination"] = { key = "combo_points", color = { 0.62, 1, 0.12 } },
    ["ROGUE:combat"] = { key = "combo_points", color = { 1, 0.78, 0.16 } },
    ["ROGUE:subtlety"] = { key = "combo_points", color = { 0.79, 0.4, 1 } },

    ["WARLOCK:affliction"] = { key = "shadow_trance", color = { 0.41, 1, 0.18 } },
    ["WARLOCK:demonology"] = { key = "demonic_brand", color = { 0.79, 0.29, 1 } },
    ["WARLOCK:destruction"] = { key = "decimation", color = { 1, 0.31, 0.06 } },

    ["HUNTER:beast_mastery"] = { key = "quick_shots", color = { 0.69, 0.96, 0.24 } },
    ["HUNTER:marksmanship"] = { key = "sniper_shot", color = { 0.23, 0.93, 0.8 } },
    ["HUNTER:survival"] = { key = "expose_prey", color = { 1, 0.63, 0.19 } },

    ["PALADIN:holy"] = { color = { 1, 0.85, 0.32 } },
    ["PALADIN:protection"] = { key = "holy_shield", color = { 1, 0.74, 0.21 } },
    ["PALADIN:retribution"] = { key = "vengeance", color = { 1, 0.39, 0.64 } },

    ["SHAMAN:elemental"] = { key = "clearcasting", color = { 0.25, 0.72, 1 } },
    ["SHAMAN:enhancement"] = { key = "maelstrom_weapon", color = { 0.24, 0.52, 1 } },
    ["SHAMAN:restoration"] = { color = { 0.2, 0.96, 0.84 } },

    ["WARRIOR:arms"] = { key = "sweeping_strikes", color = { 1, 0.55, 0.24 } },
    ["WARRIOR:fury"] = { key = "flurry", color = { 1, 0.2, 0.12 } },
    ["WARRIOR:protection"] = { key = "shield_block", color = { 0.5, 0.77, 1 } },
}

local function socket(parent)
    local gem = ns.Facade.CreateFrame("Frame", nil, parent)
    gem:EnableMouse(false)
    local mask = gem:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints()
    local facet = gem:CreateTexture(nil, "BACKGROUND")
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
    local flare = gem:CreateTexture(nil, "OVERLAY", nil, 1)
    flare:SetTexture(art .. "MonoCircle2")
    flare:SetBlendMode("ADD")
    flare:SetPoint("CENTER")
    flare:Hide()
    gem.flare = flare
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

-- Preserve the Mage layout through four charges. Five and six use smaller
-- sockets on the same left arc, clear of the binding and the timer.
local function place(gem, main, i, capacity)
    local size = main.diameter
    local offset = i - (capacity + 1) / 2
    gem:ClearAllPoints()
    if main.round then
        local step = math.min(30, 105 / math.max(1, capacity - 1))
        local angle = math.rad(195 + offset * step)
        local diameter = size * 0.225 * step / 30
        gem:SetSize(diameter, diameter)
        gem:SetPoint("CENTER", main, "CENTER", math.cos(angle) * size * 0.45, math.sin(angle) * size * 0.45)
    else
        local step = math.min(0.19, 0.95 / capacity)
        gem:SetSize(size * (step - 0.02), size * (step - 0.02))
        gem:SetPoint("CENTER", main, "LEFT", 1, -offset * size * step)
    end
end

function T.ConfigureCrystals(f)
    local style = styles[f.spec.key]
    local m = f.crystals or create(f)
    f.crystals = m
    m.row, m.count, m.capacity, m.animating = nil, nil, 0, false
    for _, t in ipairs(m.trim) do
        t:SetShown(f.theme == "rekili" and style ~= nil)
    end
    for _, gem in ipairs(m.gems) do
        gem.gainAt = nil
        gem.flare:Hide()
        gem:Hide()
    end
    if not style then
        return
    end
    for i = 1, f.n do
        local r = f.cells[i]
        if r.e.key == style.key and not r.c.hidden then
            m.row, m.capacity = r, r.e.max or 1
            break
        end
    end
    local color = m.row and m.row.c.color or style.color
    local file = art .. f.spec.class
    local size = f.main.diameter
    m.ring:SetSize(size * 1.04, size * 1.04)
    m.silver:SetSize(f.next.diameter * 1.03, f.next.diameter * 1.03)
    m.silver:SetAlpha(0.62)
    m.arc:SetSize(size * 0.84, size * 0.84)
    m.arc:SetVertexColor(unpack(color))
    m.crystal.facet:SetTexture(file)
    m.crystal.tint:SetColorTexture(color[1], color[2], color[3], 0.7)
    m.top:SetSize(f.stripWidth, 6)
    m.bottom:SetSize(f.stripWidth, 6)
    for i = 1, m.capacity do
        local gem = m.gems[i] or socket(f.main)
        m.gems[i] = gem
        place(gem, f.main, i, m.capacity)
        gem.rim:SetDesaturated(f.theme ~= "rekili")
        gem.facet:SetTexture(file)
        gem.tint:SetColorTexture(color[1], color[2], color[3], 0.68)
        gem.flare:SetVertexColor(unpack(color))
        gem:Show()
    end
end

-- Only an observed gain starts a flare. Reuse the panel's clock so idle
-- sockets cost no per-frame callbacks, and a lost stack goes dark instantly.
function T.PaintCrystals(f, now)
    local m = f.crystals
    local row = m.row
    if not row then
        return
    end
    -- Presence alone proves a binary proc. Never guess a hidden stack count.
    local count = row.visible and (m.capacity == 1 and 1 or row.amount) or 0
    count = math.min(count, m.capacity)
    local previous = m.count
    if previous == count and not m.animating then
        return
    end
    local motion = f.settings.motion
    local full = motion == "full"
    local duration = full and 0.48 or 0.30
    m.count, m.animating = count, false
    for i = 1, m.capacity do
        local gem = m.gems[i]
        local lit = i <= count
        if not previous or lit ~= (i <= previous) then
            gem.tint:SetShown(lit)
            local intensity = lit and 1 or 0.22
            gem.facet:SetVertexColor(intensity, intensity, intensity)
            if lit and previous and motion ~= "off" then
                gem.gainAt = now
                gem.flare:Show()
            end
        end
        if gem.gainAt then
            local progress = (now - gem.gainAt) / duration
            if not lit or motion == "off" or progress < 0 or progress >= 1 then
                gem.flare:Hide()
                gem.gainAt = nil
            else
                local size = gem:GetWidth() * (1.1 + (full and 0.8 or 0.25) * progress)
                gem.flare:SetSize(size, size)
                gem.flare:SetAlpha((full and 1 or 0.7) * (1 - progress) ^ 2)
                m.animating = true
            end
        end
    end
end
