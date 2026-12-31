A_Admin.SetManualClock(GetTime())
A_Admin.SetPlayerLevel(60)

test("Jasnah defaults to Frontier priorities and the existing display", function()
    assertTrue(_G.RekiliJasnahDB.frontier)
    assertTrue(_G.RekiliJasnahDB.nearest)
    assertEquals(nil, _G.RekiliJasnahDB.display.enabled)
    assertEquals(nil, _G.RekiliMageHUD)
end)

test("Jasnah Mage conditions compile and run in the rotation environment", function()
    local checked = 0
    for id, script in pairs(Rekili.Scripts.DB) do
        if id:match("^Jasnah ") then
            local problem = script.Error or script.RecheckError
            if problem then
                error(id .. " failed to load: " .. problem)
            end
            if script.Conditions then
                checked = checked + 1
            end
        end
    end
    assertTrue(checked > 0)
end)

local function advanceFrames(count)
    for _ = 1, count do
        A_Admin.AdvanceTime(0.05)
    end
end

local function withMage(packName, spells, scenario)
    local pack = assert(rawget(Rekili.DB.profile.packs, packName), packName)
    local spec = Rekili.DB.profile.specs[pack.spec]
    local originalAOE = spec.aoe
    local originalMode = Rekili:GetToggleState("mode")
    local recommendation, recommendationList
    local function onRecommendation(_, payload)
        recommendation, recommendationList = payload[1].actionID, payload[1].listName
    end
    assertTrue(Rekili:RegisterRecommendationListener(onRecommendation, "Primary"))

    local function expect(spellID, action, list, afterVersion)
        advanceFrames(10)
        if afterVersion then
            assertTrue(
                Rekili.Engine.Output.Primary.version > afterVersion,
                "no new Primary recommendation after mode switch"
            )
        end
        assertEquals(spellID, recommendation)
        if list then
            assertEquals(list, recommendationList)
        end
        local button = RekiliDisplayPrimary.Buttons[1]
        assertTrue(button:IsVisible())
        assertEquals(action, button.lastAction)
    end

    -- These scenarios exercise the explicitly selected standard priorities.
    local frontier = _G.RekiliJasnahDB.frontier
    local ok, err = pcall(function()
        if frontier then
            Rekili:CmdLine("mage frontier off")
        end
        Rekili:TestSelectPack(packName)
        for _, spellID in ipairs(spells) do
            A_Admin.LearnSpell(spellID)
        end
        A_Admin.FireEvent("SPELLS_CHANGED")
        Rekili:TestSettleSpec()
        A_Admin.SetPlayerPower(5000, 5000, 0)
        A_Admin.SetTarget("Training Dummy", 60, 1, true)
        -- Wait through Rekili's five-second combat resume window between pulls.
        A_Admin.AdvanceTime(6)
        advanceFrames(8)
        assertEquals(packName, Rekili.Engine.Output.status.packName)
        assertEquals(false, Rekili.Engine.Output.status.combat)
        scenario(expect, spec)
    end)

    Rekili:UnregisterRecommendationListener(onRecommendation)
    A_Admin.SetInCombat(false)
    A_Admin.StopChannel()
    A_Admin.SetMoving(false)
    A_Admin.FireEvent("PLAYER_STOPPED_MOVING")
    A_Admin.ClearBuffs()
    A_Admin.ClearTarget()
    spec.aoe = originalAOE
    if Rekili:GetToggleState("mode") ~= originalMode then
        Rekili:FireToggle("mode", originalMode)
    end
    for _, spellID in ipairs(spells) do
        A_Admin.SetSpellCooldown(spellID, 0)
        A_Admin.UnlearnSpell(spellID)
    end
    A_Admin.FireEvent("SPELLS_CHANGED")
    if frontier then
        Rekili:CmdLine("mage frontier on")
    end
    assert(ok, err)
end

local function pull()
    A_Admin.SetInCombat(true)
    advanceFrames(8)
    assertTrue(Rekili.Engine.Output.status.combat)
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

