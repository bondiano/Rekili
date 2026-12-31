local headless = require("Game.harness.headless")

local function priest()
    local character = require("Forever.helpers.priest_world").Shadow.character()
    character.talents = { [1225132] = 5, [14523] = 3, [14521] = 3 }
    local h = headless.new({ character = character })
    assert.same({}, h.loadErrors)
    if h.Rekili.PendingSpecializationChange then
        h.Rekili:SpecializationChanged()
    end
    return h
end

describe("combat skill transfer for non-mage roles", function()
    local h, L, T, pull
    setup(function()
        h = priest()
        L, T = h.ns.Learning, h.ns.Training
        h.ns.RaidArchive.Events = function(p)
            local n = 0
            return function()
                n = n + 1
                return p.rows[n]
            end
        end
    end)
    before_each(function()
        L.Clear()
        pull = { class = "PRIEST", specKey = "holy", id = 1, rows = {} }
    end)
    local function add(event, id)
        local seq = #pull.rows + 1
        local point = { event = event, cast = id, seq = seq, ms = seq * 100, auras = {} }
        pull.rows[seq] = point
        return point
    end
    local function heal(id, kind, value, target)
        local sent = add("SENT", id)
        sent.spell = 2061
        sent.healer = {
            mode = "tank",
            spec = "PRIEST:holy",
            castID = 2061,
            recipient = "party1",
            verdict = "observed",
            spellID = 2061,
            unit = target,
            [kind] = value,
        }
        add("START", id)
        return sent
    end
    it("uses only completed heals, counts match independently and keeps distinct measures", function()
        heal(1, "priority", true, "party2")
        add("SUCCESS", 1)
        heal(2, "priority", false, "party1")
        add("SUCCESS", 2)
        heal(3, "assigned", false, "party2")
        add("SUCCESS", 3)
        heal(4, "efficient", true, "party1")
        add("SUCCESS", 4)
        heal(5, "priority", false, "party1")
        add("INTERRUPTED", 5)
        add("SUCCESS", 5)
        heal(6, "priority", false, "party1").intentional = true
        add("SUCCESS", 6)
        heal(7, "priority", true, "party1")
        add("SUCCESS", 7).spell = 9999
        heal(8, "priority", true, "party1")
        local r = L.Record(pull)
        assert.same({ "triage", 1, 2 }, { r.skill, r.good, r.total })
        assert.same({ 2, 4 }, { r.matched, r.compared })
        assert.equals(0, r.skills.assignment.good)
        assert.equals(1, r.skills.mana.good)
        assert.equals(4, r.miss)
    end)
    it("does not compare an assignment or mana result with earlier triage", function()
        heal(1, "priority", false, "party2")
        add("SUCCESS", 1)
        L.Record(pull)
        L.Completed({ mode = "practice", spec = "PRIEST:holy", lesson = 1, status = "won" })
        local report = L.Report("PRIEST:holy")
        assert.equals("triage", report.before.skill)
        for k, kind in ipairs({ "assigned", "efficient", "priority" }) do
            pull.id, pull.rows = k + 1, {}
            heal(k, kind, true, "party1")
            add("SUCCESS", k)
            L.Record(pull)
            if k < 3 then
                assert.is_nil(report.after)
            end
        end
        assert.equals(4, report.after.id)
    end)
    local function cast(key, id, off)
        local sent = add("SENT", id)
        sent.castAction, sent.offGCD, sent.gcd, sent.action = key, off, 0, "shield_block"
        sent.evidence = { kind = "guard", targeted = true, uncovered = true }
        local success = add("SUCCESS", id)
        success.castAction, success.offGCD = key, off
        return sent
    end
    it("accepts a defensive partner to an attack and ignores an unresolved last swing", function()
        pull.class, pull.specKey = "WARRIOR", "protection"
        cast("shield_slam", 1)
        cast("shield_block", 2, true)
        cast("shield_slam", 3)
        add("END").ms = 2600
        local r = L.Analyze(pull)
        assert.same({ "guard", 1, 2 }, { r.skill, r.good, r.total })
        pull.rows[7].ms = 800
        r = L.Analyze(pull)
        assert.same({ 1, 1 }, { r.good, r.total })
        pull.rows[7].event = "UNKNOWN"
        pull.rows[7].ms = 2600
        assert.equals(1, L.Analyze(pull).total)
    end)
    it("uses the time of a confirmed guard request, even with late delivery", function()
        pull.class, pull.specKey = "WARRIOR", "protection"
        cast("shield_slam", 1)
        local defense = cast("shield_block", 2, true)
        defense.ms, pull.rows[4].ms = 1600, 1900
        add("END").ms = 2600
        local r = L.Analyze(pull)
        assert.same({ 1, 1 }, { r.good, r.total })
        pull.rows[4].castAction = "shield_slam"
        r = L.Analyze(pull)
        assert.same({ 0, 1 }, { r.good, r.total })
        pull.rows[4].castAction, defense.evidence = "shield_block", nil
        r = L.Analyze(pull)
        assert.same({ 0, 1 }, { r.good, r.total })
    end)
    it("requires a confirmed cast, preserves an eligible alternative and excludes a cancelled action", function()
        for _, spec in ipairs(T.Specs()) do
            local kind = h.ns.RoleEvidence.Skill(spec)
            if kind then
                pull.class, pull.specKey = spec:match("^(%u+):(.+)$")
                pull.rows = {}
                local d = T.lessons[spec][1]
                for i = 1, 3 do
                    local s = add("SENT", i)
                    s.castAction, s.gcd, s.action = i == 1 and (d.reserve or d.key) or d.other, 0, d.key
                    s.evidence = { kind = kind, targeted = true, uncovered = true, low = 10, high = 15, enemies = 3 }
                    add("START", i)
                    add(i == 3 and "INTERRUPTED" or "SUCCESS", i)
                end
                add("END").ms = 4000
                local r = L.Analyze(pull)
                assert.same({ kind, 1, 2 }, { r.skill, r.good, r.total }, spec)
                assert.equals(d.reserve and 0 or 1, r.matched)
            end
        end
    end)
end)

