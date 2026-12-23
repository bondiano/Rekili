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
        watch(panel.next)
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
        rec.actionName, rec.exact_time = action, now + delay
        rec.actionID, rec.texture = 5143, 136096
        if action == "arcane_blast" then
            rec.actionID, rec.texture = 400574, 135735
        end
        local nextRec = out.recs[2]
        nextRec.actionName, nextRec.actionID = "arcane_missiles", 5143
        nextRec.texture, nextRec.keybind = 136096, "S-2"
        T.Style.Draw(d, nil, out)
    end

    it("shows the second press including repeats, binding and icon overrides without making it actionable", function()
        draw("arcane_blast", 0, 5)
        assert.is_true(panel.next:IsShown())
        assert.equals(136096, panel.next.Image)
        assert.equals("S-2", panel.next.key:GetText())
        assert.is_true(panel.main.diameter > panel.next.diameter)
        assert.is_nil(lit)
        draw("arcane_missiles", 0, 5)
        assert.is_true(panel.next:IsShown())
        assert.equals(panel.main.Image, panel.next.Image)
        out.recs[2].iconOverride, out.recs[2].keybind = 135808, nil
        T.Style.Draw(d, nil, out)
        assert.equals(135808, panel.next.Image)
        assert.equals("", panel.next.key:GetText())
    end)

    it("uses known tracker art for a missing spell texture only on an exact ID match", function()
        draw("arcane_blast", 0, 5)
        local rec = out.recs[2]
        rec.actionName, rec.actionID, rec.texture = "fire_blast", 2136, 134400
        T.Style.Draw(d, nil, out)
        assert.is_true(panel.next:IsShown())
        assert.equals(panel.cells[8].texture, panel.next.Image)
        rec.actionID, rec.texture = 12051, nil -- Mana uses Evocation's ID for presentation only.
        T.Style.Draw(d, nil, out)
        assert.is_false(panel.next:IsShown())
        rec.actionID = 999999
        T.Style.Draw(d, nil, out)
        assert.is_false(panel.next:IsShown())
    end)

    it("drops stale forecasts when a record is incomplete, the queue shrinks or the display clears", function()
        draw("arcane_blast", 0, 5)
        out.recs[2].texture = nil
        T.Style.Draw(d, nil, out)
        assert.is_false(panel.next:IsShown())
        draw("arcane_blast", 0, 5)
        out.count = 1
        T.Style.Draw(d, nil, out)
        assert.is_false(panel.next:IsShown())
        assert.equals("arcane_blast", panel.main.lastAction)
        draw("arcane_blast", 0, 5)
        out.recs[1].texture = nil
        T.Style.Draw(d, nil, out)
        assert.is_false(panel.next:IsShown())
        draw("arcane_blast", 0, 5)
        out.wanted = 0
        T.Style.Draw(d, nil, out)
        assert.is_false(panel.next:IsShown())
        assert.is_nil(panel.main.Recommendation)
        draw("arcane_blast", 0, 5)
        T.Style.Clear(d)
        assert.is_false(panel.next:IsShown())
        assert.is_nil(panel.main.Recommendation)
    end)

    it("advances the preview pair together and hides both actions for tracker-only specs", function()
        local parent = H.CreateFrame("Frame", nil, H.env.UIParent)
        T.Preview(parent, panel.spec)
        local sample = parent.trackerPreview
        watch(sample.main)
        watch(sample.next)
        T.Paint(sample, 0, nil, 0)
        assert.is_true(sample.next:IsShown())
        local forecast = sample.next.Image
        T.Paint(sample, 0, nil, 3)
        assert.equals(forecast, sample.main.Image)
        assert.is_true(sample.next:IsShown())
        T.Preview(parent, T.byKey["PRIEST:holy"])
        assert.is_false(sample.main:IsShown())
        assert.is_false(sample.next:IsShown())
        assert.is_nil(lit)
    end)

    it("anchors each kind of effect to its own row and restores default sizes on reconfiguration", function()
        local effects = assert(panel.effects)
        for _, key in ipairs({ "buffs", "cooldowns", "resource" }) do
            assert.equals(effects, panel.rows[key]:GetParent())
        end
        assert.equals(panel.rows.cooldowns, panel.rail:GetParent())
        assert.equals(panel.rows.resource, panel.resource:GetParent())
        assert.equals(panel.rows.buffs, panel.orbs[1]:GetParent())
        assert.equals(panel.rows.cooldowns, panel.timers[1]:GetParent())
        local p = panel.settings
        p.mainSize, p.nextSize = 87, 57
        T.ConfigurePanel(panel, panel.spec, p)
        assert.same({ 87, 57 }, { panel.main.diameter, panel.next.diameter })
        p.mainSize, p.nextSize = nil, nil
        T.ConfigurePanel(panel, panel.spec, p)
        assert.same({ 72, 50 }, { panel.main.diameter, panel.next.diameter })
    end)

    it("includes manually offset effects in the screen bounds until hidden", function()
        local p = panel.settings
        p.effects.mana = { x = 100, y = -100 }
        T.ConfigurePanel(panel, panel.spec, p)
        assert.same({ 0, 100, 0, 100 }, { panel.padLeft, panel.padRight, panel.padTop, panel.padBottom })
        p.effects.mana.hidden = true
        T.ConfigurePanel(panel, panel.spec, p)
        assert.same({ 0, 0, 0, 0 }, { panel.padLeft, panel.padRight, panel.padTop, panel.padBottom })
    end)

    it("fits an enlarged detached timeline back between the other rows in the workshop", function()
        local p = panel.settings
        p.rows = { cooldowns = { x = 200, y = -100, scale = 2 } }
        local frame = H.CreateFrame("Frame", nil, H.env.UIParent)
        T.Preview(frame, panel.spec)
        local rows = frame.trackerPreview.rows
        local buffs, cds, mana = rows.buffs, rows.cooldowns, rows.resource
        assert.equals(2, cds.factor)
        assert.is_true(buffs.y - buffs.height / 2 >= cds.y + cds.height)
        assert.is_true(mana.y + mana.height / 2 <= cds.y - cds.height)
    end)

    it("uses observed school stacks for the mage ring and drops them on a filtered or non-mage kit", function()
        local stacks = 2
        T.Read = function(e)
            if e.key == "arcane_blast" then
                return true, stacks, 8
            end
        end
        T.Paint(panel, now, out)
        local ring = panel.mage
        assert.equals(2, ring.count)
        stacks = nil
        T.Paint(panel, now, out)
        assert.equals(0, ring.count)
        local p = panel.settings
        p.effects.arcane_blast = { hidden = true }
        T.ConfigurePanel(panel, panel.spec, p)
        assert.is_nil(ring.row)
        for key, effect in pairs({ fire = "heating_up", frost = "fingers_of_frost" }) do
            local spec = T.byKey["MAGE:" .. key]
            T.ConfigurePanel(panel, spec, T.Settings(H.Rekili.DB.profile.trackers, spec))
            T.Paint(panel, 0, nil, 2)
            assert.equals(effect, ring.row.e.key)
            assert.equals(2, ring.count)
        end
        watch(ring.ring)
        local priest = T.byKey["PRIEST:shadow"]
        T.ConfigurePanel(panel, priest, T.Settings(H.Rekili.DB.profile.trackers, priest))
        assert.is_nil(ring.row)
        assert.is_false(ring.ring:IsShown())
        assert.is_nil(lit)
    end)

    it("keeps the compact footprint stable across procs and makes room for custom clocks", function()
        draw("arcane_blast", 0, 5)
        assert.equals(328, panel.width)
        assert.equals(120, panel.height)
        draw("arcane_blast", 0, nil)
        assert.equals(328, panel.width)
        assert.equals(120, panel.height)
        local p = panel.settings
        for i = 1, T.limit do
            assert(T.Add(p, panel.spec, 100000 + i, "buff"))
        end
        T.ConfigurePanel(panel, panel.spec, p)
        T.Paint(panel, 0, nil, 0)
        assert.is_true(panel.stripWidth >= #panel.orbs * 29)
        assert.is_true(panel.orbs[#panel.orbs].diameter >= 24)
    end)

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
        assert.is_false(panel.next:IsShown())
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
