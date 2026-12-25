local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local SECRET = require("Game.State.helpers.fake_api").SECRET

local function returns(value)
    return function()
        return value
    end
end

describe("supply advice beside Primary", function()
    local H, S, F, T, profile, status, out, now, bags

    local function advice(key)
        local item = S.Advice(assert(T.byKey[key]), now, out)
        return item and item.id
    end

    before_each(function()
        H = headless.new({ character = mage.Frost.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        S, F, T = H.ns.Supplies, H.ns.Facade, H.ns.Trackers
        local output = H.Rekili.Engine.Output
        status, out = output.status, output.Primary
        now = H.ctl.now + 10
        H.ctl.now = now
        status.combat, status.combatStart, status.numTargets = true, now - 2, 1
        status.specID, status.packName = mage.Frost.SPEC, nil
        out.count, output.Defensives.count = 0, 0
        profile = H.Rekili.DB.profile
        profile.toggles.potions.value, profile.toggles.defensives.value = true, true

        bags = {}
        F.C_Item.GetItemCount = function(id)
            return bags[id] or 0
        end
        F.C_Item.IsUsableItem = returns(true)
        F.C_Item.GetItemCooldown = function()
            return 0, 0, 1
        end
        F.UnitLevel = returns(60)
        F.UnitIsDeadOrGhost, F.IsMounted, F.InCombatLockdown = returns(false), returns(false), returns(false)
        F.UnitCastingInfo, F.UnitChannelInfo = returns(nil), returns(nil)
        F.UnitCanAttack, F.UnitClassification, F.UnitGUID = returns(true), returns("worldboss"), returns("Boss")
        F.UnitCreatureType = function()
            return "Humanoid", 7
        end
        F.Known, F.UnitHealth, F.UnitHealthMax = returns(true), returns(5000), returns(5000)
        F.UnitPowerType, F.GetUnitSpeed = returns(3), returns(0)
    end)

    after_each(function()
        assert.same({}, H.errors)
    end)

    it("leaves an unchanged item hint alone and updates only its count after use", function()
        bags[250937] = 4
        H.FontMetrics(6, 14)
        local d = H.ns.UI.Displays.Primary
        d.Active, d.alpha, d.supplyNext = true, 1, nil
        S.Tick(d, out, now)
        local f = assert(d.supplyHint)
        local changes = {}
        function f.icon:SetTexture()
            changes.icon = true
        end
        function f.label:SetText()
            changes.label = true
        end
        function f.count:SetText(value)
            changes.count = value
        end
        S.Tick(d, out, now + 0.3)
        assert.same({}, changes)
        bags[250937] = 3
        S.Tick(d, out, now + 0.6)
        assert.same({ count = 3 }, changes)
    end)

    it("renders the current specialization and respects Potions, stock changes and hidden displays", function()
        assert.equals("MAGE:frost", T.Current().key)
        bags[250937], bags[250943] = 4, 8
        H.FontMetrics(6, 14)
        local d = H.ns.UI.Displays.Primary
        d.Active, d.alpha, d.supplyNext = true, 1, nil
        S.Tick(d, out, now)
        local hint = assert(d.supplyHint)
        assert.equals("4", hint.count:GetText())
        local shown = true
        function hint:Hide()
            shown = false
        end
        function hint:Show()
            shown = true
        end
        profile.toggles.potions.value = false
        S.Tick(d, out, now + 0.3)
        assert.is_false(shown)
        profile.toggles.potions.value = true
        bags[250937] = 2
        S.Tick(d, out, now + 0.6)
        assert.is_true(shown)
        assert.equals("2", hint.count:GetText())
        d.alpha = 0
        S.Tick(d, out, now + 0.61)
        assert.is_false(shown)
        d.alpha, status.specID = 1, nil
        S.Tick(d, out, now + 0.9)
        assert.is_false(shown)

        -- Fire Power is in the Fire plan only of these two trees.
        status.combat, status.specID = false, mage.Fire.SPEC
        F.IsResting, F.IsStealthed, F.ObservedAura = returns(false), returns(false), returns(false)
        bags[6373] = 9
        S.Tick(d, out, now + 1.2)
        assert.is_true(shown)
        assert.equals("9", hint.count:GetText())
        status.specID = mage.Frost.SPEC
        S.Tick(d, out, now + 1.5)
        assert.is_false(shown)
    end)

    it("does not duplicate either of the first two actions or a defensive item", function()
        bags[250937] = 1
        assert.equals(250937, advice("MAGE:frost"))
        out.count, out.recs[1], out.recs[2] = 2, {}, { item = 250937 }
        assert.is_nil(advice("MAGE:frost"))
        out.count = 1
        local defenses = H.Rekili.Engine.Output.Defensives
        defenses.count, defenses.recs[1] = 1, { item = 13446 }
        assert.is_nil(advice("MAGE:frost"))
        defenses.count = 0
        assert.equals(250937, advice("MAGE:frost"))
    end)

    it("honors a zero stock goal, per-action switches and Jasnah's native potion budget", function()
        bags[250937] = 1
        local key, db = "MAGE:frost", profile.supplies
        local row = S.plans[key][1]
        assert.equals(250937, row.id)
        S.SetGoal(db, key, row, 0)
        assert.is_nil(advice(key))
        S.Reset(db, key)
        assert.equals(250937, advice(key))
        local items = profile.specs[status.specID].items
        items.major_spellblasting_potion = { disabled = true }
        assert.is_nil(advice(key))
        items.major_spellblasting_potion = { toggle = "cooldowns" }
        profile.toggles.cooldowns.value = false
        assert.is_nil(advice(key))
        profile.toggles.cooldowns.value = true
        assert.equals(250937, advice(key))
        profile.packs.test = { author = "Jasnah Mage" }
        status.packName = "test"
        assert.is_nil(advice(key))
    end)

    it("requires a readable, usable bag item off cooldown at the correct level", function()
        local key = "MAGE:frost"
        for _, count in ipairs({ 0, SECRET }) do
            bags[250937] = count
            assert.is_nil(advice(key))
        end
        bags[250937] = 1
        for _, usable in ipairs({ false, SECRET }) do
            F.C_Item.IsUsableItem = returns(usable)
            assert.is_nil(advice(key))
        end
        F.C_Item.IsUsableItem = returns(true)
        F.C_Item.GetItemCooldown = returns(nil)
        assert.is_nil(advice(key))
        local start = now - 1
        F.C_Item.GetItemCooldown = function()
            return start, 120, 1
        end
        assert.is_nil(advice(key))
        now = start + 120
        F.UnitLevel = returns(54)
        assert.is_nil(advice(key))
        F.UnitLevel = returns(55)
        assert.equals(250937, advice(key))
    end)

    it("gives a matching boss potion priority, without guessing a secret creature type", function()
        bags[250943], bags[250955], bags[9224] = 1, 2, 3
        local key = "WARRIOR:fury"
        for _, case in ipairs({ { 1, 250955 }, { 3, 9224 }, { SECRET, 250943 } }) do
            F.UnitCreatureType = function()
                return nil, case[1]
            end
            assert.equals(case[2], advice(key))
        end
        F.UnitClassification, F.UnitExists = returns("normal"), returns(false)
        assert.is_nil(advice(key))
    end)

    it("waits for the cat's successful Ravage and clears the opener after combat", function()
        bags[250943] = 1
        local key = "DRUID:feral"
        assert.is_nil(advice(key))
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Other-Cast", 1234)
        assert.is_nil(advice(key))
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Ravage", 9867)
        assert.equals(250943, advice(key))
        H.Fire("PLAYER_REGEN_ENABLED")
        status.combat, status.combatStart = true, now
        assert.is_nil(advice(key))
        now = now + 8
        assert.equals(250943, advice(key))
    end)

    it("uses the energy upper bound and observed combo points before suggesting Tea", function()
        bags[7676] = 1
        local key = "ROGUE:assassination"
        local energy, points = 20, 2
        F.UnitPower = function()
            return 10, 5, energy
        end
        F.ObservedComboPoints = function()
            return points
        end
        assert.equals(7676, advice(key))
        energy = 21
        assert.is_nil(advice(key))
        energy, points = 15, 3
        assert.is_nil(advice(key))
        points = nil
        assert.is_nil(advice(key))
        assert.equals(7676, advice("ROGUE:combat"))
        assert.equals(7676, advice("DRUID:feral"))
        F.UnitPowerType = returns(0)
        assert.is_nil(advice("DRUID:feral"))
        F.UnitPowerType = returns(3)
        for _, key in ipairs({ "thistle_tea_only_during_eureka", "thistle_tea_during_death_mark" }) do
            H.Rekili.Engine.effective[key] = true
            assert.is_nil(advice("ROGUE:combat"))
            H.Rekili.Engine.effective[key] = false
        end
        F.Known = returns(false)
        assert.is_nil(advice("ROGUE:combat"))
    end)

    it("reserves potions for emergencies and spends a rune only with safe health and mana deficit", function()
        bags[250937], bags[13444], bags[20520], bags[13446] = 1, 1, 1, 1
        local key = "MAGE:frost"
        local mana = 4000
        F.UnitPowerType = returns(0)
        F.ObservedMana = function()
            return mana, 6000
        end
        F.GetManaRegen = function()
            return 200, 100
        end
        assert.equals(250937, advice(key))
        mana = 3250
        assert.equals(13444, advice(key))
        mana = 3251
        assert.equals(20520, advice(key))
        F.UnitHealth = returns(3499)
        assert.is_nil(advice(key))
        F.UnitHealth = returns(1000)
        mana = 1000
        assert.is_nil(advice(key))
        assert.equals(13446, advice("PRIEST:holy"))
        profile.toggles.defensives.value = false
        assert.is_nil(advice("PRIEST:holy"))
    end)

    it("holds the potion when mana is unknown and uses a conservative estimate when available", function()
        local key = "MAGE:frost"
        bags[250937], bags[13444] = 1, 1
        F.UnitPowerType, F.ObservedMana = returns(0), returns(nil)
        F.Known = returns(false)
        assert.is_nil(advice(key))
        F.Known = returns(true)
        F.UnitPowerMax, F.GetManaRegen = returns(6000), returns(0)
        local upper = 3500
        F.UnitPower = function()
            return 500, 300, upper
        end
        assert.equals(13444, advice(key))
        upper = 5000
        assert.equals(250937, advice(key))
    end)

    it("keeps an existing poison but can still recommend an independent weapon coating", function()
        local key = "ROGUE:assassination"
        status.combat = false
        F.IsResting, F.IsStealthed = returns(false), returns(false)
        F.GetInventoryItemID = returns(123)
        bags[8928], bags[18262] = 2, 1
        local layers = {}
        F.C_Item.GetWeaponEnchantInfo = returns(layers)
        assert.equals(8928, advice(key))
        layers[1] = { hasEnchant = true, enchantType = 3, timeLeft = 30000 }
        assert.same({ "active", 2, 30 }, { S.Inspect(S.items[8928], now) })
        assert.equals(18262, advice(key))
        layers[2] = { hasEnchant = true, enchantType = 2 }
        assert.is_nil(advice(key))
        F.GetInventoryItemID = returns(SECRET)
        assert.is_nil(advice(key))
    end)

    it("uses explosives only for grouped targets within safe range and respects movement", function()
        bags[10646], bags[260814] = 1, 1
        local key, range = "WARRIOR:fury", 10
        F.LibRangeCheck = {
            GetRange = function()
                return 0, range
            end,
        }
        assert.is_nil(advice(key))
        status.numTargets = 2
        assert.equals(10646, advice(key))
        F.UnitHealth = returns(625)
        assert.equals(260814, advice(key))
        F.UnitHealth = returns(5000)
        range = 30
        assert.equals(260814, advice(key))
        F.GetUnitSpeed = returns(2)
        assert.is_nil(advice(key))
        F.GetUnitSpeed = returns(0)
        range = 31
        assert.is_nil(advice(key))
    end)

    it("stops preparation while a mutually exclusive flask is observed via UNIT_AURA", function()
        local key = "MAGE:frost"
        bags[13512] = 1
        status.combat = false
        F.IsResting, F.IsStealthed = returns(false), returns(false)
        local buffs = H.ctl.auras.player.HELPFUL
        H.Fire("UNIT_AURA", "player")
        assert.equals(13512, advice(key))
        buffs[1] = { spellId = 17626, expirationTime = now + 300, applications = 0, auraInstanceID = 91 }
        H.Fire("UNIT_AURA", "player")
        assert.same({ "active", 1, 300 }, { S.Inspect(S.items[13512], now) })
        assert.is_nil(advice(key))
        buffs[1] = nil
        H.Fire("UNIT_AURA", "player")
        assert.equals(13512, advice(key))
        F.ObservedAura = returns(nil)
        assert.is_nil(advice(key))
    end)

    it("reserves the shared cooldown by pack, stock and total encounter length", function()
        local key = "HUNTER:survival"
        local registry = H.Rekili.Engine.Registry
        status.packName = "Survival Turret (wowsims.com)"
        bags[250943], bags[13444] = 2, 1
        F.UnitPowerType = returns(0)
        local mana = 6000
        F.ObservedMana = function()
            return mana, 6000
        end
        registry.TargetTimeLeft = returns(nil)
        assert.is_nil(advice(key))
        registry.TargetTimeLeft = returns(117)
        assert.equals(250943, advice(key))
        registry.TargetTimeLeft = returns(118)
        assert.is_nil(advice(key))
        registry.TargetTimeLeft = returns(148)
        status.packName = "Survival (wowsims.com)"
        assert.equals(250943, advice(key))
        status.packName = "Survival Melee (wowsims.com)"
        assert.is_nil(advice(key))
        bags[13444] = 0
        assert.equals(250943, advice(key))
        bags[13444] = 1
        F.UnitCreatureType = function()
            return "Beast", 1
        end
        bags[250955] = 1
        assert.equals(250955, advice(key))
        mana = 3750
        assert.equals(13444, advice(key))
        mana = 3751
        bags[250955] = 0
        assert.is_nil(advice(key))
    end)

    it("waits for the measured rage window and checks the upper bound", function()
        local key, high = "WARRIOR:fury", 40
        status.packName = "Fury 2H (wowsims.com)"
        bags[13442], bags[250943] = 1, 1
        F.UnitPowerType = returns(1)
        F.UnitPower = function()
            return 20, 0, high
        end
        H.Rekili.Engine.Registry.TargetTimeLeft = returns(138)
        assert.is_nil(advice(key))
        now = status.combatStart + 12
        assert.equals(13442, advice(key))
        high = 41
        assert.is_nil(advice(key))
        F.Known = returns(false)
        assert.is_nil(advice(key))
        bags[13442] = 0
        assert.equals(250943, advice(key))
    end)

    it("keeps armor for the tank holding the boss and preserves emergency healing", function()
        local key = "WARRIOR:protection"
        status.packName = "Protection (wowsims.com)"
        bags[13455] = 2
        F.UnitThreatSituation, F.UnitIsUnit = returns(0), returns(false)
        assert.is_nil(advice(key))
        F.UnitThreatSituation = returns(3)
        assert.equals(13455, advice(key))
        F.UnitHealth = returns(1250)
        assert.is_nil(advice(key))
        F.UnitThreatSituation, F.UnitIsUnit, F.UnitHealth = returns(SECRET), returns(SECRET), returns(5000)
        assert.is_nil(advice(key))
    end)

    it("adapts healer thresholds to duration, Mana Tide and safe health", function()
        local registry = H.Rekili.Engine.Registry
        local mana = 6250
        bags[20520], bags[13444] = 1, 1
        F.UnitPowerType, F.GetManaRegen = returns(0), returns(0)
        F.ObservedMana = function()
            return mana, 8500
        end
        registry.TargetTimeLeft = returns(88)
        assert.is_nil(advice("PRIEST:discipline"))
        assert.equals(13444, advice("PRIEST:holy"))
        assert.is_nil(advice("PALADIN:holy"))
        registry.TargetTimeLeft = returns(148)
        assert.equals(13444, advice("PALADIN:holy"))
        mana = 7000
        assert.equals(20520, advice("PRIEST:discipline"))
        assert.is_nil(advice("DRUID:restoration"))
        F.UnitHealth = returns(3499)
        assert.is_nil(advice("PRIEST:discipline"))
        F.UnitHealth = returns(5000)
        registry.TargetTimeLeft = returns(358)
        F.C_SpellBook.IsSpellKnown = returns(true)
        assert.is_nil(advice("SHAMAN:restoration"))
        F.C_SpellBook.IsSpellKnown = returns(false)
        assert.equals(20520, advice("SHAMAN:restoration"))
        mana = 4250
        F.C_SpellBook.IsSpellKnown = returns(true)
        assert.equals(13444, advice("SHAMAN:restoration"))
    end)

    it("tracks the selected hand for poison and both independent sharpening layers", function()
        status.combat = false
        F.IsResting, F.IsStealthed, F.GetInventoryItemID = returns(false), returns(false), returns(123)
        bags[8928], bags[8985], bags[18262] = 2, 2, 2
        local slots = { [0] = {}, [1] = {} }
        F.C_Item.GetWeaponEnchantInfo = function(index)
            return slots[index]
        end
        assert.equals(8985, advice("ROGUE:assassination"))
        assert.equals(8928, advice("ROGUE:combat"))
        slots[0][1] = { hasEnchant = true, enchantType = 3 }
        assert.equals(8928, advice("ROGUE:assassination"))
        slots[1][1] = { hasEnchant = true, enchantType = 3 }
        slots[0][2] = { hasEnchant = true, enchantType = 2 }
        assert.equals(18262, advice("ROGUE:assassination"))
        slots[1][2] = { hasEnchant = true, enchantType = 2 }
        assert.is_nil(advice("ROGUE:assassination"))
    end)
    it("reserves neither potion nor conjured cooldown for an unavailable item", function()
        local key = "MAGE:frost"
        status.packName = "Frost (wowsims.com)"
        H.Rekili.Engine.Registry.TargetTimeLeft = returns(88)
        F.UnitPowerType = returns(0)
        F.ObservedMana = function()
            return 6250, 8500
        end
        bags[13444] = 1
        assert.equals(13444, advice(key))
        bags[250937] = 1
        assert.equals(250937, advice(key))
        S.SetGoal(profile.supplies, key, S.plans[key][1], 0)
        assert.equals(13444, advice(key))
        bags[13444], bags[20520], bags[8008] = 0, 1, 1
        assert.is_nil(advice(key))
        F.C_Item.IsUsableItem = function(id)
            return id ~= 8008
        end
        assert.equals(20520, advice(key))
    end)

    it("saves only on confirmed short bosses, never on a friendly target or a dying add", function()
        local key = "PRIEST:holy"
        F.UnitPowerType = returns(0)
        F.ObservedMana = function()
            return 3000, 8000
        end
        bags[13444] = 1
        H.Rekili.Engine.Registry.TargetTimeLeft = returns(8)
        assert.is_nil(advice(key))
        F.UnitClassification, F.UnitExists = returns("normal"), returns(false)
        assert.equals(13444, advice(key))
        F.UnitCanAttack = returns(false)
        assert.equals(13444, advice(key))
    end)

    it("takes the warlock opener only when the second potion still fits", function()
        local key = "WARLOCK:demonology"
        status.packName = "Demonology (wowsims.com)"
        local registry = H.Rekili.Engine.Registry
        F.UnitPowerType = returns(0)
        local mana = 8000
        F.ObservedMana = function()
            return mana, 8000
        end
        bags[250937], bags[13444] = 2, 1
        registry.TargetTimeLeft = returns(148)
        assert.equals(250937, advice(key))
        now = status.combatStart + 30
        registry.TargetTimeLeft = returns(120)
        assert.is_nil(advice(key))
        now = status.combatStart + 123
        registry.TargetTimeLeft = returns(27)
        mana = 5750
        assert.equals(13444, advice(key))
        registry.TargetTimeLeft = returns(117)
        assert.equals(13444, advice(key))
    end)

    it("delays dynamite only in the Survival weave and allows the close-range sapper", function()
        local key = "HUNTER:survival"
        status.packName, status.numTargets = "Survival (wowsims.com)", 3
        F.LibRangeCheck = {
            GetRange = function()
                return 0, 8
            end,
        }
        bags[260814] = 2
        assert.is_nil(advice(key))
        bags[10646] = 1
        assert.equals(10646, advice(key))
        bags[10646] = 0
        status.packName = "Survival Melee (wowsims.com)"
        assert.equals(260814, advice(key))
        status.packName = "Survival (wowsims.com)"
        now = status.combatStart + 61
        assert.equals(260814, advice(key))
    end)
end)
