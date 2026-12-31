local _, addon = ...
local core = addon.core
if not core then
    return
end
local F, T = core.Client, addon.Text
local theme = core.PlannerTheme
local ui, ink = theme.controls, theme.colors
local min, max, floor = math.min, math.max, math.floor
local amber, red, green = { 1, 0.72, 0.16 }, { 1, 0.27, 0.25 }, { 0.24, 0.95, 0.62 }
local colors = { lead = amber, threat = red, ready = green }
local classIcon = "Interface\\AddOns\\Rekili\\Textures\\JasnahMage"
local spells = { arcane = { 12051, 12043, 12042 }, fire = { 12051, 11129 }, frost = { 12051, 12472 } }
local items =
    { { 8008, 1200 }, { 13444, 2250 }, { 18841, 1500 }, { 13443, 1500 }, { 12662, 1500, true }, { 20520, 1500, true } }
local evoOnly = { 12051 }
local function plain(x)
    if not F.issecretvalue(x) then
        return x
    end
end
local function rect(f, layer, color)
    local t = f:CreateTexture(nil, layer)
    t:SetColorTexture(unpack(color))
    return t
end
local function badge(parent, s)
    local f = F.CreateFrame("Frame", nil, parent)
    f:SetSize(s, s)
    f.edge = rect(f, "BACKGROUND", ink.edge)
    f.edge:SetAllPoints()
    f.pic = ui.image(f, classIcon, 2, 2, s - 4)
    return f
end
local function click(parent, label, w, fn)
    local b = F.CreateFrame("Button", nil, parent)
    b:SetSize(w, 22)
    b.label = ui.text(b, "body", label, 0, 0, w, 22, "CENTER")
    theme.Panel(b, "control")
    ui.highlight(b)
    b:SetScript("OnClick", fn)
    return b
end
local function makeCurse(owner, unit)
    -- Only Blizzard evaluates the debuff filter. No protected value is read by Lua.
    local slot = F.CreateFrame("AuraContainer", nil, owner.curse, "CustomAuraContainerTemplate")
    if not slot.AddAuraSlot then
        slot:Hide()
        return
    end
    slot:SetAllPoints()
    slot:SetUnit(unit)
    slot:AddAuraSlot("MageDispel", "HARMFUL", {
        candidateFilters = { includeDispelTypes = { Curse = true } },
        initializeFrame = function(button)
            button:ClearAllPoints()
            button:SetAllPoints(owner.curse)
            button:EnableMouse(false)
            ui.image(button, F.C_Spell.GetSpellTexture(475) or 136082, 0, 0, 32)
        end,
    })
    return slot
end
local function roster(owner, enabled)
    if not owner then
        return
    end
    enabled = enabled and addon.Character().display.curse or false
    owner.curse:SetShown(enabled)
    local raid = F.IsInRaid()
    local count = F.GetNumGroupMembers() or 0
    for i = 0, 40 do
        local unit = i == 0 and "player" or i <= 4 and not raid and "party" .. i or "raid" .. i
        local wanted = enabled and (raid and i > 0 and i <= count or not raid and (i == 0 or i < min(5, count)))
        if wanted and not owner.slots[unit] and not F.InCombatLockdown() then
            local ok, slot = pcall(makeCurse, owner, unit)
            if ok then
                owner.slots[unit] = slot
            end
        end
    end
    for unit, slot in pairs(owner.slots) do
        local index = tonumber(unit:match("%d+$"))
        local active = enabled
                and (unit == "player" and not raid or index and ((raid and unit:match("^raid") and index <= count) or (not raid and unit:match(
                    "^party"
                ) and index < count)))
            or false
        if slot.mageActive ~= active then
            slot.mageActive = active
            slot:SetShown(active)
            slot:SetEnabled(active)
            if active then
                slot:UpdateAllAuras()
            end
        end
    end
end

