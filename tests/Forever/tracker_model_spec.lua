local headless = require("Game.harness.headless")
local mage = require("Forever.helpers.mage_world")

describe("class tracker profiles", function()
    local H, T, arc, fire, db
    before_each(function()
        H = headless.new({ character = mage.Frost.character() })
        assert.are.same({}, H.loadErrors)
        T = H.ns.Trackers
        arc, fire = T.byKey["MAGE:arcane"], T.byKey["MAGE:fire"]
        db = H.Rekili.DB.profile.trackers
    end)

    it("only highlights the Mage proc the current spell will actually consume", function()
        local barrage, heat, free = arc.effects[2], arc.effects[3], arc.effects[4]
        local buffs = H.ctl.auras.player.HELPFUL
        local now = H.ctl.now + 1
        H.ctl.now = now
        buffs[1] = { spellId = 400589, expirationTime = now + 15, applications = 0 }
        buffs[2] = { spellId = 12043, expirationTime = 0, applications = 0 }
        H.Fire("UNIT_AURA", "player")
        assert.is_true(T.Spend(barrage, true, "arcane_missiles", now))
        assert.is_false(T.Spend(free, true, "arcane_missiles", now))
        assert.is_true(T.Spend(free, true, "fire_blast", now))
        assert.is_false(T.Spend(heat, true, "pyroblast", now))
        buffs[1], buffs[2] = nil, nil
        H.Fire("UNIT_AURA", "player")
        assert.is_true(T.Spend(heat, true, "pyroblast", now))
        for _, name in ipairs({
            "arcane_missiles",
            "blizzard",
            "frost_nova",
            "flamestrike",
            "blast_wave",
            "frost_blast",
        }) do
            assert.is_true(T.Spend(free, true, name, now), name)
        end
        assert.is_false(T.Spend(free, true, "ice_barrier", now))
    end)

    it("signals spending only on a matching current press, including a secondary spender", function()
        local e = arc.effects[2]
        assert.is_false(T.Spend(e, true, "arcane_blast"))
        assert.is_false(T.Spend(e, nil, "arcane_missiles"))
        assert.is_false(T.Spend(e, true, nil))
        assert.is_true(T.Spend(e, true, "arcane_missiles"))
        assert.is_true(T.Spend({ also = { fire_blast = true } }, true, "fire_blast"))
        assert.is_false(T.Spend(arc.effects[1], true, nil))
    end)

    it("keeps all enabled filters conjunctive and never guesses a missing measurement", function()
        local cfg = { stacks = 2, seconds = 5, target = "enemy" }
        assert.is_true(T.Visible(cfg, true, 2, 5, "enemy"))
        assert.is_false(T.Visible(cfg, true, 1, 4, "enemy"))
        assert.is_false(T.Visible(cfg, true, 4, nil, "enemy"))
        assert.is_false(T.Visible(cfg, true, nil, 2, "enemy"))
        assert.is_false(T.Visible(cfg, true, 3, 4, "ally"))
        assert.is_false(T.Visible(cfg, nil, 3, 4, "enemy"))
        assert.is_true(T.Visible({}, true, 1, nil))
        assert.is_false(T.Visible({ hidden = true }, true, 3, 1))
    end)

    it("validates custom IDs, handles distinct sources and removes only the chosen row", function()
        local p = T.Settings(db, arc)
        assert.is_nil(T.Add(p, arc, 0, "buff"))
        assert.is_nil(T.Add(p, arc, 0.5, "buff"))
        assert.is_nil(T.Add(p, arc, 123, "script"))
        assert.is_nil(T.Add(p, arc, 400589, "buff"))
        local e = assert(T.Add(p, arc, 321123, "buff"))
        assert.is_nil(T.Add(p, arc, 321123, "buff"))
        local d = assert(T.Add(p, arc, 321123, "debuff"))
        p.effects[e.key] = { size = 47 }
        T.Remove(p, e.key)
        assert.is_nil(p.effects[e.key])
        assert.are.equal(d, p.custom[1])
        assert.are.equal(1, #p.custom)
    end)

    it("does not copy overrides across different spells sharing a short name", function()
        local druid = T.byKey["DRUID:feral"]
        T.Settings(db, arc).effects.clearcasting = { hidden = true }
        T.Settings(db, druid).effects.clearcasting = { size = 55 }
        T.Copy(db, arc, druid)
        assert.same({ size = 55 }, T.Settings(db, druid).effects.clearcasting)
    end)

    it("copies a layout without aliasing, changing the spec or replacing the destination rotation", function()
        local a = T.Settings(db, arc)
        a.effects.heating_up = { color = { 0.2, 0.5, 1 }, urgent = 4 }
        local custom = assert(T.Add(a, arc, 321123, "buff"))
        local pack = H.Rekili.Engine.Output.status.packName
        T.Copy(db, arc, fire)
        local b = T.Settings(db, fire)
        b.effects.heating_up.color[1] = 0.7
        b.custom[1].id = 777
        assert.are.equal(0.2, a.effects.heating_up.color[1])
        assert.are.equal(321123, custom.id)
        assert.are.equal("MAGE:fire", fire.key)
        assert.are.equal(pack, H.Rekili.Engine.Output.status.packName)
        local arms, prot = T.byKey["WARRIOR:arms"], T.byKey["WARRIOR:protection"]
        T.Settings(db, arms).effects.sunder_armor = { size = 41 }
        T.Copy(db, arms, prot)
        assert.equals(41, T.Settings(db, prot).effects.sunder_armor.size)
        assert.is_nil(T.Settings(db, T.byKey["PALADIN:protection"]).effects.sunder_armor)
    end)
end)
