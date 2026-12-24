local alloc = require("Game.State.helpers.alloc")
local SECRET = {}
local barrage = { kind = "proc", id = 400589 }
local dot = { kind = "debuff", id = 589, ranks = { 594, 970 } }
local cd = { kind = "cooldown", id = 12042 }
local resource = { kind = "resource", power = 3 }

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
            ObservedAura = function() end,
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
                return kind == 2 and (power == 3 or power == 0) and observations.powerKnown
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
    it("keeps Revelation on the Mage and Ignite on the current target across refreshes and target changes", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world")
        local map = require("Forever.helpers.map_world")
        local H = headless.new({ character = mage.ArcaneFire.character() })
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local VS, T, S = H.ns.VirtualState, H.ns.Trackers, H.Rekili.State
        local panel = H.ns.UI.Displays.Primary.styleFrames.trackers
        local rows = {}
        for i = 1, panel.n do
            rows[panel.cells[i].e.id] = panel.cells[i]
        end
        local t = H.ctl.now + 1
        H.ctl.now = t
        local buffs, burns = H.ctl.auras.player.HELPFUL, H.ctl.auras.target.HARMFUL
        buffs[1] = { spellId = 1248808, expirationTime = t + 15, applications = 0, auraInstanceID = 31 }
        burns[1] =
            { spellId = 412538, expirationTime = t + 4, applications = 0, auraInstanceID = 47, sourceUnit = "player" }
        H.Fire("UNIT_AURA", "player")
        map.target(H, 1)
        local function check(revelation, ignite)
            VS.Drain(H.ctl.now)
            S.reset("Primary", true)
            T.Paint(panel, H.ctl.now)
            assert.equals(revelation, S.buff.revelation_1248808.up)
            assert.equals(revelation, rows[1248808].visible)
            assert.equals(ignite, S.debuff.ignite.up)
            assert.equals(ignite, rows[412538].visible)
        end
        check(true, true)
        assert.equals(31, rows[1248808].instance)
        assert.equals(47, rows[412538].instance)
        H.ctl.now, burns[1].expirationTime = t + 2, t + 6
        H.Fire("UNIT_AURA", "target")
        check(true, true)
        assert.equals(4, rows[412538].left)
        H.ctl.now, burns[1] = t + 3, nil
        map.target(H, 2)
        check(true, false)
        buffs[1] = nil
        H.Fire("UNIT_AURA", "player")
        check(false, false)
        assert.same({}, H.errors)
    end)

    it("uses one Arcane Blast charge state for the crystals, tooltip and rotation across both player auras", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world")
        local H = headless.new({ character = mage.ArcaneFire.character() })
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local VS, T, S = H.ns.VirtualState, H.ns.Trackers, H.Rekili.State
        local panel = H.ns.UI.Displays.Primary.styleFrames.trackers
        local player, expires = H.ctl.auras.player, H.ctl.now + 18
        local buff = { spellId = 1337226, expirationTime = expires, auraInstanceID = 723 }
        local mirror = { spellId = 400573, expirationTime = expires, auraInstanceID = 724 }
        local function check(charges, instance)
            local t = H.ctl.now + 1
            H.ctl.now = t
            H.Fire("UNIT_AURA", "player")
            assert(headless.cycle(H, t + 0.1))
            VS.Drain(t + 0.1)
            S.reset("Primary", true)
            T.Paint(panel, t + 0.1)
            assert.equals(charges, panel.crystals.count)
            assert.equals(charges, S.buff.arcane_blast.stack)
            if instance then
                assert.equals(instance, panel.orbs[1].tipInstance)
                assert.near(expires - t - 0.1, panel.cells[1].left, 0.001)
            end
        end

        player.HELPFUL[1], player.HARMFUL[1] = buff, mirror
        for n = 1, 4 do
            buff.applications, mirror.applications = n == 1 and 0 or n, n
            check(n, 723)
        end
        mirror.applications = 3 -- the second row can lag by one update
        check(4, 723)
        player.HELPFUL[1] = nil
        check(3, 724)
        player.HELPFUL[1], player.HARMFUL[1] = buff, nil
        check(4, 723)
        player.HELPFUL[1] = nil
        check(0)
        assert.same({}, H.errors)
    end)

    it("keeps proc icons and crystals on the last game sample across predicted gains and spends", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world")
        local H = headless.new({ character = mage.ArcaneFire.character() })
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local I, VS, T = H.ns.VirtualStateInternal, H.ns.VirtualState, H.ns.Trackers
        local panel = H.ns.UI.Displays.Primary.styleFrames.trackers
        local t, buffs = H.ctl.now + 1, H.ctl.auras.player.HELPFUL
        H.ctl.now = t
        local j = I.auras.bySpell[400573]
        I.AuraModel(1, j, t, t + 18, 4, t, VS.Obs.CastSuccess, false)
        assert.equals(4, select(2, VS.Aura("player", 400573, t)))
        T.Paint(panel, t)
        assert.is_false(panel.cells[1].visible)
        assert.equals(0, panel.crystals.count)

        buffs[1] = { spellId = 400573, applications = 2, expirationTime = t + 12, auraInstanceID = 723 }
        H.Fire("UNIT_AURA", "player")
        T.Paint(panel, t)
        assert.equals(2, panel.crystals.count)
        assert.equals(12, panel.cells[1].left)
        assert.equals(723, panel.orbs[1].tipInstance)
        I.AuraModel(1, j, 0, 0, 0, t + 1, VS.Obs.CastSuccess, false, true)
        assert.is_nil(VS.Aura("player", 400573, t + 1))
        T.Paint(panel, t + 1)
        assert.equals(2, panel.crystals.count)
        buffs[1].applications = 1
        H.Fire("UNIT_AURA", "player")
        T.Paint(panel, t + 1)
        assert.equals(1, panel.crystals.count)
        buffs[1] = nil
        H.Fire("UNIT_AURA", "player")
        T.Paint(panel, t + 1)
        assert.equals(0, panel.crystals.count)
        assert.same({}, H.errors)
    end)

    it("observes each mage proc, including the alternate Fingers of Frost ID and every stack threshold", function()
        local headless = require("Game.harness.headless")
        local mage = require("Forever.helpers.mage_world")
        local H = headless.new({ character = mage.ArcaneFire.character() })
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local I, T = H.ns.VirtualStateInternal, H.ns.Trackers
        local t = H.ctl.now + 1
        H.ctl.now = t
        assert.same({ 2, 3, 4 }, I.def.bandStacks.arcane_blast)
        assert.same({ 2, 3 }, I.def.bandStacks.heating_up)
        assert.same({ 2 }, I.def.bandStacks.fingers_of_frost)
        local arcane = T.byKey["MAGE:arcane"].effects
        for _, e in ipairs({ arcane[2], arcane[3], arcane[4], T.byKey["MAGE:frost"].effects[1] }) do
            local id = e.key == "fingers_of_frost" and 400670 or e.id
            local aura = { spellId = id, expirationTime = t + 7, applications = e.max or 0, auraInstanceID = 350 }
            H.ctl.auras.player.HELPFUL[1] = aura
            H.Fire("UNIT_AURA", "player")
            assert.same({ true, e.max or 1, 7, 350 }, { T.Read(e, t) })
            assert.is_false(T.Read(e, t + 7))
            H.ctl.auras.player.HELPFUL[1] = nil
            H.Fire("UNIT_AURA", "player")
            assert.is_false(T.Read(e, t))
        end
        assert.same({}, H.errors)
    end)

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

