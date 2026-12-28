local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")
local secret = require("Game.State.helpers.fake_api").SECRET

describe("personal encounter planning", function()
    local H, S, F, spec, pack, db, log, now, mana
    local function start(id, difficulty)
        mana = 6000
        H.Fire("ENCOUNTER_START", id, "private", difficulty or 1, 40)
    end
    local function finish(id, won, length, difficulty)
        now = now + length
        mana = 3000
        H.Fire("ENCOUNTER_END", id, "private", difficulty or 1, 40, won)
    end
    local function kill(id, length, difficulty)
        start(id, difficulty)
        finish(id, 1, length, difficulty)
    end

    before_each(function()
        H = headless.new({ character = mage.ArcaneFire.character() })
        assert.same({}, H.loadErrors)
        assert(headless.cycle(H, H.ctl.now + 0.2))
        H.FontMetrics(6, 14)
        S, F, spec = H.ns.Supplies, H.ns.Facade, H.ns.Trackers.Current()
        db, log = H.Rekili.DB.profile.supplies, H.env.RekiliRotationLog
        pack = "Arcane Fire (wowsims.com)"
        H.Rekili.Engine.Output.status.packName = pack
        now = H.ctl.now
        F.GetTime = function()
            return now
        end
        F.ObservedMana = function()
            return mana, 6000
        end
    end)

    after_each(function()
        assert.same({}, H.errors)
    end)

    it("matches the spec, pack, gear and difficulty, excludes wipes and expires overruns", function()
        kill(12, 100)
        kill(12, 30, 2)
        start(12)
        finish(12, 0, 40)
        db.learnTiming = true
        start(12)
        assert.is_nil(S.LearnedRemaining(spec, pack, now))
        finish(12, 1, 120)
        local summary = S.History(spec, pack, 12, 1)
        assert.equal(2, summary.count)
        assert.equal(110, summary.seconds)
        assert.equal(50, summary.drain)
        assert.equal(20, summary.error)
        assert.is_nil(summary.name)
        start(12)
        assert.equal(100, S.LearnedRemaining(spec, pack, now + 10))
        assert.is_nil(S.LearnedRemaining(spec, "Other", now + 10))
        assert.is_nil(S.LearnedRemaining(spec, pack, now + 112))
        db.learnTiming = false
        assert.is_nil(S.LearnedRemaining(spec, pack, now + 10))
        finish(12, 1, 90)
        assert.equal(100, S.History(spec, pack, 12, 1).seconds)
        H.Rekili.State.set_bonus.manaflare_regalia_5pc = 1
        assert.equal(0, S.History(spec, pack, 12, 1).count)
    end)

    it("previews potions for a mage without Arcane Power and ignores restricted spell knowledge", function()
        F.C_SpellBook.IsSpellKnown = function()
            return false
        end
        assert.is_nil(S.PowerCooldown(spec))
        local f = S.OpenStrategy()
        assert.is_false(f.gear:IsShown())
        assert.equal(2, f.windows)
        F.C_SpellBook.IsSpellKnown = function()
            return secret
        end
        assert.is_nil(S.PowerCooldown(spec))
    end)

    it("counts the early Survival weave potion against the same deadline as the HUD", function()
        H.ns.Trackers.Current = function()
            return H.ns.Trackers.byKey["HUNTER:survival"]
        end
        for _, name in ipairs(S.rotations["HUNTER:survival"]) do
            H.Rekili.Engine.Output.status.packName = name
            local f = S.OpenStrategy()
            f.seconds = 140
            f.back:GetScript("OnClick")(f.back)
            assert.equals(125, f.seconds)
            assert.equals(name == "Survival (wowsims.com)" and 2 or 1, f.potions, name)
        end
    end)

    it("allows healer policies without a rotation but excludes unknown damage packs", function()
        db.learnTiming = true
        H.Rekili.Engine.Output.status.packName = nil
        kill(12, 100)
        kill(12, 120)
        start(12)
        assert.is_nil(S.LearnedRemaining(spec, nil, now + 10))
        finish(12, 0, 40)
        local holy = H.ns.Trackers.byKey["PRIEST:holy"]
        H.ns.Trackers.Current = function()
            return holy
        end
        kill(12, 120)
        kill(12, 140)
        start(12)
        assert.equal(120, S.LearnedRemaining(holy, nil, now + 10))
        assert.is_nil(S.LearnedRemaining(spec, nil, now + 10))
    end)

    it("drops partial or restricted pulls and stops on log clear or disable", function()
        kill(secret, 120)
        kill(5, 120, secret)
        assert.equal(0, S.History(spec, pack, 5, 1).count)
        kill(5, 120)
        start(5)
        H.ns.RotationLog.Command("clear")
        finish(5, 1, 90)
        assert.equal(0, #log.strategies)
        H.ns.RotationLog.Command("off")
        kill(5, 120)
        assert.equal(0, #log.strategies)
        H.ns.RotationLog.Command("on")
        for i = 1, 70 do
            kill(i, 60)
        end
        assert.equal(64, #log.strategies)
        assert.equal(7, log.strategies[1].id)
    end)

    it("opens a what-if view without changing gear, the rotation, or live estimates", function()
        kill(12, 150)
        local f = S.OpenStrategy()
        assert.equal(150, f.seconds)
        assert.equal(1, f.windows)
        assert.equal(2, f.potions)
        f.gear:GetScript("OnClick")(f.gear)
        assert.equal(2, f.windows)
        assert.equal(2, f.potions)
        f.back:GetScript("OnClick")(f.back)
        assert.equal(135, f.seconds)
        assert.equal(2, f.windows)
        f.back:GetScript("OnClick")(f.back)
        assert.equal(1, f.windows)
        assert.equal(1, f.potions)
        assert.is_false(f.potionBars[2]:IsShown())
        assert.equal(180, H.Rekili.Engine.Registry.Abilities().arcane_power.cooldown)
        assert.equal(pack, H.Rekili.Engine.Output.status.packName)
        assert.is_falsy(db.learnTiming)
        f.learn:GetScript("OnClick")(f.learn)
        assert.is_true(db.learnTiming)
        assert.equal(1, #log.strategies)
        F.InCombatLockdown = function()
            return true
        end
        assert.is_nil(S.OpenStrategy())
    end)
end)
