local headless = require("Game.harness.headless")
local warrior = require("Forever.helpers.warrior_world")

describe("simulated aura aliases #pin", function()
    local state, alias, ns

    before_each(function()
        local H = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert.same({}, H.loadErrors)
        state, ns = H.Rekili.State, H.ns
        alias = { key = "test_group", alias = { "test_one", "test_two" }, max_stack = 9 }
        H.Rekili.Class.auras.test_group = alias
        -- Each child is active on both sides. Different lifetimes distinguish the chosen side and child.
        rawset(state.buff, "test_one", { up = true, stack = 2, remains = 8, max_stack = 3 })
        rawset(state.buff, "test_two", { up = true, stack = 0, remains = 3, max_stack = 4 })
        rawset(state.debuff, "test_one", { up = true, stack = 1, remains = 4, max_stack = 5 })
        rawset(state.debuff, "test_two", { up = true, stack = 3, remains = 9, max_stack = 6 })
    end)

    it("clears every simulated field on either alias when the prediction resets", function()
        local b, d = state.buff.test_group, state.debuff.test_group
        b.test_extra, d.test_extra = 7, 9
        assert.same({ 7, 9 }, { b.test_extra, d.test_extra })
        ns.ClearMarks(false)
        assert.is_nil(rawget(b, "test_extra"))
        assert.is_nil(rawget(d, "test_extra"))
        assert.same({ 3, 4 }, { b.stack, d.stack })
    end)

    it("counts active children with a minimum of one and picks the first, shortest or longest", function()
        local b, d = state.buff.test_group, state.debuff.test_group
        assert.same({ 3, 4 }, { b.stack, d.stacks })
        assert.same({ 9, 5 }, { b.max_stack, d.max_stack })
        assert.same({ 8, 4 }, { b.remains, d.remains })
        alias.aliasMode = "shortest"
        assert.same({ 3, 4 }, { b.remains, d.remains })
        alias.aliasMode = "longest"
        assert.same({ 8, 9 }, { b.remains, d.remains })
    end)

    it("keeps the explicit count source, the debuff duration lookup and the first-child fallback", function()
        local b, d = state.buff.test_group, state.debuff.test_group
        alias.aliasType = "debuff"
        assert.same({ 4, 4 }, { b.stack, b.remains })
        alias.aliasType = "buff"
        assert.same({ 3, 4 }, { d.stack, d.remains })
        state.debuff.test_one.up, state.debuff.test_two.up = false, false
        assert.equals(8, d.remains)
    end)

    it("counts both sides for legacy any aliases and prefers the opposite aura when both are active", function()
        alias.aliasType = "any"
        local b, d = state.buff.test_group, state.debuff.test_group
        assert.same({ 7, 7 }, { b.stack, d.stack })
        assert.same({ 4, 8 }, { b.remains, d.remains })
        for _, group in ipairs({ state.buff, state.debuff }) do
            group.test_one.up, group.test_two.up = false, false
        end
        assert.same({ 0, 0, 8, 4 }, { b.stack, d.stack, b.remains, d.remains })
    end)
end)
