-- Advice lives outside the recommendation queue. At most two lines, with
-- timing ahead of lower-priority explanations. Never intercept an action.
local _, ns = ...
local C, F, tr = ns.ClassCoach, ns.Facade, ns.CoachText
local theme = ns.RotationEditorTheme
local ui = theme.controls
local panel, book, strip, solo
local nextTick, lastPrimary = 0, -1
local colors = {
    go = { 0.39, 1, 0.75 },
    wait = { 1, 0.82, 0.35 },
    danger = { 1, 0.45, 0.37 },
    info = { 0.64, 0.86, 1 },
}
local function row(parent)
    local f = F.CreateFrame("Frame", nil, parent)
    f:SetSize(284, 21)
    ns.UI.Tooltips.Attach(f)
    f:SetMouseClickEnabled(false)
    f:SetMouseMotionEnabled(true)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.025, 0.045, 0.075, 0.88)
    f.line = f:CreateTexture(nil, "ARTWORK")
    f.line:SetPoint("BOTTOMLEFT")
    f.line:SetHeight(2)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.label:SetPoint("CENTER", 0, 1)
    f.label:SetWidth(278)
    f.label:SetWordWrap(false)
    return f
end

local function paint(r, text, tone, fraction, tip)
    if not text then
        r:Hide()
        return
    end
    ns.UI.Tooltips.Bind(r, nil, nil, text, nil, nil, nil, tip)
    local c = colors[tone] or colors.info
    if text ~= r.last or tone ~= r.tone then
        r.last, r.tone = text, tone
        r.label:SetText(text)
        r.label:SetTextColor(c[1], c[2], c[3])
        r.line:SetColorTexture(c[1], c[2], c[3], 0.92)
    end
    if fraction then
        r.line:SetWidth(math.max(1, math.min(284, 284 * fraction)))
        r.line:Show()
    else
        r.line:Hide()
    end
    r:Show()
end

-- Pull timing stays visible if Primary is hidden out of combat.
local pullRow
function C.ShowPull(text, tone, fraction, tip)
    if text and not pullRow then
        pullRow = row(UIParent)
        pullRow:SetWidth(420)
        pullRow.label:SetWidth(414)
        pullRow:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
    end
    if pullRow then
        paint(pullRow, text, tone, fraction, tip)
    end
end

local function clear()
    if strip then
        strip[1]:Hide()
        strip[2]:Hide()
    end
    if solo then
        solo:Hide()
    end
    nextTick, lastPrimary = 0, -1
end
C.Clear = clear
ns.RegisterEvent("PLAYER_TARGET_CHANGED", clear)
ns.RegisterEvent("PLAYER_REGEN_ENABLED", clear)
ns.RegisterEvent("PLAYER_LEAVING_WORLD", clear)

local function cue(d, db, n, text, tone, fraction, tip)
    if not text or n >= 2 then
        return n
    end
    if not strip then
        strip = { row(d), row(d) }
        strip[2]:SetPoint("TOP", strip[1], "BOTTOM", 0, -2)
    end
    if strip.parent ~= d or strip.offset ~= db.offset then
        strip.parent, strip.offset = d, db.offset
        strip[1]:SetParent(d)
        strip[2]:SetParent(d)
        strip[1]:ClearAllPoints()
        strip[1]:SetPoint("TOP", d, "BOTTOM", 0, -(db.offset or 22))
    end
    paint(strip[n + 1], text, tone, fraction, tip)
    return n + 1
end

local function hostile()
    return C.Plain(F.UnitIsDeadOrGhost("player")) == false
        and C.Plain(F.UnitCanAttack("player", "target")) == true
        and C.Plain(F.UnitIsDead("target")) == false
end

