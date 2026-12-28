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

    local function watchTooltip()
        local tip = H.env.GameTooltip
        tip.calls, tip.auraCalls = 0, 0
        H.env.GameTooltip_SetDefaultAnchor = function(tooltip, owner)
            assert.equals(tip, tooltip)
            tooltip:SetOwner(owner)
        end
        H.env.GameTooltip_SetTitle = function(tooltip, text)
            tooltip.content = text
        end
        H.env.GameTooltip_AddNormalLine = function(tooltip, text, wrap)
            assert.is_true(wrap)
            tooltip.body = text
        end
        function tip:SetOwner(owner)
            self.owner, self.content, self.body = owner, nil, nil
        end
        function tip:GetOwner()
            return self.owner
        end
        function tip:Hide()
            self.owner = nil
        end
        function tip:SetSpellByID(id)
            self.calls = self.calls + 1
            if id == self.missing then
                self:Hide()
                return false
            end
            self.content = "spell:" .. id
            return true
        end
        function tip:SetItemByID(id)
            self.content = "item:" .. id
            return true
        end
        function tip:SetUnitAuraByAuraInstanceID(unit, id)
            self.auraCalls = self.auraCalls + 1
            self.content = unit .. ":" .. id
            return true
        end
        function tip:NumLines()
            return self.content == self.empty and 0 or self.content == self.titleOnly and 1 or 2
        end
        return tip
    end

    local function hover(icon, event)
        icon:GetScript(event or "OnEnter")(icon)
    end

    it("follows the hovered recommendation through in-place updates and releases only its own tooltip", function()
        local tip = watchTooltip()
        draw("arcane_blast", 0, 5)
        assert.equals(0, tip.calls)
        hover(panel.main)
        assert.equals(panel.main, tip.owner)
        assert.equals("spell:400574", tip.content)
        draw("arcane_blast", 0, 4)
        assert.equals(1, tip.calls)
        draw("arcane_missiles", 0, 3)
        assert.equals("spell:5143", tip.content)
        hover(panel.main, "OnLeave")
        assert.is_nil(tip.owner)
        out.recs[2].iconOverride = 135808
        T.Style.Draw(d, nil, out)
        hover(panel.next)
        assert.equals("spell:5143", tip.content)
        out.recs[2].item = 6948
        T.Style.Draw(d, nil, out)
        assert.equals("item:6948", tip.content)
        tip:SetOwner(d)
        draw("arcane_blast", 0, 1)
        hover(panel.next, "OnLeave")
        assert.equals(d, tip.owner)
    end)

    it("shows a click-through supply tooltip and follows item changes even with the same icon", function()
        local tip, S, F = watchTooltip(), H.ns.Supplies, H.ns.Facade
        local create, clicks, motion = F.CreateFrame
        F.CreateFrame = function(...)
            local f = create(...)
            function f:EnableMouse(enabled)
                clicks, motion = enabled, enabled
            end
            function f:SetMouseClickEnabled(enabled)
                clicks = enabled
            end
            function f:SetMouseMotionEnabled(enabled)
                motion = enabled
            end
            return f
        end
        local item = S.items[13511]
        S.Advice = function()
            return item, "Buff", 1
        end
        d.Active, d.supplyNext = true, nil
        S.Tick(d, out, now)
        local hint = assert(d.supplyHint)
        assert.is_false(clicks)
        assert.is_true(motion)
        hover(hint)
        assert.equals(hint, tip.owner)
        assert.equals("item:13511", tip.content)
        assert.equals(S.Note(item), tip.body)
        item = S.items[250343]
        assert.equals(hint.texture, item.icon)
        S.Tick(d, out, now + 0.3)
        assert.equals("item:250343", tip.content)
        hover(hint, "OnLeave")
        assert.is_nil(tip.owner)
        tip.empty = "item:250343"
        hover(hint)
        assert.equals(S.Name(item), tip.content)
        assert.equals(S.Note(item), tip.body)
        item = S.items[250934]
        local status = H.Rekili.Engine.Output.status
        H.ns.Trackers.Current = function()
            return H.ns.Trackers.byKey["MAGE:fire"]
        end
        for i, pack in ipairs({ "Fire (wowsims.com)", "Frostfire (wowsims.com)" }) do
            status.packName = pack
            S.Tick(d, out, now + 0.3 + i * 0.3)
            assert.equals("item:250934", tip.content)
            assert.equals(S.Note(item, S.Timing("MAGE:fire", pack)), tip.body)
        end
        hover(hint, "OnHide")
        assert.is_nil(tip.owner)
        tip:SetOwner(d)
        hover(hint, "OnHide")
        assert.equals(d, tip.owner)
    end)

    it("updates pooled effects and cooldowns, including when the client has no tooltip for an aura", function()
        local tip = watchTooltip()
        tip.missing = 400589
        draw("arcane_blast", 0, 5)
        local icon = panel.orbs[1]
        hover(icon)
        assert.equals(icon, tip.owner)
        assert.equals("Missile Barrage", tip.content)
        assert.matches("Arcane Missiles", tip.body)
        T.Read = function(e)
            if e.key == "arcane_blast" or e.key == "fire_blast" then
                return true, 1, 3
            end
        end
        T.Style.Draw(d, nil, out)
        assert.equals("spell:400573", tip.content)
        hover(icon, "OnHide")
        assert.is_nil(tip.owner)
        hover(panel.timers[1])
        assert.equals("spell:10199", tip.content) -- highest learned Fire Blast rank
        tip.empty = tip.content
        hover(panel.timers[1])
        assert.equals("Fire Blast", tip.content)
    end)

    it("uses the target's Blizzard aura tooltip and falls back to the spell if the aura is already gone", function()
        local tip = watchTooltip()
        local spec = T.byKey["MAGE:fire"]
        T.ConfigurePanel(panel, spec, T.Settings(H.Rekili.DB.profile.trackers, spec))
        T.Read = function(e)
            if e.key == "ignite" then
                return true, 1, 3, 715
            end
        end
        T.Paint(panel, now)
        hover(panel.orbs[1])
        assert.equals("target:715", tip.content)
        tip.SetUnitAuraByAuraInstanceID = function()
            error("aura no longer available")
        end
        hover(panel.orbs[1])
        assert.equals("spell:412538", tip.content)
    end)

    it("uses the native live aura, refreshes on a changed stack or instance and never uses it for previews", function()
        local tip = watchTooltip()
        local count, instance = 3, 812
        T.Read = function(e)
            if e.key == "heating_up" then
                return true, count, 10, instance
            end
        end
        T.Paint(panel, now)
        hover(panel.orbs[1])
        assert.equals("player:812", tip.content)
        T.Paint(panel, now + 0.1)
        assert.equals(1, tip.auraCalls)
        count = 1
        T.Paint(panel, now + 0.2)
        assert.equals(2, tip.auraCalls)
        instance = 891
        T.Paint(panel, now + 0.3)
        assert.equals("player:891", tip.content)
        tip.titleOnly = "spell:400625"
        T.Paint(panel, 0, nil, 0)
        hover(panel.orbs[3])
        assert.equals(3, tip.auraCalls)
        assert.equals("spell:400625", tip.content)
        assert.matches("Pyroblast", tip.body)
        assert.matches("25%%", tip.body)
    end)

    it("keeps the native spell title and adds the client's description when the body is missing", function()
        local tip = watchTooltip()
        tip.titleOnly = "spell:400589"
        H.ns.Facade.C_Spell.GetSpellDescription = function(id)
            assert.equals(400589, id)
            return "Localized client description"
        end
        draw("arcane_blast", 0, 5)
        hover(panel.orbs[1])
        assert.equals("Localized client description", tip.body)
    end)

    it("uses the same Blizzard spell tooltip for the workshop effect list and its preview", function()
        local tip = watchTooltip()
        T.Open(T.byKey["MAGE:arcane"])
        local editor = H.env.RekiliTrackerEditor
        hover(editor.rows[3])
        assert.equals("spell:400625", tip.content)
        hover(editor.rows[3], "OnLeave")
        assert.is_nil(tip.owner)
        hover(editor.preview.trackerPreview.orbs[3])
        assert.equals("spell:400625", tip.content)
    end)

    it("tracks the demo spell swap and names combo points without showing Eviscerate", function()
        local tip = watchTooltip()
        T.Paint(panel, 0, nil, 0)
        hover(panel.next)
        assert.equals("spell:5143", tip.content)
        T.Paint(panel, 0, nil, 3)
        assert.equals("spell:400573", tip.content)
        hover(panel.main)
        assert.equals("spell:5143", tip.content)
        local spec = T.byKey["ROGUE:combat"]
        T.ConfigurePanel(panel, spec, T.Settings(H.Rekili.DB.profile.trackers, spec))
        T.Paint(panel, 0, nil, 0)
        hover(panel.orbs[4])
        assert.equals("Combo points", tip.content)
        assert.matches("finishing moves", tip.body)
    end)

    it("shows the second press including repeats, binding and icon overrides without making it actionable", function()
        draw("arcane_blast", 0, 5)
        assert.is_true(panel.next:IsShown())
        assert.is_nil(panel.next.caption)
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

    it("follows the host only for automatic or EllesmereUI themes and restores pooled icons and fonts", function()
        local p, main = panel.settings, panel.main
        local accent, timer, font, calls = nil, nil, nil, 0
        function main.rim:SetVertexColor(...)
            accent = { ... }
        end
        function main.key:SetFont(...)
            font = { ... }
        end
        function main.time:SetTextColor(...)
            timer = { ... }
        end
        watch(panel.crystals.ring)
        local api = {
            GetAccentColor = function()
                calls = calls + 1
                return 0.1, 0.8, 0.4
            end,
            ApplyModuleFont = function(text, _, size)
                text:SetFont("Host", size, "")
            end,
        }
        H.ns.EllesmereUI = { active = true, api = api }
        T.ConfigurePanel(panel, panel.spec, p)
        assert.equals("ellesmere", panel.theme)
        assert.is_nil(p.theme)
        assert.same({ 0.1, 0.8, 0.4 }, accent)
        assert.same({ "Host", 15, "" }, font)
        assert.is_false(panel.crystals.ring:IsShown())
        for _, b in ipairs({ main, panel.next, panel.orbs[1], panel.timers[1] }) do
            assert.is_false(b.round)
        end
        T.Paint(panel, 0, nil, 3)
        assert.is_true(panel.crystals.count > 0)
        draw("arcane_missiles", 0, 2.5)
        assert.equals(1, calls)
        assert.is_true(main.light:IsShown())
        assert.equals("RekiliTrackerSpend", lit)
        assert.same({ 1, 0.38, 0.22 }, timer)

        p.theme = "lunar"
        T.ConfigurePanel(panel, panel.spec, p)
        assert.same({ 0.76, 0.88, 1 }, accent)
        assert.is_false(panel.crystals.ring:IsShown())
        assert.are_not.equal("Host", font[1])
        assert.equals("OUTLINE", font[3])
        for _, b in ipairs({ main, panel.next, panel.orbs[1], panel.timers[1] }) do
            assert.is_true(b.round)
        end
        p.theme = "rekili"
        T.ConfigurePanel(panel, panel.spec, p)
        assert.is_true(panel.crystals.ring:IsShown())
        assert.same({ 1, 1, 1 }, accent)
        assert.same({ 11, 9 }, { main.sprite, panel.next.sprite })
        assert.same({ 328, 120 }, { panel.width, panel.height })
        assert.equals(1, calls)
        assert.same({}, H.errors)
    end)

    it("keeps an explicit square look available when the optional host is disabled", function()
        local p = panel.settings
        p.theme = "ellesmere"
        T.ConfigurePanel(panel, panel.spec, p)
        assert.is_false(panel.main.round)
        local edge = panel.main.edge
        p.theme = "auto"
        T.ConfigurePanel(panel, panel.spec, p)
        assert.is_true(panel.main.round)
        assert.equals("rekili", panel.theme)
        p.theme = "ellesmere"
        T.ConfigurePanel(panel, panel.spec, p)
        assert.equals(edge, panel.main.edge)
        assert.same({}, H.errors)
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
        assert.is_nil(sample.next.caption)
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
        p.mainSize, p.nextSize = 40, 96
        T.ConfigurePanel(panel, panel.spec, p)
        assert.equals(panel.next.diameter, panel.actionHeight)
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

    it("keeps observed Mage charges and reuses the ring for another class", function()
        local stacks = 2
        T.Read = function(e)
            if e.key == "arcane_blast" then
                return true, stacks, 8
            end
        end
        T.Paint(panel, now, out)
        local ring = panel.crystals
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
        assert.equals("shadow_weaving", ring.row.e.key)
        assert.is_true(ring.ring:IsShown())
        assert.is_nil(lit)
    end)

    it("uses each preset's own effect, class artwork and socket count in a reused preview", function()
        local db, ring = H.Rekili.DB.profile.trackers, panel.crystals
        local texture
        function ring.crystal.facet:SetTexture(file)
            texture = file
        end
        watch(panel.main)
        watch(ring.crystal)
        for _, spec in ipairs(T.catalog) do
            local p = T.Settings(db, spec)
            T.ConfigurePanel(panel, spec, p)
            T.Paint(panel, 0, nil, 1)
            assert.equals("Interface\\AddOns\\Rekili\\Textures\\" .. spec.class, texture, spec.key)
            assert.is_true(ring.crystal:IsShown(), spec.key)
            if spec.trackerOnly then
                assert.is_nil(ring.row, spec.key)
                assert.is_false(panel.main:IsShown(), spec.key)
                assert.is_false(panel.next:IsShown(), spec.key)
            else
                local row = assert(ring.row, spec.key)
                assert.is_true(row.e.observed or row.e.power == 4, spec.key)
                assert.is_true(panel.main:IsShown(), spec.key)
                assert.is_true(panel.next:IsShown(), spec.key)
                assert.equals(row.amount, ring.count, spec.key)
                assert.equals(row.e.max or 1, ring.capacity, spec.key)
                assert.is_true(ring.capacity <= 6, spec.key)
            end
        end
        assert.same({}, H.errors)
    end)

    it("clears all six sockets when filtered, hidden or switched to a single proc", function()
        local spec = T.byKey["WARLOCK:demonology"]
        local p = T.Settings(H.Rekili.DB.profile.trackers, spec)
        T.ConfigurePanel(panel, spec, p)
        local m = panel.crystals
        for _, gem in ipairs(m.gems) do
            watch(gem)
            watch(gem.tint)
        end
        local amount = 6
        T.Read = function(e)
            if e.key == "demonic_brand" or e.key == "shadow_trance" then
                return true, amount, 5
            end
        end
        p.effects.demonic_brand = { stacks = 3 }
        T.ConfigurePanel(panel, spec, p)
        T.Paint(panel, now, out)
        assert.equals(6, m.count)
        assert.is_true(m.gems[6].tint:IsShown())
        amount = 2
        T.Paint(panel, now, out)
        assert.equals(0, m.count)
        assert.is_false(m.gems[1].tint:IsShown())
        p.effects.demonic_brand.hidden = true
        T.ConfigurePanel(panel, spec, p)
        for _, gem in ipairs(m.gems) do
            assert.is_false(gem:IsShown())
        end
        local aff = T.byKey["WARLOCK:affliction"]
        T.ConfigurePanel(panel, aff, T.Settings(H.Rekili.DB.profile.trackers, aff))
        amount = nil -- confirmed presence, no application count
        T.Paint(panel, now, out)
        assert.equals("shadow_trance", m.row.e.key)
        assert.equals(1, m.count)
        assert.is_true(m.gems[1].tint:IsShown())
        for i = 2, 6 do
            assert.is_false(m.gems[i]:IsShown())
        end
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

    it("uses the Warrior preset by default and restores the saved queue on request", function()
        local W = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert(headless.cycle(W, W.ctl.now + 0.2))
        assert.equals("WARRIOR:arms", W.ns.Trackers.Current().key)
        assert.equals(W.ns.Trackers.Style, W.ns.UI.Displays.Primary.style)
        W.Rekili:CmdLine("trackers off")
        assert.is_false(W.ns.UI.Displays.Primary.style == W.ns.Trackers.Style)
        assert.same({}, W.errors)
    end)
end)
