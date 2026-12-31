local headless = require("Game.harness.headless")
local warrior = require("Forever.helpers.warrior_world")
local hidden = require("Game.State.helpers.fake_api").SECRET
local roles = {
    ["WARRIOR:arms"] = "execute",
    ["WARRIOR:fury"] = "execute",
    ["WARRIOR:protection"] = "guard",
    ["DRUID:guardian"] = "guard",
    ["PALADIN:protection"] = "guard",
    ["HUNTER:marksmanship"] = "area",
    ["HUNTER:survival"] = "area",
    ["SHAMAN:elemental"] = "area",
}
local target = "Private enemy"
local function yes()
    return true
end
local function no()
    return false
end

local function fixture(spec)
    local world = { lo = 12, hi = 20, aura = false, guids = { target = "a", plate1 = "a", plate2 = "b", plate3 = "c" } }
    local core = { npUnits = { a = "plate1", b = "plate2", c = "plate3" } }
    local env = setmetatable({ Rekili = core }, { __index = _G })
    local F = {
        issecretvalue = function(x)
            return x == hidden
        end,
        UnitCanAttack = yes,
        UnitAffectingCombat = yes,
        UnitIsDead = no,
        UnitIsUnit = yes,
        UnitName = function()
            return target
        end,
        UnitGUID = function(unit)
            return world.guids[unit]
        end,
        TargetHealthBand = function()
            return world.lo, world.hi
        end,
        ObservedSpellReady = yes,
        ObservedGCD = function()
            return nil, nil, true
        end,
        ObservedAura = function(unit, id, harmful, now)
            assert.equals("player", unit)
            assert.equals(world.expectedID, id)
            assert.is_false(harmful)
            assert.equals(12, now)
            return world.aura
        end,
        C_Spell = { IsSpellUsable = yes, IsSpellInRange = yes },
    }
    local ns = {
        Facade = F,
        CoachText = function(en)
            return en
        end,
    }
    for _, file in ipairs({ "TrainingLessons", "RoleEvidence" }) do
        setfenv(assert(loadfile("src/Rekili/Integrations/" .. file .. ".lua")), env)("Rekili", ns)
    end
    local E = ns.RoleEvidence
    local lesson = ns.Training.lessons[spec][1]
    world.expectedID = ns.Training.ids[lesson.key]
    local function capture(key, name, panels)
        return E.Capture(spec, key, name or target, 12, panels)
    end
    local function decision(key)
        local id = ns.Training.ids[key]
        local sent = {
            event = "SENT",
            cast = 8,
            spell = id,
            action = lesson.key,
            castAction = key,
            gcd = 0,
            cost = 15,
            mana = 40,
            resource = { kind = 1, value = 20 },
            evidence = capture(key),
        }
        local accepted = { event = "SUCCESS", cast = 8, spell = id, castAction = key }
        return sent, accepted
    end
    local function grade(sent, accepted)
        return E.Observe(spec, sent, accepted)
    end
    return world, F, lesson, capture, decision, grade
end

