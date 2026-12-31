-- Summary and source tabs for one priority. Read the current profile when a control is used.
local addon, ns = ...
local Rekili = _G[ addon ]
local L = ns.L
local Registry = Rekili.Engine.Registry
local Packs = ns.PackOptions
local packControl = Packs.control
local MenuIcon, MenuTag = ns.MenuIcon, ns.MenuTag
local Status, scripts = Rekili.Engine.Output.status, Rekili.Scripts
local format = string.format
local BlizzBlue = "|cFF00B4FF"

-- A resource key's name as the client shows it: its power token's global string ("RAGE": "Rage", "COMBO_POINTS"), a
-- plain localized constant; the key itself when the client has none.
local function PowerName( key )
    local s = _G[ key:upper() ]
    return type( s ) == "string" and s or key
end

function Packs.Summary( pack, data, specs )
    return {
        type = "group",
        name = MenuTag( "Info" ) .. " " .. ( data.builtIn and ( BlizzBlue .. L["Summary"] .. "|r" ) or L["Summary"] ),
        order = 1,
        args = {
            isBuiltIn = {
                type = "description",
                name = function ()
                    return BlizzBlue .. L["This is a default priority package.  It will be automatically updated when the addon is updated.  If you want to customize this priority, " ..
                        "make a copy by clicking |TInterface\\Addons\\Rekili\\Textures\\WhiteCopy:0|t.|r"]
                end,
                fontSize = "medium",
                width = 3,
                order = 0.1,
                hidden = not data.builtIn
            },

            lb01 = {
                type = "description",
                name = "",
                order = 0.11,
                hidden = not data.builtIn
            },

            toggleActive = {
                type = "toggle",
                name = function ()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    if p and p.builtIn then return BlizzBlue .. L["Active"] .. "|r" end
                    return L["Active"]
                end,
                desc = L["If checked, the addon's recommendations for this specialization are based on this priority package."],
                order = 0.2,
                width = 3,
                get = function ()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    return Rekili.DB.profile.specs[ p.spec ].package == pack
                end,
                set = function ()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    local sp = Rekili.DB.profile.specs[ p.spec ]
                    -- a pick (and "(none)") is the player's, a pick activating its spec
                    -- (Rekili:ActivatePack); back to the default hands the pack to the selectors
                    -- again (Engine/Schema/Selectors.lua)
                    if sp.package == pack then
                        if p.builtIn then
                            Rekili:SwitchPriority( sp, "(none)", true )
                        else
                            local def = ns.DefaultPackage( p.spec )
                            if def and rawget( Rekili.DB.profile.packs, def ) then
                                Rekili:SwitchPriority( sp, def )
                            end
                        end
                    else
                        Rekili:ActivatePack( p.spec, pack )
                    end
                end,
            },

            lb04 = {
                type = "description",
                name = "",
                order = 0.21,
                width = "full"
            },

            packName = {
                type = "input",
                name = L["Priority Name"],
                order = 0.25,
                width = 2.7,
                validate = function( info, val )
                    val = val:trim()
                    if rawget( Rekili.DB.profile.packs, val ) then return L["Please specify a unique pack name."]
                    elseif val == "UseItems" then return L["UseItems is a reserved name."]
                    elseif val == "(none)" then return L["Don't get smart, missy."]
                    elseif val:find( "[^a-zA-Z0-9 _'()]" ) then return L["Only alphanumeric characters, spaces, parentheses, underscores, and apostrophes are allowed in pack names."] end
                    return true
                end,
                get = function() return pack end,
                set = function( info, val )
                    val = val:trim()
                    ns.RenamePack( pack, val ) -- its id, so its setting values, go with it
                    Rekili:SettingsChanged()

                    Rekili:EmbedPackOptions()
                    Rekili:LoadScripts()
                    Rekili:ReviewPacks() -- the new lists and entries active now, not when the options close
                    Rekili:SelectPack( val )
                end,
                disabled = data.builtIn
            },

            copyPack = {
                type = "execute",
                name = "",
                desc = L["Copy Priority"],
                order = 0.26,
                width = 0.15,
                image = "Interface\\Addons\\Rekili\\Textures\\WhiteCopy",
                imageHeight = 20,
                imageWidth = 20,
                confirm = function () return L["Create a copy of this priority pack?"] end,
                func = function ()
                    ns.RotationEditor.Copy( pack )
                end
            },

            reloadPack = {
                type = "execute",
                name = "",
                desc = L["Reload Priority"],
                order = 0.27,
                width = 0.15,
                image = MenuIcon( "BlueReset" ),
                imageWidth = 25,
                imageHeight = 24,
                confirm = function ()
                    return L["Reload this priority pack from defaults?"]
                end,
                hidden = not data.builtIn,
                func = function ()
                    Rekili.DB.profile.packs[ pack ] = nil
                    Rekili:RestoreDefault( pack )
                    Rekili:EmbedPackOptions()
                    Rekili:LoadScripts()
                    Rekili:ReviewPacks() -- the new lists and entries active now, not when the options close
                    Rekili:SelectPack( pack )
                end
            },

            deletePack = {
                type = "execute",
                name = "",
                desc = L["Delete Priority"],
                order = 0.27,
                width = 0.15,
                image = MenuIcon( "RedX" ),
                imageHeight = 24,
                imageWidth = 24,
                confirm = function () return L["Delete this priority package?"] end,
                func = function ()
                    local specId = data.spec
                    local spec = specId and Rekili.DB.profile.specs[ specId ]

                    ns.DeletePack( pack ) -- its setting values go with it

                    if spec and spec.package == pack then
                        -- after the delete: deleting the default must not point back at it
                        local def = ns.DefaultPackage( specId )
                        spec.package = def and rawget( Rekili.DB.profile.packs, def ) and def or "(none)"
                        spec.packManual, spec.packAuto = nil, nil
                    end
                    Rekili:SettingsChanged()
                    Packs.RemoveNode( pack )
                end,
                hidden = function() return data.builtIn and Rekili.Version:sub(1, 3) ~= "Dev" end
            },

            lb02 = {
                type = "description",
                name = "",
                order = 0.3,
                width = "full",
            },

            spec = {
                type = "select",
                name = L["Specialization"],
                order = 1,
                width = 3,
                values = specs,
                disabled = data.builtIn and Rekili.Version:sub(1, 3) ~= "Dev"
            },

            lb03 = {
                type = "description",
                name = "",
                order = 1.01,
                width = "full",
                hidden = data.builtIn
            },

            desc = {
                type = "input",
                name = L["Description"],
                multiline = 15,
                order = 2,
                width = "full",
            },
        }
    }
