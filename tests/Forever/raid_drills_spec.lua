local fire, lair = "MAGE:fire", 1084
local function fixture(saved, russian)
    local env = { RekiliTrainingDB = saved, Rekili = {} }
    env._G = env
    setmetatable(env, { __index = _G })
    local ns = {
        CoachText = function(en, ru)
            if russian then
                return ru
            end
            return en
        end,
    }
    for _, name in ipairs({
        "TrainingLessons",
        "RaidDrills",
        "RaidDrillsBarrow",
        "RaidDrillsHyjal",
        "RaidDisplays",
        "RaidStages",
        "Training",
    }) do
        setfenv(assert(loadfile("src/Rekili/Integrations/" .. name .. ".lua")), env)("Rekili", ns)
    end
    return ns.Training, ns.RaidDrills.byID, env, ns.RaidDrills.raids
end

local function start(t, spec, id)
    return assert(t.Start("raid", spec or fire, { encounterID = id or lair, seed = 7 }))
end

local function play(t, s, missMechanics, missSpells)
    for _ = 1, s.total do
        if s.status ~= "active" then
            break
        end
        local key = s.expected
        if s.mechanic and s.mechanics < (missMechanics or 0) then
            key = key == "raid_left" and "raid_right" or "raid_left"
        elseif not s.mechanic and s.graded < (missSpells or 0) then
            key = s.actions[1].key == key and s.actions[2].key or s.actions[1].key
        end
        t.Answer(key, s.requiredTarget)
        if s.status == "feedback" then
            assert.equals("task", s.mode)
            t.Next()
        end
    end
    assert.equals(s.total, #s.history)
    return s
end

describe("Raid drills", function()
    it("lists each exercise once with two distinct, localized responses per cue", function()
        for _, ru in ipairs({ false, true }) do
            local _, byID, _, raids = fixture(nil, ru)
            local seen = {}
            assert.equals(3, #raids)
            for i, count in ipairs({ 9, 13, 1 }) do
                assert.equals(count, #raids[i].list)
                for j, drill in ipairs(raids[i].list) do
                    assert.is_nil(seen[drill.id])
                    seen[drill.id] = true
                    assert.equals(drill, byID[drill.id])
                    assert.equals(i, drill.raid)
                    assert.equals(j, drill.index)
                    assert.is_string(drill.title)
                    assert.is_string(drill.name)
                    assert.equals(3, #drill.cues)
                    for _, cue in ipairs(drill.cues) do
                        for _, field in ipairs({ "kind", "prompt", "correct", "wrong", "why" }) do
                            assert.is_truthy(cue[field] and cue[field]:find("%S"), drill.id .. " " .. field)
                        end
                        assert.are_not.equal(cue.correct, cue.wrong)
                    end
                end
            end
        end
    end)

    it("matches the Russian phase cards to their encounters and the active commander", function()
        local _, byID = fixture(nil, true)
        local total = 0
        for id, drill in pairs(byID) do
            if id ~= lair then
                assert.is_truthy(drill.creatures[1])
                assert.is_true(#drill.stages > 0)
                for i, stage in ipairs(drill.stages) do
                    assert.equals(3, #stage)
                    for _, text in ipairs(stage) do
                        assert.is_truthy(text:find("%S"))
                    end
                    if id == 3339 then
                        local commander = drill.labels[(i - 1) % 3 + 1]
                        assert.equals(commander, stage[1]:sub(1, #commander))
                    end
                    total = total + 1
                end
            end
        end
        assert.equals(55, total)
    end)

    it("covers every Forever raid encounter and all specializations without campaign credit", function()
        local t, byID = fixture()
        local ids = { lair }
        for id = 3483, 3491 do
            ids[#ids + 1] = id
        end
        for id = 3337, 3349 do
            ids[#ids + 1] = id
        end
        local specs = t.Specs()
        assert.equals(28, #specs)
        for i, spec in ipairs(specs) do
            local id = ids[(i - 1) % #ids + 1]
            local drill = assert(byID[id])
            assert.equals(3, #drill.cues)
            local before = t.Book(spec)
            local s = start(t, spec, id)
            assert.equals(12, s.total)
            assert.is_nil(s.mechanic)
            assert.equals("won", play(t, s).status, spec)
            local phases = {}
            for n, row in ipairs(s.history) do
                assert.equals(math.ceil(n / 4), row.phase)
                if row.mechanic then
                    assert.equals(drill.cues[row.phase].kind, row.mechanic)
                    assert.is_nil(phases[row.phase])
                    phases[row.phase] = true
                    assert.is_nil(row.card.requiredTarget)
                    assert.equals(0, #row.card.targets)
                    assert.equals("raid_left", row.card.actions[1].key)
                    assert.equals("raid_right", row.card.actions[2].key)
                end
            end
            assert.same({ true, true, true }, phases)
            assert.equals(3, s.mechanicsRight)
            assert.equals(9, s.graded)
            assert.equals(9, s.stats[1].total)
            assert.equals(100, s.match)
            assert.same(before, t.Book(spec))
        end
    end)

    it("requires both mechanics and rotation accuracy and retains wins per encounter and spec", function()
        local t = fixture()
        local s = play(t, start(t), 3)
        assert.equals("lost", s.status)
        assert.equals(0, s.mechanicsRight)
        assert.equals(100, s.score)
        assert.equals(100, s.match)
        assert.equals("lost", play(t, start(t), 0, 3).status)
        local win = play(t, start(t), 1, 2)
        assert.equals("won", win.status)
        assert.equals(77, win.score)
        assert.equals(77, win.match)
        play(t, start(t), 2)
        local best = t.RaidBest(fire, lair)
        assert.is_true(best.won)
        assert.equals(2, best.mechanicsRight)
        assert.equals(77, best.score)
        assert.is_nil(t.RaidBest("MAGE:frost", lair))
        assert.is_nil(t.RaidBest(fire, 3488))
    end)

    it("preserves a paused hazard across reload and accounts for every subsequent timeout", function()
        local t, _, env = fixture()
        local s = start(t)
        for _ = 1, 3 do
            if s.mechanic then
                break
            end
            t.Answer(s.expected)
        end
        assert.is_string(s.mechanic)
        assert.is_nil(t.Start("raid", fire, { encounterID = -1 }))
        assert.equals(s, t.View())
        t.Tick(0.5)
        local remaining, correct = s.remaining, s.correct
        t.Pause()
        t.Tick(100)
        t = fixture(env.RekiliTrainingDB)
        assert.equals(remaining, t.Resume().remaining)
        t.Tick(200)
        assert.equals("lost", s.status)
        assert.equals(12, #s.history)
        assert.equals(3, s.mechanics)
        assert.equals(0, s.mechanicsRight)
        assert.equals(9, s.graded)
        assert.equals(correct, s.correct)
        assert.is_false(t.HasResume())
    end)

    it("replays the whole seeded run, a phase or a single hazard without changing the saved result", function()
        local t = fixture()
        local s = play(t, start(t), 3)
        local retry = t.Retry()
        assert.equals(lair, retry.encounterID)
        assert.same(s.plan, retry.plan)
        play(t, retry, 3)
        local phase = t.RetryPhase(2)
        assert.equals(4, phase.total)
        play(t, phase)
        assert.equals(3, phase.graded)
        assert.equals(1, phase.mechanicsRight)
        for index, row in ipairs(phase.history) do
            if row.mechanic then
                local one = t.Retry(index)
                assert.equals(row.mechanic, one.mechanic)
                assert.same(row.card.actions, one.actions)
                assert.equals(1, one.total)
                play(t, one)
                assert.equals(0, one.graded)
                assert.equals(1, one.mechanicsRight)
            end
        end
        assert.is_false(t.RaidBest(fire, lair).won)
    end)
end)
