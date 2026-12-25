-- Post-combat inspection of actual button requests. A mismatch is descriptive,
-- never a score for a player's choice. No reporting work on the combat clock.
local _, ns = ...
local L = ns.L
local F, Log, theme = ns.Facade, ns.RotationLog, ns.RotationEditorTheme
local ui, ink, create = theme.controls, theme.colors, F.CreateFrame
local place, text, button = ui.place, ui.text, ui.button
local fmt, floor, min, max = string.format, math.floor, math.min, math.max
local W, H, LEFT, TRACK, BINS = 676, 562, 148, 502, 125
local Review = {}
ns.FightReview = Review
local window
local blue = { 0.52, 0.76, 1 }
local outcomes = { SUCCESS = L["Succeeded"], INTERRUPTED = L["Interrupted"], FAILED = L["Failed"] }

local function clock(seconds)
    local n = floor(math.abs(seconds) * 1000 + 0.5)
    return fmt("%s%d:%02d.%03d", seconds < 0 and "-" or "", floor(n / 60000), floor(n / 1000) % 60, n % 1000)
end

local function spell(id)
    if not id then
        return L["Unknown"]
    end
    if id < 0 then
        return fmt(L["Item #%d"], -id)
    end
    local info = F.C_Spell.GetSpellInfo(id)
    return info and info.name or "#" .. id
end

local function inspect(side, id, note)
    local texture = id and id > 0 and F.C_Spell.GetSpellTexture(id)
    side.icon:SetTexture(texture or 134400)
    side.icon:SetDesaturated(not texture)
    side.name:SetText(spell(id))
    side.note:SetText(note)
    ns.UI.Tooltips.Bind(side, id and id > 0 and id or nil, id and id < 0 and -id or nil)
end

