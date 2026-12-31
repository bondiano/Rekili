-- luacheck: read globals GetCVar
A_Admin.SetManualClock(GetTime())
A_Admin.SetPlayerLevel(60)

local PACK = "Shadow (Wowhead)"
local TARGET = "Training Dummy"
local SECOND_TARGET = "Second Training Dummy"
local FADE, PAIN, BLAST, PLAGUE, DEATH, EMBRACE, FLAY, FORM = 586, 589, 8092, 2944, 1309595, 15286, 15407, 15473
local SPELLS = { FADE, PAIN, BLAST, PLAGUE, DEATH, EMBRACE, FLAY, FORM }

-- Advance the quiet part of a cast in one step. Keep real 50 ms frames at
-- each observation point for the engine coroutine and the display refresh.
local function advance(seconds)
    if seconds > 0.4 then
        A_Admin.AdvanceTime(seconds - 0.4)
    end
    for _ = 1, 8 do
        A_Admin.AdvanceTime(0.05)
    end
end

local function withPriest(partySize, scenario, secondTarget)
    local pack = assert(rawget(Rekili.DB.profile.packs, PACK), PACK)
    local settings = Rekili.DB.profile.specs[pack.spec]
    local oldCycle, oldNameplates, oldDamageOnScreen = settings.cycle, settings.nameplates, settings.damageOnScreen
    local oldShowEnemies, oldShowAll = GetCVar("nameplateShowEnemies"), GetCVar("nameplateShowAll")
    local recommendation, readyAt, list, indicator
    local function onRecommendation(_, payload)
        local first = payload[1]
        recommendation, readyAt, list, indicator = first.actionID, first.exact_time, first.listName, first.indicator
    end

    local function expect(spellID, action, listName, expectedIndicator)
        advance(0.5)
        assertEquals(spellID, recommendation)
        if listName then
            assertEquals(listName, list)
        end
        assertEquals(expectedIndicator, indicator)
        local button = RekiliDisplayPrimary.Buttons[1]
        assertTrue(button:IsVisible())
        assertEquals(action, button.lastAction)
        assertEquals(expectedIndicator ~= nil, button.Icon:IsShown())
    end

    local function nextReadyAt()
        return recommendation and readyAt
    end

    assertTrue(Rekili:RegisterRecommendationListener(onRecommendation, "Primary"))
    local ok, err = pcall(function()
        Rekili:TestSelectPack(PACK)
        A_Admin.SetPartySize(partySize)
        for _, spell in ipairs(SPELLS) do
            A_Admin.LearnSpell(spell)
        end
        A_Admin.FireEvent("SPELLS_CHANGED")
        Rekili:TestSettleSpec()
        A_Admin.SetPlayerPower(5000, 5000, 0)
        A_Admin.SetPlayerHealth(5000, 5000)
        A_Admin.SetTarget(TARGET, 63, 1, true)
        if secondTarget then
            -- The simulator exposes the other enemy through a focus token.
            SetCVar("nameplateShowEnemies", "1")
            SetCVar("nameplateShowAll", "1")
            settings.cycle, settings.nameplates, settings.damageOnScreen = true, true, false
            Rekili:SettingsChanged()
            A_Admin.SetFocus(secondTarget, 63, 1, true)
        end
        A_Admin.AddBuff(FORM, "Shadowform", 136200, 0, 1)
        -- Leave the combat resume window.
        advance(6.4)
        assertEquals(PACK, Rekili.Engine.Output.status.packName)
        scenario(expect, nextReadyAt)
    end)

    Rekili:UnregisterRecommendationListener(onRecommendation)
    A_Admin.SetInCombat(false)
    A_Admin.StopCasting()
    A_Admin.StopChannel()
    A_Admin.SetGCD(0)
    A_Admin.ClearBuffs()
    A_Admin.ClearTarget()
    if secondTarget then
        A_Admin.ClearFocus()
        SetCVar("nameplateShowEnemies", oldShowEnemies)
        SetCVar("nameplateShowAll", oldShowAll)
        settings.cycle, settings.nameplates, settings.damageOnScreen = oldCycle, oldNameplates, oldDamageOnScreen
        Rekili:SettingsChanged()
    end
    A_Admin.SetPartySize(0)
    for _, spell in ipairs(SPELLS) do
        A_Admin.SetSpellCooldown(spell, 0)
        A_Admin.UnlearnSpell(spell)
    end
    A_Admin.FireEvent("SPELLS_CHANGED")
    assert(ok, err)
end

local function castSuccess(spell, guid, cooldown)
    if cooldown then
        A_Admin.SetSpellCooldown(spell, cooldown)
    end
    A_Admin.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spell)
end

local function castInstant(spell, cooldown)
    local guid = "Cast-Instant-" .. spell
    A_Admin.FireEvent("UNIT_SPELLCAST_SENT", "player", TARGET, guid, spell)
    A_Admin.SetGCD(1.5)
    castSuccess(spell, guid, cooldown)
    -- expect() advances the final half second of the GCD.
    advance(1)
end

