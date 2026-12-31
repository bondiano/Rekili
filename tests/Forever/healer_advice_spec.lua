local secret = {}
local function fixture()
    local h = {
        spec = "PRIEST:discipline",
        grouped = true,
        mana = 100,
        now = 10,
        events = {},
        scans = 0,
        units = {
            player = { name = "Me", hp = 100 },
            party1 = { name = "Ann", hp = 70, role = "TANK" },
            party2 = { name = "Bob", hp = 50 },
        },
    }
    local function no()
        return false
    end
    local F = {
        issecretvalue = function(x)
            return x == secret
        end,
        GetTime = function()
            return h.now
        end,
        UnitOnTaxi = no,
        UnitCanAssist = function()
            return true
        end,
        UnitIsConnected = function(unit)
            return not h.units[unit].offline
        end,
        UnitIsDeadOrGhost = function(unit)
            return h.units[unit].dead or false
        end,
        UnitGroupRolesAssigned = function(unit)
            return h.units[unit].role or "DAMAGER"
        end,
        UnitName = function(unit)
            return h.units[unit].name, "Realm"
        end,
        UnitInRaid = function()
            return 1
        end,
        RaidSubgroup = function(index)
            return index == 3 and 2 or 1
        end,
        IsInRaid = function()
            return h.raid or false
        end,
        IsInGroup = function()
            return h.grouped
        end,
        GetNumGroupMembers = function()
            return 3
        end,
        InCombatLockdown = function()
            return h.combat
        end,
        ObservedMana = function()
            return h.mana
        end,
        ObservedSpellReady = function(id)
            return h.blocked ~= id
        end,
        C_Spell = {
            IsSpellUsable = function()
                return true
            end,
            IsSpellInRange = function(id, unit)
                if h.units[unit].hiddenRange then
                    return secret
                end
                return not h.units[unit].far
            end,
        },
    }
    local env = { Rekili = { DB = { profile = { enabled = true } }, Engine = { Registry = {} } } }
    env._G = env
    setmetatable(env, { __index = _G })
    local ns = {
        Facade = F,
        Trackers = {
            Current = function()
                return { key = h.spec }
            end,
        },
        RegisterEvent = function(key, fn)
            h.events[key] = fn
        end,
    }
    setfenv(assert(loadfile("src/Rekili/Integrations/ClassCoach.lua")), env)("Rekili", ns)
    F.ObservedAlly = function(unit)
        local u = h.units[unit]
        return ns.ClassCoach.Plain(u.hp), 100, ns.ClassCoach.Plain(u.incoming)
    end
    ns.ClassCoach.Ranks = function()
        assert.is_falsy(h.combat)
        h.scans = h.scans + 1
        return {
            { name = "Heal", id = 1, rank = 1, low = 35, hps = 20 },
            { name = "Heal", id = 2, rank = 2, low = 80, hps = 40 },
            { name = "Fast", id = 3, rank = 1, low = 50, hps = 50 },
        }
    end
    ns.ClassCoach.ManaCost = function(id)
        return ({ 10, 20, 30 })[id]
    end
    setfenv(assert(loadfile("src/Rekili/Integrations/HealerAdvice.lua")), env)("Rekili", ns)
    return h, ns.HealerAdvice, env, ns
end

local healerRoles = {
    { "PRIEST:discipline", 2060, 2061 },
    { "PRIEST:holy", 2060, 2061 },
    { "SHAMAN:restoration", 331, 8004 },
    { "DRUID:restoration", 5185, 8936 },
    { "PALADIN:holy", 635, 19750 },
}

local function directHeals(role, mode)
    local h, H, env, ns = fixture()
    h.spec = role[1]
    local slow, quick = role[2], role[3]
    local F = ns.Facade
    env.Rekili.Engine.Registry.ClassFile = function()
        return h.spec:match("^%u+")
    end
    F.UnitAffectingCombat = function()
        return false
    end
    F.UnitPowerMax = function()
        return 100
    end
    F.C_SpellBook = {
        IsSpellKnown = function(id)
            return id == slow or id == quick
        end,
    }
    F.C_Spell.GetSpellInfo = function(id)
        local ms = id == slow and 3000 or 1500
        if mode == "hidden" and id == quick then
            ms = secret
        end
        if mode == "tie" and id == quick then
            ms = 3000
        end
        return { name = tostring(id), castTime = ms }
    end
    F.C_Spell.GetSpellDescription = function(id)
        if id == slow then
            return "Heals 180 to 210"
        end
        if mode == "partial" then
            return "Heals 69 to 100 and another 300 over time"
        end
        return "Heals 70 to 80"
    end
    ns.ClassCoach.ManaCost = function(id)
        if id == slow then
            return 40
        end
        if mode == "expensive" then
            return 45
        end
        if mode == "same_price" then
            return 40
        end
        return 35
    end
    h.units.party2.hp = mode == "normal" and 40 or mode == "unknown" and 30 or 20
    h.units.party2.incoming = mode == "unknown" and secret or 10
    if mode == "blocked" then
        h.blocked = quick
    end
    setfenv(assert(loadfile("src/Rekili/Integrations/ClassRanks.lua")), env)("Rekili", ns)
    local _, _, id = H.Current()
    return id
