local headless = require("Game.harness.headless")
local warrior = require("Forever.helpers.warrior_world")
local mage = require("Forever.helpers.mage_world")

local function boot()
    local h = headless.new({ character = warrior.character(), pack = warrior.PACK })
    assert.same({}, h.loadErrors)
    local r = h.Rekili
    h.ctl.inRange.target, h.ctl.level.target = true, 60
    h.Fire("PLAYER_TARGET_CHANGED")
    assert(r.Engine.Subscribe("Primary", function() end))
    assert(headless.cycle(h, h.ctl.now + 0.3))
    return h, r
end

describe("rotation preview", function()
    it("releases the bag selection after previewing the active priority", function()
        local h, r = boot()
        local stone = r.Class.abilities.healthstone
        h.ctl.itemCount[5509] = 1
        assert(r.Engine.Preview(3, 90))
        assert.are.equal(5509, stone.item)
        h.ctl.itemCount[19013] = 1
        assert.are.equal(19013, stone.item)
        assert.same({}, h.errors)
    end)

    it("walks the active priority with separate target counts and lifetimes without publishing", function()
        local h, r = boot()
        local pack = r.DB.profile.packs[warrior.PACK]
        pack.lists = {
            default = {
                { enabled = true, action = "defensive_stance", criteria = "active_enemies>=3" },
                { enabled = true, action = "berserker_stance", criteria = "active_enemies=2&target.time_to_die>10" },
                { enabled = true, action = "berserker_stance", criteria = "fight_remains<=10" },
                { enabled = true, action = "bloodrage" },
            },
        }
        r:LoadScripts()
        assert(headless.cycle(h, h.ctl.now + 0.3))
        local out = r.Engine.Output
        local version, status, rec = out.Primary.version, out.status.version, out.Primary.recs[1].actionName
        local count, ttd = r.State.active_enemies, r.State.target.real_ttd
        local rows, name = h.ns.RotationPreview.Rows()
        assert.equals(warrior.PACK, name)
        assert.equals(6, #rows)
        local expected = {
            "berserker_stance",
            "berserker_stance",
            "defensive_stance",
            "bloodrage",
            "berserker_stance",
            "defensive_stance",
        }
        for i, row in ipairs(rows) do
            assert.are.equal(expected[i], row.queue[1].actionName, "scenario " .. i)
            assert.is_true(#row.queue <= 3)
            for _, slot in ipairs(row.queue) do
                assert.is_true(slot.time < row.duration)
            end
        end
        assert.equals(1, rows[3].step)
        assert.matches("active_enemies>=3", rows[3].detail, 1, true)
        assert.equals(1, rows[4].step)
        assert.equals(version, out.Primary.version)
        assert.equals(status, out.status.version)
        assert.equals(rec, out.Primary.recs[1].actionName)
        assert.equals(count, r.State.active_enemies)
        assert.equals(ttd, r.State.target.real_ttd)
        assert.equals(ttd, r.State.target.true_ttd)
        assert.is_false(r.State.previewTargets)
        assert(headless.cycle(h, h.ctl.now + 0.3))
        assert.equals(rec, out.Primary.recs[1].actionName)
        assert.equals(ttd, r.State.target.true_ttd)
        assert.same({}, h.errors)
    end)

    it("opens from chat for a real built-in and closes on entering combat", function()
        local h = headless.new({ character = mage.Frost.character(), pack = mage.Frost.PACK })
        local r = h.Rekili
        local create, shown = h.ns.Facade.CreateFrame, false
        h.ns.Facade.CreateFrame = function(kind, name, ...)
            local frame = create(kind, name, ...)
            if name == "RekiliRotationPreview" then
                function frame:Show()
                    shown = true
                end
                function frame:Hide()
                    shown = false
                end
            end
            return frame
        end
        r:CmdLine("preview")
        local f = h.env.RekiliRotationPreview
        assert.is_true(shown)
        assert.equals(6, #f.rows)
        h.Fire("PLAYER_REGEN_DISABLED")
        assert.is_false(shown)
        h.ns.Facade.InCombatLockdown = function()
            return true
        end
        assert.is_nil(h.ns.RotationPreview.Rows())
        assert.same({}, h.errors)
    end)
end)

describe("one fight cooldowns", function()
    it("respects holds, restores separate routing and never writes the saved toggle", function()
        local h, r = boot()
        local cds = r.DB.profile.toggles.cooldowns
        cds.separate, cds.value = true, false
        local a = r.DB.profile.specs[warrior.SPEC].abilities.recklessness
        assert.is_false(r.State.toggle.cooldowns)
        r:CmdLine("burst on")
        assert.is_true(r.State.toggle.cooldowns)
        assert.is_false(cds.value)
        assert.is_true(cds.separate)
        a.disabled = true
        assert.is_true(r.Engine.Registry.IsDisabled("recklessness", true))
        h.Fire("PLAYER_REGEN_DISABLED")
        assert.is_true(r.State.toggle.cooldowns)
        h.Fire("PLAYER_REGEN_ENABLED")
        assert.is_false(r.State.toggle.cooldowns)
        assert.is_false(cds.value)
        assert.is_true(cds.separate)
        assert.same({}, h.errors)
    end)

    it("can be cancelled, armed mid-fight or superseded by a manual toggle", function()
        local h, r = boot()
        local cds = r.DB.profile.toggles.cooldowns
        cds.value = false
        h.Fire("PLAYER_REGEN_DISABLED")
        r:BurstOnce()
        assert.is_true(r.State.toggle.cooldowns)
        r:CmdLine("burst off")
        assert.is_false(r.State.toggle.cooldowns)
        r:CmdLine("burst")
        r:FireToggle("cooldowns", "off")
        assert.is_false(r.State.toggle.cooldowns)
        cds.value = true
        r:BurstOnce()
        h.Fire("PLAYER_REGEN_ENABLED")
        assert.is_true(r.State.toggle.cooldowns)
        assert.is_true(cds.value)
        assert.same({}, h.errors)
    end)
end)