local function makeReminders(owner)
    owner.drink = badge(owner, 32)
    owner.drink.text = ui.text(owner.drink, "label", "", 0, 14, 32, 18, "CENTER")
    owner.drink.text:SetShadowOffset(1, -1)
    owner.drink.text:SetShadowColor(0, 0, 0, 1)
    owner.drink:SetPoint("BOTTOM", owner, "TOP", 0, 5)
    owner.drink.pic:SetTexture("Interface\\Icons\\INV_Drink_18")
    owner.curse = F.CreateFrame("Frame", nil, owner)
    owner.curse:SetSize(32, 32)
    owner.curse:SetPoint("BOTTOM", owner, "TOP", 0, 5)
    owner.curse:SetFrameLevel(owner.drink:GetFrameLevel() + 3)
    owner.slots = {}
    owner.drink:Hide()
    owner.curse:Hide()
end
local function makeReview(parent)
    local review
    review = click(parent, "+", 24, function(_, button)
        addon.feedback = nil
        review:Hide()
        if button ~= "RightButton" then
            core:CmdLine("mage grade")
        end
    end)
    review:SetPoint("TOPLEFT", parent, "TOPRIGHT", 4, -1)
    review:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    review.label:SetTextColor(unpack(ink.teal))
    review:Hide()
    return review
end

local function stack(id, enemy, now)
    local up, value = F.ObservedAura(enemy and "target" or "player", id, enemy, now)
    if up ~= nil and (not up or value) then
        return up and max(1, value) or 0, false
    end
    if not enemy then
        local row = F.C_UnitAuras.GetPlayerAuraBySpellID(id)
        return row and row.applications, true
    end
    for i = 1, 40 do
        local row = F.C_UnitAuras.GetDebuffDataByIndex("target", i)
        if not row then
            break
        end
        if row.spellId == id then
            return row.applications, true
        end
    end
    return nil, true
end
local function cdLeft(id, now)
    local cd = F.C_Spell.GetSpellCooldown(id)
    if not cd or cd.isOnGCD then
        return 0
    end
    return max(0, (cd.startTime or 0) + (cd.duration or 0) - now)
end
local function manaItem(now)
    local best, delay
    for _, item in ipairs(items) do
        if (F.C_Item.GetItemCount(item[1]) or 0) > 0 then
            local start, duration = F.C_Item.GetItemCooldown(item[1])
            local remain = max(0, (start or 0) + (duration or 0) - now)
            if not delay or remain < delay then
                best, delay = item, remain
                if delay == 0 then
                    break
                end
            end
        end
    end
    return best, delay