function C.Tick(d, out, now)
    if now < nextTick then
        return
    end
    nextTick = now + 0.05
    local db = C.Settings()
    if
        db.enabled == false
        or not d.Active
        or d.alpha == 0
        or d.editModePreview
        or d.demoAlpha
        or Rekili.Pause
        or (d.blankVersion and out.version == d.blankVersion)
        or not hostile()
    then
        if strip then
            strip[1]:Hide()
            strip[2]:Hide()
        end
        return
    end
    lastPrimary = now
    if solo then
        solo:Hide()
    end
    local combat = C.Plain(F.UnitAffectingCombat("player"))
    local slot = out.count > 0 and out.recs[1] or nil
    local n = 0
    if db.timing ~= false and combat then
        n = cue(d, db, n, ns.ClassTiming.Read(now, slot))
    end
    if db.boss ~= false and (combat == false or Rekili.Engine.Registry.ClassFile() == "SHAMAN") then
        n = cue(d, db, n, C.Prepare(now, db, combat))
    end
    if n < 2 and db.level ~= "off" then
        n = cue(d, db, n, C.Level(now, db))
    end
    if n < 2 and slot and combat then
        if db.personal ~= false then
            n = cue(d, db, n, ns.ClassReview.Read(now, slot))
        end
        if n < 2 and db.forecast ~= false then
            n = cue(d, db, n, ns.TargetForecast.Read(now, slot))
        end
        if n < 2 and db.reserve ~= false and not slot.outOfRange then
            n = cue(d, db, n, C.Reserve(now, out, db))
        end
    end
    if strip then
        for i = n + 1, 2 do
            strip[i]:Hide()
        end
    end
    return n, strip
end

-- Holy and Discipline can have no Primary display. Also allow a pre-pull
-- check if the player hides the rotation out of combat.
local function fallback()
    local now = F.GetTime()
    local profile = Rekili.DB and Rekili.DB.profile
    local text, tone
    if profile and profile.enabled and not Rekili.Pause and now - lastPrimary > 0.25
        and not (Rekili.JasnahOwnsDisplay and Rekili.JasnahOwnsDisplay())
        and not (Rekili.JasnahSelfPilot and Rekili.JasnahSelfPilot()) and hostile() then
        local db = C.Settings()
        if db.enabled ~= false then
            if db.boss ~= false and C.Plain(F.UnitAffectingCombat("player")) == false then
                text, tone = C.Prepare(now, db, false)
            end
            if not text then
                text, tone = C.Level(now, db)
            end
        end
    end
    if text and not solo then
        solo = row(UIParent)
        solo:SetPoint("CENTER", UIParent, "CENTER", 0, -155)
    end
    if solo then
        paint(solo, text, tone)
    end
end

local driver
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if driver then
        return
    end
    driver = F.CreateFrame("Frame")
    local left, nextPull = 0, 0
    driver:SetScript("OnUpdate", function(_, dt)
        if ns.PullCountdown and ns.PullCountdown.ends then
            local now = F.GetTime()
            if now >= nextPull then
                nextPull = now + 0.05
                ns.PullCountdown.Tick(now)
            end
        end
        left = left - dt
        if left <= 0 then
            left = 0.25
            fallback()
        end
    end)
end)

local function window(name, w, h, title)
    local f = F.CreateFrame("Frame", name, UIParent)
    f:Hide()
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    table.insert(_G.UISpecialFrames, f:GetName())
    theme.Window(f)
    ui.text(f, "hero", title, 20, 12, w - 80, 32)
    theme
        .Close(f, function()
            f:Hide()
        end)
        :SetPoint("TOPRIGHT", -12, -14)
    return f
