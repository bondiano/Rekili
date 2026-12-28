local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local priest = require("Forever.helpers.priest_world")
local CUSTOM = 900001
local boon = { id = CUSTOM, kind = "buff" }
local curse = { id = CUSTOM, kind = "debuff" }

local function boot(character)
    local H = headless.new({ character = character or mage.Frost.character() })
    assert.same({}, H.loadErrors)
    assert.same({}, H.errors)
    if H.Rekili.PendingSpecializationChange then
        H.Rekili:SpecializationChanged()
    end
    local T = H.ns.Trackers
    local config = T.Settings(H.Rekili.DB.profile.trackers, T.Current())
    return H, config, H.ns.VirtualStateInternal.auras
end

local function observe(H, unit, filter, id)
    local t = H.ctl.now + 1
    H.ctl.now = t
    H.ctl.auras[unit][filter][1] = id and { spellId = id, expirationTime = t + 12, applications = 2 }
    H.Fire("UNIT_AURA", unit)
    assert(headless.cycle(H, t))
    return t
end

describe("custom tracker observations", function()
    it("reads player buffs and target debuffs from the same spell, independently of priorities", function()
        local H, config, auras = boot()
        local pack = H.Rekili:GetActivePack()
        local count = auras.nAura
        config.custom = { boon, curse, boon }
        H.Rekili:SpecializationChanged()
        assert.equals(count + 1, auras.nAura)
        assert.equals(pack, H.Rekili:GetActivePack())
        assert.is_nil(H.Rekili.Engine.Registry.Auras()[CUSTOM])
        local read = H.ns.Trackers.Read
        local now = observe(H, "player", "HELPFUL", CUSTOM)
        assert.same({ true, 2, 12 }, { read(boon, now) })
        assert.is_nil(read(curse, now))
        now = observe(H, "target", "HARMFUL", CUSTOM)
        assert.same({ true, 2, 12 }, { read(curse, now) })
        now = observe(H, "player", "HELPFUL")
        assert.is_nil(read(boon, now))
        assert.is_true(read(curse, now))
        now = observe(H, "target", "HARMFUL")
        assert.is_nil(read(curse, now))
        config.custom = {}
        H.Rekili:SpecializationChanged()
        assert.is_nil(auras.bySpell[CUSTOM])
        assert.equals(count, auras.nAura)
        assert.is_nil(H.Rekili.Engine.Registry.Auras()[CUSTOM])
        assert.same({}, H.errors)
    end)

    it("keeps the registered Ice Armor family intact and omits unrelated specs and cooldowns", function()
        local H, config, auras = boot()
        local rank = 10220
        local count = auras.nAura
        assert.is_number(auras.bySpell[rank])
        config.custom = { { id = rank, kind = "buff" }, { id = CUSTOM, kind = "cooldown" } }
        H.Rekili.DB.profile.trackers.profiles["MAGE:fire"] = { custom = { boon } }
        H.Rekili:SpecializationChanged()
        assert.equals(count, auras.nAura)
        assert.equals(auras.bySpell[7302], auras.bySpell[rank])
        assert.is_nil(auras.bySpell[CUSTOM])
        local now = observe(H, "player", "HELPFUL", rank)
        assert.is_true(H.ns.Trackers.Read(config.custom[1], now))
        assert.same({}, H.errors)
    end)

    it("does not invent a buff from secret or unavailable aura data", function()
        local H, config = boot()
        config.custom = { boon }
        H.Rekili:SpecializationChanged()
        H.ctl.auraError.player = true
        local now = observe(H, "player", "HELPFUL", CUSTOM)
        assert.is_nil(H.ns.Trackers.Read(boon, now))
        assert.same({}, H.errors)
    end)

    it("observes an effect on an unsupported Holy priest without adding a priority", function()
        local character = priest.Shadow.character()
        character.talents = { [14889] = 5 }
        local H, config = boot(character)
        assert.equals("PRIEST:holy", H.ns.Trackers.Current().key)
        config.custom = { boon }
        H.Rekili:SpecializationChanged()
        -- The display requests observation only while open on this exact specialization.
        local engine = H.Rekili.Engine
        config.enabled = false
        H.Rekili:UpdateDisplayVisibility()
        assert.is_nil(engine.observerSpecID)
        local now = observe(H, "player", "HELPFUL", CUSTOM)
        assert.is_nil(H.ns.Trackers.Read(boon, now))
        H.FontMetrics(6, 14)
        H.Rekili:CmdLine("buffs on")
        assert.equals(engine.Output.status.specID, engine.observerSpecID)
        now = observe(H, "player", "HELPFUL", 1249927)
        local panel = assert(H.env.RekiliBuffPanel)
        panel:GetScript("OnUpdate")(panel, 1)
        local meal
        for i = 1, panel.count do
            if panel.cells[i].item.kind == "food" then
                meal = panel.cells[i]
            end
        end
        assert.equals("0:12", meal.clock:GetText())
        assert.is_false(H.ns.Trackers.Enabled())
        H.Rekili:CmdLine("buffs off")
        assert.is_nil(engine.observerSpecID)
        config.enabled = true
        H.Rekili:UpdateDisplayVisibility()
        assert.equals(engine.Output.status.specID, engine.observerSpecID)
        now = observe(H, "player", "HELPFUL", CUSTOM)
        assert.is_true(H.ns.Trackers.Read(boon, now))
        assert.is_nil(H.ns.Trackers.Recommended(now))
        -- The supply advisor and combat-only visibility read the same published clock as a DPS pack.
        H.ctl.combat, H.ctl.now = true, now + 10
        H.Fire("PLAYER_REGEN_DISABLED")
        assert(headless.cycle(H, H.ctl.now + 0.1))
        assert.is_true(engine.Output.status.combat)
        assert.is_true(engine.Output.status.combatStart > 0)
        assert.is_nil(engine.Output.status.packName)
        assert.is_nil(H.ns.Trackers.Recommended(H.ctl.now))
        H.ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
        assert(headless.cycle(H, H.ctl.now + 0.2))
        assert.is_false(engine.Output.status.combat)
        assert.equals(0, engine.Output.status.combatStart)
        assert.same({}, H.errors)
    end)

    it("accepts empty settings and ignores invalid IDs left in saved variables", function()
        local H, config, auras = boot()
        local count = auras.nAura
        config.custom = {
            { id = 4.5, kind = "buff" },
            { id = 0, kind = "debuff" },
            { id = "11", kind = "buff" },
            { id = 4294967296, kind = "buff" },
            { id = CUSTOM, kind = "other" },
        }
        H.Rekili:SpecializationChanged()
        assert.equals(count, auras.nAura)
        H.Rekili.Engine.settings.trackers = {}
        H.ns.BuildTracked()
        assert.equals(count, auras.nAura)
        H.Rekili.Engine.settings.trackers = nil
        H.ns.BuildTracked()
        assert.equals(count, auras.nAura)
        assert.same({}, H.errors)
    end)
end)
