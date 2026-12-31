local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local addons = require("helpers.addons")

-- Exercise the host contract independently of Blizzard's AuraContainer. The UI
-- suite runs the complete engine, with the original spell rules, in wow-ui-sim.
local function boot(saved, external, fail)
    local module, commands, starts = {}, {}, 0
    local h = headless.new({
        character = mage.ArcaneFire.character(),
        pack = "Jasnah Arcane/Pyroblast 32/16/3",
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            env.RekiliJasnahDB = saved
            for _, path in ipairs(addons.files("Rekili_JasnahMage")) do
                setfenv(assert(loadfile(path)), env)("Rekili_JasnahMage", module)
            end
            local function command(input)
                commands[#commands + 1] = input
            end
            function core.Client.FrontierClient()
                return {}
            end
            if external then
                local loaded = core.Client.C_AddOns.IsAddOnLoaded
                core.Client.C_AddOns.IsAddOnLoaded = function(name)
                    return name == "FrontierMage" or loaded(name)
                end
                env.SlashCmdList.FRONTIERMAGE = command
            end
            function module.StartFrontier321(db)
                starts = starts + 1
                if fail then
                    return nil, "missing template"
                end
                return {
                    Command = command,
                    Settings = function()
                        return db
                    end,
                }
            end
        end,
    })
    assert.same({}, h.loadErrors)
    assert.same({}, h.errors)
    return h, commands, starts
end

describe("Frontier 3.2.1 ownership", function()
    it("keeps the original defaults and forwards the unmodified command arguments", function()
        local h, commands, starts = boot()
        assert.equals(1, starts)
        local db = h.env.RekiliJasnahDB.frontier321
        assert.equals(75, db.aoeThreat)
        assert.equals(80, db.drinkAt)
        assert.is_true(db.live)
        assert.is_true(h.Rekili.JasnahOwnsDisplay())
        h.env.SlashCmdList.ACECONSOLE_FM("rotation auto")
        h.env.SlashCmdList.ACECONSOLE_FRONTIER("pilot on")
        h.Rekili:CmdLine("mage pilot auto")
        h.Rekili:CmdLine("mage key blast SHIFT-6")
        h.Rekili:CmdLine("mage practice")
        assert.same({ "rotation auto", "pilot on", "pilot off", "key blast SHIFT-6", "practice" }, commands)
        h.Rekili:CmdLine("mage panel rekili")
        assert.equals("rekili", h.env.RekiliJasnahDB.frontierPanel)
        assert.is_true(h.Rekili.JasnahOwnsDisplay())
        assert.same({}, h.errors)
    end)
    it("preserves the original saved profile without re-importing the native defaults", function()
        local prior = { aoeThreat = 61, pilot = true, practice = { quiet = true } }
        local h = boot({ frontier321 = prior })
        assert.equals(prior, h.env.RekiliJasnahDB.frontier321)
        assert.is_true(prior.practice.quiet)
        assert.equals(61, prior.aoeThreat)
    end)
    it("never starts a second copy alongside standalone FrontierMage", function()
        local h, commands, starts = boot(nil, true)
        assert.equals(0, starts)
        assert.is_nil(h.env.SlashCmdList.ACECONSOLE_FM)
        assert.is_true(h.Rekili.JasnahOwnsDisplay())
        h.Rekili:CmdLine("mage practice")
        assert.same({ "practice" }, commands)
    end)
    it("keeps the Rekili panel on opt-out and startup failure", function()
        for _, db in ipairs({ { frontier = false }, { frontierPanel = "rekili" } }) do
            local h, _, starts = boot(db)
            assert.equals(0, starts)
            assert.is_false(h.Rekili.JasnahOwnsDisplay())
        end
        local h = boot(nil, false, true)
        assert.is_false(h.Rekili.JasnahOwnsDisplay())
        assert.is_nil(h.env.RekiliJasnahDB.frontier321)
        assert.equals("missing template", h.Rekili.JasnahFrontierError)
    end)
end)