test("the visible rank and cast request reach the character journal before a proc changes the button", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 133, 10151 }, function(expect)
        local log = assert(RekiliRotationLog)
        local start = log.seq
        A_Admin.AddBuff(400573, "Arcane Blast", 135735, 18, 4)
        expect(133, "fireball_rank1")
        A_Admin.FireEvent("UNIT_SPELLCAST_SENT", "player", "Dummy", "Cast-Journal", 133)
        A_Admin.AddDebuff(1293537, "Power Overwhelming", 136048, 20, 1)
        expect(400574, "arcane_blast")
        A_Admin.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Journal", 133)
        local events = {}
        for i = start + 1, log.seq do
            local line = log.rows[(i - 1) % 24000 + 1]
            assertEquals(nil, line:find("Cast-Journal", 1, true))
            if line:find("|SHOW|Primary||133|fireball_rank1|30|", 1, true) then
                events.rank = i
            elseif line:find("|SENT||%d+|133|") then
                events.sent = i
            elseif line:find("|SHOW|Primary||400574|arcane_blast|0|", 1, true) then
                events.proc = i
            elseif line:find("|SUCCESS||%d+|133|") then
                events.success = i
            end
        end
        assertTrue(events.rank < events.sent and events.sent < events.proc and events.proc < events.success)
    end)
end)

test("Arcane/Pyroblast falls back to Blast without Arcane Wrath", function()
    withMage("Jasnah Arcane/Pyroblast 32/16/3", { 400574 }, function(expect)
        expect(400574, "arcane_blast", "precombat")
    end)
end)

test("Arcane/Pyroblast precasts Wrath on one target or Flamestrike on three targets", function()
    withMage("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 1326079, 2120 }, function(expect, spec)
        Rekili:FireToggle("mode", "single")
        expect(1326079, "arcane_wrath", "precombat")
        spec.aoe = 3
        Rekili:FireToggle("mode", "aoe")
        expect(2120, "flamestrike", "precombat")
    end)
end)

test("Frontier keeps a single-target queue in AoE display mode and waits for nearby nameplates", function()
    local name = "Jasnah Arcane/Pyroblast 32/16/3"
    withMage(name, { 400574, 1326079, 2120, 1449, 2136 }, function(expect, spec)
        expect(1326079, "arcane_wrath", "precombat")
        Rekili:CmdLine("mage frontier on")
        Rekili:TestSettleSpec()
        Rekili:TestSelectPack(name)
        Rekili:TestSettleSpec()
        spec.aoe = 4
        Rekili:FireToggle("mode", "aoe")
        assertTrue(Rekili.JasnahFrontier())
        assertEquals("aoe", Rekili:GetToggleState("mode"))
        -- Rebuilding the spec cancels an in-flight prediction. Request a fresh
        -- pass and check the publication, not the pre-switch listener value.
        local out = Rekili.Engine.Output.Primary
        local before = out.version
        Rekili:ForceUpdate("MAGE_SETTINGS", true)
        expect(400574, "arcane_blast", "frontier", before)
        for i = 1, out.count do
            assertEquals("frontier", out.recs[i].listName)
            assertTrue(out.recs[i].actionName ~= "arcane_explosion" and out.recs[i].actionName ~= "flamestrike")
        end
        local sign = assert(_G.RekiliMageHints, "no contextual cues").aoe
        assertEquals("AoE", sign.word:GetText())
        assertEquals(false, sign:IsShown())
        assertEquals(nil, Rekili:JasnahVisibleAoE())
    end)
end)

test("The compact HUD shows the actual second spell beside the glowing current press", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 1326079, 12043, 11366, 2136 }, function(expect)
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 3)
        A_Admin.AddBuff(400573, "Arcane Blast", 135735, 18, 3)
        A_Admin.SetSpellCooldown(2136, 8)
        expect(11366, "pyroblast")
        local panel = RekiliDisplayPrimary.styleFrames.trackers
        local out = Rekili.Engine.Output.Primary
        assertTrue(out.count >= 2)
        assertTrue(panel.main.light:IsShown())
        assertTrue(panel.next:IsVisible())
        assertEquals(nil, panel.next.caption)
        assertEquals(out.recs[2].iconOverride or out.recs[2].texture, panel.next.Image)
        assertEquals(false, panel.next.light:IsShown())
        assertTrue(panel.main:GetRight() < panel.next:GetLeft())
        assertTrue(panel.next:GetRight() < panel.rail:GetLeft())
        assertTrue(panel:GetWidth() < 400 and panel:GetHeight() < 154)
        assertEquals(3, panel.crystals.count)
        assertTrue(panel.crystals.gems[3].tint:IsVisible())
        assertEquals(false, panel.crystals.gems[4].tint:IsShown())
        A_Admin.RemoveBuff(400573)
        advanceFrames(6)
        assertEquals(0, panel.crystals.count)
    end)
end)

