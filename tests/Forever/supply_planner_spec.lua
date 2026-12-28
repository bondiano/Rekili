local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

local function click(b)
    b:GetScript("OnClick")(b)
end

-- Game.harness.headless stubs IsShown as false for all widgets.
local function visibility(widget, shown)
    function widget:IsShown()
        return shown
    end
    function widget:SetShown(value)
        shown = value
    end
    function widget:Show()
        shown = true
    end
    function widget:Hide()
        shown = false
        local hide = self:GetScript("OnHide")
        if hide then
            hide(self)
        end
    end
end

local function pick(w, key)
    w:SetValue(key)
    w:Fire("OnValueChanged", key)
end

describe("raid and shopping window", function()
    local H, S, T, f, db
    before_each(function()
        H = headless.new({ character = mage.Frost.character() })
        assert.same({}, H.loadErrors)
        H.FontMetrics(6, 14)
        H.Rekili.Engine.Output.status.specID = mage.Frost.SPEC
        S, T = H.ns.Supplies, H.ns.Trackers
        db = H.Rekili.DB.profile.supplies
        H.Rekili:CmdLine("shop")
        f = assert(H.env.RekiliSupplyPlanner)
        visibility(f, true)
        visibility(f.copyPanel, false)
        visibility(f.copy, true)
        visibility(f.empty, false)
        -- The headless native widget has no implementation of text selection.
        function f.copyPanel.box:HighlightText()
            self.selection = self:GetText()
        end
    end)
    after_each(function()
        assert.same({}, H.errors)
    end)

    it("browses every plan without changing the rotation, raid always returns to the player", function()
        local status = H.Rekili.Engine.Output.status
        local pack = status.packName
        for _, spec in ipairs(T.catalog) do
            pick(f.class, spec.class)
            pick(f.tree, spec.key)
            assert.equals(spec, f.spec)
            assert.equals(S.plans[spec.key][1], f.rows[1].data.row)
            assert.equals(2, db.hours)
            assert.equals(pack, status.packName)
        end
        local selected = f.spec
        click(f.raid)
        assert.equals(T.Current(), f.spec)
        assert.equals("raid", f.mode)
        click(f.shop)
        assert.equals(selected, f.spec)
        assert.equals("shop", f.mode)
        H.Rekili:CmdLine("supplies raid")
        assert.equals("raid", f.mode)
        H.Rekili:CmdLine("shopping")
        assert.equals("shop", f.mode)
    end)

    it("previews a different priority in shopping without changing the live raid checklist", function()
        local status = H.Rekili.Engine.Output.status
        status.packName = "Frost (wowsims.com)"
        pick(f.class, "HUNTER")
        pick(f.tree, "HUNTER:survival/3")
        assert.equals("Survival Turret (wowsims.com)", f.pack)
        assert.is_nil(f.export:find("Dragonbreath Chili", 1, true))
        click(f.raid)
        assert.equals("Frost (wowsims.com)", f.pack)
        click(f.shop)
        assert.equals("Survival Turret (wowsims.com)", f.pack)
        pick(f.tree, "HUNTER:survival")
        assert.is_truthy(f.export:find("Dragonbreath Chili", 1, true))
        assert.equals("Frost (wowsims.com)", status.packName)
    end)

    it("edits goals, paginates, skips and restores them across modes", function()
        local first = f.rows[1]
        local goal = first.data.goal
        click(first.plus)
        assert.equals(goal + 1, first.data.goal)
        click(first.minus)
        assert.equals(goal, first.data.goal)
        first.amount:SetText("24")
        first.amount:GetScript("OnEnterPressed")(first.amount)
        assert.equals(24, first.data.goal)
        click(f.hours[1])
        assert.equals(1, db.hours)
        assert.equals(first.data.row.qty[1], first.data.goal)
        click(f.hours[2])
        assert.equals(24, first.data.goal)
        click(f.next)
        assert.equals(S.plans[f.spec.key][9], first.data.row)
        f:GetScript("OnMouseWheel")(f, 1)
        assert.equals(1, f.page)
        click(f.raid)
        click(first.skip)
        assert.equals("skip", first.data.status)
        assert.equals(0, first.data.goal)
        click(f.shop)
        assert.equals(0, first.data.goal)
        click(f.reset)
        assert.equals(goal, first.data.goal)
        click(f.raid)
        click(first.skip)
        click(first.skip)
        assert.equals(goal, first.data.goal)
    end)

    it("counts alts opt-in, exports only shortfalls and closes the copy selection when stock changes", function()
        local id = f.rows[1].data.row.id
        S.Stock = function(item, alts)
            if item == id then
                return 1, 0, 0, alts and 99 or 0, 120, 120
            end
            return 999, 0, 0, 0, 120, 120
        end
        S.OnStockChanged()
        click(f.filterBtn)
        assert.is_nil(f.rows[2].data)
        assert.equals(f.rows[1].data.name .. " x" .. (f.rows[1].data.goal - 1), f.export)
        click(f.copy)
        assert.equals(f.export, f.copyPanel.box.selection)
        assert.is_true(f.copyPanel:IsShown())
        S.OnStockChanged()
        assert.is_false(f.copyPanel:IsShown())
        click(f.alts)
        assert.is_true(db.includeAlts)
        assert.is_true(f.empty:IsShown())
        assert.equals("", f.export)
        assert.is_false(f.copy:IsShown())
        click(f.filterBtn)
        assert.is_false(f.empty:IsShown())
        click(f.rows[1])
        assert.equals(f.rows[1].data.name, f.copyPanel.box:GetText())
        click(f.copyPanel.close)
        assert.is_false(f.copyPanel:IsShown())
    end)

    it("toggles the buff panel from Raid or chat independently of Potions and the planner", function()
        visibility(f.buffPanel, false)
        assert.is_falsy(db.buffPanel)
        click(f.raid)
        assert.is_true(f.buffPanel:IsShown())
        click(f.buffPanel)
        assert.is_true(db.buffPanel)
        assert.is_true(f.buffPanel.rekiliSelected)
        click(f.shop)
        assert.is_false(f.buffPanel:IsShown())
        f:Hide()
        assert.is_true(db.buffPanel)
        H.Rekili:CmdLine("buffs off")
        assert.is_false(db.buffPanel)
        H.Rekili:CmdLine("buffs on")
        assert.is_true(db.buffPanel)
        H.Rekili:CmdLine("buffs")
        assert.is_false(db.buffPanel)
        assert.is_false(f:IsShown())
        assert.is_false(H.Rekili.DB.profile.toggles.potions.value)
    end)

    it("uses the global Potions control, collapses and opens automatically only on request", function()
        assert.is_false(H.Rekili.DB.profile.toggles.potions.value)
        click(f.potions)
        assert.is_true(H.Rekili.DB.profile.toggles.potions.value)
        click(f.minimize)
        assert.is_true(f.compact)
        assert.equals(f.summary:GetText(), f.badge.label:GetText())
        click(f.badge)
        assert.is_false(f.compact)
        click(f.lock)
        assert.is_true(db.locked)
        f:Hide()
        H.Fire("AUCTION_HOUSE_SHOW")
        assert.is_false(f:IsShown())
        H.Rekili:CmdLine("raid")
        click(f.auction)
        assert.is_true(db.auction)
        f:Hide()
        H.Fire("AUCTION_HOUSE_SHOW")
        assert.is_true(f:IsShown(), tostring(H.Rekili.ECount.AUCTION_HOUSE_SHOW_1) .. " auction events fired")
        assert.equals("shop", f.mode)
        H.Fire("AUCTION_HOUSE_CLOSED")
        assert.is_false(f:IsShown())
        S.Open("shop")
        H.Fire("AUCTION_HOUSE_CLOSED")
        assert.is_true(f:IsShown())
        f:GetScript("OnEvent")(f, "PLAYER_REGEN_DISABLED")
        assert.is_false(f:IsShown())
    end)
end)
