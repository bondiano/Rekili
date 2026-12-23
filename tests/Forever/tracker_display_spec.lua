local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local warrior = require("Forever.helpers.warrior_world")

-- The harness implements event dispatch, but visibility methods on regions
-- are no-ops. Record the actual :Show/:Hide/:SetShown calls made by the HUD.
local function watch(f)
    function f:Show()
        self.shown = true
    end
    function f:Hide()
        self.shown = false
    end
    function f:SetShown(shown)
        self.shown = shown
    end
    function f:IsShown()
        return self.shown == true
    end
end

describe("class tracker HUD", function()
    local H, T, d, out, panel, lit, now
    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        T, d = H.ns.Trackers, H.ns.UI.Displays.Primary
        now, out = H.ctl.now, H.Rekili.Engine.Output.Primary
        assert.equals(T.Style, d.style)
        H.FontMetrics(6, 14)
        panel = d.styleFrames.trackers
        watch(panel)
        watch(panel.orbs[1])
        watch(panel.main.light)
        d.alpha, d.blankVersion = 1, nil
        local key = H.CreateFrame("Button", nil, H.env.UIParent)
        H.ns.Buttons.map.arcane_missiles = { n = 1, key }
        H.ns.UI.BarGlow.Glower = {
            ProcGlow_Start = function(button, opts)
                assert.equals(key, button:GetParent())
                lit = opts.key
            end,
            ProcGlow_Stop = function(button, tag)
                assert.equals(key, button:GetParent())
                assert.equals(lit, tag)
                lit = nil
            end,
        }
        lit = nil
    end)

    local function draw(action, delay, left)
        T.Read = function(e)
            if e.key == "missile_barrage" and left then
                return true, 1, left
            end
        end
        out.count, out.wanted = 2, 2
        local rec = out.recs[1]
        rec.actionName, rec.exact_time, rec.texture = action, now + delay, 136096
        out.recs[2].actionName = "arcane_missiles"
        T.Style.Draw(d, nil, out)
    end

    it("keeps the proc even when its spender is second, then lights only the due press and its mapped key", function()
        draw("arcane_blast", 0, 5)
        assert.equals(1, #d.Buttons)
        assert.is_true(panel.orbs[1]:IsShown())
        assert.is_false(panel.main.light:IsShown())
        assert.is_nil(lit)
        draw("arcane_missiles", 1, 4)
        assert.is_false(panel.main.light:IsShown())
        assert.is_nil(lit)
        draw("arcane_missiles", 0, 2.5)
        assert.is_true(panel.main.light:IsShown())
        assert.equals("2.5", panel.main.time:GetText())
        assert.equals("RekiliTrackerSpend", lit)
        draw("arcane_missiles", 0, nil)
        assert.is_false(panel.orbs[1]:IsShown())
        assert.is_false(panel.main.light:IsShown())
        assert.is_nil(lit)
        assert.same({}, H.errors)
    end)

    it("removes a due glow when a mapped press is out of range or unusable", function()
        draw("arcane_missiles", 0, 2)
        assert.equals("RekiliTrackerSpend", lit)
        d.resolved = { { inRange = false } }
        draw("arcane_missiles", 0, 2)
        assert.is_nil(lit)
        d.resolved = { { inRange = true, usable = false } }
        draw("arcane_missiles", 0, 2)
        assert.is_nil(lit)
        assert.is_true(panel.orbs[1]:IsShown())
    end)

    it("clears the previous tree's press before the next recommendation arrives", function()
        local engine = H.Rekili.Engine
        local oldID = engine.Output.status.specID
        local frost
        for id in pairs(engine.Registry.Specs()) do
            if engine.Registry.SpecShareKey(id) == "MAGE:frost" then
                frost = id
            end
        end
        assert.is_not_nil(frost)
        draw("arcane_missiles", 0, 3)
        assert.equals("RekiliTrackerSpend", lit)
        engine.Output.status.specID = frost
        H.Rekili:UpdateDisplayVisibility()
        assert.is_nil(lit)
        assert.equals(out.version, d.blankVersion)
        engine.Output.status.specID = oldID
        H.Rekili:UpdateDisplayVisibility()
        draw("arcane_missiles", 0, 3)
        assert.is_nil(panel.main.lastAction)
        out.version = out.version + 1
        draw("arcane_missiles", 0, 3)
        assert.equals("arcane_missiles", panel.main.lastAction)
        assert.equals("RekiliTrackerSpend", lit)
        assert.same({}, H.errors)
    end)

    it("restores the saved style and stops only the tracker glow", function()
        local conf = H.Rekili.DB.profile.displays.Primary
        local old = conf.style
        draw("arcane_missiles", 0, 3)
        H.Rekili:CmdLine("trackers off")
        assert.is_nil(lit)
        assert.is_false(panel:IsShown())
        assert.is_false(d.style == T.Style)
        assert.equals(old, conf.style)
        H.Rekili:CmdLine("trackers on")
        assert.equals(T.Style, d.style)
        assert.equals(old, conf.style)
        assert.same({}, H.errors)
    end)

    it("isolates preview signals and dismisses a demo at ten seconds or on a pull", function()
        H.Rekili:CmdLine("trackers demo warlock affliction")
        local f = T.demo
        watch(f)
        assert.equals("WARLOCK:affliction", f.spec.key)
        f:GetScript("OnUpdate")(f, 4)
        assert.is_true(f:IsShown())
        assert.is_nil(lit)
        f:GetScript("OnUpdate")(f, 6)
        assert.is_false(f:IsShown())
        H.Rekili:CmdLine("trackers demo")
        assert.is_true(f:IsShown())
        H.Fire("PLAYER_REGEN_DISABLED")
        assert.is_false(f:IsShown())
        assert.same({}, H.errors)
    end)

    it("does not replace another class's Primary", function()
        local W = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert(headless.cycle(W, W.ctl.now + 0.2))
        assert.is_nil(W.ns.Trackers.Current())
        assert.is_false(W.ns.UI.Displays.Primary.style == W.ns.Trackers.Style)
        assert.same({}, W.errors)
    end)
end)