test("HUD icons show tooltips in combat and let clicks through", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 1326079, 12043, 11366, 2136 }, function()
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 3)
        A_Admin.SetSpellCooldown(2136, 8)
        advanceFrames(10)
        local panel = RekiliDisplayPrimary.styleFrames.trackers
        for _, icon in ipairs({ panel.main, panel.next, panel.orbs[1], panel.timers[1], panel.resource }) do
            assertTrue(icon:IsVisible() and icon:IsMouseMotionEnabled())
            assertEquals(false, icon:IsMouseClickEnabled())
            icon:GetScript("OnEnter")(icon)
            assertEquals(icon, GameTooltip:GetOwner())
            assertTrue(GameTooltip:IsVisible() and GameTooltip:NumLines() > 0)
            if icon == panel.orbs[1] then
                assertTrue(GameTooltip:NumLines() > 1)
                assertTrue(_G.GameTooltipTextLeft2:GetText():find("25%%") ~= nil)
            end
            icon:GetScript("OnLeave")(icon)
            assertEquals(false, GameTooltip:IsVisible())
        end
    end)
end)

test("Classic and Timeline use Blizzard tooltips without taking clicks", function()
    withMage("Jasnah Pure Arcane 38/10/3", { 400574 }, function()
        local conf = Rekili.DB.profile.displays.Primary
        local style, fallback = conf.style, conf.timeline.nowFallback
        Rekili:CmdLine("trackers off")
        local ok, err = pcall(function()
            for _, layout in ipairs({ "classic", "timeline" }) do
                conf.style, conf.timeline.nowFallback = layout, "press"
                Rekili:BuildUI()
                advanceFrames(10)
                local button = RekiliDisplayPrimary.Buttons[1]
                assertTrue(button:IsVisible() and button:IsMouseMotionEnabled())
                assertEquals(false, button:IsMouseClickEnabled())
                button:GetScript("OnEnter")(button)
                assertEquals(button, GameTooltip:GetOwner())
                assertTrue(GameTooltip:IsVisible() and GameTooltip:NumLines() > 0)
                button:GetScript("OnLeave")(button)
                assertEquals(false, GameTooltip:IsVisible())
            end
        end)
        conf.style, conf.timeline.nowFallback = style, fallback
        Rekili:CmdLine("trackers on")
        assert(ok, err)
    end)
end)

test("Arcane/Pyroblast spends Presence of Mind on Wrath even with a Pyroblast proc", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 1326079, 12043, 11366, 2136 }, function(expect)
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 3)
        expect(11366, "pyroblast")
        local panel = RekiliDisplayPrimary.styleFrames.trackers
        assertEquals(1, #RekiliDisplayPrimary.Buttons)
        assertTrue(panel.cells[3].visible)
        assertTrue(panel.main.light:IsShown())
        A_Admin.AddBuff(12043, "Presence of Mind", 136031, 15, 1)
        expect(1326079, "arcane_wrath")
        assertTrue(panel.cells[3].visible)
        assertEquals(false, panel.main.light:IsShown())
    end)
end)

test("The active proc highlights the Blizzard action slot in combat and releases it on a different press", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 1326079, 12043, 11366, 2136 }, function(expect)
        local button = assert(_G.ActionButton1)
        local slot = assert(button.action)
        A_Admin.SetActionSlot(slot, 11366)
        A_Admin.FireEvent("ACTIONBAR_SLOT_CHANGED", slot)
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 3)
        expect(11366, "pyroblast")
        local light
        for _, child in ipairs({ button:GetChildren() }) do
            light = child._ProcGlowRekiliTrackerSpend or light
        end
        assertTrue(light and light:IsVisible())
        A_Admin.AddBuff(12043, "Presence of Mind", 136031, 15, 1)
        expect(1326079, "arcane_wrath")
        assertEquals(false, light:IsShown())
        A_Admin.SetActionSlot(slot, 0)
        A_Admin.FireEvent("ACTIONBAR_SLOT_CHANGED", slot)
    end)
end)

test("Arcane/Pyroblast follows the live Arcane Blast buff and its debuff mirror once", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 1326079, 12043 }, function(expect)
        local panel = RekiliDisplayPrimary.styleFrames.trackers
        A_Admin.AddBuff(1337226, "Arcane Blast", 135735, 18, 3)
        A_Admin.AddDebuff(400573, "Arcane Blast", 135735, 18, 3)
        expect(400574, "arcane_blast")
        assertEquals(3, panel.crystals.count)
        A_Admin.RemoveBuff(1337226)
        A_Admin.AddBuff(1337226, "Arcane Blast", 135735, 16, 4)
        expect(12043, "presence_of_mind")
        assertEquals(4, panel.crystals.count)
        A_Admin.RemoveBuff(1337226)
        expect(400574, "arcane_blast")
        assertEquals(3, panel.crystals.count)
        A_Admin.RemoveBuff(400573)
        A_Admin.AddBuff(1337226, "Arcane Blast", 135735, 14, 4)
        A_Admin.SetSpellCooldown(12043, 180)
        expect(1326079, "arcane_wrath")
        assertEquals(4, panel.crystals.count)
        A_Admin.RemoveBuff(1337226)
        expect(400574, "arcane_blast")
        assertEquals(0, panel.crystals.count)
    end)
