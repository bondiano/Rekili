local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local hunter = require("Forever.helpers.hunter_world")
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

    local function solo()
        status.combat = false
        F.UnitCanAttack, F.IsInGroup, F.IsInInstance = returns(false), returns(false), returns(false)
        F.IsStealthed, F.IsResting, F.ObservedAura = returns(false), returns(true), returns(false)
    end

    it("shows the right leveling elixir while solo in every damage, tank and healer profile", function()
        solo()
        F.UnitLevel = returns(26)
        local expected = {
            ["DRUID:balance"] = 250342,
            ["DRUID:feral"] = 3390,
            ["DRUID:guardian"] = 3825,
            ["HUNTER:beast_mastery"] = 3390,
            ["HUNTER:survival"] = 3390,
            ["HUNTER:marksmanship"] = 3390,
            ["MAGE:arcane"] = 250342,
            ["MAGE:fire"] = 250342,
            ["MAGE:frost"] = 250342,
            ["PRIEST:shadow"] = 250342,
            ["PALADIN:protection"] = 3825,
            ["PALADIN:retribution"] = 250342,
            ["ROGUE:assassination"] = 3390,
            ["ROGUE:combat"] = 3390,
            ["ROGUE:subtlety"] = 3390,
            ["SHAMAN:elemental"] = 250342,
            ["SHAMAN:enhancement"] = 250342,
            ["WARLOCK:affliction"] = 250342,
            ["WARLOCK:demonology"] = 250342,
            ["WARLOCK:destruction"] = 250342,
            ["WARRIOR:arms"] = 3390,
            ["WARRIOR:fury"] = 3390,
            ["WARRIOR:protection"] = 3825,
        }
        local tested = 0
        for _, spec in ipairs(T.catalog) do
            local key = spec.key
            for _, pack in ipairs(S.rotations[key] or { false }) do
                status.packName = pack or nil
                if pack and pack:find("Jasnah", 1, true) then
                    profile.packs[pack] = { author = "Jasnah Mage" }
                end
                local id = spec.trackerOnly and 250331 or assert(expected[key], key)
                bags = { [id] = 7, [13452] = 1, [13454] = 2, [250333] = 1, [13512] = 1 }
                local item, _, count = S.Advice(spec, now, out)
                assert.equals(id, item and item.id, pack or key)
                assert.equals(7, count)
                F.ObservedAura = function(_, aura)
                    return aura == item.spell
                end
                assert.is_nil(advice(key), pack or key)
                F.ObservedAura = returns(false)
                tested = tested + 1
            end
        end
        assert.equals(48, tested)
    end)

    it("changes schools with the actual rotation and never spends off-role supplies", function()
        solo()
        bags[6373], bags[17708] = 3, 4
        assert.equals(6373, advice("MAGE:arcane"))
        status.packName = "Jasnah Pure Arcane 38/10/3"
        assert.equals(17708, advice("MAGE:arcane"))
        H.Rekili.JasnahFrontier = returns(true)
        assert.equals(6373, advice("MAGE:arcane"))
        H.Rekili.JasnahFrontier = returns(false)
        assert.equals(17708, advice("MAGE:arcane"))
        status.packName = "Frostfire (wowsims.com)"
        assert.equals(6373, advice("MAGE:fire"))
        bags = { [21546] = 2 }
        for _, pack in ipairs(S.rotations["PALADIN:retribution"]) do
            status.packName = pack
            assert.equals(21546, advice("PALADIN:retribution"), pack)
        end
        assert.equals(21546, advice("PALADIN:protection"))
        bags = { [6373] = 3, [13454] = 2, [250333] = 2, [250339] = 1, [3383] = 5 }
        assert.is_nil(advice("ROGUE:combat"))
        assert.is_nil(advice("WARRIOR:arms"))
        assert.equals(250333, advice("PRIEST:holy"))
        bags = { [8949] = 2, [9206] = 1, [13453] = 3, [2459] = 3, [6052] = 1 }
        assert.is_nil(advice("MAGE:fire"))
        assert.is_nil(advice("PALADIN:holy"))
    end)

    it("prefers Juju Power to strength on a melee pull and preserves either active buff", function()
        status.combat = false
        F.IsStealthed, F.IsResting = returns(false), returns(false)
        bags[12451], bags[9206] = 1, 1
        for _, key in ipairs({
            "WARRIOR:fury",
            "WARRIOR:protection",
            "PALADIN:protection",
            "DRUID:guardian",
            "HUNTER:survival",
            "ROGUE:combat",
        }) do
            F.ObservedAura = returns(false)
            assert.equals(12451, advice(key), key)
            bags[12451] = 0
            assert.equals(9206, advice(key), key)
            bags[12451] = 1
            for _, applied in ipairs({ 11405, 16323 }) do
                F.ObservedAura = function(_, id)
                    return id == applied
                end
                assert.is_nil(advice(key), key)
            end
        end
    end)

    it("respects multiple-stat buffs, rank skips, class buffs and partial crit coverage", function()
        solo()
        local key = "SHAMAN:enhancement"
        bags = { [250351] = 2, [250328] = 1, [9206] = 3, [8949] = 5, [3383] = 2 }
        local active = {}
        F.ObservedAura = function(_, id)
            return active[id] or false
        end
        assert.equals(250351, advice(key))
        active[1250986] = true
        assert.equals(250328, advice(key))
        active[1250918] = true
        assert.is_nil(advice(key))
        active = { [1459] = true }
        bags = { [3383] = 2, [250337] = 2 }
        assert.equals(250337, advice("PRIEST:holy"))
        active[17538] = true
        assert.is_nil(advice("PRIEST:holy"))
        bags = { [9155] = 2, [247754] = 1 }
        local rows = S.Raid(profile.supplies, key, now)
        for _, entry in ipairs(rows) do
            if entry.row.id == 9155 then
                S.SetGoal(profile.supplies, key, entry.row, 0)
            end
        end
        bags[13454] = 1
        assert.is_nil(advice(key))
        S.Reset(profile.supplies, key)
        assert.equals(13454, advice(key))
    end)

    it("checks the first boss window and mana cutoff for every built-in combat priority", function()
        local registry = H.Rekili.Engine.Registry
        local checked = 0
        F.UnitThreatSituation, F.ObservedAura, F.GetTalentInfoByID = returns(3), returns(false), returns(nil)
        F.C_SpellBook.IsSpellKnown = returns(false)
        F.ObservedMana = function()
            return 5000, 5000
        end
        F.UnitPower = function()
            return 20, 0, 20
        end
        for key, packs in pairs(S.rotations) do
            for _, pack in ipairs(packs) do
                status.packName = pack
                local policy = S.Timing(key, pack)
                local native = pack:find("Jasnah", 1, true) ~= nil
                if native then
                    profile.packs[pack] = { author = "Jasnah Mage" }
                end
                local spec = T.byKey[key]
                local power = spec.class == "WARRIOR" and 1 or spec.class == "ROGUE" and 3 or 0
                F.UnitPowerType = returns(power)
                local first = S.Plan(key, pack)[1].id
                local delay = policy.rage or policy.delay or (key == "DRUID:feral" and 8 or 1)
                bags = { [first] = 4 }
                registry.TargetTimeLeft = returns(30)
                if delay > 0 then
                    now = status.combatStart + delay - 0.1
                    assert.is_nil(advice(key), pack)
                end
                now = status.combatStart + delay
                if native then
                    assert.is_nil(advice(key), pack)
                else
                    assert.equals(first, advice(key), pack)
                    if policy.manaFrom then
                        bags[13444] = 1
                        registry.TargetTimeLeft = returns(policy.manaFrom - delay - 1)
                        assert.equals(first, advice(key), pack)
                        registry.TargetTimeLeft = returns(policy.manaFrom - delay)
                        assert.is_nil(advice(key), pack)
                    end
                end
                checked = checked + 1
            end
        end
        assert.equals(43, checked)
    end)

    it("respects the Jasnah prep switches for every rank and ignores bank stock while solo", function()
        solo()
        status.packName = "Jasnah Frost 9/5/37"
        profile.packs[status.packName] = { author = "Jasnah Mage" }
        local items = profile.specs[status.specID].items
        bags[250342] = 2
        assert.equals(250342, advice("MAGE:frost"))
        items.arcane_elixir = { disabled = true }
        assert.is_nil(advice("MAGE:frost"))
        items.arcane_elixir = nil
        bags[250342] = 0
        S.Stock = function(id)
            return 0, id == 250342 and 5 or 0, 0, 0
        end
        assert.is_nil(advice("MAGE:frost"))
        local found
        for _, data in ipairs(S.Shopping(profile.supplies, "MAGE:frost")) do
            if data.row.id == 250342 then
                found = data.bank
            end
        end
        assert.equals(5, found)
    end)

    it("matches the learned mage and rogue burst conditions before recommending a damage potion", function()
        local known, buffs = {}, {}
        F.GetTalentInfoByID = function(id)
            return id, "", 0, known[id] or false
        end
        F.C_SpellBook.IsSpellKnown = function(id)
            return known[id] or false
        end
        F.ObservedAura = function(unit, id, harmful)
            assert.are.equal(unit == "target", harmful)
            return buffs[id] ~= nil, buffs[id]
        end
        bags = { [250937] = 2, [250943] = 1 }
        now = status.combatStart + 7
        for _, name in ipairs({ "Fire", "Frostfire" }) do
            known, buffs = {}, {}
            status.packName = name .. " (wowsims.com)"
            assert.equals(250937, advice("MAGE:fire"))
            known[11095], buffs[22959] = true, 4
            assert.is_nil(advice("MAGE:fire"))
            buffs[22959] = 5
            assert.equals(250937, advice("MAGE:fire"))
        end
        known, buffs = { [400647] = true }, {}
        status.packName = "Frost (wowsims.com)"
        assert.is_nil(advice("MAGE:frost"))
        buffs[400669] = 1
        assert.equals(250937, advice("MAGE:frost"))
        for _, name in ipairs({ "Arcane", "Arcane Fire" }) do
            known, buffs = { [400588] = true }, {}
            status.packName = name .. " (wowsims.com)"
            assert.is_nil(advice("MAGE:arcane"))
            buffs[400589] = 1
            assert.equals(250937, advice("MAGE:arcane"))
            buffs[400589], known[1326079] = nil, true
            F.C_Spell.GetSpellCooldown = function(id)
                if id == 1326079 then
                    return { startTime = now - 1, duration = 6 }
                end
            end
            assert.is_nil(advice("MAGE:arcane"))
            F.C_Spell.GetSpellCooldown = returns({ duration = 0 })
            assert.equals(250937, advice("MAGE:arcane"))
        end
        for _, spec in ipairs({ "assassination", "combat", "subtlety" }) do
            local key = "ROGUE:" .. spec
            status.packName = S.rotations[key][1]
            known, buffs = { [5171] = true, [1316709] = true }, {}
            assert.is_nil(advice(key))
            buffs[6774] = 1
            assert.equals(250943, advice(key))
            buffs = { [1325758] = 1 }
            assert.equals(250943, advice(key))
            buffs = {}
            H.Rekili.Engine.effective.cooldowns_without_snd_or_death_mark = true
            assert.equals(250943, advice(key))
            H.Rekili.Engine.effective.cooldowns_without_snd_or_death_mark = false
        end
    end)

    it("honors the paladin's major cooldown delay and leaves Mender's to the healer", function()
        status.packName = "Retribution (wowsims.com)"
        H.Rekili.Engine.effective.delay_major_cds = 12
        bags = { [250937] = 2, [250949] = 5 }
        assert.is_nil(advice("PALADIN:retribution"))
        now = status.combatStart + 12
        assert.equals(250937, advice("PALADIN:retribution"))
        assert.is_nil(advice("PALADIN:holy"))
        solo()
        assert.is_nil(advice("PALADIN:holy"))
        local listed
        for _, data in ipairs(S.Raid(profile.supplies, "PALADIN:holy", now)) do
            if data.row.id == 250949 then
                listed = data.row.manual
            end
        end
        assert.is_true(listed)
    end)

    it("chooses enabled alternatives for both the reservation and the actual restore", function()
        local items = profile.specs[status.specID].items
        local mana = 8000
        F.ObservedMana = function()
            return mana, 8000
        end
        F.UnitPowerType, F.GetTalentInfoByID = returns(0), returns(nil)
        H.Rekili.Engine.Registry.TargetTimeLeft = returns(160)
        status.packName = "Frost (wowsims.com)"
        bags = { [13444] = 2, [13443] = 4, [250937] = 2, [20520] = 2, [12662] = 1 }
        items.major_mana_potion = { disabled = true }
        assert.is_nil(advice("MAGE:frost"))
        mana = 5700
        assert.equals(13443, advice("MAGE:frost"))
        mana = 3000
        items.mana_potion = { disabled = true }
        items.dark_rune = { disabled = true }
        assert.equals(12662, advice("MAGE:frost"))
        mana = 5700
        items.demonic_rune = { disabled = true }
        assert.equals(250937, advice("MAGE:frost"))
    end)

    it("shows a separate Frontier cue without duplicating standard Jasnah consumables", function()
        local registry = H.Rekili.Engine.Registry
        local name, key = "Jasnah Arcane/Pyroblast 32/16/3", "MAGE:arcane"
        status.packName, profile.packs[name] = name, { author = "Jasnah Mage" }
        F.UnitPowerType = returns(0)
        F.ObservedMana = function()
            return 5000, 5000
        end
        bags[250935], bags[13444] = 1, 1
        H.Rekili.JasnahFrontier = returns(true)
        registry.TargetTimeLeft = returns(50)
        F.ObservedAura = returns(false)
        assert.is_nil(advice(key))
        F.ObservedAura = function(_, id)
            return id == 12042
        end
        assert.equals(250935, advice(key))
        registry.TargetTimeLeft = returns(51)
        assert.is_nil(advice(key))
        registry.TargetTimeLeft = returns(50)
        H.Rekili.JasnahFrontier = returns(false)
        assert.is_nil(advice(key))
    end)

    it("switches between standard, Frontier and grouped Frost windows without changing the saved pack", function()
        local key, name = "MAGE:frost", "Jasnah Frost No WC"
        status.packName, profile.packs[name] = name, { author = "Jasnah Mage" }
        F.UnitPowerType, F.GetTalentInfoByID, F.ObservedAura = returns(0), returns(nil), returns(false)
        F.ObservedMana = function()
            return 5000, 5000
        end
        bags[250937], bags[13444] = 1, 1
        H.Rekili.JasnahFrontier = returns(false)
        assert.equals(195, S.Timing(key, name).manaFrom)
        H.Rekili.JasnahFrontier = returns(true)
        assert.equals(210, S.Timing(key, name).manaFrom)
        H.Rekili.JasnahArea = returns(true)
        assert.equals(65, S.Timing(key, name).manaFrom)
        for _, sec in ipairs({ 64, 65, 90, 104, 105, 150, 151, 180 }) do
            H.Rekili.Engine.Registry.TargetTimeLeft = returns(sec - 2)
            local burn = sec < 65 or sec >= 105 and sec <= 150
            assert.equals(burn and 250937 or nil, advice(key), sec)
        end
        H.Rekili.JasnahArea = returns(false)
        assert.equals(250937, advice(key))
    end)

    it("keeps the Shadow Wowhead opener, saves restores through 120s and releases them below 15%", function()
        local key, mana = "PRIEST:shadow", 5000
        status.packName = "Shadow (Wowhead)"
        local registry = H.Rekili.Engine.Registry
        F.UnitPowerType = returns(0)
        F.ObservedMana = function()
            return mana, 5000
        end
        bags[250937], bags[13444], bags[20520] = 1, 1, 1
        registry.TargetTimeLeft = returns(114)
        assert.is_nil(advice(key))
        now = status.combatStart + 6
        assert.equals(250937, advice(key))
        mana = 750
        assert.is_nil(advice(key))
        mana = 749
        assert.equals(13444, advice(key))
        bags[13444] = 0
        assert.equals(20520, advice(key))
        mana = 2000
        assert.is_nil(advice(key))
        registry.TargetTimeLeft = returns(115)
        assert.equals(20520, advice(key))
        registry.TargetTimeLeft = returns(114)
        status.packName = "Shadow (wowsims.com)"
        assert.equals(20520, advice(key))
    end)

    it("waits for class-specific resource windows even with a small mana potion", function()
        local mana = 4000
        F.ObservedMana = function()
            return mana, 5000
        end
        F.UnitPowerType = returns(0)
        H.Rekili.Engine.Registry.TargetTimeLeft = returns(200)
        bags = { [3827] = 1 }
        status.packName = "Elemental (wowsims.com)"
        assert.is_nil(advice("SHAMAN:elemental"))
        mana = 3999
        assert.equals(3827, advice("SHAMAN:elemental"))
        status.packName = "Enhancement (wowsims.com)"
        assert.is_nil(advice("SHAMAN:enhancement"))
        mana = 3749
        assert.equals(3827, advice("SHAMAN:enhancement"))
        status.packName = "Arcane Fire (wowsims.com)"
        F.GetTalentInfoByID = function(id)
            return id, "", 0, id == 400588
        end
        F.C_SpellBook.IsSpellKnown, F.ObservedAura = returns(false), returns(false)
        assert.is_nil(advice("MAGE:arcane"))
        F.ObservedAura = function(_, id)
            return id == 400589
        end
        assert.equals(3827, advice("MAGE:arcane"))
        H.Rekili.Engine.effective.delay_major_cds = 12
        status.packName = "Retribution (wowsims.com)"
        assert.is_nil(advice("PALADIN:retribution"))
        now = status.combatStart + 12
        assert.equals(3827, advice("PALADIN:retribution"))
        status.packName = "Feral (wowsims.com)"
        F.UnitPowerType = returns(3)
        assert.is_nil(advice("DRUID:feral"))
        mana = 1399
        assert.equals(3827, advice("DRUID:feral"))
        H.Rekili.Engine.Registry.TargetTimeLeft = returns(14)
        assert.is_nil(advice("DRUID:feral"))
    end)

    it("shares combat ranks without bypassing the pack opener, defensive lane or mana reserve", function()
        status.packName = "Fire (wowsims.com)"
        local key = "MAGE:fire"
        F.UnitLevel, F.UnitPowerType = returns(27), returns(0)
        F.GetTalentInfoByID = returns(nil)
        local mana = 2000
        F.ObservedMana = function()
            return mana, 2000
        end
        bags = { [250937] = 1, [250934] = 4, [3827] = 3 }
        H.Rekili.Engine.Registry.TargetTimeLeft = returns(55)
        assert.is_nil(advice(key))
        now = status.combatStart + 6
        assert.equals(250934, advice(key))
        mana = 1415
        assert.equals(250934, advice(key))
        H.Rekili.Engine.Registry.TargetTimeLeft = returns(140)
        assert.equals(3827, advice(key))
        profile.packs[status.packName] = { author = "Jasnah Mage" }
        assert.is_nil(advice(key))
        bags = { [1710] = 2, [13446] = 1 }
        F.UnitHealth = returns(1000)
        assert.equals(1710, advice("DRUID:restoration"))
        assert.is_nil(advice("ROGUE:subtlety"))
        F.UnitHealth, F.UnitPowerType = returns(5000), returns(1)
        F.UnitPower = function()
            return 20, 0, 20
        end
        bags = { [5633] = 2, [13442] = 1, [250934] = 1 }
        status.packName = "Fury (wowsims.com)"
        assert.is_nil(advice("WARRIOR:fury"))
        now = status.combatStart + 12
        assert.equals(5633, advice("WARRIOR:fury"))
        status.packName = "Guardian (wowsims.com)"
        F.UnitLevel, F.UnitThreatSituation = returns(35), returns(3)
        bags = { [4623] = 2, [13455] = 1 }
        assert.equals(4623, advice("DRUID:guardian"))
    end)

    it("shows a solo hunter's usable elixir beside Primary and observes its whole family through UNIT_AURA", function()
        H = headless.new({ character = hunter.BeastMasteryTurret.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        S, F, T = H.ns.Supplies, H.ns.Facade, H.ns.Trackers
        out = H.Rekili.Engine.Output.Primary
        assert.equals("HUNTER:beast_mastery", T.Current().key)
        profile = H.Rekili.DB.profile
        profile.toggles.potions.value = true
        local key = T.Current().key
        F.UnitLevel = returns(31)
        F.UnitCanAttack, F.IsInGroup, F.IsInInstance = returns(false), returns(false), returns(false)
        F.IsStealthed, F.IsMounted, F.IsResting = returns(false), returns(false), returns(false)
        F.GetUnitSpeed = returns(0)
        F.C_Item.GetItemCount = function(id)
            return bags[id] or 0
        end
        F.C_Item.IsUsableItem = returns(true)
        F.C_Item.GetItemCooldown = function()
            return 0, 0, 1
        end
        bags[13452], bags[8949], bags[3390], bags[250340] = 3, 7, 4, 2
        local buffs = H.ctl.auras.player.HELPFUL
        H.Fire("UNIT_AURA", "player")
        local item, _, count = S.Advice(T.Current(), now, out)
        assert.equals(8949, item and item.id)
        assert.equals(7, count)
        H.FontMetrics(6, 14)
        local d = H.ns.UI.Displays.Primary
        d.Active, d.alpha, d.supplyNext = true, 1, nil
        S.Tick(d, out, now)
        assert.equals(8949, d.supplyHint.tipItem)
        assert.equals("7", d.supplyHint.count:GetText())
        buffs[1] = { spellId = 3160, expirationTime = now + 30, applications = 0, auraInstanceID = 12 }
        H.Fire("UNIT_AURA", "player")
        assert.equals(250340, advice(key))
        bags[3390] = 0
        local rows = S.Raid(profile.supplies, key, now)
        local active
        for _, entry in ipairs(rows) do
            if entry.row.id == 3390 then
                active = entry
            end
        end
        assert.equals("active", active.status)
        assert.equals(0, active.bags)
        assert.equals(30, active.seconds)
        S.Tick(d, out, now + 0.3)
        assert.equals(250340, d.supplyHint.tipItem)
        buffs[2] = { spellId = 1250944, expirationTime = now + 3600, applications = 0, auraInstanceID = 13 }
        H.Fire("UNIT_AURA", "player")
        assert.is_nil(advice(key))
        now = now + 31
        assert.equals(8949, advice(key))
        F.GetUnitSpeed = returns(4)
        assert.is_nil(advice(key))
        F.GetUnitSpeed, F.IsStealthed = returns(0), returns(true)
        assert.is_nil(advice(key))
        F.IsStealthed, profile.toggles.potions.value = returns(false), false
        assert.is_nil(advice(key))
    end)

    it("shops for one available agility rank without billing the hunter for every alternative", function()
        local key, db = "HUNTER:marksmanship", profile.supplies
        H.Rekili.Engine.Registry.ClassFile = returns("HUNTER")
        F.UnitLevel = returns(31)
        bags[13452], bags[8949], bags[3390], bags[13454] = 4, 2, 9, 7
        local bank, mail, alts = {}, {}, {}
        S.Stock = function(id, includeAlts)
            return bags[id] or 0, bank[id] or 0, mail[id] or 0, includeAlts and alts[id] or 0
        end
        local rows = S.Shopping(db, key, false)
        local agility
        for _, entry in ipairs(rows) do
            assert.not_equals(13452, entry.row.id)
            assert.not_equals(3390, entry.row.id)
            assert.not_equals(13454, entry.row.id)
            if entry.row.id == 8949 then
                agility = entry
            end
        end
        assert.equals(2, agility.have)
        bank[13452], mail[13452], alts[13452], bags[13452] = 1, 1, 8, 0
        F.UnitLevel = returns(60)
        db.includeAlts = false
        local function mongoose()
            for _, entry in ipairs(S.Shopping(db, key, false)) do
                if entry.row.id == 13452 then
                    return entry
                end
            end
        end
        assert.equals(2, mongoose().have)
        bank[13452], mail[13452] = nil, nil
        assert.is_nil(mongoose())
        db.includeAlts = true
        assert.equals(8, mongoose().have)
        status.combat = false
        F.IsStealthed, F.IsResting, F.ObservedAura = returns(false), returns(false), returns(false)
        assert.equals(8949, advice(key))
        S.SetGoal(db, key, agility.row, 0)
        assert.equals(0, mongoose().goal)
        assert.equals(0, mongoose().need)
    end)

    it("explains level requirements and matching class buffs without telling the hunter to drink", function()
        local key = "HUNTER:beast_mastery"
        status.combat = false
        F.UnitLevel, F.IsStealthed, F.IsResting = returns(31), returns(false), returns(false)
        F.ObservedAura = function(_, id)
            return id == 1459, nil, now + 120
        end
        bags[13452], bags[13454], bags[3383] = 7, 7, 2
        assert.is_nil(advice(key))
        local states = {}
        for _, entry in ipairs(S.Raid(profile.supplies, key, now)) do
            if bags[entry.row.id] then
                states[entry.row.id] = entry.status
                assert.equals(bags[entry.row.id], entry.bags)
            end
        end
        assert.same({ [13452] = "level", [13454] = "level", [3383] = "covered" }, states)
    end)

    it("checks all five hunter openers and their mana reservation cutoffs with leveling potions", function()
        local manifest = dofile("src/Rekili_Hunter/APLs/packs.lua")
        F.UnitLevel, F.UnitPowerType = returns(31), returns(0)
        F.ObservedMana = function()
            return 2000, 2000
        end
        F.LibRangeCheck = { GetRange = returns(10) }
        bags[250943], bags[250940], bags[250939], bags[6149] = 1, 2, 1, 1
        for _, name in ipairs(manifest.packs) do
            local key = "HUNTER:" .. manifest.specs[name]
            local weave = name == "Survival (wowsims.com)"
            local delay = weave and 0 or 5
            local reserve = S.Timing(key, name).manaFrom
            status.packName, status.combatStart = name, now
            H.Rekili.Engine.Registry.TargetTimeLeft = returns(60)
            if not weave then
                now = status.combatStart + 4.99
                assert.is_nil(advice(key), name)
            else
                F.LibRangeCheck.GetRange = returns(0)
                assert.is_nil(advice(key), name)
                F.LibRangeCheck.GetRange = returns(10)
            end
            now = status.combatStart + delay
            assert.equals(250940, advice(key), name)
            H.Rekili.Engine.Registry.TargetTimeLeft = returns(reserve - delay)
            assert.is_nil(advice(key), name)
            bags[6149] = 0
            assert.equals(250940, advice(key), name)
            bags[6149] = 1
        end
    end)

    it("lists situational bottles in the raid planner without prompting the hunter to drink them", function()
        local key, db = "HUNTER:beast_mastery", profile.supplies
        status.combat, status.packName = false, "Beast Mastery Turret (wowsims.com)"
        F.IsStealthed, F.IsResting, F.ObservedAura = returns(false), returns(false), returns(false)
        local _, missing = S.Raid(db, key, now, false)
        bags[13454], bags[2459], bags[6052], bags[13446], bags[13443] = 7, 7, 2, 8, 5
        local rows, after = S.Raid(db, key, now, false)
        assert.equals(missing - 1, after) -- the mana reserve is now covered
        local listed = {}
        for _, entry in ipairs(rows) do
            if entry.row.manual then
                assert.equals("ready", entry.status)
                assert.equals(bags[entry.row.id], entry.bags)
                listed[entry.row.id] = S.Note(entry.row, entry.policy)
            end
        end
        assert.matches("Spell power", listed[13454])
        assert.matches("movement", listed[2459])
        assert.matches("Nature", listed[6052])
        assert.is_nil(advice(key))
        bags[13452], bags[3383] = 7, 5
        assert.equals(13452, advice(key))
        F.ObservedAura = function(_, id)
            return id == 17538
        end
        assert.equals(3383, advice(key))
    end)

    it("limits Natural flasks to their zones, selects by rotation and respects an existing flask", function()
        local key = "HUNTER:survival"
        status.combat, status.packName = false, "Survival Turret (wowsims.com)"
        F.IsStealthed, F.IsResting, F.ObservedAura = returns(false), returns(false), returns(false)
        H.ctl.areas = { [616] = "Хиджал" }
        bags[274274], bags[274275], bags[13511] = 1, 1, 1
        for _, zone in ipairs({ "", "Оргриммар", SECRET }) do
            H.ctl.zone = zone
            assert.equals(13511, advice(key))
        end
        H.ctl.zone = "Хиджал"
        assert.equals(274274, advice(key))
        status.packName = "Survival Melee (wowsims.com)"
        assert.equals(274275, advice(key))
        F.ObservedAura = function(_, id)
            return id == 17628
        end
        assert.is_nil(advice(key))
    end)

    it("holds the hunter's mana and rune actions until the pack's cooldown window", function()
        local key = "HUNTER:marksmanship"
        status.packName, status.combatStart = "Marksmanship Turret (wowsims.com)", now - 4
        F.UnitPowerType = returns(0)
        F.ObservedMana = function()
            return 2500, 5000
        end
        bags[12662], bags[13443] = 2, 5
        assert.is_nil(advice(key))
        now = now + 1
        assert.equals(13443, advice(key))
        bags[13443] = 0
        assert.equals(12662, advice(key))
    end)

    it("matches the hunter's bagged buffs and never replaces an existing stat or a skipped family", function()
        local key = "HUNTER:beast_mastery"
        status.combat, status.packName = false, "Beast Mastery Turret (wowsims.com)"
        F.IsInGroup, F.IsInInstance, F.UnitCanAttack = returns(false), returns(false), returns(false)
        F.IsStealthed, F.IsResting = returns(false), returns(true)
        local auras = {}
        F.ObservedAura = function(_, id)
            return auras[id] or false
        end
        bags[13452], bags[3383], bags[250337], bags[9187] = 7, 7, 2, 5
        assert.equals(13452, advice(key))
        auras[17538] = true
        assert.equals(3383, advice(key))
        auras[1459] = true
        assert.is_nil(advice(key))
        auras[1459], auras[17538], auras[1250918] = nil, nil, true
        assert.equals(250337, advice(key))
        auras[1250940] = true
        assert.is_nil(advice(key))
        auras[1250918] = nil
        bags[13452] = 0
        assert.equals(9187, advice(key))
        local rows = S.Raid(profile.supplies, key, now, false)
        local found
        for _, entry in ipairs(rows) do
            if entry.row.id == 9187 then
                found = entry
            end
        end
        assert.equals(5, found.bags)
        assert.equals("ready", found.status)
        S.SetGoal(profile.supplies, key, found.row, 0)
        bags[13452] = 3
        assert.is_nil(advice(key))
        S.Reset(profile.supplies, key)
        F.ObservedAura = returns(nil)
        assert.is_nil(advice(key))
    end)

    it("keeps melee elixirs out of turret plans and preparation out of combat", function()
        local key = "HUNTER:survival"
        F.IsStealthed, F.IsResting, F.ObservedAura = returns(false), returns(false), returns(false)
        bags[3391] = 2
        for _, pack in ipairs(S.rotations[key]) do
            status.packName, status.combat = pack, false
            if pack == "Survival Turret (wowsims.com)" then
                assert.is_nil(advice(key))
            else
                assert.equals(3391, advice(key))
            end
            status.combat = true
            assert.is_nil(advice(key))
        end
    end)

    it("uses each hunter mana rank's maximum return and keeps the best usable rank", function()
        local key = "HUNTER:beast_mastery"
        status.packName, status.combatStart = "Beast Mastery Turret (wowsims.com)", now - 8
        F.UnitClassification, F.UnitExists, F.UnitPowerType = returns("normal"), returns(false), returns(0)
        local deficit = 0
        F.ObservedMana = function()
            return 5000 - deficit, 5000
        end
        for _, rank in ipairs({
            { 2455, 180 },
            { 3385, 360 },
            { 3827, 585 },
            { 6149, 900 },
            { 282013, 1000 },
            { 18841, 1500 },
            { 13443, 1500 },
            { 13444, 2250 },
        }) do
            bags[rank[1]], deficit = 1, rank[2] - 1
            assert.is_nil(advice(key))
            deficit = deficit + 1
            assert.equals(rank[1], advice(key))
        end
        deficit = 900
        F.UnitLevel = returns(31)
        assert.equals(6149, advice(key))
        F.C_Item.IsUsableItem = function(id)
            return id ~= 6149
        end
        assert.equals(3827, advice(key))
        F.C_Item.GetItemCooldown = function()
            return now - 1, 120, 1
        end
        assert.is_nil(advice(key))
    end)

    it("changes hunter cutoffs only for a safe, usable rune and an active Wisdom flask", function()
        local key = "HUNTER:beast_mastery"
        status.packName, status.combatStart = "Beast Mastery Turret (wowsims.com)", now - 5
        F.UnitPowerType = returns(0)
        F.ObservedMana = function()
            return 5000, 5000
        end
        local flask, registry = false, H.Rekili.Engine.Registry
        F.ObservedAura = function(_, id)
            return flask and id == 17627
        end
        bags = { [13444] = 2, [250943] = 1, [13511] = 1 }
        local function boundary(seconds)
            registry.TargetTimeLeft = returns(seconds - 6)
            assert.equals(250943, advice(key))
            registry.TargetTimeLeft = returns(seconds - 5)
            assert.is_nil(advice(key))
        end
        boundary(115)
        bags[20520] = 1
        boundary(195)
        flask = true
        boundary(240)
        F.UnitHealth = returns(3499)
        boundary(210)
        F.UnitHealth = returns(5000)
        profile.specs[status.specID].items.dark_rune = { disabled = true }
        boundary(210)
        bags[12662] = 1
        boundary(240)
        F.C_Item.GetItemCooldown = function(id)
            return now - 5, id == 12662 and 120 or 0, 1
        end
        boundary(210)
    end)

    it("uses the same health gate for a hunter rune in the strategy preview as in combat", function()
        local key = "HUNTER:beast_mastery"
        T.Current = returns(T.byKey[key])
        H.FontMetrics(6, 14)
        status.combat, status.packName = false, "Beast Mastery Turret (wowsims.com)"
        F.ObservedAura, F.UnitHealth = returns(false), returns(3000)
        bags[20520] = 1
        local f = S.OpenStrategy()
        local function preview()
            f.seconds = 135
            f.more:GetScript("OnClick")(f.more)
            assert.equals(150, f.seconds)
            return f.hint:GetText()
        end
        local save = H.ns.L["Keep the shared potion cooldown for mana."]
        assert.equals(save, preview())
        F.UnitHealth = returns(3500)
        assert.is_truthy(preview():find("5", 1, true))
        F.Known = returns(false)
        assert.equals(save, preview())
    end)

    it("reserves the shared cooldown by pack, stock and total encounter length", function()
        status.combatStart = now - 5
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
        registry.TargetTimeLeft = returns(94)
        assert.equals(250943, advice(key))
        registry.TargetTimeLeft = returns(95)
        assert.is_nil(advice(key))
        registry.TargetTimeLeft = returns(108)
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

    it("starts early Restoration refills at two minutes and keeps them for longer fights", function()
        local registry, key = H.Rekili.Engine.Registry, "DRUID:restoration"
        local mana = 6250
        bags[13444], bags[20520] = 1, 1
        F.UnitPowerType, F.GetManaRegen = returns(0), returns(50)
        F.ObservedMana = function()
            return mana, 8500
        end
        now = status.combatStart + 25
        for _, length in ipairs({ 90, 91, 119, 120, 121, 269, 300, 331, 420 }) do
            registry.TargetTimeLeft = returns(length - 25)
            local early = length >= 120
            mana = 6250
            assert.equals(early and 13444 or nil, advice(key), length)
            mana = 7000
            assert.equals(early and 20520 or nil, advice(key), length)
            mana = 7001
            assert.is_nil(advice(key))
        end
        registry.TargetTimeLeft = returns(nil)
        mana = 6250
        assert.is_nil(advice(key))
        mana = 4200
        assert.equals(13444, advice(key))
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
        assert.equals(20520, advice("DRUID:restoration"))
        F.UnitHealth = returns(3499)
        assert.is_nil(advice("DRUID:restoration"))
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
        F.GetTalentInfoByID = returns(nil)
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

    it("reserves mana outside each measured two-potion window and reports the same range", function()
        local registry = H.Rekili.Engine.Registry
        F.UnitPowerType = returns(0)
        F.ObservedMana = function()
            return 7000, 7000
        end
        bags = { [250937] = 1, [13444] = 2 }
        now = status.combatStart + 6
        for _, case in ipairs({
            { "affliction", "Affliction", 155, 170 },
            { "affliction", "SM Ruin", 135, 155 },
            { "demonology", "Demonology", 135, 160 },
            { "demonology", "Shadow Brand", 140, 155 },
            { "destruction", "Destruction", 135, 155 },
        }) do
            local key, start, finish = "WARLOCK:" .. case[1], case[3], case[4]
            status.packName = case[2] .. " (wowsims.com)"
            local policy = S.Timing(key, status.packName)
            for _, item in ipairs({ 250937, 13444 }) do
                assert.matches(start .. "–" .. finish, S.Note({ id = item }, policy), 1, true)
            end
            for _, length in ipairs({ start - 1, start, finish, finish + 1 }) do
                registry.TargetTimeLeft = returns(length - 6)
                assert.equals(length >= start and length <= finish and 250937 or nil, advice(key), status.packName)
            end
        end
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
