local fire = "MAGE:fire"
local function fixture(saved)
    local env = {
        RekiliTrainingDB = saved,
        Rekili = {
            Engine = {
                Registry = {
                    SpecShareKey = function()
                        return fire
                    end,
                },
                Output = {
                    status = {},
                },
            },
        },
    }
    env._G = env
    setmetatable(env, { __index = _G })
    local ns = {
        CoachText = function(en)
            return en
        end,
    }
    for _, name in ipairs({ "TrainingLessons", "Training" }) do
        setfenv(assert(loadfile("src/Rekili/Integrations/" .. name .. ".lua")), env)("Rekili", ns)
    end
    return ns.Training, env
end
local function play(t, choose)
    local s = t.View()
    for _ = 1, 100 do
        if s.status == "active" then
            local key = choose and choose(s) or s.expected
            if s.ungraded then
                for _, a in ipairs(s.actions) do
                    if a.cooldown == 0 and not a.unaffordable then
                        key = a.key
                        break
                    end
                end
            end
            t.Answer(key, s.requiredTarget)
        elseif s.status == "feedback" then
            t.Next()
        else
            return s
        end
    end
    error("Encounter stalled")
end

describe("Isolated training", function()
    it("runs every baseline including triage without live game APIs", function()
        local t = fixture()
        assert.equals(28, #t.Specs())
        local healers = 0
        for _, spec in ipairs(t.Specs()) do
            for _, mode in ipairs({ "task", "free", "diagnostic", "practice", "exam", "boss", "final" }) do
                local s = assert(t.Start(mode, spec, { lesson = 1, seed = 12 }))
                if mode == "task" and #s.targets > 0 then
                    healers = healers + 1
                end
                for _, a in ipairs(s.actions) do
                    assert.is_number(a.id)
                end
                assert.is_string(s.prompt)
                assert.equals("won", play(t).status, spec .. " " .. mode)
                if mode == "boss" and #t.Tree(spec) > 1 then
                    break
                end
            end
        end
        assert.equals(5, healers)
    end)
    it("distinguishes spell match from a bad triage choice", function()
        local t = fixture()
        local s = t.Start("task", "PRIEST:holy")
        assert.is_false(t.Answer(s.expected, s.requiredTarget % 3 + 1))
        assert.equals(0, s.score)
        assert.equals(100, s.match)
        assert.is_nil(t.Answer(s.expected))
        assert.equals(1, #s.history)
    end)
    it("exposes the strict Frontier cutoff and profile difference with counterexamples", function()
        local t = fixture()
        local seen = {}
        for _, pack in ipairs({ "Jasnah Frontier", "Fire (wowsims.com)" }) do
            t.Start("practice", fire, { pack = pack })
            play(t, function(s)
                local pyro = s.charges == 3 and (pack ~= "Jasnah Frontier" or s.auraRemaining > 1)
                assert.equals(pyro and "pyroblast" or "fire_blast", s.expected)
                seen[pack .. s.charges .. ":" .. s.auraRemaining] = true
            end)
        end
        for _, key in ipairs({
            "Jasnah Frontier3:0.8",
            "Jasnah Frontier3:1",
            "Jasnah Frontier2:2.4",
            "Fire (wowsims.com)3:0.8",
        }) do
            assert.is_true(seen[key], key)
        end
    end)
    it("fades guidance, rewinds and only scores the initial choice", function()
        local t = fixture()
        local s = t.Start("practice")
        assert.equals(s.expected, s.recommended)
        for _ = 1, 4 do
            t.Answer(s.expected)
            t.Next()
        end
        assert.is_nil(s.recommended)
        assert.equals("", s.hint)
        local prompt = s.prompt
        assert.is_false(t.Answer(s.expected == "pyroblast" and "fire_blast" or "pyroblast"))
        t.Next()
        assert.equals(prompt, s.prompt)
        assert.equals(s.expected, s.recommended)
        t.Answer(s.recommended)
        t.Next()
        assert.equals(5, #s.history)
        assert.equals(4, s.correct)
    end)
    it("keeps the virtual clock paused across reloads and retries a missed moment independently", function()
        local t, env = fixture()
        local s = t.Start("free")
        t.Tick(1.25)
        t.Pause()
        t.Tick(80)
        assert.equals(1.75, s.remaining)
        local resumed = fixture(env.RekiliTrainingDB)
        assert.is_true(resumed.HasResume())
        resumed.Resume()
        resumed.Tick(5)
        assert.equals(2, #s.history)
        resumed.Tick(100)
        assert.equals("lost", s.status)
        local retry = resumed.Retry(2)
        assert.equals(s.history[2].card.prompt, retry.prompt)
        assert.equals("won", play(resumed).status)
        assert.equals(0, resumed.Book().mastered)
        assert.is_false(resumed.HasResume())
    end)
    it("branches on spent cooldowns and available resources", function()
        local t = fixture()
        local s = t.Start("free", fire, { seed = 4 })
        local initial = s.prompt
        t.Answer("pyroblast")
        assert.equals(89, s.mana)
        assert.equals(1.5, s.actions[1].cooldown)
        assert.is_nil(t.Answer("pyroblast"))
        local other = t.Retry()
        assert.equals(initial, other.prompt)
        t.Answer("fire_blast")
        assert.equals(100, other.mana)
        assert.equals(0, other.actions[1].cooldown)
    end)
    it("gates exams and bosses by independent evidence per spec", function()
        local t = fixture()
        assert.is_nil(t.Start("final"))
        assert.is_nil(t.Start("exam"))
        assert.is_nil(t.Start("boss"))
        t.Start("diagnostic")
        play(t)
        assert.is_true(t.Tree()[4].exam)
        t.Start("exam")
        assert.equals(
            "lost",
            play(t, function()
                return "pyroblast"
            end).status
        )
        for i = 1, 4 do
            t.Start("exam", fire, { lesson = i })
            assert.equals("won", play(t).status)
            t.Start("boss", fire, { lesson = i })
            assert.equals("won", play(t).status)
        end
        assert.is_true(t.Book().finalUnlocked)
        t.Start("final")
        local s = play(t)
        assert.equals(5, s.phase)
        assert.equals(0, s.bossHP)
        assert.equals(100, t.Book().best)
        assert.equals(5, #t.Book().bosses)
        assert.equals(3, #t.Book().titles)
        assert.equals(0, t.Book("MAGE:frost").mastered)
    end)
    it("preserves archived options and numeric ranks without mutating the source", function()
        local t = fixture()
        local e = {
            action = "scorch_rank1",
            castAction = "scorch_rank1",
            spell = 2948,
            queue = { "scorch_rank1", "fireball" },
            mana = 380,
            maxMana = 500,
            auras = { [400625] = { count = 3, remainsMS = 900 } },
        }
        local s = t.Start("replay", fire, { episode = e })
        assert.equals(2948, s.actions[1].id)
        assert.equals("fireball", s.actions[2].key)
        assert.equals(0.9, s.auraRemaining)
        assert.equals(380, s.mana)
        e.queue[2] = "changed"
        assert.equals("fireball", s.episode.queue[2])
        t.Answer("fireball")
        assert.equals(380, e.mana)
        assert.equals(3, e.auras[400625].count)
    end)
end)

describe("Campaign and restored encounters", function()
    it("separates recall from speed and stops the clock before the next untimed block", function()
        local t = fixture()
        local s = t.Start("diagnostic")
        t.Tick(100)
        assert.equals(1, s.round)
        for _ = 1, 3 do
            t.Answer(s.expected)
        end
        t.Tick(100)
        assert.equals(7, s.round)
        assert.equals(3, s.stats[1].untimedRight)
        assert.equals(0, s.stats[1].timedRight)
        assert.equals(3, s.stats[1].timed)
        play(t)
        assert.equals(1, t.Book().goal)
        assert.equals(3, t.Tree()[1].diagnostic.untimedRight)
        assert.is_false(t.Tree()[1].exam)
        assert.is_true(t.Tree()[2].exam)
    end)
    it("credits safe alternatives without pretending they match", function()
        local t = fixture()
        for _, spec in ipairs({ "WARRIOR:protection", "PRIEST:holy" }) do
            local s = t.Start("diagnostic", spec)
            play(t, function(run)
                return run.alternative or run.expected
            end)
            assert.equals(100, s.score)
            assert.is_true(s.match < 100)
        end
    end)
    it("rehearses an entire phase without granting boss or mastery credit", function()
        local t = fixture()
        t.Start("diagnostic")
        play(t)
        t.Start("exam")
        play(t)
        local fight = t.Start("boss", fire, { lesson = 1 })
        t.Tick(100)
        assert.equals("lost", fight.status)
        local run = t.RetryPhase(2)
        assert.equals(4, run.total)
        assert.equals(fight.history[5].card.prompt, run.prompt)
        play(t)
        assert.equals(0, #t.Book().bosses)
        assert.equals(1, t.Book().mastered)
    end)
    it("varies only the stack signal when replaying a near miss", function()
        local t = fixture()
        local e = {
            action = "fire_blast",
            id = 10199,
            spell = 133,
            castAction = "fireball",
            mana = 490,
            maxMana = 550,
            auras = { [400625] = { count = 2, remainsMS = 2400 } },
        }
        local exact = t.Start("replay", fire, { episode = e })
        assert.equals(10199, exact.actions[1].id)
        local variant = t.Start("replay", fire, { episode = e, branch = true })
        assert.equals(3, variant.charges)
        assert.equals("pyroblast", variant.expected)
        assert.equals(2.4, variant.auraRemaining)
        assert.equals(490, variant.mana)
        assert.equals(2, e.auras[400625].count)
        play(t)
        assert.equals(0, t.Book().mastered)
    end)
end)

describe("Installed training content", function()
    it("matches all registered spec share keys and launches each independent mode", function()
        local headless = require("Game.harness.headless")
        local seen, actual = {}, {}
        local classes = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
        for _, class in ipairs(classes) do
            local H = headless.new({ character = { class = class, level = 60, race = "Human" } })
            assert.same({}, H.loadErrors)
            local registry = H.Rekili.Engine.Registry
            local t = H.ns.Training
            for id in pairs(registry.Specs()) do
                local spec = registry.SpecShareKey(id)
                if spec and not seen[spec] then
                    seen[spec] = true
                    actual[#actual + 1] = spec
                    for _, mode in ipairs({ "task", "free", "diagnostic" }) do
                        local run = assert(t.Start(mode, spec))
                        assert.equals("won", play(t).status, spec .. " " .. mode)
                        assert.equals(run.total, #run.history)
                    end
                end
            end
        end
        table.sort(actual)
        assert.same(fixture().Specs(), actual)
    end)
end)

describe("Profile-specific signals", function()
    it("uses the queue boundary only in the Jasnah drill", function()
        local t = fixture()
        t.Start("practice", "MAGE:frost", { pack = "Frost (wowsims.com)" })
        play(t, function(s)
            local lance = s.charges == 1 and s.prompt:find("Casting Frostbolt", 1, true)
            assert.equals(lance and "ice_lance" or "frostbolt", s.expected)
        end)
        t.Start("practice", "MAGE:frost", { pack = "Jasnah Frost 9/5/37" })
        play(t, function(s)
            local lance = s.charges == 1 and s.prompt:find("0.1 s", 1, true)
            assert.equals(lance and "ice_lance" or "frostbolt", s.expected)
        end)
    end)
    it("keeps Frontier thresholds out of standard Arcane", function()
        local t = fixture()
        t.Start("practice", "MAGE:arcane", { pack = "Arcane (wowsims.com)" })
        play(t, function(s)
            assert.equals(s.auraRemaining > 0 and "arcane_missiles" or "arcane_wrath", s.expected)
        end)
    end)
    it("makes full retries deterministic and awards the same boss only once", function()
        local t = fixture()
        t.Start("diagnostic", "WARRIOR:arms")
        play(t)
        t.Start("exam", "WARRIOR:arms")
        play(t)
        for _, mode in ipairs({ "boss", "final" }) do
            local run = t.Start(mode, "WARRIOR:arms")
            local prompt = run.prompt
            play(t)
            assert.equals(prompt, t.Retry().prompt)
            play(t)
        end
        assert.equals(2, #t.Book("WARRIOR:arms").bosses)
    end)
end)

describe("Archived decisions", function()
    it("never treats a cast as the missing recommendation, even on a moment retry", function()
        local t = fixture()
        local s = t.Start("replay", "PRIEST:holy", { episode = { castAction = "heal", spell = 2054 }, branch = true })
        assert.same({}, s.targets)
        t.Answer("heal")
        assert.is_true(s.history[1].ungraded)
        assert.is_nil(s.history[1].correct)
        assert.is_nil(s.match)
        assert.is_nil(s.score)
        assert.equals(0, s.graded)
        local retry = t.Retry(1)
        assert.is_true(retry.ungraded)
        assert.is_nil(retry.expected)
        t.Answer("heal")
        assert.is_true(retry.history[1].ungraded)
        assert.is_nil(retry.score)
        assert.is_true(t.ClearReplay())
    end)
    it("branches on spent resource, effect and cooldown without counting simulated choices", function()
        local t = fixture()
        local s = t.Start("replay", fire, {
            episode = {
                action = "pyroblast",
                mana = 500,
                maxMana = 1000,
                cost = 100,
                auras = {
                    [400625] = { count = 3, remainsMS = 4500 },
                },
            },
        })
        t.Answer("pyroblast")
        t.Next()
        assert.equals(400, s.mana)
        assert.equals(0, s.charges)
        assert.equals(1.5, s.actions[1].cooldown)
        assert.equals(2, s.round)
        assert.matches("Simulation", s.prompt)
        t.Answer("fire_blast")
        assert.equals(1, s.graded)
        assert.equals(100, s.score)
        assert.is_true(s.history[2].ungraded)
        local retry = t.Retry()
        t.Answer("fire_blast")
        t.Next()
        assert.equals(460, retry.mana)
        assert.equals(3, retry.charges)
        assert.equals(3, retry.auraRemaining)
        assert.equals(0, retry.actions[1].cooldown)
    end)
    it("uses historical mode evidence and never calls the current profile when replaying", function()
        local t, env = fixture()
        env.Rekili.JasnahFrontier = function()
            error("queried current profile")
        end
        local e = {
            action = "pyroblast",
            pack = "Jasnah Fire",
            trace = "frontier",
            auras = {
                [400625] = { count = 3, remainsMS = 800 },
            },
        }
        local s = t.Start("replay", fire, { episode = e, branch = true })
        assert.is_true(s.frontier)
        assert.is_true(t.Retry().frontier)
        t.Answer(s.expected)
        assert.is_true(t.Retry(1).frontier)
        e.frontier = false
        assert.is_false(t.Start("replay", fire, { episode = e }).frontier)
        assert.is_false(t.Retry().frontier)
    end)
    it("clears paused replay across reloads without clearing regular practice", function()
        local t, env = fixture()
        t.Start("replay", fire, { episode = { action = "fire_blast" } })
        t.Pause()
        local fresh = fixture(env.RekiliTrainingDB)
        assert.is_true(fresh.ClearReplay())
        assert.is_false(fresh.HasResume())
        local s = fresh.Start("practice", fire)
        fresh.Pause()
        assert.is_false(fresh.ClearReplay())
        assert.equals(s, fresh.Resume())
    end)
    it("scales a near mana drill to the original capacity and keeps a low-resource path playable", function()
        local t = fixture()
        local s = t.Start(
            "replay",
            fire,
            { lesson = 3, episode = { action = "evocation", maxMana = 5000, mana = 600 }, branch = true }
        )
        assert.is_true(s.mana >= 500)
        s = t.Start("replay", fire, { episode = { action = "fire_blast", mana = 100, maxMana = 5000, cost = 100 } })
        t.Answer("fire_blast")
        t.Next()
        assert.equals(0, s.mana)
        t.Answer("evocation")
        assert.equals(5000, s.mana)
    end)
end)

describe("Virtual healing mechanics", function()
    local priest = { renew = 139, power_word_shield = 17, prayer_of_healing = 596 }
    local kits = {
        ["PRIEST:discipline"] = priest,
        ["PRIEST:holy"] = priest,
        ["SHAMAN:restoration"] = { riptide = 408521, chain_heal = 1064 },
        ["DRUID:restoration"] = { rejuvenation = 774, wild_growth = 408120 },
        ["PALADIN:holy"] = {},
    }
    it("keeps bindable keys stable, uses only class options and tests all variants in one trial", function()
        local t = fixture()
        for spec, extras in pairs(kits) do
            local d = t.lessons[spec][1]
            assert.equals(1, #t.Tree(spec))
            t.Start("practice", spec)
            play(t)
            local s = assert(t.Start("exam", spec))
            local seen = {}
            play(t, function(run)
                assert.is_true(#run.actions <= 5)
                for _, a in ipairs(run.actions) do
                    assert.equals(1, t.LessonFor(spec, a.key))
                    if a.key ~= d.key and a.key ~= d.other then
                        assert.equals(extras[a.key], a.id)
                        if run.expected == a.key then
                            seen[a.key] = a.id
                        end
                    end
                end
            end)
            assert.same(extras, seen)
            assert.equals("won", s.status)
        end
    end)
    it("distinguishes a shield from healing a full-health ally and resumes the same decision", function()
        local t, env = fixture()
        local s = t.Start("practice", "PRIEST:discipline")
        while s.expected ~= "power_word_shield" and s.status == "active" do
            t.Answer(s.expected, s.requiredTarget)
            t.Next()
        end
        local index = s.round
        local target = s.requiredTarget
        assert.equals(100, s.targets[target].hp)
        t.Pause()
        local restored = fixture(env.RekiliTrainingDB)
        restored.Resume()
        assert.is_false(restored.Answer("flash_heal", target))
        restored.Next()
        assert.equals("power_word_shield", s.recommended)
        assert.is_true(restored.Answer("power_word_shield", target))
        assert.equals(30, s.targets[target].absorb)
        local retry = restored.Retry(index)
        assert.equals(target, retry.requiredTarget)
        assert.is_nil(retry.targets[target].absorb)
        assert.is_false(restored.Answer("power_word_shield", target % 3 + 1))
    end)
    it("applies periodic effects only to the patient and group heals to all three allies", function()
        local t = fixture()
        for spec, extras in pairs(kits) do
            if next(extras) then
                local s = t.Start("practice", spec)
                local d = t.lessons[spec][1]
                for _ = 1, s.total do
                    local key, target = s.expected, s.requiredTarget
                    if key == "prayer_of_healing" then
                        assert.is_nil(target)
                    end
                    assert.is_true(t.Answer(key, target))
                    if key == d.hot then
                        assert.equals(12, s.targets[target].hot)
                        assert.is_nil(s.targets[target % 3 + 1].hot)
                    elseif key == d.group then
                        for _, ally in ipairs(s.targets) do
                            assert.is_true(ally.hp >= 78)
                        end
                    end
                    t.Next()
                end
            end
        end
    end)
end)
