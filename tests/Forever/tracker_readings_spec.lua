local alloc = require("Game.State.helpers.alloc")
local SECRET = {}
local barrage = { kind = "proc", id = 400589 }
local dot = { kind = "debuff", id = 589, ranks = { 594, 970 } }
local cd = { kind = "cooldown", id = 12042 }
local resource = { kind = "resource", power = 4 }

describe("class tracker readings", function()
    local T, app, actor, target, timers, primary, observations

    before_each(function()
        actor, target = { buffs = {}, debuffs = {} }, { buffs = {}, debuffs = {} }
        local units = { player = actor, target = target }
        local family = {}
        local auras = { [400589] = {}, [589] = family, [25367] = family }
        timers = {}
        observations = { target = true, powerKnown = true, power = 0 }
        local F = {
            issecretvalue = function(value)
                return value == SECRET
            end,
            UnitExists = function(unit)
                return observations[unit]
            end,
            UnitChannelInfo = function()
                return observations.channel
            end,
            UnitCastingInfo = function()
                return observations.cast
            end,
            KNOWN_POWER = 2,
            Known = function(kind, power)
                return kind == 2 and (power == 4 or power == 0) and observations.powerKnown
            end,
            UnitPower = function()
                return observations.power
            end,
            UnitPowerMax = function()
                return observations.capacity
            end,
            C_UnitAuras = {
                GetBuffDataByIndex = function(unit, i)
                    return units[unit].buffs[i]
                end,
                GetDebuffDataByIndex = function(unit, i)
                    return units[unit].debuffs[i]
                end,
            },
            C_Spell = {
                GetSpellCooldown = function(id)
                    return timers[id]
                end,
            },
        }
        primary = {
            count = 2,
            recs = {
                { actionName = "arcane_blast", exact_time = 10 },
                { actionName = "arcane_missiles", exact_time = 11 },
            },
        }
        app = {
            Engine = {
                Output = { Primary = primary },
                READY = 0.05,
                Registry = {
                    Auras = function()
                        return auras
                    end,
                    GCD_SPELL = 61304,
                },
            },
        }
        T = {}
        local load = assert(loadfile("src/Rekili/UI/Trackers/Readings.lua"))
        setfenv(load, setmetatable({ Rekili = app }, { __index = _G }))
        load("Rekili", { Facade = F, Trackers = T })
    end)

    it("reports a proc independently of the current press and drops an expired observation", function()
        actor.buffs[1] = { spellId = 400589, applications = 0, expirationTime = 14.5 }
        assert.same({ true, 1, 4.5 }, { T.Read(barrage, 10) })
        assert.equals("arcane_blast", T.Recommended(10))
        assert.is_false(T.Read(barrage, 14.5))
        actor.buffs[1] = nil
        assert.is_false(T.Read(barrage, 10))
        assert.is_nil(T.Read({ kind = "buff", id = 999999 }, 10))
    end)

    it("honors aura type, explicit units, rank lists and the registry's rank family", function()
        target.debuffs[1] = { spellId = 970, applications = 2, expirationTime = 16 }
        assert.same({ true, 2, 6 }, { T.Read(dot, 10) })
        target.debuffs[1].spellId = 589
        assert.is_true(T.Read({ kind = "debuff", id = 25367 }, 10))
        assert.is_false(T.Read({ kind = "buff", id = 589, unit = "target" }, 10))
        actor.debuffs[1] = target.debuffs[1]
        assert.is_true(T.Read({ kind = "debuff", id = 589, unit = "player" }, 10))
        observations.target = false
        assert.is_nil(T.Read(dot, 10))
    end)

    it("does not invent timers or stacks when the client cannot supply them", function()
        actor.buffs[1] = { spellId = 400589, applications = SECRET, expirationTime = SECRET }
        assert.same({ true }, { T.Read(barrage, 10) })
        actor.buffs[1].expirationTime = 0
        assert.same({ true }, { T.Read(barrage, 10) })
        actor.buffs[1].spellId = SECRET
        assert.is_nil(T.Read(barrage, 10))
        actor.buffs[1] = SECRET
        assert.is_nil(T.Read(barrage, 10))
    end)

    it("distinguishes known zero from estimates and unreadable power", function()
        assert.same({ true, 0 }, { T.Read(resource, 10) })
        observations.power = SECRET
        assert.is_nil(T.Read(resource, 10))
        observations.power, observations.powerKnown = 5, false
        assert.is_nil(T.Read(resource, 10))
    end)

    it("returns mana as a bounded percentage only with a known capacity", function()
        local mana = { kind = "resource", power = 0 }
        observations.power, observations.capacity = 900, 4000
        assert.same({ true, 22.5 }, { T.Read(mana, 10) })
        observations.power = 4150
        assert.same({ true, 100 }, { T.Read(mana, 10) })
        observations.capacity = 0
        assert.is_nil(T.Read(mana, 10))
        observations.capacity = SECRET
        assert.is_nil(T.Read(mana, 10))
    end)

    it("excludes held, elapsed and GCD-only cooldowns even without an on-GCD flag", function()
        timers[12042] = { startTime = 9, duration = 1.5 }
        timers[61304] = { startTime = 9, duration = 1.5 }
        assert.is_false(T.Read(cd, 10))
        timers[12042] = { startTime = 8, duration = 15, isOnGCD = true }
        assert.is_false(T.Read(cd, 10))
        timers[12042].isOnGCD = false
        assert.same({ true, nil, 13 }, { T.Read(cd, 10) })
        assert.is_false(T.Read(cd, 23))
        timers[12042].isEnabled = false
        assert.is_false(T.Read(cd, 10))
        timers[12042].isEnabled = SECRET
        assert.is_nil(T.Read(cd, 10))
        timers[12042] = { isActive = true, isOnGCD = false, startTime = 0, duration = 0 }
        assert.same({ true }, { T.Read(cd, 10) })
    end)

    it("uses only the first published, due recommendation outside casts, channels and pause", function()
        assert.is_nil(T.Recommended(9.9))
        assert.equals("arcane_blast", T.Recommended(9.95))
        observations.channel = "Arcane Missiles"
        assert.is_nil(T.Recommended(10))
        observations.channel, observations.cast = nil, "Frostbolt"
        assert.is_nil(T.Recommended(10))
        observations.cast, app.Pause = nil, true
        assert.is_nil(T.Recommended(10))
        app.Pause, primary.wanted = nil, 0
        assert.is_nil(T.Recommended(10))
        primary.wanted, primary.count = 1, 0
        assert.is_nil(T.Recommended(10))
    end)

    it("allocates no per-update Lua data", function()
        actor.buffs[1] = { spellId = 400589, applications = 1, expirationTime = 13 }
        target.debuffs[1] = { spellId = 970, applications = 2, expirationTime = 16 }
        timers[12042] = { startTime = 8, duration = 15 }
        assert.equals(
            0,
            alloc.bytes(function()
                T.Read(barrage, 10)
                T.Read(dot, 10)
                T.Read(resource, 10)
                T.Read(cd, 10)
                T.Recommended(10)
            end, 1000)
        )
    end)
end)

describe("tracker observations in the Mage class kit", function()
    it("reads a real Missile Barrage observation from the facade, then clears it on removal", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world")
        local H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        local ns = { Facade = H.ns.Facade, Trackers = {} }
        local load = assert(loadfile("src/Rekili/UI/Trackers/Readings.lua"))
        setfenv(load, getfenv(H.Rekili.OnInitialize))
        load("Rekili", ns)
        local read = ns.Trackers.Read
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local t = H.ctl.now + 1
        H.ctl.now = t
        H.ctl.auras.player.HELPFUL[1] = { spellId = barrage.id, expirationTime = t + 15, applications = 0 }
        H.Fire("UNIT_AURA", "player")
        assert(headless.cycle(H, t + 0.1))
        H.ns.VirtualState.Drain(t + 0.1)
        local up, count, left = read(barrage, t + 0.1)
        assert.is_true(up)
        assert.equals(1, count)
        assert.near(14.9, left, 0.001)
        H.ctl.auras.player.HELPFUL[1] = nil
        H.Fire("UNIT_AURA", "player")
        assert(headless.cycle(H, t + 1))
        H.ns.VirtualState.Drain(t + 1)
        assert.is_false(read(barrage, t + 1))
        assert.same({}, H.errors)
    end)
end)
