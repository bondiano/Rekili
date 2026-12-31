-- Only a visible, explicitly started exercise owns input. Never touch the
-- user's bindings or create secure action buttons for virtual spells.
local _, ns = ...
local F, T, L, tr = ns.Facade, ns.Training, ns.Learning, ns.CoachText
local theme = ns.RotationEditorTheme
local ui, arena = theme.controls, ns.TrainingArena
local R = {}
local cardFill, cardEdge = { 0.089, 0.116, 0.16 }, { 0.26, 0.32, 0.4 }
local quietFill, quietEdge = { 0.073, 0.092, 0.127 }, { 0.20, 0.24, 0.31 }
local primaryFill, primaryEdge = { 0.198, 0.142, 0.085 }, { 0.57, 0.428, 0.228 }
ns.TrainingRound = R
local panel, invite, driver, onFlight, offered
local map, held = {}, {}
local draw
local function focused()
    return F.GetCurrentKeyBoardFocus and F.GetCurrentKeyBoardFocus() ~= nil
end
local function unsafe()
    return F.InCombatLockdown() or ns.ClassCoach.Plain(F.UnitAffectingCombat("player")) ~= false
end
local function taxi()
    return ns.ClassCoach.Plain(F.UnitOnTaxi("player")) == true
end
local function enabled()
    return Rekili.DB and Rekili.DB.profile and Rekili.DB.profile.enabled ~= false and not Rekili.Pause
end
local function release(f)
    if f.EnableKeyboard then
        f:EnableKeyboard(false)
    end
    if not F.InCombatLockdown() and f.SetPropagateKeyboardInput then
        f:SetPropagateKeyboardInput(true)
    end
    f.test = false
    wipe(held)
end
local function keysAvailable(f)
    return f.SetPropagateKeyboardInput
        and f.EnableKeyboard
        and F.GetCurrentKeyBoardFocus
        and F.IsShiftKeyDown
        and F.IsControlKeyDown
        and F.IsAltKeyDown
end
local function keyboard(f, on)
    if on and keysAvailable(f) and not unsafe() and not focused() then
        if not f.input then
            f:SetPropagateKeyboardInput(true)
            f:EnableKeyboard(true)
            f.input = true
        end
    elseif f.input then
        release(f)
        f.input = nil
    end
end

function R.Binding(spec, key)
    if key == "raid_left" or key == "raid_right" then
        return key == "raid_left" and "1" or "2"
    end
    local overrides = L.Settings().keys[spec]
    local manual = overrides and overrides[key]
    if manual then
        return manual
    end
    if spec == T.CurrentSpec() then
        return ns.Preparation.Binding(key)
    end
end
local modifiers = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
function R.Bind(spec, key, chord)
    if not spec or not key or key == "raid_left" or key == "raid_right" or not key:match("^[%w_]+$") then
        return false
    end
    local keys = L.Settings().keys
    keys[spec] = keys[spec] or {}
    if not chord or chord == "" then
        keys[spec][key] = nil
        return true
    end
    local base = chord:upper()
    local alt, ctrl, shift = base:find("ALT%-"), base:find("CTRL%-"), base:find("SHIFT%-")
    base = base:gsub("ALT%-", ""):gsub("CTRL%-", ""):gsub("SHIFT%-", "")
    if modifiers[base] or base == "ESCAPE" or base == "ENTER" or base == "TAB" or not base:match("^[%w]+$") then
        return false
    end
    keys[spec][key] = (alt and "ALT-" or "") .. (ctrl and "CTRL-" or "") .. (shift and "SHIFT-" or "") .. base
    return true
end
local function remap(s)
    wipe(map)
    for _, a in ipairs(s.actions) do
        local key = R.Binding(s.spec, a.key)
        if key then
            map[key] = map[key] == nil and a.key or false
        end
    end
end
local function pause()
    if panel and panel:IsShown() then
        T.Pause()
        keyboard(panel, false)
        panel:Hide()
    end
end
function R.ForgetReplay()
    if not panel then
        return
    end
    keyboard(panel, false)
    panel.session = nil
    panel:Hide()
    panel.note:SetText("")
    panel.prompt:SetText("")
    panel.choice:SetText("")
