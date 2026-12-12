A_Admin.SetManualClock(GetTime())
A_Admin.SetPlayerLevel(60)

local function advanceFrames(count)
    for _ = 1, count do
        A_Admin.AdvanceTime(0.05)
    end
end

local function withMage(packName, spells, scenario)
    local pack = assert(rawget(Hekili.DB.profile.packs, packName), packName)
    local spec = Hekili.DB.profile.specs[pack.spec]
    local originalAOE = spec.aoe
    local originalMode = Hekili:GetToggleState("mode")
    local recommendation, recommendationList
    local function onRecommendation(_, payload)
        recommendation, recommendationList = payload[1].actionID, payload[1].listName
    end
    assertTrue(Hekili:RegisterRecommendationListener(onRecommendation, "Primary"))

    local function expect(spellID, action, list)
        advanceFrames(10)
        assertEquals(spellID, recommendation)
        if list then
            assertEquals(list, recommendationList)
        end
        local button = HekiliDisplayPrimary.Buttons[1]
        assertTrue(button:IsVisible())
        assertEquals(action, button.lastAction)
    end

    local ok, err = pcall(function()
        assertTrue(Hekili:ActivatePack(pack.spec, packName))
        for _, spellID in ipairs(spells) do
            A_Admin.LearnSpell(spellID)
        end
        A_Admin.FireEvent("SPELLS_CHANGED")
        A_Admin.SetPlayerPower(5000, 5000, 0)
        A_Admin.SetTarget("Training Dummy", 60, 1, true)
        -- Wait through Hekili's five-second combat resume window between pulls.
        A_Admin.AdvanceTime(6)
        advanceFrames(8)
        assertEquals(packName, Hekili.Engine.Output.status.packName)
        assertEquals(false, Hekili.Engine.Output.status.combat)
        scenario(expect, spec)
    end)

    Hekili:UnregisterRecommendationListener(onRecommendation)
    A_Admin.SetInCombat(false)
    A_Admin.SetMoving(false)
    A_Admin.FireEvent("PLAYER_STOPPED_MOVING")
    A_Admin.ClearBuffs()
    A_Admin.ClearTarget()
    spec.aoe = originalAOE
    if Hekili:GetToggleState("mode") ~= originalMode then
        Hekili:FireToggle("mode", originalMode)
    end
    for _, spellID in ipairs(spells) do
        A_Admin.UnlearnSpell(spellID)
    end
    A_Admin.FireEvent("SPELLS_CHANGED")
    assert(ok, err)
end

local function pull()
    A_Admin.SetInCombat(true)
    advanceFrames(8)
    assertTrue(Hekili.Engine.Output.status.combat)
end

local function withRotation(packName, spells, scenario)
    withMage(packName, spells, function(expect)
        pull()
        scenario(expect)
    end)
end

test("Fire opens with Fireball before the pull", function()
    withMage("Jasnah Fireball/Arcane 16/32/3", { 133 }, function(expect)
        expect(133, "fireball", "precombat")
        pull()
        expect(133, "fireball", "default")
    end)
end)

test("Pure Arcane opens with Arcane Blast before the pull", function()
    withMage("Jasnah Pure Arcane 38/10/3", { 400574 }, function(expect)
        expect(400574, "arcane_blast", "precombat")
        pull()
        expect(400574, "arcane_blast", "default")
    end)
end)

test("Arcane/Pyroblast opens with Arcane Blast on one target or Flamestrike on three targets", function()
    withMage("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 2120 }, function(expect, spec)
        Hekili:FireToggle("mode", "single")
        expect(400574, "arcane_blast", "precombat")
        spec.aoe = 3
        Hekili:FireToggle("mode", "aoe")
        expect(2120, "flamestrike", "precombat")
    end)
end)

test("Frost prepares Ice Barrier and opens with Frostbolt", function()
    withMage("Jasnah Frost 18/0/33", { 11426, 116 }, function(expect)
        expect(11426, "ice_barrier", "precombat")
        A_Admin.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-IceBarrier", 11426)
        A_Admin.AddBuff(11426, "Ice Barrier", 135988, 60, 1)
        A_Admin.AddBuff(1326891, "Frigid Power", 135988, 60, 1)
        expect(116, "frostbolt", "precombat")
        pull()
        expect(116, "frostbolt", "default")
    end)
end)

test("Fire recommends Pyroblast at three Heating Up stacks", function()
    withRotation("Jasnah Fireball/Arcane 16/32/3", { 133, 11366 }, function(expect)
        expect(133, "fireball")
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 2)
        expect(133, "fireball")
        A_Admin.RemoveBuff(400625)
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 3)
        expect(11366, "pyroblast")
        A_Admin.RemoveBuff(400625)
        expect(133, "fireball")
    end)
end)

test("Arcane uses Missile Barrage and spends four Arcane Blast stacks on Arcane Wrath", function()
    withRotation("Jasnah Pure Arcane 38/10/3", { 400574, 5143, 1326079 }, function(expect)
        expect(400574, "arcane_blast")
        A_Admin.AddBuff(400589, "Missile Barrage", 136096, 15, 1)
        expect(5143, "arcane_missiles")
        A_Admin.RemoveBuff(400589)
        A_Admin.AddBuff(400573, "Arcane Blast", 135735, 18, 3)
        expect(400574, "arcane_blast")
        A_Admin.RemoveBuff(400573)
        A_Admin.AddBuff(400573, "Arcane Blast", 135735, 18, 4)
        expect(1326079, "arcane_wrath")
    end)
end)

test("Frost switches from Frostbolt to Ice Lance while moving with Fingers of Frost", function()
    withRotation("Jasnah Frost 18/0/33", { 116, 1312002 }, function(expect)
        expect(116, "frostbolt")
        A_Admin.AddBuff(400669, "Fingers of Frost", 236227, 15, 1)
        expect(116, "frostbolt")
        A_Admin.SetMoving(true)
        A_Admin.FireEvent("PLAYER_STARTED_MOVING")
        expect(1312002, "ice_lance")
        A_Admin.SetMoving(false)
        A_Admin.FireEvent("PLAYER_STOPPED_MOVING")
        expect(116, "frostbolt")
    end)
end)
