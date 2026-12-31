-- Isolate the advisor from the frame, the queue producer and the simulation.
local SECRET = require("Game.State.helpers.fake_api").SECRET
local path = "src/Rekili/Integrations/ClassCoach.lua"
local function session()
    local s = {
        file = "MAGE",
        power = 0,
        current = 40,
        cap = 100,
        known = true,
        guid = "Creature-0-1-2-3-11982-00000001",
        class = "normal",
        level = 60,
        auras = {},
        equipped = {},
        enchants = {},
        queued = {},
        costs = {},
        totems = {},
        ranks = {},
        names = {},
        exists = true,
        pet = true,
        dead = false,
    }
    local F = {
        issecretvalue = function(value)
            return rawequal(value, SECRET)
        end,
        UnitPowerType = function()
            return s.power
        end,
        UnitPower = function()
            return s.current, s.lo, s.hi
        end,
        UnitPowerMax = function()
            return s.cap
        end,
        Known = function()
            return s.known
        end,
        KnownSpellID = function(id)
            return id
        end,
        UnitGUID = function()
            return s.guid
        end,
        UnitClassification = function()
            return s.class
        end,
        UnitLevel = function()
            return s.level
        end,
        UnitCanAttack = function()
            return s.exists
        end,
        UnitIsPlayer = function()
            return false
        end,
        UnitExists = function(unit)
            if unit == "pet" then
                return s.pet
            end
            return s.exists
        end,
        UnitIsDead = function(unit)
            return unit == "pet" and s.dead or false
        end,
        KnownRank = function(ids)
            return s.ranks[ids[1]] or #ids
        end,
        GetInventoryItemID = function(_, slot)
            return s.equipped[slot]
        end,
        C_Item = {
            GetWeaponEnchantInfo = function(index)
                return s.enchants[index]
            end,
        },
        C_Spell = {
            GetSpellInfo = function(id)
                return { name = s.names[id] or "Spell" .. id }
            end,
            GetSpellPowerCost = function(id)
                return s.costs[id]
            end,
            IsCurrentSpell = function(id)
                return s.queued[id] or false
            end,
        },
        ObservedAura = function(_, id)
            if s.auras[id] == nil then
                return false
            end
            return s.auras[id]
        end,
        GetTotemInfo = function(slot)
            local active = s.totems[slot]
            if not active then
                return false
            end
            return active.have, active.name, 0, 0, nil, nil, active.id
        end,
    }
    local ns = { Facade = F }
    local env = {
        Rekili = {
            DB = { profile = {} },
            Engine = {
                Registry = {
                    ClassFile = function()
                        return s.file
                    end,
                },
            },
            Print = function() end,
        },
        _G = {
            GetLocale = function()
                return "enUS"
            end,
        },
    }
    setfenv(assert(loadfile(path)), setmetatable(env, { __index = _G }))("Rekili", ns)
    ns.ClassCoach.Refresh = function() end
    return ns.ClassCoach, s
end

local function slot(resource, cost, name, delay)
    return { resource_type = resource, cost = cost, actionName = name, actionID = 123, exact_time = 100 + (delay or 0) }
end
local function queue(...)
    return { recs = { ... }, count = select("#", ...) }
end

describe("class coach resource reservations", function()
    local C, s
    before_each(function()
        C, s = session()
    end)

    it(
        "counts two paid actions of the selected type and the floor, excluding free casts and the distant future",
        function()
            local actions = queue(slot("mana", 0), slot("energy", 50), slot("mana", 20), slot("mana", 30))
            local text, tone, fraction = C.Reserve(100, actions, { floors = { mana = 10 } })
            assert.matches("40 / 60", text)
            assert.matches("Spell123", text)
            assert.equals("wait", tone)
            assert.equals(40 / 60, fraction)
            actions.recs[4].exact_time = 105.1
            assert.is_nil(C.Reserve(100, actions, { floors = { mana = 10 } }))
            assert.is_nil(C.Reserve(100, queue(slot("mana", 0)), { floors = { mana = 60 } }))
        end
    )

    it(
        "counts an already queued Heroic Strike or Cleave only once, including when it is absent from the queue",
        function()
            s.file, s.power, s.current = "WARRIOR", 1, 35
            for key, id in pairs({ heroic_strike = 78, cleave = 845 }) do
                s.queued = { [id] = true }
                s.costs[id] = { { type = 0, cost = 65 }, { type = 1, cost = 15 } }
                local nextHit = slot("rage", 30, "bloodthirst")
                for _, out in ipairs({ queue(slot("rage", 15, key), nextHit), queue(nextHit) }) do
                    local text = C.Reserve(100, out, {})
                    assert.matches("35 / 45", text)
                    assert.matches("queued 15", text)
                end
            end
        end
    )

    it("stores user-specified floors separately for each resource", function()
        local db = C.Settings()
        C.Command({ "coach", "reserve", "33" })
        s.power = 3
        C.Command({ "coach", "reserve", "15" })
        C.Command({ "coach", "reserve", "-1" })
        assert.same({ mana = 33, energy = 15 }, db.floors)
        assert.matches("40 / 45", C.Reserve(100, queue(slot("energy", 30)), db))
    end)

    it("does not turn a hidden commitment or cost into spendable rage", function()
        s.file, s.power, s.current = "WARRIOR", 1, 10
        local out = queue(slot("rage", 30, "bloodthirst"))
        s.queued[78] = SECRET
        assert.is_nil(C.Reserve(100, out, {}))
        s.queued[78] = true
        for _, cost in ipairs({ SECRET, { SECRET }, { { type = 1, cost = SECRET } } }) do
            s.costs[78] = cost
            assert.is_nil(C.Reserve(100, out, {}))
        end
    end)

    it("distinguishes a possible energy shortfall from a definite one and caps the displayed fraction", function()
        s.file, s.power, s.known = "ROGUE", 3, false
        s.current, s.lo, s.hi = 55, 40, 65
        local out = queue(slot("energy", 50, "backstab"))
        local text, tone, fraction = C.Reserve(100, out, {})
        assert.matches("~55", text)
        assert.equals("info", tone)
        assert.is_true(fraction >= 0 and fraction <= 1)
        s.current, s.lo, s.hi = 35, 30, 40
        text, tone = C.Reserve(100, out, {})
        assert.matches("~35", text)
        assert.equals("wait", tone)
    end)

    it("warns about a delayed cast near energy cap, but not an immediate cast or hidden power", function()
        s.file, s.power, s.current = "ROGUE", 3, 98
        local out = queue(slot("energy", 40, "shank", 0.5))
        local _, tone = C.Reserve(100, out, {})
        assert.equals("danger", tone)
        out.recs[1].exact_time = 100
        assert.is_nil(C.Reserve(100, out, {}))
        s.current = SECRET
        assert.is_nil(C.Reserve(100, out, {}))
        s.current, s.cap = 5, SECRET
        assert.is_nil(C.Reserve(100, out, {}))
        s.cap, s.power = 100, SECRET
        assert.is_nil(C.Reserve(100, out, {}))
    end)
end)

