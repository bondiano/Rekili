local headless = require("Game.harness.headless")
local warrior = require("Forever.helpers.warrior_world")

describe("melee swing timing", function()
    local H, clock, ctl

    before_each(function()
        H = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert.are.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        ctl, clock = H.ctl, H.Rekili.State.swings
        ctl.now = 30
    end)

    it("starts each hand on its own event and ignores late damage and ranged attacks", function()
        H.Fire("PLAYER_REGEN_DISABLED")
        H.Fire("PLAYER_SWING", 3, 0)
        assert.are.same({ 30, 33 }, { clock.mh_actual, clock.mh_projected })
        ctl.now = 30.25
        H.Fire("PLAYER_SWING", 2, 1)
        ctl.now = 30.5
        H.Fire("PLAYER_SWING", 4, 2)
        local log = H.ns.VirtualStateInternal.Log
        log.Swing(30, "swing", log.player, log.PLAYER_FLAGS, "Creature-9", log.HOSTILE_FLAGS, 100, "HIT", false)
        log.Deliver()
        assert.are.same({ 30, 33 }, { clock.mh_actual, clock.mh_projected })
        assert.are.same({ 30.25, 32.25 }, { clock.oh_actual, clock.oh_projected })
        assert.are.same({}, H.errors)
    end)

    it("keeps a pull swing but clears old clocks on combat transitions", function()
        H.Fire("PLAYER_SWING", 3, 1)
        ctl.now = 35
        ctl.speed[1] = 3
        H.Fire("PLAYER_SWING", 3, 0)
        ctl.now = 35.1
        H.Fire("PLAYER_REGEN_DISABLED")
        assert.are.same({ 35, 0 }, { clock.mh_actual, clock.oh_actual })
        H.ns.VirtualState.Drain(ctl.now)
        H.Rekili.State.reset("Primary", true)
        assert.are.equal(38, H.Rekili.State.nextMH)
        H.Fire("PLAYER_REGEN_ENABLED")
        assert.are.same({ 0, 0 }, { clock.mh_actual, clock.oh_actual })
    end)

    it("does not award a swing already included at the start of the forecast", function()
        local state = H.Rekili.State
        state.reset("Primary", true)
        state.now, state.offset = 30, 0
        clock.mh_pending, clock.mh_actual, clock.mh_pseudo = 0, 27, nil
        clock.mh_speed, state.mainhand_speed = 3, 3
        local rage = state.rage
        rage.actual, rage.actual_lo, rage.actual_hi = 0, 0, 0
        local hand = rage.regenModel.mainhand
        -- A rounded-down interval count can put last() one full swing behind.
        hand.last = function()
            return 27
        end
        rage.regenModel = { mainhand = hand }
        state.forecastResources("rage")
        assert.are.equal(0, rage.forecast[1].v)
        assert.are.equal(33, rage.forecast[2].t)
    end)
end)

describe("rotation timing before the damage row arrives", function()
    local function opened(content, hand)
        local character = content.character()
        local h = headless.new({ character = character, pack = content.PACK })
        assert.same({}, h.loadErrors)
        assert(headless.cycle(h, h.ctl.now + 0.2))
        h.ctl.now, h.ctl.combat = 30, true
        h.Fire("PLAYER_REGEN_DISABLED")
        h.ctl.now = 30.136
        h.Fire("PLAYER_SWING", character.speed[hand + 1], hand)
        h.ctl.now = 30.2
        h.ns.VirtualState.Drain(h.ctl.now)
        h.Rekili.State.reset("Primary", true)
        assert.same({}, h.errors)
        return h.Rekili.State, character.speed[hand + 1]
    end

    it("uses the first actual off-hand interval for Fury even when the main hand has not swung", function()
        local state, speed = opened(require("Forever.helpers.fury_gate").content(24), 1)
        assert.is_true(speed > 0)
        assert.equals(0, state.swings.mh_actual)
        assert.is_nil(state.swings.oh_pseudo)
        assert.near(30.136 + speed, state.nextOH, 0.000001)
        assert.near(30.136, state.swings.offhand, 0.000001)
    end)

    it("prices the Seal of Fury gap from the main-hand event, before its hit is known", function()
        local state, speed = opened(require("Forever.helpers.paladin_world").RetributionSoF, 0)
        assert.is_true(speed > 0)
        assert.near(speed - 0.064, state.mainhand_remains, 0.000001)
        state.delay = 0.3
        assert.near(speed - 0.364, state.mainhand_remains, 0.000001)
    end)
end)
