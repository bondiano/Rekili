local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local addons = require("helpers.addons")
local SECRET = require("Game.State.helpers.fake_api").SECRET
local AF = "Jasnah Arcane/Pyroblast 32/16/3"
local function boot()
    local m = {}
    local h = headless.new({
        character = mage.ArcaneFire.character(),
        pack = AF,
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            for _, path in ipairs(addons.files("Rekili_JasnahMage")) do
                setfenv(assert(loadfile(path)), env)("Rekili_JasnahMage", m)
            end
        end,
    })
    assert.same({}, h.loadErrors)
    assert.is_true(m.Activate("frontier"))
    assert.is_true(m.Options().frontier)
    return h, m
end

describe("Frontier fight feedback", function()
    local h, m, primary
    before_each(function()
        h, m = boot()
        primary = {
            id = "Primary",
            Active = true,
            alpha = 1,
            Buttons = {
                {
                    recIndex = 1,
                    IsShown = function()
                        return true
                    end,
                },
            },
        }
    end)
    after_each(function()
        assert.same({}, h.errors)
    end)
    local function combat(on)
        h.ctl.combat = on
        h.Fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    end
    local function advance(seconds)
        h.ctl.now = h.ctl.now + seconds
    end
    local function cue(key, id, label, gray)
        primary.Buttons[1].Action = key
        local rec = { actionName = key, actionID = id, label = label, exact_time = h.ctl.now, outOfRange = gray }
        h.ns.RotationLog.Display(primary, { version = 1, count = 1, recs = { rec } }, h.ctl.now)
    end
    local serial = 0
    local function cast(id, hidden)
        serial = serial + 1
        local key = "attack-" .. serial
        h.Fire("UNIT_SPELLCAST_SENT", "player", "", key, id)
        h.ctl.cooldown[h.Rekili.Engine.Registry.GCD_SPELL] = { startTime = h.ctl.now, duration = 1.5 }
        h.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", key, hidden and SECRET or id)
    end
    local function pull()
        h.Fire("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
        combat(true)
    end
    local function stop()
        h.Fire("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 1)
        combat(false)
        h.RunTimers(h.ctl.now + 0.1)
    end

    it("starts from 23 WCL medians while retaining measured raid caps", function()
        local count = 0
        for _, group in ipairs(m.instances) do
            if group.raid then
                for _, boss in ipairs(group) do
                    local plan, source = m.StarterPlan(boss)
                    assert.matches("WCL", source)
                    assert.equals(boss.suggested.cap, plan.cap)
                    assert.equals("fireball", plan.filler)
                    count = count + 1
                end
            end
        end
        assert.equals(23, count)
        local dungeon = m.Encounter(3069, 1)
        assert.same(dungeon.suggested, m.StarterPlan(dungeon))
    end)

    it("uses all wins from the same difficulty despite wipes, including even medians", function()
        local boss = m.Encounter(1084, 1)
        local list = { { duration = 7, won = false } }
        for _, seconds in ipairs({ 80, 90, 100, 300, 400, 500 }) do
            list[#list + 1] = { won = true, duration = seconds, cap = 4 }
        end
        m.Profile().fights[boss.key] = list
        local median, count, best = m.KillMedian(boss)
        assert.equals(200, median)
        assert.equals(6, count)
        assert.equals(80, best)
        m.SelectBoss(boss)
        assert.equals(3, m.Options().cap)
        assert.equals(2, m.StarterPlan(m.Encounter(1084, 2)).cap)
        h.Rekili:ClearMageHistory()
        assert.equals(2, m.Options().cap)
    end)

    it("switches burn, filler and stacks at calibrated times and reacts to forced R1", function()
        local result = { won = true, cap = 2, burn = false, casts = 50, forced = 0 }
        local function advice(sec, id)
            local boss = m.Encounter(id or 1084, 1)
            result.duration = sec
            m.Profile().fights[boss.key] = { { won = false, duration = 5 }, result }
            return m.Advice(boss)
        end
        assert.is_true(advice(74).burn)
        assert.is_false(advice(74, 3069).burn)
        assert.is_false(advice(75).burn)
        assert.equals("scorch", advice(104).filler)
        assert.equals("fireball", advice(105).filler)
        assert.equals(4, advice(199).cap)
        assert.equals(3, advice(200).cap)
        assert.equals(3, advice(389).cap)
        assert.equals(2, advice(390).cap)
        result.forced = 4
        assert.equals(1, advice(70).cap)
        result.burn = true
        assert.is_false(advice(70).burn)
        assert.equals("fireball", advice(70).filler)
        result.casts = 51
        assert.is_true(advice(70).burn)
    end)

    it("preserves manual plans across Auto and gives pull overrides priority", function()
        local boss = m.Encounter(1084, 1)
        m.SelectBoss(boss)
        assert.is_true(m.SetPreset(boss, { cap = 3, filler = "scorch" }))
        assert.equals(3, m.Options().cap)
        assert.is_true(m.SetBossAuto(boss, true))
        assert.equals(2, m.Options().cap)
        assert.is_true(m.SetOption("cap", 1))
        assert.equals(1, m.Options().cap)
        m.SelectBoss(boss, true)
        assert.equals(2, m.Options().cap)
        assert.is_true(m.SetBossAuto(boss, false))
        assert.equals(3, m.Options().cap)
        assert.equals("scorch", m.Options().filler)
        m.SetBossAuto(boss, true)
        m.SetPreset(boss, { cap = 4, filler = "scorch" })
        assert.equals(4, m.Options().cap)
    end)

    it("does not export Arcane Fire defaults or advice to other specializations", function()
        local boss = m.Encounter(1084, 1)
        assert.equals(2, m.StarterPlan(boss).cap)
        h.Rekili.currentSpecOpts.package = "Jasnah Pure Arcane 38/10/3"
        assert.equals(4, m.StarterPlan(boss).cap)
        assert.equals("blast", m.StarterPlan(boss).filler)
        assert.is_nil(m.Advice(boss))
        h.Rekili.currentSpecOpts.package = "Jasnah Frostfire"
        assert.is_nil(m.StarterPlan(boss))
        assert.is_nil(m.Advice(boss))
    end)

    it("grades visible casts across combat segments from the original boss plan, retaining per-spell rates", function()
        m.SetPreset(m.Encounter(1084, 1), { cap = 1, filler = "scorch" })
        pull()
        local boss = m.boss
        assert.equals(1, m.Options().cap)
        assert.equals(2, m.RotationPlan().cap)
        cue("fire_blast", 2136)
        cast(h.ns.Facade.KnownSpellID(2136), true)
        advance(1.5)
        cue("fireball_rank1", 133)
        cast(133)
        advance(1.5)
        m.SetOption("cap", 1)
        combat(false)
        combat(true)
        cast(133)
        advance(1.5)
        cast(133)
        advance(1.5)
        stop()
        local v = assert(m.BossHistory(boss)[1])
        assert.equals(2, v.cap)
        assert.equals("fireball", v.filler)
        assert.equals(4, v.matches)
        assert.equals("A", v.grade)
        assert.equals(100, v.score)
        assert.equals(1, v.firePossible)
        assert.equals(3, v.rates[1].matches)
        assert.is_truthy(m.FightDetails(v):find("100%%"))
        assert.is_true(m.feedback)
    end)
    it("credits the visible AoE cue in all phases and freezes it before the UI changes", function()
        local phase, spec
        function h.Rekili:JasnahVisibleAoE()
            return phase, spec
        end
        pull()
        local boss = m.boss
        cue("arcane_blast", 400574)
        for _, color in ipairs({ "lead", "ready", "threat" }) do
            phase, spec = color, "arcane"
            cast(1449)
            advance(1.5)
        end
        phase = nil
        cast(1449)
        advance(1.5)
        phase, spec = "ready", "frost"
        cast(10161)
        advance(1.5)
        cast(13021)
        advance(1.5)
        spec = "fire"
        cast(13021)
        advance(1.5)
        cast(10161)
        advance(1.5)
        phase = nil
        stop()
        local v = assert(m.BossHistory(boss)[1])
        assert.equals(8, v.comparable)
        assert.equals(5, v.matches)
        local fight = h.Rekili:LatestFight()
        assert.equals(0, fight.matches)
        assert.equals(5, fight.mage.matches)
        assert.equals("aoe", fight.casts[1].credit)
        assert.is_nil(fight.casts[4].credit)
    end)

    it("shares the measured Arcane Blast run with both reviews without changing the grade", function()
        local presented
        function m.CreateReviewPanel()
            return {
                Present = function(_, result)
                    presented = result
                end,
                Hide = function() end,
            }
        end
        pull()
        local boss = m.boss
        cue("fireball_rank1", 133)
        cast(133)
        advance(1.5)
        cue("arcane_blast", 400574)
        for _ = 1, 9 do
            cast(h.ns.Facade.KnownSpellID(400574))
            advance(1.5)
        end
        cue("fireball_rank1", 133)
        for _ = 1, 4 do
            cast(133)
            advance(1.5)
        end
        stop()
        local v = assert(m.BossHistory(boss)[1])
        assert.equals(100, v.score)
        assert.equals(9, v.arcane.longest)
        assert.is_nil(v.arcane.index)
        assert.is_nil(v.arcane.requestTime)
        local stats, advice = h.Rekili:ArcaneBlastReview(v.arcane, true)
        local details = m.FightDetails(v)
        assert.is_truthy(details:find(stats, 1, true))
        assert.is_truthy(details:find(advice, 1, true))
        h.env.SlashCmdList.ACECONSOLE_JASNAH("boss")
        local tips = m.Analyze(assert(presented))
        assert.equals(1.5, tips[1].at)
        assert.equals("Arcane Blast ×9. " .. advice, tips[1].text)
    end)

    it("keeps a queued alternative at SENT or START but never grants it after the cast", function()
        local phase
        function h.Rekili:JasnahVisibleAoE()
            return phase, "arcane"
        end
        local function queue(key, atPress, atStart, atEnd)
            phase = atPress
            h.Fire("UNIT_SPELLCAST_SENT", "player", "", key, 1449)
            phase = atStart
            h.Fire("UNIT_SPELLCAST_START", "player", key, 1449)
            phase = atEnd
            h.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", key, 10202)
            advance(2)
        end
        pull()
        cue("arcane_blast", 400574)
        queue("pressed", "ready", nil, nil)
        queue("started", nil, "lead", nil)
        queue("late", nil, nil, "threat")
        stop()
        local fight = h.Rekili:LatestFight()
        assert.equals(2, fight.mage.matches)
        assert.equals("aoe", fight.casts[1].credit)
        assert.equals("aoe", fight.casts[2].credit)
        assert.is_nil(fight.casts[3].credit)
    end)
    it("credits only usable in-range alternatives while the same recommendation is gray", function()
        local reach = true
        local checked
        function h.Rekili:JasnahSpellInRange(key, spell)
            checked = spell
            return (key == "scorch" or key == "fireball") and reach
        end
        local id = h.ns.Facade.KnownSpellID(2948)
        h.ctl.usable[id] = { true, false }
        pull()
        cue("arcane_blast", 400574, nil, true)
        cast(id)
        advance(1.5)
        reach = false
        cast(id)
        advance(1.5)
        reach = true
        cue("arcane_blast", 400574, nil, false)
        cast(id)
        advance(1.5)
        cue("arcane_blast", 400574, nil, true)
        h.ctl.usable[id] = { false, false }
        cast(id)
        advance(1.5)
        h.ctl.usable[10151] = { true, false }
        cast(10151)
        assert.equals(10151, checked)
        advance(1.5)
        h.ctl.usable[id] = { true, false }
        m.SetSchool("fire", "off")
        cast(id)
        advance(1.5)
        stop()
        local fight = h.Rekili:LatestFight()
        assert.equals(6, fight.mage.comparable)
        assert.equals(2, fight.mage.matches)
        assert.equals("range", fight.casts[1].credit)
        assert.equals("range", fight.casts[5].credit)
        assert.equals("QUEUE", fight.decisions[2].event)
        assert.is_nil(fight.decisions[2].detail.gray)
    end)
    it("adds channel grace only to Frontier timing and keeps the measured gap", function()
        local function round(frontier, delay)
            if not frontier then
                assert.is_true(m.Activate("standard"))
            end
            assert.equals(frontier, m.Options().frontier)
            combat(true)
            cue("arcane_missiles", 5143)
            local now = h.ctl.now
            h.ctl.channel = { now * 1000, now * 1000 + 5000, spell = 5143 }
            h.Fire("UNIT_SPELLCAST_SENT", "player", "", "channel", 5143)
            h.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "channel", 5143)
            h.ctl.cooldown[h.Rekili.Engine.Registry.GCD_SPELL] = { startTime = now, duration = 1.5 }
            h.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "channel", 5143)
            advance(5)
            h.ctl.channel = nil
            h.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "channel", 5143)
            advance(delay)
            cue("fireball_rank1", 133)
            cast(133)
            combat(false)
            advance(2)
            return h.Rekili:LatestFight().mage
        end
        local m1 = round(true, 0.6)
        assert.equals(600, m1.idleMS)
        assert.equals(0, m1.late)
        local m2 = round(true, 1.5)
        assert.equals(1, m2.late)
        assert.equals(1400, m2.lostMS)
        local m3 = round(false, 0.6)
        assert.equals(1, m3.late)
        assert.equals(600, m3.lostMS)
    end)
    it("distinguishes a mana fallback from the same planned rank, even between pulls", function()
        combat(true)
        cue("fireball_rank1", 133)
        combat(false)
        advance(1)
        pull()
        local boss = m.boss
        cast(133)
        advance(1.5)
        cue("fireball_rank1", 133, "R1 · Mana")
        for _ = 1, 4 do
            cast(133)
            advance(1.5)
        end
        stop()
        local v = assert(m.BossHistory(boss)[1])
        assert.equals(5, v.matches)
        assert.equals(4, v.forced)
        assert.equals(1, m.Advice(boss).cap)
    end)
    it("accounts for death and utility grace, and counts missed Fire Blasts against their cooldown", function()
        pull()
        local boss = m.boss
        cue("fire_blast", 2136)
        cast(h.ns.Facade.KnownSpellID(400574))
        advance(1.5)
        cast(1953)
        advance(3)
        cue("fireball_rank1", 133)
        cast(133)
        advance(1.5)
        h.Fire("PLAYER_DEAD")
        advance(6)
        h.Fire("PLAYER_ALIVE")
        cast(133)
        advance(1.5)
        cast(133)
        advance(1.5)
        stop()
        local v = assert(m.BossHistory(boss)[1])
        assert.equals(4, v.casts)
        assert.equals(3, v.matches)
        assert.equals(1, v.active)
        assert.equals(1, v.firePossible)
        assert.equals(0, v.blasts)
        assert.equals(70, v.score)
        assert.equals(1, v.misses[1].count)
        assert.matches("Shown / cast", m.FightDetails(v))
    end)
    it("does not grade a fight with the cue hidden or no five seconds of usable time", function()
        pull()
        local boss = m.boss
        primary.editModePreview = true
        cue("fireball_rank1", 133)
        primary.editModePreview = false
        cast(133)
        advance(40)
        stop()
        assert.equals(0, #m.BossHistory(boss))
        pull()
        cue("fireball_rank1", 133)
        cast(133)
        advance(3)
        h.ns.RotationLog.Hide("Primary")
        advance(10)
        stop()
        assert.equals(0, #m.BossHistory(boss))
        assert.is_string(m.FightDetails({ duration = 30, timed = 3, grade = "B" }))
    end)
    it("uses a readable known name when the encounter ID is hidden and separates difficulties", function()
        h.Fire("ENCOUNTER_START", SECRET, "Onyxia", 2, 40)
        combat(true)
        assert.equals(1084, m.boss.id)
        assert.equals(2, m.boss.difficulty)
        cue("fireball_rank1", 133)
        for _ = 1, 4 do
            cast(133)
            advance(1.5)
        end
        h.Fire("ENCOUNTER_END", SECRET, "Onyxia", 2, 40, 1)
        combat(false)
        h.RunTimers(h.ctl.now + 0.1)
        assert.is_nil(m.boss)
        assert.is_true(m.BossHistory(m.Encounter(1084, 2))[1].won)
        assert.equals(0, #m.BossHistory(m.Encounter(1084, 1)))
    end)
    it("finds a silent boss during combat and finishes on its death, before trash combat ends", function()
        combat(true)
        advance(10)
        h.ctl.guid.target = "Creature-0-1-2-3-14354-0123"
        h.ctl.friendly.target = true
        h.Fire("PLAYER_TARGET_CHANGED")
        assert.is_nil(m.boss)
        h.ctl.friendly.target = nil
        h.Fire("PLAYER_TARGET_CHANGED")
        local boss = assert(m.boss)
        assert.equals("Pusillin", boss.name)
        assert.equals("n14354/0", boss.key)
        cue("fireball_rank1", 133)
        for _ = 1, 4 do
            cast(133)
            advance(1.5)
        end
        h.ctl.dead.target = true
        h.Fire("UNIT_HEALTH", "target")
        assert.is_nil(m.boss)
        advance(10)
        combat(false)
        h.RunTimers(h.ctl.now + 0.1)
        local v = assert(m.BossHistory(boss)[1])
        assert.is_true(v.won)
        assert.equals(6, v.duration)
        assert.equals(100, v.score)
        h.Fire("PLAYER_TARGET_CHANGED")
        assert.is_nil(m.boss)
    end)
end)
