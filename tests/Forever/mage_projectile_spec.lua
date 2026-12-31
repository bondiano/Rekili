local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

local function boot(build)
    build = build or mage.Frost
    local H = headless.new({ character = build.character(), pack = build.PACK })
    local c = H.ctl
    c.exists.target, c.inRange.target, c.level.target = true, true, 60
    c.guid.target, c.distance.target = "Creature-0-0-0-0-10000-0001", 24
    c.combat, c.auraError.target = true, true
    H.Fire("PLAYER_TARGET_CHANGED")
    H.Fire("PLAYER_REGEN_DISABLED")
    assert(headless.cycle(H, c.now + 1))
    assert.are.same({}, H.loadErrors)
    assert.are.same({}, H.errors)
    return H, H.ns.VirtualState, H.Rekili.State
end

local function launch(H, key)
    local t = H.ctl.now
    H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. t, H.Rekili.Class.abilities[key].id)
    assert(headless.cycle(H, t + 0.05))
    return t
end

local function count(H)
    local _, n = H.ns.VirtualState.Aura("target", 12579, H.ctl.now)
    return n or 0
end

describe("Winter's Chill projectiles", function()
    it("keeps the previous stack in flight and lets Cone spend only that stack", function()
        local H, VS, S = boot()
        local t = launch(H, "frostbolt")
        local travel = VS.TargetRange().est / 28
        assert.is_true(travel > 0.1)
        assert.are.equal(0, count(H))
        S.reset("Primary", true)
        local _, start, due = S:GetEventInfo("frostbolt", nil, nil, "PROJECTILE_IMPACT")
        assert.are.equal(t, start)
        assert.is_near(t + travel, due, 0.001)
        S.advance(due - S.query_time - 0.02)
        assert.are.equal(0, S.debuff.winters_chill.stack)
        S.advance(0.04)
        assert.are.equal(1, S.debuff.winters_chill.stack)
        assert(headless.cycle(H, due + 0.02))
        assert.are.equal(1, count(H))
        S.reset("Primary", true)
        assert.is_false(S:IsInFlight("frostbolt", true))
        assert.are.equal(1, S.debuff.winters_chill.stack)
        local second = launch(H, "frost_blast")
        assert.are.equal(1, count(H))
        launch(H, "cone_of_cold")
        assert.are.equal(0, count(H))
        assert(headless.cycle(H, second + travel + 0.05))
        assert.are.equal(1, count(H))
        assert.are.same({}, H.errors)
    end)

    it("forgets pending and landed bolts when the tracked abilities are rebuilt", function()
        local H, VS = boot()
        local I = H.ns.VirtualStateInternal
        local first = launch(H, "frostbolt")
        assert(headless.cycle(H, first + 2))
        assert.are.equal(1, count(H))
        local second = launch(H, "frostbolt")
        assert.are.equal(1, count(H))
        I.Build(I.def, H.ctl.now)
        I.Settle(second + 2)
        assert.is_nil(VS.Aura("target", 12579, second + 2))
        local queue = I.SCOPES["now.build.projectile"]
        for i = 1, queue.n do
            for _, value in ipairs(queue.arr[i]) do
                assert.are.equal(queue.none[i], value)
            end
        end
    end)

    it("does not grant a stack to a newly selected target", function()
        local H, VS = boot()
        local t = launch(H, "frostbolt")
        local travel = VS.TargetRange().est / 28
        local first = H.ctl.guid.target
        H.ctl.guid.target = "Creature-0-0-0-0-10000-0002"
        H.Fire("PLAYER_TARGET_CHANGED")
        assert(headless.cycle(H, t + travel + 0.1))
        assert.are.equal(0, count(H))
        H.ctl.guid.target = first
        H.Fire("PLAYER_TARGET_CHANGED")
        assert(headless.cycle(H, H.ctl.now + 0.1))
        assert.are.equal(1, count(H))
    end)

    it("pins a projectile to the original plate when both GUIDs are hidden", function()
        local map = require("Forever.helpers.map_world")
        local H = map.new("C", { character = mage.Frost.character(), pack = mage.Frost.PACK })
        local S = H.Rekili.State
        map.plate(H, 1)
        map.plate(H, 2)
        map.target(H, 1)
        H.ctl.distance.target = 24
        assert(headless.cycle(H, H.ctl.now + 0.5))
        local t = launch(H, "frostbolt")
        map.target(H, 2)
        assert(headless.cycle(H, t + 0.1))
        S.reset("Primary", true)
        assert.is_true(S:IsInFlight("frostbolt", true))
        S.advance(2)
        assert.are.equal(0, S.debuff.winters_chill.stack)
        assert(headless.cycle(H, t + 2))
        assert.are.equal(0, count(H))
        map.target(H, 1)
        assert(headless.cycle(H, t + 2.2))
        assert.are.equal(1, count(H))
        assert.are.same({}, H.errors)
    end)

    it("preserves an earlier launch when the next cast fails", function()
        local H, _, S = boot()
        local t = launch(H, "frostbolt")
        S:QueueEvent("frostbolt", t + 0.05, t + 2.5, "CAST_FINISH", H.ctl.guid.target, true)
        H.ns.HandlePlayerCast("SPELL_CAST_FAILED", H.Rekili.Class.abilities.frostbolt, H.ctl.guid.target, t + 0.1)
        assert.is_nil(S:GetEventInfo("frostbolt", nil, nil, "CAST_FINISH", nil, true))
        assert.are.equal(t, select(2, S:GetEventInfo("frostbolt", nil, nil, "PROJECTILE_IMPACT", nil, true)))
        assert(headless.cycle(H, t + 3))
        assert.are.equal(1, count(H))
    end)

    it("leaves a build without Winter's Chill free of impact events", function()
        local H, _, S = boot(mage.Arcane)
        local t = launch(H, "frostbolt")
        assert.is_nil(S:GetEventInfo("frostbolt", nil, nil, "PROJECTILE_IMPACT", nil, true))
        assert(headless.cycle(H, t + 2))
        assert.are.equal(0, count(H))
    end)

    it("undoes only the missed bolt when two projectiles overlap", function()
        local H, VS = boot()
        local I = H.ns.VirtualStateInternal
        local first = launch(H, "frostbolt")
        local second = launch(H, "frost_blast")
        local travel = VS.TargetRange().est / 28
        assert(headless.cycle(H, second + travel + 0.05))
        assert.are.equal(2, count(H))
        local t = H.ctl.now
        I.Sources.Direct(VS.Obs.Avoided, t, I.ab.bySpell[116], first, I.HitKind.MISS)
        VS.Drain(t)
        assert.are.equal(1, count(H))
        local rec = VS.Aura("target", 12579, t)
        assert.is_near(second + travel + 15, rec.est, 0.001)
        I.Sources.Direct(VS.Obs.Avoided, t, I.ab.bySpell[1326053], second, I.HitKind.MISS)
        VS.Drain(t)
        assert.are.equal(0, count(H))
    end)

    it("cancels a missed projectile in flight and respects a later stack observation", function()
        local H, VS = boot()
        local I = H.ns.VirtualStateInternal
        local first = launch(H, "frostbolt")
        local a = I.ab.bySpell[116]
        I.Sources.Direct(VS.Obs.Avoided, H.ctl.now, a, first, I.HitKind.MISS)
        assert(headless.cycle(H, first + 1.5))
        assert.are.equal(0, count(H))
        local second = launch(H, "frostbolt")
        assert(headless.cycle(H, second + 1.2))
        assert.are.equal(1, count(H))
        local t = H.ctl.now
        local aura = I.AURA_UNIT + I.auras.byKey.winters_chill
        I.Sources.Direct(VS.Obs.Read, t, aura, 10, I.ReadOf.Aura + 4 * I.AURA_STACK)
        I.Sources.Direct(VS.Obs.Avoided, t, a, second, I.HitKind.MISS)
        VS.Drain(t)
        assert.are.equal(4, count(H))
    end)
end)
