local headless = require("Game.harness.headless")
local warlock = require("Forever.helpers.warlock_world")
local secret = require("Game.State.helpers.fake_api").SECRET
local ns = {
    CoachText = function(en)
        return en
    end,
}
local env = { Rekili = { Engine = { Registry = {} } } }
env._G = env
setmetatable(env, { __index = _G })
for _, module in ipairs({ "ClassReview", "TrainingLessons", "RoleEvidence" }) do
    setfenv(assert(loadfile("src/Rekili/Integrations/" .. module .. ".lua")), env)("Rekili", ns)
end
local E, T = ns.RoleEvidence, ns.Training
local function choice(spec)
    local lesson = T.lessons[spec][1]
    local first = lesson.key
    local id = spec == "SHAMAN:enhancement" and 408505 or T.ids[first]
    local aura = { count = id == 408505 and 5 or 0 }
    local p = {
        event = "SENT",
        cast = 5,
        action = first,
        castAction = first,
        gcd = 0,
        auras = { [id] = aura },
        resource = { kind = 3, combo = 5, value = 50 },
        mana = 300,
        cost = 20,
    }
    return p, { event = "START", cast = 5 }, aura, lesson
end
describe("role skill evidence", function()
    it("grades only an independently observed choice between the two actions in the lesson", function()
        local count = 0
        for _, spec in ipairs(T.Specs()) do
            local sent, accepted, aura, d = choice(spec)
            local grade = E.Observe(spec, sent, accepted)
            if grade ~= nil then
                count = count + 1
                assert.is_true(grade, spec)
                sent.castAction = d.other
                assert.is_false(E.Observe(spec, sent, accepted), spec)
                aura.count = spec == "SHAMAN:enhancement" and 2 or 1
                aura.remainsMS = 19000
                assert.is_nil(E.Observe(spec, sent, accepted), spec)
                sent.action = d.other
                assert.is_true(E.Observe(spec, sent, accepted), spec)
                aura.unknown = true
                assert.is_nil(E.Observe(spec, sent, accepted), spec)
                sent.auras = {}
                assert.is_nil(E.Observe(spec, sent, accepted), spec)
            end
        end
        assert.equals(12, count)
    end)
    it("never grades a hidden recipient, guessed hit timing, target count or execute range", function()
        for _, spec in ipairs({ "WARRIOR:arms", "WARRIOR:protection", "HUNTER:survival", "PRIEST:holy" }) do
            local sent, accepted = choice(spec)
            sent.healer = { unit = "raid1", spellID = 2061, deficit = 800, verdict = "observed" }
            assert.is_nil(E.Observe(spec, sent, accepted))
        end
    end)
    it("requires available resources, accepted casts and exact combos; no credits or intentional exceptions", function()
        local spec = "ROGUE:combat"
        for _, field in ipairs({ "credit", "gray", "offGCD", "gap", "intentional" }) do
            local sent, accepted = choice(spec)
            sent[field] = true
            assert.is_nil(E.Observe(spec, sent, accepted))
            sent[field], accepted[field] = nil, true
            assert.is_nil(E.Observe(spec, sent, accepted))
        end
        local sent, accepted = choice(spec)
        accepted.event = "FAILED"
        assert.is_nil(E.Observe(spec, sent, accepted))
        accepted.event = "SUCCESS"
        sent.resource.combo = 4
        assert.is_nil(E.Observe(spec, sent, accepted))
        sent.resource.combo, sent.resource.value = 5, 1
        assert.is_nil(E.Observe(spec, sent, accepted))
        sent.resource = nil
        assert.is_nil(E.Observe(spec, sent, accepted))
        local s, a, e = choice("WARLOCK:affliction")
        e.count, e.remainsMS = 1, 700
        assert.is_nil(E.Observe("WARLOCK:affliction", s, a))
        e.count, s.gcd = 0, 30
        assert.is_nil(E.Observe("WARLOCK:affliction", s, a))
    end)
    it("records only our observed debuff and verified removal, resetting on target change", function()
        local build = warlock.Affliction
        local h = headless.new({ character = build.character(), pack = build.PACK })
        assert.same({}, h.loadErrors)
        local ctl, F = h.ctl, h.ns.Facade
        ctl.exists.target, ctl.inRange.target, ctl.level.target = true, true, 60
        ctl.guid.target, ctl.distance.target = "Creature-0-0-0-0-99001-0001", 8
        h.Fire("PLAYER_TARGET_CHANGED")
        assert(headless.cycle(h, ctl.now + 1))
        ctl.combat = true
        h.Fire("PLAYER_REGEN_DISABLED")
        local function walk(...)
            ctl.auras.target.HARMFUL = { ... }
            h.Fire("UNIT_AURA", "target")
            assert(headless.cycle(h, ctl.now + 0.3))
            return F.ObservedPersonalDebuff(172, ctl.now)
        end
        local function aura(source)
            return { spellId = 172, applications = 1, expirationTime = ctl.now + 14, sourceUnit = source }
        end
        assert.is_nil(walk())
        assert.is_nil(walk(aura("party2")))
        assert.is_true((walk(aura("player"), aura("party2"))))
        assert.is_nil(walk(aura(secret)))
        assert.is_false(walk(aura("party2")))
        local name = "Practice target"
        F.UnitName = function()
            return name
        end
        local function wire(target)
            h.Fire("UNIT_SPELLCAST_SENT", "player", target, "Cast-" .. h.env.RekiliRotationLog.seq, 172)
            local db = h.env.RekiliRotationLog
            local row = db.rows[db.seq]
            assert.is_nil(row:find(name, 1, true))
            return row
        end
        assert.matches("172=0", wire(name), 1, true)
        assert.matches("172=?", wire("another target"), 1, true)
        assert.matches("172=?", wire(secret), 1, true)
        ctl.auraError.target = true
        assert.is_nil(walk())
        ctl.auraError.target = false
        h.Fire("PLAYER_TARGET_CHANGED")
        assert.is_nil(walk())
        assert.same({}, h.errors)
    end)
end)