end)

test("Arcane/Pyroblast can burn at 40 percent mana late in the fight", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 1326079, 12042 }, function(expect)
        A_Admin.AdvanceTime(15)
        A_Admin.AddBuff(400573, "Arcane Blast", 135735, 18, 4)
        expect(12042, "arcane_power")
        A_Admin.SetSpellCooldown(12042, 180)
        A_Admin.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-ArcanePower", 12042)
        A_Admin.RemoveBuff(400573)
        A_Admin.SetPlayerPower(3123, 7728, 0)
        expect(400574, "arcane_blast")
        A_Admin.AdvanceTime(166)
        expect(400574, "arcane_blast")
        A_Admin.AdvanceTime(14)
        expect(12042, "arcane_power")
    end)
end)

test("Arcane/Pyroblast fills with Blast while Well of Sorrow grants free casts", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 133, 10151 }, function(expect)
        A_Admin.AddBuff(400573, "Arcane Blast", 135735, 18, 4)
        A_Admin.SetPlayerPower(50, 7293, 0)
        expect(133, "fireball_rank1")
        A_Admin.AddDebuff(1293537, "Power Overwhelming", 136048, 20, 1)
        expect(400574, "arcane_blast")
        assertEquals(0, Rekili.Engine.Output.Primary.recs[1].cost)
        A_Admin.RemoveBuff(1293537)
        expect(133, "fireball_rank1")
    end)
end)

test("Arcane/Pyroblast holds the missile cue through the last 58 ms and hides it on stop", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 10212 }, function()
        local cue = assert(_G.RekiliJasnahMissileCue)
        A_Admin.StartChannel(10212, "Arcane Missiles", "Interface\\Icons\\Spell_Nature_StarFall", 2.5)
        A_Admin.AdvanceTime(2.442)
        assertTrue(cue:IsVisible())
        assertEquals(RekiliDisplayPrimary, cue:GetParent())
        A_Admin.AdvanceTime(0.06)
        assertEquals(false, cue:IsShown())
        A_Admin.SetInCombat(false)
        local original, review = Rekili.Print
        function Rekili:Print(message)
            review = message
        end
        local ok, err = pcall(_G.SlashCmdList.ACECONSOLE_JASNAH)
        Rekili.Print = original
        assert(ok, err)
        assertTrue(review:find("channels — 1", 1, true) ~= nil)
    end)
end)

test("Arcane/Pyroblast reviews bosses out of combat, expands and recalls the real pull after a demo", function()
    withMage("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 10212, 12042 }, function()
        A_Admin.FireEvent("ENCOUNTER_START", 99, "Tangleclaw", 1, 10)
        pull()
        A_Admin.AdvanceTime(16)
        A_Admin.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Review-AP", 12042)
        A_Admin.AdvanceTime(204)
        A_Admin.FireEvent("ENCOUNTER_END", 99, "Tangleclaw", 1, 10, 1)
        advanceFrames(30)
        assertTrue(not _G.RekiliJasnahBossReview or not _G.RekiliJasnahBossReview:IsShown())
        A_Admin.SetInCombat(false)
        advanceFrames(40)
        local panel = assert(_G.RekiliJasnahBossReview)
        local function hasLabel(text)
            for _, region in ipairs({ panel:GetRegions() }) do
                if region:GetObjectType() == "FontString" and region:IsShown() and region:GetText() == text then
                    return true
                end
            end
            return false
        end
        assertTrue(panel:IsVisible())
        assertTrue(hasLabel("Tangleclaw"))
        assertTrue(hasLabel("0:16"))
        assertTrue(hasLabel("— DPS"))
        A_Admin.AdvanceTime(23)
        assertEquals(false, panel:IsShown())
        _G.SlashCmdList.ACECONSOLE_JASNAH("boss")
        assertTrue(panel:IsVisible())
        local compact = panel:GetHeight()
        local close, details = panel.close, panel.details
        assertTrue(panel.plan:IsVisible())
        details:Click()
        assertTrue(panel:GetHeight() > compact)
        A_Admin.AdvanceTime(23)
        assertTrue(panel:IsVisible())
        details:Click()
        assertEquals(compact, panel:GetHeight())
        close:Click()
        assertEquals(false, panel:IsShown())
        _G.SlashCmdList.ACECONSOLE_JASNAH("demo")
        assertTrue(panel:IsVisible())
        assertEquals(false, panel.plan:IsShown())
        assertTrue(hasLabel("456 DPS"))
        assertTrue(hasLabel("3:16"))
        _G.SlashCmdList.ACECONSOLE_JASNAH("boss")
        assertTrue(hasLabel("Tangleclaw"))
        assertTrue(hasLabel("— DPS"))
        A_Admin.SetInCombat(true)
        assertEquals(false, panel:IsShown())
    end)
end)