end
local keys = {
    {
        "enabled",
        tr("Coach", "Подсказки"),
        tr(
            "Show up to two cues under the rotation.",
            "До двух строк под основной ротацией."
        ),
    },
    {
        "timing",
        tr("Timing", "Тайминги"),
        tr(
            "Pull timer, channel ticks, Auto Shot and seals.",
            "Пул, тики каналов, автовыстрел и печати."
        ),
    },
    {
        "reserve",
        tr("Resources", "Ресурсы"),
        tr(
            "Cost of the next actions before regeneration.",
            "Сумма затрат до восполнения ресурса."
        ),
    },
    {
        "forecast",
        tr("Forecast", "Прогноз"),
        tr(
            "Kill history, DoT ticks and Arcane Blast runs.",
            "История побед, тики DoT и серии вспышек мага."
        ),
    },
    {
        "boss",
        tr("Bosses", "Боссы"),
        tr(
            "Pre-pull reminders and elemental totems.",
            "Подготовка к бою и замена тотемов."
        ),
    },
    {
        "personal",
        tr("My picks", "Мой выбор"),
        tr("Show alternatives accepted in /rek review.", "Варианты, принятые в /rek review."),
    },
}
local modes = { "auto", "smite", "shadow", "wand", "off" }
local function update()
    local db = C.Settings()
    for i, entry in ipairs(keys) do
        panel.switches[i].label:SetText(
            entry[2] .. (db[entry[1]] ~= false and tr(" · On", " · Вкл.") or tr(" · Off", " · Выкл."))
        )
    end
    panel.shift:SetText(tr("Gap · ", "Отступ · ") .. (db.offset or 22))
    if panel.mode then
        panel.mode.label:SetText(tr("Solo · ", "Соло · ") .. (db.level or "auto"))
    end
end
function C.Refresh()
    clear()
    if panel then
        update()
    end
