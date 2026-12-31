local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local map = require("Forever.helpers.map_world")
local addons = require("helpers.addons")

local function pull(world, pack)
    local module = {}
    local H = headless.new({
        character = mage.Frost.character(),
        pack = pack or "Jasnah Frost 18/0/33",
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            for _, path in ipairs(addons.files("Rekili_JasnahMage")) do
                setfenv(assert(loadfile(path)), env)("Rekili_JasnahMage", module)
            end
        end,
    })
    assert.are.same({}, H.loadErrors)
    assert.are.same({}, H.errors)
    -- Exercise the opt-in automatic rules, including recovery after a successful hit.
    assert(module.SetOption("manualSchools", false))
    H.world, H.ctl.combat = world, true
    H.Fire("PLAYER_REGEN_DISABLED")
    map.platesShown(H.ctl, true)
    map.target(H, 1)
    H.ctl.distance.target = 8
    for i = 1, 3 do
        local unit = "nameplate" .. i
        H.ctl.distance[unit], H.ctl.unitCombat[unit] = 8, true
        map.plate(H, i)
    end
    H.Rekili.Engine.Subscribe("Primary", function() end)
    assert(headless.cycle(H, H.ctl.now + 0.2))
    assert.are.same({}, H.errors)
    return H, module, H.Rekili.State
end

local function selectNPC(H, id, spawn)
    local guid = "Creature-0-0-0-0-" .. id .. "-0000" .. spawn
    H.ctl.guid.target, H.ctl.guid.nameplate1 = guid, guid
    H.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    H.Fire("PLAYER_TARGET_CHANGED")
    map.count(H)
end

local function cast(H, key)
    H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. key, H.Rekili.Class.abilities[key].id)
end

