-- Feed the same RK1 pulls to both versions. Set CLASS_REVIEW_BASELINE to
-- the old tree's root to print a coverage comparison on these fixtures.
local fixtures = {
    { "DRUID", "starfire", "wrath", "408255=2", 1, 0 },
    { "MAGE", "pyroblast", "pyroblast", "400625=3", 2, 1 },
    { "HUNTER", "auto_shot", "auto_shot", "", 1, 2100 },
    { "PALADIN", "seal_of_command", "seal_of_command", "1311703=0,1311704=1,1311701=0", 1, 1 },
    { "PRIEST", "mind_flay", "mind_flay", "", 1, 0 },
    { "ROGUE", "slice_and_dice", "slice_and_dice", "5171=+", 1, 1 },
    { "SHAMAN", "lightning_bolt", "lightning_bolt", "408505=5", 1, 1 },
    { "WARLOCK", "soul_fire", "soul_fire", "440873=1", 3, 1 },
    { "WARRIOR", "bloodthirst", "bloodthirst", "", 1, 1 },
}

local function world(root, old)
    local store = { rows = {}, seq = 0, details = {} }
    local abilities, class = {}
    local registry = {
        ClassFile = function()
            return class
        end,
        Abilities = function()
            return abilities
        end,
    }
    local env = setmetatable({
        Rekili = { Engine = { Registry = registry } },
        wipe = function(t)
            for k in pairs(t) do
                t[k] = nil
            end
        end,
    }, { __index = _G })
    local ns = {
        RotationLog = {
            Journal = function()
                return store, 24000, false
            end,
        },
        CoachText = function(en)
            return en
        end,
        Facade = {
            InCombatLockdown = function()
                return false
            end,
        },
    }
    local function loadModule(name)
        local file = root .. "/src/Rekili/Integrations/" .. name .. ".lua"
        setfenv(assert(loadfile(file)), env)("Rekili", ns)
    end
    if not old then
        loadModule("ClassReview")
    end
    loadModule("FightHistory")
    local function add(ms, event, display, cast, spell, action, due, effects)
        local seq = store.seq + 1
        store.rows[seq] = table.concat({
            "RK1",
            seq,
            ms,
            "20261229090000",
            event,
            display or "",
            cast or "",
            spell or "",
            action or "",
            "",
            due or "",
            "",
            "",
            "",
            "",
            effects or "",
        }, "|")
        store.seq = seq
    end
    return function(f, outcome, late)
        class = f[1]
        local id = f[2] == f[3] and 101 or 102
        abilities[101], abilities[id] = { key = f[2] }, { key = f[3] }
        store.seq = 0
        add(0, "BEGIN", nil, nil, 1, 30)
        add(100, "SHOW", "Primary", nil, 101, f[2], 110)
        add(120, "SENT", nil, 3, id, nil, nil, f[4])
        add(200, outcome or "SUCCESS", nil, 3, id, nil, nil, late)
        if class == "HUNTER" then
            add(2300, "SUCCESS", nil, 5, id)
        elseif class == "PRIEST" then
            add(210, "CHANNEL_START", nil, 3, id, nil, 3210)
            add(1250, "CHANNEL_STOP", nil, 3, id)
        end
        add(3500, "END")
        return assert(ns.FightHistory.Latest())
    end,
        ns.ClassReview,
        store
end

describe("class evidence in completed RK1 fights", function()
    local current = world(".")
    for _, fixture in ipairs(fixtures) do
        it("links an observed " .. fixture[1] .. " decision", function()
            local report = current(fixture).classReport
            local row = report[fixture[5]]
            assert.equals(fixture[1] == "HUNTER" and 2 or 1, row.index)
            assert.equals(fixture[6], row.ms or row.count)
            assert.equals(3, #report)
        end)
    end

    it("does not turn hidden stacks, failures or procs gained during the cast into evidence", function()
        local function total(aura, outcome)
            local f = { "MAGE", "pyroblast", "fireball", aura }
            return current(f, outcome, "400625=3").classReport[2].total
        end
        for _, aura in ipairs({ "", "400625=?", "400625=+", "400625=2", "1400625=3" }) do
            assert.equals(0, total(aura))
        end
        assert.equals(0, total("400625=3", "FAILED"))
        assert.equals(1, total("400625=3@1000"))
    end)

    it("covers both feral bleeds without guessing their uptime", function()
        for i, key in ipairs({ "rip", "rake" }) do
            local row = current({ "DRUID", key, "ferocious_bite", "1079=0,1822=0" }).classReport[i + 1]
            local hidden = current({ "DRUID", key, "ferocious_bite", "1079=?,1822=?" }).classReport[i + 1]
            assert.equals(0, hidden.total)
            assert.same({ 0, 1, 1 }, { row.count, row.total, row.index })
        end
    end)

    it("requires a stable majority in separate fights and ignores unrelated packs", function()
        local _, review, store = world(".")
        local option = { count = 20, pulls = 1, last = 100 }
        local rule = { total = 25, choices = { a = option } }
        store.preferences = { main = { rules = { first = rule } } }
        local function ready()
            local _, _, qualifies = review.Suggestion("main")
            return qualifies
        end
        assert.is_nil(review.Suggestion("other"))
        assert.is_false(ready())
        option.pulls = 2
        assert.is_true(ready())
        rule.total = 26
        assert.is_false(ready())
        local stable = { count = 20, pulls = 3, last = 2 }
        store.preferences.main.rules.second = { total = 20, choices = { b = stable } }
        assert.equals(stable, (review.Suggestion("main")))
    end)

    local baseline = os.getenv("CLASS_REVIEW_BASELINE")
    if baseline then
        it("compares cast-linked class metrics on identical RK1 rows", function()
            local function measure(load)
                local reports, linked, casts = 0, 0, 0
                for _, fixture in ipairs(fixtures) do
                    local fight = load(fixture)
                    casts = casts + #fight.casts
                    if fight.mage or fight.classReport then
                        reports = reports + 1
                    end
                    local row = fight.classReport and fight.classReport[fixture[5]]
                    if row and row.index and fight.casts[row.index] then
                        linked = linked + 1
                    end
                end
                print(("reports=%d, linked=%d, casts=%d"):format(reports, linked, casts))
                return casts
            end
            assert.equals(measure(world(baseline, true)), measure(current))
        end)
    end
end)
