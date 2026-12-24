local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

describe("class tracker rendering", function()
    local H, T, f, p, now, out, rec, readings, cells, read

    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert(headless.cycle(H, H.ctl.now + 0.2))
        H.FontMetrics(6, 14)
        T, now = H.ns.Trackers, H.ctl.now
        f = H.ns.UI.Displays.Primary.styleFrames.trackers
        p = f.settings
        out = H.Rekili.Engine.Output.Primary
        out.count, out.wanted = 1, 1
        rec = out.recs[1]
        rec.actionName, rec.actionID, rec.texture, rec.exact_time = "arcane_missiles", 5143, 136096, now
        rec.cost, rec.resource_type = 500, "mana"
        rec.floors = { mana = 3000 }
        readings, cells = {}, {}
        for i = 1, f.n do
            cells[f.cells[i].e.key] = f.cells[i]
        end
        read = T.Read
        T.Read = function(e)
            local state = readings[e.key]
            if state then
                return true, state.count, state.left, state.instance
            end
        end
    end)

    after_each(function()
        assert.same({}, H.errors)
    end)

    it("preserves the current action and refreshes the tooltip when a pooled effect changes identity", function()
        readings.missile_barrage = { left = 2.5, instance = 712 }
        assert.equals("arcane_missiles", T.Paint(f, now, out))
        assert.equals("2.5", f.main.time:GetText())
        local orb = f.orbs[1]
        assert.equals(712, orb.tipInstance)
        readings.missile_barrage, readings.heating_up = nil, { left = 2.5, instance = 718 }
        assert.is_nil(T.Paint(f, now, out))
        assert.equals(718, orb.tipInstance)
        assert.equals(400625, orb.tipSpell)
        assert.equals("", f.main.time:GetText())
        assert.equals(rec.actionName, f.main.Action)
    end)

    it("does not rewrite unchanged text, position, color or size, even on a new aura instance", function()
        readings.missile_barrage = { left = 8.82, instance = 20 }
        readings.fire_blast = { left = 4 }
        readings.mana = { count = 70 }
        T.Paint(f, now, out)
        local writes = 0
        local function wrote()
            writes = writes + 1
        end
        for _, b in ipairs({ f.main, f.orbs[1], f.timers[1], f.resource }) do
            b.ClearAllPoints, b.SetPoint, b.SetHeight = wrote, wrote, wrote
            b.value.SetText = wrote
            if b.time then
                b.time.SetText, b.time.SetTextColor = wrote, wrote
                b.rim.SetVertexColor = wrote
            end
        end
        f.resource.fill.SetColorTexture, f.resource.fill.SetSize = wrote, wrote
        f.main.key.SetText, f.main.caption.SetText = wrote, wrote
        readings.missile_barrage.instance = 21
        T.Paint(f, now, out)
        assert.equals(21, f.orbs[1].tipInstance)
        assert.equals(0, writes)
        readings.missile_barrage.left = 8.71
        T.Paint(f, now + 0.11, out)
        assert.equals(2, writes) -- proc and current action
    end)

    it("does not poll hidden timeline entries and restores them on a mode change", function()
        local reads = 0
        T.Read = function(e)
            if e.kind == "cooldown" then
                reads = reads + 1
                return true, nil, 4
            end
        end
        for _, mode in ipairs({ "detailed", "minimal", "raid" }) do
            p.density, p.timeline = mode, mode ~= "detailed"
            T.ConfigurePanel(f, f.spec, p)
            T.Paint(f, now, out)
            if mode == "raid" then
                assert.equals(3, reads)
                assert.is_true(f.rows.cooldowns.active)
            else
                assert.equals(0, reads)
                assert.is_false(f.rows.cooldowns.active)
            end
        end
    end)

    it("only asks for a target classification when an active effect needs a filter", function()
        local queries = 0
        H.ns.Facade.UnitExists = function()
            queries = queries + 1
            return true
        end
        H.ns.Facade.UnitCanAttack = function()
            return true
        end
        readings.arcane_blast, readings.heating_up = { count = 2 }, { count = 3 }
        T.Paint(f, now)
        assert.equals(0, queries)
        p.effects.arcane_blast, p.effects.heating_up = { target = "enemy" }, { target = "ally" }
        T.ConfigurePanel(f, f.spec, p)
        T.Paint(f, now)
        assert.equals(1, queries)
        assert.is_not_nil(cells.arcane_blast.widget)
        assert.is_nil(cells.heating_up.widget)
    end)

    it("keeps raid pins in place when neighboring auras disappear and quiets long clocks", function()
        p.density = "raid"
        p.effects.arcane_blast, p.effects.heating_up = { pinned = true }, { pinned = true }
        T.ConfigurePanel(f, f.spec, p)
        readings.arcane_blast, readings.heating_up = { count = 1, left = 7.1 }, { count = 2, left = 6.7 }
        readings.revelation_1248808 = { left = 8 }
        T.Paint(f, now, out)
        local pinned = cells.heating_up.widget
        assert.equals("7", pinned.time:GetText())
        local initial = pinned.anchorX
        assert.is_nil(cells.revelation_1248808.widget)
        readings.arcane_blast = nil
        readings.revelation_1248808.left = 2.3
        T.Paint(f, now, out)
        assert.equals(initial, cells.heating_up.widget.anchorX)
        assert.equals("2.3", cells.revelation_1248808.widget.time:GetText())
        assert.is_nil(cells.arcane_blast.widget)
    end)

    it("keeps observed crystals in Minimal and still signals an available spender", function()
        p.density = "minimal"
        T.ConfigurePanel(f, f.spec, p)
        readings.arcane_blast = { count = 4, left = 9 }
        readings.missile_barrage = { left = 8 }
        readings.heating_up = { left = 1.8 }
        assert.equals("arcane_missiles", T.Paint(f, now, out))
        assert.equals(4, f.crystals.count)
        assert.is_nil(cells.arcane_blast.widget)
        assert.is_not_nil(cells.missile_barrage.widget)
        assert.is_not_nil(cells.heating_up.widget)
        rec.exact_time = now + 2
        assert.is_nil(T.Paint(f, now, out))
        assert.is_nil(cells.missile_barrage.widget)
        assert.equals(4, f.crystals.count)
    end)

    it("marks the cost only on a matching affordable resource with a known capacity", function()
        T.Read = read
        local F = H.ns.Facade
        F.Known = function()
            return true
        end
        F.UnitPower = function()
            return 3000, 3000
        end
        F.UnitPowerMax = function()
            return 5000
        end
        T.Paint(f, now, out)
        local bar = f.resource
        assert.equals("60%", bar.value:GetText())
        assert.equals(18, bar.cost.width)
        F.UnitPowerMax = function()
            return 10000
        end
        T.Paint(f, now, out)
        assert.equals("30%", bar.value:GetText())
        assert.equals(9, bar.cost.width)
        rec.floors.mana = 499
        T.Paint(f, now, out)
        assert.is_false(bar.cost.drawn)
        rec.cost = 0
        T.Paint(f, now, out)
        assert.is_true(bar.free.drawn)
        assert.is_false(bar.cost.drawn)
        rec.resource_type = "rage"
        T.Paint(f, now, out)
        assert.is_false(bar.free.drawn)
        rec.resource_type, rec.floors.mana, rec.cost = "mana", 3000, 500
        p.showCost = false
        T.Paint(f, now, out)
        assert.is_false(bar.cost.drawn)
        p.showCost = true
        F.UnitPowerMax = function()
            return 0
        end
        T.Paint(f, now, out)
        assert.is_nil(cells.mana.widget)
    end)

    it("uses energy and rage units and suppresses costs beyond the live lower bound", function()
        T.Read = read
        local F = H.ns.Facade
        F.Known = function()
            return true
        end
        local lower = 37
        F.UnitPower = function()
            return 66, lower
        end
        local maximum = 100
        F.UnitPowerMax = function()
            return maximum
        end
        for key, resource in pairs({ ["ROGUE:combat"] = "energy", ["WARRIOR:arms"] = "rage" }) do
            local spec = T.byKey[key]
            T.ConfigurePanel(f, spec, T.Settings(H.Rekili.DB.profile.trackers, spec))
            rec.resource_type, rec.cost = resource, 30
            lower, maximum = 37, 100
            T.Paint(f, now, out)
            assert.is_true(f.resource.cost.drawn)
            assert.equals(54, f.resource.cost.width)
            maximum = resource == "energy" and 110 or 105
            T.Paint(f, now, out)
            assert.equals("66", tostring(f.resource.value:GetText()))
            assert.near(180 * 66 / maximum, f.resource.fill.width, 0.0001)
            assert.near(180 * 30 / maximum, f.resource.cost.width, 0.0001)
            lower = 29
            T.Paint(f, now, out)
            assert.is_false(f.resource.cost.drawn)
            assert.is_false(f.resource.free.drawn)
        end
    end)

    it("shows a sample cost without carrying it into an unknown live reading", function()
        T.Paint(f, 0, nil, 1)
        assert.is_true(f.resource.cost.drawn)
        readings.mana = { count = 72 }
        T.Paint(f, now, out)
        assert.is_false(f.resource.cost.drawn)
    end)

    it("keeps the closest raid cooldowns and scales confirmed buff windows to the rail", function()
        p.density = "raid"
        T.ConfigurePanel(f, f.spec, p)
        readings.arcane_blast = { count = 2, left = 15 }
        readings.missile_barrage = { left = 7.5 }
        readings.arcane_power, readings.presence_of_mind, readings.fire_blast =
            { left = 12 }, { left = 11 }, { left = 11 }
        T.Paint(f, now, out)
        assert.is_true(cells.arcane_blast.pinned)
        assert.is_true(cells.missile_barrage.pinned)
        assert.is_nil(cells.arcane_power.widget)
        assert.is_true(cells.presence_of_mind.widget.anchorX < cells.fire_blast.widget.anchorX)
        assert.equals(f.stripWidth / 4, f.rail.windows[1].width)
        assert.equals(f.stripWidth / 2, f.rail.windows[2].width)
        readings.arcane_power.left, readings.presence_of_mind.left = nil, 45
        readings.missile_barrage.left, readings.arcane_blast.left = nil, 31
        T.Paint(f, now, out)
        assert.is_nil(cells.presence_of_mind.widget)
        assert.is_nil(cells.arcane_power.widget)
        assert.is_false(f.rail.windows[1].drawn)
        assert.is_false(f.rail.windows[2].drawn)
    end)

    it("pulses only newly gained sockets and cancels on charge loss, timeout or reduced motion", function()
        local m = f.crystals
        readings.arcane_blast = { count = 1, left = 8 }
        T.Paint(f, now, out)
        assert.is_nil(m.gems[1].gainAt)
        readings.arcane_blast.count = 2
        T.Paint(f, now + 0.1, out)
        assert.is_nil(m.gems[1].gainAt)
        assert.equals(now + 0.1, m.gems[2].gainAt)
        T.Paint(f, now + 1, out)
        assert.is_nil(m.gems[2].gainAt)
        p.motion = "full"
        readings.arcane_blast.count = 4
        T.Paint(f, now + 1.1, out)
        assert.is_not_nil(m.gems[4].gainAt)
        readings.arcane_blast.count = 3
        T.Paint(f, now + 1.2, out)
        assert.is_nil(m.gems[4].gainAt)
        p.motion = "off"
        readings.arcane_blast.count = 4
        T.Paint(f, now + 1.3, out)
        assert.is_nil(m.gems[3].gainAt)
        assert.is_nil(m.gems[4].gainAt)
        assert.equals(4, m.count)
    end)

    it("reuses the same panel across all modes, presets and themes without leaking live drag handlers", function()
        for _, spec in ipairs(T.catalog) do
            local settings = T.Settings(H.Rekili.DB.profile.trackers, spec)
            for mode, theme in pairs({ detailed = "rekili", minimal = "lunar", raid = "ellesmere" }) do
                settings.density, settings.theme = mode, theme
                T.ConfigurePanel(f, spec, settings, "world")
                for _, t in ipairs({ 0, 3.2, 8.9 }) do
                    T.Paint(f, 0, nil, t)
                    for i = 1, f.n do
                        local r = f.cells[i]
                        if r.widget then
                            assert.equals(r.e, r.widget.tipEffect)
                            assert.is_nil(r.widget:GetScript("OnDragStart"))
                            assert.is_nil(r.widget:GetScript("OnDragStop"))
                        end
                    end
                    if spec.trackerOnly then
                        assert.is_false(f.resource.cost.drawn)
                        assert.is_false(f.resource.free.drawn)
                    end
                end
            end
        end
    end)
end)