describe("confirmed role opportunities", function()
    for spec, skill in pairs(roles) do
        it(
            "confirms both choices in " .. spec .. " only after a linked SUCCESS with an observable opportunity",
            function()
                local _, F, d, capture, decision, grade = fixture(spec)
                local sent, accepted = decision(d.key)
                assert.equals(skill, sent.evidence.kind)
                assert.is_true((grade(sent, accepted)))
                assert.is_false((grade(decision(d.other))))
                for _, event in ipairs({ "START", "CHANNEL_START", "FAILED", "INTERRUPTED" }) do
                    accepted.event = event
                    assert.is_nil(grade(sent, accepted))
                end
                accepted.event, accepted.cast = "SUCCESS", 7
                assert.is_nil(grade(sent, accepted))
                accepted.cast, accepted.spell = 8, 99999
                assert.is_nil(grade(sent, accepted))
                accepted.spell = sent.spell
                sent.action = d.other
                assert.is_nil(grade(sent, accepted))
                sent.action, sent.evidence = d.key, nil
                assert.is_nil(grade(sent, accepted))
                assert.is_nil(capture("other_spell"))
                F.ObservedSpellReady = no
                assert.is_nil(capture(d.key))
                F.ObservedSpellReady = yes
                F.C_Spell.IsSpellUsable = function()
                    return hidden
                end
                assert.is_nil(capture(d.other))
                F.C_Spell.IsSpellUsable = yes
                F.UnitAffectingCombat = function()
                    return hidden
                end
                assert.is_nil(capture(d.key))
            end
        )
    end

    it("does not turn a crossover band or a different requested enemy into execute range", function()
        local w, F, d, capture = fixture("WARRIOR:arms")
        assert.same({ kind = "execute", low = 12, high = 20 }, capture(d.key))
        assert.is_nil(capture(d.key, "Other"))
        assert.is_nil(capture(d.key, hidden))
        for _, band in ipairs({ { 0, 0 }, { 20, 21 }, { 21, 20 }, { -1, 12 }, { hidden, 20 }, { 1, hidden }, {} }) do
            w.lo, w.hi = unpack(band)
            assert.is_nil(capture(d.key))
        end
        w.lo, w.hi = 0, 20
        F.C_Spell.IsSpellInRange = function()
            return hidden
        end
        assert.is_nil(capture(d.other))
    end)

    it(
        "counts unique reachable engaged opponents, excluding a duplicate target, stale plates and hidden units",
        function()
            local w, F, d, capture = fixture("HUNTER:survival")
            assert.same({ kind = "area", enemies = 3 }, capture(d.key))
            for _, value in ipairs({ "b", "a", hidden, false }) do
                w.guids.plate3 = value
                assert.is_nil(capture(d.key))
            end
            w.guids.plate3 = "c"
            F.UnitIsDead = function(unit)
                return unit == "plate3"
            end
            assert.is_nil(capture(d.other))
            F.UnitIsDead = no
            F.UnitAffectingCombat = function(unit)
                return unit ~= "plate3"
            end
            assert.is_nil(capture(d.key))
            F.UnitAffectingCombat = yes
            F.C_Spell.IsSpellInRange = function(_, unit)
                return unit == "plate3" and hidden or true
            end
            assert.is_nil(capture(d.key))
            F.C_Spell.IsSpellInRange = yes
            w.guids.target = hidden
            assert.is_nil(capture(d.key))
        end
    )

    it("accepts off-GCD defenses and their reserve alternatives, never penalizing an unobserved aura", function()
        for _, spec in ipairs({ "WARRIOR:protection", "PALADIN:protection", "DRUID:guardian" }) do
            local w, F, d, capture, decision, grade = fixture(spec)
            for _, key in ipairs({ d.key, d.reserve }) do
                local sent, accepted = decision(key)
                sent.offGCD, accepted.offGCD, sent.gcd = true, true, 450
                assert.is_true((grade(sent, accepted)))
            end
            w.aura = hidden
            assert.is_nil(capture(d.other))
            local sent, accepted = decision(d.key)
            assert.is_false(sent.evidence.uncovered)
            assert.is_true((grade(sent, accepted)))
            w.aura = true
            assert.is_nil(capture(d.key))
            w.aura = false
            F.UnitIsUnit = function()
                return hidden
            end
            assert.is_nil(capture(d.other))
            F.UnitIsUnit = no
            assert.is_nil(capture(d.key))
        end
    end)

    it("keeps a visible Guardian shield independent of the primary attack and its cost", function()
        local _, F, d, capture, decision, grade = fixture("DRUID:guardian")
        local sent, accepted = decision(d.other)
        local panel = { Defensives = { key = d.key, due = 12000, cost = 0 } }
        sent.action, sent.raw, sent.cost, sent.dueMS = d.other, d.other, 80, 1100
        sent.offGCD, sent.gcd = true, 600
        sent.evidence = capture(d.other, nil, panel)
        assert.is_false((grade(sent, accepted)))
        assert.equals(d.other, sent.action)
        panel.Defensives.due = 13000
        sent.evidence = capture(d.other, nil, panel)
        assert.is_nil(grade(sent, accepted))
        panel.Defensives.due = 12000
        F.ObservedGCD = function()
            return 11.8, 1.5
        end
        sent.evidence = capture(d.other, nil, panel)
        assert.is_nil(grade(sent, accepted))
        sent.evidence, sent.action, sent.raw, sent.cost, sent.dueMS = capture(d.other), d.key, nil, 0, 0
        assert.is_nil(grade(sent, accepted))
    end)

    it("uses the applicable resource and rejects an unknown or insufficient balance", function()
        for spec, skill in pairs(roles) do
            local _, _, d, _, decision, grade = fixture(spec)
            local sent, accepted = decision(d.other)
            if skill == "execute" or spec == "WARRIOR:protection" or spec == "DRUID:guardian" then
                sent.resource.kind = 3
                assert.is_nil(grade(sent, accepted))
                sent.resource = { kind = 1, value = 14 }
                assert.is_nil(grade(sent, accepted))
                sent.resource = nil
            else
                sent.mana = 14
                assert.is_nil(grade(sent, accepted))
                sent.mana = nil
            end
            assert.is_nil(grade(sent, accepted))
            sent, accepted = decision(d.key)
            if skill ~= "guard" then
                sent.offGCD = true
                assert.is_nil(grade(sent, accepted))
                sent.offGCD = nil
            end
            for _, field in ipairs({ "gap", "gray", "credit", "intentional" }) do
                sent[field] = true
                assert.is_nil(grade(sent, accepted))
                sent[field] = nil
            end
        end
    end)
end)