describe("Jasnah mage targets", function()
    it("reads only plain group threat percentages, even when the API raises", function()
        local api = require("Game.State.helpers.fake_api").new()
        local env = setmetatable({ _G = api }, { __index = _G })
        local ns = require("Game.State.helpers.load").module()
        api.UnitDetailedThreatSituation = function(player, unit)
            if player ~= "player" or unit == "nameplate3" then
                error("unavailable")
            end
            return false, 0, unit == "nameplate1" and 79 or map.SECRET
        end
        setfenv(assert(loadfile("src/Rekili/Game/API/Facade.lua")), env)("Rekili", ns)
        assert.are.equal(79, ns.Facade.ObservedThreat("nameplate1"))
        assert.is_nil(ns.Facade.ObservedThreat("nameplate2"))
        assert.is_nil(ns.Facade.ObservedThreat("nameplate3"))
    end)

    it("uses both ClassicDB flags, per-school evidence and explicit overrides independently", function()
        local H, addon, state = pull("A")
        selectNPC(H, 12457, 1)
        assert.are.equal("ClassicDB", addon.SchoolReason("fire"))
        assert.is_false(state:IsUsable("fireball"))
        assert.is_false(state:IsUsable("fireball_rank2"))
        assert.is_false(state:IsUsable("arcane_blast"))
        assert.is_true(state:IsUsable("frostbolt"))
        assert.are.equal(2, state.spell_targets.arcane_explosion)
        assert.are.equal(2, state.spell_targets.flamestrike)
        assert.are.equal(3, state.spell_targets.blizzard)
        H.Fire("UNIT_COMBAT", "target", "WOUND", "", 100, 4)
        assert.is_nil(addon.SchoolReason("fire"))
        assert.is_true(state.mage_arcane_immune)
        assert.is_true(addon.SetSchool("frost", "immune"))
        assert.is_false(state:IsUsable("frostbolt"))
        assert.is_true(addon.SetSchool(nil, "clear"))
        assert.is_true(state:IsUsable("frostbolt"))
        assert.is_true(addon.SetSchool("frost", "off"))
        assert.is_true(addon.SchoolOff("frost"))
        assert.is_false(state.mage_aoe_blizzard)
        H.Fire("ZONE_CHANGED_NEW_AREA")
        assert.is_false(addon.SchoolOff("frost"))
        assert.are.same({}, H.errors)
    end)

    it("uses only explicit school rules in manual mode, including area counts", function()
        local H, addon, state = pull("A")
        selectNPC(H, 12457, 1)
        assert.equals(2, state.spell_targets.arcane_explosion)
        H.Rekili:CmdLine("mage schools manual")
        H.ctl.resistance[2], H.ctl.resistance[6] = 100, 25
        H.ctl.now = H.ctl.now + 0.6
        map.count(H)
        assert.is_nil(addon.SchoolReason("arcane"))
        assert.is_nil(addon.ResistanceReason("fire"))
        assert.equals(3, state.spell_targets.arcane_explosion)
        cast(H, "frostbolt")
        H.Fire("UNIT_COMBAT", "target", "IMMUNE", "", 0, 16)
        assert.is_nil(addon.SchoolReason("frost"))
        assert.is_true(addon.SetSchool("arcane", "immune"))
        assert.is_true(addon.SetSchool("fire", "resist"))
        assert.is_true(addon.SetSchool("frost", "off"))
        map.count(H)
        assert.equals(2, state.spell_targets.arcane_explosion)
        assert.equals("manual resistance", addon.ResistanceReason("fire"))
        assert.is_true(state.mage_frost_immune)
        H.Rekili:CmdLine("mage schools auto")
        assert.is_false(addon.Options().manualSchools)
        assert.equals(12457, addon.TargetNPC())
        assert.is_true(addon.SetSchool(nil, "clear"))
        assert.equals("ClassicDB", addon.SchoolReason("fire"))
    end)

    it("requires matching damage, skips control and resists, and forgets a boss phase after ten seconds", function()
        local H, addon, state = pull("A")
        selectNPC(H, 99901, 1)
        H.Fire("ENCOUNTER_START", 999, "Boss", 1, 5)
        cast(H, "counterspell")
        H.Fire("UNIT_COMBAT", "target", "IMMUNE", "", 0, 64)
        assert.is_false(state.mage_arcane_immune)
        H.ctl.now = H.ctl.now + 1
        cast(H, "frostbolt")
        H.Fire("UNIT_COMBAT", "target", "RESIST", "", 0, 16)
        H.Fire("UNIT_COMBAT", "target", "IMMUNE", "", 0, 4)
        H.Fire("UNIT_COMBAT", "nameplate2", "IMMUNE", "", 0, 16)
        assert.is_false(state.mage_frost_immune)
        assert.is_false(state.mage_fire_immune)
        H.Fire("UNIT_COMBAT", "target", "IMMUNE", "", 0, 16)
        assert.is_true(state.mage_frost_immune)
        H.ctl.now = H.ctl.now + 10
        assert.is_false(state.mage_frost_immune)
        selectNPC(H, 99901, 2)
        cast(H, "frostbolt")
        H.Fire("UNIT_COMBAT", "target", "IMMUNE", "", 0, 16)
        assert.are.same({}, addon.Character().mobSchools)
        assert.are.same({}, H.errors)
    end)

    it("learns on two distinct spawns only and removes learned rules on positive damage", function()
        local H, addon = pull("A")
        for i = 1, 2 do
            selectNPC(H, 99901, i)
            cast(H, "frostbolt")
            H.Fire("UNIT_COMBAT", "target", "IMMUNE", "", 0, 16)
            H.Fire("UNIT_COMBAT", "nameplate1", "IMMUNE", "", 0, 16)
            if i == 1 then
                assert.are.same({}, addon.Character().mobSchools)
            end
        end
        selectNPC(H, 99901, 3)
        assert.are.equal("learned", addon.Character().mobSchools[99901].frost)
        H.Fire("UNIT_COMBAT", "target", "WOUND", "", map.SECRET, 16)
        assert.is_truthy(addon.SchoolReason("frost"))
        for _, flag in ipairs({ "ABSORB", "RESIST", map.SECRET }) do
            H.Fire("UNIT_COMBAT", "target", "WOUND", flag, 15, 16)
            assert.is_truthy(addon.SchoolReason("frost"), flag == map.SECRET and "hidden" or flag)
        end
        H.Fire("UNIT_COMBAT", "target", "WOUND", "CRITICAL", 15, 16)
        assert.is_nil(addon.SchoolReason("frost"))
        assert.are.same({}, addon.Character().mobSchools)
        assert.are.same({}, H.errors)
    end)

    it("keeps a secret target transient and never carries an impact to the next target", function()
        local H, addon = pull("B")
        local ok, _, temporary = addon.SetSchool("fire", "immune")
        assert.is_true(ok)
        assert.is_true(temporary)
        assert.are.equal("manual", addon.SchoolReason("fire"))
        map.target(H, 2)
        assert.is_nil(addon.SchoolReason("fire"))
        map.target(H, 1)
        map.count(H)
        cast(H, "fireball")
        H.Fire("UNIT_COMBAT", "target", "IMMUNE", "", 0, 4)
        H.ctl.now = H.ctl.now + 12
        assert.is_truthy(addon.SchoolReason("fire"))
        cast(H, "fireball")
        map.target(H, 2)
        H.Fire("UNIT_COMBAT", "target", "IMMUNE", "", 0, 4)
        assert.is_nil(addon.SchoolReason("fire"))
        map.target(H, 1)
        map.count(H)
        assert.is_truthy(addon.SchoolReason("fire"))
        map.unplate(H, 1)
        map.plate(H, 1)
        map.count(H)
        assert.is_nil(addon.SchoolReason("fire"))
        assert.are.same({}, addon.Character().mobSchools)
        assert.are.same({}, H.errors)
    end)

    it("matches a plain NPC name only on its map and allows an explicit normal rule", function()
        local H, addon = pull("B")
        local zone = 1
        H.Rekili.Client.GetInstanceInfo = function()
            return "Raid", "raid", 0, nil, nil, nil, nil, zone
        end
        H.ctl.names.target = "Ebonroc"
        assert.is_nil(addon.TargetNPC())
        zone = 469
        H.Fire("PLAYER_TARGET_CHANGED")
        assert.are.equal(14601, addon.TargetNPC())
        assert.are.equal("ClassicDB", addon.SchoolReason("fire"))
        local ok, _, temporary = addon.SetSchool("fire", "normal")
        assert.is_true(ok)
        assert.is_false(temporary)
        assert.is_nil(addon.SchoolReason("fire"))
        assert.is_true(addon.SetSchool("fire", "clear"))
        assert.are.equal("ClassicDB", addon.SchoolReason("fire"))
        selectNPC(H, 99901, 1)
        H.ctl.guid.target = map.SECRET
        assert.are.equal(99901, addon.TargetNPC())
        assert.are.same({}, H.errors)
    end)

    it("prefers another usable school only while resistance is known", function()
        local H, addon, state = pull("A")
        selectNPC(H, 99901, 1)
        H.ctl.resistance[2], H.ctl.resistance[6] = 100, 25
        H.ctl.now = H.ctl.now + 0.6
        assert.are.equal("high resistance", addon.ResistanceReason("fire"))
        assert.is_false(state.mage_fire_immune)
        assert.is_true(state.mage_fire_avoid)
        assert.is_false(state:IsUsable("fireball"))
        H.ctl.resistance[6] = map.SECRET
        H.ctl.now = H.ctl.now + 0.6
        assert.is_nil(addon.ResistanceReason("fire"))
        assert.is_false(state.mage_fire_avoid)
        assert.is_true(addon.SetSchool("fire", "resist"))
        assert.is_true(state.mage_fire_avoid)
        assert.is_true(addon.SetSchool("frost", "off"))
        assert.is_true(addon.SetSchool("arcane", "off"))
        assert.is_false(state.mage_fire_avoid)
        assert.are.same({}, H.errors)
    end)

    it("reuses protected threat bars on the current Primary button for nearby plates only", function()
        local H, addon = pull("A")
        H.env.RekiliJasnahDB = { frontier = true }
        addon.SetOption("aoeCount", 3)
        addon.SetOption("aoeDelay", 0)
        map.target(H, 0)
        H.ctl.unitCombat.target = true
        H.ctl.groupMembers = 5
        H.ctl.threatPercent.nameplate3 = 51
        map.count(H)
        local _, n = addon.TargetStatus()
        assert.are.equal(3, n)
        local client, created, values = H.Rekili.Client, 0, {}
        local function noop() end
        local function frame(_, _, parent)
            created = created + 1
            return setmetatable({
                parent = parent,
                GetFrameLevel = function()
                    return 1
                end,
                SetParent = function(self, p)
                    self.parent = p
                end,
                SetValue = function(self, v)
                    values[#values + 1] = { self, v }
                end,
                Hide = function(self)
                    self.hidden = true
                end,
                Show = function(self)
                    self.hidden = false
                end,
                SetShown = function(self, b)
                    self.hidden = not b
                end,
            }, {
                __index = function()
                    return noop
                end,
            })
        end
        local one, two = frame(), frame()
        client.CreateFrame = frame
        addon.DrawPrimaryThreat(one, 2136)
        assert.are.equal(2, created)
        H.ctl.threatPercent.nameplate1, H.ctl.threatPercent.nameplate2 = map.SECRET, map.SECRET
        map.count(H)
        assert.are.same({ 1, 2 }, { addon.ThreatCounts() })
        assert.are.equal("ready", addon.TargetStatus())
        addon.DrawPrimaryThreat(one, 2136)
        local allocated = created
        assert.are.equal(10, #values)
        assert.is_true(rawequal(map.SECRET, values[1][2]))
        local overlay = values[1][1].parent.parent
        addon.DrawPrimaryThreat(two, 2136)
        assert.are.equal(allocated, created)
        assert.is_true(overlay.parent == two)
        local extra = values[#values][1].parent
        addon.DrawPrimaryThreat(two, 2136)
        assert.are.equal(20, #values)
        H.ctl.threatPercent.nameplate2 = 43
        map.count(H)
        addon.DrawPrimaryThreat(two, 2136)
        assert.is_true(extra.hidden)
        assert.are.equal(25, #values)
        addon.DrawPrimaryThreat(nil)
        assert.is_true(overlay.hidden)
        addon.DrawPrimaryThreat(two, 2136)
        assert.is_false(overlay.hidden)
        assert.are.equal(allocated, created)
        assert.is_nil(addon.DrawThreat)
        local labels = 0
        local function paint(_, anchor)
            assert.equals(one, anchor)
            labels = labels + 1
        end
        local previous = #values
        addon.DrawAoEThreat(one, paint)
        assert.equals(1, labels)
        assert.equals(previous + 1, #values)
        assert.is_true(rawequal(map.SECRET, values[#values][2]))
        local alarm = values[#values][1]
        H.ctl.threatPercent.nameplate1 = 50
        map.count(H)
        addon.DrawAoEThreat(one, paint)
        assert.is_true(alarm.hidden)
        H.ctl.threatPercent.nameplate1 = map.SECRET
        map.count(H)
        addon.DrawAoEThreat(one, paint)
        assert.equals(1, labels)
        assert.is_false(alarm.hidden)
        assert.are.same({}, H.errors)
    end)

    it("counts nearby enemies independent of immunity but respects No Arcane and Scorch AoE", function()
        for pack, expected in pairs({
            ["Jasnah Arcane/Pyroblast 32/16/3"] = 0,
            ["Jasnah Fireball/Arcane 16/32/3"] = 0,
            ["Jasnah Frostfire"] = 3,
            ["Jasnah Frost 18/0/33"] = 3,
            ["Jasnah Scorch AoE 17/31/3"] = 0,
        }) do
            local H, addon = pull("A", pack)
            H.env.RekiliJasnahDB = { frontier = true }
            assert.is_true(addon.SetOption("aoe", true))
            assert.is_true(addon.SetOption("smartAoe", true))
            selectNPC(H, 12457, 1)
            local _, count = addon.TargetStatus()
            assert.equals(pack:find("Scorch AoE", 1, true) and 0 or 3, count, pack)
            assert(addon.SetSchool("arcane", "off"))
            map.count(H)
            assert.equals(expected, select(2, addon.TargetStatus()), pack)
            assert.are.same({}, H.errors)
        end
    end)

    it("keeps the Frontier cue for one second through a transient loss of all plates", function()
        local H, addon = pull("B")
        H.env.RekiliJasnahDB = { frontier = true }
        addon.SetOption("aoeCount", 3)
        addon.SetOption("aoeDelay", 0)
        map.count(H)
        assert.equals("ready", addon.TargetStatus())
        for i = 1, 3 do
            map.unplate(H, i)
        end
        H.ctl.now = H.ctl.now + 0.9
        map.count(H)
        assert.equals("ready", addon.TargetStatus())
        H.ctl.now = H.ctl.now + 0.2
        map.count(H)
        assert.equals("single", addon.TargetStatus())
    end)

    it("protects the lead, stops at the group threat limit, holds a brief dip and resets after four seconds", function()
        local H, addon, state = pull("A")
        H.env.RekiliJasnahDB = { frontier = false }
        addon.SetOption("smartAoe", true)
        addon.SetOption("aoeDelay", 2)
        H.ctl.groupMembers = 5
        local threat
        H.Rekili.Client.ObservedThreat = function(unit)
            if unit == "nameplate2" then
                return threat
            end
        end
        map.count(H)
        local phase, count, value, unknown = addon.TargetStatus()
        assert.are.equal("lead", phase)
        assert.are.equal(3, count)
        assert.is_nil(value)
        assert.is_true(unknown)
        assert.is_false(state.mage_aoe_blizzard)
        H.ctl.now = H.ctl.now + 2
        map.count(H)
        assert.is_true(state.mage_aoe_blizzard)
        threat = 80
        map.count(H)
        assert.are.equal("threat", addon.TargetStatus())
        assert.is_false(state.mage_aoe_blizzard)
        threat = 79
        H.ctl.distance.nameplate3 = 20
        H.ctl.now = H.ctl.now + 0.3
        map.count(H)
        assert.is_true(state.mage_aoe_blizzard)
        H.ctl.now = H.ctl.now + 1
        map.count(H)
        assert.are.equal("single", addon.TargetStatus())
        H.ctl.now = H.ctl.now + 3
        H.ctl.distance.nameplate3 = 8
        map.count(H)
        assert.are.equal("lead", addon.TargetStatus())
        assert.are.same({}, H.errors)
    end)

    it("refreshes Flamestrike only after most of its pack changed", function()
        local H, _, state = pull("B")
        cast(H, "flamestrike")
        for k = 2, 3 do
            map.unplate(H, k)
            map.plate(H, k)
            map.count(H)
            assert.are.equal(k == 3, state.mage_fresh_pack)
        end
        cast(H, "flamestrike")
        assert.is_false(state.mage_fresh_pack)
        assert.are.same({}, H.errors)
    end)
end)
