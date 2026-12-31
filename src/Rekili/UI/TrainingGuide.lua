-- Guided demonstration. Only the explicit Start button creates a scored session.
local _, ns = ...
local A, F, tr = ns.TrainingArena, ns.Facade, ns.CoachText
local ui = ns.RotationEditorTheme.controls
local G = {}
ns.TrainingGuide = G
local chapters = {
    {
        tr("Keep clear of both cones", "Останься у бока"),
        tr(
            "Flame Breath takes 2 s to cast. Let the tank take the frontal hit. Move to the flank before the cast ends and stay clear of the tail.",
            "До огненного дыхания есть 2 с. Оставь передний сектор танку. Выйди на фланг и держись подальше от хвоста."
        ),
    },
    {
        tr("Cross the line of fire", "Пересеки край полосы"),
        tr(
            "On takeoff, find the nearest edge of the breath path. Move across it before the blast, then resume casting.",
            "При взлёте найди ближайший край полосы дыхания. Двигайся поперёк до удара. На безопасной стороне возвращайся к ротации."
        ),
    },
    {
        tr("Leave the glowing cracks", "Сойди с раскалённых трещин"),
        tr(
            "As the target lands, lava erupts through the cracks. Move to solid rock and leave your allies room to escape.",
            "После приземления из трещин бьёт лава. Перейди на целую плиту и оставь союзникам место для выхода."
        ),
    },
}
local duration = 9
local beats = { 1.1, 2.2, 5.3, 6.8, 8.0 }
-- Only the cast duration is real time (Forever EV-0294, Flame Breath).
-- The guide compresses the pull and gaps between attacks.
local breath = 2
local flank = { 1.1, 2.2, 3.45, 6.8, 8.0 }

