local headless = require("Game.harness.headless")
local ww = require("Forever.helpers.warrior_world")
local mage = require("Forever.helpers.mage_world")

describe("queue readers in the combat harness", function()
    it("requests a full flicker ledger on both instances and restores compact benchmarks", function()
        local loop = require("Game.harness.loop")
        local L = loop.new(ww)
        local function depth(H)
            return H.ns.Output.PrimaryDepth(3)
        end
        local calls = 0
        local function sample(_, steps)
            calls = calls + 1
            for _, step in ipairs(steps) do
                assert.equals(#steps == 2 and 3 or 2, depth(step.H))
            end
        end
        local opts = { duration = 3, on = sample }
        loop.run(L, 1, opts, { { H = L.us }, { H = L.oracle, plain = true } })
        assert.is_true(calls > 0)
        assert.equals(2, depth(L.us))
        assert.equals(2, depth(L.oracle))
        calls = 0
        loop.run(L, 2, opts, { { H = L.us } })
        assert.is_true(calls > 0)
    end)
end)

local function boot(content)
    local H = headless.new({ character = content.character(), pack = content.PACK })
    assert.same({}, H.loadErrors)
    H.ctl.inRange.target, H.ctl.level.target = true, 60
    H.Fire("PLAYER_TARGET_CHANGED")
    assert(headless.cycle(H, H.ctl.now + 0.2))
    H.ctl.combat = true
    H.Fire("PLAYER_REGEN_DISABLED")
    local d = H.ns.UI.Displays.Primary
    assert.equals(H.ns.Trackers.Style, d.style)
    assert.is_true(d.alpha > 0)
    return H
end

describe("compact Primary queue", function()
    local H, hk, out, d, cfg

    before_each(function()
        H = boot(ww)
        hk = H.Rekili
        out, d, cfg = hk.Engine.Output.Primary, H.ns.UI.Displays.Primary, hk.DB.profile.displays.Primary
        hk.DB.profile.packs[ww.PACK].lists = { default = { { enabled = true, action = "sunder_armor" } } }
        hk:LoadScripts()
    end)

    after_each(function()
        assert.same({}, H.errors)
    end)

    local function step(n, dt)
        assert(headless.cycle(H, H.ctl.now + (dt or 0.2)))
        assert.equals(n, out.count)
        local a, b = out.recs[1], out.recs[2]
        return { a.actionName, a.time, a.cost, b.actionName, b.time, b.cost }
    end

    it("produces the same pair as a full queue without changing the saved depth", function()
        local pair = step(2)
        assert.equals(3, cfg.numIcons)
        local function listener() end
        assert.is_true(hk.Engine.Subscribe("Primary", listener, true))
        assert.same(pair, step(3, 0))
        hk.Engine.Unsubscribe("Primary", listener)
        step(2)
        cfg.numIcons = 1
        step(1)
    end)

    it("honors the current display's needs and leaves an unsubscribed queue untouched", function()
        cfg.numIcons = 5
        step(2)
        H.ns.Output.Subscribe("Primary", d.OnPublish, nil, nil)
        step(5)
        H.ns.Output.Subscribe("Primary", d.OnPublish, nil, { alts = true })
        step(5)
        d:UpdateAlpha()
        step(2)
        hk.Engine.Unsubscribe("Primary", d.OnPublish)
        local version = out.version
        step(2)
        assert.equals(version, out.version)
    end)

    it("keeps the full payload for global, explicit Primary and WeakAuras listeners", function()
        local function listener() end
        assert.is_true(hk:RegisterRecommendationListener(listener, "AOE"))
        step(2)
        assert.is_true(hk:RegisterRecommendationListener(listener, "Primary"))
        step(3)
        assert.equals("sunder_armor", out.payload[3].actionName)
        assert.is_true(hk:RegisterRecommendationListener(listener))
        step(3)
        hk:UnregisterRecommendationListener(listener)
        step(2)
        H.env.WeakAuras = { ScanEvents = function() end }
        H.Fire("PLAYER_ENTERING_WORLD", false, false)
        step(3)
    end)

    it("still finds the two on-GCD picks behind off-GCD actions", function()
        local list = hk.DB.profile.packs[ww.PACK].lists.default
        list[2] = { enabled = true, action = "bloodrage", use_off_gcd = 1 }
        list[3] = { enabled = true, action = "heroic_strike", use_off_gcd = 1 }
        hk:LoadScripts()
        step(4)
        assert.equals("sunder_armor", out.recs[4].actionName)
        assert.is_true(out.recs[4].time > 1)
    end)
end)

describe("confirmed proc wake-up", function()
    local H, f, out, buffs
    local function tick(dt)
        H.ctl.now = H.ctl.now + dt
        f.__scripts.OnUpdate(f, dt)
    end
    local function aura(id, count)
        buffs[1] = id and { spellId = id, applications = count, expirationTime = H.ctl.now + 12 }
        H.Fire("UNIT_AURA", "player")
    end

    before_each(function()
        H = boot(mage.ArcaneFire)
        f, out, buffs = H.ns.EngineFrame, H.ns.Output.Primary, H.ctl.auras.player.HELPFUL
        f.refreshTimer = 1
        tick(0.01)
        assert.is_true(out.count > 0)
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)

    it("coalesces a burst on the next frame and measures the time to the fresh publication", function()
        local version = out.version
        aura(400589, 1)
        aura(400589, 1)
        tick(0.016)
        assert.equals(version + 1, out.version)
        local stats, n, mean, peak = H.Rekili.Engine.Performance()
        assert.is_true(stats.updates > 0)
        assert.is_true(stats.meanFrames >= 1)
        assert.equals(1, n)
        assert.near(16, mean, 0.01)
        assert.equals(mean, peak)
        aura(400589, 1)
        tick(0.12)
        assert.equals(version + 1, out.version)
        aura(nil)
        tick(0.016)
        assert.equals(version + 2, out.version)
        assert.equals(2, select(2, H.Rekili.Engine.Performance()))
    end)

    it("limits stack bursts while leaving unrelated events on the ordinary clock", function()
        local version = out.version
        aura(400573, 1)
        tick(0.016)
        assert.equals(version, out.version)
        aura(400625, 1)
        tick(0.016)
        assert.equals(version + 1, out.version)
        aura(400625, 2)
        tick(0.016)
        aura(400625, 3)
        tick(0.016)
        assert.equals(version + 1, out.version)
        tick(0.075)
        assert.equals(version + 2, out.version)
    end)

    it("does not promote unverifiable, hidden, paused or out-of-combat changes", function()
        local d = H.ns.UI.Displays.Primary
        local observed = H.ns.Facade.ObservedAura
        local version = out.version
        H.ns.Facade.ObservedAura = function() end
        aura(400589, 1)
        tick(0.01)
        H.ns.Facade.ObservedAura = observed
        d.alpha = 0
        aura(400589, 1)
        d.alpha = 1
        tick(0.01)
        H.Rekili.Pause = true
        aura(400589, 1)
        H.Rekili.Pause = false
        tick(0.01)
        H.ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
        f.refreshTimer = 0
        aura(nil)
        tick(0.01)
        assert.equals(version, out.version)
        assert.equals(0, select(2, H.Rekili.Engine.Performance()))
    end)

    it("keeps the previous combat's metrics until the next pull", function()
        aura(400589, 1)
        tick(0.01)
        H.ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
        local previous, n = H.Rekili.Engine.Performance()
        assert.is_table(previous)
        assert.equals(1, n)
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        local fresh, samples, mean, peak = H.Rekili.Engine.Performance()
        assert.is_nil(fresh)
        assert.same({ 0, 0, 0 }, { samples, mean, peak })
    end)

    it("never attributes a proc arriving during a suspended calculation to the old publication", function()
        local update = H.Rekili.Update
        H.Rekili.Update = function()
            coroutine.yield()
            H.Rekili.Update = update
            return update()
        end
        f.refreshTimer = 1
        tick(0.016)
        assert.is_true(f:IsThreadActive())
        aura(400589, 1)
        tick(0.016)
        assert.equals(0, select(2, H.Rekili.Engine.Performance()))
        tick(0.016)
        local _, n, mean = H.Rekili.Engine.Performance()
        assert.equals(1, n)
        assert.near(32, mean, 0.01)
    end)
end)
