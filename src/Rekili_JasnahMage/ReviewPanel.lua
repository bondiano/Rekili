local _, addon = ...
local L = addon.L

local WIDTH, TRACK, LIFETIME = 442, 152, 22
local white, dim = { 0.95, 0.94, 0.9 }, { 0.71, 0.73, 0.79 }
local gold, blue, green = { 1, 0.77, 0.33 }, { 0.44, 0.84, 1 }, { 0.48, 0.89, 0.65 }
local violet, line = { 0.74, 0.58, 1 }, { 0.24, 0.26, 0.33 }
local function box(parent, x, y, w, h, color, layer)
    local texture = parent:CreateTexture(nil, layer or "ARTWORK")
    texture:SetPoint("TOPLEFT", x, -y)
    texture:SetSize(w, h)
    texture:SetColorTexture(unpack(color))
    return texture
end

local function label(parent, x, y, width, size, color, right)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local font = text:GetFont()
    if font then
        text:SetFont(font, size)
    end
    text:SetJustifyH(right and "RIGHT" or "LEFT")
    text:SetJustifyV("TOP")
    text:SetWidth(width)
    text:SetPoint("TOPLEFT", x, -y)
    text:SetTextColor(unpack(color))
    return text
end

local function icon(parent, x, y, size, texture)
    local image = parent:CreateTexture(nil, "ARTWORK")
    image:SetPoint("TOPLEFT", x, -y)
    image:SetSize(size, size)
    image:SetTexture(texture)
    image:SetTexCoord(0.06, 0.94, 0.06, 0.94)
end

