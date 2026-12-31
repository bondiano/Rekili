local headless = require("Game.harness.headless")
local mw = require("Forever.helpers.map_world")
local guardian = require("Forever.helpers.druid_loop_world").Guardian
local shadow = require("Forever.helpers.priest_world").Shadow

local function setup(content, targets)
    local H = mw.new("C", { character = content.character(), pack = content.PACK })
    assert.is_true(H.Rekili.Engine.Subscribe("Primary", function() end))
    local ctl, n = H.ctl, 0
    for i = 1, targets do
        mw.plate(H, i)
    end
    mw.target(H, 1)
    ctl.distance.target = 3
    local function step()
        assert.is_true(headless.cycle(H, ctl.now + 0.3))
        assert.are.same({}, H.errors)
    end
    local function cast(key)
        ctl.now, n = ctl.now + 0.1, n + 1
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-group" .. n, H.Rekili.Class.abilities[key].id)
        step()
    end
    local function queue()
        step()
        step()
        step()
        local out, keys = H.Rekili.Engine.Output.Primary, {}
        for i = 1, out.count do
            local r = out.recs[i]
            keys[i] = r.actionName .. (r.indicator == "cycle" and "@" or "")
        end
        return table.concat(keys, " ")
    end
    return H, cast, queue
end

describe("Group rotation priorities", function()
    it("Shadow waits for measured adds and honors target swaps and the configured cap", function()
        local H, cast, queue = setup(shadow, 3)
        local opts = H.Rekili.Engine.settings.specs[shadow.SPEC]
        cast("shadowform")
        cast("shadow_word_pain")
        cast("devouring_plague")
        local function swap()
            local q = queue()
            return q:find("shadow_word_pain@", 1, true) ~= nil
        end
        assert.is_false(swap())
        opts.cycle = true
        assert.is_false(swap())
        local ttl = 5
        H.Rekili.GetNumDurableAdds = function(_, seconds)
            return ttl >= seconds and 2 or 0
        end
        assert.is_false(swap())
        ttl = 90
        assert.is_true(swap())
        assert.is_true(H.ns.SetSpecSetting(shadow.SPEC, "pain_targets", 1))
        assert.is_false(swap())
        assert.is_true(H.ns.SetSpecSetting(shadow.SPEC, "pain_targets", 5))
        assert.is_true(swap())
        opts.cycle = false
        assert.is_false(swap())
    end)

    it("Guardian uses one early Swipe and returns to Lacerate", function()
        local H, cast, queue = setup(guardian, 3)
        local power = H.ns.VirtualState.Power
        local full = { est = 100, lo = 100, hi = 100, top = 100, conf = 1 }
        H.ns.VirtualState.Power = function(pt, now)
            return pt == 1 and full or power(pt, now)
        end
        cast("faerie_fire")
        cast("primal_bite")
        local q = queue()
        assert.matches("primal_bite.*swipe_bear", q)
        assert.is_true(H.ns.SetSpecSetting(guardian.SPEC, "group_swipe", false))
        assert.matches("primal_bite.*lacerate", queue())
        assert.is_true(H.ns.SetSpecSetting(guardian.SPEC, "group_swipe", true))
        cast("swipe_bear")
        q = queue()
        assert.matches("primal_bite.*lacerate", q)
        for _ = 1, 5 do
            cast("lacerate")
        end
        assert.matches("swipe_bear", queue())
        -- At five stacks, refresh the bleed as its lifetime drops below seven seconds.
        H.ctl.now = H.ctl.now + 8
        assert.matches("lacerate", queue())
        cast("lacerate")
        assert.matches("swipe_bear", queue())
        mw.unplate(H, 3)
        assert.matches("lacerate", queue())
        mw.unplate(H, 2)
        assert.matches("lacerate", queue())
    end)
end)
