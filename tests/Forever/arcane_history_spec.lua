local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local ab, fire, power = 400574, 133, 12042

describe("Arcane Blast runs in completed fights", function()
    local H, store, ms
    setup(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        store = H.env.RekiliRotationLog
    end)

    local function add(event, id, spell, effects, action, display)
        local seq = store.seq + 1
        store.rows[seq] = ("RK1|%d|%d|20261229090000|%s|%s|%s|%s|%s|||||||%s"):format(
            seq,
            ms,
            event,
            display or "",
            id or "",
            spell or "",
            action or "",
            effects or ""
        )
        store.seq = seq
    end

    local function cast(spell, effects, outcome, actual)
        local id = store.seq + 1
        add("SENT", id, spell, effects)
        ms = ms + 1500
        add(outcome or "SUCCESS", id, actual or spell, "400573=4")
    end

    local function run(n)
        for _ = 1, n do
            cast(ab, "400573=4")
        end
    end

    local function result()
        add("END")
        return assert(H.ns.FightHistory.Latest()).mage
    end

    before_each(function()
        store.seq, ms = 0, 100000
        add("BEGIN", nil, 1)
    end)

    it("uses the requested rank and charge evidence at SENT even without a recommendation", function()
        cast(ab)
        cast(1239700, "400573=?")
        cast(ab, "400573=+@12345")
        cast(ab, "1400573=4")
        cast(ab, "12536=1,400573=4@18000")
        cast(fire)
        cast(ab, "400573=3")
        cast(ab, "400573=4")
        local m = result()
        assert.equals(0, m.casts)
        local a = assert(m.arcane)
        assert.same({ 7, 5, 2, 1 }, { a.casts, a.known, a.full, a.tail })
        assert.same({ 5, 1, 2, 4 }, { a.longest, a.index, a.last, a.beforeTail })
    end)

    it("counts each run past six and eight once and separates the last four attacks", function()
        for _, n in ipairs({ 6, 7, 8, 9 }) do
            run(n)
            cast(fire)
        end
        run(11)
        local a = assert(result().arcane)
        assert.same({ 41, 4, 2, 11, 35 }, { a.casts, a.over6, a.over8, a.longest, a.index })
        assert.same({ 11, 9, 4 }, { a.last, a.beforeTail, a.tail })
        assert.equals(151, a.requestTime)
    end)

    it("ignores off-GCD actions and breaks on interrupts, hidden actions, death and long gaps", function()
        run(2)
        cast(ab, nil, "INTERRUPTED")
        run(2)
        add("UNKNOWN")
        run(2)
        add("DEAD")
        add("ALIVE")
        run(2)
        ms = ms + 18000
        run(2)
        cast(power)
        run(1)
        cast(fire)
        local a = assert(result().arcane)
        assert.same({ 11, 3, 10, 0, 0 }, { a.casts, a.longest, a.index, a.last, a.tail })
        assert.equals(2, a.beforeTail)
    end)

    it("requires three consecutive final full-stack requests on a win before describing a finish", function()
        run(1)
        cast(ab, nil, "INTERRUPTED")
        cast(ab, "400573=?")
        run(2)
        local a = result().arcane
        assert.equals(2, a.tail)
        assert.is_nil(select(2, H.Rekili:ArcaneBlastReview(a, true)))
        add("BEGIN", nil, 1)
        run(4)
        a = result().arcane
        assert.matches("Final 4", select(2, H.Rekili:ArcaneBlastReview(a, true)))
        assert.matches("4–6", select(2, H.Rekili:ArcaneBlastReview(a, false)))
        add("BEGIN", nil, 1)
        run(4)
        add("DEAD")
        assert.equals(0, result().arcane.tail)
    end)

    it("counts the actual spell independently of the displayed one in both report paths", function()
        add("SHOW", nil, fire, nil, "fireball", "Primary")
        run(4)
        local m = result()
        assert.equals(0, m.matches)
        assert.equals(4, m.comparable)
        assert.equals(4, m.arcane.casts)
        assert.equals(0, m.arcane.beforeTail)
        local encounter = H.Rekili:MageEncounterReview(1, store.seq, 99, ms / 1000, 100)
        assert.same(m.arcane, encounter.arcane)
    end)

    it("does not promote unrequested casts, replacements or failures into a run", function()
        add("SUCCESS", 42, ab)
        cast(fire, nil, nil, ab)
        cast(ab, nil, nil, fire)
        cast(ab, nil, "FAILED")
        assert.is_nil(result().arcane)
    end)
end)
