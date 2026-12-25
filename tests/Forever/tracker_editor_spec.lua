local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

local function click(b)
    b:GetScript("OnClick")(b)
end

local function pick(w, key)
    w:SetValue(key)
    w:Fire("OnValueChanged", key)
end

describe("class tracker workshop", function()
    local H, T, f, db, arc
    before_each(function()
        H = headless.new({ character = mage.Frost.character() })
        assert.same({}, H.loadErrors)
        H.FontMetrics(6, 14)
        T = H.ns.Trackers
        db = H.Rekili.DB.profile.trackers
        arc = T.byKey["MAGE:arcane"]
        T.Open(arc)
        f = H.env.RekiliTrackerEditor
    end)

    it("edits all trees without changing the active rotation", function()
        local pack = H.Rekili.Engine.Output.status.packName
        for _, spec in ipairs(T.catalog) do
            click(f.classes[spec.class])
            pick(f.tree, spec.key)
            assert.are.equal(spec, f.spec)
            assert.are.equal(spec, f.preview.trackerPreview.spec)
            click(f.rows[2])
            assert.are.equal(spec.effects[2].key, f.preview.trackerPreview.selected)
            local p = T.Settings(db, spec)
            click(f.visible)
            local c = p.effects[spec.effects[2].key]
            assert.is_true(c.hidden)
            click(f.rows[2].visibility)
            assert.is_false(c.hidden)
            click(f.swatches[2])
            assert.is_table(c.color)
            pick(f.target, "enemy")
            assert.are.equal("enemy", c.target)
            f.fields.x:GetScript("OnValueChanged")(f.fields.x, -14)
            assert.are.equal(-14, c.x)
            click(f.reset)
            assert.is_nil(p.effects[spec.effects[2].key])
        end
        assert.are.equal(pack, H.Rekili.Engine.Output.status.packName)
        assert.same({}, H.errors)
    end)

    it("names the crystal effect while it is enabled and clears its label for healers", function()
        pick(f.tree, "SHAMAN:enhancement")
        assert.equals("Crystals · Maelstrom Weapon", f.crystalName:GetText())
        click(f.rows[2].visibility)
        assert.equals("", f.crystalName:GetText())
        click(f.rows[2].visibility)
        assert.equals("Crystals · Maelstrom Weapon", f.crystalName:GetText())
        pick(f.tree, "SHAMAN:restoration")
        assert.equals("", f.crystalName:GetText())
    end)

    it("previews and remembers a theme for just the selected specialization", function()
        assert.equals("auto", f.theme:GetValue())
        pick(f.theme, "lunar")
        assert.equals("lunar", f.preview.trackerPreview.theme)
        assert.equals("lunar", T.Settings(db, arc).theme)
        pick(f.tree, "MAGE:frost")
        assert.equals("auto", f.theme:GetValue())
        assert.equals("rekili", f.preview.trackerPreview.theme)
        pick(f.theme, "ellesmere")
        assert.is_false(f.preview.trackerPreview.main.round)
        pick(f.tree, arc.key)
        assert.equals("lunar", f.theme:GetValue())
        assert.is_true(f.preview.trackerPreview.main.round)
        assert.same({}, H.errors)
    end)

    it("requires confirmation for a profile copy and keeps the HUD choice", function()
        local src = T.byKey["MAGE:fire"]
        T.Settings(db, src).scale = 0.75
        click(f.toggle)
        local enabled = T.On(db, arc)
        pick(f.source, src.key)
        click(f.copy)
        assert.is_nil(T.Settings(db, arc).scale)
        click(f.copy)
        assert.are.equal(0.75, T.Settings(db, arc).scale)
        assert.are.equal(enabled, T.On(db, arc))
    end)

    it("validates a custom effect and only deletes it on confirmation", function()
        local p = T.Settings(db, arc)
        f.id:SetText("0")
        click(f.add)
        assert.are.equal(0, #p.custom)
        f.id:SetText("15407")
        click(f.add)
        assert.are.equal(1, #p.custom)
        assert.are.equal(#arc.effects + 1, f.index)
        click(f.prev)
        assert.are.equal(1, f.index)
        click(f.next)
        assert.are.equal(9, f.index)
        click(f.rows[#arc.effects + 1 - 8])
        click(f.remove)
        assert.are.equal(1, #p.custom)
        click(f.remove)
        assert.are.equal(0, #p.custom)
        assert.are.equal(#arc.effects, f.index)
    end)

    it("keeps all custom slots accessible after the built-in Mage procs", function()
        local p = T.Settings(db, arc)
        for i = 1, T.limit do
            f.id:SetText(tostring(90000 + i))
            click(f.add)
        end
        assert.equals(T.limit, #p.custom)
        assert.equals(#arc.effects + T.limit, f.index)
        assert.equals("3 / 3", f.page:GetText())
        click(f.prev)
        assert.equals(9, f.index)
        click(f.next)
        assert.equals(17, f.index)
        assert.equals(p.custom[17 - #arc.effects], T.Effect(arc, p, f.index))
    end)
end)

describe("combat HUD controls", function()
    local H, T, f, p
    before_each(function()
        H = headless.new({ character = mage.Frost.character() })
        H.FontMetrics(6, 14)
        T = H.ns.Trackers
        T.Open(T.byKey["MAGE:arcane"])
        f = H.env.RekiliTrackerEditor
        p = T.Settings(f.db, f.spec)
    end)

    it("keeps the active spec, HUD switches and rotation separate from preview controls", function()
        local before = H.Rekili.Engine.Output.status.packName
        assert.equal("detailed", f.density:GetValue())
        pick(f.density, "raid")
        pick(f.motion, "off")
        click(f.cost)
        click(f.pin)
        assert.equal("raid", p.density)
        assert.equal("off", p.motion)
        assert.is_false(p.showCost)
        assert.is_boolean(p.effects[f.spec.effects[1].key].pinned)
        assert.equal(p, f.preview.trackerPreview.settings)
        pick(f.tree, "MAGE:frost")
        assert.equal("detailed", f.density:GetValue())
        assert.equal("subtle", f.motion:GetValue())
        assert.equal(before, H.Rekili.Engine.Output.status.packName)
        assert.same({}, H.errors)
    end)

    it("drags one preview effect, clamps the offsets and restores the demo", function()
        local panel = f.preview.trackerPreview
        local b = panel.orbs[1]
        local effect = b.tipEffect
        local update = panel:GetScript("OnUpdate")
        assert.is_truthy(effect)
        b:GetScript("OnDragStart")(b)
        local ghost = f.dragIcon
        assert.is_nil(panel:GetScript("OnUpdate"))
        -- The harness only supplies one coordinate for GetCenter.
        f.dragY = 14
        local x, y = f.dragX, f.dragY
        function ghost:GetCenter()
            return x + 250, y - 18
        end
        b:GetScript("OnDragStop")(b)
        assert.equal(update, panel:GetScript("OnUpdate"))
        assert.equal(100, p.effects[effect.key].x)
        assert.equal(-18, p.effects[effect.key].y)
        assert.equal(effect.key, panel.selected)
    end)

    it("round-trips just appearance and rejects incomplete or foreign shares without touching settings", function()
        p.theme, p.density, p.motion = "lunar", "raid", "full"
        p.mainSize, p.showCost, p.rows = 94, false, { buffs = { x = 33, y = 55, scale = 1.4 } }
        p.effects.heating_up = { color = { 0.1, 0.2, 0.3 }, x = 17, stacks = 3, hidden = true, pinned = true }
        local code = T.ExportLook(f.spec, p)
        assert.is_truthy(code:match("^Rekili:1:"))
        local dest = {
            effects = { heating_up = { stacks = 2 } },
            custom = {},
            enabled = false,
            rows = { buffs = { x = 42, y = 85 } },
        }
        assert.is_true(T.ImportLook(f.spec, dest, code))
        assert.equal("lunar", dest.theme)
        assert.equal(94, dest.mainSize)
        assert.is_false(dest.showCost)
        assert.is_false(dest.enabled)
        assert.same({ x = 42, y = 85, scale = 1.4 }, dest.rows.buffs)
        assert.same({ color = { 0.1, 0.2, 0.3 }, x = 17, stacks = 2, pinned = true }, dest.effects.heating_up)
        local before = H.ns.tableCopy(dest)
        for _, bad in ipairs({
            "",
            "Rekili:1:abc",
            code:sub(1, 20),
            H.Rekili.SerializeActionPack(H.Rekili:GetActivePack()) or "foreign",
        }) do
            assert.is_falsy(T.ImportLook(f.spec, dest, bad))
            assert.same(before, dest)
        end
    end)

    it("rejects malformed effect styles atomically even in a valid share envelope", function()
        p.effects.heating_up = { x = 14, color = { 0.1, 0.2, 0.3 }, pinned = true }
        local before = H.ns.tableCopy(p)
        local code = T.ExportLook(f.spec, p)
        for key, bad in pairs({ x = 999, y = false, size = 0, pinned = "yes", color = { 1, -1, 0 } }) do
            local data = H.ns.DecodeLook(code)
            data.motion = "off"
            data.effects.heating_up[key] = bad
            assert.is_false(T.ImportLook(f.spec, p, H.ns.EncodeLook(data)))
            assert.same(before, p)
        end
    end)

    it("keeps local looks by name and applies them on demand", function()
        local frame = H.ns.Facade.CreateFrame
        H.ns.Facade.CreateFrame = function(kind, ...)
            local obj = frame(kind, ...)
            if kind == "EditBox" then
                function obj:HighlightText()
                    self.highlighted = true
                end
            end
            return obj
        end
        pick(f.theme, "lunar")
        click(f.share)
        local box = f.library
        box.name:SetText("Ice")
        click(box.save)
        click(box.close)
        pick(f.theme, "rekili")
        click(f.share)
        pick(box.list, "Ice")
        assert.equal("rekili", p.theme)
        click(box.apply)
        assert.equal("lunar", p.theme)
        assert.equal("lunar", f.theme:GetValue())
    end)
end)
