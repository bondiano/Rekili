local _, ns = ...
local F, T, A, D, L, R, tr =
    ns.Facade, ns.Training, ns.RaidArchive, ns.DecisionTrace, ns.Learning, ns.TrainingRound, ns.CoachText
local theme = ns.RotationEditorTheme
local ui = theme.controls
local U = {}
ns.TrainerUI = U
local f, overlay, seenVersion
local registry = Rekili.Engine.Registry
local pages = {}
local tabs = {
    { "home", tr("Coach", "Тренер") },
    { "school", tr("Campaign", "Кампания") },
    { "raids", tr("Raids", "Рейды") },
    { "ready", tr("Readiness", "Готовность") },
    { "why", tr("Why?", "Почему?") },
    { "archive", tr("Archive", "Архив") },
    { "book", tr("Mastery", "Мастерство") },
}
local function spell(key, id)
    local a = key and registry.Abilities()[key]
    id = id or (a and a.id) or T.ids[key]
    return (id and ns.ClassCoach.SpellName(id)) or key or "—"
end
local function resolve(input)
    if not input then
        return
    end
    local entry = registry.Abilities()[tonumber(input) or input]
    if entry then
        return entry.variantOf or entry.key or input
    end
    if T.ids[input] then
        return input
    end
    for key, id in pairs(T.ids) do
        if id == tonumber(input) then
            return key
        end
    end
    if type(input) == "string" and #input <= 80 and input:match("^[%a][%w_]*$") then
        return input
    end
end
local function setting()
    return L.Settings()
end
function U.Explain(input)
    local key = resolve(input) or setting().selected or next(D.Pins())
    if not key then
        return ns.ExplainPress()
    end
    setting().selected = key
    local _, reason = D.Explain(key)
    Rekili:Print(spell(key) .. " · " .. reason)
    Rekili:MarkRotationDecision()
end
function U.Pin(input)
    local key = resolve(input)
    if not key then
        return U.Open("why")
    end
    local pins = D.Pins()
    local count = 0
    for _ in pairs(pins) do
        count = count + 1
    end
    if not pins[key] and count >= 3 then
        return Rekili:Print(
            tr(
                "Unpin one of the three actions first.",
                "Сначала открепи одну из трёх способностей."
            )
        )
    end
    D.Pin(key, not pins[key])
    setting().selected = key
    seenVersion = nil
    Rekili:Print(
        (pins[key] and tr("Pinned · ", "Закреплено · ") or tr("Unpinned · ", "Откреплено · "))
            .. spell(key)
    )
end
BINDING_HEADER_REKILI_TRAINER = "Rekili"
BINDING_NAME_REKILI_EXPLAIN = tr(
    "Explain selected ability and mark decision",
    "Объяснить способность и отметить момент"
)
function Rekili:ExplainSelected()
    U.Explain()
