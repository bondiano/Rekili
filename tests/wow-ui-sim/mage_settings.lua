test("WoW AddOns settings opens relili's rotation editor and configuration", function()
    local panel = _G.SettingsPanel
    local category
    for _, candidate in ipairs(panel:GetAllCategories()) do
        if candidate:GetName() == "relili" then
            assertEquals(nil, category)
            category = candidate
        end
    end
    assertTrue(category ~= nil)
    assertEquals(_G.Settings.CategorySet.AddOns, category:GetCategorySet())

    local options = panel:GetLayout(category):GetInitializers()
    local dialog = LibStub("AceConfigDialog-3.0")
    local L = LibStub("AceLocale-3.0"):GetLocale("Hekili")
    assertEquals(2, #options)
    for i, label in ipairs({ L["Open Rotation Editor"], L["Open Addon Settings"] }) do
        local button = options[i]:GetData()
        assertEquals(label, button.buttonText)
        assertTrue(panel:OpenToCategory(category.ID))
        button.buttonClick()
        if i == 1 then
            A_Admin.AdvanceTime(0.05)
            local window = assert(_G.ReliliRotationEditor)
            assertTrue(window:IsShown())
            assertEquals(Hekili:GetActivePack(), window.editor.name)
            window:Hide()
        else
            assertTrue(Hekili.Config)
            assertTrue(dialog.OpenFrames.Hekili ~= nil)
            dialog:Close("Hekili")
        end
    end
end)
