-- Encounter IDs link the catalogue to the archive. The training clock and
-- preview actors are independent of live combat events.
local _, ns = ...
local tr = ns.CoachText
local D = {
    goal = tr(
        "Goal   2 of 3 mechanics and 7 of 9 actions",
        "Цель   2 из 3 механик и 7 из 9 действий"
    ),
    raids = {
        { key = "barrow", name = tr("Barrow Deeps", "Обитель"), size = 10, list = {} },
        { key = "hyjal", name = tr("Hyjal Summit", "Вершина Хиджала"), size = 20, list = {} },
        { key = "lair", name = tr("Onyxia's Lair", "Логово Ониксии"), size = 40, list = {} },
    },
    byID = {},
}
ns.RaidDrills = D

function D.Cue(kind, promptEN, promptRU, correctEN, correctRU, wrongEN, wrongRU, whyEN, whyRU)
    return {
        kind = kind,
        prompt = tr(promptEN, promptRU),
        correct = tr(correctEN, correctRU),
        wrong = tr(wrongEN, wrongRU),
        why = tr(whyEN, whyRU),
    }
end

function D.Add(key, id, nameEN, nameRU, titleEN, titleRU, ...)
    for i, raid in ipairs(D.raids) do
        if raid.key == key then
            local drill = {
                id = id,
                name = tr(nameEN, nameRU),
                title = tr(titleEN, titleRU),
                raid = i,
                index = #raid.list + 1,
                cues = { ... },
            }
            raid.list[drill.index], D.byID[id] = drill, drill
            return
        end
    end
end

function D.Prepare(s, step)
    local cue = D.byID[s.encounterID].cues[step.phase]
    s.prompt, s.rule, s.mechanic = cue.prompt, cue.why, cue.kind
    s.expected = step.swap and "raid_right" or "raid_left"
    s.actions[1] = { key = "raid_left", name = step.swap and cue.wrong or cue.correct, cost = 0, cooldown = 0 }
    s.actions[2] = { key = "raid_right", name = step.swap and cue.correct or cue.wrong, cost = 0, cooldown = 0 }
end

D.Add(
    "lair",
    1084,
    "Onyxia",
    "Ониксия",
    "Lines of fire",
    "Линии огня",
    D.Cue(
        "avoid",
        "The tank holds the front. Where do you attack from?",
        "Танк держит цель перед собой. Откуда атакуешь?",
        "From the flank",
        "Сбоку",
        "Directly behind",
        "Прямо сзади",
        "The frontal cone and the tail sweep both miss the flank.",
        "Сбоку ты вне конуса дыхания и до тебя не дотянется хвост."
    ),
    D.Cue(
        "move",
        "Air phase. A breath attack is lining up along your lane.",
        "Воздушная фаза. Полоса глубокого дыхания проходит через тебя.",
        "Move across the lane",
        "Выйти за край полосы",
        "Run along the lane",
        "Бежать вдоль полосы",
        "Cross the nearest edge before the breath travels down the lane.",
        "Дыхание пройдёт по всей полосе. Ближайший выход из неё сбоку."
    ),
    D.Cue(
        "spread",
        "Landing. Lava cracks flare under your tightly packed group.",
        "Приземление. Под ногами группы раскаляются трещины.",
        "Spread onto solid rock",
        "Разойтись на целые плиты",
        "Stack over the cracks",
        "Собраться на трещине",
        "Eruptions come from the cracks. Leave room for others to move onto safe ground.",
        "Лава бьёт из трещин. Освободи соседям путь на безопасные плиты."
    )
)