local function castMindBlast(guid, pull)
    A_Admin.FireEvent("UNIT_SPELLCAST_SENT", "player", TARGET, guid, BLAST)
    A_Admin.SetGCD(1.5)
    A_Admin.SetCasting(BLAST, "Mind Blast", "Interface\\Icons\\Spell_Shadow_UnholyFrenzy", 1.5)
    A_Admin.FireEvent("UNIT_SPELLCAST_START", "player", guid, BLAST)
    advance(1.5)
    A_Admin.StopCasting()
    if pull then
        A_Admin.SetInCombat(true)
    end
    castSuccess(BLAST, guid, 8)
end

local function castFade(expect)
    expect(FADE, "fade_spell", "precombat")
    A_Admin.AddBuff(FADE, "Fade", 135994, 10, 1)
    castInstant(FADE, 30)
end

local function castThroughPain(expect)
    expect(BLAST, "mind_blast", "precombat")
    castMindBlast("Cast-Pull", true)

    expect(PAIN, "shadow_word_pain")
    assertTrue(Rekili.Engine.Output.status.combat)
    castInstant(PAIN)
end

local function castOpeningSpells(expect, nextReadyAt)
    castThroughPain(expect)
    expect(PLAGUE, "devouring_plague")
    castInstant(PLAGUE, 24)
    expect(DEATH, "shadow_word_death")
    castInstant(DEATH, 18)
    expect(EMBRACE, "vampiric_embrace")
    castInstant(EMBRACE, 30)
    expect(BLAST, "mind_blast")
    local wait = nextReadyAt() - GetTime()
    assertTrue(wait > 0)
    A_Admin.AdvanceTime(wait)
    castMindBlast("Cast-Second-Blast")
end

test("Shadow uses Fade before the pull in a party and then recommends Mind Blast", function()
    withPriest(1, function(expect)
        castFade(expect)
        expect(BLAST, "mind_blast", "precombat")
    end)
end)

test("Shadow follows the Wowhead single-target opener from the precast through Mind Flay", function()
    withPriest(0, function(expect, nextReadyAt)
        castOpeningSpells(expect, nextReadyAt)
        expect(FLAY, "mind_flay", "opener_finish")

        local channelEnd = GetTime() + 3
        A_Admin.SetGCD(1.5)
        A_Admin.StartChannel(FLAY, "Mind Flay", "Interface\\Icons\\Spell_Shadow_SiphonMana", 3)
        castSuccess(FLAY, "Cast-First-Flay")
        advance(1.5)
        local nextCast = nextReadyAt()
        assertTrue(nextCast == nil or nextCast >= channelEnd - 0.05)
        advance(1.55)
        expect(FLAY, "mind_flay", "default")
    end)
end)

test("Shadow waits for a measured lifetime before swapping at the end of the Wowhead opener", function()
    withPriest(1, function(expect, nextReadyAt)
        castFade(expect)
        castOpeningSpells(expect, nextReadyAt)
        assertEquals(2, (Rekili:GetNumTargets()))
        -- Focus gives a second enemy but no measured lifetime. The separate
        -- plate-tracking tests cover the estimate itself.
        expect(FLAY, "mind_flay")
        local live = Rekili.GetNumDurableAdds
        Rekili.GetNumDurableAdds = function(_, minimum)
            return minimum >= 6 and minimum <= 90 and 1 or 0
        end
        local ok, err = pcall(expect, PAIN, "shadow_word_pain", "opener_finish", "cycle")
        Rekili.GetNumDurableAdds = live
        assert(ok, err)

        A_Admin.ClearFocus()
        expect(FLAY, "mind_flay")
        assertEquals(1, (Rekili:GetNumTargets()))
    end, SECOND_TARGET)
end)

test("Shadow falls back after Pain when Devouring Plague is still on cooldown from the last pull", function()
    withPriest(0, function(expect)
        A_Admin.SetSpellCooldown(PLAGUE, 24)
        A_Admin.FireEvent("SPELL_UPDATE_COOLDOWN")
        castThroughPain(expect)
        expect(DEATH, "shadow_word_death", "default")
        castInstant(DEATH, 18)
        expect(FLAY, "mind_flay", "default")
    end)
end)

test("Shadow exits the opener if the Plague cooldown is reported after Pain", function()
    withPriest(0, function(expect)
        castThroughPain(expect)
        expect(PLAGUE, "devouring_plague")
        A_Admin.SetSpellCooldown(PLAGUE, 24)
        A_Admin.FireEvent("SPELL_UPDATE_COOLDOWN")
        expect(DEATH, "shadow_word_death", "default")
    end)
end)

test("Shadow keeps the opener when Devouring Plague becomes ready during Pain's GCD", function()
    withPriest(0, function(expect, nextReadyAt)
        -- Two seconds of setup and precast leave 1.5 seconds on Plague at the pull.
        A_Admin.SetSpellCooldown(PLAGUE, 3.5)
        A_Admin.FireEvent("SPELL_UPDATE_COOLDOWN")
        castOpeningSpells(expect, nextReadyAt)
        expect(FLAY, "mind_flay", "opener_finish")
    end)
end)
