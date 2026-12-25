local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local map = require("Forever.helpers.map_world")
local secret = require("Game.State.helpers.fake_api").SECRET

local function boot(build)
    local H = headless.new({ character = build.character(), pack = build.PACK })
    local ctl = H.ctl
    ctl.exists.target, ctl.inRange.target, ctl.level.target = true, true, 60
    ctl.guid.target, ctl.distance.target = "Creature-0-0-0-0-99001-0001", 8
    H.Fire("PLAYER_TARGET_CHANGED")
    assert(headless.cycle(H, ctl.now + 1))
    assert.are.same({}, H.errors)
    return H, H.Rekili.Client
end

local function walk(H, ...)
    H.ctl.auras.target.HARMFUL = { ... }
    H.Fire("UNIT_AURA", "target")
    assert(headless.cycle(H, H.ctl.now + 0.3))
    assert.are.same({}, H.errors)
end

local function cast(H, key, result, school, delay)
    local ctl = H.ctl
    local t = ctl.now + 2
    ctl.now = t
    local spell = H.Rekili.Class.abilities[key].id
    H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. t, spell)
    if delay then
        assert(headless.cycle(H, t + 0.1))
        ctl.now = t + delay
    end
    H.Fire("UNIT_COMBAT", "target", result, "", result == "WOUND" and 100 or 0, school)
    assert(headless.cycle(H, ctl.now + 0.1))
    assert(headless.cycle(H, ctl.now + 0.5))
    assert.are.same({}, H.errors)
end

describe("Mage personal target stacks", function()
    for _, data in ipairs({
        { mage.Fire, "fire_vulnerability", 22959, "scorch", 4 },
        { mage.Frost, "winters_chill", 12579, "frostbolt", 16, 0.3 },
    }) do
        local build, key, id, spell, school, delay = unpack(data)
        it("reads only our " .. key .. " and keeps the model through hidden sources", function()
            local H, F = boot(build)
            local ctl = H.ctl
            local function row(source, count)
                return { spellId = id, applications = count, expirationTime = ctl.now + 13, sourceUnit = source }
            end
            walk(H, row("player", 2), row("party1", 5))
            local up, n = F.ObservedAura("target", id, true, ctl.now)
            assert.is_true(up)
            assert.are.equal(2, n)
            assert.are.equal(2, select(2, H.ns.VirtualState.Aura("target", id, ctl.now)))
            walk(H, row(secret, 4))
            assert.is_nil(F.ObservedAura("target", id, true, ctl.now))
            assert.are.equal(2, select(2, H.ns.VirtualState.Aura("target", id, ctl.now)))
            walk(H, row("player", secret))
            assert.is_nil(F.ObservedAura("target", id, true, ctl.now))
            assert.are.equal(2, select(2, H.ns.VirtualState.Aura("target", id, ctl.now)))
            walk(H, row("party1", 4))
            assert.is_false(F.ObservedAura("target", id, true, ctl.now))
            assert.is_nil(H.ns.VirtualState.Aura("target", id, ctl.now))
        end)
        it("keeps personal " .. key .. " on its own plate when GUIDs are hidden", function()
            local H = map.new("C", { character = build.character(), pack = build.PACK })
            map.plate(H, 1)
            map.plate(H, 2)
            map.target(H, 1)
            walk(H)
            cast(H, spell, "WOUND", school, delay)
            assert.are.equal(1, select(2, H.ns.VirtualState.Aura("target", id, H.ctl.now)))
            map.target(H, 2)
            walk(H)
            assert.is_nil(H.ns.VirtualState.Aura("target", id, H.ctl.now))
            map.target(H, 1)
            walk(H)
            assert.are.equal(1, select(2, H.ns.VirtualState.Aura("target", id, H.ctl.now)))
        end)
        it("rolls a resisted " .. spell .. " back to the previous stacks and expiry with hidden auras", function()
            local H, F = boot(build)
            local ctl = H.ctl
            ctl.combat, ctl.auraError.target = true, true
            H.Fire("PLAYER_REGEN_DISABLED")
            walk(H)
            cast(H, spell, "WOUND", school, delay)
            local rec, n = H.ns.VirtualState.Aura("target", id, ctl.now)
            assert.are.equal(1, n)
            local expiry = rec.est
            assert.is_nil(F.ObservedAura("target", id, true, ctl.now))
            local modeled = F.C_UnitAuras.GetDebuffDataByIndex("target", 1)
            assert.are.equal(id, modeled.spellId)
            assert.are.equal(1, modeled.applications)
            for _, miss in ipairs({ "RESIST", "MISS", "IMMUNE" }) do
                cast(H, spell, miss, school, delay)
                local after, count = H.ns.VirtualState.Aura("target", id, ctl.now)
                assert.are.equal(1, count, miss)
                assert.are.equal(expiry, after.est, miss)
            end
            ctl.guid.target = "Creature-0-0-0-0-99001-0002"
            H.Fire("PLAYER_TARGET_CHANGED")
            walk(H)
            assert.is_nil(H.ns.VirtualState.Aura("target", id, ctl.now))
            ctl.guid.target = "Creature-0-0-0-0-99001-0001"
            H.Fire("PLAYER_TARGET_CHANGED")
            walk(H)
            assert.are.equal(1, select(2, H.ns.VirtualState.Aura("target", id, ctl.now)))
        end)
    end
end)
