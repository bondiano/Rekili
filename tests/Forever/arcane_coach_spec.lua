local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

describe("Arcane Blast coaching", function()
    local H, ctl, F, slot, seconds, mana, stacks, expires, settings
    setup(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        ctl, F = H.ctl, H.ns.Facade
        settings = H.ns.ClassCoach.Settings()
        F.UnitClassification = function()
            return "normal"
        end
        H.Rekili.GetTTD = function()
            return seconds
        end
        F.ObservedMana = function()
            return mana, 8000
        end
        local observed = F.ObservedAura
        F.ObservedAura = function(unit, id, harmful, now, exact)
            if id == 400573 then
                return true, stacks, expires
            end
            return observed(unit, id, harmful, now, exact)
        end
    end)

    before_each(function()
        settings.enabled, settings.forecast = true, true
        ctl.exists.target, ctl.dead.target, ctl.isPlayer.target, ctl.combat = true, false, false, true
        seconds, mana, stacks, expires = 30, 8000, 4, ctl.now + 16
        slot = { actionName = "arcane_blast", exact_time = ctl.now, cost = 910, busy = 1.5 }
        H.Fire("PLAYER_REGEN_DISABLED")
    end)
    after_each(function()
        ctl.combat = false
        H.Fire("PLAYER_REGEN_ENABLED")
        assert.same({}, H.errors)
    end)

    local function read()
        return H.ns.TargetForecast.Read(ctl.now, slot)
    end
    local function cast(id, event)
        ctl.now = ctl.now + 1.5
        H.Fire(event or "UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. ctl.now, id)
    end

    it("counts completed Blasts across ranks and off-GCD actions, separately from charges", function()
        for _ = 1, 5 do
            cast(400574)
        end
        cast(12042)
        cast(1239700)
        local text, tone, _, tip = read()
        assert.matches("×6", text)
        assert.matches("5–8", text)
        assert.matches("4–6", tip)
        assert.equals("info", tone)
        seconds = 3600
        assert.equals("wait", select(2, read()))
        seconds = 30
        cast(400574)
        cast(400574)
        assert.equals("wait", select(2, read()))
        cast(133)
        assert.equals("AB · aim for 5–8 in a row", read())
        cast(400574)
        cast(400574, "UNIT_SPELLCAST_INTERRUPTED")
        assert.equals("AB · aim for 5–8 in a row", read())
        cast(400574)
        ctl.now = ctl.now + 18
        assert.equals("AB · aim for 5–8 in a row", read())
    end)

    it("uses the predicted whole fight, the mana floor and the unknown-duration fallback", function()
        for _, sec in ipairs({ 75, 120, 3600 }) do
            seconds = sec
            assert.matches("4–6", read())
        end
        seconds = 74
        assert.matches("5–8", read())
        slot.floors = { mana = 3000 }
        assert.matches("4–6", read())
        slot.floors, mana = nil, nil
        assert.matches("4–6", read())
        mana, seconds, ctl.now = 8000, 15, ctl.now + 65
        assert.matches("4–6", read())
    end)

    it("only encourages a live finish when all remaining casts fit the mana budget and charge window", function()
        seconds, mana, slot.exact_time = 7, 3640, ctl.now + 1
        local text, tone = read()
        assert.equals("go", tone)
        assert.matches("~4", text)
        assert.matches("3640", text)
        mana = 3639
        assert.equals("wait", select(2, read()))
        seconds, mana = 5.6, 2730
        assert.equals("go", select(2, read()))
        stacks = 3
        assert.equals("wait", select(2, read()))
        stacks = nil
        assert.equals("wait", select(2, read()))
        stacks, expires = 4, ctl.now + 3
        assert.equals("wait", select(2, read()))
        mana, expires = nil, ctl.now + 18
        assert.equals("wait", select(2, read()))
        mana = 8000
        assert.are_not.equal("go", select(2, H.ns.ArcaneBlastCue(ctl.now, slot, 5, 3)))
        seconds = 2
        assert.equals("wait", select(2, read()))
        slot.castTime = 0
        assert.equals("go", select(2, read()))
    end)

    it("does not commit mana to a dying add while a boss is active", function()
        seconds = 5
        H.Fire("ENCOUNTER_START", 15, "Boss", 3, 10)
        assert.matches("4–6", read())
        H.Fire("ENCOUNTER_END", 15, "Boss", 3, 10, 0)
    end)

    it("respects the forecast switch and skips free, cycling and out-of-range recommendations", function()
        settings.forecast = false
        assert.is_nil(read())
        settings.forecast, slot.cost = true, 0
        assert.is_nil(read())
        slot.cost, slot.outOfRange = 910, true
        assert.is_nil(read())
        slot.outOfRange, slot.indicator = nil, "cycle"
        assert.is_nil(read())
    end)

    it("adds the guide to the spell tooltip and removes it when the button is reused", function()
        local button, tips = {}, H.ns.UI.Tooltips
        tips.Recommendation(button, slot)
        assert.matches("5–8", button.tipNote)
        assert.matches("3–4", button.tipNote)
        tips.Recommendation(button, { actionName = "fireball" })
        assert.is_nil(button.tipNote)
    end)
end)