local function private(value)
    if type(value) == "string" then
        assert.is_nil(value:find("Private", 1, true))
    elseif type(value) == "table" then
        for key, item in pairs(value) do
            private(key)
            private(item)
        end
    end
end

describe("a role decision in the real journal", function()
    it("keeps the SENT health band through SUCCESS and a detached favorite, without identifiers", function()
        local h = headless.new({ character = warrior.character(), pack = warrior.PACK })
        assert.same({}, h.loadErrors)
        local ctl, ns = h.ctl, h.ns
        assert(headless.cycle(h, ctl.now + 0.2))
        local F, A = ns.Facade, ns.RaidArchive
        F.GetInstanceInfo = function()
            return "Private instance", "raid", 7, nil, nil, nil, nil, 101
        end
        F.ObservedGCD = function()
            return nil, nil, true
        end
        F.UnitCanAttack, F.UnitAffectingCombat, F.UnitIsDead = yes, yes, no
        F.UnitName = function()
            return target
        end
        F.ObservedSpellReady, F.C_Spell.IsSpellUsable, F.C_Spell.IsSpellInRange = yes, yes, yes
        F.TargetHealthBand = function()
            return 11, 17
        end
        F.UnitPowerType = function()
            return 1
        end
        F.Known = function(_, kind)
            return kind == 1
        end
        F.UnitPower = function()
            return 35
        end
        F.UnitPowerMax = function()
            return 100
        end
        ctl.combat = true
        h.Fire("PLAYER_REGEN_DISABLED")
        local key = "execute"
        local id = F.KnownSpellID(5308)
        local d =
            { id = "Primary", Active = true, alpha = 1, Buttons = { { recIndex = 1, Action = key, IsShown = yes } } }
        local out = {
            version = 123,
            count = 1,
            recs = { { actionName = key, actionID = id, cost = 15, exact_time = ctl.now } },
        }
        ns.RotationLog.Display(d, out, ctl.now)
        ctl.now = ctl.now + 0.3
        h.Fire("UNIT_SPELLCAST_SENT", "player", target, "Cast-Private-guid", id)
        F.TargetHealthBand = function()
            return 50, 60
        end
        ctl.now = ctl.now + 0.25
        h.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Private-guid", id)
        ctl.combat = false
        h.Fire("PLAYER_REGEN_ENABLED")
        assert.same({}, h.errors)
        local p = assert(A.Recent())
        assert.equals("WARRIOR:arms", p.spec)
        local sent, accepted
        for point in A.Events(p) do
            if point.event == "SENT" then
                sent = point
            end
            if point.event == "SUCCESS" then
                accepted = point
            end
        end
        assert.same({ kind = "execute", low = 11, high = 17 }, sent.evidence)
        assert.is_true((ns.RoleEvidence.Observe(p.spec, sent, accepted)))
        local clip = assert(A.Favorite(p, sent.ms, sent.seq))
        private(p)
        private(clip)
        private(h.env.RekiliRotationLog.rows)
        sent.evidence.high = 99
        local copy = A.Point(clip, clip.focusIndex)
        assert.equals(17, copy.evidence.high)
        assert.is_true((ns.RoleEvidence.Observe(p.spec, copy, accepted)))
    end)
end)
