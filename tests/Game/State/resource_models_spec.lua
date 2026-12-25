-- Load one resource model with its slots, without the fold, observation handlers or client.
local load = require("Game.State.helpers.load")

local function model(name)
    local I = {}
    local ns = { VirtualStateInternal = I, VirtualState = { Obs = {} } }
    for _, file in ipairs({ "Slots", name }) do
        assert(loadfile(load.ROOT .. "Game/State/Families/Resources/" .. file .. ".lua"))("Rekili", ns)
    end
    return I.res, I
end

describe("resource models in isolation", function()
    it("keeps safe defaults for invalid declarations and applies only enabled maximum modifiers", function()
        local R = model()
        R.maxDef[1], R.decayDef[1] = math.huge, -math.huge
        assert.equals(100, R.Maximum(1))
        assert.equals(0, R.DecayRate(1))
        R.maxDef[1], R.decayDef[1] = 200, 1.5
        R.maxMods[1] = { { pct = 0.25 }, { pct = 1, when = false } }
        assert.equals(250, R.Maximum(1))
        assert.equals(1.5, R.DecayRate(1))
    end)

    it("splits a regen interval at the end of the casting window and only credits whole mana steps", function()
        local R, I = model("Regen")
        I.REGEN_STEP = 0.25
        R.shaped[1], R.fsr[1], R.fsrUntil[1], R.share[1] = true, true, 11, 0
        R.type[1], R.swing[1], R.regL[1], R.spL[1] = 0, 0, 4, 8
        assert.same({ 2, 1, 0, 0, 0 }, { R.Spans(1, 10, 2) })
        assert.equals(13, I.RegenLo(1, 10, 2)) -- 4 for one second, 12 for three steps
        assert.equals(16, I.RegenLo(1, 10, 2.01))
        R.swing[1] = 1
        assert.equals(0, I.RegenLo(1, 10, 2))
    end)

    it("counts combat ticks only while fighting and keeps the full upper bound when a cast emptied the pool", function()
        local R = model("Periodic")
        local G = R.auraRegen
        G.slot[1], G.aura[1], G.talent[1], G.interval[1], G.value[1] = 1, 0, 0, 2, 5
        assert.equals(0, R.AuraGain(1, 1, 9))
        R.fighting, R.fightT, R.emptyT[1] = true, 3, 7
        local gain, tick = R.AuraGain(1, 5, 9)
        assert.equals(10, gain)
        assert.equals(9, tick)
        assert.equals(5, R.TickKept(1, 5, 9, gain))
    end)

    it("projects front-loaded decay on the next beat without draining in combat", function()
        local R, I = model("Periodic")
        I.clock = 10
        R.decay[1], R.decayIv[1], R.decayNext[1], R.topNext[1] = 2, 1.5, 11, 0
        assert.equals(0, R.DecayAhead(1, 10.99, true))
        assert.equals(6, R.DecayAhead(1, 12.5, true))
        R.fighting = true
        assert.equals(0, R.DecayAhead(1, 12.5, true))
    end)

    it("bounds each hand separately and pays nothing for a required untracked aura", function()
        local R, I = model("Swing")
        R.swing[1], R.swingAura[1], R.scale[1], R.spread[1] = 1, 0, 1.5, 0.25
        R.swingValue[1], R.swingOff[1], R.swingWidth[1], R.swingOffWidth[1] = 12, 4, 1, 2
        R.swingOffCrit[1], R.swingOffCritMay[1] = 2, 1
        local lo, hi = R.StepFactors(1)
        assert.same({ 1, 1.75 }, { lo, hi })
        assert.equals(11, R.LowStep(1, 1, 10))
        assert.equals(2, R.LowStep(1, 2, 10))
        assert.equals(13.5, R.TopSwing(1, 2, hi, 10))
        R.swingAura[1] = -1
        assert.equals(0, I.SwingValue(1, 1, 10))
        assert.equals(0, R.TopSwing(1, 2, hi, 10))
    end)
end)
