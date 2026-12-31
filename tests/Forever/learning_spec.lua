local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
describe("training transfer", function()
    local h, L, A, pull
    local function add(event, cast, key, remains)
        local n = #pull.rows + 1
        local p = {
            event = event,
            index = n,
            seq = n,
            ms = n * 100,
            cast = cast,
            castAction = key,
            action = "pyroblast",
            gcd = 0,
            mana = 820,
            cost = 100,
            auras = {},
        }
        if remains then
            p.auras[400625] = { count = 3, remainsMS = remains }
        end
        pull.rows[n] = p
        return p
    end
    local function cast(key, remains)
        local id = #pull.rows + 1
        local p = add("SENT", id, key, remains)
        add("SUCCESS", id, key, key ~= "pyroblast" and remains or nil)
        return p
    end
    local function sample()
        for i = 1, 10 do
            local show = add("SHOW", nil, nil, 2400)
            if i == 1 or i == 2 then
                show.gcd = 1900
                add("AURA", nil, nil, 800)
            elseif i == 3 then
                add("UNKNOWN")
                cast("fireball", 1900)
            elseif i <= 6 then
                cast("pyroblast", 2200)
            else
                cast("fireball", 2100)
                cast("fireball", 1600)
            end
            add("AURA")
        end
    end
    setup(function()
        h = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, h.loadErrors)
        assert(headless.cycle(h, h.ctl.now + 0.2))
        L, A = h.ns.Learning, h.ns.RaidArchive
        A.Events = function(p)
            local i = 0
            return function()
                i = i + 1
                return p.rows[i]
            end
        end
    end)
    before_each(function()
        L.Clear()
        pull = {
            class = "MAGE",
            specKey = "fire",
            pack = "Jasnah Frontier",
            packVersion = 2,
            id = 10,
            difficulty = 3,
            boss = 55,
            rows = {},
        }
    end)
    it("counts ten procs as seven opportunities and handles consumption on SUCCESS", function()
        sample()
        local r = L.Record(pull)
        assert.same({ 3, 7 }, { r.good, r.total })
        assert.is_truthy(r.miss)
        assert.equals(3, r.matched)
        assert.is_true(r.compared > r.total)
        pull.rows[r.decision].intentional = true
        assert.equals(6, L.Record(pull).total)
    end)
    it("excludes unknown, held, out of range, unusable and voluntary deviations", function()
        add("SHOW", nil, nil, 800)
        cast("fireball", 800)
        add("AURA")
        add("SHOW", nil, nil, 2200).gray = true
        cast("fireball", 800)
        add("AURA")
        add("SHOW", nil, nil, 2400)
        cast("fireball", 1800).credit = "range"
        add("AURA")
        add("SHOW", nil, nil, 2400).auras[400625].unknown = true
        cast("fireball", 1800)
        add("AURA")
        add("SHOW", nil, nil, 2400).raw = "fire_blast"
        add("AURA")
        assert.equals(0, L.Analyze(pull).total)
    end)
    it("rechecks the same boss and rules after independent practice only", function()
        sample()
        L.Record(pull)
        local report = L.Report("MAGE:fire")
        local s = { spec = "MAGE:fire", lesson = 1, status = "won", mode = "replay" }
        L.Completed(s)
        assert.is_nil(report.before)
        s.mode = "practice"
        L.Completed(s)
        assert.equals(7, report.before.total)
        pull.id, pull.boss = 11, 56
        L.Record(pull)
        assert.is_nil(report.after)
        pull.id, pull.boss, pull.rows = 12, 55, {}
        L.Record(pull)
        assert.is_nil(report.after)
        pull.id = 13
        cast("pyroblast", 2200)
        L.Record(pull)
        assert.same({ 1, 1 }, { report.after.good, report.after.total })
        assert.equals(7, report.before.total)
    end)
    it("defers long scans, pauses during combat and drops pending work on clear", function()
        for _ = 1, 5 do
            sample()
        end
        assert.is_nil(L.Record(pull))
        assert.is_nil(L.Report("MAGE:fire").latest)
        h.ctl.combat = true
        for _ = 1, 10 do
            assert.is_true(L.Step())
        end
        h.ctl.combat = false
        while L.Step() do
        end
        assert.equals(35, L.Report("MAGE:fire").last.total)
        L.Record(pull)
        L.Clear()
        assert.is_false(L.Step())
        assert.is_nil(L.Report("MAGE:fire").latest)
    end)
end)
