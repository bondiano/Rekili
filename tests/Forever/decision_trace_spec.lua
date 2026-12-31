local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

describe("decision trace", function()
    local H, T
    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        T = H.ns.DecisionTrace
        assert(headless.cycle(H, H.ctl.now + 0.2))
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)

    it("publishes only a completed first-slot walk, and keeps pins", function()
        local last = T.Last()
        assert.is_string(last.action)
        assert.is_string(last.trace)
        assert.is_true(#last.trace > 0)
        T.Begin({})
        T.Note("test", "disabled")
        assert.same(last, T.Last())
        T.Pin("test", true)
        assert.is_true(T.Pins().test)
        T.Pin("test", false)
        assert.is_nil(T.Pins().test)
    end)
    it("distinguishes actual winner from icon, failed criteria, inactive lines and missing evidence", function()
        local point = { action = "shown", raw = "winner", trace = "test=condition;frostbolt=inactive;" }
        assert.equals("held", T.Explain("shown", point))
        assert.equals("winner", T.Explain("winner", point))
        assert.equals("condition", T.Explain("test", point))
        assert.equals("inactive", T.Explain("frostbolt", point))
        assert.equals("unreached", T.Explain("other", point))
        assert.equals("unknown", T.Explain("test", { action = "shown" }))
        assert.equals("unknown", T.Explain("test", { gap = true, trace = point.trace }))
    end)
    it("records the actual mage rule without inventing a time threshold for other packs", function()
        local primary = H.Rekili.Engine.Output.Primary
        local function check(criteria)
            T.Begin({})
            T.Note("pyroblast", "condition", criteria)
            T.Note("pyroblast", "inactive")
            T.Publish(primary.version)
            return T.Explain(
                "pyroblast",
                { trace = T.Capture(primary), auras = { [400625] = { count = 2, remainsMS = 500 } } }
            )
        end
        local code, text = check("buff.heating_up.stack=3&buff.heating_up.remains>1&!action.pyroblast.executing")
        assert.equals("heatTime", code)
        assert.is_truthy(text:find("2/3"))
        code, text = check("buff.heating_up.stack=3&!action.pyroblast.executing")
        assert.equals("heat", code)
        assert.is_nil(text:find("1 s"))
        assert.equals("condition", check("buff.heating_up.stack=2"))
    end)
    it("freezes the rule values at selection, even on a later recorded event", function()
        local primary = H.Rekili.Engine.Output.Primary
        local buffs = { heating_up = { stack = 3, remains = 0.8 } }
        T.Begin({})
        T.Note(
            "pyroblast",
            "condition",
            "buff.heating_up.stack=3&buff.heating_up.remains>1&!action.pyroblast.executing",
            buffs
        )
        T.Publish(primary.version)
        buffs.heating_up.stack = 1
        buffs.heating_up.remains = 0.1
        local point = { trace = T.Capture(primary), auras = { [400625] = { count = 2, remainsMS = 0 } } }
        local _, text = T.Explain("pyroblast", point)
        assert.matches("more than 1 s", text)
        assert.matches("0%.80", text)
    end)
    it("separates absent from unreached, executing and late at the one second boundary", function()
        local catalog = T.Catalog({ lists = { default = { { action = "pyroblast" }, { action = "fireball" } } } })
        local p = { trace = "", catalog = catalog }
        assert.equals("absent", T.Explain("ice_lance", p))
        assert.equals("unreached", T.Explain("pyroblast", p))
        local out = H.Rekili.Engine.Output.Primary
        for _, value in ipairs({ 0.8, 1, 2.4 }) do
            T.Begin({})
            T.Note(
                "pyroblast",
                "condition",
                "buff.heating_up.stack=3&buff.heating_up.remains>1&!action.pyroblast.executing",
                { heating_up = { stack = 3, remains = value } },
                { pyroblast = { executing = value > 1 } }
            )
            T.Publish(out.version)
            p.trace = T.Capture(out)
            assert.equals(value > 1 and "executing" or "heatTime", T.Explain("pyroblast", p))
        end
    end)
end)