end
local function build()
    panel = window("RekiliClassCoach", 562, 466, tr("Class coach", "Классовые подсказки"))
    ui.text(
        panel,
        "small",
        tr(
            "Advice only. The forecast also informs time-to-die rules.",
            "Прогноз также влияет на правила ротации с учётом времени до смерти."
        ),
        20,
        45,
        520,
        22
    )
    panel.switches = {}
    for i, entry in ipairs(keys) do
        local key, y = entry[1], 75 + (i - 1) * 38
        panel.switches[i] = ui.button(panel, "", 20, y, 156, 30, function()
            local db = C.Settings()
            C.Command({ "coach", key, db[key] == false and "on" or "off" })
        end)
        ui.text(panel, "body", entry[3], 188, y, 358, 30)
    end
    ui.line(panel, 20, 308, 522)
    local function shift(delta)
        local db = C.Settings()
        db.offset = math.min(200, math.max(0, (db.offset or 22) + delta))
        C.Refresh()
    end
    ui.button(panel, "−", 20, 321, 32, 28, function()
        shift(-8)
    end)
    panel.shift = ui.text(panel, "label", "", 54, 321, 120, 28, "CENTER")
    ui.button(panel, "+", 176, 321, 32, 28, function()
        shift(8)
    end)
    if Rekili.Engine.Registry.ClassFile() == "PRIEST" then
        panel.mode = ui.button(panel, "", 224, 321, 146, 28, function()
            local mode = C.Settings().level or "auto"
            for i, v in ipairs(modes) do
                if mode == v then
                    C.Command({ "coach", "level", modes[i % #modes + 1] })
                    break
                end
            end
        end)
    end
    ui.button(panel, tr("Healing ranks", "Ранги лечения"), 388, 321, 154, 28, function()
        panel:Hide()
        C.OpenRanks()
    end)
    ui.button(panel, tr("Fight review", "Разбор боя"), 20, 365, 156, 32, function()
        panel:Hide()
        ns.FightReview.Open()
    end)
    ui.button(panel, tr("Raid checks", "Перед рейдом"), 188, 365, 170, 32, function()
        panel:Hide()
        ns.Supplies.Open("raid")
    end)
    ui.button(panel, tr("Fight plan", "План боя"), 370, 365, 172, 32, function()
        panel:Hide()
        ns.Supplies.OpenStrategy()
    end)
    local function open(page)
        panel:Hide()
        ns.TrainerUI.Open(page)
    end
    ui.button(panel, tr("Trainer", "Тренер"), 20, 409, 156, 32, function()
        open("home")
    end)
    ui.button(panel, tr("Readiness", "Готовность"), 188, 409, 170, 32, function()
        open("ready")
    end)
    ui.button(panel, tr("Replays", "Повторы"), 370, 409, 172, 32, function()
        open("archive")
    end)
end
function C.Open()
    if F.InCombatLockdown() then
        return Rekili:Print(tr("Open after combat.", "Открой после боя."))
    end
    if not panel then
        build()
    end
    update()
    panel:Show()
    return panel
end

local pageSize = 10
local function page(n)
    local total = math.max(1, math.ceil(#book.rows / pageSize))
    book.page = math.max(1, math.min(total, n))
    book.number:SetText(book.page .. " / " .. total)
    for i, cell in ipairs(book.cells) do
        local r = book.rows[(book.page - 1) * pageSize + i]
        if r then
            cell[1]:SetText(
                (r == book.best and "|cff6de7c2★ " or "")
                    .. r.name
                    .. " · "
                    .. r.rank
                    .. (r == book.best and "|r" or "")
            )
            cell[2]:SetText(r.low and r.low .. "–" .. r.high or "—")
            cell[3]:SetText(r.cost or "—")
            cell[4]:SetText(r.hpm and ("%.2f"):format(r.hpm) or "—")
            cell[5]:SetText(r.hps and ("%.0f"):format(r.hps) or "—")
            cell[6]:SetText(r.casts or "—")
        else
            for _, label in ipairs(cell) do
                label:SetText("")
            end
        end
    end
end
local function buildRanks()
    book = window("RekiliHealingRanks", 680, 464, tr("Healing ranks", "Ранги лечения"))
    book.caption = ui.text(book, "small", "", 20, 46, 640, 25)
    local columns = {
        tr("Spell · Rank", "Заклинание · Ранг"),
        tr("Direct", "Лечение"),
        tr("Mana", "Мана"),
        "HPM",
        "HPS",
        tr("Casts", "Касты"),
    }
    local widths = { 238, 110, 70, 72, 72, 78 }
    book.cells = {}
    for i = 0, pageSize do
        local x = 20
        local cells = {}
        for j, title in ipairs(columns) do
            cells[j] = ui.text(
                book,
                i == 0 and "label" or "body",
                i == 0 and title or "",
                x,
                76 + 26 * i,
                widths[j],
                25,
                j == 1 and "LEFT" or "RIGHT"
            )
            x = x + widths[j]
        end
        if i > 0 then
            book.cells[i] = cells
        end
    end
    ui.line(book, 20, 366, 640)
    local help = ui.text(
        book,
        "small",
        tr(
            "HPM / HPS use average direct healing per mana / cast second. Casts start at full mana. Use /rek ranks 500 for a minimum heal.",
            "HPM и HPS — среднее прямое лечение на единицу маны и секунду каста. Касты с полной маны. Для порога лечения введи /rek ranks 500."
        ),
        20,
        373,
        640,
        38
    )
    help:SetWordWrap(true)
    ui.button(book, "‹", 260, 417, 40, 28, function()
        page(book.page - 1)
    end)
    book.number = ui.text(book, "label", "", 300, 417, 80, 28, "CENTER")
    ui.button(book, "›", 380, 417, 40, 28, function()
        page(book.page + 1)
    end)
    ui.button(book, tr("Coach", "Подсказки"), 20, 417, 146, 28, function()
        book:Hide()
        C.Open()
    end)
end
function C.OpenRanks(goal)
    local rows, best = C.Ranks(goal)
    if not rows then
        return Rekili:Print(tr("Open after combat.", "Открой после боя."))
    end
    if not book then
        buildRanks()
    end
    book.rows, book.best = rows, best
    local label = tr(
        "Spellbook values. Unavailable data is shown as a dash.",
        "Данные книги заклинаний. Прочерк означает, что данных нет."
    )
    if #rows == 0 then
        label =
            tr("No supported healing ranks learned.", "Подходящих изученных рангов нет.")
    elseif goal and goal > 0 then
        label = (
            best and tr("★ Lowest cost for at least ", "★ Минимум маны для лечения от ")
            or tr("No confirmed rank for ", "Нет подтверждённого ранга для ")
        ) .. goal
        if best then
            label = label .. " · " .. best.name .. " (" .. best.rank .. ")"
        end
    end
    book.caption:SetText(label)
    page(1)
    book:Show()
    return book
end
ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    if panel then
        panel:Hide()
    end
    if book then
        book:Hide()
    end
end)