local function sync(g)
    local s, a = g.view, g.arena
    s.phase, s.guidePaused = g.phase, g.paused and not s.stagePlaying
    local cue = g.drill.cues[g.phase]
    s.guideStage = g.reading
    s.mechanic = not g.reading and g.beat == 2 and cue.kind or nil
    A.Sync(a, s)
    if g.reading then
        local rows = g.drill.stages
        a.middle:SetText(tr("Stage ", "Этап ") .. g.reading .. " / " .. #rows)
        a.alert:SetText(rows[g.reading][1])
        a.mana:SetText(ns.RaidDrills.raids[g.drill.raid].name)
        a.health:SetText(tr("Encounter #", "Встреча №") .. g.drill.id)
        a.resource:Hide()
        a.hp:Hide()
        g.pause.label:SetText(
            s.stagePlaying and tr("Pause", "Пауза")
                or s.stageTime == duration and tr("Replay", "Сначала")
                or tr("Play", "Смотреть")
        )
        return
    end
    a.mana:SetText(g.lair and tr("Impact area", "Зона удара") or tr("Warning", "Угроза"))
    a.mana:SetTextColor(1, 0.65, 0.45)
    a.resource:SetColorTexture(1, 0.27, 0.12, 1)
    a.health:SetText(
        g.lair and tr("Safe position", "Безопасная позиция") or tr("Action", "Действие")
    )
    a.health:SetTextColor(0.52, 1, 0.83)
    a.hp:Show()
    a.hp:SetWidth(225)
    a.middle:SetText(
        (g.lair and tr("Phase ", "Фаза ") or tr("Mechanic ", "Механика ")) .. g.phase .. " / 3"
    )
    g.pause.label:SetText(g.paused and tr("Play", "Смотреть") or tr("Pause", "Пауза"))
    g.heading:SetText(g.lair and chapters[g.phase][1] or cue.correct)
    g.hint:SetText(g.lair and chapters[g.phase][2] or cue.prompt .. "  " .. cue.why)
    for i, b in ipairs(g.chapters) do
        ui.mark(b, i == g.phase)
    end
end

local function progress(g)
    g.line:SetWidth(math.max(1, 716 * g.time / duration))
    local sec = math.floor((g.phase - 1) * duration + g.time)
    g.timecode:SetText(("0:%02d  /  0:27"):format(sec))
    local remaining = flank[2] + breath - g.time
    local casting = g.lair and g.phase == 1 and g.time >= flank[2] and remaining > 0
    if casting then
        local tenths = math.ceil(remaining * 10)
        local label = tr("Flame Breath  ·  %d.%d s", "Огненное дыхание  ·  %d,%d с")
        g.arena.alert:SetText(label:format(math.floor(tenths / 10), tenths % 10))
        g.cast:SetWidth(math.max(1, 220 * remaining / breath))
    elseif g.casting and not g.arena.cue then
        g.arena.alert:SetText("")
    end
    g.cast:SetShown(casting)
    g.casting = casting
end

local function chapter(g, n, seek)
    if seek then
        A.Reset(g.arena)
    end
    g.phase, g.beat, g.time, g.paused = n, 0, 0, false
    sync(g)
    progress(g)
end

-- Stage cards have their own clock. Visiting even a long encounter must
-- preserve the cue, elapsed time and pause state of the mechanics lesson.
local function stageProgress(g)
    local elapsed = (g.reading - 1) * duration + g.view.stageTime
    local total = #g.drill.stages * duration
    g.line:SetWidth(math.max(1, 716 * g.view.stageTime / duration))
    g.stageTimer:SetText(
        ("%d:%02d  /  %d:%02d"):format(
            math.floor(elapsed / 60),
            math.floor(elapsed % 60),
            math.floor(total / 60),
            total % 60
        )
    )
end

local function showStage(g, index)
    g.reading, g.view.stageTime = index, 0
    local rows = g.drill.stages
    local row = rows[index]
    g.stageTitle:SetText(("%d / %d    %s"):format(index, #rows, row[1]))
    g.trigger:SetText(row[2])
    g.description:SetText(row[3])
    g.prev:SetEnabled(index > 1)
    g.next:SetEnabled(index < #rows)
    sync(g)
    stageProgress(g)
end

local function stages(g, active)
    g.stages:SetShown(active)
    g.restart:SetShown(not active)
    g.heading:SetShown(not active)
    g.hint:SetShown(not active)
    g.timecode:SetShown(not active)
    for _, button in ipairs(g.chapters) do
        button:SetShown(not active)
    end
    g.toggle.label:SetText(active and tr("Mechanics", "Механики") or tr("Fight stages", "Ход боя"))
    if active then
        g.resume, g.paused = not g.paused, true
        g.view.stagePlaying = not ns.Learning.Settings().reducedMotion
        g.cast:Hide()
        showStage(g, 1)
    else
        g.reading = nil
        if g.resume ~= nil then
            g.view.stagePlaying, g.view.stageTime = nil, nil
            g.paused, g.resume = not g.resume, nil
            sync(g)
            progress(g)
        end
    end
end

local function updateStages(g, dt)
    local s = g.view
    if not s.stagePlaying then
        A.Update(g.arena, s, 0)
        return
    end
    while dt > 0 and s.stagePlaying do
        local span = math.min(dt, duration - s.stageTime)
        s.stageTime, dt = s.stageTime + span, dt - span
        A.Update(g.arena, s, span)
        if s.stageTime >= duration then
            if g.reading < #g.drill.stages then
                showStage(g, g.reading + 1)
            else
                s.stagePlaying = false
                sync(g)
            end
        end
    end
    stageProgress(g)
end

local function update(g, dt)
    if dt <= 0 then
        return
    end
    if F.InCombatLockdown() then
        ns.TrainerUI.Hide()
        return
    end
    if g.reading then
        updateStages(g, dt)
        return
    end
    if g.paused then
        A.Update(g.arena, g.view, 0)
        return
    end
    while dt > 0 and not g.paused do
        local timeline = g.lair and g.phase == 1 and flank or beats
        local boundary = timeline[g.beat + 1] or duration
        local span = math.min(dt, boundary - g.time)
        A.Update(g.arena, g.view, span)
        g.time, dt = g.time + span, dt - span
        if g.time >= duration then
            if g.phase == 3 then
                g.paused = true
                sync(g)
            else
                chapter(g, g.phase + 1, false)
            end
        elseif g.time >= boundary then
            g.beat = g.beat + 1
            if g.beat == 3 then
                A.Cast(g.arena, g.view, "raid_left", true)
            elseif g.beat ~= 2 then
                A.Cast(g.arena, g.view, g.spell, true)
            end
            sync(g)
        end
    end
    progress(g)
end

function G.New(parent)
    local g = F.CreateFrame("Frame", nil, parent)
    g:SetPoint("TOPLEFT", 14, -113)
    g:SetSize(716, 458)
    g.arena = A.New(g)
    g.arena.frame:ClearAllPoints()
    g.arena.frame:SetPoint("TOPLEFT")
    g.cast = ns.TrainingBoard.tile(g.arena.front, { 1, 0.48, 0.15 })
    g.cast:SetPoint("TOPLEFT", 248, -25)
    g.cast:SetHeight(3)
    for _, band in ipairs({ "base", "line" }) do
        local t = g:CreateTexture(nil, band == "base" and "BACKGROUND" or "ARTWORK")
        t:SetPoint("TOPLEFT", 0, -244)
        t:SetSize(716, 3)
        if band == "base" then
            t:SetColorTexture(0.16, 0.2, 0.24, 1)
        else
            t:SetColorTexture(1, 0.74, 0.33, 1)
        end
        g[band] = t
    end
    g.chapters = {}
    for i, label in ipairs(ns.TrainingLair.chapters) do
        g.chapters[i] = ui.button(g, ("0%d    "):format(i) .. label, (i - 1) * 241, 258, 234, 35, function()
            chapter(g, i, true)
        end)
    end
    g.heading = ui.text(g, "title", "", 5, 299, 555, 34)
    g.timecode = ui.text(g, "small", "", 554, 300, 155, 32, "RIGHT")
    g.hint = ui.text(g, "body", "", 5, 334, 706, 56)
    g.hint:SetWordWrap(true)
    g.pause = ui.button(g, "", 0, 408, 126, 40, function()
        if g.reading then
            g.view.stagePlaying = not g.view.stagePlaying
            if g.view.stageTime == duration then
                showStage(g, 1)
            else
                sync(g)
            end
        elseif g.phase == 3 and g.time == duration then
            chapter(g, 1, true)
        else
            g.paused = not g.paused
            sync(g)
            progress(g)
        end
    end)
    g.restart = ui.button(g, tr("Replay phase", "Повторить фазу"), 135, 408, 174, 40, function()
        chapter(g, g.phase, true)
    end)
    g.back = ui.button(g, tr("Raids", "К рейдам"), 318, 408, 127, 40, function()
        ns.TrainerUI.Raids(g.drill.id)
    end)
    g.start = ui.button(g, tr("Practice", "Начать тренировку"), 454, 408, 262, 40, function()
        ns.TrainingRound.Start("raid", nil, { encounterID = g.drill.id, pack = Rekili:GetActivePack() })
    end)
    ui.mark(g.start, true)
    g.toggle = ui.button(g, "", 454, 408, 107, 40, function()
        stages(g, not g.reading)
    end)
    g.stages = F.CreateFrame("Frame", nil, g)
    g.stages:SetAllPoints(g)
    g.stageTitle = ui.text(g.stages, "title", "", 4, 254, 545, 37)
    g.stageTimer = ui.text(g.stages, "small", "", 554, 254, 155, 37, "RIGHT")
    g.trigger = ui.text(g.stages, "label", "", 4, 291, 706, 34)
    g.trigger:SetWordWrap(true)
    g.description = ui.text(g.stages, "body", "", 4, 326, 706, 74)
    g.description:SetWordWrap(true)
    g.prev = ui.button(g.stages, tr("Prev", "Назад"), 135, 408, 78, 40, function()
        showStage(g, math.max(1, g.reading - 1))
    end)
    g.next = ui.button(g.stages, tr("Next", "Дальше"), 222, 408, 87, 40, function()
        showStage(g, math.min(#g.drill.stages, g.reading + 1))
    end)
    g:SetScript("OnUpdate", update)
    g:SetScript("OnHide", function()
        A.Reset(g.arena)
    end)
    return g
end

function G.Play(g, spec, id)
    local lesson = ns.Training.lessons[spec] and ns.Training.lessons[spec][1]
    local drill = ns.RaidDrills.byID[id or 1084]
    if not lesson or not drill then
        return
    end
    g.drill, g.lair, g.resume = drill, drill.id == 1084, nil
    stages(g, false)
    local hasStages = drill.stages and #drill.stages > 0 or false
    g.toggle:SetShown(hasStages)
    local w = hasStages and 146 or 262
    g.start:ClearAllPoints()
    g.start:SetPoint("TOPLEFT", 716 - w, -408)
    g.start:SetWidth(w)
    g.start.label:SetWidth(w - 8)
    g.start.label:SetText(
        hasStages and tr("Practice", "Тренировка") or tr("Practice", "Начать тренировку")
    )
    g.restart.label:SetText(
        g.lair and tr("Replay phase", "Повторить фазу") or tr("Replay step", "Повторить шаг")
    )
    local titles = g.lair and ns.TrainingLair.chapters or ns.TrainingMechanics.chapters[drill.id]
    for i, button in ipairs(g.chapters) do
        button.label:SetText(("0%d    "):format(i) .. titles[i])
    end
    g.spell = lesson.key
    g.view = {
        guide = true,
        spec = spec,
        plan = { { lesson = 1 } },
        round = 1,
        total = 12,
        lesson = 1,
        phases = 3,
        encounterID = drill.id,
        mode = "raid",
        battle = true,
        status = "active",
        bossHP = 100,
        shield = 0,
        mana = 100,
        maxMana = 100,
        mechanicsRight = 0,
        window = 0,
    }
    g:Show()
    chapter(g, 1, true)
end