local function number(n)
    local s = tostring(math.floor(n + 0.5))
    return (s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
end

-- One shared time scale for all three rows. Marks are recycled on subsequent
-- encounters. The totals remain readable when multiple marks overlap.
local function timeline(panel, y, title, texture, color)
    local row = { marks = {} }
    icon(panel, 17, y, 20, texture)
    row.title = label(panel, 46, y + 3, 106, 13, white)
    row.title:SetText(title)
    box(panel, 154, y + 8, TRACK, 4, line, "BORDER")
    row.value = label(panel, 312, y + 3, WIDTH - 329, 13, white, true)
    function row:Draw(entries, duration, value, early)
        self.value:SetText(value)
        self.value:SetTextColor(unpack(early and gold or white))
        for i, entry in ipairs(entries) do
            local missile = type(entry) == "table"
            local at = missile and entry.at or entry
            local tint = missile and entry.left > 0 and gold or color
            local mark = self.marks[i] or panel:CreateTexture(nil, "ARTWORK")
            self.marks[i] = mark
            mark:ClearAllPoints()
            mark:SetPoint(
                "TOPLEFT",
                panel,
                "TOPLEFT",
                154 + math.min(1, at / math.max(duration, 1)) * (TRACK - 4),
                -y - 4
            )
            mark:SetSize(4, 12)
            mark:SetColorTexture(unpack(tint))
            mark:Show()
        end
        for i = #entries + 1, #self.marks do
            self.marks[i]:Hide()
        end
    end
    return row
end

local function times(list)
    if #list <= 3 then
        return addon.Times(list)
    end
    return string.format("×%d", #list)
end

local function details(pull, tips)
    local lines = {}
    for i = 3, #tips do
        lines[#lines + 1] = addon.Clock(tips[i].at) .. "   " .. tips[i].text
    end
    lines[#lines + 1] =
        string.format("%s   %d     ·     %s   %s", L.spells, #pull.attacks, L.dead, addon.Clock(pull.dead))
    for _, key in ipairs(addon.reviewKeys) do
        if #pull[key] > 0 then
            lines[#lines + 1] = addon.reviewNames[key] .. "   " .. addon.Times(pull[key])
        end
    end
    local stops = {}
    for _, stop in ipairs(pull.missiles) do
        if stop.left > 0 and #stops < 6 then
            stops[#stops + 1] = addon.Clock(stop.at) .. " (−" .. stop.left .. ")"
        end
    end
    if #stops > 0 then
        local more = pull.early + pull.close > #stops and " …" or ""
        lines[#lines + 1] = L.stops .. "   " .. table.concat(stops, ", ") .. more
        lines[#lines + 1] = L.timers
    end
    return table.concat(lines, "\n")
end

function addon.CreateReviewPanel(client)
    local panel = client.CreateFrame("Frame", "RekiliJasnahBossReview", UIParent)
    panel:Hide()
    panel:SetFrameStrata("HIGH")
    panel:SetPoint("TOP", UIParent, "TOP", math.min(250, UIParent:GetWidth() / 4), -100)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)

    local border = panel:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.29, 0.33, 0.41, 1)
    local fill = panel:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.065, 0.073, 0.1, 1)
    box(panel, 1, 1, WIDTH - 2, 65, { 0.1, 0.12, 0.17 }, "BORDER")
    box(panel, 1, 1, WIDTH - 2, 2, blue)
    icon(panel, 15, 14, 40, "Interface\\AddOns\\Rekili\\Textures\\JasnahMage")
    local boss = label(panel, 64, 13, 196, 16, gold)
    local outcome = label(panel, 64, 38, 196, 12, dim)
    local dps = label(panel, 262, 10, 141, 21, blue, true)
    local damage = label(panel, 249, 38, 154, 12, dim, true)
    local close = client.CreateFrame("Button", nil, panel)
    close:SetSize(32, 32)
    close:SetPoint("TOPRIGHT", -3, -4)
    local cross = label(close, 6, 4, 22, 21, dim)
    cross:SetText("×")
    close:SetScript("OnClick", function()
        panel:Hide()
    end)
    close:SetScript("OnEnter", function()
        cross:SetTextColor(unpack(gold))
    end)
    close:SetScript("OnLeave", function()
        cross:SetTextColor(unpack(dim))
    end)

    local power = timeline(panel, 79, "Arcane Power", "Interface\\Icons\\Spell_Nature_Lightning", violet)
    local gems = timeline(panel, 107, L.gem, "Interface\\Icons\\INV_Misc_Gem_Ruby_01", blue)
    local missiles = timeline(panel, 135, L.rockets, "Interface\\Icons\\Spell_Nature_StarFall", green)
    box(panel, 16, 167, WIDTH - 32, 1, line)
    label(panel, 17, 179, WIDTH - 34, 14, gold):SetText(L.next)
    local messages = {}
    for i = 1, 2 do
        messages[i] = { stamp = label(panel, 17, 0, 40, 13, gold), text = label(panel, 66, 0, WIDTH - 83, 13, white) }
    end
    local extra = label(panel, 17, 0, WIDTH - 34, 12, dim)
    extra:SetSpacing(3)
    local footer = client.CreateFrame("Button", nil, panel)
    footer:SetSize(122, 28)
    footer:SetPoint("BOTTOMLEFT", 11, 5)
    local more = label(footer, 6, 7, 114, 13, blue)
    local plan = client.CreateFrame("Button", nil, panel)
    panel.close, panel.details, panel.plan = close, footer, plan
    plan:SetSize(120, 28)
    plan:SetPoint("BOTTOM", 0, 5)
    label(plan, 4, 7, 112, 13, blue):SetText(addon.Text("Boss strategy", "План на босса"))
    plan:SetScript("OnClick", function()
        panel:Hide()
        addon.core:OpenMageBoss()
    end)
    local recall = label(panel, 0, 0, 148, 12, dim, true)
    recall:ClearAllPoints()
    recall:SetPoint("BOTTOMRIGHT", -17, 12)
    recall:SetText("/jasnah boss") -- l10n: verbatim
    local remaining = panel:CreateTexture(nil, "ARTWORK")
    remaining:SetPoint("BOTTOMLEFT", 1, 1)
    remaining:SetHeight(2)
    remaining:SetColorTexture(unpack(blue))

    local collapsed, expanded, seconds
    local function layout()
        more:SetText(expanded and ("−  " .. L.less) or ("+  " .. L.details))
        extra:SetShown(expanded)
        local height = collapsed + (expanded and (extra:GetStringHeight() + 10) or 0)
        panel:SetSize(WIDTH, height)
    end
    footer:SetScript("OnClick", function()
        expanded, seconds = not expanded, nil
        remaining:Hide()
        layout()
    end)
    footer:SetScript("OnEnter", function()
        more:SetTextColor(unpack(white))
    end)
    footer:SetScript("OnLeave", function()
        more:SetTextColor(unpack(blue))
    end)
    panel:SetScript("OnUpdate", function(self, elapsed)
        if seconds and not self:IsMouseOver() then
            seconds = seconds - elapsed
            if seconds <= 0 then
                self:Hide()
            else
                remaining:SetWidth((WIDTH - 2) * seconds / LIFETIME)
            end
        end
    end)

    function panel:Present(pull, auto)
        plan:SetShown(not pull.demo and addon.core.OpenMageBoss ~= nil)
        local tips = addon.Analyze(pull)
        local result = pull.success == 1 and L.win or pull.success == 0 and L.wipe or L.done
        boss:SetText(pull.boss)
        boss:SetWordWrap(false)
        outcome:SetText(
            (pull.demo and L.demo .. "   ·   " or "") .. result .. "   ·   " .. addon.Clock(pull.duration)
        )
        outcome:SetTextColor(unpack(pull.success == 1 and green or dim))
        dps:SetText(pull.damage and number(pull.damage / pull.duration) .. " DPS" or "— DPS")
        damage:SetText(pull.damage and string.format(L.damage, number(pull.damage)) or L.noMeter)
        power:Draw(pull.arcane_power, pull.duration, times(pull.arcane_power))
        local refills = addon.ManaTimes(pull)
        gems.title:SetText(#refills > #pull.mana_gem and L.gemsRunes or L.gem)
        gems:Draw(refills, pull.duration, times(refills))
        local count = pull.close + pull.early
        local value = count > 0 and string.format(L.early, count, #pull.missiles) or tostring(#pull.missiles)
        missiles:Draw(pull.missiles, pull.duration, value, count > 0)
        local y = 204
        for i, row in ipairs(messages) do
            local tip = tips[i]
            row.stamp:SetShown(tip ~= nil)
            row.text:SetShown(tip ~= nil or i == 1)
            if tip or i == 1 then
                row.stamp:ClearAllPoints()
                row.stamp:SetPoint("TOPLEFT", 17, -y)
                row.stamp:SetText(tip and addon.Clock(tip.at) or "")
                row.text:ClearAllPoints()
                row.text:SetPoint("TOPLEFT", tip and 66 or 17, -y)
                row.text:SetWidth(WIDTH - (tip and 83 or 34))
                row.text:SetText(tip and tip.text or (#pull.attacks < 5 and L.little or L.clean))
                y = y + row.text:GetStringHeight() + 10
            end
        end
        extra:ClearAllPoints()
        extra:SetPoint("TOPLEFT", 17, -y)
        extra:SetText(details(pull, tips))
        collapsed, expanded, seconds = y + 34, false, auto and LIFETIME or nil
        remaining:SetWidth(WIDTH - 2)
        remaining:SetShown(auto)
        layout()
        self:Show()
    end
    return panel
end