end

describe("urgent direct casts", function()
    for _, role in ipairs(healerRoles) do
        it(role[1] .. " checks the lower bound, cast time, price and readiness", function()
            assert.equals(role[3], directHeals(role, "covered"))
            assert.equals(role[3], directHeals(role, "same_price"))
            assert.equals(role[3], directHeals(role, "normal"))
            for _, mode in ipairs({ "partial", "expensive", "blocked", "hidden", "unknown", "tie" }) do
                assert.equals(role[2], directHeals(role, mode), mode)
            end
        end)
    end
end)

describe("live healer advice", function()
    it("includes five healer trees and no damage tree", function()
        local h, H = fixture()
        for _, role in ipairs(healerRoles) do
            h.spec = role[1]
            assert.is_true(H.Active())
        end
        h.spec = "PRIEST:shadow"
        assert.is_false(H.Active())
        assert.is_nil(H.Current())
    end)

    it("uses learned ranks, incoming heals, urgency and current mana, without scanning the book in combat", function()
        local h, H = fixture()
        local title, _, id = H.Current()
        assert.matches("Bob", title)
        assert.equals(2, id)
        assert.same(
            { mode = "raid", verdict = "observed", unit = "party2", spellID = 2, rank = 2, deficit = 50 },
            H.Snapshot(10.2)
        )
        assert.is_nil(H.Snapshot(10.6))
        h.combat = true
        h.units.party2.incoming = 45
        assert.equals(1, select(3, H.Current()))
        assert.equals("party1", H.Snapshot(10).unit)
        h.units.party1.hp = 10
        assert.equals(3, select(3, H.Current()))
        h.mana = 25
        assert.equals(2, select(3, H.Current()))
        h.blocked = 2
        assert.equals(1, select(3, H.Current()))
        h.mana = nil
        H.Current()
        assert.is_nil(H.Snapshot(10).spellID)
        assert.equals(1, h.scans)
        h.events.SPELLS_CHANGED()
        assert.is_nil(H.Snapshot(10))
        assert.matches("Assignment", (H.Current()))
    end)

    it("never ranks hidden allies, reuses old advice, or records names", function()
        local h, H = fixture()
        H.Current()
        h.units.party1.hp = secret
        assert.matches("Assignment", (H.Current()))
        assert.same({ verdict = "degraded", mode = "raid" }, H.Snapshot(10))
        h.units.party1.hp = 30
        h.units.party1.hiddenRange = true
        H.Current()
        assert.is_nil(H.Snapshot(10).unit)
        h.units.party1.hiddenRange = false
        h.units.party1.far = true
        assert.matches("Bob", (H.Current()))
        h.units.party2.dead = true
        assert.matches("Out of range", select(2, H.Current()))
        h.grouped = false
        assert.is_nil(H.Current())
        assert.is_nil(H.Snapshot(10))
    end)

    it("edits assignments per character and scopes raid groups to the player's subgroup", function()
        local h, H, env = fixture()
        assert.is_true(H.SetAssignment("tank"))
        assert.matches("Ann", (H.Current()))
        assert.is_true(H.SetAssignment("players", "  Bob-Realm , Bob-Realm"))
        assert.equals("Bob-Realm", env.RekiliPreparationDB.names)
        assert.matches("Bob", (H.Current()))
        assert.is_false(H.SetAssignment("players", " |cffffff"))
        assert.is_false(H.SetAssignment("players", " , "))
        assert.equals("players", H.Assignment())
        h.raid = true
        h.units.raid1, h.units.raid2, h.units.raid3 = h.units.player, h.units.party1, h.units.party2
        assert.is_true(H.SetAssignment("group"))
        assert.matches("Ann", (H.Current()))
        h.events.GROUP_ROSTER_UPDATE()
        assert.is_nil(H.Snapshot(10))
        assert.is_true(H.SetAssignment("off"))
        assert.is_nil(H.Current())
    end)

    it("filters secrets inside the facade before any arithmetic, including nested and missing inputs", function()
        local fake = require("Game.State.helpers.fake_api")
        local loadGame = require("Game.State.helpers.load")
        local api = fake.new()
        local hp, cap, heal, group = 42, 100, 5, 3
        api.UnitHealth = function()
            return hp
        end
        api.UnitHealthMax = function()
            return cap
        end
        api.UnitGetIncomingHeals = function()
            return heal
        end
        api.GetRaidRosterInfo = function()
            return nil, nil, group
        end
        local ns = loadGame.module()
        api._G = api
        setmetatable(api, { __index = _G })
        setfenv(assert(loadfile("src/Rekili/Game/API/Facade.lua")), api)("Rekili", ns)
        local F = ns.Facade
        assert.same({ 42, 100, 5 }, { F.ObservedAlly("raid1") })
        assert.equals(3, F.RaidSubgroup(1))
        heal, group = fake.SECRET, fake.SECRET
        assert.same({ 42, 100 }, { F.ObservedAlly("raid1") })
        assert.is_nil(F.RaidSubgroup(1))
        cap = fake.SECRET
        assert.is_nil(F.ObservedAlly("raid1"))
        hp, cap = fake.SECRET, 100
        assert.is_nil(F.ObservedAlly("raid1"))
    end)
end)