end
function U.Pins()
    local primary = Rekili.Engine.Output.Primary
    local pins = D.Pins()
    local profile = Rekili.DB and Rekili.DB.profile
    if
        not next(pins)
        or not profile
        or not profile.enabled
        or Rekili.Pause
        or not ns.ClassCoach.Plain(F.UnitAffectingCombat("player"))
        or not primary
        or primary.count == 0
    then
        if overlay then
            overlay:Hide()
        end
        seenVersion = nil
        return
    end
    if seenVersion and seenVersion == primary.version then
        return
    end
    seenVersion = primary.version
    local point = D.Last()
    local lines = {}
    for key in pairs(pins) do
        local code, reason = D.Explain(key, point)
        if code ~= "chosen" and #lines < 3 then
            lines[#lines + 1] = spell(key) .. " · " .. reason
        end
    end
    if #lines == 0 then
        if overlay then
            overlay:Hide()
        end
        return
    end
    if not overlay then
        overlay = F.CreateFrame("Frame", nil, UIParent)
        overlay:SetSize(550, 96)
        overlay:SetPoint("TOP", UIParent, "TOP", 0, -115)
        overlay.label = ui.text(overlay, "body", "", 0, 0, 550, 96, "CENTER")
        overlay.label:SetWordWrap(true)
    end
    overlay.label:SetText(table.concat(lines, "\n"))
    overlay:Show()
end

-- Reuse a bounded pool of rows across pages. WoW frames cannot be destroyed.
local function label(role, value, x, y, w, h, align)
    f.n = f.n + 1
    local item = f.labels[f.n]
    if not item then
        item = ui.text(f, role, "", x, y, w, h)
        f.labels[f.n] = item
    end
    theme.Type(item, role)
    item:ClearAllPoints()
    item:SetPoint("TOPLEFT", x, -y)
    item:SetSize(w, h)
    item:SetJustifyH(align or "LEFT")
    item:SetWordWrap(true)
    item:SetText(value)
    item:Show()
    return item
end
local function button(value, x, y, w, click, available, on, h)
    f.j = f.j + 1
    local b = f.buttons[f.j]
    h = h or 32
    if not b then
        b = ui.button(f, "", x, y, w, h, function(self)
            self.call()
        end)
        f.buttons[f.j] = b
    end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", x, -y)
    b:SetSize(w, h)
    b.label:SetSize(w - 8, h)
    b.label:SetWordWrap(true)
    b.label:SetText(value)
    b.call = click
    b:SetEnabled(available ~= false)
    ui.mark(b, on or false)
    b:Show()
    return b
end
local function edit(value, x, y, w)
    local e = f.edit
    e:ClearAllPoints()
    e:SetPoint("TOPLEFT", x, -y)
    e:SetSize(w, 32)
    e:SetText(value or "")
    e:Show()
    return e
end
local function build()
    f = F.CreateFrame("Frame", "RekiliTrainingCenter", UIParent)
    f:Hide()
    f:SetSize(744, 582)
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    theme.Window(f)
    table.insert(_G.UISpecialFrames, f:GetName())
    theme.Close(f, U.Hide):SetPoint("TOPRIGHT", -12, -14)
    ui.text(f, "hero", tr("Rekili   /   Training", "Rekili   /   Тренировки"), 20, 10, 384, 36)
    f.name = ui.text(f, "small", "", 398, 10, 284, 36, "RIGHT")
    f.tabs, f.labels, f.buttons = {}, {}, {}
    for i, tab in ipairs(tabs) do
        f.tabs[i] = ui.button(f, tab[2], 20 + (i - 1) * 101, 56, 96, 34, function()
            U.Open(tab[1])
        end, "tab")
    end
    ui.line(f, 20, 103, 702)
    f.edit = F.CreateFrame("EditBox", nil, f)
    f.edit:SetAutoFocus(false)
    f.edit:SetMaxLetters(512)
    theme.Type(f.edit, "body")
    theme.Panel(f.edit, "work")
    theme.Widget(f.edit, "EditBox")
    f.edit:SetTextInsets(10, 10, 0, 0)
    f.edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    f.edit:SetScript("OnHide", function(self)
        self:ClearFocus()
    end)
end
function U.Hide()
    if f then
        f:Hide()
    end
end
function U.Open(page, number)
    if F.InCombatLockdown() then
        Rekili:Print(tr("Open after combat.", "Открой после боя."))
        return
    end
    R.Stop()
    if not f then
        build()
    end
    f.spec = T.CurrentSpec()
    f.name:SetText((f.spec or "—") .. "   ·   " .. (Rekili:GetActivePack() or "—"))
    f.n, f.j = 0, 0
    f.page, f.number = page or "home", number or (page == "guide" and 1084 or 1)
    for _, v in ipairs(f.labels) do
        v:Hide()
    end
    for _, v in ipairs(f.buttons) do
        v:Hide()
        v.call = nil
    end
    f.edit:Hide()
    if f.guide then
        f.guide:Hide()
    end
    for i, tab in ipairs(tabs) do
        ui.mark(
            f.tabs[i],
            tab[1] == f.page or f.page == "moment" and tab[1] == "archive" or f.page == "guide" and tab[1] == "raids"
        )
    end
    local render = pages[f.page] or pages.home
    render()
    f:Show()
    return f
end
local function pager(count, limit)
    local total = math.max(1, math.ceil(count / limit))
    local page = math.min(f.number, total)
    button("‹", 506, 530, 48, function()
        U.Open(f.page, page - 1)
    end, page > 1)
    label("body", page .. " / " .. total, 556, 530, 112, 32, "CENTER")
    button("›", 672, 530, 48, function()
        U.Open(f.page, page + 1)
    end, page < total)
    return (page - 1) * limit
end
local function start(mode, id)
    return function()
        R.Start(mode, f.spec, { lesson = id, pack = Rekili:GetActivePack() })
    end
end
local function fraction(a, b)
    return b > 0 and a .. tr(" of ", " из ") .. b or "—"
end
local skillNames = {
    execute = tr("Execute window", "Добивание"),
    guard = tr("Defense under attack", "Защита под ударом"),
    area = tr("Multi-target choice", "Удар по группе"),
    triage = tr("Patient priority", "Выбор пациента"),
    assignment = tr("Assignment", "Назначение"),
    mana = tr("Mana for another heal", "Мана на следующее лечение"),
}
local function score(r)
    return (skillNames[r.skill] or tr("Skill", "Навык"))
        .. " "
        .. fraction(r.good, r.total)
        .. tr("    ·    Match ", "    ·    Совпадение ")
        .. fraction(r.matched, r.compared)
end
function pages.home()
    local book = T.Book(f.spec)
    local row = T.Tree(f.spec)[book.goal]
    local state = L.Report(f.spec)
    local r = state.last or state.latest
    label(
        "title",
        tr("Current goal   /   ", "Главная цель   /   ")
            .. (row and row.title or tr("Choose a spec", "Выбери специализацию")),
        20,
        118,
        690,
        36
    )
    local summary = tr(
        "Start with a placement test or pick a mode below.",
        "Пройди входное испытание или выбери режим ниже."
    )
    if row and row.diagnostic then
        local d = row.diagnostic
        summary = tr("Placement test    ·    Choice ", "Входное испытание    ·    Выбор ")
            .. fraction(d.untimedRight, d.untimed)
            .. tr("    ·    In time ", "    ·    Вовремя ")
            .. fraction(d.timedRight, d.timed)
    end
    if r then
        summary = tr("Combat   ·   ", "Бой   ·   ") .. score(r)
        if r.total == 0 then
            summary = summary
                .. tr(
                    "   ·   No confirmed opportunities",
                    "   ·   Нет подтверждённых возможностей"
                )
        elseif r.miss and r.lesson == book.goal then
            summary = summary .. tr("   ·   Missed ", "   ·   Пропуски ") .. (r.total - r.good)
        end
    end
    label("body", summary, 20, 158, 700, 34)
    if state.before then
        label(
            "small",
            tr("Before   ", "До   ")
                .. score(state.before)
                .. "\n"
                .. (
                    state.after and tr("After   ", "После   ") .. score(state.after)
                    or tr(
                        "Waiting for another comparable fight.",
                        "Ждём следующий сопоставимый бой."
                    )
                ),
            20,
            197,
            700,
            48
        )
    elseif r and r.skills then
        local parts = {}
        for _, name in ipairs({ "triage", "assignment", "mana" }) do
            local stat = r.skills[name]
            if stat then
                parts[#parts + 1] = skillNames[name] .. " " .. stat.good .. "/" .. stat.total
            end
        end
        label("small", table.concat(parts, "   ·   "), 20, 197, 695, 48)
    elseif row and row.diagnostic and not r then
        local d = row.diagnostic
        local recommendation = d.untimedRight < d.untimed
                and tr(
                    "Start with untimed choices. Read the changing condition before answering.",
                    "Начни с задачек. Посмотри, какое условие меняется между примерами."
                )
            or d.timedRight < d.timed and tr(
                "The rule is clear. Try free combat to practice reacting in time.",
                "Правило ты знаешь. В свободном бою потренируй скорость реакции."
            )
            or tr(
                "Try the next unlocked skill trial.",
                "Попробуй следующее доступное испытание."
            )
        label("small", recommendation, 20, 197, 696, 48)
    else
        label(
            "small",
            tr(
                "A replay helps you practice. Only observed combat can confirm progress.",
                "В повторе можно отработать выбор. Прогресс в бою проверим по следующей записи."
            ),
            20,
            197,
            696,
            48
        )
    end
    local pull, point
    if r and r.miss then
        pull, point = L.Find(r.id, r.miss)
    end
    button(tr("Review example", "Разобрать пример"), 20, 256, 216, function()
        U.Moment(pull, point)
    end, pull ~= nil)
    button(tr("Change goal", "Сменить цель"), 248, 256, 218, function()
        U.Open("school")
    end)
    button(tr("Resume", "Продолжить"), 478, 256, 242, function()
        R.Start("resume")
    end, T.HasResume(), T.HasResume())
    label("title", tr("Choose a mode", "Выбери режим"), 20, 313, 690, 34)
    local modes = {
        {
            tr("Quick puzzles", "Задачки"),
            tr(
                "3 choices at your pace. Get an explanation after each one.",
                "3 решения без таймера. После каждого разберём выбор."
            ),
            start("task"),
        },
        {
            tr("Free combat", "Свободный бой"),
            tr(
                "React in real time. Watch resources and cooldowns.",
                "Реагируй в реальном времени. Следи за ресурсами и откатами."
            ),
            start("free"),
        },
        {
            tr("Campaign", "Кампания"),
            tr(
                "Build skills, pass trials and defeat virtual bosses.",
                "Осваивай навыки, проходи испытания и побеждай боссов."
            ),
            function()
                U.Open("school")
            end,
        },
    }
    for i, v in ipairs(modes) do
        local x = 20 + (i - 1) * 236
        button(v[1], x, 363, 226, v[3], row ~= nil, false, 42)
        label("small", v[2], x + 4, 412, 216, 64, "CENTER")
    end
    local db = setting()
    local function sound(key, title, x)
        local on = db[key] ~= false
        button(title .. (on and tr(" on", " вкл.") or tr(" off", " выкл.")), x, 479, 342, function()
            db[key] = not on
            U.Open("home")
        end, true, on)
    end
    sound("spellSounds", tr("Spell sounds", "Звуки заклинаний"), 20)
    sound("scoreSounds", tr("Score sounds", "Звуки оценки"), 378)
    button(tr("Placement test", "Входное испытание"), 20, 522, 218, start("diagnostic"), row ~= nil)
    button(tr("Training keys", "Учебные клавиши"), 250, 522, 218, function()
        U.Open("keys")
    end)
    button(
        (db.flight ~= false and "+ " or "") .. tr("In-flight offer", "Приглашение в полёте"),
        480,
        522,
        240,
        function()
            db.flight = db.flight == false
            U.Open("home")
        end
    )
end
local raidLimit = 7
function U.Raids(id)
    local drill = ns.RaidDrills.byID[id]
    if not drill then
        return U.Open("raids")
    end
    if not f then
        build()
    end
    f.raid, f.drill = drill.raid, drill.index
    return U.Open("raids", math.ceil(drill.index / raidLimit))
end

function pages.guide()
    local drill = ns.RaidDrills.byID[f.number]
    if not drill or not T.lessons[f.spec] then
        return U.Raids(f.number)
    end
    local name = drill.id == 1084 and ns.RaidDrills.raids[drill.raid].name or drill.name
    f.name:SetText(name .. tr("   ·   Guide", "   ·   Разбор"))
    f.guide = f.guide or ns.TrainingGuide.New(f)
    ns.TrainingGuide.Play(f.guide, f.spec, drill.id)
end

function pages.raids()
    local data = ns.RaidDrills
    f.raid = f.raid or 1
    local raid = data.raids[f.raid]
    local list = raid.list
    for i, current in ipairs(data.raids) do
        button(current.name, 20 + (i - 1) * 236, 116, 230, function()
            U.Raids(current.list[1].id)
        end, true, current == raid, 36)
    end
    local page = math.min(math.ceil(#list / raidLimit), f.number)
    local first = 1 + (page - 1) * raidLimit
    if not f.drill or f.drill < first or f.drill >= first + raidLimit then
        f.drill = first
    end
    local cleared = 0
    for i, drill in ipairs(list) do
        local best = T.RaidBest(f.spec, drill.id)
        if best and best.won then
            cleared = cleared + 1
        end
        if i >= first and i < first + raidLimit then
            button((best and best.won and "+  " or "") .. drill.name, 20, 166 + (i - first) * 47, 292, function()
                U.Raids(drill.id)
            end, true, i == f.drill, 41)
        end
    end
    label("small", tr("Cleared  ", "Пройдено  ") .. cleared .. " / " .. #list, 20, 495, 292, 26, "CENTER")
    button("‹", 20, 528, 56, function()
        U.Raids(list[first - raidLimit].id)
    end, page > 1)
    label("body", page .. " / " .. math.ceil(#list / raidLimit), 80, 528, 172, 32, "CENTER")
    button("›", 256, 528, 56, function()
        U.Raids(list[first + raidLimit].id)
    end, first + raidLimit <= #list)
    local drill = list[f.drill]
    if drill.id == 1084 then
        label("title", tr("Fight guide", "Разбор по фазам"), 26, 230, 279, 36)
        label(
            "body",
            tr(
                "See the attack zones and the raid's movement before trying the drill.",
                "Посмотри, куда бьёт противник и как рейд выходит из опасной зоны."
            ),
            26,
            268,
            276,
            84
        )
    end
    label("hero", drill.title, 332, 163, 386, 47)
    label(
        "small",
        tr(
            "Encounter #%d   ·   %d players   ·   %d mechanics",
            "Встреча №%d   ·   %d игроков   ·   %d механики"
        ):format(drill.id, raid.size, #drill.cues),
        332,
        211,
        386,
        24
    )
    local lessons = T.lessons[f.spec]
    local goal = lessons and lessons[T.Book(f.spec).goal]
    label(
        "body",
        goal and tr("Current skill   ·   ", "Текущий навык   ·   ") .. goal.title
            or tr("Choose a specialization to start.", "Для начала выбери специализацию."),
        332,
        244,
        386,
        46
    )
    for i, cue in ipairs(drill.cues) do
        local y = 299 + (i - 1) * 47
        label("number", ("%02d"):format(i), 331, y, 34, 45, "CENTER")
        label("small", cue.prompt, 374, y, 346, 45)
    end
    local best = T.RaidBest(f.spec, drill.id)
    label(
        "body",
        best and (tr("Best   ", "Рекорд   ") .. best.mechanicsRight .. " / 3    ·    " .. best.score .. "%")
            or data.goal,
        328,
        443,
        394,
        36,
        "CENTER"
    )
    label(
        "small",
        tr(
            "Training pace   ·   Keys 1 and 2 or click",
            "Учебный темп   ·   Клавиши 1 и 2 или мышь"
        ),
        328,
        477,
        394,
        31,
        "CENTER"
    )
    button(tr("Guide  ·  0:27", "Разбор  ·  0:27"), 328, 517, 176, function()
        U.Open("guide", drill.id)
    end, T.lessons[f.spec] ~= nil, false, 44)
    button(tr("Start drill", "Начать тренировку"), 512, 517, 210, function()
        R.Start("raid", f.spec, { encounterID = drill.id, pack = Rekili:GetActivePack() })
    end, T.lessons[f.spec] ~= nil, true, 44)
end

function pages.school()
    local book = T.Book(f.spec)
    label("title", tr("Skill tree", "Дерево навыков"), 20, 118, 410, 40)
    button(
        tr("Placement test", "Входное испытание"),
        498,
        123,
        222,
        start("diagnostic"),
        book.total > 0
    )
    label(
        "small",
        tr(
            "Select a goal on the left. Pass a trial to unlock its boss.",
            "Слева выбери цель. Пройди испытание, чтобы открыть босса главы."
        ),
        20,
        167,
        698,
        38
    )
    for i, row in ipairs(T.Tree(f.spec)) do
        local y = 214 + (i - 1) * 68
        button(row.title, 20, y, 197, function()
            L.Goal(f.spec, i)
            U.Open("school")
        end, row.unlocked, book.goal == i, 48)
        button(tr("Lesson", "Урок"), 226, y, 110, start("practice", i), row.unlocked, false, 48)
        button(
            (row.passed and "+ " or "") .. tr("Trial", "Испытание"),
            344,
            y,
            130,
            start("exam", i),
            row.exam,
            false,
            48
        )
        button((row.boss and "+ " or "") .. row.bossName, 482, y, 238, start("boss", i), row.passed, false, 48)
    end
    label(
        "small",
        tr(
            "Master all chapter bosses to unlock the final.",
            "Победи всех боссов глав, чтобы открыть финал."
        ),
        20,
        490,
        450,
        62
    )
    button(tr("Final battle", "Финальный бой"), 486, 507, 234, start("final"), book.finalUnlocked)
end
function pages.book()
    local b = T.Book(f.spec)
    label("title", tr("Mastery   ", "Мастерство   ") .. b.mastered .. " / " .. b.total, 20, 120, 400, 40)
    label(
        "body",
        tr("Personal best   ", "Рекорд   ") .. (b.best and b.best .. "%" or "—"),
        410,
        120,
        300,
        40,
        "RIGHT"
    )
    for i, row in ipairs({
        { tr("Achievements", "Достижения"), b.achievements },
        { tr("Titles in Rekili", "Звания в Rekili"), b.titles },
        { tr("Boss collection", "Коллекция боссов"), b.bosses },
    }) do
        label("label", row[1], 20, 172 + (i - 1) * 108, 690, 30)
        label("body", #row[2] > 0 and table.concat(row[2], "   ·   ") or "—", 20, 204 + (i - 1) * 108, 690, 58)
    end
    button(tr("Campaign", "К кампании"), 20, 526, 210, function()
        U.Open("school")
    end)
end
ns.RegisterEvent("PLAYER_REGEN_DISABLED", U.Hide)
local severity = {
    blocking = tr("|cffff8279Blocked|r", "|cffff8279Мешает бою|r"),
    warning = tr("|cffffcf70Warning|r", "|cffffcf70Внимание|r"),
    unknown = tr("|cff9fc7eeUnknown|r", "|cff9fc7eeНет данных|r"),
    ok = tr("|cff6de7c2Ready|r", "|cff6de7c2Готово|r"),
}
function pages.ready()
    local rows = ns.Preparation.Rows()
    local counts = { blocking = 0, warning = 0, unknown = 0, ok = 0 }
    for _, r in ipairs(rows) do
        counts[r.status] = counts[r.status] + 1
    end
    local totals = {}
    for _, key in ipairs({ "blocking", "warning", "unknown", "ok" }) do
        totals[#totals + 1] = severity[key] .. " " .. counts[key]
    end
    label("body", table.concat(totals, "    ·    "), 20, 114, 698, 36)
    local offset = pager(#rows, 4)
    for i = 1, 4 do
        local row = rows[i + offset]
        if row then
            local y = 155 + (i - 1) * 90
            label("label", severity[row.status] .. "   ·   " .. row.section .. "   /   " .. row.title, 20, y, 690, 28)
            local reason = (row.reason or "") .. (row.fix and row.fix ~= "" and "    ·    " .. row.fix or "")
            label("small", reason, 20, y + 26, row.command and 536 or 698, 56)
            if row.command then
                button(row.command, 570, y + 35, 150, function()
                    local cmd = row.command:match("^/rek%s+(.+)$")
                    if cmd then
                        U.Hide()
                        Rekili:CmdLine(cmd)
                    end
                end)
            end
        end
    end
    button(tr("Raid", "Рейд"), 20, 530, 102, function()
        U.Hide()
        ns.Supplies.Open("raid")
    end)
    button(tr("Shopping", "Покупки"), 130, 530, 116, function()
        U.Hide()
        ns.Supplies.Open("shop")
    end)
    if ns.HealerAdvice.Active() then
        button(tr("Heal assignments", "Назначения лекаря"), 254, 530, 236, function()
            U.Open("heal")
        end)
    end
end
function pages.heal()
    local h = ns.HealerAdvice
    local current, name, names = h.Assignment()
    label("title", tr("Healing   /   ", "Лечение   /   ") .. name, 20, 123, 685, 36)
    local input = edit(names, 20, 297, 490)
    local function set(mode)
        local ok, err = h.SetAssignment(mode, input:GetText())
        if not ok then
            Rekili:Print(err)
        else
            U.Open("heal")
        end
    end
    local choices = {
        { "tank", tr("Tank", "Танк") },
        { "group", tr("Party", "Своя группа") },
        { "raid", tr("Raid", "Рейд") },
        { "off", tr("Off", "Отключить") },
    }
    for i, item in ipairs(choices) do
        button(item[2], 20 + (i - 1) * 177, 188, 168, function()
            set(item[1])
        end, true, current == item[1])
    end
    label(
        "body",
        tr(
            "Specific allies · separate names with commas",
            "Выбранные союзники · введи имена через запятую"
        ),
        20,
        245,
        688,
        38
    )
    button(tr("Assign players", "Назначить игроков"), 522, 297, 198, function()
        set("players")
    end, true, current == "players")
    label(
        "small",
        tr(
            "When health cannot be compared, choose an ally in your assignment. Only observable facts are used for spell and rank advice.",
            "Если сравнить здоровье нельзя, выбери союзника в своём назначении. Для выбора заклинания и ранга используются только доступные данные."
        ),
        20,
        360,
        664,
        84
    )
    button(tr("Ranks", "Ранги"), 20, 519, 180, function()
        U.Hide()
        ns.ClassCoach.OpenRanks()
    end)
    button(tr("Back", "Назад"), 222, 519, 180, function()
        U.Open("ready")
    end)
end
local function actions(spec)
    local list, seen = {}, {}
    local function add(key)
        if key and not seen[key] then
            seen[key] = true
            list[#list + 1] = key
        end
    end
    for key in pairs(D.Pins()) do
        add(key)
    end
    for _, row in ipairs(T.lessons[spec] or {}) do
        add(row.key)
        add(row.other)
        add(row.reserve)
        add(row.hot)
        add(row.absorb)
        add(row.group)
    end
    return list
end
function pages.keys()
    label("title", tr("Keys for the simulator", "Клавиши тренажёра"), 20, 116, 698, 38)
    label(
        "body",
        tr(
            "Local overrides only. Enter a chord such as SHIFT-1, then choose a spell. Leave the field empty to use the action bar again.",
            "Только для тренировки. Введи сочетание, например SHIFT-1, и выбери заклинание. Пустое поле вернёт клавишу с панели."
        ),
        20,
        162,
        692,
        56
    )
    local input = edit("", 20, 225, 314)
    local list = actions(f.spec)
    local offset = pager(#list, 8)
    for i = 1, 8 do
        local key = list[i + offset]
        if key then
            local x = 20 + (i - 1) % 2 * 356
            local y = 278 + math.floor((i - 1) / 2) * 54
            button(
                spell(key) .. "   ·   " .. (R.Binding(f.spec, key) or tr("Mouse", "Мышь")),
                x,
                y,
                344,
                function()
                    if R.Bind(f.spec, key, input:GetText()) then
                        U.Open("keys", f.number)
                    else
                        Rekili:Print(tr("Invalid chord", "Проверь сочетание"))
                    end
                end,
                f.spec ~= nil,
                false,
                42
            )
        end
    end
    button(tr("Back", "Назад"), 20, 530, 160, function()
        U.Open("home")
    end)
end
local function why(key, point)
    if not key then
        return tr("Select an action first.", "Выбери способность.")
    end
    local _, reason = D.Explain(key, point)
    return spell(key) .. "   ·   " .. reason
end
function pages.why()
    local db = setting()
    local list = actions(f.spec)
    local key = db.selected or list[1]
    label(
        "title",
        tr("Why was it skipped?", "Почему пропущена способность?"),
        20,
        116,
        696,
        34
    )
    label("body", why(key), 20, 155, 692, 65)
    local input = edit(key, 20, 230, 314)
    local function selectKey()
        local k = resolve(input:GetText())
        if k then
            db.selected = k
        end
        U.Open("why")
    end
    button(tr("Explain", "Объяснить"), 344, 230, 174, selectKey)
    button(tr("Toggle pin", "Закрепить / снять"), 528, 230, 192, function()
        local k = resolve(input:GetText())
        if k then
            U.Pin(k)
        end
        U.Open("why")
    end)
    local offset = pager(#list, 8)
    for i = 1, 8 do
        local k = list[offset + i]
        if k then
            local x, y = 20 + (i - 1) % 2 * 356, 282 + math.floor((i - 1) / 2) * 46
            button((D.Pins()[k] and "* " or "") .. spell(k), x, y, 344, function()
                db.selected = k
                U.Open("why", f.number)
            end, true, key == k)
        end
    end
    label(
        "small",
        tr(
            "Enter a spell ID or action key. Bind Explain in the game settings to mark the decision in combat.",
            "Введи ID заклинания или ключ действия. Назначь клавишу объяснения в настройках игры, чтобы отмечать момент в бою."
        ),
        20,
        470,
        684,
        52
    )
    button(tr("See archive", "Открыть архив"), 20, 530, 196, function()
        U.Open("archive")
    end)
end

local function timecode(ms)
    return ("%.1f s"):format((ms or 0) / 1000)
end
local function stamp(t)
    return t and date("%d.%m %H:%M", t) or "—"
end
local function summary(p)
    local name = p.boss and tr("Boss ", "Босс ") .. p.boss or tr("Combat", "Бой")
    local result = p.gap and tr("Gap", "Разрыв")
        or p.won == true and tr("Victory", "Победа")
        or p.won == false and tr("Wipe", "Поражение")
        or "—"
    return stamp(p.started)
        .. "   ·   #"
        .. (p.instance or "?")
        .. "   ·   "
        .. name
        .. "   ·   "
        .. timecode(p.durationMS)
        .. "   ·   "
        .. result
end
function pages.archive()
    local sessions, favorites = A.Sessions(), A.Favorites()
    local list = f.evening and f.evening.pulls or f.stars and favorites or sessions
    local title = f.evening and stamp(f.evening.started)
        or f.stars and tr("Saved episodes", "Избранные эпизоды")
        or tr("Raid evenings", "Рейдовые вечера")
    label("title", title, 20, 115, 390, 40)
    button(tr("Evenings", "Вечера"), 424, 119, 135, function()
        f.evening, f.stars = nil, nil
        U.Open("archive")
    end)
    button(tr("Saved", "Избранное") .. " (" .. #favorites .. ")", 570, 119, 150, function()
        f.evening, f.stars = nil, true
        U.Open("archive")
    end)
    local offset = pager(#list, 6)
    if #list == 0 then
        label(
            "body",
            tr(
                "No recordings here yet. Use /rek log on before combat to record new decisions.",
                "Здесь пока нет записей. Введи /rek log on перед боем, чтобы сохранить решения."
            ),
            20,
            245,
            690,
            82,
            "CENTER"
        )
    end
    for i = 1, 6 do
        local item = list[#list - offset - i + 1]
        if item then
            local y = 172 + (i - 1) * 51
            if item.pulls then
                button(
                    stamp(item.started)
                        .. "   —   "
                        .. stamp(item.ended)
                        .. "   ·   "
                        .. #item.pulls
                        .. tr(" fights", " боёв"),
                    20,
                    y,
                    700,
                    function()
                        f.evening = item
                        U.Open("archive")
                    end,
                    true,
                    false,
                    42
                )
            else
                button(summary(item), 20, y, 700, function()
                    U.Moment(item)
                end, not item.active, false, 42)
            end
        end
    end
    label(
        "small",
        tr(
            "Three evenings plus favorites. /rek log clear removes both.",
            "Три вечера и избранное. Команда /rek log clear удаляет и то и другое."
        ),
        20,
        480,
        696,
        33
    )
    local last = A.Recent()
    button(tr("Last fight", "Последний бой"), 20, 530, 201, function()
        U.Moment(last)
    end, last ~= nil)
    button(tr("End evening", "Завершить вечер"), 233, 530, 241, function()
        A.EndSession()
        U.Open("archive")
    end, #sessions > 0 and not sessions[#sessions].closed)
end
function U.ClearArchive()
    if T.ClearReplay and T.ClearReplay() then
        R.ForgetReplay()
    end
    if not f then
        return
    end
    f.evening, f.pull, f.point, f.confirm, f.stars = nil, nil, nil, nil, nil
    -- Pooled button callbacks can hold a pull even when its page is hidden.
    if f.page == "archive" or f.page == "moment" or f.page == "home" then
        U.Hide()
        for _, b in ipairs(f.buttons) do
            b.call = nil
        end
        for _, line in ipairs(f.labels) do
            line:SetText("")
        end
    end
end
function U.FromReview(row)
    if not row then
        return U.Open("archive")
    end
    local p, point = L.Find(nil, row.seq)
    if p then
        return U.Moment(p, point)
    end
    Rekili:Print(
        tr(
            "Only the journal entry remains. No reconstructed outcome.",
            "Сохранилась только строка журнала. Исход не восстанавливается."
        )
    )
    U.Open("archive")
end
function U.Moment(p, point)
    if not p then
        return U.Open("archive")
    end
    if not f then
        build()
    end
    f.pull, f.confirm, f.explain = p, nil, nil
    if not point then
        if p.focusMS then
            point = p.focusIndex and A.Point(p, p.focusIndex) or A.At(p, p.focusMS)
        end
        if not point then
            for event in A.Events(p) do
                if event.action or event.castAction then
                    point = event
                    break
                end
            end
        end
    end
    f.point = point or A.Point(p, 1)
    return U.Open("moment")
end
local function jump(delta, cast)
    local p, point = f.pull, f.point
    local index = point.index + delta
    while index >= 1 and index <= #p.rows do
        local q = A.Point(p, index)
        if q and (not cast or q.event == "SENT") then
            return U.Moment(p, q)
        end
        index = index + delta
    end
end
local function seek(ms)
    local p = f.pull
    local point = A.At(p, math.max(0, math.min(ms, p.durationMS)))
    if point then
        return U.Moment(p, point)
    end
    Rekili:Print(tr("Gap in recording", "Пробел в записи"))
end
function pages.moment()
    local p, q = f.pull, f.point
    if not q or q.gap then
        label(
            "body",
            tr(
                "Missing decision. Try a similar drill instead.",
                "Нет записи решения. Можно пройти похожее упражнение."
            ),
            20,
            152,
            680,
            72
        )
        button(tr("Practice", "Упражнение"), 20, 265, 215, start("task"))
        return
    end
    local spec = L.Spec(p)
    local db = setting()
    local key = db.selected or q.castAction or q.action
    local lesson = T.LessonFor(spec, key) or T.LessonFor(spec, q.action) or 1
    label("label", summary(p), 20, 113, 700, 34)
    label(
        "small",
        (spec or "—")
            .. "   ·   "
            .. (p.pack or "—")
            .. "   ·   "
            .. (p.packVersion or "—")
            .. "   ·   "
            .. q.event
            .. "   ·   "
            .. timecode(q.ms),
        20,
        147,
        700,
        26
    )
    local frac = q.ms / math.max(1, p.durationMS)
    for i = 1, 24 do
        local timestamp = math.floor((i - 1) * p.durationMS / 23)
        button(" ", 20 + (i - 1) * 29, 181, 27, function()
            seek(timestamp)
        end, true, i == math.floor(frac * 23 + 0.5) + 1, 17)
    end
    button(tr("‹ Cast", "‹ Каст"), 20, 207, 120, function()
        jump(-1, true)
    end)
    button("−1.6 s", 148, 207, 102, function()
        seek(q.ms - 1600)
    end)
    button("‹", 258, 207, 51, function()
        jump(-1)
    end, q.index > 1)
    label("small", q.index .. " / " .. #p.rows, 310, 207, 116, 32, "CENTER")
    button("›", 426, 207, 51, function()
        jump(1)
    end, q.index < #p.rows)
    button("+1.6 s", 485, 207, 102, function()
        seek(q.ms + 1600)
    end)
    button(tr("Cast ›", "Каст ›"), 595, 207, 125, function()
        jump(1, true)
    end)
    label(
        "body",
        tr("Shown   ", "Показано   ")
            .. spell(q.action, q.id)
            .. tr("    ·    Cast   ", "    ·    Применено   ")
            .. spell(q.castAction, (q.castAction or q.healer) and q.spell)
            .. tr("    ·    Mana   ", "    ·    Мана   ")
            .. (q.mana or "—")
            .. "/"
            .. (q.maxMana or "—"),
        20,
        247,
        700,
        36
    )
    local queue = {}
    if q.healer then
        local advice = q.healer
        queue[#queue + 1] = tr("Assignment · ", "Назначение · ")
            .. (ns.HealerAdvice.AssignmentLabel(advice.mode) or "—")
        if advice.spellID then
            queue[#queue + 1] = spell(nil, advice.spellID)
        end
        if advice.deficit then
            queue[#queue + 1] = tr("Deficit ", "Дефицит ") .. advice.deficit
        end
    elseif q.resource then
        queue[#queue + 1] = tr("Resource ", "Ресурс ") .. q.resource.value .. "/" .. q.resource.maximum
    end
    for _, v in ipairs(q.queue) do
        queue[#queue + 1] = spell(v)
    end
    local raw = q.raw
            and q.raw ~= q.action
            and tr("Computed   ", "Рассчитано   ") .. spell(q.raw) .. "   ·   "
        or ""
    label(
        "small",
        raw
            .. (q.healer and "" or tr("Queue   ", "Очередь   "))
            .. table.concat(queue, "  ·  ")
            .. (q.credit and tr("   ·   Accepted alternative", "   ·   Допустимая замена") or ""),
        20,
        285,
        688,
        35
    )
    local input = edit(key, 20, 329, 218)
    button(tr("Explain", "Объяснить"), 246, 329, 152, function()
        db.selected = resolve(input:GetText())
        f.explain = true
        U.Open("moment")
    end)
    button(
        q.intentional and tr("Count again", "Учитывать")
            or tr("Intentional choice", "Осознанный выбор"),
        407,
        329,
        313,
        function()
            if A.Intentional(p, q.seq, not q.intentional) then
                L.Record(p)
                U.Moment(p, A.Point(p, q.index))
            end
        end,
        q.event == "SENT"
    )
    local evidence, advice = q.evidence, q.healer
    local message = why(key, q)
    if not f.explain then
        if evidence and evidence.kind == "execute" and evidence.high then
            message = tr(
                "Target health at request: at most ",
                "Здоровье цели при нажатии — не более "
            ) .. evidence.high .. "%."
        elseif evidence and evidence.kind == "guard" then
            message = tr(
                "The enemy targeted you. Your defensive ability was ready.",
                "Цель атаковала тебя. Защитная способность была доступна."
            )
        elseif evidence and evidence.kind == "area" then
            message = tr(
                "At least three enemies in combat were in range. Actual hits are unknown.",
                "В радиусе было не меньше трёх активных врагов. Число попаданий неизвестно."
            )
        elseif advice and advice.needPct and advice.maxNeedPct then
            message = tr(
                "Health deficit after incoming heals: selected ",
                "Дефицит после входящего лечения у выбранной цели "
            ) .. advice.needPct .. tr("%, largest ", "%, наибольший ") .. advice.maxNeedPct .. "%"
        elseif advice and advice.assigned ~= nil then
            message = advice.assigned
                    and tr(
                        "The selected ally was in your assignment.",
                        "Выбранный союзник входил в назначение."
                    )
                or tr(
                    "The selected ally was outside your assignment.",
                    "Выбранный союзник не входил в назначение."
                )
        elseif advice and advice.manaBefore and advice.cost and advice.reserve then
            message = tr(
                "Mana after cast cost: ",
                "После оплаты лечения останется маны "
            ) .. (advice.manaBefore - advice.cost) .. tr(
                ". Another rank needs ",
                ". Следующее лечение требует "
            ) .. advice.reserve
        end
    end
    label("body", message, 20, 367, 696, 62)
    local valid = spec ~= nil and not q.gap and (q.action or q.castAction) ~= nil
    button(tr("Replay from here", "Переиграть отсюда"), 20, 441, 223, function()
        R.Start("replay", spec, { episode = q, lesson = lesson })
    end, valid)
    button(tr("Similar drill", "Похожая задача"), 252, 441, 222, function()
        if q.healer then
            R.Start("task", spec, { lesson = lesson })
        else
            R.Start("replay", spec, { episode = q, lesson = lesson, branch = true })
        end
    end, valid or (spec ~= nil and q.healer ~= nil))
    local fav = p.focusMS ~= nil
    button(
        fav
                and (f.confirm and tr("Confirm removal", "Подтвердить удаление") or tr(
                    "Remove clip",
                    "Убрать из избранного"
                ))
            or tr("Save episode", "В избранное"),
        483,
        441,
        237,
        function()
            if fav then
                if f.confirm then
                    A.RemoveFavorite(p.id)
                    f.pull, f.point = nil, nil
                    U.Open("archive")
                else
                    f.confirm = true
                    U.Open("moment")
                end
            elseif A.Favorite(p, q.ms, q.seq) then
                Rekili:Print(tr("Episode saved", "Эпизод сохранён"))
            end
        end
    )
    label(
        "small",
        tr(
            "Recorded events end at the selected point. Future actions will be simulated.",
            "Факты до выбранного момента взяты из записи. Дальше начнётся симуляция."
        ),
        20,
        483,
        692,
        37
    )
    button(tr("Archive", "К архиву"), 20, 530, 206, function()
        U.Open("archive")
    end)
    local drill = ns.RaidDrills.byID[tonumber(p.boss)]
    if drill then
        button(tr("Raid drill", "Механики рейда"), 237, 530, 237, function()
            U.Raids(drill.id)
        end)
    end
end
function U.Command(args)
    local mode = args[2]
    if mode == "guide" then
        local id = args[3] and tonumber(args[3]) or (not args[3] and 1084)
        if not ns.RaidDrills.byID[id] then
            return U.Open("raids")
        end
        return U.Open("guide", id)
    end
    if mode == "raid" then
        if not args[3] then
            return U.Open("raids")
        end
        return R.Start("raid", nil, { encounterID = tonumber(args[3]), pack = Rekili:GetActivePack() })
    end
    if mode == "resume" or mode == "task" or mode == "free" or mode == "diagnostic" then
        return R.Start(mode, nil, { pack = Rekili:GetActivePack() })
    end
    if mode == "bind" and args[3] then
        if not R.Bind(T.CurrentSpec(), args[3], args[4]) then
            return Rekili:Print(tr("Invalid training binding", "Проверь учебное назначение"))
        end
        return U.Open("keys")
    end
    if mode == "campaign" then
        mode = "school"
    end
    return U.Open(mode and mode ~= "moment" and pages[mode] and mode or "home")
end
