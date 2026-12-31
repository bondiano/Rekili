-- Use Blizzard's normal tooltip and anchor across display styles, previews and the tracker workshop.
local _, ns = ...
local F = ns.Facade
local Tips = {}
ns.UI.Tooltips = Tips

local function hideTooltip(b)
    if b.showingDiagnostic then
        RekiliTooltip:Hide()
        b.showingDiagnostic = nil
    end
    if GameTooltip:GetOwner() == b then
        GameTooltip:Hide()
    end
end

local function description(text)
    if not F.issecretvalue(text) and type(text) == "string" and text ~= "" and text ~= "No description available." then
        return text
    end
end

-- Leave Blizzard's layout and restricted content alone. Some aura-only spell IDs
-- have a named entry but no description, even after a successful tooltip lookup.
local function hasDescription()
    if GameTooltip:NumLines() < 2 then
        return false
    end
    local data = GameTooltip.GetPrimaryTooltipData and GameTooltip:GetPrimaryTooltipData()
    if F.issecretvalue(data) or not data or F.issecretvalue(data.lines) or not data.lines then
        return true
    end
    for i = 2, #data.lines do
        local line = data.lines[i]
        if F.issecretvalue(line) or F.issecretvalue(line.type) or F.issecretvalue(line.leftText) then
            return true
        end
        if line.type == Enum.TooltipDataLineType.SpellDescription then
            return description(line.leftText) ~= nil
        end
    end
    -- Older clients also supply aura text as ordinary, untyped lines.
    return true
end

local function showTooltip(b)
    if b.diagnosticHover and Rekili.Pause and b.Recommendation then
        hideTooltip(b)
        Rekili:ShowDiagnosticTooltip(b.Recommendation)
        b.showingDiagnostic = true
        return
    end
    local spell, item, title, effect = b.tipSpell, b.tipItem, b.tipTitle, b.tipEffect
    if not (spell or item or title) then
        hideTooltip(b)
        return
    end
    _G.GameTooltip_SetDefaultAnchor(GameTooltip, b)
    if b.tipInstance then
        -- Use the same accessor as the Blizzard buff frame. An aura may vanish between paint and hover.
        local unit = effect.unit or (effect.kind == "debuff" and "target" or "player")
        local ok, shown = pcall(GameTooltip.SetUnitAuraByAuraInstanceID, GameTooltip, unit, b.tipInstance)
        if ok and shown and hasDescription() then
            return
        end
        _G.GameTooltip_SetDefaultAnchor(GameTooltip, b)
    end
    if effect and effect.kind == "cooldown" and effect.ranks then
        spell = effect.ranks[F.KnownRank(effect.ranks)] or spell
    end
    local id = item or spell
    local shown, body
    if id and id > 0 then
        local set = item and GameTooltip.SetItemByID or GameTooltip.SetSpellByID
        shown = set(GameTooltip, id) and GameTooltip:NumLines() > 0
        if shown and (item or hasDescription()) then
            if b.tipNote then
                GameTooltip_AddNormalLine(GameTooltip, b.tipNote, true)
                GameTooltip:Show()
            end
            return
        end
        if not item then
            body = description(F.C_Spell.GetSpellDescription(id))
        end
    end
    body = body or b.tipNote or (effect and ns.Trackers.EffectDescription(effect, _G.GetLocale() == "ruRU"))
    if not shown or (body and GameTooltip:NumLines() > 1) then
        if not title and spell and spell > 0 then
            local info = F.C_Spell.GetSpellInfo(spell)
            title = info and info.name
        end
        -- Missing data can hide the tooltip. Use Blizzard's standard title and body helpers.
        _G.GameTooltip_SetDefaultAnchor(GameTooltip, b)
        GameTooltip_SetTitle(GameTooltip, title or ("#" .. id), nil, false)
    end
    if body then
        GameTooltip:SetMinimumWidth(300)
        GameTooltip_AddNormalLine(GameTooltip, body, true)
    end
    GameTooltip:Show()
end

-- A stationary cursor can see a new recommendation or a different pooled aura.
-- Compare the IDs, since both the record and the artwork can stay the same.
function Tips.Bind(b, spell, item, title, effect, instance, count, note)
    if b.showingDiagnostic and not Rekili.Pause then
        hideTooltip(b)
    end
    if b.tipSpell == spell and b.tipItem == item and b.tipTitle == title
        and b.tipEffect == effect and b.tipInstance == instance and b.tipCount == count and b.tipNote == note then
        return
    end
    b.tipSpell, b.tipItem, b.tipTitle = spell, item, title
    b.tipEffect, b.tipInstance, b.tipCount, b.tipNote = effect, instance, count, note
    if GameTooltip:GetOwner() == b then
        showTooltip(b)
    end
end

function Tips.Attach(f)
    f:SetScript("OnEnter", showTooltip)
    f:SetScript("OnLeave", hideTooltip)
    f:SetScript("OnHide", hideTooltip)
end

function Tips.Effect(b, e, title, instance, count)
    Tips.Bind(b, e.kind ~= "resource" and e.id or nil, nil, title, e, instance, instance and count)
end

function Tips.Recommendation(b, rec)
    local note = rec.actionName == "arcane_blast" and Rekili:ArcaneBlastGuide() or nil
    Tips.Bind(b, rec.actionID, rec.item, rec.name or rec.actionName, nil, nil, nil, note)
end

-- Classic and Timeline keep their pause diagnostics and layout controls. Normal hover never takes clicks.
function Tips.AttachRecommendation(b)
    b.diagnosticHover = true
    Tips.Attach(b)
    b:SetMouseClickEnabled(false)
    b:SetMouseMotionEnabled(true)
end

function Tips.SetButtonMouse(b, interactive)
    if not b.hoverOnly then
        b:EnableMouse(interactive)
    end
    if b.hoverOnly or b.diagnosticHover then
        b:SetMouseMotionEnabled(true)
    end
end
