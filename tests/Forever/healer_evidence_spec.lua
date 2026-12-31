-- Load ClassRanks too: healers have no damage ability registered for these
-- spells and a replay must work without any Primary frame or current unit.
local hidden = {}
local trees = {
    ["PRIEST:discipline"] = { 2061, 9472 },
    ["PRIEST:holy"] = { 2054, 2055 },
    ["SHAMAN:restoration"] = { 331, 332 },
    ["DRUID:restoration"] = { 5185, 5186 },
    ["PALADIN:holy"] = { 635, 639 },
}
local function fixture(spec)
    spec = spec or "PRIEST:holy"
    local low, high = unpack(trees[spec])
    local h = {
        spec = spec,
        now = 10,
        mana = 100,
        costs = { [low] = 20, [high] = 40 },
        events = {},
        reads = 0,
        bookReads = 0,
        group = true,
        members = {
            { name = "Self", hp = 100 },
            { name = "Ana", hp = 65, role = "TANK" },
            { name = "Bo", hp = 35 },
        },
    }
    local function member(unit)
        local id = tonumber(unit:match("%d+"))
        return h.members[id and (h.raid and id or id + 1) or 1]
    end
    local function combat()
        return h.combat or false
    end
    local F = {
        issecretvalue = function(x)
            return x == hidden
        end,
        GetTime = function()
            return h.now
        end,
        InCombatLockdown = combat,
        UnitAffectingCombat = combat,
        UnitPowerMax = function()
            return 100
        end,
        UnitOnTaxi = function()
            return false
        end,
        UnitIsConnected = function(unit)
            return not member(unit).offline
        end,
        UnitIsDeadOrGhost = function(unit)
            return member(unit).dead or false
        end,
        UnitCanAssist = function(_, unit)
            return not member(unit).hostile
        end,
        IsInGroup = function()
            return h.group
        end,
        IsInRaid = function()
            return h.raid or false
        end,
        GetNumGroupMembers = function()
            return #h.members
        end,
        UnitInRaid = function()
            return 1
        end,
        RaidSubgroup = function(index)
            return index == 3 and 2 or 1
        end,
        UnitGroupRolesAssigned = function(unit)
            return member(unit).role or "DAMAGER"
        end,
        UnitName = function(unit)
            h.reads = h.reads + 1
            local r = member(unit)
            return r.name, r.realm or "Realm"
        end,
        ObservedAlly = function(unit)
            local r = member(unit)
            if r.hp == hidden then
                return
            end
            if r.incoming == hidden then
                return r.hp, 100
            end
            return r.hp, 100, r.incoming or 0
        end,
        ObservedMana = function()
            if h.mana ~= hidden then
                return h.mana, 100
            end
        end,
        ObservedSpellReady = function(id)
            return id ~= h.blocked
        end,
        C_SpellBook = {
            IsSpellKnown = function(id)
                assert.is_falsy(h.combat)
                h.bookReads = h.bookReads + 1
                return id == low or id == high
            end,
        },
        C_Spell = {
            IsSpellUsable = function(id)
                return id ~= h.unusable
            end,
            IsSpellInRange = function(_, unit)
                local r = member(unit)
                if r.rangeHidden then
                    return hidden
                end
                return not r.far
            end,
            GetSpellInfo = function()
                return { name = "Heal", castTime = 1500 }
            end,
            GetSpellDescription = function(id)
                return id == low and "Heals for 40 to 50" or "Heals for 75 to 85"
            end,
            GetSpellPowerCost = function(id)
                return { { type = 0, cost = h.costs[id] } }
            end,
        },
    }
    local env = {
        Rekili = {
            DB = { profile = { enabled = true } },
            Engine = {
                Registry = {
                    ClassFile = function()
                        return h.spec:match("^[^:]+")
                    end,
                },
            },
        },
    }
    env._G = env
    setmetatable(env, { __index = _G })
    local ns = {
        Facade = F,
        Trackers = {
            Current = function()
                return { key = h.spec }
            end,
        },
        RegisterEvent = function(k, f)
            h.events[k] = f
        end,
    }
    for _, file in ipairs({ "ClassCoach", "ClassRanks", "HealerAdvice" }) do
        setfenv(assert(loadfile("src/Rekili/Integrations/" .. file .. ".lua")), env)("Rekili", ns)
    end
    local H = ns.HealerAdvice
    H.Current()
    h.combat = true
    h.reads = 0
    return h, H, low, high
end

local function grade(H, evidence)
    return H.Observe(evidence.spec, { event = "SENT", cast = 71, healer = evidence }, { event = "SUCCESS", cast = 71 })
end