local function selectCast(f, index, scrubbing)
    if not f.fight or F.InCombatLockdown() then
        return
    end
    local casts = f.fight.casts
    index = min(#casts, max(1, index))
    local cast = casts[index]
    if not cast then
        return
    end
    f.index = index
    f.prevCast:SetEnabled(index > 1)
    f.nextCast:SetEnabled(index < #casts)
    f.count:SetText(index .. " / " .. #casts)
    f.position:SetText(clock(cast.at))
    local x = max(0, cast.at) / max(0.001, f.fight.duration)
    f.cursor:ClearAllPoints()
    f.cursor:SetPoint("TOPLEFT", f.report, "TOPLEFT", LEFT + x * TRACK, -86)
    if not scrubbing then
        f.syncing = true
        f.slider:SetValue(max(0, cast.at))
        f.syncing = nil
    end
    local shownNote = cast.shownAge and fmt(L["Shown %d ms earlier"], cast.shownAge) or L["Unknown"]
    if cast.cost then
        shownNote = shownNote .. "   ·   " .. fmt(L["Cost %d"], cast.cost)
    end
    inspect(f.shown, cast.shown, shownNote)
    local actualNote = outcomes[cast.outcome] or L["Unknown"]
    if cast.mana and cast.max and cast.max > 0 then
        actualNote = actualNote .. "   ·   " .. L["Mana"] .. " " .. cast.mana .. " / " .. cast.max
    end
    inspect(f.actual, cast.spell, actualNote)
    local context
    if cast.early then
        context = fmt(L["Channel ended %d ms before its timer. Hits are unknown."], cast.early)
    elseif cast.event ~= "SENT" then
        context = L["Request time unavailable. The first recorded cast event is shown."]
    elseif cast.proc then
        context = fmt(L["%s was first seen %d ms before the request."], spell(cast.proc), cast.procAge)
    elseif not cast.shown then
        context = L["No recorded Primary recommendation at request time."]
    elseif cast.match == false then
        context = L["A different spell was requested. The log cannot tell why."]
    elseif cast.delay then
        context = fmt(L["Request relative to the predicted time: %+d ms"], cast.delay)
    else
        context = L["Request time recorded."]
    end
    f.context:SetText(context)
    local stats = f.fight.bySpell[cast.shown]
    local breakdown = stats
            and fmt(
                L["%s matched %d/%d (%d%%)"],
                spell(cast.shown),
                stats.matches,
                stats.comparable,
                floor(100 * stats.matches / stats.comparable + 0.5)
            )
        or "—"
    if cast.gapMS then
        breakdown = breakdown .. "   ·   " .. fmt(L["Gap %d ms"], cast.gapMS)
    end
    f.breakdown:SetText(breakdown)
end

-- Keep the drawing bounded on a long pull. A bin can hold both kinds of
-- casts. The slider and step buttons can still select every individual cast.
local function chart(f, fight)
    local used = 0
    local bins = {}
    local function bar(x, y, h, color)
        used = used + 1
        local t = f.marks[used] or f.report:CreateTexture(nil, "ARTWORK")
        f.marks[used] = t
        t:ClearAllPoints()
        place(t, LEFT + x, y, 3, h):SetColorTexture(unpack(color))
        t:Show()
    end
    for _, cast in ipairs(fight.casts) do
        local x = floor(max(0, cast.at) / max(fight.duration, 0.001) * (BINS - 1))
        local bin = bins[x] or {}
        bins[x] = bin
        if cast.match then
            bin.match = true
        else
            bin.other = true
        end
        if cast.mana and cast.max and cast.max > 0 then
            bin.mana = min(1, cast.mana / cast.max)
        end
    end
    for x, bin in pairs(bins) do
        local offset = floor(x * (TRACK - 3) / (BINS - 1))
        if bin.match then
            bar(offset, 90, 12, ink.teal)
        end
        if bin.other then
            bar(offset, 113, 12, ink.bronze)
        end
        if bin.mana then
            local h = max(1, floor(bin.mana * 18))
            bar(offset, 153 - h, h, blue)
        end
    end
    for i = used + 1, #f.marks do
        f.marks[i]:Hide()
    end
end

local function jump(f, key, label, x, y)
    local b = button(f.report, "", x, y or 323, 202, 27, function()
        local casts = f.fight.casts
        for offset = 1, #casts do
            local index = (f.index + offset - 1) % #casts + 1
            if casts[index][key] then
                selectCast(f, index)
                return
            end
        end
    end)
    function b:SetCount(n)
        self:SetEnabled(n > 0)
        self.label:SetText(fmt(label, n))
        self.label:SetTextColor(unpack(n > 0 and ink.teal or ink.muted))
    end
    return b
end

local function render(f, fight)
    f.fight = fight
    ui.mark(f.latest, fight == f.current)
    ui.mark(f.earlier, fight == f.previous)
    f.earlier:SetShown(f.previous ~= nil)
    f.latest:SetShown(f.previous ~= nil)
    f.title:SetText(fight and fight.practice and L["Practice"] or L["Fight review"])
    local ready = fight and #fight.casts > 0
    f.report:SetShown(ready == true)
    f.empty:SetShown(not ready)
    if not ready then
        f.result:SetText("")
        local db = Log.Journal()
        local message = not (db and db.enabled) and L["Enable /rek log on before your next fight."]
            or fight and L["No spell requests or casts were recorded in this fight."]
            or L["Finish a fight with the rotation log on, then use /rek review."]
        f.empty:SetText(message)
        return
    end
    f.early:SetCount(fight.early)
    f.recent:SetCount(fight.recent)
    f.changes:SetCount(fight.changes)
    f.late:SetCount(fight.late)
    f.fireLate:SetCount(fight.fireLate)
    if fight.timed > 0 then
        local pct = floor(100 * (fight.timed - fight.late) / fight.timed + 0.5)
        f.timing:SetText(fmt(L["On time %d%%  ·  Idle %.2f s"], pct, fight.idleMS / 1000))
    else
        f.timing:SetText(L["Timing unavailable"])
        f.late.label:SetText("—")
    end
    f.late.tip = fmt(
        L["%d intervals with visible timers. Late means a gap over %d ms after the cast and GCD. Pauses can be intentional."],
        fight.timed,
        fight.allowanceMS
    )
    if fight.fireTimed == 0 then
        f.fireLate.label:SetText("—")
    end
    f.fireLate.tip = fmt(
        L["%d matched Fire Blast requests. Late means over %d ms after the predicted press."],
        fight.fireTimed,
        fight.allowanceMS
    )
    local pair = fight.topSwap
    f.swap:SetText(
        pair and fmt(L["Most frequent swap: %s → %s (%d)"], spell(pair.shown), spell(pair.spell), pair.count) or ""
    )
    f.successes:SetText(fight.successes)
    f.matches:SetText(fight.comparable > 0 and (fight.matches .. " / " .. fight.comparable) or "—")
    f.interval:SetText(fight.interval and clock(fight.interval) or "—")
    f.duration:SetText(clock(fight.duration))
    f.result:SetText(fight.won == nil and "" or fight.won and L["Victory"] or L["Wipe"])
    chart(f, fight)
    f.syncing = true
    f.slider:SetMinMaxValues(0, max(0.001, fight.duration))
    f.syncing = nil
    selectCast(f, 1)
end

local function buildSide(parent, title, x)
    local side = place(create("Frame", nil, parent), x, 196, 310, 87)
    ns.UI.Tooltips.Attach(side)
    side:SetMouseMotionEnabled(true)
    side:SetMouseClickEnabled(false)
    text(side, "small", title, 0, 0, 310, 21)
    side.icon = ui.image(side, 134400, 0, 25, 44)
    side.name = text(side, "title", "", 55, 23, 249, 24)
    side.note = text(side, "label", "", 55, 46, 249, 21)
    side.note:SetTextColor(unpack(ink.muted))
    return side
end

local function build()
    local f = create("Frame", "RekiliFightReview", UIParent)
    f:Hide()
    f:SetSize(W, H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    theme.Panel(f, "base")
    table.insert(_G.UISpecialFrames, f:GetName())
    local heading = place(create("Frame", nil, f), 2, 2, W - 4, 45)
    heading:EnableMouse(true)
    heading:RegisterForDrag("LeftButton")
    heading:SetScript("OnDragStart", function()
        f:StartMoving()
    end)
    heading:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
    end)
    local trim = heading:CreateTexture(nil, "BACKGROUND")
    trim:SetAllPoints()
    trim:SetTexture("Interface\\AddOns\\Rekili\\Media\\WorkshopTrim.tga")
    trim:SetAlpha(0.7)
    ui.image(heading, ns.MenuIcon("Rekili"), 12, 8, 29)
    f.title = text(heading, "hero", "", 53, 0, 193, 45)
    f.result = text(heading, "body", "", 246, 0, 110, 45, "RIGHT")
    f.earlier = button(heading, L["Earlier fight"], 369, 9, 126, 28, function()
        render(f, f.previous)
    end)
    f.latest = button(heading, L["Last fight"], 500, 9, 126, 28, function()
        render(f, f.current)
    end)
    local close = create("Button", nil, heading, "UIPanelCloseButton")
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", -7, 0)
    close:SetScript("OnClick", Review.Close)
    f.empty = text(f, "title", "", 30, 65, W - 60, H - 115, "CENTER")
    f.empty:SetWordWrap(true)
    local p = place(create("Frame", nil, f), 0, 46, W, H - 46)
    f.report, f.marks = p, {}
    local function metric(label, x, width)
        text(p, "small", label, x, 13, width, 18)
        return text(p, "hero", "", x, 31, width, 29)
    end
    f.duration = metric(L["Duration"], 24, 145)
    f.successes = metric(L["Successful casts"], 183, 166)
    f.matches = metric(L["Matches"], 364, 126)
    f.interval = metric(L["Longest interval"], 506, 146)
    local interval = place(create("Frame", nil, p), 506, 13, 146, 46)
    interval:SetMouseMotionEnabled(true)
    ui.tip(interval, L["Longest time between successful requests, including cast time."])
    ui.line(p, 22, 70, W - 44)
    for i, label in ipairs({ L["Matches"], L["Other casts"], L["Mana"] }) do
        local y = 84 + (i - 1) * 23
        text(p, "label", label, 25, y, LEFT - 30, 24)
        ui.line(p, LEFT, y + 12, TRACK)
    end
    f.cursor = p:CreateTexture(nil, "OVERLAY")
    f.cursor:SetSize(1, 88)
    f.cursor:SetColorTexture(unpack(ink.text))
    local knob = p:CreateTexture(nil, "OVERLAY")
    knob:SetPoint("CENTER", f.cursor, "BOTTOM", 0, 6)
    knob:SetSize(7, 13)
    knob:SetColorTexture(unpack(ink.bronze))
    local s = place(create("Slider", nil, p), LEFT, 158, TRACK, 20)
    f.slider = s
    s:SetOrientation("HORIZONTAL")
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(_, delta)
        selectCast(f, f.index + (delta > 0 and -1 or 1))
    end)
    s:SetScript("OnValueChanged", function(_, at)
        if f.syncing or not f.fight then
            return
        end
        local casts = f.fight.casts
        local lo, hi = 1, #casts
        while lo < hi do
            local mid = floor((lo + hi) / 2)
            if casts[mid].at < at then
                lo = mid + 1
            else
                hi = mid
            end
        end
        if lo > 1 and at - casts[lo - 1].at < casts[lo].at - at then
            lo = lo - 1
        end
        if f.index ~= lo then
            selectCast(f, lo, true)
        end
    end)
    place(s:CreateTexture(nil, "BACKGROUND"), 0, 9, TRACK, 3):SetColorTexture(unpack(ink.edge))
    f.position = text(p, "number", "", 25, 157, 116, 22)
    ui.line(p, 22, 188, W - 44)
    f.shown = buildSide(p, L["Shown by Rekili"], 24)
    f.actual = buildSide(p, L["Your spell"], 343)
    f.context = text(p, "body", "", 24, 270, W - 48, 40)
    f.context:SetWordWrap(true)
    f.context:SetTextColor(unpack(ink.teal))
    ui.line(p, 22, 311, W - 44)
    f.early = jump(f, "early", L["Early stops %d"], 22)
    f.recent = jump(f, "proc", L["Recent procs %d"], 237)
    f.changes = jump(f, "changed", L["Spell changes %d"], 452)
    f.prevCast = button(p, L["Previous cast"], 22, 366, 144, 30, function()
        selectCast(f, f.index - 1)
    end)
    f.count = text(p, "body", "", 187, 366, 302, 30, "CENTER")
    f.nextCast = button(p, L["Next cast"], W - 166, 366, 144, 30, function()
        selectCast(f, f.index + 1)
    end)
    ui.line(p, 22, 407, W - 44)
    f.timing = text(p, "small", "", 22, 417, 210, 27)
    f.late = jump(f, "late", L["Late casts %d"], 237, 417)
    f.fireLate = jump(f, "fireLate", L["Late Fire Blasts %d"], 452, 417)
    ui.tip(f.late, "")
    ui.tip(f.fireLate, "")
    f.breakdown = text(p, "body", "", 22, 451, W - 44, 24)
    f.swap = text(p, "body", "", 22, 478, W - 44, 24)
    f:SetScript("OnHide", function()
        f.fight, f.current, f.previous = nil, nil, nil
    end)
    return f
end

function Review.Close()
    if window then
        window.fight, window.current, window.previous = nil, nil, nil
        window:Hide()
    end
end

function Review.Open()
    local _, _, combat = Log.Journal()
    if combat or F.InCombatLockdown() then
        Rekili:Print(L["Open the review after combat."])
        return
    end
    window = window or build()
    window.current, window.previous = ns.FightHistory.Latest()
    window:SetScale(min(1, UIParent:GetWidth() / (W + 20), UIParent:GetHeight() / (H + 20)))
    render(window, window.current)
    window:Show()
end

function Review.Train()
    local db, _, combat = Log.Journal()
    if combat or F.InCombatLockdown() then
        Rekili:Print(L["Start practice before combat."])
        return
    end
    if not db or not db.enabled then
        Rekili:Print(L["Enable /rek log on before your next fight."])
        return
    end
    Log.practice = not Log.practice
    Rekili:Print(
        Log.practice and L["Practice armed. After the next fight, your review will open."] or L["Practice cancelled."]
    )
end

ns.RegisterEvent("PLAYER_REGEN_DISABLED", Review.Close)
-- RotationLog registers first and has already written the END marker.
ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if Log.practice then
        Log.practice = nil
        Review.Open()
    end
end)