describe("class crystal sources", function()
    local headless = require("Game.harness.headless")

    local function boot(world)
        local H = headless.new({ character = world.character(), pack = world.PACK })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        local d = H.ns.UI.Displays.Primary
        d.alpha = 1
        H.ns.Trackers.Style.Draw(d, nil, H.Rekili.Engine.Output.Primary)
        assert.equals(world.SPEC, H.Rekili.Engine.Output.status.specID)
        return H, d.styleFrames.trackers
    end

    it("uses the current target's combo points even when the shared pool still has five", function()
        for _, world in ipairs({
            require("Forever.helpers.rogue_world").Combat,
            require("Forever.helpers.druid_loop_world").Feral,
        }) do
            local H, panel = boot(world)
            local ring = panel.crystals
            assert.equals("combo_points", ring.row.e.key)
            H.ctl.power[4] = 5
            for _, value in ipairs({ 5, 0, 3, false }) do
                H.ctl.comboPoints.target = value
                H.Fire("COMBO_TARGET_CHANGED")
                H.ns.Trackers.Paint(panel, H.ctl.now)
                assert.equals(value or 0, ring.count)
                assert.equals(value ~= false, ring.row.visible)
            end
            assert.same({}, H.errors)
        end
    end)

    it("drops the old target's debuff crystals on a swap and at expiry", function()
        local map = require("Forever.helpers.map_world")
        for _, case in ipairs({
            { require("Forever.helpers.priest_world").Shadow, "shadow_weaving", 15258, 5 },
            { require("Forever.helpers.warlock_world").Demonology, "demonic_brand", 1293696, 6 },
            { require("Forever.helpers.druid_loop_world").Guardian, "lacerate", 1328617, 5 },
        }) do
            local world, key, spell, max = unpack(case)
            local H, panel = boot(world)
            local ring = panel.crystals
            assert.equals(key, ring.row.e.key)
            local debuffs, t = H.ctl.auras.target.HARMFUL, H.ctl.now
            local aura = { spellId = spell, applications = max, sourceUnit = "player", expirationTime = t + 6 }
            debuffs[1] = aura
            map.target(H, 1)
            H.ns.Trackers.Paint(panel, t)
            assert.equals(max, ring.count, key)
            debuffs[1] = nil
            map.target(H, 2)
            H.ns.Trackers.Paint(panel, t)
            assert.equals(0, ring.count, key)
            aura.applications, debuffs[1] = 2, aura
            H.Fire("UNIT_AURA", "target")
            H.ns.Trackers.Paint(panel, t)
            assert.equals(2, ring.count, key)
            H.ns.Trackers.Paint(panel, t + 6)
            assert.equals(0, ring.count, key)
            assert.same({}, H.errors)
        end
    end)

    it("reads Overpower and Revenge from the live combat events even without a player aura", function()
        local ww = require("Forever.helpers.warrior_world")
        local character = ww.character()
        for _, id in ipairs({ 6572, 6574, 7379, 11600, 11601, 25288 }) do
            character.known[#character.known + 1] = id
        end
        local H = headless.new({ character = character, pack = ww.PACK })
        local T = H.ns.Trackers
        local function effect(key, action)
            for _, row in ipairs(T.byKey[key].effects) do
                if row.action == action then
                    return row
                end
            end
            error(action)
        end
        local overpower = effect("WARRIOR:arms", "overpower")
        local revenge = effect("WARRIOR:protection", "revenge")
        H.ctl.inRange.target, H.ctl.level.target = true, 60
        H.Fire("PLAYER_TARGET_CHANGED")
        H.ctl.combat, H.ctl.form = true, 3 -- Berserker Stance
        H.Fire("PLAYER_REGEN_DISABLED")
        local function advance(dt)
            H.ctl.now = H.ctl.now + dt
            H.Fire("SPELL_UPDATE_USABLE")
            assert(headless.cycle(H, H.ctl.now))
        end
        advance(0.2)
        H.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 21553)
        advance(0.1)
        H.Fire("UNIT_COMBAT", "target", "DODGE", "", 0, 1)
        H.ctl.usable[25288] = { false, true }
        H.Fire("UNIT_COMBAT", "player", "PARRY", "", 0, 1)
        advance(0.2)
        for _, row in ipairs({ overpower, revenge }) do
            local active, count, left = T.Read(row, H.ctl.now)
            assert.is_true(active, row.key)
            assert.equals(1, count)
            assert.near(4.8, left, 0.001)
            assert.is_false(T.Read(row, H.ctl.now + 5))
        end
        H.ctl.usable[25288] = nil
        advance(0.2)
        assert.is_false(T.Read(revenge, H.ctl.now))
        assert.same({}, H.errors)
    end)

    it("lights a recommended spender only while the matching charges are present", function()
        for _, case in ipairs({
            { require("Forever.helpers.hunter_world").MarksmanshipTurret, 1310786, "arcane_shot", "serpent_sting" },
            { require("Forever.helpers.shaman_world").Enhancement, 408505, "lightning_bolt", "stormstrike" },
        }) do
            local world, spell, spender, other = unpack(case)
            local H, panel = boot(world)
            local T, out, t = H.ns.Trackers, H.Rekili.Engine.Output.Primary, H.ctl.now
            local rec = out.recs[1]
            out.count, out.wanted = 1, 1
            rec.exact_time, rec.texture, rec.actionName = t, 136048, spender
            assert.is_nil(T.Paint(panel, t, out))
            H.ctl.auras.player.HELPFUL[1] = { spellId = spell, applications = 3, expirationTime = t + 6 }
            H.Fire("UNIT_AURA", "player")
            assert.equals(spender, T.Paint(panel, t, out))
            assert.equals(3, panel.crystals.count)
            rec.actionName = other
            assert.is_nil(T.Paint(panel, t, out))
            assert.equals(3, panel.crystals.count)
            rec.actionName = spender
            assert.is_nil(T.Paint(panel, t + 6, out))
            assert.equals(0, panel.crystals.count)
            assert.same({}, H.errors)
        end
    end)

    it("tracks real player charges across ranks and clears them on removal for every new kit", function()
        for _, case in ipairs({
            { require("Forever.helpers.druid_loop_world").Balance, "eclipse", 441260, 4 },
            { require("Forever.helpers.hunter_world").MarksmanshipTurret, "sniper_shot", 1310785, 3 },
            { require("Forever.helpers.paladin_world").Protection, "holy_shield", 20928, 4 },
            { require("Forever.helpers.shaman_world").Enhancement, "maelstrom_weapon", 408505, 5 },
            { require("Forever.helpers.warrior_world"), "sweeping_strikes", 12292, 5 },
        }) do
            local world, key, spell, max = unpack(case)
            local H, panel = boot(world)
            local ring = panel.crystals
            assert.equals(key, ring.row.e.key)
            local edges = H.ns.VirtualStateInternal.def.bandStacks[key]
            for i = 2, max do
                assert.equals(i, edges[i - 1], key)
            end
            local t, buffs = H.ctl.now + 1, H.ctl.auras.player.HELPFUL
            H.ctl.now = t
            buffs[1] = { spellId = spell, applications = max, expirationTime = t + 6, auraInstanceID = 43 }
            H.Fire("UNIT_AURA", "player")
            H.ns.Trackers.Paint(panel, t)
            assert.equals(max, ring.count, key)
            assert.equals(43, ring.row.instance, key)
            buffs[1] = nil
            H.Fire("UNIT_AURA", "player")
            H.ns.Trackers.Paint(panel, t)
            assert.equals(0, ring.count, key)
            assert.same({}, H.errors)
        end
    end)
end)
