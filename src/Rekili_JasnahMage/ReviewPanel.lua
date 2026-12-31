local _, addon = ...
if not addon.core then
    return
end
local L = addon.L
local theme = addon.core.PlannerTheme
local ink, ui = theme.colors, theme.controls

local WIDTH, TRACK, LIFETIME = 442, 152, 22
local violet = { 0.74, 0.58, 1 }

local function label(parent, x, y, width, size, color, right)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    theme.Type(text, size >= 15 and "title" or "body", size)
    text:SetJustifyH(right and "RIGHT" or "LEFT")
    text:SetJustifyV("TOP")
    text:SetWidth(width)
    text:SetPoint("TOPLEFT", x, -y)
    theme.TextColor(text, color)
    return text
end

local function number(n)
    local s = tostring(math.floor(n + 0.5))
    return (s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
end

-- One shared time scale for all three rows. Marks are recycled on subsequent
-- encounters. The totals remain readable when multiple marks overlap.
local function timeline(panel, y, title, texture, color)
    local row = { marks = {} }
    ui.image(panel, texture, 17, y, 20)
    row.title = label(panel, 46, y + 3, 106, 13, ink.text)
    row.title:SetText(title)
    theme.Texture(ui.place(panel:CreateTexture(nil, "BORDER"), 154, y + 8, TRACK, 4), ink.edge)
    row.value = label(panel, 312, y + 3, WIDTH - 329, 13, ink.text, true)
    function row:Draw(entries, duration, value, early)
        self.value:SetText(value)
        theme.TextColor(self.value, early and ink.alert or ink.text)
        for i, entry in ipairs(entries) do
            local missile = type(entry) == "table"
            local at = missile and entry.at or entry
            local tint = missile and entry.left > 0 and ink.alert or color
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
            theme.Texture(mark, tint)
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
    if pull.arcaneStats then
        lines[#lines + 1] = pull.arcaneStats
    end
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

    addon.StyleWindow(panel)
    ui.image(panel, "Interface\\AddOns\\Rekili\\Textures\\JasnahMage", 15, 14, 40)
    local boss = label(panel, 64, 13, 196, 16, ink.bronze)
    local outcome = label(panel, 64, 38, 196, 12, ink.muted)
    local dps = label(panel, 262, 10, 141, 21, ink.teal, true)
    local damage = label(panel, 249, 38, 154, 12, ink.muted, true)
    panel.close = theme.Close(panel, function()
        panel:Hide()
    end)
    panel.close:SetPoint("TOPRIGHT", -4, -4)

    ui.line(panel, 16, 66, WIDTH - 32)
    local power = timeline(panel, 79, "Arcane Power", "Interface\\Icons\\Spell_Nature_Lightning", violet)
    local gems = timeline(panel, 107, L.gem, "Interface\\Icons\\INV_Misc_Gem_Ruby_01", ink.teal)
    local missiles = timeline(panel, 135, L.rockets, "Interface\\Icons\\Spell_Nature_StarFall", ink.success)
    ui.line(panel, 16, 167, WIDTH - 32)
    label(panel, 17, 179, WIDTH - 34, 14, ink.bronze):SetText(L.next)
    local messages = {}
    for i = 1, 2 do
        messages[i] = {
            stamp = label(panel, 17, 0, 40, 13, ink.bronze),
            text = label(panel, 66, 0, WIDTH - 83, 13, ink.text),
        }
    end
    local extra = label(panel, 17, 0, WIDTH - 34, 12, ink.muted)
    extra:SetSpacing(3)
    local plan = ui.button(panel, addon.Text("Boss strategy", "План на босса"), 0, 0, 120, 26, function()
        panel:Hide()
        addon.core:OpenMageBoss()
    end)
    plan:ClearAllPoints()
    plan:SetPoint("BOTTOM", 0, 7)
    panel.plan = plan
    local recall = label(panel, 0, 0, 148, 12, ink.muted, true)
    recall:ClearAllPoints()
    recall:SetPoint("BOTTOMRIGHT", -17, 12)
    recall:SetText("/jasnah boss") -- l10n: verbatim
    local remaining = panel:CreateTexture(nil, "ARTWORK")
    remaining:SetPoint("BOTTOMLEFT", 1, 1)
    remaining:SetHeight(2)
    theme.Texture(remaining, ink.teal)

    local collapsed, expanded, seconds
    local function layout()
        panel.details.label:SetText(expanded and ("−  " .. L.less) or ("+  " .. L.details))
        extra:SetShown(expanded)
        local height = collapsed + (expanded and (extra:GetStringHeight() + 10) or 0)
        panel:SetSize(WIDTH, height)
    end
    panel.details = ui.button(panel, "", 0, 0, 122, 26, function()
        expanded, seconds = not expanded, nil
        remaining:Hide()
        layout()
    end)
    addon.StyleButton(plan)
    addon.StyleButton(panel.details)
    panel.details:ClearAllPoints()
    panel.details:SetPoint("BOTTOMLEFT", 16, 7)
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
        theme.TextColor(outcome, pull.success == 1 and ink.success or ink.muted)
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
