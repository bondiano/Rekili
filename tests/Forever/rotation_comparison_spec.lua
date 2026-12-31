local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local SECRET = require("Game.State.helpers.fake_api").SECRET

describe("rotation comparison", function()
    local h, archive, compare, mana, pack, damage, seconds
    local function advance(seconds)
        h.ctl.now = h.ctl.now + seconds
    end

    before_each(function()
        h = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, h.loadErrors)
        assert(headless.cycle(h, h.ctl.now + 0.2))
        h.FontMetrics(6, 14)
        archive, compare = h.ns.RaidArchive, h.ns.RotationComparison
        local f = h.ns.Facade
        f.GetInstanceInfo = function()
            return "Private", "raid", 7, nil, nil, nil, nil, 101
        end
        f.ObservedMana = function()
            return mana, 4000
        end
        f.C_DamageMeter.GetCombatSessionFromType = function(session, kind)
            assert.is_false(h.ctl.combat)
            assert.equals(1, session)
            assert.equals(0, kind)
            return {
                durationSeconds = seconds,
                combatSources = {
                    { isLocalPlayer = false, totalAmount = 999999 },
                    { isLocalPlayer = true, totalAmount = damage },
                },
            }
        end
        h.ctl.inventory[1] = 123
        pack = assert(h.Rekili:GetActivePack())
    end)

    after_each(function()
        assert.same({}, h.errors)
    end)

    local function fight(version, duration, amount, spent, options)
        options = options or {}
        local boss = options.boss or 22
        local info = h.Rekili.Engine.settings.packs[pack]
        info.version = version
        damage, mana, seconds = amount, 4000, duration
        h.Fire("ENCOUNTER_START", boss, "Private boss", 7, 40)
        h.ctl.combat = true
        h.Fire("PLAYER_REGEN_DISABLED")
        if not options.stale then
            h.Fire("DAMAGE_METER_CURRENT_SESSION_UPDATED")
        end
        advance(1)
        mana = 4000 - spent
        if options.hidden then
            mana = nil
        end
        h.Fire("UNIT_POWER_UPDATE", "player", "MANA")
        advance(1)
        mana = 4000 - spent + 100
        h.Fire("UNIT_POWER_UPDATE", "player", "MANA")
        advance(duration - 2)
        mana = mana - 150
        if options.changed then
            info.version = "new"
        end
        h.ctl.combat = false
        h.Fire("PLAYER_REGEN_ENABLED")
        h.Fire("ENCOUNTER_END", boss, "Private boss", 7, 40, options.wipe and 0 or 1)
        advance(5)
        return archive.Recent()
    end

    it("separates wins, wipes, gear, bosses and mixed rules in a replay of eight encounters", function()
        fight("A", 60, 60000, 850)
        fight("B", 50, 55000, 750)
        fight("A", 50, 60000, 1050)
        fight("B", 30, 18000, 150, { wipe = true })
        fight("A", 40, 28000, 450, { wipe = true })
        fight("A", 30, 5000, 100, { boss = 23 })
        fight("B", 40, 4000, 200, { changed = true })
        h.ctl.inventory[1] = 456
        fight("B", 60, 30000, 200)
        assert.equals(8, #archive.Sessions()[1].pulls)
        assert.is_table(compare)
        local sets = compare.Groups()
        assert.equals(2, #sets)
        local wipes, wins = sets[1], sets[2]
        assert.is_false(wipes.won)
        assert.is_true(wins.won)
        local a, b = wins.variants[1], wins.variants[2]
        assert.equals("A", a.version)
        assert.equals("B", b.version)
        assert.equals(2, a.count)
        assert.equals(1, b.count)
        assert.equals(1100, a.dps.mean)
        assert.equals(1100, b.dps.mean)
        assert.equals(1100, a.mana.mean)
        assert.equals(900, b.mana.mean)
        assert.equals(55, a.kill.mean)
        assert.equals(50, b.kill.mean)
        assert.equals(0, wipes.variants[1].kill.n)
        assert.equals(700, wipes.variants[1].dps.mean)
        assert.equals(600, wipes.variants[2].dps.mean)
    end)

    it("compares different packs of one spec only at equal group size", function()
        local first = pack
        h.ctl.groupMembers = 20
        fight("1", 40, 40000, 300)
        pack = first == mage.Arcane.PACK and mage.ArcaneFire.PACK or mage.Arcane.PACK
        h.Rekili.currentSpecOpts.package = pack
        h.ctl.groupMembers = 10
        fight("1", 50, 40000, 600)
        assert.same({}, compare.Groups())
        h.ctl.groupMembers = 20
        fight("1", 50, 50000, 700)
        local group = compare.Groups()[1]
        assert.equals(20, group.size)
        assert.equals(pack, group.variants[1].pack)
        assert.equals(first, group.variants[2].pack)
        assert.equals(1, group.variants[1].count)
    end)

    it("cycles through distinct revisions even when the version label was not changed", function()
        local info = h.Rekili.Engine.settings.packs[pack]
        local line = info.lists.default[1]
        fight("A", 60, 30000, 300)
        line.criteria = "time>10"
        fight("A", 60, 42000, 400)
        line.criteria = "time>20"
        fight("A", 60, 48000, 500)
        h.ns.FightReview.Open()
        local f = h.env.RekiliFightReview
        f.compare:GetScript("OnClick")(f.compare)
        local panel = f.comparison
        assert.equals(3, #panel.groups[1].variants)
        assert.matches("800.0", panel.rows[2][1]:GetText())
        panel.pick[1]:GetScript("OnClick")(panel.pick[1])
        assert.matches("500.0", panel.rows[2][1]:GetText())
        assert.matches("700.0", panel.rows[2][2]:GetText())
        assert.matches("DPS %+40%.0%%", panel.delta:GetText())
    end)

    it("separates cycle, minimum lifetime, toggles and burst as armed at pull time", function()
        local engine = h.Rekili.Engine
        local toggles = engine.settings.toggles
        local function sample()
            return assert(fight("A", 60, 30000, 500).comparison).rules
        end
        local function cycle(arg)
            h.Rekili:HandleSetCommand({ "set", "cycle", arg })
            return sample()
        end
        local base = cycle("off")
        local swaps = cycle("on")
        assert.not_equals(base, swaps)
        local long = cycle("15")
        assert.not_equals(swaps, long)
        h.Rekili:BurstOnce("on")
        assert.not_equals(long, sample())
        assert.is_false(engine.burst)
        assert.equals(long, sample())
        toggles.mode.value = "aoe"
        local area = sample()
        assert.not_equals(long, area)
        toggles.cooldowns.value = not toggles.cooldowns.value
        local cds = sample()
        assert.not_equals(area, cds)
        toggles.movement.value = not toggles.movement.value
        assert.not_equals(cds, sample())
        assert.equals(7, #compare.Groups()[1].variants)
    end)

    it("requires a visible, positive meter duration matching the pull", function()
        local f = h.ns.Facade
        local get = f.C_DamageMeter.GetCombatSessionFromType
        local duration
        f.C_DamageMeter.GetCombatSessionFromType = function(...)
            local data = get(...)
            data.durationSeconds = duration
            return data
        end
        assert.is_nil(fight("A", 60, 30000, 500).comparison.damage)
        for _, invalid in ipairs({ SECRET, 0, -1, 0 / 0, "60", 78 }) do
            duration = invalid
            assert.is_nil(fight("A", 60, 30000, 500).comparison.damage)
        end
        duration = 59.9
        assert.equals(30000, fight("A", 60, 30000, 500).comparison.damage)
    end)

    it("never treats rage, energy or an unchanging pool as a zero-cost mana sample", function()
        for _, power in ipairs({ 1, 3, SECRET }) do
            h.ctl.powerType[1] = power
            assert.is_nil(fight("A", 60, 30000, 500).comparison.mana)
        end
        h.ctl.powerType[1] = 0
        h.ns.Facade.ObservedMana = function()
            return 0, 4000
        end
        assert.is_nil(fight("A", 60, 30000, 500).comparison.mana)
    end)

    it("leaves an entirely hidden session out of the damage sample", function()
        h.ns.Facade.C_DamageMeter.GetCombatSessionFromType = function()
            return SECRET
        end
        local pull = fight("A", 60, 30000, 500)
        assert.is_nil(pull.comparison.damage)
        assert.equals(60, pull.comparison.kill)
    end)

    it("retries a hidden total only for the same completed session", function()
        local a = fight("A", 60, SECRET, 500)
        assert.is_nil(a.comparison.damage)
        damage = 60000
        h.RunTimers(h.ctl.now)
        assert.equals(60000, a.comparison.damage)
        local b = fight("B", 45, SECRET, 300)
        h.Fire("DAMAGE_METER_CURRENT_SESSION_UPDATED")
        damage = 90000
        h.RunTimers(h.ctl.now)
        assert.is_nil(b.comparison.damage)
    end)

    it("counts unavailable observations separately and clears the review and archive", function()
        fight("B", 60, 57000, 250, { stale = true })
        fight("B", 60, SECRET, 250, { hidden = true })
        fight("A", 45, 45000, 650)
        local group = compare.Groups()[1]
        local b = group.variants[2]
        assert.equals(2, b.count)
        assert.equals(0, b.dps.n)
        assert.is_nil(b.dps.mean)
        assert.equals(1, b.mana.n)
        assert.equals(400, b.mana.mean)
        h.ns.FightReview.Open()
        local f = h.env.RekiliFightReview
        f.compare:GetScript("OnClick")(f.compare)
        assert.equals("Fight review", f.compare.label:GetText())
        assert.equals(1, #f.comparison.groups)
        assert.matches("1000", f.comparison.rows[2][1]:GetText())
        assert.equals("—", f.comparison.rows[2][2]:GetText())
        assert.matches("1/2", f.comparison.rows[3][2]:GetText())
        h.ns.RotationLog.Command("clear")
        assert.is_nil(f.comparison.groups)
        assert.same({}, compare.Groups())
    end)
end)
