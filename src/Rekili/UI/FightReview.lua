-- Post-combat inspection of actual button requests. A mismatch is descriptive,
-- never a score for a player's choice. No reporting work on the combat clock.
local _, ns = ...
local L = ns.L
local T, Class = ns.CoachText, ns.ClassReview
local F, Log, theme = ns.Facade, ns.RotationLog, ns.RotationEditorTheme
local ui, ink, create = theme.controls, theme.colors, F.CreateFrame
local place, text, button = ui.place, ui.text, ui.button
local fmt, floor, min, max = string.format, math.floor, math.min, math.max
local W, H, LEFT, TRACK, BINS = 676, 602, 148, 502, 125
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
        theme.Texture(place(t, LEFT + x, y, 3, h), color)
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
            bar(offset, 90, 12, ink.seriesA)
        end
        if bin.other then
            bar(offset, 113, 12, ink.seriesB)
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
        theme.TextColor(self.label, n > 0 and ink.teal or ink.muted)
    end
    return b
end

local function reason(row)
    local d = row.detail
    if row.event == "HIDE" then
        return L["Hidden"]
    elseif row.saving then
        return L["Mana saving"]
    end
    local rule = d and d.condition or ""
    if d and d.list == "precombat" then
        return L["Before combat"]
    elseif row.action == "arcane_blast" and rule:find("buff.arcane_blast.stack<", 1, true) then
        return L["Build stacks"]
    elseif row.action == "arcane_wrath" and rule:find("buff.arcane_blast.stack>=", 1, true) then
        return L["Spend stacks"]
    elseif row.action == "ice_barrier" and rule:find("mage_barrier_due", 1, true) then
        return L["Refresh shield"]
    elseif rule:find("mage_fill_", 1, true) or row.action == "fireball_rank1" then
        return L["Filler"]
    end
    local cd = d and (row.action == "fire_blast" and d.fire or row.action == "arcane_wrath" and d.wrath)
    if cd and cd <= max(d.castMS or 0, d.gcd or 0) + 150 then
        return L["Ready by next cast"]
    end
    return d and d.list and L["Priority"] or L["Unknown"]
end

local function timer(value)
    return value and fmt("%d ms", value) or "?"
end

