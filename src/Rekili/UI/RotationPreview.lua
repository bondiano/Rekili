-- The editor previews the equipped character with the active rules. No hypothetical profile is activated.
local _, ns = ...
local F, tr, theme = ns.Facade, ns.CoachText, ns.RotationEditorTheme
local ui = theme.controls
local V = {}
ns.RotationPreview = V
local window
local fmt = string.format

local function label(rec)
    return (rec.indicator == "cycle" and "↪ " or "") .. (rec.name or rec.actionName)
end

local function rule(rec)
    local line = ns.RuleFor(rec)
    local condition = line and line.criteria
    return fmt("%s #%d", rec.listName or "", rec.action or 0)
        .. (condition and condition ~= "" and "  ·  " .. condition or "")
end

local function difference(a, b)
    for i = 1, 3 do
        local x, y = a.queue[i], b.queue[i]
        if (x or y) and (not x or not y or x.actionName ~= y.actionName or x.indicator ~= y.indicator) then
            return i
        end
    end
end

function V.Rows()
    if F.InCombatLockdown() or ns.ClassCoach.Plain(F.UnitAffectingCombat("player")) ~= false then return end
    local rows, name = {}
    for _, seconds in ipairs({ 6, 90 }) do
        for n = 1, 3 do
            local q, pack = Rekili.Engine.Preview(n, seconds)
            if not q then return end
            name = pack
            local row = { targets = n, duration = seconds, queue = q }
            -- Change one input at a time. Compare to one target, then to the shorter fight with the same count.
            local ref = n > 1 and rows[#rows + 2 - n]
            local step = ref and difference(ref, row)
            if not step and seconds == 90 then
                ref = rows[n]
                step = difference(ref, row)
            end
            if step then
                row.step = step
                local x, y = ref.queue[step], row.queue[step]
                local length = ref.duration ~= seconds
                local why = length and tr("6 → 90 s", "6 → 90 с") or fmt(tr("1 → %d targets", "1 → %d цели"), n)
                if length and not x and y and y.time >= ref.duration then
                    why = tr("After the 6 s fight ends", "После конца боя на 6 с")
                end
                row.reason = fmt("%s  ·  #%d  ·  %s → %s", why, step, x and label(x) or "—", y and label(y) or "—")
                row.detail = row.reason .. (x and "\n" .. rule(x) or "") .. (y and "\n" .. rule(y) or "")
            end
            rows[#rows + 1] = row
        end
    end
    return rows, name
end

local function create()
    local f = F.CreateFrame("Frame", "RekiliRotationPreview", UIParent)
    f:SetSize(800, 534)
    f:SetPoint("CENTER")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() f:StartMoving() end)
    f:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    f:SetClampedToScreen(true)
    table.insert(_G.UISpecialFrames, f:GetName())
    theme.Window(f)
    theme.Close(f, function() f:Hide() end):SetPoint("TOPRIGHT", -10, -10)
    f.title = ui.text(f, "title", "", 20, 13, 600, 26)
    ui.button(f, tr("Refresh", "Обновить"), 635, 12, 108, 27, V.Open)
    ui.text(f, "label", tr("Current gear, resources and cooldowns. Hover over an action for its rule.",
        "Текущая экипировка, ресурсы и откаты. Наведите мышь на действие, чтобы увидеть правило."), 20, 43, 765, 24)
    f.rows = {}
    for i = 1, 6 do
        local top = 76 + 69 * (i - 1) + (i > 3 and 9 or 0)
        ui.line(f, 18, top, 764)
        local row = { tag = ui.text(f, "label", "", 20, top + 8, 118, 27), cells = {} }
        f.rows[i] = row
        for j = 1, 3 do
            local cell = ui.place(F.CreateFrame("Frame", nil, f), 144 + (j - 1) * 213, top + 6, 209, 31)
            cell:EnableMouse(true)
            cell.icon = ui.image(cell, nil, 1, 3, 25)
            cell.label = ui.text(cell, "label", "", 33, 1, 172, 28)
            row.cells[j] = cell
        end
        row.note = ui.text(f, "small", "", 144, top + 37, 633, 24)
    end
    ui.text(f, "small", tr("3+ uses exactly three enemies. All targets live to the end. ↪ Switch target.",
        "В группе 3+ ровно три врага. Все живут до конца боя. ↪ Смена цели."), 20, 501, 762, 22)
    return f
end

function V.Open()
    local rows, name = V.Rows()
    if not rows then
        if window then window:Hide() end
        Rekili:Print(tr("Preview requires an active rotation outside combat.", "Для просмотра выберите ротацию вне боя."))
        return
    end
    window = window or create()
    window:SetScale(math.min(1, (UIParent:GetWidth() - 24) / 800, (UIParent:GetHeight() - 36) / 534))
    window.title:SetText(tr("Active rotation  ·  ", "Активная ротация  ·  ") .. Rekili.Engine.Registry.PackLabel(name))
    for i, row in ipairs(rows) do
        local view = window.rows[i]
        view.tag:SetText(fmt(tr("%d s   ·   ×%s", "%d с   ·   ×%s"), row.duration, row.targets == 3 and "3+" or row.targets))
        for j, cell in ipairs(view.cells) do
            local rec = row.queue[j]
            cell.icon:SetShown(rec ~= nil)
            cell.label:SetText(rec and label(rec) or "—")
            theme.TextColor(cell.label, j == row.step and theme.colors.teal or theme.colors.text)
            if rec then cell.icon:SetTexture(rec.texture) end
            local tip = rec and fmt("%s   +%.2f\n%s", label(rec), rec.time, rule(rec))
                or tr("No further action within the forecast.", "В прогнозе больше нет действий.")
            if j == row.step then tip = tip .. "\n\n" .. row.detail end
            ui.tip(cell, tip)
        end
        view.note:SetText(row.reason or (i == 1 and tr("Starting point", "Начальный вариант")
            or tr("Same sequence", "Та же последовательность")))
    end
    window:Show()
    window:Raise()
end

ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    if window then window:Hide() end
end)
