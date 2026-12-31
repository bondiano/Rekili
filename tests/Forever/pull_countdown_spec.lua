-- Compare the timing label on the same Frost pull in a pre-change snapshot:
-- (cd build/rotation-six/before && REKILI_PULL_BEFORE=1 scripts/busted_lj.sh ../../../tests/Forever/pull_countdown_spec.lua --filter 'replays the default')
local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world").Frost

local function setup()
    local h = headless.new({ character = mage.character(), pack = mage.PACK })
    assert.same({}, h.loadErrors)
    local ctl = h.ctl
    local t = ctl.now + 1
    ctl.now, ctl.combat, ctl.exists.target = t, false, true
    ctl.level.target, ctl.distance.target, ctl.inRange.target = 60, 20, true
    h.Fire("PLAYER_TARGET_CHANGED")
    local id = h.ns.Facade.KnownSpellID(h.Rekili.Engine.Registry.Abilities().frostbolt.id)
    h.Rekili:RegisterButtonProvider("TestPull", {
        api = 1,
        Scan = function(add)
            add(nil, "spell", id, "CTRL-2", 0)
        end,
    })
    h.ns.Buttons.Rescan()
    return h, t, h.ns.PullCountdown, h.Rekili.Engine.Output.Primary
end

describe("Native pull countdown", function()
    it("replays the default Frost queue, including its prep buff and physical key", function()
        local h, t, pull, q = setup()
        local wanted = q.wanted
        h.Fire("START_PLAYER_COUNTDOWN", "User", 10, 10)
        local readings = 0
        for _, sec in ipairs({ 0.1, 1, 3, 5 }) do
            assert.is_true(headless.cycle(h, t + sec))
            assert.equals("ice_barrier", q.recs[1].actionName)
            assert.equals("frostbolt", q.recs[2].actionName)
            if pull then
                pull.Tick(t + sec)
                local text, tone, _, tip = pull.Read(t + sec)
                assert.equals("wait", tone)
                assert.matches("CTRL%-2", text)
                assert.matches("First " .. q.recs[1].name, tip)
                assert.equals(10 - 2.5 - sec, tonumber(text:match("([%d.]+)$")))
                readings = readings + 1
            end
        end
        h.Fire("CANCEL_PLAYER_COUNTDOWN")
        assert.equals(wanted, q.wanted)
        assert.same({}, h.errors)
        if os.getenv("REKILI_PULL_BEFORE") then
            print(("Frost countdown %.0f/4"):format(readings))
        else
            assert.equals(4, readings)
            assert.is_nil(pull.Read(t + 5.1))
        end
    end)

    it("uses the current cast time, shows the key on screen and clears on the first attack", function()
        local h, t, pull, q = setup()
        local wanted = q.wanted
        h.Fire("START_PLAYER_COUNTDOWN", "User", 6, 10)
        assert.is_nil(pull.Read(t))
        assert.is_true(headless.cycle(h, t + 0.1))
        local spell = q.recs[2]
        q.recs[1], q.recs[2], q.count = spell, q.recs[1], 1
        spell.castTime = 1.75
        assert.matches("0%.25$", (pull.Read(t + 4)))
        local function tick(at)
            h.ctl.now = at
            for _, f in ipairs(h.frames) do
                local fn = f:GetScript("OnUpdate")
                if fn and debug.getinfo(fn, "S").source:match("UI/ClassCoach.lua$") then
                    fn(f, 0.06)
                    return
                end
            end
            error("ClassCoach driver not found")
        end
        tick(t + 4.25)
        local row
        for _, f in ipairs(h.frames) do
            if (rawget(f, "last") or ""):find("CTRL%-2") then
                row = f
            end
        end
        assert.is_truthy(row)
        assert.matches("cast now", row.last)
        assert.equals("go", row.tone)
        local hidden
        row.Hide = function()
            hidden = true
        end
        h.Fire("UNIT_SPELLCAST_START", "player", "Cast-1", h.ns.Facade.KnownSpellID(116))
        assert.is_true(hidden)
        assert.is_nil(pull.ends)
        assert.equals(wanted, q.wanted)
        assert.same({}, h.errors)
    end)

    it("handles cancellation, replacement, late buffs, instant casts, opt-out and expiry", function()
        local h, t, pull, q = setup()
        local wanted = q.wanted
        local function start(seconds)
            h.ctl.now = t
            h.Fire("START_PLAYER_COUNTDOWN", "User", seconds, 10)
        end
        start(10)
        start(3)
        assert.equals(wanted + 1, q.wanted)
        assert.is_true(headless.cycle(h, t + 0.1))
        assert.equals("danger", (select(2, pull.Read(t + 0.1))))
        q.recs[2].castTime = 0
        assert.equals("wait", (select(2, pull.Read(t + 2.99))))
        h.Fire("PLAYER_TARGET_CHANGED")
        assert.is_nil(pull.Read(t + 2.99))
        pull.Tick(t + 3)
        assert.is_nil(pull.ends)
        assert.equals(wanted, q.wanted)
        start(require("Game.State.helpers.fake_api").SECRET)
        assert.is_nil(pull.ends)
        start(0)
        assert.is_nil(pull.ends)
        start(10)
        h.Fire("PLAYER_REGEN_DISABLED")
        assert.is_nil(pull.ends)
        h.ns.ClassCoach.Command({ "coach", "timing", "off" })
        start(10)
        assert.is_nil(pull.ends)
        assert.equals(wanted, q.wanted)
        assert.same({}, h.errors)
    end)
end)
