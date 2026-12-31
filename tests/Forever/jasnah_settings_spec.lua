local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local addons = require("helpers.addons")

local function boot()
    local module = {}
    local H = headless.new({
        character = mage.Arcane.character(),
        pack = "Jasnah Arcane/Pyroblast 32/16/3",
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            -- These tests cover the original tuning and median-based encounter advice.
            env.RekiliJasnahDB = { frontier = false }
            for _, path in ipairs(addons.files("Rekili_JasnahMage")) do
                setfenv(assert(loadfile(path)), env)("Rekili_JasnahMage", module)
            end
        end,
    })
    assert.same({}, H.loadErrors)
    assert.same({}, H.errors)
    return H, module
end

describe("Mage settings and encounters", function()
    it("does not save secret encounter fields or turn an unknown result into a wipe", function()
        local h, m = boot()
        local secret = require("Game.State.helpers.fake_api").SECRET
        h.Fire("ENCOUNTER_START", secret, secret, secret, 40)
        assert.is_nil(m.boss)
        h.Fire("ENCOUNTER_START", 1084, secret, secret, 40)
        assert.equals("Onyxia", m.boss.name)
        assert.equals(0, m.boss.difficulty)
        h.ctl.now = h.ctl.now + 12
        h.Fire("ENCOUNTER_END", 1084, secret, secret, 40, secret)
        assert.is_nil(m.boss)
        assert.is_nil(m.Profile().last)
        assert.same({}, h.errors)
    end)
    it("validates and separates persistent settings by active pack, leaving burn transient", function()
        local h, m = boot()
        assert.equals(4, m.Options().cap)
        assert.is_false(m.SetOption("cap", 7))
        assert.is_false(m.SetOption("filler", "unknown"))
        assert.is_true(m.SetOption("cap", 2))
        m.SetOption("burn", true)
        assert.equals(4, m.Options().cap)
        assert.equals(2, m.Profile().cap)
        assert.is_nil(m.Profile().burn)
        m.SetOption("filler", "scorch")
        assert.is_false(m.Options().burn)
        local current = h.Rekili.currentSpecOpts
        local key = current.package
        current.package = "Jasnah Pure Arcane 38/10/3"
        assert.equals("frostbolt", m.Options().filler)
        assert.equals(4, m.Options().cap)
        current.package = key
        assert.equals("scorch", m.Options().filler)
        assert.equals(2, m.Options().cap)
    end)
    it(
        "applies a boss override across a combat break and restores the player's main settings after the encounter",
        function()
            local h, m = boot()
            local boss = m.Encounter(1084, 1)
            m.SetOption("cap", 3)
            assert.is_true(m.SetPreset(boss, { cap = 2, filler = "scorch" }))
            h.Fire("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
            assert.equals(2, m.Options().cap)
            h.Fire("PLAYER_REGEN_DISABLED")
            m.SetOption("burn", true)
            h.Fire("PLAYER_REGEN_ENABLED")
            assert.is_true(m.Options().burn)
            h.Fire("PLAYER_REGEN_DISABLED")
            m.SetOption("cap", 1)
            h.ctl.now = h.ctl.now + 157
            h.Fire("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 1)
            h.Fire("PLAYER_REGEN_ENABLED")
            h.RunTimers(h.ctl.now + 1)
            assert.same({}, h.errors)
            assert.equals(3, m.Options().cap)
            assert.equals("fireball", m.Options().filler)
            assert.equals(2, m.Profile().bosses[boss.key].cap)
            assert.equals(1, m.BossHistory(boss)[1].cap)
            assert.equals(0, #m.BossHistory(m.Encounter(1084, 2)))
            assert.is_true(m.BossHistory(boss)[1].won)
        end
    )
    it("validates the character's Mage style independently of the Rekili layout", function()
        local h, m = boot()
        local function style(value)
            return h.Rekili:MageCommand({ "mage", "style", value })
        end
        local display = m.Character().display
        assert.equals("current", display.style)
        assert.is_true(display.showKeys)
        assert.is_true(style())
        assert.equals("classic", display.style)
        assert.is_false(style("bogus"))
        assert.equals("classic", display.style)
        assert.is_true(style("current"))
        assert.equals("current", display.style)
        assert.is_true(style("classic"))
        assert.equals("classic", display.style)
        assert.same({}, h.errors)
    end)
    it("keeps a rolling twenty, ignores wipes for the median, and respects logging off", function()
        local h, m = boot()
        local boss = m.Encounter(3486, 1)
        for i = 1, 21 do
            h.Fire("ENCOUNTER_START", 3486, "Elder Tangleclaw", 1, 10)
            h.ctl.now = h.ctl.now + (i == 21 and 65 or 300)
            h.Fire("ENCOUNTER_END", 3486, "Elder Tangleclaw", 1, 10, i == 21 and 0 or 1)
        end
        assert.equals(20, #m.BossHistory(boss))
        assert.is_false(m.BossHistory(boss)[1].won)
        assert.equals(3, m.Advice(boss).cap)
        h.env.RekiliRotationLog.enabled = false
        h.Fire("ENCOUNTER_START", 3486, "Elder Tangleclaw", 1, 10)
        h.ctl.now = h.ctl.now + 90
        h.Fire("ENCOUNTER_END", 3486, "Elder Tangleclaw", 1, 10, 1)
        assert.equals(65, m.BossHistory(boss)[1].duration)
        assert.same({}, h.errors)
    end)
    it("does not grade absent timing evidence or penalize unobserved Fire Blast", function()
        local _, m = boot()
        assert.is_nil(m.Grade({ comparable = 15 }))
        local grade, percent = m.Grade({ comparable = 10, matches = 8, observedMS = 10000, idleMS = 250 })
        assert.equals("A", grade)
        assert.equals(90, percent)
    end)

    it("routes mage commands, rejects invalid ranks and reverses combat-only changes", function()
        local h, m = boot()
        local function cmd(text)
            h.Rekili:CmdLine("mage " .. text)
        end
        cmd("filler scorch")
        cmd("cap 3")
        cmd("burn")
        assert.is_true(m.Options().burn)
        cmd("-")
        assert.is_false(m.Options().burn)
        assert.equals(3, m.Options().cap)
        cmd("aoe delay 3.5")
        cmd("aoe threat 72")
        cmd("aoe 5")
        cmd("aoe rank 3")
        cmd("aoe rank 9")
        assert.equals(3, m.Options().explosionRank)
        assert.equals(3.5, m.Options().aoeDelay)
        assert.equals(72, m.Options().aoeThreat)
        assert.equals(5, m.Options().aoeCount)
        assert.is_true(m.Options().smartAoe)
        cmd("drink 65")
        assert.equals(65, m.Character().display.drinkAt)
        cmd("nofire")
        assert.is_true(m.SchoolOff("fire"))
        h.Fire("ZONE_CHANGED_NEW_AREA")
        assert.is_false(m.SchoolOff("fire"))
        h.Fire("PLAYER_REGEN_DISABLED")
        cmd("cap 2")
        cmd("hints off")
        assert.equals(2, m.Options().cap)
        assert.is_false(m.Character().display.hints)
        h.Fire("PLAYER_REGEN_ENABLED")
        h.RunTimers(h.ctl.now + 1)
        assert.is_false(m.Character().display.hints)
        cmd("hints on")
        assert.is_true(m.Character().display.hints)
        assert.equals(3, m.Options().cap)
        cmd("why")
        cmd("check")
        assert.same({}, h.errors)
    end)
    it("rates only matching encounter reports and clears recorded history without deleting a boss plan", function()
        local h, m = boot()
        local boss = m.Encounter(3486, 1)
        local plan = { cap = 4, filler = "fireball" }
        m.SetPreset(boss, plan)
        function h.Rekili:LatestFight()
            return {
                encounter = 3486,
                difficulty = 1,
                duration = 120,
                mage = {
                    comparable = 8,
                    matches = 8,
                    observedMS = 4500,
                    idleMS = 0,
                    casts = 15,
                    forced = 4,
                    timed = 3,
                    late = 0,
                },
            }
        end
        h.Fire("ENCOUNTER_START", 3486, "Elder Tangleclaw", 1, 10)
        h.ctl.now = h.ctl.now + 120
        h.Fire("ENCOUNTER_END", 3486, "Elder Tangleclaw", 1, 10, 1)
        h.RunTimers(h.ctl.now + 1)
        assert.equals("A", m.BossHistory(boss)[1].grade)
        assert.equals(3, m.Advice(boss).cap)
        assert.equals(4, m.Profile().bosses[boss.key].cap)
        h.Rekili:CmdLine("log clear")
        assert.equals(0, #m.BossHistory(boss))
        assert.equals(4, m.Profile().bosses[boss.key].cap)
        assert.same({}, h.errors)
    end)
    it("keeps historical dungeon aliases together, with separate overrides by difficulty", function()
        local h, m = boot()
        local alias = m.Encounter(493, 1)
        assert.equals(alias.key, m.Encounter(3584, 1).key)
        m.SetOption("presets", true)
        m.SelectBoss(alias)
        assert.equals("scorch", m.Options().filler)
        m.SelectBoss(m.Encounter(1084, 1))
        assert.equals(2, m.Options().cap)
        assert.equals("fireball", m.Options().filler)
        m.SelectBoss(nil, true)
        assert.equals(4, m.Options().cap)
        assert.same({}, h.errors)
    end)
end)