describe("confirmed healing decisions", function()
    for spec in pairs(trees) do
        it("grades " .. spec .. " independently of Primary or spell labels, after successful completion", function()
            local h, H, low, high = fixture(spec)
            local e = H.Capture(low, "Bo")
            assert.equals("party2", e.recipient)
            assert.equals(65, e.needPct)
            assert.equals(65, e.maxNeedPct)
            assert.equals(high, e.spellID)
            assert.same({ true, "triage", false }, { grade(H, e) })
            assert.same({ true, "triage", true }, { grade(H, H.Capture(high, "Bo")) })
            assert.same({ false, "triage", false }, { grade(H, H.Capture(high, "Ana")) })
            -- Health changed between the visible recommendation and SENT.
            h.members[3].incoming = 60
            local fresh = H.Capture(high, "Bo")
            assert.equals(5, fresh.needPct)
            assert.equals(35, fresh.maxNeedPct)
            assert.same({ false, "triage", true }, { grade(H, fresh) })
            h.group = false
            H.SetAssignment("off")
            assert.same({ false, "triage", true }, { grade(H, fresh) })
        end)
    end
    it("only grades explicit assignments with hidden health; a whole roster has no contrast", function()
        local h, H, id = fixture()
        for _, r in ipairs(h.members) do
            r.hp = hidden
        end
        assert.is_nil(grade(H, H.Capture(id, "Ana")))
        H.SetAssignment("tank")
        assert.same({ true, "assignment" }, { grade(H, H.Capture(id, "Ana")) })
        assert.same({ false, "assignment" }, { grade(H, H.Capture(id, "Bo")) })
        H.SetAssignment("players", "Bo-Realm")
        local e = H.Capture(id, "Bo-Realm")
        assert.same({ true, "assignment" }, { grade(H, e) })
        assert.is_nil(e.priority)
        for _, value in pairs(e) do
            assert.is_not.table(value)
            if type(value) == "string" then
                assert.is_nil(value:find("Bo"))
                assert.is_nil(value:find("Realm"))
                assert.is_nil(value:find("Ana"))
            end
        end
        h.raid = true
        H.SetAssignment("group")
        assert.same({ false, "assignment" }, { grade(H, H.Capture(id, "Bo")) })
        assert.same({ true, "assignment" }, { grade(H, H.Capture(id, "Ana")) })
        h.members[3].far = true
        assert.is_nil(grade(H, H.Capture(id, "Ana")))
    end)
    it("does not convert a hidden, unknown or ambiguous name into a patient", function()
        local h, H, id = fixture()
        h.members[3].name, h.members[3].realm = "Ana", "Elsewhere"
        for _, value in ipairs({ "Ana", "", hidden, "Another" }) do
            local e = H.Capture(id, value)
            assert.is_nil(e.recipient)
            assert.is_nil(grade(H, e))
        end
        assert.same({ true, "triage", false }, { grade(H, H.Capture(id, "Ana-Elsewhere")) })
        h.members[2].name = hidden
        assert.is_nil(H.Capture(id, "Ana-Elsewhere").recipient)
    end)
    it("leaves uncertain range, incoming heals, ties, dead and disconnected recipients ungraded", function()
        local h, H, id = fixture()
        local r = h.members[2]
        r.rangeHidden = true
        assert.is_nil(grade(H, H.Capture(id, "Bo")))
        r.rangeHidden, r.incoming = false, hidden
        assert.is_nil(grade(H, H.Capture(id, "Bo")))
        r.incoming, r.hp = 0, 36
        assert.is_nil(grade(H, H.Capture(id, "Bo")))
        for _, field in ipairs({ "dead", "offline", "hostile", "far" }) do
            r[field] = true
            assert.is_nil(H.Capture(id, "Ana").recipient)
            r[field] = false
        end
    end)
    it("measures a mana reserve only with a real choice, even without a visible patient", function()
        local h, H, low, high = fixture()
        h.mana = 50
        local evidence = H.Capture(high, hidden)
        assert.equals(50, evidence.manaBefore)
        assert.equals(40, evidence.cost)
        assert.equals(20, evidence.reserve)
        assert.is_nil(evidence.needPct)
        assert.same({ true, "mana" }, { grade(H, H.Capture(low, hidden)) })
        assert.same({ false, "mana" }, { grade(H, H.Capture(high, hidden)) })
        h.blocked = low
        assert.is_nil(grade(H, H.Capture(high, hidden)))
        h.blocked, h.unusable = nil, high
        assert.is_nil(grade(H, H.Capture(low, hidden)))
        h.unusable = nil
        for _, mana in ipairs({ hidden, 30, 60 }) do
            h.mana = mana
            assert.is_nil(grade(H, H.Capture(low, hidden)))
        end
        h.mana, h.costs[low] = 50, hidden
        assert.is_nil(grade(H, H.Capture(high, hidden)))
    end)
    it("requires a matching success and excludes intentional, failed or mismatched attempts", function()
        local h, H, id = fixture()
        local sent = { event = "SENT", cast = 3, healer = H.Capture(id, "Bo") }
        for _, bad in ipairs({ "START", "CHANNEL_START", "FAILED", "INTERRUPTED" }) do
            assert.is_nil(H.Observe(h.spec, sent, { event = bad, cast = 3 }))
        end
        assert.is_nil(H.Observe(h.spec, sent, { event = "SUCCESS", cast = 4 }))
        assert.is_nil(H.Observe(h.spec, sent, { event = "SUCCESS", cast = 3, spell = 123 }))
        assert.is_nil(H.Observe("PRIEST:discipline", sent, { event = "SUCCESS", cast = 3 }))
        for _, bad in ipairs({ "intentional", "gap", "credit" }) do
            sent[bad] = true
            assert.is_nil(H.Observe(h.spec, sent, { event = "SUCCESS", cast = 3 }))
            sent[bad] = nil
        end
        assert.is_true((H.Observe(h.spec, sent, { event = "SUCCESS", cast = 3 })))
    end)
    it("does no roster scans on unrelated spells, unsupported trees or disabled advice", function()
        local h, H, id = fixture()
        assert.is_nil(H.Capture(hidden, "Bo"))
        assert.is_nil(H.Capture(123, "Bo"))
        h.spec = "PRIEST:shadow"
        assert.is_nil(H.Capture(id, "Bo"))
        h.spec = "PRIEST:holy"
        H.SetAssignment("off")
        assert.is_nil(H.Capture(id, "Bo"))
        H.SetAssignment("raid")
        h.events.SPELLS_CHANGED()
        assert.is_nil(H.Capture(id, "Bo"))
        assert.equals(0, h.reads)
    end)
end)