end
addon.ManaItem = manaItem
function addon.ManaThresholds(capacity)
    local lines = {}
    for _, item in ipairs(items) do
        if (F.C_Item.GetItemCount(item[1]) or 0) > 0 then
            local name = F.C_Item.GetItemInfo(item[1]) or ("#" .. item[1])
            lines[#lines + 1] = string.format("%s · %d%%", name, max(0, floor(95 - item[2] * 100 / capacity)))
        end
    end
    return lines
end

-- Diagnostics remain available when the main display is hidden.
function addon.DescribeDecision(out, options)
    local now = F.GetTime()
    local name = F.UnitCastingInfo("player") or F.UnitChannelInfo("player") or T("Idle", "Пауза")
    local stacks, estimated = stack(400573, false, now)
    local _, _, expiry = F.ObservedAura("player", 400573, false, now)
    local left = expiry and string.format("%.1f", max(0, expiry - now)) or "?"
    local count = stacks and ((estimated and "~" or "") .. stacks) or "?"
    local format = T("%s · Arcane Blast %s/%d (%s s)", "%s · Чародейская вспышка %s/%d (%s с)")
    core:Print(string.format(format, name, count, options.cap, left))
    local pack = addon.ByName[core:GetActivePack()]
    if pack and pack.spec == "arcane" then
        core:Print(core:ArcaneBlastGuide())
    end
    local timers = {}
    for _, id in ipairs({ 2136, 1326079, 12042, 12043 }) do
        local known = F.KnownSpellID(id) or id
        local info = F.C_Spell.GetSpellInfo(known)
        timers[#timers + 1] = (info and info.name or "#" .. id)
            .. " "
            .. (F.IsPlayerSpell(known) and string.format("%.1f", cdLeft(known, now)) or "—")
    end
    core:Print(table.concat(timers, " · "))
    local heat, barrage = stack(400625, false, now), stack(400589, false, now)
    local nextSpells = {}
    for i = 1, min(3, out.count) do
        local r = out.recs[i]
        nextSpells[i] = r.name or r.actionName or "?"
    end
    core:Print(
        T("Heating Up ", "Разогрев ")
            .. (heat or "?")
            .. T(" · Barrage ", " · Заградительный огонь ")
            .. (barrage or "?")
            .. "  /  "
            .. table.concat(nextSpells, " > ")
    )
end

local function cooldowns(now, mana, capacity, limit, phase, cues, profile)
    local pack, spec = profile.name, profile.spec
    local aura = spec == "arcane" and 400573 or spec == "fire" and 22959 or 12579
    local current = stack(aura, spec ~= "arcane", now)
    local pure = pack:find("Pure Arcane", 1, true)
    local list = (pack == "Jasnah Frostfire" or pack == "Jasnah Frost No WC") and evoOnly
        or spells[spec]
        or spells.arcane
    local shown = 0
    for i, f in ipairs(cues.cds) do
        local id = list[i]
        local image, left, ready, learned
        if id then
            left = cdLeft(id, now)
            image = F.C_Spell.GetSpellTexture(id)
            learned = F.IsPlayerSpell(F.KnownSpellID(id) or id)
            if id == 12051 then
                ready = mana and mana <= addon.EvocationCutoff(spec, capacity) and addon.ShowEvocation()
            elseif pure and (id == 12042 or id == 12043) then
                ready = cdLeft(F.KnownSpellID(1326079) or 1326079, now) == 0
            elseif id == 12042 then
                ready = current and current >= min(2, limit) and (stack(400625, false, now) or 0) >= 2
            elseif id == 11129 then
                ready = current and current >= 5
            elseif id == 12472 then
                ready = cdLeft(F.KnownSpellID(120) or 120, now)
                    >= (not addon.Options().frontier and phase == "ready" and 5 or 7)
            end
        elseif i == #list + 1 then
            local item
            item, left = manaItem(now)
            learned = item ~= nil
            local _, _, _, _, texture = F.C_Item.GetItemInfoInstant(item and item[1] or 8008)
            image = texture or "Interface\\Icons\\INV_Misc_Gem_Ruby_01"
            if item and mana and capacity then
                ready = mana + item[2] * 100 / capacity <= 95
                if item[3] then
                    local hp = F.Known(F.KNOWN_HEALTH) and F.UnitHealth("player")
                    ready = ready and hp and hp >= 2500 and hp >= 0.7 * F.UnitHealthMax("player")
                end
            end
        end
        local hot = learned and ready and left == 0
        f:SetShown(hot or false)
        if hot then
            shown = shown + 1
            if f.order ~= shown then
                f.order = shown
                f:ClearAllPoints()
                f:SetPoint("TOPRIGHT", cues, "BOTTOMRIGHT", 0, 22 - shown * 24)
            end
            f.pic:SetTexture(image or classIcon)
            f.edge:SetColorTexture(unpack(green))
        end
    end
end

local drinkSpell
local function drinkingWater(now)
    if not drinkSpell then
        local _, id = F.C_Item.GetItemSpell(8079)
        drinkSpell = plain(id)
    end
    if not drinkSpell then
        return
    end
    return F.ObservedAura("player", drinkSpell, false, now)
end
local function drinkHint(owner, d, now, mana, capacity)
    local drink = not addon.fighting and mana and d.drink and mana < d.drinkAt
    local drinking = not addon.fighting and d.drink and drinkingWater(now)
    owner.drink:SetShown((drink or d.drink and drinking) and true or false)
    if drink or drinking then
        local need = mana and capacity and max(0, (max(95, d.drinkAt) - mana) * capacity / 100)
        owner.drink.text:SetText(need and math.ceil(need / 140) or "?")
        owner.drink.text:SetTextColor(unpack(drinking and green or ink.text))
    end
end
-- A hidden threat percentage is sent straight to Blizzard's status bars.
-- Choose a safe single-target image before drawing, without examining the bar.
local function fallback(phase, unknown, now, pack)
    if phase ~= "ready" or not unknown then
        return
    end
    local function usable(id, school)
        local rank = F.KnownSpellID(id) or id
        if
            not addon.SchoolReason(school)
            and F.IsPlayerSpell(rank)
            and cdLeft(rank, now) == 0
            and F.C_Spell.IsSpellInRange(rank, "target") ~= false
        then
            return rank
        end
    end
    if pack.spec == "frost" then
        return usable(116, "frost") or usable(133, "fire")
    end
    return usable(2136, "fire")
        or (pack.spec == "arcane" and usable(400574, "arcane"))
        or (pack.name == "Jasnah Frostfire" and usable(401502, "frost"))
        or usable(2948, "fire")
        or usable(116, "frost")
end

local native, review, nextTick, pilot
local function clearNative()
    if native then
        native:Hide()
    end
    if pilot then
        pilot:Hide()
    end
    if addon.DrawPrimaryThreat then
        addon.DrawPrimaryThreat(nil)
    end
end

local fillers = { fireball = 133, scorch = 2948, blast = 400574, frostbolt = 116 }
local function numberOn(icon, size, role)
    local label = ui.text(icon, role, "", 0, 0, size, size, "CENTER")
    label:SetShadowOffset(1, -2)
    label:SetShadowColor(0, 0, 0, 1)
    return label
end

local function paintPilot(d, now)
    local anchor = d.Buttons[1] or d
    if not pilot then
        pilot = F.CreateFrame("Frame", "RekiliMagePlan", d)
        pilot:SetSize(116, 56)
        pilot.fill, pilot.blast = badge(pilot, 56), badge(pilot, 56)
        pilot.fill:SetPoint("LEFT")
        pilot.blast:SetPoint("RIGHT")
        pilot.blast.pic:SetTexture(F.C_Spell.GetSpellTexture(400574) or classIcon)
        pilot.count = numberOn(pilot.blast, 56, "hero")
    end
    if pilot.anchor ~= anchor then
        pilot.anchor = anchor
        pilot:ClearAllPoints()
        pilot:SetPoint("LEFT", anchor, "LEFT")
    end
    local size = anchor:GetWidth()
    if size and size > 0 then
        pilot:SetScale(size / 56 * anchor:GetEffectiveScale() / d:GetEffectiveScale())
    end
    local plan = addon.RotationPlan()
    local cap, filler = plan.cap, plan.burn and "blast" or plan.filler
    if
        not plan.remaining
        and not plan.burn
        and plan.failsafe
        and addon.fighting
        and core:GetActivePack() == addon.arcaneFireName
    then
        local mana = addon.Mana()
        if
            mana
            and mana < 40
            and (not F.IsPlayerSpell(12051) or cdLeft(12051, now) > 0)
            and not F.ObservedAura("player", 12536, false, now)
            and not F.ObservedAura("player", 29166, false, now)
            and not F.ObservedAura("player", 1293537, true, now)
        then
            cap, filler = min(2, cap), "fireball"
        end
    end
    local have = stack(400573, false, now)
    local done = have ~= nil and have >= cap
    if pilot.filler ~= filler then
        pilot.filler = filler
        pilot.fill.pic:SetTexture(F.C_Spell.GetSpellTexture(fillers[filler]) or classIcon)
    end
    if pilot.cap ~= cap or pilot.done ~= done then
        pilot.cap, pilot.done = cap, done
        pilot.count:SetText(cap)
        pilot.count:SetTextColor(unpack(done and green or ink.text))
    end
    pilot:Show()
end

-- Primary owns the recommendation, next action, crystals and resource meter.
-- Attach only contextual cues. Never subscribe again or resize that display.
local function aoeWord(parent, anchor)
    local word = ui.text(parent, "number", "AoE", 0, 0, 84, 20, "CENTER")
    word:ClearAllPoints()
    word:SetPoint("CENTER", anchor, "CENTER")
    word:SetShadowOffset(1, -1)
    word:SetShadowColor(0, 0, 0, 1)
    word:SetTextColor(unpack(red))
    return word
end

function core:JasnahVisibleAoE()
    if native and native.aoe:IsVisible() then
        return native.aoePhase, native.aoeSpec
    end
end

local function buildNative(d)
    native = F.CreateFrame("Frame", "RekiliMageHints", d)
    native:SetSize(30, 30)
    native.cds = {}
    for i = 1, 4 do
        native.cds[i] = badge(native, 22)
    end
    native.phase = rect(native, "OVERLAY", green)
    native.aoe = F.CreateFrame("Frame", nil, native)
    native.aoe:SetSize(84, 20)
    native.aoe.word = aoeWord(native.aoe, native.aoe)
    native.area = badge(native, 36)
    native.area:SetPoint("BOTTOM", native.aoe, "TOP", 0, 1)
    native.area.rank = numberOn(native.area, 36, "label")
    native.area.rank:SetText("R1") -- l10n: verbatim
    native.area:Hide()
    native.aoe:Hide()
    native.stock = ui.text(native, "small", "", 0, 0, 92, 18, "RIGHT")
    native.stock:ClearAllPoints()
    native.stock:SetPoint("RIGHT", native, "RIGHT")
    native.stock:Hide()
    makeReminders(native)
    native:Hide()
end
local function activeHints()
    if (core.JasnahOwnsDisplay and core.JasnahOwnsDisplay()) or addon.SelfPilot() then
        return
    end
    local pack = addon.ByName[core:GetActivePack()]
    if pack and addon.Character().display.hints then
        local opts = addon.Options()
        if opts.frontier or opts.smartAoe then
            return pack, opts
        end
    end
end

function core:PaintMageCue(d, out, now)
    if not d or (core.JasnahOwnsDisplay and core.JasnahOwnsDisplay()) then
        addon.PaintMageStyle(nil)
        clearNative()
        return
    end
    if nextTick and now < nextTick then
        return
    end
    nextTick = now + 0.075
    if addon.SelfPilot() and not d.editModePreview and not d.demoAlpha then
        addon.PaintMageStyle(nil)
        if native and native:IsShown() then
            clearNative()
        end
        if core.Pause or not d.Active or d.alpha == 0 then
            if pilot then
                pilot:Hide()
            end
        else
            paintPilot(d, now)
        end
        return
    end
    if pilot then
        pilot:Hide()
    end
    addon.PaintMageStyle(d)
    local pack, opts = activeHints()
    if not pack or core.Pause or d.editModePreview or d.demoAlpha or not d.Active or d.alpha == 0 then
        if native and native:IsShown() then
            clearNative()
        end
        return
    end
    local cfg = addon.Character().display
    local first
    if out.version ~= d.blankVersion and out.count > 0 then
        for _, b in ipairs(d.Buttons) do
            if b.recIndex == 1 and b:IsVisible() then
                first = b
                break
            end
        end
    end
    if not native then
        buildNative(d)
        roster(native, true)
    end
    local anchor = first or d
    if native.anchor ~= anchor then
        native.anchor = anchor
        native:ClearAllPoints()
        native:SetPoint("RIGHT", anchor, "LEFT", -7, 0)
        native.phase:ClearAllPoints()
        native.phase:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 3)
        native.phase:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", 0, 3)
        native.phase:SetHeight(3)
        native.aoe:ClearAllPoints()
        native.aoe:SetPoint("BOTTOM", anchor, "TOP", 0, 2)
    end
    native:Show()
    local phase, _, _, unknown = addon.TargetStatus()
    local color = colors[phase]
    local visible = first ~= nil and color ~= nil
    native.phase:SetShown(visible and not opts.frontier)
    native.aoe:SetShown(visible and opts.frontier)
    local areaSpell = visible and opts.frontier and opts.aoeDisplay == "above" and addon.AoESpell()
    native.area:SetShown(areaSpell and true or false)
    if opts.frontier then
        local action = first and out.recs[1].actionName
        if areaSpell then
            local icon = native.area
            icon.pic:SetTexture(F.C_Spell.GetSpellTexture(core.Class.abilities[areaSpell].id) or classIcon)
            icon.edge:SetColorTexture(unpack(color))
            icon.rank:SetShown(areaSpell == "arcane_explosion_rank1")
            icon:SetAlpha(phase == "lead" and 0.5 or 1)
            addon.DrawPrimaryThreat(icon)
        elseif
            visible
            and opts.aoeDisplay == "replace"
            and (action == "arcane_explosion" or action == "arcane_explosion_rank1" or action == "flamestrike")
        then
            addon.DrawPrimaryThreat(first, fallback(phase, unknown, now, pack))
        else
            addon.DrawPrimaryThreat(nil)
        end
        if visible then
            native.aoePhase, native.aoeSpec = phase, pack.spec
            native.aoe.word:SetTextColor(unpack(color))
            addon.DrawAoEThreat(native.aoe, aoeWord)
        end
    else
        if visible then
            native.phase:SetColorTexture(unpack(color))
            native.phase:SetAlpha(0.82 + 0.18 * math.sin(now * 6))
        end
        addon.DrawPrimaryThreat(first, fallback(phase, unknown, now, pack))
    end
    if (native.due or 0) > now then
        return
    end
    native.due = now + 0.2
    local mana, capacity = addon.Mana()
    drinkHint(native, cfg, now, mana, capacity)
    if not addon.fighting and addon.Character().water.enabled and addon.WaterSettings().count then
        local have, need = addon.WaterStock()
        native.stock:SetShown(need ~= nil and need > 0)
        if need and need > 0 then
            native.stock:SetText(T("Water ", "Вода ") .. have .. "/" .. need)
            native.stock:SetTextColor(unpack(have >= need and green or amber))
        end
    else
        native.stock:Hide()
    end
    if opts.frontier and cfg.cooldowns and addon.fighting and first then
        cooldowns(now, mana, capacity, addon.RotationPlan().cap, phase, native, pack)
    else
        for _, f in ipairs(native.cds) do
            f:Hide()
        end
    end
end

function addon.RefreshHUD()
    addon.RefreshAppearance()
    nextTick = nil
    clearNative()
    local primary = core.DisplayPool and core.DisplayPool.Primary
    local enabled = primary and activeHints() ~= nil
    if enabled and not native and not F.InCombatLockdown() then
        buildNative(primary)
    end
    if native then
        native.due = nil
        roster(native, enabled)
    end
    local offer = enabled and addon.feedback and not addon.fighting and addon.Character().display.feedback
    if offer and not review then
        review = makeReview(primary)
    end
    if review then
        review:SetShown(offer or false)
    end
end

local events = F.CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "GROUP_ROSTER_UPDATE",
}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "GROUP_ROSTER_UPDATE" then
        roster(native, activeHints() ~= nil)
    else
        addon.RefreshHUD()
    end
end)
