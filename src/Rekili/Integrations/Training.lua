-- Virtual encounters only. No engine simulation, bindings, casts, unit reads or timers.
local _, ns = ...
local T, tr = ns.Training, ns.CoachText
local session
local function db()
    local store = rawget(_G, "RekiliTrainingDB")
    if type(store) ~= "table" or store.version ~= 1 then
        store = { version = 1, books = {} }
        rawset(_G, "RekiliTrainingDB", store)
    end
    return store
end
local function progress(spec)
    local books = db().books
    if not books[spec] then
        books[spec] = { practice = {}, exams = {}, cleared = {}, strengths = {}, goal = 1, attempts = 0 }
    end
    return books[spec]
end
local bosses = {
    tr("Keeper of Embers", "Хранитель углей"),
    tr("Storm Rider", "Всадник бури"),
    tr("Mana Eater", "Пожиратель маны"),
    tr("Mirror Legion", "Зеркальный легион"),
}
local finalName = tr("Master of Echoes", "Хозяин эха")

function T.Tree(spec)
    spec = spec or T.CurrentSpec()
    if not T.lessons[spec] then
        return {}
    end
    local p, tree = progress(spec), {}
    for i, d in ipairs(T.lessons[spec]) do
        -- Movement and resources are independent branches after recognition.
        local open = i == 1 or p.strengths[i] or p.exams[i] or (i < 4 and p.exams[1]) or (p.exams[2] and p.exams[3])
        tree[i] = {
            id = i,
            title = d.title,
            key = d.key,
            unlocked = open or false,
            exam = open and (p.practice[i] or p.strengths[i] or p.exams[i]) or false,
            passed = p.exams[i] or false,
            boss = p.cleared[i] or false,
            bossName = bosses[i],
            diagnostic = p.diagnostic and p.diagnostic[i],
        }
    end
    return tree
end