end

function Packs.Source( pack, data )
    return {
        type = "group",
        name = MenuTag( "Abilities" ) .. " " .. L["Source"],
        desc = L["If this Priority was generated with a SimulationCraft profile, the profile can be stored " ..
            "or retrieved here.  The profile can also be re-imported or overwritten with a newer profile."],
        order = 2,
        args = {
            signature = {
                type = "group",
                inline = true,
                name = "",
                order = 3,
                args = {
                    source = {
                        type = "input",
                        name = L["Source"],
                        desc = L["If the Priority is based on a SimulationCraft profile or a popular guide, it is a " ..
                            "good idea to provide a link to the source (especially before sharing)."],
                        order = 1,
                        width = 3,
                    },

                    break1 = {
                        type = "description",
                        name = "",
                        width = "full",
                        order = 1.1,
                    },

                    author = {
                        type = "input",
                        name = L["Author"],
                        desc = L["The author field is automatically filled out when creating a new Priority.  " ..
                            "You can update it here."],
                        order = 2,
                        width = 2,
                    },

                    date = {
                        type = "input",
                        name = L["Last Updated"],
                        desc = L["This date is automatically updated when any changes are made to the action lists for this Priority."],
                        width = 1,
                        order = 3,
                        set = function () end,
                        get = function ()
                            local d = data.date or 0

                            if type(d) == "string" then return d end
                            return format( "%.4f", d )
                        end,
                    },
                },
            },

            profile = {
                type = "input",
                name = L["Priority (SimulationCraft Action Priority List)"],
                desc = L["If this pack's action lists were imported from a SimulationCraft profile, the profile is included here."],
                order = 4,
                multiline = 10,
                confirm = true,
                confirmText = L["Changes will not be applied until Import is clicked."],
                width = "full",
            },

            profilewarning = {
                type = "description",
                name = L["|cFFFF0000You do not need to import a SimulationCraft profile to use this addon. No support is offered for custom or imported priorities from elsewhere.|r\n\n" ..
                    "|cFF00CCFFThe default priorities included within the addon are kept up to date, are compatible with your character, and do not require additional changes.|r\n\n"],
                order = 2.1,
                fontSize = "medium",
                width = "full",
            },

            reimport = {
                type = "execute",
                name = function()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    if p.spec ~= Status.specID then
                        return "|A:UI-LFG-DeclineMark:16:16|a " .. L["Import"]
                    end
                    return format( L["%sImport"], p.spec ~= Status.specID and "|A:UI-LFG-DeclineMark:16:16|a" or "" )
                end,
                desc = L["Clear existing action list(s) and load the priority above."],
                order = 5.1,
                width = 0.7,
                func = function ()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    local profile = ( p.profile or "" ):gsub( '"', '' )

                    local result, warnings, hasAction = Rekili:ImportSimcAPL( nil, nil, profile, pack )
                    if not hasAction then
                        p.warnings = L["No action lists were imported from this profile."]
                        return
                    end

                    p.warnings = warnings
                    local old = rawget( p.lists, packControl.listName )
                    local selected = old and old[ tonumber( packControl.actionID ) ]
                    if not ns.RotationEditor.Reimport( pack, result ) then return end
                    p.date = tonumber( date("%Y%m%d.%H%M%S") )

                    if not p.lists[ packControl.listName ] then packControl.listName = "default" end

                    local rows = p.lists[ packControl.listName ]
                    if selected then
                        for i, row in ipairs( rows ) do
                            if row == selected then packControl.actionID = format( "%04d", i ) break end
                        end
                    end
                    if not rows[ tonumber( packControl.actionID ) ] then packControl.actionID = "zzzzzzzzzz" end

                    Rekili:LoadScripts()
                    Rekili:ReviewPacks() -- the new lists and entries active now, not when the options close
                end,
                disabled = function()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    return p.spec ~= Status.specID
                end,
            },
            importWarningSpace = {
                type = "description",
                name = " ",
                width = 0.1,
                order = 5.11
            },
            importWarning = {
                type = "description",
                name = function()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    return format( L["You must be in the |T%d:0|t |cFFFFD100%s|r specialization to import this priority."], Registry.Specs()[ p.spec ].texture, Registry.Specs()[ p.spec ].name )
                end,
                image = MenuIcon( "WARNING" ),
                fontSize = "medium",
                width = 2.2,
                order = 5.12,
                hidden = function()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    return p.spec == Status.specID
                end
            },
            -- (bands integration design 3.4) over the band library's point cap
            bandWarning = {
                type = "description",
                name = function() return scripts:BandWarning( pack, PowerName ) or "" end,
                image = MenuIcon( "WARNING" ),
                fontSize = "medium",
                width = "full",
                order = 5.13,
                hidden = function() return scripts:BandWarning( pack ) == nil end
            },
            profileConsiderations = {
                type = "description",
                name = L["\n|cFF00CCFFBefore trying to import a profile, please consider the following:|r\n\n" ..
                " |cFFFFD100•|r SimulationCraft action lists tend not to change significantly for individual characters.  The profiles are written to include conditions that work for all gear, talent, and other factors combined.\n\n" ..
                " |cFFFFD100•|r Most SimulationCraft action lists require some additional customization to work with the addon.  For example, |cFFFFD100target_if|r conditions don't translate directly to the addon and have to be rewritten.\n\n" ..
                " |cFFFFD100•|r Some SimulationCraft action profiles are revised for the addon to be more efficient and use less processing time.\n\n" ..
                " |cFFFFD100•|r This feature has been left in for tinkerers and advanced users.\n\n"],
                order = 5,
                fontSize = "medium",
                width = "full",
            },
            warnings = {
                type = "input",
                name = L["Import Log"],
                order = 5.3,
                width = "full",
                multiline = 20,
                hidden = function ()
                    local p = rawget( Rekili.DB.profile.packs, pack )
                    return not p.warnings or p.warnings == ""
                end,
            },
        }
    }
end
