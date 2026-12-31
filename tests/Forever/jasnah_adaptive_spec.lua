local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local addons = require("helpers.addons")

local function boot(pure)
    local module = {}
    local h = headless.new({
        character = (pure and mage.Arcane or mage.ArcaneFire).character(),
        pack = pure and "Jasnah Pure Arcane 38/10/3" or "Jasnah Arcane/Pyroblast 32/16/3",
        beforeLogin = function(core)
            local env = getfenv(core.OnInitialize)
            for _, path in ipairs(addons.files("Rekili_JasnahMage")) do
                setfenv(assert(loadfile(path)), env)("Rekili_JasnahMage", module)
            end
        end,
    })
    assert.same({}, h.loadErrors)
    assert.is_true(module.Options().adaptive)
    assert(headless.cycle(h, h.ctl.now + 0.2))
    h.ctl.power[0] = h.ctl.powerMax[0]
    return h, module
end

describe("Jasnah Adaptive", function()
    local h, m
    local function pull(seconds, id)
        id = id or 3491
        local boss = m.Encounter(id, 1)
        m.Profile().fights[boss.key] = { { duration = seconds, won = true } }
        h.ctl.combat = true
        h.Fire("PLAYER_REGEN_DISABLED")
        h.Fire("ENCOUNTER_START", id, boss.name, 1, 40)
        return m.RotationPlan()
    end
    local function advance(seconds)
        h.ctl.now = h.ctl.now + seconds
        return m.RotationPlan()
    end
    local function mana(percent)
        h.ctl.power[0] = h.ctl.powerMax[0] * percent / 100
        return advance(0.1)
    end
    after_each(function()
        assert.same({}, h.errors)
    end)

    it("budgets ready Evocation until 60 seconds and keeps its emergency cue until 25", function()
        h, m = boot()
        mana(40)
        assert.is_true(pull(160).countsEvocation)
        assert.equals(4, m.RotationPlan().cap)
        assert.is_true(advance(99).countsEvocation)
        assert.is_false(advance(1).countsEvocation)
        assert.equals(3, m.RotationPlan().cap)
        assert.is_true(m.ShowEvocation())
        advance(35)
        assert.is_false(m.ShowEvocation())
    end)

    it("skips a 2:30 Evocation with Judgement, independently of the planning toggle and cooldown", function()
        h, m = boot()
        assert.is_false(pull(150).countsEvocation)
        assert.is_false(m.ShowEvocation())
        m.SetOption("judgementWisdom", false)
        assert.is_true(m.RotationPlan().countsEvocation)
        m.SetOption("countEvocation", false)
        assert.is_false(m.RotationPlan().countsEvocation)
        assert.is_true(m.ShowEvocation())
        h.ctl.cooldown[12051] = { startTime = h.ctl.now, duration = 480 }
        m.SetOption("countEvocation", true)
        assert.is_false(advance(1).countsEvocation)
    end)

    it("uses the pre-pull Greater Blessing, subgroup shaman and separate mana item budget", function()
        h, m = boot()
        h.ctl.auras.player.HELPFUL = { { spellId = 25918, expirationTime = h.ctl.now + 600 } }
        h.Fire("UNIT_AURA", "player")
        h.ctl.unitClass.party1 = "SHAMAN"
        h.Fire("GROUP_ROSTER_UPDATE")
        assert.matches("Blessing of Wisdom yes", m.ManaReport())
        assert.matches("Mana Spring yes", m.ManaReport())
        assert.equals(4, pull(140).cap)
        h.ctl.auras.player.HELPFUL = {}
        h.Fire("UNIT_AURA", "player")
        assert.matches("Blessing of Wisdom yes", m.ManaReport())
        h.ctl.unitClass.party1 = nil
        h.Fire("GROUP_ROSTER_UPDATE")
        assert.equals(3, m.RotationPlan().cap)
        h.ctl.auras.player.HELPFUL = { { spellId = 5677, expirationTime = h.ctl.now + 2 } }
        h.Fire("UNIT_AURA", "player")
        assert.equals(4, m.RotationPlan().cap)
        m.SetOption("countManaItems", false)
        assert.equals(3, m.RotationPlan().cap)
        m.SetOption("countManaItems", true)
        m.SetOption("countEvocation", false)
        m.SetOption("judgementWisdom", false)
        assert.equals(3, m.RotationPlan().cap)
    end)

    it("drives the live APL and locks a manual choice until encounter end", function()
        h, m = boot(true)
        assert.equals("Jasnah Pure Arcane 38/10/3", h.Rekili:GetActivePack())
        assert.equals("fireball", pull(145).filler)
        assert.equals("scorch", advance(70).filler)
        assert.equals("blast", advance(42).filler)
        local state = h.Rekili.State
        state.reset("Primary", true)
        assert.is_true(state.mage_burn)
        assert.equals(4, state.mage_pure_cap)
        assert.is_true(m.SetOption("filler", "frostbolt"))
        assert.equals("frostbolt", mana(30).filler)
        assert.is_false(state.mage_burn)
        assert.is_true(state.mage_fill_frostbolt)
        h.Fire("ENCOUNTER_END", 3491, "Chillhowl", 1, 40, 0)
        h.ctl.combat = false
        h.Fire("PLAYER_REGEN_ENABLED")
        assert.equals(1, m.RotationPlan().cap)
        assert.is_nil(m.RotationPlan().remaining)
    end)

    it("repaints both Self-pilot icons and marks only a reached target in green", function()
        h, m = boot()
        assert(m.SetOption("selfPilot", true))
        local display = h.CreateFrame("Frame")
        display.Buttons, display.Active, display.alpha = { h.CreateFrame("Button") }, true, 1
        local function paint(seconds)
            advance(seconds)
            h.Rekili:PaintMageCue(display, {}, h.ctl.now)
            return assert(h.env.RekiliMagePlan)
        end
        pull(145)
        local icons = paint(0.1)
        assert.equals("fireball", icons.filler)
        assert.equals(3, icons.cap)
        assert.is_false(icons.done)
        local green
        function icons.count:SetTextColor(r, g)
            green = g > r
        end
        h.ctl.auras.player.HELPFUL = { { spellId = 400573, applications = 3, expirationTime = h.ctl.now + 12 } }
        h.Fire("UNIT_AURA", "player")
        assert.is_true(paint(0.1).done)
        assert.is_true(green)
        h.ctl.auras.player.HELPFUL = {}
        h.Fire("UNIT_AURA", "player")
        paint(70)
        assert.equals("scorch", icons.filler)
        assert.equals(4, icons.cap)
        assert.is_false(icons.done)
        assert.equals("blast", paint(42).filler)
    end)

    it("stops an automatic Blast burn when the player lowers the stack target", function()
        h, m = boot()
        assert.is_true(pull(30).burn)
        h.Rekili:CmdLine("mage -")
        local plan = m.RotationPlan()
        assert.matches("Manual plan until the fight ends", m.ManaReport())
        assert.equals(3, plan.cap)
        assert.equals("scorch", plan.filler)
        assert.is_false(plan.burn)
        assert(m.SetOption("filler", "blast"))
        assert(m.SetOption("cap", 2))
        assert.equals("blast", m.RotationPlan().filler)
    end)

    it("uses the lower edge of the mana band while the client hides the current pool", function()
        h, m = boot()
        h.ctl.power[0] = nil
        local low = 0.3
        h.Rekili.Client.UnitPower = function()
            return h.ctl.powerMax[0], low * h.ctl.powerMax[0]
        end
        assert.equals(2, pull(100).cap)
        low = 0.75
        assert.equals(3, advance(1).cap)
        low = 0.95
        assert.equals(4, advance(1).cap)
    end)

    it("hands off to boss health, ignoring an add and keeping the same pull clock", function()
        h, m = boot()
        h.ctl.unitIs.target = "boss1"
        h.Rekili.Client.TargetHealthBand = function()
            return 49, 51
        end
        assert.equals(200, pull(200).remaining)
        assert.equals(40, advance(40).remaining)
        h.ctl.unitIs.target = nil
        h.Fire("PLAYER_TARGET_CHANGED")
        assert.equals(159, advance(1).remaining)
    end)
end)