local function describe(row)
    local d = row.detail or {}
    local shown, raw, held = {}, {}, {}
    for i = 1, 3 do
        shown[i] = d[i] or i == 1 and row.action or "—"
        raw[i] = d[i + 3] or "—"
        if d[i + 6] then
            held[#held + 1] = i
        end
    end
    local rule = (d.list or "?") .. " #" .. (d.line or "?") .. "   " .. (d.condition or "—")
    if d.rawList then
        rule = rule
            .. "\n"
            .. L["Raw"]
            .. "   "
            .. d.rawList
            .. " #"
            .. (d.rawLine or "?")
            .. "   "
            .. (d.rawCondition or "—")
    end
    local stacks = row.effects:match("400573=([^,@]+)")
    local timers = "GCD " .. timer(d.gcd) .. "   ·   " .. spell(d.casting) .. " " .. timer(d.castMS)
    if Rekili.Engine.Registry.ClassFile() == "MAGE" then
        timers = timers
            .. "   ·   "
            .. spell(2136)
            .. " "
            .. timer(d.fire)
            .. "   ·   "
            .. spell(1326079)
            .. " "
            .. timer(d.wrath)
    end
    return {
        clock(row.at)
            .. "   "
            .. (row.event == "MARK" and L["Marker"] or row.event)
            .. "   "
            .. (row.action or "")
            .. "   ·   "
            .. reason(row),
        L["Shown by Rekili"] .. "   " .. table.concat(shown, "  →  "),
        L["Raw"]
            .. "   "
            .. table.concat(raw, "  →  ")
            .. "   ·   "
            .. L["Held"]
            .. " "
            .. (#held > 0 and table.concat(held, ", ") or "—"),
        timers,
        L["Time left"]
            .. " "
            .. timer(row.wait)
            .. "   ·   "
            .. L["Mana"]
            .. " "
            .. (row.mana or "?")
            .. "   ·   "
            .. (row.cost and fmt(L["Cost %d"], row.cost) or "—")
            .. (stacks and "   ·   " .. spell(400574) .. " ×" .. stacks or ""),
        L["Condition"] .. "   " .. rule,
    }
end

local function selectDecision(f, index)
    local list = f.fight.decisions
    local panel = f.decisions
    panel.index = index
    panel.copyBox:Hide()
    panel.prev:SetEnabled(index > 1)
    panel.next:SetEnabled(index < #list)
    panel.count:SetText(index .. " / " .. #list)
    for i, line in ipairs(describe(list[index])) do
        panel.lines[i]:SetText(line)
    end
end

local classTitle = T("Class review", "Разбор класса")
local compareTitle = T("Compare A/B", "Сравнить A/B")

local function hideComparison(f)
    f.result:Show()
    f.comparison:Hide()
    f.comparison.groups = nil
    f.compare.label:SetText(compareTitle)
end

local function personal(f)
    local p, name = f.classPanel, f.fight.pack
    local best, rule, ready, active = Class.Suggestion(name)
    local current = name and name == Rekili:GetActivePack()
    p.accept:SetEnabled(current and ready and not active or false)
    p.reset:SetEnabled(current and best ~= nil or false)
    p.edit:SetEnabled(current and rule and rule.list and rule.line ~= nil or false)
    if not best then
        p.choice:SetText(
            T(
                "No confirmed substitutions for this rotation.",
                "Нет подтверждённых замен в этой ротации."
            )
        )
        return
    end
    local abilities = Rekili.Engine.Registry.Abilities()
    local from, to = abilities[best.from], abilities[best.to]
    local state = active and T("Accepted", "Принято")
        or ready and T("Suggested", "Предложение")
        or T("Learning", "Наблюдение")
    p.choice:SetText(
        fmt(
            T(
                "%s · %s instead of %s · %d/%d substitutions in %d fights",
                "%s · %s вместо %s · %d/%d замен за %d боёв"
            ),
            state,
            spell(to and to.id),
            spell(from and from.id),
            best.count,
            rule.total,
            best.pulls
        )
    )
end

local function showClass(f, opening)
    hideComparison(f)
    local p = f.classPanel
    f.decisions:Hide()
    f.browse.label:SetText(L["Decisions"])
    f.report:SetShown(not opening)
    p:SetShown(opening)
    f.classButton.label:SetText(opening and L["Fight review"] or classTitle)
    if not opening then
        return
    end
    local arcane = f.fight.mage and f.fight.mage.arcane
    local height = arcane and 34 or 46
    for i, row in ipairs(f.fight.classReport) do
        local y = 81 + (i - 1) * height
        place(p.labels[i], 22, y, 490, height)
        place(p.links[i], 526, y + (height - 30) / 2, 128, 30)
        local value = row.ms and fmt("%.2f s", row.ms / 1000)
            or row.total > 0 and fmt("%d / %d", row.count, row.total)
            or "—"
        p.labels[i]:SetText(row.label .. "    " .. value)
        p.links[i]:SetShown(row.index ~= nil)
        if row.index then
            p.links[i].label:SetText(clock(f.fight.casts[row.index].at))
        end
    end
    p.arcane:SetShown(arcane ~= nil)
    if arcane then
        local stats, advice = Rekili:ArcaneBlastReview(arcane, f.fight.won)
        p.arcane.stats:SetText(stats)
        p.arcane.runs:SetText(
            fmt(
                T(
                    "Runs of 7–8 · %d   /   9 or more · %d",
                    "Серий по 7–8 · %d   /   по 9 и больше · %d"
                ),
                arcane.over6 - arcane.over8,
                arcane.over8
            )
        )
        p.arcane.advice:SetText(advice or "")
        p.arcane.link.label:SetText(clock(f.fight.casts[arcane.index].at))
    end
    p.priority:SetPoint("TOPLEFT", 0, arcane and -265 or -229)
    personal(f)
end

local function buildClass(f)
    local p = place(create("Frame", nil, f), 0, 46, W, H - 46)
    f.classPanel = p
    p:Hide()
    text(p, "title", classTitle, 22, 10, W - 44, 30)
    text(
        p,
        "small",
        T(
            "Matches / observed choices. A dash means no sample. Click a time for an example.",
            "Совпадения / наблюдения. Прочерк означает, что данных нет. Нажмите время для примера."
        ),
        22,
        42,
        W - 44,
        38
    ):SetWordWrap(true)
    p.labels, p.links = {}, {}
    for i = 1, 3 do
        p.labels[i] = text(p, "body", "", 22, 0, 490, 44)
        p.labels[i]:SetWordWrap(true)
        p.links[i] = button(p, "", 526, 0, 128, 30, function()
            showClass(f, false)
            selectCast(f, f.fight.classReport[i].index)
        end)
    end
    local a = place(create("Frame", nil, p), 0, 184, W, 80)
    p.arcane = a
    a.stats = text(a, "small", "", 22, 0, 500, 20)
    a.runs = text(a, "small", "", 22, 20, 500, 18)
    a.advice = text(a, "small", "", 22, 38, W - 44, 40)
    a.advice:SetWordWrap(true)
    theme.TextColor(a.stats, ink.teal)
    a.link = button(a, "", 526, 4, 128, 30, function()
        showClass(f, false)
        selectCast(f, f.fight.mage.arcane.index)
    end)
    local priority = place(create("Frame", nil, p), 0, 229, W, 176)
    p.priority = priority
    ui.line(priority, 22, 0, W - 44)
    text(priority, "title", T("Personal priority", "Личный приоритет"), 22, 6, W - 44, 32)
    p.choice = text(priority, "body", "", 22, 38, W - 44, 48)
    p.choice:SetWordWrap(true)
    theme.TextColor(p.choice, ink.teal)
    text(
        priority,
        "small",
        T(
            "A separate hint appears only with your consent. It takes 20 successful choices of the same alternative in at least two fights and 80% of substitutions for the rule. Only ready spells in your queue count. The rotation stays unchanged.",
            "Отдельная подсказка появится с вашего согласия. Нужно 20 успешных выборов одной замены минимум за два боя и 80% всех замен правила. Учитываются доступные заклинания из очереди. Ротация сохраняется."
        ),
        22,
        86,
        W - 44,
        86
    ):SetWordWrap(true)
    p.accept = button(p, T("Accept hint", "Принять совет"), 22, 442, 202, 32, function()
        Class.Change(f.fight.pack, false)
        personal(f)
    end)
    p.reset = button(p, T("Reset learning", "Сбросить обучение"), 237, 442, 202, 32, function()
        Class.Change(f.fight.pack, true)
        personal(f)
    end)
    p.edit = button(p, T("View rule", "Открыть правило"), 452, 442, 202, 32, function()
        local name = f.fight.pack
        local _, rule = Class.Suggestion(name)
        if rule and name == Rekili:GetActivePack() then
            Review.Close()
            Rekili:OpenRotationEditor(name, rule.list, rule.line, true)
        end
    end)
    f.classButton = button(f, classTitle, 258, H - 49, 228, 30, function()
        showClass(f, not p:IsShown())
    end)
end

local function buildDecisions(f)
    local p = place(create("Frame", nil, f), 0, 46, W, H - 46)
    f.decisions = p
    p:Hide()
    p.lines = {}
    for i, y in ipairs({ 14, 63, 105, 155, 204, 247 }) do
        local line = text(p, i == 1 and "title" or "body", "", 24, y, W - 48, i == 6 and 151 or 43)
        line:SetWordWrap(true)
        p.lines[i] = line
    end
    theme.TextColor(p.lines[2], ink.teal)
    theme.TextColor(p.lines[6], ink.muted)
    ui.line(p, 22, 407, W - 44)
    p.prev = button(p, "‹", 22, 420, 64, 30, function()
        selectDecision(f, p.index - 1)
    end)
    p.count = text(p, "body", "", 86, 420, 158, 30, "CENTER")
    p.next = button(p, "›", 244, 420, 64, 30, function()
        selectDecision(f, p.index + 1)
    end)
    p.marker = button(p, L["Marker"], 321, 420, 160, 30, function()
        local list = f.fight.decisions
        for offset = 1, #list do
            local index = (p.index + offset - 1) % #list + 1
            if list[index].event == "MARK" then
                selectDecision(f, index)
                return
            end
        end
    end)
    p.copy = button(p, L["Copy"], 494, 420, 160, 30, function()
        local list, lines = f.fight.decisions, {}
        for i = max(1, p.index - 1), min(#list, p.index + 1) do
            local detail = describe(list[i])
            lines[#lines + 1] = i == p.index and table.concat(detail, "\n") or detail[1] .. "\n" .. detail[2]
        end
        local box = p.copyBox
        box:Show()
        box:SetText(table.concat(lines, "\n\n"))
        box:SetFocus()
        box:HighlightText()
    end)
    ui.tip(p.copy, L["Copy with Ctrl+C or Cmd+C"])
    p.replay = button(
        p,
        T("Explain and replay", "Объяснить и переиграть"),
        22,
        460,
        W - 44,
        30,
        function()
            local row = f.fight.decisions[p.index]
            Review.Close()
            ns.TrainerUI.FromReview(row)
        end
    )
    local box = place(create("EditBox", nil, p), 22, 10, W - 44, 393)
    p.copyBox = box
    box:Hide()
    box:SetAutoFocus(false)
    theme.Type(box, "body")
    theme.Panel(box, "work")
    theme.Widget(box, "EditBox")
    box:SetTextInsets(12, 12, 10, 10)
    box:SetMultiLine(true)
    box:SetScript("OnEscapePressed", function()
        box:Hide()
    end)
    box:SetScript("OnHide", function()
        box:ClearFocus()
        box:SetText("")
    end)
    f.browse = button(f, L["Decisions"], 22, H - 49, 228, 30, function()
        hideComparison(f)
        f.classPanel:Hide()
        f.classButton.label:SetText(classTitle)
        local list, opening = f.fight.decisions, not p:IsShown()
        f.report:SetShown(not opening and #f.fight.casts > 0)
        f.empty:SetShown(not opening and #f.fight.casts == 0)
        p:SetShown(opening)
        f.browse.label:SetText(opening and L["Fight review"] or L["Decisions"])
        if opening then
            local cast, index, marked = f.fight.casts[f.index], 1, false
            for i, row in ipairs(list) do
                if cast and row.seq <= cast.seq then
                    index = i
                end
                marked = marked or row.event == "MARK"
            end
            p.marker:SetEnabled(marked)
            selectDecision(f, index)
        end
    end)
end

local function render(f, fight)
    hideComparison(f)
    f.fight = fight
    f.classPanel:Hide()
    f.classButton.label:SetText(classTitle)
    f.classButton:SetShown(fight ~= nil and fight.classReport ~= nil and #fight.casts > 0)
    f.decisions:Hide()
    f.browse.label:SetText(L["Decisions"])
    f.browse:SetShown(fight ~= nil and #fight.decisions > 0)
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

local function average(metric, count)
    if metric.n == 0 then
        return "—"
    end
    return fmt("%.1f   (%d/%d)", metric.mean, metric.n, count)
end

local function delta(a, b)
    if a.mean and a.mean > 0 and b.mean then
        return fmt("%+.1f%%", (b.mean / a.mean - 1) * 100)
    end
    return "—"
end

local function showGroup(p, index)
    local group = p.groups[index]
    p.data:SetShown(group ~= nil)
    p.hint:SetShown(group == nil)
    if not group then
        return
    end
    if index ~= p.index then
        p.index, p.a, p.b = index, 1, 2
    end
    p.heading:SetText(
        fmt(
            T(
                "%d/%d   ·   Boss #%d   ·   Difficulty %d   ·   %s",
                "%d/%d   ·   Босс №%d   ·   Сложность %d   ·   %s"
            ),
            index,
            #p.groups,
            group.boss,
            group.difficulty,
            group.won and L["Victory"] or L["Wipe"]
        )
    )
    p.context:SetText(
        fmt(
            T(
                "%s   ·   Group of %d   ·   Same items and talents",
                "%s   ·   В группе %d   ·   Те же предметы и таланты"
            ),
            group.spec,
            group.size
        )
    )
    p.next:SetEnabled(#p.groups > 1)
    p.prev:SetEnabled(#p.groups > 1)
    for i, key in ipairs({ "a", "b" }) do
        local v = group.variants[p[key]]
        local label = Rekili.Engine.Registry.PackLabel(v.pack):gsub("|", "｜")
        if v.frontier then
            label = "Frontier · " .. label
        end
        if v.burst then
            label = T("Burst · ", "Бурст · ") .. label
        end
        local version = tostring(v.version or "—"):gsub("|", "｜")
        p.pick[i].label:SetText(key:upper() .. "   ·   " .. label)
        ui.tip(p.pick[i], label .. " · " .. version .. " · " .. v.rules)
        p.pick[i]:SetEnabled(#group.variants > 2)
        p.version[i]:SetText(version .. "   ·   " .. v.rules)
        p.rows[1][i]:SetText(v.count)
        p.rows[2][i]:SetText(average(v.dps, v.count))
        p.rows[3][i]:SetText(average(v.mana, v.count))
        p.rows[4][i]:SetText(average(v.kill, v.count))
    end
    local a, b = group.variants[p.a], group.variants[p.b]
    p.delta:SetText(
        fmt(
            T(
                "B vs A   ·   DPS %s   ·   Mana %s   ·   Kill time %s",
                "B к A   ·   DPS %s   ·   Мана %s   ·   До победы %s"
            ),
            delta(a.dps, b.dps),
            delta(a.mana, b.mana),
            delta(a.kill, b.kill)
        )
    )
end

local function buildComparison(f)
    local p = place(create("Frame", nil, f), 0, 46, W, H - 100)
    f.comparison = p
    p:Hide()
    p.hint = text(
        p,
        "body",
        T(
            "Use two rotations on the same raid boss with the log enabled. Match difficulty, group size, specialization, items and talents. Wins and wipes are separate. Covers the last three raid sessions.",
            "Попробуйте две ротации на одном рейдовом боссе с включённым журналом. Нужны одинаковые сложность, размер группы, специализация, предметы и таланты. Победы и вайпы считаются отдельно за три последних рейдовых вечера."
        ),
        48,
        100,
        W - 96,
        220,
        "CENTER"
    )
    p.hint:SetWordWrap(true)
    local d = place(create("Frame", nil, p), 0, 0, W, H - 100)
    p.data = d
    p.prev = button(d, "‹", 22, 16, 50, 30, function()
        showGroup(p, (p.index - 2) % #p.groups + 1)
    end)
    p.heading = text(d, "title", "", 78, 16, W - 156, 30, "CENTER")
    p.next = button(d, "›", W - 72, 16, 50, 30, function()
        showGroup(p, p.index % #p.groups + 1)
    end)
    p.context = text(d, "small", "", 22, 50, W - 44, 26, "CENTER")
    p.pick, p.version, p.rows = {}, {}, {}
    for i, key in ipairs({ "a", "b" }) do
        local x = 200 + (i - 1) * 230
        p.pick[i] = button(d, "", x, 94, 224, 32, function()
            local choices = p.groups[p.index].variants
            if #choices < 3 then
                return
            end
            repeat
                p[key] = p[key] % #choices + 1
            until p.a ~= p.b
            showGroup(p, p.index)
        end)
        p.version[i] = text(d, "small", "", x, 132, 224, 24, "CENTER")
    end
    local labels = {
        T("Attempts", "Попытки"),
        T("Personal DPS", "Личный DPS"),
        T("Mana decreases", "Потери маны"),
        T("Kill time (s)", "До победы (с)"),
    }
    for i, label in ipairs(labels) do
        local y = 172 + (i - 1) * 44
        ui.line(d, 22, y, W - 44)
        text(d, "body", label, 22, y, 176, 44)
        p.rows[i] = { text(d, "body", "", 200, y, 224, 44, "CENTER"), text(d, "body", "", 430, y, 224, 44, "CENTER") }
        theme.TextColor(p.rows[i][2], ink.teal)
    end
    p.delta = text(d, "body", "", 22, 350, W - 44, 30, "CENTER")
    theme.TextColor(p.delta, ink.teal)
    text(
        d,
        "small",
        T(
            "Means per attempt (measured / total). Mana sums visible drops and can undercount spending during regeneration. A dash means no data. Select A or B to cycle through other versions. Group play also affects the results.",
            "Средние за попытку (с данными / всего). Расход маны оцениваем по видимым снижениям запаса. Регенерация может скрыть часть расхода. Прочерк означает, что данных нет. Нажмите A или B для смены версии. На результат влияет и игра группы."
        ),
        22,
        390,
        W - 44,
        100
    ):SetWordWrap(true)
    f.compare = button(f, compareTitle, 494, H - 49, 160, 30, function()
        if p:IsShown() then
            render(f, f.fight)
            return
        end
        f.report:Hide()
        f.result:Hide()
        f.empty:Hide()
        f.classPanel:Hide()
        f.decisions:Hide()
        f.browse.label:SetText(L["Decisions"])
        f.classButton.label:SetText(classTitle)
        f.compare.label:SetText(L["Fight review"])
        p.groups, p.index = ns.RotationComparison.Groups(), nil
        showGroup(p, 1)
        p:Show()
    end)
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
    theme.TextColor(side.note, ink.muted)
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
    theme.Window(f)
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
    theme.Trim(heading)
    ui.image(heading, ns.MenuIcon("Rekili"), 12, 8, 29)
    f.title = text(heading, "hero", "", 53, 0, 193, 45)
    f.result = text(heading, "body", "", 246, 0, 110, 45, "RIGHT")
    f.earlier = button(heading, L["Earlier fight"], 369, 9, 126, 28, function()
        render(f, f.previous)
    end)
    f.latest = button(heading, L["Last fight"], 500, 9, 126, 28, function()
        render(f, f.current)
    end)
    local close = theme.Close(heading, Review.Close)
    close:SetPoint("RIGHT", -7, 0)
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
    theme.Texture(f.cursor, ink.text)
    local knob = p:CreateTexture(nil, "OVERLAY")
    knob:SetPoint("CENTER", f.cursor, "BOTTOM", 0, 6)
    knob:SetSize(7, 13)
    theme.Texture(knob, ink.bronze)
    local s = place(create("Slider", nil, p), LEFT, 158, TRACK, 20)
    f.slider = s
    s:SetOrientation("HORIZONTAL")
    theme.Slider(s)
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
    f.position = text(p, "number", "", 25, 157, 116, 22)
    ui.line(p, 22, 188, W - 44)
    f.shown = buildSide(p, L["Shown by Rekili"], 24)
    f.actual = buildSide(p, L["Your spell"], 343)
    f.context = text(p, "body", "", 24, 270, W - 48, 40)
    f.context:SetWordWrap(true)
    theme.TextColor(f.context, ink.teal)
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
    buildDecisions(f)
    buildClass(f)
    buildComparison(f)
    f:SetScript("OnHide", function()
        hideComparison(f)
        f.fight, f.current, f.previous = nil, nil, nil
    end)
    return f
end

function Review.Close()
    if window then
        window.fight, window.current, window.previous = nil, nil, nil
        hideComparison(window)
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
