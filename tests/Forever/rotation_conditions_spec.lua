local headless = require("Game.harness.headless")
local ww = require("Forever.helpers.warrior_world")

describe("rotation editor conditions", function()
    local H, C
    setup(function()
        H = headless.new({ character = ww.character(), pack = ww.PACK })
        assert.are.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        C = H.ns.RotationConditions
    end)

    it("round-trips an imported numeric comparison, changing just the requested threshold", function()
        local text = " buff.heating_up.stack  =  03 & !action.pyroblast.executing "
        local rule = assert(C.Read(text))
        assert.are.equal(text, C.Build(rule))
        assert.are.equal("buff", rule.kind)
        rule.value = 2
        assert.are.equal(" buff.heating_up.stack  =  2 & !action.pyroblast.executing ", C.Build(rule))
    end)

    it("supports stacks, targets and resource estimates", function()
        for _, text in ipairs({
            "debuff.winters_chill.stack>=5",
            "active_enemies<3",
            "mana.pct_lo<=19.5",
            "rage.hi>5",
            "combo_points.current=4",
        }) do
            assert.are.equal(text, C.Build(assert(C.Read(text))))
            assert.is_string(C.Describe(text))
        end
        assert.are.equal("rage.current>=30", C.Build({ kind = "resource", key = "rage", op = ">=", value = 30 }))
        assert.are.equal("Always", C.Describe(nil))
    end)

    it("keeps all other expressions verbatim in APL, including OR and grouped conditions", function()
        for _, text in ipairs({
            "buff.a.stack=3|buff.b.up",
            "buff.a.stack=3&!action.pyroblast.executing|buff.b.up",
            "(buff.a.stack=3&buff.b.up)",
            "active_enemies>=1&",
            "mana.foo>=30",
            "buff.a.stack==3",
            "rage.lo>=variable.reserve",
        }) do
            assert.is_nil(C.Read(text))
            assert.are.equal(text, C.Describe(text))
        end
    end)

    it("refuses incomplete fields and invalid numbers", function()
        for _, parts in ipairs({
            {},
            { kind = "buff", op = "=", value = 3 },
            { kind = "buff", key = "effect|other", op = "=", value = 1 },
            { kind = "resource", key = "item", op = ">", value = 1 },
            { kind = "targets", op = "==", value = 3 },
            { kind = "targets", op = ">=", value = "1|buff.b.up" },
            { kind = "targets", op = ">=", value = "1..2" },
            { kind = "targets", op = "<", value = 3, suffix = "|buff.b.up" },
        }) do
            local built, err = C.Build(parts)
            assert.is_nil(built)
            assert.is_string(err)
        end
    end)

    it("checks a saved comparison with the real compiler and reports the observed value", function()
        local function set(option, value)
            H.Hekili:SetActionOption({ "packs", ww.PACK, "lists", "entry", option }, value)
        end
        set("enabled", true)
        set("criteria", "active_enemies>=1")
        assert.are.equal("Condition met. Targets: 1", C.Check(ww.PACK, "default", 1))
        set("criteria", "active_enemies>=2")
        assert.are.equal("Condition not met. Targets: 1", C.Check(ww.PACK, "default", 1))
        set("criteria", "active_enemies>=")
        assert.matches("^Condition error:", C.Check(ww.PACK, "default", 1))
        set("enabled", false)
        assert.are.equal("This rule is disabled.", C.Check(ww.PACK, "default", 1))
        assert.are.equal("Choose an action first.", C.Check(ww.PACK, "default", 100000))
    end)
end)

describe("rotation order examples", function()
    local C, pyro, fireball
    setup(function()
        local fire = require("Forever.helpers.mage_world").Fire
        local H = headless.new({ character = fire.character(), pack = fire.PACK })
        assert.are.same({}, H.loadErrors)
        C = H.ns.RotationConditions
        pyro =
            { action = "pyroblast", enabled = true, criteria = "buff.heating_up.stack=3&!action.pyroblast.executing" }
        fireball = { action = "fireball", enabled = true }
    end)

    it("uses the supplied stacks, skips disabled rules and respects the first matching spell", function()
        local rows = { { action = "call_action_list", enabled = false }, pyro, fireball }
        local i, message = C.Example(rows, 2, "2")
        assert.are.equal(3, i)
        assert.matches("#3", message)
        assert.matches("no cast", message)
        i, message = C.Example(rows, 2, 3)
        assert.are.equal(2, i)
        assert.matches("#2", message)
        assert.matches("no cast", message)
        i, message = C.Example({ fireball, pyro }, 2, 3)
        assert.are.equal(1, i)
        assert.matches("#1", message)
    end)

    it("stops at an unknown expression, another metric, a row modifier or a control action", function()
        for _, first in ipairs({
            { action = "fireball", criteria = "buff.heating_up.up|moving" },
            { action = "fireball", criteria = "active_enemies>=1" },
            { action = "fireball", target_if = "target.health.pct" },
            { action = "call_action_list", list_name = "burn" },
            { action = "wait" },
        }) do
            first.enabled = true
            local i, message = C.Example({ first, pyro }, 2, 3)
            assert.is_nil(i)
            assert.matches("Rule 1 needs more information", message)
        end
        local i, message = C.Example({ pyro }, 1, 0)
        assert.is_nil(i)
        assert.matches("No rule matches", message)
        i, message = C.Example({ pyro }, 1, "x")
        assert.is_nil(i)
        assert.are.equal("Enter a non-negative number.", message)
        i, message = C.Example({ fireball }, 1, 2)
        assert.is_nil(i)
        assert.matches("Choose a numeric condition", message)
    end)
end)
