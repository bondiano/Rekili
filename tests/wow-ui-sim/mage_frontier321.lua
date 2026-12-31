-- Dedicated first-install suite. Use the actual named windows, buttons and
-- saved choices in the archive, without exposing Practice internals to tests.
A_Admin.SetManualClock(GetTime())
A_Admin.SetPlayerLevel(60)

local function settings()
    return assert(
        _G.RekiliJasnahDB.frontier321,
        Rekili.JasnahFrontierError
            or (
                "Frontier did not initialize. Font: "
                .. type(_G.CreateFont)
                .. ", active: "
                .. tostring(Rekili:GetActivePack())
                .. ", Frontier: "
                .. tostring(_G.RekiliJasnahDB.frontier)
                .. ", panel: "
                .. tostring(_G.RekiliJasnahDB.frontierPanel)
            )
    )
end

local function find(frame, predicate)
    if not frame:IsVisible() then
        return
    end
    if predicate(frame) then
        return frame
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        local hit = find(child, predicate)
        if hit then
            return hit
        end
    end
end

local function click(window, label)
    local control = find(window, function(f)
        return f:GetObjectType() == "Button" and f.label and f.label:GetText() == label
    end)
    assert(control, "missing button: " .. label):Click()
end

local function textVisible(window, text)
    local containingFrame = find(window, function(f)
        for _, region in ipairs({ f:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:IsShown() then
                if (region:GetText() or ""):find(text, 1, true) then
                    return true
                end
            end
        end
    end)
    assert(containingFrame, "missing text: " .. text)
end

local function noDuplicateCues()
    assertTrue(Rekili.JasnahOwnsDisplay())
    Rekili:UpdateDisplayVisibility()
    assertTrue(RekiliDisplayPrimary.Active ~= true and not RekiliDisplayPrimary:IsShown())
    for _, name in ipairs({ "RekiliMageHints", "RekiliMagePlan", "RekiliTrainingRound" }) do
        assertTrue(not _G[name] or not _G[name]:IsVisible(), "unexpected second panel: " .. name)
    end
    assertTrue(not RekiliDisplayAOE or not RekiliDisplayAOE:IsShown())
end

local function practice()
    if _G.RekiliFM321Practice then
        _G.RekiliFM321Practice:Hide()
    end
    Rekili:CmdLine("mage spec arcanefire")
    Rekili:CmdLine("mage key blast 6")
    Rekili:CmdLine("mage practice")
    local window = assert(_G.RekiliFM321Practice)
    assertTrue(window:IsVisible())
    click(window, "Arcane Fire")
    return window, settings().practice
end

test("Frontier starts with the 3.2.1 defaults, a single display and an isolated slash command", function()
    local db = settings()
    assertTrue(db.live and db.jow and db.planEvo and db.planItems)
    assertEquals(75, db.aoeThreat)
    assertEquals(80, db.drinkAt)
    assertEquals(300, db.queueWindow)
    assertEquals("above", db.aoeIcon)
    assertEquals(nil, _G.FrontierMageSettings)
    A_Admin.LearnSpell(133)
    A_Admin.LearnSpell(400574)
    A_Admin.FireEvent("SPELLS_CHANGED")
    A_Admin.SetPlayerPower(5000, 5000, 0)
    A_Admin.SetTarget("Training Dummy", 60, 1, true)
    A_Admin.AdvanceTime(6)
    A_Admin.AdvanceTime(0.1)
    noDuplicateCues()
    A_Admin.ClearTarget()
    assertEquals("/fm", _G.SLASH_ACECONSOLE_FM1)
    assert(_G.SlashCmdList.ACECONSOLE_FM)("")
    local f = assert(_G.RekiliFM321Options)
    assertTrue(f:IsVisible())
    assertEquals(nil, _G.FrontierMageOptions)
    noDuplicateCues()
    Rekili:CmdLine("mage")
    assertTrue(not f:IsShown())
    noDuplicateCues()
end)

test("Self-pilot has its own positioning, raid support and mana controls", function()
    Rekili:CmdLine("mage spec arcanefire")
    Rekili:CmdLine("mage pilot on")
    local db = settings()
    assertTrue(db.pilot)
    Rekili:CmdLine("mage")
    local window = assert(_G.RekiliFM321Options)
    for _, placement in ipairs({ "Left", "Above", "Below", "Right" }) do
        click(window, placement)
        assertEquals(placement:lower(), db.pilotPlace)
    end
    for _, item in ipairs({
        { "My raid has Judgement of Wisdom", "jow" },
        { "Count on Evocation", "planEvo" },
        { "Count on mana items", "planItems" },
        { "Show Evocation and mana items when it is time", "pilotItems" },
    }) do
        local before = db[item[2]]
        click(window, item[1])
        assertEquals(not before, db[item[2]])
        click(window, item[1])
        assertEquals(before, db[item[2]])
    end
    noDuplicateCues()
    click(window, "Autopilot")
    assertEquals(false, db.pilot)
    click(window, "Self-pilot")
    assertTrue(db.pilot)
    Rekili:CmdLine("mage pilot off")
    assertEquals(false, db.pilot)
    click(window, "Practice")
    local p = assert(_G.RekiliFM321Practice)
    assertTrue(p:IsVisible())
    p:Hide()
    window:Hide()
end)

test("AoE position follows the character across rotations", function()
    local db = settings()
    Rekili:CmdLine("mage aoe replace")
    assertEquals("replace", db.aoeIcon)
    Rekili:CmdLine("mage spec arcane")
    assertEquals("replace", db.aoeIcon)
    Rekili:CmdLine("mage aoe word")
    assertEquals("off", db.aoeIcon)
    Rekili:CmdLine("mage spec arcanefire")
    assertEquals("off", db.aoeIcon)
    Rekili:CmdLine("mage aoe above")
    assertEquals("above", db.aoeIcon)
end)

test("Boss times, AoE exceptions and mana sources use the same settings as /fm", function()
    local db = settings()
    local fm = assert(_G.SlashCmdList.ACECONSOLE_FM)
    fm("rotation arcanefire")
    fm("boss")
    local bosses = assert(_G.RekiliFM321Bosses)
    assertTrue(bosses:IsVisible())
    Rekili:CmdLine("mage boss time 1084 3:20")
    assertEquals(200, db.bosses[1084].time)
    Rekili:CmdLine("mage aoe boss on 3486")
    assertEquals(true, db.aoeBosses[3486])
    Rekili:CmdLine("mage aoe boss off 3486")
    assertEquals(nil, db.aoeBosses[3486])
    Rekili:CmdLine("mage aoe boss off 1084")
    assertEquals(false, db.aoeBosses[1084])
    fm("boss")
    assertTrue(not bosses:IsShown())
    for _, setting in ipairs({ { "items", "planItems" }, { "jow", "jow" }, { "evocation", "planEvo" } }) do
        Rekili:CmdLine("mage " .. setting[1] .. " off")
        assertEquals(false, db[setting[2]])
        Rekili:CmdLine("mage " .. setting[1] .. " on")
        assertEquals(true, db[setting[2]])
    end
    fm("mana")
    fm("adaptive status")
    assertTrue(db.live)
    fm("pilot on")
    A_Admin.SetInCombat(true)
    fm("pilot off")
    assertTrue(db.pilot)
    A_Admin.SetInCombat(false)
    fm("pilot off")
    assertEquals(false, db.pilot)
end)

test("Practice offers timed rounds, separate sounds, keyboard and mouse, pause and a real score", function()
    local window, choice = practice()
    noDuplicateCues()
    assertEquals(nil, _G.FrontierMagePractice)
    for _, length in ipairs({ 60, 180, 300, 30 }) do
        click(window, ("%d:%02d"):format(math.floor(length / 60), length % 60))
        assertEquals(length, choice.length)
    end
    assertTrue(not choice.quiet and not choice.mute)
    click(window, "Spell sounds")
    assertTrue(choice.mute and not choice.quiet)
    click(window, "Score sounds")
    assertTrue(choice.mute and choice.quiet)
    click(window, "Spell sounds")
    assertTrue(not choice.mute and choice.quiet)
    click(window, "Score sounds")
    click(window, "Start")
    textVisible(window, "Cast a spell to begin")
    local pad = assert(
        find(window, function(f)
            return f.button and f.key and f.wait and f.key:GetText() == "6"
        end),
        "missing Arcane Blast pad"
    )
    pad.button:GetScript("OnMouseDown")(pad.button, "LeftButton")
    pad.button:GetScript("OnMouseUp")(pad.button, "LeftButton")
    textVisible(window, "Arcane Blast")
    window:GetScript("OnKeyDown")(window, "6")
    textVisible(window, "too early")
    click(window, "Pause")
    textVisible(window, "Paused.")
    click(window, "Resume")
    local tick = window:GetScript("OnUpdate")
    for _ = 1, 120 do
        tick(window, 0.25)
    end
    assertTrue(choice.best.arcanefire.shown ~= nil)
    textVisible(window, "Casts that matched")
    click(window, "Again")
    textVisible(window, "Cast a spell to begin")
    click(window, "End")
    textVisible(window, "Fight length")
    window:Hide()
end)

test("Endless has lives, Trial hides suggestions and entering real combat stops Practice", function()
    local window, choice = practice()
    click(window, "Endless")
    assertEquals(0, choice.length)
    click(window, "Start")
    textVisible(window, "3 lives")
    click(window, "End")
    click(window, "Trial of the Archmage")
    assertTrue(choice.trial)
    click(window, "Start")
    textVisible(window, "?")
    window:GetScript("OnKeyDown")(window, "6")
    window:GetScript("OnUpdate")(window, 0.25)
    click(window, "End")
    textVisible(window, "No title: not the whole fight")
    assertTrue(choice.best.arcanefire.trial ~= nil)
    click(window, "Change settings")
    click(window, "Start")
    A_Admin.SetInCombat(true)
    assertTrue(not window:IsShown())
    Rekili:CmdLine("mage practice")
    assertTrue(not window:IsShown())
    A_Admin.SetInCombat(false)
    Rekili:CmdLine("trainer free")
    local generic = assert(_G.RekiliTrainingRound)
    assertTrue(generic:IsVisible() and not window:IsVisible())
    generic:Hide()
end)