describe("healer archive without a hostile queue", function()
    it("joins a learned rank to its own hidden SUCCESS, then preserves the anonymous clip on reload", function()
        local h = priest()
        local A, F, H = h.ns.RaidArchive, h.ns.Facade, h.ns.HealerAdvice
        local status = h.Rekili.Engine.Output.status
        assert.equals("PRIEST:discipline", h.Rekili.Engine.Registry.SpecShareKey(status.specID))
        assert.is_true(H.Active())
        status.packName = "Shadow (wowsims.com)"
        F.GetInstanceInfo = function()
            return "Private raid", "raid", 7
        end
        local count = 0
        H.Capture = function(spell, target)
            count = count + 1
            assert.equals("Local recipient", target)
            return { spec = "PRIEST:discipline", mode = "tank", castID = spell, assigned = true, recipient = "raid3" }
        end
        h.ctl.combat = true
        h.Fire("PLAYER_REGEN_DISABLED")
        h.ctl.now = h.ctl.now + 0.3
        h.Fire("UNIT_SPELLCAST_SENT", "player", "Local recipient", "Private-GUID", 2061)
        h.Fire("UNIT_SPELLCAST_START", "player", "Private-GUID", 2061)
        h.ctl.now = h.ctl.now + 1.5
        h.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Private-GUID", require("Game.State.helpers.fake_api").SECRET)
        h.ctl.combat = false
        h.Fire("PLAYER_REGEN_ENABLED")
        assert.same({}, h.errors)
        assert.equals(1, count)
        local p = A.Recent()
        assert.is_nil(p.pack)
        assert.is_nil(p.packVersion)
        local r = h.ns.Learning.Analyze(p)
        assert.same({ "assignment", 1, 1, 0 }, { r.skill, r.good, r.total, r.compared })
        local sent
        for point in A.Events(p) do
            if point.event == "SENT" then
                sent = point
            end
        end
        assert.is_nil(sent.action)
        assert.equals("raid3", sent.healer.recipient)
        assert.is_nil(table.concat(p.rows):find("Private%-GUID"))
        assert.is_nil(table.concat(p.rows):find("Local recipient"))
        local clip = A.Favorite(p, sent.ms, sent.seq)
        p.healer[sent.seq].assigned = false
        h.Fire("PLAYER_ENTERING_WORLD")
        assert.is_true(A.Point(clip, clip.focusIndex).healer.assigned)
        assert.equals(0, h.ns.Learning.Analyze(p).good)
    end)
end)
