local headless = require("Game.harness.headless")
local warrior = require("Forever.helpers.warrior_world")
local SECRET = require("Game.State.helpers.fake_api").SECRET

describe("confirmed kill forecasts", function()
    local H, ctl, forecast, store, settings, live
    setup(function()
        H = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert.same({}, H.loadErrors)
        ctl, forecast, store = H.ctl, H.ns.TargetForecast, H.env.RekiliRotationLog
        settings = H.ns.ClassCoach.Settings()
        H.Rekili.GetTTD = function()
            return live
        end
    end)

    before_each(function()
        forecast.Reset()
        settings.enabled, settings.forecast, store.enabled = true, true, true
        ctl.exists.target, ctl.level.target, ctl.isPlayer.target = true, 60, false
        ctl.groupMembers, ctl.raid, live = 0, false, 3600
        H.ns.Facade.UnitClassification = function()
            return "normal"
        end
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)

    local function start()
        ctl.now, ctl.dead.target, ctl.combat = ctl.now + 1, false, true
        H.Fire("PLAYER_REGEN_DISABLED")
    end

    local function finish(seconds, dead)
        ctl.now, ctl.dead.target = ctl.now + seconds, dead
        if dead then
            H.Fire("PLAYER_TARGET_DIED")
        end
        ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
    end

    local function kill(seconds)
        start()
        finish(seconds, true)
    end

    local function ttd()
        local state = H.Rekili.State
        state.now, state.offset, state.delay = ctl.now, 0, 0
        rawset(state.target, "time_to_die", nil)
        rawset(state.target, "real_ttd", nil)
        return state.target.time_to_die
    end

    it("uses a stable median only at the start of the selected target and leaves live-only flags alone", function()
        kill(8)
        kill(9)
        kill(90)
        start()
        assert.is_nil(forecast.Early(ctl.now))
        finish(7, true)
        start()
        assert.equals(8.5, ttd())
        assert.equals(3600, H.Rekili.State.target.real_ttd)
        assert.is_false(H.Rekili.State.target.ttd_known)
        H.Rekili.State.offset = 1
        assert.equals(7.5, H.Rekili.State.target.time_to_die)
        live = 19
        assert.equals(19, ttd())
        assert.is_true(H.Rekili.State.target.ttd_known)
        live = 3600
        ctl.now = ctl.now + 5
        assert.equals(3600, ttd())
        finish(1, false)
        ctl.groupMembers = 5
        start()
        assert.equals(3600, ttd())
        finish(2, false)
        ctl.groupMembers = 0
        H.ns.Facade.UnitClassification = function()
            return "elite"
        end
        start()
        assert.equals(3600, ttd())
        finish(2, false)
    end)

    it("discards swaps, combat exits, secret identities, disabled logging and unconfirmed encounters", function()
        start()
        H.Fire("PLAYER_TARGET_CHANGED")
        finish(8, true)
        start()
        finish(8, false)
        ctl.isPlayer.target = SECRET
        kill(4)
        ctl.isPlayer.target = false
        store.enabled = false
        kill(3)
        store.enabled = true
        settings.forecast = false
        kill(3)
        settings.forecast, settings.enabled = true, false
        kill(3)
        settings.enabled = true
        assert.is_nil(store.forecast)
        ctl.raid = true
        H.ns.Facade.UnitClassification = function()
            return "worldboss"
        end
        for _, result in ipairs({ 0, SECRET, 1 }) do
            H.Fire("ENCOUNTER_START", 15, "Boss", 3, 10)
            start()
            finish(20, true)
            H.Fire("ENCOUNTER_END", 15, "Boss", 3, 10, result)
        end
        assert.same({ { key = "raid:boss:15:3", seconds = 21 } }, store.forecast)
        forecast.Reset()
        assert.is_nil(store.forecast)
    end)

    it("accounts for queued casts, periodic hits, finishers, the six second threshold and hidden health", function()
        start()
        local function read(name, cast)
            return forecast.Read(ctl.now, { actionName = name, exact_time = ctl.now + 0.5, castTime = cast })
        end
        live = 4
        assert.matches("~0", read("immolate", 1.5))
        assert.matches("~1", read("rupture"))
        assert.is_nil(forecast.Read(ctl.now, { actionName = "rend", indicator = "cycle" }))
        live = 6.5
        local _, tone = read("death_mark")
        assert.equals("wait", tone)
        live = 6.6
        _, tone = read("death_mark")
        assert.equals("go", tone)
        live = 2
        H.ns.Facade.TargetHealthBand = function()
            return 5, SECRET
        end
        _, tone = read("shadow_word_death")
        assert.equals("info", tone)
        H.ns.Facade.TargetHealthBand = function()
            return 5, 10
        end
        _, tone = read("shadow_word_death")
        assert.equals("go", tone)
        finish(3, false)
    end)

    it("bounds saved data and cancels in-flight predictions on roster changes, opt-out or reset", function()
        store.forecast = {}
        for i = 1, 128 do
            store.forecast[i] = { key = "solo:normal", seconds = i == 1 and 9 or 7 }
        end
        start()
        -- A plain corpse at combat end is sufficient on clients without PLAYER_TARGET_DIED.
        ctl.combat, ctl.now, ctl.dead.target = false, ctl.now + 6, true
        H.Fire("PLAYER_REGEN_ENABLED")
        assert.equals(128, #store.forecast)
        assert.equals(7, store.forecast[1].seconds)
        assert.equals(6, store.forecast[128].seconds)
        start()
        assert.equals(7, ttd())
        H.Rekili.bandOff = true
        assert.equals(3600, ttd())
        H.Rekili.bandOff = nil
        ctl.groupMembers = 3
        H.Fire("GROUP_ROSTER_UPDATE")
        assert.equals(3600, ttd())
        ctl.groupMembers = 0
        finish(2, true)
        assert.equals(6, store.forecast[128].seconds)
        start()
        forecast.Stop(false)
        finish(3, true)
        assert.equals(6, store.forecast[128].seconds)
        start()
        forecast.Reset()
        finish(3, true)
        assert.is_nil(store.forecast)
    end)

    it("uses only the matching encounter difficulty on bosses, and never an add or a wipe", function()
        ctl.raid = true
        H.ns.Facade.UnitClassification = function()
            return "worldboss"
        end
        for i = 1, 4 do
            start()
            H.Fire("ENCOUNTER_START", 15, "Boss", 3, 10)
            if i == 4 then
                assert.equals(21, ttd())
                H.ns.Facade.UnitClassification = function()
                    return "elite"
                end
                H.Fire("PLAYER_TARGET_CHANGED")
                assert.equals(3600, ttd())
                H.ns.Facade.UnitClassification = function()
                    return "worldboss"
                end
                H.Fire("PLAYER_TARGET_CHANGED")
                assert.equals(21, ttd())
            end
            finish(21, true)
            H.Fire("ENCOUNTER_END", 15, "Boss", 3, 10, i == 4 and 0 or 1)
        end
        start()
        H.Fire("ENCOUNTER_START", 15, "Boss", 4, 10)
        assert.equals(3600, ttd())
        finish(21, true)
        H.Fire("ENCOUNTER_END", 15, "Boss", 4, 10, 0)
        H.Fire("ENCOUNTER_START", SECRET, "Boss", 4, 10)
        start()
        finish(21, true)
        H.Fire("ENCOUNTER_END", SECRET, "Boss", 4, 10, 1)
        assert.equals(3, #store.forecast)
    end)

    it("measures early APL estimates against held-out kills with the forecast disabled and enabled", function()
        local before, after, wrongBefore, wrongAfter, errorSum = 0, 0, 0, 0, 0
        for _, seconds in ipairs({ 5, 12 }) do
            forecast.Reset()
            kill(seconds - 1)
            kill(seconds + 1)
            kill(seconds)
            for _, delta in ipairs({ -1, 0, 1, 0 }) do
                local actual = seconds + delta
                start()
                settings.forecast = false
                local old = ttd()
                settings.forecast = true
                local new = ttd()
                if old ~= 3600 then
                    before = before + 1
                end
                if new ~= 3600 then
                    after = after + 1
                    errorSum = errorSum + math.abs(actual - new)
                end
                if (old <= 6) ~= (actual <= 6) then
                    wrongBefore = wrongBefore + 1
                end
                if (new <= 6) ~= (actual <= 6) then
                    wrongAfter = wrongAfter + 1
                end
                finish(actual, true)
            end
        end
        -- Updating the median after each holdout gives absolute errors of 1, 0.5, 1 and 0 seconds in each series.
        assert.same({ 0, 8, 4, 0, 0.625 }, { before, after, wrongBefore, wrongAfter, errorSum / 8 })
    end)
end)