test("Arcane Blast review links the longest run to its first cast", function()
    withMage("Jasnah Arcane/Pyroblast 32/16/3", { 400574 }, function()
        pull()
        for i = 1, 9 do
            local guid = "Cast-Run-" .. i
            A_Admin.FireEvent("UNIT_SPELLCAST_SENT", "player", "Dummy", guid, 400574)
            A_Admin.AdvanceTime(1.5)
            A_Admin.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", guid, 400574)
        end
        A_Admin.SetInCombat(false)
        advanceFrames(6)
        Rekili:CmdLine("review")
        local panel = assert(_G.RekiliFightReview)
        panel.classButton:Click()
        local runs = panel.classPanel.arcane
        assertTrue(runs:IsVisible())
        assertTrue(runs.stats:GetText():find("longest run 9", 1, true) ~= nil)
        assertTrue(runs.advice:GetText():find("4–6", 1, true) ~= nil)
        runs.link:Click()
        assertTrue(panel.report:IsVisible())
        assertEquals(1, panel.index)
        panel:Hide()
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
        local panel = RekiliDisplayPrimary.styleFrames.trackers
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 2)
        advanceFrames(1)
        assertEquals(2, panel.crystals.count)
        expect(133, "fireball")
        A_Admin.RemoveBuff(400625)
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 3)
        expect(11366, "pyroblast")
        assertEquals(3, panel.crystals.count)
        assertTrue(panel.main.light:IsShown())
        A_Admin.RemoveBuff(400625)
        advanceFrames(1)
        assertEquals(0, panel.crystals.count)
        assertEquals(false, panel.main.light:IsShown())
        expect(133, "fireball")
    end)
end)

test("Arcane/Pyroblast handles overlapping procs and only spends Clearcasting without Barrage", function()
    withRotation("Jasnah Arcane/Pyroblast 32/16/3", { 400574, 5143, 11366 }, function(expect)
        local panel = RekiliDisplayPrimary.styleFrames.trackers
        local barrage, heat, free = panel.cells[2], panel.cells[3], panel.cells[4]
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 2)
        A_Admin.AddBuff(400589, "Missile Barrage", 136096, 15, 1)
        A_Admin.AddBuff(12536, "Clearcasting", 136170, 15, 1)
        A_Admin.AddBuff(1248808, "Revelation", 135932, 15, 1)
        expect(5143, "arcane_missiles")
        assertTrue(barrage.visible and barrage.spend and free.visible)
        assertEquals(false, free.spend)
        assertEquals(2, heat.amount)
        assertEquals(false, heat.spend)
        assertTrue(panel.cells[9].visible)
        A_Admin.RemoveBuff(400589)
        A_Admin.RemoveBuff(1248808)
        expect(400574, "arcane_blast")
        assertTrue(free.visible and free.spend)
        assertEquals(false, barrage.visible)
        assertEquals(false, panel.cells[9].visible)
        A_Admin.RemoveBuff(400625)
        A_Admin.AddBuff(400625, "Heating Up", 135824, 20, 3)
        expect(11366, "pyroblast")
        assertTrue(heat.spend and free.spend)
        A_Admin.RemoveBuff(12536)
        A_Admin.RemoveBuff(400625)
        expect(400574, "arcane_blast")
        assertEquals(false, heat.visible)
        assertEquals(false, free.visible)
        assertEquals(false, panel.main.light:IsShown())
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
        local panel = RekiliDisplayPrimary.styleFrames.trackers
        assertEquals(1, panel.crystals.count)
        A_Admin.SetMoving(true)
        A_Admin.FireEvent("PLAYER_STARTED_MOVING")
        expect(1312002, "ice_lance")
        A_Admin.SetMoving(false)
        A_Admin.FireEvent("PLAYER_STOPPED_MOVING")
        expect(116, "frostbolt")
        A_Admin.RemoveBuff(400669)
        A_Admin.AddBuff(400670, "Fingers of Frost", 236227, 15, 2)
        advanceFrames(1)
        assertEquals(2, panel.crystals.count)
        A_Admin.RemoveBuff(400670)
        advanceFrames(1)
        assertEquals(0, panel.crystals.count)
    end)
end)
