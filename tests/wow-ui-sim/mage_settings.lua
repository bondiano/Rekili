test("WoW AddOns settings opens Rekili's rotation editor and configuration", function()
    local panel = _G.SettingsPanel
    local category
    for _, candidate in ipairs(panel:GetAllCategories()) do
        if candidate:GetName() == "Rekili" then
            assertEquals(nil, category)
            category = candidate
        end
    end
    assertTrue(category ~= nil)
    assertEquals(_G.Settings.CategorySet.AddOns, category:GetCategorySet())

    local options = panel:GetLayout(category):GetInitializers()
    local dialog = LibStub("AceConfigDialog-3.0")
    local L = LibStub("AceLocale-3.0"):GetLocale("Rekili")
    assertEquals(2, #options)
    for i, label in ipairs({ L["Open Rotation Editor"], L["Open Addon Settings"] }) do
        local button = options[i]:GetData()
        assertEquals(label, button.buttonText)
        assertTrue(panel:OpenToCategory(category.ID))
        button.buttonClick()
        if i == 1 then
            A_Admin.AdvanceTime(0.05)
            local window = assert(_G.RekiliRotationEditor)
            assertTrue(window:IsShown())
            assertEquals(Rekili:GetActivePack(), window.editor.name)
            window:Hide()
        else
            assertTrue(Rekili.Config)
            assertTrue(dialog.OpenFrames.Rekili ~= nil)
            dialog:Close("Rekili")
        end
    end
end)

test("The workshop fits nine class buttons and reuses the preview across specializations", function()
    Rekili:CmdLine("trackers")
    local editor = assert(_G.RekiliTrackerEditor)
    for _, token in ipairs({ "MAGE", "PRIEST", "DRUID", "ROGUE", "WARLOCK", "HUNTER", "PALADIN", "SHAMAN", "WARRIOR" }) do
        local button = assert(editor.classes[token])
        assertTrue(button:IsVisible())
        assertTrue(button:GetRight() < editor.preview:GetLeft())
        assertTrue(button:GetBottom() > editor.tree.frame:GetTop())
        button:Click()
        assertEquals(token, editor.preview.trackerPreview.spec.class)
    end
    local preview = editor.preview.trackerPreview
    local function selectSpec(key, count)
        editor.classes[key:match("^(%u+):")]:Click()
        editor.tree:SetValue(key)
        editor.tree:Fire("OnValueChanged", key)
        A_Admin.AdvanceTime(0.1)
        assertEquals(key, preview.spec.key)
        assertEquals(count, preview.crystals.capacity)
        for i, gem in ipairs(preview.crystals.gems) do
            assertEquals(i <= count, gem:IsVisible())
        end
        assertEquals(count > 0, preview.main:IsVisible())
        assertEquals(count > 0, preview.next:IsVisible())
    end
    selectSpec("WARLOCK:demonology", 6)
    selectSpec("SHAMAN:enhancement", 5)
    selectSpec("WARRIOR:protection", 2)
    selectSpec("HUNTER:survival", 1)
    selectSpec("PALADIN:holy", 0)
    editor:Hide()
end)

test("Edit Mode previews and saves several Rekili displays independently of the Blizzard layout", function()
    local name = "Jasnah Arcane/Pyroblast 32/16/3"
    local profile = Rekili.DB.profile
    local pack = assert(rawget(profile.packs, name))
    assertTrue(Rekili:ActivatePack(pack.spec, name))
    A_Admin.AdvanceTime(6)
    for _ = 1, 10 do
        A_Admin.AdvanceTime(0.05)
    end
    local primary, aoe, notifications = profile.displays.Primary, profile.displays.AOE, profile.notifications
    local tracker = RekiliDisplayPrimary.styleFrames.trackers.settings
    local x, scale, timeline = primary.x, tracker.scale, tracker.timeline
    local mainSize, nextSize = tracker.mainSize, tracker.nextSize
    local effectsX, effectsY, dockWidth = tracker.effectsX, tracker.effectsY, tracker.dockWidth
    local aoeY, aoeScale, notifyX = aoe.y, aoe.displayScale, notifications.x
    local manager = _G.EditModeManagerFrame
    local changed = manager:HasActiveChanges()
    -- Drive the public callbacks without running Blizzard's protected target/focus reset from addon Lua.
    EventRegistry:TriggerEvent("EditMode.Enter")
    local panel = assert(_G.RekiliEditModePanel)
    local actions = assert(_G.RekiliEditModeActions)
    assertEquals(false, panel:IsVisible())
    assertEquals(false, actions:IsVisible())
    local first = assert(RekiliDisplayPrimary.editModeMover)
    local effects = assert(RekiliDisplayPrimary.editModeEffectsMover)
    assertTrue(effects.outline:IsVisible() and effects.outline:IsMouseEnabled())
    assertTrue(first.outline:GetRight() < effects.outline:GetLeft())
    local second = assert(RekiliDisplayAOE.editModeMover)
    local notice = assert(RekiliNotification.editModeMover)
    assertTrue(first.sample:IsVisible())
    assertEquals(false, first.sample.main:IsMouseMotionEnabled())
    assertEquals(false, first.sample.orbs[1]:IsMouseMotionEnabled())
    assertTrue(first.outline:IsMouseEnabled())
    assertTrue(second.outline:IsVisible())
    assertTrue(notice.outline:IsVisible())
    assertEquals(second, (select(2, RekiliDisplayAOE:GetPoint())))
    assertEquals(notice, (select(2, RekiliNotification:GetPoint())))

    -- Drag without opening settings. The standalone buttons must be usable immediately.
    notice.outline:GetScript("OnDragStart")(notice.outline)
    notice:ClearAllPoints()
    notice:SetPoint("CENTER", UIParent, "CENTER", -90, 0)
    notice.outline:GetScript("OnDragStop")(notice.outline)
    assertEquals(false, panel:IsVisible())
    assertTrue(panel.save:IsVisible())
    assertEquals(UIParent, actions:GetParent())
    assertEquals(notifyX, notifications.x)

    first.outline:Click()
    assertTrue(panel:IsVisible())
    assertEquals(panel, actions:GetParent())
    assertEquals(first, panel.preview)
    panel.x:SetValue(119)
    panel.scale:SetValue(125)
    panel.mainSize:SetValue(88)
    panel.nextSize:SetValue(60)
    assertEquals(88, first.sample.main:GetWidth())
    assertEquals(60, first.sample.next:GetWidth())
    assertEquals(mainSize, tracker.mainSize)
    assertEquals(nextSize, tracker.nextSize)
    panel.timeline:Click()
    assertEquals(false, panel.preview.sample.rail:IsShown())
    assertEquals(x, primary.x)
    assertEquals(scale, tracker.scale)
    assertEquals(timeline, tracker.timeline)

    local ax, ay = first.sample.main:GetCenter()
    effects.outline:Click()
    assertEquals(false, panel.mainSize:IsVisible())
    assertEquals(false, panel.nextSize:IsVisible())
    panel.x:SetValue(-236)
    panel.y:SetValue(-77)
    assertEquals(ax, first.sample.main:GetCenter())
    assertEquals(ay, select(2, first.sample.main:GetCenter()))
    assertEquals(effectsX, tracker.effectsX)
    assertEquals(effectsY, tracker.effectsY)

    second.outline:Click()
    assertEquals(false, panel.timeline:IsVisible())
    assertEquals(second, panel.preview)
    assertTrue(first.sample:IsVisible())
    panel.y:SetValue(-148)
    panel.scale:SetValue(115)
    panel.close:Click()
    assertEquals(false, panel:IsVisible())
    assertTrue(panel.save:IsVisible())
    notice.outline:Click()
    assertEquals(notice, panel.preview)
    assertEquals(-90, panel.x:GetValue())
    assertEquals(aoeY, aoe.y)
    assertEquals(notifyX, notifications.x)
    panel.save:Click()
    assertEquals(false, panel:IsShown())
    assertEquals(119, primary.x)
    assertEquals(1.25, tracker.scale)
    assertEquals(88, tracker.mainSize)
    assertEquals(60, tracker.nextSize)
    assertEquals(-236, tracker.effectsX)
    assertEquals(-77, tracker.effectsY)
    local live = RekiliDisplayPrimary.styleFrames.trackers
    local ex, ey = live.effects:GetCenter()
    assertTrue(math.abs(ex * 1.25 - UIParent:GetWidth() / 2 + 236) < 1)
    assertTrue(math.abs(ey * 1.25 - UIParent:GetHeight() / 2 + 77) < 1)
    assertEquals(false, tracker.timeline)
    assertEquals(-148, aoe.y)
    assertEquals(1.15, aoe.displayScale)
    assertEquals(-90, notifications.x)
    assertEquals(changed, manager:HasActiveChanges())

    assertTrue(first.outline:IsVisible())
    first.outline:Click()
    assertEquals(125, panel.scale:GetValue())
    panel.x:SetValue(140)
    panel.dropdown:Increment()
    assertEquals(effects, panel.preview)
    assertEquals(-236, panel.x:GetValue())
    assertEquals(-77, panel.y:GetValue())
    for _, key in ipairs({ "buffs", "cooldowns", "resource" }) do
        panel.dropdown:Increment()
        assertEquals(RekiliDisplayPrimary.editModeRowMovers[key], panel.preview)
        assertTrue(panel.scale:IsVisible())
        assertEquals(key == "cooldowns", panel.timeline:IsVisible())
        assertEquals(false, panel.mainSize:IsVisible())
    end
    panel.dropdown:Increment()
    assertEquals(second, panel.preview)
    assertTrue(second.outline:GetFrameLevel() > notice.outline:GetFrameLevel())
    panel.close:Click()
    assertTrue(second.outline:GetFrameLevel() < notice.outline:GetFrameLevel())
    EventRegistry:TriggerEvent("EditMode.Exit")
    assertEquals(119, primary.x)
    assertEquals(false, actions:IsVisible())
    assertEquals(false, panel:IsVisible())
    assertEquals(false, first:IsVisible())
    assertEquals(false, effects:IsVisible())
    assertEquals(nil, RekiliDisplayPrimary.editModeEffectsMover)
    assertEquals(nil, RekiliDisplayPrimary.editModeRowMovers)
    assertEquals(nil, RekiliDisplayAOE.editModeMover)
    assertEquals(UIParent, (select(2, RekiliNotification:GetPoint())))
    primary.x, tracker.scale, tracker.timeline = x, scale, timeline
    tracker.mainSize, tracker.nextSize = mainSize, nextSize
    tracker.effectsX, tracker.effectsY, tracker.dockWidth = effectsX, effectsY, dockWidth
    aoe.y, aoe.displayScale, notifications.x = aoeY, aoeScale, notifyX
    Rekili:BuildUI()
    Rekili:UpdateDisplayVisibility()
end)

test("Edit Mode saves three independently scaled tracker rows at their preview positions", function()
    local display = RekiliDisplayPrimary
    local p = display.styleFrames.trackers.settings
    local rows, scale, timeline = p.rows, p.scale, p.timeline
    p.rows, p.scale, p.timeline = nil, 1.25, true
    Rekili:BuildUI()
    EventRegistry:TriggerEvent("EditMode.Enter")
    local panel = assert(_G.RekiliEditModePanel)
    local movers = assert(display.editModeRowMovers)
    local sample = display.editModeMover.sample
    local x, y = sample.main:GetCenter()
    local function near(actual, expected)
        assertTrue(math.abs(actual - expected) < 0.6)
    end
    local function check(row, percent, tx, ty)
        local factor = 1.25 * percent / 100
        local cx, cy = row:GetCenter()
        near(row:GetEffectiveScale() / UIParent:GetEffectiveScale(), factor)
        near(cx * factor, UIParent:GetWidth() / 2 + tx)
        near(cy * factor, UIParent:GetHeight() / 2 + ty)
    end
    for _, key in ipairs({ "buffs", "cooldowns", "resource" }) do
        assertTrue(movers[key].outline:IsVisible())
        assertTrue(movers[key].outline:IsMouseEnabled())
    end
    assertTrue(movers.buffs.outline:GetBottom() >= movers.cooldowns.outline:GetTop())
    assertTrue(movers.cooldowns.outline:GetBottom() >= movers.resource.outline:GetTop())
    local function edit(key, percent, tx, ty)
        movers[key].outline:Click()
        assertEquals(movers[key], panel.preview)
        panel.x:SetValue(tx)
        panel.y:SetValue(ty)
        panel.scale:SetValue(percent)
        check(sample.rows[key], percent, tx, ty)
        near(sample.main:GetCenter(), x)
        near(select(2, sample.main:GetCenter()), y)
    end
    edit("cooldowns", 150, 195, -110)
    edit("buffs", 80, -110, -90)
    edit("resource", 130, 0, -180)
    assertEquals(nil, p.rows)
    panel.save:Click()
    local live = display.styleFrames.trackers
    check(live.rows.buffs, 80, -110, -90)
    check(live.rows.cooldowns, 150, 195, -110)
    check(live.rows.resource, 130, 0, -180)
    assertEquals(1.25, p.scale)
    assertEquals(1.3, p.rows.resource.scale)
    local mana = display.editModeRowMovers.resource
    mana.outline:Click()
    panel.reset:Click()
    panel.save:Click()
    assertEquals(nil, p.rows.resource.x)
    assertEquals(nil, p.rows.resource.y)
    assertEquals(1.3, p.rows.resource.scale)
    check(live.rows.cooldowns, 150, 195, -110)
    EventRegistry:TriggerEvent("EditMode.Exit")
    p.rows, p.scale, p.timeline = rows, scale, timeline
    Rekili:BuildUI()
    Rekili:UpdateDisplayVisibility()
end)

test("Shopping switches presets and exports deficits without changing the active rotation", function()
    local name = Rekili:GetActivePack()
    Rekili:CmdLine("shop")
    local f = assert(_G.RekiliSupplyPlanner)
    assertTrue(f:IsVisible())
    f.class:Fire("OnValueChanged", "DRUID")
    f.tree:Fire("OnValueChanged", "DRUID:feral")
    f.hours[2]:Click()
    assertEquals("DRUID:feral", f.spec.key)
    assertEquals(10, f.rows[1].data.goal)
    f.rows[1].plus:Click()
    assertEquals(11, f.rows[1].data.goal)
    f.hours[1]:Click()
    assertEquals(5, f.rows[1].data.goal)
    f.hours[2]:Click()
    assertEquals(11, f.rows[1].data.goal)
    f.reset:Click()
    assertTrue(f.copy:IsVisible())
    f.copy:Click()
    assertTrue(f.copyPanel:IsVisible())
    assertEquals(f.export, f.copyPanel.box:GetText())
    f.copyPanel.close:Click()
    assertTrue(not f.copyPanel:IsVisible())
    f.raid:Click()
    assertEquals("MAGE", f.spec.class)
    assertTrue(f.rows[1].skip:IsVisible())
    f.minimize:Click()
    assertTrue(f.badge:IsVisible())
    f.badge:Click()
    assertTrue(f.content:IsVisible())
    assertEquals(name, Rekili:GetActivePack())
    f:Hide()
end)