end
function R.Stop()
    pause()
    if invite then
        invite:Hide()
    end
end

-- Each training decision resolves immediately. Play a single client effect,
-- without starting a looping channel or scheduling a hit after the drill.
local mageSounds = {
    arcane_blast = 569185,
    arcane_wrath = 568149,
    arcane_missiles = 569631,
    arcane_explosion = 569210,
    evocation = 568054,
    arcane_power = 568844,
    presence_of_mind = 568796,
    pyroblast = 568733,
    fire_blast = 568461,
    fireball = 569764,
    scorch = 568023,
    combustion = 568343,
    frostbolt = 569765,
    ice_lance = 569403,
    cone_of_cold = 568982,
    ice_barrier = 569018,
    cold_snap = 568083,
    frostfire_bolt = 568429,
}
local function sound(s, key, result)
    local db = L.Settings()
    local file = s.spec:find("^MAGE:") and mageSounds[key]
    if file and db.spellSounds ~= false and F.PlaySoundFile then
        pcall(F.PlaySoundFile, file, "SFX")
    end
    if result ~= nil and db.scoreSounds ~= false and F.PlaySound then
        local kit = not result and 847 or s.status == "won" and 888 or s.streak % 5 == 0 and 878 or 856
        pcall(F.PlaySound, kit, "SFX")
    end
end
local function rejected(reason)
    panel.notice = tr("Not counted · ", "Не засчитано · ") .. reason
    panel.noticeUntil = T.View().elapsed + 1.5
    panel.status:SetText(panel.notice)
end
local function answer(key)
    if unsafe() or focused() or not enabled() or (onFlight and not taxi()) then
        pause()
        return
    end
    local s = T.View()
    if panel.test then
        panel.note:SetText(tr("Detected · ", "Распознано · ") .. key)
    elseif s and s.status == "feedback" then
        rejected(tr("Continue with ", "Продолжи кнопкой ") .. panel.next.label:GetText())
    elseif s and s.status == "active" then
        local result, reason = T.Answer(key)
        if reason then
            return rejected(reason)
        end
        if result ~= nil or s.status == "feedback" then
            sound(s, key, result)
            arena.Cast(panel.arena, s, key, result)
        end
        draw()
    end
end
local function keydown(f, key)
    if not f.input or not f:IsShown() then
        return
    end
    if unsafe() or focused() or not enabled() or (onFlight and not taxi()) then
        pause()
        return
    end
    local chord = (F.IsAltKeyDown() and "ALT-" or "")
        .. (F.IsControlKeyDown() and "CTRL-" or "")
        .. (F.IsShiftKeyDown() and "SHIFT-" or "")
        .. key
    local selected = map[chord]
    local consume = not modifiers[key]
        and key ~= "ENTER"
        and key ~= "ESCAPE"
        and key ~= "TAB"
        and (selected ~= nil or held[key] or f.test or (key == "SPACE" and T.View().status == "feedback"))
    f:SetPropagateKeyboardInput(not consume)
    if not consume then
        if not modifiers[key] and key ~= "ENTER" and key ~= "ESCAPE" and key ~= "TAB" then
            rejected(
                tr(
                    "No action for this key. Click a spell.",
                    "Клавиша без действия. Нажми на заклинание мышью."
                )
            )
        end
        return
    end
    if held[key] then
        return
    end
    held[key] = true
    if key == "SPACE" and T.View().status == "feedback" then
        T.Next()
        draw()
    elseif f.test then
        f.note:SetText(chord .. "  ·  " .. (selected or tr("Check binding", "Проверь назначение")))
    elseif selected then
        answer(selected)
    else
        rejected(tr("Conflicting keys. Click an action.", "Конфликт клавиш. Нажми мышью."))
    end