describe("class coach boss preparation", function()
    local C, s
    before_each(function()
        C, s = session()
    end)

    it("does not derive an NPC id from a hidden token or a player GUID", function()
        assert.equals(11982, C.Boss())
        s.guid = "Player-1-2-3-4-11982-ABC"
        assert.is_nil(C.Boss())
        s.guid, s.level, s.class = SECRET, SECRET, SECRET
        assert.is_nil(C.Boss())
        s.class = "worldboss"
        assert.equals(0, C.Boss())
        s.class, s.level = "normal", -1
        assert.equals(0, C.Boss())
    end)

    it("chooses a known rank, respects per-boss overrides, and distinguishes empty slots from replacements", function()
        s.file = "SHAMAN"
        local db = { totem = "fire", bossTotems = { [11982] = "frost" } }
        assert.matches("Spell8143", C.Prepare(100, {}, true))
        assert.matches("Spell10479", C.Prepare(100, db, true))
        s.ranks[8184] = 2
        assert.matches("Spell10537", C.Totem(11502, db))
        s.totems[3] = { have = true, id = 8184, name = "Spell8184" }
        assert.is_nil(C.Totem(11502, db))
        s.totems[3] = { have = true, id = 999, name = "Healing Stream" }
        local text, tone = C.Totem(11502, db)
        assert.matches("Healing Stream", text)
        assert.equals("wait", tone)
        db.bossTotems[11502] = "off"
        assert.is_nil(C.Totem(11502, db))
    end)

    it("applies an NPC-specific totem choice without leaking it to other bosses", function()
        local db = C.Settings()
        C.Command({ "coach", "totem", "frost" })
        assert.matches("Spell10479", C.Totem(11982, db))
        assert.matches("Spell8143", C.Totem(10184, db))
        C.Command({ "coach", "totem", "auto" })
        assert.matches("Spell8143", C.Totem(11982, db))
        s.guid = SECRET
        C.Command({ "coach", "totem", "off" })
        assert.is_nil(C.Totem(11982, db))
    end)

    it("does not replace a hidden or untrained totem", function()
        for _, active in ipairs({
            { have = SECRET },
            { have = true, id = SECRET, name = "Other" },
            {
                have = true,
                id = 999,
                name = SECRET,
            },
        }) do
            s.totems[2] = active
            assert.is_nil(C.Totem(11982, {}))
        end
        s.totems[2], s.ranks[8143] = nil, 0
        assert.is_nil(C.Totem(11982, {}))
    end)

    it("skips active and hidden personal or group buffs and avoids pre-pull prompts in combat", function()
        assert.matches("Spell10157", C.Prepare(100, {}, false))
        assert.is_nil(C.Prepare(100, {}, true))
        for _, id in ipairs({ 10157, 23028 }) do
            s.auras[id] = true
            assert.is_nil(C.Prepare(100, {}, false))
            s.auras[id] = SECRET
            assert.is_nil(C.Prepare(100, {}, false))
            s.auras[id] = false
        end
        s.names[10157] = SECRET
        assert.is_nil(C.Prepare(100, {}, false))
        s.names[10157] = nil
        s.guid = nil
        assert.is_nil(C.Prepare(100, {}, false))
    end)

    it("distinguishes a missing hunter pet, a dead pet and unknown pet state", function()
        s.file, s.pet = "HUNTER", false
        assert.matches("Check", C.Prepare(100, {}, false))
        s.pet, s.dead = true, true
        assert.matches("Revive", C.Prepare(100, {}, false))
        s.dead = SECRET
        assert.is_nil(C.Prepare(100, {}, false))
        s.pet, s.dead = SECRET, true
        assert.is_nil(C.Prepare(100, {}, false))
    end)

    it("reads equipped inventory slots 16/17 as weapon enchant slots 0/1", function()
        s.file = "ROGUE"
        s.equipped[16], s.equipped[17] = 100, 200
        s.enchants[0], s.enchants[1] = {}, {}
        assert.matches("main%-hand", C.Prepare(100, {}, false))
        s.enchants[0] = { { id = 1 } }
        assert.matches("off%-hand", C.Prepare(100, {}, false))
        s.enchants[1] = SECRET
        assert.is_nil(C.Prepare(100, {}, false))
        s.equipped[17], s.enchants[1] = nil, {}
        assert.is_nil(C.Prepare(100, {}, false))
    end)
end)