function T.Book(spec)
    spec = spec or T.CurrentSpec()
    local rows = T.Tree(spec)
    local b = {
        mastered = 0,
        total = #rows,
        achievements = {},
        titles = {},
        bosses = {},
        goal = 1,
        bossUnlocked = false,
        finalUnlocked = false,
    }
    if #rows == 0 then
        return b
    end
    local p = progress(spec)
    b.best, b.goal, b.diagnosed = p.best, p.goal, p.diagnosed
    for i, row in ipairs(rows) do
        if row.passed then
            b.mastered = b.mastered + 1
        end
        if row.boss then
            b.bosses[#b.bosses + 1] = bosses[i]
        end
    end
    b.bossUnlocked = b.mastered > 0
    b.finalUnlocked = #b.bosses == #rows
    if p.diagnosed then
        b.achievements[#b.achievements + 1] = tr("First assessment", "Первая оценка")
    end
    if b.mastered > 0 then
        b.titles[1] = tr("Apprentice", "Ученик")
    end
    if p.perfect then
        b.achievements[#b.achievements + 1] = tr("Flawless exam", "Безупречный экзамен")
    end
    if b.finalUnlocked then
        b.titles[#b.titles + 1] = tr("Challenger", "Претендент")
    end
    if p.final then
        b.bosses[#b.bosses + 1] = finalName
        b.titles[#b.titles + 1] = tr("Master of Rhythm", "Мастер ритма")
        b.achievements[#b.achievements + 1] = tr("Beyond the echoes", "За гранью эха")
    end
    return b
end

function T.RaidBest(spec, id)
    if spec and T.lessons[spec] then
        local best = progress(spec).raids
        return best and best[id]
    end
end

local function record(s)
    local p = progress(s.spec)
    local i = s.lesson
    local won = s.status == "won"
    if s.mode == "raid" then
        p.raids = p.raids or {}
        local old = p.raids[s.encounterID]
        if
            not old
            or (won and not old.won)
            or (
                won == old.won
                and (
                    s.mechanicsRight > old.mechanicsRight
                    or (s.mechanicsRight == old.mechanicsRight and s.score > old.score)
                )
            )
        then
            p.raids[s.encounterID] = { won = won, score = s.score, mechanicsRight = s.mechanicsRight }
        end
        return
    elseif s.mode == "diagnostic" then
        p.diagnosed = true
        p.diagnostic = s.stats
        for id, stat in pairs(s.stats) do
            p.strengths[id] = stat.right == stat.total
        end
    elseif s.mode == "practice" then
        if won then
            p.practice[i] = true
        end
    elseif s.mode == "exam" then
        if won then
            p.exams[i] = true
        end
        if s.score == 100 then
            p.perfect = true
        end
    elseif s.mode == "boss" then
        if won then
            p.cleared[i] = true
        end
    elseif s.mode == "final" then
        if won then
            p.final = true
        end
    else
        return
    end
    if s.mode == "exam" or s.battle then
        p.best = math.max(p.best or 0, s.score)
    end
    local weakest = math.huge
    for id, row in ipairs(T.Tree(s.spec)) do
        if row.unlocked and not row.boss then
            local stat = s.stats[id]
            local rating = stat and stat.right / stat.total or (p.strengths[id] and 1 or 0.5)
            if rating < weakest then
                weakest, p.goal = rating, id
            end
        end
    end
end

-- Seeded, balanced sets prevent a single repeated key from passing a check.
local function random(s, limit)
    s.seed = s.seed * 48271 % 2147483647
    return 1 + s.seed % limit
end
local function schedule(s, lesson, count, phase)
    local start = #s.plan
    for n = 1, count do
        local slot = start + random(s, n)
        s.plan[start + n] = s.plan[slot]
        s.plan[slot] = { lesson = lesson, positive = n % 2 == 1, variant = math.ceil(n / 2), phase = phase }
    end
end
local function copy(t)
    if type(t) ~= "table" then
        return t
    end
    local out = {}
    for k, v in pairs(t) do
        out[k] = copy(v)
    end
    return out
end
local function action(s, key, id, cost)
    for _, a in ipairs(s.actions) do
        if a.key == key then
            return
        end
    end
    if type(key) ~= "string" or key == "" or #s.actions >= 6 then
        return
    end
    id = id or T.ids[key]
    local name = id and id > 0 and ns.ClassCoach and ns.ClassCoach.SpellName(id)
    s.actions[#s.actions + 1] =
        { key = key, id = id, name = name or key:gsub("_", " "), cost = cost or 0, cooldown = s.cooldowns[key] or 0 }
end

local function mageSignal(s, d, step)
    local yes, variant = step.positive, step.variant
    if d.kind == "fire" then
        local strict = s.frontier
        s.charges = (yes or (strict and variant % 3 ~= 0)) and 3 or 2
        s.auraRemaining = (yes or s.charges == 2) and (variant % 2 == 0 and 1.1 or 2.4)
            or (variant % 3 == 1 and 0.8 or 1)
        s.rule = strict
                and tr(
                    "Pyroblast at 3 stacks with more than 1 s left. Otherwise use Fire Blast.",
                    "Огненная глыба при 3 зарядах и остатке больше 1 с. Иначе Огненный взрыв."
                )
            or tr(
                "This profile requires 3 stacks regardless of remaining time.",
                "В этом профиле достаточно 3 зарядов независимо от остатка времени."
            )
        if not strict and yes and variant % 2 == 1 then
            s.auraRemaining = 0.8
        end
        local aura = s.branch and s.episode.auras and s.episode.auras[400625]
        if aura then
            -- Vary one signal and keep the other from the original moment.
            s.charges = aura.count or 0
            s.auraRemaining = (aura.remainsMS or 0) / 1000
            if strict and s.charges == 3 and s.auraRemaining <= 1 then
                s.auraRemaining = 2.4
            else
                s.charges = s.charges == 3 and 2 or 3
            end
            s.expected = s.charges == 3 and (not strict or s.auraRemaining > 1) and d.key or d.other
        end
        s.prompt = tr("Heating Up", "Разогрев")
            .. (" ×%d · %.1f s"):format(s.charges, s.auraRemaining)
            .. " · "
            .. (s.frontier and "Jasnah Frontier" or s.pack)
    elseif d.kind == "arcane" then
        if not s.frontier then
            s.auraRemaining = yes and 0.8 or 0
            s.charges = yes and 1 or 0
            s.prompt = tr("Barrage", "Заградительные стрелы")
                .. (" · %.1f s · "):format(s.auraRemaining)
                .. s.pack
            s.rule = tr(
                "Use missiles while Barrage is active. Otherwise use Wrath.",
                "Пока действует эффект, используй стрелы. Иначе выбирай гнев."
            )
            return
        end
        local aura = s.branch and s.episode.auras and s.episode.auras[400589]
        if aura then
            yes = (aura.remainsMS or 0) <= 1000
            s.expected = yes and d.key or d.other
        end
        local instant = not yes and variant % 2 == 0
        s.charges = 1
        s.auraRemaining = (yes or instant) and 2.4 or 0.8
        s.prompt = tr("Barrage", "Заградительные стрелы")
            .. (" · %.1f s · "):format(s.auraRemaining)
            .. (
                instant and tr("Presence of Mind active", "Величие разума активно")
                or tr("No Presence of Mind", "Без Величия разума")
            )
    elseif d.kind == "frost" then
        local aura = s.branch and s.episode.auras and s.episode.auras[400669]
        if aura then
            yes = aura.count ~= 1
            s.expected = yes and d.key or d.other
        end
        s.charges = (yes or variant % 2 == 1) and 1 or 2
        if s.pack:find("wowsims.com", 1, true) then
            local casting = yes or s.charges == 2
            s.prompt = tr("Fingers of Frost", "Ледяные пальцы")
                .. (" ×%d · "):format(s.charges)
                .. (
                    casting and tr("Casting Frostbolt", "Читается стрела")
                    or tr("Frostbolt finished", "Стрела завершена")
                )
            s.rule = tr(
                "This profile queues Lance on the final charge during Frostbolt.",
                "В этом профиле ставь копьё в очередь на последнем заряде во время чтения стрелы."
            )
            return
        end
        local delay = (yes or s.charges == 2) and 0.1 or 0.5
        s.prompt = tr("Fingers of Frost", "Ледяные пальцы")
            .. (" ×%d · "):format(s.charges)
            .. tr("after Frostbolt", "после стрелы")
            .. (" %.1f s"):format(delay)
            .. tr(" · queue 0.4 s", " · очередь 0,4 с")
    elseif d.kind == "mana" then
        s.mana = yes and 10 + variant % 10 or 20 + variant % 4 * 10
        s.prompt = tr("Safe channel · mana ", "Можно восстановить ману · ") .. s.mana .. "%"
    end
end
local function group(s, step, d)
    local target = random(s, 3)
    s.targets = {}
    for i, name in ipairs({ tr("Tank", "Танк"), tr("Ally", "Союзник"), tr("You", "Вы") }) do
        s.targets[i] = { name = name, hp = i == target and (step.positive and 18 or 44) or 75 + random(s, 25) }
    end
    s.requiredTarget = target
    local patient = s.targets[target]
    local variant = (step.variant - 1) % 4 + 1
    -- In short boss phases rotate the special case instead of adding more rounds.
    if s.battle and variant == 2 and step.phase % 2 == 0 then
        variant = 3
    end
    if d.absorb and step.positive and variant == 2 then
        patient.hp = 100
        s.expected = d.absorb
        s.prompt = patient.name
            .. tr(
                " · lethal hit in 0.6 s · no shield",
                " · смертельный удар через 0,6 с · щита нет"
            )
        s.rule = tr(
            "Shield the marked ally before impact. A heal cannot raise full health.",
            "Прикрой отмеченную цель до удара. Лечение не поднимет здоровье выше максимума."
        )
    elseif d.hot and step.positive and (variant == 3 or (variant == 2 and not d.absorb)) then
        patient.hp = 68
        s.expected = d.hot
        s.prompt = patient.name
            .. tr(" · bleed for 12 s · keep moving", " · кровотечение ещё 12 с · двигайся")
        s.rule = tr(
            "Use instant healing over time on the bleeding ally while moving.",
            "В движении наложи мгновенное периодическое лечение на цель с кровотечением."
        )
    elseif d.group and not step.positive and variant == 3 then
        for _, ally in ipairs(s.targets) do
            ally.hp = 65
        end
        patient.hp = 48
        s.expected = d.group
        s.prompt = tr(
            "Three nearby allies wounded · 4 s safe",
            "Трое ранены и стоят рядом · есть 4 с"
        )
        if d.group == "prayer_of_healing" then
            s.requiredTarget = nil
            s.rule = tr(
                "Heal your whole party with one prayer. No target needed.",
                "Одна молитва лечит твою группу. Выбирать цель не нужно."
            )
        else
            s.rule = tr(
                "Start the group heal on the most injured ally to reach nearby allies.",
                "Начни групповое лечение с самого раненого, чтобы помочь и соседям."
            )
        end
    elseif not step.positive and variant == 2 then
        patient.hp = 70
        s.alternative = d.key
    end
end
local function recorded(s, e)
    s.expected = e.action or e.raw
    s.ungraded = not s.expected
    s.mana, s.maxMana = e.mana or s.mana, e.maxMana or s.maxMana
    local id = s.spec == "MAGE:fire" and 400625 or s.spec == "MAGE:frost" and 400669 or 400589
    local aura = e.auras and e.auras[id]
    s.charges, s.auraRemaining = aura and aura.count or 0, aura and (aura.remainsMS or 0) / 1000 or 0
    s.prompt = tr("Recorded decision", "Решение из боя")
        .. (" · %.1f s · %d/%d"):format((e.ms or 0) / 1000, s.mana, s.maxMana)
    if aura then
        s.prompt = s.prompt .. (" · ×%d · %.1f s"):format(s.charges, s.auraRemaining)
    end
    s.rule = tr(
        "Compare with the saved recommendation. Missing context is not graded.",
        "Сравни с сохранённой подсказкой. Неизвестные условия не оцениваются."
    )
    action(s, s.expected, e.id or (e.castAction == s.expected and e.spell), e.cost)
    if e.castAction then
        action(s, e.castAction, e.spell)
    end
    for _, key in ipairs(e.queue or {}) do
        action(s, key)
    end
    if e.raw then
        action(s, e.raw)
    end
end
-- Recorded costs are in character units. Scale synthetic alternatives to the same pool.
local function replayCosts(s, d)
    local e = s.episode
    for _, a in ipairs(s.actions) do
        if a.key == e.action and e.cost then
            a.cost = e.cost
        elseif a.key == "evocation" then
            a.cost = 0
        else
            a.cost = math.ceil(s.maxMana * (a.key == d.key and 0.12 or 0.04))
        end
    end
end

local function simulation(s)
    -- Time advances by one virtual global cooldown. No subsequent archived result
    -- or health value can establish the right answer on this counterfactual path.
    s.elapsed = s.elapsed + 1.5
    s.auraRemaining = math.max(0, s.auraRemaining - 1.5)
    if s.auraRemaining == 0 then
        s.charges = 0
    end
    s.remaining, s.status, s.feedback = 0, "active", ""
    s.ungraded, s.expected, s.alternative, s.requiredTarget = true, nil, nil, nil
    s.prompt = tr("Simulation +1.5 s", "Симуляция +1,5 с")
        .. (" · %d/%d · ×%d · %.1f s"):format(s.mana, s.maxMana, s.charges, s.auraRemaining)
    s.rule = tr(
        "Practice only. Compare the remaining resource and available actions.",
        "Без оценки. Сравни остаток ресурса и доступные способности."
    )
    local available = false
    for _, a in ipairs(s.actions) do
        a.cooldown = s.cooldowns[a.key] or 0
        a.unaffordable = a.cost > s.mana
        if a.cooldown == 0 and not a.unaffordable then
            available = true
        end
    end
    if not available then
        if #s.actions == 6 then
            table.remove(s.actions)
        end
        local mage = s.spec:find("MAGE:", 1, true)
        if mage and not s.cooldowns.evocation then
            action(s, "evocation")
        else
            s.actions[#s.actions + 1] =
                { key = "wait", name = tr("Wait", "Подождать"), cost = 0, cooldown = 0 }
        end
    end
end

local function assist(s)
    s.recommended, s.hint = nil, ""
    if s.mode == "practice" or s.cards then
        if s.streak < 2 then
            s.recommended = s.expected
        end
        if s.streak < 4 then
            s.hint = s.rule
        end
    end
end

local function prepare(s)
    if s.mode == "replay" and s.round > 1 then
        simulation(s)
        return
    end
    local step = s.plan[s.round]
    local d = T.lessons[s.spec][step.lesson]
    if step.phase ~= s.phase then
        s.phase = step.phase
        if s.battle and not s.encounterID then
            if s.shield > 0 then
                s.bossHP = math.min(100, s.bossHP + 8 * s.shield)
            end
            s.shield = 2
        end
    end
    if s.mode == "diagnostic" then
        s.window = (s.round - 1) % 6 < 3 and 0 or 4
    elseif s.mode == "raid" then
        s.window = step.cue and 7 or 5
    elseif s.battle then
        s.window = math.max(2, 5 - step.phase * 0.5)
    end
    s.title = s.encounter or d.title
    s.charges, s.auraRemaining, s.rule = 0, 0, d.rule
    s.prompt = step.positive and d.yes or d.no
    s.expected = step.positive and d.key or d.other
    s.remaining, s.status, s.feedback = s.window, "active", ""
    s.actions, s.targets, s.requiredTarget = {}, {}, nil
    s.alternative, s.ungraded, s.mechanic = nil, false, nil
    if s.cards then
        local card = s.cards[s.round]
        for k, v in pairs(card) do
            if k ~= "step" then
                s[k] = copy(v)
            end
        end
        if s.ungraded then
            s.expected = nil
        end
        assist(s)
        return
    elseif step.cue then
        ns.RaidDrills.Prepare(s, step)
        assist(s)
        return
    elseif s.mode == "replay" and (not s.branch or d.kind == "heal" or not (s.episode.action or s.episode.raw)) then
        recorded(s, s.episode)
    else
        if s.branch then
            s.mana, s.maxMana = s.episode.mana or s.mana, s.episode.maxMana or s.maxMana
        end
        mageSignal(s, d, step)
        if d.kind == "heal" then
            group(s, step, d)
        elseif d.kind == "tank" and step.positive and step.variant % 2 == 0 then
            s.alternative = d.reserve
            s.prompt = s.prompt .. tr(" · emergency", " · угроза гибели")
        end
        if s.mode == "replay" and s.branch then
            if s.episode.castAction then
                action(s, s.episode.castAction, s.episode.spell)
            end
            if s.episode.action then
                action(s, s.episode.action, s.episode.id, s.episode.cost)
            end
        end
        if s.mode == "free" and d.kind ~= "heal" then
            -- A spent instant or a low reserve changes the next priority.
            if s.cooldowns[s.expected] or s.mana < 12 then
                s.expected = d.other
                s.prompt = s.mana < 12
                        and tr(
                            "Low reserve · use the cheap action",
                            "Мало ресурса · выбери дешёвое действие"
                        )
                    or tr(
                        "Main action recovering",
                        "Основное действие восстанавливается"
                    )
            end
        end
    end
    action(s, d.key, nil, d.key == "evocation" and 0 or 12)
    action(s, d.other, nil, 4)
    if d.hot then
        action(s, d.hot, nil, 7)
        action(s, d.group, nil, 14)
        if d.absorb then
            action(s, d.absorb, nil, 10)
        end
    end
    if d.reserve then
        action(s, d.reserve, nil, 20)
    end
    if s.branch and d.kind ~= "heal" and not s.ungraded then
        if d.kind == "mana" then
            s.mana = math.floor(s.maxMana * s.mana / 100)
        end
        for _, key in ipairs(s.episode.queue or {}) do
            action(s, key)
        end
        s.prompt = tr("Variation · ", "Вариант · ") .. s.prompt
    end
    if s.mode == "replay" then
        replayCosts(s, d)
    end
    assist(s)
end

local counts =
    { task = 3, free = 24, practice = 8, exam = 8, boss = 12, final = 20, raid = 12, diagnostic = 6, replay = 2 }
local windows = { free = 3, exam = 5, boss = 4, final = 3 }
function T.Start(mode, spec, opts)
    opts = opts or {}
    spec = spec or T.CurrentSpec()
    local rows = T.Tree(spec)
    if not counts[mode] or #rows == 0 then
        return nil, tr("Unknown drill", "Неизвестное упражнение")
    end
    local drill = mode == "raid" and ns.RaidDrills.byID[opts.encounterID]
    if mode == "raid" and not drill then
        return nil,
            tr(
                "Unknown encounter. Open /rek trainer raids.",
                "Встреча не найдена. Открой /rek trainer raids."
            )
    end
    local e = opts.episode
    if mode == "replay" and (not e or not (e.action or e.raw or e.castAction)) then
        return nil, tr("No recorded decision", "Нет записанного решения")
    end
    local p = progress(spec)
    local lesson = opts.lesson or (e and T.LessonFor(spec, e.action)) or p.goal
    if mode == "replay" and e.auras and spec == "MAGE:fire" and e.auras[400625] then
        lesson = 1
    end
    local row = rows[lesson]
    if
        not row
        or (mode == "practice" and not row.unlocked)
        or (mode == "exam" and not row.exam)
        or (mode == "boss" and not row.passed)
        or (mode == "final" and not T.Book(spec).finalUnlocked)
    then
        return nil,
            tr("Complete the prerequisite first", "Сначала пройди предыдущее испытание")
    end
    p.attempts = p.attempts + 1
    local seed = math.max(1, math.floor(opts.seed or p.attempts) % 2147483647)
    local pack = (e and e.pack)
        or opts.pack
        or (e and tr("Unknown profile", "Неизвестный профиль") or "Jasnah Frontier")
    local frontier = opts.frontier
    if frontier == nil then
        frontier = pack:lower():find("frontier", 1, true) ~= nil
        if e then
            if e.frontier ~= nil then
                frontier = e.frontier
            elseif type(e.trace) == "string" and e.trace:lower():find("frontier", 1, true) then
                frontier = true
            elseif type(e.trace) == "table" and e.trace.frontier ~= nil then
                frontier = e.trace.frontier
            end
        elseif not frontier and pack:find("Jasnah", 1, true) and Rekili.JasnahFrontier then
            frontier = Rekili.JasnahFrontier()
        end
    end
    local s = {
        spec = spec,
        mode = mode,
        lesson = lesson,
        seed = seed,
        initialSeed = seed,
        pack = pack,
        frontier = frontier,
        episode = copy(e),
        fromReplay = mode == "replay",
        graded = 0,
        branch = mode == "replay" and opts.branch,
        round = 1,
        total = counts[mode],
        correct = 0,
        matched = 0,
        elapsed = 0,
        window = windows[mode] or 0,
        score = 0,
        match = 0,
        phase = 0,
        phases = 1,
        shield = 0,
        bossHP = 100,
        battle = mode == "boss" or mode == "final" or mode == "raid",
        mechanics = 0,
        mechanicsRight = 0,
        mana = 100,
        maxMana = 100,
        cooldowns = {},
        streak = 0,
        target = 1,
        history = {},
        plan = {},
        stats = {},
    }
    if mode == "diagnostic" then
        s.phases = #rows
        for id in ipairs(rows) do
            schedule(s, id, 6, id)
        end
    elseif drill then
        s.encounterID, s.encounter, s.phases = drill.id, drill.title, #drill.cues
        for phase = 1, s.phases do
            -- Vary the cue position without letting it replace a class decision.
            local slot = #s.plan + 1 + random(s, 3)
            schedule(s, lesson, 3, phase)
            table.insert(s.plan, slot, { lesson = lesson, phase = phase, cue = true, swap = random(s, 2) == 1 })
        end
    elseif s.battle then
        s.phases = mode == "final" and 5 or 3
        s.encounter = mode == "final" and finalName or bosses[lesson]
        for phase = 1, s.phases do
            schedule(s, mode == "final" and ((phase - 1) % #rows + 1) or lesson, 4, phase)
        end
    else
        schedule(s, lesson, s.total, 1)
    end
    s.total = #s.plan
    if s.branch then
        local d = T.lessons[spec][lesson]
        local recordedKey = e.action or e.raw
        if recordedKey == d.key or recordedKey == d.other then
            s.plan[1].positive = recordedKey == d.other
        end
    end
    prepare(s)
    session = s
    db().active = s
    return s
end

function T.SetGoal(spec, lesson)
    spec = spec or T.CurrentSpec()
    if not T.Tree(spec)[lesson] then
        return false
    end
    progress(spec).goal = lesson
    return true
end
function T.View()
    return session
end
function T.Close()
    session = nil
    db().active = nil
end
function T.ClearReplay()
    local store = db()
    local cleared = false
    if store.active and (store.active.mode == "replay" or store.active.fromReplay) then
        store.active = nil
        cleared = true
    end
    if session and (session.mode == "replay" or session.fromReplay) then
        session = nil
        cleared = true
    end
    return cleared
end
function T.Pause()
    local s = session
    if s and (s.status == "active" or s.status == "feedback") then
        s.previous, s.status = s.status, "paused"
    end
    return s
end
function T.HasResume()
    local s = db().active
    return s ~= nil and (s.status == "paused" or s.status == "active" or s.status == "feedback")
end
function T.Resume()
    if not T.HasResume() then
        return
    end
    session = db().active
    if session.status == "paused" then
        session.status = session.previous
    end
    return session
end
function T.Select(index)
    if session and session.status == "active" and session.targets[index] then
        session.target = index
    end
end
local function advance(s)
    if s.round < s.total then
        s.round = s.round + 1
        prepare(s)
        return
    end
    local won = not s.score or s.score >= 75
    if s.mode == "exam" then
        local stat = s.stats[s.lesson]
        won = stat.positive >= 3 and stat.negative >= 3
    elseif s.mode == "raid" then
        won = won and s.mechanicsRight >= 2
    elseif s.cards and s.mechanics and s.mechanics > 0 then
        won = (s.graded == 0 or won) and s.mechanicsRight == s.mechanics
    elseif s.battle then
        won = won and s.bossHP == 0 and s.shield == 0
    end
    s.status = won and "won" or "lost"
    s.hint, s.recommended = "", nil
    if not s.cards then
        record(s)
    end
    db().active = nil
end
function T.Next()
    local s = session
    if not s or s.status ~= "feedback" then
        return
    end
    if s.rewind then
        s.status, s.feedback = "active", ""
        assist(s)
    else
        advance(s)
    end
    return s
end
local function snapshot(s)
    -- Store the decision, never the history or the whole archive.
    return {
        step = copy(s.cards and s.cards[s.round].step or s.plan[s.round]),
        mechanic = s.mechanic,
        mana = s.mana,
        maxMana = s.maxMana,
        cooldowns = copy(s.cooldowns),
        actions = copy(s.actions),
        targets = copy(s.targets),
        target = s.target,
        requiredTarget = s.requiredTarget,
        charges = s.charges,
        auraRemaining = s.auraRemaining,
        prompt = s.prompt,
        rule = s.rule,
        expected = s.expected,
        ungraded = s.ungraded,
        alternative = s.alternative,
        title = s.title,
    }
end
local function replayCards(s, cards)
    if #cards == 0 then
        return
    end
    local run = T.Start(
        "task",
        s.spec,
        { lesson = cards[1].step.lesson, seed = s.initialSeed, pack = s.pack, frontier = s.frontier }
    )
    run.fromReplay = s.fromReplay
    run.encounterID = s.encounterID
    run.cards, run.total, run.plan = copy(cards), #cards, {}
    run.branch = true -- Reviewed snapshots must not count towards live transfer.
    for i, card in ipairs(cards) do
        run.plan[i] = copy(card.step)
        run.plan[i].phase = 1
    end
    prepare(run)
    return run
end
function T.RetryPhase(phase)
    if not session then
        return
    end
    local cards = {}
    for _, row in ipairs(session.history) do
        if row.phase == phase then
            cards[#cards + 1] = row.card
        end
    end
    return replayCards(session, cards)
end
function T.Retry(index)
    local s = session
    if not s then
        return
    end
    if index then
        local row = s.history[index]
        if row then
            return replayCards(s, { row.card })
        end
        return
    elseif s.cards then
        return replayCards(s, s.cards)
    end
    return T.Start(s.mode, s.spec, {
        lesson = s.lesson,
        encounterID = s.encounterID,
        pack = s.pack,
        episode = s.episode,
        branch = s.branch,
        seed = s.initialSeed,
        frontier = s.frontier,
    })
end
local function effect(s, a, correct)
    if s.battle and not s.encounterID then
        if correct then
            local damage = s.shield > 0 and 1 or 2
            s.shield = math.max(0, s.shield - 1)
            s.bossHP = math.max(0, s.bossHP - math.ceil(80 * damage / s.total))
        else
            s.bossHP = math.min(100, s.bossHP + 3)
        end
    end
    if not a then
        return
    end
    local d = T.lessons[s.spec][s.plan[s.round].lesson]
    if s.targets[s.target] then
        local t = s.targets[s.target]
        if a.key == d.group then
            for _, ally in ipairs(s.targets) do
                ally.hp = math.min(100, ally.hp + 30)
            end
        elseif a.key == d.absorb then
            t.absorb = 30
        elseif a.key == d.hot then
            t.hot = 12
        else
            t.hp = math.min(100, t.hp + (a.cost == 12 and 32 or 52))
        end
    end
    if a.key == "evocation" then
        s.mana = s.maxMana
    else
        s.mana = math.max(0, s.mana - a.cost)
    end
    if s.mode == "replay" then
        s.cooldowns[a.key] = 1.5
        if a.key == "pyroblast" or a.key == "arcane_missiles" then
            s.charges, s.auraRemaining = 0, 0
        elseif a.key == "ice_lance" then
            s.charges = math.max(0, s.charges - 1)
            if s.charges == 0 then
                s.auraRemaining = 0
            end
        end
        return
    end
    if a.key == s.expected then
        s.charges, s.auraRemaining = 0, 0
    end
    if s.mode == "free" then
        s.mana = math.min(100, s.mana + (d.kind == "heal" and 10 or (a.cost < 12 and 6 or 1)))
        s.cooldowns = {}
        if a.cost == 12 and d.kind ~= "heal" then
            s.cooldowns[a.key] = 1.5
        end
    elseif s.mode ~= "replay" then
        s.mana = math.min(s.maxMana, s.mana + 8)
    end
end
local function answer(s, a)
    local step = s.plan[s.round]
    if s.ungraded then
        local reason = s.rule
        if s.round == 1 and not s.cards then
            reason = tr(
                "No saved recommendation. This choice is not scored.",
                "Нет сохранённой рекомендации. Выбор без оценки."
            )
            s.rule = reason
        end
        s.history[#s.history + 1] = {
            label = a.name,
            ungraded = true,
            phase = s.phase,
            lesson = step.lesson,
            reason = reason,
            card = snapshot(s),
        }
        if s.graded == 0 then
            s.score, s.match = nil, nil
        end
        s.feedback, s.status = reason, "feedback"
        effect(s, a)
        return
    end
    local matched = a and a.key == s.expected or false
    local acceptable = a and a.key == s.alternative or false
    local correct = (matched or acceptable) and (not s.requiredTarget or s.target == s.requiredTarget)
    local expected
    for _, candidate in ipairs(s.actions) do
        if candidate.key == s.expected then
            expected = candidate.name
        end
    end
    local reason = expected .. " · " .. s.rule
    if acceptable then
        reason = tr("Valid alternative. Priority: ", "Допустимый вариант. Приоритет: ")
            .. reason
    end
    if s.requiredTarget then
        reason = s.targets[s.requiredTarget].name .. " · " .. reason
    end
    local label = a and a.name or tr("Time expired", "Время вышло")
    s.feedback = (correct and tr("Correct", "Верно") or label) .. " — " .. reason
    s.streak = correct and s.streak + 1 or 0
    if not s.rewind then
        local timed = s.window > 0
        s.history[#s.history + 1] = {
            label = label,
            correct = correct,
            matched = matched,
            mechanic = s.mechanic,
            timed = timed,
            assisted = s.hint ~= "",
            reason = reason,
            phase = s.phase,
            lesson = step.lesson,
            card = snapshot(s),
        }
        if s.mechanic then
            s.mechanics = s.mechanics + 1
            if correct then
                s.mechanicsRight = s.mechanicsRight + 1
            end
            if s.cards then
                s.status, s.recommended = "feedback", nil
            else
                advance(s)
            end
            return correct
        end
        local stat = s.stats[step.lesson]
            or {
                total = 0,
                right = 0,
                positive = 0,
                negative = 0,
                timed = 0,
                untimed = 0,
                timedRight = 0,
                untimedRight = 0,
            }
        local kind = timed and "timed" or "untimed"
        stat[kind] = stat[kind] + 1
        if correct then
            stat[kind .. "Right"] = stat[kind .. "Right"] + 1
        end
        s.stats[step.lesson] = stat
        stat.total = stat.total + 1
        if matched then
            s.matched = s.matched + 1
        end
        if correct then
            s.correct = s.correct + 1
            stat.right = stat.right + 1
            local kind = step.positive and "positive" or "negative"
            stat[kind] = stat[kind] + 1
        end
        s.graded = (s.graded or (#s.history - 1)) + 1
        s.score = math.floor(100 * s.correct / s.graded)
        s.match = math.floor(100 * s.matched / s.graded)
    end
    s.rewind = s.mode == "practice" and not correct
    if not s.rewind then
        effect(s, a, correct)
    end
    if s.mode == "task" or s.mode == "practice" or s.mode == "replay" then
        s.status = "feedback"
        s.recommended = nil
    else
        s.feedback = ""
        advance(s)
    end
    return correct
end
function T.Answer(key, target)
    local s = session
    if not s or s.status ~= "active" then
        return
    end
    for _, a in ipairs(s.actions) do
        if a.key == key then
            if a.cooldown > 0 then
                return nil, tr("On cooldown · %.1f s", "Восстановление · %.1f с"):format(a.cooldown)
            end
            if a.unaffordable then
                local reason = s.spec:find("^MAGE:") and tr("Not enough mana", "Не хватает маны")
                    or tr("Not enough resource", "Не хватает ресурса")
                return nil, reason .. (" · %d / %d"):format(s.mana, a.cost)
            end
            if target then
                T.Select(target)
            end
            return answer(s, a)
        end
    end
    return nil, tr("Choose a displayed action.", "Выбери одно из действий на экране.")
end
function T.Tick(dt)
    local s = session
    if not s or s.status ~= "active" or dt <= 0 or s.window == 0 then
        return
    end
    while dt > 0 and s.status == "active" and s.window > 0 do
        local part = math.min(dt, s.remaining)
        dt, s.remaining, s.elapsed = dt - part, s.remaining - part, s.elapsed + part
        for _, a in ipairs(s.actions) do
            a.cooldown = math.max(0, a.cooldown - part)
        end
        if s.remaining <= 0 then
            answer(s, nil)
        end
    end
    return s
end