end
local function move(index)
    local s = T.View()
    panel.index = math.min(#s.history, math.max(1, index))
    draw()
end
local function retry(index, phase)
    if phase then
        T.RetryPhase(phase)
    else
        T.Retry(index)
    end
    panel.index, panel.done = nil, nil
    draw()
end
local function build()
    local f = F.CreateFrame("Frame", "RekiliTrainingRound", UIParent)
    panel = f
    f:Hide()
    f:SetSize(720, 592)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    if type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
        f:SetScale(math.min(1, w / 734, h / 606))
    end
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    theme.Window(f)
    table.insert(_G.UISpecialFrames, f:GetName())
    local function strip(x, y, width, height, r, g, b)
        local t = f:CreateTexture(nil, "BACKGROUND")
        t:SetPoint("TOPLEFT", x, -y)
        t:SetSize(width, height)
        t:SetColorTexture(r, g, b, 1)
        return t
    end
    strip(1, 1, 718, 590, 0.047, 0.061, 0.092)
    strip(1, 1, 718, 47, 0.068, 0.084, 0.118)
    strip(1, 48, 718, 1, 0.65, 0.49, 0.28)
    strip(1, 293, 718, 1, 0.65, 0.49, 0.28)
    theme.Close(f, pause):SetPoint("TOPRIGHT", -10, -10)
    strip(47, 13, 1, 22, 0.65, 0.49, 0.28)
    f.seal = ui.text(f, "number", "", 14, 9, 30, 30, "CENTER")
    f.title = ui.text(f, "hero", "", 55, 6, 443, 35)
    f.round = ui.text(f, "body", "", 502, 8, 160, 32, "RIGHT")
    f.arena = arena.New(f)
    f.prompt = ui.text(f, "title", "", 20, 295, 576, 47)
    f.prompt:SetWordWrap(true)
    f.timer = ui.text(f, "title", "", 583, 296, 117, 44, "RIGHT")
    strip(20, 343, 680, 3, 0.16, 0.19, 0.25)
    f.progress = f:CreateTexture(nil, "ARTWORK")
    f.progress:SetPoint("TOPLEFT", 20, -343)
    f.marks = {}
    for i = 1, 24 do
        local mark = f:CreateTexture(nil, "ARTWORK")
        mark:SetSize(12, 5)
        f.marks[i] = mark
    end
    f.targets, f.actions = {}, {}
    for i = 1, 3 do
        f.targets[i] = ui.button(f, "", 20 + (i - 1) * 230, 352, 220, 28, function()
            T.Select(i)
            draw()
        end)
    end
    for i = 1, 6 do
        f.actions[i] = ui.button(f, "", 0, 0, 220, 48, function(b)
            answer(b.action)
        end)
        f.actions[i].label:SetWordWrap(true)
        f.actions[i].spellIcon = ui.image(f.actions[i], 134400, 8, 7, 34)
        f.actions[i].spellIcon:Hide()
        f.actions[i].detail = ui.text(f.actions[i], "small", "", 48, 27, 165, 18)
        f.actions[i].detail:SetTextColor(0.75, 0.79, 0.87)
        f.actions[i].label:SetJustifyH("LEFT")
    end
    f.note = ui.text(f, "body", "", 24, 428, 672, 57, "CENTER")
    f.note:SetWordWrap(true)
    f.status = ui.text(f, "small", "", 20, 501, 680, 29, "CENTER")
    strip(20, 531, 680, 1, 0.23, 0.24, 0.28)
    f.leave = ui.button(f, tr("Trainer", "К тренеру"), 20, 543, 127, 34, function()
        local s = T.View()
        pause()
        if s and s.encounterID then
            ns.TrainerUI.Raids(s.encounterID)
        else
            ns.TrainerUI.Open("home")
        end
    end)
    f.motion = ui.button(f, "", 157, 543, 152, 34, function()
        local settings = L.Settings()
        settings.reducedMotion = not settings.reducedMotion
        arena.Reset(f.arena)
        draw()
    end)
    f.testButton = ui.button(f, "", 319, 543, 164, 34, function()
        f.test = not f.test
        draw()
    end)
    f.next = ui.button(f, "", 493, 543, 207, 34, function()
        local s = T.View()
        if s.status == "feedback" then
            T.Next()
            draw()
        elseif s.status == "active" then
            T.Pause()
            draw()
        elseif s.status == "paused" then
            T.Resume()
            draw()
        else
            retry()
        end
    end)
    f.previous = ui.button(f, "‹", 20, 354, 42, 34, function()
        move(f.index - 1)
    end)
    f.forward = ui.button(f, "›", 658, 354, 42, 34, function()
        move(f.index + 1)
    end)
    f.choice = ui.text(f, "label", "", 68, 349, 584, 43, "CENTER")
    f.choice:SetWordWrap(true)
    f.drill = ui.button(f, tr("Replay choice", "Повторить выбор"), 132, 394, 220, 32, function()
        retry(f.index)
    end)
    f.phase = ui.button(f, tr("Replay phase", "Повторить фазу"), 368, 394, 220, 32, function()
        retry(nil, T.View().history[f.index].phase)
    end)
    for _, button in ipairs({ f.previous, f.forward, f.testButton, f.leave, f.motion, f.drill, f.phase }) do
        theme.Paint(button, quietFill, quietEdge)
    end
    theme.Paint(f.next, primaryFill, primaryEdge)
    theme.TextColor(f.next.label, { 1, 0.84, 0.54 })
    f:SetScript("OnHide", function()
        arena.Reset(f.arena)
        T.Pause()
        keyboard(f, false)
    end)
    f:SetScript("OnKeyDown", keydown)
    f:SetScript("OnKeyUp", function(_, key)
        held[key] = nil
    end)
    release(f)
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        local s = T.View()
        if unsafe() or focused() or not enabled() or not s or (onFlight and not taxi()) then
            pause()
            return
        end
        if not f.test then
            arena.Update(f.arena, s, dt)
        end
        if s.status == "won" or s.status == "lost" then
            keyboard(f, false)
            return
        end
        if f.test or s.status ~= "active" or s.window == 0 then
            return
        end
        elapsed = elapsed + dt
        local n = s.round
        T.Tick(dt)
        if n ~= s.round or s.status ~= "active" then
            sound(s, nil, false)
            arena.Cast(f.arena, s, nil, false)
        end
        if n ~= s.round or s.status ~= "active" or elapsed >= 0.1 then
            elapsed = 0
            draw(true)
        end
    end)
    return f
