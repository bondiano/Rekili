local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

local function owned()
    return true
end

local function boot()
    local h = headless.new({ character = mage.Arcane.character(), pack = mage.Arcane.PACK })
    assert.same({}, h.loadErrors)
    assert(headless.cycle(h, h.ctl.now + 0.2))
    return h, h.Rekili
end

describe("Embedded Frontier handoff", function()
    it("hides existing queues across pause and rebuild while keeping the external stream", function()
        local h, core = boot()
        core:BuildUI()
        core:UpdateDisplayVisibility()
        local primary = core.DisplayPool.Primary
        assert.is_true(primary.Active)
        local pack = core:GetActivePack()
        assert.is_true(core:IsListActive(pack, "default"))
        local function listener() end
        assert(core:RegisterRecommendationListener(listener, "Primary"))
        local output = core.Engine.Output.Primary
        local shown = true
        function primary:Hide()
            shown = false
        end
        function primary:Show()
            shown = true
        end
        core.DB.profile.barGlow.enabled = true
        h.ns.UI.BarGlow.Apply()
        core.JasnahOwnsDisplay = owned
        for _, paused in ipairs({ true, false }) do
            core.Pause = paused
            core:UpdateDisplayVisibility()
            core:BuildUI()
            core:UpdateDisplayVisibility()
            for id, display in pairs(core.DisplayPool) do
                assert.is_not_true(display.Active, id)
                assert.equals(0, display.alpha, id)
                assert.is_nil(display:GetScript("OnUpdate"), id)
                assert.is_false(core:IsDisplayActive(id), id)
            end
            assert.is_false(shown)
            assert.is_true(output.wanted > 0)
            assert.is_true(core:IsListActive(pack, "default"))
        end
        core:UnregisterRecommendationListener(listener)
        assert.equals(0, output.wanted)
        core.JasnahOwnsDisplay = nil
        core:UpdateDisplayVisibility()
        assert.is_true(primary.Active)
        assert.same({}, h.errors)
    end)

    it("leaves water offers, channel cues and encounter feedback to the active Mage HUD", function()
        local h, core = boot()
        local addon = { core = core }
        for _, name in ipairs({ "Water", "Missiles", "Review" }) do
            local file = assert(loadfile("src/Rekili_JasnahMage/" .. name .. ".lua"))
            setfenv(file, h.env)("Rekili_JasnahMage", addon)
        end
        local water, pulls, shown = 0, 0, false
        function addon.WaterSettings()
            water = water + 1
            return { enabled = false }
        end
        function addon.NewPull(start, id)
            pulls = pulls + 1
            return { start = start, id = id }
        end
        local pack = core:GetActivePack()
        addon.EnableMissileCue(core, pack, addon.EnableFightReview(core, pack))
        local cue = h.env.RekiliJasnahMissileCue
        function cue:Show()
            shown = true
        end
        core:BuildUI()
        h.ctl.channel = { h.ctl.now * 1000, (h.ctl.now + 3) * 1000, spell = 10212 }
        local function events()
            h.Fire("TRADE_SHOW")
            h.Fire("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
            h.Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-1", 10212)
            assert.same({}, h.errors)
        end
        core.JasnahOwnsDisplay = owned
        events()
        assert.is_false(addon.GiveWater())
        assert.same({ 0, 0, false }, { water, pulls, shown })
        core.JasnahOwnsDisplay = nil
        events()
        assert.same({ 1, 1, true }, { water, pulls, shown })
    end)
end)
