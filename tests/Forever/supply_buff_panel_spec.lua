local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

describe("consumable buff panel", function()
    local H, S, F, db, panel, now, status, auras, bags

    local function cell(id)
        for i = 1, panel.count do
            if panel.cells[i].tipItem == id then
                return panel.cells[i]
            end
        end
        return nil
    end

    local function tick(elapsed)
        now = now + (elapsed or 0.5)
        H.ctl.now = now
        panel:GetScript("OnUpdate")(panel, elapsed or 0.5)
    end

    local function show()
        H.Rekili:CmdLine("buffs on")
        panel = assert(H.env.RekiliBuffPanel)
    end

    before_each(function()
        H = headless.new({ character = mage.Frost.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        H.FontMetrics(6, 14)
        S, F = H.ns.Supplies, H.ns.Facade
        db, status = H.Rekili.DB.profile.supplies, H.Rekili.Engine.Output.status
        status.specID, status.packName = mage.Frost.SPEC, "Frost (wowsims.com)"
        auras, bags, now = {}, {}, H.ctl.now
        S.Stock = function(id)
            return bags[id] or 0, 0, 0, 0
        end
        F.UnitLevel = function()
            return 60
        end
        F.GetInventoryItemID = function()
            return 123
        end
        F.C_Item.GetWeaponEnchantInfo = function()
            return {}
        end
    end)

    after_each(function()
        assert.same({}, H.errors)
    end)

    local function mockBuffs()
        F.ObservedAura = function(unit, id, harmful, time)
            assert.equals("player", unit)
            assert.is_false(harmful)
            local expires = auras[id]
            if expires == "unknown" then
                return nil
            end
            return expires ~= nil and (expires == 0 or expires > time), nil, expires
        end
    end

    it("uses observed times for any known meal, including the transition from eating to Well Fed", function()
        local buffs = H.ctl.auras.player.HELPFUL
        buffs[1] = { spellId = 1248399, expirationTime = now + 30, applications = 0, auraInstanceID = 1 }
        H.Fire("UNIT_AURA", "player")
        show()
        local food = assert(cell(250072))
        assert.equals("eating", food.state)
        assert.equals("...", food.clock:GetText())
        buffs[2] = { spellId = 1248420, expirationTime = now + 900, applications = 0, auraInstanceID = 2 }
        H.Fire("UNIT_AURA", "player")
        tick(1)
        assert.equals("active", food.state)
        assert.equals("14:59", food.clock:GetText())
        local found
        for _, entry in ipairs(S.Raid(db, "MAGE:frost", now)) do
            if entry.row.id == 13935 then
                found = entry.status
                assert.equals(899, entry.seconds)
            end
        end
        assert.equals("covered", found)
        tick(899)
        assert.equals(food, cell(13935))
        assert.equals("missing", food.state)
        assert.equals("", food.clock:GetText())
    end)

    it("keeps a stable slot through warning, expiry and renewal without polling bags or cooldowns", function()
        mockBuffs()
        local function unexpected()
            error("a buff clock must not inspect inventory or item cooldowns")
        end
        F.C_Item.GetItemCount, F.C_Item.GetItemCooldown, F.C_Item.IsUsableItem = unexpected, unexpected, unexpected
        auras[17626], auras[11390] = now + 3661, now + 61
        bags[13454] = 3
        show()
        local arcane = assert(cell(9155))
        assert.equals("1:01:01", cell(13510).clock:GetText())
        assert.equals("1:01", arcane.clock:GetText())
        assert.is_nil(cell(13454))
        local colors = H.ns.RotationEditorTheme.colors
        assert.equals(colors.success, arcane.color)
        tick(1)
        assert.equals("1:00", arcane.clock:GetText())
        assert.equals(colors.advanced, arcane.color)
        tick(60)
        assert.equals(arcane, cell(13454))
        assert.equals("missing", arcane.state)
        assert.equals(colors.alert, arcane.color)
        auras[17539] = now + 1801
        tick(1)
        assert.equals("30:00", arcane.clock:GetText())
        assert.equals(colors.success, arcane.color)
    end)

    it("distinguishes hidden observations, untimed effects, class coverage and an absent buff", function()
        mockBuffs()
        bags[3383] = 4
        auras[17539], auras[21920], auras[1459] = "unknown", 0, now + 24
        show()
        assert.equals("?", cell(13454).clock:GetText())
        assert.equals("unknown", cell(13454).state)
        assert.equals("+", cell(17708).clock:GetText())
        assert.equals("active", cell(17708).state)
        assert.equals("covered", cell(3383).state)
        assert.equals("0:24", cell(3383).clock:GetText())
        assert.equals("missing", cell(13935).state)
        assert.is_nil(cell(250937))
        assert.is_nil(cell(13444))
        assert.is_nil(cell(2459))
        assert.is_false(H.Rekili.DB.profile.toggles.potions.value)
    end)

    it("follows the active pack and preset, including a used final optional bottle", function()
        mockBuffs()
        bags[6373], bags[3382] = 1, 1
        show()
        assert.is_nil(cell(6373)) -- off-role until actually used
        assert.equals("missing", cell(3382).state)
        auras[7844], bags[6373] = now + 2, 0
        tick()
        assert.equals("active", cell(6373).state)
        tick(2)
        assert.equals("missing", cell(6373).state)
        local frost
        for _, family in ipairs(S.plans["MAGE:frost"]) do
            if family.id == 17708 then
                frost = family
            end
        end
        S.SetGoal(db, "MAGE:frost", frost, 0)
        tick()
        assert.is_nil(cell(17708))
        db.hours = 1
        tick()
        assert.is_nil(cell(6373))
        assert.is_truthy(cell(17708))
        status.specID, status.packName = mage.Arcane.SPEC, "Jasnah Pure Arcane 38/10/3"
        tick()
        assert.is_truthy(cell(17708))
        status.packName = "Arcane (wowsims.com)"
        tick()
        assert.is_nil(cell(17708))
        assert.is_truthy(cell(6373))
    end)

    it("persists its own position, stops dragging in combat and resets without moving the planner", function()
        mockBuffs()
        db.x, db.y = 25, -25
        show()
        local locked = false
        F.InCombatLockdown = function()
            return locked
        end
        local grip = panel.grip
        function panel:GetLeft()
            return H.env.UIParent:GetWidth() / 2 + 23
        end
        function panel:GetTop()
            return H.env.UIParent:GetHeight() - 42
        end
        grip:GetScript("OnDragStart")(grip)
        assert.is_true(panel.moving)
        locked = true
        panel:GetScript("OnEvent")(panel, "PLAYER_REGEN_DISABLED")
        assert.is_falsy(panel.moving)
        assert.equals(23, db.buffX)
        assert.equals(-42, db.buffY)
        grip:GetScript("OnDragStart")(grip)
        assert.is_falsy(panel.moving)
        H.Rekili:CmdLine("buffs reset")
        assert.is_nil(db.buffX)
        assert.is_nil(db.buffY)
        assert.is_true(db.buffPanel)
        assert.equals(25, db.x)
        assert.equals(-25, db.y)
    end)

    it("covers every spec, keeping only usable preparation slots and the shortest dual coating", function()
        mockBuffs()
        for _, spec in ipairs(H.ns.Trackers.catalog) do
            H.ns.Trackers.Current = function()
                return spec
            end
            show()
            local food = 0
            for i = 1, panel.count do
                local item = panel.cells[i].item
                assert.is_nil(item.action)
                if item.kind == "food" then
                    food = food + 1
                end
            end
            assert.equals(1, food, spec.key)
        end
        H.ns.Trackers.Current = function()
            return H.ns.Trackers.byKey["ROGUE:assassination"]
        end
        F.C_Item.GetWeaponEnchantInfo = function(hand)
            return {
                { hasEnchant = true, enchantType = 3, timeLeft = hand == 0 and 90000 or 80000 },
                { hasEnchant = true, enchantType = 2, timeLeft = hand == 0 and 70000 or 10000 },
            }
        end
        tick()
        assert.equals("1:30", cell(8985).clock:GetText())
        assert.equals("1:20", cell(8928).clock:GetText())
        assert.equals("0:10", cell(18262).clock:GetText())
    end)
end)