end

local function ratio(n, total)
    return total and total > 0 and (n or 0) .. "/" .. total or "—"
end
draw = function(tick)
    local f, s = panel, T.View()
    if not s then
        return
    end
    local done = s.status == "won" or s.status == "lost"
    local active = s.status == "active"
    local rowChanged = f.step ~= s.round or f.session ~= s
    local many = #s.actions > 3
    local party = #s.targets > 0
    local compact = party and many and not done
    if f.session ~= s then
        arena.Reset(f.arena)
    end
    if done and not f.done then
        L.Completed(s)
        f.index = 1
        for i, row in ipairs(s.history) do
            if not row.correct then
                f.index = i
                break
            end
        end
        f.done = true
    end
    if rowChanged or not tick then
        f.step, f.session = s.round, s
        f.notice = nil
        remap(s)
    end
    if not done then
        keyboard(f, active or s.status == "feedback")
    end
    if rowChanged or not tick or done then
        arena.Sync(f.arena, s)
        f.motion.label:SetText(
            f.arena.reduced and tr("Effects off", "Эффекты выкл.")
                or tr("Effects on", "Эффекты вкл.")
        )
        f.seal:SetText(
            s.encounterID and "R"
                or s.mode == "final" and "V"
                or s.battle and ({ "I", "II", "III", "IV" })[s.lesson]
                or "•"
        )
        f.leave.label:SetText(s.encounterID and tr("Raids", "К рейдам") or tr("Trainer", "К тренеру"))
        f.phase.label:SetText(
            s.encounterID and tr("Replay set", "Повторить серию")
                or tr("Replay phase", "Повторить фазу")
        )
        f.title:SetText(s.title)
        f.round:SetText(s.battle and tr("Round  ", "Раунд  ") .. s.round .. " / " .. s.total or "")
        for i, mark in ipairs(f.marks) do
            mark:SetShown(i <= s.total and not compact)
            if i <= s.total then
                mark:ClearAllPoints()
                mark:SetPoint("TOPLEFT", 354 + (i - (s.total + 1) / 2) * 16, -493)
                local row = s.history[i]
                if row and not row.ungraded then
                    if row.correct then
                        mark:SetColorTexture(0.32, 0.85, 0.77)
                    else
                        mark:SetColorTexture(1, 0.38, 0.28)
                    end
                elseif i == s.round or row then
                    mark:SetColorTexture(1, 0.83, 0.49)
                else
                    mark:SetColorTexture(0.25, 0.3, 0.38)
                end
            end
        end
    end
    local timed = s.window > 0 and not done
    local timer = timed and ("%.1f"):format(s.remaining) .. tr(" s", " с") or tr("Untimed", "Без таймера")
    f.timer:SetText(done and "" or timer:gsub("(%d)%.(%d)", tr("%1.%2", "%1,%2")))
    local fraction = timed and s.remaining / s.window or s.round / s.total
    f.progress:SetSize(math.max(1, 680 * fraction), 3)
    if timed and fraction <= 0.25 then
        f.timer:SetTextColor(1, 0.48, 0.31)
        f.progress:SetColorTexture(1, 0.4, 0.22, 1)
    else
        f.timer:SetTextColor(0.99, 0.83, 0.52)
        f.progress:SetColorTexture(0.38, 0.82, 0.8, 1)
    end
    if rowChanged or not tick or done then
        local prompt = s.status == "paused" and tr("Paused", "Пауза") or s.prompt
        f.prompt:SetText((prompt:gsub("(%d)%.(%d) s", tr("%1.%2 s", "%1,%2 с"))))
    end
    local height = compact and 38 or many and 43 or party and 51 or 64
    local top = party and 382 or many and 353 or 361
    local noteTop = done and 429 or top + height + (many and height + 5 or 0) + 3
    if rowChanged or not tick or done then
        f.note:ClearAllPoints()
        f.note:SetPoint("TOPLEFT", 24, -noteTop)
        f.note:SetHeight((compact and 504 or 487) - noteTop)
        theme.Type(f.note, (many or party) and "small" or "body")
    end
    for i, b in ipairs(f.targets) do
        local target = s.targets[i]
        b:SetShown(not done and target ~= nil)
        if target then
            local effect = target.absorb and tr(" · Shield +", " · Щит +") .. target.absorb
                or target.hot and tr(" · HoT ", " · Лечение ") .. target.hot .. tr(" s", " с")
                or ""
            b.label:SetText(target.name .. " · " .. target.hp .. "%" .. effect)
            b:SetEnabled(active)
            ui.mark(b, i == s.target)
        end
    end
    for i, b in ipairs(f.actions) do
        local a = s.actions[i]
        b:SetShown(not done and a ~= nil)
        if a then
            if rowChanged or not tick then
                local index = (i - 1) % 3
                local line = math.floor((i - 1) / 3)
                local columns = math.min(3, #s.actions - 3 * line)
                local width = math.min(335, math.floor(690 / columns) - 10)
                local left = 20 + math.floor((690 - (width + 10) * columns) / 2)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", left + index * (width + 10), -(top + line * (height + 5)))
                b:SetSize(width, height)
                local info = a.id and ns.ClassCoach.Plain(F.C_Spell.GetSpellInfo(a.id))
                local icon = info and ns.ClassCoach.Plain(info.iconID)
                b.spellIcon:SetShown(icon ~= nil)
                if icon then
                    b.spellIcon:SetTexture(icon)
                end
                b.label:ClearAllPoints()
                local size = height - 14
                b.spellIcon:SetSize(size, size)
                local inset = icon and size + 20 or 12
                theme.Type(b.label, many and "label" or "body")
                b.label:SetPoint("TOPLEFT", inset, -2)
                b.label:SetSize(width - inset - 8, height - 19)
                b.detail:ClearAllPoints()
                b.detail:SetPoint("TOPLEFT", inset, -(height > 54 and 34 or height - 19))
                b.detail:SetWidth(width - inset - 8)
            end
            local chord = R.Binding(s.spec, a.key)
            local label = f.input and chord and (map[chord] and chord or "!") or tr("Click", "Мышь")
            local cd = a.cooldown > 0 and (" · %.1f"):format(a.cooldown) .. tr(" s", " с") or ""
            b.action = a.key
            b.label:SetText(a.name)
            b.detail:SetText(
                s.mechanic and (label .. tr("   ·   Raid action", "   ·   Действие в рейде"))
                    or label .. tr("   ·   Cost ", "   ·   Цена ") .. a.cost .. cd
            )
            -- A dimmed spell still explains why it cannot be used when clicked.
            b:SetEnabled(active or s.status == "feedback")
            ui.mark(b, s.recommended == a.key)
            if s.recommended ~= a.key then
                theme.Paint(b, cardFill, cardEdge)
            end
            b:SetAlpha(active and (f.test or (a.cooldown <= 0 and not a.unaffordable)) and 1 or 0.6)
        end
    end
    local note = f.test
            and tr(
                "Press a key to test it. The timer is paused.",
                "Нажми клавишу для проверки. Таймер остановлен."
            )
        or s.status == "feedback" and s.feedback
        or s.hint
    f.previous:SetShown(done)
    f.forward:SetShown(done)
    f.choice:SetShown(done)
    f.drill:SetShown(done)
    f.phase:SetShown(done and s.battle or false)
    f.testButton:SetShown(active and f.input or false)
    f.testButton.label:SetText(
        f.test and tr("Back to drill", "К упражнению")
            or tr("Test keys", "Проверить клавиши")
    )
    if done then
        local row = s.history[f.index]
        f.prompt:SetText(
            (s.mode == "replay" or s.fromReplay) and tr("Simulation complete", "Симуляция завершена")
                or s.status == "won" and tr("Goal reached", "Цель достигнута")
                or tr("One more attempt", "Ещё одна попытка")
        )
        if row then
            f.choice:SetText(
                f.index
                    .. " / "
                    .. #s.history
                    .. "   ·   "
                    .. (s.encounterID and tr("Set ", "Серия ") or tr("Phase ", "Фаза "))
                    .. row.phase
                    .. "   ·   "
                    .. row.label
                    .. (row.ungraded and "   —" or row.correct and "   +" or "   ×")
            )
            f.previous:SetEnabled(f.index > 1)
            f.forward:SetEnabled(f.index < #s.history)
            note = row.reason
            local st = s.stats[row.lesson]
            if s.mode == "diagnostic" and st then
                note = note
                    .. "\n"
                    .. tr("Choice ", "Выбор ")
                    .. ratio(st.untimedRight, st.untimed)
                    .. tr(" · In time ", " · Вовремя ")
                    .. ratio(st.timedRight, st.timed)
            end
        end
    end
    if done then
        f.drill:ClearAllPoints()
        f.drill:SetPoint("TOPLEFT", s.battle and 132 or 250, -394)
    end
    if active and s.mode == "raid" and (not note or note == "") then
        local last = s.history[#s.history]
        note = last and last.mechanic and last.reason
            or s.mechanic and tr(
                "Choose a response before the timer expires.",
                "Выбери действие до конца отсчёта."
            )
            or ns.RaidDrills.goal
    elseif active and s.battle and (not note or note == "") then
        local shield = s.shield > 0
                and tr("Hits to break the shield  ", "Ударов до снятия щита  ") .. s.shield
            or tr("Shield down  ·  Full damage", "Щит снят  ·  Полный урон")
        note = shield .. tr("     ·     Streak  ", "     ·     Верно подряд  ") .. s.streak
    end
    f.note:SetText(note or "")
    local status = tr("Skill ", "Навык ")
        .. ratio(s.correct, s.graded or #s.history)
        .. tr("   ·   Rotation match ", "   ·   Совпадение с ротацией ")
        .. (s.match and (s.graded or #s.history) > 0 and s.match .. "%" or "—")
    if s.encounterID then
        status = tr("Mechanics ", "Механики ") .. ratio(s.mechanicsRight, s.mechanics) .. "   ·   " .. status
    end
    if s.mode == "replay" or s.fromReplay then
        status = tr(
            "Simulation from the saved choice. Other players' reactions are unknown.",
            "От выбора начинается симуляция. Действия союзников неизвестны."
        )
    end
    if f.notice and s.elapsed >= f.noticeUntil then
        f.notice = nil
    end
    f.status:SetText(f.notice or status)
    f.next.label:SetText(
        active and tr("Pause", "Пауза")
            or s.status == "paused" and tr("Resume", "Продолжить")
            or done and tr("Full retry", "Новая попытка")
            or s.rewind and tr("Rewind", "Вернуться к выбору")
            or f.input and tr("Next   ·   Space", "Далее   ·   Пробел")
            or tr("Next", "Далее")
    )
end

function R.Start(mode, spec, opts)
    if unsafe() or not enabled() then
        return Rekili:Print(
            tr(
                "Enable Rekili and start outside combat.",
                "Включи Rekili и начни тренировку вне боя."
            )
        )
    end
    local s, err
    if mode == "resume" then
        s = T.Resume()
    else
        s, err = T.Start(mode, spec, opts)
    end
    if not s then
        if err then
            Rekili:Print(err)
        end
        return
    end
    ns.TrainerUI.Hide()
    if invite then
        invite:Hide()
    end
    onFlight = taxi()
    local f = panel or build()
    f.done, f.index, f.test = nil, nil, false
    arena.Reset(f.arena)
    f:Show()
    draw()
    return f
end

local function prompt()
    if not invite then
        local f = F.CreateFrame("Frame", "RekiliTrainingInvite", UIParent)
        invite = f
        f:SetSize(378, 109)
        f:SetPoint("TOP", UIParent, "TOP", 0, -115)
        theme.Window(f)
        f.label = ui.text(f, "body", "", 14, 9, 350, 48, "CENTER")
        f.label:SetWordWrap(true)
        f.go = ui.button(f, "", 14, 63, 131, 30, function()
            R.Start(T.HasResume() and "resume" or "task", nil, { pack = Rekili:GetActivePack() })
        end)
        ui.button(f, tr("Modes", "Режимы"), 153, 63, 103, 30, function()
            f:Hide()
            ns.TrainerUI.Open("home")
        end)
        ui.button(f, tr("Later", "Позже"), 264, 63, 100, 30, function()
            f:Hide()
        end)
    end
    local row = T.Tree()[T.Book().goal]
    invite.label:SetText(
        T.HasResume()
                and tr(
                    "Resume your saved drill in flight?",
                    "Продолжить прерванное упражнение в полёте?"
                )
            or (row and row.title or "")
                .. tr(" · 3 choices, about a minute", " · 3 решения, около минуты")
    )
    invite.go.label:SetText(T.HasResume() and tr("Resume", "Продолжить") or tr("Start", "Начать"))
    invite:Show()
end
function R.CheckFlight()
    if not taxi() then
        if onFlight then
            pause()
        end
        offered, onFlight = nil, nil
        if invite then
            invite:Hide()
        end
        return
    end
    if not enabled() or unsafe() then
        R.Stop()
        return
    end
    if panel and panel:IsShown() then
        onFlight, offered = true, true
        return
    end
    if not offered and not focused() and T.CurrentSpec() and L.Settings().flight ~= false then
        offered = true
        prompt()
    end
    return invite
end
ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if driver then
        return
    end
    driver = F.CreateFrame("Frame")
    local left = 0
    driver:SetScript("OnUpdate", function(_, dt)
        left = left - dt
        if left <= 0 then
            left = 0.25
            R.CheckFlight()
            ns.TrainerUI.Pins()
        end
    end)
end)
ns.RegisterEvent("PLAYER_REGEN_DISABLED", R.Stop)
ns.RegisterEvent("PLAYER_LEAVING_WORLD", R.Stop)
ns.RegisterEvent("PLAYER_LOGOUT", R.Stop)
ns.RegisterEvent("PLAYER_CONTROL_GAINED", R.CheckFlight)
ns.RegisterEvent("PLAYER_CONTROL_LOST", R.CheckFlight)
