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
    local function cue(key, id, label)
        primary.Buttons[1].Action = key
        local rec = { actionName = key, actionID = id, label = label, exact_time = h.ctl.now }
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

    it("uses the last kill and respects both sides of each 10-second tolerance band", function()
        local result = { won = true, cap = 2, burn = false, filler = "scorch", casts = 50, forced = 0 }
        local function advice(sec, cap, boss)
            boss = boss or m.Encounter(1084, 1)
            result.duration, result.cap = sec, cap
            m.Profile().fights[boss.key] = { result }
            return m.Advice(boss)
        end
        assert.is_true(advice(89, 4).burn)
        assert.equals(4, advice(89, 2, m.Encounter(3069, 1)).cap)
        assert.equals(3, advice(90, 2).cap)
        assert.is_nil(advice(150, 3))
        assert.equals(4, advice(150, 1).cap)
        assert.equals(4, advice(160, 3).cap)
        assert.is_nil(advice(200, 3))
        assert.is_nil(advice(219, 4))
        assert.equals(3, advice(220, 4).cap)
        assert.equals(3, advice(379, 2).cap)
        assert.is_nil(advice(380, 2))
        assert.is_nil(advice(399, 3))
        assert.equals(2, advice(400, 3).cap)
        result.forced = 4
        assert.equals(2, advice(400, 4).cap)
        result.burn = true
        assert.equals("fireball", advice(300, 4).filler)
        result.forced = 3
        assert.is_nil(advice(300, 4))
        result.won = false
        assert.is_nil(advice(140, 1))
        assert.is_nil(m.Advice(m.Encounter(3486, 1)))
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
        pull()
        local boss = m.boss
        assert.equals(2, m.Options().cap)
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
        assert.equals(4, v.matches)
        assert.equals("A", v.grade)
        assert.equals(100, v.score)
        assert.equals(1, v.firePossible)
        assert.equals(3, v.rates[1].matches)
        assert.is_truthy(m.FightDetails(v):find("100%%"))
        assert.is_true(m.feedback)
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
