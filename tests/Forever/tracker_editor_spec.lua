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
        assert.are.equal(9, f.index)
        click(f.prev)
        assert.are.equal(1, f.index)
        click(f.next)
        assert.are.equal(9, f.index)
        click(f.remove)
        assert.are.equal(1, #p.custom)
        click(f.remove)
        assert.are.equal(0, #p.custom)
        assert.are.equal(8, f.index)
    end)
end)
