local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

describe("spell queue cue", function()
    local H, core, cue, d, out, button
    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        core, cue = H.env.Rekili, H.ns.UI.QueueCue
        H.ctl.cvars.SpellQueueWindow = "150"
        H.Fire("VARIABLES_LOADED")
        H.ctl.combat = true
        H.Fire("PLAYER_REGEN_DISABLED")
        button = H.env.CreateFrame("Frame")
        button.recIndex, button.Action = 2, "fireball"
        button:Show()
        button.IsShown = function()
            return true
        end
        d = { Active = true, alpha = 1, Buttons = { button }, resolved = { {}, { usable = true, inRange = true } } }
        out = {
            count = 2,
            version = 1,
            recs = {
                { actionName = "fire_blast", actionID = 2136, offGCD = true },
                { actionName = "fireball", actionID = 133, exact_time = H.ctl.now },
            },
        }
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)
    it("reads client seconds on load and change without changing the client preference", function()
        assert.equals(0.15, core.State.spell_queue_window)
        H.Fire("CVAR_UPDATE", "spellqueuewindow", "320")
        assert.equals(0.32, core.Engine.SpellQueueWindow())
        core:SetQueueSettings(true, 100)
        assert.equals(0.32, core.State.spell_queue_window)
        assert.equals(100, core.DB.profile.queueCueMS)
        core:CmdLine("queue off")
        assert.is_false(core:QueueSettings())
        core:CmdLine("queue 240")
        core:CmdLine("queue on")
        assert.same({ true, 240, 320 }, { core:QueueSettings() })
        core:CmdLine("queue 999")
        assert.same({ true, 240, 320 }, { core:QueueSettings() })
    end)
    it("follows the first visible GCD spell, windows, channels, movement and range", function()
        local t = H.ctl.now
        d.resolved.gcdEnd, d.resolved.castEnd = t + 0.6, t + 1
        assert.is_nil(cue.Tick(d, out, t + 0.8))
        assert.equals(button, cue.Tick(d, out, t + 0.86))
        core:SetQueueSettings(true, 100)
        assert.is_nil(cue.Tick(d, out, t + 0.86))
        d.resolved.channel = true
        assert.is_nil(cue.Tick(d, out, t + 1))
        d.resolved.channel, d.resolved.moving, out.recs[2].castTime = false, true, 2
        assert.is_nil(cue.Tick(d, out, t + 1))
        out.recs[2].castTime = 0
        assert.equals(button, cue.Tick(d, out, t + 1))
        d.resolved[2].inRange = false
        assert.is_nil(cue.Tick(d, out, t + 1))
    end)
    it("protects the last tick and waits 100 ms in Frontier, then accepts another rotation spell", function()
        local t = H.ctl.now
        d.resolved.channel, d.resolved.channelEnd = true, t + 3
        assert.is_nil(cue.Tick(d, out, t + 2.9))
        core.MageQueueSpell = function(_, id)
            return not id or id == 116
        end
        assert.is_nil(cue.Tick(d, out, t + 2.8))
        assert.is_nil(cue.Tick(d, out, t + 2.9))
        d.resolved.channel, d.resolved.channelEnd = false, nil
        assert.is_nil(cue.Tick(d, out, t + 3.09))
        assert.equals(button, cue.Tick(d, out, t + 3.1))
        H.Fire("UNIT_SPELLCAST_SENT", "player", "target", "C", 12042)
        assert.is_true(core:IsQueueOpen())
        H.Fire("UNIT_SPELLCAST_SENT", "player", "target", "D", 116)
        assert.is_false(core:IsQueueOpen())
        H.Fire("UNIT_SPELLCAST_FAILED", "player", "D", 116)
        d.resolved.channel = true
        assert.is_nil(cue.Tick(d, out, t + 4))
        d.resolved.channel, d.resolved.untimed = false, true
        assert.is_nil(cue.Tick(d, out, t + 4.1))
    end)
    it("counts Frontier's delay from an interrupted channel's stop", function()
        core.MageQueueSpell = function()
            return true
        end
        local t = H.ctl.now
        H.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Clip", 10212)
        d.resolved.channel, d.resolved.channelEnd = true, t + 5
        assert.is_nil(cue.Tick(d, out, t))
        H.ctl.now = t + 1
        H.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Clip", 10212)
        d.resolved.channel, d.resolved.channelEnd = false, nil
        out.version = out.version + 1
        assert.is_nil(cue.Tick(d, out, t + 1.099))
        assert.equals(button, cue.Tick(d, out, t + 1.101))
    end)
    it("opens on the precast but stays dark while idle before combat", function()
        local t = H.ctl.now
        H.ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
        out.version = out.version + 1
        assert.is_nil(cue.Tick(d, out, t))
        d.resolved.castEnd = t + 1
        assert.is_nil(cue.Tick(d, out, t + 0.8))
        assert.equals(button, cue.Tick(d, out, t + 0.86))
    end)
    it(
        "holds the queued countdown through forecast noise but releases it on evidence, readiness and retarget",
        function()
            local output = H.ns.Output
            local t = H.ctl.now
            local function publish(name, id, delay)
                local rec = output.Begin("Primary")[1]
                rec.actionName, rec.actionID, rec.time, rec.exact_time = name, id, delay, t + delay
                output.Publish("Primary", 1)
                return output.Primary.recs[1].actionName
            end
            local function arm()
                output.Acted()
                publish("fireball", 133, 0.12)
                button.recIndex = 1
                d.resolved[1], d.resolved.castEnd = d.resolved[2], t + 0.12
                assert.equals(button, cue.Tick(d, output.Primary, t))
            end
            arm()
            assert.equals("fireball", publish("frostbolt", 116, 0.12))
            arm()
            H.Fire("PLAYER_TARGET_CHANGED")
            assert.equals("frostbolt", publish("frostbolt", 116, 0.12))
            arm()
            assert.equals("frostbolt", publish("frostbolt", 116, 0))
            arm()
            local before = H.ns.Facade.FactCount()
            H.ns.Facade.FactCount = function()
                return before + 1
            end
            assert.equals("frostbolt", publish("frostbolt", 116, 0.12))
        end
    )
    it("keeps a channel protected when the client withholds its timer", function()
        local t = H.ctl.now
        cue.Tick(d, out, t)
        H.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Missiles", 5143)
        out.version = 2
        assert.is_nil(cue.Tick(d, out, t + 0.1))
        H.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Missiles", 5143)
        out.version = 3
        assert.equals(button, cue.Tick(d, out, t + 5))
    end)
    it("respects a request already sent before the shorter user cue opens", function()
        local t = H.ctl.now
        d.resolved.gcdEnd = t + 0.14
        core:SetQueueSettings(true, 100)
        assert.is_nil(cue.Tick(d, out, t))
        H.Fire("UNIT_SPELLCAST_SENT", "player", "target", "A", 133)
        assert.is_nil(cue.Tick(d, out, t + 0.1))
        H.Fire("UNIT_SPELLCAST_FAILED", "player", "A", 133)
        assert.equals(button, cue.Tick(d, out, t + 0.1))
    end)
    it("suppresses duplicate presses until failure or timeout and invalidates a stale target", function()
        local t = H.ctl.now
        assert.equals(button, cue.Tick(d, out, t))
        assert.same({ true, 133 }, { core:IsQueueOpen() })
        H.Fire("UNIT_SPELLCAST_SENT", "player", "whatever", "A", 133)
        assert.is_false(core:IsQueueOpen())
        assert.is_nil(cue.Tick(d, out, t))
        H.Fire("UNIT_SPELLCAST_FAILED", "player", "B", 133)
        assert.is_nil(cue.Tick(d, out, t))
        H.Fire("UNIT_SPELLCAST_FAILED", "player", "A", 133)
        assert.equals(button, cue.Tick(d, out, t))
        H.Fire("UNIT_SPELLCAST_SENT", "player", "whatever", "C", 133)
        assert.equals(button, cue.Tick(d, out, t + 1))
        H.Fire("PLAYER_TARGET_CHANGED")
        assert.is_nil(cue.Tick(d, out, t + 1))
        out.version = 2
        assert.equals(button, cue.Tick(d, out, t + 1))
        core:SetQueueSettings(false)
        assert.is_nil(cue.Tick(d, out, t + 1))
    end)
end)
