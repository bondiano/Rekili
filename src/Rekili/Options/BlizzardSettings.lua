local addon, ns = ...
local Rekili = _G[addon]
local L = ns.L
local createButton = rawget(_G, "CreateSettingsButtonInitializer")
if not createButton then
    return
end

local title = ns.Facade.C_AddOns.GetAddOnMetadata(addon, "Title")
local settings = _G.Settings
local category, layout = settings.RegisterVerticalLayoutCategory(title)

local function openEditor()
    _G.SettingsPanel:Close(true)
    Rekili:OpenRotationEditor(nil, nil, nil, true)
end

local function openSettings()
    _G.SettingsPanel:Close(true)
    Rekili:OpenConfiguration()
end

layout:AddInitializer(createButton(ns.MenuTag("Editor") .. " " .. L["Priorities"], L["Open Rotation Editor"], openEditor, nil, true))
layout:AddInitializer(createButton(ns.MenuTag("General") .. " " .. L["General"], L["Open Addon Settings"], openSettings, nil, true))
settings.RegisterAddOnCategory(category)
